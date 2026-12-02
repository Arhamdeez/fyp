class Vehicle {
  final String id;
  final String model;
  final String type;
  final int year;
  final String? vin;
  final double health; // 0.0 to 1.0
  final double fuelAverage;
  final List<String> tirePressures;
  final String lastDrivingStatus; // 'Good', 'Harsh', 'Moderate'
  final DateTime? lastDrivenAt;
  final List<MaintenanceRecord> maintenanceHistory;

  Vehicle({
    required this.id,
    required this.model,
    required this.type,
    required this.year,
    this.vin,
    this.health = 0.95,
    this.fuelAverage = 12.5,
    this.tirePressures = const ['32', '32', '31', '32'],
    this.lastDrivingStatus = 'Good',
    this.lastDrivenAt,
    this.maintenanceHistory = const [],
  });

  factory Vehicle.fromMap(Map<String, dynamic> map) {
    return Vehicle(
      id: _readId(map),
      model: _readString(map['vehicle_model']) ?? 'Unknown Model',
      type: _readString(map['vehicle_type']) ?? 'Unknown Type',
      year: _readInt(map['year']) ?? DateTime.now().year,
      vin: _readString(map['vin']),
      health: _readDouble(map['health']) ?? 0.92,
      fuelAverage: _readDouble(map['fuel_average']) ?? 14.2,
      tirePressures: _readStringList(map['tire_pressures']) ??
          const ['32', '32', '31', '32'],
      lastDrivingStatus: _readString(map['last_driving_status']) ?? 'Good',
      lastDrivenAt: _readDate(map['last_driven_at']),
      maintenanceHistory: _readMaintenance(map['maintenance_history']),
    );
  }

  /// Copy with a guaranteed non-empty id (used when the server omits `_id`).
  Vehicle withId(String id) => Vehicle(
        id: id,
        model: model,
        type: type,
        year: year,
        vin: vin,
        health: health,
        fuelAverage: fuelAverage,
        tirePressures: tirePressures,
        lastDrivingStatus: lastDrivingStatus,
        lastDrivenAt: lastDrivenAt,
        maintenanceHistory: maintenanceHistory,
      );

  Vehicle withMaintenance(List<MaintenanceRecord> records) => Vehicle(
        id: id,
        model: model,
        type: type,
        year: year,
        vin: vin,
        health: health,
        fuelAverage: fuelAverage,
        tirePressures: tirePressures,
        lastDrivingStatus: lastDrivingStatus,
        lastDrivenAt: lastDrivenAt,
        maintenanceHistory: records,
      );

  Vehicle withLastDrive({required String status, required DateTime when}) => Vehicle(
        id: id,
        model: model,
        type: type,
        year: year,
        vin: vin,
        health: health,
        fuelAverage: fuelAverage,
        tirePressures: tirePressures,
        lastDrivingStatus: status,
        lastDrivenAt: when,
        maintenanceHistory: maintenanceHistory,
      );

  Map<String, dynamic> toMap() {
    return {
      '_id': id,
      'vehicle_model': model,
      'vehicle_type': type,
      'year': year,
      'vin': vin,
      'health': health,
      'fuel_average': fuelAverage,
      'tire_pressures': tirePressures,
      'last_driving_status': lastDrivingStatus,
      'last_driven_at': lastDrivenAt?.toIso8601String(),
      'maintenance_history': maintenanceHistory.map((e) => e.toMap()).toList(),
    };
  }
}

class MaintenanceRecord {
  final String type; // 'Oil Change', 'Tuning', 'Tire Rotation', etc.
  final DateTime date;
  final double mileage;
  final String notes;

  MaintenanceRecord({
    required this.type,
    required this.date,
    required this.mileage,
    this.notes = '',
  });

  factory MaintenanceRecord.fromMap(Map<String, dynamic> map) {
    return MaintenanceRecord(
      type: _readString(map['type']) ?? 'Service',
      date: _readDate(map['date']) ?? DateTime.now(),
      mileage: _readDouble(map['mileage']) ?? 0,
      notes: _readString(map['notes']) ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'type': type,
        'date': date.toIso8601String(),
        'mileage': mileage,
        'notes': notes,
      };
}

String _readId(Map<String, dynamic> map) {
  final raw = map['_id'] ?? map['id'] ?? map['vehicle_id'];
  if (raw == null) return '';
  if (raw is String) return raw;
  if (raw is num) return raw.toString();
  if (raw is Map) {
    final oid = raw[r'$oid'] ?? raw['oid'] ?? raw['_id'];
    if (oid != null) return oid.toString();
  }
  final s = raw.toString();
  return s == 'null' ? '' : s;
}

String? _readString(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty || s == 'null' ? null : s;
}

int? _readInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim());
  return null;
}

double? _readDouble(dynamic v) {
  if (v is double) return v;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim());
  return null;
}

DateTime? _readDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  if (v is int) {
    final ms = v > 9999999999 ? v : v * 1000;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }
  return DateTime.tryParse(v.toString());
}

List<String>? _readStringList(dynamic v) {
  if (v is! List) return null;
  return v.map((e) => e.toString()).toList();
}

List<MaintenanceRecord> _readMaintenance(dynamic v) {
  if (v is! List) return const [];
  final out = <MaintenanceRecord>[];
  for (final e in v) {
    if (e is Map<String, dynamic>) {
      out.add(MaintenanceRecord.fromMap(e));
    } else if (e is Map) {
      out.add(MaintenanceRecord.fromMap(Map<String, dynamic>.from(e)));
    }
  }
  return out;
}
