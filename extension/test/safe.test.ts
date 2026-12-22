import { beforeEach, describe, expect, it, vi } from "vitest";
import { getStrings } from "../src/shared/i18n.js";
import type { SafeConfigDto, SafeStatusResponse } from "../src/shared/safe-types.js";

function createMockStorageArea() {
  let store: Record<string, unknown> = {};
  return {
    get: vi.fn(async (keys?: string | string[] | null) => {
      if (!keys) return { ...store };
      const list = Array.isArray(keys) ? keys : [keys];
      const out: Record<string, unknown> = {};
      for (const k of list) {
        if (k in store) out[k] = store[k];
      }
      return out;
    }),
    set: vi.fn(async (items: Record<string, unknown>) => {
      store = { ...store, ...items };
    }),
    remove: vi.fn(async (keys: string | string[]) => {
      const list = Array.isArray(keys) ? keys : [keys];
      for (const k of list) delete store[k];
    }),
  };
}

describe("OpenVault Extension — Vault+ Service Worker Handler & i18n", () => {
  let localArea: ReturnType<typeof createMockStorageArea>;
  let sessionArea: ReturnType<typeof createMockStorageArea>;
    type StoredWrapper = {
      kdfType: number; kdfIterations: number; kdfMemory?: number | null;
      kdfParallelism?: number | null; salt: string; encryptedSafeKey: string;
      verifierHash: string;
    };
    let serverConfig: (SafeConfigDto & {
      pinVerifierHash?: string | null;
      storedWrappers?: { master?: StoredWrapper; pin?: StoredWrapper };
    }) | null;
    let remoteLockedUntil: number | null;
    let remoteFailedAttempts: number;
    let remoteRecoveryRequired: boolean;
    let requestedPaths: string[];
    let forcedSafeError: { status: number; error: string; message: string } | null;

    beforeEach(() => {
      vi.restoreAllMocks();
      localArea = createMockStorageArea();
      sessionArea = createMockStorageArea();
      serverConfig = null;
      remoteLockedUntil = null;
      remoteFailedAttempts = 0;
      remoteRecoveryRequired = false;
      requestedPaths = [];
      forcedSafeError = null;

      vi.stubGlobal("chrome", {
        storage: {
          local: localArea,
          session: sessionArea,
        },
        alarms: {
          clear: vi.fn(async () => true),
          create: vi.fn(async () => undefined),
        },
      });

      vi.stubGlobal(
        "fetch",
        vi.fn(async (url: string, init?: RequestInit) => {
          const path = new URL(url).pathname;
          requestedPaths.push(path);
          if (path === "/api/openvault/safe/config") {
            if (!serverConfig) {
              return new Response(JSON.stringify({ initialized: false, maxFileBytes: 5242880 }), {
                status: 200,
              });
            }
            const now = Date.now();
            const cooling = Boolean(remoteLockedUntil && remoteLockedUntil > now);
            const isLockedOut = cooling || remoteRecoveryRequired;
            const pinVerifierEnabled = Boolean(serverConfig.pinVerifierHash);
            const withholdKey = isLockedOut || pinVerifierEnabled;
            return new Response(
              JSON.stringify({
                ...serverConfig,
                pinVerifierHash: undefined,
                pinVerifierEnabled,
                passcodeSalt: isLockedOut ? null : serverConfig.passcodeSalt,
                passcodeEncryptedSafeKey: withholdKey ? null : serverConfig.passcodeEncryptedSafeKey,
                failedAttempts: remoteFailedAttempts,
                lockedUntilMs: cooling ? remoteLockedUntil : null,
                recoveryRequired: remoteRecoveryRequired,
                hasMasterWrapper: Boolean(serverConfig.storedWrappers?.master),
                hasPinWrapper: Boolean(serverConfig.storedWrappers?.pin),
                wrappers: {
                  master: serverConfig.storedWrappers?.master
                    ? { ...serverConfig.storedWrappers.master, salt: isLockedOut ? null : serverConfig.storedWrappers.master.salt, encryptedSafeKey: null, verifierEnabled: true }
                    : null,
                  pin: serverConfig.storedWrappers?.pin
                    ? { ...serverConfig.storedWrappers.pin, salt: isLockedOut ? null : serverConfig.storedWrappers.pin.salt, encryptedSafeKey: null, verifierEnabled: true }
                    : null,
                },
                storedWrappers: undefined,
              }),
              { status: 200 },
            );
          }

          if (path === "/api/openvault/safe/setup") {
            const body = JSON.parse(String(init?.body)) as Record<string, unknown>;
            const pinVerifierHash = (body.pinVerifierHash as string | undefined) ?? null;
            serverConfig = {
              initialized: true,
              version: 1,
              kdfType: body.kdfType as number,
              kdfIterations: body.kdfIterations as number,
              kdfMemory: body.kdfMemory as number | null,
              kdfParallelism: body.kdfParallelism as number | null,
              passcodeSalt: body.passcodeSalt as string,
              passcodeEncryptedSafeKey: body.passcodeEncryptedSafeKey as string,
              credentialType: (body.credentialType as "pin" | "passphrase" | undefined) ?? null,
              pinVerifierHash,
              pinVerifierEnabled: Boolean(pinVerifierHash),
              recoverySalt: body.recoverySalt as string,
              recoveryKdfIterations: body.recoveryKdfIterations as number,
              recoveryEncryptedSafeKey: body.recoveryEncryptedSafeKey as string,
              autoLockMinutes: 3,
              failedAttempts: 0,
              lockedUntilMs: null,
              recoveryRequired: false,
              usedBytes: 0,
              itemCount: 0,
              maxFileBytes: 5242880,
              revisionDate: new Date().toISOString(),
              storedWrappers: body.wrappers as NonNullable<typeof serverConfig>["storedWrappers"],
              hasMasterWrapper: Boolean((body.wrappers as any)?.master),
              hasPinWrapper: Boolean((body.wrappers as any)?.pin),
            };
            return new Response(
              JSON.stringify({
                ...serverConfig,
                pinVerifierHash: undefined,
                storedWrappers: undefined,
                wrappers: {
                  master: serverConfig.storedWrappers?.master ? { ...serverConfig.storedWrappers.master, encryptedSafeKey: null, verifierEnabled: true } : null,
                  pin: serverConfig.storedWrappers?.pin ? { ...serverConfig.storedWrappers.pin, encryptedSafeKey: null, verifierEnabled: true } : null,
                },
                passcodeEncryptedSafeKey: pinVerifierHash ? null : serverConfig.passcodeEncryptedSafeKey,
              }),
              { status: 201 },
            );
          }

          if (path === "/api/openvault/safe/unlock-attempt") {
            if (!serverConfig) {
              return new Response(JSON.stringify({ error: "not_initialized" }), { status: 404 });
            }
            const now = Date.now();
            if (remoteRecoveryRequired) {
              return new Response(
                JSON.stringify({
                  error: "safe_recovery_required",
                  message: "PIN attempts exhausted.",
                  failedAttempts: remoteFailedAttempts,
                  lockedUntilMs: null,
                  recoveryRequired: true,
                }),
                { status: 423 },
              );
            }
            if (remoteLockedUntil && remoteLockedUntil > now) {
              return new Response(
                JSON.stringify({
                  error: "safe_cooldown_active",
                  message: "Cooldown active.",
                  failedAttempts: remoteFailedAttempts,
                  lockedUntilMs: remoteLockedUntil,
                  recoveryRequired: false,
                }),
                { status: 429 },
              );
            }
            const body = JSON.parse(String(init?.body)) as { success?: boolean; verifier?: string; credentialType?: "pin" | "passphrase"; wrapper?: "master" | "pin" };
            let isSuccess = false;
            const selectedWrapper = body.wrapper
              ? serverConfig.storedWrappers?.[body.wrapper]
              : undefined;
            if (body.wrapper && !selectedWrapper) {
              return new Response(JSON.stringify({ error: "wrapper_not_configured", failedAttempts: remoteFailedAttempts, lockedUntilMs: null, recoveryRequired: false }), { status: 404 });
            }
            const expectedHash = selectedWrapper?.verifierHash ?? serverConfig.pinVerifierHash;
            if (expectedHash) {
              if (!body.verifier) {
                return new Response(JSON.stringify({ error: "verifier_required" }), { status: 400 });
              }
              const digest = await crypto.subtle.digest(
                "SHA-256",
                new TextEncoder().encode(body.verifier),
              );
              const hex = Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
              isSuccess = hex === expectedHash;
            } else {
              if (body.verifier) {
                return new Response(JSON.stringify({ error: "verifier_not_configured" }), { status: 400 });
              }
              isSuccess = Boolean(body.success);
            }

            if (isSuccess) {
              if (body.verifier && !serverConfig.credentialType && body.credentialType) {
                serverConfig = { ...serverConfig, credentialType: body.credentialType };
              }
              remoteFailedAttempts = 0;
              remoteLockedUntil = null;
              return new Response(
                JSON.stringify({
                  ok: true,
                  credentialType: serverConfig.credentialType ?? null,
                  failedAttempts: 0,
                  lockedUntilMs: null,
                  recoveryRequired: false,
                  ...(expectedHash
                    ? {
                        passcodeEncryptedSafeKey: selectedWrapper?.encryptedSafeKey ?? serverConfig.passcodeEncryptedSafeKey,
                        passcodeSalt: selectedWrapper?.salt ?? serverConfig.passcodeSalt,
                        encryptedSafeKey: selectedWrapper?.encryptedSafeKey ?? serverConfig.passcodeEncryptedSafeKey,
                        salt: selectedWrapper?.salt ?? serverConfig.passcodeSalt,
                      }
                    : {}),
                }),
                { status: 200 },
              );
            }
            remoteFailedAttempts += 1;
            if (remoteFailedAttempts >= 15) {
              remoteRecoveryRequired = true;
              remoteLockedUntil = null;
            } else if (remoteFailedAttempts % 5 === 0) {
              remoteLockedUntil = Date.now() + 15 * 60_000;
            }
            return new Response(
              JSON.stringify({
                ok: false,
                failedAttempts: remoteFailedAttempts,
                lockedUntilMs: remoteLockedUntil,
                recoveryRequired: remoteRecoveryRequired,
              }),
              { status: 200 },
            );
          }

          if (path === "/api/openvault/safe/passcode") {
            if (forcedSafeError) {
              return new Response(JSON.stringify(forcedSafeError), { status: forcedSafeError.status });
            }
            if (remoteRecoveryRequired) {
              return new Response(JSON.stringify({ error: "safe_recovery_required", message: "PIN attempts exhausted. Use Recovery Key flow instead." }), { status: 423 });
            }
            if (remoteLockedUntil && remoteLockedUntil > Date.now()) {
              return new Response(JSON.stringify({ error: "safe_cooldown_active", message: "Too many failed PIN attempts. Cooldown active." }), { status: 429 });
            }
            const body = JSON.parse(String(init?.body)) as Record<string, unknown>;
            const pinVerifierHash = (body.pinVerifierHash as string | undefined) ?? null;
            serverConfig = {
              ...serverConfig!,
              passcodeSalt: body.passcodeSalt as string,
              passcodeEncryptedSafeKey: body.passcodeEncryptedSafeKey as string,
              credentialType: (body.credentialType as "pin" | "passphrase" | undefined) ?? null,
              pinVerifierHash,
              pinVerifierEnabled: Boolean(pinVerifierHash),
              ...(body.recoverySalt
                ? {
                    recoverySalt: body.recoverySalt as string,
                    recoveryKdfIterations: body.recoveryKdfIterations as number,
                    recoveryEncryptedSafeKey: body.recoveryEncryptedSafeKey as string,
                  }
                : {}),
              revisionDate: new Date().toISOString(),
              storedWrappers: body.wrappers as NonNullable<typeof serverConfig>["storedWrappers"],
              hasMasterWrapper: Boolean((body.wrappers as any)?.master),
              hasPinWrapper: Boolean((body.wrappers as any)?.pin),
            };
            return new Response(
              JSON.stringify({
                ...serverConfig,
                pinVerifierHash: undefined,
                storedWrappers: undefined,
                wrappers: {
                  master: serverConfig.storedWrappers?.master ? { ...serverConfig.storedWrappers.master, encryptedSafeKey: null, verifierEnabled: true } : null,
                  pin: serverConfig.storedWrappers?.pin ? { ...serverConfig.storedWrappers.pin, encryptedSafeKey: null, verifierEnabled: true } : null,
                },
                passcodeEncryptedSafeKey: pinVerifierHash ? null : serverConfig.passcodeEncryptedSafeKey,
              }),
              { status: 200 },
            );
          }

          // H-BE-3 (integration): recovery moved to its own endpoint.
          if (path === "/api/openvault/safe/recover") {
            if (forcedSafeError) {
              return new Response(JSON.stringify(forcedSafeError), { status: forcedSafeError.status });
            }
            if (!remoteRecoveryRequired && !(remoteLockedUntil && remoteLockedUntil > Date.now())) {
              return new Response(JSON.stringify({ error: "recovery_not_required", message: "Vault+ is not in recovery state. Use the passcode change endpoint instead." }), { status: 409 });
            }
            const body = JSON.parse(String(init?.body)) as Record<string, unknown>;
            const pinVerifierHash = (body.pinVerifierHash as string | undefined) ?? null;
            remoteFailedAttempts = 0;
            remoteLockedUntil = null;
            remoteRecoveryRequired = false;
            serverConfig = {
              ...serverConfig!,
              passcodeSalt: body.passcodeSalt as string,
              passcodeEncryptedSafeKey: body.passcodeEncryptedSafeKey as string,
              credentialType: (body.credentialType as "pin" | "passphrase" | undefined) ?? null,
              pinVerifierHash,
              pinVerifierEnabled: Boolean(pinVerifierHash),
              ...(body.recoverySalt
                ? {
                    recoverySalt: body.recoverySalt as string,
                    recoveryKdfIterations: body.recoveryKdfIterations as number,
                    recoveryEncryptedSafeKey: body.recoveryEncryptedSafeKey as string,
                  }
                : {}),
              failedAttempts: 0,
              lockedUntilMs: null,
              recoveryRequired: false,
              revisionDate: new Date().toISOString(),
              storedWrappers: body.wrappers as NonNullable<typeof serverConfig>["storedWrappers"],
              hasMasterWrapper: Boolean((body.wrappers as any)?.master),
              hasPinWrapper: Boolean((body.wrappers as any)?.pin),
            };
            return new Response(
              JSON.stringify({
                ...serverConfig,
                pinVerifierHash: undefined,
                storedWrappers: undefined,
                wrappers: {
                  master: serverConfig.storedWrappers?.master ? { ...serverConfig.storedWrappers.master, encryptedSafeKey: null, verifierEnabled: true } : null,
                  pin: serverConfig.storedWrappers?.pin ? { ...serverConfig.storedWrappers.pin, encryptedSafeKey: null, verifierEnabled: true } : null,
                },
                passcodeEncryptedSafeKey: pinVerifierHash ? null : serverConfig.passcodeEncryptedSafeKey,
              }),
              { status: 200 },
            );
          }

        if (path.startsWith("/api/openvault/safe/wrappers/")) {
            const kind = path.split("/").pop() as "master" | "pin";
            const body = JSON.parse(String(init?.body)) as any;
            if (!serverConfig) return new Response(JSON.stringify({ error: "not_initialized" }), { status: 404 });
            if (init?.method === "DELETE") {
              if (kind !== "pin") return new Response(JSON.stringify({ error: "master_wrapper_required" }), { status: 400 });
              const next = { ...(serverConfig.storedWrappers ?? {}) };
              delete next.pin;
              serverConfig = { ...serverConfig, storedWrappers: next, hasPinWrapper: false };
              return new Response(JSON.stringify({ ok: true, hasPinWrapper: false }), { status: 200 });
            }
            const next = { ...(serverConfig.storedWrappers ?? {}), [kind]: body.wrapper };
            // Legacy PIN preservation on master migration (backend rule).
            if (kind === "master" && serverConfig.credentialType === "pin" && serverConfig.pinVerifierHash && !next.pin) {
              next.pin = {
                kdfType: serverConfig.kdfType!, kdfIterations: serverConfig.kdfIterations!,
                kdfMemory: serverConfig.kdfMemory, kdfParallelism: serverConfig.kdfParallelism,
                salt: serverConfig.passcodeSalt!, encryptedSafeKey: serverConfig.passcodeEncryptedSafeKey!,
                verifierHash: serverConfig.pinVerifierHash,
              };
            }
            serverConfig = {
              ...serverConfig,
              storedWrappers: next,
              hasMasterWrapper: Boolean(next.master),
              hasPinWrapper: Boolean(next.pin),
              ...(kind === "master"
                ? {
                    kdfType: body.wrapper.kdfType, kdfIterations: body.wrapper.kdfIterations,
                    kdfMemory: body.wrapper.kdfMemory, kdfParallelism: body.wrapper.kdfParallelism,
                    passcodeSalt: body.wrapper.salt,
                    passcodeEncryptedSafeKey: body.wrapper.encryptedSafeKey,
                    credentialType: "passphrase" as const,
                    pinVerifierHash: body.wrapper.verifierHash,
                    pinVerifierEnabled: true,
                  }
                : {}),
              revisionDate: new Date().toISOString(),
            };
            return new Response(JSON.stringify({
              ...serverConfig, pinVerifierHash: undefined, storedWrappers: undefined,
              passcodeEncryptedSafeKey: null,
              wrappers: {
                master: next.master ? { ...next.master, encryptedSafeKey: null, verifierEnabled: true } : null,
                pin: next.pin ? { ...next.pin, encryptedSafeKey: null, verifierEnabled: true } : null,
              },
            }), { status: 200 });
          }

          if (path === "/api/openvault/safe/recovery-key") {
            const body = JSON.parse(String(init?.body)) as any;
            serverConfig = {
              ...serverConfig!,
              recoverySalt: body.recoverySalt,
              recoveryKdfIterations: body.recoveryKdfIterations,
              recoveryEncryptedSafeKey: body.recoveryEncryptedSafeKey,
              revisionDate: new Date().toISOString(),
            };
            return new Response(JSON.stringify({ ...serverConfig, pinVerifierHash: undefined, storedWrappers: undefined, passcodeEncryptedSafeKey: null }), { status: 200 });
          }

        return new Response(JSON.stringify({ error: "not_found" }), { status: 404 });
      }),
    );
  });

  it("passphrase-created safe (Android) unlocks with passphrase; PIN mismatch burns no attempt; unknown backfills", async () => {
    const crypto = await import("@openvault/crypto-core");
    const { handleSafeMessage } = await import("../src/background/safe-handler.js");
    const deps = {
      getAccount: async () => ({
        serverUrl: "https://vault.openvault.test",
        email: "user@openvault.test",
        name: "Owner",
        kdfConfig: { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 },
        protectedKey: "2.a|b|c",
        encryptedPrivateKey: null,
        refreshToken: "rt",
        lastRevisionMs: 1,
        lastSyncAt: null,
      }),
      withValidAccessToken: async <T>(op: (url: string, tok: string) => Promise<T>) =>
        op("https://vault.openvault.test", "jwt-token"),
    };
    const kdf = { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 } as const;
    const safeKey = crypto.generateSafeKey();
    const recovery = crypto.generateRecoveryKey();
    const wrapped = await crypto.protectSafeKeyWithPassphrase(
      safeKey,
      "vault-passphrase-2026",
      kdf,
    );
    const recWrapped = await crypto.protectSafeKeyWithRecoveryKey(safeKey, recovery.formatted);
    const verifier = await crypto.deriveSafePinVerifier(
      "vault-passphrase-2026",
      wrapped.saltB64,
      wrapped.kdfConfig,
      "passphrase",
    );
    const pinVerifierHash = await crypto.sha256HexBytes(crypto.utf8ToBytes(verifier));
    serverConfig = {
      initialized: true,
      version: 1,
      kdfType: wrapped.kdfConfig.kdf,
      kdfIterations: wrapped.kdfConfig.kdfIterations,
      kdfMemory: wrapped.kdfConfig.kdfMemory ?? null,
      kdfParallelism: wrapped.kdfConfig.kdfParallelism ?? null,
      passcodeSalt: wrapped.saltB64,
      passcodeEncryptedSafeKey: wrapped.encryptedSafeKey,
      credentialType: "passphrase",
      pinVerifierHash,
      pinVerifierEnabled: true,
      recoverySalt: recWrapped.saltB64,
      recoveryKdfIterations: recWrapped.iterations,
      recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
      autoLockMinutes: 3,
      failedAttempts: 0,
      lockedUntilMs: null,
      recoveryRequired: false,
      usedBytes: 0,
      itemCount: 0,
      maxFileBytes: 5242880,
      revisionDate: new Date().toISOString(),
    };

    const status = (await handleSafeMessage(
      { type: "SAFE_GET_STATUS", forceSync: true },
      deps,
    )) as { ok: true; data: SafeStatusResponse };
    expect(status.data.credentialType).toBe("passphrase");

    // Wrong-kind attempt is rejected locally, no lockout attempt burned.
    const pinTry = await handleSafeMessage(
      { type: "SAFE_UNLOCK_CREDENTIAL", secret: "135790", credentialType: "pin" },
      deps,
    );
    expect(pinTry.ok).toBe(false);
    expect(remoteFailedAttempts).toBe(0);

    const ok = await handleSafeMessage(
      {
        type: "SAFE_UNLOCK_CREDENTIAL",
        secret: "vault-passphrase-2026",
        credentialType: "passphrase",
      },
      deps,
    );
    expect(ok.ok).toBe(true);
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);

    // Legacy unknown type: proved passphrase unlock backfills it.
    serverConfig = { ...serverConfig, credentialType: null };
    const legacy = await handleSafeMessage(
      {
        type: "SAFE_UNLOCK_CREDENTIAL",
        secret: "vault-passphrase-2026",
        credentialType: "passphrase",
      },
      deps,
    );
    expect(legacy.ok).toBe(true);
    expect(serverConfig.credentialType).toBe("passphrase");

    // Change current passphrase -> new PIN syncs type pin.
    const change = await handleSafeMessage(
      {
        type: "SAFE_CHANGE_PIN",
        currentPin: "",
        newPin: "135790",
        currentSecret: "vault-passphrase-2026",
        currentCredentialType: "passphrase",
        newSecret: "135790",
        newCredentialType: "pin",
        masterPassword: "test-master-password",
      },
      deps,
    );
    expect(change.ok).toBe(true);
    // Legacy mirror is master; PIN lives in its own wrapper.
    expect(serverConfig.credentialType).toBe("passphrase");
    expect(serverConfig.storedWrappers?.pin).toBeTruthy();
    expect(serverConfig.storedWrappers?.master).toBeTruthy();
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    const pinOk = await handleSafeMessage(
      { type: "SAFE_UNLOCK_CREDENTIAL", secret: "135790", credentialType: "pin" },
      deps,
    );
    expect(pinOk.ok).toBe(true);
  }, 30_000);

  it("provides full EN/VI i18n strings for Vault+", () => {
    const en = getStrings("en");
    const vi = getStrings("vi");
    expect(en.vaultPlus).toBe("Vault+");
    expect(vi.vaultPlus).toBe("Vault+");
    expect(en.vaultPlusRecoveryRequiredTitle.length).toBeGreaterThan(5);
    expect(vi.vaultPlusRecoveryRequiredTitle.length).toBeGreaterThan(5);
  });

  it("handles setup, lock, PIN unlock, 5-fail cooldown, 15-fail recovery lockout, and Recovery Key reset", async () => {
    const { handleSafeMessage } = await import("../src/background/safe-handler.js");
    const deps = {
      getAccount: async () => ({
        serverUrl: "https://vault.openvault.test",
        email: "user@openvault.test",
        name: "Owner",
        kdfConfig: { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 },
        protectedKey: "2.a|b|c",
        encryptedPrivateKey: null,
        refreshToken: "rt",
        lastRevisionMs: 1,
        lastSyncAt: null,
      }),
      withValidAccessToken: async <T>(op: (url: string, tok: string) => Promise<T>) =>
        op("https://vault.openvault.test", "jwt-token"),
    };

    const setupRes = await handleSafeMessage({ type: "SAFE_SETUP", pin: "246810", masterPassword: "test-master-password" }, deps);
    expect(setupRes.ok).toBe(true);
    const { recoveryKey } = (setupRes as { ok: true; data: { recoveryKey: string } }).data;
    expect(recoveryKey.startsWith("OVRK-")).toBe(true);

    // Lock clears session RAM
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    const lockedStatus = await handleSafeMessage({ type: "SAFE_GET_STATUS", forceSync: true }, deps);
    expect((lockedStatus as { ok: true; data: SafeStatusResponse }).data.unlocked).toBe(false);

    // Valid 6-digit PIN unlocks
    const okUnlock = await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "246810" }, deps);
    expect(okUnlock.ok).toBe(true);
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);

    // 5 failed PIN attempts -> 15-minute cooldown
    for (let i = 1; i <= 5; i++) {
      const fail = await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "000000" }, deps);
      expect(fail.ok).toBe(false);
    }
    const coolingStatus = (
      await handleSafeMessage({ type: "SAFE_GET_STATUS", forceSync: true }, deps)
    ) as { ok: true; data: SafeStatusResponse };
    expect(coolingStatus.data.failedAttempts).toBe(5);
    expect(coolingStatus.data.lockedUntilMs).toBeGreaterThan(Date.now());

    // Blocked even with correct PIN during cooldown
    const blocked = await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "246810" }, deps);
    expect(blocked.ok).toBe(false);

    // Simulate cooldown expiry twice until 15th failure triggers permanent recoveryRequired
    for (const batchStart of [6, 11]) {
      remoteLockedUntil = Date.now() - 1000;
      const localRes = await localArea.get("ov_safe_lockout");
      await localArea.set({
        ov_safe_lockout: { ...(localRes.ov_safe_lockout as object), lockedUntilMs: null },
      });
      await handleSafeMessage({ type: "SAFE_GET_STATUS", forceSync: true }, deps);
      for (let i = batchStart; i < batchStart + 5; i++) {
        const fail = await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "000000" }, deps);
        expect(fail.ok).toBe(false);
      }
    }

    const recoveryStatus = (
      await handleSafeMessage({ type: "SAFE_GET_STATUS", forceSync: true }, deps)
    ) as { ok: true; data: SafeStatusResponse };
    expect(recoveryStatus.data.failedAttempts).toBe(15);
    expect(recoveryStatus.data.recoveryRequired).toBe(true);

    // Recover using standalone Recovery Key & set new 6-digit PIN
    // H-BE-3 (integration): recovery requires master-password re-auth.
    const recoverRes = await handleSafeMessage(
      { type: "SAFE_RECOVER", recoveryKey, newPin: "987654", rotateRecoveryKey: false, masterPassword: "test-master-password" },
      deps,
    );
    expect(recoverRes.ok).toBe(true);

    // Lock and unlock cleanly with new PIN
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    const unlockNewPin = await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "987654" }, deps);
    expect(unlockNewPin.ok).toBe(true);

    // Folder CRUD & deduplication in SAFE_* messages
    const f1 = await handleSafeMessage({ type: "SAFE_CREATE_FOLDER", name: "Passports" }, deps);
    expect(f1.ok).toBe(true);
    expect((f1 as { ok: true; data: string[] }).data).toEqual(["Passports"]);

    const f2 = await handleSafeMessage({ type: "SAFE_CREATE_FOLDER", name: "  passports  " }, deps);
    expect(f2.ok).toBe(true);
    expect((f2 as { ok: true; data: string[] }).data).toEqual(["Passports"]);

    const listed = await handleSafeMessage({ type: "SAFE_LIST_FOLDERS" }, deps);
    expect((listed as { ok: true; data: string[] }).data).toEqual(["Passports"]);
  }, 30_000);

  it("recovers in normal state via passcode endpoint and in cooldown via recover endpoint", async () => {
    const { handleSafeMessage } = await import("../src/background/safe-handler.js");
    const deps = {
      getAccount: async () => ({
        serverUrl: "https://vault.openvault.test",
        email: "user@openvault.test",
        name: "Owner",
        kdfConfig: { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 },
        protectedKey: "2.a|b|c",
        encryptedPrivateKey: null,
        refreshToken: "rt",
        lastRevisionMs: 1,
        lastSyncAt: null,
      }),
      withValidAccessToken: async <T>(op: (url: string, tok: string) => Promise<T>) =>
        op("https://vault.openvault.test", "jwt-token"),
    };

    const setupRes = await handleSafeMessage({ type: "SAFE_SETUP", pin: "246810", masterPassword: "test-master-password" }, deps);
    expect(setupRes.ok).toBe(true);
    const { recoveryKey } = (setupRes as { ok: true; data: { recoveryKey: string } }).data;
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);

    // Regression: forgot-PIN recovery while the safe is in the normal state
    // must not call /recover (backend returns 409 recovery_not_required).
    requestedPaths = [];
    const normalRecover = await handleSafeMessage(
      { type: "SAFE_RECOVER", recoveryKey, newPin: "135790", rotateRecoveryKey: true, masterPassword: "test-master-password" },
      deps,
    );
    expect(normalRecover.ok).toBe(true);
    expect(requestedPaths).toContain("/api/openvault/safe/passcode");
    expect(requestedPaths).not.toContain("/api/openvault/safe/recover");
    const rotatedKey = (normalRecover as { ok: true; data: { recoveryKey: string } }).data.recoveryKey;
    expect(rotatedKey.startsWith("OVRK-")).toBe(true);
    expect(rotatedKey).not.toBe(recoveryKey);

    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    expect((await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "135790" }, deps)).ok).toBe(true);
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);

    // Five failures enter cooldown; recovery then must use /recover, which
    // is the endpoint allowed to clear the lockout counters.
    for (let i = 0; i < 5; i++) {
      expect((await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "000000" }, deps)).ok).toBe(false);
    }
    expect(remoteLockedUntil).toBeGreaterThan(Date.now());
    requestedPaths = [];
    const cooldownRecover = await handleSafeMessage(
      { type: "SAFE_RECOVER", recoveryKey: rotatedKey, newPin: "975310", rotateRecoveryKey: false, masterPassword: "test-master-password" },
      deps,
    );
    expect(cooldownRecover.ok).toBe(true);
    expect(requestedPaths).toContain("/api/openvault/safe/recover");
    expect(requestedPaths).not.toContain("/api/openvault/safe/passcode");
    expect(remoteFailedAttempts).toBe(0);
    expect(remoteLockedUntil).toBeNull();

    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    expect((await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "975310" }, deps)).ok).toBe(true);
  }, 30_000);

  it("localizes backend recovery errors instead of leaking English messages", async () => {
    const { handleSafeMessage } = await import("../src/background/safe-handler.js");
    const deps = {
      getAccount: async () => ({
        serverUrl: "https://vault.openvault.test",
        email: "user@openvault.test",
        name: "Owner",
        kdfConfig: { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 },
        protectedKey: "2.a|b|c",
        encryptedPrivateKey: null,
        refreshToken: "rt",
        lastRevisionMs: 1,
        lastSyncAt: null,
      }),
      withValidAccessToken: async <T>(op: (url: string, tok: string) => Promise<T>) =>
        op("https://vault.openvault.test", "jwt-token"),
    };
    await localArea.set({ ov_settings: { language: "vi", languageExplicit: true } });
    const setupRes = await handleSafeMessage({ type: "SAFE_SETUP", pin: "246810", masterPassword: "test-master-password" }, deps);
    const { recoveryKey } = (setupRes as { ok: true; data: { recoveryKey: string } }).data;
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    forcedSafeError = { status: 400, error: "invalid_password", message: "Master Password is incorrect" };
    const res = await handleSafeMessage(
      { type: "SAFE_RECOVER", recoveryKey, newPin: "135790", rotateRecoveryKey: false, masterPassword: "wrong" },
      deps,
    );
    expect(res).toEqual({ ok: false, error: "Mật khẩu chính không đúng." });
  }, 30_000);

  it("supports verifier PIN change and legacy (no-verifier) fallback configs", async () => {
    const { handleSafeMessage } = await import("../src/background/safe-handler.js");
    const deps = {
      getAccount: async () => ({
        serverUrl: "https://vault.openvault.test",
        email: "user@openvault.test",
        name: "Owner",
        kdfConfig: { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 },
        protectedKey: "2.a|b|c",
        encryptedPrivateKey: null,
        refreshToken: "rt",
        lastRevisionMs: 1,
        lastSyncAt: null,
      }),
      withValidAccessToken: async <T>(op: (url: string, tok: string) => Promise<T>) =>
        op("https://vault.openvault.test", "jwt-token"),
    };

    // 1. Verifier mode setup & change PIN
    const setupRes = await handleSafeMessage({ type: "SAFE_SETUP", pin: "246810", masterPassword: "test-master-password" }, deps);
    expect(setupRes.ok).toBe(true);
    expect(serverConfig?.pinVerifierHash).toMatch(/^[0-9a-f]{64}$/);

    const changeFail = await handleSafeMessage(
      {
        type: "SAFE_CHANGE_PIN",
        currentPin: "111111",
        newPin: "654321",
        masterPassword: "test-master-password",
      },
      deps,
    );
    expect(changeFail.ok).toBe(false);
    expect(remoteFailedAttempts).toBe(1);

    const changeOk = await handleSafeMessage(
      {
        type: "SAFE_CHANGE_PIN",
        currentPin: "246810",
        newPin: "654321",
        masterPassword: "test-master-password",
      },
      deps,
    );
    expect(changeOk.ok).toBe(true);

    // 2. Simulate legacy server config (pinVerifierHash = null)
    serverConfig = {
      ...serverConfig!,
      pinVerifierHash: null,
      pinVerifierEnabled: false,
    };
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    const legacyUnlock = await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "654321" }, deps);
    expect(legacyUnlock.ok).toBe(true);
  }, 30_000);

  it("returns error instead of false uninitialized state when SAFE_GET_STATUS gets 401 without cached config", async () => {
    const { ApiError } = await import("../src/shared/api.js");
    const { handleSafeMessage } = await import("../src/background/safe-handler.js");
    const deps = {
      getAccount: async () => ({
        serverUrl: "https://vault.openvault.test",
        email: "user@openvault.test",
        name: "Owner",
        kdfConfig: { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 },
        protectedKey: "2.a|b|c",
        encryptedPrivateKey: null,
        refreshToken: "rt",
        lastRevisionMs: 1,
        lastSyncAt: null,
      }),
      withValidAccessToken: async () => {
        throw new ApiError(401, "SESSION_EXPIRED");
      },
    };

    const res = await handleSafeMessage({ type: "SAFE_GET_STATUS", forceSync: true }, deps);
    expect(res.ok).toBe(false);
    if (!res.ok) {
      expect(res.error).toBe("SESSION_EXPIRED");
    }
  });

  it("Ponytail E4: SAFE_RECOVER calls unlockMainVaultIfLocked when main vault is locked and localizes failures", async () => {
    const { ApiError } = await import("../src/shared/api.js");
    const { handleSafeMessage } = await import("../src/background/safe-handler.js");
    let unlockCalledWith = "";
    const deps = {
      getAccount: async () => ({
        serverUrl: "https://vault.openvault.test",
        email: "user@openvault.test",
        name: "Owner",
        kdfConfig: { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 },
        protectedKey: "2.a|b|c",
        encryptedPrivateKey: null,
        lastRevisionMs: 1,
        lastSyncAt: null,
      }),
      withValidAccessToken: async () => {
        throw new Error("Vault đang khóa.");
      },
      unlockMainVaultIfLocked: async (masterPassword: string) => {
        unlockCalledWith = masterPassword;
        throw new ApiError(401, "Master password is incorrect.", "invalid_password");
      },
    };

    const res = await handleSafeMessage(
      {
        type: "SAFE_RECOVER",
        recoveryKey: "OVRK-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF-0000-1111",
        newPin: "654321",
        rotateRecoveryKey: false,
        masterPassword: "WrongPassword!1",
      },
      deps,
    );
    expect(unlockCalledWith).toBe("WrongPassword!1");
    expect(res.ok).toBe(false);
    if (!res.ok) {
      expect(res.error.toLowerCase()).toMatch(/master password|mật khẩu chính/);
    }
  });

  it("dual wrappers: setup PIN+master, PIN-only migration, remove PIN", async () => {
    const crypto = await import("@openvault/crypto-core");
    const { handleSafeMessage } = await import("../src/background/safe-handler.js");
    const deps = {
      getAccount: async () => ({
        serverUrl: "https://vault.openvault.test",
        email: "user@openvault.test",
        name: "Owner",
        kdfConfig: { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 },
        protectedKey: "2.a|b|c",
        encryptedPrivateKey: null,
        refreshToken: "rt",
        lastRevisionMs: 1,
        lastSyncAt: null,
      }),
      withValidAccessToken: async <T>(op: (url: string, tok: string) => Promise<T>) =>
        op("https://vault.openvault.test", "jwt-token"),
    };

    // New setup creates both wrappers; both secrets unlock.
    const setup = await handleSafeMessage(
      { type: "SAFE_SETUP", pin: "246810", masterPassword: "test-master-password" },
      deps,
    );
    expect(setup.ok).toBe(true);
    expect(serverConfig?.storedWrappers?.master).toBeTruthy();
    expect(serverConfig?.storedWrappers?.pin).toBeTruthy();
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    expect(
      (await handleSafeMessage(
        { type: "SAFE_UNLOCK_CREDENTIAL", secret: "test-master-password", credentialType: "passphrase" },
        deps,
      )).ok,
    ).toBe(true);
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    expect((await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "246810" }, deps)).ok).toBe(true);

    // Remove PIN: PIN tab then fails without burning an attempt,
    // master still unlocks.
    const removed = await handleSafeMessage(
      { type: "SAFE_REMOVE_PIN", masterPassword: "test-master-password" },
      deps,
    );
    expect(removed.ok).toBe(true);
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    const pinTry = await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "246810" }, deps);
    expect(pinTry.ok).toBe(false);
    expect(remoteFailedAttempts).toBe(0);
    expect(
      (await handleSafeMessage(
        { type: "SAFE_UNLOCK_CREDENTIAL", secret: "test-master-password", credentialType: "passphrase" },
        deps,
      )).ok,
    ).toBe(true);

    // Legacy PIN-only safe: status asks migration, PIN unlock works,
    // adding master preserves PIN and enables master unlock.
    const kdf = { kdf: 1, kdfIterations: 3, kdfMemory: 64, kdfParallelism: 4 } as const;
    const safeKey = crypto.generateSafeKey();
    const recovery = crypto.generateRecoveryKey();
    const pinWrapped = await crypto.protectSafeKeyWithPin(safeKey, "135790", kdf);
    const recWrapped = await crypto.protectSafeKeyWithRecoveryKey(safeKey, recovery.formatted);
    const verifier = await crypto.deriveSafePinVerifier("135790", pinWrapped.saltB64, kdf, "pin");
    serverConfig = {
      initialized: true,
      version: 1,
      kdfType: pinWrapped.kdfConfig.kdf,
      kdfIterations: pinWrapped.kdfConfig.kdfIterations,
      kdfMemory: pinWrapped.kdfConfig.kdfMemory ?? null,
      kdfParallelism: pinWrapped.kdfConfig.kdfParallelism ?? null,
      passcodeSalt: pinWrapped.saltB64,
      passcodeEncryptedSafeKey: pinWrapped.encryptedSafeKey,
      credentialType: "pin",
      pinVerifierHash: await crypto.sha256HexBytes(crypto.utf8ToBytes(verifier)),
      pinVerifierEnabled: true,
      recoverySalt: recWrapped.saltB64,
      recoveryKdfIterations: recWrapped.iterations,
      recoveryEncryptedSafeKey: recWrapped.encryptedSafeKey,
      autoLockMinutes: 3,
      failedAttempts: 0,
      lockedUntilMs: null,
      recoveryRequired: false,
      usedBytes: 0,
      itemCount: 0,
      maxFileBytes: 5242880,
      revisionDate: new Date().toISOString(),
      storedWrappers: undefined,
      hasMasterWrapper: false,
      hasPinWrapper: false,
    };
    remoteFailedAttempts = 0;
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    const status = (await handleSafeMessage(
      { type: "SAFE_GET_STATUS", forceSync: true },
      deps,
    )) as { ok: true; data: SafeStatusResponse };
    expect(status.data.needsMasterMigration).toBe(true);
    expect(status.data.hasMasterWrapper).toBe(false);
    expect((await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "135790" }, deps)).ok).toBe(true);
    const migrated = (await handleSafeMessage(
      { type: "SAFE_ADD_MASTER_WRAPPER", masterPassword: "test-master-password" },
      deps,
    )) as { ok: true; data: SafeStatusResponse };
    expect(migrated.ok).toBe(true);
    expect(migrated.data.hasMasterWrapper).toBe(true);
    expect(migrated.data.hasPinWrapper).toBe(true);
    expect(migrated.data.needsMasterMigration).toBe(false);
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    expect(
      (await handleSafeMessage(
        { type: "SAFE_UNLOCK_CREDENTIAL", secret: "test-master-password", credentialType: "passphrase" },
        deps,
      )).ok,
    ).toBe(true);
    await handleSafeMessage({ type: "SAFE_LOCK" }, deps);
    expect((await handleSafeMessage({ type: "SAFE_UNLOCK_PIN", pin: "135790" }, deps)).ok).toBe(true);
  }, 60_000);

});
