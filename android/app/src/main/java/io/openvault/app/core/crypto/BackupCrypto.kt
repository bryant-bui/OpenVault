package io.openvault.app.core.crypto

import java.nio.charset.StandardCharsets
import java.security.GeneralSecurityException
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class InvalidBackupEnvelopeException(message: String) : IllegalArgumentException(message)

/**
 * Canonical `OVBK:v1` binary encrypted backup primitive matching
 * `spec/crypto-spec.md` §9.7 and `@openvault/crypto-core` (`backup-key.ts`).
 *
 * Wire format:
 * `magic "OVBK" (4B) || version 0x01 (1B) || suite 0x01 AES-256-GCM (1B) || IV (12B) || ciphertext || tag (16B)`
 * AAD: `UTF8("OVBK:v1:" + userId)`
 */
object BackupCrypto {
    val BACKUP_ENVELOPE_MAGIC = byteArrayOf(0x4f, 0x56, 0x42, 0x4b) // "OVBK"
    const val BACKUP_ENVELOPE_VERSION: Byte = 0x01
    const val BACKUP_ENVELOPE_SUITE_AES256_GCM: Byte = 0x01
    const val BACKUP_ENVELOPE_HEADER_BYTES = 18
    const val BACKUP_ENVELOPE_IV_BYTES = 12
    const val BACKUP_ENVELOPE_TAG_BYTES = 16
    const val BACKUP_ENVELOPE_OVERHEAD_BYTES =
        BACKUP_ENVELOPE_HEADER_BYTES + BACKUP_ENVELOPE_TAG_BYTES
    const val BACKUP_KEY_BYTES = 32
    const val BACKUP_VAULT_KEY_HKDF_INFO = "OVBK:v1:user-key"
    const val MAX_BACKUP_PLAINTEXT_BYTES = 25 * 1024 * 1024

    private val secureRandom = SecureRandom()

    /**
     * Derives the 32-byte vault backup key via raw RFC 5869 HKDF-Expand:
     * `HMAC-SHA256(userKey.encKey, UTF8("OVBK:v1:user-key") || 0x01)`.
     */
    fun deriveVaultBackupKey(userKey: SymmetricKey): ByteArray {
        val info = BACKUP_VAULT_KEY_HKDF_INFO.toByteArray(StandardCharsets.UTF_8)
        val input = ByteArray(info.size + 1)
        System.arraycopy(info, 0, input, 0, info.size)
        input[info.size] = 0x01
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(userKey.encKey, "HmacSHA256"))
        return mac.doFinal(input)
    }

    /** Computes lowercase SHA-256 hex fingerprint (64 chars) of a 32-byte backup key. */
    fun backupKeyFingerprintHex(key: ByteArray): String {
        require(key.size == BACKUP_KEY_BYTES) {
            "Backup key must be $BACKUP_KEY_BYTES bytes, got ${key.size}"
        }
        val digest = MessageDigest.getInstance("SHA-256").digest(key)
        return digest.joinToString("") { "%02x".format(it) }
    }

    /** Checks whether [bytes] starts with a syntactically valid `OVBK` v1 header. */
    fun isBinaryBackupEnvelope(bytes: ByteArray): Boolean {
        if (bytes.size < BACKUP_ENVELOPE_OVERHEAD_BYTES) return false
        for (i in BACKUP_ENVELOPE_MAGIC.indices) {
            if (bytes[i] != BACKUP_ENVELOPE_MAGIC[i]) return false
        }
        return bytes[4] == BACKUP_ENVELOPE_VERSION &&
            bytes[5] == BACKUP_ENVELOPE_SUITE_AES256_GCM
    }

    fun buildBackupEnvelopeAad(userId: String): ByteArray {
        require(userId.isNotEmpty()) { "Backup envelope AAD requires a non-empty userId" }
        return "OVBK:v1:$userId".toByteArray(StandardCharsets.UTF_8)
    }

    /**
     * Seals [plaintext] under [key] and binds it to [userId] via AES-256-GCM AAD.
     * Caller owns [key] and should zeroize it after use.
     */
    fun encryptBackupPayload(
        plaintext: ByteArray,
        key: ByteArray,
        userId: String,
        explicitIv: ByteArray? = null,
    ): ByteArray {
        require(key.size == BACKUP_KEY_BYTES) {
            "Backup key must be $BACKUP_KEY_BYTES bytes, got ${key.size}"
        }
        require(plaintext.size <= MAX_BACKUP_PLAINTEXT_BYTES) {
            "Backup payload exceeds maximum allowed size ($MAX_BACKUP_PLAINTEXT_BYTES bytes)"
        }
        val iv = explicitIv ?: ByteArray(BACKUP_ENVELOPE_IV_BYTES).also { secureRandom.nextBytes(it) }
        require(iv.size == BACKUP_ENVELOPE_IV_BYTES) {
            "Backup envelope IV must be $BACKUP_ENVELOPE_IV_BYTES bytes, got ${iv.size}"
        }
        val aad = buildBackupEnvelopeAad(userId)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(
            Cipher.ENCRYPT_MODE,
            SecretKeySpec(key, "AES"),
            GCMParameterSpec(BACKUP_ENVELOPE_TAG_BYTES * 8, iv),
        )
        cipher.updateAAD(aad)
        val ctAndTag = cipher.doFinal(plaintext)

        val out = ByteArray(BACKUP_ENVELOPE_HEADER_BYTES + ctAndTag.size)
        System.arraycopy(BACKUP_ENVELOPE_MAGIC, 0, out, 0, BACKUP_ENVELOPE_MAGIC.size)
        out[4] = BACKUP_ENVELOPE_VERSION
        out[5] = BACKUP_ENVELOPE_SUITE_AES256_GCM
        System.arraycopy(iv, 0, out, 6, BACKUP_ENVELOPE_IV_BYTES)
        System.arraycopy(ctAndTag, 0, out, BACKUP_ENVELOPE_HEADER_BYTES, ctAndTag.size)
        return out
    }

    /**
     * Decrypts an `OVBK` v1 binary envelope. Throws [InvalidBackupEnvelopeException]
     * on invalid header, wrong key, wrong userId, or ciphertext/tag tampering.
     */
    fun decryptBackupPayload(
        envelope: ByteArray,
        key: ByteArray,
        userId: String,
    ): ByteArray {
        require(key.size == BACKUP_KEY_BYTES) {
            "Backup key must be $BACKUP_KEY_BYTES bytes, got ${key.size}"
        }
        if (envelope.size < BACKUP_ENVELOPE_OVERHEAD_BYTES) {
            throw InvalidBackupEnvelopeException(
                "Backup envelope truncated (${envelope.size} bytes)",
            )
        }
        for (i in BACKUP_ENVELOPE_MAGIC.indices) {
            if (envelope[i] != BACKUP_ENVELOPE_MAGIC[i]) {
                throw InvalidBackupEnvelopeException("Invalid backup envelope magic header")
            }
        }
        if (envelope[4] != BACKUP_ENVELOPE_VERSION) {
            throw InvalidBackupEnvelopeException(
                "Unsupported backup envelope version: ${envelope[4]}",
            )
        }
        if (envelope[5] != BACKUP_ENVELOPE_SUITE_AES256_GCM) {
            throw InvalidBackupEnvelopeException(
                "Unsupported backup envelope suite: ${envelope[5]}",
            )
        }
        val iv = envelope.copyOfRange(6, BACKUP_ENVELOPE_HEADER_BYTES)
        val ctAndTag = envelope.copyOfRange(BACKUP_ENVELOPE_HEADER_BYTES, envelope.size)
        val aad = buildBackupEnvelopeAad(userId)

        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        return try {
            cipher.init(
                Cipher.DECRYPT_MODE,
                SecretKeySpec(key, "AES"),
                GCMParameterSpec(BACKUP_ENVELOPE_TAG_BYTES * 8, iv),
            )
            cipher.updateAAD(aad)
            cipher.doFinal(ctAndTag)
        } catch (e: GeneralSecurityException) {
            throw InvalidBackupEnvelopeException(
                "Backup envelope authentication failed (wrong key, wrong user, or tampered data)",
            )
        }
    }
}
