package com.clstrydom.poapp.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance

private val Light = lightColorScheme(
    primary = Color(0xFF0F6298),
    onPrimary = Color.White,
    primaryContainer = Color(0xFFCFE5F7),
    onPrimaryContainer = Color(0xFF04304D),
    secondary = Color(0xFF4F6172),
    onSecondary = Color.White,
    secondaryContainer = Color(0xFFD9E5F0),
    onSecondaryContainer = Color(0xFF17293A),
    background = Color(0xFFF6F8FB),
    onBackground = Color(0xFF181C20),
    surface = Color(0xFFF6F8FB),
    onSurface = Color(0xFF181C20),
    surfaceVariant = Color(0xFFDEE4EB),
    onSurfaceVariant = Color(0xFF4A555F),
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color(0xFFF1F4F8),
    surfaceContainer = Color(0xFFEBEFF4),
    surfaceContainerHigh = Color(0xFFE5EAF0),
    surfaceContainerHighest = Color(0xFFDFE5EB),
    outline = Color(0xFF75818C),
    outlineVariant = Color(0xFFD5DCE3),
    error = Color(0xFFB3261E),
)

private val Dark = darkColorScheme(
    primary = Color(0xFF90CAF2),
    onPrimary = Color(0xFF00344F),
    primaryContainer = Color(0xFF0B4A74),
    onPrimaryContainer = Color(0xFFCFE5F7),
    secondary = Color(0xFFB7C9DA),
    onSecondary = Color(0xFF22323F),
    secondaryContainer = Color(0xFF384956),
    onSecondaryContainer = Color(0xFFD9E5F0),
    background = Color(0xFF101418),
    onBackground = Color(0xFFE0E3E7),
    surface = Color(0xFF101418),
    onSurface = Color(0xFFE0E3E7),
    surfaceVariant = Color(0xFF3F4850),
    onSurfaceVariant = Color(0xFFBAC4CE),
    surfaceContainerLowest = Color(0xFF1A2026),
    surfaceContainerLow = Color(0xFF161B20),
    surfaceContainer = Color(0xFF1C2228),
    surfaceContainerHigh = Color(0xFF262C33),
    surfaceContainerHighest = Color(0xFF31373E),
    outline = Color(0xFF89939D),
    outlineVariant = Color(0xFF343C44),
    error = Color(0xFFF2B8B5),
)

@Composable
fun POTheme(content: @Composable () -> Unit) =
    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) Dark else Light, content = content)

/** Status colours as text on the app's surfaces, readable in light and dark. */
enum class Tone(private val light: Color, private val dark: Color) {
    Neutral(Color(0xFF55606A), Color(0xFFBAC4CE)),
    Warning(Color(0xFF8F4E00), Color(0xFFFFB870)),
    Good(Color(0xFF1B6B35), Color(0xFF86D99A)),
    Bad(Color(0xFFB3261E), Color(0xFFF2B8B5)),
    Info(Color(0xFF1558B0), Color(0xFFA8C8FF)),
    Teal(Color(0xFF00696B), Color(0xFF7AD6D8)),
    Indigo(Color(0xFF4A4CA8), Color(0xFFC1C2FF));

    val color: Color
        @Composable @ReadOnlyComposable
        get() = if (MaterialTheme.colorScheme.surface.luminance() > 0.5f) light else dark
}
