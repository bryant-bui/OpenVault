export function parseChromeExtensionVersion(rawVersion: string): string;

export function readRepoVersion(versionFilePath?: string): string;

export function stampDistManifest(
  distManifestPath?: string,
  versionFilePath?: string,
): string;
