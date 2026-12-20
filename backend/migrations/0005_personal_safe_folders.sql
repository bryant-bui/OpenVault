-- OpenVault Vault+ empty folders, labels and filter preferences:
-- a folder/label is its own entity so it
-- survives having zero documents and syncs across devices. Only the
-- client-encrypted metadata (CipherString of {"v":1,"name":...} under
-- the Vault+ safe key) is stored; the server never sees folder names.
-- Documents keep carrying the encrypted folderName in their own
-- metadata for backward compatibility with older clients.
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS personal_safe_folders (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  encrypted_metadata TEXT NOT NULL,
  revision_date TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_safe_folders_user_created
  ON personal_safe_folders(user_id, created_at, id);

-- Vault+ labels ("gắn nhãn"): same encrypted-entity model as folders.
-- Metadata is a CipherString of {"v":1,"name":...,"color":...} under
-- the Vault+ safe key; assignments live inside each document's own
-- encrypted metadata, so the server never sees plaintext label names.
CREATE TABLE IF NOT EXISTS personal_safe_labels (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  encrypted_metadata TEXT NOT NULL,
  revision_date TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_safe_labels_user_created
  ON personal_safe_labels(user_id, created_at, id);

-- Vault+ filter-row preferences (order/visibility/deletions/pinned
-- labels+folders), one encrypted blob per user. Pinned names are
-- inside the CipherString, never plaintext on the server.
CREATE TABLE IF NOT EXISTS personal_safe_preferences (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  encrypted_metadata TEXT NOT NULL,
  revision_date TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
