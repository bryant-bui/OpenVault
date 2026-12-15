import { bytesToHex, utf8ToBytes } from "./bytes.js";
import { estimatePasswordStrength } from "./password-generator.js";
import { CipherType, type CipherPayload } from "./types.js";

export interface LookalikeMatch {
  savedDomain: string;
  reason: "punycode_idn" | "subdomain_impersonation" | "confusable_homoglyph" | "typosquatting";
  distance: number;
}

export function normalizeHost(raw: string | null | undefined): string | null {
  if (!raw) return null;
  let s = raw.trim().toLowerCase();
  if (!s) return null;
  s = s.replace(/^[a-z][a-z0-9+.-]*:\/\//, "");
  s = s.split("/")[0]?.split("?")[0]?.split("#")[0] ?? "";
  s = s.split(":")[0] ?? "";
  if (s.startsWith("www.")) s = s.slice(4);
  if (!s || !s.includes(".") || /\s/.test(s)) return null;
  return s;
}

function confusableSkeleton(domain: string): string {
  return domain
    .replace(/rn/g, "m")
    .replace(/vv/g, "w")
    .replace(/0/g, "o")
    .replace(/1/g, "l")
    .replace(/l/g, "i");
}

function levenshtein(a: string, b: string): number {
  const n = a.length;
  const m = b.length;
  if (n === 0) return m;
  if (m === 0) return n;
  let prev = Array.from({ length: m + 1 }, (_, j) => j);
  let curr = new Array<number>(m + 1).fill(0);
  for (let i = 0; i < n; i++) {
    curr[0] = i + 1;
    for (let j = 0; j < m; j++) {
      const cost = a[i] === b[j] ? 0 : 1;
      curr[j + 1] = Math.min(
        (curr[j] ?? 0) + 1,
        (prev[j + 1] ?? 0) + 1,
        (prev[j] ?? 0) + cost,
      );
    }
    const tmp = prev;
    prev = curr;
    curr = tmp;
  }
  return prev[m] ?? 0;
}

export function detectLookalikeDomain(
  currentHost: string,
  savedDomains: readonly string[],
): LookalikeMatch | null {
  const current = normalizeHost(currentHost);
  if (!current) return null;

  const normalizedSaved = Array.from(
    new Set(savedDomains.map((d) => normalizeHost(d)).filter((d): d is string => d !== null)),
  ).sort();

  for (const saved of normalizedSaved) {
    if (current === saved || current.endsWith(`.${saved}`)) {
      return null;
    }
  }

  if (current.split(".").some((lbl) => lbl.startsWith("xn--"))) {
    const first = normalizedSaved[0];
    if (first) {
      return { savedDomain: first, reason: "punycode_idn", distance: 1 };
    }
  }

  const curSkeleton = confusableSkeleton(current);
  const curLabel = current.split(".")[0] ?? current;
  const curLabelSkel = confusableSkeleton(curLabel);

  for (const saved of normalizedSaved) {
    if (current.includes(`${saved}.`) || current.startsWith(`${saved}-`)) {
      return { savedDomain: saved, reason: "subdomain_impersonation", distance: 1 };
    }

    const savedSkeleton = confusableSkeleton(saved);
    if (curSkeleton === savedSkeleton && current !== saved) {
      return { savedDomain: saved, reason: "confusable_homoglyph", distance: 1 };
    }

    const savedLabel = saved.split(".")[0] ?? saved;
    if (
      curLabelSkel === confusableSkeleton(savedLabel) &&
      curLabelSkel.length >= 4 &&
      current !== saved
    ) {
      return { savedDomain: saved, reason: "confusable_homoglyph", distance: 1 };
    }

    if (current.length >= 5 && saved.length >= 5) {
      const dist = levenshtein(current, saved);
      if (dist > 0 && dist <= 2) {
        return { savedDomain: saved, reason: "typosquatting", distance: dist };
      }
    }
  }

  return null;
}

export interface SecurityIndexSnapshot {
  schemaVersion: number;
  updatedAt: string;
  attribution: string;
  twoFa: Record<string, { methods: string[]; doc?: string }>;
  passkeys: Record<string, { passwordless?: string; mfa?: string; doc?: string }>;
}

export interface WatchtowerFinding {
  cipherId: string;
  name: string;
  kind: "weak_password" | "reused_password" | "missing_2fa" | "missing_passkey";
  domain?: string;
  docUrl?: string;
}

export interface WatchtowerSummary {
  score: number;
  weakCount: number;
  reusedCount: number;
  missing2faCount: number;
  missingPasskeyCount: number;
  findings: WatchtowerFinding[];
}

export async function sha1PrefixAndSuffix(
  password: string,
): Promise<{ prefix5: string; suffix35: string }> {
  const digest = await crypto.subtle.digest("SHA-1", utf8ToBytes(password));
  const hexUpper = bytesToHex(new Uint8Array(digest)).toUpperCase();
  return {
    prefix5: hexUpper.slice(0, 5),
    suffix35: hexUpper.slice(5),
  };
}

export function analyzeVaultWatchtower(
  ciphers: readonly CipherPayload[],
  securityIndex?: SecurityIndexSnapshot | null,
): WatchtowerSummary {
  const activeLogins = ciphers.filter(
    (c) => c.type === CipherType.Login && !c.deletedDate && c.login,
  );
  const passwordCounts = new Map<string, number>();
  for (const c of activeLogins) {
    const pw = c.login?.password;
    if (pw) passwordCounts.set(pw, (passwordCounts.get(pw) ?? 0) + 1);
  }

  const findings: WatchtowerFinding[] = [];
  let weakCount = 0;
  let reusedCount = 0;
  let missing2faCount = 0;
  let missingPasskeyCount = 0;

  for (const c of activeLogins) {
    const id = c.id ?? "";
    const pw = c.login?.password ?? "";
    if (pw) {
      const { label } = estimatePasswordStrength(pw);
      if (pw.length < 8 || label === "weak") {
        weakCount++;
        findings.push({ cipherId: id, name: c.name, kind: "weak_password" });
      }
      if ((passwordCounts.get(pw) ?? 0) > 1) {
        reusedCount++;
        findings.push({ cipherId: id, name: c.name, kind: "reused_password" });
      }
    }

    if (securityIndex) {
      const firstDomain = c.login?.uris
        ?.map((u) => normalizeHost(u.uri))
        .find((d): d is string => d !== null);
      if (firstDomain) {
        const twoFaEntry = securityIndex.twoFa[firstDomain];
        if (twoFaEntry && !c.login?.totp) {
          missing2faCount++;
          findings.push({
            cipherId: id,
            name: c.name,
            kind: "missing_2fa",
            domain: firstDomain,
            ...(twoFaEntry.doc ? { docUrl: twoFaEntry.doc } : {}),
          });
        }
        const passkeyEntry = securityIndex.passkeys[firstDomain];
        if (passkeyEntry && !(c.login?.fido2Credentials?.length)) {
          missingPasskeyCount++;
          findings.push({
            cipherId: id,
            name: c.name,
            kind: "missing_passkey",
            domain: firstDomain,
            ...(passkeyEntry.doc ? { docUrl: passkeyEntry.doc } : {}),
          });
        }
      }
    }
  }

  const penalty = weakCount * 15 + reusedCount * 10 + missing2faCount * 5 + missingPasskeyCount * 3;
  const score = activeLogins.length === 0 ? 100 : Math.max(0, Math.min(100, 100 - penalty));

  return {
    score,
    weakCount,
    reusedCount,
    missing2faCount,
    missingPasskeyCount,
    findings,
  };
}
