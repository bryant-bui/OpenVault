import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('display-name edit preserves avatar, username and custom fields', () {
    final existing = buildOpenVaultProfileItem(
      id: 'profile-1',
      avatarBase64: 'avatar-data',
      displayName: 'Old Full Name',
      username: 'old-user',
    );
    final withCustom = existing.copyWith(
      customFields: [
        ...existing.customFields,
        const VaultCustomField(name: 'keep_me', value: 'yes'),
      ],
    );

    final next = buildOpenVaultProfileItem(
      existing: withCustom,
      id: withCustom.id,
      avatarBase64: 'stale-avatar',
      displayName: 'Old Name',
      username: 'stale-user',
      onlyFields: const {'displayName'},
    );

    final values = openVaultProfileValues(next);
    expect(values.displayName, 'Old Name');
    expect(values.avatarBase64, 'avatar-data');
    expect(values.username, 'old-user');
    expect(next.fieldValue('keep_me'), 'yes');
    expect(isOpenVaultProfileItem(next), isTrue);
  });

  test('pending local name is not reverted by older synced profile', () async {
    SharedPreferences.setMockInitialValues({
      'ov_server_url': 'https://example.invalid',
      'ov_email': 'person@example.com',
      'ov_authenticated': true,
      'ov_display_name': 'New Name',
      'ov_account_avatar': 'avatar-data',
      'ov_profile_pending_v1': jsonEncode({
        'identity': 'https://example.invalid|person@example.com',
        'queuedAt': '2026-12-21T00:00:00Z',
        'fields': ['displayName'],
      }),
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final auth = container.read(authStateProvider.notifier);
    await auth.prefsReady;

    expect(container.read(authStateProvider).displayName, 'New Name');
    expect(auth.hasPendingProfileSync, isTrue);
    await auth.applySyncedProfile(
      avatarBase64: 'old-avatar',
      displayName: 'Old Full Name',
      username: 'old-user',
    );
    expect(container.read(authStateProvider).displayName, 'New Name');
    expect(container.read(authStateProvider).avatarBase64, 'avatar-data');

    // An older in-flight entry cannot clear a newer pending edit.
    await auth.markProfileSynced('2026-12-20T00:00:00Z');
    expect(auth.hasPendingProfileSync, isTrue);
    await auth.markProfileSynced('2026-12-21T00:00:00Z');
    expect(auth.hasPendingProfileSync, isFalse);
  });

  test('display-name save survives restart reload as pending sync', () async {
    SharedPreferences.setMockInitialValues({
      'ov_server_url': 'https://example.invalid',
      'ov_email': 'person@example.com',
      'ov_authenticated': true,
      'ov_display_name': 'Old Full Name',
      'ov_account_avatar': 'avatar-data',
    });
    final first = ProviderContainer();
    final firstAuth = first.read(authStateProvider.notifier);
    await firstAuth.prefsReady;
    await firstAuth.setDisplayName('Old Name');
    expect(first.read(authStateProvider).displayName, 'Old Name');
    expect(firstAuth.hasPendingProfileSync, isTrue);
    first.dispose();

    final restarted = ProviderContainer();
    addTearDown(restarted.dispose);
    final restartedAuth = restarted.read(authStateProvider.notifier);
    await restartedAuth.prefsReady;
    expect(restarted.read(authStateProvider).displayName, 'Old Name');
    expect(restarted.read(authStateProvider).avatarBase64, 'avatar-data');
    expect(restartedAuth.hasPendingProfileSync, isTrue);
    await restartedAuth.applySyncedProfile(
      avatarBase64: 'old-avatar',
      displayName: 'Old Full Name',
    );
    expect(restarted.read(authStateProvider).displayName, 'Old Name');
  });
}
