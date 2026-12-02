import 'package:flutter/material.dart';

import '../../api/momentum_api.dart';
import '../../dashboard/vehicle_insights.dart';
import '../../features/vehicle/domain/entities/vehicle.dart';
import '../../live/location_store.dart';
import '../../live/obd_live_store.dart';
import '../../motion/app_motion.dart';
import '../../routes/stores/corridor_store.dart';
import '../../screens/route_weather_screen.dart';
import '../../telemetry/ride_db.dart';
import '../../telemetry/ride_record.dart';
import '../../theme/momentum_theme.dart';
import '../../ui/app_chrome.dart';
import '../last_ride_report_screen.dart';
import 'recommendations_tab.dart';

class DashboardTab extends StatefulWidget {
  const DashboardTab({
    super.key,
    required this.api,
    this.onNavigateToTab,
  });

  final MomentumApi api;

  /// Main shell passes this so “View tips” / Garage can jump tabs.
  final void Function(int index)? onNavigateToTab;

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  bool _usingDemo = false;
  List<dynamic> _vehicles = const [];

  RideRecord? _lastRide;
  FleetRollup _fleetRollup = rollupInsights(const []);
  List<VehicleAttention> _attention = const [];
  List<VehicleInsightResult> _otherInsights = const [];
  List<VehicleAttention> _otherAttention = const [];
  bool? _healthLive;
  DateTime? _healthAt;

  @override
  void initState() {
    super.initState();
    CorridorStore.instance.ensure();
    LocationStore.instance.start();
    ObdLiveStore.instance.addListener(_onLive);
    _load();
  }

  @override
  void dispose() {
    ObdLiveStore.instance.removeListener(_onLive);
    super.dispose();
  }

  void _onLive() {
    final live = ObdLiveStore.instance.elmConnected;
    final now = DateTime.now();
    if (_healthLive == live &&
        _healthAt != null &&
        now.difference(_healthAt!) < const Duration(seconds: 5)) {
      return;
    }
    _healthLive = live;
    _healthAt = now;
    _applyHealth();
  }

  String _vehicleIdFrom(Map<String, dynamic> v) =>
      (v['_id'] ?? v['vehicle_id']).toString();

  String _vehicleName(Map<String, dynamic> v) =>
      v['vehicle_model']?.toString().trim().isNotEmpty == true
          ? v['vehicle_model'].toString()
          : 'Vehicle';

  Future<void> _load() async {
    if (!mounted) return;

    RideRecord? ride;
    try {
      ride = await RideDb.instance.latestRide();
    } catch (_) {
      ride = null;
    }
    if (!mounted) return;
    setState(() => _lastRide = ride);

    List<dynamic> v = const [];
    var usingDemo = false;
    try {
      v = await widget.api.vehicles();
      if (v.isEmpty) {
        v = MomentumApi.dummyVehicles();
        usingDemo = true;
      }
    } catch (_) {
      if (_vehicles.isNotEmpty && !_usingDemo) {
        v = _vehicles;
        usingDemo = false;
      } else {
        v = MomentumApi.dummyVehicles();
        usingDemo = true;
      }
    }

    if (!mounted) return;
    setState(() {
      _vehicles = v;
      _usingDemo = usingDemo;
      _lastRide = ride;
    });

    final insights = <VehicleInsightResult>[];
    final attention = <VehicleAttention>[];

    if (!usingDemo) {
      for (final raw in v) {
        final map = raw as Map<String, dynamic>;
        final id = _vehicleIdFrom(map);
        final name = _vehicleName(map);
        if (MomentumApi.isOfflineDemoVehicleId(id)) continue;
        try {
          final rows = await widget.api.vehicleData(id, limit: 1);
          if (rows.isNotEmpty) {
            final latest = rows.first as Map<String, dynamic>;
            insights.add(insightFromTelemetryRow(
              vehicleId: id,
              displayName: name,
              row: latest,
            ));
          }
          final maint = await widget.api.maintenanceRecommendations(id);
          for (final m in maint) {
            if (m is Map<String, dynamic>) {
              attention.addAll(
                mapMaintenanceRecommendationRow(vehicleLabel: name, raw: m),
              );
            }
          }
        } catch (_) {
          /* per-vehicle best-effort */
        }
      }
    }

    if (!mounted) return;
    _otherInsights = insights;
    _otherAttention = attention;
    await ObdLiveStore.instance.ensureSnapshot();
    if (!mounted) return;
    _applyHealth();
  }

  void _applyHealth() {
    if (!mounted) return;
    final insights = [..._otherInsights];
    final attention = [..._otherAttention];
    final rideName = _lastRide?.vehicleName?.trim();
    final name = rideName != null && rideName.isNotEmpty ? rideName : 'Car';
    final live = ObdLiveStore.instance.elmConnected;
    final fromAdapter = insightFromObdLive(displayName: name);
    final chosen = live ? fromAdapter : (fromAdapter ?? (_lastRide == null ? null : insightFromRide(_lastRide!)));
    if (chosen != null) {
      insights.add(chosen);
      attention.addAll(chosen.telemetryAlerts);
    }
    attention.sort((a, b) {
      if (a.isUrgent != b.isUrgent) return a.isUrgent ? -1 : 1;
      return a.title.compareTo(b.title);
    });
    setState(() {
      _fleetRollup = rollupInsights(insights, historical: !live && chosen != null);
      _attention = attention;
    });
  }

  Future<void> _openLastRide() async {
    await Navigator.of(context).push<void>(
      fadeSlidePageRoute(const LastRideReportScreen()),
    );
    if (!mounted) return;
    RideRecord? ride;
    try {
      ride = await RideDb.instance.latestRide();
    } catch (_) {
      ride = null;
    }
    setState(() => _lastRide = ride);
  }

  Color _verdictAccent(BuildContext context, RideVerdict v) {
    return switch (v) {
      RideVerdict.good => MomentumColors.good,
      RideVerdict.moderate => MomentumColors.warn,
      RideVerdict.harsh => MomentumColors.bad,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tab = widget.onNavigateToTab;

    return AppRefresh(
              onRefresh: _load,
              child: ListView(
                physics: AppRefresh.scrollPhysics,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  FadeUp(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _greeting(),
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        InfoButton(
                          title: 'Home',
                          message: _usingDemo
                              ? 'The garage is saved on this phone. Live readings and trips still work.'
                              : 'Live readings, the last trip, and anything that needs attention.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  FadeUp(
                    delay: const Duration(milliseconds: 70),
                    child: ListenableBuilder(
                      listenable: Listenable.merge([
                        ObdLiveStore.instance,
                        LocationStore.instance,
                      ]),
                      builder: (context, _) {
                        final o = ObdLiveStore.instance;
                        final gps = LocationStore.instance;
                        final connected = o.elmConnected;
                        final gpsSpeed = gps.speedKph;
                        return AppPanel(
                          accent: connected || (gpsSpeed != null && gpsSpeed > 0)
                              ? MomentumColors.accent
                              : null,
                          onTap: tab == null ? null : () => tab(2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const SectionLabel('Live'),
                                  const Spacer(),
                                  StatusPill(
                                    live: connected || gps.listening,
                                    label: connected ? 'OBD' : (gps.listening ? 'GPS' : 'OFF'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: MetricReadout(
                                      label: connected ? 'OBD speed' : 'GPS speed',
                                      value: connected
                                          ? (o.speedKph?.toString() ?? '—')
                                          : (gpsSpeed?.toString() ?? '—'),
                                      unit: 'km/h',
                                    ),
                                  ),
                                  Expanded(
                                    child: connected
                                        ? MetricReadout(
                                            label: 'Engine',
                                            value: o.rpm?.toStringAsFixed(0) ?? '—',
                                            unit: 'rpm',
                                          )
                                        : HeadingReadout(
                                            headingDeg: gps.headingDeg,
                                            cardinal: gps.headingCardinal,
                                          ),
                                  ),
                                ],
                              ),
                              if (connected) ...[
                                const SizedBox(height: 14),
                                ThinBar(
                                  value: ((o.engineLoadPct ?? 0) / 100).clamp(0, 1),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  o.notices.isNotEmpty
                                      ? o.notices.join('  ·  ')
                                      : [
                                          if (gpsSpeed != null) 'GPS $gpsSpeed km/h',
                                          if (o.coolantTempC != null)
                                            'Coolant ${o.coolantTempC!.toStringAsFixed(0)}°',
                                          if (o.engineLoadPct != null)
                                            'Load ${o.engineLoadPct!.toStringAsFixed(0)}%',
                                        ].join('  ·  '),
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: o.notices.isNotEmpty ? MomentumColors.bad : null,
                                      ),
                                ),
                              ] else if (gps.error != null) ...[
                                const SizedBox(height: 10),
                                Text(
                                  gps.error!,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeUp(
                    delay: const Duration(milliseconds: 100),
                    child: AppPanel(
                      onTap: _openLastRide,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionLabel('Last trip'),
                          const SizedBox(height: 10),
                          if (_lastRide == null)
                            Row(
                              children: [
                                Text(
                                  'No trip',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const InfoButton(
                                  title: 'Last trip',
                                  message: 'A trip saves after you drive with the adapter connected.',
                                ),
                              ],
                            )
                          else ...[
                            Text(
                              _lastRide!.verdict.name.toUpperCase(),
                              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                    color: _verdictAccent(context, _lastRide!.verdict),
                                    letterSpacing: 1.2,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${_lastRide!.sampleCount} samples  ·  ${_fmtLocal(_lastRide!.endedAt)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListenableBuilder(
                    listenable: CorridorStore.instance,
                    builder: (context, _) {
                      final usual = CorridorStore.instance.usual;
                      if (usual == null) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FadeUp(
                          delay: const Duration(milliseconds: 115),
                          child: AppPanel(
                            onTap: () => RouteWeatherScreen.open(context, usual),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SectionLabel('Usual corridor'),
                                const SizedBox(height: 8),
                                Text(
                                  usual.title,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${usual.cadenceLabel}  ·  ${usual.distanceKm.toStringAsFixed(0)} km',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  FadeUp(
                    delay: const Duration(milliseconds: 130),
                    child: AppPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionLabel('Garage health'),
                          const SizedBox(height: 12),
                          if (_fleetRollup.sourcesCount == 0)
                            const Row(
                              children: [
                                Text('No data', style: TextStyle(fontSize: 13)),
                                InfoButton(
                                  title: 'Garage health',
                                  message: 'Shown from the last adapter reading, or the last saved drive.',
                                ),
                              ],
                            )
                          else ...[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${_fleetRollup.averageScore}',
                                  style: Theme.of(context).textTheme.headlineLarge,
                                ),
                                const SizedBox(width: 8),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Text(
                                    _fleetRollup.label,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ThinBar(value: (_fleetRollup.averageScore / 100).clamp(0.0, 1.0)),
                            if (_fleetRollup.historical) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Last reading',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                            if (_fleetRollup.worstInsight != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Lowest · ${_fleetRollup.worstInsight!.displayName}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeUp(
                    delay: const Duration(milliseconds: 160),
                    child: AppPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionLabel('Attention'),
                          const SizedBox(height: 12),
                          if (_attention.isEmpty)
                            Text(
                              'None',
                              style: Theme.of(context).textTheme.bodySmall,
                            )
                          else
                            for (final item in _attention.take(6))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      margin: const EdgeInsets.only(top: 7),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: item.isUrgent
                                            ? MomentumColors.bad
                                            : MomentumColors.copper,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            style: const TextStyle(fontWeight: FontWeight.w600),
                                          ),
                                          Text(
                                            '${item.vehicleLabel}  ·  ${item.detail}',
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          if (tab != null)
                            Row(
                              children: [
                                TextButton(
                                  onPressed: () => tab(1),
                                  child: const Text('Garage'),
                                ),
                                TextButton(
                                  onPressed: () {
                                    if (_vehicles.length == 1) {
                                      final raw = _vehicles.first;
                                      if (raw is Map<String, dynamic>) {
                                        openVehicleShop(
                                          context,
                                          api: widget.api,
                                          vehicle: Vehicle.fromMap(raw),
                                        );
                                        return;
                                      }
                                    }
                                    tab(1);
                                  },
                                  child: const Text('Shop'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeUp(
                    delay: const Duration(milliseconds: 190),
                    child: Row(
                      children: [
                        Expanded(
                          child: AppPanel(
                            padding: const EdgeInsets.all(16),
                            child: MetricReadout(
                              compact: true,
                              label: 'Vehicles',
                              value: '${_vehicles.length}',
                              unit: _usingDemo ? 'demo' : 'linked',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ListenableBuilder(
                            listenable: LocationStore.instance,
                            builder: (context, _) {
                              final loc = LocationStore.instance;
                              final value = loc.loading
                                  ? '…'
                                  : loc.speedKph?.toString() ?? '—';
                              return AppPanel(
                                padding: const EdgeInsets.all(16),
                                onTap: loc.loading
                                    ? null
                                    : () => LocationStore.instance.start(),
                                child: MetricReadout(
                                  compact: true,
                                  label: 'GPS speed',
                                  value: value,
                                  unit: 'km/h',
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
    );
  }

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  static String _fmtLocal(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} '
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}
