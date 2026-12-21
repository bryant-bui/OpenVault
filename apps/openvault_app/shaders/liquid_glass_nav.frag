#version 460 core
#include <flutter/runtime_effect.glsl>

// Liquid Glass nav refraction shader (Route A) paired with hardware separable
// Gaussian pre-blur (`ImageFilter.blur(sigma: 2.2)` before `ImageFilter.shader`,
// matching legacy Android LiquidGlass.kt's blur-before-refraction chain):
// - Because input u_texture is already hardware Gaussian-blurred and sampled
//   with FilterQuality.low (bilinear), refraction needs only 1 tap in the pill
//   interior and 3 taps (R/G/B) in the curved bevel — zero sparse-tap ghosting,
//   zero jagged aliasing, zero scroll shimmer, and minimal GPU bandwidth.
// - No nav drop shadow; smooth bell-curve -45deg specular rim & hairline border.
// - Internal footer blur toggle (no user setting): keep 0.0 (OFF); set to 1.0
//   along with _enableFooterProgressiveBlur = true in Dart to re-enable.
const float kFooterBlurScale = 0.0;

uniform vec2 u_size;          // 0..1: engine-injected backdrop texture size (px)
uniform sampler2D u_texture;  // 0: engine-injected pre-blurred backdrop texture

// Screen-space physical px rects: (left, top, width, height); width <= 0 disables.
uniform vec4 u_stripRect;     // 2..5: footer strip bounds in screen px
uniform vec4 u_outerRect;     // 6..9: outer nav pill
uniform vec4 u_activeRect;    // 10..13: elastic sliding active lens
uniform vec4 u_addRect;       // 14..17: detached '+' orb

uniform vec4 u_glassTint;     // 18..21: Dark #20242F@25%, Light #FFFFFF@45%
uniform vec4 u_borderColor;   // 22..25: Dark #FFFFFF@10%, Light #20242F@8%
uniform vec4 u_accentColor;   // 26..29: user accent for active lens & subtle rim
uniform float u_pixelRatio;   // 30
uniform float u_isDark;       // 31: 1.0 dark, 0.0 light
uniform float u_dragStretch;  // 32: 0.0..1.0 elastic scrub boost
uniform float u_topFeather;   // 33: px above pill top inside strip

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
  float borderBoost,
  float innerGlossScale,
  float pr
) {
  vec2 halfSize = max(rect.zw * 0.5, vec2(1.0));
  vec2 p = fc - (rect.xy + halfSize);
  vec2 n = capsuleNormal(fc, rect);

  float edgeDist = max(-d, 0.0);
  float effDepth = max(min(depthPx, min(halfSize.x, halfSize.y) * 0.85), 1.0);
  float t = clamp(1.0 - edgeDist / effDepth, 0.0, 1.0);
  float slope = pow(max(t, 0.0001), 2.8);
  float dispSlope = pow(max(t, 0.0001), 3.6);

  float minHalf = max(min(halfSize.x, halfSize.y), 1.0);
  // Inward-pointing lens displacement (splay = 0 -> 0.04 factor from LiquidGlass.kt).
  // Every refracted sample lands strictly inside the hardware-blurred pill.
  vec2 disp = -n * (slope * refractPx) - (p / minHalf) * (refractPx * 0.04);
  float themeDisp = dispPx * mix(0.50, 1.0, u_isDark);
  vec3 refracted = sampleRefracted(fc + disp, n, dispSlope * themeDisp);

  vec3 glass = mix(refracted, tint.rgb, tint.a);

  // Natural inner top gloss (Figma x0 y2 blur8 white@20% * 0.65).
  float dShift = sdCapsule(fc - vec2(0.0, 2.0 * pr), rect);
  float shadowFade = smoothstep(-max(8.0 * pr, 1.0), 0.0, dShift);
  glass = mix(glass, vec3(1.0), shadowFade * 0.20 * 0.65 * innerGlossScale);

  // Smooth bell-shaped -45deg specular rim: fades to 0 at edgeDist=0 so
  // ClipPath AA corners stay silky smooth without stair-stepping.
  vec2 lightDir = vec2(-0.7071, -0.7071);
  float ndotl = dot(n, lightDir);
  float topLeftSpec = pow(max(ndotl, 0.0001), 2.5);
  float bottomRightSpec = pow(max(-ndotl, 0.0001), 3.1);

  float rimWidth = 1.05 * pr;
  float outerRim =
      smoothstep(0.0, 0.60 * pr, edgeDist) *
      smoothstep(rimWidth + 1.25 * pr, 0.35 * pr, edgeDist);
  float innerBevel = pow(max(t, 0.0001), 3.3);
  float themeRimScale = mix(0.68, 1.0, u_isDark) * rimBoost;
  float lightIntensity = 0.80;

  vec3 secondaryRim = mix(vec3(1.0), u_accentColor.rgb, u_isDark * 0.35);
  vec3 rimCol =
      vec3(1.0) * (outerRim * (0.14 + 0.72 * topLeftSpec) * lightIntensity * themeRimScale) +
      secondaryRim * (outerRim * 0.36 * bottomRightSpec * lightIntensity * themeRimScale);
  vec3 bevelCol =
      vec3(1.0) * (innerBevel * (0.02 + 0.08 * topLeftSpec) * lightIntensity * themeRimScale);

  // Smooth hairline border token (Dark white@10%, Light #20242F@8%).
  float borderMask =
      smoothstep(0.0, 0.45 * pr, edgeDist) *
      smoothstep(mix(1.35, 1.45, u_isDark) * pr, 0.30 * pr, edgeDist);
  vec3 borderCol = u_isDark > 0.5
      ? u_borderColor.rgb
      : mix(u_borderColor.rgb, u_accentColor.rgb, clamp((borderBoost - 1.2) * 0.6, 0.0, 0.25));
  glass = mix(glass, borderCol, borderMask * clamp(u_borderColor.a * borderBoost, 0.0, 0.22));

  return clamp(glass + rimCol + bevelCol, 0.0, 1.0);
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

// Area-averaged backdrop behind '+' orb (5 wide taps on already Gaussian-blurred
// u_texture) -> smooth, flicker-free adaptive color: accent on light/white &
// neutral dark canvas, pure white on dark/blue/colored/accent-matched widgets.
vec3 adaptivePlusColor(vec4 addRect, float pr) {
  vec2 c = addRect.xy + addRect.zw * 0.5;
  float spread = 8.5 * pr * max(addRect.w / (66.0 * pr), 0.5);
  vec3 bgAvg = (
    sampleBackdrop(c).rgb +
    sampleBackdrop(c + vec2( spread,  spread)).rgb +
    sampleBackdrop(c + vec2(-spread,  spread)).rgb +
    sampleBackdrop(c + vec2( spread, -spread)).rgb +
    sampleBackdrop(c + vec2(-spread, -spread)).rgb
  ) * 0.2;

  float luma = dot(bgAvg, vec3(0.2126, 0.7152, 0.0722));
  float maxC = max(bgAvg.r, max(bgAvg.g, bgAvg.b));
  float minC = min(bgAvg.r, min(bgAvg.g, bgAvg.b));
  float chroma = maxC - minC;
  float accentDist = length(bgAvg - u_accentColor.rgb);

  float chromaWhite = smoothstep(0.12, 0.25, chroma);
  float accentMatchWhite = smoothstep(0.46, 0.24, accentDist);
  float darkBgWhite = u_isDark < 0.5 ? smoothstep(0.68, 0.44, luma) : 0.0;
  float useWhite = clamp(max(max(chromaWhite, accentMatchWhite), darkBgWhite), 0.0, 1.0);
  return mix(u_accentColor.rgb, vec3(1.0), useWhite);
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
      // Clear elastic active glass lens:
      // - Dark Mode: crystal-clear sheen (white@6%, modest clarity lift)
      // - Light Mode: clear accent-tinted glass (22% alpha, no shadow halo)
      //   with clean hairline rim so the active tab reads crisply over white.
      vec3 lightLensRgb = mix(vec3(0.98, 0.99, 1.0), u_accentColor.rgb, 0.16);
      vec4 activeTint = u_isDark > 0.5
          ? vec4(1.0, 1.0, 1.0, 0.06)
          : vec4(lightLensRgb, 0.22);
      float stretchBoost = clamp(u_dragStretch, 0.0, 1.0);
      vec3 lensCol = shadeGlass(
        fc,
        activeRect,
        dActive,
        activeTint,
        (20.0 + 2.0 * stretchBoost) * pr,
        (19.0 + 3.0 * stretchBoost) * pr,
        (3.0 + 0.6 * stretchBoost) * pr,
        mix(1.02, 1.12, u_isDark),
        mix(1.45, 1.4, u_isDark),
        mix(1.10, 1.0, u_isDark),
        pr
      );
      if (dActive > -0.85) {
        float aa = smoothstep(0.75, -0.75, dActive);
        vec4 outerTint = u_isDark > 0.5
            ? u_glassTint
            : vec4(0.97, 0.98, 1.0, 0.18);
        vec3 outerEdge = mix(sampleBackdrop(fc).rgb, outerTint.rgb, outerTint.a);
        outColor = vec4(mix(outerEdge, lensCol, aa), 1.0);
      } else {
        outColor = vec4(lensCol, 1.0);
      }
    } else {
      // Outer nav pill or detached '+' orb (Figma glass/pill, no drop shadow).
      bool isAdd = dAdd < dOuter;
      vec4 rect = isAdd ? addRect : outerRect;
      float d = isAdd ? dAdd : dOuter;
      vec4 outerTint = u_isDark > 0.5
          ? u_glassTint
          : vec4(0.97, 0.98, 1.0, 0.18);
      vec3 pillCol = shadeGlass(
        fc,
        rect,
        d,
        outerTint,
        20.0 * pr,
        19.0 * pr,
        3.0 * pr,
        1.0,
        mix(1.15, 1.0, u_isDark),
        1.0,
        pr
      );

      // Bold rounded '+' glyph drawn directly in shader so its color smoothly
      // adapts to the live pre-blurred backdrop behind the orb (0 CPU readback).
      if (isAdd) {
        float dPlus = sdPlusGlyph(fc, addRect, pr);
        if (dPlus < 1.0) {
          float plusAlpha = smoothstep(0.75, -0.75, dPlus);
          vec3 plusCol = adaptivePlusColor(addRect, pr);
          pillCol = mix(pillCol, plusCol, plusAlpha);
        }
      }

      outColor = vec4(pillCol, 1.0);
    }
  }

  // Keep u_stripRect / kFooterBlurScale referenced cleanly when blur is off.
  float _keep = (stripRect.z + u_topFeather) * 0.0 * kFooterBlurScale;
  fragColor = vec4(outColor.rgb + _keep, outColor.a);
}
