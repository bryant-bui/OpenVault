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
  String get onboardingZeroKnowledgeTitle => 'True Zero-Knowledge Encryption';

  @override
  String get onboardingZeroKnowledgeBody =>
      'All passwords, cards, and keys are encrypted locally on your device before syncing.';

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
  String get authRegisterTitle => 'Create Zero-Knowledge Account';

  @override
  String get authSwitchToRegister => 'Create new account';

  @override
  String get authSwitchToLogin => 'Sign in instead';

  @override
  String get authForgotPassword => 'Forgot Master Password?';

  @override
  String get authRecoveryTitle => 'Zero-Knowledge Recovery';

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
  String get homeSyncBadge => 'Encrypted Sync Active';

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
  String get vaultEditItem => 'Edit Item';

  @override
  String get vaultSaveItem => 'Save Encrypted';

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
  String get vaultAllowSubdomain => 'Allow subdomain autofill';

  @override
  String get vaultWifiQrTitle => 'Wi-Fi Share QR';

  @override
  String get vaultLargeType => 'Large Type';

  @override
  String get vaultConflictTitle => 'Sync Conflict Detected (409)';

  @override
  String get vaultConflictSubtitle =>
      'Another device updated this item. Choose which encrypted version to keep.';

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
  String get vaultPlusCaptureCamera => 'RAM Camera Scan';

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
  String get settingsGeneral => 'General & Appearance';

  @override
  String get settingsSecurity => 'Security & Biometrics';

  @override
  String get settingsAutofill => 'Autofill & Anti-Phishing';

  @override
  String get settingsBackup => 'Backup & Import (OVBK)';

  @override
  String get settingsDevices => 'Devices & Sessions';

  @override
  String get settingsSync => 'Sync Engine & Conflicts';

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
}
