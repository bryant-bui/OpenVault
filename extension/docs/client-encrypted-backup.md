# Extension follow-up notes (PR #1 follow-up, 2026-11-29)

Applies to the extension + `packages/crypto-core` slice of the follow-up.
Backend and Android are owned by other workers; nothing here touches them.

## 1. Client-encrypted backup (H-BE-2 follow-up)

**Problem.** PR #1 made R2 backups per-user, but the snapshot is generated
server-side from D1. The server cannot encrypt it with a user key it never
holds (zero-knowledge), so an R2 file's confidentiality rests entirely on
the bucket staying private — and the file bundles the wrapped symmetric
key + KDF parameters, i.e. everything needed for offline master-password
brute-force.

**What the extension does now.**

- `packages/crypto-core/src/backup-crypto.ts` — `OVBK:v1` envelope:
  - fresh random 32-byte backup key per backup;
  - payload = the whole `openvault-encrypted-export` JSON, sealed with
    AES-256-GCM under the backup key, AAD `OVBK:v1:payload`;
  - backup key wrapped with the UserKey (`encKey` half, AES-256-GCM,
    AAD `OVBK:v1:wrap`), so restoring requires an unlocked vault — no
    extra backup password to remember or lose;
  - the envelope contains no plaintext payload (only format marker,
    account email as routing metadata, timestamps, wrapped key, IVs,
    ciphertext). Tampering fails closed on the GCM tag.
- Settings → Backup & Migration offers an explicit choice:
  - **Client-Encrypted Backup (recommended)** — downloads a
    `.ovbk.json` file. The server never receives it and cannot read it.
    Restore is supported in the same screen (decrypts with the unlocked
    vault's UserKey, re-imports folders/ciphers as **new** items, folder
    ids remapped; refuses files from another account).
  - **Standard R2 snapshot** — unchanged `POST /api/openvault/backup`,
    now labelled with the honest warning that the file is
    server-generated and relies on the bucket staying private.
- The pre-existing plain `Export Encrypted` (JSON of already-encrypted
  ciphers) is unchanged.

**What is NOT done (needs backend).** There is no endpoint that accepts
an opaque client-encrypted blob for server storage (`POST
/api/openvault/backups/blob`, body = envelope verbatim). Until a backend
worker adds it, the encrypted backup is a local download only. The
envelope format is already stable for that endpoint — no client change
will be needed when it lands.

## 2. H-EX-1 / H-EX-2 regression proofs

- `extension/test/hex1-hex2.test.ts` (static PoC): asserts the content
  script never creates an `<input>`, never assigns a password type, and
  only offers `OPEN_POPUP` (`chrome.action.openPopup()` in the
  background); asserts the worker never reads `request.url` outside
  comments and resolves the URL from the sender.
- `extension/test/sender-url.test.ts` (unit PoC): `resolveSenderPageUrl`
  was extracted from the service worker into
  `extension/src/shared/sender-url.ts` (same behaviour, injectable
  `webNavigation`) and is tested with fake senders: top frame uses
  `sender.tab.url`, subframe uses `getFrame()`, `getFrame` failure falls
  back to Chrome-attested `sender.url`, no trustworthy URL → `null`
  (callers refuse to match).
- **Result of re-checking PR #1:** no hole found. The content script
  only reads/fills the page's own fields; every background match path
  (`GET_MATCHES_FOR_URL`, `GET_AUTOFILL_CONTEXT`, `GET_CARD_FULL`,
  `GET_IDENTITY_FULL`) goes through `resolveSenderPageUrl`. No fix
  beyond the extraction + tests was needed.

## 3. Crypto trade-offs

### (a) KDF salt from email (L-CR-1)

- Legacy accounts: unchanged, email-derived salt (Bitwarden compat).
- Random salt machinery is implemented end-to-end:
  - `crypto-core`: `generateKdfSalt()` (16 B CSPRNG),
    `parseKdfSaltB64()`, `deriveMasterKey(..., saltOverride?)` (both
    PBKDF2 and Argon2id use the override directly).
  - Wire contract: register sends `kdfSalt` (Base64); prelogin returns
    `kdfSalt` for the account and `kdfSaltSupported` so a new email can
    discover support. The extension resolves
    prelogin salt > locally cached `StoredAccount.kdfSaltB64` > legacy
    email salt (`extension/src/shared/kdf-salt.ts`, used by REGISTER /
    LOGIN / UNLOCK and by all three Safe re-auth paths in
    `safe-handler.ts`).
  - **Gate (deliberate):** a new account uses a random salt ONLY when
    the server advertises `kdfSaltSupported` at prelogin. A random salt
    the server does not store would make the account unreachable from
    any other device (the second device would derive a different master
    key). The PR #1 backend returns neither field, so today new
    accounts stay on the email salt — and switch automatically, with
    zero client change, once the backend stores/returns it. The backend
    worker owns that half; the client half is done and tested
    (`crypto-core/test/kdf-salt.test.ts`,
    `extension/test/kdf-salt.test.ts`).
  - Sending `kdfSalt` to a PR #1 server is safe: its Zod schemas strip
    unknown fields, so the field is ignored until the backend adopts it.

### (b) RSA-OAEP SHA-1 (L-CR-3) — removed

- `generateProtectedRsaKeyPair()` no longer takes a hash option; it
  always uses RSA-OAEP SHA-256. A repo-wide search showed no code path
  ever passed SHA-1 (the only caller, extension REGISTER, used the
  default), and nothing in the repo decrypts with the RSA private key —
  the keypair is Bitwarden-compat only. No caller changes were needed.

### (c) `wasm-unsafe-eval` (L-EX-7) — kept, documented

- The manifest CSP keeps `'wasm-unsafe-eval'`. Reason: Argon2id runs
  as WebAssembly (`hash-wasm`, imported in
  `packages/crypto-core/src/kdf.ts` — see the comment there). Removing
  the token breaks Argon2id derivation for every account using it
  (PBKDF2-only accounts would still work). Do not drop it without
  replacing Argon2id first.

## 4. Backend Safe API matching (PIN verifier / unlock-attempt)

Checked against the PR #1 backend on this branch (`backend/src/routes/safe.ts`):

- **No PIN verifier exists server-side.** `POST
  /api/openvault/safe/unlock-attempt` is client-reported success/failure
  (the honest H-BE-4 limitation is documented in the backend file: a
  stolen JWT can report `success: true`, and an exfiltrated wrapped key
  can be brute-forced offline). There is no verifier to match — a real
  fix needs OPAQUE/SRP, which is out of scope for the extension slice
  and remains open.
- **Extension already matches the PR #1 Safe API — no change needed:**
  `safe-api.ts` / `safe-handler.ts` use `PUT /safe/passcode` with
  `masterPasswordHash` re-auth for PIN change, the separate `POST
  /safe/recover` endpoint (the only one allowed to clear lockout) for
  recovery, `POST /safe/unlock-attempt` reporting, and `DELETE
  /safe/reset` with re-auth. The popup UI collects the Master Password
  for change/recovery (never inside a web page).
- The only client-side change in this area is the salt one above: the
  three Safe re-auth derivations in `safe-handler.ts` now pass the
  account's `kdfSaltB64` through `resolveKdfSalt`, so a random-salt
  account's re-auth hash stays correct once the backend enables it.
