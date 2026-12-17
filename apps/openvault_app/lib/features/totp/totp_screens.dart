import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../core/widgets/totp_countdown_ring.dart';
import '../../l10n/app_localizations.dart';
import '../items/item_shared_widgets.dart';

String _normalizeTotpInput(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.toLowerCase().startsWith('otpauth://')
      ? trimmed
      : 'otpauth://totp/Account?secret=${Uri.encodeComponent(trimmed)}';
}

String? _tryTotpCodeFor(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  try {
    final res = RustCryptoBridge.instance.generateTotp(
      trimmed,
      DateTime.now().millisecondsSinceEpoch,
    );
    final code = res['code']?.toString() ?? '';
    return code.isEmpty ? null : code;
  } catch (_) {
    return null;
  }
}

String _totpCodeFor(String secret) => _tryTotpCodeFor(secret) ?? '------';

void _copyTotpCode(
  BuildContext context,
  WidgetRef ref, {
  required String name,
  required String code,
  required bool isVi,
}) {
  if (!RegExp(r'^\d+$').hasMatch(code.trim())) return;
  ref.read(clipboardCountdownProvider.notifier).copySensitive(
        label: '$name 2FA',
        value: code,
        seconds: 20,
      );
  final ov = context.ov;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ov.inverseSurface,
        content: Row(
          children: [
            Icon(Symbols.check_circle, size: 18, color: ov.success),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: Text(
                isVi
                    ? 'Đã sao chép mã 2FA $name · tự xóa sau 20s'
                    : 'Copied $name 2FA · auto-clears in 20s',
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: ov.surfaceContainerLowest),
              ),
            ),
          ],
        ),
      ),
    );
}

/// 018 | 2FA Opt A — Thẻ Ghim & Danh Sách (Light)
class TotpHubScreen extends ConsumerStatefulWidget {
  const TotpHubScreen({super.key});

  @override
  ConsumerState<TotpHubScreen> createState() => _TotpHubScreenState();
}

class _TotpHubScreenState extends ConsumerState<TotpHubScreen> {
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
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final allTotp = ref.watch(vaultStateProvider.select((s) => s.totpItems));

    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? allTotp
        : allTotp
            .where(
              (i) =>
                  i.name.toLowerCase().contains(q) ||
                  (i.username ?? '').toLowerCase().contains(q) ||
                  (i.primaryDomain ?? '').toLowerCase().contains(q),
            )
            .toList(growable: false);

    final pinned = q.isEmpty && filtered.isNotEmpty
        ? (filtered.where((i) => i.favorite).firstOrNull ?? filtered.first)
        : null;
    final listItems = pinned == null
        ? filtered
        : filtered.where((i) => i.id != pinned.id).toList(growable: false);

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Stitch Header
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
                          : context.go('/home'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        isVi ? 'Mã Xác Thực 2FA' : l10n.totpHubTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineMedium
                            ?.copyWith(color: ov.onSurface),
                      ),
                    ),
                    Material(
                      color: ov.primaryContainer,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: () => context.push('/totp/scan'),
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(
                            Symbols.qr_code_scanner,
                            size: 20,
                            color: ov.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    // Liquid Glass Search Bar
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.pill,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.85),
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterMd,
                      ),
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          filled: false,
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          prefixIcon: Icon(
                            Symbols.search,
                            size: 20,
                            color: ov.onSurfaceVariant,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          suffixIconConstraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          hintText: isVi
                              ? 'Tìm mã xác thực 2FA...'
                              : 'Search 2FA codes...',
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                  icon: const Icon(Symbols.close),
                                )
                              : null,
                        ),
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterLg),

                    if (filtered.isEmpty)
                      OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        showBorder: false,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.90),
                        padding: const EdgeInsets.all(OvSpacing.gutterXl),
                        child: Column(
                          children: [
                            Icon(
                              Symbols.qr_code_2,
                              size: 48,
                              color: ov.primaryContainer,
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              allTotp.isEmpty
                                  ? (isVi
                                      ? 'Chưa có mã xác thực 2FA'
                                      : 'No 2FA codes yet')
                                  : l10n.searchNoResults,
                              textAlign: TextAlign.center,
                              style: textTheme.titleMedium,
                            ),
                            if (allTotp.isNotEmpty) ...[
                              const SizedBox(height: OvSpacing.gutterXs),
                              Text(
                                isVi
                                    ? 'Thử từ khóa khác.'
                                    : 'Try another keyword.',
                                textAlign: TextAlign.center,
                                style: textTheme.bodySmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: OvSpacing.gutterMd),
                            if (allTotp.isEmpty)
                              FilledButton.icon(
                              onPressed: () => context.push('/totp/scan'),
                              style: FilledButton.styleFrom(
                                backgroundColor: ov.primaryContainer,
                                foregroundColor: ov.onPrimary,
                                shape: const StadiumBorder(),
                              ),
                              icon: const Icon(Symbols.qr_code_scanner),
                              label: Text(l10n.totpScanQrLink),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      // Pinned Hero 2FA Card
                      if (pinned != null) ...[
                        _buildPinnedHeroCard(pinned, ov, isVi, textTheme),
                        const SizedBox(height: OvSpacing.gutterLg),
                      ],

                      // All Accounts List Card
                      if (listItems.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(
                            left: OvSpacing.gutterXs,
                            bottom: OvSpacing.gutterSm,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isVi ? 'Tất cả tài khoản' : 'All accounts',
                                style: textTheme.titleSmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                              Text(
                                isVi
                                    ? '${listItems.length} mã'
                                    : '${listItems.length} codes',
                                style: textTheme.labelSmall
                                    ?.copyWith(color: ov.primary),
                              ),
                            ],
                          ),
                        ),
                        OvLiquidGlassSurface(
                          style: OvGlassStyle.surface,
                          showBorder: false,
                          borderRadius: BorderRadius.circular(OvRadius.xl),
                          tintColor:
                              ov.surfaceContainerLowest.withValues(alpha: 0.90),
                          child: Column(
                            children: [
                              for (int i = 0; i < listItems.length; i++) ...[
                                if (i > 0) itemHairlineDivider(ov),
                                _buildTotpRow(
                                  listItems[i],
                                  ov,
                                  isVi,
                                  textTheme,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterMd),
                        Text(
                          isVi
                              ? 'Chạm vào bất kỳ dòng nào để sao chép mã 2FA'
                              : 'Tap any row to copy its 2FA code',
                          textAlign: TextAlign.center,
                          style: textTheme.bodySmall
                              ?.copyWith(color: ov.onSurfaceVariant),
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

  Widget _buildPinnedHeroCard(
    VaultItem item,
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    final code = _totpCodeFor(item.totp ?? '');
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.94),
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      onTap: () => _copyTotpCode(
        context,
        ref,
        name: item.name,
        code: code,
        isVi: isVi,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BrandAvatar(
                title: item.name,
                customIconBase64: item.ovIcon,
                domain: item.primaryDomain,
                fallbackIcon: Symbols.passkey,
                size: 44,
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
                            style: textTheme.titleMedium,
                          ),
                        ),
                        if (item.favorite) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Symbols.push_pin,
                            size: 16,
                            fill: 1.0,
                            color: ov.primary,
                          ),
                        ],
                      ],
                    ),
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
              IconButton(
                onPressed: () => context.push('/items/detail/${item.id}'),
                icon: Icon(Symbols.chevron_right, color: ov.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          Row(
            children: [
              Expanded(
                child: TotpCountdownRing(
                  code: code,
                  showCopyIcon: false,
                  onRefresh: () => setState(() {}),
                  onCopied: () => _copyTotpCode(
                    context,
                    ref,
                    name: item.name,
                    code: code,
                    isVi: isVi,
                  ),
                ),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor:
                      ov.secondaryContainer.withValues(alpha: 0.65),
                  foregroundColor: ov.primary,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                onPressed: () => _copyTotpCode(
                  context,
                  ref,
                  name: item.name,
                  code: code,
                  isVi: isVi,
                ),
                icon: Icon(Symbols.content_copy, size: 16, color: ov.primary),
                label: Text(isVi ? 'Sao chép' : 'Copy'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTotpRow(
    VaultItem item,
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    final code = _totpCodeFor(item.totp ?? '');
    return InkWell(
      onTap: () => _copyTotpCode(
        context,
        ref,
        name: item.name,
        code: code,
        isVi: isVi,
      ),
      onLongPress: () => context.push('/items/detail/${item.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterLg,
          vertical: OvSpacing.gutterMd,
        ),
        child: Row(
          children: [
            BrandAvatar(
              title: item.name,
              customIconBase64: item.ovIcon,
              domain: item.primaryDomain,
              fallbackIcon: Symbols.language,
              size: 40,
            ),
            const SizedBox(width: OvSpacing.gutterMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall,
                  ),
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
            TotpCountdownRing(
              code: code,
              compact: true,
              onRefresh: () => setState(() {}),
              onCopied: () => _copyTotpCode(
                context,
                ref,
                name: item.name,
                code: code,
                isVi: isVi,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 017 | Quét Mã QR 2FA (Light)
class QrTotpScanScreen extends ConsumerStatefulWidget {
  const QrTotpScanScreen({super.key, this.targetItemId});

  final String? targetItemId;

  @override
  ConsumerState<QrTotpScanScreen> createState() => _QrTotpScanScreenState();
}

class _QrTotpScanScreenState extends ConsumerState<QrTotpScanScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanCtrl;
  final MobileScannerController _scanner = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    _scanCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _scanCtrl.dispose();
    _scanner.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture, bool isVi) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim() ?? '';
      if (raw.isEmpty) continue;
      _handled = true;
      _scanner.stop();
      _proceedWithSecret(raw, isVi);
      // Invalid code: allow scanning again after the snackbar.
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted && _handled) {
          _handled = false;
          _scanner.start();
        }
      });
      return;
    }
  }

  void _proceedWithSecret(String raw, bool isVi) {
    final uri = _normalizeTotpInput(raw);
    if (uri.isEmpty) return;
    if (_tryTotpCodeFor(uri) == null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isVi
                  ? 'Khóa 2FA hoặc URI không hợp lệ'
                  : 'Invalid 2FA secret or otpauth:// URI',
            ),
          ),
        );
      return;
    }
    final itemParam = widget.targetItemId != null &&
            widget.targetItemId!.isNotEmpty
        ? '&itemId=${Uri.encodeQueryComponent(widget.targetItemId!)}'
        : '';
    context.push('/totp/link?uri=${Uri.encodeQueryComponent(uri)}$itemParam');
  }

  Future<void> _openManualEntrySheet(bool isVi) async {
    final submitted = await showItemGlassSheet<String>(
      context: context,
      builder: (ctx) => _ManualSecretSheet(isVi: isVi),
    );
    if (submitted != null && submitted.trim().isNotEmpty && mounted) {
      _proceedWithSecret(submitted, isVi);
    }
  }

  Future<void> _pasteFromClipboard(bool isVi) async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isVi
                ? 'Clipboard đang trống — hãy chọn Nhập thủ công'
                : 'Clipboard is empty — enter key manually',
          ),
        ),
      );
      return;
    }
    _proceedWithSecret(text, isVi);
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;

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
                          : context.go('/totp'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        isVi ? 'Quét mã QR 2FA' : 'Scan 2FA QR Code',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineMedium
                            ?.copyWith(color: ov.onSurface),
                      ),
                    ),
                    ValueListenableBuilder<MobileScannerState>(
                      valueListenable: _scanner,
                      builder: (context, state, _) {
                        final torchOn = state.torchState == TorchState.on;
                        return ItemGlassCircleButton(
                          icon:
                              torchOn ? Symbols.flash_on : Symbols.flash_off,
                          iconColor: torchOn ? ov.warning : ov.onSurface,
                          onTap: () => _scanner.toggleTorch(),
                        );
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final minH = (constraints.maxHeight - OvSpacing.pageMargin * 2)
                        .clamp(0.0, double.infinity);
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(OvSpacing.pageMargin),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: minH),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            OvLiquidGlassSurface(
                              style: OvGlassStyle.surface,
                              showBorder: false,
                              borderRadius: BorderRadius.circular(OvRadius.xl),
                              tintColor:
                                  ov.inverseSurface.withValues(alpha: 0.92),
                              padding: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  SizedBox(
                                    width: double.infinity,
                                    height: 380,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.xl,
                                      ),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          MobileScanner(
                                            controller: _scanner,
                                            onDetect: (capture) =>
                                                _onDetect(capture, isVi),
                                            errorBuilder: (context, error) {
                                              final denied =
                                                  error.errorCode ==
                                                  MobileScannerErrorCode
                                                      .permissionDenied;
                                              return ColoredBox(
                                                color: ov.inverseSurface,
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.all(
                                                        OvSpacing.gutterLg,
                                                      ),
                                                  child: Column(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Icon(
                                                        Symbols
                                                            .photo_camera,
                                                        size: 40,
                                                        color: ov
                                                            .surfaceContainerLowest,
                                                      ),
                                                      const SizedBox(
                                                        height: OvSpacing
                                                            .gutterMd,
                                                      ),
                                                      Text(
                                                        denied
                                                            ? (isVi
                                                                  ? 'OpenVault chưa được cấp quyền camera. Vào Cài đặt hệ thống > Ứng dụng > OpenVault > Quyền > Camera để bật, hoặc nhập khóa thủ công bên dưới.'
                                                                  : 'Camera permission is off. Enable it in system Settings > Apps > OpenVault > Permissions > Camera, or enter the key manually below.')
                                                            : (isVi
                                                                  ? 'Không mở được camera trên thiết bị này. Anh nhập khóa thủ công bên dưới nhé.'
                                                                  : 'Camera unavailable on this device. Enter the key manually below.'),
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: ov
                                                                  .surfaceContainerLowest,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          IgnorePointer(
                                            child: Padding(
                                              padding: const EdgeInsets.all(
                                                20,
                                              ),
                                              child: AnimatedBuilder(
                                                animation: _scanCtrl,
                                                builder: (context, _) {
                                                  return CustomPaint(
                                                    painter:
                                                        _QrReticlePainter(
                                                          cornerColor: ov
                                                              .primaryContainer,
                                                          scanProgress:
                                                              _scanCtrl.value,
                                                        ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            left: 0,
                                            right: 0,
                                            bottom: 0,
                                            child: IgnorePointer(
                                              child: Container(
                                                padding: const EdgeInsets.fromLTRB(24, 40, 24, 20),
                                                decoration: BoxDecoration(
                                                  gradient: LinearGradient(
                                                    begin: Alignment.topCenter,
                                                    end: Alignment.bottomCenter,
                                                    colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)],
                                                  ),
                                                ),
                                                child: Text(
                                                  isVi ? 'Căn chỉnh mã QR 2FA vào trong khung' : 'Align the 2FA QR code inside the frame',
                                                  textAlign: TextAlign.center,
                                                  style: textTheme.bodyMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w500),
                                                ),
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
                            const SizedBox(height: OvSpacing.gutterLg),
                            Container(
                              height: 56,
                              decoration: BoxDecoration(
                                color: ov.surfaceContainerLowest.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(OvRadius.lg),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        onTap: () => _openManualEntrySheet(isVi),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 20),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(Symbols.keyboard, size: 20, color: ov.onSurface),
                                              const SizedBox(width: 10),
                                              Flexible(
                                                child: Text(
                                                  isVi ? 'Nhập khóa bí mật thủ công' : 'Enter secret key manually',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: textTheme.labelLarge?.copyWith(color: ov.onSurface, fontWeight: FontWeight.w600, letterSpacing: 0.2),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Container(width: 1, height: 28, color: ov.outlineVariant.withValues(alpha: 0.7)),
                                  Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () => _pasteFromClipboard(isVi),
                                      child: Tooltip(
                                        message: isVi ? 'Dán URI / Khóa từ Clipboard' : 'Paste URI / Key from Clipboard',
                                        child: SizedBox(
                                          width: 56,
                                          height: 56,
                                          child: Icon(Symbols.content_paste, size: 20, color: ov.primaryContainer),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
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
}

class _QrReticlePainter extends CustomPainter {
  const _QrReticlePainter({
    required this.cornerColor,
    required this.scanProgress,
  });

  final Color cornerColor;
  final double scanProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = cornerColor
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 28.0;
    final w = size.width;
    final h = size.height;

    // 4 corner brackets
    canvas.drawPath(
      Path()
        ..moveTo(0, len)
        ..lineTo(0, 0)
        ..lineTo(len, 0),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w - len, 0)
        ..lineTo(w, 0)
        ..lineTo(w, len),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h - len)
        ..lineTo(0, h)
        ..lineTo(len, h),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w - len, h)
        ..lineTo(w, h)
        ..lineTo(w, h - len),
      p,
    );

    final scanY = 18 + (h - 36) * scanProgress;
    canvas.drawLine(
      Offset(12, scanY),
      Offset(w - 12, scanY),
      Paint()
        ..color = cornerColor.withValues(alpha: 0.85)
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _QrReticlePainter oldDelegate) =>
      oldDelegate.scanProgress != scanProgress ||
      oldDelegate.cornerColor != cornerColor;
}

class _ManualSecretSheet extends StatefulWidget {
  const _ManualSecretSheet({required this.isVi});

  final bool isVi;

  @override
  State<_ManualSecretSheet> createState() => _ManualSecretSheetState();
}

class _ManualSecretSheetState extends State<_ManualSecretSheet> {
  final _ctrl = TextEditingController();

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
        Row(
          children: [
            Expanded(
              child: Text(
                widget.isVi
                    ? 'Nhập khóa bí mật thủ công'
                    : 'Enter secret key manually',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Symbols.close),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        Text(
          widget.isVi
              ? 'Khóa Base32 hoặc otpauth://'
              : 'Base32 secret or otpauth:// URI',
          style: Theme.of(context)
              .textTheme
              .labelSmall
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
          child: Row(
            children: [
              Icon(Symbols.key, size: 18, color: ov.onSurfaceVariant),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  style: OpenVaultTheme.monoStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          style: FilledButton.styleFrom(
            backgroundColor: ov.primaryContainer,
            foregroundColor: ov.onPrimary,
            shape: const StadiumBorder(),
          ),
          child: Text(widget.isVi ? 'Tiếp tục liên kết' : 'Continue to link'),
        ),
      ],
    );
  }
}

/// 055 | Liên Kết Mã 2FA Sau Khi Quét (Light)
class QrTotpLinkScreen extends ConsumerStatefulWidget {
  const QrTotpLinkScreen({super.key, this.initialUri, this.targetItemId});

  final String? initialUri;
  final String? targetItemId;

  @override
  ConsumerState<QrTotpLinkScreen> createState() => _QrTotpLinkScreenState();
}

class _QrTotpLinkScreenState extends ConsumerState<QrTotpLinkScreen> {
  late final TextEditingController _uriCtrl;
  bool _createNew = false;
  String? _selectedLoginId;

  @override
  void initState() {
    super.initState();
    _uriCtrl = TextEditingController(text: widget.initialUri ?? '');
    _selectedLoginId = widget.targetItemId;
  }

  @override
  void dispose() {
    _uriCtrl.dispose();
    super.dispose();
  }

  ({String issuer, String account}) _parseOtpauth(String uriText) {
    final parsed = Uri.tryParse(uriText.trim());
    if (parsed == null) return (issuer: '', account: '');
    final issuerParam = parsed.queryParameters['issuer'] ?? '';
    final label = parsed.pathSegments.isNotEmpty
        ? Uri.decodeComponent(parsed.pathSegments.last)
        : '';
    if (label.contains(':')) {
      final parts = label.split(':');
      return (
        issuer: issuerParam.isNotEmpty ? issuerParam : parts.first.trim(),
        account: parts.skip(1).join(':').trim(),
      );
    }
    return (issuer: issuerParam.isNotEmpty ? issuerParam : label, account: label);
  }

  Future<void> _pickAccountSheet(List<VaultItem> logins, bool isVi) async {
    final picked = await showItemGlassSheet<String>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isVi ? 'Chọn tài khoản đăng nhập' : 'Choose login account',
            style: Theme.of(ctx).textTheme.titleLarge,
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          for (final item in logins)
            ListTile(
              leading: BrandAvatar(
                title: item.name,
                customIconBase64: item.ovIcon,
                domain: item.primaryDomain,
                size: 36,
              ),
              title: Text(item.name),
              subtitle: Text(item.username ?? ''),
              trailing: _selectedLoginId == item.id
                  ? Icon(Symbols.check, color: context.ov.primary)
                  : null,
              onTap: () => Navigator.of(ctx).pop(item.id),
            ),
        ],
      ),
    );
    if (picked != null) {
      setState(() {
        _selectedLoginId = picked;
        _createNew = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final logins = ref.watch(
      vaultStateProvider.select(
        (s) => s.activeItems
            .where((i) => i.kind == VaultItemKind.login)
            .toList(growable: false),
      ),
    );

    final meta = _parseOtpauth(_uriCtrl.text);
    final issuerLower = meta.issuer.toLowerCase();
    final autoMatched = logins.where((i) {
      if (issuerLower.isEmpty) return false;
      return i.name.toLowerCase().contains(issuerLower) ||
          (i.primaryDomain ?? '').contains(issuerLower);
    }).firstOrNull;

    final effectiveTarget = (_selectedLoginId != null
            ? logins.where((i) => i.id == _selectedLoginId).firstOrNull
            : null) ??
        autoMatched ??
        logins.firstOrNull;
    final useNewMode = _createNew || effectiveTarget == null;
    final normalizedUri = _normalizeTotpInput(_uriCtrl.text);
    final validCode = _tryTotpCodeFor(normalizedUri);
    final previewCode = validCode ?? '------';
    final hasInvalidInput =
        _uriCtrl.text.trim().isNotEmpty && validCode == null;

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
                          : context.go('/totp'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterMd,
                          vertical: OvSpacing.gutterXs,
                        ),
                        decoration: BoxDecoration(
                          color: ov.success.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Symbols.check_circle,
                              size: 16,
                              fill: 1.0,
                              color: ov.success,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                isVi
                                    ? 'Đã nhận diện mã QR 2FA'
                                    : '2FA QR Code Recognized',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall
                                    ?.copyWith(color: ov.success),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    Text(
                      isVi ? 'Liên kết mã 2FA' : 'Link 2FA Code',
                      style: textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isVi
                          ? 'Chọn tài khoản để lưu khóa xác thực vừa quét'
                          : 'Choose an account to save the scanned authenticator key',
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),

                    // Preview Card
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.90),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              BrandAvatar(
                                title: meta.issuer.isNotEmpty
                                    ? meta.issuer
                                    : '2FA',
                                fallbackIcon: Symbols.qr_code_2,
                                size: 42,
                              ),
                              const SizedBox(width: OvSpacing.gutterMd),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      meta.issuer.isNotEmpty
                                          ? meta.issuer
                                          : 'TOTP · 30s',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.titleMedium,
                                    ),
                                    if (meta.account.isNotEmpty)
                                      Text(
                                        meta.account,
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
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: ov.secondaryContainer
                                      .withValues(alpha: 0.75),
                                  borderRadius:
                                      BorderRadius.circular(OvRadius.full),
                                ),
                                child: Text(
                                  'TOTP · 30s',
                                  style: textTheme.labelSmall
                                      ?.copyWith(color: ov.primary),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          TotpCountdownRing(
                            code: previewCode,
                            onRefresh: () => setState(() {}),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            l10n.totpManualUri,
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
                              borderRadius:
                                  BorderRadius.circular(OvRadius.lg),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Symbols.link,
                                  size: 18,
                                  color: ov.onSurfaceVariant,
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Expanded(
                                  child: TextField(
                                    controller: _uriCtrl,
                                    onChanged: (_) => setState(() {}),
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 12.5,
                                    ),
                                    decoration: const InputDecoration(
                                      filled: false,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (hasInvalidInput) ...[
                            const SizedBox(height: OvSpacing.gutterXs),
                            Text(
                              isVi
                                  ? 'Khóa 2FA hoặc URI không hợp lệ'
                                  : 'Invalid 2FA secret or otpauth:// URI',
                              style: textTheme.bodySmall
                                  ?.copyWith(color: ov.error),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterLg),
                    Text(
                      isVi ? 'Phương án liên kết' : 'Linking option',
                      style: textTheme.titleSmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),

                    if (effectiveTarget != null) ...[
                      OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        showBorder: false,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor: !useNewMode
                            ? ov.secondaryContainer.withValues(alpha: 0.35)
                            : ov.surfaceContainerLowest.withValues(alpha: 0.90),
                        padding: const EdgeInsets.all(OvSpacing.gutterMd),
                        onTap: () => setState(() => _createNew = false),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  !useNewMode
                                      ? Symbols.radio_button_checked
                                      : Symbols.radio_button_unchecked,
                                  color: ov.primary,
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Expanded(
                                  child: Text(
                                    isVi
                                        ? 'Cập nhật tài khoản có sẵn'
                                        : 'Update existing account',
                                    style: textTheme.titleSmall,
                                  ),
                                ),
                                if (autoMatched?.id == effectiveTarget.id)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.success.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                    ),
                                    child: Text(
                                      isVi ? 'Khớp tự động' : 'Auto-matched',
                                      style: textTheme.labelSmall
                                          ?.copyWith(color: ov.success),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            Row(
                              children: [
                                BrandAvatar(
                                  title: effectiveTarget.name,
                                  customIconBase64: effectiveTarget.ovIcon,
                                  domain: effectiveTarget.primaryDomain,
                                  size: 36,
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        effectiveTarget.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.titleSmall,
                                      ),
                                      Text(
                                        effectiveTarget.username ?? '',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (logins.length > 1)
                                  TextButton(
                                    onPressed: () =>
                                        _pickAccountSheet(logins, isVi),
                                    child: Text(isVi ? 'Đổi' : 'Change'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                    ],

                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: useNewMode
                          ? ov.secondaryContainer.withValues(alpha: 0.35)
                          : ov.surfaceContainerLowest.withValues(alpha: 0.90),
                      padding: const EdgeInsets.all(OvSpacing.gutterMd),
                      onTap: () => setState(() => _createNew = true),
                      child: Row(
                        children: [
                          Icon(
                            useNewMode
                                ? Symbols.radio_button_checked
                                : Symbols.radio_button_unchecked,
                            color: ov.primary,
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isVi
                                      ? 'Tạo mục đăng nhập mới'
                                      : 'Create new login item',
                                  style: textTheme.titleSmall,
                                ),
                                Text(
                                  isVi
                                      ? 'Lưu sẵn khóa 2FA vào mục mới'
                                      : 'Create a new login with this 2FA key',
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

                    const SizedBox(height: OvSpacing.gutterLg),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => context.canPop()
                                ? context.pop()
                                : context.pushReplacement('/totp/scan'),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide.none,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Symbols.qr_code_scanner),
                            label: Text(isVi ? 'Quét lại' : 'Rescan'),
                          ),
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: validCode == null
                                ? null
                                : () async {
                                    final notifier =
                                        ref.read(vaultStateProvider.notifier);
                                    final VaultItem? saved;
                                    if (!useNewMode) {
                                      saved = await notifier.syncUpsertItem(
                                        effectiveTarget.copyWith(
                                          totp: normalizedUri,
                                        ),
                                      );
                                    } else {
                                      final title = meta.issuer.isNotEmpty
                                          ? meta.issuer
                                          : 'New 2FA Account';
                                      saved = await notifier.syncUpsertItem(
                                        VaultItem(
                                          id: '',
                                          kind: VaultItemKind.login,
                                          name: title,
                                          username: meta.account.isNotEmpty
                                              ? meta.account
                                              : null,
                                          totp: normalizedUri,
                                        ),
                                      );
                                    }
                                    if (!context.mounted) return;
                                    if (saved == null) {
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
                                      return;
                                    }
                                    context.go('/items/detail/${saved.id}');
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: ov.primaryContainer,
                              foregroundColor: ov.onPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Symbols.link),
                            label: Text(
                              !useNewMode
                                  ? (isVi
                                      ? 'Gắn vào ${effectiveTarget.name}'
                                      : 'Attach')
                                  : l10n.totpCreateNewLogin,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
      ),
    );
  }
}
