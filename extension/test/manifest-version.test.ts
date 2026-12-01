import { describe, expect, it } from "vitest";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  parseChromeExtensionVersion,
  readRepoVersion,
  stampDistManifest,
} from "../scripts/stamp-manifest.mjs";

const CHROME_VERSION_RE = /^(?:0|[1-9]\d*)(?:\.(?:0|[1-9]\d*)){0,3}$/;

describe("extension manifest single-source-of-truth versioning", () => {
  it("reads repo-root VERSION as a valid numeric Chrome MV3 version", () => {
    const version = readRepoVersion();
    expect(version).toBe("0.0.1");
    expect(version).toMatch(CHROME_VERSION_RE);
  });

  it("parses numeric versions and strips prerelease/build tags", () => {
    expect(parseChromeExtensionVersion("0.0.1")).toBe("0.0.1");
    expect(parseChromeExtensionVersion("1.0.0")).toBe("1.0.0");
    expect(parseChromeExtensionVersion("1.2.3.4")).toBe("1.2.3.4");
    expect(parseChromeExtensionVersion("0.0.1-alpha\n")).toBe("0.0.1");
    expect(parseChromeExtensionVersion("1.0.0-rc1+42")).toBe("1.0.0");
  });

  it("rejects invalid Chrome MV3 versions", () => {
    expect(() => parseChromeExtensionVersion("")).toThrow();
    expect(() => parseChromeExtensionVersion("0.0.0")).toThrow();
    expect(() => parseChromeExtensionVersion("01.0.0")).toThrow();
    expect(() => parseChromeExtensionVersion("1.0.65536")).toThrow();
    expect(() => parseChromeExtensionVersion("1.2.3.4.5")).toThrow();
    expect(() => parseChromeExtensionVersion("alpha")).toThrow();
  });

  it("stamps dist/manifest.json from VERSION file without touching public/manifest.json", () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "ov-manifest-"));
    try {
      const versionFile = path.join(tmpDir, "VERSION");
      fs.writeFileSync(versionFile, "0.0.1-alpha\n", "utf8");

      const distManifest = path.join(tmpDir, "manifest.json");
      fs.writeFileSync(
        distManifest,
        JSON.stringify({ manifest_version: 3, name: "OpenVault", version: "0.0.0" }, null, 2),
        "utf8",
      );

      const stamped = stampDistManifest(distManifest, versionFile);
      expect(stamped).toBe("0.0.1");

      const parsed = JSON.parse(fs.readFileSync(distManifest, "utf8")) as { version: string };
      expect(parsed.version).toBe("0.0.1");
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });
});
