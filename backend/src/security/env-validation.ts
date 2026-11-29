import type { AppEnv } from "../env.js";
import { assertValidPepper } from "./password.js";

/**
 * Startup environment validation (M-BE-1).
 *
 * Previously `index.ts` never validated required secrets: a missing
 * `PASSWORD_PEPPER` silently degraded to the literal string "undefined",
 * and a short `JWT_SIGNING_SECRET` was only caught lazily inside
 * `importHmacKey`. Call `validateRequiredSecrets(env)` on every fetch and
 * scheduled invocation (it is two length checks — negligible cost) so a
 * misconfigured deploy fails fast and loud instead of serving traffic
 * with weakened authentication.
 */
export function validateRequiredSecrets(env: AppEnv): void {
  if (!env.JWT_SIGNING_SECRET || env.JWT_SIGNING_SECRET.length < 32) {
    throw new Error("JWT_SIGNING_SECRET must be set and at least 32 characters");
  }
  const previous = (
    env as unknown as { JWT_SIGNING_SECRET_PREVIOUS?: string }
  ).JWT_SIGNING_SECRET_PREVIOUS;
  if (previous !== undefined && previous !== "" && previous.length < 32) {
    throw new Error("JWT_SIGNING_SECRET_PREVIOUS must be at least 32 characters when set");
  }
  assertValidPepper(env.PASSWORD_PEPPER);
}
