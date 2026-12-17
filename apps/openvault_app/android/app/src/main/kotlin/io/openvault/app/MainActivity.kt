package io.openvault.app

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import android.view.autofill.AutofillManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.openvault.app.autofill.OpenVaultAutofillService
import io.openvault.app.security.ClipboardClearReceiver

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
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

                "isAutofillEnabled" -> {
                    val afm = getSystemService(AutofillManager::class.java)
                    result.success(afm?.hasEnabledAutofillServices() == true)
                }

                "openAutofillSettings" -> {
                    val intent = Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE).apply {
                        data = Uri.parse("package:$packageName")
                    }
                    val ok = runCatching { startActivity(intent) }.isSuccess
                    result.success(ok)
                }

                "openCredentialProviderSettings" -> {
                    val credIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        Intent("android.settings.CREDENTIAL_PROVIDER").apply {
                            data = Uri.parse("package:$packageName")
                        }
                    } else {
                        null
                    }
                    val fallbackIntent = Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE).apply {
                        data = Uri.parse("package:$packageName")
                    }
                    val ok = (credIntent != null && runCatching { startActivity(credIntent) }.isSuccess) ||
                        runCatching { startActivity(fallbackIntent) }.isSuccess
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
        private val ALL_ALIASES = listOf(
            ".LauncherClassicRoyal",
            ".LauncherStealthMono",
            ".LauncherAuroraGlass",
        )
    }
}
