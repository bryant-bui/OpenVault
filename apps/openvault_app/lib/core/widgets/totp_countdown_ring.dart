import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../data/vault_repository.dart';
import '../theme/ov_theme.dart';

import '../../l10n/app_localizations.dart';
import 'ov_icon.dart';

/// How [TotpCountdownRing] arranges the code and the countdown.
///
/// - [ringFirst]: ring then code (item detail and other existing callers).
/// - [codeFirst]: code then ring, as in the Stitch 2FA hub list rows
///   (017: mono headline code, 36px ring with `9s`/`27s` inside).
/// - [ringOnly]: just the ring (Stitch 017 pinned hero header, 44px white
///   ring); the code is rendered by the caller and refreshed through
///   [TotpCountdownRing.onRefresh] when the period rolls over.
/// - [codeWithRemaining]: code with `Còn 22s` underneath and no ring
///   (Stitch 054 decoded-token preview card).
enum TotpRingLayout { ringFirst, codeFirst, ringOnly, codeWithRemaining }

class TotpCountdownRing extends StatefulWidget {
  const TotpCountdownRing({
    super.key,
    required this.code,
    this.periodSeconds = 30,
    this.remainingSeconds,
    this.compact = false,
    this.showCopyIcon = true,
    this.onRefresh,
    this.onCopied,
    this.layout = TotpRingLayout.ringFirst,
    this.ringSize,
    this.codeFontSize,
    this.codeColor,
    this.ringColor,
    this.trackColor,
    this.remainingLabel,
  });

  final String code;
  final int periodSeconds;
  final int? remainingSeconds;
  final bool compact;
  final bool showCopyIcon;
  final VoidCallback? onRefresh;
  final VoidCallback? onCopied;
  final TotpRingLayout layout;

  /// Overrides the ring diameter (Stitch: 44 hero, 36 list rows).
  final double? ringSize;

  /// Overrides the mono code size (Stitch: 20 list rows, 16 link preview).
  final double? codeFontSize;

  /// Overrides the code colour; urgency red still wins at <= 5s unless the
  /// caller also pins [ringColor] (e.g. the white hero ring).
  final Color? codeColor;

  /// Pins ring + countdown text colour (e.g. white on the royal hero card).
  final Color? ringColor;

  /// Pins the ring track colour (e.g. white at 22% on the hero card).
  final Color? trackColor;

  /// Prefix for the remaining-seconds line in
  /// [TotpRingLayout.codeWithRemaining] (`Còn` / `Expires in`).
  final String? remainingLabel;

  @override
  State<TotpCountdownRing> createState() => _TotpCountdownRingState();
}

class _TotpCountdownRingState extends State<TotpCountdownRing> {
  Timer? _timer;
  late int _remaining;

  @override
  void initState() {
    super.initState();
    _remaining = widget.remainingSeconds ?? _computeRemaining();
    _scheduleTick();
  }

  @override
  void didUpdateWidget(TotpCountdownRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.periodSeconds != widget.periodSeconds ||
        oldWidget.remainingSeconds != widget.remainingSeconds) {
      _remaining = widget.remainingSeconds ?? _computeRemaining();
    }
  }

  /// Tick on the next wall-clock second boundary so the countdown and the
  /// code rollover stay in step with the real TOTP period.
  void _scheduleTick() {
    _timer?.cancel();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final delayMs = 1000 - (nowMs % 1000);
    _timer = Timer(Duration(milliseconds: delayMs), () {
      if (!mounted) return;
      final next = _computeRemaining();
      final rolledOver = next > _remaining;
      setState(() => _remaining = next);
      if (rolledOver) widget.onRefresh?.call();
      _scheduleTick();
    });
  }

  int _computeRemaining() {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final elapsed = nowSec % widget.periodSeconds;
    return widget.periodSeconds - elapsed;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatGroupedCode(String raw) {
    final clean = raw.replaceAll(RegExp(r'\s+'), '');
    if (clean.length == 6) {
      return '${clean.substring(0, 3)} ${clean.substring(3)}';
    }
    if (clean.length == 8) {
      return '${clean.substring(0, 4)} ${clean.substring(4)}';
    }
    return clean;
  }

  void _handleTap() {
    // Never copy a placeholder (`------`) for an unparseable secret.
    if (!RegExp(r'^\d+$').hasMatch(widget.code.trim())) return;
    HapticFeedback.selectionClick();
    if (widget.onCopied != null) {
      // Caller copies through the sensitive-clipboard countdown.
      widget.onCopied!.call();
    } else {
      // Same sensitive-copy path as everywhere else: auto-clear +
      // copy notification, never a plain clipboard write.
      ProviderScope.containerOf(context)
          .read(clipboardCountdownProvider.notifier)
          .copySensitive(label: '2FA', value: widget.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final progress = (_remaining / widget.periodSeconds).clamp(0.0, 1.0);
    final isUrgent = _remaining <= 5;
    final isWarning = !isUrgent && _remaining <= 10;

    // Stitch 017 urgency colours: success normally, tertiary at <= 10s,
    // error at <= 5s (code turns error too). A pinned ringColor (hero)
    // keeps the whole ring that colour regardless of urgency.
    final urgencyColor = isUrgent
        ? ov.error
        : isWarning
        ? ov.tertiary
        : ov.success;
    final ringColor =
        widget.ringColor ??
        (widget.layout == TotpRingLayout.ringFirst && !isUrgent
            ? ov.primaryContainer
            : urgencyColor);
    final trackColor =
        widget.trackColor ??
        (isUrgent && widget.ringColor == null
            ? ov.errorContainer.withValues(alpha: 0.8)
            : ov.outlineVariant.withValues(alpha: 0.5));
    final codeColor = isUrgent && widget.ringColor == null
        ? ov.error
        : (widget.codeColor ?? ov.onSurface);
    final ringSize = widget.ringSize ?? (widget.compact ? 36.0 : 40.0);
    final codeFontSize = widget.codeFontSize ?? (widget.compact ? 20.0 : 22.0);

    final ring = SizedBox(
      width: ringSize,
      height: ringSize,
      child: CustomPaint(
        painter: _TotpRingPainter(
          progress: progress,
          trackColor: trackColor,
          activeColor: ringColor,
          strokeWidth: ringSize < 24 ? 2 : 3,
        ),
        // Cap-height rings (item detail) are too small for a legible
        // seconds label; the arc alone carries the countdown there.
        child: ringSize < 24
            ? null
            : Center(
                child: Text(
                  widget.layout == TotpRingLayout.ringFirst
                      ? '$_remaining'
                      : '${_remaining}s',
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ringColor,
                  ),
                ),
              ),
      ),
    );

    final code = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        _formatGroupedCode(widget.code),
        style: OpenVaultTheme.monoStyle(
          fontSize: codeFontSize,
          fontWeight: FontWeight.w600,
          color: codeColor,
        ).copyWith(letterSpacing: 0.5),
      ),
    );

    final Widget content = switch (widget.layout) {
      TotpRingLayout.ringOnly => ring,
      TotpRingLayout.codeWithRemaining => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          code,
          Text(
            '${widget.remainingLabel ?? 'Còn'} ${_remaining}s',
            style: OpenVaultTheme.monoStyle(
              fontSize: 12,
              color: isUrgent ? ov.error : ov.onSurfaceVariant,
            ),
          ),
        ],
      ),
      TotpRingLayout.codeFirst => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: code),
          const SizedBox(width: OvSpacing.gutterLg),
          ring,
        ],
      ),
      TotpRingLayout.ringFirst => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ring,
          const SizedBox(width: OvSpacing.gutterMd),
          Flexible(child: code),
          if (!widget.compact && widget.showCopyIcon) ...[
            const SizedBox(width: OvSpacing.gutterSm),
            Tooltip(
              message: l10n.copyCode,
              child: OvIcon(
                Symbols.content_copy,
                size: 18,
                color: ov.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    };

    return InkWell(
      borderRadius: BorderRadius.circular(OvRadius.md),
      hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.6),
      onTap: _handleTap,
      // Existing ringFirst callers (item detail) relied on this inset.
      child: widget.layout == TotpRingLayout.ringFirst
          ? Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterSm,
                vertical: OvSpacing.gutterXs,
              ),
              child: content,
            )
          : content,
    );
  }
}

class _TotpRingPainter extends CustomPainter {
  const _TotpRingPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color trackColor;
  final Color activeColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.width - strokeWidth) * 0.5;
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    final activePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = activeColor;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _TotpRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.strokeWidth != strokeWidth;
}
