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
import '../items/item_shared_widgets.dart';

String localizeVaultPlusError(String code, bool isVi) => switch (code) {
      'passphrase_too_short' => isVi
          ? 'Mật khẩu phải có ít nhất 8 ký tự'
          : 'Passphrase must be at least 8 characters',
      'current_passphrase_mismatch' => isVi
          ? 'Mật khẩu hiện tại không đúng'
          : 'Current passphrase does not match',
      'invalid_recovery_key' => isVi
          ? 'Khóa khôi phục không hợp lệ'
          : 'Invalid recovery key',
      'wrong_passphrase' => isVi
          ? 'Mật khẩu Vault+ không đúng'
          : 'Incorrect Vault+ passphrase',
      'cooldown_active' => isVi
          ? 'Đang tạm khóa 15 phút sau nhiều lần nhập sai'
          : 'Cooldown active (15 min lock after repeated failures)',
      'biometric_failed' => isVi
          ? 'Xác thực sinh trắc học thất bại hoặc chưa khả dụng'
          : 'Biometric authentication failed or unavailable',
      _ => code,
    };

String localizeStrengthLevel(String level, bool isVi) => switch (level) {
      'strong' => isVi ? 'Mạnh' : 'Strong',
      'good' => isVi ? 'Khá' : 'Good',
      'fair' => isVi ? 'Trung bình' : 'Fair',
      'weak' => isVi ? 'Yếu' : 'Weak',
      _ => '',
    };

/// 138 | Vault+ · Thêm Tài Liệu (Light)
Future<void> showVaultPlusAddDocumentSheet(
  BuildContext context, {
  required WidgetRef ref,
  required bool isVi,
}) {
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
                    Text(
                      isVi ? 'Thêm vào Vault+' : 'Add to Vault+',
                      style: textTheme.titleLarge,
                    ),
                    Text(
                      isVi
                          ? 'Tệp được mã hóa cục bộ trên thiết bị trước khi lưu'
                          : 'Files are encrypted locally on device before saving',
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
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
            title: isVi ? 'Tài liệu PDF' : 'PDF Document',
            subtitle: isVi
                ? 'Chọn tệp PDF hoặc hồ sơ từ thiết bị'
                : 'Choose PDF documents or records',
            onTap: () {
              Navigator.of(ctx).pop();
              context.push('/vault-plus/pick/pdf');
            },
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _AddDocTile(
            icon: Symbols.photo_library,
            iconColor: ov.primary,
            title: isVi ? 'Ảnh từ thư viện' : 'Photo from Library',
            subtitle: isVi
                ? 'Chọn ảnh từ trình chọn bảo mật tích hợp'
                : 'Pick photos from built-in secure picker',
            onTap: () {
              Navigator.of(ctx).pop();
              context.push('/vault-plus/pick/photo');
            },
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _AddDocTile(
            icon: Symbols.photo_camera,
            iconColor: ov.success,
            title: isVi ? 'Camera RAM bảo mật' : 'RAM Private Camera',
            subtitle: isVi
                ? 'Chụp trực tiếp vào RAM — không lưu vào Thư viện ảnh'
                : 'Capture directly into RAM — never saved to Photos',
            onTap: () {
              Navigator.of(ctx).pop();
              context.push('/vault-plus/camera');
            },
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _AddDocTile(
            icon: Symbols.sticky_note_2,
            iconColor: ov.tertiary,
            title: isVi ? 'Ghi chú nhanh mã hóa' : 'Encrypted Quick Note',
            subtitle: isVi
                ? 'Soạn ghi chú nhạy cảm mã hóa AES-256-GCM'
                : 'Write AES-256-GCM encrypted private note',
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusQuickNoteSheet(context, ref: ref, isVi: isVi);
            },
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _AddDocTile(
            icon: Symbols.create_new_folder,
            iconColor: ov.warning,
            title: isVi ? 'Thư mục mới' : 'New Folder',
            subtitle: isVi
                ? 'Phân loại tài liệu vào thư mục riêng'
                : 'Group documents into an encrypted folder',
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusCreateFolderSheet(context, ref: ref, isVi: isVi);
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
                  style: textTheme.bodySmall
                      ?.copyWith(color: ov.onSurfaceVariant),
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
  required bool isVi,
}) {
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
                      '$sizeLabel · ${doc.folderId ?? (isVi ? 'Thư mục gốc' : 'Root')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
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
          ListTile(
            leading: Icon(Symbols.info, color: ov.primary),
            title: Text(isVi ? 'Chi tiết tài liệu' : 'Document details'),
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusDocDetailSheet(context, doc: doc, isVi: isVi);
            },
          ),
          ListTile(
            leading: Icon(
              Symbols.star,
              fill: doc.isFavorite ? 1.0 : 0.0,
              color: doc.isFavorite ? ov.warning : ov.onSurfaceVariant,
            ),
            title: Text(
              doc.isFavorite
                  ? (isVi ? 'Bỏ yêu thích' : 'Remove favorite')
                  : (isVi ? 'Yêu thích' : 'Favorite'),
            ),
            onTap: () {
              ref
                  .read(vaultPlusStateProvider.notifier)
                  .toggleFavoriteDocument(doc.id);
              Navigator.of(ctx).pop();
            },
          ),
          ListTile(
            leading: Icon(Symbols.edit, color: ov.onSurface),
            title: Text(isVi ? 'Đổi tên' : 'Rename'),
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusRenameDocSheet(
                context,
                ref: ref,
                doc: doc,
                isVi: isVi,
              );
            },
          ),
          ListTile(
            leading: Icon(Symbols.drive_file_move, color: ov.primary),
            title: Text(isVi ? 'Di chuyển vào thư mục' : 'Move to folder'),
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusMoveFolderSheet(
                context,
                ref: ref,
                doc: doc,
                isVi: isVi,
              );
            },
          ),
          ListTile(
            leading: Icon(Symbols.sticky_note_2, color: ov.tertiary),
            title: Text(isVi ? 'Ghi chú' : 'Notes'),
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusQuickNoteSheet(
                context,
                ref: ref,
                isVi: isVi,
                existingDoc: doc,
              );
            },
          ),
          ListTile(
            leading: Icon(
              doc.isOfflineReady ? Symbols.cloud_done : Symbols.cloud_off,
              color: doc.isOfflineReady ? ov.success : ov.onSurfaceVariant,
            ),
            title: Text(
              doc.isOfflineReady
                  ? (isVi ? 'Đã lưu xem ngoại tuyến' : 'Available offline')
                  : (isVi ? 'Lưu xem ngoại tuyến' : 'Save for offline'),
            ),
            onTap: () {
              ref
                  .read(vaultPlusStateProvider.notifier)
                  .toggleOfflineDocument(doc.id);
              Navigator.of(ctx).pop();
            },
          ),
          itemHairlineDivider(ov),
          ListTile(
            leading: Icon(Symbols.delete, color: ov.error),
            title: Text(
              isVi ? 'Xóa tệp' : 'Delete file',
              style: TextStyle(color: ov.error),
            ),
            onTap: () async {
              Navigator.of(ctx).pop();
              final deleted = await ref
                  .read(vaultPlusStateProvider.notifier)
                  .syncDeleteDocument(doc.id);
              if (!deleted && context.mounted) {
                final err = ref.read(vaultPlusStateProvider).lastError;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      err ??
                          (isVi ? 'Không thể xóa tệp.' : 'Unable to delete file.'),
                    ),
                  ),
                );
              }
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
  required bool isVi,
}) {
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
                    style: textTheme.bodySmall
                        ?.copyWith(color: ov.onSurfaceVariant),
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
                      isVi ? 'Chi tiết tài liệu' : 'Document details',
                      style: textTheme.titleLarge,
                    ),
                    Text(
                      isVi
                          ? 'Siêu dữ liệu vùng chứa mã hóa'
                          : 'Encrypted container metadata',
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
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
          row(isVi ? 'Tiêu đề' : 'Title', doc.title),
          itemHairlineDivider(ov),
          row(
            isVi ? 'Thư mục' : 'Folder',
            doc.folderId ?? (isVi ? 'Thư mục gốc' : 'Root'),
          ),
          itemHairlineDivider(ov),
          row(isVi ? 'Kích thước gốc' : 'Original size', sizeLabel),
          itemHairlineDivider(ov),
          row(isVi ? 'Định dạng MIME' : 'MIME type', doc.mimeType, mono: true),
          itemHairlineDivider(ov),
          row(
            isVi ? 'Bộ nhớ ngoại tuyến' : 'Offline storage',
            doc.isOfflineReady
                ? (isVi ? 'Sẵn sàng ngoại tuyến' : 'Available offline')
                : (isVi ? 'Chỉ đám mây' : 'Cloud only'),
          ),
          itemHairlineDivider(ov),
          row(isVi ? 'Ngày tạo' : 'Created', doc.createdAt),
          if ((doc.digestHex ?? '').isNotEmpty) ...[
            itemHairlineDivider(ov),
            row('SHA-1', doc.digestHex!, mono: true),
          ],
          if ((doc.noteContent ?? '').isNotEmpty) ...[
            itemHairlineDivider(ov),
            row(isVi ? 'Ghi chú' : 'Notes', doc.noteContent!),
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
                            err ??
                                (isVi
                                    ? 'Không thể tải & giải mã tệp.'
                                    : 'Unable to download & decrypt file.'),
                          ),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text(
                            isVi
                                ? 'Đã giải mã ${bytes.length} byte trong RAM.'
                                : 'Decrypted ${bytes.length} bytes in RAM.',
                          ),
                        ),
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Symbols.cloud_download, size: 18),
                  label: Text(
                    isVi ? 'Tải & giải mã (RAM)' : 'Download & decrypt (RAM)',
                  ),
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
            child: Text(isVi ? 'Đóng' : 'Close'),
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
  required bool isVi,
}) {
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) => _RenameDocSheetBody(
      initialTitle: doc.title,
      isVi: isVi,
      onSave: (title) =>
          ref.read(vaultPlusStateProvider.notifier).renameDocument(doc.id, title),
    ),
  );
}

class _RenameDocSheetBody extends StatefulWidget {
  const _RenameDocSheetBody({
    required this.initialTitle,
    required this.isVi,
    required this.onSave,
  });

  final String initialTitle;
  final bool isVi;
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
          widget.isVi ? 'Đổi tên tài liệu' : 'Rename document',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        TextField(
          controller: _ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: widget.isVi ? 'Tên tài liệu' : 'Document title',
          ),
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                child: Text(widget.isVi ? 'Hủy' : 'Cancel'),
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
                child: Text(widget.isVi ? 'Lưu' : 'Save'),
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
  required bool isVi,
}) {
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
                      isVi ? 'Di chuyển "${doc.title}"' : 'Move "${doc.title}"',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleLarge,
                    ),
                    Text(
                      isVi ? 'Chọn thư mục đích' : 'Choose destination folder',
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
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
          ListTile(
            leading: Icon(Symbols.shield_lock, color: ov.primary),
            title: Text(isVi ? 'Thư mục gốc (Vault+)' : 'Root folder (Vault+)'),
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
            ListTile(
              leading: Icon(Symbols.folder, color: ov.warning),
              title: Text(folder),
              subtitle: Text(
                '${safe.documents.where((d) => d.folderId == folder).length} ${isVi ? 'tài liệu' : 'items'}',
              ),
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
                isVi: isVi,
                moveDocId: doc.id,
              );
            },
            style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
            icon: const Icon(Symbols.add),
            label: Text(
              isVi
                  ? 'Tạo thư mục mới & Di chuyển'
                  : 'Create new folder & Move',
            ),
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
  required bool isVi,
  String? existingName,
  String? moveDocId,
}) {
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) => _CreateFolderSheetBody(
      isVi: isVi,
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
  const _CreateFolderSheetBody({
    required this.isVi,
    this.existingName,
    required this.onSubmit,
  });

  final bool isVi;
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
                    ? (widget.isVi ? 'Đổi tên thư mục' : 'Rename folder')
                    : (widget.isVi ? 'Tạo thư mục mới' : 'Create new folder'),
                style: textTheme.titleLarge,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          widget.isVi
              ? 'Nhóm các tài liệu Vault+ liên quan lại với nhau'
              : 'Group related Vault+ documents together',
          style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        TextField(
          controller: _ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: widget.isVi ? 'Tên thư mục' : 'Folder name',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.isVi
              ? 'Thư mục được đồng bộ mã hóa trên các thiết bị đã đăng nhập.'
              : 'Folders sync encrypted across your signed-in devices.',
          style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                child: Text(widget.isVi ? 'Hủy' : 'Cancel'),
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
                      ? (widget.isVi ? 'Lưu' : 'Save')
                      : (widget.isVi ? 'Tạo thư mục' : 'Create folder'),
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
  required bool isVi,
}) {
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
                    Text(folderName, style: textTheme.titleMedium),
                    Text(
                      '$itemCount ${isVi ? 'tài liệu' : 'documents'}',
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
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
          ListTile(
            leading: Icon(Symbols.folder_open, color: ov.primary),
            title: Text(isVi ? 'Mở thư mục' : 'Open folder'),
            subtitle: Text(
              isVi
                  ? 'Xem các tài liệu bên trong'
                  : 'View documents inside',
            ),
            trailing: const Icon(Symbols.chevron_right),
            onTap: () {
              ref
                  .read(vaultPlusStateProvider.notifier)
                  .setSelectedFolder(folderName);
              Navigator.of(ctx).pop();
            },
          ),
          ListTile(
            leading: Icon(Symbols.edit, color: ov.onSurface),
            title: Text(isVi ? 'Đổi tên thư mục' : 'Rename folder'),
            subtitle: Text(
              isVi ? 'Cập nhật tên hiển thị' : 'Update display name',
            ),
            onTap: () {
              Navigator.of(ctx).pop();
              showVaultPlusCreateFolderSheet(
                context,
                ref: ref,
                isVi: isVi,
                existingName: folderName,
              );
            },
          ),
          ListTile(
            leading: Icon(Symbols.delete, color: ov.error),
            title: Text(
              isVi ? 'Xóa thư mục' : 'Delete folder',
              style: TextStyle(color: ov.error),
            ),
            subtitle: Text(
              isVi
                  ? 'Tệp bên trong vẫn được giữ an toàn ở Thư mục gốc'
                  : 'Contained files remain safe in Root folder',
            ),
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
  required bool isVi,
  SafeDocumentItem? existingDoc,
}) {
  return showItemGlassSheet<void>(
    context: context,
    builder: (ctx) => _QuickNoteSheetBody(
      isVi: isVi,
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
                  err ??
                      (isVi
                          ? 'Không thể lưu ghi chú lên máy chủ.'
                          : 'Unable to upload encrypted note.'),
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
  const _QuickNoteSheetBody({
    required this.isVi,
    this.existingDoc,
    required this.onSave,
  });

  final bool isVi;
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
    _bodyCtrl =
        TextEditingController(text: widget.existingDoc?.noteContent ?? '');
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
                        ? (widget.isVi
                            ? 'Ghi chú · ${widget.existingDoc!.title}'
                            : 'Note · ${widget.existingDoc!.title}')
                        : (widget.isVi
                            ? 'Ghi chú nhanh mã hóa'
                            : 'Encrypted quick note'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleLarge,
                  ),
                  Text(
                    widget.isVi
                        ? 'Ghi chú cục bộ được mã hóa'
                        : 'Locally encrypted private note',
                    style: textTheme.bodySmall
                        ?.copyWith(color: ov.onSurfaceVariant),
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
          TextField(
            controller: _titleCtrl,
            decoration: InputDecoration(
              labelText: widget.isVi ? 'Tiêu đề ghi chú' : 'Note title',
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
        ],
        TextField(
          controller: _bodyCtrl,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: widget.isVi
                ? 'Nội dung ghi chú bảo mật'
                : 'Secure note content',
          ),
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        Row(
          children: [
            Icon(Symbols.verified_user, size: 16, color: ov.success),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                widget.isVi
                    ? 'Mã hóa cục bộ bằng chuẩn AES-256-GCM'
                    : 'Encrypted locally with AES-256-GCM',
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
              title.isEmpty
                  ? (widget.isVi ? 'Ghi chú Vault+' : 'Vault+ Note')
                  : title,
              body,
            );
            Navigator.of(context).pop();
          },
          style: FilledButton.styleFrom(
            backgroundColor: ov.primaryContainer,
            foregroundColor: ov.onPrimary,
            shape: const StadiumBorder(),
          ),
          child: Text(widget.isVi ? 'Lưu ghi chú' : 'Save note'),
        ),
      ],
    );
  }
}
