import type { CipherPayload } from "@openvault/crypto-core";
import type { AutofillCandidate } from "./types.js";

const MULTI_PART_TLDS = new Set([
  "co.uk",
  "org.uk",
  "ac.uk",
  "gov.uk",
  "com.au",
  "net.au",
  "org.au",
  "com.vn",
  "net.vn",
  "org.vn",
  "edu.vn",
  "gov.vn",
  "co.jp",
  "ne.jp",
  "or.jp",
  "com.sg",
  "com.br",
  "com.cn",
  "co.kr",
  "co.in",
  "com.tw",
  "com.hk",
  "co.nz",
  "com.mx",
  // Common public-suffix hosting platforms: without these, any tenant
  // (e.g. attacker.github.io) would share a "base domain" with the victim.
  "github.io",
  "gitlab.io",
  "vercel.app",
  "netlify.app",
  "pages.dev",
  "workers.dev",
  "herokuapp.com",
  "firebaseapp.com",
  "web.app",
  "azurewebsites.net",
  "cloudfront.net",
  "appspot.com",
  "s3.amazonaws.com",
]);

/**
 * Legacy hidden custom field from the old per-item subdomain opt-in.
 * Subdomain autofill is now a global Security setting, default ON;
 * this field is ignored for matching and stripped on save.
 */
export const OV_ALLOW_SUBDOMAIN_FIELD = "_ov_allow_subdomain";

export function isSubdomainAllowedForCipher(
  cipher: Pick<CipherPayload, "fields">,
): boolean {
  return Boolean(
    cipher.fields?.some(
      (f) => f.name === OV_ALLOW_SUBDOMAIN_FIELD && f.value?.trim().toLowerCase() === "true",
    ),
  );
}

export interface ParsedUrlParts {
  hostname: string;
  protocol: "http:" | "https:";
}

export function parseUrlParts(rawUrl: string | null | undefined): ParsedUrlParts | null {
  if (!rawUrl) return null;
  const trimmed = rawUrl.trim();
  if (!trimmed) return null;
  try {
    const withProto = /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(trimmed)
      ? trimmed
      : `https://${trimmed}`;
    const url = new URL(withProto);
    if (url.protocol !== "http:" && url.protocol !== "https:") return null;
    return { hostname: url.hostname.toLowerCase(), protocol: url.protocol };
  } catch {
    return null;
  }
}

export function parseHostname(rawUrl: string | null | undefined): string | null {
  if (!rawUrl) return null;
  const trimmed = rawUrl.trim();
  if (!trimmed) return null;
  try {
    const withProto = /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(trimmed)
      ? trimmed
      : `https://${trimmed}`;
    const url = new URL(withProto);
    if (url.protocol !== "http:" && url.protocol !== "https:") return null;
    return url.hostname.toLowerCase();
  } catch {
    return null;
  }
}

export function getBaseDomain(hostname: string): string {
  const clean = hostname.toLowerCase().replace(/^www\./, "");
  // IPv4 / localhost
  if (clean === "localhost" || /^\d{1,3}(\.\d{1,3}){3}$/.test(clean) || clean.includes(":")) {
    return clean;
  }
  const parts = clean.split(".").filter(Boolean);
  if (parts.length <= 2) return clean;
  const lastTwo = parts.slice(-2).join(".");
  if (MULTI_PART_TLDS.has(lastTwo) && parts.length >= 3) {
    return parts.slice(-3).join(".");
  }
  return lastTwo;
}

export interface UriMatchResult {
  /** 0 = no match, 100 = exact host, 95 = www-variant, 75 = subdomain (opt-in only) */
  score: number;
  /**
   * True when the stored URI is plain http:// but the page is https://.
   * The match is still usable (upgrading scheme is safe), but the UI should
   * warn the user. The reverse (stored https://, page http://) never matches.
   */
  schemeWarning: boolean;
}

export interface ScoreUriMatchOptions {
  /**
   * Allow a shared-base-domain (subdomain) match at 75. Callers pass
   * the global Security setting (default on).
   */
  allowSubdomain?: boolean;
  /**
   * Bitwarden URI match mode: null/0 = default domain rules, 1 = host only,
   * 2 = starts-with, 3 = exact URL, 4 = regular expression (refused here),
   * 5 = never (refused).
   */
  match?: number | null;
}

/**
 * Scores one stored URI against the page URL (H-EX-3).
 * - Never autofills an http:// page from an item stored as https://.
 * - Subdomain matches (75) when the global setting is on (default);
 *   off means only exact host (100) or www (95) match.
 * - Honors the item's URI `match` mode: Never (5) and RegEx (4) never match.
 */
export function scoreUriMatch(
  pageUrl: string,
  storedUri: string | null | undefined,
  options: ScoreUriMatchOptions = {},
): UriMatchResult {
  const none: UriMatchResult = { score: 0, schemeWarning: false };
  const matchMode = options.match ?? 0;
  if (matchMode === 5 || matchMode === 4) return none;

  const page = parseUrlParts(pageUrl);
  const stored = parseUrlParts(storedUri);
  if (!page || !stored) return none;

  // Never downgrade: an item saved from https:// must never fill on http://.
  if (stored.protocol === "https:" && page.protocol === "http:") return none;
  const schemeWarning = stored.protocol === "http:" && page.protocol === "https:";

  const pageHost = page.hostname;
  const storedHost = stored.hostname;

  if (matchMode === 3) {
    // Exact: full URL (scheme + host + path) must be identical.
    const norm = (u: string) => {
      try {
        return new URL(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(u.trim()) ? u.trim() : `https://${u.trim()}`).href;
      } catch {
        return u;
      }
    };
    return norm(pageUrl) === norm(storedUri ?? "")
      ? { score: 100, schemeWarning }
      : none;
  }

  if (matchMode === 2) {
    // Starts-with: hostname and port must match exactly, and the stored
    // path/query/hash must be a prefix of the page path/query/hash.
    const toUrl = (u: string): URL | null => {
      try {
        const trimmed = u.trim();
        if (!trimmed) return null;
        return new URL(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(trimmed) ? trimmed : `https://${trimmed}`);
      } catch {
        return null;
      }
    };
    const pageParsed = toUrl(pageUrl);
    const storedParsed = toUrl(storedUri ?? "");
    if (!pageParsed || !storedParsed) return none;
    if (pageParsed.hostname.toLowerCase() !== storedParsed.hostname.toLowerCase()) return none;
    if (pageParsed.port !== storedParsed.port) return none;
    const storedSuffix = `${storedParsed.pathname}${storedParsed.search}${storedParsed.hash}`;
    const pageSuffix = `${pageParsed.pathname}${pageParsed.search}${pageParsed.hash}`;
    if (!pageSuffix.startsWith(storedSuffix)) return none;
    return { score: 100, schemeWarning };
  }

  if (pageHost === storedHost) return { score: 100, schemeWarning };
  if (matchMode === 1) return none; // Host-only: no www/subdomain leeway.
  if (pageHost.replace(/^www\./, "") === storedHost.replace(/^www\./, "")) {
    return { score: 95, schemeWarning };
  }

  if (!options.allowSubdomain) return none;
  const pageBase = getBaseDomain(pageHost);
  const storedBase = getBaseDomain(storedHost);
  if (pageBase === storedBase) return { score: 75, schemeWarning };

  return none;
}

export function findMatchingLogins(
  ciphers: CipherPayload[],
  pageUrl: string,
  allowSubdomain = true,
): AutofillCandidate[] {
  const candidates: AutofillCandidate[] = [];

  for (const cipher of ciphers) {
    if (cipher.deletedDate || cipher.type !== 1 || !cipher.login || !cipher.id) continue;

    let bestScore = 0;
    let bestUri: string | null = null;
    let bestSchemeWarning = false;

    for (const u of cipher.login.uris ?? []) {
      const result = scoreUriMatch(pageUrl, u.uri, {
        allowSubdomain,
        match: u.match ?? null,
      });
      if (result.score > bestScore) {
        bestScore = result.score;
        bestUri = u.uri ?? null;
        bestSchemeWarning = result.schemeWarning;
      }
    }

    if (bestScore > 0) {
      candidates.push({
        id: cipher.id,
        name: cipher.name,
        username: cipher.login.username ?? "",
        password: cipher.login.password ?? "",
        totp: cipher.login.totp ?? null,
        uri: bestUri,
        score: bestScore + (cipher.favorite ? 5 : 0),
        schemeWarning: bestSchemeWarning,
      });
    }
  }

  return candidates.sort((a, b) => b.score - a.score || a.name.localeCompare(b.name));
}

export function extractDisplayDomain(rawUrl: string | null | undefined): string {
  const host = parseHostname(rawUrl);
  return host ? host.replace(/^www\./, "") : "";
}

function getCandidateIdentifiers(cipher: CipherPayload): string[] {
  const ids: string[] = [];
  if (cipher.login?.username?.trim()) ids.push(cipher.login.username.trim().toLowerCase());
  for (const field of cipher.fields ?? []) {
    const fname = (field.name ?? "").trim().toLowerCase();
    const val = (field.value ?? "").trim().toLowerCase();
    if (val && (fname === "email" || fname === "e-mail" || fname === "username" || fname === "user")) {
      ids.push(val);
    }
  }
  for (const pk of cipher.login?.fido2Credentials ?? []) {
    if (pk.userName?.trim()) ids.push(pk.userName.trim().toLowerCase());
  }
  return Array.from(new Set(ids));
}

function getEmailLocalPart(value: string): string {
  const clean = value.trim().toLowerCase();
  const at = clean.indexOf("@");
  return at > 0 ? clean.slice(0, at) : clean;
}

/**
 * Matches an existing active Login cipher for password updates so saving a changed
 * password updates the existing account instead of creating a duplicate entry.
 */
export function findMatchingLoginCipher(
  ciphers: CipherPayload[],
  pageUrl: string,
  username: string,
  preferredCipherId?: string | null,
  allowSubdomain = true,
): CipherPayload | null {
  const activeLogins = ciphers.filter((c) => !c.deletedDate && c.type === 1 && c.login && c.id);

  const domainMatches = findMatchingLogins(activeLogins, pageUrl, allowSubdomain);
  if (domainMatches.length === 0) return null;

  const domainCiphers = domainMatches
    .map((m) => activeLogins.find((c) => c.id === m.id))
    .filter((c): c is CipherPayload => Boolean(c));

  const cleanUser = username.trim().toLowerCase();
  const inputLocal = cleanUser ? getEmailLocalPart(cleanUser) : "";

  if (preferredCipherId) {
    const preferred = domainCiphers.find((c) => c.id === preferredCipherId);
    if (preferred) {
      const prefIds = getCandidateIdentifiers(preferred);
      const userCompatible =
        !cleanUser ||
        !preferred.login?.username?.trim() ||
        prefIds.includes(cleanUser) ||
        (Boolean(inputLocal) && prefIds.some((id) => getEmailLocalPart(id) === inputLocal));
      if (userCompatible) return preferred;
    }
  }

  if (!cleanUser) {
    return domainCiphers.length === 1 ? domainCiphers[0]! : null;
  }

  // Tier 1: Exact username/email match (including Email custom field)
  const exact = domainCiphers.find((c) => getCandidateIdentifiers(c).includes(cleanUser));
  if (exact) return exact;

  // Tier 2: Email local-part match ("octocat" <-> "octocat@example.com")
  if (inputLocal) {
    const localMatch = domainCiphers.find((c) =>
      getCandidateIdentifiers(c).some((id) => getEmailLocalPart(id) === inputLocal),
    );
    if (localMatch) return localMatch;
  }

  // Tier 3: Single login stored for this domain (and stored username is blank or closely named)
  if (domainCiphers.length === 1 && !domainCiphers[0]!.login?.username?.trim()) {
    return domainCiphers[0]!;
  }

  return null;
}

export interface PasskeyTargetMatchResult {
  candidates: Array<{ id: string; name: string; username: string; hasPasskey: boolean }>;
  recommendedId: string | null;
}

/**
 * Finds existing active Login ciphers eligible to receive a newly created Passkey,
 * scoring exact user match -> local-part/displayName match -> single-login-on-site fallback.
 */
export function findPasskeyTargetLoginCiphers(
  ciphers: CipherPayload[],
  origin: string,
  rpId: string,
  userName?: string | null,
  userDisplayName?: string | null,
  allowSubdomain = true,
): PasskeyTargetMatchResult {
  const cleanRp = rpId.trim().toLowerCase().replace(/\.$/, "");
  const cleanRpBase = cleanRp ? getBaseDomain(cleanRp) : "";
  const activeLogins = ciphers.filter((c) => !c.deletedDate && c.type === 1 && c.login && c.id);

  const scored: Array<{ cipher: CipherPayload; domainScore: number }> = [];
  for (const c of activeLogins) {
    let bestScore = 0;
    for (const u of c.login?.uris ?? []) {
      const originScore = scoreUriMatch(origin, u.uri, {
        allowSubdomain,
        match: u.match ?? null,
      }).score;
      if (originScore > bestScore) bestScore = originScore;
      const storedHost = parseHostname(u.uri);
      if (storedHost && cleanRp) {
        if (storedHost === cleanRp) {
          bestScore = Math.max(bestScore, 100);
        } else if (
          allowSubdomain &&
          (storedHost.endsWith(`.${cleanRp}`) || getBaseDomain(storedHost) === cleanRpBase)
        ) {
          bestScore = Math.max(bestScore, 75);
        }
      }
    }
    const hasRpPasskey = Boolean(
      cleanRp &&
        c.login?.fido2Credentials?.some(
          (f) => f.rpId.trim().toLowerCase().replace(/\.$/, "") === cleanRp,
        ),
    );
    if (hasRpPasskey) bestScore = Math.max(bestScore, 95);
    if (bestScore > 0) {
      scored.push({ cipher: c, domainScore: bestScore + (c.favorite ? 5 : 0) });
    }
  }

  scored.sort((a, b) => b.domainScore - a.domainScore || a.cipher.name.localeCompare(b.cipher.name));

  const cleanUser = (userName ?? "").trim().toLowerCase();
  const cleanDisplay = (userDisplayName ?? "").trim().toLowerCase();
  const userLocal = cleanUser ? getEmailLocalPart(cleanUser) : "";

  let recommendedId: string | null = null;
  if (cleanUser) {
    // Tier 1: Exact username / Email custom field / existing passkey username match
    recommendedId =
      scored.find(({ cipher }) => getCandidateIdentifiers(cipher).includes(cleanUser))?.cipher.id ??
      null;
  }
  if (!recommendedId && (userLocal || cleanDisplay)) {
    // Tier 2: Email local-part or display name match
    recommendedId =
      scored.find(({ cipher }) =>
        getCandidateIdentifiers(cipher).some((id) => {
          const idLocal = getEmailLocalPart(id);
          return (
            (userLocal && idLocal === userLocal) ||
            (cleanDisplay && (id === cleanDisplay || idLocal === getEmailLocalPart(cleanDisplay)))
          );
        }),
      )?.cipher.id ?? null;
  }
  if (!recommendedId && scored.length === 1) {
    // Tier 3: Only one login item exists for this site -> attach to it instead of creating a duplicate
    recommendedId = scored[0]!.cipher.id!;
  }

  return {
    candidates: scored.map(({ cipher }) => ({
      id: cipher.id!,
      name: cipher.name,
      username: cipher.login?.username ?? "",
      hasPasskey: (cipher.login?.fido2Credentials?.length ?? 0) > 0,
    })),
    recommendedId,
  };
}
