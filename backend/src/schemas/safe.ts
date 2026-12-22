import { z } from "zod";
import { cipherStringSchema } from "./bitwarden.js";

export const safeCategorySchema = z.enum([
  "id_card",
  "passport",
  "driver_license",
  "medical",
  "financial",
  "photo",
  "other",
]);

const saltB64Schema = z
  .string()
  .min(16)
  .max(64)
  .regex(/^[A-Za-z0-9+/=]+$/, "Invalid Base64 salt");

/**
 * PIN verifier hash (follow-up to H-BE-4, spec §9.6): the client sends a
 * Base64 verifier to unlock-attempt; the server stores ONLY its SHA-256
 * hex digest (64 lowercase hex chars) so a DB leak hands out no
 * replayable verifier. NULL/absent = legacy config (no verifier yet).
 */
export const pinVerifierHashSchema = z
  .string()
  .length(64)
  .regex(/^[0-9a-f]{64}$/, "pinVerifierHash must be a lowercase SHA-256 hex digest");

/**
 * Which secret kind wraps the Safe key: a 6-digit PIN (Extension) or a
 * long passphrase (Android). Optional for old clients; absent on a
 * credential change clears the stored type back to unknown (NULL)
 * instead of leaving a stale label on the new wrapper.
 */
export const safeCredentialTypeSchema = z.enum(["pin", "passphrase"]);

/**
 * One Vault+ wrapper (migration 0009): the Safe key wrapped under
 * either the account master password ('master', Android + Extension)
 * or a 6-digit PIN ('pin', Extension only — Android never uses a
 * PIN). verifierHash is mandatory: dual wrappers are always in
 * verifier mode, so the wrapped key is only released by a successful
 * unlock-attempt under the shared lockout counters.
 */
export const safeWrapperKindSchema = z.enum(["master", "pin"]);

export const safeWrapperSchema = z.object({
  kdfType: z.union([z.literal(0), z.literal(1)]),
  kdfIterations: z.number().int().min(1).max(2_000_000),
  kdfMemory: z.number().int().min(15).max(1024).nullable().optional(),
  kdfParallelism: z.number().int().min(1).max(16).nullable().optional(),
  salt: saltB64Schema,
  encryptedSafeKey: cipherStringSchema,
  verifierHash: pinVerifierHashSchema,
});

export const safeWrappersSchema = z
  .object({
    master: safeWrapperSchema.optional(),
    pin: safeWrapperSchema.optional(),
  })
  .refine((w) => w.master !== undefined || w.pin !== undefined, {
    message: "At least one wrapper (master or pin) is required",
  });

/** Add/replace one wrapper (migration, PIN change). Master re-auth. */
export const safeWrapperUpdateSchema = z.object({
  masterPasswordHash: z.string().min(16).max(512),
  wrapper: safeWrapperSchema,
});

/** Remove the PIN wrapper. Master re-auth; master cannot be removed. */
export const safeWrapperDeleteSchema = z.object({
  masterPasswordHash: z.string().min(16).max(512),
});

export const safeSetupSchema = z.object({
  kdfType: z.union([z.literal(0), z.literal(1)]).default(1),
  kdfIterations: z.number().int().min(1).max(2_000_000),
  kdfMemory: z.number().int().min(15).max(1024).nullable().optional(),
  kdfParallelism: z.number().int().min(1).max(16).nullable().optional(),
  passcodeSalt: saltB64Schema,
  passcodeEncryptedSafeKey: cipherStringSchema,
  credentialType: safeCredentialTypeSchema.optional(),
  pinVerifierHash: pinVerifierHashSchema.optional(),
  // Dual wrappers (migration 0009). The legacy passcode fields above
  // mirror the master wrapper for old clients.
  wrappers: safeWrappersSchema.optional(),
  // When a master wrapper is created at setup, clients send the
  // master-password hash so the server proves the wrapper secret is
  // the account master password before creating the safe.
  masterPasswordHash: z.string().min(16).max(512).optional(),
  recoverySalt: saltB64Schema,
  recoveryKdfIterations: z.number().int().min(100_000).max(1_000_000).default(100_000),
  recoveryEncryptedSafeKey: cipherStringSchema,
  autoLockMinutes: z.number().int().min(1).max(15).optional().default(3),
});

export const safePasscodeUpdateSchema = z.object({
  mode: z.enum(["change", "recovery"]).default("change"),
  // H-BE-3: re-authentication with the master password hash is mandatory
  // for passcode changes, exactly like changing the master password.
  // Clients must send the CURRENT masterPasswordHash here.
  masterPasswordHash: z.string().min(16).max(512),
  kdfType: z.union([z.literal(0), z.literal(1)]).default(1),
  kdfIterations: z.number().int().min(1).max(2_000_000),
  kdfMemory: z.number().int().min(15).max(1024).nullable().optional(),
  kdfParallelism: z.number().int().min(1).max(16).nullable().optional(),
  passcodeSalt: saltB64Schema,
  passcodeEncryptedSafeKey: cipherStringSchema,
  // Follow-up H-BE-4: a passcode change is the upgrade point for the PIN
  // verifier. Supplying pinVerifierHash stores it; omitting it CLEARS
  // any stored verifier (the old PIN's verifier must not survive a PIN
  // change) and the config falls back to the legacy flow until a newer
  // client supplies a verifier again.
  pinVerifierHash: pinVerifierHashSchema.optional(),
  credentialType: safeCredentialTypeSchema.optional(),
  // When present, replaces the whole wrapper set (recovery resets
  // both secrets). When absent (old client), existing wrappers are
  // deleted: a legacy passcode change must revoke the old secrets.
  wrappers: safeWrappersSchema.optional(),
  recoverySalt: saltB64Schema.optional(),
  recoveryKdfIterations: z.number().int().min(100_000).max(1_000_000).optional(),
  recoveryEncryptedSafeKey: cipherStringSchema.optional(),
});

// Recovery Key flow (H-BE-3): separate from the passcode change. Only this
// endpoint may clear the lockout counters, and only after the master
// password hash re-authenticates the account owner.
export const safeRecoverSchema = z.object({
  masterPasswordHash: z.string().min(16).max(512),
  kdfType: z.union([z.literal(0), z.literal(1)]).default(1),
  kdfIterations: z.number().int().min(1).max(2_000_000),
  kdfMemory: z.number().int().min(15).max(1024).nullable().optional(),
  kdfParallelism: z.number().int().min(1).max(16).nullable().optional(),
  passcodeSalt: saltB64Schema,
  passcodeEncryptedSafeKey: cipherStringSchema,
  pinVerifierHash: pinVerifierHashSchema.optional(),
  credentialType: safeCredentialTypeSchema.optional(),
  // When present, replaces the whole wrapper set (recovery resets
  // both secrets). When absent (old client), existing wrappers are
  // deleted: a legacy passcode change must revoke the old secrets.
  wrappers: safeWrappersSchema.optional(),
  recoverySalt: saltB64Schema.optional(),
  recoveryKdfIterations: z.number().int().min(100_000).max(1_000_000).optional(),
  recoveryEncryptedSafeKey: cipherStringSchema.optional(),
});

const pinVerifierB64Schema = z
  .string()
  .min(40)
  .max(48)
  .regex(/^[A-Za-z0-9+/]+={0,2}$/, "Invalid Base64 PIN verifier");

/**
 * Vault+ unlock attempt (follow-up to H-BE-4, spec §9.6). Exactly ONE of
 * the two fields must be present:
 * - `{ verifier }` (new): the client sends the Base64 PIN verifier
 *   derived from the PIN (`deriveSafePinVerifier`); the SERVER decides
 *   success/failure by comparing its SHA-256 hash to the stored
 *   `pin_verifier_hash`. Required when the config has a verifier.
 * - `{ success }` (legacy): the client merely REPORTS the outcome.
 *   Accepted ONLY for configs without a verifier (old clients / old
 *   configs); the server cannot verify anything in this mode and the
 *   lockout remains UX-only there. Sending `success` for a
 *   verifier-enabled config is rejected with `verifier_required`.
 * Sending both, or neither, is a validation error.
 */
export const safeUnlockAttemptSchema = z
  .object({
    success: z.boolean().optional(),
    verifier: pinVerifierB64Schema.optional(),
    // Backfill hint for legacy configs whose credential type is still
    // unknown: stored only when the verifier proves the secret, and
    // only while the stored type is NULL. Ignored otherwise.
    credentialType: safeCredentialTypeSchema.optional(),
    // Which wrapper the verifier proves. Absent/'legacy' = the legacy
    // single passcode wrapper (old clients and unmigrated configs).
    // 'master'/'pin' require { verifier } and a stored wrapper row.
    wrapper: z.enum(["master", "pin", "legacy"]).optional(),
  })
  .refine((d) => (d.success !== undefined) !== (d.verifier !== undefined), {
    message: "Exactly one of 'success' (legacy) or 'verifier' must be provided",
  });

/** Step-up re-auth for downloading a backup file (sensitive export, M-CR-3). */
export const backupDownloadSchema = z.object({
  // R2 key, must start with `backups/<own user id>/` — enforced in the handler.
  key: z.string().min(1).max(512),
  // Current masterPasswordHash. NEVER put it in a URL/query string; this
  // endpoint is POST with a JSON body for exactly that reason.
  masterPasswordHash: z.string().min(16).max(512),
});

export const safeSettingsPatchSchema = z.object({
  autoLockMinutes: z.number().int().min(1).max(15),
});

/**
 * Optimistic-concurrency guard (offline outbox sync): when the client
 * sends a non-empty expectedRevisionDate, the update only applies if the
 * stored revision_date still matches; otherwise the server answers 409
 * with the current revision + encrypted metadata so the client can
 * rebase. Absent/null/empty = legacy unconditional update, EXCEPT for
 * preferences where ''/null explicitly means "expect no row yet".
 */
export const expectedRevisionDateSchema = z
  .string()
  .max(64)
  .nullable()
  .optional();

export const safeItemCreateSchema = z.object({
  // Optional client-generated id: makes create retries idempotent
  // (same id + same owner + same payload returns the existing item).
  id: z.string().uuid().nullable().optional(),
  category: safeCategorySchema.default("other"),
  encryptedMetadata: cipherStringSchema,
  favorite: z.boolean().optional().default(false),
});

export const safeItemUpdateSchema = z.object({
  category: safeCategorySchema.optional(),
  encryptedMetadata: cipherStringSchema.optional(),
  favorite: z.boolean().optional(),
  expectedRevisionDate: expectedRevisionDateSchema,
});

/**
 * Vault+ folder entity: the client encrypts {"v":1,"name":...} with the
 * Vault+ safe key, so the server only ever stores a CipherString and
 * never a plaintext folder name. The optional client-generated id makes
 * creates idempotent across retries (same id + same owner = same folder).
 */
const safeFolderMetadataSchema = cipherStringSchema.max(4096);

export const safeFolderCreateSchema = z.object({
  id: z.string().uuid().optional(),
  encryptedMetadata: safeFolderMetadataSchema,
});

export const safeFolderUpdateSchema = z.object({
  encryptedMetadata: safeFolderMetadataSchema,
  expectedRevisionDate: expectedRevisionDateSchema,
});

/** Vault+ label entity: same encrypted-metadata model as folders. */
export const safeLabelCreateSchema = safeFolderCreateSchema;
export const safeLabelUpdateSchema = safeFolderUpdateSchema;

/** Vault+ filter preferences: one encrypted blob per user. */
export const safePreferencesUpdateSchema = z.object({
  encryptedMetadata: cipherStringSchema.max(16384),
  expectedRevisionDate: expectedRevisionDateSchema,
});

/** Replace only the Vault+ recovery-key wrapping (master-password re-auth). */
export const safeRecoveryKeyUpdateSchema = z.object({
  masterPasswordHash: z.string().min(16).max(512),
  recoverySalt: saltB64Schema,
  recoveryKdfIterations: z.number().int().min(100_000).max(1_000_000),
  recoveryEncryptedSafeKey: cipherStringSchema,
});

export const safeResetSchema = z.object({
  masterPasswordHash: z.string().min(16).max(512),
});
