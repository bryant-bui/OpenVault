import {
  backupKeyFingerprintHex,
  decryptBackupPayload,
  deriveVaultBackupKey,
  encryptBackupPayload,
  isBinaryBackupEnvelope,
} from "./backup-key.js";
import {
  base64ToBytes,
  bytesToBase64,
  bytesToUtf8,
  randomBytes,
  toArrayBufferView,
  utf8ToBytes,
  zeroize,
} from "./bytes.js";
import type { SymmetricKey } from "./types.js";

/**
 * Client-side encrypted backup envelope (follow-up to audit H-BE-2 / PR #1).
 *
 * PR #1 made R2 backups per-user, but the snapshot file itself is still
 * generated server-side from D1: the server cannot encrypt it with a user
 * key it never holds (zero-knowledge), so the R2 file's confidentiality
 * rests entirely on the bucket staying private. This module closes the gap
 * on the client side for backups the user downloads:
 *
 * - A fresh random 32-byte backup key is generated per backup.
 * - The whole backup payload (the `openvault-encrypted-export` JSON: vault
 *   ciphers/folders that are already encrypted, plus the wrapped user key
 *   and KDF parameters) is encrypted with AES-256-GCM under that backup
 *   key, AAD `OVBK:v1:payload`.
 * - The backup key itself is wrapped with the user's UserSymmetricKey
 *   (AES-256-GCM, `encKey` half, AAD `OVBK:v1:wrap`), so restoring requires
 *   an unlocked vault — no extra backup password to remember or lose.
 * - The envelope stored/downloaded contains NO plaintext payload: only
 *   the format marker, the account email (routing metadata, already known
 *   to the server), timestamps, the wrapped key, IVs and ciphertext.
 *
 * Consequence: whoever holds the `.ovbk.json` file learns nothing about
 * the vault without the UserKey, and the OpenVault server cannot read it
 * either — it never receives the file at all (there is deliberately no
 * upload endpoint for it in PR #1; the R2 snapshot remains the separate,
 * server-generated "standard" backup, see the Settings UI warning).
 * A future backend endpoint could accept this envelope as an opaque blob
 * (`POST /api/openvault/backups/blob`, body = envelope verbatim); the
 * format is already stable for that.
 *
 * Restore: `decryptClientBackup` returns the inner export JSON, which the
 * extension re-imports as new ciphers/folders (see service-worker
 * `RESTORE_CLIENT_ENCRYPTED_BACKUP`). Restore requires the vault to be
 * unlocked with the same Master Password that produced the UserKey.
 */
export const CLIENT_BACKUP_FORMAT = "openvault-client-encrypted-backup";
export const CLIENT_BACKUP_VERSION = 1;
export const CLIENT_BACKUP_AAD_WRAP = "OVBK:v1:wrap";
export const CLIENT_BACKUP_AAD_PAYLOAD = "OVBK:v1:payload";

export interface ClientEncryptedBackupEnvelope {
  format: typeof CLIENT_BACKUP_FORMAT;
  version: typeof CLIENT_BACKUP_VERSION;
  createdAt: string;
  /** Account email (routing metadata only — NOT secret, NOT a key). */
  email: string;
  /** Random backup key, AES-256-GCM-wrapped with userKey.encKey. Base64. */
  wrappedKeyB64: string;
  wrapIvB64: string;
  /** AES-256-GCM IV for the payload ciphertext. Base64. */
  ivB64: string;
  /** AES-256-GCM ciphertext (+ 128-bit tag) of the UTF-8 backup JSON. Base64. */
  ciphertextB64: string;
}

async function aesGcm(
  keyBytes: Uint8Array,
  iv: Uint8Array,
  aad: string,
  data: Uint8Array,
  mode: "encrypt" | "decrypt",
): Promise<Uint8Array<ArrayBuffer>> {
  const key = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(keyBytes),
    { name: "AES-GCM" },
    false,
    [mode],
  );
  const out = await crypto.subtle[mode](
    { name: "AES-GCM", iv: toArrayBufferView(iv), additionalData: utf8ToBytes(aad), tagLength: 128 },
    key,
    toArrayBufferView(data),
  );
  return new Uint8Array(out);
}

/**
 * Encrypts a backup payload (the inner `openvault-encrypted-export` JSON
 * string) into an opaque envelope string. A fresh random backup key is
 * generated on every call — two backups of the same vault differ fully.
 *
 * @deprecated Prefer `encryptUnifiedBackup` (canonical `OVBK` v1 binary format).
 * Kept for compatibility with legacy `.ovbk.json` backups and tests.
 */
export async function encryptClientBackup(
  payloadJson: string,
  userKey: SymmetricKey,
  email: string,
): Promise<string> {
  const backupKey = randomBytes(32);
  try {
    const wrapIv = randomBytes(12);
    const wrappedKey = await aesGcm(
      userKey.encKey,
      wrapIv,
      CLIENT_BACKUP_AAD_WRAP,
      backupKey,
      "encrypt",
    );
    const iv = randomBytes(12);
    const ciphertext = await aesGcm(
      backupKey,
      iv,
      CLIENT_BACKUP_AAD_PAYLOAD,
      utf8ToBytes(payloadJson),
      "encrypt",
    );
    const envelope: ClientEncryptedBackupEnvelope = {
      format: CLIENT_BACKUP_FORMAT,
      version: CLIENT_BACKUP_VERSION,
      createdAt: new Date().toISOString(),
      email,
      wrappedKeyB64: bytesToBase64(wrappedKey),
      wrapIvB64: bytesToBase64(wrapIv),
      ivB64: bytesToBase64(iv),
      ciphertextB64: bytesToBase64(ciphertext),
    };
    return JSON.stringify(envelope, null, 2);
  } finally {
    zeroize(backupKey);
  }
}

/** True when `text` parses as a client-encrypted backup envelope. */
export function isClientEncryptedBackup(text: string): boolean {
  try {
    const parsed = JSON.parse(text) as Partial<ClientEncryptedBackupEnvelope>;
    return (
      parsed.format === CLIENT_BACKUP_FORMAT && parsed.version === CLIENT_BACKUP_VERSION
    );
  } catch {
    return false;
  }
}

export interface DecryptedClientBackup {
  email: string;
  createdAt: string;
  /** The inner `openvault-encrypted-export` JSON string. */
  payloadJson: string;
}

/**
 * Decrypts an envelope produced by `encryptClientBackup`. Throws on any
 * tampering (GCM tag failure), on a wrong UserKey, or on a malformed /
 * unsupported envelope. The caller must validate the inner payload
 * (format/version/email) before importing it.
 */
export async function decryptClientBackup(
  envelopeJson: string,
  userKey: SymmetricKey,
): Promise<DecryptedClientBackup> {
  let envelope: ClientEncryptedBackupEnvelope;
  try {
    envelope = JSON.parse(envelopeJson) as ClientEncryptedBackupEnvelope;
  } catch {
    throw new Error("Invalid client-encrypted backup: not valid JSON");
  }
  if (
    envelope.format !== CLIENT_BACKUP_FORMAT ||
    envelope.version !== CLIENT_BACKUP_VERSION ||
    typeof envelope.wrappedKeyB64 !== "string" ||
    typeof envelope.wrapIvB64 !== "string" ||
    typeof envelope.ivB64 !== "string" ||
    typeof envelope.ciphertextB64 !== "string" ||
    typeof envelope.email !== "string"
  ) {
    throw new Error("Invalid client-encrypted backup: unsupported format or version");
  }

  const backupKey = await aesGcm(
    userKey.encKey,
    base64ToBytes(envelope.wrapIvB64),
    CLIENT_BACKUP_AAD_WRAP,
    base64ToBytes(envelope.wrappedKeyB64),
    "decrypt",
  ).catch(() => {
    throw new Error(
      "Cannot unwrap client-encrypted backup key: wrong vault key or corrupted file",
    );
  });
  try {
    const plaintext = await aesGcm(
      backupKey,
      base64ToBytes(envelope.ivB64),
      CLIENT_BACKUP_AAD_PAYLOAD,
      base64ToBytes(envelope.ciphertextB64),
      "decrypt",
    ).catch(() => {
      throw new Error(
        "Client-encrypted backup failed authentication: file was tampered with or the vault key is wrong",
      );
    });
    return {
      email: envelope.email,
      createdAt: envelope.createdAt,
      payloadJson: new TextDecoder().decode(plaintext),
    };
  } finally {
    zeroize(backupKey);
  }
}

export type UnifiedBackupFormat = "ovbk-binary-v1" | "ovbk-json-v1";

export interface UnifiedEncryptedBackup {
  format: "ovbk-binary-v1";
  envelope: Uint8Array<ArrayBuffer>;
  fingerprintHex: string;
}

export interface UnifiedDecryptedBackup {
  format: UnifiedBackupFormat;
  payloadJson: string;
  email?: string;
  createdAt?: string;
}

/**
 * Encrypts a backup JSON payload into the canonical `OVBK` v1 binary envelope
 * (`"OVBK" || 0x01 || 0x01 || IV(12B) || AES-256-GCM(ct+tag)`, AAD `OVBK:v1:<userId>`).
 * Uses `customBackupKey` if supplied, or `deriveVaultBackupKey(userKey)` otherwise.
 */
export async function encryptUnifiedBackup(
  payloadJson: string,
  userKey: SymmetricKey,
  userId: string,
  customBackupKey?: Uint8Array,
): Promise<UnifiedEncryptedBackup> {
  const derivedKey = customBackupKey ? null : await deriveVaultBackupKey(userKey);
  const activeKey = customBackupKey ?? derivedKey!;
  try {
    const plaintext = utf8ToBytes(payloadJson);
    const envelope = await encryptBackupPayload(plaintext, activeKey, userId);
    const fingerprintHex = await backupKeyFingerprintHex(activeKey);
    return {
      format: "ovbk-binary-v1",
      envelope,
      fingerprintHex,
    };
  } finally {
    if (derivedKey) zeroize(derivedKey);
  }
}

/**
 * Auto-detects and decrypts either a canonical `OVBK` v1 binary envelope or a
 * legacy `.ovbk.json` envelope (`openvault-client-encrypted-backup`).
 */
export async function decryptUnifiedBackup(
  input: Uint8Array | string,
  userKey: SymmetricKey,
  userId: string,
  customBackupKey?: Uint8Array,
): Promise<UnifiedDecryptedBackup> {
  if (input instanceof Uint8Array) {
    if (isBinaryBackupEnvelope(input)) {
      const derivedKey = customBackupKey ? null : await deriveVaultBackupKey(userKey);
      const activeKey = customBackupKey ?? derivedKey!;
      try {
        const plainBytes = await decryptBackupPayload(input, activeKey, userId);
        return {
          format: "ovbk-binary-v1",
          payloadJson: bytesToUtf8(plainBytes),
        };
      } finally {
        if (derivedKey) zeroize(derivedKey);
      }
    }
    const text = bytesToUtf8(input);
    if (isClientEncryptedBackup(text)) {
      const legacy = await decryptClientBackup(text, userKey);
      return {
        format: "ovbk-json-v1",
        payloadJson: legacy.payloadJson,
        email: legacy.email,
        createdAt: legacy.createdAt,
      };
    }
    throw new Error("Unsupported backup format: expected OVBK v1 binary or .ovbk.json envelope");
  }

  if (isClientEncryptedBackup(input)) {
    const legacy = await decryptClientBackup(input, userKey);
    return {
      format: "ovbk-json-v1",
      payloadJson: legacy.payloadJson,
      email: legacy.email,
      createdAt: legacy.createdAt,
    };
  }

  throw new Error("Unsupported backup format: expected OVBK v1 binary or .ovbk.json envelope");
}

/**
 * Upgrades a legacy `.ovbk.json` backup envelope into canonical `OVBK` v1 binary.
 */
export async function convertLegacyJsonBackupToBinary(
  envelopeJson: string,
  userKey: SymmetricKey,
  userId: string,
  customBackupKey?: Uint8Array,
): Promise<UnifiedEncryptedBackup> {
  const legacy = await decryptClientBackup(envelopeJson, userKey);
  return encryptUnifiedBackup(legacy.payloadJson, userKey, userId, customBackupKey);
}
