import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openvault_app/core/crypto/rust_crypto_bridge.dart';
import 'package:openvault_app/core/data/api_client.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';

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
  bool offline = false;
  Map<String, dynamic>? user;
  String? activeToken;
  final List<Map<String, dynamic>> folders = [];
  final List<Map<String, dynamic>> ciphers = [];
  final List<String> deletedCipherIds = [];
  int _seq = 1;

  MockClient buildClient() {
    return MockClient((request) async {
      if (offline) {
        throw const SocketException('Connection refused');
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
        final form = Uri.splitQueryString(request.body);
        final email = (form['username'] ?? '').toLowerCase();
        final pwHash = form['password'] ?? '';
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
        return http.Response(
          jsonEncode({
            'access_token': activeToken,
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
        return http.Response(
          jsonEncode({'error': 'unauthorized'}),
          401,
        );
      }

      if (request.method == 'POST' && path == '/api/accounts/logout') {
        activeToken = null;
        return http.Response(jsonEncode({'ok': true}), 200);
      }

      if (request.method == 'GET' && path == '/api/sync') {
        final since = request.url.queryParameters['since'];
        return http.Response(
          jsonEncode({
            'object': 'sync',
            'delta': since != null && since.isNotEmpty,
            'serverRevisionDate': DateTime.now().toUtc().toIso8601String(),
            'folders': folders,
            'ciphers': ciphers,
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
          'id': '00000000-0000-4000-8000-${(_seq++).toString().padLeft(12, '0')}',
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
          expect(_cipherStringRe.hasMatch(login!['password'].toString()), isTrue);
        }
        final cipher = {
          ...body,
          'id': '11111111-1111-4111-8111-${(_seq++).toString().padLeft(12, '0')}',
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

      return http.Response(jsonEncode({'error': 'not_found'}), 404);
    });
  }
}

void main() {
  setUpAll(() {
    RustCryptoBridge.instance = RustCryptoBridge(
      explicitLibraryPath: _resolveRustDllPath(),
    );
  });

  test('kDefaultServerUrl is config-driven with no private production domain', () {
    expect(kDefaultServerUrl, 'http://127.0.0.1:8787');
    expect(isRemoteServerUrl(kDefaultServerUrl), isTrue);
    expect(isRemoteServerUrl('local'), isFalse);
    expect(isRemoteServerUrl(''), isFalse);
  });

  test(
    'Phase 4 E2EE backend lifecycle: register -> lock/unlock -> signIn -> sync -> CRUD + 409 conflict -> logout',
    () async {
      SharedPreferences.setMockInitialValues({});
      final backend = _FakeBackendState();
      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(backend.buildClient()),
        ],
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
      expect(registered, isTrue, reason: container.read(authStateProvider).lastError);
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
      expect(signedIn, isTrue, reason: container.read(authStateProvider).lastError);
      expect(container.read(vaultStateProvider).folders.first.name, 'Work Accounts');
      expect(
        container.read(vaultStateProvider).activeItems.first.password,
        'UpdatedSecret!43',
      );

      // 6. Lock & unlock with master password re-unwraps userKeyB64 cleanly
      auth.lockVault();
      expect(container.read(authStateProvider).isUnlocked, isFalse);
      expect(await auth.unlockWithMasterPassword('WrongPassword!1'), isFalse);
      expect(await auth.unlockWithMasterPassword('TestMasterPassword!99'), isTrue);
      expect(container.read(vaultStateProvider).activeItems, hasLength(1));

      // 7. Purge permanently
      expect(await vault.syncPurge(updated.id), isTrue);
      expect(container.read(vaultStateProvider).items, isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'Phase 4 honest error handling: offline, 403 signup_disabled, 401 bad login, and sync failure never fake success',
    () async {
      SharedPreferences.setMockInitialValues({});
      final backend = _FakeBackendState();
      final container = ProviderContainer(
        overrides: [
          httpClientProvider.overrideWithValue(backend.buildClient()),
        ],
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
      expect(container.read(authStateProvider).lastError, contains('401'));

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
      expect(container.read(vaultStateProvider).syncStatus, startsWith('Sync error:'));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
