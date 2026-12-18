import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/api_client.dart';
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

const String kOpenVaultAppVersion = '1.0.0';
const String kOpenVaultBuildNumber = '1';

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
  final ov = context.ov;
  final l10n = context.l10n;
  final confirmed = await ovShowDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.vaultCancel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: ov.error)
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Flat Stitch input for settings dialogs/sheets: matte fill, no boxy outline.
InputDecoration ovSettingsInputDecoration(
  BuildContext context, {
  String? labelText,
  String? hintText,
  String? errorText,
}) {
  final ov = context.ov;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(OvRadius.md),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    errorText: errorText,
    filled: true,
    fillColor: ov.surfaceContainerLow.withValues(alpha: 0.65),
    border: border,
    enabledBorder: border,
    focusedBorder: border,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: OvSpacing.gutterMd,
      vertical: OvSpacing.gutterSm,
    ),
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
                  color: ov.surfaceContainerLowest,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: ov.onSurface.withValues(alpha: 0.18),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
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

/// Flush-sheet header (Stitch 004 sheets): icon tile, title, close button.
/// The sheet itself is flush to the screen edges/bottom with top-only
/// radius via the app bottom-sheet theme.
class _SettingsSheetHeader extends StatelessWidget {
  const _SettingsSheetHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: ov.accentSoft,
            borderRadius: BorderRadius.circular(OvRadius.standard),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 19, color: ov.primary),
        ),
        const SizedBox(width: OvSpacing.gutterMd),
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        const SizedBox(width: OvSpacing.gutterSm),
        ItemGlassCircleButton(
          icon: Symbols.close,
          iconSize: 19,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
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
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: ov.onSurfaceVariant, letterSpacing: 0.8),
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
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color:
                        iconBg ?? ov.secondaryContainer.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(OvRadius.standard),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 19, color: iconColor ?? ov.primary),
                ),
                const SizedBox(width: OvSpacing.gutterMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleSmall?.copyWith(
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterSm,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: ov.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                        child: Text(
                          badge!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (showChevron) ...[
                  const SizedBox(width: OvSpacing.gutterXs),
                  Icon(
                    Symbols.chevron_right,
                    size: 20,
                    color: ov.onSurfaceVariant,
                  ),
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
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? iconBg;
  final Color? iconColor;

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
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color:
                        iconBg ?? ov.secondaryContainer.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(OvRadius.standard),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 19, color: iconColor ?? ov.primary),
                ),
                const SizedBox(width: OvSpacing.gutterMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleSmall?.copyWith(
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
  });

  final IconData icon;
  final String title;
  final String? subtitle;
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
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: ov.secondaryContainer.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(OvRadius.standard),
                    ),
                    alignment: Alignment.center,
                    child: Icon(widget.icon, size: 19, color: ov.primary),
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          style: textTheme.titleSmall?.copyWith(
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
                  Icon(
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
                    for (final opt in widget.options)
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
                                Icon(
                                  Symbols.check,
                                  size: 18,
                                  color: ov.primary,
                                ),
                            ],
                          ),
                        ),
                      ),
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
    final settings = ref.watch(appSettingsProvider);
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
                          color: ov.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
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
                    Icon(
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
              icon: Symbols.lock,
              title: l10n.settingsSecurity2,
              badge: auth.biometricEnabled ? (l10n.settingsBiometrics) : null,
              onTap: () => context.push('/settings/security'),
            ),
            SettingsNavRow(
              icon: Symbols.verified_user,
              title: l10n.settingsPrivacy,
              onTap: () => context.push('/settings/privacy'),
            ),
            SettingsNavRow(
              icon: Symbols.auto_fix_high,
              title: l10n.settingsAutofillPasskey,
              onTap: () => context.push('/settings/autofill'),
            ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsDataSystem),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.notifications_active,
              title: l10n.settingsRemindersNotifications,
              badge: settings.notificationsEnabled
                  ? (l10n.settingsOn)
                  : (l10n.settingsOff),
              onTap: () => context.push('/settings/reminders'),
            ),
            SettingsNavRow(
              icon: Symbols.tune,
              title: l10n.settingsGeneral,
              badge: l10n.settingsLight,
              onTap: () => context.push('/settings/general'),
            ),
            SettingsNavRow(
              icon: Symbols.cloud_upload,
              title: l10n.settingsBackupImportExport,
              onTap: () => context.push('/settings/backup'),
            ),
            SettingsNavRow(
              icon: Symbols.display_settings,
              title: l10n.settingsAdvanced,
              onTap: () => context.push('/settings/advanced'),
            ),
            SettingsNavRow(
              icon: Symbols.info,
              title: l10n.settingsAbout2,
              badge: 'v$kOpenVaultAppVersion',
              onTap: () => context.push('/settings/about'),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Stitch 004 — Account, recovery key & devices (Cluster A)
// ---------------------------------------------------------------------------

class SettingsAccountScreen extends ConsumerWidget {
  const SettingsAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final auth = ref.watch(authStateProvider);
    final vault = ref.watch(vaultStateProvider);
    final textTheme = Theme.of(context).textTheme;

    final displayName = settingsAccountDisplayName(auth, l10n);
    final emailText = auth.email.trim().isNotEmpty ? auth.email.trim() : '—';
    final hasKey =
        auth.recoveryKitCode != null && auth.recoveryKitCode!.trim().isNotEmpty;

    return SettingsPageScaffold(
      title: l10n.settingsAccount,
      trailing: ItemGlassCircleButton(
        icon: Symbols.edit,
        iconSize: 19,
        onTap: () => _openEditNameDialog(context, ref, auth.displayName),
      ),
      children: [
        // Profile Hero Card (no Pro badge)
        SettingsGlassGroup(
          children: [
            Padding(
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                children: [
                  Row(
                    children: [
                      AccountAvatar(
                        email: auth.email,
                        displayName: displayName,
                        avatarBase64: auth.avatarBase64,
                        size: 56,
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
                              style: textTheme.titleLarge?.copyWith(
                                color: ov.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              emailText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                            if (auth.email.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Symbols.sync,
                                    size: 14,
                                    color: ov.success,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      vault.syncStatus,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: ov.success,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  Row(
                    children: [
                      _AccountStatTile(
                        value: '${vault.activeItems.length}',
                        label: l10n.settingsSavedItems,
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      const _AccountStatTile(
                        value: 'Argon2id',
                        label: '64 MiB',
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      _AccountStatTile(
                        value: '${vault.devices.length}',
                        label: l10n.settingsDevices2,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsBasicInfo),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.person,
              title: l10n.settingsDisplayName,
              subtitle: displayName,
              onTap: () => _openEditNameDialog(context, ref, auth.displayName),
            ),
            SettingsNavRow(
              icon: Symbols.mail,
              title: 'Email',
              subtitle: emailText,
              showChevron: false,
            ),
            SettingsNavRow(
              icon: Symbols.dns,
              title: l10n.settingsSyncServer,
              subtitle: auth.serverUrl.isNotEmpty ? auth.serverUrl : '—',
              showChevron: false,
            ),
          ],
        ),

        SettingsSectionLabel(l10n.settingsSecurityKeys),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.key,
              title: l10n.settingsChangeMasterPassword,
              subtitle: l10n.settingsReEncryptLocallyWithArgon2id,
              onTap: () => ovShowModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                // Flush to the edges (theme sheet shape/width);
                // useSafeArea would lift it off the bottom edge.
                useSafeArea: false,
                builder: (_) => const _ChangeMasterPasswordSheet(),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.verified_user,
              title: l10n.settingsRecoveryKey,
              badge: hasKey ? (l10n.settings256Bit) : (l10n.settingsNotSet),
              onTap: () => ovShowModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: false,
                builder: (_) => const _RecoveryKeySheet(),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.devices,
              title: l10n.settingsSignedInDevices2,
              badge: '${vault.devices.length} · ${l10n.settingsOn}',
              onTap: () => ovShowModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: false,
                builder: (_) => const _DevicesSheet(),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.enhanced_encryption,
              title: l10n.settingsEndToEndEncryption,
              subtitle: 'Zero-Knowledge',
              showChevron: false,
            ),
          ],
        ),

        const SizedBox(height: OvSpacing.gutterLg),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.lock,
              title: l10n.quickLock,
              showChevron: false,
              onTap: () {
                ref.read(authStateProvider.notifier).lockVault();
                context.go('/auth/unlock');
              },
            ),
            SettingsNavRow(
              icon: Symbols.logout,
              title: l10n.settingsSignOut,
              iconBg: ov.errorContainer.withValues(alpha: 0.65),
              iconColor: ov.error,
              titleColor: ov.error,
              showChevron: false,
              onTap: () async {
                final ok = await confirmSettingsAction(
                  context,
                  title: l10n.settingsSignOut2,
                  message: l10n.settingsInMemoryDecryptionKeysWillBeWipedYou,
                  confirmLabel: l10n.settingsSignOut,
                );
                if (!ok || !context.mounted) return;
                await ref.read(authStateProvider.notifier).signOut();
                if (context.mounted) {
                  context.go('/auth/login');
                }
              },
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
}

class _AccountStatTile extends StatelessWidget {
  const _AccountStatTile({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterSm,
          vertical: OvSpacing.gutterSm,
        ),
        decoration: BoxDecoration(
          color: ov.surfaceContainerLow.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(OvRadius.md),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(color: ov.primary),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: ov.onSurfaceVariant,
              ),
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
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: ovSettingsInputDecoration(context, labelText: widget.label),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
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

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    final strength = itemPasswordStrengthMeta(_newCtrl.text, ov, l10n);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterLg,
        OvSpacing.pageMargin,
        OvSpacing.gutterXl +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SettingsSheetHeader(
              icon: Symbols.key,
              title: l10n.settingsChangeMasterPassword,
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            TextField(
              controller: _curCtrl,
              obscureText: true,
              decoration: ovSettingsInputDecoration(
                context,
                labelText: l10n.settingsCurrentPassword,
              ),
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            TextField(
              controller: _newCtrl,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: ovSettingsInputDecoration(
                context,
                labelText: l10n.settingsNewPassword,
              ),
            ),
            if (_newCtrl.text.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(strength.icon, size: 15, color: strength.color),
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
            TextField(
              controller: _confirmCtrl,
              obscureText: true,
              decoration: ovSettingsInputDecoration(
                context,
                labelText: l10n.settingsConfirmNewPassword,
              ),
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
        OvSpacing.pageMargin,
        OvSpacing.gutterLg,
        OvSpacing.pageMargin,
        OvSpacing.gutterXl +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SettingsSheetHeader(
              icon: Symbols.verified_user,
              title: l10n.settingsRecoveryKey,
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            Text(
              l10n.settingsUseThisKeyToRecoverYourVaultIf,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: ov.onSurfaceVariant),
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            Row(
              children: [
                Icon(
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
                  color: ov.surfaceContainerLow,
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
                  color: ov.accentSoft,
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: SelectableText(
                  _revealed ? code : _maskKey(code),
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 13.5,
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
                      backgroundColor: ov.surfaceContainerLow,
                    ),
                    onPressed: () => setState(() => _revealed = !_revealed),
                    icon: Icon(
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
                    icon: Icon(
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
                backgroundColor: ov.surfaceContainerLow,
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
              icon: const Icon(Symbols.refresh, size: 18),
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
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(title),
      content: TextField(
        controller: ctrl,
        obscureText: true,
        autofocus: true,
        decoration: ovSettingsInputDecoration(
          context,
          labelText: l10n.settingsMasterPassword,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(l10n.vaultCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(ctrl.text),
          child: Text(l10n.settingsConfirm),
        ),
      ],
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
    final hasOthers = devices.any((d) => !d.isCurrent);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterLg,
        OvSpacing.pageMargin,
        OvSpacing.gutterXl +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SettingsSheetHeader(
              icon: Symbols.devices,
              title: l10n.settingsSignedInDevices,
            ),
            const SizedBox(height: OvSpacing.gutterMd),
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
              for (final dev in devices)
                Padding(
                  padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                  child: Container(
                    padding: const EdgeInsets.all(OvSpacing.gutterMd),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(OvRadius.md),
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
                          child: Icon(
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
                              Text(
                                dev.deviceLabel,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                dev.isCurrent
                                    ? (l10n.settingsThisDeviceActive)
                                    : '${dev.lastUsedAt} · ${dev.createdAt}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        if (!dev.isCurrent)
                          TextButton(
                            onPressed: () async {
                              final ok = await confirmSettingsAction(
                                context,
                                title: l10n.settingsRevokeDevice,
                                message: dev.deviceLabel,
                                confirmLabel: l10n.settingsRevoke,
                              );
                              if (!ok || !context.mounted) return;
                              final revoked = await ref
                                  .read(vaultStateProvider.notifier)
                                  .syncRevokeDevice(dev.id);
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
                ),
            if (hasOthers) ...[
              const SizedBox(height: OvSpacing.gutterSm),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: BorderSide.none,
                  backgroundColor: ov.surfaceContainerLow,
                ),
                onPressed: () async {
                  final ok = await confirmSettingsAction(
                    context,
                    title: l10n.settingsSignOutOfAllOtherDevices,
                    message: l10n
                        .settingsOnlyYourCurrentDeviceSessionWillRemainActive,
                    confirmLabel: l10n.settingsRevokeAll,
                  );
                  if (!ok || !context.mounted) return;
                  final revokedAll = await ref
                      .read(vaultStateProvider.notifier)
                      .syncRevokeAllOtherDevices();
                  if (!revokedAll && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(ref.read(vaultStateProvider).syncStatus),
                      ),
                    );
                  }
                },
                child: Text(l10n.settingsSignOutAllOtherDevices),
              ),
            ],
          ],
        ),
      ),
    );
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
              title: l10n.settingsEnableNotifications,
              subtitle: enabled
                  ? (l10n.settingsSecurityExpiryRemindersActive)
                  : (l10n.settingsNotificationsPaused),
              value: enabled,
              onChanged: notifier.setNotificationsEnabled,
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
                  title: l10n.settingsPasswordBreachAlerts,
                  subtitle: l10n
                      .settingsAlertImmediatelyWhenWatchtowerDetectsExposure,
                  value: settings.breachAlertsEnabled,
                  onChanged: enabled ? notifier.setBreachAlertsEnabled : null,
                ),
                SettingsSwitchRow(
                  icon: Symbols.devices,
                  title: l10n.settingsUnrecognizedSignIns,
                  subtitle: l10n.settingsNotifyOnNewDeviceLoginOrSyncSession,
                  value: settings.newDeviceAlertsEnabled,
                  onChanged: enabled
                      ? notifier.setNewDeviceAlertsEnabled
                      : null,
                ),
                SettingsExpandablePicker<String>(
                  icon: Symbols.event_repeat,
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
                  title: l10n.settingsCardsDocuments,
                  subtitle: l10n.settingsPassportsDriverLicensesPaymentCards,
                  value: settings.expiryAlertsEnabled,
                  onChanged: enabled ? notifier.setExpiryAlertsEnabled : null,
                ),
                SettingsExpandablePicker<int>(
                  icon: Symbols.schedule,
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
                  title: l10n.settingsHideSensitiveDetails,
                  subtitle: l10n.settingsRedactAccountNamesOnTheLockScreen,
                  value: settings.hideSensitiveLockScreen,
                  onChanged: enabled
                      ? notifier.setHideSensitiveLockScreen
                      : null,
                ),
                SettingsSwitchRow(
                  icon: Symbols.bedtime,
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
      SettingsSection.about => const SettingsAboutScreen(),
    };
  }
}
