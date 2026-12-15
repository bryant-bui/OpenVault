import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import {
  CipherType,
  VAULT_ITEM_KINDS,
  analyzeVaultWatchtower,
  createPasskeyCredential,
  detectLookalikeDomain,
  signPasskeyAssertion,
  utf8ToBytes,
  withUpdatedPasskeyCounter,
} from "@openvault/crypto-core";
import { getStrings } from "../src/shared/i18n.js";
import { ACCENT_PRESETS } from "../src/shared/theme.js";
import { getExtensionTourSteps } from "../src/ui/components/ExtensionTourOverlay.js";

describe("OpenVault Extension v2 architecture & Passkeys", () => {
  it("enables all_frames WebAuthn injection and Side Panel in manifest.json", () => {
    const manifestPath = path.resolve(import.meta.dirname, "../public/manifest.json");
    const manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8")) as {
      side_panel?: { default_path?: string };
      permissions?: string[];
      content_scripts?: Array<{ js?: string[]; all_frames?: boolean; world?: string }>;
    };

    expect(manifest.side_panel?.default_path).toBe("sidepanel.html");
    expect(manifest.permissions).toContain("sidePanel");

    const webauthnEntry = manifest.content_scripts?.find((s) =>
      s.js?.includes("webauthn-main.js"),
    );
    expect(webauthnEntry).toBeDefined();
    expect(webauthnEntry?.world).toBe("MAIN");
    expect(webauthnEntry?.all_frames).toBe(true);
  });

  it("uses Light Mode generated tokens with 6 accent presets and zero #000000", () => {
    const tokensPath = path.resolve(import.meta.dirname, "../src/ui/tokens.generated.css");
    const css = fs.readFileSync(tokensPath, "utf8");
    expect(css).not.toContain("#000000");
    expect(css).toContain("--ov-password-digit: #003BC3");
    expect(css).toContain("--ov-password-symbol: #BA1A1A");
    expect(ACCENT_PRESETS).toHaveLength(6);
    for (const preset of ACCENT_PRESETS) {
      expect(css).toContain(`data-accent="${preset.id}"`);
    }
  });

  it("supports 16 item kinds, anti-phishing, Watchtower audit, and passkey signCount persistence", async () => {
    expect(VAULT_ITEM_KINDS).toHaveLength(16);

    const phish = detectLookalikeDomain("glthub.com", ["github.com"]);
    expect(phish?.savedDomain).toBe("github.com");

    const summary = analyzeVaultWatchtower([
      {
        id: "c1",
        type: CipherType.Login,
        name: "Weak Site",
        login: { username: "a", password: "123", uris: [{ uri: "https://example.com" }] },
      },
    ]);
    expect(summary.weakCount).toBe(1);
    expect(summary.score).toBeLessThan(100);

    const created = await createPasskeyCredential({
      rpId: "github.com",
      rpName: "GitHub",
      userHandle: new Uint8Array([1, 2, 3, 4]),
      userName: "phi",
      userDisplayName: "Hoang Phi",
      discoverable: true,
    });
    const signed = await signPasskeyAssertion(
      created.credential,
      utf8ToBytes(JSON.stringify({ type: "webauthn.get", challenge: "abc", origin: "https://github.com" })),
    );
    const updated = withUpdatedPasskeyCounter(created.credential, signed.nextCounter);
    expect(updated.counter).toBe("1");
  });

  it("defines 3-step bilingual Extension Tour and zero Pro badges in i18n", () => {
    expect(getExtensionTourSteps("vi")).toHaveLength(3);
    expect(getExtensionTourSteps("en")).toHaveLength(3);

    const viText = Object.values(getStrings("vi"))
      .filter((v): v is string => typeof v === "string")
      .join(" ");
    const enText = Object.values(getStrings("en"))
      .filter((v): v is string => typeof v === "string")
      .join(" ");
    expect(viText).not.toMatch(/\bPro\b/);
    expect(enText).not.toMatch(/\bPro\b/);
  });
});
