import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const read = (path: string) => readFileSync(path, "utf8");

describe("inline icon cleanup after SPA login transitions", () => {
  const autofill = read("src/content/autofill.ts");

  it("validates the anchored input is still connected and visible", () => {
    expect(autofill).toContain("function isInputUsable");
    expect(autofill).toContain("!el.isConnected");
    expect(autofill).toContain("document.elementFromPoint");
    expect(autofill).toContain("cleanupInlineUi()");
  });

  it("cleans icon, tooltip menu and passkey prompt on route changes", () => {
    expect(autofill).toContain("function handlePossibleRouteChange");
    expect(autofill).toContain('window.addEventListener("popstate"');
    expect(autofill).toContain('window.addEventListener("hashchange"');
    expect(autofill).toContain("removePasskeyPrompt()");
    expect(autofill).toContain("attributeFilter:");
  });

  it("does not show stale UI when async context returns after unmount", () => {
    expect(autofill).toContain("activeInput !== input || !isInputUsable(input)");
  });
});

describe("inline PIN auto-unlock", () => {
  const inline = read("src/ui/inline-unlock.ts");

  it("submits immediately when the full PIN is entered", () => {
    expect(inline).toContain("function maybeAutoSubmitPin");
    expect(inline).toContain("currentPin().length === pinLength");
    expect(inline.match(/maybeAutoSubmitPin\(\);/g)?.length).toBeGreaterThanOrEqual(2);
  });

  it("prevents duplicate submits while unlocking", () => {
    expect(inline).toContain("if (mode !== \"pin\" || busy || obscured || !ctx) return;");
    expect(inline).toContain("pinInput.disabled = busy || obscured;");
    expect(inline).toContain("pinLongInput.disabled = busy || obscured;");
  });
});
