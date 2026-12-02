/// Turns real driving paths plus weather into the route cards.
library;

import 'dart:developer' as developer;
import 'dart:math' as math;

import '../../api/momentum_api.dart';
import '../models/route_model.dart';
import 'osrm_route_service.dart';
import 'weather_service.dart';

class RouteService {
  RouteService._();
  static final RouteService instance = RouteService._();

  Future<List<RouteOption>> fetchRoutes({
    required MomentumApi api,
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
    required String originName,
    required String destName,
  }) async {
    final weatherFuture = WeatherService.instance.fetchWeather(lat: originLat, lng: originLng);
    final roadsFuture = OsrmRouteService.instance.routes(
      originLat: originLat,
      originLng: originLng,
      destLat: destLat,
      destLng: destLng,
    );
    final tipFuture = _drivingTip(api, originLat, originLng, destLat, destLng);

    final weather = await weatherFuture;
    final roads = _distinct(await roadsFuture);
    final tip = await tipFuture;

    if (roads.isEmpty) {
      return [
        _estimate(
          originLat: originLat,
          originLng: originLng,
          destLat: destLat,
          destLng: destLng,
          originName: originName,
          destName: destName,
          weather: weather,
          tip: tip,
        ),
      ];
    }

    final labeled = _label(roads);
    final safety = _safety(weather);
    final minEta = roads.map((r) => r.etaMinutes).reduce(math.min);
    final maxEta = roads.map((r) => r.etaMinutes).reduce(math.max);
    final fuels = {for (final r in roads) r: _liters(r)};
    final minFuel = fuels.values.reduce(math.min);
    final maxFuel = fuels.values.reduce(math.max);

    final options = <RouteOption>[];
    for (final entry in labeled.entries) {
      final road = entry.key;
      final type = entry.value;
      final names = _names(type, roads.length);
      final speed = road.distanceKm / (road.etaMinutes / 60);
      final traffic = _traffic(speed, road.etaMinutes - minEta);
      final fuel = fuels[road]!;
      final smart = _smart(
        eta: road.etaMinutes,
        minEta: minEta,
        maxEta: maxEta,
        fuel: fuel,
        minFuel: minFuel,
        maxFuel: maxFuel,
        safety: safety,
      );
      options.add(RouteOption(
        type: type,
        title: names.$1,
        subtitle: names.$2,
        distanceKm: road.distanceKm,
        etaMinutes: road.etaMinutes,
        weather: weather,
        traffic: traffic,
        vehicleRec: VehicleRecommendation.prototype(),
        safetyScore: safety,
        smartScore: smart,
        fuelEfficiencyLabel: _fuelLabel(road.distanceKm, fuel),
        drivingTip: _tip(type, tip, weather),
        originName: originName,
        destName: destName,
        path: road.points,
      ));
    }

    const order = {
      RouteType.fastest: 0,
      RouteType.eco: 1,
      RouteType.leastTraffic: 2,
      RouteType.recommended: 3,
    };
    options.sort((a, b) => order[a.type]!.compareTo(order[b.type]!));
    return options;
  }

  /// Fastest is the shortest time. Eco is a different path that uses less
  /// fuel. Quieter is a different path that takes at least 8% longer.
  /// A path that is worse on both time and fuel is left off the list.
  Map<RoadPath, RouteType> _label(List<RoadPath> roads) {
    final fastest = roads.reduce(
      (a, b) => a.etaMinutes < b.etaMinutes ||
              (a.etaMinutes == b.etaMinutes && a.distanceKm <= b.distanceKm)
          ? a
          : b,
    );
    final eco = roads.reduce((a, b) => _liters(a) <= _liters(b) ? a : b);
    final slowest = roads.reduce((a, b) => a.etaMinutes >= b.etaMinutes ? a : b);

    final out = <RoadPath, RouteType>{fastest: RouteType.fastest};

    final ecoDistinct = !identical(eco, fastest) && _liters(eco) <= _liters(fastest) * 0.96;
    if (ecoDistinct) out[eco] = RouteType.eco;

    final slower = !identical(slowest, fastest) &&
        slowest.etaMinutes >= (fastest.etaMinutes * 1.08).round() &&
        !out.containsKey(slowest);
    if (slower) out[slowest] = RouteType.leastTraffic;
    return out;
  }

  (String, String) _names(RouteType type, int count) => switch (type) {
        RouteType.fastest => (
            'Fastest',
            count == 1 ? 'Only path' : 'Least time',
          ),
        RouteType.eco => ('Eco', 'Less fuel'),
        RouteType.leastTraffic => ('Quieter', 'Slower'),
        RouteType.recommended => ('Recommended', 'Time and fuel'),
      };

  String _tip(RouteType type, String? serverTip, WeatherInfo weather) {
    final base = switch (type) {
      RouteType.fastest => 'Shortest time.',
      RouteType.eco => 'Uses less fuel than the fastest path.',
      RouteType.leastTraffic => 'Takes longer than the fastest path.',
      RouteType.recommended => serverTip ?? 'Best mix of time and fuel.',
    };
    if (weather.isRaining) return '$base Rain on this trip, so leave extra time.';
    return base;
  }

  RouteOption _estimate({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
    required String originName,
    required String destName,
    required WeatherInfo weather,
    required String? tip,
  }) {
    final straight = _haversineKm(originLat, originLng, destLat, destLng);
    final km = math.max(straight * 1.3, 0.1);
    final eta = ((km / 35) * 60).round().clamp(1, 300);
    return RouteOption(
      type: RouteType.recommended,
      title: 'Driving',
      subtitle: 'Estimate',
      distanceKm: km,
      etaMinutes: eta,
      weather: weather,
      traffic: _traffic(35, 0),
      vehicleRec: VehicleRecommendation.prototype(),
      safetyScore: _safety(weather),
      smartScore: _safety(weather),
      fuelEfficiencyLabel: _fuelLabel(km, _liters(RoadPath(distanceKm: km, etaMinutes: eta, points: const []))),
      drivingTip: tip ?? 'Time is an estimate.',
      originName: originName,
      destName: destName,
    );
  }

  Future<String?> _drivingTip(
    MomentumApi api,
    double originLat,
    double originLng,
    double destLat,
    double destLng,
  ) async {
    try {
      final insights = await api.routeInsights(
        destLat: destLat,
        destLng: destLng,
        originLat: originLat,
        originLng: originLng,
      );
      final tip = insights['driving_tip']?.toString().trim();
      if (tip == null || tip.isEmpty) return null;
      return tip;
    } catch (e, st) {
      developer.log('Route tip skipped: $e', name: 'RouteService', error: e, stackTrace: st);
      return null;
    }
  }

  List<RoadPath> _distinct(List<RoadPath> roads) {
    final kept = <RoadPath>[];
    for (final road in roads) {
      final duplicate = kept.any((other) {
        final dist = (road.distanceKm - other.distanceKm).abs();
        final time = (road.etaMinutes - other.etaMinutes).abs();
        return dist < math.max(0.4, other.distanceKm * 0.04) &&
            time <= math.max(1, (other.etaMinutes * 0.04).round());
      });
      if (!duplicate) kept.add(road);
    }
    return kept;
  }

  double _liters(RoadPath road) {
    if (road.distanceKm <= 0) return 0;
    final speed = road.distanceKm / (math.max(road.etaMinutes, 1) / 60);
    final crawl = speed < 40 ? (40 - speed) * 0.12 : 0;
    final fast = speed > 80 ? (speed - 80) * 0.08 : 0;
    return road.distanceKm * (6.5 + crawl + fast) / 100;
  }

  int _smart({
    required int eta,
    required int minEta,
    required int maxEta,
    required double fuel,
    required double minFuel,
    required double maxFuel,
    required int safety,
  }) {
    final timePart = maxEta == minEta ? 100.0 : 100 * (maxEta - eta) / (maxEta - minEta);
    final fuelPart = maxFuel == minFuel ? 100.0 : 100 * (maxFuel - fuel) / (maxFuel - minFuel);
    return (0.55 * timePart + 0.30 * fuelPart + 0.15 * safety).round().clamp(0, 100);
  }

  int _safety(WeatherInfo weather) {
    var score = 100;
    if (weather.isRaining) score -= 20;
    if (weather.isFoggy) score -= 15;
    if (weather.windKph > 40) score -= 10;
    return score.clamp(30, 100);
  }

  TrafficInfo _traffic(double speedKph, int extraMinutes) {
    final level = speedKph >= 45
        ? TrafficLevel.low
        : speedKph >= 25
            ? TrafficLevel.moderate
            : TrafficLevel.heavy;
    final congestion = ((1 - (speedKph / 70).clamp(0.15, 1.0)) * 100).round();
    return TrafficInfo(
      level: level,
      delayMinutes: extraMinutes.clamp(0, 180),
      congestionPct: congestion,
      description: 'About ${speedKph.round()} km/h on this path',
    );
  }

  String _fuelLabel(double km, double liters) {
    if (km <= 0) return 'Good';
    final per100 = liters / km * 100;
    if (per100 < 7) return 'Excellent';
    if (per100 < 9) return 'Good';
    if (per100 < 12) return 'Fair';
    return 'Poor';
  }

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLon = (lon2 - lon1) * math.pi / 180;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180) *
            math.cos(lat2 * math.pi / 180) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}
