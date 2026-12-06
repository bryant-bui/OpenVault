package io.openvault.app.ui.screens

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.Fingerprint
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.fragment.app.FragmentActivity
import io.openvault.app.core.security.BiometricKeyManager
import io.openvault.app.data.VaultRepository
import io.openvault.app.ui.components.OpenVaultDotGridOverlay
import io.openvault.app.ui.components.OpenVaultKeyholeDial
import io.openvault.app.ui.theme.LocalFoldableLayout
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.LocalStrings
import io.openvault.app.ui.theme.OpenVaultMonoFontFamily
import io.openvault.app.ui.theme.OpenVaultSansFontFamily
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

/**
 * Vault-Door Unlock Screen inspired by 1Password 8 Android:
 * - Split metallic Top Door Plate & Bottom Door Plate joined by a horizontal seam
 * - Centered 94dp metallic Cobalt Keyhole Dial right on the seam
 * - Supports Biometric/Fingerprint (explicit tap only, never auto-triggered) or Master Password:
 *     1) Keyhole core rotates 90 degrees clockwise with tactile haptic feedback
 *     2) Top plate (+ keyhole) glides UP and Bottom plate glides DOWN to physically
 *        reveal the live unlocked OpenVault home screen underneath!
 * - Autofill & Passkey activities pass animateDoorReveal = false for instant zero-delay return.
 */
@Composable
fun UnlockScreen(
    repository: VaultRepository,
    activity: FragmentActivity?,
    @Suppress("UNUSED_PARAMETER") autoTriggerBiometric: Boolean = false,
    allowLogout: Boolean = true,
    animateDoorReveal: Boolean = false,
    isUnlockedReveal: Boolean = false,
    onDoorAnimationFinished: () -> Unit = {},
    onUnlocked: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current

    val settings by repository.preferences.settings.collectAsState()
    val account by repository.preferences.account.collectAsState()

    val canUseBiometric = settings.biometricEnabled &&
        BiometricKeyManager.isBiometricAvailable(context) &&
        activity != null

    var masterPassword by remember { mutableStateOf("") }
    var showPassword by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var errorMessage by remember { mutableStateOf<String?>(null) }

    val shakeOffset = remember { Animatable(0f) }
    val keyholeRotation = remember { Animatable(0f) }
    val doorSplit = remember { Animatable(0f) }

    LaunchedEffect(isUnlockedReveal, animateDoorReveal) {
        if (isUnlockedReveal) {
            if (!animateDoorReveal) {
                onDoorAnimationFinished()
            } else {
                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                keyholeRotation.animateTo(
                    targetValue = 90f,
                    animationSpec = tween(durationMillis = 270, easing = FastOutSlowInEasing),
                )
                delay(55L)
                doorSplit.animateTo(
                    targetValue = 1f,
                    animationSpec = tween(durationMillis = 360, easing = FastOutSlowInEasing),
                )
                onDoorAnimationFinished()
            }
        } else {
            keyholeRotation.snapTo(0f)
            doorSplit.snapTo(0f)
        }
    }

    fun triggerShake() {
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        scope.launch {
            for (target in listOf(-16f, 16f, -10f, 10f, -5f, 0f)) {
                shakeOffset.animateTo(target, tween(38))
            }
        }
    }

    fun launchBiometricPrompt() {
        if (isUnlockedReveal) return
        val host = activity ?: return
        val blob = repository.preferences.getBiometricBlob() ?: return
        val cipher = runCatching { BiometricKeyManager.createBiometricDecryptCipher(blob) }.getOrElse {
            repository.disableBiometric()
            errorMessage = if (s.isVi) {
                "Khóa sinh trắc học đã thay đổi. Vui lòng mở bằng mật khẩu chính."
            } else {
                "Biometric key changed. Please unlock with your master password."
            }
            return
        }
        BiometricKeyManager.showBiometricPrompt(
            activity = host,
            title = if (s.isVi) "Mở khóa OpenVault" else "Unlock OpenVault",
            subtitle = account.email,
            negativeText = s.useMasterPassword,
            cipher = cipher,
            onSuccess = { authedCipher ->
                if (repository.unlockWithBiometricCipher(authedCipher)) {
                    onUnlocked()
                } else {
                    errorMessage = if (s.isVi) {
                        "Không thể giải mã khóa bằng sinh trắc học."
                    } else {
                        "Could not decrypt vault key with biometrics."
                    }
                }
            },
            onError = { msg -> errorMessage = msg },
        )
    }

    fun submitMasterPassword() {
        if (masterPassword.isEmpty() || busy || isUnlockedReveal) return
        busy = true
        errorMessage = null
        scope.launch {
            val outcome = repository.unlockWithMasterPassword(masterPassword)
            busy = false
            if (outcome.success) {
                masterPassword = ""
                onUnlocked()
            } else {
                // Audit H-AN-4: the repository now reports remaining attempts / lockout.
                errorMessage = outcome.errorMessage
                    ?: if (s.isVi) "Mật khẩu chính không đúng." else "Incorrect master password."
                triggerShake()
            }
        }
    }

    // Vault door palette synchronized with Figma Frame 09
    val topPlateColor = c.unlockTopPlate
    val seamDarkLine = c.unlockSeamDark
    val seamHighlightLine = c.unlockSeamHighlight
    val masterFocusRequester = remember { FocusRequester() }

    BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
        val totalHeight = maxHeight
        val topPlateHeight = (totalHeight * 0.25f).coerceAtLeast(136.dp)
        val bottomPlateHeight = totalHeight - topPlateHeight
        val dialSize = if (fold.isNarrowCover) 86.dp else 94.dp

        val topPlatePx = with(density) { topPlateHeight.toPx() }
        val bottomPlatePx = with(density) { bottomPlateHeight.toPx() }
        val dialHalfPx = with(density) { (dialSize / 2).toPx() }
        val split = doorSplit.value

        // ── TOP VAULT DOOR PLATE (slides UP when unlocked) ──────────────────
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(topPlateHeight)
                .align(Alignment.TopCenter)
                .graphicsLayer {
                    translationY = -split * (topPlatePx + dialHalfPx + 48f)
                }
                .background(topPlateColor),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .align(Alignment.BottomCenter)
                    .background(seamDarkLine),
            )
        }

        // ── BOTTOM VAULT DOOR PLATE (slides DOWN when unlocked) ─────────────
        val bottomPlateModifier = if (c.isDark) {
            Modifier.background(
                Brush.verticalGradient(
                    0.0f to c.ambientBgTop,
                    0.54f to c.ambientBgTop,
                    0.84f to c.ambientBgBottom,
                    1.0f to c.ambientBgBottom,
                ),
            )
        } else {
            Modifier.background(c.unlockBottomPlate)
        }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(bottomPlateHeight)
                .align(Alignment.BottomCenter)
                .graphicsLayer {
                    translationY = split * (bottomPlatePx + 48f)
                }
                .then(bottomPlateModifier),
        ) {
            if (c.isDark) {
                OpenVaultDotGridOverlay(
                    modifier = Modifier.fillMaxSize(),
                    fadeStartFraction = 0.36f,
                )
            }

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .align(Alignment.TopCenter)
                    .background(seamHighlightLine),
            )

            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .navigationBarsPadding()
                    .imePadding()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = if (fold.isNarrowCover) 16.dp else 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Spacer(modifier = Modifier.height(dialSize / 2 + 44.dp))

                // ── MASTER PASSWORD MODE (Frame 09) ────────────────────
                Row(
                    modifier = Modifier
                        .widthIn(max = 380.dp)
                        .fillMaxWidth()
                        .height(54.dp)
                        .offset { IntOffset(shakeOffset.value.roundToInt(), 0) }
                        .clip(RoundedCornerShape(12.dp))
                        .background(c.inputFill)
                        .border(
                            width = 1.5.dp,
                            color = if (errorMessage != null) c.danger else c.accent,
                            shape = RoundedCornerShape(12.dp),
                        )
                        .clickable(enabled = !busy && !isUnlockedReveal) {
                            masterFocusRequester.requestFocus()
                        },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .padding(start = 16.dp, end = 4.dp),
                        contentAlignment = Alignment.CenterStart,
                    ) {
                        if (masterPassword.isEmpty()) {
                            Text(
                                text = if (s.isVi) "Nhập mật khẩu chính" else "Enter master password",
                                color = c.textSecondary,
                                fontSize = 14.sp,
                            )
                        }
                        BasicTextField(
                            value = masterPassword,
                            onValueChange = {
                                masterPassword = it
                                errorMessage = null
                            },
                            singleLine = true,
                            enabled = !busy && !isUnlockedReveal,
                            visualTransformation = if (showPassword) VisualTransformation.None else PasswordVisualTransformation(),
                            textStyle = TextStyle(
                                color = c.textPrimary,
                                fontSize = 14.5.sp,
                                fontFamily = if (!showPassword && masterPassword.isNotEmpty()) OpenVaultMonoFontFamily else OpenVaultSansFontFamily,
                                fontWeight = FontWeight.Normal,
                            ),
                            cursorBrush = SolidColor(c.accent),
                            keyboardOptions = KeyboardOptions(
                                keyboardType = KeyboardType.Password,
                                imeAction = ImeAction.Done,
                            ),
                            keyboardActions = KeyboardActions(onDone = { submitMasterPassword() }),
                            modifier = Modifier
                                .fillMaxWidth()
                                .focusRequester(masterFocusRequester),
                        )
                    }

                    IconButton(
                        onClick = { showPassword = !showPassword },
                        modifier = Modifier.size(38.dp),
                    ) {
                        Icon(
                            if (showPassword) Icons.Rounded.VisibilityOff else Icons.Rounded.Visibility,
                            contentDescription = null,
                            tint = c.textSecondary,
                            modifier = Modifier.size(19.dp),
                        )
                    }

                    Box(
                        modifier = Modifier
                            .width(1.dp)
                            .height(26.dp)
                            .background(c.divider),
                    )

                    Box(
                        modifier = Modifier
                            .width(52.dp)
                            .height(54.dp)
                            .clickable(enabled = !busy && !isUnlockedReveal) {
                                if (masterPassword.isNotEmpty()) {
                                    submitMasterPassword()
                                } else if (canUseBiometric) {
                                    launchBiometricPrompt()
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        when {
                            busy -> CircularProgressIndicator(
                                color = c.accent,
                                strokeWidth = 2.dp,
                                modifier = Modifier.size(20.dp),
                            )
                            masterPassword.isNotEmpty() -> Icon(
                                Icons.AutoMirrored.Rounded.ArrowForward,
                                contentDescription = s.unlockButton,
                                tint = c.accent,
                                modifier = Modifier.size(22.dp),
                            )
                            canUseBiometric -> Icon(
                                Icons.Rounded.Fingerprint,
                                contentDescription = s.unlockWithBiometricsCta,
                                tint = c.accent,
                                modifier = Modifier.size(25.dp),
                            )
                            else -> Icon(
                                Icons.AutoMirrored.Rounded.ArrowForward,
                                contentDescription = s.unlockButton,
                                tint = c.textMuted,
                                modifier = Modifier.size(21.dp),
                            )
                        }
                    }
                }

                Spacer(modifier = Modifier.height(14.dp))
                Text(
                    text = if (canUseBiometric) {
                        if (s.isVi) "Nhấn biểu tượng vân tay hoặc nhập Mật khẩu chính" else "Tap the fingerprint icon or enter Master Password"
                    } else {
                        if (s.isVi) "Nhập Mật khẩu chính để mở khóa" else "Enter Master Password to unlock"
                    },
                    color = c.textSecondary,
                    fontSize = 13.sp,
                    textAlign = TextAlign.Center,
                )

                if (canUseBiometric) {
                    Spacer(modifier = Modifier.height(16.dp))
                    OutlinedButton(
                        onClick = { launchBiometricPrompt() },
                        enabled = !busy && !isUnlockedReveal,
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.outlinedButtonColors(
                            containerColor = c.tonalButtonBg,
                            contentColor = c.accent,
                        ),
                        border = BorderStroke(1.dp, c.tonalButtonBorder),
                        contentPadding = PaddingValues(horizontal = 18.dp, vertical = 10.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Fingerprint,
                            contentDescription = null,
                            modifier = Modifier.size(20.dp),
                        )
                        Spacer(modifier = Modifier.width(8.dp))
                        Text(
                            text = if (s.isVi) "Mở khóa bằng vân tay" else "Unlock with Fingerprint",
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                }

                if (errorMessage != null) {
                    Spacer(modifier = Modifier.height(10.dp))
                    Text(
                        text = errorMessage!!,
                        color = c.danger,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        textAlign = TextAlign.Center,
                    )
                }

                Spacer(modifier = Modifier.weight(1f, fill = true))
                Spacer(modifier = Modifier.height(16.dp))

                // Footer links (Frame 09)
                if (allowLogout) {
                    Row(
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.padding(bottom = 22.dp),
                    ) {
                        TextButton(
                            onClick = { scope.launch { repository.logout(allDevices = false) } },
                            enabled = !isUnlockedReveal,
                        ) {
                            Text(
                                if (s.isVi) "Đăng xuất" else "Sign out",
                                color = c.textSecondary,
                                fontSize = 13.5.sp,
                            )
                        }
                    }
                }
            }
        }

        // ── CENTERED ROTATING KEYHOLE DIAL RIGHT ON THE SEAM ────────────────
        Box(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .offset(y = topPlateHeight - dialSize / 2)
                .graphicsLayer {
                    translationY = -split * (topPlatePx + dialHalfPx + 48f)
                }
                .size(dialSize),
            contentAlignment = Alignment.Center,
        ) {
            OpenVaultKeyholeDial(
                rotationDegrees = keyholeRotation.value,
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}
