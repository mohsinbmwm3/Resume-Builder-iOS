package com.resumebuilder.app.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.material3.Shapes
import androidx.compose.runtime.Composable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.resumebuilder.app.data.AppearanceMode

/** Same indigo accent as the iPhone app: light #4F46E5, dark #818CF8. */
object Brand {
    val AccentLight = Color(0xFF4F46E5)
    val AccentDark = Color(0xFF818CF8)
    val CardRadius = 16.dp
    val FieldRadius = 10.dp
    val Spacing = 16.dp
}

private val Light = lightColorScheme(
    primary = Brand.AccentLight,
    onPrimary = Color.White,
    primaryContainer = Color(0xFFE3E2F8),
    secondary = Brand.AccentLight,
    secondaryContainer = Color(0xFFE3E2F8),
    onSecondaryContainer = Color(0xFF3730A3),
    surfaceTint = Color.Transparent,
    onPrimaryContainer = Color(0xFF1E1B4B),
    background = Color(0xFFF2F2F7),
    surface = Color(0xFFFFFFFF),
    surfaceVariant = Color(0xFFEEEEF4),
    surfaceContainer = Color(0xFFFFFFFF),
    surfaceContainerHigh = Color(0xFFEEEEF4),
    onSurface = Color(0xFF111118),
    onSurfaceVariant = Color(0xFF5A5A66),
    outline = Color(0xFFC6C6D0),
    error = Color(0xFFD93025)
)

private val Dark = darkColorScheme(
    primary = Brand.AccentDark,
    onPrimary = Color(0xFF14123A),
    primaryContainer = Color(0xFF2B2D57),
    secondary = Brand.AccentDark,
    secondaryContainer = Color(0xFF2B2D57),
    onSecondaryContainer = Color(0xFFC7D2FE),
    surfaceTint = Color.Transparent,
    onPrimaryContainer = Color(0xFFE0E7FF),
    background = Color(0xFF000000),
    surface = Color(0xFF1C1C1E),
    surfaceVariant = Color(0xFF2C2C2E),
    surfaceContainer = Color(0xFF1C1C1E),
    surfaceContainerHigh = Color(0xFF2C2C2E),
    onSurface = Color(0xFFF2F2F7),
    onSurfaceVariant = Color(0xFFA0A0AB),
    outline = Color(0xFF48484A),
    error = Color(0xFFFF6B60)
)

@Composable
fun ResumeBuilderTheme(mode: AppearanceMode, content: @Composable () -> Unit) {
    val dark = when (mode) {
        AppearanceMode.System -> isSystemInDarkTheme()
        AppearanceMode.Light -> false
        AppearanceMode.Dark -> true
    }
    MaterialTheme(
        colorScheme = if (dark) Dark else Light,
        shapes = Shapes(
            small = RoundedCornerShape(Brand.FieldRadius),
            medium = RoundedCornerShape(Brand.CardRadius),
            large = RoundedCornerShape(20.dp)
        ),
        content = content
    )
}
