import 'package:flutter/material.dart';

import '../live/obd_live_store.dart';
import '../theme/momentum_theme.dart';
import '../ui/app_chrome.dart';

/// Every live sensor, including the ones kept off the main Live screen.
class ObdSensorsScreen extends StatelessWidget {
  const ObdSensorsScreen({super.key});

  static const _sample = <(String, String)>[
    ('Speed', '48 km/h'),
    ('Engine speed', '2400 rpm'),
    ('Throttle', '72%'),
    ('Engine load', '61%'),
    ('Coolant', '107°C'),
    ('Intake air', '34°C'),
    ('Fuel level', '12%'),
    ('Air flow', '18.4 g/s'),
    ('Battery', '11.9 V'),
    ('Check engine', 'On · 1 code'),
    ('Short fuel trim', '+14% · rich'),
    ('Long fuel trim', '+4% · normal'),
    ('Timing', '18°'),
    ('Oxygen sensor', '0.82 V'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sensors')),
      body: ListenableBuilder(
        listenable: ObdLiveStore.instance,
        builder: (context, _) {
          final live = ObdLiveStore.instance;
          final connected = live.elmConnected;
          final rows = connected ? live.sensorRows : _sample;
          final notices = connected ? live.notices : const ['Engine is getting hot', 'Battery is weak', 'Fuel is low'];
          return AppRefresh(
            onRefresh: () async {},
            child: ListView(
            physics: AppRefresh.scrollPhysics,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Text(
                connected
                    ? (live.adapterLabel ?? 'Live from the adapter')
                    : 'Sample, until the adapter is connected.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (notices.isNotEmpty) ...[
                const SizedBox(height: 14),
                AppPanel(
                  accent: MomentumColors.warn,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in notices)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(line),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              const SectionLabel('Readings'),
              const SizedBox(height: 10),
              AppPanel(
                child: Column(
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 128,
                            child: Text(rows[i].$1, style: Theme.of(context).textTheme.bodySmall),
                          ),
                          Expanded(child: Text(rows[i].$2)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          );
        },
      ),
    );
  }
}
