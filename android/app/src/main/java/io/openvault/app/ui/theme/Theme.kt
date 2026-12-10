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

val OpenVaultDisplayFontFamily = FontFamily(
    Font(R.font.wix_madefor_display_semibold, FontWeight.SemiBold),
    Font(R.font.wix_madefor_display_bold, FontWeight.Bold),
)

val OpenVaultSansFontFamily = FontFamily(
    Font(R.font.instrument_sans_regular, FontWeight.Normal),
    Font(R.font.instrument_sans_medium, FontWeight.Medium),
    Font(R.font.instrument_sans_semibold, FontWeight.SemiBold),
    Font(R.font.instrument_sans_bold, FontWeight.Bold),
)

val OpenVaultMonoFontFamily = FontFamily(
    Font(R.font.red_hat_mono_medium, FontWeight.Normal),
    Font(R.font.red_hat_mono_medium, FontWeight.Medium),
    Font(R.font.red_hat_mono_semibold, FontWeight.SemiBold),
    Font(R.font.red_hat_mono_semibold, FontWeight.Bold),
)

/**
 * OpenVault Android (Material 3) design tokens:
 * - Synchronized with Figma Semantic (Dark & Light) Royal Blue + Liquid Glass collections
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
    val floatingAddFg: Color,
    val surfaceGlass: Color,
    val borderGlass: Color,
    val glassRimStart: Color,
    val glassRimMid: Color,
    val glassRimEnd: Color,
    val scoreRing: Color,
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
    sheetBackground = Color(0xFF15181F),
    surface = Color(0xFF20242F),
    surfaceElevated = Color(0xFF2F3543),
    searchBackground = Color(0xFF141E42),
    divider = Color(0xFF2F3543),
    cardBorder = Color(0xFF454E5E),
    accent = Color(0xFF93A9F7),
    accentSoft = Color(0xFF141E42),
    accentButtonBg = Color(0xFF4169E1),
    accentButtonFg = Color(0xFFFFFFFF),
    fieldLabel = Color(0xFFB8C3D1),
    editBannerBg = Color(0xFF141E42),
    editBannerStripe = Color(0xFF1A2B6D),
    editBannerText = Color(0xFF93A9F7),
    textPrimary = Color(0xFFF5F7FA),
    textSecondary = Color(0xFFB8C3D1),
    textMuted = Color(0xFF8E9AAD),
    success = Color(0xFF3E9B6A),
    successSoft = Color(0x293E9B6A),
    warning = Color(0xFFC08A1E),
    warningSoft = Color(0x29C08A1E),
    danger = Color(0xFFD26161),
    dangerSoft = Color(0x29D26161),
    passwordDigit = Color(0xFFB8C3D1),
    passwordSymbol = Color(0xFFB8C3D1),
    navBarBg = Color(0xBF20242F),
    navActivePill = Color(0xFF141E42),
    navActiveContent = Color(0xFF93A9F7),
    navInactiveContent = Color(0xFF8E9AAD),
    ambientBgTop = Color(0xFF000000),
    ambientBgBottom = Color(0xFF041B35),
    dotGridTint = Color(0xFFD9D9D9),
    midnightCard = Color(0x4020242F),
    midnightSheet = Color(0xFF15181F),
    midnightBorder = Color(0xFF2F3543),
    inputFill = Color(0xFF20242F),
    tonalButtonBg = Color(0xFF141E42),
    tonalButtonBorder = Color(0xFF4169E1),
    floatingPillBg = Color(0x4020242F),
    floatingPillActive = Color(0xA62F3543),
    floatingPillActiveFg = Color(0xFFFFFFFF),
    floatingAddFg = Color(0xFF4169E1),
    surfaceGlass = Color(0x4020242F),
    borderGlass = Color(0x1AFFFFFF),
    glassRimStart = Color(0x80FFFFFF),
    glassRimMid = Color(0x1CFFFFFF),
    glassRimEnd = Color(0x5293A9F7),
    scoreRing = Color(0xFF5AFFA0),
    unlockTopPlate = Color(0xFF000000),
    unlockBottomPlate = Color(0xFF1C1C1E),
    unlockSeamDark = Color(0xFF15181F),
    unlockSeamHighlight = Color(0xFF2F3543),
    pinCapsuleBg = Color(0xFF20242F),
    keypadKeyBg = Color(0xFF20242F),
)

private val LightOnePassColors = OpenVaultColors(
    isDark = false,
    background = Color(0xFFF5F7FA),
    sheetBackground = Color(0xFFFFFFFF),
    surface = Color(0xFFFFFFFF),
    surfaceElevated = Color(0xFFF5F7FA),
    searchBackground = Color(0xFFEDF1FE),
    divider = Color(0xFFD9E0E9),
    cardBorder = Color(0xFFB8C3D1),
    accent = Color(0xFF3559C6),
    accentSoft = Color(0xFFEDF1FE),
    accentButtonBg = Color(0xFF4169E1),
    accentButtonFg = Color(0xFFFFFFFF),
    fieldLabel = Color(0xFF555F73),
    editBannerBg = Color(0xFFEDF1FE),
    editBannerStripe = Color(0xFFDCE4FD),
    editBannerText = Color(0xFF3559C6),
    textPrimary = Color(0xFF20242F),
    textSecondary = Color(0xFF555F73),
    textMuted = Color(0xFF6B778C),
    success = Color(0xFF3E9B6A),
    successSoft = Color(0xFFDDF0E4),
    warning = Color(0xFFC08A1E),
    warningSoft = Color(0xFFF8ECD4),
    danger = Color(0xFFD26161),
    dangerSoft = Color(0xFFFBE3E3),
    passwordDigit = Color(0xFF555F73),
    passwordSymbol = Color(0xFF555F73),
    navBarBg = Color(0xD9FFFFFF),
    navActivePill = Color(0xFFDCE4FD),
    navActiveContent = Color(0xFF3559C6),
    navInactiveContent = Color(0xFF6B778C),
    ambientBgTop = Color(0xFFF5F7FA),
    ambientBgBottom = Color(0xFFEDF1FE),
    dotGridTint = Color(0xFF20242F),
    midnightCard = Color(0x73FFFFFF),
    midnightSheet = Color(0xFFFFFFFF),
    midnightBorder = Color(0xFFD9E0E9),
    inputFill = Color(0xFFFFFFFF),
    tonalButtonBg = Color(0xFFEDF1FE),
    tonalButtonBorder = Color(0xFF4169E1),
    floatingPillBg = Color(0x73FFFFFF),
    floatingPillActive = Color(0xE6DCE4FD),
    floatingPillActiveFg = Color(0xFF3559C6),
    floatingAddFg = Color(0xFF4169E1),
    surfaceGlass = Color(0x73FFFFFF),
    borderGlass = Color(0x1420242F),
    glassRimStart = Color(0xEBFFFFFF),
    glassRimMid = Color(0x45FFFFFF),
    glassRimEnd = Color(0x594169E1),
    scoreRing = Color(0xFF00A86B),
    unlockTopPlate = Color(0xFFEAEEF4),
    unlockBottomPlate = Color(0xFFF5F7FA),
    unlockSeamDark = Color(0xFFD9E0E9),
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
    displayLarge = TextStyle(
        fontFamily = OpenVaultDisplayFontFamily,
        fontWeight = FontWeight.Bold,
        fontSize = 32.sp,
        lineHeight = 36.sp,
        letterSpacing = (-0.5).sp,
    ),
    headlineLarge = TextStyle(
        fontFamily = OpenVaultDisplayFontFamily,
        fontWeight = FontWeight.Bold,
        fontSize = 28.sp,
        lineHeight = 34.sp,
        letterSpacing = (-0.4).sp,
    ),
    headlineMedium = TextStyle(
        fontFamily = OpenVaultDisplayFontFamily,
        fontWeight = FontWeight.SemiBold,
        fontSize = 20.sp,
        lineHeight = 26.sp,
        letterSpacing = (-0.2).sp,
    ),
    titleLarge = TextStyle(
        fontFamily = OpenVaultDisplayFontFamily,
        fontWeight = FontWeight.SemiBold,
        fontSize = 20.sp,
        lineHeight = 26.sp,
        letterSpacing = (-0.2).sp,
    ),
    titleMedium = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.SemiBold,
        fontSize = 16.sp,
        lineHeight = 22.sp,
        letterSpacing = (-0.1).sp,
    ),
    bodyLarge = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.Normal,
        fontSize = 16.sp,
        lineHeight = 22.sp,
        letterSpacing = 0.sp,
    ),
    bodyMedium = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.Normal,
        fontSize = 14.sp,
        lineHeight = 20.sp,
        letterSpacing = 0.sp,
    ),
    bodySmall = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.Normal,
        fontSize = 12.sp,
        lineHeight = 16.sp,
        letterSpacing = 0.1.sp,
    ),
    labelLarge = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.SemiBold,
        fontSize = 14.sp,
        lineHeight = 18.sp,
        letterSpacing = 0.1.sp,
    ),
    labelMedium = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.SemiBold,
        fontSize = 12.sp,
        lineHeight = 16.sp,
        letterSpacing = 0.3.sp,
    ),
    labelSmall = TextStyle(
        fontFamily = OpenVaultSansFontFamily,
        fontWeight = FontWeight.SemiBold,
        fontSize = 12.sp,
        lineHeight = 16.sp,
        letterSpacing = 0.3.sp,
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
