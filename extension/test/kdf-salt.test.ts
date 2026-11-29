import { describe, expect, it } from "vitest";
import { bytesToBase64 } from "@openvault/crypto-core";
import { resolveKdfSalt } from "../src/shared/kdf-salt.js";

/**
 * L-CR-1 follow-up: salt resolution precedence for login / unlock / re-auth.
 * Server salt wins, then the locally cached salt, then legacy email salt
 * (undefined = derive from email). A random salt is never invented here.
 */
describe("resolveKdfSalt", () => {
  const saltB64 = bytesToBase64(new Uint8Array(16).fill(7));
  const otherB64 = bytesToBase64(new Uint8Array(16).fill(9));

  it("prefers the server salt over the cached salt", () => {
    const out = resolveKdfSalt(saltB64, otherB64);
    expect(out && bytesToBase64(out)).toBe(saltB64);
  });

  it("falls back to the cached salt when the server has none", () => {
    const out = resolveKdfSalt(undefined, otherB64);
    expect(out && bytesToBase64(out)).toBe(otherB64);
  });

  it("returns undefined (legacy email salt) when neither side has one", () => {
    expect(resolveKdfSalt(undefined, undefined)).toBeUndefined();
    expect(resolveKdfSalt(null, null)).toBeUndefined();
  });

  it("falls back to legacy salt on a malformed stored value instead of crashing", () => {
    expect(resolveKdfSalt(undefined, "not-a-salt")).toBeUndefined();
  });
});
