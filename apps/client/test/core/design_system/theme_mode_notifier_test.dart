import 'package:client/core/design_system/theme/theme_mode_notifier.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ThemeModeNotifier', () {
    test('defaults to ThemeMode.system when storage is empty', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.system);
    });

    test('persists and restores ThemeMode via SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final firstContainer = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      await firstContainer
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      expect(firstContainer.read(themeModeProvider), ThemeMode.dark);
      expect(prefs.getString(ThemeModeNotifier.storageKey), 'dark');
      firstContainer.dispose();

      final secondContainer = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(secondContainer.dispose);
      expect(secondContainer.read(themeModeProvider), ThemeMode.dark);
    });

    test('toggleLightDark switches between light and dark and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await container.read(themeModeProvider.notifier).toggleLightDark();
      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(prefs.getString(ThemeModeNotifier.storageKey), 'dark');

      await container.read(themeModeProvider.notifier).toggleLightDark();
      expect(container.read(themeModeProvider), ThemeMode.light);
      expect(prefs.getString(ThemeModeNotifier.storageKey), 'light');
    });

    test('falls back safely to ThemeMode.system on corrupted storage value', () async {
      SharedPreferences.setMockInitialValues({
        ThemeModeNotifier.storageKey: 'invalid_mode',
      });
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.system);
    });
  });
}
