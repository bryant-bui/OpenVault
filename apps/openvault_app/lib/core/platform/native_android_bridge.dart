import 'dart:convert';

import 'package:flutter/services.dart';

/// Pure export naming/MIME/kind logic for Vault+ save-copy, Share
/// and Print, shared by the viewer and unit tests. The effective
/// MIME comes from magic bytes first, so a mislabelled upload still
/// reaches the receiving app/printer with a type it can open.
abstract final class VaultPlusExport {
  static const Map<String, String> _extensionByMime = {
    'application/pdf': 'pdf',
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
    'image/gif': 'gif',
    'image/heic': 'heic',
    'image/heif': 'heic',
    'application/json': 'json',
    'text/plain': 'txt',
  };

  static String? extensionForMime(String mimeType) =>
      _extensionByMime[mimeType.trim().toLowerCase()];

  /// Print is only offered for kinds the native adapter renders;
  /// unsupported documents can still be shared/saved as-is.
  static bool isPrintableKind(String kind) =>
      kind == 'pdf' || kind == 'image' || kind == 'text';

  static bool _startsWith(Uint8List bytes, List<int> magic, [int at = 0]) {
    if (bytes.length < at + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[at + i] != magic[i]) return false;
    }
    return true;
  }

  static String _ascii(Uint8List bytes, int start, int end) =>
      String.fromCharCodes(bytes.sublist(start, end));

  /// Magic-byte MIME, falling back to the declared type (quick
  /// notes are always text/plain) and finally octet-stream.
  static String effectiveMimeType({
    required Uint8List bytes,
    required String declaredMimeType,
    bool isQuickNote = false,
  }) {
    if (isQuickNote) return 'text/plain';
    if (_startsWith(bytes, const [0x25, 0x50, 0x44, 0x46])) {
      return 'application/pdf'; // %PDF
    }
    if (_startsWith(bytes, const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (_startsWith(bytes, const [0x89, 0x50, 0x4E, 0x47])) {
      return 'image/png';
    }
    if (_startsWith(bytes, const [0x47, 0x49, 0x46, 0x38])) {
      return 'image/gif'; // GIF8
    }
    if (bytes.length >= 12 &&
        _ascii(bytes, 0, 4) == 'RIFF' &&
        _ascii(bytes, 8, 12) == 'WEBP') {
      return 'image/webp';
    }
    if (bytes.length >= 12 && _ascii(bytes, 4, 8) == 'ftyp') {
      const heicBrands = {'heic', 'heix', 'hevc', 'mif1', 'msf1', 'heim'};
      if (heicBrands.contains(_ascii(bytes, 8, 12))) return 'image/heic';
    }
    final declared = declaredMimeType.trim().toLowerCase();
    final valid = RegExp(
      r'^[a-z0-9][a-z0-9!#$&^_.+-]*/[a-z0-9][a-z0-9!#$&^_.+-]*$',
    ).hasMatch(declared);
    return valid ? declared : 'application/octet-stream';
  }

  /// Safe display/save name: path separators and control characters
  /// stripped, length capped, and the extension made to match the
  /// effective MIME (added when missing, corrected when it names a
  /// different known type, e.g. a PNG uploaded as .jpg).
  static String exportFileName({
    required String? fileName,
    required String title,
    required String mimeType,
  }) {
    final raw = (fileName ?? '').trim().isNotEmpty
        ? fileName!.trim()
        : title.trim();
    var safe = raw
        .replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001F\u007F]'), '_')
        .trim()
        .replaceFirst(RegExp(r'^[. _]+'), '');
    if (safe.isEmpty) safe = 'document';
    final ext = extensionForMime(mimeType);
    if (ext != null) {
      final dot = safe.lastIndexOf('.');
      final currentExt = dot > 0 ? safe.substring(dot + 1).toLowerCase() : '';
      final matches =
          currentExt == ext ||
          (ext == 'jpg' && currentExt == 'jpeg') ||
          (ext == 'heic' && currentExt == 'heif');
      if (!matches) {
        final base = dot > 0 ? safe.substring(0, dot) : safe;
        safe = '${base.isEmpty ? 'document' : base}.$ext';
      }
    }
    if (safe.length > 120) {
      final dot = safe.lastIndexOf('.');
      final suffix = dot > 0 && safe.length - dot <= 10
          ? safe.substring(dot)
          : '';
      safe = safe.substring(0, 120 - suffix.length).trimRight() + suffix;
      if (safe.isEmpty || safe.startsWith('.')) {
        safe = ext == null ? 'document' : 'document.$ext';
      }
    }
    return safe;
  }
}

/// Safe MethodChannel wrapper to Android native bridges (Autofill, Passkeys,
/// Clipboard EXTRA_IS_SENSITIVE + auto-clear, FLAG_SECURE, and 3 launcher aliases).
abstract final class NativeAndroidBridge {
  static const MethodChannel _channel = MethodChannel(
    'io.openvault.app/native',
  );

  /// Registers the native -> Dart direction on the same channel:
  /// Credential Manager activities ask Dart to persist a passkey /
  /// password / counter through the vault repository before they
  /// return a credential, and MainActivity forwards deep-link routes
  /// (autofill auth/picker/save/phishing) via `openRoute`.
  static void registerNativeRequestHandler(
    Future<dynamic> Function(String method, Map<String, dynamic> args) handler,
  ) {
    _channel.setMethodCallHandler((call) async {
      final raw = call.arguments;
      final args = raw is Map
          ? raw.map((k, v) => MapEntry(k.toString(), v))
          : <String, dynamic>{};
      return handler(call.method, args);
    });
  }

  /// Route MainActivity was launched with (autofill/passkey intent
  /// extra) before Dart was ready, consumed once at startup.
  static Future<String?> consumePendingRoute() async {
    try {
      return await _channel.invokeMethod<String>('consumePendingRoute');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Fingerprint-only prompt (BIOMETRIC_STRONG on Android): face
  /// unlock can never satisfy it, and there is no PIN fallback in
  /// the prompt. Fails closed (false) on cancel/error/no strong
  /// biometric enrolled. Non-Android returns false.
  static Future<bool> authenticateFingerprint(String title) async {
    try {
      return await _channel.invokeMethod<bool>('authenticateFingerprint', {
            'title': title,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Deletes the native CryptoObject gate key after a successful
  /// master-password unlock, so a key invalidated by enrolling a
  /// new fingerprint can be recreated on the next biometric tap.
  static Future<void> resetBiometricCryptoGate() async {
    try {
      await _channel.invokeMethod<void>('resetBiometricCryptoGate');
    } catch (_) {}
  }

  /// Direct Share of a decrypted Vault+ document. Native holds the
  /// bytes only in RAM behind a one-time token ContentProvider;
  /// nothing is written to disk. Returns an error code or null.
  static Future<String?> shareDocument({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    try {
      return await _channel.invokeMethod<String>('shareDocument', {
        'bytes': bytes,
        'fileName': fileName,
        'mimeType': mimeType,
      });
    } on MissingPluginException {
      return 'share_unsupported';
    } on PlatformException catch (e) {
      return e.code;
    } catch (_) {
      return 'share_failed';
    }
  }

  /// Print via Android PrintManager. [kind] is pdf/image/text.
  /// [fileName] is accepted for symmetry but never forwarded to
  /// the spooler: the print job name stays generic. Returns an
  /// error code or null.
  static Future<String?> printDocument({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    required String kind,
  }) async {
    try {
      return await _channel.invokeMethod<String>('printDocument', {
        'bytes': bytes,
        'fileName': fileName,
        'mimeType': mimeType,
        'kind': kind,
      });
    } on MissingPluginException {
      return 'print_unsupported';
    } on PlatformException catch (e) {
      return e.code;
    } catch (_) {
      return 'print_failed';
    }
  }

  /// Zeroes any RAM-held share export. Called on Vault+ lock and
  /// sign-out so plaintext never outlives the unlocked session.
  static Future<void> clearDocumentExport() async {
    try {
      await _channel.invokeMethod<bool>('clearDocumentExport');
    } on MissingPluginException {
      // Non-Android / widget tests no-op cleanly.
    } catch (_) {}
  }

  static Future<void> setFlagSecure(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('setFlagSecure', {'enabled': enabled});
    } on MissingPluginException {
      // Non-Android / widget tests no-op cleanly.
    } catch (_) {}
  }

  /// Schedules (or cancels) the weekly Sunday 09:00 Watchtower scan
  /// reminder work. The background worker cannot decrypt the vault;
  /// it only marks the scan due, and the scan itself runs the next
  /// time Watchtower is opened while unlocked.
  static Future<void> setWatchtowerWeeklyScan(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('setWatchtowerWeeklyScan', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Non-Android / widget tests no-op cleanly.
    } catch (_) {}
  }

  /// Copies [value] as a sensitive clip. [seconds] <= 0 means the
  /// user disabled clipboard auto-clear: native must NOT schedule a
  /// clear (it previously coerced 0 up to 5s and cleared anyway).
  /// [notifyOnClear] posts a generic system notification (no label,
  /// no secret) when the scheduled clear fires, even if the app was
  /// killed meanwhile; needs POST_NOTIFICATIONS on Android 13+.
  /// Returns true when native handled the copy. Callers must only
  /// fall back to Flutter Clipboard.setData when this is false:
  /// a Dart pre-copy is not flagged EXTRA_IS_SENSITIVE and can land
  /// in OEM keyboard clipboard history before native re-copies it.
  static Future<bool> copySensitive({
    required String label,
    required String value,
    int seconds = 30,
    bool notifyOnClear = false,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('copySensitive', {
            'label': label,
            'value': value,
            'seconds': seconds,
            'notifyOnClear': notifyOnClear,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Immediate native wipe: clearPrimaryClip plus cancelling the
  /// pending alarm/notification. With [onlyIfValue], native skips
  /// the wipe when a readable newer clip replaced the secret; when
  /// the clip is unreadable (Android 10+ background read block) it
  /// clears anyway. Returns false when native is unavailable, so
  /// callers can fall back to Clipboard.setData('').
  static Future<bool> clearClipboardNow({String? onlyIfValue}) async {
    try {
      return await _channel.invokeMethod<bool>('clearClipboardNow', {
            'onlyIfValue': onlyIfValue,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Cancels any pending native clipboard-clear alarm (and its
  /// notification) without touching the current clip. Call after a
  /// manual clear / lock so the stale alarm cannot wipe whatever
  /// the user copies next.
  static Future<void> cancelClipboardClear() async {
    try {
      await _channel.invokeMethod<bool>('cancelClipboardClear');
    } on MissingPluginException {
      // No-op in tests / non-Android.
    } catch (_) {}
  }

  /// Whether system notifications are currently allowed for the app
  /// (Android 13+ runtime permission + channel/app toggle). True on
  /// older Android where no runtime permission exists, unless the
  /// user disabled notifications for the app.
  static Future<bool> areNotificationsEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('areNotificationsEnabled') ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Requests the Android 13+ POST_NOTIFICATIONS runtime permission
  /// and completes with the SYSTEM DIALOG's answer (native holds the
  /// result until onRequestPermissionsResult). Returns one of:
  /// 'granted' (notifications allowed), 'denied' (user said no, the
  /// dialog can be shown again), 'permanentlyDenied' (Android will
  /// not show the dialog again — guide to system Settings via
  /// [openNotificationSettings]), 'disabled' (permission held but
  /// notifications switched off for the app), or 'unavailable'
  /// (non-Android / handler missing). Pre-13 needs no request.
  static Future<String> requestNotificationPermission() async {
    try {
      return await _channel.invokeMethod<String>(
            'requestNotificationPermission',
          ) ??
          'unavailable';
    } on MissingPluginException {
      return 'unavailable';
    } catch (_) {
      return 'unavailable';
    }
  }

  /// Opens this app's system notification settings page, for when
  /// the runtime dialog can no longer be shown.
  static Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod<bool>('openNotificationSettings');
    } on MissingPluginException {
      // No-op in tests / non-Android.
    } catch (_) {}
  }

  /// Real device name for the signed-in devices list
  /// (e.g. "Samsung SM-F926B"), never a generic app label.
  static Future<String?> getDeviceName() async {
    try {
      return await _channel.invokeMethod<String>('getDeviceName');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Direct vibrator pulse. Flutter's HapticFeedback is only a
  /// touch-feedback hint and stays silent when the system touch
  /// feedback setting is off (common on Samsung), which made the
  /// haptics toggle look broken.
  static Future<void> vibrate(int milliseconds) async {
    try {
      await _channel.invokeMethod<bool>('vibrate', {
        'milliseconds': milliseconds,
      });
    } on MissingPluginException {
      // Non-Android / tests: caller falls back to HapticFeedback.
    } catch (_) {}
  }

  /// Switches the Android launcher alias (icon + label). Returns true
  /// only when the native side confirms the switch; false on failure
  /// so Settings does not pretend the icon changed. Missing plugin
  /// (unit/widget tests, non-Android) counts as success because there
  /// is no launcher to change there.
  static Future<bool> setAppIcon(String iconId) async {
    try {
      return await _channel.invokeMethod<bool>('setAppIcon', {
            'iconId': iconId,
          }) ??
          false;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isAutofillEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isAutofillEnabled') ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Tri-state: null = unknown on Android < 15, where the platform
  /// check is documented as unreliable. Do not render null as "off".
  static Future<bool?> isCredentialProviderEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isCredentialProviderEnabled');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Diagnostic status from native: sdkInt, autofillSupported,
  /// autofillEnabledForUser, isOwnAutofillServiceEnabled,
  /// credentialProviderSupported, isCredentialProviderEnabled (bool?),
  /// passkeyProviderImplemented (FIDO2 create/get for web origins),
  /// autofillSnapshotEntryCount
  /// (0 while locked / before the snapshot is synced from Flutter).
  static Future<Map<String, dynamic>?> getNativeAutofillStatus() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getNativeAutofillStatus',
      );
      return raw?.map((k, v) => MapEntry(k.toString(), v));
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> openAutofillSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openAutofillSettings') ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openCredentialProviderSettings() async {
    try {
      return await _channel.invokeMethod<bool>(
            'openCredentialProviderSettings',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, String>?> consumePendingAutofillSave() async {
    try {
      final raw = await _channel.invokeMethod<String>(
        'consumePendingAutofillSave',
      );
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return {
        'domain': decoded['domain']?.toString() ?? '',
        'username': decoded['username']?.toString() ?? '',
        'password': decoded['password']?.toString() ?? '',
      };
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Peeks at the pending autofill save without consuming it, so the
  /// auth gate can auto-save after unlock and only clear the entry
  /// once the save really succeeded.
  static Future<Map<String, String>?> peekPendingAutofillSave() async {
    try {
      final raw = await _channel.invokeMethod<String>(
        'peekPendingAutofillSave',
      );
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return {
        'domain': decoded['domain']?.toString() ?? '',
        'username': decoded['username']?.toString() ?? '',
        'password': decoded['password']?.toString() ?? '',
      };
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Completes a dataset-authentication autofill: native builds the
  /// result dataset for [itemId] (empty = single native match) from
  /// the unlocked snapshot, returns it to Android
  /// (EXTRA_AUTHENTICATION_RESULT) and finishes MainActivity so the
  /// calling app is filled directly.
  static Future<bool> completeAutofillAuth({
    required String token,
    required String itemId,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('completeAutofillAuth', {
            'token': token,
            'itemId': itemId,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Finishes MainActivity after a system-launched flow (Credential
  /// Manager authentication action, save, phishing warning) so the
  /// user returns to the calling app. For a Credential Manager
  /// authentication action, native attaches a fresh BeginGet
  /// response to the result; the system does not re-query.
  static Future<void> finishExternalAuth({required bool success}) async {
    try {
      await _channel.invokeMethod<bool>('finishExternalAuth', {
        'success': success,
      });
    } on MissingPluginException {
      // Non-Android / tests: nothing to finish.
    } catch (_) {}
  }

  /// Non-consuming check: is an autofill save waiting in native RAM?
  /// The save screen itself consumes it via [consumePendingAutofillSave].
  static Future<bool> hasPendingAutofillSave() async {
    try {
      return await _channel.invokeMethod<bool>('hasPendingAutofillSave') ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> syncAutofillSnapshot({
    required List<Map<String, dynamic>> entries,
    required bool antiPhishingEnabled,
    required List<String> neverSaveDomains,
    bool vaultUnlocked = true,
  }) async {
    try {
      await _channel.invokeMethod<bool>('syncAutofillSnapshot', {
        'entriesJson': jsonEncode(entries),
        'antiPhishingEnabled': antiPhishingEnabled,
        'neverSaveDomains': neverSaveDomains,
        // Distinguishes locked from unlocked-but-empty vault, so
        // passkey creation does not loop through unlock forever.
        'vaultUnlocked': vaultUnlocked,
      });
    } on MissingPluginException {
      // No-op in tests.
    } catch (_) {}
  }
}
