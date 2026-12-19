package com.drift.schedule.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

/**
 * Pure Apple iOS neutral color tokens:
 * - Zero gradients, zero blue/purple color cast
 * - Single iOS system blue (#0A84FF) accent for small interactive/status elements only
 */
@Immutable
data class IosGlassPalette(
    val isDark: Boolean,
    val background: Color,
    val solidCard: Color,
    val solidCardBorder: Color,
    val glassCardFill: Color,
    val glassCardHighlight: Color,
    val glassFloatingFill: Color,
    val glassHairlineBorder: Color,
    val separator: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    val textTertiary: Color,
    val accent: Color,
    val accentSoft: Color,
    val danger: Color
)

private val IosLightPalette = IosGlassPalette(
    isDark = false,
    background = Color(0xFFF2F2F7),
    solidCard = Color(0xFFFFFFFF),
    solidCardBorder = Color(0x12000000),
    glassCardFill = Color(0xC2FFFFFF),        // ~76% pure white
    glassCardHighlight = Color(0xD9FFFFFF),   // ~85% pure white
    glassFloatingFill = Color(0xB8FFFFFF),    // ~72% pure white over blurred content
    glassHairlineBorder = Color(0x18000000),  // crisp neutral hairline
    separator = Color(0x1A000000),
    textPrimary = Color(0xFF000000),
    textSecondary = Color(0xFF6C6C70),
    textTertiary = Color(0xFF8E8E93),
    accent = Color(0xFF007AFF),
    accentSoft = Color(0x1A007AFF),
    danger = Color(0xFFFF3B30)
)

private val IosDarkPalette = IosGlassPalette(
    isDark = true,
    background = Color(0xFF000000),
    solidCard = Color(0xFF1C1C1E),
    solidCardBorder = Color(0x1AFFFFFF),
    glassCardFill = Color(0x1AFFFFFF),        // ~10% pure white over #000000
    glassCardHighlight = Color(0x24FFFFFF),   // ~14% pure white
    glassFloatingFill = Color(0x14FFFFFF),    // ~8% pure white over blurred content
    glassHairlineBorder = Color(0x24FFFFFF),  // ~14% pure white hairline
    separator = Color(0x22FFFFFF),
    textPrimary = Color(0xFFFFFFFF),
    textSecondary = Color(0xFF98989F),
    textTertiary = Color(0xFF636366),
    accent = Color(0xFF0A84FF),
    accentSoft = Color(0x260A84FF),
    danger = Color(0xFFFF453A)
)

val LocalGlassPalette = staticCompositionLocalOf { IosLightPalette }
val LocalLiquidGlassEnabled = staticCompositionLocalOf { true }

@Composable
fun DriftScheduleTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    liquidGlassEnabled: Boolean = true,
    content: @Composable () -> Unit
) {
    val palette = if (darkTheme) IosDarkPalette else IosLightPalette
    val colorScheme = if (darkTheme) {
        darkColorScheme(
            primary = palette.accent,
            onPrimary = Color.White,
            background = palette.background,
            onBackground = palette.textPrimary,
            surface = palette.solidCard,
            onSurface = palette.textPrimary,
            surfaceVariant = Color(0xFF2C2C2E),
            onSurfaceVariant = palette.textSecondary,
            outline = palette.separator,
            error = palette.danger
        )
    } else {
        lightColorScheme(
            primary = palette.accent,
            onPrimary = Color.White,
            background = palette.background,
            onBackground = palette.textPrimary,
            surface = palette.solidCard,
            onSurface = palette.textPrimary,
            surfaceVariant = Color(0xFFE5E5EA),
            onSurfaceVariant = palette.textSecondary,
            outline = palette.separator,
            error = palette.danger
        )
    }

    CompositionLocalProvider(
        LocalGlassPalette provides palette,
        LocalLiquidGlassEnabled provides liquidGlassEnabled
    ) {
        MaterialTheme(
            colorScheme = colorScheme,
            content = content
        )
    }
}
