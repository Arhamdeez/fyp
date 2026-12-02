import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared live OBD readings from the adapter. Home, Drive, and Sensors listen here.
class ObdLiveStore extends ChangeNotifier {
  ObdLiveStore._();
  static final ObdLiveStore instance = ObdLiveStore._();

  static const _snapshotKey = 'obd_last_snapshot';

  bool elmConnected = false;

  /// Set when a link is up (e.g. `"OBDII · 00:11:22:33:44:55"`).
  String? adapterLabel;
  int? speedKph;
  double? rpm;
  double? engineLoadPct;
  double? coolantTempC;
  double? intakeTempC;
  double? throttlePct;
  double? batteryVolts;
  double? fuelLevelPct;
  double? mafGs;
  double? shortFuelTrimPct;
  double? longFuelTrimPct;
  double? timingAdvanceDeg;
  double? o2Volts;
  bool? checkEngineOn;
  int? storedCodeCount;
  bool harshBraking = false;
  DateTime? lastUpdate;

  /// Last readings kept after the adapter drops, including across an app restart.
  ObdSnapshot? lastSnapshot;
  var _snapshotLoaded = false;
  DateTime? _lastPersistAt;

  Future<void> ensureSnapshot() async {
    if (_snapshotLoaded) return;
    _snapshotLoaded = true;
    final prefs = await SharedPreferences.getInstance();
    lastSnapshot = ObdSnapshot.decode(prefs.getString(_snapshotKey));
    if (lastSnapshot != null) notifyListeners();
  }

  /// PIDs the car said it supports (`01 00`, then `01 20` when that block exists).
  /// Null until the first support reply.
  Set<int>? supportedPids;

  /// Short lines for Live and Home. Empty when nothing needs attention.
  List<String> get notices {
    if (!elmConnected) return const [];
    final lines = <String>[];
    if (checkEngineOn == true) {
      final n = storedCodeCount;
      lines.add(n != null && n > 0 ? 'Check engine is on ($n codes)' : 'Check engine is on');
    }
    if (coolantTempC != null && coolantTempC! >= 105) {
      lines.add('Engine is getting hot');
    }
    if (batteryVolts != null && batteryVolts! < 12.2) {
      lines.add('Battery is weak');
    }
    if (fuelLevelPct != null && fuelLevelPct! <= 15) {
      lines.add('Fuel is low');
    }
    if ((throttlePct ?? 0) >= 65) {
      lines.add('Using fuel hard');
    }
    if (harshBraking) lines.add('Hard stop');
    if (lines.length > 3) return lines.sublist(0, 3);
    return lines;
  }

  /// Numbers for the Sensors page and the Drive detail page.
  List<(String, String)> get sensorRows => [
        ('Speed', speedKph == null ? _gap(0x0D) : '$speedKph km/h'),
        ('Engine speed', rpm == null ? _gap(0x0C) : '${rpm!.toStringAsFixed(0)} rpm'),
        ('Throttle', throttlePct == null ? _gap(0x11) : '${throttlePct!.toStringAsFixed(0)}%'),
        ('Engine load', engineLoadPct == null ? _gap(0x04) : '${engineLoadPct!.toStringAsFixed(0)}%'),
        ('Coolant', coolantTempC == null ? _gap(0x05) : '${coolantTempC!.toStringAsFixed(0)}°C'),
        ('Intake air', intakeTempC == null ? _gap(0x0F) : '${intakeTempC!.toStringAsFixed(0)}°C'),
        ('Fuel level', fuelLevelPct == null ? _gap(0x2F) : '${fuelLevelPct!.toStringAsFixed(0)}%'),
        ('Air flow', mafGs == null ? _gap(0x10) : '${mafGs!.toStringAsFixed(1)} g/s'),
        ('Battery', batteryVolts == null ? 'Waiting' : '${batteryVolts!.toStringAsFixed(1)} V'),
        ('Check engine', _checkEngineLabel()),
        ('Short fuel trim', _trim(shortFuelTrimPct, 0x06)),
        ('Long fuel trim', _trim(longFuelTrimPct, 0x07)),
        (
          'Timing',
          timingAdvanceDeg == null ? _gap(0x0E) : '${timingAdvanceDeg!.toStringAsFixed(0)}°',
        ),
        ('Oxygen sensor', o2Volts == null ? _gap(0x14) : '${o2Volts!.toStringAsFixed(2)} V'),
      ];

  String _gap(int pid) {
    if (!elmConnected) return 'Not recorded';
    final supported = supportedPids;
    if (supported != null && !supported.contains(pid)) return 'Not on this car';
    return 'Waiting';
  }

  String _checkEngineLabel() {
    if (!elmConnected) return 'Not recorded';
    if (supportedPids != null && !supportedPids!.contains(0x01)) return 'Not on this car';
    if (checkEngineOn == null) return 'Waiting';
    if (!checkEngineOn!) return 'Off';
    final n = storedCodeCount;
    return n != null && n > 0 ? 'On · $n codes' : 'On';
  }

  String _trim(double? value, int pid) {
    if (value == null) return _gap(pid);
    final word = value >= 10 ? 'rich' : value <= -10 ? 'lean' : 'normal';
    final sign = value > 0 ? '+' : '';
    return '$sign${value.toStringAsFixed(0)}% · $word';
  }

  /// [adapterLabel] only overwrites when non-null (so poll heartbeats do not clear the name).
  void updateFromObd({
    required bool connected,
    int? speed,
    double? rpm,
    double? engineLoadPct,
    double? coolantTempC,
    double? intakeTempC,
    double? throttlePct,
    double? batteryVolts,
    double? fuelLevelPct,
    double? mafGs,
    double? shortFuelTrimPct,
    double? longFuelTrimPct,
    double? timingAdvanceDeg,
    double? o2Volts,
    bool? checkEngineOn,
    int? storedCodeCount,
    Set<int>? supportedPids,
    bool? harshBraking,
    String? adapterLabel,
  }) {
    elmConnected = connected;
    if (!connected) {
      _remember(force: true);
      speedKph = null;
      this.rpm = null;
      this.engineLoadPct = null;
      this.coolantTempC = null;
      this.intakeTempC = null;
      this.throttlePct = null;
      this.batteryVolts = null;
      this.fuelLevelPct = null;
      this.mafGs = null;
      this.shortFuelTrimPct = null;
      this.longFuelTrimPct = null;
      this.timingAdvanceDeg = null;
      this.o2Volts = null;
      this.checkEngineOn = null;
      this.storedCodeCount = null;
      this.supportedPids = null;
      this.harshBraking = false;
      lastUpdate = null;
      this.adapterLabel = null;
      notifyListeners();
      return;
    }
    if (adapterLabel != null) this.adapterLabel = adapterLabel;
    if (speed != null) speedKph = speed;
    if (rpm != null) this.rpm = rpm;
    if (engineLoadPct != null) this.engineLoadPct = engineLoadPct;
    if (coolantTempC != null) this.coolantTempC = coolantTempC;
    if (intakeTempC != null) this.intakeTempC = intakeTempC;
    if (throttlePct != null) this.throttlePct = throttlePct;
    if (batteryVolts != null) this.batteryVolts = batteryVolts;
    if (fuelLevelPct != null) this.fuelLevelPct = fuelLevelPct;
    if (mafGs != null) this.mafGs = mafGs;
    if (shortFuelTrimPct != null) this.shortFuelTrimPct = shortFuelTrimPct;
    if (longFuelTrimPct != null) this.longFuelTrimPct = longFuelTrimPct;
    if (timingAdvanceDeg != null) this.timingAdvanceDeg = timingAdvanceDeg;
    if (o2Volts != null) this.o2Volts = o2Volts;
    if (checkEngineOn != null) this.checkEngineOn = checkEngineOn;
    if (storedCodeCount != null) this.storedCodeCount = storedCodeCount;
    if (supportedPids != null) this.supportedPids = supportedPids;
    if (harshBraking != null) this.harshBraking = harshBraking;
    lastUpdate = DateTime.now();
    _remember();
    notifyListeners();
  }

  void _remember({bool force = false}) {
    final snap = ObdSnapshot(
      at: DateTime.now(),
      speedKph: speedKph,
      rpm: rpm,
      engineLoadPct: engineLoadPct,
      coolantTempC: coolantTempC,
      fuelLevelPct: fuelLevelPct,
      batteryVolts: batteryVolts,
      checkEngineOn: checkEngineOn,
      storedCodeCount: storedCodeCount,
      shortFuelTrimPct: shortFuelTrimPct,
      longFuelTrimPct: longFuelTrimPct,
    );
    if (!snap.hasData) return;
    lastSnapshot = snap;
    final now = DateTime.now();
    if (!force && _lastPersistAt != null && now.difference(_lastPersistAt!) < const Duration(seconds: 20)) {
      return;
    }
    _lastPersistAt = now;
    unawaited(_persist(snap));
  }

  Future<void> _persist(ObdSnapshot snap) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_snapshotKey, jsonEncode(snap.toJson()));
  }
}

class ObdSnapshot {
  const ObdSnapshot({
    required this.at,
    this.speedKph,
    this.rpm,
    this.engineLoadPct,
    this.coolantTempC,
    this.fuelLevelPct,
    this.batteryVolts,
    this.checkEngineOn,
    this.storedCodeCount,
    this.shortFuelTrimPct,
    this.longFuelTrimPct,
  });

  final DateTime at;
  final int? speedKph;
  final double? rpm;
  final double? engineLoadPct;
  final double? coolantTempC;
  final double? fuelLevelPct;
  final double? batteryVolts;
  final bool? checkEngineOn;
  final int? storedCodeCount;
  final double? shortFuelTrimPct;
  final double? longFuelTrimPct;

  bool get hasData =>
      speedKph != null ||
      rpm != null ||
      engineLoadPct != null ||
      coolantTempC != null ||
      fuelLevelPct != null ||
      batteryVolts != null ||
      checkEngineOn != null;

  Map<String, Object?> toJson() => {
        'at': at.millisecondsSinceEpoch,
        'speed': speedKph,
        'rpm': rpm,
        'load': engineLoadPct,
        'coolant': coolantTempC,
        'fuel': fuelLevelPct,
        'volts': batteryVolts,
        'cel': checkEngineOn,
        'codes': storedCodeCount,
        'trim_s': shortFuelTrimPct,
        'trim_l': longFuelTrimPct,
      };

  static ObdSnapshot? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final m = Map<String, dynamic>.from(decoded);
      final snap = ObdSnapshot(
        at: DateTime.fromMillisecondsSinceEpoch((m['at'] as num?)?.toInt() ?? 0),
        speedKph: (m['speed'] as num?)?.toInt(),
        rpm: (m['rpm'] as num?)?.toDouble(),
        engineLoadPct: (m['load'] as num?)?.toDouble(),
        coolantTempC: (m['coolant'] as num?)?.toDouble(),
        fuelLevelPct: (m['fuel'] as num?)?.toDouble(),
        batteryVolts: (m['volts'] as num?)?.toDouble(),
        checkEngineOn: m['cel'] as bool?,
        storedCodeCount: (m['codes'] as num?)?.toInt(),
        shortFuelTrimPct: (m['trim_s'] as num?)?.toDouble(),
        longFuelTrimPct: (m['trim_l'] as num?)?.toDouble(),
      );
      return snap.hasData ? snap : null;
    } catch (_) {
      return null;
    }
  }
}
