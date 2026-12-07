package io.openvault.app.ui.components

import android.graphics.BlurMaskFilter
import android.graphics.Paint as NativePaint
import android.graphics.Path as NativePath
import android.graphics.RectF as NativeRectF
import android.graphics.RenderEffect as AndroidRenderEffect
import android.graphics.RuntimeShader
import android.graphics.Shader as AndroidShader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CornerBasedShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RenderEffect as ComposeRenderEffect
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import io.openvault.app.ui.theme.LocalOpenVaultColors
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/**
 * Shared offscreen [GraphicsLayer] and its root-space top-left coordinate so child
 * [OnePassGlassSurface] instances and [OpenVaultFooterBlurScrim] can sample whatever
 * is drawn behind them without triggering recomposition on scroll.
 */
@Stable
class GlassBackdropState(
    val layer: GraphicsLayer,
    val originInRoot: MutableState<Offset>,
)

/** Ambient background layer (gradient + dot grid) captured by [OpenVaultAmbientBackdrop]. */
val LocalGlassBackdrop = staticCompositionLocalOf<GlassBackdropState?> { null }

/** Full scrolling tab content layer captured for floating overlays (Nav Pill, Footer Blur, Customize Sheet). */
val LocalGlassContentBackdrop = staticCompositionLocalOf<GlassBackdropState?> { null }

@Immutable
data class GlassShadowSpec(
    val offsetX: Dp,
    val offsetY: Dp,
    val blur: Dp,
    val spread: Dp,
    val color: Color,
    val showBehindTransparent: Boolean = true,
)

/**
 * Exact 1:1 Effect Styles mapped from Figma `glass/pill`, `glass/surface`, and `glass/sheet`.
 */
enum class GlassStyle(
    val lightAngleDeg: Float,
    val lightIntensityPct: Float,
    val refraction: Float,
    val depthDp: Dp,
    val dispersion: Float,
    val frostDp: Dp,
    val splay: Float,
    val rimWidthDp: Dp,
    val innerShadow: GlassShadowSpec?,
    val dropShadow: GlassShadowSpec?,
) {
    /** Figma Effect Style `glass/pill` */
    PILL(
        lightAngleDeg = -45f,
        lightIntensityPct = 80f,
        refraction = 70f,
        depthDp = 20.dp,
        dispersion = 45f,
        frostDp = 4.dp,
        splay = 0f,
        rimWidthDp = 1.05.dp,
        innerShadow = GlassShadowSpec(
            offsetX = 0.dp,
            offsetY = 2.dp,
            blur = 8.dp,
            spread = 0.dp,
            color = Color(0x33FFFFFF), // #FFFFFF @ 20%
        ),
        dropShadow = GlassShadowSpec(
            offsetX = 0.dp,
            offsetY = 8.dp,
            blur = 20.dp,
            spread = 0.dp,
            color = Color(0x40000000), // #000000 @ 25%
            showBehindTransparent = false,
        ),
    ),

    /** Figma Effect Style `glass/surface` */
    SURFACE(
        lightAngleDeg = -45f,
        lightIntensityPct = 60f,
        refraction = 45f,
        depthDp = 12.dp,
        dispersion = 10f,
        frostDp = 18.dp,
        splay = 0f,
        rimWidthDp = 1.0.dp,
        innerShadow = GlassShadowSpec(
            offsetX = 0.dp,
            offsetY = 1.dp,
            blur = 4.dp,
            spread = 0.dp,
            color = Color(0xFF141E42), // Primitive blue/950
        ),
        dropShadow = GlassShadowSpec(
            offsetX = 0.dp,
            offsetY = 6.dp,
            blur = 16.dp,
            spread = 0.dp,
            color = Color(0x33000000), // #000000 @ 20%
            showBehindTransparent = true,
        ),
    ),

    /** Figma Effect Style `glass/sheet` */
    SHEET(
        lightAngleDeg = -45f,
        lightIntensityPct = 50f,
        refraction = 30f,
        depthDp = 16.dp,
        dispersion = 0f,
        frostDp = 28.dp,
        splay = 0f,
        rimWidthDp = 1.0.dp,
        innerShadow = null,
        dropShadow = GlassShadowSpec(
            offsetX = 0.dp,
            offsetY = 12.dp,
            blur = 32.dp,
            spread = 0.dp,
            color = Color(0x66000000), // #000000 @ 40%
            showBehindTransparent = false,
        ),
    ),
}

private const val LIQUID_GLASS_REFRACT_AGSL = """
uniform shader content;
uniform float2 resolution;
uniform float4 cornerRadii;
uniform float2 lightDir;
uniform float lightIntensity;
uniform float refraction;
uniform float depth;
uniform float dispersion;
uniform float splay;
uniform float4 tintColor;
uniform float4 accentColor;
uniform float4 innerShadowColor;
uniform float2 innerShadowOffset;
uniform float innerShadowBlur;
uniform float isDark;
uniform float rimWidth;

float sdRoundedBox(float2 p, float2 b, float4 r) {
    float2 topBottom = (p.x >= 0.0) ? float2(r.y, r.z) : float2(r.x, r.w);
    float rad = (p.y < 0.0) ? topBottom.x : topBottom.y;
    float2 q = abs(p) - b + float2(rad);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rad;
}

half4 main(float2 fragCoord) {
    float2 halfSize = max(resolution * 0.5, float2(1.0));
    float2 p = fragCoord - halfSize;

    float d = sdRoundedBox(p, halfSize, cornerRadii);
    float dx = sdRoundedBox(p + float2(1.0, 0.0), halfSize, cornerRadii) -
               sdRoundedBox(p - float2(1.0, 0.0), halfSize, cornerRadii);
    float dy = sdRoundedBox(p + float2(0.0, 1.0), halfSize, cornerRadii) -
               sdRoundedBox(p - float2(0.0, 1.0), halfSize, cornerRadii);
    float2 grad = float2(dx, dy);
    float gradLen = length(grad);
    float2 n = (gradLen > 0.0001) ? (grad / gradLen) : float2(0.0, -1.0);

    float edgeDist = max(-d, 0.0);
    float effDepth = max(min(depth, min(halfSize.x, halfSize.y) * 0.85), 1.0);
    float t = clamp(1.0 - edgeDist / effDepth, 0.0, 1.0);
    float slope = pow(max(t, 0.0001), 2.15);

    float minHalf = max(min(halfSize.x, halfSize.y), 1.0);
    float2 disp = -n * (slope * refraction) - (p / minHalf) * (refraction * (0.04 + 0.06 * splay));

    float2 maxCoord = max(resolution - float2(1.0), float2(1.0));
    float2 uvG = clamp(fragCoord + disp, float2(1.0), maxCoord);
    float3 refracted;
    if (dispersion > 0.01) {
        float dispAmt = slope * dispersion;
        float2 uvR = clamp(fragCoord + disp - n * dispAmt, float2(1.0), maxCoord);
        float2 uvB = clamp(fragCoord + disp + n * dispAmt, float2(1.0), maxCoord);
        refracted = float3(
            content.eval(uvR).r,
            content.eval(uvG).g,
            content.eval(uvB).b
        );
    } else {
        refracted = content.eval(uvG).rgb;
    }

    float3 glass = mix(refracted, tintColor.rgb, tintColor.a);

    if (innerShadowColor.a > 0.001) {
        float dShift = sdRoundedBox(p - innerShadowOffset, halfSize, cornerRadii);
        float shadowFade = smoothstep(-max(innerShadowBlur, 1.0), 0.0, dShift);
        glass = mix(glass, innerShadowColor.rgb, shadowFade * innerShadowColor.a * 0.65);
    }

    float ndotl = dot(n, lightDir);
    float topLeftSpec = pow(max(ndotl, 0.0001), 2.5);
    float bottomRightSpec = pow(max(-ndotl, 0.0001), 3.1);

    float outerRim = smoothstep(rimWidth + 0.75, 0.0, edgeDist);
    float innerBevel = pow(max(t, 0.0001), 3.3);
    float themeRimScale = mix(0.62, 1.0, isDark);

    float3 secondaryRimColor = mix(float3(1.0), accentColor.rgb, isDark * 0.45);
    float3 rimCol = float3(1.0) * (outerRim * (0.14 + 0.78 * topLeftSpec) * lightIntensity * themeRimScale) +
                    secondaryRimColor * (outerRim * 0.40 * bottomRightSpec * lightIntensity * themeRimScale);

    float3 bevelCol = float3(1.0) * (innerBevel * (0.02 + 0.10 * topLeftSpec) * lightIntensity * themeRimScale);

    return half4(clamp(glass + rimCol + bevelCol, 0.0, 1.0), 1.0);
}
"""

private const val LIQUID_GLASS_SURFACE_AGSL = """
uniform float2 resolution;
uniform float4 cornerRadii;
uniform float2 lightDir;
uniform float lightIntensity;
uniform float depth;
uniform float4 tintColor;
uniform float4 accentColor;
uniform float4 innerShadowColor;
uniform float2 innerShadowOffset;
uniform float innerShadowBlur;
uniform float isDark;
uniform float rimWidth;

float sdRoundedBox(float2 p, float2 b, float4 r) {
    float2 topBottom = (p.x >= 0.0) ? float2(r.y, r.z) : float2(r.x, r.w);
    float rad = (p.y < 0.0) ? topBottom.x : topBottom.y;
    float2 q = abs(p) - b + float2(rad);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rad;
}

half4 main(float2 fragCoord) {
    float2 halfSize = max(resolution * 0.5, float2(1.0));
    float2 p = fragCoord - halfSize;

    float d = sdRoundedBox(p, halfSize, cornerRadii);
    float dx = sdRoundedBox(p + float2(1.0, 0.0), halfSize, cornerRadii) -
               sdRoundedBox(p - float2(1.0, 0.0), halfSize, cornerRadii);
    float dy = sdRoundedBox(p + float2(0.0, 1.0), halfSize, cornerRadii) -
               sdRoundedBox(p - float2(0.0, 1.0), halfSize, cornerRadii);
    float2 grad = float2(dx, dy);
    float gradLen = length(grad);
    float2 n = (gradLen > 0.0001) ? (grad / gradLen) : float2(0.0, -1.0);

    float edgeDist = max(-d, 0.0);
    float effDepth = max(min(depth, min(halfSize.x, halfSize.y) * 0.85), 1.0);
    float t = clamp(1.0 - edgeDist / effDepth, 0.0, 1.0);

    float3 bodyRgb = tintColor.rgb;
    float bodyA = tintColor.a;
    if (innerShadowColor.a > 0.001) {
        float dShift = sdRoundedBox(p - innerShadowOffset, halfSize, cornerRadii);
        float shadowFade = smoothstep(-max(innerShadowBlur, 1.0), 0.0, dShift);
        bodyRgb = mix(bodyRgb, innerShadowColor.rgb, shadowFade * innerShadowColor.a * 0.55);
    }

    float ndotl = dot(n, lightDir);
    float topLeftSpec = pow(max(ndotl, 0.0001), 2.5);
    float bottomRightSpec = pow(max(-ndotl, 0.0001), 3.1);

    float outerRim = smoothstep(rimWidth + 0.75, 0.0, edgeDist);
    float innerBevel = pow(max(t, 0.0001), 3.2);
    float themeRimScale = mix(0.66, 1.0, isDark);

    float3 secondaryRimColor = mix(float3(1.0), accentColor.rgb, isDark * 0.45);
    float3 specRgb =
        float3(1.0) * (outerRim * (0.14 + 0.78 * topLeftSpec) * lightIntensity * themeRimScale) +
        secondaryRimColor * (outerRim * 0.40 * bottomRightSpec * lightIntensity * themeRimScale) +
        float3(1.0) * (innerBevel * (0.03 + 0.11 * topLeftSpec) * lightIntensity * themeRimScale);

    float specPeak = max(specRgb.r, max(specRgb.g, specRgb.b));
    float outA = clamp(max(bodyA, specPeak), 0.0, 1.0);
    float3 premulRgb = clamp(bodyRgb * bodyA + specRgb * (1.0 - bodyA * 0.2), float3(0.0), float3(outA));
    return half4(premulRgb, outA);
}
"""

private const val PROGRESSIVE_GAUSSIAN_1D_AGSL = """
uniform shader content;
uniform float2 resolution;
uniform float2 direction;
uniform float startBlur;
uniform float endBlur;

half4 main(float2 fragCoord) {
    float2 maxCoord = max(resolution - float2(0.5), float2(0.5));
    float t = clamp(fragCoord.y / max(resolution.y, 1.0), 0.0, 1.0);
    float radius = mix(startBlur, endBlur, t);
    if (radius < 0.35) {
        return content.eval(clamp(fragCoord, float2(0.5), maxCoord));
    }
    float stepSize = radius / 10.0;
    float sigma = max(radius * 0.48, 0.5);
    half4 sum = half4(0.0);
    float totalW = 0.0;
    for (int i = -10; i <= 10; i++) {
        float fi = float(i);
        float dist = fi * stepSize;
        float w = exp(-0.5 * (dist * dist) / (sigma * sigma));
        float2 uv = clamp(fragCoord + direction * dist, float2(0.5), maxCoord);
        sum += content.eval(uv) * w;
        totalW += w;
    }
    return sum / max(totalW, 0.001);
}
"""

private fun resolveCornerRadiiPx(
    shape: Shape,
    size: IntSize,
    density: Density,
    layoutDirection: LayoutDirection,
): FloatArray {
    if (size.width <= 0 || size.height <= 0 || shape !is CornerBasedShape) {
        return floatArrayOf(0f, 0f, 0f, 0f)
    }
    val fSize = Size(size.width.toFloat(), size.height.toFloat())
    val maxR = min(fSize.width, fSize.height) * 0.5f
    val tlRaw = shape.topStart.toPx(fSize, density).coerceIn(0f, maxR)
    val trRaw = shape.topEnd.toPx(fSize, density).coerceIn(0f, maxR)
    val brRaw = shape.bottomEnd.toPx(fSize, density).coerceIn(0f, maxR)
    val blRaw = shape.bottomStart.toPx(fSize, density).coerceIn(0f, maxR)
    return if (layoutDirection == LayoutDirection.Rtl) {
        floatArrayOf(trRaw, tlRaw, blRaw, brRaw)
    } else {
        floatArrayOf(tlRaw, trRaw, brRaw, blRaw)
    }
}

private fun lightDirVector(angleDeg: Float): Pair<Float, Float> {
    val rad = ((angleDeg - 90f) * PI / 180.0)
    return cos(rad).toFloat() to sin(rad).toFloat()
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private fun buildLiquidGlassRenderEffect(
    size: IntSize,
    radii: FloatArray,
    style: GlassStyle,
    tintColor: Color,
    accentColor: Color,
    isDark: Boolean,
    density: Density,
): ComposeRenderEffect {
    val w = size.width.toFloat().coerceAtLeast(1f)
    val h = size.height.toFloat().coerceAtLeast(1f)
    val depthPx = with(density) { style.depthDp.toPx() }
    val frostPx = with(density) { style.frostDp.toPx() } * 0.72f
    val refractionPx = (style.refraction / 100f) * depthPx * 1.45f
    val dispersionPx = (style.dispersion / 100f) * depthPx * 0.36f
    val rimWidthPx = with(density) { style.rimWidthDp.toPx() }
    val (lx, ly) = lightDirVector(style.lightAngleDeg)
    val shadow = style.innerShadow
    val shadowOffX = shadow?.let { with(density) { it.offsetX.toPx() } } ?: 0f
    val shadowOffY = shadow?.let { with(density) { it.offsetY.toPx() } } ?: 0f
    val shadowBlur = shadow?.let { with(density) { it.blur.toPx() } } ?: 0f

    val shader = RuntimeShader(LIQUID_GLASS_REFRACT_AGSL).apply {
        setFloatUniform("resolution", w, h)
        setFloatUniform("cornerRadii", radii[0], radii[1], radii[2], radii[3])
        setFloatUniform("lightDir", lx, ly)
        setFloatUniform("lightIntensity", style.lightIntensityPct / 100f)
        setFloatUniform("refraction", refractionPx)
        setFloatUniform("depth", depthPx)
        setFloatUniform("dispersion", dispersionPx)
        setFloatUniform("splay", style.splay / 100f)
        setFloatUniform("tintColor", tintColor.red, tintColor.green, tintColor.blue, tintColor.alpha)
        setFloatUniform("accentColor", accentColor.red, accentColor.green, accentColor.blue, accentColor.alpha)
        setFloatUniform(
            "innerShadowColor",
            shadow?.color?.red ?: 0f,
            shadow?.color?.green ?: 0f,
            shadow?.color?.blue ?: 0f,
            shadow?.color?.alpha ?: 0f,
        )
        setFloatUniform("innerShadowOffset", shadowOffX, shadowOffY)
        setFloatUniform("innerShadowBlur", shadowBlur)
        setFloatUniform("isDark", if (isDark) 1f else 0f)
        setFloatUniform("rimWidth", rimWidthPx)
    }

    val refractEffect = AndroidRenderEffect.createRuntimeShaderEffect(shader, "content")
    val combined = if (frostPx > 0.5f) {
        val blurEffect = AndroidRenderEffect.createBlurEffect(
            frostPx,
            frostPx,
            AndroidShader.TileMode.CLAMP,
        )
        AndroidRenderEffect.createChainEffect(refractEffect, blurEffect)
    } else {
        refractEffect
    }
    return combined.asComposeRenderEffect()
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private fun buildStandaloneLiquidGlassShader(
    size: IntSize,
    radii: FloatArray,
    style: GlassStyle,
    tintColor: Color,
    accentColor: Color,
    isDark: Boolean,
    density: Density,
): RuntimeShader {
    val w = size.width.toFloat().coerceAtLeast(1f)
    val h = size.height.toFloat().coerceAtLeast(1f)
    val depthPx = with(density) { style.depthDp.toPx() }
    val rimWidthPx = with(density) { style.rimWidthDp.toPx() }
    val (lx, ly) = lightDirVector(style.lightAngleDeg)
    val shadow = style.innerShadow
    val shadowOffX = shadow?.let { with(density) { it.offsetX.toPx() } } ?: 0f
    val shadowOffY = shadow?.let { with(density) { it.offsetY.toPx() } } ?: 0f
    val shadowBlur = shadow?.let { with(density) { it.blur.toPx() } } ?: 0f

    return RuntimeShader(LIQUID_GLASS_SURFACE_AGSL).apply {
        setFloatUniform("resolution", w, h)
        setFloatUniform("cornerRadii", radii[0], radii[1], radii[2], radii[3])
        setFloatUniform("lightDir", lx, ly)
        setFloatUniform("lightIntensity", style.lightIntensityPct / 100f)
        setFloatUniform("depth", depthPx)
        setFloatUniform("tintColor", tintColor.red, tintColor.green, tintColor.blue, tintColor.alpha)
        setFloatUniform("accentColor", accentColor.red, accentColor.green, accentColor.blue, accentColor.alpha)
        setFloatUniform(
            "innerShadowColor",
            shadow?.color?.red ?: 0f,
            shadow?.color?.green ?: 0f,
            shadow?.color?.blue ?: 0f,
            shadow?.color?.alpha ?: 0f,
        )
        setFloatUniform("innerShadowOffset", shadowOffX, shadowOffY)
        setFloatUniform("innerShadowBlur", shadowBlur)
        setFloatUniform("isDark", if (isDark) 1f else 0f)
        setFloatUniform("rimWidth", rimWidthPx)
    }
}

/**
 * Progressive linear vertical blur (`startBlurDp` at top -> `endBlurDp` at bottom)
 * implementing Figma `Shadow/Footer Blur` (`Start: 0`, `End: 10`).
 */
@Composable
fun rememberProgressiveBlurEffect(
    size: IntSize,
    startBlurDp: Dp = 0.dp,
    endBlurDp: Dp = 10.dp,
): ComposeRenderEffect? {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || size.width <= 0 || size.height <= 0) {
        return null
    }
    val density = LocalDensity.current
    return remember(size, startBlurDp, endBlurDp, density) {
        val w = size.width.toFloat()
        val h = size.height.toFloat()
        val startPx = with(density) { startBlurDp.toPx() }
        val endPx = with(density) { endBlurDp.toPx() }

        val horizShader = RuntimeShader(PROGRESSIVE_GAUSSIAN_1D_AGSL).apply {
            setFloatUniform("resolution", w, h)
            setFloatUniform("direction", 1f, 0f)
            setFloatUniform("startBlur", startPx)
            setFloatUniform("endBlur", endPx)
        }
        val vertShader = RuntimeShader(PROGRESSIVE_GAUSSIAN_1D_AGSL).apply {
            setFloatUniform("resolution", w, h)
            setFloatUniform("direction", 0f, 1f)
            setFloatUniform("startBlur", startPx)
            setFloatUniform("endBlur", endPx)
        }
        val horizEffect = AndroidRenderEffect.createRuntimeShaderEffect(horizShader, "content")
        val vertEffect = AndroidRenderEffect.createRuntimeShaderEffect(vertShader, "content")
        AndroidRenderEffect.createChainEffect(vertEffect, horizEffect).asComposeRenderEffect()
    }
}

/**
 * Figma-parity Liquid Glass surface implementing `glass/pill`, `glass/surface`, and `glass/sheet`:
 * - Exact Drop Shadow (outside clip, honoring `showBehindTransparent`)
 * - API 33+ AGSL Refraction, Dispersion, Frost chain, Inner Shadow, and Light -45° specular rim
 * - Optional border stroke (`borderColor`) for cards/sheets specifying `border/glass`
 * - Clean API 31–32 `BlurEffect` and API 28–30 translucent gradient fallbacks
 */
@Composable
fun OnePassGlassSurface(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(16.dp),
    style: GlassStyle = GlassStyle.SURFACE,
    tintColor: Color? = null,
    backdrop: GlassBackdropState? = LocalGlassBackdrop.current,
    borderColor: Color = Color.Transparent,
    borderWidth: Dp = 1.dp,
    padding: PaddingValues = PaddingValues(0.dp),
    onClick: (() -> Unit)? = null,
    content: @Composable BoxScope.() -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val density = LocalDensity.current
    val layoutDirection = LocalLayoutDirection.current
    val resolvedTint = tintColor ?: c.surfaceGlass

    val rootTopLeftState = remember { mutableStateOf(Offset.Unspecified) }
    var boxSize by remember { mutableStateOf(IntSize.Zero) }

    val cornerRadii = remember(shape, boxSize, density, layoutDirection) {
        resolveCornerRadiiPx(shape, boxSize, density, layoutDirection)
    }
    val radiiKey = remember(cornerRadii) {
        "${cornerRadii[0]}_${cornerRadii[1]}_${cornerRadii[2]}_${cornerRadii[3]}"
    }

    val supportsAgsl = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
    val supportsLiveBlur = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S

    val agslRefractEffect: ComposeRenderEffect? =
        if (supportsAgsl && backdrop != null && boxSize.width > 0 && boxSize.height > 0) {
            remember(boxSize, radiiKey, style, resolvedTint, c.isDark, c.accent, density) {
                buildLiquidGlassRenderEffect(
                    size = boxSize,
                    radii = cornerRadii,
                    style = style,
                    tintColor = resolvedTint,
                    accentColor = c.accent,
                    isDark = c.isDark,
                    density = density,
                )
            }
        } else {
            null
        }

    val standaloneShaderBrush: ShaderBrush? =
        if (supportsAgsl && backdrop == null && boxSize.width > 0 && boxSize.height > 0) {
            remember(boxSize, radiiKey, style, resolvedTint, c.isDark, c.accent, density) {
                ShaderBrush(
                    buildStandaloneLiquidGlassShader(
                        size = boxSize,
                        radii = cornerRadii,
                        style = style,
                        tintColor = resolvedTint,
                        accentColor = c.accent,
                        isDark = c.isDark,
                        density = density,
                    ),
                )
            }
        } else {
            null
        }

    val fallbackBlurPx = with(density) { (style.frostDp * 0.72f).coerceAtLeast(6.dp).toPx() }
    val rimBrush = Brush.linearGradient(
        colors = listOf(c.glassRimStart, c.glassRimMid, c.glassRimEnd),
    )

    val dropShadow = style.dropShadow
    val shadowPaint = remember(dropShadow, density) {
        if (dropShadow == null || dropShadow.color.alpha <= 0f) {
            null
        } else {
            NativePaint(NativePaint.ANTI_ALIAS_FLAG).apply {
                color = dropShadow.color.toArgb()
                val blurPx = with(density) { dropShadow.blur.toPx() }
                if (blurPx > 0.5f) {
                    maskFilter = BlurMaskFilter(blurPx, BlurMaskFilter.Blur.NORMAL)
                }
            }
        }
    }

    Box(
        modifier = modifier
            .onSizeChanged { boxSize = it }
            .onGloballyPositioned { coords ->
                rootTopLeftState.value = coords.positionInRoot()
            }
            .drawBehind {
                if (dropShadow != null && shadowPaint != null && size.width > 0f && size.height > 0f) {
                    val ox = with(density) { dropShadow.offsetX.toPx() }
                    val oy = with(density) { dropShadow.offsetY.toPx() }
                    val sp = with(density) { dropShadow.spread.toPx() }
                    val radii8 = floatArrayOf(
                        cornerRadii[0], cornerRadii[0],
                        cornerRadii[1], cornerRadii[1],
                        cornerRadii[2], cornerRadii[2],
                        cornerRadii[3], cornerRadii[3],
                    )
                    val shadowPath = NativePath().apply {
                        addRoundRect(
                            NativeRectF(-sp + ox, -sp + oy, size.width + sp + ox, size.height + sp + oy),
                            radii8,
                            NativePath.Direction.CW,
                        )
                    }
                    drawIntoCanvas { canvas ->
                        val nativeCanvas = canvas.nativeCanvas
                        if (!dropShadow.showBehindTransparent) {
                            val clipPath = NativePath().apply {
                                addRoundRect(
                                    NativeRectF(0f, 0f, size.width, size.height),
                                    radii8,
                                    NativePath.Direction.CW,
                                )
                            }
                            nativeCanvas.save()
                            nativeCanvas.clipOutPath(clipPath)
                            nativeCanvas.drawPath(shadowPath, shadowPaint)
                            nativeCanvas.restore()
                        } else {
                            nativeCanvas.drawPath(shadowPath, shadowPaint)
                        }
                    }
                }
            }
            .clip(shape)
            .let { if (onClick != null) it.clickable(onClick = onClick) else it },
        propagateMinConstraints = true,
    ) {
        when {
            agslRefractEffect != null && backdrop != null -> {
                Box(
                    modifier = Modifier
                        .matchParentSize()
                        .graphicsLayer {
                            clip = true
                            renderEffect = agslRefractEffect
                        }
                        .drawWithContent {
                            val rootTopLeft = rootTopLeftState.value
                            val origin = backdrop.originInRoot.value
                            if (
                                rootTopLeft.isSpecified &&
                                origin.isSpecified &&
                                backdrop.layer.size.width > 0 &&
                                backdrop.layer.size.height > 0
                            ) {
                                translate(
                                    left = -(rootTopLeft.x - origin.x),
                                    top = -(rootTopLeft.y - origin.y),
                                ) {
                                    drawLayer(backdrop.layer)
                                }
                            }
                        },
                )
            }

            standaloneShaderBrush != null -> {
                Box(
                    modifier = Modifier
                        .matchParentSize()
                        .drawBehind {
                            drawRect(brush = standaloneShaderBrush)
                        },
                )
            }

            else -> {
                if (supportsLiveBlur && backdrop != null) {
                    Box(
                        modifier = Modifier
                            .matchParentSize()
                            .graphicsLayer {
                                clip = true
                                renderEffect = BlurEffect(
                                    radiusX = fallbackBlurPx,
                                    radiusY = fallbackBlurPx,
                                    edgeTreatment = TileMode.Clamp,
                                )
                            }
                            .drawWithContent {
                                val rootTopLeft = rootTopLeftState.value
                                val origin = backdrop.originInRoot.value
                                if (
                                    rootTopLeft.isSpecified &&
                                    origin.isSpecified &&
                                    backdrop.layer.size.width > 0 &&
                                    backdrop.layer.size.height > 0
                                ) {
                                    translate(
                                        left = -(rootTopLeft.x - origin.x),
                                        top = -(rootTopLeft.y - origin.y),
                                    ) {
                                        drawLayer(backdrop.layer)
                                    }
                                }
                            },
                    )
                }
                Box(
                    modifier = Modifier
                        .matchParentSize()
                        .background(resolvedTint)
                        .border(width = borderWidth, brush = rimBrush, shape = shape),
                )
            }
        }

        if (borderColor != Color.Transparent) {
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .border(width = borderWidth, color = borderColor, shape = shape),
            )
        }

        Box(
            modifier = Modifier.padding(padding),
            propagateMinConstraints = true,
            content = content,
        )
    }
}
