import 'dart:convert';

import 'package:flutter/services.dart';

/// Safe MethodChannel wrapper to Android native bridges (Autofill, Passkeys,
/// Clipboard EXTRA_IS_SENSITIVE + auto-clear, FLAG_SECURE, and 3 launcher aliases).
abstract final class NativeAndroidBridge {
  static const MethodChannel _channel = MethodChannel('io.openvault.app/native');

  static Future<void> setFlagSecure(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>('setFlagSecure', {'enabled': enabled});
    } on MissingPluginException {
      // Non-Android / widget tests no-op cleanly.
    } catch (_) {}
  }

  static Future<void> copySensitive({
    required String label,
    required String value,
    int seconds = 30,
  }) async {
    try {
      await _channel.invokeMethod<bool>('copySensitive', {
        'label': label,
        'value': value,
        'seconds': seconds,
      });
    } on MissingPluginException {
      // Widget test / desktop fallback already sets Clipboard.setData in Flutter.
    } catch (_) {}
  }

  static Future<void> setAppIcon(String iconId) async {
    try {
      await _channel.invokeMethod<bool>('setAppIcon', {'iconId': iconId});
    } on MissingPluginException {
      // No-op in unit/widget tests.
    } catch (_) {}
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

  static Future<void> syncAutofillSnapshot({
    required List<Map<String, dynamic>> entries,
    required bool antiPhishingEnabled,
    required List<String> neverSaveDomains,
  }) async {
    try {
      await _channel.invokeMethod<bool>('syncAutofillSnapshot', {
        'entriesJson': jsonEncode(entries),
        'antiPhishingEnabled': antiPhishingEnabled,
        'neverSaveDomains': neverSaveDomains,
      });
    } on MissingPluginException {
      // No-op in tests.
    } catch (_) {}
  }
}
