/// Decode Mode 01 responses from ELM327.
///
/// Accepts common variants:
/// - `41 0D 3A`
/// - `7E8 03 41 0D 3A`
/// - `410D3A`
List<int> _extractHexBytes(String line) {
  final matches = RegExp(r'[0-9A-Fa-f]{2}').allMatches(line);
  return [
    for (final m in matches) int.tryParse(m.group(0)!, radix: 16) ?? -1,
  ].where((b) => b >= 0).toList();
}

int? parseSpeedKph(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x0D) {
      return bytes[i + 2];
    }
  }
  return null;
}

double? parseRpm(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 4) return null;
  for (var i = 0; i <= bytes.length - 4; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x0C) {
      final a = bytes[i + 2];
      final b = bytes[i + 3];
      return ((a * 256) + b) / 4.0;
    }
  }
  return null;
}

/// Engine load (PID 04): percentage (0–100) = A * 100 / 255.
double? parseEngineLoadPct(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x04) {
      final a = bytes[i + 2];
      return (a * 100.0) / 255.0;
    }
  }
  return null;
}

/// Engine coolant temperature (PID 05): degC = A - 40.
double? parseCoolantTempC(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x05) {
      final a = bytes[i + 2];
      return a - 40.0;
    }
  }
  return null;
}

/// Intake air temperature (PID 0F): degC = A - 40.
double? parseIntakeTempC(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x0F) {
      final a = bytes[i + 2];
      return a - 40.0;
    }
  }
  return null;
}

/// Throttle position (PID 11): percentage (0–100) = A * 100 / 255.
double? parseThrottlePct(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x11) {
      final a = bytes[i + 2];
      return (a * 100.0) / 255.0;
    }
  }
  return null;
}

/// PIDs named by a support bitmap: `01 00` (01–20), `01 20` (21–40),
/// `01 40` (41–60), or `01 60` (61–80).
///
/// Fuel level is PID 2F, so it only appears in the `01 20` block.
Set<int>? parseSupportedPids(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 6) return null;
  const bases = {0x00, 0x20, 0x40, 0x60};
  for (var i = 0; i <= bytes.length - 6; i++) {
    if (bytes[i] != 0x41 || !bases.contains(bytes[i + 1])) continue;
    final base = bytes[i + 1];
    final data = bytes.sublist(i + 2, i + 6);
    final supported = <int>{};
    for (var offset = 1; offset <= 0x20; offset++) {
      final index = offset - 1;
      final byte = data[index ~/ 8];
      final bit = 7 - (index % 8);
      if ((byte & (1 << bit)) != 0) supported.add(base + offset);
    }
    return supported;
  }
  return null;
}

/// PID 01: check-engine lamp and how many codes are stored.
({bool on, int count})? parseCheckEngine(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x01) {
      final a = bytes[i + 2];
      return (on: (a & 0x80) != 0, count: a & 0x7F);
    }
  }
  return null;
}

/// Short or long fuel trim (PID 06 / 07): percent = (A - 128) * 100 / 128.
double? parseFuelTrimPct(String line, int pid) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == pid) {
      final a = bytes[i + 2];
      return (a - 128) * 100.0 / 128.0;
    }
  }
  return null;
}

/// Timing advance (PID 0E): degrees = A / 2 - 64.
double? parseTimingAdvanceDeg(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x0E) {
      return bytes[i + 2] / 2.0 - 64.0;
    }
  }
  return null;
}

/// Mass air flow (PID 10): g/s = ((A * 256) + B) / 100.
double? parseMafGs(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 4) return null;
  for (var i = 0; i <= bytes.length - 4; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x10) {
      return ((bytes[i + 2] * 256) + bytes[i + 3]) / 100.0;
    }
  }
  return null;
}

/// Oxygen sensor voltage, bank 1 sensor 1 (PID 14): volts = A / 200.
double? parseO2Volts(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x14) {
      return bytes[i + 2] / 200.0;
    }
  }
  return null;
}

/// Fuel tank level (PID 2F): percent = A * 100 / 255.
double? parseFuelLevelPct(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 3) return null;
  for (var i = 0; i <= bytes.length - 3; i++) {
    if (bytes[i] == 0x41 && bytes[i + 1] == 0x2F) {
      return bytes[i + 2] * 100.0 / 255.0;
    }
  }
  return null;
}

/// Honda City tank level from mode 22 DID 7029 (`22 70 29` on the gauge module).
///
/// The level is a 16-bit liter value at data bytes 12–13, in hundredths of a
/// litre. The City's petrol tank is 40 L, so that becomes a percentage.
double? parseHondaCityFuelPct(List<String> lines) {
  const tankLiters = 40.0;
  final payload = <int>[];
  for (final raw in lines) {
    var line = raw.trim();
    if (line.isEmpty) continue;
    final upper = line.toUpperCase();
    if (upper == 'OK' ||
        upper.startsWith('NO DATA') ||
        upper.startsWith('SEARCHING') ||
        upper.startsWith('STOPPED') ||
        upper.startsWith('UNABLE') ||
        upper.startsWith('CAN ERROR') ||
        upper.startsWith('?')) {
      continue;
    }
    if (RegExp(r'^[0-9A-F]{1,3}$').hasMatch(upper)) continue;
    final indexed = RegExp(r'^[0-9A-F]:\s*(.*)$').firstMatch(upper);
    if (indexed != null) line = indexed.group(1)!;
    payload.addAll(_extractHexBytes(line));
  }

  for (var i = 0; i <= payload.length - 17; i++) {
    if (payload[i] != 0x62 || payload[i + 1] != 0x70 || payload[i + 2] != 0x29) {
      continue;
    }
    final data = payload.sublist(i + 3);
    if (data.length < 14) continue;
    final hi = data[12];
    final lo = data[13];
    final big = ((hi << 8) | lo) / 100.0;
    final little = ((lo << 8) | hi) / 100.0;
    final liters = big <= 70 ? big : (little <= 70 ? little : null);
    if (liters == null) continue;
    return (liters / tankLiters * 100).clamp(0.0, 100.0).toDouble();
  }
  return null;
}

/// ELM `ATRV` answer, for example `12.6V`.
double? parseBatteryVolts(String line) {
  final match = RegExp(r'(\d+\.\d+)\s*V', caseSensitive: false).firstMatch(line);
  if (match == null) return null;
  return double.tryParse(match.group(1)!);
}
