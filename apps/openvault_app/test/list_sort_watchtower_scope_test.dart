import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:openvault_app/core/widgets/list_sort.dart';

VaultItem _login(
  String id,
  String name, {
  String? password,
  String? creationDate,
  String? revisionDate,
  String? folderId,
}) => VaultItem(
  id: id,
  kind: VaultItemKind.login,
  name: name,
  password: password,
  creationDate: creationDate,
  revisionDate: revisionDate,
  folderId: folderId,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('list sorting', () {
    test('Vietnamese names fold diacritics and numbers sort naturally', () {
      final items = [
        _login('1', 'Mục 10'),
        _login('2', 'Đà Nẵng'),
        _login('3', 'Mục 2'),
        _login('4', 'An'),
        _login('5', 'Ăn'),
      ];
      final sorted = sortVaultItems(
        items,
        const OvSortChoice(OvSortField.name, OvSortDirection.ascending),
      );
      expect(sorted.map((e) => e.name), [
        'An',
        'Ăn',
        'Đà Nẵng',
        'Mục 2',
        'Mục 10',
      ]);
      // Input order is never mutated.
      expect(items.first.name, 'Mục 10');
    });

    test('updated and sequence use stored dates with id tie-break', () {
      final items = [
        _login(
          'b',
          'B',
          creationDate: '2026-01-01T00:00:00Z',
          revisionDate: '2026-03-01T00:00:00Z',
        ),
        _login(
          'a',
          'A',
          creationDate: '2026-01-01T00:00:00Z',
          revisionDate: '2026-02-01T00:00:00Z',
        ),
        _login(
          'c',
          'C',
          creationDate: '2025-12-01T00:00:00Z',
          revisionDate: '2026-04-01T00:00:00Z',
        ),
      ];
      final newest = sortVaultItems(items, OvSortChoice.defaultChoice);
      expect(newest.map((e) => e.id), ['c', 'b', 'a']);
      final sequence = sortVaultItems(
        items,
        const OvSortChoice(OvSortField.sequence, OvSortDirection.ascending),
      );
      // No stored ordinal: creation date, then id.
      expect(sequence.map((e) => e.id), ['c', 'a', 'b']);
    });

    test('Vault+ documents sort by title and creation date', () {
      SafeDocumentItem doc(String id, String title, String createdAt) =>
          SafeDocumentItem(
            id: id,
            title: title,
            mimeType: 'application/pdf',
            byteLength: 1,
            createdAt: createdAt,
          );
      final docs = [
        doc('2', 'Ủy quyền', '2026-02-01'),
        doc('1', 'Căn cước', '2026-01-01'),
      ];
      expect(
        sortSafeDocuments(
          docs,
          const OvSortChoice(OvSortField.name, OvSortDirection.ascending),
        ).map((e) => e.id),
        ['1', '2'],
      );
      expect(
        sortSafeDocuments(docs, OvSortChoice.defaultChoice).map((e) => e.id),
        ['2', '1'],
      );
    });

    test('choice encodes and decodes; junk decodes to null', () {
      const choice = OvSortChoice(OvSortField.name, OvSortDirection.ascending);
      expect(OvSortChoice.decode(choice.encode()), choice);
      expect(
        OvSortChoice.decode('relevance:descending'),
        OvSortChoice.searchDefault,
      );
      expect(OvSortChoice.decode('junk'), isNull);
      expect(OvSortChoice.decode(null), isNull);
    });
  });

  group('Watchtower scope', () {
    test('reused password across folders counts in each scope', () {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final vault = container.read(vaultStateProvider.notifier);
      vault.upsertItem(
        _login(
          'work-1',
          'Work',
          password: 'Shared-Strong-Password-2026!',
          folderId: 'work',
          creationDate: '2026-01-01T00:00:00Z',
        ),
      );
      vault.upsertItem(
        _login(
          'personal-1',
          'Personal',
          password: 'Shared-Strong-Password-2026!',
          folderId: 'personal',
          creationDate: '2026-01-01T00:00:00Z',
        ),
      );
      final work = vault.computeWatchtower(onlyItemIds: {'work-1'});
      final personal = vault.computeWatchtower(onlyItemIds: {'personal-1'});
      expect(work.totalLogins, 1);
      expect(work.reusedCount, 1);
      expect(personal.totalLogins, 1);
      expect(personal.reusedCount, 1);
    });

    test('scoped backfill ignores logins from other folders', () {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final vault = container.read(vaultStateProvider.notifier);
      vault.upsertItem(
        _login(
          'work-1',
          'Work',
          password: 'Unique-Strong-Password-2026!',
          folderId: 'work',
          creationDate: '2025-01-01T00:00:00Z',
        ),
      );
      vault.upsertItem(
        _login(
          'personal-1',
          'Personal',
          password: 'weak',
          folderId: 'personal',
          creationDate: '2025-01-01T00:00:00Z',
        ),
      );
      final cutoff = DateTime.utc(2026, 6, 1);
      final work = vault
          .watchtowerBackfillSummaries([cutoff], onlyItemIds: {'work-1'})
          .single;
      final all = vault.watchtowerBackfillSummaries([cutoff]).single;
      expect(work.totalLogins, 1);
      expect(work.weakCount, 0);
      expect(all.totalLogins, 2);
      expect(all.weakCount, 1);
      // Cache must not leak the scoped series into the global one.
      final workAgain = vault
          .watchtowerBackfillSummaries([cutoff], onlyItemIds: {'work-1'})
          .single;
      expect(workAgain.totalLogins, 1);
    });

    test(
      'monthly history is stored per scope and v1 migrates to overview',
      () async {
        SharedPreferences.setMockInitialValues({
          'ov_watchtower_monthly_history_v1': jsonEncode([
            {
              'year': 2026,
              'month': 11,
              'score': 80,
              'issues': 3,
              'logins': 10,
              'recordedAt': DateTime(2026, 11, 15).millisecondsSinceEpoch,
            },
          ]),
        });
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final vault = container.read(vaultStateProvider.notifier);
        final overview = await vault.loadWatchtowerMonthlyHistory();
        expect(overview.single.score, 80);
        // Migrated global history must not seed a folder scope.
        expect(vault.watchtowerMonthlyHistoryFor('work'), isEmpty);

        await vault.recordWatchtowerMonthlySnapshot(
          const WatchtowerSummary(
            score: 200,
            totalLogins: 2,
            weakCount: 0,
            reusedCount: 0,
            breachedCount: 0,
            missingTotpCount: 0,
            missingPasskeyCount: 0,
            findings: [],
          ),
          now: DateTime(2026, 12, 20),
          scopeKey: 'work',
        );
        expect(vault.watchtowerMonthlyHistoryFor('work').single.score, 200);
        expect(vault.watchtowerMonthlyHistoryFor('work').single.totalIssues, 0);
        expect(vault.watchtowerMonthlyHistoryFor('personal'), isEmpty);
        expect(vault.watchtowerMonthlyHistory.single.score, 80);
      },
    );
  });
}
