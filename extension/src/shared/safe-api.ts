import type { SafeCredentialType, SafeDocumentCategory } from "@openvault/crypto-core";
import { normalizeServerUrl, parseApiError, requestJson } from "./api.js";
import type { SafeConfigDto, SafeItemDto, SafeWrapperPayload } from "./safe-types.js";

export async function apiGetSafeConfig(
  serverUrl: string,
  accessToken: string,
): Promise<SafeConfigDto> {
  return requestJson<SafeConfigDto>(
    serverUrl,
    "/api/openvault/safe/config",
    { method: "GET" },
    accessToken,
  );
}

export async function apiSetupSafe(
  serverUrl: string,
  accessToken: string,
  payload: {
    kdfType: number;
    kdfIterations: number;
    kdfMemory?: number | null;
    kdfParallelism?: number | null;
    passcodeSalt: string;
    passcodeEncryptedSafeKey: string;
    credentialType?: SafeCredentialType;
    pinVerifierHash?: string;
    wrappers?: { master?: SafeWrapperPayload; pin?: SafeWrapperPayload };
    masterPasswordHash?: string;
    recoverySalt: string;
    recoveryKdfIterations: number;
    recoveryEncryptedSafeKey: string;
    autoLockMinutes?: number;
  },
): Promise<SafeConfigDto> {
  return requestJson<SafeConfigDto>(
    serverUrl,
    "/api/openvault/safe/setup",
    { method: "POST", body: JSON.stringify(payload) },
    accessToken,
  );
}

export async function apiReportSafeUnlockAttempt(
  serverUrl: string,
  accessToken: string,
  success: boolean,
): Promise<{
  ok: boolean;
  failedAttempts: number;
  lockedUntilMs: number | null;
  recoveryRequired: boolean;
}> {
  return requestJson(
    serverUrl,
    "/api/openvault/safe/unlock-attempt",
    { method: "POST", body: JSON.stringify({ success }) },
    accessToken,
  );
}

export async function apiVerifySafePin(
  serverUrl: string,
  accessToken: string,
  verifier: string,
  credentialType?: SafeCredentialType,
  wrapper?: "master" | "pin",
): Promise<{
  ok: boolean;
  failedAttempts: number;
  lockedUntilMs: number | null;
  recoveryRequired: boolean;
  passcodeEncryptedSafeKey?: string;
  passcodeSalt?: string;
  encryptedSafeKey?: string;
  salt?: string;
  credentialType?: SafeCredentialType | null;
}> {
  return requestJson(
    serverUrl,
    "/api/openvault/safe/unlock-attempt",
    {
      method: "POST",
      // credentialType only backfills a still-unknown legacy type
      // after the verifier proves the secret (see backend).
      body: JSON.stringify({
        verifier,
        ...(credentialType ? { credentialType } : {}),
        ...(wrapper ? { wrapper } : {}),
      }),
    },
    accessToken,
  );
}

export async function apiPutSafeWrapper(
  serverUrl: string,
  accessToken: string,
  kind: "master" | "pin",
  masterPasswordHash: string,
  wrapper: SafeWrapperPayload,
): Promise<SafeConfigDto> {
  return requestJson<SafeConfigDto>(
    serverUrl,
    `/api/openvault/safe/wrappers/${kind}`,
    {
      method: "PUT",
      body: JSON.stringify({ masterPasswordHash, wrapper }),
    },
    accessToken,
  );
}

export async function apiDeleteSafePinWrapper(
  serverUrl: string,
  accessToken: string,
  masterPasswordHash: string,
): Promise<{ ok: boolean; hasPinWrapper: boolean }> {
  return requestJson(
    serverUrl,
    "/api/openvault/safe/wrappers/pin",
    { method: "DELETE", body: JSON.stringify({ masterPasswordHash }) },
    accessToken,
  );
}

export async function apiUpdateSafePasscode(
  serverUrl: string,
  accessToken: string,
  payload: {
    mode: "change" | "recovery";
    // H-BE-3: backend requires re-auth with the CURRENT master password
    // hash for passcode changes. `mode: "recovery"` is rejected server-side
    // (400 use_recovery_endpoint) — use apiRecoverSafe instead.
    masterPasswordHash: string;
    kdfType: number;
    kdfIterations: number;
    kdfMemory?: number | null;
    kdfParallelism?: number | null;
    passcodeSalt: string;
    passcodeEncryptedSafeKey: string;
    credentialType?: SafeCredentialType;
    pinVerifierHash?: string;
    wrappers?: { master?: SafeWrapperPayload; pin?: SafeWrapperPayload };
    recoverySalt?: string;
    recoveryKdfIterations?: number;
    recoveryEncryptedSafeKey?: string;
  },
): Promise<SafeConfigDto> {
  return requestJson<SafeConfigDto>(
    serverUrl,
    "/api/openvault/safe/passcode",
    { method: "PUT", body: JSON.stringify(payload) },
    accessToken,
  );
}

// H-BE-3: separate recovery endpoint for cooldown / recovery-required
// states. It is the only endpoint allowed to clear the Safe lockout
// counters, and only after master-password re-auth. In the normal state,
// recovery-key PIN reset uses apiUpdateSafePasscode instead.
export async function apiRecoverSafe(
  serverUrl: string,
  accessToken: string,
  payload: {
    masterPasswordHash: string;
    kdfType: number;
    kdfIterations: number;
    kdfMemory?: number | null;
    kdfParallelism?: number | null;
    passcodeSalt: string;
    passcodeEncryptedSafeKey: string;
    credentialType?: SafeCredentialType;
    pinVerifierHash?: string;
    wrappers?: { master?: SafeWrapperPayload; pin?: SafeWrapperPayload };
    recoverySalt?: string;
    recoveryKdfIterations?: number;
    recoveryEncryptedSafeKey?: string;
  },
): Promise<SafeConfigDto> {
  return requestJson<SafeConfigDto>(
    serverUrl,
    "/api/openvault/safe/recover",
    { method: "POST", body: JSON.stringify(payload) },
    accessToken,
  );
}

export async function apiPatchSafeSettings(
  serverUrl: string,
  accessToken: string,
  autoLockMinutes: number,
): Promise<{ ok: boolean; autoLockMinutes: number; revisionDate: string }> {
  return requestJson(
    serverUrl,
    "/api/openvault/safe/settings",
    { method: "PATCH", body: JSON.stringify({ autoLockMinutes }) },
    accessToken,
  );
}

export async function apiListSafeItems(
  serverUrl: string,
  accessToken: string,
): Promise<SafeItemDto[]> {
  const res = await requestJson<{ items: SafeItemDto[] }>(
    serverUrl,
    "/api/openvault/safe/items",
    { method: "GET" },
    accessToken,
  );
  return res.items ?? [];
}

export async function apiCreateSafeItem(
  serverUrl: string,
  accessToken: string,
  payload: {
    category: SafeDocumentCategory;
    encryptedMetadata: string;
    favorite?: boolean;
  },
): Promise<{ id: string; revisionDate: string }> {
  return requestJson(
    serverUrl,
    "/api/openvault/safe/items",
    { method: "POST", body: JSON.stringify(payload) },
    accessToken,
  );
}

export async function apiUploadSafeBinary(
  serverUrl: string,
  accessToken: string,
  itemId: string,
  kind: "blob" | "thumbnail",
  ovsfBytes: Uint8Array,
): Promise<SafeItemDto | { ok: boolean }> {
  const path =
    kind === "thumbnail"
      ? `/api/openvault/safe/items/${encodeURIComponent(itemId)}/thumbnail`
      : `/api/openvault/safe/items/${encodeURIComponent(itemId)}/blob`;

  const buf = new Uint8Array(ovsfBytes);
  const res = await fetch(`${normalizeServerUrl(serverUrl)}${path}`, {
    method: "PUT",
    headers: {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/octet-stream",
    },
    body: buf.buffer,
  });
  if (!res.ok) {
    throw await parseApiError(res);
  }
  return (await res.json()) as SafeItemDto | { ok: boolean };
}

export async function apiDownloadSafeBinary(
  serverUrl: string,
  accessToken: string,
  itemId: string,
  kind: "blob" | "thumbnail",
  signal?: AbortSignal,
): Promise<Uint8Array<ArrayBuffer>> {
  const path =
    kind === "thumbnail"
      ? `/api/openvault/safe/items/${encodeURIComponent(itemId)}/thumbnail`
      : `/api/openvault/safe/items/${encodeURIComponent(itemId)}/blob`;

  const res = await fetch(`${normalizeServerUrl(serverUrl)}${path}`, {
    method: "GET",
    headers: {
      Authorization: `Bearer ${accessToken}`,
    },
    signal,
  });
  if (!res.ok) {
    throw await parseApiError(res);
  }
  return new Uint8Array(await res.arrayBuffer());
}

export async function apiUpdateSafeItem(
  serverUrl: string,
  accessToken: string,
  id: string,
  payload: {
    category?: SafeDocumentCategory;
    encryptedMetadata?: string;
    favorite?: boolean;
  },
): Promise<SafeItemDto> {
  return requestJson<SafeItemDto>(
    serverUrl,
    `/api/openvault/safe/items/${encodeURIComponent(id)}`,
    { method: "PUT", body: JSON.stringify(payload) },
    accessToken,
  );
}

export async function apiSoftDeleteSafeItem(
  serverUrl: string,
  accessToken: string,
  id: string,
): Promise<void> {
  await requestJson<void>(
    serverUrl,
    `/api/openvault/safe/items/${encodeURIComponent(id)}/delete`,
    { method: "PUT" },
    accessToken,
  );
}

export async function apiRestoreSafeItem(
  serverUrl: string,
  accessToken: string,
  id: string,
): Promise<SafeItemDto> {
  return requestJson<SafeItemDto>(
    serverUrl,
    `/api/openvault/safe/items/${encodeURIComponent(id)}/restore`,
    { method: "PUT" },
    accessToken,
  );
}

export async function apiHardDeleteSafeItem(
  serverUrl: string,
  accessToken: string,
  id: string,
): Promise<void> {
  await requestJson<void>(
    serverUrl,
    `/api/openvault/safe/items/${encodeURIComponent(id)}`,
    { method: "DELETE" },
    accessToken,
  );
}

export async function apiResetSafe(
  serverUrl: string,
  accessToken: string,
  masterPasswordHash: string,
): Promise<void> {
  await requestJson<void>(
    serverUrl,
    "/api/openvault/safe/reset",
    { method: "DELETE", body: JSON.stringify({ masterPasswordHash }) },
    accessToken,
  );
}

export async function apiUpdateSafeRecoveryKey(
  serverUrl: string,
  accessToken: string,
  payload: {
    masterPasswordHash: string;
    recoverySalt: string;
    recoveryKdfIterations: number;
    recoveryEncryptedSafeKey: string;
  },
): Promise<SafeConfigDto> {
  return requestJson<SafeConfigDto>(
    serverUrl,
    "/api/openvault/safe/recovery-key",
    { method: "PUT", body: JSON.stringify(payload) },
    accessToken,
  );
}
