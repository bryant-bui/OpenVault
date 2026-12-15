import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ov_tokens.g.dart';

export 'ov_tokens.g.dart';

enum DynamicBackgroundMode { wave, grid }

class AccentPresetNotifier extends Notifier<OpenVaultAccentPreset> {
  @override
  OpenVaultAccentPreset build() => OpenVaultAccentPreset.royalBlue;

  void select(OpenVaultAccentPreset preset) => state = preset;
}

final accentPresetProvider =
    NotifierProvider<AccentPresetNotifier, OpenVaultAccentPreset>(
  AccentPresetNotifier.new,
);

class AppLocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() => const Locale('vi');

  void select(Locale locale) {
    if (locale.languageCode == 'vi' || locale.languageCode == 'en') {
      state = Locale(locale.languageCode);
    }
  }
}

final appLocaleProvider = NotifierProvider<AppLocaleNotifier, Locale>(
  AppLocaleNotifier.new,
);

class DynamicBackgroundNotifier extends Notifier<DynamicBackgroundMode> {
  @override
  DynamicBackgroundMode build() => DynamicBackgroundMode.wave;

  void select(DynamicBackgroundMode mode) => state = mode;
}

final dynamicBackgroundProvider =
    NotifierProvider<DynamicBackgroundNotifier, DynamicBackgroundMode>(
  DynamicBackgroundNotifier.new,
);

class DynamicBgEnabledNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void setEnabled(bool enabled) => state = enabled;
}

final dynamicBgEnabledProvider = NotifierProvider<DynamicBgEnabledNotifier, bool>(
  DynamicBgEnabledNotifier.new,
);

extension OvThemeContext on BuildContext {
  OpenVaultThemeTokens get ov =>
      Theme.of(this).extension<OpenVaultThemeTokens>() ??
      OpenVaultThemeTokens.light();
}

abstract final class OpenVaultTheme {
  static const String displayFontFamily = 'Wix Madefor Display';
  static const String sansFontFamily = 'Instrument Sans';
  static const String monoFontFamily = 'Red Hat Mono';

  static TextStyle monoStyle({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double? height,
  }) {
    return TextStyle(
      fontFamily: monoFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      height: height ?? (18 / 13),
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static ThemeData light({
    OpenVaultAccentPreset accent = OpenVaultAccentPreset.royalBlue,
  }) {
    final tokens = OpenVaultThemeTokens.light(accent: accent);

    final colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: tokens.primary,
      onPrimary: tokens.onPrimary,
      primaryContainer: tokens.primaryContainer,
      onPrimaryContainer: tokens.onPrimaryContainer,
      secondary: tokens.secondary,
      onSecondary: tokens.onSecondary,
      secondaryContainer: tokens.secondaryContainer,
      onSecondaryContainer: tokens.onSecondaryContainer,
      tertiary: tokens.tertiary,
      onTertiary: tokens.onTertiary,
      tertiaryContainer: tokens.tertiaryContainer,
      onTertiaryContainer: tokens.onTertiaryContainer,
      error: tokens.error,
      onError: tokens.onError,
      errorContainer: tokens.errorContainer,
      onErrorContainer: tokens.onErrorContainer,
      surface: tokens.surface,
      onSurface: tokens.onSurface,
      surfaceContainerLowest: tokens.surfaceContainerLowest,
      surfaceContainerLow: tokens.surfaceContainerLow,
      surfaceContainer: tokens.surfaceContainer,
      surfaceContainerHigh: tokens.surfaceContainerHigh,
      surfaceContainerHighest: tokens.surfaceContainerHighest,
      onSurfaceVariant: tokens.onSurfaceVariant,
      outline: tokens.outline,
      outlineVariant: tokens.outlineVariant,
      inverseSurface: tokens.inverseSurface,
      onInverseSurface: tokens.inverseOnSurface,
      inversePrimary: tokens.inversePrimary,
      shadow: tokens.inverseSurface.withValues(alpha: 0.14),
      scrim: tokens.inverseSurface.withValues(alpha: 0.55),
    );

    final textTheme = TextTheme(
      displayLarge: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 36 / 32,
        letterSpacing: -0.5,
        color: tokens.onSurface,
      ),
      headlineLarge: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 34 / 28,
        letterSpacing: -0.4,
        color: tokens.onSurface,
      ),
      headlineMedium: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 26 / 20,
        letterSpacing: -0.2,
        color: tokens.onSurface,
      ),
      titleLarge: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 26 / 20,
        letterSpacing: -0.2,
        color: tokens.onSurface,
      ),
      titleMedium: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 22 / 16,
        letterSpacing: -0.1,
        color: tokens.onSurface,
      ),
      bodyLarge: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 22 / 16,
        color: tokens.onSurface,
      ),
      bodyMedium: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
        color: tokens.onSurface,
      ),
      bodySmall: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 16 / 12,
        letterSpacing: 0.1,
        color: tokens.onSurfaceVariant,
      ),
      labelLarge: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 18 / 14,
        letterSpacing: 0.1,
        color: tokens.onSurface,
      ),
      labelMedium: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        letterSpacing: 0.3,
        color: tokens.onSurfaceVariant,
      ),
      labelSmall: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        letterSpacing: 0.3,
        color: tokens.onSurfaceVariant,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.background,
      fontFamily: sansFontFamily,
      textTheme: textTheme,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: tokens.onSurface,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OvRadius.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(OvRadius.md),
          borderSide: BorderSide(color: tokens.primaryContainer, width: 1.5),
        ),
      ),
    );
  }
}
