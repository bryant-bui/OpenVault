/**
 * Client-IP handling (L-BE-3).
 *
 * Only `CF-Connecting-IP` is trusted: Cloudflare sets it from the real TCP
 * peer, and it cannot be spoofed by a client talking to the Worker through
 * Cloudflare. `X-Forwarded-For` is client-controlled input and MUST NOT be
 * used as a fallback — anyone can forge it to evade IP rate limits or to
 * poison audit-log IP hashes.
 */
export function getClientIp(headers: Headers): string {
  return headers.get("CF-Connecting-IP") ?? "unknown";
}
