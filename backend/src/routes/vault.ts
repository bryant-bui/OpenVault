import { Hono } from "hono";
import type { AppEnv } from "../env.js";
import { requireAuth, type AuthVariables } from "../middleware/auth.js";
import { enforceUserRateLimit } from "../middleware/rate-limit.js";
import {
  changePasswordSchema,
  cipherInputSchema,
  folderInputSchema,
  importVaultSchema,
  setRecoveryKitSchema,
  usernameLoginSchema,
  type CipherInput,
} from "../schemas/bitwarden.js";
import { backupDownloadSchema } from "../schemas/safe.js";
import { getClientIp } from "../security/client-ip.js";
import {
  WORKER_MAX_PBKDF2_ITERATIONS,
  decodeBase64,
  generateSaltB64,
  hashServerPassword,
  sha256Hex,
  verifyServerPassword,
} from "../security/password.js";
import {
  checkRateLimit,
  clearRateLimit,
  d1Changes,
  makeRateLimitKey,
  recordFailedAttempt,
} from "../security/rate-limit.js";
import {
  listR2Backups,
  runEncryptedR2Backup,
  uploadClientEncryptedBackup,
} from "../services/backup.js";
import {
  serializeCipher,
  serializeFolder,
  serializeProfile,
  serializeServerConfig,
  type CipherRow,
  type FolderRow,
} from "../services/serializer.js";

// Quotas & abuse limits (M-BE-7, H-BE-2). Env-overridable where noted.
const DEFAULT_MAX_CIPHERS_PER_USER = 10_000;
const CHANGE_PASSWORD_MAX_PER_HOUR = 5;
const CHANGE_PASSWORD_WINDOW_MS = 60 * 60 * 1000;
const MANUAL_BACKUP_MAX_PER_HOUR = 5;
const MANUAL_BACKUP_WINDOW_MS = 60 * 60 * 1000;
const DEFAULT_MAX_IMPORTS_PER_DAY = 10;
const IMPORT_WINDOW_MS = 24 * 60 * 60 * 1000;
const DEFAULT_MAX_CLIENT_BACKUP_BYTES = 25 * 1024 * 1024; // 25 MiB envelope

function parseIntOr(value: string | undefined, fallback: number): number {
  const n = Number.parseInt(value ?? "", 10);
  return Number.isFinite(n) ? n : fallback;
}

async function cipherCountForUser(db: D1Database, userId: string): Promise<number> {
  const row = await db
    .prepare("SELECT COUNT(*) as cnt FROM ciphers WHERE user_id = ?")
    .bind(userId)
    .first<{ cnt: number }>();
  return row?.cnt ?? 0;
}

export interface CipherInsertRow {
  id: string;
  folderId: string | null;
  type: number;
  dataJson: string;
  favorite: number;
  reprompt: number;
  nowIso: string;
}

/**
 * Inserts ciphers under the per-user quota, atomically (follow-up to
 * M-BE-8). Each row is an `INSERT ... SELECT ... WHERE (SELECT
 * COUNT(*) FROM ciphers WHERE user_id = ?) < ?`, so the cap is enforced
 * by the statement itself — two concurrent creates/imports can no longer
 * both pass a COUNT pre-check and both insert. Returns the number of
 * rows actually inserted (0..rows.length); the caller decides what a
 * shortfall means (single create -> 403; import -> compensating
 * rollback of the rows that did land, then 403). Rows are inserted in
 * order, so a shortfall always means the FIRST `inserted` rows landed.
 */
export async function insertCiphersBatchIfUnderQuota(
  db: D1Database,
  userId: string,
  rows: CipherInsertRow[],
  maxCiphers: number,
): Promise<number> {
  let inserted = 0;
  const BATCH_SIZE = 100;
  for (let i = 0; i < rows.length; i += BATCH_SIZE) {
    const chunk = rows.slice(i, i + BATCH_SIZE);
    const results = await db.batch(
      chunk.map((r) =>
        db
          .prepare(
            `INSERT INTO ciphers (id, user_id, folder_id, type, data_json, favorite, reprompt, deleted_at, revision_date, created_at)
             SELECT ?, ?, ?, ?, ?, ?, ?, NULL, ?, ? WHERE (SELECT COUNT(*) FROM ciphers WHERE user_id = ?) < ?`,
          )
          .bind(
            r.id,
            userId,
            r.folderId,
            r.type,
            r.dataJson,
            r.favorite,
            r.reprompt,
            r.nowIso,
            r.nowIso,
            userId,
            maxCiphers,
          ),
      ),
    );
    for (const res of results) inserted += d1Changes(res);
  }
  return inserted;
}

export const vaultRoutes = new Hono<{
  Bindings: AppEnv;
  Variables: AuthVariables;
}>();

function extractCipherDataJson(input: CipherInput): string {
  return JSON.stringify({
    name: input.name,
    notes: input.notes ?? null,
    login: input.login ?? null,
    secureNote: input.secureNote ?? null,
    card: input.card ?? null,
    identity: input.identity ?? null,
    fields: input.fields ?? null,
    passwordHistory: input.passwordHistory ?? null,
  });
}

// Public Bitwarden Server Discovery
vaultRoutes.get("/api/config", (c) => {
  const origin = new URL(c.req.url).origin;
  return c.json(serializeServerConfig(origin));
});

// All remaining /api/* endpoints require valid Bearer JWT + active security_stamp
vaultRoutes.use("/api/*", requireAuth);

// --- Account & Sync ---

vaultRoutes.get("/api/accounts/revision-date", (c) => {
  const user = c.get("user");
  const epochMs = Date.parse(user.revision_date);
  return c.json(Number.isFinite(epochMs) ? epochMs : Date.now());
});

vaultRoutes.get("/api/accounts/profile", (c) => {
  return c.json(serializeProfile(c.get("user")));
});

vaultRoutes.get("/api/sync", async (c) => {
  const user = c.get("user");
  const sinceRaw = c.req.query("since")?.trim();

  if (sinceRaw) {
    if (!Number.isFinite(Date.parse(sinceRaw))) {
      return c.json(
        { error: "validation_error", message: "Invalid 'since' ISO timestamp" },
        400,
      );
    }

    const [foldersRes, ciphersRes, deletedRes] = await Promise.all([
      c.env.DB.prepare(
        "SELECT * FROM folders WHERE user_id = ? AND revision_date > ? ORDER BY created_at ASC",
      )
        .bind(user.id, sinceRaw)
        .all<FolderRow>(),
      c.env.DB.prepare(
        "SELECT * FROM ciphers WHERE user_id = ? AND revision_date > ? ORDER BY created_at ASC",
      )
        .bind(user.id, sinceRaw)
        .all<CipherRow>(),
      c.env.DB.prepare(
        "SELECT entity_type, entity_id FROM deleted_entities WHERE user_id = ? AND deleted_at > ?",
      )
        .bind(user.id, sinceRaw)
        .all<{ entity_type: string; entity_id: string }>(),
    ]);

    const tombstones = deletedRes.results ?? [];
    const hardDeletedCipherIds = tombstones
      .filter((t) => t.entity_type === "cipher")
      .map((t) => t.entity_id);
    const hardDeletedFolderIds = tombstones
      .filter((t) => t.entity_type === "folder")
      .map((t) => t.entity_id);

    return c.json({
      object: "sync",
      delta: true,
      since: sinceRaw,
      serverRevisionDate: user.revision_date,
      profile: serializeProfile(user),
      folders: (foldersRes.results ?? []).map(serializeFolder),
      collections: [],
      ciphers: (ciphersRes.results ?? []).map(serializeCipher),
      policies: [],
      domains: {
        object: "domains",
        equivalentDomains: null,
        globalEquivalentDomains: [],
      },
      sends: [],
      hardDeletedCipherIds,
      hardDeletedFolderIds,
    });
  }

  const [foldersRes, ciphersRes] = await Promise.all([
    c.env.DB.prepare("SELECT * FROM folders WHERE user_id = ? ORDER BY created_at ASC")
      .bind(user.id)
      .all<FolderRow>(),
    c.env.DB.prepare("SELECT * FROM ciphers WHERE user_id = ? ORDER BY created_at ASC")
      .bind(user.id)
      .all<CipherRow>(),
  ]);

  return c.json({
    object: "sync",
    delta: false,
    serverRevisionDate: user.revision_date,
    profile: serializeProfile(user),
    folders: (foldersRes.results ?? []).map(serializeFolder),
    collections: [],
    ciphers: (ciphersRes.results ?? []).map(serializeCipher),
    policies: [],
    domains: {
      object: "domains",
      equivalentDomains: null,
      globalEquivalentDomains: [],
    },
    sends: [],
    hardDeletedCipherIds: [],
    hardDeletedFolderIds: [],
  });
});

vaultRoutes.get("/api/accounts/devices", async (c) => {
  const user = c.get("user");
  const nowIso = new Date().toISOString();
  const res = await c.env.DB.prepare(
    `SELECT rt.family_id, rt.device_id, rt.device_name, rt.device_label,
            rt.device_type, rt.created_at, rt.last_used_at, rt.expires_at,
            (SELECT MIN(COALESCE(rt2.family_created_at, rt2.created_at))
               FROM refresh_tokens rt2
              WHERE rt2.user_id = rt.user_id
                AND ((rt.device_id IS NOT NULL AND rt2.device_id = rt.device_id)
                     OR (rt.device_id IS NULL AND rt2.family_id = rt.family_id))
            ) AS first_login_at
     FROM refresh_tokens rt
     WHERE rt.user_id = ? AND rt.revoked_at IS NULL AND rt.expires_at > ?
     ORDER BY COALESCE(rt.last_used_at, rt.created_at) DESC`,
  )
    .bind(user.id, nowIso)
    .all<{
      family_id: string;
      device_id: string | null;
      device_name: string | null;
      device_label: string | null;
      device_type: number | null;
      created_at: string;
      last_used_at: string | null;
      expires_at: string;
      first_login_at: string | null;
    }>();

  return c.json({
    object: "list",
    data: (res.results ?? []).map((r) => ({
      sessionId: r.family_id,
      deviceId: r.device_id,
      deviceName: r.device_name,
      deviceLabel: r.device_label ?? r.device_name,
      deviceType: r.device_type,
      createdAt: r.created_at,
      lastUsedAt: r.last_used_at ?? r.created_at,
      expiresAt: r.expires_at,
      firstLoginAt: r.first_login_at ?? r.created_at,
    })),
  });
});

vaultRoutes.delete("/api/accounts/devices/:sessionId", async (c) => {
  const user = c.get("user");
  const sessionId = c.req.param("sessionId");
  const nowIso = new Date().toISOString();

  const revoked = await c.env.DB.prepare(
    "UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND family_id = ? AND revoked_at IS NULL",
  )
    .bind(nowIso, user.id, sessionId)
    .run();

  if (d1Changes(revoked) === 0) {
    return c.json({ error: "not_found", message: "Active device session not found" }, 404);
  }

  await c.env.DB.prepare(
    "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
  )
    .bind(
      crypto.randomUUID(),
      user.id,
      "device_session_revoked",
      null,
      (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
      nowIso,
    )
    .run();

  return c.json({ ok: true, revokedSessionId: sessionId });
});

vaultRoutes.get("/api/accounts/recovery-kit", (c) => {
  const user = c.get("user");
  return c.json({
    configured: Boolean(user.recovery_encrypted_key && user.recovery_verifier_hash),
    recoverySalt: user.recovery_salt ?? null,
    recoveryKdfIterations: user.recovery_kdf_iterations ?? null,
  });
});

vaultRoutes.post("/api/accounts/recovery-kit", async (c) => {
  const user = c.get("user");
  const rl = await enforceUserRateLimit(
    c,
    "setup_recovery_kit",
    user.id,
    CHANGE_PASSWORD_MAX_PER_HOUR,
    CHANGE_PASSWORD_WINDOW_MS,
  );
  if (!rl.allowed) {
    c.header("Retry-After", String(rl.retryAfterSeconds));
    return c.json(
      { error: "too_many_requests", message: "Too many recovery kit updates. Try again later." },
      429,
    );
  }

  const parsed = setRecoveryKitSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  const valid = await verifyServerPassword(
    parsed.data.masterPasswordHash,
    user.master_password_hash,
    user.password_salt,
    c.env.PASSWORD_PEPPER,
    user.server_kdf_iterations,
  );
  if (!valid) {
    return c.json({ error: "invalid_password", message: "Master password is incorrect" }, 400);
  }

  const verifierHash = await sha256Hex(parsed.data.recoveryVerifier);
  const now = new Date().toISOString();

  await c.env.DB.batch([
    c.env.DB.prepare(
      `UPDATE users
       SET recovery_encrypted_key = ?, recovery_salt = ?, recovery_kdf_iterations = ?,
           recovery_verifier_hash = ?, updated_at = ?
       WHERE id = ?`,
    ).bind(
      parsed.data.recoveryEncryptedKey,
      parsed.data.recoverySalt,
      parsed.data.recoveryKdfIterations,
      verifierHash,
      now,
      user.id,
    ),
    c.env.DB.prepare(
      "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
    ).bind(
      crypto.randomUUID(),
      user.id,
      "recovery_kit_updated",
      null,
      (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
      now,
    ),
  ]);

  return c.json({ ok: true, configured: true });
});

vaultRoutes.post("/api/accounts/password", async (c) => {
  const user = c.get("user");
  // Changing the master password is a password-hash oracle (M-BE-3): a
  // stolen JWT must not allow unlimited guesses at the current password.
  const rl = await enforceUserRateLimit(
    c,
    "change_password",
    user.id,
    CHANGE_PASSWORD_MAX_PER_HOUR,
    CHANGE_PASSWORD_WINDOW_MS,
  );
  if (!rl.allowed) {
    c.header("Retry-After", String(rl.retryAfterSeconds));
    return c.json(
      { error: "too_many_requests", message: "Too many password change attempts. Try again later." },
      429,
    );
  }
  const raw = await c.req.json().catch(() => null);
  const parsed = changePasswordSchema.safeParse(raw);
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  const valid = await verifyServerPassword(
    parsed.data.masterPasswordHash,
    user.master_password_hash,
    user.password_salt,
    c.env.PASSWORD_PEPPER,
    user.server_kdf_iterations,
  );
  if (!valid) {
    return c.json({ error: "invalid_password", message: "Current master password is incorrect" }, 400);
  }

  // Follow-up L-CR-1 (spec §2.5): store a fresh random KDF salt when the
  // client re-derived under one (see changePasswordSchema). Absent = keep
  // the stored salt. The schema constrains the shape; verify the decoded
  // length here, exactly like registration does.
  let nextKdfSalt: string | null = null;
  if (parsed.data.kdfSalt !== undefined && parsed.data.kdfSalt !== null) {
    let decoded: Uint8Array;
    try {
      decoded = decodeBase64(parsed.data.kdfSalt);
    } catch {
      return c.json({ error: "validation_error", message: "Invalid KDF salt encoding" }, 400);
    }
    if (decoded.byteLength !== 16 && decoded.byteLength !== 32) {
      return c.json({ error: "validation_error", message: "KDF salt must be 16 or 32 bytes" }, 400);
    }
    nextKdfSalt = parsed.data.kdfSalt;
  }

  const nextSalt = generateSaltB64();
  const serverIterations = Math.min(
    Number.parseInt(c.env.SERVER_KDF_ITERATIONS || "100000", 10) || WORKER_MAX_PBKDF2_ITERATIONS,
    WORKER_MAX_PBKDF2_ITERATIONS,
  );
  const nextServerHash = await hashServerPassword(
    parsed.data.newMasterPasswordHash,
    nextSalt,
    c.env.PASSWORD_PEPPER,
    serverIterations,
  );
  const now = new Date().toISOString();
  const nextSecurityStamp = crypto.randomUUID();

  await c.env.DB.batch([
    c.env.DB.prepare(
      `UPDATE users
       SET master_password_hash = ?, password_salt = ?, server_kdf_iterations = ?,
           symmetric_key = ?, master_password_hint = COALESCE(?, master_password_hint),
           kdf_salt = COALESCE(?, kdf_salt),
           security_stamp = ?, revision_date = ?, updated_at = ?
       WHERE id = ?`,
    ).bind(
      nextServerHash,
      nextSalt,
      serverIterations,
      parsed.data.key,
      parsed.data.masterPasswordHint ?? null,
      nextKdfSalt,
      nextSecurityStamp,
      now,
      now,
      user.id,
    ),
    c.env.DB.prepare(
      "UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL",
    ).bind(now, user.id),
    c.env.DB.prepare(
      "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
    ).bind(
      crypto.randomUUID(),
      user.id,
      "master_password_changed",
      null,
      (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
      now,
    ),
  ]);

  return c.json({ ok: true, revisionDate: now });
});


// Claim/backfill the account username so the user can sign in with
// username-or-email. Authenticated + current master-password hash
// proof (same oracle protection as change-password). Legacy accounts
// (email-derived KDF salt) migrate to a random salt in the same call:
// without that, a username-only login could not derive the master key
// unless prelogin revealed the account email. Unlike change-password
// this keeps sessions/security stamp: the password itself is unchanged.
vaultRoutes.post("/api/accounts/username-login", async (c) => {
  const user = c.get("user");
  const rl = await enforceUserRateLimit(
    c,
    "username_login",
    user.id,
    CHANGE_PASSWORD_MAX_PER_HOUR,
    CHANGE_PASSWORD_WINDOW_MS,
  );
  if (!rl.allowed) {
    c.header("Retry-After", String(rl.retryAfterSeconds));
    return c.json(
      { error: "too_many_requests", message: "Too many attempts. Try again later." },
      429,
    );
  }
  const parsed = usernameLoginSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }
  const valid = await verifyServerPassword(
    parsed.data.masterPasswordHash,
    user.master_password_hash,
    user.password_salt,
    c.env.PASSWORD_PEPPER,
    user.server_kdf_iterations,
  );
  if (!valid) {
    return c.json({ error: "invalid_password", message: "Current master password is incorrect" }, 400);
  }

  const migrating = Boolean(
    parsed.data.newMasterPasswordHash && parsed.data.key && parsed.data.kdfSalt,
  );
  if (!user.kdf_salt && !migrating) {
    // Username stored but login-by-username stays on the dummy
    // prelogin path until the salt migration lands.
    try {
      await c.env.DB.prepare("UPDATE users SET username = ?, updated_at = ? WHERE id = ?")
        .bind(parsed.data.username, new Date().toISOString(), user.id)
        .run();
    } catch (err) {
      if (err instanceof Error && err.message.includes("UNIQUE")) {
        return c.json({ error: "username_unavailable", message: "That username is unavailable" }, 409);
      }
      throw err;
    }
    return c.json({ ok: true, username: parsed.data.username, usernameLoginReady: false });
  }

  let nextServerHash: string | null = null;
  let nextSalt: string | null = null;
  let serverIterations = user.server_kdf_iterations;
  if (migrating) {
    let decoded: Uint8Array;
    try {
      decoded = decodeBase64(parsed.data.kdfSalt!);
    } catch {
      return c.json({ error: "validation_error", message: "Invalid KDF salt encoding" }, 400);
    }
    if (decoded.byteLength !== 16 && decoded.byteLength !== 32) {
      return c.json({ error: "validation_error", message: "KDF salt must be 16 or 32 bytes" }, 400);
    }
    nextSalt = generateSaltB64();
    serverIterations = Math.min(
      Number.parseInt(c.env.SERVER_KDF_ITERATIONS || "100000", 10) || WORKER_MAX_PBKDF2_ITERATIONS,
      WORKER_MAX_PBKDF2_ITERATIONS,
    );
    nextServerHash = await hashServerPassword(
      parsed.data.newMasterPasswordHash!,
      nextSalt,
      c.env.PASSWORD_PEPPER,
      serverIterations,
    );
  }

  const now = new Date().toISOString();
  try {
    await c.env.DB.batch([
      c.env.DB.prepare(
        `UPDATE users
         SET username = ?,
             master_password_hash = COALESCE(?, master_password_hash),
             password_salt = COALESCE(?, password_salt),
             server_kdf_iterations = ?,
             symmetric_key = COALESCE(?, symmetric_key),
             kdf_salt = COALESCE(?, kdf_salt),
             revision_date = ?, updated_at = ?
         WHERE id = ?`,
      ).bind(
        parsed.data.username,
        nextServerHash,
        nextSalt,
        serverIterations,
        migrating ? parsed.data.key! : null,
        migrating ? parsed.data.kdfSalt! : null,
        now,
        now,
        user.id,
      ),
      c.env.DB.prepare(
        "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
      ).bind(
        crypto.randomUUID(),
        user.id,
        "username_login_enabled",
        null,
        (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
        now,
      ),
    ]);
  } catch (err) {
    if (err instanceof Error && err.message.includes("UNIQUE")) {
      return c.json({ error: "username_unavailable", message: "That username is unavailable" }, 409);
    }
    throw err;
  }
  return c.json({ ok: true, username: parsed.data.username, usernameLoginReady: true });
});

vaultRoutes.post("/api/accounts/logout", async (c) => {
  const user = c.get("user");
  const body = (await c.req.json().catch(() => ({}))) as {
    refreshToken?: string;
    allDevices?: boolean;
  };
  const now = new Date().toISOString();

  if (body.allDevices) {
    await c.env.DB.batch([
      c.env.DB.prepare("UPDATE users SET security_stamp = ?, updated_at = ? WHERE id = ?").bind(
        crypto.randomUUID(),
        now,
        user.id,
      ),
      c.env.DB.prepare(
        "UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL",
      ).bind(now, user.id),
    ]);
    return c.json({ ok: true, revokedAll: true });
  }

  if (body.refreshToken) {
    const hash = await sha256Hex(body.refreshToken);
    await c.env.DB.prepare(
      "UPDATE refresh_tokens SET revoked_at = ? WHERE token_hash = ? AND user_id = ?",
    )
      .bind(now, hash, user.id)
      .run();
  }

  return c.json({ ok: true });
});

// --- Folders CRUD ---

vaultRoutes.get("/api/folders", async (c) => {
  const user = c.get("user");
  const res = await c.env.DB.prepare(
    "SELECT * FROM folders WHERE user_id = ? ORDER BY created_at ASC",
  )
    .bind(user.id)
    .all<FolderRow>();

  return c.json({
    object: "list",
    data: (res.results ?? []).map(serializeFolder),
    continuationToken: null,
  });
});

vaultRoutes.get("/api/folders/:id", async (c) => {
  const user = c.get("user");
  const row = await c.env.DB.prepare("SELECT * FROM folders WHERE id = ? AND user_id = ?")
    .bind(c.req.param("id"), user.id)
    .first<FolderRow>();

  if (!row) return c.json({ error: "not_found" }, 404);
  return c.json(serializeFolder(row));
});

vaultRoutes.post("/api/folders", async (c) => {
  const user = c.get("user");
  const parsed = folderInputSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  const id = parsed.data.id ?? crypto.randomUUID();
  const now = new Date().toISOString();

  // Idempotent retry of an optimistic create: same client id from the
  // same user returns the existing folder (updating the encrypted
  // name if the retry carries a newer one) instead of duplicating
  // it. Another owner's id is a plain 409 (no details leak).
  const existingForRetry = async (): Promise<
    | { kind: "return"; row: FolderRow }
    | { kind: "conflict" }
    | { kind: "absent" }
  > => {
    const existing = await c.env.DB.prepare("SELECT * FROM folders WHERE id = ?")
      .bind(id)
      .first<FolderRow>();
    if (!existing) return { kind: "absent" };
    if (existing.user_id !== user.id) return { kind: "conflict" };
    if (existing.name === parsed.data.name) {
      return { kind: "return", row: existing };
    }
    await c.env.DB.batch([
      c.env.DB.prepare(
        "UPDATE folders SET name = ?, revision_date = ? WHERE id = ? AND user_id = ?",
      ).bind(parsed.data.name, now, id, user.id),
      c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
        now,
        now,
        user.id,
      ),
    ]);
    return {
      kind: "return",
      row: { ...existing, name: parsed.data.name, revision_date: now },
    };
  };

  if (parsed.data.id) {
    const prior = await existingForRetry();
    if (prior.kind === "return") {
      return c.json(serializeFolder(prior.row), 200);
    }
    if (prior.kind === "conflict") {
      return c.json({ error: "conflict" }, 409);
    }
  }

  try {
    await c.env.DB.batch([
      c.env.DB.prepare(
        "INSERT INTO folders (id, user_id, name, revision_date, created_at) VALUES (?, ?, ?, ?, ?)",
      ).bind(id, user.id, parsed.data.name, now, now),
      // A client-id create after a hard delete resurrects the id:
      // drop its stale tombstone so delta sync does not report the
      // live folder as deleted.
      c.env.DB.prepare(
        "DELETE FROM deleted_entities WHERE user_id = ? AND entity_type = 'folder' AND entity_id = ?",
      ).bind(user.id, id),
      c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
        now,
        now,
        user.id,
      ),
    ]);
  } catch {
    // Lost a create race on the primary key: re-read and apply the
    // same idempotency / conflict rules as above.
    const raced = await existingForRetry();
    if (raced.kind === "return") {
      return c.json(serializeFolder(raced.row), 200);
    }
    return c.json({ error: "conflict" }, 409);
  }

  return c.json(
    serializeFolder({
      id,
      user_id: user.id,
      name: parsed.data.name,
      revision_date: now,
      created_at: now,
    }),
    200,
  );
});

vaultRoutes.put("/api/folders/:id", async (c) => {
  const user = c.get("user");
  const folderId = c.req.param("id");
  const parsed = folderInputSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  const existing = await c.env.DB.prepare("SELECT * FROM folders WHERE id = ? AND user_id = ?")
    .bind(folderId, user.id)
    .first<FolderRow>();
  if (!existing) return c.json({ error: "not_found" }, 404);

  const now = new Date().toISOString();
  await c.env.DB.batch([
    c.env.DB.prepare(
      "UPDATE folders SET name = ?, revision_date = ? WHERE id = ? AND user_id = ?",
    ).bind(parsed.data.name, now, folderId, user.id),
    c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
      now,
      now,
      user.id,
    ),
  ]);

  return c.json(
    serializeFolder({
      ...existing,
      name: parsed.data.name,
      revision_date: now,
    }),
  );
});

vaultRoutes.delete("/api/folders/:id", async (c) => {
  const user = c.get("user");
  const folderId = c.req.param("id");
  const now = new Date().toISOString();

  const existing = await c.env.DB.prepare("SELECT id FROM folders WHERE id = ? AND user_id = ?")
    .bind(folderId, user.id)
    .first();
  if (!existing) return c.json({ error: "not_found" }, 404);

  await c.env.DB.batch([
    c.env.DB.prepare("UPDATE ciphers SET folder_id = NULL, revision_date = ? WHERE folder_id = ? AND user_id = ?").bind(
      now,
      folderId,
      user.id,
    ),
    c.env.DB.prepare("DELETE FROM folders WHERE id = ? AND user_id = ?").bind(folderId, user.id),
    c.env.DB.prepare(
      "INSERT OR REPLACE INTO deleted_entities (user_id, entity_type, entity_id, deleted_at) VALUES (?, 'folder', ?, ?)",
    ).bind(user.id, folderId, now),
    c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
      now,
      now,
      user.id,
    ),
  ]);

  return c.body(null, 204);
});

// --- Ciphers CRUD + Trash + Batch Import ---

vaultRoutes.get("/api/ciphers", async (c) => {
  const user = c.get("user");
  const res = await c.env.DB.prepare(
    "SELECT * FROM ciphers WHERE user_id = ? ORDER BY created_at ASC",
  )
    .bind(user.id)
    .all<CipherRow>();

  return c.json({
    object: "list",
    data: (res.results ?? []).map(serializeCipher),
    continuationToken: null,
  });
});

vaultRoutes.get("/api/ciphers/:id", async (c) => {
  const user = c.get("user");
  const row = await c.env.DB.prepare("SELECT * FROM ciphers WHERE id = ? AND user_id = ?")
    .bind(c.req.param("id"), user.id)
    .first<CipherRow>();
  if (!row) return c.json({ error: "not_found" }, 404);
  return c.json(serializeCipher(row));
});

vaultRoutes.post("/api/ciphers", async (c) => {
  const user = c.get("user");
  const parsed = cipherInputSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  // M-BE-7: per-user cipher quota, enforced atomically (follow-up
  // M-BE-8). The COUNT pre-check is only a fast path; the conditional
  // INSERT in insertCiphersBatchIfUnderQuota is the real enforcement, so
  // two concurrent creates cannot both pass when one slot is left.
  const maxCiphers = Math.max(
    1,
    parseIntOr(c.env.MAX_CIPHERS_PER_USER, DEFAULT_MAX_CIPHERS_PER_USER),
  );
  if ((await cipherCountForUser(c.env.DB, user.id)) >= maxCiphers) {
    return c.json(
      { error: "quota_exceeded", message: "Cipher quota for this account has been reached" },
      403,
    );
  }

  const input = parsed.data;
  if (input.folderId) {
    const folder = await c.env.DB.prepare("SELECT id FROM folders WHERE id = ? AND user_id = ?")
      .bind(input.folderId, user.id)
      .first();
    if (!folder) {
      return c.json({ error: "invalid_folder", message: "Folder not found" }, 400);
    }
  }

  const id = input.id ?? crypto.randomUUID();
  const now = new Date().toISOString();
  const dataJson = extractCipherDataJson(input);

  // Idempotent retry of an optimistic create: same client id from
  // the same user updates that cipher instead of duplicating it.
  if (input.id) {
    const existing = await c.env.DB.prepare(
      "SELECT * FROM ciphers WHERE id = ? AND user_id = ?",
    )
      .bind(id, user.id)
      .first<CipherRow>();
    if (existing) {
      await c.env.DB.prepare(
        "UPDATE ciphers SET folder_id = ?, type = ?, data_json = ?, favorite = ?, reprompt = ?, revision_date = ? WHERE id = ? AND user_id = ?",
      )
        .bind(
          input.folderId ?? null,
          input.type,
          dataJson,
          input.favorite ? 1 : 0,
          input.reprompt ?? 0,
          now,
          id,
          user.id,
        )
        .run();
      await c.env.DB.prepare(
        "UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?",
      )
        .bind(now, now, user.id)
        .run();
      const updated = await c.env.DB.prepare(
        "SELECT * FROM ciphers WHERE id = ? AND user_id = ?",
      )
        .bind(id, user.id)
        .first<CipherRow>();
      return c.json(serializeCipher(updated!), 200);
    }
  }

  const inserted = await insertCiphersBatchIfUnderQuota(
    c.env.DB,
    user.id,
    [
      {
        id,
        folderId: input.folderId ?? null,
        type: input.type,
        dataJson,
        favorite: input.favorite ? 1 : 0,
        reprompt: input.reprompt ?? 0,
        nowIso: now,
      },
    ],
    maxCiphers,
  );
  if (inserted === 0) {
    return c.json(
      { error: "quota_exceeded", message: "Cipher quota for this account has been reached" },
      403,
    );
  }

  await c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
    now,
    now,
    user.id,
  ).run();

  return c.json(
    serializeCipher({
      id,
      user_id: user.id,
      folder_id: input.folderId ?? null,
      type: input.type,
      data_json: dataJson,
      favorite: input.favorite ? 1 : 0,
      reprompt: input.reprompt ?? 0,
      deleted_at: null,
      revision_date: now,
      created_at: now,
    }),
    200,
  );
});

vaultRoutes.put("/api/ciphers/:id", async (c) => {
  const user = c.get("user");
  const cipherId = c.req.param("id");
  const parsed = cipherInputSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  const existing = await c.env.DB.prepare("SELECT * FROM ciphers WHERE id = ? AND user_id = ?")
    .bind(cipherId, user.id)
    .first<CipherRow>();
  if (!existing) return c.json({ error: "not_found" }, 404);

  const input = parsed.data;
  if (input.folderId) {
    const folder = await c.env.DB.prepare("SELECT id FROM folders WHERE id = ? AND user_id = ?")
      .bind(input.folderId, user.id)
      .first();
    if (!folder) {
      return c.json({ error: "invalid_folder", message: "Folder not found" }, 400);
    }
  }

  const now = new Date().toISOString();
  const dataJson = extractCipherDataJson(input);

  if (input.expectedRevisionDate) {
    if (existing.revision_date !== input.expectedRevisionDate) {
      return c.json(
        {
          error: "sync_conflict",
          message: "Cipher was modified on another device",
          serverRevisionDate: existing.revision_date,
          serverCipher: serializeCipher(existing),
        },
        409,
      );
    }

    const updated = await c.env.DB.prepare(
      `UPDATE ciphers
       SET folder_id = ?, type = ?, data_json = ?, favorite = ?, reprompt = ?, revision_date = ?
       WHERE id = ? AND user_id = ? AND revision_date = ?`,
    )
      .bind(
        input.folderId ?? null,
        input.type,
        dataJson,
        input.favorite ? 1 : 0,
        input.reprompt ?? 0,
        now,
        cipherId,
        user.id,
        input.expectedRevisionDate,
      )
      .run();

    if (d1Changes(updated) === 0) {
      const latest = await c.env.DB.prepare("SELECT * FROM ciphers WHERE id = ? AND user_id = ?")
        .bind(cipherId, user.id)
        .first<CipherRow>();
      if (!latest) return c.json({ error: "not_found" }, 404);
      return c.json(
        {
          error: "sync_conflict",
          message: "Cipher was modified on another device",
          serverRevisionDate: latest.revision_date,
          serverCipher: serializeCipher(latest),
        },
        409,
      );
    }

    await c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?")
      .bind(now, now, user.id)
      .run();
  } else {
    await c.env.DB.batch([
      c.env.DB.prepare(
        `UPDATE ciphers
         SET folder_id = ?, type = ?, data_json = ?, favorite = ?, reprompt = ?, revision_date = ?
         WHERE id = ? AND user_id = ?`,
      ).bind(
        input.folderId ?? null,
        input.type,
        dataJson,
        input.favorite ? 1 : 0,
        input.reprompt ?? 0,
        now,
        cipherId,
        user.id,
      ),
      c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
        now,
        now,
        user.id,
      ),
    ]);
  }

  return c.json(
    serializeCipher({
      ...existing,
      folder_id: input.folderId ?? null,
      type: input.type,
      data_json: dataJson,
      favorite: input.favorite ? 1 : 0,
      reprompt: input.reprompt ?? 0,
      revision_date: now,
    }),
  );
});

// Bitwarden Soft-Delete (move to Trash)
vaultRoutes.put("/api/ciphers/:id/delete", async (c) => {
  const user = c.get("user");
  const cipherId = c.req.param("id");
  const existing = await c.env.DB.prepare("SELECT id FROM ciphers WHERE id = ? AND user_id = ?")
    .bind(cipherId, user.id)
    .first();
  if (!existing) return c.json({ error: "not_found" }, 404);

  const now = new Date().toISOString();
  await c.env.DB.batch([
    c.env.DB.prepare(
      "UPDATE ciphers SET deleted_at = ?, revision_date = ? WHERE id = ? AND user_id = ?",
    ).bind(now, now, cipherId, user.id),
    c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
      now,
      now,
      user.id,
    ),
  ]);

  return c.body(null, 204);
});

// Bitwarden Restore from Trash
vaultRoutes.put("/api/ciphers/:id/restore", async (c) => {
  const user = c.get("user");
  const cipherId = c.req.param("id");
  const existing = await c.env.DB.prepare("SELECT * FROM ciphers WHERE id = ? AND user_id = ?")
    .bind(cipherId, user.id)
    .first<CipherRow>();
  if (!existing) return c.json({ error: "not_found" }, 404);

  const now = new Date().toISOString();
  await c.env.DB.batch([
    c.env.DB.prepare(
      "UPDATE ciphers SET deleted_at = NULL, revision_date = ? WHERE id = ? AND user_id = ?",
    ).bind(now, cipherId, user.id),
    c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
      now,
      now,
      user.id,
    ),
  ]);

  return c.json(serializeCipher({ ...existing, deleted_at: null, revision_date: now }));
});

// Bitwarden Hard-Delete
vaultRoutes.delete("/api/ciphers/:id", async (c) => {
  const user = c.get("user");
  const cipherId = c.req.param("id");
  const existing = await c.env.DB.prepare("SELECT id FROM ciphers WHERE id = ? AND user_id = ?")
    .bind(cipherId, user.id)
    .first();
  if (!existing) return c.json({ error: "not_found" }, 404);

  const now = new Date().toISOString();
  await c.env.DB.batch([
    c.env.DB.prepare("DELETE FROM ciphers WHERE id = ? AND user_id = ?").bind(cipherId, user.id),
    c.env.DB.prepare(
      "INSERT OR REPLACE INTO deleted_entities (user_id, entity_type, entity_id, deleted_at) VALUES (?, 'cipher', ?, ?)",
    ).bind(user.id, cipherId, now),
    c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
      now,
      now,
      user.id,
    ),
  ]);

  return c.body(null, 204);
});

// Bitwarden Batch Import (Folders + Ciphers + Relationships)
vaultRoutes.post("/api/ciphers/import", async (c) => {
  const user = c.get("user");
  const parsed = importVaultSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  // M-BE-7: at most N imports per user per day, and the import must fit
  // inside the per-user cipher quota (checked again below).
  const maxImportsPerDay = Math.max(
    1,
    parseIntOr(c.env.MAX_IMPORTS_PER_DAY, DEFAULT_MAX_IMPORTS_PER_DAY),
  );
  const importRl = await enforceUserRateLimit(
    c,
    "import",
    user.id,
    maxImportsPerDay,
    IMPORT_WINDOW_MS,
  );
  if (!importRl.allowed) {
    c.header("Retry-After", String(importRl.retryAfterSeconds));
    return c.json(
      { error: "too_many_requests", message: "Daily import limit reached. Try again tomorrow." },
      429,
    );
  }

  const { folders, ciphers, folderRelationships } = parsed.data;

  const maxCiphers = Math.max(
    1,
    parseIntOr(c.env.MAX_CIPHERS_PER_USER, DEFAULT_MAX_CIPHERS_PER_USER),
  );
  if ((await cipherCountForUser(c.env.DB, user.id)) + ciphers.length > maxCiphers) {
    return c.json(
      { error: "quota_exceeded", message: "Import would exceed the cipher quota for this account" },
      403,
    );
  }

  const now = new Date().toISOString();

  const createdFolderIds: string[] = [];
  const folderStatements: D1PreparedStatement[] = [];

  for (const folder of folders) {
    const folderId = crypto.randomUUID();
    createdFolderIds.push(folderId);
    folderStatements.push(
      c.env.DB.prepare(
        "INSERT INTO folders (id, user_id, name, revision_date, created_at) VALUES (?, ?, ?, ?, ?)",
      ).bind(folderId, user.id, folder.name, now, now),
    );
  }

  const cipherFolderMap = new Map<number, string>();
  for (const rel of folderRelationships) {
    const mappedFolderId = createdFolderIds[rel.value];
    if (mappedFolderId) {
      cipherFolderMap.set(rel.key, mappedFolderId);
    }
  }

  // Load existing folder IDs owned by user so chunked imports can reference pre-created folders safely
  const existingFoldersRes = await c.env.DB.prepare("SELECT id FROM folders WHERE user_id = ?")
    .bind(user.id)
    .all<{ id: string }>();
  const ownedFolderIds = new Set<string>([
    ...(existingFoldersRes.results ?? []).map((f) => f.id),
    ...createdFolderIds,
  ]);

  const cipherRows: CipherInsertRow[] = [];
  for (let i = 0; i < ciphers.length; i++) {
    const cipher = ciphers[i]!;
    const candidateFolder = cipherFolderMap.get(i) ?? cipher.folderId ?? null;
    const folderId = candidateFolder && ownedFolderIds.has(candidateFolder) ? candidateFolder : null;
    cipherRows.push({
      id: crypto.randomUUID(),
      folderId,
      type: cipher.type,
      dataJson: extractCipherDataJson(cipher),
      favorite: cipher.favorite ? 1 : 0,
      reprompt: cipher.reprompt ?? 0,
      nowIso: now,
    });
  }

  // Folders first (no quota on folders), then ciphers under the atomic
  // quota gate. The COUNT pre-check above is only a fast path.
  const BATCH_SIZE = 100;
  for (let i = 0; i < folderStatements.length; i += BATCH_SIZE) {
    await c.env.DB.batch(folderStatements.slice(i, i + BATCH_SIZE));
  }

  const inserted = await insertCiphersBatchIfUnderQuota(
    c.env.DB,
    user.id,
    cipherRows,
    maxCiphers,
  );

  if (inserted < cipherRows.length) {
    // Follow-up M-BE-8: a concurrent import/create consumed the quota
    // mid-import. D1 has no multi-statement transaction here, so roll
    // back what this import landed (rows land in order, so the first
    // `inserted` ids) plus the folders it created, and report the
    // shortfall instead of leaving a partial import behind.
    const rollback: D1PreparedStatement[] = [];
    for (let i = 0; i < inserted; i++) {
      rollback.push(
        c.env.DB.prepare("DELETE FROM ciphers WHERE id = ? AND user_id = ?").bind(
          cipherRows[i]!.id,
          user.id,
        ),
      );
    }
    for (const folderId of createdFolderIds) {
      rollback.push(
        c.env.DB.prepare("DELETE FROM folders WHERE id = ? AND user_id = ?").bind(folderId, user.id),
      );
    }
    for (let i = 0; i < rollback.length; i += BATCH_SIZE) {
      await c.env.DB.batch(rollback.slice(i, i + BATCH_SIZE));
    }
    return c.json(
      {
        error: "quota_exceeded",
        message: "Import would exceed the cipher quota for this account",
        importedCiphers: inserted,
      },
      403,
    );
  }

  await c.env.DB.prepare("UPDATE users SET revision_date = ?, updated_at = ? WHERE id = ?").bind(
    now,
    now,
    user.id,
  ).run();

  return c.json({
    ok: true,
    importedFolders: folders.length,
    importedCiphers: ciphers.length,
    revisionDate: now,
  });
});

// --- OpenVault R2 Encrypted Backups (per-user, H-BE-2) ---

vaultRoutes.post("/api/openvault/backup", async (c) => {
  const user = c.get("user");
  // Manual snapshots are throttled per user: each trigger writes a full
  // vault snapshot to R2 (H-BE-2 / M-BE-3).
  const rl = await enforceUserRateLimit(
    c,
    "backup_manual",
    user.id,
    MANUAL_BACKUP_MAX_PER_HOUR,
    MANUAL_BACKUP_WINDOW_MS,
  );
  if (!rl.allowed) {
    c.header("Retry-After", String(rl.retryAfterSeconds));
    return c.json(
      { error: "too_many_requests", message: "Too many manual backups. Try again later." },
      429,
    );
  }
  const result = await runEncryptedR2Backup(c.env, "manual", user.id);
  // Follow-up H-BE-2: say plainly what this snapshot is NOT. It is the
  // server-generated snapshot (vault material as the server already
  // stores it, NOT additionally encrypted with a user key — the server
  // cannot do that under zero-knowledge). For a backup the server cannot
  // read at all, use the client-encrypted upload below (spec §9.7,
  // docs/backup-encryption.md).
  return c.json(
    {
      ...result,
      encryption: "legacy-server-snapshot",
      warning:
        "This backup file is NOT additionally encrypted with a user key. Its confidentiality rests entirely on the R2 bucket staying private. For a backup the server cannot read, upload a client-encrypted backup instead (POST /api/openvault/backups/upload).",
    },
    200,
  );
});

vaultRoutes.get("/api/openvault/backups", async (c) => {
  const user = c.get("user");
  const items = await listR2Backups(c.env, user.id, 30);
  return c.json({ backups: items });
});

/**
 * Delete one backup file (either mode). POST with the key in the body,
 * mirroring backup download: the key must be inside the caller's own
 * `backups/<userId>/` prefix; anything else is a generic 404 (no
 * cross-user oracle). Authenticated session required by the route
 * middleware, same as listing backups.
 */
vaultRoutes.post("/api/openvault/backup/delete", async (c) => {
  const user = c.get("user");
  const body = (await c.req.json().catch(() => null)) as
    | { key?: unknown }
    | null;
  const key = typeof body?.key === "string" ? body.key : "";
  const prefix = `backups/${user.id}/`;
  if (!key.startsWith(prefix) || key.includes("..")) {
    return c.json({ error: "not_found" }, 404);
  }
  const existing = await c.env.BACKUPS.head(key);
  if (!existing) {
    return c.json({ error: "not_found" }, 404);
  }
  await c.env.BACKUPS.delete(key);
  return c.json({ ok: true });
});

type BoundedBackupReadResult =
  | { ok: true; bytes: Uint8Array }
  | { ok: false; status: 400 | 413; error: string; message: string };

/**
 * Reads a bounded binary request body and validates the OV BK v1
 * envelope header (magic "OVBK", version 1, suite 1 = AES-256-GCM).
 * The server never decrypts the envelope — it only checks the header so
 * a wrong-content upload is rejected instead of stored as a backup.
 */
async function readBoundedBackupEnvelope(
  request: Request,
  maxBytes: number,
): Promise<BoundedBackupReadResult> {
  const declaredLength = request.headers.get("Content-Length");
  if (declaredLength !== null) {
    const parsedLen = Number.parseInt(declaredLength, 10);
    if (Number.isFinite(parsedLen) && parsedLen > maxBytes) {
      return {
        ok: false,
        status: 413,
        error: "payload_too_large",
        message: `Payload exceeds maximum allowed size (${maxBytes} bytes)`,
      };
    }
  }
  const body = request.body;
  if (!body) {
    return { ok: false, status: 400, error: "missing_body", message: "Binary OV BK envelope body is required" };
  }
  const reader = body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (!value || value.byteLength === 0) continue;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel("Exceeded maximum allowed size");
        return {
          ok: false,
          status: 413,
          error: "payload_too_large",
          message: `Payload exceeds maximum allowed size (${maxBytes} bytes)`,
        };
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const combined = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    combined.set(chunk, offset);
    offset += chunk.byteLength;
  }
  if (
    combined.byteLength < 34 ||
    combined[0] !== 0x4f || // O
    combined[1] !== 0x56 || // V
    combined[2] !== 0x42 || // B
    combined[3] !== 0x4b || // K
    combined[4] !== 0x01 || // Version 1
    combined[5] !== 0x01 // Suite 1 (AES-256-GCM)
  ) {
    return {
      ok: false,
      status: 400,
      error: "invalid_backup_envelope",
      message: "Expected valid OV BK v1 binary envelope",
    };
  }
  return { ok: true, bytes: combined };
}

/**
 * Upload a client-encrypted backup (follow-up to H-BE-2, spec §9.7,
 * docs/backup-encryption.md).
 *
 * The client encrypts its own snapshot with a dedicated backup key
 * (`encryptBackupPayload` in crypto-core) and uploads only the opaque
 * OV BK v1 envelope. The server stores the blob and the key fingerprint
 * from the `X-Backup-Key-Fingerprint` header (SHA-256 hex of the backup
 * key — it identifies the key, it cannot decrypt anything). The server
 * NEVER receives the backup key. Uploads share the manual-backup budget
 * (5/hour/user) with the legacy snapshot endpoint.
 */
vaultRoutes.post("/api/openvault/backups/upload", async (c) => {
  const user = c.get("user");
  const rl = await enforceUserRateLimit(
    c,
    "backup_manual",
    user.id,
    MANUAL_BACKUP_MAX_PER_HOUR,
    MANUAL_BACKUP_WINDOW_MS,
  );
  if (!rl.allowed) {
    c.header("Retry-After", String(rl.retryAfterSeconds));
    return c.json(
      { error: "too_many_requests", message: "Too many manual backups. Try again later." },
      429,
    );
  }

  const keyFingerprint = c.req.header("X-Backup-Key-Fingerprint") ?? "";
  if (!/^[0-9a-f]{64}$/.test(keyFingerprint)) {
    return c.json(
      {
        error: "validation_error",
        message: "X-Backup-Key-Fingerprint header must be a lowercase SHA-256 hex digest",
      },
      400,
    );
  }

  const maxBytes = Math.max(
    1024,
    parseIntOr(c.env.MAX_CLIENT_BACKUP_BYTES, DEFAULT_MAX_CLIENT_BACKUP_BYTES),
  );
  const read = await readBoundedBackupEnvelope(c.req.raw, maxBytes);
  if (!read.ok) {
    return c.json({ error: read.error, message: read.message }, read.status);
  }

  const result = await uploadClientEncryptedBackup(c.env, user.id, read.bytes, keyFingerprint);
  return c.json(result, 201);
});

/**
 * Download a backup file (either mode). POST, not GET, on purpose:
 * downloading is a sensitive bulk export (M-CR-3), so it requires
 * step-up re-authentication with the master password hash — and a hash
 * must NEVER travel in a URL or query string. The R2 key must be inside
 * the caller's own `backups/<userId>/` prefix; anything else is a
 * generic 404 (no cross-user oracle). Wrong-password guesses are
 * rate-limited exactly like the Safe reset endpoint.
 */
vaultRoutes.post("/api/openvault/backup/download", async (c) => {
  const user = c.get("user");
  const parsed = backupDownloadSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  const prefix = `backups/${user.id}/`;
  if (!parsed.data.key.startsWith(prefix) || parsed.data.key.includes("..")) {
    return c.json({ error: "not_found" }, 404);
  }

  const ip = getClientIp(c.req.raw.headers);
  const rlKey = await makeRateLimitKey("backup_download", ip, user.id);
  const rl = await checkRateLimit(c.env.DB, rlKey);
  if (!rl.allowed) {
    c.header("Retry-After", String(rl.retryAfterSeconds));
    return c.json(
      {
        error: "rate_limited",
        message: `Too many backup download attempts. Try again in ${rl.retryAfterSeconds}s`,
      },
      429,
    );
  }

  const valid = await verifyServerPassword(
    parsed.data.masterPasswordHash,
    user.master_password_hash,
    user.password_salt,
    c.env.PASSWORD_PEPPER,
    user.server_kdf_iterations,
  );
  if (!valid) {
    await recordFailedAttempt(c.env.DB, rlKey);
    return c.json(
      { error: "invalid_password", message: "Master Password is incorrect" },
      400,
    );
  }
  await clearRateLimit(c.env.DB, rlKey);

  const object = await c.env.BACKUPS.get(parsed.data.key);
  if (!object) {
    return c.json({ error: "not_found" }, 404);
  }

  return new Response(object.body, {
    status: 200,
    headers: {
      "Content-Type": parsed.data.key.endsWith(".ovbk")
        ? "application/octet-stream"
        : "application/json; charset=utf-8",
      "Content-Length": String(object.size),
      "Cache-Control": "no-store, no-cache, must-revalidate, private",
      "X-Content-Type-Options": "nosniff",
    },
  });
});
