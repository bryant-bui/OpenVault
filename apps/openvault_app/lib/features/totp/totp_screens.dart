import 'dart:async';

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
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/totp_countdown_ring.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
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
}) {
  if (!RegExp(r'^\d+$').hasMatch(code.trim())) return;
  ref
      .read(clipboardCountdownProvider.notifier)
      .copySensitive(label: '$name 2FA', value: code, seconds: 20);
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
                context.l10n.totpCopied2FAAutoClearsIn20s(name),
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: ov.surfaceContainerLowest),
              ),
            ),
          ],
        ),
      ),
    );
}

/// Stitch 017 grouped code (`482 910`); placeholder stays ungrouped.
String _groupedTotpCode(String raw) {
  final clean = raw.replaceAll(RegExp(r'\s+'), '');
  if (clean.length == 6) {
    return '${clean.substring(0, 3)} ${clean.substring(3)}';
  }
  if (clean.length == 8) {
    return '${clean.substring(0, 4)} ${clean.substring(4)}';
  }
  return clean;
}

/// Flat white card (Bui 17/12: no grey border, no gradient fill) carrying
/// the Stitch `liquid-glass-light` shadow
/// (0 14px 32px -12px rgba(27, 43, 104, 0.14)).
BoxDecoration _flatCardDecoration(
  OpenVaultThemeTokens ov, {
  Color? color,
  double radius = OvRadius.xl,
}) {
  return BoxDecoration(
    color: color ?? ov.surfaceContainerLowest,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: [
      BoxShadow(
        color: ov.secondary.withValues(alpha: 0.14),
        blurRadius: 32,
        spreadRadius: -12,
        offset: const Offset(0, 14),
      ),
    ],
  );
}

/// 017 | 2FA Opt A — Thẻ Ghim & Danh Sách (Light)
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
                    const SizedBox(width: OvSpacing.gutterMd),
                    Expanded(
                      child: Text(
                        context.l10n.totp2FAAuthenticator,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineMedium?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                    ),
                    Material(
                      color: ov.primaryContainer,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: () => context.push('/totp/scan'),
                        customBorder: const CircleBorder(),
                        hoverColor: ov.onPrimary.withValues(alpha: 0.12),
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
                    // Stitch 017 compact search: 44px white pill.
                    OvEntrance(
                      index: 0,
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterLg,
                        ),
                        decoration: _flatCardDecoration(
                          ov,
                          color: ov.surfaceContainerLowest.withValues(
                            alpha: 0.85,
                          ),
                          radius: OvRadius.full,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Symbols.search,
                              size: 20,
                              color: ov.onSurfaceVariant,
                            ),
                            const SizedBox(width: OvSpacing.gutterSm),
                            Expanded(
                              child: TextField(
                                controller: _searchCtrl,
                                onChanged: (v) => setState(() => _query = v),
                                style: textTheme.bodyMedium?.copyWith(
                                  color: ov.onSurface,
                                ),
                                decoration: InputDecoration(
                                  filled: false,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  hintText:
                                      context.l10n.totpSearchServiceOrEmail,
                                  hintStyle: textTheme.bodyMedium?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                            if (_query.isNotEmpty)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                                icon: Icon(
                                  Symbols.close,
                                  size: 20,
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),

                    if (filtered.isEmpty)
                      OvEntrance(
                        index: 1,
                        child: Container(
                          decoration: _flatCardDecoration(ov),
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
                                    ? (context.l10n.totpNo2FACodesYet)
                                    : l10n.searchNoResults,
                                textAlign: TextAlign.center,
                                style: textTheme.titleMedium,
                              ),
                              if (allTotp.isNotEmpty) ...[
                                const SizedBox(height: OvSpacing.gutterXs),
                                Text(
                                  context.l10n.totpTryAnotherKeyword,
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              if (allTotp.isEmpty) ...[
                                const SizedBox(height: OvSpacing.gutterMd),
                                FilledButton.icon(
                                  onPressed: () => context.push('/totp/scan'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: ov.primaryContainer,
                                    foregroundColor: ov.onPrimary,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: OvSpacing.gutterLg,
                                      vertical: OvSpacing.gutterMd,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(
                                    Symbols.qr_code_scanner,
                                    size: 20,
                                  ),
                                  label: Text(l10n.totpScanQrLink),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    else ...[
                      // Pinned Hero 2FA Card (Stitch 017)
                      if (pinned != null) ...[
                        OvEntrance(
                          index: 1,
                          child: _buildPinnedHeroCard(pinned, ov, textTheme),
                        ),
                        const SizedBox(height: OvSpacing.gutterLg),
                      ],

                      // All Accounts List Card (Stitch 017)
                      if (listItems.isNotEmpty) ...[
                        OvEntrance(
                          index: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: OvSpacing.gutterXs,
                                  right: OvSpacing.gutterXs,
                                  bottom: OvSpacing.gutterSm,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      context.l10n.totpAllAccounts,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: ov.onSurfaceVariant,
                                      ),
                                    ),
                                    Text(
                                      context.l10n.totpCodes(listItems.length),
                                      style: OpenVaultTheme.monoStyle(
                                        fontSize: 12,
                                        color: ov.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                decoration: _flatCardDecoration(ov),
                                clipBehavior: Clip.antiAlias,
                                child: Material(
                                  color: Colors.transparent,
                                  child: Column(
                                    children: [
                                      for (
                                        int i = 0;
                                        i < listItems.length;
                                        i++
                                      ) ...[
                                        if (i > 0) itemHairlineDivider(ov),
                                        _buildTotpRow(
                                          listItems[i],
                                          ov,
                                          textTheme,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterMd),
                        OvEntrance(
                          index: 3,
                          child: Text(
                            context.l10n.totpTapAnyRowToCopyIts,
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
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

  /// Stitch 017 pinned hero: flat Royal Blue card (no gradient per
  /// Bui 17/12), white 44px ring top-right, 32px mono code + white
  /// copy pill on the second row. Tap copies, long-press opens detail
  /// (Stitch has no chevron).
  Widget _buildPinnedHeroCard(
    VaultItem item,
    OpenVaultThemeTokens ov,
    TextTheme textTheme,
  ) {
    final code = _totpCodeFor(item.totp ?? '');
    void copy() => _copyTotpCode(context, ref, name: item.name, code: code);
    return Container(
      decoration: BoxDecoration(
        color: ov.primaryContainer,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        boxShadow: [
          BoxShadow(
            color: ov.primaryContainer.withValues(alpha: 0.45),
            blurRadius: 40,
            spreadRadius: -14,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: copy,
          onLongPress: () {
            HapticFeedback.mediumImpact();
            context.push('/items/detail/${item.id}');
          },
          hoverColor: ov.onPrimary.withValues(alpha: 0.08),
          splashColor: ov.onPrimary.withValues(alpha: 0.12),
          child: Padding(
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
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
                      tintColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.95,
                      ),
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
                                    color: ov.onPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterXs),
                              Icon(
                                Symbols.push_pin,
                                size: 12,
                                fill: 1.0,
                                color: ov.onPrimaryContainer,
                              ),
                            ],
                          ),
                          Text(
                            item.subtitleL10n(context.l10n),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onPrimaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
                    TotpCountdownRing(
                      code: code,
                      layout: TotpRingLayout.ringOnly,
                      ringSize: 44,
                      ringColor: ov.onPrimary,
                      trackColor: ov.onPrimary.withValues(alpha: 0.22),
                      onRefresh: () => setState(() {}),
                      onCopied: copy,
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _groupedTotpCode(code),
                          style: OpenVaultTheme.monoStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            color: ov.onPrimary,
                            height: 36 / 32,
                          ).copyWith(letterSpacing: 1.2),
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: ov.surfaceContainerLowest.withValues(
                          alpha: 0.95,
                        ),
                        foregroundColor: ov.primary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterMd,
                          vertical: OvSpacing.gutterSm,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: copy,
                      icon: Icon(
                        Symbols.content_copy,
                        size: 14,
                        color: ov.primary,
                      ),
                      label: Text(
                        context.l10n.totpCopy,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Stitch 017 list row: px-16 py-12, 40px avatar, title 16 / account 12,
  /// then 20px mono code + 36px urgency ring. Tap copies, long-press
  /// opens the item detail.
  Widget _buildTotpRow(
    VaultItem item,
    OpenVaultThemeTokens ov,
    TextTheme textTheme,
  ) {
    final code = _totpCodeFor(item.totp ?? '');
    void copy() => _copyTotpCode(context, ref, name: item.name, code: code);
    return InkWell(
      onTap: copy,
      onLongPress: () {
        HapticFeedback.mediumImpact();
        context.push('/items/detail/${item.id}');
      },
      hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.6),
      splashColor: ov.primaryContainer.withValues(alpha: 0.08),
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
                    style: textTheme.titleMedium,
                  ),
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
            const SizedBox(width: OvSpacing.gutterMd),
            TotpCountdownRing(
              code: code,
              layout: TotpRingLayout.codeFirst,
              ringSize: 36,
              codeFontSize: 20,
              onRefresh: () => setState(() {}),
              onCopied: copy,
            ),
          ],
        ),
      ),
    );
  }
}

/// 016 | Quét Mã QR 2FA (Light)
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

  /// True while a detection / manual / paste flow owns the screen.
  /// Set synchronously before any await so duplicate detections in the
  /// same frame (or while the link screen is pushed) can never re-enter.
  bool _handled = false;
  bool _leaving = false;
  bool _scannerStopped = false;

  /// Last code that already produced the link screen (or an invalid
  /// snackbar). After returning via "Quét lại" / back the camera resumes
  /// for a *different* code, but the same code still in frame must not
  /// instantly re-push the link screen (the reload loop). Tapping the
  /// rescan pill clears this so the same code can be scanned again.
  String? _suppressedRaw;
  bool _showRescanPill = false;
  Timer? _resumeTimer;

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
    _resumeTimer?.cancel();
    _scanCtrl.dispose();
    _scanner.dispose();
    super.dispose();
  }

  Future<void> _stopScanner() async {
    _scanCtrl.stop();
    if (_scannerStopped) return;
    _scannerStopped = true;
    try {
      await _scanner.stop();
    } catch (_) {
      // Already stopped / permission denied: nothing to stop.
    }
  }

  Future<void> _resumeScanner() async {
    if (!mounted || _leaving) return;
    // Clear the guard before start() so a code already in frame is
    // delivered once (noDuplicates would otherwise swallow it).
    _handled = false;
    if (!_scanCtrl.isAnimating) _scanCtrl.repeat(reverse: true);
    if (!_scannerStopped) return;
    _scannerStopped = false;
    try {
      await _scanner.start();
    } catch (_) {
      // Returning from the link screen can race the platform camera
      // release; one delayed retry avoids a permanently dark preview.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted || _leaving) return;
      try {
        await _scanner.start();
      } catch (_) {
        _scannerStopped = true;
      }
    }
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    _handled = true;
    _resumeTimer?.cancel();
    unawaited(_stopScanner());
    if (context.canPop()) {
      context.pop();
    } else {
      // Scanner is the stack root (entered via go/deep link): land on
      // Home in-app instead of letting back exit the app.
      context.go('/home');
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled || _leaving) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim() ?? '';
      if (raw.isEmpty) continue;
      if (raw == _suppressedRaw) {
        if (!_showRescanPill && mounted) {
          setState(() => _showRescanPill = true);
        }
        continue;
      }
      _handled = true;
      if (_showRescanPill) setState(() => _showRescanPill = false);
      unawaited(_handleScanned(raw));
      return;
    }
  }

  Future<void> _handleScanned(String raw) async {
    await _stopScanner();
    final proceeded = await _proceedWithSecret(raw);
    if (!mounted || _leaving) return;
    _suppressedRaw = raw.trim();
    if (proceeded) {
      // Back from the link screen ("Quét lại" or back): resume once,
      // with the same code suppressed above so it cannot loop.
      await _resumeScanner();
    } else {
      _resumeTimer?.cancel();
      _resumeTimer = Timer(const Duration(seconds: 2), () {
        if (mounted && !_leaving) unawaited(_resumeScanner());
      });
    }
  }

  Future<void> _rescanSameCode() async {
    if (_leaving) return;
    _handled = true;
    setState(() {
      _showRescanPill = false;
      _suppressedRaw = null;
    });
    // Restart so noDuplicates delivers the same code again.
    await _stopScanner();
    await _resumeScanner();
  }

  /// Returns true when a valid secret was shown on the link screen
  /// (and that screen has since been popped), false when invalid.
  Future<bool> _proceedWithSecret(String raw) async {
    final uri = _normalizeTotpInput(raw);
    if (uri.isEmpty || _tryTotpCodeFor(uri) == null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text(context.l10n.totpInvalid2FASecretOrOtpauthURI),
            ),
          );
      }
      return false;
    }
    // Valid: camera stops before the result screen is pushed, once.
    await _stopScanner();
    if (!mounted || _leaving) return true;
    final itemParam =
        widget.targetItemId != null && widget.targetItemId!.isNotEmpty
        ? '&itemId=${Uri.encodeQueryComponent(widget.targetItemId!)}'
        : '';
    await context.push(
      '/totp/link?uri=${Uri.encodeQueryComponent(uri)}$itemParam',
    );
    return true;
  }

  Future<void> _openManualEntrySheet() async {
    if (_handled || _leaving) return;
    _handled = true;
    await _stopScanner();
    if (!mounted || _leaving) return;
    final submitted = await showItemGlassSheet<String>(
      context: context,
      builder: (ctx) => _ManualSecretSheet(),
    );
    if (!mounted || _leaving) return;
    if (submitted != null && submitted.trim().isNotEmpty) {
      final proceeded = await _proceedWithSecret(submitted);
      if (!mounted || _leaving) return;
      if (proceeded) _suppressedRaw = submitted.trim();
    }
    await _resumeScanner();
  }

  Future<void> _pasteFromClipboard() async {
    if (_handled || _leaving) return;
    _handled = true;
    final l10n = context.l10n;
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim() ?? '';
    if (!mounted || _leaving) return;
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.totpClipboardIsEmptyEnterKeyManually)),
      );
      _handled = false;
      return;
    }
    final proceeded = await _proceedWithSecret(text);
    if (!mounted || _leaving) return;
    if (proceeded) _suppressedRaw = text;
    await _resumeScanner();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;

    // Let the system own back / Android edge-swipe exactly once:
    // PopScope canPop mirrors the real stack, so a swipe pops one
    // route (link -> scanner -> previous screen) and never also
    // triggers a manual pop. The previous canPop:false + custom
    // edge-drag detector double-handled the gesture and could skip
    // Home, exiting the app. Only when the scanner is the stack
    // root (deep link) do we intercept and land on Home in-app.
    final canPopRoute = context.canPop();
    return PopScope(
      canPop: canPopRoute,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          if (_leaving) return;
          _leaving = true;
          _handled = true;
          _resumeTimer?.cancel();
          unawaited(_stopScanner());
        } else {
          _leave();
        }
      },
      child: Scaffold(
        backgroundColor: ov.surface,
        body: DotWaveBackground(
          mode: ref.watch(dynamicBackgroundProvider),
          enabled: ref.watch(dynamicBgEnabledProvider),
          child: SafeArea(
            child: Column(
              children: [
                // Stitch 016 header: back, title, flash.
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
                        onTap: _leave,
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Text(
                          context.l10n.totpScan2FAQRCode,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.headlineMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                      ValueListenableBuilder<MobileScannerState>(
                        valueListenable: _scanner,
                        builder: (context, state, _) {
                          final torchOn = state.torchState == TorchState.on;
                          return ItemGlassCircleButton(
                            icon: Symbols.flash_on,
                            fill: torchOn ? 1.0 : 0.0,
                            iconColor: torchOn ? ov.warning : ov.onSurface,
                            onTap: () {
                              if (!_handled && !_leaving) {
                                _scanner.toggleTorch();
                              }
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
                // Stitch 016 main: viewfinder fills (guidance caption
                // overlaid on the camera), then the merged
                // manual-entry + paste button.
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      OvSpacing.pageMargin,
                      0,
                      OvSpacing.pageMargin,
                      OvSpacing.gutterXl,
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: OvEntrance(
                            index: 0,
                            child: Container(
                              decoration: BoxDecoration(
                                color: ov.inverseSurface,
                                borderRadius: BorderRadius.circular(
                                  OvRadius.xl,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: ov.secondary.withValues(alpha: 0.14),
                                    blurRadius: 32,
                                    spreadRadius: -12,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  MobileScanner(
                                    controller: _scanner,
                                    onDetect: (capture) => _onDetect(capture),
                                    errorBuilder: (context, error) {
                                      final denied =
                                          error.errorCode ==
                                          MobileScannerErrorCode
                                              .permissionDenied;
                                      return ColoredBox(
                                        color: ov.inverseSurface,
                                        child: Padding(
                                          padding: const EdgeInsets.all(
                                            OvSpacing.gutterLg,
                                          ),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                Symbols.photo_camera,
                                                size: 40,
                                                color:
                                                    ov.surfaceContainerLowest,
                                              ),
                                              const SizedBox(
                                                height: OvSpacing.gutterMd,
                                              ),
                                              Text(
                                                denied
                                                    ? (context
                                                          .l10n
                                                          .totpCameraPermissionIsOffEnableIt)
                                                    : (context
                                                          .l10n
                                                          .totpCameraUnavailableOnThisDeviceEnter),
                                                textAlign: TextAlign.center,
                                                style: textTheme.bodySmall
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
                                  // Dim outside the 224px scan frame and
                                  // run the Royal Blue scan line inside it
                                  // (Stitch 016 inner frame + scan line).
                                  IgnorePointer(
                                    child: AnimatedBuilder(
                                      animation: _scanCtrl,
                                      builder: (context, _) {
                                        return CustomPaint(
                                          painter: _QrReticlePainter(
                                            scanColor: ov.primaryContainer,
                                            scanProgress: _scanCtrl.value,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  // Guidance caption directly over the
                                  // camera/scrim — no card/shape behind it.
                                  // White text + soft shadow stays readable
                                  // on the dimmed feed outside the frame.
                                  Positioned(
                                    left: OvSpacing.gutterLg,
                                    right: OvSpacing.gutterLg,
                                    bottom: OvSpacing.gutterLg,
                                    child: IgnorePointer(
                                      child: Text(
                                        context
                                            .l10n
                                            .totpAlignThe2FAQRCodeInside,
                                        textAlign: TextAlign.center,
                                        style: textTheme.bodyMedium?.copyWith(
                                          color: ov.surfaceContainerLowest,
                                          fontWeight: FontWeight.w600,
                                          shadows: [
                                            Shadow(
                                              color: Colors.black.withValues(
                                                alpha: 0.55,
                                              ),
                                              blurRadius: 8,
                                              offset: const Offset(0, 1),
                                            ),
                                            Shadow(
                                              color: Colors.black.withValues(
                                                alpha: 0.35,
                                              ),
                                              blurRadius: 16,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_showRescanPill)
                                    Positioned(
                                      left: OvSpacing.gutterLg,
                                      right: OvSpacing.gutterLg,
                                      bottom: 72,
                                      child: Center(
                                        child: FilledButton.icon(
                                          onPressed: _rescanSameCode,
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                ov.surfaceContainerLowest,
                                            foregroundColor: ov.onSurface,
                                            elevation: 0,
                                            minimumSize: const Size(0, 44),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: OvSpacing.gutterMd,
                                              vertical: OvSpacing.gutterSm,
                                            ),
                                            shape: const StadiumBorder(),
                                          ),
                                          icon: const Icon(
                                            Symbols.qr_code_scanner,
                                            size: 18,
                                          ),
                                          label: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              context.l10n.watchtowerRescan,
                                              maxLines: 1,
                                              softWrap: false,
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
                        const SizedBox(height: OvSpacing.gutterLg),
                        // Merged manual entry + paste (paste icon right),
                        // restyled to Stitch 016: surface-container-low,
                        // radius 24, primary label, no divider/border.
                        OvEntrance(
                          index: 1,
                          child: Container(
                            height: 52,
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(OvRadius.xl),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () => _openManualEntrySheet(),
                                      hoverColor: ov.secondaryContainer
                                          .withValues(alpha: 0.4),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: OvSpacing.gutterLg,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Symbols.keyboard,
                                              size: 20,
                                              color: ov.primary,
                                            ),
                                            const SizedBox(
                                              width: OvSpacing.gutterXs,
                                            ),
                                            Flexible(
                                              child: Text(
                                                context
                                                    .l10n
                                                    .totpEnterSecretKeyManually,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: textTheme.labelLarge
                                                    ?.copyWith(
                                                      color: ov.primary,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () => _pasteFromClipboard(),
                                    hoverColor: ov.secondaryContainer
                                        .withValues(alpha: 0.4),
                                    child: Tooltip(
                                      message: context
                                          .l10n
                                          .totpPasteURIKeyFromClipboard,
                                      child: SizedBox(
                                        width: 52,
                                        height: 52,
                                        child: Icon(
                                          Symbols.content_paste,
                                          size: 20,
                                          color: ov.primaryContainer,
                                        ),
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
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Stitch 016 scan frame: the camera feed is dimmed outside a centred
/// 224px rounded square and a 2px Royal Blue line sweeps inside it.
class _QrReticlePainter extends CustomPainter {
  const _QrReticlePainter({
    required this.scanColor,
    required this.scanProgress,
  });

  final Color scanColor;
  final double scanProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final frameSide = (size.shortestSide - OvSpacing.gutterXl * 2).clamp(
      160.0,
      224.0,
    );
    final frame = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: frameSide,
      height: frameSide,
    );
    final frameRRect = RRect.fromRectAndRadius(
      frame,
      const Radius.circular(OvRadius.xl),
    );

    // Dim everything outside the frame (flat alpha, no gradient).
    final dimPath = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(frameRRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      dimPath,
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );

    // Scan line, inset 12px from the frame edges like Stitch.
    final scanY = frame.top + 12 + (frame.height - 24) * scanProgress;
    canvas.drawLine(
      Offset(frame.left + 12, scanY),
      Offset(frame.right - 12, scanY),
      Paint()
        ..color = scanColor
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _QrReticlePainter oldDelegate) =>
      oldDelegate.scanProgress != scanProgress ||
      oldDelegate.scanColor != scanColor;
}

class _ManualSecretSheet extends StatefulWidget {
  const _ManualSecretSheet();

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
            // Single-line title: scale down slightly instead of
            // wrapping to a second line (ellipsis as last resort).
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  context.l10n.totpEnterSecretKeyManually,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Symbols.close),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        Text(
          context.l10n.totpBase32SecretOrOtpauthURI,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: ov.onSurfaceVariant),
        ),
        const SizedBox(height: OvSpacing.gutterXs),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterMd,
            vertical: OvSpacing.gutterMd,
          ),
          decoration: BoxDecoration(
            color: ov.surfaceContainerLow,
            borderRadius: BorderRadius.circular(OvRadius.lg),
          ),
          child: Row(
            children: [
              Icon(Symbols.key, size: 20, color: ov.onSurfaceVariant),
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
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: OvSpacing.gutterMd),
            shape: const StadiumBorder(),
          ),
          child: Text(context.l10n.totpContinueToLink),
        ),
      ],
    );
  }
}

/// --- Post-scan account matching -------------------------------------
/// Confident matches only: exact normalized host/registrable-domain or
/// exact normalized brand (item name / domain label). No loose substring
/// matching ("Git" must not match GitHub, "Apple" must not match
/// pineapple.com, "Bank" must not match VPBank). Username/email is a
/// tiebreak between equally-matched accounts, never a match on its own.
/// No confident (or an ambiguous tied) match returns null so the UI
/// defaults to creating a new item instead of suggesting a wrong one.
const _genericBrandTokens = <String>{
  'account',
  'accounts',
  'id',
  'app',
  'login',
  'auth',
  'totp',
  '2fa',
  'otp',
  'www',
  'bank',
  'mail',
  'cloud',
  'drive',
  'music',
  'video',
  'shop',
  'store',
  'pay',
  'wallet',
  'security',
  'verify',
  'service',
  'services',
  'online',
  'web',
  'portal',
};

String _normBrand(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

Set<String> _brandTokens(String value) => value
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((t) => t.isNotEmpty && !_genericBrandTokens.contains(t))
    .toSet();

/// Host of a domain-like value ("accounts.google.com", a URI, an item
/// URI), or null when the value is a plain brand name ("GitHub").
String? _hostOf(String value) {
  var text = value.trim().toLowerCase();
  if (text.isEmpty) return null;
  if (!text.contains('://')) {
    if (!text.contains('.') || text.contains(' ') || text.contains('@')) {
      return null;
    }
    text = 'https://$text';
  }
  final host = Uri.tryParse(text)?.host
      .toLowerCase()
      .replaceFirst(RegExp(r'^www\.'), '')
      .replaceFirst(RegExp(r'\.$'), '');
  if (host == null || host.isEmpty || !host.contains('.')) return null;
  return host;
}

String _registrableDomain(String host) {
  final parts = host.split('.').where((e) => e.isNotEmpty).toList();
  if (parts.length <= 2) return parts.join('.');
  const secondLevel = {'co', 'com', 'net', 'org', 'ac', 'gov', 'edu'};
  if (parts.last.length == 2 && secondLevel.contains(parts[parts.length - 2])) {
    return parts.sublist(parts.length - 3).join('.');
  }
  return parts.sublist(parts.length - 2).join('.');
}

String _domainLabel(String host) => _registrableDomain(host).split('.').first;

int _totpMatchScore(
  VaultItem item, {
  required String issuer,
  required String account,
}) {
  final issuerHost = _hostOf(issuer);
  final hosts = <String>{};
  for (final uri in item.uris) {
    final host = _hostOf(uri);
    if (host != null) hosts.add(host);
  }
  final primary = item.primaryDomain;
  if (primary != null) {
    final host = _hostOf(primary);
    if (host != null) hosts.add(host);
  }

  var score = 0;
  if (issuerHost != null) {
    final registrable = _registrableDomain(issuerHost);
    if (hosts.any(
      (h) => h == issuerHost || _registrableDomain(h) == registrable,
    )) {
      score = 100;
    } else if (hosts.isEmpty &&
        _normBrand(item.name) == _normBrand(_domainLabel(issuerHost))) {
      // Issuer is a domain, item has no URI to contradict it, and the
      // item name is exactly that domain's brand.
      score = 90;
    }
    // A domain issuer never falls back to brand matching against an
    // item that has a different domain (apple.com != apple.org).
  } else {
    final issuerNorm = _normBrand(issuer);
    if (issuerNorm.isNotEmpty) {
      final labels = hosts.map(_domainLabel).toSet();
      if (_normBrand(item.name) == issuerNorm || labels.contains(issuerNorm)) {
        score = 90;
      } else {
        final issuerTokens = _brandTokens(issuer);
        final nameTokens = _brandTokens(item.name);
        if (issuerTokens.length == 1 &&
            (nameTokens.contains(issuerTokens.single) ||
                labels.contains(issuerTokens.single))) {
          // e.g. issuer "Google Account" -> {google} == name token.
          score = 70;
        } else if (issuerTokens.isNotEmpty &&
            nameTokens.isNotEmpty &&
            (nameTokens.containsAll(issuerTokens) ||
                issuerTokens.containsAll(nameTokens))) {
          // Whole-token subset only, e.g. "Google Drive" vs "Google".
          score = 60;
        }
      }
    }
  }

  if (score == 0 && issuer.trim().isEmpty && account.contains('@')) {
    final accountHost = _hostOf(account.split('@').last);
    if (accountHost != null &&
        hosts.any(
          (h) => _registrableDomain(h) == _registrableDomain(accountHost),
        )) {
      score = 80;
    }
  }

  if (score > 0) {
    // Tiebreak only: exact username/email. (No preference based on
    // existing 2FA: that could break a tie towards the wrong account
    // of the same service, so a true tie stays ambiguous -> null.)
    final username = (item.username ?? '').trim().toLowerCase();
    if (username.isNotEmpty && username == account.trim().toLowerCase()) {
      score += 5;
    }
  }
  return score;
}

VaultItem? _autoMatchLogin(
  List<VaultItem> logins, {
  required String issuer,
  required String account,
}) {
  VaultItem? best;
  var bestScore = 0;
  var secondScore = 0;
  for (final item in logins) {
    final score = _totpMatchScore(item, issuer: issuer, account: account);
    if (score > bestScore) {
      secondScore = bestScore;
      bestScore = score;
      best = item;
    } else if (score > secondScore) {
      secondScore = score;
    }
  }
  // Below threshold, or tied at the top (e.g. two accounts for the same
  // service and the scanned username matches neither): no suggestion.
  if (best == null || bestScore < 60 || bestScore <= secondScore) {
    return null;
  }
  return best;
}

/// 054 | Liên Kết Mã 2FA Sau Khi Quét (Light)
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
  bool _showAccountPicker = false;
  bool _editingUri = false;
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
    return (
      issuer: issuerParam.isNotEmpty ? issuerParam : label,
      account: label,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final logins = ref.watch(
      vaultStateProvider.select(
        (s) => s.activeItems
            .where((i) => i.kind == VaultItemKind.login)
            .toList(growable: false),
      ),
    );

    final meta = _parseOtpauth(_uriCtrl.text);
    final autoMatched = _autoMatchLogin(
      logins,
      issuer: meta.issuer,
      account: meta.account,
    );

    // Explicit target (from an item) or a confident auto-match only.
    // Never fall back to the first login: with no confident match the
    // screen defaults to creating a new item, with manual picking
    // still available below.
    final effectiveTarget =
        (_selectedLoginId != null
            ? logins.where((i) => i.id == _selectedLoginId).firstOrNull
            : null) ??
        autoMatched;
    final useNewMode = _createNew || effectiveTarget == null;
    final normalizedUri = _normalizeTotpInput(_uriCtrl.text);
    final validCode = _tryTotpCodeFor(normalizedUri);
    final previewCode = validCode ?? '------';
    final hasInvalidInput =
        _uriCtrl.text.trim().isNotEmpty && validCode == null;
    // Stitch 054 shows no URI field after a successful scan; keep it only
    // while the input is missing/invalid or the user is editing it.
    final showUriField = validCode == null || _editingUri;
    final issuerName = meta.issuer.isNotEmpty ? meta.issuer : '2FA';

    Widget radio(bool selected) {
      // Stitch 054: 20px Royal Blue disc with 8px white dot when selected.
      return Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          // No grey outline (Bui 17/12): unselected is a soft fill disc.
          color: selected
              ? ov.primaryContainer
              : ov.surfaceContainerHigh.withValues(alpha: 0.7),
        ),
        child: selected
            ? Center(
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ov.onPrimary,
                  ),
                ),
              )
            : null,
      );
    }

    String accountStatus(VaultItem item) {
      final user = item.username ?? '';
      final hasTotp = (item.totp ?? '').trim().isNotEmpty;
      final status = hasTotp
          ? (context.l10n.totpHas2FAOverwrite)
          : (context.l10n.totpNo2FAYet);
      return user.isEmpty ? status : '$user · $status';
    }

    Widget accountPicker() {
      return Container(
        padding: const EdgeInsets.all(OvSpacing.gutterSm),
        decoration: BoxDecoration(
          color: ov.surfaceContainerLow.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(OvRadius.xl),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterSm,
                vertical: OvSpacing.gutterXs,
              ),
              child: Text(
                context.l10n.totpChooseAnotherLoginAccount,
                style: textTheme.labelSmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
            ),
            for (final item in logins)
              Material(
                color: item.id == effectiveTarget?.id
                    ? ov.surfaceContainerLowest
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(OvRadius.lg),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() {
                    _selectedLoginId = item.id;
                    _createNew = false;
                    _showAccountPicker = false;
                  }),
                  hoverColor: ov.surfaceContainerLowest.withValues(alpha: 0.7),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterSm,
                      vertical: OvSpacing.gutterSm,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelLarge,
                          ),
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Flexible(
                          child: Text(
                            item.username ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: textTheme.bodySmall?.copyWith(
                              color: (item.totp ?? '').trim().isNotEmpty
                                  ? ov.warning
                                  : ov.onSurfaceVariant,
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
      );
    }

    // Stitch 054: dimmed camera backdrop, success pill, white bottom
    // sheet (radius-t 24) holding the whole linking form. PopScope:
    // back/swipe pops to the scanner when possible, otherwise exits
    // to the hub instead of being swallowed.
    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/totp');
      },
      child: Scaffold(
        backgroundColor: ov.inverseSurface,
        body: SafeArea(
          bottom: false,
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
                    Material(
                      color: ov.surfaceContainerLowest.withValues(alpha: 0.2),
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: () => context.canPop()
                            ? context.pop()
                            : context.go('/totp'),
                        customBorder: const CircleBorder(),
                        hoverColor: ov.surfaceContainerLowest.withValues(
                          alpha: 0.3,
                        ),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(
                            Symbols.arrow_back,
                            size: 20,
                            color: ov.inverseOnSurface,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterMd,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: ov.success.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(OvRadius.full),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Symbols.check_circle,
                                size: 14,
                                fill: 1.0,
                                color: ov.onPrimary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  context.l10n.totp2FAQRCodeRecognized,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: ov.onPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
              // Scanned viewfinder preview behind the sheet (Stitch 054).
              Opacity(
                opacity: 0.45,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: OvSpacing.gutterSm,
                  ),
                  child: Container(
                    width: 128,
                    height: 128,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                    ),
                    child: Icon(Symbols.qr_code_2, size: 32, color: ov.success),
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLowest,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(OvRadius.xl),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: ov.inverseSurface.withValues(alpha: 0.2),
                        blurRadius: 32,
                        spreadRadius: -12,
                        offset: const Offset(0, -6),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      OvSpacing.pageMargin,
                      OvSpacing.gutterMd,
                      OvSpacing.pageMargin,
                      OvSpacing.gutterXl + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: ov.outlineVariant.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(OvRadius.full),
                          ),
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterMd),
                      OvEntrance(
                        index: 0,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.l10n.totpLink2FACode,
                                    style: textTheme.headlineMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    context.l10n.totpChooseAnAccountToSaveThe,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: ov.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterSm),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterSm,
                                vertical: OvSpacing.gutterXs,
                              ),
                              decoration: BoxDecoration(
                                color: ov.primaryContainer.withValues(
                                  alpha: 0.1,
                                ),
                                borderRadius: BorderRadius.circular(
                                  OvRadius.full,
                                ),
                              ),
                              child: Text(
                                'TOTP · 30s',
                                style: OpenVaultTheme.monoStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ov.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterMd),
                      // Decoded token preview (Stitch 054).
                      OvEntrance(
                        index: 1,
                        child: Container(
                          padding: const EdgeInsets.all(OvSpacing.gutterMd),
                          decoration: BoxDecoration(
                            color: ov.surfaceContainerLow.withValues(
                              alpha: 0.9,
                            ),
                            borderRadius: BorderRadius.circular(OvRadius.xl),
                          ),
                          child: Row(
                            children: [
                              BrandAvatar(
                                title: issuerName,
                                fallbackIcon: Symbols.qr_code_2,
                                size: 40,
                                tintColor: ov.inverseSurface,
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      issuerName,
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
                              const SizedBox(width: OvSpacing.gutterMd),
                              TotpCountdownRing(
                                code: previewCode,
                                layout: TotpRingLayout.codeWithRemaining,
                                codeFontSize: 16,
                                codeColor: ov.primaryContainer,
                                remainingLabel: context.l10n.totpExpiresIn,
                                onRefresh: () => setState(() {}),
                                onCopied: () => _copyTotpCode(
                                  context,
                                  ref,
                                  name: issuerName,
                                  code: previewCode,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (showUriField) ...[
                        const SizedBox(height: OvSpacing.gutterMd),
                        Text(
                          l10n.totpManualUri,
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterXs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterMd,
                            vertical: OvSpacing.gutterMd,
                          ),
                          decoration: BoxDecoration(
                            color: ov.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(OvRadius.lg),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Symbols.link,
                                size: 20,
                                color: ov.onSurfaceVariant,
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: TextField(
                                  controller: _uriCtrl,
                                  onChanged: (_) =>
                                      setState(() => _editingUri = true),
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
                            context.l10n.totpInvalid2FASecretOrOtpauthURI,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.error,
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: OvSpacing.gutterMd),
                      Padding(
                        padding: const EdgeInsets.only(
                          left: OvSpacing.gutterXs,
                        ),
                        child: Text(
                          (context.l10n.totpLinkingOption).toUpperCase(),
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.onSurfaceVariant,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      if (effectiveTarget != null) ...[
                        OvEntrance(
                          index: 2,
                          child: Container(
                            decoration: _flatCardDecoration(
                              ov,
                              color: !useNewMode
                                  ? ov.surfaceContainerLowest
                                  : ov.surfaceContainerLowest.withValues(
                                      alpha: 0.8,
                                    ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => setState(() => _createNew = false),
                                hoverColor: ov.surfaceContainerLow.withValues(
                                  alpha: 0.6,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(
                                    OvSpacing.gutterMd,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          radio(!useNewMode),
                                          const SizedBox(
                                            width: OvSpacing.gutterSm,
                                          ),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Wrap(
                                                  spacing: OvSpacing.gutterSm,
                                                  runSpacing:
                                                      OvSpacing.gutterXs,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      context
                                                          .l10n
                                                          .totpUpdateExistingAccount,
                                                      style:
                                                          textTheme.titleMedium,
                                                    ),
                                                    if (autoMatched?.id ==
                                                        effectiveTarget.id)
                                                      Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 8,
                                                              vertical: 2,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: ov.success
                                                              .withValues(
                                                                alpha: 0.15,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                OvRadius.full,
                                                              ),
                                                        ),
                                                        child: Text(
                                                          context
                                                              .l10n
                                                              .totpAutoMatched,
                                                          style: textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                                color:
                                                                    ov.success,
                                                              ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                Text(
                                                  context
                                                      .l10n
                                                      .totpAttachThis2FACodeToA,
                                                  style: textTheme.bodySmall
                                                      ?.copyWith(
                                                        color:
                                                            ov.onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(
                                        height: OvSpacing.gutterSm,
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 28,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: OvSpacing.gutterMd,
                                            vertical: OvSpacing.gutterSm,
                                          ),
                                          decoration: BoxDecoration(
                                            color: ov.surfaceContainerLow,
                                            borderRadius: BorderRadius.circular(
                                              OvRadius.lg,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Symbols.passkey,
                                                size: 20,
                                                color: ov.primary,
                                              ),
                                              const SizedBox(
                                                width: OvSpacing.gutterSm,
                                              ),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      effectiveTarget.name,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style:
                                                          textTheme.labelLarge,
                                                    ),
                                                    Text(
                                                      accountStatus(
                                                        effectiveTarget,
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
                                              if (logins.length > 1)
                                                TextButton(
                                                  style: TextButton.styleFrom(
                                                    foregroundColor: ov.primary,
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: OvSpacing
                                                              .gutterSm,
                                                        ),
                                                    minimumSize: const Size(
                                                      0,
                                                      36,
                                                    ),
                                                    tapTargetSize:
                                                        MaterialTapTargetSize
                                                            .shrinkWrap,
                                                  ),
                                                  onPressed: () => setState(
                                                    () => _showAccountPicker =
                                                        !_showAccountPicker,
                                                  ),
                                                  child: Text(
                                                    context.l10n.totpChange,
                                                    style: textTheme.labelSmall
                                                        ?.copyWith(
                                                          color: ov.primary,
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
                              ),
                            ),
                          ),
                        ),
                        if (_showAccountPicker) ...[
                          const SizedBox(height: OvSpacing.gutterSm),
                          accountPicker(),
                        ],
                        const SizedBox(height: OvSpacing.gutterSm),
                      ],
                      if (effectiveTarget == null && logins.isNotEmpty) ...[
                        OvEntrance(
                          index: 2,
                          child: Container(
                            decoration: _flatCardDecoration(
                              ov,
                              color: ov.surfaceContainerLowest.withValues(
                                alpha: 0.8,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => setState(
                                  () =>
                                      _showAccountPicker = !_showAccountPicker,
                                ),
                                hoverColor: ov.surfaceContainerLow.withValues(
                                  alpha: 0.6,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(
                                    OvSpacing.gutterMd,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: radio(false),
                                      ),
                                      const SizedBox(width: OvSpacing.gutterSm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              context
                                                  .l10n
                                                  .totpUpdateExistingAccount,
                                              style: textTheme.titleMedium,
                                            ),
                                            Text(
                                              context
                                                  .l10n
                                                  .totpChooseAnotherLoginAccount,
                                              style: textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: ov.onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        _showAccountPicker
                                            ? Symbols.expand_less
                                            : Symbols.expand_more,
                                        size: 20,
                                        color: ov.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_showAccountPicker) ...[
                          const SizedBox(height: OvSpacing.gutterSm),
                          accountPicker(),
                        ],
                        const SizedBox(height: OvSpacing.gutterSm),
                      ],
                      OvEntrance(
                        index: 3,
                        child: Container(
                          decoration: _flatCardDecoration(
                            ov,
                            color: useNewMode
                                ? ov.surfaceContainerLowest
                                : ov.surfaceContainerLowest.withValues(
                                    alpha: 0.8,
                                  ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => setState(() => _createNew = true),
                              hoverColor: ov.surfaceContainerLow.withValues(
                                alpha: 0.6,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(
                                  OvSpacing.gutterMd,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: radio(useNewMode),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterSm),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            context.l10n.totpCreateNewLoginItem,
                                            style: textTheme.titleMedium,
                                          ),
                                          Text(
                                            context.l10n
                                                .totpCreateANewItemWithThis(
                                                  issuerName,
                                                ),
                                            style: textTheme.bodySmall
                                                ?.copyWith(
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
                      ),
                      const SizedBox(height: OvSpacing.gutterMd),
                      // Stitch 054 actions: 4/12 rescan, 8/12 confirm.
                      OvEntrance(
                        index: 4,
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: FilledButton.icon(
                                onPressed: () => context.canPop()
                                    ? context.pop()
                                    : context.pushReplacement('/totp/scan'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: ov.surfaceContainerLow,
                                  foregroundColor: ov.onSurface,
                                  elevation: 0,
                                  minimumSize: const Size(0, 52),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: OvSpacing.gutterSm,
                                    vertical: OvSpacing.gutterMd,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(
                                  Symbols.qr_code_scanner,
                                  size: 18,
                                ),
                                label: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    context.l10n.watchtowerRescan,
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterSm),
                            Expanded(
                              flex: 8,
                              child: FilledButton.icon(
                                onPressed: validCode == null
                                    ? null
                                    : () async {
                                        final notifier = ref.read(
                                          vaultStateProvider.notifier,
                                        );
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
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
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
                                  elevation: 0,
                                  minimumSize: const Size(0, 52),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: OvSpacing.gutterMd,
                                    horizontal: OvSpacing.gutterMd,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(Symbols.link, size: 18),
                                label: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    !useNewMode
                                        ? (context.l10n.totpAttachTo(
                                            effectiveTarget.name,
                                          ))
                                        : (context.l10n.totpCreateNewItem),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
