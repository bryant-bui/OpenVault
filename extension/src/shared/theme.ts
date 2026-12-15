export type ColorSchemePreference = "system" | "light" | "dark";

export type AccentPresetId =
  | "royal_blue"
  | "indigo"
  | "emerald"
  | "amber"
  | "coral"
  | "graphite";

export interface AccentPresetOption {
  id: AccentPresetId;
  labelVi: string;
  labelEn: string;
  swatchHex: string;
}

export const ACCENT_PRESETS: readonly AccentPresetOption[] = [
  { id: "royal_blue", labelVi: "Blue Royal", labelEn: "Royal Blue", swatchHex: "#2454E8" },
  { id: "indigo", labelVi: "Indigo", labelEn: "Indigo", swatchHex: "#5B4BE7" },
  { id: "emerald", labelVi: "Ngọc lục bảo", labelEn: "Emerald", swatchHex: "#0D9488" },
  { id: "amber", labelVi: "Hổ phách", labelEn: "Amber", swatchHex: "#D97706" },
  { id: "coral", labelVi: "Hồng san hô", labelEn: "Coral Rose", swatchHex: "#E11D48" },
  { id: "graphite", labelVi: "Graphite", labelEn: "Graphite", swatchHex: "#334155" },
] as const;

const STORAGE_KEY = "openvault-color-scheme";
const ACCENT_STORAGE_KEY = "openvault-accent-preset";

export function readColorSchemePreference(): ColorSchemePreference {
  try {
    const val = localStorage.getItem(STORAGE_KEY);
    if (val === "dark" || val === "system") return val;
  } catch {
    // Storage unavailable
  }
  return "light";
}

export function getResolvedSystemScheme(): "light" | "dark" {
  return window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
}

export function applyColorScheme(pref: ColorSchemePreference): void {
  const meta = document.querySelector<HTMLMetaElement>('meta[name="color-scheme"]');
  const content = pref === "system" ? "light dark" : pref;
  if (meta) {
    meta.content = content;
  }
  try {
    localStorage.setItem(STORAGE_KEY, pref);
  } catch {
    // Still apply theme even when storage is blocked
  }
}

export function readAccentPreset(): AccentPresetId {
  try {
    const val = localStorage.getItem(ACCENT_STORAGE_KEY);
    if (ACCENT_PRESETS.some((p) => p.id === val)) {
      return val as AccentPresetId;
    }
  } catch {
    // Ignore storage error
  }
  return "royal_blue";
}

export function applyAccentPreset(preset: AccentPresetId): void {
  document.documentElement.dataset.accent = preset;
  try {
    localStorage.setItem(ACCENT_STORAGE_KEY, preset);
  } catch {
    // Ignore storage error
  }
}

export function subscribeColorSchemeSync(onChange: (pref: ColorSchemePreference) => void): () => void {
  const handler = (event: StorageEvent) => {
    if (event.key === STORAGE_KEY || event.key === null) {
      const next = readColorSchemePreference();
      const meta = document.querySelector<HTMLMetaElement>('meta[name="color-scheme"]');
      if (meta) {
        meta.content = next === "system" ? "light dark" : next;
      }
      onChange(next);
    }
  };
  window.addEventListener("storage", handler);
  return () => window.removeEventListener("storage", handler);
}
