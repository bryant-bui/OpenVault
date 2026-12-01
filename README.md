<div align="center">

<img src="docs/screenshots/banner.png" alt="OpenVault — Own your passwords. Encrypted everywhere." width="860" />

<br/>

<img src="docs/screenshots/icon.png" width="94" alt="OpenVault" />

# OpenVault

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
  <a href="https://deploy.workers.cloudflare.com/?url=https://github.com/bryant-bui/OpenVault/tree/main/backend"><img src="https://deploy.workers.cloudflare.com/button" alt="Deploy to Cloudflare" height="34" /></a>
  &nbsp;
  <a href="https://ko-fi.com/bryantbui"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Support me on Ko-fi" height="34" /></a>
</p>

<sub><b>English</b> · <a href="docs/readme/README.vi.md">Tiếng Việt</a></sub>

<br/>
<br/>

<img src="docs/screenshots/showcase/android-01-home.png" width="196" alt="Your vault, pinned and ready" />
<img src="docs/screenshots/showcase/android-02-detail.png" width="196" alt="Passwords, 2FA and passkeys" />
<img src="docs/screenshots/showcase/android-03-watchtower.png" width="196" alt="Local security health score" />
<img src="docs/screenshots/showcase/android-04-unlock.png" width="196" alt="Vault-door PIN and biometrics" />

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
<img src="docs/screenshots/android/04-unlock.png" width="196" alt="Android Vault-Door Unlock" />

<sub><b>Home</b> &nbsp;·&nbsp; <b>Item detail</b> &nbsp;·&nbsp; <b>Watchtower</b> &nbsp;·&nbsp; <b>Vault-door unlock</b></sub>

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

## Get started in 5 minutes (no code)

You do **not** need a terminal, Node.js, or programming experience to host your own OpenVault server. Everything runs in your browser using a free GitHub account and a free Cloudflare account.

> **Before you click:** Cloudflare's **Workers** and **D1** database are free with no card required. **R2** (used for Vault+ encrypted files and daily vault snapshots) includes 10 GB/month free, but Cloudflare asks you to add a payment method once in **R2 Object Storage** before your first deploy can create R2 buckets.

1. **Click Deploy to Cloudflare**

   [![Deploy to Cloudflare](https://deploy.workers.cloudflare.com/button)](https://deploy.workers.cloudflare.com/?url=https://github.com/bryant-bui/OpenVault/tree/main/backend)

   Sign in to **GitHub** and **Cloudflare** when prompted. Cloudflare copies the `backend/` folder into a new repository on your GitHub account, keeps the default deploy command (`npm run deploy` — which sets up the database tables and deploys the server), and turns on automatic redeploys whenever you push to `main`. Click **Deploy**.

   > *Note:* If the setup screen asks for `JWT_SIGNING_SECRET` and `PASSWORD_PEPPER`, you can enter two random strings right there (see Step 3) or add them in the Cloudflare dashboard right after deployment.

2. **Confirm your server and storage were created**

   In the Cloudflare Dashboard, open **Workers & Pages** and check that:
   - Worker **`openvault-api`** exists.
   - D1 database **`openvault-db`** exists under **Storage & Databases → D1 SQL Database** (all 3 schema migrations are applied automatically during deploy).
   - R2 buckets **`openvault-backups`** and **`openvault-safe`** exist under **R2 Object Storage** — click each bucket's **Settings** and make sure **Public Development URL** / public access is **disabled** (private by default).

3. **Add your 2 required secrets (and open signup briefly)**

   For safety, OpenVault **refuses to start** until two independent random secrets (at least 32 characters each; 48+ recommended) are configured:
   - **Without a terminal:** Open a trusted online password generator such as the [Bitwarden Password Generator](https://bitwarden.com/password-generator/). Set length to **48** (or more), include letters and numbers, and generate **two different** random strings. Never save them in Git or share them.
   - *(Technical option)* Run `node -e "console.log(require('node:crypto').randomBytes(48).toString('base64url'))"` twice in a terminal.

   Now open **Workers & Pages → `openvault-api` → Settings → Variables and Secrets** and click **Add**:
   - Add **`JWT_SIGNING_SECRET`** — choose type **Secret** and paste your first random string.
   - Add **`PASSWORD_PEPPER`** — choose type **Secret** and paste your second, different random string.
   - Find **`ALLOW_SIGNUP`** in the same list, edit it from `false` to **`true`** (temporarily, just so you can create your own account), and click **Save / Deploy**.

4. **Verify your server is alive**

   Open `https://openvault-api.<your-subdomain>.workers.dev/health` in your browser (you can copy the exact `*.workers.dev` URL from your Worker's **Overview** page). You should see:

   ```json
   {"status":"ok","service":"openvault-api"}
   ```

   *(Before the 2 secrets are added, the Worker intentionally returns a startup error instead of running with weak security.)*

5. **Connect the app and lock down signup**

   Open the **OpenVault Android app** or **Chrome extension**, choose **Create account** (or **Server URL** in settings), paste your `https://openvault-api.<your-subdomain>.workers.dev` URL, and register your personal account.

   Right after registering, return to **Workers & Pages → `openvault-api` → Settings → Variables and Secrets**, change **`ALLOW_SIGNUP`** back to **`false`**, confirm **`MAX_USERS`** is **`1`**, and save. Nobody else can ever register on your server.

### What the button does — and does NOT — do

- **Does automatically:** clones `backend/` to your GitHub account, enables Cloudflare Workers Builds auto-deploy on every push to `main`, provisions the `openvault-api` Worker (plus the daily `03:00 UTC` snapshot cron), creates D1 `openvault-db` + R2 `openvault-backups` & `openvault-safe`, and runs all 3 D1 migrations idempotently (`npm run deploy`).
- **Does NOT do:** generate your `JWT_SIGNING_SECRET` or `PASSWORD_PEPPER` (you create and paste them once), enable R2 billing on a brand-new Cloudflare account, temporarily set `ALLOW_SIGNUP=true` for your first sign-up, attach a custom domain (optional under **Settings → Domains & Routes**), or verify R2 bucket privacy settings for you.

## Download &amp; setup (technical users)

| Platform | Version | Status |
|---|---|---|
| Android 9.0+ | `0.0.1-alpha` | Supported (`io.openvault.app`) |
| Chrome / Edge / Brave (MV3) | `0.0.1` | Supported (`extension/dist`) |
| Cloudflare Workers Backend | `0.0.1` | Supported (`Workers + D1 + R2`) |

### Self-hosted backend (CLI)

Requires Node.js `>= 22.18` and a Cloudflare account. [`backend/cloudflare.config.ts`](backend/cloudflare.config.ts) is the canonical configuration for local `cf` workflows; [`backend/wrangler.toml`](backend/wrangler.toml) mirrors it for the Deploy button and Workers Builds (`npm run deploy:ci`, which uses `wrangler` because `cf d1 migrations apply` requires a static database UUID whereas CI targets the `DB` binding name).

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

> **Tip:** Set `ALLOW_SIGNUP: bindings.text("true")` temporarily in [`backend/cloudflare.config.ts`](backend/cloudflare.config.ts) (or via Dashboard) to register your personal account, then switch it back to `"false"` and run `cf deploy` again. Keep `backend/wrangler.toml` in sync with any changes to `backend/cloudflare.config.ts`.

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

Open `android/` in Android Studio or build a release APK directly with Gradle (JDK 17+):

```bash
cd android
./gradlew :app:assembleRelease
```

## What it does

<table>
<tr>
<td width="50%" valign="top">

### Android app

- Clean **1Password-inspired** Material 3 UI in OLED black and light mode, with adaptive **foldable &amp; tablet** two-pane layout
- **Vault-door unlock** with rotating keyhole, hardware Keystore biometrics and 6-digit PIN
- System-wide **`AutofillService`**, **1-tap Android 14+ Passkeys**, and built-in **2FA codes (TOTP)** with CameraX QR scanner
- **Vault+**: isolated secondary Personal Safe behind its own extra PIN, storing end-to-end encrypted files, IDs, PDFs and photos in R2
- **12 custom SecureNote types** (API Credential, Database, Server, SSH Key, WiFi Network, Bank Account, Crypto Wallet, Driver License, Medical Record, Membership, Reward Program, SSN — plus Notes, Software, Passport, ID Card)
- **Offline-first** encrypted Room cache, **Watchtower** health gauge, `FLAG_SECURE`, and English / Vietnamese UI

</td>
<td width="50%" valign="top">

### Chrome extension

- **Manifest V3** wide master-detail popup (`Ctrl+Shift+Y`) and persistent **Side Panel**
- **Instant autofill** (`Ctrl+Shift+L`), inline PIN/Master unlock, and password autosuggest for Logins, Cards, Identities, 2FA, and Basic Auth
- **MAIN-world WebAuthn Passkeys** synced encrypted across Chrome and Android
- **Vault+** panel for encrypted files/photos/PDFs with zoom preview and recovery key, plus all **12 custom SecureNote types**
- **Slide-over Password Generator**, local **Watchtower** score, and **3+3 segmented PIN** unlock
- One-click **Proton Pass** (ZIP / JSON / CSV) and **Bitwarden JSON** import, plus client-encrypted R2 backups

</td>
</tr>
<tr>
<td width="50%" valign="top">

### Zero-knowledge crypto

- Built around the **Bitwarden Official API &amp; Cryptographic Protocol** with shared test vectors in [`spec/test-vectors.json`](spec/test-vectors.json) verified in TypeScript and Kotlin
- Client-side **Argon2id** (64 MiB, 3 iterations, parallelism 4) or **PBKDF2-SHA256** (600,000 iterations)
- Type 2 **AES-256-CBC + HMAC-SHA256** constant-time Encrypt-then-MAC and raw RFC 5869 **HKDF-Expand** (`"enc"` / `"mac"`)
- ES256 **P-256 Passkeys**, 5-attempt **PIN self-destruct**, and AES-256-GCM **Vault+** file envelopes (`OVSF:v1`)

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
└── android/                 # Android App (Kotlin + Jetpack Compose + Room + Autofill + Passkeys)
```

## Security &amp; Privacy

Your master password, master key, and decrypted vault items **never leave your device**. Everything is encrypted client-side before sync, and `backend/src/services/backup.ts` excludes password hashes and active refresh tokens from daily R2 snapshots. Clipboards automatically clear after your chosen timeout, and PIN unlock wipes local PIN material after failed attempts.

On Android, `allowBackup="false"` blocks cloud backup extraction, `FLAG_SECURE` blocks screenshots and screen recordings by default, `USE_BIOMETRIC` binds vault unlocking to hardware-backed Android Keystore keys, `CAMERA` is requested solely when scanning 2FA QR codes, and `INTERNET` is used only to talk to your self-hosted Cloudflare Worker (plus optional website favicons, which can be disabled in Settings). See [`spec/crypto-spec.md`](spec/crypto-spec.md) for the full threat model and wire specification.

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
cd android
./gradlew :app:testDebugUnitTest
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
