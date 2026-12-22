import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('credential type parses strictly; legacy stays unknown', () {
    expect(VaultPlusCredentialType.parse('pin'), VaultPlusCredentialType.pin);
    expect(
      VaultPlusCredentialType.parse('passphrase'),
      VaultPlusCredentialType.passphrase,
    );
    expect(
      VaultPlusCredentialType.parse(null),
      VaultPlusCredentialType.unknown,
    );
    expect(
      VaultPlusCredentialType.parse('master'),
      VaultPlusCredentialType.unknown,
    );
    expect(VaultPlusCredentialType.pin.wireName, 'pin');
    expect(VaultPlusCredentialType.passphrase.wireName, 'passphrase');
    expect(VaultPlusCredentialType.unknown.wireName, isNull);
    expect(
      const VaultPlusState().credentialType,
      VaultPlusCredentialType.unknown,
    );
    expect(
      const VaultPlusState()
          .copyWith(credentialType: VaultPlusCredentialType.pin)
          .credentialType,
      VaultPlusCredentialType.pin,
    );
  });

  test(
    'Android setup records passphrase type; wrong shape burns no attempt',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(vaultPlusStateProvider.notifier);
      expect(await notifier.setupPassphrase('Correct-Horse-2026'), isTrue);
      expect(
        container.read(vaultPlusStateProvider).credentialType,
        VaultPlusCredentialType.passphrase,
      );
      notifier.lockSafe();
      final before = container.read(vaultPlusStateProvider).failedAttempts;
      // 6-digit PIN shape against a known passphrase safe: local reject.
      expect(await notifier.unlockWithPassphrase('135790'), isFalse);
      final state = container.read(vaultPlusStateProvider);
      expect(state.lastError, 'wrong_passphrase');
      expect(state.failedAttempts, before);
      // Correct passphrase still unlocks.
      expect(await notifier.unlockWithPassphrase('Correct-Horse-2026'), isTrue);
    },
  );

  test('unlock UI labels follow credential type, never master for PIN', () {
    final screen = File('lib/features/vault_plus/vault_plus_screen.dart')
        .readAsStringSync();
    expect(screen, contains('vaultPlusUnlockWithPin'));
    expect(screen, contains('vaultPlusEnterPinDots'));
    expect(screen, contains('vaultPlusEnterPassphraseDots'));
    expect(screen, contains('vaultPlusEnterPinOrPassphraseDots'));
    expect(screen, isNot(contains('vaultPlusEnterMasterPasswordDots')));
    final repo = File('lib/core/data/vault_repository.dart').readAsStringSync();
    // Master substitution only while type unknown; PIN uses isPassphrase=false.
    expect(repo, contains('VaultPlusCredentialType.pin => false'));
    expect(
      repo,
      contains('state.credentialType == VaultPlusCredentialType.unknown'),
    );
  });
}
