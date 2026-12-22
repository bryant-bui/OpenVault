import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/crypto/rust_crypto_bridge.dart';
import 'package:openvault_app/core/data/cipher_codec.dart';

import 'support/rust_library_path.dart';

void main() {
  late final RustCryptoBridge bridge;

  setUpAll(() {
    bridge = RustCryptoBridge(explicitLibraryPath: resolveRustCoreLibraryPath());
  });

  test('Ponytail #12: Rust FFI allows 6-digit Vault+ PIN with isPassphrase=false and rejects with true', () {
    final safeKeyB64 = bridge.generateUserSymmetricKeyB64();
    final cfg = {'kdf': 1, 'kdfIterations': 1, 'kdfMemory': 16, 'kdfParallelism': 1};

    expect(
      () => bridge.call('protect_safe_key_with_passphrase', {
        'safeKeyB64': safeKeyB64,
        'passphrase': '482916',
        'config': cfg,
        'isPassphrase': true,
        'forNewAccount': false,
      }),
      throwsA(isA<RustCryptoException>()),
    );

    final wrapped = bridge.call('protect_safe_key_with_passphrase', {
      'safeKeyB64': safeKeyB64,
      'passphrase': '482916',
      'config': cfg,
      'isPassphrase': false,
      'forNewAccount': false,
    });
    final unwrapped = bridge.call('unprotect_safe_key_with_passphrase', {
      'encryptedSafeKey': wrapped['encryptedSafeKey'],
      'passphrase': '482916',
      'saltB64': wrapped['saltB64'],
      'config': cfg,
      'isPassphrase': false,
    });
    expect(unwrapped['safeKeyB64'], safeKeyB64);
  });

  test('Ponytail E1: Extension OVBK binary openvault-encrypted-export decrypts with UUID AAD to plaintext item', () {
    final userKeyB64 = bridge.generateUserSymmetricKeyB64();
    final userKey = base64Decode(userKeyB64);
    final backupKey = crypto.Hmac(
      crypto.sha256,
      userKey.sublist(0, 32),
    ).convert([...utf8.encode('OVBK:v1:user-key'), 0x01]).bytes;
    const accountUserId = '11111111-2222-3333-4444-555555555555';

    final encName = bridge.encryptString('GitHub', userKeyB64);
    final encUser = bridge.encryptString('alice@example.com', userKeyB64);
    final encPass = bridge.encryptString('S3cret!Pass', userKeyB64);
    final payloadJson = jsonEncode({
      'format': 'openvault-encrypted-export',
      'version': 1,
      'email': 'alice@example.com',
      'folders': <Map<String, dynamic>>[],
      'ciphers': [
        {
          'id': 'c-1',
          'type': 1,
          'name': encName,
          'login': {'username': encUser, 'password': encPass, 'uris': []},
        },
      ],
    });
    final sealed = bridge.call('encrypt_backup_payload', {
      'plaintextB64': base64Encode(utf8.encode(payloadJson)),
      'keyB64': base64Encode(backupKey),
      'userId': accountUserId,
    });
    final dec = bridge.call('decrypt_backup_payload', {
      'envelopeB64': sealed['envelopeB64'],
      'keyB64': base64Encode(backupKey),
      'userId': accountUserId,
    });
    final inner = jsonDecode(utf8.decode(base64Decode(dec['plaintextB64'].toString())))
        as Map<String, dynamic>;
    expect(inner['format'], 'openvault-encrypted-export');
    final ciphers = inner['ciphers'] as List<dynamic>;
    final item = decryptVaultItem(ciphers.first as Map<String, dynamic>, userKeyB64);
    expect(item.name, 'GitHub');
    expect(item.username, 'alice@example.com');
    expect(item.password, 'S3cret!Pass');

    // Verify vault_repository.dart handles openvault-encrypted-export and UUID AAD.
    final repoSrc = File('lib/core/data/vault_repository.dart').readAsStringSync();
    expect(repoSrc, contains("decoded['format'] == 'openvault-encrypted-export'"));
    expect(repoSrc, contains('final accountUserId = auth.userId;'));
  });

  test('Ponytail #5: VaultPlusNotifier marks biometric storage unlocked after first Keystore read', () {
    final repoSrc = File('lib/core/data/vault_repository.dart').readAsStringSync();
    final idx = repoSrc.indexOf('Future<bool> unlockWithBiometrics(');
    expect(idx, greaterThan(0));
    final body = repoSrc.substring(idx, idx + 1500);
    final readIdx = body.indexOf('await _biometricStorage.read(key: _biometricBlobKey);');
    expect(readIdx, greaterThan(0));
    final afterRead = body.substring(readIdx, readIdx + 140);
    expect(afterRead, contains('_biometricStorageKeyUnlockedThisProcess = true;'));
  });
}
