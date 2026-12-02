import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../api/momentum_api.dart';
import '../../features/vehicle/domain/entities/vehicle.dart';
import '../../motion/app_motion.dart';
import '../../theme/momentum_theme.dart';
import '../../ui/app_chrome.dart';
import '../../ui/momentum_mark.dart';
import '../vehicle_detail_screen.dart';
import 'recommendations_tab.dart';
import 'vehicle_card.dart';
import '../../features/vehicle/data/local_vehicle_store.dart';
import '../../telemetry/selected_vehicle_store.dart';

class VehicleTab extends StatefulWidget {
  const VehicleTab({super.key, required this.api});

  final MomentumApi api;

  @override
  State<VehicleTab> createState() => _VehicleTabState();
}

class _VehicleTabState extends State<VehicleTab> {
  bool _loading = true;
  List<Vehicle> _vehicles = [];
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    SelectedVehicleStore.instance.addListener(_onSelected);
    _refreshVehicles();
  }

  @override
  void dispose() {
    SelectedVehicleStore.instance.removeListener(_onSelected);
    super.dispose();
  }

  void _onSelected() {
    if (!mounted) return;
    setState(() => _selectedId = SelectedVehicleStore.instance.id);
  }

  List<Vehicle> _mergeVehicles({
    required List<Vehicle> shown,
    required List<Vehicle> local,
    required List<Vehicle> remote,
    bool placeholderIfEmpty = false,
  }) {
    final merged = <String, Vehicle>{};
    for (final v in shown) {
      if (v.id.isNotEmpty) merged[v.id] = v;
    }
    for (final v in local) {
      if (v.id.isNotEmpty) merged[v.id] = v;
    }
    for (final v in remote) {
      if (v.id.isEmpty) continue;
      final kept = merged[v.id];
      if (kept != null &&
          v.maintenanceHistory.isEmpty &&
          kept.maintenanceHistory.isNotEmpty) {
        merged[v.id] = v.withMaintenance(kept.maintenanceHistory);
      } else {
        merged[v.id] = v;
      }
    }
    final list = merged.values.toList();
    final hasReal = list.any((v) => !MomentumApi.isOfflineDemoVehicleId(v.id));
    if (hasReal) {
      list.removeWhere((v) => MomentumApi.isOfflineDemoVehicleId(v.id));
    } else if (list.isEmpty && placeholderIfEmpty) {
      list.add(Vehicle.fromMap(MomentumApi.dummyVehicles().first as Map<String, dynamic>));
    }
    return list;
  }

  Future<void> _refreshVehicles() async {
    if (!mounted) return;

    List<Vehicle> local = const [];
    try {
      local = await LocalVehicleStore.instance.getVehicles();
    } catch (e) {
      debugPrint('Local garage read failed: $e');
    }
    if (!mounted) return;
    // Paint saved cars immediately. The server round-trip must not hold the page.
    final first = _mergeVehicles(shown: _vehicles, local: local, remote: const []);
    final firstChoice = await SelectedVehicleStore.instance.resolve(first);
    if (!mounted) return;
    setState(() {
      _vehicles = first;
      _loading = false;
      _selectedId = firstChoice?.id ?? SelectedVehicleStore.instance.id;
    });

    List<Vehicle> remote = const [];
    try {
      final List<dynamic> raw = await widget.api.vehicles();
      remote = raw.map((e) {
        final map = e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map);
        return Vehicle.fromMap(map);
      }).where((v) => v.id.isNotEmpty).toList();
    } catch (e) {
      debugPrint('Remote fetch failed (probably offline): $e');
      if (!mounted) return;
      final merged = _vehicles.isEmpty
          ? _mergeVehicles(
              shown: _vehicles,
              local: local,
              remote: const [],
              placeholderIfEmpty: true,
            )
          : _vehicles;
      final chosen = await SelectedVehicleStore.instance.resolve(merged);
      if (!mounted) return;
      setState(() {
        _vehicles = merged;
        _selectedId = chosen?.id ?? SelectedVehicleStore.instance.id;
      });
      return;
    }

    if (!mounted) return;
    final merged = _mergeVehicles(
      shown: _vehicles,
      local: local,
      remote: remote,
      placeholderIfEmpty: true,
    );
    final chosen = await SelectedVehicleStore.instance.resolve(merged);
    if (!mounted) return;
    setState(() {
      _vehicles = merged;
      _selectedId = chosen?.id ?? SelectedVehicleStore.instance.id;
    });
  }

  void _upsertVehicleInState(Vehicle vehicle) {
    if (!mounted || vehicle.id.isEmpty) return;
    final merged = {for (final v in _vehicles) v.id: v};
    merged[vehicle.id] = vehicle;
    setState(() => _vehicles = merged.values.toList());
  }

  bool _shouldSaveVehicleLocallyOnError(Object e) {
    if (e is ApiException) {
      final c = e.statusCode;
      if (c == 401 || c == 403) return false;
      if (c != null && c >= 400 && c < 500) return false;
      return true;
    }
    return true;
  }

  String _addVehicleErrorMessage(Object e) {
    if (e is ApiException) {
      final c = e.statusCode;
      if (c == 401 || c == 403) {
        return 'Could not add on server — sign in again or check your session.';
      }
      if (c != null && c >= 400 && c < 500) {
        return 'Could not add: ${e.message}';
      }
      if (c != null) return 'Server error (${e.statusCode}): ${e.message}';
      return e.message.startsWith('Could not reach') || e.message.startsWith('Request timed')
          ? e.message
          : 'Could not reach server — ${e.message}';
    }
    if (e is TimeoutException) {
      return 'Request timed out — check Wi‑Fi and that the API server is running.';
    }
    if (e is SocketException || e is http.ClientException) {
      return 'No network connection to the server — check the API address (e.g. LAN IP on a real phone).';
    }
    return 'Could not add vehicle: $e';
  }

  Future<void> _addVehicleDialog() async {
    final model = TextEditingController(text: 'My Honda Civic');
    final type = TextEditingController(text: 'Sedan');
    final year = TextEditingController(text: '2022');
    
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Vehicle'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: model, decoration: const InputDecoration(labelText: 'Model (e.g. Civic)')),
            const SizedBox(height: 12),
            TextField(controller: type, decoration: const InputDecoration(labelText: 'Type (e.g. Sedan, SUV)')),
            const SizedBox(height: 12),
            TextField(controller: year, decoration: const InputDecoration(labelText: 'Year'), keyboardType: TextInputType.number),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add Vehicle')),
        ],
      ),
    );

    if (ok == true && mounted) {
      final vModel = model.text.trim();
      final vType = type.text.trim();
      final vYear = int.tryParse(year.text.trim()) ?? 2022;

      try {
        final created = await widget.api.createVehicle(
          model: vModel,
          type: vType,
          year: vYear,
        );
        var vehicle = Vehicle.fromMap(created);
        if (vehicle.id.isEmpty) {
          vehicle = vehicle.withId('local-${DateTime.now().millisecondsSinceEpoch}');
        }
        if (vehicle.model == 'Unknown Model') {
          vehicle = Vehicle(
            id: vehicle.id,
            model: vModel,
            type: vType,
            year: vYear,
            lastDrivenAt: DateTime.now(),
          );
        }
        await LocalVehicleStore.instance.saveVehicle(vehicle);
        await SelectedVehicleStore.instance.select(vehicle.id);
        _upsertVehicleInState(vehicle);
      } catch (e) {
        if (_shouldSaveVehicleLocallyOnError(e)) {
          final localV = Vehicle(
            id: 'local-${DateTime.now().millisecondsSinceEpoch}',
            model: vModel,
            type: vType,
            year: vYear,
            lastDrivenAt: DateTime.now(),
          );
          await LocalVehicleStore.instance.saveVehicle(localV);
          await SelectedVehicleStore.instance.select(localV.id);
          _upsertVehicleInState(localV);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Saved ${vModel.isEmpty ? 'vehicle' : vModel} on this device. ${_addVehicleErrorMessage(e)}',
                ),
              ),
            );
          }
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(_addVehicleErrorMessage(e))),
          );
        }
      }
    }
  }

  Future<void> _deleteVehicle(Vehicle v) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Vehicle'),
        content: Text('Are you sure you want to remove ${v.model}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true), 
            child: Text('Delete', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
      // Always remove from local store if it's there
      await LocalVehicleStore.instance.removeVehicle(v.id);
      await SelectedVehicleStore.instance.forget(v.id);
      
      try {
        await widget.api.deleteVehicle(v.id);
      } catch (e) {
        debugPrint('Failed to delete from server (offline): $e');
      }
      
      await _refreshVehicles();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _loading
          ? const MomentumLoading()
          : AppRefresh(
              onRefresh: _refreshVehicles,
              child: ListView(
                physics: AppRefresh.scrollPhysics,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  FadeUp(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SectionLabel('Collection'),
                              const SizedBox(height: 6),
                              Text(
                                'Garage',
                                style: Theme.of(context).textTheme.headlineMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _vehicles.length == 1
                                    ? 'One vehicle'
                                    : '${_vehicles.length} vehicles',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        FilledButton(
                          onPressed: _addVehicleDialog,
                          child: const Text('Add'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  ..._vehicles.asMap().entries.map(
                        (e) => FadeUp(
                          delay: Duration(milliseconds: 40 * e.key),
                          child: VehicleCard(
                            vehicle: e.value,
                            selected: e.value.id == _selectedId,
                            onSelect: () => SelectedVehicleStore.instance.select(e.value.id),
                            onTap: () => Navigator.push(
                              context,
                              fadeSlidePageRoute(
                                VehicleDetailScreen(vehicle: e.value, api: widget.api),
                              ),
                            ),
                            onShop: () => openVehicleShop(
                              context,
                              api: widget.api,
                              vehicle: e.value,
                            ),
                            onDelete: () => _deleteVehicle(e.value),
                          ),
                        ),
                      ),
                  if (_vehicles.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        children: [
                          const Text(
                            'No cars',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: MomentumColors.paper,
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextButton(
                            onPressed: _addVehicleDialog,
                            child: const Text('Add vehicle'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
