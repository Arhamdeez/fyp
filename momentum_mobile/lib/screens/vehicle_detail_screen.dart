import 'package:flutter/material.dart';
import '../api/momentum_api.dart';
import '../features/vehicle/data/local_vehicle_store.dart';
import '../features/vehicle/domain/entities/vehicle.dart';
import '../telemetry/known_car_issues.dart';
import '../telemetry/ride_db.dart';
import '../telemetry/ride_record.dart';
import '../telemetry/selected_vehicle_store.dart';
import '../theme/momentum_theme.dart';
import '../ui/app_chrome.dart';
import '../ui/momentum_mark.dart';
import 'dart:math' as math;

import 'tabs/recommendations_tab.dart';

class VehicleDetailScreen extends StatefulWidget {
  const VehicleDetailScreen({super.key, required this.vehicle, required this.api});

  final Vehicle vehicle;
  final MomentumApi api;

  @override
  State<VehicleDetailScreen> createState() => _VehicleDetailScreenState();
}

class _VehicleDetailScreenState extends State<VehicleDetailScreen> {
  bool _loading = true;
  List<dynamic> _samples = [];
  List<MaintenanceRecord> _records = [];
  List<RideRecord> _rides = const [];
  late Vehicle _vehicle;

  @override
  void initState() {
    super.initState();
    _vehicle = widget.vehicle;
    _records = List<MaintenanceRecord>.from(widget.vehicle.maintenanceHistory);
    _loadData();
  }

  Future<void> _loadSavedRecords() async {
    final saved = await LocalVehicleStore.instance.getVehicles();
    final match = saved.where((v) => v.id == widget.vehicle.id);
    if (!mounted || match.isEmpty) return;
    setState(() {
      _vehicle = match.first;
      _records = List<MaintenanceRecord>.from(match.first.maintenanceHistory);
    });
  }

  Future<void> _addRecord() async {
    final draft = await showDialog<_RecordDraft>(
      context: context,
      builder: (ctx) => const _AddRecordDialog(),
    );
    if (draft == null || !mounted) return;
    await _saveRecords([
      MaintenanceRecord(
        type: draft.type,
        date: DateTime.now(),
        mileage: draft.mileage,
        notes: draft.notes,
      ),
      ..._records,
    ]);
  }

  Future<void> _editRecord(int index) async {
    final current = _records[index];
    final draft = await showDialog<_RecordDraft>(
      context: context,
      builder: (ctx) => _AddRecordDialog(existing: current),
    );
    if (draft == null || !mounted) return;
    final next = [..._records];
    next[index] = MaintenanceRecord(
      type: draft.type,
      date: current.date,
      mileage: draft.mileage,
      notes: draft.notes,
    );
    await _saveRecords(next);
  }

  Future<void> _deleteRecord(int index) async {
    final record = _records[index];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete record'),
        content: Text('Remove this ${record.type} record?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final next = [..._records]..removeAt(index);
    await _saveRecords(next);
  }

  Future<void> _saveRecords(List<MaintenanceRecord> next) async {
    final updated = _vehicle.withMaintenance(next);
    await LocalVehicleStore.instance.saveVehicle(updated);
    if (!mounted) return;
    setState(() {
      _vehicle = updated;
      _records = next;
    });
  }

  Future<void> _loadData() async {
    await _loadSavedRecords();
    try {
      final saved = await RideDb.instance.listRecent(limit: 40);
      await SelectedVehicleStore.instance.ensureLoaded();
      final selectedHere = SelectedVehicleStore.instance.id == widget.vehicle.id;
      final mine = saved.where((ride) {
        final moved = ride.maxSpeedKph >= 5 && ride.duration.inSeconds >= 30;
        final kept = moved || ride.duration.inSeconds >= 180;
        if (!kept) return false;
        if (ride.vehicleId == widget.vehicle.id) return true;
        if (selectedHere && (ride.vehicleId == null || ride.vehicleId!.isEmpty)) return true;
        return false;
      }).toList();
      if (mounted) setState(() => _rides = mine);
    } catch (_) {}
    try {
      if (widget.vehicle.id.startsWith('local')) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      final samples = await widget.api.vehicleData(widget.vehicle.id);
      if (mounted) {
        setState(() {
          _samples = samples;
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('Detail fetch failed: $e');
      if (mounted) {
        setState(() => _loading = false);
        // We don't show a snackbar here to avoid annoying the user in offline mode
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _vehicle;

    return Scaffold(
      appBar: AppBar(
        title: Text(v.model),
        actions: [
          TextButton(
            onPressed: () => openVehicleShop(
              context,
              api: widget.api,
              vehicle: widget.vehicle,
            ),
            child: const Text('Shop'),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: MomentumColors.muted),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _loading
          ? const MomentumLoading()
          : AppRefresh(
              onRefresh: _loadData,
              child: ListView(
                physics: AppRefresh.scrollPhysics,
                padding: const EdgeInsets.all(16),
                children: [
                  _buildHeader(context, v),
                  const SizedBox(height: 24),
                  _buildStatusCards(context, v),
                  const SizedBox(height: 24),
                  _buildMaintenanceSection(context),
                  const SizedBox(height: 24),
                  _buildDrivingHistory(context),
                  const SizedBox(height: 24),
                  _buildObdSection(context),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _buildHeader(BuildContext context, Vehicle v) {
    return AppPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.model, style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 4),
                    Text(
                      '${v.year}  ·  ${v.type.toUpperCase()}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Text(
                v.id.substring(math.max(0, v.id.length - 6)),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
          const SizedBox(height: 18),
          ThinBar(value: v.health.clamp(0.0, 1.0)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: MetricReadout(
                  compact: true,
                  label: 'Health',
                  value: '${(v.health * 100).toInt()}',
                  unit: '%',
                ),
              ),
              Expanded(
                child: MetricReadout(
                  compact: true,
                  label: 'Average',
                  value: '${v.fuelAverage}',
                  unit: 'L/100',
                ),
              ),
              Expanded(
                child: MetricReadout(
                  compact: true,
                  label: 'Status',
                  value: v.lastDrivingStatus,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCards(BuildContext context, Vehicle v) {
    return Row(
      children: [
        Expanded(
          child: _buildInfoCard(
            context,
            'Tire Pressure',
            'Optimal',
            Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Text('${v.tirePressures[0]} psi'),
                    Text('${v.tirePressures[1]} psi'),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Text('${v.tirePressures[2]} psi'),
                    Text('${v.tirePressures[3]} psi'),
                  ],
                ),
              ],
            ),
            Icons.tire_repair,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildInfoCard(
            context,
            'Last drive',
            _rides.isNotEmpty
                ? _formatTimeAgo(_rides.first.endedAt)
                : (_vehicle.lastDrivenAt != null ? _formatTimeAgo(_vehicle.lastDrivenAt!) : 'Not saved yet'),
            _lastDriveBody(),
            Icons.access_time,
          ),
        ),
      ],
    );
  }

  Widget _lastDriveBody() {
    if (_rides.isEmpty) {
      return const Text('None');
    }
    final ride = _rides.first;
    final report = cautionsFor(
      model: _vehicle.model,
      year: _vehicle.year,
      verdict: ride.verdict,
      harshBrakes: ride.harshBrakingCount,
      harshAccels: ride.harshAccelCount,
      maxRpm: ride.maxRpm,
      maxSpeed: ride.maxSpeedKph,
      avgThrottle: ride.readings.avgThrottlePct,
      maxCoolant: ride.readings.maxCoolantC,
    );
    final problem = report.clear ? report.clearLine : report.items.first.title;
    return Text('${ride.plainTitle}\n$problem');
  }

  Widget _buildInfoCard(BuildContext context, String title, String subtitle, Widget content, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            ],
          ),
          const SizedBox(height: 12),
          Text(subtitle, style: TextStyle(color: scheme.primary, fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 8),
          DefaultTextStyle(
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            child: content,
          ),
        ],
      ),
    );
  }

  Widget _buildMaintenanceSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Service records',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              TextButton(onPressed: _addRecord, child: const Text('Add record')),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (_records.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              'None',
              style: TextStyle(color: MomentumColors.muted),
            ),
          )
        else
          for (var i = 0; i < _records.length; i++)
            _RecordCard(
              record: _records[i],
              onEdit: () => _editRecord(i),
              onDelete: () => _deleteRecord(i),
            ),
      ],
    );
  }

  String _problemFor(RideRecord ride) {
    final report = cautionsFor(
      model: _vehicle.model,
      year: _vehicle.year,
      verdict: ride.verdict,
      harshBrakes: ride.harshBrakingCount,
      harshAccels: ride.harshAccelCount,
      maxRpm: ride.maxRpm,
      maxSpeed: ride.maxSpeedKph,
      avgThrottle: ride.readings.avgThrottlePct,
      maxCoolant: ride.readings.maxCoolantC,
    );
    if (report.clear) return report.clearLine;
    return report.items.map((item) => item.title).join(' · ');
  }

  Widget _buildDrivingHistory(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('How you drove', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (_rides.isEmpty && _samples.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('None')))
        else if (_rides.isNotEmpty)
          for (final ride in _rides.take(6))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(ride.plainTitle, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        InfoButton(title: ride.plainTitle, message: ride.plainDetail),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${_vehicle.year} ${_vehicle.model}', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Text(
                      _problemFor(ride),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            )
        else
          Container(
            height: 200,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
            ),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _samples.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final s = _samples[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.directions_car, size: 16, color: scheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Speed: ${s['speed']} km/h · RPM: ${s['rpm']}', style: const TextStyle(fontWeight: FontWeight.w500)),
                            Text(s['timestamp']?.toString() ?? 'Just now', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
                          ],
                        ),
                      ),
                      Text(
                        (s['speed'] ?? 0) > 80 ? 'Fast' : 'Stable',
                        style: TextStyle(
                          color: (s['speed'] ?? 0) > 80 ? Colors.red : Colors.green,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildObdSection(BuildContext context) {
    if (_samples.isEmpty) return const SizedBox();
    
    final last = _samples.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('OBD Scanner Information', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _buildObdBadge(context, 'Engine Temp', '${last['engine_temp'] ?? 92}°C', Icons.thermostat),
            _buildObdBadge(context, 'Engine Load', '${last['engine_load'] ?? 15}%', Icons.analytics),
            _buildObdBadge(context, 'Throttle', '${last['throttle_position'] ?? 12}%', Icons.settings_input_component),
            _buildObdBadge(context, 'Fuel Level', '${last['fuel_level'] ?? 45}%', Icons.local_gas_station),
          ],
        ),
      ],
    );
  }

  Widget _buildObdBadge(BuildContext context, String label, String value, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: (MediaQuery.of(context).size.width - 44) / 2,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.secondaryContainer),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSecondaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 10, color: scheme.onSecondaryContainer.withValues(alpha: 0.7))),
                Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: scheme.onSecondaryContainer)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTimeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    return 'Just now';
  }
}

class _RecordDraft {
  const _RecordDraft({required this.type, required this.mileage, required this.notes});

  final String type;
  final double mileage;
  final String notes;
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.record,
    required this.onEdit,
    required this.onDelete,
  });

  final MaintenanceRecord record;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final d = record.date;
    final date = '${d.day}/${d.month}/${d.year}';
    final km = record.mileage <= 0 ? 'Mileage not set' : '${_grouped(record.mileage.round())} km';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(record.type, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('$date  ·  $km', style: Theme.of(context).textTheme.bodySmall),
            if (record.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(record.notes),
            ],
            const SizedBox(height: 4),
            Row(
              children: [
                TextButton(onPressed: onEdit, child: const Text('Edit')),
                TextButton(onPressed: onDelete, child: const Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _grouped(int n) {
  final text = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) out.write(',');
    out.write(text[i]);
  }
  return out.toString();
}

class _AddRecordDialog extends StatefulWidget {
  const _AddRecordDialog({this.existing});

  final MaintenanceRecord? existing;

  @override
  State<_AddRecordDialog> createState() => _AddRecordDialogState();
}

class _AddRecordDialogState extends State<_AddRecordDialog> {
  static const _kinds = ['Oil change', 'Tires', 'Brakes', 'Tuning', 'Battery', 'Other'];

  late final TextEditingController _mileage;
  late final TextEditingController _notes;
  late String _type;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final savedType = existing?.type.trim() ?? '';
    _type = savedType.isEmpty ? 'Oil change' : savedType;
    _mileage = TextEditingController(
      text: existing == null || existing.mileage <= 0 ? '' : existing.mileage.round().toString(),
    );
    _notes = TextEditingController(text: existing?.notes ?? '');
  }

  @override
  void dispose() {
    _mileage.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add record' : 'Edit record'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Service'),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _type,
                  items: [
                    for (final kind in [
                      ..._kinds,
                      if (!_kinds.contains(_type)) _type,
                    ])
                      DropdownMenuItem(value: kind, child: Text(kind)),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _type = value);
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _mileage,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Mileage (km)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            Navigator.pop(
              context,
              _RecordDraft(
                type: _type,
                mileage: double.tryParse(_mileage.text.trim()) ?? 0,
                notes: _notes.text.trim(),
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
