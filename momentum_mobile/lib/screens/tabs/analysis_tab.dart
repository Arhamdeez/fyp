import 'package:flutter/material.dart';

import '../../features/vehicle/data/local_vehicle_store.dart';
import '../../features/vehicle/domain/entities/vehicle.dart';
import '../../live/obd_live_store.dart';
import '../../motion/app_motion.dart';
import '../../telemetry/known_car_issues.dart';
import '../../telemetry/ride_db.dart';
import '../../telemetry/ride_demo.dart';
import '../../telemetry/ride_record.dart';
import '../../theme/momentum_theme.dart';
import '../../ui/app_chrome.dart';
import '../../ui/momentum_mark.dart';
import '../drive_readings_screen.dart';

/// Drive tab: plain-language trip summary, with scanner numbers under Advanced.
class AnalysisTab extends StatefulWidget {
  const AnalysisTab({super.key});

  @override
  State<AnalysisTab> createState() => _AnalysisTabState();
}

class _AnalysisTabState extends State<AnalysisTab> {
  List<RideRecord> _rides = const [];
  Vehicle? _car;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    RideDb.instance.addSavedListener(_load);
    _load();
  }

  @override
  void dispose() {
    RideDb.instance.removeSavedListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    List<RideRecord> rides = const [];
    Vehicle? car;
    try {
      rides = await RideDb.instance.listRecent();
    } catch (_) {}
    try {
      final cars = await LocalVehicleStore.instance.getVehicles();
      final named = cars.where((c) => c.model.trim().isNotEmpty && c.model != 'Unknown Model');
      car = named.isEmpty ? null : named.last;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _rides = rides;
      _car = car;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final samples = _rides.isEmpty;
    final stories = samples
        ? <_Story>[
            _Story(RideDemo.stressful(), sample: true),
            _Story(RideDemo.smooth(), sample: true),
          ]
        : [for (final ride in _rides) _Story(ride)];

    return AppRefresh(
      onRefresh: _load,
      child: ListView(
        physics: AppRefresh.scrollPhysics,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionLabel('This drive'),
              SizedBox(height: 6),
              Text(
                'Drive',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: -0.6),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            samples
                ? 'Samples, so you can see the list. Tap one for the rest.'
                : 'Tap a drive for the rest.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 18),
          _LiveDriveCard(car: _car),
          if (!_loaded)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: MomentumLoading(markWidth: 148),
            ),
          for (final story in stories) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _DriveCard(story: story, car: _car),
            ),
          ],
        ],
      ),
    );
  }
}

class _Story {
  const _Story(this.ride, {this.sample = false});

  final RideRecord ride;
  final bool sample;
}

class _LiveDriveCard extends StatelessWidget {
  const _LiveDriveCard({required this.car});

  final Vehicle? car;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ObdLiveStore.instance,
      builder: (context, _) {
        final live = ObdLiveStore.instance;
        if (!live.elmConnected) return const SizedBox.shrink();
        final tone = _liveTone(live);
        final title = _liveTitle(tone);
        final detail = _liveDetail(live);
        final report = _reportForLive(live, car);
        final notes = _liveNotes(live);
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _DriveHeading(
            tone: tone,
            title: title,
            meta: 'Recording now',
            onTap: () => _openReadings(
              context,
              headline: title,
              detail: detail,
              meta: 'Live · ${report.vehicleLabel}',
              notes: notes,
              rows: _liveRows(live),
              report: report,
            ),
          ),
        );
      },
    );
  }
}

class _DriveCard extends StatelessWidget {
  const _DriveCard({required this.story, required this.car});

  final _Story story;
  final Vehicle? car;

  @override
  Widget build(BuildContext context) {
    final ride = story.ride;
    final when = _clock(ride.endedAt.toLocal());
    final minutes = ride.duration.inMinutes;
    final report = _reportForRide(ride, car);
    final meta = story.sample
        ? 'Sample · ${ride.adapterLabel ?? 'not your car'}'
        : '$when · $minutes min';
    return _DriveHeading(
      tone: ride.verdict,
      title: ride.plainTitle,
      meta: meta,
      onTap: () => _openReadings(
        context,
        headline: ride.plainTitle,
        detail: ride.plainDetail,
        meta: '$meta · ${report.vehicleLabel}',
        notes: ride.notes,
        rows: ride.advancedRows,
        report: report,
      ),
    );
  }
}

class _DriveHeading extends StatelessWidget {
  const _DriveHeading({
    required this.tone,
    required this.title,
    required this.meta,
    required this.onTap,
  });

  final RideVerdict tone;
  final String title;
  final String meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = _toneColor(tone);
    return AppPanel(
      onTap: onTap,
      accent: color,
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 20, color: MomentumColors.muted),
        ],
      ),
    );
  }
}

RideVerdict _liveTone(ObdLiveStore live) {
  final throttle = live.throttlePct ?? 0;
  final rpm = live.rpm ?? 0;
  if (live.harshBraking || throttle >= 70 || rpm >= 5000) return RideVerdict.harsh;
  if (throttle >= 40 || rpm >= 3200) return RideVerdict.moderate;
  return RideVerdict.good;
}

String _liveTitle(RideVerdict tone) => switch (tone) {
      RideVerdict.good => 'Good',
      RideVerdict.moderate => 'Okay',
      RideVerdict.harsh => 'You are pushing the car hard',
    };

String _liveDetail(ObdLiveStore live) {
  if (live.harshBraking) return 'Hard stop just now.';
  return switch (_liveTone(live)) {
    RideVerdict.good => 'Easy right now. Throttle and revs are light.',
    RideVerdict.moderate => 'A bit busy. Not rough, but not a gentle cruise.',
    RideVerdict.harsh => 'Heavy throttle or high revs right now.',
  };
}

Color _toneColor(RideVerdict tone) => switch (tone) {
      RideVerdict.good => MomentumColors.good,
      RideVerdict.moderate => MomentumColors.warn,
      RideVerdict.harsh => MomentumColors.bad,
    };

void _openReadings(
  BuildContext context, {
  required String headline,
  required String detail,
  required String meta,
  required List<DriveNote> notes,
  required List<(String, String)> rows,
  required CarCautionReport report,
}) {
  Navigator.of(context).push<void>(
    fadeSlidePageRoute(
      DriveReadingsScreen(
        headline: headline,
        detail: detail,
        meta: meta,
        notes: notes,
        rows: rows,
        report: report,
      ),
    ),
  );
}

List<DriveNote> _liveNotes(ObdLiveStore live) => [
      DriveNote(
        title: 'Speed',
        line: live.speedKph == null ? 'Waiting for a reading.' : '${live.speedKph} km/h',
        tone: (live.speedKph ?? 0) >= 110 ? RideVerdict.harsh : RideVerdict.good,
      ),
      DriveNote(
        title: 'Throttle',
        line: live.throttlePct == null
            ? 'Waiting for a reading.'
            : live.throttlePct! >= 70
                ? 'Wide open (${live.throttlePct!.toStringAsFixed(0)}%).'
                : '${live.throttlePct!.toStringAsFixed(0)}% open.',
        tone: (live.throttlePct ?? 0) >= 70
            ? RideVerdict.harsh
            : (live.throttlePct ?? 0) >= 40
                ? RideVerdict.moderate
                : RideVerdict.good,
      ),
      for (final line in live.notices)
        DriveNote(
          title: 'Right now',
          line: line,
          tone: line.startsWith('Check engine') || line.startsWith('Engine is')
              ? RideVerdict.harsh
              : RideVerdict.moderate,
        ),
    ];

CarCautionReport _reportForRide(RideRecord ride, Vehicle? car) {
  return cautionsFor(
    model: car?.model ?? 'Honda Civic',
    year: car?.year ?? 2022,
    verdict: ride.verdict,
    harshBrakes: ride.harshBrakingCount,
    harshAccels: ride.harshAccelCount,
    maxRpm: ride.maxRpm,
    maxSpeed: ride.maxSpeedKph,
    avgThrottle: ride.readings.avgThrottlePct,
    maxCoolant: ride.readings.maxCoolantC,
  );
}

CarCautionReport _reportForLive(ObdLiveStore live, Vehicle? car) {
  return cautionsFor(
    model: car?.model ?? 'Honda Civic',
    year: car?.year ?? 2022,
    verdict: _liveTone(live),
    harshBrakes: live.harshBraking ? 4 : 0,
    harshAccels: (live.throttlePct ?? 0) >= 60 ? 4 : 0,
    maxRpm: live.rpm ?? 0,
    maxSpeed: live.speedKph ?? 0,
    avgThrottle: live.throttlePct,
    maxCoolant: live.coolantTempC,
  );
}

List<(String, String)> _liveRows(ObdLiveStore live) => live.sensorRows;

String _clock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  final suffix = t.hour < 12 ? 'AM' : 'PM';
  return '$h:$m $suffix';
}
