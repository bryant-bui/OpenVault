import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../l10n/l10n_ext.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../l10n/app_localizations.dart';
import '../../core/widgets/ov_animations.dart';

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
    return OvPressable(
      pressedScale: 0.9,
      child: SizedBox(
        width: 40,
        height: 40,
        child: OvLiquidGlassSurface(
          style: OvGlassStyle.pill,
          showBorder: false,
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
    // Stitch account strip: avatar 28 + name + divider + folder pill
    // (px8 py2, icon 14). No account yet -> folder pill only, never a
    // placeholder email/initial.
    final folderChip = OvLiquidGlassSurface(
      style: OvGlassStyle.pill,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.full),
      tintColor: ov.surfaceContainerLowest.withValues(
        alpha: onTapFolder == null ? 0.75 : 0.85,
      ),
      onTap: onTapFolder,
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterSm,
        vertical: 2,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isUnfiled ? Symbols.folder_off : Symbols.verified_user,
            size: 14,
            color: isUnfiled ? ov.onSurfaceVariant : ov.success,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              folderLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(color: ov.primary),
            ),
          ),
          if (onTapFolder != null) ...[
            const SizedBox(width: 2),
            Icon(Symbols.expand_more, size: 14, color: ov.onSurfaceVariant),
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(
        left: OvSpacing.gutterXs,
        bottom: OvSpacing.gutterLg,
      ),
      child: Row(
        children: [
          if (cleanEmail.isNotEmpty) ...[
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: ov.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  cleanEmail[0].toUpperCase(),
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
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterSm,
              ),
              child: Text(
                '|',
                style: textTheme.bodyMedium?.copyWith(color: ov.outlineVariant),
              ),
            ),
          ],
          Flexible(child: folderChip),
        ],
      ),
    );
  }
}

Future<T?> showItemGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool innerCard = true,
  String? title,
  WidgetBuilder? titleLeadingBuilder,
  WidgetBuilder? titleTrailingBuilder,
  bool showCloseButton = false,
  EdgeInsetsGeometry contentPadding = const EdgeInsets.all(OvSpacing.gutterLg),
}) {
  final ov = context.ov;
  // Stitch sheet: scrim on-surface 35%, radius-t 32, white flat,
  // px20 pt12 pb24, grabber 40x4 outline-variant 70%.
  // Flush to the screen edges: full width, no side/bottom margin
  // (no SafeArea around the surface; the system bottom inset is
  // added to the inner bottom padding instead).
  return ovShowModalBottomSheet<T>(
    context: context,
    innerCard: false,
    isScrollControlled: true,
    useSafeArea: false,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    backgroundColor: Colors.transparent,
    barrierColor: ov.onSurface.withValues(alpha: 0.12),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
        ),
        child: SizedBox(
          width: double.infinity,
          child: OvLiquidGlassSurface(
            style: OvGlassStyle.sheet,
            showBorder: false,
            showShadow: false,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            tintColor: ov.surfaceContainerLowest,
            padding: EdgeInsets.zero,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: OvSheetInnerCard.inset,
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: ov.outlineVariant.withValues(alpha: 0.70),
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                      ),
                    ),
                  ),
                  if (title != null)
                    OvSheetTitle(
                      title: title,
                      leading: titleLeadingBuilder?.call(ctx),
                      trailing:
                          titleTrailingBuilder?.call(ctx) ??
                          (showCloseButton
                              ? IconButton(
                                  tooltip: MaterialLocalizations.of(ctx)
                                      .closeButtonTooltip,
                                  onPressed: () => Navigator.of(ctx).pop(),
                                  icon: const Icon(Symbols.close),
                                )
                              : null),
                    ),
                  if (innerCard)
                    OvSheetInnerCard(
                      margin: EdgeInsets.fromLTRB(
                        OvSheetInnerCard.inset,
                        0,
                        OvSheetInnerCard.inset,
                        OvSheetInnerCard.inset +
                            MediaQuery.viewPaddingOf(ctx).bottom,
                      ),
                      padding: contentPadding,
                      child: builder(ctx),
                    )
                  else
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        OvSpacing.pageMargin,
                        title == null ? OvSpacing.gutterSm : 0,
                        OvSpacing.pageMargin,
                        OvSpacing.gutterXl +
                            MediaQuery.viewPaddingOf(ctx).bottom,
                      ),
                      child: builder(ctx),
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

Widget itemHairlineDivider(OpenVaultThemeTokens ov) => Divider(
  height: 1,
  thickness: 1,
  color: ov.outlineVariant.withValues(alpha: 0.40),
);

({IconData icon, Color color, String label}) itemPasswordStrengthMeta(
  String password,
  OpenVaultThemeTokens ov,
  AppLocalizations l10n,
) {
  final len = password.length;
  final hasDigit = RegExp(r'\d').hasMatch(password);
  final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(password);
  if (len >= 12 && hasDigit && hasSymbol) {
    return (
      icon: Symbols.verified_user,
      color: ov.success,
      label: l10n.itemPasswordStrengthStrong,
    );
  }
  if (len >= 8) {
    return (
      icon: Symbols.shield,
      color: ov.warning,
      label: l10n.itemPasswordStrengthFair,
    );
  }
  return (
    icon: Symbols.warning,
    color: ov.error,
    label: l10n.itemPasswordStrengthWeak,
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
  AppLocalizations l10n, {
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
          label: expired ? (l10n.itemStatusExpired) : (l10n.itemStatusValid),
          bg: expired
              ? ov.errorContainer.withValues(alpha: 0.70)
              : ov.surfaceContainerLow,
          fg: expired ? ov.error : ov.success,
        );
      case VaultItemKind.idCard:
        final idType = (item.fieldValue('id_type') ?? item.name).toLowerCase();
        final digits = (item.fieldValue('id_number') ?? '').replaceAll(
          RegExp(r'\D'),
          '',
        );
        if (idType.contains('chip') ||
            idType.contains('cccd') ||
            digits.length == 12) {
          return (
            label: 'Chip',
            bg: ov.secondaryContainer.withValues(alpha: 0.75),
            fg: ov.onSecondaryContainer,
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
          label: l10n.itemStatusPinned,
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.onSecondaryContainer,
        );
      // No invented status: badge only from real field data.
      case VaultItemKind.sshKey:
        final keyType = item.fieldValue('key_type')?.trim();
        if (keyType == null || keyType.isEmpty) return null;
        return (
          label: keyType,
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.onSecondaryContainer,
        );
      case VaultItemKind.apiCredential:
        final env = item.fieldValue('environment')?.trim();
        if (env == null || env.isEmpty) return null;
        return (
          label: env,
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.onSecondaryContainer,
        );
      case VaultItemKind.server:
        final port = item.fieldValue('port')?.trim();
        if (port == null || port.isEmpty) return null;
        return (
          label: 'SSH :$port',
          bg: ov.surfaceContainerLow,
          fg: ov.success,
        );
      case VaultItemKind.wifi:
        final security = item.fieldValue('security_type')?.trim();
        if (security == null || security.isEmpty) return null;
        return (
          label: security,
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.onSecondaryContainer,
        );
      default:
        return null;
    }
  }

  // Detail badge: real status only, otherwise the plain kind label.
  if (item.kind == VaultItemKind.passport ||
      item.kind == VaultItemKind.driverLicense) {
    final exp = _tryParseDocDate(item.fieldValue('expiry_date'));
    if (exp == null) {
      return (
        label: item.kind.labelL10n(l10n),
        bg: ov.secondaryContainer.withValues(alpha: 0.75),
        fg: ov.onSecondaryContainer,
      );
    }
    final expired = exp.isBefore(DateTime.now());
    return (
      label: expired ? (l10n.itemStatusExpired) : (l10n.itemStatusValid),
      bg: expired
          ? ov.errorContainer.withValues(alpha: 0.70)
          : ov.surfaceContainerLow,
      fg: expired ? ov.error : ov.success,
    );
  }
  if (item.kind == VaultItemKind.idCard) {
    final idType = (item.fieldValue('id_type') ?? '').toLowerCase();
    final digits = (item.fieldValue('id_number') ?? '').replaceAll(
      RegExp(r'\D'),
      '',
    );
    final hasChip =
        idType.contains('chip') ||
        idType.contains('cccd') ||
        digits.length == 12;
    return (
      label: hasChip ? 'Chip' : item.kind.labelL10n(l10n),
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    );
  }

  return switch (item.kind) {
    VaultItemKind.login => (
      label: item.hasPasskey && item.hasTotp
          ? 'Passkey + 2FA'
          : item.hasPasskey
          ? 'Passkey'
          : item.hasTotp
          ? '2FA'
          : (l10n.itemBadgeLogin),
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.paymentCard => (
      label: (item.cardBrand ?? '').isNotEmpty ? item.cardBrand! : 'Card',
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.bankAccount => (
      label: l10n.itemBadgeBank,
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.cryptoWallet => (
      label: (item.fieldValue('token_standard')?.trim().isNotEmpty ?? false)
          ? item.fieldValue('token_standard')!.trim()
          : (l10n.itemBadgeCrypto),
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.membershipCard => (
      label: (item.fieldValue('tier')?.trim().isNotEmpty ?? false)
          ? item.fieldValue('tier')!.trim()
          : (l10n.itemBadgeMember),
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.passport || VaultItemKind.driverLicense => (
      label: l10n.itemStatusValid,
      bg: ov.surfaceContainerLow,
      fg: ov.success,
    ),
    VaultItemKind.idCard => (
      label: 'Chip',
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.medicalRecord => (
      label: item.fieldValue('blood_type') ?? (l10n.itemBadgeMedical),
      bg: ov.errorContainer.withValues(alpha: 0.70),
      fg: ov.error,
    ),
    VaultItemKind.secureNote => (
      label: l10n.itemBadgeEncrypted,
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.identity => (
      label: l10n.itemBadgeIdentity,
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.softwareLicense => (
      label: l10n.itemBadgeSoftware,
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.sshKey => (
      label: (item.fieldValue('key_type')?.trim().isNotEmpty ?? false)
          ? item.fieldValue('key_type')!.trim()
          : 'SSH Key',
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.apiCredential => (
      label: (item.fieldValue('environment')?.trim().isNotEmpty ?? false)
          ? item.fieldValue('environment')!.trim()
          : 'API',
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.server => (
      label: (item.fieldValue('port')?.trim().isNotEmpty ?? false)
          ? 'SSH :${item.fieldValue('port')!.trim()}'
          : (l10n.itemBadgeServer),
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
    VaultItemKind.wifi => (
      label: (item.fieldValue('security_type')?.trim().isNotEmpty ?? false)
          ? item.fieldValue('security_type')!.trim()
          : 'Wi-Fi',
      bg: ov.secondaryContainer.withValues(alpha: 0.75),
      fg: ov.onSecondaryContainer,
    ),
  };
}

/// Swipe actions on vault item rows (Bùi 2026-12-20), consistent
/// across Kho/category/folder/search/favourites:
///  - swipe left→right (startToEnd): "Chuyển thư mục" folder picker
///  - swipe right→left (endToStart): "Xoá" soft-delete to trash
///    with confirmation + undo, never permanent.
/// The row itself never dismisses: state updates remove/move it, and
/// cancelling leaves it unchanged. A deliberate 35% threshold keeps
/// the predictive-back edge gesture winning at the screen edge.
class SwipeVaultItemRow extends ConsumerStatefulWidget {
  const SwipeVaultItemRow({super.key, required this.item, required this.child});

  final VaultItem item;
  final Widget child;

  @override
  ConsumerState<SwipeVaultItemRow> createState() => _SwipeVaultItemRowState();
}

class _SwipeVaultItemRowState extends ConsumerState<SwipeVaultItemRow> {
  bool _thresholdBuzzed = false;

  String _t(String vi, String en) =>
      context.l10n.localeName.startsWith('vi') ? vi : en;

  Widget _background({
    required Alignment alignment,
    required Color color,
    required IconData icon,
    required String label,
  }) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(OvRadius.lg),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _moveToFolder() async {
    final folders = ref.read(vaultStateProvider).folders;
    final picked = await showItemGlassSheet<Object?>(
      context: context,
      title: _t('Chuyển thư mục', 'Move to folder'),
      showCloseButton: true,
      contentPadding: const EdgeInsets.symmetric(vertical: OvSpacing.gutterSm),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                OvSheetOptionRow(
                  icon: Symbols.folder_off,
                  title: _t('Không thư mục', 'No folder'),
                  selected: widget.item.folderId == null,
                  onTap: () => Navigator.of(ctx).pop('__none__'),
                ),
                for (final folder in folders) ...[
                  const OvSheetDivider(),
                  OvSheetOptionRow(
                    icon: Symbols.folder,
                    title: folder.name,
                    selected: widget.item.folderId == folder.id,
                    onTap: () => Navigator.of(ctx).pop(folder.id),
                  ),
                ],
                const OvSheetDivider(),
                OvSheetOptionRow(
                  icon: Symbols.create_new_folder,
                  title: _t('Tạo thư mục mới', 'Create folder'),
                  showCheck: false,
                  onTap: () => Navigator.of(ctx).pop('__create__'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!mounted || picked == null) return;
    final notifier = ref.read(vaultStateProvider.notifier);
    String? targetId;
    var clear = false;
    if (picked == '__none__') {
      clear = true;
    } else if (picked == '__create__') {
      final name = await _promptFolderName();
      if (!mounted || name == null || name.trim().isEmpty) return;
      final created = await notifier.syncCreateFolder(name.trim());
      if (!mounted) return;
      if (created == null) {
        _snack(ref.read(vaultStateProvider).syncStatus);
        return;
      }
      targetId = created.id;
    } else {
      targetId = picked as String;
    }
    if (!clear && targetId == widget.item.folderId) return;
    if (clear && widget.item.folderId == null) return;
    // Optimistic: move shows immediately; encrypted save (and a
    // just-created folder ahead of it) syncs in the background.
    notifier.saveItemOptimistic(
      widget.item.copyWith(folderId: targetId, clearFolder: clear),
    );
    if (!mounted) return;
    _snack(_t('Đã chuyển thư mục', 'Moved to folder'));
  }

  Future<String?> _promptFolderName() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('Tạo thư mục', 'Create folder')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: _t('Tên thư mục', 'Folder name'),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(_t('Huỷ', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: Text(_t('Tạo', 'Create')),
          ),
        ],
      ),
    );
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('Xoá mục này?', 'Delete this item?')),
        content: Text(
          _t(
            '"${widget.item.name}" sẽ vào Thùng rác, khôi phục được.',
            '"${widget.item.name}" moves to Trash and can be restored.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_t('Huỷ', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_t('Xoá', 'Delete')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final notifier = ref.read(vaultStateProvider.notifier);
    final ok = await notifier.syncSoftDelete(widget.item.id);
    if (!mounted) return;
    if (!ok) {
      _snack(ref.read(vaultStateProvider).syncStatus);
      return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(_t('Đã chuyển vào Thùng rác', 'Moved to Trash')),
          action: SnackBarAction(
            label: _t('Hoàn tác', 'Undo'),
            onPressed: () => notifier.syncRestore(widget.item.id),
          ),
        ),
      );
  }

  void _snack(String message) {
    if (!mounted || message.isEmpty) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Dismissible(
      key: ValueKey('swipe-${widget.item.id}'),
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.35,
        DismissDirection.endToStart: 0.35,
      },
      movementDuration: const Duration(milliseconds: 220),
      background: _background(
        alignment: Alignment.centerLeft,
        color: ov.primaryContainer,
        icon: Symbols.drive_file_move,
        label: _t('Chuyển thư mục', 'Move to folder'),
      ),
      secondaryBackground: _background(
        alignment: Alignment.centerRight,
        color: ov.error,
        icon: Symbols.delete,
        label: _t('Xoá', 'Delete'),
      ),
      onUpdate: (details) {
        if (details.progress >= 0.35 && !_thresholdBuzzed) {
          _thresholdBuzzed = true;
          HapticFeedback.mediumImpact();
        } else if (details.progress < 0.2) {
          _thresholdBuzzed = false;
        }
      },
      confirmDismiss: (direction) async {
        HapticFeedback.mediumImpact();
        if (direction == DismissDirection.startToEnd) {
          await _moveToFolder();
        } else {
          await _delete();
        }
        // Never dismiss the row itself: list state owns removal.
        return false;
      },
      child: widget.child,
    );
  }
}
