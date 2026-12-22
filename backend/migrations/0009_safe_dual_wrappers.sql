-- Vault+ dual wrappers (Bùi, 2026-12-23).
--
-- Android never uses or shows a PIN: Android Vault+ unlocks with the
-- account Master Password (+ fingerprint). The Extension unlocks with
-- a 6-digit PIN or the Master Password. One Safe key therefore needs
-- up to two independent wrappers:
--   kind='master' — wrapped with the account master password
--                   (Android + Extension)
--   kind='pin'    — wrapped with a 6-digit PIN (Extension only)
-- The recovery-key wrapper stays on personal_safe_configs.
--
-- The legacy single passcode wrapper columns on
-- personal_safe_configs remain as the compatibility mirror for old
-- clients (new clients mirror the master wrapper there, so an old
-- Android build still unlocks with the master password and never
-- sees a PIN prompt). Legacy PIN-only / passphrase-only configs have
-- no rows here until a client migrates them after an authenticated
-- unlock (PIN on the Extension, master/recovery on Android).
--
-- verifier_hash is SHA-256 hex of the client-derived verifier, same
-- scheme as pin_verifier_hash: GET /safe/config never returns the
-- wrapped key; POST /safe/unlock-attempt releases it only after the
-- verifier proves the secret, under the shared failed-attempt /
-- cooldown / recovery-required counters on the config row.
CREATE TABLE IF NOT EXISTS personal_safe_wrappers (
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  kind TEXT NOT NULL CHECK (kind IN ('master', 'pin')),
  kdf_type INTEGER NOT NULL,
  kdf_iterations INTEGER NOT NULL,
  kdf_memory INTEGER,
  kdf_parallelism INTEGER,
  salt TEXT NOT NULL,
  encrypted_safe_key TEXT NOT NULL,
  verifier_hash TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, kind)
);
