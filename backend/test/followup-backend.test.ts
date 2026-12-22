import {
  KdfType,
  backupKeyFingerprintHex,
  bytesToUtf8,
  decryptBackupPayload,
  decryptUnifiedBackup,
  deriveMasterKey,
  deriveMasterKeyWithRandomSalt,
  deriveMasterPasswordHash,
  deriveSafePinVerifier,
  encryptBackupPayload,
  encryptUnifiedBackup,
  generateBackupKey,
  generateKdfSaltB64,
  generateRecoveryKey,
  generateSafeKey,
  generateUserSymmetricKey,
  protectSafeKeyWithPin,
  protectSafeKeyWithRecoveryKey,
  protectSymmetricKey,
  sha256HexBytes,
  stretchMasterKey,
  unprotectSafeKeyWithPin,
  utf8ToBytes,
} from "@openvault/crypto-core";
import {
  applyD1Migrations,
  reset,
} from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeEach, describe, expect, it } from "vitest";
import { tryFinalizeSafeUpload } from "../src/routes/safe.js";
import { insertCiphersBatchIfUnderQuota } from "../src/routes/vault.js";

async function apiFetch(path: string, init?: RequestInit): Promise<Response> {
  if (!exports.default) {
    throw new Error("Default worker export unavailable");
  }
  return exports.default.fetch(`https://vault.openvault.test${path}`, init);
}

const KDF_CONFIG = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };

async function deriveLoginMaterial(email: string, masterPassword: string, kdfSalt?: string) {
  const masterKey = kdfSalt
    ? await deriveMasterKeyWithRandomSalt(masterPassword, kdfSalt, KDF_CONFIG)
    : await deriveMasterKey(masterPassword, email, KDF_CONFIG);
  const masterPasswordHash = await deriveMasterPasswordHash(masterKey, masterPassword, 1);
  const stretched = await stretchMasterKey(masterKey);
  const userKey = generateUserSymmetricKey();
  const protectedKey = await protectSymmetricKey(userKey, stretched);
  return { masterKey, masterPasswordHash, stretched, userKey, protectedKey };
}

async function registerUser(
  email: string,
  masterPassword = "Master-Password!2026",
  extraBody: Record<string, unknown> = {},
) {
  const mat = await deriveLoginMaterial(email, masterPassword, extraBody.kdfSalt as string | undefined);
  const regRes = await apiFetch("/identity/accounts/register/finish", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      email,
      name: "Follow-up Owner",
      masterPasswordHash: mat.masterPasswordHash,
      userSymmetricKey: mat.protectedKey,
      kdf: KDF_CONFIG.kdf,
      kdfIterations: KDF_CONFIG.kdfIterations,
      ...extraBody,
    }),
  });
  return { regRes, ...mat };
}

async function login(email: string, masterPasswordHash: string): Promise<string> {
  const form = new URLSearchParams({
    grant_type: "password",
    username: email,
    password: masterPasswordHash,
    scope: "api offline_access",
    client_id: "browser",
    deviceType: "2",
    deviceIdentifier: "chrome-ext-followup-1",
    deviceName: "Chrome",
  });
  const tokenRes = await apiFetch("/identity/connect/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: form.toString(),
  });
  expect(tokenRes.status).toBe(200);
  const tokenJson = (await tokenRes.json()) as { access_token: string };
  return tokenJson.access_token;
}

async function registerAndLogin(
  email = "followup-owner@openvault.test",
  masterPassword = "Master-Password!2026",
  extraBody: Record<string, unknown> = {},
) {
  const { regRes, masterPasswordHash, userKey } = await registerUser(email, masterPassword, extraBody);
  expect(regRes.status).toBe(200);
  const accessToken = await login(email, masterPasswordHash);
  return { email, masterPasswordHash, accessToken, userKey };
}

async function setupSafe(
  accessToken: string,
  pin = "135790",
  withVerifier = true,
  credentialType?: "pin" | "passphrase",
) {
  const authHeaders = {
    Authorization: `Bearer ${accessToken}`,
    "Content-Type": "application/json",
  };
  const safeKey = generateSafeKey();
  const recovery = generateRecoveryKey();
  const pinKdf = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
  const pinWrapped = await protectSafeKeyWithPin(safeKey, pin, pinKdf);
  const recWrapped = await protectSafeKeyWithRecoveryKey(safeKey, recovery.formatted);

  let pinVerifierHash: string | undefined;
  let verifier: string | undefined;
  if (withVerifier) {
    verifier = await deriveSafePinVerifier(pin, pinWrapped.saltB64, pinWrapped.kdfConfig);
    pinVerifierHash = await sha256HexBytes(utf8ToBytes(verifier));
  }

  const setupRes = await apiFetch("/api/openvault/safe/setup", {
    method: "POST",
    headers: authHeaders,
    body: JSON.stringify({
      kdfType: pinWrapped.kdfConfig.kdf,
      kdfIterations: pinWrapped.kdfConfig.kdfIterations,
      passcodeSalt: pinWrapped.saltB64,
      passcodeEncryptedSafeKey: pinWrapped.encryptedSafeKey,
      ...(pinVerifierHash ? { pinVerifierHash } : {}),
      ...(credentialType ? { credentialType } : {}),
      recoverySalt: recWrapped.saltB64,
      recoveryKdfIterations: recWrapped.iterations,
      recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
      autoLockMinutes: 3,
    }),
  });
  expect(setupRes.status).toBe(201);
  return { safeKey, pinWrapped, recWrapped, verifier, pinVerifierHash, authHeaders };
}

describe("OpenVault Backend — follow-up: PIN verifier, races, client-encrypted backups, random KDF salt", () => {
  beforeEach(async () => {
    await reset();
    await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  });

  it("H-BE-4 verifier: server decides success/fail; wrapped key withheld from GET config until a correct verifier", async () => {
    const { accessToken } = await registerAndLogin();
    const { safeKey, pinWrapped, verifier } = await setupSafe(accessToken, "135790", true);
    const authHeaders = {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    };

    // GET /config withholds the wrapped key for verifier-enabled configs.
    const cfg = (await (
      await apiFetch("/api/openvault/safe/config", { headers: authHeaders })
    ).json()) as {
      pinVerifierEnabled: boolean;
      passcodeEncryptedSafeKey: string | null;
      passcodeSalt: string | null;
    };
    expect(cfg.pinVerifierEnabled).toBe(true);
    expect(cfg.passcodeEncryptedSafeKey).toBeNull();
    expect(cfg.passcodeSalt).toBe(pinWrapped.saltB64);

    // Legacy client-reported success is rejected for verifier configs.
    const legacyRes = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ success: true }),
    });
    expect(legacyRes.status).toBe(400);
    expect(((await legacyRes.json()) as { error: string }).error).toBe("verifier_required");

    // Both/neither is a validation error.
    const bothRes = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ success: false, verifier }),
    });
    expect(bothRes.status).toBe(400);

    // 4 wrong verifiers count up without a lockout...
    const wrongVerifier = await deriveSafePinVerifier(
      "135791",
      pinWrapped.saltB64,
      pinWrapped.kdfConfig,
    );
    for (let i = 1; i <= 4; i++) {
      const res = await apiFetch("/api/openvault/safe/unlock-attempt", {
        method: "POST",
        headers: authHeaders,
        body: JSON.stringify({ verifier: wrongVerifier }),
      });
      expect(res.status).toBe(200);
      const body = (await res.json()) as { ok: boolean; failedAttempts: number; lockedUntilMs: number | null };
      expect(body.ok).toBe(false);
      expect(body.failedAttempts).toBe(i);
      expect(body.lockedUntilMs).toBeNull();
    }
    // ...the 5th triggers the 15-minute cooldown, and attempts during
    // the cooldown are rejected 429 even with the CORRECT verifier.
    const fifth = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ verifier: wrongVerifier }),
    });
    expect(fifth.status).toBe(200);
    expect(((await fifth.json()) as { failedAttempts: number }).failedAttempts).toBe(5);
    const blocked = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ verifier }),
    });
    expect(blocked.status).toBe(429);

    // After the cooldown expires, the correct verifier succeeds AND
    // returns the wrapped key — the only way to obtain it now.
    await env.DB.prepare("UPDATE personal_safe_configs SET locked_until = ?")
      .bind(Date.now() - 1000)
      .run();
    const okRes = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ verifier }),
    });
    expect(okRes.status).toBe(200);
    const okBody = (await okRes.json()) as {
      ok: boolean;
      failedAttempts: number;
      passcodeEncryptedSafeKey: string;
      passcodeSalt: string;
    };
    expect(okBody.ok).toBe(true);
    expect(okBody.failedAttempts).toBe(0);
    expect(okBody.passcodeEncryptedSafeKey).toBe(pinWrapped.encryptedSafeKey);
    const recovered = await unprotectSafeKeyWithPin(
      okBody.passcodeEncryptedSafeKey,
      "135790",
      okBody.passcodeSalt,
      pinWrapped.kdfConfig,
    );
    expect(Buffer.from(recovered.raw).toString("hex")).toBe(
      Buffer.from(safeKey.raw).toString("hex"),
    );
  });

  it("H-BE-4 legacy: configs without a verifier keep the old client-reported flow", async () => {
    const { accessToken } = await registerAndLogin();
    await setupSafe(accessToken, "246810", false);
    const authHeaders = {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    };

    const cfg = (await (
      await apiFetch("/api/openvault/safe/config", { headers: authHeaders })
    ).json()) as { pinVerifierEnabled: boolean; passcodeEncryptedSafeKey: string | null };
    expect(cfg.pinVerifierEnabled).toBe(false);
    expect(cfg.passcodeEncryptedSafeKey).not.toBeNull();

    // A verifier is meaningless without a stored verifier hash.
    const verifier = await deriveSafePinVerifier("246810", "AAAAAAAAAAAAAAAAAAAAAA==", {
      kdf: KdfType.PBKDF2_SHA256,
      kdfIterations: 600_000,
    });
    const vRes = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ verifier }),
    });
    expect(vRes.status).toBe(400);
    expect(((await vRes.json()) as { error: string }).error).toBe("verifier_not_configured");

    // Legacy counting + reset still work.
    for (let i = 1; i <= 2; i++) {
      const res = await apiFetch("/api/openvault/safe/unlock-attempt", {
        method: "POST",
        headers: authHeaders,
        body: JSON.stringify({ success: false }),
      });
      expect((((await res.json()) as { failedAttempts: number }).failedAttempts)).toBe(i);
    }
    const okRes = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ success: true }),
    });
    expect((((await okRes.json()) as { failedAttempts: number }).failedAttempts)).toBe(0);
  });

  it("credential type: setup roundtrip, legacy null, verifier backfill once, old-client change clears", async () => {
    const { accessToken, masterPasswordHash } = await registerAndLogin(
      "cred-type@openvault.test",
    );
    const authHeaders = {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    };
    const getType = async () =>
      ((await (await apiFetch("/api/openvault/safe/config", { headers: authHeaders })).json()) as {
        credentialType: string | null;
      }).credentialType;

    // Legacy setup (old client, no type) -> unknown (null), never guessed.
    const { safeKey, pinWrapped, verifier } = await setupSafe(accessToken);
    expect(await getType()).toBeNull();

    // Wrong verifier must not backfill.
    const wrongVerifier = await deriveSafePinVerifier(
      "135791",
      pinWrapped.saltB64,
      pinWrapped.kdfConfig,
    );
    const wrong = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ verifier: wrongVerifier, credentialType: "pin" }),
    });
    expect(((await wrong.json()) as { ok: boolean }).ok).toBe(false);
    expect(await getType()).toBeNull();

    // Proved unlock backfills the kind that actually worked.
    const ok = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ verifier, credentialType: "pin" }),
    });
    const okBody = (await ok.json()) as { ok: boolean; credentialType: string | null };
    expect(okBody.ok).toBe(true);
    expect(okBody.credentialType).toBe("pin");
    expect(await getType()).toBe("pin");

    // A later conflicting claim never overwrites a known type.
    await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ verifier, credentialType: "passphrase" }),
    });
    expect(await getType()).toBe("pin");

    // Invalid type is rejected.
    const invalid = await apiFetch("/api/openvault/safe/unlock-attempt", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ verifier, credentialType: "master" }),
    });
    expect(invalid.status).toBe(400);

    // Passcode change with explicit type (Android passphrase) syncs it.
    const { protectSafeKeyWithPassphrase } = await import("@openvault/crypto-core");
    const passWrapped = await protectSafeKeyWithPassphrase(
      safeKey,
      "vault-passphrase-2026",
      pinWrapped.kdfConfig,
    );
    const passVerifier = await deriveSafePinVerifier(
      "vault-passphrase-2026",
      passWrapped.saltB64,
      passWrapped.kdfConfig,
      "passphrase",
    );
    const change = await apiFetch("/api/openvault/safe/passcode", {
      method: "PUT",
      headers: authHeaders,
      body: JSON.stringify({
        mode: "change",
        masterPasswordHash,
        kdfType: passWrapped.kdfConfig.kdf,
        kdfIterations: passWrapped.kdfConfig.kdfIterations,
        passcodeSalt: passWrapped.saltB64,
        passcodeEncryptedSafeKey: passWrapped.encryptedSafeKey,
        credentialType: "passphrase",
        pinVerifierHash: await sha256HexBytes(utf8ToBytes(passVerifier)),
      }),
    });
    expect(change.status).toBe(200);
    expect(await getType()).toBe("passphrase");

    // Old client change without a type clears it to unknown instead
    // of leaving a stale label on the new wrapper.
    const pin2 = await protectSafeKeyWithPin(safeKey, "246810", pinWrapped.kdfConfig);
    const pin2Verifier = await deriveSafePinVerifier(
      "246810",
      pin2.saltB64,
      pin2.kdfConfig,
    );
    const oldChange = await apiFetch("/api/openvault/safe/passcode", {
      method: "PUT",
      headers: authHeaders,
      body: JSON.stringify({
        mode: "change",
        masterPasswordHash,
        kdfType: pin2.kdfConfig.kdf,
        kdfIterations: pin2.kdfConfig.kdfIterations,
        passcodeSalt: pin2.saltB64,
        passcodeEncryptedSafeKey: pin2.encryptedSafeKey,
        pinVerifierHash: await sha256HexBytes(utf8ToBytes(pin2Verifier)),
      }),
    });
    expect(oldChange.status).toBe(200);
    expect(await getType()).toBeNull();
  });

  it("credential type: PIN setup stores pin for other platforms", async () => {
    const { accessToken } = await registerAndLogin("cred-pin@openvault.test");
    await setupSafe(accessToken, "135790", true, "pin");
    const cfg = (await (
      await apiFetch("/api/openvault/safe/config", {
        headers: { Authorization: `Bearer ${accessToken}` },
      })
    ).json()) as { credentialType: string | null };
    expect(cfg.credentialType).toBe("pin");
  });

  it("M-BE-8 MAX_USERS: two concurrent registrations with MAX_USERS=1 yield exactly one account", async () => {
    const a = await deriveLoginMaterial("race-a@openvault.test", "Master-Password!2026");
    const b = await deriveLoginMaterial("race-b@openvault.test", "Master-Password!2026");
    const registerBody = (email: string, mat: typeof a) => ({
      method: "POST" as const,
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email,
        name: "Racer",
        masterPasswordHash: mat.masterPasswordHash,
        userSymmetricKey: mat.protectedKey,
        kdf: KDF_CONFIG.kdf,
        kdfIterations: KDF_CONFIG.kdfIterations,
      }),
    });
    const [resA, resB] = await Promise.all([
      apiFetch("/identity/accounts/register/finish", registerBody("race-a@openvault.test", a)),
      apiFetch("/identity/accounts/register/finish", registerBody("race-b@openvault.test", b)),
    ]);
    const statuses = [resA.status, resB.status].sort();
    expect(statuses).toEqual([200, 403]);
    const countRow = await env.DB.prepare("SELECT COUNT(*) as cnt FROM users").first<{
      cnt: number;
    }>();
    expect(countRow?.cnt).toBe(1);

    // A duplicate email is still a generic 409, not a 500.
    const dup = await apiFetch(
      "/identity/accounts/register/finish",
      registerBody(
        resA.status === 200 ? "race-a@openvault.test" : "race-b@openvault.test",
        resA.status === 200 ? a : b,
      ),
    );
    expect([403, 409]).toContain(dup.status);
  });

  it("M-BE-8 cipher quota: concurrent conditional inserts under a cap of 1 insert exactly one row", async () => {
    const { accessToken } = await registerAndLogin();
    const profile = (await (
      await apiFetch("/api/accounts/profile", {
        headers: { Authorization: `Bearer ${accessToken}` },
      })
    ).json()) as { id: string };
    const userId = profile.id;
    const nowIso = new Date().toISOString();
    const rows = (n: number) =>
      Array.from({ length: n }, (_, i) => ({
        id: crypto.randomUUID(),
        folderId: null,
        type: 2,
        dataJson: JSON.stringify({ name: `2.cipher-${i}` }),
        favorite: 0,
        reprompt: 0,
        nowIso,
      }));
    const [first, second] = await Promise.all([
      insertCiphersBatchIfUnderQuota(env.DB, userId, rows(2), 1),
      insertCiphersBatchIfUnderQuota(env.DB, userId, rows(2), 1),
    ]);
    expect(first + second).toBe(1);
    const countRow = await env.DB.prepare("SELECT COUNT(*) as cnt FROM ciphers WHERE user_id = ?")
      .bind(userId)
      .first<{ cnt: number }>();
    expect(countRow?.cnt).toBe(1);

    // A sequential insert past the cap inserts nothing.
    expect(await insertCiphersBatchIfUnderQuota(env.DB, userId, rows(1), 1)).toBe(0);
    // And a fresh cap of 3 accepts exactly 3 of 5 rows.
    expect(await insertCiphersBatchIfUnderQuota(env.DB, userId, rows(5), 3)).toBe(2);
  });

  it("M-BE-8 Safe quota: conditional finalise refuses an over-quota blob and accepts an in-quota one", async () => {
    const { accessToken } = await registerAndLogin();
    const { recWrapped, authHeaders } = await setupSafe(accessToken, "112233", false);
    const createRes = await apiFetch("/api/openvault/safe/items", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ category: "other", encryptedMetadata: recWrapped.encryptedSafeKey }),
    });
    expect(createRes.status).toBe(201);
    const { id: itemId } = (await createRes.json()) as { id: string };
    const profile = (await (
      await apiFetch("/api/accounts/profile", {
        headers: { Authorization: `Bearer ${accessToken}` },
      })
    ).json()) as { id: string };
    const nowIso = new Date().toISOString();

    expect(
      await tryFinalizeSafeUpload(env.DB, {
        itemId,
        userId: profile.id,
        kind: "blob",
        newSizeBytes: 100,
        sha256: "00".repeat(32),
        maxBytes: 50,
        nowIso,
      }),
    ).toBe(false);
    const stillPending = await env.DB.prepare(
      "SELECT status FROM personal_safe_items WHERE id = ?",
    )
      .bind(itemId)
      .first<{ status: string }>();
    expect(stillPending?.status).toBe("pending");

    expect(
      await tryFinalizeSafeUpload(env.DB, {
        itemId,
        userId: profile.id,
        kind: "blob",
        newSizeBytes: 100,
        sha256: "00".repeat(32),
        maxBytes: 1000,
        nowIso,
      }),
    ).toBe(true);
    const ready = await env.DB.prepare(
      "SELECT status, blob_size_bytes FROM personal_safe_items WHERE id = ?",
    )
      .bind(itemId)
      .first<{ status: string; blob_size_bytes: number }>();
    expect(ready?.status).toBe("ready");
    expect(ready?.blob_size_bytes).toBe(100);
  });

  it("H-BE-2 client-encrypted backup: upload opaque envelope, list it, download only with master-password re-auth", async () => {
    const { masterPasswordHash, accessToken, userKey } = await registerAndLogin();
    const authHeaders = {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    };
    const profile = (await (
      await apiFetch("/api/accounts/profile", { headers: { Authorization: `Bearer ${accessToken}` } })
    ).json()) as { id: string };

    // Legacy manual backup now labels itself honestly.
    const legacyRes = await apiFetch("/api/openvault/backup", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({}),
    });
    expect(legacyRes.status).toBe(200);
    const legacyBody = (await legacyRes.json()) as { encryption: string; warning: string };
    expect(legacyBody.encryption).toBe("legacy-server-snapshot");
    expect(legacyBody.warning).toMatch(/NOT additionally encrypted/);

    // Client-encrypted upload.
    const backupKey = generateBackupKey();
    const fingerprint = await backupKeyFingerprintHex(backupKey);
    const payload = utf8ToBytes(JSON.stringify({ schemaVersion: 2, userId: profile.id }));
    const envelope = await encryptBackupPayload(payload, backupKey, profile.id);

    const badFp = await apiFetch("/api/openvault/backups/upload", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/octet-stream",
        "X-Backup-Key-Fingerprint": "not-a-fingerprint",
      },
      body: envelope,
    });
    expect(badFp.status).toBe(400);

    const uploadRes = await apiFetch("/api/openvault/backups/upload", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/octet-stream",
        "X-Backup-Key-Fingerprint": fingerprint,
      },
      body: envelope,
    });
    expect(uploadRes.status).toBe(201);
    const uploaded = (await uploadRes.json()) as {
      key: string;
      mode: string;
      keyFingerprint: string;
    };
    expect(uploaded.mode).toBe("client-encrypted");
    expect(uploaded.keyFingerprint).toBe(fingerprint);
    expect(uploaded.key).toContain(`backups/${profile.id}/client-encrypted/`);

    const list = (await (
      await apiFetch("/api/openvault/backups", { headers: { Authorization: `Bearer ${accessToken}` } })
    ).json()) as {
      backups: { key: string; mode?: string; keyFingerprint?: string }[];
    };
    const listed = list.backups.find((b) => b.key === uploaded.key);
    expect(listed?.mode).toBe("client-encrypted");
    expect(listed?.keyFingerprint).toBe(fingerprint);
    // The legacy snapshot is listed too, labelled as such.
    expect(list.backups.some((b) => b.mode === "legacy-server-snapshot")).toBe(true);

    // Download: wrong password -> 400, foreign key -> 404, right password -> exact bytes.
    const wrongDl = await apiFetch("/api/openvault/backup/download", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        key: uploaded.key,
        masterPasswordHash: "wrong-master-password-hash-padding-12345",
      }),
    });
    expect(wrongDl.status).toBe(400);

    const foreignDl = await apiFetch("/api/openvault/backup/download", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        key: "backups/someone-else/client-encrypted/2026-11-29/openvault-x.ovbk",
        masterPasswordHash,
      }),
    });
    expect(foreignDl.status).toBe(404);

    const dl = await apiFetch("/api/openvault/backup/download", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ key: uploaded.key, masterPasswordHash }),
    });
    expect(dl.status).toBe(200);
    const downloaded = new Uint8Array(await dl.arrayBuffer());
    expect(Buffer.from(downloaded).toString("hex")).toBe(Buffer.from(envelope).toString("hex"));
    expect(bytesToUtf8(await decryptBackupPayload(downloaded, backupKey, profile.id))).toBe(
      bytesToUtf8(payload),
    );

    // Unified OVBK:v1 flow (extension/Android vault-derived key) uploads, lists, downloads, and decrypts.
    const unifiedPayload = JSON.stringify({
      format: "openvault-encrypted-export",
      version: 1,
      email: "backup@openvault.test",
      folders: [],
      ciphers: [],
    });
    const unified = await encryptUnifiedBackup(unifiedPayload, userKey, profile.id);
    const unifiedUp = await apiFetch("/api/openvault/backups/upload", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/octet-stream",
        "X-Backup-Key-Fingerprint": unified.fingerprintHex,
      },
      body: unified.envelope,
    });
    expect(unifiedUp.status).toBe(201);
    const unifiedMeta = (await unifiedUp.json()) as { key: string; keyFingerprint: string };
    expect(unifiedMeta.keyFingerprint).toBe(unified.fingerprintHex);

    const unifiedDl = await apiFetch("/api/openvault/backup/download", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ key: unifiedMeta.key, masterPasswordHash }),
    });
    expect(unifiedDl.status).toBe(200);
    const unifiedBytes = new Uint8Array(await unifiedDl.arrayBuffer());
    const restored = await decryptUnifiedBackup(unifiedBytes, userKey, profile.id);
    expect(restored.format).toBe("ovbk-binary-v1");
    expect(restored.payloadJson).toBe(unifiedPayload);
  });

  it("L-CR-1 random KDF salt: new accounts store it and prelogin returns it", async () => {
    const kdfSalt = generateKdfSaltB64();
    const email = "random-salt@openvault.test";
    const { regRes } = await registerUser(email, "Master-Password!2026", { kdfSalt });
    expect(regRes.status).toBe(200);

    const pre = (await (
      await apiFetch("/identity/accounts/prelogin", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email }),
      })
    ).json()) as { kdfSalt: string | null };
    expect(pre.kdfSalt).toBe(kdfSalt);

    // Login still works: the client derives with the random salt.
    const { masterPasswordHash } = await deriveLoginMaterial(
      email,
      "Master-Password!2026",
      kdfSalt,
    );
    const token = await login(email, masterPasswordHash);
    expect(token.length).toBeGreaterThan(10);
  });

  it("L-CR-1 legacy: accounts without a random salt report kdfSalt null from prelogin", async () => {
    const email = "legacy-salt@openvault.test";
    const { regRes } = await registerUser(email);
    expect(regRes.status).toBe(200);
    const pre = (await (
      await apiFetch("/identity/accounts/prelogin", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email }),
      })
    ).json()) as { kdfSalt: string | null };
    expect(pre.kdfSalt).toBeNull();

    const unknown = (await (
      await apiFetch("/identity/accounts/prelogin", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: "nobody@openvault.test" }),
      })
    ).json()) as { kdfSalt: string | null };
    expect(unknown.kdfSalt).toBeNull();
  });

  it("L-CR-1 password change can rotate to a fresh random KDF salt", async () => {
    const { email, masterPasswordHash, accessToken, userKey } = await registerAndLogin(
      "rotate-salt@openvault.test",
      "Master-Password!2026",
    );
    const newSalt = generateKdfSaltB64();
    const newPassword = "Master-Password!2027";
    const newMasterKey = await deriveMasterKeyWithRandomSalt(newPassword, newSalt, KDF_CONFIG);
    const newHash = await deriveMasterPasswordHash(newMasterKey, newPassword, 1);
    const newStretched = await stretchMasterKey(newMasterKey);
    const newProtectedKey = await protectSymmetricKey(userKey, newStretched);

    const changeRes = await apiFetch("/api/accounts/password", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        masterPasswordHash,
        newMasterPasswordHash: newHash,
        key: newProtectedKey,
        kdfSalt: newSalt,
      }),
    });
    expect(changeRes.status).toBe(200);

    const pre = (await (
      await apiFetch("/identity/accounts/prelogin", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email }),
      })
    ).json()) as { kdfSalt: string | null };
    expect(pre.kdfSalt).toBe(newSalt);
  });
});
