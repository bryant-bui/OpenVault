import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// On-device document corner detection + perspective warp for Vault+.
///
/// Everything runs in RAM on the phone: the captured JPEG bytes are
/// decoded, analysed and re-encoded in memory only. Nothing is written
/// to disk or sent anywhere; the caller encrypts the result before
/// upload exactly like a plain camera capture.
///
/// Corners are normalised to 0..1 in image space, ordered
/// top-left, top-right, bottom-right, bottom-left.

class DocumentCorners {
  const DocumentCorners({required this.corners, required this.aspectRatio});

  /// Four normalised corners (TL, TR, BR, BL) flattened to
  /// [x0, y0, x1, y1, x2, y2, x3, y3] so the value can cross an
  /// isolate boundary through `compute`.
  final List<double> corners;

  /// width / height of the upright captured image.
  final double aspectRatio;
}

const List<double> _fallbackCorners = [
  0.08,
  0.08,
  0.92,
  0.08,
  0.92,
  0.92,
  0.08,
  0.92,
];

/// Minimal 2D point used internally (dart:ui Offset is not a plain
/// sendable value for isolate messages).
class _Pt {
  const _Pt(this.x, this.y);
  final double x;
  final double y;
  _Pt operator -(_Pt other) => _Pt(x - other.x, y - other.y);
  double get distance => math.sqrt(x * x + y * y);
  @override
  bool operator ==(Object other) =>
      other is _Pt && other.x == x && other.y == y;
  @override
  int get hashCode => Object.hash(x, y);
}

/// Detects the document outline in [jpegBytes]. Runs synchronously;
/// call it through `compute` so the UI stays responsive. Never throws:
/// on any failure it returns an inset rectangle the user can drag.
DocumentCorners detectDocumentCorners(Uint8List jpegBytes) {
  try {
    final decoded = img.decodeJpg(jpegBytes);
    if (decoded == null) {
      return const DocumentCorners(
        corners: _fallbackCorners,
        aspectRatio: 3 / 4,
      );
    }
    final upright = img.bakeOrientation(decoded);
    final aspect = upright.width / upright.height;
    final small = img.copyResize(
      upright,
      width: 480,
      interpolation: img.Interpolation.average,
    );
    final corners = _detectOnSmall(small);
    return DocumentCorners(
      corners: corners ?? _fallbackCorners,
      aspectRatio: aspect,
    );
  } catch (_) {
    return const DocumentCorners(corners: _fallbackCorners, aspectRatio: 3 / 4);
  }
}

List<double>? _detectOnSmall(img.Image image) {
  final w = image.width;
  final h = image.height;
  if (w < 40 || h < 40) return null;

  // Grayscale + light blur to suppress paper texture / print detail.
  var gray = Float64List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = image.getPixel(x, y);
      gray[y * w + x] = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
    }
  }
  gray = _boxBlur(gray, w, h);
  gray = _boxBlur(gray, w, h);

  // Sobel edge magnitude.
  final mag = Float64List(w * h);
  var maxMag = 0.0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final gx =
          -gray[i - w - 1] -
          2 * gray[i - 1] -
          gray[i + w - 1] +
          gray[i - w + 1] +
          2 * gray[i + 1] +
          gray[i + w + 1];
      final gy =
          -gray[i - w - 1] -
          2 * gray[i - w] -
          gray[i - w + 1] +
          gray[i + w - 1] +
          2 * gray[i + w] +
          gray[i + w + 1];
      final m = math.sqrt(gx * gx + gy * gy);
      mag[i] = m;
      if (m > maxMag) maxMag = m;
    }
  }
  if (maxMag < 60) return null; // no meaningful edges at all

  // Strong edges only: the paper outline is usually the longest,
  // highest-contrast contour in frame.
  final threshold = math.max(70.0, maxMag * 0.22);
  final points = <_Pt>[];
  const margin = 3;
  for (var y = margin; y < h - margin; y += 2) {
    for (var x = margin; x < w - margin; x += 2) {
      if (mag[y * w + x] >= threshold) {
        points.add(_Pt(x / w, y / h));
      }
    }
  }
  if (points.length < 60) return null;

  final hull = _convexHull(points);
  if (hull.length < 4) return null;

  // The four extreme hull points make a good first quad for a page.
  _Pt extreme(double Function(_Pt) score, {required bool maximize}) {
    var best = hull.first;
    var bestScore = score(best);
    for (final p in hull.skip(1)) {
      final s = score(p);
      if (maximize ? s > bestScore : s < bestScore) {
        best = p;
        bestScore = s;
      }
    }
    return best;
  }

  final corners = [
    extreme((p) => p.x + p.y, maximize: false), // top-left
    extreme((p) => p.x - p.y, maximize: true), // top-right
    extreme((p) => p.x + p.y, maximize: true), // bottom-right
    extreme((p) => p.x - p.y, maximize: false), // bottom-left
  ];
  if (!_isPlausibleQuad(corners)) return null;
  return [
    for (final c in corners) ...[c.x, c.y],
  ];
}

Float64List _boxBlur(Float64List src, int w, int h) {
  final out = Float64List(src.length);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sum = 0.0;
      var count = 0;
      for (var dy = -1; dy <= 1; dy++) {
        final yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (var dx = -1; dx <= 1; dx++) {
          final xx = x + dx;
          if (xx < 0 || xx >= w) continue;
          sum += src[yy * w + xx];
          count++;
        }
      }
      out[y * w + x] = sum / count;
    }
  }
  return out;
}

/// Andrew's monotone chain.
List<_Pt> _convexHull(List<_Pt> points) {
  final sorted = [...points]
    ..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
  final unique = <_Pt>[];
  for (final p in sorted) {
    if (unique.isEmpty || unique.last != p) unique.add(p);
  }
  if (unique.length < 4) return unique;

  double cross(_Pt o, _Pt a, _Pt b) =>
      (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);

  final lower = <_Pt>[];
  for (final p in unique) {
    while (lower.length >= 2 &&
        cross(lower[lower.length - 2], lower.last, p) <= 0) {
      lower.removeLast();
    }
    lower.add(p);
  }
  final upper = <_Pt>[];
  for (final p in unique.reversed) {
    while (upper.length >= 2 &&
        cross(upper[upper.length - 2], upper.last, p) <= 0) {
      upper.removeLast();
    }
    upper.add(p);
  }
  lower.removeLast();
  upper.removeLast();
  return [...lower, ...upper];
}

double _quadArea(List<_Pt> q) {
  var area = 0.0;
  for (var i = 0; i < 4; i++) {
    final a = q[i];
    final b = q[(i + 1) % 4];
    area += a.x * b.y - b.x * a.y;
  }
  return area.abs() / 2;
}

bool _isPlausibleQuad(List<_Pt> q) {
  // Document should cover a decent part of the frame but not all of it
  // (all-of-frame usually means the desk/keyboard edges won).
  final area = _quadArea(q);
  if (area < 0.12 || area > 0.985) return false;
  // Convex, consistently wound, no degenerate side.
  var sign = 0.0;
  for (var i = 0; i < 4; i++) {
    final a = q[i];
    final b = q[(i + 1) % 4];
    final c = q[(i + 2) % 4];
    if ((b - a).distance < 0.08) return false;
    final cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
    if (cross == 0) return false;
    if (sign == 0) {
      sign = cross.sign;
    } else if (cross.sign != sign) {
      return false;
    }
  }
  return true;
}

/// Perspective-warps the quad in [jpegBytes] to an upright rectangle and
/// returns fresh JPEG bytes. Runs synchronously; call through
/// `compute`. Returns null if the image cannot be decoded or the quad
/// is degenerate, so the caller can fall back to the original photo.
Uint8List? warpDocumentToRectangle((Uint8List, List<double>) args) {
  final (jpegBytes, corners) = args;
  try {
    if (corners.length != 8) return null;
    final quad = [
      for (var i = 0; i < 4; i++) _Pt(corners[2 * i], corners[2 * i + 1]),
    ];
    if (!_isPlausibleQuad(quad)) return null;
    final decoded = img.decodeJpg(jpegBytes);
    if (decoded == null) return null;
    final src = img.bakeOrientation(decoded);
    final srcPts = [
      for (final c in quad) _Pt(c.x * src.width, c.y * src.height),
    ];

    double side(_Pt a, _Pt b) => (a - b).distance;
    var outW = ((side(srcPts[0], srcPts[1]) + side(srcPts[3], srcPts[2])) / 2)
        .round();
    var outH = ((side(srcPts[0], srcPts[3]) + side(srcPts[1], srcPts[2])) / 2)
        .round();
    if (outW < 80 || outH < 80) return null;
    // Cap the long side: plenty for documents, keeps the encrypted
    // upload and RAM use reasonable.
    const maxSide = 2200;
    final scale = math.min(1.0, maxSide / math.max(outW, outH));
    outW = (outW * scale).round();
    outH = (outH * scale).round();

    final dstPts = [
      const _Pt(0, 0),
      _Pt(outW - 1.0, 0),
      _Pt(outW - 1.0, outH - 1.0),
      _Pt(0, outH - 1.0),
    ];
    final homography = _solveHomography(dstPts, srcPts);
    if (homography == null) return null;

    final out = img.Image(width: outW, height: outH);
    for (var y = 0; y < outH; y++) {
      for (var x = 0; x < outW; x++) {
        final denom = homography[6] * x + homography[7] * y + 1;
        final sx =
            (homography[0] * x + homography[1] * y + homography[2]) / denom;
        final sy =
            (homography[3] * x + homography[4] * y + homography[5]) / denom;
        final pixel = _sampleBilinear(src, sx, sy);
        out.setPixelRgb(x, y, pixel.$1, pixel.$2, pixel.$3);
      }
    }
    return img.encodeJpg(out, quality: 90);
  } catch (_) {
    return null;
  }
}

(int, int, int) _sampleBilinear(img.Image src, double x, double y) {
  final x0 = x.floor().clamp(0, src.width - 1);
  final y0 = y.floor().clamp(0, src.height - 1);
  final x1 = math.min(x0 + 1, src.width - 1);
  final y1 = math.min(y0 + 1, src.height - 1);
  final fx = (x - x0).clamp(0.0, 1.0);
  final fy = (y - y0).clamp(0.0, 1.0);
  int channel(num Function(img.Pixel) pick) {
    final top =
        pick(src.getPixel(x0, y0)) * (1 - fx) + pick(src.getPixel(x1, y0)) * fx;
    final bottom =
        pick(src.getPixel(x0, y1)) * (1 - fx) + pick(src.getPixel(x1, y1)) * fx;
    return (top * (1 - fy) + bottom * fy).round().clamp(0, 255);
  }

  return (channel((p) => p.r), channel((p) => p.g), channel((p) => p.b));
}

/// Solves the 8-parameter homography mapping [from] points to [to]
/// points (both length 4). Returns null when singular.
List<double>? _solveHomography(List<_Pt> from, List<_Pt> to) {
  // Build the 8x8 linear system A h = b.
  final a = List.generate(8, (_) => List<double>.filled(8, 0));
  final b = List<double>.filled(8, 0);
  for (var i = 0; i < 4; i++) {
    final x = from[i].x;
    final y = from[i].y;
    final u = to[i].x;
    final v = to[i].y;
    a[2 * i] = [x, y, 1, 0, 0, 0, -u * x, -u * y];
    b[2 * i] = u;
    a[2 * i + 1] = [0, 0, 0, x, y, 1, -v * x, -v * y];
    b[2 * i + 1] = v;
  }
  // Gaussian elimination with partial pivoting.
  for (var col = 0; col < 8; col++) {
    var pivot = col;
    for (var row = col + 1; row < 8; row++) {
      if (a[row][col].abs() > a[pivot][col].abs()) pivot = row;
    }
    if (a[pivot][col].abs() < 1e-12) return null;
    if (pivot != col) {
      final tmpRow = a[col];
      a[col] = a[pivot];
      a[pivot] = tmpRow;
      final tmpB = b[col];
      b[col] = b[pivot];
      b[pivot] = tmpB;
    }
    for (var row = col + 1; row < 8; row++) {
      final factor = a[row][col] / a[col][col];
      for (var k = col; k < 8; k++) {
        a[row][k] -= factor * a[col][k];
      }
      b[row] -= factor * b[col];
    }
  }
  final h = List<double>.filled(8, 0);
  for (var row = 7; row >= 0; row--) {
    var sum = b[row];
    for (var k = row + 1; k < 8; k++) {
      sum -= a[row][k] * h[k];
    }
    h[row] = sum / a[row][row];
  }
  return h;
}
