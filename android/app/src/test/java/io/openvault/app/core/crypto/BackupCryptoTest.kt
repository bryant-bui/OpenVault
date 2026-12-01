package io.openvault.app.core.crypto

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.File
import java.nio.charset.StandardCharsets
import java.util.Base64

@Serializable
private data class OvbkVectorsRoot(
    val ovbkBinary: OvbkBinaryVector,
)

@Serializable
private data class OvbkBinaryVector(
    val userKeyEncHex: String,
    val userId: String,
    val ivHex: String,
    val plaintextUtf8: String,
    val expectedVaultBackupKeyHex: String,
    val expectedKeyFingerprintHex: String,
    val expectedEnvelopeB64: String,
)

class BackupCryptoTest {

    private val json = Json { ignoreUnknownKeys = true }

    private fun loadOvbkVector(): OvbkBinaryVector {
        val candidates = listOf(
            File("../../spec/test-vectors.json"),
            File("../spec/test-vectors.json"),
            File("spec/test-vectors.json"),
        )
        val file = candidates.firstOrNull { it.exists() }
            ?: error("Could not locate spec/test-vectors.json from ${File(".").absolutePath}")
        return json.decodeFromString<OvbkVectorsRoot>(file.readText(Charsets.UTF_8)).ovbkBinary
    }

    private fun ByteArray.toHex(): String = joinToString("") { "%02x".format(it) }

    private fun String.hexToBytes(): ByteArray {
        require(length % 2 == 0)
        return ByteArray(length / 2) { i -> substring(i * 2, i * 2 + 2).toInt(16).toByte() }
    }

    @Test
    fun ovbkBinaryMatchesCrossPlatformSpecVectors() {
        val v = loadOvbkVector()
        val userKey = SymmetricKey(
            encKey = v.userKeyEncHex.hexToBytes(),
            macKey = ByteArray(32),
        )
        val derivedKey = BackupCrypto.deriveVaultBackupKey(userKey)
        assertEquals(v.expectedVaultBackupKeyHex, derivedKey.toHex())
        assertEquals(v.expectedKeyFingerprintHex, BackupCrypto.backupKeyFingerprintHex(derivedKey))

        val plaintext = v.plaintextUtf8.toByteArray(StandardCharsets.UTF_8)
        val envelope = BackupCrypto.encryptBackupPayload(
            plaintext = plaintext,
            key = derivedKey,
            userId = v.userId,
            explicitIv = v.ivHex.hexToBytes(),
        )
        assertTrue(BackupCrypto.isBinaryBackupEnvelope(envelope))
        assertEquals(v.expectedEnvelopeB64, Base64.getEncoder().encodeToString(envelope))

        val decrypted = BackupCrypto.decryptBackupPayload(envelope, derivedKey, v.userId)
        assertArrayEquals(plaintext, decrypted)
        assertEquals(v.plaintextUtf8, String(decrypted, StandardCharsets.UTF_8))
    }

    @Test
    fun rejectsWrongKeyWrongUserIdBadHeaderAndTamperedEnvelope() {
        val key = ByteArray(32) { it.toByte() }
        val otherKey = ByteArray(32) { (it + 1).toByte() }
        val userId = "user-android-ovbk-1"
        val envelope = BackupCrypto.encryptBackupPayload(
            plaintext = """{"format":"openvault-encrypted-export","version":1}""".toByteArray(StandardCharsets.UTF_8),
            key = key,
            userId = userId,
        )

        // Wrong key
        try {
            BackupCrypto.decryptBackupPayload(envelope, otherKey, userId)
            fail("Expected InvalidBackupEnvelopeException for wrong key")
        } catch (_: InvalidBackupEnvelopeException) {
            // Expected
        }

        // Wrong userId (AAD mismatch)
        try {
            BackupCrypto.decryptBackupPayload(envelope, key, "user-other")
            fail("Expected InvalidBackupEnvelopeException for wrong userId")
        } catch (_: InvalidBackupEnvelopeException) {
            // Expected
        }

        // Tampered tag/ciphertext byte
        val tampered = envelope.copyOf()
        tampered[tampered.lastIndex] = (tampered[tampered.lastIndex].toInt() xor 0xFF).toByte()
        try {
            BackupCrypto.decryptBackupPayload(tampered, key, userId)
            fail("Expected InvalidBackupEnvelopeException for tampered envelope")
        } catch (_: InvalidBackupEnvelopeException) {
            // Expected
        }

        // Bad magic header
        val badMagic = envelope.copyOf()
        badMagic[0] = 'X'.code.toByte()
        assertFalse(BackupCrypto.isBinaryBackupEnvelope(badMagic))
        try {
            BackupCrypto.decryptBackupPayload(badMagic, key, userId)
            fail("Expected InvalidBackupEnvelopeException for bad magic")
        } catch (_: InvalidBackupEnvelopeException) {
            // Expected
        }
    }
}
