package io.openvault.app

import io.openvault.app.autofill.AutofillSnapshot
import io.openvault.app.autofill.AutofillSnapshotEntry
import io.openvault.app.autofill.PrivilegedBrowserAllowlist
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AutofillSnapshotTest {

    // Constructed directly: org.json is an Android stub on the JVM
    // unit-test classpath, so parse() cannot run here; matching and
    // normalisation are the logic under test.
    private fun entry(
        domains: List<String> = listOf("github.com"),
        packages: List<String> = listOf("com.github.android"),
        allowSubdomain: Boolean = true,
    ) = AutofillSnapshotEntry(
        id = "1",
        title = "GitHub",
        username = "u",
        password = "p",
        domains = domains,
        packages = packages,
        allowSubdomain = allowSubdomain,
    )

    @Test
    fun normalizeHostStripsWwwPortSchemeAndTrailingDot() {
        assertEquals("github.com", AutofillSnapshot.normalizeHost("www.GitHub.com"))
        assertEquals(
            "github.com",
            AutofillSnapshot.normalizeHost("https://www.github.com:443/login"),
        )
        assertEquals("github.com", AutofillSnapshot.normalizeHost("github.com."))
        assertEquals("", AutofillSnapshot.normalizeHost(null))
        assertEquals("", AutofillSnapshot.normalizeHost("  "))
    }

    @Test
    fun wwwMatchesSavedApexEvenWithSubdomainOff() {
        val e = entry(allowSubdomain = false)
        assertTrue(AutofillSnapshot.matches(e, "www.github.com", "com.android.chrome"))
        assertTrue(AutofillSnapshot.matches(e, "github.com", "com.android.chrome"))
    }

    @Test
    fun baseDomainMatchesAcrossSubdomains() {
        // Same registrable domain: apex, www and sibling subdomains.
        assertTrue(
            AutofillSnapshot.matches(entry(), "api.github.com", "com.android.chrome"),
        )
        val savedOnSub = entry(domains = listOf("accounts.example.com"))
        assertTrue(AutofillSnapshot.matches(savedOnSub, "example.com", null))
        assertTrue(
            AutofillSnapshot.matches(savedOnSub, "www.example.com", null),
        )
        assertTrue(
            AutofillSnapshot.matches(savedOnSub, "login.example.com", null),
        )
        assertFalse(
            AutofillSnapshot.matches(savedOnSub, "example.org", null),
        )
    }

    @Test
    fun subdomainOffMatchesExactHostOnly() {
        val e = entry(allowSubdomain = false)
        assertFalse(
            AutofillSnapshot.matches(e, "api.github.com", "com.android.chrome"),
        )
        assertTrue(AutofillSnapshot.matches(e, "github.com", null))
    }

    @Test
    fun registrableDomainRespectsPublicSuffixes() {
        assertEquals(
            "example.co.uk",
            AutofillSnapshot.registrableDomain("login.example.co.uk"),
        )
        assertEquals(
            "example.com.vn",
            AutofillSnapshot.registrableDomain("www.example.com.vn"),
        )
        assertEquals(
            "foo.github.io",
            AutofillSnapshot.registrableDomain("login.foo.github.io"),
        )
        // Different tenants / different registrable domains.
        val tenant = entry(domains = listOf("foo.github.io"))
        assertFalse(AutofillSnapshot.matches(tenant, "bar.github.io", null))
        assertTrue(
            AutofillSnapshot.matches(tenant, "login.foo.github.io", null),
        )
        val uk = entry(domains = listOf("example.co.uk"))
        assertFalse(AutofillSnapshot.matches(uk, "other.co.uk", null))
        assertTrue(AutofillSnapshot.matches(uk, "login.example.co.uk", null))
        // Bare public suffix saved must not claim every tenant.
        val suffixOnly = entry(domains = listOf("github.io"))
        assertFalse(AutofillSnapshot.matches(suffixOnly, "foo.github.io", null))
    }

    @Test
    fun ipAndSingleLabelHostsMatchExactlyOnly() {
        val ip = entry(domains = listOf("192.168.1.10"))
        assertTrue(AutofillSnapshot.matches(ip, "192.168.1.10", null))
        assertFalse(AutofillSnapshot.matches(ip, "192.168.1.11", null))
        assertFalse(AutofillSnapshot.matches(ip, "x.192.168.1.10", null))
    }

    @Test
    fun lookalikeAndSuffixHostsNeverMatch() {
        val e = entry(allowSubdomain = true)
        assertFalse(
            AutofillSnapshot.matches(e, "github.com.evil.example", "com.android.chrome"),
        )
        assertFalse(AutofillSnapshot.matches(e, "evilgithub.com", "com.android.chrome"))
        assertFalse(
            AutofillSnapshot.matches(e, "github-com.example", "com.android.chrome"),
        )
    }

    @Test
    fun nativeAppMatchesExactPackageOnly() {
        val e = entry()
        assertTrue(AutofillSnapshot.matches(e, null, "com.github.android"))
        assertFalse(AutofillSnapshot.matches(e, null, "com.github.android.evil"))
        assertFalse(AutofillSnapshot.matches(e, "", ""))
    }

    @Test
    fun rpIdMatchingIsWwwInsensitiveBothWays() {
        // passkeys.io: rpId www.passkeys.io, normalised host passkeys.io.
        assertTrue(
            AutofillSnapshot.hostMatchesRpId("passkeys.io", "www.passkeys.io"),
        )
        assertTrue(
            AutofillSnapshot.hostMatchesRpId("www.passkeys.io", "passkeys.io"),
        )
        assertTrue(
            AutofillSnapshot.hostMatchesRpId("login.example.com", "example.com"),
        )
        assertFalse(
            AutofillSnapshot.hostMatchesRpId("passkeys.io.evil.example", "passkeys.io"),
        )
        assertFalse(AutofillSnapshot.hostMatchesRpId("", "passkeys.io"))
        assertTrue(AutofillSnapshot.rpIdsEqual("www.passkeys.io", "passkeys.io"))
        assertFalse(AutofillSnapshot.rpIdsEqual("passkeys.io", "example.com"))
    }

    @Test
    fun webContextIgnoresBrowserPackage() {
        // An androidapp://com.android.chrome entry must not fill on
        // every website just because the browser package matches.
        val e = entry(domains = emptyList(), packages = listOf("com.android.chrome"))
        assertFalse(AutofillSnapshot.matches(e, "example.com", "com.android.chrome"))
        // Unknown host in a browser is an unknown site, never a
        // package-only match for the browser itself.
        assertFalse(AutofillSnapshot.matches(e, null, "com.android.chrome"))
        assertFalse(AutofillSnapshot.matches(e, "", "org.mozilla.firefox"))
        assertTrue(AutofillSnapshot.isBrowserPackage("com.android.chrome"))
        assertFalse(AutofillSnapshot.isBrowserPackage("com.github.android"))
        assertFalse(AutofillSnapshot.isBrowserPackage(null))
    }

    @Test
    fun webSchemeRefusesCleartextHttpUnlessLoopbackOrExplicitHttpEntry() {
        val httpsEntry = entry(domains = listOf("bank.com"))
        assertTrue(
            AutofillSnapshot.matches(httpsEntry, "bank.com", "com.android.chrome", webScheme = "https"),
        )
        assertFalse(
            AutofillSnapshot.matches(httpsEntry, "bank.com", "com.android.chrome", webScheme = "http"),
        )
        val localEntry = entry(domains = listOf("localhost"))
        assertTrue(
            AutofillSnapshot.matches(localEntry, "localhost", "com.android.chrome", webScheme = "http"),
        )
        val explicitHttp = AutofillSnapshotEntry(
            id = "http-1",
            title = "Internal HTTP",
            username = "u",
            password = "p",
            domains = listOf("intranet.local"),
            packages = emptyList(),
            allowSubdomain = false,
            httpAllowedDomains = setOf("intranet.local"),
        )
        assertTrue(
            AutofillSnapshot.matches(explicitHttp, "intranet.local", "com.android.chrome", webScheme = "http"),
        )
    }

    @Test
    fun resolveSubtreeWebContextRejectsConflictingDomains() {
        assertNull(
            AutofillSnapshot.resolveSubtreeWebContext(
                listOf("legit.com" to "https", "evil-ad.com" to "https"),
            ),
        )
        val ok = AutofillSnapshot.resolveSubtreeWebContext(
            listOf("legit.com" to "https", "www.legit.com" to null),
        )
        assertNotNull(ok)
        assertEquals("legit.com", ok?.first)
        assertEquals("https", ok?.second)
    }

    @Test
    fun privilegedBrowserAllowlistVerifiesPackageAndCert() {
        val json = """
            {"apps":[{"type":"android","info":{"package_name":"com.android.chrome","signatures":[
              {"build":"release","cert_fingerprint_sha256":"AA:BB:CC"}
            ]}}]}
        """.trimIndent()
        val allowlist = PrivilegedBrowserAllowlist.parse(json)
        assertTrue(
            PrivilegedBrowserAllowlist.isVerifiedBrowser("com.android.chrome", setOf("aa:bb:cc"), allowlist),
        )
        assertFalse(
            PrivilegedBrowserAllowlist.isVerifiedBrowser("com.android.chrome", setOf("11:22:33"), allowlist),
        )
        assertFalse(
            PrivilegedBrowserAllowlist.isVerifiedBrowser("com.malware.fakechrome", setOf("AA:BB:CC"), allowlist),
        )
    }

    @Test
    fun mainActivityExtractRouteTokenParsesExactTokenParam() {
        assertEquals("abc123", AutofillSnapshot.extractRouteToken("/autofill/picker?domain=a.com&token=abc123&x=1"))
        assertEquals("only", AutofillSnapshot.extractRouteToken("/autofill/picker?token=only"))
        assertNull(AutofillSnapshot.extractRouteToken("/autofill/picker?token="))
        assertNull(AutofillSnapshot.extractRouteToken("/autofill/picker?mytoken=spoof"))
        assertNull(AutofillSnapshot.extractRouteToken(null))
    }
}
