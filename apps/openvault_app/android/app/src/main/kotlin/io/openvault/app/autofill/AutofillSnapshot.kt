package io.openvault.app.autofill

import org.json.JSONArray

/**
 * One login from the in-RAM autofill snapshot Flutter pushes while the
 * vault is unlocked (see OpenVaultAutofillService.ramAutofillSnapshotJson).
 * Never persisted: no SharedPreferences / disk copy of these values.
 */
data class SnapshotPasskey(
    val credentialId: String,
    val rpId: String,
    val rpName: String,
    val userName: String,
    val userDisplayName: String,
    val userHandle: String,
    /** Base64url PKCS#8 ES256 private key, RAM only. */
    val keyValue: String,
    val counter: Int,
    val discoverable: Boolean,
)

data class AutofillSnapshotEntry(
    val id: String,
    val title: String,
    val username: String,
    val password: String,
    val domains: List<String>,
    val packages: List<String>,
    val allowSubdomain: Boolean,
    val passkeys: List<SnapshotPasskey> = emptyList(),
    val httpAllowedDomains: Set<String> = emptySet(),
)

/**
 * Shared snapshot parsing + exact matching for the AutofillService and
 * the Credential Manager provider, so both surfaces apply identical
 * domain/package rules.
 *
 * Host matching is base-domain after normalisation (case, scheme,
 * port, trailing dot and a leading "www." are not significant):
 * hosts sharing one registrable domain match, so a login saved for
 * accounts.example.com fills on example.com / www.example.com /
 * login.example.com, as in the legacy app. Registrable-domain
 * extraction is public-suffix aware (bounded list below plus the
 * generic co/com/net/org/edu/gov/ac/ne/or.<ccTLD> rule), so
 * foo.github.io never matches bar.github.io and a.example.co.uk
 * never matches b.other.co.uk. Lookalike/suffix hosts
 * (evilgithub.com, github.com.evil.example) never match. IP
 * literals and single-label hosts match exactly only.
 * allowSubdomain carries the global Settings → Security toggle
 * (default on): on = base-domain matching, off = exact/www host only.
 *
 * Package matching is exact and empty values never match. A known
 * browser package never matches package-only: with no web host the
 * site is unknown, so an androidapp://com.android.chrome entry
 * must not fill (or be created) for an unidentified page.
 */
object AutofillSnapshot {

    fun parse(json: String): List<AutofillSnapshotEntry> {
        val array = runCatching { JSONArray(json) }.getOrElse { JSONArray() }
        val entries = mutableListOf<AutofillSnapshotEntry>()
        for (i in 0 until array.length()) {
            val obj = array.optJSONObject(i) ?: continue
            val packages = mutableListOf<String>()
            fun addPackage(raw: String) {
                val pkg = raw.trim()
                if (pkg.isNotEmpty() && packages.none { it.equals(pkg, true) }) {
                    packages.add(pkg)
                }
            }
            val domains = mutableListOf<String>()
            val httpAllowedDomains = mutableSetOf<String>()
            fun addDomain(raw: String) {
                // An androidapp:// URI is a package, not a host:
                // normalising it to a "domain" would both break
                // native-app matching and risk browser-package
                // entries being treated as a site.
                val trimmed = raw.trim()
                if (trimmed.startsWith("androidapp://", ignoreCase = true)) {
                    addPackage(
                        trimmed.substring(13).substringBefore('/'),
                    )
                    return
                }
                val host = normalizeHost(raw)
                if (host.isNotEmpty()) {
                    if (host !in domains) domains.add(host)
                    if (trimmed.startsWith("http://", ignoreCase = true)) {
                        httpAllowedDomains.add(host)
                    }
                }
            }
            addDomain(obj.optString("domain"))
            obj.optJSONArray("domains")?.let { arr ->
                for (j in 0 until arr.length()) addDomain(arr.optString(j))
            }
            addPackage(obj.optString("packageName"))
            obj.optJSONArray("packages")?.let { arr ->
                for (j in 0 until arr.length()) addPackage(arr.optString(j))
            }
            val passkeys = mutableListOf<SnapshotPasskey>()
            obj.optJSONArray("passkeys")?.let { arr ->
                for (j in 0 until arr.length()) {
                    val pk = arr.optJSONObject(j) ?: continue
                    val credId = pk.optString("credentialId")
                    val keyValue = pk.optString("keyValue")
                    if (credId.isEmpty() || keyValue.isEmpty()) continue
                    passkeys.add(
                        SnapshotPasskey(
                            credentialId = credId,
                            rpId = pk.optString("rpId").lowercase(),
                            rpName = pk.optString("rpName"),
                            userName = pk.optString("userName"),
                            userDisplayName = pk.optString("userDisplayName"),
                            userHandle = pk.optString("userHandle"),
                            keyValue = keyValue,
                            counter = pk.optInt("counter", 0),
                            discoverable = pk.optBoolean("discoverable", true),
                        ),
                    )
                }
            }
            val title = obj.optString("title")
            val username = obj.optString("username")
            entries.add(
                AutofillSnapshotEntry(
                    // Flutter sends the vault item id; the fallback only
                    // needs to be stable within one snapshot sync.
                    id = obj.optString("id").ifEmpty {
                        "snapshot-$i-${title.hashCode()}-${username.hashCode()}"
                    },
                    title = title,
                    username = username,
                    password = obj.optString("password"),
                    domains = domains,
                    packages = packages,
                    allowSubdomain = obj.optBoolean("allowSubdomain", true),
                    passkeys = passkeys,
                    httpAllowedDomains = httpAllowedDomains,
                ),
            )
        }
        return entries
    }

    /** Normalises a host/origin/URL to a bare host, or "" if none. */
    fun normalizeHost(raw: String?): String {
        if (raw.isNullOrBlank()) return ""
        var host = raw.trim().lowercase()
        val schemeEnd = host.indexOf("://")
        if (schemeEnd >= 0) host = host.substring(schemeEnd + 3)
        // Strip any userinfo, path, query and fragment.
        host = host.substringAfterLast('@')
        host = host.substringBefore('/').substringBefore('?').substringBefore('#')
        // Strip port (but keep a bare IPv6 literal intact enough to
        // simply never equal a saved domain).
        if (!host.startsWith("[")) host = host.substringBefore(':')
        host = host.trimEnd('.')
        if (host.startsWith("www.")) host = host.substring(4)
        return host
    }

    /**
     * WebAuthn rpId vs origin host. A leading "www." is not
     * significant on either side: passkeys.io serves the ceremony
     * from www.passkeys.io with rpId "www.passkeys.io", while the
     * autofill host normalisation strips "www." to "passkeys.io" —
     * comparing those verbatim rejected every create/get with a
     * SecurityError before the confirmation sheet ever appeared.
     * Chrome itself enforces rpId being a registrable suffix of the
     * real origin, and authData always hashes the exact rpId from
     * the request, so www-equivalence here cannot sign for a
     * different site.
     */
    fun hostMatchesRpId(hostRaw: String?, rpIdRaw: String?): Boolean {
        val host = normalizeHost(hostRaw)
        val rpId = normalizeHost(rpIdRaw)
        return host.isNotEmpty() && rpId.isNotEmpty() &&
            (host == rpId || host.endsWith(".$rpId"))
    }

    /** Stored passkey rpId vs requested rpId, www-insensitive. */
    fun rpIdsEqual(a: String?, b: String?): Boolean {
        val left = normalizeHost(a)
        val right = normalizeHost(b)
        return left.isNotEmpty() && left == right
    }

    /**
     * Browser packages from autofill_service_config.xml
     * compatibility-package entries; keep the two lists in sync.
     * These must never match (or be saved) package-only: without a
     * web host the actual site is unknown.
     */
    val BROWSER_PACKAGES: Set<String> = setOf(
        "com.android.chrome", "com.chrome.beta", "com.chrome.dev",
        "com.chrome.canary", "org.chromium.chrome",
        "com.microsoft.emmx", "com.microsoft.emmx.beta",
        "com.microsoft.emmx.dev", "com.microsoft.emmx.canary",
        "com.brave.browser", "com.brave.browser_beta",
        "com.brave.browser_nightly", "com.sec.android.app.sbrowser",
        "com.sec.android.app.sbrowser.beta", "org.mozilla.firefox",
        "org.mozilla.firefox_beta", "org.mozilla.fenix",
        "org.mozilla.focus", "org.mozilla.klar", "com.opera.browser",
        "com.opera.browser.beta", "com.opera.mini.native",
        "com.opera.gx", "com.vivaldi.browser",
        "com.duckduckgo.mobile.android", "com.kiwibrowser.browser",
        "com.coccoc.trinhduyet", "com.yandex.browser",
        "com.naver.whale", "net.quetta.browser",
        "net.waterfox.android.release", "com.amazon.cloud9",
    )

    fun isBrowserPackage(packageName: String?): Boolean {
        val pkg = packageName?.trim()?.lowercase().orEmpty()
        return pkg.isNotEmpty() && pkg in BROWSER_PACKAGES
    }

    // Bounded public-suffix set: shared-hosting / private suffixes
    // where each subdomain is a different tenant. Country-code
    // second levels (co.uk, com.vn, ...) are covered generically in
    // publicSuffixOf, so they are not listed one by one. Erring
    // towards listing a suffix only narrows matching, never widens.
    private val MULTI_LEVEL_SUFFIXES: Set<String> = setOf(
        "github.io", "gitlab.io", "bitbucket.io", "gitbook.io",
        "readthedocs.io", "neocities.org", "sourceforge.net",
        "herokuapp.com", "netlify.app", "vercel.app", "now.sh",
        "firebaseapp.com", "web.app", "appspot.com", "pages.dev",
        "workers.dev", "r2.dev", "azurewebsites.net",
        "cloudfront.net", "s3.amazonaws.com", "blogspot.com",
        "wordpress.com", "tumblr.com", "myshopify.com",
        "atlassian.net", "ngrok.io", "ngrok-free.app",
        "trycloudflare.com", "glitch.me", "repl.co", "replit.app",
        "streamlit.app", "hf.space", "surge.sh", "k12.ca.us",
        "gc.ca", "sch.uk", "nhs.uk", "police.uk",
    )

    private val CC_SECOND_LEVELS: Set<String> = setOf(
        "co", "com", "net", "org", "edu", "gov", "ac", "ne", "or",
        "sch", "mil", "gob", "go",
    )

    /** Public suffix of a normalised host, or "" if none applies. */
    private fun publicSuffixOf(host: String): String {
        val labels = host.split('.')
        if (labels.size < 2) return ""
        // Longest listed suffix wins (s3.amazonaws.com over com).
        for (take in minOf(3, labels.size) downTo 2) {
            val candidate = labels.takeLast(take).joinToString(".")
            if (candidate in MULTI_LEVEL_SUFFIXES) return candidate
        }
        // Generic ccTLD second level: com.vn, co.uk, org.au, ...
        if (labels.size >= 3 && labels.last().length == 2 &&
            labels[labels.size - 2] in CC_SECOND_LEVELS
        ) {
            return labels.takeLast(2).joinToString(".")
        }
        return labels.last()
    }

    /**
     * Registrable (base) domain of a host: public suffix plus one
     * label. IP literals, single-label hosts and a bare public
     * suffix return themselves, so they only ever match exactly.
     */
    fun registrableDomain(raw: String?): String {
        val host = normalizeHost(raw)
        if (host.isEmpty()) return ""
        val labels = host.split('.')
        val isIpv4 = labels.size == 4 &&
            labels.all { label ->
                label.isNotEmpty() && label.all { c -> c.isDigit() }
            }
        if (isIpv4 || host.startsWith("[") || labels.size < 2) return host
        val suffix = publicSuffixOf(host)
        val suffixLabels = if (suffix.isEmpty()) 1 else suffix.count { it == '.' } + 1
        if (labels.size <= suffixLabels) return host
        return labels.takeLast(suffixLabels + 1).joinToString(".")
    }

    fun hostMatches(entry: AutofillSnapshotEntry, currentHostRaw: String?): Boolean {
        val current = normalizeHost(currentHostRaw)
        if (current.isEmpty()) return false
        val currentBase = registrableDomain(current)
        return entry.domains.any { saved ->
            current == saved ||
                (entry.allowSubdomain &&
                    currentBase.isNotEmpty() &&
                    currentBase == registrableDomain(saved) &&
                    // A bare public suffix (github.io) as the saved
                    // domain must not claim every tenant under it.
                    saved != publicSuffixOf(saved))
        }
    }

    fun packageMatches(entry: AutofillSnapshotEntry, targetPackage: String?): Boolean {
        val target = targetPackage?.trim().orEmpty()
        if (target.isEmpty()) return false
        return entry.packages.any { it.equals(target, ignoreCase = true) }
    }

    /**
     * Web context (host known) matches on host only: a browser package
     * must not turn an androidapp:// entry into a fill for every site.
     * Refuses cleartext http webScheme unless the host is loopback or
     * the saved entry explicitly used http://.
     * Native-app context (no host) matches on exact package only,
     * and never for a browser package, where "no host" means the
     * site is unknown rather than "the browser app itself".
     */
    fun matches(
        entry: AutofillSnapshotEntry,
        currentHostRaw: String?,
        targetPackage: String?,
        webScheme: String? = null,
    ): Boolean {
        val host = normalizeHost(currentHostRaw)
        return if (host.isNotEmpty()) {
            if (!webScheme.isNullOrBlank() &&
                !webScheme.equals("https", ignoreCase = true) &&
                host != "localhost" &&
                host != "127.0.0.1" &&
                host !in entry.httpAllowedDomains
            ) {
                false
            } else {
                hostMatches(entry, host)
            }
        } else if (isBrowserPackage(targetPackage)) {
            false
        } else {
            packageMatches(entry, targetPackage)
        }
    }

    /** Extracts the exact `token` query parameter from an internal auth route. */
    fun extractRouteToken(route: String?): String? {
        if (route.isNullOrEmpty()) return null
        val query = route.substringAfter('?', "")
        if (query.isEmpty()) return null
        for (part in query.split('&')) {
            val eq = part.indexOf('=')
            if (eq > 0 && part.substring(0, eq) == "token") {
                val raw = part.substring(eq + 1)
                return if (raw.isEmpty()) null else raw
            }
        }
        return null
    }

    /**
     * Resolves a single (webDomain, webScheme) pair across selected login
     * nodes. Returns null if selected nodes belong to conflicting web
     * domains (e.g. a cross-origin iframe inside a parent login page).
     */
    fun resolveSubtreeWebContext(
        nodeContexts: List<Pair<String?, String?>>,
    ): Pair<String?, String?>? {
        var resolvedDomain: String? = null
        var resolvedScheme: String? = null
        for ((rawDomain, rawScheme) in nodeContexts) {
            val host = normalizeHost(rawDomain)
            if (host.isEmpty()) continue
            if (resolvedDomain == null) {
                resolvedDomain = rawDomain
                resolvedScheme = rawScheme?.lowercase()?.takeIf { it.isNotBlank() }
            } else if (normalizeHost(resolvedDomain) != host) {
                return null
            } else if (resolvedScheme == null && !rawScheme.isNullOrBlank()) {
                resolvedScheme = rawScheme.lowercase()
            }
        }
        return resolvedDomain to resolvedScheme
    }
}

/**
 * Parses `res/raw/privileged_browsers.json` into package -> uppercase SHA-256
 * cert fingerprints so AutofillService trusts `webDomain` only from verified
 * browser packages, never from arbitrary native apps calling `setWebDomain`.
 */
object PrivilegedBrowserAllowlist {
    private val PACKAGE_RE = Regex(""""package_name"\s*:\s*"([^"]+)"""")
    private val CERT_RE = Regex(""""cert_fingerprint_sha256"\s*:\s*"([^"]+)"""")

    fun parse(json: String): Map<String, Set<String>> {
        val result = mutableMapOf<String, MutableSet<String>>()
        val pkgMatches = PACKAGE_RE.findAll(json).toList()
        for ((idx, m) in pkgMatches.withIndex()) {
            val pkg = m.groupValues[1].trim()
            if (pkg.isEmpty()) continue
            val blockEnd = pkgMatches.getOrNull(idx + 1)?.range?.first ?: json.length
            val block = json.substring(m.range.last, blockEnd)
            val certs = CERT_RE.findAll(block)
                .map { it.groupValues[1].trim().uppercase() }
                .filter { it.isNotEmpty() }
                .toSet()
            if (certs.isNotEmpty()) {
                result.getOrPut(pkg) { mutableSetOf() }.addAll(certs)
            }
        }
        return result
    }

    fun isVerifiedBrowser(
        packageName: String?,
        certFingerprints: Set<String>,
        allowlist: Map<String, Set<String>>,
    ): Boolean {
        if (packageName.isNullOrBlank() || certFingerprints.isEmpty()) return false
        val expected = allowlist[packageName] ?: return false
        return certFingerprints.any { it.uppercase() in expected }
    }
}
