import { describe, expect, it, vi } from "vitest";
import { resolvePasskeyCrossOrigin, resolveSenderPageUrl } from "../src/shared/sender-url.js";

/**
 * H-EX-2 PoC (unit): the background must derive the page URL from
 * Chrome-attested sender data, never from a URL the content script claims.
 * A malicious iframe that reports `url: "https://bank.example"` must not
 * be able to harvest bank credentials — there is no request.url parameter
 * at all, so there is nothing for the attacker to spoof.
 */
describe("H-EX-2 — resolveSenderPageUrl trusts only the sender", () => {
  const fakeNav = (frameUrl?: string) => ({
    getFrame: vi.fn(async () => (frameUrl ? { url: frameUrl, tabId: 7, frameId: 3 } : null)),
  });

  it("top frame: uses sender.tab.url even when the page claims another URL", async () => {
    const sender = {
      tab: { id: 7, url: "https://real-site.example/login" },
      frameId: 0,
      url: "https://real-site.example/login",
    } as unknown as chrome.runtime.MessageSender;
    // There is no way to pass a spoofed request.url — the function does not
    // accept one. The attacker-controlled string simply has nowhere to go.
    await expect(resolveSenderPageUrl(sender, fakeNav() as never)).resolves.toBe(
      "https://real-site.example/login",
    );
  });

  it("subframe: uses webNavigation.getFrame, not sender.tab.url", async () => {
    const sender = {
      tab: { id: 7, url: "https://top.example/" },
      frameId: 3,
      url: "https://iframe.example/widget",
    } as unknown as chrome.runtime.MessageSender;
    await expect(
      resolveSenderPageUrl(sender, fakeNav("https://iframe.example/widget") as never),
    ).resolves.toBe("https://iframe.example/widget");
  });

  it("subframe: getFrame failure falls back to Chrome-attested sender.url", async () => {
    const sender = {
      tab: { id: 7, url: "https://top.example/" },
      frameId: 3,
      url: "https://iframe.example/widget",
    } as unknown as chrome.runtime.MessageSender;
    const failingNav = { getFrame: vi.fn(async () => { throw new Error("no frame"); }) };
    await expect(resolveSenderPageUrl(sender, failingNav as never)).resolves.toBe(
      "https://iframe.example/widget",
    );
  });

  it("returns null when no trustworthy URL exists — callers must refuse to match", async () => {
    const sender = { frameId: 0 } as unknown as chrome.runtime.MessageSender;
    await expect(resolveSenderPageUrl(sender, fakeNav() as never)).resolves.toBeNull();
  });

  it("Ponytail #10: subframe without getFrame or sender.url returns null (never top tab URL)", async () => {
    const sender = {
      tab: { id: 7, url: "https://top.example/" },
      frameId: 3,
    } as unknown as chrome.runtime.MessageSender;
    const failingNav = { getFrame: vi.fn(async () => null) };
    await expect(resolveSenderPageUrl(sender, failingNav as never)).resolves.toBeNull();
  });

  it("Ponytail #10: resolvePasskeyCrossOrigin computes crossOrigin from sender metadata", () => {
    expect(
      resolvePasskeyCrossOrigin("https://example.com", {
        frameId: 0,
        tab: { url: "https://example.com/" },
      } as unknown as chrome.runtime.MessageSender),
    ).toBe(false);
    expect(
      resolvePasskeyCrossOrigin("https://iframe.example", {
        frameId: 2,
        tab: { url: "https://top.example/" },
      } as unknown as chrome.runtime.MessageSender),
    ).toBe(true);
    expect(
      resolvePasskeyCrossOrigin("https://example.com", {
        frameId: 2,
        tab: { url: "https://example.com/page" },
      } as unknown as chrome.runtime.MessageSender),
    ).toBe(false);
    expect(
      resolvePasskeyCrossOrigin("https://iframe.example", {
        frameId: 2,
      } as unknown as chrome.runtime.MessageSender),
    ).toBe(true);
  });
});
