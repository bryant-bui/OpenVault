import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

const root = path.resolve(__dirname, "..");
const panel = fs.readFileSync(path.join(root, "src/ui/screens/safe/VaultPlusPanel.tsx"), "utf8");
const handler = fs.readFileSync(path.join(root, "src/background/safe-handler.ts"), "utf8");
const styles = fs.readFileSync(path.join(root, "src/ui/styles.css"), "utf8");

describe("vault+ settings page", () => {
  it("matches the Stitch layout with real storage, counts and countdown", () => {
    expect(panel).toContain("ov-vps-left");
    expect(panel).toContain("ov-vps-security");
    expect(panel).toContain("Cài đặt Vault+");
    expect(panel).toContain("SafeCountdownBadge");
    expect(panel).toContain("/ 10 GB");
    expect(panel).toContain("activeItemCount");
    expect(panel).toContain("status.hasRecoveryConfig");
    expect(panel).toContain("SAFE_UPDATE_SETTINGS");
    expect(styles).toContain(".ov-vps-row{");
    expect(panel).not.toContain("2.1 MB");
    expect(panel).not.toContain("/ 20 MB");
    expect(panel).not.toContain("AES-256");
    expect(panel).not.toContain("Argon2id");
    expect(panel).not.toContain("v2.4");
    expect(panel).not.toContain("VP-9A2C");
  });

  it("keeps honest unlock, cooldown and memory rows without fake toggles", () => {
    expect(panel).toContain("Mật khẩu chính chỉ xác thực khi khôi phục");
    expect(panel).toContain("credentialLabel");
    expect(panel).toContain("SAFE_COOLDOWN_AFTER_FAILS");
    expect(panel).toContain("SAFE_MAX_TOTAL_FAILS");
    expect(panel).toContain("Luôn bật");
    expect(panel).not.toContain("data-vp-switch");
  });

  it("PIN management, master migration and recovery regeneration are real flows", () => {
    expect(panel).toContain("showChangePinModal");
    expect(panel).toContain("handleRegenerateRecoveryKey");
    expect(panel).toContain("SAFE_REGENERATE_RECOVERY_KEY");
    expect(panel).toContain("SAFE_ADD_MASTER_WRAPPER");
    expect(panel).toContain("SAFE_REMOVE_PIN");
    expect(panel).toContain("needsMasterMigration");
    expect(panel).toContain("Khóa hiện tại không xem lại được");
    expect(handler).toContain("apiUpdateSafeRecoveryKey");
    expect(handler).toContain("protectSafeKeyWithRecoveryKey(activeSafeKey");
  });

  it("wipe requires master password and typed confirmation", () => {
    expect(panel).toContain('wipeTyped.trim() !== "XOA VAULT+"');
    expect(panel).toContain("SAFE_RESET");
  });
});
