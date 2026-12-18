package io.openvault.app.security

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters

/**
 * Weekly Sunday Watchtower scan marker.
 *
 * The vault is encrypted and locked in the background, so this worker
 * deliberately does NOT scan anything: it only records that the Sunday
 * scan is due. The real scan (security-index + HIBP k-anonymity range)
 * runs in Dart the next time Watchtower is opened while unlocked, and
 * clears the flag on success. No secrets are read or stored here.
 */
class WatchtowerScanWorker(
    context: Context,
    params: WorkerParameters,
) : Worker(context, params) {
    override fun doWork(): Result {
        applicationContext
            .getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .edit()
            .putBoolean("flutter.ov_watchtower_scan_due", true)
            .putLong("flutter.ov_watchtower_scan_due_at", System.currentTimeMillis())
            .apply()
        return Result.success()
    }

    companion object {
        const val UNIQUE_WORK_NAME = "openvault_watchtower_weekly_sunday"
    }
}
