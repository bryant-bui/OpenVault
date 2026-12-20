-- Username-or-email login: the account username becomes a server-side
-- login identifier (previously it only lived in the encrypted profile
-- item, so the server could not look an account up by username).
-- NULL for existing accounts until the client backfills it after an
-- authenticated sign-in; username login only works once the account
-- also has a random kdf_salt (legacy email-salt accounts migrate on
-- that same sign-in, see POST /api/accounts/username-login).
ALTER TABLE users ADD COLUMN username TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_username
  ON users (username) WHERE username IS NOT NULL;
