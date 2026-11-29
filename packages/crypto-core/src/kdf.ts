import { argon2id } from "hash-wasm";
import {
  base64ToBytes,
  bytesToBase64,
  concatBytes,
  randomBytes,
  toArrayBufferView,
  utf8ToBytes,
} from "./bytes.js";
import { KdfType, type KdfConfig, type SymmetricKey } from "./types.js";

export function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

/**
 * Random per-account KDF salt (follow-up to audit L-CR-1, §2.5 of the spec).
 *
 * Legacy accounts keep the deterministic email-derived salt (Bitwarden
 * compat — `deriveMasterKey`). NEW accounts should instead generate one
 * random salt with `generateKdfSaltB64()`, send it at registration
 * (`kdfSalt`), and derive with `deriveMasterKeyWithRandomSalt()`. The
 * server stores the salt (it is public, like a username) and returns it
 * from prelogin, so any client can derive the same master key before
 * login. A random salt removes the email-precomputation property of the
 * legacy scheme: the same email + password no longer yields the same
 * master key on every instance, and an attacker who knows only the email
 * cannot precompute anything. It does NOT change the login protocol —
 * the master password hash sent to the server is derived exactly as in
 * §3, from whichever master key was derived.
 */
export const KDF_RANDOM_SALT_BYTES = 16;

export function generateKdfSaltB64(): string {
  return bytesToBase64(randomBytes(KDF_RANDOM_SALT_BYTES));
}

/** Alias kept for the extension's salt helpers (same 16-byte value). */
export const KDF_SALT_BYTES = KDF_RANDOM_SALT_BYTES;

/** Random 16-byte KDF salt as raw bytes (extension helper). */
export function generateKdfSalt(): Uint8Array<ArrayBuffer> {
  return randomBytes(KDF_SALT_BYTES);
}

/** Parses a Base64 KDF salt, rejecting anything that is not 16 bytes. */
export function parseKdfSaltB64(saltB64: string): Uint8Array<ArrayBuffer> {
  const salt = base64ToBytes(saltB64);
  if (salt.byteLength !== KDF_SALT_BYTES) {
    throw new Error(`Invalid KDF salt: expected ${KDF_SALT_BYTES} bytes`);
  }
  return salt;
}

export function validateKdfSaltB64(saltB64: string): void {
  if (typeof saltB64 !== "string") {
    throw new Error("KDF salt must be a Base64 string");
  }
  let salt: Uint8Array;
  try {
    salt = base64ToBytes(saltB64);
  } catch {
    throw new Error("KDF salt is not valid Base64");
  }
  if (salt.byteLength !== KDF_RANDOM_SALT_BYTES && salt.byteLength !== 32) {
    throw new Error(
      `KDF salt must be ${KDF_RANDOM_SALT_BYTES} or 32 bytes, got ${salt.byteLength}`,
    );
  }
}

/**
 * Derives the 32-byte master key with an explicit random salt instead of
 * the email-derived one. PBKDF2 uses the raw salt bytes; Argon2id uses
 * them directly as well (NOT `SHA-256(email)` as the legacy path does).
 * Same KDF floors as `deriveMasterKey` (`validateKdfConfig`, legacy tier
 * for verification; registration flows must use the new-account tier).
 */
export async function deriveMasterKeyWithRandomSalt(
  masterPassword: string,
  saltB64: string,
  config: KdfConfig,
): Promise<Uint8Array<ArrayBuffer>> {
  validateKdfConfig(config);
  validateKdfSaltB64(saltB64);
  const saltBytes = base64ToBytes(saltB64);
  const passwordBytes = utf8ToBytes(masterPassword);
  try {
    if (config.kdf === KdfType.PBKDF2_SHA256) {
      return await pbkdf2Sha256(passwordBytes, saltBytes, config.kdfIterations, 32);
    }
    const memoryKiB = (config.kdfMemory ?? 64) * 1024;
    const parallelism = config.kdfParallelism ?? 4;
    const rawHash = await argon2id({
      // NOTE (L-EX-7): Argon2id runs as WebAssembly (hash-wasm), which is why
      // the extension manifest keeps `wasm-unsafe-eval` in its CSP. Removing
      // it breaks Argon2id derivation (PBKDF2-only accounts would still work).
      // Do not drop the CSP token without replacing Argon2id first.
      password: passwordBytes,
      salt: toArrayBufferView(saltBytes),
      iterations: config.kdfIterations,
      memorySize: memoryKiB,
      parallelism,
      hashLength: 32,
      outputType: "binary",
    });
    return toArrayBufferView(rawHash);
  } finally {
    passwordBytes.fill(0);
  }
}

/**
 * KDF strength floors (audit L-CR-2).
 *
 * Two tiers exist because existing accounts / cross-platform test vectors were
 * created under the old Bitwarden-compatible floors, and derivation MUST keep
 * accepting them or those accounts can no longer unlock:
 *
 * - Legacy floor (default `validateKdfConfig`): PBKDF2 >= 100,000 iterations,
 *   Argon2id t >= 1, m >= 15 MiB — the Bitwarden-compatible minimums. Used by
 *   `deriveMasterKey` and every unwrap path.
 * - New-account floor (`validateKdfConfig(..., { forNewAccount: true })` /
 *   `validateNewAccountKdfConfig`): PBKDF2 >= 600,000 iterations, Argon2id
 *   t >= 2, m >= 32 MiB. Registration / account-creation / KDF-change flows
 *   MUST call this tier. Android mirrors these exact constants
 *   (`BitwardenCryptoEngine.kt` — same names, same numbers).
 */
export const MIN_PBKDF2_ITERATIONS_LEGACY = 100_000;
export const MIN_PBKDF2_ITERATIONS_NEW_ACCOUNT = 600_000;
export const MAX_PBKDF2_ITERATIONS = 2_000_000;
export const MIN_ARGON2ID_TIME_LEGACY = 1;
export const MIN_ARGON2ID_MEMORY_MIB_LEGACY = 15;
export const MIN_ARGON2ID_TIME_NEW_ACCOUNT = 2;
export const MIN_ARGON2ID_MEMORY_MIB_NEW_ACCOUNT = 32;
export const MAX_ARGON2ID_TIME = 10;
export const MAX_ARGON2ID_MEMORY_MIB = 1024;

export interface ValidateKdfConfigOptions {
  /**
   * When true, enforce the raised new-account floors (PBKDF2 >= 600k,
   * Argon2id t >= 2 / m >= 32 MiB). When false/omitted, enforce only the
   * legacy Bitwarden-compatible floors so existing accounts keep working.
   */
  forNewAccount?: boolean;
}

export function validateKdfConfig(config: KdfConfig, options: ValidateKdfConfigOptions = {}): void {
  const forNewAccount = options.forNewAccount ?? false;
  if (config.kdf === KdfType.PBKDF2_SHA256) {
    const minIterations = forNewAccount
      ? MIN_PBKDF2_ITERATIONS_NEW_ACCOUNT
      : MIN_PBKDF2_ITERATIONS_LEGACY;
    if (!Number.isInteger(config.kdfIterations) || config.kdfIterations < minIterations || config.kdfIterations > MAX_PBKDF2_ITERATIONS) {
      throw new Error(`Invalid PBKDF2 iterations: ${config.kdfIterations} (expected ${minIterations}..${MAX_PBKDF2_ITERATIONS}${forNewAccount ? " for new accounts" : ""})`);
    }
    return;
  }

  if (config.kdf === KdfType.Argon2id) {
    const iterations = config.kdfIterations;
    const memory = config.kdfMemory ?? 64;
    const parallelism = config.kdfParallelism ?? 4;
    const minTime = forNewAccount ? MIN_ARGON2ID_TIME_NEW_ACCOUNT : MIN_ARGON2ID_TIME_LEGACY;
    const minMemory = forNewAccount
      ? MIN_ARGON2ID_MEMORY_MIB_NEW_ACCOUNT
      : MIN_ARGON2ID_MEMORY_MIB_LEGACY;
    if (!Number.isInteger(iterations) || iterations < minTime || iterations > MAX_ARGON2ID_TIME) {
      throw new Error(`Invalid Argon2id iterations: ${iterations} (expected ${minTime}..${MAX_ARGON2ID_TIME}${forNewAccount ? " for new accounts" : ""})`);
    }
    if (!Number.isInteger(memory) || memory < minMemory || memory > MAX_ARGON2ID_MEMORY_MIB) {
      throw new Error(`Invalid Argon2id memory: ${memory} MiB (expected ${minMemory}..${MAX_ARGON2ID_MEMORY_MIB}${forNewAccount ? " for new accounts" : ""})`);
    }
    if (!Number.isInteger(parallelism) || parallelism < 1 || parallelism > 16) {
      throw new Error(`Invalid Argon2id parallelism: ${parallelism} (expected 1..16)`);
    }
    return;
  }

  throw new Error(`Unsupported KDF type: ${String(config.kdf)}`);
}

/**
 * Enforces the new-account KDF floors (audit L-CR-2). Registration,
 * account-creation and KDF-upgrade flows MUST use this instead of the
 * legacy-tolerant `validateKdfConfig`. Android implements the same check
 * with the same constants.
 */
export function validateNewAccountKdfConfig(config: KdfConfig): void {
  validateKdfConfig(config, { forNewAccount: true });
}

async function pbkdf2Sha256(
  passwordBytes: Uint8Array,
  saltBytes: Uint8Array,
  iterations: number,
  lengthBytes: number,
): Promise<Uint8Array<ArrayBuffer>> {
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(passwordBytes),
    { name: "PBKDF2" },
    false,
    ["deriveBits"],
  );

  const derivedBits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      hash: "SHA-256",
      salt: toArrayBufferView(saltBytes),
      iterations,
    },
    keyMaterial,
    lengthBytes * 8,
  );

  return new Uint8Array(derivedBits);
}

/**
 * Derives the 32-byte Bitwarden Master Key client-side.
 * - KdfType.PBKDF2_SHA256 (0): salt = UTF8(normalizedEmail)
 * - KdfType.Argon2id (1): salt = SHA-256(UTF8(normalizedEmail)), memory = kdfMemory * 1024 KiB
 * - With `saltOverride`: the given random per-account salt replaces the
 *   email-derived salt for both KDFs (L-CR-1 follow-up — random salt is
 *   stored by the server and returned by prelogin as `kdfSalt`; see
 *   `generateKdfSalt` / `deriveMasterKeyWithRandomSalt`).
 *
 * SECURITY (audit L-CR-1 — INTENTIONALLY UNCHANGED): the KDF salt is
 * deterministic from the user's email, NOT a per-account random salt. This is
 * a Bitwarden-compatibility requirement, not an oversight: the salt must be
 * derivable on any client from the email alone before login. It is unique per
 * user (emails are unique), so there is no shared rainbow table, but an
 * attacker who knows the victim's email can precompute for that victim, and
 * the same email + password yields the same master key on every instance.
 * A future OpenVault-native format could use a random 16–32B salt stored with
 * the account; that would break Bitwarden compatibility and is NOT done here.
 *
 * Zeroize (audit L-CR-5): the UTF-8 password bytes are wiped in `finally`
 * (every path, including errors). The returned master key is the caller's to
 * wipe once stretched/used — this function cannot wipe it for the caller.
 * JS zeroize is best-effort only: strings are immutable, the GC may retain
 * copies, and `crypto.subtle` may copy buffers internally. See spec §11.
 */
export async function deriveMasterKey(
  masterPassword: string,
  email: string,
  config: KdfConfig,
  saltOverride?: Uint8Array,
): Promise<Uint8Array<ArrayBuffer>> {
  validateKdfConfig(config);
  const passwordBytes = utf8ToBytes(masterPassword);
  const emailBytes = utf8ToBytes(normalizeEmail(email));

  try {
    if (config.kdf === KdfType.PBKDF2_SHA256) {
      const salt = saltOverride ?? emailBytes;
      return await pbkdf2Sha256(passwordBytes, salt, config.kdfIterations, 32);
    }

    const saltDigest =
      saltOverride ?? new Uint8Array(await crypto.subtle.digest("SHA-256", emailBytes));
    const memoryKiB = (config.kdfMemory ?? 64) * 1024;
    const parallelism = config.kdfParallelism ?? 4;

    const rawHash = await argon2id({
      password: passwordBytes,
      salt: saltDigest,
      iterations: config.kdfIterations,
      memorySize: memoryKiB,
      parallelism,
      hashLength: 32,
      outputType: "binary",
    });

    return toArrayBufferView(rawHash);
  } finally {
    // Best-effort wipe of the password material (see doc comment above).
    passwordBytes.fill(0);
  }
}

/**
 * Derives the Bitwarden Master Password Hash sent to the server for authentication.
 * PBKDF2-SHA256(password = masterKey, salt = UTF8(masterPassword), iterations = 1, dkLen = 32) -> Base64
 *
 * SECURITY — READ BEFORE TOUCHING (audit M-CR-3): the returned hash is a
 * CREDENTIAL EQUIVALENT TO THE MASTER PASSWORD (pass-the-hash). Anyone who
 * obtains it can log in as the user without knowing the master password, and
 * the server cannot tell a stolen hash from a real one. Therefore:
 *   - NEVER log it, NEVER put it in a URL/query string, NEVER include it in
 *     error messages, crash reports, or analytics. (Verified 2026-11-29:
 *     no logging call in `packages/crypto-core` prints it, and no code path
 *     here prints it — keep it that way.)
 *   - If compromise is suspected, the user MUST change the master password
 *     immediately (that rotates the hash).
 * The protocol itself is NOT changed here: keeping the Bitwarden-compatible
 * login flow is a deliberate compatibility decision. Mitigations that belong
 * to callers/server (out of scope for this package): require re-authentication
 * (master password or TOTP) for sensitive operations (master-password change,
 * Vault+ wipe, backup export); a future protocol version could add a
 * client-side proof such as SRP/OPAQUE instead of sending the hash.
 *
 * The `masterKey` argument is owned by the caller and is NOT wiped here.
 * The UTF-8 bytes of `masterPassword` used as PBKDF2 salt are wiped after use.
 */
export async function deriveMasterPasswordHash(
  masterKey: Uint8Array,
  masterPassword: string,
  iterations: 1 | 2 = 1,
): Promise<string> {
  if (masterKey.byteLength !== 32) {
    throw new Error("Master key must be 32 bytes");
  }
  const passwordBytes = utf8ToBytes(masterPassword);
  try {
    const hashBytes = await pbkdf2Sha256(masterKey, passwordBytes, iterations, 32);
    return bytesToBase64(hashBytes);
  } finally {
    passwordBytes.fill(0);
  }
}

/**
 * Raw RFC 5869 HKDF-Expand (SHA-256) WITHOUT HKDF-Extract, matching Bitwarden's stretchKey().
 * For outputSize <= 32, HKDF-Expand(PRK, info, 32) = HMAC-SHA256(PRK, info || 0x01).
 */
export async function hkdfExpandSha256(
  prk: Uint8Array,
  info: Uint8Array,
  outputLengthBytes = 32,
): Promise<Uint8Array<ArrayBuffer>> {
  if (outputLengthBytes <= 0 || outputLengthBytes > 255 * 32) {
    throw new Error("Invalid HKDF-Expand output length");
  }

  const hmacKey = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(prk),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );

  const hashLen = 32;
  const blocks = Math.ceil(outputLengthBytes / hashLen);
  const okm = new Uint8Array(new ArrayBuffer(blocks * hashLen));
  let prevBlock: Uint8Array = new Uint8Array(0);

  for (let i = 1; i <= blocks; i++) {
    const input = concatBytes(prevBlock, info, new Uint8Array([i]));
    const block = new Uint8Array(await crypto.subtle.sign("HMAC", hmacKey, input));
    okm.set(block, (i - 1) * hashLen);
    prevBlock = block;
  }

  return toArrayBufferView(okm.subarray(0, outputLengthBytes));
}

/**
 * Stretches the 32-byte Master Key into a 64-byte SymmetricKey (32B encKey + 32B macKey)
 * using Bitwarden's exact HKDF-Expand("enc") and HKDF-Expand("mac") scheme.
 */
export async function stretchMasterKey(masterKey: Uint8Array): Promise<SymmetricKey> {
  if (masterKey.byteLength !== 32) {
    throw new Error("Master key must be 32 bytes");
  }
  const [encKey, macKey] = await Promise.all([
    hkdfExpandSha256(masterKey, utf8ToBytes("enc"), 32),
    hkdfExpandSha256(masterKey, utf8ToBytes("mac"), 32),
  ]);
  const raw = concatBytes(encKey, macKey);
  return { encKey, macKey, raw };
}
