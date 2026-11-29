package io.openvault.app.core.security

import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Debug
import io.openvault.app.BuildConfig
import java.io.File

/**
 * Device integrity checks (audit L-AN-1).
 *
 * WARNING ONLY — never a hard block. Rooted/emulator/debug devices are common among
 * legitimate users (developers, custom ROMs), and a client-side check is bypassable by
 * definition, so blocking would only punish real users while giving a false sense of
 * security. The vault content is E2EE and the keys live in RAM/Keystore, so the check
 * is defence-in-depth: it tells the user their device is in a riskier state.
 */
object DeviceIntegrityChecker {

    data class Issue(val code: String, val message: String)

    private val SU_PATHS = listOf(
        "/system/bin/su",
        "/system/xbin/su",
        "/sbin/su",
        "/system/app/Superuser.apk",
        "/system/app/SuperSU.apk",
        "/data/local/su",
        "/data/local/xbin/su",
    )

    fun detectIssues(context: Context): List<Issue> {
        val issues = mutableListOf<Issue>()
        if (BuildConfig.DEBUG) {
            issues += Issue(
                "debug_build",
                "Đây là bản debug — không dùng bản này cho dữ liệu thật.",
            )
        }
        if (Debug.isDebuggerConnected() || Debug.waitingForDebugger()) {
            issues += Issue("debugger", "Phát hiện debugger đang gắn vào ứng dụng.")
        }
        if (Build.TAGS?.contains("test-keys") == true) {
            issues += Issue("test_keys", "Hệ thống dùng test-keys (ROM không chính thức / đã chỉnh sửa).")
        }
        if (SU_PATHS.any { File(it).exists() }) {
            issues += Issue("root_su", "Phát hiện nhị phân su — thiết bị có thể đã root.")
        }
        if (isEmulator()) {
            issues += Issue("emulator", "Ứng dụng đang chạy trên máy ảo (emulator).")
        }
        if (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) {
            issues += Issue("debuggable", "Ứng dụng đang ở chế độ debuggable.")
        }
        return issues
    }

    fun isEmulator(): Boolean {
        val fingerprint = Build.FINGERPRINT.lowercase()
        val model = Build.MODEL.lowercase()
        val hardware = Build.HARDWARE.lowercase()
        val product = Build.PRODUCT.lowercase()
        return fingerprint.startsWith("generic") ||
            fingerprint.contains("emulator") ||
            fingerprint.contains("sdk_gphone") ||
            model.contains("sdk") ||
            model.contains("emulator") ||
            hardware.contains("goldfish") ||
            hardware.contains("ranchu") ||
            product.contains("sdk") ||
            product.contains("emulator")
    }
}
