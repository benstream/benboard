package org.futo.inputmethod.latin.uix.theme

import android.content.res.Configuration
import org.futo.inputmethod.latin.uix.theme.presets.SwiftKeyAuto
import org.futo.inputmethod.latin.uix.theme.presets.SwiftKeyDark
import org.futo.inputmethod.latin.uix.theme.presets.SwiftKeyLight
import org.futo.inputmethod.latin.uix.theme.presets.swiftKeyThemeForMode
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SwiftKeyAutoTest {
    @Test
    fun followsLightPhoneMode() {
        assertEquals(
            SwiftKeyLight,
            swiftKeyThemeForMode(Configuration.UI_MODE_NIGHT_NO)
        )
    }

    @Test
    fun followsDarkPhoneMode() {
        assertEquals(SwiftKeyDark, swiftKeyThemeForMode(Configuration.UI_MODE_NIGHT_YES))
        assertEquals(SwiftKeyDark, swiftKeyThemeForMode(Configuration.UI_MODE_NIGHT_UNDEFINED))
    }

    @Test
    fun autoThemeIsSelectableAndDynamic() {
        assertTrue(SwiftKeyAuto.dynamic)
        assertEquals(SwiftKeyAuto, ThemeOptions[SwiftKeyAuto.key])
        assertEquals("SwiftKeyDark", SwiftKeyDark.key)
        assertEquals("SwiftKeyLight", SwiftKeyLight.key)
        assertEquals("SwiftKeyAuto", SwiftKeyAuto.key)
    }
}
