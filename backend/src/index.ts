import { Hono } from "hono";
import { cors } from "hono/cors";
import type { AppEnv } from "./env.js";
import { ipRateLimit } from "./middleware/rate-limit.js";
import { pruneExpiredSafeItems, safeRoutes } from "./routes/safe.js";
import { vaultRoutes } from "./routes/vault.js";
import { validateRequiredSecrets } from "./security/env-validation.js";
import { runAllUserBackups } from "./services/backup.js";
import { identityRoutes } from "./routes/identity.js";

const app = new Hono<{ Bindings: AppEnv }>();

function parseIntOr(value: string | undefined, fallback: number): number {
  const n = Number.parseInt(value ?? "", 10);
  return Number.isFinite(n) ? n : fallback;
}

function parseOriginAllowlist(raw: string | undefined): Set<string> {
  return new Set(
    (raw ?? "")
      .split(",")
      .map((s) => s.trim())
      .filter((s) => s.length > 0),
  );
}

// Strict security headers on every response (no caching of vault payloads)
app.use("*", async (c, next) => {
  await next();
  c.header("Strict-Transport-Security", "max-age=63072000; includeSubDomains; preload");
  c.header("X-Content-Type-Options", "nosniff");
  c.header("X-Frame-Options", "DENY");
  c.header("Referrer-Policy", "no-referrer");
  c.header("Cache-Control", "no-store, no-cache, must-revalidate, private");
  c.header("Pragma", "no-cache");
  // L-BE-5: this worker serves a JSON API only — no content of its own to
  // render, no frames, no form actions. Permissions-Policy locks down
  // powerful features outright.
  c.header(
    "Content-Security-Policy",
    "default-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
  );
  c.header(
    "Permissions-Policy",
    "camera=(), microphone=(), geolocation=(), payment=(), usb=(), bluetooth=(), serial=()",
  );
});

// CORS allowlist (M-BE-2). The old code reflected ANY https:// origin and
// ANY browser extension. Now only:
//  - exact https:// origins listed in ALLOWED_ORIGINS (comma-separated), and
//  - chrome-extension:// / moz-extension:// origins whose extension id is
//    listed in OFFICIAL_EXTENSION_IDS (comma-separated)
// are echoed back. Both lists default to EMPTY (deny by default).
// Localhost is only allowed when ALLOW_LOCALHOST_CORS="true" (local dev).
app.use(
  "*",
  cors({
    origin: (origin, c) => {
      if (!origin) return "";
      const allowedOrigins = parseOriginAllowlist(c.env.ALLOWED_ORIGINS);
      if (allowedOrigins.has(origin)) return origin;
      const extensionIds = parseOriginAllowlist(c.env.OFFICIAL_EXTENSION_IDS);
      for (const scheme of ["chrome-extension://", "moz-extension://"]) {
        if (origin.startsWith(scheme)) {
          const id = origin.slice(scheme.length).split("/")[0] ?? "";
          if (id && extensionIds.has(id)) return origin;
        }
      }
      if (c.env.ALLOW_LOCALHOST_CORS === "true") {
        if (origin.startsWith("http://localhost:") || origin.startsWith("http://127.0.0.1:")) {
          return origin;
        }
      }
      return "";
    },
    allowMethods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allowHeaders: [
      "Authorization",
      "Content-Type",
      "Bitwarden-Client-Name",
      "Bitwarden-Client-Version",
      "Device-Type",
      "Auth-Email",
    ],
    maxAge: 86400,
  }),
);

// Global per-IP rate limits (M-BE-3): 120/min for identity endpoints,
// 600/min for authenticated API endpoints. Stricter per-action limits
// (register, refresh, password change, backup, import) live in handlers.
app.use("/identity/*", ipRateLimit({ scope: "identity", maxRequests: 120, windowMs: 60_000 }));
app.use("/api/*", ipRateLimit({ scope: "api", maxRequests: 600, windowMs: 60_000 }));

// Explicit JSON/form body size limit (M-BE-7). Honest clients declare
// Content-Length; chunked bodies are measured by reading a clone, so the
// handler still parses the original stream. Binary Safe uploads
// (application/octet-stream) are bounded separately in safe.ts.
app.use("*", async (c, next) => {
  const method = c.req.method;
  if (method === "POST" || method === "PUT" || method === "PATCH") {
    const contentType = c.req.header("Content-Type") ?? "";
    if (
      contentType.includes("application/json") ||
      contentType.includes("application/x-www-form-urlencoded")
    ) {
      const maxBytes = Math.max(
        1024,
        parseIntOr(c.env.MAX_JSON_BODY_BYTES, 10 * 1024 * 1024),
      );
      const declared = c.req.header("Content-Length");
      if (declared !== undefined) {
        const n = Number.parseInt(declared, 10);
        if (Number.isFinite(n) && n > maxBytes) {
          return c.json(
            { error: "payload_too_large", message: `Request body exceeds ${maxBytes} bytes` },
            413,
          );
        }
      }
      try {
        const text = await c.req.raw.clone().text();
        if (new TextEncoder().encode(text).byteLength > maxBytes) {
          return c.json(
            { error: "payload_too_large", message: `Request body exceeds ${maxBytes} bytes` },
            413,
          );
        }
      } catch {
        // Body unreadable here (already consumed / empty) — let the
        // handler surface its own parse error.
      }
    }
  }
  await next();
});

app.get("/health", (c) => {
  // L-BE-2: no version / git hash here either — just liveness.
  return c.json({ status: "ok", service: "openvault-api" });
});

app.route("/", identityRoutes);
app.route("/", vaultRoutes);
app.route("/", safeRoutes);

app.notFound((c) => {
  return c.json({ error: "not_found", message: "Endpoint not found" }, 404);
});

app.onError((err, c) => {
  console.error(
    JSON.stringify({
      level: "error",
      message: "unhandled_worker_error",
      path: new URL(c.req.url).pathname,
      error: err instanceof Error ? err.message : "unknown_error",
    }),
  );
  return c.json({ error: "internal_error", message: "Internal server error" }, 500);
});

async function runMaintenanceAndBackup(env: AppEnv): Promise<void> {
  const now = new Date();
  const nowIso = now.toISOString();
  const staleWindowCutoff = now.getTime() - 24 * 60 * 60 * 1000;

  // 1. Clean expired refresh tokens and stale rate-limit windows
  await env.DB.batch([
    env.DB.prepare("DELETE FROM refresh_tokens WHERE expires_at < ? OR (revoked_at IS NOT NULL AND revoked_at < ?)").bind(
      nowIso,
      new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000).toISOString(),
    ),
    env.DB.prepare("DELETE FROM auth_rate_limits WHERE window_start < ? AND locked_until < ?").bind(
      staleWindowCutoff,
      now.getTime(),
    ),
  ]);

  // 1b. Prune auth audit logs by retention (M-BE-9, default 90 days).
  // Without this, every failed login INSERTs a row that is never deleted
  // and D1 grows unboundedly.
  const auditRetentionDays = Math.max(
    1,
    parseIntOr(env.AUDIT_LOG_RETENTION_DAYS, 90),
  );
  const auditCutoff = new Date(
    now.getTime() - auditRetentionDays * 24 * 60 * 60 * 1000,
  ).toISOString();
  const prunedAudit = await env.DB.prepare(
    "DELETE FROM auth_audit_logs WHERE created_at < ?",
  )
    .bind(auditCutoff)
    .run();
  const prunedAuditCount =
    (prunedAudit as unknown as { meta?: { changes?: number } }).meta?.changes ?? 0;

  // 2. Prune stale pending uploads and expired Vault+ Trash items
  const safePrune = await pruneExpiredSafeItems(env, now);

  // 3. Snapshot each user's encrypted D1 vault to Cloudflare R2
  // (per-user — H-BE-2; see services/backup.ts for the honest limitation
  // that these files are NOT additionally encrypted with a user key).
  const backups = await runAllUserBackups(env, "cron");
  const totalCiphers = backups.reduce((sum, b) => sum + b.cipherCount, 0);
  const totalBytes = backups.reduce((sum, b) => sum + b.bytes, 0);
  console.log(
    JSON.stringify({
      level: "info",
      message: "scheduled_r2_backup_completed",
      userCount: backups.length,
      cipherCount: totalCiphers,
      bytes: totalBytes,
      prunedAuditLogs: prunedAuditCount,
      safePrunedPending: safePrune.prunedPending,
      safePrunedTrash: safePrune.prunedTrash,
    }),
  );
}

export default {
  fetch(request: Request, env: AppEnv, ctx: ExecutionContext): Promise<Response> | Response {
    // M-BE-1: fail fast on missing/short secrets instead of serving
    // traffic with weakened authentication.
    validateRequiredSecrets(env);
    return app.fetch(request, env, ctx);
  },
  scheduled(controller: ScheduledController, env: AppEnv, ctx: ExecutionContext): void {
    console.log(
      JSON.stringify({
        level: "info",
        message: "scheduled_cron_triggered",
        cron: controller.cron,
        scheduledTime: controller.scheduledTime,
      }),
    );
    validateRequiredSecrets(env);
    ctx.waitUntil(runMaintenanceAndBackup(env));
  },
} satisfies ExportedHandler<AppEnv>;
