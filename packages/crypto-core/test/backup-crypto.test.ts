import { describe, expect, it } from "vitest";
import {
  decryptClientBackup,
  encryptClientBackup,
  isClientEncryptedBackup,
} from "../src/backup-crypto.js";
import { generateUserSymmetricKey } from "../src/cipher-string.js";

const INNER = JSON.stringify({
  format: "openvault-encrypted-export",
  version: 1,
  exportedAt: "2026-11-29T00:00:00.000Z",
  email: "test@example.com",
  kdf: { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 },
  protectedKey: "2.fakeIv|fakeCt|fakeMac",
  folders: [],
  ciphers: [],
});

describe("client-encrypted backup (H-BE-2 follow-up)", () => {
  it("round-trips the inner export and hides its plaintext in the envelope", async () => {
    const userKey = generateUserSymmetricKey();
    const envelope = await encryptClientBackup(INNER, userKey, "test@example.com");

    // The envelope must not leak the payload: no cipher text, no protected key.
    expect(envelope).not.toContain("openvault-encrypted-export");
    expect(envelope).not.toContain("fakeCt");
    expect(envelope).not.toContain("protectedKey");
    expect(isClientEncryptedBackup(envelope)).toBe(true);
    expect(isClientEncryptedBackup(INNER)).toBe(false);
    expect(isClientEncryptedBackup("not json")).toBe(false);

    const out = await decryptClientBackup(envelope, userKey);
    expect(out.email).toBe("test@example.com");
    expect(out.payloadJson).toBe(INNER);
  });

  it("produces a fresh backup key per backup (same input, different envelope)", async () => {
    const userKey = generateUserSymmetricKey();
    const a = await encryptClientBackup(INNER, userKey, "test@example.com");
    const b = await encryptClientBackup(INNER, userKey, "test@example.com");
    expect(a).not.toBe(b);
    // Both still decrypt.
    expect((await decryptClientBackup(a, userKey)).payloadJson).toBe(INNER);
    expect((await decryptClientBackup(b, userKey)).payloadJson).toBe(INNER);
  });

  it("fails closed on a tampered ciphertext", async () => {
    const userKey = generateUserSymmetricKey();
    const envelope = JSON.parse(await encryptClientBackup(INNER, userKey, "test@example.com"));
    // Flip one character inside the Base64 ciphertext.
    const ct: string = envelope.ciphertextB64;
    envelope.ciphertextB64 = (ct[0] === "A" ? "B" : "A") + ct.slice(1);
    await expect(decryptClientBackup(JSON.stringify(envelope), userKey)).rejects.toThrow(
      /tampered|authentication/i,
    );
  });

  it("fails closed with a different vault key", async () => {
    const userKey = generateUserSymmetricKey();
    const otherKey = generateUserSymmetricKey();
    const envelope = await encryptClientBackup(INNER, userKey, "test@example.com");
    await expect(decryptClientBackup(envelope, otherKey)).rejects.toThrow();
  });

  it("rejects non-envelope input", async () => {
    const userKey = generateUserSymmetricKey();
    await expect(decryptClientBackup(INNER, userKey)).rejects.toThrow(/unsupported format/);
    await expect(decryptClientBackup("{{{", userKey)).rejects.toThrow(/not valid JSON/);
  });
});
