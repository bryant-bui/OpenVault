import type {
  CipherPayload,
  FolderPayload,
  KdfConfig,
  PinProtectedRecord,
  SafeCredentialType,
  SafeDocumentCategory,
} from "@openvault/crypto-core";

export interface StoredPinState {
  /** Persisted record when requireMasterOnRestart === false; null when restart requires Master Password */
  record: PinProtectedRecord | null;
  /**
   * When requireMasterOnRestart === true, the PinProtectedRecord is encrypted with the 512-bit UserKey
   * so it cannot be brute-forced offline on disk, yet automatically restores into RAM after Master Password unlock.
   */
  encryptedSessionRecord?: string | null;
  requireMasterOnRestart: boolean;
  failedAttempts: number;
  maxAttempts: number;
  /** Length of the user's PIN (e.g., 6) so the segmented PIN box auto-unlocks on the final digit */
  pinLength?: number;
}

export interface ExtensionSettings {
  // Security & Lock
  autoLockMinutes: number; // 0 = until Chrome closes
  clipboardClearSeconds: number; // 0 = off, 15, 30, 60, 120
  pinMaxAttempts: number; // 3 or 5

  // Autofill (Granular controls)
  showInlineAutofill: boolean;
  autofillIdentity: boolean;
  autofillTotp: boolean;
  autoCopyTotp: boolean;
  autofillCard: boolean;
  autofillBasicAuth: boolean;
  allowSubdomainAutofill: boolean;

  // Autosuggest
  autosuggestPassword: boolean;
  autoCopyGeneratedPassword: boolean;

  // Passkeys (WebAuthn / FIDO2)
  passkeySaveEnabled: boolean;
  passkeyAuthEnabled: boolean;

  // Browser integration
  defaultBrowserPasswordManager: boolean;

  // General UX
  promptSaveCredentials: boolean;
  showFavicons: boolean;
  /** Red warning dot on the Watchtower toolbar icon. */
  showWatchtowerBadge: boolean;
  /** Resolved UI language; null in stored settings means follow Chrome. */
  language: "en" | "vi" | null;
  /** True only after the user picks a language in Settings. */
  languageExplicit: boolean;
  accountAvatarBase64: string | null;
}

export interface StoredAccount {
  userId?: string;
  serverUrl: string;
  email: string;
  username?: string | null;
  name: string | null;
  kdfConfig: KdfConfig;
  /**
   * L-CR-1 follow-up: random per-account KDF salt (Base64, 16 bytes),
   * cached locally after a login/register where the server supplied one
   * (prelogin `kdfSalt`) or accepted one (register). Absent for legacy
   * accounts — those keep the email-derived salt. This is a cache only:
   * the server copy (via prelogin) always wins at login time.
   */
  kdfSaltB64?: string;
  protectedKey: string;
  encryptedPrivateKey: string | null;
  /**
   * Refresh token is NOT stored here anymore (L-EX-6): it lives only in
   * chrome.storage.session (SESSION_KEYS.REFRESH_TOKEN) and is gone when the
   * browser closes. Kept as an optional legacy field so old stored accounts
   * can be migrated once on read, then wiped from disk.
   * @deprecated Use the session-stored refresh token instead.
   */
  refreshToken?: string;
  lastRevisionMs: number;
  lastSyncAt: string | null;
}

export interface SessionSecrets {
  /** Base64-encoded 64-byte UserSymmetricKey (stored strictly in chrome.storage.session RAM) */
  userKeyB64: string;
  accessToken: string;
  accessTokenExpiresAtMs: number;
  unlockedAtMs: number;
}

export interface StoredVaultCache {
  folders: FolderPayload[];
  ciphers: CipherPayload[];
  updatedAt: string;
}

export interface DecryptedVault {
  folders: FolderPayload[];
  ciphers: CipherPayload[];
  lastSyncAt: string | null;
}

export type InlineFieldKind = "login" | "new-password" | "totp" | "card" | "identity";

export interface AutofillCandidate {
  id: string;
  name: string;
  username: string;
  password: string;
  totp: string | null;
  uri: string | null;
  score: number;
  /**
   * True when the item was saved from plain http:// but the page is https://
   * (H-EX-3). The match is still shown, but the dropdown warns the user.
   */
  schemeWarning?: boolean;
}

export interface TotpAutofillCandidate {
  id: string;
  name: string;
  username: string;
  code: string;
  remainingSeconds: number;
  period: number;
}

export interface CardAutofillCandidate {
  id: string;
  name: string;
  cardholderName: string;
  brand: string;
  /**
   * Full card number — ONLY populated by GET_CARD_FULL after the user picks
   * a domain-matched card. List candidates (GET_AUTOFILL_CONTEXT) leave this
   * empty and expose only `last4` (H-EX-4).
   */
  number: string;
  /** Last 4 digits, safe to show in the dropdown list. */
  last4: string;
  expMonth: string;
  expYear: string;
  /**
   * CVV — ONLY populated by GET_CARD_FULL after the user picks a card.
   * Never sent in the dropdown list (H-EX-4).
   */
  code: string;
}

export interface IdentityAutofillCandidate {
  id: string;
  name: string;
  firstName: string;
  middleName: string;
  lastName: string;
  fullName: string;
  email: string;
  phone: string;
  company: string;
  address1: string;
  address2: string;
  city: string;
  state: string;
  postalCode: string;
  country: string;
}

export interface AutofillContextResponse {
  hasAccount: boolean;
  email: string | null;
  unlocked: boolean;
  disabled: boolean;
  pinAvailableNow: boolean;
  pinLength: number;
  pinRemainingAttempts: number;
  pinMaxAttempts: number;
  fieldKind: InlineFieldKind;
  matches: AutofillCandidate[];
  totpMatches: TotpAutofillCandidate[];
  cards: CardAutofillCandidate[];
  identities: IdentityAutofillCandidate[];
  suggestedPassword: string | null;
  autoCopyGeneratedPassword: boolean;
  autoCopyTotp: boolean;
  language: "vi" | "en";
}

export interface InlineUnlockContextResponse {
  hasAccount: boolean;
  email: string | null;
  unlocked: boolean;
  origin: string;
  hostname: string;
  pinAvailableNow: boolean;
  pinLength: number;
  pinRemainingAttempts: number;
  pinMaxAttempts: number;
  language: "vi" | "en";
}

export interface PendingSaveCredential {
  url: string;
  origin: string;
  title: string;
  username: string;
  password: string;
  detectedAt: number;
  existingCipherId?: string | null;
  existingCipherName?: string | null;
  preferredCipherId?: string | null;
}

export interface R2BackupItem {
  key: string;
  size: number;
  uploaded: string;
  sha256?: string;
  trigger?: string;
  cipherCount?: string;
  mode?: "legacy-server-snapshot" | "client-encrypted";
  keyFingerprint?: string;
}

export interface DeviceSessionInfo {
  sessionId: string;
  deviceId: string | null;
  deviceLabel: string | null;
  deviceType: number | null;
  createdAt: string;
  lastUsedAt: string;
  expiresAt: string;
  firstLoginAt: string;
  isCurrent: boolean;
}

export type DefaultManagerControlStatus =
  | "controlled_by_this_extension"
  | "controllable_by_this_extension"
  | "controlled_by_other_extensions"
  | "not_controllable"
  | "unsupported";

export interface VaultStatusResponse {
  hasAccount: boolean;
  unlocked: boolean;
  email: string | null;
  accountName: string | null;
  serverUrl: string;
  lastSyncAt: string | null;
  settings: ExtensionSettings;
  pendingSave: PendingSaveCredential | null;
  pinEnabled: boolean;
  pinAvailableNow: boolean;
  pinRequireMasterOnRestart: boolean;
  pinRemainingAttempts: number;
  pinMaxAttempts: number;
  pinLength: number;
  defaultManagerControl?: DefaultManagerControlStatus;
}

export interface WatchtowerScanResponse {
  ranges: Record<string, string>;
  phishingHosts: string[];
  twoFaHosts: string[];
  passkeyHosts: string[];
  hibpOk: boolean;
  phishingOk: boolean;
  indexOk: boolean;
}

export type BgRequest =
  | { type: "GET_STATUS" }
  | {
      type: "REGISTER";
      serverUrl: string;
      email: string;
      username?: string;
      name: string;
      masterPassword: string;
      masterPasswordHint?: string;
    }
  | {
      type: "RECOVER_ACCOUNT";
      serverUrl: string;
      email: string;
      recoveryKey: string;
      newMasterPassword: string;
    }
  | {
      type: "LOGIN";
      serverUrl: string;
      email: string;
      masterPassword: string;
    }
  | {
      type: "UNLOCK";
      masterPassword: string;
    }
  | {
      type: "UNLOCK_WITH_PIN";
      pin: string;
    }
  | {
      type: "SET_PIN";
      pin: string;
      requireMasterOnRestart?: boolean;
      maxAttempts?: number;
    }
  | { type: "DISABLE_PIN" }
  | { type: "LOCK" }
  | { type: "LOGOUT"; allDevices?: boolean }
  | { type: "GET_VAULT"; forceSync?: boolean; passive?: boolean }
  | { type: "WATCHTOWER_SCAN"; prefixes: string[]; hosts: string[] }
  | { type: "SAVE_CIPHER"; cipher: CipherPayload }
  | { type: "DELETE_CIPHER"; id: string; permanent?: boolean }
  | { type: "RESTORE_CIPHER"; id: string }
  | { type: "SAVE_FOLDER"; folder: { id?: string; name: string } }
  | { type: "DELETE_FOLDER"; id: string }
  | { type: "IMPORT_BITWARDEN_JSON"; rawJson: string }
  | { type: "EXPORT_ENCRYPTED_BACKUP" }
  /**
   * Unified OVBK:v1 client-side encrypted backup. Seals the vault export payload
   * into the canonical OVBK:v1 binary envelope (`deriveVaultBackupKey(userKey)`
   * with AAD `OVBK:v1:<userId>`). Returns Base64 envelope + key fingerprint.
   */
  | { type: "EXPORT_CLIENT_ENCRYPTED_BACKUP" }
  /**
   * Builds and seals the vault into canonical OVBK:v1 binary locally, then
   * uploads only the opaque blob + fingerprint to `POST /api/openvault/backups/upload`.
   */
  | { type: "UPLOAD_CLIENT_ENCRYPTED_BACKUP" }
  /**
   * Downloads a backup blob from R2 via `POST /api/openvault/backup/download`
   * (requires master-password re-auth) so the user can save or restore it locally.
   */
  | { type: "DOWNLOAD_R2_BACKUP"; key: string; masterPassword: string }
  /**
   * Restores either canonical OVBK:v1 binary (`envelopeB64`) or legacy `.ovbk.json`
   * (`envelopeJson`), supporting both `openvault-encrypted-export` and
   * `openvault-zero-knowledge-snapshot` inner payloads.
   */
  | { type: "RESTORE_CLIENT_ENCRYPTED_BACKUP"; envelopeB64?: string; envelopeJson?: string }
  | { type: "TRIGGER_R2_BACKUP" }
  | { type: "LIST_R2_BACKUPS" }
  | { type: "DELETE_R2_BACKUP"; key: string }
  | { type: "LIST_DEVICES" }
  | { type: "REVOKE_DEVICE"; sessionId: string }
  /** Remove only the local encrypted vault cache; server data is untouched. */
  | { type: "CLEAR_CACHE" }
  | { type: "UPDATE_SETTINGS"; settings: Partial<ExtensionSettings> }
  | { type: "SET_ACCOUNT_AVATAR"; avatarBase64: string | null }
  | { type: "GET_MATCHES_FOR_URL"; url: string }
  | { type: "GET_AUTOFILL_CONTEXT"; url: string; fieldKind: InlineFieldKind }
  /** Ask the background (trusted context) to open the extension popup (H-EX-1). */
  | { type: "OPEN_POPUP" }
  /** Content script asks for a tab/origin-bound inline-unlock challenge. */
  | { type: "INLINE_UNLOCK_BEGIN"; fieldKind?: InlineFieldKind }
  /** Trusted inline-unlock frame (extension origin) reads its context. */
  | { type: "INLINE_UNLOCK_CONTEXT"; nonce: string }
  | { type: "INLINE_UNLOCK_PIN"; nonce: string; pin: string }
  | { type: "INLINE_UNLOCK_MASTER"; nonce: string; masterPassword: string }
  | { type: "INLINE_UNLOCK_CANCEL"; nonce: string }
  /** Fetch the full card (number + CVV) only after the user picked it (H-EX-4). */
  | { type: "GET_CARD_FULL"; id: string }
  /** Fetch the full identity only after the user picked it (H-EX-4). */
  | { type: "GET_IDENTITY_FULL"; id: string }
  /** User approved HTTP Basic Auth autofill for this host for the first time (H-EX-3). */
  | { type: "BASIC_AUTH_CONFIRM_HOST"; host: string }
  | { type: "GET_BASIC_AUTH_HOSTS" }
  | { type: "REVOKE_BASIC_AUTH_HOST"; host: string }
  | { type: "GENERATE_INLINE_PASSWORD" }
  | { type: "NOTIFY_LOGIN_FILLED"; cipherId: string }
  | { type: "SCHEDULE_CLIPBOARD_CLEAR"; copyText?: string; expectedText?: string }
  | { type: "AUTOFILL_IN_TAB"; tabId: number; cipherId?: string }
  | { type: "CAPTURE_LOGIN_SUBMIT"; payload: Omit<PendingSaveCredential, "detectedAt"> }
  | { type: "DISMISS_PENDING_SAVE" }
  | { type: "SAVE_PENDING_CREDENTIAL" }
  | {
      type: "PASSKEY_PREPARE_CREATE";
      origin: string;
      rpId: string;
      userName?: string;
      userDisplayName?: string;
      excludeCredentialIds: string[];
    }
  | {
      type: "PASSKEY_EXECUTE_CREATE";
      origin: string;
      rpId: string;
      rpName: string;
      challengeB64Url: string;
      userIdB64Url: string;
      userName: string;
      userDisplayName: string;
      discoverable: boolean;
      crossOrigin?: boolean;
      targetCipherId?: string | null;
    }
  | {
      type: "PASSKEY_PREPARE_GET";
      origin: string;
      rpId: string;
      allowCredentialIds: string[];
    }
  | {
      type: "PASSKEY_EXECUTE_GET";
      origin: string;
      rpId: string;
      challengeB64Url: string;
      cipherId: string;
      credentialId: string;
      crossOrigin?: boolean;
    }
  | { type: "TOUCH_ACTIVITY" }
  | { type: "SAFE_GET_STATUS"; forceSync?: boolean }
  | { type: "SAFE_SETUP"; pin: string; masterPassword: string }
  | { type: "SAFE_ADD_MASTER_WRAPPER"; masterPassword: string }
  | { type: "SAFE_REMOVE_PIN"; masterPassword: string }
  | { type: "SAFE_REGENERATE_RECOVERY_KEY"; masterPassword: string }
  | { type: "SAFE_UNLOCK_PIN"; pin: string }
  | {
      type: "SAFE_UNLOCK_CREDENTIAL";
      secret: string;
      credentialType: SafeCredentialType;
    }
  | {
      type: "SAFE_RECOVER";
      recoveryKey: string;
      newPin: string;
      rotateRecoveryKey?: boolean;
      // H-BE-3 (integration): backend POST /api/openvault/safe/recover
      // requires re-auth with the CURRENT master password hash. The popup
      // collects the master password (never inside a web page) and the
      // background derives the hash; the plaintext is never stored.
      masterPassword: string;
    }
  | {
      type: "SAFE_CHANGE_PIN";
      currentPin: string;
      newPin: string;
      // Generalised credential change: when set, these replace
      // currentPin/newPin (e.g. current passphrase -> new PIN, or
      // keeping a passphrase while rotating the recovery key).
      currentSecret?: string;
      currentCredentialType?: SafeCredentialType;
      newSecret?: string;
      newCredentialType?: SafeCredentialType;
      // When true, also generate a fresh Vault+ recovery key in the same
      // authenticated passcode update. The old key stops working only
      // after the server accepts the new wrapped key.
      rotateRecoveryKey?: boolean;
      // H-BE-3 (integration): backend PUT /api/openvault/safe/passcode
      // requires masterPasswordHash. Collected in the popup only.
      masterPassword: string;
    }
  | { type: "SAFE_UPDATE_SETTINGS"; autoLockMinutes: number }
  | { type: "SAFE_LOCK" }
  | { type: "SAFE_LIST_ITEMS" }
  | {
      type: "SAFE_PREPARE_UPLOAD";
      title: string;
      fileName: string;
      mimeType: string;
      category: SafeDocumentCategory;
      folderName?: string | null;
      notes?: string | null;
      expiresAt?: string | null;
      favorite?: boolean;
      originalSize: number;
      originalSha256: string;
      hasThumb: boolean;
    }
  | {
      type: "SAFE_UPLOAD_BLOB";
      itemId: string;
      kind: "blob" | "thumbnail";
      /** Base64 of the OVSF-encrypted bytes (UI encrypts, background uploads). */
      dataB64: string;
    }
  | {
      type: "SAFE_DOWNLOAD_BLOB";
      id: string;
      kind: "blob" | "thumbnail";
    }
  | {
      type: "SAFE_UPDATE_ITEM";
      id: string;
      title: string;
      category: SafeDocumentCategory;
      folderName?: string | null;
      notes?: string | null;
      expiresAt?: string | null;
      favorite: boolean;
    }
  | { type: "SAFE_DELETE_ITEM"; id: string; permanent?: boolean }
  | { type: "SAFE_RESTORE_ITEM"; id: string }
  | { type: "SAFE_LIST_FOLDERS" }
  | { type: "SAFE_CREATE_FOLDER"; name: string }
  | { type: "SAFE_RENAME_FOLDER"; oldName: string; newName: string }
  | { type: "SAFE_DELETE_FOLDER"; name: string }
  | { type: "SAFE_RESET"; masterPassword: string };

export type BgResponse<T = unknown> =
  | { ok: true; data: T }
  | { ok: false; error: string; data?: T };
