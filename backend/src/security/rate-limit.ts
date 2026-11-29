import { sha256Hex } from "./password.js";

const WINDOW_MS = 15 * 60 * 1000; // 15 minutes
const MAX_ATTEMPTS = 8;
const LOCKOUT_MS = 15 * 60 * 1000; // 15 minutes lockout after 8 failed logins

export interface RateLimitStatus {
  allowed: boolean;
  retryAfterSeconds: number;
}

export async function makeRateLimitKey(scope: string, ip: string, identifier: string): Promise<string> {
  const hash = await sha256Hex(`${scope}:${ip}:${identifier.trim().toLowerCase()}`);
  return `${scope}:${hash.slice(0, 32)}`;
}

export async function checkRateLimit(db: D1Database, key: string): Promise<RateLimitStatus> {
  const now = Date.now();
  const row = await db
    .prepare("SELECT attempts, window_start, locked_until FROM auth_rate_limits WHERE key = ?")
    .bind(key)
    .first<{ attempts: number; window_start: number; locked_until: number }>();

  if (!row) {
    return { allowed: true, retryAfterSeconds: 0 };
  }

  if (row.locked_until > now) {
    return {
      allowed: false,
      retryAfterSeconds: Math.ceil((row.locked_until - now) / 1000),
    };
  }

  return { allowed: true, retryAfterSeconds: 0 };
}

function d1Changes(result: unknown): number {
  const changes = (result as { meta?: { changes?: number } } | null)?.meta?.changes;
  return typeof changes === "number" ? changes : 0;
}

export { d1Changes };

/**
 * Record a failed auth attempt (M-BE-8: atomicity hardening).
 *
 * The old code did SELECT-then-UPDATE, so parallel failures could both
 * read the same counter and both write the same incremented value (lost
 * updates), and — worse — an expired window would INSERT a fresh row with
 * `locked_until = 0`, silently clearing a lockout that was still active.
 * This version increments in a single conditional UPDATE and only falls
 * back to an upsert when there is no live window; the upsert preserves a
 * still-active `locked_until` instead of clearing it.
 * Residual risk (documented, not proven by a concurrency test): two
 * requests that both miss the UPDATE can still race the upsert and lose
 * one count. The lockout itself is never lost anymore.
 */
export async function recordFailedAttempt(db: D1Database, key: string): Promise<void> {
  const now = Date.now();
  const updated = await db
    .prepare(
      `UPDATE auth_rate_limits
       SET attempts = attempts + 1,
           locked_until = CASE WHEN attempts + 1 >= ? THEN ? ELSE 0 END
       WHERE key = ? AND ? - window_start <= ?`,
    )
    .bind(MAX_ATTEMPTS, now + LOCKOUT_MS, key, now, WINDOW_MS)
    .run();

  if (d1Changes(updated) > 0) return;

  await db
    .prepare(
      `INSERT INTO auth_rate_limits (key, attempts, window_start, locked_until)
       VALUES (?, 1, ?, 0)
       ON CONFLICT(key) DO UPDATE SET
         attempts = 1,
         window_start = excluded.window_start,
         locked_until = CASE WHEN auth_rate_limits.locked_until > excluded.window_start
                             THEN auth_rate_limits.locked_until ELSE 0 END`,
    )
    .bind(key, now)
    .run();
}

export async function clearRateLimit(db: D1Database, key: string): Promise<void> {
  await db.prepare("DELETE FROM auth_rate_limits WHERE key = ?").bind(key).run();
}

export interface FixedWindowStatus {
  allowed: boolean;
  retryAfterSeconds: number;
  attempts: number;
}

/**
 * Generic fixed-window rate limit (M-BE-3, M-BE-7, H-BE-1, H-BE-2).
 *
 * The counter increment is a single atomic UPSERT statement, so parallel
 * requests cannot both read-then-write the same count (the check-then-act
 * race of M-BE-8). The caller decides the scope/key (per-IP, per-user,
 * per-action) and the budget; this function only counts and reports.
 */
export async function checkFixedWindowRateLimit(
  db: D1Database,
  key: string,
  maxAttempts: number,
  windowMs: number,
): Promise<FixedWindowStatus> {
  const now = Date.now();
  await db
    .prepare(
      `INSERT INTO auth_rate_limits (key, attempts, window_start, locked_until)
       VALUES (?, 1, ?, 0)
       ON CONFLICT(key) DO UPDATE SET
         attempts = CASE WHEN ? - auth_rate_limits.window_start >= ?
                         THEN 1 ELSE auth_rate_limits.attempts + 1 END,
         window_start = CASE WHEN ? - auth_rate_limits.window_start >= ?
                             THEN excluded.window_start ELSE auth_rate_limits.window_start END,
         locked_until = 0`,
    )
    // 6 placeholders: key, now, now, windowMs, now, windowMs.
    .bind(key, now, now, windowMs, now, windowMs)
    .run();

  const row = await db
    .prepare("SELECT attempts, window_start FROM auth_rate_limits WHERE key = ?")
    .bind(key)
    .first<{ attempts: number; window_start: number }>();
  const attempts = row?.attempts ?? 1;
  const windowStart = row?.window_start ?? now;

  if (attempts <= maxAttempts) {
    return { allowed: true, retryAfterSeconds: 0, attempts };
  }
  return {
    allowed: false,
    retryAfterSeconds: Math.max(
      1,
      Math.ceil((windowStart + windowMs - now) / 1000),
    ),
    attempts,
  };
}
