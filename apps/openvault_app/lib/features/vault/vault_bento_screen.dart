import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/account_avatar.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/list_sort.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/ov_popup_dialog.dart';
import '../../core/widgets/tour_coachmark_overlay.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../items/item_shared_widgets.dart';
import '../items/new_item_picker_sheet.dart';
import 'financial_wallet_stack.dart';

void _copyAndNotify(
  BuildContext context,
  WidgetRef ref,
  String value,
  String label,
) {
  if (value.trim().isEmpty) return;
  ref
      .read(clipboardCountdownProvider.notifier)
      .copySensitive(label: label, value: value);
  ovHapticSelection();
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
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final confirmed = await ovShowDialog<bool>(
    context: context,
    builder: (ctx) => OvPopupDialog(
      icon: Symbols.delete_forever,
      tone: OvPopupTone.destructive,
      title: title,
      message: message,
      actions: [
        OvPopupAction.secondary(
          label: ctx.l10n.vaultCancel,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
        OvPopupAction.destructive(
          label: confirmLabel,
          onPressed: () => Navigator.of(ctx).pop(true),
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
    this.initialValue = '',
  });

  final String title;
  final String labelText;
  final String cancelText;
  final String createText;
  final String initialValue;

  @override
  State<_CreateFolderDialog> createState() => _CreateFolderDialogState();
}

class _CreateFolderDialogState extends State<_CreateFolderDialog> {
  late final _ctrl = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvPopupDialog(
      icon: Symbols.create_new_folder,
      title: widget.title,
      actions: [
        OvPopupAction.secondary(
          label: widget.cancelText,
          onPressed: () => Navigator.of(context).pop(),
        ),
        OvPopupAction.primary(
          label: widget.createText,
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.labelText,
            style: textTheme.labelSmall?.copyWith(color: ov.onSurfaceVariant),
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
    return OvPressable(
      pressedScale: 0.92,
      child: Material(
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
            ),
            child: Center(
              child: Icon(Symbols.add, size: 22, color: ov.onPrimary),
            ),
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
    return OvPressable(
      pressedScale: 0.95,
      child: Material(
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
      ),
    );
  }
}

class _VaultGroupedCard extends StatelessWidget {
  const _VaultGroupedCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: children);
  }
}

class _VaultItemRow extends ConsumerWidget {
  const _VaultItemRow({required this.item, this.isHighlighted = false});

  final VaultItem item;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final payload = _itemCopyPayload(item);

    return SwipeVaultItemRow(
      item: item,
      child: OvPressable(
        pressedScale: 0.99,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => context.push('/items/detail/${item.id}'),
            onLongPress: () => _copyAndNotify(
              context,
              ref,
              payload,
              context.l10n.vaultNameCopied(item.name),
            ),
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
                                style: textTheme.titleMedium?.copyWith(
                                  color: ov.onSurface,
                                ),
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
                                  color: ov.secondaryContainer.withValues(
                                    alpha: 0.75,
                                  ),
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
                          item.subtitleL10n(context.l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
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
  final ScrollController _khoScrollController = ScrollController();
  int _cardIndex = 0;
  double _avatarDragX = 0;
  bool _avatarDragging = false;
  bool _avatarThresholdHit = false;

  @override
  void initState() {
    super.initState();
    TourTargets.registerScrollController('kho-scroll', _khoScrollController);
  }

  @override
  void dispose() {
    TourTargets.unregisterScrollController('kho-scroll', _khoScrollController);
    _khoScrollController.dispose();
    super.dispose();
  }

  String _cardTail(VaultItem item) {
    final raw = item.cardNumber?.replaceAll(RegExp(r'\s+'), '') ?? '';
    if (raw.length >= 4) {
      return '*** ${raw.substring(raw.length - 4)}';
    }
    return '—';
  }

  Future<void> _createFolderDialog() async {
    final l10n = AppLocalizations.of(context);
    final name = await ovShowDialog<String>(
      context: context,
      builder: (_) => _CreateFolderDialog(
        title: l10n.vaultNewFolder,
        labelText: l10n.vaultFolderName,
        cancelText: l10n.vaultCancel,
        createText: l10n.vaultCreate,
      ),
    );
    if (name != null && name.isNotEmpty) {
      final created = await ref
          .read(vaultStateProvider.notifier)
          .syncCreateFolder(name);
      if (created == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ref.read(vaultStateProvider).syncStatus)),
        );
      }
    }
  }

  Future<void> _renameFolderDialog(VaultFolder folder) async {
    final l10n = AppLocalizations.of(context);
    final name = await ovShowDialog<String>(
      context: context,
      builder: (_) => _CreateFolderDialog(
        title: l10n.vaultRenameFolder,
        labelText: l10n.vaultFolderName,
        cancelText: l10n.vaultCancel,
        createText: l10n.vaultSaveItem,
        initialValue: folder.name,
      ),
    );
    if (name == null || name.isEmpty || name == folder.name) return;
    final ok = await ref
        .read(vaultStateProvider.notifier)
        .syncRenameFolder(folder.id, name);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ref.read(vaultStateProvider).syncStatus)),
      );
    }
  }

  Future<void> _deleteFolderDialog(VaultFolder folder, int count) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await _confirmPermanentDelete(
      context,
      title: l10n.vaultDeleteFolderTitle,
      message: l10n.vaultDeleteFolderBody(folder.name, count),
      confirmLabel: l10n.vaultDeleteFolder,
    );
    if (!confirmed) return;
    final ok = await ref
        .read(vaultStateProvider.notifier)
        .syncDeleteFolder(folder.id);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ref.read(vaultStateProvider).syncStatus)),
      );
    }
  }

  Future<void> _showFolderActions(VaultFolder folder, int count) async {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: ov.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(OvRadius.xl)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.gutterLg,
            OvSpacing.gutterMd,
            OvSpacing.gutterLg,
            OvSpacing.gutterLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                folder.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Symbols.edit, color: ov.primary),
                title: Text(l10n.vaultRenameFolder),
                onTap: () => Navigator.of(ctx).pop('rename'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Symbols.delete, color: ov.error),
                title: Text(
                  l10n.vaultDeleteFolder,
                  style: TextStyle(color: ov.error),
                ),
                onTap: () => Navigator.of(ctx).pop('delete'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'rename') await _renameFolderDialog(folder);
    if (action == 'delete') await _deleteFolderDialog(folder, count);
  }

  String _profileFirstName(String email, AppLocalizations l10n) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return l10n.homeAccount;
    final local = trimmed.split('@').first.split('.').first.trim();
    if (local.isEmpty) return l10n.homeAccount;
    return '${local[0].toUpperCase()}${local.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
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
              ? _buildEmptyState(context, ov, context.l10n)
              : _buildPopulatedBento(context, ov, vault, auth, active),
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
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
                        l10n.vaultVault,
                        style: textTheme.headlineLarge?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                      Text(
                        l10n.vault0SavedItems,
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
                    tintColor: ov.surfaceContainerLowest.withValues(
                      alpha: 0.85,
                    ),
                    onTap: () => context.push('/search'),
                    child: Center(
                      child: Icon(
                        Symbols.search,
                        size: 20,
                        color: ov.onSurface,
                      ),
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
                        l10n.vaultYourVaultIsEmpty,
                        textAlign: TextAlign.center,
                        style: textTheme.headlineMedium?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 300),
                        child: Text(
                          l10n.vaultStartStoringYourFirstPasswords,
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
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
                                borderRadius: BorderRadius.circular(
                                  OvRadius.full,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Symbols.add,
                                    size: 20,
                                    color: ov.onPrimary,
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Text(
                                    l10n.vaultAddFirstItem,
                                    style: textTheme.labelLarge?.copyWith(
                                      color: ov.onPrimary,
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
    VaultState vault,
    AuthState auth,
    List<VaultItem> active,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final displayName = auth.displayName.trim();
    final firstName = displayName.isNotEmpty
        ? displayName
        : _profileFirstName(auth.email, context.l10n);

    // Pinned tiles are dynamic, in the user's pinned order:
    // slot 1 = main card, slots 2-3 = small tiles, slot 4 = wide strip.
    // Show exactly what the user pinned (max 4) — never fill missing slots
    // with defaults, or unpinning would appear to do nothing. Only when
    // nothing is pinned at all, fall back to a single login main card.
    final pinned = <VaultItemKind>[];
    for (final kind in vault.pinnedKinds) {
      if (pinned.length >= 4) break;
      if (!pinned.contains(kind)) pinned.add(kind);
    }
    if (pinned.isEmpty) pinned.add(VaultItemKind.login);
    int countOf(VaultItemKind kind) =>
        active.where((i) => i.kind == kind).length;
    final mainKind = pinned[0];
    final mainCount = countOf(mainKind);
    final mainPasskeyCount = active
        .where((i) => i.kind == VaultItemKind.login && i.hasPasskey)
        .length;

    return ListView(
      controller: _khoScrollController,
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
                      context.l10n.vaultVaultItems,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.displayLarge?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                    Text(
                      context.l10n.vaultEncryptedItemsAES256(active.length),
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
                    // Swipe avatar left->right to lock, same as Home:
                    // avatar follows the finger, past 56px (haptic)
                    // releasing locks, releasing early springs back.
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragStart: (_) => setState(() {
                        _avatarDragging = true;
                        _avatarThresholdHit = false;
                      }),
                      onHorizontalDragUpdate: (d) {
                        final next = (_avatarDragX + d.delta.dx).clamp(
                          0.0,
                          72.0,
                        );
                        if (next >= 56 && !_avatarThresholdHit) {
                          _avatarThresholdHit = true;
                          ovHapticMedium();
                        }
                        setState(() => _avatarDragX = next);
                      },
                      onHorizontalDragEnd: (_) {
                        final shouldLock = _avatarDragX >= 56;
                        setState(() {
                          _avatarDragging = false;
                          _avatarDragX = 0;
                          _avatarThresholdHit = false;
                        });
                        if (shouldLock) {
                          ref.read(authStateProvider.notifier).lockVault();
                        }
                      },
                      onHorizontalDragCancel: () => setState(() {
                        _avatarDragging = false;
                        _avatarDragX = 0;
                        _avatarThresholdHit = false;
                      }),
                      child: AnimatedContainer(
                        duration: _avatarDragging
                            ? Duration.zero
                            : const Duration(milliseconds: 280),
                        curve: Curves.easeOutBack,
                        transform: Matrix4.translationValues(
                          _avatarDragX,
                          0,
                          0,
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            AccountAvatar(
                              email: auth.email,
                              displayName: firstName,
                              avatarBase64: auth.avatarBase64,
                              size: 32,
                            ),
                            Positioned(
                              right: -3,
                              bottom: -3,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: ov.primaryContainer,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Symbols.lock,
                                  size: 9,
                                  color: ov.onPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    // Name + hint fade out as the avatar drags right
                    // so the moving avatar never overlaps visible text.
                    AnimatedOpacity(
                      duration: _avatarDragging
                          ? Duration.zero
                          : const Duration(milliseconds: 280),
                      curve: Curves.easeOut,
                      opacity: (1 - _avatarDragX / 56).clamp(0.0, 1.0),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 96),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              firstName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurface,
                              ),
                            ),
                            AnimatedOpacity(
                              duration: _avatarDragging
                                  ? Duration.zero
                                  : const Duration(milliseconds: 280),
                              curve: Curves.easeOut,
                              opacity: (1 - _avatarDragX / 28).clamp(0.0, 1.0),
                              child: Text(
                                context.l10n.homeSwipeToLock,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  fontSize: 9,
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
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
                      context.l10n.vaultQuickSearchInVault,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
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
                Icon(Symbols.push_pin, size: 18, fill: 1.0, color: ov.primary),
                const SizedBox(width: OvSpacing.gutterXs),
                Expanded(
                  child: Text(
                    context.l10n.vaultPinnedCategories,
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
                          context.l10n.vaultCustomize,
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.primary,
                          ),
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

        // Pinned slots 1-3: main card + up to two small tiles
        OvEntrance(
          index: 3,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Slot 1: tall royal-blue main card (first pinned kind)
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () =>
                            context.push('/items/category/${mainKind.wireId}'),
                        child: Ink(
                          decoration: BoxDecoration(
                            color: ov.primary,
                            borderRadius: BorderRadius.circular(OvRadius.xl),
                          ),
                          child: CustomPaint(
                            painter: _RoyalBentoRadarPainter(
                              dotColor: ov.onPrimary,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(OvSpacing.gutterLg),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: ov.surfaceBright.withValues(
                                            alpha: 0.20,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.lg,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          mainKind.icon,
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
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.full,
                                          ),
                                        ),
                                        child: Text(
                                          mainKind == VaultItemKind.login
                                              ? '$mainPasskeyCount Key'
                                              : (context.l10n
                                                    .favoritesCountItems(
                                                      mainCount,
                                                    )),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$mainCount',
                                        style: textTheme.displayLarge?.copyWith(
                                          color: ov.onPrimary,
                                        ),
                                      ),
                                      Text(
                                        mainKind.labelL10n(context.l10n),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.titleMedium?.copyWith(
                                          color: ov.onPrimary,
                                        ),
                                      ),
                                      Text(
                                        _pinnedKindSubtitle(
                                          mainKind,
                                          context.l10n,
                                        ),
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
                // Right stacked tiles, only for kinds actually pinned:
                // 1 pinned = main card alone full width; 2 pinned = slot 2
                // fills the full height; 3-4 pinned = slots 2 + 3 stacked.
                if (pinned.length >= 2) ...[
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Column(
                      children: [
                        // Slot 2: small tile (second pinned kind)
                        Expanded(
                          child: _buildPinnedSmallTile(
                            context,
                            ov,
                            pinned[1],
                            active,
                          ),
                        ),
                        if (pinned.length >= 3) ...[
                          const SizedBox(height: OvSpacing.gutterMd),
                          // Slot 3: small tile (third pinned kind)
                          Expanded(
                            child: _buildPinnedSmallTile(
                              context,
                              ov,
                              pinned[2],
                              active,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        // Slot 4: wide strip, only when a fourth kind is pinned
        if (pinned.length >= 4) ...[
          const SizedBox(height: OvSpacing.gutterMd),
          OvEntrance(
            index: 4,
            child: _buildPinnedWideStrip(context, ov, pinned[3], active),
          ),
        ],
        const SizedBox(height: OvSpacing.gutterMd),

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
                            context.l10n.vaultAllItemTypes,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              color: ov.onSurface,
                            ),
                          ),
                          Text(
                            context
                                .l10n
                                .vaultIdentitiesAPIsCryptoWalletsServers,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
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
          child: TourTarget(
            id: 'kho-folders',
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterXs,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.l10n.vaultFolders,
                    style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
                  ),
                  InkWell(
                    onTap: () => _createFolderDialog(),
                    borderRadius: BorderRadius.circular(OvRadius.sm),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        context.l10n.vaultNew,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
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
                child: _buildFolderRow(context, ov, vault.folders[i], active),
              ),
            ],
          ],
        ),
      ],
    );
  }

  String _pinnedKindSubtitle(VaultItemKind kind, AppLocalizations l10n) {
    return switch (kind) {
      VaultItemKind.login => context.l10n.vaultAccountsAndPasswords,
      VaultItemKind.paymentCard => context.l10n.vaultCardsAndPayments,
      VaultItemKind.bankAccount => context.l10n.vaultAccountsAndBanks,
      VaultItemKind.secureNote => context.l10n.vaultNotesAndDocuments,
      VaultItemKind.identity => context.l10n.vaultPersonalDetails,
      VaultItemKind.wifi => context.l10n.vaultWiFiNetworks,
      _ => context.l10n.vaultSavedItems,
    };
  }

  /// Small pinned tile (slots 2-3): white flat card, no border.
  Widget _buildPinnedSmallTile(
    BuildContext context,
    OpenVaultThemeTokens ov,
    VaultItemKind kind,
    List<VaultItem> active,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final palette = ovKindPalette(kind, ov);
    final items = active.where((i) => i.kind == kind).toList();
    final count = items.length;
    final isCard = kind == VaultItemKind.paymentCard;
    final safeCard = isCard && items.isNotEmpty
        ? items[_cardIndex % items.length]
        : null;
    final detail = safeCard != null
        ? '${safeCard.name} · ${_cardTail(safeCard)}'
        : _pinnedKindSubtitle(kind, context.l10n);
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
      onTap: () => context.push('/items/category/${kind.wireId}'),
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
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(OvRadius.standard),
                ),
                alignment: Alignment.center,
                child: Icon(kind.icon, size: 18, color: palette.fg),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: ov.secondaryContainer.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(OvRadius.full),
                ),
                child: Text(
                  context.l10n.favoritesCountItems(count),
                  style: textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: ov.primary,
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                kind.labelL10n(context.l10n),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
              ),
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
              if (isCard && items.length > 1) ...[
                const SizedBox(height: OvSpacing.gutterXs),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _BentoMiniDots(
                      count: math.max(1, math.min(3, items.length)),
                      activeIndex: (_cardIndex % items.length) % 3,
                    ),
                    _MiniCycleBtn(onTap: () => setState(() => _cardIndex++)),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Wide pinned strip (slot 4): white flat card, no border, hover highlight.
  Widget _buildPinnedWideStrip(
    BuildContext context,
    OpenVaultThemeTokens ov,
    VaultItemKind kind,
    List<VaultItem> active,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final palette = ovKindPalette(kind, ov);
    final count = active.where((i) => i.kind == kind).length;
    return Material(
      color: ov.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      child: InkWell(
        onTap: () => context.push('/items/category/${kind.wireId}'),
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
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(OvRadius.lg),
                ),
                alignment: Alignment.center,
                child: Icon(kind.icon, size: 20, color: palette.fg),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind.labelL10n(context.l10n),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                    Text(
                      context.l10n.vaultCountSubtitleItems(
                        count,
                        _pinnedKindSubtitle(kind, context.l10n),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Symbols.chevron_right, size: 22, color: ov.primary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFolderRow(
    BuildContext context,
    OpenVaultThemeTokens ov,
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
                  ov.primary,
                )
              : (Symbols.work, ov.accentSoft, ov.primary));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push('/items/folder/${folder.id}'),
        onLongPress: () => _showFolderActions(folder, count),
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
                context.l10n.favoritesCountItems(count),
                style: OpenVaultTheme.monoStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: ov.onSurfaceVariant,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                icon: Icon(
                  Symbols.more_vert,
                  size: 20,
                  color: ov.onSurfaceVariant,
                ),
                onPressed: () => _showFolderActions(folder, count),
              ),
              Icon(Symbols.chevron_right, size: 20, color: ov.onSurfaceVariant),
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
    return OvPressable(
      pressedScale: 0.88,
      child: InkWell(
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
          child: Icon(Symbols.chevron_right, size: 16, color: ov.primary),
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

  /// True once the user changes anything here, so a late async load of the
  /// persisted pinned list never overwrites their edit.
  bool _dirty = false;

  /// Apply + persist right away: reorder/add/remove must survive leaving
  /// this screen with Back (not only via the Save button) and app restarts.
  void _apply() {
    _dirty = true;
    ref
        .read(vaultStateProvider.notifier)
        .setPinnedKinds(List<VaultItemKind>.of(_pinned));
  }

  @override
  void initState() {
    super.initState();
    _pinned = ref.read(vaultStateProvider).pinnedKinds.take(4).toList();
  }

  void _toggleRemove(VaultItemKind kind) {
    if (_pinned.length <= 1) return;
    setState(() => _pinned.remove(kind));
    _apply();
  }

  void _pinKind(VaultItemKind kind) {
    if (_pinned.contains(kind)) return;
    if (_pinned.length >= 4) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(context.l10n.vaultUnpin1ItemBeforeAdding),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    setState(() => _pinned.add(kind));
    _apply();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    // Sync once the persisted pinned list finishes loading, unless the
    // user has already edited it on this screen.
    ref.listen(vaultStateProvider.select((s) => s.pinnedKinds), (
      previous,
      next,
    ) {
      if (_dirty || !mounted) return;
      setState(() => _pinned = next.take(4).toList());
    });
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
                            context.l10n.vaultCustomize,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.headlineMedium?.copyWith(
                              color: ov.onSurface,
                            ),
                          ),
                          Text(
                            context.l10n.vaultChooseUpTo4Items,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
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
                      child: Text(context.l10n.vaultSaveItem),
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
                              context.l10n.vaultPinned,
                              style: textTheme.titleMedium?.copyWith(
                                color: ov.onSurface,
                              ),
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
                    const SizedBox(height: OvSpacing.gutterXs),
                    Text(
                      context.l10n.vaultDragARowToReorder,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.90,
                      ),
                      child: ReorderableListView.builder(
                        proxyDecorator: (child, index, animation) => Material(
                          color: ov.surfaceContainerLowest,
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          borderRadius: BorderRadius.circular(OvRadius.xl),
                          child: child,
                        ),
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
                          _apply();
                        },
                        itemBuilder: (context, index) {
                          final kind = _pinned[index];
                          final count = active
                              .where((i) => i.kind == kind)
                              .length;
                          final palette = ovKindPalette(kind, ov);
                          final slotTag = switch (index) {
                            0 => context.l10n.vaultPrimary,
                            1 => context.l10n.vaultTile1,
                            2 => context.l10n.vaultTile2,
                            _ => context.l10n.vaultFullStrip,
                          };
                          return Column(
                            key: ValueKey(kind),
                            children: [
                              if (index > 0)
                                Divider(
                                  height: 1,
                                  color: ov.outlineVariant.withValues(
                                    alpha: 0.40,
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OvSpacing.gutterLg,
                                  vertical: OvSpacing.gutterMd,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: ReorderableDragStartListener(
                                        index: index,
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 36,
                                              height: 44,
                                              alignment: Alignment.center,
                                              child: Icon(
                                                Symbols.drag_indicator,
                                                size: 22,
                                                color: ov.outline,
                                              ),
                                            ),
                                            const SizedBox(
                                              width: OvSpacing.gutterSm,
                                            ),
                                            Container(
                                              width: 40,
                                              height: 40,
                                              decoration: BoxDecoration(
                                                color: index == 0
                                                    ? ov.primaryContainer
                                                    : palette.bg,
                                                borderRadius:
                                                    BorderRadius.circular(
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
                                            const SizedBox(
                                              width: OvSpacing.gutterMd,
                                            ),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          kind.labelL10n(
                                                            context.l10n,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: textTheme
                                                              .titleMedium
                                                              ?.copyWith(
                                                                color: ov
                                                                    .onSurface,
                                                              ),
                                                        ),
                                                      ),
                                                      if (index == 0) ...[
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                horizontal: 6,
                                                                vertical: 2,
                                                              ),
                                                          decoration: BoxDecoration(
                                                            color: ov
                                                                .secondaryContainer
                                                                .withValues(
                                                                  alpha: 0.75,
                                                                ),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  4,
                                                                ),
                                                          ),
                                                          child: Text(
                                                            slotTag,
                                                            style: textTheme
                                                                .labelSmall
                                                                ?.copyWith(
                                                                  fontSize: 10,
                                                                  color: ov
                                                                      .primary,
                                                                ),
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                  Text(
                                                    context.l10n
                                                        .vaultCountSlotTagItems(
                                                          count,
                                                          slotTag,
                                                        ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: textTheme.bodySmall
                                                        ?.copyWith(
                                                          color: ov
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterSm),
                                    InkWell(
                                      onTap: () => _toggleRemove(kind),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                      child: Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: ov.errorContainer.withValues(
                                            alpha: 0.60,
                                          ),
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
                            context.l10n.vaultCategories,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              color: ov.onSurface,
                            ),
                          ),
                        ),
                        if (_pinned.length >= 4)
                          Text(
                            context.l10n.vaultUnpin1ToAdd,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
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
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.lg,
                                    ),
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
                                        kind.labelL10n(context.l10n),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.titleMedium?.copyWith(
                                          color: ov.onSurface,
                                        ),
                                      ),
                                      Text(
                                        context.l10n.favoritesCountItems(
                                          active
                                              .where((i) => i.kind == kind)
                                              .length,
                                        ),
                                        style: textTheme.bodySmall?.copyWith(
                                          color: ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                InkWell(
                                  onTap: () => _pinKind(kind),
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.full,
                                  ),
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
class AllItemTypesScreen extends ConsumerWidget {
  const AllItemTypesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final vault = ref.watch(vaultStateProvider);
    final active = vault.activeItems;
    final trashedCount = vault.trashedItems.length;
    final textTheme = Theme.of(context).textTheme;
    int countOf(VaultItemKind kind) =>
        active.where((i) => i.kind == kind).length;

    final popularKinds = [
      VaultItemKind.login,
      VaultItemKind.paymentCard,
      VaultItemKind.secureNote,
      VaultItemKind.identity,
    ];

    final financeKinds = [
      VaultItemKind.paymentCard,
      VaultItemKind.bankAccount,
      VaultItemKind.cryptoWallet,
      VaultItemKind.membershipCard,
    ];

    final documentKinds = [
      VaultItemKind.passport,
      VaultItemKind.idCard,
      VaultItemKind.driverLicense,
      VaultItemKind.medicalRecord,
      VaultItemKind.secureNote,
      VaultItemKind.identity,
    ];

    final techKinds = [
      VaultItemKind.softwareLicense,
      VaultItemKind.sshKey,
      VaultItemKind.apiCredential,
      VaultItemKind.server,
      VaultItemKind.wifi,
    ];

    final trashLabel = context.l10n.vaultRecentlyDeleted;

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
                                context.l10n.vaultAllItemTypes,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.headlineMedium?.copyWith(
                                  color: ov.onSurface,
                                ),
                              ),
                              Text(
                                context.l10n.vaultItemTypesCount(active.length),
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
                          context.l10n.vaultPopular,
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      _PopularGrid(kinds: popularKinds, countOf: countOf),
                      const SizedBox(height: OvSpacing.gutterLg),
                    ],
                    if (financeKinds.isNotEmpty) ...[
                      _KindGroupSection(
                        title: context.l10n.vaultFinanceAndMemberships,
                        kinds: financeKinds,
                        countOf: countOf,
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                    ],
                    if (documentKinds.isNotEmpty) ...[
                      _KindGroupSection(
                        title: context.l10n.vaultDocumentsAndPersonal,
                        kinds: documentKinds,
                        countOf: countOf,
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                    ],
                    if (techKinds.isNotEmpty) ...[
                      _KindGroupSection(
                        title: context.l10n.vaultDeveloperAndNetwork,
                        kinds: techKinds,
                        countOf: countOf,
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                    ],
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.90,
                      ),
                      onTap: () => context.push('/items/trash'),
                      padding: const EdgeInsets.all(OvSpacing.gutterMd),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: ov.errorContainer.withValues(alpha: 0.60),
                              borderRadius: BorderRadius.circular(OvRadius.md),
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
                                  style: textTheme.labelLarge?.copyWith(
                                    color: ov.onSurface,
                                  ),
                                ),
                                Text(
                                  context.l10n.vaultRestoreDeletedItemsWithin30,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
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
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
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
  const _PopularGrid({required this.kinds, required this.countOf});

  final List<VaultItemKind> kinds;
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
                        tintColor: ov.surfaceContainerLowest.withValues(
                          alpha: 0.90,
                        ),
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
                                borderRadius: BorderRadius.circular(
                                  OvRadius.md,
                                ),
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
                                    k.labelL10n(context.l10n),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelLarge?.copyWith(
                                      color: ov.onSurface,
                                    ),
                                  ),
                                  Text(
                                    context.l10n.favoritesCountItems(
                                      countOf(k),
                                    ),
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
    required this.countOf,
  });

  final String title;
  final List<VaultItemKind> kinds;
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
                          kind.labelL10n(context.l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: ov.onSurface,
                          ),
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
    final vault = ref.watch(vaultStateProvider);
    final textTheme = Theme.of(context).textTheme;

    final folder = vault.folders
        .where((f) => f.id == widget.folderId)
        .firstOrNull;
    final folderItems = vault.activeItems
        .where((i) => i.folderId == widget.folderId)
        .toList();

    final loginItems = folderItems
        .where((i) => i.kind == VaultItemKind.login)
        .toList();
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

    final sortChoice = ref.watch(listSortProvider('folder:${widget.folderId}'));
    final filtered = sortVaultItems(switch (_filter) {
      1 => loginItems,
      2 => keyItems,
      3 => serverItems,
      _ => folderItems,
    }, sortChoice);

    final quick = filtered.take(3).toList();
    final rest = filtered.skip(3).toList();

    final pills = [
      (label: context.l10n.vaultCountAll(folderItems.length)),
      (label: context.l10n.vaultCountLogins(loginItems.length)),
      (label: context.l10n.vaultAPIAndKey(keyItems.length)),
      (label: context.l10n.vaultCountServers(serverItems.length)),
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
                                          (context.l10n.vaultFolder),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.headlineMedium?.copyWith(
                                        color: ov.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.secondaryContainer.withValues(
                                        alpha: 0.75,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                    ),
                                    child: Text(
                                      context.l10n.favoritesCountItems(
                                        folderItems.length,
                                      ),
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
                                context.l10n.vaultEndToEndAES256,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OvSortButton(
                          contextKey: 'folder:${widget.folderId}',
                          iconOnly: true,
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        _VaultAddOrb(onTap: () => context.push('/items/new')),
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
                                context.l10n.vaultNoMatchingItemsInFolder,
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
                                context.l10n.vaultQuickAccess,
                                style: textTheme.titleMedium?.copyWith(
                                  color: ov.onSurface,
                                ),
                              ),
                              Text(
                                context.l10n.favoritesCountItems(quick.length),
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
                                  context.l10n.vaultMoreInFolder,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: ov.onSurface,
                                  ),
                                ),
                                Text(
                                  context.l10n.favoritesCountItems(rest.length),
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
                                  _VaultItemRow(item: item),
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
    VaultItemKind.membershipCard => true,
    _ => false,
  };

  String _subtitle() => switch (widget.kind) {
    VaultItemKind.paymentCard => context.l10n.vaultCardNumbersExpiryAndCVV,
    VaultItemKind.bankAccount => context.l10n.vaultAccountNumbersSWIFTAndBranch,
    VaultItemKind.cryptoWallet =>
      context.l10n.vaultWalletAddressesAndRecoveryPhrases,
    VaultItemKind.membershipCard => context.l10n.vaultMemberIDsAndFastScan,
    VaultItemKind.passport => context.l10n.vaultPassportsAndTravelDocuments,
    VaultItemKind.idCard => context.l10n.vaultNationalIDAndIdentityCards,
    VaultItemKind.driverLicense =>
      context.l10n.vaultNationalAndInternationalLicenses,
    VaultItemKind.medicalRecord =>
      context.l10n.vaultHealthInsuranceBloodTypeAnd,
    VaultItemKind.secureNote => context.l10n.vaultRecoveryKeysSafeCodesAnd,
    VaultItemKind.identity =>
      context.l10n.vaultAddressAndContactAutofillProfiles,
    VaultItemKind.softwareLicense =>
      context.l10n.vaultSoftwareLicenseKeysAndSubscriptions,
    VaultItemKind.sshKey => context.l10n.vaultPublicKeysPrivateKeysAnd,
    VaultItemKind.apiCredential =>
      context.l10n.vaultSecretTokensWebhookSecretsAnd,
    VaultItemKind.server => context.l10n.vaultIPsSSHPortsRootCredentials,
    VaultItemKind.wifi => context.l10n.vaultSSIDsPasswordsAndQRSharing,
    _ => widget.kind.group.labelL10n(context.l10n),
  };

  String _sectionHeader() => switch (widget.kind) {
    VaultItemKind.passport => context.l10n.vaultSavedPassports,
    VaultItemKind.idCard => context.l10n.vaultIdentityCards,
    VaultItemKind.driverLicense => context.l10n.vaultAvailableLicenses,
    VaultItemKind.medicalRecord => context.l10n.vaultHealthRecords,
    VaultItemKind.secureNote => context.l10n.vaultAllNotes,
    VaultItemKind.identity => context.l10n.vaultAutofillProfiles,
    VaultItemKind.softwareLicense => context.l10n.vaultActiveLicenses,
    VaultItemKind.sshKey => context.l10n.vaultAuthenticationKeys,
    VaultItemKind.apiCredential => context.l10n.vaultTokensAndAPIKeys,
    VaultItemKind.server => context.l10n.vaultServerInfrastructure,
    VaultItemKind.wifi => context.l10n.vaultSavedNetworks,
    _ => widget.kind.labelL10n(context.l10n),
  };

  List<({String label, bool Function(VaultItem) match})> _buildFilters(
    List<VaultItem> items,
    AppLocalizations l10n,
  ) {
    return switch (widget.kind) {
      VaultItemKind.paymentCard => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label:
              'Visa (${items.where((i) => (i.cardBrand ?? '').toLowerCase().contains('visa')).length})',
          match: (i) => (i.cardBrand ?? '').toLowerCase().contains('visa'),
        ),
        (
          label:
              'Mastercard (${items.where((i) => (i.cardBrand ?? '').toLowerCase().contains('master')).length})',
          match: (i) => (i.cardBrand ?? '').toLowerCase().contains('master'),
        ),
      ],
      VaultItemKind.bankAccount => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: context.l10n.vaultChecking,
          match: (i) => !(i.fieldValue('account_type') ?? '')
              .toLowerCase()
              .contains('tiết kiệm'),
        ),
        (
          label: context.l10n.vaultSavings,
          match: (i) => (i.fieldValue('account_type') ?? '')
              .toLowerCase()
              .contains('tiết kiệm'),
        ),
      ],
      VaultItemKind.passport => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: context.l10n.vaultValid,
          match: (i) {
            final raw = i.fieldValue('expiry_date')?.trim() ?? '';
            final parsed = DateTime.tryParse(raw);
            return parsed != null && !parsed.isBefore(DateTime.now());
          },
        ),
        (
          label: context.l10n.vaultExpiring,
          match: (i) {
            final raw = i.fieldValue('expiry_date')?.trim() ?? '';
            final parsed = DateTime.tryParse(raw);
            if (parsed == null) return false;
            return parsed.difference(DateTime.now()).inDays <= 180;
          },
        ),
      ],
      VaultItemKind.idCard => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: context.l10n.vaultChipID,
          match: (i) {
            final idType = (i.fieldValue('id_type') ?? i.name).toLowerCase();
            final digits = (i.fieldValue('id_number') ?? '').replaceAll(
              RegExp(r'\D'),
              '',
            );
            return idType.contains('chip') ||
                idType.contains('cccd') ||
                digits.length == 12;
          },
        ),
      ],
      VaultItemKind.driverLicense => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: context.l10n.vaultClassB2,
          match: (i) => '${i.fieldValue('license_class') ?? ''} ${i.name}'
              .toLowerCase()
              .contains('b2'),
        ),
      ],
      VaultItemKind.medicalRecord => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: context.l10n.vaultInsurance,
          match: (i) =>
              (i.fieldValue('insurance_number') ??
                      i.fieldValue('insurance_provider') ??
                      '')
                  .trim()
                  .isNotEmpty,
        ),
      ],
      VaultItemKind.secureNote => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: context.l10n.vaultRecovery,
          match: (i) =>
              i.favorite ||
              i.name.toLowerCase().contains('khôi phục') ||
              i.name.toLowerCase().contains('backup'),
        ),
        (label: context.l10n.homePersonal, match: (i) => !i.favorite),
      ],
      VaultItemKind.identity => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: context.l10n.homePersonal,
          match: (i) =>
              !i.name.toLowerCase().contains('công việc') &&
              !i.name.toLowerCase().contains('work') &&
              (i.fieldValue('company') ?? '').trim().isEmpty,
        ),
        (
          label: context.l10n.homeWork,
          match: (i) =>
              i.name.toLowerCase().contains('công việc') ||
              i.name.toLowerCase().contains('work') ||
              (i.fieldValue('company') ?? '').trim().isNotEmpty,
        ),
      ],
      VaultItemKind.softwareLicense => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: context.l10n.vaultDeveloper,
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
          label: context.l10n.vaultUtilitiesAndDesign,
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
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: 'Ed25519',
          match: (i) => (i.fieldValue('key_type') ?? 'Ed25519')
              .toLowerCase()
              .contains('ed25519'),
        ),
        (
          label: 'RSA 4096',
          match: (i) =>
              (i.fieldValue('key_type') ?? '').toLowerCase().contains('rsa'),
        ),
      ],
      VaultItemKind.apiCredential => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: 'Production',
          match: (i) {
            final env = (i.fieldValue('environment') ?? '').toLowerCase();
            return env.isEmpty || env.contains('prod') || env.contains('live');
          },
        ),
        (
          label: context.l10n.vaultInfraAndGit,
          match: (i) {
            final p = '${i.fieldValue('provider') ?? ''} ${i.name}'
                .toLowerCase();
            return p.contains('git') ||
                p.contains('cloud') ||
                p.contains('infra');
          },
        ),
      ],
      VaultItemKind.server => [
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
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
        (label: context.l10n.vaultCountAll(items.length), match: (_) => true),
        (
          label: context.l10n.vaultOffice,
          match: (i) {
            final s = '${i.fieldValue('ssid') ?? ''} ${i.name} ${i.notes ?? ''}'
                .toLowerCase();
            return s.contains('studio') ||
                s.contains('office') ||
                s.contains('văn phòng') ||
                s.contains('guest');
          },
        ),
        (
          label: context.l10n.vaultHome,
          match: (i) {
            final s = '${i.fieldValue('ssid') ?? ''} ${i.name} ${i.notes ?? ''}'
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
  ) => itemStatusBadge(
    item,
    ov,
    context.l10n,
    index: index,
    forCategoryList: true,
  );

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final vault = ref.watch(vaultStateProvider);
    final textTheme = Theme.of(context).textTheme;
    final items = vault.activeItems
        .where((i) => i.kind == widget.kind)
        .toList(growable: false);
    final filters = _buildFilters(items, context.l10n);
    final safeIdx = filters.isEmpty
        ? 0
        : _filterIndex.clamp(0, filters.length - 1);
    final sortChoice = ref.watch(
      listSortProvider('category:${widget.kind.wireId}'),
    );
    final filtered = sortVaultItems(
      filters.isEmpty
          ? items
          : items.where(filters[safeIdx].match).toList(growable: false),
      sortChoice,
    );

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
                                      widget.kind.labelL10n(context.l10n),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.headlineMedium?.copyWith(
                                        color: ov.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.secondaryContainer.withValues(
                                        alpha: 0.75,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                    ),
                                    child: Text(
                                      _isFinancial
                                          ? '${filtered.length}'
                                          : (context.l10n.favoritesCountItems(
                                              filtered.length,
                                            )),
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
                                _subtitle(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OvSortButton(
                          contextKey: 'category:${widget.kind.wireId}',
                          iconOnly: true,
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        // No expand/collapse button (Stitch 026 header has
                        // only the + orb): swipe down/up on the stack
                        // expands/collapses via onExpandedChanged below.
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
                                  onTap: () => setState(() => _filterIndex = i),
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
                                context.l10n.vaultNoItemsYet(
                                  widget.kind.labelL10n(context.l10n),
                                ),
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
                                label: Text(context.l10n.vaultAddItem),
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
                                    _sectionHeader(),
                                    style: textTheme.titleMedium?.copyWith(
                                      color: ov.onSurface,
                                    ),
                                  ),
                                  Text(
                                    context.l10n.favoritesCountItems(
                                      filtered.length,
                                    ),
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
                                    badge: _statusBadge(filtered[i], i, ov),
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
                                        context
                                            .l10n
                                            .vaultAutomaticRenewalReminder6Months,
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
  const _DocumentCategoryRow({required this.item, this.badge});

  final VaultItem item;
  final ({String label, Color bg, Color fg})? badge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final payload = _itemCopyPayload(item);

    return SwipeVaultItemRow(
      item: item,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.push('/items/detail/${item.id}'),
          onLongPress: () => _copyAndNotify(
            context,
            ref,
            payload,
            context.l10n.vaultNameCopied(item.name),
          ),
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
                              style: textTheme.titleMedium?.copyWith(
                                color: ov.onSurface,
                              ),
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
                        item.subtitleL10n(context.l10n),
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
      context.l10n.vaultCountAll(trashed.length),
      context.l10n.vaultCountExpiring(trashed.where(isExpiring).length),
      context.l10n.vaultCountDeveloper(trashed.where(isTech).length),
      context.l10n.vaultCountFinance(trashed.where(isFinance).length),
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
                                      context.l10n.vaultTrashRecentlyDeleted,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.headlineMedium?.copyWith(
                                        color: ov.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.errorContainer.withValues(
                                        alpha: 0.70,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                    ),
                                    child: Text(
                                      context.l10n.favoritesCountItems(
                                        trashed.length,
                                      ),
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
                                context.l10n.vaultPermanentlyPurgedAfter30Days,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: trashed.isEmpty
                              ? null
                              : () async {
                                  final l10n = context.l10n;
                                  final ok = await _confirmPermanentDelete(
                                    context,
                                    title: l10n.vaultEmptyTrashTitle,
                                    message: l10n.vaultAllItemsInTrashWill(
                                      trashed.length,
                                    ),
                                    confirmLabel: l10n.vaultEmptyTrashAction,
                                  );
                                  if (!ok || !context.mounted) return;
                                  ref
                                      .read(vaultStateProvider.notifier)
                                      .emptyTrash();
                                  ScaffoldMessenger.of(context)
                                    ..clearSnackBars()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(l10n.vaultTrashEmptied),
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
                          context.l10n.vaultPendingRestore,
                          style: textTheme.titleMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                        Text(
                          context.l10n.favoritesCountItems(filtered.length),
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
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
                              context.l10n.vaultNoDeletedItems,
                              style: textTheme.titleMedium?.copyWith(
                                color: ov.onSurface,
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterXs),
                            Text(
                              context.l10n.vaultDeletedItemsRemainSafelyHere,
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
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
                                      color: ov.errorContainer.withValues(
                                        alpha: 0.60,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.lg,
                                      ),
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
                                                color:
                                                    (_daysRemaining(item) ??
                                                            99) <=
                                                        7
                                                    ? ov.errorContainer
                                                          .withValues(
                                                            alpha: 0.75,
                                                          )
                                                    : ov.surfaceContainerLow,
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                _daysRemaining(item) == null
                                                    ? (context
                                                          .l10n
                                                          .vaultDeleted)
                                                    : (context.l10n
                                                          .vaultDaysDLeft(
                                                            _daysRemaining(
                                                              item,
                                                            )!,
                                                          )),
                                                style: textTheme.labelSmall
                                                    ?.copyWith(
                                                      fontSize: 10,
                                                      color:
                                                          (_daysRemaining(
                                                                    item,
                                                                  ) ??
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
                                          '${item.kind.labelL10n(context.l10n)} · ${item.subtitleL10n(context.l10n)}',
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
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.full,
                                    ),
                                    child: Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: ov.secondaryContainer.withValues(
                                          alpha: 0.75,
                                        ),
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
                                        title: context
                                            .l10n
                                            .vaultDeleteItemPermanently,
                                        message: context.l10n
                                            .vaultWillBePermanentlyDeletedAnd(
                                              item.name,
                                            ),
                                        confirmLabel: context
                                            .l10n
                                            .vaultDeleteForeverConfirm,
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
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.full,
                                    ),
                                    child: Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: ov.errorContainer.withValues(
                                          alpha: 0.65,
                                        ),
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
                              borderRadius: BorderRadius.circular(OvRadius.lg),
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
                              context.l10n.vaultRestoredItemsReturnToTheir,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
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
