import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/api_client.dart';
import '../../core/data/vault_repository.dart';
import '../../core/platform/native_android_bridge.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/account_avatar.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../items/item_shared_widgets.dart';
import 'settings_screens.dart';

// ---------------------------------------------------------------------------
// Screen 2 — Account & Devices (`Tài Khoản Opt A — Khóa Khôi Phục & Thiết Bị`)
// ---------------------------------------------------------------------------

class SettingsAccountScreen extends ConsumerWidget {
  const SettingsAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final auth = ref.watch(authStateProvider);
    final vault = ref.watch(vaultStateProvider);
    final textTheme = Theme.of(context).textTheme;

    final displayName = settingsAccountDisplayName(auth, isVi);
    final initial =
        displayName.isNotEmpty ? displayName[0].toUpperCase() : 'O';
    final emailText = auth.email.trim().isNotEmpty ? auth.email.trim() : '—';
    final hasKey =
        auth.recoveryKitCode != null && auth.recoveryKitCode!.trim().isNotEmpty;

    return SettingsPageScaffold(
      title: isVi ? 'Thông tin tài khoản' : 'Account',
      trailing: ItemGlassCircleButton(
        icon: Symbols.edit,
        iconSize: 19,
        onTap: () => _openEditNameDialog(context, ref, auth.displayName, isVi),
      ),
      children: [
        // Profile Hero Card (no Pro badge)
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          showBorder: false,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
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
                              Icon(Symbols.sync, size: 14, color: ov.success),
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
                    label: isVi ? 'Mục đã lưu' : 'Saved items',
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  const _AccountStatTile(
                    value: 'Argon2id',
                    label: '64 MiB',
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  _AccountStatTile(
                    value: '${vault.devices.length}',
                    label: isVi ? 'Thiết bị' : 'Devices',
                  ),
                ],
              ),
            ],
          ),
        ),

        SettingsSectionLabel(isVi ? 'Thông tin cơ bản' : 'Basic info'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.person,
              title: isVi ? 'Tên hiển thị' : 'Display name',
              subtitle: displayName,
              onTap: () =>
                  _openEditNameDialog(context, ref, auth.displayName, isVi),
            ),
            SettingsNavRow(
              icon: Symbols.mail,
              title: 'Email',
              subtitle: emailText,
              showChevron: false,
            ),
            SettingsNavRow(
              icon: Symbols.dns,
              title: isVi ? 'Máy chủ đồng bộ' : 'Sync server',
              subtitle: auth.serverUrl.isNotEmpty ? auth.serverUrl : '—',
              showChevron: false,
            ),
          ],
        ),

        SettingsSectionLabel(isVi ? 'Bảo mật & Riêng tư' : 'Security & Keys'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.key,
              title: isVi ? 'Đổi mật khẩu chính' : 'Change Master Password',
              subtitle: isVi
                  ? 'Mã hóa lại cục bộ bằng Argon2id'
                  : 'Re-encrypt locally with Argon2id',
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => _ChangeMasterPasswordSheet(isVi: isVi),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.verified_user,
              title: isVi ? 'Khóa khôi phục' : 'Recovery Key',
              badge: hasKey
                  ? (isVi ? '256-bit' : '256-bit')
                  : (isVi ? 'Chưa có' : 'Not set'),
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => _RecoveryKeySheet(isVi: isVi),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.devices,
              title: isVi ? 'Thiết bị đã đăng nhập' : 'Signed-in devices',
              badge: '${vault.devices.length}',
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => _DevicesSheet(isVi: isVi),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.enhanced_encryption,
              title: isVi ? 'Mã hóa đầu cuối' : 'End-to-end encryption',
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
              title: isVi ? 'Khóa kho' : 'Lock Vault',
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

  Future<void> _openEditNameDialog(
    BuildContext context,
    WidgetRef ref,
    String initial,
    bool isVi,
  ) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _SingleFieldDialog(
        title: isVi ? 'Đổi tên hiển thị' : 'Edit display name',
        label: isVi ? 'Tên hiển thị' : 'Display name',
        initialValue: initial,
        confirmLabel: isVi ? 'Lưu' : 'Save',
        cancelLabel: isVi ? 'Hủy' : 'Cancel',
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
  const _ChangeMasterPasswordSheet({required this.isVi});

  final bool isVi;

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
    final isVi = widget.isVi;
    if (_newCtrl.text.length < 8) {
      setState(() {
        _error = isVi
            ? 'Mật khẩu mới cần tối thiểu 8 ký tự.'
            : 'New password must be at least 8 characters.';
      });
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() {
        _error = isVi
            ? 'Mật khẩu xác nhận không khớp.'
            : 'Confirmation password does not match.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref.read(authStateProvider.notifier).changeMasterPassword(
          currentPassword: _curCtrl.text,
          newPassword: _newCtrl.text,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isVi
                ? 'Đã cập nhật mật khẩu chính.'
                : 'Master password updated.',
          ),
        ),
      );
    } else {
      setState(() {
        _error = ref.read(authStateProvider).lastError ??
            (isVi ? 'Không thể đổi mật khẩu.' : 'Unable to change password.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = widget.isVi;
    final strength = itemPasswordStrengthMeta(_newCtrl.text, ov, isVi);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterLg,
        OvSpacing.pageMargin,
        OvSpacing.gutterXl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isVi ? 'Đổi mật khẩu chính' : 'Change Master Password',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            TextField(
              controller: _curCtrl,
              obscureText: true,
              decoration: ovSettingsInputDecoration(
                context,
                labelText: isVi ? 'Mật khẩu hiện tại' : 'Current password',
              ),
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            TextField(
              controller: _newCtrl,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: ovSettingsInputDecoration(
                context,
                labelText: isVi ? 'Mật khẩu mới' : 'New password',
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
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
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
                labelText:
                    isVi ? 'Xác nhận mật khẩu mới' : 'Confirm new password',
              ),
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            Text(
              isVi
                  ? 'Kho dữ liệu sẽ được mã hóa lại cục bộ bằng Argon2id trước khi đồng bộ.'
                  : 'Your vault is re-encrypted locally with Argon2id before syncing.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: ov.onSurfaceVariant),
            ),
            if (_error != null) ...[
              const SizedBox(height: OvSpacing.gutterSm),
              Text(
                _error!,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: ov.error),
              ),
            ],
            const SizedBox(height: OvSpacing.gutterLg),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(
                isVi ? 'Cập nhật mật khẩu chính' : 'Update Master Password',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecoveryKeySheet extends ConsumerStatefulWidget {
  const _RecoveryKeySheet({required this.isVi});

  final bool isVi;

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
    final isVi = widget.isVi;
    final code = ref.watch(authStateProvider).recoveryKitCode?.trim() ?? '';
    final hasKey = code.isNotEmpty;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterLg,
        OvSpacing.pageMargin,
        OvSpacing.gutterXl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isVi ? 'Khóa khôi phục' : 'Recovery Key',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            Text(
              isVi
                  ? 'Dùng khóa này để mở lại kho nếu bạn quên mật khẩu chính. Không chia sẻ cho bất kỳ ai.'
                  : 'Use this key to recover your vault if you forget your Master Password. Never share it.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: ov.onSurfaceVariant),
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
                  isVi
                      ? 'Chưa có khóa khôi phục nào được tạo trên phiên này.'
                      : 'No recovery key has been generated in this session yet.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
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
                      _revealed
                          ? (isVi ? 'Ẩn' : 'Hide')
                          : (isVi ? 'Hiện' : 'Reveal'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                  final copyBtn = FilledButton.icon(
                    onPressed: () {
                      ref
                          .read(clipboardCountdownProvider.notifier)
                          .copySensitive(
                            label: isVi ? 'Khóa khôi phục' : 'Recovery Key',
                            value: code,
                          );
                      setState(() => _copied = true);
                    },
                    icon: Icon(
                      _copied ? Symbols.check : Symbols.content_copy,
                      size: 18,
                    ),
                    label: Text(
                      _copied
                          ? (isVi ? 'Đã chép' : 'Copied')
                          : (isVi ? 'Sao chép' : 'Copy'),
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
                    isVi: isVi,
                    title: isVi
                        ? 'Tạo khóa khôi phục mới?'
                        : 'Generate new recovery key?',
                    message: isVi
                        ? 'Khóa khôi phục cũ sẽ không còn hiệu lực.'
                        : 'Your previous recovery key will no longer work.',
                    confirmLabel: isVi ? 'Tạo khóa mới' : 'Regenerate',
                  );
                  if (!ok || !mounted) return;
                }
                String? masterPw;
                if (isRemoteServerUrl(ref.read(authStateProvider).serverUrl)) {
                  if (!context.mounted) return;
                  masterPw = await _promptMasterPasswordForAction(
                    context,
                    isVi: isVi,
                    title: isVi
                        ? 'Xác nhận mật khẩu chính'
                        : 'Confirm master password',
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
                        err ??
                            (isVi
                                ? 'Không thể tạo khóa khôi phục.'
                                : 'Unable to generate recovery key.'),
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
              label: Text(isVi ? 'Tạo khóa mới' : 'Generate New Key'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _promptMasterPasswordForAction(
  BuildContext context, {
  required bool isVi,
  required String title,
}) {
  final ctrl = TextEditingController();
  return showDialog<String>(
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
          labelText: isVi ? 'Mật khẩu chính' : 'Master password',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(isVi ? 'Hủy' : 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(ctrl.text),
          child: Text(isVi ? 'Xác nhận' : 'Confirm'),
        ),
      ],
    ),
  ).whenComplete(ctrl.dispose);
}

class _DevicesSheet extends ConsumerStatefulWidget {
  const _DevicesSheet({required this.isVi});

  final bool isVi;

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
    final isVi = widget.isVi;
    final ov = context.ov;
    final devices = ref.watch(vaultStateProvider.select((s) => s.devices));
    final hasOthers = devices.any((d) => !d.isCurrent);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterLg,
        OvSpacing.pageMargin,
        OvSpacing.gutterXl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isVi ? 'Thiết bị đã đăng nhập' : 'Signed-in Devices',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: OvSpacing.gutterLg),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && devices.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: OvSpacing.gutterLg),
                child: Text(
                  _error!,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: ov.error),
                ),
              )
            else if (devices.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: OvSpacing.gutterLg),
                child: Text(
                  isVi
                      ? 'Chưa có thiết bị nào được ghi nhận.'
                      : 'No active devices recorded.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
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
                        Icon(
                          dev.isCurrent
                              ? Symbols.smartphone
                              : Symbols.laptop_windows,
                          color: ov.primary,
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
                                    ? (isVi
                                        ? 'Thiết bị này · Đang hoạt động'
                                        : 'This device · Active')
                                    : '${dev.lastUsedAt} · ${dev.createdAt}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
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
                                isVi: isVi,
                                title: isVi
                                    ? 'Thu hồi thiết bị?'
                                    : 'Revoke device?',
                                message: dev.deviceLabel,
                                confirmLabel: isVi ? 'Thu hồi' : 'Revoke',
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
                            child: Text(isVi ? 'Thu hồi' : 'Revoke'),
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
                    isVi: isVi,
                    title: isVi
                        ? 'Đăng xuất khỏi tất cả thiết bị khác?'
                        : 'Sign out of all other devices?',
                    message: isVi
                        ? 'Chỉ phiên trên thiết bị hiện tại được giữ lại.'
                        : 'Only your current device session will remain active.',
                    confirmLabel: isVi ? 'Thu hồi tất cả' : 'Revoke All',
                  );
                  if (!ok || !context.mounted) return;
                  final revokedAll = await ref
                      .read(vaultStateProvider.notifier)
                      .syncRevokeAllOtherDevices();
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
                child: Text(
                  isVi
                      ? 'Đăng xuất khỏi tất cả thiết bị khác'
                      : 'Sign out all other devices',
                ),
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

class SettingsSecurityScreen extends ConsumerWidget {
  const SettingsSecurityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final auth = ref.watch(authStateProvider);
    final settings = ref.watch(appSettingsProvider);

    return SettingsPageScaffold(
      title: isVi ? 'Bảo mật' : 'Security',
      children: [
        SettingsSectionLabel(isVi ? 'Mở khóa' : 'Unlock'),
        SettingsGlassGroup(
          children: [
            SettingsSwitchRow(
              icon: Symbols.fingerprint,
              title: isVi ? 'Mở khóa sinh trắc học' : 'Biometric Unlock',
              subtitle: isVi
                  ? 'Mở khóa bằng vân tay hoặc khuôn mặt'
                  : 'Unlock with fingerprint or face',
              value: auth.biometricEnabled,
              onChanged: (v) =>
                  ref.read(authStateProvider.notifier).setBiometricEnabled(v),
            ),
          ],
        ),

        SettingsSectionLabel(isVi ? 'Tự động khóa' : 'Auto-Lock'),
        SettingsGlassGroup(
          children: [
            SettingsExpandablePicker<int>(
              icon: Symbols.timer,
              title: isVi ? 'Khóa khi thoát' : 'Auto-lock timeout',
              selectedValue: auth.autoLockMinutes,
              options: [
                (value: 0, label: isVi ? 'Ngay lập tức' : 'Immediately'),
                (value: 1, label: isVi ? '1 phút' : '1 min'),
                (value: 5, label: isVi ? '5 phút' : '5 min'),
                (value: 15, label: isVi ? '15 phút' : '15 min'),
                (value: 30, label: isVi ? '30 phút' : '30 min'),
              ],
              onSelected: (m) =>
                  ref.read(authStateProvider.notifier).setAutoLockMinutes(m),
            ),
          ],
        ),

        SettingsSectionLabel(isVi ? 'Bộ nhớ tạm' : 'Clipboard'),
        SettingsGlassGroup(
          children: [
            SettingsSwitchRow(
              icon: Symbols.content_paste_off,
              title: isVi ? 'Xóa bộ nhớ tạm' : 'Clear Clipboard',
              subtitle: isVi
                  ? 'Tự xóa dữ liệu nhạy cảm sau ${settings.clipboardClearSeconds}s'
                  : 'Auto-clear sensitive data after ${settings.clipboardClearSeconds}s',
              value: settings.clipboardAutoClearEnabled,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setClipboardAutoClear(v),
            ),
            SettingsExpandablePicker<int>(
              icon: Symbols.hourglass_bottom,
              title: isVi ? 'Xóa sau' : 'Clear after',
              selectedValue: settings.clipboardClearSeconds,
              options: [
                (value: 15, label: isVi ? '15 giây' : '15 sec'),
                (value: 30, label: isVi ? '30 giây' : '30 sec'),
                (value: 60, label: isVi ? '1 phút' : '1 min'),
                (value: 120, label: isVi ? '2 phút' : '2 min'),
              ],
              onSelected: (s) => ref
                  .read(appSettingsProvider.notifier)
                  .setClipboardClearSeconds(s),
            ),
            SettingsSwitchRow(
              icon: Symbols.notifications_active,
              title: isVi ? 'Thông báo bộ nhớ tạm' : 'Clipboard notification',
              subtitle: isVi
                  ? 'Đếm ngược trực tiếp trên thanh trạng thái'
                  : 'Live countdown in the status bar',
              value: settings.clipboardBannerEnabled,
              onChanged: (v) =>
                  ref.read(appSettingsProvider.notifier).setClipboardBanner(v),
            ),
          ],
        ),

        const SizedBox(height: OvSpacing.gutterLg),
        FilledButton.icon(
          onPressed: () {
            ref.read(authStateProvider.notifier).lockVault();
            context.go('/auth/unlock');
          },
          icon: const Icon(Symbols.lock),
          label: Text(isVi ? 'Khóa kho ngay' : 'Lock Vault Now'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 4 — Privacy (`Cài Đặt · Quyền Riêng Tư`)
// ---------------------------------------------------------------------------

class SettingsPrivacyScreen extends ConsumerWidget {
  const SettingsPrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final settings = ref.watch(appSettingsProvider);

    return SettingsPageScaffold(
      title: isVi ? 'Quyền riêng tư' : 'Privacy',
      children: [
        SettingsGlassGroup(
          children: [
            SettingsSwitchRow(
              icon: Symbols.language,
              title: isVi ? 'Hiển thị biểu tượng web' : 'Show website icons',
              subtitle: isVi
                  ? 'Tải favicon cho các mục đăng nhập đã lưu'
                  : 'Fetch favicons for saved login items',
              value: settings.showFavicons,
              onChanged: (v) =>
                  ref.read(appSettingsProvider.notifier).setShowFavicons(v),
            ),
          ],
        ),

        SettingsSectionLabel('Watchtower'),
        SettingsGlassGroup(
          children: [
            SettingsSwitchRow(
              icon: Symbols.password,
              title: isVi ? 'Cảnh báo mật khẩu yếu' : 'Weak password alerts',
              value: settings.watchtowerWeakAlerts,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setWatchtowerWeakAlerts(v),
            ),
            SettingsSwitchRow(
              icon: Symbols.content_copy,
              title: isVi ? 'Cảnh báo mật khẩu trùng' : 'Reused password alerts',
              value: settings.watchtowerReuseAlerts,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setWatchtowerReuseAlerts(v),
            ),
            SettingsSwitchRow(
              icon: Symbols.verified_user,
              title: isVi ? 'Cảnh báo xác thực 2 bước' : 'Missing 2FA alerts',
              value: settings.watchtower2faAlerts,
              onChanged: (v) => ref
                  .read(appSettingsProvider.notifier)
                  .setWatchtower2faAlerts(v),
            ),
          ],
        ),

        const SizedBox(height: OvSpacing.gutterLg),
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          showBorder: false,
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Row(
            children: [
              Icon(Symbols.shield, color: ov.primary),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Text(
                  isVi
                      ? 'Mọi kiểm tra mật khẩu và độ mạnh Watchtower đều chạy 100% cục bộ trên thiết bị của bạn.'
                      : 'All Watchtower password and strength checks run 100% locally on your device.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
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
// Screen 5 — General & Appearance (`Cài Đặt · Chung & Giao Diện`)
// ---------------------------------------------------------------------------

class SettingsGeneralScreen extends ConsumerWidget {
  const SettingsGeneralScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final preset = ref.watch(accentPresetProvider);
    final auth = ref.watch(authStateProvider);
    final bgMode = ref.watch(dynamicBackgroundProvider);
    final bgEnabled = ref.watch(dynamicBgEnabledProvider);
    final settings = ref.watch(appSettingsProvider);
    final textTheme = Theme.of(context).textTheme;

    return SettingsPageScaffold(
      title: isVi ? 'Chung & Giao diện' : 'General & Appearance',
      children: [
        SettingsSectionLabel(isVi ? 'Giao diện & Màu sắc' : 'Theme & Colors'),
        SettingsGlassGroup(
          children: [
            Padding(
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isVi ? 'Chế độ hiển thị' : 'Appearance',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Flexible(
                        flex: 0,
                        child: Text(
                          isVi ? 'Sáng' : 'Light',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  Row(
                    children: [
                      _ModePill(
                        icon: Symbols.light_mode,
                        label: isVi ? 'Sáng' : 'Light',
                        selected: true,
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isVi ? 'Màu nhấn chủ đạo' : 'Accent color',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Flexible(
                        flex: 0,
                        child: Text(
                          isVi
                              ? (preset.labelVi == 'Blue Royal'
                                  ? 'Xanh Royal'
                                  : preset.labelVi)
                              : preset.labelEn,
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
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = OvSpacing.gutterSm;
                      final count = OpenVaultAccentPreset.values.length;
                      final size = ((constraints.maxWidth - gap * (count - 1)) /
                              count)
                          .clamp(28.0, 38.0);
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: OpenVaultAccentPreset.values.map((p) {
                          final active = p == preset;
                          final label = isVi
                              ? (p.labelVi == 'Blue Royal'
                                  ? 'Xanh Royal'
                                  : p.labelVi)
                              : p.labelEn;
                          return Semantics(
                            label: label,
                            selected: active,
                            button: true,
                            child: InkWell(
                              onTap: () => ref
                                  .read(accentPresetProvider.notifier)
                                  .select(p),
                              borderRadius: BorderRadius.circular(OvRadius.full),
                              child: Container(
                                width: size,
                                height: size,
                                decoration: BoxDecoration(
                                  color: p.container,
                                  shape: BoxShape.circle,
                                  border: active
                                      ? Border.all(
                                          color: ov.onSurface, width: 2.5)
                                      : null,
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
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
            SettingsSwitchRow(
              icon: Symbols.grain,
              title: isVi ? 'Họa tiết nền' : 'Background pattern',
              subtitle: isVi
                  ? 'Họa tiết sóng hoặc lưới tĩnh'
                  : 'Static wave or grid pattern',
              value: bgEnabled,
              onChanged: (v) =>
                  ref.read(dynamicBgEnabledProvider.notifier).setEnabled(v),
            ),
            Padding(
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Row(
                children: [
                  Expanded(
                    child: _BgChoiceCard(
                      title: isVi ? 'Sóng' : 'Wave',
                      subtitle: isVi
                          ? 'Sóng hạt nổi 3D'
                          : '3D floating wave',
                      selected: bgMode == DynamicBackgroundMode.wave,
                      onTap: () => ref
                          .read(dynamicBackgroundProvider.notifier)
                          .select(DynamicBackgroundMode.wave),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(
                    child: _BgChoiceCard(
                      title: isVi ? 'Lưới' : 'Grid',
                      subtitle: isVi
                          ? 'Lưới chấm hắt sáng'
                          : 'Interactive dot grid',
                      selected: bgMode == DynamicBackgroundMode.grid,
                      onTap: () => ref
                          .read(dynamicBackgroundProvider.notifier)
                          .select(DynamicBackgroundMode.grid),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        SettingsSectionLabel(isVi ? 'Ngôn ngữ & Trải nghiệm' : 'Language & App'),
        SettingsGlassGroup(
          children: [
            SettingsExpandablePicker<String>(
              icon: Symbols.translate,
              title: isVi ? 'Ngôn ngữ' : 'Language',
              selectedValue: isVi ? 'vi' : 'en',
              options: const [
                (value: 'vi', label: 'Tiếng Việt'),
                (value: 'en', label: 'English'),
              ],
              onSelected: (code) =>
                  ref.read(appLocaleProvider.notifier).select(Locale(code)),
            ),
            Padding(
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isVi ? 'Biểu tượng ứng dụng' : 'App Icon',
                    style: textTheme.titleSmall,
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  Row(
                    children: OpenVaultAppIcon.values.map((ic) {
                      final active = auth.appIcon == ic;
                      final shortLabel = switch (ic) {
                        OpenVaultAppIcon.classicRoyal =>
                          isVi ? 'Mặc định' : 'Default',
                        OpenVaultAppIcon.stealthMonochrome =>
                          isVi ? 'Tối giản' : 'Minimal',
                        OpenVaultAppIcon.auroraGlass => 'Titan',
                      };
                      final tileBg = switch (ic) {
                        OpenVaultAppIcon.classicRoyal => ov.primaryContainer,
                        OpenVaultAppIcon.stealthMonochrome => ov.onSurface,
                        OpenVaultAppIcon.auroraGlass => ov.surfaceContainerLow,
                      };
                      final tileFg = switch (ic) {
                        OpenVaultAppIcon.classicRoyal => ov.onPrimary,
                        OpenVaultAppIcon.stealthMonochrome => ov.surface,
                        OpenVaultAppIcon.auroraGlass => ov.primaryContainer,
                      };
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: ic == OpenVaultAppIcon.values.last
                                ? 0
                                : OvSpacing.gutterSm,
                          ),
                          child: Semantics(
                            label: ic.label(isVi),
                            selected: active,
                            button: true,
                            child: InkWell(
                              onTap: () => ref
                                  .read(authStateProvider.notifier)
                                  .setAppIcon(ic),
                              borderRadius: BorderRadius.circular(OvRadius.md),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OvSpacing.gutterSm,
                                  vertical: OvSpacing.gutterMd,
                                ),
                                decoration: BoxDecoration(
                                  color: active
                                      ? ov.secondaryContainer.withValues(
                                          alpha: 0.72,
                                        )
                                      : ov.surfaceContainerLow,
                                  borderRadius:
                                      BorderRadius.circular(OvRadius.md),
                                  border: active
                                      ? Border.all(
                                          color: ov.primary,
                                          width: 1.5,
                                        )
                                      : null,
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
                                          OvRadius.standard,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Symbols.shield_lock,
                                        size: 22,
                                        color: tileFg,
                                      ),
                                    ),
                                    const SizedBox(height: OvSpacing.gutterXs),
                                    Text(
                                      shortLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: active
                                            ? ov.primary
                                            : ov.onSurface,
                                        fontWeight: active
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ],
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
            SettingsExpandablePicker<String>(
              icon: Symbols.home,
              title: isVi ? 'Màn hình khởi đầu' : 'Start Screen',
              selectedValue: settings.startTab,
              options: [
                (value: 'home', label: isVi ? 'Trang chủ' : 'Home'),
                (value: 'vault_plus', label: 'Vault+'),
                (value: 'items', label: isVi ? 'Kho lưu trữ' : 'Vault'),
              ],
              onSelected: (t) =>
                  ref.read(appSettingsProvider.notifier).setStartTab(t),
            ),
            SettingsSwitchRow(
              icon: Symbols.vibration,
              title: isVi ? 'Phản hồi xúc giác' : 'Haptic feedback',
              subtitle: isVi
                  ? 'Rung nhẹ khi sao chép hoặc mở khóa'
                  : 'Subtle vibration on copy or unlock',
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

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.icon,
    required this.label,
    required this.selected,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OvRadius.md),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterSm,
            vertical: OvSpacing.gutterSm,
          ),
          decoration: BoxDecoration(
            color: selected
                ? ov.primaryContainer
                : ov.surfaceContainerLow.withValues(alpha: 0.70),
            borderRadius: BorderRadius.circular(OvRadius.md),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? ov.onPrimary : ov.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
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
      ),
    );
  }
}

class _BgChoiceCard extends StatelessWidget {
  const _BgChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OvRadius.md),
      child: Container(
        padding: const EdgeInsets.all(OvSpacing.gutterMd),
        decoration: BoxDecoration(
          color: selected
              ? ov.secondaryContainer.withValues(alpha: 0.75)
              : ov.surfaceContainerLow,
          borderRadius: BorderRadius.circular(OvRadius.md),
          border: selected ? Border.all(color: ov.primary) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: OvSpacing.gutterXs),
                  Icon(Symbols.check_circle, size: 16, color: ov.primary),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: ov.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 6 — Autofill & Passkey (`Cài Đặt · Tự Động Điền & Passkey`)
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

  void _addDomain(bool isVi) {
    final added = ref
        .read(vaultStateProvider.notifier)
        .addNeverSaveDomain(_domainCtrl.text);
    if (added) {
      _domainCtrl.clear();
      setState(() => _domainError = null);
    } else {
      setState(() {
        _domainError = isVi
            ? 'Nhập tên miền hợp lệ (ví dụ: example.com) chưa có trong danh sách.'
            : 'Enter a valid domain (e.g. example.com) not already listed.';
      });
    }
  }

  @override
  Widget build(BuildContext context, ) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final passkeyCount = vault.activeItems.where((i) => i.hasPasskey).length;

    return SettingsPageScaffold(
      title: isVi ? 'Tự động điền & Passkey' : 'Autofill & Passkey',
      children: [
        // Hero Setup Card (3 numbered steps)
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          showBorder: false,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: ov.secondaryContainer.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(OvRadius.md),
                    ),
                    alignment: Alignment.center,
                    child: Icon(Symbols.password, color: ov.primary),
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Text(
                      isVi ? 'Thiết lập Tự động điền' : 'Autofill Setup',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              Text(
                isVi
                    ? 'OpenVault tự động điền tên đăng nhập, mật khẩu và mã 2FA mượt mà trên mọi ứng dụng Android và Chrome.'
                    : 'OpenVault autofills usernames, passwords, and 2FA codes across Android apps and Chrome.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: ov.onSurfaceVariant),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              _NumberedStep(
                number: '1',
                text: isVi
                    ? 'Chạm Mở Cài đặt ở bên dưới'
                    : 'Tap Open Settings below',
              ),
              const SizedBox(height: OvSpacing.gutterXs),
              _NumberedStep(
                number: '2',
                text: isVi
                    ? 'Chọn OpenVault trong Android Passwords, passkeys & accounts'
                    : 'Select OpenVault in Android Passwords, passkeys & accounts',
              ),
              const SizedBox(height: OvSpacing.gutterXs),
              _NumberedStep(
                number: '3',
                text: isVi
                    ? 'Bật Chrome Autofill using another service nếu dùng Chrome'
                    : 'Enable Chrome "Autofill using another service" if using Chrome',
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              FilledButton.icon(
                onPressed: () async {
                  final opened =
                      await NativeAndroidBridge.openAutofillSettings();
                  if (!opened && context.mounted) {
                    _showVerificationGuide(context, isVi);
                  }
                },
                icon: const Icon(Symbols.settings, size: 18),
                label: Text(isVi ? 'Mở Cài đặt' : 'Open Settings'),
              ),
            ],
          ),
        ),

        SettingsSectionLabel('Passkeys & Anti-Phishing'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.key,
              title: isVi ? 'Trình cung cấp Passkey' : 'Passkey Provider',
              subtitle: isVi
                  ? 'Android 14+ Credential Manager · $passkeyCount passkey đã lưu'
                  : 'Android 14+ Credential Manager · $passkeyCount saved passkeys',
              onTap: () => context.push('/autofill/passkey'),
            ),
            SettingsSwitchRow(
              icon: Symbols.phishing,
              title: isVi
                  ? 'Cảnh báo giả mạo (Anti-Phishing)'
                  : 'Anti-Phishing Protection',
              subtitle: isVi
                  ? 'Cảnh báo tên miền tương tự trước khi tự động điền'
                  : 'Warn on lookalike domains before autofilling',
              value: vault.antiPhishingEnabled,
              onChanged: (v) => ref
                  .read(vaultStateProvider.notifier)
                  .setAntiPhishingEnabled(v),
            ),
          ],
        ),

        SettingsSectionLabel(
          isVi ? 'Danh sách "Không bao giờ lưu"' : '"Never Save" Domains',
        ),
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          showBorder: false,
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.88),
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _domainCtrl,
                      keyboardType: TextInputType.url,
                      onSubmitted: (_) => _addDomain(isVi),
                      decoration: ovSettingsInputDecoration(
                        context,
                        hintText: 'example.com',
                        errorText: _domainError,
                      ),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  IconButton.filled(
                    onPressed: () => _addDomain(isVi),
                    icon: const Icon(Symbols.add),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              if (vault.neverSaveDomains.isEmpty)
                Text(
                  isVi ? 'Chưa có tên miền loại trừ.' : 'No excluded domains.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: ov.onSurfaceVariant),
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
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterXs),
                          InkWell(
                            onTap: () => ref
                                .read(vaultStateProvider.notifier)
                                .removeNeverSaveDomain(d),
                            borderRadius:
                                BorderRadius.circular(OvRadius.full),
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

  void _showVerificationGuide(BuildContext context, bool isVi) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OvRadius.xl),
        ),
        title: Text(
          isVi ? 'Kiểm tra Dịch vụ Tự động điền' : 'Verify Autofill Service',
        ),
        content: Text(
          isVi
              ? '1. Cài đặt Android -> Mật khẩu, khóa truy cập & tài khoản -> Chọn OpenVault.\n2. Chrome -> Cài đặt -> Dịch vụ tự động điền -> Tự động điền bằng dịch vụ khác.'
              : '1. Android Settings -> Passwords, passkeys & accounts -> Select OpenVault.\n2. Chrome -> Settings -> Autofill Services -> Autofill using another service.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isVi ? 'Đã hiểu' : 'Got it'),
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: ov.primaryContainer,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            number,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: ov.onPrimary),
          ),
        ),
        const SizedBox(width: OvSpacing.gutterSm),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 7 — Reminders & Notifications (`Cài Đặt · Nhắc Nhở & Thông Báo`)
// ---------------------------------------------------------------------------

class SettingsRemindersScreen extends ConsumerWidget {
  const SettingsRemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);

    final enabled = settings.notificationsEnabled;
    return SettingsPageScaffold(
      title: isVi ? 'Nhắc nhở & Thông báo' : 'Reminders & Notifications',
      children: [
        SettingsGlassGroup(
          children: [
            SettingsSwitchRow(
              icon: Symbols.notifications_active,
              title: isVi ? 'Cho phép thông báo' : 'Enable Notifications',
              subtitle: enabled
                  ? (isVi
                      ? 'Đang bật cảnh báo & nhắc hạn'
                      : 'Security & expiry reminders active')
                  : (isVi ? 'Đã tạm tắt thông báo' : 'Notifications paused'),
              value: enabled,
              onChanged: notifier.setNotificationsEnabled,
            ),
          ],
        ),

        SettingsSectionLabel(isVi ? 'Cảnh báo bảo mật' : 'Security Alerts'),
        IgnorePointer(
          ignoring: !enabled,
          child: Opacity(
            opacity: enabled ? 1.0 : 0.48,
            child: SettingsGlassGroup(
              children: [
                SettingsSwitchRow(
                  icon: Symbols.gpp_maybe,
                  title: isVi ? 'Rò rỉ mật khẩu' : 'Password breach alerts',
                  subtitle: isVi
                      ? 'Báo ngay khi Watchtower phát hiện lộ'
                      : 'Alert immediately when Watchtower detects exposure',
                  value: settings.breachAlertsEnabled,
                  onChanged: enabled ? notifier.setBreachAlertsEnabled : null,
                ),
                SettingsSwitchRow(
                  icon: Symbols.devices,
                  title: isVi
                      ? 'Thiết bị lạ đăng nhập'
                      : 'Unrecognized sign-ins',
                  subtitle: isVi
                      ? 'Khi có phiên truy cập hoặc đồng bộ mới'
                      : 'Notify on new device login or sync session',
                  value: settings.newDeviceAlertsEnabled,
                  onChanged: enabled ? notifier.setNewDeviceAlertsEnabled : null,
                ),
                SettingsExpandablePicker<String>(
                  icon: Symbols.event_repeat,
                  title: isVi ? 'Kiểm tra định kỳ' : 'Periodic checkup',
                  selectedValue: settings.auditCadence,
                  options: [
                    (value: 'weekly', label: isVi ? 'Hàng tuần' : 'Weekly'),
                    (value: 'monthly', label: isVi ? 'Hàng tháng' : 'Monthly'),
                    (value: 'off', label: isVi ? 'Tắt' : 'Off'),
                  ],
                  onSelected: notifier.setAuditCadence,
                ),
              ],
            ),
          ),
        ),

        SettingsSectionLabel(isVi ? 'Nhắc nhở hết hạn' : 'Expiry Reminders'),
        IgnorePointer(
          ignoring: !enabled,
          child: Opacity(
            opacity: enabled ? 1.0 : 0.48,
            child: SettingsGlassGroup(
              children: [
                SettingsSwitchRow(
                  icon: Symbols.badge,
                  title: isVi
                      ? 'Thẻ & Giấy tờ tùy thân'
                      : 'Cards & Documents',
                  subtitle: isVi
                      ? 'Passport, GPLX, thẻ thanh toán'
                      : 'Passports, driver licenses, payment cards',
                  value: settings.expiryAlertsEnabled,
                  onChanged: enabled ? notifier.setExpiryAlertsEnabled : null,
                ),
                SettingsExpandablePicker<int>(
                  icon: Symbols.schedule,
                  title: isVi ? 'Nhắc trước hạn' : 'Remind before expiry',
                  selectedValue: settings.expiryLeadDays,
                  options: [
                    (value: 30, label: isVi ? '30 ngày' : '30 days'),
                    (value: 60, label: isVi ? '60 ngày' : '60 days'),
                    (value: 180, label: isVi ? '6 tháng' : '6 months'),
                  ],
                  onSelected: notifier.setExpiryLeadDays,
                ),
                SettingsSwitchRow(
                  icon: Symbols.delete_history,
                  title: isVi
                      ? 'Mục đã xóa gần đây'
                      : 'Recently deleted items',
                  subtitle: isVi
                      ? 'Báo trước 3 ngày khi sắp xóa vĩnh viễn'
                      : 'Notify 3 days before permanent purge',
                  value: settings.trashPurgeReminder,
                  onChanged: enabled ? notifier.setTrashPurgeReminder : null,
                ),
              ],
            ),
          ),
        ),

        SettingsSectionLabel(
          isVi ? 'Hiển thị & Thời gian' : 'Display & Quiet Hours',
        ),
        IgnorePointer(
          ignoring: !enabled,
          child: Opacity(
            opacity: enabled ? 1.0 : 0.48,
            child: SettingsGlassGroup(
              children: [
                SettingsSwitchRow(
                  icon: Symbols.visibility_off,
                  title: isVi
                      ? 'Ẩn nội dung nhạy cảm'
                      : 'Hide sensitive details',
                  subtitle: isVi
                      ? 'Che tên tài khoản trên màn hình khóa'
                      : 'Redact account names on the lock screen',
                  value: settings.hideSensitiveLockScreen,
                  onChanged:
                      enabled ? notifier.setHideSensitiveLockScreen : null,
                ),
                SettingsSwitchRow(
                  icon: Symbols.bedtime,
                  title: isVi ? 'Giờ yên tĩnh' : 'Quiet hours',
                  subtitle: isVi
                      ? 'Tạm dừng từ 22:00 – 07:00'
                      : 'Pause alerts from 22:00 – 07:00',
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
// Screen 8 — Backup & Import/Export (`Cài Đặt · Sao Lưu & Nhập/Xuất`)
// ---------------------------------------------------------------------------

class SettingsBackupScreen extends ConsumerWidget {
  const SettingsBackupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final settings = ref.watch(appSettingsProvider);
    final auth = ref.watch(authStateProvider);

    return SettingsPageScaffold(
      title: isVi ? 'Sao lưu & Nhập/Xuất' : 'Backup & Import/Export',
      children: [
        SettingsSectionLabel(isVi ? 'Đồng bộ đám mây' : 'Cloud Sync'),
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
                  final syncButton = FilledButton.tonalIcon(
                    onPressed: () =>
                        ref.read(vaultStateProvider.notifier).triggerSyncNow(),
                    icon: const Icon(Symbols.sync, size: 16),
                    label: Text(
                      isVi ? 'Đồng bộ' : 'Sync',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                  final headerRow = Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ov.secondaryContainer.withValues(alpha: 0.72),
                          borderRadius:
                              BorderRadius.circular(OvRadius.standard),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Symbols.cloud_done,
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
                              'Cloudflare Sync',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              auth.email.trim().isEmpty
                                  ? (isVi
                                      ? 'Chưa đăng nhập'
                                      : 'Not signed in')
                                  : '${vault.syncStatus} · ${vault.activeItems.length} ${isVi ? 'mục' : 'items'}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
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
            SettingsSwitchRow(
              icon: Symbols.wifi,
              title: isVi ? 'Chỉ đồng bộ qua Wi-Fi' : 'Wi-Fi only sync',
              subtitle: isVi
                  ? 'Tiết kiệm dữ liệu di động'
                  : 'Save mobile data',
              value: settings.wifiOnlySync,
              onChanged: (v) =>
                  ref.read(appSettingsProvider.notifier).setWifiOnlySync(v),
            ),
            if (vault.pendingConflicts.isNotEmpty)
              SettingsNavRow(
                icon: Symbols.sync_problem,
                title: isVi ? 'Xung đột đồng bộ' : 'Sync conflicts',
                badge: '${vault.pendingConflicts.length}',
                iconColor: ov.error,
                onTap: () => context.push('/conflicts'),
              ),
          ],
        ),

        SettingsSectionLabel(isVi ? 'Sao lưu ngoại tuyến' : 'Offline Backup'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.encrypted,
              title: isVi
                  ? 'Tạo bản sao lưu mã hóa'
                  : 'Create encrypted backup',
              subtitle: isVi
                  ? 'Định dạng OVBK v1 · Bảo vệ mật khẩu sao lưu'
                  : 'OVBK v1 format · Password protected',
              onTap: () => _openExportWithReauth(context, ref, isVi),
            ),
            SettingsNavRow(
              icon: Symbols.restore,
              title: isVi
                  ? 'Khôi phục từ tệp .ovbk'
                  : 'Restore from .ovbk backup',
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => _ImportBackupDialog(isVi: isVi),
              ),
            ),
          ],
        ),

        SettingsSectionLabel(
          isVi
              ? 'Bản sao lưu phiên này (chưa lưu ra tệp)'
              : 'Session Exports (not saved to disk)',
        ),
        SettingsGlassGroup(
          children: [
            if (settings.localBackups.isEmpty)
              Padding(
                padding: const EdgeInsets.all(OvSpacing.gutterLg),
                child: Text(
                  isVi
                      ? 'Chưa có bản sao lưu nào được tạo trong phiên này.'
                      : 'No backups exported in this session yet.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
              )
            else
              for (final bk in settings.localBackups)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterLg,
                    vertical: OvSpacing.gutterMd,
                  ),
                  child: Row(
                    children: [
                      Icon(Symbols.folder_zip, color: ov.primary),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              bk.fileName,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              '${(bk.sizeBytes / 1024).toStringAsFixed(1)} KB',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: isVi ? 'Sao chép' : 'Copy',
                        onPressed: () async {
                          final verified = await confirmMasterPasswordReauth(
                            context,
                            ref,
                            isVi: isVi,
                          );
                          if (!verified || !context.mounted) return;
                          await ref
                              .read(clipboardCountdownProvider.notifier)
                              .copySensitive(
                                label: bk.fileName,
                                value: bk.payload,
                              );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isVi
                                    ? 'Đã sao chép ${bk.fileName}'
                                    : 'Copied ${bk.fileName}',
                              ),
                            ),
                          );
                        },
                        icon: Icon(Symbols.content_copy, color: ov.primary),
                      ),
                      IconButton(
                        tooltip: isVi ? 'Xóa' : 'Delete',
                        onPressed: () async {
                          final ok = await confirmSettingsAction(
                            context,
                            isVi: isVi,
                            title: isVi
                                ? 'Xóa bản sao lưu?'
                                : 'Delete backup?',
                            message: bk.fileName,
                            confirmLabel: isVi ? 'Xóa' : 'Delete',
                          );
                          if (!ok) return;
                          ref
                              .read(appSettingsProvider.notifier)
                              .deleteLocalBackup(bk.id);
                        },
                        icon: Icon(Symbols.delete, color: ov.error),
                      ),
                    ],
                  ),
                ),
          ],
        ),

        SettingsSectionLabel(isVi ? 'Nhập & Xuất dữ liệu' : 'Import & Export'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.upload_file,
              title: isVi
                  ? 'Nhập từ ứng dụng khác'
                  : 'Import from other apps',
              subtitle: 'Bitwarden JSON, Chrome, Proton Pass',
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => _ImportBackupDialog(isVi: isVi),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.file_export,
              title: isVi ? 'Xuất kho mật khẩu' : 'Export vault',
              subtitle: isVi
                  ? 'JSON mã hóa OVBK v1'
                  : 'OVBK v1 encrypted JSON',
              onTap: () => _openExportWithReauth(context, ref, isVi),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _openExportWithReauth(
    BuildContext context,
    WidgetRef ref,
    bool isVi,
  ) async {
    final verified = await confirmMasterPasswordReauth(
      context,
      ref,
      isVi: isVi,
    );
    if (!verified || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _ExportBackupDialog(isVi: isVi),
    );
  }
}

Future<bool> confirmMasterPasswordReauth(
  BuildContext context,
  WidgetRef ref, {
  required bool isVi,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (_) => _MasterPasswordReauthDialog(isVi: isVi),
  );
  return res == true;
}

class _MasterPasswordReauthDialog extends ConsumerStatefulWidget {
  const _MasterPasswordReauthDialog({required this.isVi});

  final bool isVi;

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
    if (_busy) return;
    final pw = _pwCtrl.text;
    if (pw.isEmpty) {
      setState(() {
        _error = widget.isVi
            ? 'Vui lòng nhập Mật khẩu chính.'
            : 'Please enter your Master Password.';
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
        _error = widget.isVi
            ? 'Mật khẩu chính không đúng.'
            : 'Incorrect Master Password.';
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isVi = widget.isVi;
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(isVi ? 'Xác minh Mật khẩu chính' : 'Verify Master Password'),
      content: TextField(
        controller: _pwCtrl,
        obscureText: true,
        autofocus: true,
        enabled: !_busy,
        onSubmitted: (_) => _verify(),
        decoration: ovSettingsInputDecoration(
          context,
          labelText: isVi ? 'Mật khẩu chính' : 'Master Password',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(isVi ? 'Hủy' : 'Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _verify,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(isVi ? 'Xác nhận' : 'Verify'),
        ),
      ],
    );
  }
}

class _ExportBackupDialog extends ConsumerStatefulWidget {
  const _ExportBackupDialog({required this.isVi});

  final bool isVi;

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
    final isVi = widget.isVi;
    final pw = _pwCtrl.text.trim();
    if (pw.length < 8) {
      setState(() {
        _error = isVi
            ? 'Mật khẩu sao lưu cần tối thiểu 8 ký tự.'
            : 'Backup password must be at least 8 characters.';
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
        SnackBar(
          content: Text(
            isVi
                ? 'Đã tạo bản sao lưu mã hóa OVBK v1.'
                : 'Created OVBK v1 encrypted backup.',
          ),
        ),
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
    final isVi = widget.isVi;
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(
        isVi ? 'Tạo bản sao lưu mã hóa' : 'Create Encrypted Backup',
      ),
      content: TextField(
        controller: _pwCtrl,
        obscureText: true,
        autofocus: true,
        enabled: !_busy,
        onSubmitted: (_) => _export(),
        decoration: ovSettingsInputDecoration(
          context,
          labelText:
              isVi ? 'Mật khẩu mã hóa (≥ 8 ký tự)' : 'Backup password (≥ 8 chars)',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(isVi ? 'Hủy' : 'Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _export,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(isVi ? 'Xuất OVBK' : 'Export OVBK'),
        ),
      ],
    );
  }
}

class _ImportBackupDialog extends ConsumerStatefulWidget {
  const _ImportBackupDialog({required this.isVi});

  final bool isVi;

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
    final isVi = widget.isVi;
    final raw = _jsonCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _error = isVi
            ? 'Vui lòng dán nội dung JSON / OVBK.'
            : 'Please paste JSON / OVBK backup content.';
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
        _error = res.error ?? (isVi ? 'Không thể nhập dữ liệu.' : 'Import failed.');
      });
      return;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isVi
              ? 'Đã nhập ${res.importedCount} mục vào kho.'
              : 'Imported ${res.importedCount} items into vault.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isVi = widget.isVi;
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(isVi ? 'Nhập & Khôi phục dữ liệu' : 'Import & Restore'),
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
                labelText: isVi ? 'Nội dung JSON / .ovbk' : 'JSON / .ovbk payload',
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
                labelText:
                    isVi ? 'Mật khẩu sao lưu (≥ 8 ký tự)' : 'Backup password',
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(isVi ? 'Hủy' : 'Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _import,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(isVi ? 'Khôi phục' : 'Restore'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 9 — Advanced (`Cài Đặt · Nâng Cao`)
// ---------------------------------------------------------------------------

class SettingsAdvancedScreen extends ConsumerWidget {
  const SettingsAdvancedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final settings = ref.watch(appSettingsProvider);

    return SettingsPageScaffold(
      title: isVi ? 'Nâng cao' : 'Advanced',
      children: [
        SettingsGlassGroup(
          children: [
            SettingsSwitchRow(
              icon: Symbols.screenshot_monitor,
              title: isVi ? 'Cho phép chụp màn hình' : 'Allow screenshots',
              subtitle: isVi
                  ? 'Nên tắt để tránh lộ ảnh chụp màn hình và ảnh thu nhỏ.'
                  : 'Keep off to protect secrets from screenshots.',
              value: settings.allowScreenshots,
              onChanged: (v) =>
                  ref.read(appSettingsProvider.notifier).setAllowScreenshots(v),
            ),
          ],
        ),

        SettingsSectionLabel(isVi ? 'Mã hóa & Bộ nhớ' : 'Crypto & Storage'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.memory,
              title: 'Argon2id',
              subtitle: isVi ? '64 MiB · 3 lượt' : '64 MiB · 3 iterations',
              showChevron: false,
            ),
            Padding(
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
                    child: Icon(
                      Symbols.cleaning_services,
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
                          isVi ? 'Dọn bộ nhớ đệm' : 'Clear in-memory cache',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          isVi
                              ? 'Xóa bộ nhớ đệm ảnh và lịch sử tìm kiếm'
                              : 'Clear image cache and recent search history',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: ov.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  FilledButton.tonal(
                    onPressed: () {
                      PaintingBinding.instance.imageCache.clear();
                      ref.read(vaultStateProvider.notifier).clearRecentSearches();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            isVi ? 'Đã dọn bộ nhớ đệm.' : 'Cache cleared.',
                          ),
                        ),
                      );
                    },
                    child: Text(
                      isVi ? 'Dọn dẹp' : 'Clear',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            SettingsNavRow(
              icon: Symbols.restart_alt,
              title: isVi
                  ? 'Đặt lại cài đặt mặc định'
                  : 'Reset settings to defaults',
              iconBg: ov.errorContainer.withValues(alpha: 0.65),
              iconColor: ov.error,
              titleColor: ov.error,
              showChevron: false,
              onTap: () async {
                final ok = await confirmSettingsAction(
                  context,
                  isVi: isVi,
                  title: isVi
                      ? 'Đặt lại cài đặt mặc định?'
                      : 'Reset all settings?',
                  message: isVi
                      ? 'Tất cả tùy chọn giao diện, bảo mật và thông báo sẽ về mặc định. Dữ liệu kho vẫn giữ nguyên.'
                      : 'All appearance, security, and notification preferences will reset. Vault items stay intact.',
                  confirmLabel: isVi ? 'Đặt lại' : 'Reset',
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
                await ref
                    .read(authStateProvider.notifier)
                    .setAutoLockMinutes(5);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isVi
                            ? 'Đã khôi phục cài đặt mặc định.'
                            : 'Settings reset to defaults.',
                      ),
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 10 — About (`Cài Đặt · Giới Thiệu`)
// ---------------------------------------------------------------------------

class SettingsAboutScreen extends ConsumerWidget {
  const SettingsAboutScreen({super.key});

  Future<void> _launchHttps(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;

    return SettingsPageScaffold(
      title: isVi ? 'Giới thiệu' : 'About',
      children: [
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          showBorder: false,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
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
                child: Icon(
                  Symbols.shield_lock,
                  size: 32,
                  color: ov.onPrimary,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Text('OpenVault', style: textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                isVi
                    ? 'OpenVault cho Android $kOpenVaultAppVersion'
                    : 'OpenVault for Android $kOpenVaultAppVersion',
                style: textTheme.bodyMedium?.copyWith(color: ov.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
              Text(
                'Build $kOpenVaultBuildNumber · Zero-Knowledge E2EE',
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
            SettingsNavRow(
              icon: Symbols.code,
              title: isVi
                  ? 'Phát triển bởi cộng đồng OpenVault'
                  : 'Built by OpenVault community',
              subtitle: 'github.com/bryant-bui/OpenVault',
              onTap: () => _launchHttps('https://github.com/bryant-bui/OpenVault'),
            ),
            SettingsNavRow(
              icon: Symbols.gavel,
              title: isVi ? 'Điều khoản & Chính sách' : 'Terms & Privacy',
              subtitle: 'Zero-Knowledge',
              onTap: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                  ),
                  title: Text(isVi ? 'Chính sách Zero-Knowledge' : 'Zero-Knowledge Policy'),
                  content: Text(
                    isVi
                        ? 'Mọi mật khẩu chính, khóa giải mã và dữ liệu kho đều được mã hóa trên thiết bị trước khi rời máy.'
                        : 'Master passwords, decryption keys, and vault records are encrypted locally before leaving your device.',
                  ),
                  actions: [
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(isVi ? 'Đóng' : 'Close'),
                    ),
                  ],
                ),
              ),
            ),
            SettingsNavRow(
              icon: Symbols.description,
              title: isVi ? 'Ghi nhận & Giấy phép mở' : 'Open-source licenses',
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'OpenVault',
                applicationVersion: kOpenVaultAppVersion,
              ),
            ),
          ],
        ),

        SettingsSectionLabel(isVi ? 'Hướng dẫn' : 'Guides'),
        SettingsGlassGroup(
          children: [
            SettingsNavRow(
              icon: Symbols.play_circle,
              title: isVi ? 'Xem lại hướng dẫn nhanh' : 'Replay Quick Tour',
              subtitle: isVi
                  ? 'Đặt lại hướng dẫn 9 bước Mobile & 4 bước Vault+'
                  : 'Resets 9-step Mobile & 4-step Vault+ tours',
              onTap: () async {
                final notifier = ref.read(authStateProvider.notifier);
                await notifier.markMobileTourSeen(false);
                await notifier.markVaultPlusTourSeen(false);
                if (context.mounted) {
                  context.go('/home');
                }
              },
            ),
            SettingsNavRow(
              icon: Symbols.waving_hand,
              title: isVi
                  ? 'Xem lại hướng dẫn chào mừng'
                  : 'Replay Welcome Onboarding',
              onTap: () => context.go('/onboarding'),
            ),
          ],
        ),

        const SizedBox(height: OvSpacing.gutterLg),
        Center(
          child: Text(
            '© 2026 OpenVault · MIT License',
            style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
