package io.openvault.app.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import io.openvault.app.R
import io.openvault.app.core.security.AppLanguage
import io.openvault.app.core.security.AppThemeMode
import io.openvault.app.core.security.BiometricKeyManager
import io.openvault.app.ui.components.OpenVaultFingerprintDialogHost
import java.util.Locale

val OpenVaultSansFontFamily = FontFamily(
    Font(R.font.be_vietnam_pro_regular, FontWeight.Normal),
    Font(R.font.be_vietnam_pro_medium, FontWeight.Medium),
    Font(R.font.be_vietnam_pro_semibold, FontWeight.SemiBold),
    Font(R.font.be_vietnam_pro_bold, FontWeight.Bold),
)

val OpenVaultMonoFontFamily = FontFamily(
    Font(R.font.jetbrains_mono_regular, FontWeight.Normal),
    Font(R.font.jetbrains_mono_semibold, FontWeight.SemiBold),
    Font(R.font.jetbrains_mono_bold, FontWeight.Bold),
)

/**
 * OpenVault Android (Material 3) design tokens:
 * - Supports Dark (#000000 -> #041B35 ambient backdrop, #010120 midnight surfaces) and Light themes
 * - Legacy flat surface tokens retained for secondary screens pending redesign
 */
@Immutable
data class OpenVaultColors(
    val isDark: Boolean,
    val background: Color,
    val sheetBackground: Color,
    val surface: Color,
    val surfaceElevated: Color,
    val searchBackground: Color,
    val divider: Color,
    val cardBorder: Color,
    val accent: Color,
    val accentSoft: Color,
    val accentButtonBg: Color,
    val accentButtonFg: Color,
    val fieldLabel: Color,
    val editBannerBg: Color,
    val editBannerStripe: Color,
    val editBannerText: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    val textMuted: Color,
    val success: Color,
    val successSoft: Color,
    val warning: Color,
    val warningSoft: Color,
    val danger: Color,
    val dangerSoft: Color,
    val passwordDigit: Color,
    val passwordSymbol: Color,
    val navBarBg: Color,
    val navActivePill: Color,
    val navActiveContent: Color,
    val navInactiveContent: Color,
    val ambientBgTop: Color,
    val ambientBgBottom: Color,
    val dotGridTint: Color,
    val midnightCard: Color,
    val midnightSheet: Color,
    val midnightBorder: Color,
    val inputFill: Color,
    val tonalButtonBg: Color,
    val tonalButtonBorder: Color,
    val floatingPillBg: Color,
    val floatingPillActive: Color,
    val floatingPillActiveFg: Color,
    val unlockTopPlate: Color,
    val unlockBottomPlate: Color,
    val unlockSeamDark: Color,
    val unlockSeamHighlight: Color,
    val pinCapsuleBg: Color,
    val keypadKeyBg: Color,
)

private val DarkOnePassColors = OpenVaultColors(
    isDark = true,
    background = Color(0xFF000000),
    sheetBackground = Color(0xFF1C1D1F),
    surface = Color(0xFF161719),
    surfaceElevated = Color(0xFF222428),
    searchBackground = Color(0xFF1B2336),
    divider = Color(0xFF2C2E33),
    cardBorder = Color(0xFF33363C),
    accent = Color(0xFF60A8FF),
    accentSoft = Color(0xFF1D314B),
    accentButtonBg = Color(0xFF0A66D6),
    accentButtonFg = Color(0xFFFFFFFF),
    fieldLabel = Color(0xFFA9A2F8),
    editBannerBg = Color(0xFF271B4A),
    editBannerStripe = Color(0xFF3A296B),
    editBannerText = Color(0xFFC4B5FD),
    textPrimary = Color(0xFFF3F4F6),
    textSecondary = Color(0xFF9EA4AE),
    textMuted = Color(0xFF6B7280),
    success = Color(0xFF4ADE80),
    successSoft = Color(0x204ADE80),
    warning = Color(0xFFFBBF24),
    warningSoft = Color(0x24FBBF24),
    danger = Color(0xFFF87171),
    dangerSoft = Color(0x263D1B1E),
    passwordDigit = Color(0xFF60A5FA),
    passwordSymbol = Color(0xFFFB7185),
    navBarBg = Color(0xFF141517),
    navActivePill = Color(0xFF1E334D),
    navActiveContent = Color(0xFF9DC7FB),
    navInactiveContent = Color(0xFFB3BAC4),
    ambientBgTop = Color(0xFF000000),
    ambientBgBottom = Color(0xFF041B35),
    dotGridTint = Color(0xFFD9D9D9),
    midnightCard = Color(0xA6010120),
    midnightSheet = Color(0xFF010120),
    midnightBorder = Color(0x4044444C),
    inputFill = Color(0xA6010120),
    tonalButtonBg = Color(0xFF1D314B),
    tonalButtonBorder = Color(0xFF294C7A),
    floatingPillBg = Color(0xBF232326),
    floatingPillActive = Color(0xFF9DC7FB),
    floatingPillActiveFg = Color(0xFF1E334D),
    unlockTopPlate = Color(0xFF000000),
    unlockBottomPlate = Color(0xFF1C1C1E),
    unlockSeamDark = Color(0xFF1C1C1E),
    unlockSeamHighlight = Color(0x403A3A40),
    pinCapsuleBg = Color(0xA6010120),
    keypadKeyBg = Color(0xA6010120),
)

private val LightOnePassColors = OpenVaultColors(
    isDark = false,
    background = Color(0xFFF3F5F8),
    sheetBackground = Color(0xFFFFFFFF),
    surface = Color(0xFFFFFFFF),
    surfaceElevated = Color(0xFFF8FAFC),
    searchBackground = Color(0xFFE6ECF7),
    divider = Color(0xFFE5E7EB),
    cardBorder = Color(0xFFD4DAE4),
    accent = Color(0xFF0572EC),
    accentSoft = Color(0xFFE0ECFF),
    accentButtonBg = Color(0xFF0572EC),
    accentButtonFg = Color(0xFFFFFFFF),
    fieldLabel = Color(0xFF6958C7),
    editBannerBg = Color(0xFFEDE9FE),
    editBannerStripe = Color(0xFFDDD6FE),
    editBannerText = Color(0xFF5B21B6),
    textPrimary = Color(0xFF111827),
    textSecondary = Color(0xFF5F6672),
    textMuted = Color(0xFF9CA3AF),
    success = Color(0xFF16A34A),
    successSoft = Color(0x1A16A34A),
    warning = Color(0xFFD97706),
    warningSoft = Color(0x1AD97706),
    danger = Color(0xFFDC2626),
    dangerSoft = Color(0x1ADC2626),
    passwordDigit = Color(0xFF0572EC),
    passwordSymbol = Color(0xFFE11D48),
    navBarBg = Color(0xFFFFFFFF),
    navActivePill = Color(0xFFDBEAFE),
    navActiveContent = Color(0xFF0572EC),
    navInactiveContent = Color(0xFF5F6672),
    ambientBgTop = Color(0xFFF3F5F8),
    ambientBgBottom = Color(0xFFE4EEFC),
    dotGridTint = Color(0xFF1E334D),
    midnightCard = Color(0xFFFFFFFF),
    midnightSheet = Color(0xFFFFFFFF),
    midnightBorder = Color(0xFFD4DAE4),
    inputFill = Color(0xFFF8FAFC),
    tonalButtonBg = Color(0xFFE0ECFF),
    tonalButtonBorder = Color(0xFFBFDBFE),
    floatingPillBg = Color(0xEBFFFFFF),
    floatingPillActive = Color(0xFF0572EC),
    floatingPillActiveFg = Color(0xFFFFFFFF),
    unlockTopPlate = Color(0xFFDFE4EC),
    unlockBottomPlate = Color(0xFFF3F5F8),
    unlockSeamDark = Color(0xFFD4DAE4),
    unlockSeamHighlight = Color(0xFFFFFFFF),
    pinCapsuleBg = Color(0xFFFFFFFF),
    keypadKeyBg = Color(0xFFFFFFFF),
)

val LocalOpenVaultColors = staticCompositionLocalOf { DarkOnePassColors }
val LocalShowWebsiteIcons = staticCompositionLocalOf { true }
val LocalAllowThirdPartyFavicons = staticCompositionLocalOf { false }
val LocalAccountAvatar = compositionLocalOf<String?> { null }
val LocalAccountDisplayName = compositionLocalOf<String?> { null }

private val OnePassTypography = Typography(
    headlineLarge = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.Bold,
        fontSize = 32.sp,
        lineHeight = 38.sp,
        letterSpacing = (-0.6).sp,
    ),
    headlineMedium = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.Bold,
        fontSize = 25.sp,
        lineHeight = 31.sp,
        letterSpacing = (-0.4).sp,
    ),
    titleLarge = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.SemiBold,
        fontSize = 20.sp,
        lineHeight = 26.sp,
        letterSpacing = (-0.2).sp,
    ),
    titleMedium = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.SemiBold,
        fontSize = 17.sp,
        lineHeight = 23.sp,
    ),
    bodyLarge = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.Normal,
        fontSize = 16.sp,
        lineHeight = 22.sp,
    ),
    bodyMedium = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.Normal,
        fontSize = 14.5.sp,
        lineHeight = 20.sp,
    ),
    labelMedium = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.Medium,
        fontSize = 13.sp,
        lineHeight = 18.sp,
    ),
)

@Composable
fun OpenVaultTheme(
    themeMode: AppThemeMode = AppThemeMode.DARK,
    language: AppLanguage = AppLanguage.SYSTEM,
    showWebsiteIcons: Boolean = true,
    allowThirdPartyFavicons: Boolean = false,
    accountAvatarBase64: String? = null,
    accountDisplayName: String? = null,
    customFingerprintDialog: Boolean = true,
    content: @Composable () -> Unit,
) {
    SideEffect {
        BiometricKeyManager.preferCustomFingerprintDialog = customFingerprintDialog
    }
    val isDark = when (themeMode) {
        AppThemeMode.DARK -> true
        AppThemeMode.LIGHT -> false
        AppThemeMode.SYSTEM -> isSystemInDarkTheme()
    }
    val ovColors = if (isDark) DarkOnePassColors else LightOnePassColors
    val config = LocalConfiguration.current
    val activeLocale = config.locales.get(0) ?: Locale.getDefault()
    val strings = stringsFor(language, activeLocale)

    val materialColors = if (isDark) {
        darkColorScheme(
            primary = ovColors.accent,
            onPrimary = Color.White,
            background = ovColors.background,
            onBackground = ovColors.textPrimary,
            surface = ovColors.surface,
            onSurface = ovColors.textPrimary,
            surfaceVariant = ovColors.surfaceElevated,
            onSurfaceVariant = ovColors.textSecondary,
            error = ovColors.danger,
            outline = ovColors.divider,
        )
    } else {
        lightColorScheme(
            primary = ovColors.accent,
            onPrimary = Color.White,
            background = ovColors.background,
            onBackground = ovColors.textPrimary,
            surface = ovColors.surface,
            onSurface = ovColors.textPrimary,
            surfaceVariant = ovColors.searchBackground,
            onSurfaceVariant = ovColors.textSecondary,
            error = ovColors.danger,
            outline = ovColors.divider,
        )
    }

    CompositionLocalProvider(
        LocalOpenVaultColors provides ovColors,
        LocalStrings provides strings,
        LocalShowWebsiteIcons provides showWebsiteIcons,
        LocalAllowThirdPartyFavicons provides allowThirdPartyFavicons,
        LocalAccountAvatar provides accountAvatarBase64,
        LocalAccountDisplayName provides accountDisplayName,
    ) {
        MaterialTheme(
            colorScheme = materialColors,
            typography = OnePassTypography,
        ) {
            content()
            OpenVaultFingerprintDialogHost()
        }
    }
}
