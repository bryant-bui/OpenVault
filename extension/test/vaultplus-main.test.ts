import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

const root = path.resolve(__dirname, "..");
const panel = fs.readFileSync(path.join(root, "src/ui/screens/safe/VaultPlusPanel.tsx"), "utf8");
const styles = fs.readFileSync(path.join(root, "src/ui/styles.css"), "utf8");

describe("vault+ main page", () => {
  it("matches the Stitch two-column workspace with real storage and folders", () => {
    expect(panel).toContain("ov-vpm-workspace");
    expect(panel).toContain("ov-vpm-left");
    expect(panel).toContain("ov-vpm-right");
    expect(panel).toContain("/ 10 GB");
    expect(panel).toContain("remainingBytes");
    expect(panel).toContain("status.autoLockMinutes");
    expect(panel).toContain("status.hasRecoveryConfig");
    expect(panel).toContain("allFolders.map");
    expect(panel).toContain("Tìm CCCD, hộ chiếu, tệp...");
    expect(styles).toContain(".ov-vpm-left{width:276px");
    expect(panel).not.toContain("2.1 MB");
    expect(panel).not.toContain("/ 20 MB");
    expect(panel).not.toContain("Căn cước công dân");
    expect(panel).not.toContain("AES-256");
  });

  it("keeps real add, edit, move, trash, restore, viewer and lock flows", () => {
    expect(panel).toContain("handleUploadSubmit");
    expect(panel).toContain("SAFE_MAX_FILE_BYTES");
    expect(panel).toContain("openEditModal");
    expect(panel).toContain("handleMoveToFolder");
    expect(panel).toContain("handleRestoreItem");
    expect(panel).toContain("deletePermanently");
    expect(panel).toContain("SafePreviewModal");
    expect(panel).toContain('type: "SAFE_LOCK"');
    expect(panel).toContain("loadError");
    expect(panel).toContain("notesModalItem");
  });
});
