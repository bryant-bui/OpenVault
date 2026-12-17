import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/ov_theme.dart';

enum OvGlassStyle { pill, surface, sheet }

class OvLiquidGlassSurface extends StatelessWidget {
  const OvLiquidGlassSurface({
    super.key,
    required this.child,
    this.style = OvGlassStyle.surface,
    this.borderRadius,
    this.isCircle = false,
    this.tintColor,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.showBorder = false,
    this.showShadow = true,
  });

  final Widget child;
  final OvGlassStyle style;
  final BorderRadius? borderRadius;
  final bool isCircle;
  final Color? tintColor;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool showBorder;
  final bool showShadow;

  OvGlassSpec get _spec => switch (style) {
        OvGlassStyle.pill => OvGlassParams.pill,
        OvGlassStyle.surface => OvGlassParams.surface,
        OvGlassStyle.sheet => OvGlassParams.sheet,
      };

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final spec = _spec;
    final resolvedTint = tintColor ??
        ov.surfaceContainerLowest.withValues(
          alpha: style == OvGlassStyle.pill ? 0.62 : 0.78,
        );
    final shapeRadius = isCircle
        ? BorderRadius.circular(OvRadius.full)
        : (borderRadius ?? BorderRadius.circular(OvRadius.md));

    final dropColor = style == OvGlassStyle.sheet
        ? ov.inverseSurface.withValues(alpha: 0.20)
        : ov.secondary.withValues(alpha: 0.20);
    final dropBlur = style == OvGlassStyle.sheet
        ? 30.0
        : (style == OvGlassStyle.pill ? 22.0 : 18.0);
    final dropOffsetY = style == OvGlassStyle.sheet
        ? 12.0
        : (style == OvGlassStyle.pill ? 8.0 : 6.0);

    final inner = Container(
      decoration: BoxDecoration(
        borderRadius: shapeRadius,
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: dropColor,
                  blurRadius: dropBlur,
                  offset: Offset(0, dropOffsetY),
                ),
              ]
            : const [],
      ),
      child: ClipRRect(
        borderRadius: shapeRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: spec.frostDp,
            sigmaY: spec.frostDp,
          ),
          child: CustomPaint(
            painter: _LiquidGlassLensPainter(
              spec: spec,
              tintColor: resolvedTint,
              accentColor: ov.primaryContainer,
              secondaryTint: ov.secondaryContainer,
              specularColor: ov.surfaceContainerLowest,
              innerShadowColor: ov.onSecondaryContainer.withValues(alpha: 0.14),
              isCircle: isCircle,
              borderRadius: shapeRadius,
              isDark: ov.isDark,
              showBorder: showBorder,
            ),
            child: Padding(
              padding: padding,
              child: child,
            ),
          ),
        ),
      ),
    );

    if (onTap == null) return inner;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: shapeRadius,
        onTap: onTap,
        child: inner,
      ),
    );
  }
}

class _LiquidGlassLensPainter extends CustomPainter {
  const _LiquidGlassLensPainter({
    required this.spec,
    required this.tintColor,
    required this.accentColor,
    required this.secondaryTint,
    required this.specularColor,
    required this.innerShadowColor,
    required this.isCircle,
    required this.borderRadius,
    required this.isDark,
    this.showBorder = false,
  });

  final OvGlassSpec spec;
  final Color tintColor;
  final Color accentColor;
  final Color secondaryTint;
  final Color specularColor;
  final Color innerShadowColor;
  final bool isCircle;
  final BorderRadius borderRadius;
  final bool isDark;
  final bool showBorder;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final rect = Offset.zero & size;
    final maxR = math.min(size.width, size.height) * 0.5;
    final tl = isCircle ? maxR : borderRadius.topLeft.x.clamp(0.0, maxR);
    final tr = isCircle ? maxR : borderRadius.topRight.x.clamp(0.0, maxR);
    final br = isCircle ? maxR : borderRadius.bottomRight.x.clamp(0.0, maxR);
    final bl = isCircle ? maxR : borderRadius.bottomLeft.x.clamp(0.0, maxR);

    final rrect = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular(tl),
      topRight: Radius.circular(tr),
      bottomRight: Radius.circular(br),
      bottomLeft: Radius.circular(bl),
    );

    // 1. Plain solid fill (Bui 2026-12-17: no gradient on cards/buttons;
    // white/surface tint with its existing alpha for the glass look).
    final lensPaint = Paint()..color = tintColor;
    canvas.drawRRect(rrect, lensPaint);

    if (!showBorder) return;

    // 2. Soft internal top highlight bevel simulating refracted glass thickness.
    final insetRect = rect.deflate(1.2);
    final innerRRect = RRect.fromRectAndCorners(
      insetRect,
      topLeft: Radius.circular(math.max(0.0, tl - 1.2)),
      topRight: Radius.circular(math.max(0.0, tr - 1.2)),
      bottomRight: Radius.circular(math.max(0.0, br - 1.2)),
      bottomLeft: Radius.circular(math.max(0.0, bl - 1.2)),
    );
    canvas.drawRRect(
      innerRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            specularColor.withValues(alpha: isDark ? 0.28 : 0.72),
            specularColor.withValues(alpha: 0.04),
            innerShadowColor.withValues(alpha: isDark ? 0.18 : 0.10),
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(insetRect),
    );

    // 3. Authoritative -45° directional outer specular rim stroke mapped to Figma spec.
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.1, spec.rimWidthDp)
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          specularColor.withValues(alpha: isDark ? 0.48 : 0.94),
          specularColor.withValues(alpha: isDark ? 0.14 : 0.36),
          accentColor.withValues(alpha: isDark ? 0.36 : 0.38),
        ],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassLensPainter oldDelegate) {
    return oldDelegate.tintColor != tintColor ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.secondaryTint != secondaryTint ||
        oldDelegate.spec != spec ||
        oldDelegate.isDark != isDark ||
        oldDelegate.showBorder != showBorder ||
        oldDelegate.isCircle != isCircle;
  }
}
