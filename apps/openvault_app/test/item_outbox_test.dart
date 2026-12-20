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

    test('folder create then delete offline cancels both', () {
      final create = {
        'localId': 'folder:local-folder-1',
        'op': 'folderCreate',
        'folderId': 'local-folder-1',
        'encryptedName': '2.a',
      };
      final delete = {
        'localId': 'folder:local-folder-1',
        'op': 'folderDelete',
        'folderId': 'local-folder-1',
      };
      expect(coalesceItemOutboxEntry([create], delete), isEmpty);
    });

    test('folder rename folds into queued create, position kept', () {
      final create = {
        'localId': 'folder:local-folder-1',
        'op': 'folderCreate',
        'folderId': 'local-folder-1',
        'encryptedName': '2.old',
      };
      final item = {'localId': 'a', 'isCreate': false, 'encrypted': {}};
      final rename = {
        'localId': 'folder:local-folder-1',
        'op': 'folderRename',
        'folderId': 'local-folder-1',
        'encryptedName': '2.new',
      };
      final result = coalesceItemOutboxEntry([create, item], rename);
      expect(result.map((e) => e['localId']), ['folder:local-folder-1', 'a']);
      expect(result.first['op'], 'folderCreate');
      expect(result.first['encryptedName'], '2.new');
    });
  });
}
