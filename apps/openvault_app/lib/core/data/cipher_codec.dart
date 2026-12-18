import '../crypto/rust_crypto_bridge.dart';
import 'vault_item_models.dart';

String? _encOpt(String? value, String userKeyB64, RustCryptoBridge bridge) {
  if (value == null || value.isEmpty) return null;
  return bridge.encryptString(value, userKeyB64);
}

String? _decOpt(dynamic raw, String userKeyB64, RustCryptoBridge bridge) {
  final str = raw?.toString();
  if (str == null || str.isEmpty) return null;
  return bridge.decryptStringAuto(str, userKeyB64);
}

/// Optional-field variant: a legacy/plain/corrupt optional value
/// (e.g. passkey rpName/userHandle written by another client) must
/// degrade to empty, never fail decrypting the whole cipher — and
/// with it the whole sync/login.
String? _decOptSafe(dynamic raw, String userKeyB64, RustCryptoBridge bridge) {
  try {
    return _decOpt(raw, userKeyB64, bridge);
  } catch (_) {
    return null;
  }
}

/// Canonical base64url credential id: other clients may hand back
/// standard base64 (`+`/`/`/padding) for the same bytes; WebAuthn
/// and allow/exclude comparisons expect the url-safe, unpadded form.
String _normalizeCredentialId(String value) {
  var out = value.trim().replaceAll('+', '-').replaceAll('/', '_');
  while (out.endsWith('=')) {
    out = out.substring(0, out.length - 1);
  }
  return out;
}

/// Legacy/Bitwarden form: counter is a CipherString of the decimal
/// int. Also accept the plain num/string this app briefly wrote.
int _parsePasskeyCounter(
  dynamic raw,
  String userKeyB64,
  RustCryptoBridge bridge,
) {
  if (raw is num) return raw.toInt();
  final str = raw?.toString().trim() ?? '';
  if (str.isEmpty) return 0;
  final plain = int.tryParse(str);
  if (plain != null) return plain;
  final dec = _decOptSafe(str, userKeyB64, bridge);
  return int.tryParse(dec?.trim() ?? '') ?? 0;
}

/// Legacy/Bitwarden form: discoverable is a CipherString of
/// "true"/"false". Also accept the plain bool/string this app
/// briefly wrote. Missing/unreadable keeps the old default: true.
bool _parsePasskeyDiscoverable(
  dynamic raw,
  String userKeyB64,
  RustCryptoBridge bridge,
) {
  if (raw is bool) return raw;
  final str = raw?.toString().trim().toLowerCase() ?? '';
  if (str.isEmpty) return true;
  if (str == 'true') return true;
  if (str == 'false') return false;
  final dec = _decOptSafe(raw, userKeyB64, bridge)?.trim().toLowerCase();
  if (dec == 'true') return true;
  if (dec == 'false') return false;
  return true;
}

/// Server schema wants a non-null creationDate; never send null.
String _passkeyCreationDate(String? value, [String? fallback]) {
  final v = value?.trim() ?? '';
  if (v.isNotEmpty) return v;
  final f = fallback?.trim() ?? '';
  if (f.isNotEmpty) return f;
  return DateTime.now().toUtc().toIso8601String();
}

/// Encrypts a [VaultItem] into a Bitwarden/OpenVault v2 `cipherInputSchema`
/// JSON payload using [userKeyB64] (Type 2 CipherStrings). Plaintext secrets
/// never leave the client device.
Map<String, dynamic> encryptVaultItem(VaultItem item, String userKeyB64) {
  final bridge = RustCryptoBridge.instance;
  final fields = <Map<String, dynamic>>[
    {
      'name': bridge.encryptString('_ov_kind', userKeyB64),
      'value': bridge.encryptString(item.kind.wireId, userKeyB64),
      'type': 0,
    },
    if (item.ovIcon != null && item.ovIcon!.isNotEmpty)
      {
        'name': bridge.encryptString('_ov_icon', userKeyB64),
        'value': bridge.encryptString(item.ovIcon!, userKeyB64),
        'type': 0,
      },
    if (item.allowSubdomain)
      {
        'name': bridge.encryptString('_ov_allow_subdomain', userKeyB64),
        'value': bridge.encryptString('1', userKeyB64),
        'type': 0,
      },
    for (final f in item.customFields)
      {
        'name': bridge.encryptString(f.name, userKeyB64),
        'value': bridge.encryptString(f.value, userKeyB64),
        'type': f.type,
      },
  ];

  final cipherType = item.kind.baseCipherType;
  final existingFido2 = item.rawEncryptedJson?['login'] is Map
      ? (item.rawEncryptedJson!['login'] as Map)['fido2Credentials']
      : null;
  // Re-encrypt from the model when every passkey carries its private
  // key (normal after decrypt / native creation). If a summary lacks
  // keyValue but raw encrypted credentials exist, pass the raw block
  // through untouched so an edit can never destroy a private key.
  final modelHasKeys =
      item.passkeys.isNotEmpty &&
      item.passkeys.every((p) => p.keyValue.isNotEmpty);
  final fido2Credentials = modelHasKeys
      ? item.passkeys
            .map(
              (p) => <String, dynamic>{
                'credentialId': bridge.encryptString(
                  _normalizeCredentialId(p.credentialId),
                  userKeyB64,
                ),
                'keyType': bridge.encryptString('public-key', userKeyB64),
                'keyAlgorithm': bridge.encryptString('ECDSA', userKeyB64),
                'keyCurve': bridge.encryptString('P-256', userKeyB64),
                'keyValue': bridge.encryptString(p.keyValue, userKeyB64),
                'rpId': bridge.encryptString(p.rpId, userKeyB64),
                'rpName': _encOpt(p.rpName, userKeyB64, bridge),
                'userHandle': _encOpt(p.userHandle, userKeyB64, bridge),
                'userName': _encOpt(p.userName, userKeyB64, bridge),
                'userDisplayName': _encOpt(
                  p.userDisplayName,
                  userKeyB64,
                  bridge,
                ),
                // Legacy/Bitwarden: CipherStrings, not plain
                // int/bool (server schema rejects those).
                'counter': bridge.encryptString(
                  p.counter.toString(),
                  userKeyB64,
                ),
                'discoverable': bridge.encryptString(
                  p.discoverable.toString(),
                  userKeyB64,
                ),
                'creationDate': _passkeyCreationDate(p.creationDate),
              },
            )
            .toList(growable: false)
      : existingFido2;
  final existingHistory = item.rawEncryptedJson?['passwordHistory'];
  Map<String, dynamic>? login;
  if (cipherType == 1) {
    login = {
      'username': _encOpt(item.username, userKeyB64, bridge),
      'password': _encOpt(item.password, userKeyB64, bridge),
      'totp': _encOpt(item.totp, userKeyB64, bridge),
      'uris': item.uris
          .where((u) => u.isNotEmpty)
          .map(
            (u) => {
              'uri': bridge.encryptString(u, userKeyB64),
              'match': item.allowSubdomain ? 1 : 0,
            },
          )
          .toList(growable: false),
      'fido2Credentials': ?fido2Credentials,
    };
  }

  Map<String, dynamic>? card;
  if (cipherType == 3) {
    card = {
      'cardholderName': _encOpt(item.cardHolderName, userKeyB64, bridge),
      'brand': _encOpt(item.cardBrand, userKeyB64, bridge),
      'number': _encOpt(item.cardNumber, userKeyB64, bridge),
      'expMonth': _encOpt(item.cardExpMonth, userKeyB64, bridge),
      'expYear': _encOpt(item.cardExpYear, userKeyB64, bridge),
      'code': _encOpt(item.cardCode, userKeyB64, bridge),
    };
  }

  Map<String, dynamic>? identity;
  if (cipherType == 4) {
    identity = {
      'firstName': _encOpt(item.identityFirstName, userKeyB64, bridge),
      'lastName': _encOpt(item.identityLastName, userKeyB64, bridge),
      'email': _encOpt(item.identityEmail, userKeyB64, bridge),
      'phone': _encOpt(item.identityPhone, userKeyB64, bridge),
      'address1': _encOpt(item.identityAddress, userKeyB64, bridge),
      'country': _encOpt(item.identityCountry, userKeyB64, bridge),
    };
  }

  Map<String, dynamic>? secureNote;
  if (cipherType == 2) {
    secureNote = {'type': item.kind.secureNoteType};
  }

  return {
    'type': cipherType,
    'folderId': item.folderId,
    'name': bridge.encryptString(item.name, userKeyB64),
    'notes': _encOpt(item.notes, userKeyB64, bridge),
    'favorite': item.favorite,
    'reprompt': 0,
    'login': ?login,
    'secureNote': ?secureNote,
    'card': ?card,
    'identity': ?identity,
    'fields': fields,
    'passwordHistory': ?existingHistory,
  };
}

/// Decrypts a Bitwarden/OpenVault v2 cipher JSON object using [userKeyB64].
VaultItem decryptVaultItem(Map<String, dynamic> cipherJson, String userKeyB64) {
  final bridge = RustCryptoBridge.instance;
  final type = (cipherJson['type'] as num?)?.toInt() ?? 1;
  final secureNote = cipherJson['secureNote'] as Map<String, dynamic>?;
  final secureNoteType = (secureNote?['type'] as num?)?.toInt();

  String? ovKind;
  String? ovIcon;
  var allowSubdomain = false;
  final customFields = <VaultCustomField>[];
  final fieldsRaw = cipherJson['fields'] as List<dynamic>? ?? const [];
  for (final rawField in fieldsRaw) {
    if (rawField is! Map<String, dynamic>) continue;
    final name = _decOpt(rawField['name'], userKeyB64, bridge) ?? '';
    final value = _decOpt(rawField['value'], userKeyB64, bridge) ?? '';
    if (name == '_ov_kind') {
      ovKind = value;
    } else if (name == '_ov_icon') {
      ovIcon = value;
    } else if (name == '_ov_allow_subdomain') {
      allowSubdomain = value == '1' || value.toLowerCase() == 'true';
    } else if (name.isNotEmpty) {
      customFields.add(
        VaultCustomField(
          name: name,
          value: value,
          type: (rawField['type'] as num?)?.toInt() ?? 0,
        ),
      );
    }
  }

  final kind = VaultItemKind.resolve(
    cipherType: type,
    secureNoteType: secureNoteType,
    ovKind: ovKind,
  );
  final login = cipherJson['login'] as Map<String, dynamic>?;
  final card = cipherJson['card'] as Map<String, dynamic>?;
  final identity = cipherJson['identity'] as Map<String, dynamic>?;

  final uris = <String>[];
  final urisRaw = login?['uris'] as List<dynamic>? ?? const [];
  for (final rawUri in urisRaw) {
    if (rawUri is Map<String, dynamic>) {
      final dec = _decOpt(rawUri['uri'], userKeyB64, bridge);
      if (dec != null && dec.isNotEmpty) {
        uris.add(dec);
      }
      if ((rawUri['match'] as num?)?.toInt() == 1) {
        allowSubdomain = true;
      }
    }
  }

  final passkeys = <VaultPasskeySummary>[];
  final fidoRaw = login?['fido2Credentials'] as List<dynamic>? ?? const [];
  for (final rawCred in fidoRaw) {
    if (rawCred is! Map<String, dynamic>) continue;
    final rpId = _decOpt(rawCred['rpId'], userKeyB64, bridge) ?? '';
    final userName = _decOpt(rawCred['userName'], userKeyB64, bridge) ?? '';
    final credId = _decOpt(rawCred['credentialId'], userKeyB64, bridge) ?? '';
    if (rpId.isNotEmpty || credId.isNotEmpty) {
      passkeys.add(
        VaultPasskeySummary(
          rpId: rpId,
          userName: userName,
          credentialId: _normalizeCredentialId(credId),
          creationDate: _passkeyCreationDate(
            rawCred['creationDate']?.toString(),
            cipherJson['revisionDate']?.toString(),
          ),
          counter: _parsePasskeyCounter(
            rawCred['counter'],
            userKeyB64,
            bridge,
          ),
          keyValue: _decOptSafe(rawCred['keyValue'], userKeyB64, bridge) ?? '',
          userHandle:
              _decOptSafe(rawCred['userHandle'], userKeyB64, bridge) ?? '',
          rpName: _decOptSafe(rawCred['rpName'], userKeyB64, bridge) ?? '',
          userDisplayName:
              _decOptSafe(rawCred['userDisplayName'], userKeyB64, bridge) ??
              '',
          discoverable: _parsePasskeyDiscoverable(
            rawCred['discoverable'],
            userKeyB64,
            bridge,
          ),
        ),
      );
    }
  }

  return VaultItem(
    id: cipherJson['id']?.toString() ?? '',
    kind: kind,
    name: _decOpt(cipherJson['name'], userKeyB64, bridge) ?? 'Untitled',
    folderId: cipherJson['folderId']?.toString(),
    favorite: cipherJson['favorite'] == true,
    notes: _decOpt(cipherJson['notes'], userKeyB64, bridge),
    username: _decOpt(login?['username'], userKeyB64, bridge),
    password: _decOpt(login?['password'], userKeyB64, bridge),
    totp: _decOpt(login?['totp'], userKeyB64, bridge),
    uris: uris,
    passkeys: passkeys,
    cardHolderName: _decOpt(card?['cardholderName'], userKeyB64, bridge),
    cardNumber: _decOpt(card?['number'], userKeyB64, bridge),
    cardBrand: _decOpt(card?['brand'], userKeyB64, bridge),
    cardExpMonth: _decOpt(card?['expMonth'], userKeyB64, bridge),
    cardExpYear: _decOpt(card?['expYear'], userKeyB64, bridge),
    cardCode: _decOpt(card?['code'], userKeyB64, bridge),
    identityFirstName: _decOpt(identity?['firstName'], userKeyB64, bridge),
    identityLastName: _decOpt(identity?['lastName'], userKeyB64, bridge),
    identityEmail: _decOpt(identity?['email'], userKeyB64, bridge),
    identityPhone: _decOpt(identity?['phone'], userKeyB64, bridge),
    identityAddress: _decOpt(identity?['address1'], userKeyB64, bridge),
    identityCountry: _decOpt(identity?['country'], userKeyB64, bridge),
    customFields: customFields,
    revisionDate: cipherJson['revisionDate']?.toString(),
    deletedDate: cipherJson['deletedDate']?.toString(),
    ovIcon: ovIcon,
    allowSubdomain: allowSubdomain,
    rawEncryptedJson: cipherJson,
  );
}

String encryptFolderName(String name, String userKeyB64) {
  return RustCryptoBridge.instance.encryptString(name.trim(), userKeyB64);
}

VaultFolder decryptVaultFolder(
  Map<String, dynamic> folderJson,
  String userKeyB64,
) {
  final bridge = RustCryptoBridge.instance;
  return VaultFolder(
    id: folderJson['id']?.toString() ?? '',
    name: _decOpt(folderJson['name'], userKeyB64, bridge) ?? 'Folder',
    revisionDate: folderJson['revisionDate']?.toString(),
  );
}
