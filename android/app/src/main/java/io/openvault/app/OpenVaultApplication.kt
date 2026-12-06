package io.openvault.app

import android.app.Application
import android.content.Context
import io.openvault.app.core.database.OpenVaultDatabase
import io.openvault.app.core.network.BitwardenApiClient
import io.openvault.app.core.network.SafeApiClient
import io.openvault.app.core.security.AppPreferences
import io.openvault.app.core.security.ClipboardNotificationHelper
import io.openvault.app.core.security.SafeSessionManager
import io.openvault.app.core.security.SensitiveClipboard
import io.openvault.app.core.security.VaultSessionManager
import io.openvault.app.data.SafeRepository
import io.openvault.app.data.VaultRepository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

class AppContainer(application: Application) {
    val appScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val preferences = AppPreferences(application)
    val database = OpenVaultDatabase.create(application)
    val safeSessionManager = SafeSessionManager().also {
        it.setLockOnExit(preferences.getSafeLockOnExit())
        it.registerProcessLifecycle()
    }
    val sessionManager = VaultSessionManager(preferences).also {
        it.registerProcessLifecycle()
        it.onVaultLocked = { safeSessionManager.lock() }
    }
    val clipboard = SensitiveClipboard(application, preferences)
    val apiClient = BitwardenApiClient(preferences)
    val safeApiClient = SafeApiClient(apiClient)
    val safeRepository = SafeRepository(
        context = application,
        api = safeApiClient,
        safeDao = database.safeDao(),
        session = safeSessionManager,
        vaultSession = sessionManager,
        preferences = preferences,
    )
    val repository = VaultRepository(
        api = apiClient,
        dao = database.vaultDao(),
        session = sessionManager,
        preferences = preferences,
    ).also {
        it.onLogoutCleanup = { safeRepository.clearOnLogout() }
    }
}

class OpenVaultApplication : Application() {
    lateinit var container: AppContainer
        private set

    override fun onCreate() {
        super.onCreate()
        container = AppContainer(this)
        ClipboardNotificationHelper.ensureChannel(this)
        // Audit M-AN-8: clear a clipboard secret whose auto-clear timer expired while the
        // app was dead (the AlarmManager alarm fires the receiver, but a reboot can drop
        // it — this sweep covers that gap on the next launch).
        container.clipboard.clearExpiredClipboardIfNeeded()
    }
}

fun Context.suppressAutoLockForPicker() {
    val container = (applicationContext as? OpenVaultApplication)?.container ?: return
    container.sessionManager.suppressNextBackgroundLock()
    container.safeSessionManager.suppressNextBackgroundLock()
}
