package org.futo.inputmethod.latin.uix.theme.presets

import android.content.res.Configuration
import org.futo.inputmethod.latin.R
import org.futo.inputmethod.latin.uix.theme.ThemeOption

internal fun swiftKeyThemeForMode(uiMode: Int): ThemeOption =
    if ((uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_NO) {
        SwiftKeyLight
    } else {
        SwiftKeyDark
    }

val SwiftKeyAuto = ThemeOption(
    dynamic = true,
    key = "SwiftKeyAuto",
    name = R.string.theme_swiftkey_auto,
    available = { true },
    obtainColors = {
        swiftKeyThemeForMode(it.resources.configuration.uiMode).obtainColors(it)
    }
)
