// CANONICAL Cloudflare Workers configuration (used by `cf dev`, `cf build`, `cf deploy`, `cf workers types`, and Vitest).
// `backend/wrangler.toml` is a 1-for-1 mirror maintained for the "Deploy to Cloudflare" button and Workers Builds (`npm run deploy:ci`).
// Any change to worker name, entrypoint, compatibility settings, observability, triggers, bindings, or vars MUST be mirrored in `backend/wrangler.toml`.

import { bindings, defineConfig, triggers } from "cf/config";

export default defineConfig({
  worker: {
    name: "openvault-api",
    entrypoint: "./src/index.ts",
    compatibilityDate: "2026-11-23",
    compatibilityFlags: ["nodejs_compat"],
    observability: {
      enabled: true,
      redactQueryString: true,
      logs: {
        enabled: true,
        headSamplingRate: 1,
      },
      traces: {
        enabled: true,
        headSamplingRate: 0.1,
      },
    },
    triggers: [
      // Daily automated encrypted D1 -> R2 snapshot at 03:00 UTC
      triggers.scheduled({ schedule: "0 3 * * *" }),
    ],
    env: {
      DB: bindings.d1({
        name: "openvault-db",
      }),
      BACKUPS: bindings.r2({
        name: "openvault-backups",
      }),
      SAFE_FILES: bindings.r2({
        name: "openvault-safe",
      }),
      // Set ALLOW_SIGNUP to "false" after registering your personal account
      // H-BE-1: registration is CLOSED by default. An open default lets
      // anyone who finds the instance first occupy its (usually single)
      // user slot. Enable temporarily to create an account, then disable.
      ALLOW_SIGNUP: bindings.text("false"),
      // Hard cap on total registered users for personal self-hosting
      MAX_USERS: bindings.text("1"),
      // CORS allowlist (M-BE-2): comma-separated exact https:// origins
      // allowed to call this API from a browser. Empty = deny all.
      ALLOWED_ORIGINS: bindings.text(""),
      // Official browser-extension ids allowed via chrome-/moz-extension://
      // origins (comma-separated). Empty = no extension origin allowed.
      OFFICIAL_EXTENSION_IDS: bindings.text(""),
      // Allow http://localhost:* / http://127.0.0.1:* CORS origins (local
      // dev only). Default "false".
      ALLOW_LOCALHOST_CORS: bindings.text("false"),
      // Per-user quotas (M-BE-7)
      MAX_CIPHERS_PER_USER: bindings.text("10000"),
      MAX_SAFE_BYTES_PER_USER: bindings.text("104857600"),
      MAX_IMPORTS_PER_DAY: bindings.text("10"),
      // Explicit JSON/form body size cap in bytes (M-BE-7)
      MAX_JSON_BODY_BYTES: bindings.text("10485760"),
      // Audit-log retention in days (M-BE-9, pruned by the daily cron)
      AUDIT_LOG_RETENTION_DAYS: bindings.text("90"),
      // Absolute lifetime of a refresh-token family in days (M-BE-5)
      REFRESH_FAMILY_MAX_AGE_DAYS: bindings.text("90"),
      ACCESS_TOKEN_TTL_SECONDS: bindings.text("3600"),
      REFRESH_TOKEN_TTL_DAYS: bindings.text("30"),
      BACKUP_RETENTION_DAYS: bindings.text("30"),
      // Max bytes for a client-encrypted backup envelope upload (25 MiB)
      MAX_CLIENT_BACKUP_BYTES: bindings.text("26214400"),
      SAFE_MAX_FILE_BYTES: bindings.text("5242880"),
      SAFE_MAX_THUMB_BYTES: bindings.text("131072"),
      SAFE_TRASH_RETENTION_DAYS: bindings.text("30"),
      SERVER_KDF_ITERATIONS: bindings.text("100000"),
      // Provision via Cloudflare secrets (never commit plaintext secrets)
      JWT_SIGNING_SECRET: bindings.secret(),
      PASSWORD_PEPPER: bindings.secret(),
    },
  },
});
