package io.openvault.app.core.security

import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKeys
import java.security.KeyStore

/**
 * EncryptedSharedPreferences for all app preferences (audit M-AN-5, follow-up).
 *
 * Every value previously stored in the plaintext `openvault_prefs_v1.xml` file —
 * email, server URL, KDF params, profile/avatar PII, usage counts, Safe lockout
 * state — is now encrypted at rest (AES-256-SIV for keys, AES-256-GCM for values)
 * under a Keystore master key (`openvault_master_key_v1`).
 *
 * Values that were already Keystore-sealed inside the prefs file (`ks1:`-tagged
 * tokens, PIN record, avatar/profile) keep working unchanged: the sealed blobs
 * are copied verbatim by the migration below and unsealed by the same code.
 *
 * Failure behaviour (fail-closed, no plaintext fallback):
 * - If the encrypted prefs file or its master key is corrupt, creation is
 *   retried once after deleting both. If it still fails, the exception
 *   propagates: the app cannot start without encrypted prefs. Recovery is
 *   "clear app data / reinstall, then sign in again" — the vault re-syncs
 *   from the server. This is deliberately NOT a silent fallback to the
 *   legacy plaintext file.
 */
object EncryptedPrefs {

    const val ENCRYPTED_PREF_NAME = "openvault_prefs_enc_v1"
    private const val MASTER_KEY_ALIAS = "openvault_master_key_v1"
    private const val ANDROID_KEYSTORE = "AndroidKeyStore"

    @Volatile
    private var cached: SharedPreferences? = null

    fun create(context: Context): SharedPreferences {
        cached?.let { return it }
        synchronized(this) {
            cached?.let { return it }
            val appContext = context.applicationContext
            val prefs = try {
                createEncrypted(appContext)
            } catch (_: Exception) {
                // Corrupt prefs file or master key (e.g. after a failed Keystore
                // operation): delete both and retry exactly once. The previously
                // stored values are lost — the user must sign in again — but the
                // app recovers instead of crash-looping on every launch.
                runCatching { appContext.deleteSharedPreferences(ENCRYPTED_PREF_NAME) }
                runCatching {
                    val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
                    if (ks.containsAlias(MASTER_KEY_ALIAS)) ks.deleteEntry(MASTER_KEY_ALIAS)
                }
                createEncrypted(appContext)
            }
            cached = prefs
            return prefs
        }
    }

    private fun getOrCreateMasterKeyAlias(): String {
        val spec = KeyGenParameterSpec.Builder(
            MASTER_KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        return MasterKeys.getOrCreate(spec)
    }

    private fun createEncrypted(context: Context): SharedPreferences {
        val masterKeyAlias = getOrCreateMasterKeyAlias()
        return EncryptedSharedPreferences.create(
            ENCRYPTED_PREF_NAME,
            masterKeyAlias,
            context,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }
}

/**
 * One-way migration from the legacy plaintext prefs file (`openvault_prefs_v1`)
 * into the encrypted prefs file. Runs once, on first [AppPreferences] creation.
 *
 * Safety rules:
 * - Only keys NOT already present in the encrypted file are copied, so a
 *   re-run after an interrupted first attempt can never overwrite newer
 *   encrypted values with stale legacy ones.
 * - The legacy file is deleted ONLY after a synchronous `commit()` AND a
 *   verification that every legacy key is now readable back from the
 *   encrypted file. If either step fails, the legacy file is kept and the
 *   migration is retried on the next launch; nothing is lost.
 * - `deleteSharedPreferences` (API 24+, minSdk is 28) removes the XML file.
 */
object LegacyPrefsMigration {

    const val LEGACY_PREF_NAME = "openvault_prefs_v1"
    private const val KEY_MIGRATION_DONE = "encrypted_prefs_migration_done"

    fun migrateIfNeeded(context: Context, encrypted: SharedPreferences) {
        if (encrypted.getBoolean(KEY_MIGRATION_DONE, false)) return
        val legacy = context.applicationContext
            .getSharedPreferences(LEGACY_PREF_NAME, Context.MODE_PRIVATE)
        val all = legacy.all
        if (all.isNotEmpty()) {
            val editor = encrypted.edit()
            for ((key, value) in all) {
                if (encrypted.contains(key)) continue // newer encrypted value wins
                when (value) {
                    is String -> editor.putString(key, value)
                    is Int -> editor.putInt(key, value)
                    is Long -> editor.putLong(key, value)
                    is Float -> editor.putFloat(key, value)
                    is Boolean -> editor.putBoolean(key, value)
                    is Set<*> -> {
                        @Suppress("UNCHECKED_CAST")
                        editor.putStringSet(key, value as Set<String>)
                    }
                    // Unknown type: skip rather than crash the migration.
                }
            }
            if (!editor.commit()) return // retry next launch; legacy file kept
            val verified = all.keys.all { encrypted.contains(it) }
            if (!verified) return // retry next launch; legacy file kept
        }
        encrypted.edit().putBoolean(KEY_MIGRATION_DONE, true).commit()
        // Only now is it safe to remove the plaintext original.
        context.applicationContext.deleteSharedPreferences(LEGACY_PREF_NAME)
    }
}
