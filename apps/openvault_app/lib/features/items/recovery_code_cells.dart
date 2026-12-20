/// One recovery-code cell: two groups of four characters, displayed
/// as `XXXX XXXX`. [copyValue] preserves every code character exactly;
/// only the separator between the two groups is normalized to a space.
class RecoveryCodeCell {
  const RecoveryCodeCell({required this.display, required this.copyValue});

  final String display;
  final String copyValue;
}

String _group4(String value) {
  final groups = <String>[];
  for (var i = 0; i < value.length; i += 4) {
    final end = i + 4 > value.length ? value.length : i + 4;
    groups.add(value.substring(i, end));
  }
  return groups.join(' ');
}

RecoveryCodeCell _cellFromGroups(List<String> groups) {
  final display = groups.join(' ');
  return RecoveryCodeCell(display: display, copyValue: display);
}

/// Parses recovery codes into cells of two 4-character groups.
///
/// Accepted input includes one code per line/comma/semicolon entry,
/// `XXXX XXXX`, `XXXX-XXXX`, `XXXXXXXX`, and a stream of 4-character
/// groups separated by spaces, hyphens, commas, semicolons or lines.
/// A trailing single group or shorter remainder is kept as its own
/// cell; characters are never padded, dropped or reordered. Entries
/// containing other punctuation are preserved verbatim as one cell.
List<RecoveryCodeCell> parseRecoveryCodeCells(String raw) {
  final entries = raw
      .split(RegExp(r'[\n,;]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList(growable: false);
  if (entries.isEmpty) return const [];

  final tokens = <String>[
    for (final entry in entries)
      ...entry.split(RegExp(r'[\s-]+')).where((e) => e.isNotEmpty),
  ];
  if (tokens.isNotEmpty &&
      tokens.every(
        (token) =>
            (token.length == 4 || token.length == 8) &&
            RegExp(r'^[\w]+$', unicode: true).hasMatch(token),
      )) {
    final groups = <String>[
      for (final token in tokens)
        if (token.length == 8) ...[
          token.substring(0, 4),
          token.substring(4),
        ] else
          token,
    ];
    return [
      for (var i = 0; i < groups.length; i += 2)
        _cellFromGroups(
          groups.sublist(i, i + 2 > groups.length ? groups.length : i + 2),
        ),
    ];
  }

  final cells = <RecoveryCodeCell>[];
  for (final entry in entries) {
    // Only spaces/hyphens are treated as group separators. Any other
    // punctuation may be part of the code, so keep that entry exact.
    if (RegExp(r'[^\w\s-]', unicode: true).hasMatch(entry)) {
      cells.add(RecoveryCodeCell(display: entry, copyValue: entry));
      continue;
    }
    final compact = entry.replaceAll(RegExp(r'[\s-]+'), '');
    for (var i = 0; i < compact.length; i += 8) {
      final end = i + 8 > compact.length ? compact.length : i + 8;
      final display = _group4(compact.substring(i, end));
      cells.add(RecoveryCodeCell(display: display, copyValue: display));
    }
  }
  return cells;
}

/// Number of cells under the previous one-entry-per-cell rule. Used
/// only to decide whether legacy used indexes still line up.
int legacyRecoveryCellCount(String raw) => raw
    .split(RegExp(r'[\n,;]+'))
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .length;

/// Parses persisted used indexes. New state is versioned (`v2:`)
/// because cell boundaries changed to two 4-character groups.
/// Legacy unversioned indexes are migrated only when the old and new
/// cell counts match; otherwise they are reset rather than risk
/// marking the wrong codes as used.
Set<int> parseRecoveryUsedIndexes(
  String raw, {
  required int cellCount,
  required int legacyCellCount,
}) {
  final value = raw.trim();
  if (value.isEmpty) return const {};
  final String indexes;
  if (value.startsWith('v2:')) {
    indexes = value.substring(3);
  } else if (legacyCellCount == cellCount) {
    indexes = value;
  } else {
    return const {};
  }
  return indexes
      .split(',')
      .map((e) => int.tryParse(e.trim()))
      .whereType<int>()
      .where((i) => i >= 0 && i < cellCount)
      .toSet();
}

String encodeRecoveryUsedIndexes(Set<int> used) =>
    'v2:${(used.toList()..sort()).join(',')}';
