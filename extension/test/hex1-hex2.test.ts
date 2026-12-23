import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

const EXT_ROOT = path.resolve(import.meta.dirname, "..");
const read = (rel: string) => fs.readFileSync(path.join(EXT_ROOT, rel), "utf8");
/** Source with comments stripped, so doc comments explaining a rule don't trip the assertions. */
const stripComments = (src: string) =>
  src
    .replace(/\/\*[\s\S]*?\*\//g, "")
    .replace(/(^|\s)\/\/.*$/gm, "$1");

/**
 * H-EX-1 / H-EX-2 PoC (static, runs in CI): proves the PR #1 fixes are
 * still in force by asserting on the shipped source. A regression that
 * re-introduces a password input in the page, or a `request.url` trust,
 * fails this test before it can ship.
 */
describe("H-EX-1 — no Master Password / PIN input is ever rendered in a web page", () => {
  const autofill = read("src/content/autofill.ts");
  const worker = read("src/background/service-worker.ts");

  it("content script never creates an <input> element", () => {
    expect(autofill).not.toContain('createElement("input")');
    expect(autofill).not.toContain("createElement('input')");
    // It only READS / FILLS the page's own fields (i.type === "password"
    // comparisons) — it never assigns a password type to an element it made.
    expect(autofill).not.toMatch(/\.type\s*=\s*["']password["']/);
  });

  it("a locked vault offers the trusted inline-unlock frame, not the popup", () => {
    expect(autofill).toContain("buildInlineUnlockPanel");
    expect(autofill).toContain('chrome.runtime.getURL("inline-unlock.html")');
    expect(autofill).toContain('type: "INLINE_UNLOCK_BEGIN"');
    expect(autofill).not.toContain('type: "OPEN_POPUP"');
    expect(worker).toContain('case "INLINE_UNLOCK_BEGIN"');
    expect(worker).toContain('case "INLINE_UNLOCK_PIN"');
    expect(worker).toContain('case "INLINE_UNLOCK_MASTER"');
  });

  it("unlock secrets are only accepted from extension pages", () => {
    expect(worker).toContain("isTrustedUnlockSender(sender)");
    expect(worker).toContain("isInlineUnlockSender(sender)");
    expect(worker).toContain('url.pathname === "/inline-unlock.html"');
    // Challenge is tab-bound and short-lived.
    expect(worker).toContain("challenge.tabId !== sender.tab?.id");
    expect(worker).toContain("INLINE_UNLOCK_TTL_MS");
  });

  it("inline frame is web-accessible only as the unlock page + its assets", () => {
    const manifest = JSON.parse(read("public/manifest.json")) as {
      web_accessible_resources?: Array<{ resources: string[] }>;
    };
    const resources =
      manifest.web_accessible_resources?.flatMap((e) => e.resources) ?? [];
    expect(resources).toContain("inline-unlock.html");
    expect(resources).not.toContain("popup.html");
    expect(resources).not.toContain("assets/*");
  });

  it("no Master Password / PIN prompt text is rendered into the page DOM", () => {
    // After stripping comments, no code (string literal, label, placeholder)
    // may mention a Master Password prompt — the page must never ask for one.
    expect(stripComments(autofill)).not.toMatch(/master password/i);
    expect(stripComments(autofill)).not.toMatch(/enter (your )?pin/i);
  });
});

describe("H-EX-2 — background never trusts request.url", () => {
  const worker = read("src/background/service-worker.ts");
  const senderUrl = read("src/shared/sender-url.ts");

  it("resolveSenderPageUrl takes no request object at all", () => {
    expect(stripComments(senderUrl)).not.toContain("request.url");
    expect(senderUrl).toContain("sender.tab");
    expect(senderUrl).toContain("getFrame");
  });

  it("GET_MATCHES_FOR_URL resolves the URL from the sender, not the request", () => {
    expect(worker).toContain("resolveSenderPageUrl(sender, chrome.webNavigation)");
    // Any `request.url` left in the file must be inside a comment only.
    for (const line of worker.split("\n")) {
      const trimmed = line.trim();
      if (trimmed.startsWith("//") || trimmed.startsWith("*")) continue;
      expect(line).not.toContain("request.url");
    }
  });
});

describe("Ponytail #3 & #11 — passive poll auto-lock and clipboard expectedText", () => {
  const worker = read("src/background/service-worker.ts");
  const app = read("src/ui/App.tsx");
  const auth = read("src/ui/screens/AuthScreen.tsx");
  const safePanel = read("src/ui/screens/safe/VaultPlusPanel.tsx");

  it("#3: passive GET_VAULT skips scheduleAutoLock, LOCK/AUTO_LOCK broadcast OV_VAULT_LOCKED, App clears plaintext", () => {
    expect(worker).toContain("getUnlockedKey(!request.passive)");
    expect(worker).toContain('OV_VAULT_LOCKED');
    expect(app).toContain("passive: silent");
    expect(app).toContain('msg?.type === "OV_VAULT_LOCKED"');
  });

  it("#11: UI and context-menu secret copies record expectedText for timed clipboard clear", () => {
    expect(worker).toContain("request.expectedText");
    expect(worker).toContain("[SESSION_KEYS.CLIPBOARD_EXPECTED]: pw");
    expect(app).toContain("expectedText: text");
    expect(auth).toContain("expectedText: vaultPlusRecoveredKey");
    expect(auth).toContain("expectedText: createdRecoveryKey");
    expect(safePanel).toContain("expectedText: recoverySheetKey");
    expect(safePanel).toContain("expectedText: notesDraft");
  });
});
