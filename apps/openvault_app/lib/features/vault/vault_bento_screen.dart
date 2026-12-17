import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/account_avatar.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../core/widgets/ov_animations.dart';
import '../../l10n/app_localizations.dart';
import '../items/item_shared_widgets.dart';
import '../items/new_item_picker_sheet.dart';
import 'financial_wallet_stack.dart';

List<BoxShadow> _vaultOrbShadow(OpenVaultThemeTokens ov) => [
      BoxShadow(
        color: ov.primaryContainer.withValues(alpha: 0.44),
        blurRadius: 32,
        spreadRadius: -8,
        offset: const Offset(0, 14),
      ),
    ];

void _copyAndNotify(
  BuildContext context,
  WidgetRef ref,
  String value,
  String label,
) {
  if (value.trim().isEmpty) return;
  ref.read(clipboardCountdownProvider.notifier).copySensitive(
        label: label,
        value: value,
      );
  HapticFeedback.selectionClick();
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(label),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1600),
      ),
    );
}

Future<bool> _confirmPermanentDelete(
  BuildContext context, {
  required bool isVi,
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final ov = context.ov;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: ov.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          style: TextButton.styleFrom(shape: const StadiumBorder()),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(isVi ? 'Hủy' : 'Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: ov.error,
            foregroundColor: ov.onError,
            shape: const StadiumBorder(),
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed == true;
}

class _CreateFolderDialog extends StatefulWidget {
  const _CreateFolderDialog({
    required this.title,
    required this.labelText,
    required this.cancelText,
    required this.createText,
  });

  final String title;
  final String labelText;
  final String cancelText;
  final String createText;

  @override
  State<_CreateFolderDialog> createState() => _CreateFolderDialogState();
}

class _CreateFolderDialogState extends State<_CreateFolderDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      backgroundColor: ov.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.labelText,
            style: textTheme.labelSmall
                ?.copyWith(color: ov.onSurfaceVariant),
          ),
          const SizedBox(height: OvSpacing.gutterXs),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterMd,
              vertical: OvSpacing.gutterSm,
            ),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLow,
              borderRadius: BorderRadius.circular(OvRadius.lg),
            ),
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              style: textTheme.bodyMedium,
              decoration: const InputDecoration(
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(shape: const StadiumBorder()),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelText),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: ov.primaryContainer,
            foregroundColor: ov.onPrimary,
            shape: const StadiumBorder(),
          ),
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: Text(widget.createText),
        ),
      ],
    );
  }
}

String _itemCopyPayload(VaultItem item) {
  if (item.kind == VaultItemKind.server) {
    final host = item.fieldValue('hostname') ?? '';
    final user = item.fieldValue('username') ?? '';
    final port = item.fieldValue('port') ?? '';
    if (host.isNotEmpty && user.isNotEmpty) {
      return port.isNotEmpty && port != '22'
          ? 'ssh $user@$host -p $port'
          : 'ssh $user@$host';
    }
    if (host.isNotEmpty) return host;
  }
  if (item.kind == VaultItemKind.wifi) {
    return item.fieldValue('password') ?? item.fieldValue('ssid') ?? item.name;
  }
  return item.password ??
      item.fieldValue('api_key') ??
      item.fieldValue('private_key') ??
      item.fieldValue('license_key') ??
      item.fieldValue('seed_phrase') ??
      item.fieldValue('account_number') ??
      item.fieldValue('member_id') ??
      item.cardNumber ??
      item.username ??
      item.notes ??
      item.name;
}

class _VaultGlassBackButton extends StatelessWidget {
  const _VaultGlassBackButton();

  @override
  Widget build(BuildContext context) {
    return ItemGlassCircleButton(
      icon: Symbols.arrow_back,
      iconSize: 22,
      onTap: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/items');
        }
      },
    );
  }
}

class _VaultAddOrb extends StatelessWidget {
  const _VaultAddOrb({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Material(
      color: ov.primaryContainer,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Ink(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: ov.primaryContainer,
            shape: BoxShape.circle,
            boxShadow: _vaultOrbShadow(ov),
          ),
          child: Center(
            child: Icon(Symbols.add, size: 22, color: ov.onPrimary),
          ),
        ),
      ),
    );
  }
}

class _VaultFilterPill extends StatelessWidget {
  const _VaultFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Material(
      color: selected
          ? ov.primaryContainer
          : ov.surfaceContainerLowest.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(OvRadius.full),
      child: InkWell(
        borderRadius: BorderRadius.circular(OvRadius.full),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterMd,
            vertical: 6,
          ),
          child: Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: selected ? ov.onPrimary : ov.onSurfaceVariant,
                ),
          ),
        ),
      ),
    );
  }
}

class _VaultGroupedCard extends StatelessWidget {
  const _VaultGroupedCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

class _VaultItemRow extends ConsumerWidget {
  const _VaultItemRow({
    required this.item,
    required this.isVi,
    this.isHighlighted = false,
  });

  final VaultItem item;
  final bool isVi;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final payload = _itemCopyPayload(item);

    return Material(
      color: Colors.transparent,
      child: InkWell(
      onTap: () => context.push('/items/detail/${item.id}'),
      onLongPress: () => _copyAndNotify(context, ref, payload, isVi ? 'Đã sao chép ${item.name}' : 'Copied ${item.name}'),
      borderRadius: BorderRadius.circular(OvRadius.lg),
      highlightColor: ov.primaryContainer.withValues(alpha: 0.35),
      splashColor: Colors.transparent,
      hoverColor: ov.primaryContainer.withValues(alpha: 0.25),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterSm,
          vertical: OvSpacing.gutterMd,
        ),
        child: Row(
          children: [
            BrandAvatar(
              title: item.name,
              customIconBase64: item.ovIcon,
              domain: item.primaryDomain,
              fallbackIcon: item.kind.icon,
              preferKindIcon: item.kind != VaultItemKind.login,
              size: 40,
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
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium
                              ?.copyWith(color: ov.onSurface),
                        ),
                      ),
                      if (item.hasPasskey) ...[
                        const SizedBox(width: OvSpacing.gutterXs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: ov.secondaryContainer.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Passkey',
                            style: textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: ov.primary,
                            ),
                          ),
                        ),
                      ] else if (item.hasTotp) ...[
                        const SizedBox(width: OvSpacing.gutterXs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: ov.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '2FA',
                            style: textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: ov.success,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle(isVi),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall
                        ?.copyWith(color: ov.onSurfaceVariant),
                  ),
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

/// 1:1 Stitch Vault Bento Screen (`VAULT_BENTO.html` + `VAULT_EMPTY.html`).
class VaultBentoScreen extends ConsumerStatefulWidget {
  const VaultBentoScreen({super.key});

  @override
  ConsumerState<VaultBentoScreen> createState() => _VaultBentoScreenState();
}

class _VaultBentoScreenState extends ConsumerState<VaultBentoScreen> {
  int _cardIndex = 0;
  int _totpIndex = 0;

  String _cardTail(VaultItem item) {
    final raw = item.cardNumber?.replaceAll(RegExp(r'\s+'), '') ?? '';
    if (raw.length >= 4) {
      return '*** ${raw.substring(raw.length - 4)}';
    }
    return '—';
  }

  Future<void> _createFolderDialog(bool isVi) async {
    final l10n = AppLocalizations.of(context);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _CreateFolderDialog(
        title: l10n.vaultNewFolder,
        labelText: isVi ? 'Tên thư mục' : 'Folder name',
        cancelText: l10n.vaultCancel,
        createText: isVi ? 'Tạo' : 'Create',
      ),
    );
    if (name != null && name.isNotEmpty) {
      final created =
          await ref.read(vaultStateProvider.notifier).syncCreateFolder(name);
      if (created == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ref.read(vaultStateProvider).syncStatus)),
        );
      }
    }
  }

  String _profileFirstName(String email, bool isVi) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return isVi ? 'Tài khoản' : 'Account';
    final local = trimmed.split('@').first.split('.').first.trim();
    if (local.isEmpty) return isVi ? 'Tài khoản' : 'Account';
    return '${local[0].toUpperCase()}${local.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final auth = ref.watch(authStateProvider);
    final active = vault.activeItems;

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          bottom: false,
          child: active.isEmpty
              ? _buildEmptyState(context, ov, isVi)
              : _buildPopulatedBento(context, ov, isVi, vault, auth, active),
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    OpenVaultThemeTokens ov,
    bool isVi,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterXl,
        OvSpacing.pageMargin,
        OvSpacing.dockClearance,
      ),
      child: Column(
        children: [
          OvEntrance(
            index: 0,
            child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isVi ? 'Kho lưu trữ' : 'Vault',
                      style: textTheme.headlineLarge
                          ?.copyWith(color: ov.onSurface),
                    ),
                    Text(
                      isVi ? '0 mục đã lưu' : '0 saved items',
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 40,
                height: 40,
                child: OvLiquidGlassSurface(
                  style: OvGlassStyle.pill,
                  showBorder: false,
                  isCircle: true,
                  tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
                  onTap: () => context.push('/search'),
                  child: Center(
                    child: Icon(Symbols.search, size: 20, color: ov.onSurface),
                  ),
                ),
              ),
            ],
            ),
          ),
          Expanded(
            child: OvEntrance(
              index: 1,
              child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLow,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          color: ov.primaryContainer,
                          shape: BoxShape.circle,
                          boxShadow: _vaultOrbShadow(ov),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Symbols.shield,
                          size: 36,
                          color: ov.onPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterXl),
                    Text(
                      isVi
                          ? 'Kho lưu trữ của bạn đang trống'
                          : 'Your vault is empty',
                      textAlign: TextAlign.center,
                      style: textTheme.headlineMedium
                          ?.copyWith(color: ov.onSurface),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: Text(
                        isVi
                            ? 'Bắt đầu lưu mật khẩu, thẻ thanh toán và khóa bảo mật đầu tiên chỉ trong vài giây.'
                            : 'Start storing your first passwords, payment cards, and security keys in seconds.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterXl),
                    SizedBox(
                      width: double.infinity,
                      child: Material(
                        color: ov.primaryContainer,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        child: InkWell(
                          onTap: () => showNewItemPickerSheet(context),
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          child: Ink(
                            height: 48,
                            decoration: BoxDecoration(
                              color: ov.primaryContainer,
                              borderRadius:
                                  BorderRadius.circular(OvRadius.full),
                              boxShadow: _vaultOrbShadow(ov),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Symbols.add, size: 20, color: ov.onPrimary),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Text(
                                  isVi
                                      ? 'Thêm mục đầu tiên'
                                      : 'Add first item',
                                  style: textTheme.labelLarge
                                      ?.copyWith(color: ov.onPrimary),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPopulatedBento(
    BuildContext context,
    OpenVaultThemeTokens ov,
    bool isVi,
    VaultState vault,
    AuthState auth,
    List<VaultItem> active,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final displayName = auth.displayName.trim();
    final firstName = displayName.isNotEmpty
        ? displayName
        : _profileFirstName(auth.email, isVi);

    final logins = active.where((i) => i.kind == VaultItemKind.login).toList();
    final passkeyCount = logins.where((i) => i.hasPasskey).length;
    final cards = active
        .where(
          (i) =>
              i.kind == VaultItemKind.paymentCard ||
              i.kind == VaultItemKind.bankAccount,
        )
        .toList();
    final totps = vault.totpItems;
    final notesAndDocs = active
        .where(
          (i) =>
              i.kind == VaultItemKind.secureNote ||
              i.kind == VaultItemKind.wifi ||
              i.kind == VaultItemKind.passport ||
              i.kind == VaultItemKind.idCard,
        )
        .toList();

    final safeCard =
        cards.isNotEmpty ? cards[_cardIndex % cards.length] : null;
    final pinned = vault.pinnedKinds.take(4).toList();
    final wideKind = pinned.length >= 4 ? pinned[3] : null;
    final wideCount = wideKind == null
        ? notesAndDocs.length
        : active.where((i) => i.kind == wideKind).length;
    final widePalette =
        wideKind == null ? null : ovKindPalette(wideKind, ov);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterXl,
        OvSpacing.pageMargin,
        OvSpacing.dockClearance,
      ),
      children: [
        // Header Row + Profile Pill
        OvEntrance(
          index: 0,
          child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isVi ? 'Kho Lưu Trữ' : 'Vault Items',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        textTheme.displayLarge?.copyWith(color: ov.onSurface),
                  ),
                  Text(
                    isVi
                        ? '${active.length} mục đã mã hóa · AES-256'
                        : '${active.length} encrypted items · AES-256',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            OvLiquidGlassSurface(
              style: OvGlassStyle.pill,
              showBorder: false,
              borderRadius: BorderRadius.circular(OvRadius.full),
              tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.80),
              onTap: () => context.push('/settings'),
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.gutterXs,
                OvSpacing.gutterXs,
                OvSpacing.gutterMd,
                OvSpacing.gutterXs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AccountAvatar(
                    email: auth.email,
                    displayName: firstName,
                    avatarBase64: auth.avatarBase64,
                    size: 32,
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 96),
                    child: Text(
                      firstName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          textTheme.bodySmall?.copyWith(color: ov.onSurface),
                    ),
                  ),
                ],
              ),
            ),
          ],
          ),
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        // Floating 44dp Search Pill
        OvEntrance(
          index: 1,
          child: OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          showBorder: false,
          borderRadius: BorderRadius.circular(OvRadius.full),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
          onTap: () => context.push('/search'),
          padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                Icon(Symbols.search, size: 20, color: ov.primary),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Text(
                    isVi ? 'Tìm nhanh trong kho...' : 'Quick search in vault...',
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium
                        ?.copyWith(color: ov.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterLg),

        // Pinned Categories Header
        OvEntrance(
          index: 2,
          child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
          child: Row(
            children: [
              Icon(
                Symbols.push_pin,
                size: 18,
                fill: 1.0,
                color: ov.primary,
              ),
              const SizedBox(width: OvSpacing.gutterXs),
              Expanded(
                child: Text(
                  isVi ? 'Loại mục đã ghim' : 'Pinned Categories',
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
                ),
              ),
              InkWell(
                onTap: () => context.push('/items/pins'),
                borderRadius: BorderRadius.circular(OvRadius.full),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Symbols.tune, size: 15, color: ov.primary),
                      const SizedBox(width: OvSpacing.gutterXs),
                      Text(
                        isVi ? 'Tùy chỉnh' : 'Customize',
                        style:
                            textTheme.labelSmall?.copyWith(color: ov.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterSm),

        // Asymmetric 6:6 Bento Row
        OvEntrance(
          index: 3,
          child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left Tall Royal Blue Feature Card: Logins + Passkeys
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => context.push('/items/category/login'),
                      child: Ink(
                        decoration: BoxDecoration(
                          color: ov.primary,
                          borderRadius: BorderRadius.circular(OvRadius.xl),
                          boxShadow: _vaultOrbShadow(ov),
                        ),
                        child: CustomPaint(
                          painter: _RoyalBentoRadarPainter(dotColor: ov.onPrimary),
                          child: Padding(
                            padding: const EdgeInsets.all(OvSpacing.gutterLg),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: ov.surfaceBright
                                            .withValues(alpha: 0.20),
                                        borderRadius:
                                            BorderRadius.circular(OvRadius.lg),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Symbols.passkey,
                                        size: 20,
                                        color: ov.onPrimary,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: OvSpacing.gutterSm,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ov.surfaceBright,
                                        borderRadius:
                                            BorderRadius.circular(OvRadius.full),
                                      ),
                                      child: Text(
                                        '$passkeyCount Key',
                                        style: OpenVaultTheme.monoStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: ov.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: OvSpacing.gutterXl),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${logins.length}',
                                      style: textTheme.displayLarge?.copyWith(
                                        color: ov.onPrimary,
                                      ),
                                    ),
                                    Text(
                                      isVi ? 'Đăng nhập' : 'Logins',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.titleMedium
                                          ?.copyWith(color: ov.onPrimary),
                                    ),
                                    Text(
                                      isVi
                                          ? 'Tài khoản & mật khẩu'
                                          : 'Accounts & passwords',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: ov.onPrimaryContainer,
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
                  ),
                ),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              // Right Stacked Interactive Tiles: Cards + Live 2FA
              Expanded(
                child: Column(
                  children: [
                    // Card Carousel Tile
                    Expanded(
                      child: OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        showBorder: false,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.85),
                        onTap: () =>
                            context.push('/items/category/payment_card'),
                        padding: const EdgeInsets.all(OvSpacing.gutterMd),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: ov.secondaryContainer
                                        .withValues(alpha: 0.65),
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.standard),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Symbols.credit_card,
                                    size: 18,
                                    color: ov.primary,
                                  ),
                                ),
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.secondaryContainer
                                          .withValues(alpha: 0.75),
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.full),
                                    ),
                                    child: Text(
                                      isVi
                                          ? '${cards.length} thẻ'
                                          : '${cards.length} cards',
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.labelSmall?.copyWith(
                                        fontSize: 11,
                                        color: ov.primary,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterXs),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  safeCard?.name ??
                                      (isVi ? 'Thẻ thanh toán' : 'Cards'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.titleMedium
                                      ?.copyWith(color: ov.onSurface),
                                ),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        safeCard == null
                                            ? '•••• ••••'
                                            : _cardTail(safeCard),
                                        overflow: TextOverflow.ellipsis,
                                        style: OpenVaultTheme.monoStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w400,
                                          color: ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 20,
                                      height: 12,
                                      child: Stack(
                                        children: [
                                          Positioned(
                                            left: 0,
                                            child: Container(
                                              width: 12,
                                              height: 12,
                                              decoration: BoxDecoration(
                                                color: ov.error
                                                    .withValues(alpha: 0.80),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            left: 7,
                                            child: Container(
                                              width: 12,
                                              height: 12,
                                              decoration: BoxDecoration(
                                                color: ov.warning
                                                    .withValues(alpha: 0.85),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterXs),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _BentoMiniDots(
                                  count: math.max(1, math.min(3, cards.length)),
                                  activeIndex: cards.isEmpty
                                      ? 0
                                      : (_cardIndex % cards.length) % 3,
                                ),
                                _MiniCycleBtn(
                                  onTap: cards.length > 1
                                      ? () => setState(() => _cardIndex++)
                                      : null,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    // Live 2FA TOTP Tile (isolated 1Hz ticker)
                    Expanded(
                      child: pinned.length >= 3
                          ? _buildPinnedSmallTile(
                              context, ov, isVi, pinned[2], active)
                          : _VaultTotpBentoTile(
                              totps: totps,
                              totpIndex: _totpIndex,
                              isVi: isVi,
                              onCycle: () => setState(() => _totpIndex++),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterMd),

        // Ghi chú mật & Tài liệu row removed per Bùi (in Tất cả loại mục)
        if (false)
        OvEntrance(
          index: 4,
          child: Material(
          color: Colors.transparent,
          child: InkWell(
          onTap: () => context.push(
              '/items/category/${wideKind?.wireId ?? 'secure_note'}'),
          borderRadius: BorderRadius.circular(OvRadius.xl),
          splashColor: Colors.transparent,
          highlightColor: ov.primary.withValues(alpha: 0.04),
          hoverColor: ov.primary.withValues(alpha: 0.04),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterXs,
              vertical: OvSpacing.gutterMd,
            ),
            child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: widePalette?.bg ?? ov.warningSoft,
                  borderRadius: BorderRadius.circular(OvRadius.lg),
                ),
                alignment: Alignment.center,
                child: Icon(
                  wideKind?.icon ?? Symbols.description,
                  size: 20,
                  color: widePalette?.fg ?? ov.warning,
                ),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      wideKind == null
                          ? (isVi
                              ? 'Ghi chú mật & Tài liệu'
                              : 'Secure Notes & Docs')
                          : (isVi ? wideKind.labelVi : wideKind.labelEn), 
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          textTheme.titleMedium?.copyWith(color: ov.onSurface),
                    ),
                    Text(
                      wideKind == null
                          ? (isVi
                              ? 'Khóa khôi phục, Wi-Fi, giấy tờ'
                              : 'Recovery keys, Wi-Fi, documents')
                          : (isVi ? '$wideCount mục' : '$wideCount items'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              Text(
                '$wideCount',
                style: OpenVaultTheme.monoStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: ov.onSurface,
                ),
              ),
              Icon(
                Symbols.chevron_right,
                size: 22,
                color: ov.onSurfaceVariant,
              ),
            ],
            ),
          ),
          ),
          ),
        ),
        // All 16 Item Types Entry Strip (flat row)
        OvEntrance(
          index: 5,
          child: Material(
          color: Colors.transparent,
          child: InkWell(
          onTap: () => context.push('/items/types'),
          borderRadius: BorderRadius.circular(OvRadius.xl),
          splashColor: Colors.transparent,
          highlightColor: ov.primary.withValues(alpha: 0.04),
          hoverColor: ov.primary.withValues(alpha: 0.04),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterXs,
              vertical: OvSpacing.gutterMd,
            ),
            child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: ov.accentSoft,
                  borderRadius: BorderRadius.circular(OvRadius.lg),
                ),
                alignment: Alignment.center,
                child: Icon(Symbols.apps, size: 20, color: ov.primary),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isVi ? 'Tất cả loại mục' : 'All Item Types',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          textTheme.titleMedium?.copyWith(color: ov.onSurface),
                    ),
                    Text(
                      isVi
                          ? 'Danh tính, API, Ví crypto, Máy chủ...'
                          : 'Identities, APIs, Crypto wallets, Servers...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Icon(Symbols.chevron_right, size: 22, color: ov.primary),
            ],
            ),
          ),
          ),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterLg),

        // Folders Section
        OvEntrance(
          index: 6,
          child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isVi ? 'Thư mục' : 'Folders',
                style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
              ),
              InkWell(
                onTap: () => _createFolderDialog(isVi),
                borderRadius: BorderRadius.circular(OvRadius.sm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    isVi ? '+ Tạo mới' : '+ New',
                    style: textTheme.labelSmall?.copyWith(color: ov.primary),
                  ),
                ),
              ),
            ],
          ),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < vault.folders.length; i++) ...[
              OvEntrance(
                key: ValueKey('vault-folder-${vault.folders[i].id}'),
                index: (7 + i).clamp(0, 8),
                child: _buildFolderRow(
                  context,
                  ov,
                  isVi,
                  vault.folders[i],
                  active,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildPinnedSmallTile(
    BuildContext context,
    OpenVaultThemeTokens ov,
    bool isVi,
    VaultItemKind kind,
    List<VaultItem> active,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final palette = ovKindPalette(kind, ov);
    final count = active.where((i) => i.kind == kind).length;
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
      onTap: () => context.push('/items/category/${kind.wireId}'),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: palette.bg,
              borderRadius: BorderRadius.circular(OvRadius.standard),
            ),
            alignment: Alignment.center,
            child: Icon(kind.icon, size: 18, color: palette.fg),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isVi ? kind.labelVi : kind.labelEn,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
              ),
              Text(
                isVi ? '$count mục' : '$count items',
                style: textTheme.bodySmall
                    ?.copyWith(color: ov.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFolderRow(
    BuildContext context,
    OpenVaultThemeTokens ov,
    bool isVi,
    VaultFolder folder,
    List<VaultItem> active,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final count = active.where((i) => i.folderId == folder.id).length;
    final lower = folder.name.toLowerCase();
    final (icon, bg, fg) = lower.contains('tài chính') || lower.contains('fin')
        ? (Symbols.account_balance, ov.successSoft, ov.success)
        : (lower.contains('cá nhân') || lower.contains('person')
            ? (
                Symbols.person,
                ov.secondaryContainer.withValues(alpha: 0.60),
                ov.primary
              )
            : (Symbols.work, ov.accentSoft, ov.primary));

    return Material(
      color: Colors.transparent,
      child: InkWell(
      onTap: () => context.push('/items/folder/${folder.id}'),
      borderRadius: BorderRadius.circular(OvRadius.xl),
      splashColor: Colors.transparent,
      highlightColor: ov.primary.withValues(alpha: 0.04),
      hoverColor: ov.primary.withValues(alpha: 0.04),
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
                color: bg,
                borderRadius: BorderRadius.circular(OvRadius.lg),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 18, color: fg),
            ),
            const SizedBox(width: OvSpacing.gutterMd),
            Expanded(
              child: Text(
                folder.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Text(
              isVi ? '$count mục' : '$count items',
              style: OpenVaultTheme.monoStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: ov.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: OvSpacing.gutterXs),
            Icon(
              Symbols.chevron_right,
              size: 20,
              color: ov.onSurfaceVariant,
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _RoyalBentoRadarPainter extends CustomPainter {
  const _RoyalBentoRadarPainter({required this.dotColor});

  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()..color = dotColor.withValues(alpha: 0.14);
    for (double y = 7; y < size.height; y += 14) {
      for (double x = 7; x < size.width; x += 14) {
        final fade = ((x / size.width) * 0.7 + 0.3).clamp(0.15, 0.9);
        dotPaint.color = dotColor.withValues(alpha: 0.13 * fade);
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }

    final center = Offset(size.width * 0.84, size.height * 0.49);
    for (final spec in [
      (r: 18.0, a: 0.06, fill: true),
      (r: 36.0, a: 0.16, fill: false),
      (r: 62.0, a: 0.12, fill: false),
      (r: 90.0, a: 0.08, fill: false),
    ]) {
      final p = Paint()
        ..color = dotColor.withValues(alpha: spec.a)
        ..style = spec.fill ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawCircle(center, spec.r, p);
    }
  }

  @override
  bool shouldRepaint(covariant _RoyalBentoRadarPainter oldDelegate) =>
      dotColor != oldDelegate.dotColor;
}

class _BentoMiniDots extends StatelessWidget {
  const _BentoMiniDots({required this.count, required this.activeIndex});

  final int count;
  final int activeIndex;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        final active = i == activeIndex;
        return AnimatedContainer(
          duration: OvMotion.stateChange,
          margin: const EdgeInsets.only(right: 4),
          width: active ? 12 : 4,
          height: 4,
          decoration: BoxDecoration(
            color: active ? ov.primaryContainer : ov.outlineVariant,
            borderRadius: BorderRadius.circular(OvRadius.full),
          ),
        );
      }),
    );
  }
}

class _MiniCycleBtn extends StatelessWidget {
  const _MiniCycleBtn({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OvRadius.full),
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: ov.secondaryContainer.withValues(alpha: 0.60),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(
          Symbols.chevron_right,
          size: 16,
          color: ov.primary,
        ),
      ),
    );
  }
}

/// 1:1 Stitch Customize Pinned Kinds (`VAULT_CUSTOMIZE_PINS.html`).
class CustomizePinnedKindsScreen extends ConsumerStatefulWidget {
  const CustomizePinnedKindsScreen({super.key});

  @override
  ConsumerState<CustomizePinnedKindsScreen> createState() =>
      _CustomizePinnedKindsScreenState();
}

class _CustomizePinnedKindsScreenState
    extends ConsumerState<CustomizePinnedKindsScreen> {
  late List<VaultItemKind> _pinned;

  @override
  void initState() {
    super.initState();
    _pinned = ref.read(vaultStateProvider).pinnedKinds.take(4).toList();
  }

  void _toggleRemove(VaultItemKind kind) {
    if (_pinned.length <= 1) return;
    setState(() => _pinned.remove(kind));
  }

  void _pinKind(VaultItemKind kind, bool isVi) {
    if (_pinned.contains(kind)) return;
    if (_pinned.length >= 4) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isVi
                  ? 'Bỏ ghim 1 mục trước khi thêm mới (tối đa 4)'
                  : 'Unpin 1 item before adding another (max 4)',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    setState(() => _pinned.add(kind));
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final active = vault.activeItems;
    final textTheme = Theme.of(context).textTheme;
    final available = VaultItemKind.values
        .where((k) => !_pinned.contains(k))
        .toList(growable: false);

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Contextual Header
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Row(
                  children: [
                    const _VaultGlassBackButton(),
                    const SizedBox(width: OvSpacing.gutterMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVi ? 'Tùy chỉnh' : 'Customize',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.headlineMedium
                                ?.copyWith(color: ov.onSurface),
                          ),
                          Text(
                            isVi
                                ? 'Chọn tối đa 4 mục hiển thị'
                                : 'Choose up to 4 items to show',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: ov.primaryContainer,
                        foregroundColor: ov.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                      ),
                      onPressed: () {
                        ref
                            .read(vaultStateProvider.notifier)
                            .setPinnedKinds(_pinned);
                        if (context.canPop()) context.pop();
                      },
                      child: Text(isVi ? 'Lưu' : 'Save'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Symbols.push_pin,
                              size: 18,
                              fill: 1.0,
                              color: ov.primary,
                            ),
                            const SizedBox(width: OvSpacing.gutterXs),
                            Text(
                              isVi ? 'Đang ghim' : 'Pinned',
                              style: textTheme.titleMedium
                                  ?.copyWith(color: ov.onSurface),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterSm,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: ov.secondaryContainer.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(OvRadius.full),
                          ),
                          child: Text(
                            '${_pinned.length} / 4',
                            style: OpenVaultTheme.monoStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: ov.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.90),
                      child: ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        itemCount: _pinned.length,
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            var target = newIndex;
                            if (target > oldIndex) target--;
                            final moved = _pinned.removeAt(oldIndex);
                            _pinned.insert(target, moved);
                          });
                        },
                        itemBuilder: (context, index) {
                          final kind = _pinned[index];
                          final count =
                              active.where((i) => i.kind == kind).length;
                          final palette = ovKindPalette(kind, ov);
                          final slotTag = switch (index) {
                            0 => isVi ? 'Thẻ chính' : 'Primary',
                            1 => isVi ? 'Ô nhỏ 1' : 'Tile 1',
                            2 => isVi ? 'Ô nhỏ 2' : 'Tile 2',
                            _ => isVi ? 'Dải ngang' : 'Full strip',
                          };
                          return Column(
                            key: ValueKey(kind),
                            children: [
                              if (index > 0)
                                Divider(
                                  height: 1,
                                  color: ov.outlineVariant
                                      .withValues(alpha: 0.40),
                                ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OvSpacing.gutterLg,
                                  vertical: OvSpacing.gutterMd,
                                ),
                                child: Row(
                                  children: [
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: Icon(
                                        Symbols.drag_indicator,
                                        size: 20,
                                        color: ov.outline,
                                      ),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterMd),
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: index == 0
                                            ? ov.primaryContainer
                                            : palette.bg,
                                        borderRadius: BorderRadius.circular(
                                          OvRadius.lg,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        kind.icon,
                                        size: 20,
                                        color: index == 0
                                            ? ov.onPrimary
                                            : palette.fg,
                                      ),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterMd),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  kind.label(isVi),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: textTheme.titleMedium
                                                      ?.copyWith(
                                                    color: ov.onSurface,
                                                  ),
                                                ),
                                              ),
                                              if (index == 0) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: ov.secondaryContainer
                                                        .withValues(
                                                            alpha: 0.75),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      4,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    slotTag,
                                                    style: textTheme.labelSmall
                                                        ?.copyWith(
                                                      fontSize: 10,
                                                      color: ov.primary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          Text(
                                            isVi
                                                ? '$count mục · $slotTag'
                                                : '$count items · $slotTag',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.bodySmall
                                                ?.copyWith(
                                              color: ov.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    InkWell(
                                      onTap: () => _toggleRemove(kind),
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.full),
                                      child: Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: ov.errorContainer
                                              .withValues(alpha: 0.60),
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Symbols.remove,
                                          size: 20,
                                          color: ov.error,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            isVi ? 'Danh mục' : 'Categories',
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium
                                ?.copyWith(color: ov.onSurface),
                          ),
                        ),
                        if (_pinned.length >= 4)
                          Text(
                            isVi
                                ? 'Bỏ ghim 1 mục để thêm'
                                : 'Unpin 1 to add',
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    _VaultGroupedCard(
                      children: [
                        for (final kind in available)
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
                                    color: ovKindPalette(kind, ov).bg,
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.lg),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    kind.icon,
                                    size: 18,
                                    color: ovKindPalette(kind, ov).fg,
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterMd),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        kind.label(isVi),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.titleMedium
                                            ?.copyWith(color: ov.onSurface),
                                      ),
                                      Text(
                                        isVi
                                            ? '${active.where((i) => i.kind == kind).length} mục'
                                            : '${active.where((i) => i.kind == kind).length} items',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                InkWell(
                                  onTap: () => _pinKind(kind, isVi),
                                  borderRadius:
                                      BorderRadius.circular(OvRadius.full),
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: ov.surfaceContainerLow,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      Symbols.add,
                                      size: 20,
                                      color: ov.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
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

/// 1:1 Stitch All 16 Item Types (`VAULT_ALL_TYPES.html`).
class AllItemTypesScreen extends ConsumerStatefulWidget {
  const AllItemTypesScreen({super.key});

  @override
  ConsumerState<AllItemTypesScreen> createState() => _AllItemTypesScreenState();
}

class _AllItemTypesScreenState extends ConsumerState<AllItemTypesScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final active = vault.activeItems;
    final trashedCount = vault.trashedItems.length;
    final textTheme = Theme.of(context).textTheme;
    final q = _query.trim().toLowerCase();

    int countOf(VaultItemKind kind) =>
        active.where((i) => i.kind == kind).length;

    bool matches(VaultItemKind kind) =>
        q.isEmpty ||
        kind.labelVi.toLowerCase().contains(q) ||
        kind.labelEn.toLowerCase().contains(q) ||
        kind.wireId.toLowerCase().contains(q);

    final popularKinds = [
      VaultItemKind.login,
      VaultItemKind.paymentCard,
      VaultItemKind.secureNote,
      VaultItemKind.identity,
    ].where(matches).toList();

    final financeKinds = [
      VaultItemKind.paymentCard,
      VaultItemKind.bankAccount,
      VaultItemKind.cryptoWallet,
      VaultItemKind.membershipCard,
    ].where(matches).toList();

    final documentKinds = [
      VaultItemKind.passport,
      VaultItemKind.idCard,
      VaultItemKind.driverLicense,
      VaultItemKind.medicalRecord,
      VaultItemKind.secureNote,
      VaultItemKind.identity,
    ].where(matches).toList();

    final techKinds = [
      VaultItemKind.softwareLicense,
      VaultItemKind.sshKey,
      VaultItemKind.apiCredential,
      VaultItemKind.server,
      VaultItemKind.wifi,
    ].where(matches).toList();

    final trashLabel = isVi ? 'Mục đã xóa gần đây' : 'Recently Deleted';
    final showTrash = q.isEmpty || trashLabel.toLowerCase().contains(q);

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
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const _VaultGlassBackButton(),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isVi ? 'Tất cả loại mục' : 'All Item Types',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.headlineMedium
                                    ?.copyWith(color: ov.onSurface),
                              ),
                              Text(
                                isVi
                                    ? '16 loại mục · ${active.length} mục'
                                    : '16 item types · ${active.length} items',
                                style: OpenVaultTheme.monoStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _VaultAddOrb(
                          onTap: () => showNewItemPickerSheet(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.85),
                      child: SizedBox(
                        height: 44,
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v),
                          textAlignVertical: TextAlignVertical.center,
                          decoration: InputDecoration(
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            prefixIcon: Icon(
                              Symbols.search,
                              size: 20,
                              color: ov.onSurfaceVariant,
                            ),
                            hintText: isVi
                                ? 'Đăng nhập, Thẻ, ví, ...'
                                : 'Logins, cards, wallets, ...',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    if (popularKinds.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterXs,
                        ),
                        child: Text(
                          isVi ? 'Phổ biến' : 'Popular',
                          style: textTheme.labelSmall
                              ?.copyWith(color: ov.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      _PopularGrid(
                        kinds: popularKinds,
                        isVi: isVi,
                        countOf: countOf,
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                    ],
                    if (financeKinds.isNotEmpty) ...[
                      _KindGroupSection(
                        title: isVi
                            ? 'Tài chính & Thành viên'
                            : 'Finance & Memberships',
                        kinds: financeKinds,
                        isVi: isVi,
                        countOf: countOf,
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                    ],
                    if (documentKinds.isNotEmpty) ...[
                      _KindGroupSection(
                        title: isVi
                            ? 'Giấy tờ & Hồ sơ'
                            : 'Documents & Personal',
                        kinds: documentKinds,
                        isVi: isVi,
                        countOf: countOf,
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                    ],
                    if (techKinds.isNotEmpty) ...[
                      _KindGroupSection(
                        title: isVi ? 'Kỹ thuật & Mạng' : 'Developer & Network',
                        kinds: techKinds,
                        isVi: isVi,
                        countOf: countOf,
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                    ],
                    if (showTrash)
                      OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        showBorder: false,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.90),
                        onTap: () => context.push('/items/trash'),
                        padding: const EdgeInsets.all(OvSpacing.gutterMd),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: ov.errorContainer.withValues(alpha: 0.60),
                                borderRadius:
                                    BorderRadius.circular(OvRadius.md),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Symbols.delete_outline,
                                size: 20,
                                color: ov.error,
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterMd),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    trashLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelLarge
                                        ?.copyWith(color: ov.onSurface),
                                  ),
                                  Text(
                                    isVi
                                        ? 'Khôi phục mục đã xóa trong 30 ngày'
                                        : 'Restore deleted items within 30 days',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.bodySmall
                                        ?.copyWith(color: ov.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterSm,
                                vertical: OvSpacing.gutterXs,
                              ),
                              decoration: BoxDecoration(
                                color: ov.surfaceContainerHigh,
                                borderRadius:
                                    BorderRadius.circular(OvRadius.full),
                              ),
                              child: Text(
                                '$trashedCount',
                                style: OpenVaultTheme.monoStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Icon(
                              Symbols.chevron_right,
                              size: 20,
                              color: ov.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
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

class _PopularGrid extends StatelessWidget {
  const _PopularGrid({
    required this.kinds,
    required this.isVi,
    required this.countOf,
  });

  final List<VaultItemKind> kinds;
  final bool isVi;
  final int Function(VaultItemKind) countOf;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final rows = <List<VaultItemKind>>[];
    for (var i = 0; i < kinds.length; i += 2) {
      rows.add(kinds.sublist(i, math.min(i + 2, kinds.length)));
    }
    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: OvSpacing.gutterSm),
          Row(
            children: [
              for (var c = 0; c < rows[r].length; c++) ...[
                if (c > 0) const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final k = rows[r][c];
                      final palette = ovKindPalette(k, ov);
                      return OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        showBorder: false,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.90),
                        onTap: () =>
                            context.push('/items/category/${k.wireId}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterSm,
                          vertical: OvSpacing.gutterMd,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: palette.bg,
                                borderRadius:
                                    BorderRadius.circular(OvRadius.md),
                              ),
                              alignment: Alignment.center,
                              child: Icon(k.icon, size: 18, color: palette.fg),
                            ),
                            const SizedBox(width: OvSpacing.gutterSm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    k.label(isVi),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelLarge
                                        ?.copyWith(color: ov.onSurface),
                                  ),
                                  Text(
                                    isVi
                                        ? '${countOf(k)} mục'
                                        : '${countOf(k)} items',
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w400,
                                      color: ov.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (rows[r].length == 1) const Spacer(),
            ],
          ),
        ],
      ],
    );
  }
}

class _KindGroupSection extends StatelessWidget {
  const _KindGroupSection({
    required this.title,
    required this.kinds,
    required this.isVi,
    required this.countOf,
  });

  final String title;
  final List<VaultItemKind> kinds;
  final bool isVi;
  final int Function(VaultItemKind) countOf;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
          child: Text(
            title,
            style: textTheme.labelSmall?.copyWith(color: ov.onSurfaceVariant),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        _VaultGroupedCard(
          children: [
            for (final kind in kinds)
              InkWell(
                onTap: () => context.push('/items/category/${kind.wireId}'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterMd,
                    vertical: OvSpacing.gutterMd,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ovKindPalette(kind, ov).bg,
                          borderRadius: BorderRadius.circular(OvRadius.md),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          kind.icon,
                          size: 18,
                          color: ovKindPalette(kind, ov).fg,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Text(
                          kind.label(isVi),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge
                              ?.copyWith(color: ov.onSurface),
                        ),
                      ),
                      Text(
                        '${countOf(kind)}',
                        style: OpenVaultTheme.monoStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: ov.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterXs),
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
      ],
    );
  }
}

/// 1:1 Stitch Folder Detail Screen (`VAULT_FOLDER_WORK.html`).
class VaultFolderDetailScreen extends ConsumerStatefulWidget {
  const VaultFolderDetailScreen({super.key, required this.folderId});

  final String folderId;

  @override
  ConsumerState<VaultFolderDetailScreen> createState() =>
      _VaultFolderDetailScreenState();
}

class _VaultFolderDetailScreenState
    extends ConsumerState<VaultFolderDetailScreen> {
  int _filter = 0; // 0 = All, 1 = Login, 2 = API/Key, 3 = Server

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final textTheme = Theme.of(context).textTheme;

    final folder = vault.folders.where((f) => f.id == widget.folderId).firstOrNull;
    final folderItems = vault.activeItems
        .where((i) => i.folderId == widget.folderId)
        .toList();

    final loginItems =
        folderItems.where((i) => i.kind == VaultItemKind.login).toList();
    final keyItems = folderItems
        .where(
          (i) =>
              i.kind == VaultItemKind.apiCredential ||
              i.kind == VaultItemKind.sshKey,
        )
        .toList();
    final serverItems = folderItems
        .where(
          (i) =>
              i.kind == VaultItemKind.server ||
              i.kind == VaultItemKind.softwareLicense,
        )
        .toList();

    final filtered = switch (_filter) {
      1 => loginItems,
      2 => keyItems,
      3 => serverItems,
      _ => folderItems,
    };

    final quick = filtered.take(3).toList();
    final rest = filtered.skip(3).toList();

    final pills = [
      (
        label: isVi
            ? 'Tất cả (${folderItems.length})'
            : 'All (${folderItems.length})'
      ),
      (
        label: isVi
            ? 'Đăng nhập (${loginItems.length})'
            : 'Logins (${loginItems.length})'
      ),
      (
        label: isVi
            ? 'API & Key (${keyItems.length})'
            : 'API & Key (${keyItems.length})'
      ),
      (
        label: isVi
            ? 'Máy chủ (${serverItems.length})'
            : 'Servers (${serverItems.length})'
      ),
    ];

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
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const _VaultGlassBackButton(),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      folder?.name ??
                                          (isVi ? 'Thư mục' : 'Folder'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.headlineMedium
                                          ?.copyWith(color: ov.onSurface),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.secondaryContainer
                                          .withValues(alpha: 0.75),
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.full),
                                    ),
                                    child: Text(
                                      isVi
                                          ? '${folderItems.length} mục'
                                          : '${folderItems.length} items',
                                      style: OpenVaultTheme.monoStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: ov.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                isVi
                                    ? 'Mã hóa AES-256 đầu cuối'
                                    : 'End-to-end AES-256 encrypted',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        _VaultAddOrb(
                          onTap: () => context.push('/items/new'),
                        ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (var i = 0; i < pills.length; i++) ...[
                              if (i > 0)
                                const SizedBox(width: OvSpacing.gutterSm),
                              _VaultFilterPill(
                                label: pills[i].label,
                                selected: _filter == i,
                                onTap: () => setState(() => _filter = i),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(OvSpacing.gutterXl),
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Symbols.folder_open,
                                  size: 40,
                                  color: ov.primary,
                                ),
                                const SizedBox(height: OvSpacing.gutterSm),
                                Text(
                                  isVi
                                      ? 'Chưa có mục nào phù hợp'
                                      : 'No matching items in folder',
                                  style: textTheme.titleMedium,
                                ),
                              ],
                            ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(
                          OvSpacing.pageMargin,
                          0,
                          OvSpacing.pageMargin,
                          OvSpacing.gutterXl,
                        ),
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isVi ? 'Truy cập nhanh' : 'Quick Access',
                                style: textTheme.titleMedium
                                    ?.copyWith(color: ov.onSurface),
                              ),
                              Text(
                                isVi
                                    ? '${quick.length} mục'
                                    : '${quick.length} items',
                                style: textTheme.bodySmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          _VaultGroupedCard(
                            children: [
                              for (var i = 0; i < quick.length; i++)
                                _VaultItemRow(
                                  item: quick[i],
                                  isVi: isVi,
                                  isHighlighted: i == 0,
                                ),
                            ],
                          ),
                          if (rest.isNotEmpty) ...[
                            const SizedBox(height: OvSpacing.gutterLg),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  isVi
                                      ? 'Tài khoản & Hạ tầng'
                                      : 'More in Folder',
                                  style: textTheme.titleMedium
                                      ?.copyWith(color: ov.onSurface),
                                ),
                                Text(
                                  isVi
                                      ? '${rest.length} mục'
                                      : '${rest.length} items',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            _VaultGroupedCard(
                              children: [
                                for (final item in rest)
                                  _VaultItemRow(item: item, isVi: isVi),
                              ],
                            ),
                          ],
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

/// 1:1 Stitch Category List Screen covering Financial 3D Depth Wallets
/// (`CAT_PAYMENT_CARDS`, `CAT_BANK_ACCOUNTS`, `CAT_CRYPTO_WALLETS`, `CAT_MEMBERSHIP_3D`)
/// and Personal & Documents (`CAT_PASSPORT`, `CAT_ID_CARD`, `CAT_DRIVER_LICENSE`,
/// `CAT_MEDICAL`, `CAT_NOTES`, `CAT_IDENTITY`), plus Technical categories.
class VaultCategoryListScreen extends ConsumerStatefulWidget {
  const VaultCategoryListScreen({super.key, required this.kind});

  final VaultItemKind kind;

  @override
  ConsumerState<VaultCategoryListScreen> createState() =>
      _VaultCategoryListScreenState();
}

class _VaultCategoryListScreenState
    extends ConsumerState<VaultCategoryListScreen> {
  int _filterIndex = 0;
  bool _expandedWallet = false;

  bool get _isFinancial => switch (widget.kind) {
        VaultItemKind.paymentCard ||
        VaultItemKind.bankAccount ||
        VaultItemKind.cryptoWallet ||
        VaultItemKind.membershipCard =>
          true,
        _ => false,
      };

  String _subtitle(bool isVi) => switch (widget.kind) {
        VaultItemKind.paymentCard => isVi
            ? 'Số thẻ, hạn dùng & mã CVV'
            : 'Card numbers, expiry & CVV',
        VaultItemKind.bankAccount => isVi
            ? 'Số tài khoản, SWIFT & chi nhánh'
            : 'Account numbers, SWIFT & branch',
        VaultItemKind.cryptoWallet => isVi
            ? 'Địa chỉ ví & cụm từ khôi phục'
            : 'Wallet addresses & recovery phrases',
        VaultItemKind.membershipCard => isVi
            ? 'Mã hội viên & mã vạch quét nhanh'
            : 'Member IDs & fast-scan barcodes',
        VaultItemKind.passport => isVi
            ? 'Hộ chiếu & thông tin xuất nhập cảnh'
            : 'Passports & travel documents',
        VaultItemKind.idCard => isVi
            ? 'Căn cước công dân & giấy tờ định danh'
            : 'National ID & identity cards',
        VaultItemKind.driverLicense => isVi
            ? 'Giấy phép lái xe quốc gia & quốc tế'
            : 'National & international licenses',
        VaultItemKind.medicalRecord => isVi
            ? 'Bảo hiểm y tế, nhóm máu & liên hệ khẩn cấp'
            : 'Health insurance, blood type & emergency contact',
        VaultItemKind.secureNote => isVi
            ? 'Mã khôi phục, khóa két & văn bản riêng tư'
            : 'Recovery keys, safe codes & private notes',
        VaultItemKind.identity => isVi
            ? 'Hồ sơ tự động điền địa chỉ & liên hệ'
            : 'Address & contact autofill profiles',
        VaultItemKind.softwareLicense => isVi
            ? 'License key bản quyền & gói đăng ký'
            : 'Software license keys & subscriptions',
        VaultItemKind.sshKey => isVi
            ? 'Khóa công khai, khóa bí mật & fingerprint'
            : 'Public keys, private keys & fingerprints',
        VaultItemKind.apiCredential => isVi
            ? 'Secret token, webhook secret & OAuth key'
            : 'Secret tokens, webhook secrets & OAuth keys',
        VaultItemKind.server => isVi
            ? 'IP, cổng SSH, tài khoản root & cơ sở dữ liệu'
            : 'IPs, SSH ports, root credentials & databases',
        VaultItemKind.wifi => isVi
            ? 'Tên mạng SSID, mật khẩu & mã QR chia sẻ'
            : 'SSIDs, passwords & QR sharing',
        _ => widget.kind.group.label(isVi),
      };

  String _sectionHeader(bool isVi) => switch (widget.kind) {
        VaultItemKind.passport => isVi ? 'Hồ sơ đang lưu' : 'Saved Passports',
        VaultItemKind.idCard => isVi ? 'Thẻ định danh' : 'Identity Cards',
        VaultItemKind.driverLicense =>
          isVi ? 'Giấy phép hiện có' : 'Available Licenses',
        VaultItemKind.medicalRecord =>
          isVi ? 'Hồ sơ sức khỏe' : 'Health Records',
        VaultItemKind.secureNote => isVi ? 'Tất cả ghi chú' : 'All Notes',
        VaultItemKind.identity =>
          isVi ? 'Hồ sơ tự động điền' : 'Autofill Profiles',
        VaultItemKind.softwareLicense =>
          isVi ? 'Bản quyền đang dùng' : 'Active Licenses',
        VaultItemKind.sshKey =>
          isVi ? 'Khóa xác thực' : 'Authentication Keys',
        VaultItemKind.apiCredential =>
          isVi ? 'Token & API Key' : 'Tokens & API Keys',
        VaultItemKind.server =>
          isVi ? 'Hạ tầng máy chủ' : 'Server Infrastructure',
        VaultItemKind.wifi =>
          isVi ? 'Điểm phát đã lưu' : 'Saved Networks',
        _ => widget.kind.label(isVi),
      };

  List<({String label, bool Function(VaultItem) match})> _buildFilters(
    List<VaultItem> items,
    bool isVi,
  ) {
    return switch (widget.kind) {
      VaultItemKind.paymentCard => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label:
                'Visa (${items.where((i) => (i.cardBrand ?? '').toLowerCase().contains('visa')).length})',
            match: (i) =>
                (i.cardBrand ?? '').toLowerCase().contains('visa'),
          ),
          (
            label:
                'Mastercard (${items.where((i) => (i.cardBrand ?? '').toLowerCase().contains('master')).length})',
            match: (i) =>
                (i.cardBrand ?? '').toLowerCase().contains('master'),
          ),
        ],
      VaultItemKind.bankAccount => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: isVi ? 'Thanh toán' : 'Checking',
            match: (i) => !(i.fieldValue('account_type') ?? '')
                .toLowerCase()
                .contains('tiết kiệm'),
          ),
          (
            label: isVi ? 'Tiết kiệm' : 'Savings',
            match: (i) => (i.fieldValue('account_type') ?? '')
                .toLowerCase()
                .contains('tiết kiệm'),
          ),
        ],
      VaultItemKind.passport => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: isVi ? 'Còn hiệu lực' : 'Valid',
            match: (i) {
              final raw = i.fieldValue('expiry_date')?.trim() ?? '';
              final parsed = DateTime.tryParse(raw);
              return parsed != null && !parsed.isBefore(DateTime.now());
            },
          ),
          (
            label: isVi ? 'Sắp hết hạn' : 'Expiring',
            match: (i) {
              final raw = i.fieldValue('expiry_date')?.trim() ?? '';
              final parsed = DateTime.tryParse(raw);
              if (parsed == null) return false;
              return parsed.difference(DateTime.now()).inDays <= 180;
            },
          ),
        ],
      VaultItemKind.idCard => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: isVi ? 'CCCD gắn chip' : 'Chip ID',
            match: (i) {
              final idType =
                  (i.fieldValue('id_type') ?? i.name).toLowerCase();
              final digits = (i.fieldValue('id_number') ?? '')
                  .replaceAll(RegExp(r'\D'), '');
              return idType.contains('chip') ||
                  idType.contains('cccd') ||
                  digits.length == 12;
            },
          ),
        ],
      VaultItemKind.driverLicense => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: isVi ? 'Hạng B2' : 'Class B2',
            match: (i) =>
                '${i.fieldValue('license_class') ?? ''} ${i.name}'
                    .toLowerCase()
                    .contains('b2'),
          ),
        ],
      VaultItemKind.medicalRecord => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: isVi ? 'Bảo hiểm' : 'Insurance',
            match: (i) =>
                (i.fieldValue('insurance_number') ??
                        i.fieldValue('insurance_provider') ??
                        '')
                    .trim()
                    .isNotEmpty,
          ),
        ],
      VaultItemKind.secureNote => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: isVi ? 'Mã khôi phục' : 'Recovery',
            match: (i) =>
                i.favorite ||
                i.name.toLowerCase().contains('khôi phục') ||
                i.name.toLowerCase().contains('backup'),
          ),
          (
            label: isVi ? 'Cá nhân' : 'Personal',
            match: (i) => !i.favorite,
          ),
        ],
      VaultItemKind.identity => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: isVi ? 'Cá nhân' : 'Personal',
            match: (i) =>
                !i.name.toLowerCase().contains('công việc') &&
                !i.name.toLowerCase().contains('work') &&
                (i.fieldValue('company') ?? '').trim().isEmpty,
          ),
          (
            label: isVi ? 'Công việc' : 'Work',
            match: (i) =>
                i.name.toLowerCase().contains('công việc') ||
                i.name.toLowerCase().contains('work') ||
                (i.fieldValue('company') ?? '').trim().isNotEmpty,
          ),
        ],
      VaultItemKind.softwareLicense => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: isVi ? 'Lập trình' : 'Developer',
            match: (i) {
              final pub = (i.fieldValue('publisher') ?? '').toLowerCase();
              final n = i.name.toLowerCase();
              return pub.contains('jetbrains') ||
                  n.contains('jetbrains') ||
                  n.contains('raycast') ||
                  n.contains('ide');
            },
          ),
          (
            label: isVi ? 'Tiện ích & Thiết kế' : 'Utilities & Design',
            match: (i) {
              final pub = (i.fieldValue('publisher') ?? '').toLowerCase();
              final n = i.name.toLowerCase();
              return !(pub.contains('jetbrains') ||
                  n.contains('jetbrains') ||
                  n.contains('raycast') ||
                  n.contains('ide'));
            },
          ),
        ],
      VaultItemKind.sshKey => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: 'Ed25519',
            match: (i) => (i.fieldValue('key_type') ?? 'Ed25519')
                .toLowerCase()
                .contains('ed25519'),
          ),
          (
            label: 'RSA 4096',
            match: (i) => (i.fieldValue('key_type') ?? '')
                .toLowerCase()
                .contains('rsa'),
          ),
        ],
      VaultItemKind.apiCredential => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: 'Production',
            match: (i) {
              final env = (i.fieldValue('environment') ?? '').toLowerCase();
              return env.isEmpty ||
                  env.contains('prod') ||
                  env.contains('live');
            },
          ),
          (
            label: isVi ? 'Hạ tầng & Git' : 'Infra & Git',
            match: (i) {
              final p =
                  '${i.fieldValue('provider') ?? ''} ${i.name}'.toLowerCase();
              return p.contains('git') ||
                  p.contains('cloud') ||
                  p.contains('infra');
            },
          ),
        ],
      VaultItemKind.server => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: 'Production',
            match: (i) =>
                (i.fieldValue('environment') ?? 'Production')
                    .toLowerCase()
                    .contains('prod') ||
                i.name.toLowerCase().contains('prod'),
          ),
        ],
      VaultItemKind.wifi => [
          (
            label: isVi ? 'Tất cả (${items.length})' : 'All (${items.length})',
            match: (_) => true,
          ),
          (
            label: isVi ? 'Văn phòng' : 'Office',
            match: (i) {
              final s =
                  '${i.fieldValue('ssid') ?? ''} ${i.name} ${i.notes ?? ''}'
                      .toLowerCase();
              return s.contains('studio') ||
                  s.contains('office') ||
                  s.contains('văn phòng') ||
                  s.contains('guest');
            },
          ),
          (
            label: isVi ? 'Nhà riêng' : 'Home',
            match: (i) {
              final s =
                  '${i.fieldValue('ssid') ?? ''} ${i.name} ${i.notes ?? ''}'
                      .toLowerCase();
              return s.contains('home') ||
                  s.contains('nhà') ||
                  s.contains('mesh');
            },
          ),
        ],
      _ => const [],
    };
  }

  ({String label, Color bg, Color fg})? _statusBadge(
    VaultItem item,
    int index,
    OpenVaultThemeTokens ov,
    bool isVi,
  ) =>
      itemStatusBadge(
        item,
        ov,
        isVi,
        index: index,
        forCategoryList: true,
      );

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final textTheme = Theme.of(context).textTheme;
    final items = vault.activeItems
        .where((i) => i.kind == widget.kind)
        .toList(growable: false);
    final filters = _buildFilters(items, isVi);
    final safeIdx =
        filters.isEmpty ? 0 : _filterIndex.clamp(0, filters.length - 1);
    final filtered = filters.isEmpty
        ? items
        : items.where(filters[safeIdx].match).toList(growable: false);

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
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const _VaultGlassBackButton(),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      widget.kind.label(isVi),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.headlineMedium
                                          ?.copyWith(color: ov.onSurface),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.secondaryContainer
                                          .withValues(alpha: 0.75),
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.full),
                                    ),
                                    child: Text(
                                      _isFinancial
                                          ? '${filtered.length}'
                                          : (isVi
                                              ? '${filtered.length} mục'
                                              : '${filtered.length} items'),
                                      style: OpenVaultTheme.monoStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: ov.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                _subtitle(isVi),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        if (_isFinancial && filtered.length > 1)
                          IconButton(
                            tooltip: isVi
                                ? (_expandedWallet
                                    ? 'Thu gọn xếp lớp 3D'
                                    : 'Trải danh sách thẻ')
                                : (_expandedWallet
                                    ? 'Stack 3D view'
                                    : 'Expand all cards'),
                            onPressed: () => setState(
                              () => _expandedWallet = !_expandedWallet,
                            ),
                            icon: Icon(
                              _expandedWallet
                                  ? Symbols.layers
                                  : Symbols.view_agenda,
                              color: ov.primary,
                            ),
                          ),
                        _VaultAddOrb(
                          onTap: () => context.push(
                            '/items/new?kind=${widget.kind.wireId}',
                          ),
                        ),
                      ],
                    ),
                    if (filters.isNotEmpty) ...[
                      const SizedBox(height: OvSpacing.gutterMd),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (var i = 0; i < filters.length; i++) ...[
                                if (i > 0)
                                  const SizedBox(width: OvSpacing.gutterSm),
                                _VaultFilterPill(
                                  label: filters[i].label,
                                  selected: safeIdx == i,
                                  onTap: () =>
                                      setState(() => _filterIndex = i),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(OvSpacing.gutterXl),
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  widget.kind.icon,
                                  size: 40,
                                  color: ov.primary,
                                ),
                                const SizedBox(height: OvSpacing.gutterSm),
                                Text(
                                  isVi
                                      ? 'Chưa có mục ${widget.kind.label(true)}'
                                      : 'No ${widget.kind.label(false)} items yet',
                                  textAlign: TextAlign.center,
                                  style: textTheme.titleMedium,
                                ),
                                const SizedBox(height: OvSpacing.gutterMd),
                                FilledButton.icon(
                                  onPressed: () => context.push(
                                    '/items/new?kind=${widget.kind.wireId}',
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: ov.primaryContainer,
                                    foregroundColor: ov.onPrimary,
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(Symbols.add),
                                  label: Text(
                                    isVi ? 'Thêm mục mới' : 'Add Item',
                                  ),
                                ),
                              ],
                            ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(
                          OvSpacing.pageMargin,
                          0,
                          OvSpacing.pageMargin,
                          OvSpacing.gutterXl,
                        ),
                        children: [
                          if (_isFinancial)
                            FinancialWalletStack(
                              items: filtered,
                              isVi: isVi,
                              expanded: _expandedWallet,
                              onExpandedChanged: (value) =>
                                  setState(() => _expandedWallet = value),
                            )
                          else ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterXs,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _sectionHeader(isVi),
                                    style: textTheme.titleMedium
                                        ?.copyWith(color: ov.onSurface),
                                  ),
                                  Text(
                                    isVi
                                        ? '${filtered.length} mục'
                                        : '${filtered.length} items',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: ov.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            _VaultGroupedCard(
                              children: [
                                for (var i = 0; i < filtered.length; i++)
                                  _DocumentCategoryRow(
                                    item: filtered[i],
                                    isVi: isVi,
                                    badge: _statusBadge(
                                      filtered[i],
                                      i,
                                      ov,
                                      isVi,
                                    ),
                                  ),
                              ],
                            ),
                            if (widget.kind == VaultItemKind.passport) ...[
                              const SizedBox(height: OvSpacing.gutterLg),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OvSpacing.gutterXs,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: ov.successSoft,
                                        borderRadius: BorderRadius.circular(
                                          OvRadius.lg,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Symbols.verified_user,
                                        size: 18,
                                        color: ov.success,
                                      ),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterMd),
                                    Expanded(
                                      child: Text(
                                        isVi
                                            ? 'Nhắc gia hạn tự động trước 6 tháng khi hộ chiếu sắp hết hiệu lực.'
                                            : 'Automatic renewal reminder 6 months before passport expiry.',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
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

class _DocumentCategoryRow extends ConsumerWidget {
  const _DocumentCategoryRow({
    required this.item,
    required this.isVi,
    this.badge,
  });

  final VaultItem item;
  final bool isVi;
  final ({String label, Color bg, Color fg})? badge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final payload = _itemCopyPayload(item);

    return Material(
      color: Colors.transparent,
      child: InkWell(
      onTap: () => context.push('/items/detail/${item.id}'),
      onLongPress: () => _copyAndNotify(context, ref, payload, isVi ? 'Đã sao chép ${item.name}' : 'Copied ${item.name}'),
      borderRadius: BorderRadius.circular(OvRadius.lg),
      highlightColor: ov.primaryContainer.withValues(alpha: 0.35),
      splashColor: Colors.transparent,
      hoverColor: ov.primaryContainer.withValues(alpha: 0.25),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterSm,
          vertical: OvSpacing.gutterMd,
        ),
        child: Row(
          children: [
            BrandAvatar(
              title: item.name,
              customIconBase64: item.ovIcon,
              domain: item.primaryDomain,
              fallbackIcon: item.kind.icon,
              preferKindIcon: item.kind != VaultItemKind.login,
              size: 40,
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
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium
                              ?.copyWith(color: ov.onSurface),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: OvSpacing.gutterXs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badge!.bg,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            badge!.label,
                            style: textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: badge!.fg,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle(isVi),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: ov.onSurfaceVariant,
                    ),
                  ),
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

/// 1:1 Stitch Recently Deleted Trash (`VAULT_TRASH.html`).
class VaultTrashScreen extends ConsumerStatefulWidget {
  const VaultTrashScreen({super.key});

  @override
  ConsumerState<VaultTrashScreen> createState() => _VaultTrashScreenState();
}

class _VaultTrashScreenState extends ConsumerState<VaultTrashScreen> {
  int _filter = 0; // 0 = All, 1 = Expiring, 2 = Tech, 3 = Finance

  int? _daysRemaining(VaultItem item) {
    final parsed = DateTime.tryParse(item.deletedDate ?? '');
    if (parsed == null) return null;
    final age = DateTime.now().toUtc().difference(parsed.toUtc()).inDays;
    return math.max(0, 30 - age);
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final trashed = vault.trashedItems;
    final textTheme = Theme.of(context).textTheme;

    bool isExpiring(VaultItem i) => (_daysRemaining(i) ?? 99) <= 7;
    bool isTech(VaultItem i) => i.kind.group == VaultKindGroup.developer;
    bool isFinance(VaultItem i) => i.kind.group == VaultKindGroup.financial;

    final filtered = switch (_filter) {
      1 => trashed.where(isExpiring).toList(),
      2 => trashed.where(isTech).toList(),
      3 => trashed.where(isFinance).toList(),
      _ => trashed,
    };

    final pills = [
      isVi ? 'Tất cả (${trashed.length})' : 'All (${trashed.length})',
      isVi
          ? 'Sắp hết hạn (${trashed.where(isExpiring).length})'
          : 'Expiring (${trashed.where(isExpiring).length})',
      isVi
          ? 'Kỹ thuật (${trashed.where(isTech).length})'
          : 'Developer (${trashed.where(isTech).length})',
      isVi
          ? 'Tài chính (${trashed.where(isFinance).length})'
          : 'Finance (${trashed.where(isFinance).length})',
    ];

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
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const _VaultGlassBackButton(),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      isVi
                                          ? 'Đã xóa gần đây'
                                          : 'Recently Deleted',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.headlineMedium
                                          ?.copyWith(color: ov.onSurface),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.errorContainer
                                          .withValues(alpha: 0.70),
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.full),
                                    ),
                                    child: Text(
                                      isVi
                                          ? '${trashed.length} mục'
                                          : '${trashed.length} items',
                                      style: OpenVaultTheme.monoStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: ov.error,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                isVi
                                    ? 'Tự động xóa vĩnh viễn sau 30 ngày'
                                    : 'Permanently purged after 30 days',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: trashed.isEmpty
                              ? null
                              : () async {
                                  final ok = await _confirmPermanentDelete(
                                    context,
                                    isVi: isVi,
                                    title: isVi
                                        ? 'Dọn sạch thùng rác?'
                                        : 'Empty trash?',
                                    message: isVi
                                        ? 'Tất cả ${trashed.length} mục trong thùng rác sẽ bị xóa vĩnh viễn và không thể khôi phục.'
                                        : 'All ${trashed.length} items in Trash will be permanently deleted and cannot be undone.',
                                    confirmLabel:
                                        isVi ? 'Xóa tất cả' : 'Empty Trash',
                                  );
                                  if (!ok || !context.mounted) return;
                                  ref
                                      .read(vaultStateProvider.notifier)
                                      .emptyTrash();
                                  ScaffoldMessenger.of(context)
                                    ..clearSnackBars()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          isVi
                                              ? 'Đã dọn sạch thùng rác'
                                              : 'Trash emptied',
                                        ),
                                      ),
                                    );
                                },
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: ov.errorContainer.withValues(alpha: 0.75),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Symbols.delete_sweep,
                              size: 22,
                              color: ov.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (var i = 0; i < pills.length; i++) ...[
                              if (i > 0)
                                const SizedBox(width: OvSpacing.gutterSm),
                              _VaultFilterPill(
                                label: pills[i],
                                selected: _filter == i,
                                onTap: () => setState(() => _filter = i),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          isVi ? 'Chờ khôi phục' : 'Pending Restore',
                          style: textTheme.titleMedium
                              ?.copyWith(color: ov.onSurface),
                        ),
                        Text(
                          isVi
                              ? '${filtered.length} mục'
                              : '${filtered.length} items',
                          style: textTheme.bodySmall
                              ?.copyWith(color: ov.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(OvSpacing.gutterXl),
                        child: Column(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: ov.accentSoft,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Symbols.delete_outline,
                                size: 24,
                                color: ov.primary,
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              isVi
                                  ? 'Không có mục nào đã xóa'
                                  : 'No deleted items',
                              style: textTheme.titleMedium
                                  ?.copyWith(color: ov.onSurface),
                            ),
                            const SizedBox(height: OvSpacing.gutterXs),
                            Text(
                              isVi
                                  ? 'Mọi mục đã xóa sẽ được giữ an toàn tại đây trong 30 ngày trước khi hủy vĩnh viễn.'
                                  : 'Deleted items remain safely here for 30 days before permanent purge.',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ],
                        ),
                      )
                    else
                      _VaultGroupedCard(
                        children: [
                          for (final item in filtered)
                            Padding(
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
                                      color: ov.errorContainer
                                          .withValues(alpha: 0.60),
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.lg),
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      item.kind.icon,
                                      size: 20,
                                      color: ov.error,
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterMd),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                item.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: textTheme.titleMedium
                                                    ?.copyWith(
                                                  color: ov.onSurface,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: (_daysRemaining(item) ?? 99) <= 7
                                                    ? ov.errorContainer
                                                        .withValues(alpha: 0.75)
                                                    : ov.surfaceContainerLow,
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                _daysRemaining(item) == null
                                                    ? (isVi
                                                        ? 'Đã xóa'
                                                        : 'Deleted')
                                                    : (isVi
                                                        ? 'Còn ${_daysRemaining(item)} ngày'
                                                        : '${_daysRemaining(item)}d left'),
                                                style:
                                                    textTheme.labelSmall?.copyWith(
                                                  fontSize: 10,
                                                  color:
                                                      (_daysRemaining(item) ??
                                                                  99) <=
                                                              7
                                                          ? ov.error
                                                          : ov.onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          '${item.kind.label(isVi)} · ${item.subtitle(isVi)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodySmall?.copyWith(
                                            color: ov.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  InkWell(
                                    onTap: () async {
                                      final ok = await ref
                                          .read(vaultStateProvider.notifier)
                                          .syncRestore(item.id);
                                      if (!ok && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              ref
                                                  .read(vaultStateProvider)
                                                  .syncStatus,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.full),
                                    child: Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: ov.secondaryContainer
                                            .withValues(alpha: 0.75),
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Symbols.restore,
                                        size: 18,
                                        color: ov.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  InkWell(
                                    onTap: () async {
                                      final ok = await _confirmPermanentDelete(
                                        context,
                                        isVi: isVi,
                                        title: isVi
                                            ? 'Xóa vĩnh viễn mục này?'
                                            : 'Delete item permanently?',
                                        message: isVi
                                            ? 'Mục "${item.name}" sẽ bị xóa vĩnh viễn và không thể khôi phục.'
                                            : '"${item.name}" will be permanently deleted and cannot be recovered.',
                                        confirmLabel: isVi
                                            ? 'Xóa vĩnh viễn'
                                            : 'Delete Forever',
                                      );
                                      if (!ok || !context.mounted) return;
                                      final purged = await ref
                                          .read(vaultStateProvider.notifier)
                                          .syncPurge(item.id);
                                      if (!purged && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              ref
                                                  .read(vaultStateProvider)
                                                  .syncStatus,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.full),
                                    child: Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: ov.errorContainer
                                            .withValues(alpha: 0.65),
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Symbols.delete_forever,
                                        size: 18,
                                        color: ov.error,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterXs,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: ov.errorContainer.withValues(alpha: 0.60),
                              borderRadius:
                                  BorderRadius.circular(OvRadius.lg),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Symbols.schedule,
                              size: 18,
                              color: ov.error,
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Expanded(
                            child: Text(
                              isVi
                                  ? 'Khi khôi phục, mục sẽ trở lại đúng thư mục ban đầu và đồng bộ ngay trên các thiết bị của bạn.'
                                  : 'Restored items return to their original folder and sync immediately across your devices.',
                              style: textTheme.bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _VaultTotpBentoTile extends StatefulWidget {
  const _VaultTotpBentoTile({
    required this.totps,
    required this.totpIndex,
    required this.isVi,
    required this.onCycle,
  });

  final List<VaultItem> totps;
  final int totpIndex;
  final bool isVi;
  final VoidCallback onCycle;

  @override
  State<_VaultTotpBentoTile> createState() => _VaultTotpBentoTileState();
}

class _VaultTotpBentoTileState extends State<_VaultTotpBentoTile> {
  Timer? _ticker;
  int _remainingSeconds = 30;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = _computeRemaining();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _VaultTotpBentoTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.totps.isEmpty != oldWidget.totps.isEmpty) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (widget.totps.isNotEmpty) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final next = _computeRemaining();
        if (next != _remainingSeconds) {
          setState(() => _remainingSeconds = next);
        }
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  int _computeRemaining() {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return 30 - (nowSec % 30);
  }

  String? _totpCodeFor(VaultItem item) {
    final secret = item.totp;
    if (secret == null || secret.trim().isEmpty) return null;
    try {
      final res = RustCryptoBridge.instance.generateTotp(
        secret,
        DateTime.now().millisecondsSinceEpoch,
      );
      final raw = res['code']?.toString().trim() ?? '';
      if (raw.isEmpty) return null;
      if (raw.length == 6) {
        return '${raw.substring(0, 3)} ${raw.substring(3)}';
      }
      return raw;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final totps = widget.totps;
    final safeTotp =
        totps.isEmpty ? null : totps[widget.totpIndex % totps.length];
    final code = safeTotp == null ? null : _totpCodeFor(safeTotp);

    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
      onTap: () => context.push('/totp'),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: ov.secondaryContainer.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Text(
                    widget.isVi
                        ? '${totps.length} mã'
                        : '${totps.length} codes',
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      color: ov.primary,
                    ),
                  ),
                ),
              ),
              if (code != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        value: _remainingSeconds / 30.0,
                        strokeWidth: 2.4,
                        backgroundColor: ov.surfaceVariant,
                        valueColor: AlwaysStoppedAnimation(
                          _remainingSeconds <= 5
                              ? ov.error
                              : ov.primaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${_remainingSeconds}s',
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _remainingSeconds <= 5 ? ov.error : ov.primary,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterXs),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                safeTotp?.name ?? '2FA TOTP',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
              ),
              Text(
                code ?? '— —',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OpenVaultTheme.monoStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: code == null ? ov.onSurfaceVariant : ov.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterXs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _BentoMiniDots(
                count: math.max(1, math.min(3, totps.length)),
                activeIndex:
                    totps.isEmpty ? 0 : (widget.totpIndex % totps.length) % 3,
              ),
              _MiniCycleBtn(
                onTap: totps.length > 1 ? widget.onCycle : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
