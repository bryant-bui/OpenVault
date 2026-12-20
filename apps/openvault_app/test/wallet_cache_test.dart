import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:openvault_app/features/vault/financial_wallet_stack.dart';

void main() {
  group('wallet reorder preview', () {
    const ids = ['a', 'b', 'c', 'd'];

    test('dragging first to last shifts rear cards forward', () {
      expect(walletPreviewOrder(ids, 0, 3), ['b', 'c', 'd', 'a']);
      expect(walletPreviewActiveIndex(0, 0, 3), 3);
      expect(walletPreviewActiveIndex(2, 0, 3), 1);
    });

    test('dragging last to first shifts other cards back', () {
      expect(walletPreviewOrder(ids, 3, 0), ['d', 'a', 'b', 'c']);
      expect(walletPreviewActiveIndex(3, 3, 0), 0);
      expect(walletPreviewActiveIndex(1, 3, 0), 2);
    });

    test('target advances one slot per uniform step of travel', () {
      int target(int start, double dy) =>
          walletReorderTarget(start: start, dy: dy, step: 57, count: 4);
      expect(target(3, -20), 3);
      expect(target(3, -40), 2);
      expect(target(3, -100), 1);
      expect(target(3, -160), 0);
      expect(target(3, -400), 0);
      expect(target(0, 160), 3);
      expect(target(1, 100), 3);
      expect(target(2, -100), 0);
      expect(target(0, -100), 0);
    });

    test('expanded pitch swaps by full card height', () {
      int target(int start, double dy) =>
          walletReorderTarget(start: start, dy: dy, step: 235, count: 4);
      expect(target(3, -100), 3);
      expect(target(3, -150), 2);
      expect(target(3, -600), 0);
      expect(target(0, 600), 3);
    });

    test('default colour is stable for a card identity', () {
      final before = stableWalletColorIndex('card-123');
      // Reordering changes only the index, never the identity input.
      final reordered = walletPreviewOrder(['card-123', 'x', 'y'], 0, 2);
      expect(reordered.last, 'card-123');
      expect(stableWalletColorIndex(reordered.last), before);
      expect(before, inInclusiveRange(0, 3));
    });
  });

  group('Vault+ encrypted metadata cache snapshot', () {
    const snapshot = SafeMetadataSnapshot(
      documents: [
        SafeDocumentItem(
          id: 'doc-1',
          title: 'Document',
          mimeType: 'application/pdf',
          byteLength: 42,
          createdAt: '2026-12-20T00:00:00Z',
          folderId: 'Folder',
          labels: [SafeLabel(name: 'Label', colorValue: 0xFF2563EB)],
        ),
      ],
      folders: ['Folder'],
      labels: [SafeLabel(name: 'Label', colorValue: 0xFF2563EB)],
      labelOrder: ['Label'],
      convertedCategories: {SafeStorageFilter.finance},
      folderIdsByKey: {'folder': 'folder-id'},
      labelIdsByKey: {'label': 'label-id'},
    );

    test('round-trips folders, labels and document metadata', () {
      final json = safeMetadataSnapshotToJson(
        snapshot,
        identityHash: 'identity',
        keyFingerprint: 'key',
      );
      final decoded = safeMetadataSnapshotFromJson(
        json,
        identityHash: 'identity',
        keyFingerprint: 'key',
      );
      expect(decoded?.documents.single.title, 'Document');
      expect(decoded?.folders, ['Folder']);
      expect(decoded?.labels.single.name, 'Label');
      expect(decoded?.folderIdsByKey['folder'], 'folder-id');
    });

    test('rejects another account or rotated Vault+ key', () {
      final json = safeMetadataSnapshotToJson(
        snapshot,
        identityHash: 'identity',
        keyFingerprint: 'key',
      );
      expect(
        safeMetadataSnapshotFromJson(
          json,
          identityHash: 'other',
          keyFingerprint: 'key',
        ),
        isNull,
      );
      expect(
        safeMetadataSnapshotFromJson(
          json,
          identityHash: 'identity',
          keyFingerprint: 'rotated',
        ),
        isNull,
      );
    });
  });

  group('Vault+ viewed-document cache LRU', () {
    test('evicts oldest unpinned first and never pinned entries', () {
      final entries = <String, Map<String, dynamic>>{
        'pinned.blob': {'size': 80, 'lastUsed': 1, 'pinned': true},
        'old.blob': {'size': 50, 'lastUsed': 2, 'pinned': false},
        'new.blob': {'size': 50, 'lastUsed': 3, 'pinned': false},
      };
      expect(
        vaultPlusCacheEvictions(
          entries,
          capBytes: 130,
          pinnedHashes: {'pinned'},
        ),
        ['old.blob'],
      );
      // Pinned data alone may exceed the cap; unpinned data goes.
      expect(
        vaultPlusCacheEvictions(
          entries,
          capBytes: 70,
          pinnedHashes: {'pinned'},
        ),
        ['old.blob', 'new.blob'],
      );
    });

    test('formats live cache size compactly', () {
      expect(formatVaultPlusCacheBytes(0), '0 B');
      expect(formatVaultPlusCacheBytes(1536), '1,5 KB');
      expect(formatVaultPlusCacheBytes(128 * 1024 * 1024), '128 MB');
      expect(formatVaultPlusCacheBytes(1536, vietnamese: false), '1.5 KB');
    });
  });
}
