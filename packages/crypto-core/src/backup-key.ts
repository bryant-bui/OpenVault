import { argon2id } from "hash-wasm";
import {
  base64ToBytes,
  bytesToBase64,
  bytesToHex,
  concatBytes,
  randomBytes,
  toArrayBufferView,
  utf8ToBytes,
  zeroize,
} from "./bytes.js";
import { hkdfExpandSha256 } from "./kdf.js";
import type { SymmetricKey } from "./types.js";

/**
 * Client-encrypted backups (follow-up to audit H-BE-2 — see
 * `docs/backup-encryption.md` and spec §9.7).
 *
 * Problem: the server-generated R2 snapshot (`services/backup.ts`) is a
 * JSON file whose contents are the user's vault in exactly the form the
 * server already stores it. The server cannot encrypt it with a user key
 * it never holds (zero-knowledge), so that file's confidentiality rests
 * entirely on the R2 bucket staying private — and anyone who obtains it
 * can offline brute-force the master password with the bundled KDF
 * parameters.
 *
 * This module is the client-side half of the opt-in alternative: the
 * CLIENT builds the snapshot payload itself (from its already-decrypted
 * sync data — it never sends plaintext to the server), encrypts it under
 * a dedicated backup key the client generates, and uploads only the
 * opaque envelope. The server stores the blob and can never read it.
 *
 * What the server deliberately does NOT do: encrypt the snapshot with a
 * server-held key. That would look like "encrypted backup" while giving
 * the server (and anyone who compromises it) the decryption key — it
 * would destroy the zero-knowledge property for zero real gain. If a
 * backup is encrypted with a server key, it is not a zero-knowledge
 * backup. That option is rejected here, not merely unimplemented.
 *
 * Key management (the trade-off, stated plainly):
 * - The backup key is a random 32-byte key generated on the client
 *   (`generateBackupKey`) or derived from a backup passphrase
 *   (`deriveBackupKeyFromPassphrase`, Argon2id t=3/m=64MiB/p=4).
 * - The server NEVER receives the key — only its SHA-256 fingerprint
 *   (`backupKeyFingerprintHex`), which the client sends so the user can
 *   later tell which key opens which backup file. A fingerprint cannot
 *   decrypt anything.
 * - LOSE THE KEY = LOSE THE BACKUP. There is no recovery, no reset, no
 *   "forgot backup key" flow — by design. Store the key (or passphrase)
 *   somewhere safe, separate from the backup file itself.
 */

export const BACKUP_ENVELOPE_MAGIC = new Uint8Array([0x4f, 0x56, 0x42, 0x4b]); // "OVBK"
export const BACKUP_ENVELOPE_VERSION = 1;
export const BACKUP_ENVELOPE_SUITE_AES256_GCM = 1;
export const BACKUP_ENVELOPE_HEADER_BYTES = 18; // magic(4) + version(1) + suite(1) + IV(12)
export const BACKUP_ENVELOPE_IV_BYTES = 12;
export const BACKUP_ENVELOPE_TAG_BYTES = 16;
export const BACKUP_ENVELOPE_OVERHEAD_BYTES = BACKUP_ENVELOPE_HEADER_BYTES + BACKUP_ENVELOPE_TAG_BYTES;
export const BACKUP_VAULT_KEY_HKDF_INFO = "OVBK:v1:user-key";
/** Hard cap on the plaintext snapshot a client will encrypt (25 MiB). */
export const MAX_BACKUP_PLAINTEXT_BYTES = 25 * 1024 * 1024;
export const BACKUP_KEY_BYTES = 32;

export class InvalidBackupEnvelopeError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "InvalidBackupEnvelopeError";
  }
}

/** Generates a fresh random 32-byte backup key. Never send it to the server. */
export function generateBackupKey(): Uint8Array<ArrayBuffer> {
  return randomBytes(BACKUP_KEY_BYTES);
}

/**
 * Derives a deterministic 32-byte OVBK:v1 backup key from the unlocked vault's
 * UserSymmetricKey (`encKey` half) using raw HKDF-Expand with info
 * `"OVBK:v1:user-key"`. Allows cross-device/client OVBK:v1 backup & restore
 * without managing a separate backup key when the vault itself is unlocked.
 */
export async function deriveVaultBackupKey(
  userKey: SymmetricKey,
): Promise<Uint8Array<ArrayBuffer>> {
  return hkdfExpandSha256(
    userKey.encKey,
    utf8ToBytes(BACKUP_VAULT_KEY_HKDF_INFO),
    BACKUP_KEY_BYTES,
  );
}

/** Returns true if `bytes` has a syntactically valid `OVBK` v1 binary header. */
export function isBinaryBackupEnvelope(bytes: Uint8Array): boolean {
  if (bytes.byteLength < BACKUP_ENVELOPE_OVERHEAD_BYTES) return false;
  for (let i = 0; i < BACKUP_ENVELOPE_MAGIC.length; i++) {
    if (bytes[i] !== BACKUP_ENVELOPE_MAGIC[i]) return false;
  }
  return (
    bytes[4] === BACKUP_ENVELOPE_VERSION &&
    bytes[5] === BACKUP_ENVELOPE_SUITE_AES256_GCM
  );
}

/**
 * SHA-256 fingerprint (hex) of a backup key. Safe to send to the server
 * and store next to the backup blob: it identifies the key without
 * revealing any part of it.
 */
export async function backupKeyFingerprintHex(key: Uint8Array): Promise<string> {
  if (key.byteLength !== BACKUP_KEY_BYTES) {
    throw new Error(`Backup key must be ${BACKUP_KEY_BYTES} bytes, got ${key.byteLength}`);
  }
  const digest = await crypto.subtle.digest("SHA-256", toArrayBufferView(key));
  return bytesToHex(new Uint8Array(digest));
}

/** Derives a 32-byte backup key from a passphrase + random 16-byte salt (Base64). */
export async function deriveBackupKeyFromPassphrase(
  passphrase: string,
  saltB64: string,
): Promise<Uint8Array<ArrayBuffer>> {
  if (typeof passphrase !== "string" || passphrase.length < 8) {
    throw new Error("Backup passphrase must be at least 8 characters");
  }
  const salt = base64ToBytes(saltB64);
  if (salt.byteLength !== 16) {
    throw new Error(`Backup passphrase salt must be 16 bytes, got ${salt.byteLength}`);
  }
  const passphraseBytes = utf8ToBytes(passphrase);
  try {
    const rawHash = await argon2id({
      password: passphraseBytes,
      salt: toArrayBufferView(salt),
      iterations: 3,
      memorySize: 64 * 1024,
      parallelism: 4,
      hashLength: BACKUP_KEY_BYTES,
      outputType: "binary",
    });
    return toArrayBufferView(rawHash);
  } finally {
    zeroize(passphraseBytes);
  }
}

/** Generates a fresh random 16-byte salt (Base64) for `deriveBackupKeyFromPassphrase`. */
export function generateBackupPassphraseSaltB64(): string {
  return bytesToBase64(randomBytes(16));
}

/**
 * AAD binding for the envelope: `OVBK:v1:<userId>`. A backup blob
 * transplanted to another user's prefix will not decrypt, and the userId
 * is the authenticated user id from the caller's profile.
 */
export function buildBackupEnvelopeAad(userId: string): Uint8Array<ArrayBuffer> {
  const cleanId = userId.trim();
  if (!cleanId) {
    throw new Error("userId is required for backup envelope AAD binding");
  }
  return utf8ToBytes(`OVBK:v1:${cleanId}`);
}

function parseBackupEnvelopeHeader(
  envelope: Uint8Array,
): { iv: Uint8Array<ArrayBuffer>; ctAndTag: Uint8Array<ArrayBuffer> } {
  if (envelope.byteLength < BACKUP_ENVELOPE_OVERHEAD_BYTES) {
    throw new InvalidBackupEnvelopeError(
      `Backup envelope too short: ${envelope.byteLength} bytes`,
    );
  }
  for (let i = 0; i < BACKUP_ENVELOPE_MAGIC.length; i++) {
    if (envelope[i] !== BACKUP_ENVELOPE_MAGIC[i]) {
      throw new InvalidBackupEnvelopeError("Invalid backup envelope magic header");
    }
  }
  if (envelope[4] !== BACKUP_ENVELOPE_VERSION) {
    throw new InvalidBackupEnvelopeError(
      `Unsupported backup envelope version: ${envelope[4]}`,
    );
  }
  if (envelope[5] !== BACKUP_ENVELOPE_SUITE_AES256_GCM) {
    throw new InvalidBackupEnvelopeError(
      `Unsupported backup envelope suite: ${envelope[5]}`,
    );
  }
  return {
    iv: toArrayBufferView(envelope.subarray(6, BACKUP_ENVELOPE_HEADER_BYTES)),
    ctAndTag: toArrayBufferView(envelope.subarray(BACKUP_ENVELOPE_HEADER_BYTES)),
  };
}

/**
 * Encrypts a snapshot payload (e.g. the JSON produced by the client's own
 * vault export) under a backup key. Returns the `OVBK` v1 envelope:
 * `magic "OVBK" || 0x01 || 0x01 || IV(12B) || AES-256-GCM ciphertext+tag`,
 * AAD-bound to the user id. The caller owns the key and must wipe it
 * after use; this function does not wipe the caller's key.
 */
export async function encryptBackupPayload(
  plaintext: Uint8Array,
  key: Uint8Array,
  userId: string,
  explicitIv?: Uint8Array,
): Promise<Uint8Array<ArrayBuffer>> {
  if (key.byteLength !== BACKUP_KEY_BYTES) {
    throw new Error(`Backup key must be ${BACKUP_KEY_BYTES} bytes, got ${key.byteLength}`);
  }
  if (plaintext.byteLength > MAX_BACKUP_PLAINTEXT_BYTES) {
    throw new Error(
      `Backup payload exceeds maximum allowed size (${MAX_BACKUP_PLAINTEXT_BYTES} bytes)`,
    );
  }
  const iv = explicitIv ? toArrayBufferView(explicitIv) : randomBytes(BACKUP_ENVELOPE_IV_BYTES);
  if (iv.byteLength !== BACKUP_ENVELOPE_IV_BYTES) {
    throw new Error(`Backup envelope IV must be ${BACKUP_ENVELOPE_IV_BYTES} bytes, got ${iv.byteLength}`);
  }
  const aad = buildBackupEnvelopeAad(userId);
  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(key),
    { name: "AES-GCM" },
    false,
    ["encrypt"],
  );
  const ctAndTag = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-GCM", iv, additionalData: aad, tagLength: 128 },
      cryptoKey,
      toArrayBufferView(plaintext),
    ),
  );
  const header = new Uint8Array(new ArrayBuffer(BACKUP_ENVELOPE_HEADER_BYTES));
  header.set(BACKUP_ENVELOPE_MAGIC, 0);
  header[4] = BACKUP_ENVELOPE_VERSION;
  header[5] = BACKUP_ENVELOPE_SUITE_AES256_GCM;
  header.set(iv, 6);
  return concatBytes(header, ctAndTag);
}

/**
 * Decrypts an `OVBK` v1 envelope. Throws `InvalidBackupEnvelopeError` on
 * a bad header and a GCM authentication error on a wrong key, a wrong
 * userId (AAD mismatch), or any tampering. The caller must already hold
 * the backup key — there is no way to recover it from the server.
 */
export async function decryptBackupPayload(
  envelope: Uint8Array,
  key: Uint8Array,
  userId: string,
): Promise<Uint8Array<ArrayBuffer>> {
  if (key.byteLength !== BACKUP_KEY_BYTES) {
    throw new Error(`Backup key must be ${BACKUP_KEY_BYTES} bytes, got ${key.byteLength}`);
  }
  const { iv, ctAndTag } = parseBackupEnvelopeHeader(envelope);
  const aad = buildBackupEnvelopeAad(userId);
  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(key),
    { name: "AES-GCM" },
    false,
    ["decrypt"],
  );
  try {
    const plain = await crypto.subtle.decrypt(
      { name: "AES-GCM", iv, additionalData: aad, tagLength: 128 },
      cryptoKey,
      ctAndTag,
    );
    return new Uint8Array(plain);
  } catch {
    throw new InvalidBackupEnvelopeError(
      "Backup envelope authentication failed (wrong key, wrong user, or tampered data)",
    );
  }
}
