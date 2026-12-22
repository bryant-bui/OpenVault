import { argon2id } from "hash-wasm";
import {
  base64ToBytes,
  bytesToBase64,
  randomBytes,
  toArrayBufferView,
  utf8ToBytes,
  zeroize,
} from "./bytes.js";
import { protectSymmetricKey, unprotectSymmetricKey } from "./cipher-string.js";
import {
  stretchMasterKey,
  validateKdfConfig,
} from "./kdf.js";
import { KdfType, type KdfConfig, type SymmetricKey } from "./types.js";

export const DEFAULT_PIN_KDF_ITERATIONS = 600_000;
/** Minimum PIN length (audit H-CR-1). Was 4 — a 4-digit PIN is ~13 bits. */
export const MIN_PIN_LENGTH = 6;
/** Maximum PIN length (unchanged). PINs are not limited to digits. */
export const MAX_PIN_LENGTH = 32;
export const DEFAULT_PIN_LENGTH = 6;
export const MAX_PIN_ATTEMPTS = 5;

/**
 * SECURITY MODEL — READ BEFORE TOUCHING (audit H-CR-1 / H-BE-4 / M-EX-2).
 *
 * The client-side attempt counter (`MAX_PIN_ATTEMPTS`, "wipe the record after
 * N wrong tries") is UX ONLY. It is enforced purely in client code: anyone who
 * copies the stored `PinProtectedRecord` (chrome.storage.local, Android
 * SharedPreferences, a profile backup, a disk image) can ignore the counter
 * completely and brute-force the PIN offline, without limit.
 *
 * Real security against that attacker is ONLY:
 *   1. PIN length/entropy — a 6-digit numeric PIN has ~20 bits (1,000,000
 *      possibilities). That is weak against a determined offline attacker even
 *      with a slow KDF. Users SHOULD pick a longer PIN (8+ chars, ideally a
 *      passphrase-like PIN); see `assessPinStrength`.
 *   2. KDF cost — new records use Argon2id (memory-hard, t=3/m=64MiB/p=4),
 *      which is far more expensive per guess than PBKDF2-600k on GPU/ASIC.
 *
 * Honest UX wording: a PIN protects against a casual passer-by / a stolen
 * unlocked device, NOT against someone who has a copy of the device's files.
 * When hardware-backed wrapping is available (Android Keystore / Chrome
 * `chrome.storage.session` + device key), the record should be wrapped with
 * it instead of lying bare on disk — that work lives in the extension/Android
 * clients, not in this package.
 */

/** KDF used to derive the PIN wrapping key. */
export type PinKdfKind = "pbkdf2" | "argon2id";

/**
 * Argon2id config for NEW PIN records (audit H-CR-1): memory-hard, so each
 * offline guess costs 64 MiB and is hard to parallelise on GPUs.
 */
export const DEFAULT_PIN_KDF_CONFIG: KdfConfig = {
  kdf: KdfType.Argon2id,
  kdfIterations: 3,
  kdfMemory: 64,
  kdfParallelism: 4,
};

export interface PinProtectedRecord {
  /**
   * Format version. `1` = PBKDF2-SHA256 (legacy, `iterations` field).
   * `2` = Argon2id (current, `kdfConfig` field). Absent on records written
   * before versioning existed — those are v1 and must still verify.
   */
  version?: 1 | 2;
  /** KDF that produced the wrapping key. Absent = `"pbkdf2"` (v1 legacy). */
  kdf?: PinKdfKind;
  saltB64: string;
  /**
   * PBKDF2 iteration count (v1 only). Ignored for v2 records, kept so old
   * clients can still read the field they expect.
   */
  iterations: number;
  /** Argon2id parameters (v2 only). */
  kdfConfig?: KdfConfig;
  protectedKey: string;
}

/** A record written before versioning (no `version`/`kdf` fields) is v1. */
export function getPinRecordVersion(record: PinProtectedRecord): 1 | 2 {
  if (record.version === 2 || record.kdf === "argon2id") return 2;
  return 1;
}

/** True for v1 (PBKDF2) records. Callers should re-wrap with Argon2id after a successful unlock (see migration note on `protectUserKeyWithPin`). */
export function isLegacyPinRecord(record: PinProtectedRecord): boolean {
  return getPinRecordVersion(record) === 1;
}

export interface PinStrength {
  length: number;
  isNumericOnly: boolean;
  /** Approximate entropy in bits, assuming a uniform random PIN of this shape. */
  entropyBits: number;
  /** True when the PIN is at/above the recommended strength bar. */
  isStrongEnough: boolean;
  /** Plain-language warning for the UI; empty string when no warning applies. */
  warning: string;
}

/**
 * Estimates PIN strength and returns the warning the UI should show.
 * A numeric PIN of length N has ~3.32*N bits (6 digits ≈ 20 bits — weak
 * against offline brute-force; 8 digits ≈ 27 bits; 12 digits ≈ 40 bits).
 * Non-numeric PINs are scored against a 94-char printable-ASCII alphabet.
 * This is an estimate for honest user guidance, not a security proof.
 */
export function assessPinStrength(pin: string): PinStrength {
  const length = typeof pin === "string" ? pin.length : 0;
  const isNumericOnly = /^\d+$/.test(pin);
  const entropyBits = Math.round(
    length * Math.log2(isNumericOnly ? 10 : 94) * 10,
  ) / 10;
  const isStrongEnough = entropyBits >= 40;
  let warning = "";
  if (length < MIN_PIN_LENGTH) {
    warning = `Mã PIN phải dài tối thiểu ${MIN_PIN_LENGTH} ký tự.`;
  } else if (isNumericOnly && length < 8) {
    warning =
      "PIN chỉ có 6–7 chữ số rất dễ bị dò offline nếu ai đó sao chép được file máy. Hãy dùng PIN dài hơn (8+ ký tự) hoặc thêm chữ cái.";
  } else if (!isStrongEnough) {
    warning =
      "PIN này vẫn còn yếu trước tấn công dò offline. Hãy dùng PIN dài hơn để bảo vệ khoá khi máy bị mất hoặc file bị sao chép.";
  }
  return { length, isNumericOnly, entropyBits, isStrongEnough, warning };
}

/**
 * Validates a main-vault unlock PIN. Minimum 6 characters (audit H-CR-1;
 * was 4), maximum 32. Digits are NOT required — letters/symbols are welcome
 * and raise entropy. Throws with the message the UI should display.
 */
export function validatePin(pin: string): void {
  if (typeof pin !== "string" || pin.length < MIN_PIN_LENGTH || pin.length > MAX_PIN_LENGTH) {
    throw new Error(
      `Mã PIN phải dài từ ${MIN_PIN_LENGTH} đến ${MAX_PIN_LENGTH} ký tự.`,
    );
  }
  // Short numeric PINs (6–7 digits) are accepted for usability, but the
  // caller MUST surface `assessPinStrength(pin).warning` in the UI —
  // silent acceptance hides the offline brute-force risk from the user.
}

async function derivePinStretchedKeyPbkdf2(
  pinBytes: Uint8Array,
  saltBytes: Uint8Array<ArrayBuffer>,
  iterations: number,
): Promise<SymmetricKey> {
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(pinBytes),
    { name: "PBKDF2" },
    false,
    ["deriveBits"],
  );

  const derived = new Uint8Array(
    await crypto.subtle.deriveBits(
      {
        name: "PBKDF2",
        hash: "SHA-256",
        salt: saltBytes,
        iterations,
      },
      keyMaterial,
      256,
    ),
  );

  try {
    return await stretchMasterKey(derived);
  } finally {
    // L-CR-5: wipe the 32-byte derived key (the old code leaked it).
    zeroize(derived);
  }
}

async function derivePinStretchedKeyArgon2id(
  pinBytes: Uint8Array,
  saltBytes: Uint8Array<ArrayBuffer>,
  kdfConfig: KdfConfig,
): Promise<SymmetricKey> {
  const rawHash = await argon2id({
    password: pinBytes,
    salt: saltBytes,
    iterations: kdfConfig.kdfIterations,
    memorySize: (kdfConfig.kdfMemory ?? 64) * 1024,
    parallelism: kdfConfig.kdfParallelism ?? 4,
    hashLength: 32,
    outputType: "binary",
  });
  const derived = toArrayBufferView(rawHash);
  try {
    return await stretchMasterKey(derived);
  } finally {
    // L-CR-5: wipe the 32-byte derived key.
    zeroize(derived);
  }
}

async function derivePinStretchedKey(
  pin: string,
  saltBytes: Uint8Array<ArrayBuffer>,
  record: Pick<PinProtectedRecord, "kdf" | "version" | "iterations" | "kdfConfig">,
): Promise<SymmetricKey> {
  validatePin(pin);
  if (saltBytes.byteLength !== 16) {
    throw new Error(`Invalid PIN salt length: ${saltBytes.byteLength} (expected 16)`);
  }
  // L-CR-5: the UTF-8 PIN bytes are wiped in `finally` on every path.
  // NOTE (JS limit): the `pin` string itself is immutable and cannot be
  // wiped — a copy may survive in memory until GC. Callers should avoid
  // keeping PIN strings around longer than the unlock call.
  const pinBytes = utf8ToBytes(pin);
  try {
    if (getPinRecordVersion(record as PinProtectedRecord) === 2) {
      const kdfConfig = record.kdfConfig ?? DEFAULT_PIN_KDF_CONFIG;
      if (kdfConfig.kdf !== KdfType.Argon2id) {
        throw new Error(`PIN v2 record requires Argon2id KDF (got ${String(kdfConfig.kdf)})`);
      }
      validateKdfConfig(kdfConfig);
      return await derivePinStretchedKeyArgon2id(pinBytes, saltBytes, kdfConfig);
    }
    validateKdfConfig({ kdf: KdfType.PBKDF2_SHA256, kdfIterations: record.iterations });
    return await derivePinStretchedKeyPbkdf2(pinBytes, saltBytes, record.iterations);
  } finally {
    zeroize(pinBytes);
  }
}

export interface ProtectUserKeyWithPinOptions {
  /**
   * KDF for the NEW record. Default `"argon2id"` (audit H-CR-1).
   * Pass `"pbkdf2"` only for cross-platform test vectors / legacy clients
   * that cannot read v2 records yet.
   */
  kdf?: PinKdfKind;
  /** Argon2id parameters for v2 records (default `DEFAULT_PIN_KDF_CONFIG`). */
  kdfConfig?: KdfConfig;
}

/**
 * Wraps the 64-byte UserSymmetricKey under a key derived from the user's PIN
 * + random 16-byte salt. The PIN itself is never stored.
 *
 * New records (v2, default) use Argon2id t=3/m=64MiB/p=4 — memory-hard, so
 * offline guessing is far more expensive than with PBKDF2-600k (v1).
 *
 * MIGRATION (no user is locked out): `unprotectUserKeyWithPin` still verifies
 * v1 (PBKDF2) records. After a successful unlock of a v1 record, clients
 * SHOULD call `protectUserKeyWithPin(userKey, pin)` again (defaults to v2)
 * and store the returned record, replacing the v1 record. `isLegacyPinRecord`
 * tells the caller a record needs this upgrade.
 *
 * BREAKING NOTE: clients on an older crypto-core that do not know v2 records
 * cannot unlock a v2 record — extension and Android must upgrade together
 * with this package before users create v2 records.
 *
 * @param iterations PBKDF2 iteration count, used ONLY when `kdf: "pbkdf2"`.
 *   Ignored for Argon2id records (their cost is `kdfConfig`).
 */
export async function protectUserKeyWithPin(
  userKey: SymmetricKey,
  pin: string,
  iterations = DEFAULT_PIN_KDF_ITERATIONS,
  options: ProtectUserKeyWithPinOptions = {},
): Promise<PinProtectedRecord> {
  validatePin(pin);
  const kdf = options.kdf ?? "argon2id";
  const salt = randomBytes(16);
  if (kdf === "argon2id") {
    const kdfConfig = options.kdfConfig ?? DEFAULT_PIN_KDF_CONFIG;
    if (kdfConfig.kdf !== KdfType.Argon2id) {
      throw new Error(`PIN v2 requires Argon2id KDF (got ${String(kdfConfig.kdf)})`);
    }
    validateKdfConfig(kdfConfig, { forNewAccount: true });
    const stretchedPinKey = await derivePinStretchedKey(pin, salt, {
      version: 2,
      kdf: "argon2id",
      iterations,
      kdfConfig,
    });
    try {
      const protectedKey = await protectSymmetricKey(userKey, stretchedPinKey);
      return {
        version: 2,
        kdf: "argon2id",
        saltB64: bytesToBase64(salt),
        iterations,
        kdfConfig,
        protectedKey,
      };
    } finally {
      zeroize(stretchedPinKey.encKey, stretchedPinKey.macKey, stretchedPinKey.raw);
    }
  }
  validateKdfConfig({ kdf: KdfType.PBKDF2_SHA256, kdfIterations: iterations });
  const stretchedPinKey = await derivePinStretchedKey(pin, salt, {
    version: 1,
    kdf: "pbkdf2",
    iterations,
  });
  try {
    const protectedKey = await protectSymmetricKey(userKey, stretchedPinKey);
    return {
      version: 1,
      kdf: "pbkdf2",
      saltB64: bytesToBase64(salt),
      iterations,
      protectedKey,
    };
  } finally {
    zeroize(stretchedPinKey.encKey, stretchedPinKey.macKey, stretchedPinKey.raw);
  }
}

/**
 * Unwraps the UserSymmetricKey using the user's PIN.
 * Accepts both v2 (Argon2id) and v1 (PBKDF2) records, including unversioned
 * records written before v2 existed. Throws MacVerificationError if the PIN
 * is incorrect.
 */
export async function unprotectUserKeyWithPin(
  record: PinProtectedRecord,
  pin: string,
): Promise<SymmetricKey> {
  const salt = base64ToBytes(record.saltB64);
  const stretchedPinKey = await derivePinStretchedKey(pin, salt, record);
  try {
    return await unprotectSymmetricKey(record.protectedKey, stretchedPinKey);
  } finally {
    // L-CR-5: wipe the stretched PIN key after use (success or failure).
    zeroize(stretchedPinKey.encKey, stretchedPinKey.macKey, stretchedPinKey.raw);
  }
}
