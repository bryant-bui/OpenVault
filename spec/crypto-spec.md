# OpenVault Cryptographic & Wire Protocol Specification (Bitwarden-Compatible)

This document is the single source of truth for all cryptographic primitives shared across:
- `packages/crypto-core` (TypeScript — Chrome Extension & shared tools)
- `backend` (Cloudflare Workers + D1 + R2)
- `android` (Kotlin — Android App)

Every implementation **MUST** pass 100% of the vectors in [`spec/test-vectors.json`](./test-vectors.json).

---

## 1. Zero-Knowledge Principles

1. The **Master Password** and **Master Key** MUST NEVER be transmitted to the server or written to persistent disk in plaintext.
2. All vault item fields (login username, password, URIs, TOTP secret, Passkey private key, secure notes, folder names) MUST be encrypted client-side before transmission.
3. All cryptographic random values (IVs, symmetric keys, salts, session IDs, tokens) MUST use CSPRNG (`crypto.getRandomValues` in Web/Workers, `java.security.SecureRandom` on Android).
4. All MAC and secret comparisons MUST execute in constant time (`crypto.subtle.timingSafeEqual` / constant-time XOR loop / `MessageDigest.isEqual`).

---

## 2. Master Key Derivation (Client-Side)

Normalize email before use: `normalizedEmail = email.trim().toLowerCase()`.

### 2.1 `KdfType = 0` (`PBKDF2_SHA256`)
- `salt = UTF8(normalizedEmail)`
- `iterations`: integer, default `600000` (minimum `100000` accepted for legacy imports; new accounts default to Argon2id or 600,000)
- `masterKey = PBKDF2-HMAC-SHA256(password = UTF8(masterPassword), salt = salt, iterations = iterations, dkLen = 32)`

### 2.2 `KdfType = 1` (`Argon2id`) — Recommended Default
- `salt = SHA-256(UTF8(normalizedEmail))` *(32 raw bytes)*
- `iterations` (`t`): default `3` (allowed `1..10`)
- `memory` (`m`): in MiB, default `64` (`64 * 1024 = 65536` KiB, allowed `15..1024`)
- `parallelism` (`p`): default `4` (allowed `1..16`)
- `masterKey = Argon2id(password = UTF8(masterPassword), salt = salt, t = iterations, m = memory * 1024 KiB, p = parallelism, hashLength = 32)`

### 2.3 KDF strength floors (audit L-CR-2)

`validateKdfConfig` enforces two tiers; Android mirrors the same constants:

| | Legacy floor (verify existing accounts) | New-account floor (`forNewAccount: true`) |
|---|---|---|
| PBKDF2 iterations | >= 100,000 | >= 600,000 |
| Argon2id `t` | >= 1 | >= 2 |
| Argon2id `m` | >= 15 MiB | >= 32 MiB |
| Argon2id `p` | 1..16 | 1..16 |

- Derivation/unwrapping paths use the legacy floor, so accounts created under the old Bitwarden-compatible minimums (and the shipped test vectors, e.g. the Vault+ vector at Argon2id t=1/m=16MiB) keep working.
- Registration, account creation, and KDF-change flows MUST call `validateNewAccountKdfConfig` (or `validateKdfConfig(..., { forNewAccount: true })`).
- Defaults are unchanged and already exceed the new-account floor: PBKDF2 600,000; Argon2id t=3/m=64MiB/p=4.

### 2.4 Deterministic KDF salt (audit L-CR-1 — INTENTIONALLY UNCHANGED)

The KDF salt is deterministic from the email (`UTF8(normalizedEmail)` for PBKDF2, its SHA-256 for Argon2id) — NOT a per-account random salt. This is a Bitwarden-compatibility requirement: the salt must be derivable on any client from the email alone, before login. It is unique per user (emails are unique), so there is no shared rainbow table, but an attacker who knows the victim's email can precompute for that specific victim, and the same email + password yields the same master key on every instance. This is accepted and recorded here; a future OpenVault-native format could use a random 16–32B salt stored with the account, at the cost of Bitwarden compatibility.

Output: `masterKey` = **32 bytes** (256-bit).

---

## 3. Master Password Hash (Authentication Only)

Used solely to authenticate with `POST /identity/connect/token` and `POST /identity/accounts/register/finish`:

```text
masterPasswordHashBytes = PBKDF2-HMAC-SHA256(
  password   = masterKey (32 raw bytes),
  salt       = UTF8(masterPassword),
  iterations = 1,
  dkLen      = 32
)
masterPasswordHash = Base64(masterPasswordHashBytes)
```

For offline local unlock verification (`localMasterPasswordHash`), run the same operation with `iterations = 2`.

> **SECURITY (audit M-CR-3): `masterPasswordHash` is a credential equivalent to the master password (pass-the-hash).** Anyone who obtains it can log in without knowing the master password, and the server cannot distinguish a stolen hash from a genuine one. It must NEVER be logged, put in a URL, or included in error messages or crash reports. If compromise is suspected, the user must change the master password immediately (that rotates the hash). The protocol is deliberately NOT changed — keeping the Bitwarden-compatible login flow — so the mitigation is handling discipline plus re-authentication (master password or TOTP) for sensitive operations on the server/caller side. A future protocol version could replace it with a client-side proof (SRP/OPAQUE).

### Server-Side Password Hash Verification (Cloudflare Workers)
Because Cloudflare Workers enforces a maximum of `100,000` iterations for Web Crypto `PBKDF2` and a `10ms` CPU budget on the Free tier:
- On registration/password-change, the Worker generates a random 16-byte `password_salt`.
- The Worker derives:
  ```text
  storedHash = PBKDF2-HMAC-SHA256(
    password   = UTF8(masterPasswordHash) || UTF8(PASSWORD_PEPPER),
    salt       = password_salt,
    iterations = 100000,   // configurable via SERVER_KDF_ITERATIONS (<= 100000)
    dkLen      = 32
  )
  ```
- Verification hashes the incoming `masterPasswordHash` identically and compares using `crypto.subtle.timingSafeEqual` on fixed-length 32-byte buffers.

---

## 4. Stretched Master Key (Raw HKDF-Expand — No Extract!)

Bitwarden expands the 32-byte `masterKey` directly into a 64-byte `stretchedMasterKey` using **RFC 5869 HKDF-Expand** with `PRK = masterKey` (**skipping HKDF-Extract**):

```text
stretchedEncKey = HMAC-SHA256(key = masterKey, data = UTF8("enc") || 0x01)   // 32 bytes
stretchedMacKey = HMAC-SHA256(key = masterKey, data = UTF8("mac") || 0x01)   // 32 bytes
stretchedMasterKey = stretchedEncKey || stretchedMacKey                       // 64 bytes
```

> **CRITICAL:** Do NOT call Web Crypto's `crypto.subtle.deriveKey("HKDF", ...)` directly, as it executes `HKDF-Extract` before `HKDF-Expand` and will produce incompatible keys.

---

## 5. User Symmetric Key & RSA Keypair

- On account registration, the client generates a random 64-byte `userSymmetricKey`:
  - `encKey = userSymmetricKey[0..32]` (AES-256-CBC key)
  - `macKey = userSymmetricKey[32..64]` (HMAC-SHA256 key)
- The client encrypts `userSymmetricKey` (raw 64 bytes) with `stretchedMasterKey` as a Type 2 CipherString → stored on server as `Key` (`symmetric_key`).
- Changing the Master Password only re-encrypts `userSymmetricKey` with the new `stretchedMasterKey` (no need to re-encrypt the vault).
- For full compatibility with official Bitwarden clients, the client also generates an **RSA-2048 OAEP** keypair:
  - `publicKey`: Base64-encoded SPKI DER.
  - `encryptedPrivateKey`: PKCS#8 DER encrypted with `userSymmetricKey` as a Type 2 CipherString.
- **New keypairs use OAEP-SHA-256** (audit L-CR-3; was OAEP-SHA-1). OAEP-SHA-1 remains available only as an explicit opt-in (`{ hash: "SHA-1" }`) for legacy Bitwarden interop.
- **Compat-only:** the RSA keypair exists solely for Bitwarden compatibility. No code in this repo decrypts anything with the RSA private key; if RSA is ever used for real decryption/sharing, that flow must be specified and reviewed separately.

---

## 6. CipherString Type 2 (`AesCbc256_HmacSha256_B64`)

### Format
```text
2.<Base64_IV>|<Base64_Ciphertext>|<Base64_MAC>
```

### Encryption
1. Generate 16 cryptographically random bytes for `iv`.
2. Encrypt `plaintext` (UTF-8 string or raw bytes) using **AES-256-CBC with PKCS#7 padding** under `encKey` and `iv` → `ct`.
3. Compute `mac = HMAC-SHA256(key = macKey, data = iv || ct)` → 32 bytes.
4. Serialize as `2.${Base64(iv)}|${Base64(ct)}|${Base64(mac)}`.

### Decryption (Encrypt-then-MAC — Strict Order)
1. Validate prefix `2.` and exactly 3 `|`-delimited non-empty Base64 parts (`iv`, `ct`, `mac`).
2. Decode Base64 and validate `iv.length === 16`, `mac.length === 32`, `ct.length >= 16 && ct.length % 16 === 0`.
3. Recompute `expectedMac = HMAC-SHA256(key = macKey, data = iv || ct)`.
4. Compare `expectedMac` and `mac` in **constant time**. If not equal, **abort immediately** without running AES decryption.
5. Decrypt `ct` with AES-256-CBC + PKCS#7 unpadding under `encKey` and `iv`.

### 6.1 AAD-bound CipherString Type 7 (audit M-CR-2) — OPT-IN, DEFAULT OFF

Type 2's MAC covers only `iv || ct`, so a valid encrypted field can be cut-and-pasted from one cipher/field to another and still verify (a malicious server or sync writer can swap e.g. `login.password` between items without knowing any plaintext). Type 7 binds each field to its context:

```text
7.<Base64_IV>|<Base64_Ciphertext>|<Base64_MAC>
mac = HMAC-SHA256(key = macKey,
      data = UTF8("OV-CipherString-AAD-v1") || 0x00 || aad || 0x00 || iv || ct)
aad = UTF8("<cipherId>:<fieldName>")   // e.g. "c1a2…:login.password"
```

- `encryptBytesWithAad` / `encryptStringWithAad` / `encryptCipherWithAad` produce Type 7; `decryptBytesWithAad` / `decryptCipherWithAad` verify it. `decryptBytesAuto` / `decryptStringAuto` accept both Type 2 and Type 7, so rollout can be gradual, cipher by cipher.
- **Default OFF (`CIPHER_AAD_ENABLED_DEFAULT = false`) and Type 2 remains the default** (`encryptCipher` unchanged): Type 7 is NOT Bitwarden-compatible — Bitwarden types 3–6 are RSA, so `7.` is an OpenVault-native prefix; the server schema currently only accepts the `2.` shape and stock Bitwarden clients cannot read `7.`. Enable it only after the server schema is updated to accept `7.`, and after extension/Android ship the same code.
- The AAD is not stored in the string; the caller supplies the same `cipherId + fieldName` at decrypt time. The cipher needs a stable id first (client-generated UUID) — see `encryptCipherWithAad`.

---

## 7. TOTP (RFC 6238 / RFC 4226)

- Accepts raw Base32 secret (case-insensitive, spaces/hyphens stripped) or `otpauth://totp/<label>?secret=...&issuer=...&algorithm=SHA1|SHA256|SHA512&digits=6|8&period=30`.
- **Validation limits (audit L-CR-4, unified TS ↔ Android):** decoded secret MUST be >= 80 bits (>= 16 Base32 chars); `digits` 6–8; `period` 5–120 s, default 30. URIs outside these ranges and secrets under 80 bits are rejected. (Previously TS accepted digits 6–10 / period 1–300 and any secret length, while Android accepted 6–8 / 5–120 — the same URI could be accepted on one client and rejected on the other.)
- Counter `T = floor(unixSeconds / period)` encoded as 8-byte unsigned big-endian integer.
- `digest = HMAC(algorithm, key = base32Decode(secret), data = T_bytes)`.
- Dynamic truncation: `offset = digest[digest.length - 1] & 0x0f`, `code = ((digest[offset] & 0x7f) << 24 | (digest[offset+1] & 0xff) << 16 | (digest[offset+2] & 0xff) << 8 | (digest[offset+3] & 0xff)) % 10^digits`, zero-padded to `digits`.

---

## 8. Passkey (`login.fido2Credentials`) Compatibility

Each entry inside `login.fido2Credentials` follows Bitwarden's schema:
- `credentialId`, `keyType` (`"public-key"`), `keyAlgorithm` (`"ECDSA"`), `keyCurve` (`"P-256"`), `keyValue` (PKCS#8 base64url private key), `rpId`, `rpName`, `userHandle`, `userName`, `userDisplayName`, `counter`, `discoverable` — all stored encrypted as Type 2 CipherStrings on the server.
- `creationDate`: ISO-8601 UTC timestamp string.
- WebAuthn signatures from Web Crypto (`ECDSA` P-256 IEEE P1363 64-byte `r || s`) MUST be encoded to **ASN.1 DER** `SEQUENCE { INTEGER r, INTEGER s }` before returning to relying parties.
- **Signature counter (audit M-CR-1):** `signPasskeyAssertion` increments the counter UNCONDITIONALLY (`nextCounter = currentCounter + 1`; first signature 0 → 1) and returns it. The caller MUST persist it — build the updated credential with `withUpdatedPasskeyCounter`, re-encrypt the containing cipher, and save it before the next signature. If the caller skips this, the counter never advances and the relying party loses its clone-detection signal. Android mirrors this contract.

---

## 9. Vault+ (Personal Safe) Cryptographic Protocol

Vault+ provides an isolated Zero-Knowledge encrypted document storage space inside OpenVault, cryptographically independent from the main password vault's `userSymmetricKey`.

### 9.1 `SafeKey` & 6-Digit Secondary PIN Wrapping
- On Vault+ setup, the client generates a CSPRNG 64-byte `safeKey` (`encKey[0..32] || macKey[32..64]`).
- Default secondary passcode is a **6-digit numeric PIN** (`^\d{6}$`).
- Client generates a random 16-byte `passcodeSalt` and derives a 32-byte key using `Argon2id` (default: `t = 3`, `m = 64 MiB` / `65536 KiB`, `p = 4`, `hashLength = 32`, `PBKDF2-SHA256` also accepted as KDF fallback).
- The 32-byte derived key is stretched via raw RFC 5869 `HKDF-Expand` (`"enc"` / `"mac"`) to a 64-byte `passcodeWrappingKey`, which encrypts `safeKey` as a Bitwarden Type 2 CipherString (`passcodeEncryptedSafeKey`).
- **Vault+ passphrase (audit H-CR-2):** a long passphrase (8–128 chars, 20+ recommended) may be used INSTEAD of the 6-digit PIN via `protectSafeKeyWithPassphrase` / `unprotectSafeKeyWithPassphrase`. Same record shape and KDF; only the validation differs. Prefer it: a 6-digit PIN is ~20 bits and Argon2id only slows guessing, it cannot make 1,000,000 possibilities safe offline.
- **New-account KDF floor:** Vault+ setup flows MUST validate the KDF config with `forNewAccount: true` (Argon2id t>=2/m>=32MiB); see §2.3.

### 9.2 Independent Recovery Key (`OVRK-...`)
- On Vault+ setup, the client generates 20 CSPRNG bytes (**160-bit entropy**) and encodes them using **Crockford Base32** (`0123456789ABCDEFGHJKMNPQRSTVWXYZ`, 32 chars) formatted as:
  `OVRK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`
- Decoding strips optional `OVRK-` prefix, whitespace, and hyphens, uppercases, and normalizes `I`/`L` → `1` and `O` → `0`.
- Client generates a random 16-byte `recoverySalt` and derives a 32-byte key using `PBKDF2-HMAC-SHA256(password = recoveryRawBytes(20B), salt = recoverySalt, iterations = 100000, dkLen = 32)`, stretches it via raw `HKDF-Expand` (`"enc"` / `"mac"`), and encrypts `safeKey` as a Bitwarden Type 2 CipherString (`recoveryEncryptedSafeKey`).

### 9.3 Binary File Envelope (`OVSF v1`)
- Each document uses a fresh CSPRNG 32-byte `fileKey` (and optional 32-byte `thumbKey`) stored inside the item's `SafeKey`-encrypted metadata JSON (`SafeItemMetadata`).
- Maximum plaintext file size: **5 MiB (`5,242,880` bytes)**; maximum plaintext thumbnail size: **128 KiB (`131,072` bytes)**.
- Binary format (`AES-256-GCM`, 12-byte IV, 16-byte tag, total overhead = 34 bytes):
  ```text
  Bytes 0..3   : Magic ASCII "OVSF" (0x4F 0x56 0x53 0x46)
  Byte  4      : Version = 0x01
  Byte  5      : CipherSuite = 0x01 (AES-256-GCM)
  Bytes 6..17  : Random 12-byte IV
  Bytes 18..N  : Ciphertext || 16-byte GCM Authentication Tag
  AAD          : UTF8("OVSF:v1:" + itemId)         // Main blob
               | UTF8("OVSF:v1:thumb:" + itemId)   // Encrypted thumbnail
  ```

### 9.4 Server-Enforced Lockout Policy
- **Cooldown:** Every 5 consecutive failed PIN attempts (`5`, `10`), the server sets a **15-minute cooldown** (`locked_until = now + 900000`) and withholds `passcodeEncryptedSafeKey` (`null`).
- **Permanent PIN Lockout:** At **15 total consecutive failed PIN attempts**, the server sets `recovery_required = 1`, permanently withholds `passcodeEncryptedSafeKey`, and requires either Recovery Key recovery (`PUT /api/openvault/safe/passcode`) or Master Password-verified Vault+ wipe (`DELETE /api/openvault/safe/reset`).

### 9.5 Fetch-on-demand: NEVER cache the wrapped Safe key locally (audit H-CR-2)

The lockout in §9.4 only works if an attacker cannot obtain the wrapped key without talking to the server. **Caching `passcodeEncryptedSafeKey` in `chrome.storage.local` / Android Room NULLIFIES the server lockout**: anyone with a copy of those files brute-forces the 6-digit PIN offline and the server never sees an attempt.

Client rules (TS helpers in `personal-safe.ts`: `stripPasscodeWrappedKeyForCache`, `isSafeConfigCacheable`, `createEphemeralSafeKeySession`):
- NEVER persist `passcodeEncryptedSafeKey` locally. Fetch it from the server on every unlock attempt, use it once, drop the reference. Only the stripped config (wrapped key = `null`) may be cached.
- NEVER persist the unwrapped `safeKey` either — hold it only in the in-memory ephemeral session (auto-cleared after the auto-lock TTL) and clear it on lock/logout.
- The extension (`safe-handler.ts`) and Android (`SafeRepository.kt`) must adopt this; the change is client-side and is tracked separately from this package.

## 10. Main-Vault Unlock PIN & Passphrase Generator

### 10.1 Main-vault PIN record (audit H-CR-1)
- Minimum PIN length is **6 characters** (was 4); maximum 32. Digits are NOT required — letters/symbols raise entropy and are welcome.
- New records are **version 2: Argon2id** (t=3/m=64MiB/p=4, random 16-byte salt) wrapping the 64-byte `userSymmetricKey`. The record is self-describing (`version`, `kdf`, `kdfConfig`).
- **Version 1 (PBKDF2-SHA256, 600,000 iter) records still verify** (`unprotectUserKeyWithPin` dispatches on `version`; unversioned pre-v2 records are treated as v1). After a successful unlock of a v1 record, clients SHOULD re-wrap with `protectUserKeyWithPin` (defaults to v2) and store the new record. No user is locked out by the migration.
- **Client attempt limits are UX only** (see §11): the real offline security is PIN length × KDF cost. The UI MUST surface `assessPinStrength(pin).warning` for short numeric PINs, and honest wording is: a PIN stops a casual passer-by, not someone with a copy of the device's files. Hardware-backed wrapping (Android Keystore / Chrome `chrome.storage.session` + device key) is the proper hardening and lives in the clients.
- **Breaking note:** clients on an older crypto-core cannot unlock a v2 record — extension and Android must upgrade together with this package before users create v2 records.

### 10.2 Passphrase generator (audit M-CR-4)
- Wordlist: the **EFF Large Wordlist, 7,776 words** (`packages/crypto-core/src/eff-large-wordlist.ts`, CC BY 3.0 US, SHA-256 verified against the EFF publication). The previous list had 128 words (4 words ≈ 28 bits).
- Default: **5 words** (≈ 64.6 bits; ≈ 73.4 bits with the 2-digit number). `estimatePassphraseEntropyBits` / `generatePassphraseWithEntropy` report the estimate for display. Capitalisation adds 0 bits (deterministic) and is a readability aid only.
- Android `PasswordGenerator.kt` must adopt the same list and defaults; until it does, Android-generated passphrases remain at the old strength.

### 10.3 Import limits (audit L-CR-6)
- Import file <= **20 MiB**; decompressed output <= **50 MiB** (streamed with a hard cap — a ZIP bomb is rejected mid-inflate, not buffered); ZIP entries <= **10,000**; imported items <= **10,000**. Enforced in `importers.ts` (`MAX_IMPORT_FILE_BYTES`, `MAX_IMPORT_DECOMPRESSED_BYTES`, `MAX_IMPORT_ZIP_ENTRIES`, `MAX_IMPORT_ITEMS`). Callers should also reject oversized files in the UI before reading them.

## 11. Threat Model & Accepted Limitations

What this design does and does not protect against. Anything listed here as "accepted" is a deliberate trade-off, not an oversight — changing it requires a protocol/format decision, not a bug fix.

1. **Offline brute-force of low-entropy secrets is the primary threat.** The server is zero-knowledge (it never sees plaintext), so the attacker model is: someone obtains the encrypted database / R2 backup / a copy of local storage. Master passwords, PINs, and passphrases are then only as strong as their entropy × KDF cost. There is no server-side rate limit that can help offline. This is why PIN minimums, Argon2id, and the EFF passphrase list matter — and why a 6-digit PIN must never be presented as strong.
2. **Client-side lockout/attempt counters are UX, not security.** Main-vault PIN wipe-after-N-tries and any client-side Vault+ attempt counting can be bypassed by copying the stored record. Only the server-side Vault+ lockout (§9.4) is real enforcement — and only while the wrapped key is NOT cached locally (§9.5).
3. **Metadata is plaintext on the server (audit L-CR-6, accepted Bitwarden trade-off).** Cipher `type`, `favorite`, `reprompt`, `folderId`, `organizationId`, `revisionDate`, `creationDate`, `deletedDate`, and `Fido2Credential.creationDate` are stored unencrypted (they pass through `...plain` in `vault.ts`). The server — and anyone reading the DB/backup — learns item types, counts, folder graph, timestamps, and which items are favourited, but NOT contents. Hiding metadata would require a different sync format.
4. **Type 2 CipherStrings have no context binding (audit M-CR-2, accepted while Bitwarden-compatible).** A malicious server/sync writer can transplant a valid encrypted field between ciphers/fields and it will still verify (integrity per-field, not per-context). Type 7 (§6.1) fixes this but is opt-in and off by default because it breaks Bitwarden compatibility.
5. **KDF salt is deterministic from email (audit L-CR-1, accepted).** See §2.4.
6. **`masterPasswordHash` is pass-the-hash (audit M-CR-3, accepted).** See §3.
7. **RSA keypair is compat-only (audit L-CR-3).** See §5. Nothing decrypts with it.
8. **Zeroize in JS is best-effort (audit L-CR-5).** `zeroize()` wipes live `Uint8Array` buffers in `finally` on every path (password bytes in `kdf.ts`, PIN bytes + derived keys in `pin.ts`, wrapping keys in `personal-safe.ts`), but JS strings are immutable and cannot be wiped, the GC may retain copies, and WebCrypto/`hash-wasm` may copy buffers internally. Treat zeroize as shrinking the exposure window, not as erasing the key from memory. Minimise key lifetime (short sessions, lock on timeout) as the primary control.
