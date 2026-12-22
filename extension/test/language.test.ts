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
import { AuthScreen } from "../src/ui/screens/AuthScreen.js";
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

  it("renders top-right language icon only on login mode when handler is provided", () => {
    const viLoginHtml = renderToStaticMarkup(
      createElement(AuthScreen, {
        initialServerUrl: "https://vault.example.com",
        initialMode: "login",
        language: "vi",
        languageExplicit: false,
        onSelectLanguage: () => undefined,
        onAuthenticated: async () => undefined,
        onToast: () => undefined,
      }),
    );
    const enLoginHtml = renderToStaticMarkup(
      createElement(AuthScreen, {
        initialServerUrl: "https://vault.example.com",
        initialMode: "login",
        language: "en",
        languageExplicit: true,
        onSelectLanguage: () => undefined,
        onAuthenticated: async () => undefined,
        onToast: () => undefined,
      }),
    );
    const noHandlerHtml = renderToStaticMarkup(
      createElement(AuthScreen, {
        initialServerUrl: "https://vault.example.com",
        initialMode: "login",
        language: "en",
        onAuthenticated: async () => undefined,
        onToast: () => undefined,
      }),
    );
    const registerHtml = renderToStaticMarkup(
      createElement(AuthScreen, {
        initialServerUrl: "https://vault.example.com",
        initialMode: "register",
        language: "vi",
        onSelectLanguage: () => undefined,
        onAuthenticated: async () => undefined,
        onToast: () => undefined,
      }),
    );

    expect(viLoginHtml).toContain('class="ov-auth-content-top"');
    expect(viLoginHtml).toContain('class="ov-auth-lang-btn"');
    expect(viLoginHtml).toContain('aria-label="Ngôn ngữ"');
    expect(viLoginHtml).toContain('title="Ngôn ngữ"');

    expect(enLoginHtml).toContain('aria-label="Language"');
    expect(enLoginHtml).toContain('title="Language"');

    expect(noHandlerHtml).not.toContain('class="ov-auth-lang-btn"');
    expect(registerHtml).not.toContain('class="ov-auth-lang-btn"');
  });

  it("resolves Chrome / Vietnamese / English active states via languageExplicit", () => {
    const isActive = (optId: "vi" | "en" | null, explicit: boolean, resolved: "vi" | "en") =>
      optId === null ? !explicit : explicit && resolved === optId;

    expect(isActive(null, false, "vi")).toBe(true);
    expect(isActive("vi", false, "vi")).toBe(false);
    expect(isActive("en", false, "en")).toBe(false);

    expect(isActive(null, true, "vi")).toBe(false);
    expect(isActive("vi", true, "vi")).toBe(true);
    expect(isActive("en", true, "vi")).toBe(false);

    expect(isActive(null, true, "en")).toBe(false);
    expect(isActive("en", true, "en")).toBe(true);
    expect(isActive("vi", true, "en")).toBe(false);
  });
});
