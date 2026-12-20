import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const rootDir = resolve(here, "../../..");
const tokens = JSON.parse(readFileSync(resolve(here, "../tokens.json"), "utf8"));

function hexToDartColor(hex) {
  const clean = hex.trim().replace(/^#/, "");
  if (clean.length === 6) {
    return `Color(0xFF${clean.toUpperCase()})`;
  }
  if (clean.length === 8) {
    return `Color(0x${clean.toUpperCase()})`;
  }
  throw new Error(`Invalid hex color: ${hex}`);
}

function camelToKebab(str) {
  return str.replace(/[A-Z]/g, (m) => `-${m.toLowerCase()}`);
}

function generateExtensionCss() {
  const l = tokens.colors.light;
  const d = tokens.colors.dark;
  const f = tokens.typography.families;
  const sp = tokens.spacing;
  const r = tokens.radius;
  const m = tokens.motion;

  const lines = [
    "/* GENERATED CODE — DO NOT EDIT BY HAND. */",
    "/* Run: npm --workspace=@openvault/design-tokens run build */",
    "",
    ":root {",
    `  --ov-royal-blue: ${tokens.colors.brand.royalBlue};`,
    `  --ov-font-display: "${f.display}", "Instrument Sans", system-ui, sans-serif;`,
    `  --ov-font-sans: "${f.sans}", -apple-system, BlinkMacSystemFont, "Segoe UI", system-ui, sans-serif;`,
    `  --ov-font-mono: "${f.mono}", ui-monospace, SFMono-Regular, Consolas, monospace;`,
    "",
    "  /* Light Mode Canonical Tokens (Wave 1 Active) */",
  ];

  for (const [k, v] of Object.entries(l)) {
    if (typeof v === "string" && v.startsWith("#")) {
      lines.push(`  --ov-${camelToKebab(k)}: ${v};`);
    }
  }

  lines.push("");
  lines.push("  /* Dynamic Accent Defaults (Blue Royal) */");
  lines.push(`  --ov-accent: ${tokens.accents.royal_blue.primary};`);
  lines.push(`  --ov-accent-container: ${tokens.accents.royal_blue.container};`);
  lines.push(`  --ov-accent-on-container: ${tokens.accents.royal_blue.onContainer};`);
  lines.push(`  --ov-accent-soft: ${tokens.accents.royal_blue.soft};`);

  lines.push("");
  lines.push("  /* Spacing, Radius & Motion */");
  for (const [k, v] of Object.entries(sp)) {
    lines.push(`  --ov-space-${camelToKebab(k)}: ${v}px;`);
  }
  for (const [k, v] of Object.entries(r)) {
    lines.push(`  --ov-radius-${camelToKebab(k)}: ${v}px;`);
  }
  lines.push(`  --ov-dur-state-change: ${m.stateChange.durationMs}ms;`);
  lines.push(`  --ov-ease-state-change: cubic-bezier(${m.stateChange.cubicBezier.join(", ")});`);
  lines.push(`  --ov-dur-surface-enter: ${m.surfaceEnter.durationMs}ms;`);
  lines.push(`  --ov-ease-surface-enter: cubic-bezier(${m.surfaceEnter.cubicBezier.join(", ")});`);
  lines.push(`  --ov-dur-surface-exit: ${m.surfaceExit.durationMs}ms;`);
  lines.push(`  --ov-ease-surface-exit: cubic-bezier(${m.surfaceExit.cubicBezier.join(", ")});`);
  lines.push(`  --ov-ext-popup-width: ${tokens.breakpoints.extensionPopup.width}px;`);
  lines.push(`  --ov-ext-popup-height: ${tokens.breakpoints.extensionPopup.height}px;`);
  lines.push(`  --ov-ext-gen-drawer-width: ${tokens.breakpoints.extensionGeneratorDrawerWidth}px;`);
  lines.push("}");
  lines.push("");

  for (const [id, preset] of Object.entries(tokens.accents)) {
    lines.push(`:root[data-accent="${id}"] {`);
    lines.push(`  --ov-accent: ${preset.primary};`);
    lines.push(`  --ov-accent-container: ${preset.container};`);
    lines.push(`  --ov-accent-on-container: ${preset.onContainer};`);
    lines.push(`  --ov-accent-soft: ${preset.soft};`);
    lines.push("}");
    lines.push("");
  }

  lines.push("/* Dark Mode Placeholder Tokens (Hold until Wave 2 palette approval) */");
  lines.push(':root[data-theme="dark"] {');
  for (const [k, v] of Object.entries(d)) {
    if (k !== "status" && typeof v === "string" && v.startsWith("#")) {
      lines.push(`  --ov-${camelToKebab(k)}: ${v};`);
    }
  }
  lines.push("}");
  lines.push("");

  return lines.join("\n");
}

function generateFlutterDart() {
  const l = tokens.colors.light;
  const d = tokens.colors.dark;
  const sp = tokens.spacing;
  const r = tokens.radius;
  const m = tokens.motion;
  const g = tokens.glass;

  const colorFields = Object.entries(l)
    .filter(([, v]) => typeof v === "string" && v.startsWith("#"))
    .map(([k]) => k);

  const enumEntries = Object.entries(tokens.accents)
    .map(([id, p]) => {
      const dartName = id.replace(/_([a-z])/g, (_, ch) => ch.toUpperCase());
      return `  ${dartName}(
    id: '${id}',
    labelVi: '${p.label.vi}',
    labelEn: '${p.label.en}',
    primary: ${hexToDartColor(p.primary)},
    container: ${hexToDartColor(p.container)},
    onContainer: ${hexToDartColor(p.onContainer)},
    soft: ${hexToDartColor(p.soft)},
  )`;
    })
    .join(",\n");

  const fieldDecl = colorFields
    .map((k) => `  final Color ${k};`)
    .join("\n");

  const ctorParams = colorFields
    .map((k) => `    required this.${k},`)
    .join("\n");

  // Every brand/accent-derived token follows the selected preset.
  // Semantic colours (success/warning/error/tertiary categories) and
  // neutral surfaces stay fixed by design.
  const lightAccent = {
    primary: "accent.container",
    primaryContainer: "accent.primary",
    onPrimaryContainer: "accent.onContainer",
    secondary: "accent.primary",
    secondaryContainer: "accent.onContainer",
    onSecondaryContainer: "accent.container",
    inversePrimary: "accent.onContainer",
    passwordDigit: "accent.container",
    navActiveFg: "accent.primary",
  };
  const darkAccent = {
    primary: "accent.onContainer",
    onPrimary: "accent.container",
    primaryContainer: "accent.primary",
    onPrimaryContainer: "accent.onContainer",
    secondary: "accent.onContainer",
    onSecondary: "accent.container",
    secondaryContainer: "accent.container",
    onSecondaryContainer: "accent.onContainer",
    inversePrimary: "accent.primary",
    passwordDigit: "accent.onContainer",
    navActiveFg: "accent.onContainer",
  };

  const lightArgs = colorFields
    .map((k) =>
      lightAccent[k]
        ? `      ${k}: ${lightAccent[k]},`
        : `      ${k}: ${hexToDartColor(l[k])},`,
    )
    .join("\n");

  const darkArgs = colorFields
    .map((k) => {
      if (darkAccent[k]) return `      ${k}: ${darkAccent[k]},`;
      const hex = d[k] ?? l[k];
      return `      ${k}: ${hexToDartColor(hex)},`;
    })
    .join("\n");

  const copyParams = colorFields
    .map((k) => `    Color? ${k},`)
    .join("\n");

  const copyBody = colorFields
    .map((k) => `      ${k}: ${k} ?? this.${k},`)
    .join("\n");

  const lerpBody = colorFields
    .map((k) => `      ${k}: Color.lerp(${k}, other.${k}, t)!,`)
    .join("\n");

  return `// GENERATED CODE — DO NOT EDIT BY HAND.
// Run: npm --workspace=@openvault/design-tokens run build

import 'package:flutter/material.dart';

enum OpenVaultAccentPreset {
${enumEntries};

  const OpenVaultAccentPreset({
    required this.id,
    required this.labelVi,
    required this.labelEn,
    required this.primary,
    required this.container,
    required this.onContainer,
    required this.soft,
  });

  final String id;
  final String labelVi;
  final String labelEn;
  final Color primary;
  final Color container;
  final Color onContainer;
  final Color soft;

  static OpenVaultAccentPreset fromId(String? id) {
    return values.firstWhere(
      (e) => e.id == id,
      orElse: () => OpenVaultAccentPreset.royalBlue,
    );
  }
}

@immutable
class OpenVaultThemeTokens extends ThemeExtension<OpenVaultThemeTokens> {
  const OpenVaultThemeTokens({
    required this.isDark,
    required this.royalBlue,
    required this.accentSoft,
${ctorParams}
  });

  final bool isDark;
  final Color royalBlue;
  final Color accentSoft;
${fieldDecl}

  factory OpenVaultThemeTokens.light({
    OpenVaultAccentPreset accent = OpenVaultAccentPreset.royalBlue,
  }) {
    return OpenVaultThemeTokens(
      isDark: false,
      royalBlue: accent.primary,
      accentSoft: accent.soft,
${lightArgs}
    );
  }

  /// Wave 2 Dark Mode placeholder tokens (on hold until palette is finalized).
  factory OpenVaultThemeTokens.darkPlaceholder({
    OpenVaultAccentPreset accent = OpenVaultAccentPreset.royalBlue,
  }) {
    return OpenVaultThemeTokens(
      isDark: true,
      royalBlue: accent.primary,
      accentSoft: accent.soft,
${darkArgs}
    );
  }

  @override
  OpenVaultThemeTokens copyWith({
    bool? isDark,
    Color? royalBlue,
    Color? accentSoft,
${copyParams}
  }) {
    return OpenVaultThemeTokens(
      isDark: isDark ?? this.isDark,
      royalBlue: royalBlue ?? this.royalBlue,
      accentSoft: accentSoft ?? this.accentSoft,
${copyBody}
    );
  }

  @override
  OpenVaultThemeTokens lerp(ThemeExtension<OpenVaultThemeTokens>? other, double t) {
    if (other is! OpenVaultThemeTokens) return this;
    return OpenVaultThemeTokens(
      isDark: t < 0.5 ? isDark : other.isDark,
      royalBlue: Color.lerp(royalBlue, other.royalBlue, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
${lerpBody}
    );
  }
}

abstract final class OvSpacing {
  static const double gutterXs = ${sp.gutterXs}.0;
  static const double gutterSm = ${sp.gutterSm}.0;
  static const double gutterMd = ${sp.gutterMd}.0;
  static const double gutterLg = ${sp.gutterLg}.0;
  static const double gutterXl = ${sp.gutterXl}.0;
  static const double section = ${sp.section}.0;
  static const double pageMargin = ${sp.pageMargin}.0;
  static const double dockClearance = ${sp.dockClearance}.0;
  static const double heroClearance = ${sp.heroClearance}.0;
}

abstract final class OvRadius {
  static const double sm = ${r.sm}.0;
  static const double standard = ${r.default}.0;
  static const double md = ${r.md}.0;
  static const double lg = ${r.lg}.0;
  static const double xl = ${r.xl}.0;
  static const double heroBottom = ${r.heroBottom}.0;
  static const double full = ${r.full}.0;
}

abstract final class OvMotion {
  static const Duration stateChange = Duration(milliseconds: ${m.stateChange.durationMs});
  static const Duration surfaceEnter = Duration(milliseconds: ${m.surfaceEnter.durationMs});
  static const Duration surfaceExit = Duration(milliseconds: ${m.surfaceExit.durationMs});
  static const Cubic stateChangeCurve = Cubic(${m.stateChange.cubicBezier.join(", ")});
  static const Cubic surfaceEnterCurve = Cubic(${m.surfaceEnter.cubicBezier.join(", ")});
  static const Cubic surfaceExitCurve = Cubic(${m.surfaceExit.cubicBezier.join(", ")});
}

@immutable
class OvGlassSpec {
  const OvGlassSpec({
    required this.lightAngleDeg,
    required this.lightIntensityPct,
    required this.refraction,
    required this.depthDp,
    required this.dispersion,
    required this.frostDp,
    required this.splay,
    required this.rimWidthDp,
  });

  final double lightAngleDeg;
  final double lightIntensityPct;
  final double refraction;
  final double depthDp;
  final double dispersion;
  final double frostDp;
  final double splay;
  final double rimWidthDp;
}

abstract final class OvGlassParams {
  static const OvGlassSpec pill = OvGlassSpec(
    lightAngleDeg: ${g.pill.lightAngleDeg}.0,
    lightIntensityPct: ${g.pill.lightIntensityPct}.0,
    refraction: ${g.pill.refraction}.0,
    depthDp: ${g.pill.depthDp}.0,
    dispersion: ${g.pill.dispersion}.0,
    frostDp: ${g.pill.frostDp}.0,
    splay: ${g.pill.splay}.0,
    rimWidthDp: ${g.pill.rimWidthDp},
  );

  static const OvGlassSpec surface = OvGlassSpec(
    lightAngleDeg: ${g.surface.lightAngleDeg}.0,
    lightIntensityPct: ${g.surface.lightIntensityPct}.0,
    refraction: ${g.surface.refraction}.0,
    depthDp: ${g.surface.depthDp}.0,
    dispersion: ${g.surface.dispersion}.0,
    frostDp: ${g.surface.frostDp}.0,
    splay: ${g.surface.splay}.0,
    rimWidthDp: ${g.surface.rimWidthDp}.0,
  );

  static const OvGlassSpec sheet = OvGlassSpec(
    lightAngleDeg: ${g.sheet.lightAngleDeg}.0,
    lightIntensityPct: ${g.sheet.lightIntensityPct}.0,
    refraction: ${g.sheet.refraction}.0,
    depthDp: ${g.sheet.depthDp}.0,
    dispersion: ${g.sheet.dispersion}.0,
    frostDp: ${g.sheet.frostDp}.0,
    splay: ${g.sheet.splay}.0,
    rimWidthDp: ${g.sheet.rimWidthDp}.0,
  );

  static const double footerBlurStartDp = ${g.footerBlur.startBlurDp}.0;
  static const double footerBlurEndDp = ${g.footerBlur.endBlurDp}.0;
  static const double footerBlurHeightDp = ${g.footerBlur.heightDp}.0;
  static const double footerBlurNarrowHeightDp = ${g.footerBlur.narrowHeightDp}.0;

  static const double navPillHeightDp = ${g.navBar.pillHeightDp}.0;
  static const double navNarrowPillHeightDp = ${g.navBar.narrowPillHeightDp}.0;
  static const double navMaxWidthDp = ${g.navBar.maxWidthDp}.0;
  static const double navAddGapDp = ${g.navBar.addGapDp}.0;
  static const double navNarrowAddGapDp = ${g.navBar.narrowAddGapDp}.0;
  static const double navCompactPillWidthDp = ${g.navBar.compactPillWidthDp}.0;
  static const double navNarrowCompactPillWidthDp = ${g.navBar.narrowCompactPillWidthDp}.0;
  static const int navHoldDurationMs = ${g.navBar.holdDurationMs};
}
`;
}

const cssOutPath = resolve(rootDir, "extension/src/ui/tokens.generated.css");
const dartOutPath = resolve(rootDir, "apps/openvault_app/lib/core/theme/ov_tokens.g.dart");

mkdirSync(dirname(cssOutPath), { recursive: true });
mkdirSync(dirname(dartOutPath), { recursive: true });

writeFileSync(cssOutPath, generateExtensionCss(), "utf8");
writeFileSync(dartOutPath, generateFlutterDart(), "utf8");

console.log(`Generated:\n- ${cssOutPath}\n- ${dartOutPath}`);
