import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:openvault_app/features/vault_plus/vault_plus_document_scan.dart';

void main() {
  test('detect falls back to an inset quad on undecodable bytes', () {
    final result = detectDocumentCorners(Uint8List.fromList([1, 2, 3]));
    expect(result.corners, hasLength(8));
    expect(result.corners.first, greaterThan(0));
    expect(result.corners.first, lessThan(0.5));
  });

  test('detect finds a bright page on a dark desk', () {
    final image = img.Image(width: 400, height: 520);
    img.fill(image, color: img.ColorRgb8(30, 30, 36));
    img.fillRect(
      image,
      x1: 60,
      y1: 70,
      x2: 340,
      y2: 450,
      color: img.ColorRgb8(240, 238, 230),
    );
    final jpeg = img.encodeJpg(image, quality: 92);
    final result = detectDocumentCorners(jpeg);
    // TL near (0.15, 0.135), BR near (0.85, 0.865), with slack for
    // blur/downscale.
    expect(result.corners[0], closeTo(0.15, 0.06));
    expect(result.corners[1], closeTo(0.135, 0.06));
    expect(result.corners[4], closeTo(0.85, 0.06));
    expect(result.corners[5], closeTo(0.865, 0.06));
  });

  test('warp returns a decodable upright JPEG', () {
    final image = img.Image(width: 400, height: 520);
    img.fill(image, color: img.ColorRgb8(30, 30, 36));
    img.fillRect(
      image,
      x1: 60,
      y1: 70,
      x2: 340,
      y2: 450,
      color: img.ColorRgb8(240, 238, 230),
    );
    final jpeg = img.encodeJpg(image, quality: 92);
    final warped = warpDocumentToRectangle((
      jpeg,
      [0.15, 0.135, 0.85, 0.135, 0.85, 0.865, 0.15, 0.865],
    ));
    expect(warped, isNotNull);
    final decoded = img.decodeJpg(warped!);
    expect(decoded, isNotNull);
    expect(decoded!.width, greaterThan(200));
    expect(decoded.height, greaterThan(decoded.width));
  });

  test('warp rejects a degenerate quad', () {
    expect(
      warpDocumentToRectangle((
        Uint8List.fromList([1, 2, 3]),
        [0.5, 0.5, 0.51, 0.5, 0.51, 0.51, 0.5, 0.51],
      )),
      isNull,
    );
  });
}
