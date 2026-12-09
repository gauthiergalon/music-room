import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettingsService {
  static const String _batteryOptimizationDismissedKey =
      'battery_optimization_dismissed';

  static const String _themeModeKey = 'theme_mode';

  static AppSettingsService? _instance;
  static SharedPreferences? _prefs;

  AppSettingsService._();

  static Future<AppSettingsService> getInstance() async {
    _instance ??= AppSettingsService._();
    _prefs ??= await SharedPreferences.getInstance();
    return _instance!;
  }

  bool get batteryOptimizationDismissed {
    return _prefs?.getBool(_batteryOptimizationDismissedKey) ?? false;
  }

  Future<void> setBatteryOptimizationDismissed(bool dismissed) async {
    await _prefs?.setBool(_batteryOptimizationDismissedKey, dismissed);
  }

  /// Light, dark, or the device's setting (the default).
  ThemeMode get themeMode {
    final stored = _prefs?.getString(_themeModeKey);
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == stored,
      orElse: () => ThemeMode.system,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs?.setString(_themeModeKey, mode.name);
  }
}
