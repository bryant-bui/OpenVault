import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const tokensPath = resolve(here, "../tokens.json");
const schemaPath = resolve(here, "../../../spec/vault-item-schema-v2.json");

const tokens = JSON.parse(readFileSync(tokensPath, "utf8"));
const schema = JSON.parse(readFileSync(schemaPath, "utf8"));

function assert(cond, msg) {
  if (!cond) {
    throw new Error(`Validation failed: ${msg}`);
  }
}

const kindKeys = Object.keys(schema.kinds ?? {});
assert(kindKeys.length === 16, `Expected 16 item kinds, got ${kindKeys.length}`);
assert(schema.schemaVersion === 2, "Expected schemaVersion === 2");
assert(schema.iconLibrary === "material-symbols-outlined", "Expected material-symbols-outlined");

const accentKeys = Object.keys(tokens.accents ?? {});
assert(accentKeys.length === 6, `Expected 6 accent presets, got ${accentKeys.length}`);

const iconKeys = Object.keys(tokens.appIcons ?? {});
assert(iconKeys.length === 3, `Expected 3 app icons, got ${iconKeys.length}`);

const bgKeys = Object.keys(tokens.dynamicBackgrounds ?? {});
assert(bgKeys.length === 2, `Expected 2 dynamic backgrounds, got ${bgKeys.length}`);

const scaleKeys = Object.keys(tokens.typography?.scales ?? {});
assert(scaleKeys.length === 10, `Expected 10 typography scales, got ${scaleKeys.length}`);

assert(Boolean(tokens.glass?.pill), "Missing glass.pill");
assert(Boolean(tokens.glass?.surface), "Missing glass.surface");
assert(Boolean(tokens.glass?.sheet), "Missing glass.sheet");
assert(tokens.glass?.navBar?.source === "figma-codebase-override", "Expected figma-codebase-override navBar");
assert(tokens.glass?.navBar?.tabs?.length === 3, "Expected 3 navBar tabs");

for (const mode of ["light", "dark"]) {
  const palette = tokens.colors?.[mode] ?? {};
  for (const [k, v] of Object.entries(palette)) {
    if (typeof v === "string" && /^#000000$/i.test(v.trim())) {
      throw new Error(`Forbidden pure #000000 in colors.${mode}.${k}`);
    }
  }
}

console.log(
  `Design tokens & schema v2 validated: ${kindKeys.length} item kinds, ${accentKeys.length} accents, ${iconKeys.length} app icons, ${bgKeys.length} backgrounds, ${scaleKeys.length} type scales, 3 glass styles + navBar override.`
);
