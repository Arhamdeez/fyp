import 'package:flutter/material.dart';

import '../../screens/route_weather_screen.dart';
import '../../theme/momentum_theme.dart';
import '../../ui/app_chrome.dart';
import '../../ui/momentum_mark.dart';
import '../models/detected_route.dart';
import '../stores/corridor_store.dart';

class LearnedRoutesPanel extends StatefulWidget {
  const LearnedRoutesPanel({super.key});

  @override
  State<LearnedRoutesPanel> createState() => _LearnedRoutesPanelState();
}

class _LearnedRoutesPanelState extends State<LearnedRoutesPanel> {
  @override
  void initState() {
    super.initState();
    CorridorStore.instance.ensure();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: CorridorStore.instance,
      builder: (context, _) {
        final store = CorridorStore.instance;
        if (store.loading && store.routes.isEmpty) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: MomentumLoading(markWidth: 140),
          );
        }
        if (store.routes.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionLabel('Usual routes'),
              const SizedBox(height: 10),
              for (final route in store.routes.take(4))
                _LearnedTile(route: route),
            ],
          ),
        );
      },
    );
  }
}

class _LearnedTile extends StatelessWidget {
  const _LearnedTile({required this.route});

  final DetectedRoute route;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppPanel(
        onTap: () => RouteWeatherScreen.open(context, route),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(route.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                    '${route.cadenceLabel}  ·  ${route.distanceKm.toStringAsFixed(0)} km',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Text(
              'Forecast',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: MomentumColors.accent,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
