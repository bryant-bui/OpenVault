import fs from "node:fs";
import path from "node:path";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { DEFAULT_SETTINGS } from "../src/shared/constants.js";
import { SettingsScreen } from "../src/ui/screens/SettingsScreen.js";

const root = path.resolve(__dirname, "..");
const screen = fs.readFileSync(path.join(root, "src/ui/screens/SettingsScreen.tsx"), "utf8");
const sw = fs.readFileSync(path.join(root, "src/background/service-worker.ts"), "utf8");
const styles = fs.readFileSync(path.join(root, "src/ui/styles.css"), "utf8");

describe("settings page", () => {
  it("renders the Stitch groups with real values and no sample data", () => {
    const html = renderToStaticMarkup(
      createElement(SettingsScreen, {
        email: "demo@example.com",
        accountName: "Demo User",
        serverUrl: "https://api.example.com",
        itemCount: 42,
        lastSyncAt: "2026-12-22T15:00:00.000Z",
        settings: { ...DEFAULT_SETTINGS, language: "vi", languageExplicit: true },
        pinEnabled: true,
        pinRequireMasterOnRestart: true,
        pinMaxAttempts: 5,
        onUpdateSettings: async () => undefined,
        onAvatarUpdated: () => undefined,
        onPinUpdated: async () => undefined,
        onImported: async () => undefined,
        onSyncNow: async () => undefined,
        onLock: async () => undefined,
        onLogout: async () => undefined,
        onClose: () => undefined,
        onToast: () => undefined,
      }),
    );
    expect(html).toContain("Demo User");
    expect(html).toContain("Tài khoản &amp; Bảo mật");
    expect(html).toContain("Dữ liệu &amp; Hệ thống");
    expect(html).toContain("Chung &amp; Giao diện");
    expect(html).toContain("Xóa bộ nhớ đệm");
    expect(html).toContain("v0.0.4");
    expect(html).not.toContain("Alex");
    expect(html).not.toContain("Pro ·");
    expect(html).not.toContain("2.4.0");
    expect(html).not.toContain("Argon2id");
  });

  it("wires devices, backup deletion and cache clearing in the background", () => {
    expect(sw).toContain('case "LIST_DEVICES"');
    expect(sw).toContain('case "REVOKE_DEVICE"');
    expect(sw).toContain('case "DELETE_R2_BACKUP"');
    expect(sw).toContain('case "CLEAR_CACHE"');
    expect(sw).toContain("chrome.storage.local.remove(LOCAL_KEYS.VAULT_CACHE)");
    expect(screen).toContain("Sắp có");
    expect(styles).toContain('.ov-vault-shell[data-settings="true"]');
    expect(styles).toContain("@media(max-width:700px)");
  });
});
