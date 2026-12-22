import type { CipherField, CipherPayload } from "@openvault/crypto-core";

/**
 * Hidden Bitwarden custom field name shared across Android & Chrome Extension
 * for Zero-Knowledge E2EE custom item icons (96x96 WebP, ~3-8 KB raw base64).
 */
export const OV_CUSTOM_ICON_FIELD = "_ov_icon";

/**
 * Reserved hidden SecureNote cipher synced E2EE across Chrome Extension & Android
 * so the user's Account Profile Avatar stays identical across devices with zero DB schema changes.
 */
export const PROFILE_SYNC_CIPHER_NAME = "__openvault_profile__";
export const ACCOUNT_AVATAR_FIELD_NAME = "_ov_account_avatar";

export function isInternalProfileCipher(cipher: Pick<CipherPayload, "name" | "fields">): boolean {
  if (cipher.name === PROFILE_SYNC_CIPHER_NAME) return true;
  return Boolean(cipher.fields?.some((f) => f.name === ACCOUNT_AVATAR_FIELD_NAME));
}

export function getSyncedAvatarFromCiphers(ciphers: CipherPayload[]): string | null {
  const profile = ciphers.find((c) => !c.deletedDate && isInternalProfileCipher(c));
  const raw = profile?.fields?.find((f) => f.name === ACCOUNT_AVATAR_FIELD_NAME)?.value?.trim();
  return raw ? raw : null;
}

/**
 * L-EX-1: hard allowlist for image data: URLs. SVG (can carry script when
 * navigated to / rendered outside an <img>) and HTML data: URLs are refused.
 * Only raster images that <img> can render safely are accepted.
 */
const ALLOWED_IMAGE_DATA_URL = /^data:image\/(png|jpeg|webp|gif);base64,/i;

export function isAllowedImageDataUrl(value: string | null | undefined): boolean {
  if (!value) return false;
  return ALLOWED_IMAGE_DATA_URL.test(value.trim());
}

/**
 * Exact raster formats that may be decoded for an inline Vault+ preview.
 * SVG/HTML and every other MIME type are refused, even if a file name or
 * browser-supplied type claims to be an image.
 */
export const SAFE_RASTER_IMAGE_MIMES = new Set([
  "image/png",
  "image/jpeg",
  "image/webp",
  "image/gif",
]);

export function isSafeRasterImageMimeType(value: string | null | undefined): boolean {
  return SAFE_RASTER_IMAGE_MIMES.has((value ?? "").trim().toLowerCase());
}

/**
 * Build a preview from decoded pixels, never from the original file bytes.
 * Re-encoding through canvas strips active content/metadata and ensures the
 * object URL handed to <img> always points at a newly-created JPEG blob.
 * The original file is unchanged and remains the bytes encrypted on save.
 */
export async function createSafeRasterPreviewUrl(
  file: File,
  maxDimension = 1200,
): Promise<string | null> {
  if (!isSafeRasterImageMimeType(file.type)) return null;
  let bitmap: ImageBitmap | null = null;
  try {
    bitmap = await createImageBitmap(file);
    const scale = Math.min(1, maxDimension / Math.max(bitmap.width, bitmap.height, 1));
    const canvas = document.createElement("canvas");
    canvas.width = Math.max(1, Math.round(bitmap.width * scale));
    canvas.height = Math.max(1, Math.round(bitmap.height * scale));
    const ctx = canvas.getContext("2d");
    if (!ctx) return null;
    ctx.fillStyle = "#ffffff";
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    const blob = await new Promise<Blob | null>((resolve) =>
      canvas.toBlob(resolve, "image/jpeg", 0.86),
    );
    return blob ? URL.createObjectURL(blob) : null;
  } catch {
    return null;
  } finally {
    bitmap?.close();
  }
}

export function getCustomIconDataUrl(fields?: CipherField[] | null): string | null {
  if (!fields || fields.length === 0) return null;
  const match = fields.find((f) => f.name === OV_CUSTOM_ICON_FIELD && f.value?.trim());
  if (!match?.value) return null;
  const raw = match.value.trim();
  if (raw.startsWith("data:")) {
    // Stored data: URL — only allow raster image types (L-EX-1).
    return isAllowedImageDataUrl(raw) ? raw : null;
  }
  return `data:image/webp;base64,${raw}`;
}

export function getRawCustomIconBase64(fields?: CipherField[] | null): string | null {
  if (!fields || fields.length === 0) return null;
  const match = fields.find((f) => f.name === OV_CUSTOM_ICON_FIELD && f.value?.trim());
  if (!match?.value) return null;
  const raw = match.value.trim();
  const idx = raw.indexOf("base64,");
  return idx >= 0 ? raw.slice(idx + 7) : raw;
}

export function getVisibleCustomFields(fields?: CipherField[] | null): CipherField[] {
  if (!fields || fields.length === 0) return [];
  return fields.filter(
    (f) =>
      f.name !== OV_CUSTOM_ICON_FIELD &&
      f.name !== ACCOUNT_AVATAR_FIELD_NAME &&
      f.name !== "_ov_allow_subdomain" &&
      f.name !== "_ov_kind" &&
      f.name !== "_ov_card_theme" &&
      f.name !== "_ov_card_brand_color",
  );
}

export function normalizeAvatarDataUrl(base64?: string | null): string | null {
  if (!base64 || !base64.trim()) return null;
  const raw = base64.trim();
  if (raw.startsWith("data:")) {
    // Stored data: URL — only allow raster image types (L-EX-1).
    return isAllowedImageDataUrl(raw) ? raw : null;
  }
  return `data:image/webp;base64,${raw}`;
}

/**
 * Center-crops and compresses any picked image file to a crisp square WebP (raw base64)
 * that fits safely inside Cloudflare D1 (under 32 KB) and syncs seamlessly with OpenVault Android.
 */
export async function compressImageFileToBase64(
  file: File,
  targetPx = 96,
  quality = 0.82,
): Promise<string> {
  const dataUrl = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => reject(new Error("Could not read selected image"));
    reader.readAsDataURL(file);
  });

  const img = await new Promise<HTMLImageElement>((resolve, reject) => {
    const el = new Image();
    el.onload = () => resolve(el);
    el.onerror = () => reject(new Error("Invalid image format"));
    el.src = dataUrl;
  });

  const side = Math.min(img.naturalWidth || img.width, img.naturalHeight || img.height);
  const sx = Math.max(0, Math.floor(((img.naturalWidth || img.width) - side) / 2));
  const sy = Math.max(0, Math.floor(((img.naturalHeight || img.height) - side) / 2));

  const canvas = document.createElement("canvas");
  canvas.width = targetPx;
  canvas.height = targetPx;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("Canvas context unavailable");

  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = "high";
  ctx.drawImage(img, sx, sy, side, side, 0, 0, targetPx, targetPx);

  let rawBase64 = "";
  for (const q of [quality, Math.min(quality, 0.7), 0.56, 0.42]) {
    let out = canvas.toDataURL("image/webp", q);
    if (!out.startsWith("data:image/webp")) {
      out = canvas.toDataURL("image/jpeg", q);
    }
    const idx = out.indexOf("base64,");
    rawBase64 = idx >= 0 ? out.slice(idx + 7) : out;
    if (rawBase64.length <= 36_000) break;
  }
  if (rawBase64.length > 36_000) {
    throw new Error("Image is too large after compression");
  }
  return rawBase64;
}
