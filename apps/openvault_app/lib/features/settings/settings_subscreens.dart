import 'dart:convert';

import 'package:file_selector/file_selector.dart';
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
import '../../core/widgets/ov_popup_dialog.dart';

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

/// Picker row: tinted-circle icon, title-md, value pill with
/// expand_more. Tapping opens a flush bottom sheet (Bui
/// 2026-12-20: every picker is a sheet; only the Watchtower
/// chart filter keeps a dropdown menu).
/// [disabledValues] render muted with [disabledSuffix] and cannot be
/// selected (honest "coming soon" entries, never fake-applied).
class _BPickerRow<T> extends StatefulWidget {
  const _BPickerRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.selectedValue,
    required this.options,
    required this.onSelected,
    this.disabledValues = const {},
    this.disabledSuffix,
    this.optionIcons = const {},
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final T selectedValue;
  final List<({T value, String label})> options;
  final ValueChanged<T> onSelected;
  final Set<T> disabledValues;
  final String? disabledSuffix;
  final Map<T, IconData> optionIcons;

  @override
  State<_BPickerRow<T>> createState() => _BPickerRowState<T>();
}

class _BPickerRowState<T> extends State<_BPickerRow<T>> {
  bool _menuOpen = false;

  /// Bottom-sheet variant (Bui 2026-12-20): flush to the edges,
  /// title, hairline-divided scrollable rows; disabled options stay
  /// muted with their suffix and cannot be picked.
  Future<void> _openSheet(BuildContext hostContext) async {
    final ov = hostContext.ov;
    final textTheme = Theme.of(hostContext).textTheme;
    setState(() => _menuOpen = true);
    final picked = await ovShowModalBottomSheet<T>(
      context: hostContext,
      isScrollControlled: true,
      useSafeArea: false,
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.72;
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: OvSpacing.gutterSm),
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: ov.outlineVariant,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.gutterLg,
                    OvSpacing.gutterMd,
                    OvSpacing.gutterLg,
                    OvSpacing.gutterSm,
                  ),
                  child: Text(
                    widget.title,
                    style: textTheme.titleLarge?.copyWith(color: ov.onSurface),
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: OvSpacing.gutterMd),
                    itemCount: widget.options.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: OvSpacing.gutterLg,
                      endIndent: OvSpacing.gutterLg,
                      color: ov.outlineVariant.withValues(alpha: 0.35),
                    ),
                    itemBuilder: (context, index) {
                      final opt = widget.options[index];
                      final disabled = widget.disabledValues.contains(
                        opt.value,
                      );
                      final selected = opt.value == widget.selectedValue;
                      return InkWell(
                        onTap: disabled
                            ? null
                            : () => Navigator.of(sheetContext).pop(opt.value),
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        hoverColor: Colors.transparent,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterLg,
                            vertical: OvSpacing.gutterMd,
                          ),
                          child: Row(
                            children: [
                              if (widget.optionIcons[opt.value] != null) ...[
                                Icon(
                                  widget.optionIcons[opt.value],
                                  size: 20,
                                  color: selected
                                      ? ov.primary
                                      : ov.onSurfaceVariant,
                                ),
                                const SizedBox(width: OvSpacing.gutterMd),
                              ],
                              Expanded(
                                child: Text(
                                  opt.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodyLarge?.copyWith(
                                    color: disabled
                                        ? ov.onSurfaceVariant
                                        : (selected
                                              ? ov.primary
                                              : ov.onSurface),
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : null,
                                  ),
                                ),
                              ),
                              if (disabled && widget.disabledSuffix != null)
                                Text(
                                  widget.disabledSuffix!,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              if (selected)
                                Icon(
                                  Symbols.check,
                                  size: 20,
                                  color: ov.primary,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    setState(() => _menuOpen = false);
    if (picked != null && !widget.disabledValues.contains(picked)) {
      widget.onSelected(picked);
    }
  }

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

    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
      ),
      child: Builder(
        builder: (menuContext) => Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openSheet(menuContext),
            hoverColor: Colors.transparent,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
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
                  Row(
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
                        turns: _menuOpen ? 0.5 : 0,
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Clipboard countdown notification toggle. Turning it ON requests the
/// Android 13+ POST_NOTIFICATIONS runtime permission through the
/// native channel and WAITS for the system dialog's answer (the
/// native side completes only from onRequestPermissionsResult); the
/// setting is only stored ON when the system grants it. When Android
/// will no longer show the dialog (permanently denied, or
/// notifications switched off for the app), a dialog guides the user
/// to the app's system notification settings. No fake ON, ever.
Future<void> _setClipboardNotification(
  BuildContext context,
  WidgetRef ref,
  bool enable,
  bool isVi,
) async {
  final notifier = ref.read(appSettingsProvider.notifier);
  if (!enable) {
    notifier.setClipboardBanner(false);
    return;
  }
  final status = await NativeAndroidBridge.requestNotificationPermission();
  if (!context.mounted) return;
  if (status == 'granted') {
    notifier.setClipboardBanner(true);
    return;
  }
  notifier.setClipboardBanner(false);
  if (status == 'permanentlyDenied' || status == 'disabled') {
    await ovShowDialog<void>(
      context: context,
      builder: (ctx) => OvPopupDialog(
        icon: Symbols.notifications_active,
        title: isVi ? 'Cần quyền thông báo' : 'Notification permission needed',
        message: isVi
            ? 'Android không hiện lại hộp thoại xin quyền nữa. Hãy mở '
                  'Cài đặt thông báo của OpenVault và bật "Cho phép thông báo", '
                  'rồi quay lại bật tính năng này.'
            : 'Android will not show the permission dialog again. Open '
                  "OpenVault's notification settings, allow notifications, "
                  'then come back and turn this on.',
        actions: [
          OvPopupAction.secondary(
            label: isVi ? 'Để sau' : 'Later',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          OvPopupAction.primary(
            label: isVi ? 'Mở Cài đặt' : 'Open Settings',
            onPressed: () {
              Navigator.of(ctx).pop();
              NativeAndroidBridge.openNotificationSettings();
            },
          ),
        ],
      ),
    );
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        isVi
            ? 'Chưa được cấp quyền thông báo nên tính năng vẫn tắt.'
            : 'Notification permission was not granted, so this stays off.',
      ),
    ),
  );
}

class SettingsSecurityScreen extends ConsumerStatefulWidget {
  const SettingsSecurityScreen({super.key});

  @override
  ConsumerState<SettingsSecurityScreen> createState() =>
      _SettingsSecurityScreenState();
}

class _SettingsSecurityScreenState
    extends ConsumerState<SettingsSecurityScreen> {
  @override
  void initState() {
    super.initState();
    // Honest toggle: if the stored clipboard-notification setting is
    // ON but Android notifications are not actually allowed (never
    // granted, or revoked in system Settings), show it OFF so
    // tapping it runs the real permission request.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (!ref.read(appSettingsProvider).clipboardBannerEnabled) return;
      final allowed = await NativeAndroidBridge.areNotificationsEnabled();
      if (!mounted || allowed) return;
      ref.read(appSettingsProvider.notifier).setClipboardBanner(false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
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
                  _setClipboardNotification(context, ref, v, isVi),
            ),
          ],
        ),
        SettingsSectionLabel(l10n.settingsAutofill),
        SettingsGlassGroup(
          children: [
            _BSwitchRow(
              icon: Symbols.language,
              iconColor: const Color(0xFF2454E8),
              title: l10n.vaultAllowSubdomain,
              subtitle: l10n.vaultAllowSubdomainHelper,
              value: settings.allowSubdomainAutofill,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setAllowSubdomainAutofill(v),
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
            // Theme: Hệ thống / Sáng / Tối, persisted (trial
            // 2026-12-21). Dark is real token-based theming.
            _BPickerRow<String>(
              icon: Symbols.contrast,
              iconColor: const Color(0xFF2454E8),
              title: l10n.settingsAppearance,
              selectedValue: ref.watch(appThemeModeProvider).name,
              options: [
                (value: 'system', label: l10n.settingsSystemMode),
                (value: 'light', label: l10n.settingsLight),
                (value: 'dark', label: l10n.settingsDark),
              ],
              optionIcons: const {
                'system': Symbols.brightness_auto,
                'light': Symbols.light_mode,
                'dark': Symbols.dark_mode,
              },
              onSelected: (v) => ref
                  .read(appThemeModeProvider.notifier)
                  .select(ThemeMode.values.byName(v)),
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
                      _BIconBadge(
                        icon: Symbols.wallpaper,
                        color: const Color(0xFF0EA5A4),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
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
              // Real current locale (was l10n.settingsEn, which never
              // matched 'vi'/'en' and always showed the first option).
              selectedValue: isVi ? 'vi' : 'en',
              // Popular languages listed for discoverability; only
              // vi/en ship translations today, the rest are honestly
              // disabled as "coming soon" instead of fake-applying.
              options: const [
                (value: 'vi', label: 'Tiếng Việt'),
                (value: 'en', label: 'English'),
                (value: 'zh', label: '中文 (简体)'),
                (value: 'ja', label: '日本語'),
                (value: 'ko', label: '한국어'),
                (value: 'es', label: 'Español'),
                (value: 'fr', label: 'Français'),
                (value: 'de', label: 'Deutsch'),
                (value: 'pt', label: 'Português'),
                (value: 'ru', label: 'Русский'),
                (value: 'hi', label: 'हिन्दी'),
                (value: 'ar', label: 'العربية'),
                (value: 'id', label: 'Bahasa Indonesia'),
                (value: 'th', label: 'ไทย'),
              ],
              disabledValues: const {
                'zh',
                'ja',
                'ko',
                'es',
                'fr',
                'de',
                'pt',
                'ru',
                'hi',
                'ar',
                'id',
                'th',
              },
              disabledSuffix: isVi ? 'Sắp có' : 'Soon',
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
                                onTap: () async {
                                  final switched = await ref
                                      .read(authStateProvider.notifier)
                                      .setAppIcon(ic);
                                  if (!switched && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          l10n.settingsAppIconChangeFailed,
                                        ),
                                      ),
                                    );
                                  }
                                },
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
                                      // Correct app icon: the real legacy
                                      // OpenVault logo asset, not a generic
                                      // shield glyph. Each launcher alias
                                      // has its own tile artwork (classic
                                      // royal, stealth slate, Titan
                                      // silver); stealth renders the dial
                                      // monochrome to match its alias.
                                      // Rounded-square tile like the
                                      // launcher icon, dial inside.
                                      Container(
                                        width: 44,
                                        height: 44,
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          // Tile colors match each
                                          // launcher alias artwork:
                                          // classic royal, stealth
                                          // slate, Titan silver.
                                          color: switch (ic) {
                                            OpenVaultAppIcon
                                                .stealthMonochrome =>
                                              const Color(0xFF334155),
                                            OpenVaultAppIcon.auroraGlass =>
                                              const Color(0xFF94A3B8),
                                            OpenVaultAppIcon.classicRoyal =>
                                              const Color(0xFF1A56DB),
                                          },
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            9,
                                          ),
                                          child:
                                              ic ==
                                                  OpenVaultAppIcon
                                                      .stealthMonochrome
                                              ? ColorFiltered(
                                                  colorFilter:
                                                      const ColorFilter.matrix(
                                                        <double>[
                                                          0.2126, 0.7152,
                                                          0.0722, 0, 0, //
                                                          0.2126, 0.7152,
                                                          0.0722, 0, 0, //
                                                          0.2126, 0.7152,
                                                          0.0722, 0, 0, //
                                                          0, 0, 0, 1, 0,
                                                        ],
                                                      ),
                                                  child: Image.asset(
                                                    'assets/images/openvault_logo.png',
                                                    width: 32,
                                                    height: 32,
                                                    fit: BoxFit.contain,
                                                  ),
                                                )
                                              : Image.asset(
                                                  'assets/images/openvault_logo.png',
                                                  width: 32,
                                                  height: 32,
                                                  fit: BoxFit.contain,
                                                ),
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
              onChanged: (v) {
                ref.read(appSettingsProvider.notifier).setHapticsEnabled(v);
                // Immediate proof it works: one real vibration when
                // turning haptics ON (none when turning it off).
                if (v) ovHapticMedium();
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// Stitch background-theme radio row: 56x36 dot preview, title/subtitle,
/// 20px check circle; no tint/halo around the row (Bui 2026-12-20),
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
          hoverColor: Colors.transparent,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterXs,
              vertical: OvSpacing.gutterSm,
            ),
            decoration: BoxDecoration(
              color: Colors.transparent,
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
  const _CCard({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final content = Padding(
      padding: padding ?? const EdgeInsets.all(OvSpacing.gutterLg),
      child: child,
    );
    return Container(
      // Flat white, no shadow/border/gradient.
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(OvRadius.xl),
        child: Material(color: Colors.transparent, child: content),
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

class SettingsAutofillScreen extends ConsumerWidget {
  const SettingsAutofillScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);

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
                style: textTheme.headlineMedium?.copyWith(color: ov.onSurface),
              ),
              const SizedBox(height: OvSpacing.gutterXs),
              Text(
                l10n.settingsOpenVaultAutofillsUsernamesPasswordsAnd2FA,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              // One switch covers both: enabling OpenVault as the
              // autofill / credential provider also enables passkeys
              // (Android Credential Manager) — there is no separate
              // passkey provider toggle to turn on.
              Text(
                isVi
                    ? 'Bật tự động điền cũng bật luôn Passkey: OpenVault '
                          'dùng chung một dịch vụ hệ thống cho mật khẩu '
                          'và Passkey, không cần bật riêng.'
                    : 'Enabling autofill also enables passkeys: OpenVault '
                          'uses one system service for passwords and '
                          'passkeys, with no separate toggle.',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
              // Stitch 010 has a hairline here; flat rule replaces it with
              // the same vertical rhythm (gutter-lg + gutter-lg).
              const SizedBox(height: OvSpacing.gutterLg),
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
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterLg,
                    vertical: OvSpacing.gutterMd,
                  ),
                  textStyle: textTheme.labelLarge,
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
      ],
    );
  }

  void _showVerificationGuide(BuildContext context) {
    final l10n = context.l10n;
    ovShowDialog<void>(
      context: context,
      builder: (ctx) => OvPopupDialog(
        icon: Symbols.verified_user,
        title: l10n.settingsVerifyAutofillService,
        message: l10n.settings1AndroidSettingsPasswordsPasskeysAccounts,
        actions: [
          OvPopupAction.primary(
            label: l10n.settingsGotIt,
            onPressed: () => Navigator.of(ctx).pop(),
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
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: ov.onSecondaryContainer),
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

class SettingsBackupScreen extends ConsumerStatefulWidget {
  const SettingsBackupScreen({super.key});

  @override
  ConsumerState<SettingsBackupScreen> createState() =>
      _SettingsBackupScreenState();
}

class _SettingsBackupScreenState extends ConsumerState<SettingsBackupScreen> {
  List<Map<String, dynamic>> _serverBackups = const [];
  bool _serverBackupsLoading = false;
  bool _serverBackupsLoaded = false;

  @override
  void initState() {
    super.initState();
    // Re-read the on-device backup store every time this screen
    // opens, so backups filed in an earlier session (or before the
    // initial settings load finished) always show in the list.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(appSettingsProvider.notifier).refreshLocalBackups();
        _refreshServerBackups();
      }
    });
  }

  /// Pulls the server-side backup list (scheduled R2 snapshots +
  /// client-encrypted uploads) so backups made on the server or
  /// another device actually sync back into this list. Previously
  /// only on-device exports were shown, so the list looked empty
  /// even though the server held backups.
  Future<void> _refreshServerBackups() async {
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) return;
    if (mounted) setState(() => _serverBackupsLoading = true);
    try {
      final items = await auth.api.listServerBackups();
      if (!mounted) return;
      setState(() {
        _serverBackups = items;
        _serverBackupsLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _serverBackupsLoaded = true);
    } finally {
      if (mounted) setState(() => _serverBackupsLoading = false);
    }
  }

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
  Widget build(BuildContext context) {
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
              // Always ONE row, even on the 320dp Z Fold cover
              // screen: the status text flexes/ellipsizes and the
              // Sync button is compact, so nothing wraps or jumps
              // to a second row.
              child: Row(
                children: [
                  const _BIconBadge(
                    icon: Symbols.cloud_done,
                    color: Color(0xFF0284C7),
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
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
                          // One fixed line: a longer status must not
                          // grow the row and shift the button.
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: signedIn ? ov.success : ov.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 92,
                      maxWidth: 118,
                      minHeight: 40,
                      maxHeight: 40,
                    ),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: ov.primaryContainer,
                        foregroundColor: ov.onPrimary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterSm,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                      ),
                      onPressed: () {
                        ref.read(vaultStateProvider.notifier).triggerSyncNow();
                        ref
                            .read(appSettingsProvider.notifier)
                            .refreshLocalBackups();
                        _refreshServerBackups();
                      },
                      icon: const Icon(Symbols.sync, size: 16),
                      label: Text(
                        l10n.settingsSync2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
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
              onTap: () => _pickBackupFileAndRestore(context),
            ),
          ],
        ),

        SettingsSectionLabel(
          settings.localBackups.isEmpty && _serverBackups.isEmpty
              ? l10n.settingsBackupList
              : '${l10n.settingsBackupList} (${settings.localBackups.length + _serverBackups.length})',
        ),
        SettingsGlassGroup(
          children: [
            if (_serverBackupsLoading && _serverBackups.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterLg,
                  vertical: OvSpacing.gutterMd,
                ),
                child: Center(child: CircularProgressIndicator()),
              ),
            for (final bk in _serverBackups) _serverBackupRow(context, bk),
            if (settings.localBackups.isEmpty &&
                _serverBackups.isEmpty &&
                !_serverBackupsLoading &&
                (_serverBackupsLoaded || !signedIn))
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
              // Newest first so the "latest" badge is always row 0.
              for (final (i, bk)
                  in ([...settings.localBackups]..sort(
                        (a, b) => b.createdAtIso.compareTo(a.createdAtIso),
                      ))
                      .indexed)
                _backupRow(context, ref, bk, i),
          ],
        ),
        if (settings.localBackups.isNotEmpty || _serverBackups.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.gutterXs,
              OvSpacing.gutterSm,
              OvSpacing.gutterXs,
              0,
            ),
            child: Text(
              l10n.settingsSwipeToDelete,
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
              onTap: () => _pickBackupFileAndRestore(context),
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

  /// Server backup row: swipe-left-to-delete like local backups.
  /// Deleting calls the server API first; the row only leaves the
  /// list after the server confirms, and a failure keeps the row
  /// with an honest error instead of pretending it was deleted.
  Widget _serverBackupRow(BuildContext context, Map<String, dynamic> bk) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final uploaded = bk['uploaded']?.toString() ?? '';
    final key = bk['key']?.toString() ?? '';
    final size = (bk['size'] as num?)?.toInt() ?? 0;
    final sizeLabel = size >= 1048576
        ? '${(size / 1048576).toStringAsFixed(1)} MB'
        : '${(size / 1024).toStringAsFixed(1)} KB';
    final mode = bk['mode']?.toString() == 'client-encrypted'
        ? 'OVBK'
        : 'Cloudflare R2';
    final dateLabel = _backupDateLabel(uploaded);
    final row = Material(
      color: ov.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterLg,
          vertical: OvSpacing.gutterMd,
        ),
        child: Row(
          children: [
            const _BIconBadge(
              icon: Symbols.cloud_done,
              color: Color(0xFF0284C7),
            ),
            const SizedBox(width: OvSpacing.gutterMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dateLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
                  ),
                  Text(
                    '$mode · $sizeLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (key.isNotEmpty)
              Icon(Symbols.chevron_left, size: 20, color: ov.onSurfaceVariant),
          ],
        ),
      ),
    );
    if (key.isEmpty) return row;
    return Dismissible(
      key: ValueKey('server-backup-$key'),
      direction: DismissDirection.horizontal,
      background: _swipeRestoreBackground(context),
      secondaryBackground: _swipeDeleteBackground(context),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await _restoreServerBackup(context, bk);
          return false;
        }
        if (ref.read(appSettingsProvider).hapticsEnabled) {
          HapticFeedback.mediumImpact();
        }
        final ok = await confirmSettingsAction(
          context,
          title: l10n.settingsDeleteBackup,
          message: dateLabel.isEmpty ? mode : '$dateLabel · $mode',
          confirmLabel: l10n.settingsDelete,
        );
        if (!ok || !context.mounted) return false;
        try {
          await ref
              .read(authStateProvider.notifier)
              .api
              .deleteServerBackup(key);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.settingsBackupDeleteFailed)),
            );
          }
          return false;
        }
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l10n.settingsBackupDeleted)));
        }
        return true;
      },
      onDismissed: (_) {
        if (ref.read(appSettingsProvider).hapticsEnabled) {
          HapticFeedback.mediumImpact();
        }
        setState(() {
          _serverBackups = _serverBackups
              .where((e) => e['key']?.toString() != key)
              .toList(growable: false);
        });
        _refreshServerBackups();
      },
      child: row,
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
      direction: DismissDirection.horizontal,
      background: _swipeRestoreBackground(context),
      secondaryBackground: _swipeDeleteBackground(context),
      confirmDismiss: (direction) async {
        if (ref.read(appSettingsProvider).hapticsEnabled) {
          HapticFeedback.mediumImpact();
        }
        if (direction == DismissDirection.startToEnd) {
          await _restoreLocalBackup(context, bk);
          return false;
        }
        return confirmSettingsAction(
          context,
          title: l10n.settingsDeleteBackup,
          message: bk.fileName,
          confirmLabel: l10n.settingsDelete,
        );
      },
      onDismissed: (_) {
        if (ref.read(appSettingsProvider).hapticsEnabled) {
          HapticFeedback.mediumImpact();
        }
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

  Widget _swipeRestoreBackground(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    return Container(
      color: ov.primary,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Symbols.restore, size: 20, color: Colors.white),
          Text(
            l10n.vaultRestore,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _swipeDeleteBackground(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    return Container(
      color: ov.error,
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Symbols.delete, size: 20, color: Colors.white),
          Text(
            l10n.settingsDelete,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }

  void _showRestoreResult(
    BuildContext context,
    ({bool ok, int importedCount, String? error}) res,
  ) {
    if (!context.mounted) return;
    final l10n = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? l10n.settingsImportedItemsIntoVault(res.importedCount)
              : (res.error ?? l10n.settingsImportFailed),
        ),
      ),
    );
  }

  Future<String?> _promptBackupPassword(
    BuildContext context, {
    required String title,
    required String label,
  }) {
    return ovShowDialog<String>(
      context: context,
      builder: (_) => _BackupPasswordDialog(title: title, label: label),
    );
  }

  /// Swipe-right restore of an on-device backup: backup-password
  /// prompt is the confirmation, then the payload is decrypted and
  /// merged into the vault (and synced when signed in).
  Future<void> _restoreLocalBackup(
    BuildContext context,
    LocalBackupRecord bk,
  ) async {
    final l10n = context.l10n;
    final pw = await _promptBackupPassword(
      context,
      title: bk.fileName,
      label: l10n.settingsBackupPassword,
    );
    if (pw == null || !context.mounted) return;
    final res = await ref
        .read(vaultStateProvider.notifier)
        .importBackupBytes(Uint8List.fromList(utf8.encode(bk.payload)), pw);
    if (context.mounted) _showRestoreResult(context, res);
  }

  /// Swipe-right restore of a server backup: master-password prompt
  /// (step-up download), then decrypt + merge locally.
  Future<void> _restoreServerBackup(
    BuildContext context,
    Map<String, dynamic> bk,
  ) async {
    final l10n = context.l10n;
    final key = bk['key']?.toString() ?? '';
    if (key.isEmpty) return;
    final pw = await _promptBackupPassword(
      context,
      title: l10n.settingsVerifyMasterPassword,
      label: l10n.masterPassword,
    );
    if (pw == null || !context.mounted) return;
    try {
      final bytes = await ref
          .read(authStateProvider.notifier)
          .downloadServerBackup(key, pw);
      if (!context.mounted) return;
      if (bytes == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.settingsIncorrectMasterPassword)),
        );
        return;
      }
      final parts = key.split('/');
      final res = await ref
          .read(vaultStateProvider.notifier)
          .importBackupBytes(
            bytes,
            '',
            ovbkUserId: parts.length > 2 ? parts[1] : null,
          );
      if (context.mounted) _showRestoreResult(context, res);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  /// File-picker restore: choose a `.ovbk` / `.json` backup file,
  /// then a compact backup-password prompt. No paste-JSON anymore.
  Future<void> _pickBackupFileAndRestore(BuildContext context) async {
    final l10n = context.l10n;
    const typeGroup = XTypeGroup(
      label: 'OpenVault backup',
      extensions: ['ovbk', 'json'],
      mimeTypes: ['application/octet-stream', 'application/json', 'text/plain'],
    );
    final file = await openFile(acceptedTypeGroups: const [typeGroup]);
    if (file == null || !context.mounted) return;
    final name = file.name;
    final lower = name.toLowerCase();
    if (!lower.endsWith('.ovbk') && !lower.endsWith('.json')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.settingsImportFailed} ($name)')),
      );
      return;
    }
    final bytes = await file.readAsBytes();
    if (!context.mounted) return;
    final pw = await _promptBackupPassword(
      context,
      title: name,
      label: l10n.settingsBackupPassword,
    );
    if (pw == null || !context.mounted) return;
    final res = await ref
        .read(vaultStateProvider.notifier)
        .importBackupBytes(bytes, pw);
    if (context.mounted) _showRestoreResult(context, res);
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
    return OvPopupDialog(
      icon: Symbols.lock,
      title: l10n.settingsVerifyMasterPassword,
      actions: [
        OvPopupAction.secondary(
          label: l10n.vaultCancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        OvPopupAction.primary(
          label: l10n.settingsVerify,
          busy: _busy,
          onPressed: _busy ? null : _verify,
        ),
      ],
      child: TextField(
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
      await ref.read(appSettingsProvider.notifier).addLocalBackup(payload);
      if (!mounted) return;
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
    return OvPopupDialog(
      icon: Symbols.encrypted,
      title: l10n.settingsCreateEncryptedBackup,
      actions: [
        OvPopupAction.secondary(
          label: l10n.vaultCancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        OvPopupAction.primary(
          label: l10n.settingsExportOVBK,
          busy: _busy,
          onPressed: _busy ? null : _export,
        ),
      ],
      child: TextField(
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
    );
  }
}

/// Compact password prompt for backup restore (file picker, local
/// swipe-restore, server swipe-restore). Returns the typed password,
/// or null when cancelled. Validation happens in the restore path so
/// plaintext `.json` / binary OVBK files may submit an empty field.
class _BackupPasswordDialog extends StatefulWidget {
  const _BackupPasswordDialog({required this.title, required this.label});

  final String title;
  final String label;

  @override
  State<_BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<_BackupPasswordDialog> {
  final _pwCtrl = TextEditingController();

  @override
  void dispose() {
    _pwCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return OvPopupDialog(
      icon: Symbols.encrypted,
      title: widget.title,
      actions: [
        OvPopupAction.secondary(
          label: l10n.vaultCancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        OvPopupAction.primary(
          label: l10n.vaultRestore,
          onPressed: () => Navigator.of(context).pop(_pwCtrl.text),
        ),
      ],
      child: TextField(
        controller: _pwCtrl,
        obscureText: true,
        autofocus: true,
        onSubmitted: (v) => Navigator.of(context).pop(v),
        decoration: ovSettingsInputDecoration(context, labelText: widget.label),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 9 — Advanced (`Cài Đặt · Nâng Cao`, Stitch 009)
// ---------------------------------------------------------------------------

class SettingsAdvancedScreen extends ConsumerStatefulWidget {
  const SettingsAdvancedScreen({super.key});

  @override
  ConsumerState<SettingsAdvancedScreen> createState() =>
      _SettingsAdvancedScreenState();
}

class _SettingsAdvancedScreenState
    extends ConsumerState<SettingsAdvancedScreen> {
  bool _clearingCache = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(vaultPlusStateProvider.notifier).refreshDocumentCacheUsage();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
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
                        ValueListenableBuilder<VaultPlusCacheUsage>(
                          valueListenable: ref
                              .read(vaultPlusStateProvider.notifier)
                              .cacheUsageListenable,
                          builder: (context, usage, _) {
                            final vietnamese =
                                Localizations.localeOf(context).languageCode ==
                                'vi';
                            final total = formatVaultPlusCacheBytes(
                              usage.totalBytes,
                              vietnamese: vietnamese,
                            );
                            final pinned = formatVaultPlusCacheBytes(
                              usage.pinnedBytes,
                              vietnamese: vietnamese,
                            );
                            return Text(
                              usage.pinnedBytes > 0
                                  ? (vietnamese
                                        ? '$total · Ngoại tuyến $pinned'
                                        : '$total · Offline $pinned')
                                  : total,
                              style: textTheme.bodyMedium?.copyWith(
                                color: ov.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            );
                          },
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
                    onPressed: _clearingCache
                        ? null
                        : () async {
                            setState(() => _clearingCache = true);
                            PaintingBinding.instance.imageCache.clear();
                            PaintingBinding.instance.imageCache
                                .clearLiveImages();
                            ref
                                .read(vaultStateProvider.notifier)
                                .clearRecentSearches();
                            await ref
                                .read(vaultPlusStateProvider.notifier)
                                .clearTemporaryDocumentCache();
                            if (!context.mounted) return;
                            setState(() => _clearingCache = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(l10n.settingsCacheCleared),
                              ),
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
    final l10n = context.l10n;
    ovShowDialog<void>(
      context: context,
      builder: (ctx) => OvPopupDialog(
        icon: Symbols.info,
        title: title,
        message: body,
        actions: [
          OvPopupAction.primary(
            label: l10n.settingsClose,
            onPressed: () => Navigator.of(ctx).pop(),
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
              Image.asset(
                'assets/images/openvault_logo.png',
                width: 72,
                height: 72,
                fit: BoxFit.contain,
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
                  fontSize: 12,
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
              icon: Symbols.favorite,
              iconColor: const Color(0xFFE11D48),
              title: l10n.settingsMadeWithLoveByBryantBui,
            ),
            _CNavRow(
              icon: Symbols.support_agent,
              iconColor: const Color(0xFF0284C7),
              title: l10n.settingsContactSupport,
              subtitle: 'GitHub Issues',
              trailing: Icon(
                Symbols.open_in_new,
                size: 20,
                color: ov.onSurfaceVariant,
              ),
              onTap: () => _launchHttps(
                'https://github.com/bryant-bui/OpenVault/issues',
              ),
            ),
            _CNavRow(
              icon: Symbols.code,
              iconColor: const Color(0xFF4F46E5),
              title: l10n.settingsSourceCode,
              subtitle: 'github.com/bryant-bui/OpenVault',
              trailing: Icon(
                Symbols.open_in_new,
                size: 20,
                color: ov.onSurfaceVariant,
              ),
              onTap: () =>
                  _launchHttps('https://github.com/bryant-bui/OpenVault'),
            ),
            _CNavRow(
              icon: Symbols.coffee,
              iconColor: const Color(0xFFD97706),
              title: l10n.settingsBuyMeCoffee,
              subtitle: 'ko-fi.com/bryantbui',
              trailing: Icon(
                Symbols.open_in_new,
                size: 20,
                color: ov.onSurfaceVariant,
              ),
              onTap: () => _launchHttps('https://ko-fi.com/bryantbui'),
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
              onTap: () => context.push('/welcome-tour'),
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
