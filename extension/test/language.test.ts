import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";
import { DEFAULT_SETTINGS } from "../src/shared/constants.js";
import {
  detectBrowserLanguage,
  getBrowserLanguage,
  getStrings,
  normalizeAppLanguage,
  resolveAppLanguage,
} from "../src/shared/i18n.js";
import { OnboardingScreen } from "../src/ui/screens/OnboardingScreen.js";

describe("extension language selection", () => {
  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it("normalizes Chrome and navigator locales", () => {
    expect(normalizeAppLanguage("vi-VN")).toBe("vi");
    expect(normalizeAppLanguage("vi")).toBe("vi");
    expect(normalizeAppLanguage("en-US")).toBe("en");
    expect(normalizeAppLanguage("fr-FR")).toBeNull();
    expect(detectBrowserLanguage("fr-FR", "vi-VN")).toBe("vi");
    expect(detectBrowserLanguage("fr-FR")).toBe("en");
  });

  it("prefers chrome.i18n.getUILanguage over navigator.language", () => {
    vi.stubGlobal("chrome", { i18n: { getUILanguage: () => "vi" } });
    vi.stubGlobal("navigator", { language: "en-US", languages: ["en-US"] });
    expect(getBrowserLanguage()).toBe("vi");

    vi.stubGlobal("chrome", { i18n: { getUILanguage: () => "en-US" } });
    vi.stubGlobal("navigator", { language: "vi-VN", languages: ["vi-VN"] });
    expect(getBrowserLanguage()).toBe("en");
  });

  it("follows Chrome by default and preserves an explicit choice", () => {
    expect(DEFAULT_SETTINGS.language).toBeNull();
    expect(DEFAULT_SETTINGS.languageExplicit).toBe(false);
    expect(resolveAppLanguage(null, false, "vi")).toBe("vi");
    expect(resolveAppLanguage(null, false, "en")).toBe("en");
    // Older builds persisted English by default with unrelated settings.
    expect(resolveAppLanguage("en", false, "vi")).toBe("vi");
    expect(resolveAppLanguage("en", true, "vi")).toBe("en");
    expect(resolveAppLanguage("vi", true, "en")).toBe("vi");
  });

  it("renders onboarding in Vietnamese and English", () => {
    const viHtml = renderToStaticMarkup(
      createElement(OnboardingScreen, {
        language: "vi",
        onLogin: () => undefined,
        onRegister: () => undefined,
      }),
    );
    const enHtml = renderToStaticMarkup(
      createElement(OnboardingScreen, {
        language: "en",
        onLogin: () => undefined,
        onRegister: () => undefined,
      }),
    );

    expect(viHtml).toContain("Bảo mật mọi tài khoản ngay trên trình duyệt");
    expect(viHtml).toContain("Bỏ qua");
    expect(enHtml).toContain("Protect every account in your browser");
    expect(enHtml).toContain("Skip");
    expect(getStrings("vi").isVi).toBe(true);
    expect(getStrings("en").isVi).toBe(false);
  });
});
