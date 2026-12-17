// GENERATED CODE — DO NOT EDIT BY HAND.
// Run: npm --workspace=@openvault/design-tokens run build

import 'package:flutter/material.dart';

enum OpenVaultAccentPreset {
  royalBlue(
    id: 'royal_blue',
    labelVi: 'Blue Royal',
    labelEn: 'Royal Blue',
    primary: Color(0xFF2454E8),
    container: Color(0xFF003BC3),
    onContainer: Color(0xFFDADFFF),
    soft: Color(0xFFEDF1FE),
  ),
  indigo(
    id: 'indigo',
    labelVi: 'Indigo',
    labelEn: 'Indigo',
    primary: Color(0xFF5B4BE7),
    container: Color(0xFF4338CA),
    onContainer: Color(0xFFE0E7FF),
    soft: Color(0xFFEEF2FF),
  ),
  emerald(
    id: 'emerald',
    labelVi: 'Ngọc lục bảo',
    labelEn: 'Emerald',
    primary: Color(0xFF0D9488),
    container: Color(0xFF0F766E),
    onContainer: Color(0xFFCCFBF1),
    soft: Color(0xFFE6FAF7),
  ),
  amber(
    id: 'amber',
    labelVi: 'Hổ phách',
    labelEn: 'Amber',
    primary: Color(0xFFD97706),
    container: Color(0xFFB45309),
    onContainer: Color(0xFFFEF3C7),
    soft: Color(0xFFFEF6E6),
  ),
  coral(
    id: 'coral',
    labelVi: 'Hồng san hô',
    labelEn: 'Coral Rose',
    primary: Color(0xFFE11D48),
    container: Color(0xFFBE123C),
    onContainer: Color(0xFFFFE4E6),
    soft: Color(0xFFFFF0F2),
  ),
  graphite(
    id: 'graphite',
    labelVi: 'Graphite',
    labelEn: 'Graphite',
    primary: Color(0xFF334155),
    container: Color(0xFF1E293B),
    onContainer: Color(0xFFE2E8F0),
    soft: Color(0xFFF1F5F9),
  );

  const OpenVaultAccentPreset({
    required this.id,
    required this.labelVi,
    required this.labelEn,
    required this.primary,
    required this.container,
    required this.onContainer,
    required this.soft,
  });

  final String id;
  final String labelVi;
  final String labelEn;
  final Color primary;
  final Color container;
  final Color onContainer;
  final Color soft;

  static OpenVaultAccentPreset fromId(String? id) {
    return values.firstWhere(
      (e) => e.id == id,
      orElse: () => OpenVaultAccentPreset.royalBlue,
    );
  }
}

@immutable
class OpenVaultThemeTokens extends ThemeExtension<OpenVaultThemeTokens> {
  const OpenVaultThemeTokens({
    required this.isDark,
    required this.royalBlue,
    required this.accentSoft,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.tertiary,
    required this.onTertiary,
    required this.tertiaryContainer,
    required this.onTertiaryContainer,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.error,
    required this.onError,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.background,
    required this.onBackground,
    required this.surface,
    required this.surfaceDim,
    required this.surfaceBright,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.onSurface,
    required this.surfaceVariant,
    required this.onSurfaceVariant,
    required this.outline,
    required this.outlineVariant,
    required this.inverseSurface,
    required this.inverseOnSurface,
    required this.inversePrimary,
    required this.passwordDigit,
    required this.passwordSymbol,
    required this.navActiveFg,
    required this.navInactiveFg,
  });

  final bool isDark;
  final Color royalBlue;
  final Color accentSoft;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color tertiary;
  final Color onTertiary;
  final Color tertiaryContainer;
  final Color onTertiaryContainer;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color background;
  final Color onBackground;
  final Color surface;
  final Color surfaceDim;
  final Color surfaceBright;
  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color onSurface;
  final Color surfaceVariant;
  final Color onSurfaceVariant;
  final Color outline;
  final Color outlineVariant;
  final Color inverseSurface;
  final Color inverseOnSurface;
  final Color inversePrimary;
  final Color passwordDigit;
  final Color passwordSymbol;
  final Color navActiveFg;
  final Color navInactiveFg;

  factory OpenVaultThemeTokens.light({
    OpenVaultAccentPreset accent = OpenVaultAccentPreset.royalBlue,
  }) {
    return OpenVaultThemeTokens(
      isDark: false,
      royalBlue: Color(0xFF2454E8),
      accentSoft: accent.soft,
      primary: accent == OpenVaultAccentPreset.royalBlue
          ? Color(0xFF003BC3)
          : accent.container,
      onPrimary: Color(0xFFFFFFFF),
      primaryContainer: accent.primary,
      onPrimaryContainer: Color(0xFFDADFFF),
      secondary: Color(0xFF4B5B9A),
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFA9B8FE),
      onSecondaryContainer: Color(0xFF374785),
      tertiary: Color(0xFF892B00),
      onTertiary: Color(0xFFFFFFFF),
      tertiaryContainer: Color(0xFFB23A00),
      onTertiaryContainer: Color(0xFFFFD8CB),
      success: Color(0xFF0E7032),
      successSoft: Color(0xFFE6F5EC),
      warning: Color(0xFFAD5F05),
      warningSoft: Color(0xFFFEF3E2),
      error: Color(0xFFBA1A1A),
      onError: Color(0xFFFFFFFF),
      errorContainer: Color(0xFFFFDAD6),
      onErrorContainer: Color(0xFF93000A),
      background: Color(0xFFF4F5F7),
      onBackground: Color(0xFF191B24),
      surface: Color(0xFFF4F5F7),
      surfaceDim: Color(0xFFD9DCE1),
      surfaceBright: Color(0xFFFFFFFF),
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFEEF0F3),
      surfaceContainer: Color(0xFFE8EAEE),
      surfaceContainerHigh: Color(0xFFE2E5EA),
      surfaceContainerHighest: Color(0xFFDBDEE4),
      onSurface: Color(0xFF191B24),
      surfaceVariant: Color(0xFFE3E6EB),
      onSurfaceVariant: Color(0xFF45484F),
      outline: Color(0xFF74767D),
      outlineVariant: Color(0xFFC9CCD4),
      inverseSurface: Color(0xFF2E3039),
      inverseOnSurface: Color(0xFFF0F0FC),
      inversePrimary: Color(0xFFB7C4FF),
      passwordDigit: Color(0xFF003BC3),
      passwordSymbol: Color(0xFFBA1A1A),
      navActiveFg: Color(0xFF2649B8),
      navInactiveFg: Color(0xFF6B778C),
    );
  }

  /// Wave 2 Dark Mode placeholder tokens (on hold until palette is finalized).
  factory OpenVaultThemeTokens.darkPlaceholder({
    OpenVaultAccentPreset accent = OpenVaultAccentPreset.royalBlue,
  }) {
    return OpenVaultThemeTokens(
      isDark: true,
      royalBlue: accent.primary,
      accentSoft: accent.soft,
      primary: Color(0xFFB7C4FF),
      onPrimary: Color(0xFF002584),
      primaryContainer: Color(0xFF2454E8),
      onPrimaryContainer: Color(0xFFDADFFF),
      secondary: Color(0xFFB7C4FF),
      onSecondary: Color(0xFF1B2B68),
      secondaryContainer: Color(0xFF354583),
      onSecondaryContainer: Color(0xFFA6B5FB),
      tertiary: Color(0xFFFFB59B),
      onTertiary: Color(0xFF5C1A00),
      tertiaryContainer: Color(0xFFB23A00),
      onTertiaryContainer: Color(0xFFFFD8CB),
      success: Color(0xFF4ADE80),
      successSoft: Color(0xFF122E1F),
      warning: Color(0xFFFBBF24),
      warningSoft: Color(0xFF362510),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
      errorContainer: Color(0xFF93000A),
      onErrorContainer: Color(0xFFFFDAD6),
      background: Color(0xFF11131B),
      onBackground: Color(0xFFE2E1EE),
      surface: Color(0xFF11131B),
      surfaceDim: Color(0xFF0C0E16),
      surfaceBright: Color(0xFF373942),
      surfaceContainerLowest: Color(0xFF0C0E16),
      surfaceContainerLow: Color(0xFF191B24),
      surfaceContainer: Color(0xFF1E1F28),
      surfaceContainerHigh: Color(0xFF282933),
      surfaceContainerHighest: Color(0xFF33343E),
      onSurface: Color(0xFFE2E1EE),
      surfaceVariant: Color(0xFF434655),
      onSurfaceVariant: Color(0xFFC4C5D8),
      outline: Color(0xFF8E90A1),
      outlineVariant: Color(0xFF434655),
      inverseSurface: Color(0xFFE2E1EE),
      inverseOnSurface: Color(0xFF2E3039),
      inversePrimary: Color(0xFF1B4EE3),
      passwordDigit: Color(0xFFB7C4FF),
      passwordSymbol: Color(0xFFFFB4AB),
      navActiveFg: Color(0xFFB7C4FF),
      navInactiveFg: Color(0xFF8E90A1),
    );
  }

  @override
  OpenVaultThemeTokens copyWith({
    bool? isDark,
    Color? royalBlue,
    Color? accentSoft,
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? secondary,
    Color? onSecondary,
    Color? secondaryContainer,
    Color? onSecondaryContainer,
    Color? tertiary,
    Color? onTertiary,
    Color? tertiaryContainer,
    Color? onTertiaryContainer,
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? error,
    Color? onError,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? background,
    Color? onBackground,
    Color? surface,
    Color? surfaceDim,
    Color? surfaceBright,
    Color? surfaceContainerLowest,
    Color? surfaceContainerLow,
    Color? surfaceContainer,
    Color? surfaceContainerHigh,
    Color? surfaceContainerHighest,
    Color? onSurface,
    Color? surfaceVariant,
    Color? onSurfaceVariant,
    Color? outline,
    Color? outlineVariant,
    Color? inverseSurface,
    Color? inverseOnSurface,
    Color? inversePrimary,
    Color? passwordDigit,
    Color? passwordSymbol,
    Color? navActiveFg,
    Color? navInactiveFg,
  }) {
    return OpenVaultThemeTokens(
      isDark: isDark ?? this.isDark,
      royalBlue: royalBlue ?? this.royalBlue,
      accentSoft: accentSoft ?? this.accentSoft,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      secondary: secondary ?? this.secondary,
      onSecondary: onSecondary ?? this.onSecondary,
      secondaryContainer: secondaryContainer ?? this.secondaryContainer,
      onSecondaryContainer: onSecondaryContainer ?? this.onSecondaryContainer,
      tertiary: tertiary ?? this.tertiary,
      onTertiary: onTertiary ?? this.onTertiary,
      tertiaryContainer: tertiaryContainer ?? this.tertiaryContainer,
      onTertiaryContainer: onTertiaryContainer ?? this.onTertiaryContainer,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      error: error ?? this.error,
      onError: onError ?? this.onError,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      background: background ?? this.background,
      onBackground: onBackground ?? this.onBackground,
      surface: surface ?? this.surface,
      surfaceDim: surfaceDim ?? this.surfaceDim,
      surfaceBright: surfaceBright ?? this.surfaceBright,
      surfaceContainerLowest:
          surfaceContainerLowest ?? this.surfaceContainerLowest,
      surfaceContainerLow: surfaceContainerLow ?? this.surfaceContainerLow,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceContainerHigh: surfaceContainerHigh ?? this.surfaceContainerHigh,
      surfaceContainerHighest:
          surfaceContainerHighest ?? this.surfaceContainerHighest,
      onSurface: onSurface ?? this.onSurface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
      outline: outline ?? this.outline,
      outlineVariant: outlineVariant ?? this.outlineVariant,
      inverseSurface: inverseSurface ?? this.inverseSurface,
      inverseOnSurface: inverseOnSurface ?? this.inverseOnSurface,
      inversePrimary: inversePrimary ?? this.inversePrimary,
      passwordDigit: passwordDigit ?? this.passwordDigit,
      passwordSymbol: passwordSymbol ?? this.passwordSymbol,
      navActiveFg: navActiveFg ?? this.navActiveFg,
      navInactiveFg: navInactiveFg ?? this.navInactiveFg,
    );
  }

  @override
  OpenVaultThemeTokens lerp(
    ThemeExtension<OpenVaultThemeTokens>? other,
    double t,
  ) {
    if (other is! OpenVaultThemeTokens) return this;
    return OpenVaultThemeTokens(
      isDark: t < 0.5 ? isDark : other.isDark,
      royalBlue: Color.lerp(royalBlue, other.royalBlue, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryContainer: Color.lerp(
        primaryContainer,
        other.primaryContainer,
        t,
      )!,
      onPrimaryContainer: Color.lerp(
        onPrimaryContainer,
        other.onPrimaryContainer,
        t,
      )!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      onSecondary: Color.lerp(onSecondary, other.onSecondary, t)!,
      secondaryContainer: Color.lerp(
        secondaryContainer,
        other.secondaryContainer,
        t,
      )!,
      onSecondaryContainer: Color.lerp(
        onSecondaryContainer,
        other.onSecondaryContainer,
        t,
      )!,
      tertiary: Color.lerp(tertiary, other.tertiary, t)!,
      onTertiary: Color.lerp(onTertiary, other.onTertiary, t)!,
      tertiaryContainer: Color.lerp(
        tertiaryContainer,
        other.tertiaryContainer,
        t,
      )!,
      onTertiaryContainer: Color.lerp(
        onTertiaryContainer,
        other.onTertiaryContainer,
        t,
      )!,
      success: Color.lerp(success, other.success, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      error: Color.lerp(error, other.error, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onErrorContainer: Color.lerp(
        onErrorContainer,
        other.onErrorContainer,
        t,
      )!,
      background: Color.lerp(background, other.background, t)!,
      onBackground: Color.lerp(onBackground, other.onBackground, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceDim: Color.lerp(surfaceDim, other.surfaceDim, t)!,
      surfaceBright: Color.lerp(surfaceBright, other.surfaceBright, t)!,
      surfaceContainerLowest: Color.lerp(
        surfaceContainerLowest,
        other.surfaceContainerLowest,
        t,
      )!,
      surfaceContainerLow: Color.lerp(
        surfaceContainerLow,
        other.surfaceContainerLow,
        t,
      )!,
      surfaceContainer: Color.lerp(
        surfaceContainer,
        other.surfaceContainer,
        t,
      )!,
      surfaceContainerHigh: Color.lerp(
        surfaceContainerHigh,
        other.surfaceContainerHigh,
        t,
      )!,
      surfaceContainerHighest: Color.lerp(
        surfaceContainerHighest,
        other.surfaceContainerHighest,
        t,
      )!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      onSurfaceVariant: Color.lerp(
        onSurfaceVariant,
        other.onSurfaceVariant,
        t,
      )!,
      outline: Color.lerp(outline, other.outline, t)!,
      outlineVariant: Color.lerp(outlineVariant, other.outlineVariant, t)!,
      inverseSurface: Color.lerp(inverseSurface, other.inverseSurface, t)!,
      inverseOnSurface: Color.lerp(
        inverseOnSurface,
        other.inverseOnSurface,
        t,
      )!,
      inversePrimary: Color.lerp(inversePrimary, other.inversePrimary, t)!,
      passwordDigit: Color.lerp(passwordDigit, other.passwordDigit, t)!,
      passwordSymbol: Color.lerp(passwordSymbol, other.passwordSymbol, t)!,
      navActiveFg: Color.lerp(navActiveFg, other.navActiveFg, t)!,
      navInactiveFg: Color.lerp(navInactiveFg, other.navInactiveFg, t)!,
    );
  }
}

abstract final class OvSpacing {
  static const double gutterXs = 4.0;
  static const double gutterSm = 8.0;
  static const double gutterMd = 12.0;
  static const double gutterLg = 16.0;
  static const double gutterXl = 24.0;
  static const double section = 32.0;
  static const double pageMargin = 20.0;
  static const double dockClearance = 104.0;
  static const double heroClearance = 144.0;
}

abstract final class OvRadius {
  static const double sm = 8.0;
  static const double standard = 12.0;
  static const double md = 16.0;
  static const double lg = 20.0;
  static const double xl = 24.0;
  static const double heroBottom = 32.0;
  static const double full = 9999.0;
}

abstract final class OvMotion {
  static const Duration stateChange = Duration(milliseconds: 150);
  static const Duration surfaceEnter = Duration(milliseconds: 260);
  static const Duration surfaceExit = Duration(milliseconds: 180);
  static const Cubic stateChangeCurve = Cubic(0.2, 0, 0, 1);
  static const Cubic surfaceEnterCurve = Cubic(0.16, 1, 0.3, 1);
  static const Cubic surfaceExitCurve = Cubic(0.4, 0, 1, 1);
}

@immutable
class OvGlassSpec {
  const OvGlassSpec({
    required this.lightAngleDeg,
    required this.lightIntensityPct,
    required this.refraction,
    required this.depthDp,
    required this.dispersion,
    required this.frostDp,
    required this.splay,
    required this.rimWidthDp,
  });

  final double lightAngleDeg;
  final double lightIntensityPct;
  final double refraction;
  final double depthDp;
  final double dispersion;
  final double frostDp;
  final double splay;
  final double rimWidthDp;
}

abstract final class OvGlassParams {
  static const OvGlassSpec pill = OvGlassSpec(
    lightAngleDeg: -45.0,
    lightIntensityPct: 80.0,
    refraction: 70.0,
    depthDp: 20.0,
    dispersion: 45.0,
    frostDp: 4.0,
    splay: 0.0,
    rimWidthDp: 1.05,
  );

  static const OvGlassSpec surface = OvGlassSpec(
    lightAngleDeg: -45.0,
    lightIntensityPct: 60.0,
    refraction: 45.0,
    depthDp: 12.0,
    dispersion: 10.0,
    frostDp: 18.0,
    splay: 0.0,
    rimWidthDp: 1.0,
  );

  static const OvGlassSpec sheet = OvGlassSpec(
    lightAngleDeg: -45.0,
    lightIntensityPct: 50.0,
    refraction: 30.0,
    depthDp: 16.0,
    dispersion: 0.0,
    frostDp: 28.0,
    splay: 0.0,
    rimWidthDp: 1.0,
  );

  static const double footerBlurStartDp = 0.0;
  static const double footerBlurEndDp = 10.0;
  static const double footerBlurHeightDp = 98.0;
  static const double footerBlurNarrowHeightDp = 86.0;

  static const double navPillHeightDp = 66.0;
  static const double navNarrowPillHeightDp = 58.0;
  static const double navMaxWidthDp = 352.0;
  static const double navAddGapDp = 15.0;
  static const double navNarrowAddGapDp = 10.0;
  static const double navCompactPillWidthDp = 140.0;
  static const double navNarrowCompactPillWidthDp = 118.0;
  static const int navHoldDurationMs = 500;
}
