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

  it("wakes the worker before sending a Vault+ unlock secret once", async () => {
    const sendMessage = vi
      .fn()
      .mockResolvedValueOnce({ ok: true, data: { hasAccount: true } })
      .mockResolvedValueOnce({ ok: true, data: { unlocked: true } });
    vi.stubGlobal("chrome", { runtime: { sendMessage } });

    await expect(
      sendBg({
        type: "SAFE_UNLOCK_CREDENTIAL",
        secret: "test-master-password",
        credentialType: "passphrase",
      }),
    ).resolves.toEqual({ unlocked: true });
    expect(sendMessage.mock.calls.map(([request]) => request.type)).toEqual([
      "GET_STATUS",
      "SAFE_UNLOCK_CREDENTIAL",
    ]);
  });

  it("recovers Vault+ status if the unlock response is lost after success", async () => {
    const sendMessage = vi
      .fn()
      .mockResolvedValueOnce({ ok: true, data: { hasAccount: true } })
      .mockResolvedValueOnce(undefined)
      .mockResolvedValueOnce({ ok: true, data: { unlocked: true } });
    vi.stubGlobal("chrome", { runtime: { sendMessage } });

    await expect(
      sendBg({ type: "SAFE_UNLOCK_PIN", pin: "246810" }),
    ).resolves.toEqual({ unlocked: true });
    expect(sendMessage.mock.calls.map(([request]) => request.type)).toEqual([
      "GET_STATUS",
      "SAFE_UNLOCK_PIN",
      "SAFE_GET_STATUS",
    ]);
  });

  it("does not resend a Vault+ secret when the worker restarts mid-unlock", async () => {
    const sendMessage = vi
      .fn()
      .mockResolvedValueOnce({ ok: true, data: { hasAccount: true } })
      .mockRejectedValueOnce(new Error("The message port closed before a response was received."))
      .mockResolvedValueOnce({ ok: true, data: { unlocked: false } });
    vi.stubGlobal("chrome", { runtime: { sendMessage } });

    await expect(
      sendBg({
        type: "SAFE_UNLOCK_CREDENTIAL",
        secret: "test-master-password",
        credentialType: "passphrase",
      }),
    ).rejects.toThrow("Extension vừa khởi động lại");
    expect(
      sendMessage.mock.calls.filter(([request]) => request.type === "SAFE_UNLOCK_CREDENTIAL"),
    ).toHaveLength(1);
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
