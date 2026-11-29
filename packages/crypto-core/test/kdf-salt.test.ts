import { describe, expect, it } from "vitest";
import {
  deriveMasterKey,
  generateKdfSalt,
  parseKdfSaltB64,
} from "../src/kdf.js";
import { bytesToBase64 } from "../src/bytes.js";
import { KdfType } from "../src/types.js";

const CONFIG = {
  kdf: KdfType.PBKDF2_SHA256,
  kdfIterations: 600_000,
  kdfMemory: null,
  kdfParallelism: null,
};

describe("KDF salt: legacy email salt vs random per-account salt (L-CR-1)", () => {
  it("legacy derivation is deterministic and unchanged by the salt parameter", async () => {
    const a = await deriveMasterKey("correct horse battery staple", "User@Example.com", CONFIG);
    const b = await deriveMasterKey("correct horse battery staple", "user@example.com", CONFIG);
    expect(bytesToBase64(a)).toBe(bytesToBase64(b));
    expect(a.byteLength).toBe(32);
  });

  it("a random salt yields a different master key for the same email + password", async () => {
    const salt = generateKdfSalt();
    expect(salt.byteLength).toBe(16);
    const legacy = await deriveMasterKey("correct horse battery staple", "user@example.com", CONFIG);
    const salted = await deriveMasterKey(
      "correct horse battery staple",
      "user@example.com",
      CONFIG,
      salt,
    );
    expect(bytesToBase64(salted)).not.toBe(bytesToBase64(legacy));
    // Same salt round-trips through Base64 (the prelogin wire format).
    const again = await deriveMasterKey(
      "correct horse battery staple",
      "user@example.com",
      CONFIG,
      parseKdfSaltB64(bytesToBase64(salt)),
    );
    expect(bytesToBase64(again)).toBe(bytesToBase64(salted));
  });

  it("rejects a malformed salt from the wire", () => {
    expect(() => parseKdfSaltB64(bytesToBase64(new Uint8Array(8)))).toThrow(/16 bytes/);
    expect(() => parseKdfSaltB64("!!!not-base64!!!")).toThrow();
  });
});
