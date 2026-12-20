import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/ov_theme.dart';

/// Static ambient dot background. Painted once (RepaintBoundary) with a
/// fixed wave phase — no animation, no touch interaction — so it costs
/// nothing per frame and does not heat the phone.
class DotWaveBackground extends ConsumerWidget {
  const DotWaveBackground({
    super.key,
    required this.child,
    this.mode,
    this.enabled,
  });

  final Widget child;

  /// Null = follow the global Settings pattern (wave/grid) everywhere.
  final DynamicBackgroundMode? mode;
  final bool? enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final effectiveMode =
        mode ??
        ref.watch(dynamicBackgroundProvider) ??
        DynamicBackgroundMode.wave;
    final effectiveEnabled =
        enabled ?? ref.watch(dynamicBgEnabledProvider) ?? true;
    final ov = context.ov;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: ov.background),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.64, -0.84),
              radius: 1.05,
              colors: [
                const Color(0xFF8A9199).withValues(alpha: 0.029575),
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
                const Color(0xFFB8BDC4).withValues(alpha: 0.05915),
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
                const Color(0xFF8A9199).withValues(alpha: 0.021125),
                ov.background.withValues(alpha: 0.0),
              ],
              stops: const [0.0, 1.0],
            ),
          ),
        ),
        if (effectiveEnabled)
          // Fixed to full screen height (MediaQuery.size ignores the
          // keyboard inset) so opening the keyboard does not resize and
          // repaint ~10k dots on every animation frame.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: MediaQuery.sizeOf(context).height,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _DotFieldPainter(
                  mode: effectiveMode,
                  // Dot wave/grid stay neutral grey by default,
                  // independent of the selected accent colour.
                  primaryColor: const Color(0xFF8A9199),
                  deepColor: const Color(0xFF5F666E),
                  secondaryColor: const Color(0xFFB8BDC4),
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class _DotFieldPainter extends CustomPainter {
  const _DotFieldPainter({
    required this.mode,
    required this.primaryColor,
    required this.deepColor,
    required this.secondaryColor,
  });

  /// Fixed wave phase for the static render.
  static const double time = 1.4;
  final DynamicBackgroundMode mode;
  final Color primaryColor;
  final Color deepColor;
  final Color secondaryColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    if (mode == DynamicBackgroundMode.grid) {
      _paintGrid(canvas, size);
    } else {
      _paintPerspectiveWave(canvas, size);
    }
  }

  /// Dense 3D dot-wave terrain matching the reference artwork: very close
  /// perspective rows converging toward the horizon, one prominent
  /// peaked hill (Gaussian-like crest) center-left with low shoulders,
  /// soft edge fades, occupying the middle/lower band. Painted once inside
  /// a RepaintBoundary (static, no animation) and batched via drawPoints
  /// buckets so ~10k dots cost only a few hundred draw calls.
  void _paintPerspectiveWave(Canvas canvas, Size size) {
    // Dense enough that the center crop on portrait still shows close
    // dots; off-screen columns are culled before drawing.
    const cols = 450;
    const rows = 120;
    // Design the wave in a fixed landscape space (like the reference
    // artwork) and fit it with BoxFit.cover semantics: one uniform scale
    // for both axes, centered, cropping the sides on portrait screens.
    // Never stretch anisotropically to the screen size — that squeezed
    // the terrain horizontally on phones.
    const designW = 1440.0;
    const designH = 900.0;
    final scale = math.max(size.width / designW, size.height / designH);
    final offsetX = (size.width - designW * scale) * 0.5;
    final offsetY = (size.height - designH * scale) * 0.5;
    const cx = designW * 0.5;
    const horizon = designH * 0.38;
    const bandHeight = designH * 0.64;

    // Bucket points by quantized radius/alpha/crest for batched drawing.
    final buckets = <int, List<Offset>>{};
    final bucketPaint = <int, Paint>{};

    for (var r = 0; r < rows; r++) {
      final v = r / (rows - 1); // 0 = far horizon, 1 = near foreground
      final rowY = horizon + math.pow(v, 1.35) * bandHeight;
      final spread = 0.70 + 0.58 * v; // perspective widening toward viewer
      // The peak is already tall at the horizon so the back rows form a
      // clear peaked silhouette; it grows a little toward the viewer.
      final peakAmp = 118.0 + 34.0 * v;
      final rippleAmp = 6.0 + 18.0 * v; // low secondary undulation only
      final topFade = (v / 0.10).clamp(0.0, 1.0);
      final bottomFade = ((1.0 - v) / 0.08).clamp(0.25, 1.0);

      for (var c = 0; c < cols; c++) {
        final u = (c / (cols - 1)) * 2.0 - 1.0;
        // One elegant asymmetric hill: split-sech heightfield.
        // sech^1.6 gives a rounded-but-defined apex (a Gaussian dome
        // reads too blunt, |t|^p cusps), and split sigmas shape the
        // silhouette — gradual rise from the left, apex just left of
        // center, then a long gentle fall to the right. Sigmas narrow
        // slightly toward the viewer to offset perspective spread, and
        // the apex drifts a touch right in the foreground so terrain
        // rows contour smoothly around it instead of stacking.
        final peakCenter = -0.05 + 0.02 * v;
        final d = u - peakCenter;
        final sigma = d < 0 ? 0.20 - 0.04 * v : 0.34 - 0.06 * v;
        final t = d / sigma;
        final sech = 2.0 / (math.exp(t) + math.exp(-t));
        final peak = math.pow(sech, 1.6).toDouble();
        // Barely-there shoulders — undulation, not rival crests.
        final shoulders =
            0.07 * math.exp(-math.pow((u - 0.62) / 0.40, 2)) +
            0.05 * math.exp(-math.pow((u + 0.82) / 0.44, 2));
        // Faint fixed-phase ripple for texture, damped near the crest
        // so it never breaks the apex silhouette.
        final ripple =
            (math.sin(u * 5.4 + v * 2.4 + time) * 0.55 +
                math.sin(u * 9.1 - v * 3.6 + 0.6) * 0.30 +
                math.cos((u * 1.8 + v) * 3.9) * 0.35) *
            (1.0 - peak * 0.75);
        final designX = cx + u * designW * 0.66 * spread;
        final designY =
            rowY - (peak + shoulders) * peakAmp - ripple * rippleAmp;
        final sx = offsetX + designX * scale;
        final sy = offsetY + designY * scale;
        if (sx < -4.0 ||
            sx > size.width + 4.0 ||
            sy < -4.0 ||
            sy > size.height + 4.0) {
          continue;
        }
        // Brightness/size follow the peak: apex dots get the deep royal
        // blue and full alpha, valleys stay faint.
        final crest = (peak * 0.94 + shoulders * 0.45 + ripple * 0.05).clamp(
          0.0,
          1.0,
        );
        final crestCurve = crest * crest * crest;
        final edgeFade = (1.0 - (designX - cx).abs() / (designW * 0.62)).clamp(
          0.0,
          1.0,
        );
        // +20% opacity (Bùi 2026-12-20).
        final alpha =
            (0.01521 + crestCurve * 0.1014) *
            topFade *
            bottomFade *
            (0.25 + 0.75 * edgeFade);
        if (alpha < 0.00507) continue;
        final radius = (0.28 + v * 0.70 + crest * 0.28) * scale;

        final radiusQ = (radius * 4).round();
        final alphaQ = (alpha * 100).round();
        final crestQ = (crest * 10).round();
        final key = (radiusQ << 12) | (alphaQ << 5) | crestQ;
        buckets.putIfAbsent(key, () => <Offset>[]).add(Offset(sx, sy));
        bucketPaint.putIfAbsent(key, () {
          final hue = crest < 0.8
              ? Color.lerp(secondaryColor, primaryColor, crest / 0.8)!
              : Color.lerp(primaryColor, deepColor, (crest - 0.8) / 0.2 * 0.5)!;
          return Paint()
            ..color = hue.withValues(alpha: alphaQ / 100)
            ..strokeWidth =
                radiusQ /
                2 // diameter = radius * 2
            ..strokeCap = StrokeCap.round;
        });
      }
    }

    buckets.forEach((key, points) {
      canvas.drawPoints(ui.PointMode.points, points, bucketPaint[key]!);
    });
  }

  void _paintGrid(Canvas canvas, Size size) {
    // Match the dot-wave presence: denser spacing and opacity close to
    // the wave crest alpha (~0.097) instead of the old faint grid.
    const step = 7.6;
    const radius = 0.75;
    const alpha = 0.108; // +20% (Bùi 2026-12-20)

    final offsetX = (size.width % step) * 0.5;
    final offsetY = (size.height % step) * 0.5;
    final points = <Offset>[];

    for (var y = offsetY; y <= size.height; y += step) {
      for (var x = offsetX; x <= size.width; x += step) {
        points.add(Offset(x, y));
      }
    }

    final paint = Paint()
      ..color = primaryColor.withValues(alpha: alpha)
      ..strokeWidth = radius * 2
      ..strokeCap = StrokeCap.round;
    canvas.drawPoints(ui.PointMode.points, points, paint);
  }

  @override
  bool shouldRepaint(covariant _DotFieldPainter oldDelegate) =>
      oldDelegate.mode != mode ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.deepColor != deepColor ||
      oldDelegate.secondaryColor != secondaryColor;
}
