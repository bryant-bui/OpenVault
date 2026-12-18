package io.openvault.app

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.view.WindowManager
import android.view.autofill.AutofillManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.openvault.app.autofill.OpenVaultAutofillService
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import io.openvault.app.security.ClipboardClearReceiver
import io.openvault.app.security.WatchtowerScanWorker
import java.util.Calendar
import java.util.concurrent.TimeUnit

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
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

    override fun onResume() {
        super.onResume()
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
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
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
                    ClipboardClearReceiver.copySensitiveWithTimeout(
                        context = applicationContext,
                        label = label,
                        secret = value,
                        timeoutSeconds = seconds,
                    )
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

                else -> result.notImplemented()
            }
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
            // Honest limit: the provider service is registered so the user
            // can enable it, but real FIDO2 create/get signing is not
            // implemented yet; it returns no entries instead of faking one.
            "passkeyProviderImplemented" to false,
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
        private const val CHANNEL_NAME = "io.openvault.app/native"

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
