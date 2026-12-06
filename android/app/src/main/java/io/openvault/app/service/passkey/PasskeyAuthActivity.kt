package io.openvault.app.service.passkey

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.OnBackPressedCallback
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.annotation.RequiresApi
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.GetCredentialResponse
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PasswordCredential
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialUnknownException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialUnknownException
import androidx.credentials.exceptions.NoCredentialException
import androidx.credentials.provider.PendingIntentHandler
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import io.openvault.app.OpenVaultApplication
import io.openvault.app.core.crypto.PasskeyCryptoEngine
import io.openvault.app.core.security.VaultLockState
import io.openvault.app.ui.components.OnePassCard
import io.openvault.app.ui.screens.UnlockScreen
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.OpenVaultTheme
import io.openvault.app.ui.theme.ProvideFoldableLayout
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val PasskeyPurple = Color(0xFF7253ED)

/**
 * Streamlined Android 14+ Credential Manager Activity:
 * - When OpenVault is ALREADY UNLOCKED: completes Passkey sign-in / creation / password fill
 *   immediately on a translucent window with ZERO extra confirmation screen.
 * - When OpenVault is LOCKED: presents [UnlockScreen] (auto-triggering BiometricPrompt,
 *   with 6-digit auto-unlock PIN and Master Password), then completes immediately on unlock.
 *
 * Security gates enforced here (audit H-AN-1 / H-AN-2 / M-AN-7):
 * - Native-app passkey requests are verified against the RP's Digital Asset Links; an
 *   unverified/unavailable link shows an explicit warning (RP ID + package name) and
 *   requires a separate user confirmation before any key is created or signed.
 * - ACTION_GET_PASSWORD re-validates the requesting origin against the item, exactly like
 *   the passkey branches (the listing step alone is not enough).
 * - After a successful assertion the passkey signature counter is persisted server-side.
 */
@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class PasskeyAuthActivity : FragmentActivity() {

    companion object {
        private const val ACTION_CREATE_PASSKEY = "io.openvault.app.action.PASSKEY_CREATE"
        private const val ACTION_GET_PASSKEY = "io.openvault.app.action.PASSKEY_GET"
        private const val ACTION_GET_PASSWORD = "io.openvault.app.action.PASSWORD_GET"
        private const val ACTION_UNLOCK_FOR_GET = "io.openvault.app.action.PASSKEY_UNLOCK_FOR_GET"

        private const val EXTRA_CIPHER_ID = "ov_pk_cipher_id"
        private const val EXTRA_CREDENTIAL_ID = "ov_pk_credential_id"

        fun createPasskeyCreateIntent(context: Context): Intent =
            Intent(context, PasskeyAuthActivity::class.java).apply {
                action = ACTION_CREATE_PASSKEY
            }

        fun createPasskeyGetIntent(
            context: Context,
            cipherId: String,
            credentialId: String,
        ): Intent = Intent(context, PasskeyAuthActivity::class.java).apply {
            action = ACTION_GET_PASSKEY
            putExtra(EXTRA_CIPHER_ID, cipherId)
            putExtra(EXTRA_CREDENTIAL_ID, credentialId)
        }

        fun createPasswordGetIntent(
            context: Context,
            cipherId: String,
        ): Intent = Intent(context, PasskeyAuthActivity::class.java).apply {
            action = ACTION_GET_PASSWORD
            putExtra(EXTRA_CIPHER_ID, cipherId)
        }

        fun createUnlockForGetIntent(context: Context): Intent =
            Intent(context, PasskeyAuthActivity::class.java).apply {
                action = ACTION_UNLOCK_FOR_GET
            }
    }

    private sealed interface ActionOutcome {
        data object Completed : ActionOutcome
        data class RecoverableError(val message: String) : ActionOutcome

        /** Native-app request whose Digital Asset Links could not be verified (H-AN-1). */
        data class NeedsNativeAppConfirmation(val check: NativeAppCheck) : ActionOutcome
    }

    /** Result of a Digital Asset Links check for one native-app passkey request. */
    data class NativeAppCheck(
        val rpId: String,
        val packageName: String,
        val result: DigitalAssetLinksVerifier.VerificationResult,
    )

    /** RP+package the user already explicitly approved in this activity instance. */
    private var confirmedNativeKey: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val container = (application as OpenVaultApplication).container
        if (container.preferences.settings.value.flagSecureEnabled) {
            window.setFlags(
                WindowManager.LayoutParams.FLAG_SECURE,
                WindowManager.LayoutParams.FLAG_SECURE,
            )
        }

        val action = intent.action.orEmpty()

        onBackPressedDispatcher.addCallback(
            this,
            object : OnBackPressedCallback(true) {
                override fun handleOnBackPressed() {
                    cancelAndFinish(action)
                }
            },
        )

        // Fast zero-flicker silent path when OpenVault is already unlocked for instant local actions
        val alreadyUnlocked = container.sessionManager.enforceAutoLockIfExpired()
        if (alreadyUnlocked && (action == ACTION_GET_PASSKEY || action == ACTION_GET_PASSWORD || action == ACTION_UNLOCK_FOR_GET)) {
            lifecycleScope.launch {
                val outcome = executeAction(action)
                if (outcome is ActionOutcome.RecoverableError) {
                    renderComposeFlow(action, initialError = outcome.message)
                } else if (outcome is ActionOutcome.NeedsNativeAppConfirmation) {
                    // Native app without a verified Digital Asset Links association: fall
                    // back to the Compose flow so the user sees the explicit warning.
                    renderComposeFlow(action, initialNativeWarning = outcome.check)
                }
            }
            return
        }

        renderComposeFlow(action, initialError = null)
    }

    private fun renderComposeFlow(
        action: String,
        initialError: String? = null,
        initialNativeWarning: NativeAppCheck? = null,
    ) {
        enableEdgeToEdge()
        val container = (application as OpenVaultApplication).container

        setContent {
            val settings by container.preferences.settings.collectAsState()
            val lockState by container.sessionManager.lockState.collectAsState()

            var retryNonce by remember { mutableIntStateOf(0) }
            var errorMessage by remember { mutableStateOf(initialError) }
            var nativeWarning by remember { mutableStateOf(initialNativeWarning) }
            var showSlowProgressPill by remember { mutableStateOf(false) }

            OpenVaultTheme(
                themeMode = settings.themeMode,
                language = settings.language,
                showWebsiteIcons = settings.showWebsiteIcons,
                allowThirdPartyFavicons = settings.allowThirdPartyFavicons,
                accountAvatarBase64 = settings.accountAvatarBase64,
                customFingerprintDialog = settings.customFingerprintDialog,
            ) {
                ProvideFoldableLayout(activity = this@PasskeyAuthActivity) {
                    if (lockState != VaultLockState.UNLOCKED) {
                        UnlockScreen(
                            repository = container.repository,
                            activity = this@PasskeyAuthActivity,
                            autoTriggerBiometric = false,
                            allowLogout = false,
                            onUnlocked = { },
                        )
                    } else if (errorMessage != null) {
                        PasskeyErrorDialog(
                            message = errorMessage!!,
                            onRetry = {
                                errorMessage = null
                                retryNonce++
                            },
                            onCancel = { cancelAndFinish(action) },
                        )
                    } else if (nativeWarning != null) {
                        NativeAppWarningDialog(
                            check = nativeWarning!!,
                            onConfirm = {
                                val check = nativeWarning!!
                                confirmedNativeKey = "${check.rpId}|${check.packageName}"
                                nativeWarning = null
                                retryNonce++
                            },
                            onCancel = { cancelAndFinish(action) },
                        )
                    } else {
                        LaunchedEffect(action, retryNonce) {
                            val pillJob = launch {
                                // Only reveal a subtle pill if saving to Cloudflare D1 takes > 180ms
                                delay(180)
                                showSlowProgressPill = true
                            }
                            val outcome = executeAction(action)
                            pillJob.cancel()
                            showSlowProgressPill = false
                            if (outcome is ActionOutcome.RecoverableError) {
                                errorMessage = outcome.message
                            } else if (outcome is ActionOutcome.NeedsNativeAppConfirmation) {
                                nativeWarning = outcome.check
                            }
                        }

                        if (showSlowProgressPill) {
                            val label = when (action) {
                                ACTION_CREATE_PASSKEY -> "Đang lưu mã khóa vào OpenVault..."
                                ACTION_UNLOCK_FOR_GET -> "Đang tải mã khóa..."
                                else -> "Đang xác thực mã khóa..."
                            }
                            FloatingProgressPill(label)
                        } else {
                            Box(modifier = Modifier.fillMaxSize())
                        }
                    }
                }
            }
        }
    }

    /**
     * Audit H-AN-1: for native-app callers (`android:apk-key-hash:` origin), verify the RP's
     * Digital Asset Links association. Returns null when no warning is needed (web origin,
     * verified association, or already confirmed by the user in this session); otherwise
     * returns the check to show in the warning dialog. Web origins are covered by
     * `PasskeyCryptoEngine.isValidRpIdForOrigin` instead.
     */
    private suspend fun nativeAppCheckIfNeeded(
        rpId: String,
        callingAppInfo: androidx.credentials.provider.CallingAppInfo?,
        origin: String,
    ): NativeAppCheck? {
        if (!origin.startsWith("android:apk-key-hash:", ignoreCase = true)) return null
        val packageName = callingAppInfo?.packageName.orEmpty()
        if (confirmedNativeKey == "$rpId|$packageName") return null
        val nativeInfo = callingAppInfo?.let {
            PrivilegedBrowserAllowlist.resolveNativeAppInfo(this, it)
        }
        val result = if (nativeInfo == null) {
            DigitalAssetLinksVerifier.VerificationResult.Unavailable(
                "Không xác định được ứng dụng gọi.",
            )
        } else {
            DigitalAssetLinksVerifier.verify(
                rpId = rpId,
                packageName = nativeInfo.packageName,
                certFingerprintHex = nativeInfo.certFingerprintHex,
            )
        }
        return if (result is DigitalAssetLinksVerifier.VerificationResult.Verified) {
            null
        } else {
            NativeAppCheck(rpId = rpId, packageName = packageName.ifBlank { "?" }, result = result)
        }
    }

    private suspend fun executeAction(action: String): ActionOutcome {
        val container = (application as OpenVaultApplication).container
        return when (action) {
            ACTION_UNLOCK_FOR_GET -> {
                val beginReq = PendingIntentHandler.retrieveBeginGetCredentialRequest(intent)
                val resultIntent = Intent()
                if (beginReq == null) {
                    PendingIntentHandler.setGetCredentialException(
                        resultIntent,
                        GetCredentialUnknownException("Yêu cầu không hợp lệ."),
                    )
                } else {
                    val resp = VaultCredentialProviderService.buildUnlockedGetResponse(
                        context = this,
                        repository = container.repository,
                        request = beginReq,
                    )
                    if (resp == null) {
                        PendingIntentHandler.setGetCredentialException(
                            resultIntent,
                            NoCredentialException("Không tìm thấy Passkey khớp trong OpenVault."),
                        )
                    } else {
                        PendingIntentHandler.setBeginGetCredentialResponse(resultIntent, resp)
                    }
                }
                setResult(Activity.RESULT_OK, resultIntent)
                finish()
                ActionOutcome.Completed
            }

            ACTION_GET_PASSWORD -> {
                // Audit H-AN-2: re-validate the requesting origin/RP ID from the
                // ProviderGetCredentialRequest before returning ANY password — exactly like
                // the passkey branches. The listing step in
                // VaultCredentialProviderService only filters which entries are SHOWN; the
                // PendingIntent itself carries only a cipherId, so without this check a
                // request from another origin could pull an arbitrary item's password.
                val providerReq = PendingIntentHandler.retrieveProviderGetCredentialRequest(intent)
                val origin = providerReq?.callingAppInfo?.let {
                    PrivilegedBrowserAllowlist.resolveOrigin(this, it)
                }
                val resultIntent = Intent()
                if (providerReq == null || origin == null) {
                    PendingIntentHandler.setGetCredentialException(
                        resultIntent,
                        GetCredentialUnknownException(
                            "Yêu cầu mật khẩu không hợp lệ hoặc không xác định được nguồn gọi.",
                        ),
                    )
                    setResult(Activity.RESULT_OK, resultIntent)
                    finish()
                    return ActionOutcome.Completed
                }
                val cipherId = intent.getStringExtra(EXTRA_CIPHER_ID).orEmpty()
                val matchesOrigin = if (origin.startsWith("http", ignoreCase = true)) {
                    container.repository.findAutofillMatches(webDomain = origin, packageName = null)
                        .any { it.id == cipherId }
                } else {
                    container.repository.findAutofillMatches(
                        webDomain = null,
                        packageName = providerReq.callingAppInfo.packageName,
                    ).any { it.id == cipherId }
                }
                val item = container.repository.findItemById(cipherId)
                val login = item?.login
                if (!matchesOrigin || login == null || login.username.isBlank() || login.password.isBlank()) {
                    PendingIntentHandler.setGetCredentialException(
                        resultIntent,
                        NoCredentialException(
                            "Tài khoản không khớp với ứng dụng/trang web đang yêu cầu.",
                        ),
                    )
                } else {
                    PendingIntentHandler.setGetCredentialResponse(
                        resultIntent,
                        GetCredentialResponse(PasswordCredential(login.username, login.password)),
                    )
                }
                setResult(Activity.RESULT_OK, resultIntent)
                finish()
                ActionOutcome.Completed
            }

            ACTION_GET_PASSKEY -> {
                val providerReq = PendingIntentHandler.retrieveProviderGetCredentialRequest(intent)
                val pkOption = providerReq?.credentialOptions
                    ?.filterIsInstance<GetPublicKeyCredentialOption>()
                    ?.firstOrNull()
                val origin = providerReq?.callingAppInfo?.let {
                    PrivilegedBrowserAllowlist.resolveOrigin(this, it)
                }
                val parsed = pkOption?.requestJson?.let {
                    PasskeyCryptoEngine.parseGetRequestJson(it, fallbackOrigin = origin)
                }
                val cipherId = intent.getStringExtra(EXTRA_CIPHER_ID).orEmpty()
                val credentialId = intent.getStringExtra(EXTRA_CREDENTIAL_ID).orEmpty()

                if (providerReq == null || pkOption == null || parsed == null || origin == null) {
                    val resultIntent = Intent()
                    PendingIntentHandler.setGetCredentialException(
                        resultIntent,
                        GetCredentialUnknownException("Yêu cầu xác thực Passkey không hợp lệ."),
                    )
                    setResult(Activity.RESULT_OK, resultIntent)
                    finish()
                    return ActionOutcome.Completed
                }

                // Audit H-AN-1: native-app callers need a verified Digital Asset Links
                // association with the RP before we sign anything for that RP.
                nativeAppCheckIfNeeded(parsed.rpId, providerReq.callingAppInfo, origin)?.let { check ->
                    return ActionOutcome.NeedsNativeAppConfirmation(check)
                }

                runCatching {
                    val (_, cred) = container.repository.findPasskeyByIds(cipherId, credentialId)
                        ?: error("Không tìm thấy mã khóa trong kho.")
                    val signed = PasskeyCryptoEngine.signAssertion(
                        credential = cred,
                        challengeB64Url = parsed.challengeB64Url,
                        origin = origin,
                        clientDataHashOverride = pkOption.clientDataHash,
                        packageName = providerReq.callingAppInfo.packageName,
                    )
                    // Audit M-AN-7: persist the incremented signature counter asynchronously so
                    // slow/offline networks never hang or time out WebAuthn sign-in.
                    container.appScope.launch {
                        runCatching {
                            container.repository.updatePasskeyCounter(
                                cipherId = cipherId,
                                credentialId = credentialId,
                                nextCounter = signed.nextCounter,
                            )
                        }
                    }
                    signed.authenticationResponseJson
                }.fold(
                    onSuccess = { authJson ->
                        val resultIntent = Intent()
                        PendingIntentHandler.setGetCredentialResponse(
                            resultIntent,
                            GetCredentialResponse(PublicKeyCredential(authJson)),
                        )
                        setResult(Activity.RESULT_OK, resultIntent)
                        finish()
                        ActionOutcome.Completed
                    },
                    onFailure = { err ->
                        ActionOutcome.RecoverableError(err.message ?: "Không thể ký xác thực Passkey.")
                    },
                )
            }

            ACTION_CREATE_PASSKEY -> {
                val providerReq = PendingIntentHandler.retrieveProviderCreateCredentialRequest(intent)
                val pkReq = providerReq?.callingRequest as? CreatePublicKeyCredentialRequest
                val origin = providerReq?.callingAppInfo?.let {
                    PrivilegedBrowserAllowlist.resolveOrigin(this, it)
                }
                val parsed = pkReq?.requestJson?.let {
                    PasskeyCryptoEngine.parseCreateRequestJson(it, fallbackOrigin = origin)
                }

                if (providerReq == null || pkReq == null || parsed == null || origin == null) {
                    val resultIntent = Intent()
                    PendingIntentHandler.setCreateCredentialException(
                        resultIntent,
                        CreateCredentialUnknownException("Yêu cầu tạo Passkey không hợp lệ hoặc nguồn không được tin cậy."),
                    )
                    setResult(Activity.RESULT_OK, resultIntent)
                    finish()
                    return ActionOutcome.Completed
                }

                // Audit H-AN-1: native-app callers need a verified Digital Asset Links
                // association with the RP before we create a key for that RP.
                nativeAppCheckIfNeeded(parsed.rpId, providerReq.callingAppInfo, origin)?.let { check ->
                    return ActionOutcome.NeedsNativeAppConfirmation(check)
                }

                runCatching {
                    val created = PasskeyCryptoEngine.createPasskey(
                        rpId = parsed.rpId,
                        rpName = parsed.rpName,
                        userHandleB64Url = parsed.userIdB64Url,
                        userName = parsed.userName,
                        userDisplayName = parsed.userDisplayName,
                        challengeB64Url = parsed.challengeB64Url,
                        origin = origin,
                        discoverable = parsed.discoverable,
                        packageName = providerReq.callingAppInfo.packageName,
                    )
                    container.repository.savePasskeyCredential(
                        rpId = parsed.rpId,
                        rpName = parsed.rpName,
                        origin = origin,
                        packageName = providerReq.callingAppInfo.packageName,
                        userName = parsed.userName,
                        credential = created.credential,
                    )
                    created.registrationResponseJson
                }.fold(
                    onSuccess = { regJson ->
                        val resultIntent = Intent()
                        PendingIntentHandler.setCreateCredentialResponse(
                            resultIntent,
                            CreatePublicKeyCredentialResponse(regJson),
                        )
                        setResult(Activity.RESULT_OK, resultIntent)
                        finish()
                        ActionOutcome.Completed
                    },
                    onFailure = { err ->
                        ActionOutcome.RecoverableError(err.message ?: "Không thể lưu mã khóa lên OpenVault.")
                    },
                )
            }

            else -> {
                cancelAndFinish(action)
                ActionOutcome.Completed
            }
        }
    }

    private fun cancelAndFinish(action: String) {
        val resultIntent = Intent()
        when (action) {
            ACTION_CREATE_PASSKEY -> PendingIntentHandler.setCreateCredentialException(
                resultIntent,
                CreateCredentialCancellationException("Người dùng đã hủy tạo mã khóa."),
            )
            else -> PendingIntentHandler.setGetCredentialException(
                resultIntent,
                GetCredentialCancellationException("Người dùng đã hủy đăng nhập."),
            )
        }
        setResult(Activity.RESULT_OK, resultIntent)
        finish()
    }
}

@Composable
private fun FloatingProgressPill(label: String) {
    val c = LocalOpenVaultColors.current
    Box(
        modifier = Modifier
            .fillMaxSize()
            .padding(bottom = 36.dp),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Surface(
            color = c.surface,
            shape = RoundedCornerShape(999.dp),
            shadowElevation = 10.dp,
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 18.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                CircularProgressIndicator(
                    color = PasskeyPurple,
                    strokeWidth = 2.4.dp,
                    modifier = Modifier.size(18.dp),
                )
                Text(
                    text = label,
                    color = c.textPrimary,
                    fontSize = 13.5.sp,
                    fontWeight = FontWeight.SemiBold,
                )
            }
        }
    }
}

@Composable
private fun PasskeyErrorDialog(
    message: String,
    onRetry: () -> Unit,
    onCancel: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.45f))
            .padding(24.dp),
        contentAlignment = Alignment.Center,
    ) {
        OnePassCard(modifier = Modifier.fillMaxWidth(), padding = PaddingValues(18.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    text = "Không thể hoàn tất Passkey",
                    color = c.textPrimary,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                )
                Text(
                    text = message,
                    color = c.textSecondary,
                    fontSize = 13.5.sp,
                    lineHeight = 19.sp,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                ) {
                    OutlinedButton(onClick = onCancel, shape = RoundedCornerShape(10.dp)) {
                        Text("Hủy", color = c.textSecondary)
                    }
                    Spacer(Modifier.size(8.dp))
                    Button(
                        onClick = onRetry,
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = PasskeyPurple,
                            contentColor = Color.White,
                        ),
                    ) {
                        Text("Thử lại", fontWeight = FontWeight.SemiBold)
                    }
                }
            }
        }
    }
}

/**
 * Audit H-AN-1 warning: a native app is asking for a passkey for [PasskeyAuthActivity.NativeAppCheck.rpId],
 * but the RP's Digital Asset Links do NOT confirm that the app belongs to that RP
 * (or the association could not be checked at all, e.g. offline). The user sees the RP
 * ID and the calling package name and must explicitly confirm before anything is
 * created or signed. This is the app's own defence-in-depth layer — it has NOT been
 * proven with a dynamic PoC whether Android's Credential Manager would already have
 * blocked such a request at the system layer.
 */
@Composable
private fun NativeAppWarningDialog(
    check: PasskeyAuthActivity.NativeAppCheck,
    onConfirm: () -> Unit,
    onCancel: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val reason = when (val r = check.result) {
        is DigitalAssetLinksVerifier.VerificationResult.NotVerified ->
            "Ứng dụng này KHÔNG được liệt kê trong Digital Asset Links của ${check.rpId} (${r.reason}). " +
                "Đây có thể là ứng dụng giả mạo đang xin mã khóa của trang web khác."
        is DigitalAssetLinksVerifier.VerificationResult.Unavailable ->
            "Không xác minh được liên kết Digital Asset Links của ${check.rpId} (${r.reason}). " +
                "Ứng dụng có thể hợp lệ nhưng chưa được RP xác nhận — hãy chỉ tiếp tục nếu bạn nhận ra ứng dụng này."
        is DigitalAssetLinksVerifier.VerificationResult.Verified -> ""
    }
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.45f))
            .padding(24.dp),
        contentAlignment = Alignment.Center,
    ) {
        OnePassCard(modifier = Modifier.fillMaxWidth(), padding = PaddingValues(18.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    text = "Ứng dụng chưa được xác minh",
                    color = c.textPrimary,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                )
                Text(
                    text = "Ứng dụng ${check.packageName} đang yêu cầu mã khóa (passkey) cho:",
                    color = c.textSecondary,
                    fontSize = 13.5.sp,
                    lineHeight = 19.sp,
                )
                Text(
                    text = check.rpId,
                    color = c.textPrimary,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                )
                Text(
                    text = reason,
                    color = c.textSecondary,
                    fontSize = 13.5.sp,
                    lineHeight = 19.sp,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                ) {
                    OutlinedButton(onClick = onCancel, shape = RoundedCornerShape(10.dp)) {
                        Text("Hủy", color = c.textSecondary)
                    }
                    Spacer(Modifier.size(8.dp))
                    Button(
                        onClick = onConfirm,
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = PasskeyPurple,
                            contentColor = Color.White,
                        ),
                    ) {
                        Text("Vẫn tiếp tục", fontWeight = FontWeight.SemiBold)
                    }
                }
            }
        }
    }
}
