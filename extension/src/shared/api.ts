import type {
  CipherPayload,
  EncryptedImportPayload,
  FolderPayload,
  KdfConfig,
  KdfType,
} from "@openvault/crypto-core";
import type { DeviceSessionInfo, R2BackupItem } from "./types.js";

export class ApiError extends Error {
  readonly status: number;
  readonly code?: string;
  constructor(status: number, message: string, code?: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
  }
}

export function normalizeServerUrl(url: string): string {
  const trimmed = url.trim().replace(/\/+$/, "");
  const withProto = /^https?:\/\//i.test(trimmed) ? trimmed : `https://${trimmed}`;
  // Validate URL format
  const parsed = new URL(withProto);
  // M-EX-5: refuse plaintext http:// for a real server — the Bearer token and
  // masterPasswordHash would travel unencrypted under MITM. Only loopback
  // (local development) is exempt.
  if (
    parsed.protocol === "http:" &&
    parsed.hostname !== "localhost" &&
    parsed.hostname !== "127.0.0.1"
  ) {
    throw new Error(
      "Máy chủ phải dùng HTTPS (chỉ cho phép http:// với localhost/127.0.0.1 để phát triển local).",
    );
  }
  return `${parsed.origin}${parsed.pathname.replace(/\/+$/, "")}`;
}

/** True when the URL would be rejected by normalizeServerUrl (M-EX-5). */
export function isInsecureServerUrl(url: string): boolean {
  try {
    normalizeServerUrl(url);
    return false;
  } catch {
    return true;
  }
}

export async function parseApiError(res: Response): Promise<ApiError> {
  try {
    const body = (await res.json()) as {
      message?: string;
      error_description?: string;
      error?: string;
      ErrorModel?: { Message?: string };
    };
    const code = typeof body.error === "string" ? body.error : undefined;
    return new ApiError(
      res.status,
      body.ErrorModel?.Message ??
        body.message ??
        body.error_description ??
        body.error ??
        `HTTP ${res.status}`,
      code,
    );
  } catch {
    return new ApiError(res.status, `HTTP ${res.status}`);
  }
}

export async function parseErrorMessage(res: Response): Promise<string> {
  return (await parseApiError(res)).message;
}

export async function requestJson<T>(
  serverUrl: string,
  path: string,
  init: RequestInit = {},
  accessToken?: string,
): Promise<T> {
  const headers = new Headers(init.headers);
  if (accessToken) {
    headers.set("Authorization", `Bearer ${accessToken}`);
  }
  if (init.body && !headers.has("Content-Type")) {
    headers.set("Content-Type", "application/json");
  }

  const res = await fetch(`${normalizeServerUrl(serverUrl)}${path}`, {
    ...init,
    headers,
  });

  if (!res.ok) {
    throw await parseApiError(res);
  }
  if (res.status === 204) {
    return undefined as T;
  }
  return (await res.json()) as T;
}

export interface TokenResponse {
  email?: string;
  username?: string | null;
  access_token: string;
  expires_in: number;
  token_type: string;
  refresh_token: string;
  Key: string;
  PrivateKey: string | null;
  Kdf: KdfType;
  KdfIterations: number;
  KdfMemory?: number | null;
  KdfParallelism?: number | null;
}

export interface SyncResponse {
  profile: {
    id: string;
    email: string;
    name: string | null;
    key: string;
    privateKey: string | null;
    premium: boolean;
  };
  folders: FolderPayload[];
  ciphers: CipherPayload[];
}

export interface PreloginResponse {
  kdf: KdfConfig;
  /**
   * L-CR-1 follow-up: per-account random KDF salt (Base64, 16 bytes),
   * returned by the server when it stores one. Absent for legacy accounts
   * and on servers that do not implement it yet (PR #1 backend) — the
   * client then falls back to the email-derived salt.
   */
  kdfSaltB64?: string;
  /**
   * True when the server implements random KDF salts, so a brand-new
   * account (no stored salt yet) may register with one. Absent/false on
   * PR #1 servers — see the wire contract in `kdf.ts`.
   */
  kdfSaltSupported?: boolean;
}

export async function apiPrelogin(serverUrl: string, email: string): Promise<PreloginResponse> {
  const data = await requestJson<{
    kdf?: KdfType;
    Kdf?: KdfType;
    kdfIterations?: number;
    KdfIterations?: number;
    kdfMemory?: number | null;
    KdfMemory?: number | null;
    kdfParallelism?: number | null;
    KdfParallelism?: number | null;
    kdfSalt?: string | null;
    kdfSaltSupported?: boolean | null;
  }>(serverUrl, "/identity/accounts/prelogin", {
    method: "POST",
    body: JSON.stringify({ email: email.trim().toLowerCase() }),
  });

  return {
    kdf: {
      kdf: data.kdf ?? data.Kdf ?? 1,
      kdfIterations: data.kdfIterations ?? data.KdfIterations ?? 3,
      kdfMemory: data.kdfMemory ?? data.KdfMemory ?? 64,
      kdfParallelism: data.kdfParallelism ?? data.KdfParallelism ?? 4,
    },
    kdfSaltB64: data.kdfSalt ?? undefined,
    kdfSaltSupported: data.kdfSaltSupported ?? undefined,
  };
}

export async function apiRegister(
  serverUrl: string,
  payload: {
    email: string;
    username?: string;
    name: string;
    masterPasswordHash: string;
    masterPasswordHint?: string;
    userSymmetricKey: string;
    kdf: KdfType;
    kdfIterations: number;
    kdfMemory?: number | null;
    kdfParallelism?: number | null;
    /**
     * L-CR-1 follow-up: random per-account KDF salt (Base64, 16 bytes).
     * Sent when the server advertised `kdfSaltSupported` at prelogin.
     * PR #1 servers ignore unknown fields (Zod strips them), so sending
     * it is safe — it simply takes effect once the backend stores it.
     */
    kdfSalt?: string;
    userAsymmetricKeys: { publicKey: string; encryptedPrivateKey: string };
  },
): Promise<{ id: string; email: string }> {
  return requestJson(serverUrl, "/identity/accounts/register/finish", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export async function apiSetRecoveryKit(
  serverUrl: string,
  accessToken: string,
  payload: {
    masterPasswordHash: string;
    recoveryEncryptedKey: string;
    recoverySalt: string;
    recoveryKdfIterations: number;
    recoveryVerifier: string;
  },
): Promise<{ ok: boolean; configured: boolean }> {
  return requestJson(serverUrl, "/api/accounts/recovery-kit", {
    method: "POST",
    body: JSON.stringify(payload),
  }, accessToken);
}

export interface RecoveryChallengeResponse {
  recoverySalt?: string | null;
  recoveryKdfIterations?: number | null;
  recoveryEncryptedKey?: string;
}

export async function apiRecoveryChallenge(
  serverUrl: string,
  email: string,
  recoveryVerifier?: string,
): Promise<RecoveryChallengeResponse> {
  return requestJson(serverUrl, "/api/accounts/recover/challenge", {
    method: "POST",
    body: JSON.stringify({
      email: email.trim().toLowerCase(),
      ...(recoveryVerifier ? { recoveryVerifier } : {}),
    }),
  });
}

export async function apiRecoverAccount(
  serverUrl: string,
  payload: {
    email: string;
    recoveryVerifier: string;
    newMasterPasswordHash: string;
    key: string;
    kdf: KdfType;
    kdfIterations: number;
    kdfMemory?: number | null;
    kdfParallelism?: number | null;
    kdfSalt?: string;
  },
): Promise<{ ok: boolean }> {
  return requestJson(serverUrl, "/api/accounts/recover", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export async function apiLoginPassword(
  serverUrl: string,
  email: string,
  masterPasswordHash: string,
  deviceIdentifier: string,
): Promise<TokenResponse> {
  const form = new URLSearchParams({
    grant_type: "password",
    username: email.trim().toLowerCase(),
    password: masterPasswordHash,
    scope: "api offline_access",
    client_id: "browser",
    deviceType: "2",
    deviceIdentifier,
    deviceName: "OpenVault Chrome Extension",
  });

  return requestJson<TokenResponse>(serverUrl, "/identity/connect/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: form.toString(),
  });
}

export async function apiRefreshToken(
  serverUrl: string,
  refreshToken: string,
): Promise<TokenResponse> {
  const form = new URLSearchParams({
    grant_type: "refresh_token",
    refresh_token: refreshToken,
    client_id: "browser",
  });

  return requestJson<TokenResponse>(serverUrl, "/identity/connect/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: form.toString(),
  });
}

export async function apiGetRevisionDate(serverUrl: string, accessToken: string): Promise<number> {
  return requestJson<number>(serverUrl, "/api/accounts/revision-date", { method: "GET" }, accessToken);
}

export async function apiSync(serverUrl: string, accessToken: string): Promise<SyncResponse> {
  return requestJson<SyncResponse>(serverUrl, "/api/sync", { method: "GET" }, accessToken);
}

export async function apiCreateCipher(
  serverUrl: string,
  accessToken: string,
  cipher: CipherPayload,
): Promise<CipherPayload> {
  return requestJson<CipherPayload>(
    serverUrl,
    "/api/ciphers",
    { method: "POST", body: JSON.stringify(cipher) },
    accessToken,
  );
}

export async function apiUpdateCipher(
  serverUrl: string,
  accessToken: string,
  id: string,
  cipher: CipherPayload,
): Promise<CipherPayload> {
  return requestJson<CipherPayload>(
    serverUrl,
    `/api/ciphers/${encodeURIComponent(id)}`,
    { method: "PUT", body: JSON.stringify(cipher) },
    accessToken,
  );
}

export async function apiSoftDeleteCipher(
  serverUrl: string,
  accessToken: string,
  id: string,
): Promise<void> {
  await requestJson<void>(
    serverUrl,
    `/api/ciphers/${encodeURIComponent(id)}/delete`,
    { method: "PUT" },
    accessToken,
  );
}

export async function apiRestoreCipher(
  serverUrl: string,
  accessToken: string,
  id: string,
): Promise<CipherPayload> {
  return requestJson<CipherPayload>(
    serverUrl,
    `/api/ciphers/${encodeURIComponent(id)}/restore`,
    { method: "PUT" },
    accessToken,
  );
}

export async function apiHardDeleteCipher(
  serverUrl: string,
  accessToken: string,
  id: string,
): Promise<void> {
  await requestJson<void>(
    serverUrl,
    `/api/ciphers/${encodeURIComponent(id)}`,
    { method: "DELETE" },
    accessToken,
  );
}

export async function apiCreateFolder(
  serverUrl: string,
  accessToken: string,
  nameEncrypted: string,
): Promise<FolderPayload> {
  return requestJson<FolderPayload>(
    serverUrl,
    "/api/folders",
    { method: "POST", body: JSON.stringify({ name: nameEncrypted }) },
    accessToken,
  );
}

export async function apiUpdateFolder(
  serverUrl: string,
  accessToken: string,
  id: string,
  nameEncrypted: string,
): Promise<FolderPayload> {
  return requestJson<FolderPayload>(
    serverUrl,
    `/api/folders/${encodeURIComponent(id)}`,
    { method: "PUT", body: JSON.stringify({ name: nameEncrypted }) },
    accessToken,
  );
}

export async function apiDeleteFolder(
  serverUrl: string,
  accessToken: string,
  id: string,
): Promise<void> {
  await requestJson<void>(
    serverUrl,
    `/api/folders/${encodeURIComponent(id)}`,
    { method: "DELETE" },
    accessToken,
  );
}

export async function apiImportVault(
  serverUrl: string,
  accessToken: string,
  payload: EncryptedImportPayload,
): Promise<{ importedFolders: number; importedCiphers: number }> {
  return requestJson(
    serverUrl,
    "/api/ciphers/import",
    { method: "POST", body: JSON.stringify(payload) },
    accessToken,
  );
}

export async function apiTriggerR2Backup(
  serverUrl: string,
  accessToken: string,
): Promise<{ key: string; sha256: string; cipherCount: number; bytes: number; createdAt: string }> {
  return requestJson(serverUrl, "/api/openvault/backup", { method: "POST" }, accessToken);
}

export async function apiListR2Backups(
  serverUrl: string,
  accessToken: string,
): Promise<{ backups: R2BackupItem[] }> {
  return requestJson(serverUrl, "/api/openvault/backups", { method: "GET" }, accessToken);
}

export async function apiDeleteR2Backup(
  serverUrl: string,
  accessToken: string,
  key: string,
): Promise<{ ok: boolean }> {
  return requestJson(
    serverUrl,
    "/api/openvault/backup/delete",
    { method: "POST", body: JSON.stringify({ key }) },
    accessToken,
  );
}

export async function apiListDevices(
  serverUrl: string,
  accessToken: string,
): Promise<{ data: Array<Omit<DeviceSessionInfo, "isCurrent">> }> {
  return requestJson(serverUrl, "/api/accounts/devices", { method: "GET" }, accessToken);
}

export async function apiRevokeDevice(
  serverUrl: string,
  accessToken: string,
  sessionId: string,
): Promise<{ ok: boolean; revokedSessionId: string }> {
  return requestJson(
    serverUrl,
    `/api/accounts/devices/${encodeURIComponent(sessionId)}`,
    { method: "DELETE" },
    accessToken,
  );
}

export async function apiUploadClientEncryptedBackup(
  serverUrl: string,
  accessToken: string,
  envelope: Uint8Array,
  keyFingerprintHex: string,
): Promise<{
  key: string;
  sha256: string;
  mode: "client-encrypted";
  keyFingerprint: string;
  bytes: number;
  createdAt: string;
}> {
  const bodyBytes = new Uint8Array(new ArrayBuffer(envelope.byteLength));
  bodyBytes.set(envelope);
  const res = await fetch(`${normalizeServerUrl(serverUrl)}/api/openvault/backups/upload`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/octet-stream",
      "X-Backup-Key-Fingerprint": keyFingerprintHex,
    },
    body: bodyBytes,
  });
  if (!res.ok) {
    throw await parseApiError(res);
  }
  return (await res.json()) as {
    key: string;
    sha256: string;
    mode: "client-encrypted";
    keyFingerprint: string;
    bytes: number;
    createdAt: string;
  };
}

export async function apiDownloadR2Backup(
  serverUrl: string,
  accessToken: string,
  key: string,
  masterPasswordHash: string,
): Promise<Uint8Array<ArrayBuffer>> {
  const res = await fetch(`${normalizeServerUrl(serverUrl)}/api/openvault/backup/download`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ key, masterPasswordHash }),
  });
  if (!res.ok) {
    throw await parseApiError(res);
  }
  return new Uint8Array(await res.arrayBuffer());
}

export async function apiLogout(
  serverUrl: string,
  accessToken: string,
  refreshToken: string,
  allDevices = false,
): Promise<void> {
  await requestJson<void>(
    serverUrl,
    "/api/accounts/logout",
    { method: "POST", body: JSON.stringify({ refreshToken, allDevices }) },
    accessToken,
  );
}


async function requestText(
  serverUrl: string,
  path: string,
  accessToken: string,
): Promise<string> {
  const res = await fetch(`${normalizeServerUrl(serverUrl)}${path}`, {
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  if (!res.ok) throw await parseApiError(res);
  return res.text();
}

/** HIBP k-anonymity proxy: only the 5-char SHA-1 prefix leaves the device. */
export function apiWatchtowerPwnedRange(
  serverUrl: string, accessToken: string, prefix5: string,
): Promise<string> {
  return requestText(serverUrl, `/api/watchtower/pwned-range/${prefix5}`, accessToken);
}

/** Generic public phishing list; matching happens locally in the extension. */
export function apiWatchtowerPhishingDomains(
  serverUrl: string, accessToken: string,
): Promise<string> {
  return requestText(serverUrl, "/api/watchtower/phishing-domains", accessToken);
}

export interface SecurityIndexResponse {
  twoFa?: Record<string, { methods?: string[]; doc?: string }>;
  passkeys?: Record<string, { passwordless?: string; mfa?: string; doc?: string }>;
}

export function apiSecurityIndex(
  serverUrl: string, accessToken: string,
): Promise<SecurityIndexResponse> {
  return requestJson<SecurityIndexResponse>(
    serverUrl, "/api/directories/security-index", {}, accessToken);
}
