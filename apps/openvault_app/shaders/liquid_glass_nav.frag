#version 460 core
#include <flutter/runtime_effect.glsl>

// Liquid Glass nav refraction shader (Route A) paired with hardware separable
// Gaussian pre-blur (`ImageFilter.blur` before `ImageFilter.shader`,
// matching legacy Android LiquidGlass.kt's blur-before-refraction chain):
// - Clear center with slight optical saturation/contrast lift, stronger curved
//   edge refraction + prismatic dispersion, subtle diagonal surface sheen, and
//   soft non-uniform -45deg specular rim (bright top-left + faint bottom-right).
// - Zero drop shadow, zero grey/blue outline, zero sparse-tap ghosting.
// - Internal footer blur toggle (no user setting): keep 0.0 (OFF); set to 1.0
//   along with _enableFooterProgressiveBlur = true in Dart to re-enable.
const float kFooterBlurScale = 0.0;

uniform vec2 u_size;          // 0..1: engine-injected backdrop texture size (px)
uniform sampler2D u_texture;  // 0: engine-injected pre-blurred backdrop texture
uniform sampler2D u_fgMask;   // 1: cached two-channel tab glyph mask (R=active, G=inactive)

// Screen-space physical px rects: (left, top, width, height); width <= 0 disables.
uniform vec4 u_stripRect;     // 2..5: footer strip bounds in screen px
uniform vec4 u_outerRect;     // 6..9: outer nav pill
uniform vec4 u_activeRect;    // 10..13: elastic sliding active lens
uniform vec4 u_addRect;       // 14..17: detached '+' orb

uniform vec4 u_glassTint;     // 18..21: Dark #20242F@11%, Light #FFFFFF@10%
uniform vec4 u_borderColor;   // 22..25: kept for uniform compatibility (outline off)
uniform vec4 u_accentColor;   // 26..29: system accentSurface (Light #003BC3, Dark #2454E8)
uniform float u_pixelRatio;   // 30
uniform float u_isDark;       // 31: 1.0 dark, 0.0 light
uniform float u_dragStretch;  // 32: 0.0..1.0 elastic scrub boost
uniform float u_topFeather;   // 33: px above pill top inside strip
uniform vec4 u_slotCentersX;  // 34..37: (cx0, cx1, cx2, activeSlotCx) screen px

out vec4 fragColor;

float sdCapsule(vec2 fc, vec4 rect) {
  vec2 halfSize = max(rect.zw * 0.5, vec2(1.0));
  vec2 p = fc - (rect.xy + halfSize);
  float r = min(halfSize.x, halfSize.y);
  vec2 q = abs(p) - halfSize + vec2(r);
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec2 capsuleNormal(vec2 fc, vec4 rect) {
  float dx = sdCapsule(fc + vec2(1.0, 0.0), rect) -
             sdCapsule(fc - vec2(1.0, 0.0), rect);
  float dy = sdCapsule(fc + vec2(0.0, 1.0), rect) -
             sdCapsule(fc - vec2(0.0, 1.0), rect);
  vec2 g = vec2(dx, dy);
  float len = length(g);
  return len > 0.0001 ? (g / len) : vec2(0.0, -1.0);
}

vec4 sampleBackdrop(vec2 coord) {
  vec2 uv = clamp(coord, vec2(0.5), max(u_size - vec2(0.5), vec2(0.5))) / u_size;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(u_texture, uv);
}

// 1-to-3 tap refraction on the already hardware-blurred backdrop texture.
// Hardware bilinear (FilterQuality.low) + Gaussian pre-blur yields smooth
// optical bending and soft prismatic rim dispersion with zero ghosting/aliasing.
vec3 sampleRefracted(vec2 baseCoord, vec2 n, float dispAmt) {
  vec3 cG = sampleBackdrop(baseCoord).rgb;
  if (dispAmt <= 0.15) return cG;
  float cR = sampleBackdrop(baseCoord - n * dispAmt).r;
  float cB = sampleBackdrop(baseCoord + n * dispAmt).b;
  float chromaMix = mix(0.45, 0.78, u_isDark);
  return vec3(
    mix(cG.r, cR, chromaMix),
    cG.g,
    mix(cG.b, cB, chromaMix)
  );
}

vec3 shadeGlass(
  vec2 fc,
  vec4 rect,
  float d,
  vec4 tint,
  float depthPx,
  float refractPx,
  float dispPx,
  float rimBoost,
  float isActiveLens,
  float innerGlossScale,
  float pr
) {
  vec2 halfSize = max(rect.zw * 0.5, vec2(1.0));
  vec2 p = fc - (rect.xy + halfSize);
  vec2 n = capsuleNormal(fc, rect);

  float edgeDist = max(-d, 0.0);
  float effDepth = max(min(depthPx, min(halfSize.x, halfSize.y) * 0.92), 1.0);
  float t = clamp(1.0 - edgeDist / effDepth, 0.0, 1.0);
  // Pronounced convex glass curvature near the perimeter with a crystal-clear center.
  float slope = pow(max(t, 0.0001), 2.25);
  float dispSlope = pow(max(t, 0.0001), 2.95);

  float minHalf = max(min(halfSize.x, halfSize.y), 1.0);
  // Inward-pointing lens displacement: every refracted sample stays strictly
  // inside the hardware-blurred pill for silky-smooth curvature with 0 aliasing.
  vec2 disp = -n * (slope * refractPx) - (p / minHalf) * (refractPx * 0.068);
  float themeDisp = dispPx * mix(0.72, 1.0, u_isDark);
  vec3 refracted = sampleRefracted(fc + disp, n, dispSlope * themeDisp);

  // Optical clarity boost: richer saturation & micro-contrast of backdrop
  // through glass so the pill separates cleanly while scrolling without shadows.
  float luma = dot(refracted, vec3(0.2126, 0.7152, 0.0722));
  refracted = mix(vec3(luma), refracted, mix(1.22, 1.24, u_isDark));
  refracted = clamp(
      (refracted - 0.5) * mix(1.11, 1.12, u_isDark) + 0.5,
      0.0,
      1.0
  );

  // Realistic glass transmission over bright/plain-white backdrops (NO opacity
  // increase, NO outline): outer glass transmits ~92.5% of pure white while the
  // raised active crystal lens focuses overhead light (~100%), so both outer
  // pill and active pill stay unmistakably distinct even on blank #FFFFFF.
  float brightBg = smoothstep(0.58, 0.92, luma) * (1.0 - u_isDark);
  float transmission = mix(
      1.0 - 0.075 * brightBg,
      1.0 + 0.015 * brightBg,
      isActiveLens
  );
  refracted = clamp(refracted * transmission, 0.0, 1.0);

  // Clear center: tint fades gently softer in the interior than along the rim.
  float centerClear = mix(0.74, 1.0, t * t);
  vec3 glass = mix(refracted, tint.rgb, tint.a * centerClear);

  // Subtle curved surface sheen (diagonal upper glaze + soft top inner gloss).
  vec2 normP = p / max(halfSize, vec2(1.0));
  float diagSheen = smoothstep(0.42, -0.95, normP.y * 0.78 + normP.x * 0.30);
  glass = mix(
      glass,
      vec3(1.0),
      diagSheen * mix(0.095, 0.070, u_isDark) * innerGlossScale
  );

  float dShift = sdCapsule(fc - vec2(0.0, 2.4 * pr), rect);
  float topGloss = smoothstep(-max(10.0 * pr, 1.0), 0.0, dShift);
  glass = mix(glass, vec3(1.0), topGloss * mix(0.13, 0.14, u_isDark) * innerGlossScale);

  // Soft non-uniform -45deg specular rim + curved internal bevel depth:
  // bright top-left highlight arc + faint bottom-right reflection, fading to
  // near-zero on neutral sides (no uniform ring, no grey/blue outline).
  vec2 lightDir = vec2(-0.7071, -0.7071);
  float ndotl = dot(n, lightDir);
  float topLeftBroad = pow(max(ndotl, 0.0001), 1.75);
  float topLeftSharp = pow(max(ndotl, 0.0001), 4.8);
  float bottomRightBounce = pow(max(-ndotl, 0.0001), 3.0);

  float rimWidth = 1.35 * pr;
  float outerRim =
      smoothstep(0.0, 0.65 * pr, edgeDist) *
      smoothstep(rimWidth + 1.65 * pr, 0.35 * pr, edgeDist);
  float innerBevel = pow(max(t, 0.0001), 2.65);

  // Broad internal curved-bevel refraction trough on bright/white backdrops
  // (fades to 0 at edgeDist=0 and in center -> 3D glass thickness, never a line).
  float softInnerFade = smoothstep(0.0, 2.0 * pr, edgeDist);
  float curvedDepth = innerBevel * softInnerFade * (0.28 + 0.72 * bottomRightBounce);
  float depthShade = curvedDepth * brightBg * mix(0.065, 0.095, isActiveLens);
  glass *= (1.0 - depthShade);

  float themeRimScale = mix(0.90, 1.08, u_isDark) * rimBoost;
  float lightIntensity = 0.94;

  float topSpec = 0.02 + 0.60 * topLeftBroad + 0.44 * topLeftSharp;
  vec3 bounceCol = mix(vec3(1.0), u_accentColor.rgb, u_isDark * 0.28);
  vec3 rimCol =
      vec3(1.0) * (outerRim * topSpec * lightIntensity * themeRimScale) +
      bounceCol * (outerRim * 0.34 * bottomRightBounce * lightIntensity * themeRimScale);
  vec3 bevelCol =
      vec3(1.0) * (innerBevel * (0.02 + 0.14 * topLeftBroad) * lightIntensity * themeRimScale);

  // No grey/blue outline: keep u_borderColor referenced cleanly.
  float _noOutline = u_borderColor.a * 0.0;

  return clamp(glass + rimCol + bevelCol + _noOutline, 0.0, 1.0);
}

float sdPlusGlyph(vec2 fc, vec4 addRect, float pr) {
  vec2 c = addRect.xy + addRect.zw * 0.5;
  float orbScale = max(addRect.w / (66.0 * pr), 0.5);
  float halfLen = 11.2 * pr * orbScale;
  float halfThick = 1.70 * pr * orbScale;
  vec2 lp = fc - c;
  vec2 qh = abs(lp) - vec2(max(halfLen - halfThick, 0.5), 0.0);
  float dh = length(max(qh, 0.0)) + min(max(qh.x, qh.y), 0.0) - halfThick;
  vec2 qv = abs(lp) - vec2(0.0, max(halfLen - halfThick, 0.5));
  float dv = length(max(qv, 0.0)) + min(max(qv.x, qv.y), 0.0) - halfThick;
  return min(dh, dv);
}

struct ZoneStats {
  float avgLuma;
  float minLuma;
  float darkFrac;
  float colorFrac;
  float avgChroma;
  float accentDist;
};

// 9-tap 3x3 robust backdrop probe on the already Gaussian-blurred u_texture:
// tracks mean luma, dark floor, dark-area fraction, and color-area fraction so
// bright logos/text mixed onto dark cards never fool adaptive foreground into
// dipping back to submerged blue, and small favicons on white cards never flicker.
ZoneStats probeZone(vec2 center, float spreadX, float spreadY) {
  vec3 sumRgb = vec3(0.0);
  float sumLuma = 0.0;
  float minLuma = 1.0;
  float darkFrac = 0.0;
  float colorFrac = 0.0;

  for (int iy = -1; iy <= 1; iy++) {
    for (int ix = -1; ix <= 1; ix++) {
      vec2 off = vec2(float(ix) * spreadX, float(iy) * spreadY);
      vec3 c = sampleBackdrop(center + off).rgb;
      float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
      float ch = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
      sumRgb += c;
      sumLuma += l;
      minLuma = min(minLuma, l);
      darkFrac += smoothstep(0.62, 0.36, l);
      colorFrac += smoothstep(0.11, 0.24, ch);
    }
  }

  vec3 bgAvg = sumRgb / 9.0;
  float avgChroma = max(bgAvg.r, max(bgAvg.g, bgAvg.b)) - min(bgAvg.r, min(bgAvg.g, bgAvg.b));
  ZoneStats s;
  s.avgLuma = sumLuma / 9.0;
  s.minLuma = minLuma;
  s.darkFrac = darkFrac / 9.0;
  s.colorFrac = colorFrac / 9.0;
  s.avgChroma = avgChroma;
  s.accentDist = length(bgAvg - u_accentColor.rgb);
  return s;
}

// Adaptive color for selected tab icon/label and '+' orb:
// - Dark Mode: guaranteed crisp white over dark & mixed dark+bright-logo cards;
//   only switches to exact system accent over overwhelmingly uniform white docs.
// - Light Mode: exact system accentSurface on light/white cards (ignoring tiny
//   favicons), smoothly shifting to pure white on dark/mixed-dark/colored cards.
vec3 adaptiveAccentColor(vec2 center, float spreadX, float spreadY) {
  ZoneStats s = probeZone(center, spreadX, spreadY);
  float useWhite;
  if (u_isDark > 0.5) {
    float uniformBright =
        smoothstep(0.74, 0.86, s.avgLuma) *
        smoothstep(0.20, 0.05, s.darkFrac) *
        smoothstep(0.22, 0.08, s.colorFrac) *
        smoothstep(0.14, 0.06, s.avgChroma);
    useWhite = 1.0 - uniformBright;
  } else {
    float effLuma = mix(s.avgLuma, s.minLuma, 0.30);
    float isDarkBg = max(
        smoothstep(0.60, 0.38, effLuma),
        smoothstep(0.38, 0.62, s.darkFrac)
    );
    float isColored = max(
        smoothstep(0.12, 0.24, s.avgChroma),
        smoothstep(0.36, 0.60, s.colorFrac)
    );
    float isAccentClose = smoothstep(0.44, 0.24, s.accentDist);
    useWhite = clamp(max(max(isDarkBg, isColored), isAccentClose), 0.0, 1.0);
  }
  return mix(u_accentColor.rgb, vec3(1.0), useWhite);
}

// Adaptive color + alpha for inactive tab icons using the same 9-tap probe
// (preserves clear selected-vs-inactive hierarchy with zero scroll flicker).
vec4 adaptiveInactiveColor(vec2 center, float spreadX, float spreadY) {
  ZoneStats s = probeZone(center, spreadX, spreadY);
  float isColored = max(
      smoothstep(0.12, 0.24, s.avgChroma),
      smoothstep(0.36, 0.60, s.colorFrac)
  );
  vec3 darkNeutral = vec3(0.420, 0.467, 0.549);   // #6B778C on light backdrop
  vec3 baseCol;
  if (u_isDark > 0.5) {
    float uniformBright =
        smoothstep(0.74, 0.86, s.avgLuma) *
        smoothstep(0.20, 0.05, s.darkFrac) *
        smoothstep(0.22, 0.08, s.colorFrac) *
        smoothstep(0.14, 0.06, s.avgChroma);
    baseCol = mix(vec3(0.557, 0.604, 0.678), darkNeutral, uniformBright);
  } else {
    float effLuma = mix(s.avgLuma, s.minLuma, 0.30);
    float isDarkBg = max(
        smoothstep(0.60, 0.38, effLuma),
        smoothstep(0.38, 0.62, s.darkFrac)
    );
    baseCol = mix(darkNeutral, vec3(0.840, 0.870, 0.920), isDarkBg);
  }
  vec3 rgb = mix(baseCol, vec3(1.0), isColored);
  float alpha = mix(1.0, 0.72, isColored);
  return vec4(rgb, alpha);
}

void main() {
  float pr = max(u_pixelRatio, 1.0);
  vec2 fc = FlutterFragCoord().xy;

  // Auto-align screen-space Impeller Vulkan vs cropped-ClipRect backends.
  vec2 originShift = (u_size.y < u_stripRect.y + u_stripRect.w * 0.5)
      ? u_stripRect.xy
      : vec2(0.0);
  vec4 stripRect = vec4(u_stripRect.xy - originShift, u_stripRect.zw);
  vec4 outerRect = vec4(u_outerRect.xy - originShift, u_outerRect.zw);
  vec4 activeRect = vec4(u_activeRect.xy - originShift, u_activeRect.zw);
  vec4 addRect = vec4(u_addRect.xy - originShift, u_addRect.zw);

  float dOuter = outerRect.z > 0.5 ? sdCapsule(fc, outerRect) : 1e5;
  float dAdd = addRect.z > 0.5 ? sdCapsule(fc, addRect) : 1e5;
  float dGlass = min(dOuter, dAdd);

  vec4 outColor;

  if (dGlass > 1.25) {
    // Outside pills: pure 1-tap passthrough (ClipPath already clips to pills
    // when kFooterBlurScale == 0.0).
    outColor = sampleBackdrop(fc);
  } else {
    float dActive = activeRect.z > 0.5 ? sdCapsule(fc, activeRect) : 1e5;
    if (dActive < 0.85 && dOuter < 0.85) {
      // Clear elastic active glass lens (stronger convex curvature, luminous
      // crystal focus, directional specular rim & sheen; no shadow/outline):
      vec3 lightLensRgb = mix(vec3(0.995, 0.998, 1.0), u_accentColor.rgb, 0.05);
      vec4 activeTint = u_isDark > 0.5
          ? vec4(1.0, 1.0, 1.0, 0.055)
          : vec4(lightLensRgb, 0.12);
      float stretchBoost = clamp(u_dragStretch, 0.0, 1.0);
      vec3 lensCol = shadeGlass(
        fc,
        activeRect,
        dActive,
        activeTint,
        (24.0 + 2.5 * stretchBoost) * pr,
        (33.0 + 4.5 * stretchBoost) * pr,
        (4.6 + 0.8 * stretchBoost) * pr,
        mix(1.26, 1.24, u_isDark),
        1.0,
        mix(1.30, 1.22, u_isDark),
        pr
      );
      if (dActive > -0.85) {
        float aa = smoothstep(0.75, -0.75, dActive);
        vec3 outerSample = sampleBackdrop(fc).rgb;
        float outerLuma = dot(outerSample, vec3(0.2126, 0.7152, 0.0722));
        float outerBright = smoothstep(0.58, 0.92, outerLuma) * (1.0 - u_isDark);
        outerSample *= (1.0 - 0.075 * outerBright);
        vec4 outerTint = u_isDark > 0.5
            ? u_glassTint
            : vec4(0.99, 0.995, 1.0, 0.10);
        vec3 outerEdge = mix(outerSample, outerTint.rgb, outerTint.a);
        outColor = vec4(mix(outerEdge, lensCol, aa), 1.0);
      } else {
        outColor = vec4(lensCol, 1.0);
      }
    } else {
      // Outer nav pill or detached '+' orb (stronger optical edge curvature,
      // clear center, no drop shadow, no grey/blue outline).
      bool isAdd = dAdd < dOuter;
      vec4 rect = isAdd ? addRect : outerRect;
      float d = isAdd ? dAdd : dOuter;
      vec4 outerTint = u_isDark > 0.5
          ? u_glassTint
          : vec4(0.99, 0.995, 1.0, 0.10);
      vec3 pillCol = shadeGlass(
        fc,
        rect,
        d,
        outerTint,
        24.0 * pr,
        30.0 * pr,
        4.5 * pr,
        1.14,
        0.0,
        1.05,
        pr
      );

      // Bold rounded '+' glyph drawn directly in shader so its color smoothly
      // adapts to the live pre-blurred backdrop behind the orb (0 CPU readback).
      if (isAdd) {
        float dPlus = sdPlusGlyph(fc, addRect, pr);
        if (dPlus < 1.0) {
          float plusAlpha = smoothstep(0.75, -0.75, dPlus);
          float plusSpread = 9.5 * pr * max(addRect.w / (66.0 * pr), 0.5);
          vec3 plusCol = adaptiveAccentColor(
            addRect.xy + addRect.zw * 0.5,
            plusSpread,
            plusSpread
          );
          pillCol = mix(pillCol, plusCol, plusAlpha);
        }
      }

      outColor = vec4(pillCol, 1.0);
    }

    // Composite cached retina tab glyph mask inside outer pill so selected
    // icon/label and each inactive icon adapt smoothly to the live backdrop
    // behind their own slot (0 CPU readbacks, 0 per-pixel flicker).
    if (dOuter < 0.5) {
      vec2 fgUv = clamp(
        (fc - outerRect.xy) / max(outerRect.zw, vec2(1.0)),
        vec2(0.0),
        vec2(1.0)
      );
#ifdef IMPELLER_TARGET_OPENGLES
      fgUv.y = 1.0 - fgUv.y;
#endif
      vec4 fg = texture(u_fgMask, fgUv);
      float actA = clamp(fg.r, 0.0, 1.0);
      float inactA = clamp(fg.g, 0.0, 1.0);
      float pillCy = outerRect.y + outerRect.w * 0.5;
      if (actA > 0.002) {
        float actCx = u_slotCentersX.w - originShift.x;
        vec3 actCol = adaptiveAccentColor(
          vec2(actCx, pillCy),
          max(activeRect.z * 0.28, 12.0 * pr),
          10.0 * pr
        );
        outColor.rgb = mix(outColor.rgb, actCol, actA);
      }
      if (inactA > 0.002) {
        float c0 = u_slotCentersX.x - originShift.x;
        float c1 = u_slotCentersX.y - originShift.x;
        float c2 = u_slotCentersX.z - originShift.x;
        float d0 = abs(fc.x - c0);
        float d1 = abs(fc.x - c1);
        float d2 = abs(fc.x - c2);
        float slotCx = (d0 <= d1 && d0 <= d2) ? c0 : ((d1 <= d2) ? c1 : c2);
        vec4 inactCol = adaptiveInactiveColor(
          vec2(slotCx, pillCy),
          12.0 * pr,
          10.0 * pr
        );
        outColor.rgb = mix(outColor.rgb, inactCol.rgb, inactA * inactCol.a);
      }
    }
  }

  // Keep u_stripRect / kFooterBlurScale referenced cleanly when blur is off.
  float _keep = (stripRect.z + u_topFeather) * 0.0 * kFooterBlurScale;
  fragColor = vec4(outColor.rgb + _keep, outColor.a);
}
