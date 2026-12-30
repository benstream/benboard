package org.futo.inputmethod.keyboard

import kotlin.math.pow
import kotlin.math.roundToInt

data class SwiftKeyPopupPalette(
    val isLight: Boolean,
    val backgroundTop: Int,
    val backgroundBottom: Int,
    val highlightTop: Int,
    val highlightBottom: Int,
    val textColor: Int
)

object SwiftKeyPopupColors {
    private const val DARK_BACKGROUND_TOP = 0xFF3F3F3F.toInt()
    private const val DARK_BACKGROUND_BOTTOM = 0xFF2F2F2F.toInt()
    private const val DARK_HIGHLIGHT_TOP = 0xFF535353.toInt()
    private const val DARK_HIGHLIGHT_BOTTOM = 0xFF3F3F3F.toInt()
    private const val DARK_TEXT = 0xFFFFFFFF.toInt()
    private const val FALLBACK_DARK_TEXT = 0xFF1A1A1A.toInt()
    private const val MIN_CONTRAST = 4.5

    @JvmStatic
    fun resolve(keyColor: Int, keyboardColor: Int, textColor: Int): SwiftKeyPopupPalette {
        val solidKey = compositeOver(keyColor, keyboardColor)
        if (luminance(solidKey) <= 0.5) {
            return SwiftKeyPopupPalette(
                isLight = false,
                backgroundTop = DARK_BACKGROUND_TOP,
                backgroundBottom = DARK_BACKGROUND_BOTTOM,
                highlightTop = DARK_HIGHLIGHT_TOP,
                highlightBottom = DARK_HIGHLIGHT_BOTTOM,
                textColor = DARK_TEXT
            )
        }

        val backgroundTop = solidKey
        val backgroundBottom = blend(solidKey, FALLBACK_DARK_TEXT, 0.08f)
        val highlightTop = blend(solidKey, FALLBACK_DARK_TEXT, 0.12f)
        val highlightBottom = blend(solidKey, FALLBACK_DARK_TEXT, 0.20f)
        val readableText = alpha(textColor) != 0 &&
            contrastRatio(textColor, backgroundBottom) >= MIN_CONTRAST &&
            contrastRatio(textColor, highlightBottom) >= MIN_CONTRAST
        return SwiftKeyPopupPalette(
            isLight = true,
            backgroundTop = backgroundTop,
            backgroundBottom = backgroundBottom,
            highlightTop = highlightTop,
            highlightBottom = highlightBottom,
            textColor = if (readableText) textColor else FALLBACK_DARK_TEXT
        )
    }

    @JvmStatic
    fun contrastRatio(foreground: Int, background: Int): Double {
        val foregroundOverBackground = compositeOver(foreground, background)
        val a = luminance(foregroundOverBackground)
        val b = luminance(background)
        return (maxOf(a, b) + 0.05) / (minOf(a, b) + 0.05)
    }

    @JvmStatic
    fun compositeOver(source: Int, background: Int): Int {
        val sourceAlpha = alpha(source) / 255.0
        val backgroundAlpha = alpha(background) / 255.0
        val outAlpha = sourceAlpha + backgroundAlpha * (1.0 - sourceAlpha)
        if (outAlpha <= 0.0) return 0
        val r = ((channel(source, 16) * sourceAlpha + channel(background, 16) * backgroundAlpha * (1.0 - sourceAlpha)) / outAlpha).roundToInt()
        val g = ((channel(source, 8) * sourceAlpha + channel(background, 8) * backgroundAlpha * (1.0 - sourceAlpha)) / outAlpha).roundToInt()
        val b = ((channel(source, 0) * sourceAlpha + channel(background, 0) * backgroundAlpha * (1.0 - sourceAlpha)) / outAlpha).roundToInt()
        val a = (outAlpha * 255.0).roundToInt()
        return (a shl 24) or (r shl 16) or (g shl 8) or b
    }

    private fun blend(from: Int, to: Int, fraction: Float): Int {
        val r = (channel(from, 16) + (channel(to, 16) - channel(from, 16)) * fraction).roundToInt()
        val g = (channel(from, 8) + (channel(to, 8) - channel(from, 8)) * fraction).roundToInt()
        val b = (channel(from, 0) + (channel(to, 0) - channel(from, 0)) * fraction).roundToInt()
        return (0xFF shl 24) or (r shl 16) or (g shl 8) or b
    }

    private fun luminance(color: Int): Double {
        return 0.2126 * linear(channel(color, 16)) +
            0.7152 * linear(channel(color, 8)) +
            0.0722 * linear(channel(color, 0))
    }

    private fun linear(value: Int): Double {
        val c = value / 255.0
        return if (c <= 0.04045) c / 12.92 else ((c + 0.055) / 1.055).pow(2.4)
    }

    private fun alpha(color: Int): Int = (color ushr 24) and 0xFF

    private fun channel(color: Int, shift: Int): Int = (color ushr shift) and 0xFF
}
