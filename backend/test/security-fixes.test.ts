import {
  KdfType,
  deriveMasterKey,
  deriveMasterPasswordHash,
  generateProtectedRsaKeyPair,
  generateRecoveryKey,
  generateSafeKey,
  generateUserSymmetricKey,
  protectSafeKeyWithPin,
  protectSafeKeyWithRecoveryKey,
  protectSymmetricKey,
  stretchMasterKey,
} from "@openvault/crypto-core";
import {
  applyD1Migrations,
  reset,
} from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeEach, describe, expect, it } from "vitest";

async function apiFetch(path: string, init?: RequestInit): Promise<Response> {
  if (!exports.default) {
    throw new Error("Default worker export unavailable");
  }
  return exports.default.fetch(`https://vault.openvault.test${path}`, init);
}

function decodeJwtPayload(token: string): Record<string, unknown> {
  const part = token.split(".")[1]!;
  return JSON.parse(Buffer.from(part, "base64url").toString("utf-8")) as Record<string, unknown>;
}

function decodeJwtHeader(token: string): Record<string, unknown> {
  const part = token.split(".")[0]!;
  return JSON.parse(Buffer.from(part, "base64url").toString("utf-8")) as Record<string, unknown>;
}

async function register(
  email: string,
  kdfIterations: number,
  kdf = KdfType.PBKDF2_SHA256,
  kdfMemory?: number,
) {
  const masterKey = await deriveMasterKey("Master-Password!2026", email, {
    kdf,
    kdfIterations,
    kdfMemory,
  } as never);
  const masterPasswordHash = await deriveMasterPasswordHash(masterKey, "Master-Password!2026", 1);
  const stretched = await stretchMasterKey(masterKey);
  const userKey = generateUserSymmetricKey();
  const protectedKey = await protectSymmetricKey(userKey, stretched);
  const rsa = await generateProtectedRsaKeyPair(userKey);

  const res = await apiFetch("/identity/accounts/register/finish", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      email,
      name: "Fix Test Owner",
      masterPasswordHash,
      userSymmetricKey: protectedKey,
      kdf,
      kdfIterations,
      kdfMemory,
      userAsymmetricKeys: rsa,
    }),
  });
  return { res, masterPasswordHash };
}

async function registerAndLogin(email = "fix-owner@openvault.test") {
  const { res, masterPasswordHash } = await register(email, 600_000);
  expect(res.status).toBe(200);

  const form = new URLSearchParams({
    grant_type: "password",
    username: email,
    password: masterPasswordHash,
    scope: "api offline_access",
    client_id: "browser",
    deviceType: "2",
    deviceIdentifier: "chrome-ext-fix-1",
    deviceName: "Chrome",
  });
  const tokenRes = await apiFetch("/identity/connect/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: form.toString(),
  });
  expect(tokenRes.status).toBe(200);
  const tokenJson = (await tokenRes.json()) as {
    access_token: string;
    refresh_token: string;
  };
  return { masterPasswordHash, accessToken: tokenJson.access_token, refreshToken: tokenJson.refresh_token };
}

async function setupSafe(accessToken: string) {
  const safeKey = generateSafeKey();
  const recovery = generateRecoveryKey();
  const pinKdf = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
  const pinWrapped = await protectSafeKeyWithPin(safeKey, "135790", pinKdf);
  const recWrapped = await protectSafeKeyWithRecoveryKey(safeKey, recovery.formatted);
  const setupRes = await apiFetch("/api/openvault/safe/setup", {
    method: "POST",
    headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      kdfType: pinWrapped.kdfConfig.kdf,
      kdfIterations: pinWrapped.kdfConfig.kdfIterations,
      passcodeSalt: pinWrapped.saltB64,
      passcodeEncryptedSafeKey: pinWrapped.encryptedSafeKey,
      recoverySalt: recWrapped.saltB64,
      recoveryKdfIterations: recWrapped.iterations,
      recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
    }),
  });
  expect(setupRes.status).toBe(201);
  return { safeKey, pinWrapped, recWrapped };
}

describe("OpenVault Backend — security-fix verification", () => {
  beforeEach(async () => {
    await reset();
    await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  });

  it("rejects weak KDF configs for new accounts (M-BE-6)", async () => {
    // PBKDF2 below the 600k floor for new accounts
    const weakPbkdf2 = await register("weak-pbkdf2@openvault.test", 100_000);
    expect(weakPbkdf2.res.status).toBe(400);

    // Floor-compliant registration still works
    const ok = await register("strong@openvault.test", 600_000);
    expect(ok.res.status).toBe(200);
  });

  it("enforces Argon2id floors in the KDF validator (M-BE-6)", async () => {
    // Argon2id derivation itself cannot run in this test worker (WASM
    // compile is disallowed), so the floor is verified at the validator
    // level — the same function the register / Safe handlers call.
    const { validateNewKdfConfig } = await import("../src/security/kdf.js");
    expect(validateNewKdfConfig(1, 1, 15, 4)).toMatch(/Argon2id iterations/);
    expect(validateNewKdfConfig(1, 3, 15, 4)).toMatch(/Argon2id memory/);
    expect(validateNewKdfConfig(1, 3, 64, 4)).toBeNull();
    expect(validateNewKdfConfig(1, 3, null, null)).toBeNull(); // defaults 64 MiB / 4
    expect(validateNewKdfConfig(0, 100_000, null, null)).toMatch(/PBKDF2/);
    expect(validateNewKdfConfig(0, 600_000, null, null)).toBeNull();
  });

  it("issues JWTs with only sub + stamp hash, kid and jti (M-BE-5, L-BE-1)", async () => {
    const { accessToken } = await registerAndLogin();
    const header = decodeJwtHeader(accessToken);
    expect(header.alg).toBe("HS256");
    expect(header.kid).toBe("current");
    const claims = decodeJwtPayload(accessToken);
    expect(typeof claims.sub).toBe("string");
    expect(claims.sstamp).toMatch(/^[0-9a-f]{64}$/);
    expect(typeof claims.jti).toBe("string");
    expect(claims).not.toHaveProperty("email");
    expect(claims).not.toHaveProperty("name");
    expect(claims).not.toHaveProperty("premium");
    // Access TTL is capped at 1h
    expect((claims.exp as number) - (claims.iat as number)).toBeLessThanOrEqual(3600);
  });

  it("merges refresh-token errors and binds refresh to device (M-BE-4, M-BE-5)", async () => {
    const { refreshToken } = await registerAndLogin();

    // Unknown token -> the same generic message as revoked/expired
    const unknown = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "refresh_token",
        refresh_token: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
      }).toString(),
    });
    expect(unknown.status).toBe(400);
    expect(((await unknown.json()) as { error_description: string }).error_description).toBe(
      "Invalid refresh token",
    );

    // Device mismatch -> same generic message
    const mismatch = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "refresh_token",
        refresh_token: refreshToken,
        deviceIdentifier: "someone-elses-device",
      }).toString(),
    });
    expect(mismatch.status).toBe(400);
    expect(((await mismatch.json()) as { error_description: string }).error_description).toBe(
      "Invalid refresh token",
    );

    // No device identifier presented -> refresh still works
    const ok = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "refresh_token",
        refresh_token: refreshToken,
      }).toString(),
    });
    expect(ok.status).toBe(200);
  });

  it("rejects non-form token requests (M-BE-9)", async () => {
    const res = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "text/plain" },
      body: "grant_type=password&username=x&password=y",
    });
    expect(res.status).toBe(415);
  });

  it("requires master-password re-auth to change Safe passcode and never clears lockout there (H-BE-3)", async () => {
    const { accessToken, masterPasswordHash } = await registerAndLogin();
    const authHeaders = {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    };
    const { safeKey, pinWrapped } = await setupSafe(accessToken);

    // Two failed PIN attempts
    for (let i = 0; i < 2; i++) {
      const res = await apiFetch("/api/openvault/safe/unlock-attempt", {
        method: "POST",
        headers: authHeaders,
        body: JSON.stringify({ success: false }),
      });
      expect(res.status).toBe(200);
    }

    const newPinWrapped = await protectSafeKeyWithPin(safeKey, "987654", {
      kdf: KdfType.PBKDF2_SHA256,
      kdfIterations: 600_000,
    });
    const changeBody = {
      mode: "change",
      kdfType: newPinWrapped.kdfConfig.kdf,
      kdfIterations: newPinWrapped.kdfConfig.kdfIterations,
      passcodeSalt: newPinWrapped.saltB64,
      passcodeEncryptedSafeKey: newPinWrapped.encryptedSafeKey,
    };

    // Missing masterPasswordHash -> 400
    const missing = await apiFetch("/api/openvault/safe/passcode", {
      method: "PUT",
      headers: authHeaders,
      body: JSON.stringify(changeBody),
    });
    expect(missing.status).toBe(400);

    // Wrong master password -> 400
    const wrong = await apiFetch("/api/openvault/safe/passcode", {
      method: "PUT",
      headers: authHeaders,
      body: JSON.stringify({ ...changeBody, masterPasswordHash: "wrong-hash-padding-1234567890" }),
    });
    expect(wrong.status).toBe(400);

    // Correct master password -> 200, but the 2 failed attempts are NOT reset
    const ok = await apiFetch("/api/openvault/safe/passcode", {
      method: "PUT",
      headers: authHeaders,
      body: JSON.stringify({ ...changeBody, masterPasswordHash }),
    });
    expect(ok.status).toBe(200);
    const okJson = (await ok.json()) as { failedAttempts: number; recoveryRequired: boolean };
    expect(okJson.failedAttempts).toBe(2);
    expect(okJson.recoveryRequired).toBe(false);
    expect(pinWrapped.encryptedSafeKey).not.toBe(newPinWrapped.encryptedSafeKey);

    // mode=recovery on the change endpoint is redirected to /recover
    const recoveryMode = await apiFetch("/api/openvault/safe/passcode", {
      method: "PUT",
      headers: authHeaders,
      body: JSON.stringify({ ...changeBody, mode: "recovery", masterPasswordHash }),
    });
    expect(recoveryMode.status).toBe(400);
    expect(((await recoveryMode.json()) as { error: string }).error).toBe("use_recovery_endpoint");

    // /recover while NOT in recovery state -> 409
    const recover = await apiFetch("/api/openvault/safe/recover", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ ...changeBody, masterPasswordHash }),
    });
    expect(recover.status).toBe(409);
  });

  it("rate-limits manual backups per user and returns no global counts (H-BE-2)", async () => {
    const { accessToken } = await registerAndLogin();
    const authHeaders = { Authorization: `Bearer ${accessToken}` };

    for (let i = 0; i < 5; i++) {
      const res = await apiFetch("/api/openvault/backup", {
        method: "POST",
        headers: authHeaders,
      });
      expect(res.status).toBe(200);
      const body = (await res.json()) as Record<string, unknown>;
      expect(body).not.toHaveProperty("userCount");
      expect(body).toHaveProperty("cipherCount");
      expect(body).toHaveProperty("key");
      expect(String(body.key)).toContain("backups/");
    }

    // 6th manual backup within the hour -> 429 with Retry-After
    const limited = await apiFetch("/api/openvault/backup", {
      method: "POST",
      headers: authHeaders,
    });
    expect(limited.status).toBe(429);
    expect(limited.headers.get("Retry-After")).toBeTruthy();

    const listRes = await apiFetch("/api/openvault/backups", { headers: authHeaders });
    expect(listRes.status).toBe(200);
    const { backups } = (await listRes.json()) as { backups: { key: string }[] };
    expect(backups.length).toBe(5);
  });
});
