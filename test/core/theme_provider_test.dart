import 'package:doc_viewer_app/core/theme/theme_provider.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('themeModeProvider', () {
    test('defaults to system and loads/persists light and dark modes', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.system);

      await container
          .read(themeModeProvider.notifier)
          .toggleBrightness(Brightness.light);
      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(prefs.getString('doc_vault_theme_mode_v1'), 'dark');

      await container
          .read(themeModeProvider.notifier)
          .toggleBrightness(Brightness.dark);
      expect(container.read(themeModeProvider), ThemeMode.light);
      expect(prefs.getString('doc_vault_theme_mode_v1'), 'light');

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.system);
      expect(container.read(themeModeProvider), ThemeMode.system);
      expect(prefs.getString('doc_vault_theme_mode_v1'), 'system');
    });

    test('restores saved dark mode from SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'doc_vault_theme_mode_v1': 'dark',
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.dark);
    });
  });
}
