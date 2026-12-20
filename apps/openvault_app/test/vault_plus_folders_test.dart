import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  test('Vault+ state seeds no folders, so deleted folders stay deleted', () {
    // Regression: folders used to default to ['Legal & Tax',
    // 'Identity Scans'], so deleting those empty folders only hid
    // them until the next app restart/sign-out reset the state.
    expect(const VaultPlusState().folders, isEmpty);
  });

  test('mergeSafeFolderNames keeps empty server folders and dedupes', () {
    // Empty folder: only a server entity, no documents.
    expect(mergeSafeFolderNames(serverNames: ['Empty Folder']), [
      'Empty Folder',
    ]);
    // Legacy document folderName + server entity for the same folder
    // (different casing) merge into one, server casing wins.
    expect(
      mergeSafeFolderNames(
        serverNames: ['Legal & Tax'],
        documentNames: ['legal & tax', 'Identity Scans'],
        knownNames: ['LEGAL & TAX', '  ', 'Session Only'],
      ),
      ['Identity Scans', 'Legal & Tax', 'Session Only'],
    );
    // Authoritative sync (knownNames omitted): a folder deleted on
    // another device is not resurrected from session state.
    expect(
      mergeSafeFolderNames(serverNames: ['Kept'], documentNames: ['From Docs']),
      ['From Docs', 'Kept'],
    );
    // Document-only folder (pre-entity / older client) still shows,
    // so it can be backfilled instead of disappearing.
    expect(mergeSafeFolderNames(documentNames: ['Old Folder']), ['Old Folder']);
  });

  test('created empty folder can be renamed and deleted', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(vaultPlusStateProvider.notifier);

    expect(await notifier.createFolder('Legal & Tax'), 'Legal & Tax');
    expect(container.read(vaultPlusStateProvider).folders, ['Legal & Tax']);
    // Duplicate create (case-insensitive) returns the existing folder.
    expect(await notifier.createFolder('legal & tax'), 'Legal & Tax');
    expect(container.read(vaultPlusStateProvider).folders, ['Legal & Tax']);

    notifier.setSelectedFolder('Legal & Tax');
    expect(await notifier.renameFolder('Legal & Tax', 'Tax 2026'), isTrue);
    expect(container.read(vaultPlusStateProvider).folders, ['Tax 2026']);
    // Selection follows the rename.
    expect(container.read(vaultPlusStateProvider).selectedFolder, 'Tax 2026');

    expect(await notifier.deleteFolder('Tax 2026'), isTrue);
    expect(container.read(vaultPlusStateProvider).folders, isEmpty);
    expect(container.read(vaultPlusStateProvider).selectedFolder, isNull);

    // A fresh state (app restart / sign-out) must not resurrect it.
    notifier.clearAll();
    expect(container.read(vaultPlusStateProvider).folders, isEmpty);
  });

  test(
    'deleting a folder unfiles documents instead of deleting them',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(vaultPlusStateProvider.notifier);

      expect(await notifier.setupPassphrase('Correct-Horse-2026'), isTrue);
      expect(await notifier.createFolder('Medical'), 'Medical');
      notifier.addEncryptedDocument(
        title: 'Lab_Report.pdf',
        mimeType: 'application/pdf',
        plainBytes: Uint8List.fromList([1, 2, 3, 4]),
        folderId: 'Medical',
      );
      expect(
        container.read(vaultPlusStateProvider).documents.single.folderId,
        'Medical',
      );

      // Emptying the folder keeps it (local sandbox: session folder).
      final docId = container.read(vaultPlusStateProvider).documents.single.id;
      expect(await notifier.moveDocumentToFolder(docId, null), isTrue);
      expect(container.read(vaultPlusStateProvider).folders, ['Medical']);
      expect(
        container.read(vaultPlusStateProvider).documents.single.folderId,
        isNull,
      );

      // Moving back in, then deleting the folder: document survives
      // unfiled at root.
      expect(await notifier.moveDocumentToFolder(docId, 'Medical'), isTrue);
      expect(await notifier.deleteFolder('Medical'), isTrue);
      final state = container.read(vaultPlusStateProvider);
      expect(state.folders, isEmpty);
      expect(state.documents.single.folderId, isNull);
    },
  );

  test('rename to an existing folder name is rejected', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(vaultPlusStateProvider.notifier);

    await notifier.createFolder('Legal & Tax');
    await notifier.createFolder('Identity Scans');
    expect(
      await notifier.renameFolder('Legal & Tax', 'identity scans'),
      isFalse,
    );
    expect(container.read(vaultPlusStateProvider).folders, [
      'Identity Scans',
      'Legal & Tax',
    ]);
  });

  test('category labels migrate once into real user labels', () {
    SafeDocumentItem doc(
      String id, {
      String category = 'other',
      String mimeType = 'application/pdf',
      bool isQuickNote = false,
      String? folderId,
      List<SafeLabel> labels = const [],
    }) => SafeDocumentItem(
      id: id,
      title: id,
      mimeType: mimeType,
      byteLength: 1,
      createdAt: '2026-11-24T00:00:00Z',
      category: category,
      isQuickNote: isQuickNote,
      folderId: folderId,
      labels: labels,
    );
    final docs = [
      doc('id-photo', category: 'id_card', mimeType: 'image/jpeg'),
      doc('photo', mimeType: 'image/jpeg', folderId: 'Folder'),
      doc('receipt', category: 'financial', folderId: 'Folder'),
      doc('passport', category: 'passport'),
      doc('paper'),
      doc('note', mimeType: 'text/plain', isQuickNote: true),
    ];
    final first = migrateSafeCategoryLabels(
      documents: docs,
      existingLabels: const [],
      alreadyConverted: const {},
    );
    expect(first.labels.map((l) => l.name), [
      'CCCD / ID',
      'Hộ chiếu',
      'Tài chính',
      'Ảnh',
      'Tài liệu',
      'Ghi chú',
    ]);
    expect(first.changedDocumentIds, hasLength(docs.length));
    for (final d in first.documents) {
      expect(d.labels, hasLength(1), reason: d.id);
    }
    expect(
      first.documents.firstWhere((d) => d.id == 'id-photo').labels.single.name,
      'CCCD / ID',
    );
    // Second run with the persisted marker: no recreation, no
    // duplicate assignments.
    final second = migrateSafeCategoryLabels(
      documents: first.documents,
      existingLabels: first.labels,
      alreadyConverted: first.convertedCategories,
    );
    expect(second.hasChanges, isFalse);
    expect(second.labels, hasLength(first.labels.length));
    // Deleting a converted label does not resurrect it.
    final afterDelete = migrateSafeCategoryLabels(
      documents: [
        for (final d in first.documents)
          d.copyWith(labels: d.labels.where((l) => l.key != 'ảnh').toList()),
      ],
      existingLabels: first.labels.where((l) => l.key != 'ảnh').toList(),
      alreadyConverted: first.convertedCategories,
    );
    expect(afterDelete.hasChanges, isFalse);
    expect(afterDelete.labels.any((l) => l.key == 'ảnh'), isFalse);
    // Renaming/recolouring a converted label is preserved.
    const renamed = SafeLabel(name: 'Ảnh gia đình', colorValue: 0xFFDB2777);
    final afterRename = migrateSafeCategoryLabels(
      documents: [
        for (final d in first.documents)
          d.copyWith(
            labels: [
              for (final l in d.labels)
                if (l.key == 'ảnh') renamed else l,
            ],
          ),
      ],
      existingLabels: [
        for (final l in first.labels)
          if (l.key == 'ảnh') renamed else l,
      ],
      alreadyConverted: first.convertedCategories,
    );
    expect(afterRename.hasChanges, isFalse);
    expect(afterRename.labels, contains(renamed));
    // Filtering by the converted label matches its documents.
    final filtered = VaultPlusState(
      documents: first.documents,
      labels: first.labels,
      selectedLabel: 'Ảnh',
    );
    expect(filtered.filteredDocuments.map((d) => d.id), ['photo']);
  });

  test('category migration merges an existing same-name label', () {
    const existing = SafeLabel(name: 'ảnh', colorValue: 0xFFDB2777);
    final docs = [
      const SafeDocumentItem(
        id: 'photo',
        title: 'photo',
        mimeType: 'image/jpeg',
        byteLength: 1,
        createdAt: '2026-11-24T00:00:00Z',
      ),
      const SafeDocumentItem(
        id: 'photo-2',
        title: 'photo-2',
        mimeType: 'image/jpeg',
        byteLength: 1,
        createdAt: '2026-11-24T00:00:00Z',
        labels: [existing],
      ),
    ];
    final migration = migrateSafeCategoryLabels(
      documents: docs,
      existingLabels: const [existing],
      alreadyConverted: const {},
    );
    expect(migration.newLabels, isEmpty);
    expect(migration.labels, [existing]);
    expect(migration.changedDocumentIds, {'photo'});
    expect(
      migration.documents.every((d) => d.labels.single == existing),
      isTrue,
    );
  });

  test('mergeSafeLabels keeps empty labels, dedupes, honours order', () {
    const red = SafeLabel(name: 'Quan trọng', colorValue: 0xFFE11D48);
    const blue = SafeLabel(name: 'Du lịch', colorValue: 0xFF0284C7);
    // Empty label: server entity only, no documents.
    expect(mergeSafeLabels(serverLabels: [red]), [red]);
    // Document assignment with different casing dedupes; server wins.
    expect(
      mergeSafeLabels(
        serverLabels: [red],
        documentLabels: [
          const SafeLabel(name: 'quan trọng', colorValue: 0xFF000000),
          blue,
        ],
      ).map((l) => l.name),
      ['Du lịch', 'Quan trọng'],
    );
    // Saved order wins over alphabetical.
    expect(
      mergeSafeLabels(
        serverLabels: [red, blue],
        order: ['Quan trọng', 'Du lịch'],
      ).map((l) => l.name),
      ['Quan trọng', 'Du lịch'],
    );
    // Authoritative merge (no known labels) drops deleted labels.
    expect(mergeSafeLabels(serverLabels: [blue]).map((l) => l.name), [
      'Du lịch',
    ]);
  });
}
