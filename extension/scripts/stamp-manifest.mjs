import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

const MAX_SEGMENT = 65535;
const DEFAULT_BASE_VERSION = "1.0";

/**
 * Computes a valid Chrome MV3 extension version (1–4 dot-separated integers
 * in 0..65535 with no leading zeros) from BASE_VERSION and a build number.
 */
export function computeExtensionVersion(
  baseVersion = DEFAULT_BASE_VERSION,
  buildNumber = Math.floor(Date.now() / 60_000),
) {
  const normalizedBase = String(baseVersion).trim();
  const baseParts = normalizedBase.split(".");
  if (baseParts.length < 1 || baseParts.length > 2) {
    throw new Error(`BASE_VERSION must have 1 or 2 segments, got "${baseVersion}"`);
  }
  for (const part of baseParts) {
    if (!/^(0|[1-9]\d*)$/.test(part) || Number(part) > MAX_SEGMENT) {
      throw new Error(`Invalid BASE_VERSION segment "${part}"`);
    }
  }

  if (!Number.isInteger(buildNumber) || buildNumber < 0) {
    throw new Error(`buildNumber must be a non-negative integer, got ${buildNumber}`);
  }

  if (buildNumber <= MAX_SEGMENT) {
    return `${normalizedBase}.${buildNumber}`;
  }

  const high = Math.floor(buildNumber / 65536);
  const low = buildNumber % 65536;
  if (high > MAX_SEGMENT) {
    throw new Error(`buildNumber ${buildNumber} exceeds 32-bit unsigned range`);
  }
  return `${normalizedBase}.${high}.${low}`;
}

export function stampDistManifest(
  distManifestPath = path.resolve(import.meta.dirname, "../dist/manifest.json"),
  baseVersion = process.env.BASE_VERSION || DEFAULT_BASE_VERSION,
  rawBuildNumber = process.env.BUILD_NUMBER,
) {
  const buildNumber =
    rawBuildNumber !== undefined && rawBuildNumber.trim() !== ""
      ? Number(rawBuildNumber.trim())
      : Math.floor(Date.now() / 60_000);
  const version = computeExtensionVersion(baseVersion, buildNumber);

  const manifest = JSON.parse(fs.readFileSync(distManifestPath, "utf8"));
  manifest.version = version;
  fs.writeFileSync(distManifestPath, `${JSON.stringify(manifest, null, 2)}\n`, "utf8");
  return version;
}

const isDirectRun =
  process.argv[1] !== undefined &&
  import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href;

if (isDirectRun) {
  const version = stampDistManifest();
  console.log(`Stamped dist/manifest.json version -> ${version}`);
}
