import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';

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
  });

  final String code;
  final int periodSeconds;
  final int? remainingSeconds;
  final bool compact;
  final bool showCopyIcon;
  final VoidCallback? onRefresh;
  final VoidCallback? onCopied;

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
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final next = _computeRemaining();
      setState(() => _remaining = next);
      if (next == widget.periodSeconds) {
        widget.onRefresh?.call();
      }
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

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final progress = (_remaining / widget.periodSeconds).clamp(0.0, 1.0);
    final isUrgent = _remaining <= 5;
    final ringColor = isUrgent ? ov.error : ov.primaryContainer;
    final ringSize = widget.compact ? 28.0 : 40.0;

    return InkWell(
      borderRadius: BorderRadius.circular(OvRadius.md),
      onTap: () {
        Clipboard.setData(ClipboardData(text: widget.code));
        HapticFeedback.selectionClick();
        widget.onCopied?.call();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterSm,
          vertical: OvSpacing.gutterXs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: ringSize,
              height: ringSize,
              child: CustomPaint(
                painter: _TotpRingPainter(
                  progress: progress,
                  trackColor: ov.surfaceContainerHighest,
                  activeColor: ringColor,
                  strokeWidth: widget.compact ? 2.5 : 3.5,
                ),
                child: Center(
                  child: Text(
                    '$_remaining',
                    style: OpenVaultTheme.monoStyle(
                      fontSize: widget.compact ? 10 : 12,
                      fontWeight: FontWeight.w600,
                      color: ringColor,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: OvSpacing.gutterMd),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _formatGroupedCode(widget.code),
                  style: OpenVaultTheme.monoStyle(
                    fontSize: widget.compact ? 16 : 22,
                    fontWeight: FontWeight.w600,
                    color: isUrgent ? ov.error : ov.onSurface,
                  ),
                ),
              ),
            ),
            if (!widget.compact && widget.showCopyIcon) ...[
              const SizedBox(width: OvSpacing.gutterSm),
              Tooltip(
                message: l10n.copyCode,
                child: Icon(
                  Symbols.content_copy,
                  size: 18,
                  color: ov.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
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
      oldDelegate.progress != progress || oldDelegate.activeColor != activeColor;
}
