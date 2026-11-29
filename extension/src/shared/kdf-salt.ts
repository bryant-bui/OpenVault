import { parseKdfSaltB64 } from "@openvault/crypto-core";

/**
 * L-CR-1 follow-up: resolves the KDF salt for a login / unlock / re-auth.
 * Precedence: server-returned prelogin salt (authoritative — the server
 * stores it) > locally cached salt from a previous login on this device >
 * undefined (legacy email-derived salt). A random salt is NEVER invented
 * here: if neither the server nor the local cache has one, the account is
 * legacy and must keep deriving from the email, or other devices could
 * not log in. See the wire contract in `packages/crypto-core/src/kdf.ts`.
 */
export function resolveKdfSalt(
  serverSaltB64?: string | null,
  cachedSaltB64?: string | null,
): Uint8Array | undefined {
  const b64 = serverSaltB64 ?? cachedSaltB64 ?? undefined;
  if (!b64) return undefined;
  try {
    return parseKdfSaltB64(b64);
  } catch {
    // A malformed stored salt must not brick login: fall back to the
    // legacy email salt (the derived key will simply fail to unwrap,
    // surfacing as a wrong-password error, as before).
    return undefined;
  }
}
