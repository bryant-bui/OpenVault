// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'OpenVault';

  @override
  String get tabHome => 'Home';

  @override
  String get tabVaultPlus => 'Vault+';

  @override
  String get tabItems => 'Items';

  @override
  String get quickLock => 'Lock Vault';

  @override
  String get quickGenerator => 'Password Generator';

  @override
  String get quickQrScanner => 'Scan 2FA QR';

  @override
  String get quickSettings => 'Settings';

  @override
  String get newItem => 'New Item';

  @override
  String get searchPlaceholder => 'Search vault...';

  @override
  String get unlockVault => 'Unlock Vault';

  @override
  String get masterPassword => 'Master Password';

  @override
  String get fingerprintUnlock => 'Fingerprint Unlock';

  @override
  String get recoveryKey => 'Recovery Key';

  @override
  String get tourSkip => 'Skip';

  @override
  String get tourBack => 'Back';

  @override
  String get tourNext => 'Next';

  @override
  String get tourDone => 'Done';

  @override
  String tourStepOf(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String get flipCard => 'Flip card';

  @override
  String get walletStack => 'Wallet Stack';

  @override
  String get listView => 'List View';

  @override
  String get copyCode => 'Copy code';

  @override
  String get copied => 'Copied';

  @override
  String get securityScore => 'Security Score';

  @override
  String get watchtower => 'Watchtower';

  @override
  String get homeGreeting => 'Your vault is protected';

  @override
  String get vaultEmptyTitle => 'No items yet';

  @override
  String get vaultEmptySubtitle =>
      'Tap + to save your first login, card, or document.';

  @override
  String get vaultPlusBannerTitle => 'Isolated Vault+';

  @override
  String get vaultPlusBannerSubtitle =>
      'SafeKey 64-byte architecture protected by Passphrase & Biometrics.';

  @override
  String get accentBlueRoyal => 'Royal Blue';

  @override
  String get accentIndigo => 'Indigo';

  @override
  String get accentEmerald => 'Emerald';

  @override
  String get accentAmber => 'Amber';

  @override
  String get accentCoral => 'Coral Rose';

  @override
  String get accentGraphite => 'Graphite';

  @override
  String get onboardingGetStarted => 'Get Started';

  @override
  String get onboardingSignIn => 'I already have an account';

  @override
  String get onboardingZeroKnowledgeTitle => 'Only you can open your vault';

  @override
  String get onboardingZeroKnowledgeBody =>
      'Your passwords, cards and keys are protected on your device before syncing.';

  @override
  String get onboardingTwoFaTitle => 'Built-in 2FA & Passkeys';

  @override
  String get onboardingTwoFaBody =>
      'Generate TOTP codes with one tap and sign in effortlessly with hardware-grade Passkeys.';

  @override
  String get onboardingVaultPlusTitle => 'Vault+ Document Safe';

  @override
  String get onboardingVaultPlusBody =>
      'Keep passports, PDFs, and private photos isolated with a separate SafeKey and zero cloud metadata.';

  @override
  String get onboardingRecoveryTitle => 'Unified Recovery Kit';

  @override
  String get onboardingRecoveryBody =>
      'One printable OVRK recovery key protects your entire Main Vault and Vault+ without locking you out.';

  @override
  String get authServerUrl => 'Self-Hosted Server URL';

  @override
  String get authEmail => 'Email Address';

  @override
  String get authSignInTitle => 'Sign In to OpenVault';

  @override
  String get authRegisterTitle => 'Create account';

  @override
  String get authSwitchToRegister => 'Create new account';

  @override
  String get authSwitchToLogin => 'Sign in instead';

  @override
  String get authForgotPassword => 'Forgot Master Password?';

  @override
  String get authRecoveryTitle => 'Account recovery';

  @override
  String get authRecoveryHint =>
      'Enter your Unified Recovery Key (OVRK-...) to unwrap your account without losing encrypted items.';

  @override
  String get authNewMasterPassword => 'New Master Password';

  @override
  String get authRecoverSubmit => 'Recover Account & Re-Wrap Key';

  @override
  String get authRecoveryKitSavedTitle => 'Save Your Unified Recovery Kit';

  @override
  String get authRecoveryKitSavedBody =>
      'Store this OVRK key offline. OpenVault staff cannot reset your Master Password.';

  @override
  String get homeFavorites => 'Favorites & 1-Tap 2FA';

  @override
  String get homeQuickTiles => 'Quick Categories';

  @override
  String get homeCustomize => 'Customize Home';

  @override
  String get homeSyncBadge => 'Syncing securely';

  @override
  String clipboardClearIn(String label, int seconds) {
    return 'Clearing $label in ${seconds}s';
  }

  @override
  String get clipboardClearNow => 'Clear';

  @override
  String get searchRecent => 'Recent Searches';

  @override
  String searchResultsCount(int count) {
    return '$count matching items';
  }

  @override
  String get searchNoResults => 'No matching items in vault';

  @override
  String get vaultAllTypes => 'All 16 Item Types';

  @override
  String get vaultFolders => 'Folders';

  @override
  String get vaultTrash => 'Trash';

  @override
  String get vaultRestore => 'Restore';

  @override
  String get vaultDeleteForever => 'Delete Permanently';

  @override
  String get vaultMoveToTrash => 'Move to Trash';

  @override
  String get vaultNewFolder => 'New Folder';

  @override
  String get vaultRenameFolder => 'Rename folder';

  @override
  String get vaultDeleteFolder => 'Delete folder';

  @override
  String get vaultDeleteFolderTitle => 'Delete this folder?';

  @override
  String vaultDeleteFolderBody(String name, int count) {
    return 'Folder \'$name\' will be deleted. Its $count items are not deleted; they become unfiled.';
  }

  @override
  String homeCountFolderItems(int count, String folder) {
    return '$count items in $folder';
  }

  @override
  String get vaultEditItem => 'Edit Item';

  @override
  String get vaultSaveItem => 'Save';

  @override
  String get vaultCancel => 'Cancel';

  @override
  String get vaultItemName => 'Item Title';

  @override
  String get vaultNotes => 'Encrypted Notes';

  @override
  String get vaultFolder => 'Folder';

  @override
  String get vaultNoFolder => 'No Folder';

  @override
  String get vaultAllowSubdomain => 'Autofill on subdomains';

  @override
  String get vaultAllowSubdomainHelper =>
      'Example: an item saved for example.com also fills on login.example.com.';

  @override
  String get vaultWifiQrTitle => 'Wi-Fi Share QR';

  @override
  String get vaultLargeType => 'Large Type';

  @override
  String get vaultConflictTitle => 'Two different versions';

  @override
  String get vaultConflictSubtitle =>
      'Another device just edited this item. Choose which version to keep.';

  @override
  String get vaultKeepLocal => 'Keep This Device';

  @override
  String get vaultKeepServer => 'Keep Server Version';

  @override
  String get totpHubTitle => '2FA Authenticator';

  @override
  String get totpScanQrLink => 'Link Scanned QR';

  @override
  String get totpManualUri => 'Paste otpauth:// URI or Secret';

  @override
  String get totpMatchAccount => 'Select account to link 2FA';

  @override
  String get totpCreateNewLogin => 'Create new Login with 2FA';

  @override
  String get watchtowerWeak => 'Weak Passwords';

  @override
  String get homeAlertWeakShort => 'Weak password';

  @override
  String get homeAlertReusedShort => 'Reused password';

  @override
  String get homeAlertBreachedShort => 'Breached password';

  @override
  String get homeAlertEnable2FaShort => 'Enable 2FA';

  @override
  String get homeAlertPasskeyShort => 'Add Passkey';

  @override
  String get homeAlertPhishingShort => 'Fake website';

  @override
  String get homeZeroIssues => '0 issues';

  @override
  String get homeIssueUnit => 'issues';

  @override
  String get homeToFixUnit => 'to fix';

  @override
  String get watchtowerReused => 'Reused Passwords';

  @override
  String get watchtowerBreached => 'HIBP Breaches';

  @override
  String get watchtowerMissing2Fa => 'Missing 2FA';

  @override
  String get watchtowerFixNow => 'Fix Now';

  @override
  String get watchtowerAllClear => 'No critical password issues found!';

  @override
  String get generatorPassphraseTab => 'EFF Passphrase';

  @override
  String get generatorPasswordTab => 'Random Password';

  @override
  String get generatorWordsCount => 'Words';

  @override
  String get generatorLength => 'Length';

  @override
  String get generatorRegenerate => 'Regenerate';

  @override
  String get generatorUsePassword => 'Use Password';

  @override
  String get vaultPlusSetupTitle => 'Protect Your Vault+';

  @override
  String get vaultPlusPassphraseLabel =>
      'Vault+ Passphrase (min 8 chars, rec 20+)';

  @override
  String get vaultPlusPassphraseHint =>
      'Dedicated passphrase — no PIN on mobile for maximum security.';

  @override
  String get vaultPlusUnlockButton => 'Unlock Vault+';

  @override
  String get vaultPlusCaptureCamera => 'Capture document';

  @override
  String get vaultPlusAddPhoto => 'Encrypt Photo';

  @override
  String get vaultPlusAddPdf => 'Encrypt PDF';

  @override
  String get vaultPlusQuickNote => 'Quick Encrypted Note';

  @override
  String get vaultPlusFilterAll => 'All';

  @override
  String get vaultPlusFilterDocs => 'Documents';

  @override
  String get vaultPlusFilterPhotos => 'Photos';

  @override
  String get vaultPlusFilterNotes => 'Notes';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsGeneral => 'Appearance';

  @override
  String get settingsSecurity => 'Security & Biometrics';

  @override
  String get settingsAutofill => 'Autofill & Anti-Phishing';

  @override
  String get settingsBackup => 'Backup & Import (OVBK)';

  @override
  String get settingsDevices => 'Devices & Sessions';

  @override
  String get settingsSync => 'Sync & conflicts';

  @override
  String get settingsRecovery => 'Unified Recovery Kit';

  @override
  String get settingsAbout => 'About & Privacy';

  @override
  String get settingsSignOut => 'Sign Out';

  @override
  String get settingsReplayTour => 'Replay Interactive Tour';

  @override
  String get settingsDynamicBackground => 'Dynamic 3D Background';

  @override
  String get settingsBgDotWave => '3D Dot Wave';

  @override
  String get settingsBgCleanGrid => 'Clean Grid';

  @override
  String get settingsAppIcon => 'Launcher Icon';

  @override
  String get settingsNeverSaveDomains => 'Never-Save Domains';

  @override
  String get settingsAntiPhishingToggle => 'Warn on lookalike phishing domains';

  @override
  String get settingsExportBackup => 'Export Encrypted OVBK Backup';

  @override
  String get settingsImportBitwarden => 'Import Bitwarden JSON';

  @override
  String get autofillAndroidAutofill => 'Android Autofill';

  @override
  String get autofillAutofillBlocked => 'Autofill Blocked';

  @override
  String get autofillBiometricAuthenticationFailed =>
      'Biometric authentication failed.';

  @override
  String get autofillBiometricUnlockIsNotEnabledInSettings =>
      'Biometric unlock is not enabled in Settings.';

  @override
  String get autofillCloseStaySafe => 'Close & Stay Safe';

  @override
  String get autofillCurrentPage => 'Current page';

  @override
  String get autofillEndToEndEncryptedBeforeSync => 'Protected before syncing';

  @override
  String get autofillFillFailed =>
      'Could not fill this account. Tap the field again and choose a suggestion.';

  @override
  String get autofillFolder => 'Folder';

  @override
  String get autofillHidePassword => 'Hide password';

  @override
  String get autofillIncorrectMasterPassword => 'Incorrect Master Password.';

  @override
  String get autofillKeyProtectionInOpenVault => 'Key protection in OpenVault';

  @override
  String autofillMatchingItems(int count) {
    return '$count matching items';
  }

  @override
  String get autofillNeverSave => 'Never save';

  @override
  String get autofillNewItem => 'New item';

  @override
  String get autofillNewPassword => 'New Password';

  @override
  String get autofillNoFolder => 'No folder';

  @override
  String get autofillNoSavedLoginsMatchThisAppOrDomain =>
      'No saved logins match this app or domain yet.';

  @override
  String get autofillNoSavedPasskeysInYourVaultYet =>
      'No saved passkeys in your vault yet.';

  @override
  String get autofillNotNow => 'Not now';

  @override
  String get autofillOpenCredentialManagerSettings =>
      'Open Credential Manager Settings';

  @override
  String get autofillOpenOpenVault => 'Open OpenVault';

  @override
  String get autofillOpenVaultAndroid14Provider =>
      'OpenVault · Android 14+ Provider';

  @override
  String get autofillOpenVaultAutofill => 'OpenVault · Autofill';

  @override
  String get autofillOpenVaultAutofill2 => 'OpenVault Autofill';

  @override
  String get autofillOpenVaultHasBlockedPasswordAndPasskeyAutofill =>
      'OpenVault has blocked password and passkey autofill on this page.';

  @override
  String get autofillOpenVaultMasterPassword => 'OpenVault Master Password';

  @override
  String get autofillOpenVaultSuggestions => 'OpenVault Suggestions';

  @override
  String get autofillOpenVaultToInspect => 'Open Vault to Inspect';

  @override
  String get autofillPasskeyPromptsAreRenderedByAndroidCredential =>
      'Passkey prompts are rendered by Android Credential Manager. Private keys stay end-to-end encrypted inside OpenVault.';

  @override
  String get autofillPassword => 'Password';

  @override
  String get autofillPleaseEnterBothDomainAndPassword =>
      'Please enter both domain and password.';

  @override
  String get autofillSaveNewPassword => 'Save New Password';

  @override
  String get autofillSaveToOpenVault => 'Save to OpenVault';

  @override
  String get autofillSaveToOpenVault2 => 'Save to OpenVault?';

  @override
  String get autofillSavedDomain => 'Saved domain';

  @override
  String get autofillSavedDomainNotIdentified => 'Saved domain not identified';

  @override
  String get autofillSavedPasskeys => 'Saved Passkeys';

  @override
  String get autofillSecurityWarning => 'Security Warning';

  @override
  String get autofillShowPassword => 'Show password';

  @override
  String get autofillSignInWithPasskey => 'Sign in with Passkey';

  @override
  String get autofillSiteApp => 'Site / App';

  @override
  String get autofillSuspicious => 'Suspicious';

  @override
  String get autofillSuspiciousDomainAutofillBlocked =>
      'Suspicious Domain — Autofill Blocked';

  @override
  String autofillSuspiciousDomainLooksLikeAutofillSuggestions(
    String domain,
    String spoofedFrom,
  ) {
    return 'Suspicious domain ($domain) looks like $spoofedFrom — autofill suggestions blocked.';
  }

  @override
  String get autofillSystemCredentialManagerSettingsCouldNotBe =>
      'System Credential Manager settings could not be opened on this device. Open Android Settings → Passwords, passkeys & accounts to select OpenVault.';

  @override
  String get autofillSystemSetup => 'System Setup';

  @override
  String get autofillTheCurrentPageLooksLikeALookalikeAnd =>
      'The current page looks like a lookalike and does not match your saved domain in OpenVault.';

  @override
  String get autofillTrusted => 'Trusted';

  @override
  String get autofillUnableToUnlockVault => 'Unable to unlock vault.';

  @override
  String get autofillUnlockToAutofill => 'Unlock to Autofill';

  @override
  String get autofillUnlockVault => 'Unlock Vault';

  @override
  String get autofillUnverified => 'Unverified';

  @override
  String get autofillUnverifiedDomain => 'Unverified domain';

  @override
  String get autofillUpdate => 'Update';

  @override
  String get autofillUpdateInOpenVault => 'Update in OpenVault';

  @override
  String get autofillUsername => 'Username';

  @override
  String get autofillVaultIsLockedUnlockToViewAutofillSuggestions =>
      'Vault is locked — unlock to view autofill suggestions.';

  @override
  String get autofillVaultIsLockedUnlockToViewSavedPasskeys =>
      'Vault is locked — unlock to view saved passkeys.';

  @override
  String get autofillViewWarning => 'View Warning';

  @override
  String get settings15Min => '15 min';

  @override
  String get settings15Sec => '15 sec';

  @override
  String get settings1AndroidSettingsPasswordsPasskeysAccounts =>
      '1. Android Settings -> Passwords, passkeys & accounts -> Select OpenVault.\n2. Chrome -> Settings -> Autofill Services -> Autofill using another service.';

  @override
  String get settings1Min => '1 min';

  @override
  String get settings256Bit => '256-bit';

  @override
  String get settings2Min => '2 min';

  @override
  String get settings30Days => '30 days';

  @override
  String get settings30Min => '30 min';

  @override
  String get settings30Sec => '30 sec';

  @override
  String get settings3DFloatingWave => '3D floating wave';

  @override
  String get settings5Min => '5 min';

  @override
  String get settings60Days => '60 days';

  @override
  String get settings64MiB3Iterations => '64 MiB · 3 iterations';

  @override
  String get settings6Months => '6 months';

  @override
  String get settingsAbout2 => 'About';

  @override
  String get settingsAccentColor => 'Accent color';

  @override
  String get settingsAccount => 'Account';

  @override
  String get settingsAccountSecurity => 'Account & Security';

  @override
  String get settingsAdvanced => 'Advanced';

  @override
  String get settingsAlertImmediatelyWhenWatchtowerDetectsExposure =>
      'Alert immediately when Watchtower detects exposure';

  @override
  String get settingsAllAppearanceSecurityAndNotification =>
      'All appearance, security, and notification preferences will reset. Vault items stay intact.';

  @override
  String get settingsAllWatchtowerPasswordAndStrengthChecksRun100 =>
      'All Watchtower password and strength checks run 100% locally on your device.';

  @override
  String get settingsAllowScreenshots => 'Allow screenshots';

  @override
  String settingsAndroid14CredentialManagerSavedPasskeys(int passkeyCount) {
    return 'Android 14+ Credential Manager · $passkeyCount saved passkeys';
  }

  @override
  String get settingsAntiPhishingProtection => 'Anti-Phishing Protection';

  @override
  String get settingsAppIcon2 => 'Icon';

  @override
  String get settingsAppIconChangeFailed =>
      'Could not change the icon. Please try again.';

  @override
  String get settingsAppearance => 'Theme';

  @override
  String settingsAutoClearSensitiveDataAfterS(int seconds) {
    return 'Auto-clear sensitive data after ${seconds}s';
  }

  @override
  String get settingsAutoLock => 'Auto-Lock';

  @override
  String get settingsAutoLockTimeout => 'Auto-lock timeout';

  @override
  String get settingsAutofillPasskey => 'Autofill';

  @override
  String get settingsAutofillSetup => 'Autofill Setup';

  @override
  String get settingsBackgroundPattern => 'Background pattern';

  @override
  String get settingsBgTheme => 'Background theme';

  @override
  String get settingsBackupImportExport => 'Backup & Restore';

  @override
  String get settingsBackupPassword => 'Backup password';

  @override
  String get settingsBackupPassword8Chars => 'Backup password (≥ 8 chars)';

  @override
  String get settingsBackupPasswordMustBeAtLeast8Characters =>
      'Backup password must be at least 8 characters.';

  @override
  String get settingsBasicInfo => 'Basic info';

  @override
  String get settingsBiometricUnlock => 'Biometric Unlock';

  @override
  String get settingsBiometrics => 'Biometrics';

  @override
  String get settingsBuiltByOpenVaultCommunity =>
      'Built by OpenVault community';

  @override
  String get settingsCacheCleared => 'Cache cleared.';

  @override
  String get settingsCardsDocuments => 'Cards & Documents';

  @override
  String get settingsChangeMasterPassword => 'Change Master Password';

  @override
  String get settingsClear => 'Clear';

  @override
  String get settingsClearAfter => 'Clear after';

  @override
  String get settingsClearClipboard => 'Clear Clipboard';

  @override
  String get settingsClearImageCacheAndRecentSearchHistory =>
      'Clear image cache and recent search history';

  @override
  String get settingsClearInMemoryCache => 'Clear in-memory cache';

  @override
  String get settingsClipboard => 'Clipboard';

  @override
  String get settingsClipboardNotification => 'Clipboard notification';

  @override
  String get settingsClose => 'Close';

  @override
  String get settingsCloudSync => 'Cloud Sync';

  @override
  String get settingsConfirm => 'Confirm';

  @override
  String get settingsConfirmMasterPassword => 'Confirm master password';

  @override
  String get settingsConfirmNewPassword => 'Confirm new password';

  @override
  String get settingsConfirmationPasswordDoesNotMatch =>
      'Confirmation password does not match.';

  @override
  String settingsCopied(String fileName) {
    return 'Copied $fileName';
  }

  @override
  String get settingsCopied2 => 'Copied';

  @override
  String get settingsCopy => 'Copy';

  @override
  String get settingsCreateEncryptedBackup => 'Create Encrypted Backup';

  @override
  String get settingsCreateEncryptedBackup2 => 'Create encrypted backup';

  @override
  String get settingsCreatedOVBKV1EncryptedBackup =>
      'Created OVBK v1 encrypted backup.';

  @override
  String get settingsCryptoStorage => 'Crypto & Storage';

  @override
  String get settingsCurrentPassword => 'Current password';

  @override
  String get settingsDataSystem => 'Data & System';

  @override
  String get settingsDark => 'Dark';

  @override
  String get settingsDefault => 'Default';

  @override
  String get settingsDelete => 'Delete';

  @override
  String get settingsDeleteBackup => 'Delete backup?';

  @override
  String get settingsDevices2 => 'Devices';

  @override
  String get settingsDisplayName => 'Display name';

  @override
  String get settingsDisplayQuietHours => 'Display & Quiet Hours';

  @override
  String get settingsEditDisplayName => 'Edit display name';

  @override
  String get settingsEn => 'en';

  @override
  String get settingsEnableChromeAutofillUsingAnotherServiceIfUsing =>
      'Enable Chrome \"Autofill using another service\" if using Chrome';

  @override
  String get settingsEnableNotifications => 'Enable Notifications';

  @override
  String get settingsEndToEndEncryption => 'End-to-end encryption';

  @override
  String get settingsEnterAValidDomainEGExampleCom =>
      'Enter a valid domain (e.g. example.com) not already listed.';

  @override
  String get settingsExpiryReminders => 'Expiry Reminders';

  @override
  String get settingsExportOVBK => 'Export OVBK';

  @override
  String get settingsExportVault => 'Export vault';

  @override
  String get settingsFetchFaviconsForSavedLoginItems =>
      'Fetch favicons for saved login items';

  @override
  String get settingsGenerateNewKey => 'Generate New Key';

  @override
  String get settingsGenerateNewRecoveryKey => 'Generate new recovery key?';

  @override
  String get settingsGotIt => 'Got it';

  @override
  String get settingsGrid => 'Grid';

  @override
  String get settingsGuides => 'Guides';

  @override
  String get settingsHapticFeedback => 'Haptic feedback';

  @override
  String get settingsHide => 'Hide';

  @override
  String get settingsHideSensitiveDetails => 'Hide sensitive details';

  @override
  String get settingsImmediately => 'Immediately';

  @override
  String get settingsImportExport => 'Import & Export';

  @override
  String get settingsImportFailed => 'Import failed.';

  @override
  String get settingsImportFromOtherApps => 'Import from other apps';

  @override
  String get settingsImportRestore => 'Import & Restore';

  @override
  String settingsImportedItemsIntoVault(int importedCount) {
    return 'Imported $importedCount items into vault.';
  }

  @override
  String get settingsInMemoryDecryptionKeysWillBeWipedYou =>
      'In-memory decryption keys will be wiped. You will need your Master Password to sign back in.';

  @override
  String get settingsIncorrectMasterPassword => 'Incorrect Master Password.';

  @override
  String get settingsInteractiveDotGrid => 'Interactive dot grid';

  @override
  String get settingsItems => 'items';

  @override
  String get settingsJSONOvbkPayload => 'JSON / .ovbk payload';

  @override
  String get settingsKeepOffToProtectSecretsFromScreenshots =>
      'Keep off to protect secrets from screenshots.';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageApp => 'Language & App';

  @override
  String get settingsLight => 'Light';

  @override
  String get settingsLiveCountdownInTheStatusBar =>
      'Live countdown in the status bar';

  @override
  String get settingsLockVaultNow => 'Lock Vault Now';

  @override
  String get settingsMasterPassword => 'Master password';

  @override
  String get settingsMasterPasswordUpdated => 'Master password updated.';

  @override
  String get settingsMasterPasswordsDecryptionKeysAndVaultRecords =>
      'Your vault is protected on your device before anything leaves it.';

  @override
  String get settingsMinimal => 'Minimal';

  @override
  String get settingsMissing2FAAlerts => 'Missing 2FA alerts';

  @override
  String get settingsMonthly => 'Monthly';

  @override
  String get settingsNeverSaveDomains2 => '\"Never Save\" Domains';

  @override
  String get settingsNewPassword => 'New password';

  @override
  String get settingsNewPasswordMustBeAtLeast8Characters =>
      'New password must be at least 8 characters.';

  @override
  String get settingsNoActiveDevicesRecorded => 'No active devices recorded.';

  @override
  String get settingsNoBackupsExportedInThisSessionYet =>
      'No backups on this device yet. Create an encrypted backup above and it will be listed here.';

  @override
  String get settingsNoExcludedDomains => 'No excluded domains.';

  @override
  String get settingsNoRecoveryKeyHasBeenGeneratedInThis =>
      'No recovery key has been generated in this session yet.';

  @override
  String get settingsNotSet => 'Not set';

  @override
  String get settingsNotSignedIn => 'Not signed in';

  @override
  String get settingsNotificationsPaused => 'Notifications paused';

  @override
  String get settingsNotify3DaysBeforePermanentPurge =>
      'Notify 3 days before permanent purge';

  @override
  String get settingsNotifyOnNewDeviceLoginOrSyncSession =>
      'Notify on new device login or sync session';

  @override
  String get settingsOVBKV1EncryptedJSON => 'OVBK v1 encrypted JSON';

  @override
  String get settingsOVBKV1FormatPasswordProtected =>
      'OVBK v1 format · Password protected';

  @override
  String get settingsOff => 'Off';

  @override
  String get settingsOff2 => 'Off';

  @override
  String get settingsOfflineBackup => 'Offline Backup';

  @override
  String get settingsOn => 'On';

  @override
  String get settingsOnlyYourCurrentDeviceSessionWillRemainActive =>
      'Only your current device session will remain active.';

  @override
  String get settingsOpenSettings => 'Open Settings';

  @override
  String get settingsOpenSourceLicenses => 'Open-source licenses';

  @override
  String get settingsOpenVaultAutofillsUsernamesPasswordsAnd2FA =>
      'OpenVault autofills usernames, passwords, and 2FA codes across Android apps and Chrome.';

  @override
  String settingsOpenVaultForAndroid(String version) {
    return 'OpenVault for Android $version';
  }

  @override
  String get settingsPasskeyProvider => 'Passkey Provider';

  @override
  String get settingsPassportsDriverLicensesPaymentCards =>
      'Passports, driver licenses, payment cards';

  @override
  String get settingsPasswordBreachAlerts => 'Password breach alerts';

  @override
  String get settingsPauseAlertsFrom22000700 =>
      'Pause alerts from 22:00 – 07:00';

  @override
  String get settingsPeriodicCheckup => 'Periodic checkup';

  @override
  String get settingsPleaseEnterYourMasterPassword =>
      'Please enter your Master Password.';

  @override
  String get settingsPleasePasteJSONOVBKBackupContent =>
      'Please paste JSON / OVBK backup content.';

  @override
  String get settingsPrivacy => 'Privacy';

  @override
  String get settingsQuietHours => 'Quiet hours';

  @override
  String get settingsReEncryptLocallyWithArgon2id =>
      'Re-encrypt locally with Argon2id';

  @override
  String get settingsRecentlyDeletedItems => 'Recently deleted items';

  @override
  String get settingsRecoveryKey => 'Recovery Key';

  @override
  String get settingsRedactAccountNamesOnTheLockScreen =>
      'Redact account names on the lock screen';

  @override
  String get settingsRegenerate => 'Regenerate';

  @override
  String get settingsRemindBeforeExpiry => 'Remind before expiry';

  @override
  String get settingsRemindersNotifications => 'Notifications';

  @override
  String get settingsReplayQuickTour => 'Replay Quick Tour';

  @override
  String get settingsReplayWelcomeOnboarding => 'Replay Welcome Onboarding';

  @override
  String get settingsReset => 'Reset';

  @override
  String get settingsResetAllSettings => 'Reset all settings?';

  @override
  String get settingsResetSettingsToDefaults => 'Reset settings to defaults';

  @override
  String get settingsResets9StepMobile4StepVaultTours =>
      'Resets 9-step Mobile & 4-step Vault+ tours';

  @override
  String get settingsRestoreFromOvbkBackup => 'Restore from .ovbk backup';

  @override
  String get settingsReusedPasswordAlerts => 'Reused password alerts';

  @override
  String get settingsReveal => 'Reveal';

  @override
  String get settingsRevoke => 'Revoke';

  @override
  String get settingsRevokeAll => 'Revoke All';

  @override
  String get settingsRevokeDevice => 'Revoke device?';

  @override
  String get settingsRevokeCurrentDevice => 'Revoke this device?';

  @override
  String get settingsRevokeCurrentDeviceMessage =>
      'This device will be signed out immediately. You will need to sign in again to continue.';

  @override
  String get settingsSaveMobileData => 'Save mobile data';

  @override
  String get settingsSavedItems => 'Saved items';

  @override
  String get settingsSecurity2 => 'Security';

  @override
  String get settingsSecurityAlerts => 'Security Alerts';

  @override
  String get settingsSecurityExpiryRemindersActive =>
      'Security & expiry reminders active';

  @override
  String get settingsSecurityKeys => 'Security & Keys';

  @override
  String get settingsSelectOpenVaultInAndroidPasswordsPasskeys =>
      'Select OpenVault in Android Passwords, passkeys & accounts';

  @override
  String get settingsSessionExportsNotSavedToDisk =>
      'Session Exports (not saved to disk)';

  @override
  String get settingsSettingsResetToDefaults => 'Settings reset to defaults.';

  @override
  String get settingsShowWebsiteIcons => 'Show website icons';

  @override
  String get settingsSignInToSyncYourVault => 'Sign in to sync your vault';

  @override
  String get settingsSignOut2 => 'Sign out?';

  @override
  String get settingsSignOutAllOtherDevices => 'Sign out all other devices';

  @override
  String get settingsSignOutOfAllOtherDevices =>
      'Sign out of all other devices?';

  @override
  String get settingsSignedInDevices => 'Signed-in Devices';

  @override
  String get settingsSignedInDevices2 => 'Signed-in devices';

  @override
  String get settingsStartScreen => 'Start Screen';

  @override
  String get settingsStaticWaveOrGridPattern => 'Static wave or grid pattern';

  @override
  String get settingsSubtleVibrationOnCopyOrUnlock =>
      'Subtle vibration on copy or unlock';

  @override
  String get settingsSystemMode => 'System';

  @override
  String get settingsSync2 => 'Sync';

  @override
  String get settingsSyncConflicts => 'Sync conflicts';

  @override
  String get settingsSyncServer => 'Sync server';

  @override
  String get settingsTapOpenSettingsBelow => 'Tap Open Settings below';

  @override
  String get settingsTermsPrivacy => 'Terms & Privacy';

  @override
  String get settingsThemeColors => 'Theme & Colors';

  @override
  String get settingsThisDeviceActive => 'This device · Active';

  @override
  String get settingsUnableToChangePassword => 'Unable to change password.';

  @override
  String get settingsUnableToGenerateRecoveryKey =>
      'Unable to generate recovery key.';

  @override
  String get settingsUnlock => 'Unlock';

  @override
  String get settingsUnlockWithFingerprintOrFace =>
      'Unlock with fingerprint or face';

  @override
  String get settingsUnrecognizedSignIns => 'Unrecognized sign-ins';

  @override
  String get settingsUpdateMasterPassword => 'Update Master Password';

  @override
  String get settingsUseThisKeyToRecoverYourVaultIf =>
      'Use this key to recover your vault if you forget your Master Password. Never share it.';

  @override
  String get settingsVault => 'Vault';

  @override
  String get settingsVerify => 'Verify';

  @override
  String get settingsVerifyAutofillService => 'Verify Autofill Service';

  @override
  String get settingsVerifyMasterPassword => 'Verify Master Password';

  @override
  String get settingsWarnOnLookalikeDomainsBeforeAutofilling =>
      'Warn on lookalike domains before autofilling';

  @override
  String get settingsWave => 'Wave';

  @override
  String get settingsWeakPasswordAlerts => 'Weak password alerts';

  @override
  String get settingsWeekly => 'Weekly';

  @override
  String get settingsWiFiOnlySync => 'Wi-Fi only sync';

  @override
  String get settingsYourPreviousRecoveryKeyWillNoLongerWork =>
      'Your previous recovery key will no longer work.';

  @override
  String get settingsYourVaultIsReEncryptedLocallyWithArgon2id =>
      'Your vault is re-encrypted locally with Argon2id before syncing.';

  @override
  String get settingsZeroKnowledgePolicy => 'Zero-Knowledge Policy';

  @override
  String get tourAddEncryptedDocuments => 'Add Encrypted Documents';

  @override
  String get tourAutoLockLockNow => 'Auto-lock & Lock Now';

  @override
  String get tourCaptureIDsAndPassportsStraightIntoEncryptedRAM =>
      'Capture IDs with auto corner-detect. Not saved to Photos.';

  @override
  String get tourContextFilters => 'Context Filters';

  @override
  String get tourCustomizeQuickView => 'Customize & Quick View';

  @override
  String get tourFavorites1Tap2FA => 'Favorites & 1-Tap 2FA';

  @override
  String get tourFilterDocumentsByIDPassportOrFinanceOr =>
      'Filter documents; switch Grid or List view.';

  @override
  String get tourFilterGridListToggle => 'Filter & Grid / List Toggle';

  @override
  String get tourFoldersAddNewItem => 'Folders & Add New Item';

  @override
  String get tourGroupItemsIntoFoldersWithCreateOrTap =>
      'Vault tab: group into folders, tap + to add.';

  @override
  String get tourItemsVaultVaultSafe => 'Items Vault & Vault+ Safe';

  @override
  String get tourQuicklyCopyPinnedAccountsAnd2FACodesRight =>
      'Quickly copy pinned accounts and 2FA codes.';

  @override
  String get tourQuicklyFilterAccountsByWorkPersonalFinanceOr =>
      'Filter by Work, Personal, Finance, or Folder.';

  @override
  String get tourRAMOnlyPrivateCamera => 'Capture document';

  @override
  String get tourSafetyScoreWatchtower => 'Safety Score & Watchtower';

  @override
  String get tourSearchSwipeRight => 'Quick Search';

  @override
  String get tourSwipeLeftForAccountAutofill => 'Avatar, Settings & Quick Lock';

  @override
  String get tourSwipeLeftToOpenYourProfileEnableAutofill =>
      'Tap avatar for Settings. Swipe right to lock.';

  @override
  String get tourSwipeRightOrTapTheSearchBarTo =>
      'Tap to search. Key: generate. QR: scan 2FA.';

  @override
  String get tourSwitchQuicklyBetweenTheRegularItemVaultAnd =>
      'Switch between Vault and the Vault+ safe.';

  @override
  String get tourTapCustomizeToPinFrequentGroupsSwipeThe =>
      'Reorder or show/hide Home widgets here.';

  @override
  String get tourTapOrHoldForQuickMenu => 'Tap + to Add';

  @override
  String get tourTapToAddANewItemHoldFor =>
      'Tap + to quick-add by category. Vault+: add a document.';

  @override
  String get tourTapToCaptureWithTheRAMCameraPick =>
      'Tap + to add photos, PDFs, or notes.';

  @override
  String get tourTapToCheckWeakOrReusedPasswordsAnd =>
      'Tap the chart for your score; tap an alert for Watchtower.';

  @override
  String get tourVaultLocksAgainWhenTheCountdownEndsTap =>
      'Vault+ auto-locks on a timer. Tap lock to lock now.';

  @override
  String get itemAddField => 'Add field';

  @override
  String get itemAddNewField => 'Add new field';

  @override
  String get itemAddress => 'Address';

  @override
  String get itemAddressLabel => 'Address';

  @override
  String get itemAutofillBadge => 'Autofill';

  @override
  String get itemAvatarImageLoadFailed =>
      'Could not load that image, try again.';

  @override
  String get itemAvatarImageTooLarge =>
      'Image is too large, pick a smaller one.';

  @override
  String get itemAvatarLoading => 'Loading…';

  @override
  String get itemAvatarQuickColors => 'Quick colors';

  @override
  String get itemAvatarQuickIcons => 'Quick icons';

  @override
  String get itemAvatarTitle => 'Avatar';

  @override
  String get itemAvatarUpload => 'Upload';

  @override
  String get itemAvatarUsingUploaded =>
      'Using your uploaded image. Pick a color/icon to replace it, or tap trash to reset.';

  @override
  String get itemBadgeBank => 'Bank';

  @override
  String get itemBadgeCrypto => 'Crypto';

  @override
  String get itemBadgeEncrypted => 'Encrypted';

  @override
  String get itemBadgeIdentity => 'Identity';

  @override
  String get itemBadgeLogin => 'Login';

  @override
  String get itemBadgeMedical => 'Medical';

  @override
  String get itemBadgeMember => 'Member';

  @override
  String get itemBadgeServer => 'Server';

  @override
  String get itemBadgeSoftware => 'Software';

  @override
  String get itemBarcodeFastScan => 'Fast-Scan Barcode';

  @override
  String get itemBarcodeFormat => 'Barcode Format';

  @override
  String get itemBarcodePresentAtScanner => 'Present at scanner';

  @override
  String get itemCardCvv => 'CVV';

  @override
  String get itemCardExpiry => 'Expiry';

  @override
  String get itemCardNumber => 'Card Number';

  @override
  String get itemCardPin => 'Card PIN';

  @override
  String get itemCardholder => 'Cardholder';

  @override
  String get itemCardholderName => 'Cardholder Name';

  @override
  String get itemCategory => 'Category';

  @override
  String get itemChooseFieldType => 'Choose field type';

  @override
  String get itemCompanyTitle => 'Company · Title';

  @override
  String get itemCopiedAutoClear => 'Copied · auto-clears in 30s';

  @override
  String get itemCopy => 'Copy';

  @override
  String get itemCountry => 'Country';

  @override
  String get itemCreated => 'Created';

  @override
  String get itemDateOfBirth => 'Date of Birth';

  @override
  String get itemDelete => 'Delete';

  @override
  String itemDeleteFieldBody(String label) {
    return 'The field \"$label\" will be removed from this item when you save.';
  }

  @override
  String get itemDeleteFieldTitle => 'Delete this field?';

  @override
  String get itemDetailTitle => 'Detail';

  @override
  String get itemEditing => 'Editing';

  @override
  String get itemEncryptedContent => 'Encrypted Content';

  @override
  String get itemExpiryMonthYear => 'Expiry';

  @override
  String get itemExtraProtection => 'Extra Protection';

  @override
  String get itemHintTitle => 'Enter item name';

  @override
  String get itemHintUsername => 'Username or email';

  @override
  String get itemHintPassword => 'Enter password';

  @override
  String get itemHintTotp => 'Secret key or otpauth://...';

  @override
  String get itemHintWebsite => 'https://example.com';

  @override
  String get itemHintAndroidApp => 'com.example.app';

  @override
  String get itemHintNotes => 'Write a note...';

  @override
  String get itemHintValue => 'Enter details...';

  @override
  String get itemHintSecret => 'Enter secret value...';

  @override
  String get itemHintCardNumber => '1234 5678 9012 3456';

  @override
  String get itemFieldLabelHint => 'Field label';

  @override
  String get itemFieldValueHint => 'Enter value...';

  @override
  String get itemFirstName => 'First name';

  @override
  String get itemFullName => 'Full Name';

  @override
  String get itemGender => 'Gender';

  @override
  String get itemHide => 'Hide';

  @override
  String get itemHideContent => 'Hide';

  @override
  String get itemLastName => 'Last name';

  @override
  String itemLastUpdated(String value) {
    return 'Last updated: $value';
  }

  @override
  String itemLicenseClass(String cls) {
    return 'Class $cls';
  }

  @override
  String get itemMonth => 'Month';

  @override
  String get itemMoveToTrash => 'Move to Trash';

  @override
  String get itemMoveToTrashBody => 'This item will be moved to Trash.';

  @override
  String get itemMoveToTrashTitle => 'Move to Trash?';

  @override
  String get itemMovedToTrash => 'Moved to Trash';

  @override
  String get itemUndo => 'Undo';

  @override
  String get itemNewAccount => 'New Account';

  @override
  String get itemNewApiCredential => 'New API Credential';

  @override
  String get itemNewCryptoWallet => 'New Crypto Wallet';

  @override
  String get itemNewDriverLicense => 'New Driver License';

  @override
  String get itemNewIdCard => 'New ID Card';

  @override
  String get itemNewIdentity => 'New Identity';

  @override
  String get itemNewLogin => 'New Login';

  @override
  String get itemNewMedicalRecord => 'New Medical Record';

  @override
  String get itemNewMembershipCard => 'New Membership Card';

  @override
  String get itemNewPassport => 'New Passport';

  @override
  String get itemNewPaymentCard => 'New Payment Card';

  @override
  String get itemNewSecureNote => 'New Secure Note';

  @override
  String get itemNewServer => 'New Server';

  @override
  String get itemNewSoftwareLicense => 'New Software License';

  @override
  String get itemNewSshKey => 'New SSH Key';

  @override
  String get itemNewWifiNetwork => 'New Wi-Fi Network';

  @override
  String get itemNo => 'No';

  @override
  String get itemNoCodesYet => 'No codes yet';

  @override
  String get itemNoUpdateInfo => 'No update info';

  @override
  String get itemNoteContent => 'Note content';

  @override
  String get itemPassword => 'Password';

  @override
  String get itemPasswordStrengthFair => 'Fair';

  @override
  String get itemPasswordStrengthStrong => 'Strong';

  @override
  String get itemPasswordStrengthWeak => 'Weak';

  @override
  String get itemPasteCodes => 'Paste codes';

  @override
  String get itemPhone => 'Phone';

  @override
  String get itemPickerDeveloperSection => 'Developer & Network';

  @override
  String get itemPickerDocumentsSection => 'Documents & Personal';

  @override
  String get itemPickerFinanceSection => 'Finance & Memberships';

  @override
  String get itemPickerLoginSection => 'Logins';

  @override
  String get itemPickerNoMatches => 'No matching item types';

  @override
  String get itemPickerSearchHint => 'Search item type...';

  @override
  String get itemPickerSubtitle => 'Which item type would you like to add?';

  @override
  String get itemPrimaryEmail => 'Primary Email';

  @override
  String get itemQuickConnectCommand => 'Quick Connect Command';

  @override
  String get itemRecoveryCodes => 'Recovery Codes';

  @override
  String itemRecoveryCodesActive(int remaining, int total) {
    return '$remaining/$total codes active';
  }

  @override
  String get itemRecoveryPhrase => 'Recovery Phrase';

  @override
  String get itemRevealContent => 'Reveal';

  @override
  String get itemSeedPhrase => 'Seed Phrase';

  @override
  String itemSeedWordCount(int count) {
    return '$count secret words (BIP-39)';
  }

  @override
  String get itemSelectFolder => 'Select Folder';

  @override
  String get itemShippingBillingAddress => 'Shipping & Billing Address';

  @override
  String get itemShow => 'Show';

  @override
  String get itemStatusActive => 'Active';

  @override
  String get itemStatusExpired => 'Expired';

  @override
  String get itemStatusPinned => 'Pinned';

  @override
  String get itemStatusValid => 'Valid';

  @override
  String get itemTotpGenerateFailed =>
      'Could not generate a 2FA code from the saved secret';

  @override
  String get itemTotpLabel => 'One-Time Password (2FA)';

  @override
  String get itemUnfiled => 'Unfiled';

  @override
  String get itemUpdated => 'Updated';

  @override
  String get itemUsername => 'Username';

  @override
  String get itemWalletType => 'Wallet Type';

  @override
  String get itemWebsite => 'Website';

  @override
  String get itemAndroidApp => 'Android app';

  @override
  String get itemAndroidAppHint =>
      'App package name for autofill, e.g. com.facebook.katana. Separate multiple apps with commas.';

  @override
  String get itemAndroidAppInvalid =>
      'That app package name is not valid. Example: com.facebook.katana';

  @override
  String autofillNoMatchForApp(String packageName) {
    return 'No login is linked to this app yet ($packageName). Open the login, tap Edit and enter this package name in the Android app field.';
  }

  @override
  String itemWifiQrScanHint(String ssid) {
    return 'Scan to join $ssid without typing password';
  }

  @override
  String get itemYear => 'Year';

  @override
  String get itemYes => 'Yes';

  @override
  String get favoritesLogins => 'Logins';

  @override
  String get favoritesCards => 'Cards';

  @override
  String get favoritesTitle => 'Favorites';

  @override
  String favoritesCountItems(int count) {
    return '$count items';
  }

  @override
  String get favoritesPriorityPinsShownOnHome =>
      'Priority pins · Shown on Home';

  @override
  String get favoritesSearchFavorites => 'Search favorites...';

  @override
  String get favoritesNoFavoritesYet => 'No favorites yet';

  @override
  String get favoritesStarAnItemToPin =>
      'Star an item to pin it here and on Home.';

  @override
  String get favoritesTryAnotherKeywordOrFilter =>
      'Try another keyword or filter.';

  @override
  String get favoritesPinnedOnHome => 'Pinned on Home';

  @override
  String favoritesCountTop(int count) {
    return 'Top $count';
  }

  @override
  String get favoritesOtherFavorites => 'Other Favorites';

  @override
  String get favoritesCardBadge => 'Card';

  @override
  String get walletDeleteThisCard => 'Delete this card?';

  @override
  String walletWillBeMovedToTrash(String name) {
    return '\"$name\" will be moved to trash.';
  }

  @override
  String get walletCancel => 'Cancel';

  @override
  String get walletDelete => 'Delete';

  @override
  String walletNameDeleted(String name) {
    return 'Deleted $name';
  }

  @override
  String get walletCouldNotDeleteTryAgain => 'Could not delete, try again';

  @override
  String walletLabelCopied(String label) {
    return 'Copied $label';
  }

  @override
  String get walletPaymentCard => 'Payment Card';

  @override
  String get walletCardNumber => 'Card Number';

  @override
  String get walletExpires => 'Expires';

  @override
  String get walletBankAccount => 'Bank Account';

  @override
  String get walletAccountNo => 'Account No.';

  @override
  String get walletCryptoWallet => 'Crypto Wallet';

  @override
  String get walletWalletAddress => 'Wallet Address';

  @override
  String get walletMembershipCard => 'Membership Card';

  @override
  String get walletMemberID => 'Member ID';

  @override
  String walletNameCardDetails(String name) {
    return '$name · Card Details';
  }

  @override
  String walletNameAccount(String name) {
    return '$name · Account';
  }

  @override
  String walletNameRecoveryPhrase(String name) {
    return '$name · Recovery Phrase';
  }

  @override
  String walletNameScanCode(String name) {
    return '$name · Scan Code';
  }

  @override
  String get walletTapCardToFlip => 'Tap card to flip';

  @override
  String get walletDetails => 'Details';

  @override
  String get walletNoMemberIDSaved => 'No member ID saved';

  @override
  String get walletNoRecoveryPhraseSaved => 'No recovery phrase saved';

  @override
  String get walletCardHolder => 'Holder';

  @override
  String get walletAccountHolder => 'Holder';

  @override
  String get walletCardNumberShort => 'Number';

  @override
  String get walletAccountNumberShort => 'Account';

  @override
  String get walletExpiryShort => 'Exp';

  @override
  String get walletBranch => 'Branch';

  @override
  String get homeOverview => 'Overview';

  @override
  String get homeWork => 'Work';

  @override
  String get homePersonal => 'Personal';

  @override
  String get homeFinance => 'Finance';

  @override
  String get homeTabAlerts => 'Alerts';

  @override
  String get homeExcellent => 'Excellent';

  @override
  String get homeScoreStrong => 'Strong';

  @override
  String get homeFair => 'Fair';

  @override
  String get homeWeak => 'Weak';

  @override
  String get homeNoDataYet => 'No data yet';

  @override
  String homeCountItemsProtected(int count) {
    return '$count items protected';
  }

  @override
  String get homeSecurityScore => 'Security Score';

  @override
  String get homeActionNeeded => 'Action needed';

  @override
  String homeWeakAndReused(int weakPlusReused) {
    return '$weakPlusReused Weak & Reused';
  }

  @override
  String get homeAuthReady => 'Auth Ready';

  @override
  String get homeSearchPasswordsTwoFa => 'Search passwords, 2FA...';

  @override
  String homeCountWorkItems(int count) {
    return '$count Work items';
  }

  @override
  String get homeWorkSecurity => 'Work Security';

  @override
  String get homeTeamAuth => 'Team Auth';

  @override
  String get homeSearchSSHAPIKeyGitHub => 'Search SSH, API Key, GitHub...';

  @override
  String homeCountPersonalItems(int count) {
    return '$count Personal items';
  }

  @override
  String get homePersonalSecurity => 'Personal Security';

  @override
  String get homeReview => 'Review';

  @override
  String homeWeakCountWeak(int weakCount) {
    return '$weakCount Weak';
  }

  @override
  String get homeSearchGmailWiFiDocs => 'Search Gmail, Wi-Fi, docs...';

  @override
  String homeCountFinanceItems(int count) {
    return '$count Finance items';
  }

  @override
  String get homeFinanceProtection => 'Finance Protection';

  @override
  String get homeSearchBankCardsWallets => 'Search bank cards, wallets...';

  @override
  String homeAlertsToResolveHighPriority(int totalIssues) {
    return '$totalIssues alerts to resolve · High priority';
  }

  @override
  String get homeActionItems => 'Action Items';

  @override
  String get homeAlerts => 'alerts';

  @override
  String get homeAllClear => 'All clear';

  @override
  String get homeActionNeededBadge => 'Action needed';

  @override
  String homeWeakCountAccounts(int weakCount) {
    return '$weakCount Accounts';
  }

  @override
  String get homeReused => 'Reused';

  @override
  String homeReusedCountAccounts(int reusedCount) {
    return '$reusedCount Accounts';
  }

  @override
  String get homeSearchWeakReusedOrBreached =>
      'Search weak, reused or breached...';

  @override
  String get homeFixPasswords => 'Fix Passwords';

  @override
  String get homeNoLoginAccountsYet => 'No login accounts yet';

  @override
  String get homeStrong => 'Strong';

  @override
  String get homeStrongPasswords => 'Strong passwords';

  @override
  String get homeUnique => 'Unique';

  @override
  String get homeUniquePasswords => 'Unique passwords';

  @override
  String get homeNotBreached => 'Not breached';

  @override
  String get homeTwoFaEnabled => '2FA enabled';

  @override
  String get homePasskeyEnabled => 'Passkey enabled';

  @override
  String get homeAllClearWave => 'All clear';

  @override
  String homeIssuesToFix(int issues) {
    return '$issues to fix';
  }

  @override
  String homeLabelHealthyTotalAccounts(String label, int healthy, int total) {
    return '$label · $healthy/$total accounts';
  }

  @override
  String get homeGeneratedPassword => 'Generated password';

  @override
  String get homeGeneral => 'General';

  @override
  String get homeEnvironment => 'Environment';

  @override
  String get homeCardholder => 'Cardholder';

  @override
  String get homeAccount => 'Account';

  @override
  String get homeSecretKey => 'Secret key';

  @override
  String get homeCardNumber => 'Card number';

  @override
  String get homePassword => 'Password';

  @override
  String get homeUpdated => 'Updated';

  @override
  String get homeCopiedCheck => 'Copied ✓';

  @override
  String get homeCopy => 'Copy';

  @override
  String get homeViewDetails => 'View details';

  @override
  String get homeNoUpdateTime => 'No update time';

  @override
  String homeDayMonthHourMinuteUpdated(
    int day,
    int month,
    String hour,
    String minute,
  ) {
    return 'Updated · $month/$day $hour:$minute';
  }

  @override
  String get homeScanning => 'Scanning...';

  @override
  String get homeCheckedCheck => 'Checked ✓';

  @override
  String get homeDisabled => 'Disabled';

  @override
  String get homeSecurityVault => 'Security Vault';

  @override
  String get homeTapTheChartForDetails => 'Tap the chart for details';

  @override
  String get homeChartTotalScore => 'Total score';

  @override
  String get homeChartNeedsAction => 'Issues';

  @override
  String get homeChartPeriodWeek => 'Week';

  @override
  String get homeChartPeriodMonth => 'Month';

  @override
  String get homeChartPeriodQuarter => 'Quarter';

  @override
  String get homeChartPeriodYear => 'Year';

  @override
  String homeChartWeekLabel(int week, int year) {
    return 'Week $week/$year';
  }

  @override
  String homeChartQuarterLabel(int quarter, int year) {
    return 'Quarter $quarter/$year';
  }

  @override
  String homeChartYearLabel(int year) {
    return 'Year $year';
  }

  @override
  String homeChartMonthYear(int month, int year) {
    return 'Month $month/$year';
  }

  @override
  String homeChartScoreIssues(String score, int issues) {
    return 'Total score $score · $issues issues to fix';
  }

  @override
  String get homeChartHistoryStartsThisMonth => 'History starts this month';

  @override
  String homeChartMonthLabel(int month, int year) {
    return 'Month $month/$year';
  }

  @override
  String homeChartYearTimeline(int year) {
    return 'Monthly security score · $year';
  }

  @override
  String get homeBack => 'Back';

  @override
  String get homeSwipe => 'Swipe';

  @override
  String get homeViewAll => 'View all';

  @override
  String get homeNoTwoFaYet => 'No 2FA yet';

  @override
  String get homeCopied => 'Copied';

  @override
  String get homePIN => 'PIN';

  @override
  String get homeNew => 'New';

  @override
  String get homeQuickGen => 'Quick Gen';

  @override
  String get home6DigitRandom => '6-digit random';

  @override
  String get homeRandom => 'Random';

  @override
  String get homeFrequentlyUsed => 'Frequently used';

  @override
  String get homeNoFrequentItemsYet => 'No frequent items yet';

  @override
  String get homeRecentActivity => 'Recent Activity';

  @override
  String get homeCustomizeTitle => 'Customize Home';

  @override
  String get homeCollapse => 'Collapse';

  @override
  String get homeExpand => 'Expand';

  @override
  String customizeWaveChartAndAlerts(int alertsCount) {
    return 'Wave chart & $alertsCount alerts';
  }

  @override
  String get customizeSearchAndQRScan => 'Search & QR Scan';

  @override
  String get customizeFindLoginsTwoFaAndKeys => 'Find logins, 2FA & keys';

  @override
  String get customizeFavorites => 'Favorites';

  @override
  String customizeFavCountPinnedAccounts(int favCount) {
    return '$favCount pinned accounts';
  }

  @override
  String get customizeLiveTwoFaCode => 'Live 2FA Code';

  @override
  String get customizeLiveTOTPCountdownAnd1 =>
      'Live TOTP countdown & 1-tap copy';

  @override
  String get customizeQuickGenerator => 'Quick Generator';

  @override
  String get customizeGenerateAndCopyRightOn => 'Generate & copy right on Home';

  @override
  String get customizeRecentlyCreatedAndEditedItems =>
      'Recently created & edited items';

  @override
  String get customizeFrequent => 'Frequent';

  @override
  String get customizeQuickAccessItemsFromYour =>
      'Quick-access items from your vault';

  @override
  String get customizeHomeTitle => 'Customize Home';

  @override
  String get customizeToggleAndReorderWidgets => 'Toggle & reorder widgets';

  @override
  String get customizeChooseVisibleCardsAndReorder =>
      'Choose visible cards and reorder your Home view.';

  @override
  String customizeEnabledCountTotalOn(int enabledCount, int total) {
    return '$enabledCount / $total on';
  }

  @override
  String get customizeResetToDefaults => 'Reset to defaults';

  @override
  String get searchSearchPasswordsTwoFaCardsNotes =>
      'Search passwords, 2FA, cards, notes...';

  @override
  String get searchClearHistory => 'Clear history';

  @override
  String get searchNoRecentSearches => 'No recent searches.';

  @override
  String get searchBrowseByCategory => 'Browse by category';

  @override
  String get searchTwoFaCodes => '2FA Codes';

  @override
  String searchCountCodes(int count) {
    return '$count codes';
  }

  @override
  String get searchBanks => 'Banks';

  @override
  String searchCountAccounts(int count) {
    return '$count accounts';
  }

  @override
  String searchCountCards(int count) {
    return '$count cards';
  }

  @override
  String get searchCrypto => 'Crypto';

  @override
  String searchCountWallets(int count) {
    return '$count wallets';
  }

  @override
  String get searchLocked => 'Locked';

  @override
  String searchCountDocs(int count) {
    return '$count docs';
  }

  @override
  String get searchSmartSuggestions => 'Smart Suggestions';

  @override
  String get searchWeakAndReusedPasswords => 'Weak & reused passwords';

  @override
  String get searchNothingToReview => 'Nothing to review';

  @override
  String searchItemsToReview(int totalIssues) {
    return '$totalIssues items to review';
  }

  @override
  String get searchFrequentAndFavorites => 'Frequent & Favorites';

  @override
  String searchCountPinnedItems(int count) {
    return '$count pinned items';
  }

  @override
  String searchTotalQueryResultsFor(int total, String query) {
    return '$total results for \"$query\"';
  }

  @override
  String get searchBestMatch => 'Best match';

  @override
  String get searchBestMatchExact => 'Best match';

  @override
  String get searchCopyPassword => 'Copy password';

  @override
  String searchACCOUNTSAndKEYS(int count) {
    return 'ACCOUNTS & KEYS ($count)';
  }

  @override
  String searchCountVAULTDOCUMENTS(int count) {
    return 'VAULT+ DOCUMENTS ($count)';
  }

  @override
  String get searchVaultPlusEncrypted => 'Vault+ · Encrypted';

  @override
  String get syncConflictTitleShort => 'Two different versions';

  @override
  String get syncNoPendingSyncConflicts => 'No pending sync conflicts.';

  @override
  String get syncSimulate409Conflict => 'Simulate 409 Conflict';

  @override
  String get syncUnknownTime => 'Unknown time';

  @override
  String syncDayMonthYearHourMinute(
    int day,
    int month,
    int year,
    String hour,
    String minute,
  ) {
    return '$month/$day/$year · $hour:$minute';
  }

  @override
  String get syncThisItemWasModifiedOn =>
      'This item was modified on 2 devices while offline.';

  @override
  String get syncVersionOnThisDevice => 'Version on This Device';

  @override
  String get syncAndroidMobile => 'Android · Mobile';

  @override
  String get syncCloudVersion => 'Cloud Version';

  @override
  String get syncCloudSync => 'Cloud sync';

  @override
  String get syncApplySelectedVersion => 'Apply Selected Version';

  @override
  String get syncKeepBothAs2Separate => 'Keep Both as 2 Separate Items';

  @override
  String get syncSelected => 'Selected';

  @override
  String get syncSelect => 'Select';

  @override
  String vaultNameCopied(String name) {
    return 'Copied $name';
  }

  @override
  String get vaultFolderName => 'Folder name';

  @override
  String get vaultCreate => 'Create';

  @override
  String get vaultVault => 'Vault';

  @override
  String get vault0SavedItems => '0 saved items';

  @override
  String get vaultYourVaultIsEmpty => 'Your vault is empty';

  @override
  String get vaultStartStoringYourFirstPasswords =>
      'Start storing your first passwords, payment cards, and security keys in seconds.';

  @override
  String get vaultAddFirstItem => 'Add first item';

  @override
  String get vaultVaultItems => 'Vault Items';

  @override
  String vaultEncryptedItemsAES256(int count) {
    return '$count items in your vault';
  }

  @override
  String get vaultQuickSearchInVault => 'Quick search in vault...';

  @override
  String get vaultPinnedCategories => 'Pinned Categories';

  @override
  String get vaultCustomize => 'Customize';

  @override
  String get vaultAllItemTypes => 'All Item Types';

  @override
  String get vaultIdentitiesAPIsCryptoWalletsServers =>
      'Identities, APIs, Crypto wallets, Servers...';

  @override
  String get vaultNew => '+ New';

  @override
  String get vaultAccountsAndPasswords => 'Accounts & passwords';

  @override
  String get vaultCardsAndPayments => 'Cards & payments';

  @override
  String get vaultAccountsAndBanks => 'Accounts & banks';

  @override
  String get vaultNotesAndDocuments => 'Notes & documents';

  @override
  String get vaultPersonalDetails => 'Personal details';

  @override
  String get vaultWiFiNetworks => 'Wi-Fi networks';

  @override
  String get vaultSavedItems => 'Saved items';

  @override
  String vaultCountSubtitleItems(int count, String subtitle) {
    return '$count items · $subtitle';
  }

  @override
  String get vaultUnpin1ItemBeforeAdding =>
      'Unpin 1 item before adding another (max 4)';

  @override
  String get vaultChooseUpTo4Items => 'Choose up to 4 items to show';

  @override
  String get vaultPinned => 'Pinned';

  @override
  String get vaultDragARowToReorder =>
      'Drag a row to reorder · saved automatically';

  @override
  String get vaultPrimary => 'Primary';

  @override
  String get vaultTile1 => 'Tile 1';

  @override
  String get vaultTile2 => 'Tile 2';

  @override
  String get vaultFullStrip => 'Full strip';

  @override
  String vaultCountSlotTagItems(int count, String slotTag) {
    return '$count items · $slotTag';
  }

  @override
  String get vaultCategories => 'Categories';

  @override
  String get vaultUnpin1ToAdd => 'Unpin 1 to add';

  @override
  String get vaultRecentlyDeleted => 'Recently Deleted';

  @override
  String vaultItemTypesCount(int count) {
    return '16 item types · $count items';
  }

  @override
  String get vaultPopular => 'Popular';

  @override
  String get vaultFinanceAndMemberships => 'Finance & Memberships';

  @override
  String get vaultDocumentsAndPersonal => 'Documents & Personal';

  @override
  String get vaultDeveloperAndNetwork => 'Developer & Network';

  @override
  String get vaultRestoreDeletedItemsWithin30 =>
      'Restore deleted items within 30 days';

  @override
  String vaultCountAll(int count) {
    return 'All ($count)';
  }

  @override
  String vaultCountLogins(int count) {
    return 'Logins ($count)';
  }

  @override
  String vaultAPIAndKey(int count) {
    return 'API & Key ($count)';
  }

  @override
  String vaultCountServers(int count) {
    return 'Servers ($count)';
  }

  @override
  String get vaultEndToEndAES256 => 'Protected securely';

  @override
  String get vaultNoMatchingItemsInFolder => 'No matching items in folder';

  @override
  String get vaultQuickAccess => 'Quick Access';

  @override
  String get vaultMoreInFolder => 'More in Folder';

  @override
  String get vaultCardNumbersExpiryAndCVV => 'Card numbers, expiry & CVV';

  @override
  String get vaultAccountNumbersSWIFTAndBranch =>
      'Account numbers, SWIFT & branch';

  @override
  String get vaultWalletAddressesAndRecoveryPhrases =>
      'Wallet addresses & recovery phrases';

  @override
  String get vaultMemberIDsAndFastScan => 'Member IDs & fast-scan barcodes';

  @override
  String get vaultPassportsAndTravelDocuments => 'Passports & travel documents';

  @override
  String get vaultNationalIDAndIdentityCards => 'National ID & identity cards';

  @override
  String get vaultNationalAndInternationalLicenses =>
      'National & international licenses';

  @override
  String get vaultHealthInsuranceBloodTypeAnd =>
      'Health insurance, blood type & emergency contact';

  @override
  String get vaultRecoveryKeysSafeCodesAnd =>
      'Recovery keys, safe codes & private notes';

  @override
  String get vaultAddressAndContactAutofillProfiles =>
      'Address & contact autofill profiles';

  @override
  String get vaultSoftwareLicenseKeysAndSubscriptions =>
      'Software license keys & subscriptions';

  @override
  String get vaultPublicKeysPrivateKeysAnd =>
      'Public keys, private keys & fingerprints';

  @override
  String get vaultSecretTokensWebhookSecretsAnd =>
      'Secret tokens, webhook secrets & OAuth keys';

  @override
  String get vaultIPsSSHPortsRootCredentials =>
      'IPs, SSH ports, root credentials & databases';

  @override
  String get vaultSSIDsPasswordsAndQRSharing => 'SSIDs, passwords & QR sharing';

  @override
  String get vaultSavedPassports => 'Saved Passports';

  @override
  String get vaultIdentityCards => 'Identity Cards';

  @override
  String get vaultAvailableLicenses => 'Available Licenses';

  @override
  String get vaultHealthRecords => 'Health Records';

  @override
  String get vaultAllNotes => 'All Notes';

  @override
  String get vaultAutofillProfiles => 'Autofill Profiles';

  @override
  String get vaultActiveLicenses => 'Active Licenses';

  @override
  String get vaultAuthenticationKeys => 'Authentication Keys';

  @override
  String get vaultTokensAndAPIKeys => 'Tokens & API Keys';

  @override
  String get vaultServerInfrastructure => 'Server Infrastructure';

  @override
  String get vaultSavedNetworks => 'Saved Networks';

  @override
  String get vaultChecking => 'Checking';

  @override
  String get vaultSavings => 'Savings';

  @override
  String get vaultValid => 'Valid';

  @override
  String get vaultExpiring => 'Expiring';

  @override
  String get vaultChipID => 'Chip ID';

  @override
  String get vaultClassB2 => 'Class B2';

  @override
  String get vaultInsurance => 'Insurance';

  @override
  String get vaultRecovery => 'Recovery';

  @override
  String get vaultDeveloper => 'Developer';

  @override
  String get vaultUtilitiesAndDesign => 'Utilities & Design';

  @override
  String get vaultInfraAndGit => 'Infra & Git';

  @override
  String get vaultOffice => 'Office';

  @override
  String get vaultHome => 'Home';

  @override
  String vaultNoItemsYet(String kindLabel) {
    return 'No $kindLabel items yet';
  }

  @override
  String get vaultAddItem => 'Add Item';

  @override
  String get vaultAutomaticRenewalReminder6Months =>
      'Automatic renewal reminder 6 months before passport expiry.';

  @override
  String vaultCountExpiring(int count) {
    return 'Expiring ($count)';
  }

  @override
  String vaultCountDeveloper(int count) {
    return 'Developer ($count)';
  }

  @override
  String vaultCountFinance(int count) {
    return 'Finance ($count)';
  }

  @override
  String get vaultTrashRecentlyDeleted => 'Recently Deleted';

  @override
  String get vaultPermanentlyPurgedAfter30Days =>
      'Permanently purged after 30 days';

  @override
  String get vaultEmptyTrashTitle => 'Empty trash?';

  @override
  String vaultAllItemsInTrashWill(int count) {
    return 'All $count items in Trash will be permanently deleted and cannot be undone.';
  }

  @override
  String get vaultEmptyTrashAction => 'Empty Trash';

  @override
  String get vaultTrashEmptied => 'Trash emptied';

  @override
  String get vaultPendingRestore => 'Pending Restore';

  @override
  String get vaultNoDeletedItems => 'No deleted items';

  @override
  String get vaultDeletedItemsRemainSafelyHere =>
      'Deleted items remain safely here for 30 days before permanent purge.';

  @override
  String get vaultDeleted => 'Deleted';

  @override
  String vaultDaysDLeft(int days) {
    return '${days}d left';
  }

  @override
  String get vaultDeleteItemPermanently => 'Delete item permanently?';

  @override
  String vaultWillBePermanentlyDeletedAnd(String name) {
    return '\"$name\" will be permanently deleted and cannot be recovered.';
  }

  @override
  String get vaultDeleteForeverConfirm => 'Delete Forever';

  @override
  String get vaultRestoredItemsReturnToTheir =>
      'Restored items return to their original folder and sync immediately across your devices.';

  @override
  String get generator6Digits => '6 digits';

  @override
  String get generatorADVANCEDRULES => 'ADVANCED RULES';

  @override
  String get generatorAvoidAa11InARow => 'Avoid aa, 11, ## in a row';

  @override
  String get generatorAvoidAmbiguousCharacters => 'Avoid ambiguous characters';

  @override
  String get generatorCHARACTERSETS => 'CHARACTER SETS';

  @override
  String get generatorCapitalizeWords => 'Capitalize words';

  @override
  String generatorChars(int outputLength) {
    return '$outputLength chars';
  }

  @override
  String get generatorCopyUsePassword => 'Copy & Use Password';

  @override
  String generatorDigits(int pinLength) {
    return '$pinLength digits';
  }

  @override
  String get generatorDigits2 => 'Digits';

  @override
  String get generatorEFFPassphrase => 'EFF Passphrase';

  @override
  String get generatorExclude0O1LI => 'Exclude 0, O, 1, l, I';

  @override
  String get generatorIncludeNumber => 'Include number';

  @override
  String get generatorLENGTH => 'LENGTH';

  @override
  String get generatorLegacySystemCompatibility =>
      'Legacy system compatibility';

  @override
  String get generatorLowercase => 'Lowercase';

  @override
  String get generatorMax => 'Max';

  @override
  String get generatorMemorable => 'Memorable';

  @override
  String get generatorNoAdjacentDuplicates => 'No adjacent duplicates';

  @override
  String get generatorPIN => 'PIN';

  @override
  String get generatorPassword => 'Password';

  @override
  String get generatorPasswordGenerator => 'Password Generator';

  @override
  String get generatorQUICKPRESETS => 'QUICK PRESETS';

  @override
  String get generatorQuickDashboard => 'Quick dashboard';

  @override
  String get generatorRandomPassword => 'Random Password';

  @override
  String get generatorSpace => 'Space';

  @override
  String get generatorStandard => 'Standard';

  @override
  String get generatorStartWithLetter => 'Start with letter';

  @override
  String get generatorStrong => 'Strong';

  @override
  String get generatorSymbolCharacterSet => 'Symbol character set';

  @override
  String get generatorSymbolPresetBasicLabel => 'Basic (!@#)';

  @override
  String get generatorSymbolPresetBasicShortLabel => 'Basic';

  @override
  String get generatorSymbolPresetFullLabel => '!@#\$%&*?';

  @override
  String get generatorSymbolPresetFullShortLabel => 'Full';

  @override
  String get generatorSymbolPresetUrlSafe => 'URL-safe';

  @override
  String get generatorSymbols => 'Symbols';

  @override
  String get generatorUppercase => 'Uppercase';

  @override
  String get generatorWORDS => 'WORDS';

  @override
  String generatorWords(int words) {
    return '$words words';
  }

  @override
  String get totp2FAAuthenticator => '2FA Authenticator';

  @override
  String get totp2FAQRCodeRecognized => '2FA QR Code Recognized';

  @override
  String get totpAlignThe2FAQRCodeInside =>
      'Align the 2FA QR code inside the frame';

  @override
  String get totpAllAccounts => 'All accounts';

  @override
  String get totpAttachThis2FACodeToA =>
      'Attach this 2FA code to a saved login';

  @override
  String totpAttachTo(String name) {
    return 'Attach to $name';
  }

  @override
  String get totpAutoMatched => 'Auto-matched';

  @override
  String get totpBase32SecretOrOtpauthURI => 'Base32 secret or otpauth:// URI';

  @override
  String get totpCameraPermissionIsOffEnableIt =>
      'Camera permission is off. Enable it in system Settings > Apps > OpenVault > Permissions > Camera, or enter the key manually below.';

  @override
  String get totpCameraUnavailableOnThisDeviceEnter =>
      'Camera unavailable on this device. Enter the key manually below.';

  @override
  String get totpChange => 'Change';

  @override
  String get totpChooseAnAccountToSaveThe =>
      'Choose an account to save the scanned authenticator key';

  @override
  String get totpChooseAnotherLoginAccount => 'Choose another login account';

  @override
  String get totpClipboardIsEmptyEnterKeyManually =>
      'Clipboard is empty — enter key manually';

  @override
  String totpCodes(int listItemsLength) {
    return '$listItemsLength codes';
  }

  @override
  String get totpContinueToLink => 'Continue to link';

  @override
  String totpCopied2FAAutoClearsIn20s(String name) {
    return 'Copied $name 2FA · auto-clears in 20s';
  }

  @override
  String get totpCopy => 'Copy';

  @override
  String totpCreateANewItemWithThis(String issuerName) {
    return 'Create a new $issuerName item with this 2FA key saved';
  }

  @override
  String get totpCreateNewItem => 'Create new item';

  @override
  String get totpCreateNewLoginItem => 'Create new login item';

  @override
  String get totpEnterSecretKeyManually => 'Enter secret key manually';

  @override
  String get totpExpiresIn => 'Expires in';

  @override
  String get totpHas2FAOverwrite => 'Has 2FA (overwrite)';

  @override
  String get totpInvalid2FASecretOrOtpauthURI =>
      'Invalid 2FA secret or otpauth:// URI';

  @override
  String get totpLink2FACode => 'Link 2FA Code';

  @override
  String get totpLinkingOption => 'Linking option';

  @override
  String get totpNo2FACodesYet => 'No 2FA codes yet';

  @override
  String get totpNo2FAYet => 'No 2FA yet';

  @override
  String get totpPasteURIKeyFromClipboard => 'Paste URI / Key from Clipboard';

  @override
  String get totpScan2FAQRCode => 'Scan 2FA QR Code';

  @override
  String get totpSearchServiceOrEmail => 'Search service or email...';

  @override
  String get totpTapAnyRowToCopyIts => 'Tap any row to copy its 2FA code';

  @override
  String get totpTryAnotherKeyword => 'Try another keyword.';

  @override
  String get totpUpdateExistingAccount => 'Update existing account';

  @override
  String get vaultPlus12CharsRecommended => '12+ chars recommended';

  @override
  String get vaultPlus15MinuteCooldown => '15-minute cooldown';

  @override
  String get vaultPlus15MinuteCooldownAfter5Wrong =>
      '15-minute cooldown after 5 wrong attempts';

  @override
  String get vaultPlus32CharacterRecoveryKey => '32-character recovery key';

  @override
  String get vaultPlusAES256GCMLocked => 'Locked';

  @override
  String get vaultPlusAES256Offline => 'Offline';

  @override
  String get vaultPlusAdd => 'Add';

  @override
  String get vaultPlusAddDocument => 'Add document';

  @override
  String get vaultPlusAddChooseContent => 'Choose what to add';

  @override
  String get vaultPlusCaptureDocument => 'Capture document';

  @override
  String get vaultPlusAddPDFsGalleryPhotosRAMCamera =>
      'Add PDFs, photos, document scans, or notes.';

  @override
  String get vaultPlusAddToVault => 'Add to Vault+';

  @override
  String get vaultPlusAlignDocumentInsideFrameNeverSaved =>
      'Align document inside frame — never saved to Photos';

  @override
  String get vaultPlusAllFolders => 'All folders';

  @override
  String get vaultPlusAtLeast12Characters => 'At least 12 characters';

  @override
  String get vaultPlusAuthenticationPassphrase => 'Authentication & Passphrase';

  @override
  String get vaultPlusAutoLockAfter => 'Auto-lock after';

  @override
  String get vaultPlusAvailableOffline => 'Available offline';

  @override
  String get vaultPlusAvailableOffline2 => 'Available offline';

  @override
  String get vaultPlusBiometricAuthenticationFailedOrUnavailable =>
      'Biometric authentication failed or unavailable';

  @override
  String get vaultPlusBiometricUnlock => 'Biometric unlock';

  @override
  String get vaultPlusBlockScreenshotsRecordingInVault =>
      'Block screenshots & recording in Vault+';

  @override
  String get vaultPlusBrowseSystemFilesSAF => 'Browse system files (SAF)';

  @override
  String get vaultPlusCannotBeUndone => 'Cannot be undone';

  @override
  String get vaultPlusCaptureDirectlyIntoRAMNeverSaved =>
      'Capture and save to Vault+';

  @override
  String get vaultPlusCaptureToRAM => 'Capture document';

  @override
  String get vaultPlusChangeMasterPassphrase => 'Change master passphrase';

  @override
  String get vaultPlusChangeVaultPassphrase => 'Change Vault+ Passphrase';

  @override
  String get vaultPlusChooseDestinationFolder => 'Choose destination folder';

  @override
  String get vaultPlusChoosePDFDocumentsOrRecords =>
      'Add a PDF file from your device';

  @override
  String get vaultPlusChoosePhotos => 'Choose photos';

  @override
  String get vaultPlusClose => 'Close';

  @override
  String get vaultPlusCloudOnly => 'Cloud only';

  @override
  String get vaultPlusConfirmNewPassphrase => 'Confirm new passphrase';

  @override
  String get vaultPlusConfirmPassphrase => 'Confirm passphrase';

  @override
  String get vaultPlusContainedFilesRemainSafeInRoot =>
      'Contained files remain safe in Root folder';

  @override
  String get vaultPlusContinue => 'Continue';

  @override
  String get vaultPlusContinueToVault => 'Continue to Vault+';

  @override
  String get vaultPlusCooldownActive15MinLockAfter =>
      'Cooldown active (15 min lock after repeated failures)';

  @override
  String get vaultPlusCopiedRecoveryKey => 'Copied recovery key';

  @override
  String get vaultPlusCopyKey => 'Copy key';

  @override
  String get vaultPlusCreateAnIndependentPassphraseForYour =>
      'Create an independent passphrase for your Personal Safe. A 64-byte SafeKey is generated and wrapped locally.';

  @override
  String get vaultPlusCreateFolder => 'Create folder';

  @override
  String get vaultPlusCreateNewFolder => 'Create new folder';

  @override
  String get vaultPlusCreateNewFolderMove => 'Create new folder & Move';

  @override
  String get vaultPlusCreateVaultGetRecoveryKey =>
      'Create Vault+ & Get Recovery Key';

  @override
  String get vaultPlusCreated => 'Created';

  @override
  String get vaultPlusCurrentPassphrase => 'Current passphrase';

  @override
  String get vaultPlusCurrentPassphraseDoesNotMatch =>
      'Current passphrase does not match';

  @override
  String get vaultPlusDangerZone => 'Danger zone';

  @override
  String vaultPlusDecryptedBytesInRAM(int bytesLength) {
    return 'Document opened ($bytesLength bytes).';
  }

  @override
  String get vaultPlusDeleteFile => 'Delete file';

  @override
  String get vaultPlusDeleteFolder => 'Delete folder';

  @override
  String get vaultPlusDeleteForever => 'Delete forever';

  @override
  String get vaultPlusDocumentDetails => 'Document details';

  @override
  String get vaultPlusDocumentTitle => 'Document title';

  @override
  String get vaultPlusDocuments => 'documents';

  @override
  String get vaultPlusDocumentsFolders => 'Documents & Folders';

  @override
  String get vaultPlusDownload => 'Download';

  @override
  String get vaultPlusDownloadDecryptInRAMNoPlaintext => 'Open the document';

  @override
  String get vaultPlusDownloadDecryptRAM => 'Open document';

  @override
  String get vaultPlusEditingADocumentNoteDoesNot =>
      'Editing a document note does not sync to the server yet in this build.';

  @override
  String get vaultPlusEmergencyRecoveryKey => 'Emergency Recovery Key';

  @override
  String get vaultPlusEncryptedContainerMetadata =>
      'Encrypted container metadata';

  @override
  String get vaultPlusEncryptedLocallyWithAES256GCM =>
      'Documents are protected in Vault+';

  @override
  String get vaultPlusEncryptedLocallyWithAES256GCM2 =>
      'Documents are protected in Vault+';

  @override
  String get vaultPlusEncryptedQuickNote => 'Note';

  @override
  String get vaultPlusEncryptedQuickNote2 => 'New note';

  @override
  String get vaultPlusEnterRecoveryKey => 'Enter recovery key';

  @override
  String get vaultPlusEnterVaultMasterPassphrase =>
      'Enter Vault+ master passphrase';

  @override
  String get vaultPlusEnterYour32CharRecoveryKey =>
      'Enter your 32-char recovery key to unlock and set a new Vault+ passphrase.';

  @override
  String get vaultPlusEraseAllFilesFoldersKeys =>
      'Erase all files, folders & keys';

  @override
  String get vaultPlusFailed => 'Failed';

  @override
  String get vaultPlusFair => 'Fair';

  @override
  String get vaultPlusFavorite => 'Favorite';

  @override
  String get vaultPlusFavorites => 'Favorites';

  @override
  String get vaultPlusFilesAreEncryptedLocallyOnDevice =>
      'Documents are protected in Vault+';

  @override
  String vaultPlusFilesFolders(int documentsLength, int foldersLength) {
    return '$documentsLength files | $foldersLength Folders';
  }

  @override
  String get vaultPlusFilesFolders2 => 'Files & Folders';

  @override
  String get vaultPlusFolderName => 'Folder name';

  @override
  String vaultPlusFolders(int foldersLength) {
    return '$foldersLength folders';
  }

  @override
  String get vaultPlusFoldersSyncEncryptedAcrossYourSigned =>
      'Folders appear on your signed-in devices.';

  @override
  String get vaultPlusForgotPassphrase => 'Forgot passphrase?';

  @override
  String get vaultPlusGenerateNewRecoveryKeyAfterRecovery =>
      'Generate new recovery key after recovery';

  @override
  String get vaultPlusGood => 'Good';

  @override
  String get vaultPlusGroupDocumentsIntoAnEncryptedFolder =>
      'Create a folder to organize';

  @override
  String get vaultPlusGroupRelatedVaultDocumentsTogether =>
      'Group related Vault+ documents together';

  @override
  String get vaultPlusISavedMyRecoveryKeyIn =>
      'I saved my Recovery Key in a safe place';

  @override
  String get vaultPlusIncorrectVaultPassphrase => 'Incorrect Vault+ passphrase';

  @override
  String get vaultPlusInitializeSafeKey => 'Initialize SafeKey';

  @override
  String get vaultPlusCheckingSafeTitle => 'Checking your Vault+ safe';

  @override
  String get vaultPlusCheckingSafeBody =>
      'Confirming with the server whether your safe already exists. Your existing safe and documents are not changed.';

  @override
  String get vaultPlusCheckingSafeFailed =>
      'Could not check your safe on the server. Check your connection and try again — do not initialize a new safe; your existing safe is untouched.';

  @override
  String get vaultPlusInvalidRecoveryKey => 'Invalid recovery key';

  @override
  String get vaultPlusIsolatedDocumentSpace => 'Isolated document space';

  @override
  String get vaultPlusItems => 'items';

  @override
  String get vaultPlusLocalAES256 => 'Vault+';

  @override
  String get vaultPlusLocalAES256GCM => 'Vault+';

  @override
  String get vaultPlusLocallyEncryptedPrivateNote =>
      'Locally encrypted private note';

  @override
  String get vaultPlusLock => 'Lock';

  @override
  String get vaultPlusLockImmediatelyWhenLeavingVault =>
      'Lock immediately when leaving Vault+';

  @override
  String get vaultPlusLockOnExit => 'Lock on exit';

  @override
  String get vaultPlusLockoutOnFailedAttempts => 'Lockout on failed attempts';

  @override
  String get vaultPlusMIMEType => 'MIME type';

  @override
  String get vaultPlusMasterPassword => 'Master Password';

  @override
  String vaultPlusMin(int mins) {
    return '$mins min';
  }

  @override
  String vaultPlusMove(String title) {
    return 'Move \"$title\"';
  }

  @override
  String get vaultPlusMoveToFolder => 'Move to folder';

  @override
  String get vaultPlusMultipleIncorrectPassphrasesDetectedWaitFor =>
      'Multiple incorrect passphrases detected. Wait for the timer or recover with your key.';

  @override
  String get vaultPlusNeverShareThisKeyOpenVaultCannot =>
      'Never share this key. OpenVault cannot reset it for you.';

  @override
  String get vaultPlusNewFolder => 'New Folder';

  @override
  String get vaultPlusNewMasterPassphrase => 'New master passphrase';

  @override
  String get vaultPlusNewPassphrase => 'New passphrase';

  @override
  String get vaultPlusNoDiskWriteRAMOnly => 'Not saved';

  @override
  String get vaultPlusNoDocumentsInVaultYet => 'No documents in Vault+ yet';

  @override
  String get vaultPlusNoMatchingDocuments => 'No matching documents';

  @override
  String vaultPlusNote(String title) {
    return 'Note · $title';
  }

  @override
  String get vaultPlusNoteTitle => 'Note title';

  @override
  String get vaultPlusOfflineStorage => 'Offline storage';

  @override
  String get vaultPlusOnboardingSlide1Body =>
      'Store your most sensitive documents — national IDs, passports, driver licenses, medical PDFs, and private photos (up to 5 MB per file).';

  @override
  String get vaultPlusOnboardingSlide1Title => 'Isolated Personal Safe';

  @override
  String get vaultPlusOnboardingSlide2Body =>
      'Vault+ has its own password, separate from your main vault. Documents are protected before upload.';

  @override
  String get vaultPlusOnboardingSlide2Title =>
      'Independent SafeKey Architecture';

  @override
  String get vaultPlusOnboardingSlide3Body =>
      'Screenshot blocking, smart auto-lock, 15-minute cooldown after 5 wrong attempts, and offline recovery.';

  @override
  String get vaultPlusOnboardingSlide3Title => 'Active Multi-Layer Defense';

  @override
  String get vaultPlusOnboardingSlide4Body =>
      'Set a dedicated master passphrase now. Biometric unlock can be toggled anytime in Vault+ Settings.';

  @override
  String get vaultPlusOnboardingSlide4Title => 'Ready to Create Vault+';

  @override
  String get vaultPlusOpenFolder => 'Open folder';

  @override
  String get vaultPlusOriginalSize => 'Original size';

  @override
  String get vaultPlusPDFDocument => 'PDF Document';

  @override
  String get vaultPlusPassphraseMustBeAtLeast8 =>
      'Passphrase must be at least 8 characters';

  @override
  String get vaultPlusPassphraseStandard => 'Passphrase standard';

  @override
  String get vaultPlusPassphrasesDoNotMatch => 'Passphrases do not match';

  @override
  String get vaultPlusPermanentlyDeleteVault => 'Permanently delete Vault+';

  @override
  String get vaultPlusPhotoFromLibrary => 'Photo from Library';

  @override
  String get vaultPlusPickPhotosFromBuiltInSecure =>
      'Choose a photo from your device';

  @override
  String get vaultPlusQuickUnlockAfterSetup => 'Quick unlock after setup';

  @override
  String get vaultPlusR2D1Data => 'R2 & D1 data';

  @override
  String get vaultPlusRAMOnly => 'Not saved';

  @override
  String get vaultPlusRAMPrivateCamera => 'Capture document';

  @override
  String get vaultPlusReEnterMasterPassphrase => 'Re-enter master passphrase';

  @override
  String get vaultPlusReWrapSafeKeyWithANew =>
      'Re-wrap SafeKey with a new passphrase';

  @override
  String get vaultPlusRecentPDFs => 'Recent PDFs';

  @override
  String get vaultPlusOfflineRecovery => 'Offline recovery';

  @override
  String get vaultPlusRecoverVault => 'Recover Vault+';

  @override
  String get vaultPlusRecoverWithKey => 'Recover with Key';

  @override
  String get vaultPlusRecoverWithRecoveryKey => 'Recover with Recovery Key';

  @override
  String get vaultPlusRecoveryKeyIsNotAvailableIn =>
      'Recovery key is not available in this session. You cannot continue until a real key is generated.';

  @override
  String get vaultPlusRegenerateKey => 'Regenerate key';

  @override
  String get vaultPlusRecoveryKeyAlreadyExists =>
      'This account already has a Recovery Key';

  @override
  String get vaultPlusRecoveryKeyAlreadyExistsBody =>
      'For security the app does not store the key in plain text, so it cannot be shown again. Use the copy you saved.';

  @override
  String get vaultPlusRegenerateKeyConfirmTitle => 'Regenerate Recovery Key?';

  @override
  String get vaultPlusRegenerateKeyConfirmBody =>
      'The old key will stop working. Only regenerate if you lost the old key and are ready to save the new one.';

  @override
  String get vaultPlusRemoveFavorite => 'Remove favorite';

  @override
  String get vaultPlusRename => 'Rename';

  @override
  String get vaultPlusRenameDocument => 'Rename document';

  @override
  String get vaultPlusRenameFolder => 'Rename folder';

  @override
  String get vaultPlusResetVault => 'Reset Vault+';

  @override
  String get vaultPlusResetVaultSubtitle =>
      'Delete all data to create a new safe';

  @override
  String get vaultPlusRoot => 'Root';

  @override
  String get vaultPlusRootFolderVault => 'Root folder (Vault+)';

  @override
  String get vaultPlusSafeKey => 'SafeKey';

  @override
  String get vaultPlusSaveForOffline => 'Save for offline';

  @override
  String get vaultPlusSaveNote => 'Save note';

  @override
  String get vaultPlusSavePrintPDF => 'Save / Print PDF';

  @override
  String get vaultPlusScreenCaptureProtection => 'Screen capture protection';

  @override
  String get vaultPlusSearchVaultDocuments => 'Search Vault+ documents...';

  @override
  String get vaultPlusSecureNoteContent => 'Secure note content';

  @override
  String get vaultPlusSecurityAutoLock => 'Security & Auto-lock';

  @override
  String get vaultPlusSecurityPassphrasePreferences =>
      'Security & passphrase preferences';

  @override
  String get vaultPlusSetUpNow => 'Set up now';

  @override
  String get vaultPlusShowAll => 'Show all';

  @override
  String get vaultPlusStrong => 'Strong';

  @override
  String get vaultPlusSystemFilePickerIsNotConnected =>
      'System file picker is not connected yet';

  @override
  String get vaultPlusSystemFiles => 'System files';

  @override
  String get vaultPlusTheSystemCameraIsNotConnected =>
      'The system camera is not connected in this build yet, so capture is unavailable. OpenVault does not substitute a fake photo.';

  @override
  String get vaultPlusThisBuildCannotReadPhotosPDFs =>
      'This build cannot read photos/PDFs from the device yet, so no sample files are shown and nothing fake is imported into Vault+.';

  @override
  String get vaultPlusThisErasesAllFilesFoldersAnd =>
      'This erases all files, folders, and SafeKey from device and cloud storage.';

  @override
  String get vaultPlusTimeRemainingUntilAutoUnlock =>
      'Time remaining until auto-unlock';

  @override
  String get vaultPlusTitle => 'Title';

  @override
  String get vaultPlusTooManyAttempts => 'Too many attempts';

  @override
  String get vaultPlusTopLevelOfTheSafe => 'Top level of the safe';

  @override
  String get vaultPlusTryAnotherKeywordOrClearActive =>
      'Try another keyword or clear active filters.';

  @override
  String get vaultPlusUnableToDeleteFile => 'Unable to delete file.';

  @override
  String get vaultPlusUnableToDownloadDecryptFile =>
      'Unable to download & decrypt file.';

  @override
  String get vaultPlusUnableToUploadEncryptedNote =>
      'Unable to upload encrypted note.';

  @override
  String get vaultPlusUnlockWithBiometrics => 'Unlock with Biometrics';

  @override
  String get vaultPlusUnlocked => 'Unlocked';

  @override
  String get vaultPlusUpdateDisplayName => 'Update display name';

  @override
  String get vaultPlusUpdatePassphrase => 'Update passphrase';

  @override
  String get vaultPlusUpdateYourSafePassphraseSafeKeyIs =>
      'Update your safe passphrase. SafeKey is re-wrapped locally on device.';

  @override
  String get vaultPlusUseBiometricsInsteadOfTypingPassphrase =>
      'Use biometrics instead of typing passphrase';

  @override
  String get vaultPlusUseThisUniqueBackupCodeTo =>
      'Use this unique backup code to unlock and restore Vault+ if you forget your passphrase.';

  @override
  String vaultPlusUsed(String usedText) {
    return 'Used $usedText';
  }

  @override
  String get vaultPlusVaultNote => 'Vault+ Note';

  @override
  String get vaultPlusCloudStorage => 'Cloud storage';

  @override
  String get vaultPlusSecurityLockSync => 'Security, lock & sync';

  @override
  String get vaultPlusVaultSettings => 'Vault+ Settings';

  @override
  String get vaultPlusViewDocumentsInside => 'View documents inside';

  @override
  String get vaultPlusViewOrRegenerate32CharBackup =>
      'View or regenerate 32-char backup key';

  @override
  String get vaultPlusWeak => 'Weak';

  @override
  String get vaultPlusWelcomeBack => 'Welcome back,';

  @override
  String get vaultPlusWriteAES256GCMEncryptedPrivate => 'Create a new note';

  @override
  String get watchtower0Safe0ToFix => '0 safe · 0 to fix';

  @override
  String get watchtower16Chars => '16 chars';

  @override
  String get watchtower2FANotEnabledYet => '2FA not enabled yet';

  @override
  String get watchtowerAddALoginSoWatchtowerCan =>
      'Add a login so Watchtower can check vault health.';

  @override
  String get watchtowerAllStable => 'All stable';

  @override
  String get watchtowerBack => 'Back';

  @override
  String watchtowerBreached2(int breachedCount) {
    return '$breachedCount breached';
  }

  @override
  String get watchtowerComprehensiveAudit => 'Comprehensive audit';

  @override
  String get watchtowerCopyNewPassword => 'Copy new password';

  @override
  String get watchtowerCurrentPassword => 'Current password';

  @override
  String get watchtowerDataBreachesHIBP => 'Data Breaches (HIBP)';

  @override
  String get watchtowerEnable2FA => 'Enable 2FA';

  @override
  String get watchtowerFoundInDataBreach => 'Found in data breach';

  @override
  String get watchtowerGenerateAnotherPassword => 'Generate another password';

  @override
  String get watchtowerHIBPNotScanned => 'HIBP not scanned';

  @override
  String get watchtowerHighRisk => 'High Risk';

  @override
  String watchtowerItems(int filteredFindingsLength) {
    return '$filteredFindingsLength items';
  }

  @override
  String watchtowerLastAudit(String hour, String minute) {
    return 'Last audit: $hour:$minute';
  }

  @override
  String get watchtowerLastAuditNotScannedYet => 'Last audit: Not scanned yet';

  @override
  String get watchtowerLocalScanOnlyHIBPNotChecked =>
      'Checked on this device. Connect to check leaks and phishing.';

  @override
  String get watchtowerMarkAsUpdated => 'Mark as updated';

  @override
  String get watchtowerNeedsActionNow => 'Needs action now';

  @override
  String get watchtowerNeedsFix => 'Needs fix';

  @override
  String get watchtowerNoDataYet => 'No data yet';

  @override
  String get watchtowerNoLoginsToCheckYet => 'No logins to check yet.';

  @override
  String get watchtowerNoPasskeyYet => 'No Passkey yet';

  @override
  String get watchtowerNow => 'Now';

  @override
  String watchtowerNowPtsToFix(int score, int issuesCount) {
    return 'Now · $score pts · $issuesCount to fix';
  }

  @override
  String get watchtowerOpenItem => 'Open item';

  @override
  String watchtowerOpenToChangePassword(String name) {
    return 'Open $name to change password';
  }

  @override
  String get watchtowerPasskeyUpgradeAvailable => 'Passkey support';

  @override
  String get watchtowerPhishingRisk => 'Phishing risk';

  @override
  String get watchtowerPhishing => 'Phishing';

  @override
  String get watchtowerRescan => 'Rescan';

  @override
  String get watchtowerResolveAlert => 'Resolve Alert';

  @override
  String watchtowerReused2(int reusedCount) {
    return '$reusedCount reused';
  }

  @override
  String watchtowerReusedAcrossAccounts(int reusedCount) {
    return 'Reused across $reusedCount accounts';
  }

  @override
  String get watchtowerRevealCurrentPassword => 'Reveal current password';

  @override
  String watchtowerSafeNeedAttention(int safeCount, int issuesCount) {
    return '$safeCount safe · $issuesCount need attention';
  }

  @override
  String get watchtowerSuggestedStrongPassword => 'Suggested strong password';

  @override
  String get watchtowerThisPasswordAppearedInAPublic =>
      'This password appeared in a public data breach. Switch to a strong password right away.';

  @override
  String get watchtowerThisPasswordIsReusedOnOther =>
      'This password is reused on other accounts. Replace it with a unique strong password.';

  @override
  String get watchtowerThisPasswordIsWeakAndEasy =>
      'This password is weak and easy to guess. Switch to a strong password and save it to your vault.';

  @override
  String watchtowerToFix(int affectedLoginIdsLength) {
    return '$affectedLoginIdsLength to fix';
  }

  @override
  String get watchtowerVaultHealth => 'Vault health';

  @override
  String watchtowerWeak2(int weakCount) {
    return '$weakCount weak';
  }

  @override
  String get watchtowerWeakPasswordEasyToGuess =>
      'Weak password · easy to guess';

  @override
  String watchtowerWithout(int missingPasskeyCount) {
    return '$missingPasskeyCount without';
  }

  @override
  String get authMasterPasswordTooShort =>
      'Master password must be at least 8 characters.';

  @override
  String get authConfirmPasswordMismatch =>
      'Confirmation password does not match.';

  @override
  String get authVaultTagline =>
      'A secure, Bitwarden-compatible password vault';

  @override
  String get authCloudServer => 'OpenVault Cloud Server';

  @override
  String get authServerHide => 'Hide';

  @override
  String get authServerCustom => 'Custom';

  @override
  String get authServerUrlLabel => 'Server URL';

  @override
  String get authEmailOrUsernameLabel => 'Email or Username';

  @override
  String get authEmailOrUsernameHint => 'Email or username';

  @override
  String get authSignInButton => 'Sign in';

  @override
  String get authCreateAccountButton => 'Create account';

  @override
  String get authCreateAccountTitle => 'Create Account';

  @override
  String get authRegisterSubtitle =>
      'Set up your end-to-end encrypted password vault';

  @override
  String get authCloudName => 'OpenVault Cloud';

  @override
  String get authUsernameLabel => 'Username';

  @override
  String get authDisplayNameLabel => 'Display Name';

  @override
  String get authConfirmMasterPassword => 'Confirm Master Password';

  @override
  String get authPasswordHintLabel => 'Password Hint (optional)';

  @override
  String get authPasswordHintExample => 'First apartment + lucky year';

  @override
  String get authCreateVaultButton => 'Create Vault';

  @override
  String get authRecoveryKeyLabel => 'Recovery Key';

  @override
  String get authBiometricFailed =>
      'Biometric authentication failed or is unavailable on this device.';

  @override
  String get authDefaultUserName => 'User';

  @override
  String get authUnlockWelcomeBack => 'Welcome back,';

  @override
  String get authUnlockMasterPasswordHint => 'Master password';

  @override
  String get authUnlockButton => 'Unlock';

  @override
  String get authForgotPasswordLink => 'Forgot password?';

  @override
  String get authSignOutButton => 'Sign out';

  @override
  String get authClipboardEmpty => 'Clipboard is empty.';

  @override
  String get authRecoveryMissingEmailOrKey =>
      'Please enter your email and Recovery Key.';

  @override
  String get authNewPasswordTooShort =>
      'New password must be at least 8 characters.';

  @override
  String get authRecoveryEyebrow => 'ACCOUNT RECOVERY';

  @override
  String get authRecoveryForgotTitle => 'Forgot Master Password';

  @override
  String get authRecoverySubtitle =>
      'Use your 32-character Recovery Key to re-decrypt your vault and set a new Master Password.';

  @override
  String get authAccountEmailLabel => 'Account Email';

  @override
  String get authRecoveryKey32Label => 'Recovery Key (32 chars)';

  @override
  String get authPasteKeyButton => 'Paste key';

  @override
  String get authNewPasswordMinLengthHint => 'Minimum 8 characters';

  @override
  String get authRecoveryConfirmMasterPassword => 'Confirm Master Password';

  @override
  String get authRecoveryReenterPasswordHint => 'Re-enter new password';

  @override
  String get authRecoveryServerNote =>
      'OpenVault never stores your master password on our servers. Only your Recovery Key can decrypt your vault.';

  @override
  String get authRecoveryDecrypting => 'Decrypting & updating vault...';

  @override
  String get authRecoverySubmitButton => 'Recover & Reset Password';

  @override
  String get authEncryptionFooter => 'Protected securely';

  @override
  String get onboardingStartButton => 'Get Started';

  @override
  String get onboardingAlreadyHaveAccount => 'Already have an account? Sign in';

  @override
  String get onboardingWelcomeTo => 'Welcome to';

  @override
  String get onboardingWelcomeBody =>
      'A secure, Bitwarden-compatible password vault for every device.';

  @override
  String get onboardingYourAccount => 'Your account';

  @override
  String get onboardingAutofill => 'Autofill';

  @override
  String get onboardingFastLoginTitle => 'Effortless Sign-In';

  @override
  String get onboardingFastLoginBody =>
      'Generate strong passwords instantly and sign in with a single tap.';

  @override
  String get onboardingDeviceMobile => 'Mobile';

  @override
  String get onboardingDeviceBrowser => 'Browser';

  @override
  String get onboardingAccessAnywhereTitle => 'Access Anywhere';

  @override
  String get onboardingAccessAnywhereBody =>
      'Automatically sync your credentials across phone, tablet, and browser.';

  @override
  String get onboardingPaymentCards => 'Payment Cards';

  @override
  String get onboardingIdentities => 'Identities';

  @override
  String get onboardingIdPassport => 'ID · Passport';

  @override
  String get onboardingTotpCodes => '2FA TOTP Codes';

  @override
  String get onboardingBiometrics => 'Biometrics';

  @override
  String get onboardingMoreThanPasswordsTitle => 'More Than Passwords';

  @override
  String get onboardingMoreThanPasswordsBody =>
      'Safely store payment cards, IDs, 2FA codes, passkeys, and secure notes.';

  @override
  String get onboardingSecureByDesignTitle => 'Secure by Design';

  @override
  String get onboardingSecureByDesignBody => 'Only you can open your vault.';

  @override
  String get vaultKindGroupLogin => 'Logins';

  @override
  String get vaultKindGroupFinancial => 'Financial';

  @override
  String get vaultKindGroupPersonal => 'Personal & Documents';

  @override
  String get vaultKindGroupDeveloper => 'Developer & Technical';

  @override
  String get vaultKindLogin => 'Login';

  @override
  String get vaultKindPaymentCard => 'Payment Card';

  @override
  String get vaultKindBankAccount => 'Bank Account';

  @override
  String get vaultKindCryptoWallet => 'Crypto Wallet';

  @override
  String get vaultKindMembershipCard => 'Membership Card';

  @override
  String get vaultKindPassport => 'Passport';

  @override
  String get vaultKindIdCard => 'ID Card';

  @override
  String get vaultKindDriverLicense => 'Driver\'s License';

  @override
  String get vaultKindMedicalRecord => 'Medical Record';

  @override
  String get vaultKindSecureNote => 'Secure Note';

  @override
  String get vaultKindIdentity => 'Identity';

  @override
  String get vaultKindSoftwareLicense => 'Software License';

  @override
  String get vaultKindSshKey => 'SSH Key';

  @override
  String get vaultKindApiCredential => 'API Credential';

  @override
  String get vaultKindServer => 'Server';

  @override
  String get vaultKindWifi => 'Wi-Fi Network';

  @override
  String get vaultFieldOvCardTheme => 'Card Theme';

  @override
  String get vaultFieldOvPin => 'Card PIN';

  @override
  String get vaultFieldBankName => 'Bank Name';

  @override
  String get vaultFieldAccountNumber => 'Account Number';

  @override
  String get vaultFieldAccountHolder => 'Account Holder';

  @override
  String get vaultFieldBranch => 'Branch';

  @override
  String get vaultFieldRoutingOrSwift => 'SWIFT / Routing Number';

  @override
  String get vaultFieldIban => 'IBAN';

  @override
  String get vaultFieldPin => 'PIN';

  @override
  String get vaultFieldNetwork => 'Network / Chain';

  @override
  String get vaultFieldTokenStandard => 'Token Standard';

  @override
  String get vaultFieldWalletAddress => 'Wallet Address';

  @override
  String get vaultFieldSeedPhrase => 'Seed Phrase';

  @override
  String get vaultFieldCryptoPrivateKey => 'Private Key';

  @override
  String get vaultFieldCryptoPassphrase => 'Passphrase';

  @override
  String get vaultFieldIssuer => 'Issuer';

  @override
  String get vaultFieldMemberId => 'Member ID';

  @override
  String get vaultFieldTier => 'Tier';

  @override
  String get vaultFieldHolderName => 'Cardholder Name';

  @override
  String get vaultFieldExpiryDate => 'Expiry Date';

  @override
  String get vaultFieldBarcodeValue => 'Barcode / QR Value';

  @override
  String get vaultFieldBarcodeFormat => 'Barcode Format';

  @override
  String get vaultFieldOvCardBrandColor => 'Card Brand Color';

  @override
  String get vaultFieldPassportNumber => 'Passport Number';

  @override
  String get vaultFieldFullName => 'Full Name';

  @override
  String get vaultFieldNationality => 'Nationality';

  @override
  String get vaultFieldDateOfBirth => 'Date of Birth';

  @override
  String get vaultFieldGender => 'Gender';

  @override
  String get vaultFieldPlaceOfBirth => 'Place of Birth';

  @override
  String get vaultFieldIssuingAuthority => 'Issuing Authority';

  @override
  String get vaultFieldIssueDate => 'Issue Date';

  @override
  String get vaultFieldMrz => 'MRZ';

  @override
  String get vaultFieldIdNumber => 'ID Number';

  @override
  String get vaultFieldCardType => 'Card Type';

  @override
  String get vaultFieldPlaceOfOrigin => 'Place of Origin';

  @override
  String get vaultFieldAddressPermanent => 'Permanent Address';

  @override
  String get vaultFieldExpiryDateValidUntil => 'Expiry Date';

  @override
  String get vaultFieldLicenseNumber => 'License Number';

  @override
  String get vaultFieldLicenseClass => 'License Class';

  @override
  String get vaultFieldAddress => 'Address';

  @override
  String get vaultFieldBloodType => 'Blood Type';

  @override
  String get vaultFieldHeightWeight => 'Height & Weight';

  @override
  String get vaultFieldAllergies => 'Allergies';

  @override
  String get vaultFieldMedications => 'Medications';

  @override
  String get vaultFieldInsuranceNumber => 'Insurance Number';

  @override
  String get vaultFieldPhysicianName => 'Physician';

  @override
  String get vaultFieldEmergencyContact => 'Emergency Contact';

  @override
  String get vaultFieldLicenseKey => 'License Key';

  @override
  String get vaultFieldVersion => 'Version';

  @override
  String get vaultFieldRegisteredEmail => 'Registered Email';

  @override
  String get vaultFieldPublisher => 'Publisher';

  @override
  String get vaultFieldPurchaseDate => 'Purchase Date';

  @override
  String get vaultFieldRenewalDate => 'Renewal Date';

  @override
  String get vaultFieldKeyType => 'Key Type';

  @override
  String get vaultFieldComment => 'Comment';

  @override
  String get vaultFieldPublicKey => 'Public Key';

  @override
  String get vaultFieldPrivateKey => 'Private Key';

  @override
  String get vaultFieldPassphrase => 'Passphrase';

  @override
  String get vaultFieldFingerprint => 'Fingerprint';

  @override
  String get vaultFieldProvider => 'Provider';

  @override
  String get vaultFieldApiKey => 'API Key / Client ID';

  @override
  String get vaultFieldApiSecret => 'API Secret / Token';

  @override
  String get vaultFieldBaseUrl => 'Endpoint / Base URL';

  @override
  String get vaultFieldScopes => 'Scopes';

  @override
  String get vaultFieldEnvironment => 'Environment';

  @override
  String get vaultFieldHostname => 'Hostname / IP Address';

  @override
  String get vaultFieldPort => 'Port';

  @override
  String get vaultFieldUsername => 'Username';

  @override
  String get vaultFieldPassword => 'Password';

  @override
  String get vaultFieldSshKeyRef => 'Linked SSH Key';

  @override
  String get vaultFieldOs => 'Operating System';

  @override
  String get vaultFieldRegion => 'Region';

  @override
  String get vaultFieldSsid => 'Network Name (SSID)';

  @override
  String get vaultFieldWifiPassword => 'Wi-Fi Password';

  @override
  String get vaultFieldSecurityType => 'Security Type';

  @override
  String get vaultFieldRouterIp => 'Router IP';

  @override
  String get vaultFieldFrequencyBand => 'Frequency Band';

  @override
  String get vaultFieldRouterAdminPassword => 'Router Admin Password';

  @override
  String get vaultFieldHiddenSsid => 'Hidden Network';

  @override
  String get settingsAutofillTitle => 'Autofill';

  @override
  String get settingsBackupList => 'Backup list';

  @override
  String settingsBuildZeroKnowledge(String build) {
    return 'Build $build';
  }

  @override
  String get settingsCache => 'Cache';

  @override
  String get settingsConfirmSystemAutofillPermission =>
      'Confirm the system Autofill permission';

  @override
  String get settingsCopyrightMit => '© 2026 OpenVault · Open-source MIT';

  @override
  String get settingsLatestBackup => 'Latest';

  @override
  String get settingsPrivacyPolicy => 'Privacy policy';

  @override
  String get settingsReleaseNotes => 'Release notes';

  @override
  String get settingsSelectOpenVaultAsAutofillService =>
      'Select OpenVault as the Autofill service';

  @override
  String get settingsSwipeToDelete =>
      'Swipe right to restore · swipe left to delete';

  @override
  String get settingsTermsBody =>
      'OpenVault is open-source software under the MIT License, provided as is. You are responsible for backing up your Master Password and vault data.';

  @override
  String get settingsTermsOfService => 'Terms of service';

  @override
  String settingsVersionLabel(String version) {
    return 'Version $version';
  }

  @override
  String get autofillPasskeyNotYetAvailableTitle =>
      'Passkeys aren\'t available yet';

  @override
  String get autofillPasskeyNotYetAvailableBody =>
      'OpenVault can\'t create or use real FIDO2 passkeys yet. This screen only lists vault items flagged as passkeys and opens system Settings; the real passkey prompt will be drawn by Android Credential Manager once the feature is ready.';

  @override
  String get autofillSetupStep1 => 'Tap Open Settings below';

  @override
  String get autofillSetupStep2 => 'Select OpenVault as the Autofill service';

  @override
  String get autofillSetupStep3 => 'Confirm the system Autofill permission';

  @override
  String get settingsWatchtowerWeeklySundayScan =>
      'Weekly Sunday Watchtower scan';

  @override
  String get settingsWatchtowerWeeklySundayScanSubtitle =>
      'Sundays at 9 AM; scans when Watchtower opens while unlocked';

  @override
  String get watchtowerPoints => 'points';

  @override
  String watchtowerNextMilestone(String milestone) {
    return 'Next milestone $milestone';
  }

  @override
  String get watchtowerHowScanWorksTitle => 'Data scanning mechanism';

  @override
  String get watchtowerHowScanPasswordTitle =>
      'Passwords never leave your system';

  @override
  String get watchtowerHowScanPasswordBody =>
      'Your real passwords are never sent out for checking. Every check below is designed so nobody — not even your server — sees your passwords.';

  @override
  String get watchtowerHowScanBreachTitle => 'Breach check (HIBP)';

  @override
  String get watchtowerHowScanBreachBody =>
      'The phone hashes each password (SHA-1) and sends only the first 5 characters of the hash, through your server, to Have I Been Pwned. The rest is matched on the phone — that is how a leak is detected without anyone seeing the real password.';

  @override
  String get watchtowerHowScanWeakReusedTitle => 'Weak & reused';

  @override
  String get watchtowerHowScanWeakReusedBody =>
      'Checked entirely on the phone: how strong each password is, and whether one password is reused across accounts.';

  @override
  String get watchtowerHowScanTwoFaPasskeyTitle => '2FA & passkeys';

  @override
  String get watchtowerHowScanTwoFaPasskeyBody =>
      'Checked against the supported-services directory from your server, to see which accounts have no 2FA yet and which services support passkeys.';

  @override
  String get watchtowerHowScanPhishingTitle => 'Phishing';

  @override
  String get watchtowerHowScanPhishingBody =>
      'Your server downloads the public phishing domain list from Phishing.Database and sends that same generic list to the phone. The phone matches your vault domains locally, on the device: domains, page addresses and passwords — not even hashes of them — are never sent out. The list only covers recorded phishing sites, so no match does not guarantee a site is safe.';

  @override
  String get watchtowerHowScanScoreTitle => 'How the score works';

  @override
  String get watchtowerHowScanScoreBody =>
      'Each login earns up to 100 points, minus its own issues (breached −80, phishing −80, weak −60, reused −50, missing 2FA −20, no passkey −10), summed with no cap.';

  @override
  String get homeCardsAndWallet => 'Cards & Wallet';

  @override
  String get homeNoExpiringItems => 'No expiring items';

  @override
  String get homeSwipeToLock => 'Swipe to lock';

  @override
  String get homeAvatarSettingsTip => 'Tap your avatar to open Settings';

  @override
  String get homeServerStorage => 'Server storage';

  @override
  String get homeStorageDocuments => 'Vault+ documents';

  @override
  String get homeStorageVaultItems => 'Vault items';

  @override
  String homeStorageUsedOfQuota(String used, String quota) {
    return 'Documents using $used of $quota';
  }

  @override
  String get homeStorageLoading => 'Loading storage…';

  @override
  String get homeStorageLocalMode => 'Local mode — no server connected';

  @override
  String get homeStorageError => 'Could not load server storage';

  @override
  String get homeStorageRetry => 'Retry';

  @override
  String get homeStorageTotal => 'Total on server';

  @override
  String get homeStorageVaultData => 'Encrypted vault data';

  @override
  String get homeStorageBackups => 'Backups';

  @override
  String homeStorageDocumentCount(int count) {
    return '$count documents';
  }

  @override
  String homeStorageItemCount(int count) {
    return '$count items';
  }

  @override
  String homeStorageBackupCount(int count) {
    return '$count backups';
  }

  @override
  String get homeStorageOpenVaultPlus => 'Open Vault+';

  @override
  String get homeStorageOpenBackups => 'Backup & restore';

  @override
  String get customizeServerStorage => 'Storage used on your server';

  @override
  String get settingsUsername => 'Username';

  @override
  String get settingsEditUsername => 'Edit username';

  @override
  String get settingsBackupDeleted => 'Backup deleted';

  @override
  String get settingsBackupDeleteFailed =>
      'Could not delete the backup. Check your connection and try again.';

  @override
  String get vaultPlusSearchDocumentsPhotos => 'Documents, photos,...';

  @override
  String get vaultPlusLockVaultPlus => 'Lock Vault+';

  @override
  String get vaultPlusBiometricReady => 'Biometrics · Ready';

  @override
  String get vaultPlusUnlockWithFingerprintTitle => 'Unlock with fingerprint';

  @override
  String get vaultPlusTapSensorToConfirm => 'Tap the sensor above to confirm';

  @override
  String get vaultPlusScanningFingerprint => 'Scanning fingerprint...';

  @override
  String get vaultPlusUnlockWithPassword => 'Unlock with password';

  @override
  String get vaultPlusEnterMasterPasswordDots => 'Enter master password...';

  @override
  String get vaultPlusUnlockWithPin => 'Unlock with PIN';

  @override
  String get vaultPlusEnterPinDots => 'Enter 6-digit PIN...';

  @override
  String get vaultPlusEnterPassphraseDots => 'Enter Vault+ passphrase...';

  @override
  String get vaultPlusUnlockWithPinOrPassphrase =>
      'Unlock with PIN or Vault+ passphrase';

  @override
  String get vaultPlusEnterPinOrPassphraseDots =>
      'Enter PIN or Vault+ passphrase...';

  @override
  String get vaultPlusIncorrectPin => 'Incorrect Vault+ PIN';

  @override
  String get vaultPlusForgotPin => 'Forgot PIN?';

  @override
  String get vaultPlusCurrentPin => 'Current PIN';

  @override
  String get vaultPlusCurrentCredential => 'Current PIN or Vault+ passphrase';

  @override
  String get vaultPlusChangeToPassphrase => 'Change to Vault+ passphrase';

  @override
  String settingsDeviceCount(int count) {
    return '$count devices';
  }

  @override
  String settingsDeviceSessions(int count) {
    return '$count sessions';
  }

  @override
  String settingsDeviceSince(String date) {
    return 'Since $date';
  }

  @override
  String settingsDeviceLastActive(String date) {
    return 'Active $date';
  }

  @override
  String get settingsDeviceActiveNow => 'Active now';

  @override
  String get settingsMadeWithLoveByBryantBui => 'Made with ❤️ by Bryant Bui';

  @override
  String get settingsContactSupport => 'Contact & Support';

  @override
  String get settingsSourceCode => 'Source Code';

  @override
  String get settingsBuyMeCoffee => 'Buy me a coffee';

  @override
  String get sortTitle => 'Sort';

  @override
  String get sortByUpdated => 'Date updated';

  @override
  String get sortByName => 'Alphabetical';

  @override
  String get sortBySequence => 'Sequence';

  @override
  String get sortByRelevance => 'Best match';

  @override
  String get sortNewestFirst => 'Newest first';

  @override
  String get sortOldestFirst => 'Oldest first';

  @override
  String get sortNameAscending => 'A–Z';

  @override
  String get sortNameDescending => 'Z–A';

  @override
  String get sortAscending => 'Ascending';

  @override
  String get sortDescending => 'Descending';

  @override
  String get sortDirection => 'Order';
}
