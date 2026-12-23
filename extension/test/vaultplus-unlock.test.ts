import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

const root = path.resolve(__dirname, "..");
const panel = fs.readFileSync(path.join(root, "src/ui/screens/safe/VaultPlusPanel.tsx"), "utf8");
const app = fs.readFileSync(path.join(root, "src/ui/App.tsx"), "utf8");
const styles = fs.readFileSync(path.join(root, "src/ui/styles.css"), "utf8");
const handler = fs.readFileSync(path.join(root, "src/background/safe-handler.ts"), "utf8");
const serviceWorker = fs.readFileSync(
  path.join(root, "src/background/service-worker.ts"),
  "utf8",
);

describe("vault+ unlock page", () => {
  it("matches the Stitch shell with real auto-lock and no sample secrets", () => {
    expect(app).toContain('data-vaultplus={rightMode === "vault-plus"}');
    expect(styles).toContain('.ov-vault-shell[data-vaultplus="true"]');
    expect(panel).toContain("ov-vpu-stage");
    expect(panel).toContain("Đang khóa");
    expect(panel).toContain("Kho thường");
    expect(panel).toContain("status.autoLockMinutes");
    expect(panel).toContain("Nhập mã PIN (6)");
    expect(panel).not.toContain("AES-256");
    expect(panel).not.toContain('value="8"');
    expect(panel).not.toContain("••••••••••••");
  });

  it("unlocks with PIN or master password via dual wrappers", () => {
    expect(panel).toContain('type: "SAFE_UNLOCK_CREDENTIAL"');
    expect(panel).toContain('credentialType: "pin"');
    expect(panel).toContain('credentialType: "passphrase"');
    expect(panel).toContain("clean.length === SAFE_PIN_LENGTH");
    expect(panel).toContain("SafeCooldownTimer");
    expect(panel).toContain('type: "SAFE_RECOVER"');
    expect(panel).toContain("recoverMasterPw");
    expect(panel).toContain("status.hasPinWrapper");
    expect(panel).toContain("status.hasMasterWrapper");
    expect(panel).toContain("effectiveUnlockMode");
    expect(panel).toContain("Nhập mật khẩu chính");
    expect(panel).toContain("SAFE_ADD_MASTER_WRAPPER");
    expect(handler).toContain('useWrapper');
    expect(panel).not.toContain('setUnlockMode("master")');
    expect(handler).not.toContain("SAFE_UNLOCK_MASTER");
    expect(handler).toContain("unprotectSafeKeyWithPassphrase");
    expect(panel).toContain("status.recoveryRequired");
    expect(panel).toContain("loadError");
  });

  it("keeps the MV3 worker alive during Vault+ work and labels legacy passphrase clearly", () => {
    expect(serviceWorker).toContain("withServiceWorkerKeepAlive");
    expect(serviceWorker).toContain("chrome.runtime.getPlatformInfo()");
    expect(serviceWorker).toContain('message.type.startsWith("SAFE_")');
    expect(panel).toContain("Nhập mật khẩu Vault+ cũ");
    expect(panel).toContain("Mở bằng mật khẩu Vault+ cũ, rồi bật mật khẩu chính cho Android.");
    expect(panel).not.toContain("Két cũ mở bằng mật khẩu Vault+ trước đây");
  });
});
