import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/ov_theme.dart';

class DotWaveBackground extends StatefulWidget {
  const DotWaveBackground({
    super.key,
    required this.child,
    this.mode = DynamicBackgroundMode.wave,
    this.enabled = true,
  });

  final Widget child;
  final DynamicBackgroundMode mode;
  final bool enabled;

  @override
  State<DotWaveBackground> createState() => _DotWaveBackgroundState();
}

class _DotWaveBackgroundState extends State<DotWaveBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Offset? _touchPos;
  bool _touchActive = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 28),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant DotWaveBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.enabled &&
        widget.mode == DynamicBackgroundMode.wave &&
        !reduceMotion) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _updateTouch(Offset pos, bool active) {
    if (!widget.enabled) return;
    setState(() {
      _touchPos = pos;
      _touchActive = active;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _updateTouch(e.localPosition, true),
      onPointerMove: (e) {
        if (_touchActive) {
          _updateTouch(e.localPosition, true);
        }
      },
      onPointerUp: (_) {
        if (_touchActive || _touchPos != null) {
          setState(() {
            _touchActive = false;
            _touchPos = null;
          });
        }
      },
      onPointerCancel: (_) {
        if (_touchActive || _touchPos != null) {
          setState(() {
            _touchActive = false;
            _touchPos = null;
          });
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 3-stop Stitch `.bento-ambient-light` atmospheric washes
          ColoredBox(color: ov.background),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.64, -0.84),
                radius: 1.05,
                colors: [
                  ov.primaryContainer.withValues(alpha: 0.16),
                  ov.background.withValues(alpha: 0.0),
                ],
                stops: const [0.0, 1.0],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.72, -0.28),
                radius: 1.0,
                colors: [
                  ov.secondaryContainer.withValues(alpha: 0.35),
                  ov.background.withValues(alpha: 0.0),
                ],
                stops: const [0.0, 1.0],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.0, 0.82),
                radius: 1.10,
                colors: [
                  ov.primaryContainer.withValues(alpha: 0.10),
                  ov.background.withValues(alpha: 0.0),
                ],
                stops: const [0.0, 1.0],
              ),
            ),
          ),
          if (widget.enabled)
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return CustomPaint(
                  painter: _DotFieldPainter(
                    time: reduceMotion
                        ? 1.4
                        : 1.4 + _controller.value * math.pi * 4,
                    mode: widget.mode,
                    primaryColor: ov.primaryContainer,
                    deepColor: ov.primary,
                    secondaryColor: ov.secondaryContainer,
                    touchPos: _touchPos,
                    touchActive: _touchActive,
                  ),
                );
              },
            ),
          widget.child,
        ],
      ),
    );
  }
}

class _DotFieldPainter extends CustomPainter {
  const _DotFieldPainter({
    required this.time,
    required this.mode,
    required this.primaryColor,
    required this.deepColor,
    required this.secondaryColor,
    required this.touchPos,
    required this.touchActive,
  });

  final double time;
  final DynamicBackgroundMode mode;
  final Color primaryColor;
  final Color deepColor;
  final Color secondaryColor;
  final Offset? touchPos;
  final bool touchActive;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    if (mode == DynamicBackgroundMode.grid) {
      _paintGrid(canvas, size);
    } else {
      _paintPerspectiveWave(canvas, size);
    }
  }

  void _paintPerspectiveWave(Canvas canvas, Size size) {
    const cols = 72;
    const rows = 54;
    const spacingX = 9.6;
    const spacingZ = 10.6;
    const fov = 440.0;
    const camY = -365.0;
    const tilt = 0.42;
    const touchRadius = 72.0;
    const touchRadiusSq = touchRadius * touchRadius;

    final cosT = math.cos(tilt);
    final sinT = math.sin(tilt);
    final cx = size.width * 0.5;
    final cy = size.height * 0.15;
    final topCutoff = size.height * 0.30;
    final topFeather = size.height * 0.12;
    final interactiveGlow = touchActive && touchPos != null;
    final tx = touchPos?.dx ?? -999.0;
    final ty = touchPos?.dy ?? -999.0;

    final paint = Paint()..style = PaintingStyle.fill;

    for (var r = rows - 1; r >= 0; r--) {
      final zBase = (r - 3) * spacingZ;
      final depthFade = math.max(0.26, math.min(1.0, 1.0 - (r / rows) * 0.62));

      for (var c = 0; c < cols; c++) {
        final xBase = (c - (cols - 1) * 0.5) * spacingX;

        final wave1 = math.sin(c * 0.18 + time * 0.85) * 28.0;
        final wave2 = math.cos(r * 0.22 - time * 0.62) * 20.0;
        final wave3 = math.sin((c + r) * 0.13 + time * 0.48) * 12.0;
        final yBase = wave1 + wave2 + wave3;

        final yRot = yBase * cosT - zBase * sinT;
        final zRot = yBase * sinT + zBase * cosT;

        final depth = zRot + 250.0;
        if (depth <= 120.0) continue;

        final scale = fov / depth;
        final sx = cx + xBase * scale;
        final sy = cy + (yRot - camY) * scale;

        if (sx < -8.0 ||
            sx > size.width + 8.0 ||
            sy < topCutoff ||
            sy > size.height + 10.0) {
          continue;
        }

        final crest = ((60.0 - yBase) / 120.0).clamp(0.0, 1.0);
        final crestCurve = crest * crest;
        final topFade = math.min(1.0, (sy - topCutoff) / topFeather);
        final edgeFade =
            (1.0 - (sx - cx).abs() / (size.width * 0.72)).clamp(0.0, 1.0);

        var radius = ((0.44 + crest * 0.42) * scale * 0.90).clamp(0.50, 1.65);
        var alpha = (0.14 + crestCurve * 0.62) *
            topFade *
            depthFade *
            (0.45 + 0.55 * edgeFade);

        if (interactiveGlow) {
          final dx = sx - tx;
          final dy = sy - ty;
          final distSq = dx * dx + dy * dy;
          if (distSq < touchRadiusSq) {
            final falloff = 1.0 - math.sqrt(distSq) / touchRadius;
            final boost = falloff * falloff;
            radius += 0.55 * boost;
            alpha = math.min(0.95, alpha + 0.36 * boost);
          }
        }

        final dotHue = Color.lerp(secondaryColor, primaryColor, crest)!;
        paint.color = dotHue.withValues(alpha: alpha.clamp(0.0, 1.0));
        canvas.drawCircle(Offset(sx, sy), radius, paint);
      }
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    const step = 16.0;
    const touchRadius = 72.0;
    const touchRadiusSq = touchRadius * touchRadius;
    final interactiveGlow = touchActive && touchPos != null;
    final tx = touchPos?.dx ?? -999.0;
    final ty = touchPos?.dy ?? -999.0;

    if (interactiveGlow) {
      final touchOffset = touchPos!;
      canvas.drawCircle(
        touchOffset,
        touchRadius,
        Paint()
          ..shader = RadialGradient(
            stops: const [0.0, 0.55, 1.0],
            colors: [
              primaryColor.withValues(alpha: 0.16),
              secondaryColor.withValues(alpha: 0.09),
              primaryColor.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: touchOffset, radius: touchRadius)),
      );
    }

    final offsetX = (size.width % step) * 0.5;
    final offsetY = (size.height % step) * 0.5;
    final paint = Paint()..style = PaintingStyle.fill;

    for (var y = offsetY; y <= size.height; y += step) {
      for (var x = offsetX; x <= size.width; x += step) {
        var r = 1.15;
        var a = 0.14;
        var col = primaryColor;

        if (interactiveGlow) {
          final dx = x - tx;
          final dy = y - ty;
          final distSq = dx * dx + dy * dy;
          if (distSq < touchRadiusSq) {
            final falloff = 1.0 - math.sqrt(distSq) / touchRadius;
            final boost = falloff * falloff;
            r += 0.9 * boost;
            a = math.min(0.88, a + 0.56 * boost);
            col = Color.lerp(primaryColor, deepColor, boost)!;
          }
        }

        paint.color = col.withValues(alpha: a);
        canvas.drawCircle(Offset(x, y), r, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotFieldPainter oldDelegate) =>
      oldDelegate.time != time ||
      oldDelegate.mode != mode ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.deepColor != deepColor ||
      oldDelegate.touchPos != touchPos ||
      oldDelegate.touchActive != touchActive;
}
