import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openvault_app/core/crypto/rust_crypto_bridge.dart';
import 'package:openvault_app/core/data/api_client.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:openvault_app/core/router/app_router.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/l10n/app_localizations.dart';

final _cipherStringRe = RegExp(
  r'^[27]\.[A-Za-z0-9+/=]+\|[A-Za-z0-9+/=]+\|[A-Za-z0-9+/=]+$',
);

String _resolveRustDllPath() {
  final candidates = [
    '${Directory.current.path}\\..\\..\\crates\\openvault-core\\target\\debug\\openvault_core.dll',
    '${Directory.current.path}\\crates\\openvault-core\\target\\debug\\openvault_core.dll',
  ];
  for (final path in candidates) {
    if (File(path).existsSync()) return path;
  }
  return 'openvault_core.dll';
}

class _FakeBackendState {
  bool signupDisabled = false;
  bool failRecoveryKit = false;
  bool failLogin = false;
  bool failSafeBlobUpload = false;
  bool offline = false;
  bool returnNonJson502 = false;
  Duration? artificialDelay;
  Map<String, dynamic>? user;
  Map<String, dynamic>? recoveryKit;
  String? activeToken;
  String? activeRefreshToken;
  String? lastLogoutRefreshToken;
  final List<Map<String, dynamic>> devices = [
    {
      'sessionId': 'sess-1',
      'deviceLabel': 'Test Pixel',
      'createdAt': '2026-12-15T08:00:00Z',
      'lastUsedAt': '2026-12-15T10:00:00Z',
    },
    {
      'sessionId': 'sess-2',
      'deviceLabel': 'Chrome Test',
      'createdAt': '2026-12-14T08:00:00Z',
      'lastUsedAt': '2026-12-15T09:00:00Z',
    },
  ];
  final List<Map<String, dynamic>> folders = [];
  final List<Map<String, dynamic>> ciphers = [];
  final List<String> deletedCipherIds = [];
  Map<String, dynamic>? safeConfig;
  final List<Map<String, dynamic>> safeItems = [];
  final List<Map<String, dynamic>> safeFolders = [];
  final List<Map<String, dynamic>> safeLabels = [];
  Map<String, dynamic>? safePreferences;
  final Map<String, Uint8List> safeBlobs = {};
  final Set<String> pwnedPrefixesRequested = {};
  int phishingListRequests = 0;
  int _seq = 1;

  MockClient buildClient() {
    return MockClient((request) async {
      if (artificialDelay != null) {
        await Future<void>.delayed(artificialDelay!);
      }
      if (offline) {
        throw const SocketException('Connection refused');
      }
      if (returnNonJson502) {
        return http.Response('<html><body>502 Bad Gateway</body></html>', 502);
      }
      final path = request.url.path;

      if (request.method == 'POST' && path == '/api/accounts/register') {
        if (signupDisabled) {
          return http.Response(
            jsonEncode({
              'error': 'signup_disabled',
              'message': 'Registration is disabled on this OpenVault instance',
            }),
            403,
          );
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final key = body['key']?.toString() ?? '';
        final salt = body['kdfSalt']?.toString() ?? '';
        expect(_cipherStringRe.hasMatch(key), isTrue);
        expect(salt.length == 24 || salt.length == 44, isTrue);
        user = {
          'email': body['email'].toString().toLowerCase(),
          'masterPasswordHash': body['masterPasswordHash'],
          'key': key,
          'kdf': body['kdf'],
          'kdfIterations': body['kdfIterations'],
          'kdfMemory': body['kdfMemory'],
          'kdfParallelism': body['kdfParallelism'],
          'kdfSalt': salt,
        };
        return http.Response(jsonEncode({'ok': true}), 200);
      }

      if (request.method == 'POST' && path == '/api/accounts/prelogin') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final email = body['email'].toString().toLowerCase();
        if (user == null || user!['email'] != email) {
          return http.Response(
            jsonEncode({
              'kdf': 1,
              'kdfIterations': 3,
              'kdfMemory': 64,
              'kdfParallelism': 4,
              'kdfSalt': null,
              'kdfSaltSupported': true,
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'kdf': user!['kdf'],
            'kdfIterations': user!['kdfIterations'],
            'kdfMemory': user!['kdfMemory'],
            'kdfParallelism': user!['kdfParallelism'],
            'kdfSalt': user!['kdfSalt'],
            'kdfSaltSupported': true,
          }),
          200,
        );
      }

      if (request.method == 'POST' && path == '/identity/connect/token') {
        if (failLogin) {
          return http.Response(jsonEncode({'error': 'server_error'}), 500);
        }
        final form = Uri.splitQueryString(request.body);
        final email = (form['username'] ?? '').toLowerCase();
        final pwHash = form['password'] ?? '';
        final devId = form['deviceIdentifier'];
        if (devId != null && devId.isNotEmpty && devices.isNotEmpty) {
          devices[0]['deviceId'] = devId;
        }
        if (user == null ||
            user!['email'] != email ||
            user!['masterPasswordHash'] != pwHash) {
          return http.Response(
            jsonEncode({
              'error': 'invalid_grant',
              'error_description': 'Invalid email or master password',
            }),
            401,
          );
        }
        activeToken = 'jwt-${_seq++}';
        activeRefreshToken = 'rt-${_seq++}';
        return http.Response(
          jsonEncode({
            'access_token': activeToken,
            'refresh_token': activeRefreshToken,
            'expires_in': 3600,
            'token_type': 'Bearer',
            'Key': user!['key'],
            'Kdf': user!['kdf'],
            'KdfIterations': user!['kdfIterations'],
            'KdfMemory': user!['kdfMemory'],
            'KdfParallelism': user!['kdfParallelism'],
          }),
          200,
        );
      }

      // Authenticated endpoints
      final authHeader = request.headers['Authorization'];
      if (activeToken == null || authHeader != 'Bearer $activeToken') {
        return http.Response(jsonEncode({'error': 'unauthorized'}), 401);
      }

      if (request.method == 'POST' && path == '/api/accounts/logout') {
        final body = request.body.isNotEmpty
            ? jsonDecode(request.body) as Map<String, dynamic>
            : <String, dynamic>{};
        lastLogoutRefreshToken = body['refreshToken']?.toString();
        activeToken = null;
        activeRefreshToken = null;
        return http.Response(jsonEncode({'ok': true}), 200);
      }

      if (request.method == 'GET' && path == '/api/sync') {
        final since = request.url.queryParameters['since'];
        final isDelta = since != null && since.isNotEmpty;
        final outFolders = isDelta
            ? folders
                  .where(
                    (f) =>
                        (f['revisionDate']?.toString() ?? '').compareTo(since) >
                        0,
                  )
                  .toList()
            : folders;
        final outCiphers = isDelta
            ? ciphers
                  .where(
                    (c) =>
                        (c['revisionDate']?.toString() ?? '').compareTo(since) >
                        0,
                  )
                  .toList()
            : ciphers;
        return http.Response(
          jsonEncode({
            'object': 'sync',
            'delta': isDelta,
            'serverRevisionDate': DateTime.now().toUtc().toIso8601String(),
            'folders': outFolders,
            'ciphers': outCiphers,
            'hardDeletedCipherIds': deletedCipherIds,
            'hardDeletedFolderIds': const <String>[],
          }),
          200,
        );
      }

      if (request.method == 'POST' && path == '/api/folders') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final name = body['name']?.toString() ?? '';
        expect(_cipherStringRe.hasMatch(name), isTrue);
        final folder = {
          'id':
              '00000000-0000-4000-8000-${(_seq++).toString().padLeft(12, '0')}',
          'name': name,
          'revisionDate': DateTime.now().toUtc().toIso8601String(),
        };
        folders.add(folder);
        return http.Response(jsonEncode(folder), 200);
      }

      if (request.method == 'POST' && path == '/api/ciphers') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(_cipherStringRe.hasMatch(body['name'].toString()), isTrue);
        final login = body['login'] as Map<String, dynamic>?;
        if (login?['password'] != null) {
          expect(
            _cipherStringRe.hasMatch(login!['password'].toString()),
            isTrue,
          );
        }
        final cipher = {
          ...body,
          'id':
              '11111111-1111-4111-8111-${(_seq++).toString().padLeft(12, '0')}',
          'revisionDate': '2026-12-15T10:00:0${_seq}Z',
          'deletedDate': null,
        };
        ciphers.add(cipher);
        return http.Response(jsonEncode(cipher), 200);
      }

      if (request.method == 'PUT' &&
          path.startsWith('/api/ciphers/') &&
          !path.endsWith('/delete') &&
          !path.endsWith('/restore')) {
        final id = path.split('/').last;
        final idx = ciphers.indexWhere((c) => c['id'] == id);
        if (idx < 0) return http.Response('{}', 404);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final expectedRev = body['expectedRevisionDate']?.toString();
        final currentRev = ciphers[idx]['revisionDate']?.toString();
        if (expectedRev != null && expectedRev != currentRev) {
          return http.Response(
            jsonEncode({
              'cipherId': id,
              'serverRevisionDate': currentRev,
              'serverCipher': ciphers[idx],
            }),
            409,
          );
        }
        final updated = {
          ...body,
          'id': id,
          'revisionDate': '2026-12-15T11:00:0${_seq++}Z',
          'deletedDate': ciphers[idx]['deletedDate'],
        };
        ciphers[idx] = updated;
        return http.Response(jsonEncode(updated), 200);
      }

      if (request.method == 'PUT' && path.endsWith('/delete')) {
        final id = path.split('/')[3];
        final idx = ciphers.indexWhere((c) => c['id'] == id);
        if (idx < 0) return http.Response('{}', 404);
        ciphers[idx]['deletedDate'] = DateTime.now().toUtc().toIso8601String();
        return http.Response(jsonEncode({'ok': true}), 200);
      }

      if (request.method == 'PUT' && path.endsWith('/restore')) {
        final id = path.split('/')[3];
        final idx = ciphers.indexWhere((c) => c['id'] == id);
        if (idx < 0) return http.Response('{}', 404);
        ciphers[idx]['deletedDate'] = null;
        return http.Response(jsonEncode({'ok': true}), 200);
      }

      if (request.method == 'DELETE' && path.startsWith('/api/ciphers/')) {
        final id = path.split('/').last;
        ciphers.removeWhere((c) => c['id'] == id);
        deletedCipherIds.add(id);
        return http.Response(jsonEncode({'ok': true}), 200);
      }

      if (request.method == 'POST' && path == '/api/accounts/recovery-kit') {
        if (failRecoveryKit) {
          return http.Response(
            jsonEncode({
              'error': 'server_error',
              'message': 'Recovery kit failed',
            }),
            500,
          );
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['masterPasswordHash'], user!['masterPasswordHash']);
        expect(
          _cipherStringRe.hasMatch(body['recoveryEncryptedKey'].toString()),
          isTrue,
        );
        expect(
          body['recoverySalt'].toString().length,
          greaterThanOrEqualTo(16),
        );
        expect(
          body['recoveryVerifier'].toString().length,
          greaterThanOrEqualTo(32),
        );
        recoveryKit = body;
        return http.Response(jsonEncode({'ok': true, 'configured': true}), 200);
      }

      if (request.method == 'POST' && path == '/api/accounts/password') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['masterPasswordHash'] != user!['masterPasswordHash']) {
          return http.Response(
            jsonEncode({
              'error': 'invalid_password',
              'message': 'Current master password is incorrect',
            }),
            400,
          );
        }
        expect(_cipherStringRe.hasMatch(body['key'].toString()), isTrue);
        user!['masterPasswordHash'] = body['newMasterPasswordHash'];
        user!['key'] = body['key'];
        if (body['kdfSalt'] != null) {
          user!['kdfSalt'] = body['kdfSalt'];
        }
        user!['kdf'] = 1;
        user!['kdfIterations'] = 3;
        user!['kdfMemory'] = 64;
        user!['kdfParallelism'] = 4;
        activeToken = null; // Rotated security_stamp invalidates old JWT
        return http.Response(jsonEncode({'ok': true}), 200);
      }

      if (request.method == 'GET' && path == '/api/accounts/devices') {
        return http.Response(
          jsonEncode({'object': 'list', 'data': devices}),
          200,
        );
      }

      if (request.method == 'DELETE' &&
          path.startsWith('/api/accounts/devices/')) {
        final sessionId = path.split('/').last;
        devices.removeWhere((d) => d['sessionId'] == sessionId);
        return http.Response(jsonEncode({'ok': true}), 200);
      }

      if (request.method == 'GET' &&
          path == '/api/directories/security-index') {
        const etag = '"sec-idx-v1"';
        if (request.headers['If-None-Match'] == etag) {
          return http.Response('', 304, headers: {'etag': etag});
        }
        return http.Response(
          jsonEncode({
            'passkeys': {
              'domains': ['github.com', 'google.com'],
            },
            'tfa': {
              'domains': ['github.com'],
            },
          }),
          200,
          headers: {'etag': etag},
        );
      }

      if (request.method == 'GET' &&
          path.startsWith('/api/watchtower/pwned-range/')) {
        final prefix5 = path.split('/').last.toUpperCase();
        pwnedPrefixesRequested.add(prefix5);
        // SHA-1("password") = 5BAA61E4C9B93F3F0682250B6CF8331B7EE68FD8
        if (prefix5 == '5BAA6') {
          return http.Response(
            '1E4C9B93F3F0682250B6CF8331B7EE68FD8:99999\r\n',
            200,
          );
        }
        return http.Response('00000000000000000000000000000000000:0\r\n', 200);
      }

      if (request.method == 'GET' &&
          path == '/api/watchtower/phishing-domains') {
        phishingListRequests++;
        // Privacy: generic list download only — no vault domain,
        // URL, password, or hash may ride along in the request.
        expect(request.url.query, isEmpty);
        expect(request.body, isEmpty);
        final domains = StringBuffer('phish-example.com\n');
        for (var i = 0; i < 10000; i++) {
          domains.writeln('phish$i.example.invalid');
        }
        return http.Response(
          domains.toString(),
          200,
          headers: {'x-phishing-count': '10001'},
        );
      }

      if (request.method == 'GET' && path == '/api/openvault/safe/config') {
        if (safeConfig == null) {
          return http.Response(jsonEncode({'configured': false}), 200);
        }
        return http.Response(
          jsonEncode({'configured': true, ...safeConfig!}),
          200,
        );
      }

      if (request.method == 'POST' && path == '/api/openvault/safe/setup') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(
          _cipherStringRe.hasMatch(body['passcodeEncryptedSafeKey'].toString()),
          isTrue,
        );
        expect(
          _cipherStringRe.hasMatch(body['recoveryEncryptedSafeKey'].toString()),
          isTrue,
        );
        safeConfig = body;
        return http.Response(jsonEncode({'ok': true, 'configured': true}), 200);
      }

      if (request.method == 'GET' && path == '/api/openvault/safe/folders') {
        return http.Response(jsonEncode({'folders': safeFolders}), 200);
      }

      if (request.method == 'POST' && path == '/api/openvault/safe/folders') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(
          _cipherStringRe.hasMatch(body['encryptedMetadata'].toString()),
          isTrue,
        );
        final existing = safeFolders.where((f) => f['id'] == body['id']);
        if (existing.isNotEmpty) {
          return http.Response(jsonEncode(existing.first), 200);
        }
        final folder = {
          'id': body['id'] ?? 'safe-folder-${_seq++}',
          'encryptedMetadata': body['encryptedMetadata'],
          'createdAt': '2026-12-16T00:00:00Z',
          'updatedAt': '2026-12-16T00:00:00Z',
        };
        safeFolders.add(folder);
        return http.Response(jsonEncode(folder), 201);
      }

      if (request.method == 'PUT' &&
          path.startsWith('/api/openvault/safe/folders/')) {
        final id = path.split('/').last;
        final idx = safeFolders.indexWhere((f) => f['id'] == id);
        if (idx < 0) return http.Response('{}', 404);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(
          _cipherStringRe.hasMatch(body['encryptedMetadata'].toString()),
          isTrue,
        );
        safeFolders[idx]['encryptedMetadata'] = body['encryptedMetadata'];
        return http.Response(jsonEncode(safeFolders[idx]), 200);
      }

      if (request.method == 'DELETE' &&
          path.startsWith('/api/openvault/safe/folders/')) {
        final id = path.split('/').last;
        final before = safeFolders.length;
        safeFolders.removeWhere((f) => f['id'] == id);
        if (safeFolders.length == before) {
          return http.Response('{}', 404);
        }
        return http.Response('', 204);
      }

      if (request.method == 'GET' && path == '/api/openvault/safe/labels') {
        return http.Response(jsonEncode({'labels': safeLabels}), 200);
      }

      if (request.method == 'POST' && path == '/api/openvault/safe/labels') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(
          _cipherStringRe.hasMatch(body['encryptedMetadata'].toString()),
          isTrue,
        );
        final existing = safeLabels.where((f) => f['id'] == body['id']);
        if (existing.isNotEmpty) {
          return http.Response(jsonEncode(existing.first), 200);
        }
        final label = {
          'id': body['id'] ?? 'safe-label-${_seq++}',
          'encryptedMetadata': body['encryptedMetadata'],
          'createdAt': '2026-12-16T00:00:00Z',
          'updatedAt': '2026-12-16T00:00:00Z',
        };
        safeLabels.add(label);
        return http.Response(jsonEncode(label), 201);
      }

      if (request.method == 'PUT' &&
          path.startsWith('/api/openvault/safe/labels/')) {
        final id = path.split('/').last;
        final idx = safeLabels.indexWhere((f) => f['id'] == id);
        if (idx < 0) return http.Response('{}', 404);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(
          _cipherStringRe.hasMatch(body['encryptedMetadata'].toString()),
          isTrue,
        );
        safeLabels[idx]['encryptedMetadata'] = body['encryptedMetadata'];
        return http.Response(jsonEncode(safeLabels[idx]), 200);
      }

      if (request.method == 'DELETE' &&
          path.startsWith('/api/openvault/safe/labels/')) {
        final id = path.split('/').last;
        final before = safeLabels.length;
        safeLabels.removeWhere((f) => f['id'] == id);
        if (safeLabels.length == before) {
          return http.Response('{}', 404);
        }
        return http.Response('', 204);
      }

      if (path == '/api/openvault/safe/preferences') {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({'preferences': safePreferences}),
            200,
          );
        }
        if (request.method == 'PUT') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(
            _cipherStringRe.hasMatch(body['encryptedMetadata'].toString()),
            isTrue,
          );
          safePreferences = {
            'encryptedMetadata': body['encryptedMetadata'],
            'revisionDate': '2026-12-16T00:00:00Z',
          };
          return http.Response(
            jsonEncode({'preferences': safePreferences}),
            200,
          );
        }
      }

      if (request.method == 'PUT' &&
          path.startsWith('/api/openvault/safe/items/') &&
          !path.endsWith('/blob')) {
        final id = path.split('/').last;
        final idx = safeItems.indexWhere((i) => i['id'] == id);
        if (idx < 0) return http.Response('{}', 404);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(
          _cipherStringRe.hasMatch(body['encryptedMetadata'].toString()),
          isTrue,
        );
        safeItems[idx]['encryptedMetadata'] = body['encryptedMetadata'];
        safeItems[idx]['category'] = body['category'];
        safeItems[idx]['favorite'] = body['favorite'] == true;
        return http.Response(jsonEncode(safeItems[idx]), 200);
      }

      if (request.method == 'GET' && path == '/api/openvault/safe/items') {
        return http.Response(jsonEncode({'items': safeItems}), 200);
      }

      if (request.method == 'POST' && path == '/api/openvault/safe/items') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(
          _cipherStringRe.hasMatch(body['encryptedMetadata'].toString()),
          isTrue,
        );
        final item = {
          'id': 'safe-id-${_seq++}',
          'category': body['category'],
          'encryptedMetadata': body['encryptedMetadata'],
          'favorite': body['favorite'] == true,
          'blobBytes': 0,
          'createdAt': '2026-12-16T00:00:00Z',
        };
        safeItems.add(item);
        return http.Response(jsonEncode(item), 200);
      }

      if (request.method == 'PUT' &&
          path.endsWith('/blob') &&
          path.startsWith('/api/openvault/safe/items/')) {
        if (failSafeBlobUpload) {
          return http.Response(jsonEncode({'error': 'r2_error'}), 500);
        }
        final id = path.split('/')[5];
        safeBlobs[id] = Uint8List.fromList(request.bodyBytes);
        final idx = safeItems.indexWhere((i) => i['id'] == id);
        if (idx >= 0) {
          safeItems[idx]['blobBytes'] = request.bodyBytes.length;
        }
        return http.Response(
          jsonEncode({'ok': true, 'blobBytes': request.bodyBytes.length}),
          200,
        );
      }

      if (request.method == 'GET' &&
          path.endsWith('/blob') &&
          path.startsWith('/api/openvault/safe/items/')) {
        final id = path.split('/')[5];
        final bytes = safeBlobs[id];
        if (bytes == null) return http.Response('{}', 404);
        return http.Response.bytes(bytes, 200);
      }

      if (request.method == 'DELETE' &&
          path.startsWith('/api/openvault/safe/items/')) {
        final id = path.split('/').last;
        safeItems.removeWhere((i) => i['id'] == id);
        safeBlobs.remove(id);
        return http.Response(jsonEncode({'ok': true}), 200);
      }

      return http.Response(jsonEncode({'error': 'not_found'}), 404);
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    RustCryptoBridge.instance = RustCryptoBridge(
      explicitLibraryPath: _resolveRustDllPath(),
    );
    // Vault+ metadata cache/outbox persist encrypted files under the
    // app-support directory; point path_provider at a throwaway temp
    // dir so the durable outbox behaves as on device.
    final supportDir = await Directory.systemTemp.createTemp(
      'ov_backend_test_support_',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => supportDir.path,
        );
    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
      if (await supportDir.exists()) {
        await supportDir.delete(recursive: true);
      }
    });
  });

  test(
    'kDefaultServerUrl is config-driven with no private production domain',
    () {
      expect(kDefaultServerUrl, 'http://127.0.0.1:8787');
      expect(isRemoteServerUrl(kDefaultServerUrl), isTrue);
      expect(isRemoteServerUrl('local'), isFalse);
      expect(isRemoteServerUrl(''), isFalse);
    },
  );

  test('Phase 4 E2EE backend lifecycle: register -> lock/unlock -> signIn -> sync -> CRUD + 409 conflict -> logout', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState();
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);
    final vault = container.read(vaultStateProvider.notifier);

    // 1. Register against remote backend (sends Type 2 protected key + kdfSalt, logs in)
    final registered = await auth.registerAccount(
      serverUrl: 'http://127.0.0.1:8787',
      email: 'test.e2ee@example.org',
      masterPassword: 'TestMasterPassword!99',
      displayName: 'Test User',
    );
    expect(
      registered,
      isTrue,
      reason: container.read(authStateProvider).lastError,
    );
    expect(auth.isRemoteAuthenticated, isTrue);

    // 2. Create E2EE folder & cipher (server sees only CipherStrings)
    final folder = await vault.syncCreateFolder('Work Accounts');
    expect(folder, isNotNull);
    expect(folder!.name, 'Work Accounts');

    final created = await vault.syncUpsertItem(
      VaultItem(
        id: '',
        kind: VaultItemKind.login,
        name: 'Portal Test',
        folderId: folder.id,
        username: 'tester@example.org',
        password: 'PlaintextOnlyInClient!42',
        uris: ['https://portal.example.org'],
        notes: 'Secret note',
      ),
    );
    expect(created, isNotNull);
    expect(created!.id, isNotEmpty);
    expect(
      jsonEncode(backend.ciphers).contains('PlaintextOnlyInClient!42'),
      isFalse,
    );

    // 3. Update cipher, then simulate stale revisionDate -> 409 conflict
    final updated = await vault.syncUpsertItem(
      created.copyWith(password: 'UpdatedSecret!43'),
    );
    expect(updated, isNotNull);
    expect(updated!.password, 'UpdatedSecret!43');

    final conflictRes = await vault.syncUpsertItem(
      created.copyWith(password: 'StaleEdit!44'),
    );
    expect(conflictRes, isNull);
    expect(container.read(vaultStateProvider).pendingConflicts, hasLength(1));
    expect(container.read(vaultStateProvider).syncStatus, 'Conflict (409)');

    // 4. Soft delete, restore, permanent purge
    expect(await vault.syncSoftDelete(updated.id), isTrue);
    expect(container.read(vaultStateProvider).trashedItems, hasLength(1));
    expect(await vault.syncRestore(updated.id), isTrue);
    expect(container.read(vaultStateProvider).activeItems, hasLength(1));

    // 5. Sign out wipes RAM keys, then sign in from scratch & sync decrypts everything
    await auth.signOut();
    expect(container.read(authStateProvider).isAuthenticated, isFalse);
    expect(container.read(vaultStateProvider).items, isEmpty);

    final signedIn = await auth.signIn(
      serverUrl: 'http://127.0.0.1:8787',
      email: 'test.e2ee@example.org',
      masterPassword: 'TestMasterPassword!99',
    );
    expect(
      signedIn,
      isTrue,
      reason: container.read(authStateProvider).lastError,
    );
    expect(
      container.read(vaultStateProvider).folders.first.name,
      'Work Accounts',
    );
    expect(
      container.read(vaultStateProvider).activeItems.first.password,
      'UpdatedSecret!43',
    );

    // 6. Lock & unlock with master password re-unwraps userKeyB64 cleanly
    auth.lockVault();
    expect(container.read(authStateProvider).isUnlocked, isFalse);
    expect(await auth.unlockWithMasterPassword('WrongPassword!1'), isFalse);
    expect(
      await auth.unlockWithMasterPassword('TestMasterPassword!99'),
      isTrue,
    );
    expect(container.read(vaultStateProvider).activeItems, hasLength(1));

    // 7. Purge permanently
    expect(await vault.syncPurge(updated.id), isTrue);
    expect(container.read(vaultStateProvider).items, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Favorite rapid toggle is optimistic, coalesced, no self-409', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState();
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);
    final auth = container.read(authStateProvider.notifier);
    final vault = container.read(vaultStateProvider.notifier);
    expect(
      await auth.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'favorite@example.org',
        masterPassword: 'StrongPassword!1',
      ),
      isTrue,
    );
    final created = await vault.syncUpsertItem(
      const VaultItem(
        id: '',
        kind: VaultItemKind.login,
        name: 'Favorite Rapid',
        username: 'fav@example.org',
        password: 'Secret!123',
      ),
    );
    expect(created, isNotNull);
    final id = created!.id;
    Future<void> settle() async {
      for (var i = 0; i < 100; i++) {
        if (container.read(vaultStateProvider).pendingSyncItemIds.isEmpty) {
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    bool localFav() => container.read(vaultStateProvider).items.single.favorite;
    bool serverFav() => backend.ciphers.single['favorite'] == true;

    // Odd rapid taps: immediate UI, final state true, no conflict.
    final taps = [
      vault.syncToggleFavorite(id),
      vault.syncToggleFavorite(id),
      vault.syncToggleFavorite(id),
    ];
    expect(localFav(), isTrue, reason: 'star flips before network settles');
    expect(await Future.wait(taps), everyElement(isTrue));
    await settle();
    expect(localFav(), isTrue);
    expect(serverFav(), isTrue);
    expect(container.read(vaultStateProvider).pendingConflicts, isEmpty);

    // One more tap makes an even total from the start: back to false.
    expect(await vault.syncToggleFavorite(id), isTrue);
    expect(localFav(), isFalse);
    await settle();
    expect(serverFav(), isFalse);
    expect(container.read(vaultStateProvider).pendingConflicts, isEmpty);

    // Offline: optimistic state stays, queued, then syncs on reconnect.
    backend.offline = true;
    expect(await vault.syncToggleFavorite(id), isTrue);
    expect(localFav(), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(vaultStateProvider).pendingSyncItemIds, contains(id));
    expect(container.read(vaultStateProvider).pendingConflicts, isEmpty);
    backend.offline = false;
    await vault.flushItemOutbox();
    await settle();
    expect(serverFav(), isTrue);

    // Server failure: no revert, no conflict, retry succeeds.
    backend.returnNonJson502 = true;
    expect(await vault.syncToggleFavorite(id), isTrue);
    expect(localFav(), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(localFav(), isFalse);
    expect(container.read(vaultStateProvider).pendingConflicts, isEmpty);
    backend.returnNonJson502 = false;
    await vault.flushItemOutbox();
    await settle();
    expect(serverFav(), isFalse);
    expect(container.read(vaultStateProvider).pendingConflicts, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Phase 4 honest error handling: offline, 403 signup_disabled, 401 bad login, and sync failure never fake success', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState();
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);
    final vault = container.read(vaultStateProvider.notifier);

    // 1. Offline server fails honestly
    backend.offline = true;
    final offlineReg = await auth.registerAccount(
      serverUrl: 'http://127.0.0.1:8787',
      email: 'offline@example.org',
      masterPassword: 'StrongPassword!1',
    );
    expect(offlineReg, isFalse);
    expect(container.read(authStateProvider).isAuthenticated, isFalse);
    expect(container.read(authStateProvider).lastError, isNotEmpty);

    // 2. 403 signup_disabled fails honestly
    backend.offline = false;
    backend.signupDisabled = true;
    final disabledReg = await auth.registerAccount(
      serverUrl: 'http://127.0.0.1:8787',
      email: 'disabled@example.org',
      masterPassword: 'StrongPassword!1',
    );
    expect(disabledReg, isFalse);
    expect(container.read(authStateProvider).isAuthenticated, isFalse);
    expect(container.read(authStateProvider).lastError, contains('403'));

    // 3. 401 bad login fails honestly
    final badLogin = await auth.signIn(
      serverUrl: 'http://127.0.0.1:8787',
      email: 'nobody@example.org',
      masterPassword: 'WrongPassword!1',
    );
    expect(badLogin, isFalse);
    expect(container.read(authStateProvider).isAuthenticated, isFalse);
    // Plain user-facing error: no HTTP status / server jargon leaks.
    expect(
      container.read(authStateProvider).lastError,
      'Tên đăng nhập/email hoặc mật khẩu không đúng.',
    );
    expect(container.read(authStateProvider).lastError, isNot(contains('401')));

    // 4. Register valid user, then go offline -> triggerSyncNow() returns false with error status
    backend.signupDisabled = false;
    expect(
      await auth.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'real@example.org',
        masterPassword: 'StrongPassword!1',
      ),
      isTrue,
    );
    backend.offline = true;
    final syncOk = await vault.triggerSyncNow();
    expect(syncOk, isFalse);
    expect(
      container.read(vaultStateProvider).syncStatus,
      startsWith('Sync error:'),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'Backend review regression 1: TLS enforcement and empty release default',
    () async {
      expect(defaultServerUrl(releaseMode: true), isEmpty);
      expect(defaultServerUrl(releaseMode: false), 'http://127.0.0.1:8787');
      expect(isAllowedRemoteServerUrl('http://vault.example.com'), isFalse);
      expect(
        isAllowedRemoteServerUrl('http://127.0.0.1:8787', releaseMode: true),
        isFalse,
      );
      expect(
        isAllowedRemoteServerUrl('http://127.0.0.1:8787', releaseMode: false),
        isTrue,
      );
      expect(
        isAllowedRemoteServerUrl(
          'https://vault.example.com',
          releaseMode: true,
        ),
        isTrue,
      );

      SharedPreferences.setMockInitialValues({});
      final backend = _FakeBackendState();
      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(backend.buildClient()),
        ],
      );
      addTearDown(container.dispose);

      final auth = container.read(authStateProvider.notifier);
      final ok = await auth.signIn(
        serverUrl: 'http://vault.example.com',
        email: 'user@example.org',
        masterPassword: 'StrongPassword!1',
      );
      expect(ok, isFalse);
      expect(
        container.read(authStateProvider).lastError,
        contains('HTTPS is required'),
      );
    },
  );

  test('Backend review regression 2 & 3: cold-restart fail-closed unlock, no silent local fallback, and preserve fido2Credentials + passwordHistory', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState();
    final client = backend.buildClient();

    // Seed remote account + cipher with fido2Credentials and passwordHistory
    final c1 = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(client)],
    );
    addTearDown(c1.dispose);
    final auth1 = c1.read(authStateProvider.notifier);
    final vault1 = c1.read(vaultStateProvider.notifier);
    expect(
      await auth1.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'cold.restart@example.org',
        masterPassword: 'ColdRestartPassword!1',
      ),
      isTrue,
    );
    final created = await vault1.syncUpsertItem(
      const VaultItem(
        id: '',
        kind: VaultItemKind.login,
        name: 'Passkey Site',
        username: 'cold@example.org',
        password: 'InitialPassword!1',
        uris: ['https://passkey.example.org'],
      ),
    );
    expect(created, isNotNull);

    // Inject fido2Credentials & passwordHistory on server cipher (as created by Extension/WebAuthn)
    final bridge = RustCryptoBridge.instance;
    final key = auth1.userKeyB64!;
    backend.ciphers[0]['login']['fido2Credentials'] = [
      {
        'credentialId': bridge.encryptString('cred-abc', key),
        'keyType': bridge.encryptString('public-key', key),
        'keyAlgorithm': bridge.encryptString('ES256', key),
        'keyCurve': bridge.encryptString('P-256', key),
        'keyValue': bridge.encryptString('pem-pub', key),
        'rpId': bridge.encryptString('passkey.example.org', key),
        'userName': bridge.encryptString('cold@example.org', key),
        'counter': bridge.encryptString('0', key),
        'discoverable': bridge.encryptString('true', key),
        'creationDate': '2026-12-15T10:00:00Z',
      },
    ];
    backend.ciphers[0]['passwordHistory'] = [
      {
        'password': bridge.encryptString('OlderPassword!0', key),
        'lastUsedDate': '2026-12-01T10:00:00Z',
      },
    ];

    // Simulate cold restart (new ProviderContainer, SharedPreferences still has ov_authenticated=true, no RAM verifier/token)
    SharedPreferences.setMockInitialValues({
      'ov_authenticated': true,
      'ov_server_url': 'http://127.0.0.1:8787',
      'ov_email': 'cold.restart@example.org',
    });
    final c2 = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(client)],
    );
    addTearDown(c2.dispose);
    final auth2 = c2.read(authStateProvider.notifier);
    final vault2 = c2.read(vaultStateProvider.notifier);

    // Wrong password must fail closed (never accept arbitrary password!)
    expect(await auth2.unlockWithMasterPassword('AnyWrongPassword'), isFalse);
    expect(c2.read(authStateProvider).isUnlocked, isFalse);

    // Unauthenticated remote syncUpsertItem must fail closed (never silently save to RAM)
    final unauthSave = await vault2.syncUpsertItem(
      const VaultItem(id: '', kind: VaultItemKind.login, name: 'ShouldFail'),
    );
    expect(unauthSave, isNull);
    expect(c2.read(vaultStateProvider).syncStatus, contains('Session expired'));

    // Correct password re-authenticates via backend and syncs cipher + passkey
    expect(
      await auth2.unlockWithMasterPassword('ColdRestartPassword!1'),
      isTrue,
    );
    expect(c2.read(vaultStateProvider).activeItems, hasLength(1));
    final syncedItem = c2.read(vaultStateProvider).activeItems.first;
    expect(syncedItem.passkeys, hasLength(1));

    // Editing synced item preserves fido2Credentials and passwordHistory on server
    final edited = await vault2.syncUpsertItem(
      syncedItem.copyWith(notes: 'Updated notes'),
    );
    expect(edited, isNotNull);
    expect(backend.ciphers[0]['login']['fido2Credentials'], hasLength(1));
    expect(backend.ciphers[0]['passwordHistory'], hasLength(1));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Backend review regression 4: logout revokes refresh token and wipes secrets, clipboard, and autofill snapshot', () async {
    SharedPreferences.setMockInitialValues({});
    final nativeCalls = <MethodCall>[];
    const nativeChannel = MethodChannel('io.openvault.app/native');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async {
          nativeCalls.add(call);
          return true;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => null,
        );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(nativeChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final backend = _FakeBackendState();
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);
    expect(
      await auth.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'wipe.user@example.org',
        masterPassword: 'WipePassword!1',
        displayName: 'Wipe User',
      ),
      isTrue,
    );
    final expectedRt = auth.api.refreshToken;
    expect(expectedRt, isNotEmpty);

    await container
        .read(clipboardCountdownProvider.notifier)
        .copySensitive(label: 'Secret', value: 'TopSecretClipboardValue');
    container
        .read(appSettingsProvider.notifier)
        .addLocalBackup('{"format":"ovbk-v1"}');
    container
        .read(vaultStateProvider.notifier)
        .recordSearchQuery('secret-search');

    await auth.signOut();

    expect(backend.lastLogoutRefreshToken, expectedRt);
    expect(auth.api.accessToken, isNull);
    expect(auth.api.refreshToken, isNull);
    expect(container.read(authStateProvider).recoveryKitCode, isNull);
    expect(container.read(authStateProvider).email, isEmpty);
    expect(container.read(appSettingsProvider).localBackups, isEmpty);
    expect(container.read(vaultStateProvider).recentSearches, isEmpty);
    expect(container.read(clipboardCountdownProvider).isActive, isFalse);
    final syncCall = nativeCalls.lastWhere(
      (c) => c.method == 'syncAutofillSnapshot',
    );
    expect(
      jsonDecode((syncCall.arguments as Map)['entriesJson'] as String),
      isEmpty,
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Backend review regression 5: non-JSON 502 returns ApiException and timeout throws TimeoutException', () async {
    final backend = _FakeBackendState()..returnNonJson502 = true;
    final api = OpenVaultApiClient(
      baseUrl: 'https://vault.example.com',
      httpClient: backend.buildClient(),
      timeout: const Duration(milliseconds: 80),
    );

    await expectLater(
      api.prelogin('a@example.org'),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 502),
      ),
    );

    backend.returnNonJson502 = false;
    backend.artificialDelay = const Duration(milliseconds: 250);
    await expectLater(
      api.prelogin('a@example.org'),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('Remaining backend 1 & 2: Recovery Kit uploaded on register (fails honestly on 500) + remote changeMasterPassword rotates KDF salt and JWT', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState()..failRecoveryKit = true;
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);

    // Recovery kit upload failure fails registration honestly
    final regFail = await auth.registerAccount(
      serverUrl: 'http://127.0.0.1:8787',
      email: 'rk@example.org',
      masterPassword: 'OldMaster!Password1',
    );
    expect(regFail, isFalse);
    expect(container.read(authStateProvider).isAuthenticated, isFalse);
    expect(container.read(authStateProvider).lastError, contains('500'));

    // Succeeds when recovery-kit endpoint succeeds
    backend.failRecoveryKit = false;
    expect(
      await auth.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'rk@example.org',
        masterPassword: 'OldMaster!Password1',
      ),
      isTrue,
    );
    expect(backend.recoveryKit, isNotNull);

    // Remote changeMasterPassword fails with wrong current password, succeeds with right one
    expect(
      await auth.changeMasterPassword(
        currentPassword: 'WrongCurrent!1',
        newPassword: 'NewMaster!Password2',
      ),
      isFalse,
    );
    final oldToken = auth.api.accessToken;
    expect(
      await auth.changeMasterPassword(
        currentPassword: 'OldMaster!Password1',
        newPassword: 'NewMaster!Password2',
      ),
      isTrue,
      reason: container.read(authStateProvider).lastError,
    );
    expect(auth.api.accessToken, isNot(oldToken));

    // Lock + unlock with new password works; old password rejected
    auth.lockVault();
    expect(await auth.unlockWithMasterPassword('OldMaster!Password1'), isFalse);
    expect(await auth.unlockWithMasterPassword('NewMaster!Password2'), isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Remaining backend 3 & 4: device list/revoke + Watchtower HIBP k-anonymity proxy & security-index ETag', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState();
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);
    final vault = container.read(vaultStateProvider.notifier);
    expect(
      await auth.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'wt@example.org',
        masterPassword: 'WatchtowerMaster!1',
      ),
      isTrue,
    );

    // Devices list & revoke
    expect(await vault.refreshDevices(), isTrue);
    expect(container.read(vaultStateProvider).devices, hasLength(2));
    expect(await vault.syncRevokeDevice('sess-2'), isTrue);
    expect(container.read(vaultStateProvider).devices, hasLength(1));

    // Seed breached login ("password") and strong login
    await vault.syncUpsertItem(
      const VaultItem(
        id: '',
        kind: VaultItemKind.login,
        name: 'Breached Login',
        username: 'u@example.org',
        password: 'password',
        uris: ['https://github.com'],
      ),
    );

    // Watchtower remote scan uses 5-char SHA-1 prefix 5BAA6 + fetches security-index
    final scan1 = await vault.scanWatchtowerRemote();
    expect(scan1.ok, isTrue, reason: scan1.error);
    expect(scan1.breachedCount, 1);
    expect(scan1.phishingCount, 0);
    expect(scan1.indexDomains, 3);
    expect(backend.pwnedPrefixesRequested, {'5BAA6'});
    expect(backend.phishingListRequests, 1);

    final summary = vault.computeWatchtower();
    expect(summary.breachedCount, 1);
    expect(
      summary.findings.any(
        (f) => f.kind == WatchtowerIssueKind.breachedPassword,
      ),
      isTrue,
    );

    // Second scan hits ETag 304 and reports offline error honestly when server drops
    final scan2 = await vault.scanWatchtowerRemote();
    expect(scan2.ok, isTrue, reason: scan2.error);
    expect(backend.phishingListRequests, 2);

    backend.offline = true;
    final scanOffline = await vault.scanWatchtowerRemote();
    expect(scanOffline.ok, isFalse);
    expect(scanOffline.error, isNotEmpty);
    expect(await vault.refreshDevices(), isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Remaining backend 5: Vault+ setup, OVSF R2 upload, sync, and download round-trip with zero plaintext leak', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState();
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);
    final vp = container.read(vaultPlusStateProvider.notifier);
    expect(
      await auth.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'safe@example.org',
        masterPassword: 'SafeMasterPassword!1',
      ),
      isTrue,
    );

    expect(await vp.setupPassphrase('VaultPlus!Passphrase99'), isTrue);
    expect(backend.safeConfig, isNotNull);

    final plainBytes = Uint8List.fromList(
      utf8.encode('SECRET-PASSPORT-SCAN-BYTES'),
    );
    final uploaded = await vp.uploadEncryptedDocumentRemote(
      title: 'Passport Scan',
      mimeType: 'application/pdf',
      plainBytes: plainBytes,
      category: 'passport',
    );
    expect(
      uploaded,
      isNotNull,
      reason: container.read(vaultPlusStateProvider).lastError,
    );
    expect(backend.safeItems, hasLength(1));
    expect(jsonEncode(backend.safeItems).contains('Passport Scan'), isFalse);
    final rawBlob = backend.safeBlobs[uploaded!.id]!;
    expect(
      utf8
          .decode(rawBlob, allowMalformed: true)
          .contains('SECRET-PASSPORT-SCAN-BYTES'),
      isFalse,
    );

    expect(await vp.syncSafeFromServer(), isTrue);
    expect(
      container.read(vaultPlusStateProvider).documents.first.title,
      'Passport Scan',
    );
    // The built-in passport category label converts once into a real
    // user label attached to the document.
    expect(container.read(vaultPlusStateProvider).labels.map((l) => l.name), [
      'Hộ chiếu',
    ]);
    expect(
      container
          .read(vaultPlusStateProvider)
          .documents
          .first
          .labels
          .map((l) => l.name),
      ['Hộ chiếu'],
    );

    final downloaded = await vp.downloadEncryptedDocumentRemote(uploaded.id);
    expect(downloaded, equals(plainBytes));

    // Empty Vault+ folder persists server-side, encrypted only.
    // Creation is optimistic (durable encrypted outbox); the sync
    // flushes it to the server.
    expect(await vp.createFolder('Identity Scans'), 'Identity Scans');
    expect(await vp.syncSafeFromServer(), isTrue);
    expect(backend.safeFolders, hasLength(1));
    expect(jsonEncode(backend.safeFolders).contains('Identity Scans'), isFalse);
    expect(
      container.read(vaultPlusStateProvider).folders,
      contains('Identity Scans'),
    );

    // Rename the empty folder; selection follows.
    vp.setSelectedFolder('Identity Scans');
    expect(await vp.renameFolder('Identity Scans', 'ID Docs'), isTrue);
    expect(container.read(vaultPlusStateProvider).selectedFolder, 'ID Docs');
    expect(await vp.syncSafeFromServer(), isTrue);
    expect(container.read(vaultPlusStateProvider).folders, ['ID Docs']);

    // Move the document in and back out: the emptied folder stays.
    expect(await vp.moveDocumentToFolder(uploaded.id, 'ID Docs'), isTrue);
    expect(await vp.moveDocumentToFolder(uploaded.id, null), isTrue);
    expect(await vp.syncSafeFromServer(), isTrue);
    expect(container.read(vaultPlusStateProvider).folders, ['ID Docs']);
    expect(
      container.read(vaultPlusStateProvider).documents.first.folderId,
      isNull,
    );

    // Deleting the folder keeps the document (unfiled).
    expect(await vp.deleteFolder('ID Docs'), isTrue);
    expect(await vp.syncSafeFromServer(), isTrue);
    expect(backend.safeFolders, isEmpty);
    expect(container.read(vaultPlusStateProvider).folders, isEmpty);
    expect(container.read(vaultPlusStateProvider).documents, hasLength(1));

    // Labels: create empty, assign, filter, rename, reorder, delete.
    final label = await vp.createLabel('Quan trọng', 0xFFE11D48);
    expect(label, isNotNull);
    expect(await vp.syncSafeFromServer(), isTrue);
    // Converted 'Hộ chiếu' entity plus the new label.
    expect(backend.safeLabels, hasLength(2));
    expect(jsonEncode(backend.safeLabels).contains('Quan'), isFalse);
    expect(jsonEncode(backend.safePreferences).contains('Quan'), isFalse);
    expect(await vp.toggleDocumentLabel(uploaded.id, label!), isTrue);
    expect(await vp.syncSafeFromServer(), isTrue);
    var vpState = container.read(vaultPlusStateProvider);
    expect(vpState.labels.map((l) => l.name), ['Hộ chiếu', 'Quan trọng']);
    expect(vpState.documents.first.labels.map((l) => l.name), [
      'Hộ chiếu',
      'Quan trọng',
    ]);
    vp.setSelectedLabel('Quan trọng');
    expect(
      container.read(vaultPlusStateProvider).filteredDocuments,
      hasLength(1),
    );
    vp.setSelectedLabel(null);

    final second = await vp.createLabel('Du lịch', 0xFF0284C7);
    expect(second, isNotNull);
    final converted = container
        .read(vaultPlusStateProvider)
        .labels
        .singleWhere((l) => l.name == 'Hộ chiếu');
    expect(await vp.reorderLabels([second!, label, converted]), isTrue);
    expect(await vp.syncSafeFromServer(), isTrue);
    expect(container.read(vaultPlusStateProvider).labels.map((l) => l.name), [
      'Du lịch',
      'Quan trọng',
      'Hộ chiếu',
    ]);

    expect(await vp.renameLabel('Quan trọng', 'Ưu tiên', 0xFF7C3AED), isTrue);
    expect(await vp.syncSafeFromServer(), isTrue);
    vpState = container.read(vaultPlusStateProvider);
    expect(vpState.documents.first.labels.map((l) => l.name), [
      'Hộ chiếu',
      'Ưu tiên',
    ]);

    // Deleting a label removes assignments, never the document.
    vp.setSelectedLabel('Ưu tiên');
    expect(await vp.deleteLabel('Ưu tiên'), isTrue);
    expect(container.read(vaultPlusStateProvider).selectedLabel, isNull);
    expect(await vp.syncSafeFromServer(), isTrue);
    vpState = container.read(vaultPlusStateProvider);
    expect(vpState.documents, hasLength(1));
    expect(vpState.documents.first.labels.map((l) => l.name), ['Hộ chiếu']);
    expect(vpState.labels.map((l) => l.name), ['Du lịch', 'Hộ chiếu']);

    // Offline folder create is optimistic: shown immediately, queued
    // in the durable encrypted outbox (nothing reaches the server
    // yet), and flushed on reconnect.
    backend.offline = true;
    expect(await vp.createFolder('Offline Folder'), 'Offline Folder');
    expect(
      container.read(vaultPlusStateProvider).folders,
      contains('Offline Folder'),
    );
    expect(container.read(vaultPlusStateProvider).pendingMetadataSync, isTrue);
    expect(backend.safeFolders, isEmpty);
    backend.offline = false;
    expect(await vp.syncSafeFromServer(), isTrue);
    expect(backend.safeFolders, hasLength(1));
    expect(jsonEncode(backend.safeFolders).contains('Offline Folder'), isFalse);
    expect(
      container.read(vaultPlusStateProvider).folders,
      contains('Offline Folder'),
    );

    // Offline upload fails honestly
    backend.offline = true;
    final offlineUp = await vp.uploadEncryptedDocumentRemote(
      title: 'Offline Fail',
      mimeType: 'text/plain',
      plainBytes: plainBytes,
    );
    expect(offlineUp, isNull);
    expect(container.read(vaultPlusStateProvider).lastError, isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Review regression: Vault+ expired remote session fails closed, signOut wipes secrets, failed blob upload cleans up orphan', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState();
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);
    final vp = container.read(vaultPlusStateProvider.notifier);
    expect(
      await auth.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'vp-sec@example.org',
        masterPassword: 'SafeMasterPassword!1',
      ),
      isTrue,
    );
    expect(await vp.setupPassphrase('VaultPlus!Passphrase99'), isTrue);

    // Failed blob upload cleans up the created server item (no orphan 0-byte row)
    backend.failSafeBlobUpload = true;
    final failUp = await vp.uploadEncryptedDocumentRemote(
      title: 'Should Rollback',
      mimeType: 'application/pdf',
      plainBytes: Uint8List.fromList(utf8.encode('DATA')),
    );
    expect(failUp, isNull);
    expect(backend.safeItems, isEmpty);
    backend.failSafeBlobUpload = false;

    // Upload one real item, then expire remote token -> all remote Vault+ ops must fail closed
    final doc = await vp.uploadEncryptedDocumentRemote(
      title: 'Real Doc',
      mimeType: 'application/pdf',
      plainBytes: Uint8List.fromList(utf8.encode('REAL-BYTES')),
    );
    expect(doc, isNotNull);

    auth.api.setAccessToken(null);
    expect(await vp.setupPassphrase('AnotherPassphrase!99'), isFalse);
    expect(await vp.syncSafeFromServer(), isFalse);
    expect(
      await vp.uploadEncryptedDocumentRemote(
        title: 'Expired Fail',
        mimeType: 'text/plain',
        plainBytes: Uint8List.fromList(utf8.encode('X')),
      ),
      isNull,
    );
    expect(await vp.downloadEncryptedDocumentRemote(doc!.id), isNull);
    expect(await vp.syncDeleteDocument(doc.id), isFalse);
    expect(
      container.read(vaultPlusStateProvider).lastError,
      contains('Session expired'),
    );

    // Re-attach token, remote delete works, then signOut clears all Vault+ secrets/docs
    auth.api.setAccessToken(backend.activeToken);
    expect(await vp.syncDeleteDocument(doc.id), isTrue);
    expect(backend.safeItems, isEmpty);

    await auth.signOut();
    final afterSignOut = container.read(vaultPlusStateProvider);
    expect(afterSignOut.isConfigured, isFalse);
    expect(afterSignOut.isUnlocked, isFalse);
    expect(afterSignOut.documents, isEmpty);
    expect(afterSignOut.safeRecoveryCode, isNull);
    expect(await vp.unlockWithBiometrics(authenticated: true), isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Review regression: devices default empty, mark current via deviceIdentifier, remote revoke-all, Watchtower wipe & security-index', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState();
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);

    // Default devices list must be empty (no fake demo devices)
    expect(container.read(vaultStateProvider).devices, isEmpty);

    final auth = container.read(authStateProvider.notifier);
    final vault = container.read(vaultStateProvider.notifier);

    // Local-only Watchtower scan returns ranRemote: false
    final localScan = await vault.scanWatchtowerRemote();
    expect(localScan.ok, isTrue);
    expect(localScan.ranRemote, isFalse);

    expect(
      await auth.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'dev-wt@example.org',
        masterPassword: 'DevWatchtower!123',
      ),
      isTrue,
    );

    expect(await vault.refreshDevices(), isTrue);
    final devs = container.read(vaultStateProvider).devices;
    expect(devs, hasLength(2));
    expect(devs.singleWhere((d) => d.id == 'sess-1').isCurrent, isTrue);
    expect(devs.singleWhere((d) => d.id == 'sess-2').isCurrent, isFalse);

    expect(await vault.syncRevokeAllOtherDevices(), isTrue);
    expect(backend.devices.map((d) => d['sessionId']).toList(), ['sess-1']);
    expect(container.read(vaultStateProvider).devices, hasLength(1));

    // Watchtower uses security-index: github.com is in tfa & passkeys, example.com is not
    await vault.syncUpsertItem(
      const VaultItem(
        id: '',
        kind: VaultItemKind.login,
        name: 'GitHub',
        username: 'u',
        password: 'password',
        uris: ['https://github.com'],
      ),
    );
    await vault.syncUpsertItem(
      const VaultItem(
        id: '',
        kind: VaultItemKind.login,
        name: 'Example',
        username: 'u',
        password: 'StrongUnique!Password99',
        uris: ['https://example.com'],
      ),
    );
    final remoteScan = await vault.scanWatchtowerRemote();
    expect(remoteScan.ok, isTrue, reason: remoteScan.error);
    expect(remoteScan.ranRemote, isTrue);
    expect(remoteScan.phishingCount, 0);
    expect(backend.phishingListRequests, 1);
    final wt = vault.computeWatchtower();
    expect(wt.breachedCount, 1);
    expect(wt.missingTotpCount, 1); // Only github.com (in security-index)
    expect(wt.missingPasskeyCount, 1); // Only github.com (in security-index)

    // clearVault wipes breached IDs
    vault.clearVault();
    expect(vault.computeWatchtower().breachedCount, 0);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Review regression: changeMasterPassword atomic on re-login failure; recovery kit rollback & remote regenerate', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = _FakeBackendState()..failRecoveryKit = true;
    final container = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend.buildClient())],
    );
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);

    // Failed recovery-kit during registration rolls back tokens in RAM
    expect(
      await auth.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'rec-fail@example.org',
        masterPassword: 'MasterPassword!1',
      ),
      isFalse,
    );
    expect(auth.api.accessToken, isNull);
    expect(auth.api.refreshToken, isNull);

    // Register cleanly with a fresh backend state
    final backend2 = _FakeBackendState();
    final container2 = ProviderContainer(
      overrides: [httpClientProvider.overrideWithValue(backend2.buildClient())],
    );
    addTearDown(container2.dispose);
    final auth2 = container2.read(authStateProvider.notifier);
    expect(
      await auth2.registerAccount(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'rotate@example.org',
        masterPassword: 'OldMasterPassword!1',
      ),
      isTrue,
    );
    final oldRecoveryCode = container2.read(authStateProvider).recoveryKitCode;

    // Remote regenerateRecoveryKey rejects wrong password and uploads on right password
    expect(
      await auth2.regenerateRecoveryKey(masterPassword: 'WrongPassword!1'),
      isNull,
    );
    expect(container2.read(authStateProvider).recoveryKitCode, oldRecoveryCode);
    final newCode = await auth2.regenerateRecoveryKey(
      masterPassword: 'OldMasterPassword!1',
    );
    expect(newCode, isNotNull);
    expect(newCode, isNot(oldRecoveryCode));
    expect(container2.read(authStateProvider).recoveryKitCode, newCode);

    // changeMasterPassword where server succeeds but follow-up login fails:
    // must clear tokens, lock vault, and still accept the NEW password on signIn.
    backend2.failLogin = true;
    expect(
      await auth2.changeMasterPassword(
        currentPassword: 'OldMasterPassword!1',
        newPassword: 'NewMasterPassword!2',
      ),
      isFalse,
    );
    expect(auth2.api.accessToken, isNull);
    expect(container2.read(authStateProvider).isUnlocked, isFalse);

    backend2.failLogin = false;
    expect(
      await auth2.signIn(
        serverUrl: 'http://127.0.0.1:8787',
        email: 'rotate@example.org',
        masterPassword: 'NewMasterPassword!2',
      ),
      isTrue,
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Release APK manifest has INTERNET & ACCESS_NETWORK_STATE and auth screen does not prefill placeholder URL', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android.permission.INTERNET'));
    expect(manifest, contains('android.permission.ACCESS_NETWORK_STATE'));

    final authSource = File('lib/features/auth/auth_screens.dart')
        .readAsStringSync();
    expect(authSource, isNot(contains('vault.openvault.workers.dev')));
  });

  testWidgets(
    'Initial route & auth guard: fresh install splash resolves to /onboarding, clears stale ov_authenticated, and blocks /home until unlocked',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'ov_authenticated': true,
        // Missing ov_email -> stale auth flag from prior install/restore must be cleared
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Trigger AuthNotifier._loadPrefs and let it settle
      container.read(authStateProvider);
      await tester.pump(const Duration(milliseconds: 50));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('ov_authenticated'), isFalse);
      final authState = container.read(authStateProvider);
      expect(authState.isAuthenticated, isFalse);
      expect(resolveAuthInitialRoute(authState, 'home'), '/onboarding');

      final router = container.read(appRouterProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: OpenVaultTheme.light(),
            locale: const Locale('vi'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            routerConfig: router,
          ),
        ),
      );
      // Cold start lands on /splash first; after its brief hold it
      // resolves the auth route (fresh install -> /onboarding).
      await tester.pump();
      expect(router.routeInformationProvider.value.uri.path, '/splash');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(router.routeInformationProvider.value.uri.path, '/onboarding');
      router.go('/home');
      await tester.pump();
      expect(router.routeInformationProvider.value.uri.path, '/onboarding');
      expect(tester.takeException(), isNull);

      expect(
        resolveAuthInitialRoute(
          const AuthState(onboardingCompleted: true, isAuthenticated: false),
          'home',
        ),
        '/auth/login',
      );
      expect(
        resolveAuthInitialRoute(
          const AuthState(
            email: 'u@example.org',
            onboardingCompleted: true,
            isAuthenticated: true,
            isUnlocked: false,
          ),
          'home',
        ),
        '/auth/unlock',
      );
      expect(
        resolveAuthInitialRoute(
          const AuthState(
            email: 'u@example.org',
            onboardingCompleted: true,
            isAuthenticated: true,
            isUnlocked: true,
          ),
          'home',
        ),
        '/home',
      );
    },
  );
}
