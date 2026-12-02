import 'package:flutter/material.dart';

import '../../features/vehicle/data/local_vehicle_store.dart';
import '../../features/vehicle/domain/entities/vehicle.dart';
import '../../live/obd_live_store.dart';
import '../../motion/app_motion.dart';
import '../../telemetry/known_car_issues.dart';
import '../../telemetry/ride_db.dart';
import '../../telemetry/ride_demo.dart';
import '../../telemetry/ride_record.dart';
import '../../telemetry/selected_vehicle_store.dart';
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
  List<Vehicle> _cars = const [];
  Vehicle? _car;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    RideDb.instance.addSavedListener(_load);
    SelectedVehicleStore.instance.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    RideDb.instance.removeSavedListener(_load);
    SelectedVehicleStore.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    List<RideRecord> rides = const [];
    List<Vehicle> cars = const [];
    Vehicle? car;
    try {
      rides = await RideDb.instance.listRecent(limit: 40);
    } catch (_) {}
    try {
      cars = await LocalVehicleStore.instance.getVehicles();
      car = await SelectedVehicleStore.instance.resolve(cars);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _rides = rides.where((ride) => _belongsTo(ride, car) && _worthShowing(ride)).toList();
      _cars = cars.where((c) => c.model.trim().isNotEmpty && c.model != 'Unknown Model').toList();
      _car = car;
      _loaded = true;
    });
  }

  Future<void> _deleteRide(RideRecord ride) async {
    final id = ride.id;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete drive'),
        content: const Text('Remove this drive?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await RideDb.instance.deleteRide(id);
  }

  Future<void> _pickCar() async {
    if (_cars.isEmpty) return;
    final picked = await showModalBottomSheet<Vehicle>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text('Which car', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            ),
            for (final car in _cars)
              ListTile(
                title: Text(vehicleDriveName(car)),
                subtitle: Text(car.type),
                trailing: car.id == _car?.id ? const Icon(Icons.check, size: 18) : null,
                onTap: () => Navigator.pop(ctx, car),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    await SelectedVehicleStore.instance.select(picked.id);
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
          _CarLine(car: _car, canChange: _cars.length > 1, onChange: _pickCar),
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
              child: _DriveCard(
              story: story,
              car: _car,
              onDelete: story.sample ? null : () => _deleteRide(story.ride),
            ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CarLine extends StatelessWidget {
  const _CarLine({required this.car, required this.canChange, required this.onChange});

  final Vehicle? car;
  final bool canChange;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final name = car == null ? 'No car selected' : vehicleDriveName(car!);
    return Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (canChange)
          TextButton(onPressed: onChange, child: const Text('Change')),
      ],
    );
  }
}

bool _worthShowing(RideRecord ride) {
  final moved = ride.maxSpeedKph >= 5 && ride.duration.inSeconds >= 30;
  return moved || ride.duration.inSeconds >= 180;
}

bool _belongsTo(RideRecord ride, Vehicle? car) {
  if (car == null) return ride.vehicleId == null || ride.vehicleId!.isEmpty;
  if (ride.vehicleId == null || ride.vehicleId!.isEmpty) return true;
  return ride.vehicleId == car.id;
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
        final carName = car == null ? 'No car selected' : vehicleDriveName(car!);
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _DriveHeading(
            tone: tone,
            title: title,
            meta: carName,
            problem: _problemLine(report),
            onTap: () => _openReadings(
              context,
              headline: title,
              detail: detail,
              meta: 'Live · $carName',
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
  const _DriveCard({required this.story, required this.car, this.onDelete});

  final _Story story;
  final Vehicle? car;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final ride = story.ride;
    final when = _clock(ride.endedAt.toLocal());
    final length = _lengthLabel(ride.duration);
    final report = _reportForRide(ride, car);
    final carName = ride.vehicleName?.trim().isNotEmpty == true
        ? ride.vehicleName!
        : (car == null ? 'No car selected' : vehicleDriveName(car!));
    final meta = story.sample ? 'Sample · $carName' : '$carName · $when · $length';
    return _DriveHeading(
      tone: ride.verdict,
      title: ride.plainTitle,
      meta: meta,
      problem: _problemLine(report),
      onLongPress: onDelete,
      onTap: () => _openReadings(
        context,
        headline: ride.plainTitle,
        detail: ride.plainDetail,
        meta: meta,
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
    required this.problem,
    required this.onTap,
    this.onLongPress,
  });

  final RideVerdict tone;
  final String title;
  final String meta;
  final String problem;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final color = _toneColor(tone);
    return AppPanel(
      onTap: onTap,
      onLongPress: onLongPress,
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
                if (problem.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    problem,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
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
      RideVerdict.harsh => 'Hard',
    };

String _liveDetail(ObdLiveStore live) {
  if (live.harshBraking) return 'Hard stop.';
  return switch (_liveTone(live)) {
    RideVerdict.good => 'Light throttle and revs.',
    RideVerdict.moderate => 'Moderate throttle or revs.',
    RideVerdict.harsh => 'Heavy throttle or high revs.',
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
        line: live.speedKph == null ? '—' : '${live.speedKph} km/h',
        tone: (live.speedKph ?? 0) >= 110 ? RideVerdict.harsh : RideVerdict.good,
      ),
      DriveNote(
        title: 'Throttle',
        line: live.throttlePct == null
            ? '—'
            : '${live.throttlePct!.toStringAsFixed(0)}%',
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
  final current = car;
  if (current != null &&
      (ride.vehicleId == null || ride.vehicleId!.isEmpty || ride.vehicleId == current.id)) {
    return cautionsFor(
      model: current.model,
      year: current.year,
      verdict: ride.verdict,
      harshBrakes: ride.harshBrakingCount,
      harshAccels: ride.harshAccelCount,
      maxRpm: ride.maxRpm,
      maxSpeed: ride.maxSpeedKph,
      avgThrottle: ride.readings.avgThrottlePct,
      maxCoolant: ride.readings.maxCoolantC,
    );
  }
  return cautionsFor(
    model: ride.vehicleName ?? '',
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
    model: car?.model ?? '',
    year: car?.year,
    verdict: _liveTone(live),
    harshBrakes: live.harshBraking ? 4 : 0,
    harshAccels: (live.throttlePct ?? 0) >= 60 ? 4 : 0,
    maxRpm: live.rpm ?? 0,
    maxSpeed: live.speedKph ?? 0,
    avgThrottle: live.throttlePct,
    maxCoolant: live.coolantTempC,
  );
}

String _problemLine(CarCautionReport report) {
  if (report.clear) return '';
  return report.items.map((item) => item.title).join(' · ');
}

List<(String, String)> _liveRows(ObdLiveStore live) => live.sensorRows;

String _lengthLabel(Duration length) {
  if (length.inSeconds < 60) return '${length.inSeconds}s';
  return '${length.inMinutes} min';
}

String _clock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  final suffix = t.hour < 12 ? 'AM' : 'PM';
  return '$h:$m $suffix';
}
