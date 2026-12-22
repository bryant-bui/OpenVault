import type { AppEnv } from "../env.js";
import type { SafeConfigRow, SafeItemRow } from "../routes/safe.js";
import { sha256Hex } from "../security/password.js";
import {
  serializeCipher,
  serializeFolder,
  type CipherRow,
  type FolderRow,
  type UserRow,
} from "./serializer.js";

export interface BackupRunResult {
  key: string;
  sha256: string;
  folderCount: number;
  cipherCount: number;
  safeItemCount: number;
  bytes: number;
  prunedCount: number;
  createdAt: string;
}

/**
 * Per-user Zero-Knowledge encrypted vault snapshot, D1 -> Cloudflare R2 (H-BE-2).
 *
 * A backup contains ONLY the requesting user's own data. There is no
 * global snapshot anymore, no cross-user listing, and no global
 * `userCount` / `cipherCount` anywhere in the API responses.
 *
 * ---------------------------------------------------------------------------
 * HONEST LIMITATION — READ BEFORE OPERATING THIS:
 * This file is NOT additionally encrypted with the user's key, and the
 * server CANNOT encrypt it that way: in this zero-knowledge design the
 * server never holds the user's master key or any key that could wrap the
 * snapshot. What the file does contain is the user's own vault material in
 * exactly the form the server already stores it — ciphers, folders and
 * Vault+ metadata that are already encrypted with keys only the user
 * holds, plus the KDF parameters and wrapped (encrypted) symmetric /
 * private keys needed to restore offline. It deliberately EXCLUDES
 * `master_password_hash`, `password_salt`, `security_stamp` and
 * `refresh_tokens`.
 * Consequence: anyone who obtains a backup file can offline brute-force
 * the owner's master password using the bundled KDF parameters, with no
 * rate limit. The backup's confidentiality therefore rests ENTIRELY on
 * the R2 bucket staying PRIVATE: no public bucket access, no r2.dev /
 * custom-domain public serving, no presigned GET route (none exists).
 * If the bucket ever becomes public, treat every backup as compromised
 * and have every user change their master password.
 *
 * CLIENT-ENCRYPTED ALTERNATIVE (follow-up, spec §9.7, docs/backup-encryption.md):
 * clients that want a backup the server cannot read at all can encrypt
 * the snapshot THEMSELVES with a dedicated backup key
 * (`@openvault/crypto-core`: `encryptBackupPayload`, OV BK v1 envelope)
 * and upload the opaque blob via POST /api/openvault/backups/upload
 * (`uploadClientEncryptedBackup` below). The server stores the blob and
 * its key fingerprint only. That mode is opt-in; this legacy
 * server-generated snapshot remains available as a fallback, and its
 * responses now say so explicitly (`encryption: "legacy-server-snapshot"`
 * + warning) instead of letting the name "encrypted backup" imply more.
 * What is deliberately NOT offered: encrypting the snapshot with a
 * SERVER-held key. That would break zero-knowledge while looking secure.
 * ---------------------------------------------------------------------------
 */
export async function runEncryptedR2Backup(
  env: AppEnv,
  trigger: "cron" | "manual",
  userId: string,
): Promise<BackupRunResult> {
  const now = new Date();
  const createdAt = now.toISOString();
  const datePrefix = createdAt.slice(0, 10);
  const safeTs = createdAt.replace(/[:.]/g, "-");

  const [
    userRes,
    foldersRes,
    ciphersRes,
    safeConfigsRes,
    safeItemsRes,
    safeFoldersRes,
    safeLabelsRes,
    safePrefsRes,
  ] = await Promise.all([
    env.DB.prepare(
      "SELECT id, email, username, name, master_password_hint, symmetric_key, public_key, private_key, kdf_type, kdf_iterations, kdf_memory, kdf_parallelism, kdf_salt, recovery_encrypted_key, recovery_salt, recovery_kdf_iterations, revision_date, created_at, updated_at FROM users WHERE id = ?",
    )
      .bind(userId)
      .first<
        Omit<
          UserRow,
          "master_password_hash" | "password_salt" | "server_kdf_iterations" | "security_stamp" | "recovery_verifier_hash"
        >
      >(),
    env.DB.prepare("SELECT * FROM folders WHERE user_id = ? ORDER BY created_at ASC")
      .bind(userId)
      .all<FolderRow>(),
    env.DB.prepare("SELECT * FROM ciphers WHERE user_id = ? ORDER BY created_at ASC")
      .bind(userId)
      .all<CipherRow>(),
    env.DB.prepare("SELECT * FROM personal_safe_configs WHERE user_id = ? ORDER BY created_at ASC")
      .bind(userId)
      .all<SafeConfigRow>(),
    env.DB.prepare(
      "SELECT * FROM personal_safe_items WHERE user_id = ? AND status = 'ready' ORDER BY created_at ASC",
    )
      .bind(userId)
      .all<SafeItemRow>(),
    env.DB.prepare(
      "SELECT id, user_id, encrypted_metadata, revision_date, created_at, updated_at FROM personal_safe_folders WHERE user_id = ? ORDER BY created_at ASC",
    )
      .bind(userId)
      .all<{
        id: string;
        user_id: string;
        encrypted_metadata: string;
        revision_date: string;
        created_at: string;
        updated_at: string;
      }>(),
    env.DB.prepare(
      "SELECT id, user_id, encrypted_metadata, revision_date, created_at, updated_at FROM personal_safe_labels WHERE user_id = ? ORDER BY created_at ASC",
    )
      .bind(userId)
      .all<{
        id: string;
        user_id: string;
        encrypted_metadata: string;
        revision_date: string;
        created_at: string;
        updated_at: string;
      }>(),
    env.DB.prepare(
      "SELECT user_id, encrypted_metadata, revision_date, created_at, updated_at FROM personal_safe_preferences WHERE user_id = ?",
    )
      .bind(userId)
      .first<{
        user_id: string;
        encrypted_metadata: string;
        revision_date: string;
        created_at: string;
        updated_at: string;
      }>(),
  ]);

  const user = userRes;
  if (!user) {
    throw new Error("Backup requested for unknown user");
  }
  const folders = foldersRes.results ?? [];
  const ciphers = ciphersRes.results ?? [];
  const safeConfigs = safeConfigsRes.results ?? [];
  const safeItems = safeItemsRes.results ?? [];
  const safeFolders = safeFoldersRes.results ?? [];
  const safeLabels = safeLabelsRes.results ?? [];
  const safePrefs = safePrefsRes ?? null;

  const snapshot = {
    schemaVersion: 2,
    format: "openvault-zero-knowledge-snapshot",
    createdAt,
    trigger,
    userId: user.id,
    user: {
      id: user.id,
      email: user.email,
      username: user.username ?? null,
      name: user.name,
      masterPasswordHint: user.master_password_hint,
      key: user.symmetric_key,
      publicKey: user.public_key,
      privateKey: user.private_key,
      kdf: user.kdf_type,
      kdfIterations: user.kdf_iterations,
      kdfMemory: user.kdf_memory,
      kdfParallelism: user.kdf_parallelism,
      kdfSalt: user.kdf_salt ?? null,
      recoveryEncryptedKey: user.recovery_encrypted_key ?? null,
      recoverySalt: user.recovery_salt ?? null,
      recoveryKdfIterations: user.recovery_kdf_iterations ?? null,
      revisionDate: user.revision_date,
      createdAt: user.created_at,
    },
    folders: folders.map((f) => ({
      userId: f.user_id,
      ...serializeFolder(f),
    })),
    ciphers: ciphers.map((c) => ({
      userId: c.user_id,
      ...serializeCipher(c),
    })),
    personalSafeConfigs: safeConfigs.map((sc) => ({
      userId: sc.user_id,
      version: sc.version,
      kdfType: sc.kdf_type,
      kdfIterations: sc.kdf_iterations,
      kdfMemory: sc.kdf_memory,
      kdfParallelism: sc.kdf_parallelism,
      passcodeSalt: sc.passcode_salt,
      passcodeEncryptedSafeKey: sc.passcode_encrypted_safe_key,
      credentialType: sc.credential_type ?? null,
      recoverySalt: sc.recovery_salt,
      recoveryKdfIterations: sc.recovery_kdf_iterations,
      recoveryEncryptedSafeKey: sc.recovery_encrypted_safe_key,
      autoLockMinutes: sc.auto_lock_minutes,
      revisionDate: sc.revision_date,
      createdAt: sc.created_at,
    })),
    personalSafeItems: safeItems.map((si) => ({
      id: si.id,
      userId: si.user_id,
      category: si.category,
      encryptedMetadata: si.encrypted_metadata,
      r2BlobKey: si.r2_blob_key,
      r2ThumbKey: si.r2_thumb_key,
      blobSizeBytes: si.blob_size_bytes,
      thumbSizeBytes: si.thumb_size_bytes,
      blobSha256: si.blob_sha256,
      favorite: si.favorite === 1,
      deletedAt: si.deleted_at,
      revisionDate: si.revision_date,
      createdAt: si.created_at,
    })),
    personalSafeFolders: safeFolders.map((sf) => ({
      id: sf.id,
      userId: sf.user_id,
      encryptedMetadata: sf.encrypted_metadata,
      revisionDate: sf.revision_date,
      createdAt: sf.created_at,
      updatedAt: sf.updated_at,
    })),
    personalSafeLabels: safeLabels.map((sl) => ({
      id: sl.id,
      userId: sl.user_id,
      encryptedMetadata: sl.encrypted_metadata,
      revisionDate: sl.revision_date,
      createdAt: sl.created_at,
      updatedAt: sl.updated_at,
    })),
    personalSafePreferences: safePrefs
      ? {
          userId: safePrefs.user_id,
          encryptedMetadata: safePrefs.encrypted_metadata,
          revisionDate: safePrefs.revision_date,
          createdAt: safePrefs.created_at,
          updatedAt: safePrefs.updated_at,
        }
      : null,
  };

  const payload = JSON.stringify(snapshot);
  const sha256 = await sha256Hex(payload);
  // Per-user prefix: a user can only ever list / trigger their own keys.
  const key = `backups/${userId}/${datePrefix}/openvault-${safeTs}.json`;

  await env.BACKUPS.put(key, payload, {
    httpMetadata: {
      contentType: "application/json; charset=utf-8",
    },
    customMetadata: {
      mode: "legacy-server-snapshot",
      sha256,
      trigger,
      createdAt,
      cipherCount: String(ciphers.length),
      safeItemCount: String(safeItems.length),
    },
  });

  // Retention pruning, scoped to this user's prefix only.
  const retentionDays = Math.max(1, Number.parseInt(env.BACKUP_RETENTION_DAYS || "30", 10) || 30);
  const cutoffMs = now.getTime() - retentionDays * 24 * 60 * 60 * 1000;
  let prunedCount = 0;

  let cursor: string | undefined;
  do {
    const listed = await env.BACKUPS.list({ prefix: `backups/${userId}/`, cursor, limit: 100 });
    const expiredKeys = listed.objects
      .filter((obj) => obj.key !== key && obj.uploaded.getTime() < cutoffMs)
      .map((obj) => obj.key);

    if (expiredKeys.length > 0) {
      await env.BACKUPS.delete(expiredKeys);
      prunedCount += expiredKeys.length;
    }
    cursor = listed.truncated ? listed.cursor : undefined;
  } while (cursor);

  return {
    key,
    sha256,
    folderCount: folders.length,
    cipherCount: ciphers.length,
    safeItemCount: safeItems.length,
    bytes: new TextEncoder().encode(payload).byteLength,
    prunedCount,
    createdAt,
  };
}

/** Cron entry point: one per-user snapshot per registered user. */
export async function runAllUserBackups(
  env: AppEnv,
  trigger: "cron" | "manual",
): Promise<BackupRunResult[]> {
  const usersRes = await env.DB.prepare("SELECT id FROM users ORDER BY created_at ASC").all<{
    id: string;
  }>();
  const results: BackupRunResult[] = [];
  for (const u of usersRes.results ?? []) {
    results.push(await runEncryptedR2Backup(env, trigger, u.id));
  }
  return results;
}

export interface BackupListItem {
  key: string;
  size: number;
  uploaded: string;
  sha256?: string;
  trigger?: string;
  cipherCount?: string;
  /** "legacy-server-snapshot" | "client-encrypted" (see module doc). */
  mode?: string;
  /** SHA-256 fingerprint of the client backup key (client-encrypted only). */
  keyFingerprint?: string;
}

/** List backups for ONE user only (H-BE-2). Counts are that user's own. */
export async function listR2Backups(
  env: AppEnv,
  userId: string,
  limit = 30,
): Promise<BackupListItem[]> {
  const listed = await env.BACKUPS.list({
    prefix: `backups/${userId}/`,
    limit: Math.min(Math.max(1, limit), 100),
    include: ["customMetadata"],
  });

  return listed.objects
    .map((obj) => ({
      key: obj.key,
      size: obj.size,
      uploaded: obj.uploaded.toISOString(),
      sha256: obj.customMetadata?.sha256,
      trigger: obj.customMetadata?.trigger,
      cipherCount: obj.customMetadata?.cipherCount,
      mode: obj.customMetadata?.mode,
      keyFingerprint: obj.customMetadata?.keyFingerprint,
    }))
    .sort((a, b) => b.uploaded.localeCompare(a.uploaded));
}

export interface ClientEncryptedBackupResult {
  key: string;
  sha256: string;
  mode: "client-encrypted";
  keyFingerprint: string;
  bytes: number;
  createdAt: string;
}

/**
 * Stores a client-encrypted backup blob (follow-up to H-BE-2, spec §9.7).
 *
 * The caller (route handler) has already validated the OV BK v1 envelope
 * magic/version and the fingerprint shape. The server stores the opaque
 * bytes under the user's own prefix and records ONLY the key fingerprint
 * (SHA-256 of the backup key) — it cannot decrypt the blob, and no key
 * material ever reaches this function. Retention pruning for
 * client-encrypted blobs is the same per-user, age-based sweep the
 * legacy snapshot path does; it runs inside `runEncryptedR2Backup`'s
 * pruning loop because both modes share the `backups/<userId>/` prefix.
 */
export async function uploadClientEncryptedBackup(
  env: AppEnv,
  userId: string,
  envelope: Uint8Array,
  keyFingerprint: string,
): Promise<ClientEncryptedBackupResult> {
  const now = new Date();
  const createdAt = now.toISOString();
  const datePrefix = createdAt.slice(0, 10);
  const safeTs = createdAt.replace(/[:.]/g, "-");
  const key = `backups/${userId}/client-encrypted/${datePrefix}/openvault-${safeTs}.ovbk`;
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", envelope));
  const sha256 = Array.from(digest, (b) => b.toString(16).padStart(2, "0")).join("");

  await env.BACKUPS.put(key, envelope, {
    httpMetadata: {
      contentType: "application/octet-stream",
    },
    customMetadata: {
      mode: "client-encrypted",
      keyFingerprint,
      sha256,
      trigger: "manual",
      createdAt,
    },
  });

  return {
    key,
    sha256,
    mode: "client-encrypted",
    keyFingerprint,
    bytes: envelope.byteLength,
    createdAt,
  };
}
