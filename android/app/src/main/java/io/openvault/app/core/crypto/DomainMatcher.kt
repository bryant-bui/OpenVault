package io.openvault.app.core.crypto

import java.net.URI
import java.util.Locale

/**
 * Smart domain + Android package URI matcher shared by Vault recommendations and AutofillService.
 *
 * Bitwarden-compatible `VaultUri.match` semantics:
 * - 0 = Base domain (default when `match` is null): exact host, www-variant, then base domain.
 * - 1 = Host: only the exact host (www-variant counts).
 * - 2 = Starts with: the requested URL must start with the stored URI.
 * - 3 = Exact: the requested URL must equal the stored URI (host-exact here, see below).
 * - 4 = Regular expression: the stored URI is a regex matched against the requested URL.
 * - 5 = Never: never autofill for this URI, no matter what else matches.
 *
 * Security notes (audit H-AN-5):
 * - `Never` and the stricter modes are now actually enforced; previously `match` was only
 *   serialized and never read when deciding a match.
 * - The reverse-DNS package heuristic (`com.<brand>.*`) only scores 40 — deliberately below
 *   [AUTOFILL_THRESHOLD] — so it can never trigger an automatic fill on its own. It only
 *   surfaces inside the manual picker, where the user explicitly taps an item. Package names
 *   are not authenticated on Android, so a sideloaded app can claim any `com.<brand>.*` name.
 * - [MULTI_PART_TLDS] is a hardcoded subset of the Public Suffix List. There is no PSL
 *   library bundled in this app, so the list is maintained by hand and WILL miss new
 *   registrable suffixes (notably multi-tenant hosts such as `*.github.io`). Treat any
 *   base-domain match on an unlisted suffix with suspicion; exact-host matches are unaffected.
 */
object DomainMatcher {

    /** Bitwarden `VaultUri.match` values. */
    const val MATCH_BASE_DOMAIN = 0
    const val MATCH_HOST = 1
    const val MATCH_STARTS_WITH = 2
    const val MATCH_EXACT = 3
    const val MATCH_REGEX = 4
    const val MATCH_NEVER = 5

    /** Minimum score for an automatic fill (dataset / Credential Manager entry / TOTP auto-copy). */
    const val AUTOFILL_THRESHOLD = 75

    /** Score returned by the unauthenticated package-name heuristic — below [AUTOFILL_THRESHOLD]. */
    const val HEURISTIC_PACKAGE_SCORE = 40

    private val MULTI_PART_TLDS = setOf(
        "co.uk", "org.uk", "ac.uk", "gov.uk",
        "com.au", "net.au", "org.au",
        "com.vn", "net.vn", "org.vn", "edu.vn", "gov.vn",
        "co.jp", "ne.jp", "or.jp",
        "com.sg", "com.br", "com.cn", "co.kr", "co.in", "com.tw", "com.hk",
        "co.nz", "com.pl", "com.mx", "com.ar", "com.co",
        // Multi-tenant / public-suffix hosts: a credential for one tenant must never match
        // another tenant's subdomain. `getBaseDomain` treats these as the registrable suffix.
        "github.io", "gitlab.io",
        "vercel.app", "netlify.app", "pages.dev", "workers.dev",
        "onrender.com", "herokuapp.com", "azurewebsites.net",
        "cloudfunctions.net", "run.app", "web.app", "firebaseapp.com",
        "appspot.com", "s3.amazonaws.com", "elb.amazonaws.com",
    )

    private val IPV4_REGEX = Regex("^\\d{1,3}(\\.\\d{1,3}){3}$")
    private val SCHEME_REGEX = Regex("^[a-zA-Z][a-zA-Z0-9+.-]*://.*")

    fun parseHostname(rawUrl: String?): String? {
        if (rawUrl.isNullOrBlank()) return null
        val trimmed = rawUrl.trim()
        if (trimmed.startsWith("androidapp://", ignoreCase = true)) return null
        return runCatching {
            val withProto = if (SCHEME_REGEX.matches(trimmed)) trimmed else "https://$trimmed"
            val uri = URI(withProto)
            val scheme = uri.scheme?.lowercase(Locale.ROOT)
            if (scheme != "http" && scheme != "https") return null
            uri.host?.lowercase(Locale.ROOT)?.takeIf { it.isNotBlank() }
        }.getOrNull()
    }

    fun getBaseDomain(hostname: String): String {
        val clean = hostname.lowercase(Locale.ROOT).removePrefix("www.")
        if (clean == "localhost" || IPV4_REGEX.matches(clean) || clean.contains(':')) {
            return clean
        }
        val parts = clean.split('.').filter { it.isNotEmpty() }
        if (parts.size <= 2) return clean
        val lastTwo = parts.takeLast(2).joinToString(".")
        return if (lastTwo in MULTI_PART_TLDS && parts.size >= 3) {
            parts.takeLast(3).joinToString(".")
        } else {
            lastTwo
        }
    }

    fun extractDisplayDomain(rawUrl: String?): String {
        if (rawUrl.isNullOrBlank()) return ""
        if (rawUrl.startsWith("androidapp://", ignoreCase = true)) {
            return rawUrl.removePrefix("androidapp://")
        }
        return parseHostname(rawUrl)?.removePrefix("www.") ?: ""
    }

    /**
     * Scores how well a stored URI matches a requested web domain and/or Android packageName.
     * Returns 0 if no match; up to 100 for exact match.
     *
     * @param uriMatch the Bitwarden `VaultUri.match` of the stored URI, or null for the
     * default base-domain behaviour. `MATCH_NEVER` always returns 0.
     */
    fun scoreMatch(
        storedUri: String?,
        webDomain: String?,
        packageName: String?,
        uriMatch: Int? = null,
    ): Int {
        if (storedUri.isNullOrBlank()) return 0
        if (uriMatch == MATCH_NEVER) return 0
        val trimmed = storedUri.trim()

        // 1. Exact androidapp:// package match
        if (!packageName.isNullOrBlank() && trimmed.startsWith("androidapp://", ignoreCase = true)) {
            val storedPkg = trimmed.removePrefix("androidapp://").trim().lowercase(Locale.ROOT)
            if (storedPkg == packageName.lowercase(Locale.ROOT)) return 100
        }

        // 2. Web domain matching, honouring the stored URI's match mode.
        if (!webDomain.isNullOrBlank()) {
            val targetHost = parseHostname(webDomain)
            val storedHost = parseHostname(trimmed)
            if (targetHost != null && storedHost != null) {
                return scoreHosts(targetHost, storedHost, trimmed, webDomain, uriMatch)
            }
            // Stored URI is not a parseable web host: try regex / starts-with on raw strings.
            when (uriMatch) {
                MATCH_REGEX -> {
                    if (runCatching { Regex(trimmed).containsMatchIn(webDomain) }.getOrDefault(false)) return 100
                }
                MATCH_STARTS_WITH -> {
                    if (webDomain.startsWith(trimmed, ignoreCase = true)) return 100
                }
                else -> Unit
            }
        }

        // 3. Heuristic reverse-DNS Android package matching (e.g. com.github.android -> github.com).
        // Deliberately below AUTOFILL_THRESHOLD: package names are unauthenticated, so this
        // must never auto-fill. It only orders the manual picker.
        if (!packageName.isNullOrBlank() && webDomain.isNullOrBlank()) {
            if (uriMatch == MATCH_EXACT || uriMatch == MATCH_HOST) return 0
            val storedHost = parseHostname(trimmed) ?: return 0
            val storedBase = getBaseDomain(storedHost)
            val brandToken = storedBase.substringBefore('.')
            if (brandToken.length >= 3) {
                val pkgParts = packageName.lowercase(Locale.ROOT).split('.')
                if (pkgParts.size >= 2 && pkgParts[1] == brandToken) {
                    return HEURISTIC_PACKAGE_SCORE
                }
            }
        }

        return 0
    }

    private fun scoreHosts(
        targetHost: String,
        storedHost: String,
        storedUriRaw: String,
        webDomainRaw: String,
        uriMatch: Int?,
    ): Int {
        val exactHost = targetHost == storedHost
        val wwwHost = targetHost.removePrefix("www.") == storedHost.removePrefix("www.")
        return when (uriMatch) {
            MATCH_EXACT -> {
                // Exact URI match: the full requested URL must equal the stored URI
                // (scheme-normalised comparison; host-exact when only a host is available).
                val normalizedTarget = webDomainRaw.trim().removeSuffix("/").lowercase(Locale.ROOT)
                val normalizedStored = storedUriRaw.trim().removeSuffix("/").lowercase(Locale.ROOT)
                if (normalizedTarget == normalizedStored || exactHost) 100 else 0
            }
            MATCH_HOST -> if (exactHost) 100 else if (wwwHost) 95 else 0
            MATCH_STARTS_WITH -> {
                val normalizedTarget = webDomainRaw.trim().lowercase(Locale.ROOT)
                val normalizedStored = storedUriRaw.trim().lowercase(Locale.ROOT)
                if (normalizedTarget.startsWith(normalizedStored)) 100 else if (exactHost) 100 else 0
            }
            MATCH_REGEX -> {
                if (runCatching { Regex(storedUriRaw).containsMatchIn(webDomainRaw) }.getOrDefault(false)) 100 else 0
            }
            else -> {
                // MATCH_BASE_DOMAIN or null (default).
                if (exactHost) 100
                else if (wwwHost) 95
                else if (getBaseDomain(targetHost) == getBaseDomain(storedHost)) 75
                else 0
            }
        }
    }
}
