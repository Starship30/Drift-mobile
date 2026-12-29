package com.drift.schedule.ui.theme

import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.annotation.RequiresApi
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationVector1D
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.runtime.derivedStateOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sign
import kotlin.math.sqrt
import kotlin.math.tanh

object LiquidGlassSupport {
    val isAgslSupported: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
}

/**
 * iOS 26 / Kyant0 AndroidLiquidGlass Optical Lens AGSL RuntimeShader (API 33+):
 * - Rounded-rectangle SDF with analytical normal
 * - Circular meniscus dome refraction profile (`1 - sqrt(1 - u^2)`): crisp interior, smooth convex rim bend
 * - Chromatic dispersion (RGB channel split along refracted normal at glass bevel)
 * - Perceptual vibrancy saturation boost so underlying colors glow vibrantly instead of turning gray
 * - Dual-sided Fresnel specular rim highlight (top-left key light + bottom-right bounce + inner sheen)
 */
private const val LIQUID_GLASS_LENS_AGSL = """
    uniform shader content;
    uniform float2 resolution;
    uniform float cornerRadius;
    uniform float isDark;
    uniform float refractionHeight;
    uniform float refractionAmount;
    uniform float dispersionPx;
    uniform float centerMagnify;
    uniform float vibrancySat;
    uniform float highlightStrength;
    uniform float rimPx;

    float sdRoundedBox(float2 p, float2 b, float r) {
        float2 q = abs(p) - b + float2(r);
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    half4 main(float2 fragCoord) {
        float2 size = max(resolution, float2(1.0, 1.0));
        float2 halfSize = size * 0.5;
        float2 p = fragCoord - halfSize;
        float r = min(cornerRadius, min(halfSize.x, halfSize.y));
        float dist = sdRoundedBox(p, halfSize, r);

        // Analytical finite-difference normal pointing outward
        float eps = 1.5;
        float dx = sdRoundedBox(p + float2(eps, 0.0), halfSize, r) - sdRoundedBox(p - float2(eps, 0.0), halfSize, r);
        float dy = sdRoundedBox(p + float2(0.0, eps), halfSize, r) - sdRoundedBox(p - float2(0.0, eps), halfSize, r);
        float2 grad = float2(dx, dy);
        float gradLen = max(length(grad), 0.0001);
        float2 normal = grad / gradLen;

        // Wide circular meniscus dome profile across the outer capsule bevel (iOS 26 Liquid Glass bar)
        float h = clamp(refractionHeight, 6.0, min(halfSize.x, halfSize.y));
        float d = clamp(-dist / h, 0.0, 1.0);
        float u = 1.0 - d;
        float domeSlope = 1.0 - sqrt(max(1.0 - u * u, 0.0));

        // Subtle optical background magnification inside the glass capsule + strong convex rim distortion
        float2 centerCoord = halfSize + p / max(centerMagnify, 0.5);
        float2 refractVec = normal * (domeSlope * refractionAmount);
        float safeDome = max(domeSlope, 0.0001);
        float2 dispVec = normal * (pow(safeDome, 1.30) * dispersionPx * step(0.001, domeSlope));

        float2 maxCoord = size - float2(1.0);
        float2 baseCoord = centerCoord - refractVec;
        float2 cR = clamp(baseCoord - dispVec, float2(0.0), maxCoord);
        float2 cG = clamp(baseCoord, float2(0.0), maxCoord);
        float2 cB = clamp(baseCoord + dispVec, float2(0.0), maxCoord);

        half4 sR = content.eval(cR);
        half4 sG = content.eval(cG);
        half4 sB = content.eval(cB);

        half alpha = sG.a;
        half3 rgb = half3(sR.r, sG.g, sB.b);

        // Vibrancy boost so colorful cards & courses glow vibrantly through the glass bar
        half luma = dot(rgb, half3(0.2126, 0.7152, 0.0722));
        rgb = mix(half3(luma), rgb, half(vibrancySat));

        // Optical meniscus bevel sheen & directional Fresnel specular arc (NaN-safe pow bases for all GPUs)
        float topLeft = clamp(dot(normal, normalize(float2(-0.55, -0.83))), 0.0, 1.0);
        float bottomRight = clamp(dot(normal, normalize(float2(0.55, 0.83))), 0.0, 1.0);
        float fresnel = pow(max(u, 0.0001), 2.6) * step(0.001, u);
        float bevelSheen = fresnel * (0.045 + 0.11 * topLeft + 0.065 * bottomRight) * (isDark > 0.5 ? 0.80 : 1.12);

        // Crisp directional specular rim arc (strictly ascending smoothstep edges for all GPUs)
        float rimMask = 1.0 - smoothstep(0.0, rimPx * 1.45, abs(dist + rimPx * 0.55));
        float rimArc = 0.18 + 0.76 * pow(max(topLeft, 0.0001), 1.7) * step(0.001, topLeft)
            + 0.42 * pow(max(bottomRight, 0.0001), 1.9) * step(0.001, bottomRight);
        float specular = rimMask * rimArc * highlightStrength;

        // Subtle luminous lift in light mode so glass stays bright and crystal clear
        half lift = half(isDark > 0.5 ? 0.014 : 0.036);
        half3 finalRgb = clamp(rgb + half3(lift + bevelSheen + specular), half3(0.0), half3(1.0));

        return half4(finalRgb, alpha);
    }
"""

/**
 * iOS 26 Interactive Liquid Glass Droplet Lens AGSL RuntimeShader (API 33+):
 * Matches native Apple iOS 26 TabBar / Segmented Control interactive droplet:
 * - Crystal-clear zero-blur interior with subtle optical magnification (`centerMagnify`)
 * - Strong convex circular meniscus rim refraction (`1 - sqrt(1 - u^2)`) bending underlying text & bar borders
 * - Vivid prismatic RGB chromatic dispersion concentrated along the curved glass rim
 * - Delicate glass thickness inner contour + outer silver edge so pure-clear glass stays crisp on #FFFFFF
 * - Dual-sided Fresnel directional specular rim highlights + faint prismatic caustic glint
 */
private const val LIQUID_GLASS_DROPLET_AGSL = """
    uniform shader content;
    uniform float2 resolution;
    uniform float cornerRadius;
    uniform float isDark;
    uniform float morph;
    uniform float refractionHeight;
    uniform float refractionAmount;
    uniform float dispersionPx;
    uniform float centerMagnify;
    uniform float vibrancySat;
    uniform float highlightStrength;
    uniform float rimPx;

    float sdRoundedBox(float2 p, float2 b, float r) {
        float2 q = abs(p) - b + float2(r);
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    half4 main(float2 fragCoord) {
        float2 size = max(resolution, float2(2.0, 2.0));
        float2 halfSize = size * 0.5;
        float2 p = fragCoord - halfSize;
        float r = clamp(cornerRadius, 1.0, min(halfSize.x, halfSize.y));
        float dist = sdRoundedBox(p, halfSize, r);

        float edgeAA = 1.0 - smoothstep(-0.75, 0.75, dist);

        // Analytical finite-difference outward normal
        float eps = 1.25;
        float dx = sdRoundedBox(p + float2(eps, 0.0), halfSize, r) - sdRoundedBox(p - float2(eps, 0.0), halfSize, r);
        float dy = sdRoundedBox(p + float2(0.0, eps), halfSize, r) - sdRoundedBox(p - float2(0.0, eps), halfSize, r);
        float2 grad = float2(dx, dy);
        float gradLen = max(length(grad), 0.0001);
        float2 normal = grad / gradLen;

        // Convex circular meniscus dome profile along the outer bevel band
        float maxBand = max(min(halfSize.x, halfSize.y) * 0.72, 6.0);
        float h = clamp(refractionHeight, 6.0, maxBand);
        float d = clamp(-dist / h, 0.0, 1.0);
        float u = 1.0 - d;
        float domeSlope = 1.0 - sqrt(max(1.0 - u * u, 0.0));

        // Subtle optical zoom inside droplet + strong convex rim refraction
        float effMag = mix(1.0, centerMagnify, morph);
        float2 centerCoord = halfSize + p / max(effMag, 0.5);
        float2 refractVec = normal * (domeSlope * refractionAmount * morph);

        // Prismatic RGB chromatic aberration along curved glass bevel (NaN-safe pow for Adreno/Mali GPUs)
        float dispCurve = pow(max(domeSlope, 0.0001), 1.22) * step(0.001, domeSlope) * dispersionPx * morph;
        float2 dispVec = normal * dispCurve;

        float2 maxCoord = size - float2(1.0);
        float2 baseCoord = centerCoord - refractVec;
        float2 cR = clamp(baseCoord - dispVec, float2(0.0), maxCoord);
        float2 cG = clamp(baseCoord, float2(0.0), maxCoord);
        float2 cB = clamp(baseCoord + dispVec, float2(0.0), maxCoord);

        half4 sR = content.eval(cR);
        half4 sG = content.eval(cG);
        half4 sB = content.eval(cB);

        half3 rgb = half3(sR.r, sG.g, sB.b);

        // Perceptual vibrancy boost so active accent colors glow crisply inside clear glass
        float sat = mix(1.0, vibrancySat, morph);
        half luma = dot(rgb, half3(0.2126, 0.7152, 0.0722));
        rgb = mix(half3(luma), rgb, half(sat));

        // Directional lighting & glass thickness depth cues
        float topLeft = clamp(dot(normal, normalize(float2(-0.55, -0.83))), 0.0, 1.0);
        float bottomRight = clamp(dot(normal, normalize(float2(0.55, 0.83))), 0.0, 1.0);
        float topEdge = clamp(-normal.y, 0.0, 1.0);
        float bottomEdge = clamp(normal.y, 0.0, 1.0);

        // Keep outer 1.5px free of white washout in light mode so crisp glass rim border stays sharp
        float innerBevelMask = 1.0 - smoothstep(0.0, rimPx * 2.2, abs(dist + rimPx * 2.4));
        float thicknessShade = innerBevelMask * (isDark > 0.5 ? 0.015 : (0.032 + 0.045 * bottomEdge)) * morph;

        // Soft Fresnel bevel sheen strictly inside the outer border (NaN-safe pow)
        float innerEdgeFade = smoothstep(rimPx * 0.8, rimPx * 2.2, -dist);
        float fresnel = pow(max(u, 0.0001), 3.0) * step(0.001, u) * innerEdgeFade;
        float bevelSheen = fresnel * (0.03 + 0.12 * topLeft + 0.07 * bottomRight) * (isDark > 0.5 ? 0.90 : 0.85) * morph;

        // Inner specular arc (inset ~1.8*rimPx from outer edge so it forms Apple's double-contour glass rim)
        float innerRimMask = 1.0 - smoothstep(0.0, rimPx * 1.4, abs(dist + rimPx * 2.0));
        float rimArc = 0.16 + 0.72 * pow(max(topLeft, 0.0001), 1.6) * step(0.001, topLeft)
            + 0.36 * pow(max(bottomRight, 0.0001), 1.8) * step(0.001, bottomRight) + 0.14 * topEdge;
        float specular = innerRimMask * rimArc * highlightStrength * morph;

        // Subtle chromatic caustic glint on grazing inner rim
        float causticMask = innerRimMask * (u * u) * morph * 0.045;
        half3 causticTint = half3(
            half(causticMask * bottomRight),
            half(causticMask * 0.25),
            half(causticMask * topLeft)
        );

        // Outermost 1px cool silver glass darkening in light mode (never cancelled by specular)
        float outerEdgeMask = 1.0 - smoothstep(0.0, rimPx * 1.1, abs(dist + rimPx * 0.45));
        float outerEdgeDarken = outerEdgeMask * (isDark > 0.5 ? 0.0 : (0.12 + 0.08 * bottomEdge)) * morph;

        float lift = (isDark > 0.5 ? 0.032 : 0.008) * morph;
        half3 finalRgb = clamp(
            rgb + half3(lift + bevelSheen + specular) + causticTint - half3(thicknessShade + outerEdgeDarken),
            half3(0.0),
            half3(1.0)
        );

        return half4(finalRgb, half(edgeAA));
    }
"""

internal fun lerpFloat(a: Float, b: Float, t: Float): Float = a + (b - a) * t

/**
 * Shared physics controller for iOS 26 Liquid Glass Droplet selectors:
 * - High surface tension (composed, weighty Apple feel — subtle elongation without floppy Jell-O wobble)
 * - `morph`: 0f (flat resting gray pill) -> 1f (inflated overflowing crystal droplet)
 * - `jellyStretch`: restrained velocity elongation (max ~6.5%) with crisp single-settle damping
 * - `overscrollPx`: tight tanh rubber-band pull when dragging past left/right bounds
 */
class LiquidGlassDropletPhysics(
    private val scope: CoroutineScope,
    val maxOverscrollPx: Float
) {
    val morph = Animatable(0f)
    val jellyStretch = Animatable(0f)
    val overscrollPx = Animatable(0f)

    private var morphJob: Job? = null
    private var stretchJob: Job? = null
    private var stretchDecayJob: Job? = null
    private var overscrollJob: Job? = null
    private var smoothedVx: Float = 0f

    fun onPressDown() {
        morphJob?.cancel()
        stretchDecayJob?.cancel()
        smoothedVx = 0f
        morphJob = scope.launch {
            morph.animateTo(
                targetValue = 1f,
                animationSpec = spring(dampingRatio = 0.80f, stiffness = 520f)
            )
        }
    }

    fun onDragStep(dx: Float, dtMs: Long, rawExcessPx: Float) {
        val safeDtSec = (dtMs.coerceIn(1L, 64L)) / 1000f
        val instantVx = dx / safeDtSec
        smoothedVx = smoothedVx * 0.65f + instantVx * 0.35f

        val speedStretch = (abs(smoothedVx) / 2800f).coerceIn(0f, 0.065f)

        // Tight rubber-band overscroll resistance at left/right edges
        val dampedOverscroll = if (abs(rawExcessPx) > 0.5f && maxOverscrollPx > 0f) {
            sign(rawExcessPx) * maxOverscrollPx * tanh(abs(rawExcessPx) / (maxOverscrollPx * 3.8f))
        } else {
            0f
        }
        val edgeStretch = if (maxOverscrollPx > 0f) {
            (abs(dampedOverscroll) / maxOverscrollPx) * 0.035f
        } else {
            0f
        }
        val targetStretch = (speedStretch + edgeStretch).coerceIn(0f, 0.08f)

        stretchJob?.cancel()
        stretchJob = scope.launch {
            jellyStretch.snapTo(lerpFloat(jellyStretch.value, targetStretch, 0.38f))
        }

        overscrollJob?.cancel()
        overscrollJob = scope.launch {
            overscrollPx.snapTo(dampedOverscroll)
        }

        // If user pauses finger mid-drag without lifting, smoothly restore taut droplet shape
        stretchDecayJob?.cancel()
        stretchDecayJob = scope.launch {
            delay(42L)
            smoothedVx = 0f
            val holdEdgeStretch = if (maxOverscrollPx > 0f) {
                (abs(overscrollPx.value) / maxOverscrollPx) * 0.025f
            } else {
                0f
            }
            jellyStretch.animateTo(
                targetValue = holdEdgeStretch,
                animationSpec = spring(dampingRatio = 0.78f, stiffness = 460f)
            )
        }
    }

    fun onRelease(wasDrag: Boolean, jumpSteps: Int) {
        stretchDecayJob?.cancel()
        stretchJob?.cancel()
        overscrollJob?.cancel()
        smoothedVx = 0f

        overscrollJob = scope.launch {
            overscrollPx.animateTo(
                targetValue = 0f,
                animationSpec = spring(dampingRatio = 0.80f, stiffness = 460f)
            )
        }

        if (!wasDrag && jumpSteps > 0) {
            // Tap jump across tabs: crisp fluid droplet flight with subtle restrained elongation
            val impulse = (0.04f + (jumpSteps - 1) * 0.015f).coerceAtMost(0.065f)
            morphJob?.cancel()
            morphJob = scope.launch {
                morph.animateTo(
                    targetValue = 0.92f,
                    animationSpec = spring(dampingRatio = 0.80f, stiffness = 780f)
                )
                delay(95L)
                morph.animateTo(
                    targetValue = 0f,
                    animationSpec = spring(dampingRatio = 0.84f, stiffness = 440f)
                )
            }
            stretchJob = scope.launch {
                jellyStretch.animateTo(
                    targetValue = impulse,
                    animationSpec = tween(durationMillis = 75)
                )
                jellyStretch.animateTo(
                    targetValue = 0f,
                    animationSpec = spring(dampingRatio = 0.80f, stiffness = 440f)
                )
            }
        } else {
            // Drag release or same-tab tap: taut, composed settle back into flat resting pill
            morphJob?.cancel()
            morphJob = scope.launch {
                morph.animateTo(
                    targetValue = 0f,
                    animationSpec = spring(dampingRatio = 0.84f, stiffness = 460f)
                )
            }
            stretchJob = scope.launch {
                jellyStretch.animateTo(
                    targetValue = 0f,
                    animationSpec = spring(dampingRatio = 0.80f, stiffness = 460f)
                )
            }
        }
    }
}

@Composable
fun rememberLiquidGlassDropletPhysics(maxOverscrollDp: Dp = 5.dp): LiquidGlassDropletPhysics {
    val scope = rememberCoroutineScope()
    val maxOverscrollPx = with(LocalDensity.current) { maxOverscrollDp.toPx() }
    return remember(scope, maxOverscrollPx) {
        LiquidGlassDropletPhysics(scope = scope, maxOverscrollPx = maxOverscrollPx)
    }
}

/**
 * Overflowing iOS 26 Interactive Liquid Glass Droplet Overlay (zero-recomposition 120fps layout/draw):
 * - Drawn ON TOP of the tab/segment bar (`layout(0, 0)` so it never shifts parent bounds)
 * - Every snapshot provider (`morph`, `jellyStretch`, `centerX`, `centerY`) is read directly inside
 *   `layout`, `graphicsLayer`, and `drawBehind` so fast drags NEVER show stale/frozen content
 * - Renders a dedicated un-refracted 360° glass rim border + inner specular contour on top so the
 *   outer glass edge stays razor-sharp even on pure white backgrounds (API 26–36)
 */
@Composable
fun LiquidGlassDropletOverlay(
    barCompositeLayer: GraphicsLayer,
    liquidGlassEnabled: Boolean,
    morphProvider: () -> Float,
    jellyStretchProvider: () -> Float,
    centerXProvider: () -> Float,
    centerYProvider: () -> Float,
    baseWidthPx: Float,
    baseHeightPx: Float,
    expandScaleX: Float = 1.08f,
    expandScaleY: Float = 1.26f,
    cornerRadiusDp: Dp? = null, // null = full capsule (CircleShape)
    pageBackdropLayer: GraphicsLayer? = null,
    barRootOffsetProvider: () -> Offset = { Offset.Zero },
    pageBackdropRootOffsetProvider: () -> Offset = { Offset.Zero },
    surroundingColor: Color = Color.Transparent,
    refractionHeightDp: Dp = 16.dp,
    refractionAmountDp: Dp = 28.dp,
    dispersionDp: Dp = 4.8.dp,
    centerMagnify: Float = 1.065f
) {
    if (!liquidGlassEnabled || baseWidthPx <= 2f || baseHeightPx <= 2f) return
    val palette = LocalGlassPalette.current
    val density = LocalDensity.current
    val isDark = palette.isDark
    val useAgsl = LiquidGlassSupport.isAgslSupported

    val refractHeightPx = with(density) { refractionHeightDp.toPx() }
    val refractAmountPx = with(density) { refractionAmountDp.toPx() }
    val dispersionPx = with(density) { dispersionDp.toPx() }
    val rimPx = with(density) { 1.25.dp.toPx() }
    val fixedCornerPx = cornerRadiusDp?.let { with(density) { it.toPx() } }
    val dropletShape: Shape = cornerRadiusDp?.let { RoundedCornerShape(it) } ?: CircleShape

    val agslShader = remember(useAgsl) {
        if (useAgsl && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            runCatching { RuntimeShader(LIQUID_GLASS_DROPLET_AGSL) }.getOrNull()
        } else {
            null
        }
    }
    val cachedEffectKey = remember { floatArrayOf(-1f, -1f, -1f, -1f) } // [w, h, qMorph, isDark]
    val cachedComposeEffect = remember { arrayOfNulls<androidx.compose.ui.graphics.RenderEffect>(1) }

    Box(
        modifier = Modifier
            .layout { measurable, _ ->
                val m = morphProvider().coerceIn(0f, 1f)
                val stretch = jellyStretchProvider()
                val stretchFactor = (1f + stretch).coerceIn(0.92f, 1.10f)
                val sx = lerpFloat(1f, expandScaleX, m) * stretchFactor
                val sy = lerpFloat(1f, expandScaleY, m) / sqrt(stretchFactor)
                val wPx = (baseWidthPx * sx).coerceAtLeast(4f)
                val hPx = (baseHeightPx * sy).coerceAtLeast(4f)
                val leftPx = centerXProvider() - wPx * 0.5f
                val topPx = centerYProvider() - hPx * 0.5f

                val placeable = measurable.measure(
                    Constraints.fixed(wPx.roundToInt().coerceAtLeast(2), hPx.roundToInt().coerceAtLeast(2))
                )
                layout(0, 0) {
                    placeable.place(leftPx.roundToInt(), topPx.roundToInt())
                }
            }
            .graphicsLayer {
                val m = morphProvider().coerceIn(0f, 1f)
                alpha = (m * 1.45f).coerceIn(0f, 1f)
                shadowElevation = with(density) { (8.dp * m).toPx() }
                shape = dropletShape
                clip = true
                ambientShadowColor = Color.Black.copy(alpha = if (isDark) 0.42f else 0.11f)
                spotShadowColor = Color.Black.copy(alpha = if (isDark) 0.50f else 0.15f)
            }
    ) {
        // Layer 1: Real-time optical refraction lens interior (AGSL on API 33+ / clear glass dome on API 26–32)
        Box(
            modifier = Modifier
                .matchParentSize()
                .graphicsLayer {
                    val m = morphProvider().coerceIn(0f, 1f)
                    val w = size.width
                    val h = size.height
                    shape = dropletShape
                    clip = true
                    if (useAgsl && agslShader != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && w > 2f && h > 2f && m > 0.005f) {
                        val qW = w.roundToInt().toFloat()
                        val qH = h.roundToInt().toFloat()
                        val qM = (m * 50f).roundToInt() / 50f
                        val darkFlag = if (isDark) 1f else 0f
                        if (cachedComposeEffect[0] == null ||
                            cachedEffectKey[0] != qW ||
                            cachedEffectKey[1] != qH ||
                            cachedEffectKey[2] != qM ||
                            cachedEffectKey[3] != darkFlag
                        ) {
                            val cRadius = fixedCornerPx?.coerceAtMost(minOf(w, h) * 0.5f) ?: (minOf(w, h) * 0.5f)
                            agslShader.setFloatUniform("resolution", w, h)
                            agslShader.setFloatUniform("cornerRadius", cRadius)
                            agslShader.setFloatUniform("isDark", darkFlag)
                            agslShader.setFloatUniform("morph", m)
                            agslShader.setFloatUniform("refractionHeight", refractHeightPx)
                            agslShader.setFloatUniform("refractionAmount", refractAmountPx)
                            agslShader.setFloatUniform("dispersionPx", dispersionPx)
                            agslShader.setFloatUniform("centerMagnify", centerMagnify)
                            agslShader.setFloatUniform("vibrancySat", if (isDark) 1.50f else 1.44f)
                            agslShader.setFloatUniform("highlightStrength", if (isDark) 0.54f else 0.52f)
                            agslShader.setFloatUniform("rimPx", rimPx)
                            cachedEffectKey[0] = qW
                            cachedEffectKey[1] = qH
                            cachedEffectKey[2] = qM
                            cachedEffectKey[3] = darkFlag
                            cachedComposeEffect[0] = runCatching {
                                RenderEffect
                                    .createRuntimeShaderEffect(agslShader, "content")
                                    .asComposeRenderEffect()
                            }.getOrNull()
                        }
                        renderEffect = cachedComposeEffect[0]
                    } else {
                        renderEffect = null
                    }
                }
                .drawBehind {
                    // Read ALL snapshot providers directly here so every 1px horizontal slide invalidates drawBehind!
                    val m = morphProvider().coerceIn(0f, 1f)
                    if (m <= 0.005f) return@drawBehind
                    val stretch = jellyStretchProvider()
                    val stretchFactor = (1f + stretch).coerceIn(0.92f, 1.10f)
                    val sx = lerpFloat(1f, expandScaleX, m) * stretchFactor
                    val sy = lerpFloat(1f, expandScaleY, m) / sqrt(stretchFactor)
                    val wPx = (baseWidthPx * sx).coerceAtLeast(4f)
                    val hPx = (baseHeightPx * sy).coerceAtLeast(4f)
                    val lensLeft = centerXProvider() - wPx * 0.5f
                    val lensTop = centerYProvider() - hPx * 0.5f

                    if (useAgsl && agslShader != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        // 1. Fill surrounding bleed area outside bar bounds with live page backdrop or surface color
                        runCatching {
                            if (pageBackdropLayer != null) {
                                val barRoot = barRootOffsetProvider()
                                val pageRoot = pageBackdropRootOffsetProvider()
                                val pageDeltaX = (barRoot.x + lensLeft) - pageRoot.x
                                val pageDeltaY = (barRoot.y + lensTop) - pageRoot.y
                                translate(left = -pageDeltaX, top = -pageDeltaY) {
                                    drawLayer(pageBackdropLayer)
                                }
                            } else if (surroundingColor != Color.Transparent) {
                                drawRect(surroundingColor)
                            }
                            // 2. Draw freshly recorded composited bar (surface + border + unselected & active-clipped icons/labels)
                            translate(left = -lensLeft, top = -lensTop) {
                                drawLayer(barCompositeLayer)
                            }
                        }
                    } else {
                        // Android 8–12 (API 26–32) crystal glass dome fill (keeps underlying text sharp & clear)
                        val cRadius = fixedCornerPx?.coerceAtMost(minOf(size.width, size.height) * 0.5f)
                            ?: (minOf(size.width, size.height) * 0.5f)
                        val cr = CornerRadius(cRadius, cRadius)
                        drawRoundRect(
                            brush = Brush.verticalGradient(
                                if (isDark) {
                                    listOf(
                                        Color.White.copy(alpha = 0.20f * m),
                                        Color.White.copy(alpha = 0.04f * m),
                                        Color.White.copy(alpha = 0.12f * m)
                                    )
                                } else {
                                    listOf(
                                        Color.White.copy(alpha = 0.30f * m),
                                        Color.White.copy(alpha = 0.05f * m),
                                        Color.White.copy(alpha = 0.20f * m)
                                    )
                                }
                            ),
                            cornerRadius = cr
                        )
                    }
                }
        )

        // Layer 2: Crisp un-refracted 360° Apple glass outer rim + bright inner specular bevel contour
        Box(
            modifier = Modifier
                .matchParentSize()
                .drawBehind {
                    val m = morphProvider().coerceIn(0f, 1f)
                    if (m <= 0.005f) return@drawBehind
                    val cRadius = fixedCornerPx?.coerceAtMost(minOf(size.width, size.height) * 0.5f)
                        ?: (minOf(size.width, size.height) * 0.5f)

                    // Inner bright specular highlight contour (inset inside outer border for double-contour glass look)
                    val innerInset = 1.7.dp.toPx()
                    val innerW = (size.width - innerInset * 2f).coerceAtLeast(2f)
                    val innerH = (size.height - innerInset * 2f).coerceAtLeast(2f)
                    val innerR = (cRadius - innerInset).coerceAtLeast(1f)
                    drawRoundRect(
                        brush = Brush.verticalGradient(
                            if (isDark) {
                                listOf(
                                    Color.White.copy(alpha = 0.26f * m),
                                    Color.White.copy(alpha = 0.04f * m),
                                    Color.White.copy(alpha = 0.16f * m)
                                )
                            } else {
                                listOf(
                                    Color.White.copy(alpha = 0.90f * m),
                                    Color.White.copy(alpha = 0.22f * m),
                                    Color.White.copy(alpha = 0.65f * m)
                                )
                            }
                        ),
                        topLeft = Offset(innerInset, innerInset),
                        size = androidx.compose.ui.geometry.Size(innerW, innerH),
                        cornerRadius = CornerRadius(innerR, innerR),
                        style = Stroke(width = 1.05.dp.toPx())
                    )

                    // Outermost crisp 360° glass border (refined translucent silver in light mode so prism gleams cleanly)
                    val strokeW = 0.9.dp.toPx()
                    val inset = strokeW * 0.5f
                    drawRoundRect(
                        brush = Brush.verticalGradient(
                            if (isDark) {
                                listOf(
                                    Color.White.copy(alpha = 0.54f * m),
                                    Color.White.copy(alpha = 0.22f * m),
                                    Color.White.copy(alpha = 0.36f * m)
                                )
                            } else {
                                listOf(
                                    Color.Black.copy(alpha = 0.14f * m),
                                    Color.Black.copy(alpha = 0.10f * m),
                                    Color.Black.copy(alpha = 0.21f * m)
                                )
                            }
                        ),
                        topLeft = Offset(inset, inset),
                        size = androidx.compose.ui.geometry.Size(
                            (size.width - strokeW).coerceAtLeast(2f),
                            (size.height - strokeW).coerceAtLeast(2f)
                        ),
                        cornerRadius = CornerRadius(
                            (cRadius - inset).coerceAtLeast(1f),
                            (cRadius - inset).coerceAtLeast(1f)
                        ),
                        style = Stroke(width = strokeW)
                    )
                }
        )
    }
}

/**
 * Crystal-clear iOS 26 card surface (used for course cards & preview cards):
 * - Zero drop shadow on regular content cards (pure luminance hierarchy).
 * - With wallpaper or Liquid Glass: crisp translucent glass fill + 0.6dp directional top specular rim.
 */
@Composable
fun Modifier.iosCardSurface(
    liquidGlassEnabled: Boolean,
    highlighted: Boolean = false,
    cornerRadius: Dp = 16.dp,
    hasWallpaper: Boolean = false
): Modifier {
    val palette = LocalGlassPalette.current
    val shape = RoundedCornerShape(cornerRadius)

    if (hasWallpaper || liquidGlassEnabled) {
        val fillColor = if (palette.isDark) {
            if (hasWallpaper) {
                if (highlighted) Color(0xFF1C1C1E).copy(alpha = 0.74f) else Color(0xFF1C1C1E).copy(alpha = 0.62f)
            } else {
                if (highlighted) Color(0xFF222225) else Color(0xFF1C1C1E)
            }
        } else {
            if (hasWallpaper) {
                if (highlighted) Color.White.copy(alpha = 0.84f) else Color.White.copy(alpha = 0.74f)
            } else {
                Color.White
            }
        }
        val borderBrush = if (hasWallpaper) {
            if (palette.isDark) {
                Brush.linearGradient(
                    listOf(
                        Color.White.copy(alpha = 0.28f),
                        Color.White.copy(alpha = 0.08f),
                        Color.White.copy(alpha = 0.16f)
                    )
                )
            } else {
                Brush.linearGradient(
                    listOf(
                        Color.White.copy(alpha = 0.82f),
                        Color.White.copy(alpha = 0.30f),
                        Color.Black.copy(alpha = 0.05f)
                    )
                )
            }
        } else {
            if (palette.isDark) {
                Brush.verticalGradient(
                    listOf(
                        Color.White.copy(alpha = 0.14f),
                        Color.White.copy(alpha = 0.04f)
                    )
                )
            } else {
                Brush.verticalGradient(
                    listOf(
                        Color.White.copy(alpha = 0.90f),
                        Color.Black.copy(alpha = 0.05f)
                    )
                )
            }
        }
        return this
            .clip(shape)
            .background(fillColor)
            .border(BorderStroke(0.6.dp, borderBrush), shape)
    }

    return this
        .clip(shape)
        .background(palette.solidCard)
}

/**
 * Reusable iOS 26 Liquid Glass Pebble surface modifier (matches Apple Photos circular toolbar buttons):
 * - Crystal luminous glass fill + crisp 360° silver/white double-contour rim + soft floating diffuse shadow
 * - Tactile liquid swell on press (`scale -> 1.09f`)
 */
@Composable
fun Modifier.iosGlassPebbleSurface(
    liquidGlassEnabled: Boolean,
    shape: Shape = CircleShape,
    isPressed: Boolean = false,
    accentFill: Color? = null
): Modifier {
    val palette = LocalGlassPalette.current
    val scale by animateFloatAsState(
        targetValue = if (isPressed) (if (liquidGlassEnabled) 1.09f else 0.94f) else 1f,
        animationSpec = spring(dampingRatio = 0.72f, stiffness = 480f),
        label = "iosGlassPebbleScale"
    )

    if (accentFill != null) {
        val rimColor = if (palette.isDark) Color.White.copy(alpha = 0.34f) else Color.White.copy(alpha = 0.65f)
        return this
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .shadow(
                elevation = if (liquidGlassEnabled) 6.dp else 2.dp,
                shape = shape,
                ambientColor = Color.Black.copy(alpha = if (palette.isDark) 0.38f else 0.12f),
                spotColor = Color.Black.copy(alpha = if (palette.isDark) 0.44f else 0.16f)
            )
            .clip(shape)
            .background(accentFill)
            .border(BorderStroke(0.8.dp, rimColor), shape)
    }

    if (!liquidGlassEnabled) {
        val flatBg = if (palette.isDark) Color(0x26FFFFFF) else Color(0x12000000)
        return this
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .clip(shape)
            .background(flatBg)
    }

    val fillBrush = if (palette.isDark) {
        Brush.verticalGradient(
            listOf(
                Color(0xFF36363C).copy(alpha = if (isPressed) 0.90f else 0.80f),
                Color(0xFF222226).copy(alpha = if (isPressed) 0.92f else 0.84f)
            )
        )
    } else {
        Brush.verticalGradient(
            listOf(
                Color.White.copy(alpha = if (isPressed) 0.98f else 0.92f),
                Color(0xFFF5F6FA).copy(alpha = if (isPressed) 0.92f else 0.82f)
            )
        )
    }

    val outerRimBrush = if (palette.isDark) {
        Brush.verticalGradient(
            listOf(
                Color.White.copy(alpha = 0.36f),
                Color.White.copy(alpha = 0.14f),
                Color.White.copy(alpha = 0.24f)
            )
        )
    } else {
        Brush.verticalGradient(
            listOf(
                Color.Black.copy(alpha = 0.08f),
                Color.Black.copy(alpha = 0.10f),
                Color.Black.copy(alpha = 0.14f)
            )
        )
    }

    val innerGlowBrush = if (palette.isDark) {
        Brush.verticalGradient(
            listOf(
                Color.White.copy(alpha = 0.20f),
                Color.Transparent
            )
        )
    } else {
        Brush.verticalGradient(
            listOf(
                Color.White.copy(alpha = 0.92f),
                Color.White.copy(alpha = 0.10f),
                Color.White.copy(alpha = 0.45f)
            )
        )
    }

    return this
        .graphicsLayer {
            scaleX = scale
            scaleY = scale
        }
        .shadow(
            elevation = if (isPressed) 8.dp else 5.5.dp,
            shape = shape,
            ambientColor = Color.Black.copy(alpha = if (palette.isDark) 0.40f else 0.08f),
            spotColor = Color.Black.copy(alpha = if (palette.isDark) 0.46f else 0.11f)
        )
        .clip(shape)
        .background(fillBrush)
        .drawWithContent {
            drawContent()
            // Subtle inner specular highlight ring inside the crisp outer glass hairline
            val innerInset = 1.15.dp.toPx()
            val radius = (minOf(size.width, size.height) * 0.5f - innerInset).coerceAtLeast(1f)
            drawRoundRect(
                brush = innerGlowBrush,
                topLeft = Offset(innerInset, innerInset),
                size = androidx.compose.ui.geometry.Size(
                    (size.width - innerInset * 2f).coerceAtLeast(2f),
                    (size.height - innerInset * 2f).coerceAtLeast(2f)
                ),
                cornerRadius = CornerRadius(radius, radius),
                style = Stroke(width = 0.95.dp.toPx())
            )
        }
        .border(BorderStroke(0.8.dp, outerRimBrush), shape)
}

/**
 * Unified iOS 26 circular top-bar action button:
 * - 36dp Liquid Glass Pebble surface with crisp 360° glass rim, inner specular ring & soft diffuse shadow
 * - Wrapped in >=48dp touch target with iOS 26 liquid press swell (`1.09f`)
 */
@Composable
fun IosCircleIconButton(
    icon: ImageVector,
    contentDescription: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    tint: Color = LocalGlassPalette.current.accent,
    circleSize: Dp = 36.dp
) {
    val palette = LocalGlassPalette.current
    val liquidGlass = LocalLiquidGlassEnabled.current
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()

    Box(
        modifier = modifier
            .size(48.dp)
            .clip(CircleShape)
            .clickable(
                interactionSource = interactionSource,
                indication = null,
                enabled = enabled,
                onClick = onClick
            ),
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .size(circleSize)
                .iosGlassPebbleSurface(
                    liquidGlassEnabled = liquidGlass,
                    shape = CircleShape,
                    isPressed = isPressed && enabled
                ),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = icon,
                contentDescription = contentDescription,
                tint = if (enabled) tint else palette.textTertiary,
                modifier = Modifier.size(18.dp)
            )
        }
    }
}

data class LiquidGlassMenuItem(
    val label: String,
    val icon: ImageVector? = null,
    val selected: Boolean = false,
    val isSecondary: Boolean = false,
    val isDestructive: Boolean = false,
    val dividerAfter: Boolean = false,
    val onClick: () -> Unit
)

/**
 * iOS 26 Photos-style Morphing Liquid Glass Popover Menu:
 * - Morphs directly out of the circular top-right anchor button (water droplet -> 24dp rounded glass card)
 *   and smoothly collapses back into the button on dismiss (with delayed content fade)
 * - Real-time AGSL optical backdrop refraction + crystal blur of live `backdropLayer` behind the menu (API 33+)
 * - Supports both tapping items AND pressing + vertical finger drag scrubbing with a sliding capsule highlight
 */
@Composable
fun LiquidGlassPopoverMenu(
    expanded: Boolean,
    onDismiss: () -> Unit,
    items: List<LiquidGlassMenuItem>,
    anchorTopRightInRoot: Offset,
    backdropLayer: GraphicsLayer,
    backdropRootOffset: Offset,
    liquidGlassEnabled: Boolean,
    morphAnim: Animatable<Float, AnimationVector1D>,
    modifier: Modifier = Modifier,
    menuWidth: Dp = 236.dp
) {
    val palette = LocalGlassPalette.current
    val density = LocalDensity.current
    val haptic = LocalHapticFeedback.current
    val useRealGlass = liquidGlassEnabled && LiquidGlassSupport.isAgslSupported

    LaunchedEffect(expanded) {
        if (expanded) {
            morphAnim.animateTo(
                targetValue = 1f,
                animationSpec = spring(dampingRatio = 0.78f, stiffness = 420f)
            )
        } else {
            morphAnim.animateTo(
                targetValue = 0f,
                animationSpec = spring(dampingRatio = 0.86f, stiffness = 540f)
            )
        }
    }

    val isMorphing by remember {
        derivedStateOf { morphAnim.value > 0.008f }
    }
    if (!expanded && !isMorphing) return

    BackHandler(enabled = expanded) {
        onDismiss()
    }

    val menuWidthPx = with(density) { menuWidth.toPx() }
    val itemHeightDp = 46.dp
    val itemHeightPx = with(density) { itemHeightDp.toPx() }
    val listPadV = 8.dp
    val listPadVPx = with(density) { listPadV.toPx() }
    val edgeMarginPx = with(density) { 14.dp.toPx() }

    var menuRootOffset by remember { mutableStateOf(Offset.Zero) }
    var menuSize by remember { mutableStateOf(IntSize.Zero) }
    var hoveredIdx by remember { mutableIntStateOf(-1) }

    val glassVeilBrush = if (palette.isDark) {
        Brush.verticalGradient(
            listOf(
                Color(0xFF28282E).copy(alpha = if (useRealGlass) 0.58f else 0.94f),
                Color(0xFF1A1A1E).copy(alpha = if (useRealGlass) 0.68f else 0.96f)
            )
        )
    } else {
        Brush.verticalGradient(
            listOf(
                Color.White.copy(alpha = if (useRealGlass) 0.66f else 0.95f),
                Color(0xFFF6F7FB).copy(alpha = if (useRealGlass) 0.50f else 0.93f)
            )
        )
    }

    val outerRimBrush = if (palette.isDark) {
        Brush.verticalGradient(
            listOf(
                Color.White.copy(alpha = 0.42f),
                Color.White.copy(alpha = 0.16f),
                Color.White.copy(alpha = 0.28f)
            )
        )
    } else {
        Brush.verticalGradient(
            listOf(
                Color.Black.copy(alpha = 0.11f),
                Color.Black.copy(alpha = 0.10f),
                Color.Black.copy(alpha = 0.18f)
            )
        )
    }

    val hoverPillColor = if (palette.isDark) Color.White.copy(alpha = 0.15f) else Color.Black.copy(alpha = 0.08f)

    BoxWithConstraints(
        modifier = modifier.fillMaxSize()
    ) {
        val screenWidthPx = with(density) { maxWidth.toPx() }
        val screenHeightPx = with(density) { maxHeight.toPx() }
        var hostRootOffset by remember { mutableStateOf(Offset.Zero) }

        val targetLeftPx = if (anchorTopRightInRoot != Offset.Zero) {
            (anchorTopRightInRoot.x - hostRootOffset.x - menuWidthPx)
                .coerceIn(edgeMarginPx, (screenWidthPx - menuWidthPx - edgeMarginPx).coerceAtLeast(edgeMarginPx))
        } else {
            (screenWidthPx - menuWidthPx - edgeMarginPx).coerceAtLeast(edgeMarginPx)
        }
        val targetTopPx = if (anchorTopRightInRoot != Offset.Zero) {
            (anchorTopRightInRoot.y - hostRootOffset.y)
                .coerceIn(edgeMarginPx, (screenHeightPx - 260f).coerceAtLeast(edgeMarginPx))
        } else {
            with(density) { 56.dp.toPx() }
        }

        // Full-screen transparent scrim catches outside taps to morph-close the menu
        Box(
            modifier = Modifier
                .fillMaxSize()
                .onGloballyPositioned { coords ->
                    val pos = coords.positionInRoot()
                    if ((pos - hostRootOffset).getDistanceSquared() > 1f) {
                        hostRootOffset = pos
                    }
                }
                .pointerInput(expanded) {
                    if (expanded) {
                        detectTapGestures(onTap = { onDismiss() })
                    }
                }
        )

        // Morphing iOS 26 Liquid Glass Popover Card
        Box(
            modifier = Modifier
                .offset { IntOffset(targetLeftPx.roundToInt(), targetTopPx.roundToInt()) }
                .width(menuWidth)
                .onGloballyPositioned { coords ->
                    val pos = coords.positionInRoot()
                    if ((pos - menuRootOffset).getDistanceSquared() > 1f) {
                        menuRootOffset = pos
                    }
                    if (coords.size != menuSize) {
                        menuSize = coords.size
                    }
                }
                .graphicsLayer {
                    val m = morphAnim.value.coerceIn(0f, 1f)
                    val cornerDp = lerpFloat(76f, 24f, m).dp
                    val liveShape = RoundedCornerShape(cornerDp)
                    transformOrigin = TransformOrigin(0.90f, 0.04f)
                    scaleX = lerpFloat(0.18f, 1.0f, m)
                    scaleY = lerpFloat(0.15f, 1.0f, m)
                    alpha = (m * 2.5f).coerceIn(0f, 1f)
                    shadowElevation = (20.dp * m).toPx()
                    shape = liveShape
                    clip = true
                    ambientShadowColor = Color.Black.copy(alpha = if (palette.isDark) 0.46f else 0.13f)
                    spotShadowColor = Color.Black.copy(alpha = if (palette.isDark) 0.54f else 0.20f)
                }
        ) {
            // Layer 1: Real-time AGSL optical refraction & crystal blur of screen content behind the menu
            if (useRealGlass && menuSize.width > 0 && menuSize.height > 0) {
                RealLensBlurBackdrop(
                    backdropLayer = backdropLayer,
                    relativeOffsetProvider = { menuRootOffset - backdropRootOffset },
                    size = menuSize,
                    cornerRadius = 24.dp,
                    isDark = palette.isDark,
                    blurDp = 8.dp,
                    refractionHeightDp = 22.dp,
                    refractionAmountDp = 28.dp,
                    dispersionDp = 3.4.dp,
                    centerMagnify = 1.045f,
                    vibrancySat = if (palette.isDark) 1.46f else 1.38f,
                    highlightStrength = if (palette.isDark) 0.30f else 0.42f,
                    modifier = Modifier.matchParentSize()
                )
            }

            // Layer 2: Luminous translucent glass veil + double-contour glass rim
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .background(glassVeilBrush)
                    .drawBehind {
                        val m = morphAnim.value.coerceIn(0f, 1f)
                        val cPx = lerpFloat(76f, 24f, m).dp.toPx().coerceAtMost(minOf(size.width, size.height) * 0.5f)
                        val innerInset = 1.4.dp.toPx()
                        val innerR = (cPx - innerInset).coerceAtLeast(1f)
                        // Bright inner specular glass contour
                        drawRoundRect(
                            brush = Brush.verticalGradient(
                                if (palette.isDark) {
                                    listOf(
                                        Color.White.copy(alpha = 0.22f),
                                        Color.White.copy(alpha = 0.04f),
                                        Color.White.copy(alpha = 0.12f)
                                    )
                                } else {
                                    listOf(
                                        Color.White.copy(alpha = 0.90f),
                                        Color.White.copy(alpha = 0.20f),
                                        Color.White.copy(alpha = 0.55f)
                                    )
                                }
                            ),
                            topLeft = Offset(innerInset, innerInset),
                            size = androidx.compose.ui.geometry.Size(
                                (size.width - innerInset * 2f).coerceAtLeast(2f),
                                (size.height - innerInset * 2f).coerceAtLeast(2f)
                            ),
                            cornerRadius = CornerRadius(innerR, innerR),
                            style = Stroke(width = 1.0.dp.toPx())
                        )
                        // Crisp outermost 360° glass hairline border
                        val strokeW = 0.9.dp.toPx()
                        val inset = strokeW * 0.5f
                        drawRoundRect(
                            brush = outerRimBrush,
                            topLeft = Offset(inset, inset),
                            size = androidx.compose.ui.geometry.Size(
                                (size.width - strokeW).coerceAtLeast(2f),
                                (size.height - strokeW).coerceAtLeast(2f)
                            ),
                            cornerRadius = CornerRadius((cPx - inset).coerceAtLeast(1f), (cPx - inset).coerceAtLeast(1f)),
                            style = Stroke(width = strokeW)
                        )
                    }
            )

            // Layer 3: Menu items with delayed droplet reveal + vertical finger drag-scrubbing highlight pill
            val hoverOffsetY by animateDpAsState(
                targetValue = if (hoveredIdx >= 0) listPadV + itemHeightDp * hoveredIdx else listPadV,
                animationSpec = spring(dampingRatio = 0.78f, stiffness = 520f),
                label = "menuHoverPillY"
            )
            val hoverAlpha by animateFloatAsState(
                targetValue = if (hoveredIdx >= 0) 1f else 0f,
                animationSpec = tween(110),
                label = "menuHoverPillAlpha"
            )

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .graphicsLayer {
                        val m = morphAnim.value.coerceIn(0f, 1f)
                        // Text fades in AFTER the droplet blooms and dissolves BEFORE collapsing back
                        alpha = ((m - 0.28f) / 0.72f).coerceIn(0f, 1f)
                    }
                    .pointerInput(items) {
                        if (items.isEmpty()) return@pointerInput
                        awaitEachGesture {
                            val down = awaitFirstDown(requireUnconsumed = false)
                            fun indexAt(y: Float): Int {
                                val relY = y - listPadVPx
                                if (relY < 0f || relY >= items.size * itemHeightPx) return -1
                                return (relY / itemHeightPx).toInt().coerceIn(0, items.lastIndex)
                            }
                            var activeIdx = indexAt(down.position.y)
                            hoveredIdx = activeIdx
                            down.consume()

                            while (true) {
                                val event = awaitPointerEvent()
                                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                if (!change.pressed) {
                                    change.consume()
                                    break
                                }
                                val nextIdx = indexAt(change.position.y)
                                if (nextIdx != activeIdx) {
                                    activeIdx = nextIdx
                                    hoveredIdx = nextIdx
                                    if (nextIdx >= 0) {
                                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    }
                                }
                                change.consume()
                            }

                            val chosen = hoveredIdx
                            hoveredIdx = -1
                            if (chosen in items.indices) {
                                onDismiss()
                                items[chosen].onClick()
                            }
                        }
                    }
            ) {
                // Smooth sliding capsule highlight pill behind the hovered/pressed row (matching iOS 26 Photos)
                if (hoverAlpha > 0.01f) {
                    Box(
                        modifier = Modifier
                            .offset(y = hoverOffsetY)
                            .fillMaxWidth()
                            .padding(horizontal = 8.dp, vertical = 2.dp)
                            .height(itemHeightDp - 4.dp)
                            .graphicsLayer { alpha = hoverAlpha }
                            .clip(RoundedCornerShape(14.dp))
                            .background(hoverPillColor)
                    )
                }

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = listPadV)
                ) {
                    items.forEachIndexed { idx, item ->
                        val textColor = when {
                            item.isDestructive -> palette.danger
                            item.selected -> palette.accent
                            item.isSecondary -> palette.textSecondary
                            else -> palette.textPrimary
                        }
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(itemHeightDp)
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .padding(horizontal = 16.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                if (item.icon != null) {
                                    Icon(
                                        imageVector = item.icon,
                                        contentDescription = null,
                                        tint = textColor,
                                        modifier = Modifier.size(18.dp)
                                    )
                                    Spacer(modifier = Modifier.width(11.dp))
                                }
                                Text(
                                    text = item.label,
                                    color = textColor,
                                    fontSize = 15.sp,
                                    fontWeight = if (item.selected) FontWeight.SemiBold else FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f)
                                )
                                if (item.selected) {
                                    Spacer(modifier = Modifier.width(8.dp))
                                    Text(
                                        text = "✓",
                                        color = palette.accent,
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                }
                            }
                            if (item.dividerAfter && idx < items.lastIndex) {
                                HorizontalDivider(
                                    thickness = 0.6.dp,
                                    color = if (palette.isDark) Color.White.copy(alpha = 0.12f) else Color.Black.copy(alpha = 0.08f),
                                    modifier = Modifier
                                        .align(Alignment.BottomCenter)
                                        .padding(horizontal = 14.dp)
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * Floating iOS 26 Liquid Glass container (Bottom Floating Capsule Tab Bar):
 * - Real-time AGSL optical refraction + chromatic dispersion + vibrancy + frosted blur on API 33+
 * - Crisp dual-sided specular rim + soft floating elevation shadow
 */
@Composable
fun FloatingGlassBar(
    backdropLayer: GraphicsLayer,
    backdropRootOffset: Offset,
    liquidGlassEnabled: Boolean,
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 31.dp,
    shape: Shape = RoundedCornerShape(cornerRadius),
    unscaledRootOffsetProvider: (() -> Offset)? = null,
    content: @Composable BoxScope.() -> Unit
) {
    val palette = LocalGlassPalette.current
    val useRealGlass = liquidGlassEnabled && LiquidGlassSupport.isAgslSupported

    var measuredRootOffset by remember { mutableStateOf(Offset.Zero) }
    var barSize by remember { mutableStateOf(IntSize.Zero) }

    // Crystal-clear iOS 26 glass veil (light translucent tint so magnified & warped page content shines clearly)
    val glassVeilBrush = if (palette.isDark) {
        Brush.verticalGradient(
            listOf(
                Color(0xFF1F1F24).copy(alpha = 0.34f),
                Color(0xFF121215).copy(alpha = 0.44f)
            )
        )
    } else {
        Brush.verticalGradient(
            listOf(
                Color.White.copy(alpha = 0.32f),
                Color.White.copy(alpha = 0.18f)
            )
        )
    }
    val rimBrush = if (palette.isDark) {
        Brush.verticalGradient(
            listOf(
                Color.White.copy(alpha = 0.38f),
                Color.White.copy(alpha = 0.14f),
                Color.White.copy(alpha = 0.24f)
            )
        )
    } else {
        // Crisp 360° cool silver-gray glass hairline border (visible on white/light backgrounds like Apple iOS 26)
        Brush.verticalGradient(
            listOf(
                Color.Black.copy(alpha = 0.10f),
                Color.Black.copy(alpha = 0.11f),
                Color.Black.copy(alpha = 0.15f)
            )
        )
    }

    Box(
        modifier = modifier
            .shadow(
                elevation = if (palette.isDark) 14.dp else 10.dp,
                shape = shape,
                ambientColor = Color.Black.copy(alpha = if (palette.isDark) 0.42f else 0.08f),
                spotColor = Color.Black.copy(alpha = if (palette.isDark) 0.48f else 0.11f)
            )
            .onGloballyPositioned { coords ->
                if (unscaledRootOffsetProvider == null) {
                    val pos = coords.positionInRoot()
                    if ((pos - measuredRootOffset).getDistanceSquared() > 1f) {
                        measuredRootOffset = pos
                    }
                }
                if (coords.size != barSize) {
                    barSize = coords.size
                }
            }
            .clip(shape)
    ) {
        if (useRealGlass && barSize.width > 0 && barSize.height > 0) {
            RealLensBlurBackdrop(
                backdropLayer = backdropLayer,
                relativeOffsetProvider = {
                    val rootPos = unscaledRootOffsetProvider?.invoke() ?: measuredRootOffset
                    rootPos - backdropRootOffset
                },
                size = barSize,
                cornerRadius = cornerRadius,
                isDark = palette.isDark,
                blurDp = 4.5.dp,
                refractionHeightDp = 24.dp,
                refractionAmountDp = 38.dp,
                dispersionDp = 4.2.dp,
                centerMagnify = 1.07f,
                vibrancySat = if (palette.isDark) 1.56f else 1.48f,
                highlightStrength = if (palette.isDark) 0.30f else 0.40f,
                modifier = Modifier.matchParentSize()
            )
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .background(glassVeilBrush)
                    .border(BorderStroke(0.8.dp, rimBrush), shape)
            )
        } else if (liquidGlassEnabled) {
            val fallbackGlassBrush = if (palette.isDark) {
                Brush.verticalGradient(
                    listOf(
                        Color(0xFF2A2A2F).copy(alpha = 0.88f),
                        Color(0xFF1A1A1E).copy(alpha = 0.92f)
                    )
                )
            } else {
                Brush.verticalGradient(
                    listOf(
                        Color.White.copy(alpha = 0.92f),
                        Color(0xFFF6F7FB).copy(alpha = 0.86f)
                    )
                )
            }
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .background(fallbackGlassBrush)
                    .border(BorderStroke(0.8.dp, rimBrush), shape)
            )
        } else {
            val solidFill = if (palette.isDark) Color(0xFF1C1C1E).copy(alpha = 0.96f) else Color.White.copy(alpha = 0.97f)
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .background(solidFill)
                    .border(BorderStroke(0.5.dp, palette.solidCardBorder), shape)
            )
        }

        content()
    }
}

/**
 * iOS 26 Interactive Liquid Glass Selector Lens Pill (选框透镜):
 * - Used for the Bottom Tab Bar sliding pill, Week Date Strip sliding pill, and Segmented Controls.
 * - At rest: luminous elevated glass capsule with Fresnel top-left specular rim.
 * - While pressed / scrubbing (`isInteractive = true`): inflates into a real AGSL optical lens droplet
 *   that bends, magnifies, and disperses the content & icons captured in `backdropLayer` directly beneath it!
 */
@Composable
fun LiquidGlassLensPill(
    backdropLayer: GraphicsLayer?,
    relativeOffset: Offset,
    liquidGlassEnabled: Boolean,
    isInteractive: Boolean,
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 28.dp,
    shape: Shape = RoundedCornerShape(cornerRadius),
    scaleX: Float = 1f,
    scaleY: Float = 1f
) {
    val palette = LocalGlassPalette.current
    val useAgslLens = liquidGlassEnabled && LiquidGlassSupport.isAgslSupported && backdropLayer != null
    var pillSize by remember { mutableStateOf(IntSize.Zero) }

    val elevationDp by animateDpAsState(
        targetValue = when {
            !liquidGlassEnabled -> 1.5.dp
            isInteractive -> if (palette.isDark) 10.dp else 8.dp
            else -> if (palette.isDark) 4.dp else 3.dp
        },
        animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMedium),
        label = "lensPillElevation"
    )

    val fillBrush = when {
        !liquidGlassEnabled -> SolidColor(palette.solidCard)
        isInteractive -> if (palette.isDark) {
            Brush.verticalGradient(
                listOf(
                    Color.White.copy(alpha = 0.16f),
                    Color.White.copy(alpha = 0.06f),
                    Color.White.copy(alpha = 0.11f)
                )
            )
        } else {
            Brush.verticalGradient(
                listOf(
                    Color.White.copy(alpha = 0.56f),
                    Color.White.copy(alpha = 0.24f),
                    Color.White.copy(alpha = 0.42f)
                )
            )
        }
        else -> if (palette.isDark) {
            Brush.verticalGradient(
                listOf(
                    Color.White.copy(alpha = 0.19f),
                    Color.White.copy(alpha = 0.11f)
                )
            )
        } else {
            Brush.verticalGradient(
                listOf(
                    Color.White.copy(alpha = 0.90f),
                    Color.White.copy(alpha = 0.72f)
                )
            )
        }
    }

    val rimBrush = if (palette.isDark) {
        Brush.linearGradient(
            listOf(
                Color.White.copy(alpha = if (isInteractive) 0.58f else 0.34f),
                Color.White.copy(alpha = 0.08f),
                Color.White.copy(alpha = if (isInteractive) 0.32f else 0.18f)
            )
        )
    } else {
        Brush.linearGradient(
            listOf(
                Color.White.copy(alpha = if (isInteractive) 1.0f else 0.95f),
                Color.White.copy(alpha = if (isInteractive) 0.48f else 0.32f),
                Color.Black.copy(alpha = if (isInteractive) 0.10f else 0.07f)
            )
        )
    }

    Box(
        modifier = modifier
            .graphicsLayer {
                this.scaleX = scaleX
                this.scaleY = scaleY
            }
            .shadow(
                elevation = elevationDp,
                shape = shape,
                ambientColor = Color.Black.copy(alpha = if (palette.isDark) 0.38f else 0.07f),
                spotColor = Color.Black.copy(alpha = if (palette.isDark) 0.45f else 0.11f)
            )
            .onGloballyPositioned { coords ->
                pillSize = coords.size
            }
            .clip(shape)
    ) {
        if (useAgslLens && pillSize.width > 0 && pillSize.height > 0 && backdropLayer != null) {
            RealLensBlurBackdrop(
                backdropLayer = backdropLayer,
                relativeOffsetProvider = { relativeOffset },
                size = pillSize,
                cornerRadius = cornerRadius,
                isDark = palette.isDark,
                blurDp = if (isInteractive) 1.4.dp else 3.5.dp,
                refractionHeightDp = if (isInteractive) 14.dp else 9.dp,
                refractionAmountDp = if (isInteractive) 20.dp else 9.dp,
                dispersionDp = if (isInteractive) 3.4.dp else 1.4.dp,
                vibrancySat = if (isInteractive) 1.38f else 1.20f,
                highlightStrength = if (isInteractive) (if (palette.isDark) 0.42f else 0.56f) else (if (palette.isDark) 0.22f else 0.30f),
                modifier = Modifier.matchParentSize()
            )
        }
        Box(
            modifier = Modifier
                .matchParentSize()
                .background(fillBrush)
                .then(
                    if (liquidGlassEnabled) {
                        Modifier.border(
                            BorderStroke(if (isInteractive) 1.0.dp else 0.75.dp, rimBrush),
                            shape
                        )
                    } else {
                        Modifier.border(BorderStroke(0.5.dp, palette.solidCardBorder), shape)
                    }
                )
        )
    }
}

/**
 * Reusable iOS 26 Liquid Glass Segmented Control (分段选框):
 * - At rest: crisp inset indicator capsule matching iOS 26
 * - On press / drag / tap-flight: morphs into an overflowing crystal-clear Liquid Glass droplet
 *   with velocity squash & stretch, optical magnification, curved rim refraction & RGB dispersion
 */
@Composable
fun LiquidGlassSegmentedControl(
    options: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    height: Dp = 38.dp,
    cornerRadius: Dp = 99.dp,
    fontSize: Dp = 13.dp,
    useAccentForSelected: Boolean = false,
    surroundingColor: Color? = null
) {
    if (options.isEmpty()) return
    val palette = LocalGlassPalette.current
    val liquidGlass = LocalLiquidGlassEnabled.current
    val density = LocalDensity.current
    val haptic = LocalHapticFeedback.current
    val touchSlop = LocalViewConfiguration.current.touchSlop
    val scope = rememberCoroutineScope()

    val count = options.size
    val safeSelected = selectedIndex.coerceIn(0, count - 1)
    val trackShape = RoundedCornerShape(cornerRadius)
    val pillCorner = (cornerRadius.value - 3f).coerceAtLeast(8f).dp
    val pillShape = RoundedCornerShape(pillCorner)
    val effectiveSurrounding = surroundingColor ?: palette.background

    val trackBg = if (palette.isDark) Color(0x26FFFFFF) else Color(0x12000000)
    val trackRim = if (palette.isDark) Color.White.copy(alpha = 0.12f) else Color.White.copy(alpha = 0.55f)
    val restPillColor = if (palette.isDark) Color.White.copy(alpha = 0.18f) else Color.White

    BoxWithConstraints(
        modifier = modifier
            .fillMaxWidth()
            .height(height)
    ) {
        val outerPadDp = 3.dp
        val outerPadPx = with(density) { outerPadDp.toPx() }
        val totalHeightPx = with(density) { height.toPx() }
        val innerHeightPx = (totalHeightPx - outerPadPx * 2f).coerceAtLeast(1f)
        val segWidth = (maxWidth - outerPadDp * 2) / count
        val segWidthPx = with(density) { segWidth.toPx() }
        val maxOffsetPx = (segWidthPx * (count - 1)).coerceAtLeast(0f)

        val indicatorOffsetPx = remember { Animatable(safeSelected * segWidthPx) }
        var isDragging by remember { mutableStateOf(false) }
        var hoverIndex by remember { mutableIntStateOf(safeSelected) }
        val physics = rememberLiquidGlassDropletPhysics(maxOverscrollDp = 4.dp)
        val segCompositeLayer = rememberGraphicsLayer()
        val isDropletActive by remember {
            derivedStateOf { liquidGlass && physics.morph.value > 0.005f }
        }

        LaunchedEffect(safeSelected, segWidthPx) {
            if (!isDragging && segWidthPx > 0f) {
                hoverIndex = safeSelected
                indicatorOffsetPx.animateTo(
                    targetValue = safeSelected * segWidthPx,
                    animationSpec = spring(
                        dampingRatio = 0.80f,
                        stiffness = 440f
                    )
                )
            }
        }

        val textSp = fontSize.value.sp
        val selectedTextColor = if (useAccentForSelected) palette.accent else palette.textPrimary

        Box(
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    val shift = physics.overscrollPx.value * 0.14f
                    translationX = shift
                }
                .pointerInput(segWidthPx, count) {
                    if (segWidthPx <= 0f) return@pointerInput
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        val downX = (down.position.x - outerPadPx).coerceIn(0f, maxOffsetPx + segWidthPx)
                        physics.onPressDown()
                        var hasDragged = false
                        var totalDragX = 0f
                        var unclampedX = indicatorOffsetPx.value
                        var lastTimeMs = down.uptimeMillis

                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) {
                                change.consume()
                                break
                            }
                            val dx = change.positionChange().x
                            val dtMs = (change.uptimeMillis - lastTimeMs).coerceAtLeast(1L)
                            lastTimeMs = change.uptimeMillis
                            totalDragX += dx

                            if (!hasDragged && abs(totalDragX) > touchSlop) {
                                hasDragged = true
                                isDragging = true
                                val grabbedInside = downX in indicatorOffsetPx.value..(indicatorOffsetPx.value + segWidthPx)
                                unclampedX = if (grabbedInside) {
                                    indicatorOffsetPx.value + totalDragX
                                } else {
                                    (change.position.x - outerPadPx) - segWidthPx * 0.5f
                                }
                                val excess = when {
                                    unclampedX < 0f -> unclampedX
                                    unclampedX > maxOffsetPx -> unclampedX - maxOffsetPx
                                    else -> 0f
                                }
                                physics.onDragStep(totalDragX, dtMs, excess)
                                val clamped = unclampedX.coerceIn(0f, maxOffsetPx)
                                scope.launch { indicatorOffsetPx.snapTo(clamped) }
                                val idx = ((clamped + segWidthPx * 0.5f) / segWidthPx).toInt().coerceIn(0, count - 1)
                                if (idx != hoverIndex) {
                                    hoverIndex = idx
                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                }
                                change.consume()
                            } else if (hasDragged && dx != 0f) {
                                unclampedX += dx
                                val excess = when {
                                    unclampedX < 0f -> unclampedX
                                    unclampedX > maxOffsetPx -> unclampedX - maxOffsetPx
                                    else -> 0f
                                }
                                physics.onDragStep(dx, dtMs, excess)
                                val clamped = unclampedX.coerceIn(0f, maxOffsetPx)
                                scope.launch { indicatorOffsetPx.snapTo(clamped) }
                                val idx = ((clamped + segWidthPx * 0.5f) / segWidthPx).toInt().coerceIn(0, count - 1)
                                if (idx != hoverIndex) {
                                    hoverIndex = idx
                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                }
                                change.consume()
                            }
                        }

                        val prevIdx = safeSelected
                        val targetIdx = if (hasDragged) {
                            isDragging = false
                            ((indicatorOffsetPx.value + segWidthPx * 0.5f) / segWidthPx)
                                .toInt()
                                .coerceIn(0, count - 1)
                        } else {
                            (downX / segWidthPx).toInt().coerceIn(0, count - 1)
                        }
                        hoverIndex = targetIdx
                        physics.onRelease(wasDrag = hasDragged, jumpSteps = abs(targetIdx - prevIdx))
                        onSelect(targetIdx)
                        scope.launch {
                            indicatorOffsetPx.animateTo(
                                targetValue = targetIdx * segWidthPx,
                                animationSpec = spring(
                                    dampingRatio = 0.80f,
                                    stiffness = 440f
                                )
                            )
                        }
                    }
                }
        ) {
            // Composited track + resting pill + unselected & active-clipped labels
            // Single drawContent() per frame (official Compose GraphicsLayer.record pattern)
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .drawWithContent {
                        if (isDropletActive && LiquidGlassSupport.isAgslSupported && size.width >= 1f && size.height >= 1f) {
                            val frameTick = indicatorOffsetPx.value + physics.overscrollPx.value +
                                physics.morph.value + physics.jellyStretch.value
                            if (frameTick.isNaN()) return@drawWithContent
                            segCompositeLayer.record {
                                this@drawWithContent.drawContent()
                            }
                            drawLayer(segCompositeLayer)
                        } else {
                            this@drawWithContent.drawContent()
                        }
                    }
            ) {
                // Track surface (clipped only to itself, never clipping the droplet overlay!)
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .clip(trackShape)
                        .background(trackBg)
                        .then(if (liquidGlass) Modifier.border(BorderStroke(0.5.dp, trackRim), trackShape) else Modifier)
                )

                // Resting indicator pill (fades out seamlessly as transparent crystal droplet emerges)
                Box(
                    modifier = Modifier
                        .padding(outerPadDp)
                        .offset {
                            IntOffset((indicatorOffsetPx.value + physics.overscrollPx.value).roundToInt(), 0)
                        }
                        .width(segWidth)
                        .fillMaxSize()
                        .graphicsLayer {
                            alpha = if (liquidGlass) (1f - physics.morph.value * 1.35f).coerceIn(0f, 1f) else 1f
                        }
                        .shadow(
                            elevation = if (palette.isDark) 2.dp else 1.5.dp,
                            shape = pillShape,
                            ambientColor = Color.Black.copy(alpha = 0.08f),
                            spotColor = Color.Black.copy(alpha = 0.10f)
                        )
                        .clip(pillShape)
                        .background(restPillColor)
                )

                // Unselected labels
                Row(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(outerPadDp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    options.forEach { label ->
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxSize(),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = label,
                                fontSize = textSp,
                                fontWeight = FontWeight.Medium,
                                color = palette.textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }

                // Active labels dynamically clipped to the live lens pill (inside composite so lens refracts them!)
                Row(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(outerPadDp)
                        .drawWithContent {
                            val m = if (liquidGlass) physics.morph.value else 0f
                            val stretch = (1f + physics.jellyStretch.value).coerceIn(0.92f, 1.10f)
                            val cx = indicatorOffsetPx.value + physics.overscrollPx.value + segWidthPx * 0.5f
                            val cy = size.height * 0.5f
                            val scaledW = segWidthPx * lerpFloat(1f, 1.05f, m) * stretch
                            val scaledH = size.height * lerpFloat(1f, 1.18f, m) / sqrt(stretch)
                            val cornerPx = minOf(pillCorner.toPx(), scaledH * 0.5f)
                            val clip = Path().apply {
                                addRoundRect(
                                    RoundRect(
                                        left = cx - scaledW * 0.5f,
                                        top = cy - scaledH * 0.5f,
                                        right = cx + scaledW * 0.5f,
                                        bottom = cy + scaledH * 0.5f,
                                        cornerRadius = CornerRadius(cornerPx, cornerPx)
                                    )
                                )
                            }
                            clipPath(clip) {
                                this@drawWithContent.drawContent()
                            }
                        },
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    options.forEach { label ->
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxSize(),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = label,
                                fontSize = textSp,
                                fontWeight = FontWeight.SemiBold,
                                color = selectedTextColor,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }

            // Overflowing iOS 26 Crystal Liquid Glass Droplet Overlay (ON TOP of text!)
            if (isDropletActive) {
                LiquidGlassDropletOverlay(
                    barCompositeLayer = segCompositeLayer,
                    liquidGlassEnabled = liquidGlass,
                    morphProvider = { physics.morph.value },
                    jellyStretchProvider = { physics.jellyStretch.value },
                    centerXProvider = { outerPadPx + indicatorOffsetPx.value + physics.overscrollPx.value + segWidthPx * 0.5f },
                    centerYProvider = { totalHeightPx * 0.5f },
                    baseWidthPx = segWidthPx,
                    baseHeightPx = innerHeightPx,
                    expandScaleX = 1.05f,
                    expandScaleY = 1.18f,
                    cornerRadiusDp = if (cornerRadius >= 50.dp) null else pillCorner,
                    surroundingColor = effectiveSurrounding,
                    refractionHeightDp = 11.dp,
                    refractionAmountDp = 20.dp,
                    dispersionDp = 3.5.dp,
                    centerMagnify = 1.05f
                )
            }
        }
    }
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
@Composable
private fun RealLensBlurBackdrop(
    backdropLayer: GraphicsLayer,
    relativeOffsetProvider: () -> Offset,
    size: IntSize,
    cornerRadius: Dp,
    isDark: Boolean,
    blurDp: Dp,
    refractionHeightDp: Dp,
    refractionAmountDp: Dp,
    dispersionDp: Dp,
    centerMagnify: Float = 1.0f,
    vibrancySat: Float,
    highlightStrength: Float,
    modifier: Modifier = Modifier
) {
    val density = LocalDensity.current
    val radiusPx = with(density) { cornerRadius.toPx() }
    val blurRadiusPx = with(density) { blurDp.toPx() }
    val refractHeightPx = with(density) { refractionHeightDp.toPx() }
    val refractAmountPx = with(density) { refractionAmountDp.toPx() }
    val dispersionPx = with(density) { dispersionDp.toPx() }
    val rimPx = with(density) { 1.1.dp.toPx() }

    val shader = remember {
        runCatching { RuntimeShader(LIQUID_GLASS_LENS_AGSL) }.getOrNull()
    }
    val renderEffect = remember(
        shader,
        size,
        radiusPx,
        blurRadiusPx,
        isDark,
        refractHeightPx,
        refractAmountPx,
        dispersionPx,
        centerMagnify,
        vibrancySat,
        highlightStrength,
        rimPx
    ) {
        if (shader == null || size.width <= 1 || size.height <= 1) return@remember null
        runCatching {
            shader.setFloatUniform("resolution", size.width.toFloat(), size.height.toFloat())
            shader.setFloatUniform("cornerRadius", radiusPx)
            shader.setFloatUniform("isDark", if (isDark) 1f else 0f)
            shader.setFloatUniform("refractionHeight", refractHeightPx)
            shader.setFloatUniform("refractionAmount", refractAmountPx)
            shader.setFloatUniform("dispersionPx", dispersionPx)
            shader.setFloatUniform("centerMagnify", centerMagnify)
            shader.setFloatUniform("vibrancySat", vibrancySat)
            shader.setFloatUniform("highlightStrength", highlightStrength)
            shader.setFloatUniform("rimPx", rimPx)
            val refract = RenderEffect.createRuntimeShaderEffect(shader, "content")
            val chained = if (blurRadiusPx > 0.5f) {
                val blur = RenderEffect.createBlurEffect(
                    blurRadiusPx,
                    blurRadiusPx,
                    Shader.TileMode.CLAMP
                )
                RenderEffect.createChainEffect(refract, blur)
            } else {
                refract
            }
            chained.asComposeRenderEffect()
        }.getOrNull()
    }

    Box(
        modifier = modifier
            .graphicsLayer {
                this.renderEffect = renderEffect
                clip = true
            }
            .drawBehind {
                runCatching {
                    val rel = relativeOffsetProvider()
                    translate(left = -rel.x, top = -rel.y) {
                        drawLayer(backdropLayer)
                    }
                }
            }
    )
}

/**
 * Clean native iOS Option Tabs (选项卡):
 * - Replaces awkward square/rectangular liquid glass sliders in Settings & compact option rows
 * - Equal-width crisp pill/rounded chips with optional swatch dots, smooth color animation & haptic tick
 */
@Composable
fun IosOptionTabRow(
    options: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    optionDots: List<Color?>? = null,
    height: Dp = 36.dp,
    cornerRadius: Dp = 99.dp,
    fontSize: Dp = 13.dp
) {
    if (options.isEmpty()) return
    val palette = LocalGlassPalette.current
    val haptic = LocalHapticFeedback.current
    val safeSelected = selectedIndex.coerceIn(0, options.lastIndex)
    val chipShape = if (cornerRadius >= 50.dp) CircleShape else RoundedCornerShape(cornerRadius)
    val textSp = fontSize.value.sp

    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        options.forEachIndexed { idx, label ->
            val selected = idx == safeSelected
            val interactionSource = remember { MutableInteractionSource() }
            val isPressed by interactionSource.collectIsPressedAsState()
            val scale by animateFloatAsState(
                targetValue = if (isPressed) 0.96f else 1f,
                animationSpec = spring(dampingRatio = 0.72f, stiffness = Spring.StiffnessMedium),
                label = "iosOptTabScale_$idx"
            )
            val bgColor by animateColorAsState(
                targetValue = when {
                    selected -> palette.accent.copy(alpha = if (palette.isDark) 0.24f else 0.12f)
                    palette.isDark -> Color(0xFF2C2C2E)
                    else -> Color(0xFFF2F2F7)
                },
                animationSpec = tween(160),
                label = "iosOptTabBg_$idx"
            )
            val borderColor by animateColorAsState(
                targetValue = when {
                    selected -> palette.accent.copy(alpha = if (palette.isDark) 0.78f else 0.58f)
                    else -> palette.solidCardBorder
                },
                animationSpec = tween(160),
                label = "iosOptTabBorder_$idx"
            )
            val contentColor by animateColorAsState(
                targetValue = if (selected) palette.accent else palette.textSecondary,
                animationSpec = tween(160),
                label = "iosOptTabText_$idx"
            )
            val dotColor = optionDots?.getOrNull(idx)

            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(height)
                    .graphicsLayer {
                        scaleX = scale
                        scaleY = scale
                    }
                    .clip(chipShape)
                    .background(bgColor)
                    .border(
                        BorderStroke(if (selected) 1.1.dp else 0.6.dp, borderColor),
                        chipShape
                    )
                    .clickable(
                        interactionSource = interactionSource,
                        indication = null
                    ) {
                        if (!selected) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onSelect(idx)
                        }
                    }
                    .padding(horizontal = 6.dp),
                contentAlignment = Alignment.Center
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.Center
                ) {
                    if (dotColor != null) {
                        Box(
                            modifier = Modifier
                                .size(7.dp)
                                .clip(CircleShape)
                                .background(dotColor)
                        )
                        Spacer(modifier = Modifier.width(5.dp))
                    }
                    Text(
                        text = label,
                        fontSize = textSp,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                        color = contentColor,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}

/**
 * Native Apple iOS 26 Switch:
 * - 51dp x 31dp capsule track (#34C759 green when ON; translucent glass track when Liquid Glass ON)
 * - 27dp pure white circular thumb that morphs slightly wider (31dp) with specular rim while pressed
 */
@Composable
fun IosSwitch(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlassPalette.current
    val liquidGlass = LocalLiquidGlassEnabled.current
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()

    val trackColor by animateColorAsState(
        targetValue = when {
            checked -> Color(0xFF34C759)
            palette.isDark -> Color(0xFF39393D)
            else -> Color(0xFFE9E9EA)
        },
        animationSpec = tween(200),
        label = "iosSwitchTrack"
    )
    val thumbWidth by animateDpAsState(
        targetValue = if (isPressed && liquidGlass) 32.dp else 27.dp,
        animationSpec = spring(dampingRatio = 0.68f, stiffness = Spring.StiffnessMedium),
        label = "iosSwitchThumbW"
    )
    val thumbOffset by animateDpAsState(
        targetValue = when {
            checked && isPressed && liquidGlass -> 17.dp
            checked -> 22.dp
            else -> 2.dp
        },
        animationSpec = spring(
            dampingRatio = 0.72f,
            stiffness = Spring.StiffnessMedium
        ),
        label = "iosSwitchThumb"
    )

    Box(
        modifier = modifier
            .width(51.dp)
            .height(31.dp)
            .clip(CircleShape)
            .background(trackColor)
            .then(
                if (liquidGlass) {
                    Modifier.border(
                        BorderStroke(
                            0.5.dp,
                            if (checked) Color.White.copy(alpha = 0.25f) else palette.solidCardBorder
                        ),
                        CircleShape
                    )
                } else Modifier
            )
            .clickable(
                interactionSource = interactionSource,
                indication = null
            ) { onCheckedChange(!checked) },
        contentAlignment = Alignment.CenterStart
    ) {
        Box(
            modifier = Modifier
                .offset(x = thumbOffset)
                .width(thumbWidth)
                .height(27.dp)
                .shadow(elevation = if (isPressed) 5.dp else 3.dp, shape = CircleShape)
                .clip(CircleShape)
                .background(
                    if (isPressed && liquidGlass) {
                        Brush.verticalGradient(
                            listOf(
                                Color.White.copy(alpha = 0.96f),
                                Color.White.copy(alpha = 0.78f)
                            )
                        )
                    } else {
                        SolidColor(Color.White)
                    }
                )
        )
    }
}

/**
 * Native iOS Pill TextField:
 * - Full capsule shape (CircleShape for single-line, 22dp rounded for multi-line)
 * - Soft neutral fill (#EFEFF4 light / #2C2C2E dark), zero harsh outline border
 */
@Composable
fun IosPillTextField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    singleLine: Boolean = true,
    minLines: Int = 1,
    maxLines: Int = if (singleLine) 1 else 6,
    visualTransformation: VisualTransformation = VisualTransformation.None
) {
    val palette = LocalGlassPalette.current
    val fillColor = if (palette.isDark) Color(0xFF2C2C2E) else Color(0xFFEFEFF4)
    val shape = if (singleLine) CircleShape else RoundedCornerShape(22.dp)

    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = singleLine,
        minLines = minLines,
        maxLines = maxLines,
        visualTransformation = visualTransformation,
        textStyle = TextStyle(
            color = palette.textPrimary,
            fontSize = 15.sp
        ),
        cursorBrush = SolidColor(palette.accent),
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .background(fillColor)
            .padding(
                horizontal = 18.dp,
                vertical = if (singleLine) 13.dp else 14.dp
            ),
        decorationBox = { innerTextField ->
            Box(contentAlignment = if (singleLine) Alignment.CenterStart else Alignment.TopStart) {
                if (value.isEmpty()) {
                    Text(
                        text = placeholder,
                        color = palette.textTertiary,
                        fontSize = 15.sp,
                        maxLines = if (singleLine) 1 else 2
                    )
                }
                innerTextField()
            }
        }
    )
}
