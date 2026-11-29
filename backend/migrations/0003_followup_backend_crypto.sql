-- OpenVault follow-up: Vault+ PIN verifier, random KDF salt, client-encrypted backups
-- Base: branch fix/openvault-security-audit-all (commit fda51b17).
-- All columns are nullable / defaulted so existing rows keep working:
--   * users.kdf_salt NULL       -> legacy email-derived KDF salt (Bitwarden compat)
--   * personal_safe_configs.pin_verifier_hash NULL -> legacy unlock-attempt
--     flow (client-reported success); set on setup / passcode change /
--     recovery when the client sends a verifier (see spec §9.6).

ALTER TABLE users ADD COLUMN kdf_salt TEXT;

ALTER TABLE personal_safe_configs ADD COLUMN pin_verifier_hash TEXT;
