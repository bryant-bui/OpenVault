<div align="center">

<img src="docs/screenshots/banner.png" width="100%" alt="OpenVault Android Home and Chrome Extension in Light Mode with demo data" />

# OpenVault

**A self-hosted, zero-knowledge password manager for Android and Chrome.**

Your vault is encrypted on your device, synced through a Cloudflare backend you control, and decrypted only where you use it.

[![Version](https://img.shields.io/badge/version-0.0.2--alpha-003BC3?style=flat-square)](https://github.com/bryant-bui/OpenVault/releases)
[![Android](https://img.shields.io/badge/Android-9.0%2B-1B8C57?style=flat-square&logo=android&logoColor=white)](#android)
[![Chrome MV3](https://img.shields.io/badge/Chrome-MV3-2454E8?style=flat-square&logo=googlechrome&logoColor=white)](#chrome-extension)
[![License: MIT](https://img.shields.io/badge/license-MIT-101828?style=flat-square)](LICENSE)

[Download](https://github.com/bryant-bui/OpenVault/releases) ·
[Self-host](#self-hosting) ·
[Security](SECURITY.md) ·
[Roadmap](docs/roadmap.md)

</div>

## Why OpenVault?

Most password managers ask you to trust their cloud. OpenVault takes a different route:

- **You own the backend.** Sync runs on your Cloudflare Workers, D1 and R2 account.
- **The server stores ciphertext.** Your master password and decrypted vault never leave your device.
- **Android and Chrome work together.** Autofill, passkeys, 2FA codes, Watchtower and Vault+ stay in sync.
- **No hosted OpenVault account.** No subscription, ads or tracking service is required.
- **Open source.** The cryptography, clients and backend can be inspected and tested.

> OpenVault is currently alpha software. Keep an encrypted backup and your recovery key somewhere safe.

## What is included

### Android

- Master-password and strong-fingerprint unlock. Android never uses a PIN.
- System Autofill and Credential Manager passkeys.
- Built-in TOTP authenticator with QR scanning.
- Seventeen item types, including logins, payment cards, identities, secure notes, Wi-Fi, SSH keys, API credentials and membership cards.
- Folders, favourites, search, trash, recovery codes and encrypted offline cache.
- Watchtower checks for weak, reused and exposed passwords, missing 2FA and missing passkeys.
- System, Light and Dark themes in English and Vietnamese.

### Chrome Extension

- Manifest V3 popup and Side Panel with a master-detail vault.
- Autofill for logins, cards, identities, TOTP and Basic Auth.
- Passkeys, password generator, Watchtower and in-page save/update prompts.
- Vault unlock happens in the trusted extension popup, never through a PIN field inside a web page.
- Import from Bitwarden, Chrome and 1Password.
- Client-encrypted backup and export.

### Vault+

Vault+ is a separately locked encrypted safe for identity documents, PDFs, photos and other sensitive files.

- 10 GB total quota and a 5 MB limit per file.
- Files are encrypted on the device before upload.
- Folders, categories, favourites, search, trash and document preview.
- Android unlocks Vault+ with the master password and fingerprint.
- The Extension can unlock Vault+ with a PIN or the master password.
- A recovery key can restore access without sending the plaintext key to the server.

## Security model

OpenVault uses Bitwarden-compatible cryptography and shared test vectors:

- Argon2id or PBKDF2-SHA256 key derivation.
- AES-256-CBC with HMAC-SHA256 Encrypt-then-MAC for vault items.
- AES-256-GCM envelopes for Vault+ files.
- On-device decryption in the Android app and Chrome Extension.
- HIBP checks use the k-anonymity range protocol: only the first five hash characters leave the device through your backend, and the remaining comparison happens locally.
- Encrypted server backups and recovery flows.

Read the [cryptography specification](docs/crypto-spec.md), [backup encryption notes](docs/backup-encryption.md) and [security policy](SECURITY.md) for details. Report vulnerabilities privately through GitHub Security Advisories.

## Architecture

```text
Android app ─────┐
                 │  encrypted sync
Chrome Extension ┼──────────────► Cloudflare Worker ──► D1 metadata
                 │                         └──────────► R2 encrypted files/backups
Decryption stays ┘
on your device
```

| Area | Technology |
|---|---|
| Android | Flutter, Kotlin system bridges, Rust crypto core |
| Extension | TypeScript, React, Chrome Manifest V3 |
| Backend | Cloudflare Workers, D1, R2 |
| Shared cryptography | Rust and TypeScript implementations with shared vectors |

## Download

Prebuilt Android and Extension packages are published on the [Releases page](https://github.com/bryant-bui/OpenVault/releases).

| Platform | Current version | Status |
|---|---:|---|
| Android 9.0+ | `0.0.2-alpha` | Supported |
| Chrome / Edge / Brave | `0.0.2` | Supported |
| Cloudflare backend | `0.0.2-alpha` | Self-hosted |
| iOS / Desktop | — | On hold |

OpenVault has no hosted service, so a backend is required for sync.

## Self-hosting

You need Node.js `>= 22.18` and a Cloudflare account. Workers and D1 fit the Free tier; R2 provides 10 GB free storage but requires a payment method on file.

```bash
npm install --global cf
cf auth login

cd backend
cf d1 create --name openvault-db --primary-location-hint apac
cf r2 buckets create --name openvault-backups --location-hint apac
cf r2 buckets create --name openvault-safe --location-hint apac

# Use the UUID returned by `cf d1 create`.
cf d1 migrations apply <YOUR_D1_DATABASE_UUID> --dir ./migrations

node -e "const c=require('node:crypto'),fs=require('node:fs'); fs.writeFileSync('.secrets.tmp.json', JSON.stringify({ JWT_SIGNING_SECRET: c.randomBytes(48).toString('base64url'), PASSWORD_PEPPER: c.randomBytes(48).toString('base64url') }), { mode: 0o600 });"
cf deploy --secrets-file .secrets.tmp.json
rm .secrets.tmp.json
```

Temporarily set `ALLOW_SIGNUP` to `true` in [`backend/cloudflare.config.ts`](backend/cloudflare.config.ts), register your account, then set it back to `false`, keep `MAX_USERS=1`, and deploy again.

Before using the backend in production, confirm:

- `JWT_SIGNING_SECRET` and `PASSWORD_PEPPER` are independent random secrets of at least 32 characters.
- Both R2 buckets are private.
- Signup is closed after registration.
- Test secrets from the repository are never reused in production.

## Build from source

### Chrome Extension

```bash
npm install
npm run build:extension
```

Open `chrome://extensions/`, enable **Developer mode**, choose **Load unpacked**, and select `extension/dist`.

### Android

```bash
cd apps/openvault_app
flutter pub get
flutter build apk --release --split-per-abi
```

Release signing requires your own local Android signing configuration.

## Development

```bash
npm install
npm run typecheck
npm test

cd apps/openvault_app
flutter analyze
flutter test
```

## Roadmap

Wave 1 covers Android, the Chrome Extension and the Cloudflare backend. iOS and Desktop are intentionally on hold until Wave 1 has been verified in real use and a new release is published. See the [roadmap](docs/roadmap.md).

## Contributing

Bug reports, security reports and pull requests are welcome. For a major change, open an issue first so the security and data-flow implications can be reviewed before implementation.

## License

OpenVault is released under the [MIT License](LICENSE).

<div align="center">

**Your passwords. Your server. Encrypted everywhere.**

</div>
