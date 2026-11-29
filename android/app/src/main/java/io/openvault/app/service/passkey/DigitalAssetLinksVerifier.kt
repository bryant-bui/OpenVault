package io.openvault.app.service.passkey

import io.openvault.app.core.crypto.PasskeyCryptoEngine
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.net.HttpURLConnection
import java.net.URL

/**
 * Digital Asset Links verification for native Android passkey callers (audit H-AN-1).
 *
 * A native app that asks for a passkey for RP `example.com` must prove the RP trusts it:
 * `https://example.com/.well-known/assetlinks.json` must contain a statement with
 * - `relation` including `delegate_permission/common.get_login_creds` (or `handle_all_urls`), and
 * - `target.namespace == "android_app"`, `target.package_name == <caller package>`, and
 * - `target.sha256_cert_fingerprints` containing the caller's signing-certificate fingerprint.
 *
 * Outcomes:
 * - [VerificationResult.Verified] — the RP explicitly trusts this app. Proceed silently.
 * - [VerificationResult.NotVerified] — the file was fetched and the app is NOT listed (or the
 *   file is malformed). Proceed only after an explicit user warning + confirmation.
 * - [VerificationResult.Unavailable] — the file could not be fetched at all (offline, RP has
 *   no assetlinks, non-200, timeout). The RP may simply not have set up Asset Links, so
 *   this is NOT proof of malice — but it is also not proof of trust, so the user still
 *   gets the warning and must confirm explicitly.
 *
 * HONEST LIMITATION: whether Android's Credential Manager already blocks unassociated
 * native apps at the system layer — before the request ever reaches this provider — has
 * NOT been proven with a dynamic PoC. This verifier is the app's own defence-in-depth
 * layer and must not be described as a PoC-verified system guarantee.
 */
object DigitalAssetLinksVerifier {

    sealed interface VerificationResult {
        data object Verified : VerificationResult
        data class NotVerified(val reason: String) : VerificationResult
        data class Unavailable(val reason: String) : VerificationResult
    }

    private const val CONNECT_TIMEOUT_MS = 8_000
    private const val READ_TIMEOUT_MS = 8_000

    private val json = Json { ignoreUnknownKeys = true }

    suspend fun verify(
        rpId: String,
        packageName: String,
        certFingerprintHex: String?,
    ): VerificationResult = withContext(Dispatchers.IO) {
        val cleanRp = rpId.trim().lowercase().trimEnd('.')
        if (cleanRp.isEmpty() || cleanRp.contains('/') || cleanRp.contains(':')) {
            return@withContext VerificationResult.NotVerified("RP ID không hợp lệ: $cleanRp")
        }
        if (certFingerprintHex.isNullOrBlank()) {
            return@withContext VerificationResult.Unavailable(
                "Không đọc được fingerprint chứng chỉ của ứng dụng gọi.",
            )
        }
        val normalizedFingerprint = PasskeyCryptoEngine.normalizeFingerprintHex(certFingerprintHex)
        val body = fetchAssetLinks(cleanRp) ?: return@withContext VerificationResult.Unavailable(
            "Không tải được https://$cleanRp/.well-known/assetlinks.json " +
                "(mất mạng hoặc RP chưa cấu hình Digital Asset Links).",
        )
        runCatching { parseAndCheck(body, packageName, normalizedFingerprint) }.getOrElse { err ->
            VerificationResult.NotVerified("assetlinks.json không đọc được: ${err.message}")
        }
    }

    private fun fetchAssetLinks(rpId: String): String? {
        return runCatching {
            val url = URL("https://$rpId/.well-known/assetlinks.json")
            val conn = url.openConnection() as HttpURLConnection
            conn.connectTimeout = CONNECT_TIMEOUT_MS
            conn.readTimeout = READ_TIMEOUT_MS
            conn.requestMethod = "GET"
            conn.setRequestProperty("Accept", "application/json")
            conn.instanceFollowRedirects = true
            try {
                if (conn.responseCode != HttpURLConnection.HTTP_OK) return null
                conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                    .takeIf { it.isNotBlank() }
            } finally {
                conn.disconnect()
            }
        }.getOrNull()
    }

    /**
     * Pure statement-matching logic, `internal` so unit tests can cover it without
     * network access (see DigitalAssetLinksVerifierTest). [verify] is the only
     * production entry point and adds the fetch + timeouts around this.
     */
    internal fun parseAndCheck(
        body: String,
        packageName: String,
        normalizedFingerprint: String,
    ): VerificationResult {
        val statements = runCatching { json.parseToJsonElement(body).jsonArray }.getOrNull()
            ?: return VerificationResult.NotVerified("assetlinks.json không phải là mảng JSON.")
        for (statement in statements) {
            val obj = runCatching { statement.jsonObject }.getOrNull() ?: continue
            val relations = obj["relation"]?.jsonArray?.mapNotNull {
                runCatching { it.jsonPrimitive.content }.getOrNull()
            }.orEmpty()
            val hasLoginRelation = relations.any {
                it == "delegate_permission/common.get_login_creds" || it == "handle_all_urls"
            }
            if (!hasLoginRelation) continue
            val target = runCatching { obj["target"]?.jsonObject }.getOrNull() ?: continue
            val namespace = runCatching { target["namespace"]?.jsonPrimitive?.content }.getOrNull()
            if (namespace != "android_app") continue
            val targetPackage = runCatching { target["package_name"]?.jsonPrimitive?.content }.getOrNull()
            if (targetPackage == null || !targetPackage.equals(packageName, ignoreCase = true)) continue
            val fingerprints = target["sha256_cert_fingerprints"]?.jsonArray?.mapNotNull {
                runCatching { PasskeyCryptoEngine.normalizeFingerprintHex(it.jsonPrimitive.content) }.getOrNull()
            }.orEmpty()
            if (normalizedFingerprint in fingerprints) {
                return VerificationResult.Verified
            }
        }
        return VerificationResult.NotVerified(
            "RP không liệt kê ứng dụng này trong assetlinks.json.",
        )
    }
}
