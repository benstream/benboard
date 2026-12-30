package org.futo.inputmethod.latin.uix.theme.presets

import androidx.compose.ui.graphics.Color
import org.futo.inputmethod.latin.R
import org.futo.inputmethod.latin.uix.extendedLightColorScheme
import org.futo.inputmethod.latin.uix.theme.AdvancedThemeOptions
import org.futo.inputmethod.latin.uix.theme.ThemeOption

private val baseScheme = extendedLightColorScheme(
    primary = Color(0xFF1A1A1A),
    onPrimary = Color(0xFFFFFFFF),
    primaryContainer = Color(0xFFE0E0E0),
    onPrimaryContainer = Color(0xFF1A1A1A),
    secondary = Color(0xFF4A4A4A),
    onSecondary = Color(0xFFFFFFFF),
    secondaryContainer = Color(0xFFE8E8E8),
    onSecondaryContainer = Color(0xFF1F1F1F),
    tertiary = Color(0xFF2F4B7C),
    onTertiary = Color(0xFFFFFFFF),
    tertiaryContainer = Color(0xFFD6E3FF),
    onTertiaryContainer = Color(0xFF1A2B4D),
    error = Color(0xFFB3261E),
    onError = Color(0xFFFFFFFF),
    errorContainer = Color(0xFFFFDAD6),
    onErrorContainer = Color(0xFF410002),
    outline = Color(0xFFBDBDBD),
    outlineVariant = Color(0xFFD6D6D6),
    surface = Color(0xFFF1F1F1),
    onSurface = Color(0xFF1A1A1A),
    onSurfaceVariant = Color(0xFF5A5A5A),
    surfaceContainerHighest = Color(0xFFE0E0E0),
    shadow = Color(0xFF000000).copy(alpha = 0.3f),
    keyboardSurface = Color(0xFFF1F1F1),
    keyboardSurfaceDim = Color(0xFFE8E8E8),
    keyboardContainer = Color(0xFFFFFFFF),
    keyboardContainerVariant = Color(0xFFFFFFFF),
    onKeyboardContainer = Color(0xFF1A1A1A),
    keyboardPress = Color(0xFFD9D9D9),
    keyboardFade0 = Color(0xFFF1F1F1),
    keyboardFade1 = Color(0xFFF1F1F1),
    primaryTransparent = Color(0xFF1A1A1A).copy(alpha = 0.3f),
    onSurfaceTransparent = Color(0xFF1A1A1A).copy(alpha = 0.1f),
    keyboardContainerPressed = Color(0xFFD0D0D0),
    onKeyboardContainerPressed = Color(0xFF1A1A1A),
    hintColor = Color(0xFF6B6B6B)
)

private val lightScheme = baseScheme.copy(
    extended = baseScheme.extended.copy(
        advancedThemeOptions = AdvancedThemeOptions(
            keyRoundness = 0.82f,
            keyBorders = true,
            textSizeMultiplier = 0.90f,
            hintSizeMultiplier = 1.07f,
            textWeight = 400f,
            hintWeight = 300f,
            spaceLabelWeight = 500f,
            keyIconSizeMultiplier = 1.945f,
            hintIconSizeMultiplier = 0.957f,
            suggestionBarHeightDp = 38.0f,
            showSuggestionIndicators = false,
            centerHints = true,
            enterKeyUsesKeyColor = true,
            capsLockUsesKeyColor = true,
            swiftKeyIcons = true
        )
    )
)

val SwiftKeyLight = ThemeOption(
    dynamic = false,
    key = "SwiftKeyLight",
    name = R.string.theme_swiftkey_light,
    available = { true }
) {
    lightScheme
}
