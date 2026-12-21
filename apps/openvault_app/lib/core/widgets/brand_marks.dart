import 'dart:math' as math;

import 'package:flutter/material.dart';

/// OpenVault brand marks, drawn from the logo 1A geometry: two thick
/// C arcs split by a vertical slit, with a small centre dot.
///
/// [VaultPlusIcon] is the Vault+ KET-3 mark: the same split arcs with
/// exactly 8 short dashed ticks close around the centre dot, like a
/// safe combination-dial handle. No plus, no triangle pointer.
class VaultPlusIcon extends StatelessWidget {
  const VaultPlusIcon({
    super.key,
    required this.size,
    required this.color,
    this.outline = false,
    this.strokeScale = 1.0,
  });

  final double size;
  final Color color;

  /// Twotone outline variant for inactive/nav use: the two side arcs
  /// are stroked (not solid) over a faint fill, and the 8-tick dial
  /// plus centre dot are outlines, matching Home/Kho nav weight.
  /// Selected/hero surfaces keep the solid mark.
  final bool outline;

  /// Keeps outline stroke at nominal weight when painted larger
  /// for optical sizing (nav Vault+).
  final double strokeScale;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BrandMarkPainter(
          color,
          ticks: true,
          outline: outline,
          strokeScale: strokeScale,
        ),
      ),
    );
  }
}

/// Plain 1A split-O mark (no ticks), e.g. inside the unlock emblem.
class OpenVaultMark extends StatelessWidget {
  const OpenVaultMark({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _BrandMarkPainter(color, ticks: false)),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter(
    this.color, {
    required this.ticks,
    this.outline = false,
    this.strokeScale = 1.0,
  });

  final Color color;
  final bool ticks;
  final bool outline;
  final double strokeScale;

  @override
  void paint(Canvas canvas, Size size) {
    paintBrandMark(
      canvas,
      Rect.fromLTWH(0, 0, size.width, size.height),
      color,
      ticks: ticks,
      outline: outline,
      strokeScale: strokeScale,
    );
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter old) =>
      old.color != color ||
      old.ticks != ticks ||
      old.outline != outline ||
      old.strokeScale != strokeScale;
}

/// Paints the split-O mark into [rect]. Shared by the widgets above
/// and the nav-bar foreground mask so both render identically.
void paintBrandMark(
  Canvas canvas,
  Rect rect,
  Color color, {
  required bool ticks,
  bool outline = false,
  double strokeScale = 1.0,
}) {
  final c = rect.center;
  final rOut = rect.shortestSide * 0.46;
  final rIn = rOut * 15 / 26;
  final halfSlit = rOut * 3 / 26;
  final paint = Paint()..color = color;

  Path arc({required bool left}) {
    final sign = left ? -1.0 : 1.0;
    final yo = math.sqrt(rOut * rOut - halfSlit * halfSlit);
    final yi = math.sqrt(rIn * rIn - halfSlit * halfSlit);
    final x = c.dx + sign * halfSlit;
    final path = Path()..moveTo(x, c.dy - yo);
    // Outer edge, the short way around the outside.
    path.arcTo(
      Rect.fromCircle(center: c, radius: rOut),
      math.atan2(-yo, sign * halfSlit),
      sign * (math.pi - 2 * math.asin(halfSlit / rOut)),
      false,
    );
    path.lineTo(x, c.dy + yi);
    // Inner edge back up.
    path.arcTo(
      Rect.fromCircle(center: c, radius: rIn),
      math.atan2(yi, sign * halfSlit),
      -sign * (math.pi - 2 * math.asin(halfSlit / rIn)),
      false,
    );
    path.close();
    return path;
  }

  if (!outline) {
    canvas.drawPath(arc(left: true), paint);
    canvas.drawPath(arc(left: false), paint);
  } else {
    // Twotone outline: 1.5-on-24-grid stroke at the same 0.16 pale
    // alpha as the Home/Kho secondary fill; centre dial stays full.
    final strokeW = rect.shortestSide * strokeScale * 1.5 / 24;
    final faint = Paint()..color = color.withValues(alpha: 0.16);
    final stroke = Paint()
      ..color = color.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeJoin = StrokeJoin.round;
    for (final left in [true, false]) {
      final path = arc(left: left);
      canvas.drawPath(path, faint);
      canvas.drawPath(path, stroke);
    }
  }

  if (ticks) {
    final tickPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = outline
          ? rect.shortestSide * strokeScale * 1.5 / 24
          : rOut * 0.075
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = (22.5 + i * 45) * math.pi / 180;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * (rOut * 0.24),
        c + dir * (rOut * 0.37),
        tickPaint,
      );
    }
  }

  if (outline) {
    canvas.drawCircle(
      c,
      rOut * 0.125,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = rect.shortestSide * strokeScale * 1.5 / 24,
    );
  } else {
    canvas.drawCircle(c, rOut * (ticks ? 0.125 : 4.5 / 26), paint);
  }
}
