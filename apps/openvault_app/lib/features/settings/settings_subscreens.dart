import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/vault_repository.dart';
import '../../core/platform/native_android_bridge.dart';
import '../../core/theme/ov_theme.dart';
import '../../l10n/l10n_ext.dart';
import 'settings_screens.dart';
import '../../core/widgets/ov_animations.dart';

// ---------------------------------------------------------------------------
// Screen 3 — Security (`Cài Đặt · Bảo Mật`, Stitch 005)
// ---------------------------------------------------------------------------

/// Stitch 005–007 row icon: 36px tinted circle, 20px glyph in the hue.
class _BIconBadge extends StatelessWidget {
  const _BIconBadge({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: color),
    );
  }
}

/// Stitch switch row: px-16 py-12, title-md, optional body-sm subtitle,
/// 44x24 ov-switch. Flat, borderless, hover highlight.
class _BSwitchRow extends StatelessWidget {
  const _BSwitchRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvPressable(
      pressedScale: 0.99,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onChanged(!value),
          hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.55),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterLg,
              vertical: OvSpacing.gutterMd,
            ),
            child: Row(
              children: [
                _BIconBadge(icon: icon, color: iconColor),
                const SizedBox(width: OvSpacing.gutterMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleMedium?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(
                          subtitle!,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterMd),
                OvSettingsSwitch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _BPickerMenu { inlineList, floating }

/// Stitch dropdown row: tinted-circle icon, title-md, value pill with
/// expand_more. Security (005) expands a full-width tinted option list;
/// General (007) expands a right-aligned floating-look menu. The menu
/// expands inline (no overlay) so it scrolls with the page.
class _BPickerRow<T> extends StatefulWidget {
  const _BPickerRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.selectedValue,
    required this.options,
    required this.onSelected,
    this.menu = _BPickerMenu.inlineList,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final T selectedValue;
  final List<({T value, String label})> options;
  final ValueChanged<T> onSelected;
  final _BPickerMenu menu;

  @override
  State<_BPickerRow<T>> createState() => _BPickerRowState<T>();
}

class _BPickerRowState<T> extends State<_BPickerRow<T>> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final currentLabel = widget.options
        .firstWhere(
          (o) => o.value == widget.selectedValue,
          orElse: () => widget.options.first,
        )
        .label;
    final floating = widget.menu == _BPickerMenu.floating;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.55),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterMd,
              ),
              child: Row(
                children: [
                  _BIconBadge(icon: widget.icon, color: widget.iconColor),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: textTheme.titleMedium?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: floating
                          ? OvSpacing.gutterSm
                          : OvSpacing.gutterMd,
                      vertical: OvSpacing.gutterXs,
                    ),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(
                        floating ? OvRadius.standard : OvRadius.full,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            currentLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: ov.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: OvSpacing.gutterXs),
                        AnimatedRotation(
                          turns: _expanded ? 0.5 : 0,
                          duration: OvMotion.stateChange,
                          curve: OvMotion.stateChangeCurve,
                          child: Icon(
                            Symbols.expand_more,
                            size: 18,
                            color: ov.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_expanded && !floating)
          Container(
            color: ov.surfaceContainerLow.withValues(alpha: 0.6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < widget.options.length; i++) ...[
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: ov.outlineVariant.withValues(alpha: 0.3),
                  ),
                  _optionRow(widget.options[i], floating: false),
                ],
              ],
            ),
          ),
        if (_expanded && floating)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.gutterLg,
              0,
              OvSpacing.gutterLg,
              OvSpacing.gutterMd,
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: 176,
                padding: const EdgeInsets.all(OvSpacing.gutterXs),
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(OvRadius.standard),
                  boxShadow: [
                    BoxShadow(
                      color: ov.onSurface.withValues(alpha: 0.12),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final opt in widget.options)
                      _optionRow(opt, floating: true),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _optionRow(({T value, String label}) opt, {required bool floating}) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final selected = opt.value == widget.selectedValue;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          widget.onSelected(opt.value);
          setState(() => _expanded = false);
        },
        hoverColor: floating
            ? ov.surfaceContainerLow
            : ov.surfaceContainerLowest.withValues(alpha: 0.7),
        borderRadius: floating ? BorderRadius.circular(OvRadius.sm) : null,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: floating ? OvSpacing.gutterMd : OvSpacing.gutterLg,
            vertical: floating ? OvSpacing.gutterXs : OvSpacing.gutterSm,
          ),
          decoration: floating && selected
              ? BoxDecoration(
                  color: ov.secondaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(OvRadius.sm),
                )
              : (!floating && selected
                    ? BoxDecoration(
                        color: ov.surfaceContainerLowest.withValues(alpha: 0.7),
                      )
                    : null),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  opt.label,
                  style: floating
                      ? textTheme.labelSmall?.copyWith(
                          color: selected ? ov.primary : ov.onSurface,
                        )
                      : (selected
                            ? textTheme.labelLarge?.copyWith(color: ov.primary)
                            : textTheme.bodyMedium?.copyWith(
                                color: ov.onSurface,
                              )),
                ),
              ),
              Icon(
                Symbols.check,
                size: 18,
                color: selected ? ov.primary : Colors.transparent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsSecurityScreen extends ConsumerWidget {
  const SettingsSecurityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final auth = ref.watch(authStateProvider);
    final settings = ref.watch(appSettingsProvider);

    return SettingsPageScaffold(
      title: l10n.settingsSecurity2,
      children: [
        SettingsSectionLabel(l10n.settingsUnlock),
        SettingsGlassGroup(
          children: [
            _BSwitchRow(
              icon: Symbols.fingerprint,
              iconColor: const Color(0xFF059669),
              title: l10n.settingsBiometricUnlock,
              value: auth.biometricEnabled,
              onChanged: (v) =>
                  ref.read(authStateProvider.notifier).setBiometricEnabled(v),
            ),
          ],
        ),
        SettingsSectionLabel(l10n.settingsAutoLock),
        SettingsGlassGroup(
          children: [
            _BPickerRow<int>(
              icon: Symbols.timer,
              iconColor: const Color(0xFF4F46E5),
              title: l10n.settingsAutoLockTimeout,
              selectedValue: auth.autoLockMinutes,
              options: [
                (value: 0, label: l10n.settingsImmediately),
                (value: 1, label: l10n.settings1Min),
                (value: 5, label: l10n.settings5Min),
                (value: 15, label: l10n.settings15Min),
                // Stitch 005 stops at 15; keep a stored 30 selectable
                // instead of mislabelling it as another value.
                if (auth.autoLockMinutes == 30)
                  (value: 30, label: l10n.settings30Min),
              ],
              onSelected: (m) =>
                  ref.read(authStateProvider.notifier).setAutoLockMinutes(m),
            ),
          ],
        ),
        SettingsSectionLabel(l10n.settingsClipboard),
        SettingsGlassGroup(
          children: [
            _BSwitchRow(
              icon: Symbols.content_paste_off,
              iconColor: const Color(0xFF0D9488),
              title: l10n.settingsClearClipboard,
              subtitle: l10n.settingsAutoClearSensitiveDataAfterS(
                settings.clipboardClearSeconds,
              ),
              value: settings.clipboardAutoClearEnabled,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setClipboardAutoClear(v),
            ),
            _BPickerRow<int>(
              icon: Symbols.hourglass_bottom,
              iconColor: const Color(0xFFD97706),
              title: l10n.settingsClearAfter,
              selectedValue: settings.clipboardClearSeconds,
              options: [
                (value: 15, label: l10n.settings15Sec),
                (value: 30, label: l10n.settings30Sec),
                (value: 60, label: l10n.settings1Min),
                (value: 120, label: l10n.settings2Min),
              ],
              onSelected: (s) => ref
                  .read(appSettingsProvider.notifier)
                  .setClipboardClearSeconds(s),
            ),
            _BSwitchRow(
              icon: Symbols.notifications_active,
              iconColor: const Color(0xFF0284C7),
              title: l10n.settingsClipboardNotification,
              subtitle: l10n.settingsLiveCountdownInTheStatusBar,
              value: settings.clipboardBannerEnabled,
              onChanged: (v) =>
                  ref.read(appSettingsProvider.notifier).setClipboardBanner(v),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 4 — Privacy (`Cài Đặt · Quyền Riêng Tư`, Stitch 006)
// ---------------------------------------------------------------------------

class SettingsPrivacyScreen extends ConsumerWidget {
  const SettingsPrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsProvider);

    return SettingsPageScaffold(
      title: l10n.settingsPrivacy,
      children: [
        SettingsGlassGroup(
          children: [
            _BSwitchRow(
              icon: Symbols.language,
              iconColor: const Color(0xFF0284C7),
              title: l10n.settingsShowWebsiteIcons,
              subtitle: l10n.settingsFetchFaviconsForSavedLoginItems,
              value: settings.showFavicons,
              onChanged: (v) =>
                  ref.read(appSettingsProvider.notifier).setShowFavicons(v),
            ),
          ],
        ),
        SettingsSectionLabel('Watchtower'),
        SettingsGlassGroup(
          children: [
            _BSwitchRow(
              icon: Symbols.password,
              iconColor: const Color(0xFFE11D48),
              title: l10n.settingsWeakPasswordAlerts,
              value: settings.watchtowerWeakAlerts,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setWatchtowerWeakAlerts(v),
            ),
            _BSwitchRow(
              icon: Symbols.content_copy,
              iconColor: const Color(0xFFD97706),
              title: l10n.settingsReusedPasswordAlerts,
              value: settings.watchtowerReuseAlerts,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setWatchtowerReuseAlerts(v),
            ),
            _BSwitchRow(
              icon: Symbols.calendar_clock,
              iconColor: const Color(0xFF2454E8),
              title: l10n.settingsWatchtowerWeeklySundayScan,
              subtitle: l10n.settingsWatchtowerWeeklySundayScanSubtitle,
              value: settings.watchtowerWeeklySundayScan,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setWatchtowerWeeklySundayScan(v),
            ),
            _BSwitchRow(
              icon: Symbols.verified_user,
              iconColor: const Color(0xFF0D9488),
              title: l10n.settingsMissing2FAAlerts,
              value: settings.watchtower2faAlerts,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setWatchtower2faAlerts(v),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterLg),
        // Stitch 006: plain note, no card.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLow,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(Symbols.shield, size: 20, color: ov.success),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Text(
                  l10n.settingsAllWatchtowerPasswordAndStrengthChecksRun100,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 5 — General & Appearance (`Cài Đặt · Chung & Giao Diện`, Stitch 007)
// ---------------------------------------------------------------------------

class SettingsGeneralScreen extends ConsumerWidget {
  const SettingsGeneralScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    // Kept for accent-preset labelVi/labelEn data fields (core/theme).
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final preset = ref.watch(accentPresetProvider);
    final auth = ref.watch(authStateProvider);
    final bgMode = ref.watch(dynamicBackgroundProvider);
    final bgEnabled = ref.watch(dynamicBgEnabledProvider);
    final settings = ref.watch(appSettingsProvider);

    String appIconLabel(OpenVaultAppIcon ic) => switch (ic) {
      OpenVaultAppIcon.classicRoyal => l10n.settingsDefault,
      OpenVaultAppIcon.stealthMonochrome => l10n.settingsMinimal,
      OpenVaultAppIcon.auroraGlass => 'Titan',
    };

    return SettingsPageScaffold(
      title: l10n.settingsGeneral,
      children: [
        SettingsSectionLabel(l10n.settingsThemeColors),
        SettingsGlassGroup(
          children: [
            // Chế độ hiển thị — only Light exists in the theme today, so
            // Dark/System render as Stitch pills but stay disabled
            // rather than pretending to switch.
            Padding(
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.settingsAppearance,
                          style: textTheme.titleMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Text(
                        l10n.settingsLight,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Container(
                    padding: const EdgeInsets.all(OvSpacing.gutterXs),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(OvRadius.md),
                    ),
                    child: Row(
                      children: [
                        _ModePill(
                          icon: Symbols.light_mode,
                          label: l10n.settingsLight,
                          selected: true,
                        ),
                        const SizedBox(width: OvSpacing.gutterXs),
                        _ModePill(
                          icon: Symbols.dark_mode,
                          label: l10n.settingsDark,
                          selected: false,
                        ),
                        const SizedBox(width: OvSpacing.gutterXs),
                        _ModePill(
                          icon: Symbols.contrast,
                          label: l10n.settingsSystemMode,
                          selected: false,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Màu nhấn chủ đạo — Stitch swatches are the preset primary
            // hues, 36px circles, white check, no ring/border.
            Padding(
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _BIconBadge(
                        icon: Symbols.palette,
                        color: const Color(0xFFE11D48),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Text(
                          l10n.settingsAccentColor,
                          style: textTheme.titleMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: preset.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterXs),
                      Flexible(
                        flex: 0,
                        child: Text(
                          isVi ? preset.labelVi : preset.labelEn,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: OvSpacing.gutterXs,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: OpenVaultAccentPreset.values.map((p) {
                        final active = p == preset;
                        return Semantics(
                          label: isVi ? p.labelVi : p.labelEn,
                          selected: active,
                          button: true,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => ref
                                  .read(accentPresetProvider.notifier)
                                  .select(p),
                              customBorder: const CircleBorder(),
                              hoverColor: p.primary.withValues(alpha: 0.18),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: p.primary,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: active
                                    ? Icon(
                                        Symbols.check,
                                        size: 18,
                                        color: ov.onPrimary,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
            _BSwitchRow(
              icon: Symbols.grain,
              iconColor: ov.primaryContainer,
              title: l10n.settingsBackgroundPattern,
              subtitle: l10n.settingsStaticWaveOrGridPattern,
              value: bgEnabled,
              onChanged: (v) =>
                  ref.read(dynamicBgEnabledProvider.notifier).setEnabled(v),
            ),
            // Chủ đề nền — Stitch vertical radio list with dot previews.
            Padding(
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.settingsBgTheme,
                          style: textTheme.titleMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Text(
                        bgMode == DynamicBackgroundMode.wave
                            ? l10n.settingsWave
                            : l10n.settingsGrid,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  _BgChoiceRow(
                    mode: DynamicBackgroundMode.wave,
                    title: l10n.settingsWave,
                    subtitle: l10n.settings3DFloatingWave,
                    selected: bgMode == DynamicBackgroundMode.wave,
                    onTap: () => ref
                        .read(dynamicBackgroundProvider.notifier)
                        .select(DynamicBackgroundMode.wave),
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: ov.outlineVariant.withValues(alpha: 0.3),
                  ),
                  _BgChoiceRow(
                    mode: DynamicBackgroundMode.grid,
                    title: l10n.settingsGrid,
                    subtitle: l10n.settingsInteractiveDotGrid,
                    selected: bgMode == DynamicBackgroundMode.grid,
                    onTap: () => ref
                        .read(dynamicBackgroundProvider.notifier)
                        .select(DynamicBackgroundMode.grid),
                  ),
                ],
              ),
            ),
          ],
        ),
        SettingsSectionLabel(l10n.settingsLanguageApp),
        SettingsGlassGroup(
          children: [
            _BPickerRow<String>(
              icon: Symbols.translate,
              iconColor: const Color(0xFF4F46E5),
              title: l10n.settingsLanguage,
              selectedValue: l10n.settingsEn,
              menu: _BPickerMenu.floating,
              // Stitch also lists 日本語/한국어; the app only ships
              // vi/en translations, so those stay out (no fake locales).
              options: const [
                (value: 'vi', label: 'Tiếng Việt'),
                (value: 'en', label: 'English'),
              ],
              onSelected: (code) =>
                  ref.read(appLocaleProvider.notifier).select(Locale(code)),
            ),
            // Biểu tượng ứng dụng — header badge + current value, then
            // three flat tiles (selected: container-low tint, no border).
            Padding(
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _BIconBadge(
                        icon: Symbols.apps,
                        color: const Color(0xFF7C3AED),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Text(
                          l10n.settingsAppIcon2,
                          style: textTheme.titleMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Text(
                        appIconLabel(auth.appIcon),
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Row(
                    children: OpenVaultAppIcon.values.map((ic) {
                      final active = auth.appIcon == ic;
                      final tileBg = switch (ic) {
                        OpenVaultAppIcon.classicRoyal => ov.primaryContainer,
                        OpenVaultAppIcon.stealthMonochrome =>
                          ov.surfaceContainer,
                        OpenVaultAppIcon.auroraGlass => ov.inverseSurface,
                      };
                      final tileFg = switch (ic) {
                        OpenVaultAppIcon.classicRoyal => ov.onPrimary,
                        OpenVaultAppIcon.stealthMonochrome => ov.primary,
                        OpenVaultAppIcon.auroraGlass => ov.inverseOnSurface,
                      };
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: ic == OpenVaultAppIcon.values.last
                                ? 0
                                : OvSpacing.gutterSm,
                          ),
                          child: Semantics(
                            label: isVi ? ic.labelVi : ic.labelEn,
                            selected: active,
                            button: true,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => ref
                                    .read(authStateProvider.notifier)
                                    .setAppIcon(ic),
                                borderRadius: BorderRadius.circular(
                                  OvRadius.md,
                                ),
                                hoverColor: ov.surfaceContainerLow,
                                child: Container(
                                  padding: const EdgeInsets.all(
                                    OvSpacing.gutterSm,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? ov.surfaceContainerLow.withValues(
                                            alpha: 0.7,
                                          )
                                        : ov.surfaceContainerLowest,
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.md,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: tileBg,
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.md,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Symbols.shield,
                                          size: 20,
                                          color: tileFg,
                                        ),
                                      ),
                                      const SizedBox(
                                        height: OvSpacing.gutterXs,
                                      ),
                                      Text(
                                        appIconLabel(ic),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.labelSmall?.copyWith(
                                          color: active
                                              ? ov.onSurface
                                              : ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            _BPickerRow<String>(
              icon: Symbols.home,
              iconColor: const Color(0xFF059669),
              title: l10n.settingsStartScreen,
              selectedValue: settings.startTab,
              menu: _BPickerMenu.floating,
              options: [
                (value: 'home', label: l10n.tabHome),
                (value: 'vault_plus', label: 'Vault+'),
                (value: 'items', label: l10n.settingsVault),
              ],
              onSelected: (t) =>
                  ref.read(appSettingsProvider.notifier).setStartTab(t),
            ),
            _BSwitchRow(
              icon: Symbols.vibration,
              iconColor: const Color(0xFFD97706),
              title: l10n.settingsHapticFeedback,
              subtitle: l10n.settingsSubtleVibrationOnCopyOrUnlock,
              value: settings.hapticsEnabled,
              onChanged: (v) =>
                  ref.read(appSettingsProvider.notifier).setHapticsEnabled(v),
            ),
          ],
        ),
      ],
    );
  }
}

/// Stitch theme pill inside the segmented track. No onTap: Light is the
/// only real mode, Dark/System are disabled placeholders.
class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.icon,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterXs,
          vertical: OvSpacing.gutterSm,
        ),
        decoration: BoxDecoration(
          color: selected ? ov.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(OvRadius.sm),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? ov.onPrimary : ov.onSurfaceVariant,
            ),
            const SizedBox(width: OvSpacing.gutterXs),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: selected ? ov.onPrimary : ov.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stitch background-theme radio row: 56x36 dot preview, title/subtitle,
/// 20px check circle; selected row gets a faint royal tint, no border.
class _BgChoiceRow extends StatelessWidget {
  const _BgChoiceRow({
    required this.mode,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final DynamicBackgroundMode mode;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvPressable(
      pressedScale: 0.99,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(OvRadius.md),
          hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.55),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterXs,
              vertical: OvSpacing.gutterSm,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? ov.primaryContainer.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(OvRadius.md),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  height: 36,
                  child: CustomPaint(
                    painter: _BgPreviewPainter(
                      mode: mode,
                      color: ov.primaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: ov.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterMd),
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: selected ? ov.primaryContainer : ov.surfaceContainer,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Symbols.check,
                    size: 14,
                    color: selected ? ov.onPrimary : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Static dot preview matching the Stitch SVG thumbnails (no animation,
/// the real background pattern is static too).
class _BgPreviewPainter extends CustomPainter {
  const _BgPreviewPainter({required this.mode, required this.color});

  final DynamicBackgroundMode mode;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    if (mode == DynamicBackgroundMode.wave) {
      const cols = 9;
      const rows = 3;
      // Sine-shaped offsets, one wave period across the thumbnail.
      const offsets = [0.0, -0.7, -1.0, -0.7, 0.0, 0.7, 1.0, 0.7, 0.0];
      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < cols; c++) {
          final x = size.width * (c + 0.5) / cols;
          final y =
              size.height * (0.3 + 0.2 * r) + offsets[c] * (2.0 + r * 1.5);
          paint.color = color.withValues(alpha: 0.25 + 0.2 * r);
          canvas.drawCircle(
            Offset(x, y.clamp(3.0, size.height - 3)),
            1.8,
            paint,
          );
        }
      }
    } else {
      const cols = 7;
      const rows = 4;
      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < cols; c++) {
          final x = size.width * (c + 0.5) / cols;
          final y = size.height * (r + 0.5) / rows;
          final dx = (c - (cols - 1) / 2).abs();
          final dy = (r - (rows - 1) / 2).abs();
          final glow = dx + dy < 1.5;
          paint.color = color.withValues(alpha: glow ? 0.85 : 0.3);
          canvas.drawCircle(Offset(x, y), glow ? 2.6 : 1.6, paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BgPreviewPainter old) =>
      old.mode != mode || old.color != color;
}

// ---------------------------------------------------------------------------
// Cluster C shared rows (Stitch 008–011): flat white cards, tinted-circle
// icons, no grey outline border, no gradient, hover highlight.
// ---------------------------------------------------------------------------

/// Flat white Stitch card (same fill/shadow as SettingsGlassGroup).
class _CCard extends StatelessWidget {
  const _CCard({required this.child, this.padding, this.onTap});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final content = Padding(
      padding: padding ?? const EdgeInsets.all(OvSpacing.gutterLg),
      child: child,
    );
    return Container(
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        boxShadow: [
          BoxShadow(
            color: ov.onSurface.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(OvRadius.xl),
        child: Material(
          color: Colors.transparent,
          child: onTap == null
              ? content
              : InkWell(
                  onTap: onTap,
                  hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.55),
                  child: content,
                ),
        ),
      ),
    );
  }
}

/// Stitch nav row: 36px tinted-circle icon, title-md, body-sm subtitle,
/// chevron_right (or a custom trailing widget).
class _CNavRow extends StatelessWidget {
  const _CNavRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvPressable(
      pressedScale: 0.99,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.55),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterLg,
              vertical: OvSpacing.gutterMd,
            ),
            child: Row(
              children: [
                _BIconBadge(icon: icon, color: iconColor),
                const SizedBox(width: OvSpacing.gutterMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                trailing ??
                    Icon(
                      Symbols.chevron_right,
                      size: 20,
                      color: ov.onSurfaceVariant,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Stitch text-only row (About legal/support group): title + chevron.
class _CTextRow extends StatelessWidget {
  const _CTextRow({
    required this.title,
    this.chevronColor,
    required this.onTap,
  });

  final String title;
  final Color? chevronColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvPressable(
      pressedScale: 0.99,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.55),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterLg,
              vertical: OvSpacing.gutterMd,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
                  ),
                ),
                Icon(
                  Symbols.chevron_right,
                  size: 20,
                  color: chevronColor ?? ov.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 6 — Autofill & Passkey (`Cài Đặt · Tự Động Điền & Passkey`, 010)
// ---------------------------------------------------------------------------

class SettingsAutofillScreen extends ConsumerStatefulWidget {
  const SettingsAutofillScreen({super.key});

  @override
  ConsumerState<SettingsAutofillScreen> createState() =>
      _SettingsAutofillScreenState();
}

class _SettingsAutofillScreenState
    extends ConsumerState<SettingsAutofillScreen> {
  final _domainCtrl = TextEditingController();
  String? _domainError;

  @override
  void dispose() {
    _domainCtrl.dispose();
    super.dispose();
  }

  void _addDomain() {
    final l10n = context.l10n;
    final added = ref
        .read(vaultStateProvider.notifier)
        .addNeverSaveDomain(_domainCtrl.text);
    if (added) {
      _domainCtrl.clear();
      setState(() => _domainError = null);
    } else {
      setState(() {
        _domainError = l10n.settingsEnterAValidDomainEGExampleCom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final vault = ref.watch(vaultStateProvider);
    final passkeyCount = vault.activeItems.where((i) => i.hasPasskey).length;

    return SettingsPageScaffold(
      title: l10n.settingsAutofillTitle,
      children: [
        // Setup card: centred orb, 3 numbered steps, Open Settings CTA.
        _CCard(
          padding: const EdgeInsets.all(OvSpacing.gutterXl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: ov.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Symbols.password,
                      size: 28,
                      color: ov.onPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                l10n.settingsAutofillSetup,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(color: ov.onSurface),
              ),
              const SizedBox(height: OvSpacing.gutterXs),
              Text(
                l10n.settingsOpenVaultAutofillsUsernamesPasswordsAnd2FA,
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              Divider(
                height: 1,
                thickness: 1,
                color: ov.outlineVariant.withValues(alpha: 0.35),
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              _NumberedStep(
                number: '1',
                text: l10n.settingsTapOpenSettingsBelow,
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              _NumberedStep(
                number: '2',
                text: l10n.settingsSelectOpenVaultAsAutofillService,
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              _NumberedStep(
                number: '3',
                text: l10n.settingsConfirmSystemAutofillPermission,
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: ov.primaryContainer,
                  foregroundColor: ov.onPrimary,
                  padding: const EdgeInsets.symmetric(
                    vertical: OvSpacing.gutterMd,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                  ),
                ),
                onPressed: () async {
                  final opened =
                      await NativeAndroidBridge.openAutofillSettings();
                  if (!opened && context.mounted) {
                    _showVerificationGuide(context);
                  }
                },
                icon: const Icon(Symbols.settings, size: 20),
                label: Text(l10n.settingsOpenSettings),
              ),
            ],
          ),
        ),
        const SizedBox(height: OvSpacing.gutterLg),

        // Passkey provider card (real saved-passkey count, taps through).
        _CCard(
          onTap: () => context.push('/autofill/passkey'),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: ov.primaryContainer,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(Symbols.key, size: 20, color: ov.onPrimary),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.settingsPasskeyProvider,
                      style: textTheme.titleMedium?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                    Text(
                      l10n.settingsAndroid14CredentialManagerSavedPasskeys(
                        passkeyCount,
                      ),
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Symbols.chevron_right, size: 20, color: ov.onSurfaceVariant),
            ],
          ),
        ),

        // Real extra controls Stitch 010 does not draw; kept below.
        SettingsSectionLabel(l10n.settingsAntiPhishingProtection),
        SettingsGlassGroup(
          children: [
            _BSwitchRow(
              icon: Symbols.phishing,
              iconColor: const Color(0xFFD97706),
              title: l10n.settingsAntiPhishingProtection,
              subtitle: l10n.settingsWarnOnLookalikeDomainsBeforeAutofilling,
              value: vault.antiPhishingEnabled,
              onChanged: (v) => ref
                  .read(vaultStateProvider.notifier)
                  .setAntiPhishingEnabled(v),
            ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsNeverSaveDomains2),
        _CCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _domainCtrl,
                      keyboardType: TextInputType.url,
                      onSubmitted: (_) => _addDomain(),
                      decoration: ovSettingsInputDecoration(
                        context,
                        hintText: 'example.com',
                        errorText: _domainError,
                      ),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  IconButton.filled(
                    onPressed: () => _addDomain(),
                    icon: const Icon(Symbols.add),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              if (vault.neverSaveDomains.isEmpty)
                Text(
                  l10n.settingsNoExcludedDomains,
                  style: textTheme.bodySmall?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                )
              else
                Wrap(
                  spacing: OvSpacing.gutterSm,
                  runSpacing: OvSpacing.gutterXs,
                  children: vault.neverSaveDomains.map((d) {
                    return Container(
                      padding: const EdgeInsets.fromLTRB(
                        OvSpacing.gutterMd,
                        OvSpacing.gutterXs,
                        OvSpacing.gutterSm,
                        OvSpacing.gutterXs,
                      ),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              d,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall,
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterXs),
                          InkWell(
                            onTap: () => ref
                                .read(vaultStateProvider.notifier)
                                .removeNeverSaveDomain(d),
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            child: Icon(
                              Symbols.close,
                              size: 14,
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ],
    );
  }

  void _showVerificationGuide(BuildContext context) {
    final l10n = context.l10n;
    final ov = context.ov;
    ovShowDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ov.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OvRadius.xl),
        ),
        title: Text(l10n.settingsVerifyAutofillService),
        content: Text(l10n.settings1AndroidSettingsPasswordsPasskeysAccounts),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.settingsGotIt),
          ),
        ],
      ),
    );
  }
}

class _NumberedStep extends StatelessWidget {
  const _NumberedStep({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: ov.secondaryContainer.withValues(alpha: 0.7),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            number,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: ov.primary),
          ),
        ),
        const SizedBox(width: OvSpacing.gutterMd),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: ov.onSurface),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 8 — Backup & Import/Export (`Cài Đặt · Sao Lưu & Nhập/Xuất`, 008)
// ---------------------------------------------------------------------------

class SettingsBackupScreen extends ConsumerWidget {
  const SettingsBackupScreen({super.key});

  String _backupDateLabel(String iso) {
    final parsed = DateTime.tryParse(iso)?.toLocal();
    if (parsed == null) return '';
    final dd = parsed.day.toString().padLeft(2, '0');
    final mm = parsed.month.toString().padLeft(2, '0');
    final hh = parsed.hour.toString().padLeft(2, '0');
    final min = parsed.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${parsed.year} · $hh:$min';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final vault = ref.watch(vaultStateProvider);
    final settings = ref.watch(appSettingsProvider);
    final auth = ref.watch(authStateProvider);
    final signedIn = auth.email.trim().isNotEmpty;

    return SettingsPageScaffold(
      title: l10n.settingsBackupImportExport,
      children: [
        SettingsSectionLabel(l10n.settingsCloudSync),
        SettingsGlassGroup(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterMd,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(1);
                  final stacked = constraints.maxWidth < 330 || scale > 1.3;
                  final syncButton = FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: ov.primaryContainer,
                      foregroundColor: ov.onPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterMd,
                        vertical: OvSpacing.gutterXs,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                    ),
                    onPressed: () =>
                        ref.read(vaultStateProvider.notifier).triggerSyncNow(),
                    icon: const Icon(Symbols.sync, size: 16),
                    label: Text(
                      l10n.settingsSync2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                  final headerRow = Row(
                    children: [
                      const _BIconBadge(
                        icon: Symbols.cloud_done,
                        color: Color(0xFF0284C7),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cloudflare Sync',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium?.copyWith(
                                color: ov.onSurface,
                              ),
                            ),
                            Text(
                              signedIn
                                  ? '${vault.syncStatus} · ${vault.activeItems.length} ${l10n.settingsItems}'
                                  : l10n.settingsNotSignedIn,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: signedIn
                                    ? ov.success
                                    : ov.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!stacked) ...[
                        const SizedBox(width: OvSpacing.gutterSm),
                        syncButton,
                      ],
                    ],
                  );
                  if (!stacked) return headerRow;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      headerRow,
                      const SizedBox(height: OvSpacing.gutterSm),
                      Align(
                        alignment: Alignment.centerRight,
                        child: syncButton,
                      ),
                    ],
                  );
                },
              ),
            ),
            _BSwitchRow(
              icon: Symbols.wifi,
              iconColor: const Color(0xFF0D9488),
              title: l10n.settingsWiFiOnlySync,
              subtitle: l10n.settingsSaveMobileData,
              value: settings.wifiOnlySync,
              onChanged: (v) =>
                  ref.read(appSettingsProvider.notifier).setWifiOnlySync(v),
            ),
            if (vault.pendingConflicts.isNotEmpty)
              _CNavRow(
                icon: Symbols.sync_problem,
                iconColor: ov.error,
                title: l10n.settingsSyncConflicts,
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: OvSpacing.gutterXs,
                  ),
                  decoration: BoxDecoration(
                    color: ov.errorContainer,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Text(
                    '${vault.pendingConflicts.length}',
                    style: textTheme.labelSmall?.copyWith(
                      color: ov.onErrorContainer,
                    ),
                  ),
                ),
                onTap: () => context.push('/conflicts'),
              ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsOfflineBackup),
        SettingsGlassGroup(
          children: [
            _CNavRow(
              icon: Symbols.encrypted,
              iconColor: const Color(0xFF059669),
              title: l10n.settingsCreateEncryptedBackup2,
              subtitle: l10n.settingsOVBKV1FormatPasswordProtected,
              onTap: () => _openExportWithReauth(context, ref),
            ),
            _CNavRow(
              icon: Symbols.restore,
              iconColor: const Color(0xFFD97706),
              title: l10n.settingsRestoreFromOvbkBackup,
              onTap: () => ovShowDialog<void>(
                context: context,
                builder: (_) => const _ImportBackupDialog(),
              ),
            ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsBackupList),
        SettingsGlassGroup(
          children: [
            if (settings.localBackups.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterLg,
                  vertical: OvSpacing.gutterMd,
                ),
                child: Text(
                  l10n.settingsNoBackupsExportedInThisSessionYet,
                  style: textTheme.bodySmall?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (var i = 0; i < settings.localBackups.length; i++)
                _backupRow(context, ref, settings.localBackups[i], i),
          ],
        ),
        if (settings.localBackups.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.gutterXs,
              OvSpacing.gutterSm,
              OvSpacing.gutterXs,
              0,
            ),
            child: Text(
              '${l10n.settingsSessionExportsNotSavedToDisk} · '
              '${l10n.settingsSwipeToDelete}',
              style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
            ),
          ),

        SettingsSectionLabel(l10n.settingsImportExport),
        SettingsGlassGroup(
          children: [
            _CNavRow(
              icon: Symbols.upload_file,
              iconColor: ov.primary,
              title: l10n.settingsImportFromOtherApps,
              subtitle: 'Bitwarden JSON, Chrome, Proton Pass',
              onTap: () => ovShowDialog<void>(
                context: context,
                builder: (_) => const _ImportBackupDialog(),
              ),
            ),
            _CNavRow(
              icon: Symbols.file_export,
              iconColor: const Color(0xFF0284C7),
              title: l10n.settingsExportVault,
              subtitle: l10n.settingsOVBKV1EncryptedJSON,
              onTap: () => _openExportWithReauth(context, ref),
            ),
          ],
        ),
      ],
    );
  }

  /// Swipe-left-to-delete backup row (Stitch 008); copy stays a button
  /// because the payload only exists in this session.
  Widget _backupRow(
    BuildContext context,
    WidgetRef ref,
    LocalBackupRecord bk,
    int index,
  ) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final dateLabel = _backupDateLabel(bk.createdAtIso);
    final sizeLabel = '${(bk.sizeBytes / 1024).toStringAsFixed(1)} KB';
    return Dismissible(
      key: ValueKey(bk.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: ov.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Symbols.delete, size: 20, color: Colors.white),
            Text(
              l10n.settingsDelete,
              style: textTheme.labelSmall?.copyWith(color: Colors.white),
            ),
          ],
        ),
      ),
      confirmDismiss: (_) {
        HapticFeedback.mediumImpact();
        return confirmSettingsAction(
          context,
          title: l10n.settingsDeleteBackup,
          message: bk.fileName,
          confirmLabel: l10n.settingsDelete,
        );
      },
      onDismissed: (_) {
        HapticFeedback.mediumImpact();
        ref.read(appSettingsProvider.notifier).deleteLocalBackup(bk.id);
      },
      child: Material(
        color: ov.surfaceContainerLowest,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterMd,
          ),
          child: Row(
            children: [
              _BIconBadge(
                icon: Symbols.folder_zip,
                color: index.isEven
                    ? const Color(0xFF4F46E5)
                    : const Color(0xFF7C3AED),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      bk.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                    Text(
                      dateLabel.isEmpty ? sizeLabel : '$dateLabel · $sizeLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.settingsCopy,
                onPressed: () async {
                  final verified = await confirmMasterPasswordReauth(
                    context,
                    ref,
                  );
                  if (!verified || !context.mounted) return;
                  await ref
                      .read(clipboardCountdownProvider.notifier)
                      .copySensitive(label: bk.fileName, value: bk.payload);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.settingsCopied(bk.fileName))),
                  );
                },
                icon: Icon(Symbols.content_copy, size: 20, color: ov.primary),
              ),
              if (index == 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: OvSpacing.gutterXs,
                  ),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Text(
                    l10n.settingsLatestBackup,
                    style: textTheme.labelSmall?.copyWith(color: ov.success),
                  ),
                )
              else
                Icon(
                  Symbols.chevron_left,
                  size: 20,
                  color: ov.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openExportWithReauth(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final verified = await confirmMasterPasswordReauth(context, ref);
    if (!verified || !context.mounted) return;
    await ovShowDialog<void>(
      context: context,
      builder: (_) => const _ExportBackupDialog(),
    );
  }
}

Future<bool> confirmMasterPasswordReauth(
  BuildContext context,
  WidgetRef ref,
) async {
  final res = await ovShowDialog<bool>(
    context: context,
    builder: (_) => const _MasterPasswordReauthDialog(),
  );
  return res == true;
}

class _MasterPasswordReauthDialog extends ConsumerStatefulWidget {
  const _MasterPasswordReauthDialog();

  @override
  ConsumerState<_MasterPasswordReauthDialog> createState() =>
      _MasterPasswordReauthDialogState();
}

class _MasterPasswordReauthDialogState
    extends ConsumerState<_MasterPasswordReauthDialog> {
  final _pwCtrl = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final l10n = context.l10n;
    if (_busy) return;
    final pw = _pwCtrl.text;
    if (pw.isEmpty) {
      setState(() {
        _error = l10n.settingsPleaseEnterYourMasterPassword;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(authStateProvider.notifier)
        .verifyMasterPassword(pw);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = l10n.settingsIncorrectMasterPassword;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      backgroundColor: context.ov.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(l10n.settingsVerifyMasterPassword),
      content: TextField(
        controller: _pwCtrl,
        obscureText: true,
        autofocus: true,
        enabled: !_busy,
        onSubmitted: (_) => _verify(),
        decoration: ovSettingsInputDecoration(
          context,
          labelText: l10n.masterPassword,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.vaultCancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _verify,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.settingsVerify),
        ),
      ],
    );
  }
}

class _ExportBackupDialog extends ConsumerStatefulWidget {
  const _ExportBackupDialog();

  @override
  ConsumerState<_ExportBackupDialog> createState() =>
      _ExportBackupDialogState();
}

class _ExportBackupDialogState extends ConsumerState<_ExportBackupDialog> {
  final _pwCtrl = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    if (_busy) return;
    final l10n = context.l10n;
    final pw = _pwCtrl.text.trim();
    if (pw.length < 8) {
      setState(() {
        _error = l10n.settingsBackupPasswordMustBeAtLeast8Characters;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final payload = await ref
          .read(vaultStateProvider.notifier)
          .exportEncryptedBackup(pw);
      if (!mounted) return;
      ref.read(appSettingsProvider.notifier).addLocalBackup(payload);
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.settingsCreatedOVBKV1EncryptedBackup)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      backgroundColor: context.ov.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(l10n.settingsCreateEncryptedBackup),
      content: TextField(
        controller: _pwCtrl,
        obscureText: true,
        autofocus: true,
        enabled: !_busy,
        onSubmitted: (_) => _export(),
        decoration: ovSettingsInputDecoration(
          context,
          labelText: l10n.settingsBackupPassword8Chars,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.vaultCancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _export,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.settingsExportOVBK),
        ),
      ],
    );
  }
}

class _ImportBackupDialog extends ConsumerStatefulWidget {
  const _ImportBackupDialog();

  @override
  ConsumerState<_ImportBackupDialog> createState() =>
      _ImportBackupDialogState();
}

class _ImportBackupDialogState extends ConsumerState<_ImportBackupDialog> {
  final _jsonCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _jsonCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    if (_busy) return;
    final l10n = context.l10n;
    final raw = _jsonCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _error = l10n.settingsPleasePasteJSONOVBKBackupContent;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await ref
        .read(vaultStateProvider.notifier)
        .importEncryptedBackup(raw, _pwCtrl.text);
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _busy = false;
        _error = res.error ?? (l10n.settingsImportFailed);
      });
      return;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.settingsImportedItemsIntoVault(res.importedCount)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      backgroundColor: context.ov.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(l10n.settingsImportRestore),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _jsonCtrl,
              maxLines: 4,
              enabled: !_busy,
              decoration: ovSettingsInputDecoration(
                context,
                labelText: l10n.settingsJSONOvbkPayload,
              ),
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            TextField(
              controller: _pwCtrl,
              obscureText: true,
              enabled: !_busy,
              onSubmitted: (_) => _import(),
              decoration: ovSettingsInputDecoration(
                context,
                labelText: l10n.settingsBackupPassword,
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.vaultCancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _import,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.vaultRestore),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 9 — Advanced (`Cài Đặt · Nâng Cao`, Stitch 009)
// ---------------------------------------------------------------------------

class SettingsAdvancedScreen extends ConsumerWidget {
  const SettingsAdvancedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final settings = ref.watch(appSettingsProvider);

    return SettingsPageScaffold(
      title: l10n.settingsAdvanced,
      children: [
        // Screenshot protection card: switch row + explanation below.
        _CCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _BIconBadge(
                    icon: Symbols.screenshot_monitor,
                    color: Color(0xFFD97706),
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Text(
                      l10n.settingsAllowScreenshots,
                      style: textTheme.titleMedium?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  OvSettingsSwitch(
                    value: settings.allowScreenshots,
                    onChanged: (v) => ref
                        .read(appSettingsProvider.notifier)
                        .setAllowScreenshots(v),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                l10n.settingsKeepOffToProtectSecretsFromScreenshots,
                style: textTheme.bodySmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),

        SettingsSectionLabel(l10n.settingsCryptoStorage),
        SettingsGlassGroup(
          children: [
            _CNavRow(
              icon: Symbols.memory,
              iconColor: const Color(0xFF4F46E5),
              title: 'Argon2id',
              trailing: Text(
                l10n.settings64MiB3Iterations,
                style: textTheme.bodyMedium?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterMd,
              ),
              child: Row(
                children: [
                  const _BIconBadge(
                    icon: Symbols.cleaning_services,
                    color: Color(0xFF0D9488),
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.settingsCache,
                          style: textTheme.titleMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                        Text(
                          l10n.settingsClearImageCacheAndRecentSearchHistory,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      backgroundColor: ov.surfaceContainerLow,
                      foregroundColor: ov.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterMd,
                        vertical: OvSpacing.gutterXs,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                    ),
                    onPressed: () {
                      PaintingBinding.instance.imageCache.clear();
                      ref
                          .read(vaultStateProvider.notifier)
                          .clearRecentSearches();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.settingsCacheCleared)),
                      );
                    },
                    child: Text(
                      l10n.settingsClear,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: OvSpacing.gutterLg),
        // Bottom destructive action (Stitch 009).
        Material(
          color: ov.errorContainer.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(OvRadius.xl),
          child: InkWell(
            borderRadius: BorderRadius.circular(OvRadius.xl),
            hoverColor: ov.errorContainer.withValues(alpha: 0.35),
            onTap: () async {
              final ok = await confirmSettingsAction(
                context,
                title: l10n.settingsResetAllSettings,
                message: l10n.settingsAllAppearanceSecurityAndNotification,
                confirmLabel: l10n.settingsReset,
              );
              if (!ok || !context.mounted) return;
              await ref.read(appSettingsProvider.notifier).resetDefaults();
              ref
                  .read(accentPresetProvider.notifier)
                  .select(OpenVaultAccentPreset.royalBlue);
              ref.read(dynamicBgEnabledProvider.notifier).setEnabled(true);
              ref
                  .read(dynamicBackgroundProvider.notifier)
                  .select(DynamicBackgroundMode.wave);
              ref.read(appLocaleProvider.notifier).select(const Locale('vi'));
              await ref.read(authStateProvider.notifier).setAutoLockMinutes(5);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.settingsSettingsResetToDefaults)),
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterMd,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Symbols.restart_alt, size: 20, color: ov.error),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Flexible(
                    child: Text(
                      l10n.settingsResetSettingsToDefaults,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(color: ov.error),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 10 — About (`Cài Đặt · Giới Thiệu`, Stitch 011)
// ---------------------------------------------------------------------------

class SettingsAboutScreen extends ConsumerWidget {
  const SettingsAboutScreen({super.key});

  Future<void> _launchHttps(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _showInfoDialog(BuildContext context, String title, String body) {
    final ov = context.ov;
    final l10n = context.l10n;
    ovShowDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ov.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OvRadius.xl),
        ),
        title: Text(title),
        content: Text(body),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.settingsClose),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;

    return SettingsPageScaffold(
      title: l10n.settingsAbout2,
      children: [
        // Brand hero (flat white card; Stitch banner gradient dropped).
        _CCard(
          padding: const EdgeInsets.all(OvSpacing.gutterXl),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: ov.primaryContainer,
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                ),
                alignment: Alignment.center,
                child: Icon(Symbols.shield_lock, size: 32, color: ov.onPrimary),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                'OpenVault',
                style: textTheme.headlineMedium?.copyWith(color: ov.onSurface),
              ),
              const SizedBox(height: OvSpacing.gutterXs),
              Text(
                l10n.settingsOpenVaultForAndroid(kOpenVaultAppVersion),
                style: textTheme.bodyMedium?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                l10n.settingsBuildZeroKnowledge(kOpenVaultBuildNumber),
                style: OpenVaultTheme.monoStyle(
                  fontSize: 11.5,
                  color: ov.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: OvSpacing.gutterLg),

        SettingsGlassGroup(
          children: [
            _CNavRow(
              icon: Symbols.new_releases,
              iconColor: const Color(0xFF059669),
              title: l10n.settingsVersionLabel(kOpenVaultAppVersion),
              trailing: Text(
                l10n.settingsReleaseNotes,
                style: textTheme.bodyMedium?.copyWith(color: ov.primary),
              ),
              onTap: () => _launchHttps(
                'https://github.com/bryant-bui/OpenVault/releases',
              ),
            ),
            _CNavRow(
              icon: Symbols.code,
              iconColor: const Color(0xFF4F46E5),
              title: l10n.settingsBuiltByOpenVaultCommunity,
              subtitle: 'github.com/bryant-bui/OpenVault',
              trailing: Icon(
                Symbols.open_in_new,
                size: 20,
                color: ov.onSurfaceVariant,
              ),
              onTap: () =>
                  _launchHttps('https://github.com/bryant-bui/OpenVault'),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterLg),

        SettingsGlassGroup(
          children: [
            _CTextRow(
              title: l10n.settingsTermsOfService,
              onTap: () => _showInfoDialog(
                context,
                l10n.settingsTermsOfService,
                l10n.settingsTermsBody,
              ),
            ),
            _CTextRow(
              title: l10n.settingsPrivacyPolicy,
              onTap: () => _showInfoDialog(
                context,
                l10n.settingsPrivacyPolicy,
                l10n.settingsMasterPasswordsDecryptionKeysAndVaultRecords,
              ),
            ),
            _CTextRow(
              title: l10n.settingsOpenSourceLicenses,
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'OpenVault',
                applicationVersion: kOpenVaultAppVersion,
              ),
            ),
            _CTextRow(
              title: l10n.settingsReplayQuickTour,
              chevronColor: ov.primary,
              onTap: () async {
                final notifier = ref.read(authStateProvider.notifier);
                await notifier.markMobileTourSeen(false);
                await notifier.markVaultPlusTourSeen(false);
                if (context.mounted) {
                  context.go('/home');
                }
              },
            ),
            _CTextRow(
              title: l10n.settingsReplayWelcomeOnboarding,
              chevronColor: ov.primary,
              onTap: () => context.go('/onboarding'),
            ),
          ],
        ),

        const SizedBox(height: OvSpacing.gutterLg),
        Center(
          child: Text(
            l10n.settingsCopyrightMit,
            style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
