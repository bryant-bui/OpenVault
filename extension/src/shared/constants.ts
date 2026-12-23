const ENV_SERVER_URL =
  typeof import.meta !== "undefined" && import.meta.env && import.meta.env.VITE_OPENVAULT_SERVER_URL
    ? String(import.meta.env.VITE_OPENVAULT_SERVER_URL).trim()
    : "";

export const DEFAULT_SERVER_URL = ENV_SERVER_URL || "https://your-openvault-api.workers.dev";

export const LOCAL_KEYS = {
  ACCOUNT: "ov_account",
  VAULT_CACHE: "ov_vault_cache",
  SETTINGS: "ov_settings",
  DEVICE_ID: "ov_device_id",
  PIN_LOCAL: "ov_pin_local",
  SAFE_LOCKOUT: "ov_safe_lockout",
  SAFE_FOLDERS: "ov_safe_folders",
  SAFE_UI_PREFS: "ov_safe_ui_prefs",
  /** Hosts (origins) the user explicitly approved for HTTP Basic Auth autofill (H-EX-3). */
  BASIC_AUTH_CONFIRMED_HOSTS: "ov_basic_auth_confirmed_hosts",
  /** Consecutive failed Master Password unlocks, for progressive delay/lockout (L-EX-6). */
  UNLOCK_FAILURES: "ov_unlock_failures",
} as const;

export const SESSION_KEYS = {
  SECRETS: "ov_session_secrets",
  PENDING_SAVE: "ov_pending_save",
  PIN_SESSION: "ov_pin_session",
  BASIC_AUTH_ATTEMPTS: "ov_basic_auth_attempts",
  SAFE_SECRETS: "ov_safe_secrets",
  /**
   * Refresh token lives ONLY in chrome.storage.session (L-EX-6): it never
   * touches disk, so closing the browser forces a fresh login. Trade-off
   * accepted deliberately — a stolen profile copy must not yield a live
   * refresh token. (The token alone still cannot decrypt the vault; it only
   * calls the API, but it can read/write/delete vault data, so it is kept
   * out of persistent storage.)
   */
  REFRESH_TOKEN: "ov_refresh_token",
  /** Last plaintext the extension wrote to the clipboard (L-EX-3). */
  CLIPBOARD_EXPECTED: "ov_clipboard_expected",
  /** Short-lived tab/origin-bound inline-unlock challenges (session only). */
  INLINE_UNLOCK_CHALLENGES: "ov_inline_unlock_challenges",
} as const;

export const ALARMS = {
  AUTO_LOCK: "ov_auto_lock",
  SAFE_AUTO_LOCK: "ov_safe_auto_lock",
  SYNC_POLL: "ov_sync_poll",
  CLEAR_CLIPBOARD: "ov_clear_clipboard",
} as const;

export const CONTEXT_MENUS = {
  AUTOFILL_LOGIN: "ov_autofill_login",
  GENERATE_PASSWORD: "ov_generate_password",
} as const;

export const DEFAULT_SETTINGS = {
  autoLockMinutes: 15,
  clipboardClearSeconds: 30,
  pinMaxAttempts: 5,
  showInlineAutofill: true,
  autofillIdentity: true,
  autofillTotp: true,
  autoCopyTotp: true,
  autofillCard: true,
  autofillBasicAuth: true,
  // Default ON: subdomain autofill is a global Security setting.
  allowSubdomainAutofill: true,
  autosuggestPassword: true,
  autoCopyGeneratedPassword: false,
  passkeySaveEnabled: true,
  passkeyAuthEnabled: true,
  // L-EX-9: ON by default for new users — Chrome's built-in password manager
  // is not end-to-end encrypted, so OpenVault asks Chrome to stop offering to
  // save passwords/addresses/cards while OpenVault manages them instead.
  // Existing users keep whatever they previously chose.
  defaultBrowserPasswordManager: true,
  promptSaveCredentials: true,
  // L-EX-2: OFF by default — fetching a favicon tells Google (S2) every
  // domain stored in the vault. Users can opt in explicitly in Settings.
  showFavicons: false,
  showWatchtowerBadge: true,
  // null = follow Chrome UI language until the user explicitly chooses one.
  language: null as "en" | "vi" | null,
  languageExplicit: false,
  accountAvatarBase64: null as string | null,
};
