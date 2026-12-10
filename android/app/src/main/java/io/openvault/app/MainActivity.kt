package io.openvault.app

import android.Manifest
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import io.openvault.app.core.crypto.CipherType
import io.openvault.app.core.crypto.VaultItem
import io.openvault.app.core.security.AppThemeMode
import io.openvault.app.core.security.ClipboardNotificationHelper
import io.openvault.app.core.security.DeviceIntegrityChecker
import io.openvault.app.core.security.VaultLockState
import io.openvault.app.ui.components.AddItemsRadialMenuOverlay
import io.openvault.app.ui.components.GlassBackdropState
import io.openvault.app.ui.components.LocalGlassContentBackdrop
import io.openvault.app.ui.components.MainTab
import io.openvault.app.ui.components.OnePassNavigationRail
import io.openvault.app.ui.components.OnePassSearchModeView
import io.openvault.app.ui.components.OpenVaultAmbientBackdrop
import io.openvault.app.ui.components.OpenVaultFloatingPillNavBar
import io.openvault.app.ui.components.OpenVaultFooterBlurScrim
import io.openvault.app.ui.components.QuickMenuAction
import io.openvault.app.ui.screens.AuthScreen
import io.openvault.app.ui.screens.CustomizeHomeBottomSheet
import io.openvault.app.ui.screens.CustomizeHomeScreen
import io.openvault.app.ui.screens.GeneratorScreen
import io.openvault.app.ui.screens.HomeScreen
import io.openvault.app.ui.screens.ItemDetailScreen
import io.openvault.app.ui.screens.ItemEditorScreen
import io.openvault.app.ui.screens.ItemsScreen
import io.openvault.app.ui.screens.NewItemSheet
import io.openvault.app.ui.screens.OnboardingScreen
import io.openvault.app.ui.screens.ProfileScreen
import io.openvault.app.ui.screens.QrScannerScreen
import io.openvault.app.ui.screens.SettingsScreen
import io.openvault.app.ui.screens.TotpScreen
import io.openvault.app.ui.screens.UnlockScreen
import io.openvault.app.ui.screens.WatchtowerTabScreen
import io.openvault.app.ui.screens.safe.VaultPlusScreen
import io.openvault.app.ui.theme.LocalFoldableLayout
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.LocalStrings
import io.openvault.app.ui.theme.OpenVaultTheme
import io.openvault.app.ui.theme.ProvideFoldableLayout
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.roundToInt

class MainActivity : FragmentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val container = (application as OpenVaultApplication).container

        // Audit L-AN-4: FLAG_SECURE must be set BEFORE setContent() draws the first
        // frame — the old LaunchedEffect ran after the first frame, leaving a window
        // where vault content could land in a recent-apps thumbnail / screenshot.
        // The Compose effect below still adjusts the flag per setting/tab afterwards.
        if (!BuildConfig.DEBUG && container.preferences.settings.value.flagSecureEnabled) {
            window.setFlags(
                WindowManager.LayoutParams.FLAG_SECURE,
                WindowManager.LayoutParams.FLAG_SECURE,
            )
        }

        setContent {
            val settings by container.preferences.settings.collectAsState()
            val darkActive = when (settings.themeMode) {
                AppThemeMode.DARK -> true
                AppThemeMode.LIGHT -> false
                AppThemeMode.SYSTEM -> isSystemInDarkTheme()
            }

            LaunchedEffect(darkActive) {
                enableEdgeToEdge(
                    statusBarStyle = if (darkActive) {
                        SystemBarStyle.dark(android.graphics.Color.TRANSPARENT)
                    } else {
                        SystemBarStyle.light(
                            android.graphics.Color.TRANSPARENT,
                            android.graphics.Color.TRANSPARENT,
                        )
                    },
                    navigationBarStyle = if (darkActive) {
                        SystemBarStyle.dark(android.graphics.Color.TRANSPARENT)
                    } else {
                        SystemBarStyle.light(
                            android.graphics.Color.TRANSPARENT,
                            android.graphics.Color.TRANSPARENT,
                        )
                    },
                )
            }

            OpenVaultTheme(
                themeMode = settings.themeMode,
                language = settings.language,
                showWebsiteIcons = settings.showWebsiteIcons,
                allowThirdPartyFavicons = settings.allowThirdPartyFavicons,
                accountAvatarBase64 = settings.accountAvatarBase64,
                accountDisplayName = settings.accountProfile.displayName.takeIf { it.isNotBlank() },
                customFingerprintDialog = settings.customFingerprintDialog,
            ) {
                ProvideFoldableLayout(activity = this@MainActivity) {
                    OpenVaultRootApp(
                        container = container,
                        activity = this@MainActivity,
                    )
                }
            }
        }
    }
}

private sealed interface OverlayRoute {
    data object None : OverlayRoute
    data object NewItemPicker : OverlayRoute
    data object Profile : OverlayRoute
    data object Accounts : OverlayRoute
    data object CustomizeHome : OverlayRoute
    data object Settings : OverlayRoute
    data object Generator : OverlayRoute
    data object TotpHub : OverlayRoute
    data object Watchtower : OverlayRoute
    data object WelcomeTour : OverlayRoute
    data class Detail(val itemId: String) : OverlayRoute
    data class Editor(
        val initialItem: VaultItem?,
        val initialType: CipherType = CipherType.LOGIN,
        val initialSecureNoteType: Int = 0,
    ) : OverlayRoute
    data class QrScanner(val returnToEditor: Boolean) : OverlayRoute
}

@Composable
private fun OpenVaultRootApp(
    container: AppContainer,
    activity: FragmentActivity,
) {
    val scope = rememberCoroutineScope()
    val lifecycleOwner = LocalLifecycleOwner.current
    val fold = LocalFoldableLayout.current
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current

    val settings by container.preferences.settings.collectAsState()
    val usageCounts by container.preferences.itemUsageCounts.collectAsState()
    val lockState by container.sessionManager.lockState.collectAsState()
    val account by container.preferences.account.collectAsState()
    val items by container.repository.items.collectAsState()
    val folders by container.repository.folders.collectAsState()
    val watchtower by container.repository.watchtower.collectAsState()
    val isSyncing by container.repository.isSyncing.collectAsState()

    var showSplash by rememberSaveable { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        delay(780L)
        showSplash = false
    }

    var selectedTabName by rememberSaveable { mutableStateOf(MainTab.HOME.name) }
    val selectedTab = remember(selectedTabName) {
        runCatching { MainTab.valueOf(selectedTabName) }.getOrDefault(MainTab.HOME)
    }
    var selectedItemId by rememberSaveable { mutableStateOf<String?>(null) }

    val homePagerState = rememberPagerState(initialPage = 1, pageCount = { 3 })
    var homeSearchQuery by rememberSaveable { mutableStateOf("") }
    LaunchedEffect(selectedTab) {
        if (selectedTab != MainTab.HOME && homePagerState.currentPage != 1) {
            homePagerState.scrollToPage(1)
        }
    }

    var overlay by remember { mutableStateOf<OverlayRoute>(OverlayRoute.None) }
    var quickMenuOpen by remember { mutableStateOf(false) }
    var hoveredQuickAction by remember { mutableStateOf<QuickMenuAction?>(null) }
    var activatedQuickAction by remember { mutableStateOf<QuickMenuAction?>(null) }
    var addButtonCenterInRoot by remember { mutableStateOf(Offset.Zero) }
    LaunchedEffect(selectedTab, overlay, lockState) {
        if (quickMenuOpen) {
            quickMenuOpen = false
            hoveredQuickAction = null
            activatedQuickAction = null
        }
    }
    var pendingScannedTotp by remember { mutableStateOf<String?>(null) }
    var editingReturnItem by remember { mutableStateOf<VaultItem?>(null) }
    var isSavingItem by remember { mutableStateOf(false) }
    var toastMessage by remember { mutableStateOf<String?>(null) }
    var homeFabExpanded by remember { mutableStateOf(true) }
    var itemsFabExpanded by remember { mutableStateOf(true) }
    var askedNotificationPermThisSession by remember { mutableStateOf(false) }
    val notificationPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) {
            container.clipboard.refreshActiveNotification()
        }
    }

    // Audit L-AN-1: warn (never block) when the device looks rooted / emulated / debugged.
    // Checked once per process launch; the user dismisses it and keeps using the app.
    val integrityIssues = remember { DeviceIntegrityChecker.detectIssues(activity) }
    var showIntegrityWarning by remember { mutableStateOf(integrityIssues.isNotEmpty()) }

    // First-launch 5-slide onboarding state when logged out
    var showingOnboarding by remember { mutableStateOf(!container.preferences.hasSeenOnboarding()) }
    var authInitialRegister by remember { mutableStateOf(false) }

    // Vault-Door overlay remains mounted across LOCKED -> UNLOCKED so the 90° rotating
    // keyhole & sliding top/bottom doors physically part to reveal the live vault underneath!
    var showVaultDoorOverlay by remember { mutableStateOf(lockState == VaultLockState.LOCKED) }
    if (lockState == VaultLockState.LOCKED && !showVaultDoorOverlay) {
        showVaultDoorOverlay = true
    } else if (lockState == VaultLockState.LOGGED_OUT && showVaultDoorOverlay) {
        showVaultDoorOverlay = false
    }

    LaunchedEffect(settings.flagSecureEnabled, settings.safeFlagSecureEnabled, selectedTab, lockState) {
        val enforceSecure = if (lockState == VaultLockState.UNLOCKED && selectedTab == MainTab.VAULT_PLUS) {
            settings.safeFlagSecureEnabled
        } else {
            settings.flagSecureEnabled
        }
        if (!BuildConfig.DEBUG && enforceSecure) {
            activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    LaunchedEffect(toastMessage) {
        if (toastMessage != null) {
            delay(2500L)
            toastMessage = null
        }
    }

    // Smart real-time foreground auto-sync (#16):
    // Checks lightweight GET /api/accounts/revision-date (1 D1 PK read) every 25s while unlocked
    // and only pulls full /api/sync if another device changed the vault!
    LaunchedEffect(lockState) {
        if (lockState == VaultLockState.UNLOCKED) {
            runCatching { container.repository.syncNow(force = false) }
            while (isActive) {
                delay(25_000L)
                runCatching { container.repository.syncNow(force = false) }
            }
        } else {
            overlay = OverlayRoute.None
        }
    }

    // Also run lightweight revision check immediately whenever the user returns to OpenVault
    DisposableEffect(lifecycleOwner, lockState) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME && lockState == VaultLockState.UNLOCKED) {
                scope.launch {
                    runCatching { container.repository.syncNow(force = false) }
                }
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    fun showToast(msg: String) {
        toastMessage = msg
    }

    fun copyToClipboard(label: String, value: String, sensitive: Boolean) {
        container.clipboard.copy(label, value, isSensitive = sensitive)
        val notificationsEnabled = container.preferences.settings.value.clipboardNotificationsEnabled
        val hasNotifPerm = ClipboardNotificationHelper.hasNotificationPermission(activity)
        var requestedPermNow = false
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            notificationsEnabled &&
            !askedNotificationPermThisSession &&
            !hasNotifPerm
        ) {
            askedNotificationPermThisSession = true
            requestedPermNow = true
            container.sessionManager.suppressNextBackgroundLock()
            container.safeSessionManager.suppressNextBackgroundLock()
            notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
        if (!(notificationsEnabled && hasNotifPerm) && !requestedPermNow) {
            val clearSec = container.preferences.settings.value.clipboardClearSeconds
            val msg = if (s.isVi) {
                val suffix = if (sensitive && clearSec > 0) " (tự xóa sau ${clearSec}s)" else ""
                "Đã sao chép $label$suffix"
            } else {
                val suffix = if (sensitive && clearSec > 0) " (clears in ${clearSec}s)" else ""
                "Copied $label$suffix"
            }
            showToast(msg)
        }
    }

    fun triggerSync() {
        scope.launch {
            runCatching { container.repository.syncNow(force = true) }
                .onSuccess { showToast(if (s.isVi) "Đã đồng bộ kho thành công!" else "Vault synced!") }
                .onFailure { showToast("${it.message}") }
        }
    }

    fun openItem(item: VaultItem) {
        container.preferences.recordItemUse(item.id)
        selectedItemId = item.id
        overlay = OverlayRoute.Detail(item.id)
    }

    fun openQrScanner(returnToEditor: Boolean) {
        if (!returnToEditor) editingReturnItem = null
        overlay = OverlayRoute.QrScanner(returnToEditor = returnToEditor)
    }

    fun handleQuickAction(action: QuickMenuAction) {
        if (activatedQuickAction != null) return
        hoveredQuickAction = null
        activatedQuickAction = action
        scope.launch {
            delay(180)
            quickMenuOpen = false
            activatedQuickAction = null
            when (action) {
                QuickMenuAction.LOCK -> container.sessionManager.lock()
                QuickMenuAction.GENERATOR -> overlay = OverlayRoute.Generator
                QuickMenuAction.QR_SCANNER -> openQrScanner(returnToEditor = false)
                QuickMenuAction.SETTINGS -> overlay = OverlayRoute.Settings
            }
        }
    }

    // Close the Hold-0.5s radial menu first if Back is pressed while open
    BackHandler(enabled = lockState == VaultLockState.UNLOCKED && quickMenuOpen) {
        if (activatedQuickAction == null) {
            quickMenuOpen = false
            hoveredQuickAction = null
        }
    }

    // Edge-back when inside Search (page 0) or Accounts (page 2) of Home pager -> slide back to Home (page 1)
    BackHandler(
        enabled = lockState == VaultLockState.UNLOCKED &&
            overlay == OverlayRoute.None &&
            selectedTab == MainTab.HOME &&
            homePagerState.currentPage != 1,
    ) {
        scope.launch { homePagerState.animateScrollToPage(1) }
    }

    // Tab-level edge-back: Vault+ or Items root navigates cleanly back to Home instead of exiting app
    BackHandler(enabled = lockState == VaultLockState.UNLOCKED && overlay == OverlayRoute.None && selectedTab != MainTab.HOME) {
        selectedTabName = MainTab.HOME.name
    }

    // Overlay back handling: always returns from Detail/Editor/Settings cleanly
    BackHandler(enabled = overlay != OverlayRoute.None && overlay != OverlayRoute.NewItemPicker) {
        overlay = when (val current = overlay) {
            is OverlayRoute.QrScanner -> if (current.returnToEditor) OverlayRoute.Editor(editingReturnItem) else OverlayRoute.None
            is OverlayRoute.Editor -> current.initialItem?.let { OverlayRoute.Detail(it.id) } ?: OverlayRoute.None
            else -> OverlayRoute.None
        }
    }

    @Composable
    fun ActiveTabContent(modifier: Modifier = Modifier) {
        val activeItems = remember(items) { items.filter { !it.isDeleted } }
        val homeSearchResults = remember(activeItems, homeSearchQuery) {
            val q = homeSearchQuery.trim().lowercase()
            if (q.isEmpty()) emptyList()
            else activeItems.filter { item ->
                item.name.lowercase().contains(q) ||
                    item.login?.username?.lowercase()?.contains(q) == true ||
                    item.login?.uris?.any { it.uri.lowercase().contains(q) } == true ||
                    item.card?.cardholderName?.lowercase()?.contains(q) == true ||
                    item.identity?.fullName?.lowercase()?.contains(q) == true ||
                    item.notes.lowercase().contains(q)
            }
        }

        AnimatedContent(
            targetState = selectedTab,
            modifier = modifier,
            transitionSpec = {
                val forward = targetState.ordinal >= initialState.ordinal
                val enterSlide = slideInHorizontally(
                    animationSpec = spring(
                        dampingRatio = 0.85f,
                        stiffness = Spring.StiffnessMediumLow,
                    ),
                ) { width -> if (forward) width / 4 else -width / 4 }
                val exitSlide = slideOutHorizontally(
                    animationSpec = tween(220),
                ) { width -> if (forward) -width / 5 else width / 5 }
                (enterSlide + fadeIn(tween(240))) togetherWith (exitSlide + fadeOut(tween(180)))
            },
            label = "main_tab_transition",
        ) { tab ->
            when (tab) {
                MainTab.HOME -> HorizontalPager(
                    state = homePagerState,
                    beyondViewportPageCount = 1,
                    userScrollEnabled = overlay == OverlayRoute.None && !quickMenuOpen,
                    modifier = Modifier.fillMaxSize(),
                ) { page ->
                    when (page) {
                        0 -> OnePassSearchModeView(
                            email = account.email,
                            query = homeSearchQuery,
                            onQueryChange = { homeSearchQuery = it },
                            placeholder = s.searchInVault,
                            results = homeSearchResults,
                            selectedItemId = selectedItemId,
                            autoFocus = lockState == VaultLockState.UNLOCKED &&
                                overlay == OverlayRoute.None &&
                                selectedTab == MainTab.HOME &&
                                homePagerState.settledPage == 0,
                            onSelectItem = { item ->
                                homeSearchQuery = ""
                                openItem(item)
                            },
                            onCloseSearch = {
                                homeSearchQuery = ""
                                scope.launch { homePagerState.animateScrollToPage(1) }
                            },
                            onOpenSettings = { overlay = OverlayRoute.Settings },
                            onOpenGenerator = { overlay = OverlayRoute.Generator },
                            onOpenQrScanner = { openQrScanner(returnToEditor = false) },
                            onSync = ::triggerSync,
                            onLock = { container.sessionManager.lock() },
                            isSyncing = isSyncing,
                        )

                        1 -> HomeScreen(
                            email = account.email,
                            items = items,
                            homeSections = settings.homeSections,
                            watchtowerReport = watchtower,
                            usageCounts = usageCounts,
                            selectedItemId = if (overlay is OverlayRoute.Detail) (overlay as OverlayRoute.Detail).itemId else null,
                            onFabExpandedChange = { homeFabExpanded = it },
                            onOpenSearch = { scope.launch { homePagerState.animateScrollToPage(0) } },
                            onOpenAccounts = {
                                if (fold.isTwoPane) overlay = OverlayRoute.Accounts
                                else scope.launch { homePagerState.animateScrollToPage(2) }
                            },
                            onOpenProfile = { overlay = OverlayRoute.Profile },
                            onOpenCustomizeHome = { overlay = OverlayRoute.CustomizeHome },
                            onOpenWatchtower = { overlay = OverlayRoute.Watchtower },
                            onOpenTotpHub = { overlay = OverlayRoute.TotpHub },
                            onOpenNewItem = { overlay = OverlayRoute.NewItemPicker },
                            onSelectItem = ::openItem,
                            onCopyTotp = { title, code -> copyToClipboard("2FA $title", code, true) },
                        )

                        else -> SettingsScreen(
                            repository = container.repository,
                            activity = activity,
                            showCloseButton = false,
                            accountsOnly = true,
                            onOpenWelcomeTour = { overlay = OverlayRoute.WelcomeTour },
                            onBack = { scope.launch { homePagerState.animateScrollToPage(1) } },
                            onShowMessage = ::showToast,
                            onLock = { container.sessionManager.lock() },
                        )
                    }
                }

                MainTab.VAULT_PLUS -> VaultPlusScreen(
                    safeRepository = container.safeRepository,
                    activity = activity,
                    onCopySensitive = { label, value -> copyToClipboard(label, value, true) },
                    onShowMessage = ::showToast,
                )

                MainTab.ITEMS -> ItemsScreen(
                    email = account.email,
                    items = items,
                    folders = folders,
                    isSyncing = isSyncing,
                    isForeground = (overlay == OverlayRoute.None),
                    selectedItemId = if (overlay is OverlayRoute.Detail) (overlay as OverlayRoute.Detail).itemId else null,
                    onFabExpandedChange = { itemsFabExpanded = it },
                    onOpenAccounts = { overlay = OverlayRoute.Accounts },
                    onOpenSettings = { overlay = OverlayRoute.Settings },
                    onOpenGenerator = { overlay = OverlayRoute.Generator },
                    onOpenQrScanner = { openQrScanner(returnToEditor = false) },
                    onOpenTotpHub = { overlay = OverlayRoute.TotpHub },
                    onSync = ::triggerSync,
                    onLock = { container.sessionManager.lock() },
                    onSelectItem = ::openItem,
                    onCreateFolder = { name ->
                        scope.launch {
                            runCatching { container.repository.createFolder(name) }
                                .onSuccess { showToast(if (s.isVi) "Đã Tạo Thư Mục \"$name\"" else "Created Folder \"$name\"") }
                                .onFailure { showToast("${it.message}") }
                        }
                    },
                )
            }
        }
    }

    @Composable
    fun RenderItemDetail(item: VaultItem, showBackButton: Boolean) {
        val folder = folders.firstOrNull { it.id == item.folderId }
        ItemDetailScreen(
            item = item,
            email = account.email,
            folder = folder,
            showBackButton = showBackButton,
            onBack = { overlay = OverlayRoute.None },
            onEdit = {
                editingReturnItem = item
                overlay = OverlayRoute.Editor(item, item.type, item.secureNoteType)
            },
            onToggleFavorite = {
                scope.launch {
                    runCatching { container.repository.toggleFavorite(item) }
                        .onFailure { showToast("${it.message}") }
                }
            },
            onSoftDelete = {
                scope.launch {
                    runCatching { container.repository.softDeleteItem(item.id) }
                        .onSuccess {
                            if (selectedItemId == item.id) selectedItemId = null
                            overlay = OverlayRoute.None
                            showToast(if (s.isVi) "Đã Chuyển \"${item.name}\" Vào Thùng Rác." else "Moved \"${item.name}\" To Trash.")
                        }
                        .onFailure { showToast("${it.message}") }
                }
            },
            onRestore = {
                scope.launch {
                    runCatching { container.repository.restoreItem(item.id) }
                        .onSuccess { showToast(if (s.isVi) "Đã Khôi Phục \"${item.name}\"." else "Restored \"${item.name}\".") }
                        .onFailure { showToast("${it.message}") }
                }
            },
            onHardDelete = {
                scope.launch {
                    runCatching { container.repository.hardDeleteItem(item.id) }
                        .onSuccess {
                            if (selectedItemId == item.id) selectedItemId = null
                            overlay = OverlayRoute.None
                            showToast(if (s.isVi) "Đã Xóa Vĩnh Viễn \"${item.name}\"." else "Permanently Deleted \"${item.name}\".")
                        }
                        .onFailure { showToast("${it.message}") }
                }
            },
            onCopy = ::copyToClipboard,
        )
    }

    @Composable
    fun RenderItemEditor(editor: OverlayRoute.Editor) {
        ItemEditorScreen(
            initialItem = editor.initialItem,
            initialType = editor.initialType,
            initialSecureNoteType = editor.initialSecureNoteType,
            email = account.email,
            prefillUsername = settings.prefillUsername,
            folders = folders,
            scannedTotpUri = pendingScannedTotp,
            onConsumeScannedTotp = { pendingScannedTotp = null },
            onRequestQrScan = {
                editingReturnItem = editor.initialItem
                overlay = OverlayRoute.QrScanner(returnToEditor = true)
            },
            onCancel = {
                overlay = editor.initialItem?.let { OverlayRoute.Detail(it.id) } ?: OverlayRoute.None
            },
            isSaving = isSavingItem,
            onSave = { built ->
                isSavingItem = true
                scope.launch {
                    runCatching { container.repository.saveItem(built) }
                        .onSuccess { saved ->
                            isSavingItem = false
                            selectedItemId = saved.id
                            overlay = OverlayRoute.Detail(saved.id)
                            showToast(if (s.isVi) "Đã Mã Hóa & Lưu \"${saved.name}\"!" else "Encrypted & Saved \"${saved.name}\"!")
                        }
                        .onFailure { ex ->
                            isSavingItem = false
                            showToast("${ex.message}")
                        }
                }
            },
        )
    }

    @Composable
    fun RenderOverlayContent(currentOverlay: OverlayRoute) {
        when (currentOverlay) {
            OverlayRoute.None, OverlayRoute.NewItemPicker -> Unit

            OverlayRoute.Profile -> ProfileScreen(
                email = account.email,
                items = items,
                defaultIdentityId = settings.defaultIdentityId,
                defaultCardId = settings.defaultCardId,
                onSelectDefaultIdentity = { container.preferences.setDefaultIdentityId(it) },
                onSelectDefaultCard = { container.preferences.setDefaultCardId(it) },
                onUpdateAccountAvatar = { b64 ->
                    scope.launch { container.repository.saveAccountAvatar(b64) }
                },
                onCreateItemOfType = { cipherType ->
                    editingReturnItem = null
                    overlay = OverlayRoute.Editor(initialItem = null, initialType = cipherType)
                },
                onBack = { overlay = OverlayRoute.None },
                onShowMessage = ::showToast,
            )

            OverlayRoute.Accounts -> SettingsScreen(
                repository = container.repository,
                activity = activity,
                showCloseButton = false,
                accountsOnly = true,
                onOpenWelcomeTour = { overlay = OverlayRoute.WelcomeTour },
                onBack = { overlay = OverlayRoute.None },
                onShowMessage = ::showToast,
                onLock = {
                    overlay = OverlayRoute.None
                    container.sessionManager.lock()
                },
            )

            OverlayRoute.CustomizeHome -> CustomizeHomeScreen(
                sections = settings.homeSections,
                onUpdateSections = { container.preferences.setHomeSections(it) },
                onBack = { overlay = OverlayRoute.None },
            )

            OverlayRoute.Settings -> SettingsScreen(
                repository = container.repository,
                activity = activity,
                showCloseButton = true,
                onOpenWelcomeTour = { overlay = OverlayRoute.WelcomeTour },
                onBack = { overlay = OverlayRoute.None },
                onShowMessage = ::showToast,
                onLock = {
                    overlay = OverlayRoute.None
                    container.sessionManager.lock()
                },
            )

            OverlayRoute.Generator -> GeneratorScreen(
                onBack = { overlay = OverlayRoute.None },
                onCopy = { pwd -> copyToClipboard(s.password, pwd, true) },
            )

            OverlayRoute.TotpHub -> TotpScreen(
                items = items,
                onBack = { overlay = OverlayRoute.None },
                onScanQrToAdd = { openQrScanner(returnToEditor = false) },
                onOpenItem = ::openItem,
                onCopyCode = { title, code -> copyToClipboard("2FA $title", code, true) },
            )

            OverlayRoute.Watchtower -> WatchtowerTabScreen(
                email = account.email,
                report = watchtower,
                checkWeak = settings.checkWeakPasswords,
                checkReused = settings.checkReusedPasswords,
                checkTwoFactor = settings.checkTwoFactor,
                isSyncing = isSyncing,
                showBackButton = true,
                onBack = { overlay = OverlayRoute.None },
                selectedItemId = null,
                onOpenAccounts = { overlay = OverlayRoute.Accounts },
                onOpenSettings = { overlay = OverlayRoute.Settings },
                onOpenGenerator = { overlay = OverlayRoute.Generator },
                onOpenQrScanner = { openQrScanner(returnToEditor = false) },
                onSync = ::triggerSync,
                onLock = { container.sessionManager.lock() },
                onOpenItem = ::openItem,
            )

            OverlayRoute.WelcomeTour -> OnboardingScreen(
                previewOnly = true,
                onClosePreview = { overlay = OverlayRoute.None },
            )

            is OverlayRoute.Detail -> {
                val liveItem = items.firstOrNull { it.id == currentOverlay.itemId }
                if (liveItem == null) {
                    LaunchedEffect(Unit) { overlay = OverlayRoute.None }
                } else {
                    RenderItemDetail(item = liveItem, showBackButton = true)
                }
            }

            is OverlayRoute.Editor -> RenderItemEditor(currentOverlay)

            is OverlayRoute.QrScanner -> Unit
        }
    }

    Box(modifier = Modifier.fillMaxSize()) {
        // ── 1. LOGGED OUT FLOW (5-Slide Onboarding -> Auth Screen) ──────────
        if (lockState == VaultLockState.LOGGED_OUT) {
            if (showingOnboarding) {
                OnboardingScreen(
                    previewOnly = false,
                    onCreateAccount = {
                        container.preferences.setOnboardingSeen(true)
                        authInitialRegister = true
                        showingOnboarding = false
                    },
                    onSignIn = {
                        container.preferences.setOnboardingSeen(true)
                        authInitialRegister = false
                        showingOnboarding = false
                    },
                )
            } else {
                AuthScreen(
                    repository = container.repository,
                    initialRegister = authInitialRegister,
                    onBackToOnboarding = { showingOnboarding = true },
                    onAuthenticated = {
                        container.preferences.setOnboardingSeen(true)
                        showToast(if (s.isVi) "Đăng nhập thành công & đã đồng bộ kho!" else "Signed in & vault synced!")
                    },
                )
            }
        }

        // ── 2. UNLOCKED VAULT LAYER (renders underneath vault door during split reveal!) ──
        if (lockState == VaultLockState.UNLOCKED) {
            val currentOverlay = overlay
            if (currentOverlay is OverlayRoute.QrScanner) {
                QrScannerScreen(
                    onResult = { scanned ->
                        pendingScannedTotp = scanned
                        overlay = if (currentOverlay.returnToEditor) {
                            OverlayRoute.Editor(editingReturnItem)
                        } else {
                            editingReturnItem = null
                            OverlayRoute.Editor(null, CipherType.LOGIN)
                        }
                        showToast(if (s.isVi) "Đã quét mã QR 2FA thành công!" else "2FA QR code scanned!")
                    },
                    onCancel = {
                        overlay = if (currentOverlay.returnToEditor) {
                            OverlayRoute.Editor(editingReturnItem)
                        } else {
                            OverlayRoute.None
                        }
                    },
                )
            } else if (fold.isTwoPane) {
                // ── UNFOLDED GALAXY Z FOLD 3 / TABLET (#18) ─────────────────
                // Spacious full-canvas Home / Items / Watchtower + sleek 72dp Navigation Rail,
                // with Detail / Editor / Settings / Profile opening as a floating elevated modal sheet!
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(c.background),
                ) {
                    Row(modifier = Modifier.fillMaxSize()) {
                        OnePassNavigationRail(
                            selectedTab = selectedTab,
                            onSelect = { tab ->
                                selectedTabName = tab.name
                                if (overlay != OverlayRoute.None) overlay = OverlayRoute.None
                            },
                            onNewItem = { overlay = OverlayRoute.NewItemPicker },
                            onQuickMenuOpen = { quickMenuOpen = true },
                            onAddButtonCenterPositioned = { addButtonCenterInRoot = it },
                        )

                        ActiveTabContent(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight(),
                        )
                    }

                    AddItemsRadialMenuOverlay(
                        visible = quickMenuOpen,
                        anchorCenterInRoot = addButtonCenterInRoot,
                        hoveredAction = hoveredQuickAction,
                        activatedAction = activatedQuickAction,
                        onSelectAction = ::handleQuickAction,
                        onDismiss = {
                            quickMenuOpen = false
                            hoveredQuickAction = null
                            activatedQuickAction = null
                        },
                    )

                    // Floating Elevated Overlay Sheet above the spacious canvas
                    var cachedFloatingOverlay by remember { mutableStateOf<OverlayRoute>(OverlayRoute.None) }
                    if (currentOverlay != OverlayRoute.None &&
                        currentOverlay !is OverlayRoute.QrScanner &&
                        currentOverlay != OverlayRoute.NewItemPicker
                    ) {
                        cachedFloatingOverlay = currentOverlay
                    }
                    val allowScrimDismiss = currentOverlay !is OverlayRoute.Editor
                    AnimatedVisibility(
                        visible = currentOverlay != OverlayRoute.None && currentOverlay != OverlayRoute.NewItemPicker,
                        enter = fadeIn() + scaleIn(initialScale = 0.95f),
                        exit = fadeOut() + scaleOut(targetScale = 0.95f),
                    ) {
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .background(Color.Black.copy(alpha = 0.62f))
                                .clickable(
                                    interactionSource = remember { MutableInteractionSource() },
                                    indication = null,
                                ) {
                                    if (allowScrimDismiss) overlay = OverlayRoute.None
                                }
                                .statusBarsPadding()
                                .navigationBarsPadding()
                                .padding(horizontal = 24.dp, vertical = 18.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            val sheetShape = RoundedCornerShape(24.dp)
                            Surface(
                                modifier = Modifier
                                    .widthIn(max = 560.dp)
                                    .fillMaxWidth(0.90f)
                                    .fillMaxHeight(0.92f)
                                    .clip(sheetShape)
                                    .clickable(
                                        interactionSource = remember { MutableInteractionSource() },
                                        indication = null,
                                    ) { /* consume clicks inside floating card */ }
                                    .consumeWindowInsets(WindowInsets.systemBars),
                                shape = sheetShape,
                                color = c.sheetBackground,
                                border = BorderStroke(1.dp, c.cardBorder),
                                shadowElevation = 28.dp,
                                tonalElevation = 0.dp,
                            ) {
                                RenderOverlayContent(
                                    if (currentOverlay != OverlayRoute.None) currentOverlay else cachedFloatingOverlay,
                                )
                            }
                        }
                    }
                }
            } else {
                // ── FOLDED Z FOLD 3 COVER SCREEN (320dp) / STANDARD PHONE ──
                // Keep ActiveTabContent mounted beneath overlays so ItemsScreen scope & scroll state survive Detail/Editor/Settings!
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(c.background),
                ) {
                    val navHideProgress = if (selectedTab == MainTab.HOME) {
                        abs((homePagerState.currentPage - 1) + homePagerState.currentPageOffsetFraction).coerceIn(0f, 1f)
                    } else {
                        0f
                    }
                    val supportsLiveBlur = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
                    val recordContentBackdrop = supportsLiveBlur &&
                        (currentOverlay == OverlayRoute.None || currentOverlay == OverlayRoute.CustomizeHome) &&
                        (navHideProgress < 0.995f || currentOverlay == OverlayRoute.CustomizeHome || quickMenuOpen)
                    val contentLayer = rememberGraphicsLayer()
                    val contentOriginInRoot = remember { mutableStateOf(Offset.Zero) }
                    val contentBackdropState = remember(contentLayer) {
                        GlassBackdropState(contentLayer, contentOriginInRoot)
                    }

                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .onGloballyPositioned { contentOriginInRoot.value = it.positionInRoot() }
                            .then(
                                if (recordContentBackdrop) {
                                    Modifier.drawWithContent {
                                        contentLayer.record {
                                            this@drawWithContent.drawContent()
                                        }
                                        drawLayer(contentLayer)
                                    }
                                } else {
                                    Modifier
                                },
                            ),
                    ) {
                        ActiveTabContent(modifier = Modifier.fillMaxSize())
                    }

                    CompositionLocalProvider(
                        LocalGlassContentBackdrop provides if (recordContentBackdrop) contentBackdropState else null,
                    ) {
                        OpenVaultFooterBlurScrim(
                            modifier = Modifier
                                .align(Alignment.BottomCenter)
                                .graphicsLayer {
                                    alpha = (1f - navHideProgress * 1.25f).coerceIn(0f, 1f)
                                },
                        )

                        val navShiftPx = with(LocalDensity.current) { 120.dp.toPx() }
                        OpenVaultFloatingPillNavBar(
                            selectedTab = selectedTab,
                            showAddButton = selectedTab != MainTab.VAULT_PLUS,
                            addButtonOnLeft = settings.addButtonOnLeft,
                            onSelect = { tab -> selectedTabName = tab.name },
                            onNewItem = { overlay = OverlayRoute.NewItemPicker },
                            quickMenuOpen = quickMenuOpen,
                            onQuickMenuOpenChange = { open ->
                                quickMenuOpen = open
                                if (!open) hoveredQuickAction = null
                            },
                            hoveredQuickAction = hoveredQuickAction,
                            onHoveredQuickActionChange = { hoveredQuickAction = it },
                            onTriggerQuickAction = ::handleQuickAction,
                            onAddButtonCenterPositioned = { addButtonCenterInRoot = it },
                            modifier = Modifier
                                .align(Alignment.BottomCenter)
                                .offset { IntOffset(0, (navHideProgress * navShiftPx).roundToInt()) }
                                .graphicsLayer {
                                    alpha = (1f - navHideProgress * 1.25f).coerceIn(0f, 1f)
                                },
                        )

                        AddItemsRadialMenuOverlay(
                            visible = quickMenuOpen,
                            anchorCenterInRoot = addButtonCenterInRoot,
                            hoveredAction = hoveredQuickAction,
                            activatedAction = activatedQuickAction,
                            onSelectAction = ::handleQuickAction,
                            onDismiss = {
                                quickMenuOpen = false
                                hoveredQuickAction = null
                                activatedQuickAction = null
                            },
                        )

                        AnimatedVisibility(
                            visible = currentOverlay == OverlayRoute.CustomizeHome,
                            enter = fadeIn(tween(180)) + slideInVertically(tween(240)) { it / 3 },
                            exit = fadeOut(tween(150)) + slideOutVertically(tween(200)) { it / 3 },
                        ) {
                            CustomizeHomeBottomSheet(
                                sections = settings.homeSections,
                                onUpdateSections = { container.preferences.setHomeSections(it) },
                                onBack = { overlay = OverlayRoute.None },
                            )
                        }
                    }

                    if (currentOverlay != OverlayRoute.None &&
                        currentOverlay != OverlayRoute.NewItemPicker &&
                        currentOverlay != OverlayRoute.CustomizeHome
                    ) {
                        Surface(
                            modifier = Modifier
                                .fillMaxSize()
                                .clickable(
                                    interactionSource = remember { MutableInteractionSource() },
                                    indication = null,
                                ) { /* block fallthrough touches under overlay */ },
                            color = c.sheetBackground,
                        ) {
                            RenderOverlayContent(currentOverlay)
                        }
                    }
                }
            }

            if (currentOverlay == OverlayRoute.NewItemPicker) {
                NewItemSheet(
                    onCreateType = { type, noteType ->
                        editingReturnItem = null
                        overlay = OverlayRoute.Editor(initialItem = null, initialType = type, initialSecureNoteType = noteType)
                    },
                    onOpenGenerator = { overlay = OverlayRoute.Generator },
                    onOpenQrScanner = { openQrScanner(returnToEditor = false) },
                    onDismiss = { overlay = OverlayRoute.None },
                )
            }
        }

        // ── 3. VAULT-DOOR UNLOCK OVERLAY (#13) ──────────────────────────────
        if (showVaultDoorOverlay && lockState != VaultLockState.LOGGED_OUT) {
            UnlockScreen(
                repository = container.repository,
                activity = activity,
                autoTriggerBiometric = false,
                allowLogout = true,
                animateDoorReveal = true,
                isUnlockedReveal = lockState == VaultLockState.UNLOCKED,
                onDoorAnimationFinished = { showVaultDoorOverlay = false },
                onUnlocked = { },
            )
        }

        // ── 4. FLOATING PILL TOAST BANNER ────────────────────────────────────
        AnimatedVisibility(
            visible = toastMessage != null,
            enter = fadeIn() + slideInVertically { -it },
            exit = fadeOut() + slideOutVertically { -it },
            modifier = Modifier
                .align(Alignment.TopCenter)
                .statusBarsPadding()
                .padding(horizontal = 20.dp, vertical = 10.dp),
        ) {
            val msg = toastMessage.orEmpty()
            val lower = msg.lowercase()
            val isError = lower.contains("lỗi") ||
                lower.contains("thất bại") ||
                lower.contains("không thể") ||
                lower.contains("không đúng") ||
                lower.contains("vượt quá") ||
                lower.contains("error") ||
                lower.contains("failed") ||
                lower.contains("could not") ||
                lower.contains("exceeds")
            val isSuccess = !isError && (
                lower.contains("đã") ||
                    lower.contains("saved") ||
                    lower.contains("synced") ||
                    lower.contains("updated") ||
                    lower.contains("restored") ||
                    lower.contains("created") ||
                    lower.contains("enabled") ||
                    lower.contains("copied") ||
                    lower.contains("!")
                )
            val statusColor = when {
                isError -> c.danger
                isSuccess -> c.success
                else -> c.accent
            }
            val statusSoftBg = when {
                isError -> c.dangerSoft
                isSuccess -> c.successSoft
                else -> c.accentSoft
            }
            val statusIcon = when {
                isError -> Icons.Rounded.ErrorOutline
                isSuccess -> Icons.Rounded.CheckCircle
                else -> Icons.Rounded.Info
            }

            Surface(
                shape = RoundedCornerShape(26.dp),
                color = if (c.isDark) Color(0xFF1A1D24) else Color.White,
                border = BorderStroke(
                    0.8.dp,
                    if (c.isDark) Color.White.copy(alpha = 0.12f) else c.cardBorder,
                ),
                shadowElevation = 10.dp,
                modifier = Modifier
                    .widthIn(max = 420.dp)
                    .clip(RoundedCornerShape(26.dp))
                    .clickable { toastMessage = null },
            ) {
                Row(
                    modifier = Modifier.padding(start = 10.dp, end = 16.dp, top = 9.dp, bottom = 9.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(24.dp)
                            .clip(CircleShape)
                            .background(statusSoftBg),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = statusIcon,
                            contentDescription = null,
                            tint = statusColor,
                            modifier = Modifier.size(15.dp),
                        )
                    }
                    Text(
                        text = msg,
                        color = if (c.isDark) Color(0xFFF3F4F6) else c.textPrimary,
                        fontSize = 13.5.sp,
                        fontWeight = FontWeight.Medium,
                        lineHeight = 18.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }

        // ── 5. DEVICE INTEGRITY WARNING (audit L-AN-1: warning only, never a block) ──
        if (showIntegrityWarning) {
            AlertDialog(
                onDismissRequest = { showIntegrityWarning = false },
                title = {
                    Text(
                        if (s.isVi) "Thiết bị có rủi ro bảo mật" else "Device security risk",
                        color = c.textPrimary,
                        fontWeight = FontWeight.Bold,
                    )
                },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            text = if (s.isVi) {
                                "OpenVault vẫn hoạt động bình thường, nhưng thiết bị này đang ở trạng thái rủi ro hơn bình thường:"
                            } else {
                                "OpenVault still works normally, but this device is in a riskier state than usual:"
                            },
                            color = c.textSecondary,
                            fontSize = 13.5.sp,
                            lineHeight = 19.sp,
                        )
                        integrityIssues.forEach { issue ->
                            Text(
                                text = "• ${issue.message}",
                                color = c.textSecondary,
                                fontSize = 13.5.sp,
                                lineHeight = 19.sp,
                            )
                        }
                        Text(
                            text = if (s.isVi) {
                                "Kho vẫn được mã hóa đầu-cuối, nhưng trên thiết bị root/emulator/debug thì mọi biện pháp bảo vệ phía app đều có thể bị vượt qua."
                            } else {
                                "The vault stays end-to-end encrypted, but on a rooted/emulated/debugged device any app-side protection can be bypassed."
                            },
                            color = c.textSecondary,
                            fontSize = 13.5.sp,
                            lineHeight = 19.sp,
                        )
                    }
                },
                confirmButton = {
                    TextButton(onClick = { showIntegrityWarning = false }) {
                        Text(if (s.isVi) "Đã hiểu" else "Understood", color = c.accent, fontWeight = FontWeight.SemiBold)
                    }
                },
            )
        }

        // ── 6. BRANDED SPLASH OVERLAY (Frame 00) ─────────────────────────────
        AnimatedVisibility(
            visible = showSplash,
            exit = fadeOut(tween(320)),
        ) {
            val splashScale by animateFloatAsState(
                targetValue = if (showSplash) 1f else 0.94f,
                animationSpec = spring(
                    dampingRatio = 0.65f,
                    stiffness = Spring.StiffnessMediumLow,
                ),
                label = "splash_crest_scale",
            )
            OpenVaultAmbientBackdrop(showDotGrid = true) {
                Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center,
                ) {
                    Image(
                        painter = painterResource(R.drawable.ic_openvault_logo),
                        contentDescription = "OpenVault",
                        modifier = Modifier
                            .size(84.dp)
                            .graphicsLayer {
                                scaleX = splashScale
                                scaleY = splashScale
                            },
                    )
                }
            }
        }
    }
}
