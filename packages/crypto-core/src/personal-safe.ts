import { argon2id } from "hash-wasm";
import {
  bytesToBase64,
  base64ToBytes,
  bytesToHex,
  concatBytes,
  randomBytes,
  toArrayBufferView,
  utf8ToBytes,
  zeroize,
} from "./bytes.js";
import {
  MacVerificationError,
  decryptString,
  encryptString,
  generateUserSymmetricKey,
  protectSymmetricKey,
  unprotectSymmetricKey,
} from "./cipher-string.js";
import { stretchMasterKey, validateKdfConfig } from "./kdf.js";
import { KdfType, type KdfConfig, type SymmetricKey } from "./types.js";

export const SAFE_MAX_FILE_BYTES = 5 * 1024 * 1024; // 5 MiB
export const SAFE_MAX_THUMB_BYTES = 128 * 1024; // 128 KiB
export const OVSF_MAGIC = new Uint8Array([0x4f, 0x56, 0x53, 0x46]); // "OVSF"
export const OVSF_VERSION = 1;
export const OVSF_SUITE_AES256_GCM = 1;
export const OVSF_HEADER_BYTES = 18;
export const OVSF_IV_BYTES = 12;
export const OVSF_TAG_BYTES = 16;
export const OVSF_OVERHEAD_BYTES = OVSF_HEADER_BYTES + OVSF_TAG_BYTES; // 34 bytes

export const SAFE_PIN_LENGTH = 6;

/**
 * Which secret kind wraps the Safe key. The wrapped-key record itself
 * cannot encode this (PIN and passphrase share the KDF/wrapping), so
 * it is stored as server metadata (`credentialType` in the safe
 * config, migration 0008) and every client must label its unlock
 * prompt from it. `null`/absent = legacy config, type unknown:
 * clients must offer both kinds and never assume their own platform's
 * default — that assumption asked Android users for a master password
 * on PIN-created safes (and vice versa on the Extension).
 */
export type SafeCredentialType = "pin" | "passphrase";

/** Parses untrusted config metadata; anything else is unknown (null). */
export function parseSafeCredentialType(value: unknown): SafeCredentialType | null {
  return value === "pin" || value === "passphrase" ? value : null;
}
export const SAFE_COOLDOWN_AFTER_FAILS = 5;
export const SAFE_COOLDOWN_MS = 15 * 60 * 1000;
export const SAFE_MAX_TOTAL_FAILS = 15;
export const SAFE_DEFAULT_AUTO_LOCK_MINUTES = 3;

export const DEFAULT_SAFE_KDF_CONFIG: KdfConfig = {
  kdf: KdfType.Argon2id,
  kdfIterations: 3,
  kdfMemory: 64,
  kdfParallelism: 4,
};

export const DEFAULT_RECOVERY_KDF_ITERATIONS = 100_000;
export const SAFE_RECOVERY_KEY_BYTES = 20; // 160-bit entropy -> 32 Crockford Base32 chars

export const SAFE_DOCUMENT_CATEGORIES = [
  "id_card",
  "passport",
  "driver_license",
  "medical",
  "financial",
  "photo",
  "other",
] as const;

export type SafeDocumentCategory = (typeof SAFE_DOCUMENT_CATEGORIES)[number];

export interface SafeItemMetadata {
  v: 1;
  title: string;
  fileName: string;
  mimeType: string;
  category: SafeDocumentCategory;
  folderName?: string | null;
  notes?: string | null;
  fileKeyB64: string;
  thumbKeyB64?: string | null;
  originalSize: number;
  originalSha256: string;
  expiresAt?: string | null;
}

export interface ProtectedSafePinKey {
  saltB64: string;
  kdfConfig: KdfConfig;
  encryptedSafeKey: string;
}

export interface ProtectedSafeRecoveryKey {
  saltB64: string;
  iterations: number;
  encryptedSafeKey: string;
}

export class InvalidOvsfEnvelopeError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "InvalidOvsfEnvelopeError";
  }
}

const CROCKFORD_ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";

export function validateSafePin(pin: string): void {
  if (typeof pin !== "string" || !/^\d{6}$/.test(pin)) {
    throw new Error("Vault+ PIN must be exactly 6 numeric digits");
  }
}

/**
 * Vault+ passphrase (audit H-CR-2): a long passphrase may be used INSTEAD of
 * the 6-digit PIN to wrap the Safe key. A 6-digit PIN is only ~20 bits — even
 * Argon2id-64MiB only slows guessing, it cannot make 1,000,000 possibilities
 * safe against a determined offline attacker. A passphrase of 4+ random words
 * (or 20+ mixed characters) raises real entropy by orders of magnitude.
 * Minimum 8 characters; 20+ characters (or a 5-word generated passphrase)
 * is recommended and should be what the UI suggests.
 */
export const SAFE_PASSPHRASE_MIN_LENGTH = 8;
export const SAFE_PASSPHRASE_MAX_LENGTH = 128;

export interface SafePassphraseStrength {
  length: number;
  entropyBits: number;
  warning: string;
}

export function assessSafePassphrase(passphrase: string): SafePassphraseStrength {
  const length = typeof passphrase === "string" ? passphrase.length : 0;
  const words = typeof passphrase === "string" ? passphrase.trim().split(/\s+/).filter(Boolean).length : 0;
  // Word-based estimate when it looks like a multi-word passphrase, else
  // printable-ASCII charset estimate. Both are rough guidance, not proofs.
  const entropyBits = Math.round(
    (words >= 4 ? words * Math.log2(7776) : length * Math.log2(94)) * 10,
  ) / 10;
  let warning = "";
  if (length < SAFE_PASSPHRASE_MIN_LENGTH) {
    warning = `Vault+ passphrase phải dài tối thiểu ${SAFE_PASSPHRASE_MIN_LENGTH} ký tự.`;
  } else if (entropyBits < 60) {
    warning =
      "Passphrase này vẫn còn yếu trước tấn công dò offline. Hãy dùng passphrase dài hơn (4–5 từ ngẫu nhiên hoặc 20+ ký tự).";
  }
  return { length, entropyBits, warning };
}

export function validateSafePassphrase(passphrase: string): void {
  if (
    typeof passphrase !== "string" ||
    passphrase.length < SAFE_PASSPHRASE_MIN_LENGTH ||
    passphrase.length > SAFE_PASSPHRASE_MAX_LENGTH
  ) {
    throw new Error(
      `Vault+ passphrase must be ${SAFE_PASSPHRASE_MIN_LENGTH}–${SAFE_PASSPHRASE_MAX_LENGTH} characters`,
    );
  }
}

export function generateSafeKey(): SymmetricKey {
  return generateUserSymmetricKey();
}

export function generateFileKey(): Uint8Array<ArrayBuffer> {
  return randomBytes(32);
}

export function encodeCrockfordBase32(bytes: Uint8Array): string {
  if (bytes.byteLength === 0) {
    throw new Error("Cannot encode empty buffer");
  }
  let bits = 0;
  let value = 0;
  let out = "";
  for (let i = 0; i < bytes.byteLength; i++) {
    value = (value << 8) | (bytes[i] ?? 0);
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      out += CROCKFORD_ALPHABET[(value >>> bits) & 0x1f]!;
    }
  }
  if (bits > 0) {
    out += CROCKFORD_ALPHABET[(value << (5 - bits)) & 0x1f]!;
  }
  return out;
}

export function decodeCrockfordBase32(input: string): Uint8Array<ArrayBuffer> {
  const normalized = input
    .trim()
    .toUpperCase()
    .replace(/[\s-]+/g, "")
    .replace(/[IL]/g, "1")
    .replace(/O/g, "0");

  if (normalized.length === 0) {
    throw new Error("Recovery key cannot be empty");
  }

  let bits = 0;
  let value = 0;
  const output: number[] = [];

  for (let i = 0; i < normalized.length; i++) {
    const ch = normalized[i]!;
    const idx = CROCKFORD_ALPHABET.indexOf(ch);
    if (idx === -1) {
      throw new Error(`Invalid recovery key character: ${ch}`);
    }
    value = (value << 5) | idx;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      output.push((value >>> bits) & 0xff);
    }
  }

  const out = new Uint8Array(new ArrayBuffer(output.length));
  out.set(output);
  return out;
}

export function formatRecoveryKey(rawBytes: Uint8Array): string {
  if (rawBytes.byteLength !== SAFE_RECOVERY_KEY_BYTES) {
    throw new Error(`Recovery key must be ${SAFE_RECOVERY_KEY_BYTES} bytes`);
  }
  const encoded = encodeCrockfordBase32(rawBytes); // 32 chars
  const groups: string[] = [];
  for (let i = 0; i < encoded.length; i += 4) {
    groups.push(encoded.slice(i, i + 4));
  }
  return `OVRK-${groups.join("-")}`;
}

export function generateRecoveryKey(): {
  formatted: string;
  rawBytes: Uint8Array<ArrayBuffer>;
} {
  const rawBytes = randomBytes(SAFE_RECOVERY_KEY_BYTES);
  return {
    formatted: formatRecoveryKey(rawBytes),
    rawBytes,
  };
}

export function parseRecoveryKey(input: string): Uint8Array<ArrayBuffer> {
  if (typeof input !== "string") {
    throw new Error("Recovery key must be a string");
  }
  let cleaned = input.trim().toUpperCase().replace(/[\s-]+/g, "");
  if (cleaned.startsWith("OVRK")) {
    cleaned = cleaned.slice(4);
  }
  if (cleaned.length !== 32) {
    throw new Error("Recovery key must contain 32 Crockford Base32 characters");
  }
  const decoded = decodeCrockfordBase32(cleaned);
  if (decoded.byteLength !== SAFE_RECOVERY_KEY_BYTES) {
    throw new Error("Decoded recovery key length mismatch");
  }
  return decoded;
}

async function pbkdf2Sha256Raw(
  passwordBytes: Uint8Array,
  saltBytes: Uint8Array,
  iterations: number,
  dkLen = 32,
): Promise<Uint8Array<ArrayBuffer>> {
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(passwordBytes),
    { name: "PBKDF2" },
    false,
    ["deriveBits"],
  );
  const bits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      hash: "SHA-256",
      salt: toArrayBufferView(saltBytes),
      iterations,
    },
    keyMaterial,
    dkLen * 8,
  );
  return new Uint8Array(bits);
}

/**
 * Derives the Safe-key wrapping key from a Vault+ PIN (6 digits) or a
 * passphrase. The KDF input is just bytes — PIN vs passphrase only differ in
 * validation, so the record cannot record which kind was used; the kind
 * travels as `SafeCredentialType` config metadata instead, and the caller
 * must pass the same secret kind back at unlock time.
 *
 * `forNewAccount` (audit L-CR-2): when true, the KDF config must meet the
 * raised new-account floors (Argon2id t>=2/m>=32MiB). Vault+ setup flows
 * MUST pass true; verification of existing records uses the legacy floors.
 */
async function deriveSafePinWrappingKey(
  pin: string,
  saltBytes: Uint8Array,
  kdfConfig: KdfConfig,
  kind: SafeCredentialType = "pin",
  forNewAccount = false,
): Promise<SymmetricKey> {
  if (kind === "passphrase") {
    validateSafePassphrase(pin);
  } else {
    validateSafePin(pin);
  }
  validateKdfConfig(kdfConfig, { forNewAccount });
  if (saltBytes.byteLength !== 16) {
    throw new Error(`Passcode salt must be 16 bytes, got ${saltBytes.byteLength}`);
  }

  const pinBytes = utf8ToBytes(pin);
  let derived32: Uint8Array<ArrayBuffer>;

  try {
    if (kdfConfig.kdf === KdfType.Argon2id) {
      const rawHash = await argon2id({
        password: pinBytes,
        salt: toArrayBufferView(saltBytes),
        iterations: kdfConfig.kdfIterations,
        memorySize: (kdfConfig.kdfMemory ?? 64) * 1024,
        parallelism: kdfConfig.kdfParallelism ?? 4,
        hashLength: 32,
        outputType: "binary",
      });
      derived32 = toArrayBufferView(rawHash);
    } else {
      derived32 = await pbkdf2Sha256Raw(pinBytes, saltBytes, kdfConfig.kdfIterations, 32);
    }
  } finally {
    zeroize(pinBytes);
  }

  try {
    return await stretchMasterKey(derived32);
  } finally {
    zeroize(derived32);
  }
}

export interface ProtectSafeKeyOptions {
  /**
   * When true, enforce the new-account KDF floors (audit L-CR-2).
   * Vault+ setup flows MUST pass `{ forNewAccount: true }`.
   */
  forNewAccount?: boolean;
}

export async function protectSafeKeyWithPin(
  safeKey: SymmetricKey,
  pin: string,
  kdfConfig: KdfConfig = DEFAULT_SAFE_KDF_CONFIG,
  explicitSalt?: Uint8Array,
  explicitIv?: Uint8Array,
  options: ProtectSafeKeyOptions = {},
): Promise<ProtectedSafePinKey> {
  const salt = explicitSalt ? toArrayBufferView(explicitSalt) : randomBytes(16);
  const wrappingKey = await deriveSafePinWrappingKey(pin, salt, kdfConfig, "pin", options.forNewAccount ?? false);
  try {
    const encryptedSafeKey = await protectSymmetricKey(safeKey, wrappingKey, explicitIv);
    return {
      saltB64: bytesToBase64(salt),
      kdfConfig,
      encryptedSafeKey,
    };
  } finally {
    zeroize(wrappingKey.encKey, wrappingKey.macKey, wrappingKey.raw);
  }
}

/**
 * Wraps the Safe key under a long Vault+ passphrase instead of a 6-digit PIN
 * (audit H-CR-2). Same record shape as the PIN variant — the two are
 * interchangeable at the crypto layer; use `unprotectSafeKeyWithPassphrase`
 * to unwrap. Prefer this over the PIN when the user accepts a longer secret.
 */
export async function protectSafeKeyWithPassphrase(
  safeKey: SymmetricKey,
  passphrase: string,
  kdfConfig: KdfConfig = DEFAULT_SAFE_KDF_CONFIG,
  explicitSalt?: Uint8Array,
  explicitIv?: Uint8Array,
  options: ProtectSafeKeyOptions = {},
): Promise<ProtectedSafePinKey> {
  const salt = explicitSalt ? toArrayBufferView(explicitSalt) : randomBytes(16);
  const wrappingKey = await deriveSafePinWrappingKey(passphrase, salt, kdfConfig, "passphrase", options.forNewAccount ?? false);
  try {
    const encryptedSafeKey = await protectSymmetricKey(safeKey, wrappingKey, explicitIv);
    return {
      saltB64: bytesToBase64(salt),
      kdfConfig,
      encryptedSafeKey,
    };
  } finally {
    zeroize(wrappingKey.encKey, wrappingKey.macKey, wrappingKey.raw);
  }
}

export async function unprotectSafeKeyWithPin(
  encryptedSafeKey: string,
  pin: string,
  saltB64: string,
  kdfConfig: KdfConfig,
): Promise<SymmetricKey> {
  const salt = base64ToBytes(saltB64);
  const wrappingKey = await deriveSafePinWrappingKey(pin, salt, kdfConfig, "pin");
  try {
    return await unprotectSymmetricKey(encryptedSafeKey, wrappingKey);
  } finally {
    zeroize(wrappingKey.encKey, wrappingKey.macKey, wrappingKey.raw);
  }
}

/** Unwraps a Safe key that was wrapped with `protectSafeKeyWithPassphrase`. */
export async function unprotectSafeKeyWithPassphrase(
  encryptedSafeKey: string,
  passphrase: string,
  saltB64: string,
  kdfConfig: KdfConfig,
): Promise<SymmetricKey> {
  const salt = base64ToBytes(saltB64);
  const wrappingKey = await deriveSafePinWrappingKey(passphrase, salt, kdfConfig, "passphrase");
  try {
    return await unprotectSymmetricKey(encryptedSafeKey, wrappingKey);
  } finally {
    zeroize(wrappingKey.encKey, wrappingKey.macKey, wrappingKey.raw);
  }
}

/**
 * Domain-separation label for the Vault+ PIN verifier (follow-up to
 * audit H-BE-4 — see spec §9.6). The verifier is an HMAC of this label
 * under the PIN-derived wrapping key, so it proves knowledge of the PIN
 * without revealing the wrapping key itself: the HMAC output cannot be
 * turned back into the key, and the wrapped Safe key cannot be derived
 * from the verifier.
 */
export const SAFE_PIN_VERIFIER_DOMAIN = "OV-SAFE-PIN-VERIFIER-v1";

/**
 * Derives the Vault+ PIN verifier the client sends to
 * `POST /api/openvault/safe/unlock-attempt` (follow-up to audit H-BE-4).
 *
 * This is deliberately NOT OPAQUE/SRP (too large for one PR): the design
 * is a verifier-hash scheme, and its limits are documented in spec §9.6.
 *
 * How it works:
 * - The client derives the SAME PIN wrapping key as for
 *   `protectSafeKeyWithPin` (same PIN, same `saltB64`, same `kdfConfig`)
 *   and computes `verifier = HMAC-SHA256(key = wrappingKey.macKey,
 *   data = UTF8("OV-SAFE-PIN-VERIFIER-v1"))`, returned Base64 (44 chars).
 * - The server stores only `SHA-256(UTF8(verifierBase64))` (hex) — never
 *   the verifier itself — and compares it in constant time. A database
 *   leak therefore does NOT hand out a replayable verifier: the attacker
 *   must still brute-force the PIN (Argon2id cost per guess) to produce
 *   a verifier whose hash matches.
 * - The server, not the client, decides success/failure from that
 *   comparison and enforces the 5-fail cooldown / 15-fail lockout. On
 *   success it returns the PIN-wrapped Safe key; verifier-enabled
 *   accounts NEVER receive that key from `GET /safe/config`.
 *
 * Honest limits (read spec §9.6 before relying on this):
 * - The verifier itself IS replayable if observed in transit or in a
 *   log: it is a bearer proof until the PIN changes. It must only ever
 *   travel over HTTPS inside an authenticated request, and must NEVER
 *   be logged (client or server) or put in a URL.
 * - Offline brute-force of a 6-digit PIN is still bounded only by PIN
 *   entropy x Argon2id cost — the verifier does not add entropy. Prefer
 *   the Vault+ passphrase (§9.1) for real security.
 * - `kind` selects the same validation as the wrap/unwrap pair
 *   ("pin" = exactly 6 digits, "passphrase" = 8–128 chars); the caller
 *   must use the same kind the record was created with.
 */
export async function deriveSafePinVerifier(
  pin: string,
  saltB64: string,
  kdfConfig: KdfConfig,
  kind: SafeCredentialType = "pin",
): Promise<string> {
  const salt = base64ToBytes(saltB64);
  const wrappingKey = await deriveSafePinWrappingKey(pin, salt, kdfConfig, kind);
  try {
    const hmacKey = await crypto.subtle.importKey(
      "raw",
      toArrayBufferView(wrappingKey.macKey),
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["sign"],
    );
    const verifier = new Uint8Array(
      await crypto.subtle.sign(
        "HMAC",
        hmacKey,
        utf8ToBytes(SAFE_PIN_VERIFIER_DOMAIN),
      ),
    );
    return bytesToBase64(verifier);
  } finally {
    zeroize(wrappingKey.encKey, wrappingKey.macKey, wrappingKey.raw);
  }
}

async function deriveRecoveryWrappingKey(
  recoveryKeyInput: string | Uint8Array,
  saltBytes: Uint8Array,
  iterations: number,
): Promise<SymmetricKey> {
  if (saltBytes.byteLength !== 16) {
    throw new Error(`Recovery salt must be 16 bytes, got ${saltBytes.byteLength}`);
  }
  if (!Number.isInteger(iterations) || iterations < 1_000) {
    throw new Error(`Invalid recovery KDF iterations: ${iterations}`);
  }

  const rawRecovery =
    typeof recoveryKeyInput === "string"
      ? parseRecoveryKey(recoveryKeyInput)
      : toArrayBufferView(recoveryKeyInput);

  if (rawRecovery.byteLength !== SAFE_RECOVERY_KEY_BYTES) {
    zeroize(rawRecovery);
    throw new Error(`Recovery key must be ${SAFE_RECOVERY_KEY_BYTES} bytes`);
  }

  let derived32: Uint8Array<ArrayBuffer>;
  try {
    derived32 = await pbkdf2Sha256Raw(rawRecovery, saltBytes, iterations, 32);
  } finally {
    zeroize(rawRecovery);
  }

  try {
    return await stretchMasterKey(derived32);
  } finally {
    zeroize(derived32);
  }
}

export async function protectSafeKeyWithRecoveryKey(
  safeKey: SymmetricKey,
  recoveryKeyInput: string | Uint8Array,
  iterations = DEFAULT_RECOVERY_KDF_ITERATIONS,
  explicitSalt?: Uint8Array,
  explicitIv?: Uint8Array,
): Promise<ProtectedSafeRecoveryKey> {
  const salt = explicitSalt ? toArrayBufferView(explicitSalt) : randomBytes(16);
  const wrappingKey = await deriveRecoveryWrappingKey(recoveryKeyInput, salt, iterations);
  try {
    const encryptedSafeKey = await protectSymmetricKey(safeKey, wrappingKey, explicitIv);
    return {
      saltB64: bytesToBase64(salt),
      iterations,
      encryptedSafeKey,
    };
  } finally {
    zeroize(wrappingKey.encKey, wrappingKey.macKey, wrappingKey.raw);
  }
}

export async function unprotectSafeKeyWithRecoveryKey(
  encryptedSafeKey: string,
  recoveryKeyInput: string | Uint8Array,
  saltB64: string,
  iterations: number,
): Promise<SymmetricKey> {
  const salt = base64ToBytes(saltB64);
  const wrappingKey = await deriveRecoveryWrappingKey(recoveryKeyInput, salt, iterations);
  try {
    return await unprotectSymmetricKey(encryptedSafeKey, wrappingKey);
  } finally {
    zeroize(wrappingKey.encKey, wrappingKey.macKey, wrappingKey.raw);
  }
}

export async function encryptSafeMetadata(
  metadata: SafeItemMetadata,
  safeKey: SymmetricKey,
  explicitIv?: Uint8Array,
): Promise<string> {
  if (metadata.v !== 1 || !metadata.title.trim() || !metadata.fileKeyB64) {
    throw new Error("Invalid SafeItemMetadata payload");
  }
  return encryptString(JSON.stringify(metadata), safeKey, explicitIv);
}

export async function decryptSafeMetadata(
  cipherString: string,
  safeKey: SymmetricKey,
): Promise<SafeItemMetadata> {
  const raw = await decryptString(cipherString, safeKey);
  const parsed = JSON.parse(raw) as SafeItemMetadata;
  if (!parsed || parsed.v !== 1 || typeof parsed.fileKeyB64 !== "string") {
    throw new Error("Malformed decrypted SafeItemMetadata");
  }
  return parsed;
}

export type OvsfBlobKind = "blob" | "thumb";

export function buildOvsfAad(itemId: string, kind: OvsfBlobKind = "blob"): Uint8Array<ArrayBuffer> {
  const cleanId = itemId.trim();
  if (!cleanId) {
    throw new Error("itemId is required for OVSF AAD binding");
  }
  return utf8ToBytes(kind === "thumb" ? `OVSF:v1:thumb:${cleanId}` : `OVSF:v1:${cleanId}`);
}

export async function encryptSafeFileBinary(
  plaintext: Uint8Array,
  fileKey: Uint8Array,
  itemId: string,
  kind: OvsfBlobKind = "blob",
  explicitIv?: Uint8Array,
): Promise<Uint8Array<ArrayBuffer>> {
  if (fileKey.byteLength !== 32) {
    throw new Error(`FileKey must be 32 bytes, got ${fileKey.byteLength}`);
  }
  const maxPlain = kind === "thumb" ? SAFE_MAX_THUMB_BYTES : SAFE_MAX_FILE_BYTES;
  if (plaintext.byteLength > maxPlain) {
    throw new Error(`File exceeds maximum allowed size (${maxPlain} bytes)`);
  }

  const iv = explicitIv ? toArrayBufferView(explicitIv) : randomBytes(OVSF_IV_BYTES);
  if (iv.byteLength !== OVSF_IV_BYTES) {
    throw new Error(`OVSF IV must be ${OVSF_IV_BYTES} bytes, got ${iv.byteLength}`);
  }

  const aad = buildOvsfAad(itemId, kind);
  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(fileKey),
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

  const header = new Uint8Array(new ArrayBuffer(OVSF_HEADER_BYTES));
  header.set(OVSF_MAGIC, 0);
  header[4] = OVSF_VERSION;
  header[5] = OVSF_SUITE_AES256_GCM;
  header.set(iv, 6);

  return concatBytes(header, ctAndTag);
}

export async function decryptSafeFileBinary(
  envelope: Uint8Array,
  fileKey: Uint8Array,
  itemId: string,
  kind: OvsfBlobKind = "blob",
): Promise<Uint8Array<ArrayBuffer>> {
  if (fileKey.byteLength !== 32) {
    throw new Error(`FileKey must be 32 bytes, got ${fileKey.byteLength}`);
  }
  if (envelope.byteLength < OVSF_OVERHEAD_BYTES) {
    throw new InvalidOvsfEnvelopeError(
      `OVSF envelope too short: ${envelope.byteLength} bytes`,
    );
  }
  for (let i = 0; i < OVSF_MAGIC.length; i++) {
    if (envelope[i] !== OVSF_MAGIC[i]) {
      throw new InvalidOvsfEnvelopeError("Invalid OVSF magic header");
    }
  }
  if (envelope[4] !== OVSF_VERSION) {
    throw new InvalidOvsfEnvelopeError(`Unsupported OVSF version: ${envelope[4]}`);
  }
  if (envelope[5] !== OVSF_SUITE_AES256_GCM) {
    throw new InvalidOvsfEnvelopeError(`Unsupported OVSF suite: ${envelope[5]}`);
  }

  const iv = toArrayBufferView(envelope.subarray(6, OVSF_HEADER_BYTES));
  const ctAndTag = toArrayBufferView(envelope.subarray(OVSF_HEADER_BYTES));
  const aad = buildOvsfAad(itemId, kind);

  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(fileKey),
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
    throw new MacVerificationError("OVSF GCM authentication tag verification failed");
  }
}

/**
 * Fetch-on-demand instead of local caching (audit H-CR-2) — READ THIS.
 *
 * The server-side Vault+ lockout (5 fails → 15-min cooldown, 15 fails →
 * permanent lockout) ONLY works if the attacker cannot get the wrapped key
 * without talking to the server. The moment `passcodeEncryptedSafeKey` is
 * cached in `chrome.storage.local` / Android Room, anyone with a copy of
 * those files can brute-force the 6-digit PIN offline and the server lockout
 * never runs. Caching the wrapped key NULLIFIES the server lockout.
 *
 * Client rule, enforced by using these helpers:
 *   - NEVER persist `passcodeEncryptedSafeKey` locally. Fetch it from the
 *     server (`GET` safe config / `POST /safe/unlock-attempt`) on every
 *     unlock attempt, use it once, and drop the reference.
 *   - NEVER persist the unwrapped `safeKey` either — hold it only in the
 *     in-memory session below and clear it on lock/timeout.
 *   - `recoveryEncryptedSafeKey` is less sensitive (160-bit recovery key,
 *     not brute-forceable) but there is still no reason to cache it.
 *
 * These helpers are the TS-side contract; the extension (`safe-handler.ts`)
 * and Android (`SafeRepository.kt`) must adopt them — that adoption is a
 * separate, client-side change and is NOT done by this package.
 */

/** A safe-config object as the server returns it (shape only — lives in the clients). */
export interface SafeConfigLike {
  passcodeEncryptedSafeKey?: string | null;
  recoveryEncryptedSafeKey?: string | null;
  [key: string]: unknown;
}

/**
 * Returns a copy of a server safe-config that is SAFE to cache locally:
 * the PIN-wrapped key is removed (`null`). Cache this shape only — never the
 * raw server response. If `passcodeEncryptedSafeKey` is already null
 * (cooldown / recovery-required), the config is returned unchanged.
 */
export function stripPasscodeWrappedKeyForCache<T extends SafeConfigLike>(config: T): T {
  if (!config || config.passcodeEncryptedSafeKey == null) {
    return config;
  }
  return { ...config, passcodeEncryptedSafeKey: null };
}

/** True when a config is safe to persist locally (no PIN-wrapped key inside). */
export function isSafeConfigCacheable(config: SafeConfigLike | null | undefined): boolean {
  return !config || config.passcodeEncryptedSafeKey == null;
}

export interface EphemeralSafeKeySession {
  /** Stores the unwrapped Safe key IN MEMORY ONLY. Overwrites any previous key. */
  set(key: SymmetricKey): void;
  /** Returns the key, or null if none / expired. Does NOT extend the TTL. */
  get(): SymmetricKey | null;
  /** True when no key is held or the TTL has elapsed. */
  isExpired(): boolean;
  /** Wipes the held key (zeroized) immediately. Call on lock / logout / timeout. */
  clear(): void;
}

/**
 * Creates an in-memory-only holder for the unwrapped Safe key — the
 * replacement for caching it (or its wrapped form) in persistent storage.
 * The key lives only in this closure, is zeroized on `clear()` or expiry,
 * and is never written to disk. Default TTL is the auto-lock interval
 * (`SAFE_DEFAULT_AUTO_LOCK_MINUTES`). Clients should also call `clear()` on
 * explicit lock, and must NOT serialize this session.
 */
export function createEphemeralSafeKeySession(
  ttlMs: number = SAFE_DEFAULT_AUTO_LOCK_MINUTES * 60 * 1000,
): EphemeralSafeKeySession {
  let held: SymmetricKey | null = null;
  let expiresAtMs = 0;

  const wipe = (): void => {
    if (held) {
      zeroize(held.encKey, held.macKey, held.raw);
      held = null;
    }
    expiresAtMs = 0;
  };

  return {
    set(key: SymmetricKey): void {
      wipe();
      // Copy: the session owns its copy, so clear() never wipes the
      // caller's key, and the caller keeps owning (and wiping) theirs.
      const raw = new Uint8Array(new ArrayBuffer(64));
      raw.set(key.raw.subarray(0, 64));
      held = {
        encKey: new Uint8Array(raw.buffer, 0, 32) as Uint8Array<ArrayBuffer>,
        macKey: new Uint8Array(raw.buffer, 32, 32) as Uint8Array<ArrayBuffer>,
        raw: raw as Uint8Array<ArrayBuffer>,
      };
      expiresAtMs = Date.now() + ttlMs;
    },
    get(): SymmetricKey | null {
      if (!held || Date.now() >= expiresAtMs) {
        wipe();
        return null;
      }
      return held;
    },
    isExpired(): boolean {
      return !held || Date.now() >= expiresAtMs;
    },
    clear(): void {
      wipe();
    },
  };
}

export async function sha256HexBytes(data: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", toArrayBufferView(data));
  return bytesToHex(new Uint8Array(digest));
}
