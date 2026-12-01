import { describe, expect, it } from "vitest";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { computeExtensionVersion, stampDistManifest } from "../scripts/stamp-manifest.mjs";

const CHROME_VERSION_RE = /^(?:0|[1-9]\d*)(?:\.(?:0|[1-9]\d*)){0,3}$/;

describe("extension manifest dynamic versioning", () => {
  it("formats small build numbers into 3-segment MV3 versions", () => {
    expect(computeExtensionVersion("1.0", 0)).toBe("1.0.0");
    expect(computeExtensionVersion("1.0", 65535)).toBe("1.0.65535");
  });

  it("splits epoch-minute build numbers into valid 4-segment MV3 versions <= 65535 per part", () => {
    const buildNumber = 29_936_400;
    const version = computeExtensionVersion("1.0", buildNumber);
    expect(version).toMatch(CHROME_VERSION_RE);
    const parts = version.split(".").map(Number);
    expect(parts).toHaveLength(4);
    for (const part of parts) {
      expect(part).toBeGreaterThanOrEqual(0);
      expect(part).toBeLessThanOrEqual(65535);
    }
    expect(version).toBe("1.0.456.51984");
  });

  it("stamps dist/manifest.json without touching public/manifest.json", () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "ov-manifest-"));
    try {
      const distManifest = path.join(tmpDir, "manifest.json");
      fs.writeFileSync(
        distManifest,
        JSON.stringify({ manifest_version: 3, name: "OpenVault", version: "0.6.0" }, null, 2),
        "utf8",
      );

      const stamped = stampDistManifest(distManifest, "1.0", "29936400");
      expect(stamped).toBe("1.0.456.51984");

      const parsed = JSON.parse(fs.readFileSync(distManifest, "utf8")) as { version: string };
      expect(parsed.version).toBe("1.0.456.51984");
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  });
});
