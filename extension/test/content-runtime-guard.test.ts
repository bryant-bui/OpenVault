import { readFileSync } from "node:fs";
import { describe, expect, it, vi } from "vitest";
import {
  createContentRuntimeGuard,
  isExtensionContextInvalidated,
  type ContentChromeLike,
} from "../src/content/runtime-guard.js";

const invalidated = () => new Error("Extension context invalidated.");

function guardWith(chromeApi: ContentChromeLike) {
  const onInvalidated = vi.fn();
  const guard = createContentRuntimeGuard({
    getChrome: () => chromeApi,
    onInvalidated,
  });
  return { guard, onInvalidated };
}

describe("content runtime guard", () => {
  it("recognises invalidated-context errors", () => {
    expect(isExtensionContextInvalidated(invalidated())).toBe(true);
    expect(isExtensionContextInvalidated("Extension context invalidated.")).toBe(true);
    expect(isExtensionContextInvalidated(new Error("worker unavailable"))).toBe(false);
  });

  it("catches a synchronous sendMessage throw and shuts down once", async () => {
    const sendMessage = vi.fn(() => {
      throw invalidated();
    });
    const { guard, onInvalidated } = guardWith({
      runtime: { id: "openvault", sendMessage },
    });

    await expect(guard.sendMessage({ type: "PING" })).resolves.toBeNull();
    await expect(guard.sendMessage({ type: "PING" })).resolves.toBeNull();

    expect(sendMessage).toHaveBeenCalledTimes(1);
    expect(onInvalidated).toHaveBeenCalledTimes(1);
    expect(guard.isInvalidated()).toBe(true);
    expect(guard.isAlive()).toBe(false);
  });

  it("catches a rejected sendMessage promise without an unhandled rejection", async () => {
    const { guard, onInvalidated } = guardWith({
      runtime: {
        id: "openvault",
        sendMessage: vi.fn(async () => {
          throw invalidated();
        }),
      },
    });

    await expect(guard.sendMessage({ type: "PING" })).resolves.toBeNull();
    expect(onInvalidated).toHaveBeenCalledTimes(1);
  });

  it("detects reload from the missing runtime id before another API call", async () => {
    const sendMessage = vi.fn(async () => ({ ok: true }));
    const chromeApi: ContentChromeLike = {
      runtime: { id: "openvault", sendMessage },
    };
    const { guard, onInvalidated } = guardWith(chromeApi);

    expect(guard.isAlive()).toBe(true);
    chromeApi.runtime!.id = undefined;

    expect(guard.isAlive()).toBe(false);
    await expect(guard.sendMessage({ type: "PING" })).resolves.toBeNull();
    expect(sendMessage).not.toHaveBeenCalled();
    expect(onInvalidated).toHaveBeenCalledTimes(1);
  });

  it("guards storage, getURL, i18n and listener registration", async () => {
    const { guard, onInvalidated } = guardWith({
      runtime: {
        id: "openvault",
        getURL: () => {
          throw invalidated();
        },
        onMessage: {
          addListener: () => {
            throw invalidated();
          },
        },
      },
      storage: {
        local: {
          get: async () => {
            throw invalidated();
          },
        },
        onChanged: {
          addListener: () => {
            throw invalidated();
          },
        },
      },
      i18n: {
        getUILanguage: () => {
          throw invalidated();
        },
      },
    });

    await expect(guard.storageGet(["ovUiTheme"])).resolves.toBeNull();
    expect(guard.getURL("inline-unlock.html")).toBeNull();
    expect(guard.uiLanguage()).toBe("");
    expect(guard.addStorageChangedListener(() => undefined)).toBe(false);
    expect(guard.addRuntimeMessageListener(() => undefined)).toBe(false);
    expect(onInvalidated).toHaveBeenCalledTimes(1);
  });

  it("passes through healthy runtime and storage calls", async () => {
    const { guard, onInvalidated } = guardWith({
      runtime: {
        id: "openvault",
        sendMessage: async (message) => ({ ok: true, message }),
        getURL: (path) => `chrome-extension://openvault/${path}`,
      },
      storage: {
        local: { get: async () => ({ ovUiTheme: "dark" }) },
      },
      i18n: { getUILanguage: () => "vi" },
    });

    await expect(guard.sendMessage({ type: "PING" })).resolves.toEqual({
      ok: true,
      message: { type: "PING" },
    });
    await expect(guard.storageGet(["ovUiTheme"])).resolves.toEqual({
      ovUiTheme: "dark",
    });
    expect(guard.getURL("inline-unlock.html")).toContain("inline-unlock.html");
    expect(guard.uiLanguage()).toBe("vi");
    expect(onInvalidated).not.toHaveBeenCalled();
  });

  it("keeps direct Chrome API access out of the content script", () => {
    const autofill = readFileSync("src/content/autofill.ts", "utf8");
    const webauthn = readFileSync("src/content/webauthn-main.ts", "utf8");

    expect(autofill).not.toMatch(/\bchrome\.(runtime|storage|i18n)\b/);
    expect(webauthn).not.toMatch(/\bchrome\.(runtime|storage|i18n)\b/);
    expect(autofill).toContain("domObserver?.disconnect()");
    expect(autofill).toContain("window.clearInterval(validateTimer)");
    expect(autofill).toContain("overlayRef?.host.remove()");
  });
});
