import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('dark tokens: card surface sits above background, accent soft is translucent', () {
    final dark = OpenVaultThemeTokens.dark();
    expect(dark.isDark, isTrue);
    expect(
      dark.surfaceContainerLowest.computeLuminance(),
      greaterThan(dark.background.computeLuminance()),
    );
    expect(dark.onSurface.computeLuminance(), greaterThan(0.5));
    expect(dark.accentSoft.a, lessThan(1));
    final theme = OpenVaultTheme.dark();
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, dark.background);
  });

  test('UI font is Be Vietnam Pro, mono kept for codes', () {
    expect(OpenVaultTheme.displayFontFamily, 'Be Vietnam Pro');
    expect(OpenVaultTheme.sansFontFamily, 'Be Vietnam Pro');
    expect(OpenVaultTheme.monoFontFamily, 'Red Hat Mono');
    final theme = OpenVaultTheme.light();
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Be Vietnam Pro');
    expect(theme.textTheme.headlineLarge?.fontFamily, 'Be Vietnam Pro');
  });

  test('theme mode defaults to system and persists choice', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(appThemeModeProvider), ThemeMode.system);
    container.read(appThemeModeProvider.notifier).select(ThemeMode.dark);
    expect(container.read(appThemeModeProvider), ThemeMode.dark);
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('ov_theme_mode'), 'dark');
  });
}
