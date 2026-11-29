package io.openvault.app.core.security

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PersistableBundle
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.security.MessageDigest

/**
 * Copies secrets with Android 13+ EXTRA_IS_SENSITIVE flag (hides passwords & 2FA codes
 * from keyboard clipboard overlays), broadcasts live countdown warning notifications,
 * and schedules timed auto-clear.
 *
 * Audit M-AN-8 — durable auto-clear:
 * - The old implementation only scheduled the clear with an in-process coroutine, so
 *   killing the app (swipe from recents / crash / reboot) left the secret in the
 *   clipboard indefinitely.
 * - The clear is now ALSO scheduled with AlarmManager (inexact-while-idle, survives
 *   process death) and the pending clear (SHA-256 hash + expiry, NEVER the secret
 *   itself) is persisted in prefs, so an app restart can still clear an expired entry.
 * - The plaintext secret is no longer held in a field: only its SHA-256 hash is kept,
 *   and clearing only happens when the clipboard still contains exactly that secret.
 */
class SensitiveClipboard(
    context: Context,
    private val preferences: AppPreferences,
) {
    private val appContext = context.applicationContext
    private val clipboard =
        appContext.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var clearJob: Job? = null

    private var activeLabel: String? = null
    private var activeSecretHashHex: String? = null
    private var activeTotalSeconds: Int = 0
    private var activeExpiresAtMs: Long = 0L
    private var activeIsSensitive: Boolean = false

    companion object {
        /** SHA-256 hex of a clipboard secret, used only to recognise "still the same secret". */
        fun sha256Hex(text: String): String =
            MessageDigest.getInstance("SHA-256")
                .digest(text.toByteArray(Charsets.UTF_8))
                .joinToString("") { "%02x".format(it) }
    }

    fun copy(label: String, text: String, isSensitive: Boolean = true) {
        val clip = ClipData.newPlainText(label, text)
        if (isSensitive) {
            val extras = PersistableBundle().apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
                } else {
                    putBoolean("android.content.extra.IS_SENSITIVE", true)
                }
            }
            clip.description.extras = extras
        }
        clipboard.setPrimaryClip(clip)

        val settings = preferences.settings.value
        val clearSeconds = settings.clipboardClearSeconds
        val isVi = settings.language.isVietnameseActive()
        clearJob?.cancel()
        cancelAlarmClear()

        activeLabel = label
        activeSecretHashHex = sha256Hex(text)
        activeTotalSeconds = clearSeconds
        activeIsSensitive = isSensitive

        if (isSensitive && clearSeconds > 0) {
            val expiresAtMs = System.currentTimeMillis() + clearSeconds * 1_000L
            activeExpiresAtMs = expiresAtMs
            // Persist the pending clear (hash only) + schedule a process-death-proof alarm.
            preferences.setPendingClipboardClear(activeSecretHashHex!!, expiresAtMs, label)
            scheduleAlarmClear(expiresAtMs)
            if (settings.clipboardNotificationsEnabled) {
                ClipboardNotificationHelper.showCountdownNotification(
                    context = appContext,
                    label = label,
                    expiresAtMs = expiresAtMs,
                    totalSeconds = clearSeconds,
                    isVi = isVi,
                )
            }
            val expectedHash = activeSecretHashHex!!
            clearJob = scope.launch {
                delay(clearSeconds * 1_000L)
                if (!isActive) return@launch

                val cleared = clearClipboardIfHashMatches(expectedHash)
                resetActiveState()
                preferences.clearPendingClipboardClear()
                val currentSettings = preferences.settings.value
                if (cleared && currentSettings.clipboardNotificationsEnabled) {
                    ClipboardNotificationHelper.showClearedConfirmation(
                        context = appContext,
                        label = label,
                        isVi = currentSettings.language.isVietnameseActive(),
                    )
                } else {
                    ClipboardNotificationHelper.cancelNotification(appContext)
                }
            }
        } else {
            activeExpiresAtMs = 0L
            preferences.clearPendingClipboardClear()
            if (settings.clipboardNotificationsEnabled) {
                ClipboardNotificationHelper.showStaticCopiedNotification(
                    context = appContext,
                    label = label,
                    isSensitive = isSensitive,
                    isVi = isVi,
                )
            } else {
                ClipboardNotificationHelper.cancelNotification(appContext)
            }
        }
    }

    fun clearNow(force: Boolean = true) {
        clearJob?.cancel()
        clearJob = null
        cancelAlarmClear()
        val label = activeLabel
        val expectedHash = activeSecretHashHex
        if (force) {
            wipePrimaryClip()
        } else if (expectedHash != null) {
            clearClipboardIfHashMatches(expectedHash)
        }
        resetActiveState()
        preferences.clearPendingClipboardClear()

        val currentSettings = preferences.settings.value
        if (currentSettings.clipboardNotificationsEnabled) {
            ClipboardNotificationHelper.showClearedConfirmation(
                context = appContext,
                label = label,
                isVi = currentSettings.language.isVietnameseActive(),
            )
        } else {
            ClipboardNotificationHelper.cancelNotification(appContext)
        }
    }

    /**
     * Called on app start (and by the alarm receiver): if a persisted pending clear has
     * expired and the clipboard still holds that exact secret, wipe it. Survives process
     * death and reboot (the alarm itself does not survive reboot — this sweep covers that
     * gap on the next launch).
     */
    fun clearExpiredClipboardIfNeeded() {
        val pending = preferences.getPendingClipboardClear() ?: return
        val (hash, expiresAtMs, label) = pending
        if (System.currentTimeMillis() < expiresAtMs) return
        if (clearClipboardIfHashMatches(hash)) {
            resetActiveState()
            val currentSettings = preferences.settings.value
            if (currentSettings.clipboardNotificationsEnabled) {
                ClipboardNotificationHelper.showClearedConfirmation(
                    context = appContext,
                    label = label,
                    isVi = currentSettings.language.isVietnameseActive(),
                )
            } else {
                ClipboardNotificationHelper.cancelNotification(appContext)
            }
        }
        preferences.clearPendingClipboardClear()
    }

    fun refreshActiveNotification() {
        val label = activeLabel ?: return
        val expiresAt = activeExpiresAtMs
        val total = activeTotalSeconds
        val settings = preferences.settings.value
        if (!settings.clipboardNotificationsEnabled) return
        val isVi = settings.language.isVietnameseActive()
        if (activeIsSensitive && total > 0) {
            if (expiresAt > System.currentTimeMillis()) {
                ClipboardNotificationHelper.showCountdownNotification(
                    context = appContext,
                    label = label,
                    expiresAtMs = expiresAt,
                    totalSeconds = total,
                    isVi = isVi,
                )
            }
        } else {
            ClipboardNotificationHelper.showStaticCopiedNotification(
                context = appContext,
                label = label,
                isSensitive = activeIsSensitive,
                isVi = isVi,
            )
        }
    }

    private fun clearClipboardIfHashMatches(expectedHashHex: String): Boolean {
        val current = runCatching {
            clipboard.primaryClip?.getItemAt(0)?.coerceToText(appContext)?.toString()
        }.getOrNull()
        if (current == null || sha256Hex(current) == expectedHashHex) {
            wipePrimaryClip()
            return true
        }
        return false
    }

    private fun wipePrimaryClip() {
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                clipboard.clearPrimaryClip()
            } else {
                clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
            }
        }
    }

    private fun resetActiveState() {
        activeLabel = null
        activeSecretHashHex = null
        activeTotalSeconds = 0
        activeExpiresAtMs = 0L
        activeIsSensitive = false
    }

    // --- Durable clear via AlarmManager (survives process death) ---

    private fun alarmPendingIntent(): PendingIntent {
        val intent = Intent(appContext, ClipboardClearReceiver::class.java).apply {
            action = ClipboardNotificationHelper.ACTION_CLEAR_CLIPBOARD_EXPIRED
        }
        return PendingIntent.getBroadcast(
            appContext,
            ClipboardNotificationHelper.ALARM_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun scheduleAlarmClear(expiresAtMs: Long) {
        runCatching {
            val alarmManager = appContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            // setAndAllowWhileIdle needs no SCHEDULE_EXACT_ALARM permission; the clear may
            // fire a few seconds late in Doze, which is acceptable for a clipboard timer.
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                expiresAtMs,
                alarmPendingIntent(),
            )
        }
    }

    private fun cancelAlarmClear() {
        runCatching {
            val alarmManager = appContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            alarmManager.cancel(alarmPendingIntent())
        }
    }
}
