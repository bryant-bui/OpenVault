import 'dart:math' as math;

import 'package:flutter/material.dart';

/// OpenVault brand marks, drawn from the logo 1A geometry: two thick
/// C arcs split by a vertical slit, with a small centre dot.
///
/// [VaultPlusIcon] is the Vault+ KET-3 mark: the same split arcs with
/// exactly 8 short dashed ticks close around the centre dot, like a
/// safe combination-dial handle. No plus, no triangle pointer.
class VaultPlusIcon extends StatelessWidget {
  const VaultPlusIcon({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _BrandMarkPainter(color, ticks: true)),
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
  const _BrandMarkPainter(this.color, {required this.ticks});

  final Color color;
  final bool ticks;

  @override
  void paint(Canvas canvas, Size size) {
    paintBrandMark(
      canvas,
      Rect.fromLTWH(0, 0, size.width, size.height),
      color,
      ticks: ticks,
    );
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter old) =>
      old.color != color || old.ticks != ticks;
}

/// Paints the split-O mark into [rect]. Shared by the widgets above
/// and the nav-bar foreground mask so both render identically.
void paintBrandMark(
  Canvas canvas,
  Rect rect,
  Color color, {
  required bool ticks,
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

  canvas.drawPath(arc(left: true), paint);
  canvas.drawPath(arc(left: false), paint);

  if (ticks) {
    final tickPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = rOut * 0.075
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

  canvas.drawCircle(c, rOut * (ticks ? 0.125 : 4.5 / 26), paint);
}
