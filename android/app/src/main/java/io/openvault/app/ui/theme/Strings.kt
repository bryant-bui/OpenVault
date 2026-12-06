package io.openvault.app.ui.theme

import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import io.openvault.app.core.security.AppLanguage
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

@Immutable
interface AppStrings {
    val isVi: Boolean
    // Bottom Bar & Rail
    val tabHome: String
    val tabVaultPlus: String
    val tabItems: String
    val tabWatchtower: String
    val tabSecurityShort: String
    // Common actions
    val newItem: String
    val save: String
    val cancel: String
    val close: String
    val back: String
    val edit: String
    val delete: String
    val restore: String
    val copy: String
    val select: String
    val done: String
    val searchInVault: String
    val searchShort: String
    val searchAllItems: String
    val searchInPrefix: String
    val searchAlerts: String
    val noMatchingItems: String
    // Account menu
    val syncNow: String
    val syncing: String
    val passwordGenerator: String
    val scanQr2fa: String
    val settings: String
    val lockVault: String
    // Home screen & Customize
    val greetingHello: String
    val summaryCard: String
    val weakAndReusedLabel: String
    val weakShort: String
    val reusedShort: String
    val twoFaAndPasskeysLabel: String
    val passkeysShort: String
    val matchingResultsSuffix: String
    val profile: String
    val profileSubtitle: String
    val favorites: String
    val recentlyCreated: String
    val frequentlyUsed: String
    val pinned2fa: String
    val customize: String
    val customizeHomeTitle: String
    val customizeHomeSubtitle: String
    val emptyHomeHint: String
    // Onboarding & Auth
    val getStarted: String
    val nextStep: String
    val alreadyHaveAccount: String
    val signInAction: String
    val createAccountAction: String
    val signUpAction: String
    val createNewAccountCta: String
    // Profile screen
    val profileHeroTitle: String
    val profileHeroDesc: String
    val personalDetailsTitle: String
    val personalDetailsDesc: String
    val defaultIdentity: String
    val paymentDetailsTitle: String
    val paymentDetailsDesc: String
    val defaultPayment: String
    val profileFooterTitle: String
    val createIdentity: String
    val createCard: String
    val clearSelection: String
    val changeAvatar: String
    val removeAvatar: String
    // Items screen
    val itemsAndFoldersTitle: String
    val allItems: String
    val categories: String
    val vaultsAndFolders: String
    val logins: String
    val twoFactorCodes: String
    val creditCards: String
    val secureNotes: String
    val identities: String
    val personalVault: String
    val newFolder: String
    val createFolderTitle: String
    val folderNameLabel: String
    val create: String
    val recentlyDeleted: String
    val emptyFolderPrefix: String
    // Watchtower
    val ratingFantastic: String
    val ratingVeryGood: String
    val ratingGood: String
    val ratingNeedsWork: String
    val rescanAndSync: String
    val watchtowerSummary: String
    val overallPasswordStrength: String
    val strongSuffix: String
    val weakPasswords: String
    val weakPasswordsSub: String
    val reusedPasswords: String
    val reusedPasswordsSub: String
    val missing2fa: String
    val missing2faSub: String
    val noIssuesFound: String
    // Item Detail & Editor
    val itemDetailTitle: String
    val editing: String
    val createPrefix: String
    val titlePlaceholder: String
    val username: String
    val password: String
    val oneTimePassword: String
    val website: String
    val addAnotherWebsite: String
    val addMore: String
    val notes: String
    val notesPlaceholder: String
    val pinToFavorites: String
    val passkeys: String
    val removePasskeyTitle: String
    val removePasskeyDesc: String
    val remove: String
    val trashBadge: String
    val largeType: String
    val moveToTrash: String
    val deletePermanently: String
    val deleteConfirmTrashTitle: String
    val deleteConfirmPermTitle: String
    val deleteConfirmTrashMsg: String
    val deleteConfirmPermMsg: String
    val lastEditedPrefix: String
    val addedPrefix: String
    val identificationHeader: String
    val chooseIconImage: String
    val resetIconDefault: String
    val fieldTitlePlaceholder: String
    val fieldValuePlaceholder: String
    // Add More menu items
    val addSecQuestion: String
    val addSecQuestionSub: String
    val addText: String
    val addUrl: String
    val addEmail: String
    val addAddress: String
    val addDate: String
    val addOtp: String
    val addPassword: String
    val addPhone: String
    // Settings hierarchy
    val settingsAccounts: String
    val settingsGeneral: String
    val settingsSecurity: String
    val settingsPrivacy: String
    val settingsAutofill: String
    val settingsBackup: String
    val settingsAdvanced: String
    val settingsAbout: String
    val sectionUnlock: String
    val sectionAutoLock: String
    val sectionClipboard: String
    val sectionWatchtower: String
    val sectionAppearance: String
    val unlockBiometrics: String
    val customFingerprintPopup: String
    val customFingerprintPopupSub: String
    val fingerprintPromptHint: String
    val fingerprintNotRecognized: String
    val fingerprintVerified: String
    val unlockWithPin: String
    val pinAttemptLimit: String
    val autoLockOnExit: String
    val clearClipboard: String
    val clearClipboardNote: String
    val clearClipboardOff: String
    val clipboardNotifications: String
    val clipboardNotificationsSub: String
    val clipboardNotificationsPermHint: String
    val themeLabel: String
    val prefillUsername: String
    val leftHandedAddButton: String
    val leftHandedAddButtonSub: String
    val showWebsiteIcons: String
    val showWebsiteIconsSub: String
    val wtWeakToggle: String
    val wtReusedToggle: String
    val wt2faToggle: String
    val autofillGuideTitle: String
    val autofillGuideDesc: String
    val autofillGuideToSetUp: String
    val autofillStep1: String
    val autofillStep2: String
    val autofillStep3: String
    val openSettings: String
    val passkeyProviderTitle: String
    val passkeyProviderSub: String
    val passkeyUnsupported: String
    val language: String
    val allowScreenshots: String
    val allowScreenshotsSub: String
    val r2BackupTitle: String
    val r2BackupSub: String
    val backupNow: String
    val backingUp: String
    val viewHistory: String
    val signOut: String
    val signOutConfirmTitle: String
    val signOutConfirmMsg: String
    val never: String
    val autoLockImmediately: String
    val minutesSuffix: String
    val secondsSuffix: String
    val attemptsSuffix: String
    // New Item Sheet & Generator & Unlock
    val addItemsTitle: String
    val whatToAddPlaceholder: String
    val unlockTitle: String
    val enterPinPrefix: String
    val unlocking: String
    val useMasterPassword: String
    val usePin: String
    val masterPassword: String
    val unlockButton: String
    val unlockWithBiometricsCta: String
    val twoPaneHintPrefix: String
    val twoPaneEmptyHint: String
    // Split Note Categories
    val categorySoftware: String
    val categoryNotes: String
    val categoryPassport: String
    val categoryIdCard: String
    val categoryApiCredential: String
    val categoryDatabase: String
    val categoryServer: String
    val categorySshKey: String
    val categoryWifi: String
    val categoryBankAccount: String
    val categoryCryptoWallet: String
    val categoryDriverLicense: String
    val categoryMedicalRecord: String
    val categoryMembership: String
    val categoryRewardProgram: String
    val categorySsn: String
    val newItemCustomSection: String
    val newItemStartFromScratch: String
    val newItemGroupTechnology: String
    val newItemGroupFinance: String
    val newItemGroupPersonal: String
    // Recovery Codes
    val addRecoveryCodes: String
    val addRecoveryCodesSub: String
    val recoveryCodesTitle: String
    val pasteAll: String
    val clearAll: String
    val copyAll: String
    val showCodes: String
    val hideCodes: String
    // Customize & Generic Identity Placeholders
    val resetDefault: String
    val firstNamePlaceholder: String
    val lastNamePlaceholder: String
    val phonePlaceholder: String
    val cityPlaceholder: String
    val countryPlaceholder: String
    // Import / Export
    val importExportTitle: String
    val importVaultBtn: String
    val importVaultSub: String
    val exportEncryptedBtn: String
    val exportEncryptedSub: String
    val exportPlaintextBtn: String
    val exportPlaintextSub: String
    val exportPlaintextWarnTitle: String
    val exportPlaintextWarnMsg: String
    // Vault+ (Personal Safe)
    val vaultPlusSubtitle: String
    val vaultPlusSetupTitle: String
    val vaultPlusSetupDesc: String
    val vaultPlusPinLabel: String
    val vaultPlusPinConfirmLabel: String
    val vaultPlusEnableBioToggle: String
    val vaultPlusAntiScreenshotTitle: String
    val vaultPlusAntiScreenshotDesc: String
    val vaultPlusLockOnExitTitle: String
    val vaultPlusLockOnExitDesc: String
    val vaultPlusCreateAction: String
    val vaultPlusStartSetupCta: String
    val vaultPlusRecoveryTitle: String
    val vaultPlusRecoveryDesc: String
    val vaultPlusRecoverySavedCheck: String
    val vaultPlusSaveRecoveryFile: String
    val vaultPlusFinishSetup: String
    val vaultPlusLockedTitle: String
    val vaultPlusEnterPinPrompt: String
    val vaultPlusCooldownTitle: String
    val vaultPlusRecoveryRequiredTitle: String
    val vaultPlusRecoveryRequiredDesc: String
    val vaultPlusBiometricSetupTitle: String
    val vaultPlusBiometricSetupDesc: String
    val vaultPlusInitWithBiometricCta: String
    val vaultPlusBiometricRequiredNotice: String
    val vaultPlusEnterMasterPrompt: String
    val vaultPlusUnlockWithFingerprint: String
    val vaultPlusRecoverCta: String
    val vaultPlusWipeCta: String
    val vaultPlusLockNow: String
    val vaultPlusAddDocument: String
    val vaultPlusChooseFile: String
    val vaultPlusChoosePdf: String
    val vaultPlusChoosePhoto: String
    val vaultPlusTakePhoto: String
    val vaultPlusEmptyTitle: String
    val vaultPlusEmptyHint: String
    val vaultPlusExportWarnTitle: String
    val vaultPlusExportWarnMsg: String
}

object EnglishStrings : AppStrings {
    override val isVi = false
    override val tabHome = "Home"
    override val tabVaultPlus = "Vault+"
    override val tabItems = "Items"
    override val tabWatchtower = "Watchtower"
    override val tabSecurityShort = "Security"
    override val newItem = "New Item"
    override val save = "Save"
    override val cancel = "Cancel"
    override val close = "Close"
    override val back = "Back"
    override val edit = "Edit"
    override val delete = "Delete"
    override val restore = "Restore"
    override val copy = "Copy"
    override val select = "Select"
    override val done = "Done"
    override val searchInVault = "Search In OpenVault"
    override val searchShort = "Search..."
    override val searchAllItems = "Search All Items"
    override val searchInPrefix = "Search In "
    override val searchAlerts = "Search Security Alerts"
    override val noMatchingItems = "No Items Matching"
    override val syncNow = "Sync"
    override val syncing = "Syncing…"
    override val passwordGenerator = "Password Generator"
    override val scanQr2fa = "Scan QR Code…"
    override val settings = "Settings…"
    override val lockVault = "Lock"
    override val greetingHello = "Hello,"
    override val summaryCard = "Summary Card"
    override val weakAndReusedLabel = "Weak & Reused"
    override val weakShort = "weak"
    override val reusedShort = "reused"
    override val twoFaAndPasskeysLabel = "2FA & Passkeys"
    override val passkeysShort = "Passkeys"
    override val matchingResultsSuffix = "matching results"
    override val profile = "Profile"
    override val profileSubtitle = "Set Default Details Now, Save Time Later"
    override val favorites = "Favorites"
    override val recentlyCreated = "Recently Created"
    override val frequentlyUsed = "Frequently Used"
    override val pinned2fa = "Pinned 2FA Codes"
    override val customize = "Customize"
    override val customizeHomeTitle = "Customize Home Screen"
    override val customizeHomeSubtitle = "Hold And Drag Rows To Reorder Your Home Layout"
    override val emptyHomeHint = "No Items Yet. Tap \"+ New Item\" To Add Your First Login."
    override val getStarted = "Get Started"
    override val nextStep = "Next"
    override val alreadyHaveAccount = "Already have an account?"
    override val signInAction = "Sign in"
    override val createAccountAction = "Create account"
    override val signUpAction = "Sign up"
    override val createNewAccountCta = "Create new account"
    override val profileHeroTitle = "Set Details Now, Save Time Later"
    override val profileHeroDesc = "Fast Track Filling Forms Using OpenVault For Your Personal And Payment Details."
    override val personalDetailsTitle = "Set Your Personal Details"
    override val personalDetailsDesc = "Add Your Name, Address, Phone Numbers, And More To Fill Forms Faster."
    override val defaultIdentity = "Default Identity"
    override val paymentDetailsTitle = "Set Your Payment Details"
    override val paymentDetailsDesc = "Experience Smoother Checkouts By Adding Your Primary Payment Card Now."
    override val defaultPayment = "Default Payment"
    override val profileFooterTitle = "Set Up Your Profile In OpenVault To Autofill Forms Faster"
    override val createIdentity = "Create New Identity"
    override val createCard = "Create New Payment Card"
    override val clearSelection = "Clear Selection"
    override val changeAvatar = "Change Photo"
    override val removeAvatar = "Remove Photo"
    override val itemsAndFoldersTitle = "Items & Folders"
    override val allItems = "All Items"
    override val categories = "Categories"
    override val vaultsAndFolders = "Vaults & Folders"
    override val logins = "Logins"
    override val twoFactorCodes = "One-Time Passwords"
    override val creditCards = "Credit Cards"
    override val secureNotes = "Secure Notes"
    override val identities = "Identities"
    override val personalVault = "Personal"
    override val newFolder = "New Folder"
    override val createFolderTitle = "Create New Folder"
    override val folderNameLabel = "Folder Name (E2EE)"
    override val create = "Create"
    override val recentlyDeleted = "Recently Deleted"
    override val emptyFolderPrefix = "No Items In"
    override val ratingFantastic = "FANTASTIC"
    override val ratingVeryGood = "VERY GOOD"
    override val ratingGood = "GOOD"
    override val ratingNeedsWork = "NEEDS ATTENTION"
    override val rescanAndSync = "Sync & Rescan"
    override val watchtowerSummary = "Security Score Analyzed Locally On-Device Across %d Login Items. Fix Flagged Issues Below To Boost Your Score."
    override val overallPasswordStrength = "Overall Password Strength"
    override val strongSuffix = "% Strong"
    override val weakPasswords = "Weak Passwords"
    override val weakPasswordsSub = "Switch To A Random Password Of At Least 16 Characters"
    override val reusedPasswords = "Reused Passwords"
    override val reusedPasswordsSub = "Avoid Reusing The Same Password Across Services"
    override val missing2fa = "Two-Factor Authentication"
    override val missing2faSub = "Enable 2FA (TOTP) To Protect Accounts Even If Passwords Leak"
    override val noIssuesFound = "Great! No Issues Detected."
    override val itemDetailTitle = "Details"
    override val editing = "Editing"
    override val createPrefix = "New "
    override val titlePlaceholder = "Title (E.g. GitHub, Adobe…)"
    override val username = "Username"
    override val password = "Password"
    override val oneTimePassword = "One-Time Password"
    override val website = "Website"
    override val addAnotherWebsite = "Add Another Website"
    override val addMore = "Add More"
    override val notes = "Notes"
    override val notesPlaceholder = "Add Secure Notes…"
    override val pinToFavorites = "Pin To Favorites"
    override val passkeys = "Passkeys"
    override val removePasskeyTitle = "Remove Passkey?"
    override val removePasskeyDesc = "This Passkey Will Be Permanently Removed When You Tap Save. Make Sure You Have Another Way To Sign In."
    override val remove = "Remove"
    override val trashBadge = "Trash"
    override val largeType = "Show In Large Type"
    override val moveToTrash = "Move To Trash"
    override val deletePermanently = "Delete Permanently"
    override val deleteConfirmTrashTitle = "Move To Trash?"
    override val deleteConfirmPermTitle = "Delete Permanently?"
    override val deleteConfirmTrashMsg = "Will Be Moved To Recently Deleted And Can Be Restored."
    override val deleteConfirmPermMsg = "Will Be Permanently Deleted From Cloudflare D1."
    override val lastEditedPrefix = "Last Edited "
    override val addedPrefix = "Added "
    override val identificationHeader = "IDENTIFICATION"
    override val chooseIconImage = "Choose Photo From Gallery"
    override val resetIconDefault = "Use Website Icon / Default"
    override val fieldTitlePlaceholder = "Field Label"
    override val fieldValuePlaceholder = "Enter Value"
    override val addSecQuestion = "Security Questions"
    override val addSecQuestionSub = "Generate Unique Answers For Extra Security"
    override val addText = "Text"
    override val addUrl = "URL"
    override val addEmail = "Email"
    override val addAddress = "Address"
    override val addDate = "Date"
    override val addOtp = "One-Time Password"
    override val addPassword = "Password"
    override val addPhone = "Phone"
    override val settingsAccounts = "Accounts"
    override val settingsGeneral = "General"
    override val settingsSecurity = "Security"
    override val settingsPrivacy = "Privacy"
    override val settingsAutofill = "Autofill"
    override val settingsBackup = "Backup & Import/Export"
    override val settingsAdvanced = "Advanced"
    override val settingsAbout = "About"
    override val sectionUnlock = "UNLOCK"
    override val sectionAutoLock = "AUTO-LOCK"
    override val sectionClipboard = "CLIPBOARD"
    override val sectionWatchtower = "WATCHTOWER"
    override val sectionAppearance = "APPEARANCE"
    override val unlockBiometrics = "Unlock Using Biometrics"
    override val customFingerprintPopup = "Custom Fingerprint Popup"
    override val customFingerprintPopupSub = "Use OpenVault's custom popup (best on side/rear fingerprint sensors; turn off if overlapped on under-display sensors)"
    override val fingerprintPromptHint = "Scan your fingerprint to continue"
    override val fingerprintNotRecognized = "Fingerprint not recognized. Try again."
    override val fingerprintVerified = "Verified"
    override val unlockWithPin = "Unlock With 6-Digit PIN"
    override val pinAttemptLimit = "Wipe PIN After Failed Attempts"
    override val autoLockOnExit = "Auto-Lock On Exit"
    override val clearClipboard = "Clear Clipboard"
    override val clearClipboardNote = "Remove Copied Secrets After %d Seconds."
    override val clearClipboardOff = "Copied Items Will Not Be Cleared Automatically."
    override val clipboardNotifications = "Clipboard Notifications"
    override val clipboardNotificationsSub = "Show countdown alert and quick clear action when copying TOTP, Password, or Recovery Key."
    override val clipboardNotificationsPermHint = "Notification permission not granted — tap to allow."
    override val themeLabel = "Theme"
    override val prefillUsername = "Prefill Username When Creating A New Login"
    override val leftHandedAddButton = "Left-Handed Mode (+ On Left)"
    override val leftHandedAddButtonSub = "Move the '+' button and quick-action radial menu to the left side of the navigation bar."
    override val showWebsiteIcons = "Show Website Icons"
    override val showWebsiteIconsSub = "Fetch Favicons For Saved Websites And Cache Locally."
    override val wtWeakToggle = "Check Weak Passwords"
    override val wtReusedToggle = "Check Reused Passwords"
    override val wt2faToggle = "Check For Two-Factor Authentication"
    override val autofillGuideTitle = "Set Up AutoFill"
    override val autofillGuideDesc = "OpenVault Works Best When You Let It Automatically Fill Your Stored Info In Apps And On The Web."
    override val autofillGuideToSetUp = "To Set It Up On Your Device:"
    override val autofillStep1 = "Tap The Open Settings Button Below"
    override val autofillStep2 = "Select OpenVault From The List Of Autofill Services"
    override val autofillStep3 = "Tap Back To Return To OpenVault"
    override val openSettings = "Open Settings"
    override val passkeyProviderTitle = "Passkey Provider (Android 14+)"
    override val passkeyProviderSub = "Enable OpenVault Under Passwords, Passkeys & Autofill"
    override val passkeyUnsupported = "Passkey Provider Requires Android 14 Or Higher."
    override val language = "Language"
    override val allowScreenshots = "Allow Screenshots"
    override val allowScreenshotsSub = "OpenVault Will Be Visible When Switching Between Recent Apps And To Screenshot Tools."
    override val r2BackupTitle = "Cloudflare R2 Encrypted Backup"
    override val r2BackupSub = "Automated Daily Zero-Knowledge Snapshot At 03:00 UTC"
    override val backupNow = "Back Up Now"
    override val backingUp = "Backing Up…"
    override val viewHistory = "History"
    override val signOut = "Sign Out Of This Device"
    override val signOutConfirmTitle = "Sign Out Of OpenVault?"
    override val signOutConfirmMsg = "Local Encrypted Cache, PIN, And Biometric Keys On This Device Will Be Wiped."
    override val never = "Never"
    override val autoLockImmediately = "Immediately on exit"
    override val minutesSuffix = "Minutes"
    override val secondsSuffix = "Seconds"
    override val attemptsSuffix = "Attempts"
    override val addItemsTitle = "Add Items"
    override val whatToAddPlaceholder = "What Would You Like To Add?"
    override val unlockTitle = "Unlock OpenVault"
    override val enterPinPrefix = "Enter PIN"
    override val unlocking = "Unlocking…"
    override val useMasterPassword = "Use Master Password"
    override val usePin = "Use PIN"
    override val masterPassword = "Master Password"
    override val unlockButton = "Unlock"
    override val unlockWithBiometricsCta = "Unlock With Biometrics"
    override val twoPaneHintPrefix = "Select An Item On The Left To View Details"
    override val twoPaneEmptyHint = "Your Vault Is Empty. Create Your First Item Or Generate A Strong Password."
    override val categorySoftware = "Software"
    override val categoryNotes = "Notes"
    override val categoryPassport = "Passport"
    override val categoryIdCard = "ID Card"
    override val categoryApiCredential = "API Credential"
    override val categoryDatabase = "Database"
    override val categoryServer = "Server"
    override val categorySshKey = "SSH Key"
    override val categoryWifi = "WiFi Network"
    override val categoryBankAccount = "Bank Account"
    override val categoryCryptoWallet = "Crypto Wallet"
    override val categoryDriverLicense = "Driver License"
    override val categoryMedicalRecord = "Medical Record"
    override val categoryMembership = "Membership"
    override val categoryRewardProgram = "Reward Program"
    override val categorySsn = "Social Security Number"
    override val newItemCustomSection = "Custom item"
    override val newItemStartFromScratch = "Start from scratch"
    override val newItemGroupTechnology = "Technology"
    override val newItemGroupFinance = "Finance"
    override val newItemGroupPersonal = "Personal"
    override val addRecoveryCodes = "Recovery Codes"
    override val addRecoveryCodesSub = "Smart Backup Codes With Auto-Paste (>10 Supported)"
    override val recoveryCodesTitle = "Recovery Codes"
    override val pasteAll = "Paste"
    override val clearAll = "Clear"
    override val copyAll = "Copy All"
    override val showCodes = "Show"
    override val hideCodes = "Hide"
    override val resetDefault = "Reset To Default"
    override val firstNamePlaceholder = "First Name"
    override val lastNamePlaceholder = "Last Name"
    override val phonePlaceholder = "Phone Number"
    override val cityPlaceholder = "City"
    override val countryPlaceholder = "Country"
    override val importExportTitle = "Import & Export Vault"
    override val importVaultBtn = "Import Vault"
    override val importVaultSub = "Supports Bitwarden JSON & Proton Pass (ZIP, JSON, CSV)"
    override val exportEncryptedBtn = "Export Encrypted JSON"
    override val exportEncryptedSub = "Recommended OpenVault Zero-Knowledge Backup"
    override val exportPlaintextBtn = "Export Bitwarden JSON (Plaintext)"
    override val exportPlaintextSub = "Unencrypted Standard JSON For Migration"
    override val exportPlaintextWarnTitle = "Export Unencrypted Vault?"
    override val exportPlaintextWarnMsg = "This File Will Contain All Passwords And Notes In Plaintext. Store It Safely And Delete It After Importing."
    override val vaultPlusSubtitle = "Zero-Knowledge Encrypted Personal Safe"
    override val vaultPlusSetupTitle = "Set Up Vault+"
    override val vaultPlusSetupDesc = "Store sensitive IDs, passports, driver's licenses, medical PDFs, and photos (max 5 MB each) in an isolated Zero-Knowledge safe."
    override val vaultPlusPinLabel = "Create 6-Digit Vault+ PIN"
    override val vaultPlusPinConfirmLabel = "Confirm 6-Digit PIN"
    override val vaultPlusEnableBioToggle = "Biometric Unlock"
    override val vaultPlusAntiScreenshotTitle = "Screenshot Protection"
    override val vaultPlusAntiScreenshotDesc = "Block screenshots, screen recording, and hide Vault+ in recents"
    override val vaultPlusLockOnExitTitle = "Lock immediately on exit"
    override val vaultPlusLockOnExitDesc = "Lock Vault+ instantly whenever you leave OpenVault"
    override val vaultPlusCreateAction = "Create Vault+"
    override val vaultPlusStartSetupCta = "Set Up Now"
    override val vaultPlusRecoveryTitle = "Save Your Recovery Key"
    override val vaultPlusRecoveryDesc = "Vault+ uses an independent key. If you ever lose biometric access or need emergency recovery, this Recovery Key is the ONLY way to restore your files."
    override val vaultPlusRecoverySavedCheck = "I have saved this Recovery Key in a safe place"
    override val vaultPlusSaveRecoveryFile = "Save Recovery Kit (.txt)"
    override val vaultPlusFinishSetup = "Open Vault+"
    override val vaultPlusLockedTitle = "Vault+ Locked"
    override val vaultPlusEnterPinPrompt = "Tap Fingerprint or enter Master Password"
    override val vaultPlusCooldownTitle = "Cooldown Active (15 Min)"
    override val vaultPlusRecoveryRequiredTitle = "Vault+ Locked After 15 Failed Attempts"
    override val vaultPlusRecoveryRequiredDesc = "For your security, Vault+ unlock is disabled. Restore access with your Recovery Key or permanently wipe Vault+."
    override val vaultPlusBiometricSetupTitle = "Verify Fingerprint to Initialize Vault+"
    override val vaultPlusBiometricSetupDesc = "Vault+ binds its hardware encryption key to your fingerprint. Tap below to authenticate and create your safe."
    override val vaultPlusInitWithBiometricCta = "Authenticate Fingerprint & Initialize"
    override val vaultPlusBiometricRequiredNotice = "Biometrics (Fingerprint / Face) must be enrolled on your device before creating Vault+."
    override val vaultPlusEnterMasterPrompt = "Tap Fingerprint or enter Master Password"
    override val vaultPlusUnlockWithFingerprint = "Unlock Vault+ with Fingerprint"
    override val vaultPlusRecoverCta = "Recover With Recovery Key"
    override val vaultPlusWipeCta = "Wipe Vault+ Data"
    override val vaultPlusLockNow = "Lock Vault+"
    override val vaultPlusAddDocument = "Add Document"
    override val vaultPlusChooseFile = "Choose PDF or Image (<= 5 MB)"
    override val vaultPlusChoosePdf = "Choose PDF"
    override val vaultPlusChoosePhoto = "Choose Photo"
    override val vaultPlusTakePhoto = "Capture Document Photo"
    override val vaultPlusEmptyTitle = "Your Vault+ Is Empty"
    override val vaultPlusEmptyHint = "Add your ID card, passport, driver's license, medical records, or sensitive photos (up to 5 MB per file)."
    override val vaultPlusExportWarnTitle = "Export Unencrypted Copy?"
    override val vaultPlusExportWarnMsg = "The exported file will be saved in plaintext outside Vault+. Delete it once you no longer need it."
}

object VietnameseStrings : AppStrings {
    override val isVi = true
    override val tabHome = "Trang Chủ"
    override val tabVaultPlus = "Vault+"
    override val tabItems = "Các Mục"
    override val tabWatchtower = "Watchtower"
    override val tabSecurityShort = "Bảo Mật"
    override val newItem = "Mục Mới"
    override val save = "Lưu"
    override val cancel = "Hủy"
    override val close = "Đóng"
    override val back = "Quay Lại"
    override val edit = "Sửa"
    override val delete = "Xóa"
    override val restore = "Khôi Phục"
    override val copy = "Sao Chép"
    override val select = "Chọn"
    override val done = "Xong"
    override val searchInVault = "Tìm Trong OpenVault"
    override val searchShort = "Tìm Kiếm..."
    override val searchAllItems = "Tìm Tất Cả Các Mục"
    override val searchInPrefix = "Tìm Trong "
    override val searchAlerts = "Tìm Cảnh Báo Bảo Mật"
    override val noMatchingItems = "Không Tìm Thấy Mục Nào Khớp"
    override val syncNow = "Đồng Bộ"
    override val syncing = "Đang Đồng Bộ…"
    override val passwordGenerator = "Tạo Mật Khẩu"
    override val scanQr2fa = "Quét Mã QR 2FA…"
    override val settings = "Cài Đặt…"
    override val lockVault = "Khóa"
    override val greetingHello = "Xin Chào,"
    override val summaryCard = "Thẻ Tổng Quan"
    override val weakAndReusedLabel = "Yếu & Trùng"
    override val weakShort = "yếu"
    override val reusedShort = "trùng"
    override val twoFaAndPasskeysLabel = "2FA & Passkey"
    override val passkeysShort = "Passkey"
    override val matchingResultsSuffix = "kết quả khớp"
    override val profile = "Hồ Sơ"
    override val profileSubtitle = "Thiết Lập Mặc Định Ngay, Điền Nhanh Về Sau"
    override val favorites = "Yêu Thích"
    override val recentlyCreated = "Mới Tạo & Cập Nhật"
    override val frequentlyUsed = "Thường Dùng"
    override val pinned2fa = "Mã 2FA Đã Ghim"
    override val customize = "Tùy Chỉnh"
    override val customizeHomeTitle = "Tùy Chỉnh Trang Chủ"
    override val customizeHomeSubtitle = "Nhấn Giữ Và Kéo Thả Để Sắp Xếp Thứ Tự Trên Trang Chủ"
    override val emptyHomeHint = "Chưa Có Mục Nào. Nhấn \"+ Mục Mới\" Để Thêm Tài Khoản Đầu Tiên."
    override val getStarted = "Bắt đầu"
    override val nextStep = "Tiếp theo"
    override val alreadyHaveAccount = "Đã có tài khoản?"
    override val signInAction = "Đăng nhập"
    override val createAccountAction = "Tạo tài khoản"
    override val signUpAction = "Đăng ký"
    override val createNewAccountCta = "Tạo tài khoản mới"
    override val profileHeroTitle = "Thiết Lập Ngay, Tiết Kiệm Thời Gian"
    override val profileHeroDesc = "Tự Động Điền Nhanh Biểu Mẫu Cá Nhân Và Thanh Toán Với OpenVault."
    override val personalDetailsTitle = "Thông Tin Cá Nhân Mặc Định"
    override val personalDetailsDesc = "Thêm Họ Tên, Địa Chỉ, Số Điện Thoại Để Điền Biểu Mẫu Nhanh Hơn."
    override val defaultIdentity = "Danh Tính Mặc Định"
    override val paymentDetailsTitle = "Thông Tin Thanh Toán Mặc Định"
    override val paymentDetailsDesc = "Thanh Toán Mượt Mà Hơn Bằng Cách Chọn Thẻ Ngân Hàng Chính."
    override val defaultPayment = "Thẻ Thanh Toán Mặc Định"
    override val profileFooterTitle = "Thiết Lập Hồ Sơ OpenVault Để Tự Động Điền Biểu Mẫu Nhanh Hơn"
    override val createIdentity = "Tạo Danh Tính Mới"
    override val createCard = "Tạo Thẻ Thanh Toán Mới"
    override val clearSelection = "Bỏ Chọn"
    override val changeAvatar = "Đổi Ảnh Đại Diện"
    override val removeAvatar = "Xóa Ảnh"
    override val itemsAndFoldersTitle = "Mục & Thư Mục"
    override val allItems = "Tất Cả Các Mục"
    override val categories = "Danh Mục"
    override val vaultsAndFolders = "Kho & Thư Mục"
    override val logins = "Đăng Nhập"
    override val twoFactorCodes = "Mã Xác Thực 2FA"
    override val creditCards = "Thẻ Tín Dụng"
    override val secureNotes = "Ghi Chú Bảo Mật"
    override val identities = "Danh Tính"
    override val personalVault = "Cá Nhân"
    override val newFolder = "Thư Mục Mới"
    override val createFolderTitle = "Tạo Thư Mục Mới"
    override val folderNameLabel = "Tên Thư Mục (Mã Hóa E2EE)"
    override val create = "Tạo"
    override val recentlyDeleted = "Đã Xóa Gần Đây"
    override val emptyFolderPrefix = "Chưa Có Mục Nào Trong"
    override val ratingFantastic = "TUYỆT VỜI"
    override val ratingVeryGood = "RẤT TỐT"
    override val ratingGood = "KHÁ TỐT"
    override val ratingNeedsWork = "CẦN CẢI THIỆN"
    override val rescanAndSync = "Đồng Bộ & Quét Lại"
    override val watchtowerSummary = "Điểm Bảo Mật Phân Tích Cục Bộ Từ %d Tài Khoản Đăng Nhập. Xử Lý Cảnh Báo Bên Dưới Để Nâng Cao Điểm An Toàn."
    override val overallPasswordStrength = "Độ Mạnh Mật Khẩu Tổng Thể"
    override val strongSuffix = "% Mạnh"
    override val weakPasswords = "Mật Khẩu Yếu"
    override val weakPasswordsSub = "Nên Đổi Sang Mật Khẩu Ngẫu Nhiên Tối Thiểu 16 Ký Tự"
    override val reusedPasswords = "Mật Khẩu Dùng Lại"
    override val reusedPasswordsSub = "Tránh Dùng Chung Mật Khẩu Giữa Nhiều Dịch Vụ"
    override val missing2fa = "Chưa Bật Xác Thực 2FA"
    override val missing2faSub = "Bật 2FA (TOTP) Để Bảo Vệ Ngay Cả Khi Lộ Mật Khẩu"
    override val noIssuesFound = "Tuyệt Vời! Không Phát Hiện Vấn Đề Nào."
    override val itemDetailTitle = "Chi Tiết"
    override val editing = "Đang Sửa"
    override val createPrefix = "Tạo "
    override val titlePlaceholder = "Tiêu Đề (VD: GitHub, Adobe…)"
    override val username = "Tên Đăng Nhập"
    override val password = "Mật Khẩu"
    override val oneTimePassword = "Mã Xác Thực Một Lần"
    override val website = "Trang Web"
    override val addAnotherWebsite = "Thêm Trang Web Khác"
    override val addMore = "Thêm Trường"
    override val notes = "Ghi Chú"
    override val notesPlaceholder = "Thêm Ghi Chú Bảo Mật…"
    override val pinToFavorites = "Ghim Vào Yêu Thích"
    override val passkeys = "Khóa Truy Cập (Passkeys)"
    override val removePasskeyTitle = "Xóa Khóa Truy Cập?"
    override val removePasskeyDesc = "Passkey Này Sẽ Bị Xóa Vĩnh Viễn Khi Bạn Bấm Lưu. Hãy Đảm Bảo Bạn Vẫn Có Cách Đăng Nhập Khác."
    override val remove = "Xóa"
    override val trashBadge = "Thùng Rác"
    override val largeType = "Phóng To Mật Khẩu"
    override val moveToTrash = "Chuyển Vào Thùng Rác"
    override val deletePermanently = "Xóa Vĩnh Viễn"
    override val deleteConfirmTrashTitle = "Chuyển Vào Thùng Rác?"
    override val deleteConfirmPermTitle = "Xóa Vĩnh Viễn?"
    override val deleteConfirmTrashMsg = "Sẽ Chuyển Sang Đã Xóa Gần Đây Và Có Thể Khôi Phục."
    override val deleteConfirmPermMsg = "Sẽ Bị Xóa Vĩnh Viễn Khỏi Cloudflare D1."
    override val lastEditedPrefix = "Chỉnh Sửa Lần Cuối "
    override val addedPrefix = "Đã Thêm "
    override val identificationHeader = "THÔNG TIN ĐỊNH DANH"
    override val chooseIconImage = "Chọn Ảnh Từ Thư Viện"
    override val resetIconDefault = "Dùng Favicon Web / Mặc Định"
    override val fieldTitlePlaceholder = "Tên Trường"
    override val fieldValuePlaceholder = "Nhập Nội Dung"
    override val addSecQuestion = "Câu Hỏi Bảo Mật"
    override val addSecQuestionSub = "Tạo Câu Trả Lời Ngẫu Nhiên Tăng Độ Bảo Mật"
    override val addText = "Văn Bản (Text)"
    override val addUrl = "Đường Dẫn (URL)"
    override val addEmail = "Email"
    override val addAddress = "Địa Chỉ"
    override val addDate = "Ngày Tháng"
    override val addOtp = "Mã Xác Thực 2FA"
    override val addPassword = "Mật Khẩu Ẩn"
    override val addPhone = "Số Điện Thoại"
    override val settingsAccounts = "Tài Khoản"
    override val settingsGeneral = "Cài Đặt Chung"
    override val settingsSecurity = "Bảo Mật"
    override val settingsPrivacy = "Quyền Riêng Tư"
    override val settingsAutofill = "Tự Động Điền"
    override val settingsBackup = "Sao Lưu & Nhập/Xuất"
    override val settingsAdvanced = "Nâng Cao"
    override val settingsAbout = "Giới Thiệu"
    override val sectionUnlock = "MỞ KHÓA"
    override val sectionAutoLock = "TỰ ĐỘNG KHÓA"
    override val sectionClipboard = "BẢNG TẠM (CLIPBOARD)"
    override val sectionWatchtower = "WATCHTOWER"
    override val sectionAppearance = "GIAO DIỆN"
    override val unlockBiometrics = "Mở Khóa Bằng Sinh Trắc Học"
    override val customFingerprintPopup = "Popup Vân Tay Riêng"
    override val customFingerprintPopupSub = "Dùng popup vân tay thiết kế riêng của OpenVault (tối ưu cho cảm biến vân tay cạnh/lưng; tắt nếu bị chồng trên cảm biến dưới màn hình)"
    override val fingerprintPromptHint = "Vui lòng quét vân tay để tiếp tục"
    override val fingerprintNotRecognized = "Vân tay không khớp. Vui lòng thử lại."
    override val fingerprintVerified = "Xác thực thành công"
    override val unlockWithPin = "Mở Khóa Bằng Mã PIN 6 Số"
    override val pinAttemptLimit = "Xóa PIN Sau Số Lần Nhập Sai"
    override val autoLockOnExit = "Tự Khóa Khi Thoát Ứng Dụng"
    override val clearClipboard = "Tự Xóa Bảng Tạm"
    override val clearClipboardNote = "Tự Xóa Nội Dung Đã Sao Chép Sau %d Giây."
    override val clearClipboardOff = "Không Tự Động Xóa Bảng Tạm."
    override val clipboardNotifications = "Thông Báo Bộ Nhớ Tạm"
    override val clipboardNotificationsSub = "Hiển thị cảnh báo đếm ngược & nút xóa nhanh khi sao chép TOTP, Mật khẩu, Recovery Key."
    override val clipboardNotificationsPermHint = "Chưa cấp quyền thông báo — chạm để cấp quyền."
    override val themeLabel = "Chế Độ Màu"
    override val prefillUsername = "Tự Điền Sẵn Email Khi Tạo Tài Khoản Mới"
    override val leftHandedAddButton = "Chế Độ Thuận Tay Trái (Nút + Bên Trái)"
    override val leftHandedAddButtonSub = "Đưa nút '+' và vòng phím chức năng sang cạnh trái thanh điều hướng."
    override val showWebsiteIcons = "Hiển Thị Biểu Tượng Trang Web"
    override val showWebsiteIconsSub = "Tự Tải Favicon Cho Trang Web Và Lưu Bộ Nhớ Đệm Cục Bộ."
    override val wtWeakToggle = "Kiểm Tra Mật Khẩu Yếu"
    override val wtReusedToggle = "Kiểm Tra Mật Khẩu Dùng Lại"
    override val wt2faToggle = "Kiểm Tra Tài Khoản Chưa Bật 2FA"
    override val autofillGuideTitle = "Thiết Lập Tự Động Điền"
    override val autofillGuideDesc = "OpenVault Hoạt Động Tốt Nhất Khi Được Phép Tự Động Điền Thông Tin Trong Ứng Dụng Và Trình Duyệt."
    override val autofillGuideToSetUp = "Các Bước Thiết Lập Trên Thiết Bị:"
    override val autofillStep1 = "Nhấn Nút Mở Cài Đặt Bên Dưới"
    override val autofillStep2 = "Chọn OpenVault Trong Danh Sách Dịch Vụ Tự Động Điền"
    override val autofillStep3 = "Nhấn Quay Lại Để Trở Về OpenVault"
    override val openSettings = "Mở Cài Đặt"
    override val passkeyProviderTitle = "Nhà Cung Cấp Passkey (Android 14+)"
    override val passkeyProviderSub = "Bật OpenVault Trong Mật Khẩu, Mã Khóa Và Tự Động Điền"
    override val passkeyUnsupported = "Passkey Hệ Thống Yêu Cầu Android 14 Trở Lên."
    override val language = "Ngôn Ngữ"
    override val allowScreenshots = "Cho Phép Chụp Màn Hình"
    override val allowScreenshotsSub = "Nội Dung OpenVault Sẽ Hiển Thị Ở Màn Hình Đa Nhiệm Và Cho Phép Chụp Ảnh Màn Hình."
    override val r2BackupTitle = "Sao Lưu Mã Hóa Cloudflare R2"
    override val r2BackupSub = "Tự Động Chụp Bản Sao Lưu Zero-Knowledge Lúc 03:00 UTC Hằng Ngày"
    override val backupNow = "Sao Lưu Ngay"
    override val backingUp = "Đang Sao Lưu…"
    override val viewHistory = "Lịch Sử"
    override val signOut = "Đăng Xuất Khỏi Thiết Bị Này"
    override val signOutConfirmTitle = "Đăng Xuất Khỏi OpenVault?"
    override val signOutConfirmMsg = "Toàn Bộ Cache Cục Bộ, Mã PIN Và Khóa Vân Tay Trên Máy Này Sẽ Bị Xóa Sạch."
    override val never = "Không Bao Giờ"
    override val autoLockImmediately = "Ngay lập tức khi thoát ứng dụng"
    override val minutesSuffix = "Phút"
    override val secondsSuffix = "Giây"
    override val attemptsSuffix = "Lần"
    override val addItemsTitle = "Thêm Mục Mới"
    override val whatToAddPlaceholder = "Bạn Muốn Thêm Gì?"
    override val unlockTitle = "Mở Khóa OpenVault"
    override val enterPinPrefix = "Nhập Mã PIN"
    override val unlocking = "Đang Mở Khóa…"
    override val useMasterPassword = "Dùng Mật Khẩu Chính"
    override val usePin = "Dùng Mã PIN"
    override val masterPassword = "Mật Khẩu Chính"
    override val unlockButton = "Mở Khóa"
    override val unlockWithBiometricsCta = "Mở Nhanh Bằng Sinh Trắc Học"
    override val twoPaneHintPrefix = "Chọn Một Mục Bên Trái Để Xem Chi Tiết"
    override val twoPaneEmptyHint = "Kho Của Bạn Chưa Có Mục Nào. Tạo Mục Đầu Tiên Hoặc Tạo Mật Khẩu Mạnh Ngay."
    override val categorySoftware = "Phần Mềm"
    override val categoryNotes = "Ghi Chú"
    override val categoryPassport = "Passport"
    override val categoryIdCard = "ID Card"
    override val categoryApiCredential = "API Credential"
    override val categoryDatabase = "Cơ sở dữ liệu"
    override val categoryServer = "Máy chủ"
    override val categorySshKey = "Chìa khóa SSH"
    override val categoryWifi = "Mạng WiFi"
    override val categoryBankAccount = "Tài khoản ngân hàng"
    override val categoryCryptoWallet = "Ví tiền điện tử"
    override val categoryDriverLicense = "Bằng lái xe"
    override val categoryMedicalRecord = "Hồ sơ y tế"
    override val categoryMembership = "Thẻ thành viên"
    override val categoryRewardProgram = "Chương trình thưởng"
    override val categorySsn = "Số an sinh xã hội"
    override val newItemCustomSection = "Mục tùy chỉnh"
    override val newItemStartFromScratch = "Tạo từ đầu"
    override val newItemGroupTechnology = "Công nghệ"
    override val newItemGroupFinance = "Tài chính"
    override val newItemGroupPersonal = "Cá nhân"
    override val addRecoveryCodes = "Mã Khôi Phục"
    override val addRecoveryCodesSub = "Mã Dự Phòng 6+ Số, Dán Tự Động (>10 Mã)"
    override val recoveryCodesTitle = "Mã Khôi Phục"
    override val pasteAll = "Dán Mã"
    override val clearAll = "Xóa Hết"
    override val copyAll = "Sao Chép Tất Cả"
    override val showCodes = "Hiện Mã"
    override val hideCodes = "Ẩn Mã"
    override val resetDefault = "Khôi Phục Mặc Định"
    override val firstNamePlaceholder = "Tên"
    override val lastNamePlaceholder = "Họ"
    override val phonePlaceholder = "Số Điện Thoại"
    override val cityPlaceholder = "Thành Phố"
    override val countryPlaceholder = "Quốc Gia"
    override val importExportTitle = "Xuất & Nhập Dữ Liệu Kho"
    override val importVaultBtn = "Nhập Dữ Liệu (Import)"
    override val importVaultSub = "Hỗ Trợ Bitwarden JSON & Proton Pass (ZIP, JSON, CSV)"
    override val exportEncryptedBtn = "Xuất JSON Mã Hóa"
    override val exportEncryptedSub = "Khuyên Dùng — Bảo Vệ Bằng Khóa Mã Hóa OpenVault"
    override val exportPlaintextBtn = "Xuất Bitwarden JSON (Không Mã Hóa)"
    override val exportPlaintextSub = "JSON Chuẩn Để Di Chuyển Sang Trình Quản Lý Khác"
    override val exportPlaintextWarnTitle = "Xuất Dữ Liệu Không Mã Hóa?"
    override val exportPlaintextWarnMsg = "Tệp Này Sẽ Chứa Toàn Bộ Mật Khẩu Và Ghi Chú Dưới Dạng Văn Bản Rõ. Hãy Bảo Quản Cẩn Thận Và Xóa Ngay Sau Khi Nhập."
    override val vaultPlusSubtitle = "Két Cá Nhân Mã Hóa Zero-Knowledge Độc Lập"
    override val vaultPlusSetupTitle = "Thiết Lập Vault+"
    override val vaultPlusSetupDesc = "Lưu giữ CCCD, hộ chiếu, bằng lái xe, hồ sơ y tế, PDF và ảnh riêng tư (tối đa 5 MB/tệp) trong không gian mã hóa độc lập."
    override val vaultPlusPinLabel = "Tạo Mã PIN 6 Số Cho Vault+"
    override val vaultPlusPinConfirmLabel = "Xác Nhận Lại Mã PIN 6 Số"
    override val vaultPlusEnableBioToggle = "Mở khoá Sinh Trắc Học"
    override val vaultPlusAntiScreenshotTitle = "Chống chụp trộm màn hình"
    override val vaultPlusAntiScreenshotDesc = "Chặn chụp ảnh, quay màn hình và ẩn nội dung Vault+ trong đa nhiệm"
    override val vaultPlusLockOnExitTitle = "Khóa ngay khi thoát ứng dụng"
    override val vaultPlusLockOnExitDesc = "Tự khóa Vault+ ngay lập tức khi bạn rời khỏi ứng dụng"
    override val vaultPlusCreateAction = "Khởi Tạo Vault+"
    override val vaultPlusStartSetupCta = "Khởi tạo ngay"
    override val vaultPlusRecoveryTitle = "Lưu Ngay Mã Khôi Phục (Recovery Key)"
    override val vaultPlusRecoveryDesc = "Vault+ dùng khóa mật mã độc lập. Đây là CÁCH DUY NHẤT để khôi phục lại giấy tờ của bạn khi cần khôi phục khẩn cấp."
    override val vaultPlusRecoverySavedCheck = "Tôi xác nhận đã lưu giữ Recovery Key ở nơi an toàn"
    override val vaultPlusSaveRecoveryFile = "Lưu Tệp Khôi Phục (.txt)"
    override val vaultPlusFinishSetup = "Vào Vault+"
    override val vaultPlusLockedTitle = "Vault+ Đang Khóa"
    override val vaultPlusEnterPinPrompt = "Chạm vân tay hoặc nhập Mật khẩu chính"
    override val vaultPlusCooldownTitle = "Đang Tạm Khóa 15 Phút"
    override val vaultPlusRecoveryRequiredTitle = "Đã Khóa Sau 15 Lần Thử Sai"
    override val vaultPlusRecoveryRequiredDesc = "Vì an toàn dữ liệu, mở khóa tạm thời bị vô hiệu hóa. Hãy dùng Recovery Key để khôi phục hoặc xóa toàn bộ dữ liệu Vault+."
    override val vaultPlusBiometricSetupTitle = "Xác Thực Vân Tay Để Khởi Tạo Vault+"
    override val vaultPlusBiometricSetupDesc = "Vault+ gắn khóa bảo vệ phần cứng với dấu vân tay của bạn. Nhấn nút bên dưới để xác nhận vân tay và tạo két."
    override val vaultPlusInitWithBiometricCta = "Xác Thực Vân Tay & Khởi Tạo"
    override val vaultPlusBiometricRequiredNotice = "Thiết bị cần thiết lập sẵn vân tay (hoặc sinh trắc học) trong Cài đặt hệ thống để khởi tạo Vault+."
    override val vaultPlusEnterMasterPrompt = "Nhấn mở bằng vân tay hoặc nhập Mật khẩu chính"
    override val vaultPlusUnlockWithFingerprint = "Mở Vault+ bằng vân tay"
    override val vaultPlusRecoverCta = "Khôi Phục Bằng Recovery Key"
    override val vaultPlusWipeCta = "Xóa Hoàn Toàn Dữ Liệu Vault+"
    override val vaultPlusLockNow = "Khóa Két"
    override val vaultPlusAddDocument = "Thêm Tài Liệu"
    override val vaultPlusChooseFile = "Chọn PDF Hoặc Ảnh (<= 5 MB)"
    override val vaultPlusChoosePdf = "Chọn tệp PDF"
    override val vaultPlusChoosePhoto = "Chọn ảnh từ thư viện"
    override val vaultPlusTakePhoto = "Chụp Ảnh Giấy Tờ Trực Tiếp"
    override val vaultPlusEmptyTitle = "Két Vault+ Chưa Có Tài Liệu"
    override val vaultPlusEmptyHint = "Thêm CCCD, hộ chiếu, bằng lái xe, hồ sơ y tế hoặc ảnh riêng tư (tối đa 5 MB mỗi tệp)."
    override val vaultPlusExportWarnTitle = "Xuất Bản Sao Không Mã Hóa?"
    override val vaultPlusExportWarnMsg = "Tệp xuất ra máy sẽ không còn được mã hóa bởi Vault+. Hãy xóa tệp tạm sau khi sử dụng xong."
}

fun stringsFor(language: AppLanguage, locale: Locale = Locale.getDefault()): AppStrings =
    if (language.isVietnameseActive(locale)) VietnameseStrings else EnglishStrings

val LocalStrings = staticCompositionLocalOf<AppStrings> { EnglishStrings }

/**
 * Parses an ISO-8601 UTC timestamp from Cloudflare D1 and converts it cleanly to the
 * device's local timezone (e.g., ICT / GMT+7), formatted according to the selected app language.
 */
fun formatLocalTimestamp(isoString: String, isVi: Boolean): String {
    val trimmed = isoString.trim()
    if (trimmed.isEmpty()) return ""
    val instant = runCatching { Instant.parse(trimmed) }.getOrNull()
        ?: runCatching { OffsetDateTime.parse(trimmed).toInstant() }.getOrNull()
        ?: runCatching { Instant.parse(trimmed.replace(' ', 'T') + "Z") }.getOrNull()
        ?: return trimmed.take(19).replace('T', ' ')

    val localZdt = instant.atZone(ZoneId.systemDefault())
    return if (isVi) {
        val viLocale = Locale.forLanguageTag("vi-VN")
        val dayName = DateTimeFormatter.ofPattern("EEEE", viLocale).format(localZdt)
            .replaceFirstChar { it.uppercaseChar() }
        val rest = DateTimeFormatter.ofPattern("d 'tháng' M, yyyy HH:mm:ss", viLocale).format(localZdt)
        "$dayName, $rest"
    } else {
        val enLocale = Locale.ENGLISH
        DateTimeFormatter.ofPattern("EEEE, MMM d, yyyy HH:mm:ss", enLocale).format(localZdt)
    }
}
