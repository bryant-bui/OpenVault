/**
 * H-EX-2: never trust the URL a content script claims.
 *
 * The page URL for autofill / card / identity matching is derived from
 * Chrome-attested sender data only:
 * - top frame (frameId 0): `sender.tab.url`
 * - subframe: `chrome.webNavigation.getFrame()` (authoritative frame URL),
 *   falling back to `sender.url` (also Chrome-attested, never page-controlled)
 *
 * Returns null when no trustworthy URL can be determined — callers must
 * then refuse to match/fill anything. The `request.url` field sent by a
 * content script is NEVER read here (it is not even a parameter): a
 * malicious iframe cannot claim another site's URL to harvest its
 * credentials.
 *
 * Extracted from the service worker into this shared module so the rule
 * is unit-testable (see `test/sender-url.test.ts`); the service worker
 * passes the real `chrome.webNavigation`, tests pass a fake.
 */
export async function resolveSenderPageUrl(
  sender: chrome.runtime.MessageSender,
  webNavigation?: typeof chrome.webNavigation,
): Promise<string | null> {
  const tabId = sender.tab?.id;
  const frameId = sender.frameId ?? 0;
  if (frameId !== 0 && typeof tabId === "number") {
    try {
      const frame = await webNavigation?.getFrame({ tabId, frameId });
      if (frame?.url) return frame.url;
    } catch {
      // Fall through to sender.url below
    }
  }
  if (frameId === 0) {
    return sender.tab?.url ?? sender.url ?? null;
  }
  return sender.url ?? null;
}

/**
 * Computes WebAuthn `clientDataJSON.crossOrigin` from Chrome-attested sender
 * metadata instead of trusting the page-supplied value.
 */
export function resolvePasskeyCrossOrigin(
  claimedOrigin: string,
  sender: chrome.runtime.MessageSender,
): boolean {
  if ((sender.frameId ?? 0) === 0) return false;
  if (!sender.tab?.url) return true;
  try {
    return new URL(sender.tab.url).origin !== claimedOrigin;
  } catch {
    return true;
  }
}
