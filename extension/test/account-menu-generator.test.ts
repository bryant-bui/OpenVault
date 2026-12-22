import fs from "node:fs";
import path from "node:path";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { GeneratorScreen } from "../src/ui/screens/GeneratorScreen.js";

const root = path.resolve(__dirname, "..");
const appSource = fs.readFileSync(path.join(root, "src/ui/App.tsx"), "utf8");
const generatorSource = fs.readFileSync(
  path.join(root, "src/ui/screens/GeneratorScreen.tsx"),
  "utf8",
);
const styles = fs.readFileSync(path.join(root, "src/ui/styles.css"), "utf8");

describe("account menu and generator drawer", () => {
  it("uses the 276px left shell, real account menu, and 464px drawer", () => {
    expect(appSource).toContain('className="ov-vault-leftcol"');
    expect(appSource).toContain('className="ov-account-menu"');
    expect(appSource).toContain("accountInitials");
    expect(appSource).toContain("weakOrReusedIds.size > 0");
    expect(appSource).toContain('e.key === "Escape" && accountMenuOpen');
    expect(styles).toContain(".ov-vault-leftcol{position:relative;width:276px");
    expect(styles).toContain(".ov-account-menu{position:absolute");
    expect(styles).toContain("width:276px");
    expect(styles).toContain(".ov-gen-drawer{width:464px");
  });

  it("generates every mode with CSPRNG only", () => {
    expect(generatorSource).toContain("crypto.getRandomValues");
    expect(generatorSource).not.toContain("Math.random(");
    for (const mode of ["random", "passphrase", "pronounceable", "pin"]) {
      expect(generatorSource).toContain(`"${mode}"`);
    }
    expect(generatorSource).toContain("generatePassphraseWithEntropy");
    expect(generatorSource).toContain("avoidAmbiguous");
    expect(generatorSource).toContain("startLetter");
    expect(generatorSource).toContain("noRepeat");
  });

  it("renders the Vietnamese generator controls", () => {
    const html = renderToStaticMarkup(
      createElement(GeneratorScreen, {
        language: "vi",
        onCopyText: async () => undefined,
        onClose: () => undefined,
      }),
    );
    expect(html).toContain("Tạo mật khẩu");
    expect(html).toContain("Ngẫu nhiên");
    expect(html).toContain("Cụm từ");
    expect(html).toContain("Dễ đọc");
    expect(html).toContain("Mã PIN");
    expect(html).toContain("Sao chép &amp; dùng mật khẩu");
  });
});
