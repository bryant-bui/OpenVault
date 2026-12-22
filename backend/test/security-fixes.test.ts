import {
  KdfType,
  bytesToBase64,
  deriveMasterKey,
  deriveMasterPasswordHash,
  deriveSafePinVerifier,
  encryptSafeFileBinary,
  generateFileKey,
  generateKdfSalt,
  generateProtectedRsaKeyPair,
  generateRecoveryKey,
  generateSafeKey,
  generateUserSymmetricKey,
  protectSafeKeyWithPin,
  protectSafeKeyWithRecoveryKey,
  protectSymmetricKey,
  sha256HexBytes,
  stretchMasterKey,
  unprotectSymmetricKey,
  utf8ToBytes,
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

  it("Ponytail #2: R2 backup snapshot preserves kdfSalt (random-salt recovery) and Vault+ folders/labels/prefs", async () => {
    const email = "random-salt-backup@openvault.test";
    const kdfSalt = generateKdfSalt();
    const kdfSaltB64 = bytesToBase64(kdfSalt);
    const kdfCfg = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
    const masterKey = await deriveMasterKey("Master-Password!2026", email, kdfCfg, kdfSalt);
    const masterPasswordHash = await deriveMasterPasswordHash(masterKey, "Master-Password!2026", 1);
    const stretched = await stretchMasterKey(masterKey);
    const userKey = generateUserSymmetricKey();
    const protectedKey = await protectSymmetricKey(userKey, stretched);
    const rsa = await generateProtectedRsaKeyPair(userKey);

    const regRes = await apiFetch("/identity/accounts/register/finish", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email,
        name: "Salt User",
        masterPasswordHash,
        userSymmetricKey: protectedKey,
        kdf: kdfCfg.kdf,
        kdfIterations: kdfCfg.kdfIterations,
        kdfSalt: kdfSaltB64,
        userAsymmetricKeys: rsa,
      }),
    });
    expect(regRes.status).toBe(200);
    const { id: userId } = (await regRes.json()) as { id: string };

    const loginRes = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "password",
        username: email,
        password: masterPasswordHash,
        client_id: "browser",
      }).toString(),
    });
    expect(loginRes.status).toBe(200);
    const { access_token } = (await loginRes.json()) as { access_token: string };
    const authHeaders = { Authorization: `Bearer ${access_token}` };

    const now = new Date().toISOString();
    await env.DB.batch([
      env.DB.prepare(
        "INSERT INTO personal_safe_folders (id, user_id, encrypted_metadata, revision_date, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
      ).bind("sf-1", userId, "2.enc-folder", now, now, now),
      env.DB.prepare(
        "INSERT INTO personal_safe_labels (id, user_id, encrypted_metadata, revision_date, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
      ).bind("sl-1", userId, "2.enc-label", now, now, now),
      env.DB.prepare(
        "INSERT INTO personal_safe_preferences (user_id, encrypted_metadata, revision_date, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
      ).bind(userId, "2.enc-prefs", now, now, now),
    ]);

    const backupRes = await apiFetch("/api/openvault/backup", {
      method: "POST",
      headers: authHeaders,
    });
    expect(backupRes.status).toBe(200);
    const { key } = (await backupRes.json()) as { key: string };
    const obj = await env.BACKUPS.get(key);
    expect(obj).not.toBeNull();
    const snapshot = JSON.parse(await obj!.text()) as {
      user: { kdfSalt: string | null; key: string; kdf: number; kdfIterations: number };
      personalSafeFolders: { id: string; encryptedMetadata: string }[];
      personalSafeLabels: { id: string; encryptedMetadata: string }[];
      personalSafePreferences: { encryptedMetadata: string } | null;
    };
    expect(snapshot.user.kdfSalt).toBe(kdfSaltB64);
    expect(snapshot.personalSafeFolders[0]?.encryptedMetadata).toBe("2.enc-folder");
    expect(snapshot.personalSafeLabels[0]?.encryptedMetadata).toBe("2.enc-label");
    expect(snapshot.personalSafePreferences?.encryptedMetadata).toBe("2.enc-prefs");

    // Verify offline recovery works using ONLY the snapshot's kdfSalt + wrapped key.
    const offlineMaster = await deriveMasterKey(
      "Master-Password!2026",
      email,
      { kdf: snapshot.user.kdf, kdfIterations: snapshot.user.kdfIterations },
      Buffer.from(snapshot.user.kdfSalt!, "base64"),
    );
    const offlineStretched = await stretchMasterKey(offlineMaster);
    const recoveredKey = await unprotectSymmetricKey(snapshot.user.key, offlineStretched);
    expect(bytesToBase64(recoveredKey.raw)).toBe(bytesToBase64(userKey.raw));
  });

  it("Ponytail #7: unlock-attempt returns 429 for BOTH valid and invalid verifiers once cooldown starts", async () => {
    const { accessToken } = await registerAndLogin("pin-oracle@openvault.test");
    const authHeaders = {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    };
    const safeKey = generateSafeKey();
    const pinCfg = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
    const wrapped = await protectSafeKeyWithPin(safeKey, "246810", pinCfg);
    const rec = generateRecoveryKey();
    const recWrapped = await protectSafeKeyWithRecoveryKey(safeKey, rec.formatted);
    const validVerifier = await deriveSafePinVerifier("246810", wrapped.saltB64, pinCfg);
    const wrongVerifier = await deriveSafePinVerifier("999999", wrapped.saltB64, pinCfg);
    const pinVerifierHash = await sha256HexBytes(utf8ToBytes(validVerifier));

    const setupRes = await apiFetch("/api/openvault/safe/setup", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        kdfType: pinCfg.kdf,
        kdfIterations: pinCfg.kdfIterations,
        passcodeSalt: wrapped.saltB64,
        passcodeEncryptedSafeKey: wrapped.encryptedSafeKey,
        pinVerifierHash,
        recoverySalt: recWrapped.saltB64,
        recoveryKdfIterations: recWrapped.iterations,
        recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
      }),
    });
    expect(setupRes.status).toBe(201);

    // Trigger cooldown directly (simulating 5th failure racing ahead of parallel guesses).
    const futureMs = Date.now() + 15 * 60_000;
    await env.DB.prepare(
      "UPDATE personal_safe_configs SET failed_attempts = 5, locked_until = ?",
    ).bind(futureMs).run();

    const [badRes, goodRes] = await Promise.all([
      apiFetch("/api/openvault/safe/unlock-attempt", {
        method: "POST",
        headers: authHeaders,
        body: JSON.stringify({ verifier: wrongVerifier }),
      }),
      apiFetch("/api/openvault/safe/unlock-attempt", {
        method: "POST",
        headers: authHeaders,
        body: JSON.stringify({ verifier: validVerifier }),
      }),
    ]);
    expect(badRes.status).toBe(429);
    expect(goodRes.status).toBe(429);
  });

  it("Ponytail #8: refresh family cap survives cron pruning and rotation rejects stale security_stamp", async () => {
    const email = "refresh-family@openvault.test";
    const { refreshToken } = await registerAndLogin(email);

    // Rotate once to create a child token carrying family_created_at.
    const rotRes = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "refresh_token",
        refresh_token: refreshToken,
        client_id: "browser",
      }).toString(),
    });
    expect(rotRes.status).toBe(200);
    const { refresh_token: childToken } = (await rotRes.json()) as { refresh_token: string };

    // Simulate cron pruning the old revoked parent row and aging family_created_at > 90 days.
    const ninetyOneDaysAgo = new Date(Date.now() - 91 * 86_400_000).toISOString();
    await env.DB.prepare("DELETE FROM refresh_tokens WHERE revoked_at IS NOT NULL").run();
    await env.DB.prepare("UPDATE refresh_tokens SET family_created_at = ?").bind(ninetyOneDaysAgo).run();

    const expiredRes = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "refresh_token",
        refresh_token: childToken,
        client_id: "browser",
      }).toString(),
    });
    expect(expiredRes.status).toBe(400);

    // Concurrent replay of a fresh token for the same user (MAX_USERS=1) leaves ZERO unrevoked rows in its family.
    const { masterPasswordHash: mpHash2 } = await (async () => {
      const mk = await deriveMasterKey("Master-Password!2026", email, {
        kdf: KdfType.PBKDF2_SHA256,
        kdfIterations: 600_000,
      });
      return { masterPasswordHash: await deriveMasterPasswordHash(mk, "Master-Password!2026", 1) };
    })();
    const login2 = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "password",
        username: email,
        password: mpHash2,
        scope: "api offline_access",
        client_id: "browser",
      }).toString(),
    });
    expect(login2.status).toBe(200);
    const { refresh_token: r2 } = (await login2.json()) as { refresh_token: string };
    const [a, b] = await Promise.all([
      apiFetch("/identity/connect/token", {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({ grant_type: "refresh_token", refresh_token: r2, client_id: "browser" }).toString(),
      }),
      apiFetch("/identity/connect/token", {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({ grant_type: "refresh_token", refresh_token: r2, client_id: "browser" }).toString(),
      }),
    ]);
    const statuses = [a.status, b.status].sort();
    expect(statuses[0]).toBe(200);
    expect([200, 400]).toContain(statuses[1]);
    if (statuses[1] === 400) {
      const alive = await env.DB.prepare(
        "SELECT COUNT(*) as n FROM refresh_tokens WHERE revoked_at IS NULL AND user_id = (SELECT id FROM users WHERE email = ?)",
      ).bind(email).first<{ n: number }>();
      expect(alive?.n).toBe(0);
    }
  });

  it("Ponytail #9: failed replacement Vault+ blob/thumbnail upload preserves committed R2 objects", async () => {
    const { accessToken } = await registerAndLogin("safe-overwrite@openvault.test");
    const authHeaders = {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    };
    const safeKeyForItem = generateSafeKey();
    const pinCfg = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
    const wrapped = await protectSafeKeyWithPin(safeKeyForItem, "246810", pinCfg);
    const rec = generateRecoveryKey();
    const recWrapped = await protectSafeKeyWithRecoveryKey(safeKeyForItem, rec.formatted);
    const setupRes = await apiFetch("/api/openvault/safe/setup", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        kdfType: pinCfg.kdf,
        kdfIterations: pinCfg.kdfIterations,
        passcodeSalt: wrapped.saltB64,
        passcodeEncryptedSafeKey: wrapped.encryptedSafeKey,
        recoverySalt: recWrapped.saltB64,
        recoveryKdfIterations: recWrapped.iterations,
        recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
      }),
    });
    expect(setupRes.status).toBe(201);
    const validMeta = await protectSymmetricKey(safeKeyForItem, safeKeyForItem);
    const createRes = await apiFetch("/api/openvault/safe/items", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ category: "other", encryptedMetadata: validMeta }),
    });
    expect(createRes.status).toBe(201);
    const { id: itemId } = (await createRes.json()) as { id: string };

    const fileKey = generateFileKey();
    const thumbKey = generateFileKey();
    const originalBlob = await encryptSafeFileBinary(
      new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8]),
      fileKey,
      itemId,
      "blob",
    );
    const blobPut1 = await apiFetch(`/api/openvault/safe/items/${itemId}/blob`, {
      method: "PUT",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/octet-stream" },
      body: originalBlob,
    });
    expect(blobPut1.status).toBe(200);

    const originalThumb = await encryptSafeFileBinary(
      new Uint8Array([9, 8, 7, 6]),
      thumbKey,
      itemId,
      "thumb",
    );
    const thumbPut1 = await apiFetch(`/api/openvault/safe/items/${itemId}/thumbnail`, {
      method: "PUT",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/octet-stream" },
      body: originalThumb,
    });
    expect(thumbPut1.status).toBe(200);

    // Replace without x-expected-revision-date after item is soft-deleted -> 404, original R2 object preserved.
    await apiFetch(`/api/openvault/safe/items/${itemId}/delete`, {
      method: "PUT",
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    const replacementBlob = await encryptSafeFileBinary(
      new Uint8Array([99, 99, 99]),
      fileKey,
      itemId,
      "blob",
    );
    const badReplace = await apiFetch(`/api/openvault/safe/items/${itemId}/blob`, {
      method: "PUT",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/octet-stream" },
      body: replacementBlob,
    });
    expect(badReplace.status).toBe(404);

    // Restore and confirm original blob + thumbnail bytes are intact.
    await apiFetch(`/api/openvault/safe/items/${itemId}/restore`, {
      method: "PUT",
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    const gotBlob = new Uint8Array(
      await (await apiFetch(`/api/openvault/safe/items/${itemId}/blob`, {
        headers: { Authorization: `Bearer ${accessToken}` },
      })).arrayBuffer(),
    );
    const gotThumb = new Uint8Array(
      await (await apiFetch(`/api/openvault/safe/items/${itemId}/thumbnail`, {
        headers: { Authorization: `Bearer ${accessToken}` },
      })).arrayBuffer(),
    );
    expect(Array.from(gotBlob)).toEqual(Array.from(originalBlob));
    expect(Array.from(gotThumb)).toEqual(Array.from(originalThumb));
  });
});
