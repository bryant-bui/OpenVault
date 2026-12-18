import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../crypto/rust_crypto_bridge.dart';
import '../platform/native_android_bridge.dart';
import '../widgets/ov_animations.dart';
import 'api_client.dart';
import 'cipher_codec.dart';
import 'vault_item_models.dart';

/// Supported launcher icons matching 3 `activity-alias` entries on Android.
enum OpenVaultAppIcon {
  classicRoyal('classic_royal', 'OpenVault Royal', 'OpenVault Royal'),
  stealthMonochrome('stealth_mono', 'Ẩn danh Tối giản', 'Stealth Mono'),
  auroraGlass('aurora_glass', 'Aurora Liquid', 'Aurora Liquid');

  const OpenVaultAppIcon(this.id, this.labelVi, this.labelEn);
  final String id;
  final String labelVi;
  final String labelEn;
}

class AuthState {
  const AuthState({
    this.serverUrl = '',
    this.email = '',
    this.username = '',
    this.displayName = '',
    this.avatarBase64,
    this.isAuthenticated = false,
    this.isUnlocked = false,
    this.biometricEnabled = false,
    this.onboardingCompleted = false,
    this.mobileTourSeen = false,
    this.vaultPlusTourSeen = false,
    this.appIcon = OpenVaultAppIcon.classicRoyal,
    this.autoLockMinutes = 5,
    this.recoveryKitCode,
    this.lastError,
    this.isBusy = false,
  });

  final String serverUrl;
  final String email;

  /// Account username chosen at registration (stored locally; the
  /// Bitwarden-compatible server identity itself is the email).
  /// Empty for accounts created before this was stored — the Account
  /// screen lets the user fill in their real username, never a
  /// fabricated one derived from the email.
  final String username;
  final String displayName;
  final String? avatarBase64;
  final bool isAuthenticated;
  final bool isUnlocked;
  final bool biometricEnabled;
  final bool onboardingCompleted;
  final bool mobileTourSeen;
  final bool vaultPlusTourSeen;
  final OpenVaultAppIcon appIcon;
  final int autoLockMinutes;
  final String? recoveryKitCode;
  final String? lastError;
  final bool isBusy;

  AuthState copyWith({
    String? serverUrl,
    String? email,
    String? username,
    String? displayName,
    String? avatarBase64,
    bool clearAvatar = false,
    bool? isAuthenticated,
    bool? isUnlocked,
    bool? biometricEnabled,
    bool? onboardingCompleted,
    bool? mobileTourSeen,
    bool? vaultPlusTourSeen,
    OpenVaultAppIcon? appIcon,
    int? autoLockMinutes,
    String? recoveryKitCode,
    bool clearRecoveryKit = false,
    String? lastError,
    bool clearError = false,
    bool? isBusy,
  }) {
    return AuthState(
      serverUrl: serverUrl ?? this.serverUrl,
      email: email ?? this.email,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      avatarBase64: clearAvatar ? null : (avatarBase64 ?? this.avatarBase64),
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      mobileTourSeen: mobileTourSeen ?? this.mobileTourSeen,
      vaultPlusTourSeen: vaultPlusTourSeen ?? this.vaultPlusTourSeen,
      appIcon: appIcon ?? this.appIcon,
      autoLockMinutes: autoLockMinutes ?? this.autoLockMinutes,
      recoveryKitCode: clearRecoveryKit
          ? null
          : (recoveryKitCode ?? this.recoveryKitCode),
      lastError: clearError ? null : (lastError ?? this.lastError),
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  // Strictly in-RAM symmetric keys; wiped immediately on lock/logout.
  String? _userKeyB64;
  // RAM-only copy kept across lock so biometric unlock can restore the
  // real vault key (same pattern as Vault+ safe key). Never persisted;
  // cleared on sign-out or when biometrics are disabled. After a process
  // restart it is gone and biometric unlock fails closed to password.
  String? _biometricCachedUserKeyB64;
  // Persistent biometric unlock (Bitwarden-style): the user key + refresh
  // token live only inside Android Keystore AES-GCM storage bound to a
  // strong biometric. Reading it shows the system prompt; the plaintext
  // never touches SharedPreferences or disk outside the Keystore cipher.
  static const _biometricStorage = FlutterSecureStorage(
    aOptions: AndroidOptions.biometric(
      enforceBiometrics: true,
      biometricType: AndroidBiometricType.strongBiometricOnly,
      biometricPromptTitle: 'Mở khóa OpenVault',
      biometricPromptSubtitle: 'Quét vân tay để mở kho',
    ),
  );
  static const _biometricBlobKey = 'ov_biometric_unlock_v1';

  Future<void> _persistBiometricBlob() async {
    if (!state.biometricEnabled || _userKeyB64 == null) return;
    try {
      await _biometricStorage.write(
        key: _biometricBlobKey,
        value: jsonEncode({
          'userKeyB64': _userKeyB64,
          'protectedUserKey': _protectedUserKey,
          'accessToken': api.accessToken,
          'refreshToken': api.refreshToken,
          'email': state.email,
          'serverUrl': state.serverUrl,
        }),
      );
    } catch (_) {
      // Device without strong biometric: fail closed, password still works.
    }
  }

  Future<void> _deleteBiometricBlob() async {
    try {
      await _biometricStorage.delete(key: _biometricBlobKey);
    } catch (_) {}
  }

  String? _protectedUserKey;
  String? _localMasterVerifier;
  String? _localKdfSalt;
  int _localKdf = 1;
  int _localKdfIterations = 3;
  int? _localKdfMemory = 64;
  int? _localKdfParallelism = 4;
  OpenVaultApiClient? _api;
  Future<void>? _loadPrefsFuture;

  @override
  AuthState build() {
    _loadPrefsFuture = _loadPrefs();
    return AuthState(serverUrl: kDefaultServerUrl);
  }

  OpenVaultApiClient get api => _api ??= OpenVaultApiClient(
    baseUrl: state.serverUrl,
    httpClient: ref.read(httpClientProvider),
  );
  String? get userKeyB64 => _userKeyB64;
  Future<void> get prefsReady => _loadPrefsFuture ?? Future<void>.value();
  bool get isRemoteAuthenticated =>
      isRemoteServerUrl(state.serverUrl) &&
      state.isAuthenticated &&
      api.accessToken != null &&
      api.accessToken!.isNotEmpty &&
      _userKeyB64 != null;

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final iconId = prefs.getString('ov_app_icon');
      final appIcon = OpenVaultAppIcon.values.firstWhere(
        (v) => v.id == iconId,
        orElse: () => OpenVaultAppIcon.classicRoyal,
      );
      final loadedUrl = prefs.getString('ov_server_url') ?? state.serverUrl;
      final loadedEmail = (prefs.getString('ov_email') ?? state.email).trim();
      final rawAuth = prefs.getBool('ov_authenticated') ?? false;
      final validAuth = rawAuth && loadedEmail.isNotEmpty;
      if (rawAuth && !validAuth) {
        await prefs.setBool('ov_authenticated', false);
      }
      state = state.copyWith(
        serverUrl: loadedUrl,
        email: loadedEmail,
        username: prefs.getString('ov_username') ?? state.username,
        displayName: prefs.getString('ov_display_name') ?? state.displayName,
        avatarBase64: prefs.getString('ov_account_avatar'),
        isAuthenticated: validAuth,
        isUnlocked: false,
        onboardingCompleted: prefs.getBool('ov_onboarding_done') ?? false,
        mobileTourSeen: prefs.getBool('ov_mobile_tour_seen') ?? false,
        vaultPlusTourSeen: prefs.getBool('ov_vp_tour_seen') ?? false,
        biometricEnabled: prefs.getBool('ov_biometric_enabled') ?? false,
        autoLockMinutes: prefs.getInt('ov_autolock_minutes') ?? 5,
        appIcon: appIcon,
      );
      _api?.setServerUrl(loadedUrl);
    } catch (_) {
      // Safe fallback under unit tests without SharedPreferences channel mock.
    }
  }

  Future<void> _savePref(
    Future<void> Function(SharedPreferences prefs) fn,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await fn(prefs);
    } catch (_) {}
  }

  /// Applies avatar/display name synced E2EE via the legacy internal
  /// profile cipher (`__openvault_profile__`).
  Future<void> applySyncedProfile({
    String? avatarBase64,
    String? displayName,
    String? username,
  }) async {
    final avatar = avatarBase64?.trim();
    state = state.copyWith(
      avatarBase64: (avatar != null && avatar.isNotEmpty) ? avatar : null,
      clearAvatar: avatar == null || avatar.isEmpty,
      displayName: (displayName != null && displayName.trim().isNotEmpty)
          ? displayName.trim()
          : state.displayName,
      username: (username != null && username.trim().isNotEmpty)
          ? username.trim()
          : state.username,
    );
    await _savePref((p) async {
      if (avatar != null && avatar.isNotEmpty) {
        await p.setString('ov_account_avatar', avatar);
      } else {
        await p.remove('ov_account_avatar');
      }
      if (displayName != null && displayName.trim().isNotEmpty) {
        await p.setString('ov_display_name', displayName.trim());
      }
      if (username != null && username.trim().isNotEmpty) {
        await p.setString('ov_username', username.trim());
      }
    });
  }

  Future<void> completeOnboarding() async {
    state = state.copyWith(onboardingCompleted: true);
    await _savePref((p) => p.setBool('ov_onboarding_done', true));
  }

  Future<void> markMobileTourSeen([bool seen = true]) async {
    state = state.copyWith(mobileTourSeen: seen);
    await _savePref((p) => p.setBool('ov_mobile_tour_seen', seen));
  }

  Future<void> markVaultPlusTourSeen([bool seen = true]) async {
    state = state.copyWith(vaultPlusTourSeen: seen);
    await _savePref((p) => p.setBool('ov_vp_tour_seen', seen));
  }

  void _cacheBiometricKey() {
    if (state.biometricEnabled && _userKeyB64 != null) {
      _biometricCachedUserKeyB64 = _userKeyB64;
      unawaited(_persistBiometricBlob());
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    state = state.copyWith(biometricEnabled: enabled);
    if (enabled) {
      _cacheBiometricKey();
    } else {
      _biometricCachedUserKeyB64 = null;
      await _deleteBiometricBlob();
    }
    await _savePref((p) => p.setBool('ov_biometric_enabled', enabled));
  }

  Future<void> setAppIcon(OpenVaultAppIcon icon) async {
    state = state.copyWith(appIcon: icon);
    await _savePref((p) => p.setString('ov_app_icon', icon.id));
    await NativeAndroidBridge.setAppIcon(icon.id);
  }

  Future<void> setAutoLockMinutes(int minutes) async {
    state = state.copyWith(autoLockMinutes: minutes);
    await _savePref((p) => p.setInt('ov_autolock_minutes', minutes));
  }

  Future<void> setServerUrl(String url) async {
    api.setServerUrl(url);
    state = state.copyWith(serverUrl: url.trim());
    await _savePref((p) => p.setString('ov_server_url', url.trim()));
  }

  Future<String> _deriveVerifierAsync({
    required String password,
    required String email,
    required int kdf,
    required int kdfIterations,
    int? kdfMemory,
    int? kdfParallelism,
    String? saltB64,
  }) async {
    final bridge = RustCryptoBridge.instance;
    final masterKeyB64 = await bridge.deriveMasterKeyB64Async(
      password: password,
      email: email.trim().toLowerCase(),
      kdf: kdf,
      kdfIterations: kdfIterations,
      kdfMemory: kdfMemory,
      kdfParallelism: kdfParallelism,
      saltB64: saltB64,
    );
    return bridge.deriveMasterPasswordHashAsync(
      masterKeyB64: masterKeyB64,
      password: password,
    );
  }

  /// Registers against the configured backend (or local sandbox when `'local'`)
  /// and generates Unified Recovery Key (`OVRK-...`).
  Future<bool> registerAccount({
    required String serverUrl,
    required String email,
    required String masterPassword,
    String? displayName,
    String? username,
    String? passwordHint,
  }) async {
    if (email.trim().isEmpty || masterPassword.length < 8) {
      state = state.copyWith(lastError: 'Invalid email or password (<8 chars)');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      final remote = isRemoteServerUrl(serverUrl);
      if (remote && !isAllowedRemoteServerUrl(serverUrl)) {
        state = state.copyWith(
          isBusy: false,
          lastError: 'HTTPS is required for remote servers',
        );
        return false;
      }
      final userKey = bridge.generateUserSymmetricKeyB64();
      String? kdfSalt;
      if (remote) {
        final rng = Random.secure();
        kdfSalt = base64Encode(List<int>.generate(16, (_) => rng.nextInt(256)));
      }
      final masterKeyB64 = await bridge.deriveMasterKeyB64Async(
        password: masterPassword,
        email: email.trim().toLowerCase(),
        kdf: 1,
        kdfIterations: 3,
        kdfMemory: 64,
        kdfParallelism: 4,
        saltB64: kdfSalt,
      );
      final masterHash = await bridge.deriveMasterPasswordHashAsync(
        masterKeyB64: masterKeyB64,
        password: masterPassword,
      );

      final recRes = bridge.call('generate_recovery_key');
      final formattedKey = recRes['formatted']?.toString().trim() ?? '';
      if (formattedKey.isEmpty) {
        throw StateError('Failed to generate recovery key');
      }

      String? protectedKey;
      if (remote) {
        api.setServerUrl(serverUrl);
        final stretched = bridge.stretchMasterKeyB64(masterKeyB64);
        protectedKey = bridge.protectSymmetricKey(userKey, stretched);
        await api.register(
          email: email.trim(),
          masterPasswordHash: masterHash,
          protectedUserKey: protectedKey,
          kdf: 1,
          kdfIterations: 3,
          kdfMemory: 64,
          kdfParallelism: 4,
          kdfSalt: kdfSalt,
          name: displayName?.trim(),
          masterPasswordHint: passwordHint?.trim(),
        );
        await api.login(email: email.trim(), masterPasswordHash: masterHash);
        try {
          final kit = await _wrapRecoveryKitForUserKey(
            userKey: userKey,
            formattedKey: formattedKey,
          );
          await api.setRecoveryKit(
            masterPasswordHash: masterHash,
            recoveryEncryptedKey: kit.recoveryEncryptedKey,
            recoverySalt: kit.recoverySalt,
            recoveryKdfIterations: 200000,
            recoveryVerifier: kit.recoveryVerifier,
          );
        } catch (_) {
          api.setAccessToken(null);
          api.setRefreshToken(null);
          rethrow;
        }
      }

      _userKeyB64 = userKey;
      _protectedUserKey = protectedKey;
      _localMasterVerifier = masterHash;
      _localKdfSalt = kdfSalt;
      _localKdf = 1;
      _localKdfIterations = 3;
      _localKdfMemory = 64;
      _localKdfParallelism = 4;

      state = state.copyWith(
        serverUrl: serverUrl.trim(),
        email: email.trim(),
        username: username?.trim() ?? state.username,
        displayName: displayName?.trim() ?? state.displayName,
        isAuthenticated: true,
        isUnlocked: true,
        onboardingCompleted: true,
        recoveryKitCode: formattedKey,
        isBusy: false,
      );
      await _savePref((p) async {
        await p.setString('ov_server_url', serverUrl.trim());
        await p.setString('ov_email', email.trim());
        if (username != null && username.trim().isNotEmpty) {
          await p.setString('ov_username', username.trim());
        }
        if (displayName != null && displayName.trim().isNotEmpty) {
          await p.setString('ov_display_name', displayName.trim());
        }
        if (passwordHint != null && passwordHint.trim().isNotEmpty) {
          await p.setString('ov_password_hint', passwordHint.trim());
        }
        await p.setBool('ov_authenticated', true);
        await p.setBool('ov_onboarding_done', true);
      });
      ref.read(vaultStateProvider.notifier).clearDemoItemsIfPresent();
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, lastError: e.toString());
      return false;
    }
  }

  Future<bool> signIn({
    required String serverUrl,
    required String email,
    required String masterPassword,
  }) async {
    if (email.trim().isEmpty || masterPassword.isEmpty) {
      state = state.copyWith(lastError: 'Email and master password required');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      final remote = isRemoteServerUrl(serverUrl);
      if (remote && !isAllowedRemoteServerUrl(serverUrl)) {
        state = state.copyWith(
          isBusy: false,
          lastError: 'HTTPS is required for remote servers',
        );
        return false;
      }
      var kdf = 0;
      var kdfIterations = 600000;
      int? kdfMemory;
      int? kdfParallelism;
      String? kdfSalt;

      if (remote) {
        api.setServerUrl(serverUrl);
        final pre = await api.prelogin(email.trim());
        kdf = pre.kdf;
        kdfIterations = pre.kdfIterations;
        kdfMemory = pre.kdfMemory;
        kdfParallelism = pre.kdfParallelism;
        kdfSalt = pre.kdfSalt;
      }

      final masterKeyB64 = await bridge.deriveMasterKeyB64Async(
        password: masterPassword,
        email: email.trim().toLowerCase(),
        kdf: kdf,
        kdfIterations: kdfIterations,
        kdfMemory: kdfMemory,
        kdfParallelism: kdfParallelism,
        saltB64: kdfSalt,
      );
      final hash = await bridge.deriveMasterPasswordHashAsync(
        masterKeyB64: masterKeyB64,
        password: masterPassword,
      );

      if (remote) {
        final tokenRes = await api.login(
          email: email.trim(),
          masterPasswordHash: hash,
        );
        final protectedKey = tokenRes['Key']?.toString() ?? '';
        if (protectedKey.isEmpty) {
          throw StateError('Server response missing protected symmetric key');
        }
        final stretched = bridge.stretchMasterKeyB64(masterKeyB64);
        _userKeyB64 = bridge.unprotectSymmetricKeyB64(protectedKey, stretched);
        _protectedUserKey = protectedKey;
      } else {
        _userKeyB64 ??= bridge.generateUserSymmetricKeyB64();
        _protectedUserKey = null;
      }

      _localMasterVerifier = hash;
      _localKdfSalt = kdfSalt;
      _localKdf = kdf;
      _localKdfIterations = kdfIterations;
      _localKdfMemory = kdfMemory;
      _localKdfParallelism = kdfParallelism;

      state = state.copyWith(
        serverUrl: serverUrl.trim(),
        email: email.trim(),
        isAuthenticated: true,
        isUnlocked: true,
        onboardingCompleted: true,
        isBusy: false,
      );
      await _savePref((p) async {
        await p.setString('ov_server_url', serverUrl.trim());
        await p.setString('ov_email', email.trim());
        await p.setBool('ov_authenticated', true);
        await p.setBool('ov_onboarding_done', true);
      });
      _cacheBiometricKey();
      ref.read(vaultStateProvider.notifier).clearDemoItemsIfPresent();
      if (remote) {
        var synced = await ref
            .read(vaultStateProvider.notifier)
            .triggerSyncNow();
        if (!synced) {
          // One retry for a transient network/5xx blip during the
          // (large) first sync before failing closed.
          await Future<void>.delayed(const Duration(seconds: 2));
          synced = await ref.read(vaultStateProvider.notifier).triggerSyncNow();
        }
        if (!synced) {
          // Fail closed: never present an empty vault as if data vanished.
          final detail = ref.read(vaultStateProvider).syncStatus;
          await _wipeEphemeralSecrets();
          state = state.copyWith(
            isUnlocked: false,
            isBusy: false,
            lastError:
                'Không tải được dữ liệu từ máy chủ. Kiểm tra mạng rồi thử lại. ($detail)',
          );
          return false;
        }
      }
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, lastError: e.toString());
      return false;
    }
  }

  Future<bool> unlockWithMasterPassword(String masterPassword) async {
    if (masterPassword.isEmpty || state.isBusy) return false;
    await (_loadPrefsFuture ?? Future<void>.value());
    final remote = isRemoteServerUrl(state.serverUrl);
    if (remote &&
        (_localMasterVerifier == null ||
            api.accessToken == null ||
            api.accessToken!.isEmpty)) {
      if (state.email.trim().isEmpty) {
        state = state.copyWith(lastError: 'Session expired — sign in again');
        return false;
      }
      return signIn(
        serverUrl: state.serverUrl,
        email: state.email,
        masterPassword: masterPassword,
      );
    }

    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      if (_localMasterVerifier != null && state.email.isNotEmpty) {
        final masterKeyB64 = await bridge.deriveMasterKeyB64Async(
          password: masterPassword,
          email: state.email.trim().toLowerCase(),
          kdf: _localKdf,
          kdfIterations: _localKdfIterations,
          kdfMemory: _localKdfMemory,
          kdfParallelism: _localKdfParallelism,
          saltB64: _localKdfSalt,
        );
        final candidate = await bridge.deriveMasterPasswordHashAsync(
          masterKeyB64: masterKeyB64,
          password: masterPassword,
        );
        if (candidate != _localMasterVerifier) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'Incorrect master password',
          );
          return false;
        }
        if (_protectedUserKey != null && _protectedUserKey!.isNotEmpty) {
          final stretched = bridge.stretchMasterKeyB64(masterKeyB64);
          _userKeyB64 = bridge.unprotectSymmetricKeyB64(
            _protectedUserKey!,
            stretched,
          );
        }
      }
      if (remote && _userKeyB64 == null) {
        // No real vault key restored: re-authenticate instead of opening
        // an empty vault under a freshly generated key.
        state = state.copyWith(isBusy: false);
        return await signIn(
          serverUrl: state.serverUrl,
          email: state.email,
          masterPassword: masterPassword,
        );
      }
      _userKeyB64 ??= bridge.generateUserSymmetricKeyB64();
      _cacheBiometricKey();
      state = state.copyWith(isUnlocked: true, isBusy: false, clearError: true);
      if (isRemoteAuthenticated) {
        final synced = await ref
            .read(vaultStateProvider.notifier)
            .triggerSyncNow();
        if (!synced) {
          // Token may have expired while locked: one full re-login retry.
          final ok = await signIn(
            serverUrl: state.serverUrl,
            email: state.email,
            masterPassword: masterPassword,
          );
          if (!ok) return false;
        }
      }
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, lastError: e.toString());
      return false;
    }
  }

  Future<bool> unlockWithBiometrics({bool skipPromptForTest = false}) async {
    if (!state.biometricEnabled) return false;
    await (_loadPrefsFuture ?? Future<void>.value());
    var cached = _biometricCachedUserKeyB64;
    if (!skipPromptForTest && cached != null && cached.isNotEmpty) {
      // Warm lock: RAM key present, gate it behind the system prompt.
      try {
        final passed = await LocalAuthentication().authenticate(
          localizedReason: 'Quét vân tay để mở kho',
        );
        if (!passed) return false;
      } catch (_) {
        return false;
      }
    }
    if (cached == null || cached.isEmpty) {
      // Cold start: read the Keystore biometric-bound blob. This read is
      // what shows the Android system fingerprint prompt.
      try {
        final raw = await _biometricStorage.read(key: _biometricBlobKey);
        if (raw != null && raw.isNotEmpty) {
          final blob = jsonDecode(raw) as Map<String, dynamic>;
          if ((blob['email']?.toString() ?? '') == state.email &&
              (blob['serverUrl']?.toString() ?? '') == state.serverUrl) {
            cached = blob['userKeyB64']?.toString();
            _protectedUserKey = blob['protectedUserKey']?.toString();
            api.setServerUrl(state.serverUrl);
            api.setAccessToken(blob['accessToken']?.toString());
            api.setRefreshToken(blob['refreshToken']?.toString());
          }
        }
      } catch (_) {
        cached = null;
      }
    }
    if (cached == null || cached.isEmpty) {
      state = state.copyWith(
        lastError:
            'Vân tay chưa sẵn sàng, vui lòng nhập mật khẩu chính một lần.',
      );
      return false;
    }
    _userKeyB64 = cached;
    _biometricCachedUserKeyB64 = cached;
    if (isRemoteServerUrl(state.serverUrl) &&
        (api.accessToken == null || api.accessToken!.isEmpty)) {
      await api.refreshSession();
    }
    state = state.copyWith(isUnlocked: true, clearError: true);
    if (isRemoteAuthenticated) {
      // Lock wiped items from RAM; restore them from the server.
      var synced = await ref.read(vaultStateProvider.notifier).triggerSyncNow();
      if (!synced && await api.refreshSession()) {
        synced = await ref.read(vaultStateProvider.notifier).triggerSyncNow();
        if (synced) unawaited(_persistBiometricBlob());
      }
      if (!synced) {
        await _wipeEphemeralSecrets();
        state = state.copyWith(
          isUnlocked: false,
          lastError: 'Không tải được dữ liệu từ máy chủ. Kiểm tra mạng rồi thử lại, hoặc nhập mật khẩu chính.',
        );
        return false;
      }
    } else if (isRemoteServerUrl(state.serverUrl)) {
      await _wipeEphemeralSecrets();
      state = state.copyWith(
        isUnlocked: false,
        lastError: 'Phiên đăng nhập đã hết hạn, vui lòng nhập mật khẩu chính.',
      );
      return false;
    }
    return true;
  }

  /// Zero-knowledge Unified Recovery Key (`OVRK-...`) reset (without wiping encrypted vault items).
  Future<bool> recoverWithUnifiedKey({
    required String email,
    required String recoveryKey,
    required String newMasterPassword,
  }) async {
    if (state.isBusy) return false;
    if (!recoveryKey.trim().toUpperCase().startsWith('OVRK-') ||
        newMasterPassword.length < 8) {
      state = state.copyWith(lastError: 'Invalid OVRK key or weak password');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      final newMasterKey = await bridge.deriveMasterKeyB64Async(
        password: newMasterPassword,
        email: email.trim().toLowerCase(),
        kdf: 1,
        kdfIterations: 3,
        kdfMemory: 64,
        kdfParallelism: 4,
      );
      _localMasterVerifier = await bridge.deriveMasterPasswordHashAsync(
        masterKeyB64: newMasterKey,
        password: newMasterPassword,
      );
      _localKdf = 1;
      _localKdfIterations = 3;
      _localKdfMemory = 64;
      _localKdfParallelism = 4;
      _userKeyB64 ??= bridge.generateUserSymmetricKeyB64();
      state = state.copyWith(
        email: email.trim(),
        isAuthenticated: true,
        isUnlocked: true,
        isBusy: false,
        clearError: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, lastError: e.toString());
      return false;
    }
  }

  Future<void> setDisplayName(String name) async {
    final trimmed = name.trim();
    state = state.copyWith(displayName: trimmed);
    await _savePref((p) => p.setString('ov_display_name', trimmed));
  }

  /// Stores the account username (chosen at registration; editable on
  /// the Account screen for accounts created before it was stored).
  Future<void> setUsername(String name) async {
    final trimmed = name.trim();
    state = state.copyWith(username: trimmed);
    await _savePref((p) async {
      if (trimmed.isEmpty) {
        await p.remove('ov_username');
      } else {
        await p.setString('ov_username', trimmed);
      }
    });
  }

  /// Verifies the user's master password off the UI thread. Fails closed if no
  /// verifier or email is loaded in memory.
  Future<bool> verifyMasterPassword(String password) async {
    if (password.isEmpty ||
        _localMasterVerifier == null ||
        state.email.isEmpty) {
      return false;
    }
    try {
      final candidate = await _deriveVerifierAsync(
        password: password,
        email: state.email,
        kdf: _localKdf,
        kdfIterations: _localKdfIterations,
        kdfMemory: _localKdfMemory,
        kdfParallelism: _localKdfParallelism,
        saltB64: _localKdfSalt,
      );
      return candidate == _localMasterVerifier;
    } catch (_) {
      return false;
    }
  }

  /// Step-up download of one server backup: the master password is
  /// verified locally first, then only its Bitwarden-standard hash
  /// (never the password) is sent, as the download endpoint requires.
  /// Returns null when the password does not verify.
  Future<Uint8List?> downloadServerBackup(
    String key,
    String masterPassword,
  ) async {
    if (!isRemoteAuthenticated ||
        _localMasterVerifier == null ||
        state.email.isEmpty) {
      return null;
    }
    final candidate = await _deriveVerifierAsync(
      password: masterPassword,
      email: state.email,
      kdf: _localKdf,
      kdfIterations: _localKdfIterations,
      kdfMemory: _localKdfMemory,
      kdfParallelism: _localKdfParallelism,
      saltB64: _localKdfSalt,
    );
    if (candidate != _localMasterVerifier) return null;
    return api.downloadServerBackup(key, candidate);
  }

  Future<bool> changeMasterPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (state.isBusy) return false;
    if (newPassword.length < 8) {
      state = state.copyWith(
        lastError: 'New master password must be at least 8 characters',
      );
      return false;
    }
    final remote = isRemoteServerUrl(state.serverUrl);
    if (remote && !isRemoteAuthenticated) {
      state = state.copyWith(lastError: 'Session expired — sign in again');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      final emailNorm = state.email.trim().toLowerCase();
      if (remote && _localMasterVerifier == null) {
        state = state.copyWith(
          isBusy: false,
          lastError: 'Session verifier missing — sign in again',
        );
        return false;
      }
      String? curHash;
      if (_localMasterVerifier != null) {
        curHash = await _deriveVerifierAsync(
          password: currentPassword,
          email: emailNorm,
          kdf: _localKdf,
          kdfIterations: _localKdfIterations,
          kdfMemory: _localKdfMemory,
          kdfParallelism: _localKdfParallelism,
          saltB64: _localKdfSalt,
        );
        if (!ref.mounted) return false;
        if (curHash != _localMasterVerifier) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'Current master password mismatch',
          );
          return false;
        }
      }

      String? nextKdfSalt;
      if (remote) {
        nextKdfSalt = base64Encode(
          List<int>.generate(16, (_) => Random.secure().nextInt(256)),
        );
      }
      final newMasterKeyB64 = await bridge.deriveMasterKeyB64Async(
        password: newPassword,
        email: emailNorm,
        kdf: 1,
        kdfIterations: 3,
        kdfMemory: 64,
        kdfParallelism: 4,
        saltB64: nextKdfSalt,
      );
      final newHash = await bridge.deriveMasterPasswordHashAsync(
        masterKeyB64: newMasterKeyB64,
        password: newPassword,
      );
      if (!ref.mounted) return false;
      final activeUserKey = _userKeyB64 ?? bridge.generateUserSymmetricKeyB64();
      String? newProtectedKey;
      if (remote) {
        final stretched = bridge.stretchMasterKeyB64(newMasterKeyB64);
        newProtectedKey = bridge.protectSymmetricKey(activeUserKey, stretched);
        final currentVerifierHash = curHash;
        if (currentVerifierHash == null) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'Session verifier missing — sign in again',
          );
          return false;
        }
        await api.changeMasterPassword(
          masterPasswordHash: currentVerifierHash,
          newMasterPasswordHash: newHash,
          protectedUserKey: newProtectedKey,
          kdfSalt: nextKdfSalt,
        );
        if (!ref.mounted) return false;
      }

      // Server rotation succeeded (or local-only): commit local verifier & key
      // before attempting token refresh so a failed re-login never desyncs state.
      _userKeyB64 = activeUserKey;
      if (newProtectedKey != null) {
        _protectedUserKey = newProtectedKey;
      }
      _localMasterVerifier = newHash;
      _localKdfSalt = nextKdfSalt;
      _localKdf = 1;
      _localKdfIterations = 3;
      _localKdfMemory = 64;
      _localKdfParallelism = 4;

      if (remote) {
        try {
          await api.login(
            email: state.email.trim(),
            masterPasswordHash: newHash,
          );
        } catch (_) {
          api.setAccessToken(null);
          api.setRefreshToken(null);
          if (ref.mounted) {
            state = state.copyWith(
              isBusy: false,
              isUnlocked: false,
              lastError: 'Password changed on server — please sign in again',
            );
          }
          return false;
        }
        if (!ref.mounted) return false;
      }
      _cacheBiometricKey();
      state = state.copyWith(isBusy: false, clearError: true);
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
      return false;
    }
  }

  Future<
    ({
      String recoverySalt,
      String recoveryEncryptedKey,
      String recoveryVerifier,
    })
  >
  _wrapRecoveryKitForUserKey({
    required String userKey,
    required String formattedKey,
  }) async {
    final bridge = RustCryptoBridge.instance;
    final recSaltBytes = List<int>.generate(
      16,
      (_) => Random.secure().nextInt(256),
    );
    final recoverySalt = base64Encode(recSaltBytes);
    final recKeyB64 = await bridge.deriveMasterKeyB64Async(
      password: formattedKey,
      email: 'ov-recovery-kit',
      kdf: 0,
      kdfIterations: 200000,
      saltB64: recoverySalt,
    );
    final recStretched = bridge.stretchMasterKeyB64(recKeyB64);
    final recoveryEncryptedKey = bridge.protectSymmetricKey(
      userKey,
      recStretched,
    );
    final recoveryVerifier = await bridge.deriveMasterPasswordHashAsync(
      masterKeyB64: recKeyB64,
      password: formattedKey,
    );
    return (
      recoverySalt: recoverySalt,
      recoveryEncryptedKey: recoveryEncryptedKey,
      recoveryVerifier: recoveryVerifier,
    );
  }

  Future<String?> regenerateRecoveryKey({String? masterPassword}) async {
    try {
      final remote = isRemoteServerUrl(state.serverUrl);
      if (remote) {
        if (!isRemoteAuthenticated ||
            _localMasterVerifier == null ||
            _userKeyB64 == null) {
          state = state.copyWith(lastError: 'Session expired — sign in again');
          return null;
        }
        if (masterPassword == null || masterPassword.isEmpty) {
          state = state.copyWith(lastError: 'Master password required');
          return null;
        }
        final curHash = await _deriveVerifierAsync(
          password: masterPassword,
          email: state.email.trim().toLowerCase(),
          kdf: _localKdf,
          kdfIterations: _localKdfIterations,
          kdfMemory: _localKdfMemory,
          kdfParallelism: _localKdfParallelism,
          saltB64: _localKdfSalt,
        );
        if (!ref.mounted) return null;
        if (curHash != _localMasterVerifier) {
          state = state.copyWith(lastError: 'Current master password mismatch');
          return null;
        }
        final recRes = RustCryptoBridge.instance.call('generate_recovery_key');
        final formatted = recRes['formatted']?.toString().trim() ?? '';
        if (formatted.isEmpty) return null;
        final kit = await _wrapRecoveryKitForUserKey(
          userKey: _userKeyB64!,
          formattedKey: formatted,
        );
        await api.setRecoveryKit(
          masterPasswordHash: curHash,
          recoveryEncryptedKey: kit.recoveryEncryptedKey,
          recoverySalt: kit.recoverySalt,
          recoveryKdfIterations: 200000,
          recoveryVerifier: kit.recoveryVerifier,
        );
        if (!ref.mounted) return null;
        state = state.copyWith(recoveryKitCode: formatted, clearError: true);
        return formatted;
      }

      final recRes = RustCryptoBridge.instance.call('generate_recovery_key');
      final formatted = recRes['formatted']?.toString().trim() ?? '';
      if (formatted.isEmpty) return null;
      state = state.copyWith(recoveryKitCode: formatted, clearError: true);
      return formatted;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(lastError: e.toString());
      }
      return null;
    }
  }

  Future<void> _wipeEphemeralSecrets() async {
    _userKeyB64 = null;
    ref.read(vaultPlusStateProvider.notifier).lockSafe();
    final vault = ref.read(vaultStateProvider);
    ref.read(vaultStateProvider.notifier).clearVault();
    await ref.read(clipboardCountdownProvider.notifier).clearNow();
    await NativeAndroidBridge.syncAutofillSnapshot(
      entries: const [],
      antiPhishingEnabled: vault.antiPhishingEnabled,
      neverSaveDomains: vault.neverSaveDomains,
      vaultUnlocked: false,
    );
  }

  /// Lock-now (Settings quick-lock, Home swipe-to-lock, auto-lock):
  /// wipes in-memory keys/items/autofill snapshot/clipboard and flips
  /// [AuthState.isUnlocked] synchronously, so the router redirect
  /// sends every non-autofill route to /auth/unlock immediately.
  /// No-op when already locked or signed out. The account session
  /// (tokens, biometric blob) is kept — that is signOut()'s job.
  void lockVault() {
    if (!state.isAuthenticated || !state.isUnlocked) return;
    unawaited(_wipeEphemeralSecrets());
    state = state.copyWith(isUnlocked: false);
  }

  Future<void> signOut() async {
    if (isRemoteServerUrl(state.serverUrl) &&
        api.accessToken != null &&
        api.accessToken!.isNotEmpty) {
      try {
        await api.logout();
      } catch (_) {
        // Always wipe local keys even if server is unreachable.
      }
    }
    _protectedUserKey = null;
    _biometricCachedUserKeyB64 = null;
    await _deleteBiometricBlob();
    _localMasterVerifier = null;
    _localKdfSalt = null;
    api.setAccessToken(null);
    api.setRefreshToken(null);
    await _wipeEphemeralSecrets();
    ref.read(vaultPlusStateProvider.notifier).clearAll();
    ref.read(vaultStateProvider.notifier).clearRecentSearches();
    await ref.read(vaultStateProvider.notifier).clearWatchtowerScanState();
    ref.read(appSettingsProvider.notifier).clearLocalBackups();
    state = state.copyWith(
      email: '',
      username: '',
      displayName: '',
      clearRecoveryKit: true,
      isAuthenticated: false,
      isUnlocked: false,
      clearError: true,
    );
    await _savePref((p) async {
      await p.setBool('ov_authenticated', false);
      await p.remove('ov_email');
      await p.remove('ov_username');
      await p.remove('ov_display_name');
      await p.remove('ov_password_hint');
    });
  }
}

final authStateProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

/// Real server storage usage for the Home widget. Returns null in
/// local mode (no remote server / not signed in) so the widget can
/// say so honestly instead of inventing a number. Errors surface as
/// AsyncError for the widget's error/retry state. Refetches when the
/// server, sign-in or unlock state changes, and whenever Home is
/// rebuilt after being disposed (autoDispose).
final serverStorageProvider = FutureProvider.autoDispose<ServerStorageUsage?>((
  ref,
) async {
  final session = ref.watch(
    authStateProvider.select(
      (s) => (s.serverUrl, s.isAuthenticated, s.isUnlocked),
    ),
  );
  if (!isRemoteServerUrl(session.$1) || !session.$2) return null;
  final auth = ref.read(authStateProvider.notifier);
  if (auth.api.accessToken == null || auth.api.accessToken!.isEmpty) {
    await auth.api.refreshSession();
  }
  if (auth.api.accessToken == null || auth.api.accessToken!.isEmpty) {
    throw const ApiException(
      statusCode: 401,
      message: 'No active server session',
    );
  }
  try {
    return await auth.api.fetchServerStorage();
  } on ApiException catch (e) {
    // Access token may have expired since unlock: refresh once.
    if (e.statusCode == 401 && await auth.api.refreshSession()) {
      return auth.api.fetchServerStorage();
    }
    rethrow;
  }
});

class VaultState {
  const VaultState({
    this.items = const [],
    this.folders = const [],
    // Max 4 pinned kinds (main card, two small tiles, wide strip).
    // Persisted in SharedPreferences under 'ov_pinned_kinds'.
    this.pinnedKinds = const [
      VaultItemKind.login,
      VaultItemKind.paymentCard,
      VaultItemKind.membershipCard,
      VaultItemKind.wifi,
    ],
    this.recentSearches = const [],
    this.pendingConflicts = const [],
    this.devices = const [],
    this.neverSaveDomains = const ['localhost', '127.0.0.1'],
    this.antiPhishingEnabled = true,
    this.syncStatus = 'Synced',
    this.lastSyncedAt,
    this.selectedKindFilter,
  });

  final List<VaultItem> items;
  final List<VaultFolder> folders;
  final List<VaultItemKind> pinnedKinds;
  final List<String> recentSearches;
  final List<VaultConflict> pendingConflicts;
  final List<DeviceSession> devices;
  final List<String> neverSaveDomains;
  final bool antiPhishingEnabled;
  final String syncStatus;
  final String? lastSyncedAt;
  final VaultItemKind? selectedKindFilter;

  List<VaultItem> get activeItems =>
      items.where((i) => !i.isDeleted).toList(growable: false);

  List<VaultItem> get trashedItems =>
      items.where((i) => i.isDeleted).toList(growable: false);

  List<VaultItem> get favoriteItems =>
      items.where((i) => !i.isDeleted && i.favorite).toList(growable: false);

  List<VaultItem> get totpItems =>
      items.where((i) => !i.isDeleted && i.hasTotp).toList(growable: false);

  VaultState copyWith({
    List<VaultItem>? items,
    List<VaultFolder>? folders,
    List<VaultItemKind>? pinnedKinds,
    List<String>? recentSearches,
    List<VaultConflict>? pendingConflicts,
    List<DeviceSession>? devices,
    List<String>? neverSaveDomains,
    bool? antiPhishingEnabled,
    String? syncStatus,
    String? lastSyncedAt,
    bool clearLastSyncedAt = false,
    VaultItemKind? selectedKindFilter,
    bool clearKindFilter = false,
  }) {
    return VaultState(
      items: items ?? this.items,
      folders: folders ?? this.folders,
      pinnedKinds: pinnedKinds ?? this.pinnedKinds,
      recentSearches: recentSearches ?? this.recentSearches,
      pendingConflicts: pendingConflicts ?? this.pendingConflicts,
      devices: devices ?? this.devices,
      neverSaveDomains: neverSaveDomains ?? this.neverSaveDomains,
      antiPhishingEnabled: antiPhishingEnabled ?? this.antiPhishingEnabled,
      syncStatus: syncStatus ?? this.syncStatus,
      lastSyncedAt: clearLastSyncedAt
          ? null
          : (lastSyncedAt ?? this.lastSyncedAt),
      selectedKindFilter: clearKindFilter
          ? null
          : (selectedKindFilter ?? this.selectedKindFilter),
    );
  }
}

class VaultNotifier extends Notifier<VaultState> {
  final _rng = Random.secure();
  bool _isDemoSeeded = false;
  bool _defaultFoldersEnsured = false;

  /// Canonical default folders, synced with Home quick-filter tabs.
  /// Aliases are matched (case-insensitive) so existing server folders
  /// are renamed in place instead of duplicated.
  static const Map<String, List<String>> _defaultFolderAliases = {
    'Công việc': ['công việc', 'work'],
    'Tài chính': ['tài chính', 'finance'],
    'Cá nhân': ['cá nhân', 'personal'],
  };

  static const List<VaultFolder> _defaultFolders = [
    VaultFolder(id: 'fld-work', name: 'Công Việc'),
    VaultFolder(id: 'fld-finance', name: 'Tài Chính'),
    VaultFolder(id: 'fld-personal', name: 'Cá Nhân'),
  ];

  static const List<VaultItem> _defaultItems = [
    VaultItem(
      id: 'item-github',
      kind: VaultItemKind.login,
      name: 'GitHub',
      folderId: 'fld-work',
      favorite: true,
      username: 'demo@example.com',
      password: 'G9!xP#2vL8@kR4wQ',
      totp: 'otpauth://totp/GitHub:demo@example.com?secret=JBSWY3DPEHPK3PXP&issuer=GitHub',
      uris: ['https://github.com/login'],
      passkeys: [
        VaultPasskeySummary(
          credentialId: 'pk-github-01',
          rpId: 'github.com',
          userName: 'demo-user',
        ),
      ],
      revisionDate: '2026-12-10T10:00:00Z',
    ),
    VaultItem(
      id: 'item-google',
      kind: VaultItemKind.login,
      name: 'Google Workspace',
      folderId: 'fld-work',
      favorite: true,
      username: 'demo@example.com',
      password: 'password123',
      totp: 'otpauth://totp/Google:demo@example.com?secret=HXDMVJECJJWSRB3HWIZR4IFUGFTMXBOZ&issuer=Google',
      uris: ['https://accounts.google.com'],
      revisionDate: '2026-12-09T09:00:00Z',
    ),
    VaultItem(
      id: 'item-cloudflare',
      kind: VaultItemKind.login,
      name: 'Cloudflare',
      folderId: 'fld-work',
      favorite: true,
      username: 'ops@openvault.io',
      password: 'password123',
      uris: ['https://dash.cloudflare.com'],
      revisionDate: '2026-12-08T09:00:00Z',
    ),
    VaultItem(
      id: 'item-lotus',
      kind: VaultItemKind.membershipCard,
      name: 'Vietnam Airlines Lotusmiles',
      folderId: 'fld-personal',
      favorite: true,
      customFields: [
        VaultCustomField(name: 'issuer', value: 'Vietnam Airlines'),
        VaultCustomField(name: 'member_id', value: '9042-8810-4421'),
        VaultCustomField(name: 'tier', value: 'Platinum'),
        VaultCustomField(name: 'holder_name', value: 'DEMO USER'),
        VaultCustomField(name: 'expiry_date', value: '12/2028'),
        VaultCustomField(name: 'barcode_value', value: 'VN-904288104421'),
        VaultCustomField(name: 'barcode_format', value: 'QR'),
        VaultCustomField(
          name: '_ov_card_brand_color',
          value: '#003BC3',
          type: 1,
        ),
      ],
      revisionDate: '2026-12-05T12:00:00Z',
    ),
    VaultItem(
      id: 'item-visa',
      kind: VaultItemKind.paymentCard,
      name: 'Techcombank Visa Signature',
      folderId: 'fld-finance',
      cardHolderName: 'DEMO USER',
      cardNumber: '4221560098127742',
      cardBrand: 'Visa',
      cardExpMonth: '08',
      cardExpYear: '2029',
      cardCode: '842',
      customFields: [
        VaultCustomField(name: '_ov_pin', value: '820419', type: 1),
      ],
      revisionDate: '2026-12-04T15:00:00Z',
    ),
    VaultItem(
      id: 'item-wifi',
      kind: VaultItemKind.wifi,
      name: 'OpenVault Studio 6G',
      folderId: 'fld-personal',
      customFields: [
        VaultCustomField(name: 'ssid', value: 'OpenVault_Studio_6G'),
        VaultCustomField(name: 'password', value: r'Fiber#2026$Royal', type: 1),
        VaultCustomField(name: 'security_type', value: 'WPA3-SAE'),
        VaultCustomField(name: 'router_ip', value: '192.168.1.1'),
        VaultCustomField(name: 'frequency_band', value: '5 GHz / 6 GHz'),
      ],
      revisionDate: '2026-12-02T11:00:00Z',
    ),
    VaultItem(
      id: 'item-ssh',
      kind: VaultItemKind.sshKey,
      name: 'Prod Bastion Ed25519',
      folderId: 'fld-work',
      customFields: [
        VaultCustomField(name: 'key_type', value: 'Ed25519'),
        VaultCustomField(name: 'comment', value: 'deploy@openvault.io'),
        VaultCustomField(
          name: 'public_key',
          value: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOpenVaultDemoKey2026',
        ),
        VaultCustomField(
          name: 'private_key',
          value: '-----BEGIN OPENSSH PRIVATE KEY-----\nDEMO-KEY-STORED-E2EE\n-----END OPENSSH PRIVATE KEY-----',
          type: 1,
        ),
        VaultCustomField(
          name: 'fingerprint',
          value: 'SHA256:9f84K2pQx7m1R9vT4eW2',
        ),
      ],
      revisionDate: '2026-12-01T11:00:00Z',
    ),
  ];

  /// True once pinned kinds are changed this session, so the async
  /// persisted-list load below never overwrites a fresh edit.
  bool _pinnedTouched = false;

  @override
  VaultState build() {
    _loadPinnedKinds();
    return const VaultState();
  }

  Future<void> _loadPinnedKinds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final wireIds = prefs.getStringList('ov_pinned_kinds');
      if (wireIds == null || wireIds.isEmpty || _pinnedTouched) return;
      final kinds = <VaultItemKind>[];
      for (final wireId in wireIds) {
        for (final kind in VaultItemKind.values) {
          if (kind.wireId == wireId && !kinds.contains(kind)) {
            kinds.add(kind);
          }
        }
        if (kinds.length >= 4) break;
      }
      if (kinds.isEmpty || _pinnedTouched) return;
      state = state.copyWith(
        pinnedKinds: List<VaultItemKind>.unmodifiable(kinds),
      );
    } catch (_) {
      // No SharedPreferences channel (tests): keep the defaults.
    }
  }

  void _savePinnedKinds(List<VaultItemKind> kinds) {
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(
          'ov_pinned_kinds',
          kinds.map((k) => k.wireId).toList(),
        );
      } catch (_) {}
    }());
  }

  String _newId() {
    final bytes = List<int>.generate(16, (_) => _rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  void clearVault() {
    _isDemoSeeded = false;
    _defaultFoldersEnsured = false;
    _breachedItemIds.clear();
    _breachedItemIdHashes.clear();
    _phishingItemIds.clear();
    _phishingItemIdHashes.clear();
    _watchtowerPhishingScanned = false;
    _passkeySupportedDomains.clear();
    _totpSupportedDomains.clear();
    _securityIndexEtag = null;
    _watchtowerRemoteScanned = false;
    // Force the next Watchtower visit to restore the persisted
    // previous-scan snapshot (counts/domains/hashed breached ids).
    _watchtowerScanStateLoaded = false;
    state = state.copyWith(
      items: const [],
      folders: const [],
      pendingConflicts: const [],
      devices: const [],
      clearLastSyncedAt: true,
    );
  }

  /// Pushes the current login credentials to the Android autofill /
  /// credential-provider snapshot. Called after unlock vault load/sync
  /// and after every item upsert/delete; lock clears it with empty
  /// entries via AuthNotifier._wipeEphemeralSecrets.
  void syncAutofillSnapshot() {
    unawaited(syncAutofillSnapshotAndWait());
  }

  /// Awaitable form for the autofill unlock gate: it must not ask
  /// native to build the fill dataset before the snapshot has
  /// actually crossed the MethodChannel. The fire-and-forget form
  /// raced completeAutofillAuth, native still saw an empty/locked
  /// snapshot and answered no_single_match, dumping the user in
  /// the picker instead of filling directly.
  Future<void> syncAutofillSnapshotAndWait() async {
    final entries = <Map<String, dynamic>>[];
    for (final item in state.activeItems) {
      if (item.kind != VaultItemKind.login) continue;
      final password = item.password ?? '';
      final username = item.username ?? '';
      // Passkey-only logins (no password) must reach native too, or
      // Credential Manager can never offer them for sign-in.
      // Username-only logins must reach native too: the picker
      // lists every login, and choosing one for an email/username
      // step failed silently when the snapshot had no entry for it.
      final usablePasskeys = item.passkeys
          .where((p) => p.keyValue.isNotEmpty && p.credentialId.isNotEmpty)
          .toList(growable: false);
      if (password.isEmpty && username.isEmpty && usablePasskeys.isEmpty) {
        continue;
      }
      final domains = <String>[];
      final packages = <String>[];
      for (final rawUri in item.uris) {
        final uri = rawUri.trim();
        if (uri.isEmpty) continue;
        if (uri.toLowerCase().startsWith('androidapp://')) {
          // Keep every androidapp:// package, not just the first:
          // native exact-matches against the whole list.
          final pkg = uri
              .substring('androidapp://'.length)
              .split('/')
              .first
              .trim();
          if (pkg.isNotEmpty && !packages.contains(pkg)) packages.add(pkg);
          continue;
        }
        final parsed = Uri.tryParse(uri.contains('://') ? uri : 'https://$uri');
        final host = parsed?.host.trim().toLowerCase() ?? '';
        if (host.isNotEmpty && !domains.contains(host)) domains.add(host);
      }
      entries.add({
        // Stable id so a Credential Manager entry PendingIntent can
        // resolve this login from the RAM snapshot at tap time
        // without carrying the password in the intent.
        'id': item.id,
        'title': item.name,
        'domain': domains.isEmpty ? '' : domains.first,
        'domains': domains,
        'packageName': packages.isEmpty ? '' : packages.first,
        'packages': packages,
        'allowSubdomain': item.allowSubdomain,
        'username': item.username ?? '',
        'password': password,
        // RAM-only, cleared on lock with the rest of the snapshot.
        'passkeys': usablePasskeys
            .map(
              (p) => {
                'credentialId': p.credentialId,
                'rpId': p.rpId,
                'rpName': p.rpName,
                'userName': p.userName,
                'userDisplayName': p.userDisplayName,
                'userHandle': p.userHandle,
                'keyValue': p.keyValue,
                'counter': p.counter,
                'discoverable': p.discoverable,
              },
            )
            .toList(growable: false),
      });
    }
    await NativeAndroidBridge.syncAutofillSnapshot(
      entries: entries,
      antiPhishingEnabled: state.antiPhishingEnabled,
      neverSaveDomains: state.neverSaveDomains,
    );
  }

  /// Native Credential Manager passkey creation: persist the new
  /// FIDO2 credential into the vault (E2EE + server sync) BEFORE the
  /// native activity returns it to the relying party. Returns false
  /// when locked or sync fails, so native never fakes success.
  Future<bool> persistNativePasskey(Map<String, dynamic> args) async {
    final auth = ref.read(authStateProvider);
    if (!auth.isUnlocked) return false;
    final rpId = (args['rpId']?.toString() ?? '').trim().toLowerCase();
    final credentialId = args['credentialId']?.toString() ?? '';
    final keyValue = args['keyValue']?.toString() ?? '';
    if (rpId.isEmpty || credentialId.isEmpty || keyValue.isEmpty) {
      return false;
    }
    final userName = args['userName']?.toString() ?? '';
    final passkey = VaultPasskeySummary(
      credentialId: credentialId,
      rpId: rpId,
      userName: userName,
      rpName: args['rpName']?.toString() ?? '',
      userDisplayName: args['userDisplayName']?.toString() ?? '',
      userHandle: args['userHandle']?.toString() ?? '',
      keyValue: keyValue,
      counter: 0,
      discoverable: args['discoverable'] != false,
      creationDate: DateTime.now().toUtc().toIso8601String(),
    );
    // rpId may carry www. (passkeys.io uses www.passkeys.io) while
    // saved URIs usually do not; compare www-insensitively or the
    // passkey lands in a duplicate item instead of the login.
    final rpHost = rpId.replaceFirst(RegExp(r'^www\.'), '');
    bool sameHost(VaultItem item) => item.uris.any((u) {
      final host = Uri.tryParse(u.contains('://') ? u : 'https://$u')?.host
          .toLowerCase()
          .replaceFirst(RegExp(r'^www\.'), '');
      return host == rpHost;
    });
    VaultItem? existing;
    for (final item in state.activeItems) {
      if (item.kind != VaultItemKind.login) continue;
      final hasRp = item.passkeys.any(
        (p) =>
            p.rpId.toLowerCase().replaceFirst(RegExp(r'^www\.'), '') == rpHost,
      );
      if ((hasRp || sameHost(item)) &&
          (userName.isEmpty ||
              (item.username ?? '').toLowerCase() == userName.toLowerCase() ||
              item.passkeys.any(
                (p) => p.userName.toLowerCase() == userName.toLowerCase(),
              ))) {
        existing = item;
        break;
      }
    }
    final VaultItem draft;
    if (existing != null) {
      final kept = existing.passkeys
          .where((p) => p.credentialId != credentialId)
          .toList(growable: false);
      draft = existing.copyWith(
        username: (existing.username?.isNotEmpty ?? false)
            ? existing.username
            : (userName.isEmpty ? existing.username : userName),
        uris: sameHost(existing)
            ? existing.uris
            : [...existing.uris, 'https://$rpId'],
        passkeys: [...kept, passkey],
      );
    } else {
      draft = VaultItem(
        id: '',
        kind: VaultItemKind.login,
        name: passkey.rpName.isNotEmpty ? passkey.rpName : rpId,
        username: userName.isEmpty ? null : userName,
        uris: ['https://$rpId'],
        passkeys: [passkey],
      );
    }
    final saved = await syncUpsertItem(draft);
    return saved != null;
  }

  /// Persist the incremented signature counter before native signs
  /// the assertion with it. False = native must sign with counter 0
  /// rather than a value that may repeat next time.
  Future<bool> persistNativePasskeyCounter(
    String credentialId,
    int counter,
  ) async {
    if (!ref.read(authStateProvider).isUnlocked) return false;
    for (final item in state.activeItems) {
      if (!item.passkeys.any((p) => p.credentialId == credentialId)) {
        continue;
      }
      final updated = item.copyWith(
        passkeys: item.passkeys
            .map(
              (p) => p.credentialId == credentialId
                  ? p.copyWith(counter: counter)
                  : p,
            )
            .toList(growable: false),
      );
      final saved = await syncUpsertItem(updated);
      return saved != null;
    }
    return false;
  }

  /// Native Credential Manager password save (CreatePasswordRequest).
  Future<bool> persistNativePassword(Map<String, dynamic> args) async {
    if (!ref.read(authStateProvider).isUnlocked) return false;
    final username = args['username']?.toString() ?? '';
    final password = args['password']?.toString() ?? '';
    final domain = (args['domain']?.toString() ?? '')
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'^www\.'), '');
    final packageName = (args['packageName']?.toString() ?? '').trim();
    if (password.isEmpty || (domain.isEmpty && packageName.isEmpty)) {
      return false;
    }
    final uri = domain.isNotEmpty
        ? 'https://$domain'
        : 'androidapp://$packageName';
    VaultItem? existing;
    for (final item in state.activeItems) {
      if (item.kind != VaultItemKind.login) continue;
      if ((item.username ?? '').toLowerCase() != username.toLowerCase()) {
        continue;
      }
      final matches = item.uris.any((u) {
        if (domain.isNotEmpty) {
          final host = Uri.tryParse(u.contains('://') ? u : 'https://$u')?.host
              .toLowerCase()
              .replaceFirst(RegExp(r'^www\.'), '');
          return host == domain;
        }
        return u.toLowerCase() == uri.toLowerCase();
      });
      if (matches) {
        existing = item;
        break;
      }
    }
    final draft = existing != null
        ? existing.copyWith(password: password)
        : VaultItem(
            id: '',
            kind: VaultItemKind.login,
            name: domain.isNotEmpty ? domain : packageName,
            username: username.isEmpty ? null : username,
            password: password,
            uris: [uri],
          );
    final saved = await syncUpsertItem(draft);
    return saved != null;
  }

  void clearDemoItemsIfPresent() {
    if (!_isDemoSeeded) return;
    _isDemoSeeded = false;
    state = state.copyWith(items: const [], folders: const []);
  }

  void seedDefaultDemoIfEmpty() {
    if (state.items.isNotEmpty) return;
    _isDemoSeeded = true;
    state = state.copyWith(
      folders: _defaultFolders,
      items: _defaultItems,
      lastSyncedAt: DateTime.now().toIso8601String(),
    );
  }

  VaultItem? findById(String id) {
    for (final item in state.items) {
      if (item.id == id) return item;
    }
    return null;
  }

  void setSelectedKindFilter(VaultItemKind? kind) {
    state = kind == null
        ? state.copyWith(clearKindFilter: true)
        : state.copyWith(selectedKindFilter: kind);
  }

  void recordSearchQuery(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final next = [
      trimmed,
      ...state.recentSearches.where(
        (e) => e.toLowerCase() != trimmed.toLowerCase(),
      ),
    ].take(8).toList();
    state = state.copyWith(recentSearches: next);
  }

  void clearRecentSearches() {
    state = state.copyWith(recentSearches: const []);
  }

  void togglePinnedKind(VaultItemKind kind) {
    final current = List<VaultItemKind>.from(state.pinnedKinds);
    if (current.contains(kind)) {
      if (current.length > 2) current.remove(kind);
    } else if (current.length < 4) {
      current.add(kind);
    }
    setPinnedKinds(current);
  }

  void setPinnedKinds(List<VaultItemKind> kinds) {
    if (kinds.isEmpty) return;
    final next = <VaultItemKind>[];
    for (final kind in kinds) {
      if (next.length >= 4) break;
      if (!next.contains(kind)) next.add(kind);
    }
    _pinnedTouched = true;
    state = state.copyWith(pinnedKinds: List<VaultItemKind>.unmodifiable(next));
    _savePinnedKinds(next);
  }

  VaultItem upsertItem(VaultItem draft) {
    _isDemoSeeded = false;
    final now = DateTime.now().toUtc().toIso8601String();
    final isNew = draft.id.isEmpty;
    final id = isNew ? _newId() : draft.id;
    final saved = draft.copyWith(id: id, revisionDate: now);

    final list = List<VaultItem>.from(state.items);
    final idx = list.indexWhere((i) => i.id == id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.insert(0, saved);
    }
    state = state.copyWith(items: list, lastSyncedAt: now);
    syncAutofillSnapshot();
    return saved;
  }

  void toggleFavorite(String id) {
    final item = findById(id);
    if (item == null) return;
    upsertItem(item.copyWith(favorite: !item.favorite));
  }

  void softDelete(String id) {
    final item = findById(id);
    if (item == null) return;
    upsertItem(
      item.copyWith(deletedDate: DateTime.now().toUtc().toIso8601String()),
    );
  }

  void restore(String id) {
    final item = findById(id);
    if (item == null) return;
    upsertItem(item.copyWith(clearDeletedDate: true));
  }

  void purge(String id) {
    state = state.copyWith(
      items: state.items.where((i) => i.id != id).toList(growable: false),
    );
    syncAutofillSnapshot();
  }

  void emptyTrash() {
    state = state.copyWith(
      items: state.items.where((i) => !i.isDeleted).toList(growable: false),
    );
    syncAutofillSnapshot();
  }

  VaultFolder createFolder(String name) {
    final folder = VaultFolder(
      id: _newId(),
      name: name.trim(),
      revisionDate: DateTime.now().toUtc().toIso8601String(),
    );
    state = state.copyWith(folders: [...state.folders, folder]);
    return folder;
  }

  void addConflict(VaultConflict conflict) {
    state = state.copyWith(
      pendingConflicts: [...state.pendingConflicts, conflict],
    );
  }

  void simulateDemoConflict() {
    final first = state.activeItems.firstOrNull;
    if (first == null) return;
    final conflict = VaultConflict(
      itemId: first.id,
      localVersion: first.copyWith(
        notes:
            '${first.notes ?? ''}\n[Local edit @ ${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}]'
                .trim(),
      ),
      serverVersion: first.copyWith(
        password: '${first.password ?? 'pw'}!srv',
        notes: 'Updated from Chrome Extension',
      ),
      serverRevisionDate: DateTime.now().toUtc().toIso8601String(),
    );
    addConflict(conflict);
  }

  Future<void> resolveConflict(String itemId, {required bool keepLocal}) async {
    final conflict = state.pendingConflicts
        .where((c) => c.itemId == itemId)
        .firstOrNull;
    if (conflict == null) return;
    final target = keepLocal
        ? conflict.localVersion.copyWith(
            revisionDate: conflict.serverRevisionDate,
          )
        : conflict.serverVersion;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      if (_failIfRemoteSessionExpired()) return;
      upsertItem(target);
    } else {
      final saved = await syncUpsertItem(target);
      if (saved == null) return;
    }
    state = state.copyWith(
      pendingConflicts: state.pendingConflicts
          .where((c) => c.itemId != itemId)
          .toList(growable: false),
    );
  }

  Future<void> resolveConflictKeepBoth(String itemId) async {
    final conflict = state.pendingConflicts
        .where((c) => c.itemId == itemId)
        .firstOrNull;
    if (conflict == null) return;
    final auth = ref.read(authStateProvider.notifier);
    final localTarget = conflict.localVersion.copyWith(
      revisionDate: conflict.serverRevisionDate,
    );
    final srv = conflict.serverVersion;
    final cloudCopy = srv.copyWith(id: '', name: '${srv.name} (Cloud)');
    if (!auth.isRemoteAuthenticated) {
      if (_failIfRemoteSessionExpired()) return;
      upsertItem(localTarget);
      upsertItem(cloudCopy);
    } else {
      final savedLocal = await syncUpsertItem(localTarget);
      if (savedLocal == null) return;
      await syncUpsertItem(cloudCopy);
    }
    state = state.copyWith(
      pendingConflicts: state.pendingConflicts
          .where((c) => c.itemId != itemId)
          .toList(growable: false),
    );
  }

  void revokeDevice(String deviceId) {
    state = state.copyWith(
      devices: state.devices
          .where((d) => d.id != deviceId || d.isCurrent)
          .toList(growable: false),
    );
  }

  void revokeAllOtherDevices() {
    state = state.copyWith(
      devices: state.devices.where((d) => d.isCurrent).toList(growable: false),
    );
  }

  void setAntiPhishingEnabled(bool enabled) {
    state = state.copyWith(antiPhishingEnabled: enabled);
    syncAutofillSnapshot();
  }

  bool addNeverSaveDomain(String domain) {
    var clean = domain.trim().toLowerCase();
    clean = clean.replaceFirst(RegExp(r'^https?://'), '');
    final slashIdx = clean.indexOf('/');
    if (slashIdx != -1) clean = clean.substring(0, slashIdx);
    final portIdx = clean.indexOf(':');
    if (portIdx != -1) clean = clean.substring(0, portIdx);
    clean = clean.replaceAll(RegExp(r'^\.+|\.+$'), '');
    if (clean.isEmpty ||
        clean.contains(RegExp(r'\s')) ||
        (clean != 'localhost' && !clean.contains('.')) ||
        state.neverSaveDomains.contains(clean)) {
      return false;
    }
    state = state.copyWith(
      neverSaveDomains: [...state.neverSaveDomains, clean],
    );
    syncAutofillSnapshot();
    return true;
  }

  void removeNeverSaveDomain(String domain) {
    state = state.copyWith(
      neverSaveDomains: state.neverSaveDomains
          .where((d) => d != domain)
          .toList(growable: false),
    );
    syncAutofillSnapshot();
  }

  void linkTotpToItem({required String itemId, required String otpauthUri}) {
    final item = findById(itemId);
    if (item == null) return;
    upsertItem(item.copyWith(totp: otpauthUri));
  }

  /// Exports encrypted `OVBK v1` envelope off the UI thread using a key
  /// derived from [backupPassword] + random 16-byte salt.
  Future<String> exportEncryptedBackup(String backupPassword) async {
    if (backupPassword.trim().length < 8) {
      throw ArgumentError('Backup password must be at least 8 characters');
    }
    final payloadJson = jsonEncode({
      'schemaVersion': 2,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'folders': state.folders
          .map((f) => {'id': f.id, 'name': f.name})
          .toList(),
      'items': state.activeItems.map((i) {
        return {
          'id': i.id,
          'type': i.kind.baseCipherType,
          'folderId': i.folderId,
          'name': i.name,
          'notes': i.notes,
          'favorite': i.favorite,
          'login': {
            if (i.username != null) 'username': i.username,
            if (i.password != null) 'password': i.password,
            if (i.totp != null) 'totp': i.totp,
            if (i.uris.isNotEmpty)
              'uris': i.uris.map((u) => {'uri': u}).toList(),
          },
          if (i.cardHolderName != null ||
              i.cardNumber != null ||
              i.cardBrand != null ||
              i.cardExpMonth != null ||
              i.cardExpYear != null ||
              i.cardCode != null)
            'card': {
              'cardholderName': i.cardHolderName,
              'number': i.cardNumber,
              'brand': i.cardBrand,
              'expMonth': i.cardExpMonth,
              'expYear': i.cardExpYear,
              'code': i.cardCode,
            },
          if (i.identityFirstName != null ||
              i.identityLastName != null ||
              i.identityEmail != null ||
              i.identityPhone != null ||
              i.identityAddress != null ||
              i.identityCountry != null)
            'identity': {
              'firstName': i.identityFirstName,
              'lastName': i.identityLastName,
              'email': i.identityEmail,
              'phone': i.identityPhone,
              'address1': i.identityAddress,
              'country': i.identityCountry,
            },
          'fields': [
            {'name': '_ov_kind', 'value': i.kind.wireId, 'type': 0},
            if (i.ovIcon != null && i.ovIcon!.isNotEmpty)
              {'name': '_ov_icon', 'value': i.ovIcon, 'type': 0},
            if (i.allowSubdomain)
              {'name': '_ov_allow_subdomain', 'value': '1', 'type': 0},
            for (final f in i.customFields)
              {'name': f.name, 'value': f.value, 'type': f.type},
          ],
        };
      }).toList(),
    });
    final bridge = RustCryptoBridge.instance;
    final rng = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final saltB64 = base64Encode(saltBytes);
    final email = ref.read(authStateProvider).email;
    final userId = email.isNotEmpty ? email : 'local-user';
    const kdf = 0;
    const kdfIterations = 200000;
    final keyB64 = await bridge.deriveMasterKeyB64Async(
      password: backupPassword,
      email: 'ovbk-v1',
      kdf: kdf,
      kdfIterations: kdfIterations,
      saltB64: saltB64,
    );
    final res = await bridge.callAsync('encrypt_backup_payload', {
      'plaintextB64': base64Encode(utf8.encode(payloadJson)),
      'keyB64': keyB64,
      'userId': userId,
    });
    return jsonEncode({
      'format': 'ovbk-v1',
      'version': 2,
      'kdf': kdf,
      'kdfIterations': kdfIterations,
      'saltB64': saltB64,
      'userId': userId,
      'envelopeB64': res['envelopeB64'],
    });
  }

  /// Imports Bitwarden JSON export (or OpenVault v2 items) into active vault.
  int importBitwardenJson(String rawJson) {
    final items = _parseImportItems(rawJson);
    for (final item in items) {
      upsertItem(item);
    }
    return items.length;
  }

  /// Parses a plaintext Bitwarden/OpenVault export (`items`, or the
  /// extension's `ciphers`) into vault items with fresh ids, so a
  /// restore merges copies instead of overwriting current ciphers.
  List<VaultItem> _parseImportItems(String rawJson) {
    _isDemoSeeded = false;
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return const [];
    final ciphers =
        decoded['items'] as List<dynamic>? ??
        decoded['ciphers'] as List<dynamic>? ??
        const [];
    final parsed = <VaultItem>[];
    for (final raw in ciphers) {
      if (raw is! Map<String, dynamic>) continue;
      final type = (raw['type'] as num?)?.toInt() ?? 1;
      final login = raw['login'] as Map<String, dynamic>?;
      final card = raw['card'] as Map<String, dynamic>?;
      final identity = raw['identity'] as Map<String, dynamic>?;
      final fieldsRaw = raw['fields'] as List<dynamic>? ?? const [];
      String? ovKind;
      String? ovIcon;
      var allowSubdomain = false;
      final customFields = <VaultCustomField>[];
      for (final f in fieldsRaw) {
        if (f is Map<String, dynamic>) {
          final k = f['name']?.toString() ?? '';
          final v = f['value']?.toString() ?? '';
          if (k == '_ov_kind') {
            ovKind = v;
          } else if (k == '_ov_icon') {
            ovIcon = v;
          } else if (k == '_ov_allow_subdomain') {
            allowSubdomain = v == '1' || v.toLowerCase() == 'true';
          } else if (k.isNotEmpty) {
            customFields.add(
              VaultCustomField(
                name: k,
                value: v,
                type: (f['type'] as num?)?.toInt() ?? 0,
              ),
            );
          }
        }
      }
      final kind = VaultItemKind.resolve(cipherType: type, ovKind: ovKind);
      final uris = (login?['uris'] as List<dynamic>? ?? const [])
          .map(
            (u) => u is Map<String, dynamic>
                ? u['uri']?.toString() ?? ''
                : u.toString(),
          )
          .where((u) => u.isNotEmpty)
          .toList();
      parsed.add(
        VaultItem(
          id: '',
          kind: kind,
          name: (raw['name'] ?? 'Imported Item').toString(),
          folderId: raw['folderId']?.toString(),
          notes: raw['notes']?.toString(),
          favorite: raw['favorite'] == true,
          username: login?['username']?.toString(),
          password: login?['password']?.toString(),
          totp: login?['totp']?.toString(),
          uris: uris,
          cardHolderName: card?['cardholderName']?.toString(),
          cardNumber: card?['number']?.toString(),
          cardBrand: card?['brand']?.toString(),
          cardExpMonth: card?['expMonth']?.toString(),
          cardExpYear: card?['expYear']?.toString(),
          cardCode: card?['code']?.toString(),
          identityFirstName: identity?['firstName']?.toString(),
          identityLastName: identity?['lastName']?.toString(),
          identityEmail: identity?['email']?.toString(),
          identityPhone: identity?['phone']?.toString(),
          identityAddress: identity?['address1']?.toString(),
          identityCountry: identity?['country']?.toString(),
          customFields: customFields,
          ovIcon: ovIcon,
          allowSubdomain: allowSubdomain,
        ),
      );
    }
    return parsed;
  }

  /// Restores [items] as new ciphers, pushing each to the server when
  /// signed in remotely (a local-only restore would be wiped by the
  /// next full sync). Folder ids are remapped by folder name through
  /// [folderNamesById]; unknown folders land unfiled rather than
  /// pointing at a folder id from another vault.
  Future<({bool ok, int importedCount, String? error})> _restoreItems(
    List<VaultItem> items, {
    Map<String, String> folderNamesById = const {},
  }) async {
    if (items.isEmpty) {
      return (ok: false, importedCount: 0, error: 'No items found');
    }
    final folderIdByName = <String, String>{
      for (final f in state.folders) f.name.trim().toLowerCase(): f.id,
    };
    var restored = 0;
    for (final item in items) {
      final folderName = folderNamesById[item.folderId]?.trim().toLowerCase();
      final mappedFolderId = folderName == null
          ? null
          : folderIdByName[folderName];
      final draft = item.copyWith(
        id: '',
        folderId: mappedFolderId,
        clearFolder: mappedFolderId == null,
        clearDeletedDate: true,
      );
      final saved = await syncUpsertItem(draft);
      if (saved == null) {
        return (
          ok: false,
          importedCount: restored,
          error: restored == 0
              ? 'Restore failed — check connection and sign-in'
              : 'Restored $restored of ${items.length} items, then sync failed',
        );
      }
      restored++;
    }
    return (ok: true, importedCount: restored, error: null);
  }

  Map<String, String> _folderNamesById(dynamic foldersRaw) {
    final names = <String, String>{};
    if (foldersRaw is List) {
      for (final f in foldersRaw) {
        if (f is Map && f['id'] != null && f['name'] != null) {
          names[f['id'].toString()] = f['name'].toString();
        }
      }
    }
    return names;
  }

  /// Restores a downloaded/picked backup file of any supported kind:
  /// app `.ovbk` (ovbk-v1 JSON envelope, backup-password protected),
  /// binary OVBK v1 (client-encrypted, unlocked-vault key), a server
  /// zero-knowledge snapshot JSON, or a plaintext Bitwarden `.json`
  /// export. [ovbkUserId] is the AAD user id for binary envelopes
  /// (parsed from the server backup key when restoring from R2).
  Future<({bool ok, int importedCount, String? error})> importBackupBytes(
    Uint8List bytes,
    String backupPassword, {
    String? ovbkUserId,
  }) async {
    if (bytes.isEmpty) {
      return (ok: false, importedCount: 0, error: 'Backup file is empty');
    }
    if (bytes.length > 25 * 1024 * 1024) {
      return (
        ok: false,
        importedCount: 0,
        error: 'Backup file is larger than 25 MB',
      );
    }
    // Binary OVBK v1 envelope: "OVBK" || 0x01 || 0x01 || IV || ct.
    if (bytes.length > 6 &&
        bytes[0] == 0x4f &&
        bytes[1] == 0x56 &&
        bytes[2] == 0x42 &&
        bytes[3] == 0x4b) {
      return _restoreBinaryOvbk(bytes, ovbkUserId: ovbkUserId);
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } catch (_) {
      return (
        ok: false,
        importedCount: 0,
        error: 'Unsupported backup file format',
      );
    }
    return _restoreBackupText(text, backupPassword);
  }

  Future<({bool ok, int importedCount, String? error})> _restoreBinaryOvbk(
    Uint8List bytes, {
    String? ovbkUserId,
  }) async {
    final auth = ref.read(authStateProvider.notifier);
    final userKeyB64 = auth.userKeyB64;
    if (userKeyB64 == null || userKeyB64.isEmpty) {
      return (
        ok: false,
        importedCount: 0,
        error: 'Unlock the vault before restoring this backup',
      );
    }
    // deriveVaultBackupKey (crypto-core): HKDF-Expand-SHA256 over the
    // encKey half of the 64-byte user key, info "OVBK:v1:user-key".
    final userKey = base64Decode(userKeyB64);
    if (userKey.length < 32) {
      return (ok: false, importedCount: 0, error: 'Vault key unavailable');
    }
    final backupKey = crypto.Hmac(
      crypto.sha256,
      userKey.sublist(0, 32),
    ).convert([...utf8.encode('OVBK:v1:user-key'), 0x01]).bytes;
    final email = ref.read(authStateProvider).email;
    final candidates = <String>{
      if (ovbkUserId != null && ovbkUserId.isNotEmpty) ovbkUserId,
      if (email.isNotEmpty) email,
      'local-user',
    };
    for (final userId in candidates) {
      try {
        final dec = await RustCryptoBridge.instance.callAsync(
          'decrypt_backup_payload',
          {
            'envelopeB64': base64Encode(bytes),
            'keyB64': base64Encode(backupKey),
            'userId': userId,
          },
        );
        final plainB64 = dec['plaintextB64']?.toString() ?? '';
        if (plainB64.isEmpty) continue;
        final innerJson = utf8.decode(base64Decode(plainB64));
        return await _restoreBackupText(innerJson, '');
      } catch (_) {
        continue;
      }
    }
    return (
      ok: false,
      importedCount: 0,
      error: 'Could not decrypt this OVBK backup with the unlocked vault',
    );
  }

  Future<({bool ok, int importedCount, String? error})> _restoreBackupText(
    String rawJson,
    String backupPassword,
  ) async {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        return (ok: false, importedCount: 0, error: 'Invalid backup JSON');
      }
      if (decoded['format'] == 'ovbk-v1' && decoded['envelopeB64'] != null) {
        if (backupPassword.trim().length < 8) {
          return (
            ok: false,
            importedCount: 0,
            error: 'Backup password must be at least 8 characters',
          );
        }
        final saltB64 = decoded['saltB64']?.toString() ?? '';
        if (saltB64.isEmpty) {
          return (
            ok: false,
            importedCount: 0,
            error: 'Legacy OVBK without password salt is unsupported',
          );
        }
        final bridge = RustCryptoBridge.instance;
        final kdf = (decoded['kdf'] as num?)?.toInt() ?? 0;
        final kdfIterations =
            (decoded['kdfIterations'] as num?)?.toInt() ?? 200000;
        final kdfMemory = (decoded['kdfMemory'] as num?)?.toInt();
        final kdfParallelism = (decoded['kdfParallelism'] as num?)?.toInt();
        final userId = decoded['userId']?.toString() ?? 'local-user';
        final keyB64 = await bridge.deriveMasterKeyB64Async(
          password: backupPassword,
          email: 'ovbk-v1',
          kdf: kdf,
          kdfIterations: kdfIterations,
          kdfMemory: kdfMemory,
          kdfParallelism: kdfParallelism,
          saltB64: saltB64,
        );
        late final Map<String, dynamic> dec;
        try {
          dec = await bridge.callAsync('decrypt_backup_payload', {
            'envelopeB64': decoded['envelopeB64'].toString(),
            'keyB64': keyB64,
            'userId': userId,
          });
        } catch (_) {
          return (
            ok: false,
            importedCount: 0,
            error: 'Wrong backup password or corrupted OVBK file',
          );
        }
        final plainB64 = dec['plaintextB64']?.toString() ?? '';
        if (plainB64.isEmpty) {
          return (
            ok: false,
            importedCount: 0,
            error: 'Wrong backup password or corrupted OVBK file',
          );
        }
        final innerJson = utf8.decode(base64Decode(plainB64));
        final inner = jsonDecode(innerJson);
        return await _restoreItems(
          _parseImportItems(innerJson),
          folderNamesById: inner is Map<String, dynamic>
              ? _folderNamesById(inner['folders'])
              : const {},
        );
      }
      if (decoded['format'] == 'openvault-zero-knowledge-snapshot') {
        return await _restoreServerSnapshot(decoded);
      }
      // Plaintext Bitwarden/OpenVault JSON export.
      return await _restoreItems(
        _parseImportItems(rawJson),
        folderNamesById: _folderNamesById(decoded['folders']),
      );
    } catch (e) {
      return (ok: false, importedCount: 0, error: e.toString());
    }
  }

  /// Restores a server R2 snapshot: ciphers/folders are still
  /// Bitwarden-encrypted with the account user key, so they decrypt
  /// locally with the unlocked vault key and merge as new ciphers.
  Future<({bool ok, int importedCount, String? error})> _restoreServerSnapshot(
    Map<String, dynamic> snapshot,
  ) async {
    final auth = ref.read(authStateProvider.notifier);
    final userKeyB64 = auth.userKeyB64;
    if (userKeyB64 == null || userKeyB64.isEmpty) {
      return (
        ok: false,
        importedCount: 0,
        error: 'Unlock the vault before restoring this backup',
      );
    }
    final folderNames = <String, String>{};
    final foldersRaw = snapshot['folders'] as List<dynamic>? ?? const [];
    for (final f in foldersRaw) {
      if (f is Map<String, dynamic>) {
        try {
          final folder = decryptVaultFolder(f, userKeyB64);
          folderNames[folder.id] = folder.name;
        } catch (_) {}
      }
    }
    final items = <VaultItem>[];
    final ciphersRaw = snapshot['ciphers'] as List<dynamic>? ?? const [];
    for (final c in ciphersRaw) {
      if (c is! Map<String, dynamic>) continue;
      if (c['deletedDate'] != null) continue;
      try {
        items.add(decryptVaultItem(c, userKeyB64));
      } catch (_) {}
    }
    if (items.isEmpty) {
      return (
        ok: false,
        importedCount: 0,
        error: 'No items could be decrypted from this backup',
      );
    }
    return _restoreItems(items, folderNamesById: folderNames);
  }

  Future<({bool ok, int importedCount, String? error})> importEncryptedBackup(
    String rawJson,
    String backupPassword,
  ) {
    return importBackupBytes(
      Uint8List.fromList(utf8.encode(rawJson)),
      backupPassword,
    );
  }

  bool _failIfRemoteSessionExpired() {
    final authState = ref.read(authStateProvider);
    final auth = ref.read(authStateProvider.notifier);
    if (authState.isAuthenticated &&
        isRemoteServerUrl(authState.serverUrl) &&
        !auth.isRemoteAuthenticated) {
      state = state.copyWith(syncStatus: 'Session expired — sign in again');
      return true;
    }
    return false;
  }

  /// Ensures Công việc / Tài chính / Cá nhân exist exactly once.
  /// Remote: renames an alias folder (e.g. Personal) in place via
  /// PUT /api/folders/:id and creates only truly missing folders via
  /// POST /api/folders, both E2EE-encrypted. Runs once per session and
  /// only after a full (non-delta) sync, when [folders] is authoritative,
  /// so it can never duplicate a folder that simply was not in a delta.
  Future<List<VaultFolder>> _ensureDefaultFolders(
    List<VaultFolder> folders,
  ) async {
    if (_defaultFoldersEnsured) return folders;
    _defaultFoldersEnsured = true;
    final auth = ref.read(authStateProvider.notifier);
    var result = [...folders];
    try {
      for (final entry in _defaultFolderAliases.entries) {
        final canonical = entry.key;
        final aliases = entry.value;
        final existing = result
            .where((f) => aliases.contains(f.name.trim().toLowerCase()))
            .firstOrNull;
        if (existing == null) {
          if (auth.isRemoteAuthenticated) {
            final userKey = auth.userKeyB64!;
            final res = await auth.api.createFolder(
              encryptFolderName(canonical, userKey),
            );
            result.add(decryptVaultFolder(res, userKey));
          } else {
            result.add(VaultFolder(id: _newId(), name: canonical));
          }
        } else if (existing.name != canonical) {
          if (auth.isRemoteAuthenticated) {
            final userKey = auth.userKeyB64!;
            final res = await auth.api.updateFolder(
              existing.id,
              encryptFolderName(canonical, userKey),
            );
            final renamed = decryptVaultFolder(res, userKey);
            result = [
              for (final f in result) f.id == existing.id ? renamed : f,
            ];
          } else {
            result = [
              for (final f in result)
                f.id == existing.id
                    ? VaultFolder(
                        id: f.id,
                        name: canonical,
                        revisionDate: f.revisionDate,
                      )
                    : f,
            ];
          }
        }
      }
    } catch (_) {
      // Folder seeding must never fail sync or lose vault data; retry
      // on the next full sync.
      _defaultFoldersEnsured = false;
      return folders;
    }
    return result;
  }

  Future<bool> triggerSyncNow() async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      final now = DateTime.now();
      final hh = now.hour.toString().padLeft(2, '0');
      final mm = now.minute.toString().padLeft(2, '0');
      final folders = await _ensureDefaultFolders(state.folders);
      state = state.copyWith(folders: folders, syncStatus: 'Local $hh:$mm');
      syncAutofillSnapshot();
      return true;
    }

    state = state.copyWith(syncStatus: 'Syncing...');
    try {
      final userKey = auth.userKeyB64!;
      final payload = await auth.api.syncVault(since: state.lastSyncedAt);
      final isDelta = payload['delta'] == true;

      final foldersRaw = (payload['folders'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();
      final ciphersRaw = (payload['ciphers'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();

      // One undecryptable folder/cipher (legacy or corrupt optional
      // fields) must not fail the whole sync and lock the user out
      // at login; skip it, log only its id, keep the rest. The raw
      // cipher stays untouched on the server.
      final decFolders = <VaultFolder>[];
      for (final f in foldersRaw) {
        try {
          decFolders.add(decryptVaultFolder(f, userKey));
        } catch (e) {
          debugPrint('Sync: skipped folder ${f['id']}: $e');
        }
      }
      final decItems = <VaultItem>[];
      var skippedCiphers = 0;
      for (final c in ciphersRaw) {
        try {
          decItems.add(decryptVaultItem(c, userKey));
        } catch (e) {
          skippedCiphers++;
          debugPrint('Sync: skipped cipher ${c['id']}: $e');
        }
      }
      if (skippedCiphers > 0) {
        debugPrint('Sync: $skippedCiphers cipher(s) skipped');
      }

      List<VaultFolder> nextFolders;
      List<VaultItem> nextItems;
      if (!isDelta) {
        nextFolders = decFolders;
        nextItems = decItems;
      } else {
        final deletedFolderIds =
            (payload['hardDeletedFolderIds'] as List<dynamic>? ?? const [])
                .map((e) => e.toString())
                .toSet();
        final deletedCipherIds =
            (payload['hardDeletedCipherIds'] as List<dynamic>? ?? const [])
                .map((e) => e.toString())
                .toSet();

        final folderMap = {
          for (final f in state.folders)
            if (!deletedFolderIds.contains(f.id)) f.id: f,
        };
        for (final f in decFolders) {
          folderMap[f.id] = f;
        }
        nextFolders = folderMap.values.toList(growable: false);

        final itemMap = {
          for (final i in state.items)
            if (!deletedCipherIds.contains(i.id)) i.id: i,
        };
        for (final i in decItems) {
          itemMap[i.id] = i;
        }
        nextItems = itemMap.values.toList(growable: false);
      }

      // Legacy E2EE profile sync: avatar + display name live in a hidden
      // secure-note cipher, not Gravatar/server profile.
      bool isProfileItem(VaultItem i) =>
          i.name == '__openvault_profile__' ||
          i.customFields.any(
            (f) =>
                f.name == '_ov_account_avatar' ||
                f.name == '_ov_account_profile',
          );
      final profileItems = nextItems.where(isProfileItem).toList()
        ..sort(
          (a, b) => (b.revisionDate ?? '').compareTo(a.revisionDate ?? ''),
        );
      if (profileItems.isNotEmpty) {
        final p = profileItems.first;
        String? field(String n) {
          for (final f in p.customFields) {
            if (f.name == n) return f.value;
          }
          return null;
        }

        String? syncedName;
        String? syncedUsername;
        final profileJson = field('_ov_account_profile');
        if (profileJson != null && profileJson.trim().isNotEmpty) {
          try {
            final decoded = jsonDecode(profileJson);
            if (decoded is Map) {
              syncedName = decoded['displayName']?.toString();
              syncedUsername = decoded['username']?.toString();
            }
          } catch (_) {}
        }
        await auth.applySyncedProfile(
          avatarBase64: field('_ov_account_avatar'),
          displayName: syncedName,
          username: syncedUsername,
        );
      }
      nextItems = nextItems
          .where((i) => !isProfileItem(i))
          .toList(growable: false);

      final now = DateTime.now();
      final hh = now.hour.toString().padLeft(2, '0');
      final mm = now.minute.toString().padLeft(2, '0');
      final revDate = payload['serverRevisionDate']?.toString();
      _isDemoSeeded = false;
      state = state.copyWith(
        folders: nextFolders,
        items: nextItems,
        lastSyncedAt: (revDate != null && revDate.isNotEmpty)
            ? revDate
            : DateTime.now().toUtc().toIso8601String(),
        syncStatus: 'Synced $hh:$mm',
      );
      syncAutofillSnapshot();
      if (!isDelta) {
        final ensured = await _ensureDefaultFolders(nextFolders);
        if (!identical(ensured, nextFolders)) {
          state = state.copyWith(folders: ensured);
        }
      }
      return true;
    } catch (e, st) {
      // Never swallow the real reason: logcat + syncStatus carry it,
      // so a login failure is diagnosable instead of a generic
      // 'check your network'.
      debugPrint('Sync failed: $e\n$st');
      state = state.copyWith(syncStatus: 'Sync error: $e');
      return false;
    }
  }

  /// Creates or updates a cipher on the remote backend (when connected) with
  /// E2EE encryption and 409 conflict detection. Never fakes success on error
  /// and never silently falls back to local RAM when a remote server is configured.
  Future<VaultItem?> syncUpsertItem(VaultItem draft) async {
    if (_failIfRemoteSessionExpired()) return null;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      return upsertItem(draft);
    }

    try {
      final userKey = auth.userKeyB64!;
      final encrypted = encryptVaultItem(draft, userKey);
      final Map<String, dynamic> res;
      if (draft.id.isEmpty) {
        res = await auth.api.createCipher(encrypted);
      } else {
        res = await auth.api.updateCipher(
          draft.id,
          encrypted,
          expectedRevisionDate: draft.revisionDate,
        );
      }
      final saved = decryptVaultItem(res, userKey);
      final list = List<VaultItem>.from(state.items);
      final idx = list.indexWhere((i) => i.id == saved.id);
      if (idx >= 0) {
        list[idx] = saved;
      } else {
        list.insert(0, saved);
      }
      state = state.copyWith(items: list, syncStatus: 'Synced');
      syncAutofillSnapshot();
      return saved;
    } on SyncConflictException catch (e) {
      final userKey = auth.userKeyB64!;
      final serverItem = decryptVaultItem(e.serverCipher, userKey);
      addConflict(
        VaultConflict(
          itemId: draft.id,
          localVersion: draft,
          serverVersion: serverItem,
          serverRevisionDate: e.serverRevisionDate,
        ),
      );
      state = state.copyWith(syncStatus: 'Conflict (409)');
      return null;
    } catch (e) {
      state = state.copyWith(syncStatus: 'Sync error: $e');
      return null;
    }
  }

  Future<bool> syncSoftDelete(String id) async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      softDelete(id);
      return true;
    }
    try {
      await auth.api.softDeleteCipher(id);
      softDelete(id);
      state = state.copyWith(syncStatus: 'Synced');
      return true;
    } catch (e) {
      state = state.copyWith(syncStatus: 'Sync error: $e');
      return false;
    }
  }

  Future<bool> syncRestore(String id) async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      restore(id);
      return true;
    }
    try {
      await auth.api.restoreCipher(id);
      restore(id);
      state = state.copyWith(syncStatus: 'Synced');
      return true;
    } catch (e) {
      state = state.copyWith(syncStatus: 'Sync error: $e');
      return false;
    }
  }

  Future<bool> syncPurge(String id) async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      purge(id);
      return true;
    }
    try {
      await auth.api.deleteCipherPermanently(id);
      purge(id);
      state = state.copyWith(syncStatus: 'Synced');
      return true;
    } catch (e) {
      state = state.copyWith(syncStatus: 'Sync error: $e');
      return false;
    }
  }

  Future<VaultFolder?> syncCreateFolder(String name) async {
    if (_failIfRemoteSessionExpired()) return null;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      return createFolder(name);
    }
    try {
      final userKey = auth.userKeyB64!;
      final res = await auth.api.createFolder(encryptFolderName(name, userKey));
      final folder = decryptVaultFolder(res, userKey);
      state = state.copyWith(
        folders: [...state.folders, folder],
        syncStatus: 'Synced',
      );
      return folder;
    } catch (e) {
      state = state.copyWith(syncStatus: 'Sync error: $e');
      return null;
    }
  }

  Future<bool> syncRenameFolder(String id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return false;
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      state = state.copyWith(
        folders: [
          for (final f in state.folders)
            f.id == id
                ? VaultFolder(
                    id: f.id,
                    name: clean,
                    revisionDate: f.revisionDate,
                  )
                : f,
        ],
      );
      return true;
    }
    try {
      final userKey = auth.userKeyB64!;
      final res = await auth.api.updateFolder(
        id,
        encryptFolderName(clean, userKey),
      );
      final renamed = decryptVaultFolder(res, userKey);
      state = state.copyWith(
        folders: [for (final f in state.folders) f.id == id ? renamed : f],
        syncStatus: 'Synced',
      );
      return true;
    } catch (e) {
      state = state.copyWith(syncStatus: 'Sync error: $e');
      return false;
    }
  }

  Future<bool> syncDeleteFolder(String id) async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    void applyLocal() {
      state = state.copyWith(
        folders: state.folders.where((f) => f.id != id).toList(),
        // Deleting a folder never deletes its items: they become
        // unfiled, matching the server (folder_id = NULL).
        items: [
          for (final i in state.items)
            i.folderId == id ? i.copyWith(clearFolder: true) : i,
        ],
        syncStatus: 'Synced',
      );
    }

    if (!auth.isRemoteAuthenticated) {
      applyLocal();
      return true;
    }
    try {
      await auth.api.deleteFolder(id);
      applyLocal();
      return true;
    } catch (e) {
      state = state.copyWith(syncStatus: 'Sync error: $e');
      return false;
    }
  }

  Future<bool> syncToggleFavorite(String id) async {
    final item = findById(id);
    if (item == null) return false;
    final saved = await syncUpsertItem(item.copyWith(favorite: !item.favorite));
    return saved != null;
  }

  Future<bool> refreshDevices() async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) return true;
    try {
      final rows = await auth.api.listDevices();
      final currentDevId = auth.api.deviceIdentifier;
      final realDeviceName = await NativeAndroidBridge.getDeviceName();
      final mapped = rows
          .map((r) {
            final isCurrent =
                r['isCurrent'] == true ||
                (r['deviceId'] != null &&
                    r['deviceId'].toString() == currentDevId);
            var label = (r['deviceLabel'] ?? r['deviceName'] ?? 'Device')
                .toString();
            // Sessions created before real device names were sent
            // carry the generic label; show this phone's real name
            // for the current session instead.
            if (isCurrent &&
                realDeviceName != null &&
                realDeviceName.isNotEmpty &&
                (label == 'OpenVault Android' || label == 'Device')) {
              label = realDeviceName;
            }
            return DeviceSession(
              id: (r['sessionId'] ?? r['id'] ?? '').toString(),
              deviceLabel: label,
              createdAt: (r['createdAt'] ?? '').toString(),
              lastUsedAt: (r['lastUsedAt'] ?? r['createdAt'] ?? '').toString(),
              isCurrent: isCurrent,
            );
          })
          .where((d) => d.id.isNotEmpty)
          .toList(growable: false);
      state = state.copyWith(devices: mapped, syncStatus: 'Synced');
      return true;
    } catch (e) {
      state = state.copyWith(syncStatus: 'Device sync error: $e');
      return false;
    }
  }

  Future<bool> syncRevokeDevice(String deviceId) async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      revokeDevice(deviceId);
      return true;
    }
    try {
      await auth.api.revokeDevice(deviceId);
      revokeDevice(deviceId);
      return true;
    } catch (e) {
      state = state.copyWith(syncStatus: 'Device revoke error: $e');
      return false;
    }
  }

  Future<bool> syncRevokeAllOtherDevices() async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      revokeAllOtherDevices();
      return true;
    }
    final others = state.devices.where((d) => !d.isCurrent).toList();
    final revokedIds = <String>{};
    Object? firstError;
    for (final dev in others) {
      try {
        await auth.api.revokeDevice(dev.id);
        revokedIds.add(dev.id);
      } catch (e) {
        firstError ??= e;
      }
    }
    if (revokedIds.isNotEmpty) {
      state = state.copyWith(
        devices: state.devices
            .where((d) => d.isCurrent || !revokedIds.contains(d.id))
            .toList(growable: false),
      );
    }
    if (firstError != null) {
      state = state.copyWith(syncStatus: 'Device revoke error: $firstError');
      return false;
    }
    state = state.copyWith(syncStatus: 'Synced');
    return true;
  }

  final Set<String> _breachedItemIds = <String>{};

  /// SHA-256 of breached item ids, persisted so the previous scan's
  /// results survive restarts without storing raw ids (or any secret)
  /// on disk. Matching hashes the live item id the same way.
  final Set<String> _breachedItemIdHashes = <String>{};

  /// Logins whose domain matched the public phishing list in the
  /// last scan. Matching is 100% local: the app downloads the
  /// generic list from the user's server and compares vault
  /// domains on-device — no domain/URL/password (or hash of one)
  /// ever leaves the phone for this check.
  final Set<String> _phishingItemIds = <String>{};

  /// SHA-256 of phishing-matched item ids, persisted like the
  /// breached hashes so the previous scan shows by default.
  final Set<String> _phishingItemIdHashes = <String>{};

  /// True only when a scan actually downloaded and matched the
  /// phishing list (this session or a restored snapshot that
  /// includes it). Before that the UI shows a dash, never 0.
  bool _watchtowerPhishingScanned = false;
  bool _watchtowerScanDueFlag = false;

  static String _breachedIdHash(String id) =>
      crypto.sha256.convert(utf8.encode(id)).toString();
  final Set<String> _passkeySupportedDomains = <String>{};
  final Set<String> _totpSupportedDomains = <String>{};
  String? _securityIndexEtag;
  bool _watchtowerRemoteScanned = false;
  DateTime? _watchtowerLastScanAt;
  bool _watchtowerScanStateLoaded = false;

  /// True when Watchtower has remote results to show: either a scan
  /// ran this session or a previous scan's snapshot was restored, so
  /// the UI can tell "0 breached" apart from "not scanned yet".
  bool get watchtowerRemoteScanned => _watchtowerRemoteScanned;

  /// True when the phishing category has real results to show
  /// (scanned this session or restored from the previous scan).
  bool get watchtowerPhishingScanned => _watchtowerPhishingScanned;

  /// When the last successful remote scan finished. Persisted across
  /// screen visits and app restarts, together with the scan snapshot
  /// (supported-domain lists + hashed breached ids, never secrets),
  /// so the comprehensive section defaults to the previous scan's
  /// results instead of "not scanned / no data".
  DateTime? get watchtowerLastScanAt => _watchtowerLastScanAt;

  /// Weekly Sunday schedule is due: the background worker left a due
  /// flag, or the last scan predates the most recent Sunday 09:00.
  /// A never-scanned vault is not auto-scanned; the first scan stays
  /// manual, then the Sunday cadence takes over.
  bool get watchtowerWeeklyScanDue {
    if (_watchtowerScanDueFlag) return true;
    final last = _watchtowerLastScanAt;
    if (last == null) return false;
    final now = DateTime.now();
    var sunday = DateTime(now.year, now.month, now.day, 9);
    sunday = sunday.subtract(Duration(days: now.weekday % 7));
    if (sunday.isAfter(now)) {
      sunday = sunday.subtract(const Duration(days: 7));
    }
    return last.isBefore(sunday);
  }

  Future<DateTime?> loadWatchtowerScanState() async {
    if (_watchtowerScanStateLoaded) return _watchtowerLastScanAt;
    _watchtowerScanStateLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final millis = prefs.getInt('ov_watchtower_last_scan_at');
      if (millis != null && _watchtowerLastScanAt == null) {
        _watchtowerLastScanAt = DateTime.fromMillisecondsSinceEpoch(millis);
      }
      _watchtowerScanDueFlag = prefs.getBool('ov_watchtower_scan_due') ?? false;
      // Builds before the snapshot existed persisted only the
      // timestamp. Without snapshot keys there are no previous
      // results to restore, so do not fake a scanned state with
      // zeros: mark due so Watchtower rescans once (when the
      // weekly toggle is on) and then persists a real snapshot.
      final hasSnapshot =
          prefs.containsKey('ov_watchtower_breached_hashes') &&
          prefs.containsKey('ov_watchtower_passkey_domains') &&
          prefs.containsKey('ov_watchtower_totp_domains');
      if (_watchtowerLastScanAt != null &&
          !hasSnapshot &&
          !_watchtowerRemoteScanned) {
        _watchtowerScanDueFlag = true;
      }
      // Snapshots from before the phishing check have no phishing
      // results: keep showing their other counts, show a dash for
      // phishing, and mark one rescan due so it fills in on the
      // next Watchtower visit (weekly toggle permitting).
      final hasPhishingSnapshot = prefs.containsKey(
        'ov_watchtower_phishing_hashes',
      );
      if (_watchtowerLastScanAt != null &&
          hasSnapshot &&
          !hasPhishingSnapshot &&
          !_watchtowerPhishingScanned) {
        _watchtowerScanDueFlag = true;
      }
      if (_watchtowerLastScanAt != null &&
          hasSnapshot &&
          !_watchtowerRemoteScanned) {
        _breachedItemIdHashes
          ..clear()
          ..addAll(
            prefs.getStringList('ov_watchtower_breached_hashes') ??
                const <String>[],
          );
        _passkeySupportedDomains
          ..clear()
          ..addAll(
            prefs.getStringList('ov_watchtower_passkey_domains') ??
                const <String>[],
          );
        _totpSupportedDomains
          ..clear()
          ..addAll(
            prefs.getStringList('ov_watchtower_totp_domains') ??
                const <String>[],
          );
        _securityIndexEtag = prefs.getString('ov_watchtower_index_etag');
        if (hasPhishingSnapshot) {
          _phishingItemIdHashes
            ..clear()
            ..addAll(
              prefs.getStringList('ov_watchtower_phishing_hashes') ??
                  const <String>[],
            );
          _watchtowerPhishingScanned = true;
        }
        _watchtowerRemoteScanned = true;
      }
    } catch (_) {}
    return _watchtowerLastScanAt;
  }

  /// Sign-out / account switch: drop the persisted previous-scan
  /// snapshot so the next account never sees this account's
  /// Watchtower results.
  Future<void> clearWatchtowerScanState() async {
    _breachedItemIds.clear();
    _breachedItemIdHashes.clear();
    _phishingItemIds.clear();
    _phishingItemIdHashes.clear();
    _watchtowerPhishingScanned = false;
    _passkeySupportedDomains.clear();
    _totpSupportedDomains.clear();
    _securityIndexEtag = null;
    _watchtowerRemoteScanned = false;
    _watchtowerLastScanAt = null;
    _watchtowerScanDueFlag = false;
    _watchtowerScanStateLoaded = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('ov_watchtower_last_scan_at');
      await prefs.remove('ov_watchtower_scan_due');
      await prefs.remove('ov_watchtower_breached_hashes');
      await prefs.remove('ov_watchtower_phishing_hashes');
      await prefs.remove('ov_watchtower_passkey_domains');
      await prefs.remove('ov_watchtower_totp_domains');
      await prefs.remove('ov_watchtower_index_etag');
    } catch (_) {}
  }

  Set<String> get passkeySupportedDomains =>
      Set<String>.unmodifiable(_passkeySupportedDomains);
  Set<String> get totpSupportedDomains =>
      Set<String>.unmodifiable(_totpSupportedDomains);

  /// Runs zero-knowledge Watchtower scan against
  /// `/api/directories/security-index`,
  /// `/api/watchtower/pwned-range/:prefix5` (k-anonymity: only the
  /// 5-char SHA-1 prefix leaves the device) and
  /// `/api/watchtower/phishing-domains` (generic public list
  /// downloaded and matched locally — no vault domain, URL,
  /// password, or hash of one is ever sent for the phishing check).
  Future<
    ({
      bool ok,
      bool ranRemote,
      int breachedCount,
      int phishingCount,
      int indexDomains,
      String? error,
    })
  >
  scanWatchtowerRemote() async {
    var res = await _scanWatchtowerRemoteOnce();
    if (!res.ok && (res.error ?? '').contains('ApiException(401)')) {
      final auth = ref.read(authStateProvider.notifier);
      if (await auth.api.refreshSession()) {
        res = await _scanWatchtowerRemoteOnce();
      }
    }
    return res;
  }

  Future<
    ({
      bool ok,
      bool ranRemote,
      int breachedCount,
      int phishingCount,
      int indexDomains,
      String? error,
    })
  >
  _scanWatchtowerRemoteOnce() async {
    if (_failIfRemoteSessionExpired()) {
      return (
        ok: false,
        ranRemote: false,
        breachedCount: _breachedItemIds.length,
        phishingCount: _phishingItemIds.length,
        indexDomains:
            _passkeySupportedDomains.length + _totpSupportedDomains.length,
        error: state.syncStatus,
      );
    }
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      _watchtowerLastScanAt = DateTime.now();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(
          'ov_watchtower_last_scan_at',
          _watchtowerLastScanAt!.millisecondsSinceEpoch,
        );
      } catch (_) {}
      return (
        ok: true,
        ranRemote: false,
        breachedCount: 0,
        phishingCount: 0,
        indexDomains: 0,
        error: null,
      );
    }
    try {
      var indexRes = await auth.api.fetchSecurityIndex(
        etag: _securityIndexEtag,
      );
      // A 304 with empty domain sets means the stored ETag came from a
      // snapshot we never actually parsed (older parser shape); refetch
      // unconditionally once so the index is not stuck empty forever.
      if (indexRes.notModified &&
          _passkeySupportedDomains.isEmpty &&
          _totpSupportedDomains.isEmpty) {
        indexRes = await auth.api.fetchSecurityIndex();
      }
      // Stage index results locally and commit only after every
      // category succeeds, so a failed scan never shows phantom
      // new counts that vanish (unpersisted) on the next visit.
      var stagedEtag = _securityIndexEtag;
      var stagedPasskeyDomains = _passkeySupportedDomains;
      var stagedTotpDomains = _totpSupportedDomains;
      if (!indexRes.notModified && indexRes.data != null) {
        stagedEtag = indexRes.etag;
        final data = indexRes.data!;
        // Backend snapshot shape (backend/src/services/directories.ts):
        // { twoFa: { domain: { methods: [...] } },
        //   passkeys: { domain: { passwordless, mfa } } }.
        // The legacy { domains: [...] } list shape is also accepted.
        // For 2FA only domains offering TOTP count: an SMS/U2F-only
        // domain must not flag a login as "missing TOTP".
        Set<String> domainsFrom(Object? raw, {bool totpOnly = false}) {
          final out = <String>{};
          if (raw is! Map) return out;
          final legacy = raw['domains'];
          if (legacy is List) {
            out.addAll(legacy.map((e) => e.toString().toLowerCase()));
            return out;
          }
          for (final entry in raw.entries) {
            final domain = entry.key.toString().toLowerCase();
            if (totpOnly && entry.value is Map) {
              final methods = (entry.value as Map)['methods'];
              if (methods is List &&
                  !methods.any((m) => m.toString().toLowerCase() == 'totp')) {
                continue;
              }
            }
            out.add(domain);
          }
          return out;
        }

        stagedPasskeyDomains = domainsFrom(data['passkeys']);
        stagedTotpDomains = domainsFrom(
          data['twoFa'] ?? data['tfa'],
          totpOnly: true,
        );
      }

      final bridge = RustCryptoBridge.instance;
      final logins = state.activeItems
          .where(
            (i) =>
                i.kind == VaultItemKind.login && (i.password ?? '').isNotEmpty,
          )
          .toList(growable: false);
      final prefixCache = <String, Set<String>>{};
      final breachedIds = <String>{};

      for (final item in logins) {
        final pw = item.password!;
        final split = bridge.sha1PrefixAndSuffix(pw);
        final prefix5 = split.prefix5.toUpperCase();
        final suffix35 = split.suffix35.toUpperCase();

        var pwnedSuffixes = prefixCache[prefix5];
        if (pwnedSuffixes == null) {
          final body = await auth.api.fetchPwnedRange(prefix5);
          pwnedSuffixes = <String>{};
          for (final line in body.split('\n')) {
            final parts = line.trim().split(':');
            if (parts.length >= 2 && (int.tryParse(parts[1]) ?? 0) > 0) {
              pwnedSuffixes.add(parts[0].trim().toUpperCase());
            }
          }
          prefixCache[prefix5] = pwnedSuffixes;
        }
        if (pwnedSuffixes.contains(suffix35)) {
          breachedIds.add(item.id);
        }
      }

      // Phishing: download the generic public list from the user's
      // server and match vault domains LOCALLY. Nothing about the
      // vault (domains, URLs, passwords, hashes) is sent out.
      // A failed/empty list aborts the scan via the catch below so
      // previous results stay and no fake "0 phishing" is recorded.
      final phishingRes = await auth.api.fetchPhishingDomains();
      final phishingDomains = <String>{};
      for (final line in phishingRes.body.split('\n')) {
        final domain = line.trim().toLowerCase();
        if (domain.isNotEmpty) phishingDomains.add(domain);
      }
      if (phishingDomains.length < 10000) {
        throw StateError(
          'Phishing list implausibly small '
          '(${phishingDomains.length} domains); scan aborted',
        );
      }
      final phishingIds = <String>{};
      for (final item in state.activeItems) {
        if (item.kind != VaultItemKind.login) continue;
        if (_itemMatchesPhishingList(item, phishingDomains)) {
          phishingIds.add(item.id);
        }
      }

      _securityIndexEtag = stagedEtag;
      _passkeySupportedDomains
        ..clear()
        ..addAll(stagedPasskeyDomains);
      _totpSupportedDomains
        ..clear()
        ..addAll(stagedTotpDomains);
      _phishingItemIds
        ..clear()
        ..addAll(phishingIds);
      _phishingItemIdHashes
        ..clear()
        ..addAll(phishingIds.map(_breachedIdHash));
      _watchtowerPhishingScanned = true;
      _breachedItemIds
        ..clear()
        ..addAll(breachedIds);
      _breachedItemIdHashes
        ..clear()
        ..addAll(breachedIds.map(_breachedIdHash));
      _watchtowerScanDueFlag = false;
      _watchtowerRemoteScanned = true;
      _watchtowerLastScanAt = DateTime.now();
      _watchtowerScanStateLoaded = true;
      await (() async {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt(
            'ov_watchtower_last_scan_at',
            _watchtowerLastScanAt!.millisecondsSinceEpoch,
          );
          await prefs.setBool('ov_watchtower_scan_due', false);
          await prefs.setStringList(
            'ov_watchtower_breached_hashes',
            _breachedItemIdHashes.toList(),
          );
          await prefs.setStringList(
            'ov_watchtower_phishing_hashes',
            _phishingItemIdHashes.toList(),
          );
          await prefs.setStringList(
            'ov_watchtower_passkey_domains',
            _passkeySupportedDomains.toList(),
          );
          await prefs.setStringList(
            'ov_watchtower_totp_domains',
            _totpSupportedDomains.toList(),
          );
          if (_securityIndexEtag != null) {
            await prefs.setString(
              'ov_watchtower_index_etag',
              _securityIndexEtag!,
            );
          }
        } catch (_) {}
      }());
      return (
        ok: true,
        ranRemote: true,
        breachedCount: breachedIds.length,
        phishingCount: phishingIds.length,
        indexDomains:
            _passkeySupportedDomains.length + _totpSupportedDomains.length,
        error: null,
      );
    } catch (e, st) {
      debugPrint('Watchtower scan failed: $e\n$st');
      return (
        ok: false,
        ranRemote: true,
        breachedCount: _breachedItemIds.length,
        phishingCount: _phishingItemIds.length,
        indexDomains:
            _passkeySupportedDomains.length + _totpSupportedDomains.length,
        error: e.toString(),
      );
    }
  }

  static bool _domainInSet(String? rawDomain, Set<String> set) {
    if (rawDomain == null || rawDomain.isEmpty || set.isEmpty) return false;
    final host = rawDomain.trim().toLowerCase();
    if (set.contains(host)) return true;
    for (final d in set) {
      if (host.endsWith('.$d')) return true;
    }
    return false;
  }

  /// Local phishing match for one host against the downloaded list
  /// (~390k domains): exact host, or the host is a subdomain of a
  /// listed domain. Label-suffix lookups only — O(labels), never a
  /// scan of the whole set. A listed subdomain (shared hosting)
  /// does NOT flag its parent domain.
  static bool _hostMatchesPhishingList(String host, Set<String> domains) {
    var candidate = host.trim().toLowerCase();
    if (candidate.endsWith('.')) {
      candidate = candidate.substring(0, candidate.length - 1);
    }
    if (candidate.startsWith('www.')) candidate = candidate.substring(4);
    while (candidate.contains('.')) {
      if (domains.contains(candidate)) return true;
      final dot = candidate.indexOf('.');
      candidate = candidate.substring(dot + 1);
      // Stop at the registrable domain (2 labels): never match a
      // bare public suffix like "com" or "co.uk" fragments.
      if (!candidate.contains('.')) break;
    }
    return false;
  }

  /// True when any of the item's saved URL hosts (or its primary
  /// domain fallback) is on the phishing list. Purely local.
  static bool _itemMatchesPhishingList(VaultItem item, Set<String> domains) {
    for (final uri in item.uris) {
      final parsed = Uri.tryParse(uri.contains('://') ? uri : 'https://$uri');
      final host = parsed?.host ?? '';
      if (host.isNotEmpty && _hostMatchesPhishingList(host, domains)) {
        return true;
      }
    }
    final primary = item.primaryDomain;
    return primary != null && _hostMatchesPhishingList(primary, domains);
  }

  /// [onlyItemIds] scopes the summary to one Home filter category;
  /// null means the whole vault (Tổng quan / Watchtower screen).
  WatchtowerSummary computeWatchtower({Set<String>? onlyItemIds}) {
    final bridge = RustCryptoBridge.instance;
    final settings = ref.read(appSettingsProvider);
    // Distinct active logins only: non-login kinds and trashed items never
    // count, and a duplicated sync entry must not double-count an account.
    final seenIds = <String>{};
    final logins = <VaultItem>[];
    for (final item in state.activeItems) {
      if (item.kind != VaultItemKind.login) continue;
      if (onlyItemIds != null && !onlyItemIds.contains(item.id)) continue;
      if (item.id.isNotEmpty && !seenIds.add(item.id)) continue;
      logins.add(item);
    }
    final findings = <WatchtowerFinding>[];

    // Reuse groups: non-empty password -> distinct logins sharing it.
    // Empty passwords are never grouped, so passwordless logins (e.g.
    // passkey-only) cannot look "reused" with each other.
    final passwordGroups = <String, Set<Object>>{};
    for (final item in logins) {
      final pw = item.password ?? '';
      if (pw.isNotEmpty) {
        passwordGroups
            .putIfAbsent(pw, () => <Object>{})
            .add(item.id.isNotEmpty ? item.id : item);
      }
    }

    // Rust FFI `classify_password_strength` returns
    // {'entropyBits': double, 'strength': 'Weak'|'Fair'|'Good'|'Strong'}.
    // There is no 'score'/'level' key: reading one defaulted every login
    // to 0 and flagged the whole vault weak. Weak means Rust 'Weak'
    // (<8 chars or <40 entropy bits); Fair and above are not flagged.
    final weakByPassword = <String, bool>{};
    bool isWeakPassword(String pw) {
      return weakByPassword.putIfAbsent(pw, () {
        try {
          final result = bridge.call('classify_password_strength', {
            'password': pw,
          });
          final level = result['strength']?.toString().toLowerCase();
          if (level != null && level.isNotEmpty) return level == 'weak';
          final bits = (result['entropyBits'] as num?)?.toDouble();
          return bits != null && bits < 40;
        } catch (_) {
          // Unknown strength is not weak: a bridge failure must not
          // flag the whole vault.
          return false;
        }
      });
    }

    int weakCount = 0;
    int reusedCount = 0;
    int breachedCount = 0;
    int phishingCount = 0;
    int missingTotpCount = 0;
    int missingPasskeyCount = 0;
    // Uncapped score: each login earns up to 100 points and loses
    // points only for its own issues (floored at 0 per login), then
    // the vault total is the plain sum. A bigger healthy vault
    // scores more; there is no fixed ceiling to hit.
    int scorePoints = 0;

    for (final item in logins) {
      var itemPenalty = 0;
      final pw = item.password ?? '';
      // Breached ids come from scanning non-empty passwords; a login whose
      // password was since cleared must not keep counting as breached.
      if (pw.isNotEmpty &&
          (_breachedItemIds.contains(item.id) ||
              _breachedItemIdHashes.contains(_breachedIdHash(item.id)))) {
        breachedCount++;
        itemPenalty += 80;
        findings.add(
          WatchtowerFinding(
            itemId: item.id,
            itemName: item.name,
            kind: WatchtowerIssueKind.breachedPassword,
            domain: item.primaryDomain,
          ),
        );
      }
      // Phishing: domain matched the public list in the last scan
      // (matched locally; see scanWatchtowerRemote). Only counted
      // when that check actually ran — unscanned stays a dash in
      // the UI, never a fake zero. Applies even without a password:
      // the saved site itself is the risk.
      if (_watchtowerPhishingScanned &&
          (_phishingItemIds.contains(item.id) ||
              _phishingItemIdHashes.contains(_breachedIdHash(item.id)))) {
        phishingCount++;
        itemPenalty += 80;
        findings.add(
          WatchtowerFinding(
            itemId: item.id,
            itemName: item.name,
            kind: WatchtowerIssueKind.phishingRisk,
            domain: item.primaryDomain,
          ),
        );
      }
      // Weak only when a password is present and classified weak;
      // a missing password is not a weak password.
      if (settings.watchtowerWeakAlerts &&
          pw.isNotEmpty &&
          isWeakPassword(pw)) {
        weakCount++;
        itemPenalty += 60;
        findings.add(
          WatchtowerFinding(
            itemId: item.id,
            itemName: item.name,
            kind: WatchtowerIssueKind.weakPassword,
            domain: item.primaryDomain,
          ),
        );
      }
      // Reused only when a non-empty password is shared by >1 distinct
      // login; empty passwords never form a group.
      if (settings.watchtowerReuseAlerts && pw.isNotEmpty) {
        final group = passwordGroups[pw];
        if (group != null && group.length > 1) {
          reusedCount++;
          itemPenalty += 50;
          findings.add(
            WatchtowerFinding(
              itemId: item.id,
              itemName: item.name,
              kind: WatchtowerIssueKind.reusedPassword,
              domain: item.primaryDomain,
              reusedCount: group.length,
            ),
          );
        }
      }
      // Missing TOTP only for a password login on a domain known to
      // support TOTP. An empty index (remote scan not run yet / local
      // mode) means support is unknown, not that every login is missing
      // 2FA; _domainInSet already returns false for an empty set.
      if (settings.watchtower2faAlerts && pw.isNotEmpty && !item.hasTotp) {
        if (_domainInSet(item.primaryDomain, _totpSupportedDomains)) {
          missingTotpCount++;
          itemPenalty += 20;
          findings.add(
            WatchtowerFinding(
              itemId: item.id,
              itemName: item.name,
              kind: WatchtowerIssueKind.missingTotp,
              domain: item.primaryDomain,
            ),
          );
        }
      }
      // Same rule as TOTP: only count missing passkey where the domain
      // is known to support passkeys, not for every login pre-scan.
      if (!item.hasPasskey &&
          _domainInSet(item.primaryDomain, _passkeySupportedDomains)) {
        missingPasskeyCount++;
        itemPenalty += 10;
        findings.add(
          WatchtowerFinding(
            itemId: item.id,
            itemName: item.name,
            kind: WatchtowerIssueKind.missingPasskey,
            domain: item.primaryDomain,
          ),
        );
      }
      scorePoints += max(0, 100 - itemPenalty);
    }

    return WatchtowerSummary(
      score: scorePoints,
      totalLogins: logins.length,
      weakCount: weakCount,
      reusedCount: reusedCount,
      breachedCount: breachedCount,
      phishingCount: phishingCount,
      missingTotpCount: missingTotpCount,
      missingPasskeyCount: missingPasskeyCount,
      findings: findings,
    );
  }
}

final vaultStateProvider = NotifierProvider<VaultNotifier, VaultState>(
  VaultNotifier.new,
);

class ClipboardCountdownState {
  const ClipboardCountdownState({
    this.label,
    this.remainingSeconds = 0,
    this.totalSeconds = 30,
  });

  final String? label;
  final int remainingSeconds;
  final int totalSeconds;

  bool get isActive => remainingSeconds > 0 && label != null;
}

class ClipboardCountdownNotifier extends Notifier<ClipboardCountdownState> {
  Timer? _timer;

  /// The notification toggles default ON, but Android 13+ still needs
  /// the runtime permission — if it was never granted the system
  /// silently drops the copy notification. Ask once per session, on
  /// the first copy, so the notification the user enabled can
  /// actually appear.
  bool _askedNotificationPermission = false;

  @override
  ClipboardCountdownState build() {
    ref.onDispose(() => _timer?.cancel());
    return const ClipboardCountdownState();
  }

  Future<void> copySensitive({
    required String label,
    required String value,
    int? seconds,
  }) async {
    final settings = ref.read(appSettingsProvider);
    final clearSecs = seconds ?? settings.clipboardClearSeconds;
    _timer?.cancel();
    if (!settings.clipboardAutoClearEnabled || clearSecs <= 0) {
      state = const ClipboardCountdownState();
    } else {
      state = ClipboardCountdownState(
        label: label,
        remainingSeconds: clearSecs,
        totalSeconds: clearSecs,
      );
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) async {
        if (!ref.mounted) {
          timer.cancel();
          return;
        }
        final next = state.remainingSeconds - 1;
        if (next <= 0) {
          timer.cancel();
          try {
            // Only wipe if the clip is still this secret; the user
            // may have copied something else during the countdown.
            final current = await Clipboard.getData(Clipboard.kTextPlain);
            if (current?.text == value) {
              await Clipboard.setData(const ClipboardData(text: ''));
            }
          } catch (_) {}
          if (ref.mounted) {
            state = const ClipboardCountdownState();
          }
        } else {
          state = ClipboardCountdownState(
            label: label,
            remainingSeconds: next,
            totalSeconds: clearSecs,
          );
        }
      });
    }
    try {
      await Clipboard.setData(ClipboardData(text: value));
    } catch (_) {}
    var notify =
        settings.clipboardBannerEnabled && settings.notificationsEnabled;
    if (notify && !_askedNotificationPermission) {
      _askedNotificationPermission = true;
      if (!await NativeAndroidBridge.areNotificationsEnabled()) {
        notify =
            await NativeAndroidBridge.requestNotificationPermission() ==
            'granted';
      }
    }
    await NativeAndroidBridge.copySensitive(
      label: label,
      value: value,
      seconds: settings.clipboardAutoClearEnabled ? clearSecs : 0,
      // Heads-up notification right on copy + one when the clear
      // fires (native receiver, works if the app is killed first);
      // follows both the clipboard-notification toggle and the
      // master notifications toggle.
      notifyOnClear: notify,
    );
  }

  Future<void> clearNow() async {
    _timer?.cancel();
    state = const ClipboardCountdownState();
    // Drop the pending native alarm too, or it would fire later and
    // could wipe (and notify about) whatever is copied next.
    await NativeAndroidBridge.cancelClipboardClear();
    try {
      await Clipboard.setData(const ClipboardData(text: ''));
    } catch (_) {}
  }
}

final clipboardCountdownProvider =
    NotifierProvider<ClipboardCountdownNotifier, ClipboardCountdownState>(
      ClipboardCountdownNotifier.new,
    );

class LocalBackupRecord {
  const LocalBackupRecord({
    required this.id,
    required this.fileName,
    required this.createdAtIso,
    required this.sizeBytes,
    required this.payload,
  });

  final String id;
  final String fileName;
  final String createdAtIso;
  final int sizeBytes;
  final String payload;
}

class AppSettingsState {
  const AppSettingsState({
    this.clipboardAutoClearEnabled = true,
    this.clipboardClearSeconds = 30,
    this.clipboardBannerEnabled = true,
    this.showFavicons = true,
    this.watchtowerWeakAlerts = true,
    this.watchtowerReuseAlerts = true,
    this.watchtower2faAlerts = true,
    this.watchtowerWeeklySundayScan = true,
    this.startTab = 'home',
    this.hapticsEnabled = true,
    this.notificationsEnabled = true,
    this.breachAlertsEnabled = true,
    this.newDeviceAlertsEnabled = true,
    this.auditCadence = 'monthly',
    this.expiryAlertsEnabled = true,
    this.expiryLeadDays = 30,
    this.trashPurgeReminder = true,
    this.hideSensitiveLockScreen = true,
    this.quietHoursEnabled = false,
    this.wifiOnlySync = false,
    this.allowScreenshots = false,
    this.localBackups = const <LocalBackupRecord>[],
  });

  final bool clipboardAutoClearEnabled;
  final int clipboardClearSeconds;
  final bool clipboardBannerEnabled;
  final bool showFavicons;
  final bool watchtowerWeakAlerts;
  final bool watchtowerReuseAlerts;
  final bool watchtower2faAlerts;
  final bool watchtowerWeeklySundayScan;
  final String startTab;
  final bool hapticsEnabled;
  final bool notificationsEnabled;
  final bool breachAlertsEnabled;
  final bool newDeviceAlertsEnabled;
  final String auditCadence;
  final bool expiryAlertsEnabled;
  final int expiryLeadDays;
  final bool trashPurgeReminder;
  final bool hideSensitiveLockScreen;
  final bool quietHoursEnabled;
  final bool wifiOnlySync;
  final bool allowScreenshots;
  final List<LocalBackupRecord> localBackups;

  AppSettingsState copyWith({
    bool? clipboardAutoClearEnabled,
    int? clipboardClearSeconds,
    bool? clipboardBannerEnabled,
    bool? showFavicons,
    bool? watchtowerWeakAlerts,
    bool? watchtowerReuseAlerts,
    bool? watchtower2faAlerts,
    bool? watchtowerWeeklySundayScan,
    String? startTab,
    bool? hapticsEnabled,
    bool? notificationsEnabled,
    bool? breachAlertsEnabled,
    bool? newDeviceAlertsEnabled,
    String? auditCadence,
    bool? expiryAlertsEnabled,
    int? expiryLeadDays,
    bool? trashPurgeReminder,
    bool? hideSensitiveLockScreen,
    bool? quietHoursEnabled,
    bool? wifiOnlySync,
    bool? allowScreenshots,
    List<LocalBackupRecord>? localBackups,
  }) {
    return AppSettingsState(
      clipboardAutoClearEnabled:
          clipboardAutoClearEnabled ?? this.clipboardAutoClearEnabled,
      clipboardClearSeconds:
          clipboardClearSeconds ?? this.clipboardClearSeconds,
      clipboardBannerEnabled:
          clipboardBannerEnabled ?? this.clipboardBannerEnabled,
      showFavicons: showFavicons ?? this.showFavicons,
      watchtowerWeakAlerts: watchtowerWeakAlerts ?? this.watchtowerWeakAlerts,
      watchtowerReuseAlerts:
          watchtowerReuseAlerts ?? this.watchtowerReuseAlerts,
      watchtower2faAlerts: watchtower2faAlerts ?? this.watchtower2faAlerts,
      watchtowerWeeklySundayScan:
          watchtowerWeeklySundayScan ?? this.watchtowerWeeklySundayScan,
      startTab: startTab ?? this.startTab,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      breachAlertsEnabled: breachAlertsEnabled ?? this.breachAlertsEnabled,
      newDeviceAlertsEnabled:
          newDeviceAlertsEnabled ?? this.newDeviceAlertsEnabled,
      auditCadence: auditCadence ?? this.auditCadence,
      expiryAlertsEnabled: expiryAlertsEnabled ?? this.expiryAlertsEnabled,
      expiryLeadDays: expiryLeadDays ?? this.expiryLeadDays,
      trashPurgeReminder: trashPurgeReminder ?? this.trashPurgeReminder,
      hideSensitiveLockScreen:
          hideSensitiveLockScreen ?? this.hideSensitiveLockScreen,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      wifiOnlySync: wifiOnlySync ?? this.wifiOnlySync,
      allowScreenshots: allowScreenshots ?? this.allowScreenshots,
      localBackups: localBackups ?? this.localBackups,
    );
  }
}

class AppSettingsNotifier extends Notifier<AppSettingsState> {
  @override
  AppSettingsState build() {
    _load();
    return const AppSettingsState();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = state.copyWith(
        clipboardAutoClearEnabled: p.getBool('ov_clip_autoclear') ?? true,
        clipboardClearSeconds: p.getInt('ov_clip_seconds') ?? 30,
        clipboardBannerEnabled: p.getBool('ov_clip_banner') ?? true,
        showFavicons: p.getBool('ov_show_favicons') ?? true,
        watchtowerWeakAlerts: p.getBool('ov_wt_weak') ?? true,
        watchtowerReuseAlerts: p.getBool('ov_wt_reuse') ?? true,
        watchtower2faAlerts: p.getBool('ov_wt_2fa') ?? true,
        watchtowerWeeklySundayScan: p.getBool('ov_wt_weekly_sunday') ?? true,
        startTab: p.getString('ov_start_tab') ?? 'home',
        hapticsEnabled: p.getBool('ov_haptics') ?? true,
        notificationsEnabled: p.getBool('ov_notif_enabled') ?? true,
        breachAlertsEnabled: p.getBool('ov_notif_breach') ?? true,
        newDeviceAlertsEnabled: p.getBool('ov_notif_device') ?? true,
        auditCadence: p.getString('ov_notif_cadence') ?? 'monthly',
        expiryAlertsEnabled: p.getBool('ov_notif_expiry') ?? true,
        expiryLeadDays: p.getInt('ov_notif_expiry_days') ?? 30,
        trashPurgeReminder: p.getBool('ov_notif_trash') ?? true,
        hideSensitiveLockScreen: p.getBool('ov_notif_hide_lock') ?? true,
        quietHoursEnabled: p.getBool('ov_notif_quiet') ?? false,
        wifiOnlySync: p.getBool('ov_sync_wifi_only') ?? false,
        allowScreenshots: p.getBool('ov_allow_screenshots') ?? false,
      );
      OvHaptics.enabled = state.hapticsEnabled;
      // Re-apply FLAG_SECURE from persisted setting on cold start.
      await NativeAndroidBridge.setFlagSecure(!state.allowScreenshots);
      await NativeAndroidBridge.setWatchtowerWeeklyScan(
        state.watchtowerWeeklySundayScan,
      );
    } catch (_) {
      await NativeAndroidBridge.setFlagSecure(true);
    }
    // Backup list loads independently of the prefs load above: a
    // prefs failure must never leave the Backup screen empty when
    // backup files exist on disk.
    await _loadBackups();
  }

  Future<void> _save(Future<void> Function(SharedPreferences p) fn) async {
    try {
      final p = await SharedPreferences.getInstance();
      await fn(p);
    } catch (_) {}
  }

  void setClipboardAutoClear(bool v) {
    state = state.copyWith(clipboardAutoClearEnabled: v);
    _save((p) => p.setBool('ov_clip_autoclear', v));
  }

  void setClipboardClearSeconds(int s) {
    state = state.copyWith(clipboardClearSeconds: s);
    _save((p) => p.setInt('ov_clip_seconds', s));
  }

  void setClipboardBanner(bool v) {
    state = state.copyWith(clipboardBannerEnabled: v);
    _save((p) => p.setBool('ov_clip_banner', v));
    // The clipboard-clear system notification needs the Android 13+
    // runtime permission; ask at enable time, not at copy time.
    if (v) unawaited(NativeAndroidBridge.requestNotificationPermission());
  }

  void setShowFavicons(bool v) {
    state = state.copyWith(showFavicons: v);
    _save((p) => p.setBool('ov_show_favicons', v));
  }

  void setWatchtowerWeakAlerts(bool v) {
    state = state.copyWith(watchtowerWeakAlerts: v);
    _save((p) => p.setBool('ov_wt_weak', v));
  }

  void setWatchtowerReuseAlerts(bool v) {
    state = state.copyWith(watchtowerReuseAlerts: v);
    _save((p) => p.setBool('ov_wt_reuse', v));
  }

  void setWatchtower2faAlerts(bool v) {
    state = state.copyWith(watchtower2faAlerts: v);
    _save((p) => p.setBool('ov_wt_2fa', v));
  }

  void setWatchtowerWeeklySundayScan(bool v) {
    state = state.copyWith(watchtowerWeeklySundayScan: v);
    _save((p) => p.setBool('ov_wt_weekly_sunday', v));
    unawaited(NativeAndroidBridge.setWatchtowerWeeklyScan(v));
  }

  void setStartTab(String tab) {
    state = state.copyWith(startTab: tab);
    _save((p) => p.setString('ov_start_tab', tab));
  }

  void setHapticsEnabled(bool v) {
    state = state.copyWith(hapticsEnabled: v);
    OvHaptics.enabled = v;
    _save((p) => p.setBool('ov_haptics', v));
  }

  void setNotificationsEnabled(bool v) {
    state = state.copyWith(notificationsEnabled: v);
    _save((p) => p.setBool('ov_notif_enabled', v));
    if (v) unawaited(NativeAndroidBridge.requestNotificationPermission());
  }

  void setBreachAlertsEnabled(bool v) {
    state = state.copyWith(breachAlertsEnabled: v);
    _save((p) => p.setBool('ov_notif_breach', v));
  }

  void setNewDeviceAlertsEnabled(bool v) {
    state = state.copyWith(newDeviceAlertsEnabled: v);
    _save((p) => p.setBool('ov_notif_device', v));
  }

  void setAuditCadence(String c) {
    state = state.copyWith(auditCadence: c);
    _save((p) => p.setString('ov_notif_cadence', c));
  }

  void setExpiryAlertsEnabled(bool v) {
    state = state.copyWith(expiryAlertsEnabled: v);
    _save((p) => p.setBool('ov_notif_expiry', v));
  }

  void setExpiryLeadDays(int d) {
    state = state.copyWith(expiryLeadDays: d);
    _save((p) => p.setInt('ov_notif_expiry_days', d));
  }

  void setTrashPurgeReminder(bool v) {
    state = state.copyWith(trashPurgeReminder: v);
    _save((p) => p.setBool('ov_notif_trash', v));
  }

  void setHideSensitiveLockScreen(bool v) {
    state = state.copyWith(hideSensitiveLockScreen: v);
    _save((p) => p.setBool('ov_notif_hide_lock', v));
  }

  void setQuietHoursEnabled(bool v) {
    state = state.copyWith(quietHoursEnabled: v);
    _save((p) => p.setBool('ov_notif_quiet', v));
  }

  void setWifiOnlySync(bool v) {
    state = state.copyWith(wifiOnlySync: v);
    _save((p) => p.setBool('ov_sync_wifi_only', v));
  }

  Future<void> setAllowScreenshots(bool allow) async {
    state = state.copyWith(allowScreenshots: allow);
    await NativeAndroidBridge.setFlagSecure(!allow);
    await _save((p) => p.setBool('ov_allow_screenshots', allow));
  }

  // Local backups are the encrypted OVBK payloads themselves, kept
  // in app-private documents (`ov_backups/<id>.ovbk` + `<id>.json`
  // metadata) so the Settings backup list survives restarts. There
  // is no server/R2 backup-list endpoint in api_client, so this
  // on-device store is the list's only data source. Payloads stay
  // encrypted with the backup password; nothing plaintext is filed.
  Future<Directory> _backupDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/ov_backups');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _persistBackup(LocalBackupRecord record) async {
    try {
      final dir = await _backupDir();
      await File('${dir.path}/${record.id}.ovbk').writeAsString(record.payload);
      await File('${dir.path}/${record.id}.json').writeAsString(
        jsonEncode({
          'id': record.id,
          'fileName': record.fileName,
          'createdAtIso': record.createdAtIso,
          'sizeBytes': record.sizeBytes,
        }),
      );
    } catch (_) {
      // List still shows the record for this session if filing fails.
    }
  }

  Future<void> _loadBackups() async {
    try {
      final dir = await _backupDir();
      final records = <LocalBackupRecord>[];
      await for (final entity in dir.list()) {
        if (entity is! File || !entity.path.endsWith('.json')) continue;
        try {
          final meta = jsonDecode(await entity.readAsString());
          if (meta is! Map<String, dynamic>) continue;
          final id = meta['id']?.toString() ?? '';
          if (id.isEmpty || id.contains('/') || id.contains('\\')) continue;
          final payloadFile = File('${dir.path}/$id.ovbk');
          if (!await payloadFile.exists()) continue;
          final payload = await payloadFile.readAsString();
          records.add(
            LocalBackupRecord(
              id: id,
              fileName: meta['fileName']?.toString() ?? '$id.ovbk',
              createdAtIso: meta['createdAtIso']?.toString() ?? '',
              sizeBytes:
                  (meta['sizeBytes'] as num?)?.toInt() ??
                  utf8.encode(payload).length,
              payload: payload,
            ),
          );
        } catch (_) {}
      }
      records.sort((a, b) => b.createdAtIso.compareTo(a.createdAtIso));
      // Keep anything created this session before the load finished.
      final sessionIds = state.localBackups.map((b) => b.id).toSet();
      state = state.copyWith(
        localBackups: [
          ...state.localBackups,
          ...records.where((r) => !sessionIds.contains(r.id)),
        ],
      );
    } catch (_) {}
  }

  /// Re-reads the on-device backup store into state. Called when
  /// the Backup screen opens so the list always reflects the files
  /// actually on disk, not just whatever the first load caught.
  Future<void> refreshLocalBackups() => _loadBackups();

  Future<void> addLocalBackup(String payload) async {
    final now = DateTime.now();
    final date =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final record = LocalBackupRecord(
      id: 'bk_${now.microsecondsSinceEpoch}',
      fileName: 'vault_$date.ovbk',
      createdAtIso: now.toUtc().toIso8601String(),
      sizeBytes: utf8.encode(payload).length,
      payload: payload,
    );
    state = state.copyWith(localBackups: [record, ...state.localBackups]);
    // Awaited by the export dialog: the record is filed on disk
    // before the dialog closes, so it survives an immediate restart
    // and is in the list when the user looks.
    await _persistBackup(record);
  }

  void deleteLocalBackup(String id) {
    state = state.copyWith(
      localBackups: state.localBackups
          .where((b) => b.id != id)
          .toList(growable: false),
    );
    unawaited(() async {
      try {
        final dir = await _backupDir();
        for (final ext in const ['ovbk', 'json']) {
          final f = File('${dir.path}/$id.$ext');
          if (await f.exists()) await f.delete();
        }
      } catch (_) {}
    }());
  }

  /// Clears the list and the filed payloads. Called on sign-out, so
  /// one account's backups never surface under another account.
  void clearLocalBackups() {
    state = state.copyWith(localBackups: const <LocalBackupRecord>[]);
    unawaited(() async {
      try {
        final dir = await _backupDir();
        await for (final entity in dir.list()) {
          if (entity is File) await entity.delete();
        }
      } catch (_) {}
    }());
  }

  Future<void> resetDefaults() async {
    state = AppSettingsState(localBackups: state.localBackups);
    OvHaptics.enabled = state.hapticsEnabled;
    await NativeAndroidBridge.setFlagSecure(true);
    await _save((p) async {
      for (final k in const [
        'ov_clip_autoclear',
        'ov_clip_seconds',
        'ov_clip_banner',
        'ov_show_favicons',
        'ov_wt_weak',
        'ov_wt_reuse',
        'ov_wt_2fa',
        'ov_start_tab',
        'ov_haptics',
        'ov_notif_enabled',
        'ov_notif_breach',
        'ov_notif_device',
        'ov_notif_cadence',
        'ov_notif_expiry',
        'ov_notif_expiry_days',
        'ov_notif_trash',
        'ov_notif_hide_lock',
        'ov_notif_quiet',
        'ov_sync_wifi_only',
        'ov_allow_screenshots',
      ]) {
        await p.remove(k);
      }
    });
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsNotifier, AppSettingsState>(
      AppSettingsNotifier.new,
    );

/// Maps persisted `startTab` keys to GoRouter paths.
String startTabRoute(String startTab) => switch (startTab) {
  'vault_plus' || '/vault-plus' => '/vault-plus',
  'items' || '/items' => '/items',
  'watchtower' || '/watchtower' => '/watchtower',
  _ => '/home',
};

/// Vault+ State — strictly 0% Mobile PIN. Passphrase + Biometric + 15-min cooldown + OVSF v1.
class VaultPlusState {
  const VaultPlusState({
    this.isConfigured = false,
    this.isUnlocked = false,
    this.biometricFetchEnabled = true,
    this.autoLockMinutes = 3,
    this.lockOnExit = true,
    this.antiScreenshot = true,
    this.lockOnFailedAttempts = true,
    this.recoveryConfirmed = true,
    this.failedAttempts = 0,
    this.cooldownUntil,
    this.storageFilter = SafeStorageFilter.all,
    this.isGridView = true,
    this.documents = const [],
    this.folders = const ['Legal & Tax', 'Identity Scans'],
    this.selectedFolder,
    this.safeRecoveryCode,
    this.lastError,
    this.isBusy = false,
  });

  final bool isConfigured;
  final bool isUnlocked;
  final bool biometricFetchEnabled;
  final int autoLockMinutes;
  final bool lockOnExit;
  final bool antiScreenshot;
  final bool lockOnFailedAttempts;
  final bool recoveryConfirmed;
  final int failedAttempts;
  final DateTime? cooldownUntil;
  final SafeStorageFilter storageFilter;
  final bool isGridView;
  final List<SafeDocumentItem> documents;
  final List<String> folders;
  final String? selectedFolder;
  final String? safeRecoveryCode;
  final String? lastError;
  final bool isBusy;

  bool get isInCooldown =>
      cooldownUntil != null && DateTime.now().isBefore(cooldownUntil!);

  List<SafeDocumentItem> get filteredDocuments {
    return documents
        .where((doc) {
          if (selectedFolder != null && doc.folderId != selectedFolder) {
            return false;
          }
          return switch (storageFilter) {
            SafeStorageFilter.all => true,
            SafeStorageFilter.favorites => doc.isFavorite,
            SafeStorageFilter.documents =>
              doc.isPdf || (!doc.isImage && !doc.isQuickNote),
            SafeStorageFilter.photos => doc.isImage,
            SafeStorageFilter.notes => doc.isQuickNote,
          };
        })
        .toList(growable: false);
  }

  VaultPlusState copyWith({
    bool? isConfigured,
    bool? isUnlocked,
    bool? biometricFetchEnabled,
    int? autoLockMinutes,
    bool? lockOnExit,
    bool? antiScreenshot,
    bool? lockOnFailedAttempts,
    bool? recoveryConfirmed,
    int? failedAttempts,
    DateTime? cooldownUntil,
    bool clearCooldown = false,
    SafeStorageFilter? storageFilter,
    bool? isGridView,
    List<SafeDocumentItem>? documents,
    List<String>? folders,
    String? selectedFolder,
    bool clearFolder = false,
    String? safeRecoveryCode,
    String? lastError,
    bool clearError = false,
    bool? isBusy,
  }) {
    return VaultPlusState(
      isConfigured: isConfigured ?? this.isConfigured,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      biometricFetchEnabled:
          biometricFetchEnabled ?? this.biometricFetchEnabled,
      autoLockMinutes: autoLockMinutes ?? this.autoLockMinutes,
      lockOnExit: lockOnExit ?? this.lockOnExit,
      antiScreenshot: antiScreenshot ?? this.antiScreenshot,
      lockOnFailedAttempts: lockOnFailedAttempts ?? this.lockOnFailedAttempts,
      recoveryConfirmed: recoveryConfirmed ?? this.recoveryConfirmed,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      cooldownUntil: clearCooldown
          ? null
          : (cooldownUntil ?? this.cooldownUntil),
      storageFilter: storageFilter ?? this.storageFilter,
      isGridView: isGridView ?? this.isGridView,
      documents: documents ?? this.documents,
      folders: folders ?? this.folders,
      selectedFolder: clearFolder
          ? null
          : (selectedFolder ?? this.selectedFolder),
      safeRecoveryCode: safeRecoveryCode ?? this.safeRecoveryCode,
      lastError: clearError ? null : (lastError ?? this.lastError),
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

class VaultPlusNotifier extends Notifier<VaultPlusState> {
  // Strictly in-RAM E2EE safe key. Never persisted to disk in plaintext!
  String? _safeKeyB64;
  String? _biometricCachedSafeKeyB64;
  String? _recoveryEncryptedSafeKey;
  String? _recoverySaltB64;
  String? _passphraseVerifier;
  String? _passphraseSaltB64;
  String? _encryptedSafeKey;

  @override
  VaultPlusState build() => const VaultPlusState();

  void clearError() {
    if (state.lastError != null) {
      state = state.copyWith(clearError: true);
    }
  }

  bool _failIfRemoteSessionExpired() {
    final authState = ref.read(authStateProvider);
    final auth = ref.read(authStateProvider.notifier);
    if (authState.isAuthenticated &&
        isRemoteServerUrl(authState.serverUrl) &&
        !auth.isRemoteAuthenticated) {
      state = state.copyWith(lastError: 'Session expired — sign in again');
      return true;
    }
    return false;
  }

  /// Initializes Vault+ using a strong passphrase (>= 8 chars, recommended >= 20) — zero PIN.
  /// Runs heavy PBKDF2 key wrapping on a background Isolate to avoid Android ANR.
  Future<bool> setupPassphrase(
    String passphrase, {
    bool biometricEnabled = true,
    bool requireRecoveryConfirmation = false,
  }) async {
    if (state.isBusy) return false;
    if (_failIfRemoteSessionExpired()) return false;
    if (passphrase.length < 8) {
      state = state.copyWith(lastError: 'passphrase_too_short');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      final safeKey = bridge.generateUserSymmetricKeyB64();
      final protected = await bridge.callAsync(
        'protect_safe_key_with_passphrase',
        {
          'safeKeyB64': safeKey,
          'passphrase': passphrase,
          'config': const {'kdf': 0, 'kdfIterations': 600000},
          'forNewAccount': true,
        },
      );
      if (!ref.mounted) return false;
      final rec = bridge.call('generate_recovery_key');
      final formattedKey = rec['formatted']?.toString() ?? '';
      final recWrapped = await bridge.callAsync(
        'protect_safe_key_with_recovery_key',
        {
          'safeKeyB64': safeKey,
          'recoveryKey': formattedKey,
          'iterations': 100000,
        },
      );
      if (!ref.mounted) return false;
      final recSaltB64 = recWrapped['saltB64']?.toString() ?? '';
      final recEncSafeKey = recWrapped['encryptedSafeKey']?.toString() ?? '';
      final passSaltB64 = protected['saltB64']?.toString() ?? '';
      final passEncSafeKey = protected['encryptedSafeKey']?.toString() ?? '';

      final auth = ref.read(authStateProvider.notifier);
      if (auth.isRemoteAuthenticated) {
        await auth.api.setupSafe(
          kdfType: 0,
          kdfIterations: 600000,
          passcodeSalt: passSaltB64,
          passcodeEncryptedSafeKey: passEncSafeKey,
          recoverySalt: recSaltB64,
          recoveryKdfIterations: 100000,
          recoveryEncryptedSafeKey: recEncSafeKey,
          autoLockMinutes: state.autoLockMinutes,
        );
        if (!ref.mounted) return false;
      }

      _safeKeyB64 = safeKey;
      _biometricCachedSafeKeyB64 = biometricEnabled ? safeKey : null;
      _recoverySaltB64 = recSaltB64;
      _recoveryEncryptedSafeKey = recEncSafeKey;
      _passphraseSaltB64 = passSaltB64;
      _encryptedSafeKey = passEncSafeKey;
      _passphraseVerifier = passphrase;

      state = state.copyWith(
        isConfigured: true,
        isUnlocked: true,
        biometricFetchEnabled: biometricEnabled,
        recoveryConfirmed: !requireRecoveryConfirmation,
        failedAttempts: 0,
        clearCooldown: true,
        clearError: true,
        safeRecoveryCode: formattedKey,
        documents: const [],
        isBusy: false,
      );
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
      return false;
    }
  }

  void confirmRecoveryBackup() {
    state = state.copyWith(recoveryConfirmed: true);
  }

  Future<bool> changePassphrase(
    String currentPassphrase,
    String newPassphrase,
  ) async {
    if (state.isBusy) return false;
    if (_passphraseVerifier != null &&
        currentPassphrase != _passphraseVerifier) {
      state = state.copyWith(lastError: 'current_passphrase_mismatch');
      return false;
    }
    if (newPassphrase.length < 8) {
      state = state.copyWith(lastError: 'passphrase_too_short');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      final safeKey = _safeKeyB64 ?? bridge.generateUserSymmetricKeyB64();
      final protected = await bridge.callAsync(
        'protect_safe_key_with_passphrase',
        {
          'safeKeyB64': safeKey,
          'passphrase': newPassphrase,
          'config': const {'kdf': 0, 'kdfIterations': 600000},
          'forNewAccount': true,
        },
      );
      if (!ref.mounted) return false;
      _safeKeyB64 = safeKey;
      if (state.biometricFetchEnabled) {
        _biometricCachedSafeKeyB64 = safeKey;
      }
      _passphraseSaltB64 = protected['saltB64']?.toString();
      _encryptedSafeKey = protected['encryptedSafeKey']?.toString();
      _passphraseVerifier = newPassphrase;
      state = state.copyWith(isBusy: false, clearError: true);
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
      return false;
    }
  }

  Future<bool> recoverWithKey({
    required String recoveryKey,
    required String newPassphrase,
    bool regenerateKey = true,
  }) async {
    if (state.isBusy) return false;
    if (newPassphrase.length < 8) {
      state = state.copyWith(lastError: 'passphrase_too_short');
      return false;
    }
    final trimmedKey = recoveryKey.trim();
    if (_recoveryEncryptedSafeKey == null ||
        _recoverySaltB64 == null ||
        trimmedKey.isEmpty) {
      state = state.copyWith(lastError: 'invalid_recovery_key');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      late final String safeKey;
      try {
        final unwrapped = await bridge.callAsync(
          'unprotect_safe_key_with_recovery_key',
          {
            'encryptedSafeKey': _recoveryEncryptedSafeKey!,
            'recoveryKey': trimmedKey,
            'saltB64': _recoverySaltB64!,
            'iterations': 100000,
          },
        );
        if (!ref.mounted) return false;
        safeKey = unwrapped['safeKeyB64']?.toString() ?? '';
        if (safeKey.isEmpty) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'invalid_recovery_key',
          );
          return false;
        }
      } catch (_) {
        if (ref.mounted) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'invalid_recovery_key',
          );
        }
        return false;
      }

      final protected = await bridge.callAsync(
        'protect_safe_key_with_passphrase',
        {
          'safeKeyB64': safeKey,
          'passphrase': newPassphrase,
          'config': const {'kdf': 0, 'kdfIterations': 600000},
          'forNewAccount': true,
        },
      );
      if (!ref.mounted) return false;
      _safeKeyB64 = safeKey;
      if (state.biometricFetchEnabled) {
        _biometricCachedSafeKeyB64 = safeKey;
      }
      _passphraseSaltB64 = protected['saltB64']?.toString();
      _encryptedSafeKey = protected['encryptedSafeKey']?.toString();
      _passphraseVerifier = newPassphrase;

      String? nextKey = state.safeRecoveryCode;
      if (regenerateKey) {
        final rec = bridge.call('generate_recovery_key');
        nextKey = rec['formatted']?.toString();
        if (nextKey != null && nextKey.isNotEmpty) {
          final recWrapped = await bridge.callAsync(
            'protect_safe_key_with_recovery_key',
            {
              'safeKeyB64': safeKey,
              'recoveryKey': nextKey,
              'iterations': 100000,
            },
          );
          if (!ref.mounted) return false;
          _recoverySaltB64 = recWrapped['saltB64']?.toString();
          _recoveryEncryptedSafeKey = recWrapped['encryptedSafeKey']
              ?.toString();
        }
      }
      state = state.copyWith(
        isConfigured: true,
        isUnlocked: true,
        recoveryConfirmed: true,
        failedAttempts: 0,
        clearCooldown: true,
        clearError: true,
        safeRecoveryCode: nextKey,
        isBusy: false,
      );
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
      return false;
    }
  }

  Future<void> regenerateRecoveryKey() async {
    if (state.isBusy) return;
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      final rec = bridge.call('generate_recovery_key');
      final formatted = rec['formatted']?.toString();
      if (_safeKeyB64 != null && formatted != null && formatted.isNotEmpty) {
        final recWrapped = await bridge.callAsync(
          'protect_safe_key_with_recovery_key',
          {
            'safeKeyB64': _safeKeyB64!,
            'recoveryKey': formatted,
            'iterations': 100000,
          },
        );
        if (!ref.mounted) return;
        _recoverySaltB64 = recWrapped['saltB64']?.toString();
        _recoveryEncryptedSafeKey = recWrapped['encryptedSafeKey']?.toString();
      }
      state = state.copyWith(
        safeRecoveryCode: formatted,
        isBusy: false,
        clearError: true,
      );
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
    }
  }

  bool resetVaultPlus({required String confirmPassphrase}) {
    if (!state.isConfigured ||
        confirmPassphrase.isEmpty ||
        _passphraseVerifier == null ||
        confirmPassphrase != _passphraseVerifier) {
      state = state.copyWith(lastError: 'wrong_passphrase');
      return false;
    }
    _safeKeyB64 = null;
    _biometricCachedSafeKeyB64 = null;
    _recoveryEncryptedSafeKey = null;
    _recoverySaltB64 = null;
    _passphraseVerifier = null;
    _passphraseSaltB64 = null;
    _encryptedSafeKey = null;
    state = const VaultPlusState();
    return true;
  }

  void updateSettings({
    int? autoLockMinutes,
    bool? lockOnExit,
    bool? antiScreenshot,
    bool? lockOnFailedAttempts,
    bool? biometricFetchEnabled,
  }) {
    if (biometricFetchEnabled == false) {
      _biometricCachedSafeKeyB64 = null;
    } else if (biometricFetchEnabled == true && _safeKeyB64 != null) {
      _biometricCachedSafeKeyB64 = _safeKeyB64;
    }
    state = state.copyWith(
      autoLockMinutes: autoLockMinutes,
      lockOnExit: lockOnExit,
      antiScreenshot: antiScreenshot,
      lockOnFailedAttempts: lockOnFailedAttempts,
      biometricFetchEnabled: biometricFetchEnabled,
    );
  }

  Future<bool> unlockWithPassphrase(String passphrase) async {
    if (state.isBusy) return false;
    if (state.isInCooldown) {
      state = state.copyWith(lastError: 'cooldown_active');
      return false;
    }
    if (_passphraseVerifier != null && passphrase != _passphraseVerifier) {
      final attempts = state.failedAttempts + 1;
      state = state.copyWith(
        failedAttempts: attempts,
        cooldownUntil: state.lockOnFailedAttempts && attempts >= 5
            ? DateTime.now().add(const Duration(minutes: 15))
            : null,
        lastError: 'wrong_passphrase',
      );
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      if (_encryptedSafeKey != null && _passphraseSaltB64 != null) {
        final res = await RustCryptoBridge.instance.callAsync(
          'unprotect_safe_key_with_passphrase',
          {
            'encryptedSafeKey': _encryptedSafeKey!,
            'passphrase': passphrase,
            'saltB64': _passphraseSaltB64!,
            'config': const {'kdf': 0, 'kdfIterations': 600000},
          },
        );
        if (!ref.mounted) return false;
        _safeKeyB64 = res['safeKeyB64']?.toString();
      } else {
        _safeKeyB64 = RustCryptoBridge.instance.generateUserSymmetricKeyB64();
      }
      if (state.biometricFetchEnabled && _safeKeyB64 != null) {
        _biometricCachedSafeKeyB64 = _safeKeyB64;
      }
      state = state.copyWith(
        isUnlocked: true,
        failedAttempts: 0,
        clearCooldown: true,
        clearError: true,
        isBusy: false,
      );
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
      return false;
    }
  }

  /// Section 9.5 Fetch-on-Demand Biometric unlock flow (fail-closed).
  bool unlockWithBiometrics({bool authenticated = false}) {
    if (!state.isConfigured || !state.biometricFetchEnabled) return false;
    if (state.isInCooldown) {
      state = state.copyWith(lastError: 'cooldown_active');
      return false;
    }
    if (!authenticated || _biometricCachedSafeKeyB64 == null) {
      state = state.copyWith(lastError: 'biometric_failed');
      return false;
    }
    _safeKeyB64 = _biometricCachedSafeKeyB64;
    state = state.copyWith(isUnlocked: true, clearError: true);
    return true;
  }

  void lockSafe() {
    _safeKeyB64 = null;
    state = state.copyWith(isUnlocked: false);
  }

  void clearAll() {
    _safeKeyB64 = null;
    _biometricCachedSafeKeyB64 = null;
    _recoveryEncryptedSafeKey = null;
    _recoverySaltB64 = null;
    _passphraseVerifier = null;
    _passphraseSaltB64 = null;
    _encryptedSafeKey = null;
    state = const VaultPlusState();
  }

  void setFilter(SafeStorageFilter filter) {
    state = state.copyWith(storageFilter: filter);
  }

  void setSelectedFolder(String? folder) {
    state = folder == null
        ? state.copyWith(clearFolder: true)
        : state.copyWith(selectedFolder: folder);
  }

  void toggleGridView() {
    state = state.copyWith(isGridView: !state.isGridView);
  }

  void setBiometricFetchEnabled(bool enabled) {
    updateSettings(biometricFetchEnabled: enabled);
  }

  /// Encrypts camera/photo/PDF payload in RAM as `OVSF v1` before adding to safe index.
  void addEncryptedDocument({
    required String title,
    required String mimeType,
    required Uint8List plainBytes,
    String? folderId,
    bool isQuickNote = false,
    String? noteContent,
  }) {
    final docId = 'safe-${DateTime.now().microsecondsSinceEpoch}';
    if (_safeKeyB64 != null) {
      final keyBytes = base64Decode(_safeKeyB64!);
      final fileKeyB64 = base64Encode(keyBytes.sublist(0, 32));
      RustCryptoBridge.instance.call('encrypt_safe_file_binary', {
        'plaintextB64': base64Encode(plainBytes),
        'fileKeyB64': fileKeyB64,
        'itemId': docId,
        'kind': 'blob',
      });
    }
    final digest = RustCryptoBridge.instance.sha1PrefixAndSuffix(
      base64Encode(plainBytes),
    );
    final doc = SafeDocumentItem(
      id: docId,
      title: title,
      mimeType: mimeType,
      byteLength: plainBytes.length,
      createdAt: DateTime.now().toIso8601String().split('T').first,
      folderId: folderId ?? state.selectedFolder,
      isQuickNote: isQuickNote,
      noteContent: noteContent,
      digestHex: '${digest.prefix5}${digest.suffix35}'.toLowerCase(),
    );
    state = state.copyWith(documents: [doc, ...state.documents]);
  }

  /// Fetches Vault+ config and encrypted item list from `/api/openvault/safe/*`.
  Future<bool> syncSafeFromServer() async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) return true;
    try {
      final cfg = await auth.api.fetchSafeConfig();
      final configured = cfg['configured'] == true;
      if (!configured) {
        state = state.copyWith(isConfigured: false, documents: const []);
        return true;
      }
      _passphraseSaltB64 = cfg['passcodeSalt']?.toString();
      _encryptedSafeKey = cfg['passcodeEncryptedSafeKey']?.toString();
      _recoverySaltB64 = cfg['recoverySalt']?.toString();
      _recoveryEncryptedSafeKey = cfg['recoveryEncryptedSafeKey']?.toString();
      final itemsRaw = await auth.api.listSafeItems();
      final docs = <SafeDocumentItem>[];
      final safeKey = _safeKeyB64;
      for (final row in itemsRaw) {
        final id = row['id']?.toString() ?? '';
        String title = 'Encrypted File';
        String mimeType = 'application/octet-stream';
        var byteLength = (row['blobBytes'] as num?)?.toInt() ?? 0;
        String? folderId;
        var isQuickNote = false;
        String? noteContent;
        if (safeKey != null && row['encryptedMetadata'] != null) {
          try {
            final metaJson = RustCryptoBridge.instance.decryptStringAuto(
              row['encryptedMetadata'].toString(),
              safeKey,
            );
            final meta = jsonDecode(metaJson) as Map<String, dynamic>;
            title = meta['title']?.toString() ?? title;
            mimeType = meta['mimeType']?.toString() ?? mimeType;
            byteLength = (meta['byteLength'] as num?)?.toInt() ?? byteLength;
            folderId = meta['folderId']?.toString();
            isQuickNote = meta['isQuickNote'] == true;
            noteContent = meta['noteContent']?.toString();
          } catch (_) {}
        }
        docs.add(
          SafeDocumentItem(
            id: id,
            title: title,
            mimeType: mimeType,
            byteLength: byteLength,
            createdAt: (row['createdAt'] ?? '').toString().split('T').first,
            folderId: folderId,
            isFavorite: row['favorite'] == true,
            isQuickNote: isQuickNote,
            noteContent: noteContent,
          ),
        );
      }
      state = state.copyWith(isConfigured: true, documents: docs);
      return true;
    } catch (e) {
      state = state.copyWith(lastError: e.toString());
      return false;
    }
  }

  /// Encrypts metadata + binary payload as OVSF v1 and uploads to `/api/openvault/safe/items/:id/blob`.
  Future<SafeDocumentItem?> uploadEncryptedDocumentRemote({
    required String title,
    required String mimeType,
    required Uint8List plainBytes,
    String category = 'other',
    String? folderId,
    bool isQuickNote = false,
    String? noteContent,
  }) async {
    if (_failIfRemoteSessionExpired()) return null;
    final safeKey = _safeKeyB64;
    if (safeKey == null) {
      state = state.copyWith(lastError: 'safe_locked');
      return null;
    }
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      addEncryptedDocument(
        title: title,
        mimeType: mimeType,
        plainBytes: plainBytes,
        folderId: folderId,
        isQuickNote: isQuickNote,
        noteContent: noteContent,
      );
      return state.documents.first;
    }
    String? createdDocId;
    try {
      final metaJson = jsonEncode({
        'title': title,
        'mimeType': mimeType,
        'byteLength': plainBytes.length,
        'folderId': ?folderId,
        'isQuickNote': isQuickNote,
        'noteContent': ?noteContent,
      });
      final encMeta = RustCryptoBridge.instance.encryptString(
        metaJson,
        safeKey,
      );
      final created = await auth.api.createSafeItem(
        category: category,
        encryptedMetadata: encMeta,
      );
      final docId = created['id']?.toString() ?? '';
      if (docId.isEmpty) {
        throw StateError('Server did not return Safe item id');
      }
      createdDocId = docId;
      final keyBytes = base64Decode(safeKey);
      final fileKeyB64 = base64Encode(keyBytes.sublist(0, 32));
      final encBlob = await RustCryptoBridge.instance.callAsync(
        'encrypt_safe_file_binary',
        {
          'plaintextB64': base64Encode(plainBytes),
          'fileKeyB64': fileKeyB64,
          'itemId': docId,
          'kind': 'blob',
        },
      );
      final ovsfBytes = base64Decode(encBlob['envelopeB64'].toString());
      await auth.api.uploadSafeItemBlob(docId, ovsfBytes);
      final digest = RustCryptoBridge.instance.sha1PrefixAndSuffix(
        base64Encode(plainBytes),
      );
      final doc = SafeDocumentItem(
        id: docId,
        title: title,
        mimeType: mimeType,
        byteLength: plainBytes.length,
        createdAt: DateTime.now().toIso8601String().split('T').first,
        folderId: folderId ?? state.selectedFolder,
        isQuickNote: isQuickNote,
        noteContent: noteContent,
        digestHex: '${digest.prefix5}${digest.suffix35}'.toLowerCase(),
      );
      state = state.copyWith(documents: [doc, ...state.documents]);
      return doc;
    } catch (e) {
      if (createdDocId != null) {
        try {
          await auth.api.deleteSafeItemPermanently(createdDocId);
        } catch (_) {}
      }
      state = state.copyWith(lastError: e.toString());
      return null;
    }
  }

  /// Downloads OVSF v1 blob from `/api/openvault/safe/items/:id/blob` and decrypts strictly in RAM.
  Future<Uint8List?> downloadEncryptedDocumentRemote(String docId) async {
    if (_failIfRemoteSessionExpired()) return null;
    final safeKey = _safeKeyB64;
    if (safeKey == null) {
      state = state.copyWith(lastError: 'safe_locked');
      return null;
    }
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) return null;
    try {
      final ovsfBytes = await auth.api.downloadSafeItemBlob(docId);
      final keyBytes = base64Decode(safeKey);
      final fileKeyB64 = base64Encode(keyBytes.sublist(0, 32));
      final dec = await RustCryptoBridge.instance.callAsync(
        'decrypt_safe_file_binary',
        {
          'envelopeB64': base64Encode(ovsfBytes),
          'fileKeyB64': fileKeyB64,
          'itemId': docId,
          'kind': 'blob',
        },
      );
      return base64Decode(dec['plaintextB64'].toString());
    } catch (e) {
      state = state.copyWith(lastError: e.toString());
      return null;
    }
  }

  void toggleFavoriteDocument(String id) {
    state = state.copyWith(
      documents: state.documents
          .map((d) => d.id == id ? d.copyWith(isFavorite: !d.isFavorite) : d)
          .toList(growable: false),
    );
  }

  void renameDocument(String id, String newTitle) {
    final clean = newTitle.trim();
    if (clean.isEmpty) return;
    state = state.copyWith(
      documents: state.documents
          .map((d) => d.id == id ? d.copyWith(title: clean) : d)
          .toList(growable: false),
    );
  }

  void moveDocumentToFolder(String id, String? folderId) {
    state = state.copyWith(
      documents: state.documents
          .map(
            (d) => d.id == id
                ? (folderId == null
                      ? d.copyWith(clearFolder: true)
                      : d.copyWith(folderId: folderId))
                : d,
          )
          .toList(growable: false),
    );
  }

  void updateDocumentNote(String id, String noteContent) {
    state = state.copyWith(
      documents: state.documents
          .map(
            (d) => d.id == id
                ? d.copyWith(
                    noteContent: noteContent,
                    byteLength: d.isQuickNote
                        ? utf8.encode(noteContent).length
                        : d.byteLength,
                  )
                : d,
          )
          .toList(growable: false),
    );
  }

  void toggleOfflineDocument(String id) {
    state = state.copyWith(
      documents: state.documents
          .map(
            (d) =>
                d.id == id ? d.copyWith(isOfflineReady: !d.isOfflineReady) : d,
          )
          .toList(growable: false),
    );
  }

  String? createFolder(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return null;
    if (!state.folders.contains(clean)) {
      state = state.copyWith(folders: [...state.folders, clean]);
    }
    return clean;
  }

  void renameFolder(String oldName, String newName) {
    final clean = newName.trim();
    if (clean.isEmpty || clean == oldName) return;
    final duplicate = state.folders.any(
      (f) => f != oldName && f.toLowerCase() == clean.toLowerCase(),
    );
    if (duplicate) return;
    final nextFolders = [
      for (final f in state.folders)
        if (f == oldName) clean else f,
    ];
    final nextDocs = [
      for (final d in state.documents)
        d.folderId == oldName ? d.copyWith(folderId: clean) : d,
    ];
    state = state.copyWith(
      folders: nextFolders,
      documents: nextDocs,
      selectedFolder: state.selectedFolder == oldName
          ? clean
          : state.selectedFolder,
    );
  }

  void deleteFolder(String name) {
    final nextFolders = state.folders
        .where((f) => f != name)
        .toList(growable: false);
    final nextDocs = [
      for (final d in state.documents)
        d.folderId == name ? d.copyWith(clearFolder: true) : d,
    ];
    state = state.copyWith(
      folders: nextFolders,
      documents: nextDocs,
      clearFolder: state.selectedFolder == name,
    );
  }

  void deleteDocument(String id) {
    state = state.copyWith(
      documents: state.documents
          .where((d) => d.id != id)
          .toList(growable: false),
    );
  }

  Future<bool> syncDeleteDocument(String id) async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      deleteDocument(id);
      return true;
    }
    try {
      await auth.api.deleteSafeItemPermanently(id);
      deleteDocument(id);
      return true;
    } catch (e) {
      state = state.copyWith(lastError: e.toString());
      return false;
    }
  }
}

final vaultPlusStateProvider =
    NotifierProvider<VaultPlusNotifier, VaultPlusState>(VaultPlusNotifier.new);
