<div align="center">

<img src="docs/screenshots/icon.png" width="96" alt="OpenVault logo" />

# OpenVault

**Own your passwords. Encrypted everywhere.**

A free, open-source, zero-knowledge password manager for Android and Chrome.
Your vault is encrypted on your device and stored on a Cloudflare server **you** control.

<p>
  <img alt="Version 0.0.2-alpha" src="https://img.shields.io/badge/version-0.0.2--alpha-2563EB?style=flat" />
  <img alt="Android 9.0+" src="https://img.shields.io/badge/Android-9.0%2B-3DDC84?style=flat&logo=android&logoColor=white" />
  <img alt="Chrome MV3" src="https://img.shields.io/badge/Chrome-MV3-4285F4?style=flat&logo=googlechrome&logoColor=white" />
  <img alt="Cloudflare Workers" src="https://img.shields.io/badge/Cloudflare-Workers%20%2B%20D1%20%2B%20R2-F38020?style=flat&logo=cloudflare&logoColor=white" />
  <a href="LICENSE"><img alt="License MIT" src="https://img.shields.io/badge/License-MIT-2563EB?style=flat" /></a>
</p>

<p>
  <a href="https://github.com/bryant-bui/OpenVault/releases">Download</a> ·
  <a href="#self-hosting">Self-host</a> ·
  <a href="docs/roadmap.md">Roadmap</a> ·
  <a href="SECURITY.md">Security</a>
</p>

<img src="docs/screenshots/android/01-home.png" width="210" alt="OpenVault Android home with demo data" />
<img src="docs/screenshots/android/02-vault-plus.png" width="210" alt="Vault+ encrypted documents with demo data" />
<img src="docs/screenshots/android/03-watchtower.png" width="210" alt="Watchtower security health" />
<img src="docs/screenshots/android/04-unlock.png" width="210" alt="OpenVault unlock screen" />

<br />

<img src="docs/screenshots/extension/01-vault-dark.png" width="420" alt="OpenVault Chrome extension vault with demo data" />
<img src="docs/screenshots/extension/02-vault-plus-dark.png" width="420" alt="Vault+ in the Chrome extension with demo data" />

<sub>Screenshots use demo data only.</sub>

</div>

## Why OpenVault

Most password managers store your vault on their servers. OpenVault stores it on
**your own Cloudflare Workers + D1 + R2** account, and everything is encrypted
on your device before it syncs. The server only ever sees encrypted data —
that is what zero-knowledge means, and the code is open so you can check it.

- No OpenVault account, subscription, or ads.
- Android and Chrome stay in sync through your server.
- iOS and Desktop are on hold — see the [roadmap](docs/roadmap.md).

## Features

### Android

- Flat design with System / Light / Dark themes, Be Vietnam Pro, and
  English / Vietnamese UI.
- Fingerprint or master-password unlock, system Autofill, passkeys, and
  built-in 2FA codes (TOTP) with QR scanning.
- **Vault+**: a separately locked encrypted document safe for files, IDs,
  PDFs, and photos, with its own credential and recovery key.
- Logins, cards, identities, secure notes, Wi-Fi, software licences, and more
  item types, plus folders, favorites, and search.
- Offline-first encrypted cache and a local Watchtower health check.

### Chrome extension

- Manifest V3 popup and Side Panel with a wide master-detail vault.
- Autofill for logins, cards, identities, 2FA, and Basic Auth. Locked-vault
  unlock always happens in the trusted extension popup, never in a web page.
- Passkeys, password generator, Watchtower, and Vault+ documents.
- Import from Bitwarden, Chrome, and 1Password; client-encrypted backups.

### Security

- Bitwarden-compatible cryptography with shared test vectors in
  [`spec/test-vectors.json`](spec/test-vectors.json).
- Argon2id or PBKDF2-SHA256 key derivation; AES-256-CBC + HMAC-SHA256
  Encrypt-then-MAC for vault items; AES-256-GCM envelopes for Vault+ files.
- Your master password and decrypted items never leave your device.
- See [`docs/crypto-spec.md`](docs/crypto-spec.md) for the threat model and
  [SECURITY.md](SECURITY.md) to report a vulnerability privately.

## Download & setup

| Platform | Version | Status |
|---|---|---|
| Android 9.0+ | `0.0.2-alpha` | Supported |
| Chrome / Edge / Brave (MV3) | `0.0.2` | Supported |
| Cloudflare Workers backend | `0.0.2-alpha` | Supported |

Prebuilt Android and extension builds are on the
[Releases page](https://github.com/bryant-bui/OpenVault/releases).
You still need your own backend below — OpenVault has no hosted service.

## Self-hosting

Requires Node.js `>= 22.18` and a Cloudflare account (Free tier covers
Workers + D1; R2 Free 10 GB requires a payment method on file).
Configured via [`backend/cloudflare.config.ts`](backend/cloudflare.config.ts).

```bash
npm install --global cf
cf auth login

cd backend
# Create D1 database and R2 buckets (change apac to your closest region)
cf d1 create --name openvault-db --primary-location-hint apac
cf r2 buckets create --name openvault-backups --location-hint apac
cf r2 buckets create --name openvault-safe --location-hint apac

# Apply D1 migrations remotely using the UUID returned by `cf d1 create`
cf d1 migrations apply <YOUR_D1_DATABASE_UUID> --dir ./migrations

# Provision secrets, deploy Worker, then delete the temporary file
node -e "const c=require('node:crypto'),fs=require('node:fs'); fs.writeFileSync('.secrets.tmp.json', JSON.stringify({ JWT_SIGNING_SECRET: c.randomBytes(48).toString('base64url'), PASSWORD_PEPPER: c.randomBytes(48).toString('base64url') }), { mode: 0o600 });"
cf deploy --secrets-file .secrets.tmp.json
rm .secrets.tmp.json
```

> **Tip:** Set `ALLOW_SIGNUP: bindings.text("true")` temporarily in
> [`backend/cloudflare.config.ts`](backend/cloudflare.config.ts) (or via
> Dashboard) to register your personal account, then switch it back to
> `"false"` and run `cf deploy` again.

### Production secrets checklist

The Worker fails fast at startup if required secrets are missing or shorter
than 32 characters:

- [ ] `JWT_SIGNING_SECRET` — ≥32 random chars (48+ recommended).
- [ ] `PASSWORD_PEPPER` — ≥32 random chars, independent of the JWT secret.
- [ ] `JWT_SIGNING_SECRET_PREVIOUS` — only during JWT rotation; remove after.
- [ ] `ALLOW_SIGNUP=false` and `MAX_USERS=1` after registering your account.
- [ ] R2 buckets (`openvault-backups`, `openvault-safe`) **not public**
  (see [`docs/backup-encryption.md`](docs/backup-encryption.md)).
- [ ] Test values in [`backend/vitest.config.ts`](backend/vitest.config.ts)
  are test-only and must never be used in production.

### Chrome extension (from source)

```bash
npm install
npm run build:extension
```

1. Open `chrome://extensions/` in Chrome, Edge, or Brave.
2. Enable **Developer mode**.
3. Click **Load unpacked** and select `extension/dist`.
4. Pin **OpenVault** and connect to your Cloudflare Worker URL.

### Android app (from source)

```bash
cd apps/openvault_app
flutter pub get
flutter build apk --release --split-per-abi
```

## Architecture

```text
OpenVault/
├── spec/                    # Crypto specification & shared test vectors
├── packages/crypto-core/    # Shared TypeScript crypto engine
├── crates/openvault-core/   # Shared Rust core (Flutter FFI)
├── backend/                 # Cloudflare Workers (Hono) + D1 + R2
├── extension/               # Chrome Extension (Manifest V3)
└── apps/openvault_app/      # Flutter Android app
```

## Contributing

Bug reports, feature ideas, and pull requests are welcome. For major changes,
open an issue first to discuss the design.

```bash
npm install
npm run typecheck
npm test

cd apps/openvault_app
flutter analyze
flutter test
```

## License

OpenVault is open-source software licensed under the [MIT License](LICENSE).

[Support the project on Ko-fi](https://ko-fi.com/bryantbui)
