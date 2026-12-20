import { applyD1Migrations, reset } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeEach, describe, expect, it } from "vitest";
import { pruneExpiredVaultTrash } from "../src/index.js";
import { pruneExpiredSafeItems } from "../src/routes/safe.js";

/**
 * Idempotent creates, conditional (expected-revision) writes and the
 * 30-day trash boundary. Fixtures are disposable: a fresh registered
 * user per test plus directly-inserted rows for the "other user" and
 * trash-boundary cases (MAX_USERS=1 blocks a second API registration).
 * CipherStrings below are shape-valid fakes — the server only ever
 * stores/compares them, never decrypts.
 */

const META_A = "2.YWFhYQ==|YmJiYg==|Y2NjYw==";
const META_B = "2.ZGRkZA==|ZWVlZQ==|ZmZmZg==";
const META_C = "2.Z2dnZw==|aGhoaA==|aWlpaQ==";
const MASTER_HASH = "test-master-password-hash-0123456789abcdef";

async function apiFetch(path: string, init?: RequestInit): Promise<Response> {
  if (!exports.default) throw new Error("Default worker export unavailable");
  return exports.default.fetch(`https://vault.openvault.test${path}`, init);
}

async function registerAndSetupSafe(email: string) {
  const regRes = await apiFetch("/identity/accounts/register/finish", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      email,
      name: "Idempotency Owner",
      masterPasswordHash: MASTER_HASH,
      userSymmetricKey: META_A,
      kdf: 0,
      kdfIterations: 600_000,
    }),
  });
  expect(regRes.status).toBe(200);

  const form = new URLSearchParams({
    grant_type: "password",
    username: email,
    password: MASTER_HASH,
    scope: "api offline_access",
    client_id: "browser",
    deviceType: "2",
    deviceIdentifier: "idempotency-test-1",
    deviceName: "Chrome",
  });
  const tokenRes = await apiFetch("/identity/connect/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: form.toString(),
  });
  expect(tokenRes.status).toBe(200);
  const { access_token: accessToken } = (await tokenRes.json()) as {
    access_token: string;
  };
  const authHeaders = {
    Authorization: `Bearer ${accessToken}`,
    "Content-Type": "application/json",
  };

  const setupRes = await apiFetch("/api/openvault/safe/setup", {
    method: "POST",
    headers: authHeaders,
    body: JSON.stringify({
      kdfType: 0,
      kdfIterations: 600_000,
      passcodeSalt: "c2FsdHNhbHRzYWx0c2FsdA==",
      passcodeEncryptedSafeKey: META_A,
      recoverySalt: "cmVjb3ZlcnlzYWx0cmVjbw==",
      recoveryKdfIterations: 100_000,
      recoveryEncryptedSafeKey: META_B,
      autoLockMinutes: 3,
    }),
  });
  expect(setupRes.status).toBe(201);

  const userRow = await env.DB.prepare("SELECT id FROM users WHERE email = ?")
    .bind(email)
    .first<{ id: string }>();
  return { accessToken, authHeaders, userId: userRow!.id };
}

async function insertOtherUser(): Promise<string> {
  const otherUserId = crypto.randomUUID();
  const now = new Date().toISOString();
  await env.DB.prepare(
    `INSERT INTO users (id, email, master_password_hash, password_salt,
       symmetric_key, security_stamp, revision_date, created_at, updated_at)
     VALUES (?, 'other-idem@openvault.test', 'x', 'x', 'x', 'x', ?, ?, ?)`,
  )
    .bind(otherUserId, now, now, now)
    .run();
  return otherUserId;
}

function ovsfBytes(marker: number, length = 64): Uint8Array {
  const bytes = new Uint8Array(length).fill(marker);
  bytes.set([0x4f, 0x56, 0x53, 0x46, 0x01, 0x01], 0); // OVSF v1 suite 1
  return bytes;
}

describe("OpenVault Backend — idempotency, conditional revision, trash boundary", () => {
  beforeEach(async () => {
    await reset();
    await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  });

  it("safe item create is idempotent on client id + same payload, plain 409 otherwise", async () => {
    const { authHeaders } = await registerAndSetupSafe("idem-item@openvault.test");
    const itemId = crypto.randomUUID();
    const payload = {
      id: itemId,
      category: "other",
      encryptedMetadata: META_A,
      favorite: false,
    };

    const createRes = await apiFetch("/api/openvault/safe/items", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify(payload),
    });
    expect(createRes.status).toBe(201);
    const created = (await createRes.json()) as {
      id: string;
      revisionDate: string;
      status: string;
    };
    expect(created.id).toBe(itemId);
    expect(created.status).toBe("pending");

    // Retry (lost response): same id + same payload returns the
    // existing pending item so the blob upload can proceed.
    const retryRes = await apiFetch("/api/openvault/safe/items", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify(payload),
    });
    expect(retryRes.status).toBe(200);
    const retried = (await retryRes.json()) as {
      id: string;
      revisionDate: string;
      status: string;
    };
    expect(retried).toEqual({
      id: itemId,
      revisionDate: created.revisionDate,
      status: "pending",
    });

    const count = await env.DB.prepare(
      "SELECT COUNT(*) AS n FROM personal_safe_items WHERE id = ?",
    )
      .bind(itemId)
      .first<{ n: number }>();
    expect(count?.n).toBe(1);

    // Same id, different payload: plain 409, no metadata leaked.
    const diffRes = await apiFetch("/api/openvault/safe/items", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ ...payload, encryptedMetadata: META_B }),
    });
    expect(diffRes.status).toBe(409);
    expect(await diffRes.text()).not.toContain(META_A);

    const diffFavRes = await apiFetch("/api/openvault/safe/items", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ ...payload, favorite: true }),
    });
    expect(diffFavRes.status).toBe(409);

    // Another owner's id: plain 409.
    const otherUserId = await insertOtherUser();
    const otherItemId = crypto.randomUUID();
    const now = new Date().toISOString();
    await env.DB.prepare(
      `INSERT INTO personal_safe_items
         (id, user_id, status, category, encrypted_metadata, r2_blob_key,
          revision_date, created_at, updated_at)
       VALUES (?, ?, 'pending', 'other', ?, ?, ?, ?, ?)`,
    )
      .bind(
        otherItemId,
        otherUserId,
        META_A,
        `safe/${otherUserId}/${otherItemId}.ovsf`,
        now,
        now,
        now,
      )
      .run();
    const claimRes = await apiFetch("/api/openvault/safe/items", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ ...payload, id: otherItemId }),
    });
    expect(claimRes.status).toBe(409);
    expect(await claimRes.text()).not.toContain(META_A);
  });

  it("main folder create is idempotent on client id; import still mints fresh ids", async () => {
    const { authHeaders } = await registerAndSetupSafe("idem-folder@openvault.test");
    const folderId = crypto.randomUUID();

    const createRes = await apiFetch("/api/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ id: folderId, name: META_A }),
    });
    expect(createRes.status).toBe(200);
    const created = (await createRes.json()) as {
      id: string;
      name: string;
      revisionDate: string;
    };
    expect(created.id).toBe(folderId);

    // Same id + same name: returns existing, revision untouched.
    const retryRes = await apiFetch("/api/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ id: folderId, name: META_A }),
    });
    expect(retryRes.status).toBe(200);
    const retried = (await retryRes.json()) as typeof created;
    expect(retried.revisionDate).toBe(created.revisionDate);

    // Same id + newer name: updates the existing folder in place.
    const renameRes = await apiFetch("/api/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ id: folderId, name: META_B }),
    });
    expect(renameRes.status).toBe(200);
    const renamed = (await renameRes.json()) as typeof created;
    expect(renamed.id).toBe(folderId);
    expect(renamed.name).toBe(META_B);

    const list = (await (
      await apiFetch("/api/folders", { headers: authHeaders })
    ).json()) as { data: Array<{ id: string }> };
    expect(list.data).toHaveLength(1);

    // Another owner's folder id: plain 409.
    const otherUserId = await insertOtherUser();
    const otherFolderId = crypto.randomUUID();
    const now = new Date().toISOString();
    await env.DB.prepare(
      "INSERT INTO folders (id, user_id, name, revision_date, created_at) VALUES (?, ?, ?, ?, ?)",
    )
      .bind(otherFolderId, otherUserId, META_A, now, now)
      .run();
    const claimRes = await apiFetch("/api/folders", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({ id: otherFolderId, name: META_A }),
    });
    expect(claimRes.status).toBe(409);

    // Import parses folderInputSchema but ignores any supplied id.
    const importRes = await apiFetch("/api/ciphers/import", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        folders: [{ id: crypto.randomUUID(), name: META_C }],
        ciphers: [],
        folderRelationships: [],
      }),
    });
    expect(importRes.status).toBe(200);
    const afterImport = (await (
      await apiFetch("/api/folders", { headers: authHeaders })
    ).json()) as { data: Array<{ id: string; name: string }> };
    expect(afterImport.data).toHaveLength(2);
    expect(afterImport.data.some((f) => f.name === META_C)).toBe(true);
  });

  it("conditional folder/label/item update: matching revision wins, stale gets 409 + current state", async () => {
    const { authHeaders } = await registerAndSetupSafe("cond-update@openvault.test");

    for (const kind of ["folders", "labels"] as const) {
      const id = crypto.randomUUID();
      const createRes = await apiFetch(`/api/openvault/safe/${kind}`, {
        method: "POST",
        headers: authHeaders,
        body: JSON.stringify({ id, encryptedMetadata: META_A }),
      });
      expect(createRes.status).toBe(201);
      const created = (await createRes.json()) as { revisionDate: string };

      const okRes = await apiFetch(`/api/openvault/safe/${kind}/${id}`, {
        method: "PUT",
        headers: authHeaders,
        body: JSON.stringify({
          encryptedMetadata: META_B,
          expectedRevisionDate: created.revisionDate,
        }),
      });
      expect(okRes.status).toBe(200);
      const updated = (await okRes.json()) as { revisionDate: string };
      expect(updated.revisionDate).not.toBe(created.revisionDate);

      const staleRes = await apiFetch(`/api/openvault/safe/${kind}/${id}`, {
        method: "PUT",
        headers: authHeaders,
        body: JSON.stringify({
          encryptedMetadata: META_C,
          expectedRevisionDate: created.revisionDate,
        }),
      });
      expect(staleRes.status).toBe(409);
      const conflict = (await staleRes.json()) as {
        revisionDate: string;
        encryptedMetadata: string;
      };
      expect(conflict.revisionDate).toBe(updated.revisionDate);
      expect(conflict.encryptedMetadata).toBe(META_B);

      // Legacy unconditional update (no expected revision) still works.
      const legacyRes = await apiFetch(`/api/openvault/safe/${kind}/${id}`, {
        method: "PUT",
        headers: authHeaders,
        body: JSON.stringify({ encryptedMetadata: META_C }),
      });
      expect(legacyRes.status).toBe(200);
    }

    // Safe item update.
    const itemId = crypto.randomUUID();
    const itemRes = await apiFetch("/api/openvault/safe/items", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        id: itemId,
        category: "other",
        encryptedMetadata: META_A,
      }),
    });
    const item = (await itemRes.json()) as { revisionDate: string };

    const okRes = await apiFetch(`/api/openvault/safe/items/${itemId}`, {
      method: "PUT",
      headers: authHeaders,
      body: JSON.stringify({
        encryptedMetadata: META_B,
        expectedRevisionDate: item.revisionDate,
      }),
    });
    expect(okRes.status).toBe(200);
    const updatedItem = (await okRes.json()) as { revisionDate: string };

    const staleRes = await apiFetch(`/api/openvault/safe/items/${itemId}`, {
      method: "PUT",
      headers: authHeaders,
      body: JSON.stringify({
        encryptedMetadata: META_C,
        expectedRevisionDate: item.revisionDate,
      }),
    });
    expect(staleRes.status).toBe(409);
    const conflict = (await staleRes.json()) as {
      revisionDate: string;
      encryptedMetadata: string;
    };
    expect(conflict.revisionDate).toBe(updatedItem.revisionDate);
    expect(conflict.encryptedMetadata).toBe(META_B);
  });

  it("conditional folder/label delete: stale header 409 keeps row, matching deletes, absent is 404", async () => {
    const { authHeaders } = await registerAndSetupSafe("cond-delete@openvault.test");

    for (const kind of ["folders", "labels"] as const) {
      const id = crypto.randomUUID();
      const createRes = await apiFetch(`/api/openvault/safe/${kind}`, {
        method: "POST",
        headers: authHeaders,
        body: JSON.stringify({ id, encryptedMetadata: META_A }),
      });
      const created = (await createRes.json()) as { revisionDate: string };

      const staleRes = await apiFetch(`/api/openvault/safe/${kind}/${id}`, {
        method: "DELETE",
        headers: {
          ...authHeaders,
          "x-expected-revision-date": "2000-01-01T00:00:00.000Z",
        },
      });
      expect(staleRes.status).toBe(409);

      const okRes = await apiFetch(`/api/openvault/safe/${kind}/${id}`, {
        method: "DELETE",
        headers: {
          ...authHeaders,
          "x-expected-revision-date": created.revisionDate,
        },
      });
      expect(okRes.status).toBe(204);

      // Already gone + header: plain 404 (client treats as success).
      const goneRes = await apiFetch(`/api/openvault/safe/${kind}/${id}`, {
        method: "DELETE",
        headers: {
          ...authHeaders,
          "x-expected-revision-date": created.revisionDate,
        },
      });
      expect(goneRes.status).toBe(404);
    }
  });

  it("preferences: ''/null expects no row, non-empty must match, absent is legacy upsert", async () => {
    const { authHeaders } = await registerAndSetupSafe("cond-prefs@openvault.test");
    const put = (body: unknown) =>
      apiFetch("/api/openvault/safe/preferences", {
        method: "PUT",
        headers: authHeaders,
        body: JSON.stringify(body),
      });

    // Expect-none while absent: inserts.
    const firstRes = await put({ encryptedMetadata: META_A, expectedRevisionDate: "" });
    expect(firstRes.status).toBe(200);
    const first = (await firstRes.json()) as { ok: boolean; revisionDate: string };
    expect(first.ok).toBe(true);

    // Expect-none while a row exists: 409 with current state.
    const expectNoneRes = await put({
      encryptedMetadata: META_B,
      expectedRevisionDate: "",
    });
    expect(expectNoneRes.status).toBe(409);
    const conflict = (await expectNoneRes.json()) as {
      revisionDate: string;
      encryptedMetadata: string;
    };
    expect(conflict.revisionDate).toBe(first.revisionDate);
    expect(conflict.encryptedMetadata).toBe(META_A);

    const expectNullRes = await put({
      encryptedMetadata: META_B,
      expectedRevisionDate: null,
    });
    expect(expectNullRes.status).toBe(409);

    // Stale non-empty: 409. Matching: 200 with a fresh revision.
    const staleRes = await put({
      encryptedMetadata: META_B,
      expectedRevisionDate: "2000-01-01T00:00:00.000Z",
    });
    expect(staleRes.status).toBe(409);

    const okRes = await put({
      encryptedMetadata: META_B,
      expectedRevisionDate: first.revisionDate,
    });
    expect(okRes.status).toBe(200);
    const second = (await okRes.json()) as { revisionDate: string };
    expect(second.revisionDate).not.toBe(first.revisionDate);

    // Absent field: legacy unconditional upsert.
    const legacyRes = await put({ encryptedMetadata: META_C });
    expect(legacyRes.status).toBe(200);
  });

  it("blob upload with expected revision: conflict keeps live object, success swaps versioned key", async () => {
    const { accessToken, authHeaders } =
      await registerAndSetupSafe("cond-blob@openvault.test");
    const itemId = crypto.randomUUID();
    const itemRes = await apiFetch("/api/openvault/safe/items", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        id: itemId,
        category: "other",
        encryptedMetadata: META_A,
      }),
    });
    expect(itemRes.status).toBe(201);

    const upload = (bytes: Uint8Array, expected?: string) =>
      apiFetch(`/api/openvault/safe/items/${itemId}/blob`, {
        method: "PUT",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/octet-stream",
          ...(expected ? { "x-expected-revision-date": expected } : {}),
        },
        body: bytes,
      });
    const download = async () => {
      const res = await apiFetch(`/api/openvault/safe/items/${itemId}/blob`, {
        headers: { Authorization: `Bearer ${accessToken}` },
      });
      expect(res.status).toBe(200);
      return new Uint8Array(await res.arrayBuffer());
    };
    const blobKey = async () =>
      (
        await env.DB.prepare(
          "SELECT r2_blob_key FROM personal_safe_items WHERE id = ?",
        )
          .bind(itemId)
          .first<{ r2_blob_key: string }>()
      )!.r2_blob_key;

    const firstRes = await upload(ovsfBytes(0x11));
    expect(firstRes.status).toBe(200);
    const first = (await firstRes.json()) as { revisionDate: string };
    const firstKey = await blobKey();
    expect(await download()).toEqual(ovsfBytes(0x11));

    // Stale expected revision: 409, live object + key untouched, the
    // versioned candidate object is cleaned up.
    const staleRes = await upload(ovsfBytes(0x22), "2000-01-01T00:00:00.000Z");
    expect(staleRes.status).toBe(409);
    const conflict = (await staleRes.json()) as {
      revisionDate: string;
      encryptedMetadata: string;
    };
    expect(conflict.revisionDate).toBe(first.revisionDate);
    expect(conflict.encryptedMetadata).toBe(META_A);
    expect(await blobKey()).toBe(firstKey);
    expect(await download()).toEqual(ovsfBytes(0x11));
    expect((await env.SAFE_FILES.list()).objects.map((o) => o.key)).toEqual([
      firstKey,
    ]);

    // Matching expected revision: swaps to a versioned key, old
    // object deleted, new bytes served.
    const okRes = await upload(ovsfBytes(0x33), first.revisionDate);
    expect(okRes.status).toBe(200);
    const secondKey = await blobKey();
    expect(secondKey).not.toBe(firstKey);
    expect(secondKey).toContain(itemId);
    expect(await env.SAFE_FILES.get(firstKey)).toBeNull();
    expect((await env.SAFE_FILES.list()).objects.map((o) => o.key)).toEqual([
      secondKey,
    ]);
    expect(await download()).toEqual(ovsfBytes(0x33));
  });

  it("trash boundary: exactly 30d retained, 30d+1s pruned (vault + Vault+), restored/active kept", async () => {
    const { userId } = await registerAndSetupSafe("trash-boundary@openvault.test");
    const now = new Date("2026-12-21T03:00:00.000Z");
    const DAY = 24 * 60 * 60 * 1000;
    const at = (msAgo: number) => new Date(now.getTime() - msAgo).toISOString();

    // --- Main vault ciphers ---
    const cipherCases = [
      { label: "29d23:59 trashed", deletedAt: at(30 * DAY - 60_000), kept: true },
      { label: "exactly 30d trashed", deletedAt: at(30 * DAY), kept: true },
      { label: "30d+1s trashed", deletedAt: at(30 * DAY + 1_000), kept: false },
      { label: "active old", deletedAt: null, kept: true },
      // Restored = deleted_at cleared; old created_at must not matter.
      { label: "restored", deletedAt: null, kept: true },
    ] as const;
    const cipherIds = new Map<string, string>();
    for (const c of cipherCases) {
      const id = crypto.randomUUID();
      cipherIds.set(c.label, id);
      await env.DB.prepare(
        `INSERT INTO ciphers (id, user_id, folder_id, type, data_json,
           favorite, reprompt, deleted_at, revision_date, created_at)
         VALUES (?, ?, NULL, 1, '{}', 0, 0, ?, ?, ?)`,
      )
        .bind(id, userId, c.deletedAt, at(40 * DAY), at(40 * DAY))
        .run();
    }
    // Pre-existing tombstones: exactly-30d kept, 30d+1s pruned.
    const keptTombstone = crypto.randomUUID();
    const prunedTombstone = crypto.randomUUID();
    for (const [entityId, deletedAt] of [
      [keptTombstone, at(30 * DAY)],
      [prunedTombstone, at(30 * DAY + 1_000)],
    ] as const) {
      await env.DB.prepare(
        "INSERT INTO deleted_entities (user_id, entity_type, entity_id, deleted_at) VALUES (?, 'cipher', ?, ?)",
      )
        .bind(userId, entityId, deletedAt)
        .run();
    }

    const vaultResult = await pruneExpiredVaultTrash(env, now);
    expect(vaultResult.prunedVaultTrash).toBe(1);
    expect(vaultResult.prunedTombstones).toBe(1);

    for (const c of cipherCases) {
      const row = await env.DB.prepare("SELECT id FROM ciphers WHERE id = ?")
        .bind(cipherIds.get(c.label)!)
        .first();
      expect(row !== null, c.label).toBe(c.kept);
    }
    // Pruned cipher left a fresh tombstone; boundary tombstones behave.
    const tombstones = await env.DB.prepare(
      "SELECT entity_id, deleted_at FROM deleted_entities WHERE user_id = ?",
    )
      .bind(userId)
      .all<{ entity_id: string; deleted_at: string }>();
    const tombstoneById = new Map(
      (tombstones.results ?? []).map((t) => [t.entity_id, t.deleted_at]),
    );
    expect(tombstoneById.get(cipherIds.get("30d+1s trashed")!)).toBe(
      now.toISOString(),
    );
    expect(tombstoneById.has(keptTombstone)).toBe(true);
    expect(tombstoneById.has(prunedTombstone)).toBe(false);

    // --- Vault+ items ---
    const itemCases = [
      { label: "29d23:59 trashed", status: "ready", deletedAt: at(30 * DAY - 60_000), createdAt: at(40 * DAY), kept: true },
      { label: "exactly 30d trashed", status: "ready", deletedAt: at(30 * DAY), createdAt: at(40 * DAY), kept: true },
      { label: "30d+1s trashed", status: "ready", deletedAt: at(30 * DAY + 1_000), createdAt: at(40 * DAY), kept: false },
      { label: "active ready old", status: "ready", deletedAt: null, createdAt: at(40 * DAY), kept: true },
      { label: "restored ready", status: "ready", deletedAt: null, createdAt: at(40 * DAY), kept: true },
      { label: "stale pending 25h", status: "pending", deletedAt: null, createdAt: at(25 * 60 * 60 * 1000), kept: false },
      { label: "fresh pending 1h", status: "pending", deletedAt: null, createdAt: at(60 * 60 * 1000), kept: true },
    ] as const;
    const itemIds = new Map<string, string>();
    for (const c of itemCases) {
      const id = crypto.randomUUID();
      itemIds.set(c.label, id);
      const blobKey = `safe/${userId}/${id}.ovsf`;
      const thumbKey = `safe/${userId}/${id}.thumb.ovsf`;
      await env.SAFE_FILES.put(blobKey, ovsfBytes(0x44));
      await env.SAFE_FILES.put(thumbKey, ovsfBytes(0x55));
      await env.DB.prepare(
        `INSERT INTO personal_safe_items
           (id, user_id, status, category, encrypted_metadata, r2_blob_key,
            r2_thumb_key, blob_size_bytes, thumb_size_bytes, favorite,
            deleted_at, revision_date, created_at, updated_at)
         VALUES (?, ?, ?, 'other', ?, ?, ?, 64, 64, 0, ?, ?, ?, ?)`,
      )
        .bind(
          id,
          userId,
          c.status,
          META_A,
          blobKey,
          thumbKey,
          c.deletedAt,
          c.createdAt,
          c.createdAt,
          c.createdAt,
        )
        .run();
    }

    const safeResult = await pruneExpiredSafeItems(env, now);
    expect(safeResult.prunedTrash).toBe(1);
    expect(safeResult.prunedPending).toBe(1);

    for (const c of itemCases) {
      const id = itemIds.get(c.label)!;
      const row = await env.DB.prepare(
        "SELECT id FROM personal_safe_items WHERE id = ?",
      )
        .bind(id)
        .first();
      expect(row !== null, c.label).toBe(c.kept);
      const blob = await env.SAFE_FILES.get(`safe/${userId}/${id}.ovsf`);
      const thumb = await env.SAFE_FILES.get(`safe/${userId}/${id}.thumb.ovsf`);
      expect(blob !== null, `${c.label} blob`).toBe(c.kept);
      expect(thumb !== null, `${c.label} thumb`).toBe(c.kept);
    }
  });
});
