package io.openvault.app.data

import android.os.Build
import io.openvault.app.core.crypto.BitwardenCryptoEngine
import io.openvault.app.core.crypto.CipherType
import io.openvault.app.core.crypto.DomainMatcher
import io.openvault.app.core.crypto.ImportVaultSummary
import io.openvault.app.core.crypto.KdfConfig
import io.openvault.app.core.crypto.MacVerificationException
import io.openvault.app.core.crypto.PasskeyCryptoEngine
import io.openvault.app.core.crypto.PinCrypto
import io.openvault.app.core.crypto.SecureNoteCategory
import io.openvault.app.core.crypto.SymmetricKey
import io.openvault.app.core.crypto.VaultCipherCodec
import io.openvault.app.core.crypto.VaultFido2Credential
import io.openvault.app.core.crypto.VaultField
import io.openvault.app.core.crypto.VaultFolder
import io.openvault.app.core.crypto.VaultImportExport
import io.openvault.app.core.crypto.VaultItem
import io.openvault.app.core.crypto.VaultLogin
import io.openvault.app.core.crypto.VaultUri
import io.openvault.app.core.crypto.WatchtowerAnalyzer
import io.openvault.app.core.crypto.WatchtowerReport
import io.openvault.app.core.database.EncryptedCipherEntity
import io.openvault.app.core.database.EncryptedFolderEntity
import io.openvault.app.core.database.VaultDao
import io.openvault.app.core.network.BitwardenApiClient
import io.openvault.app.core.network.ChangeMasterPasswordRequest
import io.openvault.app.core.network.CipherDto
import io.openvault.app.core.network.FolderDto
import io.openvault.app.core.network.ImportVaultRequest
import io.openvault.app.core.network.R2BackupItemDto
import io.openvault.app.core.network.R2BackupResultDto
import io.openvault.app.core.network.RegisterKeysDto
import io.openvault.app.core.network.RegisterRequest
import io.openvault.app.core.security.AccountProfileInfo
import io.openvault.app.core.security.AppPreferences
import io.openvault.app.core.security.BiometricKeyManager
import io.openvault.app.core.security.MasterPasswordLockoutState
import io.openvault.app.core.security.VaultLockState
import io.openvault.app.core.security.VaultSessionManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import javax.crypto.Cipher

data class PinUnlockOutcome(
    val success: Boolean,
    val errorMessage: String? = null,
    val remainingAttempts: Int = 0,
    val pinWiped: Boolean = false,
)

/** Result of a master-password unlock attempt (audit H-AN-4). */
data class MasterPasswordUnlockOutcome(
    val success: Boolean,
    val errorMessage: String? = null,
    val remainingAttempts: Int = -1,
    val lockedUntilMs: Long? = null,
)

class VaultRepository(
    private val api: BitwardenApiClient,
    private val dao: VaultDao,
    val session: VaultSessionManager,
    val preferences: AppPreferences,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    /** Serialises passkey counter updates so two parallel signatures cannot lose an increment (M-AN-7). */
    private val passkeyCounterMutex = Mutex()

    @Volatile
    var onLogoutCleanup: (suspend () -> Unit)? = null

    @Volatile
    private var isSavingProfile = false

    @Volatile
    private var localProfileUpdatedAtMs = 0L

    private val _isSyncing = MutableStateFlow(false)
    val isSyncing: StateFlow<Boolean> = _isSyncing.asStateFlow()

    val folders: StateFlow<List<VaultFolder>> = combine(
        dao.observeFolders(),
        session.lockState,
    ) { entities, state ->
        val key = session.getActiveKey()
        if (state != VaultLockState.UNLOCKED || key == null) {
            emptyList()
        } else {
            entities.map { entity ->
                VaultCipherCodec.decryptFolder(
                    FolderDto(entity.id, entity.encryptedName, entity.revisionDate),
                    key,
                )
            }.sortedBy { it.name.lowercase() }
        }
    }.stateIn(scope, SharingStarted.Eagerly, emptyList())

    val items: StateFlow<List<VaultItem>> = combine(
        dao.observeCiphers(),
        session.lockState,
    ) { entities, state ->
        val key = session.getActiveKey()
        if (state != VaultLockState.UNLOCKED || key == null) {
            emptyList()
        } else {
            val allDecrypted = entities.mapNotNull { entity ->
                runCatching {
                    val dto = json.decodeFromString<CipherDto>(entity.encryptedJson)
                    VaultCipherCodec.decryptCipher(dto, key)
                }.getOrNull()
            }
            val profileItem = allDecrypted
                .filter { !it.isDeleted && it.isInternalProfileItem }
                .maxByOrNull { it.revisionDate ?: it.creationDate ?: "" }
            if (profileItem != null &&
                !isSavingProfile &&
                (System.currentTimeMillis() - localProfileUpdatedAtMs > 8_000L)
            ) {
                val syncedAvatar = profileItem.syncedAccountAvatarBase64
                if (preferences.settings.value.accountAvatarBase64 != syncedAvatar) {
                    preferences.setAccountAvatarBase64(syncedAvatar)
                }
                val syncedProfileJson = profileItem.syncedAccountProfileJson
                if (syncedProfileJson != null) {
                    runCatching { json.decodeFromString<AccountProfileInfo>(syncedProfileJson) }
                        .getOrNull()
                        ?.let { remoteProfile ->
                            if (preferences.settings.value.accountProfile != remoteProfile) {
                                preferences.setAccountProfile(remoteProfile)
                            }
                        }
                }
            }
            allDecrypted
                .filter { !it.isInternalProfileItem }
                .sortedWith(
                    compareByDescending<VaultItem> { it.favorite }
                        .thenBy { it.name.lowercase() },
                )
        }
    }.stateIn(scope, SharingStarted.Eagerly, emptyList())

    val watchtower: StateFlow<WatchtowerReport> = items
        .map { WatchtowerAnalyzer.analyze(it) }
        .stateIn(scope, SharingStarted.Eagerly, WatchtowerReport())

    suspend fun login(
        serverUrl: String,
        email: String,
        masterPassword: String,
    ) = withContext(Dispatchers.Default) {
        val cleanEmail = BitwardenCryptoEngine.normalizeEmail(email)
        val pre = api.prelogin(serverUrl, cleanEmail)
        val kdfConfig = KdfConfig(
            kdfType = pre.kdf,
            iterations = pre.kdfIterations,
            memoryMiB = pre.kdfMemory,
            parallelism = pre.kdfParallelism,
        )
        // Audit L-CR-2: refuse to derive with a below-floor KDF config (legacy floor for
        // existing accounts; see BitwardenCryptoEngine.validateKdfConfig).
        BitwardenCryptoEngine.validateKdfConfig(kdfConfig, isNewAccount = false)
        val previous = preferences.account.value
        val cachedSalt = if (previous.email == cleanEmail) previous.kdfSaltB64 else null
        val effectiveSaltB64 = pre.kdfSalt?.takeIf { it.isNotBlank() } ?: cachedSalt
        val saltOverride = BitwardenCryptoEngine.resolveKdfSalt(pre.kdfSalt, cachedSalt)
        val masterKey = BitwardenCryptoEngine.deriveMasterKey(masterPassword, cleanEmail, kdfConfig, saltOverride)
        val authHash = BitwardenCryptoEngine.computeMasterPasswordHash(masterKey, masterPassword, 1)
        val stretched = BitwardenCryptoEngine.stretchMasterKey(masterKey)
        try {
            val token = api.loginWithPassword(
                serverUrl = serverUrl,
                email = cleanEmail,
                masterPasswordHash = authHash,
                deviceId = preferences.getOrCreateDeviceId(),
                deviceName = "${Build.MANUFACTURER} ${Build.MODEL}".trim(),
            )
            val userKey = BitwardenCryptoEngine.unprotectSymmetricKey(token.key, stretched)
            try {
                preferences.saveAccountSession(
                    serverUrl = serverUrl,
                    email = cleanEmail,
                    kdfConfig = KdfConfig(
                        kdfType = token.kdf,
                        iterations = token.kdfIterations,
                        memoryMiB = token.kdfMemory,
                        parallelism = token.kdfParallelism,
                    ),
                    protectedSymmetricKey = token.key,
                    accessToken = token.accessToken,
                    refreshToken = token.refreshToken,
                    kdfSaltB64 = effectiveSaltB64,
                )
                session.unlock(userKey)
            } finally {
                userKey.wipe()
            }
        } finally {
            masterKey.fill(0)
            stretched.wipe()
        }
        runCatching { syncNow(force = true) }
    }

    suspend fun register(
        serverUrl: String,
        email: String,
        name: String?,
        masterPassword: String,
        hint: String?,
    ) = withContext(Dispatchers.Default) {
        val cleanEmail = BitwardenCryptoEngine.normalizeEmail(email)
        val kdfConfig = KdfConfig(
            kdfType = KdfConfig.KDF_ARGON2ID,
            iterations = KdfConfig.DEFAULT_ARGON2_ITERATIONS,
            memoryMiB = KdfConfig.DEFAULT_ARGON2_MEMORY_MIB,
            parallelism = KdfConfig.DEFAULT_ARGON2_PARALLELISM,
        )
        BitwardenCryptoEngine.validateKdfConfig(kdfConfig, isNewAccount = true)
        val probe = runCatching { api.prelogin(serverUrl, cleanEmail) }.getOrNull()
        val kdfSaltB64 = if (probe?.kdfSaltSupported == true) {
            BitwardenCryptoEngine.generateKdfSaltB64()
        } else {
            null
        }
        val saltOverride = kdfSaltB64?.let { BitwardenCryptoEngine.parseKdfSaltB64OrThrow(it) }
        val masterKey = BitwardenCryptoEngine.deriveMasterKey(masterPassword, cleanEmail, kdfConfig, saltOverride)
        val authHash = BitwardenCryptoEngine.computeMasterPasswordHash(masterKey, masterPassword, 1)
        val stretched = BitwardenCryptoEngine.stretchMasterKey(masterKey)
        val userKey = BitwardenCryptoEngine.generateUserSymmetricKey()
        try {
            val protectedKey = BitwardenCryptoEngine.protectSymmetricKey(userKey, stretched)
            val rsaKeys = BitwardenCryptoEngine.generateRsa2048KeyPair(userKey)
            val keysDto = RegisterKeysDto(
                publicKey = rsaKeys.publicKeyB64,
                encryptedPrivateKey = rsaKeys.encryptedPrivateKey,
            )
            api.register(
                serverUrl = serverUrl,
                payload = RegisterRequest(
                    email = cleanEmail,
                    name = name?.takeIf { it.isNotBlank() },
                    masterPasswordHash = authHash,
                    masterPasswordHint = hint?.takeIf { it.isNotBlank() },
                    key = protectedKey,
                    userSymmetricKey = protectedKey,
                    kdf = kdfConfig.kdfType,
                    kdfIterations = kdfConfig.iterations,
                    kdfMemory = kdfConfig.memoryMiB,
                    kdfParallelism = kdfConfig.parallelism,
                    kdfSalt = kdfSaltB64,
                    keys = keysDto,
                    userAsymmetricKeys = keysDto,
                ),
            )
        } finally {
            masterKey.fill(0)
            stretched.wipe()
            userKey.wipe()
        }
        // Automatically sign in after successful registration
        login(serverUrl, cleanEmail, masterPassword)
    }

    /**
     * Master-password unlock with throttling (audit H-AN-4), mirroring the PIN / Safe
     * policy: wrong attempts are counted, each failure is answered after a progressive
     * delay (1s → 2s → 4s → 8s → 16s), and after 5 failures the LOCAL unlock is frozen
     * for 15 minutes. The counter resets on success. Only the local unlock is locked —
     * the account itself is never locked, and PIN/biometric unlock still work.
     */
    suspend fun unlockWithMasterPassword(masterPassword: String): MasterPasswordUnlockOutcome =
        withContext(Dispatchers.Default) {
            val meta = preferences.account.value
            if (!meta.isLoggedIn) {
                return@withContext MasterPasswordUnlockOutcome(false, "Chưa đăng nhập.")
            }

            val now = System.currentTimeMillis()
            val lockout = preferences.getMasterPasswordLockoutState()
            val lockedUntil = lockout.lockedUntilMs?.takeIf { it > now }
            if (lockedUntil != null) {
                val minutesLeft = ((lockedUntil - now) / 60_000L).coerceAtLeast(1L)
                return@withContext MasterPasswordUnlockOutcome(
                    success = false,
                    errorMessage = "Nhập sai mật khẩu chính quá 5 lần. Mở khóa tạm thời bị khóa, thử lại sau khoảng $minutesLeft phút.",
                    remainingAttempts = 0,
                    lockedUntilMs = lockedUntil,
                )
            }

            val masterKey = BitwardenCryptoEngine.deriveMasterKey(
                masterPassword = masterPassword,
                email = meta.email,
                config = meta.kdfConfig,
                saltOverride = BitwardenCryptoEngine.resolveKdfSalt(null, meta.kdfSaltB64),
            )
            val stretched = BitwardenCryptoEngine.stretchMasterKey(masterKey)
            try {
                val userKey = BitwardenCryptoEngine.unprotectSymmetricKey(
                    meta.protectedSymmetricKey,
                    stretched,
                )
                try {
                    session.unlock(userKey)
                    preferences.resetMasterPasswordFailures()
                    preferences.setPinFailedAttempts(0)
                } finally {
                    userKey.wipe()
                }
                MasterPasswordUnlockOutcome(success = true)
            } catch (_: MacVerificationException) {
                val state = preferences.recordMasterPasswordFailure(now)
                // Progressive delay BEFORE answering, so automated guessing is throttled
                // even before the 5-attempt lockout kicks in.
                delay(MasterPasswordLockoutState.delaySecondsFor(state.failedAttempts) * 1_000L)
                val remaining = (MasterPasswordLockoutState.MAX_ATTEMPTS - state.failedAttempts)
                    .coerceAtLeast(0)
                MasterPasswordUnlockOutcome(
                    success = false,
                    errorMessage = if (state.lockedUntilMs != null) {
                        "Nhập sai mật khẩu chính quá 5 lần. Mở khóa tạm thời bị khóa 15 phút."
                    } else {
                        "Mật khẩu chính không đúng (còn $remaining lần thử)."
                    },
                    remainingAttempts = remaining,
                    lockedUntilMs = state.lockedUntilMs,
                )
            } finally {
                masterKey.fill(0)
                stretched.wipe()
            }
        }

    suspend fun unlockWithPin(pin: String): PinUnlockOutcome = withContext(Dispatchers.Default) {
        val record = preferences.getPinRecord()
            ?: return@withContext PinUnlockOutcome(false, "Mã PIN chưa được thiết lập.")
        val settings = preferences.settings.value

        try {
            val userKey = PinCrypto.unprotectUserKeyWithPin(record, pin)
            try {
                session.unlock(userKey)
                preferences.setPinFailedAttempts(0)
            } finally {
                userKey.wipe()
            }
            PinUnlockOutcome(success = true)
        } catch (_: MacVerificationException) {
            val nextFailed = settings.pinFailedAttempts + 1
            val remaining = (settings.pinMaxAttempts - nextFailed).coerceAtLeast(0)
            if (remaining <= 0) {
                preferences.clearPinRecord()
                PinUnlockOutcome(
                    success = false,
                    errorMessage = "Nhập sai mã PIN quá giới hạn. Mã PIN đã bị xóa — hãy dùng Mật khẩu chính.",
                    remainingAttempts = 0,
                    pinWiped = true,
                )
            } else {
                preferences.setPinFailedAttempts(nextFailed)
                PinUnlockOutcome(
                    success = false,
                    errorMessage = "Mã PIN không đúng (còn $remaining lần thử).",
                    remainingAttempts = remaining,
                )
            }
        }
    }

    suspend fun enablePin(pin: String) = withContext(Dispatchers.Default) {
        val key = session.getActiveKey() ?: error("Kho đang bị khóa.")
        val record = PinCrypto.protectUserKeyWithPin(key, pin)
        preferences.savePinRecord(record)
    }

    fun disablePin() {
        preferences.clearPinRecord()
    }

    fun enableBiometricWithCipher(authenticatedCipher: Cipher) {
        val key = session.getActiveKey() ?: error("Kho đang bị khóa.")
        val blob = BiometricKeyManager.encryptUserKeyWithAuthenticatedCipher(authenticatedCipher, key)
        preferences.saveBiometricBlob(blob)
    }

    fun unlockWithBiometricCipher(authenticatedCipher: Cipher): Boolean {
        val blob = preferences.getBiometricBlob() ?: return false
        return try {
            val userKey = BiometricKeyManager.decryptUserKeyWithAuthenticatedCipher(
                authenticatedCipher,
                blob,
            )
            try {
                session.unlock(userKey)
                preferences.setPinFailedAttempts(0)
            } finally {
                userKey.wipe()
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    fun disableBiometric() {
        preferences.clearBiometricBlob()
    }

    suspend fun syncNow(force: Boolean = false): Boolean = withContext(Dispatchers.IO) {
        if (!preferences.account.value.isLoggedIn) return@withContext false
        if (_isSyncing.value) return@withContext false
        _isSyncing.value = true
        try {
            val remoteRevision = runCatching { api.getRevisionDate() }.getOrNull()
            val localRevision = preferences.account.value.lastRevisionMs
            val hasLocalData = dao.getAllCiphersOnce().isNotEmpty()
            if (!force && remoteRevision != null && remoteRevision == localRevision && hasLocalData) {
                preferences.updateSyncTimestamps(System.currentTimeMillis(), remoteRevision)
                return@withContext true
            }

            val syncResp = api.sync()
            val folderEntities = syncResp.folders.map {
                EncryptedFolderEntity(
                    id = it.id,
                    encryptedName = it.name,
                    revisionDate = it.revisionDate,
                )
            }
            val cipherEntities = syncResp.ciphers.map { it.toEntity() }
            dao.replaceAllSyncData(folderEntities, cipherEntities)
            preferences.updateSyncTimestamps(
                lastSyncMs = System.currentTimeMillis(),
                lastRevisionMs = remoteRevision ?: System.currentTimeMillis(),
            )
            true
        } finally {
            _isSyncing.value = false
        }
    }

    suspend fun saveItem(item: VaultItem): VaultItem = withContext(Dispatchers.IO) {
        val key = session.getActiveKey() ?: error("Kho đang bị khóa.")
        val req = VaultCipherCodec.encryptCipher(item, key)
        val savedDto = if (item.id.isBlank()) {
            api.createCipher(req)
        } else {
            api.updateCipher(item.id, req)
        }
        dao.upsertCipher(savedDto.toEntity())
        VaultCipherCodec.decryptCipher(savedDto, key)
    }

    suspend fun toggleFavorite(item: VaultItem) {
        saveItem(item.copy(favorite = !item.favorite))
    }

    suspend fun softDeleteItem(id: String) = withContext(Dispatchers.IO) {
        api.softDeleteCipher(id)
        syncNow(force = true)
    }

    suspend fun restoreItem(id: String) = withContext(Dispatchers.IO) {
        val restored = api.restoreCipher(id)
        dao.upsertCipher(restored.toEntity())
    }

    suspend fun hardDeleteItem(id: String) = withContext(Dispatchers.IO) {
        api.hardDeleteCipher(id)
        dao.deleteCipherById(id)
    }

    suspend fun createFolder(name: String): VaultFolder = withContext(Dispatchers.IO) {
        val key = session.getActiveKey() ?: error("Kho đang bị khóa.")
        val encName = VaultCipherCodec.encryptFolderName(name.trim(), key)
        val dto = api.createFolder(encName)
        dao.upsertFolder(EncryptedFolderEntity(dto.id, dto.name, dto.revisionDate))
        VaultCipherCodec.decryptFolder(dto, key)
    }

    suspend fun deleteFolder(id: String) = withContext(Dispatchers.IO) {
        api.deleteFolder(id)
        dao.deleteFolderById(id)
        syncNow(force = true)
    }

    suspend fun triggerR2Backup(): R2BackupResultDto = api.triggerR2Backup()

    suspend fun listR2Backups(): List<R2BackupItemDto> = api.listR2Backups()

    suspend fun saveAccountAvatar(avatarBase64: String?): Boolean {
        val cleaned = avatarBase64?.trim()?.takeIf { it.isNotEmpty() }
        localProfileUpdatedAtMs = System.currentTimeMillis()
        preferences.setAccountAvatarBase64(cleaned)
        return persistInternalProfileCipher(
            avatarBase64 = cleaned,
            profile = preferences.settings.value.accountProfile,
        )
    }

    suspend fun saveAccountProfile(profile: AccountProfileInfo): Boolean {
        val normalized = profile.copy(
            displayName = profile.displayName.trim(),
            birthDate = profile.birthDate.trim(),
            phone = profile.phone.trim(),
            city = profile.city.trim(),
            address = profile.address.trim(),
            bio = profile.bio.trim(),
        )
        localProfileUpdatedAtMs = System.currentTimeMillis()
        preferences.setAccountProfile(normalized)
        return persistInternalProfileCipher(
            avatarBase64 = preferences.settings.value.accountAvatarBase64,
            profile = normalized,
        )
    }

    private suspend fun persistInternalProfileCipher(
        avatarBase64: String?,
        profile: AccountProfileInfo,
    ): Boolean = withContext(Dispatchers.IO) {
        isSavingProfile = true
        localProfileUpdatedAtMs = System.currentTimeMillis()
        try {
            val key = session.getActiveKey() ?: return@withContext false

            val existingProfile = dao.getAllCiphersOnce()
                .mapNotNull { entity ->
                    runCatching {
                        val dto = json.decodeFromString<CipherDto>(entity.encryptedJson)
                        VaultCipherCodec.decryptCipher(dto, key)
                    }.getOrNull()
                }
                .filter { !it.isDeleted && it.isInternalProfileItem }
                .maxByOrNull { it.revisionDate ?: it.creationDate ?: "" }

            val otherFields = existingProfile?.fields?.filter {
                it.name != VaultItem.ACCOUNT_AVATAR_FIELD_NAME &&
                    it.name != VaultItem.ACCOUNT_PROFILE_FIELD_NAME
            }.orEmpty()
            val encodedProfile = json.encodeToString(profile)
            val profileItem = (existingProfile ?: VaultItem(
                type = CipherType.SECURE_NOTE,
                secureNoteType = SecureNoteCategory.NOTE.typeCode,
                name = VaultItem.PROFILE_SYNC_CIPHER_NAME,
            )).copy(
                name = VaultItem.PROFILE_SYNC_CIPHER_NAME,
                fields = otherFields + listOf(
                    VaultField(
                        name = VaultItem.ACCOUNT_AVATAR_FIELD_NAME,
                        value = avatarBase64.orEmpty(),
                        type = 1,
                    ),
                    VaultField(
                        name = VaultItem.ACCOUNT_PROFILE_FIELD_NAME,
                        value = encodedProfile,
                        type = 1,
                    ),
                ),
            )
            localProfileUpdatedAtMs = System.currentTimeMillis()
            val synced = runCatching { saveItem(profileItem) }.isSuccess
            localProfileUpdatedAtMs = System.currentTimeMillis()
            synced
        } finally {
            isSavingProfile = false
        }
    }

    suspend fun changeMasterPassword(
        currentPassword: String,
        newPassword: String,
        hint: String? = null,
    ) = withContext(Dispatchers.Default) {
        val isVi = preferences.settings.value.language.isVietnameseActive()
        val meta = preferences.account.value
        require(meta.isLoggedIn) { if (isVi) "Chưa đăng nhập." else "Not signed in." }
        require(newPassword.length >= 8) {
            if (isVi) "Mật khẩu chính mới phải dài tối thiểu 8 ký tự."
            else "New Master Password must be at least 8 characters."
        }
        require(newPassword != currentPassword) {
            if (isVi) "Mật khẩu mới không được trùng mật khẩu hiện tại."
            else "New Master Password must differ from current password."
        }

        val saltOverride = BitwardenCryptoEngine.resolveKdfSalt(null, meta.kdfSaltB64)
        val oldMasterKey = BitwardenCryptoEngine.deriveMasterKey(currentPassword, meta.email, meta.kdfConfig, saltOverride)
        val oldAuthHash = BitwardenCryptoEngine.computeMasterPasswordHash(oldMasterKey, currentPassword, 1)
        val oldStretched = BitwardenCryptoEngine.stretchMasterKey(oldMasterKey)
        val userKey = try {
            BitwardenCryptoEngine.unprotectSymmetricKey(meta.protectedSymmetricKey, oldStretched)
        } catch (_: MacVerificationException) {
            oldMasterKey.fill(0)
            oldStretched.wipe()
            error(if (isVi) "Mật khẩu chính hiện tại không đúng." else "Current Master Password is incorrect.")
        }

        val newMasterKey = BitwardenCryptoEngine.deriveMasterKey(newPassword, meta.email, meta.kdfConfig, saltOverride)
        val newAuthHash = BitwardenCryptoEngine.computeMasterPasswordHash(newMasterKey, newPassword, 1)
        val newStretched = BitwardenCryptoEngine.stretchMasterKey(newMasterKey)
        val newProtectedKey = BitwardenCryptoEngine.protectSymmetricKey(userKey, newStretched)

        try {
            val cleanHint = hint?.trim()?.takeIf { it.isNotEmpty() }
            api.changeMasterPassword(
                ChangeMasterPasswordRequest(
                    masterPasswordHash = oldAuthHash,
                    newMasterPasswordHash = newAuthHash,
                    key = newProtectedKey,
                    masterPasswordHint = cleanHint,
                ),
            )

            // Re-authenticate immediately because server rotates security_stamp and revokes refresh tokens
            val token = api.loginWithPassword(
                serverUrl = meta.serverUrl,
                email = meta.email,
                masterPasswordHash = newAuthHash,
                deviceId = preferences.getOrCreateDeviceId(),
                deviceName = "${Build.MANUFACTURER} ${Build.MODEL}".trim(),
            )
            preferences.saveAccountSession(
                serverUrl = meta.serverUrl,
                email = meta.email,
                kdfConfig = KdfConfig(
                    kdfType = token.kdf,
                    iterations = token.kdfIterations,
                    memoryMiB = token.kdfMemory,
                    parallelism = token.kdfParallelism,
                ),
                protectedSymmetricKey = token.key,
                accessToken = token.accessToken,
                refreshToken = token.refreshToken,
                kdfSaltB64 = meta.kdfSaltB64,
            )
            session.unlock(userKey)
        } finally {
            oldMasterKey.fill(0)
            oldStretched.wipe()
            newMasterKey.fill(0)
            newStretched.wipe()
            userKey.wipe()
        }
    }

    suspend fun exportVaultJson(encrypted: Boolean): String = withContext(Dispatchers.IO) {
        val key = session.getActiveKey() ?: error("Kho đang bị khóa.")
        val meta = preferences.account.value
        val encFolders = dao.getAllFoldersOnce().map { f ->
            FolderDto(id = f.id, name = f.encryptedName, revisionDate = f.revisionDate)
        }
        val encCiphers = dao.getAllCiphersOnce().mapNotNull { entity ->
            runCatching { json.decodeFromString<CipherDto>(entity.encryptedJson) }.getOrNull()
        }
        if (encrypted) {
            VaultImportExport.exportEncryptedBackupJson(
                email = meta.email,
                kdfConfig = meta.kdfConfig,
                protectedKey = meta.protectedSymmetricKey,
                encryptedFolders = encFolders,
                encryptedCiphers = encCiphers,
            )
        } else {
            val decFolders = encFolders.map { VaultCipherCodec.decryptFolder(it, key) }
            val decItems = encCiphers.map { VaultCipherCodec.decryptCipher(it, key) }
            VaultImportExport.exportBitwardenPlaintextJson(decItems, decFolders)
        }
    }

    suspend fun importVaultBytes(bytes: ByteArray, fileName: String): ImportVaultSummary =
        withContext(Dispatchers.IO) {
            val key = session.getActiveKey() ?: error("Kho đang bị khóa.")
            val parsed = VaultImportExport.parseUniversalImport(bytes, fileName)
            if (parsed.items.isEmpty()) {
                return@withContext ImportVaultSummary(
                    format = parsed.format,
                    importedFolders = 0,
                    importedCiphers = 0,
                    skippedCount = parsed.skippedCount,
                )
            }

            // Reuse existing folder with identical name (case-insensitive) or create it E2EE
            val existingFolders = dao.getAllFoldersOnce().map {
                VaultCipherCodec.decryptFolder(FolderDto(it.id, it.encryptedName, it.revisionDate), key)
            }
            val nameToId = existingFolders.associateBy({ it.name.trim().lowercase() }, { it.id }).toMutableMap()
            val sourceToServerFolder = mutableMapOf<String, String>()
            var createdFolders = 0
            for (folder in parsed.folders) {
                val norm = folder.name.trim().lowercase()
                val resolvedId = nameToId[norm] ?: run {
                    val created = api.createFolder(VaultCipherCodec.encryptFolderName(folder.name, key))
                    createdFolders++
                    nameToId[norm] = created.id
                    created.id
                }
                sourceToServerFolder[folder.sourceId] = resolvedId
            }

            val encryptedRequests = parsed.items.map { item ->
                val mappedFolderId = item.folderId?.let { sourceToServerFolder[it] }
                VaultCipherCodec.encryptCipher(item.copy(folderId = mappedFolderId), key)
            }

            var importedCount = 0
            for (chunk in encryptedRequests.chunked(40)) {
                val resp = api.importVault(ImportVaultRequest(ciphers = chunk))
                importedCount += resp.importedCiphers
            }

            syncNow(force = true)
            ImportVaultSummary(
                format = parsed.format,
                importedFolders = createdFolders,
                importedCiphers = importedCount,
                skippedCount = parsed.skippedCount,
            )
        }

    suspend fun logout(allDevices: Boolean = false) = withContext(Dispatchers.IO) {
        api.logout(preferences.getRefreshToken(), allDevices)
        onLogoutCleanup?.invoke()
        dao.clearAll()
        preferences.clearSessionForLogout()
        session.markLoggedOut()
    }

    /**
     * Used synchronously/suspending by VaultAutofillService to find best matching credentials.
     *
     * Audit H-AN-5: only matches scoring >= [DomainMatcher.AUTOFILL_THRESHOLD] (75) are
     * returned — exact host (100), www-variant (95) and base domain (75). The
     * package-name heuristic (40) and any URI with `match=Never` are excluded, as are
     * URIs whose match mode (Exact/Host/Starts with/Regex) does not fit the request.
     * Favourites still sort first within the same score band.
     */
    suspend fun findAutofillMatches(webDomain: String?, packageName: String?): List<VaultItem> =
        findAutofillMatchesWithScores(webDomain, packageName).map { it.first }

    /** Same as [findAutofillMatches] but also returns the best score per item (used for the TOTP auto-copy gate, M-AN-8). */
    suspend fun findAutofillMatchesWithScores(
        webDomain: String?,
        packageName: String?,
    ): List<Pair<VaultItem, Int>> =
        withContext(Dispatchers.Default) {
            val key = session.getActiveKey() ?: return@withContext emptyList()
            val all = dao.getAllCiphersOnce().mapNotNull { entity ->
                runCatching {
                    val dto = json.decodeFromString<CipherDto>(entity.encryptedJson)
                    VaultCipherCodec.decryptCipher(dto, key)
                }.getOrNull()
            }.filter { !it.isDeleted && !it.isInternalProfileItem && it.login != null }

            all.mapNotNull { item ->
                val best = item.login?.uris.orEmpty().maxOfOrNull { u ->
                    DomainMatcher.scoreMatch(u.uri, webDomain, packageName, u.match)
                } ?: 0
                if (best >= DomainMatcher.AUTOFILL_THRESHOLD) {
                    item to (best + if (item.favorite) 5 else 0)
                } else {
                    null
                }
            }
                .sortedByDescending { it.second }
        }

    /** Best autofill score of one item for a request (0 when it does not match at all). */
    fun bestAutofillScore(item: VaultItem, webDomain: String?, packageName: String?): Int =
        item.login?.uris.orEmpty().maxOfOrNull { u ->
            DomainMatcher.scoreMatch(u.uri, webDomain, packageName, u.match)
        } ?: 0

    /**
     * Returns all decrypted Passkeys matching the requested RP ID (and optional allowCredentials filter).
     */
    suspend fun findPasskeysForRp(
        rpId: String,
        allowCredentialIds: List<String> = emptyList(),
    ): List<Pair<VaultItem, VaultFido2Credential>> = withContext(Dispatchers.Default) {
        val key = session.getActiveKey() ?: return@withContext emptyList()
        val cleanRp = rpId.trim().lowercase().trimEnd('.')
        val allowSet = allowCredentialIds
            .takeIf { it.isNotEmpty() }
            ?.map(PasskeyCryptoEngine::normalizeCredentialId)
            ?.toSet()

        val matches = mutableListOf<Pair<VaultItem, VaultFido2Credential>>()
        for (entity in dao.getAllCiphersOnce()) {
            val item = runCatching {
                val dto = json.decodeFromString<CipherDto>(entity.encryptedJson)
                VaultCipherCodec.decryptCipher(dto, key)
            }.getOrNull() ?: continue
            if (item.isDeleted || item.isInternalProfileItem || item.type != CipherType.LOGIN) continue
            val creds = item.login?.fido2Credentials.orEmpty()
            for (cred in creds) {
                if (cred.rpId.trim().lowercase().trimEnd('.') != cleanRp) continue
                if (allowSet != null && PasskeyCryptoEngine.normalizeCredentialId(cred.credentialId) !in allowSet) continue
                matches += (item to cred)
            }
        }
        matches.sortedWith(
            compareByDescending<Pair<VaultItem, VaultFido2Credential>> { it.first.favorite }
                .thenByDescending { it.second.creationDate },
        )
    }

    /**
     * Persists the passkey signature counter after a successful assertion (audit M-AN-7).
     * The update is serialised with [passkeyCounterMutex] so two parallel signatures for
     * the same credential cannot both read the old counter and overwrite each other.
     * Best-effort: if the server save fails, the counter is left stale and the next
     * signature reuses the same value — the RP may then see a repeated counter once.
     * That is strictly better than the old behaviour (counter stuck at 0 forever) but is
     * a known limitation, not a guarantee.
     */
    suspend fun updatePasskeyCounter(
        cipherId: String,
        credentialId: String,
        nextCounter: Long,
    ): Boolean = passkeyCounterMutex.withLock {
        val (item, cred) = findPasskeyByIds(cipherId, credentialId) ?: return false
        val stored = cred.counter.toLongOrNull() ?: 0L
        if (nextCounter <= stored) return true // another concurrent update already advanced it
        val login = item.login ?: return false
        val updatedCred = cred.copy(counter = nextCounter.toString())
        val updatedItem = item.copy(
            login = login.copy(
                fido2Credentials = login.fido2Credentials.map {
                    if (it.credentialId == credentialId) updatedCred else it
                },
            ),
        )
        runCatching { saveItem(updatedItem) }.isSuccess
    }

    suspend fun findPasskeyByIds(
        cipherId: String,
        credentialId: String,
    ): Pair<VaultItem, VaultFido2Credential>? = withContext(Dispatchers.Default) {
        val key = session.getActiveKey() ?: return@withContext null
        val targetCredId = PasskeyCryptoEngine.normalizeCredentialId(credentialId)
        for (entity in dao.getAllCiphersOnce()) {
            if (entity.id != cipherId) continue
            val item = runCatching {
                val dto = json.decodeFromString<CipherDto>(entity.encryptedJson)
                VaultCipherCodec.decryptCipher(dto, key)
            }.getOrNull() ?: return@withContext null
            if (item.isDeleted || item.isInternalProfileItem) return@withContext null
            val cred = item.login?.fido2Credentials?.firstOrNull {
                PasskeyCryptoEngine.normalizeCredentialId(it.credentialId) == targetCredId
            } ?: return@withContext null
            return@withContext (item to cred)
        }
        null
    }

    suspend fun findItemById(cipherId: String): VaultItem? = withContext(Dispatchers.Default) {
        val key = session.getActiveKey() ?: return@withContext null
        val entity = dao.getAllCiphersOnce().firstOrNull { it.id == cipherId } ?: return@withContext null
        runCatching {
            val dto = json.decodeFromString<CipherDto>(entity.encryptedJson)
            VaultCipherCodec.decryptCipher(dto, key)
        }.getOrNull()?.takeIf { !it.isDeleted && !it.isInternalProfileItem }
    }

    /**
     * Attaches a newly created Passkey to an existing matching Login item (same domain/RP + username),
     * or creates a new Login item, then encrypts and syncs to Cloudflare D1.
     */
    suspend fun savePasskeyCredential(
        rpId: String,
        rpName: String,
        origin: String,
        packageName: String?,
        userName: String,
        credential: VaultFido2Credential,
    ): VaultItem = withContext(Dispatchers.IO) {
        val cleanRp = rpId.trim().lowercase().trimEnd('.')
        val normalizedUser = userName.trim().lowercase()
        val key = session.getActiveKey() ?: error("Kho đang bị khóa.")

        val allItems = dao.getAllCiphersOnce().mapNotNull { entity ->
            runCatching {
                val dto = json.decodeFromString<CipherDto>(entity.encryptedJson)
                VaultCipherCodec.decryptCipher(dto, key)
            }.getOrNull()
        }.filter { !it.isDeleted && !it.isInternalProfileItem && it.type == CipherType.LOGIN && it.login != null }

        val webDomain = if (origin.startsWith("http", ignoreCase = true)) origin else "https://$cleanRp"
        val siteMatches = allItems.filter { item ->
            val login = item.login ?: return@filter false
            login.uris.any {
                DomainMatcher.scoreMatch(it.uri, webDomain, packageName, it.match) >=
                    DomainMatcher.AUTOFILL_THRESHOLD
            } ||
                login.fido2Credentials.any { it.rpId.lowercase() == cleanRp }
        }

        fun identifiersOf(item: VaultItem): List<String> = buildList {
            item.login?.username?.trim()?.lowercase()?.takeIf { it.isNotEmpty() }?.let(::add)
            for (f in item.fields) {
                if (f.name.trim().lowercase() in setOf("email", "e-mail", "username", "user") &&
                    f.value.isNotBlank()
                ) {
                    add(f.value.trim().lowercase())
                }
            }
            item.login?.fido2Credentials?.forEach {
                it.userName?.trim()?.lowercase()?.takeIf { u -> u.isNotEmpty() }?.let(::add)
            }
        }

        val inputLocal = normalizedUser.substringBefore('@')
        val displayLower = credential.userDisplayName?.trim()?.lowercase().orEmpty()
        val existing = siteMatches.firstOrNull { item ->
            normalizedUser.isNotEmpty() && normalizedUser in identifiersOf(item)
        } ?: siteMatches.firstOrNull { item ->
            (inputLocal.isNotEmpty() || displayLower.isNotEmpty()) &&
                identifiersOf(item).any { id ->
                    val idLocal = id.substringBefore('@')
                    (inputLocal.isNotEmpty() && idLocal == inputLocal) ||
                        (displayLower.isNotEmpty() && (id == displayLower || idLocal == displayLower))
                }
        } ?: if (siteMatches.size == 1) siteMatches.first() else null

        val targetItem = if (existing != null && existing.login != null) {
            val filtered = existing.login.fido2Credentials.filterNot {
                it.rpId.lowercase() == cleanRp &&
                    !it.userHandle.isNullOrBlank() &&
                    it.userHandle == credential.userHandle
            }
            existing.copy(
                login = existing.login.copy(
                    username = existing.login.username.ifBlank { userName },
                    fido2Credentials = filtered + credential,
                ),
            )
        } else {
            val uris = buildList {
                add(VaultUri(uri = if (origin.startsWith("http", ignoreCase = true)) origin else "https://$cleanRp"))
                if (!packageName.isNullOrBlank() && origin.startsWith("android:apk-key-hash:", ignoreCase = true)) {
                    add(VaultUri(uri = "androidapp://$packageName"))
                }
            }
            VaultItem(
                type = CipherType.LOGIN,
                name = rpName.ifBlank { cleanRp },
                login = VaultLogin(
                    uris = uris,
                    username = userName,
                    password = "",
                    fido2Credentials = listOf(credential),
                ),
            )
        }

        saveItem(targetItem)
    }

    private fun CipherDto.toEntity(): EncryptedCipherEntity = EncryptedCipherEntity(
        id = id,
        folderId = folderId,
        type = type,
        encryptedJson = json.encodeToString(this),
        favorite = favorite,
        deletedDate = deletedDate,
        revisionDate = revisionDate,
        creationDate = creationDate,
    )
}
