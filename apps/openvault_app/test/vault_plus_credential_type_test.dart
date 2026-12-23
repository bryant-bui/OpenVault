import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('legacy credential type parses strictly; unknown stays unknown', () {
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
      const VaultPlusState().credentialType,
      VaultPlusCredentialType.unknown,
    );
    expect(const VaultPlusState().hasMasterWrapper, isFalse);
    expect(const VaultPlusState().hasPinWrapper, isFalse);
    expect(
      const VaultPlusState(isConfigured: true).needsMasterMigration,
      isTrue,
    );
    expect(
      const VaultPlusState(
        isConfigured: true,
        hasMasterWrapper: true,
      ).needsMasterMigration,
      isFalse,
    );
  });

  test(
    'Android setup creates master wrapper; PIN entry never unlocks or burns',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(vaultPlusStateProvider.notifier);
      expect(
        await notifier.setupWithMasterPassword('Correct-Horse-2026'),
        isTrue,
      );
      final setupState = container.read(vaultPlusStateProvider);
      expect(setupState.hasMasterWrapper, isTrue);
      expect(setupState.hasPinWrapper, isFalse);
      expect(setupState.needsMasterMigration, isFalse);
      notifier.lockSafe();
      final before = container.read(vaultPlusStateProvider).failedAttempts;
      // A 6-digit PIN is rejected locally on Android, no attempt burned.
      expect(await notifier.unlockWithMasterPassword('135790'), isFalse);
      var state = container.read(vaultPlusStateProvider);
      expect(state.lastError, 'wrong_master_password');
      expect(state.failedAttempts, before);
      expect(state.isUnlocked, isFalse);
      // Master password unlocks.
      expect(
        await notifier.unlockWithMasterPassword('Correct-Horse-2026'),
        isTrue,
      );
      state = container.read(vaultPlusStateProvider);
      expect(state.isUnlocked, isTrue);
    },
  );

  test(
    'Android UI never shows PIN entry/labels; master + fingerprint only',
    () {
      final screen = File('lib/features/vault_plus/vault_plus_screen.dart')
          .readAsStringSync();
      expect(screen, contains('vaultPlusEnterMasterPasswordDots'));
      expect(screen, contains('unlockWithMasterPassword'));
      expect(screen, contains('setupWithMasterPassword'));
      expect(screen, isNot(contains('vaultPlusUnlockWithPin')));
      expect(screen, isNot(contains('vaultPlusEnterPinDots')));
      expect(screen, isNot(contains('vaultPlusForgotPin')));
      expect(screen, isNot(contains('TextInputType.number')));
      final subscreens = File(
        'lib/features/vault_plus/vault_plus_subscreens.dart',
      ).readAsStringSync();
      expect(subscreens, isNot(contains('vaultPlusCurrentPin')));
      expect(subscreens, isNot(contains('vaultPlusChangeToPassphrase')));
      expect(subscreens, contains('enableMasterWrapper'));
      final repo = File('lib/core/data/vault_repository.dart')
          .readAsStringSync();
      expect(repo, contains('vault_plus_master_migration_required'));
      expect(repo, contains("wrapper: useMasterWrapper ? 'master' : null"));
      // Missing master wrapper: no doomed password field, one clear
      // Extension-PIN guidance, no duplicate migration error.
      expect(screen, contains('needsMasterMigration'));
      expect(screen, contains('!needsMasterMigration &&'));
      expect(screen, contains('Extension bằng mã PIN một lần'));
      expect(screen, contains('showPassword || needsMasterMigration'));
      // Wrapper migration re-wraps the same Safe key: fingerprint
      // blob survives; a missing blob clears the ready flag.
      expect(repo, contains('_disableMissingBiometricBlob'));
      expect(repo, isNot(contains('biometric blob is dropped fail-closed')));
    },
  );
}
