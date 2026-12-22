import { Hono } from "hono";
import type { AppEnv } from "../env.js";
import { enforceIpRateLimit } from "../middleware/rate-limit.js";
import {
  preloginSchema,
  recoverAccountSchema,
  recoverChallengeSchema,
  registerSchema,
} from "../schemas/bitwarden.js";
import { getClientIp } from "../security/client-ip.js";
import {
  clampAccessTtlSeconds,
  hashSecurityStamp,
  signAccessToken,
} from "../security/jwt.js";
import { validateNewKdfConfig } from "../security/kdf.js";
import {
  WORKER_MAX_PBKDF2_ITERATIONS,
  decodeBase64,
  generateOpaqueToken,
  generateSaltB64,
  hashServerPassword,
  sha256Hex,
  verifyServerPassword,
} from "../security/password.js";
import {
  checkRateLimit,
  clearRateLimit,
  d1Changes,
  makeRateLimitKey,
  recordFailedAttempt,
} from "../security/rate-limit.js";
import type { UserRow } from "../services/serializer.js";

const DUMMY_SALT_B64 = "AAAAAAAAAAAAAAAAAAAAAA==";

// Registration is off by default (H-BE-1, ALLOW_SIGNUP="false") and, when
// enabled, throttled per IP so an attacker cannot spray registrations to
// occupy the instance's user slots.
const REGISTER_IP_MAX_PER_HOUR = 5;
const REGISTER_IP_WINDOW_MS = 60 * 60 * 1000;
// Refresh-token grants are throttled per IP on top of the replay/family
// protections below (M-BE-3).
const REFRESH_IP_MAX_PER_MINUTE = 60;
const REFRESH_IP_WINDOW_MS = 60 * 1000;
const MAX_REFRESH_DAYS = 30;
const DEFAULT_REFRESH_FAMILY_MAX_AGE_DAYS = 90;
const MAX_DEVICE_FIELD_CHARS = 200;

export const identityRoutes = new Hono<{ Bindings: AppEnv }>();

function parseIntOr(value: string | undefined, fallback: number): number {
  const n = Number.parseInt(value ?? "", 10);
  return Number.isFinite(n) ? n : fallback;
}

function buildTokenResponse(
  user: UserRow,
  accessToken: string,
  refreshToken: string,
  ttlSeconds: number,
) {
  return {
    access_token: accessToken,
    expires_in: ttlSeconds,
    token_type: "Bearer",
    refresh_token: refreshToken,
    Key: user.symmetric_key,
    PrivateKey: user.private_key,
    Kdf: user.kdf_type,
    KdfIterations: user.kdf_iterations,
    KdfMemory: user.kdf_memory,
    KdfParallelism: user.kdf_parallelism,
    ForcePasswordReset: false,
    ResetMasterPassword: false,
    scope: "api offline_access",
    unofficialServer: true,
    // Canonical identifiers for clients that signed in by username:
    // only ever returned after the password hash verified.
    email: user.email,
    username: user.username ?? null,
  };
}

/**
 * Anti-enumeration dummy KDF config (M-BE-4).
 *
 * The old dummy always returned the single default Argon2id config, so any
 * real user whose KDF differed from the default was trivially revealed as
 * "this email exists" by prelogin. The dummy is now derived deterministically
 * from the queried email's hash, spanning the same plausible configs real
 * accounts use (~80% Argon2id t=3/m=64/p=4, ~20% PBKDF2 600k). An attacker
 * seeing a response cannot tell a dummy from a real user's config, and
 * repeated probes of the same email always return the same answer.
 */
async function dummyKdfConfig(email: string) {
  const hash = await sha256Hex(email.toLowerCase());
  const bucket = Number.parseInt(hash.slice(0, 2), 16);
  if (bucket % 5 === 0) {
    return { kdf: 0, kdfIterations: 600_000, kdfMemory: null, kdfParallelism: null };
  }
  return { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 };
}

async function handlePrelogin(db: D1Database, rawBody: unknown) {
  const parsed = preloginSchema.safeParse(rawBody);
  if (!parsed.success) {
    return { status: 400 as const, body: { error: "invalid_request", message: "Email or username is required" } };
  }

  const identifier = (parsed.data.identifier ?? parsed.data.email ?? "")
    .trim()
    .toLowerCase();
  const user = await db
    .prepare(
      "SELECT email, kdf_type, kdf_iterations, kdf_memory, kdf_parallelism, kdf_salt FROM users WHERE email = ? OR username = ?",
    )
    .bind(identifier, identifier)
    .first<{
      email: string;
      kdf_type: number;
      kdf_iterations: number;
      kdf_memory: number | null;
      kdf_parallelism: number | null;
      kdf_salt: string | null;
    }>();

  // Unknown identifier, or a username whose account still uses the
  // legacy email-derived salt (username login is not ready until the
  // client backfills a random salt after an email sign-in): answer
  // with the deterministic dummy so neither case can be told apart
  // from a nonexistent account, and the account email never leaks.
  if (!user || (identifier !== user.email && !user.kdf_salt)) {
    return { status: 200 as const, body: { ...(await dummyKdfConfig(identifier)), kdfSalt: null, kdfSaltSupported: true } };
  }

  return {
    status: 200 as const,
    body: {
      kdf: user.kdf_type,
      kdfIterations: user.kdf_iterations,
      kdfMemory: user.kdf_memory,
      kdfParallelism: user.kdf_parallelism,
      // Follow-up L-CR-1 (spec §2.5): the random per-account salt for
      // new accounts (NULL for legacy email-salt accounts). Public, like
      // the KDF parameters themselves — the client needs it before login
      // to derive the master key.
      kdfSalt: user.kdf_salt ?? null,
      // The server stores per-account random salts (migration 0003), so
      // new accounts may register with one — the extension gates its
      // random-salt path on this flag (see kdf-salt.ts).
      kdfSaltSupported: true,
    },
  };
}

identityRoutes.post("/identity/accounts/prelogin", async (c) => {
  const body = await c.req.json().catch(() => null);
  const res = await handlePrelogin(c.env.DB, body);
  return c.json(res.body, res.status);
});

identityRoutes.post("/api/accounts/prelogin", async (c) => {
  const body = await c.req.json().catch(() => null);
  const res = await handlePrelogin(c.env.DB, body);
  return c.json(res.body, res.status);
});

async function handleRegister(env: AppEnv, rawBody: unknown, ip: string, userAgent: string) {
  // NB: the generated Env type narrows ALLOW_SIGNUP to the literal
  // default "false", so compare via String() — at runtime the binding
  // can be "true" (e.g. temporarily enabled, or test overrides).
  if (String(env.ALLOW_SIGNUP) !== "true") {
    return {
      status: 403 as const,
      body: {
        error: "signup_disabled",
        message: "Registration is disabled on this OpenVault instance",
      },
    };
  }

  const parsed = registerSchema.safeParse(rawBody);
  if (!parsed.success) {
    return {
      status: 400 as const,
      body: {
        error: "validation_error",
        message: "Invalid registration payload",
        details: parsed.error.flatten().fieldErrors,
      },
    };
  }

  const data = parsed.data;
  const symmetricKey = data.userSymmetricKey ?? data.key;
  if (!symmetricKey) {
    return {
      status: 400 as const,
      body: { error: "validation_error", message: "Missing encrypted symmetric key" },
    };
  }

  // KDF floors for NEW accounts (M-BE-6): PBKDF2 >= 600k, Argon2id t>=3 /
  // m>=64 MiB. Legacy accounts keep their stored config at login.
  const kdfError = validateNewKdfConfig(
    data.kdf,
    data.kdfIterations,
    data.kdfMemory,
    data.kdfParallelism,
  );
  if (kdfError) {
    return {
      status: 400 as const,
      body: { error: "validation_error", message: kdfError },
    };
  }

  const maxUsers = Math.max(1, parseIntOr(env.MAX_USERS, 1));
  const email = data.email.toLowerCase();
  const serverIterations = Math.min(
    parseIntOr(env.SERVER_KDF_ITERATIONS, WORKER_MAX_PBKDF2_ITERATIONS),
    WORKER_MAX_PBKDF2_ITERATIONS,
  );
  const saltB64 = generateSaltB64();
  const serverHash = await hashServerPassword(
    data.masterPasswordHash,
    saltB64,
    env.PASSWORD_PEPPER,
    serverIterations,
  );

  const now = new Date().toISOString();
  const userId = crypto.randomUUID();
  const securityStamp = crypto.randomUUID();
  const keyPair = data.userAsymmetricKeys ?? data.keys ?? null;

  // Follow-up L-CR-1 (spec §2.5): a random per-account KDF salt for new
  // accounts. The schema already constrains the shape (Base64 of 16/32
  // bytes); verify the decoded length here and store it. Absent = legacy
  // email-derived salt; prelogin returns NULL for those accounts.
  let kdfSalt: string | null = null;
  if (data.kdfSalt !== undefined && data.kdfSalt !== null) {
    let decoded: Uint8Array;
    try {
      decoded = decodeBase64(data.kdfSalt);
    } catch {
      return {
        status: 400 as const,
        body: { error: "validation_error", message: "Invalid KDF salt encoding" },
      };
    }
    if (decoded.byteLength !== 16 && decoded.byteLength !== 32) {
      return {
        status: 400 as const,
        body: { error: "validation_error", message: "KDF salt must be 16 or 32 bytes" },
      };
    }
    kdfSalt = data.kdfSalt;
  }

  // No separate "does this email exist?" pre-check (M-BE-4): the UNIQUE
  // constraint on users.email is the atomic guard (M-BE-8), and a
  // violation is answered with a GENERIC 409 that never says `email_taken`.
  // Residual, documented oracle: a fresh email gets 200 while a taken one
  // gets 409, so a determined prober can still distinguish them by status
  // code. Fully closing that needs an always-200 + email-verification
  // flow, which this server does not have.
  //
  // Follow-up M-BE-8: the old COUNT-then-INSERT for MAX_USERS was a
  // check-then-act race — two concurrent registrations could both see
  // COUNT=0 and both insert. The cap is now enforced by the INSERT
  // itself: `INSERT ... SELECT ... WHERE (SELECT COUNT(*) FROM users)
  // < ?` inserts 0 rows when the cap is already reached, and the
  // affected-row count is the decision. A 0-row result is then
  // disambiguated (cap reached -> 403, email taken -> generic 409).
  let inserted = 0;
  try {
    const res = await env.DB.prepare(
      `INSERT INTO users (
        id, email, username, name, master_password_hash, password_salt, server_kdf_iterations,
        master_password_hint, symmetric_key, public_key, private_key, security_stamp,
        kdf_type, kdf_iterations, kdf_memory, kdf_parallelism, kdf_salt, revision_date, created_at, updated_at
      ) SELECT ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
        WHERE (SELECT COUNT(*) FROM users) < ?`,
    )
      .bind(
        userId,
        email,
        data.username ?? null,
        data.name ?? null,
        serverHash,
        saltB64,
        serverIterations,
        data.masterPasswordHint ?? null,
        symmetricKey,
        keyPair?.publicKey ?? null,
        keyPair?.encryptedPrivateKey ?? null,
        securityStamp,
        data.kdf,
        data.kdfIterations,
        data.kdf === 1 ? (data.kdfMemory ?? 64) : null,
        data.kdf === 1 ? (data.kdfParallelism ?? 4) : null,
        kdfSalt,
        now,
        now,
        now,
        maxUsers,
      )
      .run();
    inserted = d1Changes(res);
  } catch (err) {
    // L-BE-6: UNIQUE violation (email race / duplicate) -> 409, not 500.
    if (err instanceof Error && err.message.includes("UNIQUE")) {
      return {
        status: 409 as const,
        body: {
          error: "registration_failed",
          message: "Registration could not be completed",
        },
      };
    }
    throw err;
  }

  if (inserted === 0) {
    const countRow = await env.DB.prepare("SELECT COUNT(*) as cnt FROM users").first<{ cnt: number }>();
    if ((countRow?.cnt ?? 0) >= maxUsers) {
      return {
        status: 403 as const,
        body: {
          error: "max_users_reached",
          message: "This personal OpenVault instance has reached its user limit",
        },
      };
    }
    return {
      status: 409 as const,
      body: {
        error: "registration_failed",
        message: "Registration could not be completed",
      },
    };
  }

  const ipHash = await sha256Hex(ip);
  await env.DB.prepare(
    "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
  )
    .bind(crypto.randomUUID(), userId, "account_registered", ipHash.slice(0, 32), userAgent.slice(0, 200), now)
    .run();

  return {
    status: 200 as const,
    body: {
      object: "register",
      id: userId,
      email,
      captchaBypassToken: null,
    },
  };
}

for (const path of [
  "/identity/accounts/register",
  "/identity/accounts/register/finish",
  "/api/accounts/register",
]) {
  identityRoutes.post(path, async (c) => {
    const ip = getClientIp(c.req.raw.headers);
    const rl = await enforceIpRateLimit(c, "register", ip, REGISTER_IP_MAX_PER_HOUR, REGISTER_IP_WINDOW_MS);
    if (!rl.allowed) {
      c.header("Retry-After", String(rl.retryAfterSeconds));
      return c.json(
        { error: "too_many_requests", message: "Too many registration attempts. Try again later." },
        429,
      );
    }
    const body = await c.req.json().catch(() => null);
    const res = await handleRegister(
      c.env,
      body,
      ip,
      c.req.header("User-Agent") ?? "unknown",
    );
    return c.json(res.body, res.status);
  });
}

/**
 * Strict token-form parsing (M-BE-9): only `application/json` and
 * `application/x-www-form-urlencoded` are accepted. The old fallback read
 * the raw body as form data regardless of Content-Type. Returns `null`
 * for any other Content-Type so the caller can answer 415.
 */
async function parseTokenForm(req: Request): Promise<Record<string, string> | null> {
  const contentType = req.headers.get("Content-Type") ?? "";
  if (contentType.includes("application/json")) {
    const json = (await req.json().catch(() => ({}))) as Record<string, unknown>;
    const out: Record<string, string> = {};
    for (const [k, v] of Object.entries(json)) {
      if (typeof v === "string" || typeof v === "number") out[k] = String(v);
    }
    return out;
  }
  if (contentType.includes("application/x-www-form-urlencoded")) {
    const formData = await req.formData();
    const out: Record<string, string> = {};
    formData.forEach((value, key) => {
      if (typeof value === "string") out[key] = value;
    });
    return out;
  }
  return null;
}

identityRoutes.post("/identity/connect/token", async (c) => {
  const form = await parseTokenForm(c.req.raw);
  if (form === null) {
    return c.json(
      {
        error: "unsupported_media_type",
        error_description: "Content-Type must be application/json or application/x-www-form-urlencoded",
      },
      415,
    );
  }
  const grantType = form["grant_type"];
  const ip = getClientIp(c.req.raw.headers);
  const ipHash = (await sha256Hex(ip)).slice(0, 32);
  const userAgent = (c.req.header("User-Agent") ?? "unknown").slice(0, 200);
  // M-BE-5: hard caps — access tokens never live longer than 1 hour,
  // refresh tokens never longer than 30 days per token.
  const ttlSeconds = clampAccessTtlSeconds(parseIntOr(c.env.ACCESS_TOKEN_TTL_SECONDS, 3600));
  const refreshDays = Math.min(
    Math.max(1, parseIntOr(c.env.REFRESH_TOKEN_TTL_DAYS, 30)),
    MAX_REFRESH_DAYS,
  );

  if (grantType === "password") {
    const username = (form["username"] ?? "").trim().toLowerCase();
    const passwordHash = form["password"] ?? "";
    if (!username || !passwordHash) {
      return c.json(
        {
          error: "invalid_request",
          error_description: "Missing username or password",
        },
        400,
      );
    }

    const rateKey = await makeRateLimitKey("login", ip, username);
    const limit = await checkRateLimit(c.env.DB, rateKey);
    if (!limit.allowed) {
      c.header("Retry-After", String(limit.retryAfterSeconds));
      return c.json(
        {
          error: "too_many_requests",
          error_description: "Too many failed login attempts. Try again later.",
        },
        429,
      );
    }

    const user = await c.env.DB.prepare(
      "SELECT * FROM users WHERE email = ? OR username = ?",
    )
      .bind(username, username)
      .first<UserRow>();

    if (!user) {
      // Constant-work dummy hash to mitigate user-existence timing side channel
      const serverIter = Math.min(
        parseIntOr(c.env.SERVER_KDF_ITERATIONS, WORKER_MAX_PBKDF2_ITERATIONS),
        WORKER_MAX_PBKDF2_ITERATIONS,
      );
      await hashServerPassword(passwordHash, DUMMY_SALT_B64, c.env.PASSWORD_PEPPER, serverIter);
      await recordFailedAttempt(c.env.DB, rateKey);
      return c.json(
        {
          error: "invalid_grant",
          error_description: "invalid_username_or_password",
          ErrorModel: {
            Message: "Username or password is incorrect. Try again.",
            Object: "error",
          },
        },
        400,
      );
    }

    const valid = await verifyServerPassword(
      passwordHash,
      user.master_password_hash,
      user.password_salt,
      c.env.PASSWORD_PEPPER,
      user.server_kdf_iterations,
    );

    const now = new Date();
    const nowIso = now.toISOString();

    if (!valid) {
      await recordFailedAttempt(c.env.DB, rateKey);
      await c.env.DB.prepare(
        "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
      )
        .bind(crypto.randomUUID(), user.id, "login_failed", ipHash, userAgent, nowIso)
        .run();

      return c.json(
        {
          error: "invalid_grant",
          error_description: "invalid_username_or_password",
          ErrorModel: {
            Message: "Username or password is incorrect. Try again.",
            Object: "error",
          },
        },
        400,
      );
    }

    await clearRateLimit(c.env.DB, rateKey);

    const accessToken = await signAccessToken(
      {
        sub: user.id,
        // L-BE-1: only the SHA-256 hash of the stamp goes into the token.
        sstamp: await hashSecurityStamp(user.security_stamp),
      },
      c.env.JWT_SIGNING_SECRET,
      ttlSeconds,
    );

    const refreshToken = generateOpaqueToken(32);
    const refreshHash = await sha256Hex(refreshToken);
    const familyId = crypto.randomUUID();
    const expiresAt = new Date(now.getTime() + refreshDays * 24 * 60 * 60 * 1000).toISOString();
    const deviceType = form["deviceType"] ? Number.parseInt(form["deviceType"], 10) : null;

    await c.env.DB.batch([
      c.env.DB.prepare(
        `INSERT INTO refresh_tokens (id, user_id, token_hash, family_id, device_id, device_name, device_type, expires_at, created_at, family_created_at, last_used_at, device_label)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      ).bind(
        crypto.randomUUID(),
        user.id,
        refreshHash,
        familyId,
        (form["deviceIdentifier"] ?? null)?.slice(0, MAX_DEVICE_FIELD_CHARS) ?? null,
        (form["deviceName"] ?? null)?.slice(0, MAX_DEVICE_FIELD_CHARS) ?? null,
        Number.isFinite(deviceType) ? deviceType : null,
        expiresAt,
        nowIso,
        nowIso,
        nowIso,
        (form["deviceName"] ?? null)?.slice(0, MAX_DEVICE_FIELD_CHARS) ?? null,
      ),
      c.env.DB.prepare(
        "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
      ).bind(crypto.randomUUID(), user.id, "login_success", ipHash, userAgent, nowIso),
    ]);

    return c.json(buildTokenResponse(user, accessToken, refreshToken, ttlSeconds), 200);
  }

  if (grantType === "refresh_token") {
    // One generic error for every refresh failure (M-BE-4): callers must
    // not be able to distinguish invalid / revoked / expired / unknown /
    // device-mismatched / family-expired tokens.
    const invalidRefresh = () =>
      c.json({ error: "invalid_grant", error_description: "Invalid refresh token" }, 400);

    const rl = await enforceIpRateLimit(c, "refresh_token", ip, REFRESH_IP_MAX_PER_MINUTE, REFRESH_IP_WINDOW_MS);
    if (!rl.allowed) {
      c.header("Retry-After", String(rl.retryAfterSeconds));
      return c.json(
        { error: "too_many_requests", error_description: "Too many refresh attempts. Try again later." },
        429,
      );
    }

    const providedRefresh = form["refresh_token"] ?? "";
    if (!providedRefresh) {
      return c.json({ error: "invalid_request", error_description: "Missing refresh_token" }, 400);
    }

    const providedHash = await sha256Hex(providedRefresh);
    const tokenRow = await c.env.DB.prepare(
      "SELECT id, user_id, family_id, device_id, device_name, device_type, expires_at, revoked_at, created_at, family_created_at FROM refresh_tokens WHERE token_hash = ?",
    )
      .bind(providedHash)
      .first<{
        id: string;
        user_id: string;
        family_id: string;
        device_id: string | null;
        device_name: string | null;
        device_type: number | null;
        expires_at: string;
        revoked_at: string | null;
        created_at: string;
        family_created_at: string | null;
      }>();

    if (!tokenRow) {
      return invalidRefresh();
    }

    const now = new Date();
    const nowIso = now.toISOString();

    const revokeFamily = async (eventType: string) => {
      await c.env.DB.batch([
        c.env.DB.prepare(
          "UPDATE refresh_tokens SET revoked_at = ? WHERE family_id = ? AND revoked_at IS NULL",
        ).bind(nowIso, tokenRow.family_id),
        c.env.DB.prepare(
          "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
        ).bind(crypto.randomUUID(), tokenRow.user_id, eventType, ipHash, userAgent, nowIso),
      ]);
    };

    // Refresh token reuse / theft detection: revoke the ENTIRE token family.
    if (tokenRow.revoked_at !== null) {
      await revokeFamily("refresh_token_replay_detected");
      return invalidRefresh();
    }

    if (Date.parse(tokenRow.expires_at) <= now.getTime()) {
      return invalidRefresh();
    }

    // M-BE-5: bind the refresh to the device it was issued to, when the
    // client identifies itself. Clients that send no deviceIdentifier are
    // unaffected; a mismatched identifier is rejected outright.
    const presentedDeviceId = form["deviceIdentifier"];
    if (
      presentedDeviceId !== undefined &&
      tokenRow.device_id !== null &&
      presentedDeviceId !== tokenRow.device_id
    ) {
      return invalidRefresh();
    }

    // M-BE-5: absolute lifetime of a refresh family (default 90 days).
    // Use the immutable family_created_at propagated on every rotation so
    // daily cron pruning of revoked rows cannot extend the family forever.
    const familyMaxAgeDays = Math.max(
      1,
      parseIntOr(c.env.REFRESH_FAMILY_MAX_AGE_DAYS, DEFAULT_REFRESH_FAMILY_MAX_AGE_DAYS),
    );
    let familyOriginIso = tokenRow.family_created_at;
    if (!familyOriginIso) {
      const familyRow = await c.env.DB.prepare(
        "SELECT MIN(COALESCE(family_created_at, created_at)) as oldest FROM refresh_tokens WHERE family_id = ?",
      )
        .bind(tokenRow.family_id)
        .first<{ oldest: string | null }>();
      familyOriginIso = familyRow?.oldest ?? tokenRow.created_at;
    }
    if (
      familyOriginIso &&
      now.getTime() - Date.parse(familyOriginIso) > familyMaxAgeDays * 24 * 60 * 60 * 1000
    ) {
      await revokeFamily("refresh_family_expired");
      return invalidRefresh();
    }

    const user = await c.env.DB.prepare("SELECT * FROM users WHERE id = ?")
      .bind(tokenRow.user_id)
      .first<UserRow>();
    if (!user) {
      return invalidRefresh();
    }

    const nextRefresh = generateOpaqueToken(32);
    const nextRefreshHash = await sha256Hex(nextRefresh);
    const nextExpiresAt = new Date(now.getTime() + refreshDays * 24 * 60 * 60 * 1000).toISOString();

    // M-BE-8: revoke old token and insert replacement in a single atomic D1
    // batch gated on both unrevoked status AND unchanged security_stamp, so a
    // concurrent replay, password change, logout-all, or device revoke cannot
    // race a freshly minted unrevoked child token into refresh_tokens.
    const batchRes = await c.env.DB.batch([
      c.env.DB.prepare(
        `UPDATE refresh_tokens
         SET revoked_at = ?
         WHERE id = ? AND revoked_at IS NULL
           AND EXISTS (SELECT 1 FROM users WHERE id = ? AND security_stamp = ?)`,
      ).bind(nowIso, tokenRow.id, user.id, user.security_stamp),
      c.env.DB.prepare(
        `INSERT INTO refresh_tokens (id, user_id, token_hash, family_id, device_id, device_name, device_type, expires_at, created_at, family_created_at, last_used_at, device_label)
         SELECT ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
         WHERE EXISTS (SELECT 1 FROM refresh_tokens WHERE id = ? AND revoked_at = ?)
           AND EXISTS (SELECT 1 FROM users WHERE id = ? AND security_stamp = ?)
           AND (SELECT changes()) = 1`,
      ).bind(
        crypto.randomUUID(),
        user.id,
        nextRefreshHash,
        tokenRow.family_id,
        tokenRow.device_id,
        tokenRow.device_name,
        tokenRow.device_type,
        nextExpiresAt,
        nowIso,
        familyOriginIso,
        nowIso,
        tokenRow.device_name,
        tokenRow.id,
        nowIso,
        user.id,
        user.security_stamp,
      ),
    ]);
    if (d1Changes(batchRes[0]!) === 0 || d1Changes(batchRes[1]!) === 0) {
      await revokeFamily("refresh_token_replay_detected");
      return invalidRefresh();
    }

    const accessToken = await signAccessToken(
      {
        sub: user.id,
        sstamp: await hashSecurityStamp(user.security_stamp),
      },
      c.env.JWT_SIGNING_SECRET,
      ttlSeconds,
    );

    return c.json(buildTokenResponse(user, accessToken, nextRefresh, ttlSeconds), 200);
  }

  return c.json({ error: "unsupported_grant_type" }, 400);
});

function timingSafeEqualHex(a: string, b: string): boolean {
  if (a.length !== b.length || a.length === 0) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

identityRoutes.post("/api/accounts/recover/challenge", async (c) => {
  const parsed = recoverChallengeSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  const email = parsed.data.email.toLowerCase();
  const ip = getClientIp(c.req.raw.headers);
  const rlKey = await makeRateLimitKey("recover_challenge", ip, email);
  const limit = await checkRateLimit(c.env.DB, rlKey);
  if (!limit.allowed) {
    c.header("Retry-After", String(limit.retryAfterSeconds));
    return c.json(
      { error: "too_many_requests", message: "Too many recovery attempts. Try again later." },
      429,
    );
  }

  const user = await c.env.DB.prepare("SELECT * FROM users WHERE email = ?")
    .bind(email)
    .first<UserRow>();

  if (!parsed.data.recoveryVerifier) {
    // Public KDF parameters only. Unknown / unconfigured accounts get a
    // deterministic dummy salt so this step cannot enumerate accounts;
    // deriving a verifier from it simply fails the next step.
    const dummyHex = await sha256Hex(`ov-recovery-dummy:${email}`);
    return c.json({
      recoverySalt:
        user?.recovery_salt ??
        Buffer.from(dummyHex.slice(0, 32), "hex").toString("base64"),
      recoveryKdfIterations: user?.recovery_kdf_iterations ?? 200_000,
    });
  }

  const verifierHash = await sha256Hex(parsed.data.recoveryVerifier);

  if (
    !user ||
    !user.recovery_encrypted_key ||
    !user.recovery_verifier_hash ||
    !timingSafeEqualHex(verifierHash, user.recovery_verifier_hash)
  ) {
    await recordFailedAttempt(c.env.DB, rlKey);
    return c.json(
      { error: "invalid_recovery_credentials", message: "Invalid email or recovery key" },
      400,
    );
  }

  await clearRateLimit(c.env.DB, rlKey);

  return c.json({
    recoveryEncryptedKey: user.recovery_encrypted_key,
    recoverySalt: user.recovery_salt ?? null,
    recoveryKdfIterations: user.recovery_kdf_iterations ?? null,
    kdf: user.kdf_type,
    kdfIterations: user.kdf_iterations,
    kdfMemory: user.kdf_memory,
    kdfParallelism: user.kdf_parallelism,
    kdfSalt: user.kdf_salt ?? null,
  });
});

identityRoutes.post("/api/accounts/recover", async (c) => {
  const parsed = recoverAccountSchema.safeParse(await c.req.json().catch(() => null));
  if (!parsed.success) {
    return c.json({ error: "validation_error", details: parsed.error.flatten().fieldErrors }, 400);
  }

  const data = parsed.data;
  const email = data.email.toLowerCase();
  const ip = getClientIp(c.req.raw.headers);
  const ipHash = (await sha256Hex(ip)).slice(0, 32);
  const userAgent = (c.req.header("User-Agent") ?? "unknown").slice(0, 200);
  const rlKey = await makeRateLimitKey("recover_account", ip, email);
  const limit = await checkRateLimit(c.env.DB, rlKey);
  if (!limit.allowed) {
    c.header("Retry-After", String(limit.retryAfterSeconds));
    return c.json(
      { error: "too_many_requests", message: "Too many recovery attempts. Try again later." },
      429,
    );
  }

  if (data.kdf !== undefined) {
    const kdfError = validateNewKdfConfig(
      data.kdf,
      data.kdfIterations ?? 0,
      data.kdfMemory,
      data.kdfParallelism,
    );
    if (kdfError) {
      return c.json({ error: "validation_error", message: kdfError }, 400);
    }
  }

  let nextKdfSalt: string | null = null;
  if (data.kdfSalt !== undefined && data.kdfSalt !== null) {
    let decoded: Uint8Array;
    try {
      decoded = decodeBase64(data.kdfSalt);
    } catch {
      return c.json({ error: "validation_error", message: "Invalid KDF salt encoding" }, 400);
    }
    if (decoded.byteLength !== 16 && decoded.byteLength !== 32) {
      return c.json({ error: "validation_error", message: "KDF salt must be 16 or 32 bytes" }, 400);
    }
    nextKdfSalt = data.kdfSalt;
  }

  const user = await c.env.DB.prepare("SELECT * FROM users WHERE email = ?")
    .bind(email)
    .first<UserRow>();
  const verifierHash = await sha256Hex(data.recoveryVerifier);

  if (
    !user ||
    !user.recovery_encrypted_key ||
    !user.recovery_verifier_hash ||
    !timingSafeEqualHex(verifierHash, user.recovery_verifier_hash)
  ) {
    await recordFailedAttempt(c.env.DB, rlKey);
    return c.json(
      { error: "invalid_recovery_credentials", message: "Invalid email or recovery key" },
      400,
    );
  }

  await clearRateLimit(c.env.DB, rlKey);

  const nextSalt = generateSaltB64();
  const serverIterations = Math.min(
    parseIntOr(c.env.SERVER_KDF_ITERATIONS, WORKER_MAX_PBKDF2_ITERATIONS),
    WORKER_MAX_PBKDF2_ITERATIONS,
  );
  const nextServerHash = await hashServerPassword(
    data.newMasterPasswordHash,
    nextSalt,
    c.env.PASSWORD_PEPPER,
    serverIterations,
  );
  const now = new Date().toISOString();
  const nextSecurityStamp = crypto.randomUUID();
  const nextRecoveryVerifierHash = data.nextRecoveryVerifier
    ? await sha256Hex(data.nextRecoveryVerifier)
    : null;

  await c.env.DB.batch([
    c.env.DB.prepare(
      `UPDATE users
       SET master_password_hash = ?, password_salt = ?, server_kdf_iterations = ?,
           symmetric_key = ?,
           master_password_hint = COALESCE(?, master_password_hint),
           kdf_type = COALESCE(?, kdf_type),
           kdf_iterations = COALESCE(?, kdf_iterations),
           kdf_memory = COALESCE(?, kdf_memory),
           kdf_parallelism = COALESCE(?, kdf_parallelism),
           kdf_salt = COALESCE(?, kdf_salt),
           recovery_encrypted_key = COALESCE(?, recovery_encrypted_key),
           recovery_salt = COALESCE(?, recovery_salt),
           recovery_kdf_iterations = COALESCE(?, recovery_kdf_iterations),
           recovery_verifier_hash = COALESCE(?, recovery_verifier_hash),
           security_stamp = ?, revision_date = ?, updated_at = ?
       WHERE id = ?`,
    ).bind(
      nextServerHash,
      nextSalt,
      serverIterations,
      data.key,
      data.masterPasswordHint ?? null,
      data.kdf ?? null,
      data.kdfIterations ?? null,
      data.kdf === 1 ? (data.kdfMemory ?? 64) : null,
      data.kdf === 1 ? (data.kdfParallelism ?? 4) : null,
      nextKdfSalt,
      data.nextRecoveryEncryptedKey ?? null,
      data.nextRecoverySalt ?? null,
      data.nextRecoveryKdfIterations ?? null,
      nextRecoveryVerifierHash,
      nextSecurityStamp,
      now,
      now,
      user.id,
    ),
    c.env.DB.prepare(
      "UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL",
    ).bind(now, user.id),
    c.env.DB.prepare(
      "INSERT INTO auth_audit_logs (id, user_id, event_type, ip_hash, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?)",
    ).bind(crypto.randomUUID(), user.id, "account_recovered_via_key", ipHash, userAgent, now),
  ]);

  return c.json({ ok: true, revisionDate: now }, 200);
});
