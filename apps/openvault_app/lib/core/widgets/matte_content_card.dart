import 'package:flutter/material.dart';

import '../theme/ov_theme.dart';

class MatteContentCard extends StatelessWidget {
  const MatteContentCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(OvSpacing.gutterLg),
    this.borderRadius,
    this.backgroundColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final radius = borderRadius ?? BorderRadius.circular(OvRadius.xl);
    final fill = backgroundColor ??
        ov.surfaceContainerLowest.withValues(alpha: 0.92);

    final box = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: ov.secondary.withValues(alpha: 0.12),
            blurRadius: 34,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Material(
        color: fill,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                borderRadius: radius,
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
      ),
    );

    return box;
  }
}

class PatternedRoyalHeroBanner extends StatelessWidget {
  const PatternedRoyalHeroBanner({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(
      OvSpacing.pageMargin,
      OvSpacing.gutterXl,
      OvSpacing.pageMargin,
      OvSpacing.section,
    ),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final shape = const BorderRadius.only(
      bottomLeft: Radius.circular(OvRadius.heroBottom),
      bottomRight: Radius.circular(OvRadius.heroBottom),
    );

    return ClipRRect(
      borderRadius: shape,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              ov.primary,
              ov.primaryContainer,
              ov.secondary,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: ov.primaryContainer.withValues(alpha: 0.36),
              blurRadius: 36,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: CustomPaint(
          painter: _HeroPatternPainter(
            dotColor: ov.onPrimary.withValues(alpha: 0.14),
            gridColor: ov.onPrimary.withValues(alpha: 0.08),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: padding,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroPatternPainter extends CustomPainter {
  const _HeroPatternPainter({
    required this.dotColor,
    required this.gridColor,
  });

  final Color dotColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    const gridStep = 48.0;
    for (var x = 0.0; x < size.width; x += gridStep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = 0.0; y < size.height; y += gridStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final dotPaint = Paint()..color = dotColor;
    const dotStep = 16.0;
    for (var y = 8.0; y < size.height; y += dotStep) {
      for (var x = 8.0; x < size.width; x += dotStep) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HeroPatternPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor || oldDelegate.gridColor != gridColor;
}
