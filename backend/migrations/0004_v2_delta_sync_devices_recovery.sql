-- OpenVault v2: Delta Sync tombstones, active device sessions, and Unified Emergency Kit
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS deleted_entities (
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  entity_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  deleted_at TEXT NOT NULL,
  PRIMARY KEY (user_id, entity_type, entity_id)
);

CREATE INDEX IF NOT EXISTS idx_deleted_entities_user_deleted
  ON deleted_entities(user_id, deleted_at);

CREATE INDEX IF NOT EXISTS idx_ciphers_user_revision
  ON ciphers(user_id, revision_date);

CREATE INDEX IF NOT EXISTS idx_folders_user_revision
  ON folders(user_id, revision_date);

ALTER TABLE refresh_tokens ADD COLUMN last_used_at TEXT;
ALTER TABLE refresh_tokens ADD COLUMN device_label TEXT;

ALTER TABLE users ADD COLUMN recovery_encrypted_key TEXT;
ALTER TABLE users ADD COLUMN recovery_salt TEXT;
ALTER TABLE users ADD COLUMN recovery_kdf_iterations INTEGER;
ALTER TABLE users ADD COLUMN recovery_verifier_hash TEXT;
