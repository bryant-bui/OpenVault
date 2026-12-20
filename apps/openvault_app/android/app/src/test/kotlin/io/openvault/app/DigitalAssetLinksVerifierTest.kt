package io.openvault.app

import io.openvault.app.passkey.DigitalAssetLinksVerifier
import io.openvault.app.passkey.PasskeyCrypto
import io.openvault.app.passkey.PasskeyOriginResolver
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Native-app passkey association checks: statement matching must be
 * exact (package, fingerprint, relation, namespace) and fail closed
 * on anything malformed. Network fetch is not covered here.
 */
class DigitalAssetLinksVerifierTest {

    private val fingerprint =
        "AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99:" +
            "AA:BB:CC:DD:EE:FF:00:11:22:33:44:55:66:77:88:99"
    private val normalized =
        setOf(DigitalAssetLinksVerifier.normalizeFingerprint(fingerprint)!!)

    private fun assetLinks(
        relation: String = "delegate_permission/common.get_login_creds",
        packageName: String = "com.example.app",
        fingerprint: String = this.fingerprint,
        namespace: String = "android_app",
    ): String = """
        [{
          "relation": ["$relation"],
          "target": {
            "namespace": "$namespace",
            "package_name": "$packageName",
            "sha256_cert_fingerprints": ["$fingerprint"]
          }
        }]
    """.trimIndent()

    private fun check(
        body: String,
        packageName: String = "com.example.app",
        fingerprints: Set<String> = normalized,
    ) = DigitalAssetLinksVerifier.parseAndCheck(
        body, packageName, fingerprints,
    )

    @Test
    fun verifiedOnExactPackageFingerprintAndRelation() {
        assertEquals(
            DigitalAssetLinksVerifier.Result.Verified,
            check(assetLinks()),
        )
    }

    @Test
    fun verifiedWithLowercaseUnseparatedFingerprint() {
        val body = assetLinks(
            fingerprint = fingerprint.replace(":", "").lowercase(),
        )
        assertEquals(
            DigitalAssetLinksVerifier.Result.Verified, check(body),
        )
    }

    @Test
    fun rejectedWhenPackageDiffersByCaseOrSuffix() {
        // Package names are case-sensitive and must match exactly:
        // lookalikes must not inherit another app's association.
        assertTrue(
            check(assetLinks(), "Com.Example.App")
                is DigitalAssetLinksVerifier.Result.Rejected,
        )
        assertTrue(
            check(assetLinks(packageName = "com.example.app.evil"))
                is DigitalAssetLinksVerifier.Result.Rejected,
        )
        assertTrue(
            check(assetLinks(), "com.example.app.evil")
                is DigitalAssetLinksVerifier.Result.Rejected,
        )
        assertTrue(
            check(assetLinks(packageName = "example.app"))
                is DigitalAssetLinksVerifier.Result.Rejected,
        )
    }

    @Test
    fun rejectedWhenFingerprintDiffersOrMalformed() {
        val other = "11:" + fingerprint.substring(3)
        assertTrue(
            check(assetLinks(fingerprint = other))
                is DigitalAssetLinksVerifier.Result.Rejected,
        )
        assertTrue(
            check(assetLinks(fingerprint = "AA:BB:CC"))
                is DigitalAssetLinksVerifier.Result.Rejected,
        )
        assertTrue(
            check(assetLinks(), fingerprints = emptySet())
                is DigitalAssetLinksVerifier.Result.Rejected,
        )
    }

    @Test
    fun rejectedForOtherRelationsAndNamespaces() {
        assertTrue(
            check(assetLinks(relation = "handle_all_urls"))
                is DigitalAssetLinksVerifier.Result.Rejected,
        )
        assertTrue(
            check(
                assetLinks(
                    relation = "delegate_permission/common.use_as_origin",
                ),
            ) is DigitalAssetLinksVerifier.Result.Rejected,
        )
        assertTrue(
            check(assetLinks(namespace = "web"))
                is DigitalAssetLinksVerifier.Result.Rejected,
        )
    }

    @Test
    fun rejectedOnMalformedDocuments() {
        for (body in listOf(
            "not json",
            "{}",
            "[]",
            "[{\"relation\":[]}]",
            // Duplicate keys: never guess which value the RP meant.
            "[{\"relation\":[\"delegate_permission/common.get_login_creds\"]," +
                "\"relation\":[],\"target\":{}}]",
            assetLinks() + " trailing",
        )) {
            assertTrue(
                body,
                check(body)
                    is DigitalAssetLinksVerifier.Result.Rejected,
            )
        }
    }

    @Test
    fun includeStatementsAreCollectedNotTrusted() {
        val includes = mutableListOf<String>()
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            "[{\"include\":\"https://example.com/assetlinks.json\"}]",
            "com.example.app", normalized, includes,
        )
        assertTrue(
            result is DigitalAssetLinksVerifier.Result.Rejected,
        )
        assertEquals(
            listOf("https://example.com/assetlinks.json"), includes,
        )
    }

    @Test
    fun includeUrlSanitization() {
        assertEquals(
            "https://example.com/a/b.json",
            DigitalAssetLinksVerifier.sanitizeIncludeUrl(
                "https://example.com/a/b.json",
            ),
        )
        for (bad in listOf(
            "http://example.com/a.json",
            "https://user@example.com/a.json",
            "https://example.com:8443/a.json",
            "https://example.com/a.json#frag",
            "https://localhost/a.json",
            "not a url",
        )) {
            assertEquals(bad, null,
                DigitalAssetLinksVerifier.sanitizeIncludeUrl(bad))
        }
    }

    @Test
    fun rpIdValidation() {
        for (good in listOf(
            "example.com", "accounts.example.co.uk",
            "xn--nxasmq6b.example", "a-b.example-domain.com",
        )) {
            assertTrue(good, DigitalAssetLinksVerifier.isValidRpId(good))
        }
        for (bad in listOf(
            "", "example", "EXAMPLE.com", "example.com.",
            ".example.com", "example..com", "-example.com",
            "example-.com", "exam ple.com", "example.com/path",
            "example.com:443", "127.0.0.1", "exam_ple.com",
            "https://example.com",
        )) {
            assertFalse(bad, DigitalAssetLinksVerifier.isValidRpId(bad))
        }
    }

    @Test
    fun packageNameValidation() {
        assertTrue(
            DigitalAssetLinksVerifier.isValidPackageName("com.example.app"),
        )
        for (bad in listOf(
            "", "com.example.app ", "com..app", "1com.example",
            "com.example-app", "com/example/app",
        )) {
            assertFalse(
                bad, DigitalAssetLinksVerifier.isValidPackageName(bad),
            )
        }
    }

    @Test
    fun fingerprintNormalizationRequiresSha256() {
        assertEquals(
            fingerprint.replace(":", ""),
            DigitalAssetLinksVerifier.normalizeFingerprint(fingerprint),
        )
        assertEquals(
            null, DigitalAssetLinksVerifier.normalizeFingerprint("AA:BB"),
        )
        assertEquals(
            null,
            DigitalAssetLinksVerifier.normalizeFingerprint(
                "ZZ".repeat(32),
            ),
        )
    }

    @Test
    fun androidApkKeyHashOriginVector() {
        // SHA-256 of empty input, base64url without padding.
        assertEquals(
            "android:apk-key-hash:" +
                "47DEQpj8HBSa-_TImW-5JCeuQeRkm5NMpJWZG3hSuFU",
            PasskeyOriginResolver.computeAndroidApkKeyHashOrigin(
                ByteArray(0),
            ),
        )
    }

    @Test
    fun nativeClientDataIncludesPackageNameWebDoesNot() {
        val native = String(
            PasskeyCrypto.clientDataJson(
                "webauthn.get", "Y2hhbGxlbmdl",
                "android:apk-key-hash:abc", "com.example.app",
            ),
            Charsets.UTF_8,
        )
        assertEquals(
            "{\"type\":\"webauthn.get\",\"challenge\":\"Y2hhbGxlbmdl\"," +
                "\"origin\":\"android:apk-key-hash:abc\"," +
                "\"crossOrigin\":false," +
                "\"androidPackageName\":\"com.example.app\"}",
            native,
        )
        val web = String(
            PasskeyCrypto.clientDataJson(
                "webauthn.get", "Y2hhbGxlbmdl", "https://example.com",
            ),
            Charsets.UTF_8,
        )
        assertFalse(web.contains("androidPackageName"))
    }
}
