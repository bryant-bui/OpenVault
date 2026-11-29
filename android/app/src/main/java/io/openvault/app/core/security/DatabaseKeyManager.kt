package io.openvault.app.core.security

import android.content.Context
import java.security.SecureRandom
import java.util.Base64

/**
 * Holds the SQLCipher database passphrase (audit M-AN-4, follow-up).
 *
 * - The passphrase is 32 random bytes, generated once per install.
 * - It is stored Base64-encoded, sealed with the dedicated Keystore database
 *   key (`openvault_db_key_v1`, StrongBox preferred, TEE fallback — see
 *   [BiometricKeyManager]), inside the ENCRYPTED prefs file
 *   ([EncryptedPrefs.ENCRYPTED_PREF_NAME]). It never touches disk unsealed,
 *   and it is never logged.
 * - The passphrase bytes are handed to SQLCipher's `SupportFactory`, which
 *   keeps them for the lifetime of the database helper; callers must not
 *   wipe the returned array (the factory re-uses it on every open).
 *
 * Key-loss behaviour: if the sealed value can no longer be unsealed (Keystore
 * key lost/broken), [getOrCreatePassphrase] throws [IllegalStateException]
 * instead of silently generating a new passphrase — a fresh passphrase would
 * make the existing encrypted database permanently unreadable. The caller
 * ([io.openvault.app.core.database.OpenVaultDatabase]) quarantines the
 * unreadable database file aside, discards the sealed value via
 * [discardSealedKey], and only then generates a fresh passphrase. The user
 * re-syncs the vault from the server after signing in again.
 */
object DatabaseKeyManager {

    private const val KEY_DB_KEY_SEALED = "db_key_sealed_v1"
    const val PASSPHRASE_BYTES = 32

    class DatabaseKeyUnrecoverableException(message: String) : IllegalStateException(message)

    fun getOrCreatePassphrase(context: Context): ByteArray {
        val encryptedPrefs = EncryptedPrefs.create(context.applicationContext)
        val sealed = encryptedPrefs.getString(KEY_DB_KEY_SEALED, null)
        if (!sealed.isNullOrBlank()) {
            val rawB64 = BiometricKeyManager.unsealDatabaseKeyMaterial(sealed)
                ?: throw DatabaseKeyUnrecoverableException(
                    "Không thể giải mã khóa cơ sở dữ liệu từ Keystore. " +
                        "Cơ sở dữ liệu mã hóa hiện tại không mở được.",
                )
            val bytes = runCatching { Base64.getDecoder().decode(rawB64) }.getOrNull()
            if (bytes != null && bytes.size == PASSPHRASE_BYTES) return bytes
            throw DatabaseKeyUnrecoverableException(
                "Khóa cơ sở dữ liệu đã lưu không đúng định dạng.",
            )
        }
        val fresh = ByteArray(PASSPHRASE_BYTES).also { SecureRandom().nextBytes(it) }
        val sealedFresh = BiometricKeyManager.sealDatabaseKeyMaterial(
            Base64.getEncoder().encodeToString(fresh),
        )
        // commit() (not apply()): the passphrase MUST be durable before any
        // database is created with it — a crash between apply() and the DB
        // open would leave an encrypted DB whose key was never saved.
        encryptedPrefs.edit().putString(KEY_DB_KEY_SEALED, sealedFresh).commit()
        return fresh
    }

    /** Deletes the sealed passphrase (and its Keystore key) after quarantine. */
    fun discardSealedKey(context: Context) {
        runCatching {
            EncryptedPrefs.create(context.applicationContext)
                .edit().remove(KEY_DB_KEY_SEALED).commit()
        }
        BiometricKeyManager.deleteDatabaseKey()
    }
}
