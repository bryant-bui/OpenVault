#version 460 core
#include <flutter/runtime_effect.glsl>

// Single-pass Liquid Glass footer strip shader (Route A prototype) aligned
// with Figma 11:3093 (Frame 65 + glass/pill + Shadow/Footer Blur):
// - Progressive footer blur 0 -> 10dp across strip height (5 taps outside pills)
// - Analytic Figma drop shadow (offsetY 8dp, blur 20dp, black @ 25%) outside glass
// - Outer nav pill + clear elastic active lens + detached '+' orb in ONE pass
// - Hardware bilinear sampling (FilterQuality.low), early-out, <= 8 taps/pixel

uniform vec2 u_size;          // 0..1: engine-injected ClipRect strip size (px)
uniform sampler2D u_texture;  // 0: engine-injected strip backdrop texture

// Strip-local physical px rects: (left, top, width, height); width <= 0 disables.
uniform vec4 u_outerRect;     // 2..5
uniform vec4 u_activeRect;    // 6..9
uniform vec4 u_addRect;       // 10..13

uniform vec4 u_glassTint;     // 14..17: Dark #20242F@25%, Light #FFFFFF@45%
uniform vec4 u_borderColor;   // 18..21: Dark #FFFFFF@10%, Light #20242F@8%
uniform vec4 u_accentColor;   // 22..25: user accent for subtle secondary rim
uniform float u_pixelRatio;   // 26
uniform float u_isDark;       // 27: 1.0 dark, 0.0 light
uniform float u_dragStretch;  // 28: 0.0..1.0 elastic scrub boost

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

// 5-tap progressive footer blur (leverages FilterQuality.low bilinear taps).
vec3 progressiveBlur(vec2 fc, float radius) {
  vec3 c = sampleBackdrop(fc).rgb;
  if (radius < 0.35) return c;
  float r1 = radius * 0.62;
  vec3 sum = c * 0.32;
  sum += sampleBackdrop(fc + vec2( r1,  r1 * 0.65)).rgb * 0.17;
  sum += sampleBackdrop(fc + vec2(-r1,  r1 * 0.65)).rgb * 0.17;
  sum += sampleBackdrop(fc + vec2( r1, -r1 * 0.65)).rgb * 0.17;
  sum += sampleBackdrop(fc + vec2(-r1, -r1 * 0.65)).rgb * 0.17;
  return sum;
}

// 7-tap refracted frost + RGB chromatic dispersion (1 center + 2 R/B + 4 diag).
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
  return vec3(
    mix(frosted.r, rCh, 0.65),
    frosted.g,
    mix(frosted.b, bCh, 0.65)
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
  float pr
) {
  vec2 halfSize = max(rect.zw * 0.5, vec2(1.0));
  vec2 p = fc - (rect.xy + halfSize);
  vec2 n = capsuleNormal(fc, rect);

  float edgeDist = max(-d, 0.0);
  float effDepth = max(min(depthPx, min(halfSize.x, halfSize.y) * 0.85), 1.0);
  float t = clamp(1.0 - edgeDist / effDepth, 0.0, 1.0);
  float slope = pow(max(t, 0.0001), 2.15);

  float minHalf = max(min(halfSize.x, halfSize.y), 1.0);
  vec2 disp = -n * (slope * refractPx) - (p / minHalf) * (refractPx * 0.04);
  vec3 refracted = sampleRefractedGlass(fc + disp, n, slope * dispPx, frostPx);

  vec3 glass = mix(refracted, tint.rgb, tint.a);

  // Inner top gloss: Figma white @ 20%, offsetY 2dp, blur 8dp.
  float dShift = sdCapsule(fc - vec2(0.0, 2.0 * pr), rect);
  float shadowFade = smoothstep(-max(8.0 * pr, 1.0), 0.0, dShift);
  glass = mix(glass, vec3(1.0), shadowFade * mix(0.14, 0.18, u_isDark));

  // Directional -45deg specular rim + hairline glass border.
  vec2 lightDir = vec2(-0.7071, -0.7071);
  float ndotl = dot(n, lightDir);
  float topLeftSpec = pow(max(ndotl, 0.0001), 2.5);
  float bottomRightSpec = pow(max(-ndotl, 0.0001), 3.1);

  float rimWidth = 1.05 * pr;
  float outerRim = smoothstep(rimWidth + 0.75 * pr, 0.0, edgeDist);
  float innerBevel = pow(max(t, 0.0001), 3.3);
  float themeRimScale = mix(0.62, 1.0, u_isDark) * rimBoost;
  float lightIntensity = 0.80;

  vec3 secondaryRim = mix(vec3(1.0), u_accentColor.rgb, u_isDark * 0.35);
  vec3 rimCol =
      vec3(1.0) * (outerRim * (0.14 + 0.72 * topLeftSpec) * lightIntensity * themeRimScale) +
      secondaryRim * (outerRim * 0.36 * bottomRightSpec * lightIntensity * themeRimScale);
  vec3 bevelCol =
      vec3(1.0) * (innerBevel * (0.02 + 0.09 * topLeftSpec) * lightIntensity * themeRimScale);

  // Hairline glass border token (Dark white@10%, Light #20242F@8%).
  float borderMask = smoothstep(1.15 * pr, 0.0, edgeDist);
  glass = mix(glass, u_borderColor.rgb, borderMask * u_borderColor.a);

  return clamp(glass + rimCol + bevelCol, 0.0, 1.0);
}

void main() {
  float pr = max(u_pixelRatio, 1.0);
  vec2 fc = FlutterFragCoord().xy;

  float dOuter = u_outerRect.z > 0.5 ? sdCapsule(fc, u_outerRect) : 1e5;
  float dAdd = u_addRect.z > 0.5 ? sdCapsule(fc, u_addRect) : 1e5;
  float dGlass = min(dOuter, dAdd);

  vec4 outColor;

  // Early-out outside all glass surfaces: progressive footer blur 0 -> 10dp
  // plus analytic Figma drop shadow (offsetY 8dp, blur 20dp, black @ 25%).
  if (dGlass > 0.85 * pr) {
    float tY = clamp(fc.y / max(u_size.y, 1.0), 0.0, 1.0);
    float footerBlur = 10.0 * pr * (tY * tY);

    vec2 shCoord = fc - vec2(0.0, 8.0 * pr);
    float dShOuter = u_outerRect.z > 0.5 ? sdCapsule(shCoord, u_outerRect) : 1e5;
    float dShAdd = u_addRect.z > 0.5 ? sdCapsule(shCoord, u_addRect) : 1e5;
    float dShadow = min(dShOuter, dShAdd);

    if (footerBlur < 0.35 && dShadow > 20.0 * pr) {
      outColor = sampleBackdrop(fc);
    } else {
      vec3 bg = progressiveBlur(fc, footerBlur);
      float shadowAlpha = 0.25 * (1.0 - smoothstep(-2.0 * pr, 20.0 * pr, dShadow));
      bg = mix(bg, vec3(0.0), shadowAlpha);
      outColor = vec4(bg, 1.0);
    }
  } else {
    // Inside active clear glass lens (layered cleanly over outer pill without
    // double-refraction; samples the shared strip backdrop directly).
    float dActive = u_activeRect.z > 0.5 ? sdCapsule(fc, u_activeRect) : 1e5;
    if (dActive < 0.75 * pr && dOuter < 0.75 * pr) {
      vec4 activeTint = u_isDark > 0.5
          ? vec4(1.0, 1.0, 1.0, 0.06)
          : vec4(1.0, 1.0, 1.0, 0.24);
      float stretchBoost = clamp(u_dragStretch, 0.0, 1.0);
      vec3 lensCol = shadeGlass(
        fc,
        u_activeRect,
        dActive,
        activeTint,
        (16.0 + 3.0 * stretchBoost) * pr,
        (14.0 + 4.0 * stretchBoost) * pr,
        (2.4 + 0.8 * stretchBoost) * pr,
        2.2 * pr,
        1.08,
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
      // Outer nav pill or detached '+' orb (Figma glass/pill).
      bool isAdd = dAdd < dOuter;
      vec4 rect = isAdd ? u_addRect : u_outerRect;
      float d = isAdd ? dAdd : dOuter;
      vec3 pillCol = shadeGlass(
        fc,
        rect,
        d,
        u_glassTint,
        20.0 * pr,
        16.0 * pr,
        2.4 * pr,
        3.0 * pr,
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
