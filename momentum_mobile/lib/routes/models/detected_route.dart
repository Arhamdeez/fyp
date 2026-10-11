/// A corridor inferred from repeated origin→dest legs over distinct days.
class DetectedRoute {
  const DetectedRoute({
    required this.clusterId,
    required this.originName,
    required this.destName,
    required this.originLat,
    required this.originLng,
    required this.destLat,
    required this.destLng,
    required this.tripCount,
    required this.daysSeen,
    required this.lastSeen,
    required this.distanceKm,
  });

  final String clusterId;
  final String originName;
  final String destName;
  final double originLat;
  final double originLng;
  final double destLat;
  final double destLng;
  final int tripCount;
  final int daysSeen;
  final DateTime lastSeen;
  final double distanceKm;

  bool get isUsual => daysSeen >= 2;

  String get title => '${_short(originName)} → ${_short(destName)}';

  String get cadenceLabel {
    if (daysSeen >= 5) return 'Usual · $daysSeen days';
    if (daysSeen >= 2) return '$daysSeen days';
    return 'Once';
  }

  static String _short(String name) {
    final first = name.split(',').first.trim();
    if (first.length <= 22) return first;
    return '${first.substring(0, 20)}…';
  }
}

class CorridorSample {
  const CorridorSample({
    required this.lat,
    required this.lng,
    required this.kmFromStart,
    required this.label,
    required this.condition,
    required this.tempC,
    required this.windKph,
    required this.rainMm,
    required this.available,
    this.hours = const [],
  });

  final double lat;
  final double lng;
  final double kmFromStart;
  final String label;
  final String condition;
  final double tempC;
  final double windKph;
  final double rainMm;
  final bool available;
  final List<HourOutlook> hours;

  bool get wet => rainMm >= 0.4;
  bool get windy => windKph >= 40;
}

class HourOutlook {
  const HourOutlook({
    required this.at,
    required this.tempC,
    required this.condition,
    required this.rainChance,
  });

  final DateTime at;
  final double tempC;
  final String condition;
  final int rainChance;
}

class CorridorWeather {
  const CorridorWeather({
    required this.samples,
    required this.headline,
    required this.advice,
    required this.hazard,
  });

  final List<CorridorSample> samples;
  final String headline;
  final String advice;
  final bool hazard;
}
