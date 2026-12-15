#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform vec4 uCornerRadii;
uniform vec2 uLightDir;
uniform float uLightIntensity;
uniform float uDepth;
uniform vec4 uTintColor;
uniform vec4 uAccentColor;
uniform vec4 uInnerShadowColor;
uniform vec2 uInnerShadowOffset;
uniform float uInnerShadowBlur;
uniform float uIsDark;
uniform float uRimWidth;

out vec4 fragColor;

float sdRoundedBox(vec2 p, vec2 b, vec4 r) {
    vec2 topBottom = (p.x >= 0.0) ? vec2(r.y, r.z) : vec2(r.x, r.w);
    float rad = (p.y < 0.0) ? topBottom.x : topBottom.y;
    vec2 q = abs(p) - b + vec2(rad);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rad;
}

void main() {
    vec2 fragCoord = FlutterFragCoord().xy;
    vec2 halfSize = max(uResolution * 0.5, vec2(1.0));
    vec2 p = fragCoord - halfSize;

    float d = sdRoundedBox(p, halfSize, uCornerRadii);
    if (d > 1.0) {
        fragColor = vec4(0.0);
        return;
    }

    float dx = sdRoundedBox(p + vec2(1.0, 0.0), halfSize, uCornerRadii) -
               sdRoundedBox(p - vec2(1.0, 0.0), halfSize, uCornerRadii);
    float dy = sdRoundedBox(p + vec2(0.0, 1.0), halfSize, uCornerRadii) -
               sdRoundedBox(p - vec2(0.0, 1.0), halfSize, uCornerRadii);
    vec2 grad = vec2(dx, dy);
    float gradLen = length(grad);
    vec2 n = (gradLen > 0.0001) ? (grad / gradLen) : vec2(0.0, -1.0);

    float edgeDist = max(-d, 0.0);
    float effDepth = max(min(uDepth, min(halfSize.x, halfSize.y) * 0.85), 1.0);
    float t = clamp(1.0 - edgeDist / effDepth, 0.0, 1.0);

    vec3 bodyRgb = uTintColor.rgb;
    float bodyA = uTintColor.a;
    if (uInnerShadowColor.a > 0.001) {
        float dShift = sdRoundedBox(p - uInnerShadowOffset, halfSize, uCornerRadii);
        float shadowFade = smoothstep(-max(uInnerShadowBlur, 1.0), 0.0, dShift);
        bodyRgb = mix(bodyRgb, uInnerShadowColor.rgb, shadowFade * uInnerShadowColor.a * 0.55);
    }

    float ndotl = dot(n, uLightDir);
    float topLeftSpec = pow(max(ndotl, 0.0001), 2.5);
    float bottomRightSpec = pow(max(-ndotl, 0.0001), 3.1);

    float outerRim = smoothstep(uRimWidth + 0.75, 0.0, edgeDist);
    float innerBevel = pow(max(t, 0.0001), 3.2);
    float themeRimScale = mix(0.62, 1.0, uIsDark);

    vec3 secondaryRimColor = mix(vec3(1.0), uAccentColor.rgb, uIsDark * 0.45);
    vec3 specRgb =
        vec3(1.0) * (outerRim * (0.14 + 0.78 * topLeftSpec) * uLightIntensity * themeRimScale) +
        secondaryRimColor * (outerRim * 0.40 * bottomRightSpec * uLightIntensity * themeRimScale) +
        vec3(1.0) * (innerBevel * (0.03 + 0.11 * topLeftSpec) * uLightIntensity * themeRimScale);

    float specPeak = max(specRgb.r, max(specRgb.g, specRgb.b));
    float outA = clamp(max(bodyA, specPeak), 0.0, 1.0);
    vec3 premulRgb = clamp(bodyRgb * bodyA + specRgb * (1.0 - bodyA * 0.2), vec3(0.0), vec3(outA));
    fragColor = vec4(premulRgb, outA);
}
