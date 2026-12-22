import {
  DEFAULT_SAFE_KDF_CONFIG,
  KdfType,
  MacVerificationError,
  SAFE_COOLDOWN_AFTER_FAILS,
  SAFE_COOLDOWN_MS,
  SAFE_DEFAULT_AUTO_LOCK_MINUTES,
  SAFE_MAX_FILE_BYTES,
  SAFE_MAX_TOTAL_FAILS,
  base64ToBytes,
  bytesToBase64,
  decryptSafeFileBinary,
  decryptSafeMetadata,
  deriveMasterKey,
  deriveMasterPasswordHash,
  deriveSafePinVerifier,
  encryptSafeMetadata,
  generateFileKey,
  generateRecoveryKey,
  generateSafeKey,
  parseSafeCredentialType,
  protectSafeKeyWithPassphrase,
  protectSafeKeyWithPin,
  protectSafeKeyWithRecoveryKey,
  sha256HexBytes,
  splitSymmetricKey,
  unprotectSafeKeyWithPassphrase,
  unprotectSafeKeyWithPin,
  unprotectSafeKeyWithRecoveryKey,
  utf8ToBytes,
  validateSafePassphrase,
  validateSafePin,
  zeroize,
  type KdfConfig,
  type SafeCredentialType,
  type SymmetricKey,
} from "@openvault/crypto-core";
import { ApiError } from "../shared/api.js";
import { getBrowserLanguage, resolveAppLanguage, type AppLanguage } from "../shared/i18n.js";
import { resolveKdfSalt } from "../shared/kdf-salt.js";
import { ALARMS, LOCAL_KEYS, SESSION_KEYS } from "../shared/constants.js";
import {
  apiCreateSafeItem,
  apiDownloadSafeBinary,
  apiGetSafeConfig,
  apiHardDeleteSafeItem,
  apiDeleteSafePinWrapper,
  apiListSafeItems,
  apiPatchSafeSettings,
  apiPutSafeWrapper,
  apiRecoverSafe,
  apiReportSafeUnlockAttempt,
  apiResetSafe,
  apiRestoreSafeItem,
  apiUpdateSafeRecoveryKey,
  apiSetupSafe,
  apiSoftDeleteSafeItem,
  apiUpdateSafeItem,
  apiUpdateSafePasscode,
  apiUploadSafeBinary,
  apiVerifySafePin,
} from "../shared/safe-api.js";
import type {
  DecryptedSafeItem,
  SafeConfigDto,
  SafeDownloadBlobResult,
  SafeLockoutState,
  SafePrepareUploadResult,
  SafeSessionSecrets,
  SafeStatusResponse,
} from "../shared/safe-types.js";
import type { BgRequest, BgResponse, StoredAccount } from "../shared/types.js";

export type SafeBgRequest = Extract<
  BgRequest,
  {
    type:
      | "SAFE_GET_STATUS"
      | "SAFE_SETUP"
      | "SAFE_ADD_MASTER_WRAPPER"
      | "SAFE_REMOVE_PIN"
      | "SAFE_REGENERATE_RECOVERY_KEY"
      | "SAFE_UNLOCK_PIN"
      | "SAFE_UNLOCK_CREDENTIAL"
      | "SAFE_RECOVER"
      | "SAFE_CHANGE_PIN"
      | "SAFE_UPDATE_SETTINGS"
      | "SAFE_LOCK"
      | "SAFE_LIST_ITEMS"
      | "SAFE_PREPARE_UPLOAD"
      | "SAFE_UPLOAD_BLOB"
      | "SAFE_DOWNLOAD_BLOB"
      | "SAFE_UPDATE_ITEM"
      | "SAFE_DELETE_ITEM"
      | "SAFE_RESTORE_ITEM"
      | "SAFE_LIST_FOLDERS"
      | "SAFE_CREATE_FOLDER"
      | "SAFE_RENAME_FOLDER"
      | "SAFE_DELETE_FOLDER"
      | "SAFE_RESET";
  }
>;

export interface SafeHostDeps {
  getAccount: () => Promise<StoredAccount | null>;
  withValidAccessToken: <T>(
    op: (serverUrl: string, accessToken: string) => Promise<T>,
  ) => Promise<T>;
  unlockMainVaultIfLocked?: (masterPassword: string) => Promise<void>;
}

export async function getSafeSessionSecrets(): Promise<SafeSessionSecrets | null> {
  const res = await chrome.storage.session.get(SESSION_KEYS.SAFE_SECRETS);
  const secrets = (res[SESSION_KEYS.SAFE_SECRETS] as SafeSessionSecrets | undefined) ?? null;
  if (!secrets) return null;
  if (Date.now() >= secrets.expiresAtMs) {
    await clearSafeSession();
    return null;
  }
  return secrets;
}

export async function setSafeSessionSecrets(secrets: SafeSessionSecrets | null): Promise<void> {
  if (!secrets) {
    await chrome.storage.session.remove(SESSION_KEYS.SAFE_SECRETS);
    return;
  }
  await chrome.storage.session.set({ [SESSION_KEYS.SAFE_SECRETS]: secrets });
}

export async function clearSafeSession(): Promise<void> {
  await Promise.all([
    chrome.storage.session.remove(SESSION_KEYS.SAFE_SECRETS),
    chrome.alarms.clear(ALARMS.SAFE_AUTO_LOCK),
  ]);
}

export async function clearSafeAllLocal(): Promise<void> {
  await Promise.all([
    clearSafeSession(),
    chrome.storage.local.remove([LOCAL_KEYS.SAFE_LOCKOUT, LOCAL_KEYS.SAFE_FOLDERS]),
  ]);
}


async function getSafeUiLanguage(): Promise<AppLanguage> {
  try {
    const res = await chrome.storage.local.get(LOCAL_KEYS.SETTINGS);
    const stored = res[LOCAL_KEYS.SETTINGS] as
      | { language?: unknown; languageExplicit?: unknown }
      | undefined;
    return resolveAppLanguage(
      stored?.language,
      stored?.languageExplicit === true,
      getBrowserLanguage(),
    );
  } catch {
    return getBrowserLanguage();
  }
}

function localizedSafeError(err: unknown, language: AppLanguage): string {
  const vi = language === "vi";
  if (err instanceof ApiError) {
    switch (err.code) {
      case "invalid_password":
        return vi ? "Mật khẩu chính không đúng." : "Master password is incorrect.";
      case "rate_limited":
        return vi
          ? "Đã thử quá nhiều lần. Vui lòng chờ một lúc rồi thử lại."
          : "Too many attempts. Wait a moment and try again.";
      case "safe_recovery_required":
        return vi
          ? "Vault+ đang yêu cầu khôi phục bằng khóa khôi phục."
          : "Vault+ requires recovery with the recovery key.";
      case "safe_cooldown_active":
        return vi
          ? "Vault+ đang tạm khóa vì nhập sai PIN nhiều lần."
          : "Vault+ is temporarily locked after too many incorrect PIN attempts.";
      case "recovery_not_required":
        return vi
          ? "Trạng thái Vault+ vừa thay đổi. Vui lòng thử khôi phục lại."
          : "Vault+ state just changed. Try recovery again.";
      case "not_initialized":
        return vi ? "Chưa tìm thấy két Vault+." : "Vault+ safe was not found.";
      case "validation_error":
      case "use_recovery_endpoint":
        return vi
          ? "Yêu cầu khôi phục chưa hợp lệ. Vui lòng thử lại."
          : "The recovery request was not valid. Try again.";
      default:
        if (err.status === 401 || err.status === 403) {
          return vi
            ? "Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại rồi thử khôi phục."
            : "Your session expired. Sign in again, then retry recovery.";
        }
        if (err.status >= 500) {
          return vi
            ? "Máy chủ đang gặp lỗi. Vui lòng thử lại sau."
            : "The server returned an error. Try again later.";
        }
    }
  }
  return vi
    ? "Không khôi phục được Vault+. Kiểm tra kết nối rồi thử lại."
    : "Could not recover Vault+. Check your connection and try again.";
}

function normalizeFolderName(raw: string): string {
  return raw.replace(/\s+/g, " ").trim().slice(0, 60);
}

async function getSafeCustomFolders(): Promise<string[]> {
  const res = await chrome.storage.local.get(LOCAL_KEYS.SAFE_FOLDERS);
  const raw = res[LOCAL_KEYS.SAFE_FOLDERS];
  if (!Array.isArray(raw)) return [];
  const seen = new Set<string>();
  const out: string[] = [];
  for (const item of raw) {
    if (typeof item !== "string") continue;
    const clean = normalizeFolderName(item);
    if (!clean) continue;
    const key = clean.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(clean);
  }
  return out.sort((a, b) => a.localeCompare(b));
}

async function saveSafeCustomFolders(folders: string[]): Promise<string[]> {
  const seen = new Set<string>();
  const normalized: string[] = [];
  for (const f of folders) {
    const clean = normalizeFolderName(f);
    if (!clean) continue;
    const key = clean.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    normalized.push(clean);
  }
  normalized.sort((a, b) => a.localeCompare(b));
  await chrome.storage.local.set({ [LOCAL_KEYS.SAFE_FOLDERS]: normalized });
  return normalized;
}

async function getLocalLockout(): Promise<SafeLockoutState> {
  const res = await chrome.storage.local.get(LOCAL_KEYS.SAFE_LOCKOUT);
  return (
    (res[LOCAL_KEYS.SAFE_LOCKOUT] as SafeLockoutState | undefined) ?? {
      failedAttempts: 0,
      lockedUntilMs: null,
      recoveryRequired: false,
      cachedRevisionDate: null,
      cachedConfig: null,
      hasRecoveryConfig: false,
    }
  );
}

/**
 * H-CR-2: strip every wrapped-key field before a server config is cached
 * locally. The local cache keeps only metadata (auto-lock, usage, revision,
 * lockout state) — the `passcodeEncryptedSafeKey` that makes offline PIN
 * brute-force possible never touches disk.
 */
function stripSafeConfigSecrets(cfg: SafeConfigDto): SafeConfigDto {
  return {
    ...cfg,
    passcodeSalt: null,
    passcodeEncryptedSafeKey: null,
    recoverySalt: null,
    recoveryEncryptedSafeKey: null,
    wrappers: cfg.wrappers
      ? {
          master: cfg.wrappers.master
            ? { ...cfg.wrappers.master, salt: null, encryptedSafeKey: null }
            : null,
          pin: cfg.wrappers.pin
            ? { ...cfg.wrappers.pin, salt: null, encryptedSafeKey: null }
            : null,
        }
      : cfg.wrappers,
  };
}

function hasMasterWrapper(cfg: SafeConfigDto | null | undefined): boolean {
  return Boolean(cfg?.hasMasterWrapper || cfg?.wrappers?.master);
}
function hasPinWrapper(cfg: SafeConfigDto | null | undefined): boolean {
  return Boolean(cfg?.hasPinWrapper || cfg?.wrappers?.pin);
}

/** Fetch the FULL server config (including wrapped keys) for one operation. */
async function fetchServerSafeConfig(deps: SafeHostDeps): Promise<SafeConfigDto> {
  return deps.withValidAccessToken((url, token) => apiGetSafeConfig(url, token));
}

async function setLocalLockout(state: SafeLockoutState): Promise<void> {
  await chrome.storage.local.set({ [LOCAL_KEYS.SAFE_LOCKOUT]: state });
}

async function scheduleSafeAutoLock(autoLockMinutes: number): Promise<number> {
  const clamped = Math.min(15, Math.max(1, Math.round(autoLockMinutes)));
  const expiresAtMs = Date.now() + clamped * 60_000;
  await chrome.alarms.clear(ALARMS.SAFE_AUTO_LOCK);
  await chrome.alarms.create(ALARMS.SAFE_AUTO_LOCK, {
    delayInMinutes: Math.max(0.5, clamped),
  });
  return expiresAtMs;
}

async function touchSafeSession(): Promise<{ key: SymmetricKey; secrets: SafeSessionSecrets }> {
  const secrets = await getSafeSessionSecrets();
  if (!secrets) {
    throw new Error("Vault+ đang khóa. Vui lòng mở khóa lại.");
  }
  const expiresAtMs = await scheduleSafeAutoLock(secrets.autoLockMinutes);
  const updated: SafeSessionSecrets = { ...secrets, expiresAtMs };
  await setSafeSessionSecrets(updated);
  return {
    key: splitSymmetricKey(base64ToBytes(secrets.safeKeyB64)),
    secrets: updated,
  };
}

function mergeConfigWithLocal(
  serverCfg: SafeConfigDto,
  local: SafeLockoutState,
): SafeLockoutState {
  const now = Date.now();
  if (!serverCfg.initialized) {
    return {
      failedAttempts: 0,
      lockedUntilMs: null,
      recoveryRequired: false,
      cachedRevisionDate: null,
      cachedConfig: stripSafeConfigSecrets(serverCfg),
      hasRecoveryConfig: false,
    };
  }

  const serverRecoveredOrReset =
    Boolean(local.cachedRevisionDate) &&
    serverCfg.revisionDate !== local.cachedRevisionDate &&
    !serverCfg.recoveryRequired &&
    (serverCfg.failedAttempts ?? 0) === 0 &&
    !serverCfg.lockedUntilMs;

  const failedAttempts = serverRecoveredOrReset
    ? 0
    : Math.max(serverCfg.failedAttempts ?? 0, local.failedAttempts);
  const rawLockedUntil = serverRecoveredOrReset
    ? null
    : Math.max(serverCfg.lockedUntilMs ?? 0, local.lockedUntilMs ?? 0) || null;
  const lockedUntilMs = rawLockedUntil && rawLockedUntil > now ? rawLockedUntil : null;
  const recoveryRequired = serverRecoveredOrReset
    ? false
    : Boolean(serverCfg.recoveryRequired) || local.recoveryRequired;

  return {
    failedAttempts,
    lockedUntilMs,
    recoveryRequired,
    cachedRevisionDate: serverCfg.revisionDate ?? null,
    cachedConfig: stripSafeConfigSecrets(serverCfg),
    hasRecoveryConfig: Boolean(serverCfg.recoveryEncryptedSafeKey),
  };
}

function buildStatusResponse(
  merged: SafeLockoutState,
  secrets: SafeSessionSecrets | null,
): SafeStatusResponse {
  const cfg = merged.cachedConfig;
  const initialized = Boolean(cfg?.initialized);
  const now = Date.now();
  const lockedUntil = merged.lockedUntilMs && merged.lockedUntilMs > now ? merged.lockedUntilMs : null;
  const unlocked =
    initialized &&
    Boolean(secrets) &&
    !merged.recoveryRequired &&
    lockedUntil === null;

  return {
    initialized,
    unlocked,
    autoLockMinutes: cfg?.autoLockMinutes ?? secrets?.autoLockMinutes ?? SAFE_DEFAULT_AUTO_LOCK_MINUTES,
    unlockedExpiresAtMs: unlocked ? (secrets?.expiresAtMs ?? null) : null,
    failedAttempts: merged.failedAttempts,
    lockedUntilMs: lockedUntil,
    recoveryRequired: merged.recoveryRequired,
    usedBytes: cfg?.usedBytes ?? 0,
    itemCount: cfg?.itemCount ?? 0,
    maxFileBytes: cfg?.maxFileBytes ?? SAFE_MAX_FILE_BYTES,
    hasRecoveryConfig: merged.hasRecoveryConfig ?? Boolean(cfg?.recoveryEncryptedSafeKey),
    credentialType: parseSafeCredentialType(cfg?.credentialType),
    hasMasterWrapper: hasMasterWrapper(cfg),
    hasPinWrapper: hasPinWrapper(cfg),
    needsMasterMigration: initialized && !hasMasterWrapper(cfg),
  };
}

async function fetchAndMergeConfig(
  deps: SafeHostDeps,
  forceSync: boolean,
): Promise<SafeLockoutState> {
  const local = await getLocalLockout();
  if (!forceSync && local.cachedConfig) {
    return local;
  }
  const serverCfg = await fetchServerSafeConfig(deps);
  const merged = mergeConfigWithLocal(serverCfg, local);
  await setLocalLockout(merged);
  if (!serverCfg.initialized || merged.recoveryRequired || merged.lockedUntilMs) {
    await clearSafeSession();
  }
  return merged;
}

async function computePinVerifierHashHex(
  secret: string,
  saltB64: string,
  kdfConfig: KdfConfig,
  kind: SafeCredentialType = "pin",
): Promise<string> {
  const verifier = await deriveSafePinVerifier(secret, saltB64, kdfConfig, kind);
  return sha256HexBytes(utf8ToBytes(verifier));
}

/** The wrapper kind is metadata, not platform: dispatch on it exactly. */
function validateSafeCredential(secret: string, kind: SafeCredentialType): void {
  if (kind === "pin") validateSafePin(secret);
  else validateSafePassphrase(secret);
}

async function protectSafeKeyWithCredential(
  safeKey: SymmetricKey,
  secret: string,
  kind: SafeCredentialType,
) {
  return kind === "pin"
    ? protectSafeKeyWithPin(safeKey, secret, DEFAULT_SAFE_KDF_CONFIG)
    : protectSafeKeyWithPassphrase(safeKey, secret, DEFAULT_SAFE_KDF_CONFIG);
}

async function makeWrapperPayload(
  safeKey: SymmetricKey,
  secret: string,
  kind: SafeCredentialType,
) {
  const wrapped = await protectSafeKeyWithCredential(safeKey, secret, kind);
  const verifierHash = await computePinVerifierHashHex(
    secret,
    wrapped.saltB64,
    wrapped.kdfConfig,
    kind,
  );
  return {
    wrapped,
    verifierHash,
    payload: {
      kdfType: wrapped.kdfConfig.kdf,
      kdfIterations: wrapped.kdfConfig.kdfIterations,
      kdfMemory: wrapped.kdfConfig.kdfMemory,
      kdfParallelism: wrapped.kdfConfig.kdfParallelism,
      salt: wrapped.saltB64,
      encryptedSafeKey: wrapped.encryptedSafeKey,
      verifierHash,
    },
  };
}

async function masterPasswordHashFor(
  deps: SafeHostDeps,
  masterPassword: string,
): Promise<string | null> {
  const account = await deps.getAccount();
  if (!account) return null;
  const masterKey = await deriveMasterKey(
    masterPassword,
    account.email,
    account.kdfConfig,
    resolveKdfSalt(undefined, account.kdfSaltB64),
  );
  try {
    return await deriveMasterPasswordHash(masterKey, masterPassword, 1);
  } finally {
    zeroize(masterKey);
  }
}

async function unprotectSafeKeyWithCredential(
  encryptedSafeKey: string,
  secret: string,
  saltB64: string,
  kdfConfig: KdfConfig,
  kind: SafeCredentialType,
): Promise<SymmetricKey> {
  return kind === "pin"
    ? unprotectSafeKeyWithPin(encryptedSafeKey, secret, saltB64, kdfConfig)
    : unprotectSafeKeyWithPassphrase(encryptedSafeKey, secret, saltB64, kdfConfig);
}

function formatPinFailureMessage(
  failedAttempts: number,
  lockedUntilMs: number | null,
  recoveryRequired: boolean,
  kind: SafeCredentialType = "pin",
  vi = true,
): string {
  if (recoveryRequired) {
    return vi
      ? "Đã nhập sai 15 lần. Bắt buộc dùng khóa khôi phục hoặc xóa toàn bộ Vault+."
      : "15 incorrect attempts. Use your recovery key or reset Vault+.";
  }
  if (lockedUntilMs && lockedUntilMs > Date.now()) {
    return vi
      ? "Nhập sai 5 lần. Đã tạm khóa 15 phút."
      : "5 incorrect attempts. Locked for 15 minutes.";
  }
  if (kind === "passphrase") {
    return vi
      ? `Mật khẩu chính không đúng (đã sai ${failedAttempts}/${SAFE_MAX_TOTAL_FAILS} lần).`
      : `Incorrect master password (${failedAttempts}/${SAFE_MAX_TOTAL_FAILS} attempts).`;
  }
  return vi
    ? `Mã PIN Vault+ không đúng (đã sai ${failedAttempts}/${SAFE_MAX_TOTAL_FAILS} lần).`
    : `Incorrect Vault+ PIN (${failedAttempts}/${SAFE_MAX_TOTAL_FAILS} attempts).`;
}

async function applyServerPinFailure(
  currentLockout: SafeLockoutState,
  remote: { failedAttempts: number; lockedUntilMs: number | null; recoveryRequired: boolean },
  kind: SafeCredentialType = "pin",
  vi = true,
): Promise<{ message: string; lockout: SafeLockoutState }> {
  const nextFailed = remote.failedAttempts;
  const nextRecovery = Boolean(remote.recoveryRequired);
  const nextLockedUntil = nextRecovery
    ? null
    : remote.lockedUntilMs && remote.lockedUntilMs > Date.now()
      ? remote.lockedUntilMs
      : null;

  if (nextRecovery) {
    await clearSafeSession();
  }

  const nextState: SafeLockoutState = {
    ...currentLockout,
    failedAttempts: nextFailed,
    lockedUntilMs: nextLockedUntil,
    recoveryRequired: nextRecovery,
  };
  await setLocalLockout(nextState);

  return {
    message: formatPinFailureMessage(nextFailed, nextLockedUntil, nextRecovery, kind, vi),
    lockout: nextState,
  };
}

async function handlePinFailure(
  deps: SafeHostDeps,
  currentLockout: SafeLockoutState,
  kind: SafeCredentialType = "pin",
  vi = true,
): Promise<{ message: string; lockout: SafeLockoutState }> {
  let nextFailed = currentLockout.failedAttempts + 1;
  let nextRecovery = nextFailed >= SAFE_MAX_TOTAL_FAILS;
  let nextLockedUntil: number | null =
    !nextRecovery && nextFailed % SAFE_COOLDOWN_AFTER_FAILS === 0
      ? Date.now() + SAFE_COOLDOWN_MS
      : null;

  try {
    const remote = await deps.withValidAccessToken((url, token) =>
      apiReportSafeUnlockAttempt(url, token, false),
    );
    nextFailed = Math.max(nextFailed, remote.failedAttempts);
    nextRecovery = nextRecovery || remote.recoveryRequired;
    nextLockedUntil =
      Math.max(nextLockedUntil ?? 0, remote.lockedUntilMs ?? 0) || null;
  } catch {
    // Keep local lockout state if offline
  }

  if (nextRecovery) {
    nextLockedUntil = null;
    await clearSafeSession();
  }

  const nextState: SafeLockoutState = {
    ...currentLockout,
    failedAttempts: nextFailed,
    lockedUntilMs: nextLockedUntil,
    recoveryRequired: nextRecovery,
  };
  await setLocalLockout(nextState);

  return {
    message: formatPinFailureMessage(nextFailed, nextLockedUntil, nextRecovery, kind, vi),
    lockout: nextState,
  };
}

export async function handleSafeMessage(
  request: SafeBgRequest,
  deps: SafeHostDeps,
): Promise<BgResponse> {
  switch (request.type) {
    case "SAFE_GET_STATUS": {
      const account = await deps.getAccount();
      if (!account) {
        return {
          ok: true,
          data: buildStatusResponse(
            {
              failedAttempts: 0,
              lockedUntilMs: null,
              recoveryRequired: false,
              cachedConfig: null,
              hasRecoveryConfig: false,
            },
            null,
          ),
        };
      }
      let merged = await getLocalLockout();
      try {
        merged = await fetchAndMergeConfig(deps, request.forceSync ?? true);
      } catch (err) {
        if (!merged.cachedConfig || (err instanceof ApiError && err.status === 401)) {
          return {
            ok: false,
            error: err instanceof Error ? err.message : "Failed to load Vault+ status.",
          };
        }
        // Offline fallback uses cached config & lockout when already known
      }
      const secrets = await getSafeSessionSecrets();
      return { ok: true, data: buildStatusResponse(merged, secrets) };
    }

    case "SAFE_SETUP": {
      validateSafePin(request.pin);
      if (request.masterPassword.length < 8) {
        const language = await getSafeUiLanguage();
        return { ok: false, error: language === "vi" ? "Mật khẩu chính không đúng." : "Master password is incorrect." };
      }
      const safeKey = generateSafeKey();
      const recovery = generateRecoveryKey();
      try {
        const master = await makeWrapperPayload(safeKey, request.masterPassword, "passphrase");
        const pin = await makeWrapperPayload(safeKey, request.pin, "pin");
        const recWrapped = await protectSafeKeyWithRecoveryKey(safeKey, recovery.formatted);
        const masterPasswordHash = await masterPasswordHashFor(deps, request.masterPassword);
        if (!masterPasswordHash) {
          return { ok: false, error: "Chưa đăng nhập." };
        }
        const created = await deps.withValidAccessToken((url, token) =>
          apiSetupSafe(url, token, {
            // Legacy mirror = master wrapper: old Android unlocks
            // with master password, never sees a PIN prompt.
            kdfType: master.wrapped.kdfConfig.kdf,
            kdfIterations: master.wrapped.kdfConfig.kdfIterations,
            kdfMemory: master.wrapped.kdfConfig.kdfMemory,
            kdfParallelism: master.wrapped.kdfConfig.kdfParallelism,
            passcodeSalt: master.wrapped.saltB64,
            passcodeEncryptedSafeKey: master.wrapped.encryptedSafeKey,
            credentialType: "passphrase",
            pinVerifierHash: master.verifierHash,
            wrappers: { master: master.payload, pin: pin.payload },
            masterPasswordHash,
            recoverySalt: recWrapped.saltB64,
            recoveryKdfIterations: recWrapped.iterations,
            recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
            autoLockMinutes: SAFE_DEFAULT_AUTO_LOCK_MINUTES,
          }),
        );

        const autoLock = created.autoLockMinutes ?? SAFE_DEFAULT_AUTO_LOCK_MINUTES;
        const expiresAtMs = await scheduleSafeAutoLock(autoLock);
        const secrets: SafeSessionSecrets = {
          safeKeyB64: bytesToBase64(safeKey.raw),
          unlockedAtMs: Date.now(),
          autoLockMinutes: autoLock,
          expiresAtMs,
        };
        await setSafeSessionSecrets(secrets);
        const merged: SafeLockoutState = {
          failedAttempts: 0,
          lockedUntilMs: null,
          recoveryRequired: false,
          cachedRevisionDate: created.revisionDate ?? null,
          cachedConfig: stripSafeConfigSecrets({
            ...created,
            credentialType: parseSafeCredentialType(created.credentialType) ?? "passphrase",
            hasMasterWrapper: true,
            hasPinWrapper: true,
          }),
          hasRecoveryConfig: Boolean(created.recoveryEncryptedSafeKey),
        };
        await setLocalLockout(merged);

        return {
          ok: true,
          data: {
            recoveryKey: recovery.formatted,
            status: buildStatusResponse(merged, secrets),
          },
        };
      } catch (err) {
        const language = await getSafeUiLanguage();
        return { ok: false, error: localizedSafeError(err, language) };
      } finally {
        zeroize(safeKey.encKey, safeKey.macKey, safeKey.raw, recovery.rawBytes);
      }
    }

    case "SAFE_ADD_MASTER_WRAPPER": {
      const language = await getSafeUiLanguage();
      if (request.masterPassword.length < 8) {
        return { ok: false, error: language === "vi" ? "Mật khẩu chính không đúng." : "Master password is incorrect." };
      }
      const vi = language === "vi";
      const { key: activeSafeKey } = await touchSafeSession();
      try {
        const master = await makeWrapperPayload(activeSafeKey, request.masterPassword, "passphrase");
        const masterPasswordHash = await masterPasswordHashFor(deps, request.masterPassword);
        if (!masterPasswordHash) return { ok: false, error: vi ? "Chưa đăng nhập." : "You are not signed in." };
        const updatedCfg = await deps.withValidAccessToken((url, token) =>
          apiPutSafeWrapper(url, token, "master", masterPasswordHash, master.payload),
        );
        const lockout = await getLocalLockout();
        const merged: SafeLockoutState = {
          ...lockout,
          cachedRevisionDate: updatedCfg.revisionDate ?? lockout.cachedRevisionDate,
          cachedConfig: stripSafeConfigSecrets(updatedCfg),
          hasRecoveryConfig: Boolean(updatedCfg.recoveryEncryptedSafeKey) || lockout.hasRecoveryConfig,
        };
        await setLocalLockout(merged);
        const secrets = await getSafeSessionSecrets();
        return { ok: true, data: buildStatusResponse(merged, secrets) };
      } catch (err) {
        return { ok: false, error: localizedSafeError(err, language) };
      } finally {
        zeroize(activeSafeKey.encKey, activeSafeKey.macKey, activeSafeKey.raw);
      }
    }

    case "SAFE_REMOVE_PIN": {
      const language = await getSafeUiLanguage();
      const vi = language === "vi";
      const { key: activeSafeKey } = await touchSafeSession();
      zeroize(activeSafeKey.encKey, activeSafeKey.macKey, activeSafeKey.raw);
      try {
        const masterPasswordHash = await masterPasswordHashFor(deps, request.masterPassword);
        if (!masterPasswordHash) return { ok: false, error: vi ? "Chưa đăng nhập." : "You are not signed in." };
        await deps.withValidAccessToken((url, token) =>
          apiDeleteSafePinWrapper(url, token, masterPasswordHash),
        );
        const merged = await fetchAndMergeConfig(deps, true);
        const secrets = await getSafeSessionSecrets();
        return { ok: true, data: buildStatusResponse(merged, secrets) };
      } catch (err) {
        return { ok: false, error: localizedSafeError(err, language) };
      }
    }

    case "SAFE_UNLOCK_PIN":
    case "SAFE_UNLOCK_CREDENTIAL": {
      const secret = request.type === "SAFE_UNLOCK_PIN" ? request.pin : request.secret;
      const credentialType: SafeCredentialType =
        request.type === "SAFE_UNLOCK_PIN" ? "pin" : request.credentialType;
      validateSafeCredential(secret, credentialType);
      const vi = (await getSafeUiLanguage()) === "vi";
      // H-CR-2: the wrapped Safe key is NEVER taken from the local cache.
      // Lockout state may come from local metadata, but the key itself is
      // fetched from the server on every attempt, so the server-side
      // 5-fail cooldown / 15-fail recovery lockout cannot be bypassed with
      // a copied profile. Trade-off: Vault+ unlock requires network.
      let lockout = await getLocalLockout();
      try {
        lockout = await fetchAndMergeConfig(deps, true);
      } catch {
        // Offline: fall back to local lockout metadata only. Unlock itself
        // still needs the server-held wrapped key (fetched below).
      }
      const now = Date.now();

      if (lockout.recoveryRequired) {
        return {
          ok: false,
          error: "Đã nhập sai quá 15 lần. Bắt buộc dùng Recovery Key hoặc xóa dữ liệu Vault+.",
        };
      }
      if (lockout.lockedUntilMs && lockout.lockedUntilMs > now) {
        return { ok: false, error: "Đang trong thời gian tạm khóa 15 phút." };
      }

      let serverCfg: SafeConfigDto;
      try {
        serverCfg = await fetchServerSafeConfig(deps);
      } catch {
        return {
          ok: false,
          error: "Cần kết nối mạng để mở Vault+ (khóa đã bọc chỉ lưu trên máy chủ).",
        };
      }
      // Re-check the authoritative server lockout state for this attempt.
      if (serverCfg.recoveryRequired) {
        return { ok: false, error: "Đã nhập sai quá 15 lần. Cần Recovery Key." };
      }
      if (serverCfg.lockedUntilMs && serverCfg.lockedUntilMs > Date.now()) {
        return { ok: false, error: "Đang trong thời gian tạm khóa 15 phút." };
      }
      lockout = mergeConfigWithLocal(serverCfg, lockout);
      await setLocalLockout(lockout);

      const cfg = serverCfg;
      if (!cfg?.initialized) {
        return { ok: false, error: "Vault+ chưa sẵn sàng hoặc đang bị khóa tạm thời." };
      }
      // Dual wrappers: PIN tab uses PIN wrapper if present, else a
      // legacy PIN wrapper; master tab uses master wrapper if
      // present, else a legacy passphrase/unknown wrapper. Wrong
      // tab for the available wrappers fails WITHOUT burning an
      // attempt.
      const knownType = parseSafeCredentialType(cfg.credentialType);
      const pinWrapper = cfg.wrappers?.pin ?? null;
      const masterWrapper = cfg.wrappers?.master ?? null;
      const useWrapper: "master" | "pin" | null =
        credentialType === "pin"
          ? pinWrapper
            ? "pin"
            : null
          : masterWrapper
            ? "master"
            : null;
      if (!useWrapper) {
        if (credentialType === "pin" && knownType === "passphrase") {
          return {
            ok: false,
            error: vi
              ? "Vault+ này chưa có mã PIN. Hãy mở bằng mật khẩu chính rồi đặt PIN trong cài đặt Vault+."
              : "This Vault+ has no PIN yet. Unlock with your master password, then set a PIN in Vault+ settings.",
          };
        }
        if (credentialType === "passphrase" && knownType === "pin") {
          return {
            ok: false,
            error: vi
              ? "Vault+ này chưa bật mở bằng mật khẩu chính. Hãy mở bằng mã PIN rồi bật mật khẩu chính để dùng trên Android."
              : "Master-password unlock is not enabled yet. Unlock with your PIN, then enable it for Android.",
          };
        }
      }
      const wrapperDto = useWrapper === "pin" ? pinWrapper : useWrapper === "master" ? masterWrapper : null;
      const kdfConfig = {
        kdf: wrapperDto?.kdfType ?? cfg.kdfType ?? KdfType.Argon2id,
        kdfIterations: wrapperDto?.kdfIterations ?? cfg.kdfIterations ?? 3,
        kdfMemory: wrapperDto?.kdfMemory ?? cfg.kdfMemory ?? 64,
        kdfParallelism: wrapperDto?.kdfParallelism ?? cfg.kdfParallelism ?? 4,
      };
      const wrapperSalt = wrapperDto?.salt ?? cfg.passcodeSalt;

      let safeKey: SymmetricKey;
      if (cfg.pinVerifierEnabled || useWrapper) {
        // Verifier mode: server enforces shared lockout and returns
        // the wrapped key only on match. Dual wrappers are always
        // verifier mode.
        if (!wrapperSalt) {
          return { ok: false, error: "Vault+ chưa sẵn sàng hoặc đang bị khóa tạm thời." };
        }
        const verifier = await deriveSafePinVerifier(secret, wrapperSalt, kdfConfig, credentialType);
        let verifyRes;
        try {
          verifyRes = await deps.withValidAccessToken((url, token) =>
            apiVerifySafePin(url, token, verifier, credentialType, useWrapper ?? undefined),
          );
        } catch (err) {
          if (err instanceof ApiError && (err.status === 423 || err.status === 429)) {
            await fetchAndMergeConfig(deps, true);
            return { ok: false, error: err.message };
          }
          if (err instanceof ApiError && err.code === "wrapper_not_configured") {
            return {
              ok: false,
              error:
                credentialType === "pin"
                  ? vi
                    ? "Vault+ này chưa có mã PIN. Hãy mở bằng mật khẩu chính rồi đặt PIN."
                    : "This Vault+ has no PIN yet. Unlock with your master password, then set a PIN."
                  : vi
                    ? "Vault+ này chưa bật mở bằng mật khẩu chính. Hãy mở bằng mã PIN rồi bật mật khẩu chính."
                    : "Master-password unlock is not enabled yet. Unlock with your PIN, then enable it.",
            };
          }
          throw err;
        }
        if (!verifyRes.ok) {
          const failure = await applyServerPinFailure(lockout, verifyRes, credentialType, vi);
          return { ok: false, error: failure.message };
        }
        const wrappedKey = verifyRes.encryptedSafeKey ?? verifyRes.passcodeEncryptedSafeKey;
        const saltB64 = verifyRes.salt ?? verifyRes.passcodeSalt ?? wrapperSalt;
        if (!wrappedKey || !saltB64) {
          return { ok: false, error: "Máy chủ không trả về khóa Vault+." };
        }
        safeKey = await unprotectSafeKeyWithCredential(wrappedKey, secret, saltB64, kdfConfig, credentialType);
      } else {
        // Legacy mode (no server verifier configured yet)
        if (!cfg.passcodeEncryptedSafeKey || !cfg.passcodeSalt) {
          return { ok: false, error: "Vault+ chưa sẵn sàng hoặc đang bị khóa tạm thời." };
        }
        try {
          safeKey = await unprotectSafeKeyWithCredential(
            cfg.passcodeEncryptedSafeKey,
            secret,
            cfg.passcodeSalt,
            kdfConfig,
            credentialType,
          );
        } catch (err) {
          if (err instanceof MacVerificationError) {
            const failure = await handlePinFailure(deps, lockout, credentialType, vi);
            return { ok: false, error: failure.message };
          }
          throw err;
        }

        try {
          await deps.withValidAccessToken((url, token) =>
            apiReportSafeUnlockAttempt(url, token, true),
          );
        } catch (err) {
          if (err instanceof ApiError && (err.status === 423 || err.status === 429)) {
            zeroize(safeKey.encKey, safeKey.macKey, safeKey.raw);
            await fetchAndMergeConfig(deps, true);
            return { ok: false, error: err.message };
          }
        }
      }

      try {
        const autoLock = cfg.autoLockMinutes ?? SAFE_DEFAULT_AUTO_LOCK_MINUTES;
        const expiresAtMs = await scheduleSafeAutoLock(autoLock);
        const secrets: SafeSessionSecrets = {
          safeKeyB64: bytesToBase64(safeKey.raw),
          unlockedAtMs: Date.now(),
          autoLockMinutes: autoLock,
          expiresAtMs,
        };
        await setSafeSessionSecrets(secrets);

        const nextLockout: SafeLockoutState = {
          ...lockout,
          failedAttempts: 0,
          lockedUntilMs: null,
          recoveryRequired: false,
          cachedConfig: lockout.cachedConfig
            ? {
                ...lockout.cachedConfig,
                credentialType:
                  parseSafeCredentialType(cfg.credentialType) ?? credentialType,
                hasMasterWrapper: hasMasterWrapper(cfg),
                hasPinWrapper: hasPinWrapper(cfg),
                wrappers: cfg.wrappers
                  ? stripSafeConfigSecrets(cfg).wrappers
                  : lockout.cachedConfig.wrappers,
              }
            : lockout.cachedConfig,
        };
        await setLocalLockout(nextLockout);
        return { ok: true, data: buildStatusResponse(nextLockout, secrets) };
      } finally {
        zeroize(safeKey.encKey, safeKey.macKey, safeKey.raw);
      }
    }

    case "SAFE_RECOVER": {
      validateSafePin(request.newPin);
      const language = await getSafeUiLanguage();
      const vi = language === "vi";
      if (request.masterPassword.length < 8) {
        return { ok: false, error: vi ? "Mật khẩu chính không đúng." : "Master password is incorrect." };
      }
      let cfg: SafeConfigDto | null;
      try {
        // When invoked from AuthScreen while the main vault is locked,
        // authenticate the main vault using the supplied master password first.
        if (deps.unlockMainVaultIfLocked) {
          await deps.unlockMainVaultIfLocked(request.masterPassword);
        }
        // H-CR-2: wrapped keys come fresh from the server, never from cache.
        await fetchAndMergeConfig(deps, true).catch(() => undefined);
        cfg = await fetchServerSafeConfig(deps);
      } catch (err) {
        return { ok: false, error: localizedSafeError(err, language) };
      }
      if (!cfg?.initialized || !cfg.recoveryEncryptedSafeKey || !cfg.recoverySalt) {
        return { ok: false, error: vi ? "Không tìm thấy thông tin khôi phục Vault+." : "Vault+ recovery information was not found." };
      }

      let safeKey: SymmetricKey;
      try {
        safeKey = await unprotectSafeKeyWithRecoveryKey(
          cfg.recoveryEncryptedSafeKey,
          request.recoveryKey,
          cfg.recoverySalt,
          cfg.recoveryKdfIterations ?? 100_000,
        );
      } catch {
        return { ok: false, error: vi ? "Khóa khôi phục Vault+ không chính xác." : "The Vault+ recovery key is incorrect." };
      }

      const rotated = request.rotateRecoveryKey ? generateRecoveryKey() : null;
      try {
        const pin = await makeWrapperPayload(safeKey, request.newPin, "pin");
        const master = await makeWrapperPayload(safeKey, request.masterPassword, "passphrase");
        const pinWrapped = pin.wrapped;
        const recWrapped = rotated
          ? await protectSafeKeyWithRecoveryKey(safeKey, rotated.formatted)
          : null;

        // H-BE-3 (integration): recovery moved to its own endpoint and
        // requires master-password re-auth. The master password is collected
        // in the extension popup only, never inside a web page.
        const account = await deps.getAccount();
        if (!account) return { ok: false, error: vi ? "Chưa đăng nhập." : "You are not signed in." };
        const masterKey = await deriveMasterKey(
          request.masterPassword,
          account.email,
          account.kdfConfig,
          resolveKdfSalt(undefined, account.kdfSaltB64),
        );
        let masterPasswordHash: string;
        try {
          masterPasswordHash = await deriveMasterPasswordHash(masterKey, request.masterPassword, 1);
        } finally {
          zeroize(masterKey);
        }

        const payload = {
          masterPasswordHash,
          // Legacy mirror = master wrapper; both wrappers replaced.
          kdfType: master.wrapped.kdfConfig.kdf,
          kdfIterations: master.wrapped.kdfConfig.kdfIterations,
          kdfMemory: master.wrapped.kdfConfig.kdfMemory,
          kdfParallelism: master.wrapped.kdfConfig.kdfParallelism,
          passcodeSalt: master.wrapped.saltB64,
          passcodeEncryptedSafeKey: master.wrapped.encryptedSafeKey,
          credentialType: "passphrase" as const,
          pinVerifierHash: master.verifierHash,
          wrappers: { master: master.payload, pin: pin.payload },
          ...(recWrapped
            ? {
                recoverySalt: recWrapped.saltB64,
                recoveryKdfIterations: recWrapped.iterations,
                recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
              }
            : {}),
        };
        // The recovery key has already unwrapped the safe key locally and
        // the master password hash authenticates the account to the server.
        // Backend state decides the endpoint: /recover only clears a
        // cooldown/recovery-required lockout; in the normal state the same
        // authenticated PIN reset must use PUT /passcode. If state changes
        // between the config read and submit, retry once on the other
        // endpoint based on the server's stable error code.
        const submit = (endpoint: "recover" | "passcode") =>
          deps.withValidAccessToken((url, token) =>
            endpoint === "recover"
              ? apiRecoverSafe(url, token, payload)
              : apiUpdateSafePasscode(url, token, { mode: "change", ...payload }),
          );
        const coolingDown = Boolean(cfg.lockedUntilMs && cfg.lockedUntilMs > Date.now());
        const primary = cfg.recoveryRequired || coolingDown ? "recover" : "passcode";
        let updatedCfg: SafeConfigDto;
        let usedEndpoint = primary;
        try {
          updatedCfg = await submit(primary);
        } catch (err) {
          const code = err instanceof ApiError ? err.code : undefined;
          if (primary === "recover" && code === "recovery_not_required") {
            usedEndpoint = "passcode";
            updatedCfg = await submit("passcode");
          } else if (
            primary === "passcode" &&
            (code === "safe_recovery_required" || code === "safe_cooldown_active")
          ) {
            usedEndpoint = "recover";
            updatedCfg = await submit("recover");
          } else {
            throw err;
          }
        }
        if (usedEndpoint === "passcode") {
          // PUT /passcode deliberately does not clear failed-attempt
          // counters. Prove the newly set PIN once so a successful
          // recovery-key + master-password reset also clears prior
          // sub-cooldown failures. The PIN is already changed, so a
          // failure here must not report the whole recovery as failed.
          try {
            const verifier = await deriveSafePinVerifier(
              request.newPin,
              pinWrapped.saltB64,
              pinWrapped.kdfConfig,
            );
            await deps.withValidAccessToken((url, token) =>
              apiVerifySafePin(url, token, verifier, "pin", "pin"),
            );
          } catch {
            // Best effort only; the next successful PIN unlock also resets.
          }
        }

        const autoLock = updatedCfg.autoLockMinutes ?? SAFE_DEFAULT_AUTO_LOCK_MINUTES;
        const expiresAtMs = await scheduleSafeAutoLock(autoLock);
        const secrets: SafeSessionSecrets = {
          safeKeyB64: bytesToBase64(safeKey.raw),
          unlockedAtMs: Date.now(),
          autoLockMinutes: autoLock,
          expiresAtMs,
        };
        await setSafeSessionSecrets(secrets);

        const nextLockout: SafeLockoutState = {
          failedAttempts: 0,
          lockedUntilMs: null,
          recoveryRequired: false,
          cachedRevisionDate: updatedCfg.revisionDate ?? null,
          cachedConfig: stripSafeConfigSecrets({
            ...updatedCfg,
            credentialType: parseSafeCredentialType(updatedCfg.credentialType) ?? "passphrase",
            hasMasterWrapper: true,
            hasPinWrapper: true,
          }),
          hasRecoveryConfig: Boolean(updatedCfg.recoveryEncryptedSafeKey),
        };
        await setLocalLockout(nextLockout);

        return {
          ok: true,
          data: {
            recoveryKey: rotated?.formatted ?? null,
            status: buildStatusResponse(nextLockout, secrets),
          },
        };
      } catch (err) {
        return { ok: false, error: localizedSafeError(err, language) };
      } finally {
        zeroize(safeKey.encKey, safeKey.macKey, safeKey.raw, rotated?.rawBytes);
      }
    }

    case "SAFE_CHANGE_PIN": {
      // Extension PIN management: add/change PIN wrapper only.
      // Master wrapper is preserved (created first if missing, using
      // the collected master password). Recovery-key rotation uses
      // the passcode endpoint with BOTH wrappers so neither secret
      // is revoked.
      const currentSecret = request.currentSecret ?? request.currentPin;
      const credentialType: SafeCredentialType = request.currentCredentialType ?? "pin";
      const newSecret = request.newSecret ?? request.newPin;
      validateSafeCredential(currentSecret, credentialType);
      validateSafePin(newSecret);
      const language = await getSafeUiLanguage();
      const vi = language === "vi";
      const { key: activeSafeKey } = await touchSafeSession();
      const lockout = await fetchAndMergeConfig(deps, true);
      const cfg = await fetchServerSafeConfig(deps);
      const currentWrapper =
        credentialType === "pin" ? cfg?.wrappers?.pin : cfg?.wrappers?.master;
      const useWrapper = currentWrapper
        ? credentialType === "pin"
          ? ("pin" as const)
          : ("master" as const)
        : null;
      const currentKdf = {
        kdf: currentWrapper?.kdfType ?? cfg?.kdfType ?? KdfType.Argon2id,
        kdfIterations: currentWrapper?.kdfIterations ?? cfg?.kdfIterations ?? 3,
        kdfMemory: currentWrapper?.kdfMemory ?? cfg?.kdfMemory ?? 64,
        kdfParallelism: currentWrapper?.kdfParallelism ?? cfg?.kdfParallelism ?? 4,
      };
      const currentSalt = currentWrapper?.salt ?? cfg?.passcodeSalt;
      if (cfg?.pinVerifierEnabled || useWrapper) {
        if (!currentSalt) {
          return { ok: false, error: vi ? "Không thể xác minh thông tin mở khóa hiện tại." : "Could not verify the current Vault+ credential." };
        }
        const verifier = await deriveSafePinVerifier(currentSecret, currentSalt, currentKdf, credentialType);
        let verifyRes;
        try {
          verifyRes = await deps.withValidAccessToken((url, token) =>
            apiVerifySafePin(url, token, verifier, credentialType, useWrapper ?? undefined),
          );
        } catch (err) {
          if (err instanceof ApiError && (err.status === 423 || err.status === 429)) {
            await fetchAndMergeConfig(deps, true);
            return { ok: false, error: err.message };
          }
          throw err;
        }
        if (!verifyRes.ok) {
          const failure = await applyServerPinFailure(lockout, verifyRes, credentialType, vi);
          return { ok: false, error: failure.message };
        }
      } else {
        if (!cfg?.passcodeEncryptedSafeKey || !cfg.passcodeSalt) {
          return { ok: false, error: vi ? "Không thể xác minh thông tin mở khóa hiện tại." : "Could not verify the current Vault+ credential." };
        }
        try {
          const verified = await unprotectSafeKeyWithCredential(
            cfg.passcodeEncryptedSafeKey,
            currentSecret,
            cfg.passcodeSalt,
            currentKdf,
            credentialType,
          );
          zeroize(verified.encKey, verified.macKey, verified.raw);
        } catch (err) {
          if (err instanceof MacVerificationError) {
            const failure = await handlePinFailure(deps, lockout, credentialType, vi);
            return { ok: false, error: failure.message };
          }
          throw err;
        }
      }

      const rotatedRecovery = request.rotateRecoveryKey ? generateRecoveryKey() : null;
      try {
        const pin = await makeWrapperPayload(activeSafeKey, newSecret, "pin");
        const masterPasswordHash = await masterPasswordHashFor(deps, request.masterPassword);
        if (!masterPasswordHash) return { ok: false, error: vi ? "Chưa đăng nhập." : "You are not signed in." };
        let updatedCfg: SafeConfigDto;
        if (rotatedRecovery) {
          const master = await makeWrapperPayload(activeSafeKey, request.masterPassword, "passphrase");
          const recWrapped = await protectSafeKeyWithRecoveryKey(activeSafeKey, rotatedRecovery.formatted);
          updatedCfg = await deps.withValidAccessToken((url, token) =>
            apiUpdateSafePasscode(url, token, {
              mode: "change",
              masterPasswordHash,
              kdfType: master.wrapped.kdfConfig.kdf,
              kdfIterations: master.wrapped.kdfConfig.kdfIterations,
              kdfMemory: master.wrapped.kdfConfig.kdfMemory,
              kdfParallelism: master.wrapped.kdfConfig.kdfParallelism,
              passcodeSalt: master.wrapped.saltB64,
              passcodeEncryptedSafeKey: master.wrapped.encryptedSafeKey,
              credentialType: "passphrase",
              pinVerifierHash: master.verifierHash,
              wrappers: { master: master.payload, pin: pin.payload },
              recoverySalt: recWrapped.saltB64,
              recoveryKdfIterations: recWrapped.iterations,
              recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
            }),
          );
        } else {
          if (!hasMasterWrapper(cfg)) {
            const master = await makeWrapperPayload(activeSafeKey, request.masterPassword, "passphrase");
            await deps.withValidAccessToken((url, token) =>
              apiPutSafeWrapper(url, token, "master", masterPasswordHash, master.payload),
            );
          }
          updatedCfg = await deps.withValidAccessToken((url, token) =>
            apiPutSafeWrapper(url, token, "pin", masterPasswordHash, pin.payload),
          );
        }
        await setLocalLockout({
          failedAttempts: 0,
          lockedUntilMs: null,
          recoveryRequired: false,
          cachedRevisionDate: updatedCfg.revisionDate ?? null,
          cachedConfig: stripSafeConfigSecrets({
            ...updatedCfg,
            credentialType:
              parseSafeCredentialType(updatedCfg.credentialType) ?? "passphrase",
            hasMasterWrapper: true,
            hasPinWrapper: true,
          }),
          hasRecoveryConfig: Boolean(updatedCfg.recoveryEncryptedSafeKey) || lockout.hasRecoveryConfig,
        });
        return {
          ok: true,
          data: { updated: true, recoveryKey: rotatedRecovery?.formatted ?? null },
        };
      } catch (err) {
        return { ok: false, error: localizedSafeError(err, language) };
      } finally {
        zeroize(activeSafeKey.encKey, activeSafeKey.macKey, activeSafeKey.raw, rotatedRecovery?.rawBytes);
      }
    }

    case "SAFE_REGENERATE_RECOVERY_KEY": {
      const language = await getSafeUiLanguage();
      const vi = language === "vi";
      const { key: activeSafeKey } = await touchSafeSession();
      const recovery = generateRecoveryKey();
      try {
        const recWrapped = await protectSafeKeyWithRecoveryKey(activeSafeKey, recovery.formatted);
        const masterPasswordHash = await masterPasswordHashFor(deps, request.masterPassword);
        if (!masterPasswordHash) return { ok: false, error: vi ? "Chưa đăng nhập." : "You are not signed in." };
        const updatedCfg = await deps.withValidAccessToken((url, token) =>
          apiUpdateSafeRecoveryKey(url, token, {
            masterPasswordHash,
            recoverySalt: recWrapped.saltB64,
            recoveryKdfIterations: recWrapped.iterations,
            recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
          }),
        );
        const lockout = await getLocalLockout();
        await setLocalLockout({
          ...lockout,
          cachedRevisionDate: updatedCfg.revisionDate ?? lockout.cachedRevisionDate,
          cachedConfig: stripSafeConfigSecrets(updatedCfg),
          hasRecoveryConfig: true,
        });
        return { ok: true, data: { updated: true, recoveryKey: recovery.formatted } };
      } catch (err) {
        return { ok: false, error: localizedSafeError(err, language) };
      } finally {
        zeroize(activeSafeKey.encKey, activeSafeKey.macKey, activeSafeKey.raw, recovery.rawBytes);
      }
    }

    case "SAFE_UPDATE_SETTINGS": {
      const { key, secrets } = await touchSafeSession();
      zeroize(key.encKey, key.macKey, key.raw);
      const res = await deps.withValidAccessToken((url, token) =>
        apiPatchSafeSettings(url, token, request.autoLockMinutes),
      );
      const expiresAtMs = await scheduleSafeAutoLock(res.autoLockMinutes);
      await setSafeSessionSecrets({
        ...secrets,
        autoLockMinutes: res.autoLockMinutes,
        expiresAtMs,
      });
      const local = await getLocalLockout();
      if (local.cachedConfig) {
        await setLocalLockout({
          ...local,
          cachedConfig: {
            ...local.cachedConfig,
            autoLockMinutes: res.autoLockMinutes,
          },
        });
      }
      return { ok: true, data: { autoLockMinutes: res.autoLockMinutes } };
    }

    case "SAFE_LOCK": {
      await clearSafeSession();
      return { ok: true, data: { locked: true } };
    }

    case "SAFE_LIST_ITEMS": {
      const { key } = await touchSafeSession();
      try {
        const rawItems = await deps.withValidAccessToken((url, token) =>
          apiListSafeItems(url, token),
        );
        const decrypted: DecryptedSafeItem[] = [];
        for (const item of rawItems) {
          try {
            const metadata = await decryptSafeMetadata(item.encryptedMetadata, key);
            decrypted.push({
              id: item.id,
              category: metadata.category ?? item.category,
              metadata,
              hasThumbnail: item.hasThumbnail,
              blobSizeBytes: item.blobSizeBytes,
              thumbSizeBytes: item.thumbSizeBytes,
              blobSha256: item.blobSha256,
              favorite: item.favorite,
              deletedAt: item.deletedAt,
              revisionDate: item.revisionDate,
              createdAt: item.createdAt,
              updatedAt: item.updatedAt,
            });
          } catch {
            // Skip unreadable entry cleanly
          }
        }
        return { ok: true, data: decrypted };
      } finally {
        zeroize(key.encKey, key.macKey, key.raw);
      }
    }

    case "SAFE_PREPARE_UPLOAD": {
      const { key } = await touchSafeSession();
      const fileKey = generateFileKey();
      const thumbKey = request.hasThumb ? generateFileKey() : null;
      const fileKeyB64 = bytesToBase64(fileKey);
      const thumbKeyB64 = thumbKey ? bytesToBase64(thumbKey) : null;
      zeroize(fileKey, thumbKey);

      const cleanFolder = request.folderName ? normalizeFolderName(request.folderName) : "";
      try {
        const encryptedMetadata = await encryptSafeMetadata(
          {
            v: 1,
            title: request.title.trim() || request.fileName,
            fileName: request.fileName,
            mimeType: request.mimeType,
            category: request.category,
            folderName: cleanFolder || null,
            notes: request.notes ?? null,
            fileKeyB64,
            thumbKeyB64,
            originalSize: request.originalSize,
            originalSha256: request.originalSha256,
            expiresAt: request.expiresAt ?? null,
          },
          key,
        );

        let resultPayload: SafePrepareUploadResult | null = null;
        await deps.withValidAccessToken(async (serverUrl, accessToken) => {
          const created = await apiCreateSafeItem(serverUrl, accessToken, {
            category: request.category,
            encryptedMetadata,
            favorite: request.favorite ?? false,
          });
          // M-EX-3: the UI never receives serverUrl/accessToken anymore —
          // the background performs the blob upload itself (SAFE_UPLOAD_BLOB).
          resultPayload = {
            itemId: created.id,
            fileKeyB64,
            thumbKeyB64,
          };
        });
        if (cleanFolder) {
          const existingFolders = await getSafeCustomFolders();
          await saveSafeCustomFolders([...existingFolders, cleanFolder]);
        }
        return { ok: true, data: resultPayload! };
      } finally {
        zeroize(key.encKey, key.macKey, key.raw);
      }
    }

    case "SAFE_UPLOAD_BLOB": {
      // M-EX-3: the UI encrypts the file locally (it holds the file key) and
      // hands the OVSF bytes to the background, which performs the fetch with
      // the Bearer token. The token never crosses into the popup context.
      const { key } = await touchSafeSession();
      zeroize(key.encKey, key.macKey, key.raw);
      const ovsfBytes = base64ToBytes(request.dataB64);
      try {
        const uploaded = await deps.withValidAccessToken((serverUrl, accessToken) =>
          apiUploadSafeBinary(serverUrl, accessToken, request.itemId, request.kind, ovsfBytes),
        );
        return { ok: true, data: uploaded };
      } finally {
        zeroize(ovsfBytes);
      }
    }

    case "SAFE_DOWNLOAD_BLOB": {
      // M-EX-3: the background downloads the encrypted blob with the Bearer
      // token AND decrypts it — the UI only ever receives plaintext bytes.
      const { key } = await touchSafeSession();
      try {
        const items = await deps.withValidAccessToken((url, token) =>
          apiListSafeItems(url, token),
        );
        const target = items.find((i) => i.id === request.id);
        if (!target) {
          return { ok: false, error: "Không tìm thấy tài liệu." };
        }
        const metadata = await decryptSafeMetadata(target.encryptedMetadata, key);
        const fileKeyB64 =
          request.kind === "thumbnail" ? metadata.thumbKeyB64 : metadata.fileKeyB64;
        if (!fileKeyB64) {
          return { ok: false, error: "Không tìm thấy khóa giải mã tài liệu." };
        }
        const encrypted = await deps.withValidAccessToken((url, token) =>
          apiDownloadSafeBinary(url, token, request.id, request.kind),
        );
        const fileKey = base64ToBytes(fileKeyB64);
        try {
          const ovsfKind = request.kind === "thumbnail" ? "thumb" : "blob";
          const plain = await decryptSafeFileBinary(encrypted, fileKey, request.id, ovsfKind);
          try {
            const result: SafeDownloadBlobResult = {
              dataB64: bytesToBase64(plain),
              mimeType:
                request.kind === "thumbnail"
                  ? "image/jpeg"
                  : metadata.mimeType || "application/octet-stream",
            };
            return { ok: true, data: result };
          } finally {
            zeroize(plain);
          }
        } finally {
          zeroize(fileKey);
        }
      } finally {
        zeroize(key.encKey, key.macKey, key.raw);
      }
    }

    case "SAFE_UPDATE_ITEM": {
      const { key } = await touchSafeSession();
      try {
        const items = await deps.withValidAccessToken((url, token) =>
          apiListSafeItems(url, token),
        );
        const target = items.find((i) => i.id === request.id);
        if (!target) {
          return { ok: false, error: "Không tìm thấy tài liệu." };
        }
        const existingMeta = await decryptSafeMetadata(target.encryptedMetadata, key);
        const nextFolderName =
          request.folderName === undefined
            ? existingMeta.folderName ?? null
            : request.folderName
              ? normalizeFolderName(request.folderName) || null
              : null;
        const encryptedMetadata = await encryptSafeMetadata(
          {
            ...existingMeta,
            title: request.title.trim() || existingMeta.fileName,
            category: request.category,
            folderName: nextFolderName,
            notes: request.notes ?? null,
            expiresAt: request.expiresAt ?? null,
          },
          key,
        );
        const updated = await deps.withValidAccessToken((url, token) =>
          apiUpdateSafeItem(url, token, request.id, {
            category: request.category,
            encryptedMetadata,
            favorite: request.favorite,
          }),
        );
        if (nextFolderName) {
          const existingFolders = await getSafeCustomFolders();
          await saveSafeCustomFolders([...existingFolders, nextFolderName]);
        }
        return { ok: true, data: updated };
      } finally {
        zeroize(key.encKey, key.macKey, key.raw);
      }
    }

    case "SAFE_DELETE_ITEM": {
      const { key } = await touchSafeSession();
      zeroize(key.encKey, key.macKey, key.raw);
      if (request.permanent) {
        await deps.withValidAccessToken((url, token) =>
          apiHardDeleteSafeItem(url, token, request.id),
        );
      } else {
        await deps.withValidAccessToken((url, token) =>
          apiSoftDeleteSafeItem(url, token, request.id),
        );
      }
      return { ok: true, data: { deleted: true } };
    }

    case "SAFE_RESTORE_ITEM": {
      const { key } = await touchSafeSession();
      zeroize(key.encKey, key.macKey, key.raw);
      const restored = await deps.withValidAccessToken((url, token) =>
        apiRestoreSafeItem(url, token, request.id),
      );
      return { ok: true, data: restored };
    }

    case "SAFE_LIST_FOLDERS": {
      const folders = await getSafeCustomFolders();
      return { ok: true, data: folders };
    }

    case "SAFE_CREATE_FOLDER": {
      const { key } = await touchSafeSession();
      zeroize(key.encKey, key.macKey, key.raw);
      const clean = normalizeFolderName(request.name);
      if (!clean) {
        return { ok: false, error: "Tên thư mục không được để trống." };
      }
      const existing = await getSafeCustomFolders();
      const updated = await saveSafeCustomFolders([...existing, clean]);
      return { ok: true, data: updated };
    }

    case "SAFE_RENAME_FOLDER": {
      const { key } = await touchSafeSession();
      try {
        const oldClean = normalizeFolderName(request.oldName);
        const newClean = normalizeFolderName(request.newName);
        if (!oldClean || !newClean) {
          return { ok: false, error: "Tên thư mục không hợp lệ." };
        }
        const rawItems = await deps.withValidAccessToken((url, token) =>
          apiListSafeItems(url, token),
        );
        let updatedCount = 0;
        for (const item of rawItems) {
          try {
            const meta = await decryptSafeMetadata(item.encryptedMetadata, key);
            if (meta.folderName?.trim().toLowerCase() === oldClean.toLowerCase()) {
              const encryptedMetadata = await encryptSafeMetadata(
                { ...meta, folderName: newClean },
                key,
              );
              await deps.withValidAccessToken((url, token) =>
                apiUpdateSafeItem(url, token, item.id, {
                  category: meta.category ?? item.category,
                  encryptedMetadata,
                  favorite: item.favorite,
                }),
              );
              updatedCount++;
            }
          } catch {
            // Skip unreadable item
          }
        }
        const existing = await getSafeCustomFolders();
        const filtered = existing.filter((f) => f.toLowerCase() !== oldClean.toLowerCase());
        const folders = await saveSafeCustomFolders([...filtered, newClean]);
        return { ok: true, data: { folders, updatedCount } };
      } finally {
        zeroize(key.encKey, key.macKey, key.raw);
      }
    }

    case "SAFE_DELETE_FOLDER": {
      const { key } = await touchSafeSession();
      try {
        const targetClean = normalizeFolderName(request.name);
        if (!targetClean) {
          return { ok: false, error: "Tên thư mục không hợp lệ." };
        }
        const rawItems = await deps.withValidAccessToken((url, token) =>
          apiListSafeItems(url, token),
        );
        let updatedCount = 0;
        for (const item of rawItems) {
          try {
            const meta = await decryptSafeMetadata(item.encryptedMetadata, key);
            if (meta.folderName?.trim().toLowerCase() === targetClean.toLowerCase()) {
              const encryptedMetadata = await encryptSafeMetadata(
                { ...meta, folderName: null },
                key,
              );
              await deps.withValidAccessToken((url, token) =>
                apiUpdateSafeItem(url, token, item.id, {
                  category: meta.category ?? item.category,
                  encryptedMetadata,
                  favorite: item.favorite,
                }),
              );
              updatedCount++;
            }
          } catch {
            // Skip unreadable item
          }
        }
        const existing = await getSafeCustomFolders();
        const folders = await saveSafeCustomFolders(
          existing.filter((f) => f.toLowerCase() !== targetClean.toLowerCase()),
        );
        return { ok: true, data: { folders, updatedCount } };
      } finally {
        zeroize(key.encKey, key.macKey, key.raw);
      }
    }

    case "SAFE_RESET": {
      const account = await deps.getAccount();
      if (!account) return { ok: false, error: "Chưa đăng nhập." };
      const masterKey = await deriveMasterKey(
        request.masterPassword,
        account.email,
        account.kdfConfig,
        resolveKdfSalt(undefined, account.kdfSaltB64),
      );
      let masterPasswordHash: string;
      try {
        masterPasswordHash = await deriveMasterPasswordHash(masterKey, request.masterPassword, 1);
      } finally {
        zeroize(masterKey);
      }
      await deps.withValidAccessToken((url, token) =>
        apiResetSafe(url, token, masterPasswordHash),
      );
      await clearSafeAllLocal();
      return { ok: true, data: { reset: true } };
    }
  }
}
