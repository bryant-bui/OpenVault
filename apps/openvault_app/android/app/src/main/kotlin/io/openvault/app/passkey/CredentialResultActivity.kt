package io.openvault.app.passkey

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.annotation.RequiresApi
import androidx.credentials.CreatePasswordRequest
import androidx.credentials.CreatePasswordResponse
import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.GetCredentialResponse
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PasswordCredential
import androidx.credentials.PublicKeyCredential
import androidx.credentials.exceptions.GetCredentialUnknownException
import androidx.credentials.exceptions.publickeycredential.CreatePublicKeyCredentialDomException
import androidx.credentials.exceptions.publickeycredential.GetPublicKeyCredentialDomException
import androidx.credentials.exceptions.domerrors.InvalidStateError
import androidx.credentials.exceptions.domerrors.NotSupportedError
import androidx.credentials.exceptions.domerrors.SecurityError
import androidx.credentials.provider.PendingIntentHandler
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import io.openvault.app.ExternalAuthActivity
import io.openvault.app.MainActivity
import io.openvault.app.R
import io.openvault.app.autofill.AutofillSnapshot
import io.openvault.app.autofill.OpenVaultAutofillService
import io.openvault.app.autofill.SnapshotPasskey
import io.openvault.app.security.BiometricCryptoGate
import org.json.JSONObject
import java.security.interfaces.ECPublicKey

/**
 * Selection phase for Credential Manager entries.
 *
 * Password get returns immediately from the RAM snapshot. Passkey
 * create/get go straight to the Android biometric/device-credential
 * prompt (the Credential Manager dialog already confirmed intent —
 * no OpenVault confirmation sheet), password create saves directly,
 * and everything persists through Dart (vault repository: E2EE +
 * server sync) BEFORE returning a credential, so a success response
 * never points at a credential that was not saved. When the vault
 * is locked, the system-auth gate (fingerprint prompt immediately,
 * no intermediate page) runs first and the action then continues
 * automatically without a second prompt. The sheet only surfaces
 * on a real error, with retry.
 *
 * exported=false: only our own entry PendingIntent, sent by the
 * system, can start this activity.
 */
@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class CredentialResultActivity : Activity() {

    private var mode: String = MODE_PASSWORD_GET
    private var entryId: String = ""
    private var busy = false
    private var statusView: TextView? = null
    private var confirmButton: Button? = null
    private var unlockButton: Button? = null
    private var pendingAction: (() -> Unit)? = null
    private var sheetTitle: String = ""
    private var sheetSubtitle: String = ""
    private var sheetDetail: String = ""
    private var sheetConfirmLabel: String = ""
    private var awaitingUnlock = false
    private var pausedSinceUnlockLaunch = false
    private var justUnlocked = false
    private var reuseToken: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // No content view in the direct flow: keep the window fully
        // transparent so the biometric prompt floats over Chrome
        // instead of a full black screen (device video 2026-12-20).
        window.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
        window.decorView.setBackgroundColor(Color.TRANSPARENT)
        mode = intent?.getStringExtra(EXTRA_MODE) ?: MODE_PASSWORD_GET
        entryId = intent?.getStringExtra(EXTRA_ENTRY_ID).orEmpty()
        reuseToken = intent?.getStringExtra(EXTRA_REUSE_TOKEN)
        Log.i(TAG, "selection mode=$mode")
        when (mode) {
            MODE_PASSWORD_GET -> finishPasswordGet()
            MODE_PASSKEY_CREATE -> preparePasskeyCreate()
            MODE_PASSKEY_GET -> preparePasskeyGet()
            MODE_PASSWORD_CREATE -> preparePasswordCreate()
            else -> cancel()
        }
    }

    override fun onPause() {
        super.onPause()
        if (awaitingUnlock) pausedSinceUnlockLaunch = true
    }

    override fun onResume() {
        super.onResume()
        if (awaitingUnlock && pausedSinceUnlockLaunch) {
            // Back from the system-auth gate: continue automatically
            // when unlocked; otherwise surface the error sheet with
            // a retry instead of looping into unlock again.
            awaitingUnlock = false
            pausedSinceUnlockLaunch = false
            if (vaultUnlocked()) {
                justUnlocked = true
                pendingAction?.invoke()
                return
            }
            showSheet(sheetTitle, sheetSubtitle, sheetDetail, sheetConfirmLabel) {
                pendingAction?.invoke()
            }
            setBusy(null, "Kho vẫn đang khoá. Mở khoá để tiếp tục.")
            return
        }
        if (pendingAction != null) refreshLockState()
    }

    /** Locked: run the system-auth gate first, then [action]. */
    private fun launchUnlockThen(action: () -> Unit) {
        pendingAction = action
        awaitingUnlock = true
        pausedSinceUnlockLaunch = false
        startActivity(
            Intent(this, ExternalAuthActivity::class.java).apply {
                this.action = "io.openvault.app.action.CREDENTIAL_UNLOCK"
                putExtra(
                    MainActivity.EXTRA_OV_ROUTE,
                    "/autofill/auth?origin=credential&external=1",
                )
                // No FLAG_ACTIVITY_NEW_TASK: keep the unlock gate in
                // this activity's task so onResume reliably continues
                // the pending passkey action after fingerprint unlock.
            },
        )
    }

    // -- password get (instant, no UI) --------------------------------

    private fun finishPasswordGet() {
        runCatching {
            val entry = AutofillSnapshot
                .parse(OpenVaultAutofillService.ramAutofillSnapshotJson)
                .firstOrNull { it.id == entryId }
            if (entry != null && entry.password.isNotEmpty()) {
                val result = Intent()
                PendingIntentHandler.setGetCredentialResponse(
                    result,
                    GetCredentialResponse(
                        PasswordCredential(entry.username, entry.password),
                    ),
                )
                setResult(RESULT_OK, result)
            } else {
                setResult(RESULT_CANCELED)
            }
        }.onFailure { setResult(RESULT_CANCELED) }
        finish()
    }

    // -- passkey create ------------------------------------------------

    private fun preparePasskeyCreate() {
        val providerRequest = runCatching {
            PendingIntentHandler.retrieveProviderCreateCredentialRequest(intent)
        }.getOrNull()
        val calling = providerRequest?.callingRequest
            as? CreatePublicKeyCredentialRequest
        val callingApp = providerRequest?.callingAppInfo
        if (calling == null || callingApp == null) return cancel()
        val options = runCatching { JSONObject(calling.requestJson) }
            .getOrNull() ?: return createDomError(NotSupportedError(), "Bad options")
        val rp = options.optJSONObject("rp")
        val rpId = rp?.optString("id")?.lowercase().orEmpty()
        val rpName = rp?.optString("name").orEmpty()
        val user = options.optJSONObject("user")
        val userName = user?.optString("name").orEmpty()
        val userDisplayName = user?.optString("displayName").orEmpty()
        val userHandle = user?.optString("id").orEmpty()
        val challenge = options.optString("challenge")
        val webOrigin = PasskeyOriginResolver.resolveWebOrigin(this, callingApp)
        // Web: proceed immediately, exactly as before. Native app:
        // Digital Asset Links must prove the RP authorizes this
        // exact package + signing certificate for rpId before any
        // unlock prompt, fingerprint, or key creation. Fail closed
        // with SecurityError otherwise; no user override.
        fun proceed(origin: String, androidPackageName: String?) {
        if (androidPackageName == null) {
            val host = AutofillSnapshot.normalizeHost(origin)
            if (rpId.isEmpty() || challenge.isEmpty() ||
                !OpenVaultCredentialProviderService.hostMatchesRpId(host, rpId)
            ) {
                return createDomError(
                    SecurityError(), "Origin does not match rpId",
                )
            }
        } else if (challenge.isEmpty()) {
            return createDomError(SecurityError(), "Missing challenge")
        }
        val algs = options.optJSONArray("pubKeyCredParams")
        var es256 = false
        if (algs != null) {
            for (i in 0 until algs.length()) {
                if (algs.optJSONObject(i)?.optInt("alg", 0) == -7) es256 = true
            }
        }
        if (!es256) {
            return createDomError(NotSupportedError(), "ES256 not requested")
        }
        val excluded = mutableSetOf<String>()
        options.optJSONArray("excludeCredentials")?.let { arr ->
            for (i in 0 until arr.length()) {
                arr.optJSONObject(i)?.optString("id")
                    ?.takeIf { it.isNotEmpty() }
                    ?.let {
                        excluded.add(PasskeyCrypto.normalizeCredentialId(it))
                    }
            }
        }
        val resident = options.optJSONObject("authenticatorSelection")
            ?.optString("residentKey").orEmpty()
        val discoverable = resident != "discouraged"

        runOrShowSheet(
            title = "Tạo passkey",
            subtitle = rpName.ifEmpty { rpId },
            detail = listOf(rpId, userName).filter { it.isNotEmpty() }
                .joinToString(" · "),
            confirmLabel = "Tạo trong OpenVault",
            action = action@{
            // Re-check exclusion at confirm time (snapshot may have
            // been empty/locked when the sheet first appeared).
            val existing = snapshotPasskeys().firstOrNull {
                AutofillSnapshot.rpIdsEqual(it.rpId, rpId) &&
                    PasskeyCrypto.normalizeCredentialId(it.credentialId) in excluded
            }
            if (existing != null) {
                createDomError(InvalidStateError(), "Credential already exists")
                return@action
            }
            authenticate("Tạo passkey cho $rpId") {
                setBusy("Đang lưu vào khoâ€¦")
                val credentialId = PasskeyCrypto.newCredentialId()
                val keyPair = PasskeyCrypto.generateKeyPair()
                val credIdB64 = PasskeyCrypto.b64Url(credentialId)
                val keyValue = PasskeyCrypto.privateKeyValue(keyPair)
                persistViaDart(
                    "persistPasskey",
                    mapOf(
                        "rpId" to rpId,
                        "rpName" to rpName,
                        "userName" to userName,
                        "userDisplayName" to userDisplayName,
                        "userHandle" to userHandle,
                        "credentialId" to credIdB64,
                        "keyValue" to keyValue,
                        "discoverable" to discoverable,
                    ),
                ) { error ->
                    if (error != null) {
                        // Real persist error, not a misleading
                        // "unlock and retry" for every failure.
                        setBusy(null, error)
                        return@persistViaDart
                    }
                    val clientData = PasskeyCrypto.clientDataJson(
                        "webauthn.create", challenge, origin,
                        androidPackageName,
                    )
                    val authData = PasskeyCrypto.authenticatorData(
                        rpId, 0, credentialId, keyPair.public as ECPublicKey,
                    )
                    val responseJson = JSONObject()
                        .put("id", credIdB64)
                        .put("rawId", credIdB64)
                        .put("type", "public-key")
                        .put("authenticatorAttachment", "platform")
                        .put(
                            "response",
                            JSONObject()
                                .put("clientDataJSON", PasskeyCrypto.b64Url(clientData))
                                .put(
                                    "attestationObject",
                                    PasskeyCrypto.b64Url(
                                        PasskeyCrypto.attestationObject(authData),
                                    ),
                                )
                                .put("transports", org.json.JSONArray(listOf("internal", "hybrid")))
                                .put("publicKeyAlgorithm", -7)
                                .put(
                                    "publicKey",
                                    PasskeyCrypto.b64Url(keyPair.public.encoded),
                                )
                                .put("authenticatorData", PasskeyCrypto.b64Url(authData)),
                        )
                        .put("clientExtensionResults", JSONObject())
                        .toString()
                    val result = Intent()
                    PendingIntentHandler.setCreateCredentialResponse(
                        result,
                        CreatePublicKeyCredentialResponse(responseJson),
                    )
                    Log.i(TAG, "passkey created rpId=$rpId")
                    setResult(RESULT_OK, result)
                    finish()
                }
            }
        })
        }
        if (webOrigin != null) {
            proceed(webOrigin, null)
        } else {
            verifyNativeCaller(
                rpId, callingApp,
                onVerified = { caller ->
                    proceed(caller.origin, caller.packageName)
                },
                onRejected = {
                    createDomError(
                        SecurityError(),
                        "App is not associated with $rpId",
                    )
                },
            )
        }
    }

    // -- passkey get ---------------------------------------------------

    private fun preparePasskeyGet() {
        val providerRequest = runCatching {
            PendingIntentHandler.retrieveProviderGetCredentialRequest(intent)
        }.getOrNull()
        val option = providerRequest?.credentialOptions
            ?.filterIsInstance<GetPublicKeyCredentialOption>()
            ?.firstOrNull()
        val callingApp = providerRequest?.callingAppInfo
        if (option == null || callingApp == null) {
            // Never silent-cancel: RESULT_CANCELED makes the
            // selector reappear as if the tap did nothing (the
            // sign-in loop). Fail visibly instead.
            Log.w(
                TAG,
                "passkey get missing provider request " +
                    "option=${option != null} app=${callingApp != null}",
            )
            return getUnknownError("Missing credential request")
        }
        val options = runCatching { JSONObject(option.requestJson) }
            .getOrNull() ?: return getDomError(NotSupportedError(), "Bad options")
        val rpId = options.optString("rpId").lowercase()
        val challenge = options.optString("challenge")
        val webOrigin = PasskeyOriginResolver.resolveWebOrigin(this, callingApp)
        // Same split as create: web proceeds immediately; native
        // apps must pass Digital Asset Links verification for this
        // rpId before unlock/fingerprint/signing. Fail closed.
        fun proceed(origin: String, androidPackageName: String?) {
        if (androidPackageName == null) {
            val host = AutofillSnapshot.normalizeHost(origin)
            if (rpId.isEmpty() || challenge.isEmpty() ||
                !OpenVaultCredentialProviderService.hostMatchesRpId(host, rpId)
            ) {
                return getDomError(
                    SecurityError(), "Origin does not match rpId",
                )
            }
        } else if (challenge.isEmpty()) {
            return getDomError(SecurityError(), "Missing challenge")
        }
        val allowIds = mutableSetOf<String>()
        options.optJSONArray("allowCredentials")?.let { arr ->
            for (i in 0 until arr.length()) {
                arr.optJSONObject(i)?.optString("id")
                    ?.takeIf { it.isNotEmpty() }
                    ?.let {
                        allowIds.add(PasskeyCrypto.normalizeCredentialId(it))
                    }
            }
        }
        if (allowIds.isNotEmpty() &&
            PasskeyCrypto.normalizeCredentialId(entryId) !in allowIds
        ) {
            return getDomError(SecurityError(), "Credential not allowed")
        }

        // Look the passkey up inside the action, not here: when the
        // vault is locked the RAM snapshot is empty, so a lookup
        // before runOrShowSheet cancelled silently instead of
        // unlocking first and then signing. Same if the snapshot
        // was cleared between unlock and tapping the entry.
        runOrShowSheet(
            title = "Dùng passkey",
            subtitle = rpId,
            detail = rpId,
            confirmLabel = "Đăng nhập bằng OpenVault",
        ) action@{
            val passkey = snapshotPasskeys().firstOrNull {
                PasskeyCrypto.normalizeCredentialId(it.credentialId) ==
                    PasskeyCrypto.normalizeCredentialId(entryId) &&
                    AutofillSnapshot.rpIdsEqual(it.rpId, rpId)
            }
            if (passkey == null) {
                Log.w(
                    TAG,
                    "passkey get entry not in snapshot " +
                        "unlocked=${vaultUnlocked()} " +
                        "passkeys=${snapshotPasskeys().size}",
                )
                getUnknownError("Passkey not found in OpenVault")
                return@action
            }
            authenticate("Dùng passkey cho $rpId") {
                setBusy("Đang đăng nhậpâ€¦")
                val nextCounter = passkey.counter + 1
                // Persist the new counter first; if that fails sign
                // with 0 instead of a value that could repeat.
                persistViaDart(
                    "persistPasskeyCounter",
                    mapOf(
                        "credentialId" to passkey.credentialId,
                        "counter" to nextCounter,
                    ),
                ) { error ->
                    if (error != null) {
                        Log.w(TAG, "counter persist failed: $error")
                    }
                    val signCount = if (error == null) nextCounter else 0
                    val clientData = PasskeyCrypto.clientDataJson(
                        "webauthn.get", challenge, origin,
                        androidPackageName,
                    )
                    val clientDataHash = PasskeyOriginResolver
                        .selectClientDataDigestInput(
                            option.clientDataHash,
                            clientData,
                        )
                    val authData = PasskeyCrypto.authenticatorData(rpId, signCount)
                    val signature = PasskeyCrypto.signAssertion(
                        PasskeyCrypto.loadPrivateKey(passkey.keyValue),
                        authData,
                        clientDataHash,
                    )
                    val response = JSONObject()
                        .put("clientDataJSON", PasskeyCrypto.b64Url(clientData))
                        .put("authenticatorData", PasskeyCrypto.b64Url(authData))
                        .put("signature", PasskeyCrypto.b64Url(signature))
                    if (passkey.userHandle.isNotEmpty()) {
                        response.put("userHandle", passkey.userHandle)
                    }
                    val responseCredId =
                        PasskeyCrypto.normalizeCredentialId(passkey.credentialId)
                    val responseJson = JSONObject()
                        .put("id", responseCredId)
                        .put("rawId", responseCredId)
                        .put("type", "public-key")
                        .put("authenticatorAttachment", "platform")
                        .put("response", response)
                        .put("clientExtensionResults", JSONObject())
                        .toString()
                    val result = Intent()
                    PendingIntentHandler.setGetCredentialResponse(
                        result,
                        GetCredentialResponse(PublicKeyCredential(responseJson)),
                    )
                    Log.i(TAG, "passkey assertion rpId=$rpId counter=$signCount")
                    setResult(RESULT_OK, result)
                    finish()
                }
            }
        }
        }
        if (webOrigin != null) {
            proceed(webOrigin, null)
        } else {
            verifyNativeCaller(
                rpId, callingApp,
                onVerified = { caller ->
                    proceed(caller.origin, caller.packageName)
                },
                onRejected = {
                    getDomError(
                        SecurityError(),
                        "App is not associated with $rpId",
                    )
                },
            )
        }
    }

    /**
     * Native-app association check. Runs before runOrShowSheet, so
     * an unverified app never triggers an unlock or fingerprint
     * prompt. The window stays transparent while the (usually
     * cache-hit) check completes: no black/white intermediate
     * screen. Exactly one fingerprint follows in the verified
     * flow: the unlock scan when locked (reused for signing), or
     * one fresh signing scan when already unlocked.
     */
    private fun verifyNativeCaller(
        rpId: String,
        callingApp: androidx.credentials.provider.CallingAppInfo,
        onVerified: (PasskeyOriginResolver.NativeCaller) -> Unit,
        onRejected: () -> Unit,
    ) {
        val caller = PasskeyOriginResolver.resolveNativeCaller(callingApp)
        if (caller == null ||
            !DigitalAssetLinksVerifier.isValidRpId(rpId)
        ) {
            Log.w(TAG, "native caller not identifiable rpId=$rpId")
            onRejected()
            return
        }
        DigitalAssetLinksVerifier.verifyAsync(
            rpId, caller.packageName, caller.fingerprints,
        ) { result ->
            if (isFinishing || isDestroyed) return@verifyAsync
            if (result is DigitalAssetLinksVerifier.Result.Verified) {
                Log.i(
                    TAG,
                    "native DAL verified rpId=$rpId " +
                        "package=${caller.packageName}",
                )
                onVerified(caller)
            } else {
                Log.w(
                    TAG,
                    "native DAL rejected rpId=$rpId " +
                        "package=${caller.packageName}",
                )
                onRejected()
            }
        }
    }

    // -- password create ------------------------------------------------

    private fun preparePasswordCreate() {
        val providerRequest = runCatching {
            PendingIntentHandler.retrieveProviderCreateCredentialRequest(intent)
        }.getOrNull()
        val calling = providerRequest?.callingRequest as? CreatePasswordRequest
        val callingApp = providerRequest?.callingAppInfo
        if (calling == null || callingApp == null) return cancel()
        val origin = PasskeyOriginResolver.resolveWebOrigin(this, callingApp)
        val domain = origin?.let { AutofillSnapshot.normalizeHost(it) } ?: ""
        val packageName = if (domain.isEmpty()) callingApp.packageName else ""
        runOrShowSheet(
            title = "Lưu mật khẩu",
            subtitle = domain.ifEmpty { packageName },
            detail = calling.id,
            confirmLabel = "Lưu vào OpenVault",
        ) {
            setBusy("Đang lưu vào khoâ€¦")
            persistViaDart(
                "persistPasswordCredential",
                mapOf(
                    "domain" to domain,
                    "packageName" to packageName,
                    "username" to calling.id,
                    "password" to calling.password,
                ),
            ) { error ->
                if (error != null) {
                    setBusy(null, error)
                    return@persistViaDart
                }
                val result = Intent()
                PendingIntentHandler.setCreateCredentialResponse(
                    result, CreatePasswordResponse(),
                )
                Log.i(TAG, "password saved domain=$domain")
                setResult(RESULT_OK, result)
                finish()
            }
        }
    }

    // -- helpers ---------------------------------------------------------

    private fun snapshotPasskeys(): List<SnapshotPasskey> =
        AutofillSnapshot.parse(OpenVaultAutofillService.ramAutofillSnapshotJson)
            .flatMap { it.passkeys }

    private fun vaultUnlocked(): Boolean =
        OpenVaultAutofillService.ramVaultUnlocked &&
            FlutterEngineCache.getInstance().get(MainActivity.ENGINE_ID) != null

    /**
     * Dart vault-repository persistence. Callback gets null on
     * success, else the real failure (bounded length) for log/UI —
     * callers must not collapse every failure into "unlock first":
     * a server/schema rejection while unlocked is not a lock issue.
     * Args (secrets) are never logged.
     */
    private fun persistViaDart(
        method: String,
        args: Map<String, Any>,
        callback: (String?) -> Unit,
    ) {
        fun fail(reason: String): String {
            val bounded = reason.take(240)
            Log.w(TAG, "persist $method failed: $bounded")
            return "Không lưu được vào kho: $bounded"
        }
        val engine = FlutterEngineCache.getInstance().get(MainActivity.ENGINE_ID)
        if (engine == null) {
            callback(
                fail("OpenVault chưa sẵn sàng (chưa mở khoá hoặc app chưa chạy)."),
            )
            return
        }
        var done = false
        val handler = Handler(Looper.getMainLooper())
        val timeout = Runnable {
            if (!done) {
                done = true
                callback(fail("hết thời gian chờ lưu (25 giây)."))
            }
        }
        handler.postDelayed(timeout, 25_000)
        MethodChannel(engine.dartExecutor.binaryMessenger, MainActivity.CHANNEL_NAME)
            .invokeMethod(method, args, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (done) return
                    done = true
                    handler.removeCallbacks(timeout)
                    callback(
                        if (result == true) null
                        else fail("Dart trả về kết quả không thành công ($result)."),
                    )
                }
                override fun error(code: String, message: String?, details: Any?) {
                    if (done) return
                    done = true
                    handler.removeCallbacks(timeout)
                    callback(
                        fail(
                            if (message.isNullOrBlank()) code
                            else "$code: $message",
                        ),
                    )
                }
                override fun notImplemented() {
                    if (done) return
                    done = true
                    handler.removeCallbacks(timeout)
                    callback(fail("$method chưa được Dart xử lý."))
                }
            })
    }

    /**
     * Biometric/device-credential when available. Skipped right
     * after a vault unlock in the same flow: that system prompt
     * (or master password) already authenticated the user for this
     * exact operation — asking again is a redundant step.
     */
    private fun authenticate(title: String, onSuccess: () -> Unit) {
        if (justUnlocked) {
            justUnlocked = false
            onSuccess()
            return
        }
        // Unlock happened inside this same Credential Manager flow
        // (AuthenticationAction -> selector -> entry tap): that
        // fresh fingerprint authorizes this signing too. One-time,
        // entry-bound, 90s RAM grant; anything else prompts again.
        if (CredentialUnlockReuse.consume(reuseToken, entryId)) {
            reuseToken = null
            Log.i(TAG, "biometric reuse after in-flow unlock")
            onSuccess()
            return
        }
        reuseToken = null
        val manager = getSystemService(BiometricManager::class.java)
        // Fingerprint only (BIOMETRIC_STRONG excludes 2D face and
        // device PIN), fresh scan for every signing. Fail closed:
        // unavailable fingerprint must never fall through to signing.
        val authenticators = BiometricManager.Authenticators.BIOMETRIC_STRONG
        val can = manager?.canAuthenticate(authenticators)
        if (can != BiometricManager.BIOMETRIC_SUCCESS) {
            Log.w(TAG, "biometric unavailable can=$can")
            if (statusView == null) cancel()
            else setBusy(null, "Vân tay chưa sẵn sàng.")
            return
        }
        // BIOMETRIC_STRONG without DEVICE_CREDENTIAL requires a
        // negative button. Omitting it crashed the process with
        // "Negative text must be set and non-empty" on every
        // already-unlocked sign-in tap (device log 2026-12-20
        // 20:21:57), which killed the vault session and made the
        // provider look unstable. Fail closed on any prompt error
        // instead of crashing.
        val prompt = runCatching {
            BiometricPrompt.Builder(this)
                .setTitle(title)
                .setSubtitle("OpenVault")
                .setAllowedAuthenticators(authenticators)
                .setNegativeButton(
                    "Hủy",
                    mainExecutor,
                ) { _, _ ->
                    Log.w(TAG, "biometric cancelled by user")
                    if (statusView == null) cancel()
                    else setBusy(null, "Đã hủy xác thực.")
                }
                .build()
        }.getOrElse {
            Log.w(TAG, "biometric prompt build failed", it)
            if (statusView == null) cancel()
            else setBusy(null, "Vân tay chưa sẵn sàng.")
            return
        }
        val cipher = BiometricCryptoGate.newCipher()
        if (cipher == null) {
            Log.w(TAG, "biometric crypto gate unavailable")
            if (statusView == null) cancel()
            else setBusy(null, "V\u00e2n tay ch\u01b0a s\u1eb5n s\u00e0ng.")
            return
        }
        runCatching {
            prompt.authenticate(
            BiometricPrompt.CryptoObject(cipher),
            CancellationSignal(),
            mainExecutor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(
                    result: BiometricPrompt.AuthenticationResult,
                ) {
                    if (BiometricCryptoGate.verify(result.cryptoObject?.cipher)) {
                        onSuccess()
                    } else {
                        Log.w(TAG, "biometric crypto gate verification failed")
                        if (statusView == null) cancel()
                        else setBusy(null, "\u0110\u00e3 hu\u1ef7 x\u00e1c th\u1ef1c.")
                    }
                }

                override fun onAuthenticationError(code: Int, message: CharSequence) {
                    Log.w(TAG, "biometric error code=$code")
                    // Direct (no-sheet) flow: cancelling biometric
                    // cancels the whole request instead of leaving
                    // an invisible activity behind.
                    if (statusView == null) cancel()
                    else setBusy(null, "Đã huỷ xác thực.")
                }
            },
            )
        }.onFailure {
            Log.w(TAG, "biometric prompt start failed", it)
            if (statusView == null) cancel()
            else setBusy(null, "Vân tay chưa sẵn sàng.")
        }
    }

    private fun cancel() {
        Log.w(TAG, "selection cancelled mode=$mode")
        setResult(RESULT_CANCELED)
        finish()
    }

    /** Visible failure instead of a silent cancel loop. */
    private fun getUnknownError(message: String) {
        Log.w(TAG, "get failed: $message")
        runCatching {
            val result = Intent()
            PendingIntentHandler.setGetCredentialException(
                result,
                GetCredentialUnknownException(message),
            )
            setResult(RESULT_OK, result)
        }.onFailure { setResult(RESULT_CANCELED) }
        finish()
    }

    private fun createDomError(
        error: androidx.credentials.exceptions.domerrors.DomError,
        message: String,
    ) {
        Log.w(TAG, "create rejected: $message")
        runCatching {
            val result = Intent()
            PendingIntentHandler.setCreateCredentialException(
                result,
                CreatePublicKeyCredentialDomException(error, message),
            )
            setResult(RESULT_OK, result)
        }.onFailure { setResult(RESULT_CANCELED) }
        finish()
    }

    private fun getDomError(
        error: androidx.credentials.exceptions.domerrors.DomError,
        message: String,
    ) {
        Log.w(TAG, "get rejected: $message")
        runCatching {
            val result = Intent()
            PendingIntentHandler.setGetCredentialException(
                result,
                GetPublicKeyCredentialDomException(error, message),
            )
            setResult(RESULT_OK, result)
        }.onFailure { setResult(RESULT_CANCELED) }
        finish()
    }

    // -- Stitch-style confirmation sheet (flat, no borders/shadows) ----

    /**
     * Android already showed its own dialog, so: unlocked -> action
     * immediately (biometric inside where required); locked ->
     * system-auth gate, then the action continues automatically.
     * The OpenVault sheet only appears on a real error.
     */
    private fun runOrShowSheet(
        title: String,
        subtitle: String,
        detail: String,
        confirmLabel: String,
        action: () -> Unit,
    ) {
        pendingAction = action
        sheetTitle = title
        sheetSubtitle = subtitle
        sheetDetail = detail
        sheetConfirmLabel = confirmLabel
        if (vaultUnlocked()) {
            action()
        } else {
            launchUnlockThen(action)
        }
    }

    private fun showSheet(
        title: String,
        subtitle: String,
        detail: String,
        confirmLabel: String,
        action: () -> Unit,
    ) {
        pendingAction = action
        val density = resources.displayMetrics.density
        fun dp(value: Int) = (value * density).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.BOTTOM
            setBackgroundColor(Color.parseColor("#66000000"))
        }
        val sheet = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(24), dp(24), dp(24))
            background = GradientDrawable().apply {
                setColor(Color.WHITE)
                cornerRadii = floatArrayOf(
                    dp(28).toFloat(), dp(28).toFloat(),
                    dp(28).toFloat(), dp(28).toFloat(),
                    0f, 0f, 0f, 0f,
                )
            }
        }
        // Drag handle (flush sheet, Stitch group 11)
        sheet.addView(
            android.view.View(this).apply {
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#D1D5DB"))
                    cornerRadius = dp(999).toFloat()
                }
            },
            LinearLayout.LayoutParams(dp(40), dp(4)).apply {
                gravity = Gravity.CENTER_HORIZONTAL
                bottomMargin = dp(16)
            },
        )
        sheet.addView(
            ImageView(this).apply {
                runCatching { setImageResource(R.mipmap.ic_launcher) }
            },
            LinearLayout.LayoutParams(dp(44), dp(44)),
        )
        sheet.addView(TextView(this).apply {
            text = "OpenVault"
            textSize = 13f
            setTextColor(ROYAL_BLUE)
            typeface = Typeface.DEFAULT_BOLD
        })
        sheet.addView(TextView(this).apply {
            text = title
            textSize = 24f
            setTextColor(Color.parseColor("#111827"))
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(8), 0, 0)
        })
        sheet.addView(TextView(this).apply {
            text = subtitle
            textSize = 16f
            setTextColor(Color.parseColor("#374151"))
            setPadding(0, dp(6), 0, 0)
        })
        if (detail.isNotEmpty()) {
            sheet.addView(TextView(this).apply {
                text = detail
                textSize = 14f
                setTextColor(Color.parseColor("#6B7280"))
                setPadding(0, dp(4), 0, 0)
            })
        }
        statusView = TextView(this).apply {
            textSize = 14f
            setTextColor(Color.parseColor("#B3261E"))
            setPadding(0, dp(12), 0, 0)
            visibility = android.view.View.GONE
        }
        sheet.addView(statusView)
        unlockButton = Button(this).apply {
            text = "Mở khoá OpenVault trước"
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(ROYAL_BLUE)
                cornerRadius = dp(999).toFloat()
            }
            setOnClickListener {
                val action = pendingAction
                if (action != null) launchUnlockThen(action)
            }
        }
        sheet.addView(
            unlockButton,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, dp(52),
            ).apply { topMargin = dp(20) },
        )
        confirmButton = Button(this).apply {
            text = confirmLabel
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(ROYAL_BLUE)
                cornerRadius = dp(999).toFloat()
            }
            setOnClickListener {
                if (busy) return@setOnClickListener
                val action = pendingAction ?: return@setOnClickListener
                if (vaultUnlocked()) action() else launchUnlockThen(action)
            }
        }
        sheet.addView(
            confirmButton,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, dp(52),
            ).apply { topMargin = dp(12) },
        )
        sheet.addView(Button(this).apply {
            text = "Huỷ"
            isAllCaps = false
            setTextColor(Color.parseColor("#374151"))
            setBackgroundColor(Color.TRANSPARENT)
            setOnClickListener { cancel() }
        }, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, dp(48),
        ).apply { topMargin = dp(4) })
        root.addView(
            sheet,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ),
        )
        setContentView(root)
        refreshLockState()
    }

    private fun refreshLockState() {
        val unlocked = vaultUnlocked()
        unlockButton?.visibility =
            if (unlocked) android.view.View.GONE else android.view.View.VISIBLE
        confirmButton?.isEnabled = unlocked && !busy
        confirmButton?.alpha = if (unlocked) 1f else 0.4f
        if (!unlocked) {
            statusView?.apply {
                text = "Kho đang khoá. Mở khoá rồi quay lại đây."
                visibility = android.view.View.VISIBLE
            }
        } else if (!busy) {
            statusView?.visibility = android.view.View.GONE
        }
    }

    private fun setBusy(message: String?, error: String? = null) {
        // Direct (no-sheet) flow hit an error: surface the sheet
        // with the real error and a retry button instead of failing
        // silently behind the Android dialog.
        if (error != null && statusView == null && sheetTitle.isNotEmpty()) {
            val action = pendingAction
            showSheet(sheetTitle, sheetSubtitle, sheetDetail, sheetConfirmLabel) {
                action?.invoke()
            }
        }
        busy = message != null
        confirmButton?.isEnabled = !busy && vaultUnlocked()
        statusView?.apply {
            text = message ?: error ?: ""
            setTextColor(
                if (error != null) Color.parseColor("#B3261E")
                else Color.parseColor("#374151"),
            )
            visibility = if (text.isEmpty()) {
                android.view.View.GONE
            } else {
                android.view.View.VISIBLE
            }
        }
    }

    companion object {
        private const val TAG = "OpenVaultCredResult"
        private val ROYAL_BLUE = Color.parseColor("#2454E8")
        const val EXTRA_ENTRY_ID = "io.openvault.app.extra.CREDENTIAL_ENTRY_ID"
        const val EXTRA_MODE = "io.openvault.app.extra.CREDENTIAL_MODE"
        const val EXTRA_REUSE_TOKEN =
            "io.openvault.app.extra.CREDENTIAL_REUSE_TOKEN"
        const val MODE_PASSWORD_GET = "password_get"
        const val MODE_PASSWORD_CREATE = "password_create"
        const val MODE_PASSKEY_CREATE = "passkey_create"
        const val MODE_PASSKEY_GET = "passkey_get"
    }
}
