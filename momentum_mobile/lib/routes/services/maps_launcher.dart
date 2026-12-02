/// Opens Google Maps directions for the driving path the user selected.
library;

import 'dart:math' as math;

import 'package:url_launcher/url_launcher.dart';

import '../models/route_model.dart';

abstract final class MapsLauncher {
  MapsLauncher._();

  /// Mobile Maps accepts three via points. They are taken from the selected
  /// road geometry so Fastest, Eco, and Quieter open as different paths.
  static Uri directionsUri({
    double? originLat,
    double? originLng,
    double? destLat,
    double? destLng,
    required String originLabel,
    required String destLabel,
    List<MapPoint> path = const [],
  }) {
    final params = <String, String>{
      'api': '1',
      'travelmode': 'driving',
    };

    final olat = originLat;
    final olng = originLng;
    final dlat = destLat;
    final dlng = destLng;

    if (olat != null && olng != null && dlat != null && dlng != null) {
      params['origin'] = '$olat,$olng';
      params['destination'] = '$dlat,$dlng';
      final via = sampleWaypoints(
        path,
        origin: MapPoint(olat, olng),
        destination: MapPoint(dlat, dlng),
      );
      if (via.isNotEmpty) {
        params['waypoints'] = via
            .map((p) => '${p.lat.toStringAsFixed(5)},${p.lng.toStringAsFixed(5)}')
            .join('|');
      }
    } else {
      params['origin'] = originLabel;
      params['destination'] = destLabel;
    }

    return Uri(
      scheme: 'https',
      host: 'www.google.com',
      path: '/maps/dir/',
      queryParameters: params,
    );
  }

  /// Three points spread along [path], skipping the ends.
  static List<MapPoint> sampleWaypoints(
    List<MapPoint> path, {
    MapPoint? origin,
    MapPoint? destination,
    int maxPoints = 3,
  }) {
    if (path.length < 3 || maxPoints <= 0) return const [];
    final cum = List<double>.filled(path.length, 0);
    for (var i = 1; i < path.length; i++) {
      cum[i] = cum[i - 1] + _km(path[i - 1], path[i]);
    }
    final total = cum.last;
    if (total < 0.8) return const [];

    final fractions = total < 2.5
        ? const [0.5]
        : List<double>.generate(maxPoints, (i) => (i + 1) / (maxPoints + 1));

    final out = <MapPoint>[];
    for (final fraction in fractions) {
      final point = _pointAt(path, cum, total * fraction);
      if (_km(point, path.first) < 0.35) continue;
      if (_km(point, path.last) < 0.35) continue;
      if (origin != null && _km(point, origin) < 0.35) continue;
      if (destination != null && _km(point, destination) < 0.35) continue;
      if (out.any((kept) => _km(kept, point) < 0.35)) continue;
      out.add(point);
    }
    return out;
  }

  static MapPoint _pointAt(List<MapPoint> path, List<double> cum, double target) {
    var index = cum.indexWhere((d) => d >= target);
    if (index <= 0) return path.first;
    if (index < 0) return path.last;
    final span = cum[index] - cum[index - 1];
    if (span <= 0) return path[index];
    final t = ((target - cum[index - 1]) / span).clamp(0.0, 1.0);
    final a = path[index - 1];
    final b = path[index];
    return MapPoint(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t);
  }

  static double _km(MapPoint a, MapPoint b) {
    const r = 6371.0;
    final dLat = _rad(b.lat - a.lat);
    final dLng = _rad(b.lng - a.lng);
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(a.lat)) *
            math.cos(_rad(b.lat)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return r * 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  }

  static double _rad(double deg) => deg * math.pi / 180;

  static Future<bool> openDirections({
    double? originLat,
    double? originLng,
    double? destLat,
    double? destLng,
    required String originLabel,
    required String destLabel,
    List<MapPoint> path = const [],
  }) async {
    final uri = directionsUri(
      originLat: originLat,
      originLng: originLng,
      destLat: destLat,
      destLng: destLng,
      originLabel: originLabel,
      destLabel: destLabel,
      path: path,
    );

    try {
      var launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
      return launched;
    } catch (_) {
      return false;
    }
  }
}
