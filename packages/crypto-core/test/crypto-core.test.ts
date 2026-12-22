import crypto from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import zlib from "node:zlib";
import { describe, expect, it } from "vitest";
import {
  CipherType,
  DEFAULT_ARGON2ID_CONFIG,
  DEFAULT_PBKDF2_CONFIG,
  FieldType,
  InvalidCipherStringError,
  KdfType,
  MacVerificationError,
  base64ToBytes,
  bytesToBase64,
  bytesToHex,
  createPasskeyCredential,
  decryptBytes,
  decryptBytesAuto,
  decryptBytesWithAad,
  decryptCipher,
  decryptCipherWithAad,
  decryptFolder,
  decryptString,
  deriveMasterKey,
  deriveMasterKeyWithRandomSalt,
  deriveMasterPasswordHash,
  encryptBytes,
  encryptBytesWithAad,
  encryptCipher,
  encryptCipherWithAad,
  encryptFolder,
  encryptString,
  estimatePassphraseEntropyBits,
  estimatePasswordStrength,
  extractVaultTextFromZip,
  generateKdfSaltB64,
  generatePassphrase,
  generatePassphraseWithEntropy,
  generatePassword,
  generateProtectedRsaKeyPair,
  generateTotp,
  generateUserSymmetricKey,
  hexToBytes,
  hkdfExpandSha256,
  isLegacyPinRecord,
  p1363ToDer,
  parseTotpInput,
  parseUniversalVaultImport,
  prepareBitwardenImport,
  prepareUniversalVaultImport,
  protectSymmetricKey,
  protectUserKeyWithPin,
  signPasskeyAssertion,
  splitSymmetricKey,
  stretchMasterKey,
  unprotectSymmetricKey,
  unprotectUserKeyWithPin,
  utf8ToBytes,
  validateKdfConfig,
  validateNewAccountKdfConfig,
  validatePin,
  withUpdatedPasskeyCounter,
  assessPinStrength,
  buildCipherAad,
  PASSPHRASE_WORDLIST_SIZE,
  PASSPHRASE_DEFAULT_WORD_COUNT,
} from "../src/index.js";

const vectorsPath = resolve(import.meta.dirname, "../../../spec/test-vectors.json");

interface TestVectors {
  pbkdf2: {
    email: string;
    masterPassword: string;
    iterations: number;
    expectedMasterKeyHex: string;
    expectedMasterPasswordHashB64: string;
    expectedLocalMasterPasswordHashB64: string;
    expectedStretchedEncKeyHex: string;
    expectedStretchedMacKeyHex: string;
  };
  argon2id: {
    email: string;
    masterPassword: string;
    iterations: number;
    memoryMiB: number;
    parallelism: number;
    expectedSaltHex: string;
    expectedMasterKeyHex: string;
    expectedMasterPasswordHashB64: string;
  };
  cipherStringType2: {
    encKeyHex: string;
    macKeyHex: string;
    ivHex: string;
    plaintext: string;
    expectedCipherString: string;
  };
  totpRfc6238: {
    secretBase32: string;
    digits: number;
    period: number;
    algorithm: "SHA1" | "SHA256" | "SHA512";
    cases: { unixSeconds: number; expectedCode: string }[];
  }[];
}

function loadVectors(): TestVectors {
  return JSON.parse(readFileSync(vectorsPath, "utf8")) as TestVectors;
}

describe("@openvault/crypto-core — Cross-Platform Spec Test Vectors", () => {
  it("matches Bitwarden PBKDF2-SHA256, MasterPasswordHash, and raw HKDF-Expand vectors", async () => {
    const v = loadVectors().pbkdf2;

    const masterKey = await deriveMasterKey(v.masterPassword, v.email, {
      kdf: KdfType.PBKDF2_SHA256,
      kdfIterations: v.iterations,
    });
    expect(bytesToHex(masterKey)).toBe(v.expectedMasterKeyHex);

    // Independently cross-check against Node.js native OpenSSL crypto
    const nodeMasterKey = crypto.pbkdf2Sync(
      v.masterPassword,
      v.email.trim().toLowerCase(),
      v.iterations,
      32,
      "sha256",
    );
    expect(bytesToHex(masterKey)).toBe(nodeMasterKey.toString("hex"));

    const mpHash = await deriveMasterPasswordHash(masterKey, v.masterPassword, 1);
    expect(mpHash).toBe(v.expectedMasterPasswordHashB64);

    const localHash = await deriveMasterPasswordHash(masterKey, v.masterPassword, 2);
    expect(localHash).toBe(v.expectedLocalMasterPasswordHashB64);

    const stretched = await stretchMasterKey(masterKey);
    expect(bytesToHex(stretched.encKey)).toBe(v.expectedStretchedEncKeyHex);
    expect(bytesToHex(stretched.macKey)).toBe(v.expectedStretchedMacKeyHex);

    // Independently verify raw HKDF-Expand (no extract!) via Node HMAC
    const expectedEnc = crypto
      .createHmac("sha256", nodeMasterKey)
      .update(Buffer.concat([Buffer.from("enc", "utf8"), Buffer.from([1])]))
      .digest("hex");
    const expectedMac = crypto
      .createHmac("sha256", nodeMasterKey)
      .update(Buffer.concat([Buffer.from("mac", "utf8"), Buffer.from([1])]))
      .digest("hex");
    expect(bytesToHex(stretched.encKey)).toBe(expectedEnc);
    expect(bytesToHex(stretched.macKey)).toBe(expectedMac);
  });

  it("matches Bitwarden Argon2id vector with SHA-256(lowercase(email)) salt", async () => {
    const v = loadVectors().argon2id;

    const saltHex = crypto
      .createHash("sha256")
      .update(v.email.trim().toLowerCase(), "utf8")
      .digest("hex");
    expect(saltHex).toBe(v.expectedSaltHex);

    const masterKey = await deriveMasterKey(v.masterPassword, v.email, {
      kdf: KdfType.Argon2id,
      kdfIterations: v.iterations,
      kdfMemory: v.memoryMiB,
      kdfParallelism: v.parallelism,
    });
    expect(bytesToHex(masterKey)).toBe(v.expectedMasterKeyHex);

    const mpHash = await deriveMasterPasswordHash(masterKey, v.masterPassword, 1);
    expect(mpHash).toBe(v.expectedMasterPasswordHashB64);
  });

  it("matches Bitwarden CipherString Type 2 (2.iv|ct|mac) vector and rejects tampering", async () => {
    const v = loadVectors().cipherStringType2;
    const rawKey = new Uint8Array(64);
    rawKey.set(hexToBytes(v.encKeyHex), 0);
    rawKey.set(hexToBytes(v.macKeyHex), 32);
    const symKey = splitSymmetricKey(rawKey);
    const iv = hexToBytes(v.ivHex);

    const encrypted = await encryptString(v.plaintext, symKey, iv);
    expect(encrypted).toBe(v.expectedCipherString);

    const decrypted = await decryptString(encrypted, symKey);
    expect(decrypted).toBe(v.plaintext);

    // Tamper 1 bit in ciphertext -> MUST throw MacVerificationError before AES decrypt
    const [prefixAndIv, ctB64, macB64] = encrypted.split("|") as [string, string, string];
    const ctBytes = base64ToBytes(ctB64);
    ctBytes[0] = (ctBytes[0] ?? 0) ^ 0x01;
    const tamperedCt = `${prefixAndIv}|${bytesToBase64(ctBytes)}|${macB64}`;
    await expect(decryptString(tamperedCt, symKey)).rejects.toThrow(MacVerificationError);

    // Tamper 1 bit in MAC -> MUST throw MacVerificationError
    const macBytes = base64ToBytes(macB64);
    macBytes[31] = (macBytes[31] ?? 0) ^ 0x80;
    const tamperedMac = `${prefixAndIv}|${ctB64}|${bytesToBase64(macBytes)}`;
    await expect(decryptString(tamperedMac, symKey)).rejects.toThrow(MacVerificationError);

    // Reject unsupported encryption type
    await expect(decryptString("0.AAAA|BBBB", symKey)).rejects.toThrow(InvalidCipherStringError);
  });

  it("matches official RFC 6238 TOTP test vectors (SHA1, SHA256, SHA512)", async () => {
    const groups = loadVectors().totpRfc6238;
    for (const group of groups) {
      const uri = `otpauth://totp/OpenVault:test?secret=${group.secretBase32}&algorithm=${group.algorithm}&digits=${group.digits}&period=${group.period}`;
      for (const tc of group.cases) {
        const res = await generateTotp(uri, tc.unixSeconds * 1000);
        expect(res.code).toBe(tc.expectedCode);
      }
    }
  });
});

describe("@openvault/crypto-core — Vault, RSA, Generator, Passkey", () => {
  it("protects & unprotects user symmetric key and generates RSA-2048 keypair", async () => {
    const masterKey = await deriveMasterKey("SuperSecret!2026", "User@OpenVault.io", {
      kdf: KdfType.PBKDF2_SHA256,
      kdfIterations: 100_000,
    });
    const stretched = await stretchMasterKey(masterKey);
    const userKey = generateUserSymmetricKey();

    const protectedKey = await protectSymmetricKey(userKey, stretched);
    expect(protectedKey.startsWith("2.")).toBe(true);

    const recovered = await unprotectSymmetricKey(protectedKey, stretched);
    expect(bytesToHex(recovered.raw)).toBe(bytesToHex(userKey.raw));

    const rsa = await generateProtectedRsaKeyPair(userKey);
    expect(rsa.publicKey.length).toBeGreaterThan(200);
    expect(rsa.encryptedPrivateKey.startsWith("2.")).toBe(true);
    const decryptedPkcs8 = await decryptBytes(rsa.encryptedPrivateKey, userKey);
    expect(decryptedPkcs8.byteLength).toBeGreaterThan(1000);
  });

  it("encrypts and decrypts complete Login cipher with TOTP, Passkey, and Custom Fields", async () => {
    const userKey = generateUserSymmetricKey();
    const passkey = await createPasskeyCredential({
      rpId: "github.com",
      rpName: "GitHub",
      userHandle: utf8ToBytes("user-handle-123"),
      userName: "alex@example.com",
      userDisplayName: "Alex",
    });

    const plainCipher = {
      type: CipherType.Login,
      name: "GitHub Personal",
      notes: "Recovery codes saved offline",
      favorite: true,
      login: {
        uris: [{ uri: "https://github.com/login", match: null }],
        username: "alex@example.com",
        password: "Tr0ub4dor&3!Complex",
        totp: "otpauth://totp/GitHub:alex?secret=JBSWY3DPEHPK3PXP&issuer=GitHub",
        fido2Credentials: [passkey.credential],
      },
      fields: [{ name: "PIN", value: "9182", type: FieldType.Hidden }],
    };

    const encrypted = await encryptCipher(plainCipher, userKey);
    expect(encrypted.name.startsWith("2.")).toBe(true);
    expect(encrypted.login?.password?.startsWith("2.")).toBe(true);
    expect(encrypted.login?.totp?.startsWith("2.")).toBe(true);
    expect(encrypted.login?.fido2Credentials?.[0]?.keyValue.startsWith("2.")).toBe(true);
    // Ensure plaintext never leaks into encrypted fields
    expect(JSON.stringify(encrypted)).not.toContain("Tr0ub4dor");
    expect(JSON.stringify(encrypted)).not.toContain("JBSWY3DPEHPK3PXP");

    const decrypted = await decryptCipher(encrypted, userKey);
    expect(decrypted.name).toBe(plainCipher.name);
    expect(decrypted.login?.password).toBe(plainCipher.login.password);
    expect(decrypted.login?.totp).toBe(plainCipher.login.totp);
    expect(decrypted.login?.fido2Credentials?.[0]?.keyValue).toBe(passkey.credential.keyValue);
    expect(decrypted.fields?.[0]?.value).toBe("9182");

    // Verify WebAuthn assertion signature with Node's ECDSA SPKI verifier!
    const clientDataJson = utf8ToBytes(
      JSON.stringify({
        type: "webauthn.get",
        challenge: "dGVzdC1jaGFsbGVuZ2U",
        origin: "https://github.com",
      }),
    );
    const assertion = await signPasskeyAssertion(
      decrypted.login!.fido2Credentials![0]!,
      clientDataJson,
    );
    const clientDataHash = crypto.createHash("sha256").update(clientDataJson).digest();
    const signedData = Buffer.concat([Buffer.from(assertion.authenticatorData), clientDataHash]);
    const pubKeyObj = crypto.createPublicKey({
      key: Buffer.from(passkey.publicKeySpki),
      format: "der",
      type: "spki",
    });
    const verified = crypto.verify(
      "sha256",
      signedData,
      pubKeyObj,
      Buffer.from(assertion.signatureDer),
    );
    expect(verified).toBe(true);
  });

  it("encrypts/decrypts folders and prepares Bitwarden JSON import", async () => {
    const userKey = generateUserSymmetricKey();
    const encFolder = await encryptFolder({ name: "Banking" }, userKey);
    expect(encFolder.name.startsWith("2.")).toBe(true);
    expect((await decryptFolder(encFolder, userKey)).name).toBe("Banking");

    const payload = await prepareBitwardenImport(
      {
        encrypted: false,
        folders: [{ id: "f-1", name: "Work" }],
        items: [
          {
            id: "old-id",
            folderId: "f-1",
            type: CipherType.Login,
            name: "Cloudflare",
            login: { username: "me@example.com", password: "pw" },
          },
        ],
      },
      userKey,
    );
    expect(payload.folders).toHaveLength(1);
    expect(payload.ciphers).toHaveLength(1);
    expect(payload.folderRelationships).toEqual([{ key: 0, value: 0 }]);
    expect(payload.ciphers[0]!.name.startsWith("2.")).toBe(true);
  });

  it("generates unbiased passwords, parses TOTP inputs, validates defaults, and converts P1363 to DER", async () => {
    expect(DEFAULT_PBKDF2_CONFIG.kdfIterations).toBe(600_000);
    expect(DEFAULT_ARGON2ID_CONFIG.kdfMemory).toBe(64);

    const pw = generatePassword({
      length: 24,
      lowercase: true,
      uppercase: true,
      digits: true,
      symbols: true,
      avoidAmbiguous: true,
    });
    expect(pw).toHaveLength(24);
    expect(/[lIO01]/.test(pw)).toBe(false);
    expect(estimatePasswordStrength(pw).score).toBe(4);

    const phrase = generatePassphrase({ wordCount: 4, separator: "-", capitalize: true, includeNumber: true });
    expect(phrase.split("-")).toHaveLength(4);
    expect(/\d{2}/.test(phrase)).toBe(true);

    const parsed = parseTotpInput("JBSW Y3DP EHPK 3PXP");
    expect(parsed.algorithm).toBe("SHA-1");
    expect(parsed.digits).toBe(6);

    // P1363 leading high-bit padding check (0x80 -> must prefix 0x00 in ASN.1 INTEGER)
    const rawSig = new Uint8Array(64).fill(0x80);
    const der = p1363ToDer(rawSig);
    expect(der[0]).toBe(0x30);
    expect(der[2]).toBe(0x02);
    expect(der[3]).toBe(33);
    expect(der[4]).toBe(0x00);

    // HKDF-Expand 64-byte multi-block sanity check
    const okm = await hkdfExpandSha256(new Uint8Array(32).fill(7), utf8ToBytes("multi"), 64);
    expect(okm.byteLength).toBe(64);
  });

  it("imports Proton Pass data.json (login + TOTP + passkey + card + note), Proton Pass CSV, and DEFLATE ZIP", async () => {
    const userKey = generateUserSymmetricKey();

    // 1. Proton Pass data.json
    const protonJson = JSON.stringify({
      version: "1.43.0",
      vaults: {
        "vault-personal": {
          name: "Personal",
          items: [
            {
              itemId: "i1",
              state: 1,
              pinned: true,
              data: {
                type: "login",
                metadata: { name: "GitHub", note: "Main dev account" },
                content: {
                  itemEmail: "me@example.com",
                  itemUsername: "testuser",
                  password: "ProtonSecret!99",
                  urls: ["https://github.com/login"],
                  totpUri: "otpauth://totp/GitHub:alex?secret=JBSWY3DPEHPK3PXP&issuer=GitHub",
                  passkeys: [
                    {
                      credentialId: "cred-123",
                      domain: "github.com",
                      rpName: "GitHub",
                      userName: "testuser",
                      content: "MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQg",
                      createTime: 1719000000,
                    },
                  ],
                },
                extraFields: [{ fieldName: "Recovery", type: "hidden", data: { content: "ABC-123" } }],
              },
            },
            {
              itemId: "i2",
              state: 1,
              data: {
                type: "creditCard",
                metadata: { name: "Visa Personal" },
                content: {
                  cardholderName: "ALEX MORGAN",
                  number: "4111222233334444",
                  verificationNumber: "321",
                  expirationDate: "12/28",
                  pin: "9988",
                },
              },
            },
            {
              itemId: "i3",
              state: 2, // Trashed -> must be skipped
              data: { type: "note", metadata: { name: "Deleted Note", note: "skip me" }, content: {} },
            },
          ],
        },
      },
    });

    const prepared = await prepareUniversalVaultImport(protonJson, userKey);
    expect(prepared.format).toBe("proton-pass-json");
    expect(prepared.skippedCount).toBe(1);
    expect(prepared.payload.folders).toHaveLength(1);
    expect(prepared.payload.ciphers).toHaveLength(2);
    expect(prepared.payload.folderRelationships).toEqual([
      { key: 0, value: 0 },
      { key: 1, value: 0 },
    ]);

    const decLogin = await decryptCipher(prepared.payload.ciphers[0]!, userKey);
    expect(decLogin.name).toBe("GitHub");
    expect(decLogin.favorite).toBe(true);
    expect(decLogin.login?.username).toBe("testuser");
    expect(decLogin.login?.password).toBe("ProtonSecret!99");
    expect(decLogin.login?.totp).toContain("JBSWY3DPEHPK3PXP");
    expect(decLogin.login?.fido2Credentials?.[0]?.rpId).toBe("github.com");
    expect(decLogin.fields?.find((f) => f.name === "Email")?.value).toBe("me@example.com");

    const decCard = await decryptCipher(prepared.payload.ciphers[1]!, userKey);
    expect(decCard.type).toBe(CipherType.Card);
    expect(decCard.card?.expMonth).toBe("12");
    expect(decCard.card?.expYear).toBe("2028");
    expect(decCard.fields?.find((f) => f.name === "PIN")?.value).toBe("9988");

    // 2. Proton Pass CSV with multiline note and BOM
    const csv = `\uFEFFtype,name,url,email,username,password,note,totp,createTime,modifyTime,vault\r\nlogin,Cloudflare,https://dash.cloudflare.com,alex@example.com,,CfPass#2026,"Line 1\nLine ""2""",JBSWY3DPEHPK3PXP,1700000000,1700000000,Personal\r\nnote,Backup Codes,,,,"" ,"Code A\nCode B",,1700000000,1700000000,Personal`;
    const parsedCsv = parseUniversalVaultImport(csv);
    expect(parsedCsv.format).toBe("proton-pass-csv");
    expect(parsedCsv.exportData.folders).toHaveLength(1);
    expect(parsedCsv.exportData.items).toHaveLength(2);
    expect(parsedCsv.exportData.items![0]!.login?.username).toBe("alex@example.com");
    expect(parsedCsv.exportData.items![0]!.notes).toBe('Line 1\nLine "2"');
    expect(parsedCsv.exportData.items![1]!.type).toBe(CipherType.SecureNote);

    // 3. Real DEFLATE-compressed ZIP archive containing `Proton Pass/data.json`
    const entryName = Buffer.from("Proton Pass/data.json", "utf8");
    const rawData = Buffer.from(protonJson, "utf8");
    const deflated = zlib.deflateRawSync(rawData);

    const lh = Buffer.alloc(30 + entryName.length);
    lh.writeUInt32LE(0x04034b50, 0);
    lh.writeUInt16LE(20, 4);
    lh.writeUInt16LE(8, 8); // DEFLATE
    lh.writeUInt32LE(deflated.length, 18);
    lh.writeUInt32LE(rawData.length, 22);
    lh.writeUInt16LE(entryName.length, 26);
    entryName.copy(lh, 30);

    const cdOffset = lh.length + deflated.length;
    const cd = Buffer.alloc(46 + entryName.length);
    cd.writeUInt32LE(0x02014b50, 0);
    cd.writeUInt16LE(20, 4);
    cd.writeUInt16LE(20, 6);
    cd.writeUInt16LE(8, 10); // DEFLATE
    cd.writeUInt32LE(deflated.length, 20);
    cd.writeUInt32LE(rawData.length, 24);
    cd.writeUInt16LE(entryName.length, 28);
    cd.writeUInt32LE(0, 42);
    entryName.copy(cd, 46);

    const eocd = Buffer.alloc(22);
    eocd.writeUInt32LE(0x06054b50, 0);
    eocd.writeUInt16LE(1, 8);
    eocd.writeUInt16LE(1, 10);
    eocd.writeUInt32LE(cd.length, 12);
    eocd.writeUInt32LE(cdOffset, 16);

    const zipBytes = Buffer.concat([lh, deflated, cd, eocd]);
    const extracted = await extractVaultTextFromZip(new Uint8Array(zipBytes));
    expect(extracted.filename).toBe("Proton Pass/data.json");
    expect(JSON.parse(extracted.text).version).toBe("1.43.0");
  });

  it("wraps and unwraps UserSymmetricKey with Zero-Knowledge PIN and rejects wrong PIN", async () => {
    const userKey = generateUserSymmetricKey();
    const record = await protectUserKeyWithPin(userKey, "246810", 100_000);
    expect(record.protectedKey.startsWith("2.")).toBe(true);

    const recovered = await unprotectUserKeyWithPin(record, "246810");
    expect(bytesToHex(recovered.raw)).toBe(bytesToHex(userKey.raw));

    await expect(unprotectUserKeyWithPin(record, "999999")).rejects.toThrow(MacVerificationError);
  });
});

describe("@openvault/crypto-core — Audit fixes 2026-11-29 (H-CR-1/2, M-CR-1..4, L-CR-2..6)", () => {
  it("H-CR-1: PIN minimum is 6, new records are Argon2id v2, v1 PBKDF2 still verifies", async () => {
    expect(() => validatePin("1234")).toThrow();
    expect(() => validatePin("12345")).toThrow();
    expect(() => validatePin("123456")).not.toThrow();
    expect(assessPinStrength("123456").entropyBits).toBeCloseTo(19.9, 0);
    expect(assessPinStrength("123456").warning.length).toBeGreaterThan(0);

    const userKey = generateUserSymmetricKey();
    // Default: v2 Argon2id record.
    const v2 = await protectUserKeyWithPin(userKey, "246810");
    expect(v2.version).toBe(2);
    expect(v2.kdf).toBe("argon2id");
    expect(v2.kdfConfig?.kdf).toBe(KdfType.Argon2id);
    expect(isLegacyPinRecord(v2)).toBe(false);
    expect(bytesToHex((await unprotectUserKeyWithPin(v2, "246810")).raw)).toBe(bytesToHex(userKey.raw));
    await expect(unprotectUserKeyWithPin(v2, "999999")).rejects.toThrow(MacVerificationError);

    // Explicit v1 PBKDF2 record (legacy path) still round-trips.
    const v1 = await protectUserKeyWithPin(userKey, "246810", 100_000, { kdf: "pbkdf2" });
    expect(v1.version).toBe(1);
    expect(isLegacyPinRecord(v1)).toBe(true);
    expect(bytesToHex((await unprotectUserKeyWithPin(v1, "246810")).raw)).toBe(bytesToHex(userKey.raw));

    // Unversioned pre-v2 record shape still verifies as v1.
    const unversioned = { saltB64: v1.saltB64, iterations: v1.iterations, protectedKey: v1.protectedKey };
    expect(isLegacyPinRecord(unversioned)).toBe(true);
    expect(bytesToHex((await unprotectUserKeyWithPin(unversioned, "246810")).raw)).toBe(bytesToHex(userKey.raw));

    // Reject v2 KDF-kind mismatch (PBKDF2 passed under Argon2id v2 wrapper).
    await expect(
      protectUserKeyWithPin(userKey, "246810", 600_000, {
        kdf: "argon2id",
        kdfConfig: { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 },
      }),
    ).rejects.toThrow(/Argon2id/i);
    await expect(
      unprotectUserKeyWithPin(
        {
          ...v2,
          kdfConfig: { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 },
        },
        "246810",
      ),
    ).rejects.toThrow(/Argon2id/i);

    // Reject weak Argon2id params on new v2 records (new-account floor).
    await expect(
      protectUserKeyWithPin(userKey, "246810", 600_000, {
        kdf: "argon2id",
        kdfConfig: { kdf: KdfType.Argon2id, kdfIterations: 1, kdfMemory: 15, kdfParallelism: 1 },
      }),
    ).rejects.toThrow();

    // Reject weak or DoS PBKDF2 iteration counts on v1 records and invalid salt lengths.
    await expect(
      protectUserKeyWithPin(userKey, "246810", 1, { kdf: "pbkdf2" }),
    ).rejects.toThrow();
    await expect(
      unprotectUserKeyWithPin({ ...v1, iterations: 1 }, "246810"),
    ).rejects.toThrow();
    await expect(
      unprotectUserKeyWithPin({ ...v1, iterations: 10_000_000 }, "246810"),
    ).rejects.toThrow();
    await expect(
      unprotectUserKeyWithPin({ ...v1, saltB64: bytesToBase64(new Uint8Array(8)) }, "246810"),
    ).rejects.toThrow(/salt length/i);
  });

  it("L-CR-2: new-account KDF floors reject weak configs, legacy configs still verify", async () => {
    // Legacy floors: PBKDF2 100k, Argon2id t=1/m=15 (incl. the shipped t=1/m=16 vector).
    expect(() =>
      validateKdfConfig({ kdf: KdfType.PBKDF2_SHA256, kdfIterations: 100_000 }),
    ).not.toThrow();
    expect(() =>
      validateKdfConfig({ kdf: KdfType.Argon2id, kdfIterations: 1, kdfMemory: 16, kdfParallelism: 1 }),
    ).not.toThrow();
    // New-account floors: PBKDF2 >= 600k, Argon2id t>=2/m>=32.
    expect(() =>
      validateNewAccountKdfConfig({ kdf: KdfType.PBKDF2_SHA256, kdfIterations: 100_000 }),
    ).toThrow();
    expect(() =>
      validateNewAccountKdfConfig({ kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 }),
    ).not.toThrow();
    expect(() =>
      validateNewAccountKdfConfig({ kdf: KdfType.Argon2id, kdfIterations: 1, kdfMemory: 16, kdfParallelism: 1 }),
    ).toThrow();
    expect(() =>
      validateNewAccountKdfConfig({ kdf: KdfType.Argon2id, kdfIterations: 2, kdfMemory: 32, kdfParallelism: 1 }),
    ).not.toThrow();
    // Existing-account derivation still accepts the legacy vector config.
    await expect(
      deriveMasterKey("SuperSecret!2026", "User@OpenVault.io", { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 100_000 }),
    ).resolves.toBeDefined();
  });

  it("M-CR-1: passkey signCount increments unconditionally and persists via helper", async () => {
    const created = await createPasskeyCredential({
      rpId: "example.com",
      userHandle: utf8ToBytes("user-1"),
      userName: "a@example.com",
    });
    const clientDataJson = utf8ToBytes(
      JSON.stringify({ type: "webauthn.get", challenge: "dGVzdA", origin: "https://example.com" }),
    );
    const first = await signPasskeyAssertion(created.credential, clientDataJson);
    expect(first.nextCounter).toBe(1);
    expect(new DataView(first.authenticatorData.buffer).getUint32(33, false)).toBe(1);

    const updated = withUpdatedPasskeyCounter(created.credential, first.nextCounter);
    expect(updated.counter).toBe("1");
    const second = await signPasskeyAssertion(updated, clientDataJson);
    expect(second.nextCounter).toBe(2);
    expect(() => withUpdatedPasskeyCounter(created.credential, 0)).toThrow();
  });

  it("M-CR-2: Type 7 AAD binds fields; Type 2 still reads; transplanted fields fail", async () => {
    const userKey = generateUserSymmetricKey();
    const aad = buildCipherAad("cipher-1", "login.password");
    expect(aad).toBe("cipher-1:login.password");
    expect(buildCipherAad(" cipher-1 ", " login.password ")).toBe("cipher-1:login.password");
    expect(() => buildCipherAad("   ", "login.password")).toThrow();
    expect(() => buildCipherAad("a:b", "c")).toThrow(/:/);
    expect(() => buildCipherAad("a", "b:c")).toThrow(/:/);
    const enc7 = await encryptBytesWithAad(utf8ToBytes("s3cret"), userKey, aad);
    expect(enc7.startsWith("7.")).toBe(true);
    expect(await decryptBytesWithAad(enc7, userKey, aad)).toEqual(utf8ToBytes("s3cret"));
    // Wrong context -> MAC failure (transplant into another cipher/field).
    await expect(
      decryptBytesWithAad(enc7, userKey, buildCipherAad("cipher-2", "login.password")),
    ).rejects.toThrow(MacVerificationError);
    await expect(
      decryptBytesWithAad(enc7, userKey, buildCipherAad("cipher-1", "login.username")),
    ).rejects.toThrow(MacVerificationError);
    // Type 7 is not readable as Type 2, and vice versa for the AAD path.
    await expect(decryptBytes(enc7, userKey)).rejects.toThrow(InvalidCipherStringError);
    // Auto-decrypt reads both formats.
    const enc2 = await encryptString("legacy", userKey);
    expect(await decryptBytesAuto(enc2, userKey)).toEqual(utf8ToBytes("legacy"));
    expect(await decryptBytesAuto(enc7, userKey, aad)).toEqual(utf8ToBytes("s3cret"));
    await expect(decryptBytesAuto(enc7, userKey)).rejects.toThrow(InvalidCipherStringError);

    // Cipher-level: AAD round-trip + cross-cipher transplant rejection.
    const plain = {
      id: "cipher-1",
      type: CipherType.Login,
      name: "GitHub",
      login: { username: "alex@example.com", password: "Tr0ub4dor", totp: null, uris: [] },
    };
    const encCipher = await encryptCipherWithAad(plain, userKey);
    expect(encCipher.login?.password?.startsWith("7.")).toBe(true);
    const decCipher = await decryptCipherWithAad(encCipher, userKey);
    expect(decCipher.login?.password).toBe("Tr0ub4dor");
    // Transplant the AAD-bound password into another cipher id -> must fail.
    const transplanted = { ...encCipher, id: "cipher-2" };
    await expect(decryptCipherWithAad(transplanted, userKey)).rejects.toThrow(MacVerificationError);
    // Legacy Type 2 cipher still decrypts through the AAD-aware path.
    const legacy = await encryptCipher(plain, userKey);
    expect((await decryptCipherWithAad(legacy, userKey)).login?.password).toBe("Tr0ub4dor");
    await expect(encryptCipherWithAad({ ...plain, id: undefined }, userKey)).rejects.toThrow();
  });

  it("M-CR-4: EFF wordlist has 7776 words, default is 5 words, entropy is reported", () => {
    expect(PASSPHRASE_WORDLIST_SIZE).toBe(7776);
    expect(PASSPHRASE_DEFAULT_WORD_COUNT).toBe(5);
    const generated = generatePassphraseWithEntropy();
    expect(generated.passphrase.split("-")).toHaveLength(5);
    expect(generated.wordlistSize).toBe(7776);
    expect(generated.entropyBits).toBeGreaterThanOrEqual(70); // 5 words + number
    expect(estimatePassphraseEntropyBits({ wordCount: 5, includeNumber: false })).toBeCloseTo(64.6, 0);
    expect(estimatePassphraseEntropyBits({ wordCount: 4, includeNumber: false })).toBeCloseTo(51.7, 0);
    // Explicit 4-word generation (old call shape) still works.
    expect(generatePassphrase({ wordCount: 4 }).split("-")).toHaveLength(4);
  });

  it("L-CR-4: TOTP rejects short secrets and out-of-range digits/period", async () => {
    expect(() => parseTotpInput("ABCD")).toThrow(/too short/);
    expect(() => parseTotpInput("otpauth://totp/X?secret=JBSWY3DPEHPK3PXP&digits=9")).toThrow();
    expect(() => parseTotpInput("otpauth://totp/X?secret=JBSWY3DPEHPK3PXP&period=300")).toThrow();
    expect(() => parseTotpInput("otpauth://totp/X?secret=JBSWY3DPEHPK3PXP&period=30")).not.toThrow();
    await expect(generateTotp("ABCD")).rejects.toThrow(/too short/);
    // 16-char secret (80 bits) still works; RFC vector (8 digits) still passes.
    const res = await generateTotp("JBSWY3DPEHPK3PXP", 0);
    expect(res.code).toHaveLength(6);
  });

  it("L-CR-6: import size/item limits are enforced", async () => {
    // Oversized ZIP input is rejected before any parsing.
    await expect(
      extractVaultTextFromZip(new Uint8Array(20 * 1024 * 1024 + 1)),
    ).rejects.toThrow(/20 MB/);
    // Oversized text input is rejected before parsing.
    expect(() => parseUniversalVaultImport(" ".repeat(10) + "x".repeat(50 * 1024 * 1024 + 1))).toThrow(/50 MB/);
    // Too many items are rejected before encryption.
    const manyItems = Array.from({ length: 10_001 }, (_, i) => ({
      type: CipherType.Login,
      name: `item-${i}`,
      login: { username: null, password: null },
    }));
    const bigJson = JSON.stringify({ encrypted: false, folders: [], items: manyItems });
    await expect(prepareUniversalVaultImport(bigJson, generateUserSymmetricKey())).rejects.toThrow(
      /10_000|10000/,
    );
  });
});

describe("@openvault/crypto-core — Follow-up: random KDF salt + RSA SHA-256-only (spec §2.5, §5)", () => {
  it("random KDF salt: same password+salt derives the same key; different salt/email-salt differ", async () => {
    const config = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };
    const saltB64 = generateKdfSaltB64();
    expect(saltB64).toMatch(/^[A-Za-z0-9+/]{22}==$/); // Base64 of 16 bytes
    expect(generateKdfSaltB64()).not.toBe(saltB64);

    const keyA = await deriveMasterKeyWithRandomSalt("Master-Password!2026", saltB64, config);
    const keyB = await deriveMasterKeyWithRandomSalt("Master-Password!2026", saltB64, config);
    expect(bytesToHex(keyA)).toBe(bytesToHex(keyB));

    const otherSalt = generateKdfSaltB64();
    const keyC = await deriveMasterKeyWithRandomSalt("Master-Password!2026", otherSalt, config);
    expect(bytesToHex(keyA)).not.toBe(bytesToHex(keyC));

    // Legacy email-derived key differs from the random-salt key.
    const legacy = await deriveMasterKey("Master-Password!2026", "user@openvault.test", config);
    expect(bytesToHex(keyA)).not.toBe(bytesToHex(legacy));

    // Argon2id path with a random salt also works and is deterministic.
    const argonConfig = { kdf: KdfType.Argon2id, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 };
    const aKeyA = await deriveMasterKeyWithRandomSalt("Master-Password!2026", saltB64, argonConfig);
    const aKeyB = await deriveMasterKeyWithRandomSalt("Master-Password!2026", saltB64, argonConfig);
    expect(bytesToHex(aKeyA)).toBe(bytesToHex(aKeyB));
    expect(bytesToHex(aKeyA)).not.toBe(bytesToHex(keyA));

    await expect(
      deriveMasterKeyWithRandomSalt("Master-Password!2026", "not-base64!!!", config),
    ).rejects.toThrow();
    await expect(
      deriveMasterKeyWithRandomSalt("Master-Password!2026", bytesToBase64(new Uint8Array(8)), config),
    ).rejects.toThrow(/16 or 32 bytes/);
  });

  it("RSA-OAEP SHA-1 opt-in is gone: generateProtectedRsaKeyPair takes only the user key", async () => {
    // Arity guard: if anyone re-adds an options parameter, this fails.
    expect(generateProtectedRsaKeyPair.length).toBe(1);
    const userKey = generateUserSymmetricKey();
    const rsa = await generateProtectedRsaKeyPair(userKey);
    expect(rsa.publicKey.length).toBeGreaterThan(100);
    expect(rsa.encryptedPrivateKey.startsWith("2.")).toBe(true);
    // The encrypted private key still decrypts under the user key.
    const raw = await decryptBytes(rsa.encryptedPrivateKey, userKey);
    expect(raw.byteLength).toBeGreaterThan(1000); // PKCS#8 RSA-2048
  });
});
