package io.openvault.app.core.network

import io.openvault.app.BuildConfig
import java.net.URI
import java.util.Locale

/**
 * Server URL validation (audit M-AN-6).
 *
 * Rules:
 * - `https://` is always accepted.
 * - `http://` is accepted ONLY for loopback hosts (`localhost`, `127.0.0.1`, `10.0.2.2`)
 *   AND only in debug builds. A release build must never send the master-password hash or
 *   bearer tokens over cleartext, even to localhost (a malicious local process could be
 *   listening there).
 * - Anything else (missing scheme, other schemes, missing host) is rejected with a clear
 *   message instead of failing later inside OkHttp / the network security config.
 */
object ServerUrlValidator {

    private val LOCALHOST_HOSTS = setOf("localhost", "127.0.0.1", "10.0.2.2")

    /** Returns the normalised URL, or throws [IllegalArgumentException] with a user-facing message. */
    fun validate(rawUrl: String): String {
        val clean = rawUrl.trim().removeSuffix("/")
        require(clean.isNotBlank()) { "Vui lòng nhập URL máy chủ." }
        val uri = runCatching { URI(clean) }.getOrNull()
            ?: throw IllegalArgumentException("URL máy chủ không hợp lệ: $clean")
        val scheme = uri.scheme?.lowercase(Locale.ROOT)
            ?: throw IllegalArgumentException("URL máy chủ phải bắt đầu bằng https://")
        val host = uri.host?.lowercase(Locale.ROOT)
            ?: throw IllegalArgumentException("URL máy chủ không hợp lệ: $clean")
        when (scheme) {
            "https" -> Unit
            "http" -> {
                val allowedLocal = BuildConfig.DEBUG && host in LOCALHOST_HOSTS
                require(allowedLocal) {
                    if (host in LOCALHOST_HOSTS) {
                        "Chỉ bản debug mới được dùng http://$host. Bản release yêu cầu https://"
                    } else {
                        "Máy chủ phải dùng https:// — không gửi mật khẩu/token qua HTTP trần."
                    }
                }
            }
            else -> throw IllegalArgumentException("Máy chủ phải dùng https:// (không hỗ trợ $scheme://).")
        }
        return clean
    }

    fun isValid(rawUrl: String): Boolean = runCatching { validate(rawUrl) }.isSuccess
}
