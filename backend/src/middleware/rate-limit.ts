import type { MiddlewareHandler } from "hono";
import type { AppEnv } from "../env.js";
import { getClientIp } from "../security/client-ip.js";
import { sha256Hex } from "../security/password.js";
import { checkFixedWindowRateLimit } from "../security/rate-limit.js";

export interface RateLimitScopeOptions {
  scope: string;
  maxRequests: number;
  windowMs: number;
}

/**
 * Global per-IP fixed-window rate limit (M-BE-3). Applied in `index.ts`
 * to `/identity/*` and `/api/*` so no auth or vault endpoint is left
 * unthrottled. Authenticated per-user limits live in the individual
 * handlers (they need the resolved user), via `enforceUserRateLimit`.
 * Always answers 429 with a `Retry-After` header.
 */
export function ipRateLimit(options: RateLimitScopeOptions): MiddlewareHandler<{ Bindings: AppEnv }> {
  return async (c, next) => {
    const ip = getClientIp(c.req.raw.headers);
    const key = `rl:${options.scope}:ip:${(await sha256Hex(ip)).slice(0, 32)}`;
    const res = await checkFixedWindowRateLimit(
      c.env.DB,
      key,
      options.maxRequests,
      options.windowMs,
    );
    if (!res.allowed) {
      c.header("Retry-After", String(res.retryAfterSeconds));
      return c.json(
        {
          error: "too_many_requests",
          message: "Too many requests. Try again later.",
        },
        429,
      );
    }
    await next();
  };
}

export async function enforceUserRateLimit(
  // Only `env` is needed; typing the param as a bare `{ env }` keeps this
  // usable from handlers whose Hono Context carries extra Variables.
  c: { env: AppEnv },
  scope: string,
  userId: string,
  maxRequests: number,
  windowMs: number,
): Promise<{ allowed: boolean; retryAfterSeconds: number }> {
  const key = `rl:${scope}:user:${userId}`;
  return checkFixedWindowRateLimit(c.env.DB, key, maxRequests, windowMs);
}

export async function enforceIpRateLimit(
  c: { env: AppEnv },
  scope: string,
  ip: string,
  maxRequests: number,
  windowMs: number,
): Promise<{ allowed: boolean; retryAfterSeconds: number }> {
  const key = `rl:${scope}:ip:${(await sha256Hex(ip)).slice(0, 32)}`;
  return checkFixedWindowRateLimit(c.env.DB, key, maxRequests, windowMs);
}
