package io.openvault.app.service.autofill

import android.app.PendingIntent
import android.os.Build
import android.os.CancellationSignal
import android.service.autofill.AutofillService
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.SaveCallback
import android.service.autofill.SaveInfo
import android.service.autofill.SaveRequest
import android.widget.inline.InlinePresentationSpec
import io.openvault.app.OpenVaultApplication
import io.openvault.app.core.crypto.CipherType
import io.openvault.app.core.crypto.TotpEngine
import io.openvault.app.core.crypto.VaultItem
import io.openvault.app.core.crypto.VaultLogin
import io.openvault.app.core.crypto.VaultUri
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.util.concurrent.atomic.AtomicInteger

/**
 * Android System AutofillService with:
 * - Android 11+ Inline Keyboard Suggestions (Gboard / Samsung Keyboard)
 * - Automatic Biometric / PIN unlock flow via AutofillAuthActivity when locked
 * - Smart Web Domain + Android Package matching + OTP auto-fill
 * - Automatic credential capture via onSaveRequest()
 */
class VaultAutofillService : AutofillService() {

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val requestCodeCounter = AtomicInteger(1000)

    private fun nextRequestCode(): Int = requestCodeCounter.incrementAndGet()

    override fun onDestroy() {
        super.onDestroy()
        serviceScope.cancel()
    }

    @Suppress("DEPRECATION")
    override fun onFillRequest(
        request: FillRequest,
        cancellationSignal: CancellationSignal,
        callback: FillCallback,
    ) {
        val isManual = (request.flags and FillRequest.FLAG_MANUAL_REQUEST) != 0
        val parsed = try {
            val structure = request.fillContexts.lastOrNull()?.structure
            AutofillStructureParser.parse(structure, isManualRequest = isManual)
        } catch (_: Throwable) {
            runCatching { callback.onSuccess(null) }
            return
        }
        if (!parsed.hasAnyTarget) {
            callback.onSuccess(null)
            return
        }

        val app = application as? OpenVaultApplication
        val container = app?.container
        if (container == null || !container.preferences.account.value.isLoggedIn) {
            callback.onSuccess(null)
            return
        }

        val inlineReq = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            request.inlineSuggestionsRequest
        } else {
            null
        }
        val inlineSpecs: List<InlinePresentationSpec> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            inlineReq?.inlinePresentationSpecs.orEmpty()
        } else {
            emptyList()
        }
        val maxInline = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            inlineReq?.maxSuggestionCount ?: 0
        } else {
            0
        }

        fun inlineSpecAt(index: Int): InlinePresentationSpec? =
            if (inlineSpecs.isNotEmpty() && index < maxInline) {
                inlineSpecs[index.coerceAtMost(inlineSpecs.lastIndex)]
            } else {
                null
            }

        serviceScope.launch {
            try {
                if (cancellationSignal.isCanceled) return@launch

                val responseBuilder = FillResponse.Builder()
                val saveIds = (parsed.usernameIds + parsed.passwordIds).distinct().toTypedArray()
                if (saveIds.isNotEmpty() && parsed.passwordIds.isNotEmpty()) {
                    val saveType = SaveInfo.SAVE_DATA_TYPE_USERNAME or SaveInfo.SAVE_DATA_TYPE_PASSWORD
                    responseBuilder.setSaveInfo(SaveInfo.Builder(saveType, saveIds).build())
                }

                if (!container.sessionManager.enforceAutoLockIfExpired()) {
                    val authIntent = AutofillAuthActivity.createIntent(
                        context = this@VaultAutofillService,
                        webDomain = parsed.webDomain,
                        packageName = parsed.packageName,
                        usernameIds = parsed.usernameIds,
                        passwordIds = parsed.passwordIds,
                        otpIds = parsed.otpIds,
                    )
                    // FLAG_MUTABLE is kept deliberately: the Autofill framework fires this
                    // authentication IntentSender with fill-in extras for the request, and
                    // the target activity is exported=false and carries no secret in extras.
                    val sender = PendingIntent.getActivity(
                        this@VaultAutofillService,
                        nextRequestCode(),
                        authIntent,
                        PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                    ).intentSender

                    AutofillDatasetBuilder.buildAuthDataset(
                        context = this@VaultAutofillService,
                        title = "Mở khóa OpenVault",
                        subtitle = "Chạm để mở bằng vân tay / PIN",
                        inlineTitle = "Mở khóa OpenVault",
                        inlineSubtitle = "Vân tay / PIN",
                        targetIds = parsed.allTargetIds,
                        intentSender = sender,
                        inlineSpec = inlineSpecAt(0),
                        requestCode = nextRequestCode(),
                    )?.let { responseBuilder.addDataset(it) }

                    callback.onSuccess(responseBuilder.build())
                    return@launch
                }

                val matches = container.repository.findAutofillMatches(
                    webDomain = parsed.webDomain,
                    packageName = parsed.packageName,
                )

                // Reserve one inline slot for the manual "OpenVault…" picker when possible
                val inlineMatchBudget = if (maxInline >= 2) (maxInline - 1).coerceAtLeast(1) else maxInline
                var specIndex = 0
                for (item in matches.take(5)) {
                    val spec = if (specIndex < inlineMatchBudget) inlineSpecAt(specIndex) else null
                    val dataset = AutofillDatasetBuilder.buildCredentialDataset(
                        context = this@VaultAutofillService,
                        item = item,
                        usernameIds = parsed.usernameIds,
                        passwordIds = parsed.passwordIds,
                        otpIds = parsed.otpIds,
                        inlineSpec = spec,
                        requestCode = nextRequestCode(),
                    )
                    if (dataset != null) {
                        responseBuilder.addDataset(dataset)
                        if (spec != null) specIndex++
                    }
                }

                // Always add a "Choose from OpenVault" manual picker dataset
                val pickerIntent = AutofillAuthActivity.createIntent(
                    context = this@VaultAutofillService,
                    webDomain = parsed.webDomain,
                    packageName = parsed.packageName,
                    usernameIds = parsed.usernameIds,
                    passwordIds = parsed.passwordIds,
                    otpIds = parsed.otpIds,
                )
                val pickerSender = PendingIntent.getActivity(
                    this@VaultAutofillService,
                    nextRequestCode(),
                    pickerIntent,
                    PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ).intentSender

                val pickerSpec = if (specIndex < maxInline) {
                    inlineSpecAt(specIndex)
                } else if (matches.isEmpty()) {
                    inlineSpecAt(0)
                } else {
                    null
                }
                AutofillDatasetBuilder.buildAuthDataset(
                    context = this@VaultAutofillService,
                    title = "Chọn từ OpenVault…",
                    subtitle = if (matches.isEmpty()) "Tìm trong toàn bộ kho" else "Xem thêm tài khoản khác",
                    inlineTitle = "OpenVault…",
                    inlineSubtitle = "Tìm kiếm",
                    targetIds = parsed.allTargetIds,
                    intentSender = pickerSender,
                    inlineSpec = pickerSpec,
                    requestCode = nextRequestCode(),
                )?.let { responseBuilder.addDataset(it) }

                // Copy TOTP automatically ONLY for an exact single match (audit M-AN-8):
                // a base-domain (75) or heuristic match must never silently put a 2FA code
                // in the clipboard for a subdomain / lookalike app the user did not verify.
                val topMatch = matches.firstOrNull()
                val topScore = topMatch?.let {
                    container.repository.bestAutofillScore(it, parsed.webDomain, parsed.packageName)
                } ?: 0
                topMatch?.login?.totp?.takeIf { it.isNotBlank() }?.let { totp ->
                    if (parsed.otpIds.isEmpty() && matches.size == 1 && topScore >= 100) {
                        TotpEngine.generateFromInput(totp)?.code?.let { code ->
                            container.clipboard.copy("Mã 2FA OpenVault", code, isSensitive = true)
                        }
                    }
                }

                callback.onSuccess(responseBuilder.build())
            } catch (_: Throwable) {
                if (!cancellationSignal.isCanceled) {
                    runCatching { callback.onSuccess(null) }
                }
            }
        }
    }

    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) {
        val structure = runCatching { request.fillContexts.lastOrNull()?.structure }.getOrNull()
        val app = application as? OpenVaultApplication
        val container = app?.container

        if (structure == null || container == null || !container.sessionManager.enforceAutoLockIfExpired()) {
            callback.onFailure("Vui lòng mở khóa OpenVault để lưu tài khoản mới.")
            return
        }

        val parsed = try {
            AutofillStructureParser.parse(structure)
        } catch (_: Throwable) {
            runCatching { callback.onSuccess() }
            return
        }
        val username = parsed.capturedUsername.orEmpty()
        val password = parsed.capturedPassword.orEmpty()
        if (password.isBlank()) {
            callback.onSuccess()
            return
        }

        val uriString = when {
            !parsed.webDomain.isNullOrBlank() -> "https://${parsed.webDomain}"
            !parsed.packageName.isNullOrBlank() -> "androidapp://${parsed.packageName}"
            else -> ""
        }
        val title = parsed.webDomain
            ?.removePrefix("www.")
            ?.substringBefore('.')
            ?.replaceFirstChar { it.uppercase() }
            ?: parsed.packageName?.substringAfterLast('.')?.replaceFirstChar { it.uppercase() }
            ?: "Tài khoản mới"

        serviceScope.launch {
            runCatching {
                container.repository.saveItem(
                    VaultItem(
                        type = CipherType.LOGIN,
                        name = title,
                        login = VaultLogin(
                            uris = if (uriString.isNotBlank()) listOf(VaultUri(uriString)) else emptyList(),
                            username = username,
                            password = password,
                        ),
                    ),
                )
            }
                .onSuccess { callback.onSuccess() }
                .onFailure { callback.onFailure(it.message ?: "Không thể lưu vào OpenVault.") }
        }
    }
}
