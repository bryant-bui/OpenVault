import {
  CipherType,
  DEFAULT_ARGON2ID_CONFIG,
  FieldType,
  MAX_PIN_ATTEMPTS,
  base64ToBytes,
  base64UrlToBytes,
  bytesToBase64,
  bytesToBase64Url,
  createPasskeyCredential,
  decryptCipher,
  decryptFolder,
  decryptString,
  deriveMasterKey,
  deriveMasterPasswordHash,
  encryptCipher,
  encryptString,
  generateKdfSalt,
  generatePassword,
  generateProtectedRsaKeyPair,
  generateRecoveryKey,
  generateTotp,
  generateUserSymmetricKey,
  prepareUniversalVaultImport,
  protectSymmetricKey,
  protectUserKeyWithPin,
  signPasskeyAssertion,
  splitSymmetricKey,
  stretchMasterKey,
  unprotectSymmetricKey,
  unprotectUserKeyWithPin,
  utf8ToBytes,
  withUpdatedPasskeyCounter,
  type CipherPayload,
  type Fido2Credential,
  type PinProtectedRecord,
  type SymmetricKey,
} from "@openvault/crypto-core";
import {
  ApiError,
  apiCreateCipher,
  apiCreateFolder,
  apiDeleteFolder,
  apiDownloadR2Backup,
  apiGetRevisionDate,
  apiHardDeleteCipher,
  apiImportVault,
  apiDeleteR2Backup,
  apiListDevices,
  apiListR2Backups,
  apiLoginPassword,
  apiLogout,
  apiPrelogin,
  apiRecoverAccount,
  apiRecoveryChallenge,
  apiRefreshToken,
  apiRegister,
  apiRevokeDevice,
  apiSetRecoveryKit,
  apiRestoreCipher,
  apiSoftDeleteCipher,
  apiSecurityIndex,
  apiSync,
  apiWatchtowerPhishingDomains,
  apiWatchtowerPwnedRange,
  apiTriggerR2Backup,
  apiUpdateCipher,
  apiUpdateFolder,
  apiUploadClientEncryptedBackup,
  normalizeServerUrl,
} from "../shared/api.js";
import {
  sealUnifiedBinaryBackup,
  unsealUnifiedBackupForRestore,
} from "../shared/backup.js";
import {
  ALARMS,
  CONTEXT_MENUS,
  DEFAULT_SERVER_URL,
  DEFAULT_SETTINGS,
  LOCAL_KEYS,
  SESSION_KEYS,
} from "../shared/constants.js";
import {
  findMatchingLoginCipher,
  findMatchingLogins,
  findPasskeyTargetLoginCiphers,
} from "../shared/domain-match.js";
import {
  ACCOUNT_AVATAR_FIELD_NAME,
  PROFILE_SYNC_CIPHER_NAME,
  getSyncedAvatarFromCiphers,
  isAllowedImageDataUrl,
  isInternalProfileCipher,
} from "../shared/media.js";
import {
  isValidRpIdForOrigin,
  type PasskeyMatchSummary,
  type PasskeyPrepareCreateResponse,
  type PasskeyPrepareGetResponse,
  type SerializedCreateResponseData,
  type SerializedGetResponseData,
} from "../shared/passkey-bridge.js";
import { getBrowserLanguage, resolveAppLanguage } from "../shared/i18n.js";
import { resolvePasskeyCrossOrigin, resolveSenderPageUrl } from "../shared/sender-url.js";
import { resolveKdfSalt } from "../shared/kdf-salt.js";
import type {
  AutofillContextResponse,
  BgRequest,
  BgResponse,
  CardAutofillCandidate,
  DecryptedVault,
  DefaultManagerControlStatus,
  ExtensionSettings,
  InlineUnlockContextResponse,
  IdentityAutofillCandidate,
  PendingSaveCredential,
  SessionSecrets,
  StoredAccount,
  StoredPinState,
  StoredVaultCache,
  TotpAutofillCandidate,
  VaultStatusResponse,
  WatchtowerScanResponse,
} from "../shared/types.js";
import {
  clearSafeAllLocal,
  clearSafeSession,
  handleSafeMessage,
  type SafeBgRequest,
} from "./safe-handler.js";

// --- Storage Helpers (Zero mutable global state in MV3 Service Worker) ---

/**
 * L-EX-5: absolute maximum session length. The sliding auto-lock alarm can
 * otherwise keep a session alive forever; once 12h have passed since unlock
 * the vault locks even if the user is still active.
 */
const MAX_SESSION_MS = 12 * 60 * 60 * 1000;

/** L-EX-6: Master Password unlock brute-force mitigation (client-side UX layer). */
const UNLOCK_MAX_FAILURES_BEFORE_LOCKOUT = 10;
const UNLOCK_LOCKOUT_MS = 15 * 60 * 1000;
const UNLOCK_MAX_DELAY_MS = 30_000;

/** M-EX-6: import size/count caps enforced again in the background. */
const IMPORT_MAX_DECOMPRESSED_BYTES = 50 * 1024 * 1024;
const IMPORT_MAX_ITEMS = 10_000;

const UNLOCKED_ICON_PATHS: Record<string, string> = {
  16: "icons/icon-16.png",
  32: "icons/icon-32.png",
  48: "icons/icon-48.png",
  128: "icons/icon-128.png",
};

const LOCKED_ICON_PATHS: Record<string, string> = {
  16: "icons/icon-locked-16.png",
  32: "icons/icon-locked-32.png",
  48: "icons/icon-locked-48.png",
  128: "icons/icon-locked-128.png",
};

async function updateActionLockIcon(): Promise<void> {
  try {
    const [account, secrets] = await Promise.all([getAccount(), getSessionSecrets()]);
    const unlocked = Boolean(account && secrets);
    await Promise.all([
      chrome.action.setIcon({ path: unlocked ? UNLOCKED_ICON_PATHS : LOCKED_ICON_PATHS }),
      chrome.action.setTitle({ title: unlocked ? "OpenVault" : "OpenVault (Locked)" }),
    ]);
  } catch {
    // Action API unavailable during unit test or transient browser teardown
  }
}

async function syncLocalAvatarFromDecryptedVault(ciphers: CipherPayload[]): Promise<void> {
  const profile = ciphers.find((c) => !c.deletedDate && isInternalProfileCipher(c));
  if (!profile) return;
  const syncedAvatar = getSyncedAvatarFromCiphers([profile]);
  const settings = await getSettings();
  if ((settings.accountAvatarBase64 ?? null) !== syncedAvatar) {
    await chrome.storage.local.set({
      [LOCAL_KEYS.SETTINGS]: { ...settings, accountAvatarBase64: syncedAvatar },
    });
  }
}

async function ensureSessionAccessPolicy(): Promise<void> {
  try {
    await chrome.storage.session.setAccessLevel({ accessLevel: "TRUSTED_CONTEXTS" });
  } catch {
    // Ignore on older Chromium builds
  }
}

async function getSettings(): Promise<ExtensionSettings> {
  const res = await chrome.storage.local.get(LOCAL_KEYS.SETTINGS);
  const stored = res[LOCAL_KEYS.SETTINGS] as Partial<ExtensionSettings> | undefined;
  const languageExplicit = stored?.languageExplicit === true;
  return {
    ...DEFAULT_SETTINGS,
    ...stored,
    language: resolveAppLanguage(stored?.language, languageExplicit, getBrowserLanguage()),
    languageExplicit,
  };
}

async function getAccount(): Promise<StoredAccount | null> {
  const res = await chrome.storage.local.get(LOCAL_KEYS.ACCOUNT);
  const stored = (res[LOCAL_KEYS.ACCOUNT] as StoredAccount | undefined) ?? null;
  if (!stored) return null;
  // L-EX-6 migration: a refresh token stored by an older version lives in
  // local storage — move it into session storage once, then wipe it from disk.
  if (stored.refreshToken) {
    const legacy = stored.refreshToken;
    const { refreshToken: _dropped, ...rest } = stored;
    await Promise.all([
      chrome.storage.session.set({ [SESSION_KEYS.REFRESH_TOKEN]: legacy }),
      chrome.storage.local.set({ [LOCAL_KEYS.ACCOUNT]: rest }),
    ]);
    return rest;
  }
  return stored;
}

async function getRefreshToken(): Promise<string | null> {
  const res = await chrome.storage.session.get(SESSION_KEYS.REFRESH_TOKEN);
  const token = res[SESSION_KEYS.REFRESH_TOKEN] as string | undefined;
  return token ?? null;
}

async function setRefreshToken(token: string | null): Promise<void> {
  if (!token) {
    await chrome.storage.session.remove(SESSION_KEYS.REFRESH_TOKEN);
    return;
  }
  await chrome.storage.session.set({ [SESSION_KEYS.REFRESH_TOKEN]: token });
}

async function setAccount(account: StoredAccount | null): Promise<void> {
  if (!account) {
    await chrome.storage.local.remove(LOCAL_KEYS.ACCOUNT);
    return;
  }
  await chrome.storage.local.set({ [LOCAL_KEYS.ACCOUNT]: account });
}

function notifyVaultLocked(): void {
  chrome.runtime.sendMessage({ type: "OV_VAULT_LOCKED" }).catch(() => undefined);
}

async function getSessionSecrets(): Promise<SessionSecrets | null> {
  const res = await chrome.storage.session.get(SESSION_KEYS.SECRETS);
  const secrets = (res[SESSION_KEYS.SECRETS] as SessionSecrets | undefined) ?? null;
  if (!secrets) return null;
  // L-EX-5: absolute session cap — lock even with recent activity.
  if (Date.now() - secrets.unlockedAtMs > MAX_SESSION_MS) {
    await Promise.all([
      chrome.storage.session.remove(SESSION_KEYS.SECRETS),
      clearSafeSession(),
      chrome.storage.session.remove(SESSION_KEYS.PENDING_SAVE),
      chrome.storage.session.remove(SESSION_KEYS.BASIC_AUTH_ATTEMPTS),
    ]);
    notifyVaultLocked();
    return null;
  }
  return secrets;
}

async function setSessionSecrets(secrets: SessionSecrets | null): Promise<void> {
  if (!secrets) {
    await chrome.storage.session.remove(SESSION_KEYS.SECRETS);
    return;
  }
  await chrome.storage.session.set({ [SESSION_KEYS.SECRETS]: secrets });
}

async function getVaultCache(): Promise<StoredVaultCache | null> {
  const res = await chrome.storage.local.get(LOCAL_KEYS.VAULT_CACHE);
  return (res[LOCAL_KEYS.VAULT_CACHE] as StoredVaultCache | undefined) ?? null;
}

async function setVaultCache(cache: StoredVaultCache | null): Promise<void> {
  if (!cache) {
    await chrome.storage.local.remove(LOCAL_KEYS.VAULT_CACHE);
    return;
  }
  await chrome.storage.local.set({ [LOCAL_KEYS.VAULT_CACHE]: cache });
}

async function getDeviceId(): Promise<string> {
  const res = await chrome.storage.local.get(LOCAL_KEYS.DEVICE_ID);
  const existing = res[LOCAL_KEYS.DEVICE_ID] as string | undefined;
  if (existing) return existing;
  const fresh = crypto.randomUUID();
  await chrome.storage.local.set({ [LOCAL_KEYS.DEVICE_ID]: fresh });
  return fresh;
}

async function getPendingSave(): Promise<PendingSaveCredential | null> {
  const res = await chrome.storage.session.get(SESSION_KEYS.PENDING_SAVE);
  return (res[SESSION_KEYS.PENDING_SAVE] as PendingSaveCredential | undefined) ?? null;
}

async function getPinState(): Promise<{
  localState: StoredPinState | null;
  sessionRecord: PinProtectedRecord | null;
}> {
  const [localRes, sessionRes] = await Promise.all([
    chrome.storage.local.get(LOCAL_KEYS.PIN_LOCAL),
    chrome.storage.session.get(SESSION_KEYS.PIN_SESSION),
  ]);
  return {
    localState: (localRes[LOCAL_KEYS.PIN_LOCAL] as StoredPinState | undefined) ?? null,
    sessionRecord: (sessionRes[SESSION_KEYS.PIN_SESSION] as PinProtectedRecord | undefined) ?? null,
  };
}

async function clearAllPinData(): Promise<void> {
  await Promise.all([
    chrome.storage.local.remove(LOCAL_KEYS.PIN_LOCAL),
    chrome.storage.session.remove(SESSION_KEYS.PIN_SESSION),
  ]);
}

/**
 * M-EX-1: everything a lock must wipe from session storage. LOGOUT already
 * removed PENDING_SAVE; LOCK and AUTO_LOCK must do the same, otherwise a
 * captured plaintext password survives in `chrome.storage.session` after
 * the vault is locked. BASIC_AUTH_ATTEMPTS is wiped too so a locked vault
 * cannot silently resume Basic Auth attempts.
 */
async function clearLockSessionData(): Promise<void> {
  await Promise.all([
    chrome.storage.session.remove(SESSION_KEYS.PENDING_SAVE),
    chrome.storage.session.remove(SESSION_KEYS.BASIC_AUTH_ATTEMPTS),
    chrome.storage.session.remove(SESSION_KEYS.INLINE_UNLOCK_CHALLENGES),
  ]);
}

async function getConfirmedBasicAuthHosts(): Promise<string[]> {
  const res = await chrome.storage.local.get(LOCAL_KEYS.BASIC_AUTH_CONFIRMED_HOSTS);
  const raw = res[LOCAL_KEYS.BASIC_AUTH_CONFIRMED_HOSTS];
  return Array.isArray(raw) ? raw.filter((h): h is string => typeof h === "string") : [];
}

async function setConfirmedBasicAuthHosts(hosts: string[]): Promise<void> {
  await chrome.storage.local.set({ [LOCAL_KEYS.BASIC_AUTH_CONFIRMED_HOSTS]: hosts });
}


/** L-EX-6: consecutive failed Master Password unlocks (local UX rate-limit). */
interface UnlockFailureState {
  count: number;
  lockedUntilMs: number | null;
}

async function getUnlockFailures(): Promise<UnlockFailureState> {
  const res = await chrome.storage.local.get(LOCAL_KEYS.UNLOCK_FAILURES);
  return (
    (res[LOCAL_KEYS.UNLOCK_FAILURES] as UnlockFailureState | undefined) ?? {
      count: 0,
      lockedUntilMs: null,
    }
  );
}

async function recordUnlockFailure(): Promise<UnlockFailureState> {
  const prev = await getUnlockFailures();
  const now = Date.now();
  const next: UnlockFailureState = {
    count: prev.count + 1,
    lockedUntilMs:
      prev.count + 1 >= UNLOCK_MAX_FAILURES_BEFORE_LOCKOUT
        ? now + UNLOCK_LOCKOUT_MS
        : prev.lockedUntilMs && prev.lockedUntilMs > now
          ? prev.lockedUntilMs
          : null,
  };
  await chrome.storage.local.set({ [LOCAL_KEYS.UNLOCK_FAILURES]: next });
  return next;
}

async function resetUnlockFailures(): Promise<void> {
  await chrome.storage.local.remove(LOCAL_KEYS.UNLOCK_FAILURES);
}

function unlockFailureDelayMs(failures: number): number {
  // Progressive delay after the 5th consecutive failure: 2s, 4s, 8s, 16s, 30s cap.
  if (failures < 5) return 0;
  return Math.min(UNLOCK_MAX_DELAY_MS, 1000 * 2 ** (failures - 4));
}

const sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

async function scheduleAutoLock(): Promise<void> {
  const settings = await getSettings();
  await chrome.alarms.clear(ALARMS.AUTO_LOCK);
  if (settings.autoLockMinutes > 0) {
    await chrome.alarms.create(ALARMS.AUTO_LOCK, {
      delayInMinutes: Math.max(0.5, settings.autoLockMinutes),
    });
  }
}

async function getUnlockedKey(
  touchActivity = true,
): Promise<{ key: SymmetricKey; secrets: SessionSecrets; account: StoredAccount }> {
  const [account, secrets] = await Promise.all([getAccount(), getSessionSecrets()]);
  if (!account || !secrets) {
    throw new Error("Vault đang khóa. Vui lòng mở khóa trước.");
  }
  if (touchActivity) {
    await scheduleAutoLock();
  }
  return {
    key: splitSymmetricKey(base64ToBytes(secrets.userKeyB64)),
    secrets,
    account,
  };
}

/**
 * Allows Vault+ recovery (`SAFE_RECOVER` from AuthScreen while the main vault
 * is locked) to authenticate the user with the master password they just
 * entered, establishing a valid main-vault session before calling Safe APIs.
 */
async function unlockMainVaultIfLocked(masterPassword: string): Promise<void> {
  const existing = await getSessionSecrets();
  if (existing?.accessToken) return;
  const account = await getAccount();
  if (!account) {
    throw new ApiError(401, "Chưa đăng nhập.", "invalid_password");
  }
  const masterKey = await deriveMasterKey(
    masterPassword,
    account.email,
    account.kdfConfig,
    resolveKdfSalt(undefined, account.kdfSaltB64),
  );
  try {
    const stretched = await stretchMasterKey(masterKey);
    let userKey: SymmetricKey;
    try {
      userKey = await unprotectSymmetricKey(account.protectedKey, stretched);
    } catch {
      throw new ApiError(401, "Mật khẩu chính không đúng.", "invalid_password");
    }
    const mpHash = await deriveMasterPasswordHash(masterKey, masterPassword, 1);
    const token = await apiLoginPassword(
      account.serverUrl,
      account.email,
      mpHash,
      await getDeviceId(),
    );
    await setRefreshToken(token.refresh_token);
    await setSessionSecrets({
      userKeyB64: bytesToBase64(userKey.raw),
      accessToken: token.access_token,
      accessTokenExpiresAtMs: Date.now() + token.expires_in * 1000,
      unlockedAtMs: Date.now(),
    });
    await resetUnlockFailures();
    await scheduleAutoLock();
    await refreshActiveTabBadge();
  } finally {
    masterKey.fill(0);
  }
}

const SERVER_SESSION_EXPIRED_ERROR =
  "Phiên đăng nhập máy chủ đã hết hạn. Vui lòng khóa và mở khóa lại bằng Mật khẩu chính để kết nối lại.";

/**
 * Ensures a valid JWT access token, automatically rotating the refresh token if expired or near expiry.
 */
async function withValidAccessToken<T>(
  operation: (serverUrl: string, accessToken: string) => Promise<T>,
): Promise<T> {
  const [account, secrets, refreshToken] = await Promise.all([
    getAccount(),
    getSessionSecrets(),
    getRefreshToken(),
  ]);
  if (!account || !secrets) {
    throw new Error("Vault đang khóa.");
  }

  let currentToken = secrets.accessToken;
  const needsRefresh = Date.now() >= secrets.accessTokenExpiresAtMs - 60_000;

  if (needsRefresh && refreshToken) {
    try {
      const refreshed = await apiRefreshToken(account.serverUrl, refreshToken);
      currentToken = refreshed.access_token;
      await setRefreshToken(refreshed.refresh_token);
      await setSessionSecrets({
        ...secrets,
        accessToken: refreshed.access_token,
        accessTokenExpiresAtMs: Date.now() + refreshed.expires_in * 1000,
      });
    } catch (err) {
      if (err instanceof ApiError && (err.status === 400 || err.status === 401)) {
        await Promise.all([
          setRefreshToken(null),
          setSessionSecrets({
            ...secrets,
            accessToken: "",
            accessTokenExpiresAtMs: 0,
          }),
        ]);
        throw new ApiError(401, SERVER_SESSION_EXPIRED_ERROR);
      }
      throw err;
    }
  }

  if (!currentToken) {
    throw new ApiError(401, SERVER_SESSION_EXPIRED_ERROR);
  }

  try {
    return await operation(account.serverUrl, currentToken);
  } catch (err) {
    if (err instanceof ApiError && err.status === 401) {
      if (!refreshToken) {
        throw new ApiError(401, SERVER_SESSION_EXPIRED_ERROR);
      }
      try {
        const refreshed = await apiRefreshToken(account.serverUrl, refreshToken);
        await setRefreshToken(refreshed.refresh_token);
        await setSessionSecrets({
          ...secrets,
          accessToken: refreshed.access_token,
          accessTokenExpiresAtMs: Date.now() + refreshed.expires_in * 1000,
        });
        return await operation(account.serverUrl, refreshed.access_token);
      } catch (refreshErr) {
        if (refreshErr instanceof ApiError && (refreshErr.status === 400 || refreshErr.status === 401)) {
          await Promise.all([
            setRefreshToken(null),
            setSessionSecrets({
              ...secrets,
              accessToken: "",
              accessTokenExpiresAtMs: 0,
            }),
          ]);
          throw new ApiError(401, SERVER_SESSION_EXPIRED_ERROR);
        }
        throw refreshErr;
      }
    }
    throw err;
  }
}

async function syncEncryptedVaultFromServer(force = false): Promise<StoredVaultCache> {
  const account = await getAccount();
  if (!account) throw new Error("Not signed in.");

  const cached = await getVaultCache();
  let remoteRevision = 0;
  if (cached) {
    try {
      remoteRevision = await withValidAccessToken((url, token) =>
        apiGetRevisionDate(url, token),
      );
      if (!force && remoteRevision <= account.lastRevisionMs) {
        return cached;
      }
    } catch {
      if (!force) {
        // Offline fallback: return cached encrypted vault
        return cached;
      }
    }
  }

  const syncData = await withValidAccessToken((url, token) => apiSync(url, token));
  if (remoteRevision === 0) {
    remoteRevision = await withValidAccessToken((url, token) =>
      apiGetRevisionDate(url, token),
    ).catch(() => Date.now());
  }
  const nowIso = new Date().toISOString();
  const nextCache: StoredVaultCache = {
    folders: syncData.folders,
    ciphers: syncData.ciphers,
    updatedAt: nowIso,
  };
  await setVaultCache(nextCache);
  await setAccount({
    ...account,
    userId: syncData.profile.id,
    name: syncData.profile.name,
    protectedKey: syncData.profile.key,
    encryptedPrivateKey: syncData.profile.privateKey,
    lastRevisionMs: remoteRevision,
    lastSyncAt: nowIso,
  });
  // Notify any open popup so remote edits appear immediately
  chrome.runtime.sendMessage({ type: "OV_VAULT_UPDATED" }).catch(() => undefined);
  return nextCache;
}

async function decryptVaultCache(
  cache: StoredVaultCache,
  key: SymmetricKey,
  lastSyncAt: string | null,
  includeInternal = false,
): Promise<DecryptedVault> {
  const [folders, allCiphers] = await Promise.all([
    Promise.all(
      cache.folders.map(async (f) => {
        try {
          return await decryptFolder(f, key);
        } catch {
          return { ...f, name: "[Không giải mã được]" };
        }
      }),
    ),
    Promise.all(
      cache.ciphers.map(async (c) => {
        try {
          return await decryptCipher(c, key);
        } catch {
          return { ...c, name: "[Không giải mã được]" };
        }
      }),
    ),
  ]);

  await syncLocalAvatarFromDecryptedVault(allCiphers).catch(() => undefined);
  const ciphers = includeInternal
    ? allCiphers
    : allCiphers.filter((c) => !isInternalProfileCipher(c));

  return { folders, ciphers, lastSyncAt };
}

async function updateBadgeForTab(tabId: number, url?: string): Promise<void> {
  if (!url || (!url.startsWith("http://") && !url.startsWith("https://"))) {
    await chrome.action.setBadgeText({ tabId, text: "" });
    return;
  }

  const [account, secrets, cache] = await Promise.all([
    getAccount(),
    getSessionSecrets(),
    getVaultCache(),
  ]);

  if (!account || !secrets || !cache) {
    await chrome.action.setBadgeText({ tabId, text: "" });
    return;
  }

  try {
    const key = splitSymmetricKey(base64ToBytes(secrets.userKeyB64));
    const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
    const matches = findMatchingLogins(decrypted.ciphers, url, (await getSettings()).allowSubdomainAutofill);
    await chrome.action.setBadgeBackgroundColor({ tabId, color: "#0572EC" });
    await chrome.action.setBadgeTextColor({ tabId, color: "#FFFFFF" });
    await chrome.action.setBadgeText({
      tabId,
      text: matches.length > 0 ? String(Math.min(matches.length, 99)) : "",
    });
  } catch {
    await chrome.action.setBadgeText({ tabId, text: "" });
  }
}

async function refreshActiveTabBadge(): Promise<void> {
  await updateActionLockIcon();
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  if (tab?.id) {
    await updateBadgeForTab(tab.id, tab.url);
  }
}

async function setupContextMenus(): Promise<void> {
  await chrome.contextMenus.removeAll();
  chrome.contextMenus.create({
    id: CONTEXT_MENUS.AUTOFILL_LOGIN,
    title: "OpenVault: Tự động điền tài khoản",
    contexts: ["editable", "page"],
  });
  chrome.contextMenus.create({
    id: CONTEXT_MENUS.GENERATE_PASSWORD,
    title: "OpenVault: Tạo & sao chép mật khẩu mạnh",
    contexts: ["editable", "page"],
  });
}

async function writeClipboardViaOffscreen(text: string): Promise<boolean> {
  if (!chrome.offscreen) return false;
  const offscreenUrl = chrome.runtime.getURL("offscreen.html");
  let createdHere = false;
  try {
    const existing = await chrome.runtime.getContexts({
      contextTypes: [chrome.runtime.ContextType.OFFSCREEN_DOCUMENT],
      documentUrls: [offscreenUrl],
    });
    if (existing.length === 0) {
      try {
        await chrome.offscreen.createDocument({
          url: "offscreen.html",
          reasons: [chrome.offscreen.Reason.CLIPBOARD],
          justification: "Copy 2FA codes and clear sensitive passwords from clipboard automatically.",
        });
        createdHere = true;
      } catch {
        // Another concurrent call already created the single offscreen document
      }
    }

    const res = (await chrome.runtime.sendMessage({
      target: "offscreen",
      type: "OV_OFFSCREEN_CLIPBOARD",
      text,
    })) as { ok?: boolean } | undefined;
    // L-EX-3: remember exactly what we wrote so the timed clear only wipes
    // our own content, never text the user copied afterwards.
    if (res?.ok) {
      await chrome.storage.session.set({ [SESSION_KEYS.CLIPBOARD_EXPECTED]: text });
    }
    return Boolean(res?.ok);
  } catch {
    return false;
  } finally {
    if (createdHere) {
      await chrome.offscreen.closeDocument().catch(() => undefined);
    }
  }
}

async function clearClipboardIfOurs(): Promise<void> {
  // L-EX-3: only clear when the clipboard still holds exactly what the
  // extension wrote. The offscreen document compares and no-ops otherwise,
  // so a user's own copy is never destroyed.
  const res = await chrome.storage.session.get(SESSION_KEYS.CLIPBOARD_EXPECTED);
  const expected = res[SESSION_KEYS.CLIPBOARD_EXPECTED] as string | undefined;
  if (expected === undefined) return;
  await chrome.storage.session.remove(SESSION_KEYS.CLIPBOARD_EXPECTED);
  if (!chrome.offscreen) return;
  const offscreenUrl = chrome.runtime.getURL("offscreen.html");
  try {
    const existing = await chrome.runtime.getContexts({
      contextTypes: [chrome.runtime.ContextType.OFFSCREEN_DOCUMENT],
      documentUrls: [offscreenUrl],
    });
    if (existing.length === 0) {
      try {
        await chrome.offscreen.createDocument({
          url: "offscreen.html",
          reasons: [chrome.offscreen.Reason.CLIPBOARD],
          justification: "Clear sensitive passwords from clipboard automatically.",
        });
      } catch {
        return;
      }
      await chrome.runtime
        .sendMessage({ target: "offscreen", type: "OV_OFFSCREEN_CLIPBOARD_CLEAR", expected })
        .catch(() => undefined);
      await chrome.offscreen.closeDocument().catch(() => undefined);
    } else {
      await chrome.runtime
        .sendMessage({ target: "offscreen", type: "OV_OFFSCREEN_CLIPBOARD_CLEAR", expected })
        .catch(() => undefined);
    }
  } catch {
    // Offscreen unavailable — leave the clipboard untouched (safe default).
  }
}

async function scheduleClipboardClear(): Promise<void> {
  const settings = await getSettings();
  await chrome.alarms.clear(ALARMS.CLEAR_CLIPBOARD);
  if (settings.clipboardClearSeconds > 0) {
    await chrome.alarms.create(ALARMS.CLEAR_CLIPBOARD, {
      when: Date.now() + settings.clipboardClearSeconds * 1000,
    });
  }
}

async function reconcileBrowserPasswordManagerPreference(
  enabled: boolean,
): Promise<DefaultManagerControlStatus> {
  const services = chrome.privacy?.services;
  if (!services?.passwordSavingEnabled) {
    return "unsupported";
  }
  try {
    const initial = await services.passwordSavingEnabled.get({});
    if (
      initial.levelOfControl === "controlled_by_other_extensions" ||
      initial.levelOfControl === "not_controllable"
    ) {
      return initial.levelOfControl;
    }

    if (enabled) {
      await Promise.allSettled([
        services.passwordSavingEnabled.set({ value: false }),
        services.autofillCreditCardEnabled?.set({ value: false }),
        services.autofillAddressEnabled?.set({ value: false }),
      ]);
    } else {
      await Promise.allSettled([
        services.passwordSavingEnabled.clear({}),
        services.autofillCreditCardEnabled?.clear({}),
        services.autofillAddressEnabled?.clear({}),
      ]);
    }

    const updated = await services.passwordSavingEnabled.get({});
    return (updated.levelOfControl as DefaultManagerControlStatus) ?? "unsupported";
  } catch {
    return "not_controllable";
  }
}

function cardLast4(number: string): string {
  return number.replace(/\D/g, "").slice(-4);
}

/**
 * H-EX-4: Card/Identity ciphers carry no URIs in the Bitwarden data model,
 * so true domain filtering is impossible for them. Mitigation instead:
 * - the dropdown list only ever receives NON-SENSITIVE metadata (name, brand,
 *   last-4, expiry; name + fullName for identities);
 * - the full card number / CVV and the full identity are only returned by
 *   GET_CARD_FULL / GET_IDENTITY_FULL after the user explicitly picks that
 *   one item on that page.
 */
function buildCardCandidates(ciphers: CipherPayload[]): CardAutofillCandidate[] {
  return ciphers
    .filter((c) => !c.deletedDate && c.type === CipherType.Card && c.card && c.id)
    .map((c) => ({
      id: c.id!,
      name: c.name,
      cardholderName: c.card?.cardholderName ?? "",
      brand: c.card?.brand ?? "",
      number: "",
      last4: cardLast4(c.card?.number ?? ""),
      expMonth: c.card?.expMonth ?? "",
      expYear: c.card?.expYear ?? "",
      code: "",
    }))
    .sort((a, b) => a.name.localeCompare(b.name));
}

function buildFullCardCandidate(cipher: CipherPayload): CardAutofillCandidate | null {
  if (cipher.deletedDate || cipher.type !== CipherType.Card || !cipher.card || !cipher.id) {
    return null;
  }
  const number = cipher.card.number ?? "";
  return {
    id: cipher.id,
    name: cipher.name,
    cardholderName: cipher.card.cardholderName ?? "",
    brand: cipher.card.brand ?? "",
    number,
    last4: cardLast4(number),
    expMonth: cipher.card.expMonth ?? "",
    expYear: cipher.card.expYear ?? "",
    code: cipher.card.code ?? "",
  };
}

function buildIdentityCandidates(ciphers: CipherPayload[]): IdentityAutofillCandidate[] {
  return ciphers
    .filter((c) => !c.deletedDate && c.type === CipherType.Identity && c.identity && c.id)
    .map((c) => {
      const idn = c.identity!;
      const firstName = idn.firstName ?? "";
      const middleName = idn.middleName ?? "";
      const lastName = idn.lastName ?? "";
      const fullName = [firstName, middleName, lastName].filter(Boolean).join(" ").trim() || c.name;
      return {
        id: c.id!,
        name: c.name,
        firstName,
        middleName,
        lastName,
        fullName,
        email: "",
        phone: "",
        company: "",
        address1: "",
        address2: "",
        city: "",
        state: "",
        postalCode: "",
        country: "",
      };
    })
    .sort((a, b) => a.name.localeCompare(b.name));
}

function buildFullIdentityCandidate(cipher: CipherPayload): IdentityAutofillCandidate | null {
  if (cipher.deletedDate || cipher.type !== CipherType.Identity || !cipher.identity || !cipher.id) {
    return null;
  }
  const idn = cipher.identity;
  const firstName = idn.firstName ?? "";
  const middleName = idn.middleName ?? "";
  const lastName = idn.lastName ?? "";
  const fullName = [firstName, middleName, lastName].filter(Boolean).join(" ").trim() || cipher.name;
  return {
    id: cipher.id,
    name: cipher.name,
    firstName,
    middleName,
    lastName,
    fullName,
    email: idn.email ?? "",
    phone: idn.phone ?? "",
    company: idn.company ?? "",
    address1: idn.address1 ?? "",
    address2: idn.address2 ?? "",
    city: idn.city ?? "",
    state: idn.state ?? "",
    postalCode: idn.postalCode ?? "",
    country: idn.country ?? "",
  };
}

async function buildTotpCandidates(
  ciphers: CipherPayload[],
  url: string,
): Promise<TotpAutofillCandidate[]> {
  const loginMatches = findMatchingLogins(ciphers, url, (await getSettings()).allowSubdomainAutofill).filter((m) => Boolean(m.totp));
  const out: TotpAutofillCandidate[] = [];
  for (const m of loginMatches) {
    if (!m.totp) continue;
    try {
      const generated = await generateTotp(m.totp);
      out.push({
        id: m.id,
        name: m.name,
        username: m.username,
        code: generated.code,
        remainingSeconds: generated.remainingSeconds,
        period: generated.period,
      });
    } catch {
      // Skip malformed TOTP secret
    }
  }
  return out;
}

async function autoCopyTotpForCipher(totpSecret: string | null | undefined): Promise<string | null> {
  if (!totpSecret) return null;
  const settings = await getSettings();
  if (!settings.autoCopyTotp) return null;
  try {
    const { code } = await generateTotp(totpSecret);
    const ok = await writeClipboardViaOffscreen(code);
    if (ok) {
      await scheduleClipboardClear();
      return code;
    }
  } catch {
    // Ignore malformed TOTP secret
  }
  return null;
}

async function autofillCandidateInTab(tabId: number, cipherId?: string): Promise<boolean> {
  const { key, account } = await getUnlockedKey();
  const tab = await chrome.tabs.get(tabId);
  if (!tab.url) return false;

  const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
  const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);

  let target = decrypted.ciphers.find((c) => c.id === cipherId && !c.deletedDate);
  if (!target) {
    const matches = findMatchingLogins(decrypted.ciphers, tab.url, (await getSettings()).allowSubdomainAutofill);
    const top = matches[0];
    if (!top) return false;
    target = decrypted.ciphers.find((c) => c.id === top.id);
  }

  if (!target) return false;

  if (target.type === CipherType.Card && target.card && target.id) {
    const card = buildFullCardCandidate(target);
    if (!card) return false;
    // H-EX-2: address the top frame explicitly — never broadcast credentials
    // to every frame in the tab.
    const res = (await chrome.tabs.sendMessage(tabId, {
      type: "OV_FILL_CARD",
      card,
    }, { frameId: 0 })) as { ok?: boolean } | undefined;
    return Boolean(res?.ok);
  }

  if (target.type === CipherType.Identity && target.identity && target.id) {
    const identity = buildFullIdentityCandidate(target);
    if (!identity) return false;
    const res = (await chrome.tabs.sendMessage(tabId, {
      type: "OV_FILL_IDENTITY",
      identity,
    }, { frameId: 0 })) as { ok?: boolean } | undefined;
    return Boolean(res?.ok);
  }

  if (!target.login) return false;

  const copiedTotpCode = await autoCopyTotpForCipher(target.login.totp);

  const res = (await chrome.tabs.sendMessage(tabId, {
    type: "OV_FILL_CREDENTIALS",
    username: target.login.username ?? "",
    password: target.login.password ?? "",
    totp: target.login.totp ?? null,
    copiedTotpCode,
    itemName: target.name,
  }, { frameId: 0 })) as { ok?: boolean } | undefined;
  return Boolean(res?.ok ?? true);
}

function verifySenderPasskeyOrigin(
  rpId: string,
  claimedOrigin: string,
  sender: chrome.runtime.MessageSender,
): boolean {
  if (!isValidRpIdForOrigin(rpId, claimedOrigin)) return false;
  // Fail closed: require Chrome-attested sender.url for all passkey operations.
  if (!sender.url) return false;
  try {
    const senderOrigin = new URL(sender.url).origin;
    if (senderOrigin !== claimedOrigin) return false;
  } catch {
    return false;
  }
  return true;
}

function findMatchingPasskeys(
  ciphers: CipherPayload[],
  rpId: string,
  allowCredentialIds: string[] = [],
): Array<{ cipher: CipherPayload; credential: Fido2Credential }> {
  const cleanRp = rpId.trim().toLowerCase().replace(/\.$/, "");
  const allowSet = allowCredentialIds.length > 0 ? new Set(allowCredentialIds) : null;
  const results: Array<{ cipher: CipherPayload; credential: Fido2Credential }> = [];

  for (const cipher of ciphers) {
    if (cipher.deletedDate || cipher.type !== CipherType.Login || !cipher.id) continue;
    const creds = cipher.login?.fido2Credentials;
    if (!creds || creds.length === 0) continue;
    for (const credential of creds) {
      if (credential.rpId.trim().toLowerCase().replace(/\.$/, "") !== cleanRp) continue;
      if (allowSet && !allowSet.has(credential.credentialId)) continue;
      results.push({ cipher, credential });
    }
  }

  results.sort((a, b) => {
    const favDiff = Number(Boolean(b.cipher.favorite)) - Number(Boolean(a.cipher.favorite));
    if (favDiff !== 0) return favDiff;
    return (b.credential.creationDate ?? "").localeCompare(a.credential.creationDate ?? "");
  });
  return results;
}

// --- Message Handler ---

const RECOVERY_KDF_ITERATIONS = 200_000;

async function wrapRecoveryKit(userKey: SymmetricKey, formattedKey: string) {
  const recoverySaltBytes = generateKdfSalt();
  const recoverySalt = bytesToBase64(recoverySaltBytes);
  const recoveryMasterKey = await deriveMasterKey(
    formattedKey,
    "ov-recovery-kit",
    { kdf: 0, kdfIterations: RECOVERY_KDF_ITERATIONS },
    recoverySaltBytes,
  );
  try {
    const stretched = await stretchMasterKey(recoveryMasterKey);
    const recoveryEncryptedKey = await protectSymmetricKey(userKey, stretched);
    const recoveryVerifier = await deriveMasterPasswordHash(
      recoveryMasterKey,
      formattedKey,
      1,
    );
    return {
      recoveryEncryptedKey,
      recoverySalt,
      recoveryKdfIterations: RECOVERY_KDF_ITERATIONS,
      recoveryVerifier,
    };
  } finally {
    recoveryMasterKey.fill(0);
    recoverySaltBytes.fill(0);
  }
}


async function handleUnlockMaster(
  masterPassword: string,
): Promise<BgResponse<{ unlocked: boolean }>> {
  const account = await getAccount();
  if (!account) {
    return { ok: false, error: "Chưa có tài khoản. Vui lòng đăng nhập." };
  }

  // L-EX-6: progressive delay + lockout after consecutive failures.
  // NOTE: this is a client-side UX mitigation only — the Argon2id KDF
  // cost is the real offline barrier, and a local attacker who copies
  // the profile can reset this counter. It stops casual guessing and
  // automated retries through the UI.
  const failures = await getUnlockFailures();
  if (failures.lockedUntilMs && failures.lockedUntilMs > Date.now()) {
    const minutes = Math.ceil((failures.lockedUntilMs - Date.now()) / 60_000);
    return {
      ok: false,
      error: `Đã nhập sai Master Password quá nhiều lần. Vui lòng thử lại sau ${minutes} phút.`,
    };
  }
  await sleep(unlockFailureDelayMs(failures.count));

  const masterKey = await deriveMasterKey(
    masterPassword,
    account.email,
    account.kdfConfig,
    resolveKdfSalt(undefined, account.kdfSaltB64),
  );
  const stretched = await stretchMasterKey(masterKey);

  let userKey: SymmetricKey;
  try {
    userKey = await unprotectSymmetricKey(account.protectedKey, stretched);
  } catch {
    const next = await recordUnlockFailure();
    const remaining = UNLOCK_MAX_FAILURES_BEFORE_LOCKOUT - next.count;
    return {
      ok: false,
      error:
        next.lockedUntilMs && next.lockedUntilMs > Date.now()
          ? "Master Password không chính xác. Đã tạm khóa mở khóa 15 phút sau quá nhiều lần sai."
          : `Master Password không chính xác (còn ${Math.max(0, remaining)} lần thử trước khi tạm khóa).`,
    };
  }
  await resetUnlockFailures();

  // Refresh access token if online; fall back to password login if refresh token is expired/revoked;
  // allow offline unlock with cached vault if network fails.
  let accessToken = "";
  let expiresAtMs = 0;
  const refreshToken = await getRefreshToken();
  if (refreshToken) {
    try {
      const refreshed = await apiRefreshToken(account.serverUrl, refreshToken);
      accessToken = refreshed.access_token;
      expiresAtMs = Date.now() + refreshed.expires_in * 1000;
      await setRefreshToken(refreshed.refresh_token);
    } catch {
      await setRefreshToken(null);
    }
  }
  if (!accessToken) {
    try {
      const mpHash = await deriveMasterPasswordHash(masterKey, masterPassword, 1);
      const token = await apiLoginPassword(
        account.serverUrl,
        account.email,
        mpHash,
        await getDeviceId(),
      );
      accessToken = token.access_token;
      expiresAtMs = Date.now() + token.expires_in * 1000;
      await setRefreshToken(token.refresh_token);
    } catch {
      // Offline unlock still works against locally cached encrypted vault
    }
  }

  await setSessionSecrets({
    userKeyB64: bytesToBase64(userKey.raw),
    accessToken,
    accessTokenExpiresAtMs: expiresAtMs,
    unlockedAtMs: Date.now(),
  });

  // Reset PIN failure counter & restore RAM-only PIN record after browser restart
  const { localState, sessionRecord } = await getPinState();
  if (localState) {
    if (localState.failedAttempts > 0) {
      await chrome.storage.local.set({
        [LOCAL_KEYS.PIN_LOCAL]: { ...localState, failedAttempts: 0 },
      });
    }
    if (
      localState.requireMasterOnRestart &&
      !sessionRecord &&
      localState.encryptedSessionRecord
    ) {
      try {
        const json = await decryptString(localState.encryptedSessionRecord, userKey);
        const restored = JSON.parse(json) as PinProtectedRecord;
        if (restored.saltB64 && restored.protectedKey && restored.iterations > 0) {
          await chrome.storage.session.set({ [SESSION_KEYS.PIN_SESSION]: restored });
        }
      } catch {
        // Ignore corrupted record; user can re-configure PIN in Settings
      }
    }
  }

  if (accessToken) {
    await syncEncryptedVaultFromServer(false).catch(() => undefined);
  }
  await scheduleAutoLock();
  await refreshActiveTabBadge();

  return { ok: true, data: { unlocked: true } };
}

async function handleUnlockPin(
  pin: string,
): Promise<BgResponse<{ unlocked: boolean }>> {
  const [account, pinInfo] = await Promise.all([getAccount(), getPinState()]);
  if (!account) {
    return { ok: false, error: "Chưa có tài khoản. Vui lòng đăng nhập." };
  }

  const localState = pinInfo.localState;
  const activeRecord = localState
    ? localState.requireMasterOnRestart
      ? pinInfo.sessionRecord
      : localState.record
    : null;

  if (!localState || !activeRecord) {
    return {
      ok: false,
      error: "Mã PIN chưa sẵn sàng (cần mở bằng Master Password sau khi khởi động lại Chrome).",
    };
  }

  let userKey: SymmetricKey;
  try {
    userKey = await unprotectUserKeyWithPin(activeRecord, pin);
  } catch {
    const nextFailed = localState.failedAttempts + 1;
    if (nextFailed >= localState.maxAttempts) {
      await clearAllPinData();
      return {
        ok: false,
        error: `Sai mã PIN ${localState.maxAttempts} lần liên tiếp — đã tự động hủy mã PIN vì bảo mật. Vui lòng mở khóa bằng Master Password.`,
      };
    }
    await chrome.storage.local.set({
      [LOCAL_KEYS.PIN_LOCAL]: { ...localState, failedAttempts: nextFailed },
    });
    const remaining = localState.maxAttempts - nextFailed;
    return {
      ok: false,
      error: `Mã PIN không chính xác (còn ${remaining}/${localState.maxAttempts} lần thử).`,
    };
  }

  // Reset failure counter & remember PIN length on success (for seamless auto-unlock)
  if (localState.failedAttempts > 0 || localState.pinLength !== pin.length) {
    await chrome.storage.local.set({
      [LOCAL_KEYS.PIN_LOCAL]: {
        ...localState,
        failedAttempts: 0,
        pinLength: pin.length,
      },
    });
  }

  let accessToken = "";
  let expiresAtMs = 0;
  try {
    const refreshToken = await getRefreshToken();
    if (refreshToken) {
      const refreshed = await apiRefreshToken(account.serverUrl, refreshToken);
      accessToken = refreshed.access_token;
      expiresAtMs = Date.now() + refreshed.expires_in * 1000;
      await setRefreshToken(refreshed.refresh_token);
    }
  } catch {
    // Offline unlock still works against locally cached encrypted vault
  }

  await setSessionSecrets({
    userKeyB64: bytesToBase64(userKey.raw),
    accessToken,
    accessTokenExpiresAtMs: expiresAtMs,
    unlockedAtMs: Date.now(),
  });

  if (accessToken) {
    await syncEncryptedVaultFromServer(false).catch(() => undefined);
  }
  await scheduleAutoLock();
  await refreshActiveTabBadge();

  return { ok: true, data: { unlocked: true } };
}

// --- Inline unlock (trusted extension-origin iframe at the web input) ---

interface InlineUnlockChallenge {
  tabId: number;
  frameId: number;
  origin: string;
  hostname: string;
  expiresAtMs: number;
}

const INLINE_UNLOCK_TTL_MS = 2 * 60 * 1000;
const TRUSTED_UNLOCK_PAGES = new Set([
  "/popup.html",
  "/sidepanel.html",
  "/inline-unlock.html",
]);

/**
 * Unlock secrets may only arrive from our own extension pages. A content
 * script (sender.url = the web page) can never call UNLOCK /
 * UNLOCK_WITH_PIN directly, even if a future content-script bug tried.
 */
function isTrustedUnlockSender(sender: chrome.runtime.MessageSender): boolean {
  if (!sender.url) return false;
  try {
    const url = new URL(sender.url);
    return (
      url.protocol === "chrome-extension:" &&
      url.host === chrome.runtime.id &&
      TRUSTED_UNLOCK_PAGES.has(url.pathname)
    );
  } catch {
    return false;
  }
}

function isInlineUnlockSender(sender: chrome.runtime.MessageSender): boolean {
  if (!sender.url || typeof sender.tab?.id !== "number") return false;
  // The embedded frame is a subframe; opening inline-unlock.html as a
  // top-level tab (frameId 0) must never be able to spend a challenge.
  if ((sender.frameId ?? 0) === 0) return false;
  try {
    const url = new URL(sender.url);
    return (
      url.protocol === "chrome-extension:" &&
      url.host === chrome.runtime.id &&
      url.pathname === "/inline-unlock.html"
    );
  } catch {
    return false;
  }
}

async function getInlineUnlockChallenges(): Promise<
  Record<string, InlineUnlockChallenge>
> {
  const res = await chrome.storage.session.get(
    SESSION_KEYS.INLINE_UNLOCK_CHALLENGES,
  );
  const raw = res[SESSION_KEYS.INLINE_UNLOCK_CHALLENGES];
  return raw && typeof raw === "object"
    ? (raw as Record<string, InlineUnlockChallenge>)
    : {};
}

async function setInlineUnlockChallenges(
  challenges: Record<string, InlineUnlockChallenge>,
): Promise<void> {
  await chrome.storage.session.set({
    [SESSION_KEYS.INLINE_UNLOCK_CHALLENGES]: challenges,
  });
}

async function pruneInlineUnlockChallenges(
  challenges: Record<string, InlineUnlockChallenge>,
): Promise<Record<string, InlineUnlockChallenge>> {
  const now = Date.now();
  const kept: Record<string, InlineUnlockChallenge> = {};
  for (const [nonce, challenge] of Object.entries(challenges)) {
    if (challenge.expiresAtMs > now) kept[nonce] = challenge;
  }
  if (Object.keys(kept).length !== Object.keys(challenges).length) {
    await setInlineUnlockChallenges(kept);
  }
  return kept;
}

async function buildInlineUnlockContext(
  challenge: InlineUnlockChallenge,
): Promise<InlineUnlockContextResponse> {
  const [account, secrets, settings, pinInfo] = await Promise.all([
    getAccount(),
    getSessionSecrets(),
    getSettings(),
    getPinState(),
  ]);
  const pinLocal = pinInfo.localState;
  const pinMaxAttempts = pinLocal?.maxAttempts ?? settings.pinMaxAttempts;
  const pinRemainingAttempts = pinLocal
    ? Math.max(0, pinMaxAttempts - pinLocal.failedAttempts)
    : settings.pinMaxAttempts;
  return {
    hasAccount: account !== null,
    email: account?.email ?? null,
    unlocked: Boolean(account && secrets),
    origin: challenge.origin,
    hostname: challenge.hostname,
    pinAvailableNow: Boolean(
      account &&
        pinLocal &&
        (pinLocal.requireMasterOnRestart
          ? pinInfo.sessionRecord
          : pinLocal.record) &&
        pinRemainingAttempts > 0,
    ),
    pinLength: pinLocal?.pinLength ?? 6,
    pinRemainingAttempts,
    pinMaxAttempts,
    language: resolveAppLanguage(
      settings.language,
      settings.languageExplicit,
      getBrowserLanguage(),
    ),
  };
}

async function resolveInlineUnlockChallenge(
  nonce: string,
  sender: chrome.runtime.MessageSender,
): Promise<InlineUnlockChallenge | null> {
  if (!isInlineUnlockSender(sender) || !nonce) return null;
  const challenges = await pruneInlineUnlockChallenges(
    await getInlineUnlockChallenges(),
  );
  const challenge = challenges[nonce];
  if (!challenge || challenge.tabId !== sender.tab?.id) return null;
  return challenge;
}

async function deleteInlineUnlockChallenge(nonce: string): Promise<void> {
  const challenges = await getInlineUnlockChallenges();
  if (!(nonce in challenges)) return;
  delete challenges[nonce];
  await setInlineUnlockChallenges(challenges);
}

async function handleMessage(
  request: BgRequest,
  sender: chrome.runtime.MessageSender,
): Promise<BgResponse> {
  switch (request.type) {
    case "GET_STATUS": {
      await updateActionLockIcon();
      const [account, secrets, settings, pendingSave, pinInfo] = await Promise.all([
        getAccount(),
        getSessionSecrets(),
        getSettings(),
        getPendingSave(),
        getPinState(),
      ]);
      const defaultManagerControl = await reconcileBrowserPasswordManagerPreference(
        settings.defaultBrowserPasswordManager,
      );
      const pinState = pinInfo.localState;
      const activeRecord = pinState
        ? pinState.requireMasterOnRestart
          ? pinInfo.sessionRecord
          : pinState.record
        : null;
      const remainingAttempts = pinState
        ? Math.max(0, pinState.maxAttempts - pinState.failedAttempts)
        : settings.pinMaxAttempts;

      const data: VaultStatusResponse = {
        hasAccount: account !== null,
        unlocked: account !== null && secrets !== null,
        email: account?.email ?? null,
        accountName: account?.name ?? account?.username ?? null,
        serverUrl: account?.serverUrl ?? DEFAULT_SERVER_URL,
        lastSyncAt: account?.lastSyncAt ?? null,
        settings,
        pendingSave,
        pinEnabled: pinState !== null,
        pinAvailableNow: activeRecord !== null && remainingAttempts > 0,
        pinRequireMasterOnRestart: pinState?.requireMasterOnRestart ?? true,
        pinRemainingAttempts: remainingAttempts,
        pinMaxAttempts: pinState?.maxAttempts ?? settings.pinMaxAttempts,
        pinLength: pinState?.pinLength ?? 6,
        defaultManagerControl,
      };
      return { ok: true, data };
    }

    case "REGISTER": {
      const serverUrl = normalizeServerUrl(request.serverUrl || DEFAULT_SERVER_URL);
      const email = request.email.trim().toLowerCase();
      const kdfConfig = DEFAULT_ARGON2ID_CONFIG;

      // L-CR-1 follow-up: new accounts use a random KDF salt — but ONLY
      // when the server advertises support (prelogin `kdfSaltSupported`).
      // A random salt the server does not store would make the account
      // unreachable from any other device, so without that signal the
      // account stays on the legacy email-derived salt. The probe failure
      // (offline, old server) is not fatal: it just means legacy salt.
      let kdfSalt: Uint8Array | undefined;
      let kdfSaltB64: string | undefined;
      try {
        const probe = await apiPrelogin(serverUrl, email);
        if (probe.kdfSaltSupported) {
          kdfSalt = generateKdfSalt();
          kdfSaltB64 = bytesToBase64(kdfSalt);
        }
      } catch {
        // Legacy salt below.
      }

      const masterKey = await deriveMasterKey(request.masterPassword, email, kdfConfig, kdfSalt);
      const masterPasswordHash = await deriveMasterPasswordHash(masterKey, request.masterPassword, 1);
      const stretched = await stretchMasterKey(masterKey);
      const userKey = generateUserSymmetricKey();
      const protectedKey = await protectSymmetricKey(userKey, stretched);
      const rsa = await generateProtectedRsaKeyPair(userKey);

      const username = request.username?.trim().toLowerCase() || undefined;
      await apiRegister(serverUrl, {
        email,
        ...(username ? { username } : {}),
        name: request.name.trim() || email.split("@")[0] || "OpenVault User",
        masterPasswordHash,
        masterPasswordHint: request.masterPasswordHint?.trim() || undefined,
        userSymmetricKey: protectedKey,
        kdf: kdfConfig.kdf,
        kdfIterations: kdfConfig.kdfIterations,
        kdfMemory: kdfConfig.kdfMemory,
        kdfParallelism: kdfConfig.kdfParallelism,
        ...(kdfSaltB64 ? { kdfSalt: kdfSaltB64 } : {}),
        userAsymmetricKeys: rsa,
      });

      const deviceId = await getDeviceId();
      const token = await apiLoginPassword(serverUrl, email, masterPasswordHash, deviceId);

      await setAccount({
        serverUrl,
        email,
        username: token.username ?? username ?? null,
        name: request.name.trim() || null,
        kdfConfig,
        ...(kdfSaltB64 ? { kdfSaltB64 } : {}),
        protectedKey: token.Key,
        encryptedPrivateKey: token.PrivateKey,
        lastRevisionMs: 0,
        lastSyncAt: null,
      });
      await setRefreshToken(token.refresh_token);
      await setSessionSecrets({
        userKeyB64: bytesToBase64(userKey.raw),
        accessToken: token.access_token,
        accessTokenExpiresAtMs: Date.now() + token.expires_in * 1000,
        unlockedAtMs: Date.now(),
      });

      let recoveryKey: string | null = null;
      let recoveryKitConfigured = false;
      try {
        const generated = generateRecoveryKey();
        try {
          const kit = await wrapRecoveryKit(userKey, generated.formatted);
          await apiSetRecoveryKit(serverUrl, token.access_token, {
            masterPasswordHash,
            ...kit,
          });
          recoveryKey = generated.formatted;
          recoveryKitConfigured = true;
        } finally {
          generated.rawBytes.fill(0);
        }
      } catch {
        // Account creation already succeeded. Never show a recovery key
        // that the server did not accept; the UI tells the user to create
        // one from Settings instead.
        recoveryKey = null;
        recoveryKitConfigured = false;
      }

      await clearAllPinData();
      await syncEncryptedVaultFromServer(true);
      await scheduleAutoLock();
      await chrome.alarms.create(ALARMS.SYNC_POLL, { periodInMinutes: 0.5 });
      await refreshActiveTabBadge();

      return { ok: true, data: { email, serverUrl, recoveryKey, recoveryKitConfigured } };
    }

    case "RECOVER_ACCOUNT": {
      const serverUrl = normalizeServerUrl(request.serverUrl || DEFAULT_SERVER_URL);
      const email = request.email.trim().toLowerCase();
      const formattedKey = request.recoveryKey.trim().toUpperCase();
      if (!email.includes("@") || !formattedKey.startsWith("OVRK-")) {
        return { ok: false, error: "Email hoặc khóa khôi phục không đúng." };
      }

      const params = await apiRecoveryChallenge(serverUrl, email);
      if (!params.recoverySalt) {
        return { ok: false, error: "Email hoặc khóa khôi phục không đúng." };
      }
      const recoveryIterations = params.recoveryKdfIterations ?? RECOVERY_KDF_ITERATIONS;
      const recoverySaltBytes = base64ToBytes(params.recoverySalt);
      const recoveryMasterKey = await deriveMasterKey(
        formattedKey,
        "ov-recovery-kit",
        { kdf: 0, kdfIterations: recoveryIterations },
        recoverySaltBytes,
      );
      let userKey: SymmetricKey;
      let recoveryVerifier: string;
      try {
        recoveryVerifier = await deriveMasterPasswordHash(
          recoveryMasterKey,
          formattedKey,
          1,
        );
        const challenge = await apiRecoveryChallenge(serverUrl, email, recoveryVerifier);
        if (!challenge.recoveryEncryptedKey) {
          return { ok: false, error: "Email hoặc khóa khôi phục không đúng." };
        }
        const recoveryStretched = await stretchMasterKey(recoveryMasterKey);
        userKey = await unprotectSymmetricKey(
          challenge.recoveryEncryptedKey,
          recoveryStretched,
        );
      } finally {
        recoveryMasterKey.fill(0);
        recoverySaltBytes.fill(0);
      }

      const kdfConfig = DEFAULT_ARGON2ID_CONFIG;
      const kdfSalt = generateKdfSalt();
      const kdfSaltB64 = bytesToBase64(kdfSalt);
      const newMasterKey = await deriveMasterKey(
        request.newMasterPassword,
        email,
        kdfConfig,
        kdfSalt,
      );
      try {
        const newMasterPasswordHash = await deriveMasterPasswordHash(
          newMasterKey,
          request.newMasterPassword,
          1,
        );
        const newStretched = await stretchMasterKey(newMasterKey);
        const newProtectedKey = await protectSymmetricKey(userKey, newStretched);
        await apiRecoverAccount(serverUrl, {
          email,
          recoveryVerifier,
          newMasterPasswordHash,
          key: newProtectedKey,
          kdf: kdfConfig.kdf,
          kdfIterations: kdfConfig.kdfIterations,
          kdfMemory: kdfConfig.kdfMemory,
          kdfParallelism: kdfConfig.kdfParallelism,
          kdfSalt: kdfSaltB64,
        });

        const deviceId = await getDeviceId();
        const token = await apiLoginPassword(
          serverUrl,
          email,
          newMasterPasswordHash,
          deviceId,
        );
        const canonicalEmail = token.email?.trim().toLowerCase() || email;
        await setAccount({
          serverUrl,
          email: canonicalEmail,
          username: token.username ?? null,
          name: null,
          kdfConfig: {
            kdf: token.Kdf,
            kdfIterations: token.KdfIterations,
            kdfMemory: token.KdfMemory,
            kdfParallelism: token.KdfParallelism,
          },
          kdfSaltB64,
          protectedKey: token.Key,
          encryptedPrivateKey: token.PrivateKey,
          lastRevisionMs: 0,
          lastSyncAt: null,
        });
        await setRefreshToken(token.refresh_token);
        await setSessionSecrets({
          userKeyB64: bytesToBase64(userKey.raw),
          accessToken: token.access_token,
          accessTokenExpiresAtMs: Date.now() + token.expires_in * 1000,
          unlockedAtMs: Date.now(),
        });
        await clearAllPinData();
        await syncEncryptedVaultFromServer(true);
        await scheduleAutoLock();
        await chrome.alarms.create(ALARMS.SYNC_POLL, { periodInMinutes: 0.5 });
        await refreshActiveTabBadge();
        return { ok: true, data: { email: canonicalEmail, serverUrl } };
      } finally {
        newMasterKey.fill(0);
        kdfSalt.fill(0);
      }
    }

    case "LOGIN": {
      const serverUrl = normalizeServerUrl(request.serverUrl || DEFAULT_SERVER_URL);
      const email = request.email.trim().toLowerCase();
      const prelogin = await apiPrelogin(serverUrl, email);
      const kdfConfig = prelogin.kdf;
      // L-CR-1: server salt wins; fall back to the salt cached from a
      // previous login on this device (same email only); else legacy.
      const previousAccount = await getAccount();
      const cachedSaltB64 =
        previousAccount?.email === email ? previousAccount.kdfSaltB64 : undefined;
      const kdfSaltB64 = prelogin.kdfSaltB64 ?? cachedSaltB64;

      const masterKey = await deriveMasterKey(
        request.masterPassword,
        email,
        kdfConfig,
        resolveKdfSalt(prelogin.kdfSaltB64, cachedSaltB64),
      );
      const masterPasswordHash = await deriveMasterPasswordHash(masterKey, request.masterPassword, 1);
      const stretched = await stretchMasterKey(masterKey);

      const deviceId = await getDeviceId();
      const token = await apiLoginPassword(serverUrl, email, masterPasswordHash, deviceId);
      const userKey = await unprotectSymmetricKey(token.Key, stretched);
      const canonicalEmail = token.email?.trim().toLowerCase() || email;

      await setAccount({
        serverUrl,
        email: canonicalEmail,
        username: token.username ?? null,
        name: null,
        kdfConfig: {
          kdf: token.Kdf,
          kdfIterations: token.KdfIterations,
          kdfMemory: token.KdfMemory,
          kdfParallelism: token.KdfParallelism,
        },
        ...(kdfSaltB64 ? { kdfSaltB64 } : {}),
        protectedKey: token.Key,
        encryptedPrivateKey: token.PrivateKey,
        lastRevisionMs: 0,
        lastSyncAt: null,
      });
      await setRefreshToken(token.refresh_token);
      await setSessionSecrets({
        userKeyB64: bytesToBase64(userKey.raw),
        accessToken: token.access_token,
        accessTokenExpiresAtMs: Date.now() + token.expires_in * 1000,
        unlockedAtMs: Date.now(),
      });

      await clearAllPinData();
      await syncEncryptedVaultFromServer(true);
      await scheduleAutoLock();
      await chrome.alarms.create(ALARMS.SYNC_POLL, { periodInMinutes: 0.5 });
      await refreshActiveTabBadge();

      return { ok: true, data: { email: canonicalEmail, serverUrl } };
    }

    case "SET_PIN": {
      // M-EX-2: PIN must be at least 6 digits (a 4-digit PIN is only 10,000
      // combinations). crypto-core still accepts 4–32 chars, so the
      // extension enforces the stronger floor here.
      if (!/^\d{6,32}$/.test(request.pin)) {
        return {
          ok: false,
          error: "Mã PIN phải gồm ít nhất 6 chữ số (tối đa 32).",
        };
      }
      // M-EX-2: default to requireMasterOnRestart=true for new PINs — the
      // PIN record is then encrypted with the UserKey instead of lying
      // plaintext in chrome.storage.local, so a copied profile cannot be
      // brute-forced offline without the Master Password.
      const requireMasterOnRestart = request.requireMasterOnRestart ?? true;
      const [{ key }, settings] = await Promise.all([getUnlockedKey(), getSettings()]);
      const record = await protectUserKeyWithPin(key, request.pin);
      const encryptedSessionRecord = requireMasterOnRestart
        ? await encryptString(JSON.stringify(record), key)
        : null;
      const maxAttempts = Math.min(
        10,
        Math.max(3, request.maxAttempts ?? settings.pinMaxAttempts ?? MAX_PIN_ATTEMPTS),
      );
      const nextLocalState: StoredPinState = {
        record: requireMasterOnRestart ? null : record,
        encryptedSessionRecord,
        requireMasterOnRestart,
        failedAttempts: 0,
        maxAttempts,
        pinLength: request.pin.length,
      };
      await chrome.storage.local.set({ [LOCAL_KEYS.PIN_LOCAL]: nextLocalState });
      if (requireMasterOnRestart) {
        await chrome.storage.session.set({ [SESSION_KEYS.PIN_SESSION]: record });
      } else {
        await chrome.storage.session.remove(SESSION_KEYS.PIN_SESSION);
      }
      return { ok: true, data: { pinEnabled: true } };
    }

    case "DISABLE_PIN": {
      await getUnlockedKey();
      await clearAllPinData();
      return { ok: true, data: { pinEnabled: false } };
    }

    case "LOCK": {
      await setSessionSecrets(null);
      await clearSafeSession();
      await clearLockSessionData();
      await chrome.alarms.clear(ALARMS.AUTO_LOCK);
      await refreshActiveTabBadge();
      notifyVaultLocked();
      return { ok: true, data: { locked: true } };
    }

    case "LOGOUT": {
      const [account, secrets, refreshToken] = await Promise.all([
        getAccount(),
        getSessionSecrets(),
        getRefreshToken(),
      ]);
      if (account && secrets?.accessToken) {
        await apiLogout(
          account.serverUrl,
          secrets.accessToken,
          refreshToken ?? "",
          request.allDevices ?? false,
        ).catch(() => undefined);
      }
      await Promise.all([
        setSessionSecrets(null),
        setRefreshToken(null),
        clearSafeAllLocal(),
        setAccount(null),
        setVaultCache(null),
        clearAllPinData(),
        chrome.storage.session.remove(SESSION_KEYS.PENDING_SAVE),
        chrome.storage.session.remove(SESSION_KEYS.BASIC_AUTH_ATTEMPTS),
        chrome.alarms.clearAll(),
      ]);
      await refreshActiveTabBadge();
      return { ok: true, data: { loggedOut: true } };
    }

    case "GET_VAULT": {
      const { key, account } = await getUnlockedKey(!request.passive);
      let cache = await getVaultCache();
      if (request.forceSync || !cache) {
        try {
          cache = await syncEncryptedVaultFromServer(Boolean(request.forceSync));
        } catch (err) {
          if (!cache) throw err;
        }
      }
      const updatedAccount = (await getAccount()) ?? account;
      const decrypted = await decryptVaultCache(cache, key, updatedAccount.lastSyncAt);
      return { ok: true, data: decrypted };
    }


    case "WATCHTOWER_SCAN": {
      // Manual Watchtower scan. Privacy: the panel sends only 5-char SHA-1
      // prefixes (HIBP k-anonymity via the user's own server proxy) and saved
      // hosts for local matching. Passwords, full hashes, suffixes and URLs
      // never leave the extension; phishing/index matching happens here.
      const prefixes = [...new Set(request.prefixes.map((p) => p.toUpperCase()))]
        .filter((p) => /^[0-9A-F]{5}$/.test(p)).slice(0, 2000);
      const hosts = [...new Set(request.hosts.map((h) => h.trim().toLowerCase()))]
        .filter((h) => /^[a-z0-9.-]+$/.test(h) && h.includes(".")).slice(0, 2000);
      const data: WatchtowerScanResponse = {
        ranges: {}, phishingHosts: [], twoFaHosts: [], passkeyHosts: [],
        hibpOk: false, phishingOk: false, indexOk: false,
      };
      await withValidAccessToken(async (serverUrl, accessToken) => {
        const jobs: Promise<void>[] = [];
        jobs.push((async () => {
          try {
            for (let i = 0; i < prefixes.length; i += 8) {
              const batch = prefixes.slice(i, i + 8);
              const texts = await Promise.all(batch.map((p) =>
                apiWatchtowerPwnedRange(serverUrl, accessToken, p)));
              batch.forEach((p, j) => { data.ranges[p] = texts[j] ?? ""; });
            }
            data.hibpOk = true;
          } catch { data.hibpOk = false; }
        })());
        jobs.push((async () => {
          try {
            const text = await apiWatchtowerPhishingDomains(serverUrl, accessToken);
            const listed = new Set(text.split(/\r?\n/).map((d) => d.trim().toLowerCase()).filter(Boolean));
            data.phishingHosts = hosts.filter((host) => {
              let candidate = host.startsWith("www.") ? host.slice(4) : host;
              while (candidate.includes(".")) {
                if (listed.has(candidate)) return true;
                candidate = candidate.slice(candidate.indexOf(".") + 1);
                if (!candidate.includes(".")) break;
              }
              return false;
            });
            data.phishingOk = true;
          } catch { data.phishingOk = false; }
        })());
        jobs.push((async () => {
          try {
            const index = await apiSecurityIndex(serverUrl, accessToken);
            const known = (table: Record<string, unknown> | undefined) => {
              const out = new Set<string>();
              if (!table) return [];
              for (const host of hosts) {
                let candidate = host;
                while (candidate.includes(".")) {
                  if (table[candidate]) { out.add(candidate); break; }
                  candidate = candidate.slice(candidate.indexOf(".") + 1);
                }
              }
              return [...out];
            };
            data.twoFaHosts = known(index.twoFa);
            data.passkeyHosts = known(index.passkeys);
            data.indexOk = true;
          } catch { data.indexOk = false; }
        })());
        await Promise.all(jobs);
      });
      return { ok: true, data };
    }

    case "SAVE_CIPHER": {
      const { key } = await getUnlockedKey();
      const encrypted = await encryptCipher(request.cipher, key);
      const saved = request.cipher.id
        ? await withValidAccessToken((url, token) =>
            apiUpdateCipher(url, token, request.cipher.id!, encrypted),
          )
        : await withValidAccessToken((url, token) => apiCreateCipher(url, token, encrypted));

      await syncEncryptedVaultFromServer(true);
      await refreshActiveTabBadge();
      return { ok: true, data: await decryptCipher(saved, key) };
    }

    case "DELETE_CIPHER": {
      await getUnlockedKey();
      if (request.permanent) {
        await withValidAccessToken((url, token) => apiHardDeleteCipher(url, token, request.id));
      } else {
        await withValidAccessToken((url, token) => apiSoftDeleteCipher(url, token, request.id));
      }
      await syncEncryptedVaultFromServer(true);
      await refreshActiveTabBadge();
      return { ok: true, data: { id: request.id } };
    }

    case "RESTORE_CIPHER": {
      await getUnlockedKey();
      await withValidAccessToken((url, token) => apiRestoreCipher(url, token, request.id));
      await syncEncryptedVaultFromServer(true);
      await refreshActiveTabBadge();
      return { ok: true, data: { id: request.id } };
    }

    case "SAVE_FOLDER": {
      const { key } = await getUnlockedKey();
      const encName = await encryptString(request.folder.name, key);
      const saved = request.folder.id
        ? await withValidAccessToken((url, token) =>
            apiUpdateFolder(url, token, request.folder.id!, encName),
          )
        : await withValidAccessToken((url, token) => apiCreateFolder(url, token, encName));

      await syncEncryptedVaultFromServer(true);
      return { ok: true, data: await decryptFolder(saved, key) };
    }

    case "DELETE_FOLDER": {
      await getUnlockedKey();
      await withValidAccessToken((url, token) => apiDeleteFolder(url, token, request.id));
      await syncEncryptedVaultFromServer(true);
      return { ok: true, data: { id: request.id } };
    }

    case "IMPORT_BITWARDEN_JSON": {
      const { key } = await getUnlockedKey();
      // M-EX-6: caps enforced in the background as well as the UI — a raw
      // string here is already decompressed text, so this is the post-
      // decompression size limit (50 MB) plus a hard item-count cap.
      if (request.rawJson.length > IMPORT_MAX_DECOMPRESSED_BYTES) {
        return { ok: false, error: "Tệp nhập vượt quá 50 MB sau khi giải nén." };
      }
      const prepared = await prepareUniversalVaultImport(request.rawJson, key);
      if (prepared.payload.ciphers.length > IMPORT_MAX_ITEMS) {
        return { ok: false, error: "Tệp nhập vượt quá 10.000 mục." };
      }
      const { folders: encFolders, ciphers: encCiphers, folderRelationships } = prepared.payload;

      // 1. Create folders first so large imports can be safely chunked within Cloudflare Workers CPU budget
      const createdFolderIds: string[] = [];
      for (const folder of encFolders) {
        const created = await withValidAccessToken((url, token) =>
          apiCreateFolder(url, token, folder.name),
        );
        createdFolderIds.push(created.id ?? "");
      }

      const relMap = new Map<number, string>();
      for (const rel of folderRelationships) {
        const fid = createdFolderIds[rel.value];
        if (fid) relMap.set(rel.key, fid);
      }

      const ciphersWithFolders: CipherPayload[] = encCiphers.map((cipher, idx) => ({
        ...cipher,
        folderId: relMap.get(idx) ?? null,
      }));

      // 2. Upload ciphers in chunks of 40 per Worker request (fast & safe under 10ms Workers Free CPU)
      const CHUNK_SIZE = 40;
      let importedCiphers = 0;
      for (let i = 0; i < ciphersWithFolders.length; i += CHUNK_SIZE) {
        const chunk = ciphersWithFolders.slice(i, i + CHUNK_SIZE);
        const res = await withValidAccessToken((url, token) =>
          apiImportVault(url, token, {
            folders: [],
            ciphers: chunk,
            folderRelationships: [],
          }),
        );
        importedCiphers += res.importedCiphers;
      }

      await syncEncryptedVaultFromServer(true);
      await refreshActiveTabBadge();
      return {
        ok: true,
        data: {
          format: prepared.format,
          importedFolders: encFolders.length,
          importedCiphers,
          skippedCount: prepared.skippedCount,
        },
      };
    }

    case "EXPORT_ENCRYPTED_BACKUP": {
      const { account } = await getUnlockedKey();
      const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
      const backup = {
        format: "openvault-encrypted-export",
        version: 1,
        exportedAt: new Date().toISOString(),
        email: account.email,
        kdf: account.kdfConfig,
        protectedKey: account.protectedKey,
        folders: cache.folders,
        ciphers: cache.ciphers,
      };
      return { ok: true, data: JSON.stringify(backup, null, 2) };
    }

    case "EXPORT_CLIENT_ENCRYPTED_BACKUP": {
      // Unified OVBK:v1 client-side backup: seals the vault payload into the
      // canonical binary envelope ("OVBK" || 0x01 || 0x01 || IV || GCM ct+tag,
      // key derived via HKDF-Expand from UserKey, AAD bound to userId).
      const { account, key } = await getUnlockedKey();
      const userId =
        account.userId ??
        (await (async () => {
          await syncEncryptedVaultFromServer(true);
          const synced = await getAccount();
          if (!synced?.userId) {
            throw new Error("Không xác định được userId tài khoản.");
          }
          return synced.userId;
        })());
      const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
      const sealed = await sealUnifiedBinaryBackup(
        account,
        cache.folders,
        cache.ciphers,
        key,
        userId,
      );
      const dateStr = new Date().toISOString().slice(0, 10);
      return {
        ok: true,
        data: {
          envelopeB64: sealed.envelopeB64,
          fingerprintHex: sealed.fingerprintHex,
          cipherCount: sealed.cipherCount,
          filename: `openvault-backup-${dateStr}.ovbk`,
        },
      };
    }

    case "UPLOAD_CLIENT_ENCRYPTED_BACKUP": {
      const { account, key } = await getUnlockedKey();
      const userId =
        account.userId ??
        (await (async () => {
          await syncEncryptedVaultFromServer(true);
          const synced = await getAccount();
          if (!synced?.userId) {
            throw new Error("Không xác định được userId tài khoản.");
          }
          return synced.userId;
        })());
      const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
      const sealed = await sealUnifiedBinaryBackup(
        account,
        cache.folders,
        cache.ciphers,
        key,
        userId,
      );
      const uploaded = await withValidAccessToken((url, token) =>
        apiUploadClientEncryptedBackup(url, token, sealed.envelope, sealed.fingerprintHex),
      );
      return {
        ok: true,
        data: {
          ...uploaded,
          cipherCount: sealed.cipherCount,
        },
      };
    }

    case "DOWNLOAD_R2_BACKUP": {
      const { account } = await getUnlockedKey();
      if (!request.masterPassword) {
        return { ok: false, error: "Cần nhập Master Password để tải bản sao lưu R2." };
      }
      const masterKey = await deriveMasterKey(
        request.masterPassword,
        account.email,
        account.kdfConfig,
        resolveKdfSalt(undefined, account.kdfSaltB64),
      );
      let mpHash: string;
      try {
        mpHash = await deriveMasterPasswordHash(masterKey, request.masterPassword, 1);
      } finally {
        masterKey.fill(0);
      }
      const blob = await withValidAccessToken((url, token) =>
        apiDownloadR2Backup(url, token, request.key, mpHash),
      );
      const filename = request.key.split("/").pop() || "openvault-r2-backup.ovbk";
      const contentType = filename.endsWith(".ovbk")
        ? "application/octet-stream"
        : "application/json";
      return {
        ok: true,
        data: {
          dataB64: bytesToBase64(blob),
          filename,
          contentType,
        },
      };
    }

    case "RESTORE_CLIENT_ENCRYPTED_BACKUP": {
      const { account, key } = await getUnlockedKey();
      const userId =
        account.userId ??
        (await (async () => {
          await syncEncryptedVaultFromServer(true);
          const synced = await getAccount();
          if (!synced?.userId) {
            throw new Error("Không xác định được userId tài khoản.");
          }
          return synced.userId;
        })());
      const { folders, ciphers } = await unsealUnifiedBackupForRestore(
        request,
        key,
        account.email,
        userId,
      );
      // Re-import as NEW items: strip ids (the server assigns fresh ones)
      // and remap folder ids to the folders created below.
      const folderIdMap = new Map<string, string>();
      for (const folder of folders) {
        if (typeof folder.name !== "string") continue;
        const created = await withValidAccessToken((url, token) =>
          apiCreateFolder(url, token, folder.name),
        );
        if (folder.id && created.id) folderIdMap.set(folder.id, created.id);
      }
      const ciphersToUpload: CipherPayload[] = ciphers.map((cipher) => {
        const { id: _droppedId, ...rest } = cipher;
        return {
          ...rest,
          folderId: cipher.folderId ? (folderIdMap.get(cipher.folderId) ?? null) : null,
        };
      });
      let importedCiphers = 0;
      const CHUNK_SIZE = 40;
      for (let i = 0; i < ciphersToUpload.length; i += CHUNK_SIZE) {
        const res = await withValidAccessToken((url, token) =>
          apiImportVault(url, token, {
            folders: [],
            ciphers: ciphersToUpload.slice(i, i + CHUNK_SIZE),
            folderRelationships: [],
          }),
        );
        importedCiphers += res.importedCiphers;
      }
      await syncEncryptedVaultFromServer(true);
      await refreshActiveTabBadge();
      return {
        ok: true,
        data: { importedFolders: folderIdMap.size, importedCiphers },
      };
    }

    case "TRIGGER_R2_BACKUP": {
      await getUnlockedKey();
      const result = await withValidAccessToken((url, token) => apiTriggerR2Backup(url, token));
      return { ok: true, data: result };
    }

    case "LIST_R2_BACKUPS": {
      await getUnlockedKey();
      const result = await withValidAccessToken((url, token) => apiListR2Backups(url, token));
      return { ok: true, data: result.backups };
    }

    case "DELETE_R2_BACKUP": {
      await getUnlockedKey();
      const result = await withValidAccessToken((url, token) =>
        apiDeleteR2Backup(url, token, request.key),
      );
      return { ok: true, data: result };
    }

    case "LIST_DEVICES": {
      await getUnlockedKey();
      const [result, stored] = await Promise.all([
        withValidAccessToken((url, token) => apiListDevices(url, token)),
        chrome.storage.local.get(LOCAL_KEYS.DEVICE_ID),
      ]);
      const ownDeviceId = stored[LOCAL_KEYS.DEVICE_ID] as string | undefined;
      const devices = (result.data ?? []).map((device) => ({
        ...device,
        isCurrent: Boolean(ownDeviceId && device.deviceId === ownDeviceId),
      }));
      return { ok: true, data: devices };
    }

    case "REVOKE_DEVICE": {
      await getUnlockedKey();
      const result = await withValidAccessToken((url, token) =>
        apiRevokeDevice(url, token, request.sessionId),
      );
      return { ok: true, data: result };
    }

    case "CLEAR_CACHE": {
      // Only the local encrypted vault cache. Account, PIN, settings and
      // every server copy stay untouched; the next vault load re-syncs.
      await chrome.storage.local.remove(LOCAL_KEYS.VAULT_CACHE);
      return { ok: true, data: { cleared: true } };
    }

    case "UPDATE_SETTINGS": {
      const current = await getSettings();
      const languageExplicit = Object.prototype.hasOwnProperty.call(request.settings, "language")
        ? request.settings.language !== null
        : current.languageExplicit;
      const next = {
        ...current,
        ...request.settings,
        language: resolveAppLanguage(
          Object.prototype.hasOwnProperty.call(request.settings, "language")
            ? request.settings.language
            : current.language,
          languageExplicit,
          getBrowserLanguage(),
        ),
        languageExplicit,
      };
      await chrome.storage.local.set({ [LOCAL_KEYS.SETTINGS]: next });
      await scheduleAutoLock();

      if (typeof request.settings.defaultBrowserPasswordManager === "boolean") {
        await reconcileBrowserPasswordManagerPreference(next.defaultBrowserPasswordManager);
      }
      if (typeof request.settings.pinMaxAttempts === "number") {
        const { localState } = await getPinState();
        if (localState) {
          await chrome.storage.local.set({
            [LOCAL_KEYS.PIN_LOCAL]: {
              ...localState,
              maxAttempts: Math.min(10, Math.max(3, request.settings.pinMaxAttempts)),
            },
          });
        }
      }
      return { ok: true, data: next };
    }

    case "SET_ACCOUNT_AVATAR": {
      const current = await getSettings();
      const cleaned = request.avatarBase64?.trim() ? request.avatarBase64.trim() : null;
      // L-EX-1: refuse SVG/HTML data: URLs — only raster image data is allowed.
      if (cleaned && cleaned.startsWith("data:") && !isAllowedImageDataUrl(cleaned)) {
        return { ok: false, error: "Định dạng ảnh đại diện không được hỗ trợ." };
      }
      const next = { ...current, accountAvatarBase64: cleaned };
      await chrome.storage.local.set({ [LOCAL_KEYS.SETTINGS]: next });

      const [account, secrets] = await Promise.all([getAccount(), getSessionSecrets()]);
      if (account && secrets) {
        const key = splitSymmetricKey(base64ToBytes(secrets.userKeyB64));
        const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
        const allDecrypted = await decryptVaultCache(cache, key, account.lastSyncAt, true);
        const existingProfile = allDecrypted.ciphers.find(
          (c) => !c.deletedDate && isInternalProfileCipher(c) && c.id,
        );
        const profilePayload: CipherPayload = {
          ...(existingProfile ?? {
            type: CipherType.SecureNote,
            secureNote: { type: 0 },
            favorite: false,
          }),
          name: PROFILE_SYNC_CIPHER_NAME,
          type: CipherType.SecureNote,
          secureNote: { type: 0 },
          fields: [
            ...(existingProfile?.fields?.filter((f) => f.name !== ACCOUNT_AVATAR_FIELD_NAME) ?? []),
            {
              name: ACCOUNT_AVATAR_FIELD_NAME,
              value: cleaned ?? "",
              type: FieldType.Hidden,
            },
          ],
        };
        const encrypted = await encryptCipher(profilePayload, key);
        if (existingProfile?.id) {
          await withValidAccessToken((url, token) =>
            apiUpdateCipher(url, token, existingProfile.id!, encrypted),
          );
        } else {
          await withValidAccessToken((url, token) => apiCreateCipher(url, token, encrypted));
        }
        await syncEncryptedVaultFromServer(true);
      }

      return { ok: true, data: next };
    }

    case "GET_MATCHES_FOR_URL": {
      const [account, secrets, settings, cache] = await Promise.all([
        getAccount(),
        getSessionSecrets(),
        getSettings(),
        getVaultCache(),
      ]);
      if (!settings.showInlineAutofill) {
        return { ok: true, data: { unlocked: Boolean(secrets), disabled: true, matches: [] } };
      }
      if (!account || !secrets || !cache) {
        return { ok: true, data: { unlocked: false, disabled: false, matches: [] } };
      }
      // H-EX-2: ignore request.url — the URL comes from the sender (Chrome-
      // attested tab/frame), so a malicious iframe cannot claim another
      // site's URL to harvest its credentials.
      const pageUrl = await resolveSenderPageUrl(sender, chrome.webNavigation);
      if (!pageUrl) {
        return { ok: true, data: { unlocked: true, disabled: false, matches: [] } };
      }
      const key = splitSymmetricKey(base64ToBytes(secrets.userKeyB64));
      const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
      const matches = findMatchingLogins(decrypted.ciphers, pageUrl, settings.allowSubdomainAutofill);
      return { ok: true, data: { unlocked: true, disabled: false, matches } };
    }

    case "GET_AUTOFILL_CONTEXT": {
      const [account, secrets, settings, cache, pinInfo] = await Promise.all([
        getAccount(),
        getSessionSecrets(),
        getSettings(),
        getVaultCache(),
        getPinState(),
      ]);

      const kind = request.fieldKind;
      const featureEnabled =
        kind === "login"
          ? settings.showInlineAutofill
          : kind === "new-password"
            ? settings.autosuggestPassword || settings.showInlineAutofill
            : kind === "totp"
              ? settings.autofillTotp
              : kind === "card"
                ? settings.autofillCard
                : settings.autofillIdentity;

      const pinLocal = pinInfo.localState;
      const pinAvailableNow = Boolean(
        account &&
          pinLocal &&
          (pinLocal.requireMasterOnRestart ? pinInfo.sessionRecord : pinLocal.record),
      );
      const pinMaxAttempts = pinLocal?.maxAttempts ?? settings.pinMaxAttempts;
      const pinRemainingAttempts = pinLocal
        ? Math.max(0, pinMaxAttempts - pinLocal.failedAttempts)
        : settings.pinMaxAttempts;

      const baseEmpty: AutofillContextResponse = {
        hasAccount: Boolean(account),
        email: account?.email ?? null,
        unlocked: Boolean(account && secrets && cache),
        disabled: !featureEnabled,
        pinAvailableNow,
        pinLength: pinLocal?.pinLength ?? 6,
        pinRemainingAttempts,
        pinMaxAttempts,
        fieldKind: kind,
        matches: [],
        totpMatches: [],
        cards: [],
        identities: [],
        suggestedPassword: null,
        autoCopyGeneratedPassword: settings.autoCopyGeneratedPassword,
        autoCopyTotp: settings.autoCopyTotp,
        language: resolveAppLanguage(settings.language, settings.languageExplicit, getBrowserLanguage()),
      };

      if (!featureEnabled) {
        return { ok: true, data: baseEmpty };
      }

      if (kind === "new-password" && settings.autosuggestPassword) {
        baseEmpty.suggestedPassword = generatePassword({
          length: 20,
          lowercase: true,
          uppercase: true,
          digits: true,
          symbols: true,
        });
      }

      if (!account || !secrets || !cache) {
        return { ok: true, data: baseEmpty };
      }

      // H-EX-2: the page URL is derived from the sender, never from
      // request.url. If it cannot be determined, nothing matches.
      const pageUrl = await resolveSenderPageUrl(sender, chrome.webNavigation);
      if (!pageUrl) {
        return { ok: true, data: baseEmpty };
      }

      const key = splitSymmetricKey(base64ToBytes(secrets.userKeyB64));
      const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);

      if (kind === "login") {
        baseEmpty.matches = findMatchingLogins(decrypted.ciphers, pageUrl, settings.allowSubdomainAutofill);
      } else if (kind === "new-password") {
        baseEmpty.matches = settings.showInlineAutofill
          ? findMatchingLogins(decrypted.ciphers, pageUrl, settings.allowSubdomainAutofill)
          : [];
      } else if (kind === "totp") {
        baseEmpty.totpMatches = await buildTotpCandidates(decrypted.ciphers, pageUrl);
      } else if (kind === "card") {
        // H-EX-4: list candidates carry metadata only (no number/CVV).
        baseEmpty.cards = buildCardCandidates(decrypted.ciphers);
      } else if (kind === "identity") {
        // H-EX-4: list candidates carry name only; full details on selection.
        baseEmpty.identities = buildIdentityCandidates(decrypted.ciphers);
      }

      return { ok: true, data: baseEmpty };
    }

    case "UNLOCK":
    case "UNLOCK_WITH_PIN": {
      if (!isTrustedUnlockSender(sender)) {
        return {
          ok: false,
          error: "Unlock is only available from OpenVault itself.",
        };
      }
      // Fall through to the real handlers below by re-dispatching with a
      // marker the guard accepts. (Handled inline to avoid recursion.)
      if (request.type === "UNLOCK") {
        return handleUnlockMaster(request.masterPassword);
      }
      return handleUnlockPin(request.pin);
    }

    case "INLINE_UNLOCK_BEGIN": {
      // Only our content script in a real http(s) frame may start a
      // challenge. The origin/hostname come from Chrome-attested sender
      // data, never from the request.
      const tabId = sender.tab?.id;
      if (typeof tabId !== "number" || !sender.url) {
        return { ok: false, error: "Cannot start inline unlock here." };
      }
      let senderOrigin = "";
      try {
        const parsed = new URL(sender.url);
        if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
          return { ok: false, error: "Cannot start inline unlock here." };
        }
        senderOrigin = parsed.origin;
      } catch {
        return { ok: false, error: "Cannot start inline unlock here." };
      }
      const pageUrl = await resolveSenderPageUrl(sender, chrome.webNavigation);
      if (!pageUrl) {
        return { ok: false, error: "Cannot start inline unlock here." };
      }
      let origin = "";
      let hostname = "";
      try {
        const parsed = new URL(pageUrl);
        if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
          return { ok: false, error: "Cannot start inline unlock here." };
        }
        origin = parsed.origin;
        hostname = parsed.hostname;
      } catch {
        return { ok: false, error: "Cannot start inline unlock here." };
      }
      if (origin !== senderOrigin) {
        return { ok: false, error: "Cannot start inline unlock here." };
      }
      const account = await getAccount();
      if (!account) {
        return { ok: false, error: "Not signed in to OpenVault." };
      }
      const frameId = sender.frameId ?? 0;
      const challenges = await pruneInlineUnlockChallenges(
        await getInlineUnlockChallenges(),
      );
      // One live challenge per tab+frame: reopening replaces the old one.
      for (const [oldNonce, old] of Object.entries(challenges)) {
        if (old.tabId === tabId && old.frameId === frameId) {
          delete challenges[oldNonce];
        }
      }
      const nonce = bytesToBase64Url(
        crypto.getRandomValues(new Uint8Array(32)),
      );
      const challenge: InlineUnlockChallenge = {
        tabId,
        frameId,
        origin,
        hostname,
        expiresAtMs: Date.now() + INLINE_UNLOCK_TTL_MS,
      };
      challenges[nonce] = challenge;
      await setInlineUnlockChallenges(challenges);
      const context = await buildInlineUnlockContext(challenge);
      return { ok: true, data: { nonce, context } };
    }

    case "INLINE_UNLOCK_CONTEXT": {
      const challenge = await resolveInlineUnlockChallenge(
        request.nonce,
        sender,
      );
      if (!challenge) {
        return {
          ok: false,
          error: "This unlock session expired. Reopen OpenVault at the field.",
        };
      }
      return { ok: true, data: await buildInlineUnlockContext(challenge) };
    }

    case "INLINE_UNLOCK_PIN":
    case "INLINE_UNLOCK_MASTER": {
      const challenge = await resolveInlineUnlockChallenge(
        request.nonce,
        sender,
      );
      if (!challenge) {
        return {
          ok: false,
          error: "This unlock session expired. Reopen OpenVault at the field.",
        };
      }
      const result =
        request.type === "INLINE_UNLOCK_PIN"
          ? await handleUnlockPin(request.pin)
          : await handleUnlockMaster(request.masterPassword);
      if (result.ok) {
        await deleteInlineUnlockChallenge(request.nonce);
        return {
          ok: true,
          data: await buildInlineUnlockContext(challenge),
        };
      }
      const context = await buildInlineUnlockContext(challenge);
      if (!context.pinAvailableNow && request.type === "INLINE_UNLOCK_PIN") {
        await deleteInlineUnlockChallenge(request.nonce);
      }
      return { ok: false, error: result.error, data: context };
    }

    case "INLINE_UNLOCK_CANCEL": {
      const challenge = await resolveInlineUnlockChallenge(
        request.nonce,
        sender,
      );
      if (challenge) await deleteInlineUnlockChallenge(request.nonce);
      return { ok: true, data: { cancelled: Boolean(challenge) } };
    }

    case "OPEN_POPUP": {
      // H-EX-1: content scripts cannot call chrome.action.openPopup()
      // themselves — the background does it on their behalf after a user
      // click. Chrome requires a user gesture; when there is none (or no
      // popup is configured) this rejects and the content script falls back
      // to telling the user to click the toolbar icon.
      try {
        await chrome.action.openPopup();
        return { ok: true, data: { opened: true } };
      } catch {
        return { ok: false, error: "Không thể mở popup tự động." };
      }
    }

    case "GET_CARD_FULL": {
      // H-EX-4: full card details only after explicit per-item selection,
      // and only to a real http(s) frame (never to a chrome:// or about page).
      const pageUrl = await resolveSenderPageUrl(sender, chrome.webNavigation);
      if (!pageUrl || (!pageUrl.startsWith("http://") && !pageUrl.startsWith("https://"))) {
        return { ok: false, error: "Không thể xác định trang yêu cầu." };
      }
      const { key, account } = await getUnlockedKey();
      const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
      const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
      const target = decrypted.ciphers.find((c) => c.id === request.id);
      const card = target ? buildFullCardCandidate(target) : null;
      if (!card) return { ok: false, error: "Không tìm thấy thẻ." };
      return { ok: true, data: card };
    }

    case "GET_IDENTITY_FULL": {
      const pageUrl = await resolveSenderPageUrl(sender, chrome.webNavigation);
      if (!pageUrl || (!pageUrl.startsWith("http://") && !pageUrl.startsWith("https://"))) {
        return { ok: false, error: "Không thể xác định trang yêu cầu." };
      }
      const { key, account } = await getUnlockedKey();
      const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
      const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
      const target = decrypted.ciphers.find((c) => c.id === request.id);
      const identity = target ? buildFullIdentityCandidate(target) : null;
      if (!identity) return { ok: false, error: "Không tìm thấy danh tính." };
      return { ok: true, data: identity };
    }

    case "BASIC_AUTH_CONFIRM_HOST": {
      const host = request.host.trim().toLowerCase();
      if (!host) return { ok: false, error: "Host không hợp lệ." };
      const hosts = await getConfirmedBasicAuthHosts();
      if (!hosts.includes(host)) {
        await setConfirmedBasicAuthHosts([...hosts, host]);
      }
      return { ok: true, data: { confirmed: true } };
    }

    case "GET_BASIC_AUTH_HOSTS": {
      return { ok: true, data: await getConfirmedBasicAuthHosts() };
    }

    case "REVOKE_BASIC_AUTH_HOST": {
      const host = request.host.trim().toLowerCase();
      const hosts = await getConfirmedBasicAuthHosts();
      await setConfirmedBasicAuthHosts(hosts.filter((h) => h !== host));
      return { ok: true, data: { revoked: true } };
    }

    case "GENERATE_INLINE_PASSWORD": {
      // L-EX-8: generating/copying a password from the page is only available
      // once an account exists — it must not work on a fresh install with no
      // account, where the vault was never set up.
      if (!(await getAccount())) {
        return { ok: false, error: "Chưa có tài khoản OpenVault." };
      }
      const password = generatePassword({
        length: 20,
        lowercase: true,
        uppercase: true,
        digits: true,
        symbols: true,
      });
      return { ok: true, data: { password } };
    }

    case "NOTIFY_LOGIN_FILLED": {
      const [account, secrets, cache] = await Promise.all([
        getAccount(),
        getSessionSecrets(),
        getVaultCache(),
      ]);
      if (!account || !secrets || !cache) {
        return { ok: true, data: { copiedTotp: null } };
      }
      await scheduleAutoLock();
      const key = splitSymmetricKey(base64ToBytes(secrets.userKeyB64));
      const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
      const target = decrypted.ciphers.find((c) => c.id === request.cipherId && !c.deletedDate);
      const copiedTotp = await autoCopyTotpForCipher(target?.login?.totp);
      return { ok: true, data: { copiedTotp } };
    }

    case "SCHEDULE_CLIPBOARD_CLEAR": {
      // L-EX-8: same account gate as GENERATE_INLINE_PASSWORD.
      if (!(await getAccount())) {
        return { ok: false, error: "Chưa có tài khoản OpenVault." };
      }
      if (typeof request.copyText === "string") {
        await writeClipboardViaOffscreen(request.copyText);
      } else if (typeof request.expectedText === "string") {
        await chrome.storage.session.set({
          [SESSION_KEYS.CLIPBOARD_EXPECTED]: request.expectedText,
        });
      }
      await scheduleClipboardClear();
      return { ok: true, data: { scheduled: true } };
    }

    case "AUTOFILL_IN_TAB": {
      const filled = await autofillCandidateInTab(request.tabId, request.cipherId);
      return { ok: true, data: { filled } };
    }

    case "CAPTURE_LOGIN_SUBMIT": {
      const [account, secrets, settings, cache] = await Promise.all([
        getAccount(),
        getSessionSecrets(),
        getSettings(),
        getVaultCache(),
      ]);
      if (!settings.promptSaveCredentials || !account || !secrets || !cache) {
        return { ok: true, data: { prompt: false } };
      }

      // H-EX-2: attribute the captured credentials to the tab's real URL
      // (Chrome-attested), never to the URL the content script claims, so a
      // malicious iframe cannot plant a save prompt for another site.
      const senderUrl = await resolveSenderPageUrl(sender, chrome.webNavigation);
      if (!senderUrl) {
        return { ok: true, data: { prompt: false } };
      }
      let senderOrigin = request.payload.origin;
      try {
        senderOrigin = new URL(senderUrl).origin;
      } catch {
        // Keep the claimed origin if the sender URL cannot be parsed
      }
      const payload = { ...request.payload, url: senderUrl, origin: senderOrigin };

      // Check if an existing Login matches this domain + username/email/filled cipher
      const key = splitSymmetricKey(base64ToBytes(secrets.userKeyB64));
      const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
      const existingMatches = findMatchingLogins(decrypted.ciphers, payload.url, (await getSettings()).allowSubdomainAutofill);
      const alreadySaved = existingMatches.some(
        (m) =>
          m.username.trim().toLowerCase() === payload.username.trim().toLowerCase() &&
          m.password === payload.password,
      );
      if (alreadySaved) {
        return { ok: true, data: { prompt: false } };
      }

      const matchedCipher = findMatchingLoginCipher(
        decrypted.ciphers,
        payload.url,
        payload.username,
        payload.preferredCipherId,
        (await getSettings()).allowSubdomainAutofill,
      );
      if (matchedCipher?.login?.password === payload.password) {
        return { ok: true, data: { prompt: false } };
      }

      const pending: PendingSaveCredential = {
        ...payload,
        username: payload.username || matchedCipher?.login?.username || "",
        existingCipherId: matchedCipher?.id ?? null,
        existingCipherName: matchedCipher?.name ?? null,
        detectedAt: Date.now(),
      };
      await chrome.storage.session.set({ [SESSION_KEYS.PENDING_SAVE]: pending });

      if (sender.tab?.id) {
        await chrome.tabs
          .sendMessage(
            sender.tab.id,
            {
              type: "OV_SHOW_SAVE_BANNER",
              pending,
            },
            // H-EX-2: deliver only to the frame that submitted the form.
            { frameId: sender.frameId ?? 0 },
          )
          .catch(() => undefined);
      }
      return { ok: true, data: { prompt: true } };
    }

    case "DISMISS_PENDING_SAVE": {
      await chrome.storage.session.remove(SESSION_KEYS.PENDING_SAVE);
      return { ok: true, data: { dismissed: true } };
    }

    case "SAVE_PENDING_CREDENTIAL": {
      const { key, account } = await getUnlockedKey();
      const pending = await getPendingSave();
      if (!pending) return { ok: false, error: "Không có tài khoản chờ lưu." };

      const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
      const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
      const matchedCipher = findMatchingLoginCipher(
        decrypted.ciphers,
        pending.url,
        pending.username,
        pending.existingCipherId ?? null,
        (await getSettings()).allowSubdomainAutofill,
      );

      if (matchedCipher?.id && matchedCipher.login) {
        const existingUris = matchedCipher.login.uris ?? [];
        const hasOriginUri = existingUris.some(
          (u) => (u.uri ?? "").trim().toLowerCase() === pending.origin.trim().toLowerCase(),
        );
        const updatedCipher: CipherPayload = {
          ...matchedCipher,
          login: {
            ...matchedCipher.login,
            username: matchedCipher.login.username?.trim()
              ? matchedCipher.login.username
              : pending.username || null,
            password: pending.password,
            passwordRevisionDate: new Date().toISOString(),
            uris: hasOriginUri ? existingUris : [...existingUris, { uri: pending.origin, match: null }],
          },
        };
        const encrypted = await encryptCipher(updatedCipher, key);
        await withValidAccessToken((url, token) =>
          apiUpdateCipher(url, token, matchedCipher.id!, encrypted),
        );
      } else {
        const cipher: CipherPayload = {
          type: CipherType.Login,
          name: pending.title || new URL(pending.url).hostname.replace(/^www\./, ""),
          favorite: false,
          login: {
            uris: [{ uri: pending.origin, match: null }],
            username: pending.username,
            password: pending.password,
            totp: null,
          },
        };
        const encrypted = await encryptCipher(cipher, key);
        await withValidAccessToken((url, token) => apiCreateCipher(url, token, encrypted));
      }

      await chrome.storage.session.remove(SESSION_KEYS.PENDING_SAVE);
      await syncEncryptedVaultFromServer(true);
      await refreshActiveTabBadge();
      return { ok: true, data: { saved: true, updated: Boolean(matchedCipher?.id) } };
    }

    case "PASSKEY_PREPARE_CREATE": {
      const [account, secrets, settings, cache, pinInfo] = await Promise.all([
        getAccount(),
        getSessionSecrets(),
        getSettings(),
        getVaultCache(),
        getPinState(),
      ]);

      const validOrigin = verifySenderPasskeyOrigin(request.rpId, request.origin, sender);
      const pinLocal = pinInfo.localState;
      const pinAvailableNow = Boolean(
        account &&
          pinLocal &&
          (pinLocal.requireMasterOnRestart ? pinInfo.sessionRecord : pinLocal.record) &&
          pinLocal.failedAttempts < pinLocal.maxAttempts,
      );

      let alreadyExcluded = false;
      let existingCiphers: PasskeyPrepareCreateResponse["existingCiphers"] = [];
      let recommendedCipherId: string | null = null;
      if (validOrigin && settings.passkeySaveEnabled && account && secrets && cache) {
        const key = splitSymmetricKey(base64ToBytes(secrets.userKeyB64));
        const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
        if (request.excludeCredentialIds.length > 0) {
          const excludedMatches = findMatchingPasskeys(
            decrypted.ciphers,
            request.rpId,
            request.excludeCredentialIds,
          );
          alreadyExcluded = excludedMatches.length > 0;
        }
        const targetResult = findPasskeyTargetLoginCiphers(
          decrypted.ciphers,
          request.origin,
          request.rpId,
          request.userName,
          request.userDisplayName,
          settings.allowSubdomainAutofill,
        );
        existingCiphers = targetResult.candidates;
        recommendedCipherId = targetResult.recommendedId;
      }

      const data: PasskeyPrepareCreateResponse = {
        enabled: settings.passkeySaveEnabled,
        validOrigin,
        hasAccount: Boolean(account),
        email: account?.email ?? null,
        unlocked: Boolean(account && secrets && cache),
        pinAvailableNow,
        pinLength: pinLocal?.pinLength ?? 6,
        alreadyExcluded,
        existingCiphers,
        recommendedCipherId,
      };
      return { ok: true, data };
    }

    case "PASSKEY_EXECUTE_CREATE": {
      if (!verifySenderPasskeyOrigin(request.rpId, request.origin, sender)) {
        return { ok: false, error: "Tên miền RP ID không hợp lệ cho trang web hiện tại." };
      }
      const { key, account } = await getUnlockedKey();
      const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
      const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);

      const cleanRpId = request.rpId.trim().toLowerCase().replace(/\.$/, "");
      const clientDataJson = JSON.stringify({
        type: "webauthn.create",
        challenge: request.challengeB64Url,
        origin: request.origin,
        crossOrigin: resolvePasskeyCrossOrigin(request.origin, sender),
      });

      const created = await createPasskeyCredential({
        rpId: cleanRpId,
        rpName: request.rpName || cleanRpId,
        userHandle: base64UrlToBytes(request.userIdB64Url),
        userName: request.userName,
        userDisplayName: request.userDisplayName || request.userName,
        discoverable: request.discoverable,
      });

      // Attach passkey to chosen cipher or best-matched existing Login cipher instead of duplicating
      let existingCipher: CipherPayload | undefined;
      if (request.targetCipherId === "__new__" || request.targetCipherId === null) {
        existingCipher = undefined;
      } else if (typeof request.targetCipherId === "string" && request.targetCipherId.trim()) {
        existingCipher = decrypted.ciphers.find(
          (c) =>
            c.id === request.targetCipherId &&
            !c.deletedDate &&
            c.type === CipherType.Login &&
            Boolean(c.login),
        );
      } else {
        const targetResult = findPasskeyTargetLoginCiphers(
          decrypted.ciphers,
          request.origin,
          request.rpId,
          request.userName,
          request.userDisplayName,
          (await getSettings()).allowSubdomainAutofill,
        );
        if (targetResult.recommendedId) {
          existingCipher = decrypted.ciphers.find(
            (c) => c.id === targetResult.recommendedId && !c.deletedDate && Boolean(c.login),
          );
        }
      }

      if (existingCipher?.id && existingCipher.login) {
        const existingCreds = (existingCipher.login.fido2Credentials ?? []).filter(
          (f) =>
            !(
              f.rpId.toLowerCase() === cleanRpId &&
              f.userHandle === created.credential.userHandle
            ),
        );
        const existingUris = existingCipher.login.uris ?? [];
        const hasOriginUri = existingUris.some(
          (u) => (u.uri ?? "").trim().toLowerCase() === request.origin.trim().toLowerCase(),
        );
        const updatedCipher: CipherPayload = {
          ...existingCipher,
          login: {
            ...existingCipher.login,
            username: existingCipher.login.username || request.userName || null,
            uris: hasOriginUri ? existingUris : [...existingUris, { uri: request.origin, match: null }],
            fido2Credentials: [...existingCreds, created.credential],
          },
        };
        const encrypted = await encryptCipher(updatedCipher, key);
        await withValidAccessToken((url, token) =>
          apiUpdateCipher(url, token, existingCipher.id!, encrypted),
        );
      } else {
        const newCipher: CipherPayload = {
          type: CipherType.Login,
          name: request.rpName || cleanRpId,
          favorite: false,
          login: {
            uris: [{ uri: request.origin, match: null }],
            username: request.userName || null,
            password: null,
            totp: null,
            fido2Credentials: [created.credential],
          },
        };
        const encrypted = await encryptCipher(newCipher, key);
        await withValidAccessToken((url, token) => apiCreateCipher(url, token, encrypted));
      }

      await syncEncryptedVaultFromServer(true);
      await refreshActiveTabBadge();

      const data: SerializedCreateResponseData = {
        credentialIdB64Url: created.credential.credentialId,
        clientDataJsonB64Url: bytesToBase64Url(utf8ToBytes(clientDataJson)),
        attestationObjectB64Url: bytesToBase64Url(created.attestationObject),
        authenticatorDataB64Url: bytesToBase64Url(created.authenticatorData),
        publicKeySpkiB64Url: bytesToBase64Url(created.publicKeySpki),
      };
      return { ok: true, data };
    }

    case "PASSKEY_PREPARE_GET": {
      const [account, secrets, settings, cache, pinInfo] = await Promise.all([
        getAccount(),
        getSessionSecrets(),
        getSettings(),
        getVaultCache(),
        getPinState(),
      ]);

      const validOrigin = verifySenderPasskeyOrigin(request.rpId, request.origin, sender);
      const pinLocal = pinInfo.localState;
      const pinAvailableNow = Boolean(
        account &&
          pinLocal &&
          (pinLocal.requireMasterOnRestart ? pinInfo.sessionRecord : pinLocal.record) &&
          pinLocal.failedAttempts < pinLocal.maxAttempts,
      );

      const matches: PasskeyMatchSummary[] = [];
      if (validOrigin && settings.passkeyAuthEnabled && account && secrets && cache) {
        const key = splitSymmetricKey(base64ToBytes(secrets.userKeyB64));
        const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
        const found = findMatchingPasskeys(
          decrypted.ciphers,
          request.rpId,
          request.allowCredentialIds,
        );
        for (const { cipher, credential } of found) {
          matches.push({
            cipherId: cipher.id!,
            cipherName: cipher.name,
            credentialId: credential.credentialId,
            rpId: credential.rpId,
            rpName: credential.rpName || cipher.name,
            userName: credential.userName || cipher.login?.username || "",
            userDisplayName: credential.userDisplayName || credential.userName || cipher.name,
          });
        }
      }

      const data: PasskeyPrepareGetResponse = {
        enabled: settings.passkeyAuthEnabled,
        validOrigin,
        hasAccount: Boolean(account),
        email: account?.email ?? null,
        unlocked: Boolean(account && secrets && cache),
        pinAvailableNow,
        pinLength: pinLocal?.pinLength ?? 6,
        defaultBrowserPasswordManager: settings.defaultBrowserPasswordManager,
        matches,
      };
      return { ok: true, data };
    }

    case "PASSKEY_EXECUTE_GET": {
      if (!verifySenderPasskeyOrigin(request.rpId, request.origin, sender)) {
        return { ok: false, error: "Tên miền RP ID không hợp lệ cho trang web hiện tại." };
      }
      const { key, account } = await getUnlockedKey();
      const cache = (await getVaultCache()) ?? (await syncEncryptedVaultFromServer(true));
      const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);

      const cleanRpId = request.rpId.trim().toLowerCase().replace(/\.$/, "");
      const cipher = decrypted.ciphers.find(
        (c) => c.id === request.cipherId && !c.deletedDate && c.type === CipherType.Login,
      );
      const credential = cipher?.login?.fido2Credentials?.find(
        (f) =>
          f.credentialId === request.credentialId &&
          f.rpId.trim().toLowerCase().replace(/\.$/, "") === cleanRpId,
      );

      if (!credential) {
        return { ok: false, error: "Không tìm thấy mã khóa (Passkey) khớp trong kho." };
      }

      const clientDataJson = JSON.stringify({
        type: "webauthn.get",
        challenge: request.challengeB64Url,
        origin: request.origin,
        crossOrigin: resolvePasskeyCrossOrigin(request.origin, sender),
      });

      const signed = await signPasskeyAssertion(credential, utf8ToBytes(clientDataJson));
      if (cipher?.id && cipher.login) {
        const updatedCredential = withUpdatedPasskeyCounter(credential, signed.nextCounter);
        const updatedCipher: CipherPayload = {
          ...cipher,
          login: {
            ...cipher.login,
            fido2Credentials: (cipher.login.fido2Credentials ?? []).map((f) =>
              f.credentialId === credential.credentialId ? updatedCredential : f,
            ),
          },
        };
        try {
          const encrypted = await encryptCipher(updatedCipher, key);
          await withValidAccessToken((url, token) =>
            apiUpdateCipher(url, token, cipher.id!, encrypted),
          );
          await syncEncryptedVaultFromServer(true);
        } catch {
          // Preserve offline signing if network sync is temporarily unavailable.
        }
      }
      const data: SerializedGetResponseData = {
        credentialIdB64Url: credential.credentialId,
        clientDataJsonB64Url: bytesToBase64Url(utf8ToBytes(clientDataJson)),
        authenticatorDataB64Url: bytesToBase64Url(signed.authenticatorData),
        signatureDerB64Url: bytesToBase64Url(signed.signatureDer),
        userHandleB64Url: credential.userHandle || null,
      };
      return { ok: true, data };
    }

    case "TOUCH_ACTIVITY": {
      const secrets = await getSessionSecrets();
      if (secrets) await scheduleAutoLock();
      return { ok: true, data: { ok: true } };
    }

    case "SAFE_GET_STATUS":
    case "SAFE_SETUP":
    case "SAFE_ADD_MASTER_WRAPPER":
    case "SAFE_REMOVE_PIN":
    case "SAFE_REGENERATE_RECOVERY_KEY":
    case "SAFE_UNLOCK_PIN":
    case "SAFE_UNLOCK_CREDENTIAL":
    case "SAFE_RECOVER":
    case "SAFE_CHANGE_PIN":
    case "SAFE_UPDATE_SETTINGS":
    case "SAFE_LOCK":
    case "SAFE_LIST_ITEMS":
    case "SAFE_PREPARE_UPLOAD":
    case "SAFE_UPLOAD_BLOB":
    case "SAFE_DOWNLOAD_BLOB":
    case "SAFE_UPDATE_ITEM":
    case "SAFE_DELETE_ITEM":
    case "SAFE_RESTORE_ITEM":
    case "SAFE_LIST_FOLDERS":
    case "SAFE_CREATE_FOLDER":
    case "SAFE_RENAME_FOLDER":
    case "SAFE_DELETE_FOLDER":
    case "SAFE_RESET": {
      return handleSafeMessage(request as SafeBgRequest, {
        getAccount,
        withValidAccessToken,
        unlockMainVaultIfLocked,
      });
    }
  }
}

// --- Top-level synchronous MV3 Event Listeners ---

chrome.runtime.onInstalled.addListener(() => {
  void (async () => {
    await ensureSessionAccessPolicy();
    await setupContextMenus();
    await updateActionLockIcon();
    await chrome.alarms.create(ALARMS.SYNC_POLL, { periodInMinutes: 0.5 });
    const settings = await getSettings();
    await reconcileBrowserPasswordManagerPreference(settings.defaultBrowserPasswordManager);
  })();
});

chrome.runtime.onStartup.addListener(() => {
  void (async () => {
    await ensureSessionAccessPolicy();
    await setupContextMenus();
    await updateActionLockIcon();
    await chrome.alarms.create(ALARMS.SYNC_POLL, { periodInMinutes: 0.5 });
    const settings = await getSettings();
    await reconcileBrowserPasswordManagerPreference(settings.defaultBrowserPasswordManager);
  })();
});

chrome.alarms.onAlarm.addListener((alarm) => {
  void (async () => {
    if (alarm.name === ALARMS.AUTO_LOCK) {
      await setSessionSecrets(null);
      await clearSafeSession();
      await clearLockSessionData();
      await refreshActiveTabBadge();
      notifyVaultLocked();
    } else if (alarm.name === ALARMS.SAFE_AUTO_LOCK) {
      await clearSafeSession();
    } else if (alarm.name === ALARMS.CLEAR_CLIPBOARD) {
      // L-EX-3: only wipes the clipboard when it still holds exactly what
      // the extension wrote; the user's own copies are left untouched.
      await clearClipboardIfOurs();
    } else if (alarm.name === ALARMS.SYNC_POLL) {
      const secrets = await getSessionSecrets();
      if (secrets) {
        await syncEncryptedVaultFromServer(false).catch(() => undefined);
        await refreshActiveTabBadge();
      }
    }
  })();
});

// HTTP Basic Authentication Autofill (requires webRequest + webRequestAuthProvider)
// H-EX-3: credentials are NEVER sent automatically on first contact with a
// host. The user must confirm that host once (in-page banner); confirmed
// hosts are remembered in local storage and can be revoked in Settings.
// webRequest/webRequestAuthProvider are therefore kept, but only ever act on
// a host the user explicitly approved. The URL here is Chrome-attested
// (webRequest details), never content-script supplied.
if (chrome.webRequest?.onAuthRequired) {
  chrome.webRequest.onAuthRequired.addListener(
    (details, asyncCallback) => {
      const done = (response: chrome.webRequest.BlockingResponse) => {
        if (asyncCallback) asyncCallback(response);
      };

      void (async () => {
        try {
          if (details.isProxy) {
            done({});
            return;
          }
          const [account, secrets, settings, cache, triedRes] = await Promise.all([
            getAccount(),
            getSessionSecrets(),
            getSettings(),
            getVaultCache(),
            chrome.storage.session.get(SESSION_KEYS.BASIC_AUTH_ATTEMPTS),
          ]);

          if (!settings.autofillBasicAuth || !account || !secrets || !cache) {
            done({});
            return;
          }

          const triedList =
            (triedRes[SESSION_KEYS.BASIC_AUTH_ATTEMPTS] as string[] | undefined) ?? [];
          if (triedList.includes(details.requestId)) {
            // Already attempted once for this request; let Chrome prompt user instead of looping
            done({});
            return;
          }

          let host = "";
          try {
            host = new URL(details.url).hostname.toLowerCase();
          } catch {
            done({});
            return;
          }
          // Never send Basic Auth credentials over plaintext http (except loopback).
          const isHttps = details.url.startsWith("https://");
          const isLoopback = host === "localhost" || host === "127.0.0.1";
          if (!isHttps && !isLoopback) {
            done({});
            return;
          }

          const key = splitSymmetricKey(base64ToBytes(secrets.userKeyB64));
          const decrypted = await decryptVaultCache(cache, key, account.lastSyncAt);
          // Strict domain rules apply here too (exact/www only by default,
          // never https-stored credentials on an http page).
          const matches = findMatchingLogins(decrypted.ciphers, details.url, settings.allowSubdomainAutofill);
          const top = matches.find((m) => m.username && m.password);

          if (!top) {
            done({});
            return;
          }

          const confirmedHosts = await getConfirmedBasicAuthHosts();
          if (!confirmedHosts.includes(host)) {
            // First contact with this host: do NOT send credentials. Ask the
            // user once via an in-page banner (this request falls through to
            // Chrome's native prompt); later 401s auto-fill after approval.
            const askedMarker = `asked:${host}`;
            if (!triedList.includes(askedMarker) && typeof details.tabId === "number" && details.tabId >= 0) {
              const nextTried = [...triedList.slice(-48), details.requestId, askedMarker];
              await chrome.storage.session.set({ [SESSION_KEYS.BASIC_AUTH_ATTEMPTS]: nextTried });
              await chrome.tabs
                .sendMessage(
                  details.tabId,
                  { type: "OV_BASIC_AUTH_CONFIRM_REQUEST", host },
                  { frameId: details.frameId ?? 0 },
                )
                .catch(() => undefined);
            }
            done({});
            return;
          }

          const nextTried = [...triedList.slice(-24), details.requestId];
          await chrome.storage.session.set({ [SESSION_KEYS.BASIC_AUTH_ATTEMPTS]: nextTried });

          done({
            authCredentials: {
              username: top.username,
              password: top.password,
            },
          });
        } catch {
          done({});
        }
      })();
      return undefined;
    },
    { urls: ["http://*/*", "https://*/*"] },
    ["asyncBlocking"],
  );
}

chrome.tabs.onActivated.addListener((info) => {
  void (async () => {
    try {
      const tab = await chrome.tabs.get(info.tabId);
      await updateBadgeForTab(info.tabId, tab.url);
    } catch {
      // Tab closed before query completed
    }
  })();
});

chrome.tabs.onUpdated.addListener((tabId, changeInfo, tab) => {
  if (changeInfo.status === "complete" && tab.url) {
    void updateBadgeForTab(tabId, tab.url);
  }
});

chrome.commands.onCommand.addListener((command) => {
  void (async () => {
    if (command === "autofill-current-tab") {
      const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
      if (tab?.id) {
        try {
          await autofillCandidateInTab(tab.id);
        } catch {
          // Vault locked or no matching login
        }
      }
    }
  })();
});

chrome.contextMenus.onClicked.addListener((info, tab) => {
  void (async () => {
    if (info.menuItemId === CONTEXT_MENUS.AUTOFILL_LOGIN && tab?.id) {
      try {
        const filled = await autofillCandidateInTab(tab.id);
        if (!filled) {
          await chrome.tabs.sendMessage(tab.id, {
            type: "OV_SHOW_TOAST",
            message: "Không tìm thấy tài khoản khớp cho trang này",
          }, { frameId: 0 });
        }
      } catch {
        await chrome.tabs.sendMessage(tab.id, {
          type: "OV_SHOW_TOAST",
          message: "Vui lòng mở khóa OpenVault trước khi điền",
        }, { frameId: 0 });
      }
      return;
    }
    if (info.menuItemId === CONTEXT_MENUS.GENERATE_PASSWORD && tab?.id) {
      const pw = generatePassword({
        length: 20,
        lowercase: true,
        uppercase: true,
        digits: true,
        symbols: true,
      });
      await chrome.tabs
        .sendMessage(tab.id, {
          type: "OV_COPY_AND_TOAST",
          text: pw,
          message: "Đã tạo và sao chép mật khẩu mạnh 20 ký tự",
        }, { frameId: 0 })
        .catch(() => undefined);
      await chrome.storage.session.set({ [SESSION_KEYS.CLIPBOARD_EXPECTED]: pw });
      await scheduleClipboardClear();
    }
  })();
});

async function withServiceWorkerKeepAlive<T>(operation: Promise<T>): Promise<T> {
  // Chrome terminates an MV3 worker after 30 seconds without an event or
  // extension API call, and a slow fetch can lose its response. Vault+
  // unlock chains network calls with Argon2id, so reset the idle timer while
  // that bounded operation runs. The interval is always cleared afterwards;
  // this is not a permanent background keep-alive.
  const keepAlive = setInterval(() => {
    void chrome.runtime.getPlatformInfo().catch(() => undefined);
  }, 20_000);
  try {
    return await operation;
  } finally {
    clearInterval(keepAlive);
  }
}

chrome.runtime.onMessage.addListener((message: BgRequest, sender, sendResponse) => {
  if ((message as unknown as { target?: string })?.target === "offscreen") {
    return false;
  }
  void (async () => {
    try {
      const operation = handleMessage(message, sender);
      const response =
        typeof message?.type === "string" && message.type.startsWith("SAFE_")
          ? await withServiceWorkerKeepAlive(operation)
          : await operation;
      sendResponse(response);
    } catch (err) {
      const msg = err instanceof Error ? err.message : "Đã xảy ra lỗi không xác định";
      sendResponse({ ok: false, error: msg } satisfies BgResponse);
    }
  })();
  return true;
});

// Keep toolbar lock indicator & privacy control synchronized when Chrome wakes the service worker
void updateActionLockIcon();
void getSettings()
  .then((s) => reconcileBrowserPasswordManagerPreference(s.defaultBrowserPasswordManager))
  .catch(() => undefined);
