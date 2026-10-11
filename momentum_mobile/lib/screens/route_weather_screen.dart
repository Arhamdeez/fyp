import 'package:flutter/material.dart';

import '../motion/app_motion.dart';
import '../routes/models/detected_route.dart';
import '../routes/services/corridor_weather_service.dart';
import '../theme/momentum_theme.dart';
import '../ui/app_chrome.dart';
import '../ui/momentum_mark.dart';

class RouteWeatherScreen extends StatefulWidget {
  const RouteWeatherScreen({super.key, required this.route});

  final DetectedRoute route;

  static Future<void> open(BuildContext context, DetectedRoute route) {
    return Navigator.of(context).push<void>(
      fadeSlidePageRoute(RouteWeatherScreen(route: route)),
    );
  }

  @override
  State<RouteWeatherScreen> createState() => _RouteWeatherScreenState();
}

class _RouteWeatherScreenState extends State<RouteWeatherScreen> {
  CorridorWeather? _weather;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_weather == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _error = null);
    }
    try {
      final w = await CorridorWeatherService.instance.forRoute(
        originLat: widget.route.originLat,
        originLng: widget.route.originLng,
        destLat: widget.route.destLat,
        destLng: widget.route.destLng,
        distanceKm: widget.route.distanceKm,
      );
      if (!mounted) return;
      setState(() {
        _weather = w;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.route;
    return Scaffold(
      appBar: AppBar(title: const Text('Route weather')),
      body: _loading
          ? const MomentumLoading()
          : AppRefresh(
              onRefresh: _load,
              child: ListView(
                physics: AppRefresh.scrollPhysics,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
                children: [
                  FadeUp(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionLabel(r.cadenceLabel),
                        const SizedBox(height: 6),
                        Text(r.title, style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 6),
                        Text(
                          '${r.distanceKm.toStringAsFixed(1)} km  ·  ${r.tripCount} trips',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (_error != null)
                    AppPanel(child: Text(_error!))
                  else if (_weather != null) ...[
                    FadeUp(
                      delay: const Duration(milliseconds: 40),
                      child: AppPanel(
                        accent: _weather!.hazard ? MomentumColors.copper : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionLabel('Along the route'),
                            const SizedBox(height: 10),
                            Text(
                              _weather!.headline,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _weather!.advice,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const SectionLabel('Samples'),
                    const SizedBox(height: 10),
                    for (final s in _weather!.samples)
                      _SegmentTile(sample: s),
                    if (_weather!.samples.any((s) => s.hours.isNotEmpty)) ...[
                      const SizedBox(height: 8),
                      const SectionLabel('Next hours · start'),
                      const SizedBox(height: 10),
                      _HourStrip(hours: _weather!.samples.first.hours),
                    ],
                  ],
                ],
              ),
            ),
    );
  }
}

class _SegmentTile extends StatelessWidget {
  const _SegmentTile({required this.sample});

  final CorridorSample sample;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppPanel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              child: Text(
                sample.label,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
            Expanded(
              child: Text(
                sample.available ? sample.condition : '—',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              sample.available ? '${sample.tempC.round()}°' : '',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (sample.wet) ...[
              const SizedBox(width: 8),
              const Icon(Icons.water_drop_outlined, size: 16, color: MomentumColors.steel),
            ],
          ],
        ),
      ),
    );
  }
}

class _HourStrip extends StatelessWidget {
  const _HourStrip({required this.hours});

  final List<HourOutlook> hours;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: hours.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final h = hours[i];
          return Container(
            width: 76,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: MomentumColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MomentumColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${h.at.hour.toString().padLeft(2, '0')}:00',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const Spacer(),
                Text(
                  '${h.tempC.round()}°',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                ),
                Text(
                  h.rainChance > 0 ? '${h.rainChance}%' : h.condition,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
