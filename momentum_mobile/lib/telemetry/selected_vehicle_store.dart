import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/vehicle/data/local_vehicle_store.dart';
import '../features/vehicle/domain/entities/vehicle.dart';
import 'ride_record.dart';

/// The car the Drive tab and new trips belong to.
class SelectedVehicleStore extends ChangeNotifier {
  SelectedVehicleStore._();
  static final SelectedVehicleStore instance = SelectedVehicleStore._();

  static const _key = 'selected_vehicle_id';

  String? id;
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    id = prefs.getString(_key);
    _loaded = true;
  }

  Future<void> select(String vehicleId) async {
    if (vehicleId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, vehicleId);
    id = vehicleId;
    _loaded = true;
    notifyListeners();
  }

  Future<void> forget(String vehicleId) async {
    await ensureLoaded();
    if (id != vehicleId) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    id = null;
    notifyListeners();
  }

  /// The chosen car, or the only saved car. Several cars and no choice returns null.
  Future<Vehicle?> resolve(List<Vehicle> cars) async {
    await ensureLoaded();
    final usable = cars.where(_usable).toList();
    if (id != null) {
      final match = usable.where((c) => c.id == id);
      if (match.isNotEmpty) return match.first;
    }
    if (usable.length == 1) {
      await select(usable.first.id);
      return usable.first;
    }
    return null;
  }
}

bool _usable(Vehicle car) {
  final name = car.model.trim();
  return car.id.isNotEmpty && name.isNotEmpty && name != 'Unknown Model';
}

String vehicleDriveName(Vehicle car) => '${car.year} ${car.model}'.trim();

/// Stamp the selected car onto a finished ride and remember how it was driven.
Future<RideRecord> attachSelectedCar(RideRecord ride) async {
  final cars = await LocalVehicleStore.instance.getVehicles();
  final car = await SelectedVehicleStore.instance.resolve(cars);
  if (car == null) return ride;
  final status = switch (ride.verdict) {
    RideVerdict.good => 'Good',
    RideVerdict.moderate => 'Moderate',
    RideVerdict.harsh => 'Harsh',
  };
  await LocalVehicleStore.instance.saveVehicle(
    car.withLastDrive(status: status, when: ride.endedAt),
  );
  return ride.withVehicle(id: car.id, name: vehicleDriveName(car));
}
