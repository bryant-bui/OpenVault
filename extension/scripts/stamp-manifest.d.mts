export function computeExtensionVersion(
  baseVersion?: string,
  buildNumber?: number,
): string;

export function stampDistManifest(
  distManifestPath?: string,
  baseVersion?: string,
  rawBuildNumber?: string,
): string;
