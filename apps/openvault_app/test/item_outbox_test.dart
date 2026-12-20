import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/vault_repository.dart';

void main() {
  group('coalesceItemOutboxEntry', () {
    test('latest payload wins, original create/revision kept', () {
      final first = {
        'localId': 'a',
        'isCreate': true,
        'expectedRevisionDate': null,
        'encrypted': {'name': '2.old'},
        'queuedAt': '2026-12-20T00:00:00Z',
      };
      final second = {
        'localId': 'a',
        'isCreate': false,
        'expectedRevisionDate': '2026-12-20T00:01:00Z',
        'encrypted': {'name': '2.new'},
        'queuedAt': '2026-12-20T00:02:00Z',
      };
      final result = coalesceItemOutboxEntry([first], second);
      expect(result, hasLength(1));
      expect(result.single['isCreate'], isTrue);
      expect(result.single['expectedRevisionDate'], isNull);
      expect((result.single['encrypted'] as Map)['name'], '2.new');
    });

    test('other items stay queued in order', () {
      final a = {'localId': 'a', 'isCreate': false, 'encrypted': {}};
      final b = {'localId': 'b', 'isCreate': false, 'encrypted': {}};
      final result = coalesceItemOutboxEntry([a], b);
      expect(result.map((e) => e['localId']), ['a', 'b']);
    });
  });
}
