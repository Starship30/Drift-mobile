package com.drift.schedule.ui.theme

import androidx.compose.ui.graphics.Color
import kotlin.math.abs

enum class CourseColorTheme(val key: String, val label: String) {
    CLASSIC("classic", "纯蓝"),
    APPLE("apple", "柔彩"),
    MORANDI("morandi", "莫兰迪"),
    MONOCHROME("monochrome", "素墨");

    companion object {
        fun fromKey(key: String?): CourseColorTheme {
            return entries.firstOrNull { it.key == key } ?: CLASSIC
        }
    }
}

object CoursePalette {

    private val appleLight = listOf(
        Color(0xFF007AFF),
        Color(0xFF34C759),
        Color(0xFFFF9500),
        Color(0xFFAF52DE),
        Color(0xFFFF2D55),
        Color(0xFF32ADE6),
        Color(0xFF5856D6),
        Color(0xFF00C7BE)
    )

    private val appleDark = listOf(
        Color(0xFF0A84FF),
        Color(0xFF30D158),
        Color(0xFFFF9F0A),
        Color(0xFFBF5AF2),
        Color(0xFFFF375F),
        Color(0xFF64D2FF),
        Color(0xFF5E5CE6),
        Color(0xFF40C8E0)
    )

    private val morandiLight = listOf(
        Color(0xFF6E8898),
        Color(0xFF7D9A8B),
        Color(0xFFB59272),
        Color(0xFF937B9B),
        Color(0xFFB57B7B),
        Color(0xFF7393A7),
        Color(0xFF8C8A7A),
        Color(0xFFA1867F)
    )

    private val morandiDark = listOf(
        Color(0xFF8AA4B5),
        Color(0xFF98B5A6),
        Color(0xFFC9A889),
        Color(0xFFAE96B6),
        Color(0xFFCA9494),
        Color(0xFF8EADC0),
        Color(0xFFA6A494),
        Color(0xFFBA9F98)
    )

    private val monoLight = listOf(
        Color(0xFF2C2C2E),
        Color(0xFF48484A),
        Color(0xFF636366),
        Color(0xFF3A3A3C)
    )

    private val monoDark = listOf(
        Color(0xFFE5E5EA),
        Color(0xFFD1D1D6),
        Color(0xFFAEAEB2),
        Color(0xFFC7C7CC)
    )

    fun selectableSwatches(isDark: Boolean): List<Color> = if (isDark) appleDark else appleLight

    fun accentColor(
        title: String,
        theme: CourseColorTheme,
        isDark: Boolean,
        colorIndexOverride: Int? = null
    ): Color {
        if (colorIndexOverride != null) {
            val swatches = selectableSwatches(isDark)
            return swatches[abs(colorIndexOverride) % swatches.size]
        }
        if (theme == CourseColorTheme.CLASSIC) {
            return if (isDark) Color(0xFF0A84FF) else Color(0xFF007AFF)
        }
        val list = when (theme) {
            CourseColorTheme.CLASSIC -> listOf(if (isDark) Color(0xFF0A84FF) else Color(0xFF007AFF))
            CourseColorTheme.APPLE -> if (isDark) appleDark else appleLight
            CourseColorTheme.MORANDI -> if (isDark) morandiDark else morandiLight
            CourseColorTheme.MONOCHROME -> if (isDark) monoDark else monoLight
        }
        val idx = abs(title.hashCode()) % list.size
        return list[idx]
    }

    fun cardTintColor(
        title: String,
        theme: CourseColorTheme,
        isDark: Boolean,
        colorIndexOverride: Int? = null
    ): Color {
        val accent = accentColor(title, theme, isDark, colorIndexOverride)
        val alpha = when {
            colorIndexOverride != null -> if (isDark) 0.22f else 0.13f
            theme == CourseColorTheme.CLASSIC -> if (isDark) 0.16f else 0.10f
            theme == CourseColorTheme.APPLE -> if (isDark) 0.22f else 0.13f
            theme == CourseColorTheme.MORANDI -> if (isDark) 0.24f else 0.16f
            else -> if (isDark) 0.14f else 0.08f
        }
        return accent.copy(alpha = alpha)
    }

    fun accentArgb(title: String, theme: CourseColorTheme, isDark: Boolean): Int {
        val c = accentColor(title, theme, isDark)
        return android.graphics.Color.argb(
            (c.alpha * 255f).toInt(),
            (c.red * 255f).toInt(),
            (c.green * 255f).toInt(),
            (c.blue * 255f).toInt()
        )
    }
}
