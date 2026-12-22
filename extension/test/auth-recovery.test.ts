import { afterEach, describe, expect, it, vi } from "vitest";
import {
  apiRecoverAccount,
  apiRecoveryChallenge,
  apiRegister,
  apiSetRecoveryKit,
} from "../src/shared/api.js";

function mockFetch() {
  const fetchMock = vi.fn(async (_input: string | URL | Request, _init?: RequestInit) =>
    new Response(JSON.stringify({ ok: true, configured: true, recoverySalt: "c2FsdA==" }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    }),
  );
  vi.stubGlobal("fetch", fetchMock);
  return fetchMock;
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("Group 1 auth APIs", () => {
  it("sends username during registration when provided", async () => {
    const fetchMock = mockFetch();
    await apiRegister("https://example.com", {
      email: "user@example.com",
      username: "bryant",
      name: "Bryant",
      masterPasswordHash: "hash",
      userSymmetricKey: "2.a|b|c",
      kdf: 1,
      kdfIterations: 3,
      kdfMemory: 64,
      kdfParallelism: 4,
      userAsymmetricKeys: { publicKey: "public", encryptedPrivateKey: "2.a|b|c" },
    });
    const body = JSON.parse(String(fetchMock.mock.calls[0]![1]?.body));
    expect(body.username).toBe("bryant");
  });

  it("stores only wrapped recovery-kit material with the access token", async () => {
    const fetchMock = mockFetch();
    await apiSetRecoveryKit("https://example.com", "access-token", {
      masterPasswordHash: "hash",
      recoveryEncryptedKey: "2.a|b|c",
      recoverySalt: "c2FsdA==",
      recoveryKdfIterations: 200_000,
      recoveryVerifier: "verifier",
    });
    expect(fetchMock.mock.calls[0]![0]).toBe("https://example.com/api/accounts/recovery-kit");
    expect(new Headers(fetchMock.mock.calls[0]![1]?.headers).get("Authorization")).toBe(
      "Bearer access-token",
    );
    const body = JSON.parse(String(fetchMock.mock.calls[0]![1]?.body));
    expect(body).not.toHaveProperty("recoveryKey");
  });

  it("uses the two-step recovery challenge and rewrapped-key submit", async () => {
    const fetchMock = mockFetch();
    await apiRecoveryChallenge("https://example.com", "User@Example.com");
    await apiRecoveryChallenge("https://example.com", "user@example.com", "verifier");
    await apiRecoverAccount("https://example.com", {
      email: "user@example.com",
      recoveryVerifier: "verifier",
      newMasterPasswordHash: "new-hash",
      key: "2.a|b|c",
      kdf: 1,
      kdfIterations: 3,
      kdfMemory: 64,
      kdfParallelism: 4,
      kdfSalt: "c2FsdA==",
    });
    expect(fetchMock.mock.calls.map((call) => call[0])).toEqual([
      "https://example.com/api/accounts/recover/challenge",
      "https://example.com/api/accounts/recover/challenge",
      "https://example.com/api/accounts/recover",
    ]);
    expect(JSON.parse(String(fetchMock.mock.calls[0]![1]?.body))).toEqual({
      email: "user@example.com",
    });
    expect(JSON.parse(String(fetchMock.mock.calls[2]![1]?.body))).not.toHaveProperty(
      "recoveryKey",
    );
  });
});
