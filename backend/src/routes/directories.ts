import { Hono } from "hono";
import type { AppEnv } from "../env.js";
import { requireAuth, type AuthVariables } from "../middleware/auth.js";
import { readSecurityIndexFromR2 } from "../services/directories.js";
import {
  PHISHING_SOURCE_ATTRIBUTION,
  PHISHING_SOURCE_NAME,
  readPhishingDomainsFromR2,
} from "../services/phishing.js";

export const directoryRoutes = new Hono<{
  Bindings: AppEnv;
  Variables: AuthVariables;
}>();

directoryRoutes.use("/api/directories/*", requireAuth);
directoryRoutes.use("/api/watchtower/*", requireAuth);

/**
 * Zero-Knowledge Security Index snapshot (2FA Directory + Passkeys Directory).
 * Client downloads once/day using ETag/304 and performs 100% of domain matching locally.
 */
directoryRoutes.get("/api/directories/security-index", async (c) => {
  const { body, etag } = await readSecurityIndexFromR2(c.env);
  const ifNoneMatch = c.req.header("If-None-Match");

  c.header("ETag", etag);
  c.header("Cache-Control", "private, max-age=86400");

  if (ifNoneMatch && ifNoneMatch.trim() === etag) {
    return c.body(null, 304);
  }

  c.header("Content-Type", "application/json; charset=utf-8");
  return c.body(body, 200);
});

/**
 * Phishing domain list (Phishing.Database, MIT License).
 *
 * Zero-knowledge: this serves the same generic public list to every
 * authenticated client. The app matches vault domains against it
 * locally on the device — user domains/URLs/passwords and hashes of
 * user domains never reach this server or the upstream source, and
 * there is deliberately no per-domain lookup parameter.
 */
directoryRoutes.get("/api/watchtower/phishing-domains", async (c) => {
  const acceptGzip = (c.req.header("Accept-Encoding") ?? "")
    .toLowerCase()
    .includes("gzip");
  const snapshot = await readPhishingDomainsFromR2(c.env, { acceptGzip });

  if (snapshot.body === null) {
    // Never synced and upstream unreachable: an honest error, not an
    // empty list the app could mistake for "no phishing found".
    return c.json(
      {
        error: "phishing_list_unavailable",
        message: "Phishing domain list is not available yet",
      },
      502,
    );
  }

  if (snapshot.etag) c.header("ETag", snapshot.etag);
  c.header("Cache-Control", "private, max-age=86400");
  c.header("Content-Type", "text/plain; charset=utf-8");
  c.header("X-Phishing-Source", PHISHING_SOURCE_NAME);
  c.header("X-Phishing-Attribution", PHISHING_SOURCE_ATTRIBUTION);
  if (snapshot.count !== null) {
    c.header("X-Phishing-Count", String(snapshot.count));
  }
  if (snapshot.updatedAt) {
    c.header("X-Phishing-Updated-At", snapshot.updatedAt);
  }
  if (snapshot.gzip) c.header("Content-Encoding", "gzip");
  return c.body(snapshot.body, 200);
});

/**
 * HIBP k-Anonymity Privacy Proxy:
 * Client computes SHA-1 locally and sends ONLY the 5-char hex prefix.
 * Worker strips user IP/User-Agent/Auth headers and proxies with Add-Padding: true.
 */
directoryRoutes.get("/api/watchtower/pwned-range/:prefix5", async (c) => {
  const prefixRaw = c.req.param("prefix5");
  if (!/^[0-9A-Fa-f]{5}$/.test(prefixRaw)) {
    return c.json(
      { error: "invalid_prefix", message: "Expected exactly 5 hexadecimal characters" },
      400,
    );
  }
  const prefix = prefixRaw.toUpperCase();

  let upstream: Response;
  try {
    upstream = await fetch(`https://api.pwnedpasswords.com/range/${prefix}`, {
      headers: {
        "Add-Padding": "true",
        "User-Agent": "OpenVault-Privacy-Proxy/1.0",
      },
      signal: AbortSignal.timeout(10_000),
    });
  } catch {
    return c.json({ error: "upstream_error", message: "HIBP lookup failed" }, 502);
  }

  if (!upstream.ok) {
    return c.json({ error: "upstream_error", message: "HIBP returned an error" }, 502);
  }

  const text = await upstream.text();
  c.header("Cache-Control", "private, max-age=86400");
  c.header("Content-Type", "text/plain; charset=utf-8");
  return c.body(text, 200);
});
