package io.openvault.app.core.security

import android.content.Context
import android.content.SharedPreferences
import io.openvault.app.BuildConfig
import io.openvault.app.core.crypto.KdfConfig
import io.openvault.app.core.crypto.PinCrypto
import io.openvault.app.core.crypto.PinProtectedRecord
import io.openvault.app.core.network.CertificatePinning
import io.openvault.app.core.network.ServerUrlValidator
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.util.Locale
import java.util.UUID

enum class AppThemeMode(val labelEn: String, val labelVi: String) {
    SYSTEM("System default", "Hệ thống"),
    DARK("Dark", "Tối"),
    LIGHT("Light", "Sáng"),
}

enum class AppLanguage(val labelEn: String, val labelVi: String) {
    SYSTEM("System default", "Theo hệ thống"),
    ENGLISH("English", "English"),
    VIETNAMESE("Tiếng Việt", "Tiếng Việt");

    fun displayLabel(isVi: Boolean): String = if (isVi) labelVi else labelEn

    fun isVietnameseActive(locale: Locale = Locale.getDefault()): Boolean = when (this) {
        VIETNAMESE -> true
        ENGLISH -> false
        SYSTEM -> locale.language.equals("vi", ignoreCase = true)
    }
}

@Serializable
data class AccountProfileInfo(
    val displayName: String = "",
    val birthDate: String = "",
    val phone: String = "",
    val city: String = "",
    val address: String = "",
    val bio: String = "",
)

enum class HomeSectionType {
    SUMMARY_CARD,
    PINNED_TOTP,
    PROFILE,
    FAVORITES,
    RECENT,
    FREQUENT,
}

@Serializable
data class HomeSectionPref(
    val id: String,
    val visible: Boolean = true,
) {
    fun toTypeOrNull(): HomeSectionType? = runCatching { HomeSectionType.valueOf(id) }.getOrNull()
}

data class SecuritySettings(
    val autoLockMinutes: Int = 5,
    val clipboardClearSeconds: Int = 30,
    val clipboardNotificationsEnabled: Boolean = true,
    val flagSecureEnabled: Boolean = true,
    val themeMode: AppThemeMode = AppThemeMode.DARK,
    val language: AppLanguage = AppLanguage.SYSTEM,
    val biometricEnabled: Boolean = false,
    val safeBiometricEnabled: Boolean = false,
    val safeFlagSecureEnabled: Boolean = true,
    val safeLockOnExit: Boolean = false,
    val pinEnabled: Boolean = false,
    val pinLength: Int = 6,
    val pinMaxAttempts: Int = PinCrypto.DEFAULT_PIN_MAX_ATTEMPTS,
    val pinFailedAttempts: Int = 0,
    val showWebsiteIcons: Boolean = true,
    val allowThirdPartyFavicons: Boolean = false,
    val certificatePinningEnabled: Boolean = true,
    val prefillUsername: Boolean = true,
    val addButtonOnLeft: Boolean = false,
    val customFingerprintDialog: Boolean = true,
    val checkWeakPasswords: Boolean = true,
    val checkReusedPasswords: Boolean = true,
    val checkTwoFactor: Boolean = true,
    val defaultIdentityId: String? = null,
    val defaultCardId: String? = null,
    val accountAvatarBase64: String? = null,
    val accountProfile: AccountProfileInfo = AccountProfileInfo(),
    val homeSections: List<HomeSectionPref> = DEFAULT_HOME_SECTIONS,
) {
    companion object {
        val DEFAULT_HOME_SECTIONS = listOf(
            HomeSectionPref(HomeSectionType.SUMMARY_CARD.name, true),
            HomeSectionPref(HomeSectionType.PINNED_TOTP.name, false),
            HomeSectionPref(HomeSectionType.PROFILE.name, false),
            HomeSectionPref(HomeSectionType.FAVORITES.name, true),
            HomeSectionPref(HomeSectionType.RECENT.name, true),
            HomeSectionPref(HomeSectionType.FREQUENT.name, false),
        )
    }
}

data class SafeLockoutLocalState(
    val failedAttempts: Int = 0,
    val lockedUntilMs: Long? = null,
    val recoveryRequired: Boolean = false,
)

/** Local master-password unlock throttling (audit H-AN-4). Local-only: never locks the account. */
data class MasterPasswordLockoutState(
    val failedAttempts: Int = 0,
    val lockedUntilMs: Long? = null,
) {
    companion object {
        const val MAX_ATTEMPTS = 5
        const val LOCKOUT_MS = 15 * 60_000L // 15 minutes, same as the Safe/PIN policy
        const val MAX_DELAY_SECONDS = 16L

        /** Progressive delay before answering a failed attempt: 1s, 2s, 4s, 8s, 16s (capped). */
        fun delaySecondsFor(failedAttempts: Int): Long {
            if (failedAttempts <= 0) return 0L
            var delay = 1L
            repeat((failedAttempts - 1).coerceAtMost(4)) { delay *= 2 }
            return delay.coerceAtMost(MAX_DELAY_SECONDS)
        }
    }
}

data class AccountMeta(
    val serverUrl: String = AppPreferences.DEFAULT_SERVER_URL,
    val email: String = "",
    val kdfConfig: KdfConfig = KdfConfig(),
    val kdfSaltB64: String? = null,
    val protectedSymmetricKey: String = "",
    val lastSyncMs: Long = 0L,
    val lastRevisionMs: Long = 0L,
) {
    val isLoggedIn: Boolean get() = email.isNotBlank() && protectedSymmetricKey.isNotBlank()
}

class AppPreferences(context: Context) {

    companion object {
        val DEFAULT_SERVER_URL: String = BuildConfig.DEFAULT_SERVER_URL
        const val AUTO_LOCK_IMMEDIATELY = -1
        const val AUTO_LOCK_NEVER = 0

        // Legacy plaintext file name lives in LegacyPrefsMigration.LEGACY_PREF_NAME;
        // the live prefs file is EncryptedPrefs.ENCRYPTED_PREF_NAME.
        private const val KEY_SERVER_URL = "server_url"
        private const val KEY_EMAIL = "user_email"
        private const val KEY_KDF_TYPE = "kdf_type"
        private const val KEY_KDF_ITER = "kdf_iter"
        private const val KEY_KDF_MEM = "kdf_mem"
        private const val KEY_KDF_PAR = "kdf_par"
        private const val KEY_KDF_SALT = "kdf_salt_b64"
        private const val KEY_PROTECTED_KEY = "protected_sym_key"
        private const val KEY_ACCESS_TOKEN = "sealed_access_token"
        private const val KEY_REFRESH_TOKEN = "sealed_refresh_token"
        private const val KEY_DEVICE_ID = "device_id"
        private const val KEY_LAST_SYNC = "last_sync_ms"
        private const val KEY_LAST_REV = "last_rev_ms"
        private const val KEY_PIN_RECORD = "pin_record_json"
        private const val KEY_PIN_MAX_ATTEMPTS = "pin_max_attempts"
        private const val KEY_PIN_FAILED = "pin_failed_attempts"
        private const val KEY_MP_FAILED = "mp_failed_attempts"
        private const val KEY_MP_LOCKED_UNTIL_MS = "mp_locked_until_ms"
        private const val KEY_CERT_PINNING_ENABLED = "certificate_pinning_enabled"
        private const val KEY_CERT_PINS_JSON = "certificate_pins_json"
        private const val KEY_ALLOW_3P_FAVICONS = "allow_third_party_favicons"
        private const val KEY_CLIPBOARD_PENDING_HASH = "clipboard_pending_hash"
        private const val KEY_CLIPBOARD_PENDING_EXPIRES_MS = "clipboard_pending_expires_ms"
        private const val KEY_CLIPBOARD_PENDING_LABEL = "clipboard_pending_label"
        private const val KEY_BIO_BLOB = "bio_blob_json"
        private const val KEY_AUTO_LOCK_MIN = "auto_lock_minutes"
        private const val KEY_CLIPBOARD_SEC = "clipboard_clear_seconds"
        private const val KEY_CLIPBOARD_NOTIFICATIONS = "clipboard_notifications_enabled"
        private const val KEY_FLAG_SECURE = "flag_secure_enabled"
        private const val KEY_THEME_MODE = "theme_mode"
        private const val KEY_LANGUAGE = "app_language"
        private const val KEY_SHOW_WEBSITE_ICONS = "show_website_icons"
        private const val KEY_PREFILL_USERNAME = "prefill_username"
        private const val KEY_ADD_BUTTON_ON_LEFT = "add_button_on_left"
        private const val KEY_CUSTOM_FINGERPRINT_DIALOG = "custom_fingerprint_dialog"
        private const val KEY_WT_WEAK = "wt_check_weak"
        private const val KEY_WT_REUSED = "wt_check_reused"
        private const val KEY_WT_2FA = "wt_check_2fa"
        private const val KEY_DEFAULT_IDENTITY_ID = "default_identity_id"
        private const val KEY_DEFAULT_CARD_ID = "default_card_id"
        private const val KEY_ACCOUNT_AVATAR_B64 = "account_avatar_b64"
        private const val KEY_ACCOUNT_PROFILE_JSON = "account_profile_json"
        private const val KEY_HOME_SECTIONS = "home_sections_json"
        private const val KEY_ITEM_USAGE_COUNTS = "item_usage_counts_json"
        private const val KEY_ONBOARDING_SEEN = "onboarding_seen"
        private const val KEY_SAFE_BIO_BLOB = "safe_bio_blob_json"
        private const val KEY_SAFE_FAILED_ATTEMPTS = "safe_failed_attempts"
        private const val KEY_SAFE_LOCKED_UNTIL_MS = "safe_locked_until_ms"
        private const val KEY_SAFE_RECOVERY_REQUIRED = "safe_recovery_required"
        private const val KEY_SAFE_AUTO_LOCK_MIN = "safe_auto_lock_minutes"
        private const val KEY_SAFE_FLAG_SECURE = "safe_flag_secure_enabled"
        private const val KEY_SAFE_LOCK_ON_EXIT = "safe_lock_on_exit"
        private const val KEY_SAFE_CUSTOM_FOLDERS = "safe_custom_folders_json"
        private const val KEY_SAFE_VIEW_MODE = "safe_view_mode"
        private const val KEY_SAFE_SORT_MODE = "safe_sort_mode"
    }

    private val prefs: SharedPreferences = run {
        // Audit M-AN-5 (follow-up): ALL prefs now live in EncryptedSharedPreferences
        // (AES-256-SIV keys / AES-256-GCM values, Keystore master key). The legacy
        // plaintext file is migrated once — values copied, verified, then the
        // plaintext file is deleted (see LegacyPrefsMigration). Values already
        // Keystore-sealed inside prefs (`ks1:`-tagged tokens, PIN record,
        // avatar/profile) are copied verbatim and keep working unchanged.
        val encrypted = EncryptedPrefs.create(context.applicationContext)
        LegacyPrefsMigration.migrateIfNeeded(context.applicationContext, encrypted)
        encrypted
    }

    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    private val _settings = MutableStateFlow(readSettings())
    val settings: StateFlow<SecuritySettings> = _settings.asStateFlow()

    private val _account = MutableStateFlow(readAccountMeta())
    val account: StateFlow<AccountMeta> = _account.asStateFlow()

    private val _itemUsageCounts = MutableStateFlow(readUsageCounts())
    val itemUsageCounts: StateFlow<Map<String, Int>> = _itemUsageCounts.asStateFlow()

    private val _safeCustomFolders = MutableStateFlow(readSafeCustomFolders())
    val safeCustomFolders: StateFlow<List<String>> = _safeCustomFolders.asStateFlow()

    fun getOrCreateDeviceId(): String {
        val existing = prefs.getString(KEY_DEVICE_ID, null)
        if (!existing.isNullOrBlank()) return existing
        val created = UUID.randomUUID().toString()
        prefs.edit().putString(KEY_DEVICE_ID, created).apply()
        return created
    }

    fun getServerUrl(): String =
        prefs.getString(KEY_SERVER_URL, DEFAULT_SERVER_URL)?.trim()?.removeSuffix("/")
            ?.takeIf { it.isNotBlank() } ?: DEFAULT_SERVER_URL

    fun setServerUrl(url: String) {
        // Audit M-AN-6: reject non-HTTPS servers here (and in ServerUrlValidator) instead of
        // letting the request fail obscurely inside OkHttp / the network security config.
        val clean = ServerUrlValidator.validate(url).ifBlank { DEFAULT_SERVER_URL }
        prefs.edit().putString(KEY_SERVER_URL, clean).apply()
        _account.value = readAccountMeta()
    }

    fun saveAccountSession(
        serverUrl: String,
        email: String,
        kdfConfig: KdfConfig,
        protectedSymmetricKey: String,
        accessToken: String,
        refreshToken: String?,
        kdfSaltB64: String? = null,
    ) {
        val cleanUrl = ServerUrlValidator.validate(serverUrl).ifBlank { DEFAULT_SERVER_URL }
        // Audit H-AN-3 (fail-closed): if the Keystore cannot seal a token, the login/refresh
        // FAILS with a clear error instead of silently writing the bearer token in plaintext.
        // No fallback to plaintext exists anywhere in this file anymore.
        val sealedAccess = sealTokenOrThrow(accessToken, "access")
        val sealedRefresh = refreshToken?.let { sealTokenOrThrow(it, "refresh") }
        prefs.edit()
            .putString(KEY_SERVER_URL, cleanUrl)
            .putString(KEY_EMAIL, email.trim().lowercase())
            .putInt(KEY_KDF_TYPE, kdfConfig.kdfType)
            .putInt(KEY_KDF_ITER, kdfConfig.iterations)
            .putInt(KEY_KDF_MEM, kdfConfig.memoryMiB ?: 64)
            .putInt(KEY_KDF_PAR, kdfConfig.parallelism ?: 4)
            .apply {
                val cleanSalt = kdfSaltB64?.trim()?.takeIf { it.isNotEmpty() }
                if (cleanSalt != null) putString(KEY_KDF_SALT, cleanSalt) else remove(KEY_KDF_SALT)
            }
            .putString(KEY_PROTECTED_KEY, protectedSymmetricKey)
            .putString(KEY_ACCESS_TOKEN, sealedAccess)
            .apply {
                if (sealedRefresh != null) putString(KEY_REFRESH_TOKEN, sealedRefresh)
            }
            .apply()
        _account.value = readAccountMeta()
    }

    fun updateTokens(accessToken: String, refreshToken: String?) {
        // Audit H-AN-3: fail-closed, see saveAccountSession. A seal failure aborts the
        // refresh; the caller must surface the error and ask the user to sign in again.
        val sealedAccess = sealTokenOrThrow(accessToken, "access")
        val editor = prefs.edit().putString(KEY_ACCESS_TOKEN, sealedAccess)
        if (!refreshToken.isNullOrBlank()) {
            val sealedRefresh = sealTokenOrThrow(refreshToken, "refresh")
            editor.putString(KEY_REFRESH_TOKEN, sealedRefresh)
        }
        editor.apply()
    }

    /**
     * Seals a bearer token with the Keystore token key. Throws [BiometricKeyManager.TokenSealException]
     * on failure — callers must NOT catch this and store the token in plaintext.
     * The exception message never contains the token itself.
     */
    private fun sealTokenOrThrow(token: String, kind: String): String {
        return runCatching { BiometricKeyManager.sealStringForDisk(token) }.getOrElse { cause ->
            // Never log the token; only the (sanitised) cause class/message.
            throw BiometricKeyManager.TokenSealException(
                "Không thể mã hóa ${kind} token bằng Keystore (${cause::class.simpleName}). " +
                    "Phiên đăng nhập đã bị hủy để tránh lưu token dạng plaintext — vui lòng đăng nhập lại.",
            )
        }
    }

    fun getAccessToken(): String? =
        BiometricKeyManager.unsealStringFromDisk(prefs.getString(KEY_ACCESS_TOKEN, null))

    fun getRefreshToken(): String? =
        BiometricKeyManager.unsealStringFromDisk(prefs.getString(KEY_REFRESH_TOKEN, null))

    fun updateSyncTimestamps(lastSyncMs: Long, lastRevisionMs: Long? = null) {
        val ed = prefs.edit().putLong(KEY_LAST_SYNC, lastSyncMs)
        if (lastRevisionMs != null) ed.putLong(KEY_LAST_REV, lastRevisionMs)
        ed.apply()
        _account.value = readAccountMeta()
    }

    /**
     * Seals a value with the Keystore token key and tags it with a `ks1:` prefix so sealed
     * values are unambiguously distinguishable from legacy plaintext rows (which never
     * carry the prefix). Returns the sealed string, or null on failure.
     */
    private fun sealOrNull(plaintext: String): String? =
        runCatching { BiometricKeyManager.sealStringForDisk(plaintext) }.getOrNull()
            ?.let { "ks1:$it" }

    /**
     * Unseals a `ks1:`-tagged value; passes legacy plaintext values through unchanged;
     * returns null when a sealed value can no longer be unsealed (Keystore key lost or
     * invalidated — the caller must treat the value as absent, never as plaintext).
     */
    private fun unsealOrLegacy(raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        if (!raw.startsWith("ks1:")) return raw
        return BiometricKeyManager.unsealStringFromDisk(raw.removePrefix("ks1:"))
    }

    fun savePinRecord(record: PinProtectedRecord) {
        // Audit H-CR-1: the PIN record is wrapped with the hardware Keystore key before it
        // touches disk. The record itself is already PIN-encrypted (PBKDF2 600k), so the
        // Keystore layer is defence-in-depth against offline brute-force of a copied file.
        // Fail-closed: if the Keystore cannot seal, enabling PIN fails instead of writing
        // the record unsealed. The user can still unlock with the master password.
        val rawJson = json.encodeToString(record)
        val stored = sealOrNull(rawJson)
            ?: throw BiometricKeyManager.TokenSealException(
                "Không thể bọc mã PIN bằng Keystore. Mã PIN chưa được bật — hãy thử lại.",
            )
        prefs.edit()
            .putString(KEY_PIN_RECORD, stored)
            .putInt(KEY_PIN_FAILED, 0)
            .apply()
        _settings.value = readSettings()
    }

    fun getPinRecord(): PinProtectedRecord? {
        val raw = prefs.getString(KEY_PIN_RECORD, null) ?: return null
        // Sealed rows (ks1:…) need unsealing first; legacy rows are plain JSON.
        val decodedJson = if (raw.startsWith("ks1:")) {
            BiometricKeyManager.unsealStringFromDisk(raw.removePrefix("ks1:"))
                ?: return null // Keystore key lost/invalidated → PIN unusable; use master password.
        } else {
            // Best-effort migration: re-wrap the legacy record so it is sealed from now on.
            runCatching {
                val parsed = json.decodeFromString<PinProtectedRecord>(raw)
                sealOrNull(raw)?.let { sealed ->
                    prefs.edit().putString(KEY_PIN_RECORD, sealed).apply()
                }
                return parsed
            }.getOrNull() ?: return null
        }
        return runCatching { json.decodeFromString<PinProtectedRecord>(decodedJson) }.getOrNull()
    }

    fun clearPinRecord() {
        prefs.edit()
            .remove(KEY_PIN_RECORD)
            .putInt(KEY_PIN_FAILED, 0)
            .apply()
        _settings.value = readSettings()
    }

    fun setPinFailedAttempts(count: Int) {
        prefs.edit().putInt(KEY_PIN_FAILED, count.coerceAtLeast(0)).apply()
        _settings.value = readSettings()
    }

    fun setPinMaxAttempts(maxAttempts: Int) {
        prefs.edit().putInt(KEY_PIN_MAX_ATTEMPTS, maxAttempts.coerceIn(3, 10)).apply()
        _settings.value = readSettings()
    }

    fun saveBiometricBlob(blob: BiometricWrappedBlob) {
        prefs.edit().putString(KEY_BIO_BLOB, json.encodeToString(blob)).apply()
        _settings.value = readSettings()
    }

    fun getBiometricBlob(): BiometricWrappedBlob? {
        val raw = prefs.getString(KEY_BIO_BLOB, null) ?: return null
        return runCatching { json.decodeFromString<BiometricWrappedBlob>(raw) }.getOrNull()
    }

    fun clearBiometricBlob() {
        prefs.edit().remove(KEY_BIO_BLOB).apply()
        BiometricKeyManager.deleteBiometricKey()
        _settings.value = readSettings()
    }

    fun saveSafeBiometricBlob(blob: BiometricWrappedBlob) {
        prefs.edit().putString(KEY_SAFE_BIO_BLOB, json.encodeToString(blob)).apply()
        _settings.value = readSettings()
    }

    fun getSafeBiometricBlob(): BiometricWrappedBlob? {
        val raw = prefs.getString(KEY_SAFE_BIO_BLOB, null) ?: return null
        return runCatching { json.decodeFromString<BiometricWrappedBlob>(raw) }.getOrNull()
    }

    fun clearSafeBiometricBlob() {
        prefs.edit().remove(KEY_SAFE_BIO_BLOB).apply()
        BiometricKeyManager.deleteSafeBiometricKey()
        _settings.value = readSettings()
    }

    fun getSafeLockoutState(): SafeLockoutLocalState {
        val lockedRaw = prefs.getLong(KEY_SAFE_LOCKED_UNTIL_MS, 0L)
        return SafeLockoutLocalState(
            failedAttempts = prefs.getInt(KEY_SAFE_FAILED_ATTEMPTS, 0),
            lockedUntilMs = lockedRaw.takeIf { it > 0L },
            recoveryRequired = prefs.getBoolean(KEY_SAFE_RECOVERY_REQUIRED, false),
        )
    }

    fun saveSafeLockoutState(state: SafeLockoutLocalState) {
        prefs.edit()
            .putInt(KEY_SAFE_FAILED_ATTEMPTS, state.failedAttempts.coerceAtLeast(0))
            .putLong(KEY_SAFE_LOCKED_UNTIL_MS, state.lockedUntilMs ?: 0L)
            .putBoolean(KEY_SAFE_RECOVERY_REQUIRED, state.recoveryRequired)
            .apply()
    }

    fun getSafeAutoLockMinutes(): Int = prefs.getInt(KEY_SAFE_AUTO_LOCK_MIN, 3).coerceIn(1, 15)

    fun setSafeAutoLockMinutes(minutes: Int) {
        prefs.edit().putInt(KEY_SAFE_AUTO_LOCK_MIN, minutes.coerceIn(1, 15)).apply()
    }

    fun setSafeFlagSecureEnabled(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_SAFE_FLAG_SECURE, enabled).apply()
        _settings.value = readSettings()
    }

    fun getSafeLockOnExit(): Boolean = prefs.getBoolean(KEY_SAFE_LOCK_ON_EXIT, false)

    fun setSafeLockOnExit(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_SAFE_LOCK_ON_EXIT, enabled).apply()
        _settings.value = readSettings()
    }

    fun getSafeViewMode(): String = prefs.getString(KEY_SAFE_VIEW_MODE, "LIST") ?: "LIST"

    fun setSafeViewMode(mode: String) {
        prefs.edit().putString(KEY_SAFE_VIEW_MODE, mode).apply()
    }

    fun getSafeSortMode(): String = prefs.getString(KEY_SAFE_SORT_MODE, "NAME_ASC") ?: "NAME_ASC"

    fun setSafeSortMode(mode: String) {
        prefs.edit().putString(KEY_SAFE_SORT_MODE, mode).apply()
    }

    private fun readSafeCustomFolders(): List<String> {
        val raw = prefs.getString(KEY_SAFE_CUSTOM_FOLDERS, null) ?: return emptyList()
        return runCatching { json.decodeFromString<List<String>>(raw) }
            .getOrDefault(emptyList())
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .distinct()
    }

    fun addSafeFolder(name: String) {
        val clean = name.trim()
        if (clean.isEmpty()) return
        val next = (_safeCustomFolders.value + clean).distinctBy { it.lowercase() }
        prefs.edit().putString(KEY_SAFE_CUSTOM_FOLDERS, json.encodeToString(next)).apply()
        _safeCustomFolders.value = next
    }

    fun renameSafeFolder(oldName: String, newName: String) {
        val cleanNew = newName.trim()
        if (cleanNew.isEmpty()) return
        val next = _safeCustomFolders.value
            .map { if (it == oldName) cleanNew else it }
            .ifEmpty { listOf(cleanNew) }
            .let { if (cleanNew in it) it else it + cleanNew }
            .distinctBy { it.lowercase() }
        prefs.edit().putString(KEY_SAFE_CUSTOM_FOLDERS, json.encodeToString(next)).apply()
        _safeCustomFolders.value = next
    }

    fun removeSafeFolder(name: String) {
        val next = _safeCustomFolders.value.filterNot { it == name }
        prefs.edit().putString(KEY_SAFE_CUSTOM_FOLDERS, json.encodeToString(next)).apply()
        _safeCustomFolders.value = next
    }

    fun clearSafeAllLocalState() {
        BiometricKeyManager.deleteSafeBiometricKey()
        prefs.edit()
            .remove(KEY_SAFE_BIO_BLOB)
            .remove(KEY_SAFE_FAILED_ATTEMPTS)
            .remove(KEY_SAFE_LOCKED_UNTIL_MS)
            .remove(KEY_SAFE_RECOVERY_REQUIRED)
            .remove(KEY_SAFE_AUTO_LOCK_MIN)
            .remove(KEY_SAFE_FLAG_SECURE)
            .remove(KEY_SAFE_LOCK_ON_EXIT)
            .remove(KEY_SAFE_CUSTOM_FOLDERS)
            .apply()
        _safeCustomFolders.value = emptyList()
        _settings.value = readSettings()
    }

    fun setAutoLockMinutes(minutes: Int) {
        prefs.edit().putInt(KEY_AUTO_LOCK_MIN, minutes).apply()
        _settings.value = readSettings()
    }

    fun setClipboardClearSeconds(seconds: Int) {
        prefs.edit().putInt(KEY_CLIPBOARD_SEC, seconds).apply()
        _settings.value = readSettings()
    }

    fun setClipboardNotificationsEnabled(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_CLIPBOARD_NOTIFICATIONS, enabled).apply()
        _settings.value = readSettings()
    }

    fun setFlagSecureEnabled(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_FLAG_SECURE, enabled).apply()
        _settings.value = readSettings()
    }

    fun setThemeMode(mode: AppThemeMode) {
        prefs.edit().putString(KEY_THEME_MODE, mode.name).apply()
        _settings.value = readSettings()
    }

    fun setLanguage(language: AppLanguage) {
        prefs.edit().putString(KEY_LANGUAGE, language.name).apply()
        _settings.value = readSettings()
    }

    fun setShowWebsiteIcons(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_SHOW_WEBSITE_ICONS, enabled).apply()
        _settings.value = readSettings()
    }

    fun setPrefillUsername(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_PREFILL_USERNAME, enabled).apply()
        _settings.value = readSettings()
    }

    fun setAddButtonOnLeft(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_ADD_BUTTON_ON_LEFT, enabled).apply()
        _settings.value = readSettings()
    }

    fun setCustomFingerprintDialog(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_CUSTOM_FINGERPRINT_DIALOG, enabled).apply()
        _settings.value = readSettings()
    }

    fun setWatchtowerChecks(weak: Boolean? = null, reused: Boolean? = null, twoFactor: Boolean? = null) {
        prefs.edit().apply {
            if (weak != null) putBoolean(KEY_WT_WEAK, weak)
            if (reused != null) putBoolean(KEY_WT_REUSED, reused)
            if (twoFactor != null) putBoolean(KEY_WT_2FA, twoFactor)
        }.apply()
        _settings.value = readSettings()
    }

    fun setDefaultIdentityId(id: String?) {
        prefs.edit().apply {
            if (id.isNullOrBlank()) remove(KEY_DEFAULT_IDENTITY_ID) else putString(KEY_DEFAULT_IDENTITY_ID, id)
        }.apply()
        _settings.value = readSettings()
    }

    fun setDefaultCardId(id: String?) {
        prefs.edit().apply {
            if (id.isNullOrBlank()) remove(KEY_DEFAULT_CARD_ID) else putString(KEY_DEFAULT_CARD_ID, id)
        }.apply()
        _settings.value = readSettings()
    }

    /**
     * Audit M-AN-5 (follow-up): the avatar (Base64 image) and the account profile
     * (name, birth date, phone, address, bio) are PII. They are sealed with the
     * Keystore key before they touch disk AND the whole prefs file is now
     * EncryptedSharedPreferences (see the `prefs` init above + EncryptedPrefs),
     * so the PII is protected twice. Returns false when sealing fails — the value
     * is NOT stored (callers keep the previous value; the E2EE profile cipher
     * on the server stays the source of truth).
     */
    fun setAccountAvatarBase64(b64: String?): Boolean {
        val editor = prefs.edit()
        if (b64.isNullOrBlank()) {
            editor.remove(KEY_ACCOUNT_AVATAR_B64)
        } else {
            val sealed = sealOrNull(b64) ?: return false
            editor.putString(KEY_ACCOUNT_AVATAR_B64, sealed)
        }
        editor.apply()
        _settings.value = readSettings()
        return true
    }

    fun setAccountProfile(profile: AccountProfileInfo): Boolean {
        val sealed = sealOrNull(json.encodeToString(profile)) ?: return false
        prefs.edit().putString(KEY_ACCOUNT_PROFILE_JSON, sealed).apply()
        _settings.value = readSettings()
        return true
    }

    private fun readAccountProfile(): AccountProfileInfo {
        val raw = unsealOrLegacy(prefs.getString(KEY_ACCOUNT_PROFILE_JSON, null))
            ?: return AccountProfileInfo()
        return runCatching { json.decodeFromString<AccountProfileInfo>(raw) }.getOrDefault(AccountProfileInfo())
    }

    fun setHomeSections(sections: List<HomeSectionPref>) {
        prefs.edit().putString(KEY_HOME_SECTIONS, json.encodeToString(sections)).apply()
        _settings.value = readSettings()
    }

    fun recordItemUse(itemId: String) {
        if (itemId.isBlank()) return
        val next = _itemUsageCounts.value.toMutableMap()
        next[itemId] = (next[itemId] ?: 0) + 1
        // Keep top 120 tracked items so prefs stay tiny
        val pruned = if (next.size > 120) {
            next.entries.sortedByDescending { it.value }.take(100).associate { it.key to it.value }
        } else {
            next
        }
        prefs.edit().putString(KEY_ITEM_USAGE_COUNTS, json.encodeToString(pruned)).apply()
        _itemUsageCounts.value = pruned
    }

    fun hasSeenOnboarding(): Boolean = prefs.getBoolean(KEY_ONBOARDING_SEEN, false)

    fun setOnboardingSeen(seen: Boolean) {
        prefs.edit().putBoolean(KEY_ONBOARDING_SEEN, seen).apply()
    }

    // --- Master-password unlock throttling (audit H-AN-4) ---
    // Local-only lockout: after 5 wrong master passwords the LOCAL unlock is frozen for
    // 15 minutes. The account itself is never locked; the user can still sign in on
    // another device / after the cooldown, or unlock with PIN/biometrics if configured.

    fun getMasterPasswordLockoutState(): MasterPasswordLockoutState {
        val lockedRaw = prefs.getLong(KEY_MP_LOCKED_UNTIL_MS, 0L)
        return MasterPasswordLockoutState(
            failedAttempts = prefs.getInt(KEY_MP_FAILED, 0),
            lockedUntilMs = lockedRaw.takeIf { it > 0L },
        )
    }

    fun recordMasterPasswordFailure(nowMs: Long = System.currentTimeMillis()): MasterPasswordLockoutState {
        val nextFailed = getMasterPasswordLockoutState().failedAttempts + 1
        val lockedUntil = if (nextFailed >= MasterPasswordLockoutState.MAX_ATTEMPTS) {
            nowMs + MasterPasswordLockoutState.LOCKOUT_MS
        } else {
            null
        }
        prefs.edit()
            .putInt(KEY_MP_FAILED, nextFailed)
            .putLong(KEY_MP_LOCKED_UNTIL_MS, lockedUntil ?: 0L)
            .apply()
        return MasterPasswordLockoutState(nextFailed, lockedUntil)
    }

    fun resetMasterPasswordFailures() {
        prefs.edit()
            .putInt(KEY_MP_FAILED, 0)
            .putLong(KEY_MP_LOCKED_UNTIL_MS, 0L)
            .apply()
    }

    // --- Certificate pinning (audit M-AN-1) ---

    fun isCertificatePinningEnabled(): Boolean =
        prefs.getBoolean(KEY_CERT_PINNING_ENABLED, true)

    fun setCertificatePinningEnabled(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_CERT_PINNING_ENABLED, enabled).apply()
        _settings.value = readSettings()
    }

    /** User-configured SPKI pins: host -> list of `sha256/<base64>` pins. */
    fun getCertificatePins(): Map<String, List<String>> {
        val raw = prefs.getString(KEY_CERT_PINS_JSON, null) ?: return emptyMap()
        return runCatching { json.decodeFromString<Map<String, List<String>>>(raw) }
            .getOrDefault(emptyMap())
            .mapKeys { it.key.lowercase().trimEnd('.') }
            .mapValues { (_, pins) -> pins.map { it.trim() }.filter { it.startsWith("sha256/") } }
            .filterValues { it.isNotEmpty() }
    }

    fun setCertificatePins(pins: Map<String, List<String>>) {
        val clean = pins
            .mapKeys { it.key.trim().lowercase().trimEnd('.') }
            // Full SPKI validation (44-char base64 = 32-byte SHA-256), not just the
            // "sha256/" prefix — a malformed pin must never be stored, or the app
            // would refuse to connect to that host until the user fixes it.
            .mapValues { (_, v) -> v.map { it.trim() }.filter { CertificatePinning.validatePin(it) }.distinct() }
            .filterKeys { it.isNotBlank() }
            .filterValues { it.isNotEmpty() }
        prefs.edit().putString(KEY_CERT_PINS_JSON, json.encodeToString(clean)).apply()
        _settings.value = readSettings()
    }

    // --- Favicon privacy (audit L-AN-2) ---

    fun setAllowThirdPartyFavicons(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_ALLOW_3P_FAVICONS, enabled).apply()
        _settings.value = readSettings()
    }

    // --- Durable clipboard auto-clear (audit M-AN-8) ---
    // Only the SHA-256 hash of the copied secret is persisted — never the secret itself —
    // together with its expiry, so an AlarmManager alarm (or an app restart) can still
    // clear the clipboard after the process dies.

    fun setPendingClipboardClear(secretHashHex: String, expiresAtMs: Long, label: String?) {
        prefs.edit()
            .putString(KEY_CLIPBOARD_PENDING_HASH, secretHashHex)
            .putLong(KEY_CLIPBOARD_PENDING_EXPIRES_MS, expiresAtMs)
            .putString(KEY_CLIPBOARD_PENDING_LABEL, label)
            .apply()
    }

    fun getPendingClipboardClear(): Triple<String, Long, String?>? {
        val hash = prefs.getString(KEY_CLIPBOARD_PENDING_HASH, null) ?: return null
        val expires = prefs.getLong(KEY_CLIPBOARD_PENDING_EXPIRES_MS, 0L)
        if (expires <= 0L) return null
        return Triple(hash, expires, prefs.getString(KEY_CLIPBOARD_PENDING_LABEL, null))
    }

    fun clearPendingClipboardClear() {
        prefs.edit()
            .remove(KEY_CLIPBOARD_PENDING_HASH)
            .remove(KEY_CLIPBOARD_PENDING_EXPIRES_MS)
            .remove(KEY_CLIPBOARD_PENDING_LABEL)
            .apply()
    }

    fun clearSessionForLogout() {
        val savedServer = getServerUrl()
        val savedTheme = _settings.value.themeMode
        val savedLang = _settings.value.language
        BiometricKeyManager.deleteBiometricKey()
        BiometricKeyManager.deleteSafeBiometricKey()
        prefs.edit()
            .remove(KEY_EMAIL)
            .remove(KEY_KDF_SALT)
            .remove(KEY_PROTECTED_KEY)
            .remove(KEY_ACCESS_TOKEN)
            .remove(KEY_REFRESH_TOKEN)
            .remove(KEY_LAST_SYNC)
            .remove(KEY_LAST_REV)
            .remove(KEY_PIN_RECORD)
            .remove(KEY_PIN_FAILED)
            .remove(KEY_MP_FAILED)
            .remove(KEY_MP_LOCKED_UNTIL_MS)
            .remove(KEY_CLIPBOARD_PENDING_HASH)
            .remove(KEY_CLIPBOARD_PENDING_EXPIRES_MS)
            .remove(KEY_CLIPBOARD_PENDING_LABEL)
            .remove(KEY_BIO_BLOB)
            .remove(KEY_SAFE_BIO_BLOB)
            .remove(KEY_SAFE_FAILED_ATTEMPTS)
            .remove(KEY_SAFE_LOCKED_UNTIL_MS)
            .remove(KEY_SAFE_RECOVERY_REQUIRED)
            .remove(KEY_SAFE_AUTO_LOCK_MIN)
            .remove(KEY_SAFE_FLAG_SECURE)
            .remove(KEY_SAFE_LOCK_ON_EXIT)
            .remove(KEY_SAFE_CUSTOM_FOLDERS)
            .remove(KEY_DEFAULT_IDENTITY_ID)
            .remove(KEY_DEFAULT_CARD_ID)
            .remove(KEY_ACCOUNT_AVATAR_B64)
            .remove(KEY_ACCOUNT_PROFILE_JSON)
            .remove(KEY_ITEM_USAGE_COUNTS)
            .putString(KEY_SERVER_URL, savedServer)
            .putString(KEY_THEME_MODE, savedTheme.name)
            .putString(KEY_LANGUAGE, savedLang.name)
            .apply()
        _account.value = readAccountMeta()
        _settings.value = readSettings()
        _itemUsageCounts.value = emptyMap()
        _safeCustomFolders.value = emptyList()
    }

    private fun readAccountMeta(): AccountMeta = AccountMeta(
        serverUrl = getServerUrl(),
        email = prefs.getString(KEY_EMAIL, "").orEmpty(),
        kdfConfig = KdfConfig(
            kdfType = prefs.getInt(KEY_KDF_TYPE, KdfConfig.KDF_ARGON2ID),
            iterations = prefs.getInt(KEY_KDF_ITER, KdfConfig.DEFAULT_ARGON2_ITERATIONS),
            memoryMiB = prefs.getInt(KEY_KDF_MEM, KdfConfig.DEFAULT_ARGON2_MEMORY_MIB),
            parallelism = prefs.getInt(KEY_KDF_PAR, KdfConfig.DEFAULT_ARGON2_PARALLELISM),
        ),
        kdfSaltB64 = prefs.getString(KEY_KDF_SALT, null)?.takeIf { it.isNotBlank() },
        protectedSymmetricKey = prefs.getString(KEY_PROTECTED_KEY, "").orEmpty(),
        lastSyncMs = prefs.getLong(KEY_LAST_SYNC, 0L),
        lastRevisionMs = prefs.getLong(KEY_LAST_REV, 0L),
    )

    private fun readHomeSections(): List<HomeSectionPref> {
        val raw = prefs.getString(KEY_HOME_SECTIONS, null)
        val parsed = raw?.let { runCatching { json.decodeFromString<List<HomeSectionPref>>(it) }.getOrNull() }
        if (parsed.isNullOrEmpty()) return SecuritySettings.DEFAULT_HOME_SECTIONS
        // Ensure any newly introduced section types are added cleanly (Summary Card prepended)
        val valid = parsed.filter { it.toTypeOrNull() != null }
        val knownIds = valid.map { it.id }.toSet()
        val summaryMissing = if (HomeSectionType.SUMMARY_CARD.name !in knownIds) {
            listOf(HomeSectionPref(HomeSectionType.SUMMARY_CARD.name, true))
        } else {
            emptyList()
        }
        val otherMissing = SecuritySettings.DEFAULT_HOME_SECTIONS.filter {
            it.id !in knownIds && it.id != HomeSectionType.SUMMARY_CARD.name
        }
        return (summaryMissing + valid + otherMissing).ifEmpty {
            SecuritySettings.DEFAULT_HOME_SECTIONS
        }
    }

    private fun readUsageCounts(): Map<String, Int> {
        val raw = prefs.getString(KEY_ITEM_USAGE_COUNTS, null) ?: return emptyMap()
        return runCatching { json.decodeFromString<Map<String, Int>>(raw) }.getOrDefault(emptyMap())
    }

    private fun readSettings(): SecuritySettings {
        val pinRec = getPinRecord()
        val bioBlob = getBiometricBlob()
        val safeBioBlob = getSafeBiometricBlob()
        val themeName = prefs.getString(KEY_THEME_MODE, AppThemeMode.DARK.name)
        val theme = runCatching { AppThemeMode.valueOf(themeName ?: AppThemeMode.DARK.name) }
            .getOrDefault(AppThemeMode.DARK)
        val langName = prefs.getString(KEY_LANGUAGE, AppLanguage.SYSTEM.name)
        val language = runCatching { AppLanguage.valueOf(langName ?: AppLanguage.SYSTEM.name) }
            .getOrDefault(AppLanguage.SYSTEM)

        return SecuritySettings(
            autoLockMinutes = prefs.getInt(KEY_AUTO_LOCK_MIN, 5),
            clipboardClearSeconds = prefs.getInt(KEY_CLIPBOARD_SEC, 30),
            clipboardNotificationsEnabled = prefs.getBoolean(KEY_CLIPBOARD_NOTIFICATIONS, true),
            flagSecureEnabled = prefs.getBoolean(KEY_FLAG_SECURE, true),
            themeMode = theme,
            language = language,
            biometricEnabled = bioBlob != null,
            safeBiometricEnabled = safeBioBlob != null,
            safeFlagSecureEnabled = prefs.getBoolean(KEY_SAFE_FLAG_SECURE, true),
            safeLockOnExit = prefs.getBoolean(KEY_SAFE_LOCK_ON_EXIT, false),
            pinEnabled = pinRec != null,
            pinLength = pinRec?.pinLength ?: 6,
            pinMaxAttempts = prefs.getInt(KEY_PIN_MAX_ATTEMPTS, PinCrypto.DEFAULT_PIN_MAX_ATTEMPTS),
            pinFailedAttempts = prefs.getInt(KEY_PIN_FAILED, 0),
            showWebsiteIcons = prefs.getBoolean(KEY_SHOW_WEBSITE_ICONS, true),
            allowThirdPartyFavicons = prefs.getBoolean(KEY_ALLOW_3P_FAVICONS, false),
            certificatePinningEnabled = prefs.getBoolean(KEY_CERT_PINNING_ENABLED, true),
            prefillUsername = prefs.getBoolean(KEY_PREFILL_USERNAME, true),
            addButtonOnLeft = prefs.getBoolean(KEY_ADD_BUTTON_ON_LEFT, false),
            customFingerprintDialog = prefs.getBoolean(KEY_CUSTOM_FINGERPRINT_DIALOG, true),
            checkWeakPasswords = prefs.getBoolean(KEY_WT_WEAK, true),
            checkReusedPasswords = prefs.getBoolean(KEY_WT_REUSED, true),
            checkTwoFactor = prefs.getBoolean(KEY_WT_2FA, true),
            defaultIdentityId = prefs.getString(KEY_DEFAULT_IDENTITY_ID, null),
            defaultCardId = prefs.getString(KEY_DEFAULT_CARD_ID, null),
            accountAvatarBase64 = unsealOrLegacy(prefs.getString(KEY_ACCOUNT_AVATAR_B64, null)),
            accountProfile = readAccountProfile(),
            homeSections = readHomeSections(),
        )
    }
}
