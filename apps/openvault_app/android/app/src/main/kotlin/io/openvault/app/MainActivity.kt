package io.openvault.app

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.View
import android.view.WindowManager
import android.view.autofill.AutofillManager
import android.Manifest
import android.app.Activity
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import io.openvault.app.autofill.OpenVaultAutofillService
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import io.openvault.app.security.ClipboardClearReceiver
import io.openvault.app.security.WatchtowerScanWorker
import java.lang.ref.WeakReference
import java.util.Calendar
import java.util.concurrent.TimeUnit

class MainActivity : FlutterFragmentActivity() {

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
    private fun routeFromIntent(intent: Intent?): String? {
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
        if (route != null && route.contains("token=")) {
            authActivityRef = WeakReference(this)
        }
    }

    private fun authTargetActivity(): MainActivity? {
        val auth = authActivityRef?.get()
        if (auth != null && !auth.isFinishing && !auth.isDestroyed) {
            return auth
        }
        val current = currentActivityRef?.get()
        return current?.takeIf { !it.isFinishing && !it.isDestroyed }
    }

    override fun onDestroy() {
        if (authActivityRef?.get() === this) authActivityRef = null
        if (currentActivityRef?.get() === this) currentActivityRef = null
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        currentActivityRef = WeakReference(this)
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
                    switchLauncherAlias(iconId)
                    result.success(true)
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
                    // Result must go on the activity Android started
                    // for this authentication, not whichever instance
                    // registered the channel handler. Check it is
                    // alive BEFORE building the dataset, because
                    // building consumes the one-shot token.
                    val target = authTargetActivity()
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
                // app (Credential Manager then re-queries providers
                // after its authentication action).
                "finishExternalAuth" -> {
                    val success = call.argument<Boolean>("success") ?: false
                    val target = authTargetActivity() ?: this
                    target.setResult(
                        if (success) Activity.RESULT_OK
                        else Activity.RESULT_CANCELED,
                    )
                    result.success(true)
                    target.finish()
                }

                "consumePendingRoute" -> {
                    val route = pendingRoute
                    pendingRoute = null
                    result.success(route)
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

    private fun switchLauncherAlias(iconId: String) {
        val targetAlias = when (iconId) {
            "stealth_mono" -> ".LauncherStealthMono"
            "aurora_glass" -> ".LauncherAuroraGlass"
            else -> ".LauncherClassicRoyal"
        }
        val pm = applicationContext.packageManager
        for (alias in ALL_ALIASES) {
            val state = if (alias == targetAlias) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }
            pm.setComponentEnabledSetting(
                ComponentName(packageName, "$packageName$alias"),
                state,
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    companion object {
        @Volatile
        private var authActivityRef: WeakReference<MainActivity>? = null

        @Volatile
        private var currentActivityRef: WeakReference<MainActivity>? = null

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
