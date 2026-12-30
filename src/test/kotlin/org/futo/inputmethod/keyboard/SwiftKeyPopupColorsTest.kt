package org.futo.inputmethod.keyboard

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SwiftKeyPopupColorsTest {
    private fun assertReadable(palette: SwiftKeyPopupPalette) {
        assertTrue(SwiftKeyPopupColors.contrastRatio(palette.textColor, palette.backgroundTop) >= 4.5)
        assertTrue(SwiftKeyPopupColors.contrastRatio(palette.textColor, palette.backgroundBottom) >= 4.5)
        assertTrue(SwiftKeyPopupColors.contrastRatio(palette.textColor, palette.highlightTop) >= 4.5)
        assertTrue(SwiftKeyPopupColors.contrastRatio(palette.textColor, palette.highlightBottom) >= 4.5)
    }

    @Test
    fun swiftKeyDarkKeepsOldPopup() {
        val palette = SwiftKeyPopupColors.resolve(0xFF232323.toInt(), 0xFF141414.toInt(), 0xFFFFFFFF.toInt())
        assertFalse(palette.isLight)
        assertEquals(0xFF3F3F3F.toInt(), palette.backgroundTop)
        assertEquals(0xFF2F2F2F.toInt(), palette.backgroundBottom)
        assertEquals(0xFF535353.toInt(), palette.highlightTop)
        assertEquals(0xFF3F3F3F.toInt(), palette.highlightBottom)
        assertEquals(0xFFFFFFFF.toInt(), palette.textColor)
        assertReadable(palette)
    }

    @Test
    fun swiftKeyLightUsesLightPopup() {
        val palette = SwiftKeyPopupColors.resolve(0xFFFFFFFF.toInt(), 0xFFF1F1F1.toInt(), 0xFF1A1A1A.toInt())
        assertTrue(palette.isLight)
        assertEquals(0xFFFFFFFF.toInt(), palette.backgroundTop)
        assertEquals(0xFF1A1A1A.toInt(), palette.textColor)
        assertReadable(palette)
    }

    @Test
    fun gradientThemeKeepsDarkPopup() {
        val palette = SwiftKeyPopupColors.resolve(0x2BFFFFFF, 0xFF0F2F6E.toInt(), 0xFFFFFFFF.toInt())
        assertFalse(palette.isLight)
        assertEquals(0xFF3F3F3F.toInt(), palette.backgroundTop)
        assertEquals(0xFF2F2F2F.toInt(), palette.backgroundBottom)
        assertEquals(0xFF535353.toInt(), palette.highlightTop)
        assertEquals(0xFF3F3F3F.toInt(), palette.highlightBottom)
        assertEquals(0xFFFFFFFF.toInt(), palette.textColor)
        assertReadable(palette)
    }

    @Test
    fun lightThemeWithoutKeyBordersUsesSolidKeyboardColor() {
        val palette = SwiftKeyPopupColors.resolve(0x00000000, 0xFFEBECF0.toInt(), 0xFF191B21.toInt())
        assertTrue(palette.isLight)
        assertEquals(0xFFEBECF0.toInt(), palette.backgroundTop)
        assertReadable(palette)
    }

    @Test
    fun hiddenKeysFallBackToDarkText() {
        val palette = SwiftKeyPopupColors.resolve(0xFFFFFFFF.toInt(), 0xFFF1F1F1.toInt(), 0x00000000)
        assertTrue(palette.isLight)
        assertEquals(0xFF1A1A1A.toInt(), palette.textColor)
        assertReadable(palette)
    }
}
