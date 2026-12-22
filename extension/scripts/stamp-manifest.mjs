import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

const MAX_SEGMENT = 65535;
const DEFAULT_VERSION_FILE = path.resolve(import.meta.dirname, "../../VERSION");
const DEFAULT_DIST_MANIFEST = path.resolve(import.meta.dirname, "../dist/manifest.json");

/**
 * Parses a version string (e.g. "0.0.1", "0.0.1-alpha", "1.0.0") into a valid
 * Chrome MV3 extension version (1–4 dot-separated integers in 0..65535 with no
 * leading zeros and at least one non-zero segment).
 */
export function parseChromeExtensionVersion(rawVersion) {
  const trimmed = String(rawVersion ?? "").trim();
  if (!trimmed) {
    throw new Error("VERSION file is empty");
  }

  const numericOnly = trimmed.split(/[-+]/, 1)[0];
  const parts = numericOnly.split(".");
  if (parts.length < 1 || parts.length > 4) {
    throw new Error(`Chrome extension version must have 1 to 4 segments, got "${trimmed}"`);
  }

  let hasNonZero = false;
  for (const part of parts) {
    if (!/^(0|[1-9]\d*)$/.test(part) || Number(part) > MAX_SEGMENT) {
      throw new Error(`Invalid Chrome extension version segment "${part}" in "${trimmed}"`);
    }
    if (Number(part) > 0) {
      hasNonZero = true;
    }
  }

  if (!hasNonZero) {
    throw new Error(`Chrome extension version must have at least one non-zero segment, got "${trimmed}"`);
  }

  return numericOnly;
}

export function readRepoVersion(versionFilePath = DEFAULT_VERSION_FILE) {
  const override = process.env.OPENVAULT_EXTENSION_VERSION?.trim();
  if (override) return parseChromeExtensionVersion(override.replace(/^v/i, ""));
  const raw = fs.readFileSync(versionFilePath, "utf8");
  return parseChromeExtensionVersion(raw);
}

export function stampDistManifest(
  distManifestPath = DEFAULT_DIST_MANIFEST,
  versionFilePath = DEFAULT_VERSION_FILE,
) {
  const version = readRepoVersion(versionFilePath);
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
