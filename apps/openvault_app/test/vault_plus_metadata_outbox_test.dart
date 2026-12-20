import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_plus_metadata_outbox.dart';

SafeDocumentItem doc(
  String id, {
  String title = 'Doc',
  String? folder,
  bool favorite = false,
  String? note,
  List<SafeLabel> labels = const [],
}) => SafeDocumentItem(
  id: id,
  title: title,
  mimeType: note == null ? 'application/pdf' : 'text/plain',
  byteLength: note?.length ?? 100,
  createdAt: '2026-12-20',
  folderId: folder,
  isFavorite: favorite,
  isQuickNote: note != null,
  noteContent: note,
  fileKeyB64: 'file-key-$id',
  labels: labels,
);

SafeMetadataSnapshot snap({
  List<SafeDocumentItem> documents = const [],
  List<String> folders = const [],
  List<SafeLabel> labels = const [],
  List<String>? labelOrder,
  Map<String, String> folderIds = const {},
  Map<String, String> labelIds = const {},
}) => SafeMetadataSnapshot(
  documents: documents,
  folders: folders,
  labels: labels,
  labelOrder: labelOrder ?? [for (final l in labels) l.name],
  convertedCategories: const {},
  folderIdsByKey: folderIds,
  labelIdsByKey: labelIds,
);

void main() {
  const red = SafeLabel(name: 'Important', colorValue: 0xFFE11D48);
  const blue = SafeLabel(name: 'Work', colorValue: 0xFF2563EB);

  test('snapshot JSON is bound to identity and key fingerprint', () {
    final snapshot = snap(documents: [doc('1', title: 'Secret title')]);
    final json = safeMetadataSnapshotToJson(
      snapshot,
      identityHash: 'identity-a',
      keyFingerprint: 'key-a',
    );
    expect(
      safeMetadataSnapshotFromJson(
        json,
        identityHash: 'identity-a',
        keyFingerprint: 'key-a',
      )?.documents.single.title,
      'Secret title',
    );
    // Wrong account or rotated Vault+ key: never applied.
    expect(
      safeMetadataSnapshotFromJson(
        json,
        identityHash: 'identity-b',
        keyFingerprint: 'key-a',
      ),
      isNull,
    );
    expect(
      safeMetadataSnapshotFromJson(
        json,
        identityHash: 'identity-a',
        keyFingerprint: 'key-b',
      ),
      isNull,
    );
  });

  test('create folder+label then assign/move coalesces in desired', () {
    final base = snap(documents: [doc('1')]);
    final desired = snap(
      documents: [
        doc('1', folder: 'Tax', labels: [red]),
      ],
      folders: ['Tax'],
      labels: [red],
      folderIds: {'tax': 'folder-1'},
      labelIds: {'important': 'label-1'},
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: desired,
      server: base,
    );
    expect(merged.conflicts, isEmpty);
    expect(merged.desired.folders, ['Tax']);
    expect(merged.desired.folderIdsByKey['tax'], 'folder-1');
    expect(merged.desired.documents.single.folderId, 'Tax');
    expect(merged.desired.documents.single.labels, [red]);
  });

  test('create then delete before sync returns to base (coalesced)', () {
    final base = snap(documents: [doc('1')]);
    // Desired after create+delete is semantically the base again,
    // so the repository deletes the outbox instead of syncing.
    expect(
      safeMetadataSnapshotEquals(base, snap(documents: [doc('1')])),
      isTrue,
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: base,
      server: base,
    );
    expect(merged.conflicts, isEmpty);
    expect(merged.desired.folders, isEmpty);
    expect(merged.desired.labels, isEmpty);
  });

  test('rename folder/label keeps entity ids and document links', () {
    final base = snap(
      documents: [
        doc('1', folder: 'Old', labels: [red]),
      ],
      folders: ['Old'],
      labels: [red],
      folderIds: {'old': 'folder-1'},
      labelIds: {'important': 'label-1'},
    );
    const renamed = SafeLabel(name: 'Urgent', colorValue: 0xFF7C3AED);
    final desired = snap(
      documents: [
        doc('1', folder: 'New', labels: [renamed]),
      ],
      folders: ['New'],
      labels: [renamed],
      folderIds: {'new': 'folder-1'},
      labelIds: {'urgent': 'label-1'},
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: desired,
      server: base,
    );
    expect(merged.conflicts, isEmpty);
    expect(merged.desired.folderIdsByKey['new'], 'folder-1');
    expect(merged.desired.labelIdsByKey['urgent'], 'label-1');
    expect(merged.desired.documents.single.folderId, 'New');
    expect(merged.desired.documents.single.labels, [renamed]);
  });

  test('non-overlapping server and local edits merge', () {
    final base = snap(documents: [doc('1', title: 'Base')]);
    final desired = snap(
      documents: [doc('1', title: 'Local title', favorite: true)],
    );
    final server = snap(
      documents: [
        doc('1', title: 'Base', folder: 'Server folder', labels: [blue]),
      ],
      folders: ['Server folder'],
      labels: [blue],
      folderIds: {'server folder': 'folder-9'},
      labelIds: {'work': 'label-9'},
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: desired,
      server: server,
    );
    expect(merged.conflicts, isEmpty);
    final result = merged.desired.documents.single;
    expect(result.title, 'Local title');
    expect(result.isFavorite, isTrue);
    expect(result.folderId, 'Server folder');
    expect(result.labels, [blue]);
  });

  test('same-field divergence conflicts and keeps local, no overwrite', () {
    final base = snap(
      documents: [doc('1', title: 'Base', note: 'base')],
    );
    final desired = snap(
      documents: [doc('1', title: 'Local', note: 'local note')],
    );
    final server = snap(
      documents: [doc('1', title: 'Server', note: 'server note')],
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: desired,
      server: server,
    );
    expect(merged.conflicts, contains('document:1'));
    expect(merged.desired.documents.single.title, 'Local');
    expect(merged.desired.documents.single.noteContent, 'local note');
  });

  test('delete folder vs server move into it conflicts', () {
    final base = snap(
      documents: [doc('1'), doc('2')],
      folders: ['Tax'],
      folderIds: {'tax': 'folder-1'},
    );
    final desired = snap(documents: [doc('1'), doc('2')]);
    final server = snap(
      documents: [
        doc('1'),
        doc('2', folder: 'Tax'),
      ],
      folders: ['Tax'],
      folderIds: {'tax': 'folder-1'},
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: desired,
      server: server,
    );
    expect(merged.conflicts, contains('folder:folder-1'));
    expect(merged.desired.folders, isEmpty);
  });

  test('delete label vs server assign conflicts', () {
    final base = snap(
      documents: [doc('1')],
      labels: [red],
      labelIds: {'important': 'label-1'},
    );
    final desired = snap(documents: [doc('1')]);
    final server = snap(
      documents: [
        doc('1', labels: [red]),
      ],
      labels: [red],
      labelIds: {'important': 'label-1'},
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: desired,
      server: server,
    );
    expect(merged.conflicts, contains('label:label-1'));
  });

  test('server delete vs local rename conflicts, server delete alone ok', () {
    final base = snap(folders: ['Tax'], folderIds: {'tax': 'folder-1'});
    final renamed = snap(
      folders: ['Tax 2026'],
      folderIds: {'tax 2026': 'folder-1'},
    );
    final conflict = mergeSafeMetadataSnapshots(
      base: base,
      desired: renamed,
      server: snap(),
    );
    expect(conflict.conflicts, contains('folder:folder-1'));
    expect(conflict.desired.folders, ['Tax 2026']);

    final accepted = mergeSafeMetadataSnapshots(
      base: base,
      desired: base,
      server: snap(),
    );
    expect(accepted.conflicts, isEmpty);
    expect(accepted.desired.folders, isEmpty);
  });

  test('same-name folder created on another device is adopted', () {
    final base = snap(documents: [doc('1')]);
    final desired = snap(
      documents: [doc('1', folder: 'Tax')],
      folders: ['Tax'],
      folderIds: {'tax': 'local-folder-id'},
    );
    final server = snap(
      documents: [doc('1')],
      folders: ['Tax'],
      folderIds: {'tax': 'server-folder-id'},
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: desired,
      server: server,
    );
    expect(merged.conflicts, isEmpty);
    expect(merged.desired.folderIdsByKey['tax'], 'server-folder-id');
    expect(merged.desired.documents.single.folderId, 'Tax');
  });

  test('already-applied desired state is idempotent', () {
    // Kill after server accepted but before outbox cleared: server
    // already equals desired, merge resolves with no conflicts.
    final base = snap(documents: [doc('1', title: 'Base')]);
    final desired = snap(
      documents: [doc('1', title: 'New', folder: 'Tax')],
      folders: ['Tax'],
      folderIds: {'tax': 'folder-1'},
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: desired,
      server: desired,
    );
    expect(merged.conflicts, isEmpty);
    expect(safeMetadataSnapshotEquals(merged.desired, desired), isTrue);
  });

  test('label reorder merges with server-created label', () {
    final base = snap(
      labels: [red, blue],
      labelIds: {'important': 'l1', 'work': 'l2'},
    );
    final desired = snap(
      labels: [blue, red],
      labelOrder: ['Work', 'Important'],
      labelIds: {'important': 'l1', 'work': 'l2'},
    );
    const green = SafeLabel(name: 'Family', colorValue: 0xFF059669);
    final server = snap(
      labels: [red, blue, green],
      labelOrder: ['Important', 'Work', 'Family'],
      labelIds: {'important': 'l1', 'work': 'l2', 'family': 'l3'},
    );
    final merged = mergeSafeMetadataSnapshots(
      base: base,
      desired: desired,
      server: server,
    );
    expect(merged.conflicts, isEmpty);
    expect(merged.desired.labelOrder, ['Work', 'Important', 'Family']);
  });
}
