import type { AppEnv } from "../env.js";
import { sha256Hex } from "../security/password.js";

export const SECURITY_INDEX_R2_KEY = "_system/directories/security-index.json";

export interface TwoFaDirectoryEntry {
  methods: string[];
  doc?: string;
}

export interface PasskeyDirectoryEntry {
  passwordless?: string;
  mfa?: string;
  doc?: string;
}

export interface SecurityIndexSnapshot {
  schemaVersion: 1;
  updatedAt: string;
  attribution: string;
  twoFa: Record<string, TwoFaDirectoryEntry>;
  passkeys: Record<string, PasskeyDirectoryEntry>;
}

const TWO_FA_TOTP_URL = "https://api.2fa.directory/v4/totp.json";
const TWO_FA_ALL_URL = "https://api.2fa.directory/v4/all.json";
const PASSKEYS_SUPPORTED_URL = "https://passkeys-api.2fa.directory/v1/supported.json";

export function normalizeDomain(raw: string): string | null {
  let s = raw.trim().toLowerCase();
  if (!s) return null;
  s = s.replace(/^[a-z][a-z0-9+.-]*:\/\//, "");
  s = s.split("/")[0]?.split("?")[0]?.split("#")[0] ?? "";
  s = s.split(":")[0] ?? "";
  if (s.startsWith("www.")) s = s.slice(4);
  if (!s || !s.includes(".") || /\s/.test(s)) return null;
  return s;
}

function asRecord(value: unknown): Record<string, unknown> | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  return value as Record<string, unknown>;
}

function extractEntries(raw: unknown): Array<[string, Record<string, unknown>]> {
  const out: Array<[string, Record<string, unknown>]> = [];
  if (Array.isArray(raw)) {
    for (const item of raw) {
      if (Array.isArray(item) && item.length >= 2 && typeof item[0] === "string") {
        const rec = asRecord(item[1]);
        if (rec) out.push([item[0], rec]);
      } else {
        const rec = asRecord(item);
        if (rec && typeof rec["domain"] === "string") {
          out.push([rec["domain"], rec]);
        }
      }
    }
    return out;
  }
  const obj = asRecord(raw);
  if (!obj) return out;
  for (const [key, val] of Object.entries(obj)) {
    const rec = asRecord(val);
    if (rec) out.push([key, rec]);
  }
  return out;
}

function mergeTwoFaRecord(
  target: Record<string, TwoFaDirectoryEntry>,
  raw: unknown,
  defaultMethods: string[],
): void {
  for (const [key, rec] of extractEntries(raw)) {
    const domains = new Set<string>();
    const mainDomain = normalizeDomain(typeof rec["domain"] === "string" ? rec["domain"] : key);
    if (mainDomain) domains.add(mainDomain);
    if (Array.isArray(rec["additional-domains"])) {
      for (const extra of rec["additional-domains"]) {
        if (typeof extra === "string") {
          const d = normalizeDomain(extra);
          if (d) domains.add(d);
        }
      }
    }
    if (domains.size === 0) continue;

    const rawMethods = Array.isArray(rec["tfa"])
      ? rec["tfa"].filter((m): m is string => typeof m === "string" && m.length > 0)
      : [];
    const methods = rawMethods.length > 0 ? rawMethods : defaultMethods;
    const doc = typeof rec["documentation"] === "string" && rec["documentation"].length > 0
      ? rec["documentation"]
      : undefined;

    for (const domain of domains) {
      const existing = target[domain];
      const mergedMethods = Array.from(new Set([...(existing?.methods ?? []), ...methods]));
      target[domain] = {
        methods: mergedMethods,
        ...(doc ?? existing?.doc ? { doc: doc ?? existing?.doc } : {}),
      };
    }
  }
}

function mergePasskeysRecord(
  target: Record<string, PasskeyDirectoryEntry>,
  raw: unknown,
): void {
  for (const [key, rec] of extractEntries(raw)) {
    const domain = normalizeDomain(typeof rec["domain"] === "string" ? rec["domain"] : key);
    if (!domain) continue;
    const passwordless = typeof rec["passwordless"] === "string" ? rec["passwordless"] : undefined;
    const mfa = typeof rec["mfa"] === "string" ? rec["mfa"] : undefined;
    const doc = typeof rec["documentation"] === "string" && rec["documentation"].length > 0
      ? rec["documentation"]
      : undefined;
    target[domain] = {
      ...(passwordless ? { passwordless } : {}),
      ...(mfa ? { mfa } : {}),
      ...(doc ? { doc } : {}),
    };
  }
}

export function buildSecurityIndexSnapshot(
  twoFaTotpRaw: unknown,
  twoFaAllRaw: unknown,
  passkeysRaw: unknown,
  updatedAt = new Date().toISOString(),
): SecurityIndexSnapshot {
  const twoFa: Record<string, TwoFaDirectoryEntry> = {};
  mergeTwoFaRecord(twoFa, twoFaAllRaw, []);
  mergeTwoFaRecord(twoFa, twoFaTotpRaw, ["totp"]);

  const passkeys: Record<string, PasskeyDirectoryEntry> = {};
  mergePasskeysRecord(passkeys, passkeysRaw);

  return {
    schemaVersion: 1,
    updatedAt,
    attribution:
      "Data sourced from 2FA Directory and Passkeys Directory by 2factorauth (MIT License).",
    twoFa,
    passkeys,
  };
}

async function computeEtag(body: string): Promise<string> {
  const digest = await sha256Hex(body);
  return `"${digest.slice(0, 32)}"`;
}

export async function syncSecurityDirectoriesToR2(
  env: AppEnv,
  fetchImpl: typeof fetch = fetch,
): Promise<{
  etag: string;
  updatedAt: string;
  twoFaCount: number;
  passkeyCount: number;
  bytes: number;
}> {
  const init: RequestInit = {
    headers: {
      "User-Agent": "OpenVault-Directory-Sync/1.0",
      Accept: "application/json",
    },
    signal: AbortSignal.timeout(15_000),
  };

  const [totpRes, allRes, passkeysRes] = await Promise.all([
    fetchImpl(TWO_FA_TOTP_URL, init),
    fetchImpl(TWO_FA_ALL_URL, init),
    fetchImpl(PASSKEYS_SUPPORTED_URL, init),
  ]);

  if (!totpRes.ok || !allRes.ok || !passkeysRes.ok) {
    throw new Error(
      `Directory fetch failed: totp=${totpRes.status} all=${allRes.status} passkeys=${passkeysRes.status}`,
    );
  }

  const [totpRaw, allRaw, passkeysRaw] = await Promise.all([
    totpRes.json(),
    allRes.json(),
    passkeysRes.json(),
  ]);

  const updatedAt = new Date().toISOString();
  const snapshot = buildSecurityIndexSnapshot(totpRaw, allRaw, passkeysRaw, updatedAt);
  const body = JSON.stringify(snapshot);
  const etag = await computeEtag(body);

  await env.BACKUPS.put(SECURITY_INDEX_R2_KEY, body, {
    httpMetadata: {
      contentType: "application/json; charset=utf-8",
    },
    customMetadata: {
      etag,
      updatedAt,
    },
  });

  return {
    etag,
    updatedAt,
    twoFaCount: Object.keys(snapshot.twoFa).length,
    passkeyCount: Object.keys(snapshot.passkeys).length,
    bytes: new TextEncoder().encode(body).byteLength,
  };
}

export async function readSecurityIndexFromR2(
  env: AppEnv,
): Promise<{ body: string; etag: string; updatedAt: string | null }> {
  const obj = await env.BACKUPS.get(SECURITY_INDEX_R2_KEY);
  if (!obj) {
    const emptySnapshot = buildSecurityIndexSnapshot([], {}, {}, new Date(0).toISOString());
    const body = JSON.stringify(emptySnapshot);
    const etag = await computeEtag(body);
    return { body, etag, updatedAt: emptySnapshot.updatedAt };
  }

  const body = await obj.text();
  const etag = obj.customMetadata?.["etag"] ?? (await computeEtag(body));
  const updatedAt = obj.customMetadata?.["updatedAt"] ?? null;
  return { body, etag, updatedAt };
}
