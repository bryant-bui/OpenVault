import type { BgRequest, BgResponse } from "../../shared/types.js";

const STARTUP_RETRY_DELAYS_MS = [150, 300, 600, 1_200] as const;
const NO_RESPONSE_MESSAGE = "Không nhận được phản hồi từ OpenVault Service Worker.";
const WORKER_RESTARTED_MESSAGE =
  "Extension vừa khởi động lại nên chưa xác nhận được kết quả. Hãy thử mở khóa lại.";

function isStartupConnectionError(error: unknown): boolean {
  const message = error instanceof Error ? error.message : String(error);
  return /receiving end does not exist|could not establish connection|service worker.*(?:starting|not ready)|message port closed|extension context invalidated|no response/i.test(
    message,
  );
}

function isNoResponseError(error: unknown): boolean {
  return (
    isStartupConnectionError(error) ||
    (error instanceof Error && error.message === NO_RESPONSE_MESSAGE)
  );
}

async function sendOnce<T>(request: BgRequest): Promise<T> {
  const response = (await chrome.runtime.sendMessage(request)) as BgResponse<T> | undefined;
  if (!response) {
    throw new Error(NO_RESPONSE_MESSAGE);
  }
  if (!response.ok) {
    throw new Error(response.error);
  }
  return response.data;
}

async function sendWithStartupRetry<T>(request: BgRequest): Promise<T> {
  let lastError: unknown;

  for (let attempt = 0; attempt <= STARTUP_RETRY_DELAYS_MS.length; attempt += 1) {
    try {
      return await sendOnce<T>(request);
    } catch (error) {
      lastError = error;
      const canRetry = attempt < STARTUP_RETRY_DELAYS_MS.length && isNoResponseError(error);
      if (!canRetry) throw error;
      await new Promise((resolve) => setTimeout(resolve, STARTUP_RETRY_DELAYS_MS[attempt]));
    }
  }

  throw lastError instanceof Error ? lastError : new Error("OpenVault startup error");
}

function isSafeUnlockRequest(request: BgRequest): boolean {
  return request.type === "SAFE_UNLOCK_PIN" || request.type === "SAFE_UNLOCK_CREDENTIAL";
}

export async function sendBg<T = unknown>(request: BgRequest): Promise<T> {
  // After an extension reload, Chrome can open the popup before the MV3
  // service worker has registered its message listener. GET_STATUS is a
  // read-only startup probe, so retry only that request; never retry a
  // mutation that might already have reached the background worker.
  if (request.type === "GET_STATUS") {
    return sendWithStartupRetry<T>(request);
  }

  if (!isSafeUnlockRequest(request)) {
    return sendOnce<T>(request);
  }

  // Vault+ unlock performs several network calls plus Argon2id. Wake the
  // worker with the read-only probe first so a cold/reloaded worker is ready
  // before the secret is sent. The unlock itself is still sent exactly once:
  // automatically resending it could burn another lockout attempt.
  await sendWithStartupRetry({ type: "GET_STATUS" });

  try {
    return await sendOnce<T>(request);
  } catch (error) {
    if (!isNoResponseError(error)) throw error;

    // The worker may have finished unlocking and then been restarted before
    // Chrome delivered its response. Check the resulting state instead of
    // resending the PIN/password. SAFE_GET_STATUS is read-only with respect
    // to the unlock attempt and also wakes the replacement worker.
    try {
      const status = await sendWithStartupRetry<{ unlocked?: unknown }>({
        type: "SAFE_GET_STATUS",
        forceSync: false,
      });
      if (status?.unlocked === true) {
        return status as T;
      }
    } catch {
      // Fall through to the short, actionable restart message below.
    }
    throw new Error(WORKER_RESTARTED_MESSAGE);
  }
}

export async function getActiveTab(): Promise<chrome.tabs.Tab | null> {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  return tab ?? null;
}
