import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/brand_avatar.dart';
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

  test('dark accent surfaces are solid with white foreground', () {
    for (final preset in OpenVaultAccentPreset.values) {
      final dark = OpenVaultThemeTokens.dark(accent: preset);
      expect(dark.onPrimary, Colors.white);
      expect(dark.onPrimaryContainer, Colors.white);
      expect(dark.onSecondaryContainer, Colors.white);
      expect(dark.accentSurface, preset.primary);
      expect(dark.onAccentSurface, Colors.white);
      // Hero ramp never starts from the pale primary tint.
      expect(dark.accentHeroGradient, isNot(contains(dark.primary)));
      for (final c in dark.accentHeroGradient) {
        expect(c.computeLuminance(), lessThan(0.35));
      }
      // Light Mode surface/gradient unchanged.
      final light = OpenVaultThemeTokens.light(accent: preset);
      expect(light.accentSurface, light.primary);
      expect(light.accentHeroGradient.first, light.primary);
      expect(light.accentHeroGradient[1], light.primaryContainer);
    }
    final theme = OpenVaultTheme.dark();
    final filled = theme.filledButtonTheme.style!;
    expect(
      filled.backgroundColor!.resolve({}),
      OpenVaultThemeTokens.dark().accentSurface,
    );
    expect(filled.foregroundColor!.resolve({}), Colors.white);
    final segmented = theme.segmentedButtonTheme.style!;
    expect(
      segmented.backgroundColor!.resolve({WidgetState.selected}),
      OpenVaultThemeTokens.dark().accentSurface,
    );
    expect(
      segmented.foregroundColor!.resolve({WidgetState.selected}),
      Colors.white,
    );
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

  test('decorative icon chips are neutral grey in both modes', () {
    for (final preset in OpenVaultAccentPreset.values) {
      final light = OpenVaultThemeTokens.light(accent: preset);
      final dark = OpenVaultThemeTokens.dark(accent: preset);

      // Light: pale grey chip with a near-black glyph, still clearly
      // distinct from the white cards it sits on.
      expect(light.iconChipFg, const Color(0xFF16181D));
      expect(light.iconChipBg.computeLuminance(), greaterThan(0.82));
      expect(light.iconChipBg.computeLuminance(), lessThan(0.92));

      // Dark: mid grey chip with a white glyph.
      expect(dark.iconChipFg, Colors.white);
      expect(dark.iconChipBg.computeLuminance(), lessThan(0.06));

      for (final tokens in [light, dark]) {
        expect(
          HSLColor.fromColor(tokens.iconChipBg).saturation,
          lessThan(0.15),
        );
      }
    }
  });

  testWidgets('urgent avatar tile is faint grey with readable letter', (
    tester,
  ) async {
    for (final dark in [false, true]) {
      final tokens = dark
          ? OpenVaultThemeTokens.dark()
          : OpenVaultThemeTokens.light();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: dark ? OpenVaultTheme.dark() : OpenVaultTheme.light(),
            home: Scaffold(
              body: BrandAvatar(
                title: 'Alpha',
                size: 40,
                tintColor: tokens.iconChipBg,
                foregroundColor: tokens.iconChipFg,
              ),
            ),
          ),
        ),
      );
      final tile = tester.widget<Container>(
        find.descendant(
          of: find.byType(BrandAvatar),
          matching: find.byType(Container),
        ),
      );
      expect((tile.decoration! as BoxDecoration).color, tokens.iconChipBg);
      expect(HSLColor.fromColor(tokens.iconChipBg).saturation, lessThan(0.15));
      expect(
        tester.widget<Text>(find.text('A')).style?.color,
        tokens.iconChipFg,
      );
    }
  });

  test('card colours stay solid in dark mode', () {
    // Pale dark-mode tints deepen to a saturated card face, same hue.
    for (final preset in OpenVaultAccentPreset.values) {
      final solid = solidCardColor(preset.onContainer);
      expect(solid.computeLuminance(), lessThan(0.35));
      expect(
        (HSLColor.fromColor(solid).hue -
                HSLColor.fromColor(preset.onContainer).hue)
            .abs(),
        lessThan(2),
      );
    }
    // Already-deep card colours are untouched.
    const green = Color(0xFF007A3D);
    expect(solidCardColor(green), green);
    // Pale grey still darkens enough for white text.
    expect(
      solidCardColor(const Color(0xFFC9CCD4)).computeLuminance(),
      lessThan(0.35),
    );
  });
}
