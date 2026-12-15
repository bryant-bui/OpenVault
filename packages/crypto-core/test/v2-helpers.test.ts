import { describe, expect, it } from "vitest";
import {
  CipherType,
  FieldType,
  SecureNoteType,
  VAULT_ITEM_KINDS,
  analyzeVaultWatchtower,
  detectLookalikeDomain,
  resolveVaultItemKind,
  sha1PrefixAndSuffix,
  withVaultItemKind,
} from "../src/index.js";

describe("@openvault/crypto-core v2 helpers (16 item kinds, Anti-Phishing, Watchtower)", () => {
  it("resolves all 16 _ov_kind categories and legacy fallbacks", () => {
    expect(VAULT_ITEM_KINDS).toHaveLength(16);

    for (const kind of VAULT_ITEM_KINDS) {
      const wrapped = withVaultItemKind(
        { type: CipherType.SecureNote, name: `Test ${kind}` },
        kind,
      );
      expect(resolveVaultItemKind(wrapped)).toBe(kind);
    }

    expect(resolveVaultItemKind({ type: CipherType.Login })).toBe("login");
    expect(resolveVaultItemKind({ type: CipherType.Card })).toBe("payment_card");
    expect(resolveVaultItemKind({ type: CipherType.Identity })).toBe("identity");
    expect(
      resolveVaultItemKind({
        type: CipherType.SecureNote,
        secureNote: { type: SecureNoteType.Software },
      }),
    ).toBe("software_license");
    expect(
      resolveVaultItemKind({
        type: CipherType.SecureNote,
        secureNote: { type: SecureNoteType.Passport },
      }),
    ).toBe("passport");
    expect(
      resolveVaultItemKind({
        type: CipherType.SecureNote,
        secureNote: { type: SecureNoteType.IdCard },
      }),
    ).toBe("id_card");
    expect(
      resolveVaultItemKind({
        type: CipherType.SecureNote,
        secureNote: { type: SecureNoteType.Generic },
        fields: [{ name: "_ov_kind", value: "unknown_future_kind", type: FieldType.Hidden }],
      }),
    ).toBe("secure_note");
  });

  it("detects lookalike phishing domains while allowing exact and subdomains", () => {
    const saved = ["github.com", "microsoft.com", "paypal.com"];

    expect(detectLookalikeDomain("https://github.com/login", saved)).toBeNull();
    expect(detectLookalikeDomain("https://gist.github.com", saved)).toBeNull();
    expect(detectLookalikeDomain("https://githuh.com/login", saved)?.reason).toBe("typosquatting");
    expect(detectLookalikeDomain("https://rnicrosoft.com", saved)?.reason).toBe(
      "confusable_homoglyph",
    );
    expect(detectLookalikeDomain("https://github.com.evil.net", saved)?.reason).toBe(
      "subdomain_impersonation",
    );
    expect(detectLookalikeDomain("https://xn--pple-43d.com", saved)?.reason).toBe("punycode_idn");
  });

  it("analyzes Watchtower findings using local SecurityIndex and SHA-1 prefix", async () => {
    const { prefix5, suffix35 } = await sha1PrefixAndSuffix("password");
    expect(prefix5).toBe("5BAA6");
    expect(suffix35).toHaveLength(35);

    const summary = analyzeVaultWatchtower(
      [
        {
          id: "c1",
          type: CipherType.Login,
          name: "GitHub",
          login: {
            username: "dev",
            password: "123",
            uris: [{ uri: "https://github.com" }],
          },
        },
        {
          id: "c2",
          type: CipherType.Login,
          name: "Clone",
          login: {
            username: "dev",
            password: "123",
            uris: [{ uri: "https://example.org" }],
          },
        },
      ],
      {
        schemaVersion: 1,
        updatedAt: "2026-12-13T00:00:00Z",
        attribution: "2FA Directory",
        twoFa: { "github.com": { methods: ["totp"], doc: "https://docs.github.com/2fa" } },
        passkeys: { "github.com": { passwordless: "allowed" } },
      },
    );

    expect(summary.weakCount).toBe(2);
    expect(summary.reusedCount).toBe(2);
    expect(summary.missing2faCount).toBe(1);
    expect(summary.missingPasskeyCount).toBe(1);
    expect(summary.score).toBeLessThan(100);
  });
});
