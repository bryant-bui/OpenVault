import 'vault_item_models.dart';

/// Last verified / desired Vault+ metadata. Instances are only ever
/// persisted inside a SafeKey-encrypted blob in app-private storage.
/// No plaintext title, folder, label, note or per-file key is written
/// to disk outside that ciphertext.
class SafeMetadataSnapshot {
  const SafeMetadataSnapshot({
    required this.documents,
    required this.folders,
    required this.labels,
    required this.labelOrder,
    required this.convertedCategories,
    required this.folderIdsByKey,
    required this.labelIdsByKey,
  });

  static const empty = SafeMetadataSnapshot(
    documents: [],
    folders: [],
    labels: [],
    labelOrder: [],
    convertedCategories: {},
    folderIdsByKey: {},
    labelIdsByKey: {},
  );

  final List<SafeDocumentItem> documents;
  final List<String> folders;
  final List<SafeLabel> labels;
  final List<String> labelOrder;
  final Set<SafeStorageFilter> convertedCategories;
  final Map<String, String> folderIdsByKey;
  final Map<String, String> labelIdsByKey;

  SafeMetadataSnapshot copyWith({
    List<SafeDocumentItem>? documents,
    List<String>? folders,
    List<SafeLabel>? labels,
    List<String>? labelOrder,
    Set<SafeStorageFilter>? convertedCategories,
    Map<String, String>? folderIdsByKey,
    Map<String, String>? labelIdsByKey,
  }) => SafeMetadataSnapshot(
    documents: documents ?? this.documents,
    folders: folders ?? this.folders,
    labels: labels ?? this.labels,
    labelOrder: labelOrder ?? this.labelOrder,
    convertedCategories: convertedCategories ?? this.convertedCategories,
    folderIdsByKey: folderIdsByKey ?? this.folderIdsByKey,
    labelIdsByKey: labelIdsByKey ?? this.labelIdsByKey,
  );
}

Map<String, dynamic> safeMetadataSnapshotToJson(
  SafeMetadataSnapshot snapshot, {
  required String identityHash,
  required String keyFingerprint,
}) => {
  'v': 1,
  'identityHash': identityHash,
  'keyFingerprint': keyFingerprint,
  'documents': [
    for (final d in snapshot.documents)
      {
        'id': d.id,
        'title': d.title,
        'mimeType': d.mimeType,
        'byteLength': d.byteLength,
        'createdAt': d.createdAt,
        'folderId': d.folderId,
        'isFavorite': d.isFavorite,
        'isQuickNote': d.isQuickNote,
        'noteContent': d.noteContent,
        'previewTag': d.previewTag,
        'digestHex': d.digestHex,
        'category': d.category,
        'fileName': d.fileName,
        'fileKeyB64': d.fileKeyB64,
        'thumbKeyB64': d.thumbKeyB64,
        'hasThumbnail': d.hasThumbnail,
        'notes': d.notes,
        'expiresAt': d.expiresAt,
        'labels': [for (final l in d.labels) l.toJson()],
      },
  ],
  'folders': snapshot.folders,
  'labels': [for (final l in snapshot.labels) l.toJson()],
  'labelOrder': snapshot.labelOrder,
  'convertedCategories': [for (final f in snapshot.convertedCategories) f.name],
  'folderIdsByKey': snapshot.folderIdsByKey,
  'labelIdsByKey': snapshot.labelIdsByKey,
};

SafeMetadataSnapshot? safeMetadataSnapshotFromJson(
  dynamic raw, {
  required String identityHash,
  required String keyFingerprint,
}) {
  if (raw is! Map) return null;
  if (raw['identityHash'] != identityHash ||
      raw['keyFingerprint'] != keyFingerprint) {
    return null;
  }
  List<String> strings(dynamic v) =>
      v is List ? [for (final e in v) e.toString()] : const [];
  Map<String, String> stringMap(dynamic v) => v is Map
      ? {for (final e in v.entries) e.key.toString(): e.value.toString()}
      : const {};
  final documents = <SafeDocumentItem>[];
  final rawDocs = raw['documents'];
  if (rawDocs is List) {
    for (final e in rawDocs) {
      if (e is! Map || (e['id']?.toString() ?? '').isEmpty) continue;
      documents.add(
        SafeDocumentItem(
          id: e['id'].toString(),
          title: e['title']?.toString() ?? 'Encrypted File',
          mimeType: e['mimeType']?.toString() ?? 'application/octet-stream',
          byteLength: (e['byteLength'] as num?)?.toInt() ?? 0,
          createdAt: e['createdAt']?.toString() ?? '',
          folderId: e['folderId']?.toString(),
          isFavorite: e['isFavorite'] == true,
          isQuickNote: e['isQuickNote'] == true,
          noteContent: e['noteContent']?.toString(),
          previewTag: e['previewTag']?.toString(),
          digestHex: e['digestHex']?.toString(),
          category: e['category']?.toString() ?? 'other',
          fileName: e['fileName']?.toString(),
          fileKeyB64: e['fileKeyB64']?.toString(),
          thumbKeyB64: e['thumbKeyB64']?.toString(),
          hasThumbnail: e['hasThumbnail'] == true,
          notes: e['notes']?.toString(),
          expiresAt: e['expiresAt']?.toString(),
          labels: e['labels'] is List
              ? [for (final l in e['labels'] as List) ?SafeLabel.fromJson(l)]
              : const [],
        ),
      );
    }
  }
  return SafeMetadataSnapshot(
    documents: documents,
    folders: strings(raw['folders']),
    labels: raw['labels'] is List
        ? [for (final l in raw['labels'] as List) ?SafeLabel.fromJson(l)]
        : const [],
    labelOrder: strings(raw['labelOrder']),
    convertedCategories: {
      for (final name in strings(raw['convertedCategories']))
        ...SafeStorageFilter.values.where((f) => f.name == name),
    },
    folderIdsByKey: stringMap(raw['folderIdsByKey']),
    labelIdsByKey: stringMap(raw['labelIdsByKey']),
  );
}

String safeMetadataNameKey(String name) => name.trim().toLowerCase();

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEq(Map<String, String> a, Map<String, String> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

bool safeDocumentMetadataEquals(SafeDocumentItem a, SafeDocumentItem b) =>
    a.id == b.id &&
    a.title == b.title &&
    a.mimeType == b.mimeType &&
    a.byteLength == b.byteLength &&
    a.createdAt == b.createdAt &&
    a.folderId == b.folderId &&
    a.isFavorite == b.isFavorite &&
    a.isQuickNote == b.isQuickNote &&
    a.noteContent == b.noteContent &&
    a.previewTag == b.previewTag &&
    a.digestHex == b.digestHex &&
    a.category == b.category &&
    a.fileName == b.fileName &&
    a.fileKeyB64 == b.fileKeyB64 &&
    a.thumbKeyB64 == b.thumbKeyB64 &&
    a.hasThumbnail == b.hasThumbnail &&
    a.notes == b.notes &&
    a.expiresAt == b.expiresAt &&
    _listEq(
      [...a.labels]..sort((x, y) => x.key.compareTo(y.key)),
      [...b.labels]..sort((x, y) => x.key.compareTo(y.key)),
    );

/// Semantic equality for coalescing: document/folder/label order in
/// the snapshot lists is presentation, labelOrder is real user data.
bool safeMetadataSnapshotEquals(
  SafeMetadataSnapshot a,
  SafeMetadataSnapshot b,
) {
  if (a.documents.length != b.documents.length) return false;
  final bDocs = {for (final d in b.documents) d.id: d};
  for (final d in a.documents) {
    final other = bDocs[d.id];
    if (other == null || !safeDocumentMetadataEquals(d, other)) return false;
  }
  final aFolders = a.folders.map(safeMetadataNameKey).toSet();
  final bFolders = b.folders.map(safeMetadataNameKey).toSet();
  if (aFolders.length != a.folders.length ||
      bFolders.length != b.folders.length ||
      !aFolders.containsAll(bFolders) ||
      !bFolders.containsAll(aFolders)) {
    return false;
  }
  // Folder casing is user-visible metadata.
  final bFolderByKey = {for (final f in b.folders) safeMetadataNameKey(f): f};
  if (a.folders.any((f) => bFolderByKey[safeMetadataNameKey(f)] != f)) {
    return false;
  }
  if (a.labels.length != b.labels.length) return false;
  final bLabels = {for (final l in b.labels) l.key: l};
  if (a.labels.any((l) => bLabels[l.key] != l)) return false;
  return _listEq(
        a.labelOrder.map(safeMetadataNameKey).toList(),
        b.labelOrder.map(safeMetadataNameKey).toList(),
      ) &&
      a.convertedCategories.length == b.convertedCategories.length &&
      a.convertedCategories.containsAll(b.convertedCategories) &&
      _mapEq(a.folderIdsByKey, b.folderIdsByKey) &&
      _mapEq(a.labelIdsByKey, b.labelIdsByKey);
}

class SafeMetadataMergeResult {
  const SafeMetadataMergeResult({
    required this.desired,
    required this.conflicts,
  });

  /// Local desired state after incorporating every non-conflicting
  /// server change. Conflicted entities keep the local value here;
  /// they are excluded from the flush by [conflicts].
  final SafeMetadataSnapshot desired;

  /// Stable conflict keys: `folder:<id>`, `label:<id>`,
  /// `document:<id>`, `preferences`.
  final Set<String> conflicts;
}

Map<String, String> _folderEntities(SafeMetadataSnapshot s) {
  final out = <String, String>{};
  for (final name in s.folders) {
    final id = s.folderIdsByKey[safeMetadataNameKey(name)];
    out[id ?? 'name:${safeMetadataNameKey(name)}'] = name;
  }
  return out;
}

Map<String, SafeLabel> _labelEntities(SafeMetadataSnapshot s) {
  final out = <String, SafeLabel>{};
  for (final label in s.labels) {
    final id = s.labelIdsByKey[label.key];
    out[id ?? 'name:${label.key}'] = label;
  }
  return out;
}

T _mergeScalar<T>(T base, T desired, T server, void Function() onConflict) {
  if (desired == base) return server;
  if (server == base || server == desired) return desired;
  onConflict();
  return desired;
}

/// Three-way merge of Vault+ metadata.
///
/// [base] is the last server state this device verified, [desired]
/// is the optimistic local state persisted in the outbox, [server]
/// is freshly fetched and decrypted. Non-overlapping changes merge;
/// same-field divergence, delete-vs-edit and delete-vs-assign/move
/// are reported in [SafeMetadataMergeResult.conflicts] and never
/// silently overwrite the server.
SafeMetadataMergeResult mergeSafeMetadataSnapshots({
  required SafeMetadataSnapshot base,
  required SafeMetadataSnapshot desired,
  required SafeMetadataSnapshot server,
}) {
  final conflicts = <String>{};

  // ---- Folders (entity id identity; name-only legacy folders use a
  // synthetic id and adopt the server entity id when one appears).
  final baseFolders = _folderEntities(base);
  final desiredFolders = _folderEntities(desired);
  final serverFolders = _folderEntities(server);
  final mergedFolders = <String, String>{}; // id -> name
  final folderIds = <String>{
    ...baseFolders.keys,
    ...desiredFolders.keys,
    ...serverFolders.keys,
  };
  // A locally created folder whose name another device also created
  // adopts that server entity instead of duplicating it.
  final serverFolderIdByKey = {
    for (final e in serverFolders.entries) safeMetadataNameKey(e.value): e.key,
  };
  final adoptedFolderIds = <String, String>{};
  for (final id in folderIds.toList()) {
    if (baseFolders.containsKey(id) || !desiredFolders.containsKey(id)) {
      continue;
    }
    if (serverFolders.containsKey(id)) continue;
    final serverId =
        serverFolderIdByKey[safeMetadataNameKey(desiredFolders[id]!)];
    if (serverId != null && !desiredFolders.containsKey(serverId)) {
      adoptedFolderIds[id] = serverId;
    }
  }
  for (final id in folderIds) {
    if (adoptedFolderIds.containsKey(id)) continue;
    final b = baseFolders[id];
    final d =
        desiredFolders[id] ??
        (adoptedFolderIds.entries
            .where((e) => e.value == id)
            .map((e) => desiredFolders[e.key])
            .firstOrNull);
    final s = serverFolders[id];
    if (d == null && b != null) {
      // Local delete.
      if (s == null) continue;
      if (s != b) conflicts.add('folder:$id');
      continue; // keep deleted locally either way
    }
    if (d != null && b == null) {
      // Local create (or adopted same-name server folder).
      if (s == null) {
        mergedFolders[id] = d;
      } else if (id.startsWith('name:') || adoptedFolderIds.containsValue(id)) {
        mergedFolders[id] = s; // adopt server casing/entity
      } else {
        // Same client-generated id already on the server: a retry
        // after create+rename landed partially. Desired wins.
        mergedFolders[id] = d;
      }
      continue;
    }
    if (d != null && b != null) {
      if (s == null) {
        if (d == b) continue; // server delete accepted
        conflicts.add('folder:$id'); // delete vs rename
        mergedFolders[id] = d;
      } else {
        mergedFolders[id] = _mergeScalar(
          b,
          d,
          s,
          () => conflicts.add('folder:$id'),
        );
      }
      continue;
    }
    if (s != null) mergedFolders[id] = s; // server-only
  }

  // ---- Labels, same model plus colour.
  final baseLabels = _labelEntities(base);
  final desiredLabels = _labelEntities(desired);
  final serverLabels = _labelEntities(server);
  final mergedLabels = <String, SafeLabel>{};
  final labelIds = <String>{
    ...baseLabels.keys,
    ...desiredLabels.keys,
    ...serverLabels.keys,
  };
  final serverLabelIdByKey = {
    for (final e in serverLabels.entries) e.value.key: e.key,
  };
  final adoptedLabelIds = <String, String>{};
  for (final id in labelIds.toList()) {
    if (baseLabels.containsKey(id) || !desiredLabels.containsKey(id)) {
      continue;
    }
    if (serverLabels.containsKey(id)) continue;
    final serverId = serverLabelIdByKey[desiredLabels[id]!.key];
    if (serverId != null && !desiredLabels.containsKey(serverId)) {
      adoptedLabelIds[id] = serverId;
    }
  }
  for (final id in labelIds) {
    if (adoptedLabelIds.containsKey(id)) continue;
    final b = baseLabels[id];
    final d =
        desiredLabels[id] ??
        (adoptedLabelIds.entries
            .where((e) => e.value == id)
            .map((e) => desiredLabels[e.key])
            .firstOrNull);
    final s = serverLabels[id];
    if (d == null && b != null) {
      if (s == null) continue;
      if (s != b) conflicts.add('label:$id');
      continue;
    }
    if (d != null && b == null) {
      if (s == null) {
        mergedLabels[id] = d;
      } else if (id.startsWith('name:') || adoptedLabelIds.containsValue(id)) {
        mergedLabels[id] = s; // adopt same-name server label
      } else {
        mergedLabels[id] = d; // own id retry: create+rename/recolour
      }
      continue;
    }
    if (d != null && b != null) {
      if (s == null) {
        if (d == b) continue;
        conflicts.add('label:$id');
        mergedLabels[id] = d;
      } else {
        var conflict = false;
        final name = _mergeScalar(
          b.name,
          d.name,
          s.name,
          () => conflict = true,
        );
        final color = _mergeScalar(
          b.colorValue,
          d.colorValue,
          s.colorValue,
          () => conflict = true,
        );
        if (conflict) conflicts.add('label:$id');
        mergedLabels[id] = SafeLabel(name: name, colorValue: color);
      }
      continue;
    }
    if (s != null) mergedLabels[id] = s;
  }

  // Delete-vs-assign/move: a folder/label deleted locally while the
  // server newly assigned/moved a document into it is a conflict,
  // not a silent unfile/unassign of the other device's change.
  final baseDocs = {for (final d in base.documents) d.id: d};
  final desiredDocs = {for (final d in desired.documents) d.id: d};
  final serverDocs = {for (final d in server.documents) d.id: d};
  for (final e in baseFolders.entries) {
    if (desiredFolders.containsKey(e.key)) continue;
    final key = safeMetadataNameKey(e.value);
    for (final doc in server.documents) {
      if (doc.folderId == null || safeMetadataNameKey(doc.folderId!) != key) {
        continue;
      }
      final baseFolder = baseDocs[doc.id]?.folderId;
      if (baseFolder == null || safeMetadataNameKey(baseFolder) != key) {
        conflicts.add('folder:${e.key}');
      }
    }
  }
  for (final e in baseLabels.entries) {
    if (desiredLabels.containsKey(e.key)) continue;
    for (final doc in server.documents) {
      if (!doc.labels.any((l) => l.key == e.value.key)) continue;
      final wasAssigned =
          baseDocs[doc.id]?.labels.any((l) => l.key == e.value.key) ?? false;
      if (!wasAssigned) conflicts.add('label:${e.key}');
    }
  }

  // Label rename mapping (entity id -> old key, new key) so a server
  // unassign of the old name is not resurrected as the new name.
  final labelRenames = <String, String>{};
  for (final e in baseLabels.entries) {
    final d = desiredLabels[e.key];
    if (d != null && d.key != e.value.key) {
      labelRenames[e.value.key] = d.key;
    }
  }
  final canonicalLabelByKey = {for (final l in mergedLabels.values) l.key: l};

  // ---- Documents, field-level.
  final mergedDocs = <SafeDocumentItem>[];
  final docIds = <String>{
    ...baseDocs.keys,
    ...desiredDocs.keys,
    ...serverDocs.keys,
  };
  for (final id in docIds) {
    final b = baseDocs[id];
    final d = desiredDocs[id];
    final s = serverDocs[id];
    if (d == null) {
      // Metadata outbox never deletes documents. A server-only doc
      // joins the desired view; a locally removed doc stays removed
      // (document deletion has its own confirmed path).
      if (b == null && s != null) mergedDocs.add(s);
      continue;
    }
    if (s == null) {
      if (b == null) {
        // Uploaded locally after base was captured; keep it, the
        // flush treats it as already-created once it reaches server.
        mergedDocs.add(d);
      } else if (!safeDocumentMetadataEquals(d, b)) {
        conflicts.add('document:$id'); // server delete vs local edit
        mergedDocs.add(d);
      }
      continue;
    }
    final effectiveBase = b ?? s;
    var conflict = false;
    void mark() => conflict = true;
    final title = _mergeScalar(effectiveBase.title, d.title, s.title, mark);
    final folderId = _mergeScalar<String?>(
      effectiveBase.folderId,
      d.folderId,
      s.folderId,
      mark,
    );
    final favorite = _mergeScalar(
      effectiveBase.isFavorite,
      d.isFavorite,
      s.isFavorite,
      mark,
    );
    final category = _mergeScalar(
      effectiveBase.category,
      d.category,
      s.category,
      mark,
    );
    final fileName = _mergeScalar<String?>(
      effectiveBase.fileName,
      d.fileName,
      s.fileName,
      mark,
    );
    final notes = _mergeScalar<String?>(
      effectiveBase.notes,
      d.notes,
      s.notes,
      mark,
    );
    final expiresAt = _mergeScalar<String?>(
      effectiveBase.expiresAt,
      d.expiresAt,
      s.expiresAt,
      mark,
    );
    // Quick-note body + byte length move together.
    final localNoteChanged =
        d.noteContent != effectiveBase.noteContent ||
        d.isQuickNote != effectiveBase.isQuickNote;
    final serverNoteChanged =
        s.noteContent != effectiveBase.noteContent ||
        s.isQuickNote != effectiveBase.isQuickNote;
    var noteContent = s.noteContent;
    var isQuickNote = s.isQuickNote;
    var byteLength = s.byteLength;
    if (localNoteChanged && !serverNoteChanged) {
      noteContent = d.noteContent;
      isQuickNote = d.isQuickNote;
      byteLength = d.byteLength;
    } else if (localNoteChanged &&
        serverNoteChanged &&
        (d.noteContent != s.noteContent || d.isQuickNote != s.isQuickNote)) {
      mark();
      noteContent = d.noteContent;
      isQuickNote = d.isQuickNote;
      byteLength = d.byteLength;
    }
    if (localNoteChanged && s.fileKeyB64 != effectiveBase.fileKeyB64) {
      // The blob key rotated elsewhere; uploading the local note
      // body under the old key would corrupt the document.
      mark();
    }
    // Label assignments merge as sets: server set + local additions
    // - local removals.
    final baseKeys = effectiveBase.labels.map((l) => l.key).toSet();
    final desiredKeys = d.labels.map((l) => l.key).toSet();
    final serverKeys = s.labels.map((l) => l.key).toSet();
    for (final rename in labelRenames.entries) {
      if (baseKeys.contains(rename.key) &&
          desiredKeys.contains(rename.value) &&
          !serverKeys.contains(rename.key) &&
          !serverKeys.contains(rename.value)) {
        mark(); // rename vs server unassign
      }
    }
    final mergedKeys = <String>{
      ...serverKeys,
      ...desiredKeys.difference(baseKeys),
    }..removeAll(baseKeys.difference(desiredKeys));
    // A label deleted locally stays deleted even if the server doc
    // still carries it (delete-vs-new-assign was flagged above).
    for (final e in baseLabels.entries) {
      if (!desiredLabels.containsKey(e.key) &&
          !conflicts.contains('label:${e.key}')) {
        mergedKeys.remove(e.value.key);
      }
    }
    final labels = <SafeLabel>[
      for (final key in mergedKeys)
        canonicalLabelByKey[key] ??
            d.labels.where((l) => l.key == key).firstOrNull ??
            s.labels.where((l) => l.key == key).firstOrNull ??
            SafeLabel(name: key, colorValue: 0xFF2563EB),
    ]..sort((a, b) => a.key.compareTo(b.key));
    if (conflict) conflicts.add('document:$id');
    mergedDocs.add(
      SafeDocumentItem(
        id: id,
        title: title,
        mimeType: s.mimeType,
        byteLength: byteLength,
        createdAt: s.createdAt,
        folderId: folderId,
        isFavorite: favorite,
        isQuickNote: isQuickNote,
        isOfflineReady: d.isOfflineReady,
        noteContent: noteContent,
        previewTag: s.previewTag,
        digestHex: s.digestHex,
        category: category,
        fileName: fileName,
        fileKeyB64: s.fileKeyB64,
        thumbKeyB64: s.thumbKeyB64,
        hasThumbnail: s.hasThumbnail,
        notes: notes,
        expiresAt: expiresAt,
        labels: labels,
      ),
    );
  }

  // ---- Preferences: label order + converted categories.
  final converted = <SafeStorageFilter>{
    ...desired.convertedCategories,
    ...server.convertedCategories,
  };
  List<String> orderKeys(List<String> order) =>
      order.map(safeMetadataNameKey).toList();
  final baseOrder = orderKeys(base.labelOrder);
  final desiredOrder = orderKeys(desired.labelOrder);
  final serverOrder = orderKeys(server.labelOrder);
  final mergedLabelKeys = mergedLabels.values.map((l) => l.key).toSet();
  List<String> materializeOrder(List<String> keys) {
    final nameByKey = {for (final l in mergedLabels.values) l.key: l.name};
    final out = <String>[];
    for (final key in keys) {
      final name = nameByKey[key];
      if (name != null && !out.contains(name)) out.add(name);
    }
    for (final label in mergedLabels.values) {
      if (!out.contains(label.name)) out.add(label.name);
    }
    return out;
  }

  List<String> mergedOrder;
  if (_listEq(desiredOrder, baseOrder)) {
    mergedOrder = materializeOrder(serverOrder);
  } else if (_listEq(serverOrder, baseOrder) ||
      _listEq(serverOrder, desiredOrder)) {
    mergedOrder = materializeOrder(desiredOrder);
  } else {
    // Both reordered. If the relative order of labels present in
    // all three differs, that is a real conflict; otherwise keep
    // the local order and slot server-only labels in by their
    // server neighbours.
    final common = baseOrder
        .where(desiredOrder.contains)
        .where(serverOrder.contains)
        .toSet();
    final relDesired = desiredOrder.where(common.contains).toList();
    final relServer = serverOrder.where(common.contains).toList();
    final relBase = baseOrder.where(common.contains).toList();
    if (!_listEq(relDesired, relServer) &&
        !_listEq(relDesired, relBase) &&
        !_listEq(relServer, relBase)) {
      conflicts.add('preferences');
      mergedOrder = materializeOrder(desiredOrder);
    } else {
      final keys = desiredOrder.where(mergedLabelKeys.contains).toList();
      for (var i = 0; i < serverOrder.length; i++) {
        final key = serverOrder[i];
        if (!mergedLabelKeys.contains(key) || keys.contains(key)) continue;
        var insertAt = keys.length;
        for (var j = i + 1; j < serverOrder.length; j++) {
          final idx = keys.indexOf(serverOrder[j]);
          if (idx >= 0) {
            insertAt = idx;
            break;
          }
        }
        keys.insert(insertAt, key);
      }
      mergedOrder = materializeOrder(keys);
    }
  }

  final folderList = <String>[
    for (final name in server.folders)
      if (mergedFolders.values.any(
        (n) => safeMetadataNameKey(n) == safeMetadataNameKey(name),
      ))
        mergedFolders.values.firstWhere(
          (n) => safeMetadataNameKey(n) == safeMetadataNameKey(name),
        ),
    for (final name in mergedFolders.values)
      if (!server.folders.any(
        (n) => safeMetadataNameKey(n) == safeMetadataNameKey(name),
      ))
        name,
  ];
  final labelList = <SafeLabel>[
    for (final name in mergedOrder)
      if (canonicalLabelByKey[safeMetadataNameKey(name)] != null)
        canonicalLabelByKey[safeMetadataNameKey(name)]!,
    for (final label in mergedLabels.values)
      if (!mergedOrder.any((n) => safeMetadataNameKey(n) == label.key)) label,
  ];

  return SafeMetadataMergeResult(
    desired: SafeMetadataSnapshot(
      documents: mergedDocs,
      folders: folderList,
      labels: labelList,
      labelOrder: mergedOrder,
      convertedCategories: converted,
      folderIdsByKey: {
        for (final e in mergedFolders.entries)
          if (!e.key.startsWith('name:')) safeMetadataNameKey(e.value): e.key,
      },
      labelIdsByKey: {
        for (final e in mergedLabels.entries)
          if (!e.key.startsWith('name:')) e.value.key: e.key,
      },
    ),
    conflicts: conflicts,
  );
}
