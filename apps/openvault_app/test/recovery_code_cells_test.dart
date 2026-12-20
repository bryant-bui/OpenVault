import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/features/items/recovery_code_cells.dart';

void main() {
  group('parseRecoveryCodeCells', () {
    test('pairs two 4-character groups per cell', () {
      final cells = parseRecoveryCodeCells('ABCD EFGH\nIJKL MNOP');
      expect(cells.map((c) => c.display), ['ABCD EFGH', 'IJKL MNOP']);
      expect(cells.map((c) => c.copyValue), ['ABCD EFGH', 'IJKL MNOP']);
    });

    test('handles hyphens, compact codes and group streams', () {
      expect(
        parseRecoveryCodeCells('ABCD-EFGH, IJKLMNOP; QRST UVWX')
            .map((c) => c.display),
        ['ABCD EFGH', 'IJKL MNOP', 'QRST UVWX'],
      );
      expect(
        parseRecoveryCodeCells('ABCD EFGH IJKL MNOP').map((c) => c.display),
        ['ABCD EFGH', 'IJKL MNOP'],
      );
    });

    test('keeps remainders without padding or dropping characters', () {
      expect(parseRecoveryCodeCells('ABCD EFGH IJKL').map((c) => c.display), [
        'ABCD EFGH',
        'IJKL',
      ]);
      expect(parseRecoveryCodeCells('ABCDEFGHIJKL').map((c) => c.display), [
        'ABCD EFGH',
        'IJKL',
      ]);
      expect(parseRecoveryCodeCells('ABCDEF').single.display, 'ABCD EF');
    });

    test('preserves case and punctuation-bearing entries verbatim', () {
      final cells = parseRecoveryCodeCells('aBcD eFgH\nab.cd/ef');
      expect(cells.first.copyValue, 'aBcD eFgH');
      expect(cells.last.copyValue, 'ab.cd/ef');
    });
  });

  group('recovery used indexes', () {
    test('migrates legacy indexes only when boundaries still match', () {
      expect(
        parseRecoveryUsedIndexes('0,2', cellCount: 3, legacyCellCount: 3),
        {0, 2},
      );
      expect(
        parseRecoveryUsedIndexes('0,2', cellCount: 2, legacyCellCount: 4),
        isEmpty,
      );
    });

    test('versioned indexes survive and encode sorted', () {
      expect(
        parseRecoveryUsedIndexes('v2:2,0,9', cellCount: 3, legacyCellCount: 4),
        {0, 2},
      );
      expect(encodeRecoveryUsedIndexes({2, 0}), 'v2:0,2');
    });
  });
}
