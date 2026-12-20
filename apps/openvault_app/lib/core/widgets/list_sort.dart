import 'ov_animations.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/vault_item_models.dart';
import '../data/vault_repository.dart';
import '../theme/ov_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';

/// Shared list sorting for vault item lists and Vault+ documents.
///
/// Fields (Bùi 2026-12-20): "Ngày cập nhật" (updated date), "Chữ cái"
/// (name/title) and "Số thứ tự" (sequence). There is no explicit
/// ordinal stored on items or documents, so sequence is the stable
/// creation order: creation date, then id as the tie-break. Search
/// adds "Liên quan nhất" (relevance) as its default so the best
/// match stays first until the user picks another field.
///
/// Sorting never mutates the stored order: every helper returns a
/// new list, and swipe/search/filter logic keeps working on the
/// same items. The choice persists per user + list context across
/// restarts (SharedPreferences, keyed by a hash of the account
/// email so two accounts on one device never share a choice; the
/// email itself is not stored in the key).
enum OvSortField { updated, name, sequence, relevance }

enum OvSortDirection { ascending, descending }

class OvSortChoice {
  const OvSortChoice(this.field, this.direction);

  final OvSortField field;
  final OvSortDirection direction;

  static const defaultChoice = OvSortChoice(
    OvSortField.updated,
    OvSortDirection.descending,
  );
  static const searchDefault = OvSortChoice(
    OvSortField.relevance,
    OvSortDirection.descending,
  );

  OvSortChoice copyWith({OvSortField? field, OvSortDirection? direction}) =>
      OvSortChoice(field ?? this.field, direction ?? this.direction);

  String encode() => '${field.name}:${direction.name}';

  static OvSortChoice? decode(String? raw) {
    if (raw == null) return null;
    final parts = raw.split(':');
    if (parts.length != 2) return null;
    final field = OvSortField.values
        .where((f) => f.name == parts[0])
        .firstOrNull;
    final direction = OvSortDirection.values
        .where((d) => d.name == parts[1])
        .firstOrNull;
    if (field == null || direction == null) return null;
    return OvSortChoice(field, direction);
  }

  @override
  bool operator ==(Object other) =>
      other is OvSortChoice &&
      other.field == field &&
      other.direction == direction;

  @override
  int get hashCode => Object.hash(field, direction);
}

/// Folds Vietnamese diacritics for alphabetical ordering so "Ăn",
/// "Ân", "Đào" sort with A/D instead of after Z. Combining marks
/// (decomposed input) are dropped too.
String foldVietnamese(String input) {
  const groups = <String, String>{
    'a': 'àáảãạăằắẳẵặâầấẩẫậ',
    'e': 'èéẻẽẹêềếểễệ',
    'i': 'ìíỉĩị',
    'o': 'òóỏõọôồốổỗộơờớởỡợ',
    'u': 'ùúủũụưừứửữự',
    'y': 'ỳýỷỹỵ',
    'd': 'đ',
  };
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    if (rune >= 0x0300 && rune <= 0x036F) continue; // combining mark
    var folded = char;
    for (final entry in groups.entries) {
      if (entry.value.contains(char)) {
        folded = entry.key;
        break;
      }
    }
    buffer.write(folded);
  }
  return buffer.toString();
}

/// Natural alphabetical compare on the folded name: digit runs
/// compare numerically ("Mục 2" before "Mục 10"), then the raw
/// lowercase name breaks folded ties deterministically.
int compareNames(String a, String b) {
  final foldedA = foldVietnamese(a.trim());
  final foldedB = foldVietnamese(b.trim());
  var i = 0;
  var j = 0;
  bool isDigit(String s, int index) =>
      index < s.length &&
      s.codeUnitAt(index) >= 0x30 &&
      s.codeUnitAt(index) <= 0x39;
  while (i < foldedA.length && j < foldedB.length) {
    if (isDigit(foldedA, i) && isDigit(foldedB, j)) {
      var endI = i;
      while (isDigit(foldedA, endI)) {
        endI++;
      }
      var endJ = j;
      while (isDigit(foldedB, endJ)) {
        endJ++;
      }
      final numA = int.tryParse(foldedA.substring(i, endI)) ?? 0;
      final numB = int.tryParse(foldedB.substring(j, endJ)) ?? 0;
      if (numA != numB) return numA.compareTo(numB);
      // Same value, different padding ("01" vs "1"): shorter first,
      // but keep scanning so later text still decides first.
      i = endI;
      j = endJ;
      continue;
    }
    final cmp = foldedA[i].compareTo(foldedB[j]);
    if (cmp != 0) return cmp;
    i++;
    j++;
  }
  final lengthCmp = (foldedA.length - i).compareTo(foldedB.length - j);
  if (lengthCmp != 0) return lengthCmp;
  return a.trim().toLowerCase().compareTo(b.trim().toLowerCase());
}

DateTime? _parseDate(String? raw) =>
    raw == null || raw.isEmpty ? null : DateTime.tryParse(raw);

/// Stable sequence compare: creation date, then id. Items without
/// a creation date fall back to revision date, then sort last in
/// ascending order (unknown age is never "first").
int _compareSequence(
  DateTime? createdA,
  String idA,
  DateTime? createdB,
  String idB,
) {
  if (createdA == null && createdB == null) return idA.compareTo(idB);
  if (createdA == null) return 1;
  if (createdB == null) return -1;
  final byDate = createdA.compareTo(createdB);
  return byDate != 0 ? byDate : idA.compareTo(idB);
}

int _compareUpdated(
  DateTime? updatedA,
  DateTime? createdA,
  String idA,
  DateTime? updatedB,
  DateTime? createdB,
  String idB,
) {
  // Missing update date: fall back to creation, then epoch so the
  // item sinks in newest-first and rises in oldest-first.
  final a = updatedA ?? createdA;
  final b = updatedB ?? createdB;
  if (a == null && b == null) return idA.compareTo(idB);
  if (a == null) return -1;
  if (b == null) return 1;
  final byDate = a.compareTo(b);
  if (byDate != 0) return byDate;
  return _compareSequence(createdA, idA, createdB, idB);
}

/// Sorted copy of [items]; the input order is never mutated.
/// Relevance keeps the input order (search already ranked it).
List<VaultItem> sortVaultItems(List<VaultItem> items, OvSortChoice choice) {
  if (choice.field == OvSortField.relevance) {
    return List<VaultItem>.of(items);
  }
  final sorted = List<VaultItem>.of(items);
  int compare(VaultItem a, VaultItem b) => switch (choice.field) {
    OvSortField.updated => _compareUpdated(
      _parseDate(a.revisionDate),
      _parseDate(a.creationDate),
      a.id,
      _parseDate(b.revisionDate),
      _parseDate(b.creationDate),
      b.id,
    ),
    OvSortField.name => () {
      final byName = compareNames(a.name, b.name);
      return byName != 0
          ? byName
          : _compareSequence(
              _parseDate(a.creationDate),
              a.id,
              _parseDate(b.creationDate),
              b.id,
            );
    }(),
    OvSortField.sequence => _compareSequence(
      _parseDate(a.creationDate) ?? _parseDate(a.revisionDate),
      a.id,
      _parseDate(b.creationDate) ?? _parseDate(b.revisionDate),
      b.id,
    ),
    OvSortField.relevance => 0,
  };
  sorted.sort(
    (a, b) => choice.direction == OvSortDirection.ascending
        ? compare(a, b)
        : compare(b, a),
  );
  return sorted;
}

/// Sorted copy of Vault+ [docs]. Documents carry only a creation
/// date (no revision date is stored), so "Ngày cập nhật" orders by
/// that date; sequence is creation date + id, same as items.
List<SafeDocumentItem> sortSafeDocuments(
  List<SafeDocumentItem> docs,
  OvSortChoice choice,
) {
  if (choice.field == OvSortField.relevance) {
    return List<SafeDocumentItem>.of(docs);
  }
  final sorted = List<SafeDocumentItem>.of(docs);
  int compare(SafeDocumentItem a, SafeDocumentItem b) => switch (choice.field) {
    OvSortField.updated || OvSortField.sequence => _compareSequence(
      _parseDate(a.createdAt),
      a.id,
      _parseDate(b.createdAt),
      b.id,
    ),
    OvSortField.name => () {
      final byName = compareNames(a.title, b.title);
      return byName != 0
          ? byName
          : _compareSequence(
              _parseDate(a.createdAt),
              a.id,
              _parseDate(b.createdAt),
              b.id,
            );
    }(),
    OvSortField.relevance => 0,
  };
  sorted.sort(
    (a, b) => choice.direction == OvSortDirection.ascending
        ? compare(a, b)
        : compare(b, a),
  );
  return sorted;
}

// -- persistence ------------------------------------------------------

String _userKeyPart(String email) {
  // FNV-1a over the normalized email: stable per account, and the
  // preference key never contains the address itself.
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(email.trim().toLowerCase())) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

String _prefKey(String email, String contextKey) =>
    'ov_list_sort_v1_${_userKeyPart(email)}_$contextKey';

/// Sort choice for one list context, persisted per user. Context
/// keys: `category:<kind>`, `folder:<folderId>`, `favourites`,
/// `search`, `vaultplus`.
final listSortProvider =
    NotifierProvider.family<ListSortNotifier, OvSortChoice, String>(
      ListSortNotifier.new,
    );

class ListSortNotifier extends Notifier<OvSortChoice> {
  ListSortNotifier(this.contextKey);

  final String contextKey;
  bool _touched = false;

  OvSortChoice get _fallback => contextKey == 'search'
      ? OvSortChoice.searchDefault
      : OvSortChoice.defaultChoice;

  @override
  OvSortChoice build() {
    _load();
    return _fallback;
  }

  String get _email => ref.read(authStateProvider).email;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = OvSortChoice.decode(
        prefs.getString(_prefKey(_email, contextKey)),
      );
      // A relevance choice only makes sense in search; anywhere
      // else it falls back instead of silently freezing the order.
      if (!_touched &&
          saved != null &&
          (contextKey == 'search' || saved.field != OvSortField.relevance)) {
        state = saved;
      }
    } catch (_) {
      // No SharedPreferences channel (tests): keep the default.
    }
  }

  void select(OvSortChoice choice) {
    _touched = true;
    state = choice;
    SharedPreferences.getInstance()
        .then(
          (prefs) =>
              prefs.setString(_prefKey(_email, contextKey), choice.encode()),
        )
        .catchError((_) => false);
  }
}

// -- UI ---------------------------------------------------------------

String sortFieldLabel(AppLocalizations l10n, OvSortField field) =>
    switch (field) {
      OvSortField.updated => l10n.sortByUpdated,
      OvSortField.name => l10n.sortByName,
      OvSortField.sequence => l10n.sortBySequence,
      OvSortField.relevance => l10n.sortByRelevance,
    };

String sortDirectionLabel(
  AppLocalizations l10n,
  OvSortField field,
  OvSortDirection direction,
) {
  final ascending = direction == OvSortDirection.ascending;
  return switch (field) {
    OvSortField.updated =>
      ascending ? l10n.sortOldestFirst : l10n.sortNewestFirst,
    OvSortField.name =>
      ascending ? l10n.sortNameAscending : l10n.sortNameDescending,
    OvSortField.sequence || OvSortField.relevance =>
      ascending ? l10n.sortAscending : l10n.sortDescending,
  };
}

/// Clear sort control: icon + current field, opens a bottom sheet
/// (never a dropdown). Compact enough for the narrow cover screen;
/// the label truncates instead of pushing neighbours off-screen.
class OvSortButton extends ConsumerWidget {
  const OvSortButton({
    super.key,
    required this.contextKey,
    this.includeRelevance = false,
    this.iconOnly = false,
  });

  final String contextKey;
  final bool includeRelevance;
  final bool iconOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = context.l10n;
    final choice = ref.watch(listSortProvider(contextKey));
    final label =
        '${l10n.sortTitle}: ${sortFieldLabel(l10n, choice.field)} · '
        '${sortDirectionLabel(l10n, choice.field, choice.direction)}';
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          // Flat on the app background (Bùi 2026-12-20): no white
          // shape around the sort/filter icon in Kho or Vault+.
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(OvRadius.full),
          child: InkWell(
            borderRadius: BorderRadius.circular(OvRadius.full),
            onTap: () => showOvSortSheet(
              context,
              ref: ref,
              contextKey: contextKey,
              includeRelevance: includeRelevance,
            ),
            child: Container(
              height: 40,
              padding: EdgeInsets.symmetric(
                horizontal: iconOnly ? 10 : OvSpacing.gutterSm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Symbols.sort, size: 19, color: ov.primary),
                  if (!iconOnly) ...[
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        sortFieldLabel(l10n, choice.field),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: ov.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    Icon(
                      choice.direction == OvSortDirection.ascending
                          ? Symbols.arrow_upward
                          : Symbols.arrow_downward,
                      size: 14,
                      color: ov.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet with field + direction, checked option visible.
/// Switching field keeps the chosen direction; direction labels
/// adapt per field (newest/oldest, A–Z/Z–A, tăng/giảm dần).
Future<void> showOvSortSheet(
  BuildContext context, {
  required WidgetRef ref,
  required String contextKey,
  bool includeRelevance = false,
}) async {
  final ov = context.ov;
  await ovShowModalBottomSheet<void>(
    context: context,
    backgroundColor: ov.surfaceContainerLowest,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(OvRadius.xl)),
    ),
    builder: (sheetContext) {
      final l10n = sheetContext.l10n;
      return Consumer(
        builder: (context, sheetRef, _) {
          final choice = sheetRef.watch(listSortProvider(contextKey));
          void select(OvSortChoice next) =>
              sheetRef.read(listSortProvider(contextKey).notifier).select(next);

          Widget optionRow({
            required String label,
            required bool selected,
            required VoidCallback onTap,
            IconData? icon,
          }) {
            return Material(
              color: selected
                  ? ov.primaryContainer.withValues(alpha: 0.10)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(OvRadius.lg),
              child: InkWell(
                borderRadius: BorderRadius.circular(OvRadius.lg),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterMd,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      if (icon != null) ...[
                        Icon(
                          icon,
                          size: 20,
                          color: selected ? ov.primary : ov.onSurfaceVariant,
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                      ],
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: selected ? ov.primary : ov.onSurface,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                        ),
                      ),
                      if (selected)
                        Icon(Symbols.check, size: 20, color: ov.primary),
                    ],
                  ),
                ),
              ),
            );
          }

          final fields = <OvSortField>[
            if (includeRelevance) OvSortField.relevance,
            OvSortField.updated,
            OvSortField.name,
            OvSortField.sequence,
          ];
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.gutterLg,
                OvSpacing.gutterMd,
                OvSpacing.gutterLg,
                OvSpacing.gutterLg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: ov.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Text(
                    l10n.sortTitle,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: ov.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  for (final field in fields)
                    optionRow(
                      label: sortFieldLabel(l10n, field),
                      selected: choice.field == field,
                      icon: switch (field) {
                        OvSortField.updated => Symbols.schedule,
                        OvSortField.name => Symbols.sort_by_alpha,
                        OvSortField.sequence => Symbols.format_list_numbered,
                        OvSortField.relevance => Symbols.auto_awesome,
                      },
                      onTap: () => select(choice.copyWith(field: field)),
                    ),
                  if (choice.field != OvSortField.relevance) ...[
                    const SizedBox(height: OvSpacing.gutterSm),
                    Text(
                      l10n.sortDirection,
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (final direction in OvSortDirection.values) ...[
                          if (direction != OvSortDirection.values.first)
                            const SizedBox(width: OvSpacing.gutterSm),
                          Expanded(
                            child: optionRow(
                              label: sortDirectionLabel(
                                l10n,
                                choice.field,
                                direction,
                              ),
                              selected: choice.direction == direction,
                              icon: direction == OvSortDirection.ascending
                                  ? Symbols.arrow_upward
                                  : Symbols.arrow_downward,
                              onTap: () =>
                                  select(choice.copyWith(direction: direction)),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
