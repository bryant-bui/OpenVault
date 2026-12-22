import {
  base64ToBytes,
  bytesToBase64,
  bytesToUtf8,
  concatBytes,
  constantTimeEqual,
  randomBytes,
  toArrayBufferView,
  utf8ToBytes,
} from "./bytes.js";
import { EncryptionType, type SymmetricKey } from "./types.js";

export class InvalidCipherStringError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "InvalidCipherStringError";
  }
}

export class MacVerificationError extends Error {
  constructor(message = "CipherString MAC verification failed") {
    super(message);
    this.name = "MacVerificationError";
  }
}

/**
 * AAD-bound CipherStrings (audit M-CR-2) — DEFAULT OFF.
 *
 * Bitwarden Type 2 MACs only `iv || ct`, so a valid encrypted field can be
 * cut-and-pasted from one cipher/field to another (e.g. swap `login.password`
 * between items) and still verify. The Type 7 format below binds each
 * ciphertext to its context (`cipherId` + field name) via the MAC.
 *
 * `CIPHER_AAD_ENABLED_DEFAULT = false` is deliberate: Type 7 is NOT
 * Bitwarden-compatible — the server schema (`schemas/bitwarden.ts`) only
 * accepts the `2.` shape, and stock Bitwarden clients cannot read `7.`.
 * Callers must opt in explicitly (`encryptBytesWithAad` /
 * `encryptCipherWithAad`) AND only after the server schema is updated.
 * `decryptBytesAuto` reads both formats so migration can be gradual.
 * The limitation of Type 2 is recorded in the threat model (spec §11).
 */
export const CIPHER_AAD_ENABLED_DEFAULT = false;

/** Domain-separation prefix for Type 7 MACs (never collides with Type 2). */
const CIPHER_AAD_DOMAIN = "OV-CipherString-AAD-v1";

/**
 * Builds the AAD string binding a ciphertext to its owner cipher + field.
 * Example: `buildCipherAad("c1a2…", "login.password")`.
 * The AAD is NOT stored in the CipherString — the caller supplies the same
 * value at decrypt time, exactly like AES-GCM additional data.
 */
export function buildCipherAad(cipherId: string, fieldName: string): string {
  const id = cipherId.trim();
  const field = fieldName.trim();
  if (!id || !field) {
    throw new Error("Cipher AAD requires a non-empty cipherId and fieldName");
  }
  if (id.includes(":") || field.includes(":")) {
    throw new Error("Cipher AAD cipherId and fieldName must not contain ':'");
  }
  return `${id}:${field}`;
}

function buildType7MacInput(
  aad: Uint8Array,
  iv: Uint8Array,
  ciphertext: Uint8Array,
): Uint8Array<ArrayBuffer> {
  return concatBytes(utf8ToBytes(CIPHER_AAD_DOMAIN), new Uint8Array([0]), aad, new Uint8Array([0]), iv, ciphertext);
}

export function splitSymmetricKey(rawKey: Uint8Array): SymmetricKey {
  if (rawKey.byteLength !== 64) {
    throw new Error(`SymmetricKey must be 64 bytes, got ${rawKey.byteLength}`);
  }
  const raw = toArrayBufferView(rawKey);
  const encKey = toArrayBufferView(raw.subarray(0, 32));
  const macKey = toArrayBufferView(raw.subarray(32, 64));
  return { encKey, macKey, raw };
}

export function generateUserSymmetricKey(): SymmetricKey {
  return splitSymmetricKey(randomBytes(64));
}

async function computeHmacSha256(
  macKey: Uint8Array,
  data: Uint8Array,
): Promise<Uint8Array<ArrayBuffer>> {
  const key = await crypto.subtle.importKey(
    "raw",
    toArrayBufferView(macKey),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const mac = await crypto.subtle.sign("HMAC", key, toArrayBufferView(data));
  return new Uint8Array(mac);
}

/**
 * Encrypts raw bytes into a Bitwarden Type 2 CipherString:
 *   2.<Base64_IV>|<Base64_Ciphertext>|<Base64_MAC>
 * Optional deterministic IV is accepted strictly for test vector verification.
 */
export async function encryptBytes(
  plaintext: Uint8Array,
  key: SymmetricKey,
  explicitIv?: Uint8Array,
): Promise<string> {
  const iv = explicitIv ? toArrayBufferView(explicitIv) : randomBytes(16);
  if (iv.byteLength !== 16) {
    throw new Error("AES-CBC IV must be 16 bytes");
  }

  const aesKey = await crypto.subtle.importKey(
    "raw",
    key.encKey,
    { name: "AES-CBC" },
    false,
    ["encrypt"],
  );

  const ciphertext = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-CBC", iv },
      aesKey,
      toArrayBufferView(plaintext),
    ),
  );

  const macInput = concatBytes(iv, ciphertext);
  const mac = await computeHmacSha256(key.macKey, macInput);

  return `${EncryptionType.AesCbc256_HmacSha256_B64}.${bytesToBase64(iv)}|${bytesToBase64(ciphertext)}|${bytesToBase64(mac)}`;
}

export async function encryptString(
  plaintext: string,
  key: SymmetricKey,
  explicitIv?: Uint8Array,
): Promise<string> {
  return encryptBytes(utf8ToBytes(plaintext), key, explicitIv);
}

/**
 * Encrypts raw bytes into an OpenVault Type 7 AAD-bound CipherString:
 *   7.<Base64_IV>|<Base64_Ciphertext>|<Base64_MAC>
 * with `mac = HMAC-SHA256(macKey, "OV-CipherString-AAD-v1" || 0x00 || aad
 * || 0x00 || iv || ct)`. The AAD is context supplied by the caller
 * (see `buildCipherAad`) and is NOT stored in the string.
 *
 * OPT-IN ONLY — see `CIPHER_AAD_ENABLED_DEFAULT`. Do not use until the
 * server schema accepts the `7.` prefix; Type 2 remains the default.
 */
export async function encryptBytesWithAad(
  plaintext: Uint8Array,
  key: SymmetricKey,
  aad: string | Uint8Array,
  explicitIv?: Uint8Array,
): Promise<string> {
  const aadBytes = typeof aad === "string" ? utf8ToBytes(aad) : toArrayBufferView(aad);
  if (aadBytes.byteLength === 0) {
    throw new Error("Cipher AAD must not be empty");
  }
  const iv = explicitIv ? toArrayBufferView(explicitIv) : randomBytes(16);
  if (iv.byteLength !== 16) {
    throw new Error("AES-CBC IV must be 16 bytes");
  }

  const aesKey = await crypto.subtle.importKey(
    "raw",
    key.encKey,
    { name: "AES-CBC" },
    false,
    ["encrypt"],
  );

  const ciphertext = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-CBC", iv },
      aesKey,
      toArrayBufferView(plaintext),
    ),
  );

  const mac = await computeHmacSha256(key.macKey, buildType7MacInput(aadBytes, iv, ciphertext));

  return `${EncryptionType.AesCbc256_HmacSha256_B64_Aad}.${bytesToBase64(iv)}|${bytesToBase64(ciphertext)}|${bytesToBase64(mac)}`;
}

export async function encryptStringWithAad(
  plaintext: string,
  key: SymmetricKey,
  aad: string | Uint8Array,
  explicitIv?: Uint8Array,
): Promise<string> {
  return encryptBytesWithAad(utf8ToBytes(plaintext), key, aad, explicitIv);
}

export interface ParsedType2CipherString {
  encType: EncryptionType.AesCbc256_HmacSha256_B64;
  iv: Uint8Array<ArrayBuffer>;
  ciphertext: Uint8Array<ArrayBuffer>;
  mac: Uint8Array<ArrayBuffer>;
}

export interface ParsedType7CipherString {
  encType: EncryptionType.AesCbc256_HmacSha256_B64_Aad;
  iv: Uint8Array<ArrayBuffer>;
  ciphertext: Uint8Array<ArrayBuffer>;
  mac: Uint8Array<ArrayBuffer>;
}

export function parseType7CipherString(cipherString: string): ParsedType7CipherString {
  if (typeof cipherString !== "string" || !cipherString.startsWith("7.")) {
    throw new InvalidCipherStringError("Only OpenVault Type 7 AAD CipherString (7.iv|ct|mac) is supported here");
  }
  const parsed = parseType2CipherString(`2.${cipherString.slice(2)}`);
  return { ...parsed, encType: EncryptionType.AesCbc256_HmacSha256_B64_Aad };
}

export function parseType2CipherString(cipherString: string): ParsedType2CipherString {
  if (typeof cipherString !== "string" || !cipherString.startsWith("2.")) {
    throw new InvalidCipherStringError(
      "Only Bitwarden Encryption Type 2 (2.iv|ct|mac) is supported here — for OpenVault Type 7 AAD strings use decryptBytesWithAad/decryptBytesAuto",
    );
  }
  const payload = cipherString.slice(2);
  const parts = payload.split("|");
  if (parts.length !== 3 || !parts[0] || !parts[1] || !parts[2]) {
    throw new InvalidCipherStringError("Malformed Type 2 CipherString");
  }

  let iv: Uint8Array<ArrayBuffer>;
  let ciphertext: Uint8Array<ArrayBuffer>;
  let mac: Uint8Array<ArrayBuffer>;
  try {
    iv = base64ToBytes(parts[0]);
    ciphertext = base64ToBytes(parts[1]);
    mac = base64ToBytes(parts[2]);
  } catch {
    throw new InvalidCipherStringError("Invalid Base64 in CipherString");
  }

  if (iv.byteLength !== 16) {
    throw new InvalidCipherStringError(`Invalid IV length: ${iv.byteLength}`);
  }
  if (mac.byteLength !== 32) {
    throw new InvalidCipherStringError(`Invalid MAC length: ${mac.byteLength}`);
  }
  if (ciphertext.byteLength < 16 || ciphertext.byteLength % 16 !== 0) {
    throw new InvalidCipherStringError(`Invalid AES-CBC ciphertext length: ${ciphertext.byteLength}`);
  }

  return {
    encType: EncryptionType.AesCbc256_HmacSha256_B64,
    iv,
    ciphertext,
    mac,
  };
}

/**
 * Decrypts a Bitwarden Type 2 CipherString using strict Encrypt-then-MAC verification.
 * Always verifies HMAC-SHA256 in constant time BEFORE invoking AES-CBC decrypt.
 */
export async function decryptBytes(
  cipherString: string,
  key: SymmetricKey,
): Promise<Uint8Array<ArrayBuffer>> {
  const { iv, ciphertext, mac } = parseType2CipherString(cipherString);

  const expectedMac = await computeHmacSha256(key.macKey, concatBytes(iv, ciphertext));
  if (!constantTimeEqual(expectedMac, mac)) {
    throw new MacVerificationError();
  }

  const aesKey = await crypto.subtle.importKey(
    "raw",
    key.encKey,
    { name: "AES-CBC" },
    false,
    ["decrypt"],
  );

  const plaintext = await crypto.subtle.decrypt(
    { name: "AES-CBC", iv },
    aesKey,
    ciphertext,
  );
  return new Uint8Array(plaintext);
}

export async function decryptString(
  cipherString: string,
  key: SymmetricKey,
): Promise<string> {
  const bytes = await decryptBytes(cipherString, key);
  return bytesToUtf8(bytes);
}

/**
 * Decrypts an OpenVault Type 7 AAD-bound CipherString. The caller MUST pass
 * the exact same AAD used at encryption time (cipherId + field name);
 * any other context — including the same ciphertext transplanted into a
 * different cipher/field — fails MAC verification.
 */
export async function decryptBytesWithAad(
  cipherString: string,
  key: SymmetricKey,
  aad: string | Uint8Array,
): Promise<Uint8Array<ArrayBuffer>> {
  const { iv, ciphertext, mac } = parseType7CipherString(cipherString);
  const aadBytes = typeof aad === "string" ? utf8ToBytes(aad) : toArrayBufferView(aad);
  if (aadBytes.byteLength === 0) {
    throw new Error("Cipher AAD must not be empty");
  }

  const expectedMac = await computeHmacSha256(key.macKey, buildType7MacInput(aadBytes, iv, ciphertext));
  if (!constantTimeEqual(expectedMac, mac)) {
    throw new MacVerificationError();
  }

  const aesKey = await crypto.subtle.importKey(
    "raw",
    key.encKey,
    { name: "AES-CBC" },
    false,
    ["decrypt"],
  );

  const plaintext = await crypto.subtle.decrypt(
    { name: "AES-CBC", iv },
    aesKey,
    ciphertext,
  );
  return new Uint8Array(plaintext);
}

export async function decryptStringWithAad(
  cipherString: string,
  key: SymmetricKey,
  aad: string | Uint8Array,
): Promise<string> {
  const bytes = await decryptBytesWithAad(cipherString, key, aad);
  return bytesToUtf8(bytes);
}

/**
 * Migration-friendly decryption: accepts legacy Type 2 (`2.`, no AAD) and
 * Type 7 (`7.`, AAD required) strings. For Type 7 the caller must supply
 * the AAD; omitting it throws. New code that reads vault fields should use
 * this so old and new ciphers coexist during rollout.
 */
export async function decryptBytesAuto(
  cipherString: string,
  key: SymmetricKey,
  aad?: string | Uint8Array,
): Promise<Uint8Array<ArrayBuffer>> {
  if (typeof cipherString === "string" && cipherString.startsWith("7.")) {
    if (aad === undefined) {
      throw new InvalidCipherStringError(
        "Type 7 CipherString requires its AAD (cipherId + field name) to decrypt",
      );
    }
    return decryptBytesWithAad(cipherString, key, aad);
  }
  return decryptBytes(cipherString, key);
}

export async function decryptStringAuto(
  cipherString: string,
  key: SymmetricKey,
  aad?: string | Uint8Array,
): Promise<string> {
  const bytes = await decryptBytesAuto(cipherString, key, aad);
  return bytesToUtf8(bytes);
}

export async function protectSymmetricKey(
  userSymmetricKey: SymmetricKey,
  stretchedMasterKey: SymmetricKey,
  explicitIv?: Uint8Array,
): Promise<string> {
  return encryptBytes(userSymmetricKey.raw, stretchedMasterKey, explicitIv);
}

export async function unprotectSymmetricKey(
  protectedKeyCipherString: string,
  stretchedMasterKey: SymmetricKey,
): Promise<SymmetricKey> {
  const raw = await decryptBytes(protectedKeyCipherString, stretchedMasterKey);
  return splitSymmetricKey(raw);
}

export interface ProtectedRsaKeyPair {
  /** Base64 SPKI public key (Bitwarden profile.keys.publicKey) */
  publicKey: string;
  /** Type 2 CipherString of PKCS#8 private key encrypted with userSymmetricKey */
  encryptedPrivateKey: string;
}

/**
 * Generates an RSA-2048 OAEP keypair, private key protected as a Type 2
 * CipherString under the userSymmetricKey.
 *
 * Audit L-CR-3 (follow-up 2026-11-29): RSA-OAEP now ALWAYS uses SHA-256.
 * The old `{ hash: "SHA-1" }` opt-in was removed outright — a repo-wide
 * search showed no code path ever passed SHA-1 (the only caller,
 * extension REGISTER, used the default), and no code in this repo
 * decrypts anything with the RSA private key at all. The keypair exists
 * solely for Bitwarden compatibility: the public key is published in the
 * user profile and the encrypted private key is stored, nothing more.
 * If RSA is ever used for real decryption/sharing, that flow must be
 * specified, reviewed, and tested separately — do not silently start using it.
 */
export async function generateProtectedRsaKeyPair(
  userSymmetricKey: SymmetricKey,
): Promise<ProtectedRsaKeyPair> {
  const generated = await crypto.subtle.generateKey(
    {
      name: "RSA-OAEP",
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: "SHA-256",
    },
    true,
    ["encrypt", "decrypt"],
  );
  if (!("publicKey" in generated)) {
    throw new Error("Expected RSA CryptoKeyPair");
  }

  const [spki, pkcs8] = await Promise.all([
    crypto.subtle.exportKey("spki", generated.publicKey),
    crypto.subtle.exportKey("pkcs8", generated.privateKey),
  ]);
  if (!(spki instanceof ArrayBuffer) || !(pkcs8 instanceof ArrayBuffer)) {
    throw new Error("Expected ArrayBuffer RSA key exports");
  }

  const encryptedPrivateKey = await encryptBytes(new Uint8Array(pkcs8), userSymmetricKey);
  return {
    publicKey: bytesToBase64(new Uint8Array(spki)),
    encryptedPrivateKey,
  };
}
