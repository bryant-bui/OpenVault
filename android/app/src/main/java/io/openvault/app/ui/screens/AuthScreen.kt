package io.openvault.app.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.openvault.app.core.network.ServerUrlValidator
import io.openvault.app.core.security.AppPreferences
import io.openvault.app.data.VaultRepository
import io.openvault.app.ui.components.OpenVaultAmbientBackdrop
import io.openvault.app.ui.components.OpenVaultBrandCrest
import io.openvault.app.ui.theme.LocalFoldableLayout
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.LocalStrings
import io.openvault.app.ui.theme.OpenVaultMonoFontFamily
import io.openvault.app.ui.theme.OpenVaultSansFontFamily
import kotlinx.coroutines.launch

@Composable
fun AuthScreen(
    repository: VaultRepository,
    initialRegister: Boolean = false,
    onBackToOnboarding: (() -> Unit)? = null,
    onAuthenticated: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current
    val scope = rememberCoroutineScope()

    var isRegister by remember(initialRegister) { mutableStateOf(initialRegister) }
    var switchedFromSignIn by remember { mutableStateOf(false) }
    var serverUrl by remember { mutableStateOf(repository.preferences.getServerUrl()) }
    var showServerEditor by remember { mutableStateOf(false) }
    var email by remember { mutableStateOf("") }
    var displayName by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var confirmPassword by remember { mutableStateOf("") }
    var hint by remember { mutableStateOf("") }
    var showPassword by remember { mutableStateOf(false) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    val canNavigateBack = (isRegister && (switchedFromSignIn || onBackToOnboarding != null)) ||
        (!isRegister && onBackToOnboarding != null)

    OpenVaultAmbientBackdrop(showDotGrid = true) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .imePadding()
                .verticalScroll(rememberScrollState()),
            contentAlignment = Alignment.TopCenter,
        ) {
            if (canNavigateBack) {
                IconButton(
                    onClick = {
                        if (isRegister && switchedFromSignIn) {
                            isRegister = false
                            switchedFromSignIn = false
                            error = null
                        } else {
                            onBackToOnboarding?.invoke()
                        }
                    },
                    modifier = Modifier
                        .align(Alignment.TopStart)
                        .padding(8.dp),
                ) {
                    Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = s.back, tint = c.textPrimary)
                }
            }

            Column(
                modifier = Modifier
                    .widthIn(max = 460.dp)
                    .fillMaxWidth()
                    .padding(horizontal = if (fold.isNarrowCover) 16.dp else 22.dp, vertical = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Spacer(modifier = Modifier.height(if (canNavigateBack) 28.dp else 10.dp))
                OpenVaultBrandCrest(size = 60.dp)

                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        text = "OpenVault",
                        color = c.textPrimary,
                        fontSize = 25.sp,
                        fontWeight = FontWeight.Bold,
                        letterSpacing = (-0.5).sp,
                    )
                    Text(
                        text = if (s.isVi) "Kho mật khẩu Zero-Knowledge chuẩn Bitwarden" else "Zero-Knowledge Vault · Bitwarden Compatible",
                        color = c.textSecondary,
                        fontSize = 13.5.sp,
                        textAlign = TextAlign.Center,
                    )
                }

                Spacer(modifier = Modifier.height(2.dp))

                Column(
                    modifier = Modifier.fillMaxWidth(),
                    verticalArrangement = Arrangement.spacedBy(13.dp),
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(c.midnightCard)
                            .then(
                                if (!c.isDark) {
                                    Modifier.border(0.9.dp, c.cardBorder, RoundedCornerShape(10.dp))
                                } else {
                                    Modifier
                                },
                            )
                            .clickable { showServerEditor = !showServerEditor }
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Icon(Icons.Rounded.Cloud, contentDescription = null, tint = c.accent, modifier = Modifier.size(16.dp))
                        Text(
                            text = if (s.isVi) "Máy chủ đám mây OpenVault" else "OpenVault Cloud Server",
                            color = c.textPrimary,
                            fontSize = 12.5.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            text = if (showServerEditor) (if (s.isVi) "Ẩn" else "Hide") else (if (s.isVi) "Tùy chỉnh" else "Custom"),
                            color = c.accent,
                            fontSize = 12.5.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }

                    // Audit M-AN-6: only https:// is accepted (http://localhost only in
                    // debug builds). The error is shown inline before any request is sent.
                    val serverUrlError = remember(serverUrl) {
                        runCatching { ServerUrlValidator.validate(serverUrl) }
                            .exceptionOrNull()?.message
                    }

                    AnimatedVisibility(visible = showServerEditor) {
                        OpenVaultAuthTextField(
                            value = serverUrl,
                            onValueChange = { serverUrl = it },
                            label = if (s.isVi) "URL Máy chủ" else "Server URL",
                            placeholder = AppPreferences.DEFAULT_SERVER_URL,
                            enabled = !loading,
                            isError = serverUrlError != null,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }

                    if (showServerEditor && serverUrlError != null) {
                        Text(
                            text = serverUrlError,
                            color = c.danger,
                            fontSize = 12.5.sp,
                            fontWeight = FontWeight.Medium,
                        )
                    }

                    OpenVaultAuthTextField(
                        value = email,
                        onValueChange = { email = it; error = null },
                        label = "Email",
                        enabled = !loading,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
                        modifier = Modifier.fillMaxWidth(),
                    )

                    if (isRegister) {
                        OpenVaultAuthTextField(
                            value = displayName,
                            onValueChange = { displayName = it },
                            label = if (s.isVi) "Tên hiển thị (tùy chọn)" else "Display name (optional)",
                            enabled = !loading,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }

                    OpenVaultAuthTextField(
                        value = password,
                        onValueChange = { password = it; error = null },
                        label = s.masterPassword,
                        enabled = !loading,
                        isMonospace = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                        visualTransformation = if (showPassword) VisualTransformation.None else PasswordVisualTransformation(),
                        trailingIcon = {
                            IconButton(
                                onClick = { showPassword = !showPassword },
                                modifier = Modifier.size(36.dp),
                            ) {
                                Icon(
                                    if (showPassword) Icons.Rounded.VisibilityOff else Icons.Rounded.Visibility,
                                    contentDescription = null,
                                    tint = c.textSecondary,
                                    modifier = Modifier.size(19.dp),
                                )
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                    )

                    if (isRegister) {
                        OpenVaultAuthTextField(
                            value = confirmPassword,
                            onValueChange = { confirmPassword = it; error = null },
                            label = if (s.isVi) "Xác nhận mật khẩu chính" else "Confirm master password",
                            enabled = !loading,
                            isMonospace = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                            visualTransformation = if (showPassword) VisualTransformation.None else PasswordVisualTransformation(),
                            modifier = Modifier.fillMaxWidth(),
                        )
                        OpenVaultAuthTextField(
                            value = hint,
                            onValueChange = { hint = it },
                            label = if (s.isVi) "Gợi ý mật khẩu (tùy chọn)" else "Password hint (optional)",
                            enabled = !loading,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }

                    if (error != null) {
                        Text(text = error!!, color = c.danger, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                    }

                    val submitAuth: () -> Unit = {
                        val urlError = runCatching { ServerUrlValidator.validate(serverUrl) }
                            .exceptionOrNull()?.message
                        if (urlError != null) {
                            error = urlError
                        } else {
                            val cleanEmail = email.trim()
                            if (cleanEmail.isBlank() || !cleanEmail.contains("@")) {
                                error = if (s.isVi) "Vui lòng nhập email hợp lệ." else "Please enter a valid email address."
                            } else if (password.length < 8) {
                                error = if (s.isVi) "Mật khẩu chính cần tối thiểu 8 ký tự." else "Master password must be at least 8 characters."
                            } else if (isRegister && password != confirmPassword) {
                                error = if (s.isVi) "Mật khẩu xác nhận không khớp." else "Master passwords do not match."
                            } else {
                                loading = true
                                error = null
                                scope.launch {
                                    runCatching {
                                        if (isRegister) {
                                            repository.register(serverUrl, cleanEmail, displayName, password, hint)
                                        } else {
                                            repository.login(serverUrl, cleanEmail, password)
                                        }
                                    }
                                        .onSuccess {
                                            loading = false
                                            onAuthenticated()
                                        }
                                        .onFailure { ex ->
                                            loading = false
                                            error = ex.message ?: if (s.isVi) "Không thể kết nối máy chủ." else "Could not reach server."
                                        }
                                }
                            }
                        }
                    }

                    if (!isRegister) {
                        // Frame 06: Side-by-side Primary Sign In + Tonal Create Account
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Button(
                                onClick = submitAuth,
                                enabled = !loading,
                                shape = RoundedCornerShape(12.dp),
                                colors = ButtonDefaults.buttonColors(
                                    containerColor = c.accentButtonBg,
                                    contentColor = c.accentButtonFg,
                                ),
                                modifier = Modifier
                                    .weight(1f)
                                    .height(48.dp),
                            ) {
                                if (loading) {
                                    CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                                } else {
                                    Text(
                                        text = s.signInAction,
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        maxLines = 1,
                                    )
                                }
                            }

                            Surface(
                                onClick = {
                                    switchedFromSignIn = true
                                    isRegister = true
                                    error = null
                                },
                                enabled = !loading,
                                shape = RoundedCornerShape(12.dp),
                                color = c.tonalButtonBg,
                                border = BorderStroke(1.dp, c.tonalButtonBorder),
                                modifier = Modifier
                                    .weight(1f)
                                    .height(48.dp),
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Text(
                                        text = s.createAccountAction,
                                        color = c.navActiveContent,
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        maxLines = 1,
                                    )
                                }
                            }
                        }
                    } else {
                        // Frame 07: Full-width Primary Sign Up button + Sign In switch link
                        Button(
                            onClick = submitAuth,
                            enabled = !loading,
                            shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.buttonColors(
                                containerColor = c.accentButtonBg,
                                contentColor = c.accentButtonFg,
                            ),
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(48.dp),
                        ) {
                            if (loading) {
                                CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(19.dp))
                                Spacer(modifier = Modifier.size(10.dp))
                                Text(
                                    if (s.isVi) "Đang dẫn xuất khóa Argon2id…" else "Deriving Argon2id key…",
                                    fontWeight = FontWeight.SemiBold,
                                )
                            } else {
                                Text(
                                    text = s.signUpAction,
                                    fontSize = 15.5.sp,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            }
                        }

                        Row(
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .clickable(enabled = !loading) {
                                    isRegister = false
                                    switchedFromSignIn = false
                                    error = null
                                }
                                .padding(vertical = 4.dp),
                        ) {
                            Text(
                                text = "${s.alreadyHaveAccount} ",
                                color = c.textSecondary,
                                fontSize = 13.sp,
                            )
                            Text(
                                text = s.signInAction,
                                color = c.accent,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                            )
                        }
                    }
                }

                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(Icons.Rounded.Lock, contentDescription = null, tint = c.textMuted, modifier = Modifier.size(13.dp))
                    Text(
                        if (s.isVi) "Mã hóa AES-256-CBC + HMAC-SHA256" else "AES-256-CBC + HMAC-SHA256 encryption",
                        color = c.textMuted,
                        fontSize = 11.5.sp,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
    }
}

@Composable
private fun OpenVaultAuthTextField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    enabled: Boolean = true,
    isError: Boolean = false,
    isMonospace: Boolean = false,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    trailingIcon: (@Composable () -> Unit)? = null,
) {
    val c = LocalOpenVaultColors.current
    val focusRequester = remember { FocusRequester() }
    var isFocused by remember { mutableStateOf(false) }

    val floated = isFocused || value.isNotEmpty() || !placeholder.isNullOrEmpty()
    val borderColor by animateColorAsState(
        targetValue = when {
            isError -> c.danger
            isFocused -> c.accent
            else -> c.midnightBorder
        },
        label = "auth_field_border",
    )
    val labelColor by animateColorAsState(
        targetValue = when {
            isError -> c.danger
            isFocused -> c.accent
            else -> c.textSecondary
        },
        label = "auth_field_label",
    )

    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(c.inputFill)
            .border(
                width = if (isFocused || isError) 1.5.dp else 1.dp,
                color = borderColor,
                shape = RoundedCornerShape(10.dp),
            )
            .clickable(enabled = enabled) { focusRequester.requestFocus() }
            .padding(
                start = 15.dp,
                end = if (trailingIcon != null) 6.dp else 15.dp,
                top = 8.dp,
                bottom = 8.dp,
            ),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.Center,
        ) {
            AnimatedVisibility(visible = floated) {
                Text(
                    text = label,
                    color = labelColor,
                    fontSize = 11.sp,
                    lineHeight = 14.sp,
                    fontWeight = if (isFocused) FontWeight.SemiBold else FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(bottom = 2.dp),
                )
            }
            Box(
                modifier = Modifier.fillMaxWidth(),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (!floated) {
                    Text(
                        text = label,
                        color = labelColor,
                        fontSize = 14.sp,
                        lineHeight = 18.sp,
                        fontWeight = FontWeight.Normal,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                } else if (value.isEmpty() && !placeholder.isNullOrEmpty()) {
                    Text(
                        text = placeholder,
                        color = c.textMuted,
                        fontSize = 13.5.sp,
                        lineHeight = 18.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                BasicTextField(
                    value = value,
                    onValueChange = onValueChange,
                    enabled = enabled,
                    singleLine = true,
                    visualTransformation = visualTransformation,
                    keyboardOptions = keyboardOptions,
                    cursorBrush = SolidColor(c.accent),
                    textStyle = TextStyle(
                        color = c.textPrimary,
                        fontSize = 14.sp,
                        lineHeight = 18.sp,
                        fontFamily = if (isMonospace) OpenVaultMonoFontFamily else OpenVaultSansFontFamily,
                    ),
                    modifier = Modifier
                        .fillMaxWidth()
                        .focusRequester(focusRequester)
                        .onFocusChanged { isFocused = it.isFocused },
                )
            }
        }
        trailingIcon?.invoke()
    }
}
