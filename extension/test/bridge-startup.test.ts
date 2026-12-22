import { afterEach, describe, expect, it, vi } from "vitest";
import { sendBg } from "../src/ui/components/bridge.js";

describe("extension startup bridge", () => {
  afterEach(() => {
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  it("retries GET_STATUS while the service worker is starting", async () => {
    vi.useFakeTimers();
    const sendMessage = vi
      .fn()
      .mockRejectedValueOnce(
        new Error("Could not establish connection. Receiving end does not exist."),
      )
      .mockResolvedValueOnce({ ok: true, data: { hasAccount: true } });
    vi.stubGlobal("chrome", { runtime: { sendMessage } });

    const result = sendBg<{ hasAccount: boolean }>({ type: "GET_STATUS" });
    await vi.advanceTimersByTimeAsync(150);

    await expect(result).resolves.toEqual({ hasAccount: true });
    expect(sendMessage).toHaveBeenCalledTimes(2);
  });

  it("does not retry mutations", async () => {
    const sendMessage = vi
      .fn()
      .mockRejectedValue(new Error("Could not establish connection. Receiving end does not exist."));
    vi.stubGlobal("chrome", { runtime: { sendMessage } });

    await expect(sendBg({ type: "LOCK" })).rejects.toThrow("Receiving end does not exist");
    expect(sendMessage).toHaveBeenCalledTimes(1);
  });
});
