import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme.dart';
import 'package:mobile/services/app_settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('light and dark themes both follow the cover colour', () {
    final light = AppTheme.lightThemeWithSeed(Colors.teal);
    final dark = AppTheme.darkThemeWithSeed(Colors.teal);

    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(light.colorScheme.surface, isNot(dark.colorScheme.surface));

    // Another cover gives another palette, in either brightness.
    expect(
      light.colorScheme.primary,
      isNot(AppTheme.lightThemeWithSeed(Colors.deepPurple).colorScheme.primary),
    );
    expect(
      dark.colorScheme.primary,
      isNot(AppTheme.darkThemeWithSeed(Colors.deepPurple).colorScheme.primary),
    );
  });

  test(
    'the theme choice is remembered, the device setting by default',
    () async {
      SharedPreferences.setMockInitialValues({});
      final settings = await AppSettingsService.getInstance();
      expect(settings.themeMode, ThemeMode.system);

      await settings.setThemeMode(ThemeMode.dark);
      expect(settings.themeMode, ThemeMode.dark);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_mode'), 'dark');

      await prefs.setString('theme_mode', 'unknown');
      expect(settings.themeMode, ThemeMode.system);
    },
  );
}
