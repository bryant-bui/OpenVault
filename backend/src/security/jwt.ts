/**
 * Zero-dependency HS256 JWT signer & verifier backed by Web Crypto API
 * with constant-time signature verification and Bitwarden-compatible claims.
 *
 * Security properties (M-BE-5, L-BE-1):
 * - The payload carries ONLY `sub` plus a SHA-256 hash of the
 *   `security_stamp` — never the raw stamp, never the user's email/name.
 *   (Bitwarden clients read the email from `/api/accounts/profile` and
 *   `/api/sync`; nothing in the first-party clients decodes the JWT.)
 *   Rotating the stamp still invalidates outstanding tokens, because the
 *   middleware compares the stored stamp's hash against the claim.
 *   NOTE: tokens issued before this change carry the raw stamp and the
 *   email, so they will NOT verify anymore — every user must log in again
 *   once after deploy. That is an intentional, one-time breaking change.
 * - `kid` header + two secrets (`JWT_SIGNING_SECRET` = current,
 *   optional `JWT_SIGNING_SECRET_PREVIOUS`) enable rotation: new tokens are
 *   signed with the current secret; verification tries the `kid`-matched
 *   secret first, then the other one.
 * - `jti` (random UUID per token) gives every access token a unique id.
 * - Access TTL is capped at 1 hour (`MAX_ACCESS_TTL_SECONDS`); callers
 *   must clamp env-configured TTLs through `clampAccessTtlSeconds`.
 */

import type { AppEnv } from "../env.js";
import { sha256Hex } from "./password.js";

const encoder = new TextEncoder();
const decoder = new TextDecoder();

export const MAX_ACCESS_TTL_SECONDS = 3600;
export const MIN_ACCESS_TTL_SECONDS = 300;

export function clampAccessTtlSeconds(ttlSeconds: number): number {
  if (!Number.isFinite(ttlSeconds)) return MAX_ACCESS_TTL_SECONDS;
  return Math.min(Math.max(MIN_ACCESS_TTL_SECONDS, ttlSeconds), MAX_ACCESS_TTL_SECONDS);
}

export interface AccessTokenClaims {
  sub: string;
  /** SHA-256 hex of the user's security_stamp — NOT the stamp itself. */
  sstamp: string;
  iss: string;
  iat: number;
  nbf: number;
  exp: number;
  jti: string;
}

export interface JwtSecretEntry {
  kid: string;
  secret: string;
}

export const CURRENT_KEY_ID = "current";
export const PREVIOUS_KEY_ID = "previous";

/**
 * Resolve the signing secrets. `JWT_SIGNING_SECRET_PREVIOUS` is an
 * optional Cloudflare secret (set it via the dashboard / wrangler when
 * rotating; it is intentionally NOT declared in `cloudflare.config.ts` so
 * a deploy never blocks on provisioning it). Short previous secrets are
 * ignored here — `validateRequiredSecrets` throws for them at startup.
 */
export function resolveJwtSecrets(env: AppEnv): JwtSecretEntry[] {
  const secrets: JwtSecretEntry[] = [{ kid: CURRENT_KEY_ID, secret: env.JWT_SIGNING_SECRET }];
  const previous = (env as unknown as { JWT_SIGNING_SECRET_PREVIOUS?: string })
    .JWT_SIGNING_SECRET_PREVIOUS;
  if (previous && previous.length >= 32) {
    secrets.push({ kid: PREVIOUS_KEY_ID, secret: previous });
  }
  return secrets;
}

/** SHA-256 hex of a security_stamp, for embedding in / comparing JWT claims. */
export async function hashSecurityStamp(securityStamp: string): Promise<string> {
  return sha256Hex(securityStamp);
}

function base64UrlEncode(bytes: Uint8Array): string {
  let bin = "";
  for (let i = 0; i < bytes.length; i++) {
    bin += String.fromCharCode(bytes[i]!);
  }
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function base64UrlDecode(str: string): Uint8Array<ArrayBuffer> {
  let b64 = str.replace(/-/g, "+").replace(/_/g, "/");
  const pad = b64.length % 4;
  if (pad === 2) b64 += "==";
  else if (pad === 3) b64 += "=";
  else if (pad === 1) throw new Error("Invalid Base64URL");
  const bin = atob(b64);
  const out = new Uint8Array(new ArrayBuffer(bin.length));
  for (let i = 0; i < bin.length; i++) {
    out[i] = bin.charCodeAt(i);
  }
  return out;
}

async function importHmacKey(secret: string, usages: ("sign" | "verify")[]): Promise<CryptoKey> {
  if (!secret || secret.length < 32) {
    throw new Error("JWT_SIGNING_SECRET must be at least 32 characters");
  }
  return crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    usages,
  );
}

export async function signAccessToken(
  payload: { sub: string; sstamp: string },
  secret: string,
  ttlSeconds: number,
  kid: string = CURRENT_KEY_ID,
  issuer = "openvault",
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const fullClaims: AccessTokenClaims = {
    ...payload,
    iss: issuer,
    iat: now,
    nbf: now,
    exp: now + clampAccessTtlSeconds(ttlSeconds),
    jti: crypto.randomUUID(),
  };

  const headerPart = base64UrlEncode(
    encoder.encode(JSON.stringify({ alg: "HS256", typ: "JWT", kid })),
  );
  const payloadPart = base64UrlEncode(encoder.encode(JSON.stringify(fullClaims)));
  const signingInput = `${headerPart}.${payloadPart}`;

  const key = await importHmacKey(secret, ["sign"]);
  const signature = new Uint8Array(
    await crypto.subtle.sign("HMAC", key, encoder.encode(signingInput)),
  );
  return `${signingInput}.${base64UrlEncode(signature)}`;
}

export async function verifyAccessToken(
  token: string,
  secrets: JwtSecretEntry[],
  expectedIssuer = "openvault",
): Promise<AccessTokenClaims | null> {
  const parts = token.split(".");
  if (parts.length !== 3) return null;

  const [headerPart, payloadPart, sigPart] = parts as [string, string, string];
  if (!headerPart || !payloadPart || !sigPart) return null;

  try {
    const header = JSON.parse(decoder.decode(base64UrlDecode(headerPart))) as {
      alg?: string;
      typ?: string;
      kid?: string;
    };
    if (header.alg !== "HS256") return null;

    // Try the kid-matched secret first, then every other configured secret
    // (lets tokens signed with the previous secret keep working during rotation).
    const ordered =
      header.kid !== undefined
        ? [
            ...secrets.filter((s) => s.kid === header.kid),
            ...secrets.filter((s) => s.kid !== header.kid),
          ]
        : secrets;
    if (ordered.length === 0) return null;

    const providedSig = base64UrlDecode(sigPart);
    let signatureValid = false;
    for (const entry of ordered) {
      const key = await importHmacKey(entry.secret, ["sign"]);
      const expectedSig = await crypto.subtle.sign(
        "HMAC",
        key,
        encoder.encode(`${headerPart}.${payloadPart}`),
      );
      // Hash both to fixed 32 bytes before timingSafeEqual to avoid length side-channel
      const [a, b] = await Promise.all([
        crypto.subtle.digest("SHA-256", providedSig),
        crypto.subtle.digest("SHA-256", expectedSig),
      ]);
      if (crypto.subtle.timingSafeEqual(a, b)) {
        signatureValid = true;
        break;
      }
    }
    if (!signatureValid) return null;

    const claims = JSON.parse(decoder.decode(base64UrlDecode(payloadPart))) as AccessTokenClaims;
    const now = Math.floor(Date.now() / 1000);
    if (
      typeof claims.sub !== "string" ||
      claims.sub.length === 0 ||
      // sstamp must be the 64-hex-char SHA-256 of the stamp. Tokens issued
      // before the hash change carry the raw UUID stamp and fail here.
      typeof claims.sstamp !== "string" ||
      !/^[0-9a-f]{64}$/.test(claims.sstamp) ||
      typeof claims.jti !== "string" ||
      claims.jti.length === 0 ||
      claims.iss !== expectedIssuer ||
      typeof claims.exp !== "number" ||
      claims.exp <= now ||
      (typeof claims.nbf === "number" && claims.nbf > now + 30)
    ) {
      return null;
    }

    return claims;
  } catch {
    return null;
  }
}
