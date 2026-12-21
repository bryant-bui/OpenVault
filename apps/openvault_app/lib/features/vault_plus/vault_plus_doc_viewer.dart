import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/platform/native_android_bridge.dart';
import '../../core/theme/ov_theme.dart';
import '../../l10n/l10n_ext.dart';
import '../items/item_shared_widgets.dart';
import 'vault_plus_sheets.dart';
import '../../core/widgets/ov_icon.dart';

/// Immersive RAM-only viewer for Vault+ documents (gallery style).
///
/// Decrypted bytes live only in the page states: never written to
/// disk/gallery/cache files, zeroed on close. Thumbnails come from
/// the existing RAM-only thumbnail cache. Swipe moves between the
/// documents of the current folder/filter/search context; PDF pages
/// swipe vertically so they never fight the document pager. Saving a
/// copy, Share and Print are the only ways plaintext leaves, each
/// only after an explicit unencrypted-copy warning. Share serves
/// the bytes from RAM (no temp file); print goes through the
/// Android print spooler with a generic job name.
Future<void> openVaultPlusDocumentViewer(
  BuildContext context, {
  required SafeDocumentItem doc,
  List<SafeDocumentItem>? documents,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => VaultPlusDocViewerPage(doc: doc, documents: documents),
    ),
  );
}

String _t(BuildContext context, String vi, String en) =>
    context.l10n.localeName.startsWith('vi') ? vi : en;

enum _DocKind { image, pdf, text, unsupported }

enum _ExportAction { save, share, print }

class VaultPlusDocViewerPage extends ConsumerStatefulWidget {
  const VaultPlusDocViewerPage({super.key, required this.doc, this.documents});

  final SafeDocumentItem doc;

  /// Current folder/filter/search context, in list order. Null =
  /// derive from provider state on open.
  final List<SafeDocumentItem>? documents;

  @override
  ConsumerState<VaultPlusDocViewerPage> createState() =>
      _VaultPlusDocViewerPageState();
}

class _VaultPlusDocViewerPageState
    extends ConsumerState<VaultPlusDocViewerPage> {
  late List<SafeDocumentItem> _docs;
  late int _index;
  late final PageController _pageController;
  final ScrollController _filmstripController = ScrollController();
  final Map<int, GlobalKey<_ViewerPageState>> _pageKeys = {};

  bool _barsVisible = true;
  bool _zoomed = false;
  bool _currentReady = false;
  int _quarterTurns = 0;
  int _pdfIndex = 0;
  int? _pdfPageCount;
  _DocKind _currentKind = _DocKind.unsupported;

  // Vertical swipe-to-dismiss (gallery style). Tracked with a passive
  // Listener so horizontal paging, tap, pinch and filmstrip gestures
  // keep their own recognizers; only a clearly vertical drag at fit
  // scale moves the page. Zoomed content pans instead.
  double _dismissOffset = 0;
  bool _dismissDragging = false;
  bool _dismissEligible = false;
  int _dismissPointers = 0;
  Offset? _dismissStart;
  Offset? _dismissLast;
  DateTime? _dismissLastAt;
  double _dismissVelocity = 0;
  int _dismissPdfIndexAtStart = 0;

  void _resetDismiss() {
    _dismissStart = null;
    _dismissLast = null;
    _dismissLastAt = null;
    _dismissEligible = false;
    _dismissVelocity = 0;
    if (_dismissOffset != 0 || _dismissDragging) {
      setState(() {
        _dismissOffset = 0;
        _dismissDragging = false;
      });
    }
  }

  void _onDismissPointerDown(PointerDownEvent event) {
    _dismissPointers++;
    if (_dismissPointers > 1) {
      // Pinch: never dismiss.
      _resetDismiss();
      return;
    }
    _dismissStart = event.position;
    _dismissLast = event.position;
    _dismissLastAt = DateTime.now();
    _dismissVelocity = 0;
    _dismissEligible = false;
    _dismissPdfIndexAtStart = _pdfIndex;
  }

  void _onDismissPointerMove(PointerMoveEvent event) {
    final start = _dismissStart;
    if (start == null || _zoomed || _dismissPointers != 1) return;
    final delta = event.position - start;
    if (!_dismissEligible) {
      if (delta.dy.abs() < 24 || delta.dy.abs() < delta.dx.abs() * 1.2) {
        return;
      }
      // Multi-page PDF: vertical swipe pages through the document.
      // Dismiss only past the edge (down on first page, up on last),
      // or on a single-page PDF.
      if (_currentKind == _DocKind.pdf && (_pdfPageCount ?? 0) > 1) {
        final atFirst = _pdfIndex == 0 && delta.dy > 0;
        final atLast = _pdfIndex >= (_pdfPageCount ?? 1) - 1 && delta.dy < 0;
        if (!atFirst && !atLast) {
          _dismissStart = null;
          return;
        }
      }
      _dismissEligible = true;
    }
    final now = DateTime.now();
    final last = _dismissLast;
    final lastAt = _dismissLastAt;
    if (last != null && lastAt != null) {
      final dt = now.difference(lastAt).inMicroseconds / 1000000;
      if (dt > 0) _dismissVelocity = (event.position.dy - last.dy) / dt;
    }
    _dismissLast = event.position;
    _dismissLastAt = now;
    setState(() {
      _dismissOffset = delta.dy;
      _dismissDragging = true;
    });
  }

  void _onDismissPointerEnd(PointerEvent event) {
    if (_dismissPointers > 0) _dismissPointers--;
    if (!_dismissEligible) {
      _dismissStart = null;
      return;
    }
    final offset = _dismissOffset;
    final shouldDismiss =
        offset.abs() > 110 ||
        (_dismissVelocity.abs() > 700 &&
            _dismissVelocity.sign == offset.sign &&
            offset.abs() > 40);
    _dismissStart = null;
    _dismissEligible = false;
    if (shouldDismiss) {
      Navigator.of(context).maybePop();
      return;
    }
    // Snap back; restore the PDF page if the drag nudged it.
    setState(() {
      _dismissOffset = 0;
      _dismissDragging = false;
    });
    if (_currentKind == _DocKind.pdf && _pdfIndex != _dismissPdfIndexAtStart) {
      _currentPage?.goToPdfPage(_dismissPdfIndexAtStart);
    }
  }

  @override
  void initState() {
    super.initState();
    final provided = widget.documents;
    if (provided != null &&
        provided.isNotEmpty &&
        provided.any((d) => d.id == widget.doc.id)) {
      _docs = List.of(provided);
    } else {
      final safe = ref.read(vaultPlusStateProvider);
      final filtered = safe.filteredDocuments;
      if (filtered.any((d) => d.id == widget.doc.id)) {
        _docs = List.of(filtered);
      } else if (safe.documents.any((d) => d.id == widget.doc.id)) {
        _docs = List.of(safe.documents);
      } else {
        _docs = [widget.doc];
      }
    }
    _index = _docs.indexWhere((d) => d.id == widget.doc.id);
    if (_index < 0) _index = 0;
    _pageController = PageController(initialPage: _index);
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollFilmstrip());
  }

  @override
  void dispose() {
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    // Restore dark icons immediately on the way back to the light
    // Vault+/Kho surface; the app-level AnnotatedRegion agrees.
    SystemChrome.setSystemUIOverlayStyle(ovLightSurfaceOverlayStyle);
    _pageController.dispose();
    _filmstripController.dispose();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    super.dispose();
  }

  GlobalKey<_ViewerPageState> _keyFor(int i) =>
      _pageKeys.putIfAbsent(i, () => GlobalKey<_ViewerPageState>());

  _ViewerPageState? get _currentPage => _keyFor(_index).currentState;

  SafeDocumentItem _currentDoc(VaultPlusState safe) {
    final id = _docs[_index].id;
    for (final d in safe.documents) {
      if (d.id == id) return d;
    }
    return _docs[_index];
  }

  void _scrollFilmstrip() {
    if (!_filmstripController.hasClients) return;
    final width = MediaQuery.sizeOf(context).width;
    final target = (_index * 62.0 + 31 - width / 2).clamp(
      0.0,
      _filmstripController.position.maxScrollExtent,
    );
    _filmstripController.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  void _goTo(int i) {
    if (i < 0 || i >= _docs.length || i == _index) return;
    _pageController.animateToPage(
      i,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleFavorite(SafeDocumentItem doc) async {
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .toggleFavoriteDocument(doc.id);
    if (!ok && mounted) {
      _snack(
        _t(
          context,
          'Không đồng bộ được yêu thích. Kiểm tra kết nối rồi thử lại.',
          'Could not sync favourite. Check your connection and try again.',
        ),
      );
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_t(context, 'Huỷ', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700)
                : null,
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  String get _currentKindName => switch (_currentKind) {
    _DocKind.pdf => 'pdf',
    _DocKind.image => 'image',
    _DocKind.text => 'text',
    _DocKind.unsupported => 'unsupported',
  };

  /// Unsupported formats can still be shared/saved as-is; only
  /// Print is gated. A password-protected PDF never becomes ready,
  /// so share/print stay disabled for it like save-copy.
  bool get _canPrint =>
      _currentReady && VaultPlusExport.isPrintableKind(_currentKindName);

  /// Shared guard for save-copy / Share / Print: the current
  /// document must be decrypted and ready, then the user confirms
  /// an action-specific unencrypted-copy warning. Returns the
  /// RAM bytes (shared LRU reference for real documents: never
  /// zero or mutate it here; native/channel copies are wiped
  /// natively) with the effective MIME type and export name.
  Future<({Uint8List bytes, String mimeType, String fileName})?> _prepareExport(
    SafeDocumentItem doc,
    _ExportAction action,
  ) async {
    final bytes = _currentPage?.plainBytes;
    if (!_currentReady || bytes == null || bytes.isEmpty) {
      _snack(switch (action) {
        _ExportAction.save => _t(
          context,
          'Tài liệu chưa sẵn sàng để lưu bản sao.',
          'Document is not ready to save a copy yet.',
        ),
        _ExportAction.share => _t(
          context,
          'Tài liệu chưa sẵn sàng để chia sẻ.',
          'Document is not ready to share yet.',
        ),
        _ExportAction.print => _t(
          context,
          'Tài liệu chưa sẵn sàng để in.',
          'Document is not ready to print yet.',
        ),
      });
      return null;
    }
    if (action == _ExportAction.print &&
        !VaultPlusExport.isPrintableKind(_currentKindName)) {
      _snack(
        _t(
          context,
          'Định dạng này chưa in trực tiếp được. Bạn vẫn có thể chia sẻ hoặc lưu bản sao.',
          'This format cannot be printed directly yet. You can still share it or save a copy.',
        ),
      );
      return null;
    }
    final confirmed = await _confirm(
      title: switch (action) {
        _ExportAction.save => _t(
          context,
          'Lưu bản sao không mã hoá?',
          'Save unencrypted copy?',
        ),
        _ExportAction.share => _t(
          context,
          'Chia sẻ bản không mã hoá?',
          'Share unencrypted copy?',
        ),
        _ExportAction.print => _t(
          context,
          'In bản không mã hoá?',
          'Print unencrypted copy?',
        ),
      },
      body: switch (action) {
        _ExportAction.save => _t(
          context,
          'Bản sao sẽ rời Vault+ ở dạng không mã hoá và nằm ngoài sự bảo vệ của Vault+. Chỉ lưu ở nơi bạn tin cậy.',
          'The copy will leave Vault+ unencrypted, outside Vault+ protection. Only save it somewhere you trust.',
        ),
        _ExportAction.share => _t(
          context,
          'Bản sao sẽ rời Vault+ ở dạng không mã hoá. Ứng dụng và người nhận nằm ngoài sự kiểm soát của OpenVault, có thể lưu hoặc chuyển tiếp bản sao. Chỉ chia sẻ với nơi bạn tin cậy.',
          'The copy will leave Vault+ unencrypted. The receiving app and recipient are outside OpenVault control and may keep or forward it. Only share with somewhere you trust.',
        ),
        _ExportAction.print => _t(
          context,
          'Bản in sẽ rời Vault+ ở dạng không mã hoá và đi qua hệ thống in của Android cùng máy in, nằm ngoài sự kiểm soát của OpenVault. Chỉ in ở máy in bạn tin cậy.',
          'The printout will leave Vault+ unencrypted and pass through the Android print system and printer, outside OpenVault control. Only print on a printer you trust.',
        ),
      },
      confirmLabel: _t(context, 'Tiếp tục', 'Continue'),
    );
    if (!confirmed || !mounted) return null;
    final mimeType = VaultPlusExport.effectiveMimeType(
      bytes: bytes,
      declaredMimeType: doc.mimeType,
      isQuickNote: doc.isQuickNote,
    );
    return (
      bytes: bytes,
      mimeType: mimeType,
      fileName: VaultPlusExport.exportFileName(
        fileName: doc.fileName,
        title: doc.title,
        mimeType: mimeType,
      ),
    );
  }

  String _exportErrorMessage(String code, _ExportAction action) {
    return switch (code) {
      'share_unsupported_api' => _t(
        context,
        'Chia sẻ cần Android 11 trở lên để không phải tạo tệp tạm không mã hoá.',
        'Sharing needs Android 11 or newer so no unencrypted temp file is created.',
      ),
      'export_too_large' => _t(
        context,
        'Tài liệu vượt giới hạn 5 MB cho chia sẻ/in.',
        'This document exceeds the 5 MB limit for sharing/printing.',
      ),
      'print_decode_failed' => _t(
        context,
        'Thiết bị không giải mã được ảnh này để in. Định dạng có thể không được hỗ trợ trên máy này.',
        'This device could not decode the image for printing. The format may be unsupported on this device.',
      ),
      'print_password' => _t(
        context,
        'PDF này có mật khẩu nên chưa in được.',
        'This PDF is password-protected and cannot be printed yet.',
      ),
      'print_invalid_pdf' => _t(
        context,
        'Không đọc được tệp PDF này để in.',
        'Could not read this PDF file for printing.',
      ),
      'print_unsupported_kind' => _t(
        context,
        'Định dạng này chưa in trực tiếp được.',
        'This format cannot be printed directly yet.',
      ),
      _ =>
        action == _ExportAction.share
            ? _t(
                context,
                'Không chia sẻ được tài liệu.',
                'Could not share the document.',
              )
            : _t(
                context,
                'Không in được tài liệu.',
                'Could not print the document.',
              ),
    };
  }

  Future<void> _saveCopy(SafeDocumentItem doc) async {
    final prepared = await _prepareExport(doc, _ExportAction.save);
    if (prepared == null || !mounted) return;
    try {
      final location = await getSaveLocation(suggestedName: prepared.fileName);
      if (location == null) return;
      await XFile.fromData(
        Uint8List.fromList(prepared.bytes),
        mimeType: prepared.mimeType,
      ).saveTo(location.path);
      if (!mounted) return;
      _snack(_t(context, 'Đã lưu bản sao.', 'Copy saved.'));
    } catch (_) {
      if (!mounted) return;
      _snack(
        _t(context, 'Không lưu được bản sao.', 'Could not save the copy.'),
      );
    }
  }

  Future<void> _share(SafeDocumentItem doc) async {
    final prepared = await _prepareExport(doc, _ExportAction.share);
    if (prepared == null || !mounted) return;
    final error = await NativeAndroidBridge.shareDocument(
      bytes: prepared.bytes,
      fileName: prepared.fileName,
      mimeType: prepared.mimeType,
    );
    if (error != null && mounted) {
      _snack(_exportErrorMessage(error, _ExportAction.share));
    }
  }

  Future<void> _print(SafeDocumentItem doc) async {
    final prepared = await _prepareExport(doc, _ExportAction.print);
    if (prepared == null || !mounted) return;
    final error = await NativeAndroidBridge.printDocument(
      bytes: prepared.bytes,
      // Generic on purpose: the document title never reaches the
      // print spooler (native job name is fixed the same way).
      fileName: 'OpenVault document',
      mimeType: prepared.mimeType,
      kind: _currentKindName,
    );
    if (error != null && mounted) {
      _snack(_exportErrorMessage(error, _ExportAction.print));
    }
  }

  Future<void> _delete(SafeDocumentItem doc) async {
    final confirmed = await _confirm(
      title: _t(context, 'Xoá tài liệu này?', 'Delete this document?'),
      body: _t(
        context,
        '“${doc.title}” sẽ bị xoá khỏi Vault+ trên máy chủ. Không khôi phục được.',
        '“${doc.title}” will be deleted from Vault+ on the server. This cannot be undone.',
      ),
      confirmLabel: _t(context, 'Xoá', 'Delete'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .syncDeleteDocument(doc.id);
    if (!mounted) return;
    if (!ok) {
      _snack(
        _t(
          context,
          'Không xoá được tài liệu. Kiểm tra kết nối rồi thử lại.',
          'Could not delete the document. Check your connection and try again.',
        ),
      );
      return;
    }
    setState(() {
      _docs.removeAt(_index);
      _pageKeys.clear();
      if (_index >= _docs.length) _index = _docs.length - 1;
      _zoomed = false;
      _quarterTurns = 0;
      _currentReady = false;
    });
    if (_docs.isEmpty) {
      Navigator.of(context).pop();
    } else {
      _pageController.jumpToPage(_index);
      _scrollFilmstrip();
    }
  }

  void _showInfo(SafeDocumentItem doc) {
    final sizeLabel = doc.byteLength >= 1024 * 1024
        ? '${(doc.byteLength / (1024 * 1024)).toStringAsFixed(2)} MB'
        : '${(doc.byteLength / 1024).clamp(0.1, 9999).toStringAsFixed(1)} KB';
    showItemGlassSheet<void>(
      context: context,
      builder: (ctx) {
        final ov = ctx.ov;
        final textTheme = Theme.of(ctx).textTheme;
        Widget row(String label, String value) => Padding(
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
                  style: textTheme.bodyMedium,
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
                OvIcon(Symbols.info, color: ov.primary),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Text(
                    _t(ctx, 'Thông tin tài liệu', 'Document info'),
                    style: textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const OvIcon(Symbols.close),
                ),
              ],
            ),
            row(_t(ctx, 'Tên', 'Name'), doc.title),
            itemHairlineDivider(ov),
            row(_t(ctx, 'Loại', 'Type'), doc.mimeType),
            itemHairlineDivider(ov),
            row(_t(ctx, 'Dung lượng', 'Size'), sizeLabel),
            itemHairlineDivider(ov),
            row(_t(ctx, 'Ngày tạo', 'Created'), doc.createdAt),
            itemHairlineDivider(ov),
            row(
              _t(ctx, 'Thư mục', 'Folder'),
              doc.folderId ?? _t(ctx, 'Gốc Vault+', 'Vault+ root'),
            ),
            itemHairlineDivider(ov),
            row(
              _t(ctx, 'Yêu thích', 'Favourite'),
              doc.isFavorite ? _t(ctx, 'Có', 'Yes') : _t(ctx, 'Không', 'No'),
            ),
            itemHairlineDivider(ov),
            row(
              _t(ctx, 'Nhãn', 'Labels'),
              doc.labels.isEmpty
                  ? _t(ctx, 'Chưa gắn', 'None')
                  : doc.labels.map((l) => l.name).join(', '),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final safe = ref.watch(vaultPlusStateProvider);
    final doc = _currentDoc(safe);
    final textTheme = Theme.of(context).textTheme;
    final subtitle = _currentKind == _DocKind.pdf && _pdfPageCount != null
        ? '${_t(context, 'Trang', 'Page')} ${_pdfIndex + 1}/${_pdfPageCount!} · '
              '${_t(context, 'Không lưu tạm', 'Not saved')}'
        : '${_index + 1}/${_docs.length} · '
              '${_t(context, 'Không lưu tạm', 'Not saved')}';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Black viewer: white icons while open; dispose/pop restores
      // the light-surface dark icons.
      value: ovDarkSurfaceOverlayStyle,
      child: Scaffold(
        backgroundColor: Colors.black.withValues(
          alpha: 1 - (_dismissOffset.abs() / 320).clamp(0.0, 0.65),
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              onPointerDown: _onDismissPointerDown,
              onPointerMove: _onDismissPointerMove,
              onPointerUp: _onDismissPointerEnd,
              onPointerCancel: _onDismissPointerEnd,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: _dismissOffset),
                duration: _dismissDragging
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                builder: (context, offset, child) => Transform.translate(
                  offset: Offset(0, offset),
                  child: Transform.scale(
                    scale: 1 - (offset.abs() / 2400).clamp(0.0, 0.07),
                    child: child,
                  ),
                ),
                child: PageView.builder(
                  controller: _pageController,
                  physics: _zoomed
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  itemCount: _docs.length,
                  onPageChanged: (i) {
                    setState(() {
                      _index = i;
                      _zoomed = false;
                      _quarterTurns = 0;
                      _currentReady = false;
                      _pdfIndex = 0;
                      _pdfPageCount = null;
                    });
                    _scrollFilmstrip();
                  },
                  itemBuilder: (context, i) => _ViewerPage(
                    key: _keyFor(i),
                    doc: _docs[i],
                    quarterTurns: i == _index ? _quarterTurns : 0,
                    dismissActive: _dismissDragging,
                    onTap: () => setState(() => _barsVisible = !_barsVisible),
                    onZoomChanged: (zoomed) {
                      if (i == _index && _zoomed != zoomed) {
                        setState(() => _zoomed = zoomed);
                      }
                    },
                    onReady: (kind) {
                      if (i == _index && mounted) {
                        setState(() {
                          _currentReady = true;
                          _currentKind = kind;
                        });
                      }
                    },
                    onPdfChanged: (index, count) {
                      if (i == _index && mounted) {
                        setState(() {
                          _pdfIndex = index;
                          _pdfPageCount = count;
                        });
                      }
                    },
                  ),
                ),
              ),
            ),
            // Top bar
            AnimatedOpacity(
              opacity: _barsVisible
                  ? 1 - (_dismissOffset.abs() / 260).clamp(0.0, 1.0)
                  : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !_barsVisible,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: _t(context, 'Quay lại', 'Back'),
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const OvIcon(
                              Symbols.arrow_back,
                              color: Colors.white,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  doc.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                                Row(
                                  children: [
                                    const OvIcon(
                                      Symbols.lock,
                                      size: 13,
                                      color: Colors.white70,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (doc.isOfflineReady)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: OvIcon(
                                Symbols.cloud_done,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          IconButton(
                            tooltip: _t(context, 'Yêu thích', 'Favourite'),
                            onPressed: () => unawaited(_toggleFavorite(doc)),
                            icon: OvIcon(
                              Symbols.star,
                              fill: doc.isFavorite ? 1.0 : 0.0,
                              color: doc.isFavorite
                                  ? const Color(0xFFF59E0B)
                                  : Colors.white,
                            ),
                          ),
                          IconButton(
                            tooltip: _t(context, 'Thông tin', 'Info'),
                            onPressed: () => _showInfo(doc),
                            icon: const OvIcon(
                              Symbols.info,
                              color: Colors.white,
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: _t(context, 'Thêm', 'More'),
                            icon: const OvIcon(
                              Symbols.more_vert,
                              color: Colors.white,
                            ),
                            onSelected: (value) {
                              switch (value) {
                                case 'rename':
                                  showVaultPlusRenameDocSheet(
                                    context,
                                    ref: ref,
                                    doc: doc,
                                  );
                                case 'labels':
                                  showVaultPlusLabelSheet(
                                    context,
                                    ref: ref,
                                    doc: doc,
                                  );
                                case 'move':
                                  showVaultPlusMoveFolderSheet(
                                    context,
                                    ref: ref,
                                    doc: doc,
                                  );
                                case 'offline':
                                  unawaited(
                                    ref
                                        .read(vaultPlusStateProvider.notifier)
                                        .toggleOfflineDocument(doc.id),
                                  );
                                case 'share':
                                  unawaited(_share(doc));
                                case 'print':
                                  unawaited(_print(doc));
                                case 'save':
                                  unawaited(_saveCopy(doc));
                                case 'delete':
                                  unawaited(_delete(doc));
                              }
                            },
                            itemBuilder: (context) => [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text(_t(context, 'Đổi tên', 'Rename')),
                              ),
                              PopupMenuItem(
                                value: 'labels',
                                child: Text(_t(context, 'Gắn nhãn', 'Labels')),
                              ),
                              PopupMenuItem(
                                value: 'move',
                                child: Text(
                                  _t(
                                    context,
                                    'Chuyển thư mục',
                                    'Move to folder',
                                  ),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'offline',
                                child: Text(
                                  doc.isOfflineReady
                                      ? _t(
                                          context,
                                          'Bỏ lưu ngoại tuyến',
                                          'Remove offline copy',
                                        )
                                      : _t(
                                          context,
                                          'Lưu ngoại tuyến',
                                          'Save offline',
                                        ),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'share',
                                enabled: _currentReady,
                                child: Row(
                                  children: [
                                    OvIcon(
                                      Symbols.share,
                                      size: 20,
                                      color: _currentReady
                                          ? null
                                          : Theme.of(context).disabledColor,
                                    ),
                                    const SizedBox(width: 12),
                                    Text(_t(context, 'Chia sẻ…', 'Share…')),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'print',
                                enabled: _canPrint,
                                child: Row(
                                  children: [
                                    OvIcon(
                                      Symbols.print,
                                      size: 20,
                                      color: _canPrint
                                          ? null
                                          : Theme.of(context).disabledColor,
                                    ),
                                    const SizedBox(width: 12),
                                    Text(_t(context, 'In…', 'Print…')),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'save',
                                enabled: _currentReady,
                                child: Text(
                                  _t(context, 'Lưu bản sao…', 'Save a copy…'),
                                ),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  _t(context, 'Xoá', 'Delete'),
                                  style: const TextStyle(color: Colors.red),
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
            // Bottom bar: PDF nav + filmstrip + actions
            AnimatedOpacity(
              opacity: _barsVisible
                  ? 1 - (_dismissOffset.abs() / 260).clamp(0.0, 1.0)
                  : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !_barsVisible,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_currentKind == _DocKind.pdf &&
                              (_pdfPageCount ?? 0) > 1)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  tooltip: _t(
                                    context,
                                    'Trang trước',
                                    'Previous page',
                                  ),
                                  onPressed: _pdfIndex > 0
                                      ? () => _currentPage?.goToPdfPage(
                                          _pdfIndex - 1,
                                        )
                                      : null,
                                  icon: const OvIcon(
                                    Symbols.chevron_left,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  '${_pdfIndex + 1} / ${_pdfPageCount!}',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                                IconButton(
                                  tooltip: _t(
                                    context,
                                    'Trang sau',
                                    'Next page',
                                  ),
                                  onPressed:
                                      _pdfIndex + 1 < (_pdfPageCount ?? 0)
                                      ? () => _currentPage?.goToPdfPage(
                                          _pdfIndex + 1,
                                        )
                                      : null,
                                  icon: const OvIcon(
                                    Symbols.chevron_right,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          if (_docs.length > 1)
                            SizedBox(
                              height: 62,
                              child: ListView.builder(
                                controller: _filmstripController,
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                itemCount: _docs.length,
                                itemBuilder: (context, i) {
                                  final selected = i == _index;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: GestureDetector(
                                      onTap: () => _goTo(i),
                                      child: Container(
                                        width: 50,
                                        height: 50,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: selected
                                                ? Colors.white
                                                : Colors.white24,
                                            width: selected ? 2 : 1,
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                          child: _FilmstripThumb(doc: _docs[i]),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          if (doc.labels.isNotEmpty)
                            SizedBox(
                              height: 34,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                children: [
                                  for (final label in doc.labels)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        onTap: () {
                                          final n = ref.read(
                                            vaultPlusStateProvider.notifier,
                                          );
                                          n.setSelectedFolder(null);
                                          n.setSelectedLabel(label.name);
                                          Navigator.of(context).pop();
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Color(label.colorValue)
                                                .withValues(alpha: 0.85),
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 7,
                                                height: 7,
                                                decoration: const BoxDecoration(
                                                  color: Colors.white,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                      maxWidth: 120,
                                                    ),
                                                child: Text(
                                                  label.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          Row(
                            children: [
                              _BottomAction(
                                icon: Symbols.star,
                                iconFill: doc.isFavorite ? 1.0 : 0.0,
                                iconColor: doc.isFavorite
                                    ? const Color(0xFFF59E0B)
                                    : Colors.white,
                                label: _t(context, 'Yêu thích', 'Favourite'),
                                onTap: () => unawaited(_toggleFavorite(doc)),
                              ),
                              _BottomAction(
                                icon: Symbols.label,
                                label: _t(context, 'Gắn nhãn', 'Labels'),
                                onTap: () => showVaultPlusLabelSheet(
                                  context,
                                  ref: ref,
                                  doc: doc,
                                ),
                              ),
                              if (_currentKind == _DocKind.image)
                                _BottomAction(
                                  icon: Symbols.rotate_right,
                                  label: _t(context, 'Xoay', 'Rotate'),
                                  onTap: () => setState(
                                    () =>
                                        _quarterTurns = (_quarterTurns + 1) % 4,
                                  ),
                                ),
                              _BottomAction(
                                icon: Symbols.download,
                                label: _t(context, 'Lưu bản sao', 'Save copy'),
                                onTap: _currentReady
                                    ? () => unawaited(_saveCopy(doc))
                                    : null,
                              ),
                              _BottomAction(
                                icon: Symbols.share,
                                label: _t(context, 'Chia sẻ', 'Share'),
                                onTap: _currentReady
                                    ? () => unawaited(_share(doc))
                                    : null,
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
          ],
        ),
      ),
    );
  }
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconFill = 0.0,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double iconFill;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              OvIcon(
                icon,
                size: 22,
                fill: iconFill,
                color: enabled ? iconColor : Colors.white38,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  color: enabled ? Colors.white : Colors.white38,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Filmstrip thumbnail from the RAM-only thumbnail cache; falls back
/// to a type icon. Never writes plaintext to disk.
class _FilmstripThumb extends ConsumerStatefulWidget {
  const _FilmstripThumb({required this.doc});

  final SafeDocumentItem doc;

  @override
  ConsumerState<_FilmstripThumb> createState() => _FilmstripThumbState();
}

class _FilmstripThumbState extends ConsumerState<_FilmstripThumb> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_FilmstripThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.doc.id != widget.doc.id) {
      _bytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    final bytes = await ref
        .read(vaultPlusStateProvider.notifier)
        .downloadSafeThumbnail(widget.doc);
    if (!mounted || bytes == null) return;
    setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) {
      return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
    }
    final doc = widget.doc;
    final icon = doc.isPdf
        ? Symbols.picture_as_pdf
        : doc.isImage
        ? Symbols.image
        : doc.isQuickNote
        ? Symbols.sticky_note_2
        : Symbols.description;
    return ColoredBox(
      color: Colors.white12,
      child: OvIcon(icon, size: 22, color: Colors.white70),
    );
  }
}

/// One document page in the viewer pager. Owns its decrypted bytes
/// and zeroes them on dispose; neighbouring pages built by the
/// pager are the only extra plaintext held, all RAM-only.
class _ViewerPage extends ConsumerStatefulWidget {
  const _ViewerPage({
    super.key,
    required this.doc,
    required this.quarterTurns,
    required this.dismissActive,
    required this.onTap,
    required this.onZoomChanged,
    required this.onReady,
    required this.onPdfChanged,
  });

  final SafeDocumentItem doc;
  final int quarterTurns;
  final bool dismissActive;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoomChanged;
  final ValueChanged<_DocKind> onReady;
  final void Function(int index, int? count) onPdfChanged;

  @override
  ConsumerState<_ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends ConsumerState<_ViewerPage> {
  static const MethodChannel _nativeChannel = MethodChannel(
    'io.openvault.app/native',
  );

  bool _loading = true;
  String? _error;
  bool _canRetry = false;
  Uint8List? _bytes;
  _DocKind _kind = _DocKind.unsupported;
  String? _textContent;

  int? _pdfPageCount;
  int _pdfIndex = 0;
  final Map<int, Uint8List> _pdfPages = <int, Uint8List>{};
  final Set<int> _pdfRendering = <int>{};
  final Map<int, String> _pdfPageErrors = <int, String>{};
  final PageController _pdfPageController = PageController();
  final TransformationController _transformController =
      TransformationController();
  TapDownDetails? _doubleTapDetails;

  SafeDocumentItem get doc => widget.doc;

  /// Plaintext for explicit save-copy / Share / Print only.
  /// Real documents return the shared RAM-LRU reference:
  /// callers must never zero or mutate it.
  Uint8List? get plainBytes {
    if (_bytes != null) return _bytes;
    final note = doc.noteContent;
    if (doc.isQuickNote && note != null && note.isNotEmpty) {
      return Uint8List.fromList(utf8.encode(note));
    }
    return null;
  }

  void goToPdfPage(int page) {
    if (_pdfPageCount == null || page < 0 || page >= _pdfPageCount!) return;
    _pdfPageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    _transformController.addListener(_onTransformChanged);
    _load();
  }

  @override
  void dispose() {
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    _pdfPageController.dispose();
    // Decrypted bytes belong to the repository RAM LRU (zeroed on
    // Vault+ lock/sign-out); do not zero them here or reopening the
    // same document would read wiped memory.
    _bytes = null;
    for (final page in _pdfPages.values) {
      page.fillRange(0, page.length, 0);
    }
    _pdfPages.clear();
    _textContent = null;
    super.dispose();
  }

  void _onTransformChanged() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    widget.onZoomChanged(scale > 1.05);
  }

  void _handleDoubleTap() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    if (scale > 1.05) {
      _transformController.value = Matrix4.identity();
      return;
    }
    final position = _doubleTapDetails?.localPosition ?? Offset.zero;
    const targetScale = 2.5;
    _transformController.value = Matrix4.identity()
      ..translateByDouble(
        -position.dx * (targetScale - 1),
        -position.dy * (targetScale - 1),
        0,
        1,
      )
      ..scaleByDouble(targetScale, targetScale, targetScale, 1);
  }

  _DocKind _detectKind(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46) {
      return _DocKind.pdf;
    }
    final isJpeg =
        bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF;
    final isPng =
        bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    final isGif =
        bytes.length >= 4 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38;
    final isWebp =
        bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50;
    if (isJpeg || isPng || isGif || isWebp || doc.isImage) {
      return _DocKind.image;
    }
    if (doc.isPdf) return _DocKind.pdf;
    if (doc.mimeType.startsWith('text/') ||
        doc.mimeType == 'application/json') {
      return _DocKind.text;
    }
    return _DocKind.unsupported;
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _canRetry = false;
      });
    }
    final note = doc.noteContent;
    if (doc.isQuickNote && note != null && note.isNotEmpty) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _kind = _DocKind.text;
        _textContent = note;
      });
      widget.onReady(_kind);
      return;
    }
    if (doc.id.startsWith('safe-')) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _t(
          context,
          'Tệp này chỉ được tạo cục bộ trên máy và nội dung không còn được giữ lại, nên không thể hiển thị. Hãy nhập lại tệp khi đã kết nối máy chủ để lưu bản mã hoá lên Vault+.',
          'This file was created locally only and its content was not retained, so it cannot be displayed. Re-import it while connected to the server so the encrypted copy is stored in Vault+.',
        );
      });
      return;
    }
    final bytes = await ref
        .read(vaultPlusStateProvider.notifier)
        .downloadEncryptedDocumentRemote(doc.id);
    if (!mounted) {
      if (bytes != null) bytes.fillRange(0, bytes.length, 0);
      return;
    }
    if (bytes == null || bytes.isEmpty) {
      final err = ref.read(vaultPlusStateProvider).lastError;
      setState(() {
        _loading = false;
        _canRetry = true;
        _error = err == 'safe_locked'
            ? _t(
                context,
                'Vault+ đang khoá. Hãy mở khoá Vault+ rồi thử lại.',
                'Vault+ is locked. Unlock Vault+ and try again.',
              )
            : _t(
                context,
                'Không tải/giải mã được tệp.${err == null ? '' : ' ($err)'}',
                'Could not download/decrypt the file.${err == null ? '' : ' ($err)'}',
              );
      });
      return;
    }
    final kind = _detectKind(bytes);
    setState(() {
      _bytes = bytes;
      _kind = kind;
      if (kind == _DocKind.text) {
        _textContent = utf8.decode(bytes, allowMalformed: true);
      }
    });
    if (kind == _DocKind.pdf) {
      final ok = await _renderPdfPage(0);
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _loading = false;
          _canRetry = true;
          _error =
              _pdfPageErrors[0] ??
              _t(
                context,
                'Không đọc được tệp PDF này.',
                'Could not read this PDF file.',
              );
        });
        return;
      }
    }
    if (!mounted) return;
    setState(() => _loading = false);
    widget.onReady(_kind);
  }

  Future<bool> _renderPdfPage(int page) async {
    final bytes = _bytes;
    if (bytes == null || _pdfPages.containsKey(page)) return true;
    if (_pdfRendering.contains(page)) return false;
    _pdfRendering.add(page);
    try {
      final result = await _nativeChannel.invokeMapMethod<String, dynamic>(
        'renderPdfPage',
        <String, dynamic>{'bytes': bytes, 'page': page, 'targetWidth': 1600},
      );
      final png = result?['png'];
      final count = result?['pageCount'];
      if (png is! Uint8List || count is! int) {
        throw PlatformException(code: 'pdf_render_failed');
      }
      if (!mounted) {
        png.fillRange(0, png.length, 0);
        return false;
      }
      setState(() {
        _pdfPageCount = count;
        _pdfPages[page] = png;
        _pdfPageErrors.remove(page);
      });
      widget.onPdfChanged(_pdfIndex, _pdfPageCount);
      return true;
    } on PlatformException catch (e) {
      if (!mounted) return false;
      setState(() {
        _pdfPageErrors[page] = switch (e.code) {
          'pdf_unsupported_api' => _t(
            context,
            'Thiết bị Android này quá cũ để hiển thị PDF trong app (cần Android 11 trở lên). Tệp vẫn được mã hoá an toàn.',
            'This Android device is too old to display PDFs in-app (Android 11+ required). The file stays safely encrypted.',
          ),
          'pdf_password' => _t(
            context,
            'Tệp PDF có mật khẩu riêng, app không mở được.',
            'This PDF is password-protected and cannot be opened in-app.',
          ),
          'pdf_invalid' => _t(
            context,
            'Tệp PDF bị hỏng hoặc không đúng định dạng.',
            'The PDF file is damaged or not a valid PDF.',
          ),
          _ => _t(
            context,
            'Không hiển thị được trang PDF này.',
            'Could not render this PDF page.',
          ),
        };
      });
      return false;
    } catch (_) {
      if (!mounted) return false;
      setState(() {
        _pdfPageErrors[page] = _t(
          context,
          'Không hiển thị được trang PDF này.',
          'Could not render this PDF page.',
        );
      });
      return false;
    } finally {
      _pdfRendering.remove(page);
    }
  }

  Widget _zoomable(Widget child) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onDoubleTapDown: (details) => _doubleTapDetails = details,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _transformController,
        minScale: 1,
        maxScale: 6,
        child: Center(child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: OvSpacing.gutterMd),
            Text(
              _t(context, 'Đang mở tài liệu…', 'Opening document…'),
              style: textTheme.bodyMedium?.copyWith(color: Colors.white70),
            ),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const OvIcon(Symbols.lock, size: 40, color: Colors.white70),
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(color: Colors.white),
              ),
              if (_canRetry) ...[
                const SizedBox(height: OvSpacing.gutterLg),
                FilledButton(
                  onPressed: _load,
                  child: Text(_t(context, 'Thử lại', 'Retry')),
                ),
              ],
            ],
          ),
        ),
      );
    }
    switch (_kind) {
      case _DocKind.image:
        return _zoomable(
          RotatedBox(
            quarterTurns: widget.quarterTurns,
            child: Image.memory(
              _bytes!,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) => Padding(
                padding: const EdgeInsets.all(OvSpacing.pageMargin),
                child: Text(
                  _t(
                    context,
                    'Không hiển thị được ảnh này (định dạng không được hỗ trợ hoặc tệp hỏng).',
                    'Could not display this image (unsupported format or damaged file).',
                  ),
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(color: Colors.white),
                ),
              ),
            ),
          ),
        );
      case _DocKind.pdf:
        final count = _pdfPageCount ?? 0;
        if (count == 0) return const SizedBox.shrink();
        // Vertical paging: horizontal swipe stays document-to-document.
        return PageView.builder(
          controller: _pdfPageController,
          physics: widget.dismissActive
              ? const NeverScrollableScrollPhysics()
              : null,
          scrollDirection: Axis.vertical,
          itemCount: count,
          onPageChanged: (index) {
            setState(() => _pdfIndex = index);
            widget.onPdfChanged(index, _pdfPageCount);
            _renderPdfPage(index);
          },
          itemBuilder: (context, index) {
            final png = _pdfPages[index];
            if (png == null) {
              final pageError = _pdfPageErrors[index];
              if (pageError == null && !_pdfRendering.contains(index)) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _renderPdfPage(index);
                });
              }
              return Center(
                child: pageError == null
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Padding(
                        padding: const EdgeInsets.all(OvSpacing.pageMargin),
                        child: Text(
                          pageError,
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
              );
            }
            return _zoomable(Image.memory(png, fit: BoxFit.contain));
          },
        );
      case _DocKind.text:
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 96, 20, 140),
            child: SelectableText(
              _textContent ?? '',
              style: textTheme.bodyMedium?.copyWith(color: Colors.white),
            ),
          ),
        );
      case _DocKind.unsupported:
        final sizeLabel = doc.byteLength >= 1024 * 1024
            ? '${(doc.byteLength / (1024 * 1024)).toStringAsFixed(2)} MB'
            : '${(doc.byteLength / 1024).clamp(0.1, 9999).toStringAsFixed(1)} KB';
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(OvSpacing.pageMargin),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const OvIcon(
                    Symbols.description,
                    size: 40,
                    color: Colors.white70,
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Text(
                    _t(
                      context,
                      'App chưa hỗ trợ xem trực tiếp định dạng này ($sizeLabel · ${doc.mimeType}).',
                      'The app cannot display this format yet ($sizeLabel · ${doc.mimeType}).',
                    ),
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        );
    }
  }
}
