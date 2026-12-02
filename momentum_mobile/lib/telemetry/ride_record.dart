import 'dart:convert';

/// Verdict derived from aggregates collected during one OBD session.
enum RideVerdict {
  good,
  moderate,
  harsh,
}

/// Peak and average OBD readings kept for the advanced view.
class RideReadings {
  const RideReadings({
    this.maxThrottlePct,
    this.avgThrottlePct,
    this.maxCoolantC,
    this.avgCoolantC,
    this.maxIntakeC,
    this.avgIntakeC,
    this.maxEngineLoadPct,
  });

  final double? maxThrottlePct;
  final double? avgThrottlePct;
  final double? maxCoolantC;
  final double? avgCoolantC;
  final double? maxIntakeC;
  final double? avgIntakeC;
  final double? maxEngineLoadPct;

  Map<String, Object?> toJson() => {
        'max_throttle_pct': maxThrottlePct,
        'avg_throttle_pct': avgThrottlePct,
        'max_coolant_c': maxCoolantC,
        'avg_coolant_c': avgCoolantC,
        'max_intake_c': maxIntakeC,
        'avg_intake_c': avgIntakeC,
        'max_engine_load_pct': maxEngineLoadPct,
      };

  factory RideReadings.decode(Object? raw) {
    if (raw is! String || raw.isEmpty) return const RideReadings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const RideReadings();
      final m = Map<String, dynamic>.from(decoded);
      return RideReadings(
        maxThrottlePct: _num(m['max_throttle_pct']),
        avgThrottlePct: _num(m['avg_throttle_pct']),
        maxCoolantC: _num(m['max_coolant_c']),
        avgCoolantC: _num(m['avg_coolant_c']),
        maxIntakeC: _num(m['max_intake_c']),
        avgIntakeC: _num(m['avg_intake_c']),
        maxEngineLoadPct: _num(m['max_engine_load_pct']),
      );
    } catch (_) {
      return const RideReadings();
    }
  }

  static double? _num(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }
}

/// One plain-language line on the Drive page.
class DriveNote {
  const DriveNote({required this.title, required this.line, required this.tone});

  final String title;
  final String line;
  final RideVerdict tone;
}

class RideRecord {
  const RideRecord({
    this.id,
    required this.startedAt,
    required this.endedAt,
    this.adapterLabel,
    required this.sampleCount,
    required this.maxSpeedKph,
    required this.maxRpm,
    required this.harshBrakingCount,
    required this.harshAccelCount,
    required this.highRpmSamples,
    required this.avgEngineLoadPct,
    required this.verdict,
    required this.summaryLines,
    this.readings = const RideReadings(),
    this.vehicleId,
    this.vehicleName,
  });

  factory RideRecord.fromRow(Map<String, Object?> row, List<String> summaryLines) {
    return RideRecord(
      id: row['id'] as int,
      startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at_ms'] as int),
      endedAt: DateTime.fromMillisecondsSinceEpoch(row['ended_at_ms'] as int),
      adapterLabel: row['adapter_label'] as String?,
      sampleCount: row['sample_count'] as int,
      maxSpeedKph: row['max_speed_kph'] as int,
      maxRpm: (row['max_rpm'] as num).toDouble(),
      harshBrakingCount: row['harsh_braking_count'] as int,
      harshAccelCount: row['harsh_accel_count'] as int,
      highRpmSamples: row['high_rpm_samples'] as int,
      avgEngineLoadPct: row['avg_engine_load_pct'] == null
          ? null
          : (row['avg_engine_load_pct'] as num).toDouble(),
      verdict: RideVerdict.values.firstWhere(
        (v) => v.name == row['verdict'],
        orElse: () => RideVerdict.moderate,
      ),
      summaryLines: summaryLines,
      readings: RideReadings.decode(row['readings_json']),
      vehicleId: row['vehicle_id'] as String?,
      vehicleName: row['vehicle_name'] as String?,
    );
  }

  final int? id;
  final DateTime startedAt;
  final DateTime endedAt;
  final String? adapterLabel;
  final int sampleCount;
  final int maxSpeedKph;
  final double maxRpm;
  final int harshBrakingCount;
  final int harshAccelCount;
  final int highRpmSamples;
  final double? avgEngineLoadPct;
  final RideVerdict verdict;

  /// Precomputed bullets for UI.
  final List<String> summaryLines;

  /// Scanner peaks saved with the ride. Empty on older rows.
  final RideReadings readings;

  /// Car this drive was saved against. Null on rides from before a car was chosen.
  final String? vehicleId;
  final String? vehicleName;

  RideRecord withVehicle({required String id, required String name}) => RideRecord(
        id: this.id,
        startedAt: startedAt,
        endedAt: endedAt,
        adapterLabel: adapterLabel,
        sampleCount: sampleCount,
        maxSpeedKph: maxSpeedKph,
        maxRpm: maxRpm,
        harshBrakingCount: harshBrakingCount,
        harshAccelCount: harshAccelCount,
        highRpmSamples: highRpmSamples,
        avgEngineLoadPct: avgEngineLoadPct,
        verdict: verdict,
        summaryLines: summaryLines,
        readings: readings,
        vehicleId: id,
        vehicleName: name,
      );

  String get plainTitle => switch (verdict) {
        RideVerdict.good => 'Good',
        RideVerdict.moderate => 'Okay',
        RideVerdict.harsh => 'Hard',
      };

  String get plainDetail => switch (verdict) {
        RideVerdict.good => 'Light throttle, braking, and revs.',
        RideVerdict.moderate => 'A few harder moments.',
        RideVerdict.harsh => 'Heavy throttle, braking, or high revs.',
      };

  List<DriveNote> get notes => notesFrom(
        harshBrakingCount: harshBrakingCount,
        harshAccelCount: harshAccelCount,
        maxRpm: maxRpm,
        highRpmSamples: highRpmSamples,
        maxSpeedKph: maxSpeedKph,
        readings: readings,
      );

  /// Label and value pairs for the advanced section.
  List<(String, String)> get advancedRows => [
        ('Speed', maxSpeedKph > 0 ? 'Peak $maxSpeedKph km/h' : 'Not recorded'),
        (
          'Engine speed',
          maxRpm > 0 ? 'Peak ${maxRpm.toStringAsFixed(0)} rpm' : 'Not recorded',
        ),
        ('Throttle', _span(readings.maxThrottlePct, readings.avgThrottlePct, '%')),
        ('Engine load', _span(readings.maxEngineLoadPct, avgEngineLoadPct, '%')),
        ('Coolant', _span(readings.maxCoolantC, readings.avgCoolantC, '°C')),
        ('Intake air', _span(readings.maxIntakeC, readings.avgIntakeC, '°C')),
        ('Samples', '$sampleCount'),
      ];

  Duration get duration => endedAt.difference(startedAt);

  Map<String, Object?> toRowWithoutId() => {
        'started_at_ms': startedAt.millisecondsSinceEpoch,
        'ended_at_ms': endedAt.millisecondsSinceEpoch,
        'adapter_label': adapterLabel,
        'sample_count': sampleCount,
        'max_speed_kph': maxSpeedKph,
        'max_rpm': maxRpm,
        'harsh_braking_count': harshBrakingCount,
        'harsh_accel_count': harshAccelCount,
        'high_rpm_samples': highRpmSamples,
        'avg_engine_load_pct': avgEngineLoadPct,
        'verdict': verdict.name,
        'readings_json': jsonEncode(readings.toJson()),
        'vehicle_id': vehicleId,
        'vehicle_name': vehicleName,
      };

  static RideVerdict computeVerdict({
    required int harshBrakingCount,
    required int harshAccelCount,
    required double maxRpm,
    required int highRpmSamples,
  }) {
    final hard = harshBrakingCount >= 5 ||
        harshAccelCount >= 5 ||
        maxRpm >= 6200 ||
        (harshBrakingCount + harshAccelCount >= 9);
    if (hard) return RideVerdict.harsh;

    final easy = harshBrakingCount <= 1 &&
        harshAccelCount <= 2 &&
        maxRpm < 4800 &&
        highRpmSamples <= 12;
    if (easy) return RideVerdict.good;

    return RideVerdict.moderate;
  }

  static List<String> buildSummaryLines({
    required RideVerdict verdict,
    required Duration duration,
    required int sampleCount,
    required int maxSpeedKph,
    required double maxRpm,
    required int harshBrakingCount,
    required int harshAccelCount,
    required int highRpmSamples,
    required double? avgEngineLoadPct,
    RideReadings readings = const RideReadings(),
  }) {
    final notes = notesFrom(
      harshBrakingCount: harshBrakingCount,
      harshAccelCount: harshAccelCount,
      maxRpm: maxRpm,
      highRpmSamples: highRpmSamples,
      maxSpeedKph: maxSpeedKph,
      readings: readings,
    );
    final m = duration.inMinutes;
    final s = duration.inSeconds.remainder(60);
    return <String>[
      'Length ${m}m ${s}s · $sampleCount readings.',
      for (final n in notes) '${n.title}: ${n.line}',
      if (avgEngineLoadPct != null)
        'Load ${avgEngineLoadPct.toStringAsFixed(0)}%.',
    ];
  }

  static List<DriveNote> notesFrom({
    required int harshBrakingCount,
    required int harshAccelCount,
    required double maxRpm,
    required int highRpmSamples,
    required int maxSpeedKph,
    required RideReadings readings,
  }) {
    final braking = switch (harshBrakingCount) {
      0 => const DriveNote(
          title: 'Braking',
          line: 'No hard stops',
          tone: RideVerdict.good,
        ),
      _ => DriveNote(
          title: 'Braking',
          line: '$harshBrakingCount hard ${harshBrakingCount == 1 ? 'stop' : 'stops'}',
          tone: harshBrakingCount >= 3 ? RideVerdict.harsh : RideVerdict.moderate,
        ),
    };

    final accel = switch (harshAccelCount) {
      0 => const DriveNote(
          title: 'Acceleration',
          line: 'No hard pulls',
          tone: RideVerdict.good,
        ),
      _ => DriveNote(
          title: 'Acceleration',
          line: '$harshAccelCount hard ${harshAccelCount == 1 ? 'pull' : 'pulls'}',
          tone: harshAccelCount >= 3 ? RideVerdict.harsh : RideVerdict.moderate,
        ),
    };

    final engineHard = maxRpm >= 5500 || highRpmSamples > 20;
    final engineCalm = maxRpm < 4000 && highRpmSamples == 0;
    final engine = engineHard
        ? DriveNote(
            title: 'Engine',
            line: maxRpm > 0 ? 'Peak ${maxRpm.toStringAsFixed(0)} rpm' : 'High revs',
            tone: RideVerdict.harsh,
          )
        : engineCalm
            ? const DriveNote(
                title: 'Engine',
                line: 'Normal',
                tone: RideVerdict.good,
              )
            : DriveNote(
                title: 'Engine',
                line: maxRpm > 0 ? 'Peak ${maxRpm.toStringAsFixed(0)} rpm' : '—',
                tone: RideVerdict.moderate,
              );

    final avgThrottle = readings.avgThrottlePct;
    final throttle = avgThrottle == null
        ? const DriveNote(
            title: 'Throttle',
            line: '—',
            tone: RideVerdict.moderate,
          )
        : avgThrottle >= 55
            ? DriveNote(
                title: 'Throttle',
                line: 'Avg ${avgThrottle.toStringAsFixed(0)}%',
                tone: RideVerdict.harsh,
              )
            : avgThrottle >= 30
                ? DriveNote(
                    title: 'Throttle',
                    line: 'Avg ${avgThrottle.toStringAsFixed(0)}%',
                    tone: RideVerdict.moderate,
                  )
                : DriveNote(
                    title: 'Throttle',
                    line: 'Avg ${avgThrottle.toStringAsFixed(0)}%',
                    tone: RideVerdict.good,
                  );

    final speed = DriveNote(
      title: 'Speed',
      line: maxSpeedKph > 0 ? 'Peak $maxSpeedKph km/h' : '—',
      tone: maxSpeedKph >= 110
          ? RideVerdict.harsh
          : maxSpeedKph >= 80
              ? RideVerdict.moderate
              : RideVerdict.good,
    );

    return [braking, accel, engine, throttle, speed];
  }

  static String _span(double? peak, double? average, String unit) {
    if (peak == null && average == null) return 'Not recorded';
    final parts = <String>[
      if (peak != null) 'Peak ${peak.toStringAsFixed(0)}$unit',
      if (average != null) 'average ${average.toStringAsFixed(0)}$unit',
    ];
    return parts.join(' · ');
  }
}
