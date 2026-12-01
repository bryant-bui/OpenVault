package io.openvault.app.ui.screens

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.AutoFixHigh
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.CloudUpload
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Security
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import io.openvault.app.BuildConfig
import io.openvault.app.core.crypto.VaultImportExport
import io.openvault.app.core.media.IconLoader
import io.openvault.app.core.network.CertificatePinning
import io.openvault.app.core.network.R2BackupItemDto
import io.openvault.app.core.security.AppLanguage
import io.openvault.app.core.security.AppPreferences
import io.openvault.app.core.security.AppThemeMode
import io.openvault.app.core.security.BiometricKeyManager
import io.openvault.app.core.security.ClipboardNotificationHelper
import io.openvault.app.data.VaultRepository
import io.openvault.app.suppressAutoLockForPicker
import io.openvault.app.ui.components.CategoryIconBadge
import io.openvault.app.ui.components.OpenVaultBrandCrest
import io.openvault.app.ui.theme.LocalFoldableLayout
import io.openvault.app.ui.theme.LocalOpenVaultColors
import io.openvault.app.ui.theme.LocalStrings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private enum class SettingsPage {
    ROOT,
    ACCOUNTS,
    GENERAL,
    SECURITY,
    PRIVACY,
    AUTOFILL,
    BACKUP,
    ADVANCED,
    ABOUT,
}

/**
 * Clean Hierarchical 1Password 8 Android Settings:
 * - Root Menu with colorful circular pastel icons & clear titles
 * - Focused sub-pages: Accounts (E2EE synced avatar), General, Security, Privacy,
 *   Autofill (visual setup guide + Passkey provider), Backup & Import/Export, Advanced, About
 */
@Composable
fun SettingsScreen(
    repository: VaultRepository,
    activity: FragmentActivity?,
    showCloseButton: Boolean = true,
    onOpenWelcomeTour: (() -> Unit)? = null,
    onBack: () -> Unit,
    onShowMessage: (String) -> Unit,
    onLock: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val fold = LocalFoldableLayout.current
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()

    val settings by repository.preferences.settings.collectAsState()
    val account by repository.preferences.account.collectAsState()
    val items by repository.items.collectAsState()
    val activeItemCount = remember(items) { items.count { !it.isDeleted } }
    val isSyncing by repository.isSyncing.collectAsState()
    val bioSupported = remember { BiometricKeyManager.isBiometricAvailable(context) }

    var hasNotifPermission by remember {
        mutableStateOf(ClipboardNotificationHelper.hasNotificationPermission(context))
    }
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                hasNotifPermission = ClipboardNotificationHelper.hasNotificationPermission(context)
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }
    val notifPermLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission(),
    ) { granted ->
        hasNotifPermission = ClipboardNotificationHelper.hasNotificationPermission(context)
        if (!granted && !hasNotifPermission && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            }
            runCatching { context.startActivity(intent) }
        }
    }

    var page by remember { mutableStateOf(SettingsPage.ROOT) }

    var showPinDialog by remember { mutableStateOf(false) }
    var pinInput by remember { mutableStateOf("") }
    var pinConfirm by remember { mutableStateOf("") }
    var pinBusy by remember { mutableStateOf(false) }
    var pinError by remember { mutableStateOf<String?>(null) }

    var showAutoLockDialog by remember { mutableStateOf(false) }
    var showClipboardDialog by remember { mutableStateOf(false) }
    var showPinAttemptsDialog by remember { mutableStateOf(false) }
    var showThemeDialog by remember { mutableStateOf(false) }
    var showLanguageDialog by remember { mutableStateOf(false) }
    var showLogoutDialog by remember { mutableStateOf(false) }
    var aboutInfoDialog by remember { mutableStateOf<Pair<String, String>?>(null) }

    var backupBusy by remember { mutableStateOf(false) }
    var backups by remember { mutableStateOf<List<R2BackupItemDto>>(emptyList()) }
    var backupsLoading by remember { mutableStateOf(false) }
    var backupsLoadedOnce by remember { mutableStateOf(false) }
    var importExportBusy by remember { mutableStateOf(false) }
    var exportEncryptedMode by remember { mutableStateOf(true) }
    var showPlaintextExportWarning by remember { mutableStateOf(false) }
    // Audit M-AN-3: every export (encrypted AND plaintext) requires step-up auth first.
    var showExportStepUp by remember { mutableStateOf(false) }
    var pendingExportEncrypted by remember { mutableStateOf(true) }
    // Audit M-AN-2: choosing auto-lock "Never" requires an explicit warning confirmation.
    var showNeverLockWarning by remember { mutableStateOf(false) }
    // Audit M-AN-1: certificate pin configuration dialog.
    var showPinConfigDialog by remember { mutableStateOf(false) }
    var pinConfigText by remember { mutableStateOf("") }
    var pinConfigError by remember { mutableStateOf<String?>(null) }
    var avatarBusy by remember { mutableStateOf(false) }

    fun handlePickedAvatarUri(uri: Uri?) {
        if (uri == null) return
        avatarBusy = true
        scope.launch {
            val b64 = IconLoader.compressPickedImageToBase64(context, uri, targetPx = 192, quality = 82)
            if (b64 != null) {
                val synced = repository.saveAccountAvatar(b64)
                avatarBusy = false
                onShowMessage(
                    if (synced) {
                        if (s.isVi) "Đã cập nhật ảnh đại diện!" else "Account avatar updated!"
                    } else {
                        if (s.isVi) "Đã lưu ảnh đại diện trên thiết bị." else "Account avatar updated locally."
                    },
                )
            } else {
                avatarBusy = false
                onShowMessage(if (s.isVi) "Không thể đọc ảnh đã chọn." else "Could not process image.")
            }
        }
    }

    val avatarPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia(),
    ) { uri -> handlePickedAvatarUri(uri) }

    val avatarFallbackPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent(),
    ) { uri -> handlePickedAvatarUri(uri) }

    fun launchAvatarPicker() {
        context.suppressAutoLockForPicker()
        val usePhotoPicker = runCatching {
            ActivityResultContracts.PickVisualMedia.isPhotoPickerAvailable(context)
        }.getOrDefault(false)
        val launched = if (usePhotoPicker) {
            runCatching {
                avatarPicker.launch(
                    PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly),
                )
            }.isSuccess
        } else {
            false
        }
        if (!launched) {
            runCatching { avatarFallbackPicker.launch("image/*") }
                .onFailure {
                    onShowMessage(if (s.isVi) "Không thể mở thư viện ảnh." else "Could not open image picker.")
                }
        }
    }

    val importLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument(),
    ) { uri ->
        if (uri != null) {
            importExportBusy = true
            scope.launch {
                runCatching {
                    val (fileName, bytes) = withContext(Dispatchers.IO) {
                        var displayName = "import.json"
                        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                            ?.use { cursor ->
                                if (cursor.moveToFirst()) {
                                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                                    if (idx >= 0) {
                                        cursor.getString(idx)?.takeIf { it.isNotBlank() }?.let { displayName = it }
                                    }
                                }
                            }
                        val data = context.contentResolver.openInputStream(uri)?.use { stream ->
                            // Audit L-AN-3: never read an import file unboundedly into RAM.
                            val buffer = ByteArrayOutputStream()
                            val chunk = ByteArray(8 * 1024)
                            var total = 0
                            while (true) {
                                val read = stream.read(chunk)
                                if (read < 0) break
                                total += read
                                if (total > VaultImportExport.MAX_IMPORT_FILE_BYTES) {
                                    error(
                                        if (s.isVi) "Tệp import vượt quá giới hạn 25 MB."
                                        else "Import file exceeds the 25 MB limit.",
                                    )
                                }
                                buffer.write(chunk, 0, read)
                            }
                            buffer.toByteArray()
                        }
                            ?: error(if (s.isVi) "Không Thể Đọc Tệp Đã Chọn." else "Could Not Read Selected File.")
                        displayName to data
                    }
                    repository.importVaultBytes(bytes, fileName)
                }.onSuccess { summary ->
                    importExportBusy = false
                    if (summary.importedCiphers == 0 && summary.importedFolders == 0) {
                        onShowMessage(
                            if (s.isVi) "Không Tìm Thấy Mục Hợp Lệ Để Nhập." else "No Valid Items Found To Import.",
                        )
                    } else {
                        onShowMessage(
                            if (s.isVi) {
                                "Đã Nhập ${summary.importedCiphers} Mục & ${summary.importedFolders} Thư Mục (${summary.format})"
                            } else {
                                "Imported ${summary.importedCiphers} Items & ${summary.importedFolders} Folders (${summary.format})"
                            },
                        )
                    }
                }.onFailure { err ->
                    importExportBusy = false
                    onShowMessage(err.message ?: if (s.isVi) "Nhập Dữ Liệu Thất Bại." else "Import Failed.")
                }
            }
        }
    }

    val exportLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/json"),
    ) { uri ->
        if (uri != null) {
            importExportBusy = true
            scope.launch {
                runCatching {
                    val payload = repository.exportVaultJson(encrypted = exportEncryptedMode)
                    withContext(Dispatchers.IO) {
                        context.contentResolver.openOutputStream(uri)?.use { out ->
                            out.write(payload.toByteArray(Charsets.UTF_8))
                            out.flush()
                        } ?: error(if (s.isVi) "Không Thể Ghi Tệp Xuất." else "Could Not Write Export File.")
                    }
                }.onSuccess {
                    importExportBusy = false
                    onShowMessage(if (s.isVi) "Đã Xuất Dữ Liệu Kho Thành Công!" else "Vault Exported Successfully!")
                }.onFailure { err ->
                    importExportBusy = false
                    onShowMessage(err.message ?: if (s.isVi) "Xuất Dữ Liệu Thất Bại." else "Export Failed.")
                }
            }
        }
    }

    /** Audit M-AN-3: launches the pending export AFTER step-up auth succeeded. */
    fun launchPendingExport() {
        val exportDay = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        context.suppressAutoLockForPicker()
        exportEncryptedMode = pendingExportEncrypted
        val fileName = if (pendingExportEncrypted) {
            "openvault-encrypted-backup-$exportDay.json"
        } else {
            "openvault-bitwarden-export-$exportDay.json"
        }
        exportLauncher.launch(fileName)
    }

    BackHandler(enabled = page != SettingsPage.ROOT) {
        page = SettingsPage.ROOT
    }

    val syncTimeText = remember(account.lastSyncMs, s.isVi) {
        if (account.lastSyncMs <= 0L) {
            if (s.isVi) "Chưa đồng bộ" else "Not synced yet"
        } else {
            SimpleDateFormat("HH:mm · dd/MM/yyyy", Locale.getDefault()).format(Date(account.lastSyncMs))
        }
    }

    val pageTitle = when (page) {
        SettingsPage.ROOT -> s.settings.removeSuffix("…")
        SettingsPage.ACCOUNTS -> s.settingsAccounts
        SettingsPage.GENERAL -> s.settingsGeneral
        SettingsPage.SECURITY -> s.settingsSecurity
        SettingsPage.PRIVACY -> s.settingsPrivacy
        SettingsPage.AUTOFILL -> s.settingsAutofill
        SettingsPage.BACKUP -> s.settingsBackup
        SettingsPage.ADVANCED -> s.settingsAdvanced
        SettingsPage.ABOUT -> s.settingsAbout
    }

    val hPad = if (fold.isNarrowCover) 16.dp else 20.dp

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(c.sheetBackground)
            .statusBarsPadding()
            .navigationBarsPadding(),
    ) {
        // Clean Top Bar (✕ on Root, ← on Sub-page)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (page != SettingsPage.ROOT) {
                IconButton(onClick = { page = SettingsPage.ROOT }) {
                    Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = s.back, tint = c.textPrimary)
                }
            } else if (showCloseButton) {
                IconButton(onClick = onBack) {
                    Icon(Icons.Rounded.Close, contentDescription = s.close, tint = c.textPrimary)
                }
            } else {
                Spacer(modifier = Modifier.size(12.dp))
            }
            Text(
                text = pageTitle,
                color = c.textPrimary,
                fontSize = 21.sp,
                fontWeight = FontWeight.Bold,
            )
        }
        HorizontalDivider(color = c.divider, thickness = 0.8.dp)

        Box(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState()),
            contentAlignment = Alignment.TopCenter,
        ) {
            Column(
                modifier = Modifier
                    .widthIn(max = 640.dp)
                    .fillMaxWidth(),
            ) {
                when (page) {
                    SettingsPage.ROOT -> {
                        SettingsRootRow(
                            icon = Icons.Rounded.Person,
                            iconTint = Color(0xFF064E3B),
                            iconBg = Color(0xFF6EE7B7),
                            title = s.settingsAccounts,
                            hPad = hPad,
                            onClick = { page = SettingsPage.ACCOUNTS },
                        )

                        HorizontalDivider(color = c.divider, thickness = 0.8.dp, modifier = Modifier.padding(vertical = 4.dp))

                        SettingsRootRow(
                            icon = Icons.Rounded.Settings,
                            iconTint = Color(0xFF0C4A6E),
                            iconBg = Color(0xFF60B8FF),
                            title = s.settingsGeneral,
                            hPad = hPad,
                            onClick = { page = SettingsPage.GENERAL },
                        )
                        SettingsRootRow(
                            icon = Icons.Rounded.Lock,
                            iconTint = Color(0xFF451A03),
                            iconBg = Color(0xFFFCD34D),
                            title = s.settingsSecurity,
                            hPad = hPad,
                            onClick = { page = SettingsPage.SECURITY },
                        )
                        SettingsRootRow(
                            icon = Icons.Rounded.Security,
                            iconTint = Color(0xFF064E3B),
                            iconBg = Color(0xFF6EE7B7),
                            title = s.settingsPrivacy,
                            hPad = hPad,
                            onClick = { page = SettingsPage.PRIVACY },
                        )
                        SettingsRootRow(
                            icon = Icons.Rounded.AutoFixHigh,
                            iconTint = Color(0xFF1F2937),
                            iconBg = Color(0xFFCBD5E1),
                            title = s.settingsAutofill,
                            hPad = hPad,
                            onClick = { page = SettingsPage.AUTOFILL },
                        )

                        HorizontalDivider(color = c.divider, thickness = 0.8.dp, modifier = Modifier.padding(vertical = 4.dp))

                        SettingsRootRow(
                            icon = Icons.Rounded.CloudUpload,
                            iconTint = Color(0xFF2E1065),
                            iconBg = Color(0xFFC4B5FD),
                            title = s.settingsBackup,
                            hPad = hPad,
                            onClick = { page = SettingsPage.BACKUP },
                        )
                        SettingsRootRow(
                            icon = Icons.Rounded.Tune,
                            iconTint = Color(0xFF083344),
                            iconBg = Color(0xFF67E8F9),
                            title = s.settingsAdvanced,
                            hPad = hPad,
                            onClick = { page = SettingsPage.ADVANCED },
                        )

                        HorizontalDivider(color = c.divider, thickness = 0.8.dp, modifier = Modifier.padding(vertical = 4.dp))

                        SettingsRootRow(
                            icon = Icons.Rounded.Info,
                            iconTint = Color(0xFF0C4A6E),
                            iconBg = Color(0xFF7DD3FC),
                            title = s.settingsAbout,
                            hPad = hPad,
                            onClick = { page = SettingsPage.ABOUT },
                        )
                        Spacer(modifier = Modifier.height(24.dp))
                    }

                    SettingsPage.ACCOUNTS -> SettingsAccountsContent(
                        repository = repository,
                        account = account,
                        settings = settings,
                        activeItemCount = activeItemCount,
                        syncTimeText = syncTimeText,
                        isSyncing = isSyncing,
                        avatarBusy = avatarBusy,
                        hPad = hPad,
                        onPickAvatar = ::launchAvatarPicker,
                        onRemoveAvatar = {
                            scope.launch {
                                repository.saveAccountAvatar(null)
                                onShowMessage(if (s.isVi) "Đã xóa ảnh đại diện." else "Account avatar removed.")
                            }
                        },
                        onShowMessage = onShowMessage,
                        onLock = onLock,
                        onRequestLogout = { showLogoutDialog = true },
                    )

                    SettingsPage.GENERAL -> {
                        SettingsToggleItem(
                            title = s.prefillUsername,
                            checked = settings.prefillUsername,
                            hPad = hPad,
                            onCheckedChange = { repository.preferences.setPrefillUsername(it) },
                        )

                        HorizontalDivider(color = c.divider, thickness = 0.8.dp)
                        SettingsSectionCaption(s.sectionAppearance, hPad)

                        SettingsValueRow(
                            title = s.themeLabel,
                            value = if (s.isVi) settings.themeMode.labelVi else settings.themeMode.labelEn,
                            hPad = hPad,
                            onClick = { showThemeDialog = true },
                        )

                        SettingsValueRow(
                            title = s.language,
                            value = settings.language.displayLabel(s.isVi),
                            hPad = hPad,
                            onClick = { showLanguageDialog = true },
                        )
                    }

                    SettingsPage.SECURITY -> {
                        SettingsSectionCaption(s.sectionUnlock, hPad)

                        SettingsToggleItem(
                            title = s.unlockBiometrics,
                            checked = settings.biometricEnabled,
                            enabled = bioSupported && activity != null,
                            hPad = hPad,
                            onCheckedChange = { enable ->
                                if (!enable) {
                                    repository.disableBiometric()
                                    onShowMessage(if (s.isVi) "Đã tắt mở khóa sinh trắc học." else "Biometric unlock disabled.")
                                } else if (activity != null) {
                                    val cipher = runCatching { BiometricKeyManager.createBiometricEncryptCipher() }
                                        .getOrElse {
                                            onShowMessage("Keystore error: ${it.message}")
                                            return@SettingsToggleItem
                                        }
                                    BiometricKeyManager.showBiometricPrompt(
                                        activity = activity,
                                        title = s.unlockBiometrics,
                                        subtitle = account.email,
                                        negativeText = s.cancel,
                                        cipher = cipher,
                                        onSuccess = { authed ->
                                            runCatching { repository.enableBiometricWithCipher(authed) }
                                                .onSuccess {
                                                    onShowMessage(if (s.isVi) "Đã bật vân tay!" else "Biometrics enabled!")
                                                }
                                                .onFailure { onShowMessage("${it.message}") }
                                        },
                                        onError = { msg -> onShowMessage(msg) },
                                    )
                                }
                            },
                        )

                        SettingsToggleItem(
                            title = s.unlockWithPin,
                            checked = settings.pinEnabled,
                            hPad = hPad,
                            onCheckedChange = { enable ->
                                if (!enable) {
                                    repository.disablePin()
                                    onShowMessage(if (s.isVi) "Đã tắt mã PIN." else "PIN disabled.")
                                } else {
                                    pinInput = ""
                                    pinConfirm = ""
                                    pinError = null
                                    showPinDialog = true
                                }
                            },
                        )

                        if (settings.pinEnabled) {
                            SettingsValueRow(
                                title = s.pinAttemptLimit,
                                value = "${settings.pinMaxAttempts} ${s.attemptsSuffix}",
                                hPad = hPad,
                                onClick = { showPinAttemptsDialog = true },
                            )
                        }

                        HorizontalDivider(color = c.divider, thickness = 0.8.dp, modifier = Modifier.padding(top = 6.dp))
                        SettingsSectionCaption(s.sectionAutoLock, hPad)

                        SettingsValueRow(
                            title = s.autoLockOnExit,
                            value = when (settings.autoLockMinutes) {
                                AppPreferences.AUTO_LOCK_IMMEDIATELY -> s.autoLockImmediately
                                AppPreferences.AUTO_LOCK_NEVER -> s.never
                                else -> "${settings.autoLockMinutes} ${s.minutesSuffix}"
                            },
                            hPad = hPad,
                            onClick = { showAutoLockDialog = true },
                        )

                        HorizontalDivider(color = c.divider, thickness = 0.8.dp, modifier = Modifier.padding(top = 6.dp))
                        SettingsSectionCaption(s.sectionClipboard, hPad)

                        SettingsToggleItem(
                            title = s.clearClipboard,
                            subtitle = if (settings.clipboardClearSeconds > 0) {
                                String.format(s.clearClipboardNote, settings.clipboardClearSeconds)
                            } else {
                                s.clearClipboardOff
                            },
                            checked = settings.clipboardClearSeconds > 0,
                            hPad = hPad,
                            onCheckedChange = { enabled ->
                                repository.preferences.setClipboardClearSeconds(if (enabled) 30 else 0)
                            },
                        )
                        if (settings.clipboardClearSeconds > 0) {
                            SettingsValueRow(
                                title = if (s.isVi) "Thời gian tự xóa" else "Clear after",
                                value = "${settings.clipboardClearSeconds} ${s.secondsSuffix}",
                                hPad = hPad,
                                onClick = { showClipboardDialog = true },
                            )
                        }

                        SettingsToggleItem(
                            title = s.clipboardNotifications,
                            subtitle = if (settings.clipboardNotificationsEnabled && !hasNotifPermission) {
                                s.clipboardNotificationsPermHint
                            } else {
                                s.clipboardNotificationsSub
                            },
                            checked = settings.clipboardNotificationsEnabled && hasNotifPermission,
                            hPad = hPad,
                            onCheckedChange = { enable ->
                                if (!enable) {
                                    repository.preferences.setClipboardNotificationsEnabled(false)
                                    ClipboardNotificationHelper.cancelNotification(context)
                                } else {
                                    repository.preferences.setClipboardNotificationsEnabled(true)
                                    val runtimeGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                        ContextCompat.checkSelfPermission(
                                            context,
                                            Manifest.permission.POST_NOTIFICATIONS,
                                        ) == PackageManager.PERMISSION_GRANTED
                                    } else {
                                        true
                                    }
                                    if (!runtimeGranted && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                        context.suppressAutoLockForPicker()
                                        notifPermLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                                    } else if (!ClipboardNotificationHelper.hasNotificationPermission(context) &&
                                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                                    ) {
                                        context.suppressAutoLockForPicker()
                                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                            putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                                        }
                                        runCatching { context.startActivity(intent) }
                                    }
                                }
                            },
                        )
                    }

                    SettingsPage.PRIVACY -> {
                        SettingsToggleItem(
                            title = s.showWebsiteIcons,
                            subtitle = s.showWebsiteIconsSub,
                            checked = settings.showWebsiteIcons,
                            hPad = hPad,
                            onCheckedChange = { repository.preferences.setShowWebsiteIcons(it) },
                        )

                        // Audit L-AN-2: favicons now load from the site itself by default.
                        // This opt-in toggle allows the Google S2 service (sharper icons)
                        // at the cost of telling Google about every domain in the vault.
                        SettingsToggleItem(
                            title = if (s.isVi) "Dùng Google để tải favicon sắc nét" else "Use Google for sharper favicons",
                            subtitle = if (s.isVi) {
                                "Mặc định tắt: favicon được tải trực tiếp từ chính trang web. Bật sẽ gửi tên miền trong kho cho Google."
                            } else {
                                "Off by default: favicons load from the site itself. Enabling sends vault domains to Google."
                            },
                            checked = settings.allowThirdPartyFavicons,
                            hPad = hPad,
                            onCheckedChange = { repository.preferences.setAllowThirdPartyFavicons(it) },
                        )

                        HorizontalDivider(color = c.divider, thickness = 0.8.dp, modifier = Modifier.padding(top = 6.dp))
                        SettingsSectionCaption(s.sectionWatchtower, hPad)

                        SettingsToggleItem(
                            title = s.wtWeakToggle,
                            checked = settings.checkWeakPasswords,
                            hPad = hPad,
                            onCheckedChange = { repository.preferences.setWatchtowerChecks(weak = it) },
                        )
                        SettingsToggleItem(
                            title = s.wtReusedToggle,
                            checked = settings.checkReusedPasswords,
                            hPad = hPad,
                            onCheckedChange = { repository.preferences.setWatchtowerChecks(reused = it) },
                        )
                        SettingsToggleItem(
                            title = s.wt2faToggle,
                            checked = settings.checkTwoFactor,
                            hPad = hPad,
                            onCheckedChange = { repository.preferences.setWatchtowerChecks(twoFactor = it) },
                        )
                    }

                    SettingsPage.AUTOFILL -> {
                        // Authentic 1Password "Set up AutoFill" visual guide (Image 14!)
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = hPad, vertical = 20.dp),
                            verticalArrangement = Arrangement.spacedBy(18.dp),
                        ) {
                            Box(
                                modifier = Modifier.fillMaxWidth(),
                                contentAlignment = Alignment.Center,
                            ) {
                                AutofillHeroIllustration(modifier = Modifier.size(width = 190.dp, height = 96.dp))
                            }

                            Text(
                                text = s.autofillGuideTitle,
                                color = c.textPrimary,
                                fontSize = 26.sp,
                                fontWeight = FontWeight.Bold,
                            )
                            Text(
                                text = s.autofillGuideDesc,
                                color = c.textSecondary,
                                fontSize = 14.5.sp,
                                lineHeight = 20.sp,
                            )
                            Text(
                                text = s.autofillGuideToSetUp,
                                color = c.textSecondary,
                                fontSize = 14.sp,
                            )

                            AutofillStepRow(1, s.autofillStep1)
                            AutofillStepRow(2, s.autofillStep2)
                            AutofillStepRow(3, s.autofillStep3)

                            Button(
                                onClick = {
                                    context.suppressAutoLockForPicker()
                                    val intent = Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE).apply {
                                        data = Uri.parse("package:${context.packageName}")
                                    }
                                    runCatching { context.startActivity(intent) }
                                        .onFailure { runCatching { context.startActivity(Intent(Settings.ACTION_SETTINGS)) } }
                                },
                                shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = c.accentButtonBg, contentColor = Color.White),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(48.dp),
                            ) {
                                Text(s.openSettings, fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold)
                            }

                            HorizontalDivider(color = c.divider, thickness = 0.8.dp, modifier = Modifier.padding(vertical = 4.dp))

                            // Android 14+ Passkey Provider Card
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(c.surface)
                                .clickable {
                                    context.suppressAutoLockForPicker()
                                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                                        val intent = Intent(Settings.ACTION_CREDENTIAL_PROVIDER).apply {
                                            data = Uri.parse("package:${context.packageName}")
                                        }
                                        runCatching { context.startActivity(intent) }
                                            .onFailure {
                                                runCatching { context.startActivity(Intent(Settings.ACTION_SETTINGS)) }
                                            }
                                    } else {
                                        onShowMessage(s.passkeyUnsupported)
                                    }
                                }
                                    .padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                CategoryIconBadge(
                                    icon = Icons.Rounded.Key,
                                    tint = Color.White,
                                    background = Color(0xFF7253ED),
                                    size = 38.dp,
                                    circular = true,
                                )
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(s.passkeyProviderTitle, color = c.textPrimary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                                    Text(
                                        text = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) s.passkeyProviderSub else s.passkeyUnsupported,
                                        color = c.textSecondary,
                                        fontSize = 12.5.sp,
                                    )
                                }
                            }
                        }
                    }

                    SettingsPage.BACKUP -> {
                        SettingsBackupContent(
                            activeItemCount = activeItemCount,
                            backups = backups,
                            backupBusy = backupBusy,
                            backupsLoading = backupsLoading,
                            backupsLoadedOnce = backupsLoadedOnce,
                            importExportBusy = importExportBusy,
                            hPad = hPad,
                            onTriggerR2Backup = {
                                backupBusy = true
                                scope.launch {
                                    runCatching { repository.triggerR2Backup() }
                                        .onSuccess { res ->
                                            onShowMessage(
                                                if (s.isVi) {
                                                    "Đã tạo bản sao lưu R2 (${res.ciphersCount} mục)!"
                                                } else {
                                                    "R2 Snapshot Created (${res.ciphersCount} Items)!"
                                                },
                                            )
                                            runCatching {
                                                backups = repository.listR2Backups()
                                                backupsLoadedOnce = true
                                            }
                                        }
                                        .onFailure { onShowMessage("${it.message}") }
                                    backupBusy = false
                                }
                            },
                            onRefreshR2History = {
                                backupsLoading = true
                                scope.launch {
                                    runCatching { repository.listR2Backups() }
                                        .onSuccess { list ->
                                            backups = list
                                            backupsLoadedOnce = true
                                        }
                                        .onFailure { onShowMessage("${it.message}") }
                                    backupsLoading = false
                                }
                            },
                            onImportVault = {
                                context.suppressAutoLockForPicker()
                                importLauncher.launch(
                                    arrayOf(
                                        "application/json",
                                        "application/zip",
                                        "text/csv",
                                        "text/comma-separated-values",
                                        "*/*",
                                    ),
                                )
                            },
                            onExportEncrypted = {
                                // Audit M-AN-3: step-up auth is required before ANY export.
                                pendingExportEncrypted = true
                                showExportStepUp = true
                            },
                            onExportPlaintext = {
                                showPlaintextExportWarning = true
                            },
                        )
                    }

                    SettingsPage.ADVANCED -> {
                        // Prevent or allow screenshots & recent-app previews
                        SettingsToggleItem(
                            title = s.allowScreenshots,
                            subtitle = s.allowScreenshotsSub,
                            checked = !settings.flagSecureEnabled,
                            hPad = hPad,
                            onCheckedChange = { allow ->
                                repository.preferences.setFlagSecureEnabled(!allow)
                            },
                        )

                        HorizontalDivider(color = c.divider, thickness = 0.8.dp, modifier = Modifier.padding(top = 6.dp))
                        SettingsSectionCaption(
                            if (s.isVi) "Chứng chỉ máy chủ" else "Server Certificate",
                            hPad,
                        )

                        // Audit M-AN-1: certificate pinning (default ON). Pins are configured
                        // per host; with no pins for the current host, plain system TLS is
                        // used (see CertificatePinning — no real pins are shipped).
                        SettingsToggleItem(
                            title = if (s.isVi) "Ghim chứng chỉ (Certificate Pinning)" else "Certificate pinning",
                            subtitle = if (s.isVi) {
                                "Chỉ chấp nhận chứng chỉ khớp pin đã cấu hình. Tắt khi dùng máy chủ tự host mà pin chưa đúng — kèm rủi ro MITM."
                            } else {
                                "Only accept certificates matching the configured pins. Turn off for a self-hosted server with wrong pins — at MITM risk."
                            },
                            checked = settings.certificatePinningEnabled,
                            hPad = hPad,
                            onCheckedChange = { repository.preferences.setCertificatePinningEnabled(it) },
                        )

                        val pinHost = CertificatePinning.hostOf(repository.preferences.getServerUrl())
                        val configuredPins = CertificatePinning.effectivePins(repository.preferences, pinHost)
                        SettingsValueRow(
                            title = if (s.isVi) "Pin cho máy chủ hiện tại" else "Pins for current server",
                            value = if (pinHost.isNullOrBlank()) {
                                if (s.isVi) "URL máy chủ không hợp lệ" else "Invalid server URL"
                            } else if (configuredPins.isNotEmpty()) {
                                val backupWarning = if (CertificatePinning.needsBackupPin(configuredPins)) {
                                    if (s.isVi) " — thiếu pin dự phòng" else " — missing backup pin"
                                } else ""
                                "${configuredPins.size} pin · $pinHost$backupWarning"
                            } else {
                                if (s.isVi) "Chưa có pin — đang dùng TLS hệ thống" else "No pins — using system TLS"
                            },
                            hPad = hPad,
                            onClick = {
                                pinConfigText = repository.preferences.getCertificatePins()
                                    .entries.joinToString("\n") { (host, pins) ->
                                        "$host ${pins.joinToString(", ")}"
                                    }
                                pinConfigError = null
                                showPinConfigDialog = true
                            },
                        )
                    }

                    SettingsPage.ABOUT -> {
                        // Rich About Screen matching Image 16!
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            AboutHeroBanner(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(150.dp),
                            )

                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = hPad, vertical = 26.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                                ) {
                                    OpenVaultBrandCrest(size = 44.dp)
                                    Text(
                                        text = "OpenVault",
                                        color = c.textPrimary,
                                        fontSize = 30.sp,
                                        fontWeight = FontWeight.Bold,
                                        letterSpacing = (-0.6).sp,
                                    )
                                }

                                Spacer(modifier = Modifier.height(6.dp))

                                Text(
                                    text = "OpenVault for Android ${BuildConfig.VERSION_NAME}",
                                    color = c.textPrimary,
                                    fontSize = 16.5.sp,
                                    fontWeight = FontWeight.Medium,
                                )
                                Text(
                                    text = "Build ${BuildConfig.VERSION_CODE}, on PRODUCTION channel",
                                    color = c.textSecondary,
                                    fontSize = 14.sp,
                                )

                                // Outlined Version + Release Notes box (Image 16!)
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(top = 6.dp)
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(c.surface)
                                        .clickable {
                                            aboutInfoDialog = (if (s.isVi) "Ghi chú phát hành" else "Release Notes") to
                                                "v${BuildConfig.VERSION_NAME}\n" +
                                                "• Vault+ isolated zero-knowledge personal document safe (PDF/images/CameraX)\n" +
                                                "• Clipboard Guard live countdown notification & quick clear\n" +
                                                "• Vault Door 90° rotating keyhole & 6-digit PIN / Biometrics\n" +
                                                "• Account Profile E2EE sync & Master Password update\n" +
                                                "• Real-time auto-sync with Cloudflare Workers + D1 + R2\n" +
                                                "• System default, English & Vietnamese language support"
                                        }
                                        .padding(horizontal = 18.dp, vertical = 16.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        text = "Version ${BuildConfig.VERSION_NAME}",
                                        color = c.textPrimary,
                                        fontSize = 15.5.sp,
                                        fontWeight = FontWeight.SemiBold,
                                    )
                                    Text(
                                        text = if (s.isVi) "Ghi chú phát hành" else "Release Notes",
                                        color = c.accent,
                                        fontSize = 15.sp,
                                        textDecoration = TextDecoration.Underline,
                                    )
                                }

                                AboutAuthorGitHubCard(isVi = s.isVi)

                                Spacer(modifier = Modifier.height(4.dp))

                                Text(
                                    text = "© 2026 OpenVault. MIT Open Source.",
                                    color = c.textSecondary,
                                    fontSize = 13.5.sp,
                                )

                                AboutLinkText(if (s.isVi) "Điều khoản sử dụng (MIT)" else "Terms of Service") {
                                    aboutInfoDialog = "MIT License" to
                                        "OpenVault is free, open-source software licensed under the MIT License. You own your vault, your Cloudflare Worker, and your encrypted backups."
                                }
                                AboutLinkText(if (s.isVi) "Chính sách bảo mật Zero-Knowledge" else "Privacy Policy") {
                                    aboutInfoDialog = "Zero-Knowledge Privacy" to
                                        "Every vault item, password, 2FA secret, Passkey private key, and custom icon is encrypted locally on your device using AES-256-CBC + HMAC-SHA256 (Bitwarden Type 2) before leaving your phone. Your Master Password never leaves your device."
                                }
                                AboutLinkText(if (s.isVi) "Ghi công & Thư viện mở" else "Credits & Acknowledgements") {
                                    aboutInfoDialog = "Credits & Acknowledgements" to
                                        "Built with Kotlin, Jetpack Compose, Material 3, AndroidX Credentials (FIDO2/Passkeys), Room, CameraX, ZXing, BouncyCastle Argon2id, OkHttp, and Cloudflare Workers + D1 + R2."
                                }
                                if (onOpenWelcomeTour != null) {
                                    AboutLinkText(if (s.isVi) "Xem lại màn hình giới thiệu" else "Replay Welcome Tour") {
                                        onOpenWelcomeTour()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // --- Dialogs ---
    if (showLanguageDialog) {
        SingleChoiceDialog(
            title = s.language,
            options = AppLanguage.entries.map { it to it.displayLabel(s.isVi) },
            selected = settings.language,
            onSelect = {
                repository.preferences.setLanguage(it)
                showLanguageDialog = false
            },
            onDismiss = { showLanguageDialog = false },
        )
    }

    if (showThemeDialog) {
        SingleChoiceDialog(
            title = s.themeLabel,
            options = AppThemeMode.entries.map { it to (if (s.isVi) it.labelVi else it.labelEn) },
            selected = settings.themeMode,
            onSelect = {
                repository.preferences.setThemeMode(it)
                showThemeDialog = false
            },
            onDismiss = { showThemeDialog = false },
        )
    }

    if (showAutoLockDialog) {
        SingleChoiceDialog(
            title = s.autoLockOnExit,
            options = listOf(
                AppPreferences.AUTO_LOCK_IMMEDIATELY,
                1,
                5,
                10,
                15,
                30,
                AppPreferences.AUTO_LOCK_NEVER,
            ).map { m ->
                m to when (m) {
                    AppPreferences.AUTO_LOCK_IMMEDIATELY -> s.autoLockImmediately
                    AppPreferences.AUTO_LOCK_NEVER -> s.never
                    else -> "$m ${s.minutesSuffix}"
                }
            },
            selected = settings.autoLockMinutes,
            onSelect = {
                showAutoLockDialog = false
                if (it == AppPreferences.AUTO_LOCK_NEVER) {
                    // Audit M-AN-2: "Never" keeps the vault unlocked indefinitely — the user
                    // must explicitly confirm they understand the risk.
                    showNeverLockWarning = true
                } else {
                    repository.preferences.setAutoLockMinutes(it)
                }
            },
            onDismiss = { showAutoLockDialog = false },
        )
    }

    if (showClipboardDialog) {
        SingleChoiceDialog(
            title = s.clearClipboard,
            options = listOf(15, 30, 60, 90, 120).map { sec ->
                sec to "$sec ${s.secondsSuffix}"
            },
            selected = settings.clipboardClearSeconds,
            onSelect = {
                repository.preferences.setClipboardClearSeconds(it)
                showClipboardDialog = false
            },
            onDismiss = { showClipboardDialog = false },
        )
    }

    if (showPinAttemptsDialog) {
        SingleChoiceDialog(
            title = s.pinAttemptLimit,
            options = listOf(3, 5).map { cnt -> cnt to "$cnt ${s.attemptsSuffix}" },
            selected = settings.pinMaxAttempts,
            onSelect = {
                repository.preferences.setPinMaxAttempts(it)
                showPinAttemptsDialog = false
            },
            onDismiss = { showPinAttemptsDialog = false },
        )
    }

    if (showPinDialog) {
        AlertDialog(
            onDismissRequest = { if (!pinBusy) showPinDialog = false },
            containerColor = c.surfaceElevated,
            title = { Text(s.unlockWithPin, color = c.textPrimary, fontWeight = FontWeight.Bold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        if (s.isVi) "Mã PIN 6 số bọc bằng PBKDF2-SHA256 600.000 vòng. Nhập đủ 6 số sẽ tự động mở khóa."
                        else "6-digit PIN wrapped with PBKDF2-SHA256 (600,000 rounds). Automatically unlocks on the 6th digit.",
                        color = c.textSecondary,
                        fontSize = 13.sp,
                    )
                    OutlinedTextField(
                        value = pinInput,
                        onValueChange = { txt -> pinInput = txt.filter { it.isDigit() }.take(6); pinError = null },
                        label = { Text(if (s.isVi) "Nhập PIN (6 số)" else "Enter 6-digit PIN") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
                        visualTransformation = PasswordVisualTransformation(),
                        singleLine = true,
                        shape = RoundedCornerShape(10.dp),
                    )
                    OutlinedTextField(
                        value = pinConfirm,
                        onValueChange = { txt -> pinConfirm = txt.filter { it.isDigit() }.take(6); pinError = null },
                        label = { Text(if (s.isVi) "Xác nhận PIN" else "Confirm PIN") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
                        visualTransformation = PasswordVisualTransformation(),
                        singleLine = true,
                        shape = RoundedCornerShape(10.dp),
                    )
                    if (pinError != null) Text(pinError!!, color = c.danger, fontSize = 12.5.sp)
                }
            },
            confirmButton = {
                TextButton(
                    enabled = !pinBusy,
                    onClick = {
                        if (pinInput.length != 6) {
                            pinError = if (s.isVi) "Vui lòng nhập đủ 6 chữ số." else "Please enter exactly 6 digits."
                            return@TextButton
                        }
                        if (pinInput != pinConfirm) {
                            pinError = if (s.isVi) "Mã PIN không khớp." else "PINs do not match."
                            return@TextButton
                        }
                        pinBusy = true
                        scope.launch {
                            runCatching { repository.enablePin(pinInput) }
                                .onSuccess {
                                    pinBusy = false
                                    showPinDialog = false
                                    onShowMessage(if (s.isVi) "Đã bật mã PIN 6 số!" else "6-digit PIN enabled!")
                                }
                                .onFailure {
                                    pinBusy = false
                                    pinError = it.message
                                }
                        }
                    },
                ) {
                    Text(if (pinBusy) "…" else s.save, color = c.accent, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(enabled = !pinBusy, onClick = { showPinDialog = false }) {
                    Text(s.cancel, color = c.textSecondary)
                }
            },
        )
    }

    aboutInfoDialog?.let { (title, body) ->
        AlertDialog(
            onDismissRequest = { aboutInfoDialog = null },
            containerColor = c.surfaceElevated,
            title = { Text(title, color = c.textPrimary, fontWeight = FontWeight.Bold) },
            text = { Text(body, color = c.textSecondary, fontSize = 14.sp, lineHeight = 20.sp) },
            confirmButton = {
                TextButton(onClick = { aboutInfoDialog = null }) {
                    Text(s.done, color = c.accent, fontWeight = FontWeight.SemiBold)
                }
            },
        )
    }

    if (showLogoutDialog) {
        AlertDialog(
            onDismissRequest = { showLogoutDialog = false },
            containerColor = c.surfaceElevated,
            title = { Text(s.signOutConfirmTitle, color = c.textPrimary, fontWeight = FontWeight.Bold) },
            text = { Text(s.signOutConfirmMsg, color = c.textSecondary) },
            confirmButton = {
                TextButton(
                    onClick = {
                        showLogoutDialog = false
                        scope.launch { repository.logout(allDevices = false) }
                    },
                ) {
                    Text(s.signOut, color = c.danger, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showLogoutDialog = false }) {
                    Text(s.cancel, color = c.textSecondary)
                }
            },
        )
    }

    if (showPlaintextExportWarning) {
        AlertDialog(
            onDismissRequest = { showPlaintextExportWarning = false },
            containerColor = c.surfaceElevated,
            title = { Text(s.exportPlaintextWarnTitle, color = c.textPrimary, fontWeight = FontWeight.Bold) },
            text = { Text(s.exportPlaintextWarnMsg, color = c.textSecondary, fontSize = 14.5.sp, lineHeight = 20.sp) },
            confirmButton = {
                TextButton(
                    onClick = {
                        showPlaintextExportWarning = false
                        // Audit M-AN-3: even after the plaintext warning, step-up auth is
                        // required before the export is launched.
                        pendingExportEncrypted = false
                        showExportStepUp = true
                    },
                ) {
                    Text(s.exportPlaintextBtn, color = c.danger, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showPlaintextExportWarning = false }) {
                    Text(s.cancel, color = c.textSecondary)
                }
            },
        )
    }

    // Audit M-AN-3: step-up authentication before every vault export.
    if (showExportStepUp) {
        StepUpAuthDialog(
            repository = repository,
            activity = activity,
            isEncryptedExport = pendingExportEncrypted,
            onVerified = {
                showExportStepUp = false
                launchPendingExport()
            },
            onDismiss = { showExportStepUp = false },
        )
    }

    // Audit M-AN-2: explicit warning before allowing auto-lock "Never".
    if (showNeverLockWarning) {
        AlertDialog(
            onDismissRequest = { showNeverLockWarning = false },
            containerColor = c.surfaceElevated,
            title = {
                Text(
                    if (s.isVi) "Không bao giờ tự khóa?" else "Never auto-lock?",
                    color = c.textPrimary,
                    fontWeight = FontWeight.Bold,
                )
            },
            text = {
                Text(
                    if (s.isVi) {
                        "Kho sẽ KHÔNG tự khóa khi bạn rời app hoặc để máy lâu. Bất kỳ ai cầm máy đang mở khóa đều xem và xuất được toàn bộ kho. Chỉ chọn nếu bạn hiểu rõ rủi ro này."
                    } else {
                        "The vault will NEVER lock itself when you leave the app or idle. Anyone holding the unlocked phone can view and export the whole vault. Only choose this if you understand the risk."
                    },
                    color = c.textSecondary,
                    fontSize = 14.5.sp,
                    lineHeight = 20.sp,
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        showNeverLockWarning = false
                        repository.preferences.setAutoLockMinutes(AppPreferences.AUTO_LOCK_NEVER)
                    },
                ) {
                    Text(if (s.isVi) "Tôi hiểu rủi ro" else "I understand the risk", color = c.danger, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showNeverLockWarning = false }) {
                    Text(s.cancel, color = c.textSecondary)
                }
            },
        )
    }

    // Audit M-AN-1: edit certificate pins. One line per host:
    //   example.com sha256/<base64>, sha256/<base64>
    if (showPinConfigDialog) {
        AlertDialog(
            onDismissRequest = { showPinConfigDialog = false },
            containerColor = c.surfaceElevated,
            title = {
                Text(
                    if (s.isVi) "Cấu hình Certificate Pin" else "Configure certificate pins",
                    color = c.textPrimary,
                    fontWeight = FontWeight.Bold,
                )
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        if (s.isVi) {
                            "Mỗi dòng một máy chủ: \"host sha256/<base64>, sha256/<base64>\" (pin lá + pin trung gian + ít nhất một pin dự phòng — mỗi máy chủ nên có TỪ 2 pin trở lên để xoay pin không bị khóa app). Pin sai sẽ chặn kết nối tới máy chủ đó cho tới khi tắt pinning hoặc sửa lại."
                        } else {
                            "One host per line: \"host sha256/<base64>, sha256/<base64>\" (leaf + intermediate + at least one backup pin — each host should have 2+ pins so rotation never locks the app out). A wrong pin blocks that host until pinning is disabled or fixed."
                        },
                        color = c.textSecondary,
                        fontSize = 13.sp,
                        lineHeight = 19.sp,
                    )
                    val dialogHost = CertificatePinning.hostOf(repository.preferences.getServerUrl())
                    if (!dialogHost.isNullOrBlank()) {
                        Text(
                            if (s.isVi) {
                                "Lấy pin thật cho $dialogHost bằng openssl (chạy trên máy tính, không bịa pin):\n${CertificatePinning.opensslPinCommand(dialogHost)}"
                            } else {
                                "Get the real pin for $dialogHost with openssl (run on a computer, never invent a pin):\n${CertificatePinning.opensslPinCommand(dialogHost)}"
                            },
                            color = c.textSecondary,
                            fontSize = 12.sp,
                            lineHeight = 18.sp,
                        )
                    }
                    OutlinedTextField(
                        value = pinConfigText,
                        onValueChange = { pinConfigText = it; pinConfigError = null },
                        label = { Text(if (s.isVi) "Pin (mỗi dòng một máy chủ)" else "Pins (one host per line)") },
                        singleLine = false,
                        minLines = 3,
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    if (pinConfigError != null) Text(pinConfigError!!, color = c.danger, fontSize = 12.5.sp)
                }
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        val parsed = runCatching { CertificatePinning.parsePinConfigText(pinConfigText) }
                        parsed.onSuccess { pins ->
                            repository.preferences.setCertificatePins(pins)
                            showPinConfigDialog = false
                            onShowMessage(if (s.isVi) "Đã lưu cấu hình pin." else "Pins saved.")
                        }.onFailure { err ->
                            pinConfigError = err.message
                        }
                    },
                ) {
                    Text(if (s.isVi) "Lưu" else "Save", color = c.accent, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showPinConfigDialog = false }) {
                    Text(s.cancel, color = c.textSecondary)
                }
            },
        )
    }
}

@Composable
private fun AboutLinkText(label: String, onClick: () -> Unit) {
    val c = LocalOpenVaultColors.current
    Text(
        text = label,
        color = c.accent,
        fontSize = 14.5.sp,
        textDecoration = TextDecoration.Underline,
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 4.dp),
    )
}

/**
 * Illustrated teal-cyan About banner (original Compose vector art inspired by Image 16):
 * Giant soft keyhole watermark + floating blue credit card, golden key, pink padlock, and document.
 */
@Composable
private fun AboutHeroBanner(modifier: Modifier = Modifier) {
    Canvas(modifier = modifier.background(Color(0xFF6BC7D9))) {
        val w = size.width
        val h = size.height

        // Soft lighter circle glow + keyhole silhouette backdrop
        drawCircle(
            color = Color(0xFF9DE2EC),
            radius = h * 0.92f,
            center = Offset(w * 0.50f, h * 0.58f),
        )
        drawRoundRect(
            color = Color(0xFF7CD3E3),
            topLeft = Offset(w * 0.43f, 0f),
            size = Size(w * 0.14f, h),
            cornerRadius = CornerRadius(12f, 12f),
        )

        // Left: tilted blue credit card
        rotate(degrees = 14f, pivot = Offset(w * 0.10f, h * 0.78f)) {
            drawRoundRect(
                color = Color(0xFF3366CC),
                topLeft = Offset(w * 0.01f, h * 0.46f),
                size = Size(w * 0.19f, h * 0.58f),
                cornerRadius = CornerRadius(14f, 14f),
            )
            drawRect(
                color = Color(0xFF1D4499),
                topLeft = Offset(w * 0.05f, h * 0.46f),
                size = Size(w * 0.04f, h * 0.58f),
            )
            drawRoundRect(
                color = Color(0xFF93C5FD),
                topLeft = Offset(w * 0.12f, h * 0.80f),
                size = Size(w * 0.05f, h * 0.12f),
                cornerRadius = CornerRadius(4f, 4f),
            )
        }

        // Mid-left: golden key
        rotate(degrees = -12f, pivot = Offset(w * 0.34f, h * 0.84f)) {
            drawRoundRect(
                color = Color(0xFFF5B942),
                topLeft = Offset(w * 0.22f, h * 0.80f),
                size = Size(w * 0.16f, h * 0.10f),
                cornerRadius = CornerRadius(6f, 6f),
            )
            drawCircle(
                color = Color(0xFFFCD34D),
                radius = h * 0.15f,
                center = Offset(w * 0.38f, h * 0.84f),
            )
            drawCircle(
                color = Color(0xFFD9941E),
                radius = h * 0.11f,
                center = Offset(w * 0.38f, h * 0.84f),
                style = Stroke(width = 3.dp.toPx()),
            )
        }

        // Center-right: pink matte square padlock with keyhole
        val lockSize = h * 0.42f
        val lockLeft = w * 0.52f
        val lockTop = h * 0.58f
        drawRoundRect(
            color = Color(0xFFF49AC2),
            topLeft = Offset(lockLeft, lockTop),
            size = Size(lockSize, lockSize),
            cornerRadius = CornerRadius(18f, 18f),
        )
        drawCircle(
            color = Color(0xFF1E293B),
            radius = lockSize * 0.14f,
            center = Offset(lockLeft + lockSize / 2f, lockTop + lockSize * 0.42f),
        )
        drawRoundRect(
            color = Color(0xFF1E293B),
            topLeft = Offset(lockLeft + lockSize * 0.43f, lockTop + lockSize * 0.48f),
            size = Size(lockSize * 0.14f, lockSize * 0.26f),
            cornerRadius = CornerRadius(6f, 6f),
        )

        // Far-right: crisp curved document sheet
        val doc = Path().apply {
            moveTo(w * 0.82f, h)
            quadraticTo(w * 0.90f, h * 0.86f, w * 0.91f, h * 0.50f)
            lineTo(w * 1.02f, h * 0.50f)
            lineTo(w * 1.02f, h)
            close()
        }
        drawPath(doc, color = Color(0xFFE5E7EB))
    }
}

@Composable
private fun SettingsRootRow(
    icon: ImageVector,
    iconTint: Color,
    iconBg: Color,
    title: String,
    hPad: Dp,
    onClick: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = hPad, vertical = 15.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        CategoryIconBadge(icon = icon, tint = iconTint, background = iconBg, size = 40.dp, circular = true)
        Text(text = title, color = c.textPrimary, fontSize = 17.sp, fontWeight = FontWeight.Normal)
    }
}

@Composable
private fun SettingsSectionCaption(text: String, hPad: Dp) {
    val c = LocalOpenVaultColors.current
    Text(
        text = text,
        color = c.textSecondary,
        fontSize = 13.sp,
        fontWeight = FontWeight.SemiBold,
        letterSpacing = 0.8.sp,
        modifier = Modifier.padding(start = hPad, end = hPad, top = 16.dp, bottom = 6.dp),
    )
}

@Composable
private fun SettingsValueRow(
    title: String,
    value: String,
    hPad: Dp,
    onClick: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = hPad, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Text(text = title, color = c.textPrimary, fontSize = 16.5.sp, fontWeight = FontWeight.Normal)
        Text(text = value, color = c.textSecondary, fontSize = 14.sp)
    }
}

@Composable
private fun SettingsToggleItem(
    title: String,
    subtitle: String? = null,
    checked: Boolean,
    enabled: Boolean = true,
    hPad: Dp,
    onCheckedChange: (Boolean) -> Unit,
) {
    val c = LocalOpenVaultColors.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(enabled = enabled) { onCheckedChange(!checked) }
            .padding(horizontal = hPad, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = title,
                color = if (enabled) c.textPrimary else c.textMuted,
                fontSize = 16.5.sp,
                modifier = Modifier.weight(1f),
            )
            Switch(checked = checked, enabled = enabled, onCheckedChange = onCheckedChange)
        }
        if (!subtitle.isNullOrBlank()) {
            Text(
                text = subtitle,
                color = c.textSecondary,
                fontSize = 13.5.sp,
                lineHeight = 19.sp,
            )
        }
    }
}

@Composable
private fun AutofillStepRow(number: Int, text: String) {
    val c = LocalOpenVaultColors.current
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Box(
            modifier = Modifier
                .size(28.dp)
                .clip(CircleShape)
                .background(c.accentSoft),
            contentAlignment = Alignment.Center,
        ) {
            Text(text = "$number", color = c.navActiveContent, fontSize = 13.5.sp, fontWeight = FontWeight.Bold)
        }
        Text(text = text, color = c.textPrimary, fontSize = 14.5.sp, lineHeight = 20.sp, modifier = Modifier.weight(1f))
    }
}

/**
 * Original vector AutoFill hero graphic (tilted password pill + circular refresh arrow, inspired by Image 14).
 */
@Composable
private fun AutofillHeroIllustration(modifier: Modifier = Modifier) {
    Canvas(modifier = modifier) {
        val w = size.width
        val h = size.height

        // Teal swoosh arcs around password pill
        drawArc(
            color = Color(0xFF4FD1C5),
            startAngle = 210f,
            sweepAngle = 140f,
            useCenter = false,
            topLeft = Offset(w * 0.22f, h * 0.06f),
            size = Size(w * 0.56f, h * 0.88f),
            style = Stroke(width = 4.dp.toPx(), cap = StrokeCap.Round),
        )
        drawArc(
            color = Color(0xFF4FD1C5),
            startAngle = 30f,
            sweepAngle = 135f,
            useCenter = false,
            topLeft = Offset(w * 0.22f, h * 0.06f),
            size = Size(w * 0.56f, h * 0.88f),
            style = Stroke(width = 4.dp.toPx(), cap = StrokeCap.Round),
        )

        // Arrowhead at top
        val arrow = Path().apply {
            moveTo(w * 0.44f, h * 0.03f)
            lineTo(w * 0.58f, h * 0.10f)
            lineTo(w * 0.45f, h * 0.19f)
            close()
        }
        drawPath(arrow, color = Color(0xFF4FD1C5))

        // Tilted blue password pill with 7 dots
        rotate(degrees = -12f, pivot = center) {
            val pillW = w * 0.84f
            val pillH = h * 0.36f
            val left = (w - pillW) / 2f
            val top = (h - pillH) / 2f
            drawRoundRect(
                color = Color(0xFF7FA6E8),
                topLeft = Offset(left, top),
                size = Size(pillW, pillH),
                cornerRadius = CornerRadius(pillH / 2f, pillH / 2f),
            )
            val dotCount = 7
            val dotRadius = pillH * 0.16f
            val step = (pillW - pillH) / (dotCount - 1)
            for (i in 0 until dotCount) {
                drawCircle(
                    color = Color(0xFF1D4ED8),
                    radius = dotRadius,
                    center = Offset(left + pillH / 2f + step * i, center.y),
                )
            }
        }
    }
}

@Composable
private fun <T> SingleChoiceDialog(
    title: String,
    options: List<Pair<T, String>>,
    selected: T,
    onSelect: (T) -> Unit,
    onDismiss: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = c.surfaceElevated,
        title = { Text(title, color = c.textPrimary, fontWeight = FontWeight.Bold) },
        text = {
            Column {
                options.forEach { (value, label) ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .clickable { onSelect(value) }
                            .padding(vertical = 8.dp, horizontal = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        RadioButton(
                            selected = value == selected,
                            onClick = { onSelect(value) },
                            colors = RadioButtonDefaults.colors(selectedColor = c.accent),
                        )
                        Text(text = label, color = c.textPrimary, fontSize = 15.sp)
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text(s.cancel, color = c.textSecondary)
            }
        },
    )
}

/**
 * Audit M-AN-3: step-up authentication before a vault export. The user proves they are
 * present again with the master password, the vault PIN, or biometrics. Verification
 * re-uses the normal unlock paths (so master-password attempts also count towards the
 * H-AN-4 lockout). The dialog also warns that even the ENCRYPTED export file can be
 * brute-forced offline with the master password — it is a backup, not a safe file to share.
 */
@Composable
private fun StepUpAuthDialog(
    repository: VaultRepository,
    activity: FragmentActivity?,
    isEncryptedExport: Boolean,
    onVerified: () -> Unit,
    onDismiss: () -> Unit,
) {
    val c = LocalOpenVaultColors.current
    val s = LocalStrings.current
    val scope = rememberCoroutineScope()
    val settings by repository.preferences.settings.collectAsState()
    val account by repository.preferences.account.collectAsState()

    var password by remember { mutableStateOf("") }
    var pin by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    fun fail(message: String?) {
        busy = false
        error = message ?: if (s.isVi) "Xác thực thất bại." else "Verification failed."
    }

    AlertDialog(
        onDismissRequest = { if (!busy) onDismiss() },
        containerColor = c.surfaceElevated,
        title = {
            Text(
                if (s.isVi) "Xác thực trước khi xuất kho" else "Verify before exporting",
                color = c.textPrimary,
                fontWeight = FontWeight.Bold,
            )
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    if (isEncryptedExport) {
                        if (s.isVi) {
                            "Xuất toàn bộ kho (bản mã hóa). Hãy xác thực lại để tiếp tục. Lưu ý: file này vẫn có thể bị đoán mật khẩu chính ngoại tuyến — đừng chia sẻ nó."
                        } else {
                            "Export the whole vault (encrypted backup). Verify again to continue. Note: this file can still be brute-forced offline with the master password — never share it."
                        }
                    } else {
                        if (s.isVi) {
                            "Xuất toàn bộ kho DƯỚI DẠNG PLAINTEXT — gồm mật khẩu, mã 2FA và khóa passkey. Hãy xác thực lại để tiếp tục."
                        } else {
                            "Export the whole vault as PLAINTEXT — including passwords, 2FA codes and passkey private keys. Verify again to continue."
                        }
                    },
                    color = c.textSecondary,
                    fontSize = 13.5.sp,
                    lineHeight = 19.sp,
                )
                OutlinedTextField(
                    value = password,
                    onValueChange = { password = it; error = null },
                    label = { Text(s.masterPassword) },
                    singleLine = true,
                    visualTransformation = PasswordVisualTransformation(),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth(),
                )
                Button(
                    enabled = !busy && password.isNotEmpty(),
                    onClick = {
                        busy = true
                        scope.launch {
                            val outcome = repository.unlockWithMasterPassword(password)
                            if (outcome.success) {
                                busy = false
                                onVerified()
                            } else {
                                fail(outcome.errorMessage)
                            }
                        }
                    },
                    shape = RoundedCornerShape(10.dp),
                ) {
                    Text(if (s.isVi) "Xác nhận bằng mật khẩu chính" else "Confirm with master password")
                }
                if (settings.pinEnabled) {
                    OutlinedTextField(
                        value = pin,
                        onValueChange = { pin = it.filter { ch -> ch.isDigit() }.take(12); error = null },
                        label = { Text(if (s.isVi) "Hoặc mã PIN" else "Or PIN") },
                        singleLine = true,
                        visualTransformation = PasswordVisualTransformation(),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Button(
                        enabled = !busy && pin.isNotEmpty(),
                        onClick = {
                            busy = true
                            scope.launch {
                                val outcome = repository.unlockWithPin(pin)
                                if (outcome.success) {
                                    busy = false
                                    onVerified()
                                } else {
                                    fail(outcome.errorMessage)
                                }
                            }
                        },
                        shape = RoundedCornerShape(10.dp),
                    ) {
                        Text(if (s.isVi) "Xác nhận bằng mã PIN" else "Confirm with PIN")
                    }
                }
                if (settings.biometricEnabled && activity != null) {
                    Button(
                        enabled = !busy,
                        onClick = {
                            val host = activity
                            val blob = repository.preferences.getBiometricBlob()
                            if (blob == null) {
                                error = if (s.isVi) "Chưa bật vân tay." else "Biometrics not enabled."
                                return@Button
                            }
                            val cipher = runCatching {
                                BiometricKeyManager.createBiometricDecryptCipher(blob)
                            }.getOrElse {
                                repository.disableBiometric()
                                error = if (s.isVi) {
                                    "Khóa sinh trắc học đã thay đổi. Hãy dùng mật khẩu chính."
                                } else {
                                    "Biometric key changed. Use your master password."
                                }
                                return@Button
                            }
                            busy = true
                            BiometricKeyManager.showBiometricPrompt(
                                activity = host,
                                title = if (s.isVi) "Xác thực xuất kho" else "Verify export",
                                subtitle = account.email,
                                cipher = cipher,
                                onSuccess = { authed ->
                                    if (repository.unlockWithBiometricCipher(authed)) {
                                        busy = false
                                        onVerified()
                                    } else {
                                        fail(
                                            if (s.isVi) "Không thể giải mã bằng sinh trắc học."
                                            else "Could not decrypt with biometrics.",
                                        )
                                    }
                                },
                                onError = { msg -> fail(msg) },
                            )
                        },
                        shape = RoundedCornerShape(10.dp),
                    ) {
                        Text(if (s.isVi) "Xác nhận bằng vân tay" else "Confirm with biometrics")
                    }
                }
                if (error != null) Text(error!!, color = c.danger, fontSize = 12.5.sp)
            }
        },
        confirmButton = {},
        dismissButton = {
            TextButton(enabled = !busy, onClick = onDismiss) {
                Text(s.cancel, color = c.textSecondary)
            }
        },
    )
}
