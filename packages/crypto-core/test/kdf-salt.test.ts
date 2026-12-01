import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import {
  deriveMasterKey,
  deriveMasterKeyWithRandomSalt,
  generateKdfSalt,
  parseKdfSaltB64,
} from "../src/kdf.js";
import { bytesToBase64, bytesToHex } from "../src/bytes.js";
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

  it("matches cross-platform randomKdfSalt vectors for Argon2id and PBKDF2", async () => {
    const vectorsPath = resolve(import.meta.dirname, "../../../spec/test-vectors.json");
    const v = (
      JSON.parse(readFileSync(vectorsPath, "utf8")) as {
        randomKdfSalt: {
          email: string;
          masterPassword: string;
          saltB64: string;
          argon2idIterations: number;
          argon2idMemoryMiB: number;
          argon2idParallelism: number;
          expectedArgon2idMasterKeyHex: string;
          pbkdf2Iterations: number;
          expectedPbkdf2MasterKeyHex: string;
        };
      }
    ).randomKdfSalt;

    const argonConfig = {
      kdf: KdfType.Argon2id,
      kdfIterations: v.argon2idIterations,
      kdfMemory: v.argon2idMemoryMiB,
      kdfParallelism: v.argon2idParallelism,
    };
    const saltBytes = parseKdfSaltB64(v.saltB64);
    const argonViaOverride = await deriveMasterKey(v.masterPassword, v.email, argonConfig, saltBytes);
    const argonViaHelper = await deriveMasterKeyWithRandomSalt(v.masterPassword, v.saltB64, argonConfig);
    expect(bytesToHex(argonViaOverride)).toBe(v.expectedArgon2idMasterKeyHex);
    expect(bytesToHex(argonViaHelper)).toBe(v.expectedArgon2idMasterKeyHex);

    const pbkdf2Config = {
      kdf: KdfType.PBKDF2_SHA256,
      kdfIterations: v.pbkdf2Iterations,
    };
    const pbkdf2ViaOverride = await deriveMasterKey(v.masterPassword, v.email, pbkdf2Config, saltBytes);
    const pbkdf2ViaHelper = await deriveMasterKeyWithRandomSalt(v.masterPassword, v.saltB64, pbkdf2Config);
    expect(bytesToHex(pbkdf2ViaOverride)).toBe(v.expectedPbkdf2MasterKeyHex);
    expect(bytesToHex(pbkdf2ViaHelper)).toBe(v.expectedPbkdf2MasterKeyHex);
  });
});
