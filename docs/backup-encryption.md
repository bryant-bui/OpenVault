# Client-Encrypted Backups (follow-up to audit H-BE-2)

How to make a backup the OpenVault server cannot read — and what it costs you.

## The problem with the default backup

`POST /api/openvault/backup` (and the daily 03:00 UTC cron) writes a JSON
snapshot of your vault to R2. The file contains your ciphers, folders, and
Vault+ metadata exactly as the server already stores them — encrypted with
keys only you hold — plus the KDF parameters and your wrapped
(encrypted) symmetric/private keys. It deliberately excludes
`master_password_hash`, `password_salt`, `security_stamp`, and
`refresh_tokens`.

What that means in practice: **anyone who obtains that file can offline
brute-force your master password** using the bundled KDF parameters, with
no rate limit. Its confidentiality rests entirely on the R2 bucket staying
private. The API now says so on every legacy backup response
(`encryption: "legacy-server-snapshot"` + a `warning` field) instead of
letting the name "encrypted backup" imply more.

The server cannot fix this by encrypting the snapshot itself: under
zero-knowledge it never holds a key that could wrap it. Encrypting with a
**server-held key** was deliberately rejected — it would look secure while
giving the server (and anyone who compromises it) the decryption key.

## The alternative: encrypt it yourself, before upload

The client builds the snapshot payload from its own sync data, encrypts it
under a dedicated **backup key** the client generates, and uploads only the
opaque envelope. The server stores the blob and can never read it.

### 1. Derive or generate a backup key

```ts
import {
  deriveVaultBackupKey,       // canonical default for unlocked clients (HKDF from UserKey)
  generateBackupKey,          // random 32 bytes, or...
  deriveBackupKeyFromPassphrase, generateBackupPassphraseSaltB64,
  backupKeyFingerprintHex,
} from "@openvault/crypto-core";

// Option A — vault-derived key (default in Extension/Android OVBK:v1 unified backups):
// Uses HKDF-Expand-SHA256(userKey.encKey, "OVBK:v1:user-key", 32) so any unlocked
// client logged into the same account can export/upload/download/restore .ovbk blobs.
const backupKey = await deriveVaultBackupKey(userKey);

// Option B — standalone random key (strongest isolation, must be stored somewhere safe):
const randomKey = generateBackupKey();

// Option C — passphrase-derived (memorisable, Argon2id t=3/m=64MiB/p=4):
const saltB64 = generateBackupPassphraseSaltB64(); // store this with the backup
const passphraseKey = await deriveBackupKeyFromPassphrase("correct horse battery staple", saltB64);

// Fingerprint: safe to send to the server, identifies the key later.
const fingerprint = await backupKeyFingerprintHex(backupKey); // 64 hex chars
```

With Option A, your Master Password (which unlocks `userKey`) unlocks backups across devices. With Options B/C, **lose the key = lose the backup** — there is no recovery, no reset, and no "forgot backup key" flow, by design. Store standalone keys (or passphrase + salt) separately from the backup file itself.

Legacy Extension `.ovbk.json` (`openvault-client-encrypted-backup`) files remain readable via `decryptUnifiedBackup` and upgradeable to canonical `OVBK:v1` binary via `convertLegacyJsonBackupToBinary`.

### 2. Build the payload, encrypt, upload

```ts
import { encryptBackupPayload, utf8ToBytes } from "@openvault/crypto-core";

// Payload: the snapshot JSON you build from your own decrypted sync data
// (same shape as the legacy snapshot: user, folders, ciphers, Vault+
// metadata — all already-encrypted cipher blobs, never plaintext).
const payload = utf8ToBytes(JSON.stringify(snapshot));
const envelope = await encryptBackupPayload(payload, backupKey, userId);
// envelope: OV BK v1 — magic "OVBK", AES-256-GCM, AAD-bound to your user id.

const res = await fetch(`${serverUrl}/api/openvault/backups/upload`, {
  method: "POST",
  headers: {
    Authorization: `Bearer ${accessToken}`,
    "Content-Type": "application/octet-stream",
    "X-Backup-Key-Fingerprint": fingerprint,
  },
  body: envelope, // binary; max 25 MiB (MAX_CLIENT_BACKUP_BYTES)
});
// 201 -> { key, sha256, mode: "client-encrypted", keyFingerprint, bytes, createdAt }
```

Uploads share the manual-backup budget (5/hour/user) with the legacy
endpoint. The server validates only the envelope header (magic/version)
and the fingerprint shape — it never decrypts the blob.

### 3. List, download, decrypt

```ts
// List (both modes, per-user only):
const { backups } = await (await fetch(`${serverUrl}/api/openvault/backups`, {
  headers: { Authorization: `Bearer ${accessToken}` },
})).json();
// Each item: { key, size, uploaded, sha256, mode, keyFingerprint? }
// mode is "client-encrypted" or "legacy-server-snapshot".

// Download requires master-password re-auth (POST, never GET — the hash
// must never appear in a URL):
const blob = await fetch(`${serverUrl}/api/openvault/backup/download`, {
  method: "POST",
  headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
  body: JSON.stringify({ key, masterPasswordHash }),
});
const downloaded = new Uint8Array(await blob.arrayBuffer());

import { decryptBackupPayload } from "@openvault/crypto-core";
const plaintext = await decryptBackupPayload(downloaded, backupKey, userId);
// Wrong key, wrong userId, or any tampering -> GCM authentication error.
```

Use the `keyFingerprint` from the list response to check you have the
right key before decrypting: `backupKeyFingerprintHex(yourKey)` must equal
the stored fingerprint.

## Which mode should you use?

| | Legacy server snapshot | Client-encrypted backup |
|---|---|---|
| Who can read the file? | Anyone who obtains it (after offline master-password brute-force) + the server stores it as-is | Only someone holding your backup key |
| R2 bucket must stay private? | Yes — entirely load-bearing | Still recommended (defense in depth), but a leaked file alone is useless without the key |
| Key to keep track of? | None (your master password is the key) | The backup key / passphrase — lose it, lose the backup |
| Who builds it? | Server (daily cron + manual trigger) | You / your client, on demand |
| Restore if you forget the master password? | Possible (change password, then restore with the new wrapped keys — same as today) | Only if you still have the backup key; the payload itself is independent of the master password |

Recommendation: keep the daily legacy snapshot for convenience, and make
a client-encrypted backup whenever you change anything important, storing
its key separately. That way a bucket misconfiguration alone cannot expose
your vault.

## Operator checklist

- [ ] R2 bucket `openvault-backups` is **private** (no public access, no
      r2.dev / custom-domain public serving). Verify on the Cloudflare
      dashboard — this was never verifiable from code alone.
- [ ] Old global backups (`backups/<date>/…`, pre-H-BE-2) deleted by hand.
- [ ] Legacy snapshot responses carry the `legacy-server-snapshot` label —
      if a client shows a backup as "encrypted" without that distinction,
      it is out of date.
- [ ] Retention (30 days, `BACKUP_RETENTION_DAYS`) prunes both modes —
      they share the `backups/<userId>/` prefix.
