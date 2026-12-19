#version 460 core
#include <flutter/runtime_effect.glsl>

// Port of legacy main-branch LiquidGlass.kt GlassStyle.PILL +
// LIQUID_GLASS_REFRACT_AGSL (bryant-bui/OpenVault @ main).
// Legacy scaling (buildLiquidGlassRenderEffect):
//   depth      = 20dp
//   refraction = 70/100 * depth * 1.45  = 20.3dp
//   dispersion = 45/100 * depth * 0.36  = 3.24dp
//   frost      = 4dp * 0.72             = 2.88dp blur, applied BEFORE refraction
//   rim        = 1.05dp, light -45deg @ 80%
//   inner      = white @20%, offsetY 2dp, blur 8dp
// Using the raw 70/45 numbers as dp (previous attempt) caused the
// rainbow distortion Bùi saw on device.

uniform vec2 u_size;
uniform vec4 u_rect;
uniform sampler2D u_texture;
uniform vec4 u_tint;
uniform vec4 u_accent;
uniform float u_pixelRatio;
uniform float u_isDark;

out vec4 fragColor;

float sdRoundedBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r);
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec4 sampleBackdrop(vec2 coord) {
  vec2 uv = clamp(coord, vec2(1.0), max(u_size - vec2(1.0), vec2(1.0))) / u_size;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(u_texture, uv);
}

// Frost blur (legacy chain: blur first, then refract). 9-tap poisson.
vec3 frosted(vec2 coord, float radius) {
  if (radius < 0.5) return sampleBackdrop(coord).rgb;
  vec3 sum = sampleBackdrop(coord).rgb * 0.25;
  float w = 0.25;
  vec2 offs[8];
  offs[0] = vec2(0.94, 0.34);
  offs[1] = vec2(-0.94, 0.34);
  offs[2] = vec2(0.34, 0.94);
  offs[3] = vec2(-0.34, -0.94);
  offs[4] = vec2(0.71, -0.71);
  offs[5] = vec2(-0.71, 0.71);
  offs[6] = vec2(0.0, 1.0);
  offs[7] = vec2(0.0, -1.0);
  for (int i = 0; i < 8; i++) {
    float wi = 0.09375;
    sum += sampleBackdrop(coord + offs[i] * radius).rgb * wi;
    w += wi;
  }
  return sum / w;
}

void main() {
  float pr = max(u_pixelRatio, 1.0);
  vec2 fragCoord = FlutterFragCoord().xy;
  // Backdrop region extends 30dp beyond the pill on every side
  // (see _LegacyNavSurface) so refraction samples real content
  // outside the pill, like legacy Compose sampling the full
  // content layer. u_rect = pill rect inside that region (px).
  vec2 halfSize = max(u_rect.zw * 0.5, vec2(1.0));
  vec2 p = fragCoord - (u_rect.xy + halfSize);
  float radius = min(halfSize.x, halfSize.y);

  float d = sdRoundedBox(p, halfSize, radius);
  float dx = sdRoundedBox(p + vec2(1.0, 0.0), halfSize, radius) -
             sdRoundedBox(p - vec2(1.0, 0.0), halfSize, radius);
  float dy = sdRoundedBox(p + vec2(0.0, 1.0), halfSize, radius) -
             sdRoundedBox(p - vec2(0.0, 1.0), halfSize, radius);
  vec2 grad = vec2(dx, dy);
  float gradLen = length(grad);
  vec2 n = gradLen > 0.0001 ? grad / gradLen : vec2(0.0, -1.0);

  // With the extended backdrop region the sample point stays
  // inside real content, so near-legacy strength is safe again
  // (slightly under legacy 20.3/3.24 to avoid a harsh bend).
  float depth = 18.0 * pr;
  float refraction = 15.0 * pr;
  float dispersion = 2.0 * pr;
  float frost = 3.2 * pr;
  float rimWidth = 1.05 * pr;
  float lightIntensity = 0.8;
  // lightDirVector(-45deg): angle-90 = -135deg
  vec2 lightDir = vec2(-0.7071, -0.7071);

  float edgeDist = max(-d, 0.0);
  float effDepth = max(min(depth, min(halfSize.x, halfSize.y) * 0.85), 1.0);
  float t = clamp(1.0 - edgeDist / effDepth, 0.0, 1.0);
  float slope = pow(max(t, 0.0001), 2.3);

  vec2 disp = -n * (slope * refraction);

  float dispAmt = slope * dispersion;
  vec3 refracted = vec3(
    frosted(fragCoord + disp - n * dispAmt, frost).r,
    frosted(fragCoord + disp, frost).g,
    frosted(fragCoord + disp + n * dispAmt, frost).b
  );

  vec3 glass = mix(refracted, u_tint.rgb, u_tint.a);

  // Inner shadow: white @20%, offsetY 2dp, blur 8dp.
  float dShift = sdRoundedBox(p - vec2(0.0, 2.0 * pr), halfSize, radius);
  float shadowFade = smoothstep(-max(8.0 * pr, 1.0), 0.0, dShift);
  glass = mix(glass, vec3(1.0), shadowFade * 0.16);

  float ndotl = dot(n, lightDir);
  float topLeftSpec = pow(max(ndotl, 0.0001), 2.5);
  float bottomRightSpec = pow(max(-ndotl, 0.0001), 3.1);
  float outerRim = smoothstep(rimWidth + 0.75 * pr, 0.0, edgeDist);
  float innerBevel = pow(max(t, 0.0001), 3.3);
  float themeRimScale = mix(0.62, 1.0, u_isDark);

  vec3 secondaryRimColor = mix(vec3(1.0), u_accent.rgb, u_isDark * 0.45);
  vec3 rimCol = vec3(1.0) * (outerRim * (0.08 + 0.45 * topLeftSpec) * lightIntensity * themeRimScale) +
                secondaryRimColor * (outerRim * 0.22 * bottomRightSpec * lightIntensity * themeRimScale);
  vec3 bevelCol = vec3(1.0) * (innerBevel * (0.01 + 0.06 * topLeftSpec) * lightIntensity * themeRimScale);

  // Transparent outside the pill so the extended backdrop
  // region leaves surrounding content untouched.
  float alpha = smoothstep(0.75 * pr, -0.75 * pr, d);
  fragColor = vec4(clamp(glass + rimCol + bevelCol, 0.0, 1.0) * alpha, alpha);
}
