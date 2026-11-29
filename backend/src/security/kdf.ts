/**
 * Minimum KDF floors for NEW accounts / NEW Vault+ setups.
 *
 * Bitwarden-compatible defaults are PBKDF2-SHA256 600,000 iterations and
 * Argon2id t=3 / m=64 MiB / p=4. Previously the server accepted Argon2id
 * t=1 / m=15 MiB and PBKDF2 100,000 at registration, which is far below the
 * defaults every current client already sends.
 *
 * Legacy accounts (created before these floors) keep working: their stored
 * KDF config is honoured at login/prelogin. Only NEW registrations and NEW
 * Vault+ setups / passcode changes must meet the floors below.
 */
export const MIN_NEW_PBKDF2_ITERATIONS = 600_000;
export const MAX_PBKDF2_ITERATIONS = 2_000_000;
export const MIN_LEGACY_PBKDF2_ITERATIONS = 100_000;
export const MIN_NEW_ARGON2_ITERATIONS = 3;
export const MAX_ARGON2_ITERATIONS = 10;
export const MIN_NEW_ARGON2_MEMORY_MIB = 64;
export const MAX_ARGON2_MEMORY_MIB = 1024;
export const MIN_ARGON2_PARALLELISM = 1;
export const MAX_ARGON2_PARALLELISM = 16;

export function validateNewKdfConfig(
  kdfType: number,
  kdfIterations: number,
  kdfMemory: number | null | undefined,
  kdfParallelism: number | null | undefined,
): string | null {
  if (kdfType === 0) {
    if (
      kdfIterations < MIN_NEW_PBKDF2_ITERATIONS ||
      kdfIterations > MAX_PBKDF2_ITERATIONS
    ) {
      return `PBKDF2 iterations for a new account must be between ${MIN_NEW_PBKDF2_ITERATIONS.toLocaleString("en-US")} and ${MAX_PBKDF2_ITERATIONS.toLocaleString("en-US")}`;
    }
    return null;
  }
  if (kdfType === 1) {
    if (kdfIterations < MIN_NEW_ARGON2_ITERATIONS || kdfIterations > MAX_ARGON2_ITERATIONS) {
      return `Argon2id iterations for a new account must be between ${MIN_NEW_ARGON2_ITERATIONS} and ${MAX_ARGON2_ITERATIONS}`;
    }
    // Clients omit memory/parallelism when they mean the defaults (64 MiB / 4).
    const mem = kdfMemory ?? 64;
    const par = kdfParallelism ?? 4;
    if (mem < MIN_NEW_ARGON2_MEMORY_MIB || mem > MAX_ARGON2_MEMORY_MIB) {
      return `Argon2id memory for a new account must be between ${MIN_NEW_ARGON2_MEMORY_MIB} and ${MAX_ARGON2_MEMORY_MIB} MiB`;
    }
    if (par < MIN_ARGON2_PARALLELISM || par > MAX_ARGON2_PARALLELISM) {
      return `Argon2id parallelism must be between ${MIN_ARGON2_PARALLELISM} and ${MAX_ARGON2_PARALLELISM}`;
    }
    return null;
  }
  return "Unsupported KDF type";
}
