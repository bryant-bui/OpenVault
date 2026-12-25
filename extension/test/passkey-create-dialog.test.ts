import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const read = (path: string) => readFileSync(path, "utf8");

describe("passkey create dialog lifecycle", () => {
  const autofill = read("src/content/autofill.ts");

  it("does not tie the passkey modal to a usable login input", () => {
    // Regression: account-settings pages have no login input, so the
    // 300ms validate loop removed the create card ~0.1s after it opened.
    const validate = autofill.slice(
      autofill.indexOf("function validateActiveInput"),
      autofill.indexOf("function handlePossibleRouteChange"),
    );
    expect(validate).not.toContain(
      'querySelector(".ov-inline-trigger, .ov-dropdown, .ov-pk-card")',
    );
    expect(validate).toContain(".ov-inline-trigger, .ov-dropdown");
  });

  it("only cancels the passkey modal on page/route lifecycle", () => {
    expect(autofill).toContain(
      "function cleanupInlineUi(clearActive = true, cancelPasskeyPrompt = false)",
    );
    expect(autofill).toContain("if (cancelPasskeyPrompt)");
    expect(autofill).toContain("cleanupInlineUi(true, true)");
  });

  it("registers create as the active modal so abort can cancel it", () => {
    const create = autofill.slice(
      autofill.indexOf("async function handleWebAuthnCreate"),
      autofill.indexOf("async function handleWebAuthnGet"),
    );
    expect(create).toContain("activeModalPasskey = {");
    expect(create).toContain("activeModalPasskey.cancel()");
  });
});
