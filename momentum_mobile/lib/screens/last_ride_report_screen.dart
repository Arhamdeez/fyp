import 'dart:async';

import 'package:flutter/material.dart';

import '../telemetry/ride_db.dart';
import '../telemetry/ride_demo.dart';
import '../telemetry/ride_record.dart';
import '../telemetry/selected_vehicle_store.dart';
import '../theme/momentum_theme.dart';
import '../ui/app_chrome.dart';
import '../ui/momentum_mark.dart';

class LastRideReportScreen extends StatefulWidget {
  const LastRideReportScreen({super.key});

  @override
  State<LastRideReportScreen> createState() => _LastRideReportScreenState();
}

class _LastRideReportScreenState extends State<LastRideReportScreen> {
  RideRecord? _ride;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ride = await RideDb.instance.latestRide();
      if (!mounted) return;
      setState(() {
        _ride = ride;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _saveDemoRide(String mode) async {
    final rec = mode == 'harsh' ? RideDemo.stressful() : RideDemo.smooth();
    try {
      await RideDb.instance.insertRide(await attachSelectedCar(rec));
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Demo ride saved')),
      );
    } catch (e, st) {
      debugPrint('Demo insert failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Demo save failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Last ride'),
        actions: [
          IconButton(
            tooltip: 'Reload',
            onPressed: () {
              setState(() {
                _loading = true;
                _error = null;
              });
              unawaited(_load());
            },
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            tooltip: 'Demo rides',
            onSelected: (v) => unawaited(_saveDemoRide(v)),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'smooth', child: Text('Demo · smooth')),
              PopupMenuItem(value: 'harsh', child: Text('Demo · harsh')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const MomentumLoading()
          : AppRefresh(
              onRefresh: _load,
              child: ListView(
              physics: AppRefresh.scrollPhysics,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                if (_error != null) ...[
                  const SizedBox(height: 48),
                  Text(
                    'Could not load rides: $_error',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: FilledButton(
                      onPressed: _load,
                      child: const Text('Retry'),
                    ),
                  ),
                ] else if (_ride == null) ...[
                  const SizedBox(height: 48),
                  const Center(
                    child: Column(
                      children: [
                        Text(
                          'No ride yet',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                        ),
                        InfoButton(
                          title: 'Last ride',
                          message: 'A ride saves after you drive with the adapter connected and the gauges go quiet.',
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                FadeUp(child: _VerdictBanner(verdict: _ride!.verdict)),
                const SizedBox(height: 16),
                if (_ride!.adapterLabel != null)
                  Text(
                    _ride!.adapterLabel!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                const SizedBox(height: 4),
                Text(
                  '${_ride!.startedAt.toLocal()}  →  ${_ride!.endedAt.toLocal()}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 18),
                ..._ride!.summaryLines.map(
                  (line) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: SizedBox(
                            width: 6,
                            height: 6,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: MomentumColors.copper,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(line)),
                      ],
                    ),
                  ),
                ),
                ],
              ],
            ),
            ),
    );
  }
}

class _VerdictBanner extends StatelessWidget {
  const _VerdictBanner({required this.verdict});

  final RideVerdict verdict;

  @override
  Widget build(BuildContext context) {
    late final Color fg;
    late final String headline;

    switch (verdict) {
      case RideVerdict.good:
        fg = MomentumColors.good;
        headline = 'GOOD';
      case RideVerdict.moderate:
        fg = MomentumColors.warn;
        headline = 'MODERATE';
      case RideVerdict.harsh:
        fg = MomentumColors.bad;
        headline = 'HARSH';
    }

    return AppPanel(
      accent: fg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  headline,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        color: fg,
                        letterSpacing: 1.4,
                      ),
                ),
              ),
              const InfoButton(
                title: 'Verdict',
                message: 'From revs, hard braking, and hard acceleration on this drive.',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
