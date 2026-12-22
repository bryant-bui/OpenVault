-- Vault+ credential type metadata.
--
-- The single passcode wrapper can be created with a 6-digit PIN
-- (Extension) or a long passphrase (Android). The wrapped-key record
-- itself does not record which kind was used, so clients guessed from
-- their own platform and mislabelled the unlock prompt (e.g. Android
-- asked for the master password on a PIN-created safe).
--
-- NULL = legacy config created before this metadata existed. Clients
-- must treat NULL as "unknown" (offer both, never assume), and the
-- server backfills it only after a verifier-proved unlock or the next
-- credential change. This column is UX metadata only: it never
-- changes the KDF, wrapping, verifier, or lockout behaviour.
ALTER TABLE personal_safe_configs
  ADD COLUMN credential_type TEXT
  CHECK (credential_type IS NULL OR credential_type IN ('pin', 'passphrase'));
