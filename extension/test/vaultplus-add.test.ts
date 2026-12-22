import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { describe, expect, it } from "vitest";
import { fileURLToPath } from "node:url";
import { isSafeRasterImageMimeType } from "../src/shared/media.js";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const panel = readFileSync(join(root, "src/ui/screens/safe/VaultPlusPanel.tsx"), "utf8");
const preview = readFileSync(join(root, "src/ui/screens/safe/SafePreviewModal.tsx"), "utf8");
const styles = readFileSync(join(root, "src/ui/styles.css"), "utf8");

describe("vault+ add document page", () => {
it("add page header, modes and 244px rail", () => {
  for (const text of [
    "Thêm vào Vault+",
    "Chỉ trong bộ nhớ",
    "Hủy",
    "Mã hóa & Lưu",
    '"pdf"',
    '"image"',
    '"note"',
    '"folder"',
    "ov-vpa-grid",
  ]) {
    assert.ok(panel.includes(text), `panel missing ${text}`);
  }
  assert.match(styles, /\.ov-vpa-grid\{[^}]*grid-template-columns:244px/);
  assert.match(styles, /\.ov-vpa-left\{width:244px/);
  assert.match(styles, /@media\(max-width:700px\)/);
  assert.ok(!panel.includes("pendingFile"), "old pendingFile form must be gone");
});

it("real quota, per-file limit and category pills", () => {
  assert.ok(panel.includes("status.maxFileBytes || SAFE_MAX_FILE_BYTES"));
  assert.ok(panel.includes("status.usedBytes + pendingBytes > SAFE_QUOTA_BYTES"));
  assert.ok(panel.includes("addProjectedBytes"));
  assert.ok(panel.includes("/ 10 GB"));
  assert.ok(panel.includes("DOC_CATEGORIES.map"));
  assert.ok(panel.includes("allFolders.map"));
  assert.ok(panel.includes("showUploadInlineFolder"));
});

it("dropzone, picker, toggle and camera only in image mode", () => {
  assert.ok(panel.includes("Array.from(e.dataTransfer?.files ?? [])"));
  assert.ok(panel.includes("acceptAddFiles(files)"));
  assert.ok(panel.includes("multiple={addMulti}"));
  assert.ok(panel.includes("setAddMultiMode(true)"));
  assert.match(panel, /addMode === "image" \? \(\s*<button[\s\S]*?cameraInputRef/);
  assert.ok(panel.includes('capture="environment"'));
  assert.ok(panel.includes("createSafeRasterPreviewUrl(entry.file)"));
  assert.ok(panel.includes("ov-vpa-pdf-mark"));
  assert.ok(panel.includes("removeAddFile(entry.id)"));
});

it("note and folder modes are real", () => {
  assert.ok(panel.includes('mimeType: "text/plain"'));
  assert.ok(panel.includes("new TextEncoder().encode(noteText)"));
  assert.ok(panel.includes('type: "SAFE_CREATE_FOLDER", name: clean'));
  assert.ok(panel.includes('type: "SAFE_CREATE_FOLDER", name: wanted'));
  assert.ok(panel.includes("uploadNotes.trim() || null"));
  assert.ok(panel.includes("uploadExpires.trim() || null"));
  assert.match(panel, /favorite: uploadFavourite/);
});

it("upload loop encrypts, rolls back and keeps failed queue", () => {
  assert.ok(panel.includes("encryptSafeFileBinary(rawBytes, fileKey, prep.itemId, \"blob\")"));
  assert.ok(panel.includes('type: "SAFE_PREPARE_UPLOAD"'));
  assert.ok(panel.includes('type: "SAFE_UPLOAD_BLOB"'));
  assert.match(panel, /type: "SAFE_DELETE_ITEM",\s*id: prep\.itemId,\s*permanent: true/);
  assert.ok(panel.includes("succeededKeys"));
  assert.ok(panel.includes("failures.push"));
  assert.ok(panel.includes("clearAddDraft"));
  assert.ok(panel.includes("URL.revokeObjectURL(entry.previewUrl)"));
});

it("no sample or false security claims in the add page", () => {
  for (const banned of ["AES", "Argon2", "20 MB", "10 MB", "RAM-Only", "hop-dong", "cccd-mat-truoc"]) {
    assert.ok(!panel.includes(banned), `panel must not claim ${banned}`);
  }
});

it("preview renders exact text/plain as escaped pre, refuses SVG/HTML", () => {
  assert.ok(preview.includes('mimeType === "text/plain"'));
  assert.ok(preview.includes('<pre className="ov-vp-note-pre">{textContent}</pre>'));
  assert.ok(!preview.includes("dangerouslySetInnerHTML"));
  assert.ok(!preview.includes('"image/svg+xml"') || preview.includes("refused"));
  assert.ok(!preview.includes('mimeType === "text/html"'));
  assert.match(styles, /\.ov-vp-note-pre\{/);
});

it("add preview re-encodes allowlisted raster images instead of rendering file bytes", () => {
  const media = readFileSync(join(root, "src/shared/media.ts"), "utf8");
  for (const mime of ["image/png", "image/jpeg", "image/webp", "image/gif"]) {
    assert.equal(isSafeRasterImageMimeType(mime), true, mime);
  }
  for (const mime of ["image/svg+xml", "text/html", "image/avif", "application/pdf", ""]) {
    assert.equal(isSafeRasterImageMimeType(mime), false, mime);
  }
  assert.ok(media.includes("createImageBitmap(file)"));
  assert.ok(media.includes('canvas.toBlob(resolve, "image/jpeg", 0.86)'));
  assert.ok(media.includes("URL.createObjectURL(blob)"));
  assert.ok(!panel.includes("URL.createObjectURL(file)"));
  assert.ok(!panel.includes("previewUrl: file.type.startsWith"));
  assert.ok(panel.includes("generation !== addDraftGenerationRef.current"));
});


it("add header sits on the nav row, labels scroll on one row, drop copy one line", () => {
  assert.ok(panel.includes('form="ov-vpa-form"'), "save button submits from header row");
  assert.ok(panel.includes('id="ov-vpa-form"'));
  assert.ok(!panel.includes('ov-vpa-head"'), "no second full-width add header row");
  assert.match(styles, /\.ov-vpa-pills\{[^}]*flex-wrap:nowrap/);
  assert.match(styles, /\.ov-vpa-pills-row\{[^}]*flex-wrap:nowrap;overflow-x:auto/);
  assert.match(styles, /\.ov-vpa-drop-copy strong\{[^}]*white-space:nowrap/);
  assert.match(styles, /\.ov-vpa-drop-copy small\{[^}]*white-space:nowrap/);
  const pills = panel.slice(panel.indexOf("ov-vpa-pills-row"), panel.indexOf("ov-vpa-error"));
  assert.ok(pills.includes("ov-vpa-fav"), "favourite pill inside scrollable row");
});

});
