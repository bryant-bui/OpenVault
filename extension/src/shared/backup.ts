import {
  base64ToBytes,
  bytesToBase64,
  decryptUnifiedBackup,
  encryptUnifiedBackup,
  type CipherPayload,
  type FolderPayload,
  type SymmetricKey,
} from "@openvault/crypto-core";
import type { StoredAccount } from "./types.js";

export const MAX_BACKUP_DECOMPRESSED_BYTES = 50 * 1024 * 1024;
export const MAX_BACKUP_IMPORT_ITEMS = 10_000;

export interface ParsedUnifiedBackupData {
  folders: { id?: string; name: string }[];
  ciphers: CipherPayload[];
}

/**
 * Serializes the unlocked account's encrypted folders and ciphers into the
 * standard OpenVault encrypted export payload wrapped inside `OVBK:v1`.
 */
export function buildExtensionBackupPayloadJson(
  account: Pick<StoredAccount, "email" | "kdfConfig" | "protectedKey">,
  folders: FolderPayload[],
  ciphers: CipherPayload[],
): string {
  return JSON.stringify({
    format: "openvault-encrypted-export",
    version: 1,
    exportedAt: new Date().toISOString(),
    email: account.email,
    kdf: account.kdfConfig,
    protectedKey: account.protectedKey,
    folders,
    ciphers,
  });
}

/**
 * Seals the vault export payload into the canonical `OVBK:v1` binary envelope
 * and encodes it as Base64 for MV3 runtime messaging.
 */
export async function sealUnifiedBinaryBackup(
  account: Pick<StoredAccount, "email" | "kdfConfig" | "protectedKey">,
  folders: FolderPayload[],
  ciphers: CipherPayload[],
  userKey: SymmetricKey,
  userId: string,
): Promise<{
  envelope: Uint8Array<ArrayBuffer>;
  envelopeB64: string;
  fingerprintHex: string;
  cipherCount: number;
}> {
  const payloadJson = buildExtensionBackupPayloadJson(account, folders, ciphers);
  const { envelope, fingerprintHex } = await encryptUnifiedBackup(payloadJson, userKey, userId);
  return {
    envelope,
    envelopeB64: bytesToBase64(envelope),
    fingerprintHex,
    cipherCount: ciphers.length,
  };
}

/**
 * Parses and validates decrypted inner backup JSON from either:
 * - Extension `"openvault-encrypted-export"` v1 payloads, or
 * - Backend `"openvault-zero-knowledge-snapshot"` v2 payloads.
 */
export function parseUnifiedBackupPayload(
  payloadJson: string,
  expectedEmail: string,
  expectedUserId: string,
): ParsedUnifiedBackupData {
  let inner: {
    format?: unknown;
    version?: unknown;
    schemaVersion?: unknown;
    email?: unknown;
    userId?: unknown;
    user?: { email?: unknown; id?: unknown };
    folders?: unknown;
    ciphers?: unknown;
  };
  try {
    inner = JSON.parse(payloadJson) as typeof inner;
  } catch {
    throw new Error("Bản sao lưu mã hoá không đọc được (nội dung hỏng).");
  }

  const normalizedExpectedEmail = expectedEmail.trim().toLowerCase();

  if (inner.format === "openvault-encrypted-export" && inner.version === 1) {
    const backupEmail = typeof inner.email === "string" ? inner.email.trim().toLowerCase() : "";
    if (backupEmail !== normalizedExpectedEmail) {
      throw new Error(
        "Bản sao lưu này thuộc về tài khoản khác — đăng nhập đúng tài khoản để khôi phục.",
      );
    }
  } else if (inner.format === "openvault-zero-knowledge-snapshot") {
    const snapUserId =
      typeof inner.userId === "string"
        ? inner.userId
        : typeof inner.user?.id === "string"
          ? inner.user.id
          : "";
    const snapEmail =
      typeof inner.user?.email === "string" ? inner.user.email.trim().toLowerCase() : "";
    const userMatches =
      (snapUserId.length > 0 && snapUserId === expectedUserId) ||
      (snapEmail.length > 0 && snapEmail === normalizedExpectedEmail);
    if (!userMatches) {
      throw new Error(
        "Bản sao lưu này thuộc về tài khoản khác — đăng nhập đúng tài khoản để khôi phục.",
      );
    }
  } else {
    throw new Error("Định dạng bản sao lưu không được hỗ trợ.");
  }

  if (!Array.isArray(inner.folders) || !Array.isArray(inner.ciphers)) {
    throw new Error("Bản sao lưu thiếu thư mục hoặc mục vault.");
  }
  if (inner.ciphers.length > MAX_BACKUP_IMPORT_ITEMS) {
    throw new Error("Bản sao lưu vượt quá 10.000 mục.");
  }

  return {
    folders: inner.folders as { id?: string; name: string }[],
    ciphers: inner.ciphers as CipherPayload[],
  };
}

/**
 * Unseals either a canonical `OVBK:v1` binary envelope (`envelopeB64`) or a
 * legacy `.ovbk.json` string (`envelopeJson`) and parses its folders/ciphers.
 */
export async function unsealUnifiedBackupForRestore(
  input: { envelopeB64?: string; envelopeJson?: string },
  userKey: SymmetricKey,
  expectedEmail: string,
  expectedUserId: string,
): Promise<ParsedUnifiedBackupData & { format: "ovbk-binary-v1" | "ovbk-json-v1" }> {
  let raw: Uint8Array | string;
  if (typeof input.envelopeB64 === "string" && input.envelopeB64.length > 0) {
    const bytes = base64ToBytes(input.envelopeB64);
    if (bytes.byteLength > MAX_BACKUP_DECOMPRESSED_BYTES) {
      throw new Error("Tệp sao lưu vượt quá 50 MB.");
    }
    raw = bytes;
  } else if (typeof input.envelopeJson === "string" && input.envelopeJson.length > 0) {
    if (input.envelopeJson.length > MAX_BACKUP_DECOMPRESSED_BYTES) {
      throw new Error("Tệp sao lưu vượt quá 50 MB.");
    }
    raw = input.envelopeJson;
  } else {
    throw new Error("Tệp sao lưu trống hoặc không hợp lệ.");
  }

  const decrypted = await decryptUnifiedBackup(raw, userKey, expectedUserId);
  const parsed = parseUnifiedBackupPayload(decrypted.payloadJson, expectedEmail, expectedUserId);
  return {
    ...parsed,
    format: decrypted.format,
  };
}
