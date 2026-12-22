import { Hono } from "hono";
import type { AppEnv } from "../env.js";
import { requireAuth, type AuthVariables } from "../middleware/auth.js";
import {
  safeFolderCreateSchema,
  safeFolderUpdateSchema,
  safeLabelCreateSchema,
  safeLabelUpdateSchema,
  safePreferencesUpdateSchema,
  safeItemCreateSchema,
  safeItemUpdateSchema,
  safePasscodeUpdateSchema,
  safeRecoveryKeyUpdateSchema,
  safeRecoverSchema,
  safeResetSchema,
  safeSettingsPatchSchema,
  safeSetupSchema,
  safeUnlockAttemptSchema,
  safeWrapperDeleteSchema,
  safeWrapperKindSchema,
  safeWrapperUpdateSchema,
} from "../schemas/safe.js";
import { getClientIp } from "../security/client-ip.js";
import { validateNewKdfConfig } from "../security/kdf.js";
import { sha256Hex, verifyServerPassword } from "../security/password.js";
import {
  checkRateLimit,
  clearRateLimit,
  makeRateLimitKey,
  recordFailedAttempt,
} from "../security/rate-limit.js";

export const SAFE_COOLDOWN_AFTER_FAILS = 5;
export const SAFE_COOLDOWN_MS = 15 * 60 * 1000;
export const SAFE_MAX_TOTAL_FAILS = 15;
export const OVSF_OVERHEAD_MARGIN = 64;
const OVSF_MIN_BYTES = 34;

export interface SafeConfigRow {
  user_id: string;
  version: number;
  kdf_type: number;
  kdf_iterations: number;
  kdf_memory: number | null;
  kdf_parallelism: number | null;
  passcode_salt: string;
  passcode_encrypted_safe_key: string;
  // Follow-up H-BE-4 (spec §9.6): SHA-256 hex of the client-derived PIN
  // verifier. NULL = legacy config with no verifier (unlock-attempt still
  // accepts client-reported `success` there). Non-NULL = the server
  // decides success/failure from the verifier and never hands the
  // wrapped key out via GET /safe/config.
  pin_verifier_hash: string | null;
  // Which secret kind wraps the Safe key ('pin' | 'passphrase').
  // NULL = legacy config predating the metadata: clients must treat
  // it as unknown, never guess. UX metadata only (migration 0008).
  credential_type: string | null;
  recovery_salt: string;
  recovery_kdf_iterations: number;
  recovery_encrypted_safe_key: string;
  auto_lock_minutes: number;
  failed_attempts: number;
  locked_until: number | null;
  recovery_required: number;
  revision_date: string;
  created_at: string;
  updated_at: string;
}

export interface SafeWrapperRow {
  user_id: string;
  kind: string;
  kdf_type: number;
  kdf_iterations: number;
  kdf_memory: number | null;
  kdf_parallelism: number | null;
  salt: string;
  encrypted_safe_key: string;
  verifier_hash: string;
  created_at: string;
  updated_at: string;
}

type SafeWrapperKind = "master" | "pin";

interface SafeWrapperInput {
  kdfType: number;
  kdfIterations: number;
  kdfMemory?: number | null;
  kdfParallelism?: number | null;
  salt: string;
  encryptedSafeKey: string;
  verifierHash: string;
}

export interface SafeFolderRow {
  id: string;
  user_id: string;
  encrypted_metadata: string;
  revision_date: string;
  created_at: string;
  updated_at: string;
}

export type SafeLabelRow = SafeFolderRow;

export interface SafeItemRow {
  id: string;
  user_id: string;
  status: string;
  category: string;
  encrypted_metadata: string;
  r2_blob_key: string;
  r2_thumb_key: string | null;
  blob_size_bytes: number;
  thumb_size_bytes: number;
  blob_sha256: string | null;
  favorite: number;
  deleted_at: string | null;
  revision_date: string;
  created_at: string;
  updated_at: string;
}

function parseIntOr(value: string | undefined, fallback: number): number {
  const n = Number.parseInt(value ?? "", 10);
  return Number.isFinite(n) ? n : fallback;
}

// KDF floors for Vault+ (H-BE-4 / M-BE-6): new setups and passcode changes
// must meet the same floors as new accounts — Argon2id t>=3 / m>=64 MiB,
// PBKDF2 >= 600k. Legacy configs already stored keep working.
function validateSafeKdfBounds(
  kdfType: number,
  kdfIterations: number,
  kdfMemory: number | null | undefined,
  kdfParallelism: number | null | undefined,
): string | null {
  return validateNewKdfConfig(kdfType, kdfIterations, kdfMemory, kdfParallelism);
}

const DEFAULT_MAX_SAFE_BYTES_PER_USER = 10 * 1024 * 1024 * 1024; // 10 GiB total per user

/** Constant-time comparison of two hex strings (same pattern as verifyServerPassword). */
async function timingSafeEqualHex(a: string, b: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const [da, db] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(a)),
    crypto.subtle.digest("SHA-256", encoder.encode(b)),
  ]);
  return crypto.subtle.timingSafeEqual(da, db);
}

function d1ChangesOf(result: unknown): number {
  const changes = (result as { meta?: { changes?: number } } | null)?.meta?.changes;
  return typeof changes === "number" ? changes : 0;
}

/** Non-empty expected revision = conditional write; absent/null/'' = legacy. */
function expectedRevisionOf(value: string | null | undefined): string | null {
  return typeof value === "string" && value.length > 0 ? value : null;
}

/**
 * 409 body for a stale expected revision. Carries the current
 * revisionDate + encrypted metadata (CipherString only — the server
 * never holds plaintext) so the client outbox can rebase and retry.
 */
function revisionConflictBody(row: {
  revision_date: string;
  encrypted_metadata: string;
}) {
  return {
    error: "sync_conflict",
    message: "Modified on another device",
    revisionDate: row.revision_date,
    serverRevisionDate: row.revision_date,
    encryptedMetadata: row.encrypted_metadata,
  };
}

/**
 * Atomically records ONE failed Vault+ PIN attempt (follow-up H-BE-4 /
 * M-BE-8). A single conditional UPDATE increments the counter and derives
 * cooldown / recovery lockout from the OLD counter value, so two parallel
 * failures can no longer both read the same count and both write the same
 * incremented value (lost update). The UPDATE only fires while the config
 * is not already recovery-locked and not cooling down — callers check
 * those states first and re-check the returned row. Returns the fresh row.
 */
async function recordSafePinFailure(
  db: D1Database,
  userId: string,
  nowMs: number,
  nowIso: string,
  ipHash: string,
  userAgent: string,
): Promise<{ updated: boolean; row: SafeConfigRow | null }> {
  const nextLockedUntil = nowMs + SAFE_COOLDOWN_MS;
  const updateRes = await db
    .prepare(
      `UPDATE personal_safe_configs
       SET failed_attempts = failed_attempts + 1,
           locked_until = CASE
             WHEN failed_attempts + 1 >= ? THEN NULL
             WHEN (failed_attempts + 1) % ? = 0 THEN ?
             ELSE locked_until END,
           recovery_required = CASE WHEN failed_attempts + 1 >= ? THEN 1 ELSE recovery_required END,
           updated_at = ?
       WHERE user_id = ? AND recovery_required = 0
         AND (locked_until IS NULL OR locked_until <= ?)`,
    )
    .bind(
      SAFE_MAX_TOTAL_FAILS,
      SAFE_COOLDOWN_AFTER_FAILS,
      nextLockedUntil,
      SAFE_MAX_TOTAL_FAILS,
      nowIso,
      userId,
      nowMs,
    )
    .run();

  if (d1ChangesOf(updateRes) === 0) {
    return { updated: false, row: null };
  }

  const row = await db
    .prepare("SELECT * FROM personal_safe_configs WHERE user_id = ?")
    .bind(userId)
    .first<SafeConfigRow>();
  if (!row) {
    return { updated: false, row: null };
  }

  const hitCooldown =
    row.recovery_required === 0 &&
    row.failed_attempts % SAFE_COOLDOWN_AFTER_FAILS === 0 &&
    row.locked_until !== null &&
    row.locked_until > nowMs;
  if (row.recovery_required === 1 || hitCooldown) {
    await db
      .prepare(
        "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
      )
      .bind(
        crypto.randomUUID(),
        userId,
        row.recovery_required === 1 ? "safe_recovery_lockout" : "safe_pin_cooldown",
        ipHash,
        userAgent,
        nowIso,
      )
      .run();
  }
  return { updated: true, row };
}

/**
 * Atomically resets the Vault+ PIN counters on a verified success. The
 * conditional UPDATE only fires while the config is not recovery-locked
 * and not cooling down; returns the number of rows changed (0 = a
 * concurrent request already locked the config — the caller re-reads
 * and answers 423/429 instead of trusting its stale read).
 */
async function resetSafePinCounters(
  db: D1Database,
  userId: string,
  nowMs: number,
  nowIso: string,
): Promise<number> {
  const res = await db
    .prepare(
      `UPDATE personal_safe_configs
       SET failed_attempts = 0, locked_until = NULL, updated_at = ?
       WHERE user_id = ? AND recovery_required = 0
         AND (locked_until IS NULL OR locked_until <= ?)`,
    )
    .bind(nowIso, userId, nowMs)
    .run();
  return d1ChangesOf(res);
}

export interface SafeUploadFinalizeInput {
  itemId: string;
  userId: string;
  kind: "blob" | "thumb";
  /** Size of the just-uploaded object (bytes). */
  newSizeBytes: number;
  /** Blob SHA-256 (blob uploads only). */
  sha256?: string;
  /** R2 thumb key (thumbnail uploads only). */
  r2ThumbKey?: string;
  /**
   * Versioned R2 blob key (blob uploads with an expected revision
   * only): the DB row switches to this key atomically with the
   * revision check, so a conflict never overwrites the live object.
   */
  r2BlobKey?: string;
  /**
   * Optimistic-concurrency guard (blob uploads only): finalize only
   * if the stored revision_date still equals this value.
   */
  expectedRevisionDate?: string;
  maxBytes: number;
  nowIso: string;
}

/**
 * Atomically finalises a Safe blob/thumbnail upload under the per-user
 * storage quota (follow-up to M-BE-8). The pre-check in the route handler
 * is only a fast path: two concurrent uploads can both pass it when one
 * slot of quota is left. This conditional UPDATE is the real enforcement
 * — it only applies when the user's TOTAL usage after replacing the old
 * object size is still within quota, and the affected-row count is the
 * decision. Returns false when the quota was exceeded (the caller must
 * then delete the just-uploaded R2 object and answer 413).
 */
export async function tryFinalizeSafeUpload(
  db: D1Database,
  input: SafeUploadFinalizeInput,
): Promise<boolean> {
  let res;
  if (input.kind === "blob") {
    res = await db
      .prepare(
        `UPDATE personal_safe_items
         SET status = 'ready', r2_blob_key = COALESCE(?, r2_blob_key),
             blob_size_bytes = ?, blob_sha256 = ?, revision_date = ?, updated_at = ?
         WHERE id = ? AND user_id = ?
           AND deleted_at IS NULL
           AND (? IS NULL OR revision_date = ?)
           AND (SELECT COALESCE(SUM(blob_size_bytes + thumb_size_bytes), 0)
                FROM personal_safe_items WHERE user_id = ? AND deleted_at IS NULL)
             - CASE WHEN status = 'ready' THEN blob_size_bytes ELSE 0 END
             + ? <= ?`,
      )
      .bind(
        input.r2BlobKey ?? null,
        input.newSizeBytes,
        input.sha256 ?? null,
        input.nowIso,
        input.nowIso,
        input.itemId,
        input.userId,
        input.expectedRevisionDate ?? null,
        input.expectedRevisionDate ?? null,
        input.userId,
        input.newSizeBytes,
        input.maxBytes,
      )
      .run();
  } else {
    res = await db
      .prepare(
        `UPDATE personal_safe_items
         SET r2_thumb_key = ?, thumb_size_bytes = ?, revision_date = ?, updated_at = ?
         WHERE id = ? AND user_id = ?
           AND deleted_at IS NULL
           AND (SELECT COALESCE(SUM(blob_size_bytes + thumb_size_bytes), 0)
                FROM personal_safe_items WHERE user_id = ? AND deleted_at IS NULL)
             - thumb_size_bytes + ? <= ?`,
      )
      .bind(
        input.r2ThumbKey ?? null,
        input.newSizeBytes,
        input.nowIso,
        input.nowIso,
        input.itemId,
        input.userId,
        input.userId,
        input.newSizeBytes,
        input.maxBytes,
      )
      .run();
  }
  return d1ChangesOf(res) > 0;
}

async function safeUsageBytes(db: D1Database, userId: string): Promise<number> {
  const row = await db
    .prepare(
      "SELECT COALESCE(SUM(blob_size_bytes + thumb_size_bytes), 0) AS used_bytes FROM personal_safe_items WHERE user_id = ? AND deleted_at IS NULL",
    )
    .bind(userId)
    .first<{ used_bytes: number }>();
  return Number(row?.used_bytes ?? 0);
}

async function fetchSafeWrappers(
  db: D1Database,
  userId: string,
): Promise<SafeWrapperRow[]> {
  const res = await db
    .prepare("SELECT * FROM personal_safe_wrappers WHERE user_id = ?")
    .bind(userId)
    .all<SafeWrapperRow>();
  return res.results ?? [];
}

function wrapperUpsertStatement(
  db: D1Database,
  userId: string,
  kind: SafeWrapperKind,
  w: SafeWrapperInput,
  now: string,
) {
  return db
    .prepare(
      `INSERT INTO personal_safe_wrappers (
         user_id, kind, kdf_type, kdf_iterations, kdf_memory,
         kdf_parallelism, salt, encrypted_safe_key, verifier_hash,
         created_at, updated_at
       ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT(user_id, kind) DO UPDATE SET
         kdf_type = excluded.kdf_type,
         kdf_iterations = excluded.kdf_iterations,
         kdf_memory = excluded.kdf_memory,
         kdf_parallelism = excluded.kdf_parallelism,
         salt = excluded.salt,
         encrypted_safe_key = excluded.encrypted_safe_key,
         verifier_hash = excluded.verifier_hash,
         updated_at = excluded.updated_at`,
    )
    .bind(
      userId,
      kind,
      w.kdfType,
      w.kdfIterations,
      w.kdfType === 1 ? (w.kdfMemory ?? 64) : null,
      w.kdfType === 1 ? (w.kdfParallelism ?? 4) : null,
      w.salt,
      w.encryptedSafeKey,
      w.verifierHash,
      now,
      now,
    );
}

/** Statements replacing the whole wrapper set (passcode/recover). */
function wrapperReplaceStatements(
  db: D1Database,
  userId: string,
  wrappers: { master?: SafeWrapperInput; pin?: SafeWrapperInput } | undefined,
  now: string,
) {
  const stmts = [
    db.prepare("DELETE FROM personal_safe_wrappers WHERE user_id = ?").bind(userId),
  ];
  if (wrappers?.master) {
    stmts.push(wrapperUpsertStatement(db, userId, "master", wrappers.master, now));
  }
  if (wrappers?.pin) {
    stmts.push(wrapperUpsertStatement(db, userId, "pin", wrappers.pin, now));
  }
  return stmts;
}

function validateWrapperKdfBounds(
  wrappers: { master?: SafeWrapperInput; pin?: SafeWrapperInput } | undefined,
): string | null {
  for (const w of [wrappers?.master, wrappers?.pin]) {
    if (!w) continue;
    const err = validateSafeKdfBounds(
      w.kdfType,
      w.kdfIterations,
      w.kdfMemory,
      w.kdfParallelism,
    );
    if (err) return err;
  }
  return null;
}

function serializeWrapper(row: SafeWrapperRow | undefined, isLockedOut: boolean) {
  if (!row) return null;
  return {
    kdfType: row.kdf_type,
    kdfIterations: row.kdf_iterations,
    kdfMemory: row.kdf_memory,
    kdfParallelism: row.kdf_parallelism,
    salt: isLockedOut ? null : row.salt,
    encryptedSafeKey: null,
    verifierEnabled: true,
  };
}

function serializeSafeConfig(
  row: SafeConfigRow,
  usage: { usedBytes: number; itemCount: number },
  limits: { maxFileBytes: number; maxThumbBytes: number },
  nowMs = Date.now(),
  wrappers: SafeWrapperRow[] = [],
) {
  const isCoolingDown = row.locked_until !== null && row.locked_until > nowMs;
  const recoveryRequired = row.recovery_required === 1;
  // Follow-up H-BE-4: for verifier-enabled configs the wrapped key is
  // NEVER returned by GET /safe/config — it is only returned by a
  // successful POST /safe/unlock-attempt that proved the PIN. Otherwise
  // any JWT holder could fetch the wrapped key and brute-force the PIN
  // offline, bypassing the server lockout entirely (the original hole).
  // Legacy configs (no verifier) keep the old behaviour so old clients
  // keep working until they upgrade via a passcode change.
  const pinVerifierEnabled = row.pin_verifier_hash !== null && row.pin_verifier_hash !== undefined;
  const isLockedOut = isCoolingDown || recoveryRequired;
  const withholdPasscodeKey = isLockedOut || pinVerifierEnabled;

  return {
    initialized: true,
    version: row.version,
    kdfType: row.kdf_type,
    kdfIterations: row.kdf_iterations,
    kdfMemory: row.kdf_memory,
    kdfParallelism: row.kdf_parallelism,
    // Keep passcodeSalt available when verifier mode is active (unless locked out)
    // so fresh devices/sessions can derive the PIN verifier; the wrapped Safe key
    // itself remains withheld until POST /safe/unlock-attempt succeeds.
    passcodeSalt: isLockedOut ? null : row.passcode_salt,
    passcodeEncryptedSafeKey: withholdPasscodeKey ? null : row.passcode_encrypted_safe_key,
    pinVerifierEnabled,
    // Dual wrappers (migration 0009): salt + KDF params are public
    // (needed to derive the verifier); the wrapped key itself is
    // NEVER returned here — unlock-attempt releases it after the
    // verifier proves the secret. Salt is withheld while locked
    // out, exactly like passcodeSalt.
    hasMasterWrapper: wrappers.some((w) => w.kind === "master"),
    hasPinWrapper: wrappers.some((w) => w.kind === "pin"),
    wrappers: {
      master: serializeWrapper(wrappers.find((w) => w.kind === "master"), isLockedOut),
      pin: serializeWrapper(wrappers.find((w) => w.kind === "pin"), isLockedOut),
    },
    credentialType:
      row.credential_type === "pin" || row.credential_type === "passphrase"
        ? row.credential_type
        : null,
    recoverySalt: row.recovery_salt,
    recoveryKdfIterations: row.recovery_kdf_iterations,
    recoveryEncryptedSafeKey: row.recovery_encrypted_safe_key,
    autoLockMinutes: row.auto_lock_minutes,
    failedAttempts: row.failed_attempts,
    lockedUntilMs: isCoolingDown ? row.locked_until : null,
    recoveryRequired,
    usedBytes: usage.usedBytes,
    itemCount: usage.itemCount,
    maxFileBytes: limits.maxFileBytes,
    maxThumbBytes: limits.maxThumbBytes,
    revisionDate: row.revision_date,
  };
}

export function serializeSafeFolder(row: SafeFolderRow) {
  return {
    id: row.id,
    encryptedMetadata: row.encrypted_metadata,
    revisionDate: row.revision_date,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export const serializeSafeLabel = serializeSafeFolder;

export function serializeSafeItem(row: SafeItemRow) {
  return {
    id: row.id,
    status: row.status,
    category: row.category,
    encryptedMetadata: row.encrypted_metadata,
    hasThumbnail: Boolean(row.r2_thumb_key),
    blobSizeBytes: row.blob_size_bytes,
    thumbSizeBytes: row.thumb_size_bytes,
    blobSha256: row.blob_sha256,
    favorite: row.favorite === 1,
    deletedAt: row.deleted_at,
    revisionDate: row.revision_date,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function isValidOvsfHeader(bytes: Uint8Array): boolean {
  if (bytes.byteLength < OVSF_MIN_BYTES) return false;
  return (
    bytes[0] === 0x4f && // O
    bytes[1] === 0x56 && // V
    bytes[2] === 0x53 && // S
    bytes[3] === 0x46 && // F
    bytes[4] === 0x01 && // Version 1
    bytes[5] === 0x01 // Suite 1 (AES-256-GCM)
  );
}

type StreamReadResult =
  | { ok: true; bytes: Uint8Array; sha256: string }
  | { ok: false; status: 400 | 413; error: string; message: string };

async function readBoundedOvsfBody(
  request: Request,
  maxBytes: number,
): Promise<StreamReadResult> {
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
    return {
      ok: false,
      status: 400,
      error: "missing_body",
      message: "Binary OVSF body is required",
    };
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

  if (!isValidOvsfHeader(combined)) {
    return {
      ok: false,
      status: 400,
      error: "invalid_ovsf_envelope",
      message: "Expected valid OVSF v1 binary envelope",
    };
  }

  const digest = await crypto.subtle.digest("SHA-256", combined);
  const sha256 = Array.from(new Uint8Array(digest), (b) =>
    b.toString(16).padStart(2, "0"),
  ).join("");

  return { ok: true, bytes: combined, sha256 };
}

/**
 * Vault+ trash / stale-pending prune (daily cron 03:00 UTC).
 * Boundary semantics: a trashed item is pruned only when
 * deleted_at < now - retention (strictly older than the retention
 * window, default 30 days). An item deleted exactly 30 days ago is
 * RETAINED until the next run after that instant; likewise stale
 * pending uploads use created_at < now - 24h. Ready, non-deleted
 * (including restored) items are never touched by either rule.
 */
export async function pruneExpiredSafeItems(
  env: AppEnv,
  now = new Date(),
): Promise<{ prunedPending: number; prunedTrash: number }> {
  const retentionDays = Math.max(
    1,
    parseIntOr(env.SAFE_TRASH_RETENTION_DAYS, 30),
  );
  const trashCutoff = new Date(
    now.getTime() - retentionDays * 24 * 60 * 60 * 1000,
  ).toISOString();
  const pendingCutoff = new Date(
    now.getTime() - 24 * 60 * 60 * 1000,
  ).toISOString();

  const [stalePendingRes, expiredTrashRes] = await Promise.all([
    env.DB.prepare(
      "SELECT id, r2_blob_key, r2_thumb_key FROM personal_safe_items WHERE status = 'pending' AND created_at < ?",
    )
      .bind(pendingCutoff)
      .all<{ id: string; r2_blob_key: string; r2_thumb_key: string | null }>(),
    env.DB.prepare(
      "SELECT id, r2_blob_key, r2_thumb_key FROM personal_safe_items WHERE deleted_at IS NOT NULL AND deleted_at < ?",
    )
      .bind(trashCutoff)
      .all<{ id: string; r2_blob_key: string; r2_thumb_key: string | null }>(),
  ]);

  const stalePending = stalePendingRes.results ?? [];
  const expiredTrash = expiredTrashRes.results ?? [];
  const allToDelete = [...stalePending, ...expiredTrash];

  if (allToDelete.length === 0) {
    return { prunedPending: 0, prunedTrash: 0 };
  }

  const r2Keys: string[] = [];
  for (const item of allToDelete) {
    r2Keys.push(item.r2_blob_key);
    if (item.r2_thumb_key) r2Keys.push(item.r2_thumb_key);
  }

  for (let i = 0; i < r2Keys.length; i += 100) {
    await env.SAFE_FILES.delete(r2Keys.slice(i, i + 100));
  }

  const statements = allToDelete.map((item) =>
    env.DB.prepare("DELETE FROM personal_safe_items WHERE id = ?").bind(item.id),
  );
  for (let i = 0; i < statements.length; i += 100) {
    await env.DB.batch(statements.slice(i, i + 100));
  }

  return {
    prunedPending: stalePending.length,
    prunedTrash: expiredTrash.length,
  };
}

export const safeRoutes = new Hono<{
  Bindings: AppEnv;
  Variables: AuthVariables;
}>();

safeRoutes.use("/api/openvault/safe/*", requireAuth);
safeRoutes.use("/api/openvault/storage", requireAuth);

// Real per-user server storage usage for the Home widget.
// - documentsBytes: Vault+ encrypted blobs + thumbnails stored in R2
//   (status='ready', including trashed items whose objects still exist
//   in R2 until the prune job removes them) plus their encrypted
//   metadata rows in D1.
// - vaultBytes: encrypted cipher payloads (ciphers.data_json) and
//   encrypted folder names stored in D1, including trashed ciphers
//   that still occupy rows until the trash retention prune.
// - backupsBytes: every backup object under backups/<userId>/ in R2
//   (server snapshots + client-encrypted .ovbk uploads), summed from
//   the actual R2 object sizes across all list pages.
// Shared system objects (security directories, phishing list) are
// not per-user data and are excluded.
// Byte counts are measured from the stored data itself
// (LENGTH(CAST(x AS BLOB)) = UTF-8 byte length), never estimated.
safeRoutes.get("/api/openvault/storage", async (c) => {
  const user = c.get("user");
  const documentsQuotaBytes = parseIntOr(
    c.env.MAX_SAFE_BYTES_PER_USER,
    DEFAULT_MAX_SAFE_BYTES_PER_USER,
  );

  const backupsUsage = (async () => {
    let bytes = 0;
    let count = 0;
    let cursor: string | undefined;
    do {
      const listed = await c.env.BACKUPS.list({
        prefix: `backups/${user.id}/`,
        limit: 1000,
        cursor,
      });
      for (const obj of listed.objects) {
        bytes += obj.size;
        count += 1;
      }
      cursor = listed.truncated ? listed.cursor : undefined;
    } while (cursor);
    return { bytes, count };
  })();

  const [backups, documentsRow, vaultRow, foldersRow, safeFoldersRow] =
    await Promise.all([
    backupsUsage,
    c.env.DB.prepare(
      `SELECT
         COALESCE(SUM(blob_size_bytes + thumb_size_bytes), 0) AS r2_bytes,
         COALESCE(SUM(LENGTH(CAST(encrypted_metadata AS BLOB))), 0) AS metadata_bytes,
         COALESCE(SUM(CASE WHEN deleted_at IS NULL THEN 1 ELSE 0 END), 0) AS item_count
       FROM personal_safe_items
       WHERE user_id = ? AND status = 'ready'`,
    )
      .bind(user.id)
      .first<{ r2_bytes: number; metadata_bytes: number; item_count: number }>(),
    c.env.DB.prepare(
      `SELECT
         COALESCE(SUM(LENGTH(CAST(data_json AS BLOB))), 0) AS cipher_bytes,
         COALESCE(SUM(CASE WHEN deleted_at IS NULL THEN 1 ELSE 0 END), 0) AS item_count
       FROM ciphers
       WHERE user_id = ?`,
    )
      .bind(user.id)
      .first<{ cipher_bytes: number; item_count: number }>(),
    c.env.DB.prepare(
      `SELECT COALESCE(SUM(LENGTH(CAST(name AS BLOB))), 0) AS folder_bytes
       FROM folders
       WHERE user_id = ?`,
    )
      .bind(user.id)
      .first<{ folder_bytes: number }>(),
      c.env.DB.prepare(
        `SELECT
           (SELECT COALESCE(SUM(LENGTH(CAST(encrypted_metadata AS BLOB))), 0)
              FROM personal_safe_folders WHERE user_id = ?) +
           (SELECT COALESCE(SUM(LENGTH(CAST(encrypted_metadata AS BLOB))), 0)
              FROM personal_safe_labels WHERE user_id = ?) +
           (SELECT COALESCE(SUM(LENGTH(CAST(encrypted_metadata AS BLOB))), 0)
              FROM personal_safe_preferences WHERE user_id = ?)
           AS folder_bytes`,
      )
        .bind(user.id, user.id, user.id)
        .first<{ folder_bytes: number }>(),
    ]);

  const documentsR2Bytes = Number(documentsRow?.r2_bytes ?? 0);
  const documentsBytes =
    documentsR2Bytes +
    Number(documentsRow?.metadata_bytes ?? 0) +
    Number(safeFoldersRow?.folder_bytes ?? 0);
  const vaultBytes =
    Number(vaultRow?.cipher_bytes ?? 0) + Number(foldersRow?.folder_bytes ?? 0);

  return c.json({
    totalBytes: documentsBytes + vaultBytes + backups.bytes,
    documentsBytes,
    documentsR2Bytes,
    documentCount: Number(documentsRow?.item_count ?? 0),
    documentsQuotaBytes,
    vaultBytes,
    vaultItemCount: Number(vaultRow?.item_count ?? 0),
    backupsBytes: backups.bytes,
    backupCount: backups.count,
  });
});

safeRoutes.get("/api/openvault/safe/config", async (c) => {
  const user = c.get("user");
  const maxFileBytes = parseIntOr(c.env.SAFE_MAX_FILE_BYTES, 5 * 1024 * 1024);
  const maxThumbBytes = parseIntOr(c.env.SAFE_MAX_THUMB_BYTES, 128 * 1024);

  const row = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first<SafeConfigRow>();

  if (!row) {
    return c.json({
      initialized: false,
      maxFileBytes,
      maxThumbBytes,
    });
  }

  const usageRow = await c.env.DB.prepare(
    "SELECT COALESCE(SUM(blob_size_bytes + thumb_size_bytes), 0) AS used_bytes, COUNT(*) AS item_count FROM personal_safe_items WHERE user_id = ? AND status = 'ready'",
  )
    .bind(user.id)
    .first<{ used_bytes: number; item_count: number }>();
  const wrappers = await fetchSafeWrappers(c.env.DB, user.id);

  return c.json(
    serializeSafeConfig(
      row,
      {
        usedBytes: Number(usageRow?.used_bytes ?? 0),
        itemCount: Number(usageRow?.item_count ?? 0),
      },
      { maxFileBytes, maxThumbBytes },
      Date.now(),
      wrappers,
    ),
  );
});

safeRoutes.post("/api/openvault/safe/setup", async (c) => {
  const user = c.get("user");
  const maxFileBytes = parseIntOr(c.env.SAFE_MAX_FILE_BYTES, 5 * 1024 * 1024);
  const maxThumbBytes = parseIntOr(c.env.SAFE_MAX_THUMB_BYTES, 128 * 1024);

  const parsed = safeSetupSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const data = parsed.data;
  const kdfError =
    validateSafeKdfBounds(
      data.kdfType,
      data.kdfIterations,
      data.kdfMemory,
      data.kdfParallelism,
    ) ?? validateWrapperKdfBounds(data.wrappers);
  if (kdfError) {
    return c.json({ error: "validation_error", message: kdfError }, 400);
  }

  const existing = await c.env.DB.prepare(
    "SELECT user_id FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first();
  if (existing) {
    return c.json(
      { error: "already_initialized", message: "Vault+ is already configured" },
      409,
    );
  }

  if (data.masterPasswordHash !== undefined) {
    const ip = getClientIp(c.req.raw.headers);
    const rlKey = await makeRateLimitKey("safe_wrapper", ip, user.id);
    const rl = await checkRateLimit(c.env.DB, rlKey);
    if (!rl.allowed) {
      return c.json(
        {
          error: "rate_limited",
          message: `Too many attempts. Try again in ${rl.retryAfterSeconds}s`,
        },
        429,
      );
    }
    const valid = await verifyServerPassword(
      data.masterPasswordHash,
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
  }

  const now = new Date().toISOString();
  const kdfMemory = data.kdfType === 1 ? (data.kdfMemory ?? 64) : null;
  const kdfParallelism = data.kdfType === 1 ? (data.kdfParallelism ?? 4) : null;

  // L-BE-6: the pre-check above can race a parallel setup; the PRIMARY KEY
  // on personal_safe_configs is the atomic guard and its violation maps
  // to the same 409 instead of a generic 500.
  try {
    await c.env.DB.batch([
      c.env.DB.prepare(
        `INSERT INTO personal_safe_configs (
          user_id, version, kdf_type, kdf_iterations, kdf_memory, kdf_parallelism,
          passcode_salt, passcode_encrypted_safe_key, pin_verifier_hash, credential_type,
          recovery_salt, recovery_kdf_iterations, recovery_encrypted_safe_key,
          auto_lock_minutes, failed_attempts, locked_until, recovery_required,
          revision_date, created_at, updated_at
        ) VALUES (?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, NULL, 0, ?, ?, ?)`,
      ).bind(
        user.id,
        data.kdfType,
        data.kdfIterations,
        kdfMemory,
        kdfParallelism,
        data.passcodeSalt,
        data.passcodeEncryptedSafeKey,
        // Follow-up H-BE-4: store the verifier hash when the client
        // supplies one (new clients do); NULL keeps the legacy flow.
        data.pinVerifierHash ?? null,
        data.credentialType ?? null,
        data.recoverySalt,
        data.recoveryKdfIterations,
        data.recoveryEncryptedSafeKey,
        data.autoLockMinutes,
        now,
        now,
        now,
      ),
      ...wrapperReplaceStatements(c.env.DB, user.id, data.wrappers, now),
      c.env.DB.prepare(
        "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
      ).bind(
        crypto.randomUUID(),
        user.id,
        "safe_initialized",
        (await sha256Hex(getClientIp(c.req.raw.headers))).slice(0, 32),
        (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
        now,
      ),
    ]);
  } catch (err) {
    if (err instanceof Error && err.message.includes("UNIQUE")) {
      return c.json(
        { error: "already_initialized", message: "Vault+ is already configured" },
        409,
      );
    }
    throw err;
  }

  const created = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first<SafeConfigRow>();

  return c.json(
    serializeSafeConfig(
      created!,
      { usedBytes: 0, itemCount: 0 },
      { maxFileBytes, maxThumbBytes },
      Date.now(),
      await fetchSafeWrappers(c.env.DB, user.id),
    ),
    201,
  );
});

/**
 * Replace the Vault+ recovery-key wrapping after regenerating the key
 * on the client. Master-password re-auth is mandatory (same bar as a
 * passcode change): a stolen JWT alone must not be able to swap in a
 * recovery wrapping the attacker controls. Only the recovery fields
 * change — passcode wrapping, lockout counters and documents are
 * untouched, and the old recovery key stops working immediately.
 */

/**
 * Add/replace ONE dual wrapper (migration 0009) without touching the
 * other: Extension PIN add/change, passphrase safe adding a PIN, or
 * PIN-only safe adding the master wrapper after an authenticated PIN
 * unlock (migration so Android can unlock with the master password).
 * Requires master-password re-auth (rate-limited oracle), and is
 * refused during cooldown/recovery-required — recovery must go
 * through POST /safe/recover, which clears the lockout.
 *
 * When kind='master', the legacy passcode mirror is updated to the
 * same wrapper (credential_type='passphrase') so old clients unlock
 * with the master password and never see a PIN prompt. The PIN
 * wrapper row is left untouched, so PIN unlock keeps working.
 */
safeRoutes.put("/api/openvault/safe/wrappers/:kind", async (c) => {
  const user = c.get("user");
  const kindParsed = safeWrapperKindSchema.safeParse(c.req.param("kind"));
  const parsed = safeWrapperUpdateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!kindParsed.success || !parsed.success) {
    return c.json({ error: "validation_error" }, 400);
  }
  const kind = kindParsed.data;
  const data = parsed.data;
  const kdfError = validateSafeKdfBounds(
    data.wrapper.kdfType,
    data.wrapper.kdfIterations,
    data.wrapper.kdfMemory,
    data.wrapper.kdfParallelism,
  );
  if (kdfError) {
    return c.json({ error: "validation_error", message: kdfError }, 400);
  }

  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first<SafeConfigRow>();
  if (!existing) {
    return c.json({ error: "not_initialized" }, 404);
  }
  const nowMs = Date.now();
  if (existing.recovery_required === 1) {
    return c.json(
      {
        error: "recovery_required",
        message: "Vault+ recovery is required before changing its secrets.",
      },
      423,
    );
  }
  if (existing.locked_until !== null && existing.locked_until > nowMs) {
    return c.json(
      {
        error: "safe_locked",
        message: "Vault+ is in cooldown. Wait or use the recovery key.",
        lockedUntilMs: existing.locked_until,
      },
      429,
    );
  }

  const ip = getClientIp(c.req.raw.headers);
  const rlKey = await makeRateLimitKey("safe_wrapper", ip, user.id);
  const rl = await checkRateLimit(c.env.DB, rlKey);
  if (!rl.allowed) {
    return c.json(
      {
        error: "rate_limited",
        message: `Too many attempts. Try again in ${rl.retryAfterSeconds}s`,
      },
      429,
    );
  }
  const valid = await verifyServerPassword(
    data.masterPasswordHash,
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

  const now = new Date().toISOString();
  const stmts = [
    wrapperUpsertStatement(c.env.DB, user.id, kind, data.wrapper, now),
  ];
  if (kind === "master") {
    // PIN-only legacy migration: before the legacy mirror below is
    // overwritten with the master wrapper, preserve the legacy PIN
    // wrapper as the PIN wrapper row so Extension PIN unlock keeps
    // working. Only possible when the legacy wrapper has a verifier
    // (all PIN safes created by the Extension do).
    if (
      existing.credential_type === "pin" &&
      existing.pin_verifier_hash !== null &&
      existing.pin_verifier_hash !== undefined
    ) {
      const wrappersNow = await fetchSafeWrappers(c.env.DB, user.id);
      if (!wrappersNow.some((w) => w.kind === "pin")) {
        stmts.push(
          wrapperUpsertStatement(
            c.env.DB,
            user.id,
            "pin",
            {
              kdfType: existing.kdf_type,
              kdfIterations: existing.kdf_iterations,
              kdfMemory: existing.kdf_memory,
              kdfParallelism: existing.kdf_parallelism,
              salt: existing.passcode_salt,
              encryptedSafeKey: existing.passcode_encrypted_safe_key,
              verifierHash: existing.pin_verifier_hash,
            },
            now,
          ),
        );
      }
    }
    stmts.push(
      c.env.DB.prepare(
        `UPDATE personal_safe_configs
           SET kdf_type = ?, kdf_iterations = ?, kdf_memory = ?,
               kdf_parallelism = ?, passcode_salt = ?,
               passcode_encrypted_safe_key = ?, pin_verifier_hash = ?,
               credential_type = 'passphrase', updated_at = ?
         WHERE user_id = ?`,
      ).bind(
        data.wrapper.kdfType,
        data.wrapper.kdfIterations,
        data.wrapper.kdfType === 1 ? (data.wrapper.kdfMemory ?? 64) : null,
        data.wrapper.kdfType === 1 ? (data.wrapper.kdfParallelism ?? 4) : null,
        data.wrapper.salt,
        data.wrapper.encryptedSafeKey,
        data.wrapper.verifierHash,
        now,
        user.id,
      ),
    );
  } else {
    stmts.push(
      c.env.DB.prepare(
        "UPDATE personal_safe_configs SET updated_at = ? WHERE user_id = ?",
      ).bind(now, user.id),
    );
  }
  stmts.push(
    c.env.DB.prepare(
      "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
    ).bind(
      crypto.randomUUID(),
      user.id,
      kind === "master" ? "safe_master_wrapper_updated" : "safe_pin_wrapper_updated",
      (await sha256Hex(ip)).slice(0, 32),
      (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
      now,
    ),
  );
  await c.env.DB.batch(stmts);

  const updated = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first<SafeConfigRow>();
  const maxFileBytes = parseIntOr(c.env.SAFE_MAX_FILE_BYTES, 5 * 1024 * 1024);
  const maxThumbBytes = parseIntOr(c.env.SAFE_MAX_THUMB_BYTES, 128 * 1024);
  const usageRow = await c.env.DB.prepare(
    "SELECT COALESCE(SUM(blob_size_bytes + thumb_size_bytes), 0) AS used_bytes, COUNT(*) AS item_count FROM personal_safe_items WHERE user_id = ? AND status = 'ready'",
  )
    .bind(user.id)
    .first<{ used_bytes: number; item_count: number }>();
  return c.json(
    serializeSafeConfig(
      updated!,
      {
        usedBytes: Number(usageRow?.used_bytes ?? 0),
        itemCount: Number(usageRow?.item_count ?? 0),
      },
      { maxFileBytes, maxThumbBytes },
      Date.now(),
      await fetchSafeWrappers(c.env.DB, user.id),
    ),
  );
});

/**
 * Remove the PIN wrapper (Extension only). The master wrapper cannot
 * be removed through the API — Android must always keep a master
 * path; it is replaced via PUT when the master password changes.
 */
safeRoutes.delete("/api/openvault/safe/wrappers/:kind", async (c) => {
  const user = c.get("user");
  const kindParsed = safeWrapperKindSchema.safeParse(c.req.param("kind"));
  const parsed = safeWrapperDeleteSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!kindParsed.success || !parsed.success) {
    return c.json({ error: "validation_error" }, 400);
  }
  if (kindParsed.data !== "pin") {
    return c.json(
      {
        error: "master_wrapper_required",
        message: "The master-password wrapper cannot be removed.",
      },
      400,
    );
  }

  const existing = await c.env.DB.prepare(
    "SELECT user_id FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first();
  if (!existing) {
    return c.json({ error: "not_initialized" }, 404);
  }

  const ip = getClientIp(c.req.raw.headers);
  const rlKey = await makeRateLimitKey("safe_wrapper", ip, user.id);
  const rl = await checkRateLimit(c.env.DB, rlKey);
  if (!rl.allowed) {
    return c.json(
      {
        error: "rate_limited",
        message: `Too many attempts. Try again in ${rl.retryAfterSeconds}s`,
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

  const now = new Date().toISOString();
  await c.env.DB.batch([
    c.env.DB.prepare(
      "DELETE FROM personal_safe_wrappers WHERE user_id = ? AND kind = 'pin'",
    ).bind(user.id),
    c.env.DB.prepare(
      "UPDATE personal_safe_configs SET updated_at = ? WHERE user_id = ?",
    ).bind(now, user.id),
    c.env.DB.prepare(
      "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
    ).bind(
      crypto.randomUUID(),
      user.id,
      "safe_pin_wrapper_removed",
      (await sha256Hex(ip)).slice(0, 32),
      (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
      now,
    ),
  ]);

  return c.json({ ok: true, hasPinWrapper: false });
});

safeRoutes.put("/api/openvault/safe/recovery-key", async (c) => {
  const user = c.get("user");
  const parsed = safeRecoveryKeyUpdateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }
  const data = parsed.data;

  const existing = await c.env.DB.prepare(
    "SELECT user_id FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first();
  if (!existing) {
    return c.json({ error: "not_initialized" }, 404);
  }

  const ip = getClientIp(c.req.raw.headers);
  const rlKey = await makeRateLimitKey("safe_recovery_key", ip, user.id);
  const rl = await checkRateLimit(c.env.DB, rlKey);
  if (!rl.allowed) {
    c.header("Retry-After", String(rl.retryAfterSeconds));
    return c.json(
      {
        error: "rate_limited",
        message: `Too many recovery key updates. Try again in ${rl.retryAfterSeconds}s`,
      },
      429,
    );
  }

  const valid = await verifyServerPassword(
    data.masterPasswordHash,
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

  const now = new Date().toISOString();
  await c.env.DB.batch([
    c.env.DB.prepare(
      `UPDATE personal_safe_configs
       SET recovery_salt = ?, recovery_kdf_iterations = ?,
           recovery_encrypted_safe_key = ?, revision_date = ?, updated_at = ?
       WHERE user_id = ?`,
    ).bind(
      data.recoverySalt,
      data.recoveryKdfIterations,
      data.recoveryEncryptedSafeKey,
      now,
      now,
      user.id,
    ),
    c.env.DB.prepare(
      "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
    ).bind(
      crypto.randomUUID(),
      user.id,
      "safe_recovery_key_updated",
      (await sha256Hex(ip)).slice(0, 32),
      (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
      now,
    ),
  ]);

  return c.json({ ok: true });
});

safeRoutes.post("/api/openvault/safe/unlock-attempt", async (c) => {
  // ------------------------------------------------------------------
  // H-BE-4 — PIN VERIFIER (follow-up, spec §9.6). Two modes, decided by
  // whether the config stores a `pin_verifier_hash`:
  //
  // VERIFIER MODE (new): the client sends `verifier` — an HMAC of a
  // domain label under the PIN-derived wrapping key
  // (`deriveSafePinVerifier` in crypto-core). The server stores only
  // SHA-256(verifier) and compares it in constant time, then ITSELF
  // decides success/failure and enforces the counters. On success it
  // returns the PIN-wrapped Safe key (the ONLY way a verifier-enabled
  // config ever yields that key — GET /safe/config withholds it).
  // The server never learns the PIN, and a DB leak hands out no
  // replayable verifier. This is NOT OPAQUE/SRP: the verifier is
  // replayable if observed in transit (TLS + never log it), and a
  // 6-digit PIN is still only ~20 bits x Argon2id cost offline.
  //
  // LEGACY MODE (configs with no verifier — old clients / old configs):
  // the client merely REPORTS `success: true/false` and the server
  // cannot verify anything. The lockout there is still UX-only, exactly
  // as before: a stolen JWT can report `success: true` to reset the
  // counters, and anyone holding the wrapped key can brute-force the
  // PIN offline. Do NOT present the legacy lockout as a server-enforced
  // boundary. Legacy configs upgrade to verifier mode on the next
  // passcode change / recovery by a client that sends `pinVerifierHash`.
  // ------------------------------------------------------------------
  const user = c.get("user");
  const parsed = safeUnlockAttemptSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const row = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first<SafeConfigRow>();
  if (!row) {
    return c.json({ error: "not_initialized" }, 404);
  }

  const nowMs = Date.now();
  const nowIso = new Date(nowMs).toISOString();

  if (row.recovery_required === 1) {
    return c.json(
      {
        error: "safe_recovery_required",
        message: "PIN attempts exhausted. Recovery Key or reset required.",
        failedAttempts: row.failed_attempts,
        lockedUntilMs: null,
        recoveryRequired: true,
      },
      423,
    );
  }

  if (row.locked_until !== null && row.locked_until > nowMs) {
    return c.json(
      {
        error: "safe_cooldown_active",
        message: "Too many failed PIN attempts. Cooldown active.",
        failedAttempts: row.failed_attempts,
        lockedUntilMs: row.locked_until,
        recoveryRequired: false,
        retryAfterSeconds: Math.ceil((row.locked_until - nowMs) / 1000),
      },
      429,
    );
  }

  const ipHash = (await sha256Hex(getClientIp(c.req.raw.headers))).slice(0, 32);
  const userAgent = (c.req.header("User-Agent") ?? "unknown").slice(0, 200);

  // The reset helpers are conditional UPDATEs: if a concurrent request
  // already locked the config, `changed` is 0 and we re-read instead of
  // trusting the stale pre-check above.
  const lockedOutResponse = async () => {
    const fresh = (await c.env.DB.prepare(
      "SELECT * FROM personal_safe_configs WHERE user_id = ?",
    )
      .bind(user.id)
      .first<SafeConfigRow>())!;
    if (fresh.recovery_required === 1) {
      return c.json(
        {
          error: "safe_recovery_required",
          message: "PIN attempts exhausted. Recovery Key or reset required.",
          failedAttempts: fresh.failed_attempts,
          lockedUntilMs: null,
          recoveryRequired: true,
        },
        423,
      );
    }
    return c.json(
      {
        error: "safe_cooldown_active",
        message: "Too many failed PIN attempts. Cooldown active.",
        failedAttempts: fresh.failed_attempts,
        lockedUntilMs: fresh.locked_until,
        recoveryRequired: false,
        retryAfterSeconds:
          fresh.locked_until !== null
            ? Math.ceil((fresh.locked_until - Date.now()) / 1000)
            : 0,
      },
      429,
    );
  };

  // Dual-wrapper attempt (migration 0009): 'master' (Android +
  // Extension) or 'pin' (Extension only). Always verifier mode and
  // always under the SAME shared counters/cooldown/recovery state
  // as the legacy wrapper — guessing either secret burns the same
  // attempts. A missing wrapper is not a failed attempt.
  const wrapperKind = parsed.data.wrapper;
  if (wrapperKind === "master" || wrapperKind === "pin") {
    if (parsed.data.verifier === undefined) {
      return c.json(
        {
          error: "verifier_required",
          message: "Dual-wrapper unlock requires { verifier }.",
        },
        400,
      );
    }
    const wrapper = (await fetchSafeWrappers(c.env.DB, user.id)).find(
      (w) => w.kind === wrapperKind,
    );
    if (!wrapper) {
      return c.json(
        {
          error: "wrapper_not_configured",
          message:
            wrapperKind === "master"
              ? "This Vault+ has no master-password wrapper yet. Migrate it from the Extension or with the recovery key."
              : "This Vault+ has no PIN wrapper. Set a PIN in the Extension after unlocking with the master password.",
          failedAttempts: row.failed_attempts,
          lockedUntilMs: null,
          recoveryRequired: false,
        },
        404,
      );
    }
    const presentedHash = await sha256Hex(parsed.data.verifier);
    const valid = await timingSafeEqualHex(presentedHash, wrapper.verifier_hash);
    if (valid) {
      const changed = await resetSafePinCounters(c.env.DB, user.id, nowMs, nowIso);
      if (changed === 0) return lockedOutResponse();
      return c.json({
        ok: true,
        wrapper: wrapperKind,
        failedAttempts: 0,
        lockedUntilMs: null,
        recoveryRequired: false,
        encryptedSafeKey: wrapper.encrypted_safe_key,
        salt: wrapper.salt,
        kdfType: wrapper.kdf_type,
        kdfIterations: wrapper.kdf_iterations,
        kdfMemory: wrapper.kdf_memory,
        kdfParallelism: wrapper.kdf_parallelism,
        // Compatibility aliases for clients reading the legacy names.
        passcodeEncryptedSafeKey: wrapper.encrypted_safe_key,
        passcodeSalt: wrapper.salt,
      });
    }
    const failure = await recordSafePinFailure(
      c.env.DB,
      user.id,
      nowMs,
      nowIso,
      ipHash,
      userAgent,
    );
    if (!failure.updated || !failure.row) return lockedOutResponse();
    const updated = failure.row;
    return c.json({
      ok: false,
      wrapper: wrapperKind,
      failedAttempts: updated.failed_attempts,
      lockedUntilMs:
        updated.locked_until !== null && updated.locked_until > nowMs
          ? updated.locked_until
          : null,
      recoveryRequired: updated.recovery_required === 1,
    });
  }

  const verifierEnabled = row.pin_verifier_hash !== null && row.pin_verifier_hash !== undefined;

  if (verifierEnabled) {
    if (parsed.data.verifier === undefined) {
      return c.json(
        {
          error: "verifier_required",
          message: "This Vault+ config requires a PIN verifier. Send { verifier } instead of { success }.",
        },
        400,
      );
    }
    // NEVER log the verifier: it is a bearer proof until the PIN
    // changes (spec §9.6). Only its SHA-256 hash is compared/stored.
    const presentedHash = await sha256Hex(parsed.data.verifier);
    const valid = await timingSafeEqualHex(presentedHash, row.pin_verifier_hash!);

    if (valid) {
      const changed = await resetSafePinCounters(c.env.DB, user.id, nowMs, nowIso);
      if (changed === 0) return lockedOutResponse();
      // Legacy backfill: the verifier just proved the secret, so a
      // client-reported credential type may fill a still-unknown
      // (NULL) type. A known type is never overwritten here — only a
      // credential change may relabel the wrapper.
      let credentialType =
        row.credential_type === "pin" || row.credential_type === "passphrase"
          ? row.credential_type
          : null;
      if (credentialType === null && parsed.data.credentialType) {
        await c.env.DB.prepare(
          "UPDATE personal_safe_configs SET credential_type = ? WHERE user_id = ? AND credential_type IS NULL",
        )
          .bind(parsed.data.credentialType, user.id)
          .run();
        credentialType = parsed.data.credentialType;
      }
      return c.json({
        ok: true,
        failedAttempts: 0,
        lockedUntilMs: null,
        recoveryRequired: false,
        passcodeEncryptedSafeKey: row.passcode_encrypted_safe_key,
        passcodeSalt: row.passcode_salt,
        credentialType,
      });
    }

    const failure = await recordSafePinFailure(
      c.env.DB,
      user.id,
      nowMs,
      nowIso,
      ipHash,
      userAgent,
    );
    if (!failure.updated || !failure.row) return lockedOutResponse();
    const updated = failure.row;
    return c.json({
      ok: false,
      failedAttempts: updated.failed_attempts,
      lockedUntilMs:
        updated.locked_until !== null && updated.locked_until > nowMs
          ? updated.locked_until
          : null,
      recoveryRequired: updated.recovery_required === 1,
    });
  }

  // --- Legacy mode: no verifier stored. ---
  if (parsed.data.verifier !== undefined) {
    return c.json(
      {
        error: "verifier_not_configured",
        message: "This Vault+ config has no PIN verifier yet. Change the passcode with a client that sends pinVerifierHash to upgrade.",
      },
      400,
    );
  }

  if (parsed.data.success) {
    const changed = await resetSafePinCounters(c.env.DB, user.id, nowMs, nowIso);
    if (changed === 0) return lockedOutResponse();
    return c.json({
      ok: true,
      failedAttempts: 0,
      lockedUntilMs: null,
      recoveryRequired: false,
    });
  }

  const failure = await recordSafePinFailure(
    c.env.DB,
    user.id,
    nowMs,
    nowIso,
    ipHash,
    userAgent,
  );
  if (!failure.updated || !failure.row) return lockedOutResponse();
  const updated = failure.row;
  return c.json({
    ok: false,
    failedAttempts: updated.failed_attempts,
    lockedUntilMs:
      updated.locked_until !== null && updated.locked_until > nowMs
        ? updated.locked_until
        : null,
    recoveryRequired: updated.recovery_required === 1,
  });
});

/**
 * Change the Vault+ passcode when the user KNOWS the current PIN (H-BE-3).
 *
 * Requires re-authentication with the master password hash — exactly like
 * changing the master password and resetting Vault+ — because the new
 * wrapped key overwrites the only copy of the Safe key. A stolen JWT
 * alone must not be enough to destroy the user's Vault+ data.
 *
 * The handler deliberately does NOT touch `failed_attempts`,
 * `locked_until` or `recovery_required`: a passcode change must never
 * clear a lockout by itself (that was the old bug). While a cooldown is
 * active the change is rejected (429); while `recovery_required` is set
 * the user must use POST /api/openvault/safe/recover instead.
 *
 * BREAKING CHANGE for clients: `masterPasswordHash` is now required, and
 * `mode: "recovery"` is rejected here — recovery moved to its own
 * endpoint below.
 */
safeRoutes.put("/api/openvault/safe/passcode", async (c) => {
  const user = c.get("user");
  const maxFileBytes = parseIntOr(c.env.SAFE_MAX_FILE_BYTES, 5 * 1024 * 1024);
  const maxThumbBytes = parseIntOr(c.env.SAFE_MAX_THUMB_BYTES, 128 * 1024);

  const parsed = safePasscodeUpdateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const data = parsed.data;
  if (data.mode === "recovery") {
    return c.json(
      {
        error: "use_recovery_endpoint",
        message: "Recovery Key flows must use POST /api/openvault/safe/recover",
      },
      400,
    );
  }

  const kdfError =
    validateSafeKdfBounds(
      data.kdfType,
      data.kdfIterations,
      data.kdfMemory,
      data.kdfParallelism,
    ) ?? validateWrapperKdfBounds(data.wrappers);
  if (kdfError) {
    return c.json({ error: "validation_error", message: kdfError }, 400);
  }

  const hasAnyRecoveryField =
    data.recoverySalt !== undefined ||
    data.recoveryKdfIterations !== undefined ||
    data.recoveryEncryptedSafeKey !== undefined;
  const hasAllRecoveryFields =
    data.recoverySalt !== undefined &&
    data.recoveryKdfIterations !== undefined &&
    data.recoveryEncryptedSafeKey !== undefined;
  if (hasAnyRecoveryField && !hasAllRecoveryFields) {
    return c.json(
      {
        error: "validation_error",
        message: "All recovery key wrapping fields must be provided together",
      },
      400,
    );
  }

  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first<SafeConfigRow>();
  if (!existing) {
    return c.json({ error: "not_initialized" }, 404);
  }

  const nowMs = Date.now();
  if (existing.recovery_required === 1) {
    return c.json(
      {
        error: "safe_recovery_required",
        message: "PIN attempts exhausted. Use Recovery Key flow instead.",
        failedAttempts: existing.failed_attempts,
        recoveryRequired: true,
      },
      423,
    );
  }
  if (existing.locked_until !== null && existing.locked_until > nowMs) {
    return c.json(
      {
        error: "safe_cooldown_active",
        message: "Too many failed PIN attempts. Cooldown active.",
        failedAttempts: existing.failed_attempts,
        lockedUntilMs: existing.locked_until,
        recoveryRequired: false,
        retryAfterSeconds: Math.ceil((existing.locked_until - nowMs) / 1000),
      },
      429,
    );
  }

  // The passcode endpoint is a master-password oracle: rate-limit wrong
  // guesses exactly like the Safe reset endpoint does.
  const ip = getClientIp(c.req.raw.headers);
  const rlKey = await makeRateLimitKey("safe_passcode", ip, user.id);
  const rl = await checkRateLimit(c.env.DB, rlKey);
  if (!rl.allowed) {
    c.header("Retry-After", String(rl.retryAfterSeconds));
    return c.json(
      {
        error: "rate_limited",
        message: `Too many passcode change attempts. Try again in ${rl.retryAfterSeconds}s`,
      },
      429,
    );
  }

  const valid = await verifyServerPassword(
    data.masterPasswordHash,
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

  const now = new Date().toISOString();
  const kdfMemory = data.kdfType === 1 ? (data.kdfMemory ?? 64) : null;
  const kdfParallelism = data.kdfType === 1 ? (data.kdfParallelism ?? 4) : null;

  await c.env.DB.batch([
    c.env.DB.prepare(
      `UPDATE personal_safe_configs
       SET kdf_type = ?, kdf_iterations = ?, kdf_memory = ?, kdf_parallelism = ?,
           passcode_salt = ?, passcode_encrypted_safe_key = ?,
           pin_verifier_hash = ?, credential_type = ?,
           recovery_salt = COALESCE(?, recovery_salt),
           recovery_kdf_iterations = COALESCE(?, recovery_kdf_iterations),
           recovery_encrypted_safe_key = COALESCE(?, recovery_encrypted_safe_key),
           revision_date = ?, updated_at = ?
       WHERE user_id = ?`,
    ).bind(
      data.kdfType,
      data.kdfIterations,
      kdfMemory,
      kdfParallelism,
      data.passcodeSalt,
      data.passcodeEncryptedSafeKey,
      // Follow-up H-BE-4: upgrade (or clear) the PIN verifier on every
      // passcode change — the old PIN's verifier must not survive.
      data.pinVerifierHash ?? null,
      // An old client that sends no type clears it to unknown rather
      // than leaving the previous wrapper's label on the new secret.
      data.credentialType ?? null,
      data.recoverySalt ?? null,
      data.recoveryKdfIterations ?? null,
      data.recoveryEncryptedSafeKey ?? null,
      now,
      now,
      user.id,
    ),
    // Replace the wrapper set with what the client supplied; an old
    // client supplying none deletes both wrappers so the old PIN /
    // master secret cannot keep unlocking after a passcode change.
    ...wrapperReplaceStatements(c.env.DB, user.id, data.wrappers, now),
    c.env.DB.prepare(
      "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
    ).bind(
      crypto.randomUUID(),
      user.id,
      "safe_passcode_changed",
      (await sha256Hex(getClientIp(c.req.raw.headers))).slice(0, 32),
      (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
      now,
    ),
  ]);

  const [updated, usageRow] = await Promise.all([
    c.env.DB.prepare("SELECT * FROM personal_safe_configs WHERE user_id = ?")
      .bind(user.id)
      .first<SafeConfigRow>(),
    c.env.DB.prepare(
      "SELECT COALESCE(SUM(blob_size_bytes + thumb_size_bytes), 0) AS used_bytes, COUNT(*) AS item_count FROM personal_safe_items WHERE user_id = ? AND status = 'ready'",
    )
      .bind(user.id)
      .first<{ used_bytes: number; item_count: number }>(),
  ]);

  return c.json(
    serializeSafeConfig(
      updated!,
      {
        usedBytes: Number(usageRow?.used_bytes ?? 0),
        itemCount: Number(usageRow?.item_count ?? 0),
      },
      { maxFileBytes, maxThumbBytes },
      Date.now(),
      await fetchSafeWrappers(c.env.DB, user.id),
    ),
  );
});

/**
 * Recover Vault+ with the Recovery Key (H-BE-3, second endpoint).
 *
 * Separate from the passcode change on purpose: this is the ONLY endpoint
 * allowed to clear `failed_attempts` / `locked_until` /
 * `recovery_required`, and only after re-authentication with the master
 * password hash. It requires `recovery_required = 1` — a recovery while
 * the PIN still works must go through the normal change flow.
 *
 * Honest limitation: the server cannot verify possession of the Recovery
 * Key itself (zero-knowledge — the key never leaves the client). The
 * client proves it locally by unwrapping `recoveryEncryptedSafeKey`.
 * What the server verifies here is account ownership via the master
 * password hash, the same bar as a full Safe reset.
 */
safeRoutes.post("/api/openvault/safe/recover", async (c) => {
  const user = c.get("user");
  const maxFileBytes = parseIntOr(c.env.SAFE_MAX_FILE_BYTES, 5 * 1024 * 1024);
  const maxThumbBytes = parseIntOr(c.env.SAFE_MAX_THUMB_BYTES, 128 * 1024);

  const parsed = safeRecoverSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const data = parsed.data;
  const kdfError =
    validateSafeKdfBounds(
      data.kdfType,
      data.kdfIterations,
      data.kdfMemory,
      data.kdfParallelism,
    ) ?? validateWrapperKdfBounds(data.wrappers);
  if (kdfError) {
    return c.json({ error: "validation_error", message: kdfError }, 400);
  }

  const hasAnyRecoveryField =
    data.recoverySalt !== undefined ||
    data.recoveryKdfIterations !== undefined ||
    data.recoveryEncryptedSafeKey !== undefined;
  const hasAllRecoveryFields =
    data.recoverySalt !== undefined &&
    data.recoveryKdfIterations !== undefined &&
    data.recoveryEncryptedSafeKey !== undefined;
  if (hasAnyRecoveryField && !hasAllRecoveryFields) {
    return c.json(
      {
        error: "validation_error",
        message: "All recovery key wrapping fields must be provided together",
      },
      400,
    );
  }

  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first<SafeConfigRow>();
  if (!existing) {
    return c.json({ error: "not_initialized" }, 404);
  }
  const nowMs = Date.now();
  const isCoolingDown = existing.locked_until !== null && existing.locked_until > nowMs;
  if (existing.recovery_required !== 1 && !isCoolingDown) {
    return c.json(
      {
        error: "recovery_not_required",
        message: "Vault+ is not in recovery state. Use the passcode change endpoint instead.",
      },
      409,
    );
  }

  const ip = getClientIp(c.req.raw.headers);
  const rlKey = await makeRateLimitKey("safe_recover", ip, user.id);
  const rl = await checkRateLimit(c.env.DB, rlKey);
  if (!rl.allowed) {
    c.header("Retry-After", String(rl.retryAfterSeconds));
    return c.json(
      {
        error: "rate_limited",
        message: `Too many recovery attempts. Try again in ${rl.retryAfterSeconds}s`,
      },
      429,
    );
  }

  const valid = await verifyServerPassword(
    data.masterPasswordHash,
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

  const now = new Date().toISOString();
  const kdfMemory = data.kdfType === 1 ? (data.kdfMemory ?? 64) : null;
  const kdfParallelism = data.kdfType === 1 ? (data.kdfParallelism ?? 4) : null;

  await c.env.DB.batch([
    c.env.DB.prepare(
      `UPDATE personal_safe_configs
       SET kdf_type = ?, kdf_iterations = ?, kdf_memory = ?, kdf_parallelism = ?,
           passcode_salt = ?, passcode_encrypted_safe_key = ?,
           pin_verifier_hash = ?, credential_type = ?,
           recovery_salt = COALESCE(?, recovery_salt),
           recovery_kdf_iterations = COALESCE(?, recovery_kdf_iterations),
           recovery_encrypted_safe_key = COALESCE(?, recovery_encrypted_safe_key),
           failed_attempts = 0, locked_until = NULL, recovery_required = 0,
           revision_date = ?, updated_at = ?
       WHERE user_id = ?`,
    ).bind(
      data.kdfType,
      data.kdfIterations,
      kdfMemory,
      kdfParallelism,
      data.passcodeSalt,
      data.passcodeEncryptedSafeKey,
      // Follow-up H-BE-4: recovery also (re)stores the verifier, so a
      // recovered config is verifier-enabled when the client supplies one.
      data.pinVerifierHash ?? null,
      data.credentialType ?? null,
      data.recoverySalt ?? null,
      data.recoveryKdfIterations ?? null,
      data.recoveryEncryptedSafeKey ?? null,
      now,
      now,
      user.id,
    ),
    ...wrapperReplaceStatements(c.env.DB, user.id, data.wrappers, now),
    c.env.DB.prepare(
      "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
    ).bind(
      crypto.randomUUID(),
      user.id,
      "safe_recovered",
      (await sha256Hex(getClientIp(c.req.raw.headers))).slice(0, 32),
      (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
      now,
    ),
  ]);

  const [updated, usageRow] = await Promise.all([
    c.env.DB.prepare("SELECT * FROM personal_safe_configs WHERE user_id = ?")
      .bind(user.id)
      .first<SafeConfigRow>(),
    c.env.DB.prepare(
      "SELECT COALESCE(SUM(blob_size_bytes + thumb_size_bytes), 0) AS used_bytes, COUNT(*) AS item_count FROM personal_safe_items WHERE user_id = ? AND status = 'ready'",
    )
      .bind(user.id)
      .first<{ used_bytes: number; item_count: number }>(),
  ]);

  return c.json(
    serializeSafeConfig(
      updated!,
      {
        usedBytes: Number(usageRow?.used_bytes ?? 0),
        itemCount: Number(usageRow?.item_count ?? 0),
      },
      { maxFileBytes, maxThumbBytes },
      Date.now(),
      await fetchSafeWrappers(c.env.DB, user.id),
    ),
  );
});

safeRoutes.patch("/api/openvault/safe/settings", async (c) => {
  const user = c.get("user");
  const parsed = safeSettingsPatchSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const existing = await c.env.DB.prepare(
    "SELECT user_id FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first();
  if (!existing) {
    return c.json({ error: "not_initialized" }, 404);
  }

  const now = new Date().toISOString();
  await c.env.DB.prepare(
    "UPDATE personal_safe_configs SET auto_lock_minutes = ?, revision_date = ?, updated_at = ? WHERE user_id = ?",
  )
    .bind(parsed.data.autoLockMinutes, now, now, user.id)
    .run();

  return c.json({
    ok: true,
    autoLockMinutes: parsed.data.autoLockMinutes,
    revisionDate: now,
  });
});


// Vault+ folders are first-class entities (personal_safe_folders) so an
// empty folder persists and syncs; previously a folder existed only as
// the encrypted folderName inside document metadata and vanished when
// its last document left. The metadata is a CipherString encrypted by
// the client with the Vault+ safe key — plaintext names never reach
// the server. Every query is scoped to the authenticated user.
const MAX_SAFE_FOLDERS_PER_USER = 500;

safeRoutes.get("/api/openvault/safe/folders", async (c) => {
  const user = c.get("user");
  const res = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_folders WHERE user_id = ? ORDER BY created_at ASC, id ASC",
  )
    .bind(user.id)
    .all<SafeFolderRow>();

  return c.json({
    folders: (res.results ?? []).map(serializeSafeFolder),
  });
});

safeRoutes.post("/api/openvault/safe/folders", async (c) => {
  const user = c.get("user");
  const parsed = safeFolderCreateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const config = await c.env.DB.prepare(
    "SELECT user_id FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first();
  if (!config) {
    return c.json(
      { error: "not_initialized", message: "Vault+ must be set up first" },
      400,
    );
  }

  const id = parsed.data.id ?? crypto.randomUUID();
  // Idempotent retry: the same client-generated id owned by the same
  // user returns the existing folder instead of creating a duplicate.
  // An id owned by someone else is a plain conflict (no details leak).
  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_folders WHERE id = ?",
  )
    .bind(id)
    .first<SafeFolderRow>();
  if (existing) {
    if (existing.user_id !== user.id) {
      return c.json({ error: "conflict" }, 409);
    }
    return c.json(serializeSafeFolder(existing), 200);
  }

  const countRow = await c.env.DB.prepare(
    "SELECT COUNT(*) AS folder_count FROM personal_safe_folders WHERE user_id = ?",
  )
    .bind(user.id)
    .first<{ folder_count: number }>();
  if (Number(countRow?.folder_count ?? 0) >= MAX_SAFE_FOLDERS_PER_USER) {
    return c.json(
      { error: "folder_limit_reached", message: "Too many Vault+ folders" },
      400,
    );
  }

  const now = new Date().toISOString();
  try {
    await c.env.DB.prepare(
      `INSERT INTO personal_safe_folders (
        id, user_id, encrypted_metadata, revision_date, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?)`,
    )
      .bind(id, user.id, parsed.data.encryptedMetadata, now, now, now)
      .run();
  } catch {
    // Lost a create race on the primary key: re-read and apply the
    // same idempotency / conflict rules as above.
    const raced = await c.env.DB.prepare(
      "SELECT * FROM personal_safe_folders WHERE id = ?",
    )
      .bind(id)
      .first<SafeFolderRow>();
    if (raced && raced.user_id === user.id) {
      return c.json(serializeSafeFolder(raced), 200);
    }
    return c.json({ error: "conflict" }, 409);
  }

  return c.json(
    serializeSafeFolder({
      id,
      user_id: user.id,
      encrypted_metadata: parsed.data.encryptedMetadata,
      revision_date: now,
      created_at: now,
      updated_at: now,
    }),
    201,
  );
});

safeRoutes.put("/api/openvault/safe/folders/:id", async (c) => {
  const user = c.get("user");
  const folderId = c.req.param("id");
  const parsed = safeFolderUpdateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_folders WHERE id = ? AND user_id = ?",
  )
    .bind(folderId, user.id)
    .first<SafeFolderRow>();
  if (!existing) {
    return c.json({ error: "not_found" }, 404);
  }

  const now = new Date().toISOString();
  const expectedRevision = expectedRevisionOf(parsed.data.expectedRevisionDate);
  const updated = expectedRevision
    ? await c.env.DB.prepare(
        "UPDATE personal_safe_folders SET encrypted_metadata = ?, revision_date = ?, updated_at = ? WHERE id = ? AND user_id = ? AND revision_date = ?",
      )
        .bind(parsed.data.encryptedMetadata, now, now, folderId, user.id, expectedRevision)
        .run()
    : await c.env.DB.prepare(
        "UPDATE personal_safe_folders SET encrypted_metadata = ?, revision_date = ?, updated_at = ? WHERE id = ? AND user_id = ?",
      )
        .bind(parsed.data.encryptedMetadata, now, now, folderId, user.id)
        .run();
  if (expectedRevision && d1ChangesOf(updated) === 0) {
    const latest = await c.env.DB.prepare(
      "SELECT * FROM personal_safe_folders WHERE id = ? AND user_id = ?",
    )
      .bind(folderId, user.id)
      .first<SafeFolderRow>();
    if (!latest) {
      return c.json({ error: "not_found" }, 404);
    }
    return c.json(revisionConflictBody(latest), 409);
  }

  return c.json(
    serializeSafeFolder({
      ...existing,
      encrypted_metadata: parsed.data.encryptedMetadata,
      revision_date: now,
      updated_at: now,
    }),
  );
});

safeRoutes.delete("/api/openvault/safe/folders/:id", async (c) => {
  const user = c.get("user");
  const folderId = c.req.param("id");
  // Conditional delete: a non-empty x-expected-revision-date header
  // only deletes if the revision still matches (409 if it moved);
  // an absent row keeps the plain 404 the client treats as success.
  const expectedRevision = expectedRevisionOf(
    c.req.header("x-expected-revision-date"),
  );
  if (expectedRevision) {
    const conditional = await c.env.DB.prepare(
      "DELETE FROM personal_safe_folders WHERE id = ? AND user_id = ? AND revision_date = ?",
    )
      .bind(folderId, user.id, expectedRevision)
      .run();
    if (d1ChangesOf(conditional) > 0) {
      return c.body(null, 204);
    }
    const latest = await c.env.DB.prepare(
      "SELECT * FROM personal_safe_folders WHERE id = ? AND user_id = ?",
    )
      .bind(folderId, user.id)
      .first<SafeFolderRow>();
    if (!latest) {
      return c.json({ error: "not_found" }, 404);
    }
    return c.json(revisionConflictBody(latest), 409);
  }
  // Deleting a folder never touches documents: clients unfile the
  // contained documents (encrypted metadata update) before this call.
  const result = await c.env.DB.prepare(
    "DELETE FROM personal_safe_folders WHERE id = ? AND user_id = ?",
  )
    .bind(folderId, user.id)
    .run();
  if (!result.meta.changes) {
    return c.json({ error: "not_found" }, 404);
  }
  return c.body(null, 204);
});

// Vault+ labels are first-class entities (personal_safe_labels) so
// an unused label persists and syncs; assignments live in each
// document's encrypted metadata. The metadata is a CipherString encrypted by
// the client with the Vault+ safe key — plaintext names never reach
// the server. Every query is scoped to the authenticated user.
const MAX_SAFE_LABELS_PER_USER = 500;

safeRoutes.get("/api/openvault/safe/labels", async (c) => {
  const user = c.get("user");
  const res = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_labels WHERE user_id = ? ORDER BY created_at ASC, id ASC",
  )
    .bind(user.id)
    .all<SafeLabelRow>();

  return c.json({
    labels: (res.results ?? []).map(serializeSafeLabel),
  });
});

safeRoutes.post("/api/openvault/safe/labels", async (c) => {
  const user = c.get("user");
  const parsed = safeLabelCreateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const config = await c.env.DB.prepare(
    "SELECT user_id FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first();
  if (!config) {
    return c.json(
      { error: "not_initialized", message: "Vault+ must be set up first" },
      400,
    );
  }

  const id = parsed.data.id ?? crypto.randomUUID();
  // Idempotent retry: the same client-generated id owned by the same
  // user returns the existing label instead of creating a duplicate.
  // An id owned by someone else is a plain conflict (no details leak).
  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_labels WHERE id = ?",
  )
    .bind(id)
    .first<SafeLabelRow>();
  if (existing) {
    if (existing.user_id !== user.id) {
      return c.json({ error: "conflict" }, 409);
    }
    return c.json(serializeSafeLabel(existing), 200);
  }

  const countRow = await c.env.DB.prepare(
    "SELECT COUNT(*) AS label_count FROM personal_safe_labels WHERE user_id = ?",
  )
    .bind(user.id)
    .first<{ label_count: number }>();
  if (Number(countRow?.label_count ?? 0) >= MAX_SAFE_LABELS_PER_USER) {
    return c.json(
      { error: "label_limit_reached", message: "Too many Vault+ labels" },
      400,
    );
  }

  const now = new Date().toISOString();
  try {
    await c.env.DB.prepare(
      `INSERT INTO personal_safe_labels (
        id, user_id, encrypted_metadata, revision_date, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?)`,
    )
      .bind(id, user.id, parsed.data.encryptedMetadata, now, now, now)
      .run();
  } catch {
    // Lost a create race on the primary key: re-read and apply the
    // same idempotency / conflict rules as above.
    const raced = await c.env.DB.prepare(
      "SELECT * FROM personal_safe_labels WHERE id = ?",
    )
      .bind(id)
      .first<SafeLabelRow>();
    if (raced && raced.user_id === user.id) {
      return c.json(serializeSafeLabel(raced), 200);
    }
    return c.json({ error: "conflict" }, 409);
  }

  return c.json(
    serializeSafeLabel({
      id,
      user_id: user.id,
      encrypted_metadata: parsed.data.encryptedMetadata,
      revision_date: now,
      created_at: now,
      updated_at: now,
    }),
    201,
  );
});

safeRoutes.put("/api/openvault/safe/labels/:id", async (c) => {
  const user = c.get("user");
  const labelId = c.req.param("id");
  const parsed = safeLabelUpdateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_labels WHERE id = ? AND user_id = ?",
  )
    .bind(labelId, user.id)
    .first<SafeLabelRow>();
  if (!existing) {
    return c.json({ error: "not_found" }, 404);
  }

  const now = new Date().toISOString();
  const expectedRevision = expectedRevisionOf(parsed.data.expectedRevisionDate);
  const updated = expectedRevision
    ? await c.env.DB.prepare(
        "UPDATE personal_safe_labels SET encrypted_metadata = ?, revision_date = ?, updated_at = ? WHERE id = ? AND user_id = ? AND revision_date = ?",
      )
        .bind(parsed.data.encryptedMetadata, now, now, labelId, user.id, expectedRevision)
        .run()
    : await c.env.DB.prepare(
        "UPDATE personal_safe_labels SET encrypted_metadata = ?, revision_date = ?, updated_at = ? WHERE id = ? AND user_id = ?",
      )
        .bind(parsed.data.encryptedMetadata, now, now, labelId, user.id)
        .run();
  if (expectedRevision && d1ChangesOf(updated) === 0) {
    const latest = await c.env.DB.prepare(
      "SELECT * FROM personal_safe_labels WHERE id = ? AND user_id = ?",
    )
      .bind(labelId, user.id)
      .first<SafeFolderRow>();
    if (!latest) {
      return c.json({ error: "not_found" }, 404);
    }
    return c.json(revisionConflictBody(latest), 409);
  }

  return c.json(
    serializeSafeLabel({
      ...existing,
      encrypted_metadata: parsed.data.encryptedMetadata,
      revision_date: now,
      updated_at: now,
    }),
  );
});

safeRoutes.delete("/api/openvault/safe/labels/:id", async (c) => {
  const user = c.get("user");
  const labelId = c.req.param("id");
  // Conditional delete: a non-empty x-expected-revision-date header
  // only deletes if the revision still matches (409 if it moved);
  // an absent row keeps the plain 404 the client treats as success.
  const expectedRevision = expectedRevisionOf(
    c.req.header("x-expected-revision-date"),
  );
  if (expectedRevision) {
    const conditional = await c.env.DB.prepare(
      "DELETE FROM personal_safe_labels WHERE id = ? AND user_id = ? AND revision_date = ?",
    )
      .bind(labelId, user.id, expectedRevision)
      .run();
    if (d1ChangesOf(conditional) > 0) {
      return c.body(null, 204);
    }
    const latest = await c.env.DB.prepare(
      "SELECT * FROM personal_safe_labels WHERE id = ? AND user_id = ?",
    )
      .bind(labelId, user.id)
      .first<SafeFolderRow>();
    if (!latest) {
      return c.json({ error: "not_found" }, 404);
    }
    return c.json(revisionConflictBody(latest), 409);
  }
  // Deleting a label never touches documents: clients remove the
  // assignment from document metadata before this call.
  const result = await c.env.DB.prepare(
    "DELETE FROM personal_safe_labels WHERE id = ? AND user_id = ?",
  )
    .bind(labelId, user.id)
    .run();
  if (!result.meta.changes) {
    return c.json({ error: "not_found" }, 404);
  }
  return c.body(null, 204);
});


// Vault+ filter preferences: one encrypted blob per user (order,
// visibility, deletions, pinned labels/folders). The server stores
// only the CipherString; pinned names never reach it in plaintext.
safeRoutes.get("/api/openvault/safe/preferences", async (c) => {
  const user = c.get("user");
  const row = await c.env.DB.prepare(
    "SELECT encrypted_metadata, revision_date FROM personal_safe_preferences WHERE user_id = ?",
  )
    .bind(user.id)
    .first<{ encrypted_metadata: string; revision_date: string }>();
  if (!row) {
    return c.json({ preferences: null });
  }
  return c.json({
    preferences: {
      encryptedMetadata: row.encrypted_metadata,
      revisionDate: row.revision_date,
    },
  });
});

safeRoutes.put("/api/openvault/safe/preferences", async (c) => {
  const user = c.get("user");
  const parsed = safePreferencesUpdateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }
  const config = await c.env.DB.prepare(
    "SELECT user_id FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first();
  if (!config) {
    return c.json(
      { error: "not_initialized", message: "Vault+ must be set up first" },
      400,
    );
  }
  const now = new Date().toISOString();
  // Conditional write when the client sends expectedRevisionDate:
  // ''/null means "I believe no row exists yet" (insert only if
  // absent), a non-empty value must match the stored revision.
  // Absent field = legacy unconditional upsert.
  if (parsed.data.expectedRevisionDate !== undefined) {
    const expectedRevision = expectedRevisionOf(
      parsed.data.expectedRevisionDate,
    );
    if (expectedRevision === null) {
      const inserted = await c.env.DB.prepare(
        `INSERT INTO personal_safe_preferences (
           user_id, encrypted_metadata, revision_date, created_at, updated_at
         ) VALUES (?, ?, ?, ?, ?)
         ON CONFLICT(user_id) DO NOTHING`,
      )
        .bind(user.id, parsed.data.encryptedMetadata, now, now, now)
        .run();
      if (d1ChangesOf(inserted) === 0) {
        const latest = await c.env.DB.prepare(
          "SELECT encrypted_metadata, revision_date FROM personal_safe_preferences WHERE user_id = ?",
        )
          .bind(user.id)
          .first<{ encrypted_metadata: string; revision_date: string }>();
        if (latest) {
          return c.json(revisionConflictBody(latest), 409);
        }
        return c.json(
          { error: "sync_conflict", revisionDate: null, encryptedMetadata: null },
          409,
        );
      }
      return c.json({ ok: true, revisionDate: now });
    }
    const updated = await c.env.DB.prepare(
      "UPDATE personal_safe_preferences SET encrypted_metadata = ?, revision_date = ?, updated_at = ? WHERE user_id = ? AND revision_date = ?",
    )
      .bind(parsed.data.encryptedMetadata, now, now, user.id, expectedRevision)
      .run();
    if (d1ChangesOf(updated) === 0) {
      const latest = await c.env.DB.prepare(
        "SELECT encrypted_metadata, revision_date FROM personal_safe_preferences WHERE user_id = ?",
      )
        .bind(user.id)
        .first<{ encrypted_metadata: string; revision_date: string }>();
      if (latest) {
        return c.json(revisionConflictBody(latest), 409);
      }
      return c.json(
        { error: "sync_conflict", revisionDate: null, encryptedMetadata: null },
        409,
      );
    }
    return c.json({ ok: true, revisionDate: now });
  }
  await c.env.DB.prepare(
    `INSERT INTO personal_safe_preferences (
       user_id, encrypted_metadata, revision_date, created_at, updated_at
     ) VALUES (?, ?, ?, ?, ?)
     ON CONFLICT(user_id) DO UPDATE SET
       encrypted_metadata = excluded.encrypted_metadata,
       revision_date = excluded.revision_date,
       updated_at = excluded.updated_at`,
  )
    .bind(user.id, parsed.data.encryptedMetadata, now, now, now)
    .run();
  return c.json({ ok: true, revisionDate: now });
});

safeRoutes.get("/api/openvault/safe/items", async (c) => {
  const user = c.get("user");
  const res = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_items WHERE user_id = ? AND status = 'ready' ORDER BY favorite DESC, created_at DESC",
  )
    .bind(user.id)
    .all<SafeItemRow>();

  return c.json({
    items: (res.results ?? []).map(serializeSafeItem),
  });
});

safeRoutes.post("/api/openvault/safe/items", async (c) => {
  const user = c.get("user");
  const config = await c.env.DB.prepare(
    "SELECT user_id FROM personal_safe_configs WHERE user_id = ?",
  )
    .bind(user.id)
    .first();
  if (!config) {
    return c.json(
      { error: "not_initialized", message: "Vault+ must be set up first" },
      400,
    );
  }

  const parsed = safeItemCreateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const id = parsed.data.id ?? crypto.randomUUID();
  const r2BlobKey = `safe/${user.id}/${id}.ovsf`;
  const now = new Date().toISOString();

  // Idempotent retry: the client may resend the same create (same
  // client UUID + same encrypted metadata) when the first response
  // was lost. Same owner + same category/metadata/favorite returns
  // the existing item untouched — including while still 'pending',
  // so the blob upload can proceed. A different payload, a trashed
  // row, or another owner's id is a plain 409 (no details leak).
  const existingForRetry = async (): Promise<
    | { kind: "return"; row: SafeItemRow }
    | { kind: "conflict" }
    | { kind: "absent" }
  > => {
    const existing = await c.env.DB.prepare(
      "SELECT * FROM personal_safe_items WHERE id = ?",
    )
      .bind(id)
      .first<SafeItemRow>();
    if (!existing) return { kind: "absent" };
    if (
      existing.user_id !== user.id ||
      existing.deleted_at !== null ||
      existing.category !== parsed.data.category ||
      existing.encrypted_metadata !== parsed.data.encryptedMetadata ||
      existing.favorite !== (parsed.data.favorite ? 1 : 0)
    ) {
      return { kind: "conflict" };
    }
    return { kind: "return", row: existing };
  };

  if (parsed.data.id) {
    const prior = await existingForRetry();
    if (prior.kind === "return") {
      return c.json(
        { id, revisionDate: prior.row.revision_date, status: prior.row.status },
        200,
      );
    }
    if (prior.kind === "conflict") {
      return c.json({ error: "conflict" }, 409);
    }
  }

  try {
    await c.env.DB.prepare(
      `INSERT INTO personal_safe_items (
        id, user_id, status, category, encrypted_metadata, r2_blob_key, r2_thumb_key,
        blob_size_bytes, thumb_size_bytes, blob_sha256, favorite, deleted_at, revision_date, created_at, updated_at
      ) VALUES (?, ?, 'pending', ?, ?, ?, NULL, 0, 0, NULL, ?, NULL, ?, ?, ?)`,
    )
      .bind(
        id,
        user.id,
        parsed.data.category,
        parsed.data.encryptedMetadata,
        r2BlobKey,
        parsed.data.favorite ? 1 : 0,
        now,
        now,
        now,
      )
      .run();
  } catch {
    // Lost a create race on the primary key: re-read and apply the
    // same idempotency / conflict rules as above.
    const raced = await existingForRetry();
    if (raced.kind === "return") {
      return c.json(
        { id, revisionDate: raced.row.revision_date, status: raced.row.status },
        200,
      );
    }
    return c.json({ error: "conflict" }, 409);
  }

  return c.json({ id, revisionDate: now, status: "pending" }, 201);
});

safeRoutes.put("/api/openvault/safe/items/:id/blob", async (c) => {
  const user = c.get("user");
  const itemId = c.req.param("id");
  const maxFileBytes = parseIntOr(c.env.SAFE_MAX_FILE_BYTES, 5 * 1024 * 1024);

  const row = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_items WHERE id = ? AND user_id = ?",
  )
    .bind(itemId, user.id)
    .first<SafeItemRow>();
  if (!row || row.deleted_at !== null) {
    return c.json({ error: "not_found" }, 404);
  }

  const read = await readBoundedOvsfBody(
    c.req.raw,
    maxFileBytes + OVSF_OVERHEAD_MARGIN,
  );
  if (!read.ok) {
    return c.json({ error: read.error, message: read.message }, read.status);
  }

  // M-BE-7: total Safe storage quota per user (counts blobs + thumbnails
  // of all non-deleted items; re-uploading replaces the old blob size).
  const maxSafeBytes = Math.max(
    1,
    parseIntOr(c.env.MAX_SAFE_BYTES_PER_USER, DEFAULT_MAX_SAFE_BYTES_PER_USER),
  );
  const usedBytes = await safeUsageBytes(c.env.DB, user.id);
  const replacedBytes = row.status === "ready" ? row.blob_size_bytes : 0;
  if (usedBytes - replacedBytes + read.bytes.byteLength > maxSafeBytes) {
    return c.json(
      { error: "quota_exceeded", message: "Vault+ storage quota for this account has been reached" },
      413,
    );
  }

  // Conditional replace (quick-note edit): with an expected revision
  // header the new bytes go to a fresh versioned R2 key first and the
  // DB row only switches to it if the revision still matches — a
  // conflict deletes the new object and leaves the live blob intact.
  // Without the header the legacy in-place key is used unchanged.
  const expectedRevision = expectedRevisionOf(
    c.req.header("x-expected-revision-date"),
  );
  const uploadKey = `safe/${user.id}/${itemId}.${crypto.randomUUID()}.ovsf`;

  await c.env.SAFE_FILES.put(uploadKey, read.bytes, {
    httpMetadata: {
      contentType: "application/octet-stream",
    },
    customMetadata: {
      itemId,
      userId: user.id,
      sha256: read.sha256,
      kind: "blob",
    },
  });

  const now = new Date().toISOString();
  // M-BE-7 + follow-up M-BE-8: the pre-check above is only a fast path.
  // tryFinalizeSafeUpload is the atomic enforcement — if a concurrent
  // upload consumed the remaining quota first, it returns false and the
  // just-uploaded R2 object is removed again instead of overshooting.
  // The same conditional UPDATE carries the expected-revision guard.
  const finalized = await tryFinalizeSafeUpload(c.env.DB, {
    itemId,
    userId: user.id,
    kind: "blob",
    newSizeBytes: read.bytes.byteLength,
    sha256: read.sha256,
    r2BlobKey: uploadKey,
    expectedRevisionDate: expectedRevision ?? undefined,
    maxBytes: maxSafeBytes,
    nowIso: now,
  });
  if (!finalized) {
    await c.env.SAFE_FILES.delete(uploadKey);
    const latest = await c.env.DB.prepare(
      "SELECT * FROM personal_safe_items WHERE id = ? AND user_id = ?",
    )
      .bind(itemId, user.id)
      .first<SafeItemRow>();
    if (!latest || latest.deleted_at !== null) {
      return c.json({ error: "not_found" }, 404);
    }
    if (expectedRevision && latest.revision_date !== expectedRevision) {
      return c.json(
        {
          ...revisionConflictBody(latest),
          category: latest.category,
          favorite: latest.favorite === 1,
        },
        409,
      );
    }
    return c.json(
      { error: "quota_exceeded", message: "Vault+ storage quota for this account has been reached" },
      413,
    );
  }

  if (row.r2_blob_key && row.r2_blob_key !== uploadKey) {
    // Row now points at the versioned key; drop the superseded object.
    await c.env.SAFE_FILES.delete(row.r2_blob_key);
  }

  return c.json(
    serializeSafeItem({
      ...row,
      status: "ready",
      r2_blob_key: uploadKey,
      blob_size_bytes: read.bytes.byteLength,
      blob_sha256: read.sha256,
      revision_date: now,
      updated_at: now,
    }),
  );
});

safeRoutes.put("/api/openvault/safe/items/:id/thumbnail", async (c) => {
  const user = c.get("user");
  const itemId = c.req.param("id");
  const maxThumbBytes = parseIntOr(c.env.SAFE_MAX_THUMB_BYTES, 128 * 1024);

  const row = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_items WHERE id = ? AND user_id = ?",
  )
    .bind(itemId, user.id)
    .first<SafeItemRow>();
  if (!row || row.deleted_at !== null) {
    return c.json({ error: "not_found" }, 404);
  }

  const read = await readBoundedOvsfBody(
    c.req.raw,
    maxThumbBytes + OVSF_OVERHEAD_MARGIN,
  );
  if (!read.ok) {
    return c.json({ error: read.error, message: read.message }, read.status);
  }

  // M-BE-7: total Safe storage quota per user (see blob upload above).
  const maxSafeBytes = Math.max(
    1,
    parseIntOr(c.env.MAX_SAFE_BYTES_PER_USER, DEFAULT_MAX_SAFE_BYTES_PER_USER),
  );
  const usedBytes = await safeUsageBytes(c.env.DB, user.id);
  if (usedBytes - row.thumb_size_bytes + read.bytes.byteLength > maxSafeBytes) {
    return c.json(
      { error: "quota_exceeded", message: "Vault+ storage quota for this account has been reached" },
      413,
    );
  }

  const r2ThumbKey = `safe/${user.id}/${itemId}.${crypto.randomUUID()}.thumb.ovsf`;
  await c.env.SAFE_FILES.put(r2ThumbKey, read.bytes, {
    httpMetadata: {
      contentType: "application/octet-stream",
    },
    customMetadata: {
      itemId,
      userId: user.id,
      sha256: read.sha256,
      kind: "thumb",
    },
  });

  const now = new Date().toISOString();
  // M-BE-7 + follow-up M-BE-8: atomic quota enforcement (see blob upload).
  const finalized = await tryFinalizeSafeUpload(c.env.DB, {
    itemId,
    userId: user.id,
    kind: "thumb",
    newSizeBytes: read.bytes.byteLength,
    r2ThumbKey,
    maxBytes: maxSafeBytes,
    nowIso: now,
  });
  if (!finalized) {
    await c.env.SAFE_FILES.delete(r2ThumbKey);
    const latest = await c.env.DB.prepare(
      "SELECT deleted_at FROM personal_safe_items WHERE id = ? AND user_id = ?",
    )
      .bind(itemId, user.id)
      .first<{ deleted_at: string | null }>();
    if (!latest || latest.deleted_at !== null) {
      return c.json({ error: "not_found" }, 404);
    }
    return c.json(
      { error: "quota_exceeded", message: "Vault+ storage quota for this account has been reached" },
      413,
    );
  }

  if (row.r2_thumb_key && row.r2_thumb_key !== r2ThumbKey) {
    await c.env.SAFE_FILES.delete(row.r2_thumb_key);
  }

  return c.json({
    ok: true,
    thumbSizeBytes: read.bytes.byteLength,
    revisionDate: now,
  });
});

safeRoutes.get("/api/openvault/safe/items/:id/blob", async (c) => {
  const user = c.get("user");
  const itemId = c.req.param("id");

  const row = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_items WHERE id = ? AND user_id = ? AND status = 'ready'",
  )
    .bind(itemId, user.id)
    .first<SafeItemRow>();
  if (!row) {
    return c.json({ error: "not_found" }, 404);
  }

  const object = await c.env.SAFE_FILES.get(row.r2_blob_key);
  if (!object) {
    return c.json({ error: "blob_not_found" }, 404);
  }

  return new Response(object.body, {
    status: 200,
    headers: {
      "Content-Type": "application/octet-stream",
      "Content-Length": String(object.size),
      "Cache-Control": "no-store, no-cache, must-revalidate, private",
      "X-Content-Type-Options": "nosniff",
    },
  });
});

safeRoutes.get("/api/openvault/safe/items/:id/thumbnail", async (c) => {
  const user = c.get("user");
  const itemId = c.req.param("id");

  const row = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_items WHERE id = ? AND user_id = ? AND status = 'ready'",
  )
    .bind(itemId, user.id)
    .first<SafeItemRow>();
  if (!row || !row.r2_thumb_key) {
    return c.json({ error: "not_found" }, 404);
  }

  const object = await c.env.SAFE_FILES.get(row.r2_thumb_key);
  if (!object) {
    return c.json({ error: "thumbnail_not_found" }, 404);
  }

  return new Response(object.body, {
    status: 200,
    headers: {
      "Content-Type": "application/octet-stream",
      "Content-Length": String(object.size),
      "Cache-Control": "no-store, no-cache, must-revalidate, private",
      "X-Content-Type-Options": "nosniff",
    },
  });
});

safeRoutes.put("/api/openvault/safe/items/:id", async (c) => {
  const user = c.get("user");
  const itemId = c.req.param("id");
  const parsed = safeItemUpdateSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_items WHERE id = ? AND user_id = ?",
  )
    .bind(itemId, user.id)
    .first<SafeItemRow>();
  if (!existing) {
    return c.json({ error: "not_found" }, 404);
  }

  const nextCategory = parsed.data.category ?? existing.category;
  const nextMeta = parsed.data.encryptedMetadata ?? existing.encrypted_metadata;
  const nextFav =
    parsed.data.favorite !== undefined
      ? parsed.data.favorite
        ? 1
        : 0
      : existing.favorite;
  const now = new Date().toISOString();

  const expectedRevision = expectedRevisionOf(parsed.data.expectedRevisionDate);
  const updated = expectedRevision
    ? await c.env.DB.prepare(
        "UPDATE personal_safe_items SET category = ?, encrypted_metadata = ?, favorite = ?, revision_date = ?, updated_at = ? WHERE id = ? AND user_id = ? AND revision_date = ?",
      )
        .bind(nextCategory, nextMeta, nextFav, now, now, itemId, user.id, expectedRevision)
        .run()
    : await c.env.DB.prepare(
        "UPDATE personal_safe_items SET category = ?, encrypted_metadata = ?, favorite = ?, revision_date = ?, updated_at = ? WHERE id = ? AND user_id = ?",
      )
        .bind(nextCategory, nextMeta, nextFav, now, now, itemId, user.id)
        .run();
  if (expectedRevision && d1ChangesOf(updated) === 0) {
    const latest = await c.env.DB.prepare(
      "SELECT * FROM personal_safe_items WHERE id = ? AND user_id = ?",
    )
      .bind(itemId, user.id)
      .first<SafeItemRow>();
    if (!latest) {
      return c.json({ error: "not_found" }, 404);
    }
    return c.json(
      {
        ...revisionConflictBody(latest),
        category: latest.category,
        favorite: latest.favorite === 1,
      },
      409,
    );
  }

  return c.json(
    serializeSafeItem({
      ...existing,
      category: nextCategory,
      encrypted_metadata: nextMeta,
      favorite: nextFav,
      revision_date: now,
      updated_at: now,
    }),
  );
});

safeRoutes.put("/api/openvault/safe/items/:id/delete", async (c) => {
  const user = c.get("user");
  const itemId = c.req.param("id");
  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_items WHERE id = ? AND user_id = ?",
  )
    .bind(itemId, user.id)
    .first<SafeItemRow>();
  if (!existing) {
    return c.json({ error: "not_found" }, 404);
  }

  const now = new Date().toISOString();
  await c.env.DB.prepare(
    "UPDATE personal_safe_items SET deleted_at = ?, revision_date = ?, updated_at = ? WHERE id = ? AND user_id = ?",
  )
    .bind(now, now, now, itemId, user.id)
    .run();

  return c.body(null, 204);
});

safeRoutes.put("/api/openvault/safe/items/:id/restore", async (c) => {
  const user = c.get("user");
  const itemId = c.req.param("id");
  const existing = await c.env.DB.prepare(
    "SELECT * FROM personal_safe_items WHERE id = ? AND user_id = ?",
  )
    .bind(itemId, user.id)
    .first<SafeItemRow>();
  if (!existing) {
    return c.json({ error: "not_found" }, 404);
  }

  const now = new Date().toISOString();
  await c.env.DB.prepare(
    "UPDATE personal_safe_items SET deleted_at = NULL, revision_date = ?, updated_at = ? WHERE id = ? AND user_id = ?",
  )
    .bind(now, now, itemId, user.id)
    .run();

  return c.json(
    serializeSafeItem({
      ...existing,
      deleted_at: null,
      revision_date: now,
      updated_at: now,
    }),
  );
});

safeRoutes.delete("/api/openvault/safe/items/:id", async (c) => {
  const user = c.get("user");
  const itemId = c.req.param("id");
  const existing = await c.env.DB.prepare(
    "SELECT id, r2_blob_key, r2_thumb_key FROM personal_safe_items WHERE id = ? AND user_id = ?",
  )
    .bind(itemId, user.id)
    .first<{ id: string; r2_blob_key: string; r2_thumb_key: string | null }>();
  if (!existing) {
    return c.json({ error: "not_found" }, 404);
  }

  const keys = [existing.r2_blob_key];
  if (existing.r2_thumb_key) keys.push(existing.r2_thumb_key);
  await c.env.SAFE_FILES.delete(keys);

  await c.env.DB.prepare(
    "DELETE FROM personal_safe_items WHERE id = ? AND user_id = ?",
  )
    .bind(itemId, user.id)
    .run();

  return c.body(null, 204);
});

safeRoutes.delete("/api/openvault/safe/reset", async (c) => {
  const user = c.get("user");
  const parsed = safeResetSchema.safeParse(
    await c.req.json().catch(() => null),
  );
  if (!parsed.success) {
    return c.json(
      { error: "validation_error", details: parsed.error.flatten().fieldErrors },
      400,
    );
  }

  const ip = getClientIp(c.req.raw.headers);
  const rlKey = await makeRateLimitKey("safe_reset", ip, user.id);
  const rl = await checkRateLimit(c.env.DB, rlKey);
  if (!rl.allowed) {
    return c.json(
      {
        error: "rate_limited",
        message: `Too many reset attempts. Try again in ${rl.retryAfterSeconds}s`,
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

  // Delete all R2 objects under safe/<userId>/
  let cursor: string | undefined;
  do {
    const listed = await c.env.SAFE_FILES.list({
      prefix: `safe/${user.id}/`,
      cursor,
      limit: 100,
    });
    if (listed.objects.length > 0) {
      await c.env.SAFE_FILES.delete(listed.objects.map((o) => o.key));
    }
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);

  const now = new Date().toISOString();
  await c.env.DB.batch([
    c.env.DB.prepare("DELETE FROM personal_safe_items WHERE user_id = ?").bind(
      user.id,
    ),
    c.env.DB.prepare(
      "DELETE FROM personal_safe_folders WHERE user_id = ?",
    ).bind(user.id),
    c.env.DB.prepare(
      "DELETE FROM personal_safe_labels WHERE user_id = ?",
    ).bind(user.id),
    c.env.DB.prepare(
      "DELETE FROM personal_safe_preferences WHERE user_id = ?",
    ).bind(user.id),
    c.env.DB.prepare(
      "DELETE FROM personal_safe_wrappers WHERE user_id = ?",
    ).bind(user.id),
    c.env.DB.prepare(
      "DELETE FROM personal_safe_configs WHERE user_id = ?",
    ).bind(user.id),
    c.env.DB.prepare(
      "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
    ).bind(
      crypto.randomUUID(),
      user.id,
      "safe_reset",
      (await sha256Hex(ip)).slice(0, 32),
      (c.req.header("User-Agent") ?? "unknown").slice(0, 200),
      now,
    ),
  ]);

  return c.json({ ok: true, resetAt: now });
});
