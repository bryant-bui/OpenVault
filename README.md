<div align="center">

<img src="docs/screenshots/banner.png" alt="OpenVault — Own your passwords. Encrypted everywhere." width="860" />

<br/>

<img src="docs/screenshots/icon.png" width="94" alt="OpenVault" />

# OpenVault

> Android is the approved reference version. See [docs/android-reference.md](docs/android-reference.md) for the current brand, UI and behaviour spec that Extension and future platforms follow.
>
> Wave 1 (Android, backend, Rust core and Chrome Extension) is implemented. iOS and Desktop are on hold; see [docs/roadmap.md](docs/roadmap.md).

A free, open-source, zero-knowledge password manager for Android and Chrome.<br/>
Self-host your vault on Cloudflare Workers, unlock with biometrics or PIN, and autofill passwords, 2FA &amp; passkeys everywhere.

<br/>

<p>
  <img alt="Android 9.0+" src="https://img.shields.io/badge/Android-9.0%2B-3DDC84?style=flat&logo=android&logoColor=white" />
  <img alt="Chrome MV3" src="https://img.shields.io/badge/Chrome-MV3-4285F4?style=flat&logo=googlechrome&logoColor=white" />
  <img alt="Cloudflare Workers" src="https://img.shields.io/badge/Cloudflare-Workers%20%2B%20D1%20%2B%20R2-F38020?style=flat&logo=cloudflare&logoColor=white" />
  <a href="LICENSE"><img alt="License MIT" src="https://img.shields.io/badge/License-MIT-0C74F2?style=flat" /></a>
  <a href="https://github.com/bryant-bui/OpenVault/stargazers"><img alt="Stars" src="https://img.shields.io/github/stars/bryant-bui/OpenVault?style=flat&color=60A5FA&labelColor=181717&logo=github" /></a>
</p>

<p>
  <a href="https://ko-fi.com/bryantbui"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Support me on Ko-fi" height="34" /></a>
</p>


<br/>
<br/>

<img src="docs/screenshots/showcase/android-01-home.png" width="196" alt="Your vault, pinned and ready" />
<img src="docs/screenshots/showcase/android-02-detail.png" width="196" alt="Passwords, 2FA and passkeys" />
<img src="docs/screenshots/showcase/android-03-watchtower.png" width="196" alt="Local security health score" />
<img src="docs/screenshots/showcase/android-04-unlock.png" width="196" alt="Fingerprint and master-password unlock" />

<br/>

<img src="docs/screenshots/showcase/ext-01-vault.png" width="400" alt="Master-detail vault and instant autofill" />
<img src="docs/screenshots/showcase/ext-02-generator.png" width="400" alt="Slide-over generator and live 2FA" />

<br/>

<details>
<summary><sub><b>Plain screenshots</b>, straight from the Android app &amp; Chrome extension</sub></summary>
<br/>

<img src="docs/screenshots/android/01-home.png" width="196" alt="Android Home" />
<img src="docs/screenshots/android/02-detail.png" width="196" alt="Android Item Detail" />
<img src="docs/screenshots/android/03-watchtower.png" width="196" alt="Android Watchtower" />
<img src="docs/screenshots/android/04-unlock.png" width="196" alt="Android Unlock" />

<sub><b>Home</b> &nbsp;·&nbsp; <b>Item detail</b> &nbsp;·&nbsp; <b>Watchtower</b> &nbsp;·&nbsp; <b>Unlock</b></sub>

<br/>
<br/>

<img src="docs/screenshots/android/05-items.png" width="196" alt="Android Items and Folders" />
<img src="docs/screenshots/android/06-generator.png" width="196" alt="Android Password Generator" />
<img src="docs/screenshots/android/07-onboarding.png" width="196" alt="Android Onboarding" />
<img src="docs/screenshots/android/08-home-light.png" width="196" alt="Android Light Theme" />

<sub><b>Items &amp; folders</b> &nbsp;·&nbsp; <b>Generator</b> &nbsp;·&nbsp; <b>Onboarding</b> &nbsp;·&nbsp; <b>Light mode</b></sub>

<br/>
<br/>

<img src="docs/screenshots/extension/01-vault-dark.png" width="390" alt="Extension Master-Detail Vault (Dark)" />
<img src="docs/screenshots/extension/02-generator-dark.png" width="390" alt="Extension Slide-Over Generator" />

<sub><b>Vault &amp; 2FA detail (Dark)</b> &nbsp;·&nbsp; <b>Slide-over password generator</b></sub>

<br/>
<br/>

<img src="docs/screenshots/extension/03-watchtower-dark.png" width="390" alt="Extension Watchtower Security" />
<img src="docs/screenshots/extension/04-unlock-dark.png" width="390" alt="Extension 3+3 PIN Unlock" />

<sub><b>Watchtower audit</b> &nbsp;·&nbsp; <b>3+3 PIN unlock</b></sub>

<br/>
<br/>

<img src="docs/screenshots/extension/05-vault-light.png" width="430" alt="Extension Vault (Light)" />
&nbsp;
<img src="docs/screenshots/extension/06-sidepanel-dark.png" width="202" alt="Extension Persistent Side Panel" />

<sub><b>Light mode popup</b> &nbsp;·&nbsp; <b>Persistent Chrome Side Panel</b></sub>

</details>

</div>

## Self-hosting

OpenVault runs on your own Cloudflare Workers + D1 + R2 account using the `cf` CLI. See [Download &amp; setup](#download--setup) below for step-by-step instructions.

## Download &amp; setup

| Platform | Version | Status |
|---|---|---|
| Android 9.0+ | `0.0.2-alpha` | Supported (`io.openvault.app`) |
| Chrome / Edge / Brave (MV3) | `0.0.2` | Supported (`extension/dist`) |
| Cloudflare Workers Backend | `0.0.2-alpha` | Supported (`Workers + D1 + R2`) |

### Self-hosted backend (CLI)

Requires Node.js `>= 22.18` and a Cloudflare account (Free tier covers Workers + D1; R2 Free 10 GB requires a payment method on file). Configured via [`backend/cloudflare.config.ts`](backend/cloudflare.config.ts).

```bash
npm install --global cf
cf auth login

cd backend
# Create D1 database and R2 buckets (change apac to your closest region if desired)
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

> **Tip:** Set `ALLOW_SIGNUP: bindings.text("true")` temporarily in [`backend/cloudflare.config.ts`](backend/cloudflare.config.ts) (or via Dashboard) to register your personal account, then switch it back to `"false"` and run `cf deploy` again.

### Production secrets &amp; rotation checklist

The Worker fails fast at startup if required secrets are missing or shorter than 32 characters (`validateRequiredSecrets` in [`backend/src/security/env-validation.ts`](backend/src/security/env-validation.ts)):

- [ ] `JWT_SIGNING_SECRET` — ≥32 random chars (48+ recommended). Set via Dashboard or `npx wrangler secret put JWT_SIGNING_SECRET --name openvault-api` (or `cf deploy --secrets-file`).
- [ ] `PASSWORD_PEPPER` — ≥32 random chars, independent of `JWT_SIGNING_SECRET`.
- [ ] `JWT_SIGNING_SECRET_PREVIOUS` — optional during JWT rotation only: set to the old secret (≥32 chars) **before** deploying the new `JWT_SIGNING_SECRET`, then remove on the next deploy. Rotating `PASSWORD_PEPPER` invalidates stored server password hashes and should only be done alongside a master-password change.
- [ ] `ALLOW_SIGNUP=false` and `MAX_USERS=1` after your personal account is registered.
- [ ] R2 buckets (`openvault-backups`, `openvault-safe`) **not public** on the Cloudflare dashboard (see [`docs/backup-encryption.md`](docs/backup-encryption.md)).
- [ ] Test values in [`backend/vitest.config.ts`](backend/vitest.config.ts) are test-only for Miniflare and must never be used in production.

### Chrome extension

```bash
npm install
npm run build:extension
```

1. Open `chrome://extensions/` in Chrome, Edge, or Brave.
2. Enable **Developer mode** in the top-right corner.
3. Click **Load unpacked** and select `extension/dist`.
4. Pin **OpenVault** to your toolbar and connect to your Cloudflare Worker URL.

### Android app

Open `apps/openvault_app/` in Android Studio or build the Flutter Android app (Flutter stable, JDK 21):

```bash
cd apps/openvault_app
flutter pub get
flutter build apk --release --split-per-abi
```

## What it does

<table>
<tr>
<td width="50%" valign="top">

### Android app

- Flat Liquid Glass UI with System / Light / Dark themes and adaptive **foldable &amp; tablet** layouts
- **Fingerprint or master-password unlock**, with biometric prompts bound to hardware-backed Android Keystore operations
- System-wide **`AutofillService`**, **1-tap Android 14+ Passkeys**, and built-in **2FA codes (TOTP)** with CameraX QR scanner
- **Vault+**: isolated encrypted document safe unlocked by fingerprint or master password, storing files, IDs, PDFs and photos in R2
- **17 item templates** covering logins, cards, bank and crypto accounts, memberships, identity documents, notes, software licences, SSH/API/server credentials and Wi-Fi
- **Offline-first** encrypted on-device cache, **Watchtower** health checks, `FLAG_SECURE`, and English / Vietnamese UI

</td>
<td width="50%" valign="top">

### Chrome extension

- **Manifest V3** wide master-detail popup (`Ctrl+Shift+Y`) and persistent **Side Panel**
- **Instant autofill** (`Ctrl+Shift+L`) and password autosuggest for Logins, Cards, Identities, 2FA, and Basic Auth; locked-vault unlock happens in the trusted extension popup, never in a web page
- **MAIN-world WebAuthn Passkeys** synced encrypted across Chrome and Android
- **Vault+** panel for encrypted files/photos/PDFs with zoom preview and recovery key, plus all **17 item templates**
- **Slide-over Password Generator**, local **Watchtower** score, and **3+3 segmented PIN** unlock
- Chrome, 1Password and Bitwarden import, plus client-encrypted backups

</td>
</tr>
<tr>
<td width="50%" valign="top">

### Zero-knowledge crypto

- Built around the **Bitwarden Official API &amp; Cryptographic Protocol** with shared test vectors in [`spec/test-vectors.json`](spec/test-vectors.json) verified across the TypeScript and Flutter clients
- Client-side **Argon2id** (64 MiB, 3 iterations, parallelism 4) or **PBKDF2-SHA256** (600,000 iterations)
- Type 2 **AES-256-CBC + HMAC-SHA256** constant-time Encrypt-then-MAC and raw RFC 5869 **HKDF-Expand** (`"enc"` / `"mac"`)
- ES256 **P-256 Passkeys**, attempt-limited PIN unlock, and AES-256-GCM **Vault+** file envelopes (`OVSF:v1`)

</td>
<td width="50%" valign="top">

### Self-hosted backend

- Serverless at near-zero cost on **Cloudflare Workers** (Hono) + **D1** (SQLite) + **R2**
- Daily **Zero-Knowledge R2 Snapshots** (`03:00 UTC` Cron) with SHA-256 checksums, 30-day retention, and client-encrypted `.ovbk` uploads
- Single-user lock (`MAX_USERS=1`) and `ALLOW_SIGNUP=false` lockdown
- Per-user salted **PBKDF2-SHA256** + Worker pepper (`timingSafeEqual`), `security_stamp`-bound JWTs, rotating refresh tokens with **replay-theft family revocation**, and D1 rate limiting

</td>
</tr>
</table>

## Architecture

```text
OpenVault/
├── spec/                    # Bitwarden-compatible crypto specification & shared test vectors
├── packages/crypto-core/    # Shared TypeScript crypto engine (Argon2id/PBKDF2, Type 2, TOTP, Passkey, Importers)
├── backend/                 # Cloudflare Workers (Hono) + D1 (SQLite) + R2 Daily Cron Backups
├── extension/               # Chrome Extension (Manifest V3, React 19 + Tailwind CSS v4)
└── apps/openvault_app/      # Flutter app (Android reference; Autofill + Passkeys)
```

## Security &amp; Privacy

Your master password, master key, and decrypted vault items **never leave your device**. Everything is encrypted client-side before sync, and `backend/src/services/backup.ts` excludes password hashes and active refresh tokens from daily R2 snapshots. Clipboards automatically clear after your chosen timeout, and PIN unlock is attempt-limited and temporarily locked after repeated failures.

On Android, `allowBackup="false"` blocks cloud backup extraction, `FLAG_SECURE` blocks screenshots and screen recordings by default, `USE_BIOMETRIC` binds vault unlocking to hardware-backed Android Keystore keys, `CAMERA` is requested solely when scanning 2FA QR codes, and `INTERNET` is used only to talk to your self-hosted Cloudflare Worker (plus optional website favicons, which can be disabled in Settings). See [`docs/crypto-spec.md`](docs/crypto-spec.md) for the full threat model and wire specification.

## Contributing

Bug reports, feature ideas, and pull requests are welcome. For major changes, open an issue first to discuss the design.

```bash
# Install workspace dependencies and run all TypeScript checks & unit tests
npm install
npm run typecheck
npm test

# Run local Cloudflare Workers + D1 dev server
cp backend/.dev.vars.example backend/.dev.vars
cd backend
npx cf d1 migrations apply openvault-db --local
npx cf dev

# Run Android unit & crypto-vector tests
cd apps/openvault_app
flutter analyze
flutter test
```

## License

OpenVault is open-source software licensed under the [MIT License](LICENSE).

## Star history

<a href="https://www.star-history.com/?repos=bryant-bui%2FOpenVault&type=date&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=bryant-bui/OpenVault&type=date&theme=dark&legend=top-left" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=bryant-bui/OpenVault&type=date&legend=top-left" />
   <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=bryant-bui/OpenVault&type=date&legend=top-left" />
 </picture>
</a>
