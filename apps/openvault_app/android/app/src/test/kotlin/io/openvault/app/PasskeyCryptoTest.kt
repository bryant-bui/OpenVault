package io.openvault.app

import io.openvault.app.passkey.PasskeyCrypto
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.security.Signature
import java.security.interfaces.ECPublicKey

class PasskeyCryptoTest {

    @Test
    fun attestationAuthDataShape() {
        val keyPair = PasskeyCrypto.generateKeyPair()
        val credId = PasskeyCrypto.newCredentialId()
        val authData = PasskeyCrypto.authenticatorData(
            rpId = "passkeys.io",
            signCount = 0,
            attestedCredentialId = credId,
            attestedPublicKey = keyPair.public as ECPublicKey,
        )
        // rpIdHash(32) + flags(1) + signCount(4) + aaguid(16) +
        // credIdLen(2) + credId(32) + COSE key(77)
        assertEquals(32 + 1 + 4 + 16 + 2 + 32 + 77, authData.size)
        assertArrayEquals(
            PasskeyCrypto.sha256("passkeys.io".toByteArray()),
            authData.copyOfRange(0, 32),
        )
        assertEquals(0x5d, authData[32].toInt() and 0xff) // UP|UV|BE|BS|AT
        val attObj = PasskeyCrypto.attestationObject(authData)
        assertEquals(0xa3, attObj[0].toInt() and 0xff) // CBOR map(3)
    }

    @Test
    fun assertionSignatureVerifiesAndKeyRoundTrips() {
        val keyPair = PasskeyCrypto.generateKeyPair()
        val keyValue = PasskeyCrypto.privateKeyValue(keyPair)
        val loaded = PasskeyCrypto.loadPrivateKey(keyValue)
        val clientData = PasskeyCrypto.clientDataJson(
            "webauthn.get", "Y2hhbGxlbmdl", "https://passkeys.io",
        )
        assertEquals(
            "{\"type\":\"webauthn.get\",\"challenge\":\"Y2hhbGxlbmdl\"," +
                "\"origin\":\"https://passkeys.io\",\"crossOrigin\":false}",
            String(clientData, Charsets.UTF_8),
        )
        val authData = PasskeyCrypto.authenticatorData("passkeys.io", 7)
        assertEquals(0x1d, authData[32].toInt() and 0xff) // UP|UV|BE|BS
        assertEquals(7, authData[36].toInt() and 0xff)
        val signature = PasskeyCrypto.signAssertion(
            loaded, authData, PasskeyCrypto.sha256(clientData),
        )
        val verifier = Signature.getInstance("SHA256withECDSA")
        verifier.initVerify(keyPair.public)
        verifier.update(authData)
        verifier.update(PasskeyCrypto.sha256(clientData))
        assertTrue(verifier.verify(signature))
    }

    @Test
    fun b64UrlRoundTripWithoutPadding() {
        val bytes = ByteArray(32) { it.toByte() }
        val encoded = PasskeyCrypto.b64Url(bytes)
        assertTrue(!encoded.contains('=') && !encoded.contains('+'))
        assertArrayEquals(bytes, PasskeyCrypto.b64UrlDecode(encoded))
    }
}
