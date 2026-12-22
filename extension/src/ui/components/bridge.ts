import type { BgRequest, BgResponse } from "../../shared/types.js";

const STARTUP_RETRY_DELAYS_MS = [150, 300, 600, 1_200] as const;

function isStartupConnectionError(error: unknown): boolean {
  const message = error instanceof Error ? error.message : String(error);
  return /receiving end does not exist|could not establish connection|service worker.*(?:starting|not ready)|no response/i.test(
    message,
  );
}

export async function sendBg<T = unknown>(request: BgRequest): Promise<T> {
  // After an extension reload, Chrome can open the popup before the MV3
  // service worker has registered its message listener. GET_STATUS is a
  // read-only startup probe, so retry only that request; never retry a
  // mutation that might already have reached the background worker.
  const attempts = request.type === "GET_STATUS" ? STARTUP_RETRY_DELAYS_MS.length + 1 : 1;
  let lastError: unknown;

  for (let attempt = 0; attempt < attempts; attempt += 1) {
    try {
      const response = (await chrome.runtime.sendMessage(request)) as BgResponse<T> | undefined;
      if (!response) {
        throw new Error("Không nhận được phản hồi từ OpenVault Service Worker.");
      }
      if (!response.ok) {
        throw new Error(response.error);
      }
      return response.data;
    } catch (error) {
      lastError = error;
      const canRetry =
        attempt < attempts - 1 &&
        (isStartupConnectionError(error) ||
          (error instanceof Error && error.message.includes("Không nhận được phản hồi")));
      if (!canRetry) throw error;
      await new Promise((resolve) => setTimeout(resolve, STARTUP_RETRY_DELAYS_MS[attempt]));
    }
  }

  throw lastError instanceof Error ? lastError : new Error("OpenVault startup error");
}

export async function getActiveTab(): Promise<chrome.tabs.Tab | null> {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  return tab ?? null;
}
