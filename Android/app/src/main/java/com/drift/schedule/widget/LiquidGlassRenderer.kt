package com.drift.schedule.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.os.Build
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.drift.schedule.data.AppPreferences
import com.drift.schedule.data.WidgetBackgroundStore

/**
 * Desktop Widget background renderer matching the exact App Top Header Liquid Glass material
 * (`FloatingGlassBar` in `LiquidGlassEffect.kt`):
 * - Translucent crystal-clear base veil (no heavy gray/opaque fog)
 * - Subtle top-left bevel sheen
 * - Exact 0.6dp vertical directional highlight rim gradient:
 *     Light: White 0.35f -> Transparent -> Black 0.06f
 *     Dark:  White 0.18f -> Transparent
 * - Custom background photo: center-cropped + fast offscreen Gaussian-approximated blur +
 *   matching Liquid Glass veil, soft readability scrim (`widgetBgDimAlpha`), and directional rim.
 */
object LiquidGlassRenderer {

    fun resolveCornerRadiusDp(context: Context): Dp {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            runCatching {
                val px = context.resources.getDimension(android.R.dimen.system_app_widget_background_radius)
                val density = context.resources.displayMetrics.density
                if (px > 0f && density > 0f) {
                    return (px / density).coerceIn(16f, 28f).dp
                }
            }
        }
        return 22.dp
    }

    fun renderGlassBackground(
        context: Context,
        widthDp: Float,
        heightDp: Float,
        cornerRadiusDp: Float,
        isDark: Boolean,
        liquidGlassEnabled: Boolean = true
    ): Bitmap {
        val prefs = AppPreferences(context)
        val transparentEnabled = prefs.widgetTransparentEnabled
        val bgOpacity = prefs.widgetBgOpacity.coerceIn(0f, 1f)
        val useGlassSurface = liquidGlassEnabled && transparentEnabled

        val density = context.resources.displayMetrics.density.coerceIn(1f, 3.5f)
        val scale = density.coerceAtMost(2.5f)
        val w = (widthDp.coerceAtLeast(90f) * scale).toInt().coerceIn(200, 1080)
        val h = (heightDp.coerceAtLeast(90f) * scale).toInt().coerceIn(200, 1080)
        val radiusPx = cornerRadiusDp * scale
        val strokePx = (if (useGlassSurface) 0.75f else 0.5f) * scale

        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)

        val inset = strokePx * 0.5f
        val rect = RectF(inset, inset, w - inset, h - inset)
        val clipPath = Path().apply {
            addRoundRect(rect, radiusPx, radiusPx, Path.Direction.CW)
        }

        val customPhoto = WidgetBackgroundStore.loadCustomBackground(context)
        if (customPhoto != null) {
            canvas.save()
            canvas.clipPath(clipPath)

            // 1. Center-crop & apply fast offscreen Gaussian-approximated blur to custom photo
            val cropped = cropToTarget(customPhoto, w, h)
            customPhoto.recycle()
            val blurred = if (useGlassSurface) {
                fastBoxBlur(cropped, radius = 6, passes = 2)
            } else {
                cropped
            }
            if (blurred !== cropped) {
                cropped.recycle()
            }

            val dimAlpha = prefs.widgetBgDimAlpha
            val dstRect = RectF(0f, 0f, w.toFloat(), h.toFloat())
            val effectiveOpacity = if (transparentEnabled) bgOpacity.coerceIn(0.15f, 1f) else 1f
            val photoPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
                alpha = (effectiveOpacity * (1f - dimAlpha * 0.30f) * 255f).toInt().coerceIn(36, 255)
            }
            canvas.drawBitmap(blurred, null, dstRect, photoPaint)
            blurred.recycle()

            // 2. Overlay readability scrim (scales smoothly with custom opacity when transparent)
            val baseVeilAlpha = if (isDark) 0.16f else 0.10f
            val totalScrim = ((baseVeilAlpha + 0.14f + dimAlpha * 0.58f) * effectiveOpacity).coerceIn(0.08f, 0.86f)
            val scrimAlphaInt = (totalScrim * 255f).toInt().coerceIn(20, 220)
            val scrimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                color = if (isDark) {
                    Color.argb(scrimAlphaInt, 10, 10, 12)
                } else {
                    Color.argb(scrimAlphaInt, 252, 252, 255)
                }
            }
            canvas.drawRect(dstRect, scrimPaint)

            if (useGlassSurface) {
                drawLiquidGlassSheen(canvas, w.toFloat(), h.toFloat(), isDark)
            }
            canvas.restore()

            drawDirectionalRim(canvas, rect, radiusPx, strokePx, isDark, useGlassSurface)
            return bitmap
        }

        // Default: custom transparency Liquid Glass OR 100% opaque solid iOS card when transparency is OFF
        canvas.save()
        canvas.clipPath(clipPath)

        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = if (!transparentEnabled) {
                // Transparency disabled -> 100% opaque native iOS card
                if (isDark) Color.argb(255, 28, 28, 30) else Color.argb(255, 255, 255, 255)
            } else {
                val alphaInt = (bgOpacity * 255f).toInt().coerceIn(0, 255)
                if (isDark) {
                    Color.argb(alphaInt, 18, 18, 22)
                } else {
                    Color.argb(alphaInt, 255, 255, 255)
                }
            }
        }
        canvas.drawRoundRect(rect, radiusPx, radiusPx, fillPaint)

        if (useGlassSurface) {
            drawLiquidGlassSheen(canvas, w.toFloat(), h.toFloat(), isDark)
        }
        canvas.restore()

        drawDirectionalRim(canvas, rect, radiusPx, strokePx, isDark, useGlassSurface)
        return bitmap
    }

    /**
     * Mirrors the subtle top-left bevel sheen from `LIQUID_GLASS_LENS_AGSL` (pure white, zero gray fog).
     */
    private fun drawLiquidGlassSheen(canvas: Canvas, w: Float, h: Float, isDark: Boolean) {
        val sheenPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            shader = LinearGradient(
                0f,
                0f,
                w * 0.65f,
                h * 0.65f,
                intArrayOf(
                    Color.argb(if (isDark) 15 else 24, 255, 255, 255),
                    Color.argb(0, 255, 255, 255)
                ),
                floatArrayOf(0f, 1f),
                Shader.TileMode.CLAMP
            )
        }
        canvas.drawRect(0f, 0f, w, h, sheenPaint)
    }

    /**
     * Exact 0.6dp vertical directional highlight rim from `FloatingGlassBar`:
     * - Light: White 0.35f -> Transparent -> Black 0.06f
     * - Dark:  White 0.18f -> Transparent
     */
    private fun drawDirectionalRim(
        canvas: Canvas,
        rect: RectF,
        radiusPx: Float,
        strokePx: Float,
        isDark: Boolean,
        liquidGlassEnabled: Boolean
    ) {
        val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = strokePx
            if (liquidGlassEnabled) {
                shader = if (isDark) {
                    LinearGradient(
                        0f,
                        rect.top,
                        0f,
                        rect.bottom,
                        intArrayOf(
                            Color.argb(66, 255, 255, 255), // White 0.26f
                            Color.argb(12, 255, 255, 255),
                            Color.argb(26, 255, 255, 255)
                        ),
                        floatArrayOf(0f, 0.55f, 1f),
                        Shader.TileMode.CLAMP
                    )
                } else {
                    LinearGradient(
                        0f,
                        rect.top,
                        0f,
                        rect.bottom,
                        intArrayOf(
                            Color.argb(132, 255, 255, 255), // White 0.52f
                            Color.argb(24, 255, 255, 255),
                            Color.argb(20, 0, 0, 0)         // Black 0.08f
                        ),
                        floatArrayOf(0f, 0.5f, 1f),
                        Shader.TileMode.CLAMP
                    )
                }
            } else {
                color = if (isDark) Color.argb(26, 255, 255, 255) else Color.argb(18, 0, 0, 0)
            }
        }
        canvas.drawRoundRect(rect, radiusPx, radiusPx, borderPaint)
    }

    private fun cropToTarget(src: Bitmap, targetW: Int, targetH: Int): Bitmap {
        val srcRect = computeCenterCropRect(src.width, src.height, targetW, targetH)
        // Downscale modestly for fast blur (~1/3 size, min 120px)
        val outW = (targetW / 3).coerceIn(100, 320)
        val outH = (targetH / 3).coerceIn(100, 320)
        val out = Bitmap.createBitmap(outW, outH, Bitmap.Config.ARGB_8888)
        val c = Canvas(out)
        val p = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        c.drawBitmap(src, srcRect, RectF(0f, 0f, outW.toFloat(), outH.toFloat()), p)
        return out
    }

    /**
     * Fast O(N) separable horizontal + vertical box blur (2 passes closely approximates Gaussian blur).
     * Works safely in offscreen background widget renders across all Android API levels.
     */
    private fun fastBoxBlur(source: Bitmap, radius: Int, passes: Int): Bitmap {
        val w = source.width
        val h = source.height
        if (w < 4 || h < 4 || radius < 1) return source

        val src = IntArray(w * h)
        val tmp = IntArray(w * h)
        source.getPixels(src, 0, w, 0, 0, w, h)

        val window = radius * 2 + 1
        repeat(passes) {
            // Horizontal pass
            for (y in 0 until h) {
                val rowOffset = y * w
                var sumR = 0
                var sumG = 0
                var sumB = 0
                for (i in -radius..radius) {
                    val px = src[rowOffset + i.coerceIn(0, w - 1)]
                    sumR += (px shr 16) and 0xFF
                    sumG += (px shr 8) and 0xFF
                    sumB += px and 0xFF
                }
                for (x in 0 until w) {
                    tmp[rowOffset + x] = (0xFF shl 24) or
                        ((sumR / window) shl 16) or
                        ((sumG / window) shl 8) or
                        (sumB / window)
                    val outIdx = (x - radius).coerceIn(0, w - 1)
                    val inIdx = (x + radius + 1).coerceIn(0, w - 1)
                    val pxOut = src[rowOffset + outIdx]
                    val pxIn = src[rowOffset + inIdx]
                    sumR += ((pxIn shr 16) and 0xFF) - ((pxOut shr 16) and 0xFF)
                    sumG += ((pxIn shr 8) and 0xFF) - ((pxOut shr 8) and 0xFF)
                    sumB += (pxIn and 0xFF) - (pxOut and 0xFF)
                }
            }

            // Vertical pass
            for (x in 0 until w) {
                var sumR = 0
                var sumG = 0
                var sumB = 0
                for (i in -radius..radius) {
                    val px = tmp[i.coerceIn(0, h - 1) * w + x]
                    sumR += (px shr 16) and 0xFF
                    sumG += (px shr 8) and 0xFF
                    sumB += px and 0xFF
                }
                for (y in 0 until h) {
                    src[y * w + x] = (0xFF shl 24) or
                        ((sumR / window) shl 16) or
                        ((sumG / window) shl 8) or
                        (sumB / window)
                    val outY = (y - radius).coerceIn(0, h - 1)
                    val inY = (y + radius + 1).coerceIn(0, h - 1)
                    val pxOut = tmp[outY * w + x]
                    val pxIn = tmp[inY * w + x]
                    sumR += ((pxIn shr 16) and 0xFF) - ((pxOut shr 16) and 0xFF)
                    sumG += ((pxIn shr 8) and 0xFF) - ((pxOut shr 8) and 0xFF)
                    sumB += (pxIn and 0xFF) - (pxOut and 0xFF)
                }
            }
        }

        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        out.setPixels(src, 0, w, 0, 0, w, h)
        return out
    }

    private fun computeCenterCropRect(srcW: Int, srcH: Int, dstW: Int, dstH: Int): Rect {
        val srcAspect = srcW.toFloat() / srcH.toFloat()
        val dstAspect = dstW.toFloat() / dstH.toFloat()
        return if (srcAspect > dstAspect) {
            val cropW = (srcH * dstAspect).toInt().coerceIn(1, srcW)
            val left = (srcW - cropW) / 2
            Rect(left, 0, left + cropW, srcH)
        } else {
            val cropH = (srcW / dstAspect).toInt().coerceIn(1, srcH)
            val top = (srcH - cropH) / 2
            Rect(0, top, srcW, top + cropH)
        }
    }
}
