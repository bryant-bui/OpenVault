package io.openvault.app

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.system.Os
import android.system.OsConstants
import android.view.View
import android.view.WindowManager
import android.view.autofill.AutofillManager
import android.Manifest
import android.app.Activity
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivityLaunchConfigs
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import io.openvault.app.autofill.AutofillSnapshot
import io.openvault.app.autofill.OpenVaultAutofillService
import io.openvault.app.passkey.OpenVaultCredentialProviderService
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import io.openvault.app.security.BiometricCryptoGate
import io.openvault.app.security.ClipboardClearReceiver
import io.openvault.app.security.WatchtowerScanWorker
import io.openvault.app.share.DocumentExport
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.lang.ref.WeakReference
import java.util.Calendar
import java.util.concurrent.TimeUnit

open class MainActivity : FlutterFragmentActivity() {

    private var nativeChannel: MethodChannel? = null
    private var pendingRoute: String? = null

    // Held while the POST_NOTIFICATIONS system dialog is up; completed
    // from onRequestPermissionsResult with the user's actual answer.
    private var pendingNotificationResult: MethodChannel.Result? = null

    // Cached engine: system-launched flows finish this activity to
    // return to the calling app, but Dart (unlocked vault, snapshot
    // sync, Credential Manager persistence) must stay alive.
    //
    // getCachedEngineId() is load-bearing, not provideFlutterEngine():
    // FlutterFragmentActivity only honours shouldDestroyEngineWithHost
    // on the cached-engine path. The provideFlutterEngine path builds
    // a NewEngine fragment with destroyEngineWithFragment=true, so
    // finishing an external unlock/picker activity destroyed the
    // shared engine while the cache kept handing the dead engine to
    // the next MainActivity ("FlutterJNI is not attached to native"
    // crash in FlutterView.onSizeChanged on passkeys.io confirm).
    override fun getCachedEngineId(): String = ENGINE_ID

    override fun shouldDestroyEngineWithHost(): Boolean = false

    private fun ensureCachedEngine() {
        val cache = FlutterEngineCache.getInstance()
        val cached = cache.get(ENGINE_ID)
        if (cached != null && cached.dartExecutor.isExecutingDart) return
        if (cached != null) {
            // Stale/destroyed engine left in the cache: never hand it
            // to a FlutterView again.
            cache.remove(ENGINE_ID)
            runCatching { cached.destroy() }
        }
        val engine = FlutterEngine(applicationContext)
        engine.dartExecutor.executeDartEntrypoint(
            io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint.createDefault(),
        )
        cache.put(ENGINE_ID, engine)
    }

    // Routes arrive via the OV_ROUTE extra only. Never let an intent
    // data URI become a Flutter deep link: go_router has no route
    // for it and threw GoException "no routes".
    override fun getInitialRoute(): String = "/"

    override fun onCreate(savedInstanceState: Bundle?) {
        // Cached-engine fragment looks the engine up during
        // super.onCreate, and configureFlutterEngine (which pushes
        // the pending route into already-running Dart) also runs
        // there: both must be ready before super.
        ensureCachedEngine()
        pendingRoute = routeFromIntent(intent)
        trackAuthActivity(pendingRoute)
        super.onCreate(savedInstanceState)
        // A password manager must never autofill itself: without this,
        // tapping a text field (e.g. vault search, whose hint mentions
        // passwords) invokes our own AutofillService against the Flutter
        // view tree and can kill the process.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            window.decorView.importantForAutofill =
                View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
        }
        applyPersistedFlagSecure()
    }

    override fun onNewIntent(intent: Intent) {
        // Strip any data URI before Flutter sees the intent (see
        // getInitialRoute): it would be pushed as a deep link.
        val clean = Intent(intent).apply { data = null }
        super.onNewIntent(clean)
        setIntent(clean)
        val route = routeFromIntent(clean) ?: return
        trackAuthActivity(route)
        // Engine/Dart already running: navigate now. Cold start is
        // handled by Dart consuming pendingRoute at startup.
        val channel = nativeChannel
        if (channel != null) {
            channel.invokeMethod("openRoute", mapOf("route" to route))
        } else {
            pendingRoute = route
        }
    }

    /** Autofill/passkey route extra. Legacy quick-unlock intents
     * (route or flag, from already-issued PendingIntents) map to
     * the system-auth gate; the quick-unlock page no longer exists. */
    protected fun routeFromIntent(intent: Intent?): String? {
        if (this !is ExternalAuthActivity) return null
        val route = intent?.getStringExtra(EXTRA_OV_ROUTE)
        if (!route.isNullOrEmpty()) {
            if (route == "/autofill/unlock" ||
                route.startsWith("/autofill/unlock?")
            ) {
                val query = route.substringAfter('?', "")
                return "/autofill/auth?origin=credential&external=1" +
                    if (query.isEmpty()) "" else "&$query"
            }
            return route
        }
        if (intent?.getBooleanExtra("autofill_unlock_request", false) == true) {
            return "/autofill/auth?origin=credential&external=1"
        }
        return null
    }

    /**
     * Two MainActivity instances can share the cached engine: the
     * normal launcher one and the dataset-authentication one Android
     * starts in the calling app's task. The MethodChannel handler is
     * registered by whichever instance configured the engine last,
     * so completeAutofillAuth must not blindly setResult/finish on
     * `this` — that finished the wrong activity, consumed the token
     * and the calling field was never filled. Track the instance
     * that was actually launched with an auth token and return the
     * result on that one.
     */
    private fun trackAuthActivity(route: String?) {
        val token = AutofillSnapshot.extractRouteToken(route)
        if (this is ExternalAuthActivity &&
            !token.isNullOrEmpty() &&
            OpenVaultAutofillService.pendingAuths.containsKey(token)
        ) {
            synchronized(authActivitiesByToken) {
                authActivitiesByToken[token] = WeakReference(this)
            }
        }
        // Credential-unlock / save / phishing flows carry no token.
        // Track the latest external instance separately so
        // finishExternalAuth cannot finish a stale dataset-auth
        // activity instead of the activity Credential Manager is waiting on.
        if (route != null && route.contains("external=1") &&
            this is ExternalAuthActivity
        ) {
            externalAuthActivityRef = WeakReference(this)
        }
    }

    private fun externalTargetActivity(): MainActivity? {
        val external = externalAuthActivityRef?.get()
        if (external != null && !external.isFinishing &&
            !external.isDestroyed
        ) {
            return external
        }
        val current = currentActivityRef?.get()
        return current?.takeIf {
            it is ExternalAuthActivity && !it.isFinishing && !it.isDestroyed
        }
    }

    private fun authTargetActivityForToken(token: String): MainActivity? {
        if (token.isEmpty()) return null
        val bound = synchronized(authActivitiesByToken) {
            authActivitiesByToken.remove(token)?.get()
        }
        if (bound == null || bound.isFinishing || bound.isDestroyed) {
            return null
        }
        if (bound !is ExternalAuthActivity) return null
        val intentToken = AutofillSnapshot.extractRouteToken(bound.intent?.getStringExtra(EXTRA_OV_ROUTE))
        return if (intentToken == token) bound else null
    }

    override fun onDestroy() {
        synchronized(authActivitiesByToken) {
            authActivitiesByToken.entries.removeAll { (_, ref) ->
                val target = ref.get()
                target == null || target === this
            }
        }
        if (externalAuthActivityRef?.get() === this) {
            externalAuthActivityRef = null
        }
        if (currentActivityRef?.get() === this) currentActivityRef = null
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        currentActivityRef = WeakReference(this)
        // If a clipboard auto-clear came due while its alarm was
        // missed (reboot, force-stop, OEM deferral), wipe it now
        // that the app is foreground; re-arms the alarm otherwise.
        ClipboardClearReceiver.onAppResumed(applicationContext)
        // Re-apply on every resume: some OEMs/biometric prompts drop the
        // flag, and recents thumbnails must stay protected.
        applyPersistedFlagSecure()
    }

    private fun applyPersistedFlagSecure() {
        val allowScreenshots = getSharedPreferences(
            "FlutterSharedPreferences",
            Context.MODE_PRIVATE,
        ).getBoolean("flutter.ov_allow_screenshots", false)
        if (allowScreenshots) {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // CredentialResultActivity reaches Dart persistence (vault
        // repository) through this cached engine; without it a
        // passkey could not be saved before being returned.
        FlutterEngineCache.getInstance().put(ENGINE_ID, flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        )
        nativeChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setFlagSecure" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    // Persist synchronously so onResume/cold start cannot
                    // revert the toggle before Dart finishes saving.
                    getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        .edit()
                        .putBoolean("flutter.ov_allow_screenshots", !enabled)
                        .commit()
                    if (enabled) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(true)
                }

                "setWatchtowerWeeklyScan" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    setWatchtowerWeeklyScan(enabled)
                    result.success(true)
                }

                "copySensitive" -> {
                    val label = call.argument<String>("label") ?: "OpenVault Secret"
                    val value = call.argument<String>("value") ?: ""
                    val seconds = call.argument<Int>("seconds") ?: 30
                    val notifyOnClear =
                        call.argument<Boolean>("notifyOnClear") ?: false
                    ClipboardClearReceiver.copySensitiveWithTimeout(
                        context = applicationContext,
                        label = label,
                        secret = value,
                        timeoutSeconds = seconds,
                        notifyOnClear = notifyOnClear,
                    )
                    result.success(true)
                }

                "cancelClipboardClear" -> {
                    ClipboardClearReceiver.cancelScheduledClear(applicationContext)
                    result.success(true)
                }

                // Immediate native wipe (clearPrimaryClip + cancel
                // alarm/notification). With onlyIfValue, skips when a
                // readable newer clip has replaced the secret.
                "clearClipboardNow" -> {
                    val onlyIfValue = call.argument<String>("onlyIfValue")
                    result.success(
                        ClipboardClearReceiver.clearNowForValue(
                            applicationContext,
                            onlyIfValue,
                        ),
                    )
                }

                "areNotificationsEnabled" -> result.success(
                    NotificationManagerCompat.from(this)
                        .areNotificationsEnabled(),
                )

                // Android 13+ runtime permission for clipboard-clear /
                // reminder notifications. Completes with the system
                // dialog's actual answer: "granted", "denied" (can
                // ask again), "permanentlyDenied" (Android will not
                // show the dialog again; Dart guides to Settings),
                // or "disabled" (permission held / pre-13, but
                // notifications switched off for the app).
                "requestNotificationPermission" -> {
                    val notificationsOn = NotificationManagerCompat.from(this)
                        .areNotificationsEnabled()
                    val needsRequest =
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS,
                            ) != PackageManager.PERMISSION_GRANTED
                    when {
                        notificationsOn -> result.success("granted")
                        !needsRequest -> result.success("disabled")
                        else -> {
                            // A second tap while the dialog is up must
                            // not leak the first Dart future.
                            pendingNotificationResult?.success("denied")
                            pendingNotificationResult = result
                            requestPermissions(
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQUEST_POST_NOTIFICATIONS,
                            )
                        }
                    }
                }

                // App notification settings page, for the
                // permanently-denied / disabled case above.
                "openNotificationSettings" -> {
                    val ok = tryStartSettingsIntent(
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                    ) || tryStartSettingsIntent(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"),
                        ),
                    )
                    result.success(ok)
                }

                "getDeviceName" -> {
                    val manufacturer = Build.MANUFACTURER?.trim().orEmpty()
                    val model = Build.MODEL?.trim().orEmpty()
                    val name = when {
                        model.isEmpty() -> manufacturer
                        manufacturer.isEmpty() ||
                            model.startsWith(manufacturer, ignoreCase = true) -> model
                        else -> "$manufacturer $model"
                    }
                    result.success(name.ifEmpty { null })
                }

                "vibrate" -> {
                    val ms = (call.argument<Int>("milliseconds") ?: 30)
                        .coerceIn(5, 200).toLong()
                    runCatching {
                        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE)
                                as? VibratorManager)?.defaultVibrator
                        } else {
                            @Suppress("DEPRECATION")
                            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            vibrator?.vibrate(
                                VibrationEffect.createOneShot(
                                    ms,
                                    VibrationEffect.DEFAULT_AMPLITUDE,
                                ),
                            )
                        } else {
                            @Suppress("DEPRECATION")
                            vibrator?.vibrate(ms)
                        }
                    }
                    result.success(true)
                }

                "setAppIcon" -> {
                    val iconId = call.argument<String>("iconId") ?: "classic_royal"
                    result.success(switchLauncherAlias(iconId))
                }

                // True only when OpenVault itself is the enabled autofill
                // service for the current user (not just any provider).
                "isAutofillEnabled" -> result.success(isOwnAutofillServiceEnabled())

                // Tri-state: true/false on API 35+, null = unknown on
                // older Android (the platform check may throw there).
                "isCredentialProviderEnabled" ->
                    result.success(isCredentialProviderEnabledOrNull())

                "getNativeAutofillStatus" -> result.success(nativeAutofillStatus())

                "openAutofillSettings" -> {
                    // ACTION_REQUEST_SET_AUTOFILL_SERVICE + package: URI
                    // deep-links to "choose OpenVault as autofill service".
                    // Some OEM builds do not resolve it; fall back to the
                    // top-level Settings screen rather than failing silently.
                    val ok = tryStartSettingsIntent(
                        Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE).apply {
                            data = Uri.parse("package:$packageName")
                        },
                    ) || tryStartSettingsIntent(Intent(Settings.ACTION_SETTINGS))
                    result.success(ok)
                }

                "openCredentialProviderSettings" -> {
                    // Settings.ACTION_CREDENTIAL_PROVIDER (constant added
                    // in API 35, action honoured by some Android 14 OEM
                    // builds) opens the Credential Manager provider picker.
                    // Fallbacks, in order: autofill-service picker (the
                    // preferred credential provider is also enabled for
                    // autofill), then top-level Settings. Returns true if
                    // any screen opened; use getNativeAutofillStatus to
                    // tell the user what is actually enabled afterwards.
                    var ok = false
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        ok = tryStartSettingsIntent(
                            Intent(ACTION_CREDENTIAL_PROVIDER).apply {
                                data = Uri.parse("package:$packageName")
                            },
                        )
                    }
                    if (!ok) {
                        ok = tryStartSettingsIntent(
                            Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE).apply {
                                data = Uri.parse("package:$packageName")
                            },
                        )
                    }
                    if (!ok) ok = tryStartSettingsIntent(Intent(Settings.ACTION_SETTINGS))
                    result.success(ok)
                }

                "syncAutofillSnapshot" -> {
                    val entriesJson = call.argument<String>("entriesJson") ?: "[]"
                    val antiPhishing = call.argument<Boolean>("antiPhishingEnabled") ?: true
                    val neverSave = call.argument<List<String>>("neverSaveDomains") ?: emptyList()
                    OpenVaultAutofillService.ramAutofillSnapshotJson = entriesJson
                    OpenVaultAutofillService.ramVaultUnlocked =
                        call.argument<Boolean>("vaultUnlocked") ?: true
                    getSharedPreferences(OpenVaultAutofillService.PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .remove("autofill_snapshot")
                        .remove("pending_autofill_save")
                        .putBoolean("anti_phishing_enabled", antiPhishing)
                        .putStringSet("never_save_domains", neverSave.toSet())
                        .apply()
                    result.success(true)
                }

                "consumePendingAutofillSave" -> {
                    val pending = OpenVaultAutofillService.ramPendingAutofillSaveJson
                    OpenVaultAutofillService.ramPendingAutofillSaveJson = null
                    getSharedPreferences(OpenVaultAutofillService.PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .remove("pending_autofill_save")
                        .apply()
                    result.success(pending)
                }

                "hasPendingAutofillSave" -> result.success(
                    OpenVaultAutofillService.ramPendingAutofillSaveJson != null,
                )

                "peekPendingAutofillSave" -> result.success(
                    OpenVaultAutofillService.ramPendingAutofillSaveJson,
                )

                // Dataset-authentication completion: return the
                // filled dataset to Android and finish, so the
                // calling app is filled directly after unlock/pick.
                "completeAutofillAuth" -> {
                    val token = call.argument<String>("token") ?: ""
                    val itemId = call.argument<String>("itemId") ?: ""
                    val target = authTargetActivityForToken(token)
                    if (target == null) {
                        result.success(false)
                    } else {
                        val dataset = OpenVaultAutofillService
                            .buildAuthResultDataset(target, token, itemId)
                        if (dataset == null) {
                            result.success(false)
                        } else {
                            val data = Intent().putExtra(
                                AutofillManager.EXTRA_AUTHENTICATION_RESULT,
                                dataset,
                            )
                            target.setResult(Activity.RESULT_OK, data)
                            result.success(true)
                            target.finish()
                        }
                    }
                }

                // System-launched flow done: return to the calling
                // app. For a Credential Manager authentication
                // action, RESULT_OK alone is not enough: the result
                // intent must carry a fresh BeginGetCredentialResponse
                // built from the original request now that the vault
                // is unlocked, otherwise the selector keeps showing
                // the locked "Unlock OpenVault" action (the
                // fingerprint loop). unlockResultIntent returns null
                // for non-Credential-Manager flows (save, phishing,
                // unlock launched by CredentialResultActivity).
                "finishExternalAuth" -> {
                    val success = call.argument<Boolean>("success") ?: false
                    val target = externalTargetActivity()
                        ?: (this as? ExternalAuthActivity)
                    if (target == null) {
                        result.success(false)
                    } else {
                        val credentialResult = if (
                            success &&
                            Build.VERSION.SDK_INT >=
                                Build.VERSION_CODES.UPSIDE_DOWN_CAKE
                        ) {
                            runCatching {
                                OpenVaultCredentialProviderService
                                    .unlockResultIntent(target)
                            }.getOrNull()
                        } else {
                            null
                        }
                        if (credentialResult != null) {
                            target.setResult(
                                Activity.RESULT_OK,
                                credentialResult,
                            )
                        } else {
                            target.setResult(
                                if (success) Activity.RESULT_OK
                                else Activity.RESULT_CANCELED,
                            )
                        }
                        result.success(true)
                        target.finish()
                    }
                }

                "consumePendingRoute" -> {
                    val route = pendingRoute
                    pendingRoute = null
                    result.success(route)
                }

                // Render one decrypted PDF page in RAM for the
                // Vault+ viewer. Bytes arrive over the channel, are
                // rendered from an anonymous memfd (never a temp
                // file), and the channel copy is wiped afterwards.
                "renderPdfPage" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val page = call.argument<Int>("page") ?: 0
                    val targetWidth = call.argument<Int>("targetWidth") ?: 1600
                    if (bytes == null || bytes.isEmpty()) {
                        result.error("pdf_invalid", null, null)
                    } else {
                        Thread {
                            try {
                                val rendered = renderPdfPage(bytes, page, targetWidth)
                                runOnUiThread { result.success(rendered) }
                            } catch (e: PdfRenderException) {
                                runOnUiThread { result.error(e.code, null, null) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("pdf_render_failed", e.message, null)
                                }
                            } finally {
                                bytes.fill(0)
                            }
                        }.start()
                    }
                }

                // Vault+ Share: decrypted bytes go to a RAM-only
                // token ContentProvider (no temp file); the channel
                // copy is wiped once native has its own copy.
                "shareDocument" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    try {
                        result.success(
                            DocumentExport.share(
                                this,
                                bytes,
                                call.argument<String>("fileName"),
                                call.argument<String>("mimeType"),
                            ),
                        )
                    } finally {
                        bytes?.fill(0)
                    }
                }

                // Vault+ Print: validation (PDF count/password,
                // image decode) off the UI thread; the adapter owns
                // a copy and zeroes it in onFinish. The channel
                // copy is wiped here; fileName is not forwarded so
                // the title never reaches the print spooler.
                "printDocument" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val mimeType = call.argument<String>("mimeType")
                    val kind = call.argument<String>("kind")
                    Thread {
                        try {
                            DocumentExport.print(
                                this,
                                bytes,
                                mimeType,
                                kind,
                            ) { code ->
                                runOnUiThread { result.success(code) }
                            }
                        } finally {
                            bytes?.fill(0)
                        }
                    }.start()
                }

                // Vault+ lock/sign-out: zero the RAM share slot,
                // revoke its grant, zero any held print adapter.
                "clearDocumentExport" -> {
                    DocumentExport.clearAll(applicationContext)
                    result.success(true)
                }

                // Fingerprint only (Bùi 2026-12-19): BIOMETRIC_STRONG
                // excludes face unlock (weak/Class 2 on Samsung);
                // no device-credential fallback in this prompt.
                "authenticateFingerprint" -> {
                    val title = call.argument<String>("title")
                        ?: "Quét vân tay để mở kho"
                    authenticateFingerprint(title, result)
                }

                "resetBiometricCryptoGate" -> {
                    BiometricCryptoGate.reset()
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
        // Cached-engine relaunch: Dart is already running and will
        // not consume the pending route again, so push it now. On a
        // cold start Dart has no handler yet; the invoke fails and
        // Dart consumes pendingRoute itself at startup.
        val route = pendingRoute
        if (route != null) {
            channel.invokeMethod(
                "openRoute",
                mapOf("route" to route),
                object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        if (result == true) pendingRoute = null
                    }
                    override fun error(
                        code: String, message: String?, details: Any?,
                    ) = Unit
                    override fun notImplemented() = Unit
                },
            )
        }
    }

    /**
     * Weekly Sunday 09:00 Watchtower scan. WorkManager periodic work
     * is inexact (flex window + Doze), and the worker only marks the
     * scan due: the vault is locked/encrypted in the background, so
     * the scan itself runs next time Watchtower opens while unlocked.
     */
    /**
     * Fingerprint-only authentication. Allowed authenticators are
     * BIOMETRIC_STRONG only: on Samsung devices face unlock is
     * weak (Class 2) so it can never satisfy this prompt, and no
     * PIN/pattern fallback is offered here (master password in
     * the app remains the fallback). Fails closed: any error,
     * cancel, or missing strong biometric returns false.
     */
    private fun authenticateFingerprint(
        title: String,
        result: MethodChannel.Result,
    ) {
        val strong = BiometricManager.Authenticators.BIOMETRIC_STRONG
        val can = BiometricManager.from(this).canAuthenticate(strong)
        if (can != BiometricManager.BIOMETRIC_SUCCESS) {
            result.success(false)
            return
        }
        var replied = false
        fun reply(value: Boolean) {
            if (!replied) {
                replied = true
                result.success(value)
            }
        }
        val prompt = BiometricPrompt(
            this,
            ContextCompat.getMainExecutor(this),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(
                    authResult: BiometricPrompt.AuthenticationResult,
                ) = reply(
                    BiometricCryptoGate.verify(
                        authResult.cryptoObject?.cipher,
                    ),
                )

                override fun onAuthenticationError(
                    errorCode: Int,
                    errString: CharSequence,
                ) = reply(false)
                // onAuthenticationFailed: wrong finger, prompt stays
                // open for another try; do not reply yet.
            },
        )
        val cipher = BiometricCryptoGate.newCipher()
        if (cipher == null) {
            result.success(false)
            return
        }
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setAllowedAuthenticators(strong)
            .setNegativeButtonText("H\u1ee7y")
            .build()
        prompt.authenticate(info, BiometricPrompt.CryptoObject(cipher))
    }

    private fun setWatchtowerWeeklyScan(enabled: Boolean) {
        val workManager = WorkManager.getInstance(applicationContext)
        if (!enabled) {
            workManager.cancelUniqueWork(WatchtowerScanWorker.UNIQUE_WORK_NAME)
            return
        }
        val now = Calendar.getInstance()
        val nextSunday = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 9)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            // Calendar.SUNDAY = 1; days until the coming Sunday.
            val today = get(Calendar.DAY_OF_WEEK)
            var add = (Calendar.SUNDAY - today + 7) % 7
            if (add == 0 && timeInMillis <= now.timeInMillis) add = 7
            add(Calendar.DAY_OF_YEAR, add)
        }
        val initialDelayMs = nextSunday.timeInMillis - now.timeInMillis
        val request = PeriodicWorkRequestBuilder<WatchtowerScanWorker>(
            7, TimeUnit.DAYS,
            12, TimeUnit.HOURS,
        ).setInitialDelay(initialDelayMs, TimeUnit.MILLISECONDS).build()
        workManager.enqueueUniquePeriodicWork(
            WatchtowerScanWorker.UNIQUE_WORK_NAME,
            ExistingPeriodicWorkPolicy.UPDATE,
            request,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_POST_NOTIFICATIONS) return
        val pending = pendingNotificationResult ?: return
        pendingNotificationResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pending.success(
            when {
                granted &&
                    NotificationManagerCompat.from(this)
                        .areNotificationsEnabled() -> "granted"
                granted -> "disabled"
                shouldShowRequestPermissionRationale(
                    Manifest.permission.POST_NOTIFICATIONS,
                ) -> "denied"
                else -> "permanentlyDenied"
            },
        )
    }

    private fun tryStartSettingsIntent(intent: Intent): Boolean =
        runCatching { startActivity(intent) }.isSuccess

    private fun isOwnAutofillServiceEnabled(): Boolean = runCatching {
        val afm = getSystemService(AutofillManager::class.java) ?: return false
        if (!afm.isEnabled) return false
        // hasEnabledAutofillServices() already means "the calling app's
        // service is enabled"; the component check (API 28+, our minSdk)
        // makes the own-service semantics explicit and OEM-proof.
        val enabled = afm.autofillServiceComponentName
        afm.hasEnabledAutofillServices() ||
            (enabled != null && enabled.packageName == packageName)
    }.getOrDefault(false)

    /**
     * Null = unknown. CredentialManager.isEnabledCredentialProviderService
     * exists since API 34 but Google documents it as unreliable / possibly
     * throwing below API 35, so only trust it on API 35+.
     */
    private fun isCredentialProviderEnabledOrNull(): Boolean? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.VANILLA_ICE_CREAM) return null
        // Reflection on purpose: android.credentials.CredentialManager
        // does not exist below API 34 and minSdk is 28, so a direct class
        // reference risks lint NewApi / class-verification failures.
        return runCatching {
            // Context.CREDENTIAL_SERVICE value (constant is API 34+).
            val cm = getSystemService("credential") ?: return null
            val method = cm.javaClass.getMethod(
                "isEnabledCredentialProviderService",
                ComponentName::class.java,
            )
            method.invoke(
                cm,
                ComponentName(packageName, CREDENTIAL_PROVIDER_SERVICE_CLASS),
            ) as? Boolean
        }.getOrNull()
    }

    private fun nativeAutofillStatus(): Map<String, Any?> {
        val afm = runCatching { getSystemService(AutofillManager::class.java) }.getOrNull()
        return mapOf(
            "sdkInt" to Build.VERSION.SDK_INT,
            "autofillSupported" to (afm?.isAutofillSupported == true),
            "autofillEnabledForUser" to (afm?.isEnabled == true),
            "isOwnAutofillServiceEnabled" to isOwnAutofillServiceEnabled(),
            "credentialProviderSupported" to (
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
                    packageManager.hasSystemFeature(FEATURE_CREDENTIALS)
                ),
            // Boolean?, null = unknown on API < 35.
            "isCredentialProviderEnabled" to isCredentialProviderEnabledOrNull(),
            // Passwords and passkeys (web origins) are served for
            // real through Credential Manager from the in-RAM
            // snapshot; native-app passkeys still need Digital
            // Asset Links verification.
            "passwordCredentialProviderImplemented" to true,
            "passkeyProviderImplemented" to true,
            "autofillSnapshotEntryCount" to
                OpenVaultAutofillService.ramAutofillSnapshotEntryCount(),
        )
    }

    /**
     * Switches the launcher entry to the alias for [iconId]. Each alias
     * carries its own icon artwork in the manifest, so enabling the
     * target is what actually changes the home-screen icon. The target
     * is enabled BEFORE the others are disabled: disabling the current
     * launcher entry first can make some launchers drop the home-screen
     * shortcut and leave the stale icon in place. Returns false instead
     * of throwing so Settings can report the failure honestly.
     */
    private fun switchLauncherAlias(iconId: String): Boolean {
        val targetAlias = when (iconId) {
            "stealth_mono" -> ".LauncherStealthMono"
            "light_white", "aurora_glass" -> ".LauncherAuroraGlass"
            else -> ".LauncherClassicRoyal"
        }
        return try {
            val pm = applicationContext.packageManager
            fun component(alias: String) =
                ComponentName(packageName, "$packageName$alias")
            fun isEffectivelyEnabled(alias: String): Boolean =
                when (pm.getComponentEnabledSetting(component(alias))) {
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
                    // DEFAULT: fall back to the manifest android:enabled
                    // value (classic on, the other two off).
                    else -> alias == ".LauncherClassicRoyal"
                }
            val alreadySwitched = isEffectivelyEnabled(targetAlias) &&
                ALL_ALIASES.all { it == targetAlias || !isEffectivelyEnabled(it) }
            if (!alreadySwitched) {
                pm.setComponentEnabledSetting(
                    component(targetAlias),
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                    PackageManager.DONT_KILL_APP,
                )
                for (alias in ALL_ALIASES) {
                    if (alias == targetAlias) continue
                    pm.setComponentEnabledSetting(
                        component(alias),
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP,
                    )
                }
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private class PdfRenderException(val code: String) : Exception(code)

    /**
     * Renders one page of a decrypted PDF to PNG bytes without ever
     * writing plaintext to disk: the bytes go into an anonymous
     * memfd (RAM-backed, no filesystem entry), PdfRenderer reads
     * from a dup of that fd, and both fds are closed on return.
     * Requires API 30+ for Os.memfd_create; older devices get an
     * honest `pdf_unsupported_api` error instead of a temp file.
     */
    @android.annotation.SuppressLint("NewApi")
    private fun renderPdfPage(
        bytes: ByteArray,
        pageIndex: Int,
        targetWidth: Int,
    ): Map<String, Any> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            throw PdfRenderException("pdf_unsupported_api")
        }
        val fd = Os.memfd_create("ov-pdf", 0)
        try {
            var offset = 0
            while (offset < bytes.size) {
                val written = Os.write(fd, bytes, offset, bytes.size - offset)
                if (written <= 0) throw IOException("memfd write failed")
                offset += written
            }
            Os.lseek(fd, 0, OsConstants.SEEK_SET)
            val pfd = ParcelFileDescriptor.dup(fd)
            val renderer = try {
                PdfRenderer(pfd)
            } catch (e: SecurityException) {
                runCatching { pfd.close() }
                throw PdfRenderException("pdf_password")
            } catch (e: IOException) {
                runCatching { pfd.close() }
                throw PdfRenderException("pdf_invalid")
            }
            renderer.use {
                val pageCount = it.pageCount
                if (pageCount <= 0) throw PdfRenderException("pdf_invalid")
                val page = it.openPage(pageIndex.coerceIn(0, pageCount - 1))
                page.use { p ->
                    var width = targetWidth.coerceIn(320, 2400)
                    var height = (p.height.toFloat() * width / p.width)
                        .toInt().coerceAtLeast(1)
                    if (height > 3600) {
                        width = (width.toFloat() * 3600 / height).toInt()
                        height = 3600
                    }
                    val bitmap = Bitmap.createBitmap(
                        width,
                        height,
                        Bitmap.Config.ARGB_8888,
                    )
                    try {
                        bitmap.eraseColor(Color.WHITE)
                        p.render(
                            bitmap,
                            null,
                            null,
                            PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY,
                        )
                        val out = ByteArrayOutputStream()
                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                        return mapOf(
                            "pageCount" to pageCount,
                            "png" to out.toByteArray(),
                            "width" to width,
                            "height" to height,
                        )
                    } finally {
                        bitmap.recycle()
                    }
                }
            }
        } finally {
            runCatching { Os.close(fd) }
        }
    }

    companion object {
        private val authActivitiesByToken =
            mutableMapOf<String, WeakReference<MainActivity>>()

        @Volatile
        private var currentActivityRef: WeakReference<MainActivity>? = null

        @Volatile
        private var externalAuthActivityRef:
            WeakReference<MainActivity>? = null

        private const val REQUEST_POST_NOTIFICATIONS = 4410
        const val CHANNEL_NAME = "io.openvault.app/native"
        const val ENGINE_ID = "ov_main"
        const val EXTRA_OV_ROUTE = "io.openvault.app.extra.OV_ROUTE" 

        // Settings.ACTION_CREDENTIAL_PROVIDER value; the constant itself
        // only exists on API 35+, the action string works on some API 34.
        private const val ACTION_CREDENTIAL_PROVIDER =
            "android.settings.CREDENTIAL_PROVIDER"

        // PackageManager.FEATURE_CREDENTIALS value (constant is API 34+).
        private const val FEATURE_CREDENTIALS = "android.software.credentials"

        // String form on purpose: referencing the @RequiresApi(34) class
        // literal from minSdk 28 code can trip class verification.
        private const val CREDENTIAL_PROVIDER_SERVICE_CLASS =
            "io.openvault.app.passkey.OpenVaultCredentialProviderService"
        private val ALL_ALIASES = listOf(
            ".LauncherClassicRoyal",
            ".LauncherStealthMono",
            ".LauncherAuroraGlass",
        )
    }
}

/**
 * External autofill/passkey/save entry point: identical Flutter UI
 * and cached engine as [MainActivity], declared separately in the
 * manifest with excludeFromRecents + empty task affinity so system-
 * launched flows (dataset authentication, picker, credential unlock,
 * save form) join the calling app task or a transient task and
 * finish back to the caller, instead of appearing as a second
 * OpenVault app in recents. The launcher [MainActivity] is
 * singleTask, so the app itself always has exactly one task.
 */
class ExternalAuthActivity : MainActivity() {
    // Transparent Flutter surface: with the default opaque mode the
    // cached-engine view painted a full black screen behind the
    // transparent auth scaffold while the fingerprint prompt was up
    // (device video 2026-12-20). Screens that need UI paint their
    // own opaque scaffold over this.
    override fun getBackgroundMode():
        FlutterActivityLaunchConfigs.BackgroundMode =
        FlutterActivityLaunchConfigs.BackgroundMode.transparent

    // Cold start straight into the external route: no splash/logo
    // flash before the fingerprint prompt.
    override fun getInitialRoute(): String =
        routeFromIntent(intent) ?: "/"
}
