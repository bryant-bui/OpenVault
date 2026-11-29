/**
 * OpenVault MV3 Offscreen Document (Reason: CLIPBOARD)
 * Only uses chrome.runtime messaging + Web DOM copy event (per MV3 restrictions).
 * Handles background 2FA clipboard copy and automatic timed clipboard clearing
 * even after the popup/sidepanel has closed.
 *
 * L-EX-3: every message is accepted only from our own extension
 * (sender.id === chrome.runtime.id), and the timed clear only wipes the
 * clipboard when it still holds exactly the text the extension wrote — the
 * user's own copies are never destroyed.
 */
function writeClipboardPlaintext(text) {
  let wrote = false;
  const onCopy = (event) => {
    event.preventDefault();
    if (event.clipboardData) {
      event.clipboardData.setData("text/plain", text);
      wrote = true;
    }
  };

  document.addEventListener("copy", onCopy, { once: true });
  const execOk = document.execCommand("copy");
  if (!execOk) {
    document.removeEventListener("copy", onCopy);
  }
  return execOk && wrote;
}

async function clearClipboardIfMatches(expected) {
  // Only clear when the clipboard still holds exactly what the extension
  // wrote. If reading fails (no permission/focus) we do NOT clear — the
  // safe default is to leave the user's clipboard untouched.
  try {
    const current = await navigator.clipboard.readText();
    if (current !== expected) return false;
  } catch {
    return false;
  }
  return writeClipboardPlaintext("");
}

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (sender.id !== chrome.runtime.id) {
    return false;
  }
  if (!message || message.target !== "offscreen") {
    return false;
  }

  if (message.type === "OV_OFFSCREEN_CLIPBOARD") {
    const text = typeof message.text === "string" ? message.text : "";
    const ok = writeClipboardPlaintext(text);
    sendResponse({ ok });
    return false;
  }

  if (message.type === "OV_OFFSCREEN_CLIPBOARD_CLEAR") {
    const expected = typeof message.expected === "string" ? message.expected : "";
    void clearClipboardIfMatches(expected).then((ok) => sendResponse({ ok }));
    return true;
  }

  return false;
});
