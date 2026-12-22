-- Track immutable refresh-token family creation time so daily pruning of
-- old revoked rows cannot bypass REFRESH_FAMILY_MAX_AGE_DAYS or shift
-- firstLoginAt in /api/accounts/devices.
ALTER TABLE refresh_tokens ADD COLUMN family_created_at TEXT;
UPDATE refresh_tokens SET family_created_at = created_at WHERE family_created_at IS NULL;
