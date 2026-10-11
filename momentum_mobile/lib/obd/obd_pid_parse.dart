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

/// PIDs 01–20 that this ECU says it supports (`01 00`).
Set<int>? parseSupportedPids(String line) {
  final bytes = _extractHexBytes(line);
  if (bytes.length < 6) return null;
  for (var i = 0; i <= bytes.length - 6; i++) {
    if (bytes[i] != 0x41 || bytes[i + 1] != 0x00) continue;
    final data = bytes.sublist(i + 2, i + 6);
    final supported = <int>{};
    for (var pid = 1; pid <= 0x20; pid++) {
      final index = pid - 1;
      final byte = data[index ~/ 8];
      final bit = 7 - (index % 8);
      if ((byte & (1 << bit)) != 0) supported.add(pid);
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

/// ELM `ATRV` answer, for example `12.6V`.
double? parseBatteryVolts(String line) {
  final match = RegExp(r'(\d+\.\d+)\s*V', caseSensitive: false).firstMatch(line);
  if (match == null) return null;
  return double.tryParse(match.group(1)!);
}
