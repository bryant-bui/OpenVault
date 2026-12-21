#version 460 core
#include <flutter/runtime_effect.glsl>

// Single-pass Liquid Glass footer strip shader (Route A):
// - Auto-aligns screen-space vs cropped-clip FlutterFragCoord() using u_stripRect
// - Progressive footer blur 0 -> 10dp (2-ring 9-tap Gaussian, zero ghosting)
// - NO nav drop shadow (user override); natural inner gloss + smooth anti-aliased rim
// - Pre-filtered 9-tap refracted frost + soft chromatic bevel (zero jaggedness/rainbow)
// - Clear sculpted active lens (distinct in Light Mode, preserved Dark Mode look)

// Internal comparison toggle (no user setting): 0.0 disables footer
// progressive blur outside the glass pills; set to 1.0 to re-enable 0->10dp blur.
const float kFooterBlurScale = 0.0;

uniform vec2 u_size;          // 0..1: engine-injected backdrop texture size (px)
uniform sampler2D u_texture;  // 0: engine-injected backdrop texture

// Screen-space physical px rects: (left, top, width, height); width <= 0 disables.
uniform vec4 u_stripRect;     // 2..5: footer ClipRect bounds in screen px
uniform vec4 u_outerRect;     // 6..9: outer nav pill
uniform vec4 u_activeRect;    // 10..13: elastic sliding active lens
uniform vec4 u_addRect;       // 14..17: detached '+' orb

uniform vec4 u_glassTint;     // 18..21: Dark #20242F@25%, Light #FFFFFF@45%
uniform vec4 u_borderColor;   // 22..25: Dark #FFFFFF@10%, Light #20242F@8%
uniform vec4 u_accentColor;   // 26..29: user accent for active lens tint & subtle rim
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

// Pre-filtered 9-tap refracted frost + soft chromatic dispersion (1 center +
// 4 diagonal frost + 2 pre-filtered R + 2 pre-filtered B). Every channel is
// softly filtered so curved edges never alias or split into sharp rainbows.
vec3 sampleRefractedGlass(vec2 baseCoord, vec2 n, float dispAmt, float frost) {
  vec3 c0 = sampleBackdrop(baseCoord).rgb;
  float f = max(frost, 0.75);
  vec2 ortho = vec2(-n.y, n.x);
  vec3 h = sampleBackdrop(baseCoord + vec2( f,  f * 0.78)).rgb +
           sampleBackdrop(baseCoord + vec2(-f,  f * 0.78)).rgb +
           sampleBackdrop(baseCoord + vec2( f, -f * 0.78)).rgb +
           sampleBackdrop(baseCoord + vec2(-f, -f * 0.78)).rgb;
  vec3 frosted = c0 * 0.32 + h * 0.17;
  if (dispAmt <= 0.20) return frosted;

  float sf = f * 0.62;
  vec2 rBase = baseCoord - n * dispAmt;
  vec2 bBase = baseCoord + n * dispAmt;
  float rSoft = 0.5 * (
    sampleBackdrop(rBase + ortho * sf).r +
    sampleBackdrop(rBase - ortho * sf).r
  );
  float bSoft = 0.5 * (
    sampleBackdrop(bBase + ortho * sf).b +
    sampleBackdrop(bBase - ortho * sf).b
  );
  float chromaMix = mix(0.22, 0.42, u_isDark);
  return vec3(
    mix(frosted.r, rSoft, chromaMix),
    frosted.g,
    mix(frosted.b, bSoft, chromaMix)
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
  float innerGlossScale,
  float pr
) {
  vec2 halfSize = max(rect.zw * 0.5, vec2(1.0));
  vec2 p = fc - (rect.xy + halfSize);
  vec2 n = capsuleNormal(fc, rect);

  float edgeDist = max(-d, 0.0);
  float effDepth = max(min(depthPx, min(halfSize.x, halfSize.y) * 0.85), 1.0);
  float t = clamp(1.0 - edgeDist / effDepth, 0.0, 1.0);
  // Smooth cubic-quartic bevel profile avoids Nyquist pixel folding at corners.
  float slope = pow(max(t, 0.0001), 3.3);
  float dispSlope = pow(max(t, 0.0001), 4.4);

  float minHalf = max(min(halfSize.x, halfSize.y), 1.0);
  // Splay = 0 -> exact LiquidGlass.kt factor (0.04).
  vec2 disp = -n * (slope * refractPx) - (p / minHalf) * (refractPx * 0.035);
  // Widen frost slightly in high-slope bevel to pre-filter refraction minification.
  float adaptiveFrost = frostPx + slope * 1.45 * pr;
  float themeDisp = dispPx * mix(0.35, 0.85, u_isDark);
  vec3 refracted = sampleRefractedGlass(fc + disp, n, dispSlope * themeDisp, adaptiveFrost);

  vec3 glass = mix(refracted, tint.rgb, tint.a);

  // Natural inner top gloss (Figma x0 y2 blur8 white@20% * 0.65).
  float dShift = sdCapsule(fc - vec2(0.0, 2.0 * pr), rect);
  float shadowFade = smoothstep(-max(8.0 * pr, 1.0), 0.0, dShift);
  glass = mix(glass, vec3(1.0), shadowFade * 0.20 * 0.65 * innerGlossScale);

  // Smooth bell-shaped -45deg specular rim: fades cleanly to 0 at edgeDist=0
  // so curved corners stay silky anti-aliased instead of stair-stepping.
  vec2 lightDir = vec2(-0.7071, -0.7071);
  float ndotl = dot(n, lightDir);
  float topLeftSpec = pow(max(ndotl, 0.0001), 2.5);
  float bottomRightSpec = pow(max(-ndotl, 0.0001), 3.1);

  float rimWidth = 1.05 * pr;
  float outerRim =
      smoothstep(0.0, 0.55 * pr, edgeDist) *
      smoothstep(rimWidth + 1.25 * pr, 0.35 * pr, edgeDist);
  float innerBevel = pow(max(t, 0.0001), 3.4);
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
      smoothstep(1.45 * pr, 0.30 * pr, edgeDist);
  glass = mix(glass, u_borderColor.rgb, borderMask * clamp(u_borderColor.a * borderBoost, 0.0, 0.32));

  return clamp(glass + rimCol + bevelCol, 0.0, 1.0);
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
  vec2 localFc = fc - stripRect.xy;

  float dOuter = outerRect.z > 0.5 ? sdCapsule(fc, outerRect) : 1e5;
  float dAdd = addRect.z > 0.5 ? sdCapsule(fc, addRect) : 1e5;
  float dGlass = min(dOuter, dAdd);

  float rampH = max(stripRect.w - u_topFeather, 1.0);
  float tY = clamp((localFc.y - u_topFeather) / rampH, 0.0, 1.0);
  float footerBlur = 5.2 * pr * (tY * tY) * kFooterBlurScale;

  vec4 outColor;

  // Early-out outside all glass surfaces: progressive footer blur 0 -> 10dp,
  // zero nav drop shadow.
  if (dGlass > 0.85) {
    if (footerBlur < 0.35) {
      outColor = sampleBackdrop(fc);
    } else {
      outColor = vec4(smoothBlur9(fc, footerBlur), 1.0);
    }
  } else {
    float dActive = activeRect.z > 0.5 ? sdCapsule(fc, activeRect) : 1e5;
    if (dActive < 0.85 && dOuter < 0.85) {
      // Clear elastic active glass lens:
      // - Dark Mode: preserved clear crystal sheen (white@9%)
      // - Light Mode: clearly distinguishable luminous clear glass with subtle
      //   user-accent tint + crisp sculpted border so it never sinks into white cards.
      vec3 lightLensRgb = mix(vec3(1.0), u_accentColor.rgb, 0.16);
      vec4 activeTint = u_isDark > 0.5
          ? vec4(1.0, 1.0, 1.0, 0.09)
          : vec4(lightLensRgb, 0.44);
      float stretchBoost = clamp(u_dragStretch, 0.0, 1.0);
      vec3 lensCol = shadeGlass(
        fc,
        activeRect,
        dActive,
        activeTint,
        (20.0 + 2.0 * stretchBoost) * pr,
        (17.5 + 3.0 * stretchBoost) * pr,
        (2.8 + 0.6 * stretchBoost) * pr,
        2.75 * pr,
        mix(1.22, 1.12, u_isDark),
        mix(2.6, 1.4, u_isDark),
        mix(1.35, 1.0, u_isDark),
        pr
      );
      if (dActive > -0.85) {
        float aa = smoothstep(0.75, -0.75, dActive);
        vec3 outerEdge = mix(sampleBackdrop(fc).rgb, u_glassTint.rgb, u_glassTint.a);
        outColor = vec4(mix(outerEdge, lensCol, aa), 1.0);
      } else {
        outColor = vec4(lensCol, 1.0);
      }
    } else {
      // Outer nav pill or detached '+' orb (Figma glass/pill, no drop shadow).
      bool isAdd = dAdd < dOuter;
      vec4 rect = isAdd ? addRect : outerRect;
      float d = isAdd ? dAdd : dOuter;
      // Subtle neutral-cool frost on Light outer pill trough so the lifted
      // luminous active lens separates cleanly without losing transparency.
      vec4 outerTint = u_isDark > 0.5
          ? u_glassTint
          : vec4(0.94, 0.955, 0.98, 0.50);
      vec3 pillCol = shadeGlass(
        fc,
        rect,
        d,
        outerTint,
        20.0 * pr,
        17.5 * pr,
        2.8 * pr,
        2.88 * pr,
        1.0,
        mix(1.45, 1.0, u_isDark),
        1.0,
        pr
      );

      // On Light Mode only, add a tiny 3dp inner ambient lift ring around the
      // active capsule inside the outer pill trough (never outside the nav bar).
      if (!isAdd && u_isDark < 0.5 && activeRect.z > 0.5 && dActive > 0.0 && dActive < 4.5 * pr) {
        float liftRing = (1.0 - smoothstep(0.0, 4.5 * pr, dActive)) * 0.09;
        pillCol = mix(pillCol, vec3(0.08, 0.12, 0.24), liftRing);
      }

      if (d > -0.85) {
        float aa = smoothstep(0.75, -0.75, d);
        vec3 bg = footerBlur < 0.35
            ? sampleBackdrop(fc).rgb
            : smoothBlur9(fc, footerBlur);
        outColor = vec4(mix(bg, pillCol, aa), 1.0);
      } else {
        outColor = vec4(pillCol, 1.0);
      }
    }
  }

  fragColor = outColor;
}
