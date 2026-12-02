import 'ride_record.dart';

/// A problem owners of this kind of car often mention, tied to how the car was driven.
class CarCaution {
  const CarCaution({required this.title, required this.plain});

  final String title;
  final String plain;
}

class CarCautionReport {
  const CarCautionReport({
    required this.vehicleLabel,
    required this.items,
    required this.clearLine,
  });

  final String vehicleLabel;
  final List<CarCaution> items;
  final String clearLine;

  bool get clear => items.isEmpty;
}

/// Local notes based on problems owners commonly discuss for a model.
/// These are not a live search of Google or forums.
CarCautionReport cautionsFor({
  required String model,
  int? year,
  required RideVerdict verdict,
  required int harshBrakes,
  required int harshAccels,
  required double maxRpm,
  required int maxSpeed,
  double? avgThrottle,
  double? maxCoolant,
}) {
  final label = _label(model, year);
  final name = model.trim().isEmpty ? 'this car' : model.trim();
  if (name == 'this car') {
    return CarCautionReport(
      vehicleLabel: 'No car selected',
      items: const [],
      clearLine: 'Select a car first.',
    );
  }
  final hardBrake = harshBrakes >= 2;
  final hardAccel = harshAccels >= 3 || (avgThrottle != null && avgThrottle >= 55);
  final highRpm = maxRpm >= 5200;
  final hot = maxCoolant != null && maxCoolant >= 100;
  final fast = maxSpeed >= 120;
  final pushed = verdict == RideVerdict.harsh || hardBrake || hardAccel || highRpm || hot;

  if (!pushed && !fast) {
    return CarCautionReport(
      vehicleLabel: label,
      items: const [],
      clearLine: 'No usual problems match this drive for $name.',
    );
  }

  final matched = <CarCaution>[];
  final covered = <_When>{};
  for (final entry in _catalog) {
    if (!_modelHits(name, entry.keys)) continue;
    if (!_triggered(entry.when, hardBrake, hardAccel, highRpm, hot, fast)) continue;
    if (entry.keys.isEmpty && covered.contains(entry.when)) continue;
    covered.add(entry.when);
    matched.add(CarCaution(title: entry.title, plain: entry.plain(name)));
  }

  if (matched.isEmpty) {
    return CarCautionReport(
      vehicleLabel: label,
      items: const [],
      clearLine: 'No usual problems match this drive for $name.',
    );
  }

  return CarCautionReport(
    vehicleLabel: label,
    items: matched.take(3).toList(),
    clearLine: '',
  );
}

bool _modelHits(String model, List<String> keys) {
  if (keys.isEmpty) return true;
  final m = model.toLowerCase();
  return keys.any(m.contains);
}

bool _triggered(
  _When when,
  bool hardBrake,
  bool hardAccel,
  bool highRpm,
  bool hot,
  bool fast,
) {
  return switch (when) {
    _When.brake => hardBrake,
    _When.accel => hardAccel,
    _When.rpm => highRpm,
    _When.heat => hot,
    _When.speed => fast,
  };
}

String _label(String model, int? year) {
  final name = model.trim().isEmpty ? 'This car' : model.trim();
  if (year == null) return name;
  return '$year $name';
}

enum _When { brake, accel, rpm, heat, speed }

class _Entry {
  const _Entry({
    required this.keys,
    required this.when,
    required this.title,
    required this.plain,
  });

  final List<String> keys;
  final _When when;
  final String title;
  final String Function(String name) plain;
}

/// Model-specific lines come first. Empty [keys] is the fallback for any car.
final List<_Entry> _catalog = [
  _Entry(
    keys: ['civic'],
    when: _When.brake,
    title: 'Uneven brakes',
    plain: (name) =>
        'Keep stopping this hard and the brakes wear unevenly. Civic owners often mention a soft pedal and rotors that start to pulse.',
  ),
  _Entry(
    keys: ['civic'],
    when: _When.accel,
    title: 'Fuel in the oil',
    plain: (name) =>
        'A lot of Civic owners, especially with the 1.5 turbo, talk about fuel thinning the oil. Staying on the throttle like this makes that more likely.',
  ),
  _Entry(
    keys: ['civic'],
    when: _When.rpm,
    title: 'Engine mounts',
    plain: (name) =>
        'High revs and hard pulls are a common way Civic motor mounts start to knock. Owners usually notice a thud when you get on or off the gas.',
  ),
  _Entry(
    keys: ['accord'],
    when: _When.accel,
    title: 'Fuel in the oil',
    plain: (name) =>
        'Accord owners with the 1.5 turbo often report fuel mixing into the oil. Hard throttle, over and over, is the pattern they describe.',
  ),
  _Entry(
    keys: ['accord'],
    when: _When.brake,
    title: 'Brake shake',
    plain: (name) =>
        'Hard stops heat the rotors. Accord drivers often say the wheel starts to shake when the brakes get used this way.',
  ),
  _Entry(
    keys: ['corolla'],
    when: _When.accel,
    title: 'Gearbox shudder',
    plain: (name) =>
        'Corolla owners often describe a shudder or a delayed pull from the gearbox after a lot of hard launches. This drive looks like that pattern.',
  ),
  _Entry(
    keys: ['corolla'],
    when: _When.brake,
    title: 'Brake pulse',
    plain: (name) =>
        'Repeated hard stops are a frequent Corolla complaint: the pedal starts to pulse as the rotors heat up.',
  ),
  _Entry(
    keys: ['camry'],
    when: _When.accel,
    title: 'Transmission shudder',
    plain: (name) =>
        'Some Camry years are known for a shudder when you jump on and off the throttle. Keeping this up is how that shows up.',
  ),
  _Entry(
    keys: ['camry'],
    when: _When.rpm,
    title: 'Oil use',
    plain: (name) =>
        'Camry owners sometimes report the engine using oil once it is worked hard for a long time. High revs are the usual story.',
  ),
  _Entry(
    keys: ['model 3', 'tesla'],
    when: _When.accel,
    title: 'Tire wear',
    plain: (name) =>
        'The complaint that comes up most for a Model 3 is tires wearing out fast. Hard launches eat the rear tires.',
  ),
  _Entry(
    keys: ['model 3', 'tesla'],
    when: _When.speed,
    title: 'Suspension knocks',
    plain: (name) =>
        'Owners who drive these cars hard often mention knocks from the suspension and worn control arms.',
  ),
  _Entry(
    keys: ['f-150', 'f150'],
    when: _When.rpm,
    title: 'Engine rattle',
    plain: (name) =>
        'F-150 owners often talk about cam-phaser rattle and harsh shifts once the engine is worked hard. High revs make both louder.',
  ),
  _Entry(
    keys: ['f-150', 'f150'],
    when: _When.heat,
    title: 'Transmission heat',
    plain: (name) =>
        'A hot transmission is a common F-150 complaint when the truck is pushed. The coolant reading on this drive is already high.',
  ),
  _Entry(
    keys: ['rav4', 'rav 4'],
    when: _When.accel,
    title: 'Harsh shifts',
    plain: (name) =>
        'RAV4 owners often say the gearbox feels hesitant, and hard throttle makes the shift feel worse.',
  ),
  _Entry(
    keys: ['cx-5', 'cx5'],
    when: _When.brake,
    title: 'Brake shake',
    plain: (name) =>
        'CX-5 drivers often report a shake through the wheel after a lot of hard stops. The rotors take the heat.',
  ),
  _Entry(
    keys: ['wrangler', 'bronco'],
    when: _When.rpm,
    title: 'Death wobble and mounts',
    plain: (name) =>
        'Wrangler and Bronco owners often mention wobble and tired engine mounts after the vehicle is driven hard.',
  ),
  _Entry(
    keys: ['leaf'],
    when: _When.accel,
    title: 'Battery heat',
    plain: (name) =>
        'Leaf owners often say hard acceleration, over and over, heats the battery and shortens how far it will go.',
  ),
  _Entry(
    keys: const [],
    when: _When.brake,
    title: 'Brakes',
    plain: (name) =>
        'Keep braking this hard and the pads wear out early. Rotors can also warp, which is the shake people usually report.',
  ),
  _Entry(
    keys: const [],
    when: _When.accel,
    title: 'Gearbox and mounts',
    plain: (name) =>
        'Jumping on the gas like this is hard on the gearbox and the engine mounts. Owners usually notice a thud or a slip first.',
  ),
  _Entry(
    keys: const [],
    when: _When.rpm,
    title: 'Engine wear',
    plain: (name) =>
        'Staying at high revs breaks the oil down faster. That is the usual path to a noisy, tired engine.',
  ),
  _Entry(
    keys: const [],
    when: _When.heat,
    title: 'Overheating',
    plain: (name) =>
        'The engine is running hot. Owners usually trace that to coolant, the water pump, or a head-gasket leak if it keeps happening.',
  ),
  _Entry(
    keys: const [],
    when: _When.speed,
    title: 'Tires and suspension',
    plain: (name) =>
        'High speed with this kind of driving wears tires and suspension bushings. Knocks and uneven tires are what people report next.',
  ),
];
