import { describe, expect, it } from "vitest";
import vectors from "../../../spec/test-vectors.json" with { type: "json" };
import {
  BACKUP_ENVELOPE_MAGIC,
  InvalidBackupEnvelopeError,
  MAX_BACKUP_PLAINTEXT_BYTES,
  backupKeyFingerprintHex,
  bytesToBase64,
  bytesToHex,
  decryptBackupPayload,
  deriveBackupKeyFromPassphrase,
  deriveVaultBackupKey,
  encryptBackupPayload,
  generateBackupKey,
  generateBackupPassphraseSaltB64,
  hexToBytes,
  isBinaryBackupEnvelope,
  utf8ToBytes,
  bytesToUtf8,
} from "../src/index.js";

describe("@openvault/crypto-core — Client-encrypted backups (follow-up H-BE-2, spec §9.7)", () => {
  it("encrypts/decrypts an OV BK v1 envelope round-trip with a random backup key", async () => {
    const key = generateBackupKey();
    expect(key.byteLength).toBe(32);
    const userId = "user-123";
    const plaintext = utf8ToBytes(JSON.stringify({ schemaVersion: 2, ciphers: [] }));
    const envelope = await encryptBackupPayload(plaintext, key, userId);

    expect(envelope[0]).toBe(BACKUP_ENVELOPE_MAGIC[0]);
    expect(envelope[1]).toBe(BACKUP_ENVELOPE_MAGIC[1]);
    expect(envelope[2]).toBe(BACKUP_ENVELOPE_MAGIC[2]);
    expect(envelope[3]).toBe(BACKUP_ENVELOPE_MAGIC[3]);
    expect(envelope[4]).toBe(1); // version
    expect(envelope[5]).toBe(1); // suite AES-256-GCM
    expect(envelope.byteLength).toBe(plaintext.byteLength + 34);

    const decrypted = await decryptBackupPayload(envelope, key, userId);
    expect(bytesToUtf8(decrypted)).toBe(bytesToUtf8(plaintext));
  });

  it("rejects a wrong backup key, a wrong userId (AAD), and tampered bytes", async () => {
    const key = generateBackupKey();
    const otherKey = generateBackupKey();
    const userId = "user-123";
    const envelope = await encryptBackupPayload(utf8ToBytes("secret snapshot"), key, userId);

    await expect(decryptBackupPayload(envelope, otherKey, userId)).rejects.toThrow(
      InvalidBackupEnvelopeError,
    );
    await expect(decryptBackupPayload(envelope, key, "user-456")).rejects.toThrow(
      InvalidBackupEnvelopeError,
    );

    const tampered = new Uint8Array(envelope);
    tampered[tampered.length - 1] = (tampered[tampered.length - 1]! + 1) % 256;
    await expect(decryptBackupPayload(tampered, key, userId)).rejects.toThrow(
      InvalidBackupEnvelopeError,
    );

    const badMagic = new Uint8Array(envelope);
    badMagic[0] = 0x58; // 'X'
    await expect(decryptBackupPayload(badMagic, key, userId)).rejects.toThrow(
      InvalidBackupEnvelopeError,
    );
  });

  it("derives a backup key from a passphrase + salt and fingerprints it stably", async () => {
    const saltB64 = generateBackupPassphraseSaltB64();
    const keyA = await deriveBackupKeyFromPassphrase("correct horse battery staple", saltB64);
    const keyB = await deriveBackupKeyFromPassphrase("correct horse battery staple", saltB64);
    expect(Buffer.from(keyA).toString("hex")).toBe(Buffer.from(keyB).toString("hex"));

    const otherSalt = generateBackupPassphraseSaltB64();
    const keyC = await deriveBackupKeyFromPassphrase("correct horse battery staple", otherSalt);
    expect(Buffer.from(keyA).toString("hex")).not.toBe(Buffer.from(keyC).toString("hex"));

    const fpA = await backupKeyFingerprintHex(keyA);
    const fpB = await backupKeyFingerprintHex(keyB);
    expect(fpA).toBe(fpB);
    expect(fpA).toMatch(/^[0-9a-f]{64}$/);
    expect(fpA).not.toBe(await backupKeyFingerprintHex(keyC));

    // Fingerprint identifies the key; the passphrase-derived key also round-trips.
    const envelope = await encryptBackupPayload(utf8ToBytes("passphrase-backed"), keyA, "u1");
    expect(bytesToUtf8(await decryptBackupPayload(envelope, keyB, "u1"))).toBe(
      "passphrase-backed",
    );
    await expect(deriveBackupKeyFromPassphrase("short", saltB64)).rejects.toThrow();
  });

  it("rejects oversized plaintext instead of encrypting it", async () => {
    const key = generateBackupKey();
    const tooBig = new Uint8Array(MAX_BACKUP_PLAINTEXT_BYTES + 1);
    await expect(encryptBackupPayload(tooBig, key, "u1")).rejects.toThrow(/exceeds maximum/);
  });

  it("matches the cross-platform ovbkBinary test vector in spec/test-vectors.json", async () => {
    const v = vectors.ovbkBinary;
    const encKey = hexToBytes(v.userKeyEncHex);
    const userKey = {
      encKey,
      macKey: new Uint8Array(32),
      raw: new Uint8Array(64),
    };
    const derivedKey = await deriveVaultBackupKey(userKey);
    expect(bytesToHex(derivedKey)).toBe(v.expectedVaultBackupKeyHex);
    expect(await backupKeyFingerprintHex(derivedKey)).toBe(v.expectedKeyFingerprintHex);

    const envelope = await encryptBackupPayload(
      utf8ToBytes(v.plaintextUtf8),
      derivedKey,
      v.userId,
      hexToBytes(v.ivHex),
    );
    expect(isBinaryBackupEnvelope(envelope)).toBe(true);
    expect(bytesToBase64(envelope)).toBe(v.expectedEnvelopeB64);

    const decrypted = await decryptBackupPayload(envelope, derivedKey, v.userId);
    expect(bytesToUtf8(decrypted)).toBe(v.plaintextUtf8);
  });
});
