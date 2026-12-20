package io.openvault.app.passkey

import android.content.Context
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.credentials.provider.CallingAppInfo
import io.openvault.app.R
import java.security.MessageDigest

object PasskeyOriginResolver {

    @Volatile
    private var cachedAllowlist: String? = null

    fun computeAndroidApkKeyHashOrigin(certBytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(certBytes)
        return "android:apk-key-hash:${PasskeyCrypto.b64Url(digest)}"
    }

    /** Identity of a native (non-browser) calling app, as reported
     *  by the system in CallingAppInfo. [origin] is the WebAuthn
     *  android:apk-key-hash origin of the CURRENT signer;
     *  [fingerprints] covers current signer + certificate history
     *  for Digital Asset Links matching across key rotation. */
    data class NativeCaller(
        val packageName: String,
        val origin: String,
        val fingerprints: Set<String>,
    )

    /**
     * Native caller identity, or null to fail closed: unknown
     * package, no signing info, or multiple signers (the
     * apk-key-hash origin is only defined for a single signer, so
     * guessing one of several could bind the credential to a signer
     * the RP never authorized).
     */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    fun resolveNativeCaller(callingAppInfo: CallingAppInfo): NativeCaller? {
        val packageName = callingAppInfo.packageName
        if (!DigitalAssetLinksVerifier.isValidPackageName(packageName)) {
            return null
        }
        val signingInfo = runCatching { callingAppInfo.signingInfo }
            .getOrNull() ?: return null
        if (runCatching { signingInfo.hasMultipleSigners() }
                .getOrDefault(true)
        ) {
            return null
        }
        val currentCert = signingInfo.apkContentsSigners
            ?.singleOrNull()?.toByteArray() ?: return null
        val fingerprints = mutableSetOf(
            DigitalAssetLinksVerifier.fingerprintHex(currentCert),
        )
        signingInfo.signingCertificateHistory?.forEach { signature ->
            runCatching {
                fingerprints.add(
                    DigitalAssetLinksVerifier.fingerprintHex(
                        signature.toByteArray(),
                    ),
                )
            }
        }
        return NativeCaller(
            packageName = packageName,
            origin = computeAndroidApkKeyHashOrigin(currentCert),
            fingerprints = fingerprints,
        )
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
        return resolveNativeCaller(callingAppInfo)?.origin
    }

    /** Verified web origin from a privileged browser, or null for a
     * native-app caller (or a non-privileged caller claiming an
     * origin, which getOrigin rejects). Native callers must then
     * pass Digital Asset Links verification for the requested rpId
     * before any passkey is created or signed. */
    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    fun resolveWebOrigin(context: Context, callingAppInfo: CallingAppInfo): String? {
        val origin = runCatching {
            callingAppInfo.getOrigin(getAllowlistJson(context))
        }.getOrNull()?.trimEnd('/')
        return origin?.takeIf { it.startsWith("https://") || it.startsWith("http://") }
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
