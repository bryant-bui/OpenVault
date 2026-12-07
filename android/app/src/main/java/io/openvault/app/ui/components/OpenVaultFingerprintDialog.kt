package io.openvault.app.ui.components

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.hardware.fingerprint.FingerprintManager
import android.os.Build
import android.os.CancellationSignal
import android.view.WindowManager
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Fingerprint
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.compose.ui.window.SecureFlagPolicy
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import io.openvault.app.core.security.AppThemeMode
import io.openvault.app.core.security.BiometricKeyManager
import io.openvault.app.core.security.BiometricKeyManager.CustomFingerprintRequest
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.LocalStrings
import io.openvault.app.ui.theme.OpenVaultTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

private enum class FingerprintPromptStatus {
    SCANNING,
    HELP,
    ERROR,
    SUCCESS,
}

private tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

/**
 * Registers the current Activity as capable of rendering OpenVault's custom fingerprint popup
 * and mounts the floating dialog whenever a [CustomFingerprintRequest] targets that Activity.
 */
@Composable
fun OpenVaultFingerprintDialogHost() {
    val context = LocalContext.current
    val hostActivity = remember(context) { context.findActivity() }
    val request by BiometricKeyManager.customFingerprintRequest.collectAsState()

    DisposableEffect(hostActivity) {
        if (hostActivity != null) {
            BiometricKeyManager.registerCustomPromptHost(hostActivity)
        }
        onDispose {
            if (hostActivity != null) {
                BiometricKeyManager.unregisterCustomPromptHost(hostActivity)
            }
        }
    }

    val activeRequest = request
    if (activeRequest != null && activeRequest.activity === hostActivity) {
        OpenVaultFingerprintDialog(request = activeRequest)
    }
}

@Suppress("DEPRECATION")
@Composable
private fun OpenVaultFingerprintDialog(request: CustomFingerprintRequest) {
    val s = LocalStrings.current
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val haptic = LocalHapticFeedback.current
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()

    var status by remember(request.id) { mutableStateOf(FingerprintPromptStatus.SCANNING) }
    var message by remember(request.id) { mutableStateOf(s.fingerprintPromptHint) }
    val shakeOffset = remember(request.id) { Animatable(0f) }

    val cancellationSignal = remember(request.id) { CancellationSignal() }
    val finishedRef = remember(request.id) { booleanArrayOf(false) }

    fun cancelAndDismiss() {
        if (!finishedRef[0]) {
            finishedRef[0] = true
            runCatching { cancellationSignal.cancel() }
            BiometricKeyManager.dismissCustomFingerprintRequest(request.id)
        }
    }

    DisposableEffect(request.id, lifecycleOwner) {
        val fm = context.getSystemService(FingerprintManager::class.java)
        if (fm == null) {
            finishedRef[0] = true
            BiometricKeyManager.dismissCustomFingerprintRequest(request.id)
            request.fallbackToSystem()
            return@DisposableEffect onDispose { }
        }

        val callback = object : FingerprintManager.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: FingerprintManager.AuthenticationResult?) {
                if (finishedRef[0]) return
                val authedCipher = result?.cryptoObject?.cipher
                finishedRef[0] = true
                if (authedCipher != null) {
                    status = FingerprintPromptStatus.SUCCESS
                    message = s.fingerprintVerified
                    haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                    scope.launch {
                        delay(160L)
                        BiometricKeyManager.dismissCustomFingerprintRequest(request.id)
                        request.onSuccess(authedCipher)
                    }
                } else {
                    BiometricKeyManager.dismissCustomFingerprintRequest(request.id)
                    request.onError(
                        if (s.isVi) {
                            "Không nhận được khóa sinh trắc học từ Android Keystore."
                        } else {
                            "Missing biometric key from Android Keystore."
                        },
                    )
                }
            }

            override fun onAuthenticationFailed() {
                if (finishedRef[0]) return
                status = FingerprintPromptStatus.ERROR
                message = s.fingerprintNotRecognized
                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                scope.launch {
                    val px = with(density) { 8.dp.toPx() }
                    for (target in listOf(-px, px, -px * 0.6f, px * 0.6f, 0f)) {
                        shakeOffset.animateTo(target, animationSpec = tween(36))
                    }
                }
            }

            override fun onAuthenticationHelp(helpMsgId: Int, helpString: CharSequence?) {
                if (finishedRef[0]) return
                val help = helpString?.toString()?.takeIf { it.isNotBlank() } ?: return
                status = FingerprintPromptStatus.HELP
                message = help
            }

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
                if (finishedRef[0]) return
                finishedRef[0] = true
                BiometricKeyManager.dismissCustomFingerprintRequest(request.id)
                // FINGERPRINT_ERROR_CANCELED = 5, FINGERPRINT_ERROR_USER_CANCELED = 10
                if (errorCode != 5 && errorCode != 10) {
                    val text = errString?.toString()?.takeIf { it.isNotBlank() }
                        ?: if (s.isVi) "Xác thực vân tay thất bại." else "Fingerprint authentication failed."
                    request.onError(text)
                }
            }
        }

        val started = runCatching {
            fm.authenticate(
                FingerprintManager.CryptoObject(request.cipher),
                cancellationSignal,
                0,
                callback,
                null,
            )
        }.isSuccess

        if (!started) {
            finishedRef[0] = true
            BiometricKeyManager.dismissCustomFingerprintRequest(request.id)
            request.fallbackToSystem()
            return@DisposableEffect onDispose { }
        }

        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) {
                cancelAndDismiss()
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)

        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            if (!finishedRef[0]) {
                finishedRef[0] = true
                runCatching { cancellationSignal.cancel() }
            }
        }
    }

    val c = LocalOpenVaultColors.current
    val supportsWindowBlur = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    Dialog(
        onDismissRequest = ::cancelAndDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            dismissOnBackPress = true,
            dismissOnClickOutside = true,
            securePolicy = SecureFlagPolicy.Inherit,
        ),
    ) {
        val dialogWindow = (LocalView.current.parent as? DialogWindowProvider)?.window
        SideEffect {
            dialogWindow?.setDimAmount(if (c.isDark) 0.72f else 0.40f)
            if (supportsWindowBlur && dialogWindow != null) {
                dialogWindow.addFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND)
                val attrs = dialogWindow.attributes
                attrs.blurBehindRadius = with(density) { (GlassStyle.SHEET.frostDp * 0.75f).toPx().roundToInt() }
                dialogWindow.attributes = attrs
            }
        }
        OpenVaultFingerprintCard(
            status = status,
            statusMessage = message,
            negativeText = request.negativeText,
            shakeOffsetPx = shakeOffset.value,
            supportsWindowBlur = supportsWindowBlur,
            onNegativeClick = ::cancelAndDismiss,
        )
    }
}

@Composable
private fun OpenVaultFingerprintCard(
    status: FingerprintPromptStatus,
    statusMessage: String,
    negativeText: String,
    shakeOffsetPx: Float,
    supportsWindowBlur: Boolean = false,
    onNegativeClick: () -> Unit,
) {
    val c = LocalOpenVaultColors.current

    val accentColor by animateColorAsState(
        targetValue = when (status) {
            FingerprintPromptStatus.SCANNING -> c.accent
            FingerprintPromptStatus.HELP -> c.warning
            FingerprintPromptStatus.ERROR -> c.danger
            FingerprintPromptStatus.SUCCESS -> c.success
        },
        animationSpec = tween(180),
        label = "fp_accent_color",
    )

    val messageColor by animateColorAsState(
        targetValue = when (status) {
            FingerprintPromptStatus.SCANNING -> c.textSecondary
            FingerprintPromptStatus.HELP -> c.warning
            FingerprintPromptStatus.ERROR -> c.danger
            FingerprintPromptStatus.SUCCESS -> c.success
        },
        animationSpec = tween(180),
        label = "fp_msg_color",
    )

    val infiniteTransition = rememberInfiniteTransition(label = "fp_pulse")
    val pulseFraction by infiniteTransition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 1400, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse,
        ),
        label = "fp_pulse_fraction",
    )
    val iconScale = if (status == FingerprintPromptStatus.SCANNING) 0.96f + pulseFraction * 0.08f else 1f
    val iconAlpha = if (status == FingerprintPromptStatus.SCANNING) 0.84f + pulseFraction * 0.16f else 1f

    // Liquid Glass Fingerprint Popup matching Figma Frame 10 (159:3229)
    OnePassGlassSurface(
        modifier = Modifier
            .fillMaxWidth(0.88f)
            .widthIn(max = 320.dp)
            .offset { IntOffset(shakeOffsetPx.roundToInt(), 0) },
        shape = RoundedCornerShape(24.dp),
        style = GlassStyle.SHEET,
        backdrop = null,
        tintColor = if (supportsWindowBlur) c.surfaceGlass else c.surface.copy(alpha = 0.94f),
        borderColor = c.borderGlass,
        borderWidth = 1.dp,
        padding = PaddingValues(horizontal = 24.dp, vertical = 24.dp),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Icon(
                imageVector = if (status == FingerprintPromptStatus.SUCCESS) {
                    Icons.Rounded.CheckCircle
                } else {
                    Icons.Rounded.Fingerprint
                },
                contentDescription = null,
                tint = accentColor,
                modifier = Modifier
                    .size(46.dp)
                    .graphicsLayer {
                        scaleX = iconScale
                        scaleY = iconScale
                        alpha = iconAlpha
                    },
            )

            Spacer(modifier = Modifier.height(16.dp))

            Text(
                text = statusMessage,
                color = messageColor,
                fontSize = 13.5.sp,
                lineHeight = 19.sp,
                textAlign = TextAlign.Center,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )

            Spacer(modifier = Modifier.height(20.dp))

            Button(
                onClick = onNegativeClick,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(46.dp),
                shape = RoundedCornerShape(12.dp),
                colors = ButtonDefaults.buttonColors(
                    containerColor = c.accentButtonBg,
                    contentColor = c.accentButtonFg,
                ),
                contentPadding = PaddingValues(horizontal = 16.dp),
            ) {
                Text(
                    text = negativeText,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Preview(showBackground = true, backgroundColor = 0xFF000000)
@Composable
private fun OpenVaultFingerprintCardDarkPreview() {
    OpenVaultTheme(themeMode = AppThemeMode.DARK) {
        Box(modifier = Modifier.padding(24.dp)) {
            OpenVaultFingerprintCard(
                status = FingerprintPromptStatus.SCANNING,
                statusMessage = "Vui lòng quét vân tay để tiếp tục",
                negativeText = "Dùng mật khẩu",
                shakeOffsetPx = 0f,
                onNegativeClick = {},
            )
        }
    }
}

@Preview(showBackground = true, backgroundColor = 0xFFF3F5F8)
@Composable
private fun OpenVaultFingerprintCardLightPreview() {
    OpenVaultTheme(themeMode = AppThemeMode.LIGHT) {
        Box(modifier = Modifier.padding(24.dp)) {
            OpenVaultFingerprintCard(
                status = FingerprintPromptStatus.ERROR,
                statusMessage = "Vân tay không khớp. Vui lòng thử lại.",
                negativeText = "Dùng mật khẩu",
                shakeOffsetPx = 0f,
                onNegativeClick = {},
            )
        }
    }
}
