import path from "node:path";
import { cloudflareTest, readD1Migrations } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

export default defineConfig({
  plugins: [
    cloudflareTest(async () => {
      const migrationsPath = path.join(import.meta.dirname, "migrations");
      const migrations = await readD1Migrations(migrationsPath);

      return {
        config: true,
        miniflare: {
          bindings: {
            TEST_MIGRATIONS: migrations,
            // Tests register fresh accounts, so signup is ON here only.
            // Production default in cloudflare.config.ts is "false" (H-BE-1).
            ALLOW_SIGNUP: "true",
            // TEST-ONLY secrets (L-BE-4): these values exist solely so the
            // miniflare test worker passes startup validation. They are
            // NOT production secrets, must never be copied to a real
            // deployment, and are long enough only to satisfy the >=32
            // character fail-fast checks in src/security/*.
            JWT_SIGNING_SECRET: "test-jwt-signing-secret-must-be-at-least-32-chars-long-2026",
            PASSWORD_PEPPER: "test-password-pepper-must-be-at-least-32-chars-long-2026",
          },
        },
      };
    }),
  ],
  test: {
    setupFiles: ["./test/apply-migrations.ts"],
  },
});
