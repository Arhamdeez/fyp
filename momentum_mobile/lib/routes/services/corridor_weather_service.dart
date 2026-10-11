import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../../config.dart';
import '../models/detected_route.dart';
import 'weather_service.dart';

/// Weather sampled along a corridor — not just origin — so long routes stay honest.
class CorridorWeatherService {
  CorridorWeatherService._();
  static final CorridorWeatherService instance = CorridorWeatherService._();

  static const _timeout = Duration(seconds: 14);

  Future<CorridorWeather> forRoute({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
    required double distanceKm,
  }) async {
    final points = _sample(originLat, originLng, destLat, destLng, distanceKm);
    final samples = <CorridorSample>[];
    for (final p in points) {
      samples.add(await _fetchPoint(p));
    }
    return _brief(samples, distanceKm);
  }

  List<_Seed> _sample(
    double oLat,
    double oLng,
    double dLat,
    double dLng,
    double km,
  ) {
    final n = (km / 28).round().clamp(3, 8);
    return [
      for (var i = 0; i < n; i++)
        _Seed(
          lat: oLat + (dLat - oLat) * (i / (n - 1)),
          lng: oLng + (dLng - oLng) * (i / (n - 1)),
          km: km * (i / (n - 1)),
          label: i == 0
              ? 'Start'
              : i == n - 1
                  ? 'End'
                  : '${(km * (i / (n - 1))).round()} km',
        ),
    ];
  }

  Future<CorridorSample> _fetchPoint(_Seed p) async {
    final googleKey = googleWeatherApiKey();
    if (googleKey.isNotEmpty) {
      final g = await _googleHourly(p, googleKey);
      if (g != null) return g;
    }
    final om = await _openMeteo(p);
    if (om != null) return om;
    final now = await WeatherService.instance.fetchWeather(lat: p.lat, lng: p.lng);
    return CorridorSample(
      lat: p.lat,
      lng: p.lng,
      kmFromStart: p.km,
      label: p.label,
      condition: now.condition,
      tempC: now.tempC,
      windKph: now.windKph,
      rainMm: now.rainMmPerHour,
      available: now.isAvailable,
    );
  }

  Future<CorridorSample?> _openMeteo(_Seed p) async {
    try {
      final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': p.lat.toStringAsFixed(4),
        'longitude': p.lng.toStringAsFixed(4),
        'current': 'temperature_2m,weather_code,wind_speed_10m,precipitation',
        'hourly':
            'temperature_2m,precipitation_probability,weather_code,wind_speed_10m',
        'forecast_days': '2',
        'timezone': 'auto',
        'wind_speed_unit': 'kmh',
      });
      final res = await http.get(uri).timeout(_timeout);
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final current = body['current'] as Map<String, dynamic>? ?? {};
      final hourly = body['hourly'] as Map<String, dynamic>? ?? {};
      final times = (hourly['time'] as List<dynamic>? ?? const [])
          .map((e) => DateTime.tryParse(e.toString()))
          .toList();
      final temps = hourly['temperature_2m'] as List<dynamic>? ?? const [];
      final rain = hourly['precipitation_probability'] as List<dynamic>? ?? const [];
      final codes = hourly['weather_code'] as List<dynamic>? ?? const [];
      final hours = <HourOutlook>[];
      final now = DateTime.now();
      for (var i = 0; i < times.length && hours.length < 8; i++) {
        final t = times[i];
        if (t == null || t.isBefore(now.subtract(const Duration(minutes: 20)))) {
          continue;
        }
        hours.add(
          HourOutlook(
            at: t,
            tempC: (temps.length > i ? temps[i] as num? : null)?.toDouble() ?? 0,
            condition: _wmo((codes.length > i ? codes[i] as num? : null)?.toInt() ?? 0),
            rainChance: (rain.length > i ? rain[i] as num? : null)?.round() ?? 0,
          ),
        );
      }
      final code = (current['weather_code'] as num?)?.toInt() ?? 0;
      return CorridorSample(
        lat: p.lat,
        lng: p.lng,
        kmFromStart: p.km,
        label: p.label,
        condition: _wmo(code),
        tempC: (current['temperature_2m'] as num?)?.toDouble() ?? 0,
        windKph: (current['wind_speed_10m'] as num?)?.toDouble() ?? 0,
        rainMm: (current['precipitation'] as num?)?.toDouble() ?? 0,
        available: true,
        hours: hours,
      );
    } catch (_) {
      return null;
    }
  }

  Future<CorridorSample?> _googleHourly(_Seed p, String key) async {
    try {
      final uri = Uri.https(
        'weather.googleapis.com',
        '/v1/forecast/hours:lookup',
        {
          'key': key,
          'location.latitude': p.lat.toString(),
          'location.longitude': p.lng.toString(),
          'hours': '12',
          'unitsSystem': 'METRIC',
        },
      );
      final res = await http.get(uri).timeout(_timeout);
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final hoursRaw = body['forecastHours'] as List<dynamic>? ?? const [];
      if (hoursRaw.isEmpty) return null;
      final hours = <HourOutlook>[];
      for (final raw in hoursRaw.take(8)) {
        final h = raw as Map<String, dynamic>;
        final interval = h['interval'] as Map<String, dynamic>? ?? {};
        final at = DateTime.tryParse(interval['startTime'] as String? ?? '') ??
            DateTime.now();
        final wc = h['weatherCondition'] as Map<String, dynamic>? ?? {};
        final desc = wc['description'] as Map<String, dynamic>? ?? {};
        final temp = h['temperature'] as Map<String, dynamic>? ?? {};
        final precip = h['precipitation'] as Map<String, dynamic>? ?? {};
        final prob = precip['probability'] as Map<String, dynamic>? ?? {};
        hours.add(
          HourOutlook(
            at: at.toLocal(),
            tempC: (temp['degrees'] as num?)?.toDouble() ?? 0,
            condition: (desc['text'] as String?) ??
                ((wc['type'] as String?) ?? 'Unknown').replaceAll('_', ' '),
            rainChance: (prob['percent'] as num?)?.round() ?? 0,
          ),
        );
      }
      final first = hours.first;
      final rainNow = hoursRaw.isEmpty
          ? 0.0
          : (((hoursRaw.first as Map<String, dynamic>)['precipitation']
                      as Map<String, dynamic>?)?['qpf']
                  as Map<String, dynamic>?)?['quantity'] as num? ??
              0;
      return CorridorSample(
        lat: p.lat,
        lng: p.lng,
        kmFromStart: p.km,
        label: p.label,
        condition: first.condition,
        tempC: first.tempC,
        windKph: 0,
        rainMm: rainNow.toDouble(),
        available: true,
        hours: hours,
      );
    } catch (_) {
      return null;
    }
  }

  CorridorWeather _brief(List<CorridorSample> samples, double km) {
    final live = samples.where((s) => s.available).toList();
    if (live.isEmpty) {
      return const CorridorWeather(
        samples: [],
        headline: 'Weather along this corridor is unavailable.',
        advice: 'Check again on a network — Open-Meteo needs a connection.',
        hazard: false,
      );
    }
    final wet = live.where((s) => s.wet || s.hours.any((h) => h.rainChance >= 50));
    final windy = live.where((s) => s.windy);
    final temps = live.map((s) => s.tempC);
    final lo = temps.reduce(math.min).round();
    final hi = temps.reduce(math.max).round();
    final hazard = wet.isNotEmpty || windy.isNotEmpty;
    final headline = hazard
        ? (wet.isNotEmpty
            ? 'Rain on ${wet.length} of ${live.length} segments · $lo–$hi°'
            : 'Wind on the corridor · $lo–$hi°')
        : 'Clear along ${km.toStringAsFixed(0)} km · $lo–$hi°';
    final advice = wet.isNotEmpty
        ? 'Wet stretch near ${wet.first.label}. Leave a longer gap and ease off early.'
        : windy.isNotEmpty
            ? 'Gusts near ${windy.first.label}. Keep both hands on the wheel on exposed bits.'
            : 'No weather flags on this corridor for the next few hours.';
    return CorridorWeather(
      samples: samples,
      headline: headline,
      advice: advice,
      hazard: hazard,
    );
  }

  static String _wmo(int code) {
    if (code == 0) return 'Clear';
    if (code <= 3) return 'Cloud';
    if (code <= 48) return 'Fog';
    if (code <= 57) return 'Drizzle';
    if (code <= 67) return 'Rain';
    if (code <= 77) return 'Snow';
    if (code <= 82) return 'Showers';
    if (code <= 99) return 'Storm';
    return 'Cloud';
  }
}

class _Seed {
  const _Seed({
    required this.lat,
    required this.lng,
    required this.km,
    required this.label,
  });
  final double lat;
  final double lng;
  final double km;
  final String label;
}
