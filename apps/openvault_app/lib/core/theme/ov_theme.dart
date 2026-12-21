import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ov_tokens.g.dart';
import '../widgets/ov_animations.dart';

export 'ov_tokens.g.dart';

/// Status/navigation icons for light surfaces (Home, Kho,
/// Settings, lists, Vault+ main tab whose hero sits below the
/// status bar): dark icons on a transparent bar so the screen's
/// own background/dot pattern shows through, never a white block.
const ovLightSurfaceOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemStatusBarContrastEnforced: false,
  systemNavigationBarContrastEnforced: false,
);

/// White icons only where a dark/coloured surface actually runs
/// under the status bar: flush Vault+ heroes, the black document
/// viewer and the black camera capture screen. Nested inside the
/// app-level light style, so popping back to Kho/Home restores
/// dark icons immediately with no stale white.
const ovDarkSurfaceOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.light,
  systemStatusBarContrastEnforced: false,
  systemNavigationBarContrastEnforced: false,
);

enum DynamicBackgroundMode { wave, grid }

class AccentPresetNotifier extends Notifier<OpenVaultAccentPreset> {
  static const _key = 'ov_accent_preset';

  @override
  OpenVaultAccentPreset build() {
    _load();
    return OpenVaultAccentPreset.royalBlue;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = OpenVaultAccentPreset.fromId(prefs.getString(_key));
    } catch (_) {}
  }

  void select(OpenVaultAccentPreset preset) {
    state = preset;
    SharedPreferences.getInstance()
        .then((p) => p.setString(_key, preset.id))
        .catchError((_) => false);
  }
}

final accentPresetProvider =
    NotifierProvider<AccentPresetNotifier, OpenVaultAccentPreset>(
      AccentPresetNotifier.new,
    );

/// Hệ thống / Sáng / Tối (Bùi trial 2026-12-21). Defaults to
/// following the system; the choice persists across restarts.
class AppThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'ov_theme_mode';

  @override
  ThemeMode build() {
    _load();
    return ThemeMode.system;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = switch (prefs.getString(_key)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {}
  }

  void select(ThemeMode mode) {
    state = mode;
    SharedPreferences.getInstance()
        .then((p) => p.setString(_key, mode.name))
        .catchError((_) => false);
  }
}

final appThemeModeProvider = NotifierProvider<AppThemeModeNotifier, ThemeMode>(
  AppThemeModeNotifier.new,
);

/// The only locales with real translations shipped in `lib/l10n`
/// (app_vi.arb template + app_en.arb). Settings language pickers must
/// offer exactly these — adding a row here without an ARB file would
/// silently fall back, so new languages land by adding the ARB,
/// regenerating localizations, then extending this list. Matches
/// `AppLocalizations.supportedLocales` used in `app.dart`.
const openVaultSupportedLocales = <Locale>[Locale('vi'), Locale('en')];

class AppLocaleNotifier extends Notifier<Locale> {
  static const _key = 'ov_locale';

  @override
  Locale build() {
    _load();
    return openVaultSupportedLocales.first;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(_key);
      if (openVaultSupportedLocales.any((l) => l.languageCode == code)) {
        state = Locale(code!);
      }
    } catch (_) {}
  }

  /// Selects [locale] if it is in [openVaultSupportedLocales];
  /// unsupported codes are ignored (no fake locale state).
  void select(Locale locale) {
    if (openVaultSupportedLocales.any(
      (l) => l.languageCode == locale.languageCode,
    )) {
      state = Locale(locale.languageCode);
      SharedPreferences.getInstance()
          .then((p) => p.setString(_key, locale.languageCode))
          .catchError((_) => false);
    }
  }
}

final appLocaleProvider = NotifierProvider<AppLocaleNotifier, Locale>(
  AppLocaleNotifier.new,
);

class DynamicBackgroundNotifier extends Notifier<DynamicBackgroundMode> {
  static const _key = 'ov_bg_pattern';

  @override
  DynamicBackgroundMode build() {
    _load();
    return DynamicBackgroundMode.wave;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_key) == 'grid') {
        state = DynamicBackgroundMode.grid;
      }
    } catch (_) {}
  }

  void select(DynamicBackgroundMode mode) {
    state = mode;
    SharedPreferences.getInstance()
        .then((p) => p.setString(_key, mode.name))
        .catchError((_) => false);
  }
}

final dynamicBackgroundProvider =
    NotifierProvider<DynamicBackgroundNotifier, DynamicBackgroundMode>(
      DynamicBackgroundNotifier.new,
    );

class DynamicBgEnabledNotifier extends Notifier<bool> {
  static const _key = 'ov_bg_enabled';

  @override
  bool build() {
    _load();
    return true;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getBool(_key);
      if (v != null) state = v;
    } catch (_) {}
  }

  void setEnabled(bool enabled) {
    state = enabled;
    SharedPreferences.getInstance()
        .then((p) => p.setBool(_key, enabled))
        .catchError((_) => false);
  }
}

final dynamicBgEnabledProvider =
    NotifierProvider<DynamicBgEnabledNotifier, bool>(
      DynamicBgEnabledNotifier.new,
    );

extension OvThemeContext on BuildContext {
  OpenVaultThemeTokens get ov =>
      Theme.of(this).extension<OpenVaultThemeTokens>() ??
      OpenVaultThemeTokens.light();
}

/// Drop shadows stay neutral grey in every accent preset. Accent colour
/// belongs to the surface/icon/text, never to the shadow it casts.
extension OvShadowTokens on OpenVaultThemeTokens {
  Color shadow([double alpha = 0.14]) =>
      Color(isDark ? 0xFF000000 : 0xFF202124).withValues(alpha: alpha);
}

/// Solid accent surfaces (filled buttons, selected chips/segments,
/// bento/hero cards). Dark Mode's [OpenVaultThemeTokens.primary] is a
/// pale tint meant for text/icons on dark surfaces, so it must never
/// be used as a filled background there; the saturated accent is
/// [OpenVaultThemeTokens.primaryContainer]. Light Mode keeps its
/// existing deeper [OpenVaultThemeTokens.primary] surface exactly.
/// Foreground on either solid surface is always white.
extension OvAccentSurfaceTokens on OpenVaultThemeTokens {
  Color get accentSurface => isDark ? primaryContainer : primary;

  Color get onAccentSurface => Colors.white;

  Color get accentSurfaceDeep =>
      isDark ? Color.lerp(primaryContainer, Colors.black, 0.22)! : primary;

  /// Hero/bento gradient. Light Mode is byte-for-byte the previous
  /// ramp; Dark Mode stays in saturated accent territory instead of
  /// starting from the pale [OpenVaultThemeTokens.primary] tint and
  /// washing out toward white.
  List<Color> get accentHeroGradient => isDark
      ? [
          accentSurfaceDeep,
          accentSurface,
          Color.lerp(accentSurface, Colors.black, 0.08)!,
        ]
      : [
          primary,
          primaryContainer,
          Color.lerp(primaryContainer, Colors.white, 0.16)!,
        ];
}

/// Decorative icon chips (settings/category/type/folder rows) are
/// neutral grey: white glyph in Dark Mode, near-black glyph on a
/// pale grey chip in Light Mode (Bùi
/// 2026-12-21: multicolour chips were visually noisy). Real
/// favicons, user label colours, card colours, semantic state
/// colours and selected accent states keep their own colour.
extension OvIconChipTokens on OpenVaultThemeTokens {
  Color get iconChipBg =>
      isDark ? const Color(0xFF2A2E35) : const Color(0xFFF0F1F2);

  Color get iconChipFg => isDark ? Colors.white : const Color(0xFF16181D);
}

/// Card faces keep their own solid colour in Dark Mode. Pale tints
/// (meant as text/container colours on dark surfaces) are deepened
/// in place — same hue, capped lightness, saturation restored — so
/// a card never washes out to grey/lavender and white text stays
/// readable. Already-deep colours pass through unchanged.
Color solidCardColor(Color color) {
  var hsl = HSLColor.fromColor(color);
  if (hsl.lightness > 0.46) {
    hsl = hsl
        .withLightness(0.46)
        .withSaturation(
          hsl.saturation < 0.08
              ? hsl.saturation
              : hsl.saturation.clamp(0.45, 1.0),
        );
  }
  // Bright hues (yellow/amber) stay luminous even at capped
  // lightness; deepen further until white text reads clearly.
  while (hsl.toColor().computeLuminance() > 0.30 && hsl.lightness > 0.18) {
    hsl = hsl.withLightness(hsl.lightness - 0.04);
  }
  return hsl.toColor();
}

abstract final class OpenVaultTheme {
  static const String displayFontFamily = 'Be Vietnam Pro';
  static const String sansFontFamily = 'Be Vietnam Pro';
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
  }) => _build(OpenVaultThemeTokens.light(accent: accent), Brightness.light);

  static ThemeData dark({
    OpenVaultAccentPreset accent = OpenVaultAccentPreset.royalBlue,
  }) => _build(OpenVaultThemeTokens.dark(accent: accent), Brightness.dark);

  static ThemeData _build(OpenVaultThemeTokens tokens, Brightness brightness) {
    final colorScheme = ColorScheme(
      brightness: brightness,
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
      shadow: tokens.shadow(0.14),
      scrim: tokens.shadow(0.55),
    );

    final textTheme = TextTheme(
      displayLarge: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.18,
        letterSpacing: -0.3,
        color: tokens.onSurface,
      ),
      displayMedium: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.18,
        letterSpacing: -0.3,
        color: tokens.onSurface,
      ),
      displaySmall: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.2,
        color: tokens.onSurface,
      ),
      headlineLarge: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.2,
        color: tokens.onSurface,
      ),
      headlineMedium: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.32,
        letterSpacing: -0.1,
        color: tokens.onSurface,
      ),
      headlineSmall: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.32,
        letterSpacing: -0.1,
        color: tokens.onSurface,
      ),
      titleLarge: TextStyle(
        fontFamily: displayFontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.32,
        letterSpacing: -0.1,
        color: tokens.onSurface,
      ),
      titleMedium: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.42,
        letterSpacing: -0.05,
        color: tokens.onSurface,
      ),
      titleSmall: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.45,
        letterSpacing: -0.05,
        color: tokens.onSurface,
      ),
      bodyLarge: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: tokens.onSurface,
      ),
      bodyMedium: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.48,
        color: tokens.onSurface,
      ),
      bodySmall: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.42,
        letterSpacing: 0.1,
        color: tokens.onSurfaceVariant,
      ),
      labelLarge: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.38,
        letterSpacing: 0.1,
        color: tokens.onSurface,
      ),
      labelMedium: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.42,
        letterSpacing: 0.25,
        color: tokens.onSurfaceVariant,
      ),
      labelSmall: TextStyle(
        fontFamily: sansFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.42,
        letterSpacing: 0.25,
        color: tokens.onSurfaceVariant,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      // Background token (#EFF3FB, pale blue-grey) everywhere, incl. canvas.
      scaffoldBackgroundColor: tokens.background,
      canvasColor: tokens.background,
      fontFamily: sansFontFamily,
      textTheme: textTheme,
      extensions: [tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: tokens.onSurface,
      ),
      // Stitch: fields are transparent borderless rows inside one matte
      // card; a filled theme here caused the boxy nested-rectangle look.
      // Standalone inputs opt into their own decoration explicitly.
      // Navy rounded-outline icons app-wide: consistent medium
      // stroke, large corner radius (Rounded symbol font), duotone
      // solid accent inside via OvIcon. Light near-black/navy,
      // Dark white (iconChipFg); selected states use accent colour.
      iconTheme: IconThemeData(color: tokens.iconChipFg, fill: 0, weight: 450),
      primaryIconTheme: IconThemeData(
        color: tokens.iconChipFg,
        fill: 0,
        weight: 450,
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: TextStyle(
          color: tokens.onSurfaceVariant.withValues(alpha: 0.55),
        ),
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        isDense: true,
      ),
      // All bottom sheets flush to the screen edges: full width, no
      // side/bottom margin, only the top corners rounded, white flat
      // with no grey border. Individual sheets inherit this unless
      // they draw their own surface (transparent background + same
      // top-only radius).
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surfaceContainerLowest,
        modalBackgroundColor: tokens.surfaceContainerLowest,
        elevation: 0,
        modalElevation: 0,
        clipBehavior: Clip.antiAlias,
        constraints: const BoxConstraints(maxWidth: double.infinity),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      // Imperative MaterialPageRoute pushes share the go_router
      // transition feel; dialogs stay flat white, no grey border.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: OvPageTransitionsBuilder(),
          TargetPlatform.iOS: OvPageTransitionsBuilder(),
          TargetPlatform.macOS: OvPageTransitionsBuilder(),
          TargetPlatform.windows: OvPageTransitionsBuilder(),
          TargetPlatform.linux: OvPageTransitionsBuilder(),
          TargetPlatform.fuchsia: OvPageTransitionsBuilder(),
        },
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OvRadius.xl),
        ),
      ),
      // Dropdown / popup menus ONLY get a drop shadow so they stand
      // out from the content underneath (explicit design call);
      // cards, buttons and sheets above stay flat with no shadow.
      // One dropdown style app-wide (Bùi 2026-12-20): white card,
      // radius 16, rows split by hairline dividers, no grey hover
      // (call sites wrap in a transparent-splash Theme).
      // Stronger elevation plus a hairline edge on every side so
      // the top edge separates too — Material shadow falls mostly
      // downward (Bùi 2026-12-20).
      popupMenuTheme: PopupMenuThemeData(
        color: tokens.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 24,
        shadowColor: tokens.shadow(0.42),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: tokens.outlineVariant.withValues(alpha: 0.65),
          ),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(
            tokens.surfaceContainerLowest,
          ),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(24),
          shadowColor: WidgetStatePropertyAll(tokens.shadow(0.42)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(OvRadius.standard),
              side: BorderSide(
                color: tokens.outlineVariant.withValues(alpha: 0.65),
              ),
            ),
          ),
        ),
      ),
      // No shadows anywhere except dropdown menus above (Bùi 2026-12-20): flat cards, menus,
      // nav, sheets and dialogs; separation comes from surface
      // colour and hairline dividers only.
      cardTheme: const CardThemeData(
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        disabledElevation: 0,
        backgroundColor: tokens.isDark ? tokens.accentSurface : null,
        foregroundColor: tokens.isDark ? tokens.onAccentSurface : null,
      ),
      // Dark Mode filled controls: solid accent surface with white
      // text/icons app-wide (Bùi 2026-12-21). Without this, unstyled
      // FilledButtons fall back to the pale dark-mode primary tint.
      // Light Mode keeps Material defaults exactly as before.
      filledButtonTheme: tokens.isDark
          ? FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: tokens.accentSurface,
                foregroundColor: tokens.onAccentSurface,
                disabledBackgroundColor: tokens.surfaceContainerHigh,
                disabledForegroundColor: tokens.onSurfaceVariant,
                elevation: 0,
              ),
            )
          : null,
      elevatedButtonTheme: tokens.isDark
          ? ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: tokens.accentSurface,
                foregroundColor: tokens.onAccentSurface,
                disabledBackgroundColor: tokens.surfaceContainerHigh,
                disabledForegroundColor: tokens.onSurfaceVariant,
                elevation: 0,
              ),
            )
          : null,
      segmentedButtonTheme: tokens.isDark
          ? SegmentedButtonThemeData(
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? tokens.accentSurface
                      : Colors.transparent,
                ),
                foregroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? tokens.onAccentSurface
                      : tokens.onSurfaceVariant,
                ),
                side: WidgetStatePropertyAll(
                  BorderSide(color: tokens.outlineVariant),
                ),
              ),
            )
          : null,
      chipTheme: tokens.isDark
          ? ChipThemeData(
              selectedColor: tokens.accentSurface,
              checkmarkColor: tokens.onAccentSurface,
              secondaryLabelStyle: TextStyle(color: tokens.onAccentSurface),
            )
          : null,
      switchTheme: tokens.isDark
          ? SwitchThemeData(
              thumbColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? tokens.onAccentSurface
                    : tokens.onSurfaceVariant,
              ),
              trackColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? tokens.accentSurface
                    : tokens.surfaceContainerHighest,
              ),
              trackOutlineColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
            )
          : null,
      checkboxTheme: tokens.isDark
          ? CheckboxThemeData(
              fillColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? tokens.accentSurface
                    : Colors.transparent,
              ),
              checkColor: WidgetStatePropertyAll(tokens.onAccentSurface),
              side: BorderSide(color: tokens.outline),
            )
          : null,
      radioTheme: tokens.isDark
          ? RadioThemeData(
              fillColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? tokens.accentSurface
                    : tokens.onSurfaceVariant,
              ),
            )
          : null,
      badgeTheme: tokens.isDark
          ? BadgeThemeData(
              backgroundColor: tokens.accentSurface,
              textColor: tokens.onAccentSurface,
            )
          : null,
      snackBarTheme: const SnackBarThemeData(elevation: 0),
      dividerTheme: DividerThemeData(
        color: tokens.outlineVariant.withValues(alpha: 0.4),
        thickness: 1,
        space: 1,
      ),
    );
  }
}
