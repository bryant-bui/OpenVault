import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/platform/native_android_bridge.dart';

void main() {
  group('VaultPlusExport.effectiveMimeType', () {
    String mime(List<int> bytes, String declared, {bool note = false}) =>
        VaultPlusExport.effectiveMimeType(
          bytes: Uint8List.fromList(bytes),
          declaredMimeType: declared,
          isQuickNote: note,
        );

    test('magic bytes win over a wrong declared type', () {
      expect(
        mime([0x25, 0x50, 0x44, 0x46, 0x2D], 'image/png'),
        'application/pdf',
      );
      expect(mime([0xFF, 0xD8, 0xFF, 0xE0], 'application/pdf'), 'image/jpeg');
      expect(mime([0x89, 0x50, 0x4E, 0x47], 'image/jpeg'), 'image/png');
      expect(mime('GIF89a'.codeUnits, 'image/png'), 'image/gif');
      expect(
        mime([
          ...'RIFF'.codeUnits,
          0,
          0,
          0,
          0,
          ...'WEBP'.codeUnits,
        ], 'image/png'),
        'image/webp',
      );
      expect(
        mime([
          0,
          0,
          0,
          24,
          ...'ftyp'.codeUnits,
          ...'heic'.codeUnits,
        ], 'image/jpeg'),
        'image/heic',
      );
    });

    test('declared type is the fallback, invalid becomes octet-stream', () {
      expect(mime([1, 2, 3], 'application/json'), 'application/json');
      expect(
        mime([1, 2, 3], 'text/plain; charset=utf-8'),
        'application/octet-stream',
      );
      expect(mime([1, 2, 3], ''), 'application/octet-stream');
    });

    test('quick notes are always text/plain', () {
      expect(
        mime('hello'.codeUnits, 'application/pdf', note: true),
        'text/plain',
      );
    });
  });

  group('VaultPlusExport.exportFileName', () {
    String name(String? fileName, String title, String mime) =>
        VaultPlusExport.exportFileName(
          fileName: fileName,
          title: title,
          mimeType: mime,
        );

    test('adds the extension for every known MIME type', () {
      expect(name(null, 'Scan', 'application/pdf'), 'Scan.pdf');
      expect(name(null, 'Photo', 'image/jpeg'), 'Photo.jpg');
      expect(name(null, 'Photo', 'image/png'), 'Photo.png');
      expect(name(null, 'Photo', 'image/webp'), 'Photo.webp');
      expect(name(null, 'Anim', 'image/gif'), 'Anim.gif');
      expect(name(null, 'Photo', 'image/heic'), 'Photo.heic');
      expect(name(null, 'Data', 'application/json'), 'Data.json');
      expect(name(null, 'Note', 'text/plain'), 'Note.txt');
    });

    test('corrects a mismatched known extension, keeps matching ones', () {
      expect(name('photo.jpg', 'x', 'image/png'), 'photo.png');
      expect(name('photo.jpeg', 'x', 'image/jpeg'), 'photo.jpeg');
      expect(name('photo.heif', 'x', 'image/heic'), 'photo.heif');
      expect(
        name('archive.tar.gz', 'x', 'application/octet-stream'),
        'archive.tar.gz',
      );
    });

    test('sanitizes separators, control characters and leading dots', () {
      expect(name('../../etc/passwd', 'x', 'text/plain'), 'etc_passwd.txt');
      expect(
        name('a/b\\c:d*e?f"g<h>i|j', 'x', 'application/pdf'),
        'a_b_c_d_e_f_g_h_i_j.pdf',
      );
      expect(name('bad\u0001name', 'x', 'text/plain'), 'bad_name.txt');
      expect(name('...hidden', 'x', 'text/plain'), 'hidden.txt');
      expect(name('', '  ', 'application/pdf'), 'document.pdf');
    });

    test('caps length while keeping the extension', () {
      final result = name('a' * 200, 'x', 'application/pdf');
      expect(result.length, 120);
      expect(result.endsWith('.pdf'), isTrue);
    });
  });

  group('VaultPlusExport.isPrintableKind', () {
    test('pdf/image/text print, unsupported does not', () {
      expect(VaultPlusExport.isPrintableKind('pdf'), isTrue);
      expect(VaultPlusExport.isPrintableKind('image'), isTrue);
      expect(VaultPlusExport.isPrintableKind('text'), isTrue);
      expect(VaultPlusExport.isPrintableKind('unsupported'), isFalse);
      expect(VaultPlusExport.isPrintableKind(''), isFalse);
    });
  });
}
