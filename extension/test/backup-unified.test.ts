import { describe, expect, it } from "vitest";
import {
  DEFAULT_ARGON2ID_CONFIG,
  bytesToBase64,
  encryptClientBackup,
  generateUserSymmetricKey,
  isBinaryBackupEnvelope,
} from "@openvault/crypto-core";
import {
  buildExtensionBackupPayloadJson,
  sealUnifiedBinaryBackup,
  unsealUnifiedBackupForRestore,
} from "../src/shared/backup.js";

describe("extension unified OVBK:v1 backup & cross-format restore", () => {
  const account = {
    email: "backup@openvault.test",
    kdfConfig: DEFAULT_ARGON2ID_CONFIG,
    protectedKey: "2.fakeIv|fakeCt|fakeMac",
  };
  const folders = [{ id: "f1", name: "2.folderIv|folderCt|folderMac" }];
  const ciphers = [
    {
      id: "c1",
      folderId: "f1",
      type: 1 as const,
      name: "2.nameIv|nameCt|nameMac",
      favorite: false,
      reprompt: 0,
      login: {
        username: "2.uIv|uCt|uMac",
        password: "2.pIv|pCt|pMac",
        totp: null,
        uris: [],
      },
      fields: [],
      revisionDate: "2026-12-01T00:00:00.000Z",
      creationDate: "2026-12-01T00:00:00.000Z",
    },
  ];

  it("seals canonical OVBK:v1 binary envelope and restores it via Base64", async () => {
    const userKey = generateUserSymmetricKey();
    const userId = "user-backup-1";
    const sealed = await sealUnifiedBinaryBackup(account, folders, ciphers, userKey, userId);

    expect(isBinaryBackupEnvelope(sealed.envelope)).toBe(true);
    expect(sealed.fingerprintHex).toMatch(/^[0-9a-f]{64}$/);
    expect(sealed.cipherCount).toBe(1);

    const restored = await unsealUnifiedBackupForRestore(
      { envelopeB64: sealed.envelopeB64 },
      userKey,
      account.email,
      userId,
    );
    expect(restored.format).toBe("ovbk-binary-v1");
    expect(restored.folders).toHaveLength(1);
    expect(restored.ciphers).toHaveLength(1);
    expect(restored.ciphers[0]?.id).toBe("c1");
  });

  it("restores legacy .ovbk.json payloads passed as string or UTF-8 Base64", async () => {
    const userKey = generateUserSymmetricKey();
    const userId = "user-backup-2";
    const payloadJson = buildExtensionBackupPayloadJson(account, folders, ciphers);
    const legacyEnvelopeJson = await encryptClientBackup(payloadJson, userKey, account.email);

    const fromJson = await unsealUnifiedBackupForRestore(
      { envelopeJson: legacyEnvelopeJson },
      userKey,
      account.email,
      userId,
    );
    expect(fromJson.format).toBe("ovbk-json-v1");
    expect(fromJson.ciphers).toHaveLength(1);

    const b64OfJson = bytesToBase64(new TextEncoder().encode(legacyEnvelopeJson));
    const fromFileBytes = await unsealUnifiedBackupForRestore(
      { envelopeB64: b64OfJson },
      userKey,
      account.email,
      userId,
    );
    expect(fromFileBytes.format).toBe("ovbk-json-v1");
    expect(fromFileBytes.folders).toHaveLength(1);
  });

  it("restores backend-shaped openvault-zero-knowledge-snapshot wrapped in OVBK:v1", async () => {
    const userKey = generateUserSymmetricKey();
    const userId = "user-backup-3";
    const { encryptBackupPayload } = await import("@openvault/crypto-core");
    const { deriveVaultBackupKey } = await import("@openvault/crypto-core");
    const snapshotJson = JSON.stringify({
      schemaVersion: 2,
      format: "openvault-zero-knowledge-snapshot",
      userId,
      user: { id: userId, email: account.email },
      folders: [{ userId, id: "f1", name: "2.folder" }],
      ciphers: [{ userId, ...ciphers[0] }],
    });
    const key = await deriveVaultBackupKey(userKey);
    const envelope = await encryptBackupPayload(
      new TextEncoder().encode(snapshotJson),
      key,
      userId,
    );

    const restored = await unsealUnifiedBackupForRestore(
      { envelopeB64: bytesToBase64(envelope) },
      userKey,
      account.email,
      userId,
    );
    expect(restored.format).toBe("ovbk-binary-v1");
    expect(restored.folders).toHaveLength(1);
    expect(restored.ciphers).toHaveLength(1);
  });

  it("rejects mismatched account or userId", async () => {
    const userKey = generateUserSymmetricKey();
    const sealed = await sealUnifiedBinaryBackup(account, folders, ciphers, userKey, "u-owner");

    await expect(
      unsealUnifiedBackupForRestore(
        { envelopeB64: sealed.envelopeB64 },
        userKey,
        account.email,
        "u-other",
      ),
    ).rejects.toThrow();

    await expect(
      unsealUnifiedBackupForRestore(
        { envelopeB64: sealed.envelopeB64 },
        userKey,
        "other@openvault.test",
        "u-owner",
      ),
    ).rejects.toThrow();
  });
});
