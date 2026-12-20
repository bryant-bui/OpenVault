import { z } from "zod";

/** OpenVault Encryption Type 2 (Bitwarden-compat) or Type 7 (AAD-bound, spec §6.1) */
export const cipherStringSchema = z
  .string()
  .min(10)
  .max(65_536)
  .regex(/^[27]\.[A-Za-z0-9+/=]+\|[A-Za-z0-9+/=]+\|[A-Za-z0-9+/=]+$/, {
    message: "Expected OpenVault Type 2 or Type 7 CipherString",
  });

export const nullableCipherStringSchema = cipherStringSchema.nullable().optional();

// Login identifier: an email OR an account username. The field keeps
// the Bitwarden name `email` for client compatibility; `identifier`
// is accepted as an alias. Format is deliberately loose here so an
// unknown/invalid identifier gets the same anti-enumeration dummy
// response as an unknown email instead of a distinguishing 400.
export const usernameSchema = z
  .string()
  .trim()
  .toLowerCase()
  .regex(/^[a-z0-9][a-z0-9._-]{2,31}$/, "Invalid username");

export const preloginSchema = z
  .object({
    email: z.string().trim().min(1).max(254).optional(),
    identifier: z.string().trim().min(1).max(254).optional(),
  })
  .refine((v) => Boolean(v.email || v.identifier), {
    message: "Identifier is required",
  });

export const registerSchema = z.object({
  email: z.string().trim().email().max(254),
  username: usernameSchema.nullable().optional(),
  name: z.string().trim().max(120).nullable().optional(),
  masterPasswordHash: z.string().min(20).max(512),
  masterPasswordHint: z.string().max(120).nullable().optional(),
  key: cipherStringSchema.optional(),
  userSymmetricKey: cipherStringSchema.optional(),
  kdf: z.union([z.literal(0), z.literal(1)]).default(1),
  kdfIterations: z.number().int().min(1).max(2_000_000),
  kdfMemory: z.number().int().min(15).max(1024).nullable().optional(),
  kdfParallelism: z.number().int().min(1).max(16).nullable().optional(),
  // Follow-up to L-CR-1 (spec §2.5): random per-account KDF salt for NEW
  // accounts. Base64 of 16 or 32 random bytes (24 or 44 chars); the
  // handler verifies the decoded length. Absent = legacy email-derived
  // salt (Bitwarden compat). Stored as-is and returned by prelogin.
  kdfSalt: z
    .string()
    .regex(/^[A-Za-z0-9+/]+={0,2}$/, "Invalid Base64 KDF salt")
    .refine((s) => s.length === 24 || s.length === 44, {
      message: "KDF salt must be Base64 of 16 or 32 bytes",
    })
    .nullable()
    .optional(),
  keys: z
    .object({
      publicKey: z.string().min(100).max(8192),
      encryptedPrivateKey: cipherStringSchema,
    })
    .nullable()
    .optional(),
  userAsymmetricKeys: z
    .object({
      publicKey: z.string().min(100).max(8192),
      encryptedPrivateKey: cipherStringSchema,
    })
    .nullable()
    .optional(),
});

const cipherUriSchema = z.object({
  uri: nullableCipherStringSchema,
  match: z.number().int().min(0).max(5).nullable().optional(),
});

const fido2CredentialSchema = z.object({
  credentialId: cipherStringSchema,
  keyType: cipherStringSchema,
  keyAlgorithm: cipherStringSchema,
  keyCurve: cipherStringSchema,
  keyValue: cipherStringSchema,
  rpId: cipherStringSchema,
  rpName: nullableCipherStringSchema,
  userHandle: nullableCipherStringSchema,
  userName: nullableCipherStringSchema,
  userDisplayName: nullableCipherStringSchema,
  counter: cipherStringSchema,
  discoverable: cipherStringSchema,
  creationDate: z.string().max(64),
});

const cipherLoginSchema = z.object({
  uris: z.array(cipherUriSchema).max(50).nullable().optional(),
  username: nullableCipherStringSchema,
  password: nullableCipherStringSchema,
  passwordRevisionDate: z.string().max(64).nullable().optional(),
  totp: nullableCipherStringSchema,
  fido2Credentials: z.array(fido2CredentialSchema).max(25).nullable().optional(),
});

const cipherSecureNoteSchema = z.object({
  type: z.number().int().min(0).max(10).default(0),
});

const cipherCardSchema = z.object({
  cardholderName: nullableCipherStringSchema,
  brand: nullableCipherStringSchema,
  number: nullableCipherStringSchema,
  expMonth: nullableCipherStringSchema,
  expYear: nullableCipherStringSchema,
  code: nullableCipherStringSchema,
});

const cipherIdentitySchema = z.object({
  title: nullableCipherStringSchema,
  firstName: nullableCipherStringSchema,
  middleName: nullableCipherStringSchema,
  lastName: nullableCipherStringSchema,
  address1: nullableCipherStringSchema,
  address2: nullableCipherStringSchema,
  address3: nullableCipherStringSchema,
  city: nullableCipherStringSchema,
  state: nullableCipherStringSchema,
  postalCode: nullableCipherStringSchema,
  country: nullableCipherStringSchema,
  company: nullableCipherStringSchema,
  email: nullableCipherStringSchema,
  phone: nullableCipherStringSchema,
  ssn: nullableCipherStringSchema,
  username: nullableCipherStringSchema,
  passportNumber: nullableCipherStringSchema,
  licenseNumber: nullableCipherStringSchema,
});

const cipherFieldSchema = z.object({
  name: nullableCipherStringSchema,
  value: nullableCipherStringSchema,
  type: z.number().int().min(0).max(3),
  linkedId: z.number().int().nullable().optional(),
});

const passwordHistoryItemSchema = z.object({
  password: cipherStringSchema,
  lastUsedDate: z.string().max(64),
});

export const cipherInputSchema = z.object({
  // Optional client-generated id (optimistic save idempotency key).
  id: z.string().uuid().nullable().optional(),
  type: z.union([z.literal(1), z.literal(2), z.literal(3), z.literal(4)]),
  folderId: z.string().uuid().nullable().optional(),
  organizationId: z.string().uuid().nullable().optional(),
  name: cipherStringSchema,
  notes: nullableCipherStringSchema,
  favorite: z.boolean().optional().default(false),
  reprompt: z.number().int().min(0).max(1).optional().default(0),
  login: cipherLoginSchema.nullable().optional(),
  secureNote: cipherSecureNoteSchema.nullable().optional(),
  card: cipherCardSchema.nullable().optional(),
  identity: cipherIdentitySchema.nullable().optional(),
  fields: z.array(cipherFieldSchema).max(100).nullable().optional(),
  passwordHistory: z.array(passwordHistoryItemSchema).max(20).nullable().optional(),
  expectedRevisionDate: z.string().max(64).nullable().optional(),
});

export const folderInputSchema = z.object({
  // Optional client-generated id (optimistic create idempotency key,
  // POST /api/folders only). Import also parses this schema but ignores
  // the id and always mints fresh folder ids, so imports never collide
  // with or claim existing folders.
  id: z.string().uuid().nullable().optional(),
  name: cipherStringSchema,
});

export const importVaultSchema = z.object({
  folders: z.array(folderInputSchema).max(500).default([]),
  ciphers: z.array(cipherInputSchema).max(5000).default([]),
  folderRelationships: z
    .array(
      z.object({
        key: z.number().int().min(0),
        value: z.number().int().min(0),
      }),
    )
    .max(5000)
    .default([]),
});

export const changePasswordSchema = z.object({
  masterPasswordHash: z.string().min(20).max(512),
  newMasterPasswordHash: z.string().min(20).max(512),
  key: cipherStringSchema,
  masterPasswordHint: z.string().max(120).nullable().optional(),
  // Follow-up to L-CR-1 (spec §2.5): when the client re-derives the
  // master key under a fresh random salt as part of the password change,
  // it sends the new salt here; the server stores it (prelogin then
  // returns it). Absent = keep the currently stored salt.
  kdfSalt: z
    .string()
    .regex(/^[A-Za-z0-9+/]+={0,2}$/, "Invalid Base64 KDF salt")
    .refine((s) => s.length === 24 || s.length === 44, {
      message: "KDF salt must be Base64 of 16 or 32 bytes",
    })
    .nullable()
    .optional(),
});

// Claim/backfill the account username for username login. When the
// account still uses the legacy email-derived KDF salt, the client
// also migrates to a random salt in the same call (new hash + rewrapped
// key), because a username-only login cannot derive the email salt
// without the server revealing the account email.
export const usernameLoginSchema = z.object({
  username: usernameSchema,
  masterPasswordHash: z.string().min(20).max(512),
  newMasterPasswordHash: z.string().min(20).max(512).optional(),
  key: cipherStringSchema.optional(),
  kdfSalt: z
    .string()
    .regex(/^[A-Za-z0-9+/]+={0,2}$/, "Invalid Base64 KDF salt")
    .refine((s) => s.length === 24 || s.length === 44, {
      message: "KDF salt must be Base64 of 16 or 32 bytes",
    })
    .optional(),
});

export const setRecoveryKitSchema = z.object({
  masterPasswordHash: z.string().min(20).max(512),
  recoveryEncryptedKey: cipherStringSchema,
  recoverySalt: z
    .string()
    .regex(/^[A-Za-z0-9+/]+={0,2}$/, "Invalid Base64 recovery salt")
    .min(16)
    .max(64),
  recoveryKdfIterations: z.number().int().min(100_000).max(2_000_000),
  recoveryVerifier: z.string().min(32).max(256),
});

export const recoverChallengeSchema = z.object({
  email: z.string().trim().email().max(254),
  // Optional first step: without a verifier the endpoint only returns
  // the public recovery KDF salt/iterations (dummy values for unknown
  // accounts) so the client can derive the verifier locally. The
  // wrapped user key is only returned when the verifier matches.
  recoveryVerifier: z.string().min(32).max(256).optional(),
});

export const recoverAccountSchema = z.object({
  email: z.string().trim().email().max(254),
  recoveryVerifier: z.string().min(32).max(256),
  newMasterPasswordHash: z.string().min(20).max(512),
  key: cipherStringSchema,
  masterPasswordHint: z.string().max(120).nullable().optional(),
  kdf: z.union([z.literal(0), z.literal(1)]).optional(),
  kdfIterations: z.number().int().min(1).max(2_000_000).optional(),
  kdfMemory: z.number().int().min(15).max(1024).nullable().optional(),
  kdfParallelism: z.number().int().min(1).max(16).nullable().optional(),
  kdfSalt: z
    .string()
    .regex(/^[A-Za-z0-9+/]+={0,2}$/, "Invalid Base64 KDF salt")
    .refine((s) => s.length === 24 || s.length === 44, {
      message: "KDF salt must be Base64 of 16 or 32 bytes",
    })
    .nullable()
    .optional(),
  nextRecoveryEncryptedKey: cipherStringSchema.optional(),
  nextRecoverySalt: z
    .string()
    .regex(/^[A-Za-z0-9+/]+={0,2}$/, "Invalid Base64 recovery salt")
    .min(16)
    .max(64)
    .optional(),
  nextRecoveryKdfIterations: z.number().int().min(100_000).max(2_000_000).optional(),
  nextRecoveryVerifier: z.string().min(32).max(256).optional(),
});

export type CipherInput = z.infer<typeof cipherInputSchema>;
