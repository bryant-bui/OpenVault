import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:camera/camera.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' hide XFile;
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../items/item_shared_widgets.dart';
import 'vault_plus_doc_viewer.dart';
import 'vault_plus_document_scan.dart';

String localizeVaultPlusError(
  String code,
  AppLocalizations l10n,
) => switch (code) {
  'passphrase_too_short' => l10n.vaultPlusPassphraseMustBeAtLeast8,
  'current_passphrase_mismatch' => l10n.vaultPlusCurrentPassphraseDoesNotMatch,
  'invalid_recovery_key' => l10n.vaultPlusInvalidRecoveryKey,
  'wrong_passphrase' => l10n.vaultPlusIncorrectVaultPassphrase,
  'cooldown_active' => l10n.vaultPlusCooldownActive15MinLockAfter,
  'biometric_failed' =>
    l10n.vaultPlusBiometricAuthenticationFailedOrUnavailable,
  'vault_plus_already_configured' =>
    l10n.localeName.startsWith('vi')
        ? 'Vault+ đã được thiết lập trên máy chủ. Hãy mở khoá bằng mật khẩu Vault+ cũ.'
        : 'Vault+ is already set up on the server. Unlock with your existing Vault+ passphrase.',
  'safe_folder_sync_failed' =>
    l10n.localeName.startsWith('vi')
        ? 'Không đồng bộ được thư mục với máy chủ. Kiểm tra kết nối rồi thử lại.'
        : 'Could not sync the folder with the server. Check your connection and try again.',
  'safe_folder_duplicate' =>
    l10n.localeName.startsWith('vi')
        ? 'Đã có thư mục với tên này.'
        : 'A folder with this name already exists.',
  'safe_label_sync_failed' =>
    l10n.localeName.startsWith('vi')
        ? 'Không đồng bộ được nhãn với máy chủ. Kiểm tra kết nối rồi thử lại.'
        : 'Could not sync the label with the server. Check your connection and try again.',
  'safe_label_duplicate' =>
    l10n.localeName.startsWith('vi')
        ? 'Đã có nhãn với tên này.'
        : 'A label with this name already exists.',
  'safe_metadata_conflict' =>
    l10n.localeName.startsWith('vi')
        ? 'Thay đổi trên máy này xung đột với bản trên máy chủ nên chưa được ghi đè. Hãy kiểm tra lại rồi thử đồng bộ.'
        : 'A change on this device conflicts with the server version, so it was not overwritten. Review it and sync again.',
  'safe_metadata_pending' =>
    l10n.localeName.startsWith('vi')
        ? 'Còn thay đổi Vault+ chưa đồng bộ. Hãy kết nối mạng, mở Vault+ để đồng bộ xong rồi thử lại.'
        : 'Vault+ changes are still waiting to sync. Connect, open Vault+ to finish syncing, then try again.',
  'safe_metadata_outbox_failed' =>
    l10n.localeName.startsWith('vi')
        ? 'Không lưu được thay đổi trên máy này. Thay đổi đã được hoàn lại.'
        : 'Could not store the change on this device. It was reverted.',
  'safe_locked' =>
    l10n.localeName.startsWith('vi')
        ? 'Vault+ đang khoá. Hãy mở khoá rồi thử lại.'
        : 'Vault+ is locked. Unlock it and try again.',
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
    innerCard: false,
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
                      l10n.vaultPlusAddChooseContent,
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
              pickVaultPlusPdfAndImport(context, ref: ref);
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
              pickVaultPlusPhotoAndImport(context, ref: ref);
            },
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _AddDocTile(
            icon: Symbols.photo_camera,
            iconColor: ov.success,
            title: l10n.vaultPlusCaptureDocument,
            subtitle: l10n.vaultPlusCaptureDirectlyIntoRAMNeverSaved,
            onTap: () {
              Navigator.of(ctx).pop();
              captureVaultPlusRamPhotoAndImport(context, ref: ref);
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
    return Material(
      // Stitch 035: flat tile on the white sheet (surface = #F4F5F7),
      // no border/shadow; white icon chip below for contrast.
      color: ov.surface,
      borderRadius: BorderRadius.circular(OvRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(OvSpacing.gutterMd),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLowest,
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
        ),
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
            icon: Symbols.visibility,
            title: _t(context, 'Xem tài liệu', 'View document'),
            subtitle: _t(context, 'Mở tài liệu để xem', 'Open the document'),
            onTap: () {
              Navigator.of(ctx).pop();
              openVaultPlusDocumentViewer(context, doc: doc);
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
              unawaited(
                ref
                    .read(vaultPlusStateProvider.notifier)
                    .toggleFavoriteDocument(doc.id),
              );
              Navigator.of(ctx).pop();
            },
          ),
          _OvSheetRow(
            icon: Symbols.label,
            title: _t(context, 'Gắn nhãn', 'Labels'),
            subtitle: doc.labels.isEmpty
                ? null
                : doc.labels.map((l) => l.name).join(', '),
            showChevron: true,
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusLabelSheet(context, ref: ref, doc: doc);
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
                'Vault+',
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
          Padding(
            padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                openVaultPlusDocumentViewer(context, doc: doc);
              },
              style: OutlinedButton.styleFrom(
                side: BorderSide.none,
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Symbols.visibility, size: 18),
              label: Text(
                _t(
                  context,
                  'Xem tài liệu đã giải mã',
                  'View decrypted document',
                ),
              ),
            ),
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
  final l10n = context.l10n;
  String folderError() => localizeVaultPlusError(
    ref.read(vaultPlusStateProvider).lastError ?? 'safe_folder_sync_failed',
    l10n,
  );
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) => _CreateFolderSheetBody(
      existingName: existingName,
      // Returns an error message, or null on success. The sheet
      // stays open on failure instead of pretending the folder was
      // created/renamed on the server.
      onSubmit: (name) async {
        final notifier = ref.read(vaultPlusStateProvider.notifier);
        if (existingName != null) {
          if (name == existingName) return null;
          final ok = await notifier.renameFolder(existingName, name);
          return ok ? null : folderError();
        }
        final created = await notifier.createFolder(name);
        if (created == null) return folderError();
        if (moveDocId != null) {
          final ok = await notifier.moveDocumentToFolder(moveDocId, created);
          if (!ok) return folderError();
        }
        return null;
      },
    ),
  );
}

class _CreateFolderSheetBody extends StatefulWidget {
  const _CreateFolderSheetBody({this.existingName, required this.onSubmit});

  final String? existingName;

  /// Returns an error message, or null on success.
  final Future<String?> Function(String name) onSubmit;

  @override
  State<_CreateFolderSheetBody> createState() => _CreateFolderSheetBodyState();
}

class _CreateFolderSheetBodyState extends State<_CreateFolderSheetBody> {
  late final TextEditingController _ctrl;
  bool _saving = false;
  String? _error;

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
        if (_error != null) ...[
          const SizedBox(height: 6),
          Text(_error!, style: textTheme.bodySmall?.copyWith(color: ov.error)),
        ],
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
                onPressed: _saving
                    ? null
                    : () async {
                        final name = _ctrl.text.trim();
                        if (name.isEmpty) return;
                        setState(() {
                          _saving = true;
                          _error = null;
                        });
                        final error = await widget.onSubmit(name);
                        if (!mounted) return;
                        if (error == null) {
                          Navigator.of(this.context).pop();
                        } else {
                          setState(() {
                            _saving = false;
                            _error = error;
                          });
                        }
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
            onTap: () async {
              final ok = await ref
                  .read(vaultPlusStateProvider.notifier)
                  .deleteFolder(folderName);
              if (!ctx.mounted) return;
              if (ok) {
                Navigator.of(ctx).pop();
              } else {
                // Keep the sheet open: the folder still exists.
                final err =
                    ref.read(vaultPlusStateProvider).lastError ??
                    'safe_folder_sync_failed';
                ScaffoldMessenger.of(ctx)
                  ..clearSnackBars()
                  ..showSnackBar(
                    SnackBar(content: Text(localizeVaultPlusError(err, l10n))),
                  );
              }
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
          return null;
        }
        final created = await notifier.uploadEncryptedDocumentRemote(
          title: title,
          mimeType: 'text/plain',
          plainBytes: Uint8List.fromList(utf8.encode(body)),
          category: 'other',
          isQuickNote: true,
          noteContent: body,
        );
        if (created == null) {
          final err = ref.read(vaultPlusStateProvider).lastError;
          return err == null
              ? l10n.vaultPlusUnableToUploadEncryptedNote
              : localizeVaultPlusError(err, l10n);
        }
        return null;
      },
    ),
  );
}

class _QuickNoteSheetBody extends StatefulWidget {
  const _QuickNoteSheetBody({this.existingDoc, required this.onSave});

  final SafeDocumentItem? existingDoc;

  /// Returns an error message, or null on success.
  final Future<String?> Function(String title, String body) onSave;

  @override
  State<_QuickNoteSheetBody> createState() => _QuickNoteSheetBodyState();
}

class _QuickNoteSheetBodyState extends State<_QuickNoteSheetBody> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;
  bool _saving = false;
  String? _error;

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
        if (_error != null) ...[
          Text(_error!, style: textTheme.bodySmall?.copyWith(color: ov.error)),
          const SizedBox(height: OvSpacing.gutterSm),
        ],
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  final title = _titleCtrl.text.trim();
                  final body = _bodyCtrl.text.trim();
                  final fallbackTitle = context.l10n.vaultPlusVaultNote;
                  final navigator = Navigator.of(context);
                  if (!isEditDoc && title.isEmpty && body.isEmpty) return;
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  final error = await widget.onSave(
                    title.isEmpty ? fallbackTitle : title,
                    body,
                  );
                  if (!mounted) return;
                  if (error == null) {
                    navigator.pop();
                  } else {
                    setState(() {
                      _saving = false;
                      _error = error;
                    });
                  }
                },
          style: FilledButton.styleFrom(
            backgroundColor: ov.primaryContainer,
            foregroundColor: ov.onPrimary,
            shape: const StadiumBorder(),
          ),
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(context.l10n.vaultPlusSaveNote),
        ),
      ],
    );
  }
}

/// ---------------------------------------------------------------------------
/// Group 14 import flows (Stitch 035/038/039/040/041): real system pickers and
/// in-app camera, wired to the existing encrypted upload. Plain bytes live
/// only in RAM here; they are handed to
/// [VaultPlusNotifier.uploadEncryptedDocumentRemote] which encrypts locally
/// (OVSF/AES-256-GCM) before any upload. Nothing is fabricated: picker
/// cancellation is a no-op and every failure surfaces an honest error.
/// ---------------------------------------------------------------------------

/// RAM safety cap for a single import (bytes are held decrypted in memory).
const int _kMaxImportBytes = 25 * 1024 * 1024;

String _t(BuildContext context, String vi, String en) =>
    context.l10n.localeName.startsWith('vi') ? vi : en;

String _sizeLabel(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB'
    : '${(bytes / 1024).clamp(0.1, 9999).toStringAsFixed(1)} KB';

void _snack(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

String _mimeForName(String name, String? reported) {
  if (reported != null && reported.isNotEmpty) return reported;
  final lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
  if (lower.endsWith('.gif')) return 'image/gif';
  return 'image/jpeg';
}

/// Stitch 041: system SAF picker restricted to PDF, header-validated.
Future<void> pickVaultPlusPdfAndImport(
  BuildContext context, {
  required WidgetRef ref,
}) async {
  XFile? picked;
  try {
    picked = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'PDF',
          extensions: ['pdf'],
          mimeTypes: ['application/pdf'],
        ),
      ],
    );
  } catch (e) {
    if (context.mounted) {
      _snack(
        context,
        _t(
          context,
          'Không mở được trình chọn tệp: $e',
          'Could not open the file picker: $e',
        ),
      );
    }
    return;
  }
  if (picked == null || !context.mounted) return; // user cancelled
  final Uint8List bytes;
  try {
    bytes = await picked.readAsBytes();
  } catch (e) {
    if (context.mounted) {
      _snack(
        context,
        _t(
          context,
          'Không đọc được tệp đã chọn: $e',
          'Could not read the selected file: $e',
        ),
      );
    }
    return;
  }
  if (!context.mounted) return;
  final isPdf =
      bytes.length > 4 &&
      bytes[0] == 0x25 && // %
      bytes[1] == 0x50 && // P
      bytes[2] == 0x44 && // D
      bytes[3] == 0x46; // F
  if (!isPdf) {
    _snack(
      context,
      _t(
        context,
        'Tệp đã chọn không phải PDF hợp lệ.',
        'The selected file is not a valid PDF.',
      ),
    );
    return;
  }
  await _showImportConfirmSheet(
    context,
    ref,
    title: picked.name,
    mimeType: 'application/pdf',
    bytes: bytes,
  );
}

/// Stitch 040: system photo picker (no broad gallery permission needed).
Future<void> pickVaultPlusPhotoAndImport(
  BuildContext context, {
  required WidgetRef ref,
}) async {
  final picked = await _pickGalleryImage(context);
  if (picked == null || !context.mounted) return;
  await _showImportConfirmSheet(
    context,
    ref,
    title: picked.$1,
    mimeType: picked.$2,
    bytes: picked.$3,
  );
}

Future<(String, String, Uint8List)?> _pickGalleryImage(
  BuildContext context,
) async {
  try {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return null; // user cancelled
    final bytes = await file.readAsBytes();
    return (file.name, _mimeForName(file.name, file.mimeType), bytes);
  } catch (e) {
    if (context.mounted) {
      _snack(
        context,
        _t(
          context,
          'Không mở được thư viện ảnh: $e',
          'Could not open the photo library: $e',
        ),
      );
    }
    return null;
  }
}

/// Stitch 038 + 039: in-app camera; the capture is previewed from RAM and
/// only uploaded after the user confirms. It is never saved to the gallery.
Future<void> captureVaultPlusRamPhotoAndImport(
  BuildContext context, {
  required WidgetRef ref,
}) async {
  final bytes = await Navigator.of(context).push<Uint8List>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const _RamCameraPage(),
    ),
  );
  if (bytes == null || !context.mounted) return; // user backed out
  final now = DateTime.now();
  final stamp =
      '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}'
      '_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
  await _showImportConfirmSheet(
    context,
    ref,
    title: 'IMG_$stamp.jpg',
    mimeType: 'image/jpeg',
    bytes: bytes,
  );
}

/// Preview + title + encrypted upload. Stays open with the real error on
/// failure so the user can retry; plain bytes are wiped when the sheet ends.
Future<void> _showImportConfirmSheet(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String mimeType,
  required Uint8List bytes,
}) async {
  if (bytes.isEmpty) {
    _snack(
      context,
      _t(
        context,
        'Tệp trống, không thể nhập.',
        'The file is empty and cannot be imported.',
      ),
    );
    return;
  }
  if (bytes.length > _kMaxImportBytes) {
    _snack(
      context,
      _t(
        context,
        'Tệp ${_sizeLabel(bytes.length)} vượt giới hạn nhập ${_sizeLabel(_kMaxImportBytes)}.',
        'This ${_sizeLabel(bytes.length)} file exceeds the ${_sizeLabel(_kMaxImportBytes)} import limit.',
      ),
    );
    bytes.fillRange(0, bytes.length, 0);
    return;
  }
  final safe = ref.read(vaultPlusStateProvider);
  try {
    await showItemGlassSheet<void>(
      context: context,
      builder: (ctx) => _ImportConfirmBody(
        title: title,
        mimeType: mimeType,
        bytes: bytes,
        folders: safe.folders,
        labels: safe.labels,
        initialFolder: safe.selectedFolder,
        onUpload:
            (editedTitle, folder, labels, pendingFolder, pendingLabels) async {
              final l10n = context.l10n;
              final folderErrorText = _t(
                context,
                'Không tạo được thư mục.',
                'Could not create the folder.',
              );
              final labelErrorText = _t(
                context,
                'Không tạo được nhãn.',
                'Could not create the label.',
              );
              final notifier = ref.read(vaultPlusStateProvider.notifier);
              final state = ref.read(vaultPlusStateProvider);
              final existingFolders = {
                for (final f in state.folders) f.trim().toLowerCase(),
              };
              final existingLabels = {for (final l in state.labels) l.key};
              String? createdFolder;
              final createdLabels = <SafeLabel>[];
              Future<void> rollback() async {
                for (final label in createdLabels) {
                  await notifier.deleteLabel(label.name);
                }
                if (createdFolder != null) {
                  await notifier.deleteFolder(createdFolder);
                }
              }

              var targetFolder = folder;
              if (pendingFolder != null &&
                  !existingFolders.contains(
                    pendingFolder.trim().toLowerCase(),
                  )) {
                final created = await notifier.createFolder(pendingFolder);
                if (created == null) {
                  final err = ref.read(vaultPlusStateProvider).lastError;
                  return err == null
                      ? folderErrorText
                      : localizeVaultPlusError(err, l10n);
                }
                createdFolder = created;
                targetFolder = created;
              }
              for (final label in pendingLabels) {
                if (existingLabels.contains(label.key)) continue;
                final created = await notifier.createLabel(
                  label.name,
                  label.colorValue,
                );
                if (created == null) {
                  await rollback();
                  final err = ref.read(vaultPlusStateProvider).lastError;
                  return err == null
                      ? labelErrorText
                      : localizeVaultPlusError(err, l10n);
                }
                createdLabels.add(created);
              }
              final created = await notifier.uploadEncryptedDocumentRemote(
                title: editedTitle,
                mimeType: mimeType,
                plainBytes: bytes,
                folderId: targetFolder,
                folderIdSet: true,
                labels: labels,
              );
              if (created != null) return null;
              // Failed save: remove anything created just for this upload
              // so no empty folder/label is left behind.
              await rollback();
              if (!context.mounted) return '';
              final err = ref.read(vaultPlusStateProvider).lastError;
              if (err == null || err.isEmpty) {
                return _t(
                  context,
                  'Không lưu được tài liệu. Thử lại nhé.',
                  'Could not save the document. Please try again.',
                );
              }
              if (err == 'safe_locked') {
                return _t(
                  context,
                  'Vault+ đang khóa. Hãy mở khóa rồi thử lại.',
                  'Vault+ is locked. Unlock it and try again.',
                );
              }
              return localizeVaultPlusError(err, context.l10n);
            },
      ),
    );
  } finally {
    bytes.fillRange(0, bytes.length, 0);
  }
}

class _ImportConfirmBody extends StatefulWidget {
  const _ImportConfirmBody({
    required this.title,
    required this.mimeType,
    required this.bytes,
    required this.folders,
    required this.labels,
    required this.initialFolder,
    required this.onUpload,
  });

  final String title;
  final String mimeType;
  final Uint8List bytes;
  final List<String> folders;
  final List<SafeLabel> labels;
  final String? initialFolder;

  /// Returns an error message, or null on success. [pendingFolder]
  /// and [pendingLabels] are created only when saving, so cancelling
  /// the preview creates nothing.
  final Future<String?> Function(
    String title,
    String? folder,
    List<SafeLabel> labels,
    String? pendingFolder,
    List<SafeLabel> pendingLabels,
  )
  onUpload;

  @override
  State<_ImportConfirmBody> createState() => _ImportConfirmBodyState();
}

class _ImportConfirmBodyState extends State<_ImportConfirmBody> {
  late final TextEditingController _titleCtrl;
  bool _uploading = false;
  String? _error;
  String? _folder;
  String? _pendingFolder;
  List<SafeLabel> _selectedLabels = const [];
  List<SafeLabel> _pendingLabels = const [];

  bool get _isImage => widget.mimeType.startsWith('image/');

  String get _typeLabel => switch (widget.mimeType) {
    'application/pdf' => 'PDF',
    'image/jpeg' => _t(context, 'Ảnh JPG', 'JPG photo'),
    'image/png' => _t(context, 'Ảnh PNG', 'PNG photo'),
    _ => widget.mimeType.split('/').last.toUpperCase(),
  };

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.title);
    _folder = widget.initialFolder;
  }

  Future<void> _pickFolder() async {
    final picked = await showItemGlassSheet<String>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _t(ctx, 'Chọn thư mục', 'Choose folder'),
            style: Theme.of(ctx).textTheme.titleLarge,
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  dense: true,
                  leading: const Icon(Symbols.folder_off),
                  title: Text(_t(ctx, 'Không thư mục', 'No folder')),
                  trailing: _folder == null
                      ? Icon(Symbols.check, color: ctx.ov.primary)
                      : null,
                  onTap: () => Navigator.of(ctx).pop('__none__'),
                ),
                for (final folder in widget.folders)
                  ListTile(
                    dense: true,
                    leading: const Icon(Symbols.folder),
                    title: Text(
                      folder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: _folder == folder
                        ? Icon(Symbols.check, color: ctx.ov.primary)
                        : null,
                    onTap: () => Navigator.of(ctx).pop(folder),
                  ),
              ],
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop('__new__'),
            icon: const Icon(Symbols.add),
            label: Text(_t(ctx, 'Tạo thư mục mới', 'Create new folder')),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == '__none__') {
      setState(() {
        _folder = null;
        _pendingFolder = null;
      });
      return;
    }
    if (picked != '__new__') {
      setState(() {
        _folder = picked;
        _pendingFolder = null;
      });
      return;
    }
    String? name;
    await showItemGlassSheet<void>(
      context: context,
      builder: (ctx) => _CreateFolderSheetBody(
        onSubmit: (value) async {
          name = value;
          return null;
        },
      ),
    );
    if (name == null || name!.isEmpty || !mounted) return;
    setState(() {
      _folder = name;
      _pendingFolder = name;
    });
  }

  Future<SafeLabel?> _createLabelSheet() {
    final nameCtrl = TextEditingController();
    var color = safeLabelPalette.first;
    return showItemGlassSheet<SafeLabel>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _t(ctx, 'Tạo nhãn', 'Create label'),
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            _OvFlatField(
              label: _t(ctx, 'Tên nhãn', 'Label name'),
              controller: nameCtrl,
              icon: Symbols.label,
              autofocus: true,
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            Wrap(
              spacing: OvSpacing.gutterSm,
              runSpacing: OvSpacing.gutterSm,
              children: [
                for (final c in safeLabelPalette)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setLocal(() => color = c),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: color == c
                            ? Border.all(
                                color: Theme.of(ctx).colorScheme.onSurface,
                                width: 2.5,
                              )
                            : null,
                      ),
                      child: color == c
                          ? const Icon(
                              Symbols.check,
                              size: 18,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                Navigator.of(ctx).pop(SafeLabel(name: name, colorValue: color));
              },
              child: Text(_t(ctx, 'Tạo nhãn', 'Create label')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickLabels() async {
    var selected = [..._selectedLabels];
    var pending = [..._pendingLabels];
    final result = await showItemGlassSheet<(List<SafeLabel>, List<SafeLabel>)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final all = [...widget.labels, ...pending];
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _t(ctx, 'Chọn nhãn', 'Choose labels'),
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              if (all.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: OvSpacing.gutterMd,
                  ),
                  child: Text(
                    _t(ctx, 'Chưa có nhãn nào.', 'No labels yet.'),
                    style: Theme.of(ctx).textTheme.bodySmall
                        ?.copyWith(color: ctx.ov.onSurfaceVariant),
                  ),
                ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final label in all)
                      ListTile(
                        dense: true,
                        leading: _labelDot(label),
                        title: Text(
                          label.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Icon(
                          selected.any((l) => l.key == label.key)
                              ? Symbols.check_circle
                              : Symbols.circle,
                          color: selected.any((l) => l.key == label.key)
                              ? ctx.ov.primary
                              : ctx.ov.onSurfaceVariant,
                        ),
                        onTap: () => setLocal(() {
                          if (selected.any((l) => l.key == label.key)) {
                            selected = selected
                                .where((l) => l.key != label.key)
                                .toList();
                          } else {
                            selected = [...selected, label];
                          }
                        }),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              OutlinedButton.icon(
                onPressed: () async {
                  final created = await _createLabelSheet();
                  if (created == null || !ctx.mounted) return;
                  setLocal(() {
                    if (!all.any((l) => l.key == created.key)) {
                      pending = [...pending, created];
                    }
                    if (!selected.any((l) => l.key == created.key)) {
                      selected = [...selected, created];
                    }
                  });
                },
                style: OutlinedButton.styleFrom(
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Symbols.add),
                label: Text(_t(ctx, 'Tạo nhãn mới', 'Create new label')),
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop((selected, pending)),
                child: Text(_t(ctx, 'Xong', 'Done')),
              ),
            ],
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _selectedLabels = result.$1;
      _pendingLabels = result.$2;
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty || _uploading) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    final error = await widget.onUpload(
      title,
      _folder,
      _selectedLabels,
      _pendingFolder,
      _pendingLabels,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      _snack(context, _t(context, 'Đã lưu vào Vault+.', 'Saved to Vault+.'));
    } else {
      setState(() {
        _uploading = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      child: Column(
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
                      _t(context, 'Xem trước', 'Preview'),
                      style: textTheme.titleLarge,
                    ),
                    Text(
                      '${_sizeLabel(widget.bytes.length)} · $_typeLabel',
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _uploading
                    ? null
                    : () => Navigator.of(context).pop(),
                icon: const Icon(Symbols.close),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          ClipRRect(
            borderRadius: BorderRadius.circular(OvRadius.lg),
            child: _isImage
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: Image.memory(
                      widget.bytes,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => _previewFallback(),
                    ),
                  )
                : _previewFallback(),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          _OvFlatField(
            label: context.l10n.vaultPlusDocumentTitle,
            controller: _titleCtrl,
            icon: Symbols.edit,
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _OvSheetRow(
            icon: Symbols.folder,
            iconColor: ov.warning,
            title: _t(context, 'Thư mục', 'Folder'),
            subtitle: _folder ?? _t(context, 'Không thư mục', 'No folder'),
            showChevron: true,
            onTap: _uploading ? () {} : _pickFolder,
          ),
          _OvSheetRow(
            icon: Symbols.label,
            title: _t(context, 'Nhãn', 'Labels'),
            subtitle: _selectedLabels.isEmpty
                ? _t(context, 'Chưa chọn nhãn', 'No labels selected')
                : _selectedLabels.map((l) => l.name).join(', '),
            showChevron: true,
            onTap: _uploading ? () {} : _pickLabels,
          ),
          if (_error != null) ...[
            const SizedBox(height: OvSpacing.gutterSm),
            Text(
              _error!,
              style: textTheme.bodySmall?.copyWith(color: ov.error),
            ),
          ],
          const SizedBox(height: OvSpacing.gutterMd),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _uploading
                      ? null
                      : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: ov.surface,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: Text(
                    context.l10n.vaultCancel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _uploading ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: ov.primaryContainer,
                    foregroundColor: ov.onPrimary,
                    shape: const StadiumBorder(),
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: _uploading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Symbols.save, size: 18),
                  label: Text(
                    _uploading
                        ? _t(context, 'Đang lưu…', 'Saving…')
                        : _t(context, 'Lưu vào Vault+', 'Save to Vault+'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _previewFallback() {
    final ov = context.ov;
    return Container(
      height: 160,
      color: ov.surface,
      child: Center(
        child: Icon(
          widget.mimeType == 'application/pdf'
              ? Symbols.picture_as_pdf
              : Symbols.description,
          size: 56,
          color: widget.mimeType == 'application/pdf' ? ov.error : ov.primary,
        ),
      ),
    );
  }
}

/// Stitch 038 (camera) + 039 (RAM preview). Returns the captured JPEG bytes,
/// or null if the user backs out. The camera plugin's temporary cache file
/// is deleted immediately after its bytes are read into RAM; nothing is
/// written to the photo gallery.
class _RamCameraPage extends StatefulWidget {
  const _RamCameraPage();

  @override
  State<_RamCameraPage> createState() => _RamCameraPageState();
}

class _RamCameraPageState extends State<_RamCameraPage>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  CameraController? _controller;
  int _cameraIndex = 0;
  bool _ready = false;
  bool _busy = false;
  bool _flashOn = false;
  double _zoom = 1;
  String? _error;
  Uint8List? _shot;
  // Document scan: auto-detected corners (normalised, TL/TR/BR/BL)
  // the user can drag, plus the perspective-warped result.
  List<Offset>? _corners;
  double _shotAspect = 3 / 4;
  bool _detecting = false;
  bool _warping = false;
  Uint8List? _warped;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      controller.dispose();
      _controller = null;
      _ready = false;
    } else if (state == AppLifecycleState.resumed && _shot == null) {
      // With a RAM preview up, restart lazily on Retake instead, so the
      // preview is not torn down by a permission/settings round-trip.
      _startCamera(_cameraIndex);
    }
  }

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
      return;
    }
    if (_cameras.isEmpty) {
      if (mounted) {
        setState(
          () => _error = _t(
            context,
            'Thiết bị không có camera khả dụng.',
            'No camera is available on this device.',
          ),
        );
      }
      return;
    }
    // Prefer the rear camera for document capture.
    final rear = _cameras.indexWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
    );
    await _startCamera(rear >= 0 ? rear : 0);
  }

  Future<void> _startCamera(int index) async {
    final previous = _controller;
    _controller = null;
    if (mounted) {
      setState(() {
        _ready = false;
        _error = null;
        _cameraIndex = index;
      });
    }
    await previous?.dispose();
    final controller = CameraController(
      _cameras[index],
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setFlashMode(_flashOn ? FlashMode.torch : FlashMode.off);
      _zoom = 1;
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _error =
            e.code.contains('CameraAccessDenied') ||
                e.code.contains('Permission')
            ? _t(
                context,
                'Quyền camera bị từ chối. Hãy cấp quyền Camera cho OpenVault trong Cài đặt rồi thử lại.',
                'Camera permission was denied. Grant Camera permission to OpenVault in Settings and try again.',
              )
            : (e.description ?? e.code);
      });
      return;
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
      return;
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !_ready || _busy) return;
    setState(() => _busy = true);
    try {
      final shot = await controller.takePicture();
      final bytes = await shot.readAsBytes();
      // Remove the plugin's temporary cache file at once; from here the
      // photo exists only as bytes in RAM and is never added to the gallery.
      try {
        await File(shot.path).delete();
      } catch (_) {
        // Best effort: a leftover cache file is still outside the gallery.
      }
      if (!mounted) return;
      setState(() {
        _shot = bytes;
        _corners = null;
        _warped = null;
        _detecting = true;
      });
      final detected = await compute(detectDocumentCorners, bytes);
      if (mounted && identical(_shot, bytes)) {
        setState(() {
          _corners = [
            for (var i = 0; i < 4; i++)
              Offset(detected.corners[2 * i], detected.corners[2 * i + 1]),
          ];
          _shotAspect = detected.aspectRatio;
          _detecting = false;
        });
      }
    } on CameraException catch (e) {
      if (mounted) {
        _snack(context, e.description ?? e.code);
      }
    } catch (e) {
      if (mounted) _snack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    final next = !_flashOn;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _flashOn = next);
    } on CameraException catch (e) {
      if (mounted) _snack(context, e.description ?? e.code);
    }
  }

  Future<void> _retake() async {
    _shot?.fillRange(0, _shot!.length, 0);
    _warped?.fillRange(0, _warped!.length, 0);
    setState(() {
      _shot = null;
      _corners = null;
      _warped = null;
      _detecting = false;
      _warping = false;
    });
    // The controller may have been disposed while the preview was up
    // (app backgrounded / permission round-trip): restart it instead of
    // leaving a dead spinner with no way to shoot again.
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      if (_cameras.isEmpty) {
        await _initCamera();
      } else {
        await _startCamera(_cameraIndex);
      }
    }
  }

  Future<void> _warpShot() async {
    final shot = _shot;
    final corners = _corners;
    if (shot == null || corners == null || _warping) return;
    setState(() => _warping = true);
    final warped = await compute(warpDocumentToRectangle, (
      shot,
      [
        for (final c in corners) ...[c.dx, c.dy],
      ],
    ));
    if (!mounted) return;
    setState(() => _warping = false);
    if (warped == null) {
      _snack(
        context,
        _t(
          context,
          'Chưa nắn được theo 4 góc này. Kéo lại góc hoặc dùng ảnh gốc nhé.',
          'Could not straighten with these corners. Adjust them or use the original photo.',
        ),
      );
      return;
    }
    setState(() => _warped = warped);
  }

  void _dragCorner(int index, Offset delta, Size displaySize) {
    final corners = _corners;
    if (corners == null || displaySize.width <= 0 || displaySize.height <= 0) {
      return;
    }
    final next = [...corners];
    final c = next[index];
    next[index] = Offset(
      (c.dx + delta.dx / displaySize.width).clamp(0.01, 0.99),
      (c.dy + delta.dy / displaySize.height).clamp(0.01, 0.99),
    );
    setState(() => _corners = next);
  }

  Future<void> _toggleZoom() async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    try {
      final maxZoom = await controller.getMaxZoomLevel();
      final next = _zoom >= 2 || maxZoom < 2 ? 1.0 : 2.0;
      await controller.setZoomLevel(next > maxZoom ? maxZoom : next);
      if (mounted) setState(() => _zoom = next);
    } on CameraException catch (e) {
      if (mounted) _snack(context, e.description ?? e.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shot = _shot;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Black camera surface: white status icons while capturing;
      // popping back restores the light-surface dark icons.
      value: ovDarkSurfaceOverlayStyle,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: shot != null ? _buildPreview(shot) : _buildCamera(),
        ),
      ),
    );
  }

  Widget _topBar({required String pill, bool showFlash = false}) {
    final ov = context.ov;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Symbols.close, color: Colors.white),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: ov.success.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(OvRadius.full),
              ),
              child: Text(
                pill,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
          if (showFlash)
            IconButton(
              onPressed: _ready ? _toggleFlash : null,
              icon: Icon(
                _flashOn ? Symbols.flash_on : Symbols.flash_off,
                color: Colors.white,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCamera() {
    final ov = context.ov;
    final controller = _controller;
    return Column(
      children: [
        _topBar(
          pill: context.l10n.vaultPlusNoDiskWriteRAMOnly,
          showFlash: true,
        ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_ready && controller != null)
                Center(child: CameraPreview(controller))
              else
                Center(
                  child: _error != null
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Symbols.photo_camera,
                                size: 48,
                                color: Colors.white54,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: () {
                                  setState(() => _error = null);
                                  _initCamera();
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: ov.primaryContainer,
                                  foregroundColor: ov.onPrimary,
                                  shape: const StadiumBorder(),
                                ),
                                child: Text(
                                  _t(context, 'Thử lại', 'Try again'),
                                ),
                              ),
                            ],
                          ),
                        )
                      : const CircularProgressIndicator(color: Colors.white),
                ),
              if (_ready)
                IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 16, 28, 44),
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 3 / 4,
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Colors.white70,
                              width: 1.5,
                            ),
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 24,
                right: 24,
                bottom: 12,
                child: Text(
                  _t(
                    context,
                    'Đưa tài liệu vào khung — chụp xong app tự nhận diện góc',
                    'Frame the document — corners are detected after capture',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(
                width: 48,
                child: Center(
                  child: InkWell(
                    onTap: _ready ? _toggleZoom : null,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Text(
                        '${_zoom.toStringAsFixed(0)}x',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: _ready && !_busy ? _capture : null,
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 4),
                  ),
                  child: Center(
                    child: _busy
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Container(
                            width: 56,
                            height: 56,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ),
              IconButton(
                onPressed: _cameras.length > 1 && !_busy
                    ? () => _startCamera((_cameraIndex + 1) % _cameras.length)
                    : null,
                icon: const Icon(Symbols.flip_camera_ios, color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPreview(Uint8List shot) {
    final ov = context.ov;
    final warped = _warped;
    final corners = _corners;
    final adjusting = warped == null;
    return Column(
      children: [
        _topBar(
          pill: _detecting
              ? _t(context, 'Đang nhận diện tài liệu…', 'Detecting document…')
              : warped != null
              ? '${_t(context, 'Đã cắt & nắn thẳng', 'Cropped & straightened')} · ${_sizeLabel(warped.length)}'
              : _t(
                  context,
                  'Kéo 4 góc cho khớp tài liệu',
                  'Drag the 4 corners to fit the document',
                ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _detecting || corners == null
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(OvRadius.lg),
                        child: Image.memory(shot, fit: BoxFit.contain),
                      ),
                      const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                    ],
                  )
                : warped != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(OvRadius.lg),
                    child: Image.memory(warped, fit: BoxFit.contain),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final maxW = constraints.maxWidth;
                      final maxH = constraints.maxHeight;
                      var displayW = maxW;
                      var displayH = displayW / _shotAspect;
                      if (displayH > maxH) {
                        displayH = maxH;
                        displayW = displayH * _shotAspect;
                      }
                      final displaySize = Size(displayW, displayH);
                      return Center(
                        child: SizedBox(
                          width: displayW,
                          height: displayH,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.lg,
                                  ),
                                  child: Image.memory(shot, fit: BoxFit.fill),
                                ),
                              ),
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    painter: _DocumentQuadPainter(
                                      corners: corners,
                                      color: ov.primaryContainer,
                                    ),
                                  ),
                                ),
                              ),
                              for (var i = 0; i < corners.length; i++)
                                Positioned(
                                  left: corners[i].dx * displayW - 22,
                                  top: corners[i].dy * displayH - 22,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onPanUpdate: (details) => _dragCorner(
                                      i,
                                      details.delta,
                                      displaySize,
                                    ),
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      alignment: Alignment.center,
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white,
                                          border: Border.all(
                                            color: ov.primaryContainer,
                                            width: 3,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Row(
            children: [
              Icon(Symbols.verified_user, size: 16, color: ov.success),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _t(
                    context,
                    'Không lưu vào Thư viện ảnh',
                    'Not saved to the photo gallery',
                  ),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _warping ? null : _retake,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: Text(
                    _t(context, 'Chụp lại', 'Retake'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: _detecting || _warping
                      ? null
                      : adjusting
                      ? () => Navigator.of(context).pop(shot)
                      : () => setState(() => _warped = null),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: Text(
                    adjusting
                        ? _t(context, 'Ảnh gốc', 'Original')
                        : _t(context, 'Chỉnh góc', 'Adjust'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _detecting || _warping
                      ? null
                      : adjusting
                      ? _warpShot
                      : () => Navigator.of(context).pop(warped),
                  style: FilledButton.styleFrom(
                    backgroundColor: ov.primaryContainer,
                    foregroundColor: ov.onPrimary,
                    shape: const StadiumBorder(),
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: _warping
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          adjusting
                              ? _t(
                                  context,
                                  'Cắt & nắn thẳng',
                                  'Crop & straighten',
                                )
                              : _t(context, 'Dùng ảnh này', 'Use this photo'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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

/// Outline of the detected document quad over the RAM preview.
class _DocumentQuadPainter extends CustomPainter {
  const _DocumentQuadPainter({required this.corners, required this.color});

  final List<Offset> corners;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (corners.length != 4) return;
    final path = Path()
      ..moveTo(corners[0].dx * size.width, corners[0].dy * size.height);
    for (var i = 1; i < 4; i++) {
      path.lineTo(corners[i].dx * size.width, corners[i].dy * size.height);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.16)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_DocumentQuadPainter oldDelegate) =>
      oldDelegate.corners != corners || oldDelegate.color != color;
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
            color: ov.surface,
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

/// ---------------------------------------------------------------------------
/// Vault+ labels: user-created only. The filter row shows exactly
/// these labels; assignments live in encrypted document metadata,
/// definitions + order sync encrypted. Deleting a label removes
/// assignments, never documents.
/// ---------------------------------------------------------------------------

Widget _labelDot(SafeLabel label, {double size = 12}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    color: Color(label.colorValue),
    shape: BoxShape.circle,
  ),
);

Future<(String, int)?> _showLabelEditDialog(
  BuildContext context, {
  SafeLabel? existing,
}) {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  var color = existing?.colorValue ?? safeLabelPalette.first;
  return showDialog<(String, int)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(
          existing == null
              ? _t(ctx, 'Tạo nhãn', 'Create label')
              : _t(ctx, 'Sửa nhãn', 'Edit label'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              maxLength: 40,
              decoration: InputDecoration(
                hintText: _t(ctx, 'Tên nhãn', 'Label name'),
                counterText: '',
              ),
              onSubmitted: (v) {
                if (v.trim().isNotEmpty) {
                  Navigator.of(ctx).pop((v.trim(), color));
                }
              },
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            Wrap(
              spacing: OvSpacing.gutterSm,
              runSpacing: OvSpacing.gutterSm,
              children: [
                for (final c in safeLabelPalette)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setLocal(() => color = c),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: color == c
                            ? Border.all(
                                color: Theme.of(ctx).colorScheme.onSurface,
                                width: 2.5,
                              )
                            : null,
                      ),
                      child: color == c
                          ? const Icon(
                              Symbols.check,
                              size: 18,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(_t(ctx, 'Huỷ', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              Navigator.of(ctx).pop((name, color));
            },
            child: Text(
              existing == null
                  ? _t(ctx, 'Tạo', 'Create')
                  : _t(ctx, 'Lưu', 'Save'),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<bool> _confirmDeleteLabel(BuildContext context, SafeLabel label) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(_t(ctx, 'Xoá nhãn?', 'Delete label?')),
      content: Text(
        _t(
          ctx,
          'Nhãn "${label.name}" sẽ bị gỡ khỏi mọi tài liệu. Tài liệu không bị xoá.',
          'Label "${label.name}" will be removed from all documents. Documents are not deleted.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(_t(ctx, 'Huỷ', 'Cancel')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(_t(ctx, 'Xoá', 'Delete')),
        ),
      ],
    ),
  );
  return ok == true;
}

void _labelErrorSnack(BuildContext context, WidgetRef ref) {
  final err = ref.read(vaultPlusStateProvider).lastError;
  _snack(
    context,
    localizeVaultPlusError(err ?? 'safe_label_sync_failed', context.l10n),
  );
}

/// "Gắn nhãn" picker for one document: multi-select existing labels,
/// create a new one (created + assigned), edit/delete via long-press
/// or the trailing button. Same flow from list/grid and viewer.
Future<void> showVaultPlusLabelSheet(
  BuildContext context, {
  required WidgetRef ref,
  required SafeDocumentItem doc,
}) {
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final ov = ctx.ov;
        final textTheme = Theme.of(ctx).textTheme;
        final safe = ref.watch(vaultPlusStateProvider);
        final current = safe.documents.where((d) => d.id == doc.id).firstOrNull;
        final assignedKeys = {
          for (final l in current?.labels ?? doc.labels) l.key,
        };
        final notifier = ref.read(vaultPlusStateProvider.notifier);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Symbols.label, color: ov.primary),
                const SizedBox(width: OvSpacing.gutterMd),
                Expanded(
                  child: Text(
                    _t(ctx, 'Gắn nhãn', 'Labels'),
                    style: textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Symbols.close),
                ),
              ],
            ),
            if (safe.labels.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: OvSpacing.gutterMd,
                ),
                child: Text(
                  _t(
                    ctx,
                    'Chưa có nhãn nào. Tạo nhãn đầu tiên để lọc tài liệu nhanh hơn.',
                    'No labels yet. Create your first label to filter documents faster.',
                  ),
                  style: textTheme.bodySmall?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final label in safe.labels)
                    ListTile(
                      dense: true,
                      leading: _labelDot(label),
                      title: Text(
                        label.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: _t(ctx, 'Sửa nhãn', 'Edit label'),
                            icon: const Icon(Symbols.edit, size: 18),
                            onPressed: () async {
                              final edited = await _showLabelEditDialog(
                                ctx,
                                existing: label,
                              );
                              if (edited == null || !ctx.mounted) return;
                              final ok = await notifier.renameLabel(
                                label.name,
                                edited.$1,
                                edited.$2,
                              );
                              if (!ok && ctx.mounted) {
                                _labelErrorSnack(ctx, ref);
                              }
                            },
                          ),
                          Icon(
                            assignedKeys.contains(label.key)
                                ? Symbols.check_circle
                                : Symbols.circle,
                            color: assignedKeys.contains(label.key)
                                ? ov.primary
                                : ov.onSurfaceVariant,
                          ),
                        ],
                      ),
                      onTap: () async {
                        final ok = await notifier.toggleDocumentLabel(
                          doc.id,
                          label,
                        );
                        if (!ok && ctx.mounted) _labelErrorSnack(ctx, ref);
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            FilledButton.icon(
              onPressed: () async {
                final created = await _showLabelEditDialog(ctx);
                if (created == null || !ctx.mounted) return;
                final label = await notifier.createLabel(
                  created.$1,
                  created.$2,
                );
                if (label == null) {
                  if (ctx.mounted) _labelErrorSnack(ctx, ref);
                  return;
                }
                final ok = await notifier.toggleDocumentLabel(doc.id, label);
                if (!ok && ctx.mounted) _labelErrorSnack(ctx, ref);
              },
              icon: const Icon(Symbols.add),
              label: Text(_t(ctx, 'Tạo nhãn', 'Create label')),
            ),
          ],
        );
      },
    ),
  );
}

/// Manage the label row itself: drag to reorder, rename/recolour,
/// delete (with confirmation), create. Opened by long-pressing the
/// label filter row or its edit affordance.
Future<void> showVaultPlusManageLabelsSheet(
  BuildContext context, {
  required WidgetRef ref,
}) {
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final ov = ctx.ov;
        final textTheme = Theme.of(ctx).textTheme;
        final safe = ref.watch(vaultPlusStateProvider);
        final notifier = ref.read(vaultPlusStateProvider.notifier);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Symbols.label, color: ov.primary),
                const SizedBox(width: OvSpacing.gutterMd),
                Expanded(
                  child: Text(
                    _t(ctx, 'Tuỳ biến nhãn', 'Customise labels'),
                    style: textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Symbols.close),
                ),
              ],
            ),
            if (safe.labels.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: OvSpacing.gutterMd,
                ),
                child: Text(
                  _t(ctx, 'Chưa có nhãn nào.', 'No labels yet.'),
                  style: textTheme.bodySmall?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                ),
              )
            else
              Flexible(
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  buildDefaultDragHandles: false,
                  itemCount: safe.labels.length,
                  onReorder: (oldIndex, newIndex) async {
                    final ordered = [...safe.labels];
                    if (newIndex > oldIndex) newIndex -= 1;
                    ordered.insert(newIndex, ordered.removeAt(oldIndex));
                    final ok = await notifier.reorderLabels(ordered);
                    if (!ok && ctx.mounted) _labelErrorSnack(ctx, ref);
                  },
                  itemBuilder: (ctx, i) {
                    final label = safe.labels[i];
                    return ListTile(
                      key: ValueKey('label-${label.key}'),
                      dense: true,
                      leading: _labelDot(label),
                      title: Text(
                        label.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: _t(ctx, 'Sửa nhãn', 'Edit label'),
                            icon: const Icon(Symbols.edit, size: 18),
                            onPressed: () async {
                              final edited = await _showLabelEditDialog(
                                ctx,
                                existing: label,
                              );
                              if (edited == null || !ctx.mounted) return;
                              final ok = await notifier.renameLabel(
                                label.name,
                                edited.$1,
                                edited.$2,
                              );
                              if (!ok && ctx.mounted) {
                                _labelErrorSnack(ctx, ref);
                              }
                            },
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: _t(ctx, 'Xoá nhãn', 'Delete label'),
                            icon: Icon(
                              Symbols.delete_outline,
                              size: 18,
                              color: ov.error,
                            ),
                            onPressed: () async {
                              if (!await _confirmDeleteLabel(ctx, label)) {
                                return;
                              }
                              if (!ctx.mounted) return;
                              final ok = await notifier.deleteLabel(label.name);
                              if (!ok && ctx.mounted) {
                                _labelErrorSnack(ctx, ref);
                              }
                            },
                          ),
                          ReorderableDragStartListener(
                            index: i,
                            child: Icon(
                              Symbols.drag_handle,
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: OvSpacing.gutterSm),
            FilledButton.icon(
              onPressed: () async {
                final created = await _showLabelEditDialog(ctx);
                if (created == null || !ctx.mounted) return;
                final label = await notifier.createLabel(
                  created.$1,
                  created.$2,
                );
                if (label == null && ctx.mounted) {
                  _labelErrorSnack(ctx, ref);
                }
              },
              icon: const Icon(Symbols.add),
              label: Text(_t(ctx, 'Tạo nhãn', 'Create label')),
            ),
          ],
        );
      },
    ),
  );
}

/// Create-label entry used by the filter row "+" affordance.
Future<void> showVaultPlusCreateLabelDialog(
  BuildContext context, {
  required WidgetRef ref,
}) async {
  final created = await _showLabelEditDialog(context);
  if (created == null || !context.mounted) return;
  final label = await ref
      .read(vaultPlusStateProvider.notifier)
      .createLabel(created.$1, created.$2);
  if (label == null && context.mounted) _labelErrorSnack(context, ref);
}
