import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';

/// Live GPS fix, ground speed, and compass-fused heading.
class LocationStore extends ChangeNotifier {
  LocationStore._();
  static final LocationStore instance = LocationStore._();

  StreamSubscription<Position>? _gpsSub;
  StreamSubscription<CompassEvent>? _compassSub;

  Position? position;
  String? error;
  bool loading = false;
  bool listening = false;

  /// Rounded km/h from GNSS, or derived from successive fixes.
  int? speedKph;
  double? headingDeg;
  DateTime? lastFix;

  double? _compassRaw;
  double? _gpsHeading;
  Position? _prev;

  /// N / NE / E … from the fused heading.
  String get headingCardinal {
    final h = headingDeg;
    if (h == null) return '';
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return dirs[((h + 22.5) % 360 / 45).floor()];
  }

  Future<void> start() async {
    if (_gpsSub != null) {
      _listenCompass();
      return;
    }
    loading = true;
    error = null;
    notifyListeners();
    _listenCompass();
    try {
      await _ensureReady();
      final first = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      _onFix(first);
      _gpsSub = Geolocator.getPositionStream(
        locationSettings: _streamSettings(),
      ).listen(
        _onFix,
        onError: (Object e) {
          error = e.toString();
          notifyListeners();
        },
      );
      listening = true;
    } catch (e) {
      error = e.toString().replaceFirst('Bad state: ', '');
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _listenCompass() {
    if (_compassSub != null) return;
    try {
      final stream = FlutterCompass.events;
      if (stream == null) return;
      _compassSub = stream.listen(
        (event) {
          final h = event.heading;
          if (h == null) return;
          final wrapped = (h + 360) % 360;
          _compassRaw = _smoothHeading(_compassRaw, wrapped);
          final shown = headingDeg;
          if (shown != null && _shortestDelta(shown, _compassRaw!) < 1.2) {
            return;
          }
          _publishHeading();
        },
        onError: (_) {},
      );
    } catch (_) {
      // No magnetometer, or plugin not registered on this build.
    }
  }

  /// One-shot refresh; starts the stream if it is not running.
  Future<void> refresh() async {
    if (_gpsSub == null) {
      await start();
      return;
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      _onFix(p);
    } catch (e) {
      error = e.toString().replaceFirst('Bad state: ', '');
      notifyListeners();
    }
  }

  LocationSettings _streamSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: const Duration(milliseconds: 700),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: 0,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );
  }

  void _onFix(Position p) {
    var kph = p.speed >= 0 ? p.speed * 3.6 : null;
    final prev = _prev;
    if ((kph == null || kph < 0.8) && prev != null) {
      final dt = p.timestamp.difference(prev.timestamp).inMilliseconds / 1000;
      if (dt >= 0.4) {
        final metres = Geolocator.distanceBetween(
          prev.latitude,
          prev.longitude,
          p.latitude,
          p.longitude,
        );
        kph = (metres / dt) * 3.6;
      }
    }
    if (kph != null) {
      if (kph < 1.4) kph = 0;
      if (kph > 260) kph = speedKph?.toDouble();
    }
    position = p;
    _prev = p;
    lastFix = DateTime.now();
    speedKph = kph?.round();
    if (p.heading >= 0 && (speedKph ?? 0) >= 8) {
      _gpsHeading = p.heading;
    }
    error = null;
    _publishHeading();
  }

  void _publishHeading() {
    final moving = (speedKph ?? 0) >= 8;
    final next = moving && _gpsHeading != null ? _gpsHeading : _compassRaw;
    if (next == null) {
      notifyListeners();
      return;
    }
    headingDeg = next;
    notifyListeners();
  }

  static double _shortestDelta(double a, double b) {
    var d = (b - a).abs() % 360;
    if (d > 180) d = 360 - d;
    return d;
  }

  /// Shortest-path blend so 359° → 2° does not sweep the long way.
  static double _smoothHeading(double? prev, double incoming) {
    if (prev == null) return incoming;
    var delta = incoming - prev;
    if (delta > 180) delta -= 360;
    if (delta < -180) delta += 360;
    return (prev + delta * 0.28 + 360) % 360;
  }

  Future<void> _ensureReady() async {
    final on = await Geolocator.isLocationServiceEnabled();
    if (!on) throw StateError('Location is off');

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw StateError('Location permission denied');
    }
    if (permission == LocationPermission.deniedForever) {
      throw StateError('Location blocked — enable it in Settings');
    }
  }
}
