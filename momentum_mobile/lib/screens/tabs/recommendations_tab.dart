import 'package:flutter/material.dart';

import '../../api/momentum_api.dart';
import '../../features/vehicle/domain/entities/vehicle.dart';
import '../../motion/app_motion.dart';
import '../../theme/momentum_theme.dart';
import '../../ui/app_chrome.dart';
import '../../ui/momentum_mark.dart';

Future<void> openVehicleShop(
  BuildContext context, {
  required MomentumApi api,
  required Vehicle vehicle,
}) {
  return Navigator.of(context).push<void>(
    fadeSlidePageRoute(RecommendationsTab(api: api, vehicle: vehicle)),
  );
}

class RecommendationsTab extends StatefulWidget {
  const RecommendationsTab({
    super.key,
    required this.api,
    required this.vehicle,
  });

  final MomentumApi api;
  final Vehicle vehicle;

  @override
  State<RecommendationsTab> createState() => _RecommendationsTabState();
}

class _RecommendationsTabState extends State<RecommendationsTab> {
  final _commuteKm = TextEditingController(text: '15');
  List<dynamic> _items = const [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _commuteKm.dispose();
    super.dispose();
  }

  bool _belongsToVehicle(Map<String, dynamic> r) {
    final id = (r['vehicle_id'] ?? r['vehicleId'])?.toString();
    if (id == null || id.isEmpty || id == 'null') return true;
    return id == widget.vehicle.id;
  }

  Future<void> _boot() async {
    List<dynamic> recs = const [];
    try {
      recs = await widget.api.listRecommendations();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _items = recs.whereType<Map<String, dynamic>>().where(_belongsToVehicle).toList();
      _loading = false;
    });
  }

  Future<void> _generate() async {
    final km = double.tryParse(_commuteKm.text.trim());
    setState(() => _busy = true);
    try {
      final created = await widget.api.generateRecommendations(
        widget.vehicle.id,
        commuteKm: km,
      );
      if (!mounted) return;
      setState(() => _items = created);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Recommendations updated')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    return Scaffold(
      appBar: AppBar(
        title: Text(v.model),
      ),
      body: _loading
          ? const MomentumLoading()
          : AppRefresh(
              onRefresh: _boot,
              child: ListView(
              physics: AppRefresh.scrollPhysics,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                FadeUp(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel('Catalog'),
                      const SizedBox(height: 6),
                      Text(
                        'Shop',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${v.year}  ·  ${v.type}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FadeUp(
                  delay: const Duration(milliseconds: 50),
                  child: AppPanel(
                    child: Column(
                      children: [
                        TextField(
                          controller: _commuteKm,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Typical commute (km)'),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _busy ? null : _generate,
                            child: Text(_busy ? 'Working…' : 'Generate'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const SectionLabel('Saved'),
                const SizedBox(height: 10),
                if (_items.isEmpty)
                  Text(
                    'None yet for this car.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  ..._items.map((raw) {
                    final r = raw as Map<String, dynamic>;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (r['recommendation_type']?.toString() ?? '').toUpperCase(),
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: MomentumColors.accent,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(r['description']?.toString() ?? ''),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
            ),
    );
  }
}
