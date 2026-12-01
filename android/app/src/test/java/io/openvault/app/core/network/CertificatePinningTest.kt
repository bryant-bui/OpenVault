package io.openvault.app.core.network

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Base64

/**
 * Unit tests for the pure certificate-pinning helpers (audit M-AN-1).
 * These do NOT test the live TLS handshake — that needs a real server and the
 * pins from `android/docs/certificate-pinning.md`.
 */
class CertificatePinningTest {

    private fun validPin(bytes: ByteArray = ByteArray(32)): String =
        "sha256/" + Base64.getEncoder().encodeToString(bytes)

    @Test
    fun hostOfExtractsLowercaseHost() {
        assertEquals("vault.example.com", CertificatePinning.hostOf("https://VAULT.example.com/"))
        assertEquals("localhost", CertificatePinning.hostOf("http://localhost:8787"))
        assertNull(CertificatePinning.hostOf("not a url"))
        assertNull(CertificatePinning.hostOf(""))
    }

    @Test
    fun validatePinAccepts32ByteSha256() {
        assertTrue(CertificatePinning.validatePin(validPin()))
        assertTrue(CertificatePinning.validatePin("  " + validPin(ByteArray(32) { 0x7F }) + "  "))
    }

    @Test
    fun validatePinRejectsWrongShape() {
        assertFalse(CertificatePinning.validatePin("sha256/" + Base64.getEncoder().encodeToString(ByteArray(31))))
        assertFalse(CertificatePinning.validatePin("sha256/AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA")) // 43 chars
        assertFalse(CertificatePinning.validatePin("sha1/" + Base64.getEncoder().encodeToString(ByteArray(32))))
        assertFalse(CertificatePinning.validatePin("sha256/not-base64!!!"))
        assertFalse(CertificatePinning.validatePin(""))
        assertFalse(CertificatePinning.validatePin("sha256/"))
    }

    @Test
    fun parsePinConfigTextAcceptsMultipleHostsCommentsAndBlanks() {
        val pinA = validPin()
        val pinB = validPin(ByteArray(32) { 1 })
        val text = """
            # comment line
            vault.example.com $pinA, $pinB

            api.example.com $pinA
        """.trimIndent()
        val parsed = CertificatePinning.parsePinConfigText(text)
        assertEquals(listOf(pinA, pinB), parsed["vault.example.com"])
        assertEquals(listOf(pinA), parsed["api.example.com"])
    }

    @Test
    fun parsePinConfigTextDeduplicatesPins() {
        val pin = validPin()
        val parsed = CertificatePinning.parsePinConfigText("vault.example.com $pin, $pin")
        assertEquals(listOf(pin), parsed["vault.example.com"])
    }

    @Test
    fun parsePinConfigTextRejectsBadLines() {
        try {
            CertificatePinning.parsePinConfigText("vault.example.com")
            throw AssertionError("expected IllegalArgumentException for a line without pins")
        } catch (_: IllegalArgumentException) {
            // expected
        }
        try {
            CertificatePinning.parsePinConfigText("vault.example.com sha256/short")
            throw AssertionError("expected IllegalArgumentException for a malformed pin")
        } catch (_: IllegalArgumentException) {
            // expected
        }
    }

    @Test
    fun buildPinnerNeedsAtLeastOneValidPin() {
        assertNotNull(CertificatePinning.buildPinner("vault.example.com", listOf(validPin())))
        assertNull(CertificatePinning.buildPinner("vault.example.com", emptyList()))
        assertNull(CertificatePinning.buildPinner("vault.example.com", listOf("sha256/short")))
    }

    @Test
    fun needsBackupPinFlagsSinglePinHosts() {
        assertTrue(CertificatePinning.needsBackupPin(listOf(validPin())))
        assertFalse(CertificatePinning.needsBackupPin(listOf(validPin(), validPin(ByteArray(32) { 2 }))))
        assertTrue(CertificatePinning.needsBackupPin(emptyList()))
    }

    @Test
    fun opensslPinCommandTargetsGivenHost() {
        val cmd = CertificatePinning.opensslPinCommand("vault.example.com")
        assertTrue(cmd.contains("vault.example.com:443"))
        assertTrue(cmd.contains("openssl s_client"))
        assertTrue(cmd.contains("openssl dgst -sha256"))
    }

    @Test
    fun defaultPinsIsEmptyByDesign() {
        assertTrue(CertificatePinning.DEFAULT_PINS.isEmpty())
    }

    @Test
    fun buildMultiHostPinnerHandlesValidAndInvalidEntries() {
        val pinA = validPin(ByteArray(32) { 1 })
        val pinB = validPin(ByteArray(32) { 2 })

        val pinner = CertificatePinning.buildMultiHostPinner(
            mapOf(
                "Vault.example.com." to listOf(pinA, "sha256/short"),
                "api.example.com" to listOf(pinB),
                "   " to listOf(pinA),
            ),
        )
        assertNotNull(pinner)

        assertNull(CertificatePinning.buildMultiHostPinner(emptyMap()))
        assertNull(
            CertificatePinning.buildMultiHostPinner(
                mapOf(
                    "vault.example.com" to listOf("sha256/invalid"),
                    "" to listOf(pinA),
                ),
            ),
        )
    }
}
