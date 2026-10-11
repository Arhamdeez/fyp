import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../live/location_store.dart';
import '../../live/obd_live_store.dart';
import '../../routes/services/commute_tracker.dart';
import '../../routes/stores/corridor_store.dart';
import '../../motion/app_motion.dart';
import '../../obd/elm_connection.dart';
import '../../obd/obd_pid_parse.dart';
import '../../telemetry/ride_demo.dart';
import '../../telemetry/ride_db.dart';
import '../../telemetry/ride_session.dart';
import '../../theme/momentum_theme.dart';
import '../../ui/app_chrome.dart';
import '../drive_cluster_screen.dart';
import '../last_ride_report_screen.dart';
import '../obd_sensors_screen.dart';
import '../obd_trouble_codes_screen.dart';

/// Live ELM327 (Bluetooth Classic) — shows raw lines from the dongle + decoded speed/RPM.
class ObdTab extends StatefulWidget {
  const ObdTab({super.key});

  @override
  State<ObdTab> createState() => _ObdTabState();
}

class _ObdTabState extends State<ObdTab> {
  final ElmConnection _elm = ElmConnection();
  StreamSubscription<String>? _lineSub;
  Timer? _pollTimer;
  bool _polling = false;

  List<BluetoothDevice> _bonded = const [];
  BluetoothDevice? _selected;
  bool _busy = false;
  String? _status;

  final List<String> _log = [];
  int? _speedKph;
  double? _rpm;
  double? _engineLoadPct;
  double? _coolantTempC;
  double? _intakeTempC;
  double? _throttlePct;
  double? _batteryVolts;
  double? _fuelLevelPct;
  double? _mafGs;
  double? _shortFuelTrimPct;
  double? _longFuelTrimPct;
  double? _timingAdvanceDeg;
  double? _o2Volts;
  bool? _checkEngineOn;
  int? _storedCodeCount;
  bool _supportRequested = false;
  int _slowCursor = 0;
  bool _harshBraking = false;
  int? _lastSpeedForBrake;
  DateTime? _lastSpeedAt;
  DateTime? _lastHarshBrakingAt;

  RideSession? _rideSession;
  String? _rideAdapterLabel;

  _ObdGaugeSnapshot? _freezeAtSilentTripEnd;

  bool _awaitingTelemetryResume = false;

  DateTime _lastTelemetryMotionAt = DateTime.now();

  int? _motionPrevSpeed;
  double? _motionPrevRpm;
  double? _motionPrevLoad;
  double? _motionPrevCoolant;
  double? _motionPrevThrottle;

  Timer? _rideStallWatcher;

  static const Duration _rideSilenceEndsTrip = Duration(seconds: 95);
  static const Duration _minimumRecordedBeforeSilenceEnd = Duration(seconds: 42);
  static const Duration _rideStallPollInterval = Duration(seconds: 8);

  static const int _epsSpeedKph = 1;
  static const double _epsRpm = 28;
  static const double _epsLoad = 6;
  static const double _epsCoolantC = 0.9;
  static const double _epsThrottlePct = 3.5;

  static const int _maxLog = 350;

  bool _pollEnabled = false;

  void _startPollTimer() {
    _pollEnabled = true;
    _elm.stopKeepAlive();
    _scheduleNextPoll();
  }

  void _stopPollTimer() {
    _pollEnabled = false;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _scheduleNextPoll() {
    _pollTimer?.cancel();
    if (!_pollEnabled || !_elm.isConnected) return;
    _pollTimer = Timer(const Duration(milliseconds: 40), () async {
      if (!_pollEnabled || !_elm.isConnected) return;
      try {
        await _pollOnce();
      } catch (e) {
        if (mounted) {
          setState(() => _status = 'Poll retrying — ${_friendlyError(e)}');
        }
      }
      if (mounted && _pollEnabled && _elm.isConnected) _scheduleNextPoll();
    });
  }

  Future<void> _openTroubleCodes() async {
    if (!_elm.isConnected || _busy) return;
    _stopPollTimer();
    _elm.startKeepAlive(interval: const Duration(seconds: 8));
    try {
      await ObdTroubleCodesScreen.open(context, elm: _elm);
    } finally {
      if (mounted) _startPollTimer();
    }
  }

  Future<void> _finishRidePersist({
    bool endedByStaleTelemetry = false,
    _ObdGaugeSnapshot? stalledTelemetryFrame,
  }) async {
    final session = _rideSession;
    _rideSession = null;
    if (session == null) return;

    final rec = session.finish(
      endedAt: DateTime.now(),
      adapterLabel: _rideAdapterLabel,
    );
    final keep = rec.sampleCount >= 3 ||
        rec.duration.inSeconds >= 8 ||
        rec.maxSpeedKph > 5 ||
        rec.maxRpm > 500;

    if (!keep) {
      _awaitingTelemetryResume = false;
      _freezeAtSilentTripEnd = null;
      return;
    }
    try {
      await RideDb.instance.insertRide(rec);
      unawaited(
        CommuteTracker.instance.endLeg().then(
          (_) => CorridorStore.instance.refresh(silent: true),
        ),
      );
    } catch (e, stack) {
      debugPrint('RideDb.insertRide failed: $e\n$stack');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save ride summary: $e')),
      );
      _awaitingTelemetryResume = false;
      _freezeAtSilentTripEnd = null;
      return;
    }

    if (endedByStaleTelemetry && mounted) {
      setState(
        () => _status =
            'Trip saved — telemetry paused (usually ignition OFF or ECU sleep). Wake the car / restart engine '
            'to begin a new trip while staying connected.',
      );
    }

    if (endedByStaleTelemetry && _elm.isConnected && stalledTelemetryFrame != null) {
      _awaitingTelemetryResume = true;
      _freezeAtSilentTripEnd = stalledTelemetryFrame;
    } else {
      _awaitingTelemetryResume = false;
      _freezeAtSilentTripEnd = null;
    }
  }

  _ObdGaugeSnapshot _snapshotGauges() {
    return _ObdGaugeSnapshot(
      speed: _speedKph,
      rpm: _rpm,
      loadPct: _engineLoadPct,
      coolantC: _coolantTempC,
      throttlePct: _throttlePct,
    );
  }

  /// Call whenever a fresh [RideSession] begins (Bluetooth connect or post-stall resume).
  void _resetMotionAnchorsForNewTrip() {
    _motionPrevSpeed = null;
    _motionPrevRpm = null;
    _motionPrevLoad = null;
    _motionPrevCoolant = null;
    _motionPrevThrottle = null;
    _lastTelemetryMotionAt = DateTime.now();
  }

  void _observePidMotionAgainstPreviousPoll() {
    if (_rideSession == null) return;

    bool tick = false;
    final s = _speedKph;
    final r = _rpm;
    final load = _engineLoadPct;
    final c = _coolantTempC;
    final th = _throttlePct;

    if (!_ObdGaugeSnapshot.sameishInt(s, _motionPrevSpeed, _epsSpeedKph)) tick = true;
    if (!_ObdGaugeSnapshot.sameishDouble(r, _motionPrevRpm, _epsRpm)) tick = true;
    if (!_ObdGaugeSnapshot.sameishDouble(load, _motionPrevLoad, _epsLoad)) tick = true;
    if (!_ObdGaugeSnapshot.sameishDouble(c, _motionPrevCoolant, _epsCoolantC)) tick = true;
    if (!_ObdGaugeSnapshot.sameishDouble(th, _motionPrevThrottle, _epsThrottlePct)) tick = true;

    if (tick) _lastTelemetryMotionAt = DateTime.now();

    _motionPrevSpeed = s ?? _motionPrevSpeed;
    _motionPrevRpm = r ?? _motionPrevRpm;
    _motionPrevLoad = load ?? _motionPrevLoad;
    _motionPrevCoolant = c ?? _motionPrevCoolant;
    _motionPrevThrottle = th ?? _motionPrevThrottle;
  }

  bool _looksLikeTelemetryResumedAfterStale() {
    final frozen = _freezeAtSilentTripEnd;
    if (frozen == null) return false;
    return frozen.gateMeaningfullyChanged(_snapshotGauges());
  }

  void _attemptResumeRideAfterSilentEnd() {
    if (!_elm.isConnected || !_awaitingTelemetryResume) return;
    if (_freezeAtSilentTripEnd == null || _rideSession != null) return;
    if (!_looksLikeTelemetryResumedAfterStale()) return;

    _awaitingTelemetryResume = false;
    _freezeAtSilentTripEnd = null;
    _rideSession = RideSession();
    _resetMotionAnchorsForNewTrip();
    unawaited(CommuteTracker.instance.beginLeg());
    if (mounted) {
      setState(
        () => _status =
            'Recording new trip — telemetry is updating again. Drive safely.',
      );
    }
  }

  void _evaluateSilentTelemetryTripEnd() {
    if (!_elm.isConnected) return;

    /// Only auto-close while we are accumulating a ride, not already waiting on resume.
    final session = _rideSession;
    if (session == null || _awaitingTelemetryResume) return;

    final now = DateTime.now();
    if (now.difference(session.startedAt) < _minimumRecordedBeforeSilenceEnd) return;

    if (now.difference(_lastTelemetryMotionAt) < _rideSilenceEndsTrip) return;

    final stalledSnap = _snapshotGauges();
    unawaited(_finishRidePersist(endedByStaleTelemetry: true, stalledTelemetryFrame: stalledSnap));
  }

  void _startRideStallWatcher() {
    _rideStallWatcher?.cancel();
    _rideStallWatcher = Timer.periodic(_rideStallPollInterval, (_) {
      try {
        _evaluateSilentTelemetryTripEnd();
      } catch (_) {
        /* non-fatal */
      }
    });
  }

  void _stopRideStallWatcher() {
    _rideStallWatcher?.cancel();
    _rideStallWatcher = null;
  }

  Future<void> _saveDemoRide(String mode) async {
    final rec = mode == 'harsh' ? RideDemo.stressful() : RideDemo.smooth();
    try {
      await RideDb.instance.insertRide(rec);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Demo ride saved — open Last ride to view')),
      );
    } catch (e, stack) {
      debugPrint('Demo insert failed: $e\n$stack');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Demo save failed: $e')),
      );
    }
  }

  String? _adapterShortLabel(BluetoothDevice? d) {
    if (d == null) return null;
    final n = (d.name ?? '').trim();
    if (n.isEmpty) return d.address;
    return '$n · ${d.address}';
  }

  @override
  void initState() {
    super.initState();
    LocationStore.instance.start();
    // Android 12+ requires BLUETOOTH_CONNECT before BluetoothAdapter.getBondedDevices().
    // Never touch the adapter until runtime permissions are granted (avoids native crash).
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _bootstrapAndroidBt(),
      );
    }
  }

  Future<void> _bootstrapAndroidBt() async {
    final ok = await _ensureAndroidPermissions();
    if (!mounted || !ok) return;
    if (!await Permission.bluetoothConnect.isGranted) return;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await _loadBonded();
  }

  @override
  void dispose() {
    _stopRideStallWatcher();
    _stopPollTimer();
    _lineSub?.cancel();
    _elm.dispose();
    super.dispose();
  }

  Future<void> _loadBonded() async {
    if (!Platform.isAndroid) return;
    if (!await Permission.bluetoothConnect.isGranted) {
      if (mounted) {
        setState(
          () => _status =
              'Bluetooth permission missing — allow “Nearby devices” / Bluetooth for Momentum, then tap refresh.',
        );
      }
      return;
    }
    try {
      final list = await FlutterBluetoothSerial.instance.getBondedDevices();
      if (!mounted) return;
      setState(() {
        _bonded = list;
        _selected = list.isNotEmpty ? list.first : null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _status = 'Could not load paired devices: $e');
      }
    }
  }

  Future<bool> _ensureAndroidPermissions() async {
    if (!Platform.isAndroid) return true;

    // Order matters: CONNECT must be granted before any BluetoothAdapter call (getBondedDevices, etc.).
    var connect = await Permission.bluetoothConnect.status;
    if (!connect.isGranted) {
      connect = await Permission.bluetoothConnect.request();
    }
    if (!connect.isGranted) {
      if (mounted) {
        setState(
          () => _status =
              'Allow Bluetooth / “Nearby devices” for Momentum (required on Android 12+). Open app settings if you chose “Don’t allow”.',
        );
      }
      return false;
    }

    var scan = await Permission.bluetoothScan.status;
    if (!scan.isGranted) {
      scan = await Permission.bluetoothScan.request();
    }
    // Paired-only flow can work without SCAN on many devices; don’t block if user denies.

    await Future<void>.delayed(const Duration(milliseconds: 150));
    return true;
  }

  Future<void> _ensureBluetoothOn() async {
    final enabled = await FlutterBluetoothSerial.instance.isEnabled ?? false;
    if (!enabled) {
      await FlutterBluetoothSerial.instance.requestEnable();
    }
  }

  void _appendLog(String line) {
    if (!mounted) return;
    var speed = _speedKph;
    var rpm = _rpm;
    var load = _engineLoadPct;
    var coolant = _coolantTempC;
    var intake = _intakeTempC;
    var throttle = _throttlePct;
    var battery = _batteryVolts;
    var fuel = _fuelLevelPct;
    var maf = _mafGs;
    var stft = _shortFuelTrimPct;
    var ltft = _longFuelTrimPct;
    var timing = _timingAdvanceDeg;
    var o2 = _o2Volts;
    var checkEngine = _checkEngineOn;
    var codes = _storedCodeCount;
    Set<int>? supported;
    final s = parseSpeedKph(line);
    if (s != null) speed = s;
    final r = parseRpm(line);
    if (r != null) rpm = r;
    final l = parseEngineLoadPct(line);
    if (l != null) load = l;
    final c = parseCoolantTempC(line);
    if (c != null) coolant = c;
    final i = parseIntakeTempC(line);
    if (i != null) intake = i;
    final t = parseThrottlePct(line);
    if (t != null) throttle = t;
    final volts = parseBatteryVolts(line);
    if (volts != null) battery = volts;
    final level = parseFuelLevelPct(line);
    if (level != null) fuel = level;
    final air = parseMafGs(line);
    if (air != null) maf = air;
    final shortTrim = parseFuelTrimPct(line, 0x06);
    if (shortTrim != null) stft = shortTrim;
    final longTrim = parseFuelTrimPct(line, 0x07);
    if (longTrim != null) ltft = longTrim;
    final advance = parseTimingAdvanceDeg(line);
    if (advance != null) timing = advance;
    final oxygen = parseO2Volts(line);
    if (oxygen != null) o2 = oxygen;
    final lamp = parseCheckEngine(line);
    if (lamp != null) {
      checkEngine = lamp.on;
      codes = lamp.count;
    }
    final pids = parseSupportedPids(line);
    if (pids != null) supported = pids;
    final now = DateTime.now();
    if (s != null) {
      final isHarsh = _updateHarshBraking(s, now);
      if (isHarsh) _lastHarshBrakingAt = now;
    }
    final harshBraking = _isHarshBrakingNow(now);
    setState(() {
      final ts = now.toIso8601String();
      _log.add('$ts  $line');
      if (_log.length > _maxLog) {
        _log.removeRange(0, _log.length - _maxLog);
      }
      _speedKph = speed;
      _rpm = rpm;
      _engineLoadPct = load;
      _coolantTempC = coolant;
      _intakeTempC = intake;
      _throttlePct = throttle;
      _batteryVolts = battery;
      _fuelLevelPct = fuel;
      _mafGs = maf;
      _shortFuelTrimPct = stft;
      _longFuelTrimPct = ltft;
      _timingAdvanceDeg = timing;
      _o2Volts = o2;
      _checkEngineOn = checkEngine;
      _storedCodeCount = codes;
      _harshBraking = harshBraking;
    });
    ObdLiveStore.instance.updateFromObd(
      connected: _elm.isConnected,
      speed: speed,
      rpm: rpm,
      engineLoadPct: load,
      coolantTempC: coolant,
      intakeTempC: intake,
      throttlePct: throttle,
      batteryVolts: battery,
      fuelLevelPct: fuel,
      mafGs: maf,
      shortFuelTrimPct: stft,
      longFuelTrimPct: ltft,
      timingAdvanceDeg: timing,
      o2Volts: o2,
      checkEngineOn: checkEngine,
      storedCodeCount: codes,
      supportedPids: supported,
      harshBraking: harshBraking,
    );
  }

  bool _updateHarshBraking(int speedKph, DateTime now) {
    final prevSpeed = _lastSpeedForBrake;
    final prevAt = _lastSpeedAt;
    _lastSpeedForBrake = speedKph;
    _lastSpeedAt = now;
    if (prevSpeed == null || prevAt == null || speedKph >= prevSpeed) {
      return false;
    }
    final dtSec = now.difference(prevAt).inMilliseconds / 1000.0;
    if (dtSec < 0.2) return false;
    final dvMs = (speedKph - prevSpeed) / 3.6;
    final accelMs2 = dvMs / dtSec;
    return accelMs2 <= -3.0;
  }

  bool _isHarshBrakingNow(DateTime now) {
    final last = _lastHarshBrakingAt;
    if (last == null) return false;
    return now.difference(last) <= const Duration(seconds: 3);
  }

  String _friendlyError(Object error) {
    final raw = error.toString();
    final compact = raw
        .replaceAll('\n', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final lower = compact.toLowerCase();
    if (lower.contains('timeout')) {
      return 'connection timed out';
    }
    if (lower.contains('future not completed')) {
      return 'adapter did not respond in time';
    }
    if (lower.contains('socket might closed') ||
        lower.contains('read failed')) {
      return 'bluetooth socket closed during connect';
    }
    if (lower.contains('permission')) {
      return 'bluetooth permission denied';
    }
    if (compact.isEmpty) return 'unknown error';
    return compact.length > 90 ? '${compact.substring(0, 87)}...' : compact;
  }

  /// Skips a PID the car already said it does not support.
  Future<void> _ask(String command, [int? pid, Duration? timeout]) async {
    if (!_elm.isConnected) return;
    final supported = ObdLiveStore.instance.supportedPids;
    if (pid != null && supported != null && !supported.contains(pid)) return;
    await _elm.writeCommandAndWait(
      command,
      timeout: timeout ?? const Duration(milliseconds: 1600),
    );
  }

  Future<void> _pollOnce() async {
    if (!_elm.isConnected) return;
    if (_polling) return;
    _polling = true;
    try {
      if (!_supportRequested) {
        _supportRequested = true;
        await _ask('0100', null, const Duration(seconds: 8));
      }
      // Speed, rpm, load, and throttle every pass. One extra sensor rotates in.
      await _ask('010D', 0x0D);
      await _ask('010C', 0x0C);
      await _ask('0104', 0x04);
      await _ask('0111', 0x11);
      const slow = <(String, int?)>[
        ('0105', 0x05),
        ('010F', 0x0F),
        ('0101', 0x01),
        ('0106', 0x06),
        ('0107', 0x07),
        ('010E', 0x0E),
        ('0110', 0x10),
        ('0114', 0x14),
        ('012F', 0x2F),
        ('ATRV', null),
      ];
      final extra = slow[_slowCursor % slow.length];
      _slowCursor++;
      await _ask(extra.$1, extra.$2);
      // Heartbeat update even if the ECU returns same values.
      if (mounted) {
        ObdLiveStore.instance.updateFromObd(
          connected: true,
          speed: _speedKph,
          rpm: _rpm,
          engineLoadPct: _engineLoadPct,
          coolantTempC: _coolantTempC,
          intakeTempC: _intakeTempC,
          throttlePct: _throttlePct,
          harshBraking: _harshBraking,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (!mounted || !_elm.isConnected) return;

      _attemptResumeRideAfterSilentEnd();
      _observePidMotionAgainstPreviousPoll();

      final session = _rideSession;
      if (session != null) {
        session.ingestPollSnapshot(
          now: DateTime.now(),
          speedKph: _speedKph,
          rpm: _rpm,
          engineLoadPct: _engineLoadPct,
          throttlePct: _throttlePct,
          coolantTempC: _coolantTempC,
          intakeTempC: _intakeTempC,
        );
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _connect() async {
    if (!Platform.isAndroid) return;
    final dev = _selected;
    if (dev == null || dev.address.isEmpty) {
      setState(
        () => _status =
            'Pick a paired OBD adapter (pair it in Android Bluetooth settings first).',
      );
      return;
    }

    setState(() {
      _busy = true;
      _status = 'Connecting…';
    });

    try {
      if (!await _ensureAndroidPermissions()) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await _ensureBluetoothOn();

      await _lineSub?.cancel();
      _stopPollTimer();

      _elm.onDisconnected = () {
        if (!mounted) return;
        _stopRideStallWatcher();
        _stopPollTimer();
        _awaitingTelemetryResume = false;
        _freezeAtSilentTripEnd = null;
        unawaited(_finishRidePersist());
        _rideAdapterLabel = null;
        ObdLiveStore.instance.updateFromObd(
          connected: false,
          speed: null,
          rpm: null,
        );
        setState(() {
          _status =
              'Bluetooth link closed (dongle disconnected). Often: ignition OFF, adapter sleep, or out of range. Turn ignition ON and tap Connect again.';
        });
      };

      await _elm.connect(dev.address);

      if (!mounted) return;

      _rideAdapterLabel = _adapterShortLabel(dev);
      _freezeAtSilentTripEnd = null;
      _awaitingTelemetryResume = false;
      _rideSession = RideSession();
      _resetMotionAnchorsForNewTrip();
      _startRideStallWatcher();
      unawaited(CommuteTracker.instance.beginLeg());

      _lineSub = _elm.lines.listen(_appendLog);

      setState(() => _status = 'Connected — initializing ELM327…');
      ObdLiveStore.instance.updateFromObd(
        connected: true,
        speed: _speedKph,
        rpm: _rpm,
        engineLoadPct: _engineLoadPct,
        coolantTempC: _coolantTempC,
        intakeTempC: _intakeTempC,
        throttlePct: _throttlePct,
        harshBraking: _harshBraking,
        adapterLabel: _adapterShortLabel(dev),
      );

      await _elm.writeCommandAndWait('ATZ', timeout: const Duration(seconds: 3));
      await _elm.writeCommandAndWait('ATE0');
      await _elm.writeCommandAndWait('ATL0');
      await _elm.writeCommandAndWait('ATH0');
      await _elm.writeCommandAndWait('ATST96');
      await _elm.writeCommandAndWait('ATAT1');
      await _elm.writeCommandAndWait('ATSP0');

      setState(
        () => _status =
            'Live — polling PIDs. Trip recording runs while gauges keep changing; when ignition turns OFF and '
            'readings go flat for ~95s, your last trip is saved (Bluetooth can stay on).',
      );
      ObdLiveStore.instance.updateFromObd(
        connected: true,
        speed: _speedKph,
        rpm: _rpm,
        engineLoadPct: _engineLoadPct,
        coolantTempC: _coolantTempC,
        intakeTempC: _intakeTempC,
        throttlePct: _throttlePct,
        harshBraking: _harshBraking,
        adapterLabel: _adapterShortLabel(dev),
      );

      await _pollOnce();
      _startPollTimer();
    } catch (e) {
      _stopRideStallWatcher();
      await _finishRidePersist();
      _rideAdapterLabel = null;
      _awaitingTelemetryResume = false;
      _freezeAtSilentTripEnd = null;
      ObdLiveStore.instance.updateFromObd(
        connected: false,
        speed: null,
        rpm: null,
      );
      if (mounted) {
        setState(() {
          _status = 'Connect failed: ${_friendlyError(e)}';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect() async {
    _stopRideStallWatcher();
    await _finishRidePersist();
    _awaitingTelemetryResume = false;
    _freezeAtSilentTripEnd = null;
    _rideAdapterLabel = null;
    _stopPollTimer();
    await _lineSub?.cancel();
    _lineSub = null;
    _elm.onDisconnected = null;
    await _elm.disconnect(notifyListeners: false);
    if (mounted) {
      setState(() {
        _status = 'Disconnected';
        _speedKph = null;
        _rpm = null;
        _engineLoadPct = null;
        _coolantTempC = null;
        _intakeTempC = null;
        _throttlePct = null;
        _batteryVolts = null;
        _fuelLevelPct = null;
        _mafGs = null;
        _shortFuelTrimPct = null;
        _longFuelTrimPct = null;
        _timingAdvanceDeg = null;
        _o2Volts = null;
        _checkEngineOn = null;
        _storedCodeCount = null;
        _supportRequested = false;
        _harshBraking = false;
        _lastSpeedForBrake = null;
        _lastSpeedAt = null;
        _lastHarshBrakingAt = null;
      });
    }
    ObdLiveStore.instance.updateFromObd(
      connected: false,
      speed: null,
      rpm: null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) {
      return AppRefresh(
        onRefresh: () async {},
        child: ListView(
        physics: AppRefresh.scrollPhysics,
        padding: const EdgeInsets.all(24),
        children: [
          const FadeUp(
            child: Text(
              'Live telemetry is Android-only. Use a paired ELM327, or preview a demo ride.',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => _saveDemoRide('smooth'),
                child: const Text('Demo · smooth'),
              ),
              OutlinedButton(
                onPressed: () => _saveDemoRide('harsh'),
                child: const Text('Demo · harsh'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).push<void>(
                    fadeSlidePageRoute(const LastRideReportScreen()),
                  );
                },
                child: const Text('Last ride'),
              ),
            ],
          ),
        ],
      ),
      );
    }

    final live = _elm.isConnected;
    return AppRefresh(
      onRefresh: () async {
        await LocationStore.instance.refresh();
        if (Platform.isAndroid) await _loadBonded();
      },
      child: ListView(
      physics: AppRefresh.scrollPhysics,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        FadeUp(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionLabel('Adapter'),
                    const SizedBox(height: 6),
                    Text(
                      live ? 'Instrument cluster' : 'Standby',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Trouble codes',
                onPressed: _busy
                    ? null
                    : () async {
                        if (!live) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Connect the adapter first.')),
                          );
                          return;
                        }
                        await _openTroubleCodes();
                      },
                icon: Icon(
                  Icons.report_gmailerrorred_outlined,
                  color: _checkEngineOn == true
                      ? MomentumColors.bad
                      : (live ? MomentumColors.paper : MomentumColors.muted),
                ),
              ),
              IconButton(
                tooltip: 'Last ride',
                onPressed: () {
                  Navigator.of(context).push<void>(
                    fadeSlidePageRoute(const LastRideReportScreen()),
                  );
                },
                icon: const Icon(Icons.history, color: MomentumColors.muted),
              ),
              PopupMenuButton<String>(
                onSelected: (v) => unawaited(_saveDemoRide(v)),
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'smooth', child: Text('Demo · smooth')),
                  PopupMenuItem(value: 'harsh', child: Text('Demo · harsh')),
                ],
                icon: const Icon(Icons.more_horiz, color: MomentumColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: Material(
            color: MomentumColors.raised,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              onTap: () => Navigator.of(context).push<void>(
                fadeSlidePageRoute(const DriveClusterScreen()),
              ),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: MomentumColors.hairline),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.stay_current_landscape, size: 16, color: MomentumColors.paper),
                    SizedBox(width: 8),
                    Text(
                      'CAR VIEW',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.4,
                        color: MomentumColors.paper,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FadeUp(
          delay: const Duration(milliseconds: 40),
          child: AppPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<BluetoothDevice>(
                          isExpanded: true,
                          value: _selected != null &&
                                  _bonded.any((d) => d.address == _selected!.address)
                              ? _selected
                              : null,
                          hint: const Text('Paired adapter'),
                          dropdownColor: MomentumColors.raised,
                          items: _bonded
                              .map(
                                (d) => DropdownMenuItem(
                                  value: d,
                                  child: Text(
                                    '${d.name ?? 'OBD'}  ${d.address}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: live
                              ? null
                              : (d) => setState(() => _selected = d),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _busy ? null : _bootstrapAndroidBt,
                      icon: const Icon(Icons.refresh, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _busy || live ? null : _connect,
                        child: Text(_busy ? 'Linking…' : 'Connect'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: live ? _disconnect : null,
                        child: const Text('Disconnect'),
                      ),
                    ),
                  ],
                ),
                if (_status != null) ...[
                  const SizedBox(height: 12),
                  Text(_status!, style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeUp(
          delay: const Duration(milliseconds: 80),
          child: AppPanel(
            accent: live ? MomentumColors.accent : null,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: MetricReadout(
                        label: 'Speed',
                        value: _speedKph?.toString() ?? '—',
                        unit: 'km/h',
                      ),
                    ),
                    Container(width: 1, height: 56, color: MomentumColors.hairline),
                    const SizedBox(width: 18),
                    Expanded(
                      child: MetricReadout(
                        label: 'Engine',
                        value: _rpm?.toStringAsFixed(0) ?? '—',
                        unit: 'rpm',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _barRow('Load', _engineLoadPct, 100, '%'),
                const SizedBox(height: 12),
                _barRow('Throttle', _throttlePct, 100, '%'),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: MetricReadout(
                        compact: true,
                        label: 'Coolant',
                        value: _coolantTempC?.toStringAsFixed(0) ?? '—',
                        unit: '°C',
                      ),
                    ),
                    Expanded(
                      child: MetricReadout(
                        compact: true,
                        label: 'Intake',
                        value: _intakeTempC?.toStringAsFixed(0) ?? '—',
                        unit: '°C',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ListenableBuilder(
                  listenable: LocationStore.instance,
                  builder: (context, _) {
                    final gps = LocationStore.instance;
                    return MetricReadout(
                      compact: true,
                      label: 'GPS speed',
                      value: gps.speedKph?.toString() ?? '—',
                      unit: gps.error != null ? 'off' : 'km/h',
                    );
                  },
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      fadeSlidePageRoute(const ObdSensorsScreen()),
                    ),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Sensors'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: ObdLiveStore.instance,
          builder: (context, _) {
            final notices = ObdLiveStore.instance.notices;
            final alert = notices.isNotEmpty;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: alert ? const Color(0xFF3A1612) : MomentumColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: alert ? MomentumColors.bad.withValues(alpha: 0.55) : MomentumColors.hairline,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: LiveDot(live: alert, size: 8),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      !live
                          ? 'Connect to hear from the car'
                          : notices.isEmpty
                              ? 'All quiet'
                              : notices.join('\n'),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: alert ? MomentumColors.bad : MomentumColors.paper,
                      ),
                    ),
                  ),
                  Text(
                    _rideSession != null ? 'RECORDING' : 'IDLE',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        const SectionLabel('Bus'),
        const SizedBox(height: 8),
        Container(
          height: 168,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: const Color(0xFF08090B),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MomentumColors.hairline),
          ),
          child: _log.isEmpty
              ? const Center(
                  child: Text(
                    'Waiting for frames',
                    style: TextStyle(color: MomentumColors.muted, fontSize: 13),
                  ),
                )
              : ListView.builder(
                  reverse: true,
                  itemCount: _log.length,
                  itemBuilder: (_, i) {
                    final line = _log[_log.length - 1 - i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        line,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: Color(0xFF9AA38C),
                          height: 1.35,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
    );
  }

  Widget _barRow(String label, double? value, double max, String unit) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SectionLabel(label),
            const Spacer(),
            Text(
              value == null ? '—' : '${value.toStringAsFixed(0)}$unit',
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ThinBar(value: value == null ? 0 : value / max),
      ],
    );
  }
}

/// Immutable gauge frame for comparing successive poll snapshots (frozen ECU vs live again).
class _ObdGaugeSnapshot {
  const _ObdGaugeSnapshot({
    required this.speed,
    required this.rpm,
    required this.loadPct,
    required this.coolantC,
    required this.throttlePct,
  });

  final int? speed;
  final double? rpm;
  final double? loadPct;
  final double? coolantC;
  final double? throttlePct;

  static bool sameishInt(int? a, int? b, int eps) {
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    return (a - b).abs() < eps;
  }

  static bool sameishDouble(double? a, double? b, double eps) {
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    return (a - b).abs() < eps;
  }

  bool gateMeaningfullyChanged(_ObdGaugeSnapshot live) {
    if (_meaningfulGaugeMove(speed?.toDouble(), live.speed?.toDouble(), resumeThSpeedKph)) return true;
    if (_meaningfulGaugeMove(rpm, live.rpm, resumeThRpm)) return true;
    if (_meaningfulGaugeMove(loadPct, live.loadPct, resumeThLoad)) return true;
    if (_meaningfulGaugeMove(coolantC, live.coolantC, resumeThCoolantC)) return true;
    if (_meaningfulGaugeMove(throttlePct, live.throttlePct, resumeThThrottlePct)) return true;
    return false;
  }

  /// Enough change vs the stalled frame to treat as ECM / ignition waking up again (tunable).
  static const double resumeThSpeedKph = 10;
  static const double resumeThRpm = 85;
  static const double resumeThLoad = 15;
  static const double resumeThCoolantC = 3;
  static const double resumeThThrottlePct = 10;

  /// True when the live PID clearly diverged vs the stalled frame, or gauges reappear.
  static bool _meaningfulGaugeMove(double? stalled, double? live, double th) {
    if (stalled != null && live != null && (stalled - live).abs() >= th) return true;
    final stalledNull = stalled == null;
    final liveNull = live == null;
    if ((!stalledNull && liveNull) || (stalledNull && !liveNull)) return true;
    return false;
  }
}