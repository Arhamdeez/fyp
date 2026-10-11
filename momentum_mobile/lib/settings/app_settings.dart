import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

const _kApiBase = 'settings_api_base';

/// Device settings that have to survive a restart.
class AppSettings {
  static Future<String?> loadApiBase() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kApiBase);
    if (saved == null || saved.trim().isEmpty) return null;
    return normalizeApiBaseUrl(saved);
  }

  static Future<void> saveApiBase(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kApiBase, normalizeApiBaseUrl(value));
  }

  static Future<void> clearApiBase() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kApiBase);
  }
}
