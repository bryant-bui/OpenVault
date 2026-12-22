import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/crypto/rust_crypto_bridge.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/rust_library_path.dart';

/// Regression (Bùi, 2026-12-23): on a fresh install the fingerprint
/// and notification toggles showed ON without the Android system
/// prompt/permission, and fingerprint stayed active after
/// sign-out/sign-in. Enrollment must be proved, defaults OFF, and
/// sign-out must revoke.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var fingerprintOk = true;
  var notificationsAllowed = false;
  var notificationRequestResult = 'denied';
  var secureStorage = <String, String>{};

  setUp(() {
    fingerprintOk = true;
    notificationsAllowed = false;
    notificationRequestResult = 'denied';
    secureStorage = <String, String>{};
    SharedPreferences.setMockInitialValues({});
    debugSetBiometricStorageWarmForTest(false);
    final supportDir = Directory.systemTemp.createTempSync('ov_perm_');
    addTearDown(() {
      try {
        supportDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => supportDir.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = (call.arguments as Map).cast<String, Object?>();
        final key = args['key']?.toString() ?? '';
        switch (call.method) {
          case 'read':
            return secureStorage[key];
          case 'write':
            secureStorage[key] = args['value']?.toString() ?? '';
            return null;
          case 'delete':
            secureStorage.remove(key);
            return null;
          case 'deleteAll':
            secureStorage.clear();
            return null;
          case 'containsKey':
            return secureStorage.containsKey(key);
          case 'readAll':
            return secureStorage;
          default:
            return null;
        }
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('io.openvault.app/native'),
      (call) async {
        switch (call.method) {
          case 'authenticateFingerprint':
            return fingerprintOk;
          case 'areNotificationsEnabled':
            return notificationsAllowed;
          case 'requestNotificationPermission':
            if (notificationRequestResult == 'granted') {
              notificationsAllowed = true;
            }
            return notificationRequestResult;
          default:
            return null;
        }
      },
    );
  });

  setUpAll(() {
    RustCryptoBridge.instance = RustCryptoBridge(
      explicitLibraryPath: resolveRustCoreLibraryPath(),
    );
  });

  Future<ProviderContainer> signedInContainer() async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ok = await container
        .read(authStateProvider.notifier)
        .signIn(
          serverUrl: 'local',
          email: 'perm.user@openvault.org',
          masterPassword: 'PermMaster!2026',
        );
    expect(ok, isTrue);
    return container;
  }

  test('fresh install defaults: fingerprint and notifications OFF', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(authStateProvider).biometricEnabled, isFalse);
    expect(
      container.read(vaultPlusStateProvider).biometricFetchEnabled,
      isFalse,
    );
    final settings = container.read(appSettingsProvider);
    expect(settings.notificationsEnabled, isFalse);
    expect(settings.clipboardBannerEnabled, isFalse);
    // Let the async prefs loads settle; defaults must not flip ON.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(authStateProvider).biometricEnabled, isFalse);
    expect(
      container.read(vaultPlusStateProvider).biometricFetchEnabled,
      isFalse,
    );
    expect(container.read(appSettingsProvider).notificationsEnabled, isFalse);
  });

  test('legacy enabled flags without enrollment migrate OFF', () async {
    SharedPreferences.setMockInitialValues({
      'ov_biometric_enabled': true,
      'ov_vault_plus_biometric_enabled': true,
      'ov_notif_enabled': true,
      'ov_clip_banner': true,
    });
    notificationsAllowed = false;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(authStateProvider);
    container.read(vaultPlusStateProvider);
    container.read(appSettingsProvider);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(container.read(authStateProvider).biometricEnabled, isFalse);
    expect(
      container.read(vaultPlusStateProvider).biometricFetchEnabled,
      isFalse,
    );
    expect(container.read(appSettingsProvider).notificationsEnabled, isFalse);
    expect(container.read(appSettingsProvider).clipboardBannerEnabled, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ov_biometric_enabled'), isFalse);
    expect(prefs.getBool('ov_vault_plus_biometric_enabled'), isFalse);
    expect(prefs.getBool('ov_notif_enabled'), isFalse);
  });

  test('main fingerprint: denied prompt stays OFF, granted enrolls, '
      'sign-out revokes until re-enabled', () async {
    final container = await signedInContainer();
    final auth = container.read(authStateProvider.notifier);

    // Warm cipher: enrollment must show the explicit prompt.
    debugSetBiometricStorageWarmForTest(true);
    fingerprintOk = false;
    expect(await auth.setBiometricEnabled(true), isFalse);
    expect(container.read(authStateProvider).biometricEnabled, isFalse);
    expect(secureStorage.containsKey('ov_biometric_unlock_v1'), isFalse);

    fingerprintOk = true;
    expect(await auth.setBiometricEnabled(true), isTrue);
    expect(container.read(authStateProvider).biometricEnabled, isTrue);
    expect(secureStorage.containsKey('ov_biometric_unlock_v1'), isTrue);
    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ov_biometric_enabled'), isTrue);
    expect(prefs.getBool('ov_biometric_enrolled_v2'), isTrue);

    await auth.signOut();
    expect(container.read(authStateProvider).biometricEnabled, isFalse);
    expect(secureStorage.containsKey('ov_biometric_unlock_v1'), isFalse);
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ov_biometric_enabled'), isFalse);
    expect(prefs.getBool('ov_biometric_enrolled_v2'), isNull);

    // Signing back in with the master password must not revive it.
    final ok = await auth.signIn(
      serverUrl: 'local',
      email: 'perm.user@openvault.org',
      masterPassword: 'PermMaster!2026',
    );
    expect(ok, isTrue);
    expect(container.read(authStateProvider).biometricEnabled, isFalse);
    auth.lockVault();
    expect(await auth.unlockWithBiometrics(), isFalse);
    expect(container.read(authStateProvider).isUnlocked, isFalse);
  });

  test('main fingerprint cannot enroll without a master session', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final auth = container.read(authStateProvider.notifier);
    expect(await auth.setBiometricEnabled(true), isFalse);
    expect(container.read(authStateProvider).biometricEnabled, isFalse);
  });

  test('Vault+ fingerprint: setup defaults OFF, denied stays OFF, '
      'granted enrolls, clearAll (sign-out) revokes', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final vp = container.read(vaultPlusStateProvider.notifier);
    expect(await vp.setupPassphrase('VaultPlus-Pass-2026'), isTrue);
    expect(
      container.read(vaultPlusStateProvider).biometricFetchEnabled,
      isFalse,
    );

    debugSetBiometricStorageWarmForTest(true);
    fingerprintOk = false;
    await vp.updateSettings(biometricFetchEnabled: true);
    expect(
      container.read(vaultPlusStateProvider).biometricFetchEnabled,
      isFalse,
    );
    expect(secureStorage.containsKey('ov_vault_plus_biometric_v1'), isFalse);

    fingerprintOk = true;
    await vp.updateSettings(biometricFetchEnabled: true);
    expect(
      container.read(vaultPlusStateProvider).biometricFetchEnabled,
      isTrue,
    );
    expect(secureStorage.containsKey('ov_vault_plus_biometric_v1'), isTrue);
    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ov_vault_plus_biometric_enabled'), isTrue);
    expect(prefs.getBool('ov_vault_plus_biometric_enrolled_v2'), isTrue);

    vp.clearAll();
    expect(
      container.read(vaultPlusStateProvider).biometricFetchEnabled,
      isFalse,
    );
    expect(secureStorage.containsKey('ov_vault_plus_biometric_v1'), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ov_vault_plus_biometric_enabled'), isFalse);
    expect(prefs.getBool('ov_vault_plus_biometric_enrolled_v2'), isNull);
  });

  test('Vault+ setup opt-in with denied prompt creates safe OFF', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final vp = container.read(vaultPlusStateProvider.notifier);
    debugSetBiometricStorageWarmForTest(true);
    fingerprintOk = false;
    expect(
      await vp.setupPassphrase('VaultPlus-Pass-2026', biometricEnabled: true),
      isTrue,
    );
    expect(container.read(vaultPlusStateProvider).isConfigured, isTrue);
    expect(
      container.read(vaultPlusStateProvider).biometricFetchEnabled,
      isFalse,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ov_vault_plus_biometric_enabled'), isFalse);
  });

  test('notifications: denial stays OFF, grant turns ON, off is off', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final settings = container.read(appSettingsProvider.notifier);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    notificationRequestResult = 'denied';
    expect(await settings.setNotificationsEnabled(true), 'denied');
    expect(container.read(appSettingsProvider).notificationsEnabled, isFalse);
    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ov_notif_enabled'), isFalse);

    notificationRequestResult = 'permanentlyDenied';
    expect(await settings.setNotificationsEnabled(true), 'permanentlyDenied');
    expect(container.read(appSettingsProvider).notificationsEnabled, isFalse);

    notificationRequestResult = 'granted';
    expect(await settings.setNotificationsEnabled(true), 'granted');
    expect(container.read(appSettingsProvider).notificationsEnabled, isTrue);
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ov_notif_enabled'), isTrue);

    expect(await settings.setNotificationsEnabled(false), 'off');
    expect(container.read(appSettingsProvider).notificationsEnabled, isFalse);
  });
}
