import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Twotone glyph registry: mapped SVG paths keyed by the Material
/// Symbol code point they replace.
///
/// Parent exports Twotone SVGs from Figma and generates entries here:
/// the outline tone renders in the icon colour (navy Light / white
/// Dark / accent when selected), the accent tone renders as the
/// selective solid fill inside the outline. Glyphs not yet mapped
/// fall back to the interim duotone Material Symbol in OvIcon, so
/// coverage can land tier by tier without touching call sites.
enum OvGlyphTone { outline, accent }

class OvGlyphPath {
  const OvGlyphPath(
    this.d, {
    this.tone = OvGlyphTone.outline,
    this.filled = true,
  });

  /// SVG path data (M/L/H/V/C/S/Q/T/A/Z, absolute or relative).
  final String d;
  final OvGlyphTone tone;

  /// True: fill the path. False: stroke it with the consistent
  /// medium stroke (round caps/joins).
  final bool filled;
}

class OvTwotoneGlyph {
  const OvTwotoneGlyph({this.viewBox = 24, required this.paths});

  final double viewBox;
  final List<OvGlyphPath> paths;
}

/// Generated mapping goes here, e.g.
/// `0xe872: OvTwotoneGlyph(paths: [OvGlyphPath('M...'), ...])`
/// (key = the Symbols codePoint at export time).
const Map<int, OvTwotoneGlyph> ovTwotoneGlyphs = {};

/// Paints a mapped glyph into a square of [size] logical pixels.
class OvTwotoneGlyphPainter extends CustomPainter {
  const OvTwotoneGlyphPainter({
    required this.glyph,
    required this.color,
    required this.accentAlpha,
  });

  final OvTwotoneGlyph glyph;
  final Color color;
  final double accentAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / glyph.viewBox;
    canvas.save();
    canvas.scale(scale, scale);
    for (final p in glyph.paths) {
      final path = parseSvgPath(p.d);
      final toneColor = p.tone == OvGlyphTone.accent
          ? color.withValues(alpha: accentAlpha)
          : color;
      final paint = Paint()
        ..color = toneColor
        ..style = p.filled ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = glyph.viewBox * 2 / 24
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OvTwotoneGlyphPainter old) =>
      old.glyph != glyph ||
      old.color != color ||
      old.accentAlpha != accentAlpha;
}

/// Minimal SVG path parser covering the commands Figma exports:
/// M/m L/l H/h V/v C/c S/s Q/q T/t A/a Z/z.
Path parseSvgPath(String d) {
  final path = Path();
  final tokens = RegExp(r'[MLHVCSQTAZmlhvcsqtaz]|-?\d*\.?\d+(?:e[-+]?\d+)?')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();
  var i = 0;
  var cmd = '';
  var cx = 0.0, cy = 0.0; // current point
  var sx = 0.0, sy = 0.0; // subpath start
  double? pcx, pcy; // previous cubic control point
  double? pqx, pqy; // previous quadratic control point

  bool isCmd(String t) => RegExp(r'^[MLHVCSQTAZmlhvcsqtaz]$').hasMatch(t);
  double num() => double.parse(tokens[i++]);
  bool hasNum() => i < tokens.length && !isCmd(tokens[i]);

  while (i < tokens.length) {
    if (isCmd(tokens[i])) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    switch (cmd.toUpperCase()) {
      case 'Z':
        path.close();
        cx = sx;
        cy = sy;
        pcx = pcy = pqx = pqy = null;
        cmd = '';
      case 'M':
        var first = true;
        while (hasNum()) {
          var x = num(), y = num();
          if (rel) {
            x += cx;
            y += cy;
          }
          if (first) {
            path.moveTo(x, y);
            sx = x;
            sy = y;
            first = false;
          } else {
            path.lineTo(x, y);
          }
          cx = x;
          cy = y;
        }
        pcx = pcy = pqx = pqy = null;
      case 'L':
        while (hasNum()) {
          var x = num(), y = num();
          if (rel) {
            x += cx;
            y += cy;
          }
          path.lineTo(x, y);
          cx = x;
          cy = y;
        }
        pcx = pcy = pqx = pqy = null;
      case 'H':
        while (hasNum()) {
          var x = num();
          if (rel) x += cx;
          path.lineTo(x, cy);
          cx = x;
        }
        pcx = pcy = pqx = pqy = null;
      case 'V':
        while (hasNum()) {
          var y = num();
          if (rel) y += cy;
          path.lineTo(cx, y);
          cy = y;
        }
        pcx = pcy = pqx = pqy = null;
      case 'C':
        while (hasNum()) {
          var x1 = num(), y1 = num(), x2 = num(), y2 = num();
          var x = num(), y = num();
          if (rel) {
            x1 += cx;
            y1 += cy;
            x2 += cx;
            y2 += cy;
            x += cx;
            y += cy;
          }
          path.cubicTo(x1, y1, x2, y2, x, y);
          pcx = x2;
          pcy = y2;
          pqx = pqy = null;
          cx = x;
          cy = y;
        }
      case 'S':
        while (hasNum()) {
          var x2 = num(), y2 = num(), x = num(), y = num();
          if (rel) {
            x2 += cx;
            y2 += cy;
            x += cx;
            y += cy;
          }
          final x1 = pcx == null ? cx : 2 * cx - pcx;
          final y1 = pcy == null ? cy : 2 * cy - pcy;
          path.cubicTo(x1, y1, x2, y2, x, y);
          pcx = x2;
          pcy = y2;
          pqx = pqy = null;
          cx = x;
          cy = y;
        }
      case 'Q':
        while (hasNum()) {
          var x1 = num(), y1 = num(), x = num(), y = num();
          if (rel) {
            x1 += cx;
            y1 += cy;
            x += cx;
            y += cy;
          }
          path.quadraticBezierTo(x1, y1, x, y);
          pqx = x1;
          pqy = y1;
          pcx = pcy = null;
          cx = x;
          cy = y;
        }
      case 'T':
        while (hasNum()) {
          var x = num(), y = num();
          if (rel) {
            x += cx;
            y += cy;
          }
          final x1 = pqx == null ? cx : 2 * cx - pqx;
          final y1 = pqy == null ? cy : 2 * cy - pqy;
          path.quadraticBezierTo(x1, y1, x, y);
          pqx = x1;
          pqy = y1;
          pcx = pcy = null;
          cx = x;
          cy = y;
        }
      case 'A':
        while (hasNum()) {
          final rx = num(), ry = num(), rot = num();
          final large = num() != 0, sweep = num() != 0;
          var x = num(), y = num();
          if (rel) {
            x += cx;
            y += cy;
          }
          path.arcToPoint(
            Offset(x, y),
            radius: Radius.elliptical(rx, ry),
            rotation: rot * math.pi / 180,
            largeArc: large,
            clockwise: sweep,
          );
          pcx = pcy = pqx = pqy = null;
          cx = x;
          cy = y;
        }
      default:
        i++;
    }
  }
  return path;
}
