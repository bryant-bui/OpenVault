import type { AppEnv } from "../env.js";
import { sha256Hex } from "../security/password.js";

/**
 * Phishing domain list for Watchtower — zero-knowledge by design.
 *
 * Privacy flow (absolute): this server only downloads a PUBLIC list
 * of known phishing domains and hands that same generic list to the
 * authenticated app. The app matches the user's vault domains
 * against the list locally on the device. User domains, URLs,
 * passwords, and hashes of user domains are never sent here or to
 * the upstream source — there is no per-domain lookup endpoint.
 *
 * Source: Phishing.Database (MIT License, no API key), the
 * continuously re-validated "active phishing domains" file.
 * OpenPhish's free community feed was rejected: its terms restrict
 * commercial use and redistribution, and it only carries ~300 URLs.
 * PhishTank requires an app key for automated downloads.
 */
export const PHISHING_DOMAINS_R2_KEY = "_system/watchtower/phishing-domains.txt";
export const PHISHING_DOMAINS_GZ_R2_KEY =
  "_system/watchtower/phishing-domains.txt.gz";
export const PHISHING_SOURCE_NAME = "Phishing.Database";
export const PHISHING_SOURCE_ATTRIBUTION =
  "Phishing domain data from Phishing.Database (MIT License).";

const PHISHING_UPSTREAM_URL =
  "https://raw.githubusercontent.com/Phishing-Database/Phishing.Database/master/phishing-domains-ACTIVE.txt";

// The upstream file is ~11 MB / ~390k domains today. Bounds are
// sanity rails: a truncated or hijacked response must never replace
// a good snapshot with an empty/tiny list that would fake a clean
// scan, and a runaway file must not exhaust Worker memory.
const MIN_PHISHING_DOMAINS = 10_000;
const MAX_PHISHING_DOMAINS = 2_000_000;
const MAX_UPSTREAM_BYTES = 32 * 1024 * 1024;

/** Refresh when the snapshot is older than this (cron runs daily). */
export const PHISHING_STALE_AFTER_MS = 36 * 60 * 60 * 1000;

const DOMAIN_RE =
  /^(?=.{4,253}$)([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;

/**
 * Normalizes one raw list line to a bare lowercase host, or null
 * when the line is not a plausible domain. Accepts plain domains
 * (the upstream format) and, defensively, full URLs.
 */
export function normalizePhishingDomain(raw: string): string | null {
  let s = raw.trim().toLowerCase();
  if (!s || s.startsWith("#")) return null;
  s = s.replace(/^[a-z][a-z0-9+.-]*:\/\//, "");
  s = s.split("/")[0]?.split("?")[0]?.split("#")[0] ?? "";
  s = s.split("@").pop() ?? "";
  s = s.split(":")[0] ?? "";
  if (s.endsWith(".")) s = s.slice(0, -1);
  if (s.startsWith("www.")) s = s.slice(4);
  if (!DOMAIN_RE.test(s)) return null;
  return s;
}

/** Parses the upstream text file into a deduped, sorted domain list. */
export function parsePhishingDomains(text: string): string[] {
  const domains = new Set<string>();
  for (const line of text.split("\n")) {
    const domain = normalizePhishingDomain(line);
    if (domain) domains.add(domain);
    if (domains.size > MAX_PHISHING_DOMAINS) break;
  }
  return Array.from(domains).sort();
}

async function gzipText(text: string): Promise<ArrayBuffer> {
  const stream = new Blob([text])
    .stream()
    .pipeThrough(new CompressionStream("gzip"));
  return new Response(stream).arrayBuffer();
}

export interface PhishingSnapshotMeta {
  etag: string;
  updatedAt: string;
  count: number;
  bytes: number;
}

/**
 * Downloads the public list, validates it, and stores plain + gzip
 * copies in R2. Throws (leaving any previous snapshot untouched)
 * when the upstream response is missing, oversized, or implausibly
 * small.
 */
export async function syncPhishingDomainsToR2(
  env: AppEnv,
  fetchImpl: typeof fetch = fetch,
): Promise<PhishingSnapshotMeta> {
  const res = await fetchImpl(PHISHING_UPSTREAM_URL, {
    headers: {
      "User-Agent": "OpenVault-Watchtower-Sync/1.0",
      Accept: "text/plain",
    },
    signal: AbortSignal.timeout(30_000),
  });
  if (!res.ok) {
    throw new Error(`Phishing list fetch failed: status=${res.status}`);
  }
  const text = await res.text();
  const upstreamBytes = new TextEncoder().encode(text).byteLength;
  if (upstreamBytes > MAX_UPSTREAM_BYTES) {
    throw new Error(
      `Phishing list too large: ${upstreamBytes} bytes (cap ${MAX_UPSTREAM_BYTES})`,
    );
  }

  const domains = parsePhishingDomains(text);
  if (domains.length < MIN_PHISHING_DOMAINS) {
    throw new Error(
      `Phishing list implausibly small: ${domains.length} domains ` +
        `(floor ${MIN_PHISHING_DOMAINS}); keeping previous snapshot`,
    );
  }

  const body = domains.join("\n") + "\n";
  const bytes = new TextEncoder().encode(body).byteLength;
  const digest = await sha256Hex(body);
  const etag = `"${digest.slice(0, 32)}"`;
  const updatedAt = new Date().toISOString();
  const customMetadata = {
    etag,
    updatedAt,
    count: String(domains.length),
    source: PHISHING_SOURCE_NAME,
  };

  const gz = await gzipText(body);
  await Promise.all([
    env.BACKUPS.put(PHISHING_DOMAINS_R2_KEY, body, {
      httpMetadata: { contentType: "text/plain; charset=utf-8" },
      customMetadata,
    }),
    env.BACKUPS.put(PHISHING_DOMAINS_GZ_R2_KEY, gz, {
      httpMetadata: {
        contentType: "text/plain; charset=utf-8",
        contentEncoding: "gzip",
      },
      customMetadata,
    }),
  ]);

  return { etag, updatedAt, count: domains.length, bytes };
}

export interface PhishingSnapshot {
  /** Plain or gzip body, per `gzip`. Null only when no snapshot exists. */
  body: string | ArrayBuffer | null;
  gzip: boolean;
  etag: string | null;
  updatedAt: string | null;
  count: number | null;
  stale: boolean;
}

/**
 * Reads the stored snapshot. When it is missing or stale, one inline
 * refresh is attempted (the daily cron normally keeps it fresh);
 * a failed refresh still serves the stale snapshot rather than
 * erroring, and only a never-synced server with a dead upstream
 * returns body=null so the route can answer an honest 502 instead
 * of an empty list that would look like a clean scan.
 */
export async function readPhishingDomainsFromR2(
  env: AppEnv,
  options: { acceptGzip: boolean; fetchImpl?: typeof fetch },
): Promise<PhishingSnapshot> {
  const key = options.acceptGzip
    ? PHISHING_DOMAINS_GZ_R2_KEY
    : PHISHING_DOMAINS_R2_KEY;
  let obj = await env.BACKUPS.get(key);
  // A snapshot synced before the gzip copy existed (or vice versa):
  // fall back to whichever copy is present.
  let gzip = options.acceptGzip;
  if (!obj) {
    const fallbackKey = options.acceptGzip
      ? PHISHING_DOMAINS_R2_KEY
      : PHISHING_DOMAINS_GZ_R2_KEY;
    obj = await env.BACKUPS.get(fallbackKey);
    gzip = !options.acceptGzip;
  }

  const updatedAt = obj?.customMetadata?.["updatedAt"] ?? null;
  const updatedMs = updatedAt ? Date.parse(updatedAt) : Number.NaN;
  const stale =
    !obj ||
    !Number.isFinite(updatedMs) ||
    Date.now() - updatedMs > PHISHING_STALE_AFTER_MS;

  if (stale) {
    try {
      const meta = await syncPhishingDomainsToR2(env, options.fetchImpl);
      const fresh = await env.BACKUPS.get(key);
      if (fresh) {
        return {
          body: options.acceptGzip
            ? await fresh.arrayBuffer()
            : await fresh.text(),
          gzip: options.acceptGzip,
          etag: meta.etag,
          updatedAt: meta.updatedAt,
          count: meta.count,
          stale: false,
        };
      }
    } catch (err) {
      console.error(
        JSON.stringify({
          level: "warn",
          message: "phishing_list_sync_failed",
          error: err instanceof Error ? err.message : "unknown_error",
          servingStaleSnapshot: Boolean(obj),
        }),
      );
      if (!obj) {
        return {
          body: null,
          gzip: false,
          etag: null,
          updatedAt: null,
          count: null,
          stale: true,
        };
      }
    }
  }

  if (!obj) {
    return {
      body: null,
      gzip: false,
      etag: null,
      updatedAt: null,
      count: null,
      stale: true,
    };
  }
  const countRaw = Number.parseInt(obj.customMetadata?.["count"] ?? "", 10);
  return {
    body: gzip ? await obj.arrayBuffer() : await obj.text(),
    gzip,
    etag: obj.customMetadata?.["etag"] ?? null,
    updatedAt,
    count: Number.isFinite(countRaw) ? countRaw : null,
    stale,
  };
}
