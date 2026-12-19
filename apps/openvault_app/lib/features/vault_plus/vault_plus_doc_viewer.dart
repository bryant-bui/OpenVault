import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../l10n/l10n_ext.dart';

/// Secure in-RAM viewer for a Vault+ document.
///
/// The decrypted bytes live only in this page's state: they are never
/// written to disk or the gallery, and they are zeroed (together with
/// any rendered PDF pages and the image cache) when the page closes.
/// PDF pages are rendered natively from an anonymous memfd, so no
/// plaintext temp file exists either. Encryption (OVSF v1 /
/// AES-256-GCM) is untouched — this only displays what
/// `downloadEncryptedDocumentRemote` already decrypts.
Future<void> openVaultPlusDocumentViewer(
  BuildContext context, {
  required SafeDocumentItem doc,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => VaultPlusDocViewerPage(doc: doc),
    ),
  );
}

String _t(BuildContext context, String vi, String en) =>
    context.l10n.localeName.startsWith('vi') ? vi : en;

enum _DocKind { image, pdf, text, unsupported }

class VaultPlusDocViewerPage extends ConsumerStatefulWidget {
  const VaultPlusDocViewerPage({super.key, required this.doc});

  final SafeDocumentItem doc;

  @override
  ConsumerState<VaultPlusDocViewerPage> createState() =>
      _VaultPlusDocViewerPageState();
}

class _VaultPlusDocViewerPageState
    extends ConsumerState<VaultPlusDocViewerPage> {
  static const MethodChannel _nativeChannel = MethodChannel(
    'io.openvault.app/native',
  );

  bool _loading = true;
  String? _error;
  bool _canRetry = false;
  Uint8List? _bytes;
  _DocKind _kind = _DocKind.unsupported;
  String? _textContent;

  // PDF state: pages are rendered lazily, one bitmap at a time.
  int? _pdfPageCount;
  int _pdfIndex = 0;
  final Map<int, Uint8List> _pdfPages = <int, Uint8List>{};
  final Set<int> _pdfRendering = <int>{};
  final Map<int, String> _pdfPageErrors = <int, String>{};
  final PageController _pdfPageController = PageController();

  SafeDocumentItem get doc => widget.doc;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pdfPageController.dispose();
    // Wipe every plaintext buffer we hold and drop decoded images so
    // nothing readable survives closing the viewer.
    final bytes = _bytes;
    if (bytes != null) bytes.fillRange(0, bytes.length, 0);
    _bytes = null;
    for (final page in _pdfPages.values) {
      page.fillRange(0, page.length, 0);
    }
    _pdfPages.clear();
    _textContent = null;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    super.dispose();
  }

  _DocKind _detectKind(Uint8List bytes) {
    // Magic bytes first: server metadata may carry a generic MIME type.
    if (bytes.length >= 4 &&
        bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46) {
      // F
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
    setState(() {
      _loading = true;
      _error = null;
      _canRetry = false;
    });

    // Quick notes keep their body in the (encrypted) metadata, so the
    // text is already available without a blob download.
    final note = doc.noteContent;
    if (doc.isQuickNote && note != null && note.isNotEmpty) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _kind = _DocKind.text;
        _textContent = note;
      });
      return;
    }

    // Local-only documents (id `safe-<timestamp>`, created while no
    // remote session existed) never retained their bytes: the import
    // path encrypted them and discarded both plaintext and envelope.
    // Say so honestly instead of pretending to decrypt.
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
      // Render page 1 up front: it also yields the page count and
      // proves the PDF is readable before we drop the spinner.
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

  String get _subtitle {
    final ram = _t(context, 'Chỉ trong RAM', 'RAM only');
    if (_kind == _DocKind.pdf && _pdfPageCount != null) {
      return '${_t(context, 'Trang', 'Page')} ${_pdfIndex + 1}/${_pdfPageCount!} · $ram';
    }
    return ram;
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: ov.surface,
      appBar: AppBar(
        backgroundColor: ov.surface,
        foregroundColor: ov.onSurface,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Symbols.close),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              doc.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium,
            ),
            Text(
              _subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
            ),
          ],
        ),
      ),
      body: SafeArea(child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;

    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: OvSpacing.gutterMd),
            Text(
              _t(
                context,
                'Đang tải và giải mã trong RAM…',
                'Downloading and decrypting in RAM…',
              ),
              style: textTheme.bodyMedium?.copyWith(color: ov.onSurfaceVariant),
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
              Icon(Symbols.lock, size: 40, color: ov.onSurfaceVariant),
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium,
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_canRetry) ...[
                    FilledButton(
                      onPressed: _load,
                      style: FilledButton.styleFrom(
                        backgroundColor: ov.primaryContainer,
                        foregroundColor: ov.onPrimary,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(_t(context, 'Thử lại', 'Retry')),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                  ],
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(_t(context, 'Đóng', 'Close')),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    switch (_kind) {
      case _DocKind.image:
        return InteractiveViewer(
          minScale: 1,
          maxScale: 6,
          child: Center(
            child: Image.memory(
              _bytes!,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => Padding(
                padding: const EdgeInsets.all(OvSpacing.pageMargin),
                child: Text(
                  _t(
                    context,
                    'Không hiển thị được ảnh này (định dạng không được hỗ trợ hoặc tệp hỏng).',
                    'Could not display this image (unsupported format or damaged file).',
                  ),
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium,
                ),
              ),
            ),
          ),
        );
      case _DocKind.pdf:
        final count = _pdfPageCount ?? 0;
        if (count == 0) return const SizedBox.shrink();
        return PageView.builder(
          controller: _pdfPageController,
          itemCount: count,
          onPageChanged: (index) {
            setState(() => _pdfIndex = index);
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
                    ? const CircularProgressIndicator()
                    : Padding(
                        padding: const EdgeInsets.all(OvSpacing.pageMargin),
                        child: Text(
                          pageError,
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium,
                        ),
                      ),
              );
            }
            return InteractiveViewer(
              minScale: 1,
              maxScale: 6,
              child: Center(child: Image.memory(png, fit: BoxFit.contain)),
            );
          },
        );
      case _DocKind.text:
        return SingleChildScrollView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          child: SelectableText(
            _textContent ?? '',
            style: textTheme.bodyMedium,
          ),
        );
      case _DocKind.unsupported:
        final sizeLabel = doc.byteLength >= 1024 * 1024
            ? '${(doc.byteLength / (1024 * 1024)).toStringAsFixed(2)} MB'
            : '${(doc.byteLength / 1024).clamp(0.1, 9999).toStringAsFixed(1)} KB';
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(OvSpacing.pageMargin),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Symbols.description, size: 40, color: ov.onSurfaceVariant),
                const SizedBox(height: OvSpacing.gutterMd),
                Text(
                  _t(
                    context,
                    'Đã giải mã trong RAM ($sizeLabel · ${doc.mimeType}) nhưng app chưa hỗ trợ xem trực tiếp định dạng này. Không có bản rõ nào được ghi ra đĩa hay thư viện ảnh.',
                    'Decrypted in RAM ($sizeLabel · ${doc.mimeType}), but the app cannot display this format yet. No plaintext was written to disk or the gallery.',
                  ),
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        );
    }
  }
}
