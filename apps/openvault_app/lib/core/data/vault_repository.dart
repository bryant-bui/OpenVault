import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../crypto/rust_crypto_bridge.dart';
import '../platform/native_android_bridge.dart';
import '../widgets/ov_animations.dart';
import 'api_client.dart';
import 'cipher_codec.dart';
import 'vault_item_models.dart';
import 'vault_plus_metadata_outbox.dart';

export 'vault_plus_metadata_outbox.dart';

/// flutter_secure_storage reuses its unlocked Keystore key for the
/// rest of the process: only the first biometric storage operation
/// after launch prompts, and that unlocked key is shared between
/// the main-vault and Vault+ storage instances. Without tracking
/// this, unlocking the main vault with a fingerprint made the
/// Vault+ blob read succeed with no fresh scan at all (Bùi
/// 2026-12-20: tapping the orb opened Vault+ by itself). When this
/// is true, unlock must show the explicit fingerprint prompt;
/// when false, the blob read itself is the single prompt.
bool _biometricStorageKeyUnlockedThisProcess = false;

/// Test seam: the warm/cold cipher state decides whether enrollment
/// shows the explicit fingerprint prompt or the storage write prompts.
@visibleForTesting
void debugSetBiometricStorageWarmForTest(bool warm) {
  _biometricStorageKeyUnlockedThisProcess = warm;
}

/// Supported launcher icons matching 3 `activity-alias` entries on Android.
enum OpenVaultAppIcon {
  classicRoyal('classic_royal', 'OpenVault Royal', 'OpenVault Royal'),
  stealthMonochrome('stealth_mono', 'Tối', 'Dark'),
  lightWhite('light_white', 'Sáng', 'Light');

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
    this.sessionExpired = false,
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

  /// Server rejected the refresh token (revoked/expired/replayed):
  /// local data stays readable offline, but sync/Vault+/storage need
  /// a fresh master-password sign-in. Distinct from being offline.
  final bool sessionExpired;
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
    bool? sessionExpired,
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
      sessionExpired: sessionExpired ?? this.sessionExpired,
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
  bool _biometricUnlockInFlight = false;
  // Persistent biometric unlock (Bitwarden-style): the user key + refresh
  // token live only inside Android Keystore AES-GCM storage bound to a
  // strong biometric. Reading it shows the system prompt; the plaintext
  // never touches SharedPreferences or disk outside the Keystore cipher.
  // Dedicated namespace: flutter_secure_storage caches one plugin
  // instance per namespace and the FIRST call's options win. Sharing
  // the default namespace with the non-biometric offline-unlock
  // storage meant a master-password login initialized the shared
  // instance without biometrics, so enabling fingerprint then wrote
  // this blob with no system prompt and no biometric-bound key
  // (fresh-install bug, 2026-12-23). The Vault+ biometric storage
  // uses the same namespace so both share the one warm cipher.
  static const _biometricStorage = FlutterSecureStorage(
    aOptions: AndroidOptions.biometric(
      enforceBiometrics: true,
      biometricType: AndroidBiometricType.strongBiometricOnly,
      storageNamespace: 'ov_biometric_v2',
      biometricPromptTitle: 'Mở khóa OpenVault',
      biometricPromptSubtitle: 'Quét vân tay để mở kho',
    ),
  );
  static const _biometricBlobKey = 'ov_biometric_unlock_v1';
  static const _biometricPrefKey = 'ov_biometric_enabled';

  /// Set only after a successful fingerprint-confirmed enrollment
  /// into the v2 namespace. A legacy enabled flag without this
  /// marker was never proved against a biometric-bound key, so it
  /// migrates to OFF and the user re-enables with a fingerprint.
  static const _biometricEnrolledKey = 'ov_biometric_enrolled_v2';

  /// Persists the blob. Background callers (login, token rotation)
  /// only write while the cipher is already warm: a cold write makes
  /// the plugin show a fingerprint prompt, which must never appear
  /// uninvited. Enrollment passes [allowColdPrompt] because that
  /// prompt IS the enrollment confirmation. Returns whether the
  /// blob is actually stored.
  Future<bool> _persistBiometricBlob({bool allowColdPrompt = false}) async {
    if (!state.biometricEnabled || _userKeyB64 == null) return false;
    if (!_biometricStorageKeyUnlockedThisProcess && !allowColdPrompt) {
      return false;
    }
    try {
      await _biometricStorage.write(
        key: _biometricBlobKey,
        value: jsonEncode({
          'userKeyB64': _userKeyB64,
          'protectedUserKey': _protectedUserKey,
          // Master-password verifier + KDF params, inside the same
          // biometric-bound blob: without them a cold biometric unlock
          // left verifyMasterPassword() unable to verify, so Vault+
          // treated the correct master password as a Vault+ passphrase
          // and the server rejected it as wrong.
          'masterVerifier': _localMasterVerifier,
          'kdfSalt': _localKdfSalt,
          'kdf': _localKdf,
          'kdfIterations': _localKdfIterations,
          'kdfMemory': _localKdfMemory,
          'kdfParallelism': _localKdfParallelism,
          'accessToken': api.accessToken,
          'refreshToken': api.refreshToken,
          'email': state.email,
          'serverUrl': state.serverUrl,
        }),
      );
      _biometricStorageKeyUnlockedThisProcess = true;
      return true;
    } catch (_) {
      // Device without strong biometric / prompt cancelled: fail
      // closed, password still works, enrollment does not stick.
      return false;
    }
  }

  /// Re-persists the biometric blob after a session refresh rotated
  /// the tokens, so the next cold biometric unlock does not replay
  /// an already-invalidated refresh token (401 loop).
  Future<void> persistBiometricSession() => _persistBiometricBlob();

  // Offline master-password unlock material, in Keystore-backed
  // secure storage: protected user key + KDF params + a canary
  // encrypted under the user key. No plaintext secrets, no master
  // password hash. Wrong password fails the canary check closed.
  static const _offlineStorage = FlutterSecureStorage();
  static const _offlineUnlockKey = 'ov_offline_unlock_v1';

  Future<void> _persistOfflineUnlockBlob() async {
    if (_userKeyB64 == null ||
        _protectedUserKey == null ||
        !isRemoteServerUrl(state.serverUrl)) {
      return;
    }
    try {
      final canary = RustCryptoBridge.instance.encryptString(
        'openvault-offline-canary',
        _userKeyB64!,
      );
      await _offlineStorage.write(
        key: _offlineUnlockKey,
        value: jsonEncode({
          'serverUrl': state.serverUrl,
          'email': state.email,
          'protectedUserKey': _protectedUserKey,
          'kdf': _localKdf,
          'kdfIterations': _localKdfIterations,
          'kdfMemory': _localKdfMemory,
          'kdfParallelism': _localKdfParallelism,
          'kdfSalt': _localKdfSalt,
          'canary': canary,
          'accessToken': api.accessToken,
          'refreshToken': api.refreshToken,
        }),
      );
    } catch (_) {}
  }

  Future<bool> _tryOfflineMasterUnlock(String masterPassword) async {
    try {
      final raw = await _offlineStorage.read(key: _offlineUnlockKey);
      if (raw == null || raw.isEmpty) return false;
      final blob = jsonDecode(raw) as Map<String, dynamic>;
      if (blob['serverUrl']?.toString() != state.serverUrl ||
          blob['email']?.toString() != state.email) {
        return false;
      }
      final bridge = RustCryptoBridge.instance;
      final masterKeyB64 = await bridge.deriveMasterKeyB64Async(
        password: masterPassword,
        email: state.email.trim().toLowerCase(),
        kdf: (blob['kdf'] as num?)?.toInt() ?? 0,
        kdfIterations: (blob['kdfIterations'] as num?)?.toInt() ?? 600000,
        kdfMemory: (blob['kdfMemory'] as num?)?.toInt(),
        kdfParallelism: (blob['kdfParallelism'] as num?)?.toInt(),
        saltB64: blob['kdfSalt']?.toString(),
      );
      final stretched = bridge.stretchMasterKeyB64(masterKeyB64);
      final userKey = bridge.unprotectSymmetricKeyB64(
        blob['protectedUserKey'].toString(),
        stretched,
      );
      final canary = bridge.decryptString(blob['canary'].toString(), userKey);
      if (canary != 'openvault-offline-canary') return false;
      _userKeyB64 = userKey;
      _protectedUserKey = blob['protectedUserKey']?.toString();
      _localKdf = (blob['kdf'] as num?)?.toInt() ?? _localKdf;
      _localKdfIterations =
          (blob['kdfIterations'] as num?)?.toInt() ?? _localKdfIterations;
      _localKdfMemory = (blob['kdfMemory'] as num?)?.toInt();
      _localKdfParallelism = (blob['kdfParallelism'] as num?)?.toInt();
      _localKdfSalt = blob['kdfSalt']?.toString();
      api.setServerUrl(state.serverUrl);
      api.setAccessToken(blob['accessToken']?.toString());
      api.setRefreshToken(blob['refreshToken']?.toString());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _deleteBiometricBlob() async {
    // A cold delete would make the plugin prompt for a fingerprint
    // just to remove the blob (e.g. during sign-out). When cold the
    // blob stays but is inert: the enabled flag/marker are cleared
    // by the caller, unlock refuses without them, and the next
    // enrollment overwrites it.
    if (!_biometricStorageKeyUnlockedThisProcess) return;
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

  // A display-name/username edit is optimistic locally, but the
  // authoritative copy lives in the encrypted hidden profile cipher.
  // This marker survives an app kill/offline period and stops a later
  // full sync from applying the older server profile over the edit
  // before the encrypted outbox entry has landed.
  static const _pendingProfileKey = 'ov_profile_pending_v1';
  String? _pendingProfileIdentity;
  String? _pendingProfileQueuedAt;
  final Set<String> _pendingProfileFields = {};

  String get _profileIdentity =>
      '${state.serverUrl.trim()}|${state.email.trim().toLowerCase()}';
  bool get hasPendingProfileSync =>
      _pendingProfileIdentity == _profileIdentity &&
      _pendingProfileFields.isNotEmpty;
  Set<String> get pendingProfileFields =>
      Set.unmodifiable(_pendingProfileFields);
  String? get pendingProfileQueuedAt => _pendingProfileQueuedAt;

  Future<void> _markProfilePending(String field) async {
    if (!isRemoteServerUrl(state.serverUrl) ||
        !state.isAuthenticated ||
        state.email.trim().isEmpty) {
      return;
    }
    _pendingProfileIdentity = _profileIdentity;
    _pendingProfileFields.add(field);
    _pendingProfileQueuedAt = DateTime.now().toUtc().toIso8601String();
    final identity = _pendingProfileIdentity;
    final queuedAt = _pendingProfileQueuedAt;
    final fields = _pendingProfileFields.toList(growable: false);
    await _savePref(
      (p) => p.setString(
        _pendingProfileKey,
        jsonEncode({
          'identity': identity,
          'queuedAt': queuedAt,
          'fields': fields,
        }),
      ),
    );
  }

  Future<void> markProfileSynced(String? queuedAt) async {
    // A newer edit made while this entry was in flight must stay
    // pending; only the exact/older queued edit is cleared.
    if (queuedAt != null &&
        _pendingProfileQueuedAt != null &&
        _pendingProfileQueuedAt!.compareTo(queuedAt) > 0) {
      return;
    }
    _pendingProfileIdentity = null;
    _pendingProfileQueuedAt = null;
    _pendingProfileFields.clear();
    await _savePref((p) => p.remove(_pendingProfileKey));
  }

  /// Restores profile values from a still-queued encrypted outbox
  /// entry after restart, before that entry flushes.
  Future<void> restorePendingProfile({
    String? avatarBase64,
    String? displayName,
    String? username,
    required Set<String> fields,
    String? queuedAt,
  }) async {
    _pendingProfileIdentity = _profileIdentity;
    _pendingProfileFields
      ..clear()
      ..addAll(fields.isEmpty ? const {'displayName'} : fields);
    _pendingProfileQueuedAt =
        queuedAt ?? DateTime.now().toUtc().toIso8601String();
    state = state.copyWith(
      avatarBase64: avatarBase64?.trim(),
      clearAvatar: avatarBase64 != null && avatarBase64.trim().isEmpty,
      displayName: displayName?.trim() ?? state.displayName,
      username: username?.trim() ?? state.username,
    );
    await _savePref((p) async {
      if (avatarBase64 != null && avatarBase64.trim().isNotEmpty) {
        await p.setString('ov_account_avatar', avatarBase64.trim());
      } else if (avatarBase64 != null) {
        await p.remove('ov_account_avatar');
      }
      if (displayName != null) {
        await p.setString('ov_display_name', displayName.trim());
      }
      if (username != null) {
        if (username.trim().isEmpty) {
          await p.remove('ov_username');
        } else {
          await p.setString('ov_username', username.trim());
        }
      }
      await p.setString(
        _pendingProfileKey,
        jsonEncode({
          'identity': _pendingProfileIdentity,
          'queuedAt': _pendingProfileQueuedAt,
          'fields': _pendingProfileFields.toList(growable: false),
        }),
      );
    });
  }

  @override
  AuthState build() {
    _loadPrefsFuture = _loadPrefs();
    return AuthState(serverUrl: kDefaultServerUrl);
  }

  OpenVaultApiClient get api {
    final existing = _api;
    if (existing != null) return existing;
    final client = OpenVaultApiClient(
      baseUrl: state.serverUrl,
      httpClient: ref.read(httpClientProvider),
    );
    // Persist rotated tokens immediately after every refresh, from
    // any caller (sync, Home storage, Vault+, Watchtower): replaying
    // a rotated-out refresh token revokes the whole session family.
    client.onTokensRotated = () async {
      if (state.sessionExpired) {
        state = state.copyWith(sessionExpired: false);
      }
      await _persistBiometricBlob();
      await _persistOfflineUnlockBlob();
    };
    client.onSessionRejected = () {
      if (!state.sessionExpired) {
        state = state.copyWith(sessionExpired: true);
      }
    };
    return _api = client;
  }

  String? get userKeyB64 => _userKeyB64;

  /// Server account UUID used as OVBK v1 AAD by the Chrome Extension.
  /// Extracted from the active JWT `sub` claim without changing disk schema.
  String? get userId {
    final tok = api.accessToken;
    if (tok == null || tok.isEmpty) return null;
    try {
      final parts = tok.split('.');
      if (parts.length < 2) return null;
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is Map<String, dynamic>) {
        final sub = payload['sub']?.toString();
        return (sub != null && sub.isNotEmpty) ? sub : null;
      }
    } catch (_) {}
    return null;
  }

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
      // Stable per-install device identifier: generated once and
      // persisted, so repeated sign-ins from this phone share one
      // device id on the server (previously random per process,
      // which duplicated the device in the signed-in list and hid
      // which session was the current one).
      var deviceId = prefs.getString('ov_device_identifier');
      if (deviceId == null || deviceId.isEmpty) {
        deviceId = api.deviceIdentifier;
        await prefs.setString('ov_device_identifier', deviceId);
      }
      api.setDeviceIdentifier(deviceId);
      final iconId = prefs.getString('ov_app_icon');
      // Titan ('aurora_glass') was replaced by the Light variant;
      // migrate a stored Titan choice to Light on the same alias slot.
      final appIcon = iconId == 'aurora_glass'
          ? OpenVaultAppIcon.lightWhite
          : OpenVaultAppIcon.values.firstWhere(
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
      final biometricPref = prefs.getBool(_biometricPrefKey) ?? false;
      final biometricEnrolled = prefs.getBool(_biometricEnrolledKey) ?? false;
      if (biometricPref && !biometricEnrolled) {
        // Legacy flag from before fingerprint-confirmed enrollment:
        // not proof of a biometric-bound blob. Migrate to OFF.
        await prefs.setBool(_biometricPrefKey, false);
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
        biometricEnabled: biometricPref && biometricEnrolled,
        autoLockMinutes: prefs.getInt('ov_autolock_minutes') ?? 5,
        appIcon: appIcon,
      );
      try {
        final rawPending = prefs.getString(_pendingProfileKey);
        if (rawPending != null && rawPending.isNotEmpty) {
          final decoded = jsonDecode(rawPending);
          if (decoded is Map &&
              decoded['identity']?.toString() == _profileIdentity) {
            _pendingProfileIdentity = _profileIdentity;
            _pendingProfileQueuedAt = decoded['queuedAt']?.toString();
            final fields = decoded['fields'];
            if (fields is List) {
              _pendingProfileFields.addAll(
                fields.map((e) => e.toString()).where((e) => e.isNotEmpty),
              );
            }
            if (_pendingProfileFields.isEmpty) {
              _pendingProfileFields.add('displayName');
            }
          }
        }
      } catch (_) {}
      _api?.setServerUrl(loadedUrl);
      // Heal launcher-alias drift (e.g. reinstall resets the enabled
      // alias to classic while the stored choice says otherwise).
      // The native side no-ops when the alias already matches.
      unawaited(NativeAndroidBridge.setAppIcon(appIcon.id));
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
  /// profile cipher (`__openvault_profile__`). A null field means the
  /// profile cipher does not carry it and the local value is kept;
  /// an empty string is an explicit synced clear. While a local edit
  /// is still pending sync, the older server profile must not revert
  /// it (the original display-name bug).
  Future<void> applySyncedProfile({
    String? avatarBase64,
    String? displayName,
    String? username,
  }) async {
    if (hasPendingProfileSync) return;
    final avatar = avatarBase64?.trim();
    state = state.copyWith(
      avatarBase64: (avatar != null && avatar.isNotEmpty) ? avatar : null,
      clearAvatar: avatar != null && avatar.isEmpty,
      displayName: displayName?.trim() ?? state.displayName,
      username: username?.trim() ?? state.username,
    );
    await _savePref((p) async {
      if (avatar != null && avatar.isNotEmpty) {
        await p.setString('ov_account_avatar', avatar);
      } else if (avatar != null) {
        await p.remove('ov_account_avatar');
      }
      if (displayName != null) {
        await p.setString('ov_display_name', displayName.trim());
      }
      if (username != null) {
        if (username.trim().isEmpty) {
          await p.remove('ov_username');
        } else {
          await p.setString('ov_username', username.trim());
        }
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
      unawaited(NativeAndroidBridge.resetBiometricCryptoGate());
      unawaited(_persistBiometricBlob());
    }
  }

  /// Enables/disables fingerprint unlock. Enabling is an enrollment:
  /// it requires a master-password session (the user key in RAM), a
  /// successful strong-fingerprint system prompt, and the blob
  /// actually landing in biometric-bound storage. Any failure leaves
  /// the toggle OFF. When the storage cipher is warm the explicit
  /// prompt confirms; when cold the blob write itself prompts
  /// (BIOMETRIC_STRONG) and its success is the confirmation — one
  /// prompt either way. Returns the resulting enabled state.
  Future<bool> setBiometricEnabled(bool enabled) async {
    if (!enabled) {
      state = state.copyWith(biometricEnabled: false);
      await _deleteBiometricBlob();
      await _savePref((p) async {
        await p.setBool(_biometricPrefKey, false);
        await p.remove(_biometricEnrolledKey);
      });
      return false;
    }
    if (_userKeyB64 == null) return false;
    if (_biometricStorageKeyUnlockedThisProcess) {
      final passed = await NativeAndroidBridge.authenticateFingerprint(
        'Quét vân tay để bật mở khóa vân tay',
      );
      if (!passed) return false;
    }
    state = state.copyWith(biometricEnabled: true);
    final persisted = await _persistBiometricBlob(allowColdPrompt: true);
    if (!persisted) {
      state = state.copyWith(biometricEnabled: false);
      await _deleteBiometricBlob();
      await _savePref((p) async {
        await p.setBool(_biometricPrefKey, false);
        await p.remove(_biometricEnrolledKey);
      });
      return false;
    }
    await _savePref((p) async {
      await p.setBool(_biometricPrefKey, true);
      await p.setBool(_biometricEnrolledKey, true);
    });
    return true;
  }

  /// Changes the launcher icon. The native alias switch runs first
  /// and the choice is only stored when Android confirms it, so the
  /// selected tile in Settings never claims an icon the launcher is
  /// not actually showing. Returns whether the switch happened.
  Future<bool> setAppIcon(OpenVaultAppIcon icon) async {
    final switched = await NativeAndroidBridge.setAppIcon(icon.id);
    if (!switched) return false;
    state = state.copyWith(appIcon: icon);
    await _savePref((p) => p.setString('ov_app_icon', icon.id));
    return true;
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
          username: username?.trim().toLowerCase(),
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
        sessionExpired: false,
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

      var canonicalEmail = email.trim();
      String? canonicalUsername;
      if (remote) {
        final tokenRes = await api.login(
          email: email.trim(),
          masterPasswordHash: hash,
        );
        // Signing in by username: the server returns the canonical
        // email/username only after the password hash verified.
        final tokenEmail = tokenRes['email']?.toString().trim() ?? '';
        if (tokenEmail.isNotEmpty) canonicalEmail = tokenEmail;
        canonicalUsername = tokenRes['username']?.toString().trim();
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
        email: canonicalEmail,
        username: (canonicalUsername != null && canonicalUsername.isNotEmpty)
            ? canonicalUsername
            : state.username,
        isAuthenticated: true,
        sessionExpired: false,
        isUnlocked: true,
        onboardingCompleted: true,
        isBusy: false,
      );
      await _savePref((p) async {
        await p.setString('ov_server_url', serverUrl.trim());
        await p.setString('ov_email', canonicalEmail);
        if (canonicalUsername != null && canonicalUsername.isNotEmpty) {
          await p.setString('ov_username', canonicalUsername);
        }
        await p.setBool('ov_authenticated', true);
        await p.setBool('ov_onboarding_done', true);
      });
      _cacheBiometricKey();
      unawaited(_persistOfflineUnlockBlob());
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
        // Backfill username login for existing accounts (username
        // known from the synced profile/local prefs) while the master
        // password is at hand. Best-effort: never fails the sign-in.
        await _ensureUsernameLogin(masterPassword, hash);
      }
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, lastError: friendlyAuthError(e));
      return false;
    }
  }

  /// Claims the account username on the server so username-or-email
  /// login works, migrating legacy email-salt accounts to a random
  /// KDF salt in the same call. Runs at most once per username+server
  /// (remembered in prefs); failures are silent and retried on the
  /// next password sign-in/unlock.
  Future<void> _ensureUsernameLogin(
    String masterPassword,
    String currentHash,
  ) async {
    try {
      final username = state.username.trim().toLowerCase();
      if (!isRemoteAuthenticated || _userKeyB64 == null) return;
      if (!RegExp(r'^[a-z0-9][a-z0-9._-]{2,31}$').hasMatch(username)) {
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final readyKey = 'ov_username_login_ready';
      final readyValue = '${state.serverUrl}|$username';
      if (prefs.getString(readyKey) == readyValue && _localKdfSalt != null) {
        return;
      }
      String? newHash;
      String? newProtectedKey;
      String? newSalt;
      if (_localKdfSalt == null) {
        final rng = Random.secure();
        newSalt = base64Encode(List<int>.generate(16, (_) => rng.nextInt(256)));
        final bridge = RustCryptoBridge.instance;
        final newMasterKey = await bridge.deriveMasterKeyB64Async(
          password: masterPassword,
          email: state.email.trim().toLowerCase(),
          kdf: _localKdf,
          kdfIterations: _localKdfIterations,
          kdfMemory: _localKdfMemory,
          kdfParallelism: _localKdfParallelism,
          saltB64: newSalt,
        );
        newHash = await bridge.deriveMasterPasswordHashAsync(
          masterKeyB64: newMasterKey,
          password: masterPassword,
        );
        final stretched = bridge.stretchMasterKeyB64(newMasterKey);
        newProtectedKey = bridge.protectSymmetricKey(_userKeyB64!, stretched);
      }
      final res = await api.claimUsernameLogin(
        username: username,
        masterPasswordHash: currentHash,
        newMasterPasswordHash: newHash,
        protectedUserKey: newProtectedKey,
        kdfSalt: newSalt,
      );
      if (res['usernameLoginReady'] == true) {
        if (newHash != null) {
          _localMasterVerifier = newHash;
          _localKdfSalt = newSalt;
          _protectedUserKey = newProtectedKey;
          _cacheBiometricKey();
          unawaited(_persistOfflineUnlockBlob());
        }
        await prefs.setString(readyKey, readyValue);
      }
    } catch (_) {
      // Username taken / old server without the endpoint / offline:
      // email login keeps working; retry next password sign-in.
    }
  }

  Future<bool> unlockWithMasterPassword(String masterPassword) async {
    if (masterPassword.isEmpty || state.isBusy) return false;
    await (_loadPrefsFuture ?? Future<void>.value());
    final remote = isRemoteServerUrl(state.serverUrl);
    if (remote && state.sessionExpired && state.email.trim().isNotEmpty) {
      // Dead refresh token: a local verifier check + offline cache
      // would reopen the vault with the same dead session forever.
      // Full master-password sign-in mints a fresh session family.
      return signIn(
        serverUrl: state.serverUrl,
        email: state.email,
        masterPassword: masterPassword,
      );
    }
    if (remote &&
        (_localMasterVerifier == null ||
            api.accessToken == null ||
            api.accessToken!.isEmpty)) {
      if (state.email.trim().isEmpty) {
        state = state.copyWith(lastError: 'Session expired — sign in again');
        return false;
      }
      // Cold start offline: verify against protected local key
      // material and open the encrypted vault cache. Online sign-in
      // remains the fallback when no cache exists.
      state = state.copyWith(isBusy: true, clearError: true);
      if (await _tryOfflineMasterUnlock(masterPassword)) {
        final loaded = await ref
            .read(vaultStateProvider.notifier)
            .loadOfflineVaultCache();
        if (loaded) {
          _cacheBiometricKey();
          state = state.copyWith(
            isUnlocked: true,
            isBusy: false,
            clearError: true,
          );
          unawaited(ref.read(vaultStateProvider.notifier).triggerSyncNow());
          return true;
        }
      }
      state = state.copyWith(isBusy: false);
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
        if (synced && _localMasterVerifier != null) {
          await _ensureUsernameLogin(masterPassword, _localMasterVerifier!);
        }
        if (!synced) {
          // Offline: open the encrypted cache instead of bouncing
          // back to sign-in. Pending edits stay queued.
          final loaded = await ref
              .read(vaultStateProvider.notifier)
              .loadOfflineVaultCache();
          if (!loaded) {
            // Token may have expired while locked: one full
            // re-login retry.
            final ok = await signIn(
              serverUrl: state.serverUrl,
              email: state.email,
              masterPassword: masterPassword,
            );
            if (!ok) return false;
          }
        }
      }
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, lastError: e.toString());
      return false;
    }
  }

  Future<bool> unlockWithBiometrics({bool skipPromptForTest = false}) async {
    // Double-tap / auto-prompt + tap must not run two unlock+sync
    // rounds against the same session at once.
    if (_biometricUnlockInFlight) return false;
    _biometricUnlockInFlight = true;
    try {
      return await _unlockWithBiometricsOnce(
        skipPromptForTest: skipPromptForTest,
      );
    } finally {
      _biometricUnlockInFlight = false;
    }
  }

  Future<bool> _unlockWithBiometricsOnce({
    bool skipPromptForTest = false,
  }) async {
    if (!state.biometricEnabled) return false;
    await (_loadPrefsFuture ?? Future<void>.value());
    String? cached;
    if (!skipPromptForTest && _biometricStorageKeyUnlockedThisProcess) {
      // Storage cipher already unlocked in-process: native
      // CryptoObject-bound fingerprint gate first. Cold process:
      // the blob read below is the single prompt.
      try {
        final passed = await NativeAndroidBridge.authenticateFingerprint(
          'Quét vân tay để mở kho',
        );
        if (!passed) return false;
      } catch (_) {
        return false;
      }
    }
    {
      try {
        final raw = await _biometricStorage.read(key: _biometricBlobKey);
        _biometricStorageKeyUnlockedThisProcess = true;
        if (raw != null && raw.isNotEmpty) {
          final blob = jsonDecode(raw) as Map<String, dynamic>;
          if ((blob['email']?.toString() ?? '') == state.email &&
              (blob['serverUrl']?.toString() ?? '') == state.serverUrl) {
            cached = blob['userKeyB64']?.toString();
            _protectedUserKey = blob['protectedUserKey']?.toString();
            _localMasterVerifier = blob['masterVerifier']?.toString();
            _localKdfSalt = blob['kdfSalt']?.toString();
            _localKdf = (blob['kdf'] as num?)?.toInt() ?? _localKdf;
            _localKdfIterations =
                (blob['kdfIterations'] as num?)?.toInt() ?? _localKdfIterations;
            _localKdfMemory = (blob['kdfMemory'] as num?)?.toInt();
            _localKdfParallelism = (blob['kdfParallelism'] as num?)?.toInt();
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
    if (isRemoteServerUrl(state.serverUrl) &&
        (api.accessToken == null || api.accessToken!.isEmpty)) {
      await api.refreshSession();
    }
    // Stay on the unlock screen until the server data is back.
    // Flipping isUnlocked first mounted Home (storage widget etc.)
    // while this sync was still running; those widgets refreshed
    // the same session in parallel and, on any sync failure, the
    // user saw Home flash open then bounce back here with an error.
    state = state.copyWith(isBusy: true, clearError: true);
    if (isRemoteAuthenticated) {
      // Lock wiped items from RAM; restore them from the server.
      var synced = await ref.read(vaultStateProvider.notifier).triggerSyncNow();
      if (!synced && await api.refreshSession()) {
        // Persist the rotated tokens immediately: if the retry below
        // still fails, the blob must not replay the revoked token
        // on the next biometric unlock.
        await _persistBiometricBlob();
        synced = await ref.read(vaultStateProvider.notifier).triggerSyncNow();
      }
      if (!synced) {
        // One retry for a transient network/5xx blip, same as sign-in.
        await Future<void>.delayed(const Duration(seconds: 2));
        synced = await ref.read(vaultStateProvider.notifier).triggerSyncNow();
      }
      if (!synced) {
        // Offline after fingerprint: encrypted cache opens the vault;
        // authentication already passed, nothing is bypassed.
        final loaded = await ref
            .read(vaultStateProvider.notifier)
            .loadOfflineVaultCache();
        if (loaded) {
          state = state.copyWith(
            isUnlocked: true,
            isBusy: false,
            clearError: true,
          );
          return true;
        }
        final detail = ref.read(vaultStateProvider).syncStatus;
        debugPrint('Biometric unlock sync failed: $detail');
        await _wipeEphemeralSecrets();
        state = state.copyWith(
          isUnlocked: false,
          isBusy: false,
          lastError: 'Không tải được dữ liệu từ máy chủ. Kiểm tra mạng rồi thử lại, hoặc nhập mật khẩu chính.',
        );
        return false;
      }
    } else if (isRemoteServerUrl(state.serverUrl)) {
      await _wipeEphemeralSecrets();
      state = state.copyWith(
        isUnlocked: false,
        isBusy: false,
        lastError: 'Phiên đăng nhập đã hết hạn, vui lòng nhập mật khẩu chính.',
      );
      return false;
    }
    state = state.copyWith(isUnlocked: true, isBusy: false, clearError: true);
    return true;
  }

  /// Zero-knowledge Unified Recovery Key (`OVRK-...`) account recovery
  /// against the configured remote server, without wiping vault items.
  ///
  /// Flow: fetch the public recovery KDF salt, derive the verifier
  /// locally from the recovery key, exchange it for the wrapped user
  /// key, unwrap it on-device, re-wrap the SAME user key under the new
  /// master password, submit, then sign in normally (which syncs).
  /// The recovery key and both passwords never leave the device; the
  /// server only sees hashes and wrapped keys. Fail closed: any error
  /// leaves the account untouched and never creates a fresh user key.
  Future<bool> recoverWithUnifiedKey({
    required String email,
    required String recoveryKey,
    required String newMasterPassword,
  }) async {
    if (state.isBusy) return false;
    final trimmedEmail = email.trim().toLowerCase();
    final trimmedKey = recoveryKey.trim().toUpperCase();
    if (!trimmedKey.startsWith('OVRK-') ||
        !trimmedEmail.contains('@') ||
        newMasterPassword.length < 8) {
      state = state.copyWith(lastError: 'Invalid OVRK key or weak password');
      return false;
    }
    final serverUrl = state.serverUrl.trim();
    if (!isRemoteServerUrl(serverUrl) || !isAllowedRemoteServerUrl(serverUrl)) {
      state = state.copyWith(
        lastError: 'Chưa có máy chủ để khôi phục. Đăng nhập một lần để lưu máy chủ rồi thử lại.',
      );
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bridge = RustCryptoBridge.instance;
      api.setServerUrl(serverUrl);

      // Step 1: public recovery KDF parameters (dummy for unknown
      // accounts, so this cannot enumerate registered emails).
      final params = await api.fetchRecoveryChallenge(trimmedEmail);
      final recoverySalt = params['recoverySalt']?.toString() ?? '';
      final recoveryIterations =
          (params['recoveryKdfIterations'] as num?)?.toInt() ?? 200000;
      if (recoverySalt.isEmpty) {
        throw StateError('invalid_recovery_credentials');
      }
      final recKeyB64 = await bridge.deriveMasterKeyB64Async(
        password: trimmedKey,
        email: 'ov-recovery-kit',
        kdf: 0,
        kdfIterations: recoveryIterations,
        saltB64: recoverySalt,
      );
      final recoveryVerifier = await bridge.deriveMasterPasswordHashAsync(
        masterKeyB64: recKeyB64,
        password: trimmedKey,
      );

      // Step 2: verifier exchange for the wrapped user key.
      final challenge = await api.fetchRecoveryChallenge(
        trimmedEmail,
        recoveryVerifier: recoveryVerifier,
      );
      final recoveryEncryptedKey =
          challenge['recoveryEncryptedKey']?.toString() ?? '';
      if (recoveryEncryptedKey.isEmpty) {
        throw StateError('invalid_recovery_credentials');
      }
      final recStretched = bridge.stretchMasterKeyB64(recKeyB64);
      final userKey = bridge.unprotectSymmetricKeyB64(
        recoveryEncryptedKey,
        recStretched,
      );
      if (userKey.isEmpty) {
        throw StateError('invalid_recovery_credentials');
      }

      // Re-wrap the same user key under the new master password
      // (Argon2id + fresh salt, same profile as registration).
      final rng = Random.secure();
      final kdfSalt = base64Encode(
        List<int>.generate(16, (_) => rng.nextInt(256)),
      );
      final newMasterKey = await bridge.deriveMasterKeyB64Async(
        password: newMasterPassword,
        email: trimmedEmail,
        kdf: 1,
        kdfIterations: 3,
        kdfMemory: 64,
        kdfParallelism: 4,
        saltB64: kdfSalt,
      );
      final newMasterHash = await bridge.deriveMasterPasswordHashAsync(
        masterKeyB64: newMasterKey,
        password: newMasterPassword,
      );
      final newStretched = bridge.stretchMasterKeyB64(newMasterKey);
      final newProtectedKey = bridge.protectSymmetricKey(userKey, newStretched);

      await api.submitAccountRecovery(
        email: trimmedEmail,
        recoveryVerifier: recoveryVerifier,
        newMasterPasswordHash: newMasterHash,
        newProtectedUserKey: newProtectedKey,
        kdf: 1,
        kdfIterations: 3,
        kdfMemory: 64,
        kdfParallelism: 4,
        kdfSalt: kdfSalt,
      );
      if (!ref.mounted) return false;

      // Server revoked every old session; sign in fresh with the new
      // password so tokens, protected key and sync are the real ones.
      state = state.copyWith(isBusy: false);
      return await signIn(
        serverUrl: serverUrl,
        email: trimmedEmail,
        masterPassword: newMasterPassword,
      );
    } catch (e) {
      if (!ref.mounted) return false;
      final raw = e.toString();
      state = state.copyWith(
        isBusy: false,
        lastError: raw.contains('invalid_recovery_credentials')
            ? 'Email hoặc khóa khôi phục không đúng.'
            : raw,
      );
      return false;
    }
  }

  Future<void> setDisplayName(String name) async {
    final trimmed = name.trim();
    state = state.copyWith(displayName: trimmed);
    await _savePref((p) => p.setString('ov_display_name', trimmed));
    await _markProfilePending('displayName');
    // Optimistic: queue the encrypted profile update and let it
    // flush/retry in the background; Save never waits on network.
    unawaited(ref.read(vaultStateProvider.notifier).queueProfileSync());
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
    await _markProfilePending('username');
    unawaited(ref.read(vaultStateProvider.notifier).queueProfileSync());
  }

  /// Verifies the user's master password off the UI thread.
  ///
  /// Fast path: compare against the in-RAM verifier captured at sign-in.
  /// After a cold biometric unlock that verifier may be missing (blobs
  /// written before it was persisted), so fall back to the legacy
  /// Android check: fetch the account KDF parameters via prelogin,
  /// derive the master key, and prove the password by unprotecting the
  /// stored user key and matching it against the unlocked vault key.
  /// Returning false merely because the verifier was not in RAM made
  /// Vault+ treat the correct master password as a Vault+ passphrase,
  /// which the server then rejected (and counted as a failed attempt).
  Future<bool> verifyMasterPassword(String password) async {
    if (password.isEmpty || state.email.isEmpty) return false;
    try {
      if (_localMasterVerifier != null) {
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
      }
      if (!isRemoteServerUrl(state.serverUrl) ||
          _protectedUserKey == null ||
          _protectedUserKey!.isEmpty ||
          _userKeyB64 == null ||
          _userKeyB64!.isEmpty) {
        return false;
      }
      api.setServerUrl(state.serverUrl);
      final pre = await api.prelogin(state.email.trim());
      final bridge = RustCryptoBridge.instance;
      final masterKeyB64 = await bridge.deriveMasterKeyB64Async(
        password: password,
        email: state.email.trim().toLowerCase(),
        kdf: pre.kdf,
        kdfIterations: pre.kdfIterations,
        kdfMemory: pre.kdfMemory,
        kdfParallelism: pre.kdfParallelism,
        saltB64: pre.kdfSalt,
      );
      final stretched = bridge.stretchMasterKeyB64(masterKeyB64);
      final recovered = bridge.unprotectSymmetricKeyB64(
        _protectedUserKey!,
        stretched,
      );
      if (recovered != _userKeyB64) return false;
      // Cache for the rest of the session and the biometric blob.
      _localMasterVerifier = await bridge.deriveMasterPasswordHashAsync(
        masterKeyB64: masterKeyB64,
        password: password,
      );
      _localKdfSalt = pre.kdfSalt;
      _localKdf = pre.kdf;
      _localKdfIterations = pre.kdfIterations;
      _localKdfMemory = pre.kdfMemory;
      _localKdfParallelism = pre.kdfParallelism;
      unawaited(_persistBiometricBlob());
      return true;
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
    await _deleteBiometricBlob();
    try {
      await _offlineStorage.delete(key: _offlineUnlockKey);
    } catch (_) {}
    await ref.read(vaultStateProvider.notifier).clearOfflineVaultCache();
    _localMasterVerifier = null;
    _localKdfSalt = null;
    api.setAccessToken(null);
    api.setRefreshToken(null);
    await _wipeEphemeralSecrets();
    ref.read(vaultPlusStateProvider.notifier).clearAll();
    ref.read(vaultStateProvider.notifier).clearRecentSearches();
    await ref.read(vaultStateProvider.notifier).clearWatchtowerScanState();
    ref.read(appSettingsProvider.notifier).clearLocalBackups();
    _pendingProfileIdentity = null;
    _pendingProfileQueuedAt = null;
    _pendingProfileFields.clear();
    state = state.copyWith(
      email: '',
      username: '',
      displayName: '',
      clearAvatar: true,
      clearRecoveryKit: true,
      isAuthenticated: false,
      sessionExpired: false,
      isUnlocked: false,
      // Sign-out revokes fingerprint unlock: after signing back in
      // with the master password it stays OFF until re-enabled with
      // a fingerprint confirmation in Settings.
      biometricEnabled: false,
      clearError: true,
    );
    await _savePref((p) async {
      await p.setBool('ov_authenticated', false);
      await p.setBool(_biometricPrefKey, false);
      await p.remove(_biometricEnrolledKey);
      await p.remove('ov_email');
      await p.remove('ov_username');
      await p.remove('ov_display_name');
      await p.remove('ov_account_avatar');
      await p.remove(_pendingProfileKey);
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

/// Coalesces [entry] into the item outbox: one queued change per
/// item, latest encrypted payload wins, but the original create flag
/// and expected revision are kept so conflict detection still
/// compares against the server version the first edit was based on.
List<Map<String, dynamic>> coalesceItemOutboxEntry(
  List<Map<String, dynamic>> entries,
  Map<String, dynamic> entry,
) {
  final localId = entry['localId'].toString();
  final op = entry['op']?.toString() ?? 'upsert';
  final existingIndex = entries.indexWhere(
    (e) => e['localId'].toString() == localId,
  );
  final merged = Map<String, dynamic>.from(entry);
  if (existingIndex >= 0) {
    final existing = entries[existingIndex];
    final existingOp = existing['op']?.toString() ?? 'upsert';
    // Folder created offline then deleted before first sync: it
    // never existed on the server, so both ops cancel out.
    if (existingOp == 'folderCreate' && op == 'folderDelete') {
      return [
        for (final e in entries)
          if (e['localId'].toString() != localId) e,
      ];
    }
    // Rename of a not-yet-created folder just updates the queued
    // create payload; delete supersedes a queued rename.
    if (existingOp == 'folderCreate' && op == 'folderRename') {
      merged['op'] = 'folderCreate';
    }
    if (op == 'upsert' || existingOp == 'upsert') {
      merged['isCreate'] = existing['isCreate'];
      merged['expectedRevisionDate'] = existing['expectedRevisionDate'];
    }
    // Keep the original queue position: a folderCreate must stay
    // ahead of item saves that reference its temporary id.
    return [
      for (var i = 0; i < entries.length; i++)
        if (i == existingIndex)
          merged
        else if (entries[i]['localId'].toString() != localId)
          entries[i],
    ];
  }
  return [...entries, merged];
}

/// Hidden E2EE account-profile cipher. It is never shown as a vault
/// item; it carries avatar + display name + username between devices.
bool isOpenVaultProfileItem(VaultItem item) =>
    item.name == '__openvault_profile__' ||
    item.customFields.any(
      (f) => f.name == '_ov_account_avatar' || f.name == '_ov_account_profile',
    );

({String? avatarBase64, String? displayName, String? username})
openVaultProfileValues(VaultItem item) {
  String? field(String name) {
    for (final f in item.customFields) {
      if (f.name == name) return f.value;
    }
    return null;
  }

  String? displayName;
  String? username;
  final profileJson = field('_ov_account_profile');
  if (profileJson != null && profileJson.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(profileJson);
      if (decoded is Map) {
        displayName = decoded['displayName']?.toString();
        username = decoded['username']?.toString();
      }
    } catch (_) {}
  }
  return (
    avatarBase64: field('_ov_account_avatar'),
    displayName: displayName,
    username: username,
  );
}

/// Builds the next profile cipher. When [onlyFields] is given and an
/// existing cipher is present, only those fields are replaced, so a
/// display-name edit cannot overwrite a newer avatar/username from
/// another device. Unknown profile-JSON keys and custom fields are
/// preserved.
VaultItem buildOpenVaultProfileItem({
  VaultItem? existing,
  required String id,
  String? avatarBase64,
  String? displayName,
  String? username,
  Set<String>? onlyFields,
}) {
  final current = existing == null
      ? (avatarBase64: null, displayName: null, username: null)
      : openVaultProfileValues(existing);
  bool take(String field) =>
      existing == null || onlyFields == null || onlyFields.contains(field);
  final nextAvatar = take('avatar') ? avatarBase64 : current.avatarBase64;
  final nextDisplay = take('displayName')
      ? (displayName ?? '')
      : (current.displayName ?? displayName ?? '');
  final nextUsername = take('username')
      ? (username ?? '')
      : (current.username ?? username ?? '');

  final profile = <String, dynamic>{};
  final oldJson = existing?.fieldValue('_ov_account_profile');
  if (oldJson != null && oldJson.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(oldJson);
      if (decoded is Map) {
        profile.addAll(decoded.map((k, v) => MapEntry(k.toString(), v)));
      }
    } catch (_) {}
  }
  profile['displayName'] = nextDisplay;
  profile['username'] = nextUsername;

  final fields = <VaultCustomField>[
    for (final f in existing?.customFields ?? const <VaultCustomField>[])
      if (f.name != '_ov_account_avatar' && f.name != '_ov_account_profile') f,
    if (nextAvatar != null)
      VaultCustomField(name: '_ov_account_avatar', value: nextAvatar),
    VaultCustomField(name: '_ov_account_profile', value: jsonEncode(profile)),
  ];
  final base =
      existing ??
      VaultItem(
        id: id,
        kind: VaultItemKind.secureNote,
        name: '__openvault_profile__',
      );
  return base.copyWith(
    id: id,
    kind: VaultItemKind.secureNote,
    name: '__openvault_profile__',
    clearFolder: true,
    favorite: false,
    customFields: fields,
    clearDeletedDate: true,
  );
}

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
    this.pendingSyncItemIds = const {},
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

  /// Items saved locally whose encrypted change is still queued for
  /// the server (optimistic save outbox). UI can mark them pending;
  /// they are never silently reverted on a sync failure.
  final Set<String> pendingSyncItemIds;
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
    Set<String>? pendingSyncItemIds,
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
      pendingSyncItemIds: pendingSyncItemIds ?? this.pendingSyncItemIds,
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

  // Hidden profile cipher retained outside state.items so a name edit
  // updates the same server cipher instead of creating duplicates or
  // being reverted by the next full sync. [_profileSyncKnown] is
  // false until a full sync/cache load proves whether it exists.
  VaultItem? _profileItem;
  bool _profileSyncKnown = false;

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
    ref.onDispose(() => _itemOutboxRetryTimer?.cancel());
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

  /// RFC 4122 v4 UUID for optimistic creates: the server accepts it
  /// as the cipher id / idempotency key.
  String _newUuid() {
    final bytes = List<int>.generate(16, (_) => _rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  void clearVault() {
    _isDemoSeeded = false;
    _defaultFoldersEnsured = false;
    _profileItem = null;
    _profileSyncKnown = false;
    _breachedItemIds.clear();
    _breachedItemIdHashes.clear();
    _phishingItemIds.clear();
    _phishingItemIdHashes.clear();
    _watchtowerPhishingScanned = false;
    _passkeySupportedDomains.clear();
    _totpSupportedDomains.clear();
    _securityIndexEtag = null;
    _watchtowerRemoteScanned = false;
    _watchtowerMonthlyHistoryByScope = const {};
    _watchtowerMonthlyHistoryLoaded = false;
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
        'allowSubdomain': ref.read(appSettingsProvider).allowSubdomainAutofill,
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
    // Optimistic creates use a client id; if an older server assigns
    // its own id, the alias keeps an already-open detail screen (and
    // any route holding the client id) resolving to the same item.
    final resolved = _itemIdAliases[id] ?? id;
    for (final item in state.items) {
      if (item.id == resolved || item.id == id) return item;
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
    final accountUserId = auth.userId;
    final candidates = <String>{
      if (ovbkUserId != null && ovbkUserId.isNotEmpty) ovbkUserId,
      if (accountUserId != null && accountUserId.isNotEmpty) accountUserId,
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
      if (decoded['format'] == 'openvault-zero-knowledge-snapshot' ||
          decoded['format'] == 'openvault-encrypted-export') {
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

  // --- Encrypted local vault cache (outer vault offline) --------------
  // After each successful sync the vault is re-encrypted with the
  // user key (Bitwarden CipherStrings, same codec as the server
  // payload) into app-private storage. No plaintext titles,
  // usernames, URLs or secrets are persisted. Offline unlock still
  // requires master password/biometric verification first.
  Future<File> _vaultCacheFile() async {
    final auth = ref.read(authStateProvider);
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/vault_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    final key = crypto.sha256
        .convert(utf8.encode('${auth.serverUrl}|${auth.email}'))
        .toString();
    return File('${dir.path}/$key.json');
  }

  Future<void> _persistEncryptedVaultCache() async {
    final auth = ref.read(authStateProvider.notifier);
    final userKey = auth.userKeyB64;
    if (userKey == null) return;
    try {
      final payload = {
        'version': 1,
        'savedAt': DateTime.now().toUtc().toIso8601String(),
        'folders': [
          for (final f in state.folders)
            {
              'id': f.id,
              'name': encryptFolderName(f.name, userKey),
              'revisionDate': f.revisionDate,
            },
        ],
        'ciphers': [
          for (final item in state.items)
            {
              ...encryptVaultItem(item, userKey),
              'id': item.id,
              'revisionDate': item.revisionDate,
              'deletedDate': item.deletedDate,
            },
        ],
        if (_profileItem != null)
          'profileCipher': {
            ...encryptVaultItem(_profileItem!, userKey),
            'id': _profileItem!.id,
            'revisionDate': _profileItem!.revisionDate,
            'deletedDate': _profileItem!.deletedDate,
          },
      };
      final file = await _vaultCacheFile();
      await file.writeAsString(jsonEncode(payload), flush: true);
    } catch (_) {}
  }

  /// Loads the encrypted cache after offline authentication.
  /// Returns false when no usable cache exists (fail closed).
  Future<bool> loadOfflineVaultCache() async {
    final auth = ref.read(authStateProvider.notifier);
    final userKey = auth.userKeyB64;
    if (userKey == null) return false;
    try {
      final file = await _vaultCacheFile();
      if (!await file.exists()) return false;
      final payload =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final folders = <VaultFolder>[];
      for (final raw in (payload['folders'] as List? ?? const [])) {
        try {
          folders.add(
            decryptVaultFolder(Map<String, dynamic>.from(raw as Map), userKey),
          );
        } catch (_) {}
      }
      final items = <VaultItem>[];
      for (final raw in (payload['ciphers'] as List? ?? const [])) {
        try {
          items.add(
            decryptVaultItem(Map<String, dynamic>.from(raw as Map), userKey),
          );
        } catch (_) {}
      }
      final rawProfile = payload['profileCipher'];
      if (rawProfile is Map) {
        try {
          _profileItem = decryptVaultItem(
            Map<String, dynamic>.from(rawProfile),
            userKey,
          );
          _profileSyncKnown = true;
          final values = openVaultProfileValues(_profileItem!);
          await auth.applySyncedProfile(
            avatarBase64: values.avatarBase64,
            displayName: values.displayName,
            username: values.username,
          );
        } catch (_) {}
      }
      if (items.isEmpty && folders.isEmpty) return false;
      _isDemoSeeded = false;
      state = state.copyWith(
        folders: folders,
        items: items,
        syncStatus: 'Offline — cached vault',
      );
      syncAutofillSnapshot();
      await _restorePendingItemOutbox(userKey);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> clearOfflineVaultCache() async {
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/vault_cache');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    await _persistItemOutbox(const []);
    state = state.copyWith(pendingSyncItemIds: const {});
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

      // Legacy E2EE profile sync: avatar + display name live in a
      // hidden secure-note cipher, not Gravatar/server profile. A
      // pending local edit (marker and/or encrypted outbox entry)
      // wins over the older server copy until it lands; otherwise a
      // full sync after restart reverted the edited display name.
      if (isDelta &&
          _profileItem != null &&
          (payload['hardDeletedCipherIds'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .contains(_profileItem!.id)) {
        _profileItem = null;
        _profileSyncKnown = true;
      }
      final profileCandidates = <VaultItem>[
        ...nextItems.where(isOpenVaultProfileItem),
        if (isDelta &&
            _profileItem != null &&
            !nextItems.any((i) => i.id == _profileItem!.id))
          _profileItem!,
      ]..sort((a, b) => (b.revisionDate ?? '').compareTo(a.revisionDate ?? ''));
      final queuedEntries = await _loadItemOutbox();
      final hasQueuedProfile = queuedEntries.any((e) => e['profile'] == true);
      if (profileCandidates.isNotEmpty) {
        _profileItem = profileCandidates.first;
        _profileSyncKnown = true;
        _itemServerRevisionDates[_profileItem!.id] = _profileItem!.revisionDate;
        if (!auth.hasPendingProfileSync && !hasQueuedProfile) {
          final values = openVaultProfileValues(_profileItem!);
          await auth.applySyncedProfile(
            avatarBase64: values.avatarBase64,
            displayName: values.displayName,
            username: values.username,
          );
        }
      } else if (!isDelta) {
        _profileItem = null;
        _profileSyncKnown = true;
      }
      nextItems = nextItems
          .where((i) => !isOpenVaultProfileItem(i))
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
      unawaited(_persistEncryptedVaultCache());
      // Queued optimistic edits (offline/app-kill) overlay the synced
      // state and flush in the background.
      unawaited(_restorePendingItemOutbox(userKey));
      if (auth.hasPendingProfileSync && !hasQueuedProfile) {
        unawaited(queueProfileSync());
      }
      // Keep the signed-in device count current without waiting for
      // the user to open Account > Devices.
      unawaited(refreshDevices(reportStatus: false));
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

  // --- Optimistic item save outbox -------------------------------------
  // Tapping Save must return immediately: the item is encrypted and
  // applied locally first, then the encrypted payload is queued in a
  // persistent outbox and sent in the background. Only Bitwarden
  // CipherStrings are persisted — never plaintext secrets. Entries
  // coalesce per item (latest edit wins, original create/expected
  // revision kept), retry after failure/reconnect/unlock, and a 409
  // surfaces through the existing conflict flow instead of
  // overwriting newer server data.
  static const _itemOutboxKey = 'ov_item_outbox_v1';
  bool _flushingItemOutbox = false;
  bool _flushItemOutboxAgain = false;
  Future<void> _itemOutboxWriteChain = Future<void>.value();
  final Map<String, String?> _itemServerRevisionDates = {};
  Timer? _itemOutboxRetryTimer;
  final Map<String, String> _itemIdAliases = {};

  Future<List<Map<String, dynamic>>> _loadItemOutbox() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_itemOutboxKey) ?? const [];
      return [
        for (final entry in raw)
          if (jsonDecode(entry) is Map<String, dynamic>)
            jsonDecode(entry) as Map<String, dynamic>,
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _persistItemOutbox(List<Map<String, dynamic>> entries) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_itemOutboxKey, [
        for (final entry in entries) jsonEncode(entry),
      ]);
    } catch (_) {}
  }

  /// Serializes outbox load/persist so rapid taps cannot overwrite
  /// each other's queued entry; coalescing keeps only the final state.
  Future<void> _enqueueItemOutbox(Map<String, dynamic> entry) {
    _itemOutboxWriteChain = _itemOutboxWriteChain.then((_) async {
      try {
        final entries = await _loadItemOutbox();
        await _persistItemOutbox(coalesceItemOutboxEntry(entries, entry));
      } catch (_) {}
    });
    return _itemOutboxWriteChain;
  }

  /// Queues the current account profile (display name/username, with
  /// avatar preserved) as an encrypted hidden-cipher update. Returns
  /// after the durable outbox write; network flush/retry is
  /// background. If sync has not yet proved whether a profile cipher
  /// exists, the pending marker makes the next sync queue it then.
  Future<void> queueProfileSync() async {
    final auth = ref.read(authStateProvider.notifier);
    final authState = ref.read(authStateProvider);
    if (!isRemoteServerUrl(authState.serverUrl) ||
        !authState.isAuthenticated ||
        auth.userKeyB64 == null ||
        !auth.hasPendingProfileSync) {
      return;
    }
    if (!_profileSyncKnown && _profileItem == null) return;
    final existing = _profileItem;
    final local = buildOpenVaultProfileItem(
      existing: existing,
      id: existing?.id ?? _newUuid(),
      avatarBase64: authState.avatarBase64,
      displayName: authState.displayName,
      username: authState.username,
      onlyFields: auth.pendingProfileFields,
    );
    _profileItem = local;
    _profileSyncKnown = true;
    final encrypted = encryptVaultItem(local, auth.userKeyB64!);
    if (existing == null) encrypted['id'] = local.id;
    state = state.copyWith(
      pendingSyncItemIds: {...state.pendingSyncItemIds, local.id},
      syncStatus: 'Pending sync',
    );
    await _enqueueItemOutbox({
      'localId': local.id,
      'isCreate': existing == null,
      'expectedRevisionDate':
          _itemServerRevisionDates[local.id] ?? existing?.revisionDate,
      'encrypted': encrypted,
      'queuedAt': DateTime.now().toUtc().toIso8601String(),
      'profile': true,
      'profileFields': auth.pendingProfileFields.toList(growable: false),
      'profileQueuedAt': auth.pendingProfileQueuedAt,
    });
    unawaited(flushItemOutbox());
  }

  /// Saves [draft] locally right away and queues the encrypted change
  /// for background sync. Returns the local item synchronously so the
  /// editor can pop without waiting for the network.
  VaultItem saveItemOptimistic(VaultItem draft) {
    final auth = ref.read(authStateProvider.notifier);
    final authState = ref.read(authStateProvider);
    // Queue whenever this is a remote account with an unlocked key,
    // even offline / token-expired: the encrypted outbox syncs when
    // the network and session return.
    if (!isRemoteServerUrl(authState.serverUrl) ||
        !authState.isAuthenticated ||
        auth.userKeyB64 == null) {
      return upsertItem(draft);
    }
    final isCreate = draft.id.isEmpty;
    final local = upsertItem(isCreate ? draft.copyWith(id: _newUuid()) : draft);
    final encrypted = encryptVaultItem(local, auth.userKeyB64!);
    if (isCreate) {
      // Client-generated id doubles as the idempotency key on
      // servers that support it; older servers ignore it and the
      // returned id is aliased to this one.
      encrypted['id'] = local.id;
    }
    state = state.copyWith(
      pendingSyncItemIds: {...state.pendingSyncItemIds, local.id},
      syncStatus: 'Pending sync',
    );
    unawaited(() async {
      await _enqueueItemOutbox({
        'localId': local.id,
        'isCreate': isCreate,
        'expectedRevisionDate':
            _itemServerRevisionDates[draft.id] ?? draft.revisionDate,
        'encrypted': encrypted,
        'queuedAt': DateTime.now().toUtc().toIso8601String(),
      });
      await flushItemOutbox();
    }());
    return local;
  }

  /// Sends queued encrypted item changes. Safe to call repeatedly;
  /// failures keep the entry queued and schedule a retry.
  Future<void> flushItemOutbox() async {
    // Queued/retry flushes can fire after the provider is disposed
    // (sign-out teardown, container dispose in tests): the durable
    // outbox entry stays queued for the next session instead of
    // touching a dead Ref.
    if (!ref.mounted) return;
    if (_flushingItemOutbox) {
      _flushItemOutboxAgain = true;
      return;
    }
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated || _failIfRemoteSessionExpired()) {
      return;
    }
    _flushingItemOutbox = true;
    try {
      var entries = await _loadItemOutbox();
      if (!ref.mounted || entries.isEmpty) return;
      state = state.copyWith(
        pendingSyncItemIds: {
          for (final e in entries)
            if (!(e['op']?.toString() ?? '').startsWith('folder'))
              e['localId'].toString(),
        },
      );
      for (final entry in List.of(entries)) {
        final localId = entry['localId'].toString();
        try {
          final op = entry['op']?.toString() ?? 'upsert';
          if (op.startsWith('folder')) {
            final folderId = entry['folderId'].toString();
            try {
              if (op == 'folderCreate') {
                final res = await auth.api.createFolder(
                  entry['encryptedName'].toString(),
                );
                final real = decryptVaultFolder(res, auth.userKeyB64!);
                // Remap the temporary id everywhere: folder list,
                // items already moved into it locally, and queued
                // item payloads still waiting behind this entry.
                final queued = await _loadItemOutbox();
                await _persistItemOutbox([
                  for (final e in queued)
                    if (!(e['localId'].toString() == localId &&
                        e['queuedAt'] == entry['queuedAt']))
                      if (e['encrypted'] is Map &&
                          (e['encrypted'] as Map)['folderId'] == folderId)
                        {
                          ...e,
                          'encrypted': {
                            ...(e['encrypted'] as Map),
                            'folderId': real.id,
                          },
                        }
                      else
                        e,
                ]);
                state = state.copyWith(
                  folders: [
                    for (final f in state.folders) f.id == folderId ? real : f,
                  ],
                  items: [
                    for (final i in state.items)
                      i.folderId == folderId
                          ? i.copyWith(folderId: real.id)
                          : i,
                  ],
                );
                syncAutofillSnapshot();
                continue;
              } else if (op == 'folderRename') {
                await auth.api.updateFolder(
                  folderId,
                  entry['encryptedName'].toString(),
                );
              } else if (op == 'folderDelete') {
                await auth.api.deleteFolder(folderId);
              }
            } on ApiException catch (e) {
              // Already gone / never landed: goal achieved.
              if (e.statusCode != 404) rethrow;
            }
            entries = [
              for (final e in await _loadItemOutbox())
                if (!(e['localId'].toString() == localId &&
                    e['queuedAt'] == entry['queuedAt']))
                  e,
            ];
            await _persistItemOutbox(entries);
            continue;
          }
          if (op != 'upsert') {
            try {
              if (op == 'softDelete') {
                await auth.api.softDeleteCipher(localId);
              } else if (op == 'restore') {
                await auth.api.restoreCipher(localId);
              } else if (op == 'purge') {
                await auth.api.deleteCipherPermanently(localId);
              }
            } on ApiException catch (e) {
              // Created offline then deleted before first sync:
              // server never had it, goal already achieved.
              if (e.statusCode != 404) rethrow;
            }
            entries = [
              for (final e in await _loadItemOutbox())
                if (!(e['localId'].toString() == localId &&
                    e['queuedAt'] == entry['queuedAt']))
                  e,
            ];
            await _persistItemOutbox(entries);
            continue;
          }
          final encrypted = Map<String, dynamic>.from(
            entry['encrypted'] as Map,
          );
          final res = entry['isCreate'] == true
              ? await auth.api.createCipher(encrypted)
              : await auth.api.updateCipher(
                  localId,
                  encrypted,
                  expectedRevisionDate: entry['expectedRevisionDate']
                      ?.toString(),
                );
          final saved = decryptVaultItem(res, auth.userKeyB64!);
          _itemServerRevisionDates[saved.id] = saved.revisionDate;
          _itemServerRevisionDates[localId] = saved.revisionDate;
          if (saved.id != localId) _itemIdAliases[localId] = saved.id;
          entries = await _loadItemOutbox();
          final newerQueued = entries.any(
            (e) =>
                e['localId'].toString() == localId &&
                e['queuedAt'] != entry['queuedAt'],
          );
          entries = [
            for (final e in entries)
              if (!(e['localId'].toString() == localId &&
                  e['queuedAt'] == entry['queuedAt']))
                // A rapid follow-up edit queued while this request was
                // in flight is based on this just-saved server version,
                // not the stale revision it was created with.
                e['localId'].toString() == localId
                    ? {
                        ...e,
                        'isCreate': false,
                        'expectedRevisionDate': saved.revisionDate,
                      }
                    : e,
          ];
          await _persistItemOutbox(entries);
          if (entry['profile'] == true) {
            _profileSyncKnown = true;
            if (!newerQueued) {
              _profileItem = saved;
              await auth.markProfileSynced(
                entry['profileQueuedAt']?.toString(),
              );
              unawaited(_persistEncryptedVaultCache());
            }
          } else if (!newerQueued) {
            final list = List<VaultItem>.from(state.items);
            final idx = list.indexWhere(
              (i) => i.id == localId || i.id == saved.id,
            );
            if (idx >= 0) {
              list[idx] = saved;
            } else {
              list.insert(0, saved);
            }
            state = state.copyWith(items: list);
            syncAutofillSnapshot();
          }
        } on SyncConflictException catch (e) {
          final serverItem = decryptVaultItem(e.serverCipher, auth.userKeyB64!);
          if (entry['profile'] == true) {
            // Profile conflict: rebase only the fields edited here
            // onto the newest server profile (avatar/other fields
            // from another device survive), then retry in background.
            final authState = ref.read(authStateProvider);
            final fields = auth.pendingProfileFields.isEmpty
                ? const {'displayName'}
                : auth.pendingProfileFields;
            final merged = buildOpenVaultProfileItem(
              existing: serverItem,
              id: serverItem.id,
              avatarBase64: authState.avatarBase64,
              displayName: authState.displayName,
              username: authState.username,
              onlyFields: fields,
            );
            _profileItem = merged;
            _profileSyncKnown = true;
            _itemServerRevisionDates[merged.id] = e.serverRevisionDate;
            entries = [
              for (final x in await _loadItemOutbox())
                if (x['localId'].toString() != localId) x,
              {
                'localId': merged.id,
                'isCreate': false,
                'expectedRevisionDate': e.serverRevisionDate,
                'encrypted': encryptVaultItem(merged, auth.userKeyB64!),
                'queuedAt': DateTime.now().toUtc().toIso8601String(),
                'profile': true,
                'profileFields': fields.toList(growable: false),
                'profileQueuedAt': auth.pendingProfileQueuedAt,
              },
            ];
            await _persistItemOutbox(entries);
            _flushItemOutboxAgain = true;
            state = state.copyWith(syncStatus: 'Pending sync');
            continue;
          }
          // Never overwrite newer server data: drop the queued entry
          // (retrying would loop) and surface the existing conflict
          // resolution UI, keeping the local edit visible/pending.
          final localItem = findById(localId);
          entries = [
            for (final x in await _loadItemOutbox())
              if (x['localId'].toString() != localId) x,
          ];
          await _persistItemOutbox(entries);
          if (localItem != null) {
            addConflict(
              VaultConflict(
                itemId: localId,
                localVersion: localItem,
                serverVersion: serverItem,
                serverRevisionDate: e.serverRevisionDate,
              ),
            );
          }
          _flushItemOutboxAgain = false;
          state = state.copyWith(syncStatus: 'Conflict (409)');
        } catch (e) {
          if (!ref.mounted) return;
          // Offline / server error: keep the encrypted entry queued,
          // keep the local edit, retry shortly and on next sync.
          _flushItemOutboxAgain = false;
          state = state.copyWith(syncStatus: 'Pending sync — will retry');
          _itemOutboxRetryTimer?.cancel();
          _itemOutboxRetryTimer = Timer(
            const Duration(seconds: 30),
            () => unawaited(flushItemOutbox()),
          );
          return;
        }
      }
      final remaining = await _loadItemOutbox();
      state = state.copyWith(
        pendingSyncItemIds: {
          for (final e in remaining)
            if (!(e['op']?.toString() ?? '').startsWith('folder'))
              e['localId'].toString(),
          // Conflicted items stay marked until resolved.
          for (final c in state.pendingConflicts) c.itemId,
        },
        syncStatus: remaining.isEmpty && state.pendingConflicts.isEmpty
            ? 'Synced'
            : state.syncStatus,
      );
    } finally {
      _flushingItemOutbox = false;
      if (_flushItemOutboxAgain && ref.mounted) {
        _flushItemOutboxAgain = false;
        unawaited(flushItemOutbox());
      }
    }
  }

  /// After a server sync (e.g. cold login), overlay still-queued
  /// encrypted edits onto the synced state so an edit made before an
  /// app kill/offline period is visible immediately, then flush.
  Future<void> _restorePendingItemOutbox(String userKey) async {
    final entries = await _loadItemOutbox();
    if (entries.isEmpty) return;
    final auth = ref.read(authStateProvider.notifier);
    var list = List<VaultItem>.from(state.items);
    var folders = List<VaultFolder>.from(state.folders);
    for (final entry in entries) {
      final op = entry['op']?.toString() ?? 'upsert';
      if (op.startsWith('folder')) {
        final folderId = entry['folderId'].toString();
        if (op == 'folderCreate') {
          if (!folders.any((f) => f.id == folderId)) {
            folders.add(
              VaultFolder(
                id: folderId,
                name: decryptVaultFolder({
                  'id': folderId,
                  'name': entry['encryptedName'],
                }, userKey).name,
                revisionDate: entry['queuedAt']?.toString(),
              ),
            );
          }
        } else if (op == 'folderRename') {
          final name = decryptVaultFolder({
            'id': folderId,
            'name': entry['encryptedName'],
          }, userKey).name;
          folders = [
            for (final f in folders)
              f.id == folderId
                  ? VaultFolder(
                      id: f.id,
                      name: name,
                      revisionDate: f.revisionDate,
                    )
                  : f,
          ];
        } else if (op == 'folderDelete') {
          folders = folders.where((f) => f.id != folderId).toList();
          list = [
            for (final i in list)
              i.folderId == folderId ? i.copyWith(clearFolder: true) : i,
          ];
        }
        continue;
      }
      if (op != 'upsert') {
        final id = entry['localId'].toString();
        if (op == 'purge') {
          list = list.where((i) => i.id != id).toList();
        } else {
          list = [
            for (final i in list)
              if (i.id == id)
                op == 'softDelete'
                    ? i.copyWith(deletedDate: entry['queuedAt']?.toString())
                    : i.copyWith(clearDeletedDate: true)
              else
                i,
          ];
        }
        continue;
      }
      try {
        final payload = Map<String, dynamic>.from(entry['encrypted'] as Map);
        payload['id'] = entry['localId'];
        payload['revisionDate'] = entry['queuedAt'];
        final item = decryptVaultItem(payload, userKey);
        if (entry['profile'] == true || isOpenVaultProfileItem(item)) {
          _profileItem = item;
          _profileSyncKnown = true;
          final values = openVaultProfileValues(item);
          final rawFields = entry['profileFields'];
          await auth.restorePendingProfile(
            avatarBase64: values.avatarBase64,
            displayName: values.displayName,
            username: values.username,
            fields: rawFields is List
                ? rawFields.map((e) => e.toString()).toSet()
                : const {'displayName'},
            queuedAt: entry['profileQueuedAt']?.toString(),
          );
          continue;
        }
        final idx = list.indexWhere((i) => i.id == item.id);
        if (idx >= 0) {
          list[idx] = item;
        } else {
          list.insert(0, item);
        }
      } catch (_) {}
    }
    state = state.copyWith(
      items: list,
      folders: folders,
      pendingSyncItemIds: {
        for (final e in entries)
          if (!(e['op']?.toString() ?? '').startsWith('folder'))
            e['localId'].toString(),
      },
      syncStatus: 'Pending sync',
    );
    syncAutofillSnapshot();
    unawaited(flushItemOutbox());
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
      _itemServerRevisionDates[saved.id] = saved.revisionDate;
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

  void _queueItemOp(String op, String id) {
    state = state.copyWith(
      pendingSyncItemIds: {...state.pendingSyncItemIds, id},
      syncStatus: 'Pending sync',
    );
    unawaited(() async {
      await _enqueueItemOutbox({
        'localId': id,
        'op': op,
        'isCreate': false,
        'expectedRevisionDate': null,
        'queuedAt': DateTime.now().toUtc().toIso8601String(),
      });
      await flushItemOutbox();
    }());
  }

  bool get _isRemoteAccount {
    final authState = ref.read(authStateProvider);
    return isRemoteServerUrl(authState.serverUrl) && authState.isAuthenticated;
  }

  Future<bool> syncSoftDelete(String id) async {
    softDelete(id);
    if (_isRemoteAccount) _queueItemOp('softDelete', id);
    return true;
  }

  Future<bool> syncRestore(String id) async {
    restore(id);
    if (_isRemoteAccount) _queueItemOp('restore', id);
    return true;
  }

  Future<bool> syncPurge(String id) async {
    purge(id);
    if (_isRemoteAccount) _queueItemOp('purge', id);
    return true;
  }

  void _queueFolderOp(String op, String folderId, {String? encryptedName}) {
    state = state.copyWith(syncStatus: 'Pending sync');
    unawaited(() async {
      await _enqueueItemOutbox({
        'localId': 'folder:$folderId',
        'op': op,
        'folderId': folderId,
        'encryptedName': ?encryptedName,
        'isCreate': false,
        'expectedRevisionDate': null,
        'queuedAt': DateTime.now().toUtc().toIso8601String(),
      });
      await flushItemOutbox();
    }());
  }

  /// Optimistic: the folder appears immediately under a temporary
  /// id; the encrypted create queues in the background and the
  /// real server id is remapped into folders/items/queued saves
  /// when it lands. Offline or server failure keeps the local
  /// folder and retries — never blocks, never loses the change.
  Future<VaultFolder?> syncCreateFolder(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return null;
    final auth = ref.read(authStateProvider.notifier);
    final authState = ref.read(authStateProvider);
    if (!isRemoteServerUrl(authState.serverUrl) ||
        !authState.isAuthenticated ||
        auth.userKeyB64 == null) {
      return createFolder(clean);
    }
    final folder = VaultFolder(
      id: 'local-folder-${_newUuid()}',
      name: clean,
      revisionDate: DateTime.now().toUtc().toIso8601String(),
    );
    state = state.copyWith(folders: [...state.folders, folder]);
    _queueFolderOp(
      'folderCreate',
      folder.id,
      encryptedName: encryptFolderName(clean, auth.userKeyB64!),
    );
    return folder;
  }

  Future<bool> syncRenameFolder(String id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return false;
    final auth = ref.read(authStateProvider.notifier);
    final authState = ref.read(authStateProvider);
    state = state.copyWith(
      folders: [
        for (final f in state.folders)
          f.id == id
              ? VaultFolder(id: f.id, name: clean, revisionDate: f.revisionDate)
              : f,
      ],
    );
    if (isRemoteServerUrl(authState.serverUrl) &&
        authState.isAuthenticated &&
        auth.userKeyB64 != null) {
      _queueFolderOp(
        'folderRename',
        id,
        encryptedName: encryptFolderName(clean, auth.userKeyB64!),
      );
    }
    return true;
  }

  Future<bool> syncDeleteFolder(String id) async {
    final auth = ref.read(authStateProvider.notifier);
    final authState = ref.read(authStateProvider);
    // Deleting a folder never deletes its items: they become
    // unfiled, matching the server (folder_id = NULL).
    state = state.copyWith(
      folders: state.folders.where((f) => f.id != id).toList(),
      items: [
        for (final i in state.items)
          i.folderId == id ? i.copyWith(clearFolder: true) : i,
      ],
    );
    syncAutofillSnapshot();
    if (isRemoteServerUrl(authState.serverUrl) &&
        authState.isAuthenticated &&
        auth.userKeyB64 != null) {
      _queueFolderOp('folderDelete', id);
    }
    return true;
  }

  Future<bool> syncToggleFavorite(String id) async {
    final item = findById(id);
    if (item == null) return false;
    // Optimistic: star flips immediately, encrypted change coalesces
    // in the outbox. Rapid taps send only the final state (or a
    // serialized follow-up based on the just-saved revision), so
    // they cannot 409 against each other. Offline/server failures
    // stay queued as pending sync instead of reverting the star.
    saveItemOptimistic(item.copyWith(favorite: !item.favorite));
    return true;
  }

  Future<bool> refreshDevices({bool reportStatus = true}) async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) return true;
    try {
      final rows = await auth.api.listDevices();
      final currentDevId = auth.api.deviceIdentifier;
      final realDeviceName = await NativeAndroidBridge.getDeviceName();

      DateTime? parseDate(String value) => DateTime.tryParse(value);
      String earliest(Iterable<String> values) {
        String? best;
        DateTime? bestDate;
        for (final value in values) {
          final date = parseDate(value);
          if (date == null) continue;
          if (bestDate == null || date.isBefore(bestDate)) {
            best = value;
            bestDate = date;
          }
        }
        return best ?? '';
      }

      String latest(Iterable<String> values) {
        String? best;
        DateTime? bestDate;
        for (final value in values) {
          final date = parseDate(value);
          if (date == null) continue;
          if (bestDate == null || date.isAfter(bestDate)) {
            best = value;
            bestDate = date;
          }
        }
        return best ?? '';
      }

      final sessions = <DeviceSession>[];
      for (final r in rows) {
        final sessionId = (r['sessionId'] ?? r['id'] ?? '').toString();
        if (sessionId.isEmpty) continue;
        final deviceId = (r['deviceId'] ?? '').toString().trim();
        final isCurrent =
            r['isCurrent'] == true ||
            (deviceId.isNotEmpty && deviceId == currentDevId);
        var label = (r['deviceLabel'] ?? r['deviceName'] ?? 'Device')
            .toString()
            .trim();
        if (label.isEmpty) label = 'Device';
        // Sessions created before real device names were sent carry
        // the generic label; show this phone's real name for the
        // current device instead.
        if (isCurrent &&
            realDeviceName != null &&
            realDeviceName.isNotEmpty &&
            (label == 'OpenVault Android' || label == 'Device')) {
          label = realDeviceName;
        }
        final createdAt = (r['createdAt'] ?? '').toString();
        sessions.add(
          DeviceSession(
            id: sessionId,
            deviceLabel: label,
            createdAt: createdAt,
            lastUsedAt: (r['lastUsedAt'] ?? r['createdAt'] ?? '').toString(),
            isCurrent: isCurrent,
            deviceId: deviceId,
            firstLoginAt: (r['firstLoginAt'] ?? createdAt).toString(),
            sessionIds: [sessionId],
            currentSessionId: isCurrent ? sessionId : '',
          ),
        );
      }

      // One row per physical device: repeated sign-ins create one
      // refresh-token family each, which used to show as duplicate
      // devices. Group by the stable device identifier. Sessions
      // from before the identifier was persisted each carry a
      // different random id, so this phone's own sessions (matched
      // by its real device name) group by label instead; other
      // devices keep grouping by id so two identical models owned
      // by the user stay separate rows.
      final ownLabel = realDeviceName?.trim().toLowerCase();
      final groups = <String, List<DeviceSession>>{};
      for (final session in sessions) {
        final normalizedLabel = session.deviceLabel.trim().toLowerCase();
        final generic =
            normalizedLabel == 'device' ||
            normalizedLabel == 'openvault android';
        final isOwnPhone =
            !generic && ownLabel != null && normalizedLabel == ownLabel;
        final key = isOwnPhone
            ? 'label:$normalizedLabel'
            : session.deviceId.isNotEmpty
            ? 'id:${session.deviceId}'
            : generic
            ? 'session:${session.id}'
            : 'label:$normalizedLabel';
        groups.putIfAbsent(key, () => []).add(session);
      }

      final mapped = <DeviceSession>[];
      for (final group in groups.values) {
        final sorted = [...group]
          ..sort((a, b) {
            final aDate = parseDate(a.lastUsedAt);
            final bDate = parseDate(b.lastUsedAt);
            if (aDate == null && bDate == null) return 0;
            if (aDate == null) return 1;
            if (bDate == null) return -1;
            return bDate.compareTo(aDate);
          });
        final current = sorted.where((d) => d.isCurrent).firstOrNull;
        final representative = current ?? sorted.first;
        final firstLoginAt = earliest([
          for (final d in sorted)
            d.firstLoginAt.isNotEmpty ? d.firstLoginAt : d.createdAt,
        ]);
        mapped.add(
          DeviceSession(
            id: representative.id,
            deviceLabel: representative.deviceLabel,
            createdAt: firstLoginAt,
            lastUsedAt: latest([for (final d in sorted) d.lastUsedAt]),
            isCurrent: current != null,
            deviceId: representative.deviceId,
            firstLoginAt: firstLoginAt,
            sessionIds: [for (final d in sorted) d.id],
            currentSessionId: current?.id ?? '',
          ),
        );
      }
      mapped.sort((a, b) {
        if (a.isCurrent != b.isCurrent) return a.isCurrent ? -1 : 1;
        final aDate = parseDate(a.lastUsedAt);
        final bDate = parseDate(b.lastUsedAt);
        if (aDate == null && bDate == null) return 0;
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        return bDate.compareTo(aDate);
      });

      state = state.copyWith(
        devices: mapped,
        syncStatus: reportStatus ? 'Synced' : state.syncStatus,
      );
      return true;
    } catch (e) {
      if (reportStatus) {
        state = state.copyWith(syncStatus: 'Device sync error: $e');
      }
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
    final device = state.devices.where((d) => d.id == deviceId).firstOrNull;
    final rawSessionIds = device == null || device.sessionIds.isEmpty
        ? [deviceId]
        : device.sessionIds;
    // Revoking this device must remove its duplicate sessions first;
    // once the current session is gone the rest can no longer be
    // authorised, so the current session always goes last.
    final currentSessionId = device?.currentSessionId ?? '';
    final sessionIds = [
      ...rawSessionIds.where((id) => id != currentSessionId),
      if (currentSessionId.isNotEmpty &&
          rawSessionIds.contains(currentSessionId))
        currentSessionId,
    ];
    Object? firstError;
    var revokedAny = false;
    for (final sessionId in sessionIds) {
      try {
        await auth.api.revokeDevice(sessionId);
        revokedAny = true;
      } catch (e) {
        firstError ??= e;
      }
    }
    if (revokedAny) {
      await refreshDevices(reportStatus: false);
    }
    if (firstError != null) {
      state = state.copyWith(syncStatus: 'Device revoke error: $firstError');
      return false;
    }
    state = state.copyWith(syncStatus: 'Synced');
    return true;
  }

  Future<bool> syncRevokeAllOtherDevices() async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      revokeAllOtherDevices();
      return true;
    }
    // Include duplicate sessions belonging to the current device:
    // keep only the one session this app is actually using.
    final currentSessionId = state.devices
        .map((d) => d.currentSessionId)
        .where((id) => id.isNotEmpty)
        .firstOrNull;
    if (currentSessionId == null) {
      // Fail closed: without knowing which session is this phone's,
      // "revoke all others" would revoke the current session too
      // and force a re-login that creates yet another duplicate.
      // A master-password sign-in re-identifies the session.
      state = state.copyWith(
        syncStatus: 'Chưa nhận diện được phiên hiện tại — mở khóa bằng mật khẩu chính rồi thử lại',
      );
      return false;
    }
    final sessionIds = <String>{
      for (final device in state.devices)
        ...(device.sessionIds.isEmpty ? [device.id] : device.sessionIds),
    }..remove(currentSessionId);
    Object? firstError;
    var revokedAny = false;
    for (final sessionId in sessionIds) {
      try {
        await auth.api.revokeDevice(sessionId);
        revokedAny = true;
      } catch (e) {
        firstError ??= e;
      }
    }
    if (revokedAny) {
      await refreshDevices(reportStatus: false);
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

  /// Monthly aggregates per Home filter scope ('overview', 'work',
  /// 'personal', 'finance', '`folder:<id>`'). A scope only ever reads
  /// its own series: switching filters must never show another
  /// folder's score/issues (Bùi 2026-12-20).
  Map<String, List<WatchtowerMonthlySnapshot>>
  _watchtowerMonthlyHistoryByScope = const {};
  bool _watchtowerMonthlyHistoryLoaded = false;
  String? _watchtowerBackfillCacheKey;
  List<WatchtowerMonthlySnapshot> _watchtowerBackfillCache = const [];
  String? _watchtowerPeriodBackfillCacheKey;
  List<WatchtowerSummary> _watchtowerPeriodBackfillCache = const [];

  /// True when Watchtower has remote results to show: either a scan
  /// ran this session or a previous scan's snapshot was restored, so
  /// the UI can tell "0 breached" apart from "not scanned yet".
  bool get watchtowerRemoteScanned => _watchtowerRemoteScanned;

  /// True once the persisted last-scan state has been read into
  /// memory (Home uses this to reload after lock/unlock).
  bool get watchtowerScanStateLoaded => _watchtowerScanStateLoaded;

  /// True when the phishing category has real results to show
  /// (scanned this session or restored from the previous scan).
  bool get watchtowerPhishingScanned => _watchtowerPhishingScanned;

  /// When the last successful remote scan finished. Persisted across
  /// screen visits and app restarts, together with the scan snapshot
  /// (supported-domain lists + hashed breached ids, never secrets),
  /// so the comprehensive section defaults to the previous scan's
  /// results instead of "not scanned / no data".
  DateTime? get watchtowerLastScanAt => _watchtowerLastScanAt;

  /// Persisted monthly Watchtower aggregates for the whole vault
  /// (Tổng quan scope), oldest first. Empty until
  /// [loadWatchtowerMonthlyHistory] runs.
  List<WatchtowerMonthlySnapshot> get watchtowerMonthlyHistory =>
      watchtowerMonthlyHistoryFor('overview');

  /// Monthly aggregates for one Home filter scope, oldest first.
  List<WatchtowerMonthlySnapshot> watchtowerMonthlyHistoryFor(
    String scopeKey,
  ) => List<WatchtowerMonthlySnapshot>.unmodifiable(
    _watchtowerMonthlyHistoryByScope[scopeKey] ?? const [],
  );

  static const _watchtowerMonthlyHistoryKey =
      'ov_watchtower_monthly_history_v1';
  static const _watchtowerMonthlyHistoryV2Key =
      'ov_watchtower_monthly_history_v2';

  /// Loads the local monthly history. This is aggregate-only data
  /// (score / issue count / login count per month); it never leaves
  /// the device and is removed on sign-out with the scan snapshot.
  Future<List<WatchtowerMonthlySnapshot>> loadWatchtowerMonthlyHistory({
    String scopeKey = 'overview',
  }) async {
    if (_watchtowerMonthlyHistoryLoaded) {
      return watchtowerMonthlyHistoryFor(scopeKey);
    }
    _watchtowerMonthlyHistoryLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      List<WatchtowerMonthlySnapshot> parseSeries(Object? raw) {
        if (raw is! List) return const [];
        final byMonth = <String, WatchtowerMonthlySnapshot>{};
        for (final entry in raw) {
          final snapshot = WatchtowerMonthlySnapshot.fromJson(entry);
          if (snapshot == null || snapshot.totalLogins <= 0) continue;
          final key = '${snapshot.year}-${snapshot.month}';
          final previous = byMonth[key];
          if (previous == null ||
              snapshot.recordedAt.isAfter(previous.recordedAt)) {
            byMonth[key] = snapshot;
          }
        }
        final sorted = byMonth.values.toList()
          ..sort((a, b) {
            final byYear = a.year.compareTo(b.year);
            return byYear != 0 ? byYear : a.month.compareTo(b.month);
          });
        // Three years is plenty for a month timeline and keeps the
        // local aggregate store tiny.
        return sorted.length <= 36
            ? sorted
            : sorted.sublist(sorted.length - 36);
      }

      final rawV2 = prefs.getString(_watchtowerMonthlyHistoryV2Key);
      if (rawV2 != null && rawV2.isNotEmpty) {
        final decoded = jsonDecode(rawV2);
        if (decoded is Map) {
          _watchtowerMonthlyHistoryByScope = {
            for (final entry in decoded.entries)
              entry.key.toString(): parseSeries(entry.value),
          };
          return watchtowerMonthlyHistoryFor(scopeKey);
        }
      }
      // Migrate the pre-scope history: it was recorded from the
      // whole-vault summary, so it belongs to Tổng quan only and
      // must never seed a folder scope.
      final rawV1 = prefs.getString(_watchtowerMonthlyHistoryKey);
      if (rawV1 != null && rawV1.isNotEmpty) {
        final overview = parseSeries(jsonDecode(rawV1));
        if (overview.isNotEmpty) {
          _watchtowerMonthlyHistoryByScope = {'overview': overview};
        }
      }
    } catch (_) {
      // Corrupt/unavailable local history must never block Home; the
      // current point is still drawn from the live scoped summary.
      _watchtowerMonthlyHistoryByScope = const {};
    }
    return watchtowerMonthlyHistoryFor(scopeKey);
  }

  /// Years the Home chart can show for one scope: every year
  /// present in that scope's item creation/revision dates or its
  /// recorded snapshots, plus this year.
  List<int> watchtowerChartYearsFor({
    String scopeKey = 'overview',
    Set<String>? onlyItemIds,
  }) {
    final years = <int>{DateTime.now().year};
    for (final snapshot in watchtowerMonthlyHistoryFor(scopeKey)) {
      years.add(snapshot.year);
    }
    for (final item in state.activeItems) {
      if (item.kind != VaultItemKind.login) continue;
      if (onlyItemIds != null && !onlyItemIds.contains(item.id)) {
        continue;
      }
      for (final raw in [item.creationDate, item.revisionDate]) {
        final parsed = raw == null ? null : DateTime.tryParse(raw);
        if (parsed != null) years.add(parsed.toLocal().year);
      }
    }
    return years.toList()..sort();
  }

  List<int> get watchtowerChartYears => watchtowerChartYearsFor();

  /// Reconstructs Watchtower totals at arbitrary period cutoffs
  /// (week / month / quarter / year ends) from item creation dates,
  /// falling back to revision dates. A login counts at a cutoff when
  /// it existed before that instant; current security attributes are
  /// the proxy for past periods because no historical password/TOTP
  /// state is stored. Aggregate-only and cached until vault or scan
  /// state changes.
  List<WatchtowerSummary> watchtowerBackfillSummaries(
    List<DateTime> cutoffs, {
    Set<String>? onlyItemIds,
  }) {
    // Scoped backfill: only logins inside the selected Home filter
    // count toward its score/issues. Reuse detection still sees
    // every login that existed at the cutoff (a password shared
    // with another folder is still reused), via
    // computeWatchtower's reuse context.
    final logins = <VaultItem>[];
    final allLogins = <VaultItem>[];
    final seenIds = <String>{};
    for (final item in state.activeItems) {
      if (item.kind != VaultItemKind.login) continue;
      if (item.id.isNotEmpty && !seenIds.add(item.id)) continue;
      allLogins.add(item);
      if (onlyItemIds == null || onlyItemIds.contains(item.id)) {
        logins.add(item);
      }
    }
    final settings = ref.read(appSettingsProvider);
    final cacheKey = [
      for (final cutoff in cutoffs) cutoff.millisecondsSinceEpoch,
      // Scope identity is part of the key: a cached Tổng quan
      // series must never answer a Công việc request.
      onlyItemIds == null ? 'all' : (onlyItemIds.toList()..sort()).join(','),
      logins.length,
      for (final item in allLogins)
        '${item.id}:${item.creationDate}:${item.revisionDate}:'
            '${item.password?.length}:${item.hasTotp}:${item.hasPasskey}',
      _breachedItemIds.length,
      _breachedItemIdHashes.length,
      _phishingItemIds.length,
      _phishingItemIdHashes.length,
      _watchtowerPhishingScanned,
      _passkeySupportedDomains.length,
      _totpSupportedDomains.length,
      settings.watchtowerWeakAlerts,
      settings.watchtowerReuseAlerts,
      settings.watchtower2faAlerts,
    ].join('|');
    if (_watchtowerPeriodBackfillCacheKey == cacheKey) {
      return _watchtowerPeriodBackfillCache;
    }

    DateTime? startOf(VaultItem item) {
      for (final raw in [item.creationDate, item.revisionDate]) {
        final parsed = raw == null ? null : DateTime.tryParse(raw);
        if (parsed != null) return parsed.toLocal();
      }
      return null;
    }

    final starts = {for (final item in allLogins) item.id: startOf(item)};
    bool existedAt(VaultItem item, DateTime cutoff) =>
        starts[item.id] == null || starts[item.id]!.isBefore(cutoff);
    final summaries = <WatchtowerSummary>[
      for (final cutoff in cutoffs)
        computeWatchtower(
          onlyItemIds: {
            for (final item in logins)
              if (existedAt(item, cutoff)) item.id,
          },
          reuseContextItemIds: {
            for (final item in allLogins)
              if (existedAt(item, cutoff)) item.id,
          },
        ),
    ];
    _watchtowerPeriodBackfillCacheKey = cacheKey;
    _watchtowerPeriodBackfillCache = summaries;
    return summaries;
  }

  /// Reconstructs one year's monthly points from item dates
  /// (Bùi 2026-12-20): a login counts from the month it was created
  /// (revision date when creation is missing), so January through
  /// the current month fill in instead of a single December point.
  /// Current security attributes are the proxy for past months —
  /// the app has no historical password/TOTP state — while recorded
  /// snapshots (real observed months) override these estimates in
  /// the UI. Aggregate-only, computed on-device, cached until the
  /// vault or scan state changes.
  List<WatchtowerMonthlySnapshot> watchtowerMonthlyBackfill(
    int year, {
    Set<String>? onlyItemIds,
  }) {
    final now = DateTime.now();
    final lastMonth = year == now.year ? now.month : 12;
    final logins = <VaultItem>[];
    final allLogins = <VaultItem>[];
    final seenIds = <String>{};
    for (final item in state.activeItems) {
      if (item.kind != VaultItemKind.login) continue;
      if (item.id.isNotEmpty && !seenIds.add(item.id)) continue;
      allLogins.add(item);
      if (onlyItemIds == null || onlyItemIds.contains(item.id)) {
        logins.add(item);
      }
    }
    final settings = ref.read(appSettingsProvider);
    final cacheKey = [
      year,
      onlyItemIds == null ? 'all' : (onlyItemIds.toList()..sort()).join(','),
      logins.length,
      for (final item in allLogins)
        '${item.id}:${item.creationDate}:${item.revisionDate}:'
            '${item.password?.length}:${item.hasTotp}:${item.hasPasskey}',
      _breachedItemIds.length,
      _breachedItemIdHashes.length,
      _phishingItemIds.length,
      _phishingItemIdHashes.length,
      _watchtowerPhishingScanned,
      _passkeySupportedDomains.length,
      _totpSupportedDomains.length,
      settings.watchtowerWeakAlerts,
      settings.watchtowerReuseAlerts,
      settings.watchtower2faAlerts,
    ].join('|');
    if (_watchtowerBackfillCacheKey == cacheKey) {
      return _watchtowerBackfillCache;
    }

    DateTime? startOf(VaultItem item) {
      for (final raw in [item.creationDate, item.revisionDate]) {
        final parsed = raw == null ? null : DateTime.tryParse(raw);
        if (parsed != null) return parsed.toLocal();
      }
      return null;
    }

    final starts = {for (final item in allLogins) item.id: startOf(item)};
    final snapshots = <WatchtowerMonthlySnapshot>[];
    for (var month = 1; month <= lastMonth; month++) {
      final monthEnd = DateTime(year, month + 1, 1);
      final ids = <String>{
        for (final item in logins)
          if (starts[item.id] == null || starts[item.id]!.isBefore(monthEnd))
            item.id,
      };
      final summary = computeWatchtower(
        onlyItemIds: ids,
        reuseContextItemIds: {
          for (final item in allLogins)
            if (starts[item.id] == null || starts[item.id]!.isBefore(monthEnd))
              item.id,
        },
      );
      snapshots.add(
        WatchtowerMonthlySnapshot(
          year: year,
          month: month,
          score: summary.score,
          totalIssues: summary.totalIssues,
          totalLogins: summary.totalLogins,
          recordedAt: monthEnd.subtract(const Duration(days: 1)),
        ),
      );
    }
    _watchtowerBackfillCacheKey = cacheKey;
    _watchtowerBackfillCache = snapshots;
    return snapshots;
  }

  /// Records (or refreshes) the current month's aggregate for one
  /// Home filter scope. Only score / issue count / login count are
  /// persisted — never names, domains, or passwords — and each
  /// scope's series is stored separately so a folder can never
  /// inherit another folder's history. A renamed folder keeps its
  /// series (scope is the folder id); a deleted folder's series is
  /// simply never shown again.
  Future<void> recordWatchtowerMonthlySnapshot(
    WatchtowerSummary summary, {
    DateTime? now,
    String scopeKey = 'overview',
  }) async {
    if (summary.totalLogins <= 0) return;
    await loadWatchtowerMonthlyHistory(scopeKey: scopeKey);
    final history = watchtowerMonthlyHistoryFor(scopeKey);
    final recordedAt = now ?? DateTime.now();
    final snapshot = WatchtowerMonthlySnapshot(
      year: recordedAt.year,
      month: recordedAt.month,
      score: summary.score,
      totalIssues: summary.totalIssues,
      totalLogins: summary.totalLogins,
      recordedAt: recordedAt,
    );
    final existingIndex = history.indexWhere(
      (entry) => entry.year == snapshot.year && entry.month == snapshot.month,
    );
    if (existingIndex >= 0) {
      final existing = history[existingIndex];
      if (existing.score == snapshot.score &&
          existing.totalIssues == snapshot.totalIssues &&
          existing.totalLogins == snapshot.totalLogins) {
        return;
      }
    }
    final next = [...history];
    if (existingIndex >= 0) {
      next[existingIndex] = snapshot;
    } else {
      next.add(snapshot);
    }
    next.sort((a, b) {
      final byYear = a.year.compareTo(b.year);
      return byYear != 0 ? byYear : a.month.compareTo(b.month);
    });
    _watchtowerMonthlyHistoryByScope = {
      ..._watchtowerMonthlyHistoryByScope,
      scopeKey: next.length <= 36 ? next : next.sublist(next.length - 36),
    };
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _watchtowerMonthlyHistoryV2Key,
        jsonEncode({
          for (final entry in _watchtowerMonthlyHistoryByScope.entries)
            entry.key: [for (final e in entry.value) e.toJson()],
        }),
      );
    } catch (_) {}
  }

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
    _watchtowerMonthlyHistoryByScope = const {};
    _watchtowerMonthlyHistoryLoaded = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_watchtowerMonthlyHistoryKey);
      await prefs.remove(_watchtowerMonthlyHistoryV2Key);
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
        final split = bridge.hibpSha1PrefixAndSuffix(pw);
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
  WatchtowerSummary computeWatchtower({
    Set<String>? onlyItemIds,
    Set<String>? reuseContextItemIds,
  }) {
    final bridge = RustCryptoBridge.instance;
    final settings = ref.read(appSettingsProvider);
    // Distinct active logins only: non-login kinds and trashed items never
    // count, and a duplicated sync entry must not double-count an account.
    final seenIds = <String>{};
    final logins = <VaultItem>[];
    final reuseContext = <VaultItem>[];
    for (final item in state.activeItems) {
      if (item.kind != VaultItemKind.login) continue;
      if (item.id.isNotEmpty && !seenIds.add(item.id)) continue;
      // Reuse is a whole-vault fact: a Công việc login sharing its
      // password with a Cá nhân login is still reused in both
      // scopes, even though each scope only scores its own items.
      if (reuseContextItemIds == null ||
          reuseContextItemIds.contains(item.id)) {
        reuseContext.add(item);
      }
      if (onlyItemIds != null && !onlyItemIds.contains(item.id)) continue;
      logins.add(item);
    }
    final findings = <WatchtowerFinding>[];

    // Reuse groups: non-empty password -> distinct logins sharing it.
    // Empty passwords are never grouped, so passwordless logins (e.g.
    // passkey-only) cannot look "reused" with each other.
    final passwordGroups = <String, Set<Object>>{};
    for (final item in reuseContext) {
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

  /// Notification toggles default OFF and only turn on after Android
  /// grants POST_NOTIFICATIONS (see AppSettingsNotifier), so copying
  /// never asks for the permission; it only re-checks that a grant
  /// has not been revoked since.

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
          // Native wipe, not Clipboard.getData + setData(''): on
          // Android 10+ a backgrounded app cannot read the clip, so
          // getData returned null, the equality check failed, and
          // the secret was never cleared once the user switched
          // apps to paste. Native clears by hash when readable and
          // clears anyway when unreadable; the exact alarm is the
          // backstop if this timer is frozen/killed in background.
          final handled = await NativeAndroidBridge.clearClipboardNow(
            onlyIfValue: value,
          );
          if (!handled) {
            try {
              final current = await Clipboard.getData(Clipboard.kTextPlain);
              if (current?.text == value) {
                await Clipboard.setData(const ClipboardData(text: ''));
              }
            } catch (_) {}
          }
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
    // No Dart Clipboard.setData pre-copy: it is not flagged
    // EXTRA_IS_SENSITIVE, so OEM keyboard clipboard history could
    // capture the secret before native re-copied it flagged, and
    // clearing the primary clip never purges that history. Native
    // copy below is the single copy; Dart is only the fallback
    // when native is unavailable (tests / non-Android).
    var notify =
        settings.clipboardBannerEnabled && settings.notificationsEnabled;
    if (notify && !await NativeAndroidBridge.areNotificationsEnabled()) {
      notify = false;
    }
    final handled = await NativeAndroidBridge.copySensitive(
      label: label,
      value: value,
      seconds: settings.clipboardAutoClearEnabled ? clearSecs : 0,
      // Heads-up notification right on copy + one when the clear
      // fires (native receiver, works if the app is killed first);
      // follows both the clipboard-notification toggle and the
      // master notifications toggle.
      notifyOnClear: notify,
    );
    if (!handled) {
      try {
        await Clipboard.setData(ClipboardData(text: value));
      } catch (_) {}
    }
  }

  Future<void> clearNow() async {
    _timer?.cancel();
    state = const ClipboardCountdownState();
    // Native clearPrimaryClip, which also drops the pending alarm
    // and notification. Writing an empty clip via Dart left the
    // secret in OEM clipboard history and looked undeleted.
    final handled = await NativeAndroidBridge.clearClipboardNow();
    if (!handled) {
      await NativeAndroidBridge.cancelClipboardClear();
      try {
        await Clipboard.setData(const ClipboardData(text: ''));
      } catch (_) {}
    }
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
    this.clipboardBannerEnabled = false,
    this.showFavicons = true,
    this.allowSubdomainAutofill = true,
    this.watchtowerWeakAlerts = true,
    this.watchtowerReuseAlerts = true,
    this.watchtower2faAlerts = true,
    this.watchtowerWeeklySundayScan = true,
    this.startTab = 'home',
    this.hapticsEnabled = true,
    this.notificationsEnabled = false,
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
  final bool allowSubdomainAutofill;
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
    bool? allowSubdomainAutofill,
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
      allowSubdomainAutofill:
          allowSubdomainAutofill ?? this.allowSubdomainAutofill,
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
        clipboardBannerEnabled: p.getBool('ov_clip_banner') ?? false,
        showFavicons: p.getBool('ov_show_favicons') ?? true,
        // Default ON (Bùi 2026-12-21); only an explicit global
        // opt-out in Settings → Bảo mật turns subdomain fill off.
        allowSubdomainAutofill:
            p.getBool('ov_allow_subdomain_autofill') ?? true,
        watchtowerWeakAlerts: p.getBool('ov_wt_weak') ?? true,
        watchtowerReuseAlerts: p.getBool('ov_wt_reuse') ?? true,
        watchtower2faAlerts: p.getBool('ov_wt_2fa') ?? true,
        watchtowerWeeklySundayScan: p.getBool('ov_wt_weekly_sunday') ?? true,
        startTab: p.getString('ov_start_tab') ?? 'home',
        hapticsEnabled: p.getBool('ov_haptics') ?? true,
        notificationsEnabled: p.getBool('ov_notif_enabled') ?? false,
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
      // Honest toggles: a stored ON whose Android permission was
      // never granted (old default-ON builds) or has been revoked
      // in system Settings must show OFF, so tapping it runs the
      // real permission request instead of claiming notifications
      // Android will silently drop.
      if ((state.notificationsEnabled || state.clipboardBannerEnabled) &&
          !await NativeAndroidBridge.areNotificationsEnabled()) {
        state = state.copyWith(
          notificationsEnabled: false,
          clipboardBannerEnabled: false,
        );
        await p.setBool('ov_notif_enabled', false);
        await p.setBool('ov_clip_banner', false);
      }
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

  /// Pure setter: the Settings UI requests the Android permission
  /// first and only calls this with true after a grant.
  void setClipboardBanner(bool v) {
    state = state.copyWith(clipboardBannerEnabled: v);
    _save((p) => p.setBool('ov_clip_banner', v));
  }

  void setShowFavicons(bool v) {
    state = state.copyWith(showFavicons: v);
    _save((p) => p.setBool('ov_show_favicons', v));
  }

  void setAllowSubdomainAutofill(bool v) {
    state = state.copyWith(allowSubdomainAutofill: v);
    _save((p) => p.setBool('ov_allow_subdomain_autofill', v));
    ref.read(vaultStateProvider.notifier).syncAutofillSnapshot();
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

  /// Master notification toggle. Enabling requests the Android 13+
  /// POST_NOTIFICATIONS permission and only sticks ON when Android
  /// grants it; denial (or notifications switched off for the app)
  /// stays OFF. Returns the native status ('granted', 'denied',
  /// 'permanentlyDenied', 'disabled', 'unavailable', or 'off') so
  /// the UI can guide the user to system Settings when needed.
  Future<String> setNotificationsEnabled(bool v) async {
    if (!v) {
      state = state.copyWith(notificationsEnabled: false);
      await _save((p) => p.setBool('ov_notif_enabled', false));
      return 'off';
    }
    final status = await NativeAndroidBridge.requestNotificationPermission();
    final granted = status == 'granted';
    state = state.copyWith(notificationsEnabled: granted);
    await _save((p) => p.setBool('ov_notif_enabled', granted));
    return status;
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
        'ov_allow_subdomain_autofill',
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

/// Case-insensitive identity of a Vault+ folder name. Folder identity
/// has always been the (encrypted) name in document metadata, and the
/// create/rename UI already rejects case-insensitive duplicates, so
/// server folder entities, document folderNames and session folders
/// are merged on this key instead of showing near-duplicates.
String safeFolderNameKey(String name) => name.trim().toLowerCase();

/// Merges Vault+ folder names from the server folder entities, the
/// encrypted folderName in document metadata (legacy/current docs),
/// and folders known only this session. Priority server > document >
/// session decides the displayed casing; result is sorted for a
/// stable cross-device order. Pure so the empty-folder persistence
/// merge is unit-testable without a server.
List<String> mergeSafeFolderNames({
  Iterable<String> serverNames = const [],
  Iterable<String> documentNames = const [],
  Iterable<String> knownNames = const [],
}) {
  final byKey = <String, String>{};
  for (final names in [serverNames, documentNames, knownNames]) {
    for (final raw in names) {
      final name = raw.trim();
      if (name.isEmpty) continue;
      byKey.putIfAbsent(safeFolderNameKey(name), () => name);
    }
  }
  final merged = byKey.values.toList(growable: false)
    ..sort((a, b) {
      final byKeyOrder = safeFolderNameKey(a).compareTo(safeFolderNameKey(b));
      return byKeyOrder != 0 ? byKeyOrder : a.compareTo(b);
    });
  return merged;
}

/// The category label shown on a document row (Ảnh, CCCD / ID,
/// Tài chính, ...). These are the "nhãn có sẵn" Bùi sees on his
/// documents, so the filter row derives its chips from exactly
/// this mapping — a document appears under the chip printed on it.
SafeStorageFilter safeCategoryFilterOf(SafeDocumentItem doc) =>
    switch (doc.category) {
      'id_card' => SafeStorageFilter.idCard,
      'passport' => SafeStorageFilter.passport,
      'financial' => SafeStorageFilter.finance,
      _ when doc.isQuickNote => SafeStorageFilter.notes,
      _ when doc.isImage => SafeStorageFilter.photos,
      _ => SafeStorageFilter.documents,
    };

/// Category labels actually present on [documents], in a stable
/// order. Only present categories become filter chips, so the row
/// never shows a label none of the user's documents carry.
List<SafeStorageFilter> presentSafeCategoryFilters(
  Iterable<SafeDocumentItem> documents,
) {
  final present = {for (final doc in documents) safeCategoryFilterOf(doc)};
  return [
    for (final filter in const [
      SafeStorageFilter.idCard,
      SafeStorageFilter.passport,
      SafeStorageFilter.finance,
      SafeStorageFilter.photos,
      SafeStorageFilter.documents,
      SafeStorageFilter.notes,
    ])
      if (present.contains(filter)) filter,
  ];
}

/// Display definition for a built-in document category. Bùi asked
/// for the labels already printed on his documents to become real
/// user-created labels, so migration uses exactly these names and
/// colours, then the label is managed like any other custom label.
SafeLabel safeCategoryLabelDefinition(
  SafeStorageFilter filter, {
  bool vietnamese = true,
}) => switch (filter) {
  SafeStorageFilter.idCard => const SafeLabel(
    name: 'CCCD / ID',
    colorValue: 0xFF0369A1,
  ),
  SafeStorageFilter.passport => SafeLabel(
    name: vietnamese ? 'Hộ chiếu' : 'Passport',
    colorValue: 0xFF0F766E,
  ),
  SafeStorageFilter.finance => SafeLabel(
    name: vietnamese ? 'Tài chính' : 'Finance',
    colorValue: 0xFF047857,
  ),
  SafeStorageFilter.photos => SafeLabel(
    name: vietnamese ? 'Ảnh' : 'Photo',
    colorValue: 0xFF0369A1,
  ),
  SafeStorageFilter.notes => SafeLabel(
    name: vietnamese ? 'Ghi chú' : 'Note',
    colorValue: 0xFF2563EB,
  ),
  _ => SafeLabel(
    name: vietnamese ? 'Tài liệu' : 'Document',
    colorValue: 0xFF475569,
  ),
};

class SafeCategoryLabelMigration {
  const SafeCategoryLabelMigration({
    required this.labels,
    required this.documents,
    required this.convertedCategories,
    required this.changedDocumentIds,
    required this.newLabels,
  });

  final List<SafeLabel> labels;
  final List<SafeDocumentItem> documents;

  /// Category keys converted by this run (not previously converted).
  final Set<SafeStorageFilter> convertedCategories;
  final Set<String> changedDocumentIds;

  /// Definitions that did not exist before this run.
  final List<SafeLabel> newLabels;

  bool get hasChanges =>
      convertedCategories.isNotEmpty || changedDocumentIds.isNotEmpty;
}

/// One-time, idempotent conversion of built-in category labels that
/// are actually present on documents into real user labels.
///
/// [alreadyConverted] is persisted in the encrypted Vault+
/// preferences blob. Once a category is in that set it is never
/// recreated, so deleting, renaming, recolouring, reordering or
/// unassigning the converted label survives restart and sync.
/// An existing custom label with the same normalized name is merged
/// (kept as-is) instead of duplicated.
SafeCategoryLabelMigration migrateSafeCategoryLabels({
  required List<SafeDocumentItem> documents,
  required List<SafeLabel> existingLabels,
  required Set<SafeStorageFilter> alreadyConverted,
  bool vietnamese = true,
}) {
  final labelsByKey = <String, SafeLabel>{
    for (final label in existingLabels) label.key: label,
  };
  final converted = <SafeStorageFilter>{};
  final newLabels = <SafeLabel>[];
  final assignmentByCategory = <SafeStorageFilter, SafeLabel>{};
  for (final filter in presentSafeCategoryFilters(documents)) {
    if (alreadyConverted.contains(filter)) continue;
    final definition = safeCategoryLabelDefinition(
      filter,
      vietnamese: vietnamese,
    );
    final label = labelsByKey.putIfAbsent(definition.key, () {
      newLabels.add(definition);
      return definition;
    });
    assignmentByCategory[filter] = label;
    converted.add(filter);
  }
  final changed = <String>{};
  final migratedDocs = <SafeDocumentItem>[];
  for (final doc in documents) {
    final label = assignmentByCategory[safeCategoryFilterOf(doc)];
    if (label == null || doc.labels.any((l) => l.key == label.key)) {
      // Canonicalise colour/casing of an already-assigned label.
      migratedDocs.add(
        label == null
            ? doc
            : doc.copyWith(
                labels: [
                  for (final l in doc.labels)
                    if (l.key == label.key) label else l,
                ],
              ),
      );
      continue;
    }
    changed.add(doc.id);
    migratedDocs.add(doc.copyWith(labels: [...doc.labels, label]));
  }
  return SafeCategoryLabelMigration(
    labels: labelsByKey.values.toList(growable: false),
    documents: migratedDocs,
    convertedCategories: converted,
    changedDocumentIds: changed,
    newLabels: newLabels,
  );
}

/// Merges Vault+ labels from server entities, document assignments
/// and session state (priority in that order), deduped by
/// case-insensitive name, then ordered by the user's saved label
/// order (unknown labels alphabetical after ordered ones).
List<SafeLabel> mergeSafeLabels({
  Iterable<SafeLabel> serverLabels = const [],
  Iterable<SafeLabel> documentLabels = const [],
  Iterable<SafeLabel> knownLabels = const [],
  List<String> order = const [],
}) {
  final byKey = <String, SafeLabel>{};
  for (final labels in [serverLabels, documentLabels, knownLabels]) {
    for (final label in labels) {
      if (label.name.trim().isEmpty) continue;
      byKey.putIfAbsent(label.key, () => label);
    }
  }
  final orderIndex = <String, int>{
    for (var i = 0; i < order.length; i++) order[i].trim().toLowerCase(): i,
  };
  final merged = byKey.values.toList(growable: false)
    ..sort((a, b) {
      final ai = orderIndex[a.key] ?? 1 << 30;
      final bi = orderIndex[b.key] ?? 1 << 30;
      if (ai != bi) return ai.compareTo(bi);
      return a.key.compareTo(b.key);
    });
  return merged;
}

/// Label colour palette offered in the picker (ARGB values).
const safeLabelPalette = <int>[
  0xFFE11D48,
  0xFFD97706,
  0xFF059669,
  0xFF0284C7,
  0xFF2563EB,
  0xFF7C3AED,
  0xFFDB2777,
  0xFF475569,
];

/// Live Vault+ document-cache usage for Settings. [pinnedBytes] is the
/// subset marked "Lưu ngoại tuyến"; the rest is temporary viewed cache.
class VaultPlusCacheUsage {
  const VaultPlusCacheUsage({this.totalBytes = 0, this.pinnedBytes = 0});
  final int totalBytes;
  final int pinnedBytes;
  int get temporaryBytes =>
      totalBytes > pinnedBytes ? totalBytes - pinnedBytes : 0;
}

String formatVaultPlusCacheBytes(int bytes, {bool vietnamese = true}) {
  if (bytes < 1024) return '$bytes B';
  final units = ['KB', 'MB', 'GB'];
  var value = bytes / 1024;
  var unit = units.first;
  for (final next in units.skip(1)) {
    if (value < 1024) break;
    value /= 1024;
    unit = next;
  }
  final text = value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '${vietnamese ? text.replaceAll('.', ',') : text} $unit';
}

/// Pure LRU policy: evict oldest unpinned entries until within [capBytes].
/// Pinned entries are never returned, even if pinned data alone exceeds
/// the cap; a newly viewed unpinned entry can evict itself if it cannot
/// fit beside pinned data.
List<String> vaultPlusCacheEvictions(
  Map<String, Map<String, dynamic>> entries, {
  required int capBytes,
  required Set<String> pinnedHashes,
}) {
  var total = entries.values.fold<int>(
    0,
    (sum, e) => sum + ((e['size'] as num?)?.toInt() ?? 0),
  );
  if (total <= capBytes) return const [];
  final candidates =
      entries.entries.where((entry) {
        final hash = entry.key.split('.').first;
        return !pinnedHashes.contains(hash) && entry.value['pinned'] != true;
      }).toList()..sort(
        (a, b) => ((a.value['lastUsed'] as num?)?.toInt() ?? 0).compareTo(
          (b.value['lastUsed'] as num?)?.toInt() ?? 0,
        ),
      );
  final evictions = <String>[];
  for (final entry in candidates) {
    if (total <= capBytes) break;
    evictions.add(entry.key);
    total -= (entry.value['size'] as num?)?.toInt() ?? 0;
  }
  return evictions;
}

/// Legacy single-wrapper kind from server config metadata
/// (`credentialType`, migration 0008). Since migration 0009 the Safe
/// key has dual wrappers: master password (Android + Extension) and
/// PIN (Extension ONLY — Android never uses or shows a PIN). This
/// enum now only describes an unmigrated legacy wrapper so Android
/// can tell a PIN-only safe (needs migration via Extension/recovery)
/// from a passphrase safe (master password may unlock + migrate).
/// It must never drive an Android PIN prompt.
enum VaultPlusCredentialType {
  pin,
  passphrase,
  unknown;

  static VaultPlusCredentialType parse(Object? value) => switch (value) {
    'pin' => VaultPlusCredentialType.pin,
    'passphrase' => VaultPlusCredentialType.passphrase,
    _ => VaultPlusCredentialType.unknown,
  };

  /// Wire value, or null for [unknown] (never sent as a claim).
  String? get wireName => switch (this) {
    VaultPlusCredentialType.pin => 'pin',
    VaultPlusCredentialType.passphrase => 'passphrase',
    VaultPlusCredentialType.unknown => null,
  };

  bool get isPin => this == VaultPlusCredentialType.pin;
}

/// Vault+ State — credential kind from server metadata (PIN or
/// passphrase) + fingerprint after first credential + cooldown + OVSF v1.
class VaultPlusState {
  const VaultPlusState({
    this.isConfigured = false,
    this.credentialType = VaultPlusCredentialType.unknown,
    this.hasMasterWrapper = false,
    this.hasPinWrapper = false,
    this.configStatusKnown = false,
    this.isCheckingConfig = false,
    this.isUnlocked = false,
    this.biometricFetchEnabled = false,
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
    // No seeded folders: Vault+ folders come from the server folder
    // entities (empty folders included) merged with the encrypted
    // folderName in each document's metadata. Hardcoding starter
    // folders here made deleted empty folders reappear on every app
    // restart/sign-out, because clearAll()/build() reset state to
    // this default.
    this.folders = const [],
    this.selectedFolder,
    this.labels = const [],
    this.convertedCategoryFilters = const {},
    this.selectedLabel,
    this.safeRecoveryCode,
    this.hasRecoveryKey = false,
    this.lastError,
    this.isBusy = false,
    this.pendingMetadataSync = false,
    this.metadataConflict = false,
  });

  final bool isConfigured;

  /// Legacy wrapper kind; [VaultPlusCredentialType.unknown] until the
  /// server config says otherwise. Migration metadata only.
  final VaultPlusCredentialType credentialType;

  /// Dual wrappers (migration 0009). Android unlocks with the master
  /// wrapper (+ fingerprint); [hasPinWrapper] only tells the UI a PIN
  /// exists on the Extension — Android never prompts for it.
  final bool hasMasterWrapper;
  final bool hasPinWrapper;

  /// Configured safe without a master wrapper yet: Android master
  /// unlock needs migration (Extension PIN unlock + master prompt,
  /// legacy passphrase equal to master, or recovery key).
  bool get needsMasterMigration => isConfigured && !hasMasterWrapper;

  /// False until the server (or local mode) has actually confirmed
  /// whether a Vault+ safe exists. While unknown the UI must show a
  /// checking/retry state — never the initialize-a-new-safe flow,
  /// which an expired session (401) or a network error would
  /// otherwise trigger for an existing safe.
  final bool configStatusKnown;
  final bool isCheckingConfig;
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

  /// User-created Vault+ labels in saved order. The filter row
  /// shows only these (no built-in chips).
  final List<SafeLabel> labels;

  /// Built-in categories already converted into user labels. The
  /// row chip for these comes from [labels]/document assignments,
  /// never from a separate built-in category chip.
  final Set<SafeStorageFilter> convertedCategoryFilters;

  /// Active label filter (label name), null = all documents.
  final String? selectedLabel;

  /// Plaintext recovery code, RAM only and only right after it is
  /// created/regenerated (or recovered with a fresh one). The server
  /// stores only the wrapped Safe key, so an existing code can never
  /// be shown again — [hasRecoveryKey] is what tells the UI one
  /// already exists instead of offering to create a new one.
  final String? safeRecoveryCode;
  final bool hasRecoveryKey;
  final String? lastError;
  final bool isBusy;

  /// Vault+ metadata changed locally and is persisted in the
  /// encrypted outbox, waiting for background sync.
  final bool pendingMetadataSync;

  /// A pending change conflicts with a server change and was kept
  /// locally instead of overwriting the server.
  final bool metadataConflict;

  bool get isInCooldown =>
      cooldownUntil != null && DateTime.now().isBefore(cooldownUntil!);

  List<SafeDocumentItem> get filteredDocuments {
    return documents
        .where((doc) {
          if (selectedFolder != null && doc.folderId != selectedFolder) {
            return false;
          }
          if (selectedLabel != null &&
              !doc.labels.any(
                (l) => l.key == selectedLabel!.trim().toLowerCase(),
              )) {
            return false;
          }
          return switch (storageFilter) {
            SafeStorageFilter.all => true,
            SafeStorageFilter.favorites => doc.isFavorite,
            // Folders are rendered as cards, not documents.
            SafeStorageFilter.folders => false,
            // Category chips match the label printed on the row, so
            // e.g. a CCCD photo filters under CCCD / ID, not Ảnh.
            _ => safeCategoryFilterOf(doc) == storageFilter,
          };
        })
        .toList(growable: false);
  }

  VaultPlusState copyWith({
    bool? isConfigured,
    VaultPlusCredentialType? credentialType,
    bool? hasMasterWrapper,
    bool? hasPinWrapper,
    bool? configStatusKnown,
    bool? isCheckingConfig,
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
    List<SafeLabel>? labels,
    Set<SafeStorageFilter>? convertedCategoryFilters,
    String? selectedLabel,
    bool clearLabel = false,
    String? safeRecoveryCode,
    bool clearSafeRecoveryCode = false,
    bool? hasRecoveryKey,
    String? lastError,
    bool clearError = false,
    bool? isBusy,
    bool? pendingMetadataSync,
    bool? metadataConflict,
  }) {
    return VaultPlusState(
      isConfigured: isConfigured ?? this.isConfigured,
      credentialType: credentialType ?? this.credentialType,
      hasMasterWrapper: hasMasterWrapper ?? this.hasMasterWrapper,
      hasPinWrapper: hasPinWrapper ?? this.hasPinWrapper,
      configStatusKnown: configStatusKnown ?? this.configStatusKnown,
      isCheckingConfig: isCheckingConfig ?? this.isCheckingConfig,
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
      labels: labels ?? this.labels,
      convertedCategoryFilters:
          convertedCategoryFilters ?? this.convertedCategoryFilters,
      selectedLabel: clearLabel ? null : (selectedLabel ?? this.selectedLabel),
      safeRecoveryCode: clearSafeRecoveryCode
          ? null
          : (safeRecoveryCode ?? this.safeRecoveryCode),
      hasRecoveryKey: hasRecoveryKey ?? this.hasRecoveryKey,
      lastError: clearError ? null : (lastError ?? this.lastError),
      isBusy: isBusy ?? this.isBusy,
      pendingMetadataSync: pendingMetadataSync ?? this.pendingMetadataSync,
      metadataConflict: metadataConflict ?? this.metadataConflict,
    );
  }
}

class VaultPlusNotifier extends Notifier<VaultPlusState> {
  // In-RAM E2EE safe key. The biometric copy lives only inside
  // Android Keystore storage bound to a strong biometric (same
  // pattern as the main vault) — never plaintext on disk. Keeping
  // it RAM-only made Vault+ fingerprint unlock fail whenever
  // Android killed the process, which looked like instability.
  String? _safeKeyB64;
  String? _biometricCachedSafeKeyB64;
  bool _biometricUnlockInFlight = false;
  // Same dedicated namespace as the main vault (see AuthNotifier):
  // sharing the default namespace with non-biometric storage let
  // the first call's options win and wrote this blob with no
  // fingerprint prompt and no biometric-bound key.
  static const _biometricStorage = FlutterSecureStorage(
    aOptions: AndroidOptions.biometric(
      enforceBiometrics: true,
      biometricType: AndroidBiometricType.strongBiometricOnly,
      storageNamespace: 'ov_biometric_v2',
      biometricPromptTitle: 'Mở khóa Vault+',
      biometricPromptSubtitle: 'Quét vân tay để mở Vault+',
    ),
  );
  static const _biometricBlobKey = 'ov_vault_plus_biometric_v1';
  static const _biometricPrefKey = 'ov_vault_plus_biometric_enabled';

  /// Set only after a successful fingerprint-confirmed enrollment
  /// into the v2 namespace; a legacy flag without it migrates OFF.
  static const _biometricEnrolledKey = 'ov_vault_plus_biometric_enrolled_v2';

  /// Hash of the passcode salt the biometric blob was cached under.
  /// The salt is public config metadata; its hash only detects that
  /// the credential wrapper changed (e.g. PIN created on the
  /// Extension) so a stale fingerprint blob is dropped and the new
  /// credential must be proved once before fingerprint works again.
  static const _credentialSaltHashPrefKey = 'ov_vault_plus_cred_salt_hash_v1';
  Future<void>? _credentialSaltCheck;

  Future<void> _loadBiometricPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pref = prefs.getBool(_biometricPrefKey) ?? false;
      final enrolled = prefs.getBool(_biometricEnrolledKey) ?? false;
      // Fresh install (no pref) and legacy unproved flags are OFF:
      // fingerprint unlock exists only after enrollment.
      final enabled = pref && enrolled;
      if (pref && !enrolled) {
        await prefs.setBool(_biometricPrefKey, false);
      }
      if (!ref.mounted) return;
      if (!enabled) {
        _biometricCachedSafeKeyB64 = null;
        unawaited(_deleteBiometricBlob());
      }
      if (state.biometricFetchEnabled != enabled) {
        state = state.copyWith(biometricFetchEnabled: enabled);
      }
    } catch (_) {}
  }

  Future<void> _saveBiometricPref(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_biometricPrefKey, enabled);
      if (enabled) {
        await prefs.setBool(_biometricEnrolledKey, true);
      } else {
        await prefs.remove(_biometricEnrolledKey);
      }
    } catch (_) {}
  }

  /// A missing/mismatched blob means fingerprint is NOT ready:
  /// clear the enrolled flag so the UI stops offering it.
  Future<void> _disableMissingBiometricBlob() async {
    _biometricCachedSafeKeyB64 = null;
    await _saveBiometricPref(false);
    if (ref.mounted && state.biometricFetchEnabled) {
      state = state.copyWith(biometricFetchEnabled: false);
    }
  }

  /// Same contract as the main vault: background persists only
  /// while the cipher is warm (never prompt uninvited); enrollment
  /// passes [allowColdPrompt] so the cold write's system prompt is
  /// the confirmation. Returns whether the blob is stored.
  Future<bool> _persistBiometricBlob({bool allowColdPrompt = false}) async {
    final safeKey = _biometricCachedSafeKeyB64;
    if (!state.biometricFetchEnabled || safeKey == null) return false;
    if (!_biometricStorageKeyUnlockedThisProcess && !allowColdPrompt) {
      return false;
    }
    try {
      final auth = ref.read(authStateProvider);
      await _biometricStorage.write(
        key: _biometricBlobKey,
        value: jsonEncode({
          'safeKeyB64': safeKey,
          'email': auth.email,
          'serverUrl': auth.serverUrl,
        }),
      );
      _biometricStorageKeyUnlockedThisProcess = true;
      return true;
    } catch (_) {
      // No strong biometric enrolled / prompt cancelled: fail
      // closed to passphrase, enrollment does not stick.
      return false;
    }
  }

  Future<void> _deleteBiometricBlob() async {
    // Cold delete would prompt just to remove the blob; when cold
    // it stays inert behind the cleared flag/marker (see main vault).
    if (!_biometricStorageKeyUnlockedThisProcess) return;
    try {
      await _biometricStorage.delete(key: _biometricBlobKey);
    } catch (_) {}
  }

  void _cacheSafeKeyForBiometric(String safeKey) {
    if (!state.biometricFetchEnabled) return;
    _biometricCachedSafeKeyB64 = safeKey;
    unawaited(_persistBiometricBlob());
  }

  /// Records the current wrapper salt. Wrapper creation/rotation
  /// re-wraps the SAME Safe key, so an enrolled fingerprint blob
  /// stays valid across PIN/master-wrapper migration; dropping it
  /// here left the UI claiming fingerprint was ready while unlock
  /// could only fail. Reset/sign-out still revoke the blob.
  Future<void> _noteCredentialSalt(String? saltB64) async {
    if (saltB64 == null || saltB64.isEmpty) return;
    try {
      final hash = crypto.sha256.convert(utf8.encode(saltB64)).toString();
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_credentialSaltHashPrefKey) == hash) return;
      await prefs.setString(_credentialSaltHashPrefKey, hash);
    } catch (_) {}
  }

  String? _recoveryEncryptedSafeKey;
  String? _recoverySaltB64;
  String? _passphraseVerifier;
  String? _passphraseSaltB64;
  String? _encryptedSafeKey;

  // Server Vault+ config captured on sync (RAM only). Legacy Android
  // configs are Argon2id + verifier mode: GET config withholds the
  // wrapped Safe key, so unlock must prove the secret to
  // POST /safe/unlock-attempt and use the server KDF parameters —
  // hardcoding PBKDF2/600k and generating a random key when the
  // wrapped key was withheld made every legacy document undecryptable
  // ("Encrypted File" placeholders, blob MAC failures).
  int _safeKdfType = 0;
  int _safeKdfIterations = 600000;
  int? _safeKdfMemory;
  int? _safeKdfParallelism;
  bool _pinVerifierEnabled = false;
  int _recoveryKdfIterations = 100000;

  // Master wrapper (migration 0009) salt/KDF from server config.
  // The wrapped key itself is withheld by GET config and only
  // released by a successful wrapper unlock-attempt.
  String? _masterWrapperSaltB64;
  int _masterKdfType = 0;
  int _masterKdfIterations = 600000;
  int? _masterKdfMemory;
  int? _masterKdfParallelism;

  Map<String, dynamic> get _masterKdfConfig => {
    'kdf': _masterKdfType,
    'kdfIterations': _masterKdfIterations,
    'kdfMemory': _masterKdfMemory,
    'kdfParallelism': _masterKdfParallelism,
  };

  /// Decrypted thumbnails, RAM only; cleared on lock/sign-out.
  final Map<String, Uint8List> _thumbCache = {};

  // --- Vault+ encrypted document cache --------------------------------
  // Every successfully viewed document/thumbnail is persisted only as
  // its original ciphertext envelope in app-private, account-keyed
  // storage (hashed filenames; minimal index with size/hash/version/
  // last-used — no titles/folders/labels/plaintext). Documents marked
  // "Lưu ngoại tuyến" are pinned and never LRU-evicted or removed by
  // Advanced cleanup. Unmarked viewed cache is generous but temporary:
  // oldest entries evict first and Settings cleanup removes it.
  static const _offlineMarksKey = 'ov_vaultplus_offline_marks_v1';
  static const _offlineCacheCapBytes = 1024 * 1024 * 1024;
  static const _ramDocCacheCapBytes = 64 * 1024 * 1024;
  final Map<String, Uint8List> _docRamCache = {};
  int _docRamCacheBytes = 0;
  Set<String> _offlineMarkedHashes = {};
  bool _offlineMarksLoaded = false;
  final ValueNotifier<VaultPlusCacheUsage> _cacheUsage = ValueNotifier(
    const VaultPlusCacheUsage(),
  );
  ValueListenable<VaultPlusCacheUsage> get cacheUsageListenable => _cacheUsage;
  Future<bool>? _syncInFlight;

  // Durable Vault+ metadata outbox. [_safeMetadataBase] is the last
  // server state this device verified; the outbox pair (base,
  // desired) is persisted only as a SafeKey-encrypted blob bound to
  // account identity + Safe key fingerprint. Mutations update the
  // UI and the encrypted desired snapshot immediately, then sync in
  // the background with a three-way merge (see
  // vault_plus_metadata_outbox.dart).
  SafeMetadataSnapshot? _safeMetadataBase;
  SafeMetadataSnapshot? _metadataOutboxBase;
  SafeMetadataSnapshot? _metadataOutboxDesired;
  Set<String> _metadataBlobPendingDocIds = {};
  bool _metadataOutboxBlocked = false;
  bool _metadataOutboxConflict = false;
  int _metadataOutboxAttempts = 0;
  Future<bool>? _metadataFlushInFlight;
  bool _metadataFlushAgain = false;
  Timer? _metadataRetryTimer;
  int _metadataGeneration = 0;

  bool get _isRemoteSafeAccount {
    final auth = ref.read(authStateProvider);
    return isRemoteServerUrl(auth.serverUrl) &&
        auth.email.trim().isNotEmpty &&
        auth.isAuthenticated;
  }

  String get _metadataIdentityHash {
    final auth = ref.read(authStateProvider);
    return crypto.sha256
        .convert(
          utf8.encode(
            '${auth.serverUrl.trim().toLowerCase()}|${auth.email.trim().toLowerCase()}',
          ),
        )
        .toString();
  }

  String _safeKeyFingerprint(String safeKey) =>
      crypto.sha256.convert(utf8.encode(safeKey)).toString();

  Future<File> _metadataCacheFile() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/vault_plus_metadata_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/$_metadataIdentityHash.ovmeta');
  }

  Future<SafeMetadataSnapshot?> _loadMetadataCache(String safeKey) async {
    try {
      final file = await _metadataCacheFile();
      if (!await file.exists()) return null;
      final encrypted = await file.readAsString();
      if (encrypted.trim().isEmpty) return null;
      final plain = RustCryptoBridge.instance.decryptStringAuto(
        encrypted.trim(),
        safeKey,
      );
      final snapshot = safeMetadataSnapshotFromJson(
        jsonDecode(plain),
        identityHash: _metadataIdentityHash,
        keyFingerprint: _safeKeyFingerprint(safeKey),
      );
      if (snapshot == null) {
        await file.delete();
        return null;
      }
      await _loadOfflineMarks();
      return SafeMetadataSnapshot(
        documents: [
          for (final d in snapshot.documents)
            d.copyWith(isOfflineReady: isOfflineMarked(d.id)),
        ],
        folders: snapshot.folders,
        labels: snapshot.labels,
        labelOrder: snapshot.labelOrder,
        convertedCategories: snapshot.convertedCategories,
        folderIdsByKey: snapshot.folderIdsByKey,
        labelIdsByKey: snapshot.labelIdsByKey,
      );
    } catch (_) {
      // Wrong/rotated key or corrupt cache: fail closed to a normal
      // server load and remove the unusable encrypted blob.
      try {
        final file = await _metadataCacheFile();
        if (await file.exists()) await file.delete();
      } catch (_) {}
      return null;
    }
  }

  void _applyMetadataCache(SafeMetadataSnapshot? snapshot) {
    if (snapshot == null) return;
    _safeMetadataBase = snapshot;
    _knownFolders
      ..clear()
      ..addAll(snapshot.folders);
    _safeFolderIdsByKey
      ..clear()
      ..addAll(snapshot.folderIdsByKey);
    _safeLabelIdsByKey
      ..clear()
      ..addAll(snapshot.labelIdsByKey);
    _labelOrder = snapshot.labelOrder;
    _convertedCategoryFilters
      ..clear()
      ..addAll(snapshot.convertedCategories);
  }

  Future<void> _persistMetadataCache() async {
    final safeKey = _safeKeyB64;
    if (safeKey == null || !state.isUnlocked) return;
    try {
      final snapshot = SafeMetadataSnapshot(
        documents: state.documents,
        folders: state.folders,
        labels: state.labels,
        labelOrder: _labelOrder,
        convertedCategories: {..._convertedCategoryFilters},
        folderIdsByKey: {..._safeFolderIdsByKey},
        labelIdsByKey: {..._safeLabelIdsByKey},
      );
      final encrypted = RustCryptoBridge.instance.encryptString(
        jsonEncode(
          safeMetadataSnapshotToJson(
            snapshot,
            identityHash: _metadataIdentityHash,
            keyFingerprint: _safeKeyFingerprint(safeKey),
          ),
        ),
        safeKey,
      );
      final file = await _metadataCacheFile();
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(encrypted, flush: true);
      await tmp.rename(file.path);
    } catch (_) {}
  }

  Future<void> _clearMetadataCache() async {
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/vault_plus_metadata_cache');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  Future<File> _metadataOutboxFile() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/vault_plus_metadata_outbox');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/$_metadataIdentityHash.ovoutbox');
  }

  SafeMetadataSnapshot _captureMetadataSnapshot() {
    final folderKeys = state.folders.map(safeFolderNameKey).toSet();
    final labelKeys = state.labels.map((l) => l.key).toSet();
    return SafeMetadataSnapshot(
      documents: [...state.documents],
      folders: [...state.folders],
      labels: [...state.labels],
      labelOrder: [..._labelOrder],
      convertedCategories: {..._convertedCategoryFilters},
      folderIdsByKey: {
        for (final e in _safeFolderIdsByKey.entries)
          if (folderKeys.contains(e.key)) e.key: e.value,
      },
      labelIdsByKey: {
        for (final e in _safeLabelIdsByKey.entries)
          if (labelKeys.contains(e.key)) e.key: e.value,
      },
    );
  }

  void _applySnapshotMaps(SafeMetadataSnapshot snapshot) {
    _knownFolders
      ..clear()
      ..addAll(snapshot.folders);
    _safeFolderIdsByKey
      ..clear()
      ..addAll(snapshot.folderIdsByKey);
    _safeLabelIdsByKey
      ..clear()
      ..addAll(snapshot.labelIdsByKey);
    _labelOrder = [...snapshot.labelOrder];
    _convertedCategoryFilters
      ..clear()
      ..addAll(snapshot.convertedCategories);
  }

  void _applySnapshotToState(SafeMetadataSnapshot snapshot) {
    _applySnapshotMaps(snapshot);
    // A folder/label renamed or deleted on another device must not
    // leave a stale selection filtering to an empty view.
    final selectedFolder = state.selectedFolder;
    final folderGone =
        selectedFolder != null &&
        !snapshot.folders.contains(selectedFolder) &&
        !snapshot.documents.any((d) => d.folderId == selectedFolder);
    final selectedLabel = state.selectedLabel;
    final labelGone =
        selectedLabel != null &&
        !snapshot.labels.any(
          (l) => l.key == selectedLabel.trim().toLowerCase(),
        ) &&
        !snapshot.documents.any(
          (d) =>
              d.labels.any((l) => l.key == selectedLabel.trim().toLowerCase()),
        );
    state = state.copyWith(
      documents: snapshot.documents,
      folders: snapshot.folders,
      labels: snapshot.labels,
      convertedCategoryFilters: {...snapshot.convertedCategories},
      pendingMetadataSync: _metadataOutboxDesired != null,
      metadataConflict: _metadataOutboxConflict,
      clearFolder: folderGone,
      clearLabel: labelGone,
    );
  }

  Future<void> _metadataOutboxWriteChain = Future<void>.value();

  Future<bool> _persistMetadataOutbox() {
    final run = _metadataOutboxWriteChain.then(
      (_) => _persistMetadataOutboxOnce(),
    );
    _metadataOutboxWriteChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<bool> _persistMetadataOutboxOnce() async {
    final safeKey = _safeKeyB64;
    final base = _metadataOutboxBase;
    final desired = _metadataOutboxDesired;
    if (safeKey == null || base == null || desired == null) return false;
    try {
      final identity = _metadataIdentityHash;
      final fingerprint = _safeKeyFingerprint(safeKey);
      final encrypted = RustCryptoBridge.instance.encryptString(
        jsonEncode({
          'v': 1,
          'identityHash': identity,
          'keyFingerprint': fingerprint,
          'base': safeMetadataSnapshotToJson(
            base,
            identityHash: identity,
            keyFingerprint: fingerprint,
          ),
          'desired': safeMetadataSnapshotToJson(
            desired,
            identityHash: identity,
            keyFingerprint: fingerprint,
          ),
          'blobPendingDocIds': _metadataBlobPendingDocIds.toList(),
          'attempts': _metadataOutboxAttempts,
          'conflict': _metadataOutboxConflict,
        }),
        safeKey,
      );
      final file = await _metadataOutboxFile();
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(encrypted, flush: true);
      await tmp.rename(file.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _deleteMetadataOutboxFile() {
    final run = _metadataOutboxWriteChain.then(
      (_) => _deleteMetadataOutboxFileOnce(),
    );
    _metadataOutboxWriteChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _deleteMetadataOutboxFileOnce() async {
    try {
      final file = await _metadataOutboxFile();
      if (await file.exists()) await file.delete();
      final tmp = File('${file.path}.tmp');
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
  }

  /// Loads the encrypted outbox for the current account. A file that
  /// cannot be decrypted with this Safe key (rotated/reset key) or
  /// belongs to another identity is quarantined: never applied,
  /// never deleted here, and surfaced as a conflict so destructive
  /// reset stays blocked until the user resolves it.
  Future<bool> _loadMetadataOutbox(String safeKey) async {
    _metadataOutboxBlocked = false;
    try {
      final file = await _metadataOutboxFile();
      if (!await file.exists()) return false;
      final encrypted = await file.readAsString();
      if (encrypted.trim().isEmpty) return false;
      final plain = RustCryptoBridge.instance.decryptStringAuto(
        encrypted.trim(),
        safeKey,
      );
      final decoded = jsonDecode(plain);
      if (decoded is! Map ||
          decoded['identityHash'] != _metadataIdentityHash ||
          decoded['keyFingerprint'] != _safeKeyFingerprint(safeKey)) {
        _metadataOutboxBlocked = true;
        _metadataOutboxConflict = true;
        return false;
      }
      final base = safeMetadataSnapshotFromJson(
        decoded['base'],
        identityHash: _metadataIdentityHash,
        keyFingerprint: _safeKeyFingerprint(safeKey),
      );
      final desired = safeMetadataSnapshotFromJson(
        decoded['desired'],
        identityHash: _metadataIdentityHash,
        keyFingerprint: _safeKeyFingerprint(safeKey),
      );
      if (base == null || desired == null) {
        _metadataOutboxBlocked = true;
        _metadataOutboxConflict = true;
        return false;
      }
      await _loadOfflineMarks();
      SafeMetadataSnapshot withOffline(SafeMetadataSnapshot snap) =>
          snap.copyWith(
            documents: [
              for (final d in snap.documents)
                d.copyWith(isOfflineReady: isOfflineMarked(d.id)),
            ],
          );
      _metadataOutboxBase = withOffline(base);
      _metadataOutboxDesired = withOffline(desired);
      _safeMetadataBase = _metadataOutboxBase;
      _metadataBlobPendingDocIds = {
        for (final e in (decoded['blobPendingDocIds'] as List? ?? const []))
          e.toString(),
      };
      _metadataOutboxAttempts = (decoded['attempts'] as num?)?.toInt() ?? 0;
      _metadataOutboxConflict = decoded['conflict'] == true;
      return true;
    } catch (_) {
      // Wrong/rotated key or corrupt blob: quarantine, do not delete.
      _metadataOutboxBlocked = true;
      _metadataOutboxConflict = true;
      return false;
    }
  }

  /// Unlock restore: encrypted metadata cache first, then the
  /// outbox desired snapshot on top so pending offline changes are
  /// visible immediately and survive app kill/restart.
  Future<SafeMetadataSnapshot?> _restoreMetadataCacheAndOutbox(
    String safeKey,
  ) async {
    final cached = state.documents.isEmpty
        ? await _loadMetadataCache(safeKey)
        : null;
    final hadOutbox = await _loadMetadataOutbox(safeKey);
    if (hadOutbox && _metadataOutboxDesired != null) {
      _applySnapshotMaps(_metadataOutboxDesired!);
      _scheduleMetadataFlush();
      return _metadataOutboxDesired;
    }
    if (_metadataOutboxBlocked) {
      // Pending work exists but cannot be read with this key/account.
      state = state.copyWith(
        pendingMetadataSync: true,
        metadataConflict: true,
        lastError: 'safe_metadata_conflict',
      );
    }
    _applyMetadataCache(cached);
    return cached;
  }

  void _scheduleMetadataFlush({Duration delay = Duration.zero}) {
    if (_metadataOutboxDesired == null) return;
    _metadataRetryTimer?.cancel();
    _metadataRetryTimer = Timer(delay, () {
      unawaited(_flushMetadataOutbox());
    });
  }

  /// Queues the just-applied local mutation. [before] is the
  /// snapshot captured before the UI change; repeated edits coalesce
  /// into one desired snapshot against the original base, and an
  /// edit sequence that returns to base (create+delete, toggle
  /// twice, rename back) cancels the outbox entirely.
  Future<bool> _queueMetadataMutation(SafeMetadataSnapshot before) async {
    if (!_isRemoteSafeAccount) return true; // local sandbox
    if (_safeKeyB64 == null) {
      state = state.copyWith(lastError: 'safe_locked');
      _applySnapshotToState(before);
      return false;
    }
    if (_metadataOutboxBlocked) {
      state = state.copyWith(
        pendingMetadataSync: true,
        metadataConflict: true,
        lastError: 'safe_metadata_conflict',
      );
      _applySnapshotToState(before);
      return false;
    }
    _metadataGeneration++;
    final desired = _captureMetadataSnapshot();
    final base = _metadataOutboxBase ?? _safeMetadataBase ?? before;
    final baseDocs = {for (final d in base.documents) d.id: d};
    for (final doc in desired.documents) {
      final baseDoc = baseDocs[doc.id];
      if (baseDoc != null &&
          (doc.noteContent != baseDoc.noteContent ||
              doc.isQuickNote != baseDoc.isQuickNote)) {
        _metadataBlobPendingDocIds.add(doc.id);
      } else if (baseDoc != null) {
        _metadataBlobPendingDocIds.remove(doc.id);
      }
    }
    if (safeMetadataSnapshotEquals(base, desired) &&
        _metadataBlobPendingDocIds.isEmpty) {
      _metadataOutboxBase = null;
      _metadataOutboxDesired = null;
      _metadataOutboxConflict = false;
      _metadataOutboxAttempts = 0;
      _safeMetadataBase = base;
      await _deleteMetadataOutboxFile();
      state = state.copyWith(
        pendingMetadataSync: false,
        metadataConflict: false,
        clearError: true,
      );
      unawaited(_persistMetadataCache());
      return true;
    }
    _metadataOutboxBase = base;
    _metadataOutboxDesired = desired;
    state = state.copyWith(
      pendingMetadataSync: true,
      metadataConflict: _metadataOutboxConflict,
    );
    if (!await _persistMetadataOutbox()) {
      // Could not durably store the change: revert the UI rather
      // than pretend it will sync.
      _applySnapshotToState(before);
      state = state.copyWith(lastError: 'safe_metadata_outbox_failed');
      return false;
    }
    unawaited(_persistMetadataCache());
    _scheduleMetadataFlush();
    return true;
  }

  /// Notes a document that reached / left the server through its own
  /// confirmed path (upload/delete) so the outbox base and desired
  /// snapshots stay consistent and never resurrect or drop it.
  Future<void> _noteSafeDocumentServerState(
    SafeDocumentItem? doc, {
    required bool present,
  }) async {
    if (doc == null) return;
    SafeMetadataSnapshot adjust(SafeMetadataSnapshot snap) {
      final docs = [
        for (final d in snap.documents)
          if (d.id != doc.id) d,
        if (present) doc,
      ];
      return snap.copyWith(documents: docs);
    }

    if (_safeMetadataBase != null) {
      _safeMetadataBase = adjust(_safeMetadataBase!);
    }
    if (_metadataOutboxBase != null && _metadataOutboxDesired != null) {
      _metadataOutboxBase = adjust(_metadataOutboxBase!);
      // Desired already reflects the UI; only add/remove if needed.
      final desiredHas = _metadataOutboxDesired!.documents.any(
        (d) => d.id == doc.id,
      );
      if (present && !desiredHas) {
        _metadataOutboxDesired = adjust(_metadataOutboxDesired!);
      } else if (!present && desiredHas) {
        _metadataOutboxDesired = adjust(_metadataOutboxDesired!);
      }
      if (safeMetadataSnapshotEquals(
            _metadataOutboxBase!,
            _metadataOutboxDesired!,
          ) &&
          _metadataBlobPendingDocIds.isEmpty) {
        _metadataOutboxBase = null;
        _metadataOutboxDesired = null;
        _metadataOutboxConflict = false;
        await _deleteMetadataOutboxFile();
        state = state.copyWith(
          pendingMetadataSync: false,
          metadataConflict: false,
        );
      } else {
        await _persistMetadataOutbox();
      }
    }
  }

  Future<bool> _metadataOutboxFileExists() async {
    if (_metadataOutboxDesired != null || _metadataOutboxBlocked) {
      return true;
    }
    try {
      final file = await _metadataOutboxFile();
      return await file.exists() && (await file.length()) > 0;
    } catch (_) {
      return false;
    }
  }

  /// Fresh decrypted server snapshot plus revision dates, for the
  /// outbox three-way merge. Throws on any fetch/decrypt failure so
  /// the flush fails closed and keeps the pending change.
  Future<
    ({
      SafeMetadataSnapshot snapshot,
      Map<String, String> docRevisions,
      Map<String, String> folderRevisions,
      Map<String, String> labelRevisions,
      Map<String, List<String>> folderAliasIds,
      Map<String, List<String>> labelAliasIds,
      Map<String, String> aliasRevisions,
      String? preferencesRevision,
    })
  >
  _fetchSafeMetadataServerSnapshot(String safeKey) async {
    final auth = ref.read(authStateProvider.notifier);
    final results = await Future.wait<dynamic>([
      _withSessionRefresh(auth.api.listSafeItems),
      _withSessionRefresh(auth.api.listSafeFolders),
      _withSessionRefresh(auth.api.listSafeLabels),
      _withSessionRefresh(auth.api.fetchSafePreferences),
    ]);
    final itemsRaw = results[0] as List<Map<String, dynamic>>;
    final folderRows = results[1] as List<Map<String, dynamic>>;
    final labelRows = results[2] as List<Map<String, dynamic>>;
    final prefs = results[3] as Map<String, dynamic>?;

    final docs = <SafeDocumentItem>[];
    final docRevisions = <String, String>{};
    for (final row in itemsRaw) {
      final id = row['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      docRevisions[id] = (row['revisionDate'] ?? row['revision_date'] ?? '')
          .toString();
      final encrypted = row['encryptedMetadata']?.toString() ?? '';
      if (encrypted.isEmpty) {
        throw StateError('safe_metadata_undecryptable');
      }
      final meta = jsonDecode(
        RustCryptoBridge.instance.decryptStringAuto(encrypted, safeKey),
      ) as Map<String, dynamic>;
      var folderId =
          meta['folderName']?.toString() ?? meta['folderId']?.toString();
      if (folderId != null && folderId.isEmpty) folderId = null;
      docs.add(
        SafeDocumentItem(
          id: id,
          title: meta['title']?.toString() ?? 'Encrypted File',
          mimeType: meta['mimeType']?.toString() ?? 'application/octet-stream',
          byteLength:
              (meta['originalSize'] as num?)?.toInt() ??
              (meta['byteLength'] as num?)?.toInt() ??
              ((row['blobSizeBytes'] ?? row['blobBytes']) as num?)?.toInt() ??
              0,
          createdAt: (row['createdAt'] ?? '').toString().split('T').first,
          folderId: folderId,
          isFavorite: row['favorite'] == true,
          isQuickNote:
              meta['isQuickNote'] == true || meta['noteContent'] != null,
          noteContent: meta['noteContent']?.toString(),
          category:
              meta['category']?.toString() ??
              row['category']?.toString() ??
              'other',
          fileName: meta['fileName']?.toString(),
          fileKeyB64: meta['fileKeyB64']?.toString(),
          thumbKeyB64: meta['thumbKeyB64']?.toString(),
          hasThumbnail: row['hasThumbnail'] == true,
          notes: meta['notes']?.toString(),
          expiresAt: meta['expiresAt']?.toString(),
          labels: meta['labels'] is List
              ? [for (final e in meta['labels'] as List) ?SafeLabel.fromJson(e)]
              : const [],
        ),
      );
    }

    final folders = <String>[];
    final folderIdsByKey = <String, String>{};
    final folderRevisions = <String, String>{};
    final folderAliasIds = <String, List<String>>{};
    final aliasRevisions = <String, String>{};
    for (final row in folderRows) {
      final id = row['id']?.toString() ?? '';
      final name = _decryptSafeFolderName(
        row['encryptedMetadata']?.toString() ?? '',
        safeKey,
      );
      if (id.isEmpty || name == null) {
        throw StateError('safe_metadata_undecryptable');
      }
      final revision = (row['revisionDate'] ?? row['revision_date'] ?? '')
          .toString();
      final key = safeFolderNameKey(name);
      if (folderIdsByKey.containsKey(key)) {
        (folderAliasIds[key] ??= []).add(id);
        aliasRevisions[id] = revision;
      } else {
        folderIdsByKey[key] = id;
        folderRevisions[id] = revision;
        folders.add(name);
      }
    }
    // Document-only folders (legacy) join the snapshot without an
    // entity id; the merge adopts/creates entities as needed.
    for (final doc in docs) {
      final folder = doc.folderId?.trim() ?? '';
      if (folder.isEmpty) continue;
      if (!folders.any(
        (f) => safeFolderNameKey(f) == safeFolderNameKey(folder),
      )) {
        folders.add(folder);
      }
    }

    final labels = <SafeLabel>[];
    final labelIdsByKey = <String, String>{};
    final labelRevisions = <String, String>{};
    final labelAliasIds = <String, List<String>>{};
    for (final row in labelRows) {
      final id = row['id']?.toString() ?? '';
      final label = _decryptSafeLabel(
        row['encryptedMetadata']?.toString() ?? '',
        safeKey,
      );
      if (id.isEmpty || label == null) {
        throw StateError('safe_metadata_undecryptable');
      }
      final revision = (row['revisionDate'] ?? row['revision_date'] ?? '')
          .toString();
      if (labelIdsByKey.containsKey(label.key)) {
        (labelAliasIds[label.key] ??= []).add(id);
        aliasRevisions[id] = revision;
      } else {
        labelIdsByKey[label.key] = id;
        labelRevisions[id] = revision;
        labels.add(label);
      }
    }
    for (final doc in docs) {
      for (final label in doc.labels) {
        if (!labels.any((l) => l.key == label.key)) labels.add(label);
      }
    }

    var labelOrder = <String>[];
    var converted = <SafeStorageFilter>{};
    String? preferencesRevision;
    final encryptedPrefs = prefs?['encryptedMetadata']?.toString();
    if (encryptedPrefs != null && encryptedPrefs.isNotEmpty) {
      preferencesRevision = prefs?['revisionDate']?.toString();
      final decoded = jsonDecode(
        RustCryptoBridge.instance.decryptStringAuto(encryptedPrefs, safeKey),
      );
      if (decoded is Map) {
        final order = decoded['labelOrder'];
        if (order is List) {
          labelOrder = [for (final e in order) e.toString()];
        }
        final rawConverted = decoded['convertedCategories'];
        converted = {
          for (final name
              in rawConverted is List
                  ? rawConverted.map((e) => e.toString())
                  : const <String>[])
            ...SafeStorageFilter.values.where((f) => f.name == name),
        };
      }
    }

    return (
      snapshot: SafeMetadataSnapshot(
        documents: docs,
        folders: folders,
        labels: labels,
        labelOrder: labelOrder,
        convertedCategories: converted,
        folderIdsByKey: folderIdsByKey,
        labelIdsByKey: labelIdsByKey,
      ),
      docRevisions: docRevisions,
      folderRevisions: folderRevisions,
      labelRevisions: labelRevisions,
      folderAliasIds: folderAliasIds,
      labelAliasIds: labelAliasIds,
      aliasRevisions: aliasRevisions,
      preferencesRevision: preferencesRevision,
    );
  }

  Future<bool> _flushMetadataOutbox() {
    final inFlight = _metadataFlushInFlight;
    if (inFlight != null) {
      _metadataFlushAgain = true;
      return inFlight;
    }
    late final Future<bool> future;
    future =
        () async {
          var ok = true;
          do {
            _metadataFlushAgain = false;
            ok = await _flushMetadataOutboxOnce();
          } while (_metadataFlushAgain && _metadataOutboxDesired != null);
          return ok;
        }().whenComplete(() {
          if (identical(_metadataFlushInFlight, future)) {
            _metadataFlushInFlight = null;
          }
        });
    _metadataFlushInFlight = future;
    return future;
  }

  Future<bool> _flushMetadataOutboxOnce() async {
    if (!ref.mounted) return false;
    final base0 = _metadataOutboxBase;
    final desired0 = _metadataOutboxDesired;
    final safeKey = _safeKeyB64;
    if (base0 == null || desired0 == null) return true;
    if (safeKey == null || !state.isUnlocked || !_isRemoteSafeAccount) {
      return false;
    }
    if (_metadataOutboxBlocked) {
      state = state.copyWith(
        pendingMetadataSync: true,
        metadataConflict: true,
        lastError: 'safe_metadata_conflict',
      );
      return false;
    }
    final generation = _metadataGeneration;
    final auth = ref.read(authStateProvider.notifier);
    try {
      final fetched = await _fetchSafeMetadataServerSnapshot(safeKey);
      if (_safeKeyB64 != safeKey) return false; // locked meanwhile
      final server = fetched.snapshot;
      final merge = mergeSafeMetadataSnapshots(
        base: base0,
        desired: desired0,
        server: server,
      );
      var desired = merge.desired;
      final conflicts = merge.conflicts;
      // Working base starts as the server state; each accepted op
      // advances it. Conflicted entities keep the original base so
      // the conflict is re-detected, never overwritten.
      var workingBase = server;

      SafeMetadataSnapshot withFolder(
        SafeMetadataSnapshot snap,
        String id,
        String? name,
      ) {
        final folders = [
          for (final f in snap.folders)
            if (snap.folderIdsByKey[safeFolderNameKey(f)] != id &&
                safeFolderNameKey(f) !=
                    (name == null ? '' : safeFolderNameKey(name)))
              f,
          ?name,
        ];
        final ids = {...snap.folderIdsByKey}..removeWhere((_, v) => v == id);
        if (name != null && !id.startsWith('name:')) {
          ids[safeFolderNameKey(name)] = id;
        }
        return snap.copyWith(folders: folders, folderIdsByKey: ids);
      }

      SafeMetadataSnapshot withLabel(
        SafeMetadataSnapshot snap,
        String id,
        SafeLabel? label,
      ) {
        final labels = [
          for (final l in snap.labels)
            if (snap.labelIdsByKey[l.key] != id && l.key != label?.key) l,
          ?label,
        ];
        final ids = {...snap.labelIdsByKey}..removeWhere((_, v) => v == id);
        if (label != null && !id.startsWith('name:')) {
          ids[label.key] = id;
        }
        return snap.copyWith(labels: labels, labelIdsByKey: ids);
      }

      SafeMetadataSnapshot withDoc(
        SafeMetadataSnapshot snap,
        SafeDocumentItem? doc,
        String id,
      ) => snap.copyWith(
        documents: [
          for (final d in snap.documents)
            if (d.id != id) d,
          ?doc,
        ],
      );

      Future<void> checkpoint() async {
        // Persist progress after every accepted op so an app kill
        // mid-flush resumes idempotently instead of duplicating.
        if (_metadataGeneration != generation) return;
        _metadataOutboxBase = workingBase;
        _metadataOutboxDesired = desired;
        _metadataOutboxConflict = conflicts.isNotEmpty;
        await _persistMetadataOutbox();
      }

      Map<String, String> folderEntities(SafeMetadataSnapshot snap) => {
        for (final name in snap.folders)
          snap.folderIdsByKey[safeFolderNameKey(name)] ??
                  'name:${safeFolderNameKey(name)}':
              name,
      };
      Map<String, SafeLabel> labelEntities(SafeMetadataSnapshot snap) => {
        for (final label in snap.labels)
          snap.labelIdsByKey[label.key] ?? 'name:${label.key}': label,
      };

      final serverFolders = folderEntities(server);
      final desiredFolders = folderEntities(desired);
      final serverLabels = labelEntities(server);
      final desiredLabels = labelEntities(desired);

      // 1) Create/update folders and labels (dependencies first).
      for (final entry in desiredFolders.entries) {
        var id = entry.key;
        final name = entry.value;
        if (conflicts.contains('folder:$id')) continue;
        if (serverFolders[id] == name) continue;
        if (_safeKeyB64 != safeKey) return false;
        if (id.startsWith('name:')) {
          id = _newSafeFolderId();
          desired = withFolder(desired, entry.key, null);
          desired = withFolder(desired, id, name);
          // Document folder names are name-based, so no doc rewrite.
        }
        if (serverFolders.containsKey(id)) {
          await _withSessionRefresh(
            () => auth.api.updateSafeFolder(
              id: id,
              encryptedMetadata: _encryptSafeFolderMetadata(name, safeKey),
              expectedRevisionDate: fetched.folderRevisions[id],
            ),
          );
        } else {
          await _withSessionRefresh(
            () => auth.api.createSafeFolder(
              id: id,
              encryptedMetadata: _encryptSafeFolderMetadata(name, safeKey),
            ),
          );
        }
        workingBase = withFolder(workingBase, id, name);
        await checkpoint();
      }
      for (final entry in desiredLabels.entries) {
        var id = entry.key;
        final label = entry.value;
        if (conflicts.contains('label:$id')) continue;
        if (serverLabels[id] == label) continue;
        if (_safeKeyB64 != safeKey) return false;
        if (id.startsWith('name:')) {
          id = _newSafeFolderId();
          desired = withLabel(desired, entry.key, null);
          desired = withLabel(desired, id, label);
        }
        if (serverLabels.containsKey(id)) {
          await _withSessionRefresh(
            () => auth.api.updateSafeLabel(
              id: id,
              encryptedMetadata: _encryptSafeLabelMetadata(label, safeKey),
              expectedRevisionDate: fetched.labelRevisions[id],
            ),
          );
        } else {
          await _withSessionRefresh(
            () => auth.api.createSafeLabel(
              id: id,
              encryptedMetadata: _encryptSafeLabelMetadata(label, safeKey),
            ),
          );
        }
        workingBase = withLabel(workingBase, id, label);
        await checkpoint();
      }

      // 2) Document metadata (and quick-note blob after the
      // conditional metadata update, so a conflict is detected
      // before any blob bytes are replaced).
      final serverDocs = {for (final d in server.documents) d.id: d};
      for (final doc in [...desired.documents]) {
        final serverDoc = serverDocs[doc.id];
        if (serverDoc == null) continue; // upload path owns creation
        if (conflicts.contains('document:${doc.id}')) continue;
        final blobPending = _metadataBlobPendingDocIds.contains(doc.id);
        if (safeDocumentMetadataEquals(doc, serverDoc) && !blobPending) {
          workingBase = withDoc(workingBase, doc, doc.id);
          continue;
        }
        if (_safeKeyB64 != safeKey) return false;
        var revision = fetched.docRevisions[doc.id];
        if (!safeDocumentMetadataEquals(doc, serverDoc)) {
          final fileKeyB64 = _blobKeyB64(doc, safeKey);
          final encMeta = RustCryptoBridge.instance.encryptString(
            _safeMetadataJson(
              title: doc.title,
              mimeType: doc.mimeType,
              byteLength: doc.byteLength,
              category: doc.category,
              fileKeyB64: fileKeyB64,
              folderId: doc.folderId,
              isQuickNote: doc.isQuickNote,
              noteContent: doc.noteContent,
              fileName: doc.fileName,
              thumbKeyB64: doc.thumbKeyB64,
              notes: doc.notes,
              expiresAt: doc.expiresAt,
              labels: doc.labels,
            ),
            safeKey,
          );
          final updated = await _withSessionRefresh(
            () => auth.api.updateSafeItem(
              id: doc.id,
              category: doc.category,
              encryptedMetadata: encMeta,
              favorite: doc.isFavorite,
              expectedRevisionDate: revision,
            ),
          );
          revision =
              (updated['revisionDate'] ?? updated['revision_date'])
                  ?.toString() ??
              revision;
          workingBase = withDoc(workingBase, doc, doc.id);
          await checkpoint();
        }
        if (blobPending) {
          final plainBytes = Uint8List.fromList(
            utf8.encode(doc.noteContent ?? ''),
          );
          final encBlob = await RustCryptoBridge.instance.callAsync(
            'encrypt_safe_file_binary',
            {
              'plaintextB64': base64Encode(plainBytes),
              'fileKeyB64': _blobKeyB64(doc, safeKey),
              'itemId': doc.id,
              'kind': 'blob',
            },
          );
          final envelope = base64Decode(encBlob['envelopeB64'].toString());
          await _withSessionRefresh(
            () => auth.api.uploadSafeItemBlob(
              doc.id,
              envelope,
              expectedRevisionDate: revision,
            ),
          );
          await _writeOfflineCiphertext(
            doc.id,
            envelope,
            kind: 'blob',
            plainSize: plainBytes.length,
            version: _documentCacheVersion(doc, 'blob'),
          );
          _metadataBlobPendingDocIds.remove(doc.id);
          await checkpoint();
        }
      }

      // 3) Delete labels/folders after document assignments moved.
      for (final entry in serverLabels.entries) {
        final id = entry.key;
        if (desiredLabels.containsKey(id)) continue;
        if (conflicts.contains('label:$id')) continue;
        if (_safeKeyB64 != safeKey) return false;
        if (!id.startsWith('name:')) {
          try {
            await _withSessionRefresh(
              () => auth.api.deleteSafeLabel(
                id,
                expectedRevisionDate: fetched.labelRevisions[id],
              ),
            );
          } on ApiException catch (e) {
            if (e.statusCode != 404) rethrow;
          }
          for (final aliasId
              in fetched.labelAliasIds[entry.value.key] ?? const <String>[]) {
            try {
              await _withSessionRefresh(
                () => auth.api.deleteSafeLabel(
                  aliasId,
                  expectedRevisionDate: fetched.aliasRevisions[aliasId],
                ),
              );
            } on ApiException catch (e) {
              if (e.statusCode != 404) rethrow;
            }
          }
        }
        workingBase = withLabel(workingBase, id, null);
        await checkpoint();
      }
      for (final entry in serverFolders.entries) {
        final id = entry.key;
        if (desiredFolders.containsKey(id)) continue;
        if (conflicts.contains('folder:$id')) continue;
        if (_safeKeyB64 != safeKey) return false;
        if (!id.startsWith('name:')) {
          try {
            await _withSessionRefresh(
              () => auth.api.deleteSafeFolder(
                id,
                expectedRevisionDate: fetched.folderRevisions[id],
              ),
            );
          } on ApiException catch (e) {
            if (e.statusCode != 404) rethrow;
          }
          for (final aliasId
              in fetched.folderAliasIds[safeFolderNameKey(entry.value)] ??
                  const <String>[]) {
            try {
              await _withSessionRefresh(
                () => auth.api.deleteSafeFolder(
                  aliasId,
                  expectedRevisionDate: fetched.aliasRevisions[aliasId],
                ),
              );
            } on ApiException catch (e) {
              if (e.statusCode != 404) rethrow;
            }
          }
        }
        workingBase = withFolder(workingBase, id, null);
        await checkpoint();
      }
      // Alias cleanup for renamed entities: duplicates of the old
      // name must not resurrect it.
      for (final entry in fetched.folderAliasIds.entries) {
        final primary = server.folderIdsByKey[entry.key];
        if (primary == null || conflicts.contains('folder:$primary')) {
          continue;
        }
        if (!desiredFolders.containsKey(primary)) continue;
        for (final aliasId in entry.value) {
          try {
            await _withSessionRefresh(
              () => auth.api.deleteSafeFolder(
                aliasId,
                expectedRevisionDate: fetched.aliasRevisions[aliasId],
              ),
            );
          } on ApiException catch (e) {
            if (e.statusCode != 404) rethrow;
          }
        }
      }
      for (final entry in fetched.labelAliasIds.entries) {
        final primary = server.labelIdsByKey[entry.key];
        if (primary == null || conflicts.contains('label:$primary')) {
          continue;
        }
        if (!desiredLabels.containsKey(primary)) continue;
        for (final aliasId in entry.value) {
          try {
            await _withSessionRefresh(
              () => auth.api.deleteSafeLabel(
                aliasId,
                expectedRevisionDate: fetched.aliasRevisions[aliasId],
              ),
            );
          } on ApiException catch (e) {
            if (e.statusCode != 404) rethrow;
          }
        }
      }

      // 4) Preferences last.
      final prefsChanged =
          desired.labelOrder.map(safeFolderNameKey).join('|') !=
              server.labelOrder.map(safeFolderNameKey).join('|') ||
          desired.convertedCategories.length !=
              server.convertedCategories.length ||
          !desired.convertedCategories.containsAll(server.convertedCategories);
      if (prefsChanged && !conflicts.contains('preferences')) {
        if (_safeKeyB64 != safeKey) return false;
        final encrypted = RustCryptoBridge.instance.encryptString(
          jsonEncode({
            'v': 2,
            'labelOrder': desired.labelOrder,
            'convertedCategories': [
              for (final f in desired.convertedCategories) f.name,
            ],
          }),
          safeKey,
        );
        await _withSessionRefresh(
          () => auth.api.updateSafePreferences(
            encrypted,
            expectedRevisionDate: fetched.preferencesRevision ?? '',
          ),
        );
        workingBase = workingBase.copyWith(
          labelOrder: desired.labelOrder,
          convertedCategories: desired.convertedCategories,
        );
        await checkpoint();
      }

      if (_metadataGeneration != generation) {
        // A newer local edit landed during the flush; keep it queued
        // against the advanced base and run again.
        _metadataOutboxBase = workingBase;
        _metadataFlushAgain = true;
        await _persistMetadataOutbox();
        return false;
      }

      // Restore original base for conflicted entities.
      var finalBase = workingBase;
      for (final conflict in conflicts) {
        final parts = conflict.split(':');
        if (parts.length < 2) continue;
        final kind = parts[0];
        final id = parts.sublist(1).join(':');
        if (kind == 'folder') {
          final name = folderEntities(base0)[id];
          finalBase = withFolder(finalBase, id, name);
        } else if (kind == 'label') {
          final label = labelEntities(base0)[id];
          finalBase = withLabel(finalBase, id, label);
        } else if (kind == 'document') {
          final doc = base0.documents.where((d) => d.id == id).firstOrNull;
          finalBase = withDoc(finalBase, doc, id);
        }
      }
      if (conflicts.contains('preferences')) {
        finalBase = finalBase.copyWith(
          labelOrder: base0.labelOrder,
          convertedCategories: base0.convertedCategories,
        );
      }

      _safeMetadataBase = finalBase;
      if (conflicts.isEmpty &&
          _metadataBlobPendingDocIds.isEmpty &&
          safeMetadataSnapshotEquals(finalBase, desired)) {
        _metadataOutboxBase = null;
        _metadataOutboxDesired = null;
        _metadataOutboxConflict = false;
        _metadataOutboxAttempts = 0;
        await _deleteMetadataOutboxFile();
        _applySnapshotToState(desired);
        state = state.copyWith(
          pendingMetadataSync: false,
          metadataConflict: false,
          clearError: true,
        );
        unawaited(_persistMetadataCache());
        return true;
      }

      _metadataOutboxBase = finalBase;
      _metadataOutboxDesired = desired;
      _metadataOutboxConflict = conflicts.isNotEmpty;
      await _persistMetadataOutbox();
      _applySnapshotToState(desired);
      state = state.copyWith(
        pendingMetadataSync: true,
        metadataConflict: conflicts.isNotEmpty,
        lastError: conflicts.isNotEmpty
            ? 'safe_metadata_conflict'
            : state.lastError,
      );
      unawaited(_persistMetadataCache());
      return conflicts.isEmpty;
    } catch (e) {
      // Network/auth/409: keep the encrypted pending change and
      // retry in the background while Vault+ stays unlocked.
      _metadataOutboxAttempts++;
      await _persistMetadataOutbox();
      if (ref.mounted && _safeKeyB64 == safeKey && state.isUnlocked) {
        state = state.copyWith(
          pendingMetadataSync: true,
          metadataConflict: _metadataOutboxConflict,
        );
        final backoff = _metadataOutboxAttempts >= 5
            ? const Duration(minutes: 2)
            : const Duration(seconds: 30);
        _scheduleMetadataFlush(delay: backoff);
      }
      return false;
    }
  }

  String _offlineHash(String docId) =>
      crypto.sha256.convert(utf8.encode(docId)).toString();

  Future<void> _loadOfflineMarks() async {
    if (_offlineMarksLoaded) return;
    _offlineMarksLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _offlineMarkedHashes = (prefs.getStringList(_offlineMarksKey) ?? const [])
          .toSet();
    } catch (_) {}
  }

  Future<void> _saveOfflineMarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _offlineMarksKey,
        _offlineMarkedHashes.toList(),
      );
    } catch (_) {}
  }

  bool isOfflineMarked(String docId) =>
      _offlineMarkedHashes.contains(_offlineHash(docId));

  Future<Directory> _documentCacheRoot() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/vault_plus_document_cache');
  }

  Future<Directory> _offlineCacheDir() async {
    final root = await _documentCacheRoot();
    final dir = Directory('${root.path}/$_metadataIdentityHash');
    if (!await dir.exists()) await dir.create(recursive: true);
    await _migrateLegacyPinnedCache(dir);
    return dir;
  }

  /// One-time upgrade path: the old cache held pinned documents only.
  /// Move only entries still marked pinned into the account-keyed
  /// directory and stamp them with the current identity/key. Anything
  /// unmarked or unrecognised is deleted rather than adopted.
  Future<void> _migrateLegacyPinnedCache(Directory dir) async {
    try {
      final base = await getApplicationSupportDirectory();
      final legacy = Directory('${base.path}/vault_plus_offline_cache');
      if (!await legacy.exists()) return;
      await _loadOfflineMarks();
      final legacyIndexFile = File('${legacy.path}/index.json');
      final index = await _loadOfflineIndexFrom(dir);
      if (await legacyIndexFile.exists()) {
        final decoded = jsonDecode(await legacyIndexFile.readAsString());
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final key = entry.key.toString();
            final hash = key.split('.').first;
            if (!_offlineMarkedHashes.contains(hash) || entry.value is! Map) {
              continue;
            }
            final source = File('${legacy.path}/$key.ovsf');
            if (!await source.exists()) continue;
            await source.copy('${dir.path}/$key.ovsf');
            index[key] = {
              ...Map<String, dynamic>.from(entry.value as Map),
              'identityHash': _metadataIdentityHash,
              'keyFingerprint': _safeKeyB64 == null
                  ? null
                  : _safeKeyFingerprint(_safeKeyB64!),
              'pinned': true,
            };
          }
        }
      }
      await _saveOfflineIndexTo(dir, index);
      await legacy.delete(recursive: true);
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _loadOfflineIndexFrom(Directory dir) async {
    try {
      final file = File('${dir.path}/index.json');
      if (!await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveOfflineIndexTo(
    Directory dir,
    Map<String, dynamic> index,
  ) async {
    try {
      if (!await dir.exists()) await dir.create(recursive: true);
      final tmp = File('${dir.path}/index.json.tmp');
      await tmp.writeAsString(jsonEncode(index), flush: true);
      await tmp.rename('${dir.path}/index.json');
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _loadOfflineIndex() async =>
      _loadOfflineIndexFrom(await _offlineCacheDir());

  Future<void> _saveOfflineIndex(Map<String, dynamic> index) async =>
      _saveOfflineIndexTo(await _offlineCacheDir(), index);

  String _documentCacheVersion(SafeDocumentItem? doc, String kind) {
    if (doc == null) return '';
    final material = kind == 'thumb'
        ? 'thumb|${doc.thumbKeyB64 ?? ''}|${doc.hasThumbnail}'
        : 'blob|${doc.fileKeyB64 ?? ''}|${doc.byteLength}|'
              '${doc.digestHex ?? ''}|${doc.mimeType}|${doc.isQuickNote}';
    return crypto.sha256.convert(utf8.encode(material)).toString();
  }

  bool _cacheEntryMatchesIdentity(Map meta) {
    if (meta['identityHash'] != _metadataIdentityHash) return false;
    final safeKey = _safeKeyB64;
    if (safeKey == null) return false;
    final fingerprint = meta['keyFingerprint'];
    // Legacy pinned migration may run before unlock; stamp it on the
    // first unlocked read/write instead of deleting the pinned copy.
    return fingerprint == null || fingerprint == _safeKeyFingerprint(safeKey);
  }

  Future<void> refreshDocumentCacheUsage() async {
    try {
      await _loadOfflineMarks();
      final index = await _loadOfflineIndex();
      var total = 0;
      var pinned = 0;
      for (final entry in index.entries) {
        if (entry.value is! Map) continue;
        final meta = entry.value as Map;
        if (meta['identityHash'] != _metadataIdentityHash) continue;
        final size = (meta['size'] as num?)?.toInt() ?? 0;
        total += size;
        final hash = entry.key.split('.').first;
        if (_offlineMarkedHashes.contains(hash) || meta['pinned'] == true) {
          pinned += size;
        }
      }
      _cacheUsage.value = VaultPlusCacheUsage(
        totalBytes: total,
        pinnedBytes: pinned,
      );
    } catch (_) {}
  }

  Future<VaultPlusCacheUsage> documentCacheUsage() async {
    await refreshDocumentCacheUsage();
    return _cacheUsage.value;
  }

  /// Reads cached ciphertext for any viewed or pinned document.
  /// Validates account/key identity, document version, size and
  /// SHA-256; stale/corrupt entries are deleted and reported as a
  /// miss so the caller falls back to the server or an honest error.
  Future<Uint8List?> _readOfflineCiphertext(
    String docId, {
    required String kind,
    int expectedPlainSize = 0,
    String version = '',
  }) async {
    if (_safeKeyB64 == null) return null;
    try {
      await _loadOfflineMarks();
      final hash = _offlineHash(docId);
      final key = '$hash.$kind';
      final index = await _loadOfflineIndex();
      final meta = index[key];
      if (meta is! Map) return null;
      final storedVersion = meta['version']?.toString() ?? '';
      if (!_cacheEntryMatchesIdentity(meta) ||
          (version.isNotEmpty &&
              storedVersion.isNotEmpty &&
              storedVersion != version) ||
          (expectedPlainSize > 0 &&
              (meta['plainSize'] as num?)?.toInt() != expectedPlainSize)) {
        await _evictOfflineEntry(docId, kind: kind);
        return null;
      }
      final dir = await _offlineCacheDir();
      final file = File('${dir.path}/$key.ovsf');
      if (!await file.exists()) {
        await _evictOfflineEntry(docId, kind: kind);
        return null;
      }
      final bytes = await file.readAsBytes();
      final digest = crypto.sha256.convert(bytes).toString();
      if (bytes.length != (meta['size'] as num?)?.toInt() ||
          digest != meta['sha256']) {
        await _evictOfflineEntry(docId, kind: kind);
        return null;
      }
      meta['lastUsed'] = DateTime.now().millisecondsSinceEpoch;
      meta['pinned'] = _offlineMarkedHashes.contains(hash);
      meta['keyFingerprint'] = _safeKeyFingerprint(_safeKeyB64!);
      if (version.isNotEmpty) meta['version'] = version;
      index[key] = meta;
      await _saveOfflineIndex(index);
      await refreshDocumentCacheUsage();
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeOfflineCiphertext(
    String docId,
    Uint8List ciphertext, {
    required String kind,
    int plainSize = 0,
    String version = '',
  }) async {
    final safeKey = _safeKeyB64;
    if (safeKey == null) return;
    try {
      await _loadOfflineMarks();
      final hash = _offlineHash(docId);
      final key = '$hash.$kind';
      final dir = await _offlineCacheDir();
      final tmp = File('${dir.path}/$key.ovsf.tmp');
      await tmp.writeAsBytes(ciphertext, flush: true);
      await tmp.rename('${dir.path}/$key.ovsf');
      final index = await _loadOfflineIndex();
      index[key] = {
        'size': ciphertext.length,
        'sha256': crypto.sha256.convert(ciphertext).toString(),
        'plainSize': plainSize,
        'lastUsed': DateTime.now().millisecondsSinceEpoch,
        'identityHash': _metadataIdentityHash,
        'keyFingerprint': _safeKeyFingerprint(safeKey),
        'version': version,
        'pinned': _offlineMarkedHashes.contains(hash),
      };
      await _enforceDocumentCacheCap(index, dir);
      await _saveOfflineIndex(index);
      await refreshDocumentCacheUsage();
    } catch (_) {}
  }

  Future<void> _enforceDocumentCacheCap(
    Map<String, dynamic> index,
    Directory dir,
  ) async {
    await _loadOfflineMarks();
    // Keep the pinned flag in sync with the user's marks.
    for (final entry in index.entries) {
      if (entry.value is Map) {
        (entry.value as Map)['pinned'] = _offlineMarkedHashes.contains(
          entry.key.split('.').first,
        );
      }
    }
    final typed = <String, Map<String, dynamic>>{
      for (final e in index.entries)
        if (e.value is Map) e.key: Map<String, dynamic>.from(e.value as Map),
    };
    final evictions = vaultPlusCacheEvictions(
      typed,
      capBytes: _offlineCacheCapBytes,
      pinnedHashes: _offlineMarkedHashes,
    );
    for (final key in evictions) {
      index.remove(key);
      final file = File('${dir.path}/$key.ovsf');
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> _evictOfflineEntry(String docId, {String? kind}) async {
    try {
      final hash = _offlineHash(docId);
      final dir = await _offlineCacheDir();
      final index = await _loadOfflineIndex();
      for (final k in index.keys.toList()) {
        if (k.startsWith('$hash.') && (kind == null || k == '$hash.$kind')) {
          index.remove(k);
          final f = File('${dir.path}/$k.ovsf');
          if (await f.exists()) await f.delete();
        }
      }
      await _saveOfflineIndex(index);
      await refreshDocumentCacheUsage();
    } catch (_) {}
  }

  /// After an authoritative sync, remove cache for deleted documents,
  /// changed document versions and a rotated Vault+ key.
  Future<void> _pruneDocumentCache(List<SafeDocumentItem> documents) async {
    if (_safeKeyB64 == null) return;
    try {
      await _loadOfflineMarks();
      final dir = await _offlineCacheDir();
      final index = await _loadOfflineIndex();
      final byHash = {for (final doc in documents) _offlineHash(doc.id): doc};
      var changed = false;
      for (final key in index.keys.toList()) {
        final parts = key.split('.');
        final hash = parts.first;
        final kind = parts.length > 1 ? parts[1] : '';
        final doc = byHash[hash];
        final meta = index[key];
        final version = doc == null ? '' : _documentCacheVersion(doc, kind);
        final storedVersion = meta is Map
            ? meta['version']?.toString() ?? ''
            : '';
        if (doc == null ||
            meta is! Map ||
            !_cacheEntryMatchesIdentity(meta) ||
            (storedVersion.isNotEmpty && storedVersion != version)) {
          index.remove(key);
          changed = true;
          final file = File('${dir.path}/$key.ovsf');
          if (await file.exists()) await file.delete();
          if (doc == null && _offlineMarkedHashes.remove(hash)) {
            await _saveOfflineMarks();
          }
        } else {
          meta['pinned'] = _offlineMarkedHashes.contains(hash);
          meta['keyFingerprint'] = _safeKeyFingerprint(_safeKeyB64!);
          if (storedVersion.isEmpty && version.isNotEmpty) {
            meta['version'] = version;
          }
        }
      }
      if (changed) await _saveOfflineIndex(index);
      await refreshDocumentCacheUsage();
    } catch (_) {}
  }

  Future<int> offlineCacheSizeBytes() async =>
      (await documentCacheUsage()).totalBytes;

  /// Advanced cleanup: temporary viewed cache only. Pinned
  /// "Lưu ngoại tuyến" documents and their marks are kept.
  Future<void> clearTemporaryDocumentCache() async {
    try {
      await _loadOfflineMarks();
      final dir = await _offlineCacheDir();
      final index = await _loadOfflineIndex();
      for (final key in index.keys.toList()) {
        final hash = key.split('.').first;
        final meta = index[key];
        final pinned =
            _offlineMarkedHashes.contains(hash) ||
            (meta is Map && meta['pinned'] == true);
        if (pinned) continue;
        index.remove(key);
        final file = File('${dir.path}/$key.ovsf');
        if (await file.exists()) await file.delete();
      }
      await _saveOfflineIndex(index);
    } catch (_) {}
    _clearDocRamCache();
    for (final thumb in _thumbCache.values) {
      thumb.fillRange(0, thumb.length, 0);
    }
    _thumbCache.clear();
    await refreshDocumentCacheUsage();
  }

  /// Explicit pinned-cache clear (Vault+ settings / sign-out / reset).
  /// This is separate from Advanced cleanup and unmarks everything.
  Future<void> clearOfflineCache({bool includePinned = true}) async {
    if (!includePinned) {
      await clearTemporaryDocumentCache();
      return;
    }
    try {
      final root = await _documentCacheRoot();
      if (await root.exists()) await root.delete(recursive: true);
      final base = await getApplicationSupportDirectory();
      final legacy = Directory('${base.path}/vault_plus_offline_cache');
      if (await legacy.exists()) await legacy.delete(recursive: true);
    } catch (_) {}
    _offlineMarkedHashes = {};
    await _saveOfflineMarks();
    _cacheUsage.value = const VaultPlusCacheUsage();
    if (!ref.mounted) return;
    state = state.copyWith(
      documents: [
        for (final d in state.documents) d.copyWith(isOfflineReady: false),
      ],
    );
  }

  void _clearDocRamCache() {
    for (final bytes in _docRamCache.values) {
      bytes.fillRange(0, bytes.length, 0);
    }
    _docRamCache.clear();
    _docRamCacheBytes = 0;
  }

  Uint8List? _ramDocGet(String docId) {
    final bytes = _docRamCache.remove(docId);
    if (bytes == null) return null;
    _docRamCache[docId] = bytes; // LRU touch
    return bytes;
  }

  void _ramDocPut(String docId, Uint8List bytes) {
    final old = _docRamCache.remove(docId);
    if (old != null) {
      _docRamCacheBytes -= old.length;
      if (!identical(old, bytes)) old.fillRange(0, old.length, 0);
    }
    if (bytes.length > _ramDocCacheCapBytes) return;
    _docRamCache[docId] = bytes;
    _docRamCacheBytes += bytes.length;
    while (_docRamCacheBytes > _ramDocCacheCapBytes &&
        _docRamCache.length > 1) {
      final evictKey = _docRamCache.keys.first;
      final evicted = _docRamCache.remove(evictKey)!;
      _docRamCacheBytes -= evicted.length;
      evicted.fillRange(0, evicted.length, 0);
    }
  }

  /// When the server Vault+ config was last captured. Unlock skips
  /// re-fetching it while fresh (the entry sync just fetched it);
  /// a stale config still forces a refresh before any KDF runs.
  DateTime? _safeConfigCapturedAt;

  /// In-flight thumbnail loads, deduped by document id, plus a
  /// small concurrency gate: the grid builds every card at once,
  /// and 29 simultaneous download+decrypt jobs used to flood the
  /// network/Rust isolates right after unlock.
  final Map<String, Future<Uint8List?>> _thumbInFlight = {};
  int _thumbActive = 0;
  final List<Completer<void>> _thumbWaiters = [];

  /// Folder names known this session (RAM only). Used as a fail-closed
  /// fallback view when a folder fetch fails (offline/401/5xx): the
  /// local list is kept instead of falsely showing no folders. It is
  /// NOT a backfill source on an authoritative sync, or a folder
  /// deleted on another device would be resurrected from here.
  /// Cleared on sign-out/reset.
  final Set<String> _knownFolders = {};

  /// Server folder entity ids by [safeFolderNameKey] (RAM only, from
  /// the last successful folder fetch/create). The primary id is the
  /// oldest entity for the name; extra entities decrypting to the
  /// same name (cross-device create race) are aliases, merged in the
  /// UI and cleaned up on sync/rename/delete.
  final Map<String, String> _safeFolderIdsByKey = {};
  final Map<String, List<String>> _safeFolderAliasIdsByKey = {};

  bool get _isRemoteSafe =>
      ref.read(authStateProvider.notifier).isRemoteAuthenticated;

  String _newSafeFolderId() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  /// Folder metadata encrypted with the Vault+ safe key, same
  /// CipherString format as document metadata. The server stores
  /// only this string; the plaintext name never leaves the device.
  String _encryptSafeFolderMetadata(String name, String safeKey) =>
      RustCryptoBridge.instance.encryptString(
        jsonEncode({'v': 1, 'name': name}),
        safeKey,
      );

  String? _decryptSafeFolderName(String encryptedMetadata, String safeKey) {
    try {
      final plain = RustCryptoBridge.instance.decryptStringAuto(
        encryptedMetadata,
        safeKey,
      );
      final trimmed = plain.trim();
      if (trimmed.startsWith('{')) {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          final name = decoded['name']?.toString().trim() ?? '';
          return name.isEmpty ? null : name;
        }
        return null;
      }
      // Tolerate a bare-name payload from a future/other client.
      return trimmed.isEmpty ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  String? _canonicalFolderName(String name) {
    final key = safeFolderNameKey(name);
    for (final folder in state.folders) {
      if (safeFolderNameKey(folder) == key) return folder;
    }
    return null;
  }

  /// Rebuilds the id maps from a server folder list. Returns the
  /// decrypted names (server order = oldest first) and how many rows
  /// could not be decrypted with the current safe key.
  ({List<String> names, int undecryptable}) _applySafeFolderRows(
    List<Map<String, dynamic>> rows,
    String safeKey,
  ) {
    final names = <String>[];
    var undecryptable = 0;
    _safeFolderIdsByKey.clear();
    _safeFolderAliasIdsByKey.clear();
    _safeLabelIdsByKey.clear();
    _safeLabelAliasIdsByKey.clear();
    _labelOrder = const [];
    for (final row in rows) {
      final id = row['id']?.toString() ?? '';
      final encrypted = row['encryptedMetadata']?.toString() ?? '';
      final name = encrypted.isEmpty
          ? null
          : _decryptSafeFolderName(encrypted, safeKey);
      if (id.isEmpty || name == null) {
        undecryptable++;
        continue;
      }
      final key = safeFolderNameKey(name);
      if (_safeFolderIdsByKey.containsKey(key)) {
        (_safeFolderAliasIdsByKey[key] ??= []).add(id);
      } else {
        _safeFolderIdsByKey[key] = id;
        names.add(name);
      }
    }
    return (names: names, undecryptable: undecryptable);
  }

  /// Ensures a server folder entity exists for [name] so the folder
  /// persists even when empty. Local/offline-sandbox accounts have no
  /// server, so this is a no-op success there. False (lastError set)
  /// when the entity could not be created/confirmed remotely.
  Future<bool> _ensureSafeFolderEntity(String name) async {
    final key = safeFolderNameKey(name);
    if (_safeFolderIdsByKey.containsKey(key)) return true;
    if (_metadataOutboxDesired != null &&
        _metadataOutboxDesired!.folders.any(
          (f) => safeFolderNameKey(f) == key,
        )) {
      _safeFolderIdsByKey[key] = _newSafeFolderId();
      return true;
    }
    if (!_isRemoteSafe) return true;
    if (_failIfRemoteSessionExpired()) return false;
    final safeKey = _safeKeyB64;
    if (safeKey == null) {
      state = state.copyWith(lastError: 'safe_locked');
      return false;
    }
    try {
      final auth = ref.read(authStateProvider.notifier);
      final id = _newSafeFolderId();
      final created = await _withSessionRefresh(
        () => auth.api.createSafeFolder(
          id: id,
          encryptedMetadata: _encryptSafeFolderMetadata(name.trim(), safeKey),
        ),
      );
      _safeFolderIdsByKey[key] = created['id']?.toString() ?? id;
      return true;
    } catch (e) {
      debugPrint('Vault+ folder create failed: $e');
      state = state.copyWith(lastError: 'safe_folder_sync_failed');
      return false;
    }
  }

  /// Server label entity ids by label key (RAM only), same model as
  /// folders. [_labelOrder] is the user's label-row order, persisted
  /// encrypted on the server (preferences blob) or locally in the
  /// offline sandbox.
  final Map<String, String> _safeLabelIdsByKey = {};
  final Map<String, List<String>> _safeLabelAliasIdsByKey = {};
  List<String> _labelOrder = const [];

  /// Categories already converted to user labels. Persisted inside
  /// the encrypted preferences blob (remote) so a converted label
  /// the user deletes/renames is never recreated by migration.
  final Set<SafeStorageFilter> _convertedCategoryFilters = {};
  static const _localLabelOrderKey = 'ov_vault_plus_label_order';
  static const _localConvertedCategoriesKey =
      'ov_vault_plus_converted_categories';

  String _encryptSafeLabelMetadata(SafeLabel label, String safeKey) =>
      RustCryptoBridge.instance.encryptString(
        jsonEncode({'v': 1, 'name': label.name, 'color': label.colorValue}),
        safeKey,
      );

  SafeLabel? _decryptSafeLabel(String encryptedMetadata, String safeKey) {
    try {
      final plain = RustCryptoBridge.instance.decryptStringAuto(
        encryptedMetadata,
        safeKey,
      );
      return SafeLabel.fromJson(jsonDecode(plain));
    } catch (_) {
      return null;
    }
  }

  SafeLabel? _canonicalLabel(String name) {
    final key = name.trim().toLowerCase();
    for (final label in state.labels) {
      if (label.key == key) return label;
    }
    return null;
  }

  ({List<SafeLabel> labels, int undecryptable}) _applySafeLabelRows(
    List<Map<String, dynamic>> rows,
    String safeKey,
  ) {
    final labels = <SafeLabel>[];
    var undecryptable = 0;
    _safeLabelIdsByKey.clear();
    _safeLabelAliasIdsByKey.clear();
    for (final row in rows) {
      final id = row['id']?.toString() ?? '';
      final encrypted = row['encryptedMetadata']?.toString() ?? '';
      final label = encrypted.isEmpty
          ? null
          : _decryptSafeLabel(encrypted, safeKey);
      if (id.isEmpty || label == null) {
        undecryptable++;
        continue;
      }
      if (_safeLabelIdsByKey.containsKey(label.key)) {
        (_safeLabelAliasIdsByKey[label.key] ??= []).add(id);
      } else {
        _safeLabelIdsByKey[label.key] = id;
        labels.add(label);
      }
    }
    return (labels: labels, undecryptable: undecryptable);
  }

  Future<bool> _ensureSafeLabelEntity(SafeLabel label) async {
    if (_safeLabelIdsByKey.containsKey(label.key)) return true;
    if (_metadataOutboxDesired != null &&
        _metadataOutboxDesired!.labels.any((l) => l.key == label.key)) {
      _safeLabelIdsByKey[label.key] = _newSafeFolderId();
      return true;
    }
    if (!_isRemoteSafe) return true;
    if (_failIfRemoteSessionExpired()) return false;
    final safeKey = _safeKeyB64;
    if (safeKey == null) {
      state = state.copyWith(lastError: 'safe_locked');
      return false;
    }
    try {
      final auth = ref.read(authStateProvider.notifier);
      final id = _newSafeFolderId();
      final created = await _withSessionRefresh(
        () => auth.api.createSafeLabel(
          id: id,
          encryptedMetadata: _encryptSafeLabelMetadata(label, safeKey),
        ),
      );
      _safeLabelIdsByKey[label.key] = created['id']?.toString() ?? id;
      return true;
    } catch (e) {
      debugPrint('Vault+ label create failed: $e');
      state = state.copyWith(lastError: 'safe_label_sync_failed');
      return false;
    }
  }

  /// Persists the label-row order: encrypted preferences blob on the
  /// server, SharedPreferences in the local sandbox. False on remote
  /// failure (callers roll back so the UI never fakes persistence).

  Future<bool> _saveLabelOrder() async {
    if (!_isRemoteSafeAccount) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_localLabelOrderKey, jsonEncode(_labelOrder));
        await prefs.setString(
          _localConvertedCategoriesKey,
          jsonEncode([for (final f in _convertedCategoryFilters) f.name]),
        );
      } catch (_) {}
    }
    // Remote: label order + converted categories are part of the
    // encrypted metadata outbox snapshot queued by the caller.
    return true;
  }

  Future<void> _loadLocalLabelOrder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localLabelOrderKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _labelOrder = [for (final e in decoded) e.toString()];
        }
      }
      final rawConverted = prefs.getString(_localConvertedCategoriesKey);
      if (rawConverted != null) {
        final decoded = jsonDecode(rawConverted);
        if (decoded is List) {
          _convertedCategoryFilters
            ..clear()
            ..addAll(
              decoded
                  .map(
                    (e) => SafeStorageFilter.values
                        .where((f) => f.name == e.toString())
                        .firstOrNull,
                  )
                  .whereType<SafeStorageFilter>(),
            );
        }
      }
      state = state.copyWith(
        labels: mergeSafeLabels(knownLabels: state.labels, order: _labelOrder),
        convertedCategoryFilters: {..._convertedCategoryFilters},
      );
    } catch (_) {}
  }

  Future<bool> _vietnameseLabels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getString('ov_locale') ?? 'vi') == 'vi';
    } catch (_) {
      return true;
    }
  }

  /// Local sandbox migration: same conversion, persisted locally.
  /// Only runs unlocked with documents already decrypted in state.
  Future<void> _migrateLocalCategoryLabels() async {
    if (!state.isUnlocked || state.documents.isEmpty) return;
    final migration = migrateSafeCategoryLabels(
      documents: state.documents,
      existingLabels: state.labels,
      alreadyConverted: _convertedCategoryFilters,
      vietnamese: await _vietnameseLabels(),
    );
    if (!migration.hasChanges) return;
    for (final label in migration.newLabels) {
      if (!_labelOrder.any((n) => n.trim().toLowerCase() == label.key)) {
        _labelOrder = [..._labelOrder, label.name];
      }
    }
    _convertedCategoryFilters.addAll(migration.convertedCategories);
    state = state.copyWith(
      documents: migration.documents,
      labels: mergeSafeLabels(
        knownLabels: migration.labels,
        order: _labelOrder,
      ),
      convertedCategoryFilters: {..._convertedCategoryFilters},
    );
    await _saveLabelOrder();
  }

  /// Registered by VaultPlusScreen: closes search mode on system
  /// back. Returns true when it consumed the back press.
  bool Function()? onBackPressed;

  void setSelectedLabel(String? label) {
    state = label == null
        ? state.copyWith(clearLabel: true)
        : state.copyWith(selectedLabel: label);
  }

  /// Creates a label (server entity first when remote). Duplicate
  /// names (case-insensitive) return the existing label.

  Future<SafeLabel?> createLabel(String name, int colorValue) async {
    final clean = name.trim();
    if (clean.isEmpty) return null;
    final existing = _canonicalLabel(clean);
    if (existing != null) return existing;
    final before = _captureMetadataSnapshot();
    final label = SafeLabel(name: clean, colorValue: colorValue);
    // Client-generated id now, so assign/rename/delete before the
    // first sync keep a stable identity in the outbox.
    _safeLabelIdsByKey[label.key] = _newSafeFolderId();
    _labelOrder = [..._labelOrder, clean];
    state = state.copyWith(
      labels: mergeSafeLabels(
        knownLabels: [...state.labels, label],
        order: _labelOrder,
      ),
      clearError: true,
    );
    if (!await _queueMetadataMutation(before)) return null;
    await _saveLabelOrder();
    return label;
  }

  /// Assigns/unassigns [label] on a document, syncing the encrypted
  /// document metadata. Reverts locally on failure.

  Future<bool> toggleDocumentLabel(String docId, SafeLabel label) async {
    final doc = _docById(docId);
    if (doc == null) return false;
    final before = _captureMetadataSnapshot();
    final assigned = doc.labels.any((l) => l.key == label.key);
    if (!assigned && _canonicalLabel(label.name) == null) {
      _safeLabelIdsByKey[label.key] = _newSafeFolderId();
      if (!_labelOrder.any((n) => safeFolderNameKey(n) == label.key)) {
        _labelOrder = [..._labelOrder, label.name];
      }
      state = state.copyWith(
        labels: mergeSafeLabels(
          knownLabels: [...state.labels, label],
          order: _labelOrder,
        ),
      );
    }
    final updated = doc.copyWith(
      labels: assigned
          ? doc.labels.where((l) => l.key != label.key).toList()
          : [...doc.labels, _canonicalLabel(label.name) ?? label],
    );
    _replaceLocalDoc(updated);
    return _queueMetadataMutation(before);
  }

  /// Renames/recolours a label: entity first, then every assigned
  /// document's encrypted metadata. Partial failure keeps both
  /// labels listed; documents are never deleted.

  Future<bool> renameLabel(
    String oldName,
    String newName,
    int colorValue,
  ) async {
    final clean = newName.trim();
    if (clean.isEmpty) return false;
    final oldKey = oldName.trim().toLowerCase();
    final duplicate = state.labels.any(
      (l) => l.key != oldKey && l.key == clean.toLowerCase(),
    );
    if (duplicate) {
      state = state.copyWith(lastError: 'safe_label_duplicate');
      return false;
    }
    final before = _captureMetadataSnapshot();
    final newLabel = SafeLabel(name: clean, colorValue: colorValue);
    final id = _safeLabelIdsByKey.remove(oldKey) ?? _newSafeFolderId();
    _safeLabelIdsByKey[newLabel.key] = id;
    final aliases = _safeLabelAliasIdsByKey.remove(oldKey);
    if (aliases != null) _safeLabelAliasIdsByKey[newLabel.key] = aliases;
    _labelOrder = [
      for (final n in _labelOrder)
        if (n.trim().toLowerCase() == oldKey) clean else n,
    ];
    if (!_labelOrder.any((n) => n.trim().toLowerCase() == newLabel.key)) {
      _labelOrder = [..._labelOrder, clean];
    }
    state = state.copyWith(
      labels: mergeSafeLabels(
        knownLabels: [
          for (final l in state.labels)
            if (l.key == oldKey) newLabel else l,
          if (!state.labels.any((l) => l.key == oldKey)) newLabel,
        ],
        order: _labelOrder,
      ),
      documents: [
        for (final d in state.documents)
          d.copyWith(
            labels: [
              for (final l in d.labels)
                if (l.key == oldKey) newLabel else l,
            ],
          ),
      ],
      selectedLabel: state.selectedLabel?.trim().toLowerCase() == oldKey
          ? clean
          : state.selectedLabel,
      clearError: true,
    );
    if (!await _queueMetadataMutation(before)) return false;
    await _saveLabelOrder();
    return true;
  }

  /// Deletes a label: assignments are removed from documents first
  /// (documents themselves are never deleted), then the entity.
  /// Partial failure keeps the label listed for retry.

  Future<bool> deleteLabel(String name) async {
    final key = name.trim().toLowerCase();
    final before = _captureMetadataSnapshot();
    _safeLabelIdsByKey.remove(key);
    _safeLabelAliasIdsByKey.remove(key);
    _labelOrder = [
      for (final n in _labelOrder)
        if (n.trim().toLowerCase() != key) n,
    ];
    state = state.copyWith(
      labels: state.labels.where((l) => l.key != key).toList(),
      documents: [
        for (final d in state.documents)
          d.copyWith(labels: d.labels.where((l) => l.key != key).toList()),
      ],
      clearLabel: state.selectedLabel?.trim().toLowerCase() == key,
      clearError: true,
    );
    if (!await _queueMetadataMutation(before)) return false;
    await _saveLabelOrder();
    return true;
  }

  /// Reorders the label row and persists the order encrypted.
  /// Rolls back on remote save failure.

  Future<bool> reorderLabels(List<SafeLabel> ordered) async {
    final before = _captureMetadataSnapshot();
    _labelOrder = [for (final l in ordered) l.name];
    state = state.copyWith(
      labels: mergeSafeLabels(knownLabels: ordered, order: _labelOrder),
    );
    if (!await _queueMetadataMutation(before)) return false;
    await _saveLabelOrder();
    return true;
  }

  Map<String, dynamic> get _safeKdfConfig => {
    'kdf': _safeKdfType,
    'kdfIterations': _safeKdfIterations,
    'kdfMemory': _safeKdfMemory,
    'kdfParallelism': _safeKdfParallelism,
  };

  void _captureSafeConfig(Map<String, dynamic> cfg) {
    String? cfgString(String key) {
      final value = cfg[key];
      return value is String && value.isNotEmpty ? value : null;
    }

    int? cfgInt(String key) => (cfg[key] as num?)?.toInt();
    final nextSalt = cfgString('passcodeSalt');
    final saltChanged =
        nextSalt != null &&
        _passphraseSaltB64 != null &&
        nextSalt != _passphraseSaltB64;
    if (saltChanged) {
      // Credential was replaced on another device: the remembered
      // secret and any withheld-mode wrapped key are stale. Keeping
      // them rejected the correct new PIN locally / unwrapped with
      // the old wrapper.
      _passphraseVerifier = null;
      if (cfgString('passcodeEncryptedSafeKey') == null) {
        _encryptedSafeKey = null;
      }
    }
    _passphraseSaltB64 = nextSalt ?? _passphraseSaltB64;
    // Dual wrappers (migration 0009): capture master wrapper
    // salt/KDF + presence flags. Fingerprint invalidation follows
    // the MASTER wrapper salt (legacy salt when unmigrated), so a
    // PIN-only change on the Extension does not drop Android
    // fingerprint, while a master/credential change does.
    String? masterSalt;
    final wrappers = cfg['wrappers'];
    if (wrappers is Map) {
      final master = wrappers['master'];
      if (master is Map) {
        masterSalt = master['salt']?.toString();
        if (masterSalt != null && masterSalt.isEmpty) masterSalt = null;
        _masterWrapperSaltB64 = masterSalt ?? _masterWrapperSaltB64;
        _masterKdfType = (master['kdfType'] as num?)?.toInt() ?? _masterKdfType;
        _masterKdfIterations =
            (master['kdfIterations'] as num?)?.toInt() ?? _masterKdfIterations;
        _masterKdfMemory =
            (master['kdfMemory'] as num?)?.toInt() ?? _masterKdfMemory;
        _masterKdfParallelism =
            (master['kdfParallelism'] as num?)?.toInt() ??
            _masterKdfParallelism;
      }
      final hasMaster = cfg['hasMasterWrapper'] == true || master != null;
      final hasPin = cfg['hasPinWrapper'] == true || wrappers['pin'] != null;
      if (hasMaster != state.hasMasterWrapper ||
          hasPin != state.hasPinWrapper) {
        state = state.copyWith(
          hasMasterWrapper: hasMaster,
          hasPinWrapper: hasPin,
        );
      }
    }
    final noteSalt = masterSalt ?? nextSalt;
    if (noteSalt != null) {
      _credentialSaltCheck = _noteCredentialSalt(noteSalt);
      unawaited(_credentialSaltCheck);
    }
    // In verifier mode the wrapped key is withheld (null): keep any
    // previously obtained copy instead of erasing it.
    _encryptedSafeKey =
        cfgString('passcodeEncryptedSafeKey') ?? _encryptedSafeKey;
    final credentialType = VaultPlusCredentialType.parse(cfg['credentialType']);
    if (credentialType != VaultPlusCredentialType.unknown &&
        credentialType != state.credentialType) {
      state = state.copyWith(credentialType: credentialType);
    }
    _recoverySaltB64 = cfgString('recoverySalt') ?? _recoverySaltB64;
    _recoveryEncryptedSafeKey =
        cfgString('recoveryEncryptedSafeKey') ?? _recoveryEncryptedSafeKey;
    _safeKdfType = cfgInt('kdfType') ?? _safeKdfType;
    _safeKdfIterations = cfgInt('kdfIterations') ?? _safeKdfIterations;
    _safeKdfMemory = cfgInt('kdfMemory') ?? _safeKdfMemory;
    _safeKdfParallelism = cfgInt('kdfParallelism') ?? _safeKdfParallelism;
    _pinVerifierEnabled = cfg['pinVerifierEnabled'] == true;
    _recoveryKdfIterations =
        cfgInt('recoveryKdfIterations') ?? _recoveryKdfIterations;
    _safeConfigCapturedAt = DateTime.now();
    // The wrapped recovery material on the server is proof a
    // recovery key already exists, even though its plaintext is
    // (by design) nowhere to be shown again.
    if (_recoveryEncryptedSafeKey != null &&
        _recoverySaltB64 != null &&
        !state.hasRecoveryKey) {
      state = state.copyWith(hasRecoveryKey: true);
    }
  }

  @override
  VaultPlusState build() {
    ref.onDispose(() => _metadataRetryTimer?.cancel());
    unawaited(_loadBiometricPref());
    return const VaultPlusState();
  }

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

  /// Adopts an already-configured server Vault+ instead of overwriting
  /// it with a fresh safe key (which would orphan every existing
  /// encrypted document). Keeps local documents, stays locked, and
  /// lets the user unlock with the original passphrase/recovery key.
  /// Encryption format is untouched: only the server-wrapped key
  /// material is copied into RAM, exactly as syncSafeFromServer does.
  void _adoptExistingSafeConfig(Map<String, dynamic> cfg) {
    _captureSafeConfig(cfg);
    _passphraseVerifier = null;
    state = state.copyWith(
      isConfigured: true,
      configStatusKnown: true,
      isCheckingConfig: false,
      isUnlocked: false,
      recoveryConfirmed: true,
      isBusy: false,
      lastError: 'vault_plus_already_configured',
    );
  }

  static bool _safeConfigInitialized(Map<String, dynamic> cfg) =>
      cfg['initialized'] == true || cfg['configured'] == true;

  /// Initializes Vault+ wrapped with the account MASTER PASSWORD
  /// (Android never uses a PIN and no longer creates a separate
  /// Vault+ passphrase). Remote accounts must prove the entered
  /// password is the master password before anything is created.
  /// Runs heavy PBKDF2 key wrapping on a background Isolate.
  Future<bool> setupWithMasterPassword(
    String passphrase, {
    bool biometricEnabled = false,
    bool requireRecoveryConfirmation = false,
  }) async {
    if (state.isBusy) return false;
    if (_isRemoteSafeAccount && await _metadataOutboxFileExists()) {
      state = state.copyWith(
        pendingMetadataSync: true,
        metadataConflict: true,
        lastError: 'safe_metadata_pending',
      );
      return false;
    }
    if (_failIfRemoteSessionExpired()) return false;
    if (passphrase.length < 8) {
      state = state.copyWith(lastError: 'wrong_master_password');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      // The setup secret IS the account master password: prove it
      // before creating a safe Android could never unlock again.
      final authCheck = ref.read(authStateProvider.notifier);
      if (authCheck.isRemoteAuthenticated &&
          !await authCheck.verifyMasterPassword(passphrase)) {
        if (ref.mounted) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'wrong_master_password',
          );
        }
        return false;
      }
      if (!ref.mounted) return false;
      // Refresh first: a stale local state (fresh install, cleared RAM,
      // setup already done on this/another device) must not re-run
      // setup over an existing Vault+. The server would 409
      // already_initialized, and overwriting would orphan its data.
      final authPreCheck = ref.read(authStateProvider.notifier);
      if (authPreCheck.isRemoteAuthenticated) {
        final existingCfg = await authPreCheck.api.fetchSafeConfig();
        if (!ref.mounted) return false;
        if (_safeConfigInitialized(existingCfg)) {
          _adoptExistingSafeConfig(existingCfg);
          return false;
        }
      }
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

      // Verifier mode from day one: the server then withholds the
      // wrapped Safe key from GET config and only releases it after
      // a successful unlock-attempt proof.
      final verifierRes = await bridge.callAsync('derive_safe_pin_verifier', {
        'secret': passphrase,
        'saltB64': passSaltB64,
        'config': const {'kdf': 0, 'kdfIterations': 600000},
        'isPassphrase': true,
      });
      if (!ref.mounted) return false;

      final auth = ref.read(authStateProvider.notifier);
      if (auth.isRemoteAuthenticated) {
        try {
          await auth.api.setupSafe(
            kdfType: 0,
            kdfIterations: 600000,
            passcodeSalt: passSaltB64,
            passcodeEncryptedSafeKey: passEncSafeKey,
            credentialType: VaultPlusCredentialType.passphrase.wireName,
            pinVerifierHash: verifierRes['verifierHashHex']?.toString(),
            wrappers: {
              'master': {
                'kdfType': 0,
                'kdfIterations': 600000,
                'salt': passSaltB64,
                'encryptedSafeKey': passEncSafeKey,
                'verifierHash': verifierRes['verifierHashHex']?.toString(),
              },
            },
            recoverySalt: recSaltB64,
            recoveryKdfIterations: 100000,
            recoveryEncryptedSafeKey: recEncSafeKey,
            autoLockMinutes: state.autoLockMinutes,
          );
        } on ApiException catch (e) {
          // Lost a setup race (another device/session configured
          // Vault+ between the pre-check and this POST): refresh and
          // adopt the server config instead of surfacing a raw 409
          // or overwriting the existing safe.
          final alreadyInitialized =
              e.statusCode == 409 &&
              (e.payload?['error'] == 'already_initialized' ||
                  e.message.contains('already configured'));
          if (!alreadyInitialized) rethrow;
          final existingCfg = await auth.api.fetchSafeConfig();
          if (!ref.mounted) return false;
          if (_safeConfigInitialized(existingCfg)) {
            _adoptExistingSafeConfig(existingCfg);
          } else {
            state = state.copyWith(
              isBusy: false,
              lastError: 'vault_plus_already_configured',
            );
          }
          return false;
        }
        if (!ref.mounted) return false;
      }

      _safeKeyB64 = safeKey;
      await _noteCredentialSalt(passSaltB64);
      if (!ref.mounted) return false;
      // Fingerprint is opt-in at setup and still needs the system
      // prompt: warm cipher -> explicit prompt now; cold cipher ->
      // the blob write below prompts and its success confirms. A
      // cancelled/failed prompt creates the safe with fingerprint
      // OFF, never silently ON.
      var biometricPromptOk = biometricEnabled;
      if (biometricEnabled && _biometricStorageKeyUnlockedThisProcess) {
        biometricPromptOk = await NativeAndroidBridge.authenticateFingerprint(
          'Quét vân tay để bật mở khóa Vault+',
        );
        if (!ref.mounted) return false;
      }
      _biometricCachedSafeKeyB64 = biometricPromptOk ? safeKey : null;
      if (!biometricPromptOk) unawaited(_deleteBiometricBlob());
      _recoverySaltB64 = recSaltB64;
      _recoveryEncryptedSafeKey = recEncSafeKey;
      _passphraseSaltB64 = passSaltB64;
      _masterWrapperSaltB64 = passSaltB64;
      _masterKdfType = 0;
      _masterKdfIterations = 600000;
      _masterKdfMemory = null;
      _masterKdfParallelism = null;
      _encryptedSafeKey = passEncSafeKey;
      _passphraseVerifier = passphrase;
      _safeKdfType = 0;
      _safeKdfIterations = 600000;
      _safeKdfMemory = null;
      _safeKdfParallelism = null;
      _pinVerifierEnabled = auth.isRemoteAuthenticated;

      unawaited(_clearMetadataCache());
      unawaited(clearOfflineCache());
      state = state.copyWith(
        isConfigured: true,
        credentialType: VaultPlusCredentialType.passphrase,
        hasMasterWrapper: true,
        hasPinWrapper: false,
        configStatusKnown: true,
        isCheckingConfig: false,
        isUnlocked: true,
        biometricFetchEnabled: biometricPromptOk,
        recoveryConfirmed: !requireRecoveryConfirmation,
        failedAttempts: 0,
        clearCooldown: true,
        clearError: true,
        safeRecoveryCode: formattedKey,
        hasRecoveryKey: true,
        documents: const [],
        isBusy: false,
      );
      var biometricEnrolled = false;
      if (biometricPromptOk) {
        biometricEnrolled = await _persistBiometricBlob(allowColdPrompt: true);
        if (!biometricEnrolled && ref.mounted) {
          _biometricCachedSafeKeyB64 = null;
          state = state.copyWith(biometricFetchEnabled: false);
          unawaited(_deleteBiometricBlob());
        }
      }
      await _saveBiometricPref(biometricEnrolled);
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
      return false;
    }
  }

  /// Historical name; the secret is the master password now.
  Future<bool> setupPassphrase(
    String passphrase, {
    bool biometricEnabled = false,
    bool requireRecoveryConfirmation = false,
  }) => setupWithMasterPassword(
    passphrase,
    biometricEnabled: biometricEnabled,
    requireRecoveryConfirmation: requireRecoveryConfirmation,
  );

  void confirmRecoveryBackup() {
    state = state.copyWith(recoveryConfirmed: true);
  }

  /// Persists a new credential wrapper + type on the server.
  /// Previously Android change/recovery only mutated RAM, so the old
  /// secret kept working on every other device and the new one died
  /// on restart — the cross-platform half of the credential bug.
  /// Returns false only for a local (non-remote) account.
  Future<bool> _persistCredentialChange({
    required String saltB64,
    required String encryptedSafeKey,
    required String newSecret,
    String? recoverySalt,
    String? recoveryEncryptedSafeKey,
    bool recoveryFlow = false,
  }) async {
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) return false;
    final masterPasswordHash = auth._localMasterVerifier;
    if (masterPasswordHash == null || masterPasswordHash.isEmpty) {
      throw StateError('wrong_master_password');
    }
    final verifierRes = await RustCryptoBridge.instance.callAsync(
      'derive_safe_pin_verifier',
      {
        'secret': newSecret,
        'saltB64': saltB64,
        'config': const {'kdf': 0, 'kdfIterations': 600000},
        'isPassphrase': true,
      },
    );
    if (!ref.mounted) throw StateError('vault_plus_key_unavailable');
    Future<Map<String, dynamic>> submit(bool recover) =>
        auth.api.updateSafeCredential(
          recover: recover,
          masterPasswordHash: masterPasswordHash,
          kdfType: 0,
          kdfIterations: 600000,
          passcodeSalt: saltB64,
          passcodeEncryptedSafeKey: encryptedSafeKey,
          credentialType: VaultPlusCredentialType.passphrase.wireName!,
          pinVerifierHash: verifierRes['verifierHashHex']?.toString(),
          // Android credential changes always (re)establish the
          // master wrapper and replace the wrapper set: recovery /
          // change from Android revokes any Extension PIN wrapper,
          // which must be re-added on the Extension. The legacy
          // fields above mirror this master wrapper for old clients.
          wrappers: {
            'master': {
              'kdfType': 0,
              'kdfIterations': 600000,
              'salt': saltB64,
              'encryptedSafeKey': encryptedSafeKey,
              'verifierHash': verifierRes['verifierHashHex']?.toString(),
            },
          },
          recoverySalt: recoverySalt,
          recoveryKdfIterations: recoverySalt == null ? null : 100000,
          recoveryEncryptedSafeKey: recoveryEncryptedSafeKey,
        );
    // Backend state decides the endpoint; retry once across it when
    // state changed between the config read and submit (same rule
    // as the Extension recovery flow).
    final primaryRecover =
        recoveryFlow && (state.isInCooldown || state.failedAttempts >= 15);
    try {
      final cfg = await submit(primaryRecover);
      if (ref.mounted) _captureSafeConfig(cfg);
    } on ApiException catch (e) {
      final code = e.payload?['error']?.toString();
      final crossRetry =
          (primaryRecover && code == 'recovery_not_required') ||
          (!primaryRecover &&
              (code == 'safe_recovery_required' ||
                  code == 'safe_cooldown_active'));
      if (!crossRetry) rethrow;
      final cfg = await submit(!primaryRecover);
      if (ref.mounted) _captureSafeConfig(cfg);
    }
    _safeKdfType = 0;
    _safeKdfIterations = 600000;
    _safeKdfMemory = null;
    _safeKdfParallelism = null;
    _masterWrapperSaltB64 = saltB64;
    _masterKdfType = 0;
    _masterKdfIterations = 600000;
    _masterKdfMemory = null;
    _masterKdfParallelism = null;
    _pinVerifierEnabled = true;
    if (ref.mounted) {
      state = state.copyWith(hasMasterWrapper: true, hasPinWrapper: false);
    }
    return true;
  }

  /// Adds/replaces the master wrapper for an unlocked safe whose
  /// master wrapper is missing or stale (legacy passphrase safe,
  /// fingerprint/recovery unlock, account master password changed).
  /// The entered password must be the account master password.
  /// Used by Settings migration and by auto-migration after a legacy
  /// unlock proved the entered secret is the master password.
  Future<bool> enableMasterWrapper(
    String masterPassword, {
    bool masterAlreadyVerified = false,
  }) async {
    final safeKey = _safeKeyB64;
    if (safeKey == null) {
      state = state.copyWith(lastError: 'safe_locked');
      return false;
    }
    if (RegExp(r'^\d{6}$').hasMatch(masterPassword) ||
        masterPassword.length < 8) {
      state = state.copyWith(lastError: 'wrong_master_password');
      return false;
    }
    final auth = ref.read(authStateProvider.notifier);
    if (!masterAlreadyVerified &&
        auth.isRemoteAuthenticated &&
        !await auth.verifyMasterPassword(masterPassword)) {
      if (ref.mounted) {
        state = state.copyWith(lastError: 'wrong_master_password');
      }
      return false;
    }
    if (!ref.mounted) return false;
    try {
      final protected = await RustCryptoBridge.instance.callAsync(
        'protect_safe_key_with_passphrase',
        {
          'safeKeyB64': safeKey,
          'passphrase': masterPassword,
          'config': const {'kdf': 0, 'kdfIterations': 600000},
          'forNewAccount': true,
        },
      );
      if (!ref.mounted) return false;
      final salt = protected['saltB64']?.toString() ?? '';
      final wrapped = protected['encryptedSafeKey']?.toString() ?? '';
      if (salt.isEmpty || wrapped.isEmpty) return false;
      final verifierRes = await RustCryptoBridge.instance.callAsync(
        'derive_safe_pin_verifier',
        {
          'secret': masterPassword,
          'saltB64': salt,
          'config': const {'kdf': 0, 'kdfIterations': 600000},
          'isPassphrase': true,
        },
      );
      if (!ref.mounted) return false;
      if (auth.isRemoteAuthenticated) {
        final masterPasswordHash = auth._localMasterVerifier;
        if (masterPasswordHash == null || masterPasswordHash.isEmpty) {
          state = state.copyWith(lastError: 'wrong_master_password');
          return false;
        }
        // PUT one wrapper: a legacy PIN wrapper is preserved
        // server-side as the PIN wrapper; legacy mirror becomes
        // master. Other wrappers are untouched.
        final cfg = await auth.api.putSafeWrapper(
          kind: 'master',
          masterPasswordHash: masterPasswordHash,
          wrapper: {
            'kdfType': 0,
            'kdfIterations': 600000,
            'salt': salt,
            'encryptedSafeKey': wrapped,
            'verifierHash': verifierRes['verifierHashHex']?.toString(),
          },
        );
        if (!ref.mounted) return false;
        _captureSafeConfig(cfg);
      }
      _masterWrapperSaltB64 = salt;
      _masterKdfType = 0;
      _masterKdfIterations = 600000;
      _masterKdfMemory = null;
      _masterKdfParallelism = null;
      _passphraseSaltB64 = salt;
      _encryptedSafeKey = wrapped;
      _passphraseVerifier = masterPassword;
      _safeKdfType = 0;
      _safeKdfIterations = 600000;
      _safeKdfMemory = null;
      _safeKdfParallelism = null;
      _pinVerifierEnabled = auth.isRemoteAuthenticated;
      await _noteCredentialSalt(salt);
      if (!ref.mounted) return false;
      _cacheSafeKeyForBiometric(safeKey);
      state = state.copyWith(
        credentialType: VaultPlusCredentialType.passphrase,
        hasMasterWrapper: true,
        clearError: true,
      );
      return true;
    } catch (e) {
      if (ref.mounted) state = state.copyWith(lastError: e.toString());
      return false;
    }
  }

  /// Verifies the current credential before a change when it was not
  /// proved this session (e.g. fingerprint unlock, then change).
  Future<bool> _verifyCurrentCredential(String current) async {
    // Android never accepts a PIN, even to prove the current
    // credential of a legacy PIN-only safe.
    if (RegExp(r'^\d{6}$').hasMatch(current)) return false;
    if (_passphraseVerifier != null) return current == _passphraseVerifier;
    final auth = ref.read(authStateProvider.notifier);
    final salt = state.hasMasterWrapper
        ? (_masterWrapperSaltB64 ?? _passphraseSaltB64)
        : _passphraseSaltB64;
    if (!auth.isRemoteAuthenticated || !_pinVerifierEnabled || salt == null) {
      // Local sandbox with no proved credential: fail closed unless
      // the wrapped key is in RAM and unwraps to the active Safe key.
      final wrapped = _encryptedSafeKey;
      if (wrapped == null || _safeKeyB64 == null) return false;
      try {
        final res = await RustCryptoBridge.instance.callAsync(
          'unprotect_safe_key_with_passphrase',
          {
            'encryptedSafeKey': wrapped,
            'passphrase': current,
            'saltB64': salt,
            'config': state.hasMasterWrapper
                ? _masterKdfConfig
                : _safeKdfConfig,
            'isPassphrase': true,
          },
        );
        return res['safeKeyB64']?.toString() == _safeKeyB64;
      } catch (_) {
        return false;
      }
    }
    if (state.credentialType.isPin && !state.hasMasterWrapper) {
      // PIN-only legacy safe: no Android credential exists to prove.
      return false;
    }
    var secret = current;
    var isPassphrase = true;
    if (state.credentialType == VaultPlusCredentialType.unknown &&
        auth.userKeyB64 != null &&
        await auth.verifyMasterPassword(current)) {
      secret = auth.userKeyB64!;
      isPassphrase = true;
    }
    final verifierRes = await RustCryptoBridge.instance.callAsync(
      'derive_safe_pin_verifier',
      {
        'secret': secret,
        'saltB64': salt,
        'config': state.hasMasterWrapper ? _masterKdfConfig : _safeKdfConfig,
        'isPassphrase': isPassphrase,
      },
    );
    if (!ref.mounted) return false;
    final resp = await auth.api.verifySafeUnlockAttempt(
      verifierRes['verifierB64'].toString(),
      credentialType: VaultPlusCredentialType.passphrase.wireName,
      wrapper: state.hasMasterWrapper ? 'master' : null,
    );
    return resp['ok'] == true;
  }

  /// Historical name. Android has no Vault+ passphrase to change:
  /// this now (re)establishes the MASTER wrapper. [currentPassphrase]
  /// must prove the existing credential (never a PIN — Android does
  /// not accept PINs) and [newPassphrase] must be the account master
  /// password. Settings UI calls [enableMasterWrapper] directly.
  Future<bool> changePassphrase(
    String currentPassphrase,
    String newPassphrase,
  ) async {
    if (state.isBusy) return false;
    if (RegExp(r'^\d{6}$').hasMatch(currentPassphrase) ||
        RegExp(r'^\d{6}$').hasMatch(newPassphrase) ||
        newPassphrase.length < 8) {
      state = state.copyWith(lastError: 'wrong_master_password');
      return false;
    }
    if (_safeKeyB64 == null) {
      state = state.copyWith(lastError: 'safe_locked');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      if (!await _verifyCurrentCredential(currentPassphrase)) {
        if (ref.mounted) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'current_passphrase_mismatch',
          );
        }
        return false;
      }
      if (!ref.mounted) return false;
      final ok = await enableMasterWrapper(newPassphrase);
      if (ref.mounted) state = state.copyWith(isBusy: false);
      return ok;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
      return false;
    }
  }

  /// Recovery-key unlock. [newPassphrase] is the account MASTER
  /// PASSWORD (historical parameter name): recovery establishes the
  /// master wrapper and revokes any Extension PIN wrapper, which
  /// must be re-added on the Extension.
  Future<bool> recoverWithKey({
    required String recoveryKey,
    required String newPassphrase,
    bool regenerateKey = true,
  }) async {
    if (state.isBusy) return false;
    if (RegExp(r'^\d{6}$').hasMatch(newPassphrase) ||
        newPassphrase.length < 8) {
      state = state.copyWith(lastError: 'wrong_master_password');
      return false;
    }
    final trimmedKey = recoveryKey.trim();
    if (trimmedKey.isEmpty) {
      state = state.copyWith(lastError: 'invalid_recovery_key');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final authMasterCheck = ref.read(authStateProvider.notifier);
      if (authMasterCheck.isRemoteAuthenticated &&
          !await authMasterCheck.verifyMasterPassword(newPassphrase)) {
        if (ref.mounted) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'wrong_master_password',
          );
        }
        return false;
      }
      if (!ref.mounted) return false;
      // Cold start / credential changed elsewhere: recovery material
      // and lockout state must come from the server, not stale RAM.
      final auth = ref.read(authStateProvider.notifier);
      if (auth.isRemoteAuthenticated) {
        final cfg = await auth.api.fetchSafeConfig();
        if (!ref.mounted) return false;
        if (_safeConfigInitialized(cfg)) {
          _captureSafeConfig(cfg);
          final lockedUntilMs = (cfg['lockedUntilMs'] as num?)?.toInt();
          state = state.copyWith(
            failedAttempts:
                (cfg['failedAttempts'] as num?)?.toInt() ??
                state.failedAttempts,
            cooldownUntil: lockedUntilMs == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(lockedUntilMs),
            clearCooldown: lockedUntilMs == null,
          );
        }
      }
      if (_recoveryEncryptedSafeKey == null || _recoverySaltB64 == null) {
        state = state.copyWith(
          isBusy: false,
          lastError: 'invalid_recovery_key',
        );
        return false;
      }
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
      final newSalt = protected['saltB64']?.toString() ?? '';
      final newWrapped = protected['encryptedSafeKey']?.toString() ?? '';
      if (newSalt.isEmpty || newWrapped.isEmpty) {
        throw StateError('vault_plus_key_unavailable');
      }

      String? nextKey = state.safeRecoveryCode;
      String? nextRecoverySalt;
      String? nextRecoveryWrapped;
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
          nextRecoverySalt = recWrapped['saltB64']?.toString();
          nextRecoveryWrapped = recWrapped['encryptedSafeKey']?.toString();
        }
      }
      // Server first (clears lockout only via the recovery endpoint
      // when cooling down / recovery-required): a local-only reset
      // left the old PIN/passphrase alive on other devices.
      await _persistCredentialChange(
        saltB64: newSalt,
        encryptedSafeKey: newWrapped,
        newSecret: newPassphrase,
        recoverySalt: nextRecoverySalt,
        recoveryEncryptedSafeKey: nextRecoveryWrapped,
        recoveryFlow: true,
      );
      if (!ref.mounted) return false;
      await _noteCredentialSalt(newSalt);
      if (!ref.mounted) return false;
      _safeKeyB64 = safeKey;
      _cacheSafeKeyForBiometric(safeKey);
      _passphraseSaltB64 = newSalt;
      _encryptedSafeKey = newWrapped;
      _passphraseVerifier = newPassphrase;
      if (nextRecoverySalt != null) _recoverySaltB64 = nextRecoverySalt;
      if (nextRecoveryWrapped != null) {
        _recoveryEncryptedSafeKey = nextRecoveryWrapped;
      }
      final cached = await _restoreMetadataCacheAndOutbox(safeKey);
      state = state.copyWith(
        isConfigured: true,
        credentialType: VaultPlusCredentialType.passphrase,
        hasMasterWrapper: true,
        hasPinWrapper: false,
        configStatusKnown: true,
        isCheckingConfig: false,
        isUnlocked: true,
        documents: cached?.documents ?? state.documents,
        folders: cached?.folders ?? state.folders,
        labels: cached?.labels ?? state.labels,
        convertedCategoryFilters:
            cached?.convertedCategories ?? state.convertedCategoryFilters,
        pendingMetadataSync:
            _metadataOutboxDesired != null || _metadataOutboxBlocked,
        metadataConflict: _metadataOutboxConflict,
        recoveryConfirmed: true,
        failedAttempts: 0,
        clearCooldown: true,
        clearError: true,
        safeRecoveryCode: nextKey,
        hasRecoveryKey: true,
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

  /// Regenerates the Vault+ recovery key and persists the new wrapping
  /// on the server BEFORE showing the code. The old key stops working
  /// only once the server accepts the replacement; on any failure the
  /// previous wrapping (and the user's saved old key) stays valid and
  /// no new code is shown. Remote accounts must re-authenticate with
  /// the main master password, exactly like a passcode change.
  Future<void> regenerateRecoveryKey({String masterPassword = ''}) async {
    if (state.isBusy) return;
    // Fail closed: without the unlocked Safe key a generated code
    // would wrap nothing and could never recover the safe.
    if (_safeKeyB64 == null) {
      state = state.copyWith(lastError: 'safe_locked');
      return;
    }
    final authState = ref.read(authStateProvider);
    final auth = ref.read(authStateProvider.notifier);
    final remote = isRemoteServerUrl(authState.serverUrl);
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      String? masterPasswordHash;
      if (remote) {
        if (_failIfRemoteSessionExpired()) {
          state = state.copyWith(isBusy: false);
          return;
        }
        if (masterPassword.isEmpty ||
            !await auth.verifyMasterPassword(masterPassword)) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'wrong_master_password',
          );
          return;
        }
        masterPasswordHash = auth._localMasterVerifier;
        if (masterPasswordHash == null || masterPasswordHash.isEmpty) {
          state = state.copyWith(
            isBusy: false,
            lastError: 'wrong_master_password',
          );
          return;
        }
      }
      final bridge = RustCryptoBridge.instance;
      final rec = bridge.call('generate_recovery_key');
      final formatted = rec['formatted']?.toString();
      if (formatted == null || formatted.isEmpty) {
        throw StateError('Failed to generate recovery key');
      }
      final recWrapped = await bridge.callAsync(
        'protect_safe_key_with_recovery_key',
        {
          'safeKeyB64': _safeKeyB64!,
          'recoveryKey': formatted,
          'iterations': 100000,
        },
      );
      if (!ref.mounted) return;
      final salt = recWrapped['saltB64']?.toString();
      final encrypted = recWrapped['encryptedSafeKey']?.toString();
      if (salt == null ||
          salt.isEmpty ||
          encrypted == null ||
          encrypted.isEmpty) {
        throw StateError('Failed to wrap safe key with recovery key');
      }
      if (remote) {
        auth.api.setServerUrl(authState.serverUrl);
        await auth.api.updateSafeRecoveryKey(
          masterPasswordHash: masterPasswordHash!,
          recoverySalt: salt,
          recoveryKdfIterations: 100000,
          recoveryEncryptedSafeKey: encrypted,
        );
        if (!ref.mounted) return;
      }
      // Server accepted (or local sandbox): only now swap local state.
      _recoverySaltB64 = salt;
      _recoveryEncryptedSafeKey = encrypted;
      _recoveryKdfIterations = 100000;
      state = state.copyWith(
        safeRecoveryCode: formatted,
        hasRecoveryKey: true,
        isBusy: false,
        clearError: true,
      );
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
    }
  }

  /// Wipes Vault+. [confirmPassphrase] is the account MASTER
  /// PASSWORD (historical name) — never a PIN or Vault+ passphrase.
  /// Remote accounts delete server-side first (config, wrappers,
  /// items, blobs) so the safe cannot resurrect on next sync.
  Future<bool> resetVaultPlus({required String confirmPassphrase}) async {
    if (!state.isConfigured ||
        confirmPassphrase.isEmpty ||
        RegExp(r'^\d{6}$').hasMatch(confirmPassphrase)) {
      state = state.copyWith(lastError: 'wrong_master_password');
      return false;
    }
    final auth = ref.read(authStateProvider.notifier);
    if (auth.isRemoteAuthenticated) {
      if (!await auth.verifyMasterPassword(confirmPassphrase)) {
        if (ref.mounted) {
          state = state.copyWith(lastError: 'wrong_master_password');
        }
        return false;
      }
      if (!ref.mounted) return false;
    } else if (_passphraseVerifier == null ||
        confirmPassphrase != _passphraseVerifier) {
      state = state.copyWith(lastError: 'wrong_master_password');
      return false;
    }
    if (await _metadataOutboxFileExists()) {
      // Destructive clear would lose unsynced metadata changes.
      state = state.copyWith(
        pendingMetadataSync: true,
        metadataConflict: _metadataOutboxConflict,
        lastError: 'safe_metadata_pending',
      );
      return false;
    }
    if (auth.isRemoteAuthenticated) {
      final masterPasswordHash = auth._localMasterVerifier;
      if (masterPasswordHash == null || masterPasswordHash.isEmpty) {
        state = state.copyWith(lastError: 'wrong_master_password');
        return false;
      }
      try {
        await auth.api.resetSafe(masterPasswordHash: masterPasswordHash);
      } catch (e) {
        if (ref.mounted) state = state.copyWith(lastError: e.toString());
        return false;
      }
      if (!ref.mounted) return false;
    }
    _metadataRetryTimer?.cancel();
    _safeMetadataBase = null;
    _metadataOutboxBase = null;
    _metadataOutboxDesired = null;
    _metadataBlobPendingDocIds = {};
    _safeKeyB64 = null;
    _masterWrapperSaltB64 = null;
    _biometricCachedSafeKeyB64 = null;
    _recoveryEncryptedSafeKey = null;
    _recoverySaltB64 = null;
    _passphraseVerifier = null;
    _passphraseSaltB64 = null;
    _encryptedSafeKey = null;
    _knownFolders.clear();
    _safeFolderIdsByKey.clear();
    _safeFolderAliasIdsByKey.clear();
    _safeLabelIdsByKey.clear();
    _safeLabelAliasIdsByKey.clear();
    _labelOrder = const [];
    _convertedCategoryFilters.clear();
    unawaited(_deleteBiometricBlob());
    unawaited(_saveBiometricPref(false));
    unawaited(_clearMetadataCache());
    unawaited(clearOfflineCache());
    state = const VaultPlusState();
    return true;
  }

  /// Applies Vault+ settings. Turning fingerprint ON is an
  /// enrollment (same contract as the main vault): it needs the
  /// safe unlocked, a successful strong-fingerprint system prompt,
  /// and the blob stored in biometric-bound storage; any failure
  /// leaves it OFF. Other settings apply regardless.
  Future<void> updateSettings({
    int? autoLockMinutes,
    bool? lockOnExit,
    bool? antiScreenshot,
    bool? lockOnFailedAttempts,
    bool? biometricFetchEnabled,
  }) async {
    var effectiveBiometric = biometricFetchEnabled;
    if (biometricFetchEnabled == false) {
      _biometricCachedSafeKeyB64 = null;
      await _deleteBiometricBlob();
      await _saveBiometricPref(false);
    } else if (biometricFetchEnabled == true) {
      effectiveBiometric = false;
      if (_safeKeyB64 != null) {
        var promptOk = true;
        if (_biometricStorageKeyUnlockedThisProcess) {
          promptOk = await NativeAndroidBridge.authenticateFingerprint(
            'Quét vân tay để bật mở khóa Vault+',
          );
        }
        if (promptOk) {
          _biometricCachedSafeKeyB64 = _safeKeyB64;
          state = state.copyWith(biometricFetchEnabled: true);
          effectiveBiometric = await _persistBiometricBlob(
            allowColdPrompt: true,
          );
          if (!effectiveBiometric) {
            _biometricCachedSafeKeyB64 = null;
            await _deleteBiometricBlob();
          }
        }
      }
      await _saveBiometricPref(effectiveBiometric);
    }
    state = state.copyWith(
      autoLockMinutes: autoLockMinutes,
      lockOnExit: lockOnExit,
      antiScreenshot: antiScreenshot,
      lockOnFailedAttempts: lockOnFailedAttempts,
      biometricFetchEnabled: effectiveBiometric,
    );
  }

  /// Unlocks Vault+ with the account MASTER PASSWORD only.
  /// Android never accepts a PIN: a 6-digit entry is rejected
  /// locally without burning a server attempt. Paths:
  ///  - master wrapper present: verifier proof against it;
  ///  - legacy passphrase/unknown: entered master password against
  ///    the legacy wrapper (unknown also tries the legacy user-key
  ///    secret after master verification), then auto-migrates a
  ///    master wrapper when the entered secret is the master;
  ///  - legacy PIN-only: no Android credential exists — migration
  ///    required (Extension PIN unlock or recovery key), no attempt
  ///    is burned trying the master password against a PIN wrapper.
  Future<bool> unlockWithMasterPassword(String passphrase) async {
    if (state.isBusy) return false;
    if (state.isInCooldown) {
      state = state.copyWith(lastError: 'cooldown_active');
      return false;
    }
    if (RegExp(r'^\d{6}$').hasMatch(passphrase) ||
        passphrase.length < 8 ||
        passphrase.length > 128) {
      state = state.copyWith(lastError: 'wrong_master_password');
      return false;
    }
    final authTop = ref.read(authStateProvider.notifier);
    if (!authTop.isRemoteAuthenticated &&
        _passphraseVerifier != null &&
        passphrase != _passphraseVerifier) {
      final attempts = state.failedAttempts + 1;
      state = state.copyWith(
        failedAttempts: attempts,
        cooldownUntil: state.lockOnFailedAttempts && attempts >= 5
            ? DateTime.now().add(const Duration(minutes: 15))
            : null,
        lastError: 'wrong_master_password',
      );
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    // Stage timing only (no secrets) so a slow unlock is diagnosable
    // from logcat: config / masterVerify / verifierKdf / serverVerify
    // / unprotectKdf.
    final unlockWatch = Stopwatch()..start();
    var stageMs = 0;
    int lap() {
      final now = unlockWatch.elapsedMilliseconds;
      final delta = now - stageMs;
      stageMs = now;
      return delta;
    }

    try {
      final auth = ref.read(authStateProvider.notifier);
      // The entry sync already fetched the config seconds ago;
      // re-fetching it here added a full round-trip before any KDF
      // could start. Only refresh when missing/stale (>5 min), so a
      // config changed on another device is still picked up and a
      // cold start (nothing in RAM) behaves exactly as before.
      final configFresh =
          _safeConfigCapturedAt != null &&
          DateTime.now().difference(_safeConfigCapturedAt!) <
              const Duration(minutes: 5) &&
          ((_passphraseSaltB64?.isNotEmpty ?? false) ||
              (_masterWrapperSaltB64?.isNotEmpty ?? false)) &&
          // A PIN-only safe may have been migrated on the Extension
          // since the cached config; always re-check before refusing.
          !(state.credentialType.isPin && !state.hasMasterWrapper);
      if (auth.isRemoteAuthenticated && !configFresh) {
        // Refresh KDF/verifier parameters: a cold start has none in
        // RAM, and legacy configs differ from Flutter-created ones.
        final cfg = await auth.api.fetchSafeConfig();
        if (!ref.mounted) return false;
        if (_safeConfigInitialized(cfg)) _captureSafeConfig(cfg);
      }
      final configMs = lap();
      if (auth.isRemoteAuthenticated &&
          state.credentialType.isPin &&
          !state.hasMasterWrapper) {
        state = state.copyWith(
          isBusy: false,
          lastError: 'vault_plus_master_migration_required',
        );
        return false;
      }
      final useMasterWrapper = state.hasMasterWrapper;
      final activeKdfConfig = useMasterWrapper
          ? _masterKdfConfig
          : _safeKdfConfig;

      // Speculative parallel KDF: the typed secret is almost always
      // the Vault+ passphrase, but that is only known after the
      // (expensive) master-password check. Start the Safe KDF with
      // the passphrase now, in its own isolate, while the master
      // check runs; if the master password does verify, the
      // speculative result is discarded and the legacy secret path
      // runs exactly as before. Fail-closed either way: nothing is
      // sent to the server or unlocked from a speculative result
      // until the master check has decided which secret applies.
      Future<Map<String, dynamic>>? speculativeKdf;
      final specSalt = useMasterWrapper
          ? (_masterWrapperSaltB64 ?? _passphraseSaltB64)
          : _passphraseSaltB64;
      if (specSalt != null && specSalt.isNotEmpty) {
        if (auth.isRemoteAuthenticated &&
            (_pinVerifierEnabled || useMasterWrapper)) {
          speculativeKdf = RustCryptoBridge.instance.callAsync(
            'derive_safe_pin_verifier',
            {
              'secret': passphrase,
              'saltB64': specSalt,
              'config': activeKdfConfig,
              'isPassphrase': true,
            },
          );
        } else if (_encryptedSafeKey != null && _encryptedSafeKey!.isNotEmpty) {
          speculativeKdf = RustCryptoBridge.instance.callAsync(
            'unprotect_safe_key_with_passphrase',
            {
              'encryptedSafeKey': _encryptedSafeKey,
              'passphrase': passphrase,
              'saltB64': specSalt,
              'config': activeKdfConfig,
              'isPassphrase': true,
            },
          );
        }
        // A discarded speculative failure must not surface as an
        // unhandled async error; the real path re-runs and reports.
        speculativeKdf?.ignore();
      }

      // Legacy Android Vault+ wraps the Safe key with a secret
      // derived from the main vault user key, and the user proves
      // the master password. Those configs predate credential-type
      // metadata, so master substitution applies ONLY while the type
      // is unknown: a known PIN safe must never try the master
      // password (that was the reported bug — it burned an attempt
      // and reported the master password wrong), and a known
      // passphrase safe uses the typed passphrase even if it happens
      // to equal the master password.
      var secret = passphrase;
      final userKeyB64 = auth.userKeyB64;
      final masterVerified =
          !useMasterWrapper &&
          state.credentialType == VaultPlusCredentialType.unknown &&
          userKeyB64 != null &&
          userKeyB64.isNotEmpty &&
          await auth.verifyMasterPassword(passphrase);
      if (masterVerified) {
        secret = userKeyB64;
        // Legacy secret wins: the speculative passphrase KDF is
        // wrong for this path, discard it (already ignore()d).
        speculativeKdf = null;
      }
      final masterMs = lap();
      // Non-secret diagnostics only: which secret path was taken and
      // the server KDF shape, so a rejected unlock is diagnosable
      // from logcat without ever logging the password or keys.
      debugPrint(
        'Vault+ unlock: masterVerified=$masterVerified '
        'pinVerifier=$_pinVerifierEnabled kdfType=$_safeKdfType '
        'kdfIterations=$_safeKdfIterations kdfMemory=$_safeKdfMemory '
        'kdfParallelism=$_safeKdfParallelism '
        'hasSalt=${_passphraseSaltB64?.isNotEmpty == true} '
        'configMs=$configMs masterMs=$masterMs '
        'speculative=${speculativeKdf != null}',
      );
      if (!ref.mounted) return false;

      // Local sandbox keeps the wrapped key in RAM; remote verifier
      // mode replaces it with the server-released copy below.
      var wrappedKey = _encryptedSafeKey;
      var saltB64 = useMasterWrapper
          ? (_masterWrapperSaltB64 ?? _passphraseSaltB64)
          : _passphraseSaltB64;
      const provenType = VaultPlusCredentialType.passphrase;
      const secretIsPassphrase = true;
      if (auth.isRemoteAuthenticated &&
          (_pinVerifierEnabled || useMasterWrapper)) {
        // Verifier mode: GET config withholds the wrapped key. Prove
        // the secret to the server; only then does it release it.
        if (saltB64 == null || saltB64.isEmpty) {
          throw StateError('vault_plus_key_unavailable');
        }
        final verifierRes =
            await (speculativeKdf ??
                RustCryptoBridge.instance.callAsync(
                  'derive_safe_pin_verifier',
                  {
                    'secret': secret,
                    'saltB64': saltB64,
                    'config': activeKdfConfig,
                    'isPassphrase': secretIsPassphrase,
                  },
                ));
        speculativeKdf = null;
        if (!ref.mounted) return false;
        final verifierMs = lap();
        final resp = await auth.api.verifySafeUnlockAttempt(
          verifierRes['verifierB64'].toString(),
          credentialType: provenType.wireName,
          wrapper: useMasterWrapper ? 'master' : null,
        );
        debugPrint(
          'Vault+ unlock timing: verifierKdfMs=$verifierMs '
          'serverVerifyMs=${lap()}',
        );
        if (!ref.mounted) return false;
        if (resp['ok'] != true) {
          final lockedUntilMs = (resp['lockedUntilMs'] as num?)?.toInt();
          state = state.copyWith(
            isBusy: false,
            failedAttempts:
                (resp['failedAttempts'] as num?)?.toInt() ??
                state.failedAttempts + 1,
            cooldownUntil: lockedUntilMs != null
                ? DateTime.fromMillisecondsSinceEpoch(lockedUntilMs)
                : null,
            lastError: resp['recoveryRequired'] == true
                ? 'vault_plus_recovery_required'
                : 'wrong_master_password',
          );
          return false;
        }
        wrappedKey =
            resp['encryptedSafeKey']?.toString() ??
            resp['passcodeEncryptedSafeKey']?.toString();
        saltB64 =
            resp['salt']?.toString() ??
            resp['passcodeSalt']?.toString() ??
            saltB64;
        if (useMasterWrapper) {
          _masterWrapperSaltB64 = saltB64;
        } else {
          _encryptedSafeKey = wrappedKey;
          _passphraseSaltB64 = saltB64;
        }
      }

      // Fail closed: never invent a Safe key. A random key unlocks
      // an empty-looking vault whose real documents can never be
      // decrypted — that was the "Encrypted File" bug.
      if (wrappedKey == null ||
          wrappedKey.isEmpty ||
          saltB64 == null ||
          saltB64.isEmpty) {
        throw StateError('vault_plus_key_unavailable');
      }
      final res =
          await (speculativeKdf ??
              RustCryptoBridge.instance.callAsync(
                'unprotect_safe_key_with_passphrase',
                {
                  'encryptedSafeKey': wrappedKey,
                  'passphrase': secret,
                  'saltB64': saltB64,
                  'config': activeKdfConfig,
                  'isPassphrase': secretIsPassphrase,
                },
              ));
      debugPrint(
        'Vault+ unlock timing: unprotectKdfMs=${lap()} '
        'totalMs=${unlockWatch.elapsedMilliseconds}',
      );
      if (!ref.mounted) return false;
      final safeKey = res['safeKeyB64']?.toString() ?? '';
      if (safeKey.isEmpty) throw StateError('vault_plus_key_unavailable');
      _safeKeyB64 = safeKey;
      // Credential proved: drop any stale fingerprint blob first,
      // then cache this Safe key so fingerprint works from now on.
      await _noteCredentialSalt(saltB64);
      if (!ref.mounted) return false;
      // Auto-migration: a legacy unlock whose entered secret IS the
      // account master password establishes the master wrapper now,
      // so future Android unlocks use it directly. Failure is
      // non-fatal: the safe is unlocked and Settings can retry.
      var migratedMaster = useMasterWrapper;
      if (auth.isRemoteAuthenticated && !useMasterWrapper) {
        final enteredIsMaster =
            masterVerified || await auth.verifyMasterPassword(passphrase);
        if (!ref.mounted) return false;
        if (enteredIsMaster) {
          migratedMaster = await enableMasterWrapper(
            passphrase,
            masterAlreadyVerified: true,
          );
          if (!ref.mounted) return false;
        }
      }
      _passphraseVerifier = (migratedMaster || !auth.isRemoteAuthenticated)
          ? passphrase
          : null;
      _cacheSafeKeyForBiometric(safeKey);
      final cached = await _restoreMetadataCacheAndOutbox(safeKey);
      state = state.copyWith(
        isConfigured: true,
        credentialType: provenType,
        hasMasterWrapper: migratedMaster || state.hasMasterWrapper,
        configStatusKnown: true,
        isCheckingConfig: false,
        isUnlocked: true,
        documents: cached?.documents ?? state.documents,
        folders: cached?.folders ?? state.folders,
        labels: cached?.labels ?? state.labels,
        convertedCategoryFilters:
            cached?.convertedCategories ?? state.convertedCategoryFilters,
        pendingMetadataSync:
            _metadataOutboxDesired != null || _metadataOutboxBlocked,
        metadataConflict: _metadataOutboxConflict,
        failedAttempts: 0,
        clearCooldown: true,
        clearError: true,
        isBusy: false,
      );
      return true;
    } on ApiException catch (e) {
      if (ref.mounted) {
        final lockedUntilMs = (e.payload?['lockedUntilMs'] as num?)?.toInt();
        state = state.copyWith(
          isBusy: false,
          failedAttempts:
              (e.payload?['failedAttempts'] as num?)?.toInt() ??
              state.failedAttempts,
          cooldownUntil: lockedUntilMs != null
              ? DateTime.fromMillisecondsSinceEpoch(lockedUntilMs)
              : null,
          lastError: e.statusCode == 423
              ? 'vault_plus_recovery_required'
              : e.statusCode == 429
              ? 'cooldown_active'
              : e.payload?['error'] == 'wrapper_not_configured'
              ? 'vault_plus_master_migration_required'
              : 'wrong_master_password',
        );
      }
      return false;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, lastError: e.toString());
      }
      return false;
    }
  }

  /// Historical name; Android unlock is master-password only.
  Future<bool> unlockWithPassphrase(String passphrase) =>
      unlockWithMasterPassword(passphrase);

  /// Biometric unlock (fail-closed) with exactly one fingerprint
  /// prompt: explicit when the key is warm in RAM, otherwise the
  /// Keystore blob read prompts itself.
  /// [authenticated] is for tests / injected authenticators.
  Future<bool> unlockWithBiometrics({bool authenticated = false}) async {
    if (!state.isConfigured || !state.biometricFetchEnabled) return false;
    if (_biometricUnlockInFlight) return false;
    if (state.isInCooldown) {
      state = state.copyWith(lastError: 'cooldown_active');
      return false;
    }
    _biometricUnlockInFlight = true;
    try {
      // A wrapper changed on another device must drop the stale blob
      // before any fingerprint read can use it.
      await _credentialSaltCheck;
      String? safeKey;
      if (!authenticated && _biometricStorageKeyUnlockedThisProcess) {
        final passed = await NativeAndroidBridge.authenticateFingerprint(
          'Quét vân tay để mở Vault+',
        );
        if (!passed) {
          state = state.copyWith(lastError: 'biometric_failed');
          return false;
        }
      }
      {
        final raw = await _biometricStorage.read(key: _biometricBlobKey);
        _biometricStorageKeyUnlockedThisProcess = true;
        if (raw == null || raw.isEmpty) {
          await _disableMissingBiometricBlob();
          state = state.copyWith(lastError: 'biometric_failed');
          return false;
        }
        final blob = jsonDecode(raw) as Map<String, dynamic>;
        final auth = ref.read(authStateProvider);
        final blobEmail = blob['email']?.toString() ?? '';
        final blobServer = blob['serverUrl']?.toString() ?? '';
        if ((blobEmail.isNotEmpty && blobEmail != auth.email) ||
            (blobServer.isNotEmpty && blobServer != auth.serverUrl)) {
          await _disableMissingBiometricBlob();
          state = state.copyWith(lastError: 'biometric_failed');
          return false;
        }
        safeKey = blob['safeKeyB64']?.toString();
        if (safeKey == null || safeKey.isEmpty) {
          await _disableMissingBiometricBlob();
          state = state.copyWith(lastError: 'biometric_failed');
          return false;
        }
        _biometricCachedSafeKeyB64 = safeKey;
      }
      if (!ref.mounted) return false;
      _safeKeyB64 = safeKey;
      final cached = await _restoreMetadataCacheAndOutbox(safeKey);
      state = state.copyWith(
        isUnlocked: true,
        clearError: true,
        documents: cached?.documents ?? state.documents,
        folders: cached?.folders ?? state.folders,
        labels: cached?.labels ?? state.labels,
        convertedCategoryFilters:
            cached?.convertedCategories ?? state.convertedCategoryFilters,
        pendingMetadataSync:
            _metadataOutboxDesired != null || _metadataOutboxBlocked,
        metadataConflict: _metadataOutboxConflict,
      );
      debugPrint('Vault+ biometric unlock: ok');
      return true;
    } catch (e) {
      debugPrint('Vault+ biometric unlock failed: ${e.runtimeType}');
      if (ref.mounted) {
        state = state.copyWith(lastError: 'biometric_failed');
      }
      return false;
    } finally {
      _biometricUnlockInFlight = false;
    }
  }

  void lockSafe() {
    _metadataRetryTimer?.cancel();
    unawaited(NativeAndroidBridge.clearDocumentExport());
    _safeKeyB64 = null;
    _biometricCachedSafeKeyB64 = null;
    _clearDocRamCache();
    for (final thumb in _thumbCache.values) {
      thumb.fillRange(0, thumb.length, 0);
    }
    _thumbCache.clear();
    // Plaintext recovery code must not outlive the unlocked session;
    // hasRecoveryKey stays so the UI still knows one exists.
    state = state.copyWith(isUnlocked: false, clearSafeRecoveryCode: true);
  }

  void clearAll() {
    _metadataRetryTimer?.cancel();
    unawaited(NativeAndroidBridge.clearDocumentExport());
    // The encrypted metadata outbox file is intentionally kept,
    // bound to account identity + Safe key: signing back into the
    // same account resumes it, another account/key can never read
    // or apply it. RAM copies are dropped here.
    _safeMetadataBase = null;
    _metadataOutboxBase = null;
    _metadataOutboxDesired = null;
    _metadataBlobPendingDocIds = {};
    _metadataOutboxBlocked = false;
    _metadataOutboxConflict = false;
    _metadataOutboxAttempts = 0;
    _safeKeyB64 = null;
    _biometricCachedSafeKeyB64 = null;
    _recoveryEncryptedSafeKey = null;
    _recoverySaltB64 = null;
    _passphraseVerifier = null;
    _passphraseSaltB64 = null;
    _encryptedSafeKey = null;
    _pinVerifierEnabled = false;
    _safeConfigCapturedAt = null;
    _knownFolders.clear();
    _safeFolderIdsByKey.clear();
    _safeFolderAliasIdsByKey.clear();
    _safeLabelIdsByKey.clear();
    _safeLabelAliasIdsByKey.clear();
    _labelOrder = const [];
    unawaited(_deleteBiometricBlob());
    // Sign-out revokes Vault+ fingerprint too: it stays OFF after
    // signing back in until re-enabled with a fingerprint prompt.
    unawaited(_saveBiometricPref(false));
    _clearDocRamCache();
    // Sign-out/account change: marked offline copies must not carry
    // over to another account on this device.
    unawaited(clearOfflineCache());
    unawaited(_clearMetadataCache());
    for (final thumb in _thumbCache.values) {
      thumb.fillRange(0, thumb.length, 0);
    }
    _thumbCache.clear();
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

  Future<void> setBiometricFetchEnabled(bool enabled) =>
      updateSettings(biometricFetchEnabled: enabled);

  String _newFileKeyB64() =>
      base64Encode(List<int>.generate(32, (_) => Random.secure().nextInt(256)));

  /// Encrypted-metadata JSON in the legacy SafeItemMetadata shape
  /// (v/title/fileName/mimeType/category/folderName/notes/fileKeyB64/
  /// thumbKeyB64/originalSize/originalSha256/expiresAt) plus the
  /// Flutter-era fields, so legacy Android, the extension and this
  /// app can all read each other's documents. The per-file key lives
  /// only inside this SafeKey-encrypted metadata.
  String _safeMetadataJson({
    required String title,
    required String mimeType,
    required int byteLength,
    required String category,
    required String fileKeyB64,
    String? folderId,
    bool isQuickNote = false,
    String? noteContent,
    String? fileName,
    String? thumbKeyB64,
    String? notes,
    String? expiresAt,
    String? sha256Hex,
    List<SafeLabel> labels = const [],
  }) {
    return jsonEncode({
      'v': 1,
      'title': title,
      'fileName': fileName ?? title,
      'mimeType': mimeType,
      'category': category,
      'folderName': ?folderId,
      'notes': ?notes,
      'fileKeyB64': fileKeyB64,
      'thumbKeyB64': ?thumbKeyB64,
      'originalSize': byteLength,
      'originalSha256': sha256Hex ?? '',
      'expiresAt': ?expiresAt,
      // Flutter-era aliases.
      'byteLength': byteLength,
      'folderId': ?folderId,
      'isQuickNote': isQuickNote,
      'noteContent': ?noteContent,
      // User labels live only inside this encrypted metadata.
      if (labels.isNotEmpty) 'labels': [for (final l in labels) l.toJson()],
    });
  }

  /// Encrypts camera/photo/PDF payload in RAM as `OVSF v1` before adding to safe index.
  void addEncryptedDocument({
    required String title,
    required String mimeType,
    required Uint8List plainBytes,
    String? folderId,
    bool isQuickNote = false,
    String? noteContent,
    String category = 'other',
    List<SafeLabel> labels = const [],
  }) {
    final docId = 'safe-${DateTime.now().microsecondsSinceEpoch}';
    final fileKeyB64 = _newFileKeyB64();
    if (_safeKeyB64 != null) {
      RustCryptoBridge.instance.call('encrypt_safe_file_binary', {
        'plaintextB64': base64Encode(plainBytes),
        'fileKeyB64': fileKeyB64,
        'itemId': docId,
        'kind': 'blob',
      });
    }
    final doc = SafeDocumentItem(
      id: docId,
      title: title,
      mimeType: mimeType,
      byteLength: plainBytes.length,
      createdAt: DateTime.now().toIso8601String().split('T').first,
      folderId: folderId ?? state.selectedFolder,
      isQuickNote: isQuickNote,
      noteContent: noteContent,
      digestHex: crypto.sha256.convert(plainBytes).toString(),
      category: category,
      fileName: title,
      fileKeyB64: fileKeyB64,
      labels: labels,
    );
    state = state.copyWith(documents: [doc, ...state.documents]);
  }

  /// Runs [call]; on a 401 (expired access token, e.g. restored
  /// from the biometric blob after an app update) refreshes the
  /// session once, persists the rotated tokens, and retries.
  Future<T> _withSessionRefresh<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      if (e.statusCode != 401) rethrow;
      final auth = ref.read(authStateProvider.notifier);
      if (!await auth.api.refreshSession()) rethrow;
      unawaited(auth.persistBiometricSession());
      return call();
    }
  }

  /// Fetches Vault+ config and encrypted item list from `/api/openvault/safe/*`.
  ///
  /// Fail-closed on the configured flag: [VaultPlusState.configStatusKnown]
  /// only becomes true once the server has answered. Any error
  /// (401 after a failed refresh, timeout, 5xx) leaves it unknown so
  /// the UI shows checking/retry instead of offering to initialize
  /// a new safe over the existing one.
  Future<bool> syncSafeFromServer() {
    final inFlight = _syncInFlight;
    if (inFlight != null) return inFlight;
    late final Future<bool> future;
    future = _syncSafeFromServerOnce().whenComplete(() {
      if (identical(_syncInFlight, future)) _syncInFlight = null;
    });
    _syncInFlight = future;
    return future;
  }

  Future<bool> _syncSafeFromServerOnce() async {
    if (_failIfRemoteSessionExpired()) {
      state = state.copyWith(isCheckingConfig: false);
      return false;
    }
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) {
      // Local/offline sandbox: there is no server safe to discover,
      // so the local state is authoritative.
      state = state.copyWith(configStatusKnown: true, isCheckingConfig: false);
      await _loadLocalLabelOrder();
      await _migrateLocalCategoryLabels();
      return true;
    }
    if (_safeKeyB64 != null &&
        state.isUnlocked &&
        _metadataOutboxDesired != null) {
      final flushed = await _flushMetadataOutbox();
      if (!flushed || _metadataOutboxDesired != null) {
        state = state.copyWith(
          isConfigured: true,
          configStatusKnown: true,
          isCheckingConfig: false,
          pendingMetadataSync: true,
          metadataConflict: _metadataOutboxConflict,
          lastError: _metadataOutboxConflict
              ? 'safe_metadata_conflict'
              : state.lastError,
        );
        return false;
      }
    }
    final syncGeneration = _metadataGeneration;
    state = state.copyWith(isCheckingConfig: true, clearError: true);
    final syncWatch = Stopwatch()..start();
    try {
      // Once a safe is known to exist (post-unlock / re-entry), the
      // config and item list are independent: fetch both at once
      // instead of paying two sequential round-trips before any
      // document can render. First discovery stays sequential so a
      // not-yet-configured account never lists items.
      List<dynamic>? prefetchedItems;
      final Map<String, dynamic> cfg;
      if (state.isConfigured) {
        final both = await Future.wait<dynamic>([
          _withSessionRefresh(auth.api.fetchSafeConfig),
          _withSessionRefresh(auth.api.listSafeItems),
        ]);
        cfg = both[0] as Map<String, dynamic>;
        prefetchedItems = both[1] as List<dynamic>;
      } else {
        cfg = await _withSessionRefresh(auth.api.fetchSafeConfig);
      }
      // Backend serializes this as `initialized` (serializeSafeConfig);
      // `configured` is accepted for older/other backends. Reading only
      // `configured` made an existing Vault+ look unconfigured, so the
      // app offered setup again and the server answered 409
      // already_initialized.
      final configured =
          cfg['initialized'] == true || cfg['configured'] == true;
      if (!configured) {
        // The server positively confirmed there is no safe yet.
        // Never wipe a locally unlocked safe on a stale/empty config
        // response; only mark unconfigured when nothing is set up here.
        state = state.copyWith(
          isConfigured: state.isConfigured,
          configStatusKnown: true,
          isCheckingConfig: false,
          documents: state.isConfigured ? state.documents : const [],
        );
        return true;
      }
      _captureSafeConfig(cfg);
      if (_safeKeyB64 == null) {
        // Locked: metadata cannot be decrypted yet. Do not build
        // "Encrypted File" placeholder documents that flash before
        // the real list; unlock restores the encrypted cache, then
        // this sync refreshes it in the background.
        state = state.copyWith(
          isConfigured: true,
          configStatusKnown: true,
          isCheckingConfig: false,
        );
        return true;
      }
      // Mark configured as soon as the server confirms it, before
      // listing items: a failure below must not drop the UI back to
      // the initialize-a-new-safe flow.
      state = state.copyWith(isConfigured: true, configStatusKnown: true);
      final List<dynamic> itemsRaw =
          prefetchedItems ?? await _withSessionRefresh(auth.api.listSafeItems);
      final safeKey = _safeKeyB64;
      // While locked we cannot decrypt metadata. Keep any already
      // decrypted list instead of replacing it with placeholders;
      // the post-unlock sync refreshes it for real.
      if (safeKey == null &&
          (state.documents.isNotEmpty ||
              state.labels.isNotEmpty ||
              state.folders.isNotEmpty)) {
        state = state.copyWith(
          isConfigured: true,
          configStatusKnown: true,
          isCheckingConfig: false,
        );
        return true;
      }
      final docs = <SafeDocumentItem>[];
      var undecryptable = 0;
      for (final row in itemsRaw) {
        final id = row['id']?.toString() ?? '';
        String title = 'Encrypted File';
        String mimeType = 'application/octet-stream';
        var byteLength =
            ((row['blobSizeBytes'] ?? row['blobBytes']) as num?)?.toInt() ?? 0;
        String? folderId;
        var isQuickNote = false;
        String? noteContent;
        var category = row['category']?.toString() ?? 'other';
        String? fileName;
        String? fileKeyB64;
        String? thumbKeyB64;
        String? notes;
        String? expiresAt;
        var docLabels = const <SafeLabel>[];
        if (safeKey != null && row['encryptedMetadata'] != null) {
          try {
            final metaJson = RustCryptoBridge.instance.decryptStringAuto(
              row['encryptedMetadata'].toString(),
              safeKey,
            );
            final meta = jsonDecode(metaJson) as Map<String, dynamic>;
            title = meta['title']?.toString() ?? title;
            mimeType = meta['mimeType']?.toString() ?? mimeType;
            byteLength =
                (meta['originalSize'] as num?)?.toInt() ??
                (meta['byteLength'] as num?)?.toInt() ??
                byteLength;
            // Legacy field is folderName; Flutter-era is folderId.
            folderId =
                meta['folderName']?.toString() ?? meta['folderId']?.toString();
            if (folderId != null && folderId.isEmpty) folderId = null;
            // Legacy `notes` is an annotation, not the body: only
            // Flutter quick notes carry isQuickNote/noteContent.
            isQuickNote =
                meta['isQuickNote'] == true || meta['noteContent'] != null;
            noteContent = meta['noteContent']?.toString();
            category = meta['category']?.toString() ?? category;
            fileName = meta['fileName']?.toString();
            fileKeyB64 = meta['fileKeyB64']?.toString();
            thumbKeyB64 = meta['thumbKeyB64']?.toString();
            notes = meta['notes']?.toString();
            expiresAt = meta['expiresAt']?.toString();
            final rawLabels = meta['labels'];
            if (rawLabels is List) {
              docLabels = [for (final e in rawLabels) ?SafeLabel.fromJson(e)];
            }
          } catch (_) {
            undecryptable++;
          }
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
            category: category,
            fileName: fileName,
            fileKeyB64: fileKeyB64,
            thumbKeyB64: thumbKeyB64,
            hasThumbnail: row['hasThumbnail'] == true,
            notes: notes,
            expiresAt: expiresAt,
            labels: docLabels,
          ),
        );
      }
      if (undecryptable > 0) {
        // No titles/keys in the log — just the count, so a wrong-key
        // unlock is diagnosable instead of silently placeholdered.
        debugPrint(
          'Vault+ sync: $undecryptable/${itemsRaw.length} item metadata '
          'could not be decrypted with the current Safe key',
        );
      }
      // Folders: server folder entities (empty folders included)
      // merged with the encrypted folderName in document metadata.
      // Document-only folders (created before folder entities, or by
      // an older client) are backfilled as entities here so they
      // survive being emptied later. Fail closed: if the folder
      // fetch fails or a row cannot be decrypted, keep the local
      // folder list (unioned with document folders) instead of
      // falsely showing none, and report the sync as failed so the
      // UI can surface it. While locked (no safe key) names cannot
      // be decrypted, so the previous list is kept as-is.
      final documentFolderNames = <String>[
        for (final d in docs)
          if (d.folderId != null && d.folderId!.trim().isNotEmpty)
            d.folderId!.trim(),
      ];
      var serverFolderNames = <String>[];
      var foldersAuthoritative = false;
      var folderSyncFailed = false;
      // Folder entities, label entities and encrypted preferences are
      // independent: fetch them together instead of three sequential
      // round-trips while the cached list is already on screen.
      Future<({dynamic value, Object? error})> capture(
        Future<dynamic> Function() call,
      ) async {
        try {
          return (value: await call(), error: null);
        } catch (e) {
          return (value: null, error: e);
        }
      }

      final folderRowsFuture = safeKey == null
          ? null
          : capture(() => _withSessionRefresh(auth.api.listSafeFolders));
      final labelRowsFuture = safeKey == null
          ? null
          : capture(() => _withSessionRefresh(auth.api.listSafeLabels));
      final prefsFuture = safeKey == null
          ? null
          : capture(() => _withSessionRefresh(auth.api.fetchSafePreferences));
      if (safeKey != null) {
        try {
          final fetched = await folderRowsFuture!;
          if (fetched.error != null) throw fetched.error!;
          final rows = fetched.value as List<Map<String, dynamic>>;
          final applied = _applySafeFolderRows(rows, safeKey);
          serverFolderNames = applied.names;
          if (syncGeneration != _metadataGeneration ||
              _metadataOutboxDesired != null) {
            folderSyncFailed = true;
          } else if (applied.undecryptable > 0) {
            debugPrint(
              'Vault+ sync: ${applied.undecryptable} folder rows could '
              'not be decrypted with the current Safe key',
            );
            folderSyncFailed = true;
          } else {
            foldersAuthoritative = true;
            // Backfill document-only folders as server entities.
            final backfill = mergeSafeFolderNames(
              documentNames: documentFolderNames,
            );
            for (final name in backfill) {
              if (_safeFolderIdsByKey.containsKey(safeFolderNameKey(name))) {
                continue;
              }
              if (await _ensureSafeFolderEntity(name)) {
                serverFolderNames = [...serverFolderNames, name];
              } else {
                folderSyncFailed = true;
                break;
              }
            }
            // Clean up duplicate entities for the same name (create
            // race across devices); the merged UI already shows one.
            for (final key in _safeFolderAliasIdsByKey.keys.toList()) {
              final aliases = _safeFolderAliasIdsByKey[key] ?? const [];
              if (aliases.isEmpty) continue;
              final primary = _safeFolderIdsByKey[key];
              var allDeleted = true;
              for (final aliasId in aliases) {
                try {
                  await _withSessionRefresh(
                    () => auth.api.deleteSafeFolder(aliasId),
                  );
                } on ApiException catch (e) {
                  if (e.statusCode != 404) allDeleted = false;
                } catch (_) {
                  allDeleted = false;
                }
              }
              if (allDeleted) {
                _safeFolderAliasIdsByKey.remove(key);
              } else {
                // Keep the aliases tracked for rename/delete; the
                // folder itself is still correct in the UI.
                if (primary != null) _safeFolderIdsByKey[key] = primary;
                folderSyncFailed = true;
              }
            }
          }
        } catch (e) {
          debugPrint('Vault+ folder sync failed: $e');
          folderSyncFailed = true;
        }
      }
      final folders = mergeSafeFolderNames(
        serverNames: serverFolderNames,
        documentNames: documentFolderNames,
        // Authoritative sync: only server + document folders exist,
        // so a folder deleted on another device disappears here.
        // Otherwise keep the local view rather than dropping folders
        // on an offline/auth/unknown error.
        knownNames: foldersAuthoritative
            ? const []
            : {..._knownFolders, ...state.folders},
      );
      // Normalize document folder casing to the canonical folder
      // name so filtering/selection match the merged list.
      final canonicalByKey = {for (final f in folders) safeFolderNameKey(f): f};
      final normalizedDocs = <SafeDocumentItem>[
        for (final d in docs)
          if (d.folderId != null &&
              canonicalByKey[safeFolderNameKey(d.folderId!)] != null &&
              canonicalByKey[safeFolderNameKey(d.folderId!)] != d.folderId)
            d.copyWith(folderId: canonicalByKey[safeFolderNameKey(d.folderId!)])
          else
            d,
      ];
      _knownFolders
        ..clear()
        ..addAll(folders);
      // Labels: server entities (empty labels included) merged with
      // assignments in document metadata; document-only labels are
      // backfilled as entities. Same fail-closed contract as
      // folders. The label-row order comes from the encrypted
      // preferences blob.
      final documentLabels = <SafeLabel>[
        for (final d in normalizedDocs) ...d.labels,
      ];
      var serverLabels = <SafeLabel>[];
      var labelsAuthoritative = false;
      var prefsAuthoritative = false;
      var labelSyncFailed = false;
      if (safeKey != null) {
        try {
          final fetchedLabels = await labelRowsFuture!;
          if (fetchedLabels.error != null) throw fetchedLabels.error!;
          final rows = fetchedLabels.value as List<Map<String, dynamic>>;
          final applied = _applySafeLabelRows(rows, safeKey);
          serverLabels = applied.labels;
          if (syncGeneration != _metadataGeneration ||
              _metadataOutboxDesired != null) {
            labelSyncFailed = true;
          } else if (applied.undecryptable > 0) {
            labelSyncFailed = true;
          } else {
            labelsAuthoritative = true;
            for (final label in mergeSafeLabels(
              documentLabels: documentLabels,
            )) {
              if (_safeLabelIdsByKey.containsKey(label.key)) continue;
              if (await _ensureSafeLabelEntity(label)) {
                serverLabels = [...serverLabels, label];
              } else {
                labelSyncFailed = true;
                break;
              }
            }
            for (final key in _safeLabelAliasIdsByKey.keys.toList()) {
              final aliases = _safeLabelAliasIdsByKey[key] ?? const [];
              var allDeleted = true;
              for (final aliasId in aliases) {
                try {
                  await _withSessionRefresh(
                    () => auth.api.deleteSafeLabel(aliasId),
                  );
                } on ApiException catch (e) {
                  if (e.statusCode != 404) allDeleted = false;
                } catch (_) {
                  allDeleted = false;
                }
              }
              if (allDeleted) {
                _safeLabelAliasIdsByKey.remove(key);
              } else {
                labelSyncFailed = true;
              }
            }
          }
          final fetchedPrefs = await prefsFuture!;
          if (fetchedPrefs.error != null) throw fetchedPrefs.error!;
          final prefs = fetchedPrefs.value as Map<String, dynamic>?;
          final encryptedPrefs = prefs?['encryptedMetadata']?.toString();
          if (encryptedPrefs == null || encryptedPrefs.isEmpty) {
            // Server positively has no preferences blob yet.
            prefsAuthoritative = true;
            _convertedCategoryFilters.clear();
          } else {
            final decoded = jsonDecode(
              RustCryptoBridge.instance.decryptStringAuto(
                encryptedPrefs,
                safeKey,
              ),
            );
            if (decoded is Map) {
              prefsAuthoritative = true;
              final order = decoded['labelOrder'];
              if (order is List) {
                _labelOrder = [for (final e in order) e.toString()];
              }
              final converted = decoded['convertedCategories'];
              _convertedCategoryFilters
                ..clear()
                ..addAll(
                  converted is List
                      ? converted
                            .map(
                              (e) => SafeStorageFilter.values
                                  .where((f) => f.name == e.toString())
                                  .firstOrNull,
                            )
                            .whereType<SafeStorageFilter>()
                      : const <SafeStorageFilter>[],
                );
            }
          }
        } catch (e) {
          debugPrint('Vault+ label sync failed: $e');
          labelSyncFailed = true;
        }
      }
      var labels = mergeSafeLabels(
        serverLabels: serverLabels,
        documentLabels: documentLabels,
        knownLabels: labelsAuthoritative ? const [] : state.labels,
        order: _labelOrder,
      );
      var migratedDocs = normalizedDocs;
      // Convert built-in category labels present on documents into
      // real user labels, once. Only on a verified unlocked sync:
      // every document decrypted, label entities and the encrypted
      // preferences blob (migration marker) read successfully.
      // Offline/locked/error syncs never migrate or delete.
      if (safeKey != null &&
          state.isUnlocked &&
          syncGeneration == _metadataGeneration &&
          _metadataOutboxDesired == null &&
          undecryptable == 0 &&
          labelsAuthoritative &&
          prefsAuthoritative &&
          !labelSyncFailed) {
        final migration = migrateSafeCategoryLabels(
          documents: normalizedDocs,
          existingLabels: labels,
          alreadyConverted: _convertedCategoryFilters,
          vietnamese: await _vietnameseLabels(),
        );
        if (migration.hasChanges) {
          var migrationOk = true;
          for (final label in migration.newLabels) {
            if (!await _ensureSafeLabelEntity(label)) {
              migrationOk = false;
              break;
            }
          }
          final failedDocIds = <String>{};
          if (migrationOk) {
            final changedDocs = [
              for (final doc in migration.documents)
                if (migration.changedDocumentIds.contains(doc.id)) doc,
            ];
            final results = await Future.wait([
              for (final doc in changedDocs) _syncSafeDocumentMetadata(doc),
            ]);
            for (var i = 0; i < changedDocs.length; i++) {
              if (!results[i]) {
                migrationOk = false;
                failedDocIds.add(changedDocs[i].id);
              }
            }
          }
          // Keep successful assignments; revert failed documents to
          // their pre-migration labels. Marker is only persisted
          // when everything succeeded, so a partial failure retries
          // idempotently on the next sync instead of losing labels.
          final originalById = {for (final d in normalizedDocs) d.id: d};
          migratedDocs = [
            for (final d in migration.documents)
              if (failedDocIds.contains(d.id)) originalById[d.id]! else d,
          ];
          for (final label in migration.newLabels) {
            if (!_labelOrder.any((n) => n.trim().toLowerCase() == label.key)) {
              _labelOrder = [..._labelOrder, label.name];
            }
          }
          labels = mergeSafeLabels(
            knownLabels: migration.labels,
            order: _labelOrder,
          );
          if (migrationOk) {
            _convertedCategoryFilters.addAll(migration.convertedCategories);
            if (!await _saveLabelOrder()) {
              // Assignments/labels exist; only the marker failed.
              // Next sync re-runs idempotently and retries it.
              _convertedCategoryFilters.removeAll(
                migration.convertedCategories,
              );
              labelSyncFailed = true;
            }
          } else {
            labelSyncFailed = true;
          }
        }
      }
      final canonicalLabelByKey = {for (final l in labels) l.key: l};
      await _loadOfflineMarks();
      final labelledDocs = <SafeDocumentItem>[
        for (final d in migratedDocs)
          d.copyWith(
            labels: [for (final l in d.labels) canonicalLabelByKey[l.key] ?? l],
            isOfflineReady: isOfflineMarked(d.id),
          ),
      ];
      final selectedLabel = state.selectedLabel;
      final canonicalSelectedLabel = selectedLabel == null
          ? null
          : canonicalLabelByKey[selectedLabel.trim().toLowerCase()]?.name;
      // Preserve the selected folder; canonicalize its casing, and
      // clear it only when an authoritative sync proves it is gone.
      final selected = state.selectedFolder;
      final canonicalSelected = selected == null
          ? null
          : canonicalByKey[safeFolderNameKey(selected)];
      if (syncGeneration != _metadataGeneration ||
          _metadataOutboxDesired != null) {
        state = state.copyWith(
          isConfigured: true,
          configStatusKnown: true,
          isCheckingConfig: false,
          pendingMetadataSync: _metadataOutboxDesired != null,
          metadataConflict: _metadataOutboxConflict,
        );
        _scheduleMetadataFlush();
        return false;
      }
      if (undecryptable == 0 && !folderSyncFailed && !labelSyncFailed) {
        _safeMetadataBase = SafeMetadataSnapshot(
          documents: labelledDocs,
          folders: folders,
          labels: labels,
          labelOrder: [..._labelOrder],
          convertedCategories: {..._convertedCategoryFilters},
          folderIdsByKey: {..._safeFolderIdsByKey},
          labelIdsByKey: {..._safeLabelIdsByKey},
        );
      }
      state = state.copyWith(
        isConfigured: true,
        configStatusKnown: true,
        isCheckingConfig: false,
        documents: labelledDocs,
        folders: folders,
        labels: labels,
        convertedCategoryFilters: {..._convertedCategoryFilters},
        selectedLabel: canonicalSelectedLabel ?? selectedLabel,
        clearLabel:
            labelsAuthoritative &&
            selectedLabel != null &&
            canonicalSelectedLabel == null,
        selectedFolder: canonicalSelected ?? selected,
        clearFolder:
            foldersAuthoritative &&
            selected != null &&
            canonicalSelected == null,
        lastError: folderSyncFailed
            ? 'safe_folder_sync_failed'
            : (labelSyncFailed ? 'safe_label_sync_failed' : null),
        clearError: !folderSyncFailed && !labelSyncFailed,
      );
      if (undecryptable == 0) {
        unawaited(_pruneDocumentCache(labelledDocs));
      }
      if (undecryptable == 0 && !folderSyncFailed && !labelSyncFailed) {
        unawaited(_persistMetadataCache());
      }
      debugPrint(
        'Vault+ sync timing: items=${docs.length} '
        'totalMs=${syncWatch.elapsedMilliseconds}',
      );
      return !folderSyncFailed && !labelSyncFailed;
    } catch (e) {
      // Unknown stays unknown: keep configStatusKnown/isConfigured
      // as they were so the UI retries instead of offering setup.
      debugPrint('Vault+ config check failed: $e');
      state = state.copyWith(isCheckingConfig: false, lastError: e.toString());
      return false;
    }
  }

  /// Encrypts metadata + binary payload as OVSF v1 and uploads to `/api/openvault/safe/items/:id/blob`.
  /// Each document gets its own random file key (legacy format),
  /// stored only inside the SafeKey-encrypted metadata.
  Future<SafeDocumentItem?> uploadEncryptedDocumentRemote({
    required String title,
    required String mimeType,
    required Uint8List plainBytes,
    String category = 'other',
    String? folderId,
    bool folderIdSet = false,
    bool isQuickNote = false,
    String? noteContent,
    List<SafeLabel> labels = const [],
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
        folderId: folderIdSet ? folderId : (folderId ?? state.selectedFolder),
        isQuickNote: isQuickNote,
        noteContent: noteContent,
        category: category,
        labels: labels,
      );
      return state.documents.first;
    }
    // A document landing in a folder needs the folder entity to
    // exist server-side, or emptying the folder later would delete
    // it. Fail closed before uploading anything.
    final targetFolder = folderIdSet
        ? folderId
        : (folderId ?? state.selectedFolder);
    if (targetFolder != null &&
        targetFolder.trim().isNotEmpty &&
        !await _ensureSafeFolderEntity(
          _canonicalFolderName(targetFolder) ?? targetFolder.trim(),
        )) {
      return null;
    }
    String? createdDocId;
    try {
      final fileKeyB64 = _newFileKeyB64();
      final metaJson = _safeMetadataJson(
        title: title,
        mimeType: mimeType,
        byteLength: plainBytes.length,
        category: category,
        fileKeyB64: fileKeyB64,
        folderId: targetFolder,
        isQuickNote: isQuickNote,
        noteContent: noteContent,
        sha256Hex: crypto.sha256.convert(plainBytes).toString(),
        labels: labels,
      );
      final encMeta = RustCryptoBridge.instance.encryptString(
        metaJson,
        safeKey,
      );
      final clientDocId = _newSafeFolderId();
      Map<String, dynamic> created;
      try {
        created = await auth.api.createSafeItem(
          id: clientDocId,
          category: category,
          encryptedMetadata: encMeta,
        );
      } catch (_) {
        // Same client id + same encrypted metadata: the server
        // returns the existing item instead of a duplicate when the
        // first response was lost after it committed.
        created = await auth.api.createSafeItem(
          id: clientDocId,
          category: category,
          encryptedMetadata: encMeta,
        );
      }
      final docId = created['id']?.toString() ?? '';
      if (docId.isEmpty) {
        throw StateError('Server did not return Safe item id');
      }
      createdDocId = docId;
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
      final doc = SafeDocumentItem(
        id: docId,
        title: title,
        mimeType: mimeType,
        byteLength: plainBytes.length,
        createdAt: DateTime.now().toIso8601String().split('T').first,
        folderId: targetFolder,
        isQuickNote: isQuickNote,
        noteContent: noteContent,
        digestHex: crypto.sha256.convert(plainBytes).toString(),
        category: category,
        fileName: title,
        fileKeyB64: fileKeyB64,
        labels: labels,
      );
      state = state.copyWith(documents: [doc, ...state.documents]);
      await _noteSafeDocumentServerState(doc, present: true);
      unawaited(_persistMetadataCache());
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

  /// Blob key for [doc]: its per-file key from encrypted metadata,
  /// falling back to the Safe-key-derived key only for documents
  /// created by the earlier Flutter build that used that scheme.
  String _blobKeyB64(SafeDocumentItem? doc, String safeKey) {
    final fileKey = doc?.fileKeyB64;
    if (fileKey != null && fileKey.isNotEmpty) return fileKey;
    final keyBytes = base64Decode(safeKey);
    return base64Encode(keyBytes.sublist(0, 32));
  }

  /// Opens a Vault+ document from RAM, encrypted viewed/pinned cache,
  /// or the server. Server ciphertext is persisted only after it has
  /// decrypted successfully, so a corrupt download cannot poison the
  /// cache. Cached documents open offline after Vault+ unlock.
  Future<Uint8List?> downloadEncryptedDocumentRemote(String docId) async {
    final safeKey = _safeKeyB64;
    if (safeKey == null) {
      state = state.copyWith(lastError: 'safe_locked');
      return null;
    }
    final ramHit = _ramDocGet(docId);
    if (ramHit != null) return ramHit;
    final auth = ref.read(authStateProvider.notifier);
    final doc = _docById(docId);
    final version = _documentCacheVersion(doc, 'blob');

    Future<Uint8List> decrypt(Uint8List ovsfBytes) async {
      final dec = await RustCryptoBridge.instance.callAsync(
        'decrypt_safe_file_binary',
        {
          'envelopeB64': base64Encode(ovsfBytes),
          'fileKeyB64': _blobKeyB64(doc, safeKey),
          'itemId': docId,
          'kind': 'blob',
        },
      );
      return base64Decode(dec['plaintextB64'].toString());
    }

    try {
      await _loadOfflineMarks();
      final cached = await _readOfflineCiphertext(
        docId,
        kind: 'blob',
        expectedPlainSize: doc?.byteLength ?? 0,
        version: version,
      );
      if (cached != null) {
        try {
          final plain = await decrypt(cached);
          _ramDocPut(docId, plain);
          return plain;
        } catch (_) {
          await _evictOfflineEntry(docId, kind: 'blob');
        }
      }
      if (_failIfRemoteSessionExpired() || !auth.isRemoteAuthenticated) {
        return null;
      }
      final ovsfBytes = await auth.api.downloadSafeItemBlob(docId);
      final plain = await decrypt(ovsfBytes);
      await _writeOfflineCiphertext(
        docId,
        ovsfBytes,
        kind: 'blob',
        plainSize: doc?.byteLength ?? plain.length,
        version: version,
      );
      _ramDocPut(docId, plain);
      return plain;
    } catch (e) {
      state = state.copyWith(lastError: e.toString());
      return null;
    }
  }

  /// Preloads ciphertext for adjacent pinned documents only;
  /// merely neighbouring a viewed document does not cache it.
  Future<void> preloadOfflineDocuments(List<String> docIds) async {
    await _loadOfflineMarks();
    for (final id in docIds) {
      if (!isOfflineMarked(id) || _docRamCache.containsKey(id)) continue;
      await downloadEncryptedDocumentRemote(id);
    }
  }

  /// Decrypted thumbnail JPEG for [doc], RAM-cached until lock.
  /// Returns null when the document has no thumbnail or it cannot
  /// be fetched/decrypted — the card then shows its type icon.
  Future<Uint8List?> downloadSafeThumbnail(SafeDocumentItem doc) {
    final cached = _thumbCache[doc.id];
    if (cached != null) return Future.value(cached);
    if (!doc.hasThumbnail ||
        doc.thumbKeyB64 == null ||
        doc.thumbKeyB64!.isEmpty ||
        _safeKeyB64 == null) {
      return Future.value(null);
    }
    // Dedupe: folder preview + grid card for the same document
    // used to download/decrypt it twice.
    final inFlight = _thumbInFlight[doc.id];
    if (inFlight != null) return inFlight;
    final load = _loadSafeThumbnail(doc);
    _thumbInFlight[doc.id] = load;
    load.whenComplete(() => _thumbInFlight.remove(doc.id)).ignore();
    return load;
  }

  Future<Uint8List?> _loadSafeThumbnail(SafeDocumentItem doc) async {
    // At most 4 thumbnail download+decrypt jobs at once; the rest
    // queue in RAM and their cards keep the type-icon placeholder,
    // so the grid is usable immediately after unlock instead of
    // competing with ~29 simultaneous jobs.
    if (_thumbActive >= 4) {
      final waiter = Completer<void>();
      _thumbWaiters.add(waiter);
      await waiter.future;
    }
    _thumbActive++;
    try {
      if (_safeKeyB64 == null) return null;
      final auth = ref.read(authStateProvider.notifier);
      await _loadOfflineMarks();
      final version = _documentCacheVersion(doc, 'thumb');
      Future<Uint8List> decrypt(Uint8List ovsfBytes) async {
        final dec = await RustCryptoBridge.instance.callAsync(
          'decrypt_safe_file_binary',
          {
            'envelopeB64': base64Encode(ovsfBytes),
            'fileKeyB64': doc.thumbKeyB64!,
            'itemId': doc.id,
            'kind': 'thumb',
          },
        );
        return base64Decode(dec['plaintextB64'].toString());
      }

      Uint8List? bytes;
      final cached = await _readOfflineCiphertext(
        doc.id,
        kind: 'thumb',
        version: version,
      );
      if (cached != null) {
        try {
          bytes = await decrypt(cached);
        } catch (_) {
          await _evictOfflineEntry(doc.id, kind: 'thumb');
        }
      }
      if (bytes == null) {
        if (!auth.isRemoteAuthenticated) return null;
        final ovsfBytes = await auth.api.downloadSafeItemThumbnail(doc.id);
        bytes = await decrypt(ovsfBytes);
        await _writeOfflineCiphertext(
          doc.id,
          ovsfBytes,
          kind: 'thumb',
          version: version,
        );
      }
      if (_safeKeyB64 == null) return null;
      _thumbCache[doc.id] = bytes;
      return bytes;
    } catch (_) {
      return null;
    } finally {
      _thumbActive--;
      if (_thumbWaiters.isNotEmpty) {
        _thumbWaiters.removeAt(0).complete();
      }
    }
  }

  Future<bool> toggleFavoriteDocument(String id) async {
    final doc = _docById(id);
    if (doc == null) return false;
    final before = _captureMetadataSnapshot();
    _replaceLocalDoc(doc.copyWith(isFavorite: !doc.isFavorite));
    return _queueMetadataMutation(before);
  }

  /// Group 15 note/folder metadata sync.
  ///
  /// Uses `PUT /api/openvault/safe/items/:id` for the encrypted
  /// metadata (title/folder/note/category/favorite), preserving the
  /// blob, thumbnail and per-file key. When the body itself changed
  /// (quick-note edit), the blob is re-encrypted under the same
  /// per-file key and re-uploaded to the same item first. Title,
  /// folder and note body never leave the device in plaintext.
  /// Returns false and sets [VaultPlusState.lastError] on any
  /// failure; callers revert their optimistic local change, so a
  /// failed sync is never reported as success. Local-only accounts
  /// (no remote session) keep the local edit as source of truth.
  Future<bool> _syncSafeDocumentMetadata(
    SafeDocumentItem updated, {
    Uint8List? plainBytes,
  }) async {
    if (_failIfRemoteSessionExpired()) return false;
    final auth = ref.read(authStateProvider.notifier);
    if (!auth.isRemoteAuthenticated) return true;
    final safeKey = _safeKeyB64;
    if (safeKey == null) {
      state = state.copyWith(lastError: 'safe_locked');
      return false;
    }
    try {
      final fileKeyB64 = _blobKeyB64(updated, safeKey);
      if (plainBytes != null) {
        final encBlob = await RustCryptoBridge.instance.callAsync(
          'encrypt_safe_file_binary',
          {
            'plaintextB64': base64Encode(plainBytes),
            'fileKeyB64': fileKeyB64,
            'itemId': updated.id,
            'kind': 'blob',
          },
        );
        final envelope = base64Decode(encBlob['envelopeB64'].toString());
        await auth.api.uploadSafeItemBlob(updated.id, envelope);
        await _writeOfflineCiphertext(
          updated.id,
          envelope,
          kind: 'blob',
          plainSize: plainBytes.length,
          version: _documentCacheVersion(
            updated.copyWith(byteLength: plainBytes.length),
            'blob',
          ),
        );
      }
      final metaJson = _safeMetadataJson(
        title: updated.title,
        mimeType: updated.mimeType,
        byteLength: plainBytes?.length ?? updated.byteLength,
        category: updated.category,
        fileKeyB64: fileKeyB64,
        folderId: updated.folderId,
        isQuickNote: updated.isQuickNote,
        noteContent: updated.noteContent,
        fileName: updated.fileName,
        thumbKeyB64: updated.thumbKeyB64,
        notes: updated.notes,
        expiresAt: updated.expiresAt,
        labels: updated.labels,
      );
      final encMeta = RustCryptoBridge.instance.encryptString(
        metaJson,
        safeKey,
      );
      await auth.api.updateSafeItem(
        id: updated.id,
        category: updated.category,
        encryptedMetadata: encMeta,
        favorite: updated.isFavorite,
      );
      // Adopt the synced shape locally (same id, preserved keys).
      _replaceLocalDoc(updated.copyWith(fileKeyB64: fileKeyB64));
      state = state.copyWith(clearError: true);
      return true;
    } catch (e) {
      state = state.copyWith(lastError: 'safe_sync_failed: $e');
      return false;
    }
  }

  SafeDocumentItem? _docById(String id) {
    for (final d in state.documents) {
      if (d.id == id) return d;
    }
    return null;
  }

  void _replaceLocalDoc(SafeDocumentItem doc) {
    state = state.copyWith(
      documents: [
        for (final d in state.documents)
          if (d.id == doc.id) doc else d,
      ],
    );
  }

  Future<bool> renameDocument(String id, String newTitle) async {
    final clean = newTitle.trim();
    final doc = _docById(id);
    if (clean.isEmpty || doc == null) return false;
    if (clean == doc.title) return true;
    final before = _captureMetadataSnapshot();
    _replaceLocalDoc(doc.copyWith(title: clean));
    return _queueMetadataMutation(before);
  }

  Future<bool> moveDocumentToFolder(String id, String? folderId) async {
    final doc = _docById(id);
    if (doc == null) return false;
    final target = folderId == null || folderId.trim().isEmpty
        ? null
        : (_canonicalFolderName(folderId) ?? folderId.trim());
    if (doc.folderId == target) return true;
    final before = _captureMetadataSnapshot();
    if (target != null) {
      _knownFolders.add(target);
      _safeFolderIdsByKey.putIfAbsent(
        safeFolderNameKey(target),
        _newSafeFolderId,
      );
      if (_canonicalFolderName(target) == null) {
        state = state.copyWith(
          folders: mergeSafeFolderNames(
            serverNames: state.folders,
            knownNames: [target],
          ),
        );
      }
    }
    // Source folder entity is preserved by the snapshot: emptying a
    // folder never deletes it unless the user deletes it explicitly.
    _replaceLocalDoc(
      target == null
          ? doc.copyWith(clearFolder: true)
          : doc.copyWith(folderId: target),
    );
    return _queueMetadataMutation(before);
  }

  /// Quick-note edit: new body is synced as encrypted metadata +
  /// encrypted blob (see [_syncSafeDocumentMetadata]). On failure the
  /// previous body is restored locally and lastError is set.

  Future<bool> updateDocumentNote(String id, String noteContent) async {
    final doc = _docById(id);
    if (doc == null) return false;
    final before = _captureMetadataSnapshot();
    _replaceLocalDoc(
      doc.copyWith(
        noteContent: noteContent,
        byteLength: doc.isQuickNote
            ? utf8.encode(noteContent).length
            : doc.byteLength,
      ),
    );
    return _queueMetadataMutation(before);
  }

  Future<bool> _setCachedDocumentPinned(String id, bool pinned) async {
    try {
      final hash = _offlineHash(id);
      final dir = await _offlineCacheDir();
      final index = await _loadOfflineIndex();
      var hasBlob = false;
      for (final entry in index.entries) {
        if (!entry.key.startsWith('$hash.')) continue;
        if (entry.key == '$hash.blob') hasBlob = true;
        if (entry.value is Map) {
          (entry.value as Map)['pinned'] = pinned;
        }
      }
      if (!pinned) await _enforceDocumentCacheCap(index, dir);
      await _saveOfflineIndex(index);
      await refreshDocumentCacheUsage();
      return hasBlob;
    } catch (_) {
      return false;
    }
  }

  /// Marks/unmarks a document for offline use. Marking pins the
  /// encrypted viewed cache (downloading it first if needed).
  /// Unmarking only removes the pin: the ciphertext becomes ordinary
  /// temporary viewed cache and may later be LRU-evicted or cleaned.
  /// The offline badge therefore means pinned, not merely cached.
  Future<bool> toggleOfflineDocument(String id) async {
    await _loadOfflineMarks();
    final hash = _offlineHash(id);
    if (_offlineMarkedHashes.contains(hash)) {
      _offlineMarkedHashes.remove(hash);
      await _saveOfflineMarks();
      await _setCachedDocumentPinned(id, false);
      state = state.copyWith(
        documents: [
          for (final d in state.documents)
            d.id == id ? d.copyWith(isOfflineReady: false) : d,
        ],
      );
      return true;
    }
    _offlineMarkedHashes.add(hash);
    await _saveOfflineMarks();
    state = state.copyWith(
      documents: [
        for (final d in state.documents)
          d.id == id ? d.copyWith(isOfflineReady: true) : d,
      ],
    );
    // Pin an existing viewed copy without network; otherwise fetch
    // and persist the ciphertext now (also warms the RAM cache).
    final alreadyCached = await _setCachedDocumentPinned(id, true);
    if (alreadyCached) return true;
    final ram = _docRamCache.remove(id);
    if (ram != null) {
      _docRamCacheBytes -= ram.length;
      ram.fillRange(0, ram.length, 0);
    }
    final bytes = await downloadEncryptedDocumentRemote(id);
    if (bytes == null) {
      // Could not obtain the offline copy: revert the mark instead
      // of showing a badge that would fail offline.
      _offlineMarkedHashes.remove(hash);
      await _saveOfflineMarks();
      await _setCachedDocumentPinned(id, false);
      state = state.copyWith(
        documents: [
          for (final d in state.documents)
            d.id == id ? d.copyWith(isOfflineReady: false) : d,
        ],
      );
      return false;
    }
    return true;
  }

  /// Creates a Vault+ folder. Remote accounts create the encrypted
  /// server entity first and only show the folder once the server
  /// confirms it, so an offline/auth failure never fakes a persisted
  /// folder (returns null, lastError set). Local/offline-sandbox
  /// accounts keep the session-only folder as before. Creating a
  /// name that already exists returns the existing folder.

  Future<String?> createFolder(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return null;
    final existing = _canonicalFolderName(clean);
    if (existing != null) return existing;
    final before = _captureMetadataSnapshot();
    _safeFolderIdsByKey[safeFolderNameKey(clean)] = _newSafeFolderId();
    _knownFolders.add(clean);
    state = state.copyWith(
      folders: mergeSafeFolderNames(
        serverNames: state.folders,
        knownNames: [clean],
      ),
      clearError: true,
    );
    if (!await _queueMetadataMutation(before)) return null;
    return clean;
  }

  /// Renames a folder: the encrypted server entity first (fail
  /// closed, no local change on error), then every contained
  /// document's encrypted metadata. Partial document failure keeps
  /// already-synced documents on the new name, reverts the rest,
  /// lists both names and sets lastError; the old name is backfilled
  /// as an entity on the next sync from the remaining documents.

  Future<bool> renameFolder(String oldName, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return false;
    if (clean == oldName) return true;
    final duplicate = state.folders.any(
      (f) =>
          safeFolderNameKey(f) != safeFolderNameKey(oldName) &&
          safeFolderNameKey(f) == safeFolderNameKey(clean),
    );
    if (duplicate) {
      state = state.copyWith(lastError: 'safe_folder_duplicate');
      return false;
    }
    final before = _captureMetadataSnapshot();
    final oldKey = safeFolderNameKey(oldName);
    final id = _safeFolderIdsByKey.remove(oldKey) ?? _newSafeFolderId();
    _safeFolderIdsByKey[safeFolderNameKey(clean)] = id;
    final aliases = _safeFolderAliasIdsByKey.remove(oldKey);
    if (aliases != null) {
      _safeFolderAliasIdsByKey[safeFolderNameKey(clean)] = aliases;
    }
    _knownFolders
      ..remove(oldName)
      ..add(clean);
    state = state.copyWith(
      folders: mergeSafeFolderNames(
        serverNames: [
          for (final f in state.folders)
            if (f == oldName) clean else f,
          if (!state.folders.contains(oldName)) clean,
        ],
      ),
      documents: [
        for (final d in state.documents)
          d.folderId == oldName ? d.copyWith(folderId: clean) : d,
      ],
      selectedFolder: state.selectedFolder == oldName
          ? clean
          : state.selectedFolder,
      clearError: true,
    );
    return _queueMetadataMutation(before);
  }

  /// Deletes a folder. Contained documents are NOT deleted: they
  /// become unfiled (root), per the existing UI copy, and each moved
  /// document's encrypted metadata is synced first. Only then is the
  /// server folder entity deleted. Partial failure restores the
  /// folder locally (and the selection) and sets lastError, so the
  /// user can retry; documents already unfiled stay unfiled.

  Future<bool> deleteFolder(String name) async {
    final key = safeFolderNameKey(name);
    final wasSelected = state.selectedFolder == name;
    final before = _captureMetadataSnapshot();
    _safeFolderIdsByKey.remove(key);
    _safeFolderAliasIdsByKey.remove(key);
    _knownFolders.remove(name);
    state = state.copyWith(
      folders: state.folders.where((f) => f != name).toList(growable: false),
      documents: [
        for (final d in state.documents)
          d.folderId == name ? d.copyWith(clearFolder: true) : d,
      ],
      clearFolder: wasSelected,
      clearError: true,
    );
    return _queueMetadataMutation(before);
  }

  void deleteDocument(String id) {
    final removedDoc = _docById(id);
    if (removedDoc != null) {
      unawaited(_noteSafeDocumentServerState(removedDoc, present: false));
    }
    unawaited(() async {
      await _loadOfflineMarks();
      _offlineMarkedHashes.remove(_offlineHash(id));
      await _saveOfflineMarks();
      await _evictOfflineEntry(id);
    }());
    final ram = _docRamCache.remove(id);
    if (ram != null) {
      _docRamCacheBytes -= ram.length;
      ram.fillRange(0, ram.length, 0);
    }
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
    // Deleting a folder's last document must not delete the folder:
    // make sure its server entity exists first (fail closed).
    final doc = _docById(id);
    final folder = doc?.folderId;
    if (folder != null &&
        state.documents.where((d) => d.folderId == folder).length <= 1 &&
        !await _ensureSafeFolderEntity(folder)) {
      return false;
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
