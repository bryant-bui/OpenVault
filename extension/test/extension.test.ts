import fs from "node:fs";
import path from "node:path";
import { CipherType, type CipherPayload } from "@openvault/crypto-core";
import { describe, expect, it } from "vitest";
import {
  extractDisplayDomain,
  findMatchingLoginCipher,
  findMatchingLogins,
  findPasskeyTargetLoginCiphers,
  getBaseDomain,
  parseHostname,
  scoreUriMatch,
} from "../src/shared/domain-match.js";
import { classifyField, formatTotpCode, maskCardNumber } from "../src/shared/field-classifier.js";
import { isInsecureServerUrl, normalizeServerUrl } from "../src/shared/api.js";
import {
  getCustomIconDataUrl,
  isAllowedImageDataUrl,
} from "../src/shared/media.js";
import { isValidRpIdForOrigin } from "../src/shared/passkey-bridge.js";
import {
  RECOVERY_CODES_DEFAULT_SLOTS,
  applyRecoveryCodesPaste,
  parseRecoveryCodesPaste,
  parseRecoveryCodesToSlots,
  serializeRecoveryCodesSlots,
} from "../src/shared/recovery-codes.js";
import { readRepoVersion } from "../scripts/stamp-manifest.mjs";

const EXT_ROOT = path.resolve(import.meta.dirname, "..");

describe("OpenVault Extension — Domain & URI Matching", () => {
  it("extracts base domains accurately including multi-part TLDs and localhost", () => {
    expect(getBaseDomain("accounts.google.com")).toBe("google.com");
    expect(getBaseDomain("www.github.com")).toBe("github.com");
    expect(getBaseDomain("ebanking.vietcombank.com.vn")).toBe("vietcombank.com.vn");
    expect(getBaseDomain("portal.bbc.co.uk")).toBe("bbc.co.uk");
    expect(getBaseDomain("localhost")).toBe("localhost");
    expect(getBaseDomain("127.0.0.1")).toBe("127.0.0.1");
    expect(parseHostname("chrome://extensions")).toBeNull();
    expect(extractDisplayDomain("https://www.cloudflare.com/login")).toBe("cloudflare.com");
  });

  it("scores exact host > www match, subdomain on by default, off via global setting", () => {
    expect(scoreUriMatch("https://github.com/login", "https://github.com").score).toBe(100);
    expect(scoreUriMatch("https://www.github.com/login", "https://github.com").score).toBe(95);
    // Global setting off: github.com must not fill on gist.github.com.
    expect(
      scoreUriMatch("https://gist.github.com", "https://github.com", { allowSubdomain: false })
        .score,
    ).toBe(0);
    expect(
      scoreUriMatch("https://gist.github.com", "https://github.com", { allowSubdomain: true })
        .score,
    ).toBe(75);
    expect(scoreUriMatch("https://evilgithub.com", "https://github.com").score).toBe(0);

    // Scheme rules: never downgrade https -> http; http -> https matches with a warning.
    expect(scoreUriMatch("http://github.com/login", "https://github.com").score).toBe(0);
    const upgraded = scoreUriMatch("https://github.com/login", "http://github.com");
    expect(upgraded.score).toBe(100);
    expect(upgraded.schemeWarning).toBe(true);

    // URI match modes: Never (5) and RegEx (4) never match; Exact (3) needs the full URL.
    expect(scoreUriMatch("https://github.com", "https://github.com", { match: 5 }).score).toBe(0);
    expect(scoreUriMatch("https://github.com", "https://github.com", { match: 4 }).score).toBe(0);
    expect(
      scoreUriMatch("https://github.com/settings", "https://github.com/settings", { match: 3 })
        .score,
    ).toBe(100);
    expect(
      scoreUriMatch("https://github.com/other", "https://github.com/settings", { match: 3 })
        .score,
    ).toBe(0);

    // Public-suffix hosting: two different github.io tenants never share a base domain.
    expect(getBaseDomain("attacker.github.io")).toBe("attacker.github.io");
    expect(
      scoreUriMatch("https://victim.github.io", "https://attacker.github.io", {
        allowSubdomain: true,
      }).score,
    ).toBe(0);

    const ciphers: CipherPayload[] = [
      {
        id: "1",
        type: CipherType.Login,
        name: "Subdomain Account",
        favorite: false,
        login: {
          username: "sub@test.io",
          password: "pw1",
          totp: null,
          uris: [{ uri: "https://gist.github.com" }],
        },
      },
      {
        id: "2",
        type: CipherType.Login,
        name: "Main GitHub",
        favorite: true,
        login: {
          username: "main@test.io",
          password: "pw2",
          totp: "JBSWY3DPEHPK3PXP",
          uris: [{ uri: "https://github.com/login" }],
        },
      },
      {
        id: "3",
        type: CipherType.Login,
        name: "Deleted GitHub",
        deletedDate: "2026-11-20T00:00:00.000Z",
        login: {
          username: "old@test.io",
          password: "pw3",
          totp: null,
          uris: [{ uri: "https://github.com" }],
        },
      },
    ];

    // Default ON: exact host ranks first, subdomain item also matches.
    const matches = findMatchingLogins(ciphers, "https://github.com/session");
    expect(matches).toHaveLength(2);
    expect(matches[0]!.id).toBe("2");
    expect(matches[0]!.totp).toBe("JBSWY3DPEHPK3PXP");
    // Global setting off: only the exact-host item matches.
    expect(findMatchingLogins(ciphers, "https://github.com/session", false)).toHaveLength(1);

    // Legacy per-item field is ignored; the global setting decides.
    const optedIn: CipherPayload[] = [
      {
        id: "4",
        type: CipherType.Login,
        name: "GitHub (subdomains allowed)",
        favorite: false,
        fields: [{ name: "_ov_allow_subdomain", value: "true", type: 0 }],
        login: {
          username: "main@test.io",
          password: "pw4",
          totp: null,
          uris: [{ uri: "https://github.com" }],
        },
      },
    ];
    const subMatches = findMatchingLogins(optedIn, "https://gist.github.com/x");
    expect(subMatches).toHaveLength(1);
    expect(subMatches[0]!.id).toBe("4");
    expect(findMatchingLogins(optedIn, "https://gist.github.com/x", false)).toHaveLength(0);
  });
});

describe("OpenVault Extension — Image data: URL allowlist & server URL rules", () => {
  it("only allows raster image data: URLs for custom icons/avatars (L-EX-1)", () => {
    expect(isAllowedImageDataUrl("data:image/png;base64,iVBORw0=")).toBe(true);
    expect(isAllowedImageDataUrl("data:image/webp;base64,UklGRg==")).toBe(true);
    expect(isAllowedImageDataUrl("data:image/jpeg;base64,/9j/")).toBe(true);
    expect(isAllowedImageDataUrl("data:image/gif;base64,R0lGOD==")).toBe(true);
    expect(isAllowedImageDataUrl("data:image/svg+xml;base64,PHN2Zz4=")).toBe(false);
    expect(isAllowedImageDataUrl("data:text/html;base64,PHNjcmlwdD4=")).toBe(false);
    expect(isAllowedImageDataUrl(null)).toBe(false);

    const svgFields = [{ name: "_ov_icon", value: "data:image/svg+xml;base64,PHN2Zz4=", type: 0 }];
    expect(getCustomIconDataUrl(svgFields)).toBeNull();
    const pngFields = [{ name: "_ov_icon", value: "data:image/png;base64,iVBORw0=", type: 0 }];
    expect(getCustomIconDataUrl(pngFields)).toBe("data:image/png;base64,iVBORw0=");
  });

  it("refuses plaintext http:// servers except loopback (M-EX-5)", () => {
    expect(normalizeServerUrl("https://vault.example.com/")).toBe("https://vault.example.com");
    expect(normalizeServerUrl("http://localhost:8787")).toBe("http://localhost:8787");
    expect(normalizeServerUrl("http://127.0.0.1:8787/")).toBe("http://127.0.0.1:8787");
    expect(() => normalizeServerUrl("http://vault.example.com")).toThrow();
    expect(isInsecureServerUrl("http://vault.example.com")).toBe(true);
    expect(isInsecureServerUrl("https://vault.example.com")).toBe(false);
  });
});

describe("OpenVault Extension — Manifest V3 & Asset Integrity", () => {
  it("declares valid Manifest V3 with real PNG icons (including locked icons) and no Side Panel", () => {
    const manifestPath = path.join(EXT_ROOT, "public/manifest.json");
    const manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8")) as {
      manifest_version: number;
      version: string;
      icons: Record<string, string>;
      action: { default_popup?: string; default_icon?: Record<string, string> };
      side_panel?: { default_path?: string };
      background: { service_worker: string };
      permissions: string[];
      content_scripts: Array<{
        js: string[];
        run_at?: string;
        world?: string;
        all_frames?: boolean;
      }>;
      content_security_policy: { extension_pages: string };
    };

    expect(manifest.manifest_version).toBe(3);
    expect(manifest.version).toBe(readRepoVersion());
    expect(manifest.background.service_worker).toBe("background.js");
    expect(manifest.action.default_popup).toBe("popup.html");
    const styles = fs.readFileSync(path.join(EXT_ROOT, "src/ui/styles.css"), "utf8");
    // Regression: viewport-based popup sizing collapses Chrome's action
    // popup to 25x25 because its initial viewport is tiny.
    expect(styles).toContain('html:has(>body[data-surface="popup"]){width:760px;height:580px;}');
    expect(styles).not.toContain('body[data-surface="popup"]{width:min(760px,100vw)');
    expect(manifest.side_panel?.default_path).toBe("sidepanel.html");
    expect(manifest.permissions).toContain("sidePanel");
    expect(manifest.permissions).toContain("tabs");
    expect(manifest.permissions).toContain("offscreen");
    expect(manifest.permissions).toContain("privacy");
    expect(manifest.permissions).toContain("webRequest");
    expect(manifest.permissions).toContain("webRequestAuthProvider");
    // M-EX-8: chrome.scripting.* is never used, so the permission is gone.
    expect(manifest.permissions).not.toContain("scripting");
    // H-EX-2: webNavigation verifies subframe URLs from the sender.
    expect(manifest.permissions).toContain("webNavigation");
    // L-EX-3: clipboardRead lets the offscreen document compare before clearing.
    expect(manifest.permissions).toContain("clipboardRead");
    expect(manifest.content_security_policy.extension_pages).toContain("wasm-unsafe-eval");
    expect(fs.existsSync(path.join(EXT_ROOT, "sidepanel.html"))).toBe(true);

    // Verify MAIN-world WebAuthn Passkey interceptor + ISOLATED document_start bridge
    const mainScript = manifest.content_scripts.find(
      (cs) => cs.world === "MAIN" && cs.js.includes("webauthn-main.js"),
    );
    expect(mainScript).toBeDefined();
    expect(mainScript?.run_at).toBe("document_start");
    expect(mainScript?.all_frames).toBe(true);

    const isolatedScript = manifest.content_scripts.find((cs) =>
      cs.js.includes("content-autofill.js"),
    );
    expect(isolatedScript).toBeDefined();
    expect(isolatedScript?.run_at).toBe("document_start");

    // Verify offscreen document exists with zero inline scripts
    const offscreenHtml = fs.readFileSync(path.join(EXT_ROOT, "public/offscreen.html"), "utf8");
    expect(offscreenHtml).toContain('src="offscreen.js"');
    expect(offscreenHtml).not.toMatch(/<script(?![^>]*\bsrc=)[^>]*>/i);
    expect(fs.existsSync(path.join(EXT_ROOT, "public/offscreen.js"))).toBe(true);

    // Verify every unlocked & locked icon exists and has valid PNG header + exact declared dimensions
    const allIconSets = [manifest.icons, manifest.action.default_icon ?? {}];
    for (const iconSet of allIconSets) {
      for (const [sizeStr, relPath] of Object.entries(iconSet)) {
        const expected = Number(sizeStr);
        const absPath = path.join(EXT_ROOT, "public", relPath);
        expect(fs.existsSync(absPath)).toBe(true);
        const buf = fs.readFileSync(absPath);
        expect(buf.subarray(0, 8).toString("hex")).toBe("89504e470d0a1a0a");
        expect(buf.readUInt32BE(16)).toBe(expected);
        expect(buf.readUInt32BE(20)).toBe(expected);
      }
    }

    // Verify popup.html has zero inline scripts or inline event handlers
    const html = fs.readFileSync(path.join(EXT_ROOT, "popup.html"), "utf8");
    expect(html).not.toMatch(/<script(?![^>]*\bsrc=)[^>]*>/i);
    expect(html).not.toMatch(/\son(click|load|submit|change)=/i);
  });
});

describe("OpenVault Extension — Smart Field Classifier (Login, 2FA, Card, Identity, New Password)", () => {
  const base = {
    type: "text",
    name: "",
    id: "",
    autocomplete: "",
    placeholder: "",
    ariaLabel: "",
  };

  it("distinguishes login password vs registration new-password accurately", () => {
    expect(classifyField({ ...base, type: "password", autocomplete: "current-password" })).toBe(
      "login",
    );
    expect(classifyField({ ...base, type: "password", autocomplete: "new-password" })).toBe(
      "new-password",
    );
    expect(classifyField({ ...base, type: "password", formPasswordCount: 2 })).toBe("new-password");
    expect(
      classifyField({ ...base, type: "password", placeholder: "Nhập lại mật khẩu" }),
    ).toBe("new-password");
  });

  it("detects single and split 6-box 2FA OTP fields while ignoring coupons/captchas/search", () => {
    expect(classifyField({ ...base, autocomplete: "one-time-code" })).toBe("totp");
    expect(classifyField({ ...base, name: "totp_code", placeholder: "Mã 2FA 6 chữ số" })).toBe(
      "totp",
    );
    expect(classifyField({ ...base, maxLength: 1, siblingSingleCharInputCount: 6 })).toBe("totp");
    expect(classifyField({ ...base, name: "promo_code", placeholder: "Coupon code" })).toBeNull();
    expect(classifyField({ ...base, type: "search", placeholder: "Search..." })).toBeNull();
    expect(formatTotpCode("123456")).toBe("123 456");
  });

  it("detects credit card and identity fields cleanly", () => {
    expect(classifyField({ ...base, autocomplete: "cc-number" })).toBe("card");
    expect(classifyField({ ...base, name: "card_cvv", placeholder: "CVV" })).toBe("card");
    expect(maskCardNumber("4242 4242 4242 1234")).toBe("•••• 1234");

    expect(
      classifyField({ ...base, autocomplete: "street-address", formHasPasswordField: false }),
    ).toBe("identity");
    expect(
      classifyField({ ...base, placeholder: "Số điện thoại", formHasPasswordField: false }),
    ).toBe("identity");
    // Inside a login form with a password field, non-username text shouldn't hijack as identity
    expect(
      classifyField({ ...base, autocomplete: "street-address", formHasPasswordField: true }),
    ).toBeNull();
  });

  it("detects Adobe-style autocomplete='username webauthn' and label-only email inputs", () => {
    expect(classifyField({ ...base, autocomplete: "username webauthn" })).toBe("login");
    expect(classifyField({ ...base, labelText: "Email address", type: "text" })).toBe("login");
  });
});

describe("OpenVault Extension — WebAuthn Passkey RP ID Security Validation", () => {
  it("allows exact host, valid registrable parent domain on HTTPS, and localhost", () => {
    expect(isValidRpIdForOrigin("github.com", "https://github.com")).toBe(true);
    expect(isValidRpIdForOrigin("github.com", "https://gist.github.com")).toBe(true);
    expect(isValidRpIdForOrigin("webauthn.io", "https://webauthn.io")).toBe(true);
    expect(isValidRpIdForOrigin("vietcombank.com.vn", "https://ebanking.vietcombank.com.vn")).toBe(
      true,
    );
    expect(isValidRpIdForOrigin("localhost", "http://localhost:3000")).toBe(true);
    expect(isValidRpIdForOrigin("127.0.0.1", "http://127.0.0.1:8787")).toBe(true);
  });

  it("rejects HTTP non-local origins, public suffixes, and cross-domain RP ID spoofing", () => {
    expect(isValidRpIdForOrigin("github.com", "http://github.com")).toBe(false);
    expect(isValidRpIdForOrigin("com", "https://github.com")).toBe(false);
    expect(isValidRpIdForOrigin("com.vn", "https://ebanking.vietcombank.com.vn")).toBe(false);
    expect(isValidRpIdForOrigin("co.uk", "https://portal.bbc.co.uk")).toBe(false);
    expect(isValidRpIdForOrigin("github.com", "https://evilgithub.com")).toBe(false);
    expect(isValidRpIdForOrigin("google.com", "https://github.com")).toBe(false);
    expect(isValidRpIdForOrigin("sub.github.com", "https://github.com")).toBe(false);
    expect(isValidRpIdForOrigin("", "https://github.com")).toBe(false);
  });
});

describe("OpenVault Extension — Recovery Codes Flexible Pairs, Legacy Migration & >10 Slots", () => {
  it("preserves 6-digit codes, 6-digit pairs, Google 4+4 codes, GitHub hyphenated codes, and expands >10 slots", () => {
    const pasted = [
      "1. 0421 8899",
      "2) 123456",
      "3. abcde-12345",
      "4. 123456 789012",
      "5. 000789",
      "6. 111222",
      "7. 333444",
      "8. 555666",
      "9. 777888",
      "10. 999000",
      "11. 121212",
      "12. 343434",
    ].join("\n");

    const parsed = parseRecoveryCodesPaste(pasted);
    expect(parsed).toEqual([
      "0421 8899",
      "123456",
      "abcde-12345",
      "123456 789012",
      "000789",
      "111222",
      "333444",
      "555666",
      "777888",
      "999000",
      "121212",
      "343434",
    ]);

    const applied = applyRecoveryCodesPaste(Array(RECOVERY_CODES_DEFAULT_SLOTS).fill(""), 0, pasted, false);
    expect(applied.slots).toHaveLength(12);
    expect(applied.slots[0]).toBe("0421 8899");
    expect(applied.slots[1]).toBe("123456");
    expect(applied.slots[3]).toBe("123456 789012");
    expect(applied.slots[11]).toBe("343434");

    const serialized = serializeRecoveryCodesSlots(applied.slots);
    const roundTripped = parseRecoveryCodesToSlots(serialized);
    expect(roundTripped).toEqual(parsed);
  });

  it("auto-migrates legacy 20x4 serialized Google backup codes into 10 paired codes", () => {
    const legacy = [
      "0642 0983 7890 4684",
      "9027 0949 6644 9527",
      "3650 1793 1091 1009",
      "7446 0168 5156 5150",
      "3191 9860 3847 8943",
    ].join("\n");

    const migrated = parseRecoveryCodesPaste(legacy);
    expect(migrated).toHaveLength(10);
    expect(migrated[0]).toBe("0642 0983");
    expect(migrated[9]).toBe("3847 8943");
  });

  it("matches existing logins for password updates and passkey registration via local-part and single-account fallback", () => {
    const ciphers: CipherPayload[] = [
      {
        id: "gh-1",
        type: CipherType.Login,
        name: "GitHub Main",
        login: {
          username: "octocat@example.com",
          password: "old-password",
          uris: [{ uri: "https://github.com/login" }],
        },
      },
      {
        id: "work-1",
        type: CipherType.Login,
        name: "Work Portal",
        login: {
          username: "staff-user",
          password: "pw",
          uris: [{ uri: "https://portal.company.dev" }],
        },
      },
    ];

    // Local-part match ("octocat" <-> "octocat@example.com")
    expect(
      findMatchingLoginCipher(ciphers, "https://github.com/settings/security", "octocat")?.id,
    ).toBe("gh-1");

    // Password-only change form without username on a single-login domain
    expect(
      findMatchingLoginCipher(ciphers, "https://github.com/settings/password", "")?.id,
    ).toBe("gh-1");

    // Passkey registration where site passes handle/local-part or completely different label for single login
    const pkMatchLocal = findPasskeyTargetLoginCiphers(
      ciphers,
      "https://github.com",
      "github.com",
      "octocat",
      "The Octocat",
    );
    expect(pkMatchLocal.recommendedId).toBe("gh-1");

    const pkSingleFallback = findPasskeyTargetLoginCiphers(
      ciphers,
      "https://portal.company.dev",
      "company.dev",
      "new-handle-id",
      null,
    );
    expect(pkSingleFallback.recommendedId).toBe("work-1");
  });

  it("Ponytail E5 & E6: starts-with rejects prefix domains; findMatchingLoginCipher guards preferredCipherId & allowSubdomain", () => {
    expect(
      scoreUriMatch("https://bank.com.evil.com/login", "https://bank.com", { match: 2 }).score,
    ).toBe(0);
    expect(
      scoreUriMatch("https://bank.com:8443/login", "https://bank.com", { match: 2 }).score,
    ).toBe(0);
    expect(
      scoreUriMatch("https://bank.com/app/settings", "https://bank.com/app", { match: 2 }).score,
    ).toBe(100);
    expect(
      scoreUriMatch("https://bank.com/login", "http://bank.com", { match: 2 }),
    ).toEqual({ score: 100, schemeWarning: true });

    const ciphers: CipherPayload[] = [
      {
        id: "alice-1",
        type: CipherType.Login,
        name: "Site Alice",
        favorite: false,
        login: {
          username: "alice@example.com",
          password: "pw-a",
          uris: [{ uri: "https://example.com" }],
        },
      },
      {
        id: "bob-1",
        type: CipherType.Login,
        name: "Site Bob",
        favorite: false,
        login: {
          username: "bob@example.com",
          password: "pw-b",
          uris: [{ uri: "https://example.com" }],
        },
      },
    ];

    // Mismatched username must NOT overwrite preferredCipherId (alice-1).
    expect(
      findMatchingLoginCipher(ciphers, "https://example.com/login", "bob@example.com", "alice-1")?.id,
    ).toBe("bob-1");
    expect(
      findMatchingLoginCipher(ciphers, "https://example.com/login", "charlie@example.com", "alice-1"),
    ).toBeNull();
    // Different origin must NOT match preferredCipherId.
    expect(
      findMatchingLoginCipher(ciphers, "https://other.example/login", "alice@example.com", "alice-1"),
    ).toBeNull();
    // allowSubdomain=false must NOT match parent domain.
    expect(
      findMatchingLoginCipher(ciphers, "https://admin.example.com/login", "alice@example.com", null, false),
    ).toBeNull();
  });
});
