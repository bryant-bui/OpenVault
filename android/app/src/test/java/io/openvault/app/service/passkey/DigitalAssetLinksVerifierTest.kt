package io.openvault.app.service.passkey

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Unit tests for the Digital Asset Links statement matcher (audit H-AN-1).
 *
 * These cover the PURE matching logic only ([DigitalAssetLinksVerifier.parseAndCheck]):
 * given an assetlinks.json body, does the RP list this app + fingerprint for the
 * login-creds relation? They do NOT cover the network fetch ([verify]) and they do
 * NOT prove what Android's Credential Manager does at the system layer — that
 * still needs the on-device PoC in `android/docs/poc-passkey-autofill-verification.md`.
 */
class DigitalAssetLinksVerifierTest {

    private fun assetLinksJson(
        relation: String = "delegate_permission/common.get_login_creds",
        packageName: String = "com.example.app",
        fingerprint: String = "AA:BB:CC:DD",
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

    @Test
    fun verifiedWhenPackageAndFingerprintMatchLoginRelation() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            assetLinksJson(),
            packageName = "com.example.app",
            normalizedFingerprint = "AABBCCDD",
        )
        assertEquals(DigitalAssetLinksVerifier.VerificationResult.Verified, result)
    }

    @Test
    fun verifiedWhenFingerprintHasDifferentCasingAndNoColons() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            assetLinksJson(fingerprint = "aa:bb:cc:dd"),
            packageName = "com.example.app",
            normalizedFingerprint = "AABBCCDD",
        )
        assertEquals(DigitalAssetLinksVerifier.VerificationResult.Verified, result)
    }

    @Test
    fun verifiedViaHandleAllUrlsRelation() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            assetLinksJson(relation = "handle_all_urls"),
            packageName = "com.example.app",
            normalizedFingerprint = "AABBCCDD",
        )
        assertEquals(DigitalAssetLinksVerifier.VerificationResult.Verified, result)
    }

    @Test
    fun notVerifiedWhenFingerprintDiffers() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            assetLinksJson(),
            packageName = "com.example.app",
            normalizedFingerprint = "11223344",
        )
        assertTrue(result is DigitalAssetLinksVerifier.VerificationResult.NotVerified)
    }

    @Test
    fun notVerifiedWhenPackageDiffers() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            assetLinksJson(),
            packageName = "com.evil.app",
            normalizedFingerprint = "AABBCCDD",
        )
        assertTrue(result is DigitalAssetLinksVerifier.VerificationResult.NotVerified)
    }

    @Test
    fun notVerifiedWhenRelationIsNotLoginCreds() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            assetLinksJson(relation = "delegate_permission/common.use_as_origin"),
            packageName = "com.example.app",
            normalizedFingerprint = "AABBCCDD",
        )
        assertTrue(result is DigitalAssetLinksVerifier.VerificationResult.NotVerified)
    }

    @Test
    fun notVerifiedWhenTargetIsNotAndroidApp() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            assetLinksJson(namespace = "web"),
            packageName = "com.example.app",
            normalizedFingerprint = "AABBCCDD",
        )
        assertTrue(result is DigitalAssetLinksVerifier.VerificationResult.NotVerified)
    }

    @Test
    fun notVerifiedOnMalformedJson() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            "this is not json",
            packageName = "com.example.app",
            normalizedFingerprint = "AABBCCDD",
        )
        assertTrue(result is DigitalAssetLinksVerifier.VerificationResult.NotVerified)
    }

    @Test
    fun notVerifiedOnNonArrayJson() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            """{"relation": ["delegate_permission/common.get_login_creds"]}""",
            packageName = "com.example.app",
            normalizedFingerprint = "AABBCCDD",
        )
        assertTrue(result is DigitalAssetLinksVerifier.VerificationResult.NotVerified)
    }

    @Test
    fun notVerifiedOnEmptyStatementList() {
        val result = DigitalAssetLinksVerifier.parseAndCheck(
            "[]",
            packageName = "com.example.app",
            normalizedFingerprint = "AABBCCDD",
        )
        assertTrue(result is DigitalAssetLinksVerifier.VerificationResult.NotVerified)
    }

    @Test
    fun fingerprintNormalizationStripsColonsSpacesAndUppercases() {
        assertEquals(
            "AABBCCDD",
            io.openvault.app.core.crypto.PasskeyCryptoEngine.normalizeFingerprintHex("aa:bb cc:dd"),
        )
    }
}
