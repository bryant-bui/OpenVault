import type {
  KdfType,
  SafeCredentialType,
  SafeDocumentCategory,
  SafeItemMetadata,
} from "@openvault/crypto-core";

export type { SafeCredentialType };

export interface SafeWrapperDto {
  kdfType: KdfType;
  kdfIterations: number;
  kdfMemory?: number | null;
  kdfParallelism?: number | null;
  salt: string | null;
  encryptedSafeKey: string | null;
  verifierEnabled: boolean;
}

export interface SafeWrapperPayload {
  kdfType: number;
  kdfIterations: number;
  kdfMemory?: number | null;
  kdfParallelism?: number | null;
  salt: string;
  encryptedSafeKey: string;
  verifierHash: string;
}

export interface SafeConfigDto {
  initialized: boolean;
  version?: number;
  kdfType?: KdfType;
  kdfIterations?: number;
  kdfMemory?: number | null;
  kdfParallelism?: number | null;
  passcodeSalt?: string | null;
  passcodeEncryptedSafeKey?: string | null;
  pinVerifierEnabled?: boolean;
  /**
   * Which secret wraps the Safe key. Null/absent = legacy config,
   * unknown: offer both PIN and passphrase, never assume.
   */
  credentialType?: SafeCredentialType | null;
  /** Dual wrappers (migration 0009): master = Android+Extension, pin = Extension only. */
  hasMasterWrapper?: boolean;
  hasPinWrapper?: boolean;
  wrappers?: {
    master: SafeWrapperDto | null;
    pin: SafeWrapperDto | null;
  };
  recoverySalt?: string | null;
  recoveryKdfIterations?: number;
  recoveryEncryptedSafeKey?: string | null;
  autoLockMinutes?: number;
  failedAttempts?: number;
  lockedUntilMs?: number | null;
  recoveryRequired?: boolean;
  usedBytes?: number;
  itemCount?: number;
  maxFileBytes: number;
  maxThumbBytes?: number;
  revisionDate?: string;
}

export interface SafeItemDto {
  id: string;
  status: string;
  category: SafeDocumentCategory;
  encryptedMetadata: string;
  hasThumbnail: boolean;
  blobSizeBytes: number;
  thumbSizeBytes: number;
  blobSha256: string | null;
  favorite: boolean;
  deletedAt: string | null;
  revisionDate: string;
  createdAt: string;
  updatedAt: string;
}

export interface SafeLockoutState {
  failedAttempts: number;
  lockedUntilMs: number | null;
  recoveryRequired: boolean;
  cachedRevisionDate?: string | null;
  /**
   * H-CR-2: this cached config is METADATA ONLY. It must never contain the
   * wrapped Safe key (`passcodeEncryptedSafeKey` / `passcodeSalt`) or the
   * recovery wrapped key — those are fetched from the server on every unlock
   * attempt, so the server-side lockout cannot be bypassed with a local
   * cache. Trade-off: Vault+ unlock no longer works offline.
   */
  cachedConfig?: SafeConfigDto | null;
  /** Whether a recovery key exists (tracked separately — see cachedConfig). */
  hasRecoveryConfig?: boolean;
}

export interface SafeSessionSecrets {
  safeKeyB64: string;
  unlockedAtMs: number;
  autoLockMinutes: number;
  expiresAtMs: number;
}

export interface SafeStatusResponse {
  initialized: boolean;
  unlocked: boolean;
  autoLockMinutes: number;
  unlockedExpiresAtMs: number | null;
  failedAttempts: number;
  lockedUntilMs: number | null;
  recoveryRequired: boolean;
  usedBytes: number;
  itemCount: number;
  maxFileBytes: number;
  hasRecoveryConfig: boolean;
  /** Null = unknown legacy type (offer both unlock kinds). */
  credentialType: SafeCredentialType | null;
  hasMasterWrapper: boolean;
  hasPinWrapper: boolean;
  /** Initialized but no master wrapper: prompt migration after PIN unlock. */
  needsMasterMigration: boolean;
}

export interface DecryptedSafeItem {
  id: string;
  category: SafeDocumentCategory;
  metadata: SafeItemMetadata;
  hasThumbnail: boolean;
  blobSizeBytes: number;
  thumbSizeBytes: number;
  blobSha256: string | null;
  favorite: boolean;
  deletedAt: string | null;
  revisionDate: string;
  createdAt: string;
  updatedAt: string;
}

export interface SafePrepareUploadResult {
  /** M-EX-3: the access token is NEVER returned to the UI anymore. */
  itemId: string;
  fileKeyB64: string;
  thumbKeyB64: string | null;
}

/** Decrypted Vault+ blob bytes (base64), returned by the background (M-EX-3). */
export interface SafeDownloadBlobResult {
  /** Base64 of the decrypted file bytes. */
  dataB64: string;
  mimeType: string;
}
