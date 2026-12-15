package io.openvault.app.passkey

import android.content.Context
import android.os.Build
import android.util.Base64
import androidx.annotation.RequiresApi
import androidx.credentials.provider.CallingAppInfo
import io.openvault.app.R
import java.security.MessageDigest

object PasskeyOriginResolver {

    @Volatile
    private var cachedAllowlist: String? = null

    fun computeAndroidApkKeyHashOrigin(certBytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(certBytes)
        val b64Url = Base64.encodeToString(
            digest,
            Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING,
        )
        return "android:apk-key-hash:$b64Url"
    }

    fun getAllowlistJson(context: Context): String {
        cachedAllowlist?.let { return it }
        return synchronized(this) {
            cachedAllowlist ?: context.resources
                .openRawResource(R.raw.privileged_browsers)
                .bufferedReader(Charsets.UTF_8)
                .use { it.readText() }
                .also { cachedAllowlist = it }
        }
    }

    /**
     * Resolves origin for WebAuthn assertion/creation:
     * - Chrome/Edge/Brave/Firefox pass web origin when verified against `privileged_browsers.json`.
     * - Native Android apps resolve to `android:apk-key-hash:<sha256_b64url>`.
     * When `clientDataHash` is supplied by the browser, callers MUST preserve it verbatim without
     * reconstructing `clientDataJSON`.
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    fun resolveOrigin(context: Context, callingAppInfo: CallingAppInfo): String? {
        val privilegedOrigin = runCatching {
            callingAppInfo.getOrigin(getAllowlistJson(context))
        }.getOrNull()
        if (!privilegedOrigin.isNullOrBlank()) {
            return privilegedOrigin.trimEnd('/')
        }
        val signingInfo = callingAppInfo.signingInfo
        val certBytes = if (signingInfo.hasMultipleSigners()) {
            signingInfo.apkContentsSigners?.firstOrNull()?.toByteArray()
        } else {
            signingInfo.signingCertificateHistory?.firstOrNull()?.toByteArray()
                ?: signingInfo.apkContentsSigners?.firstOrNull()?.toByteArray()
        }
        return certBytes?.let(::computeAndroidApkKeyHashOrigin)
    }

    fun selectClientDataDigestInput(
        suppliedClientDataHash: ByteArray?,
        fallbackClientDataJson: ByteArray,
    ): ByteArray {
        return if (suppliedClientDataHash != null && suppliedClientDataHash.size == 32) {
            suppliedClientDataHash
        } else {
            MessageDigest.getInstance("SHA-256").digest(fallbackClientDataJson)
        }
    }
}
