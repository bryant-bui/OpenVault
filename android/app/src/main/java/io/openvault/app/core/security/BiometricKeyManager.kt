package io.openvault.app.core.security

import android.app.Activity
import android.content.Context
import android.hardware.fingerprint.FingerprintManager
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.security.keystore.StrongBoxUnavailableException
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.openvault.app.core.crypto.SymmetricKey
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import java.util.Base64
import java.util.Collections
import java.util.concurrent.atomic.AtomicLong
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

@Serializable
data class BiometricWrappedBlob(
    val ivB64: String,
    val ciphertextB64: String,
)

/**
 * Hardware-backed Android Keystore (StrongBox preferred, TEE fallback) key manager:
 * 1. Biometric-gated AES-256-GCM key for wrapping the 64-byte UserSymmetricKey.
 *    Requires BIOMETRIC_STRONG verification on EVERY use (CryptoObject).
 * 2. Non-auth AES-256-GCM key for encrypting OAuth tokens at rest in SharedPreferences.
 */
object BiometricKeyManager {

    /**
     * Thrown when a value cannot be sealed with the Keystore (key broken, provider error…).
     * Callers must FAIL CLOSED on this error: never fall back to storing the plaintext
     * value (audit H-AN-3). The message never contains the value itself.
     */
    class TokenSealException(message: String) : IllegalStateException(message)

    private const val ANDROID_KEYSTORE = "AndroidKeyStore"
    private const val BIOMETRIC_KEY_ALIAS = "openvault_biometric_user_key_v1"
    private const val SAFE_BIOMETRIC_KEY_ALIAS = "openvault_safe_biometric_key_v1"
    private const val TOKEN_KEY_ALIAS = "openvault_token_wrap_key_v1"
    private const val DATABASE_KEY_ALIAS = "openvault_db_key_v1"
    private const val GCM_TAG_BITS = 128

    data class CustomFingerprintRequest(
        val id: Long,
        val activity: FragmentActivity,
        val title: String,
        val subtitle: String,
        val negativeText: String,
        val cipher: Cipher,
        val onSuccess: (Cipher) -> Unit,
        val onError: (String) -> Unit,
        val fallbackToSystem: () -> Unit,
    )

    @Volatile
    var preferCustomFingerprintDialog: Boolean = true

    private val requestIdSeq = AtomicLong(0L)
    private val activeHostActivities = Collections.synchronizedSet(mutableSetOf<Int>())
    private val _customFingerprintRequest = MutableStateFlow<CustomFingerprintRequest?>(null)
    val customFingerprintRequest: StateFlow<CustomFingerprintRequest?> =
        _customFingerprintRequest.asStateFlow()

    fun registerCustomPromptHost(activity: Activity) {
        activeHostActivities.add(System.identityHashCode(activity))
    }

    fun unregisterCustomPromptHost(activity: Activity) {
        val hash = System.identityHashCode(activity)
        activeHostActivities.remove(hash)
        val current = _customFingerprintRequest.value
        if (current != null && System.identityHashCode(current.activity) == hash) {
            _customFingerprintRequest.value = null
        }
    }

    fun dismissCustomFingerprintRequest(requestId: Long) {
        if (_customFingerprintRequest.value?.id == requestId) {
            _customFingerprintRequest.value = null
        }
    }

    fun isBiometricAvailable(context: Context): Boolean {
        val manager = BiometricManager.from(context)
        return manager.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) ==
            BiometricManager.BIOMETRIC_SUCCESS
    }

    @Suppress("DEPRECATION")
    fun isLegacyFingerprintAvailable(context: Context): Boolean {
        val fm = context.getSystemService(FingerprintManager::class.java) ?: return false
        return runCatching { fm.isHardwareDetected && fm.hasEnrolledFingerprints() }.getOrDefault(false)
    }

    private fun loadKeyStore(): KeyStore =
        KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }

    private fun getOrCreateBiometricKey(
        alias: String = BIOMETRIC_KEY_ALIAS,
        recreate: Boolean = false,
    ): SecretKey {
        val ks = loadKeyStore()
        if (recreate && ks.containsAlias(alias)) {
            ks.deleteEntry(alias)
        }
        if (!recreate && ks.containsAlias(alias)) {
            return (ks.getKey(alias, null) as SecretKey)
        }

        val buildSpec: (Boolean) -> KeyGenParameterSpec = { strongBox ->
            val builder = KeyGenParameterSpec.Builder(
                alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setUserAuthenticationRequired(true)
                .setInvalidatedByBiometricEnrollment(true)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                builder.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
            } else {
                @Suppress("DEPRECATION")
                builder.setUserAuthenticationValidityDurationSeconds(-1)
            }

            if (strongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                builder.setIsStrongBoxBacked(true)
            }
            builder.build()
        }

        val kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        return try {
            kg.init(buildSpec(true))
            kg.generateKey()
        } catch (_: StrongBoxUnavailableException) {
            kg.init(buildSpec(false))
            kg.generateKey()
        } catch (_: Exception) {
            kg.init(buildSpec(false))
            kg.generateKey()
        }
    }

    fun createBiometricEncryptCipher(): Cipher {
        val key = getOrCreateBiometricKey(alias = BIOMETRIC_KEY_ALIAS, recreate = true)
        return Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.ENCRYPT_MODE, key)
        }
    }

    fun createBiometricDecryptCipher(blob: BiometricWrappedBlob): Cipher {
        val key = getOrCreateBiometricKey(alias = BIOMETRIC_KEY_ALIAS, recreate = false)
        val iv = Base64.getDecoder().decode(blob.ivB64)
        return Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(GCM_TAG_BITS, iv))
        }
    }

    fun createSafeBiometricEncryptCipher(): Cipher {
        val key = getOrCreateBiometricKey(alias = SAFE_BIOMETRIC_KEY_ALIAS, recreate = true)
        return Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.ENCRYPT_MODE, key)
        }
    }

    fun createSafeBiometricDecryptCipher(blob: BiometricWrappedBlob): Cipher {
        val key = getOrCreateBiometricKey(alias = SAFE_BIOMETRIC_KEY_ALIAS, recreate = false)
        val iv = Base64.getDecoder().decode(blob.ivB64)
        return Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(GCM_TAG_BITS, iv))
        }
    }

    fun encryptUserKeyWithAuthenticatedCipher(
        cipher: Cipher,
        userKey: SymmetricKey,
    ): BiometricWrappedBlob {
        val raw = userKey.toCombinedBytes()
        return try {
            val ct = cipher.doFinal(raw)
            val encoder = Base64.getEncoder()
            BiometricWrappedBlob(
                ivB64 = encoder.encodeToString(cipher.iv),
                ciphertextB64 = encoder.encodeToString(ct),
            )
        } finally {
            raw.fill(0)
        }
    }

    fun decryptUserKeyWithAuthenticatedCipher(
        cipher: Cipher,
        blob: BiometricWrappedBlob,
    ): SymmetricKey {
        val ct = Base64.getDecoder().decode(blob.ciphertextB64)
        val raw = cipher.doFinal(ct)
        return try {
            SymmetricKey.fromCombinedBytes(raw)
        } finally {
            raw.fill(0)
        }
    }

    private fun deleteBiometricAlias(alias: String) {
        runCatching {
            val ks = loadKeyStore()
            if (ks.containsAlias(alias)) {
                ks.deleteEntry(alias)
            }
        }
    }

    fun deleteBiometricKey() {
        deleteBiometricAlias(BIOMETRIC_KEY_ALIAS)
    }

    fun deleteSafeBiometricKey() {
        deleteBiometricAlias(SAFE_BIOMETRIC_KEY_ALIAS)
    }

    fun showBiometricPrompt(
        activity: FragmentActivity,
        title: String,
        subtitle: String,
        negativeText: String = "Dùng Mật khẩu chính",
        cipher: Cipher,
        onSuccess: (Cipher) -> Unit,
        onError: (String) -> Unit,
    ) {
        val canUseCustom = preferCustomFingerprintDialog &&
            activeHostActivities.contains(System.identityHashCode(activity)) &&
            isLegacyFingerprintAvailable(activity)
        if (canUseCustom) {
            _customFingerprintRequest.value = CustomFingerprintRequest(
                id = requestIdSeq.incrementAndGet(),
                activity = activity,
                title = title,
                subtitle = subtitle,
                negativeText = negativeText,
                cipher = cipher,
                onSuccess = onSuccess,
                onError = onError,
                fallbackToSystem = {
                    showSystemBiometricPrompt(
                        activity = activity,
                        title = title,
                        subtitle = subtitle,
                        negativeText = negativeText,
                        cipher = cipher,
                        onSuccess = onSuccess,
                        onError = onError,
                    )
                },
            )
            return
        }
        showSystemBiometricPrompt(
            activity = activity,
            title = title,
            subtitle = subtitle,
            negativeText = negativeText,
            cipher = cipher,
            onSuccess = onSuccess,
            onError = onError,
        )
    }

    private fun showSystemBiometricPrompt(
        activity: FragmentActivity,
        title: String,
        subtitle: String,
        negativeText: String,
        cipher: Cipher,
        onSuccess: (Cipher) -> Unit,
        onError: (String) -> Unit,
    ) {
        val executor = ContextCompat.getMainExecutor(activity)
        val prompt = BiometricPrompt(
            activity,
            executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    val authedCipher = result.cryptoObject?.cipher
                    if (authedCipher != null) {
                        onSuccess(authedCipher)
                    } else {
                        onError("Không nhận được khóa sinh trắc học từ Android Keystore.")
                    }
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    if (errorCode != BiometricPrompt.ERROR_NEGATIVE_BUTTON &&
                        errorCode != BiometricPrompt.ERROR_USER_CANCELED
                    ) {
                        onError(errString.toString())
                    }
                }

                override fun onAuthenticationFailed() {
                    // System prompt displays retry message automatically
                }
            },
        )

        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setSubtitle(subtitle)
            .setNegativeButtonText(negativeText)
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .build()

        prompt.authenticate(info, BiometricPrompt.CryptoObject(cipher))
    }

    // --- Non-auth Hardware Keystore encryption for OAuth access/refresh tokens at rest ---
    //
    // Audit L-AN-5 decision, recorded explicitly:
    // - setInvalidatedByBiometricEnrollment(true) IS set: if the user enrols a new biometric,
    //   this key is destroyed and sealed tokens become unreadable → the user must sign in
    //   again. That is the safe failure (a stale key must not survive a biometric change).
    // - setUserAuthenticationRequired(true) is DELIBERATELY NOT set: access/refresh tokens
    //   are needed for background refresh and sync while the vault is unlocked, where no
    //   biometric prompt can be shown. The key is still bound to this app + device Keystore
    //   (other apps cannot use it), and the tokens themselves are only held in RAM while
    //   unlocked. If background use is ever removed, switch this key to auth-required.
    private fun getOrCreateTokenKey(): SecretKey {
        val ks = loadKeyStore()
        if (ks.containsAlias(TOKEN_KEY_ALIAS)) {
            return ks.getKey(TOKEN_KEY_ALIAS, null) as SecretKey
        }
        val buildSpec: (Boolean) -> KeyGenParameterSpec = { strongBox ->
            val builder = KeyGenParameterSpec.Builder(
                TOKEN_KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setInvalidatedByBiometricEnrollment(true)
            if (strongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                builder.setIsStrongBoxBacked(true)
            }
            builder.build()
        }
        val kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        return try {
            kg.init(buildSpec(true))
            kg.generateKey()
        } catch (_: StrongBoxUnavailableException) {
            kg.init(buildSpec(false))
            kg.generateKey()
        } catch (_: Exception) {
            kg.init(buildSpec(false))
            kg.generateKey()
        }
    }

    fun deleteTokenKey() {
        deleteBiometricAlias(TOKEN_KEY_ALIAS)
    }

    // --- Non-auth Hardware Keystore key for the SQLCipher database passphrase (M-AN-4) ---
    //
    // Same construction as the token key (AES-256-GCM, StrongBox preferred, TEE
    // fallback), but a SEPARATE alias: rotating/losing the token key must never make
    // the local vault database unreadable.
    //
    // Deliberate difference from the token key: setInvalidatedByBiometricEnrollment is
    // NOT set here. Invalidating this key would destroy the only local copy of any
    // not-yet-synced vault data (the token key can be recovered by re-login; the
    // database key cannot). The key is still bound to this app + device Keystore and
    // is never used without the app process being unlocked; enrolment changes are
    // handled by the biometric-gated keys instead.
    private fun getOrCreateDatabaseKey(): SecretKey {
        val ks = loadKeyStore()
        if (ks.containsAlias(DATABASE_KEY_ALIAS)) {
            return ks.getKey(DATABASE_KEY_ALIAS, null) as SecretKey
        }
        val buildSpec: (Boolean) -> KeyGenParameterSpec = { strongBox ->
            val builder = KeyGenParameterSpec.Builder(
                DATABASE_KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
            if (strongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                builder.setIsStrongBoxBacked(true)
            }
            builder.build()
        }
        val kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        return try {
            kg.init(buildSpec(true))
            kg.generateKey()
        } catch (_: StrongBoxUnavailableException) {
            kg.init(buildSpec(false))
            kg.generateKey()
        } catch (_: Exception) {
            kg.init(buildSpec(false))
            kg.generateKey()
        }
    }

    fun deleteDatabaseKey() {
        deleteBiometricAlias(DATABASE_KEY_ALIAS)
    }

    /**
     * Seals the Base64-encoded SQLCipher passphrase with the database Keystore key.
     * Throws on failure — callers must fail closed, never store the passphrase raw.
     */
    fun sealDatabaseKeyMaterial(base64Passphrase: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateDatabaseKey())
        val ct = cipher.doFinal(base64Passphrase.toByteArray(StandardCharsets.UTF_8))
        val enc = Base64.getEncoder()
        return "${enc.encodeToString(cipher.iv)}.${enc.encodeToString(ct)}"
    }

    /** Returns null when the sealed passphrase cannot be unsealed (key lost/broken). */
    fun unsealDatabaseKeyMaterial(sealed: String?): String? {
        if (sealed.isNullOrBlank()) return null
        val dot = sealed.indexOf('.')
        if (dot <= 0) return null
        return runCatching {
            val dec = Base64.getDecoder()
            val iv = dec.decode(sealed.substring(0, dot))
            val ct = dec.decode(sealed.substring(dot + 1))
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateDatabaseKey(), GCMParameterSpec(GCM_TAG_BITS, iv))
            String(cipher.doFinal(ct), StandardCharsets.UTF_8)
        }.getOrNull()
    }

    fun sealStringForDisk(plaintext: String): String {
        // If the key was invalidated (e.g. a new biometric was enrolled, L-AN-5), the old
        // key is unusable: delete it and seal with a fresh key instead of failing the
        // login. The previously sealed tokens are unreadable anyway, so nothing is lost
        // that re-login would not already discard. Any other failure still throws.
        return try {
            sealWithCurrentTokenKey(plaintext)
        } catch (e: Exception) {
            if (e is java.security.InvalidKeyException ||
                e is javax.crypto.BadPaddingException ||
                e is IllegalStateException
            ) {
                runCatching { deleteTokenKey() }
                sealWithCurrentTokenKey(plaintext)
            } else {
                throw e
            }
        }
    }

    private fun sealWithCurrentTokenKey(plaintext: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateTokenKey())
        val ct = cipher.doFinal(plaintext.toByteArray(StandardCharsets.UTF_8))
        val enc = Base64.getEncoder()
        return "${enc.encodeToString(cipher.iv)}.${enc.encodeToString(ct)}"
    }

    fun unsealStringFromDisk(sealed: String?): String? {
        if (sealed.isNullOrBlank()) return null
        val dot = sealed.indexOf('.')
        if (dot <= 0) return null
        return runCatching {
            val dec = Base64.getDecoder()
            val iv = dec.decode(sealed.substring(0, dot))
            val ct = dec.decode(sealed.substring(dot + 1))
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateTokenKey(), GCMParameterSpec(GCM_TAG_BITS, iv))
            String(cipher.doFinal(ct), StandardCharsets.UTF_8)
        }.getOrNull()
    }
}
