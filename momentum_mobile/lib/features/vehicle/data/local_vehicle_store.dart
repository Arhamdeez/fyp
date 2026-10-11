import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/entities/vehicle.dart';

class LocalVehicleStore {
  LocalVehicleStore._();
  static final LocalVehicleStore instance = LocalVehicleStore._();

  static const String _kKey = 'local_vehicles';

  Future<List<Vehicle>> getVehicles() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String>? raw = prefs.getStringList(_kKey);
    if (raw == null) return [];
    final out = <Vehicle>[];
    for (final e in raw) {
      try {
        final decoded = jsonDecode(e);
        if (decoded is Map<String, dynamic>) {
          out.add(Vehicle.fromMap(decoded));
        } else if (decoded is Map) {
          out.add(Vehicle.fromMap(Map<String, dynamic>.from(decoded)));
        }
      } catch (_) {
        // Skip a corrupt row instead of failing the whole garage.
      }
    }
    return out;
  }

  Future<void> saveVehicle(Vehicle vehicle) async {
    if (vehicle.id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final List<Vehicle> current = await getVehicles();
    current.removeWhere((e) => e.id == vehicle.id);
    current.add(vehicle);
    await prefs.setStringList(
      _kKey,
      current.map((e) => jsonEncode(e.toMap())).toList(),
    );
  }

  Future<void> removeVehicle(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final List<Vehicle> current = await getVehicles();
    current.removeWhere((e) => e.id == id);
    await prefs.setStringList(
      _kKey,
      current.map((e) => jsonEncode(e.toMap())).toList(),
    );
  }
}
