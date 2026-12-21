export type ColorSchemePreference = "system" | "light" | "dark";
export type AccentPresetId = "royal_blue" | "indigo" | "emerald" | "amber" | "coral" | "graphite";
export interface AccentPresetOption { id: AccentPresetId; labelVi: string; labelEn: string; swatchHex: string; }
export const ACCENT_PRESETS: readonly AccentPresetOption[] = [
  { id: "royal_blue", labelVi: "Xanh hoàng gia", labelEn: "Royal Blue", swatchHex: "#2454E8" },
  { id: "indigo", labelVi: "Chàm", labelEn: "Indigo", swatchHex: "#5B4BE7" },
  { id: "emerald", labelVi: "Ngọc lục bảo", labelEn: "Emerald", swatchHex: "#0D9488" },
  { id: "amber", labelVi: "Hổ phách", labelEn: "Amber", swatchHex: "#D97706" },
  { id: "coral", labelVi: "Hồng san hô", labelEn: "Coral Rose", swatchHex: "#E11D48" },
  { id: "graphite", labelVi: "Than chì", labelEn: "Graphite", swatchHex: "#334155" },
] as const;
const STORAGE_KEY = "openvault-color-scheme";
const ACCENT_STORAGE_KEY = "openvault-accent-preset";
export function readColorSchemePreference(): ColorSchemePreference {
  try { const v=localStorage.getItem(STORAGE_KEY); if(v==="dark"||v==="light"||v==="system") return v; } catch {}
  return "system";
}
export function getResolvedSystemScheme(): "light"|"dark" { return window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light"; }
export function resolveColorScheme(pref: ColorSchemePreference): "light"|"dark" { return pref==="system" ? getResolvedSystemScheme() : pref; }
export function applyColorScheme(pref: ColorSchemePreference): void {
  const resolved=resolveColorScheme(pref);
  document.documentElement.dataset.theme=resolved;
  document.documentElement.dataset.colorScheme=pref;
  const meta=document.querySelector<HTMLMetaElement>('meta[name="color-scheme"]');
  if(meta) meta.content=pref==="system" ? "light dark" : pref;
  try{localStorage.setItem(STORAGE_KEY,pref);}catch{}
}
export function readAccentPreset(): AccentPresetId {
  try{const v=localStorage.getItem(ACCENT_STORAGE_KEY); if(ACCENT_PRESETS.some(p=>p.id===v)) return v as AccentPresetId;}catch{}
  return "royal_blue";
}
export function applyAccentPreset(preset: AccentPresetId): void {
  document.documentElement.dataset.accent=preset;
  try{localStorage.setItem(ACCENT_STORAGE_KEY,preset);}catch{}
}
export function subscribeColorSchemeSync(onChange:(pref:ColorSchemePreference)=>void):()=>void {
  const media=window.matchMedia("(prefers-color-scheme: dark)");
  const onMedia=()=>{const pref=readColorSchemePreference(); if(pref==="system"){applyColorScheme(pref); onChange(pref);}};
  const onStorage=(e:StorageEvent)=>{if(e.key===STORAGE_KEY||e.key===null){const pref=readColorSchemePreference(); applyColorScheme(pref); onChange(pref);}};
  media.addEventListener?.("change",onMedia); window.addEventListener("storage",onStorage);
  return ()=>{media.removeEventListener?.("change",onMedia); window.removeEventListener("storage",onStorage);};
}
