import { base32ToBytes } from "./bytes.js";

export type TotpAlgorithm = "SHA-1" | "SHA-256" | "SHA-512";

/**
 * TOTP validation limits (audit L-CR-4, unified TS ↔ Android per RFC 6238).
 * - Secret: decoded secret MUST be >= 80 bits (>= 16 Base32 chars). Shorter
 *   secrets (e.g. 4 chars ≈ 20 bits) are rejected — they used to be accepted
 *   and could generate codes from a trivially guessable secret.
 * - digits: 6–8 (was 6–10 in TS vs 6–8 on Android — now the same).
 * - period: 5–120 s, default 30 (was 1–300 in TS vs 5–120 on Android).
 * Android `TotpEngine.kt` mirrors these exact constants.
 * BREAKING NOTE: otpauth URIs with digits outside 6–8 or period outside
 * 5–120, and secrets under 80 bits, are now rejected instead of silently
 * accepted. Such entries must be re-issued by their provider.
 */
export const TOTP_MIN_SECRET_BITS = 80;
export const TOTP_MIN_SECRET_BYTES = 10; // 80 bits
export const TOTP_MIN_SECRET_BASE32_CHARS = 16;
export const TOTP_DIGITS_MIN = 6;
export const TOTP_DIGITS_MAX = 8;
export const TOTP_PERIOD_MIN_SECONDS = 5;
export const TOTP_PERIOD_MAX_SECONDS = 120;
export const TOTP_PERIOD_DEFAULT_SECONDS = 30;

/** Validates a raw Base32 TOTP secret (length only — format is checked on decode). */
export function validateTotpSecret(secret: string): void {
  if (typeof secret !== "string") {
    throw new Error("TOTP secret must be a string");
  }
  const cleaned = secret.toUpperCase().replace(/[\s\-=]+/g, "");
  if (cleaned.length < TOTP_MIN_SECRET_BASE32_CHARS) {
    throw new Error(
      `TOTP secret too short: ${cleaned.length} Base32 characters (minimum ${TOTP_MIN_SECRET_BASE32_CHARS}, i.e. ${TOTP_MIN_SECRET_BITS} bits)`,
    );
  }
}

export function validateTotpDigits(digits: number): void {
  if (!Number.isInteger(digits) || digits < TOTP_DIGITS_MIN || digits > TOTP_DIGITS_MAX) {
    throw new Error(`Invalid TOTP digits: ${digits} (expected ${TOTP_DIGITS_MIN}..${TOTP_DIGITS_MAX})`);
  }
}

export function validateTotpPeriod(period: number): void {
  if (!Number.isInteger(period) || period < TOTP_PERIOD_MIN_SECONDS || period > TOTP_PERIOD_MAX_SECONDS) {
    throw new Error(`Invalid TOTP period: ${period} (expected ${TOTP_PERIOD_MIN_SECONDS}..${TOTP_PERIOD_MAX_SECONDS} seconds)`);
  }
}

export interface TotpParams {
  secret: string;
  algorithm: TotpAlgorithm;
  digits: number;
  period: number;
  issuer?: string;
  label?: string;
}

export interface TotpCodeResult {
  code: string;
  period: number;
  remainingSeconds: number;
  expiresAtMs: number;
}

function normalizeAlgorithm(alg?: string | null): TotpAlgorithm {
  const upper = (alg ?? "SHA1").toUpperCase().replace(/[^A-Z0-9]/g, "");
  switch (upper) {
    case "SHA1":
      return "SHA-1";
    case "SHA256":
      return "SHA-256";
    case "SHA512":
      return "SHA-512";
    default:
      throw new Error(`Unsupported TOTP algorithm: ${alg}`);
  }
}

/**
 * Parses either a full `otpauth://totp/...` URI or a raw Base32 secret string.
 */
export function parseTotpInput(input: string): TotpParams {
  const trimmed = input.trim();
  if (!trimmed) {
    throw new Error("TOTP secret or URI is empty");
  }

  if (trimmed.toLowerCase().startsWith("otpauth://")) {
    const url = new URL(trimmed);
    if (url.hostname.toLowerCase() !== "totp") {
      throw new Error(`Unsupported OTP type: ${url.hostname}`);
    }
    const secret = url.searchParams.get("secret");
    if (!secret) {
      throw new Error("otpauth URI missing required 'secret' parameter");
    }
    const algorithm = normalizeAlgorithm(url.searchParams.get("algorithm"));
    const digitsRaw = url.searchParams.get("digits");
    const periodRaw = url.searchParams.get("period");
    const digits = digitsRaw ? parseInt(digitsRaw, 10) : 6;
    const period = periodRaw ? parseInt(periodRaw, 10) : TOTP_PERIOD_DEFAULT_SECONDS;

    validateTotpDigits(digits);
    validateTotpPeriod(period);
    validateTotpSecret(secret);

    const rawLabel = decodeURIComponent(url.pathname.replace(/^\/+/, ""));
    const issuerParam = url.searchParams.get("issuer") ?? undefined;
    const issuer = issuerParam || (rawLabel.includes(":") ? rawLabel.split(":")[0] : undefined);

    return {
      secret: secret.trim(),
      algorithm,
      digits,
      period,
      issuer,
      label: rawLabel || undefined,
    };
  }

  validateTotpSecret(trimmed);
  return {
    secret: trimmed,
    algorithm: "SHA-1",
    digits: 6,
    period: TOTP_PERIOD_DEFAULT_SECONDS,
  };
}

/**
 * Generates an RFC 6238 TOTP code using Web Crypto HMAC.
 */
export async function generateTotp(
  secretOrUri: string,
  timestampMs: number = Date.now(),
): Promise<TotpCodeResult> {
  const params = parseTotpInput(secretOrUri);
  // Enforce the >= 80-bit floor on the DECODED secret too (a 16-char Base32
  // string with heavy padding could otherwise decode to fewer bytes).
  const secretBytes = base32ToBytes(params.secret);
  if (secretBytes.byteLength < TOTP_MIN_SECRET_BYTES) {
    throw new Error(
      `TOTP secret too short: ${secretBytes.byteLength} bytes decoded (minimum ${TOTP_MIN_SECRET_BYTES} bytes / ${TOTP_MIN_SECRET_BITS} bits)`,
    );
  }

  const epochSeconds = Math.floor(timestampMs / 1000);
  const counter = BigInt(Math.floor(epochSeconds / params.period));

  const counterBuf = new ArrayBuffer(8);
  const counterView = new DataView(counterBuf);
  counterView.setBigUint64(0, counter, false);

  const hmacKey = await crypto.subtle.importKey(
    "raw",
    secretBytes,
    { name: "HMAC", hash: params.algorithm },
    false,
    ["sign"],
  );

  const digest = new Uint8Array(await crypto.subtle.sign("HMAC", hmacKey, counterBuf));
  const offset = (digest[digest.length - 1] ?? 0) & 0x0f;

  const binary =
    (((digest[offset] ?? 0) & 0x7f) << 24) |
    (((digest[offset + 1] ?? 0) & 0xff) << 16) |
    (((digest[offset + 2] ?? 0) & 0xff) << 8) |
    ((digest[offset + 3] ?? 0) & 0xff);

  const mod = 10 ** params.digits;
  const code = String(binary % mod).padStart(params.digits, "0");

  const elapsedInPeriod = epochSeconds % params.period;
  const remainingSeconds = params.period - elapsedInPeriod;
  const expiresAtMs = (epochSeconds + remainingSeconds) * 1000;

  return {
    code,
    period: params.period,
    remainingSeconds,
    expiresAtMs,
  };
}
