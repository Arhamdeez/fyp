import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/momentum_theme.dart';
import '../../ui/app_chrome.dart';
import '../models/route_model.dart';
import '../route_type_colors.dart';
import '../stores/routes_store.dart';

class RouteCard extends StatefulWidget {
  const RouteCard({
    super.key,
    required this.route,
    required this.isSelected,
    required this.onTap,
  });

  final RouteOption route;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  State<RouteCard> createState() => _RouteCardState();
}

class _RouteCardState extends State<RouteCard> {
  bool _isSaved = false;

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final weather = route.weather.isAvailable
        ? '${route.weather.condition}  ·  ${route.weather.tempC.round()}°'
        : route.traffic.levelLabel;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: AppPanel(
        accent: widget.isSelected ? MomentumColors.accent : null,
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        route.title.toUpperCase(),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: route.type.accentColor,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        route.subtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  route.etaLabel,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
            ),
            const SizedBox(height: 14),
            ThinBar(
              value: (route.smartScore / 100).clamp(0.0, 1.0),
              color: route.type.accentColor,
            ),
            const SizedBox(height: 10),
            Text(
              '${route.distanceLabel}  ·  $weather',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                GestureDetector(
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    setState(() => _isSaved = !_isSaved);
                    final saved =
                        await RoutesStore.instance.saveCurrentRoute(route);
                    if (saved == null && mounted) {
                      setState(() => _isSaved = false);
                    }
                  },
                  child: Icon(
                    _isSaved ? Icons.bookmark : Icons.bookmark_border,
                    size: 18,
                    color: _isSaved
                        ? MomentumColors.accent
                        : MomentumColors.muted,
                  ),
                ),
                const Spacer(),
                Text(
                  'Open',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: MomentumColors.accent,
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
