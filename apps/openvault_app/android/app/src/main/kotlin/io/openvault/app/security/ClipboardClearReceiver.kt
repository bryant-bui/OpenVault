package io.openvault.app.security

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PersistableBundle
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.security.MessageDigest

class ClipboardClearReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
        // Only clear if the clip is still the secret we scheduled for.
        // If the user copied something else meanwhile, wiping it would
        // destroy their data; the secret is already gone from the clip.
        val expectedHash = intent.getStringExtra(EXTRA_SECRET_HASH)
        val current = cm.primaryClip?.takeIf { it.itemCount > 0 }
            ?.getItemAt(0)?.coerceToText(context)?.toString()
        // current == null can also mean Android withheld clipboard
        // access from this background receiver; still attempt the
        // clear then. Only skip when we can positively see a
        // different clip than the secret we scheduled for.
        if (expectedHash != null && current != null && sha256Hex(current) != expectedHash) {
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            cm.clearPrimaryClip()
        } else {
            cm.setPrimaryClip(ClipData.newPlainText("", ""))
        }
        if (intent.getBooleanExtra(EXTRA_NOTIFY, false)) {
            postClearedNotification(context)
        }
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
        )
    }

    internal fun postCopiedNotification(context: Context, timeoutSeconds: Int) {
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
     */
    private fun post(
        context: Context,
        title: String,
        body: String,
        timeoutSeconds: Int,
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
        runCatching {
            val large = android.graphics.BitmapFactory.decodeResource(
                context.resources,
                io.openvault.app.R.mipmap.ic_launcher,
            )
            if (large != null) builder.setLargeIcon(large)
        }
        if (timeoutSeconds > 0) {
            val clearAt = System.currentTimeMillis() + timeoutSeconds * 1000L
            builder
                .setWhen(clearAt)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setProgress(timeoutSeconds, timeoutSeconds, false)
                .setTimeoutAfter((timeoutSeconds + 2) * 1000L)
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
        private const val REQUEST_CODE = 4409
        private const val NOTIFICATION_ID = 4409
        private const val CHANNEL_ID = "clipboard_v3"
        private const val OLD_CHANNEL_ID = "clipboard_clear_v2"
        private const val EXTRA_NOTIFY = "notifyOnClear"
        private const val EXTRA_SECRET_HASH = "secretHash"

        private fun pendingIntent(context: Context, intent: Intent): PendingIntent =
            PendingIntent.getBroadcast(
                context,
                REQUEST_CODE,
                intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

        /** Cancels a pending scheduled clear without touching the clip. */
        fun cancelScheduledClear(context: Context) {
            val alarm = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, ClipboardClearReceiver::class.java)
            alarm.cancel(pendingIntent(context, intent))
        }

        fun copySensitiveWithTimeout(
            context: Context,
            label: String,
            secret: String,
            timeoutSeconds: Int,
            notifyOnClear: Boolean = false,
        ) {
            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
            val clip = ClipData.newPlainText(label, secret)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                clip.description.extras = PersistableBundle().apply {
                    putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
                }
            }
            cm.setPrimaryClip(clip)
            if (notifyOnClear) {
                ClipboardClearReceiver()
                    .postCopiedNotification(context, timeoutSeconds)
            }

            // timeoutSeconds <= 0 = user disabled auto-clear. Do not
            // schedule anything (previously coerced up to 5s, clearing
            // against the setting), and drop any older pending clear.
            if (timeoutSeconds <= 0) {
                cancelScheduledClear(context)
                return
            }
            val alarm = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, ClipboardClearReceiver::class.java).apply {
                putExtra(EXTRA_NOTIFY, notifyOnClear)
                putExtra(EXTRA_SECRET_HASH, sha256Hex(secret))
            }
            val triggerAt = System.currentTimeMillis() + (timeoutSeconds.coerceAtLeast(5) * 1000L)
            alarm.set(AlarmManager.RTC, triggerAt, pendingIntent(context, intent))
        }

        private fun sha256Hex(value: String): String =
            MessageDigest.getInstance("SHA-256")
                .digest(value.toByteArray(Charsets.UTF_8))
                .joinToString("") { "%02x".format(it) }
    }
}
