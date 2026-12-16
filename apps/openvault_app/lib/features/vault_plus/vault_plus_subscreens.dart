import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../items/item_shared_widgets.dart';
import 'vault_plus_sheets.dart';

/// 121 + 142 | Vault+ · Camera RAM Bảo Mật & Xem Trước Ảnh RAM (Light)
class VaultPlusCameraScreen extends ConsumerStatefulWidget {
  const VaultPlusCameraScreen({super.key});

  @override
  ConsumerState<VaultPlusCameraScreen> createState() =>
      _VaultPlusCameraScreenState();
}

class _VaultPlusCameraScreenState extends ConsumerState<VaultPlusCameraScreen> {
  // shortcut: simulated RAM-only viewfinder until CameraX / camera plugin is wired
  bool _flashOn = false;
  bool _frontCamera = false;
  Uint8List? _capturedRamBytes;
  final _titleCtrl = TextEditingController();

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _captureToRam(bool isVi) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final payload = Uint8List.fromList(
      utf8.encode('OVSF-RAM-CAPTURE-$stamp-${_frontCamera ? 'FRONT' : 'BACK'}'),
    );
    _titleCtrl.text = isVi ? 'Tai_lieu_RAM_$stamp.webp' : 'RAM_Scan_$stamp.webp';
    setState(() => _capturedRamBytes = payload);
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final hasPreview = _capturedRamBytes != null;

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
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.close,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterMd,
                          vertical: OvSpacing.gutterXs,
                        ),
                        decoration: BoxDecoration(
                          color: ov.success.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                        child: Text(
                          hasPreview
                              ? (isVi ? 'Xem trước RAM' : 'RAM Preview')
                              : (isVi
                                  ? 'Không ghi đĩa · Chỉ lưu RAM'
                                  : 'No disk write · RAM only'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(color: ov.success),
                        ),
                      ),
                    ),
                    if (!hasPreview) ...[
                      const SizedBox(width: OvSpacing.gutterSm),
                      ItemGlassCircleButton(
                        icon: Symbols.bolt,
                        iconColor: _flashOn ? ov.warning : ov.onSurface,
                        onTap: () => setState(() => _flashOn = !_flashOn),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(OvSpacing.pageMargin),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight -
                                  OvSpacing.pageMargin * 2)
                              .clamp(0.0, double.infinity),
                        ),
                        child: hasPreview
                            ? _buildPreview(ov, isVi, textTheme)
                            : _buildViewfinder(ov, isVi, textTheme),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildViewfinder(
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.inverseSurface.withValues(alpha: 0.92),
          padding: const EdgeInsets.all(OvSpacing.gutterXl),
          child: Column(
            children: [
              SizedBox(
                height: 240,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Symbols.photo_camera,
                        size: 64,
                        color: ov.primaryContainer,
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      Text(
                        _frontCamera ? 'Front · 1x' : '1x',
                        style: OpenVaultTheme.monoStyle(
                          fontSize: 12,
                          color: ov.surfaceContainerLowest,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                isVi
                    ? 'Căn chỉnh tài liệu vào khung — không bao giờ lưu vào Thư viện ảnh'
                    : 'Align document inside frame — never saved to Photos',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: ov.surfaceContainerLowest,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: OvSpacing.gutterLg),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            ItemGlassCircleButton(
              icon: Symbols.flip_camera_ios,
              onTap: () => setState(() => _frontCamera = !_frontCamera),
            ),
            FilledButton.icon(
              onPressed: () => _captureToRam(isVi),
              style: FilledButton.styleFrom(
                backgroundColor: ov.primaryContainer,
                foregroundColor: ov.onPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterXl,
                  vertical: 16,
                ),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Symbols.photo_camera),
              label: Text(isVi ? 'Chụp vào RAM' : 'Capture to RAM'),
            ),
            const SizedBox(width: 40),
          ],
        ),
      ],
    );
  }

  Widget _buildPreview(
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    final bytes = _capturedRamBytes!;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Column(
            children: [
              Container(
                height: 180,
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(OvRadius.lg),
                ),
                child: Center(
                  child: Icon(
                    Symbols.person,
                    size: 72,
                    color: ov.primaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                isVi
                    ? 'Đã chụp trực tiếp vào bộ nhớ RAM · Không ghi lên ổ đĩa (${bytes.length} B)'
                    : 'Captured directly to RAM · Zero disk writes (${bytes.length} B)',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(color: ov.success),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              TextField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  labelText: isVi ? 'Tên tài liệu' : 'Document title',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: OvSpacing.gutterLg),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _capturedRamBytes = null),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: const StadiumBorder(),
                ),
                child: Text(isVi ? 'Chụp lại' : 'Retake'),
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: FilledButton(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final router = GoRouter.of(context);
                  final title = _titleCtrl.text.trim().isEmpty
                      ? 'RAM_Document.webp'
                      : _titleCtrl.text.trim();
                  final uploaded = await ref
                      .read(vaultPlusStateProvider.notifier)
                      .uploadEncryptedDocumentRemote(
                        title: title,
                        mimeType: 'image/webp',
                        plainBytes: bytes,
                        category: 'photo',
                      );
                  if (!mounted) return;
                  if (uploaded == null) {
                    final err = ref.read(vaultPlusStateProvider).lastError;
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          err ??
                              (isVi
                                  ? 'Không thể tải ảnh mã hóa.'
                                  : 'Unable to upload encrypted photo.'),
                        ),
                      ),
                    );
                    return;
                  }
                  if (router.canPop()) {
                    router.pop();
                  } else {
                    router.go('/vault-plus');
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: ov.primaryContainer,
                  foregroundColor: ov.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: const StadiumBorder(),
                ),
                child: Text(isVi ? 'Dùng ảnh này' : 'Use this photo'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 124 + 125 | Vault+ · Chọn Ảnh Thư Viện & Chọn Tệp PDF (Light)
class VaultPlusMediaPickerScreen extends ConsumerStatefulWidget {
  const VaultPlusMediaPickerScreen({super.key, required this.mode});

  final String mode;

  @override
  ConsumerState<VaultPlusMediaPickerScreen> createState() =>
      _VaultPlusMediaPickerScreenState();
}

class _VaultPlusMediaPickerScreenState
    extends ConsumerState<VaultPlusMediaPickerScreen> {
  // shortcut: simulated local document/photo picker until SAF / photo_manager plugin is wired
  final _searchCtrl = TextEditingController();
  final Set<int> _selectedPhotoIndices = {0};

  static const _samplePhotos = [
    ('CCCD_Mat_Truoc.webp', 1240000, Symbols.badge),
    ('The_Tin_Dung_Mat_Sau.webp', 860000, Symbols.credit_card),
    ('Giay_Khai_Sinh.webp', 1420000, Symbols.description),
    ('Ho_Chieu_Trang_Thong_Tin.webp', 1120000, Symbols.menu_book),
    ('Hop_Dong_Mua_Ban.webp', 980000, Symbols.article),
    ('Anh_Du_Phong.webp', 740000, Symbols.landscape),
  ];

  static const _samplePdfs = [
    ('Ho_chieu_2026.pdf', 1840000),
    ('Hop_dong_thue_nha.pdf', 3400000),
    ('Bao_hiem_suc_khoe.pdf', 940000),
    ('Quyet_toan_thue_2025.pdf', 2120000),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final isPdfMode = widget.mode == 'pdf';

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
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isPdfMode
                                ? (isVi ? 'Tệp PDF gần đây' : 'Recent PDFs')
                                : (isVi ? 'Chọn ảnh' : 'Choose photos'),
                            style: textTheme.headlineMedium,
                          ),
                          Text(
                            isVi ? 'Tệp hệ thống' : 'System files',
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (isPdfMode)
                Expanded(child: _buildPdfList(ov, isVi, textTheme))
              else
                Expanded(child: _buildPhotoGrid(ov, isVi, textTheme)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoGrid(
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    Widget photoTile(int idx) {
      final (title, bytes, icon) = _samplePhotos[idx];
      final selected = _selectedPhotoIndices.contains(idx);
      return OvLiquidGlassSurface(
        style: OvGlassStyle.surface,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        tintColor: selected
            ? ov.secondaryContainer.withValues(alpha: 0.45)
            : ov.surfaceContainerLowest.withValues(alpha: 0.90),
        padding: const EdgeInsets.all(OvSpacing.gutterMd),
        onTap: () => setState(() {
          if (selected) {
            _selectedPhotoIndices.remove(idx);
          } else {
            _selectedPhotoIndices.add(idx);
          }
        }),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: ov.primary, size: 28),
                if (selected)
                  Icon(
                    Symbols.check_circle,
                    fill: 1.0,
                    color: ov.primary,
                  ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall,
            ),
            Text(
              '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB',
              style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(OvSpacing.pageMargin),
            children: [
              for (int i = 0; i < _samplePhotos.length; i += 2) ...[
                if (i > 0) const SizedBox(height: OvSpacing.gutterMd),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: photoTile(i)),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: i + 1 < _samplePhotos.length
                            ? photoTile(i + 1)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isVi
                    ? 'Đã chọn ${_selectedPhotoIndices.length} ảnh · Mã hóa khi nhập'
                    : '${_selectedPhotoIndices.length} selected · Encrypted on import',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              FilledButton(
                onPressed: _selectedPhotoIndices.isEmpty
                    ? null
                    : () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final router = GoRouter.of(context);
                        final notifier =
                            ref.read(vaultPlusStateProvider.notifier);
                        for (final idx in _selectedPhotoIndices) {
                          final (title, _, _) = _samplePhotos[idx];
                          final uploaded =
                              await notifier.uploadEncryptedDocumentRemote(
                            title: title,
                            mimeType: 'image/webp',
                            plainBytes: Uint8List.fromList(
                              utf8.encode('OVSF-IMPORT-$title'),
                            ),
                            category: 'photo',
                          );
                          if (uploaded == null) {
                            if (mounted) {
                              final err =
                                  ref.read(vaultPlusStateProvider).lastError;
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    err ??
                                        (isVi
                                            ? 'Không thể tải ảnh mã hóa.'
                                            : 'Unable to upload encrypted photo.'),
                                  ),
                                ),
                              );
                            }
                            return;
                          }
                        }
                        if (!mounted) return;
                        if (router.canPop()) {
                          router.pop();
                        } else {
                          router.go('/vault-plus');
                        }
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: ov.primaryContainer,
                  foregroundColor: ov.onPrimary,
                  minimumSize: const Size.fromHeight(48),
                  shape: const StadiumBorder(),
                ),
                child: Text(isVi ? 'Tiếp tục' : 'Continue'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPdfList(
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = _samplePdfs
        .where((p) => q.isEmpty || p.$1.toLowerCase().contains(q))
        .toList(growable: false);

    return ListView(
      padding: const EdgeInsets.all(OvSpacing.pageMargin),
      children: [
        TextField(
          controller: _searchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            prefixIcon: const Icon(Symbols.search),
            hintText: isVi ? 'Lọc tệp PDF...' : 'Filter PDF files...',
          ),
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        if (filtered.isEmpty)
          OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              children: [
                Icon(Symbols.search_off, color: ov.onSurfaceVariant, size: 32),
                const SizedBox(height: OvSpacing.gutterSm),
                Text(
                  isVi
                      ? 'Không tìm thấy tệp PDF phù hợp'
                      : 'No matching PDF files',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
              ],
            ),
          )
        else
          OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
            child: Column(
              children: [
                for (int i = 0; i < filtered.length; i++) ...[
                  if (i > 0) itemHairlineDivider(ov),
                  ListTile(
                    leading: Icon(Symbols.picture_as_pdf, color: ov.error),
                    title: Text(
                      filtered[i].$1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${(filtered[i].$2 / 1024 / 1024).toStringAsFixed(2)} MB',
                    ),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final router = GoRouter.of(context);
                      final uploaded = await ref
                          .read(vaultPlusStateProvider.notifier)
                          .uploadEncryptedDocumentRemote(
                            title: filtered[i].$1,
                            mimeType: 'application/pdf',
                            plainBytes: Uint8List.fromList(
                              utf8.encode('%PDF-OVSF-${filtered[i].$1}'),
                            ),
                            category: 'document',
                          );
                      if (!mounted) return;
                      if (uploaded == null) {
                        final err = ref.read(vaultPlusStateProvider).lastError;
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              err ??
                                  (isVi
                                      ? 'Không thể tải tài liệu mã hóa.'
                                      : 'Unable to upload encrypted document.'),
                            ),
                          ),
                        );
                        return;
                      }
                      if (router.canPop()) {
                        router.pop();
                      } else {
                        router.go('/vault-plus');
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: OvSpacing.gutterMd),
        // shortcut: simulated SAF document import until file_picker / SAF channel is wired
        OutlinedButton.icon(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            final router = GoRouter.of(context);
            final stamp = DateTime.now().millisecondsSinceEpoch % 10000;
            final uploaded = await ref
                .read(vaultPlusStateProvider.notifier)
                .uploadEncryptedDocumentRemote(
                  title: 'SAF_Document_$stamp.pdf',
                  mimeType: 'application/pdf',
                  plainBytes: Uint8List.fromList(
                    utf8.encode('%PDF-OVSF-SAF-$stamp'),
                  ),
                  category: 'document',
                );
            if (!mounted) return;
            if (uploaded == null) {
              final err = ref.read(vaultPlusStateProvider).lastError;
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    err ??
                        (isVi
                            ? 'Không thể tải tài liệu mã hóa.'
                            : 'Unable to upload encrypted document.'),
                  ),
                ),
              );
              return;
            }
            if (router.canPop()) {
              router.pop();
            } else {
              router.go('/vault-plus');
            }
          },
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: const StadiumBorder(),
          ),
          icon: const Icon(Symbols.folder_open),
          label: Text(
            isVi ? 'Duyệt tệp hệ thống (SAF)' : 'Browse system files (SAF)',
          ),
        ),
      ],
    );
  }
}

/// 120 | Vault+ · Cài Đặt Vault+ (Light)
class VaultPlusSettingsScreen extends ConsumerWidget {
  const VaultPlusSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);
    final notifier = ref.read(vaultPlusStateProvider.notifier);

    final totalBytes =
        safe.documents.fold<int>(0, (acc, d) => acc + d.byteLength);
    final usedText = totalBytes >= 1024 * 1024
        ? '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(totalBytes / 1024).toStringAsFixed(1)} KB';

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
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.close,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVi ? 'Cài đặt Vault+' : 'Vault+ Settings',
                            style: textTheme.headlineMedium,
                          ),
                          Text(
                            isVi
                                ? 'Tùy chọn bảo mật & mật khẩu'
                                : 'Security & passphrase preferences',
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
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
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Row(
                        children: [
                          Icon(Symbols.cloud_done, color: ov.primary),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Expanded(
                            child: Text(
                              isVi
                                  ? 'Đã dùng $usedText / 2 GB'
                                  : 'Used $usedText / 2 GB',
                              style: textTheme.titleSmall,
                            ),
                          ),
                          Text(
                            'E2EE · R2',
                            style: OpenVaultTheme.monoStyle(
                              fontSize: 11,
                              color: ov.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    Text(
                      isVi
                          ? 'Bảo mật & Tự động khóa'
                          : 'Security & Auto-lock',
                      style: textTheme.titleSmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Symbols.timer, color: ov.primary),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Text(
                                isVi ? 'Tự động khóa sau' : 'Auto-lock after',
                                style: textTheme.titleSmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Wrap(
                            spacing: OvSpacing.gutterSm,
                            runSpacing: OvSpacing.gutterSm,
                            children: [
                              for (final mins in const [1, 3, 5, 10])
                                ChoiceChip(
                                  selected: safe.autoLockMinutes == mins,
                                  showCheckmark: false,
                                  label: Text(
                                    isVi ? '$mins phút' : '$mins min',
                                  ),
                                  onSelected: (_) => notifier.updateSettings(
                                    autoLockMinutes: mins,
                                  ),
                                ),
                            ],
                          ),
                          itemHairlineDivider(ov),
                          // shortcut: native Android FLAG_SECURE hook deferred to Group 9 host integration
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            secondary: Icon(Symbols.lock, color: ov.primary),
                            title: Text(
                              isVi ? 'Khóa khi thoát' : 'Lock on exit',
                            ),
                            subtitle: Text(
                              isVi
                                  ? 'Tự khóa ngay khi rời khỏi Vault+'
                                  : 'Lock immediately when leaving Vault+',
                            ),
                            value: safe.lockOnExit,
                            onChanged: (v) =>
                                notifier.updateSettings(lockOnExit: v),
                          ),
                          itemHairlineDivider(ov),
                          // shortcut: native Android FLAG_SECURE hook deferred to Group 9 host integration
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            secondary: Icon(
                              Symbols.visibility_off,
                              color: ov.primary,
                            ),
                            title: Text(
                              isVi
                                  ? 'Chống chụp màn hình'
                                  : 'Screen capture protection',
                            ),
                            subtitle: Text(
                              isVi
                                  ? 'Chặn chụp & quay màn hình trong Vault+'
                                  : 'Block screenshots & recording in Vault+',
                            ),
                            value: safe.antiScreenshot,
                            onChanged: (v) =>
                                notifier.updateSettings(antiScreenshot: v),
                          ),
                          itemHairlineDivider(ov),
                          // shortcut: native Android FLAG_SECURE hook deferred to Group 9 host integration
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            secondary: Icon(Symbols.gpp_maybe, color: ov.warning),
                            title: Text(
                              isVi
                                  ? 'Tạm khóa khi nhập sai'
                                  : 'Lockout on failed attempts',
                            ),
                            subtitle: Text(
                              isVi
                                  ? 'Khóa 15 phút sau 5 lần thử sai liên tiếp'
                                  : '15-minute cooldown after 5 wrong attempts',
                            ),
                            value: safe.lockOnFailedAttempts,
                            onChanged: (v) => notifier.updateSettings(
                              lockOnFailedAttempts: v,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    Text(
                      isVi
                          ? 'Xác thực & Mật khẩu'
                          : 'Authentication & Passphrase',
                      style: textTheme.titleSmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                      child: Column(
                        children: [
                          SwitchListTile(
                            secondary: Icon(
                              Symbols.fingerprint,
                              color: ov.primary,
                            ),
                            title: Text(
                              isVi
                                  ? 'Mở khóa bằng vân tay'
                                  : 'Biometric unlock',
                            ),
                            subtitle: Text(
                              isVi
                                  ? 'Dùng sinh trắc học thay mật khẩu'
                                  : 'Use biometrics instead of typing passphrase',
                            ),
                            value: safe.biometricFetchEnabled,
                            onChanged: (v) => notifier.updateSettings(
                              biometricFetchEnabled: v,
                            ),
                          ),
                          itemHairlineDivider(ov),
                          ListTile(
                            leading: Icon(Symbols.key, color: ov.primary),
                            title: Text(
                              isVi
                                  ? 'Đổi mật khẩu chính'
                                  : 'Change master passphrase',
                            ),
                            subtitle: Text(
                              isVi
                                  ? 'Bọc lại SafeKey bằng mật khẩu mới'
                                  : 'Re-wrap SafeKey with a new passphrase',
                            ),
                            trailing: const Icon(Symbols.chevron_right),
                            onTap: () =>
                                context.push('/vault-plus/change-passphrase'),
                          ),
                          itemHairlineDivider(ov),
                          ListTile(
                            leading: Icon(Symbols.vpn_key, color: ov.primary),
                            title: Text(
                              isVi
                                  ? 'Khóa Khôi Phục Khẩn Cấp'
                                  : 'Emergency Recovery Key',
                            ),
                            subtitle: Text(
                              isVi
                                  ? 'Xem hoặc tạo lại mã dự phòng 32 ký tự'
                                  : 'View or regenerate 32-char backup key',
                            ),
                            trailing: const Icon(Symbols.chevron_right),
                            onTap: () =>
                                context.push('/vault-plus/recovery-key'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    Text(
                      isVi ? 'Vùng nguy hiểm' : 'Danger zone',
                      style: textTheme.titleSmall?.copyWith(color: ov.error),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.errorContainer.withValues(alpha: 0.45),
                      onTap: () => context.push('/vault-plus/delete'),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Row(
                        children: [
                          Icon(Symbols.warning, color: ov.error),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isVi
                                      ? 'Xóa vĩnh viễn Vault+'
                                      : 'Permanently delete Vault+',
                                  style: textTheme.titleSmall
                                      ?.copyWith(color: ov.error),
                                ),
                                Text(
                                  isVi
                                      ? 'Xóa toàn bộ tệp, thư mục & khóa'
                                      : 'Erase all files, folders & keys',
                                  style: textTheme.bodySmall
                                      ?.copyWith(color: ov.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          Icon(Symbols.chevron_right, color: ov.error),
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

/// 127 | Vault+ · Đổi Mật Khẩu Chính (Light)
class VaultPlusChangePassphraseScreen extends ConsumerStatefulWidget {
  const VaultPlusChangePassphraseScreen({super.key});

  @override
  ConsumerState<VaultPlusChangePassphraseScreen> createState() =>
      _VaultPlusChangePassphraseScreenState();
}

class _VaultPlusChangePassphraseScreenState
    extends ConsumerState<VaultPlusChangePassphraseScreen> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  String? _localError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(vaultPlusStateProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(bool isVi) async {
    if (ref.read(vaultPlusStateProvider).isBusy) return;
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(
        () => _localError = isVi
            ? 'Mật khẩu xác nhận không khớp'
            : 'Passphrases do not match',
      );
      return;
    }
    setState(() => _localError = null);
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .changePassphrase(_currentCtrl.text, _newCtrl.text);
    if (ok && mounted) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/vault-plus');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);
    final strengthLevel = _newCtrl.text.isEmpty
        ? ''
        : (RustCryptoBridge.instance
                .call('classify_password_strength', {'password': _newCtrl.text})[
                    'strength']
                ?.toString() ??
            '');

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
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus/settings'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        isVi ? 'Đổi mật khẩu Vault+' : 'Change Vault+ Passphrase',
                        style: textTheme.headlineMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure ? Symbols.visibility : Symbols.visibility_off,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(OvSpacing.pageMargin),
                  children: [
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            isVi
                                ? 'Cập nhật mật khẩu chính của két. SafeKey sẽ được mã hóa lại cục bộ ngay trên thiết bị.'
                                : 'Update your safe passphrase. SafeKey is re-wrapped locally on device.',
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          TextField(
                            controller: _currentCtrl,
                            obscureText: _obscure,
                            decoration: InputDecoration(
                              labelText: isVi
                                  ? 'Mật khẩu hiện tại'
                                  : 'Current passphrase',
                              prefixIcon: const Icon(Symbols.lock),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          TextField(
                            controller: _newCtrl,
                            obscureText: _obscure,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText:
                                  isVi ? 'Mật khẩu mới' : 'New passphrase',
                              prefixIcon: const Icon(Symbols.key),
                              suffixText: strengthLevel.isNotEmpty
                                  ? localizeStrengthLevel(strengthLevel, isVi)
                                  : null,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          TextField(
                            controller: _confirmCtrl,
                            obscureText: _obscure,
                            onSubmitted: (_) => _submit(isVi),
                            decoration: InputDecoration(
                              labelText: isVi
                                  ? 'Xác nhận mật khẩu mới'
                                  : 'Confirm new passphrase',
                              prefixIcon: const Icon(Symbols.check_circle),
                            ),
                          ),
                          if ((_localError ?? safe.lastError) != null) ...[
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              _localError ??
                                  localizeVaultPlusError(safe.lastError!, isVi),
                              style:
                                  textTheme.bodySmall?.copyWith(color: ov.error),
                            ),
                          ],
                          const SizedBox(height: OvSpacing.gutterLg),
                          FilledButton.icon(
                            onPressed: safe.isBusy ? null : () => _submit(isVi),
                            style: FilledButton.styleFrom(
                              backgroundColor: ov.primaryContainer,
                              foregroundColor: ov.onPrimary,
                              minimumSize: const Size.fromHeight(48),
                              shape: const StadiumBorder(),
                            ),
                            icon: safe.isBusy
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: ov.onPrimary,
                                    ),
                                  )
                                : const Icon(Symbols.arrow_forward),
                            label: Text(
                              isVi ? 'Cập nhật mật khẩu' : 'Update passphrase',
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

/// 129 | Vault+ · Khóa Khôi Phục Khẩn Cấp (Light)
class VaultPlusEmergencyKeyScreen extends ConsumerWidget {
  const VaultPlusEmergencyKeyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);
    final code = safe.safeRecoveryCode ?? 'OVRK-0000-0000-0000';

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
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus/settings'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        isVi
                            ? 'Khóa Khôi Phục Khẩn Cấp'
                            : 'Emergency Recovery Key',
                        style: textTheme.headlineMedium,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(OvSpacing.pageMargin),
                  children: [
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            isVi
                                ? 'Mã khôi phục 32 ký tự'
                                : '32-character recovery key',
                            style: textTheme.labelSmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Container(
                            padding: const EdgeInsets.all(OvSpacing.gutterMd),
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(OvRadius.lg),
                            ),
                            child: SelectableText(
                              code,
                              textAlign: TextAlign.center,
                              style: OpenVaultTheme.monoStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: ov.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  onPressed: () {
                                    ref
                                        .read(clipboardCountdownProvider.notifier)
                                        .copySensitive(
                                          label: 'Vault+ Recovery Key',
                                          value: code,
                                        );
                                    ScaffoldMessenger.of(context)
                                      ..clearSnackBars()
                                      ..showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            isVi
                                                ? 'Đã sao chép Khóa Khôi Phục'
                                                : 'Copied recovery key',
                                          ),
                                        ),
                                      );
                                  },
                                  icon: const Icon(Symbols.content_copy),
                                  label: Text(
                                    isVi ? 'Sao chép khóa' : 'Copy key',
                                  ),
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: safe.isBusy
                                      ? null
                                      : () => ref
                                          .read(vaultPlusStateProvider.notifier)
                                          .regenerateRecoveryKey(),
                                  icon: safe.isBusy
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Symbols.refresh),
                                  label: Text(
                                    isVi ? 'Tạo lại khóa' : 'Regenerate',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Row(
                            children: [
                              Icon(Symbols.warning, color: ov.warning, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isVi
                                      ? 'Không chia sẻ khóa này với bất kỳ ai. OpenVault không thể đặt lại khóa giúp bạn.'
                                      : 'Never share this key. OpenVault cannot reset it for you.',
                                  style: textTheme.bodySmall
                                      ?.copyWith(color: ov.onSurfaceVariant),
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
            ],
          ),
        ),
      ),
    );
  }
}

/// 130 | Vault+ · Khôi Phục Bằng Khóa (Light)
class VaultPlusRecoverScreen extends ConsumerStatefulWidget {
  const VaultPlusRecoverScreen({super.key});

  @override
  ConsumerState<VaultPlusRecoverScreen> createState() =>
      _VaultPlusRecoverScreenState();
}

class _VaultPlusRecoverScreenState
    extends ConsumerState<VaultPlusRecoverScreen> {
  final _keyCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _regenerate = true;
  String? _localError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(vaultPlusStateProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(bool isVi) async {
    if (ref.read(vaultPlusStateProvider).isBusy) return;
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(
        () => _localError = isVi
            ? 'Mật khẩu xác nhận không khớp'
            : 'Passphrases do not match',
      );
      return;
    }
    setState(() => _localError = null);
    final ok = await ref.read(vaultPlusStateProvider.notifier).recoverWithKey(
          recoveryKey: _keyCtrl.text,
          newPassphrase: _newCtrl.text,
          regenerateKey: _regenerate,
        );
    if (ok && mounted) {
      context.go('/vault-plus');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);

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
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        isVi ? 'Khôi phục bằng Khóa' : 'Recover with Key',
                        style: textTheme.headlineMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure ? Symbols.visibility : Symbols.visibility_off,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(OvSpacing.pageMargin),
                  children: [
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            isVi
                                ? 'Nhập Khóa Khôi Phục 32 ký tự để mở khóa và thiết lập mật khẩu chính mới cho Vault+.'
                                : 'Enter your 32-char recovery key to unlock and set a new Vault+ passphrase.',
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          TextField(
                            controller: _keyCtrl,
                            style: OpenVaultTheme.monoStyle(fontSize: 13),
                            decoration: InputDecoration(
                              labelText: isVi
                                  ? 'Nhập khóa khôi phục'
                                  : 'Enter recovery key',
                              prefixIcon: const Icon(Symbols.history),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          TextField(
                            controller: _newCtrl,
                            obscureText: _obscure,
                            decoration: InputDecoration(
                              labelText: isVi
                                  ? 'Mật khẩu chính mới'
                                  : 'New master passphrase',
                              prefixIcon: const Icon(Symbols.lock),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          TextField(
                            controller: _confirmCtrl,
                            obscureText: _obscure,
                            onSubmitted: (_) => _submit(isVi),
                            decoration: InputDecoration(
                              labelText: isVi
                                  ? 'Xác nhận mật khẩu mới'
                                  : 'Confirm new passphrase',
                              prefixIcon: const Icon(Symbols.check),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _regenerate,
                            onChanged: (v) =>
                                setState(() => _regenerate = v ?? true),
                            title: Text(
                              isVi
                                  ? 'Tạo Khóa Khôi Phục mới sau khi khôi phục'
                                  : 'Generate new recovery key after recovery',
                              style: textTheme.bodySmall,
                            ),
                          ),
                          if ((_localError ?? safe.lastError) != null) ...[
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              _localError ??
                                  localizeVaultPlusError(safe.lastError!, isVi),
                              style:
                                  textTheme.bodySmall?.copyWith(color: ov.error),
                            ),
                          ],
                          const SizedBox(height: OvSpacing.gutterLg),
                          FilledButton.icon(
                            onPressed: safe.isBusy ? null : () => _submit(isVi),
                            style: FilledButton.styleFrom(
                              backgroundColor: ov.primaryContainer,
                              foregroundColor: ov.onPrimary,
                              minimumSize: const Size.fromHeight(48),
                              shape: const StadiumBorder(),
                            ),
                            icon: safe.isBusy
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: ov.onPrimary,
                                    ),
                                  )
                                : const Icon(Symbols.arrow_forward),
                            label: Text(
                              isVi ? 'Khôi phục Vault+' : 'Recover Vault+',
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

/// 143 | Vault+ · Xóa Vĩnh Viễn Vault+ (Light)
class VaultPlusDeleteScreen extends ConsumerStatefulWidget {
  const VaultPlusDeleteScreen({super.key});

  @override
  ConsumerState<VaultPlusDeleteScreen> createState() =>
      _VaultPlusDeleteScreenState();
}

class _VaultPlusDeleteScreenState extends ConsumerState<VaultPlusDeleteScreen> {
  final _passCtrl = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(vaultPlusStateProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    super.dispose();
  }

  void _submitDelete() {
    final ok = ref
        .read(vaultPlusStateProvider.notifier)
        .resetVaultPlus(confirmPassphrase: _passCtrl.text);
    if (ok && mounted) {
      context.go('/vault-plus');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);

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
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        isVi
                            ? 'Xóa vĩnh viễn Vault+'
                            : 'Permanently delete Vault+',
                        style: textTheme.headlineMedium,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(OvSpacing.pageMargin),
                  children: [
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.errorContainer.withValues(alpha: 0.45),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(Symbols.warning, color: ov.error),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: Text(
                                  isVi
                                      ? 'Không thể hoàn tác'
                                      : 'Cannot be undone',
                                  style: textTheme.titleMedium
                                      ?.copyWith(color: ov.error),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            isVi
                                ? 'Thao tác này sẽ xóa sạch toàn bộ dữ liệu được lưu trong Vault+ khỏi bộ nhớ đám mây và thiết bị.'
                                : 'This erases all files, folders, and SafeKey from device and cloud storage.',
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Wrap(
                            spacing: OvSpacing.gutterSm,
                            runSpacing: OvSpacing.gutterSm,
                            children: [
                              for (final scope in [
                                isVi ? 'Tệp & Thư mục' : 'Files & Folders',
                                isVi ? 'Khóa SafeKey' : 'SafeKey',
                                'R2 & D1',
                              ])
                                Chip(label: Text(scope)),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          TextField(
                            controller: _passCtrl,
                            obscureText: _obscure,
                            onSubmitted: (_) => _submitDelete(),
                            decoration: InputDecoration(
                              labelText: isVi
                                  ? 'Mật khẩu chính Vault+'
                                  : 'Vault+ master passphrase',
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Symbols.visibility
                                      : Symbols.visibility_off,
                                ),
                              ),
                            ),
                          ),
                          if (safe.lastError != null) ...[
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              localizeVaultPlusError(safe.lastError!, isVi),
                              style:
                                  textTheme.bodySmall?.copyWith(color: ov.error),
                            ),
                          ],
                          const SizedBox(height: OvSpacing.gutterLg),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => context.canPop()
                                      ? context.pop()
                                      : context.go('/vault-plus'),
                                  style: OutlinedButton.styleFrom(
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(isVi ? 'Hủy' : 'Cancel'),
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _submitDelete,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: ov.error,
                                    foregroundColor: ov.onError,
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(Symbols.delete_forever),
                                  label: Text(
                                    isVi
                                        ? 'Xóa vĩnh viễn'
                                        : 'Delete forever',
                                  ),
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
            ],
          ),
        ),
      ),
    );
  }
}
