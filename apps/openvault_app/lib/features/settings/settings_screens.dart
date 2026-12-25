import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/api_client.dart';
import '../../core/platform/native_android_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/account_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../items/item_shared_widgets.dart';
// Account (Stitch 004) and Reminders (Stitch 099) live in this file
// (Cluster A); the older copies in settings_subscreens.dart were
// deleted by Cluster C.
import 'settings_subscreens.dart';
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/ov_popup_dialog.dart';
import '../../core/widgets/ov_icon.dart';

const String kOpenVaultAppVersion = String.fromEnvironment(
  'OPENVAULT_VERSION_NAME',
  defaultValue: '0.0.5',
);
const String kOpenVaultBuildNumber = String.fromEnvironment(
  'OPENVAULT_BUILD_NUMBER',
  defaultValue: 'dev',
);

/// Legacy per-row hues, kept only as call-site data: the row
/// widgets render every decorative chip neutral grey/white
/// (Bùi 2026-12-21); only error-semantic rows keep their colour.
abstract final class OvStitchIcon {
  static const emeraldBg = Color(0x2610B981);
  static const emeraldFg = Color(0xFF059669);
  static const tealBg = Color(0x2614B8A6);
  static const tealFg = Color(0xFF0D9488);
  static const violetBg = Color(0x268B5CF6);
  static const violetFg = Color(0xFF7C3AED);
  static const amberBg = Color(0x26F59E0B);
  static const amberFg = Color(0xFFD97706);
  static const indigoBg = Color(0x266366F1);
  static const indigoFg = Color(0xFF4F46E5);
  static const skyBg = Color(0x260EA5E9);
  static const skyFg = Color(0xFF0284C7);
  static const slateBg = Color(0x2664748B);
  static const slateFg = Color(0xFF334155);
}

enum SettingsSection {
  account,
  security,
  privacy,
  general,
  autofill,
  reminders,
  backup,
  advanced,
  about,
}

SettingsSection resolveSettingsSection(String raw) {
  return switch (raw) {
    'account' || 'devices' || 'recovery' => SettingsSection.account,
    'security' => SettingsSection.security,
    'privacy' => SettingsSection.privacy,
    'general' => SettingsSection.general,
    'autofill' => SettingsSection.autofill,
    'reminders' => SettingsSection.reminders,
    'backup' || 'sync' => SettingsSection.backup,
    'advanced' => SettingsSection.advanced,
    'about' => SettingsSection.about,
    _ => SettingsSection.general,
  };
}

String settingsAccountDisplayName(AuthState auth, AppLocalizations l10n) {
  final dn = auth.displayName.trim();
  if (dn.isNotEmpty) return dn;
  final em = auth.email.trim();
  if (em.isNotEmpty) return em.split('@').first;
  return l10n.settingsNotSignedIn;
}

Future<bool> confirmSettingsAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = true,
}) async {
  final l10n = context.l10n;
  final confirmed = await ovShowDialog<bool>(
    context: context,
    builder: (ctx) => OvPopupDialog(
      icon: destructive ? Symbols.warning : Symbols.info,
      tone: destructive ? OvPopupTone.destructive : OvPopupTone.primary,
      title: title,
      message: message,
      actions: [
        OvPopupAction.secondary(
          label: l10n.vaultCancel,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
        destructive
            ? OvPopupAction.destructive(
                label: confirmLabel,
                onPressed: () => Navigator.of(ctx).pop(true),
              )
            : OvPopupAction.primary(
                label: confirmLabel,
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
      ],
    ),
  );
  return confirmed == true;
}

/// White rounded input for settings dialogs/sheets. Inside the grey
/// inner sheet card this stays clearly separated in Light Mode and
/// uses the raised dark surface in Dark Mode; no boxy outline.
InputDecoration ovSettingsInputDecoration(
  BuildContext context, {
  String? labelText,
  String? hintText,
  String? errorText,
  bool whiteFill = false,
}) {
  final ov = context.ov;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(OvRadius.lg),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    errorText: errorText,
    filled: true,
    fillColor: whiteFill ? ov.surfaceContainerLowest : ov.surfaceContainerLow,
    border: border,
    enabledBorder: border,
    focusedBorder: border,
    isDense: false,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: OvSpacing.gutterLg,
      vertical: OvSpacing.gutterLg,
    ),
    suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
  );
}

/// Stitch ov-switch: 44x24 royal pill, 20px thumb (not stock Material).
class OvSettingsSwitch extends StatelessWidget {
  const OvSettingsSwitch({super.key, required this.value, this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Semantics(
      toggled: value,
      button: onChanged != null,
      child: OvPressable(
        enabled: onChanged != null,
        pressedScale: 0.92,
        child: GestureDetector(
          onTap: onChanged == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onChanged!(!value);
                },
          child: AnimatedContainer(
            duration: OvMotion.stateChange,
            curve: OvMotion.stateChangeCurve,
            width: 44,
            height: 24,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value ? ov.primaryContainer : ov.outlineVariant,
              borderRadius: BorderRadius.circular(OvRadius.full),
            ),
            child: AnimatedAlign(
              duration: OvMotion.stateChange,
              curve: OvMotion.stateChangeCurve,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Staggered fade/slide entrance for settings sections (Stitch motion).
class _OvEntrance extends StatefulWidget {
  const _OvEntrance({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_OvEntrance> createState() => _OvEntranceState();
}

class _OvEntranceState extends State<_OvEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 440),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _ctrl,
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    final delayMs = widget.index * 45 > 270 ? 270 : widget.index * 45;
    final delay = Duration(milliseconds: delayMs);
    Future<void>.delayed(delay, () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return FadeTransition(
      opacity: _fade,
      child: AnimatedBuilder(
        animation: _fade,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 14 * (1 - _fade.value)),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

class SettingsPageScaffold extends ConsumerWidget {
  const SettingsPageScaffold({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
    this.isClose = false,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;
  final bool isClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterSm,
                ),
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: isClose ? Symbols.close : Symbols.arrow_back,
                      iconSize: 20,
                      onTap: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/home');
                        }
                      },
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        style: textTheme.headlineMedium?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: OvSpacing.gutterSm),
                      trailing!,
                    ],
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    OvSpacing.gutterSm,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    for (var i = 0; i < children.length; i++)
                      _OvEntrance(index: i, child: children[i]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsSectionLabel extends StatelessWidget {
  const SettingsSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.gutterXs,
        OvSpacing.gutterMd,
        OvSpacing.gutterXs,
        OvSpacing.gutterSm,
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: ov.onSurfaceVariant),
      ),
    );
  }
}

/// Flat white Stitch card: solid white fill, no grey outline border,
/// no gradient; rows separated by internal hairline dividers only.
class SettingsGlassGroup extends StatelessWidget {
  const SettingsGlassGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Container(
      // Flat white: no outline border, no gradient, no drop shadow.
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(OvRadius.xl),
        child: Material(
          color: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: OvSpacing.gutterLg,
                    endIndent: OvSpacing.gutterLg,
                    color: ov.outlineVariant.withValues(alpha: 0.35),
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsNavRow extends StatelessWidget {
  const SettingsNavRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.badge,
    this.iconBg,
    this.iconColor,
    this.titleColor,
    this.badgeColor,
    this.badgePill = true,
    this.chevronIcon = Symbols.chevron_right,
    this.bareIcon = false,
    this.chipSize = 40,
    this.showChevron = true,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? badge;
  final Color? iconBg;
  final Color? iconColor;
  final Color? titleColor;
  final Color? badgeColor;
  final bool badgePill;
  final IconData chevronIcon;

  /// Stitch 004 security rows: coloured glyph only, no tinted chip.
  final bool bareIcon;
  final double chipSize;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvPressable(
      pressedScale: 0.99,
      child: InkWell(
        onTap: onTap,
        hoverColor: ov.primary.withValues(alpha: 0.05),
        splashColor: ov.primary.withValues(alpha: 0.08),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterLg,
              vertical: OvSpacing.gutterMd,
            ),
            child: Row(
              children: [
                if (bareIcon)
                  SizedBox(
                    width: chipSize,
                    child: OvIcon(
                      icon,
                      size: 20,
                      color: iconColor == ov.error
                          ? ov.error
                          : ov.onSurfaceVariant,
                    ),
                  )
                else
                  Container(
                    width: chipSize,
                    height: chipSize,
                    decoration: BoxDecoration(
                      color: iconColor == ov.error
                          ? (iconBg ?? ov.errorContainer)
                          : ov.iconChipBg,
                      borderRadius: BorderRadius.circular(OvRadius.lg),
                    ),
                    alignment: Alignment.center,
                    child: OvIcon(
                      icon,
                      size: 20,
                      color: iconColor == ov.error ? ov.error : ov.iconChipFg,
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
                        style: textTheme.titleMedium?.copyWith(
                          color: titleColor ?? ov.onSurface,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (badge != null && badge!.isNotEmpty) ...[
                  const SizedBox(width: OvSpacing.gutterSm),
                  Flexible(
                    flex: 0,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 132),
                      child: Container(
                        padding: badgePill
                            ? const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterSm,
                                vertical: 3,
                              )
                            : EdgeInsets.zero,
                        decoration: BoxDecoration(
                          color: badgePill
                              ? ov.surfaceContainerLow
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                        child: Text(
                          badge!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              (badgePill
                                      ? textTheme.labelSmall
                                      : textTheme.labelLarge)
                                  ?.copyWith(
                                    color: badgeColor ?? ov.onSurfaceVariant,
                                  ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (showChevron) ...[
                  const SizedBox(width: OvSpacing.gutterXs),
                  OvIcon(chevronIcon, size: 20, color: ov.onSurfaceVariant),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.iconBg,
    this.iconColor,
    this.chipSize = 40,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? iconBg;
  final Color? iconColor;
  final double chipSize;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvPressable(
      pressedScale: 0.99,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        hoverColor: ov.primary.withValues(alpha: 0.05),
        splashColor: ov.primary.withValues(alpha: 0.08),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterLg,
              vertical: OvSpacing.gutterSm,
            ),
            child: Row(
              children: [
                Container(
                  width: chipSize,
                  height: chipSize,
                  decoration: BoxDecoration(
                    color: iconColor == ov.error
                        ? (iconBg ?? ov.errorContainer)
                        : ov.iconChipBg,
                    borderRadius: BorderRadius.circular(OvRadius.lg),
                  ),
                  alignment: Alignment.center,
                  child: OvIcon(
                    icon,
                    size: 20,
                    color: iconColor == ov.error ? ov.error : ov.iconChipFg,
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
                        style: textTheme.titleMedium?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                OvSettingsSwitch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsExpandablePicker<T> extends StatefulWidget {
  const SettingsExpandablePicker({
    super.key,
    required this.icon,
    required this.title,
    required this.selectedValue,
    required this.options,
    required this.onSelected,
    this.subtitle,
    this.iconBg,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? iconBg;
  final Color? iconColor;
  final T selectedValue;
  final List<({T value, String label})> options;
  final ValueChanged<T> onSelected;

  @override
  State<SettingsExpandablePicker<T>> createState() =>
      _SettingsExpandablePickerState<T>();
}

class _SettingsExpandablePickerState<T>
    extends State<SettingsExpandablePicker<T>> {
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          hoverColor: ov.primary.withValues(alpha: 0.05),
          splashColor: ov.primary.withValues(alpha: 0.08),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterMd,
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: ov.iconChipBg,
                      borderRadius: BorderRadius.circular(OvRadius.lg),
                    ),
                    alignment: Alignment.center,
                    child: OvIcon(widget.icon, size: 20, color: ov.iconChipFg),
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          style: textTheme.titleMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                        if (widget.subtitle != null &&
                            widget.subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Flexible(
                    flex: 0,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 132),
                      child: Text(
                        currentLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelMedium?.copyWith(
                          color: ov.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  OvIcon(
                    _expanded ? Symbols.expand_less : Symbols.expand_more,
                    size: 20,
                    color: ov.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: OvMotion.stateChange,
          curve: OvMotion.stateChangeCurve,
          alignment: Alignment.topCenter,
          child: _expanded
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Divider(
                      height: 1,
                      color: ov.outlineVariant.withValues(alpha: 0.35),
                    ),
                    for (final (index, opt) in widget.options.indexed) ...[
                      if (index > 0)
                        Divider(
                          height: 1,
                          indent: 68,
                          color: ov.outlineVariant.withValues(alpha: 0.35),
                        ),
                      InkWell(
                        hoverColor: ov.primary.withValues(alpha: 0.05),
                        splashColor: ov.primary.withValues(alpha: 0.08),
                        onTap: () {
                          widget.onSelected(opt.value);
                          setState(() => _expanded = false);
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            68,
                            OvSpacing.gutterSm,
                            OvSpacing.gutterLg,
                            OvSpacing.gutterSm,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  opt.label,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: opt.value == widget.selectedValue
                                        ? ov.primary
                                        : ov.onSurface,
                                    fontWeight:
                                        opt.value == widget.selectedValue
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (opt.value == widget.selectedValue)
                                OvIcon(
                                  Symbols.check,
                                  size: 18,
                                  color: ov.primary,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// Screen 1 of Group 8 — Stitch `Cài Đặt — Liquid Glass (Light)`.
class SettingsHubScreen extends ConsumerWidget {
  const SettingsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final auth = ref.watch(authStateProvider);
    final displayName = settingsAccountDisplayName(auth, l10n);
    final signedIn = auth.email.trim().isNotEmpty;
    final emailSubtitle = signedIn
        ? auth.email.trim()
        : (l10n.settingsSignInToSyncYourVault);

    return SettingsPageScaffold(
      title: l10n.settingsTitle,
      isClose: true,
      children: [
        // Profile hero -> Account & Devices (Stitch 003; no fake Pro badge)
        SettingsGlassGroup(
          children: [
            InkWell(
              onTap: () => context.push('/settings/account'),
              hoverColor: ov.primary.withValues(alpha: 0.05),
              splashColor: ov.primary.withValues(alpha: 0.08),
              child: Padding(
                padding: const EdgeInsets.all(OvSpacing.gutterLg),
                child: Row(
                  children: [
                    if (signedIn)
                      AccountAvatar(
                        email: auth.email,
                        displayName: displayName,
                        avatarBase64: auth.avatarBase64,
                        size: 52,
                      )
                    else
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: ov.onSurface,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: OvIcon(
                          Symbols.shield_lock,
                          size: 24,
                          color: ov.onPrimary,
                        ),
                      ),
                    const SizedBox(width: OvSpacing.gutterMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(color: ov.onSurface),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            emailSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    OvIcon(
                      Symbols.chevron_right,
                      size: 20,
                      color: ov.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsAccountSecurity),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.tune,
              iconBg: OvStitchIcon.indigoBg,
              iconColor: OvStitchIcon.indigoFg,
              title: l10n.settingsGeneral,
              onTap: () => context.push('/settings/general'),
            ),
            SettingsNavRow(
              icon: Symbols.lock,
              iconBg: OvStitchIcon.emeraldBg,
              iconColor: OvStitchIcon.emeraldFg,
              title: l10n.settingsSecurity2,
              onTap: () => context.push('/settings/security'),
            ),
            SettingsNavRow(
              icon: Symbols.notifications_active,
              iconBg: OvStitchIcon.amberBg,
              iconColor: OvStitchIcon.amberFg,
              title: l10n.settingsRemindersNotifications,
              onTap: () => context.push('/settings/reminders'),
            ),
            SettingsNavRow(
              icon: Symbols.auto_fix_high,
              iconBg: OvStitchIcon.violetBg,
              iconColor: OvStitchIcon.violetFg,
              title: l10n.settingsAutofillPasskey,
              onTap: () => context.push('/settings/autofill'),
            ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsDataSystem),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.verified_user,
              iconBg: OvStitchIcon.tealBg,
              iconColor: OvStitchIcon.tealFg,
              title: l10n.settingsPrivacy,
              onTap: () => context.push('/settings/privacy'),
            ),
            SettingsNavRow(
              icon: Symbols.cloud_upload,
              iconBg: OvStitchIcon.skyBg,
              iconColor: OvStitchIcon.skyFg,
              title: l10n.settingsBackupImportExport,
              onTap: () => context.push('/settings/backup'),
            ),
            SettingsNavRow(
              icon: Symbols.display_settings,
              iconBg: OvStitchIcon.slateBg,
              iconColor: OvStitchIcon.slateFg,
              title: l10n.settingsAdvanced,
              onTap: () => context.push('/settings/advanced'),
            ),
            SettingsNavRow(
              icon: Symbols.info,
              // Stitch 003: secondary-container/65 chip, primary glyph.
              iconBg: ov.secondaryContainer.withValues(alpha: 0.65),
              iconColor: ov.primary,
              title: l10n.settingsAbout2,
              onTap: () => context.push('/settings/about'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Stitch 004/011 hero banner: solid royal-blue (gradient dropped per
/// flat design rule), rounded bottom, translucent circle buttons.
class _SettingsHeroScaffold extends ConsumerWidget {
  const _SettingsHeroScaffold({
    required this.title,
    required this.hero,
    required this.children,
    this.trailing,
    this.centerTitle = false,
  });

  final String title;
  final Widget hero;
  final List<Widget> children;
  final Widget? trailing;
  final bool centerTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              decoration: BoxDecoration(
                color: ov.primaryContainer,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(OvRadius.xl),
                ),
              ),
              padding: EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                MediaQuery.paddingOf(context).top + OvSpacing.gutterMd,
                OvSpacing.pageMargin,
                OvSpacing.gutterLg,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      _HeroCircleButton(
                        icon: Symbols.arrow_back,
                        onTap: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/settings');
                          }
                        },
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: centerTitle
                              ? TextAlign.center
                              : TextAlign.start,
                          style:
                              (centerTitle
                                      ? textTheme.labelLarge
                                      : textTheme.headlineMedium)
                                  ?.copyWith(color: ov.onPrimary),
                        ),
                      ),
                      if (trailing != null)
                        trailing!
                      else if (centerTitle)
                        const SizedBox(width: 40),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  hero,
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterSm,
                OvSpacing.pageMargin,
                OvSpacing.gutterXl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < children.length; i++)
                    _OvEntrance(index: i, child: children[i]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCircleButton extends StatelessWidget {
  const _HeroCircleButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Material(
      color: ov.surfaceContainerLowest.withValues(alpha: 0.2),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: OvIcon(icon, size: 20, color: ov.onPrimary),
        ),
      ),
    );
  }
}

/// Basic-info row like item Detail: muted label above, value
/// left-aligned below. No copy icon; long-press copies.
class _AccountInfoRow extends ConsumerWidget {
  const _AccountInfoRow({
    required this.label,
    required this.value,
    this.onTap,
    this.copyValue,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final String? copyValue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final canCopy = copyValue != null && copyValue!.isNotEmpty;
    return InkWell(
      onTap: onTap,
      onLongPress: canCopy
          ? () async {
              await ref
                  .read(clipboardCountdownProvider.notifier)
                  .copySensitive(label: label, value: copyValue!);
              ovHapticSelection();
            }
          : null,
      hoverColor: ov.primary.withValues(alpha: 0.05),
      splashColor: ov.primary.withValues(alpha: 0.08),
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterMd,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.start,
                style: textTheme.labelSmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.start,
                style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stitch 004 — Account, recovery key & devices (Cluster A)
// ---------------------------------------------------------------------------

class SettingsAccountScreen extends ConsumerStatefulWidget {
  const SettingsAccountScreen({super.key});

  @override
  ConsumerState<SettingsAccountScreen> createState() =>
      _SettingsAccountScreenState();
}

class _SettingsAccountScreenState extends ConsumerState<SettingsAccountScreen> {
  @override
  void initState() {
    super.initState();
    // Load the device count as soon as Account opens; the user
    // should not have to open the Devices sheet first.
    Future.microtask(
      () => ref
          .read(vaultStateProvider.notifier)
          .refreshDevices(reportStatus: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    final auth = ref.watch(authStateProvider);
    final vault = ref.watch(vaultStateProvider);
    final textTheme = Theme.of(context).textTheme;

    final displayName = settingsAccountDisplayName(auth, l10n);
    final emailText = auth.email.trim().isNotEmpty ? auth.email.trim() : '—';
    final hasKey =
        auth.recoveryKitCode != null && auth.recoveryKitCode!.trim().isNotEmpty;

    return _SettingsHeroScaffold(
      title: l10n.settingsAccount,
      centerTitle: true,
      trailing: _HeroCircleButton(
        icon: Symbols.edit,
        onTap: () => _openEditNameDialog(context, ref, auth.displayName),
      ),
      // Stitch 004 hero: centred 96px avatar, name, email, sync pill,
      // 3-metric strip. No fake Pro badge; real sync status only.
      hero: Column(
        children: [
          Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLowest.withValues(alpha: 0.3),
                  shape: BoxShape.circle,
                ),
                child: AccountAvatar(
                  email: auth.email,
                  displayName: displayName,
                  avatarBase64: auth.avatarBase64,
                  size: 96,
                ),
              ),
              Positioned(
                right: 2,
                bottom: 2,
                child: Material(
                  color: ov.surfaceContainerLowest,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    // Avatar picker is not wired in this file yet;
                    // opens the existing profile edit dialog.
                    onTap: () =>
                        _openEditNameDialog(context, ref, auth.displayName),
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: OvIcon(
                        Symbols.photo_camera,
                        size: 18,
                        color: ov.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Text(
            displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: textTheme.headlineLarge?.copyWith(color: ov.onPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            emailText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: ov.onPrimary.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Material(
            color: ov.surfaceContainerLowest.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(OvRadius.full),
            child: InkWell(
              borderRadius: BorderRadius.circular(OvRadius.full),
              onTap: () => context.push('/settings/backup'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterLg,
                  vertical: OvSpacing.gutterXs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: ov.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Flexible(
                      child: Text(
                        vault.syncStatus,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    OvIcon(Symbols.sync, size: 18, color: ov.primary),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterLg),
          Container(
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(OvRadius.md),
            ),
            padding: const EdgeInsets.symmetric(vertical: OvSpacing.gutterSm),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  _AccountStatTile(
                    value: '${vault.activeItems.length}',
                    label: l10n.settingsSavedItems,
                    valueColor: ov.primary,
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: ov.outlineVariant.withValues(alpha: 0.4),
                  ),
                  _AccountStatTile(
                    value: 'Argon2id',
                    label: '64 MiB',
                    valueColor: ov.onSurface,
                    mono: true,
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: ov.outlineVariant.withValues(alpha: 0.4),
                  ),
                  _AccountStatTile(
                    value: '${vault.devices.length}',
                    label: l10n.settingsDevices2,
                    valueColor: ov.success,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      children: [
        SettingsSectionLabel(l10n.settingsBasicInfo),
        SettingsGlassGroup(
          children: [
            _AccountInfoRow(
              label: l10n.settingsDisplayName,
              value: displayName,
              onTap: () => _openEditNameDialog(context, ref, auth.displayName),
            ),
            _AccountInfoRow(
              label: l10n.settingsUsername,
              value: auth.username.trim().isNotEmpty
                  ? auth.username.trim()
                  : l10n.settingsNotSet,
              copyValue: auth.username.trim(),
              onTap: () => _openEditUsernameDialog(context, ref, auth.username),
            ),
            _AccountInfoRow(
              label: 'Email',
              value: emailText,
              copyValue: auth.email.trim(),
            ),
            _AccountInfoRow(
              label: l10n.settingsSyncServer,
              value: auth.serverUrl.isNotEmpty ? auth.serverUrl : '—',
              copyValue: auth.serverUrl,
            ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsSecurityKeys),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.key,
              bareIcon: true,
              chipSize: 20,
              iconColor: OvStitchIcon.amberFg,
              title: l10n.settingsChangeMasterPassword,
              badge: 'Argon2id',
              badgeColor: ov.success,
              onTap: () => ovShowModalBottomSheet<void>(
                context: context,
                title: l10n.settingsChangeMasterPassword,
                isScrollControlled: true,
                // Flush to the edges (theme sheet shape/width);
                // useSafeArea would lift it off the bottom edge.
                useSafeArea: false,
                builder: (_) => const _ChangeMasterPasswordSheet(),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.verified_user,
              bareIcon: true,
              chipSize: 20,
              iconColor: OvStitchIcon.emeraldFg,
              title: l10n.settingsRecoveryKey,
              badge: hasKey ? (l10n.settings256Bit) : (l10n.settingsNotSet),
              badgeColor: hasKey ? ov.success : ov.error,
              onTap: () => ovShowModalBottomSheet<void>(
                context: context,
                title: l10n.settingsRecoveryKey,
                isScrollControlled: true,
                useSafeArea: false,
                builder: (_) => const _RecoveryKeySheet(),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.devices,
              bareIcon: true,
              chipSize: 20,
              iconColor: OvStitchIcon.skyFg,
              title: l10n.settingsSignedInDevices2,
              badge: l10n.settingsDeviceCount(vault.devices.length),
              badgeColor: ov.success,
              onTap: () => ovShowModalBottomSheet<void>(
                context: context,
                title: l10n.settingsSignedInDevices,
                titleSingleLine: true,
                isScrollControlled: true,
                useSafeArea: false,
                builder: (_) => const _DevicesSheet(),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.enhanced_encryption,
              bareIcon: true,
              chipSize: 20,
              iconColor: OvStitchIcon.indigoFg,
              title: l10n.settingsEndToEndEncryption,
              badge: 'Zero-Knowledge',
              showChevron: false,
            ),
          ],
        ),

        const SizedBox(height: OvSpacing.gutterLg),
        // Stitch 004: lock / sign-out as a 2-column button pair.
        Row(
          children: [
            Expanded(
              child: _AccountActionButton(
                icon: Symbols.lock,
                label: l10n.quickLock,
                background: ov.surfaceContainerLowest,
                foreground: ov.onSurface,
                iconColor: ov.primary,
                onTap: () {
                  ref.read(authStateProvider.notifier).lockVault();
                  context.go('/auth/unlock');
                },
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: _AccountActionButton(
                icon: Symbols.logout,
                label: l10n.settingsSignOut,
                background: ov.errorContainer.withValues(alpha: 0.8),
                foreground: ov.error,
                iconColor: ov.error,
                onTap: () async {
                  final pendingVaultPlus = ref
                      .read(vaultPlusStateProvider)
                      .pendingMetadataSync;
                  final ok = await confirmSettingsAction(
                    context,
                    title: l10n.settingsSignOut2,
                    message: pendingVaultPlus
                        ? '${l10n.settingsInMemoryDecryptionKeysWillBeWipedYou}\n\n${l10n.localeName.startsWith('vi') ? 'Vault+ còn thay đổi chưa đồng bộ. Chúng vẫn được giữ mã hoá trên máy này và sẽ đồng bộ khi bạn đăng nhập lại đúng tài khoản.' : 'Vault+ has changes waiting to sync. They stay encrypted on this device and will sync when you sign back into the same account.'}'
                        : l10n.settingsInMemoryDecryptionKeysWillBeWipedYou,
                    confirmLabel: l10n.settingsSignOut,
                  );
                  if (!ok || !context.mounted) return;
                  await ref.read(authStateProvider.notifier).signOut();
                  if (context.mounted) {
                    context.go('/auth/login');
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _openEditNameDialog(
    BuildContext context,
    WidgetRef ref,
    String initial,
  ) async {
    final l10n = context.l10n;
    final result = await ovShowDialog<String>(
      context: context,
      builder: (_) => _SingleFieldDialog(
        title: l10n.settingsEditDisplayName,
        label: l10n.settingsDisplayName,
        initialValue: initial,
        confirmLabel: l10n.vaultSaveItem,
        cancelLabel: l10n.vaultCancel,
      ),
    );
    if (result != null) {
      await ref.read(authStateProvider.notifier).setDisplayName(result);
    }
  }

  Future<void> _openEditUsernameDialog(
    BuildContext context,
    WidgetRef ref,
    String initial,
  ) async {
    final l10n = context.l10n;
    final result = await ovShowDialog<String>(
      context: context,
      builder: (_) => _SingleFieldDialog(
        title: l10n.settingsEditUsername,
        label: l10n.settingsUsername,
        initialValue: initial,
        confirmLabel: l10n.vaultSaveItem,
        cancelLabel: l10n.vaultCancel,
      ),
    );
    if (result != null) {
      await ref.read(authStateProvider.notifier).setUsername(result);
    }
  }
}

class _AccountActionButton extends StatelessWidget {
  const _AccountActionButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      child: InkWell(
        borderRadius: BorderRadius.circular(OvRadius.xl),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterMd,
            vertical: OvSpacing.gutterMd,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OvIcon(icon, size: 20, color: iconColor),
              const SizedBox(width: OvSpacing.gutterSm),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountStatTile extends StatelessWidget {
  const _AccountStatTile({
    required this.value,
    required this.label,
    required this.valueColor,
    this.mono = false,
  });

  final String value;
  final String label;
  final Color valueColor;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mono
                  ? OpenVaultTheme.monoStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: valueColor,
                    )
                  : textTheme.titleMedium?.copyWith(color: valueColor),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _SingleFieldDialog extends StatefulWidget {
  const _SingleFieldDialog({
    required this.title,
    required this.label,
    required this.initialValue,
    required this.confirmLabel,
    required this.cancelLabel,
  });

  final String title;
  final String label;
  final String initialValue;
  final String confirmLabel;
  final String cancelLabel;

  @override
  State<_SingleFieldDialog> createState() => _SingleFieldDialogState();
}

class _SingleFieldDialogState extends State<_SingleFieldDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return OvPopupDialog(
      icon: Symbols.edit,
      title: widget.title,
      actions: [
        OvPopupAction.secondary(
          label: widget.cancelLabel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        OvPopupAction.primary(
          label: widget.confirmLabel,
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
        ),
      ],
      child: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: ovSettingsInputDecoration(context, labelText: widget.label),
      ),
    );
  }
}

class _ChangeMasterPasswordSheet extends ConsumerStatefulWidget {
  const _ChangeMasterPasswordSheet();

  @override
  ConsumerState<_ChangeMasterPasswordSheet> createState() =>
      _ChangeMasterPasswordSheetState();
}

class _ChangeMasterPasswordSheetState
    extends ConsumerState<_ChangeMasterPasswordSheet> {
  final _curCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _showCurrent = false;
  bool _showNew = false;
  bool _showConfirm = false;

  @override
  void dispose() {
    _curCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    if (_newCtrl.text.length < 8) {
      setState(() {
        _error = l10n.settingsNewPasswordMustBeAtLeast8Characters;
      });
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() {
        _error = l10n.settingsConfirmationPasswordDoesNotMatch;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(authStateProvider.notifier)
        .changeMasterPassword(
          currentPassword: _curCtrl.text,
          newPassword: _newCtrl.text,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.settingsMasterPasswordUpdated)),
      );
    } else {
      setState(() {
        _error =
            ref.read(authStateProvider).lastError ??
            (l10n.settingsUnableToChangePassword);
      });
    }
  }

  /// Label behaves as a placeholder: visible while the field is
  /// empty, gone once typing starts (no floating label). Independent
  /// eye toggle on the right of each field.
  Widget _passwordField({
    required String label,
    required TextEditingController controller,
    required bool visible,
    required VoidCallback onToggleVisible,
    ValueChanged<String>? onChanged,
    TextInputAction textInputAction = TextInputAction.next,
  }) {
    final ov = context.ov;
    final l10n = context.l10n;
    return TextField(
      controller: controller,
      obscureText: !visible,
      onChanged: onChanged,
      textInputAction: textInputAction,
      autocorrect: false,
      enableSuggestions: false,
      decoration:
          ovSettingsInputDecoration(
            context,
            hintText: label,
            whiteFill: true,
          ).copyWith(
            hintStyle: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: ov.onSurfaceVariant),
            suffixIcon: IconButton(
              tooltip: visible ? l10n.settingsHide : l10n.settingsReveal,
              icon: OvIcon(
                visible ? Symbols.visibility_off : Symbols.visibility,
                size: 20,
                color: ov.onSurfaceVariant,
              ),
              onPressed: onToggleVisible,
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    final strength = itemPasswordStrengthMeta(_newCtrl.text, ov, l10n);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        OvSpacing.gutterLg,
        OvSpacing.gutterLg,
        OvSpacing.gutterLg,
        OvSpacing.gutterXl +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _passwordField(
              label: l10n.settingsCurrentPassword,
              controller: _curCtrl,
              visible: _showCurrent,
              onToggleVisible: () =>
                  setState(() => _showCurrent = !_showCurrent),
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            _passwordField(
              label: l10n.settingsNewPassword,
              controller: _newCtrl,
              visible: _showNew,
              onToggleVisible: () => setState(() => _showNew = !_showNew),
              onChanged: (_) => setState(() {}),
            ),
            if (_newCtrl.text.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  OvIcon(strength.icon, size: 15, color: strength.color),
                  const SizedBox(width: 6),
                  Text(
                    strength.label,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: strength.color),
                  ),
                ],
              ),
            ],
            const SizedBox(height: OvSpacing.gutterMd),
            _passwordField(
              label: l10n.settingsConfirmNewPassword,
              controller: _confirmCtrl,
              visible: _showConfirm,
              onToggleVisible: () =>
                  setState(() => _showConfirm = !_showConfirm),
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            Text(
              l10n.settingsYourVaultIsReEncryptedLocallyWithArgon2id,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: ov.onSurfaceVariant),
            ),
            if (_error != null) ...[
              const SizedBox(height: OvSpacing.gutterSm),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: ov.error),
              ),
            ],
            const SizedBox(height: OvSpacing.gutterLg),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(l10n.settingsUpdateMasterPassword),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecoveryKeySheet extends ConsumerStatefulWidget {
  const _RecoveryKeySheet();

  @override
  ConsumerState<_RecoveryKeySheet> createState() => _RecoveryKeySheetState();
}

class _RecoveryKeySheetState extends ConsumerState<_RecoveryKeySheet> {
  bool _revealed = false;
  bool _copied = false;

  String _maskKey(String raw) {
    final parts = raw.split('-');
    if (parts.length < 4) return '••••-••••-••••-••••';
    return '${parts.first}-${parts[1]}-••••-••••-${parts.last}';
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    final code = ref.watch(authStateProvider).recoveryKitCode?.trim() ?? '';
    final hasKey = code.isNotEmpty;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        OvSpacing.gutterLg,
        OvSpacing.gutterLg,
        OvSpacing.gutterLg,
        OvSpacing.gutterXl +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.settingsUseThisKeyToRecoverYourVaultIf,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: ov.onSurfaceVariant),
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            Row(
              children: [
                OvIcon(
                  hasKey ? Symbols.verified_user : Symbols.gpp_maybe,
                  size: 18,
                  color: hasKey ? ov.success : ov.onSurfaceVariant,
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Text(
                    hasKey ? l10n.settings256Bit : l10n.settingsNotSet,
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: ov.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            if (!hasKey)
              Container(
                padding: const EdgeInsets.all(OvSpacing.gutterLg),
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: Text(
                  l10n.settingsNoRecoveryKeyHasBeenGeneratedInThis,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(OvSpacing.gutterMd),
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: SelectableText(
                  _revealed ? code : _maskKey(code),
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: ov.primaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(1);
                  final stacked = constraints.maxWidth < 340 || scale > 1.3;
                  final revealBtn = OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide.none,
                      backgroundColor: ov.surfaceContainerLowest,
                    ),
                    onPressed: () => setState(() => _revealed = !_revealed),
                    icon: OvIcon(
                      _revealed ? Symbols.visibility_off : Symbols.visibility,
                      size: 18,
                    ),
                    label: Text(
                      _revealed ? (l10n.settingsHide) : (l10n.settingsReveal),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                  final copyBtn = FilledButton.icon(
                    onPressed: () {
                      ref
                          .read(clipboardCountdownProvider.notifier)
                          .copySensitive(
                            label: l10n.settingsRecoveryKey,
                            value: code,
                          );
                      setState(() => _copied = true);
                    },
                    icon: OvIcon(
                      _copied ? Symbols.check : Symbols.content_copy,
                      size: 18,
                    ),
                    label: Text(
                      _copied ? (l10n.settingsCopied2) : (l10n.settingsCopy),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        revealBtn,
                        const SizedBox(height: OvSpacing.gutterSm),
                        copyBtn,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: revealBtn),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Expanded(child: copyBtn),
                    ],
                  );
                },
              ),
            ],
            const SizedBox(height: OvSpacing.gutterMd),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: BorderSide.none,
                backgroundColor: ov.surfaceContainerLowest,
              ),
              onPressed: () async {
                if (hasKey) {
                  final ok = await confirmSettingsAction(
                    context,
                    title: l10n.settingsGenerateNewRecoveryKey,
                    message:
                        l10n.settingsYourPreviousRecoveryKeyWillNoLongerWork,
                    confirmLabel: l10n.settingsRegenerate,
                  );
                  if (!ok || !mounted) return;
                }
                String? masterPw;
                if (isRemoteServerUrl(ref.read(authStateProvider).serverUrl)) {
                  if (!context.mounted) return;
                  masterPw = await _promptMasterPasswordForAction(
                    context,
                    title: l10n.settingsConfirmMasterPassword,
                  );
                  if (masterPw == null || masterPw.isEmpty || !mounted) return;
                }
                final next = await ref
                    .read(authStateProvider.notifier)
                    .regenerateRecoveryKey(masterPassword: masterPw);
                if (!context.mounted) return;
                if (next == null) {
                  final err = ref.read(authStateProvider).lastError;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        err ?? (l10n.settingsUnableToGenerateRecoveryKey),
                      ),
                    ),
                  );
                } else {
                  setState(() {
                    _revealed = true;
                    _copied = false;
                  });
                }
              },
              icon: const OvIcon(Symbols.refresh, size: 18),
              label: Text(l10n.settingsGenerateNewKey),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _promptMasterPasswordForAction(
  BuildContext context, {
  required String title,
}) {
  final l10n = context.l10n;
  final ctrl = TextEditingController();
  return ovShowDialog<String>(
    context: context,
    builder: (ctx) => OvPopupDialog(
      icon: Symbols.lock,
      title: title,
      actions: [
        OvPopupAction.secondary(
          label: l10n.vaultCancel,
          onPressed: () => Navigator.of(ctx).pop(),
        ),
        OvPopupAction.primary(
          label: l10n.settingsConfirm,
          onPressed: () => Navigator.of(ctx).pop(ctrl.text),
        ),
      ],
      child: TextField(
        controller: ctrl,
        obscureText: true,
        autofocus: true,
        decoration: ovSettingsInputDecoration(
          context,
          labelText: l10n.settingsMasterPassword,
        ),
      ),
    ),
  ).whenComplete(ctrl.dispose);
}

class _DevicesSheet extends ConsumerStatefulWidget {
  const _DevicesSheet();

  @override
  ConsumerState<_DevicesSheet> createState() => _DevicesSheetState();
}

class _DevicesSheetState extends ConsumerState<_DevicesSheet> {
  bool _loading = true;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final ok = await ref.read(vaultStateProvider.notifier).refreshDevices();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = ok ? null : ref.read(vaultStateProvider).syncStatus;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ov = context.ov;
    final devices = ref.watch(vaultStateProvider.select((s) => s.devices));
    final hasOthers = devices.any((d) => !d.isCurrent || d.sessionCount > 1);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        OvSpacing.gutterLg,
        OvSpacing.gutterLg,
        OvSpacing.gutterLg,
        OvSpacing.gutterXl +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: OvSpacing.gutterLg),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && devices.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: OvSpacing.gutterLg,
                ),
                child: Text(
                  _error!,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: ov.error),
                ),
              )
            else if (devices.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: OvSpacing.gutterLg,
                ),
                child: Text(
                  l10n.settingsNoActiveDevicesRecorded,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
              )
            else
              for (final (index, dev) in devices.indexed) ...[
                if (index > 0) const OvSheetDivider(indent: 64),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: OvSpacing.gutterMd,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ov.accentSoft,
                          borderRadius: BorderRadius.circular(
                            OvRadius.standard,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: OvIcon(
                          dev.isCurrent
                              ? Symbols.smartphone
                              : Symbols.laptop_windows,
                          size: 19,
                          color: ov.primary,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    dev.deviceLabel,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall,
                                  ),
                                ),
                                if (dev.sessionCount > 1) ...[
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: OvSpacing.gutterSm,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.accentSoft,
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                    ),
                                    child: Text(
                                      l10n.settingsDeviceSessions(
                                        dev.sessionCount,
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(color: ov.primary),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              _deviceSubtitle(dev, l10n),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterSm,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _busy
                            ? null
                            : () async {
                                final ok = await confirmSettingsAction(
                                  context,
                                  title: dev.isCurrent
                                      ? l10n.settingsRevokeCurrentDevice
                                      : l10n.settingsRevokeDevice,
                                  message: dev.isCurrent
                                      ? l10n.settingsRevokeCurrentDeviceMessage
                                      : dev.deviceLabel,
                                  confirmLabel: l10n.settingsRevoke,
                                );
                                if (!ok || !context.mounted) return;
                                setState(() => _busy = true);
                                final revoked = await ref
                                    .read(vaultStateProvider.notifier)
                                    .syncRevokeDevice(dev.id);
                                if (mounted) setState(() => _busy = false);
                                if (revoked && dev.isCurrent) {
                                  await ref
                                      .read(authStateProvider.notifier)
                                      .signOut();
                                  if (context.mounted) {
                                    context.go('/auth/login');
                                  }
                                  return;
                                }
                                if (!revoked && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ref.read(vaultStateProvider).syncStatus,
                                      ),
                                    ),
                                  );
                                }
                              },
                        child: Text(l10n.settingsRevoke),
                      ),
                    ],
                  ),
                ),
              ],
            const OvSheetDivider(indent: 16),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: ov.error,
                padding: const EdgeInsets.symmetric(
                  vertical: OvSpacing.gutterMd,
                ),
              ),
              onPressed: _busy || !hasOthers
                  ? null
                  : () async {
                      final ok = await confirmSettingsAction(
                        context,
                        title: l10n.settingsSignOutOfAllOtherDevices,
                        message: l10n
                            .settingsOnlyYourCurrentDeviceSessionWillRemainActive,
                        confirmLabel: l10n.settingsRevokeAll,
                      );
                      if (!ok || !context.mounted) return;
                      setState(() => _busy = true);
                      final revokedAll = await ref
                          .read(vaultStateProvider.notifier)
                          .syncRevokeAllOtherDevices();
                      if (mounted) setState(() => _busy = false);
                      if (!revokedAll && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ref.read(vaultStateProvider).syncStatus,
                            ),
                          ),
                        );
                      }
                    },
              child: Text(l10n.settingsSignOutAllOtherDevices),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDeviceDate(String value) {
    final date = DateTime.tryParse(value)?.toLocal();
    if (date == null) return '';
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  String _deviceSubtitle(DeviceSession dev, AppLocalizations l10n) {
    final firstLogin = _formatDeviceDate(
      dev.firstLoginAt.isNotEmpty ? dev.firstLoginAt : dev.createdAt,
    );
    final since = firstLogin.isEmpty
        ? ''
        : l10n.settingsDeviceSince(firstLogin);
    if (dev.isCurrent) {
      return since.isEmpty
          ? l10n.settingsThisDeviceActive
          : '${l10n.settingsDeviceActiveNow} · $since';
    }
    final lastActive = _formatDeviceDate(dev.lastUsedAt);
    final active = lastActive.isEmpty
        ? ''
        : l10n.settingsDeviceLastActive(lastActive);
    return [active, since].where((part) => part.isNotEmpty).join(' · ');
  }
}

// ---------------------------------------------------------------------------
// Screen 3 — Security (`Cài Đặt · Bảo Mật`)
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Stitch 099 — Reminders & notifications (Cluster A)
// ---------------------------------------------------------------------------

class SettingsRemindersScreen extends ConsumerWidget {
  const SettingsRemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);

    final enabled = settings.notificationsEnabled;
    return SettingsPageScaffold(
      title: l10n.settingsRemindersNotifications,
      children: [
        SettingsGlassGroup(
          children: [
            SettingsSwitchRow(
              icon: Symbols.notifications_active,
              // Stitch 099 master row: solid royal chip, white glyph.
              chipSize: 40,
              iconBg: ov.primaryContainer,
              iconColor: ov.onPrimary,
              title: l10n.settingsEnableNotifications,
              subtitle: enabled
                  ? (l10n.settingsSecurityExpiryRemindersActive)
                  : (l10n.settingsNotificationsPaused),
              value: enabled,
              onChanged: (v) async {
                final status = await notifier.setNotificationsEnabled(v);
                if (!v || status == 'granted' || !context.mounted) return;
                final isVi =
                    Localizations.localeOf(context).languageCode == 'vi';
                if (status == 'permanentlyDenied' || status == 'disabled') {
                  await ovShowDialog<void>(
                    context: context,
                    builder: (ctx) => OvPopupDialog(
                      icon: Symbols.notifications_active,
                      title: isVi
                          ? 'Cần quyền thông báo'
                          : 'Notification permission needed',
                      message: isVi
                          ? 'Android không hiện lại hộp thoại xin quyền nữa. '
                                'Hãy mở Cài đặt thông báo của OpenVault và '
                                'bật "Cho phép thông báo", rồi quay lại bật '
                                'tính năng này.'
                          : 'Android will not show the permission dialog '
                                'again. Open OpenVault\'s notification '
                                'settings, allow notifications, then come '
                                'back and turn this on.',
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
                          : 'Notification permission was not granted, so '
                                'this stays off.',
                    ),
                  ),
                );
              },
            ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsSecurityAlerts),
        IgnorePointer(
          ignoring: !enabled,
          child: AnimatedOpacity(
            duration: OvMotion.stateChange,
            opacity: enabled ? 1.0 : 0.48,
            child: SettingsGlassGroup(
              children: [
                SettingsSwitchRow(
                  icon: Symbols.gpp_maybe,
                  iconBg: ov.errorContainer.withValues(alpha: 0.7),
                  iconColor: ov.error,
                  title: l10n.settingsPasswordBreachAlerts,
                  subtitle: l10n
                      .settingsAlertImmediatelyWhenWatchtowerDetectsExposure,
                  value: settings.breachAlertsEnabled,
                  onChanged: enabled ? notifier.setBreachAlertsEnabled : null,
                ),
                SettingsSwitchRow(
                  icon: Symbols.devices,
                  iconBg: OvStitchIcon.skyBg,
                  iconColor: OvStitchIcon.skyFg,
                  title: l10n.settingsUnrecognizedSignIns,
                  subtitle: l10n.settingsNotifyOnNewDeviceLoginOrSyncSession,
                  value: settings.newDeviceAlertsEnabled,
                  onChanged: enabled
                      ? notifier.setNewDeviceAlertsEnabled
                      : null,
                ),
                SettingsExpandablePicker<String>(
                  icon: Symbols.event_repeat,
                  iconBg: OvStitchIcon.indigoBg,
                  iconColor: OvStitchIcon.indigoFg,
                  title: l10n.settingsPeriodicCheckup,
                  selectedValue: settings.auditCadence,
                  options: [
                    (value: 'weekly', label: l10n.settingsWeekly),
                    (value: 'monthly', label: l10n.settingsMonthly),
                    (value: 'off', label: l10n.settingsOff2),
                  ],
                  onSelected: notifier.setAuditCadence,
                ),
              ],
            ),
          ),
        ),

        SettingsSectionLabel(l10n.settingsExpiryReminders),
        IgnorePointer(
          ignoring: !enabled,
          child: AnimatedOpacity(
            duration: OvMotion.stateChange,
            opacity: enabled ? 1.0 : 0.48,
            child: SettingsGlassGroup(
              children: [
                SettingsSwitchRow(
                  icon: Symbols.badge,
                  iconBg: OvStitchIcon.amberBg,
                  iconColor: OvStitchIcon.amberFg,
                  title: l10n.settingsCardsDocuments,
                  subtitle: l10n.settingsPassportsDriverLicensesPaymentCards,
                  value: settings.expiryAlertsEnabled,
                  onChanged: enabled ? notifier.setExpiryAlertsEnabled : null,
                ),
                SettingsExpandablePicker<int>(
                  icon: Symbols.schedule,
                  iconBg: OvStitchIcon.tealBg,
                  iconColor: OvStitchIcon.tealFg,
                  title: l10n.settingsRemindBeforeExpiry,
                  selectedValue: settings.expiryLeadDays,
                  options: [
                    (value: 30, label: l10n.settings30Days),
                    (value: 60, label: l10n.settings60Days),
                    (value: 180, label: l10n.settings6Months),
                  ],
                  onSelected: notifier.setExpiryLeadDays,
                ),
                SettingsSwitchRow(
                  icon: Symbols.delete_history,
                  iconBg: ov.errorContainer.withValues(alpha: 0.6),
                  iconColor: ov.error,
                  title: l10n.settingsRecentlyDeletedItems,
                  subtitle: l10n.settingsNotify3DaysBeforePermanentPurge,
                  value: settings.trashPurgeReminder,
                  onChanged: enabled ? notifier.setTrashPurgeReminder : null,
                ),
              ],
            ),
          ),
        ),

        SettingsSectionLabel(l10n.settingsDisplayQuietHours),
        IgnorePointer(
          ignoring: !enabled,
          child: AnimatedOpacity(
            duration: OvMotion.stateChange,
            opacity: enabled ? 1.0 : 0.48,
            child: SettingsGlassGroup(
              children: [
                SettingsSwitchRow(
                  icon: Symbols.visibility_off,
                  iconBg: OvStitchIcon.violetBg,
                  iconColor: OvStitchIcon.violetFg,
                  title: l10n.settingsHideSensitiveDetails,
                  subtitle: l10n.settingsRedactAccountNamesOnTheLockScreen,
                  value: settings.hideSensitiveLockScreen,
                  onChanged: enabled
                      ? notifier.setHideSensitiveLockScreen
                      : null,
                ),
                SettingsSwitchRow(
                  icon: Symbols.bedtime,
                  iconBg: OvStitchIcon.slateBg,
                  iconColor: OvStitchIcon.slateFg,
                  title: l10n.settingsQuietHours,
                  subtitle: l10n.settingsPauseAlertsFrom22000700,
                  value: settings.quietHoursEnabled,
                  onChanged: enabled ? notifier.setQuietHoursEnabled : null,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Stitch 011 — About (moved into this file; the older copy in
// settings_subscreens.dart is no longer routed to from here)
// ---------------------------------------------------------------------------

class SettingsAboutStitchScreen extends ConsumerWidget {
  const SettingsAboutStitchScreen({super.key});

  Future<void> _launchHttps(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return;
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
    return _SettingsHeroScaffold(
      title: l10n.settingsAbout2,
      hero: Column(
        children: [
          Image.asset(
            'assets/images/openvault_logo.png',
            width: 72,
            height: 72,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Text(
            'OpenVault',
            textAlign: TextAlign.center,
            style: textTheme.headlineLarge?.copyWith(color: ov.onPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.settingsOpenVaultForAndroid(kOpenVaultAppVersion),
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: ov.onPrimary.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            l10n.settingsBuildZeroKnowledge(kOpenVaultBuildNumber),
            textAlign: TextAlign.center,
            style: OpenVaultTheme.monoStyle(
              fontSize: 13,
              color: ov.onPrimary.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
      children: [
        const SizedBox(height: OvSpacing.gutterSm),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.support_agent,
              iconBg: OvStitchIcon.skyBg,
              iconColor: OvStitchIcon.skyFg,
              title: l10n.settingsContactSupport,
              subtitle: 'GitHub Issues',
              chevronIcon: Symbols.open_in_new,
              onTap: () => _launchHttps(
                'https://github.com/bryant-bui/OpenVault/issues',
              ),
            ),
            SettingsNavRow(
              icon: Symbols.code,
              iconBg: OvStitchIcon.indigoBg,
              iconColor: OvStitchIcon.indigoFg,
              title: l10n.settingsSourceCode,
              subtitle: 'github.com/bryant-bui/OpenVault',
              chevronIcon: Symbols.open_in_new,
              onTap: () =>
                  _launchHttps('https://github.com/bryant-bui/OpenVault'),
            ),
            SettingsNavRow(
              icon: Symbols.coffee,
              iconBg: OvStitchIcon.amberBg,
              iconColor: OvStitchIcon.amberFg,
              title: l10n.settingsBuyMeCoffee,
              subtitle: 'ko-fi.com/bryantbui',
              chevronIcon: Symbols.open_in_new,
              onTap: () => _launchHttps('https://ko-fi.com/bryantbui'),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterLg),
        SettingsGlassGroup(
          children: [
            _AboutTextRow(
              title: l10n.settingsTermsOfService,
              onTap: () => _showInfoDialog(
                context,
                l10n.settingsTermsOfService,
                l10n.settingsTermsBody,
              ),
            ),
            _AboutTextRow(
              title: l10n.settingsPrivacyPolicy,
              onTap: () => _showInfoDialog(
                context,
                l10n.settingsPrivacyPolicy,
                l10n.settingsMasterPasswordsDecryptionKeysAndVaultRecords,
              ),
            ),
            _AboutTextRow(
              title: l10n.settingsOpenSourceLicenses,
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'OpenVault',
                applicationVersion: kOpenVaultAppVersion,
              ),
            ),
            _AboutTextRow(
              title: l10n.settingsReplayQuickTour,
              primary: true,
              onTap: () async {
                final notifier = ref.read(authStateProvider.notifier);
                await notifier.markMobileTourSeen(false);
                await notifier.markVaultPlusTourSeen(false);
                if (context.mounted) context.go('/home');
              },
            ),
            _AboutTextRow(
              title: l10n.settingsReplayWelcomeOnboarding,
              primary: true,
              onTap: () => context.push('/welcome-tour'),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterLg),
        Center(
          child: Text(
            l10n.settingsCopyrightMit,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// Stitch 011 legal/support row: title only + chevron.
class _AboutTextRow extends StatelessWidget {
  const _AboutTextRow({
    required this.title,
    required this.onTap,
    this.primary = false,
  });

  final String title;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final color = primary ? ov.primary : ov.onSurface;
    return InkWell(
      onTap: onTap,
      hoverColor: ov.primary.withValues(alpha: 0.05),
      splashColor: ov.primary.withValues(alpha: 0.08),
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
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: color),
              ),
            ),
            OvIcon(
              Symbols.chevron_right,
              size: 20,
              color: primary ? ov.primary : ov.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsDetailScreen extends StatelessWidget {
  const SettingsDetailScreen({super.key, required this.sectionName});

  final String sectionName;

  @override
  Widget build(BuildContext context) {
    final section = resolveSettingsSection(sectionName);
    return switch (section) {
      SettingsSection.account => const SettingsAccountScreen(),
      SettingsSection.security => const SettingsSecurityScreen(),
      SettingsSection.privacy => const SettingsPrivacyScreen(),
      SettingsSection.general => const SettingsGeneralScreen(),
      SettingsSection.autofill => const SettingsAutofillScreen(),
      SettingsSection.reminders => const SettingsRemindersScreen(),
      SettingsSection.backup => const SettingsBackupScreen(),
      SettingsSection.advanced => const SettingsAdvancedScreen(),
      SettingsSection.about => const SettingsAboutStitchScreen(),
    };
  }
}
