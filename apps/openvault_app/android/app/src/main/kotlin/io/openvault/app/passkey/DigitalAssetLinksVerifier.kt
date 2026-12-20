package io.openvault.app.passkey

import android.os.Handler
import android.os.Looper
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.security.MessageDigest
import java.util.Locale

/**
 * Digital Asset Links verification for native Android passkey callers.
 *
 * A native app asking for a passkey for RP `example.com` must prove the
 * RP trusts it: `https://example.com/.well-known/assetlinks.json` must
 * contain a statement with
 * - `relation` including exactly
 *   `delegate_permission/common.get_login_creds`, and
 * - `target.namespace == "android_app"`,
 *   `target.package_name == <caller package>` (exact, case-sensitive),
 *   and `target.sha256_cert_fingerprints` containing one of the
 *   caller's signing-certificate fingerprints (current signer or
 *   signing-certificate history, so key rotation keeps working).
 *
 * Fail closed: malformed rpId/package, missing signing info, fetch
 * failure, redirect, oversized/malformed file, or no matching
 * statement all reject. There is no user-confirmation override: an
 * unverified app never gets a passkey created or signed, unlike the
 * legacy app which warned and let the user proceed.
 *
 * `include` statements are followed (https only, depth/visited/size
 * capped) because some RPs delegate their statement list that way.
 *
 * Only positive results are cached, RAM-only, for [CACHE_TTL_MS]: the
 * query phase verifies before offering entries, and the selection
 * phase re-checks (cache hit in the normal flow) before any
 * fingerprint prompt or signing. Nothing is persisted or logged with
 * credential material.
 *
 * Pure JVM (no Android APIs except the main-thread callback helper)
 * so the statement matcher and rpId/package validation are unit
 * tested without a device.
 */
object DigitalAssetLinksVerifier {

    sealed interface Result {
        data object Verified : Result
        data class Rejected(val reason: String) : Result
    }

    private const val CONNECT_TIMEOUT_MS = 3_000
    private const val READ_TIMEOUT_MS = 3_000
    private const val TOTAL_TIMEOUT_MS = 8_000L
    private const val MAX_BODY_BYTES = 1_048_576
    private const val MAX_INCLUDE_DEPTH = 3
    private const val MAX_STATEMENTS = 4_096
    private const val CACHE_TTL_MS = 10 * 60 * 1_000L
    private const val LOGIN_RELATION =
        "delegate_permission/common.get_login_creds"

    private val rpIdLabel = Regex("[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?")
    private val packageNamePattern =
        Regex("[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)*")
    private val fingerprintPattern = Regex("[0-9A-F]{64}")

    private data class CacheEntry(val expiresAtMs: Long)
    private val verifiedCache = mutableMapOf<String, CacheEntry>()

    // -- validation ----------------------------------------------------

    /**
     * Syntactic RP ID check for native callers: lowercase ASCII domain
     * with at least two labels, no leading/trailing dot, no empty or
     * hyphen-edged label, final label not all-numeric (not an IP).
     * Unicode/punycode-mixed input is rejected rather than rewritten,
     * so the rpId bound into authenticatorData is exactly the host
     * whose assetlinks.json was checked. This is only syntax; the
     * association proof is the statement match below.
     */
    fun isValidRpId(rpId: String): Boolean {
        if (rpId.isEmpty() || rpId.length > 253) return false
        if (rpId != rpId.lowercase(Locale.ROOT)) return false
        val labels = rpId.split('.')
        if (labels.size < 2) return false
        if (labels.any { !rpIdLabel.matches(it) }) return false
        if (labels.last().all { it.isDigit() }) return false
        return true
    }

    fun isValidPackageName(packageName: String): Boolean =
        packageName.length in 1..255 &&
            packageNamePattern.matches(packageName)

    /** SHA-256 fingerprint of a signing cert, colon-hex uppercase. */
    fun fingerprintHex(certBytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(certBytes)
            .joinToString(":") { "%02X".format(it) }

    /** Canonical fingerprint form for comparison, or null if the
     *  value is not a 32-byte SHA-256 fingerprint. */
    fun normalizeFingerprint(value: String): String? {
        val clean = value.replace(":", "").replace(" ", "")
            .uppercase(Locale.ROOT)
        return clean.takeIf { fingerprintPattern.matches(it) }
    }

    // -- statement matching (pure) --------------------------------------

    /**
     * Does [body] (an assetlinks.json document) authorize exactly
     * [packageName] with one of [normalizedFingerprints] for login
     * credentials? Include statements are returned via [includesOut]
     * for the fetcher to resolve; they never authorize by themselves.
     */
    fun parseAndCheck(
        body: String,
        packageName: String,
        normalizedFingerprints: Set<String>,
        includesOut: MutableList<String>? = null,
    ): Result {
        val root = runCatching { JsonParser(body).parse() }.getOrNull()
            ?: return Result.Rejected("malformed assetlinks.json")
        val statements = root as? List<*>
            ?: return Result.Rejected("assetlinks.json is not an array")
        if (statements.size > MAX_STATEMENTS) {
            return Result.Rejected("assetlinks.json too large")
        }
        for (statement in statements) {
            val obj = statement as? Map<*, *> ?: continue
            val include = obj["include"] as? String
            if (include != null) {
                includesOut?.add(include)
                continue
            }
            val relations = (obj["relation"] as? List<*>)
                ?.filterIsInstance<String>().orEmpty()
            if (LOGIN_RELATION !in relations) continue
            val target = obj["target"] as? Map<*, *> ?: continue
            if (target["namespace"] != "android_app") continue
            // Exact package match: case-sensitive, no substring or
            // suffix matching, so a lookalike package never inherits
            // another app's association.
            if (target["package_name"] != packageName) continue
            val fingerprints = (target["sha256_cert_fingerprints"]
                as? List<*>)
                ?.filterIsInstance<String>()
                ?.mapNotNull(::normalizeFingerprint)
                .orEmpty()
            if (fingerprints.any { it in normalizedFingerprints }) {
                return Result.Verified
            }
        }
        return Result.Rejected("app not listed for this rpId")
    }

    // -- fetch + verify --------------------------------------------------

    private fun cacheKey(
        rpId: String,
        packageName: String,
        normalizedFingerprints: Set<String>,
    ): String = rpId + "|" + packageName + "|" +
        normalizedFingerprints.sorted().joinToString(",")

    @Synchronized
    fun isCachedVerified(
        rpId: String,
        packageName: String,
        normalizedFingerprints: Set<String>,
        nowMs: Long = System.currentTimeMillis(),
    ): Boolean {
        val key = cacheKey(rpId, packageName, normalizedFingerprints)
        val entry = verifiedCache[key] ?: return false
        if (nowMs > entry.expiresAtMs) {
            verifiedCache.remove(key)
            return false
        }
        return true
    }

    @Synchronized
    private fun cacheVerified(key: String) {
        val now = System.currentTimeMillis()
        verifiedCache.entries.removeAll { it.value.expiresAtMs < now }
        if (verifiedCache.size >= 64) verifiedCache.clear()
        verifiedCache[key] = CacheEntry(now + CACHE_TTL_MS)
    }

    /**
     * Blocking verification (network). Call off the main thread, or
     * use [verifyAsync]. [fingerprints] are colon-hex or plain hex
     * SHA-256 fingerprints of every acceptable signing cert.
     */
    fun verify(
        rpId: String,
        packageName: String,
        fingerprints: Collection<String>,
        deadlineMs: Long = System.currentTimeMillis() + TOTAL_TIMEOUT_MS,
    ): Result {
        if (!isValidRpId(rpId)) return Result.Rejected("invalid rpId")
        if (!isValidPackageName(packageName)) {
            return Result.Rejected("invalid package name")
        }
        val normalized = fingerprints
            .mapNotNull(::normalizeFingerprint).toSet()
        if (normalized.isEmpty()) {
            return Result.Rejected("no signing certificate")
        }
        val key = cacheKey(rpId, packageName, normalized)
        if (isCachedVerified(rpId, packageName, normalized)) {
            return Result.Verified
        }
        val result = verifyUncached(rpId, packageName, normalized, deadlineMs)
        if (result is Result.Verified) cacheVerified(key)
        return result
    }

    private fun verifyUncached(
        rpId: String,
        packageName: String,
        normalizedFingerprints: Set<String>,
        deadlineMs: Long,
    ): Result {
        val visited = mutableSetOf<String>()
        var frontier = listOf("https://$rpId/.well-known/assetlinks.json")
        var depth = 0
        while (frontier.isNotEmpty()) {
            if (depth > MAX_INCLUDE_DEPTH) {
                return Result.Rejected("assetlinks include too deep")
            }
            val next = mutableListOf<String>()
            for (url in frontier) {
                if (!visited.add(url)) continue
                if (System.currentTimeMillis() >= deadlineMs) {
                    return Result.Rejected("assetlinks fetch timed out")
                }
                val body = fetch(url, deadlineMs)
                    ?: return Result.Rejected("assetlinks fetch failed")
                val includes = mutableListOf<String>()
                val result = parseAndCheck(
                    body, packageName, normalizedFingerprints, includes,
                )
                if (result is Result.Verified) return result
                for (include in includes) {
                    val clean = sanitizeIncludeUrl(include)
                        ?: return Result.Rejected("bad assetlinks include")
                    if (clean !in visited) next.add(clean)
                }
            }
            frontier = next
            depth++
        }
        return Result.Rejected("app not listed for this rpId")
    }

    /** Include targets must be plain https URLs: no userinfo, no
     *  fragment, default port only, valid host. */
    fun sanitizeIncludeUrl(raw: String): String? {
        val uri = runCatching { URI(raw.trim()) }.getOrNull()
            ?: return null
        if (!"https".equals(uri.scheme, ignoreCase = true)) return null
        if (uri.userInfo != null || uri.fragment != null) return null
        if (uri.port != -1 && uri.port != 443) return null
        val host = uri.host?.lowercase(Locale.ROOT) ?: return null
        if (!isValidRpId(host)) return null
        val path = uri.rawPath?.takeIf { it.isNotEmpty() } ?: return null
        val query = uri.rawQuery?.let { "?$it" }.orEmpty()
        return "https://$host$path$query"
    }

    private fun fetch(url: String, deadlineMs: Long): String? = runCatching {
        val conn = URL(url).openConnection() as HttpURLConnection
        val remaining = (deadlineMs - System.currentTimeMillis())
            .coerceAtLeast(1).toInt()
        conn.connectTimeout = minOf(CONNECT_TIMEOUT_MS, remaining)
        conn.readTimeout = minOf(READ_TIMEOUT_MS, remaining)
        conn.requestMethod = "GET"
        conn.setRequestProperty("Accept", "application/json")
        // No redirects: the rpId host itself must serve the file.
        // A redirect could silently delegate trust to a host the RP
        // did not name in a statement we can inspect.
        conn.instanceFollowRedirects = false
        try {
            if (conn.responseCode != HttpURLConnection.HTTP_OK) {
                return@runCatching null
            }
            readBounded(conn.inputStream)
        } finally {
            conn.disconnect()
        }
    }.getOrNull()

    private fun readBounded(input: InputStream): String? {
        val buffer = ByteArray(16_384)
        val out = java.io.ByteArrayOutputStream()
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            if (out.size() + read > MAX_BODY_BYTES) return null
            out.write(buffer, 0, read)
        }
        return out.toString(Charsets.UTF_8.name())
            .takeIf { it.isNotBlank() }
    }

    /** Verify on a background thread; [callback] runs on the main
     *  thread. Cache hits still deliver asynchronously so callers
     *  have one code path. */
    fun verifyAsync(
        rpId: String,
        packageName: String,
        fingerprints: Collection<String>,
        callback: (Result) -> Unit,
    ) {
        val handler = Handler(Looper.getMainLooper())
        Thread {
            val result = runCatching {
                verify(rpId, packageName, fingerprints)
            }.getOrElse { Result.Rejected("verification error") }
            handler.post { callback(result) }
        }.apply {
            isDaemon = true
            name = "ov-dal-verify"
            start()
        }
    }

    /** Warm the positive cache (locked query phase) so the entries
     *  built right after fingerprint unlock can include native
     *  passkeys without a second prompt or a retry. */
    fun prefetch(
        rpId: String,
        packageName: String,
        fingerprints: Collection<String>,
    ) {
        verifyAsync(rpId, packageName, fingerprints) { }
    }

    /**
     * Minimal strict JSON parser for assetlinks documents. Avoids
     * org.json so the matcher is unit-testable on the JVM, and
     * rejects duplicate object keys and trailing content instead of
     * guessing which value the RP meant.
     */
    internal class JsonParser(private val text: String) {
        private var pos = 0

        fun parse(): Any? {
            val value = value(0)
            skipWs()
            require(pos == text.length) { "trailing content" }
            return value
        }

        private fun skipWs() {
            while (pos < text.length && text[pos] in " \t\n\r") pos++
        }

        private fun value(depth: Int): Any? {
            require(depth <= 32) { "too deep" }
            skipWs()
            require(pos < text.length) { "unexpected end" }
            return when (text[pos]) {
                '{' -> obj(depth)
                '[' -> arr(depth)
                '"' -> string()
                't' -> literal("true", true)
                'f' -> literal("false", false)
                'n' -> literal("null", null)
                else -> number()
            }
        }

        private fun literal(word: String, result: Any?): Any? {
            require(text.startsWith(word, pos)) { "bad literal" }
            pos += word.length
            return result
        }

        private fun obj(depth: Int): Map<String, Any?> {
            pos++ // {
            val map = mutableMapOf<String, Any?>()
            skipWs()
            if (pos < text.length && text[pos] == '}') {
                pos++
                return map
            }
            while (true) {
                skipWs()
                val key = string()
                require(key !in map) { "duplicate key" }
                skipWs()
                require(pos < text.length && text[pos] == ':') {
                    "expected :"
                }
                pos++
                map[key] = value(depth + 1)
                skipWs()
                require(pos < text.length) { "unexpected end" }
                when (text[pos]) {
                    ',' -> pos++
                    '}' -> {
                        pos++
                        return map
                    }
                    else -> throw IllegalArgumentException("expected , or }")
                }
            }
        }

        private fun arr(depth: Int): List<Any?> {
            pos++ // [
            val list = mutableListOf<Any?>()
            skipWs()
            if (pos < text.length && text[pos] == ']') {
                pos++
                return list
            }
            while (true) {
                list.add(value(depth + 1))
                skipWs()
                require(pos < text.length) { "unexpected end" }
                when (text[pos]) {
                    ',' -> pos++
                    ']' -> {
                        pos++
                        return list
                    }
                    else -> throw IllegalArgumentException("expected , or ]")
                }
            }
        }

        private fun string(): String {
            require(pos < text.length && text[pos] == '"') {
                "expected string"
            }
            pos++
            val out = StringBuilder()
            while (pos < text.length) {
                val c = text[pos++]
                when {
                    c == '"' -> return out.toString()
                    c == '\\' -> {
                        require(pos < text.length) { "bad escape" }
                        when (val e = text[pos++]) {
                            '"', '\\', '/' -> out.append(e)
                            'b' -> out.append('\b')
                            'f' -> out.append('\u000C')
                            'n' -> out.append('\n')
                            'r' -> out.append('\r')
                            't' -> out.append('\t')
                            'u' -> {
                                require(pos + 4 <= text.length) {
                                    "bad unicode escape"
                                }
                                val hex = text.substring(pos, pos + 4)
                                pos += 4
                                out.append(
                                    hex.toIntOrNull(16)?.toChar()
                                        ?: throw IllegalArgumentException(
                                            "bad unicode escape",
                                        ),
                                )
                            }
                            else -> throw IllegalArgumentException(
                                "bad escape $e",
                            )
                        }
                    }
                    c < ' ' -> throw IllegalArgumentException(
                        "control char in string",
                    )
                    else -> out.append(c)
                }
            }
            throw IllegalArgumentException("unterminated string")
        }

        private fun number(): Double {
            val start = pos
            if (pos < text.length && text[pos] == '-') pos++
            while (pos < text.length &&
                text[pos] in "0123456789.eE+-"
            ) pos++
            require(pos > start) { "bad value" }
            return text.substring(start, pos).toDoubleOrNull()
                ?: throw IllegalArgumentException("bad number")
        }
    }
}
