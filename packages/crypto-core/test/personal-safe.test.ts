import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import {
  InvalidOvsfEnvelopeError,
  KdfType,
  MacVerificationError,
  OVSF_OVERHEAD_BYTES,
  SAFE_MAX_FILE_BYTES,
  base64ToBytes,
  bytesToBase64,
  bytesToHex,
  bytesToUtf8,
  decryptSafeFileBinary,
  decryptSafeMetadata,
  encryptSafeFileBinary,
  encryptSafeMetadata,
  formatRecoveryKey,
  generateFileKey,
  generateRecoveryKey,
  generateSafeKey,
  hexToBytes,
  parseRecoveryKey,
  parseSafeCredentialType,
  createEphemeralSafeKeySession,
  deriveSafePinVerifier,
  isSafeConfigCacheable,
  protectSafeKeyWithPassphrase,
  protectSafeKeyWithPin,
  protectSafeKeyWithRecoveryKey,
  sha256HexBytes,
  splitSymmetricKey,
  stripPasscodeWrappedKeyForCache,
  unprotectSafeKeyWithPassphrase,
  unprotectSafeKeyWithPin,
  unprotectSafeKeyWithRecoveryKey,
  utf8ToBytes,
  validateSafePassphrase,
  validateSafePin,
} from "../src/index.js";

const vectorsPath = resolve(import.meta.dirname, "../../../spec/test-vectors.json");

interface SafeTestVectors {
  personalSafe: {
    safeKeyHex: string;
    pinWrap: {
      pin: string;
      saltB64: string;
      ivHex: string;
      kdfType: KdfType;
      kdfIterations: number;
      kdfMemoryMiB: number;
      kdfParallelism: number;
      expectedEncryptedSafeKey: string;
      expectedVerifierB64: string;
      expectedVerifierHashHex: string;
    };
    recoveryKey: {
      rawHex: string;
      expectedFormatted: string;
      saltB64: string;
      ivHex: string;
      iterations: number;
      expectedEncryptedSafeKey: string;
    };
    ovsfBinary: {
      itemId: string;
      fileKeyHex: string;
      ivHex: string;
      plaintextUtf8: string;
      expectedBlobB64: string;
      expectedThumbB64: string;
    };
  };
}

function loadSafeVectors() {
  return (JSON.parse(readFileSync(vectorsPath, "utf8")) as SafeTestVectors).personalSafe;
}

describe("@openvault/crypto-core — Vault+ (Personal Safe)", () => {
  it("matches cross-platform PIN wrap/unwrap vector", async () => {
    const v = loadSafeVectors();
    const safeKey = splitSymmetricKey(hexToBytes(v.safeKeyHex));

    const protectedPin = await protectSafeKeyWithPin(
      safeKey,
      v.pinWrap.pin,
      {
        kdf: v.pinWrap.kdfType,
        kdfIterations: v.pinWrap.kdfIterations,
        kdfMemory: v.pinWrap.kdfMemoryMiB,
        kdfParallelism: v.pinWrap.kdfParallelism,
      },
      base64ToBytes(v.pinWrap.saltB64),
      hexToBytes(v.pinWrap.ivHex),
    );

    expect(protectedPin.encryptedSafeKey).toBe(v.pinWrap.expectedEncryptedSafeKey);

    const unwrapped = await unprotectSafeKeyWithPin(
      v.pinWrap.expectedEncryptedSafeKey,
      v.pinWrap.pin,
      v.pinWrap.saltB64,
      {
        kdf: v.pinWrap.kdfType,
        kdfIterations: v.pinWrap.kdfIterations,
        kdfMemory: v.pinWrap.kdfMemoryMiB,
        kdfParallelism: v.pinWrap.kdfParallelism,
      },
    );
    expect(bytesToHex(unwrapped.raw)).toBe(v.safeKeyHex);

    const verifier = await deriveSafePinVerifier(v.pinWrap.pin, v.pinWrap.saltB64, {
      kdf: v.pinWrap.kdfType,
      kdfIterations: v.pinWrap.kdfIterations,
      kdfMemory: v.pinWrap.kdfMemoryMiB,
      kdfParallelism: v.pinWrap.kdfParallelism,
    });
    expect(verifier).toBe(v.pinWrap.expectedVerifierB64);
    expect(await sha256HexBytes(utf8ToBytes(verifier))).toBe(v.pinWrap.expectedVerifierHashHex);

    await expect(
      unprotectSafeKeyWithPin(
        v.pinWrap.expectedEncryptedSafeKey,
        "000000",
        v.pinWrap.saltB64,
        {
          kdf: v.pinWrap.kdfType,
          kdfIterations: v.pinWrap.kdfIterations,
          kdfMemory: v.pinWrap.kdfMemoryMiB,
          kdfParallelism: v.pinWrap.kdfParallelism,
        },
      ),
    ).rejects.toThrow(MacVerificationError);
  });

  it("matches Crockford Base32 Recovery Key format, typo normalization, and PBKDF2 wrapping vector", async () => {
    const v = loadSafeVectors();
    const safeKey = splitSymmetricKey(hexToBytes(v.safeKeyHex));
    const rawRecovery = hexToBytes(v.recoveryKey.rawHex);

    const formatted = formatRecoveryKey(rawRecovery);
    expect(formatted).toBe(v.recoveryKey.expectedFormatted);

    // Lowercase + spaces + typo normalization (O->0, i/l->1)
    const messyInput = formatted
      .toLowerCase()
      .replace("0410", "o4io")
      .replace("6105", "6Lo5")
      .replace(/-/g, " ");
    expect(bytesToHex(parseRecoveryKey(messyInput))).toBe(v.recoveryKey.rawHex);

    const wrapped = await protectSafeKeyWithRecoveryKey(
      safeKey,
      formatted,
      v.recoveryKey.iterations,
      base64ToBytes(v.recoveryKey.saltB64),
      hexToBytes(v.recoveryKey.ivHex),
    );
    expect(wrapped.encryptedSafeKey).toBe(v.recoveryKey.expectedEncryptedSafeKey);

    const unwrapped = await unprotectSafeKeyWithRecoveryKey(
      v.recoveryKey.expectedEncryptedSafeKey,
      messyInput,
      v.recoveryKey.saltB64,
      v.recoveryKey.iterations,
    );
    expect(bytesToHex(unwrapped.raw)).toBe(v.safeKeyHex);

    const verifier = await deriveSafePinVerifier(v.pinWrap.pin, v.pinWrap.saltB64, {
      kdf: v.pinWrap.kdfType,
      kdfIterations: v.pinWrap.kdfIterations,
      kdfMemory: v.pinWrap.kdfMemoryMiB,
      kdfParallelism: v.pinWrap.kdfParallelism,
    });
    expect(verifier).toBe(v.pinWrap.expectedVerifierB64);
    expect(await sha256HexBytes(utf8ToBytes(verifier))).toBe(v.pinWrap.expectedVerifierHashHex);

    const wrongRecovery = generateRecoveryKey().formatted;
    await expect(
      unprotectSafeKeyWithRecoveryKey(
        v.recoveryKey.expectedEncryptedSafeKey,
        wrongRecovery,
        v.recoveryKey.saltB64,
        v.recoveryKey.iterations,
      ),
    ).rejects.toThrow(MacVerificationError);
  });

  it("matches OVSF v1 binary envelope vectors and enforces AAD & integrity checks", async () => {
    const v = loadSafeVectors().ovsfBinary;
    const fileKey = hexToBytes(v.fileKeyHex);
    const iv = hexToBytes(v.ivHex);
    const plain = utf8ToBytes(v.plaintextUtf8);

    const blobEnvelope = await encryptSafeFileBinary(plain, fileKey, v.itemId, "blob", iv);
    expect(bytesToBase64(blobEnvelope)).toBe(v.expectedBlobB64);
    expect(blobEnvelope.byteLength).toBe(plain.byteLength + OVSF_OVERHEAD_BYTES);

    const thumbEnvelope = await encryptSafeFileBinary(plain, fileKey, v.itemId, "thumb", iv);
    expect(bytesToBase64(thumbEnvelope)).toBe(v.expectedThumbB64);

    const decBlob = await decryptSafeFileBinary(blobEnvelope, fileKey, v.itemId, "blob");
    expect(bytesToUtf8(decBlob)).toBe(v.plaintextUtf8);

    const decThumb = await decryptSafeFileBinary(thumbEnvelope, fileKey, v.itemId, "thumb");
    expect(bytesToUtf8(decThumb)).toBe(v.plaintextUtf8);

    // Wrong AAD itemId or swapped kind must fail GCM verification
    await expect(
      decryptSafeFileBinary(blobEnvelope, fileKey, "00000000-0000-0000-0000-000000000000", "blob"),
    ).rejects.toThrow(MacVerificationError);
    await expect(
      decryptSafeFileBinary(blobEnvelope, fileKey, v.itemId, "thumb"),
    ).rejects.toThrow(MacVerificationError);

    // 1-bit tamper inside auth tag fails
    const tampered = new Uint8Array(blobEnvelope);
    const lastIdx = tampered.byteLength - 1;
    tampered[lastIdx] = (tampered[lastIdx] ?? 0) ^ 0x01;
    await expect(decryptSafeFileBinary(tampered, fileKey, v.itemId, "blob")).rejects.toThrow(
      MacVerificationError,
    );

    // Corrupt magic fails immediately
    const badMagic = new Uint8Array(blobEnvelope);
    badMagic[0] = 0x00;
    await expect(decryptSafeFileBinary(badMagic, fileKey, v.itemId, "blob")).rejects.toThrow(
      InvalidOvsfEnvelopeError,
    );
  });

  it("validates 6-digit PIN rules, metadata round-trip, and 5 MiB binary round-trip", async () => {
    expect(() => validateSafePin("123456")).not.toThrow();
    expect(() => validateSafePin("12345")).toThrow();
    expect(() => validateSafePin("12345a")).toThrow();
    expect(() => validateSafePin("1234567")).toThrow();

    const safeKey = generateSafeKey();
    const fileKey = generateFileKey();
    const itemId = "e2b7a980-4c11-4090-9f5c-3318b98a1122";

    // Full 5 MiB payload encrypt/decrypt
    const fiveMib = new Uint8Array(SAFE_MAX_FILE_BYTES);
    for (let i = 0; i < fiveMib.length; i += 4096) {
      fiveMib[i] = i & 0xff;
    }
    const sha = await sha256HexBytes(fiveMib);
    const env = await encryptSafeFileBinary(fiveMib, fileKey, itemId, "blob");
    expect(env.byteLength).toBe(SAFE_MAX_FILE_BYTES + OVSF_OVERHEAD_BYTES);
    const decrypted = await decryptSafeFileBinary(env, fileKey, itemId, "blob");
    expect(decrypted.byteLength).toBe(SAFE_MAX_FILE_BYTES);
    expect(await sha256HexBytes(decrypted)).toBe(sha);

    // Oversize > 5 MiB rejected
    await expect(
      encryptSafeFileBinary(new Uint8Array(SAFE_MAX_FILE_BYTES + 1), fileKey, itemId, "blob"),
    ).rejects.toThrow();

    // Metadata Type 2 round-trip
    const encMeta = await encryptSafeMetadata(
      {
        v: 1,
        title: "Căn cước công dân",
        fileName: "cccd.pdf",
        mimeType: "application/pdf",
        category: "id_card",
        notes: "Bản scan 2 mặt",
        fileKeyB64: bytesToBase64(fileKey),
        thumbKeyB64: null,
        originalSize: SAFE_MAX_FILE_BYTES,
        originalSha256: sha,
        expiresAt: "2035-08-19",
      },
      safeKey,
    );
    const decMeta = await decryptSafeMetadata(encMeta, safeKey);
    expect(decMeta.title).toBe("Căn cước công dân");
    expect(decMeta.category).toBe("id_card");
    expect(decMeta.originalSha256).toBe(sha);
    expect(decMeta.expiresAt).toBe("2035-08-19");
  });
});

describe("@openvault/crypto-core — Vault+ audit fixes 2026-11-29 (H-CR-2)", () => {
  it("H-CR-2: Vault+ passphrase wraps/unwraps the Safe key; short passphrases rejected", async () => {
    const safeKey = generateSafeKey();
    expect(() => validateSafePassphrase("short")).toThrow();
    expect(() => validateSafePassphrase("correct horse battery staple")).not.toThrow();

    const record = await protectSafeKeyWithPassphrase(safeKey, "correct horse battery staple");
    expect(record.encryptedSafeKey.startsWith("2.")).toBe(true);
    const recovered = await unprotectSafeKeyWithPassphrase(
      record.encryptedSafeKey,
      "correct horse battery staple",
      record.saltB64,
      record.kdfConfig,
    );
    expect(bytesToHex(recovered.raw)).toBe(bytesToHex(safeKey.raw));
    await expect(
      unprotectSafeKeyWithPassphrase(record.encryptedSafeKey, "wrong horse battery staple", record.saltB64, record.kdfConfig),
    ).rejects.toThrow(MacVerificationError);
    // A passphrase record cannot be opened with the PIN path (validation differs).
    await expect(
      unprotectSafeKeyWithPin(record.encryptedSafeKey, "correct horse battery staple", record.saltB64, record.kdfConfig),
    ).rejects.toThrow();
  });

  it("H-CR-2: cached safe configs must not contain the PIN-wrapped key; session is memory-only", async () => {
    const serverConfig = {
      passcodeEncryptedSafeKey: "2.xxxx|yyyy|zzzz",
      recoveryEncryptedSafeKey: "2.aaaa|bbbb|cccc",
      cooldownUntilMs: 0,
    };
    expect(isSafeConfigCacheable(serverConfig)).toBe(false);
    const cacheable = stripPasscodeWrappedKeyForCache(serverConfig);
    expect(cacheable.passcodeEncryptedSafeKey).toBeNull();
    expect(cacheable.recoveryEncryptedSafeKey).toBe("2.aaaa|bbbb|cccc");
    expect(isSafeConfigCacheable(cacheable)).toBe(true);
    // The server object itself is untouched.
    expect(serverConfig.passcodeEncryptedSafeKey).toBe("2.xxxx|yyyy|zzzz");

    const session = createEphemeralSafeKeySession(60_000);
    expect(session.get()).toBeNull();
    expect(session.isExpired()).toBe(true);
    const safeKey = generateSafeKey();
    session.set(safeKey);
    expect(session.isExpired()).toBe(false);
    expect(bytesToHex(session.get()!.raw)).toBe(bytesToHex(safeKey.raw));
    session.clear();
    expect(session.get()).toBeNull();
    // The session owns a copy: clearing it must NOT wipe the caller's key.
    expect(safeKey.raw.some((b) => b !== 0)).toBe(true);
    // Re-setting after clear works.
    session.set(safeKey);
    expect(bytesToHex(session.get()!.raw)).toBe(bytesToHex(safeKey.raw));
    session.clear();
  });
});

describe("@openvault/crypto-core — Vault+ PIN verifier (follow-up H-BE-4, spec §9.6)", () => {
  it("derives a deterministic verifier from PIN+salt+KDF; a wrong PIN gives a different verifier", async () => {
    const safeKey = generateSafeKey();
    const kdfConfig = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
    const wrapped = await protectSafeKeyWithPin(safeKey, "135790", kdfConfig);

    const verifier = await deriveSafePinVerifier("135790", wrapped.saltB64, wrapped.kdfConfig);
    expect(verifier).toMatch(/^[A-Za-z0-9+/]{43}=$/); // Base64 of 32 bytes
    const again = await deriveSafePinVerifier("135790", wrapped.saltB64, wrapped.kdfConfig);
    expect(again).toBe(verifier);

    const wrongPin = await deriveSafePinVerifier("135791", wrapped.saltB64, wrapped.kdfConfig);
    expect(wrongPin).not.toBe(verifier);
    const wrongSalt = await deriveSafePinVerifier(
      "135790",
      Buffer.from("different-salt!!").toString("base64"),
      wrapped.kdfConfig,
    );
    expect(wrongSalt).not.toBe(verifier);

    // The verifier proves the PIN, not the Safe key: wrapping a different
    // Safe key under the SAME PIN and SAME salt yields the same verifier.
    const fixedSalt = base64ToBytes(wrapped.saltB64);
    const otherKey = generateSafeKey();
    await protectSafeKeyWithPin(otherKey, "135790", kdfConfig, fixedSalt);
    const verifierSameSalt = await deriveSafePinVerifier(
      "135790",
      wrapped.saltB64,
      wrapped.kdfConfig,
    );
    expect(verifierSameSalt).toBe(verifier);
  });

  it("verifier works for the passphrase kind too, and rejects short PINs", async () => {
    const kdfConfig = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
    const record = await protectSafeKeyWithPassphrase(
      generateSafeKey(),
      "correct horse battery staple",
      kdfConfig,
    );
    const verifier = await deriveSafePinVerifier(
      "correct horse battery staple",
      record.saltB64,
      record.kdfConfig,
      "passphrase",
    );
    expect(verifier).toMatch(/^[A-Za-z0-9+/]{43}=$/);
    const wrong = await deriveSafePinVerifier(
      "wrong horse battery staple",
      record.saltB64,
      record.kdfConfig,
      "passphrase",
    );
    expect(wrong).not.toBe(verifier);
    await expect(
      deriveSafePinVerifier("123", record.saltB64, record.kdfConfig),
    ).rejects.toThrow();
  });

  it("credential type metadata parses strictly; unknown stays null", () => {
    expect(parseSafeCredentialType("pin")).toBe("pin");
    expect(parseSafeCredentialType("passphrase")).toBe("passphrase");
    expect(parseSafeCredentialType(null)).toBeNull();
    expect(parseSafeCredentialType(undefined)).toBeNull();
    expect(parseSafeCredentialType("master")).toBeNull();
    expect(parseSafeCredentialType("PIN")).toBeNull();
    expect(parseSafeCredentialType(6)).toBeNull();
  });
});
