#version 460 core
#include <flutter/runtime_effect.glsl>

// Single-pass Liquid Glass footer strip shader (Route A) aligned with
// Figma 11:3093 (Frame 65 + glass/pill + Shadow/Footer Blur):
// - Auto-aligns screen-space vs cropped-clip FlutterFragCoord() using u_stripRect
// - Progressive footer blur 0 -> 10dp (2-ring 9-tap Gaussian, zero ghosting)
// - Analytic Figma drop shadow (y=8dp, blur=20dp, black@25%) outside glass
// - Outer nav pill + clear elastic active lens + detached '+' orb in ONE pass
// - Hardware bilinear sampling (FilterQuality.low), early-out, <= 9 taps/pixel

uniform vec2 u_size;          // 0..1: engine-injected backdrop texture size (px)
uniform sampler2D u_texture;  // 0: engine-injected backdrop texture

// Screen-space physical px rects: (left, top, width, height); width <= 0 disables.
uniform vec4 u_stripRect;     // 2..5: footer ClipRect bounds in screen px
uniform vec4 u_outerRect;     // 6..9: outer nav pill
uniform vec4 u_activeRect;    // 10..13: elastic sliding active lens
uniform vec4 u_addRect;       // 14..17: detached '+' orb

uniform vec4 u_glassTint;     // 18..21: Dark #20242F@25%, Light #FFFFFF@45%
uniform vec4 u_borderColor;   // 22..25: Dark #FFFFFF@10%, Light #20242F@8%
uniform vec4 u_accentColor;   // 26..29: user accent for subtle secondary rim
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

// Smooth 2-ring 9-tap Gaussian blur (1 center + 4 inner + 4 outer rotated 45deg).
// Tight ring spacing with FilterQuality.low bilinear taps avoids ghost text.
vec3 smoothBlur9(vec2 fc, float radius) {
  vec3 c = sampleBackdrop(fc).rgb;
  if (radius < 0.35) return c;
  float rIn = radius * 0.38;
  float rOut = radius * 0.82;
  vec3 inner =
      sampleBackdrop(fc + vec2( rIn,  0.0)).rgb +
      sampleBackdrop(fc + vec2(-rIn,  0.0)).rgb +
      sampleBackdrop(fc + vec2( 0.0,  rIn)).rgb +
      sampleBackdrop(fc + vec2( 0.0, -rIn)).rgb;
  vec3 outer =
      sampleBackdrop(fc + vec2( rOut * 0.7071,  rOut * 0.7071)).rgb +
      sampleBackdrop(fc + vec2(-rOut * 0.7071,  rOut * 0.7071)).rgb +
      sampleBackdrop(fc + vec2( rOut * 0.7071, -rOut * 0.7071)).rgb +
      sampleBackdrop(fc + vec2(-rOut * 0.7071, -rOut * 0.7071)).rgb;
  return c * 0.24 + inner * 0.12 + outer * 0.07;
}

// 7-tap refracted frost + RGB chromatic dispersion (1 center + 4 diag + 2 R/B).
vec3 sampleRefractedGlass(vec2 baseCoord, vec2 n, float dispAmt, float frost) {
  vec3 c0 = sampleBackdrop(baseCoord).rgb;
  float f = max(frost, 0.5);
  vec3 h = sampleBackdrop(baseCoord + vec2( f,  f * 0.72)).rgb +
           sampleBackdrop(baseCoord + vec2(-f,  f * 0.72)).rgb +
           sampleBackdrop(baseCoord + vec2( f, -f * 0.72)).rgb +
           sampleBackdrop(baseCoord + vec2(-f, -f * 0.72)).rgb;
  vec3 frosted = c0 * 0.36 + h * 0.16;
  if (dispAmt <= 0.1) return frosted;
  float rCh = sampleBackdrop(baseCoord - n * dispAmt).r;
  float bCh = sampleBackdrop(baseCoord + n * dispAmt).b;
  float chromaMix = mix(0.28, 0.45, u_isDark);
  return vec3(
    mix(frosted.r, rCh, chromaMix),
    frosted.g,
    mix(frosted.b, bCh, chromaMix)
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
  float frostPx,
  float rimBoost,
  float borderBoost,
  float pr
) {
  vec2 halfSize = max(rect.zw * 0.5, vec2(1.0));
  vec2 p = fc - (rect.xy + halfSize);
  vec2 n = capsuleNormal(fc, rect);

  float edgeDist = max(-d, 0.0);
  float effDepth = max(min(depthPx, min(halfSize.x, halfSize.y) * 0.85), 1.0);
  float t = clamp(1.0 - edgeDist / effDepth, 0.0, 1.0);
  // Keep optical bending concentrated in the curved glass bevel so text in the
  // center stays legible while edges bend with full Figma refraction (20.3dp).
  float slope = pow(max(t, 0.0001), 3.0);
  float dispSlope = pow(max(t, 0.0001), 4.2);

  float minHalf = max(min(halfSize.x, halfSize.y), 1.0);
  // Splay = 0 -> exact LiquidGlass.kt factor (0.04 + 0.06 * 0.0 = 0.04).
  vec2 disp = -n * (slope * refractPx) - (p / minHalf) * (refractPx * 0.04);
  float themeDisp = dispPx * mix(0.45, 1.0, u_isDark);
  vec3 refracted = sampleRefractedGlass(fc + disp, n, dispSlope * themeDisp, frostPx);

  vec3 glass = mix(refracted, tint.rgb, tint.a);

  // Inner shadow: Figma x0 y2 blur8 spread0 white@20% (LiquidGlass.kt * 0.65).
  float dShift = sdCapsule(fc - vec2(0.0, 2.0 * pr), rect);
  float shadowFade = smoothstep(-max(8.0 * pr, 1.0), 0.0, dShift);
  glass = mix(glass, vec3(1.0), shadowFade * 0.20 * 0.65);

  // Directional -45deg specular rim + hairline glass border.
  vec2 lightDir = vec2(-0.7071, -0.7071);
  float ndotl = dot(n, lightDir);
  float topLeftSpec = pow(max(ndotl, 0.0001), 2.5);
  float bottomRightSpec = pow(max(-ndotl, 0.0001), 3.1);

  float rimWidth = 1.05 * pr;
  float outerRim = smoothstep(rimWidth + 0.75 * pr, 0.0, edgeDist);
  float innerBevel = pow(max(t, 0.0001), 3.3);
  float themeRimScale = mix(0.68, 1.0, u_isDark) * rimBoost;
  float lightIntensity = 0.80;

  vec3 secondaryRim = mix(vec3(1.0), u_accentColor.rgb, u_isDark * 0.35);
  vec3 rimCol =
      vec3(1.0) * (outerRim * (0.14 + 0.74 * topLeftSpec) * lightIntensity * themeRimScale) +
      secondaryRim * (outerRim * 0.38 * bottomRightSpec * lightIntensity * themeRimScale);
  vec3 bevelCol =
      vec3(1.0) * (innerBevel * (0.02 + 0.09 * topLeftSpec) * lightIntensity * themeRimScale);

  // Hairline glass border token (Dark white@10%, Light #20242F@8%; boosted on active lens).
  float borderMask = smoothstep(1.20 * pr, 0.0, edgeDist);
  glass = mix(glass, u_borderColor.rgb, borderMask * clamp(u_borderColor.a * borderBoost, 0.0, 0.35));

  return clamp(glass + rimCol + bevelCol, 0.0, 1.0);
}

void main() {
  float pr = max(u_pixelRatio, 1.0);
  vec2 fc = FlutterFragCoord().xy;

  // Impeller Vulkan binds the full render-target backdrop (u_size == screen)
  // and passes screen-space FlutterFragCoord(). If a backend ever crops
  // u_texture to the ClipRect, shift rects into clip-local coordinates.
  vec2 originShift = (u_size.y < u_stripRect.y + u_stripRect.w * 0.5)
      ? u_stripRect.xy
      : vec2(0.0);
  vec4 stripRect = vec4(u_stripRect.xy - originShift, u_stripRect.zw);
  vec4 outerRect = vec4(u_outerRect.xy - originShift, u_outerRect.zw);
  vec4 activeRect = vec4(u_activeRect.xy - originShift, u_activeRect.zw);
  vec4 addRect = vec4(u_addRect.xy - originShift, u_addRect.zw);
  vec2 localFc = fc - stripRect.xy;

  float dOuter = outerRect.z > 0.5 ? sdCapsule(fc, outerRect) : 1e5;
  float dAdd = addRect.z > 0.5 ? sdCapsule(fc, addRect) : 1e5;
  float dGlass = min(dOuter, dAdd);

  vec4 outColor;

  // Early-out outside all glass surfaces: progressive footer blur 0 -> 10dp
  // (sigma ~5dp) starting at pill top + analytic Figma drop shadow (y=8, blur=20).
  if (dGlass > 0.85 * pr) {
    float rampH = max(stripRect.w - u_topFeather, 1.0);
    float tY = clamp((localFc.y - u_topFeather) / rampH, 0.0, 1.0);
    float footerBlur = 5.2 * pr * (tY * tY);

    vec2 shCoord = fc - vec2(0.0, 8.0 * pr);
    float dShOuter = outerRect.z > 0.5 ? sdCapsule(shCoord, outerRect) : 1e5;
    float dShAdd = addRect.z > 0.5 ? sdCapsule(shCoord, addRect) : 1e5;
    float dShadow = min(dShOuter, dShAdd);

    if (footerBlur < 0.35 && dShadow > 20.0 * pr) {
      outColor = sampleBackdrop(fc);
    } else {
      vec3 bg = smoothBlur9(fc, footerBlur);
      float shadowAlpha = 0.25 * (1.0 - smoothstep(-2.0 * pr, 20.0 * pr, dShadow));
      bg = mix(bg, vec3(0.0), shadowAlpha);
      outColor = vec4(bg, 1.0);
    }
  } else {
    // Inside clear elastic active glass lens (layered cleanly over outer pill
    // without double-refraction; samples the shared backdrop directly).
    float dActive = activeRect.z > 0.5 ? sdCapsule(fc, activeRect) : 1e5;
    if (dActive < 0.75 * pr && dOuter < 0.75 * pr) {
      vec4 activeTint = u_isDark > 0.5
          ? vec4(1.0, 1.0, 1.0, 0.09)
          : vec4(0.94, 0.96, 1.0, 0.34);
      float stretchBoost = clamp(u_dragStretch, 0.0, 1.0);
      // Exact Figma glass/pill conversion (LiquidGlass.kt):
      // depth=20dp, refraction=70%->20.3dp, dispersion=45%->3.24dp, frost=4dp->2.88dp.
      vec3 lensCol = shadeGlass(
        fc,
        activeRect,
        dActive,
        activeTint,
        (20.0 + 2.0 * stretchBoost) * pr,
        (20.3 + 3.5 * stretchBoost) * pr,
        (3.24 + 0.7 * stretchBoost) * pr,
        2.60 * pr,
        1.15,
        1.75,
        pr
      );
      if (dActive > -0.75 * pr) {
        float aa = smoothstep(0.75 * pr, -0.75 * pr, dActive);
        vec3 outerEdge = mix(sampleBackdrop(fc).rgb, u_glassTint.rgb, u_glassTint.a);
        outColor = vec4(mix(outerEdge, lensCol, aa), 1.0);
      } else {
        outColor = vec4(lensCol, 1.0);
      }
    } else {
      // Outer nav pill or detached '+' orb: exact Figma glass/pill params.
      bool isAdd = dAdd < dOuter;
      vec4 rect = isAdd ? addRect : outerRect;
      float d = isAdd ? dAdd : dOuter;
      vec3 pillCol = shadeGlass(
        fc,
        rect,
        d,
        u_glassTint,
        20.0 * pr,
        20.3 * pr,
        3.24 * pr,
        2.88 * pr,
        1.0,
        1.0,
        pr
      );

      if (d > -0.75 * pr) {
        float aa = smoothstep(0.75 * pr, -0.75 * pr, d);
        vec3 bg = sampleBackdrop(fc).rgb;
        outColor = vec4(mix(bg, pillCol, aa), 1.0);
      } else {
        outColor = vec4(pillCol, 1.0);
      }
    }
  }

  fragColor = outColor;
}
