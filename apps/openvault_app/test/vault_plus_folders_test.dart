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

  test('existing category labels on documents become filter chips', () {
    SafeDocumentItem doc(
      String id, {
      String category = 'other',
      String mimeType = 'application/pdf',
      bool isQuickNote = false,
      String? folderId,
    }) => SafeDocumentItem(
      id: id,
      title: id,
      mimeType: mimeType,
      byteLength: 1,
      createdAt: '2026-11-24T00:00:00Z',
      category: category,
      isQuickNote: isQuickNote,
      folderId: folderId,
    );
    final docs = [
      // A CCCD photo carries the CCCD / ID label, not Ảnh.
      doc('id-photo', category: 'id_card', mimeType: 'image/jpeg'),
      doc('photo', mimeType: 'image/jpeg', folderId: 'Folder'),
      doc('receipt', category: 'financial', folderId: 'Folder'),
      doc('passport', category: 'passport'),
      doc('paper'),
      doc('note', mimeType: 'text/plain', isQuickNote: true),
    ];
    // Only categories actually present, stable order, folder
    // documents included so the row is the same inside a folder.
    expect(presentSafeCategoryFilters(docs), [
      SafeStorageFilter.idCard,
      SafeStorageFilter.passport,
      SafeStorageFilter.finance,
      SafeStorageFilter.photos,
      SafeStorageFilter.documents,
      SafeStorageFilter.notes,
    ]);
    expect(presentSafeCategoryFilters(const []), isEmpty);
    // Filtering matches the label printed on the row.
    final photos = VaultPlusState(
      documents: docs,
      storageFilter: SafeStorageFilter.photos,
    );
    expect(photos.filteredDocuments.map((d) => d.id), ['photo']);
    final inFolder = VaultPlusState(
      documents: docs,
      selectedFolder: 'Folder',
      storageFilter: SafeStorageFilter.finance,
    );
    expect(inFolder.filteredDocuments.map((d) => d.id), ['receipt']);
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
