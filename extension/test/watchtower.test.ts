import fs from "node:fs";
import path from "node:path";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { CipherType, type CipherPayload } from "@openvault/crypto-core";
import { WatchtowerPanel } from "../src/ui/screens/WatchtowerPanel.js";

const root = path.resolve(__dirname, "..");
const panel = fs.readFileSync(path.join(root, "src/ui/screens/WatchtowerPanel.tsx"), "utf8");
const sw = fs.readFileSync(path.join(root, "src/background/service-worker.ts"), "utf8");
const styles = fs.readFileSync(path.join(root, "src/ui/styles.css"), "utf8");

const ciphers: CipherPayload[] = [
  {
    id: "a", type: CipherType.Login, name: "Alpha",
    login: { username: "alpha@example.com", password: "weak", uris: [{ uri: "https://alpha.example.com" }] },
  },
  {
    id: "b", type: CipherType.Login, name: "Beta",
    login: {
      username: "beta@example.com", password: "weak",
      totp: "JBSWY3DPEHPK3PXP", uris: [{ uri: "https://beta.example.com" }],
    },
  },
];

describe("watchtower page", () => {
  it("renders real local findings, filters and dock without sample data", () => {
    const html = renderToStaticMarkup(createElement(WatchtowerPanel, {
      ciphers, language: "vi", onClose: () => undefined,
    }));
    expect(html).toContain("Watchtower");
    expect(html).toContain("Alpha");
    expect(html).toContain("Quét lại");
    expect(html).toContain("Radar bảo mật");
    expect(html).toContain("Thao tác nhanh");
    expect(html).toContain("HIBP: chưa quét");
    expect(html).not.toContain("Shopee");
    expect(html).not.toContain(">850<");
  });

  it("keeps HIBP k-anonymity and manual-only remote scan", () => {
    expect(panel).toContain('crypto.subtle.digest("SHA-1"');
    expect(panel).toContain("hash.slice(0, 5)");
    expect(panel).toContain("ov_watchtower_monthly_history_v1");
    expect(sw).toContain('case "WATCHTOWER_SCAN"');
    expect(sw).toContain("/^[0-9A-F]{5}$/");
    expect(styles).toContain(".ov-wt-leftcol{width:272px");
    expect(styles).toContain('@media(max-width:700px)');
  });
});
