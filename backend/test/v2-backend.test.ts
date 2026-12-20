import {
  CipherType,
  EncryptionType,
  KdfType,
  bytesToBase64,
  deriveMasterKey,
  deriveMasterPasswordHash,
  encryptCipher,
  encryptFolder,
  encryptStringWithAad,
  generateUserSymmetricKey,
  protectSymmetricKey,
  randomBytes,
  stretchMasterKey,
  unprotectSymmetricKey,
} from "@openvault/crypto-core";
import {
  applyD1Migrations,
  createExecutionContext,
  createScheduledController,
  reset,
  waitOnExecutionContext,
} from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index.js";
import {
  buildSecurityIndexSnapshot,
  syncSecurityDirectoriesToR2,
} from "../src/services/directories.js";

async function apiFetch(path: string, init?: RequestInit): Promise<Response> {
  if (!exports.default) {
    throw new Error("Default worker export unavailable");
  }
  return exports.default.fetch(`https://vault.openvault.test${path}`, init);
}

async function registerAndLogin(
  email = "v2owner@openvault.test",
  masterPassword = "Master-Password!2026",
  deviceId = "device-1",
  deviceName = "Pixel 9 Pro",
) {
  const kdfConfig = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
  const masterKey = await deriveMasterKey(masterPassword, email, kdfConfig);
  const masterPasswordHash = await deriveMasterPasswordHash(masterKey, masterPassword, 1);
  const stretched = await stretchMasterKey(masterKey);
  const userKey = generateUserSymmetricKey();
  const protectedKey = await protectSymmetricKey(userKey, stretched);

  const regRes = await apiFetch("/identity/accounts/register/finish", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      email,
      name: "OpenVault V2 Owner",
      masterPasswordHash,
      userSymmetricKey: protectedKey,
      kdf: kdfConfig.kdf,
      kdfIterations: kdfConfig.kdfIterations,
    }),
  });
  expect(regRes.status).toBe(200);

  const form = new URLSearchParams({
    grant_type: "password",
    username: email,
    password: masterPasswordHash,
    scope: "api offline_access",
    client_id: "mobile",
    deviceType: "1",
    deviceIdentifier: deviceId,
    deviceName,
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
    Key: string;
  };

  const recoveredUserKey = await unprotectSymmetricKey(tokenJson.Key, stretched);

  return {
    email,
    masterPassword,
    masterPasswordHash,
    userKey: recoveredUserKey,
    accessToken: tokenJson.access_token,
    refreshToken: tokenJson.refresh_token,
  };
}

describe("OpenVault Backend v2 — Directories, Delta Sync, 409, Devices, Unified Recovery & Well-Known", () => {
  beforeEach(async () => {
    await reset();
    await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  });

  afterEach(() => {
    vi.restoreAllMocks();
  });

  it("supports Delta Sync (?since=), hard-delete tombstones, and 409 Conflict detection", async () => {
    const auth = await registerAndLogin();
    const headers = {
      Authorization: `Bearer ${auth.accessToken}`,
      "Content-Type": "application/json",
    };

    const folderEnc = await encryptFolder({ name: "Work" }, auth.userKey);
    const folderRes = await apiFetch("/api/folders", {
      method: "POST",
      headers,
      body: JSON.stringify({ name: folderEnc.name }),
    });
    expect(folderRes.status).toBe(200);
    const folder = (await folderRes.json()) as { id: string; revisionDate: string };

    const cipherPayload = await encryptCipher(
      {
        type: CipherType.Login,
        folderId: folder.id,
        name: "GitHub",
        login: { username: "dev@openvault.test", password: "pw1" },
      },
      auth.userKey,
    );
    const createRes = await apiFetch("/api/ciphers", {
      method: "POST",
      headers,
      body: JSON.stringify(cipherPayload),
    });
    expect(createRes.status).toBe(200);
    const createdCipher = (await createRes.json()) as { id: string; revisionDate: string };

    const syncFullRes = await apiFetch("/api/sync", {
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(syncFullRes.status).toBe(200);
    const fullSync = (await syncFullRes.json()) as {
      delta: boolean;
      serverRevisionDate: string;
      ciphers: Array<{ id: string }>;
      folders: Array<{ id: string }>;
    };
    expect(fullSync.delta).toBe(false);
    expect(fullSync.ciphers).toHaveLength(1);
    expect(fullSync.folders).toHaveLength(1);

    const checkpoint = new Date(Date.parse(createdCipher.revisionDate) + 1).toISOString();

    // Wait 5ms so revisionDate strictly advances
    await new Promise((r) => setTimeout(r, 5));

    // Update cipher with matching expectedRevisionDate -> succeeds
    const updatedPayload = await encryptCipher(
      {
        type: CipherType.Login,
        folderId: folder.id,
        name: "GitHub Updated",
        login: { username: "dev@openvault.test", password: "pw2" },
      },
      auth.userKey,
    );
    const updateOk = await apiFetch(`/api/ciphers/${createdCipher.id}`, {
      method: "PUT",
      headers,
      body: JSON.stringify({
        ...updatedPayload,
        expectedRevisionDate: createdCipher.revisionDate,
      }),
    });
    expect(updateOk.status).toBe(200);
    const updatedCipher = (await updateOk.json()) as { id: string; revisionDate: string };

    // Stale expectedRevisionDate -> 409 Conflict with serverCipher
    const staleUpdate = await apiFetch(`/api/ciphers/${createdCipher.id}`, {
      method: "PUT",
      headers,
      body: JSON.stringify({
        ...updatedPayload,
        expectedRevisionDate: createdCipher.revisionDate,
      }),
    });
    expect(staleUpdate.status).toBe(409);
    const conflictBody = (await staleUpdate.json()) as {
      error: string;
      serverRevisionDate: string;
      serverCipher: { id: string };
    };
    expect(conflictBody.error).toBe("sync_conflict");
    expect(conflictBody.serverRevisionDate).toBe(updatedCipher.revisionDate);
    expect(conflictBody.serverCipher.id).toBe(createdCipher.id);

    // Create a second cipher then hard-delete it and delete the folder
    const cipher2Payload = await encryptCipher(
      { type: CipherType.SecureNote, name: "Temp Note", notes: "abc" },
      auth.userKey,
    );
    const c2Res = await apiFetch("/api/ciphers", {
      method: "POST",
      headers,
      body: JSON.stringify(cipher2Payload),
    });
    const c2 = (await c2Res.json()) as { id: string };

    await new Promise((r) => setTimeout(r, 5));
    const delC2 = await apiFetch(`/api/ciphers/${c2.id}`, {
      method: "DELETE",
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(delC2.status).toBe(204);
    const delFolder = await apiFetch(`/api/folders/${folder.id}`, {
      method: "DELETE",
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(delFolder.status).toBe(204);

    // Delta sync since checkpoint
    const deltaRes = await apiFetch(`/api/sync?since=${encodeURIComponent(checkpoint)}`, {
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(deltaRes.status).toBe(200);
    const delta = (await deltaRes.json()) as {
      delta: boolean;
      ciphers: Array<{ id: string }>;
      hardDeletedCipherIds: string[];
      hardDeletedFolderIds: string[];
    };
    expect(delta.delta).toBe(true);
    expect(delta.ciphers.some((c) => c.id === createdCipher.id)).toBe(true);
    expect(delta.hardDeletedCipherIds).toContain(c2.id);
    expect(delta.hardDeletedFolderIds).toContain(folder.id);
  });

  it("accepts Type 7 AAD-bound CipherStrings while rejecting invalid prefixes", async () => {
    const auth = await registerAndLogin();
    const type7Name = await encryptStringWithAad("Type 7 Item", auth.userKey, "cipher:test:name");
    expect(type7Name.startsWith(`${EncryptionType.AesCbc256_HmacSha256_B64_Aad}.`)).toBe(true);

    const res = await apiFetch("/api/ciphers", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${auth.accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        type: CipherType.SecureNote,
        name: type7Name,
        secureNote: { type: 0 },
      }),
    });
    expect(res.status).toBe(200);

    const badRes = await apiFetch("/api/ciphers", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${auth.accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        type: CipherType.SecureNote,
        name: "9.invalid|cipher|string",
      }),
    });
    expect(badRes.status).toBe(400);
  });

  it("builds & serves zero-knowledge security-index with ETag/304 and proxies HIBP k-anonymity safely", async () => {
    const auth = await registerAndLogin();

    const snapshot = buildSecurityIndexSnapshot(
      [
        ["GitHub", { domain: "github.com", tfa: ["totp", "u2f"], documentation: "https://docs.github.com/2fa" }],
      ],
      {
        "Example Bank": { domain: "www.bank.example", tfa: ["sms"] },
      },
      {
        "github.com": { passwordless: "allowed", mfa: "allowed", documentation: "https://docs.github.com/passkeys" },
      },
      "2026-12-13T03:00:00.000Z",
    );
    expect(snapshot.twoFa["github.com"]?.methods).toEqual(["totp", "u2f"]);
    expect(snapshot.twoFa["bank.example"]?.methods).toEqual(["sms"]);
    expect(snapshot.passkeys["github.com"]?.passwordless).toBe("allowed");

    const fetchStub = vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
      if (url.includes("totp.json")) {
        return new Response(
          JSON.stringify([["GitHub", { domain: "github.com", tfa: ["totp"] }]]),
          { status: 200, headers: { "Content-Type": "application/json" } },
        );
      }
      if (url.includes("all.json")) {
        return new Response(JSON.stringify([]), {
          status: 200,
          headers: { "Content-Type": "application/json" },
        });
      }
      if (url.includes("supported.json")) {
        return new Response(
          JSON.stringify({ "github.com": { passwordless: "allowed" } }),
          { status: 200, headers: { "Content-Type": "application/json" } },
        );
      }
      if (url.startsWith("https://api.pwnedpasswords.com/range/")) {
        const hdrs = new Headers(init?.headers);
        expect(hdrs.get("Add-Padding")).toBe("true");
        expect(hdrs.has("Authorization")).toBe(false);
        return new Response("0018A45C4D1DEF81644B54AB7F969B88D65:1\r\n", {
          status: 200,
          headers: { "Content-Type": "text/plain" },
        });
      }
      return new Response("not found", { status: 404 });
    });
    vi.stubGlobal("fetch", fetchStub);

    const synced = await syncSecurityDirectoriesToR2(env, fetchStub as unknown as typeof fetch);
    expect(synced.twoFaCount).toBe(1);
    expect(synced.passkeyCount).toBe(1);

    const idxRes1 = await apiFetch("/api/directories/security-index", {
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(idxRes1.status).toBe(200);
    expect(idxRes1.headers.get("Cache-Control")).toBe("private, max-age=86400");
    const etag = idxRes1.headers.get("ETag");
    expect(etag).toBe(synced.etag);

    const idxRes304 = await apiFetch("/api/directories/security-index", {
      headers: {
        Authorization: `Bearer ${auth.accessToken}`,
        "If-None-Match": etag!,
      },
    });
    expect(idxRes304.status).toBe(304);

    // HIBP Privacy Proxy
    const hibpBad = await apiFetch("/api/watchtower/pwned-range/ZZ12", {
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(hibpBad.status).toBe(400);

    const hibpOk = await apiFetch("/api/watchtower/pwned-range/21bd1", {
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(hibpOk.status).toBe(200);
    expect(await hibpOk.text()).toContain("0018A45C4D1DEF81644B54AB7F969B88D65:1");
  });

  it("lists active device sessions and revokes a selected session", async () => {
    const auth = await registerAndLogin("devices@openvault.test", "Master-Password!2026", "dev-a", "Pixel 9");
    const form2 = new URLSearchParams({
      grant_type: "password",
      username: "devices@openvault.test",
      password: auth.masterPasswordHash,
      scope: "api offline_access",
      deviceType: "2",
      deviceIdentifier: "dev-b",
      deviceName: "Chrome Desktop",
    });
    const login2Res = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: form2.toString(),
    });
    const login2 = (await login2Res.json()) as { refresh_token: string };

    const listRes = await apiFetch("/api/accounts/devices", {
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(listRes.status).toBe(200);
    const listBody = (await listRes.json()) as {
      data: Array<{ sessionId: string; deviceId: string | null; deviceName: string | null }>;
    };
    expect(listBody.data).toHaveLength(2);
    const chromeSession = listBody.data.find((d) => d.deviceId === "dev-b");
    expect(chromeSession).toBeTruthy();

    const revokeRes = await apiFetch(`/api/accounts/devices/${chromeSession!.sessionId}`, {
      method: "DELETE",
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(revokeRes.status).toBe(200);

    // Revoked refresh token must no longer work
    const refreshAfter = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "refresh_token",
        refresh_token: login2.refresh_token,
      }).toString(),
    });
    expect(refreshAfter.status).toBe(400);
  });

  it("configures Unified Emergency Kit and recovers account zero-knowledge without losing UserKey", async () => {
    const auth = await registerAndLogin("recover@openvault.test", "Old-Master-Pass!2026");

    // Simulate client wrapping UserSymmetricKey with Recovery Key OVRK-...
    const recoverySecret = "OVRK-ABCD-EFGH-IJKL-MNOP-QRST-UVWX-YZ12";
    const recoverySalt = bytesToBase64(randomBytes(16));
    const recoveryKdf = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
    const recoveryMasterKey = await deriveMasterKey(recoverySecret, "recovery@openvault.test", recoveryKdf);
    const recoveryStretched = await stretchMasterKey(recoveryMasterKey);
    const recoveryEncryptedKey = await protectSymmetricKey(auth.userKey, recoveryStretched);
    const recoveryVerifier = await deriveMasterPasswordHash(recoveryMasterKey, recoverySecret, 1);

    const setupRes = await apiFetch("/api/accounts/recovery-kit", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${auth.accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        masterPasswordHash: auth.masterPasswordHash,
        recoveryEncryptedKey,
        recoverySalt,
        recoveryKdfIterations: 600_000,
        recoveryVerifier,
      }),
    });
    expect(setupRes.status).toBe(200);

    const statusRes = await apiFetch("/api/accounts/recovery-kit", {
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    const statusJson = (await statusRes.json()) as { configured: boolean; recoverySalt: string };
    expect(statusJson.configured).toBe(true);
    expect(statusJson.recoverySalt).toBe(recoverySalt);

    // Step 1: public KDF params only, no wrapped key leaks
    const paramsRes = await apiFetch("/api/accounts/recover/challenge", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email: auth.email }),
    });
    expect(paramsRes.status).toBe(200);
    const paramsJson = (await paramsRes.json()) as {
      recoverySalt: string;
      recoveryKdfIterations: number;
      recoveryEncryptedKey?: string;
    };
    expect(paramsJson.recoverySalt).toBe(recoverySalt);
    expect(paramsJson.recoveryKdfIterations).toBe(600_000);
    expect(paramsJson.recoveryEncryptedKey).toBeUndefined();

    // Unknown account gets dummy params of the same shape
    const dummyRes = await apiFetch("/api/accounts/recover/challenge", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email: "nobody@openvault.test" }),
    });
    expect(dummyRes.status).toBe(200);
    const dummyJson = (await dummyRes.json()) as { recoverySalt: string };
    expect(dummyJson.recoverySalt.length).toBeGreaterThan(10);
    expect(dummyJson.recoverySalt).not.toBe(recoverySalt);

    // Wrong verifier rejected
    const badChal = await apiFetch("/api/accounts/recover/challenge", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email: auth.email,
        recoveryVerifier: "wrong-verifier-value-that-is-over-32-chars",
      }),
    });
    expect(badChal.status).toBe(400);

    // Valid challenge returns recoveryEncryptedKey
    const chalRes = await apiFetch("/api/accounts/recover/challenge", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email: auth.email, recoveryVerifier }),
    });
    expect(chalRes.status).toBe(200);
    const chalJson = (await chalRes.json()) as { recoveryEncryptedKey: string };
    const unwrappedUserKey = await unprotectSymmetricKey(chalJson.recoveryEncryptedKey, recoveryStretched);
    expect(bytesToBase64(unwrappedUserKey.raw)).toBe(bytesToBase64(auth.userKey.raw));

    // Re-wrap same UserSymmetricKey under new Master Password
    const newPass = "Brand-New-Master!2026";
    const newKdf = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
    const newMasterKey = await deriveMasterKey(newPass, auth.email, newKdf);
    const newMasterHash = await deriveMasterPasswordHash(newMasterKey, newPass, 1);
    const newStretched = await stretchMasterKey(newMasterKey);
    const newProtectedKey = await protectSymmetricKey(unwrappedUserKey, newStretched);

    const recRes = await apiFetch("/api/accounts/recover", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email: auth.email,
        recoveryVerifier,
        newMasterPasswordHash: newMasterHash,
        key: newProtectedKey,
      }),
    });
    expect(recRes.status).toBe(200);

    // Old access token is invalidated by security_stamp rotation
    const oldMe = await apiFetch("/api/accounts/profile", {
      headers: { Authorization: `Bearer ${auth.accessToken}` },
    });
    expect(oldMe.status).toBe(401);

    // Can log in with new master password
    const newLoginRes = await apiFetch("/identity/connect/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "password",
        username: auth.email,
        password: newMasterHash,
      }).toString(),
    });
    expect(newLoginRes.status).toBe(200);
  });

  it("serves /.well-known/assetlinks.json and apple-app-site-association", async () => {
    const alRes = await apiFetch("/.well-known/assetlinks.json");
    expect(alRes.status).toBe(200);
    expect(alRes.headers.get("Content-Type")).toContain("application/json");
    expect(Array.isArray(await alRes.json())).toBe(true);

    const aasaRes = await apiFetch("/.well-known/apple-app-site-association");
    expect(aasaRes.status).toBe(200);
    const aasa = (await aasaRes.json()) as { webcredentials: { apps: string[] }; applinks: { apps: string[] } };
    expect(aasa.webcredentials).toBeDefined();
    expect(aasa.applinks).toBeDefined();
  });

  it("prunes Main Vault Trash >30d (emitting tombstones) and expired tombstones in scheduled maintenance", async () => {
    const auth = await registerAndLogin("cron@openvault.test", "Master-Password!2026");
    const cipherPayload = await encryptCipher(
      { type: CipherType.SecureNote, name: "Old Trashed Note", notes: "bye" },
      auth.userKey,
    );
    const createRes = await apiFetch("/api/ciphers", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${auth.accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(cipherPayload),
    });
    const cipher = (await createRes.json()) as { id: string };

    const oldDeletedAt = new Date(Date.now() - 40 * 24 * 60 * 60 * 1000).toISOString();
    await env.DB.prepare("UPDATE ciphers SET deleted_at = ? WHERE id = ?")
      .bind(oldDeletedAt, cipher.id)
      .run();

    // Stub directory fetches during cron so test stays offline
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => new Response(JSON.stringify({}), { status: 200 })),
    );

    const ctrl = createScheduledController({ cron: "0 3 * * *" });
    const ctx = createExecutionContext();
    worker.scheduled(ctrl, env, ctx);
    await waitOnExecutionContext(ctx);

    const rowAfter = await env.DB.prepare("SELECT id FROM ciphers WHERE id = ?")
      .bind(cipher.id)
      .first();
    expect(rowAfter).toBeNull();

    const tombstoneAfter = await env.DB.prepare(
      "SELECT entity_id FROM deleted_entities WHERE entity_type = 'cipher' AND entity_id = ?",
    )
      .bind(cipher.id)
      .first<{ entity_id: string }>();
    expect(tombstoneAfter?.entity_id).toBe(cipher.id);
  });
});
