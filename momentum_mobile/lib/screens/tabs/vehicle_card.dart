import 'package:flutter/material.dart';

import '../../features/vehicle/domain/entities/vehicle.dart';
import '../../theme/momentum_theme.dart';
import '../../ui/app_chrome.dart';

class VehicleCard extends StatelessWidget {
  const VehicleCard({
    super.key,
    required this.vehicle,
    required this.onTap,
    required this.onShop,
    required this.onDelete,
    required this.selected,
    required this.onSelect,
  });

  final Vehicle vehicle;
  final VoidCallback onTap;
  final VoidCallback onShop;
  final VoidCallback onDelete;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final health = (vehicle.health * 100).toInt();
    final healthColor = health > 80
        ? MomentumColors.good
        : (health > 50 ? MomentumColors.warn : MomentumColors.bad);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppPanel(
        onTap: onTap,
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
                        vehicle.model,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${vehicle.year}  ·  ${vehicle.type}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.close, size: 18, color: MomentumColors.muted),
                  tooltip: 'Remove',
                ),
              ],
            ),
            const SizedBox(height: 16),
            ThinBar(value: vehicle.health.clamp(0.0, 1.0), color: healthColor),
            const SizedBox(height: 14),
            Row(
              children: [
                _stat('Health', '$health%', healthColor),
                _stat('Average', '${vehicle.fuelAverage} L/100', MomentumColors.paper),
                _stat('Status', vehicle.lastDrivingStatus, MomentumColors.steel),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: selected ? null : onSelect,
                    icon: Icon(selected ? Icons.check : Icons.directions_car_outlined, size: 16),
                    label: Text(selected ? 'Used for drives' : 'Use for drives'),
                  ),
                  TextButton.icon(
                    onPressed: onShop,
                    icon: const Icon(Icons.storefront_outlined, size: 16),
                    label: const Text('Shop'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(label),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w600, color: color, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
