import type { MiddlewareHandler } from "hono";
import type { AppEnv } from "../env.js";
import {
  hashSecurityStamp,
  resolveJwtSecrets,
  verifyAccessToken,
  type AccessTokenClaims,
} from "../security/jwt.js";
import type { UserRow } from "../services/serializer.js";

export interface AuthVariables {
  user: UserRow;
  claims: AccessTokenClaims;
}

async function stampsMatch(storedStamp: string, claimHash: string): Promise<boolean> {
  // Constant-time comparison over fixed 32-byte digests (the claim holds
  // the SHA-256 hex of the stamp, never the stamp itself — L-BE-1).
  const [a, b] = await Promise.all([
    crypto.subtle.digest("SHA-256", new TextEncoder().encode(await hashSecurityStamp(storedStamp))),
    crypto.subtle.digest("SHA-256", new TextEncoder().encode(claimHash)),
  ]);
  return crypto.subtle.timingSafeEqual(a, b);
}

export const requireAuth: MiddlewareHandler<{
  Bindings: AppEnv;
  Variables: AuthVariables;
}> = async (c, next) => {
  const authHeader = c.req.header("Authorization");
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return c.json({ error: "unauthorized", message: "Missing bearer token" }, 401);
  }

  const token = authHeader.slice(7).trim();
  if (!token) {
    return c.json({ error: "unauthorized", message: "Empty bearer token" }, 401);
  }

  // Verification tries the kid-matched secret first, then the other
  // configured secret, so tokens survive a secret rotation (M-BE-5).
  const claims = await verifyAccessToken(token, resolveJwtSecrets(c.env));
  if (!claims) {
    return c.json({ error: "unauthorized", message: "Invalid or expired access token" }, 401);
  }

  const user = await c.env.DB.prepare("SELECT * FROM users WHERE id = ?")
    .bind(claims.sub)
    .first<UserRow>();

  if (!user || !(await stampsMatch(user.security_stamp, claims.sstamp))) {
    return c.json({ error: "unauthorized", message: "Session has been revoked" }, 401);
  }

  c.set("user", user);
  c.set("claims", claims);
  await next();
};
