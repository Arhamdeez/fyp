/// Driving paths from the public OSRM router. No API key.
library;

import 'dart:convert';
import 'dart:developer' as developer;

import 'package:http/http.dart' as http;

import '../models/route_model.dart';

class RoadPath {
  const RoadPath({
    required this.distanceKm,
    required this.etaMinutes,
    required this.points,
  });

  final double distanceKm;
  final int etaMinutes;
  final List<MapPoint> points;
}

class OsrmRouteService {
  OsrmRouteService._();
  static final OsrmRouteService instance = OsrmRouteService._();

  static const _timeout = Duration(seconds: 12);

  /// Up to three real driving alternatives between the two points.
  Future<List<RoadPath>> routes({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
  }) async {
    final uri = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/'
      '$originLng,$originLat;$destLng,$destLat',
    ).replace(queryParameters: const {
      'alternatives': '3',
      'overview': 'simplified',
      'geometries': 'geojson',
      'steps': 'false',
    });

    final res = await http
        .get(uri, headers: const {'User-Agent': 'MomentumApp/1.0 (momentum.fyp.app)'})
        .timeout(_timeout);
    if (res.statusCode != 200) {
      developer.log('OSRM ${res.statusCode}', name: 'OsrmRouteService');
      return const [];
    }

    final body = jsonDecode(res.body);
    if (body is! Map || body['code'] != 'Ok') return const [];
    final raw = body['routes'];
    if (raw is! List) return const [];

    final out = <RoadPath>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final meters = (item['distance'] as num?)?.toDouble();
      final seconds = (item['duration'] as num?)?.toDouble();
      if (meters == null || seconds == null || meters < 50) continue;
      final geometry = item['geometry'];
      final coords = geometry is Map ? geometry['coordinates'] : null;
      final points = <MapPoint>[];
      if (coords is List) {
        for (final pair in coords) {
          if (pair is! List || pair.length < 2) continue;
          final lng = (pair[0] as num?)?.toDouble();
          final lat = (pair[1] as num?)?.toDouble();
          if (lat == null || lng == null) continue;
          points.add(MapPoint(lat, lng));
        }
      }
      out.add(RoadPath(
        distanceKm: meters / 1000,
        etaMinutes: (seconds / 60).round().clamp(1, 600),
        points: points,
      ));
    }
    return out;
  }
}
