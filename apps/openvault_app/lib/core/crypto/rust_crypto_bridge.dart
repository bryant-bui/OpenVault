import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

typedef _OvCoreCallNative = Pointer<Utf8> Function(
  Pointer<Utf8> op,
  Pointer<Utf8> payloadJson,
);
typedef _OvCoreCallDart = Pointer<Utf8> Function(
  Pointer<Utf8> op,
  Pointer<Utf8> payloadJson,
);
typedef _OvCoreFreeNative = Void Function(Pointer<Utf8> ptr);
typedef _OvCoreFreeDart = void Function(Pointer<Utf8> ptr);

class RustCryptoException implements Exception {
  RustCryptoException(this.message);
  final String message;

  @override
  String toString() => 'RustCryptoException: $message';
}

class RustCryptoBridge {
  RustCryptoBridge._internal(DynamicLibrary lib, {this._explicitLibraryPath})
    : _call = lib
          .lookup<NativeFunction<_OvCoreCallNative>>('ov_core_call')
          .asFunction(),
      _free = lib
          .lookup<NativeFunction<_OvCoreFreeNative>>('ov_core_free_string')
          .asFunction();

  factory RustCryptoBridge({String? explicitLibraryPath}) {
    if (explicitLibraryPath != null && explicitLibraryPath.isNotEmpty) {
      return RustCryptoBridge._internal(
        DynamicLibrary.open(explicitLibraryPath),
        explicitLibraryPath: explicitLibraryPath,
      );
    }
    return RustCryptoBridge._internal(_openDefaultLibrary());
  }

  static RustCryptoBridge? _shared;
  static RustCryptoBridge get instance => _shared ??= RustCryptoBridge();
  static set instance(RustCryptoBridge bridge) => _shared = bridge;

  final String? _explicitLibraryPath;
  final _OvCoreCallDart _call;
  final _OvCoreFreeDart _free;

  static DynamicLibrary _openDefaultLibrary() {
    if (Platform.isAndroid) {
      return DynamicLibrary.open('libopenvault_core.so');
    }
    if (Platform.isLinux) {
      final candidates = <String>[
        '${Directory.current.path}/../../crates/openvault-core/target/release/libopenvault_core.so',
        '${Directory.current.path}/../../crates/openvault-core/target/debug/libopenvault_core.so',
        '${Directory.current.path}/crates/openvault-core/target/release/libopenvault_core.so',
        '${Directory.current.path}/crates/openvault-core/target/debug/libopenvault_core.so',
      ];
      for (final path in candidates) {
        if (File(path).existsSync()) {
          return DynamicLibrary.open(path);
        }
      }
      return DynamicLibrary.open('libopenvault_core.so');
    }
    if (Platform.isIOS || Platform.isMacOS) {
      return DynamicLibrary.process();
    }
    if (Platform.isWindows) {
      final candidates = <String>[
        'openvault_core.dll',
        '${Directory.current.path}\\..\\..\\crates\\openvault-core\\target\\debug\\openvault_core.dll',
        '${Directory.current.path}\\crates\\openvault-core\\target\\debug\\openvault_core.dll',
      ];
      for (final path in candidates) {
        if (File(path).existsSync()) {
          return DynamicLibrary.open(path);
        }
      }
      return DynamicLibrary.open('openvault_core.dll');
    }
    throw UnsupportedError('Unsupported platform for openvault_core FFI');
  }

  Map<String, dynamic> call(String op, [Map<String, dynamic>? payload]) {
    final opPtr = op.toNativeUtf8();
    final jsonPtr = jsonEncode(payload ?? const <String, dynamic>{})
        .toNativeUtf8();
    Pointer<Utf8> resPtr = nullptr;
    try {
      resPtr = _call(opPtr, jsonPtr);
      final raw = resPtr.toDartString();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (decoded['ok'] != true) {
        throw RustCryptoException(
          (decoded['error'] as String?) ?? 'Unknown Rust crypto error',
        );
      }
      return (decoded['data'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    } finally {
      calloc.free(opPtr);
      calloc.free(jsonPtr);
      if (resPtr != nullptr) {
        _free(resPtr);
      }
    }
  }

  /// Executes a Rust FFI op on a background [Isolate] so heavy KDFs
  /// (PBKDF2 / Argon2id) never block the UI thread or trigger Android ANR.
  Future<Map<String, dynamic>> callAsync(
    String op, [
    Map<String, dynamic>? payload,
  ]) {
    final libPath = _explicitLibraryPath;
    return Isolate.run(() {
      final bridge = RustCryptoBridge(explicitLibraryPath: libPath);
      return bridge.call(op, payload);
    });
  }

  Future<String> deriveMasterKeyB64Async({
    required String password,
    required String email,
    required int kdf,
    required int kdfIterations,
    int? kdfMemory,
    int? kdfParallelism,
    String? saltB64,
  }) async {
    final data = await callAsync('derive_master_key', {
      'password': password,
      'email': email,
      'config': {
        'kdf': kdf,
        'kdfIterations': kdfIterations,
        'kdfMemory': kdfMemory,
        'kdfParallelism': kdfParallelism,
      },
      'saltB64': ?saltB64,
    });
    return data['masterKeyB64'] as String;
  }

  Future<String> deriveMasterPasswordHashAsync({
    required String masterKeyB64,
    required String password,
    int iterations = 1,
  }) async {
    final data = await callAsync('derive_master_password_hash', {
      'masterKeyB64': masterKeyB64,
      'password': password,
      'iterations': iterations,
    });
    return data['hash'] as String;
  }

  String generateUserSymmetricKeyB64() {
    final data = call('generate_user_symmetric_key');
    return data['symmetricKeyB64'] as String;
  }

  String deriveMasterKeyB64({
    required String password,
    required String email,
    required int kdf,
    required int kdfIterations,
    int? kdfMemory,
    int? kdfParallelism,
    String? saltB64,
  }) {
    final data = call('derive_master_key', {
      'password': password,
      'email': email,
      'config': {
        'kdf': kdf,
        'kdfIterations': kdfIterations,
        'kdfMemory': kdfMemory,
        'kdfParallelism': kdfParallelism,
      },
      'saltB64': ?saltB64,
    });
    return data['masterKeyB64'] as String;
  }

  String deriveMasterPasswordHash({
    required String masterKeyB64,
    required String password,
    int iterations = 1,
  }) {
    final data = call('derive_master_password_hash', {
      'masterKeyB64': masterKeyB64,
      'password': password,
      'iterations': iterations,
    });
    return data['hash'] as String;
  }

  String stretchMasterKeyB64(String masterKeyB64) {
    final data = call('stretch_master_key', {'masterKeyB64': masterKeyB64});
    return data['symmetricKeyB64'] as String;
  }

  String protectSymmetricKey(String targetKeyB64, String wrappingKeyB64) {
    final data = call('protect_symmetric_key', {
      'targetKeyB64': targetKeyB64,
      'wrappingKeyB64': wrappingKeyB64,
    });
    return data['cipherString'] as String;
  }

  String unprotectSymmetricKeyB64(String encryptedKey, String wrappingKeyB64) {
    final data = call('unprotect_symmetric_key', {
      'encryptedKey': encryptedKey,
      'wrappingKeyB64': wrappingKeyB64,
    });
    return data['symmetricKeyB64'] as String;
  }

  String encryptString(String plaintext, String keyB64) {
    final data = call('encrypt_string', {
      'plaintext': plaintext,
      'keyB64': keyB64,
    });
    return data['cipherString'] as String;
  }

  String decryptString(String cipherString, String keyB64) {
    final data = call('decrypt_string', {
      'cipherString': cipherString,
      'keyB64': keyB64,
    });
    return data['plaintext'] as String;
  }

  String encryptStringWithAad(String plaintext, String keyB64, String aad) {
    final data = call('encrypt_string_with_aad', {
      'plaintext': plaintext,
      'keyB64': keyB64,
      'aad': aad,
    });
    return data['cipherString'] as String;
  }

  String decryptStringAuto(String cipherString, String keyB64, {String? aad}) {
    final data = call('decrypt_string_auto', {
      'cipherString': cipherString,
      'keyB64': keyB64,
      'aad': ?aad,
    });
    return data['plaintext'] as String;
  }

  Map<String, dynamic> generateTotp(String secretOrUri, int timestampMs) {
    return call('generate_totp', {
      'secretOrUri': secretOrUri,
      'timestampMs': timestampMs,
    });
  }

  String generateEffPassphrase({
    int wordCount = 5,
    String separator = '-',
    bool capitalize = true,
    bool includeNumber = true,
  }) {
    final data = call('generate_eff_passphrase', {
      'wordCount': wordCount,
      'separator': separator,
      'capitalize': capitalize,
      'includeNumber': includeNumber,
    });
    return data['passphrase'] as String;
  }

  String generateRandomPassword({
    int length = 16,
    bool upper = true,
    bool lower = true,
    bool digits = true,
    bool symbols = true,
    bool avoidAmbiguous = false,
  }) {
    final data = call('generate_random_password', {
      'length': length,
      'upper': upper,
      'lower': lower,
      'digits': digits,
      'symbols': symbols,
      'avoidAmbiguous': avoidAmbiguous,
    });
    return data['password'] as String;
  }

  Map<String, dynamic>? detectLookalikeDomain(
    String currentHost,
    List<String> savedDomains,
  ) {
    final data = call('detect_lookalike_domain', {
      'currentHost': currentHost,
      'savedDomains': savedDomains,
    });
    return data['match'] as Map<String, dynamic>?;
  }

  ({String prefix5, String suffix35}) hibpSha1PrefixAndSuffix(String password) {
    final data = call('hibp_sha1_prefix_and_suffix', {'password': password});
    return (
      prefix5: data['prefix5'] as String,
      suffix35: data['suffix35'] as String,
    );
  }

  String resolveItemKind({
    required int cipherType,
    int? secureNoteType,
    String? ovKindField,
  }) {
    final data = call('resolve_item_kind', {
      'cipherType': cipherType,
      'secureNoteType': ?secureNoteType,
      'ovKindField': ?ovKindField,
    });
    return data['kind'] as String;
  }
}
