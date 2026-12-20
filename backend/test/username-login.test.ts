import {
  KdfType,
  deriveMasterKey,
  deriveMasterKeyWithRandomSalt,
  deriveMasterPasswordHash,
  generateKdfSaltB64,
  generateProtectedRsaKeyPair,
  generateUserSymmetricKey,
  protectSymmetricKey,
  stretchMasterKey,
  unprotectSymmetricKey,
} from "@openvault/crypto-core";
import { applyD1Migrations, reset } from "cloudflare:test";
import { env, exports } from "cloudflare:workers";
import { beforeEach, describe, expect, it } from "vitest";

async function apiFetch(path: string, init?: RequestInit): Promise<Response> {
  return exports.default!.fetch(`https://vault.openvault.test${path}`, init);
}

const PASSWORD = "Master-Password!2026";
const KDF = { kdf: KdfType.PBKDF2_SHA256, kdfIterations: 600_000 };

async function register(opts: {
  email: string;
  username?: string;
  kdfSalt?: string;
}) {
  const masterKey = opts.kdfSalt
    ? await deriveMasterKeyWithRandomSalt(PASSWORD, opts.kdfSalt, KDF)
    : await deriveMasterKey(PASSWORD, opts.email, KDF);
  const hash = await deriveMasterPasswordHash(masterKey, PASSWORD, 1);
  const userKey = generateUserSymmetricKey();
  const protectedKey = await protectSymmetricKey(
    userKey,
    await stretchMasterKey(masterKey),
  );
  const rsa = await generateProtectedRsaKeyPair(userKey);
  const res = await apiFetch("/identity/accounts/register/finish", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      email: opts.email,
      username: opts.username,
      masterPasswordHash: hash,
      userSymmetricKey: protectedKey,
      kdf: KDF.kdf,
      kdfIterations: KDF.kdfIterations,
      kdfSalt: opts.kdfSalt,
      userAsymmetricKeys: rsa,
    }),
  });
  expect(res.status).toBe(200);
  return { hash, userKey, protectedKey };
}

async function prelogin(identifier: string) {
  const res = await apiFetch("/identity/accounts/prelogin", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email: identifier }),
  });
  expect(res.status).toBe(200);
  return (await res.json()) as {
    kdf: number;
    kdfIterations: number;
    kdfSalt: string | null;
  };
}

async function tokenLogin(identifier: string, hash: string) {
  return apiFetch("/identity/connect/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "password",
      username: identifier,
      password: hash,
      scope: "api offline_access",
      client_id: "mobile",
      deviceIdentifier: "test-device",
      deviceName: "Test",
    }).toString(),
  });
}

describe("username-or-email login", () => {
  beforeEach(async () => {
    await reset();
    await applyD1Migrations(env.DB, env.TEST_MIGRATIONS);
  });

  it("registers with a username and signs in by username (random salt)", async () => {
    const kdfSalt = generateKdfSaltB64();
    const { hash, userKey } = await register({
      email: "owner@openvault.test",
      username: "BryantBui",
      kdfSalt,
    });

    const pre = await prelogin("bryantbui");
    expect(pre.kdfSalt).toBe(kdfSalt);

    const res = await tokenLogin("bryantbui", hash);
    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      Key: string;
      email: string;
      username: string;
    };
    expect(body.email).toBe("owner@openvault.test");
    expect(body.username).toBe("bryantbui");
    const masterKey = await deriveMasterKeyWithRandomSalt(
      PASSWORD,
      kdfSalt,
      KDF,
    );
    const recovered = await unprotectSymmetricKey(
      body.Key,
      await stretchMasterKey(masterKey),
    );
    expect(recovered).toEqual(userKey);
  });

  it("unknown username gets the deterministic dummy, never a 400", async () => {
    const a = await prelogin("no-such-user");
    const b = await prelogin("no-such-user");
    expect(a).toEqual(b);
    expect(a.kdfSalt).toBeNull();
    const res = await tokenLogin("no-such-user", "x".repeat(44));
    expect(res.status).toBe(400);
    const body = (await res.json()) as { error_description: string };
    expect(body.error_description).toBe("invalid_username_or_password");
  });

  it("legacy email-salt account backfills username + random salt, then username login works", async () => {
    const email = "legacy@openvault.test";
    const { hash, userKey } = await register({ email });

    // Email login first (legacy salt derived from email).
    const loginRes = await tokenLogin(email, hash);
    expect(loginRes.status).toBe(200);
    const { access_token } = (await loginRes.json()) as {
      access_token: string;
    };

    // Claim without migration: stored, but not ready and prelogin
    // still answers with the dummy (email never leaks).
    const claimOnly = await apiFetch("/api/accounts/username-login", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${access_token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        username: "legacyuser",
        masterPasswordHash: hash,
      }),
    });
    expect(claimOnly.status).toBe(200);
    expect(
      ((await claimOnly.json()) as { usernameLoginReady: boolean })
        .usernameLoginReady,
    ).toBe(false);
    expect((await prelogin("legacyuser")).kdfSalt).toBeNull();

    // Migrate: random salt + new hash + rewrapped key, same password.
    const kdfSalt = generateKdfSaltB64();
    const newMasterKey = await deriveMasterKeyWithRandomSalt(
      PASSWORD,
      kdfSalt,
      KDF,
    );
    const newHash = await deriveMasterPasswordHash(
      newMasterKey,
      PASSWORD,
      1,
    );
    const newProtectedKey = await protectSymmetricKey(
      userKey,
      await stretchMasterKey(newMasterKey),
    );
    const migrate = await apiFetch("/api/accounts/username-login", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${access_token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        username: "legacyuser",
        masterPasswordHash: hash,
        newMasterPasswordHash: newHash,
        key: newProtectedKey,
        kdfSalt,
      }),
    });
    expect(migrate.status).toBe(200);
    expect(
      ((await migrate.json()) as { usernameLoginReady: boolean })
        .usernameLoginReady,
    ).toBe(true);

    // Username prelogin now returns the random salt; username and
    // email login both work with the new hash, old hash is dead.
    expect((await prelogin("legacyuser")).kdfSalt).toBe(kdfSalt);
    expect((await tokenLogin("legacyuser", newHash)).status).toBe(200);
    expect((await tokenLogin(email, newHash)).status).toBe(200);
    expect((await tokenLogin(email, hash)).status).toBe(400);
  });
});
