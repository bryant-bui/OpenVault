package io.openvault.app.autofill

import android.app.PendingIntent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.Icon
import android.app.assist.AssistStructure
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.service.autofill.AutofillService
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.Presentations
import android.service.autofill.SaveCallback
import android.service.autofill.CustomDescription
import android.service.autofill.SaveInfo
import android.service.autofill.SaveRequest
import android.view.autofill.AutofillId
import android.view.autofill.AutofillValue
import android.service.autofill.InlinePresentation
import android.util.Log
import android.widget.RemoteViews
import android.widget.inline.InlinePresentationSpec
import androidx.annotation.RequiresApi
import androidx.autofill.inline.UiVersions
import androidx.autofill.inline.v1.InlineSuggestionUi
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import io.openvault.app.ExternalAuthActivity
import io.openvault.app.MainActivity
import io.openvault.app.R
import io.openvault.app.passkey.DigitalAssetLinksVerifier
import io.openvault.app.passkey.PasskeyOriginResolver
import java.security.SecureRandom
import java.util.concurrent.atomic.AtomicBoolean
import org.json.JSONObject

class OpenVaultAutofillService : AutofillService() {

    private data class MatchedNode(
        val id: AutofillId,
        val kind: AutofillFieldKind,
        val currentValue: String?,
        /** Document order among input fields, for pairing fallback. */
        val order: Int = 0,
        val isFocused: Boolean = false,
        val visibility: Int = 0,
        val left: Int = 0,
        val top: Int = 0,
        val width: Int = 0,
        val height: Int = 0,
        val className: String? = null,
        val inputType: Int = 0,
        val idEntry: String? = null,
        /** Explicit username/email semantics (hint/autocomplete/type), not a generic text box. */
        val strongUsernameSignal: Boolean = false,
        /** Chat/search/message/comment style input: never a login form. */
        val nonLoginInput: Boolean = false,
        val webDomain: String? = null,
        val webScheme: String? = null,
    )

    override fun onFillRequest(
        request: FillRequest,
        cancellationSignal: CancellationSignal,
        callback: FillCallback,
    ) {
        // Autofill must never crash the host app: any failure -> no fill.
        runCatching { handleFillRequest(request, callback) }
            .onFailure { runCatching { callback.onSuccess(null) } }
    }

    private fun handleFillRequest(request: FillRequest, callback: FillCallback) {
        val latest = request.fillContexts.lastOrNull() ?: run {
            callback.onSuccess(null)
            return
        }
        val structure = latest.structure
        // Never serve our own app (defense in depth with MainActivity).
        if (structure.activityComponent?.packageName == packageName) {
            callback.onSuccess(null)
            return
        }
        val rawNodes = mutableListOf<MatchedNode>()
        val candidates = mutableListOf<MatchedNode>()
        val focusedNodes = mutableListOf<MatchedNode>()
        var webDomain: String? = null

        for (i in 0 until structure.windowNodeCount) {
            val win = structure.getWindowNodeAt(i)
            traverse(win.rootViewNode, rawNodes, candidates, focusedNodes) { domain ->
                if (webDomain.isNullOrEmpty() && !domain.isNullOrBlank()) {
                    webDomain = domain
                }
            }
        }
        val nodes = selectLoginNodes(applyPairingFallback(rawNodes, candidates))

        val targetPackage = structure.activityComponent?.packageName.orEmpty()
        var webScheme: String? = null
        if (!isVerifiedBrowserPackage(targetPackage)) {
            webDomain = null
            webScheme = null
        } else {
            val resolved = AutofillSnapshot.resolveSubtreeWebContext(
                nodes.map { it.webDomain to it.webScheme },
            )
            if (resolved == null) {
                // Conflicting web domains across selected login nodes (e.g. cross-origin iframe).
                callback.onSuccess(null)
                return
            }
            webDomain = resolved.first
            webScheme = resolved.second
        }
        val usernameNode = nodes.firstOrNull {
            it.kind == AutofillFieldKind.EMAIL || it.kind == AutofillFieldKind.USERNAME
        }
        val passwordNodes = nodes.filter {
            it.kind == AutofillFieldKind.PASSWORD ||
                it.kind == AutofillFieldKind.NEW_PASSWORD
        }
        val passwordNode = passwordNodes.firstOrNull()
        val hasNewPasswordNode = passwordNodes.any {
            it.kind == AutofillFieldKind.NEW_PASSWORD
        }
        val otpNode = nodes.firstOrNull { it.kind == AutofillFieldKind.OTP }

        // Log every request (no field text) so chat-vs-login can be
        // distinguished in logcat: previously the no-login-nodes
        // early return was silent and the Samsung keyboard kept
        // showing the previous app's inline chip in Muse chat.
        Log.i(
            "OpenVaultAutofill",
            "fill request pkg=$targetPackage " +
                "activity=${structure.activityComponent?.className} " +
                "host=${AutofillSnapshot.normalizeHost(webDomain)} " +
                "nodes=${nodes.map { it.kind }} " +
                "focused=${focusedNodes.map { "${it.kind}:nonLogin=${it.nonLoginInput}:id=${it.idEntry}" }}",
        )
        if (usernameNode == null && passwordNode == null && otpNode == null) {
            // Explicitly clear any stale inline chip instead of a
            // silent null, which HoneyBoard does not always honour
            // across app switches (passkeys chip inside Muse chat,
            // 2026-12-18). Short disable only affects this activity
            // briefly; the next login tap re-requests normally.
            callback.onSuccess(clearInlineResponse())
            return
        }

        // Real login forms only. A generic text field (chat, search,
        // message, comment, note...) must never trigger a suggestion,
        // and returning null clears any stale inline suggestion the
        // keyboard is still showing from the previous app/activity.
        // Accept only:
        //  - a visible password/new-password field (username paired), or
        //  - an OTP field, or
        //  - a focused username/email step with explicit semantics
        //    (autofill hint / autocomplete / email type), for
        //    multi-step logins that show no password yet.
        val focusedNode = nodes.firstOrNull { it.isFocused }
        // The field the user actually tapped decides. If focus sits
        // on a chat/search/message/plain-text input that is not one
        // of the selected login fields, suppress even when a login
        // form exists elsewhere in the structure, and return null
        // so the keyboard drops any stale inline suggestion from
        // the previous app (Honda/passkeys chip inside Muse chat).
        // A plain pairing candidate beside a password field still
        // counts (username input without usable semantics).
        // Chrome/WebView and Compose report several focused nodes
        // for one tap (container + virtual input + semantics
        // duplicate, each with its own AutofillId). Judging by the
        // first focused node alone suppressed real logins: logcat
        // 2026-12-18 16:03 passkeys.io showed focused=EMAIL in the
        // selected nodes while focusedAny was a NONE container.
        // Any focused node matching a selected login field (or a
        // pairing candidate beside a password) wins; suppression
        // only applies when no focused node is a login field.
        val focusedAny = focusedNodes.firstOrNull()
        val focusedIsLoginField = focusedNodes.any { f ->
            nodes.any { it.id == f.id }
        }
        val focusedIsPairingCandidate = focusedNodes.any { f ->
            candidates.any { it.id == f.id }
        }
        val focusedNonLogin = !focusedIsLoginField &&
            focusedNodes.any { it.nonLoginInput }
        val realLoginForm = when {
            focusedNonLogin -> false
            focusedNodes.isNotEmpty() && !focusedIsLoginField &&
                !(focusedIsPairingCandidate && passwordNode != null) -> false
            passwordNode != null -> passwordNode.visibility == 0
            otpNode != null -> otpNode.visibility == 0 && otpNode.isFocused
            usernameNode != null ->
                usernameNode.isFocused && usernameNode.strongUsernameSignal &&
                    !usernameNode.nonLoginInput
            else -> false
        }
        if (!realLoginForm) {
            // Never clear pending picker authentications here: a
            // fill request from another app/field (chat, search)
            // used to wipe the in-flight picker token, so choosing
            // an account afterwards filled nothing. Pending auths
            // expire on their own (5 minutes, see companion).
            Log.i(
                "OpenVaultAutofill",
                "fill suppressed non-login pkg=$targetPackage " +
                    "activity=${structure.activityComponent?.className} " +
                    "focused=${focusedNode?.kind} " +
                    "focusedAny=${focusedAny?.kind}:nonLogin=${focusedAny?.nonLoginInput}:id=${focusedAny?.idEntry}",
            )
            callback.onSuccess(clearInlineResponse())
            return
        }

        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val antiPhishing = prefs.getBoolean("anti_phishing_enabled", true)
        val entries = AutofillSnapshot.parse(ramAutofillSnapshotJson)
        val savedDomains = entries.flatMap { it.domains }.distinct()

        // Normalised (www./port/case-insensitive) host: a login saved
        // for example.com must fill on www.example.com even when the
        // item does not allow arbitrary subdomains.
        val currentHost = AutofillSnapshot.normalizeHost(webDomain)
        val spoofedFrom = if (antiPhishing && currentHost.isNotEmpty()) {
            SmartAutofillClassifier.detectLookalikeDomain(currentHost, savedDomains)
        } else {
            null
        }

        val responseBuilder = FillResponse.Builder()
        val inlineSpecs = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            request.inlineSuggestionsRequest?.inlinePresentationSpecs.orEmpty()
        } else emptyList()
        var inlineIndex = 0
        fun nextInlineSpec(): InlinePresentationSpec? =
            inlineSpecs.getOrNull(inlineIndex++)
                ?: inlineSpecs.firstOrNull()
        Log.i(
            "OpenVaultAutofill",
            "fill host=$currentHost pkg=$targetPackage entries=${entries.size} " +
                "unlocked=$ramVaultUnlocked inline=${inlineSpecs.isNotEmpty()} " +
                "nodes=${nodes.map { "${it.kind}:f=${it.isFocused}:v=${it.visibility}:b=${it.left},${it.top},${it.width}x${it.height}:c=${it.className?.substringAfterLast('.')}:i=${it.inputType}:id=${it.idEntry}" }}",
        )

        if (spoofedFrom != null) {
            val warningTitle = "Warning: Lookalike of $spoofedFrom"
            val warningId = usernameNode?.id ?: passwordNode?.id ?: otpNode?.id
            if (warningId == null) {
                // Never build an empty FillResponse: it throws and can
                // crash the host app. No fill is always callback(null).
                callback.onSuccess(null)
                return
            }
            // Tapping the warning opens the Stitch anti-phishing
            // screen; no credential values are ever offered here.
            responseBuilder.addDataset(
                buildUnlockDataset(
                    listOf(warningId),
                    "Tap to review this warning in OpenVault",
                    route = "/autofill/phishing?suspicious=" +
                        Uri.encode(currentHost) +
                        "&saved=" + Uri.encode(spoofedFrom) + "&external=1",
                    title = warningTitle, inlineSpec = nextInlineSpec(),
                    host = currentHost, fillable = false,
                ),
            )
            callback.onSuccess(responseBuilder.build())
            return
        }

        // Native-app context (no web host): offer only the
        // unlock/picker dataset, never direct credential datasets.
        // A package link can be stale or point at a website-only
        // account; filling it from the keyboard chip gave the user
        // no suggestion list and silently filled the wrong login
        // (VTVgo, 2026-12-25). The picker lists matched suggestions
        // plus every login after unlock, and the explicit choice
        // fills username + password together.
        val nativeAppContext = currentHost.isEmpty() &&
            !AutofillSnapshot.isBrowserPackage(targetPackage)
        var matchedEntries = 0
        var matchedDatasets = 0
        for (entry in entries) {
            if (matchedDatasets >= MAX_DATASETS) break
            if (!AutofillSnapshot.matches(entry, currentHost, targetPackage, webScheme)) continue
            matchedEntries++
            if (nativeAppContext) continue

            val fields = mutableListOf<Pair<AutofillId, AutofillValue?>>()
            if (usernameNode != null && entry.username.isNotEmpty()) {
                fields.add(usernameNode.id to AutofillValue.forText(entry.username))
            }
            if (entry.password.isNotEmpty()) {
                for (node in passwordNodes) {
                    fields.add(node.id to AutofillValue.forText(entry.password))
                }
            }
            if (fields.isEmpty()) continue

            responseBuilder.addDataset(
                buildDataset(
                    fieldValues = fields,
                    title = entry.title.ifEmpty {
                        entry.domains.firstOrNull() ?: "OpenVault Login"
                    },
                    subtitle = entry.username, inlineSpec = nextInlineSpec(), host = currentHost,
                ),
            )
            matchedDatasets++
        }

        // Quick-access chip: OpenVault logo on the keyboard strip,
        // opens the vault/picker. Only when a slot remains.
        if (matchedDatasets > 0 && inlineSpecs.size > matchedDatasets) {
            val qaIds = listOfNotNull(usernameNode?.id, passwordNode?.id)
            if (qaIds.isNotEmpty()) {
                responseBuilder.addDataset(
                    buildUnlockDataset(
                        qaIds, "Mở OpenVault",
                        route = "/autofill/picker?domain=" + Uri.encode(currentHost) +
                            "&package=" + Uri.encode(targetPackage),
                        title = "OpenVault", inlineSpec = nextInlineSpec(),
                        host = currentHost, usernameId = usernameNode?.id,
                        passwordIds = passwordNodes.map { it.id },
                        targetPackage = targetPackage,
                    ),
                )
            }
        }

        // No credential dataset to offer. Staying silent here is what
        // made autofill look broken: the service was selected and
        // invoked, but the user saw nothing. Offer one honest
        // authentication dataset instead, with no credential values:
        //  - snapshot empty = vault locked / process restarted since
        //    unlock (snapshot is RAM-only by design): unlock, then
        //    tap the field again for a fresh fill request;
        //  - snapshot present but nothing exactly matches this
        //    host/package (e.g. the login has no URI saved): open
        //    OpenVault to copy manually or add the URI.
        // Suggested new password on signup forms. Explicit
        // new-password fields always get it; a plain password field
        // with a username/email field beside it and no saved login
        // for this site is a signup form that forgot
        // autocomplete="new-password" (passkeys.io create-account),
        // which is why no suggestion ever appeared there. The
        // generated value only fills the field(s); SaveInfo capture
        // on submit persists it through Dart (see onSaveRequest).
        // Plain password heuristic is web-only: native login screens
        // (Honda phone+password) look identical to signup forms, and
        // the generated dataset suppressed the no-match picker and
        // never attached to the focused username field.
        val signupLike = hasNewPasswordNode ||
            (currentHost.isNotEmpty() && matchedDatasets == 0 &&
                usernameNode != null && passwordNode != null &&
                passwordNode.currentValue.isNullOrEmpty())
        var generatedDataset = false
        if (!nativeAppContext && signupLike && ramVaultUnlocked && passwordNodes.isNotEmpty() &&
            spoofedFrom == null
        ) {
            val generated = generateStrongPassword()
            responseBuilder.addDataset(
                buildDataset(
                    fieldValues = listOfNotNull(
                        usernameNode?.let { it.id to null },
                    ) + passwordNodes.map {
                        it.id to AutofillValue.forText(generated)
                    },
                    title = "Tạo mật khẩu mạnh",
                    subtitle = "OpenVault · 20 ký tự",
                    inlineSpec = nextInlineSpec(), host = currentHost,
                ),
            )
            generatedDataset = true
        }

        if (matchedDatasets == 0 && !generatedDataset) {
            val authIds = listOfNotNull(usernameNode?.id, passwordNode?.id)
            if (authIds.isNotEmpty()) {
                val locked = !ramVaultUnlocked
                val subtitle = if (locked) {
                    "Mở khóa OpenVault để điền"
                } else if (matchedEntries > 0) {
                    "Chọn tài khoản để điền"
                } else {
                    "Chưa gắn tài khoản · Chạm để chọn"
                }
                // Locked -> system-auth gate (fingerprint prompt
                // immediately, then direct fill / picker). Unlocked
                // but no match -> picker (shows why / other actions).
                val route = if (locked) {
                    "/autofill/auth?origin=autofill&external=1" +
                        "&domain=" + Uri.encode(currentHost) +
                        "&package=" + Uri.encode(targetPackage)
                } else {
                    "/autofill/picker?domain=" + Uri.encode(currentHost) +
                        "&package=" + Uri.encode(targetPackage)
                }
                responseBuilder.addDataset(
                    buildUnlockDataset(
                        authIds, subtitle, route = route,
                        inlineSpec = nextInlineSpec(), host = currentHost,
                        usernameId = usernameNode?.id,
                        passwordIds = passwordNodes.map { it.id },
                        targetPackage = targetPackage,
                    ),
                )
                matchedDatasets++
            }
        }

        val neverSaveSet = prefs.getStringSet("never_save_domains", emptySet()).orEmpty()
        val isNeverSave = currentHost.isNotEmpty() &&
            neverSaveSet.any { raw ->
                val domain = AutofillSnapshot.normalizeHost(raw)
                domain.isNotEmpty() &&
                    (currentHost == domain || currentHost.endsWith(".$domain"))
            }

        var hasSaveInfo = false
        // Never offer to save from a browser page whose host is
        // unknown: the save would be keyed to the browser package
        // (androidapp://com.android.chrome) instead of the site.
        val unknownBrowserSite = currentHost.isEmpty() &&
            AutofillSnapshot.isBrowserPackage(targetPackage)
        if (!isNeverSave && !unknownBrowserSite &&
            (usernameNode != null || passwordNode != null)
        ) {
            val saveIds = (listOfNotNull(usernameNode?.id) +
                passwordNodes.map { it.id }).distinct().toTypedArray()
            // Type must match the views actually present: declaring
            // USERNAME on a password-only step (multi-step login)
            // made the system skip the save prompt entirely.
            var saveType = 0
            if (usernameNode != null) {
                saveType = saveType or SaveInfo.SAVE_DATA_TYPE_USERNAME
            }
            if (passwordNode != null) {
                saveType = saveType or SaveInfo.SAVE_DATA_TYPE_PASSWORD
            }
            val saveBuilder = SaveInfo.Builder(saveType, saveIds)
                // SPA forms vanish without a page unload; without
                // this flag the save prompt never fires for them.
                .setFlags(SaveInfo.FLAG_SAVE_ON_ALL_VIEWS_INVISIBLE)
            if (usernameNode != null && passwordNodes.isNotEmpty()) {
                // Username is optional: multi-step flows may only
                // show the password view at submit time.
                saveBuilder.setOptionalIds(arrayOf(usernameNode.id))
            }
            // Custom description replaces the plain system save
            // prompt body with the new OpenVault sheet look: site
            // avatar + host. System still owns Save / No thanks.
            runCatching {
                val descViews = RemoteViews(
                    packageName, R.layout.autofill_save_description,
                ).apply {
                    setTextViewText(
                        R.id.save_title,
                        if (currentHost.isNotEmpty()) {
                            "Lưu tài khoản cho $currentHost?"
                        } else "Lưu tài khoản vào OpenVault?",
                    )
                    setTextViewText(
                        R.id.save_subtitle,
                        "Mã hoá và đồng bộ trong kho OpenVault",
                    )
                    setImageViewBitmap(
                        R.id.save_icon, siteAvatarBitmap(currentHost),
                    )
                }
                saveBuilder.setCustomDescription(
                    CustomDescription.Builder(descViews).build(),
                )
            }
            responseBuilder.setSaveInfo(saveBuilder.build())
            hasSaveInfo = true
        }
        Log.i(
            "OpenVaultAutofill",
            "fill result host=$currentHost matched=$matchedDatasets " +
                "generated=$generatedDataset saveInfo=$hasSaveInfo",
        )

        callback.onSuccess(
            if (matchedDatasets > 0 || generatedDataset || hasSaveInfo) {
                responseBuilder.build()
            } else null,
        )
    }

    /**
     * Non-login field: explicitly tell the system/keyboard there is
     * nothing to show. A silent onSuccess(null) left the previous
     * app's inline chip visible in chat fields on Samsung
     * HoneyBoard. The very short disable window clears the chip
     * for this activity only; tapping a real login field right
     * after re-triggers a fresh request.
     */
    private fun clearInlineResponse(): FillResponse =
        FillResponse.Builder().disableAutofill(500).build()

    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) {
        runCatching { handleSaveRequest(request, callback) }
            .onFailure {
                runCatching { callback.onFailure("OpenVault could not save this login") }
            }
    }

    private fun handleSaveRequest(request: SaveRequest, callback: SaveCallback) {
        val contexts = request.fillContexts
        val latest = contexts.lastOrNull() ?: run {
            callback.onSuccess()
            return
        }
        val structure = latest.structure
        // Never capture credentials typed into OpenVault itself.
        if (structure.activityComponent?.packageName == packageName) {
            callback.onSuccess()
            return
        }
        // Aggregate across all fill contexts so multi-step logins preserve
        // the username typed in step 1 and the password typed in step 2.
        var usernameVal: String? = null
        var passwordVal: String? = null
        val selectedNodesForContext = mutableListOf<MatchedNode>()
        for (ctx in contexts) {
            val ctxRaw = mutableListOf<MatchedNode>()
            val ctxCandidates = mutableListOf<MatchedNode>()
            for (i in 0 until ctx.structure.windowNodeCount) {
                traverse(
                    ctx.structure.getWindowNodeAt(i).rootViewNode,
                    ctxRaw,
                    ctxCandidates,
                ) {}
            }
            val ctxNodes = selectLoginNodes(applyPairingFallback(ctxRaw, ctxCandidates))
            val ctxUser = ctxNodes.firstOrNull {
                it.kind == AutofillFieldKind.EMAIL || it.kind == AutofillFieldKind.USERNAME
            }?.currentValue?.takeIf { it.isNotEmpty() }
            val ctxPass = ctxNodes.firstOrNull {
                it.kind == AutofillFieldKind.PASSWORD || it.kind == AutofillFieldKind.NEW_PASSWORD
            }?.currentValue?.takeIf { it.isNotEmpty() }
            if (ctxUser != null) usernameVal = ctxUser
            if (ctxPass != null) passwordVal = ctxPass
            if (ctx === latest) {
                selectedNodesForContext.addAll(ctxNodes)
            }
        }

        if (passwordVal.isNullOrEmpty()) {
            callback.onFailure("No password to save")
            return
        }

        val targetPkg = structure.activityComponent?.packageName.orEmpty()
        val verifiedBrowser = isVerifiedBrowserPackage(targetPkg)
        val resolvedCtx = if (verifiedBrowser) {
            AutofillSnapshot.resolveSubtreeWebContext(
                selectedNodesForContext.map { it.webDomain to it.webScheme },
            )
        } else {
            null to null
        }
        val host = if (verifiedBrowser && resolvedCtx != null) {
            AutofillSnapshot.normalizeHost(resolvedCtx.first)
        } else {
            ""
        }
        val unknownBrowserSite = host.isEmpty() && AutofillSnapshot.isBrowserPackage(targetPkg)
        val domain = when {
            host.isNotEmpty() -> host
            unknownBrowserSite -> ""
            targetPkg.isNotEmpty() -> "androidapp://$targetPkg"
            else -> ""
        }
        val pending = JSONObject()
            .put("domain", domain)
            .put("username", usernameVal ?: "")
            .put("password", passwordVal)

        val finishWithPending: () -> Unit = {
            ramPendingAutofillSaveJson = pending.toString()
            val intent = Intent(this, ExternalAuthActivity::class.java).apply {
                putExtra(
                    MainActivity.EXTRA_OV_ROUTE,
                    if (ramVaultUnlocked) "/autofill/save"
                    else "/autofill/auth?origin=save&external=1",
                )
            }
            val pi = PendingIntent.getActivity(
                this,
                (System.currentTimeMillis() and 0x7fffffff).toInt(),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            // API 28+ SaveCallback.onSuccess(IntentSender) avoids Android 10+ BAL blocks.
            callback.onSuccess(pi.intentSender)
        }

        if (unknownBrowserSite) {
            finishWithPending()
            return
        }

        persistPasswordViaDartAsync(
            domain = if (host.isNotEmpty()) host else "",
            packageName = if (host.isEmpty()) targetPkg else "",
            username = usernameVal ?: "",
            password = passwordVal,
        ) { persisted ->
            Log.i("OpenVaultAutofill", "save host=$host persisted=$persisted")
            if (persisted) {
                callback.onSuccess()
            } else {
                finishWithPending()
            }
        }
    }

    /** Non-blocking Dart persist for onSaveRequest so the main thread never deadlocks. */
    private fun persistPasswordViaDartAsync(
        domain: String,
        packageName: String,
        username: String,
        password: String,
        onComplete: (Boolean) -> Unit,
    ) {
        if (!ramVaultUnlocked) {
            onComplete(false)
            return
        }
        val engine = FlutterEngineCache.getInstance().get(MainActivity.ENGINE_ID)
        if (engine == null) {
            onComplete(false)
            return
        }
        val done = AtomicBoolean(false)
        val mainHandler = Handler(Looper.getMainLooper())
        val timeoutRunnable = Runnable {
            if (done.compareAndSet(false, true)) {
                onComplete(false)
            }
        }
        fun finish(ok: Boolean) {
            if (done.compareAndSet(false, true)) {
                mainHandler.removeCallbacks(timeoutRunnable)
                onComplete(ok)
            }
        }
        mainHandler.postDelayed(timeoutRunnable, 10_000L)
        mainHandler.post {
            runCatching {
                MethodChannel(
                    engine.dartExecutor.binaryMessenger,
                    MainActivity.CHANNEL_NAME,
                ).invokeMethod(
                    "persistPasswordCredential",
                    mapOf(
                        "domain" to domain,
                        "packageName" to packageName,
                        "username" to username,
                        "password" to password,
                    ),
                    object : MethodChannel.Result {
                        override fun success(result: Any?) = finish(result == true)
                        override fun error(code: String, message: String?, details: Any?) = finish(false)
                        override fun notImplemented() = finish(false)
                    },
                )
            }.onFailure { finish(false) }
        }
    }

    private fun isVerifiedBrowserPackage(pkg: String): Boolean {
        if (pkg.isBlank() || !AutofillSnapshot.isBrowserPackage(pkg)) return false
        return runCatching {
            val allowlist = cachedBrowserAllowlist ?: synchronized(browserAllowlistLock) {
                cachedBrowserAllowlist ?: PrivilegedBrowserAllowlist.parse(
                    PasskeyOriginResolver.getAllowlistJson(this),
                ).also { cachedBrowserAllowlist = it }
            }
            val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                packageManager.getPackageInfo(pkg, PackageManager.GET_SIGNING_CERTIFICATES)
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(pkg, PackageManager.GET_SIGNATURES)
            }
            val certs = mutableSetOf<String>()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val si = pkgInfo.signingInfo
                si?.apkContentsSigners?.forEach {
                    certs.add(DigitalAssetLinksVerifier.fingerprintHex(it.toByteArray()))
                }
                si?.signingCertificateHistory?.forEach {
                    certs.add(DigitalAssetLinksVerifier.fingerprintHex(it.toByteArray()))
                }
            } else {
                @Suppress("DEPRECATION")
                pkgInfo.signatures?.forEach {
                    certs.add(DigitalAssetLinksVerifier.fingerprintHex(it.toByteArray()))
                }
            }
            PrivilegedBrowserAllowlist.isVerifiedBrowser(pkg, certs, allowlist)
        }.getOrDefault(false)
    }

    private fun generateStrongPassword(length: Int = 20): String {
        val lower = "abcdefghjkmnpqrstuvwxyz"
        val upper = "ABCDEFGHJKMNPQRSTUVWXYZ"
        val digits = "23456789"
        val symbols = "!@#%^&*()-_=+"
        val all = lower + upper + digits + symbols
        val random = SecureRandom()
        val chars = mutableListOf(
            lower[random.nextInt(lower.length)],
            upper[random.nextInt(upper.length)],
            digits[random.nextInt(digits.length)],
            symbols[random.nextInt(symbols.length)],
        )
        while (chars.size < length) {
            chars.add(all[random.nextInt(all.length)])
        }
        chars.shuffle(random)
        return chars.joinToString("")
    }

    @Suppress("DEPRECATION")
    private fun buildUnlockDataset(
        ids: List<AutofillId>,
        subtitle: String,
        route: String,
        title: String = "OpenVault",
        inlineSpec: InlinePresentationSpec? = null,
        host: String = "",
        usernameId: AutofillId? = null,
        passwordIds: List<AutofillId> = emptyList(),
        targetPackage: String = "",
        fillable: Boolean = true,
    ): Dataset {
        val remoteView = datasetRemoteViews(title, subtitle, host)
        // Dataset-authentication pending state (RAM only): after the
        // user unlocks / picks an account, MainActivity returns the
        // filled dataset via EXTRA_AUTHENTICATION_RESULT so Android
        // fills the calling app directly — no re-tap of the field.
        var fullRoute = route
        if (fillable && (usernameId != null || passwordIds.isNotEmpty())) {
            val token = java.util.UUID.randomUUID().toString()
            // Keyed by token, not a single slot: every fill request
            // (focus change, another app, quick-access chip) used
            // to overwrite the one pending auth, so the picker the
            // user was looking at held a stale token and selecting
            // an account returned no dataset.
            val nowMs = System.currentTimeMillis()
            pendingAuths.entries.removeAll {
                nowMs - it.value.createdAtMs > 5 * 60_000
            }
            // Inline suggestions re-request on focus/keyboard changes;
            // a small cap evicted the token of the picker already on
            // screen, so selecting an account failed no_pending.
            while (pendingAuths.size >= 32) {
                pendingAuths.remove(pendingAuths.keys.first())
            }
            pendingAuths[token] = PendingAuth(
                token = token,
                usernameId = usernameId,
                passwordIds = passwordIds,
                host = host,
                targetPackage = targetPackage,
                createdAtMs = nowMs,
            )
            fullRoute += (if (route.contains('?')) "&" else "?") +
                "token=" + Uri.encode(token)
        }
        val intent = Intent(this, ExternalAuthActivity::class.java).apply {
            // Unique action per route keeps PendingIntents distinct.
            // Deliberately NO data URI: a data URI is handed to
            // Flutter as a deep link and go_router threw
            // GoException "no routes" for the old openvault scheme
            // URI. The route travels in the extra only.
            action = "io.openvault.app.action.AUTOFILL." +
                fullRoute.hashCode().toString(16)
            putExtra(MainActivity.EXTRA_OV_ROUTE, fullRoute)
            // Deliberately NO FLAG_ACTIVITY_NEW_TASK: this activity is
            // started by Android for a dataset-authentication result
            // (startIntentSenderForResult in the calling app). Putting
            // it in a new task breaks that result chain, so
            // setResult(EXTRA_AUTHENTICATION_RESULT) + finish() never
            // reached the autofill session and the field stayed empty
            // even though the dataset was built (logcat 2026-12-18
            // 16:39 auth result ok=true, then no_pending on re-tap).
            // Without the flag the picker/auth activity joins the
            // calling app's task and Android delivers the dataset.
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            fullRoute.hashCode(),
            intent,
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val inline = inlinePresentation(inlineSpec, title, subtitle, host)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val presentations = Presentations.Builder()
                .setMenuPresentation(remoteView)
                .setDialogPresentation(remoteView)
            if (inline != null) presentations.setInlinePresentation(inline)
            Dataset.Builder(presentations.build())
        } else {
            Dataset.Builder(remoteView)
        }
        for (id in ids) builder.setValue(id, null)
        builder.setAuthentication(pendingIntent.intentSender)
        return builder.build()
    }

    @Suppress("DEPRECATION")
    private fun buildDataset(
        fieldValues: List<Pair<AutofillId, AutofillValue?>>,
        title: String,
        subtitle: String,
        inlineSpec: InlinePresentationSpec? = null,
        host: String = "",
    ): Dataset {
        val remoteView = datasetRemoteViews(title, subtitle, host)

        val inline = inlinePresentation(inlineSpec, title, subtitle, host)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            buildDatasetTiramisu(fieldValues, remoteView, inline)
        } else {
            val builder = Dataset.Builder(remoteView)
            for ((id, value) in fieldValues) {
                builder.setValue(id, value)
            }
            builder.build()
        }
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun buildDatasetTiramisu(
        fieldValues: List<Pair<AutofillId, AutofillValue?>>,
        remoteView: RemoteViews,
        inline: InlinePresentation?,
    ): Dataset {
        val presentationsBuilder = Presentations.Builder()
            .setMenuPresentation(remoteView)
            .setDialogPresentation(remoteView)
        if (inline != null) presentationsBuilder.setInlinePresentation(inline)
        val presentations = presentationsBuilder.build()
        val builder = Dataset.Builder(presentations)
        for ((id, value) in fieldValues) {
            builder.setValue(id, value)
        }
        return builder.build()
    }

    private fun datasetRemoteViews(
        title: String, subtitle: String, host: String,
    ): RemoteViews = RemoteViews(
        packageName, R.layout.autofill_dataset,
    ).apply {
        setTextViewText(R.id.dataset_title, title)
        setTextViewText(R.id.dataset_subtitle, subtitle)
        setImageViewBitmap(R.id.dataset_icon, siteAvatarBitmap(host))
    }

    /** Site avatar: coloured initial tile (no network, no tracking). */
    private fun siteAvatarBitmap(host: String): Bitmap {
        val size = 96
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val clean = host.removePrefix("www.")
        val letter = clean.firstOrNull()?.uppercaseChar()?.toString() ?: "O"
        val palette = intArrayOf(
            Color.parseColor("#2454E8"), Color.parseColor("#0E7490"),
            Color.parseColor("#7C3AED"), Color.parseColor("#B45309"),
            Color.parseColor("#15803D"), Color.parseColor("#BE185D"),
        )
        val bg = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (clean.isEmpty()) palette[0]
                else palette[(clean.hashCode() and 0x7fffffff) % palette.size]
        }
        canvas.drawRoundRect(
            0f, 0f, size.toFloat(), size.toFloat(), 24f, 24f, bg,
        )
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 52f
            typeface = Typeface.DEFAULT_BOLD
            textAlign = Paint.Align.CENTER
        }
        val y = size / 2f - (text.descent() + text.ascent()) / 2f
        canvas.drawText(letter, size / 2f, y, text)
        return bmp
    }

    private fun inlinePresentation(
        spec: InlinePresentationSpec?,
        title: String,
        subtitle: String,
        host: String = "",
    ): InlinePresentation? {
        if (spec == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        if (!UiVersions.getVersions(spec.style).contains(UiVersions.INLINE_UI_VERSION_1)) return null
        val attribution = PendingIntent.getActivity(
            this,
            3001,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = InlineSuggestionUi.newContentBuilder(attribution)
            .setTitle(title)
            .setSubtitle(subtitle)
            .setContentDescription(title)
            // Site avatar at the start, OpenVault logo at the end
            // (quick-access affordance) on the keyboard strip.
            .setStartIcon(Icon.createWithBitmap(siteAvatarBitmap(host)))
        runCatching {
            builder.setEndIcon(
                Icon.createWithResource(this, R.mipmap.ic_launcher),
            )
        }
        return InlinePresentation(builder.build().slice, spec, false)
    }

    /**
     * Native login screens (Honda) expose duplicate/hidden semantics
     * nodes for the same fields plus hidden OTP/register forms.
     * Keeping every node broke presentation (dataset not attached
     * to the focused field) and SaveInfo (required duplicate ids
     * never filled, so no save prompt). Keep one visible username
     * + the nearest visible password(s); OTP only when no password.
     */
    private fun selectLoginNodes(nodes: List<MatchedNode>): List<MatchedNode> {
        fun score(n: MatchedNode): Int =
            (if (n.isFocused) 8 else 0) +
                (if (!n.currentValue.isNullOrEmpty()) 4 else 0) +
                (if (n.visibility == 0) 2 else 0) +
                (if (n.width > 0 && n.height > 0) 1 else 0)
        val visible = nodes.filter { it.visibility == 0 }
            .ifEmpty { nodes }
        // Dedupe identical kind+bounds (Compose semantics duplicates).
        val deduped = visible.groupBy {
            listOf(it.kind.name, it.left, it.top, it.width, it.height)
        }.values.map { group -> group.maxByOrNull(::score)!! }
        val usernames = deduped.filter {
            it.kind == AutofillFieldKind.EMAIL ||
                it.kind == AutofillFieldKind.USERNAME
        }
        val passwords = deduped.filter {
            it.kind == AutofillFieldKind.PASSWORD ||
                it.kind == AutofillFieldKind.NEW_PASSWORD
        }
        if (passwords.isEmpty()) {
            val user = usernames.maxByOrNull(::score)
            val otp = deduped.filter { it.kind == AutofillFieldKind.OTP }
                .maxByOrNull(::score)
            return listOfNotNull(user, otp)
        }
        // Best pair: focused/value first, then vertical proximity.
        var bestUser: MatchedNode? = null
        var bestPass: MatchedNode? = null
        var bestScore = Int.MIN_VALUE
        for (pass in passwords) {
            val user = usernames.minByOrNull {
                kotlin.math.abs(it.top - pass.top)
            }
            val pairScore = score(pass) * 10 +
                (user?.let(::score) ?: 0) * 10 -
                (user?.let { kotlin.math.abs(it.top - pass.top) / 100 } ?: 5)
            if (pairScore > bestScore) {
                bestScore = pairScore
                bestUser = user
                bestPass = pass
            }
        }
        // Keep confirm/new-password siblings near the chosen password.
        val keptPasswords = passwords.filter {
            it === bestPass ||
                (it.kind == AutofillFieldKind.NEW_PASSWORD &&
                    kotlin.math.abs(it.top - (bestPass?.top ?: 0)) < 1200)
        }
        return listOfNotNull(bestUser) + keptPasswords
    }

    /**
     * Bounded pairing fallback: a password field with no classified
     * username field beside it usually means the username input
     * carried no usable semantics. Infer it from the focused
     * unclassified text input, else the nearest one before the
     * password field, else a sole candidate. Never infer a password
     * field (filling a password into a plain text input would show
     * it), and never guess among several unrelated candidates.
     */
    private fun applyPairingFallback(
        nodes: List<MatchedNode>,
        candidates: List<MatchedNode>,
    ): List<MatchedNode> {
        val hasUsername = nodes.any {
            it.kind == AutofillFieldKind.EMAIL ||
                it.kind == AutofillFieldKind.USERNAME
        }
        val password = nodes.firstOrNull {
            it.kind == AutofillFieldKind.PASSWORD ||
                it.kind == AutofillFieldKind.NEW_PASSWORD
        }
        if (hasUsername || password == null || candidates.isEmpty()) {
            return nodes
        }
        val inferred = candidates.firstOrNull { it.isFocused }
            ?: candidates.filter { it.order < password.order }
                .maxByOrNull { it.order }
            ?: candidates.singleOrNull()
            ?: return nodes
        return nodes + inferred.copy(kind = AutofillFieldKind.USERNAME)
    }

    private fun traverse(
        node: AssistStructure.ViewNode?,
        out: MutableList<MatchedNode>,
        candidates: MutableList<MatchedNode>,
        focusedNodes: MutableList<MatchedNode> = mutableListOf(),
        inheritedWebDomain: String? = null,
        inheritedWebScheme: String? = null,
        onWebDomain: (String?) -> Unit,
    ) {
        if (node == null) return
        val currentWebDomain = node.webDomain?.takeIf { it.isNotBlank() } ?: inheritedWebDomain
        val currentWebScheme = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            node.webScheme?.takeIf { it.isNotBlank() } ?: inheritedWebScheme
        } else {
            inheritedWebScheme
        }
        onWebDomain(currentWebDomain)
        val autofillId = node.autofillId
        if (autofillId != null) {
            val attrs = node.htmlInfo?.attributes
            var htmlType: String? = null
            var htmlName: String? = null
            var htmlAutocomplete: String? = null
            var htmlId: String? = null
            var htmlPlaceholder: String? = null
            var htmlAriaLabel: String? = null
            if (attrs != null) {
                for (pair in attrs) {
                    when (pair.first?.lowercase()) {
                        "type" -> htmlType = pair.second
                        "name" -> htmlName = pair.second
                        "autocomplete" -> htmlAutocomplete = pair.second
                        "id" -> htmlId = pair.second
                        "placeholder" -> htmlPlaceholder = pair.second
                        "aria-label" -> htmlAriaLabel = pair.second
                    }
                }
            }
            val kind = SmartAutofillClassifier.classify(
                NodeSignal(
                    autofillHints = node.autofillHints?.toList() ?: emptyList(),
                    inputType = node.inputType,
                    htmlTag = node.htmlInfo?.tag,
                    htmlType = htmlType,
                    htmlName = htmlName,
                    htmlAutocomplete = htmlAutocomplete,
                    htmlId = htmlId,
                    htmlPlaceholder = htmlPlaceholder,
                    htmlAriaLabel = htmlAriaLabel,
                    idEntry = node.idEntry,
                    hint = node.hint,
                    text = node.text?.toString(),
                    contentDescription = node.contentDescription?.toString(),
                    isFocused = node.isFocused,
                ),
            )
            val hintsLower = node.autofillHints?.map { it.lowercase() }.orEmpty()
            // Explicit label semantics count too: multi-step web
            // logins (passkeys.io) often ship type=text with only
            // placeholder="Email" / aria-label / id carrying the
            // meaning, no autocomplete and no email input type.
            val labelSignal = listOfNotNull(
                htmlName, htmlId, htmlPlaceholder, htmlAriaLabel,
                node.hint, node.idEntry,
            ).joinToString(" ").lowercase()
            val strongUsernameSignal =
                hintsLower.any {
                    it in setOf("username", "emailaddress", "phonenumber")
                } ||
                    htmlAutocomplete?.lowercase() in
                        setOf("username", "email", "tel") ||
                    htmlType.equals("email", ignoreCase = true) ||
                    ((node.inputType and 0x0FF0) == 0x0020) ||
                    ((node.inputType and 0x0FF0) == 0x00D0) ||
                    listOf(
                        "email", "e-mail", "username", "user_name",
                        "login", "tên đăng nhập", "tài khoản",
                        "số điện thoại", "phonenumber", "phone_number",
                    ).any { labelSignal.contains(it) }
            val labelHaystack = listOfNotNull(
                htmlName, htmlId, htmlPlaceholder, htmlAriaLabel,
                node.hint, node.idEntry, node.contentDescription?.toString(),
            ).joinToString(" ").lowercase()
            val nonLoginInput = listOf(
                "message", "chat", "comment", "search", "note",
                "tin nhắn", "nhắn tin", "bình luận", "tìm kiếm",
                "ghi chú", "soạn", "reply", "trả lời",
            ).any { labelHaystack.contains(it) }
            val matched = MatchedNode(
                id = autofillId,
                kind = kind,
                currentValue = node.autofillValue?.textValue?.toString()
                    ?: node.text?.toString(),
                order = out.size + candidates.size,
                isFocused = node.isFocused,
                visibility = node.visibility,
                left = node.left,
                top = node.top,
                width = node.width,
                height = node.height,
                className = node.className,
                inputType = node.inputType,
                idEntry = node.idEntry,
                strongUsernameSignal = strongUsernameSignal,
                nonLoginInput = nonLoginInput,
                webDomain = currentWebDomain,
                webScheme = currentWebScheme,
            )
            // Only real input nodes may become login fields. Labels,
            // containers and buttons can carry "login"/"account" in
            // their ids or descriptions and previously classified as
            // username fields, triggering suggestions in chat/text
            // screens that merely mention accounts.
            val htmlTag = node.htmlInfo?.tag?.lowercase()
            val inputClass = node.inputType and 0x0F
            val isInputNode = htmlTag == "input" || htmlTag == "textarea" ||
                node.autofillType == 1 ||
                inputClass == 0x01 || inputClass == 0x02 || inputClass == 0x03 ||
                node.className?.contains("EditText") == true ||
                node.className?.contains("TextField") == true
            if (node.isFocused) focusedNodes.add(matched)
            if (!isInputNode) {
                // Focused non-input still recorded above so the caller
                // can suppress; never a fillable field itself.
            } else if (kind != AutofillFieldKind.NONE) {
                out.add(matched)
            } else if (isPairingCandidate(node, htmlType, htmlName,
                    htmlId, htmlPlaceholder, htmlAriaLabel)
            ) {
                candidates.add(matched)
            }
        }
        for (i in 0 until node.childCount) {
            traverse(
                node.getChildAt(i),
                out,
                candidates,
                focusedNodes,
                currentWebDomain,
                currentWebScheme,
                onWebDomain,
            )
        }
    }

    /** Unclassified plain text inputs eligible for pairing. */
    private fun isPairingCandidate(
        node: AssistStructure.ViewNode, htmlType: String?,
        htmlName: String?, htmlId: String?,
        htmlPlaceholder: String?, htmlAriaLabel: String?,
    ): Boolean {
        val tag = node.htmlInfo?.tag?.lowercase()
        val type = htmlType?.lowercase()
        val webText = tag == "input" && (type == null ||
            type in setOf("text", "email", "tel", "number"))
        // Native text inputs are not always EditText: Compose and
        // Flutter fields report generic view classes, so also accept
        // a text autofill type (View.AUTOFILL_TYPE_TEXT = 1) or a
        // text-field class name. This only feeds the bounded pairing
        // fallback (username inference beside a real password field,
        // exact package/domain match still required to fill).
        val nativeText = tag == null &&
            ((node.className?.contains("EditText") == true) ||
                (node.className?.contains("TextField") == true) ||
                (node.inputType and 0x0F) == 0x01 ||
                node.autofillType == 1)
        if (!webText && !nativeText) return false
        val label = listOfNotNull(htmlName, htmlId, htmlPlaceholder,
            htmlAriaLabel, node.hint, node.idEntry)
            .joinToString(" ").lowercase()
        return listOf("search", "coupon", "promo", "quantity",
            "amount", "address", "phone", "captcha",
            "message", "chat", "comment", "note", "reply",
            "tìm kiếm", "địa chỉ", "số điện thoại",
            "tin nhắn", "bình luận", "ghi chú", "trả lời")
            .none { label.contains(it) }
    }

    companion object {
        private val browserAllowlistLock = Any()

        @Volatile
        private var cachedBrowserAllowlist: Map<String, Set<String>>? = null

        const val PREFS_NAME = "openvault_native_prefs"
        private const val MAX_DATASETS = 20

        // Strictly in-RAM autofill snapshots; never persisted as plaintext to SharedPreferences.
        @Volatile
        var ramAutofillSnapshotJson: String = "[]"

        /** True only while Flutter reports the vault unlocked;
         * distinguishes locked from unlocked-but-empty. */
        @Volatile
        var ramVaultUnlocked: Boolean = false

        @Volatile
        var ramPendingAutofillSaveJson: String? = null

        /** Diagnostic only (count, never contents) for the status channel. */
        fun ramAutofillSnapshotEntryCount(): Int =
            AutofillSnapshot.parse(ramAutofillSnapshotJson).size

        /** One in-flight dataset-authentication request. RAM only,
         * short-lived, holds field ids (no credential values). */
        data class PendingAuth(
            val token: String,
            val usernameId: AutofillId?,
            val passwordIds: List<AutofillId>,
            val host: String,
            val targetPackage: String,
            val createdAtMs: Long,
        )

        /** In-flight picker authentications by token (RAM only). */
        val pendingAuths: MutableMap<String, PendingAuth> =
            java.util.Collections.synchronizedMap(
                java.util.LinkedHashMap<String, PendingAuth>(),
            )

        /**
         * Builds the authentication-result dataset for [itemId]
         * (empty = the single native match, if exactly one), or
         * null to fail closed / let the picker decide. Verifies the
         * vault is unlocked and the entry really matches this
         * host/package; never fills a lookalike or stale request.
         * Consumes the pending request only on success.
         */
        @Suppress("DEPRECATION")
        fun buildAuthResultDataset(
            context: Context,
            token: String,
            itemId: String,
        ): Dataset? {
            // Reason-coded log only: never host, username or values.
            fun fail(reason: String): Dataset? {
                Log.i("OpenVaultAutofill", "auth result ok=false reason=$reason")
                return null
            }
            val pending = pendingAuths[token] ?: return fail("no_pending")
            if (!ramVaultUnlocked) return fail("locked")
            if (System.currentTimeMillis() - pending.createdAtMs > 5 * 60_000) {
                pendingAuths.remove(token)
                return fail("expired")
            }
            val allEntries = AutofillSnapshot.parse(ramAutofillSnapshotJson)
                .filter { it.username.isNotEmpty() || it.password.isNotEmpty() }
            val matchedEntries = allEntries.filter {
                AutofillSnapshot.matches(it, pending.host, pending.targetPackage)
            }
            val entry = if (itemId.isEmpty()) {
                matchedEntries.singleOrNull() ?: return fail("no_single_match")
            } else {
                // Explicit picker choice: the user just selected (and
                // linked) this login for this app/domain. The RAM
                // snapshot may lag the link write, so do not re-require
                // a match for an explicit id. Token + unlocked +
                // short expiry above still gate this path.
                allEntries.firstOrNull { it.id == itemId }
                    ?: return fail("entry_missing")
            }
            val views = RemoteViews(
                context.packageName, R.layout.autofill_dataset,
            ).apply {
                setTextViewText(
                    R.id.dataset_title,
                    entry.title.ifEmpty {
                        entry.domains.firstOrNull() ?: "OpenVault Login"
                    },
                )
                setTextViewText(R.id.dataset_subtitle, entry.username)
                setImageViewResource(R.id.dataset_icon, R.mipmap.ic_launcher)
            }
            val builder = Dataset.Builder(views)
            var filled = false
            if (pending.usernameId != null && entry.username.isNotEmpty()) {
                builder.setValue(
                    pending.usernameId, AutofillValue.forText(entry.username),
                )
                filled = true
            }
            if (entry.password.isNotEmpty()) {
                for (id in pending.passwordIds) {
                    builder.setValue(id, AutofillValue.forText(entry.password))
                    filled = true
                }
            }
            if (!filled) return fail("no_fillable_value")
            pendingAuths.remove(token)
            Log.i("OpenVaultAutofill", "auth result ok=true")
            return builder.build()
        }
    }

}
