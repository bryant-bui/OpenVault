import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../items/item_shared_widgets.dart';
import 'settings_subscreens.dart';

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

String settingsAccountDisplayName(AuthState auth, bool isVi) {
  final dn = auth.displayName.trim();
  if (dn.isNotEmpty) return dn;
  final em = auth.email.trim();
  if (em.isNotEmpty) return em.split('@').first;
  return isVi ? 'Chưa đăng nhập' : 'Not signed in';
}

Future<bool> confirmSettingsAction(
  BuildContext context, {
  required bool isVi,
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = true,
}) async {
  final ov = context.ov;
  final confirmed = await showDialog<bool>(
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
          child: Text(isVi ? 'Hủy' : 'Cancel'),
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
      child: GestureDetector(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: AnimatedContainer(
          duration: OvMotion.stateChange,
          curve: OvMotion.stateChangeCurve,
          width: 44,
          height: 24,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value
                ? ov.primaryContainer
                : ov.outlineVariant,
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
      backgroundColor: ov.surface,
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
                  children: children,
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
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: ov.onSurfaceVariant,
              letterSpacing: 0.8,
            ),
      ),
    );
  }
}

class SettingsGlassGroup extends StatelessWidget {
  const SettingsGlassGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.88),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: ov.outlineVariant.withValues(alpha: 0.38),
              ),
            children[i],
          ],
        ],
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
    return InkWell(
      onTap: onTap,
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
                  color: iconBg ?? ov.secondaryContainer.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(OvRadius.standard),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: 19,
                  color: iconColor ?? ov.primary,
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
    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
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
                  color: iconBg ?? ov.secondaryContainer.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(OvRadius.standard),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: 19,
                  color: iconColor ?? ov.primary,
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
                      style: textTheme.titleSmall?.copyWith(color: ov.onSurface),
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
                        style: textTheme.labelMedium?.copyWith(color: ov.primary),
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
        if (_expanded) ...[
          Divider(
            height: 1,
            color: ov.outlineVariant.withValues(alpha: 0.35),
          ),
          for (final opt in widget.options)
            InkWell(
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
                          fontWeight: opt.value == widget.selectedValue
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (opt.value == widget.selectedValue)
                      Icon(Symbols.check, size: 18, color: ov.primary),
                  ],
                ),
              ),
            ),
        ],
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
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final auth = ref.watch(authStateProvider);
    final settings = ref.watch(appSettingsProvider);
    final displayName = settingsAccountDisplayName(auth, isVi);
    final initial =
        displayName.isNotEmpty ? displayName[0].toUpperCase() : 'O';
    final signedIn = auth.email.trim().isNotEmpty;
    final emailSubtitle = signedIn
        ? auth.email.trim()
        : (isVi ? 'Đăng nhập để đồng bộ kho' : 'Sign in to sync your vault');

    return SettingsPageScaffold(
      title: isVi ? 'Cài đặt' : 'Settings',
      isClose: true,
      children: [
        // Profile Hero Card -> Account & Devices
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          showBorder: false,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
          onTap: () => context.push('/settings/account'),
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: ov.primaryContainer,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: signedIn
                    ? Text(
                        initial,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: ov.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                      )
                    : Icon(
                        Symbols.shield_lock,
                        size: 22,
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
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      emailSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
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

        SettingsSectionLabel(
          isVi ? 'Tài khoản & Bảo mật' : 'Account & Security',
        ),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.lock,
              title: isVi ? 'Bảo mật' : 'Security',
              badge: auth.biometricEnabled
                  ? (isVi ? 'Sinh trắc học' : 'Biometrics')
                  : null,
              onTap: () => context.push('/settings/security'),
            ),
            SettingsNavRow(
              icon: Symbols.verified_user,
              title: isVi ? 'Quyền riêng tư' : 'Privacy',
              onTap: () => context.push('/settings/privacy'),
            ),
            SettingsNavRow(
              icon: Symbols.auto_fix_high,
              title: isVi ? 'Tự động điền & Passkey' : 'Autofill & Passkey',
              onTap: () => context.push('/settings/autofill'),
            ),
          ],
        ),

        SettingsSectionLabel(
          isVi ? 'Dữ liệu & Hệ thống' : 'Data & System',
        ),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.notifications_active,
              title: isVi ? 'Nhắc nhở & Thông báo' : 'Reminders & Notifications',
              badge: settings.notificationsEnabled
                  ? (isVi ? 'Đang bật' : 'On')
                  : (isVi ? 'Đang tắt' : 'Off'),
              onTap: () => context.push('/settings/reminders'),
            ),
            SettingsNavRow(
              icon: Symbols.tune,
              title: isVi ? 'Chung & Giao diện' : 'General & Appearance',
              badge: isVi ? 'Sáng' : 'Light',
              onTap: () => context.push('/settings/general'),
            ),
            SettingsNavRow(
              icon: Symbols.cloud_upload,
              title: isVi ? 'Sao lưu & Nhập/Xuất' : 'Backup & Import/Export',
              onTap: () => context.push('/settings/backup'),
            ),
            SettingsNavRow(
              icon: Symbols.display_settings,
              title: isVi ? 'Nâng cao' : 'Advanced',
              onTap: () => context.push('/settings/advanced'),
            ),
            SettingsNavRow(
              icon: Symbols.info,
              title: isVi ? 'Giới thiệu' : 'About',
              onTap: () => context.push('/settings/about'),
            ),
          ],
        ),

        const SizedBox(height: OvSpacing.gutterLg),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.lock_clock,
              title: isVi ? 'Khóa kho ngay' : 'Lock Vault Now',
              showChevron: false,
              onTap: () {
                ref.read(authStateProvider.notifier).lockVault();
                context.go('/auth/unlock');
              },
            ),
            SettingsNavRow(
              icon: Symbols.logout,
              title: isVi ? 'Đăng xuất' : 'Sign Out',
              iconBg: ov.errorContainer.withValues(alpha: 0.65),
              iconColor: ov.error,
              titleColor: ov.error,
              showChevron: false,
              onTap: () async {
                final ok = await confirmSettingsAction(
                  context,
                  isVi: isVi,
                  title: isVi ? 'Đăng xuất tài khoản?' : 'Sign out?',
                  message: isVi
                      ? 'Khóa giải mã trong RAM sẽ bị xóa. Bạn sẽ cần Mật khẩu chính để đăng nhập lại.'
                      : 'In-memory decryption keys will be wiped. You will need your Master Password to sign back in.',
                  confirmLabel: isVi ? 'Đăng xuất' : 'Sign Out',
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
