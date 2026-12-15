import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/liquid_glass_surface.dart';

class ItemGlassCircleButton extends StatelessWidget {
  const ItemGlassCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.iconSize = 20,
    this.fill = 0.0,
    this.iconColor,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double iconSize;
  final double fill;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return SizedBox(
      width: 40,
      height: 40,
      child: OvLiquidGlassSurface(
        style: OvGlassStyle.pill,
        isCircle: true,
        tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
        onTap: onTap,
        child: Center(
          child: Icon(
            icon,
            size: iconSize,
            fill: fill,
            color: iconColor ?? ov.onSurface,
          ),
        ),
      ),
    );
  }
}

class ItemAccountFolderStrip extends StatelessWidget {
  const ItemAccountFolderStrip({
    super.key,
    required this.accountEmail,
    required this.folderLabel,
    this.isUnfiled = false,
    this.onTapFolder,
  });

  final String accountEmail;
  final String folderLabel;
  final bool isUnfiled;
  final VoidCallback? onTapFolder;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final cleanEmail = accountEmail.trim();
    final initial = cleanEmail.isNotEmpty ? cleanEmail[0].toUpperCase() : 'A';

    return Padding(
      padding: const EdgeInsets.only(
        left: OvSpacing.gutterXs,
        bottom: OvSpacing.gutterMd,
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: ov.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                initial,
                style: textTheme.labelSmall?.copyWith(color: ov.onPrimary),
              ),
            ),
          ),
          const SizedBox(width: OvSpacing.gutterSm),
          Flexible(
            child: Text(
              cleanEmail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(color: ov.onSurface),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterSm),
            child: Text(
              '|',
              style: textTheme.bodyMedium?.copyWith(color: ov.outlineVariant),
            ),
          ),
          if (onTapFolder == null) ...[
            Icon(Symbols.verified_user, size: 16, color: ov.primary),
            const SizedBox(width: 4),
            Text(
              folderLabel,
              style: textTheme.labelMedium?.copyWith(color: ov.primary),
            ),
          ] else
            OvLiquidGlassSurface(
              style: OvGlassStyle.pill,
              borderRadius: BorderRadius.circular(OvRadius.full),
              tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
              onTap: onTapFolder,
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterSm,
                vertical: 5,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isUnfiled ? Symbols.folder_off : Symbols.verified_user,
                    size: 16,
                    color: isUnfiled ? ov.onSurfaceVariant : ov.success,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    folderLabel,
                    style: textTheme.labelSmall?.copyWith(color: ov.primary),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Symbols.expand_more,
                    size: 16,
                    color: ov.onSurfaceVariant,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Future<T?> showItemGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final ov = context.ov;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: Container(
            margin: const EdgeInsets.all(OvSpacing.gutterMd),
            child: OvLiquidGlassSurface(
              style: OvGlassStyle.sheet,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.96),
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: SingleChildScrollView(child: builder(ctx)),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget itemHairlineDivider(OpenVaultThemeTokens ov) => Divider(
      height: 1,
      thickness: 1,
      color: ov.outlineVariant.withValues(alpha: 0.40),
    );

({IconData icon, Color color, String label}) itemPasswordStrengthMeta(
  String password,
  OpenVaultThemeTokens ov,
  bool isVi,
) {
  final len = password.length;
  final hasDigit = RegExp(r'\d').hasMatch(password);
  final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(password);
  if (len >= 12 && hasDigit && hasSymbol) {
    return (
      icon: Symbols.verified_user,
      color: ov.success,
      label: isVi ? 'Xuất sắc' : 'Strong',
    );
  }
  if (len >= 8) {
    return (
      icon: Symbols.shield,
      color: ov.warning,
      label: isVi ? 'Trung bình' : 'Fair',
    );
  }
  return (
    icon: Symbols.warning,
    color: ov.error,
    label: isVi ? 'Yếu' : 'Weak',
  );
}

DateTime? _tryParseDocDate(String? raw) {
  final s = raw?.trim() ?? '';
  if (s.isEmpty) return null;
  final iso = DateTime.tryParse(s);
  if (iso != null) return iso;
  final dmy = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(s);
  if (dmy != null) {
    return DateTime.tryParse(
      '${dmy.group(3)}-${dmy.group(2)!.padLeft(2, '0')}-${dmy.group(1)!.padLeft(2, '0')}',
    );
  }
  final my = RegExp(r'^(\d{1,2})/(\d{4})$').firstMatch(s);
  if (my != null) {
    return DateTime.tryParse(
      '${my.group(2)}-${my.group(1)!.padLeft(2, '0')}-28',
    );
  }
  return null;
}

({String label, Color bg, Color fg})? itemStatusBadge(
  VaultItem item,
  OpenVaultThemeTokens ov,
  bool isVi, {
  int index = 0,
  bool forCategoryList = false,
}) {
  if (forCategoryList) {
    switch (item.kind) {
      case VaultItemKind.passport:
      case VaultItemKind.driverLicense:
        final exp = _tryParseDocDate(item.fieldValue('expiry_date'));
        if (exp == null) return null;
        final expired = exp.isBefore(DateTime.now());
        return (
          label: expired
              ? (isVi ? 'Hết hạn' : 'Expired')
              : (isVi ? 'Còn hạn' : 'Valid'),
          bg: expired
              ? ov.errorContainer.withValues(alpha: 0.70)
              : ov.surfaceContainerLow,
          fg: expired ? ov.error : ov.success,
        );
      case VaultItemKind.idCard:
        final idType = (item.fieldValue('id_type') ?? item.name).toLowerCase();
        final digits =
            (item.fieldValue('id_number') ?? '').replaceAll(RegExp(r'\D'), '');
        if (idType.contains('chip') ||
            idType.contains('cccd') ||
            digits.length == 12) {
          return (
            label: 'Chip',
            bg: ov.secondaryContainer.withValues(alpha: 0.75),
            fg: ov.primary,
          );
        }
        return null;
      case VaultItemKind.medicalRecord:
        final blood = item.fieldValue('blood_type')?.trim();
        if (blood == null || blood.isEmpty) return null;
        return (
          label: blood,
          bg: ov.errorContainer.withValues(alpha: 0.70),
          fg: ov.error,
        );
      case VaultItemKind.secureNote when item.favorite:
        return (
          label: isVi ? 'Ghim' : 'Pinned',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        );
      case VaultItemKind.identity when index == 0:
        return (
          label: isVi ? 'Mặc định' : 'Default',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        );
      case VaultItemKind.softwareLicense:
        return (
          label: isVi ? 'Kích hoạt' : 'Active',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        );
      case VaultItemKind.sshKey:
        return (
          label: item.fieldValue('key_type') ?? 'Ed25519',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        );
      case VaultItemKind.apiCredential:
        return (
          label: item.fieldValue('environment') ?? 'Live',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        );
      case VaultItemKind.server:
        return (
          label: (item.fieldValue('port')?.isNotEmpty ?? false)
              ? 'SSH :${item.fieldValue('port')}'
              : 'Online',
          bg: ov.surfaceContainerLow,
          fg: ov.success,
        );
      case VaultItemKind.wifi:
        return (
          label: item.fieldValue('security_type') ?? 'WPA3',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        );
      default:
        return null;
    }
  }

  return switch (item.kind) {
    VaultItemKind.login => (
        label: item.hasPasskey && item.hasTotp
            ? 'Passkey + 2FA'
            : item.hasPasskey
                ? 'Passkey'
                : item.hasTotp
                    ? '2FA'
                    : (isVi ? 'Đăng nhập' : 'Login'),
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.paymentCard => (
        label: (item.cardBrand ?? '').isNotEmpty ? item.cardBrand! : 'Card',
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.bankAccount => (
        label: item.fieldValue('routing_or_swift') ?? 'Bank',
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.cryptoWallet => (
        label: item.fieldValue('token_standard') ?? 'Web3',
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.membershipCard => (
        label: item.fieldValue('tier') ?? (isVi ? 'Thành viên' : 'Member'),
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.passport || VaultItemKind.driverLicense => (
        label: isVi ? 'Còn hạn' : 'Valid',
        bg: ov.surfaceContainerLow,
        fg: ov.success,
      ),
    VaultItemKind.idCard => (
        label: 'Chip',
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.medicalRecord => (
        label: item.fieldValue('blood_type') ?? (isVi ? 'Y tế' : 'Medical'),
        bg: ov.errorContainer.withValues(alpha: 0.70),
        fg: ov.error,
      ),
    VaultItemKind.secureNote => (
        label: isVi ? 'Mã hóa' : 'Encrypted',
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.identity => (
        label: isVi ? 'Tự động điền' : 'Autofill',
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.softwareLicense => (
        label: isVi ? 'Đang kích hoạt' : 'Active',
        bg: ov.surfaceContainerLow,
        fg: ov.success,
      ),
    VaultItemKind.sshKey => (
        label: item.fieldValue('key_type') ?? 'Ed25519',
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.apiCredential => (
        label: item.fieldValue('environment') ?? 'Live',
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
    VaultItemKind.server => (
        label: (item.fieldValue('port')?.isNotEmpty ?? false)
            ? 'SSH :${item.fieldValue('port')}'
            : 'SSH',
        bg: ov.surfaceContainerLow,
        fg: ov.success,
      ),
    VaultItemKind.wifi => (
        label: item.fieldValue('security_type') ?? 'WPA3',
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.primary,
      ),
  };
}
