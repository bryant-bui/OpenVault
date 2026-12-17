import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/api_client.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../items/item_shared_widgets.dart';

String localizeVaultPlusError(String code, AppLocalizations l10n) =>
    switch (code) {
      'passphrase_too_short' => l10n.vaultPlusPassphraseMustBeAtLeast8,
      'current_passphrase_mismatch' =>
        l10n.vaultPlusCurrentPassphraseDoesNotMatch,
      'invalid_recovery_key' => l10n.vaultPlusInvalidRecoveryKey,
      'wrong_passphrase' => l10n.vaultPlusIncorrectVaultPassphrase,
      'cooldown_active' => l10n.vaultPlusCooldownActive15MinLockAfter,
      'biometric_failed' =>
        l10n.vaultPlusBiometricAuthenticationFailedOrUnavailable,
      _ => code,
    };

String localizeStrengthLevel(String level, AppLocalizations l10n) =>
    switch (level) {
      'strong' => l10n.vaultPlusStrong,
      'good' => l10n.vaultPlusGood,
      'fair' => l10n.vaultPlusFair,
      'weak' => l10n.vaultPlusWeak,
      _ => '',
    };

/// 138 | Vault+ · Thêm Tài Liệu (Light)
Future<void> showVaultPlusAddDocumentSheet(
  BuildContext context, {
  required WidgetRef ref,
}) {
  final l10n = context.l10n;
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) {
      final ov = ctx.ov;
      final textTheme = Theme.of(ctx).textTheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.vaultPlusAddToVault, style: textTheme.titleLarge),
                    Text(
                      l10n.vaultPlusFilesAreEncryptedLocallyOnDevice,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Symbols.close),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          _AddDocTile(
            icon: Symbols.picture_as_pdf,
            iconColor: ov.error,
            title: l10n.vaultPlusPDFDocument,
            subtitle: l10n.vaultPlusChoosePDFDocumentsOrRecords,
            onTap: () {
              Navigator.of(ctx).pop();
              context.push('/vault-plus/pick/pdf');
            },
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _AddDocTile(
            icon: Symbols.photo_library,
            iconColor: ov.primary,
            title: l10n.vaultPlusPhotoFromLibrary,
            subtitle: l10n.vaultPlusPickPhotosFromBuiltInSecure,
            onTap: () {
              Navigator.of(ctx).pop();
              context.push('/vault-plus/pick/photo');
            },
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _AddDocTile(
            icon: Symbols.photo_camera,
            iconColor: ov.success,
            title: l10n.vaultPlusRAMPrivateCamera,
            subtitle: l10n.vaultPlusCaptureDirectlyIntoRAMNeverSaved,
            onTap: () {
              Navigator.of(ctx).pop();
              context.push('/vault-plus/camera');
            },
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _AddDocTile(
            icon: Symbols.sticky_note_2,
            iconColor: ov.tertiary,
            title: l10n.vaultPlusEncryptedQuickNote,
            subtitle: l10n.vaultPlusWriteAES256GCMEncryptedPrivate,
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusQuickNoteSheet(context, ref: ref);
            },
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _AddDocTile(
            icon: Symbols.create_new_folder,
            iconColor: ov.warning,
            title: l10n.vaultPlusNewFolder,
            subtitle: l10n.vaultPlusGroupDocumentsIntoAnEncryptedFolder,
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusCreateFolderSheet(context, ref: ref);
            },
          ),
        ],
      );
    },
  );
}

class _AddDocTile extends StatelessWidget {
  const _AddDocTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.lg),
      tintColor: ov.surfaceContainerLow.withValues(alpha: 0.72),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(OvRadius.md),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.titleSmall),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Icon(Symbols.chevron_right, color: ov.onSurfaceVariant),
        ],
      ),
    );
  }
}

/// 140 | Vault+ · Tùy Chọn Tài Liệu (Light)
Future<void> showVaultPlusDocOptionsSheet(
  BuildContext context, {
  required WidgetRef ref,
  required SafeDocumentItem doc,
}) {
  final l10n = context.l10n;
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) {
      final ov = ctx.ov;
      final textTheme = Theme.of(ctx).textTheme;
      final sizeLabel = doc.byteLength >= 1024 * 1024
          ? '${(doc.byteLength / (1024 * 1024)).toStringAsFixed(2)} MB'
          : '${(doc.byteLength / 1024).clamp(0.1, 999).toStringAsFixed(1)} KB';

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: ov.primaryContainer.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: Icon(
                  doc.isPdf
                      ? Symbols.picture_as_pdf
                      : (doc.isImage ? Symbols.image : Symbols.description),
                  color: ov.primary,
                ),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doc.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      '${l10n.vaultPlusUnlocked} · $sizeLabel · ${doc.folderId ?? (l10n.vaultPlusRoot)}',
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
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Symbols.close),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          itemHairlineDivider(ov),
          _OvSheetRow(
            icon: Symbols.delete,
            iconColor: ov.error,
            title: l10n.vaultPlusDeleteFile,
            titleColor: ov.error,
            onTap: () async {
              Navigator.of(ctx).pop();
              final deleted = await ref
                  .read(vaultPlusStateProvider.notifier)
                  .syncDeleteDocument(doc.id);
              if (!deleted && context.mounted) {
                final err = ref.read(vaultPlusStateProvider).lastError;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(err ?? (l10n.vaultPlusUnableToDeleteFile)),
                  ),
                );
              }
            },
          ),
          _OvSheetRow(
            icon: Symbols.download,
            title: l10n.vaultPlusDownload,
            subtitle: l10n.vaultPlusDownloadDecryptInRAMNoPlaintext,
            onTap: () async {
              Navigator.of(ctx).pop();
              final bytes = await ref
                  .read(vaultPlusStateProvider.notifier)
                  .downloadEncryptedDocumentRemote(doc.id);
              if (!context.mounted) return;
              final err = ref.read(vaultPlusStateProvider).lastError;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    bytes == null
                        ? (err ?? (l10n.vaultPlusUnableToDownloadDecryptFile))
                        : (l10n.vaultPlusDecryptedBytesInRAM(bytes.length)),
                  ),
                ),
              );
            },
          ),
          _OvSheetRow(
            icon: doc.isOfflineReady ? Symbols.cloud_done : Symbols.cloud_off,
            iconColor: doc.isOfflineReady ? ov.success : null,
            title: doc.isOfflineReady
                ? (l10n.vaultPlusAvailableOffline)
                : (l10n.vaultPlusSaveForOffline),
            onTap: () {
              ref
                  .read(vaultPlusStateProvider.notifier)
                  .toggleOfflineDocument(doc.id);
              Navigator.of(ctx).pop();
            },
          ),
          _OvSheetRow(
            icon: Symbols.star,
            iconColor: doc.isFavorite ? ov.warning : null,
            iconFill: doc.isFavorite ? 1.0 : 0.0,
            title: doc.isFavorite
                ? (l10n.vaultPlusRemoveFavorite)
                : (l10n.vaultPlusFavorite),
            onTap: () {
              ref
                  .read(vaultPlusStateProvider.notifier)
                  .toggleFavoriteDocument(doc.id);
              Navigator.of(ctx).pop();
            },
          ),
          _OvSheetRow(
            icon: Symbols.edit,
            title: l10n.vaultPlusRename,
            showChevron: true,
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusRenameDocSheet(context, ref: ref, doc: doc);
            },
          ),
          _OvSheetRow(
            icon: Symbols.drive_file_move,
            title: l10n.vaultPlusMoveToFolder,
            showChevron: true,
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusMoveFolderSheet(context, ref: ref, doc: doc);
            },
          ),
          _OvSheetRow(
            icon: Symbols.sticky_note_2,
            iconColor: ov.tertiary,
            title: l10n.vaultPlusFilterNotes,
            showChevron: true,
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusQuickNoteSheet(context, ref: ref, existingDoc: doc);
            },
          ),
          _OvSheetRow(
            icon: Symbols.info,
            title: l10n.vaultPlusDocumentDetails,
            showChevron: true,
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusDocDetailSheet(context, doc: doc);
            },
          ),
        ],
      );
    },
  );
}

/// 122 | Vault+ · Chi Tiết Tài Liệu (Light)
Future<void> showVaultPlusDocDetailSheet(
  BuildContext context, {
  required SafeDocumentItem doc,
}) {
  final l10n = context.l10n;
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) {
      final ov = ctx.ov;
      final textTheme = Theme.of(ctx).textTheme;
      final sizeLabel = doc.byteLength >= 1024 * 1024
          ? '${(doc.byteLength / (1024 * 1024)).toStringAsFixed(2)} MB'
          : '${(doc.byteLength / 1024).clamp(0.1, 999).toStringAsFixed(1)} KB';

      Widget row(String label, String value, {bool mono = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 112,
              child: Text(
                label,
                style: textTheme.bodySmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: mono
                    ? OpenVaultTheme.monoStyle(fontSize: 12)
                    : textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      );

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Symbols.info, color: ov.primary),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.vaultPlusDocumentDetails,
                      style: textTheme.titleLarge,
                    ),
                    Text(
                      l10n.vaultPlusEncryptedContainerMetadata,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Symbols.close),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: ov.successSoft,
                borderRadius: BorderRadius.circular(OvRadius.full),
              ),
              child: Text(
                'OVSF v1 · AES-256-GCM',
                style: OpenVaultTheme.monoStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: ov.success,
                ),
              ),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          row(l10n.vaultPlusTitle, doc.title),
          itemHairlineDivider(ov),
          row(l10n.vaultFolder, doc.folderId ?? (l10n.vaultPlusRoot)),
          itemHairlineDivider(ov),
          row(l10n.vaultPlusOriginalSize, sizeLabel),
          itemHairlineDivider(ov),
          row(l10n.vaultPlusMIMEType, doc.mimeType, mono: true),
          itemHairlineDivider(ov),
          row(
            l10n.vaultPlusOfflineStorage,
            doc.isOfflineReady
                ? (l10n.vaultPlusAvailableOffline2)
                : (l10n.vaultPlusCloudOnly),
          ),
          itemHairlineDivider(ov),
          row(l10n.vaultPlusCreated, doc.createdAt),
          if ((doc.digestHex ?? '').isNotEmpty) ...[
            itemHairlineDivider(ov),
            row(
              doc.digestHex!.length == 64
                  ? 'SHA-256'
                  : doc.digestHex!.length == 40
                  ? 'SHA-1'
                  : 'Digest',
              doc.digestHex!,
              mono: true,
            ),
          ],
          if ((doc.noteContent ?? '').isNotEmpty) ...[
            itemHairlineDivider(ov),
            row(l10n.vaultPlusFilterNotes, doc.noteContent!),
          ],
          const SizedBox(height: OvSpacing.gutterLg),
          Consumer(
            builder: (context, ref, _) {
              final isRemote = isRemoteServerUrl(
                ref.watch(authStateProvider.select((s) => s.serverUrl)),
              );
              if (!isRemote || doc.isQuickNote) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final bytes = await ref
                        .read(vaultPlusStateProvider.notifier)
                        .downloadEncryptedDocumentRemote(doc.id);
                    if (!ctx.mounted) return;
                    if (bytes == null) {
                      final err = ref.read(vaultPlusStateProvider).lastError;
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text(
                            err ?? (l10n.vaultPlusUnableToDownloadDecryptFile),
                          ),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text(
                            l10n.vaultPlusDecryptedBytesInRAM(bytes.length),
                          ),
                        ),
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Symbols.cloud_download, size: 18),
                  label: Text(l10n.vaultPlusDownloadDecryptRAM),
                ),
              );
            },
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: ov.primaryContainer,
              foregroundColor: ov.onPrimary,
              shape: const StadiumBorder(),
            ),
            child: Text(l10n.vaultPlusClose),
          ),
        ],
      );
    },
  );
}

Future<void> showVaultPlusRenameDocSheet(
  BuildContext context, {
  required WidgetRef ref,
  required SafeDocumentItem doc,
}) {
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) => _RenameDocSheetBody(
      initialTitle: doc.title,
      onSave: (title) => ref
          .read(vaultPlusStateProvider.notifier)
          .renameDocument(doc.id, title),
    ),
  );
}

class _RenameDocSheetBody extends StatefulWidget {
  const _RenameDocSheetBody({required this.initialTitle, required this.onSave});

  final String initialTitle;
  final ValueChanged<String> onSave;

  @override
  State<_RenameDocSheetBody> createState() => _RenameDocSheetBodyState();
}

class _RenameDocSheetBodyState extends State<_RenameDocSheetBody> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.vaultPlusRenameDocument,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        _OvFlatField(
          label: context.l10n.vaultPlusDocumentTitle,
          controller: _ctrl,
          icon: Symbols.edit,
          autofocus: true,
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                ),
                child: Text(context.l10n.vaultCancel),
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: FilledButton(
                onPressed: () {
                  if (_ctrl.text.trim().isNotEmpty) {
                    widget.onSave(_ctrl.text.trim());
                  }
                  Navigator.of(context).pop();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: ov.primaryContainer,
                  foregroundColor: ov.onPrimary,
                  shape: const StadiumBorder(),
                ),
                child: Text(context.l10n.vaultSaveItem),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 126 | Vault+ · Di Chuyển Vào Thư Mục (Light)
Future<void> showVaultPlusMoveFolderSheet(
  BuildContext context, {
  required WidgetRef ref,
  required SafeDocumentItem doc,
}) {
  final l10n = context.l10n;
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) {
      final ov = ctx.ov;
      final safe = ref.read(vaultPlusStateProvider);
      final textTheme = Theme.of(ctx).textTheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.vaultPlusMove(doc.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleLarge,
                    ),
                    Text(
                      l10n.vaultPlusChooseDestinationFolder,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Symbols.close),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _OvSheetRow(
            icon: Symbols.shield_lock,
            title: l10n.vaultPlusRootFolderVault,
            subtitle: l10n.vaultPlusTopLevelOfTheSafe,
            trailing: doc.folderId == null
                ? Icon(Symbols.check, color: ov.primary)
                : null,
            onTap: () {
              ref
                  .read(vaultPlusStateProvider.notifier)
                  .moveDocumentToFolder(doc.id, null);
              Navigator.of(ctx).pop();
            },
          ),
          for (final folder in safe.folders) ...[
            itemHairlineDivider(ov),
            _OvSheetRow(
              icon: Symbols.folder,
              iconColor: ov.warning,
              title: folder,
              subtitle:
                  '${safe.documents.where((d) => d.folderId == folder).length} ${l10n.vaultPlusItems}',
              trailing: doc.folderId == folder
                  ? Icon(Symbols.check, color: ov.primary)
                  : null,
              onTap: () {
                ref
                    .read(vaultPlusStateProvider.notifier)
                    .moveDocumentToFolder(doc.id, folder);
                Navigator.of(ctx).pop();
              },
            ),
          ],
          const SizedBox(height: OvSpacing.gutterMd),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              showVaultPlusCreateFolderSheet(
                context,
                ref: ref,
                moveDocId: doc.id,
              );
            },
            style: OutlinedButton.styleFrom(
              side: BorderSide.none,
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Symbols.add),
            label: Text(l10n.vaultPlusCreateNewFolderMove),
          ),
        ],
      );
    },
  );
}

/// 137 | Vault+ · Tạo Thư Mục Mới (Light)
Future<void> showVaultPlusCreateFolderSheet(
  BuildContext context, {
  required WidgetRef ref,
  String? existingName,
  String? moveDocId,
}) {
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) => _CreateFolderSheetBody(
      existingName: existingName,
      onSubmit: (name) {
        final notifier = ref.read(vaultPlusStateProvider.notifier);
        if (existingName != null) {
          notifier.renameFolder(existingName, name);
        } else {
          final created = notifier.createFolder(name);
          if (created != null && moveDocId != null) {
            notifier.moveDocumentToFolder(moveDocId, created);
          }
        }
      },
    ),
  );
}

class _CreateFolderSheetBody extends StatefulWidget {
  const _CreateFolderSheetBody({this.existingName, required this.onSubmit});

  final String? existingName;
  final ValueChanged<String> onSubmit;

  @override
  State<_CreateFolderSheetBody> createState() => _CreateFolderSheetBodyState();
}

class _CreateFolderSheetBodyState extends State<_CreateFolderSheetBody> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.existingName ?? '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final isRename = widget.existingName != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Symbols.create_new_folder, color: ov.warning),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: Text(
                isRename
                    ? (context.l10n.vaultPlusRenameFolder)
                    : (context.l10n.vaultPlusCreateNewFolder),
                style: textTheme.titleLarge,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          context.l10n.vaultPlusGroupRelatedVaultDocumentsTogether,
          style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        _OvFlatField(
          label: context.l10n.vaultPlusFolderName,
          controller: _ctrl,
          icon: Symbols.folder,
          autofocus: true,
        ),
        const SizedBox(height: 6),
        Text(
          context.l10n.vaultPlusFoldersSyncEncryptedAcrossYourSigned,
          style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                ),
                child: Text(context.l10n.vaultCancel),
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: FilledButton(
                onPressed: () {
                  if (_ctrl.text.trim().isNotEmpty) {
                    widget.onSubmit(_ctrl.text.trim());
                  }
                  Navigator.of(context).pop();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: ov.primaryContainer,
                  foregroundColor: ov.onPrimary,
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  isRename
                      ? (context.l10n.vaultSaveItem)
                      : (context.l10n.vaultPlusCreateFolder),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 141 | Vault+ · Tùy Chọn Thư Mục (Light)
Future<void> showVaultPlusFolderOptionsSheet(
  BuildContext context, {
  required WidgetRef ref,
  required String folderName,
  required int itemCount,
}) {
  final l10n = context.l10n;
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) {
      final ov = ctx.ov;
      final textTheme = Theme.of(ctx).textTheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Symbols.folder, color: ov.warning),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      folderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      '$itemCount ${l10n.vaultPlusDocuments}',
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Symbols.close),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          itemHairlineDivider(ov),
          _OvSheetRow(
            icon: Symbols.folder_open,
            title: l10n.vaultPlusOpenFolder,
            subtitle: l10n.vaultPlusViewDocumentsInside,
            showChevron: true,
            onTap: () {
              ref
                  .read(vaultPlusStateProvider.notifier)
                  .setSelectedFolder(folderName);
              Navigator.of(ctx).pop();
            },
          ),
          _OvSheetRow(
            icon: Symbols.edit,
            iconColor: ov.onSurface,
            title: l10n.vaultPlusRenameFolder,
            subtitle: l10n.vaultPlusUpdateDisplayName,
            showChevron: true,
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusCreateFolderSheet(
                context,
                ref: ref,
                existingName: folderName,
              );
            },
          ),
          _OvSheetRow(
            icon: Symbols.delete,
            iconColor: ov.error,
            title: l10n.vaultPlusDeleteFolder,
            titleColor: ov.error,
            subtitle: l10n.vaultPlusContainedFilesRemainSafeInRoot,
            showChevron: true,
            onTap: () {
              ref
                  .read(vaultPlusStateProvider.notifier)
                  .deleteFolder(folderName);
              Navigator.of(ctx).pop();
            },
          ),
        ],
      );
    },
  );
}

/// 128 | Vault+ · Ghi Chú Nhanh Mã Hóa (Light)
Future<void> showVaultPlusQuickNoteSheet(
  BuildContext context, {
  required WidgetRef ref,
  SafeDocumentItem? existingDoc,
}) {
  final l10n = context.l10n;
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) => _QuickNoteSheetBody(
      existingDoc: existingDoc,
      onSave: (title, body) async {
        final notifier = ref.read(vaultPlusStateProvider.notifier);
        if (existingDoc != null) {
          notifier.updateDocumentNote(existingDoc.id, body);
        } else {
          final created = await notifier.uploadEncryptedDocumentRemote(
            title: title,
            mimeType: 'text/plain',
            plainBytes: Uint8List.fromList(utf8.encode(body)),
            category: 'other',
            isQuickNote: true,
            noteContent: body,
          );
          if (created == null && context.mounted) {
            final err = ref.read(vaultPlusStateProvider).lastError;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  err ?? (l10n.vaultPlusUnableToUploadEncryptedNote),
                ),
              ),
            );
          }
        }
      },
    ),
  );
}

class _QuickNoteSheetBody extends StatefulWidget {
  const _QuickNoteSheetBody({this.existingDoc, required this.onSave});

  final SafeDocumentItem? existingDoc;
  final void Function(String title, String body) onSave;

  @override
  State<_QuickNoteSheetBody> createState() => _QuickNoteSheetBodyState();
}

class _QuickNoteSheetBodyState extends State<_QuickNoteSheetBody> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.existingDoc?.title ?? '');
    _bodyCtrl = TextEditingController(
      text: widget.existingDoc?.noteContent ?? '',
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final isEditDoc = widget.existingDoc != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Symbols.sticky_note_2, color: ov.primary),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEditDoc
                        ? (context.l10n.vaultPlusNote(
                            widget.existingDoc!.title,
                          ))
                        : (context.l10n.vaultPlusEncryptedQuickNote2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleLarge,
                  ),
                  Text(
                    context.l10n.vaultPlusLocallyEncryptedPrivateNote,
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Symbols.close),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        if (!isEditDoc) ...[
          _OvFlatField(
            label: context.l10n.vaultPlusNoteTitle,
            controller: _titleCtrl,
            icon: Symbols.sticky_note_2,
          ),
          const SizedBox(height: OvSpacing.gutterSm),
        ],
        _OvFlatField(
          label: context.l10n.vaultPlusSecureNoteContent,
          controller: _bodyCtrl,
          icon: Symbols.lock,
          maxLines: 4,
        ),
        if (isEditDoc) ...[
          const SizedBox(height: OvSpacing.gutterSm),
          Row(
            children: [
              Icon(Symbols.warning, size: 16, color: ov.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.l10n.vaultPlusEditingADocumentNoteDoesNot,
                  style: textTheme.labelSmall?.copyWith(color: ov.warning),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: OvSpacing.gutterSm),
        Row(
          children: [
            Icon(Symbols.verified_user, size: 16, color: ov.success),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                context.l10n.vaultPlusEncryptedLocallyWithAES256GCM2,
                style: textTheme.labelSmall?.copyWith(color: ov.success),
              ),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        FilledButton(
          onPressed: () {
            final title = _titleCtrl.text.trim();
            final body = _bodyCtrl.text.trim();
            if (!isEditDoc && title.isEmpty && body.isEmpty) return;
            widget.onSave(
              title.isEmpty ? (context.l10n.vaultPlusVaultNote) : title,
              body,
            );
            Navigator.of(context).pop();
          },
          style: FilledButton.styleFrom(
            backgroundColor: ov.primaryContainer,
            foregroundColor: ov.onPrimary,
            shape: const StadiumBorder(),
          ),
          child: Text(context.l10n.vaultPlusSaveNote),
        ),
      ],
    );
  }
}

/// Stitch sheet row: icon, title/subtitle, optional chevron/trailing.
class _OvSheetRow extends StatelessWidget {
  const _OvSheetRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.iconColor,
    this.titleColor,
    this.iconFill,
    this.showChevron = false,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? iconColor;
  final Color? titleColor;
  final double? iconFill;
  final bool showChevron;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OvRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterSm,
          vertical: OvSpacing.gutterMd,
        ),
        child: Row(
          children: [
            Icon(icon, color: iconColor ?? ov.primary, fill: iconFill),
            const SizedBox(width: OvSpacing.gutterMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(color: titleColor),
                  ),
                  if (subtitle != null)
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
            ?trailing,
            if (showChevron)
              Icon(Symbols.chevron_right, color: ov.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// Stitch field pattern: label above, matte rounded container, flat input.
class _OvFlatField extends StatelessWidget {
  const _OvFlatField({
    required this.label,
    required this.controller,
    required this.icon,
    this.autofocus = false,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final bool autofocus;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(color: ov.primary),
        ),
        const SizedBox(height: OvSpacing.gutterXs),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterXs,
          ),
          decoration: BoxDecoration(
            color: ov.surfaceContainerLow.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(OvRadius.lg),
          ),
          child: Row(
            crossAxisAlignment: maxLines > 1
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Padding(
                padding: EdgeInsets.only(top: maxLines > 1 ? 12 : 0),
                child: Icon(icon, size: 20, color: ov.primary),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: TextField(
                  controller: controller,
                  autofocus: autofocus,
                  maxLines: maxLines,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
