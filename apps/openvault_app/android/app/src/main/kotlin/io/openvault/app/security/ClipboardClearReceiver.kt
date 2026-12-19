package io.openvault.app.security

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PersistableBundle
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.openvault.app.MainActivity
import java.security.MessageDigest

/**
 * Sensitive-copy auto-clear.
 *
 * Why the old version appeared to do nothing:
 *  - It used AlarmManager.set(RTC, ...): an inexact, non-wakeup alarm
 *    that Doze / Samsung battery management may batch and defer far
 *    past the 30s the UI promised, while the notification removed
 *    itself after timeout+2s, so it looked cleared when it was not.
 *  - Android 10+ blocks clipboard *reads* from the background (only
 *    the focused app / default IME may read), so neither the Dart
 *    timer nor this receiver can verify the clip while backgrounded.
 *    Clipboard *writes* (setPrimaryClip / clearPrimaryClip) are still
 *    allowed without focus on AOSP, so clearing from here works as
 *    long as the alarm actually fires on time.
 *  - The notification had no action and no deleteIntent: tapping
 *    "delete" (swiping it away) did nothing to the clipboard.
 *
 * Fixes: exact allow-while-idle alarm (USE_EXACT_ALARM, with an
 * inexact allow-while-idle fallback), a persisted pending-clear
 * record re-checked on every app resume (covers reboot / force-stop /
 * a missed alarm), a "Clear now" notification action, swipe-to-delete
 * clearing immediately, and a native clearNow for the in-app button
 * (clearPrimaryClip instead of writing an empty clip).
 *
 * Hard limit: no API can purge an OEM keyboard's clipboard *history*
 * (e.g. Samsung Keyboard keeps its own list and may ignore
 * EXTRA_IS_SENSITIVE). We minimise exposure by copying exactly once,
 * flagged sensitive, under a generic label; history entries that an
 * OEM keyboard already saved can only be deleted in that keyboard.
 */
class ClipboardClearReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val source = intent.getStringExtra(EXTRA_SOURCE) ?: SOURCE_TIMEOUT
        val expectedHash = intent.getStringExtra(EXTRA_SECRET_HASH)
            ?: pendingHash(context)
        val notify = intent.getBooleanExtra(EXTRA_NOTIFY, false)
        // A swipe-dismissed notification must not resurrect itself as a
        // "cleared" heads-up; every other path confirms the clear.
        val confirm = notify && source != SOURCE_DELETE
        clearNow(
            context = context,
            expectedHash = expectedHash,
            confirmNotification = confirm,
            source = source,
        )
    }

    internal fun postClearedNotification(context: Context) {
        // Generic copy only: never the item label or secret. Hidden on
        // the lock screen (VISIBILITY_SECRET) regardless of the
        // in-app hide-sensitive setting.
        val vi = isVietnamese(context)
        post(
            context,
            title = if (vi) "Đã xóa" else "Cleared",
            body = if (vi) "Bộ nhớ tạm đã sạch" else "Clipboard is clean",
            timeoutSeconds = 0,
            secretHash = null,
            notifyOnClear = false,
        )
    }

    internal fun postCopiedNotification(
        context: Context,
        timeoutSeconds: Int,
        secretHash: String,
        notifyOnClear: Boolean,
    ) {
        val vi = isVietnamese(context)
        post(
            context,
            title = if (vi) "Đã sao chép" else "Copied",
            body = when {
                timeoutSeconds > 0 && vi -> "Tự xóa sau $timeoutSeconds giây"
                timeoutSeconds > 0 -> "Clears in ${timeoutSeconds}s"
                vi -> "Đã vào bộ nhớ tạm"
                else -> "On your clipboard"
            },
            timeoutSeconds = timeoutSeconds,
            secretHash = secretHash,
            notifyOnClear = notifyOnClear,
        )
    }

    private fun isVietnamese(context: Context): Boolean =
        context.resources.configuration.locales[0].language == "vi"

    /**
     * Short, visual heads-up notification: app icon as the large
     * icon, royal-blue accent, and — while the auto-clear countdown
     * runs — a live countdown chronometer + progress bar so the
     * remaining time is visible at a glance. IMPORTANCE_HIGH on a
     * fresh channel id: the old channel was created at
     * IMPORTANCE_DEFAULT (shade-only, no heads-up peek) and Android
     * never lets an app raise an existing channel's importance, so
     * reusing it would keep the notification invisible on copy.
     *
     * While a clear is pending the notification also carries a
     * "Clear now" action and a deleteIntent, so both the button and
     * swiping the notification away wipe the clip immediately.
     */
    private fun post(
        context: Context,
        title: String,
        body: String,
        timeoutSeconds: Int,
        secretHash: String?,
        notifyOnClear: Boolean,
    ) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE)
            as? NotificationManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.deleteNotificationChannel(OLD_CHANNEL_ID)
            val channel = NotificationChannel(
                CHANNEL_ID,
                if (isVietnamese(context)) "Bộ nhớ tạm" else "Clipboard",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = if (isVietnamese(context)) {
                    "Báo khi sao chép và khi tự xóa dữ liệu nhạy cảm"
                } else {
                    "Copy and auto-clear alerts for sensitive data"
                }
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
        }
        val openApp = PendingIntent.getActivity(
            context,
            REQUEST_OPEN_APP,
            Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentTitle(title)
            .setContentText(body)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setColor(0xFF1A56DB.toInt())
            .setVisibility(NotificationCompat.VISIBILITY_SECRET)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openApp)
        runCatching {
            val large = android.graphics.BitmapFactory.decodeResource(
                context.resources,
                io.openvault.app.R.mipmap.ic_launcher,
            )
            if (large != null) builder.setLargeIcon(large)
        }
        if (timeoutSeconds > 0 && secretHash != null) {
            val clearAt = System.currentTimeMillis() + timeoutSeconds * 1000L
            builder
                .setWhen(clearAt)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setProgress(timeoutSeconds, timeoutSeconds, false)
                // Cleanup only, well after the clear should have fired
                // and replaced this with the "cleared" notification.
                // The old timeout+2s hid the notification while an
                // inexact alarm was still deferred, faking success.
                .setTimeoutAfter((timeoutSeconds + 15) * 1000L)
                .addAction(
                    android.R.drawable.ic_menu_delete,
                    if (isVietnamese(context)) "Xóa ngay" else "Clear now",
                    clearPendingIntent(
                        context, REQUEST_ACTION, SOURCE_ACTION,
                        secretHash, notifyOnClear,
                    ),
                )
                .setDeleteIntent(
                    clearPendingIntent(
                        context, REQUEST_DELETE, SOURCE_DELETE,
                        secretHash, notifyOnClear,
                    ),
                )
        } else {
            // "Cleared" confirmation: dismiss itself shortly after.
            builder.setTimeoutAfter(4_000L)
        }
        // Silently dropped by the system when POST_NOTIFICATIONS is
        // not granted (Android 13+); areNotificationsEnabled guards
        // the SecurityException some OEM builds throw instead. Dart
        // requests the permission on first copy when the toggle is on.
        if (NotificationManagerCompat.from(context).areNotificationsEnabled()) {
            runCatching { manager.notify(NOTIFICATION_ID, builder.build()) }
        }
    }

    companion object {
        private const val TAG = "OVClipboard"
        private const val REQUEST_CODE = 4409
        private const val REQUEST_ACTION = 4410
        private const val REQUEST_DELETE = 4411
        private const val REQUEST_OPEN_APP = 4412
        private const val NOTIFICATION_ID = 4409
        private const val CHANNEL_ID = "clipboard_v3"
        private const val OLD_CHANNEL_ID = "clipboard_clear_v2"
        private const val EXTRA_NOTIFY = "notifyOnClear"
        private const val EXTRA_SECRET_HASH = "secretHash"
        private const val EXTRA_SOURCE = "source"
        private const val SOURCE_TIMEOUT = "timeout"
        private const val SOURCE_ACTION = "action"
        private const val SOURCE_DELETE = "delete"
        private const val SOURCE_MANUAL = "manual"
        private const val SOURCE_RESUME = "resume"

        private const val PREFS = "clipboard_clear"
        private const val KEY_HASH = "pendingHash"
        private const val KEY_DEADLINE = "pendingDeadlineWallMs"
        private const val KEY_NOTIFY = "pendingNotify"

        // ClipDescription.EXTRA_IS_SENSITIVE (API 33 constant); the
        // literal also honours the flag on Android 12.
        private const val EXTRA_IS_SENSITIVE =
            "android.content.extra.IS_SENSITIVE"

        private fun clearPendingIntent(
            context: Context,
            requestCode: Int,
            source: String,
            secretHash: String?,
            notifyOnClear: Boolean,
        ): PendingIntent {
            val intent = Intent(context, ClipboardClearReceiver::class.java)
                .apply {
                    // Distinct actions keep the alarm / action / delete
                    // PendingIntents from collapsing into one another.
                    action = "io.openvault.app.CLIPBOARD_CLEAR.$source"
                    putExtra(EXTRA_SOURCE, source)
                    putExtra(EXTRA_NOTIFY, notifyOnClear)
                    if (secretHash != null) {
                        putExtra(EXTRA_SECRET_HASH, secretHash)
                    }
                }
            return PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_IMMUTABLE or
                    PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }

        private fun prefs(context: Context) =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        private fun pendingHash(context: Context): String? =
            prefs(context).getString(KEY_HASH, null)

        private fun savePending(
            context: Context,
            secretHash: String,
            deadlineWallMs: Long,
            notifyOnClear: Boolean,
        ) {
            // commit(), not apply(): the process may be killed right
            // after copying, and the record must survive for the
            // resume check.
            prefs(context).edit()
                .putString(KEY_HASH, secretHash)
                .putLong(KEY_DEADLINE, deadlineWallMs)
                .putBoolean(KEY_NOTIFY, notifyOnClear)
                .commit()
        }

        private fun clearPending(context: Context) {
            prefs(context).edit().clear().commit()
        }

        private fun cancelAlarm(context: Context) {
            val alarm = context.getSystemService(Context.ALARM_SERVICE)
                as? AlarmManager ?: return
            alarm.cancel(
                clearPendingIntent(
                    context, REQUEST_CODE, SOURCE_TIMEOUT, null, false,
                ),
            )
        }

        private fun cancelNotification(context: Context) {
            val manager = context.getSystemService(
                Context.NOTIFICATION_SERVICE,
            ) as? NotificationManager ?: return
            manager.cancel(NOTIFICATION_ID)
        }

        /** Cancels a pending scheduled clear without touching the clip. */
        fun cancelScheduledClear(context: Context) {
            cancelAlarm(context)
            clearPending(context)
            cancelNotification(context)
        }

        /**
         * Wipes the clip now. When [expectedHash] is known and the
         * current clip is readable and different, the secret is
         * already gone and the user's newer copy is left alone.
         * When the clip is unreadable (Android 10+ background read
         * block) we clear anyway: leaving a password behind is worse
         * than wiping a copy made after it. Returns true when a
         * clear was performed.
         */
        fun clearNow(
            context: Context,
            expectedHash: String? = null,
            confirmNotification: Boolean = false,
            source: String = SOURCE_MANUAL,
        ): Boolean {
            cancelAlarm(context)
            val cleared = clearClipboard(context, expectedHash, source)
            clearPending(context)
            if (confirmNotification && cleared) {
                ClipboardClearReceiver().postClearedNotification(context)
            } else if (source != SOURCE_DELETE) {
                cancelNotification(context)
            }
            return cleared
        }

        /**
         * Dart-facing manual clear; hashes the value natively.
         * Returns true when native handled it (wiped, or deliberately
         * skipped because a newer clip replaced the secret) so Dart
         * does not fall back to Clipboard.setData('') and wipe that
         * newer clip.
         */
        fun clearNowForValue(
            context: Context,
            onlyIfValue: String?,
        ): Boolean {
            clearNow(
                context = context,
                expectedHash = onlyIfValue?.let { sha256Hex(it) },
                confirmNotification = false,
                source = SOURCE_MANUAL,
            )
            return true
        }

        private fun readClipText(context: Context): String? {
            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE)
                as? ClipboardManager ?: return null
            return runCatching {
                cm.primaryClip?.takeIf { it.itemCount > 0 }
                    ?.getItemAt(0)?.coerceToText(context)?.toString()
            }.getOrNull()
        }

        private fun clearClipboard(
            context: Context,
            expectedHash: String?,
            source: String,
        ): Boolean {
            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE)
                as? ClipboardManager ?: return false
            val current = readClipText(context)
            if (expectedHash != null && current != null &&
                sha256Hex(current) != expectedHash
            ) {
                Log.i(TAG, "clear skipped source=$source reason=newer-clip")
                return false
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                cm.clearPrimaryClip()
            } else {
                cm.setPrimaryClip(ClipData.newPlainText("", ""))
            }
            // Verify when readable (foreground); some OEM builds keep
            // the primary clip after clearPrimaryClip, so overwrite
            // with an empty clip and clear again in that case.
            val after = readClipText(context)
            if (after != null && expectedHash != null &&
                sha256Hex(after) == expectedHash
            ) {
                cm.setPrimaryClip(ClipData.newPlainText("", ""))
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    cm.clearPrimaryClip()
                }
            }
            Log.i(
                TAG,
                "clear done source=$source readable=${current != null}",
            )
            return true
        }

        /**
         * Called from MainActivity.onResume. If a scheduled clear is
         * overdue (alarm missed: reboot, force-stop, OEM deferral),
         * wipe immediately now that the app is foreground and the
         * clip is readable. If it is still in the future, re-arm the
         * alarm in case a reboot dropped it.
         */
        fun onAppResumed(context: Context) {
            val hash = pendingHash(context) ?: return
            val deadline = prefs(context).getLong(KEY_DEADLINE, 0L)
            val notify = prefs(context).getBoolean(KEY_NOTIFY, false)
            val now = System.currentTimeMillis()
            if (deadline in 1..now) {
                Log.i(TAG, "clear overdue on resume")
                clearNow(
                    context = context,
                    expectedHash = hash,
                    confirmNotification = notify,
                    source = SOURCE_RESUME,
                )
            } else if (deadline > now) {
                val remainingSeconds =
                    ((deadline - now + 999) / 1000).toInt()
                scheduleAlarm(context, remainingSeconds, hash, notify)
            }
        }

        private fun scheduleAlarm(
            context: Context,
            timeoutSeconds: Int,
            secretHash: String,
            notifyOnClear: Boolean,
        ) {
            val alarm = context.getSystemService(Context.ALARM_SERVICE)
                as? AlarmManager ?: return
            val triggerAt = SystemClock.elapsedRealtime() +
                timeoutSeconds.coerceAtLeast(1) * 1000L
            val pending = clearPendingIntent(
                context, REQUEST_CODE, SOURCE_TIMEOUT,
                secretHash, notifyOnClear,
            )
            // Exact + allow-while-idle so a 30s clear really happens
            // at 30s in Doze / with the screen off. USE_EXACT_ALARM
            // (manifest) grants this on Android 13+; if exact alarms
            // are unavailable, fall back to inexact allow-while-idle,
            // which is still far tighter than the old plain set().
            val exactAllowed =
                Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                    alarm.canScheduleExactAlarms()
            runCatching {
                if (exactAllowed) {
                    alarm.setExactAndAllowWhileIdle(
                        AlarmManager.ELAPSED_REALTIME_WAKEUP,
                        triggerAt,
                        pending,
                    )
                } else {
                    alarm.setAndAllowWhileIdle(
                        AlarmManager.ELAPSED_REALTIME_WAKEUP,
                        triggerAt,
                        pending,
                    )
                }
            }.onFailure {
                alarm.setAndAllowWhileIdle(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    triggerAt,
                    pending,
                )
            }
            Log.i(
                TAG,
                "clear scheduled secs=$timeoutSeconds exact=$exactAllowed",
            )
        }

        // [label] is intentionally not put on the clip (see below).
        @Suppress("UNUSED_PARAMETER")
        fun copySensitiveWithTimeout(
            context: Context,
            label: String,
            secret: String,
            timeoutSeconds: Int,
            notifyOnClear: Boolean = false,
        ) {
            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE)
                as? ClipboardManager ?: return
            // Generic clip label on purpose: the item name [label]
            // would otherwise leak into clipboard previews/history.
            // It is only used for the in-app countdown banner (Dart).
            val clip = ClipData.newPlainText("OpenVault", secret)
            clip.description.extras = PersistableBundle().apply {
                putBoolean(EXTRA_IS_SENSITIVE, true)
            }
            cm.setPrimaryClip(clip)
            val secretHash = sha256Hex(secret)

            // timeoutSeconds <= 0 = user disabled auto-clear. Do not
            // schedule anything (previously coerced up to 5s, clearing
            // against the setting), and drop any older pending clear.
            if (timeoutSeconds <= 0) {
                cancelScheduledClear(context)
                if (notifyOnClear) {
                    ClipboardClearReceiver().postCopiedNotification(
                        context, 0, secretHash, notifyOnClear,
                    )
                }
                return
            }
            val seconds = timeoutSeconds.coerceAtLeast(5)
            savePending(
                context,
                secretHash,
                System.currentTimeMillis() + seconds * 1000L,
                notifyOnClear,
            )
            scheduleAlarm(context, seconds, secretHash, notifyOnClear)
            if (notifyOnClear) {
                ClipboardClearReceiver().postCopiedNotification(
                    context, seconds, secretHash, notifyOnClear,
                )
            }
        }

        private fun sha256Hex(value: String): String =
            MessageDigest.getInstance("SHA-256")
                .digest(value.toByteArray(Charsets.UTF_8))
                .joinToString("") { "%02x".format(it) }
    }
}
