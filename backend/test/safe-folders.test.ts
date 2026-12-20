import {
  KdfType,
  decryptString,
  deriveMasterKey,
  deriveMasterPasswordHash,
  encryptString,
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

async function registerAndLogin(
  email = "safe-folders@openvault.test",
  masterPassword = "Master-Password!2026",
) {
  const kdfConfig = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
  const masterKey = await deriveMasterKey(masterPassword, email, kdfConfig);
  const masterPasswordHash = await deriveMasterPasswordHash(
    masterKey,
    masterPassword,
    1,
  );
  const stretched = await stretchMasterKey(masterKey);
  const userKey = generateUserSymmetricKey();
  const protectedKey = await protectSymmetricKey(userKey, stretched);

  const regRes = await apiFetch("/identity/accounts/register/finish", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      email,
      name: "Vault+ Folders Owner",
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
    client_id: "browser",
    deviceType: "2",
    deviceIdentifier: "chrome-ext-safe-folders-1",
    deviceName: "Chrome",
  });
  const tokenRes = await apiFetch("/identity/connect/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: form.toString(),
  });
  expect(tokenRes.status).toBe(200);
  const tokenJson = (await tokenRes.json()) as { access_token: string };

  return { email, masterPasswordHash, accessToken: tokenJson.access_token };
}

async function setupSafe(authHeaders: Record<string, string>) {
  const safeKey = generateSafeKey();
  const recovery = generateRecoveryKey();
  const pinKdf = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
  const pinWrapped = await protectSafeKeyWithPin(safeKey, "135790", pinKdf);
  const recWrapped = await protectSafeKeyWithRecoveryKey(
    safeKey,
    recovery.formatted,
  );
  const setupRes = await apiFetch("/api/openvault/safe/setup", {
    method: "POST",
    headers: authHeaders,
    body: JSON.stringify({
      kdfType: pinWrapped.kdfConfig.kdf,
      kdfIterations: pinWrapped.kdfConfig.kdfIterations,
      passcodeSalt: pinWrapped.saltB64,
      passcodeEncryptedSafeKey: pinWrapped.encryptedSafeKey,
      recoverySalt: recWrapped.saltB64,
      recoveryKdfIterations: recWrapped.iterations,
      recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
      autoLockMinutes: 3,
    }),
  });
  expect(setupRes.status).toBe(201);
  return safeKey;
}

describe("OpenVault Backend — Vault+ encrypted folders", () => {
  beforeEach(async () => {
    await reset();
    await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  });

  it("persists empty folders encrypted, with idempotent create, rename and delete", async () => {
    const { accessToken, masterPasswordHash } = await registerAndLogin();
    const authHeaders = {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    };

    // Unauthenticated folder endpoints reject.
    for (const [method, path] of [
      ["GET", "/api/openvault/safe/folders"],
      ["POST", "/api/openvault/safe/folders"],
      ["PUT", `/api/openvault/safe/folders/${crypto.randomUUID()}`],
      ["DELETE", `/api/openvault/safe/folders/${crypto.randomUUID()}`],
      ["GET", "/api/openvault/safe/labels"],
      ["POST", "/api/openvault/safe/labels"],
      ["GET", "/api/openvault/safe/preferences"],
      ["PUT", "/api/openvault/safe/preferences"],
    ] as const) {
      const res = await apiFetch(path, { method });
      expect(res.status).toBe(401);
    }

    const safeKey = await setupSafe(authHeaders);
    const folderMeta = (name: string) =>
      encryptString(JSON.stringify({ v: 1, name }), safeKey);

    // Plaintext folder names are rejected: metadata must be a CipherString.
    const plainRes = await apiFetch("/api/openvault/safe/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ encryptedMetadata: "Legal & Tax" }),
    });
    expect(plainRes.status).toBe(400);

    // Create an empty folder (no documents anywhere).
    const folderId = crypto.randomUUID();
    const createRes = await apiFetch("/api/openvault/safe/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        id: folderId,
        encryptedMetadata: await folderMeta("Legal & Tax"),
      }),
    });
    expect(createRes.status).toBe(201);
    const created = (await createRes.json()) as {
      id: string;
      encryptedMetadata: string;
    };
    expect(created.id).toBe(folderId);
    expect(created.encryptedMetadata).not.toContain("Legal");
    expect(
      JSON.parse(await decryptString(created.encryptedMetadata, safeKey)),
    ).toEqual({ v: 1, name: "Legal & Tax" });

    // Idempotent retry with the same client id: no duplicate.
    const retryRes = await apiFetch("/api/openvault/safe/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        id: folderId,
        encryptedMetadata: await folderMeta("Legal & Tax"),
      }),
    });
    expect(retryRes.status).toBe(200);

    const listRes = await apiFetch("/api/openvault/safe/folders", {
      headers: authHeaders,
    });
    expect(listRes.status).toBe(200);
    const listText = await listRes.text();
    expect(listText).not.toContain("Legal");
    const list = JSON.parse(listText) as {
      folders: Array<{ id: string; encryptedMetadata: string }>;
    };
    expect(list.folders).toHaveLength(1);
    expect(list.folders[0]!.id).toBe(folderId);

    // The stored row holds only the CipherString.
    const row = await env.DB.prepare(
      "SELECT encrypted_metadata FROM personal_safe_folders WHERE id = ?",
    )
      .bind(folderId)
      .first<{ encrypted_metadata: string }>();
    expect(row?.encrypted_metadata).toMatch(/^2\./);
    expect(row?.encrypted_metadata).not.toContain("Legal");

    // Rename (still empty).
    const renameRes = await apiFetch(
      `/api/openvault/safe/folders/${folderId}`,
      {
        method: "PUT",
        headers: authHeaders,
        body: JSON.stringify({
          encryptedMetadata: await folderMeta("Identity Scans"),
        }),
      },
    );
    expect(renameRes.status).toBe(200);
    const renamed = (await renameRes.json()) as {
      encryptedMetadata: string;
    };
    expect(
      JSON.parse(await decryptString(renamed.encryptedMetadata, safeKey)),
    ).toEqual({ v: 1, name: "Identity Scans" });

    // Delete the empty folder; a second delete is a 404.
    const deleteRes = await apiFetch(
      `/api/openvault/safe/folders/${folderId}`,
      { method: "DELETE", headers: authHeaders },
    );
    expect(deleteRes.status).toBe(204);
    const deleteAgainRes = await apiFetch(
      `/api/openvault/safe/folders/${folderId}`,
      { method: "DELETE", headers: authHeaders },
    );
    expect(deleteAgainRes.status).toBe(404);
    const emptyList = (await (
      await apiFetch("/api/openvault/safe/folders", { headers: authHeaders })
    ).json()) as { folders: unknown[] };
    expect(emptyList.folders).toHaveLength(0);

    // Labels: same encrypted-entity model; plaintext rejected,
    // empty label persists, rename/delete work.
    const labelMeta = (name: string, color: number) =>
      encryptString(JSON.stringify({ v: 1, name, color }), safeKey);
    const plainLabelRes = await apiFetch("/api/openvault/safe/labels", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ encryptedMetadata: "Quan trọng" }),
    });
    expect(plainLabelRes.status).toBe(400);
    const labelId = crypto.randomUUID();
    const labelRes = await apiFetch("/api/openvault/safe/labels", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        id: labelId,
        encryptedMetadata: await labelMeta("Quan trọng", 0xffe11d48),
      }),
    });
    expect(labelRes.status).toBe(201);
    const labelListText = await (
      await apiFetch("/api/openvault/safe/labels", { headers: authHeaders })
    ).text();
    expect(labelListText).not.toContain("Quan");
    const labelList = JSON.parse(labelListText) as {
      labels: Array<{ id: string; encryptedMetadata: string }>;
    };
    expect(labelList.labels).toHaveLength(1);
    expect(
      JSON.parse(
        await decryptString(labelList.labels[0]!.encryptedMetadata, safeKey),
      ),
    ).toEqual({ v: 1, name: "Quan trọng", color: 0xffe11d48 });
    const labelRenameRes = await apiFetch(
      `/api/openvault/safe/labels/${labelId}`,
      {
        method: "PUT",
        headers: authHeaders,
        body: JSON.stringify({
          encryptedMetadata: await labelMeta("Ưu tiên", 0xff2563eb),
        }),
      },
    );
    expect(labelRenameRes.status).toBe(200);

    // Filter preferences: one encrypted blob, upserted.
    const prefs0 = (await (
      await apiFetch("/api/openvault/safe/preferences", {
        headers: authHeaders,
      })
    ).json()) as { preferences: unknown };
    expect(prefs0.preferences).toBeNull();
    const prefsMeta = await encryptString(
      JSON.stringify({
        v: 1,
        order: ["all", "favorites"],
        hidden: ["finance"],
        pinnedLabels: ["Ưu tiên"],
        pinnedFolders: [],
      }),
      safeKey,
    );
    const prefsPut = await apiFetch("/api/openvault/safe/preferences", {
      method: "PUT",
      headers: authHeaders,
      body: JSON.stringify({ encryptedMetadata: prefsMeta }),
    });
    expect(prefsPut.status).toBe(200);
    const prefsText = await (
      await apiFetch("/api/openvault/safe/preferences", {
        headers: authHeaders,
      })
    ).text();
    expect(prefsText).not.toContain("Ưu tiên");
    const prefs = JSON.parse(prefsText) as {
      preferences: { encryptedMetadata: string };
    };
    expect(
      JSON.parse(
        await decryptString(prefs.preferences.encryptedMetadata, safeKey),
      ).pinnedLabels,
    ).toEqual(["Ưu tiên"]);

    // Vault+ reset removes folders together with items and config.
    const resetFolderId = crypto.randomUUID();
    const recreateRes = await apiFetch("/api/openvault/safe/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        id: resetFolderId,
        encryptedMetadata: await folderMeta("To Wipe"),
      }),
    });
    expect(recreateRes.status).toBe(201);
    const resetRes = await apiFetch("/api/openvault/safe/reset", {
      method: "DELETE",
      headers: authHeaders,
      body: JSON.stringify({ masterPasswordHash }),
    });
    expect(resetRes.status).toBe(200);
    const afterReset = (await (
      await apiFetch("/api/openvault/safe/folders", { headers: authHeaders })
    ).json()) as { folders: unknown[] };
    expect(afterReset.folders).toHaveLength(0);
    const labelsAfterReset = (await (
      await apiFetch("/api/openvault/safe/labels", { headers: authHeaders })
    ).json()) as { labels: unknown[] };
    expect(labelsAfterReset.labels).toHaveLength(0);
    const prefsAfterReset = (await (
      await apiFetch("/api/openvault/safe/preferences", {
        headers: authHeaders,
      })
    ).json()) as { preferences: unknown };
    expect(prefsAfterReset.preferences).toBeNull();
  });

  it("rejects folder creation before Vault+ setup and isolates other users' folders", async () => {
    const { accessToken } = await registerAndLogin();
    const authHeaders = {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    };
    const safeKey = generateSafeKey();
    const encMeta = await encryptString(
      JSON.stringify({ v: 1, name: "Early" }),
      safeKey,
    );

    // No safe config yet: create is refused, list is empty.
    const earlyRes = await apiFetch("/api/openvault/safe/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ encryptedMetadata: encMeta }),
    });
    expect(earlyRes.status).toBe(400);
    const earlyList = (await (
      await apiFetch("/api/openvault/safe/folders", { headers: authHeaders })
    ).json()) as { folders: unknown[] };
    expect(earlyList.folders).toHaveLength(0);

    await setupSafe(authHeaders);

    // Another user's folder (inserted directly: MAX_USERS=1 blocks a
    // second registration through the API).
    const otherUserId = crypto.randomUUID();
    const otherFolderId = crypto.randomUUID();
    const now = new Date().toISOString();
    await env.DB.batch([
      env.DB.prepare(
        `INSERT INTO users (id, email, master_password_hash, password_salt,
           symmetric_key, security_stamp, revision_date, created_at, updated_at)
         VALUES (?, ?, 'x', 'x', 'x', 'x', ?, ?, ?)`,
      ).bind(otherUserId, "other@openvault.test", now, now, now),
      env.DB.prepare(
        `INSERT INTO personal_safe_folders
           (id, user_id, encrypted_metadata, revision_date, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?)`,
      ).bind(otherFolderId, otherUserId, encMeta, now, now, now),
    ]);

    // Not listed, not renamable, not deletable, id not claimable.
    const list = (await (
      await apiFetch("/api/openvault/safe/folders", { headers: authHeaders })
    ).json()) as { folders: unknown[] };
    expect(list.folders).toHaveLength(0);

    const putRes = await apiFetch(
      `/api/openvault/safe/folders/${otherFolderId}`,
      {
        method: "PUT",
        headers: authHeaders,
        body: JSON.stringify({ encryptedMetadata: encMeta }),
      },
    );
    expect(putRes.status).toBe(404);

    const delRes = await apiFetch(
      `/api/openvault/safe/folders/${otherFolderId}`,
      { method: "DELETE", headers: authHeaders },
    );
    expect(delRes.status).toBe(404);

    const claimRes = await apiFetch("/api/openvault/safe/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ id: otherFolderId, encryptedMetadata: encMeta }),
    });
    expect(claimRes.status).toBe(409);

    const stillThere = await env.DB.prepare(
      "SELECT id FROM personal_safe_folders WHERE id = ? AND user_id = ?",
    )
      .bind(otherFolderId, otherUserId)
      .first();
    expect(stillThere).not.toBeNull();
  });
});
