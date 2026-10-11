import 'package:geolocator/geolocator.dart';

import '../../live/location_store.dart';
import '../db/commute_db.dart';
import '../models/detected_route.dart';
import 'places_service.dart';

/// Captures trip endpoints and clusters them into learned corridors.
class CommuteTracker {
  CommuteTracker._();
  static final CommuteTracker instance = CommuteTracker._();

  double? _originLat;
  double? _originLng;
  String? _originName;
  DateTime? _startedAt;

  Future<void> beginLeg() async {
    try {
      await LocationStore.instance.refresh();
      final p = LocationStore.instance.position;
      if (p == null) return;
      _originLat = p.latitude;
      _originLng = p.longitude;
      _startedAt = DateTime.now();
      _originName = await PlacesService.instance.reverseGeocode(
        p.latitude,
        p.longitude,
      );
    } catch (_) {
      // GPS optional — a later endLeg with no origin is a no-op.
    }
  }

  Future<void> endLeg() async {
    final oLat = _originLat;
    final oLng = _originLng;
    final started = _startedAt;
    final oName = _originName;
    _originLat = null;
    _originLng = null;
    _startedAt = null;
    _originName = null;
    if (oLat == null || oLng == null || started == null) return;

    try {
      await LocationStore.instance.refresh();
      final p = LocationStore.instance.position;
      if (p == null) return;
      final km = Geolocator.distanceBetween(
            oLat,
            oLng,
            p.latitude,
            p.longitude,
          ) /
          1000;
      if (km < 0.8) return;
      final destName = await PlacesService.instance.reverseGeocode(
        p.latitude,
        p.longitude,
      );
      await CommuteDb.instance.insertLeg(
        startedAt: started,
        endedAt: DateTime.now(),
        originLat: oLat,
        originLng: oLng,
        originName: oName ?? 'Trip start',
        destLat: p.latitude,
        destLng: p.longitude,
        destName: destName,
        source: 'obd',
      );
    } catch (_) {}
  }

  Future<void> recordNamedLeg({
    required String originName,
    required String destName,
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
    String source = 'search',
  }) async {
    final km = Geolocator.distanceBetween(
          originLat,
          originLng,
          destLat,
          destLng,
        ) /
        1000;
    if (km < 0.7) return;
    final now = DateTime.now();
    await CommuteDb.instance.insertLeg(
      startedAt: now.subtract(const Duration(minutes: 1)),
      endedAt: now,
      originLat: originLat,
      originLng: originLng,
      originName: originName,
      destLat: destLat,
      destLng: destLng,
      destName: destName,
      source: source,
    );
  }

  Future<List<DetectedRoute>> learned() => CommuteDb.instance.detectRoutes();
}
