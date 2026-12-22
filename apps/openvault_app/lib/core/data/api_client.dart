import 'dart:convert';
import 'dart:io' show GZipCodec;
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../platform/native_android_bridge.dart';

const String _envServerUrl = String.fromEnvironment(
  'OPENVAULT_SERVER_URL',
  defaultValue: '',
);

/// Config-driven default server URL (`--dart-define=OPENVAULT_SERVER_URL=...`).
/// Empty in release builds unless overridden; defaults to local `cf dev`
/// loopback origin only in debug/profile builds.
String defaultServerUrl({bool releaseMode = kReleaseMode}) {
  if (_envServerUrl.isNotEmpty) return _envServerUrl;
  return releaseMode ? '' : 'http://127.0.0.1:8787';
}

String get kDefaultServerUrl => defaultServerUrl();

bool isLoopbackHost(String host) {
  final h = host.trim().toLowerCase();
  return h == '127.0.0.1' || h == 'localhost' || h == '10.0.2.2' || h == '::1';
}

/// Returns true when [url] is an HTTP(S) URL (distinct from `'local'` test mode).
/// Normalizes a user-typed server address: bare hosts get https://.
String normalizeServerUrl(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty || trimmed == 'local') return trimmed;
  if (trimmed.contains('://')) return trimmed;
  return 'https://$trimmed';
}

bool isRemoteServerUrl(String url) {
  final trimmed = normalizeServerUrl(url);
  if (trimmed.isEmpty || trimmed == 'local') return false;
  final uri = Uri.tryParse(trimmed);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

/// Enforces HTTPS for all remote servers. Cleartext `http://` is permitted
/// ONLY for loopback dev hosts in non-release builds.
bool isAllowedRemoteServerUrl(String url, {bool releaseMode = kReleaseMode}) {
  final trimmed = normalizeServerUrl(url);
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.isEmpty) return false;
  if (uri.scheme == 'https') return true;
  if (uri.scheme == 'http') {
    return !releaseMode && isLoopbackHost(uri.host);
  }
  return false;
}

final httpClientProvider = Provider<http.Client>((ref) => http.Client());

class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.message,
    this.payload,
  });

  final int statusCode;
  final String message;
  final Map<String, dynamic>? payload;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Plain-language sign-in error: never surface a raw
/// `ApiException(400): invalid_request` to the user, and never reveal
/// whether the account exists.
String friendlyAuthError(Object error) {
  if (error is ApiException) {
    if (error.statusCode == 429) {
      return 'Đăng nhập sai quá nhiều lần. Vui lòng chờ một lúc rồi thử lại.';
    }
    if (error.statusCode == 400 || error.statusCode == 401) {
      return 'Tên đăng nhập/email hoặc mật khẩu không đúng.';
    }
    if (error.statusCode >= 500) {
      return 'Máy chủ đang gặp sự cố. Vui lòng thử lại sau.';
    }
  }
  final raw = error.toString();
  if (raw.contains('SocketException') ||
      raw.contains('TimeoutException') ||
      raw.contains('ClientException')) {
    return 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.';
  }
  return 'Không đăng nhập được. Vui lòng thử lại.';
}

class SyncConflictException extends ApiException {
  const SyncConflictException({
    required this.cipherId,
    required this.serverRevisionDate,
    required this.serverCipher,
  }) : super(
         statusCode: 409,
         message: 'Sync revision conflict for cipher $cipherId',
       );

  final String cipherId;
  final String serverRevisionDate;
  final Map<String, dynamic> serverCipher;
}

class PreloginParams {
  const PreloginParams({
    required this.kdf,
    required this.kdfIterations,
    this.kdfMemory,
    this.kdfParallelism,
    this.kdfSalt,
    this.kdfSaltSupported = false,
  });

  /// 0 = PBKDF2-SHA256, 1 = Argon2id.
  final int kdf;
  final int kdfIterations;
  final int? kdfMemory;
  final int? kdfParallelism;
  final String? kdfSalt;
  final bool kdfSaltSupported;
}

/// Thin HTTP client speaking OpenVault Backend v2 (Bitwarden-compatible + Vault+ + v2 sync).
class OpenVaultApiClient {
  OpenVaultApiClient({
    required String baseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 20),
    String? deviceIdentifier,
  }) : _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
       _http = httpClient ?? http.Client(),
       deviceIdentifier = deviceIdentifier ?? _generateDeviceIdentifier();

  static String _generateDeviceIdentifier() {
    final rng = Random.secure();
    return List<int>.generate(
      16,
      (_) => rng.nextInt(256),
    ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  String _baseUrl;
  final http.Client _http;
  final Duration timeout;
  String deviceIdentifier;

  /// Adopts the persisted per-install identifier (see
  /// AuthNotifier._loadPrefs) so every sign-in from this phone
  /// carries the same device id instead of a fresh random one per
  /// process, which made each session look like a new device.
  void setDeviceIdentifier(String value) {
    if (value.trim().isNotEmpty) deviceIdentifier = value.trim();
  }

  String? _accessToken;
  String? _refreshToken;
  Future<bool>? _refreshInFlight;

  /// Called (and awaited) after a refresh rotates the tokens, so the
  /// owner can persist them before anything else runs. Refresh tokens
  /// are single-use: if the process dies with the old token still in
  /// the biometric/offline blob, the next unlock replays it and the
  /// server revokes the whole session family.
  Future<void> Function()? onTokensRotated;

  /// Called when the server definitively rejects the refresh token
  /// (revoked/expired/replayed), as opposed to a network failure.
  void Function()? onSessionRejected;

  String get baseUrl => _baseUrl;
  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;

  void setServerUrl(String baseUrl) {
    _baseUrl = normalizeServerUrl(baseUrl).replaceFirst(RegExp(r'/+$'), '');
  }

  void setAccessToken(String? token) {
    _accessToken = token;
  }

  void setRefreshToken(String? token) {
    _refreshToken = token;
  }

  /// Decodes a text response from raw bytes, tolerating a body
  /// that is still gzip-compressed after transport decoding
  /// (the Worker serves a pre-gzipped phishing list and the edge
  /// may compress it again; `response.body` then throws
  /// FormatException: Unexpected extension byte at offset 1,
  /// the second gzip magic byte 0x8b read as UTF-8).
  static String decodeTextBytes(List<int> bytes) {
    var data = bytes;
    for (var i = 0; i < 3; i++) {
      if (data.length < 2 || data[0] != 0x1f || data[1] != 0x8b) break;
      data = GZipCodec().decode(data);
    }
    return utf8.decode(data);
  }

  Map<String, dynamic> _safeDecodeJson(String body) {
    if (body.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } on FormatException {
      return <String, dynamic>{};
    }
  }

  Map<String, String> _headers({bool auth = true, Map<String, String>? extra}) {
    final map = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (auth && _accessToken != null && _accessToken!.isNotEmpty) {
      map['Authorization'] = 'Bearer $_accessToken';
    }
    if (extra != null) {
      map.addAll(extra);
    }
    return map;
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Object? body,
    bool auth = true,
    Map<String, String>? extraHeaders,
  }) async {
    final uri = Uri.parse('$_baseUrl$path');
    final request = http.Request(method, uri);
    request.headers.addAll(_headers(auth: auth, extra: extraHeaders));
    if (body != null) {
      request.body = body is String ? body : jsonEncode(body);
    }

    final streamed = await _http.send(request).timeout(timeout);
    final response = await http.Response.fromStream(streamed).timeout(timeout);
    // Same gzip tolerance as the Watchtower endpoints: a body that is
    // still compressed after transport decoding must not turn a good
    // sync/auth response into an empty payload or a FormatException.
    final payload = _safeDecodeJson(decodeTextBytes(response.bodyBytes));

    // Only a real cipher revision conflict is a SyncConflictException.
    // Other 409s (e.g. Vault+ setup when already configured:
    // error=already_initialized) must keep the server's own message
    // instead of being misreported as a cipher sync conflict.
    if (response.statusCode == 409 &&
        (payload['error'] == 'sync_conflict' ||
            payload['serverCipher'] is Map<String, dynamic>)) {
      final serverCipher = payload['serverCipher'];
      throw SyncConflictException(
        cipherId:
            (payload['cipherId'] ??
                    (serverCipher is Map<String, dynamic>
                        ? serverCipher['id']
                        : null) ??
                    '')
                .toString(),
        serverRevisionDate: (payload['serverRevisionDate'] ?? '').toString(),
        serverCipher: serverCipher is Map<String, dynamic>
            ? serverCipher
            : <String, dynamic>{},
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        statusCode: response.statusCode,
        message:
            (payload['error_description'] ??
                    payload['error'] ??
                    payload['message'] ??
                    'HTTP ${response.statusCode}')
                .toString(),
        payload: payload,
      );
    }
    return payload;
  }

  /// [identifier] may be the account email or username.
  Future<PreloginParams> prelogin(String identifier) async {
    final data = await _requestJson(
      'POST',
      '/api/accounts/prelogin',
      auth: false,
      body: {'email': identifier, 'identifier': identifier},
    );
    return PreloginParams(
      kdf: (data['kdf'] as num?)?.toInt() ?? 0,
      kdfIterations: (data['kdfIterations'] as num?)?.toInt() ?? 600000,
      kdfMemory: (data['kdfMemory'] as num?)?.toInt(),
      kdfParallelism: (data['kdfParallelism'] as num?)?.toInt(),
      kdfSalt: data['kdfSalt']?.toString(),
      kdfSaltSupported: data['kdfSaltSupported'] == true,
    );
  }

  Future<Map<String, dynamic>> register({
    required String email,
    required String masterPasswordHash,
    required String protectedUserKey,
    required int kdf,
    required int kdfIterations,
    int? kdfMemory,
    int? kdfParallelism,
    String? kdfSalt,
    String? name,
    String? username,
    String? masterPasswordHint,
  }) {
    return _requestJson(
      'POST',
      '/api/accounts/register',
      auth: false,
      body: {
        'email': email,
        if (username != null && username.isNotEmpty)
          'username': username.trim().toLowerCase(),
        if (name != null && name.isNotEmpty) 'name': name,
        'masterPasswordHash': masterPasswordHash,
        if (masterPasswordHint != null && masterPasswordHint.isNotEmpty)
          'masterPasswordHint': masterPasswordHint,
        'key': protectedUserKey,
        'kdf': kdf,
        'kdfIterations': kdfIterations,
        'kdfMemory': ?kdfMemory,
        'kdfParallelism': ?kdfParallelism,
        'kdfSalt': ?kdfSalt,
      },
    );
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String masterPasswordHash,
    String? deviceLabel,
  }) async {
    // Real device name (e.g. Samsung SM-F926B) so the signed-in
    // devices list never shows a generic "OpenVault Android".
    final label =
        deviceLabel ?? await NativeAndroidBridge.getDeviceName() ?? 'Android';
    final uri = Uri.parse('$_baseUrl/identity/connect/token');
    final response = await _http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'X-Device-Label': label,
          },
          body: {
            'grant_type': 'password',
            'username': email,
            'password': masterPasswordHash,
            'scope': 'api offline_access',
            'client_id': 'mobile',
            'deviceIdentifier': deviceIdentifier,
            'deviceName': label,
          },
        )
        .timeout(timeout);
    final payload = _safeDecodeJson(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        statusCode: response.statusCode,
        message:
            (payload['error_description'] ??
                    payload['error'] ??
                    'HTTP ${response.statusCode}')
                .toString(),
        payload: payload,
      );
    }
    _accessToken = payload['access_token']?.toString();
    _refreshToken = payload['refresh_token']?.toString();
    return payload;
  }

  /// Single-flight: concurrent callers (unlock sync, Home storage
  /// widget, Vault+ check) share one refresh. The server rotates
  /// refresh tokens and treats a second use of the same token as
  /// replay, revoking the whole session family — two parallel
  /// refreshes after biometric unlock intermittently killed the
  /// session and bounced the user back to the login screen.
  Future<bool> refreshSession() {
    final inFlight = _refreshInFlight;
    if (inFlight != null) return inFlight;
    final future = _refreshSessionOnce();
    _refreshInFlight = future;
    return future.whenComplete(() {
      if (identical(_refreshInFlight, future)) _refreshInFlight = null;
    });
  }

  Future<bool> _refreshSessionOnce() async {
    final rt = _refreshToken;
    if (rt == null || rt.isEmpty) return false;
    try {
      final uri = Uri.parse('$_baseUrl/identity/connect/token');
      final response = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {
              'grant_type': 'refresh_token',
              'refresh_token': rt,
              'client_id': 'mobile',
            },
          )
          .timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        // 400/401 = token revoked, expired or replayed: the session
        // is dead and only a fresh master-password sign-in revives
        // it. 429/5xx are transient and must not sign the user out.
        if (response.statusCode == 400 || response.statusCode == 401) {
          onSessionRejected?.call();
        }
        return false;
      }
      final payload = _safeDecodeJson(response.body);
      _accessToken = payload['access_token']?.toString();
      _refreshToken = payload['refresh_token']?.toString() ?? rt;
      if (_accessToken == null || _accessToken!.isEmpty) return false;
      await onTokensRotated?.call();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> syncVault({String? since}) {
    final query = since != null && since.isNotEmpty
        ? '?since=${Uri.encodeQueryComponent(since)}'
        : '';
    return _requestJson('GET', '/api/sync$query');
  }

  Future<Map<String, dynamic>> createCipher(
    Map<String, dynamic> encryptedCipher,
  ) {
    return _requestJson('POST', '/api/ciphers', body: encryptedCipher);
  }

  Future<Map<String, dynamic>> updateCipher(
    String id,
    Map<String, dynamic> encryptedCipher, {
    String? expectedRevisionDate,
  }) {
    final body = Map<String, dynamic>.from(encryptedCipher);
    if (expectedRevisionDate != null && expectedRevisionDate.isNotEmpty) {
      body['expectedRevisionDate'] = expectedRevisionDate;
    }
    return _requestJson('PUT', '/api/ciphers/$id', body: body);
  }

  Future<void> softDeleteCipher(String id) async {
    await _requestJson('PUT', '/api/ciphers/$id/delete');
  }

  Future<void> restoreCipher(String id) async {
    await _requestJson('PUT', '/api/ciphers/$id/restore');
  }

  Future<void> deleteCipherPermanently(String id) async {
    await _requestJson('DELETE', '/api/ciphers/$id');
  }

  Future<Map<String, dynamic>> createFolder(String encryptedName) {
    return _requestJson('POST', '/api/folders', body: {'name': encryptedName});
  }

  Future<Map<String, dynamic>> updateFolder(String id, String encryptedName) {
    return _requestJson(
      'PUT',
      '/api/folders/$id',
      body: {'name': encryptedName},
    );
  }

  Future<void> deleteFolder(String id) async {
    await _requestJson('DELETE', '/api/folders/$id');
  }

  Future<List<Map<String, dynamic>>> listDevices() async {
    final res = await _requestJson('GET', '/api/accounts/devices');
    final list = (res['data'] ?? res['devices']) as List<dynamic>? ?? const [];
    return list.cast<Map<String, dynamic>>();
  }

  Future<void> logout() async {
    final rt = _refreshToken;
    try {
      await _requestJson(
        'POST',
        '/api/accounts/logout',
        body: {if (rt != null && rt.isNotEmpty) 'refreshToken': rt},
      );
    } finally {
      _accessToken = null;
      _refreshToken = null;
    }
  }

  Future<void> revokeDevice(String id) async {
    await _requestJson('DELETE', '/api/accounts/devices/$id');
  }

  /// Server-side backup list for the signed-in user
  /// (`GET /api/openvault/backups`): scheduled R2 snapshots and
  /// client-encrypted uploads, newest first.
  Future<List<Map<String, dynamic>>> listServerBackups() async {
    final res = await _requestJson('GET', '/api/openvault/backups');
    final list = res['backups'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
        .toList(growable: false);
  }

  /// Deletes one server backup by its R2 key
  /// (`POST /api/openvault/backup/delete`). The server only accepts
  /// keys inside the signed-in user's own backup prefix.
  Future<void> deleteServerBackup(String key) async {
    await _requestJson(
      'POST',
      '/api/openvault/backup/delete',
      body: {'key': key},
    );
  }

  /// Downloads one server backup file as raw bytes
  /// (`POST /api/openvault/backup/download`). Step-up auth: the
  /// caller sends the master password HASH, never the password.
  /// The response is binary (`.ovbk`) or snapshot JSON, so it cannot
  /// go through [_requestJson].
  Future<Uint8List> downloadServerBackup(
    String key,
    String masterPasswordHash,
  ) async {
    final uri = Uri.parse('$_baseUrl/api/openvault/backup/download');
    final request = http.Request('POST', uri);
    request.headers.addAll(_headers());
    request.body = jsonEncode({
      'key': key,
      'masterPasswordHash': masterPasswordHash,
    });
    final streamed = await _http.send(request).timeout(timeout);
    final response = await http.Response.fromStream(streamed).timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final payload = _safeDecodeJson(decodeTextBytes(response.bodyBytes));
      throw ApiException(
        statusCode: response.statusCode,
        message:
            (payload['message'] ??
                    payload['error'] ??
                    'HTTP ${response.statusCode}')
                .toString(),
        payload: payload,
      );
    }
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> setRecoveryKit({
    required String masterPasswordHash,
    required String recoveryEncryptedKey,
    required String recoverySalt,
    required int recoveryKdfIterations,
    required String recoveryVerifier,
  }) {
    return _requestJson(
      'POST',
      '/api/accounts/recovery-kit',
      body: {
        'masterPasswordHash': masterPasswordHash,
        'recoveryEncryptedKey': recoveryEncryptedKey,
        'recoverySalt': recoverySalt,
        'recoveryKdfIterations': recoveryKdfIterations,
        'recoveryVerifier': recoveryVerifier,
      },
    );
  }

  Future<Map<String, dynamic>> changeMasterPassword({
    required String masterPasswordHash,
    required String newMasterPasswordHash,
    required String protectedUserKey,
    String? kdfSalt,
    String? masterPasswordHint,
  }) {
    return _requestJson(
      'POST',
      '/api/accounts/password',
      body: {
        'masterPasswordHash': masterPasswordHash,
        'newMasterPasswordHash': newMasterPasswordHash,
        'key': protectedUserKey,
        'kdfSalt': ?kdfSalt,
        if (masterPasswordHint != null && masterPasswordHint.isNotEmpty)
          'masterPasswordHint': masterPasswordHint,
      },
    );
  }

  /// Claim/backfill the account username for username-or-email login.
  /// Legacy email-salt accounts also migrate to a random KDF salt in
  /// the same call (new hash + rewrapped key supplied by the caller).
  Future<Map<String, dynamic>> claimUsernameLogin({
    required String username,
    required String masterPasswordHash,
    String? newMasterPasswordHash,
    String? protectedUserKey,
    String? kdfSalt,
  }) {
    return _requestJson(
      'POST',
      '/api/accounts/username-login',
      body: {
        'username': username.trim().toLowerCase(),
        'masterPasswordHash': masterPasswordHash,
        'newMasterPasswordHash': ?newMasterPasswordHash,
        'key': ?protectedUserKey,
        'kdfSalt': ?kdfSalt,
      },
    );
  }

  /// Step 1 (no verifier): public recovery KDF salt/iterations only.
  /// Step 2 (with verifier): the wrapped user key, only if the
  /// verifier matches. The recovery key itself never leaves the device.
  Future<Map<String, dynamic>> fetchRecoveryChallenge(
    String email, {
    String? recoveryVerifier,
  }) {
    return _requestJson(
      'POST',
      '/api/accounts/recover/challenge',
      auth: false,
      body: {'email': email, 'recoveryVerifier': ?recoveryVerifier},
    );
  }

  Future<Map<String, dynamic>> submitAccountRecovery({
    required String email,
    required String recoveryVerifier,
    required String newMasterPasswordHash,
    required String newProtectedUserKey,
    required int kdf,
    required int kdfIterations,
    int? kdfMemory,
    int? kdfParallelism,
    String? kdfSalt,
  }) {
    return _requestJson(
      'POST',
      '/api/accounts/recover',
      auth: false,
      body: {
        'email': email,
        'recoveryVerifier': recoveryVerifier,
        'newMasterPasswordHash': newMasterPasswordHash,
        'key': newProtectedUserKey,
        'kdf': kdf,
        'kdfIterations': kdfIterations,
        'kdfMemory': ?kdfMemory,
        'kdfParallelism': ?kdfParallelism,
        'kdfSalt': ?kdfSalt,
      },
    );
  }

  /// Persist a regenerated Vault+ recovery-key wrapping on the server.
  /// Requires the current master-password hash (step-up re-auth); only
  /// the wrapped safe key + public salt are sent, never the key itself.
  Future<Map<String, dynamic>> updateSafeRecoveryKey({
    required String masterPasswordHash,
    required String recoverySalt,
    required int recoveryKdfIterations,
    required String recoveryEncryptedSafeKey,
  }) {
    return _requestJson(
      'PUT',
      '/api/openvault/safe/recovery-key',
      body: {
        'masterPasswordHash': masterPasswordHash,
        'recoverySalt': recoverySalt,
        'recoveryKdfIterations': recoveryKdfIterations,
        'recoveryEncryptedSafeKey': recoveryEncryptedSafeKey,
      },
    );
  }

  Future<({Map<String, dynamic>? data, String? etag, bool notModified})>
  fetchSecurityIndex({String? etag}) async {
    final uri = Uri.parse('$_baseUrl/api/directories/security-index');
    final response = await _http
        .get(
          uri,
          headers: _headers(
            extra: {if (etag != null && etag.isNotEmpty) 'If-None-Match': etag},
          ),
        )
        .timeout(timeout);
    if (response.statusCode == 304) {
      return (data: null, etag: etag, notModified: true);
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return (
        data: _safeDecodeJson(decodeTextBytes(response.bodyBytes)),
        etag: response.headers['etag'] ?? response.headers['ETag'],
        notModified: false,
      );
    }
    throw ApiException(
      statusCode: response.statusCode,
      message: 'Security index fetch failed (HTTP ${response.statusCode})',
    );
  }

  Future<String> fetchPwnedRange(String prefix5) async {
    final uri = Uri.parse('$_baseUrl/api/watchtower/pwned-range/$prefix5');
    final response = await _http.get(uri, headers: _headers()).timeout(timeout);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decodeTextBytes(response.bodyBytes);
    }
    throw ApiException(
      statusCode: response.statusCode,
      message: 'HIBP lookup failed',
    );
  }

  /// Downloads the generic public phishing domain list from the
  /// user's own server. Privacy: this is a plain authenticated GET
  /// with no query/body — no vault domain, URL, password, or hash
  /// of any of them is ever sent. Matching happens locally.
  Future<({String body, int? count, String? updatedAt})>
  fetchPhishingDomains() async {
    final uri = Uri.parse('$_baseUrl/api/watchtower/phishing-domains');
    final response = await _http
        .get(uri, headers: _headers(extra: const {'Accept': 'text/plain'}))
        // The list is ~11 MB plain (~4 MB gzipped); give a slow
        // connection room instead of the default 20 s.
        .timeout(const Duration(seconds: 90));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return (
        body: decodeTextBytes(response.bodyBytes),
        count: int.tryParse(response.headers['x-phishing-count'] ?? ''),
        updatedAt: response.headers['x-phishing-updated-at'],
      );
    }
    throw ApiException(
      statusCode: response.statusCode,
      message: 'Phishing list fetch failed (HTTP ${response.statusCode})',
    );
  }

  Future<Map<String, dynamic>> fetchSafeConfig() =>
      _requestJson('GET', '/api/openvault/safe/config');

  /// Real per-user storage usage measured by the server
  /// (`GET /api/openvault/storage`): Vault+ document blobs +
  /// thumbnails in R2 and their encrypted metadata in D1, plus the
  /// encrypted cipher/folder payloads in D1.
  Future<ServerStorageUsage> fetchServerStorage() async {
    final data = await _requestJson('GET', '/api/openvault/storage');
    int readInt(String key) => (data[key] as num?)?.toInt() ?? 0;
    return ServerStorageUsage(
      totalBytes: readInt('totalBytes'),
      documentsBytes: readInt('documentsBytes'),
      documentsR2Bytes: readInt('documentsR2Bytes'),
      documentCount: readInt('documentCount'),
      documentsQuotaBytes: readInt('documentsQuotaBytes'),
      vaultBytes: readInt('vaultBytes'),
      vaultItemCount: readInt('vaultItemCount'),
      backupsBytes: readInt('backupsBytes'),
      backupCount: readInt('backupCount'),
    );
  }

  Future<Map<String, dynamic>> setupSafe({
    required int kdfType,
    required int kdfIterations,
    int? kdfMemory,
    int? kdfParallelism,
    required String passcodeSalt,
    required String passcodeEncryptedSafeKey,
    String? credentialType,
    String? pinVerifierHash,
    Map<String, dynamic>? wrappers,
    required String recoverySalt,
    required int recoveryKdfIterations,
    required String recoveryEncryptedSafeKey,
    int autoLockMinutes = 3,
  }) {
    return _requestJson(
      'POST',
      '/api/openvault/safe/setup',
      body: {
        'kdfType': kdfType,
        'kdfIterations': kdfIterations,
        'kdfMemory': ?kdfMemory,
        'kdfParallelism': ?kdfParallelism,
        'passcodeSalt': passcodeSalt,
        'passcodeEncryptedSafeKey': passcodeEncryptedSafeKey,
        'credentialType': ?credentialType,
        'pinVerifierHash': ?pinVerifierHash,
        'wrappers': ?wrappers,
        'recoverySalt': recoverySalt,
        'recoveryKdfIterations': recoveryKdfIterations,
        'recoveryEncryptedSafeKey': recoveryEncryptedSafeKey,
        'autoLockMinutes': autoLockMinutes,
      },
    );
  }

  /// Verifier-mode Vault+ unlock (`POST /api/openvault/safe/unlock-attempt`).
  /// The server only returns the wrapped Safe key after the client
  /// proves the wrapping secret via its HMAC verifier; GET config
  /// withholds it. Never log the verifier.
  Future<Map<String, dynamic>> verifySafeUnlockAttempt(
    String verifier, {
    String? credentialType,
    String? wrapper,
  }) {
    return _requestJson(
      'POST',
      '/api/openvault/safe/unlock-attempt',
      body: {
        'verifier': verifier,
        'credentialType': ?credentialType,
        'wrapper': ?wrapper,
      },
    );
  }

  /// Add/replace one dual wrapper ('master' on Android; the PIN
  /// wrapper is Extension-only and Android never sends it).
  Future<Map<String, dynamic>> putSafeWrapper({
    required String kind,
    required String masterPasswordHash,
    required Map<String, dynamic> wrapper,
  }) {
    return _requestJson(
      'PUT',
      '/api/openvault/safe/wrappers/$kind',
      body: {'masterPasswordHash': masterPasswordHash, 'wrapper': wrapper},
    );
  }

  /// Wipe Vault+ server-side (config, wrappers, items, blobs).
  /// Master-password re-auth required.
  Future<Map<String, dynamic>> resetSafe({required String masterPasswordHash}) {
    return _requestJson(
      'DELETE',
      '/api/openvault/safe/reset',
      body: {'masterPasswordHash': masterPasswordHash},
    );
  }

  /// Replaces the Vault+ credential wrapper (PIN or passphrase).
  /// [recover] selects the recovery endpoint, the only one allowed to
  /// clear a cooldown/recovery lockout; normal changes use passcode.
  Future<Map<String, dynamic>> updateSafeCredential({
    required bool recover,
    required String masterPasswordHash,
    required int kdfType,
    required int kdfIterations,
    int? kdfMemory,
    int? kdfParallelism,
    required String passcodeSalt,
    required String passcodeEncryptedSafeKey,
    required String credentialType,
    String? pinVerifierHash,
    Map<String, dynamic>? wrappers,
    String? recoverySalt,
    int? recoveryKdfIterations,
    String? recoveryEncryptedSafeKey,
  }) {
    return _requestJson(
      recover ? 'POST' : 'PUT',
      recover ? '/api/openvault/safe/recover' : '/api/openvault/safe/passcode',
      body: {
        if (!recover) 'mode': 'change',
        'masterPasswordHash': masterPasswordHash,
        'kdfType': kdfType,
        'kdfIterations': kdfIterations,
        'kdfMemory': ?kdfMemory,
        'kdfParallelism': ?kdfParallelism,
        'passcodeSalt': passcodeSalt,
        'passcodeEncryptedSafeKey': passcodeEncryptedSafeKey,
        'credentialType': credentialType,
        'pinVerifierHash': ?pinVerifierHash,
        'wrappers': ?wrappers,
        'recoverySalt': ?recoverySalt,
        'recoveryKdfIterations': ?recoveryKdfIterations,
        'recoveryEncryptedSafeKey': ?recoveryEncryptedSafeKey,
      },
    );
  }

  Future<List<Map<String, dynamic>>> listSafeItems() async {
    final res = await _requestJson('GET', '/api/openvault/safe/items');
    final items = res['items'] as List<dynamic>? ?? const [];
    return items.cast<Map<String, dynamic>>();
  }

  /// Vault+ folder entities (`/api/openvault/safe/folders`): empty
  /// folders persist server-side. Only the safe-key-encrypted metadata
  /// ({"v":1,"name":...}) is sent; plaintext names never leave the device.
  Future<List<Map<String, dynamic>>> listSafeFolders() async {
    final res = await _requestJson('GET', '/api/openvault/safe/folders');
    final folders = res['folders'] as List<dynamic>? ?? const [];
    return folders.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createSafeFolder({
    String? id,
    required String encryptedMetadata,
  }) {
    return _requestJson(
      'POST',
      '/api/openvault/safe/folders',
      body: {'id': ?id, 'encryptedMetadata': encryptedMetadata},
    );
  }

  Future<Map<String, dynamic>> updateSafeFolder({
    required String id,
    required String encryptedMetadata,
    String? expectedRevisionDate,
  }) {
    return _requestJson(
      'PUT',
      '/api/openvault/safe/folders/$id',
      body: {
        'encryptedMetadata': encryptedMetadata,
        'expectedRevisionDate': ?expectedRevisionDate,
      },
    );
  }

  Future<void> deleteSafeFolder(
    String id, {
    String? expectedRevisionDate,
  }) async {
    await _requestJson(
      'DELETE',
      '/api/openvault/safe/folders/$id',
      extraHeaders: {'x-expected-revision-date': ?expectedRevisionDate},
    );
  }

  /// Vault+ label entities (`/api/openvault/safe/labels`): same
  /// encrypted-metadata model as folders; plaintext label names and
  /// colours never leave the device unencrypted.
  Future<List<Map<String, dynamic>>> listSafeLabels() async {
    final res = await _requestJson('GET', '/api/openvault/safe/labels');
    final labels = res['labels'] as List<dynamic>? ?? const [];
    return labels.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createSafeLabel({
    String? id,
    required String encryptedMetadata,
  }) {
    return _requestJson(
      'POST',
      '/api/openvault/safe/labels',
      body: {'id': ?id, 'encryptedMetadata': encryptedMetadata},
    );
  }

  Future<Map<String, dynamic>> updateSafeLabel({
    required String id,
    required String encryptedMetadata,
    String? expectedRevisionDate,
  }) {
    return _requestJson(
      'PUT',
      '/api/openvault/safe/labels/$id',
      body: {
        'encryptedMetadata': encryptedMetadata,
        'expectedRevisionDate': ?expectedRevisionDate,
      },
    );
  }

  Future<void> deleteSafeLabel(
    String id, {
    String? expectedRevisionDate,
  }) async {
    await _requestJson(
      'DELETE',
      '/api/openvault/safe/labels/$id',
      extraHeaders: {'x-expected-revision-date': ?expectedRevisionDate},
    );
  }

  /// Vault+ filter preferences: one encrypted blob per user.
  Future<Map<String, dynamic>?> fetchSafePreferences() async {
    final res = await _requestJson('GET', '/api/openvault/safe/preferences');
    final prefs = res['preferences'];
    return prefs is Map<String, dynamic> ? prefs : null;
  }

  Future<Map<String, dynamic>> updateSafePreferences(
    String encryptedMetadata, {
    String? expectedRevisionDate,
  }) {
    return _requestJson(
      'PUT',
      '/api/openvault/safe/preferences',
      body: {
        'encryptedMetadata': encryptedMetadata,
        'expectedRevisionDate': ?expectedRevisionDate,
      },
    );
  }

  Future<Map<String, dynamic>> createSafeItem({
    String? id,
    required String category,
    required String encryptedMetadata,
    bool favorite = false,
  }) {
    return _requestJson(
      'POST',
      '/api/openvault/safe/items',
      body: {
        'id': ?id,
        'category': category,
        'encryptedMetadata': encryptedMetadata,
        'favorite': favorite,
      },
    );
  }

  Future<Map<String, dynamic>> uploadSafeItemBlob(
    String id,
    Uint8List ovsfBytes, {
    String? expectedRevisionDate,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/openvault/safe/items/$id/blob');
    final request = http.Request('PUT', uri);
    request.headers.addAll({
      'Content-Type': 'application/octet-stream',
      'Accept': 'application/json',
      'x-expected-revision-date': ?expectedRevisionDate,
      if (_accessToken != null && _accessToken!.isNotEmpty)
        'Authorization': 'Bearer $_accessToken',
    });
    request.bodyBytes = ovsfBytes;
    final streamed = await _http.send(request).timeout(timeout);
    final response = await http.Response.fromStream(streamed).timeout(timeout);
    final payload = _safeDecodeJson(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        statusCode: response.statusCode,
        message:
            (payload['message'] ?? payload['error'] ?? 'Safe upload failed')
                .toString(),
        payload: payload,
      );
    }
    return payload;
  }

  Future<Uint8List> downloadSafeItemBlob(String id) async {
    final uri = Uri.parse('$_baseUrl/api/openvault/safe/items/$id/blob');
    final response = await _http
        .get(
          uri,
          headers: {
            if (_accessToken != null && _accessToken!.isNotEmpty)
              'Authorization': 'Bearer $_accessToken',
          },
        )
        .timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'Safe download failed (HTTP ${response.statusCode})',
      );
    }
    return response.bodyBytes;
  }

  /// Metadata-only update (`PUT /api/openvault/safe/items/:id`):
  /// keeps the existing blob/thumbnail and per-file key untouched.
  Future<Map<String, dynamic>> updateSafeItem({
    required String id,
    required String category,
    required String encryptedMetadata,
    required bool favorite,
    String? expectedRevisionDate,
  }) {
    return _requestJson(
      'PUT',
      '/api/openvault/safe/items/$id',
      body: {
        'category': category,
        'encryptedMetadata': encryptedMetadata,
        'favorite': favorite,
        'expectedRevisionDate': ?expectedRevisionDate,
      },
    );
  }

  Future<Uint8List> downloadSafeItemThumbnail(String id) async {
    final uri = Uri.parse('$_baseUrl/api/openvault/safe/items/$id/thumbnail');
    final response = await _http
        .get(
          uri,
          headers: {
            if (_accessToken != null && _accessToken!.isNotEmpty)
              'Authorization': 'Bearer $_accessToken',
          },
        )
        .timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'Safe thumbnail download failed (HTTP ${response.statusCode})',
      );
    }
    return response.bodyBytes;
  }

  Future<void> deleteSafeItemPermanently(String id) async {
    await _requestJson('DELETE', '/api/openvault/safe/items/$id');
  }
}

/// Server-measured storage usage for the signed-in user.
/// [documentsBytes] is Vault+ (R2 blobs/thumbnails + encrypted
/// metadata), [vaultBytes] is the encrypted vault payloads in D1,
/// [backupsBytes] is every backup object in R2, and [totalBytes]
/// is their sum. [documentsQuotaBytes] is the Vault+
/// per-user quota the server enforces on document uploads.
class ServerStorageUsage {
  const ServerStorageUsage({
    required this.totalBytes,
    required this.documentsBytes,
    required this.documentsR2Bytes,
    required this.documentCount,
    required this.documentsQuotaBytes,
    required this.vaultBytes,
    required this.vaultItemCount,
    this.backupsBytes = 0,
    this.backupCount = 0,
  });

  final int totalBytes;
  final int documentsBytes;
  final int documentsR2Bytes;
  final int documentCount;
  final int documentsQuotaBytes;
  final int vaultBytes;
  final int vaultItemCount;
  final int backupsBytes;
  final int backupCount;
}
