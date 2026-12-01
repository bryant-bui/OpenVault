package io.openvault.app.core.security

import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import io.openvault.app.core.crypto.SymmetricKey
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

enum class VaultLockState {
    LOGGED_OUT,
    LOCKED,
    UNLOCKED,
}

/**
 * Holds the decrypted 512-bit UserSymmetricKey strictly in volatile RAM.
 * Automatically locks when the app returns from background past the configured auto-lock timeout.
 *
 * Audit M-AN-2: this now mirrors SafeSessionManager — an IDLE timeout applies while the app
 * stays in the foreground too (previously only time spent in background counted, so a
 * phone left on the vault screen stayed unlocked indefinitely). `getActiveKey()` enforces
 * the timeout before returning the key. Foreground idleness is tracked at process-lifecycle
 * granularity (onStart/onResume touch) — it cannot see individual taps without an
 * activity-level hook, so a user actively scrolling still counts as activity only when a
 * lifecycle event fires; the background timeout remains the primary guard.
 */
class VaultSessionManager(
    private val preferences: AppPreferences,
) : DefaultLifecycleObserver {

    @Volatile
    private var userKey: SymmetricKey? = null

    @Volatile
    private var backgroundedAtMs: Long = 0L

    @Volatile
    private var lastActivityAtMs: Long = 0L

    @Volatile
    private var suppressNextStopUntilMs: Long = 0L

    private val _lockState = MutableStateFlow(
        if (preferences.account.value.isLoggedIn) VaultLockState.LOCKED else VaultLockState.LOGGED_OUT,
    )
    val lockState: StateFlow<VaultLockState> = _lockState.asStateFlow()

    @Volatile
    var onVaultLocked: (() -> Unit)? = null

    fun suppressNextBackgroundLock(windowMs: Long = 90_000L) {
        suppressNextStopUntilMs = System.currentTimeMillis() + windowMs
    }

    private fun consumeStopSuppression(): Boolean {
        val until = suppressNextStopUntilMs
        suppressNextStopUntilMs = 0L
        return until > System.currentTimeMillis()
    }

    fun registerProcessLifecycle() {
        ProcessLifecycleOwner.get().lifecycle.addObserver(this)
    }

    fun unlock(key: SymmetricKey) {
        userKey?.wipe()
        userKey = key.copy()
        backgroundedAtMs = 0L
        lastActivityAtMs = System.currentTimeMillis()
        _lockState.value = VaultLockState.UNLOCKED
    }

    /** Records user activity; callers with a UI-level signal (e.g. activity resume) should call this. */
    fun touchActivity() {
        if (isUnlocked()) {
            lastActivityAtMs = System.currentTimeMillis()
        }
    }

    /** Enforces the auto-lock timeout (background + foreground idle) before returning the key. */
    fun getActiveKey(): SymmetricKey? {
        enforceAutoLockIfExpired()
        return userKey
    }

    fun isUnlocked(): Boolean = userKey != null && _lockState.value == VaultLockState.UNLOCKED

    fun lock() {
        userKey?.wipe()
        userKey = null
        backgroundedAtMs = 0L
        lastActivityAtMs = 0L
        onVaultLocked?.invoke()
        _lockState.value =
            if (preferences.account.value.isLoggedIn) VaultLockState.LOCKED else VaultLockState.LOGGED_OUT
    }

    fun markLoggedOut() {
        userKey?.wipe()
        userKey = null
        backgroundedAtMs = 0L
        lastActivityAtMs = 0L
        onVaultLocked?.invoke()
        _lockState.value = VaultLockState.LOGGED_OUT
    }

    override fun onStop(owner: LifecycleOwner) {
        if (!isUnlocked()) return
        if (consumeStopSuppression()) return
        if (preferences.settings.value.autoLockMinutes == AppPreferences.AUTO_LOCK_IMMEDIATELY) {
            backgroundedAtMs = 0L
            lock()
        } else {
            backgroundedAtMs = System.currentTimeMillis()
        }
    }

    fun enforceAutoLockIfExpired(): Boolean {
        if (!isUnlocked()) return false
        val now = System.currentTimeMillis()
        val timeoutMinutes = preferences.settings.value.autoLockMinutes
        if (timeoutMinutes == AppPreferences.AUTO_LOCK_IMMEDIATELY) {
            if (backgroundedAtMs > 0L) {
                backgroundedAtMs = 0L
                lock()
                return false
            }
            return true
        }
        if (timeoutMinutes > 0) {
            val timeoutMs = timeoutMinutes * 60_000L
            val bgAt = backgroundedAtMs
            val idleAt = lastActivityAtMs
            if ((bgAt > 0L && now - bgAt >= timeoutMs) ||
                (idleAt > 0L && now - idleAt >= timeoutMs)
            ) {
                backgroundedAtMs = 0L
                lock()
                return false
            }
        }
        return true
    }

    override fun onStart(owner: LifecycleOwner) {
        enforceAutoLockIfExpired()
        backgroundedAtMs = 0L
        touchActivity()
    }

    override fun onResume(owner: LifecycleOwner) {
        suppressNextStopUntilMs = 0L
        touchActivity()
    }
}
