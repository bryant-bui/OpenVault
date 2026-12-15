import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('vi'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'OpenVault'**
  String get appName;

  /// No description provided for @tabHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get tabHome;

  /// No description provided for @tabVaultPlus.
  ///
  /// In en, this message translates to:
  /// **'Vault+'**
  String get tabVaultPlus;

  /// No description provided for @tabItems.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get tabItems;

  /// No description provided for @quickLock.
  ///
  /// In en, this message translates to:
  /// **'Lock Vault'**
  String get quickLock;

  /// No description provided for @quickGenerator.
  ///
  /// In en, this message translates to:
  /// **'Password Generator'**
  String get quickGenerator;

  /// No description provided for @quickQrScanner.
  ///
  /// In en, this message translates to:
  /// **'Scan 2FA QR'**
  String get quickQrScanner;

  /// No description provided for @quickSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get quickSettings;

  /// No description provided for @newItem.
  ///
  /// In en, this message translates to:
  /// **'New Item'**
  String get newItem;

  /// No description provided for @searchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search vault...'**
  String get searchPlaceholder;

  /// No description provided for @unlockVault.
  ///
  /// In en, this message translates to:
  /// **'Unlock Vault'**
  String get unlockVault;

  /// No description provided for @masterPassword.
  ///
  /// In en, this message translates to:
  /// **'Master Password'**
  String get masterPassword;

  /// No description provided for @fingerprintUnlock.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint Unlock'**
  String get fingerprintUnlock;

  /// No description provided for @recoveryKey.
  ///
  /// In en, this message translates to:
  /// **'Recovery Key'**
  String get recoveryKey;

  /// No description provided for @tourSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get tourSkip;

  /// No description provided for @tourBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get tourBack;

  /// No description provided for @tourNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get tourNext;

  /// No description provided for @tourDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get tourDone;

  /// No description provided for @tourStepOf.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}'**
  String tourStepOf(int current, int total);

  /// No description provided for @flipCard.
  ///
  /// In en, this message translates to:
  /// **'Flip card'**
  String get flipCard;

  /// No description provided for @walletStack.
  ///
  /// In en, this message translates to:
  /// **'Wallet Stack'**
  String get walletStack;

  /// No description provided for @listView.
  ///
  /// In en, this message translates to:
  /// **'List View'**
  String get listView;

  /// No description provided for @copyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get copyCode;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @securityScore.
  ///
  /// In en, this message translates to:
  /// **'Security Score'**
  String get securityScore;

  /// No description provided for @watchtower.
  ///
  /// In en, this message translates to:
  /// **'Watchtower'**
  String get watchtower;

  /// No description provided for @homeGreeting.
  ///
  /// In en, this message translates to:
  /// **'Your vault is protected'**
  String get homeGreeting;

  /// No description provided for @vaultEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No items yet'**
  String get vaultEmptyTitle;

  /// No description provided for @vaultEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tap + to save your first login, card, or document.'**
  String get vaultEmptySubtitle;

  /// No description provided for @vaultPlusBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Isolated Vault+'**
  String get vaultPlusBannerTitle;

  /// No description provided for @vaultPlusBannerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'SafeKey 64-byte architecture protected by Passphrase & Biometrics.'**
  String get vaultPlusBannerSubtitle;

  /// No description provided for @accentBlueRoyal.
  ///
  /// In en, this message translates to:
  /// **'Royal Blue'**
  String get accentBlueRoyal;

  /// No description provided for @accentIndigo.
  ///
  /// In en, this message translates to:
  /// **'Indigo'**
  String get accentIndigo;

  /// No description provided for @accentEmerald.
  ///
  /// In en, this message translates to:
  /// **'Emerald'**
  String get accentEmerald;

  /// No description provided for @accentAmber.
  ///
  /// In en, this message translates to:
  /// **'Amber'**
  String get accentAmber;

  /// No description provided for @accentCoral.
  ///
  /// In en, this message translates to:
  /// **'Coral Rose'**
  String get accentCoral;

  /// No description provided for @accentGraphite.
  ///
  /// In en, this message translates to:
  /// **'Graphite'**
  String get accentGraphite;

  /// No description provided for @onboardingGetStarted.
  ///
  /// In en, this message translates to:
  /// **'Get Started'**
  String get onboardingGetStarted;

  /// No description provided for @onboardingSignIn.
  ///
  /// In en, this message translates to:
  /// **'I already have an account'**
  String get onboardingSignIn;

  /// No description provided for @onboardingZeroKnowledgeTitle.
  ///
  /// In en, this message translates to:
  /// **'True Zero-Knowledge Encryption'**
  String get onboardingZeroKnowledgeTitle;

  /// No description provided for @onboardingZeroKnowledgeBody.
  ///
  /// In en, this message translates to:
  /// **'All passwords, cards, and keys are encrypted locally on your device before syncing.'**
  String get onboardingZeroKnowledgeBody;

  /// No description provided for @onboardingTwoFaTitle.
  ///
  /// In en, this message translates to:
  /// **'Built-in 2FA & Passkeys'**
  String get onboardingTwoFaTitle;

  /// No description provided for @onboardingTwoFaBody.
  ///
  /// In en, this message translates to:
  /// **'Generate TOTP codes with one tap and sign in effortlessly with hardware-grade Passkeys.'**
  String get onboardingTwoFaBody;

  /// No description provided for @onboardingVaultPlusTitle.
  ///
  /// In en, this message translates to:
  /// **'Vault+ Document Safe'**
  String get onboardingVaultPlusTitle;

  /// No description provided for @onboardingVaultPlusBody.
  ///
  /// In en, this message translates to:
  /// **'Keep passports, PDFs, and private photos isolated with a separate SafeKey and zero cloud metadata.'**
  String get onboardingVaultPlusBody;

  /// No description provided for @onboardingRecoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Unified Recovery Kit'**
  String get onboardingRecoveryTitle;

  /// No description provided for @onboardingRecoveryBody.
  ///
  /// In en, this message translates to:
  /// **'One printable OVRK recovery key protects your entire Main Vault and Vault+ without locking you out.'**
  String get onboardingRecoveryBody;

  /// No description provided for @authServerUrl.
  ///
  /// In en, this message translates to:
  /// **'Self-Hosted Server URL'**
  String get authServerUrl;

  /// No description provided for @authEmail.
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get authEmail;

  /// No description provided for @authSignInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign In to OpenVault'**
  String get authSignInTitle;

  /// No description provided for @authRegisterTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Zero-Knowledge Account'**
  String get authRegisterTitle;

  /// No description provided for @authSwitchToRegister.
  ///
  /// In en, this message translates to:
  /// **'Create new account'**
  String get authSwitchToRegister;

  /// No description provided for @authSwitchToLogin.
  ///
  /// In en, this message translates to:
  /// **'Sign in instead'**
  String get authSwitchToLogin;

  /// No description provided for @authForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot Master Password?'**
  String get authForgotPassword;

  /// No description provided for @authRecoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Zero-Knowledge Recovery'**
  String get authRecoveryTitle;

  /// No description provided for @authRecoveryHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your Unified Recovery Key (OVRK-...) to unwrap your account without losing encrypted items.'**
  String get authRecoveryHint;

  /// No description provided for @authNewMasterPassword.
  ///
  /// In en, this message translates to:
  /// **'New Master Password'**
  String get authNewMasterPassword;

  /// No description provided for @authRecoverSubmit.
  ///
  /// In en, this message translates to:
  /// **'Recover Account & Re-Wrap Key'**
  String get authRecoverSubmit;

  /// No description provided for @authRecoveryKitSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Save Your Unified Recovery Kit'**
  String get authRecoveryKitSavedTitle;

  /// No description provided for @authRecoveryKitSavedBody.
  ///
  /// In en, this message translates to:
  /// **'Store this OVRK key offline. OpenVault staff cannot reset your Master Password.'**
  String get authRecoveryKitSavedBody;

  /// No description provided for @homeFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites & 1-Tap 2FA'**
  String get homeFavorites;

  /// No description provided for @homeQuickTiles.
  ///
  /// In en, this message translates to:
  /// **'Quick Categories'**
  String get homeQuickTiles;

  /// No description provided for @homeCustomize.
  ///
  /// In en, this message translates to:
  /// **'Customize Home'**
  String get homeCustomize;

  /// No description provided for @homeSyncBadge.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Sync Active'**
  String get homeSyncBadge;

  /// No description provided for @clipboardClearIn.
  ///
  /// In en, this message translates to:
  /// **'Clearing {label} in {seconds}s'**
  String clipboardClearIn(String label, int seconds);

  /// No description provided for @clipboardClearNow.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clipboardClearNow;

  /// No description provided for @searchRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent Searches'**
  String get searchRecent;

  /// No description provided for @searchResultsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} matching items'**
  String searchResultsCount(int count);

  /// No description provided for @searchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching items in vault'**
  String get searchNoResults;

  /// No description provided for @vaultAllTypes.
  ///
  /// In en, this message translates to:
  /// **'All 16 Item Types'**
  String get vaultAllTypes;

  /// No description provided for @vaultFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get vaultFolders;

  /// No description provided for @vaultTrash.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get vaultTrash;

  /// No description provided for @vaultRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get vaultRestore;

  /// No description provided for @vaultDeleteForever.
  ///
  /// In en, this message translates to:
  /// **'Delete Permanently'**
  String get vaultDeleteForever;

  /// No description provided for @vaultMoveToTrash.
  ///
  /// In en, this message translates to:
  /// **'Move to Trash'**
  String get vaultMoveToTrash;

  /// No description provided for @vaultNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New Folder'**
  String get vaultNewFolder;

  /// No description provided for @vaultEditItem.
  ///
  /// In en, this message translates to:
  /// **'Edit Item'**
  String get vaultEditItem;

  /// No description provided for @vaultSaveItem.
  ///
  /// In en, this message translates to:
  /// **'Save Encrypted'**
  String get vaultSaveItem;

  /// No description provided for @vaultCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get vaultCancel;

  /// No description provided for @vaultItemName.
  ///
  /// In en, this message translates to:
  /// **'Item Title'**
  String get vaultItemName;

  /// No description provided for @vaultNotes.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Notes'**
  String get vaultNotes;

  /// No description provided for @vaultFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get vaultFolder;

  /// No description provided for @vaultNoFolder.
  ///
  /// In en, this message translates to:
  /// **'No Folder'**
  String get vaultNoFolder;

  /// No description provided for @vaultAllowSubdomain.
  ///
  /// In en, this message translates to:
  /// **'Allow subdomain autofill'**
  String get vaultAllowSubdomain;

  /// No description provided for @vaultWifiQrTitle.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi Share QR'**
  String get vaultWifiQrTitle;

  /// No description provided for @vaultLargeType.
  ///
  /// In en, this message translates to:
  /// **'Large Type'**
  String get vaultLargeType;

  /// No description provided for @vaultConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync Conflict Detected (409)'**
  String get vaultConflictTitle;

  /// No description provided for @vaultConflictSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Another device updated this item. Choose which encrypted version to keep.'**
  String get vaultConflictSubtitle;

  /// No description provided for @vaultKeepLocal.
  ///
  /// In en, this message translates to:
  /// **'Keep This Device'**
  String get vaultKeepLocal;

  /// No description provided for @vaultKeepServer.
  ///
  /// In en, this message translates to:
  /// **'Keep Server Version'**
  String get vaultKeepServer;

  /// No description provided for @totpHubTitle.
  ///
  /// In en, this message translates to:
  /// **'2FA Authenticator'**
  String get totpHubTitle;

  /// No description provided for @totpScanQrLink.
  ///
  /// In en, this message translates to:
  /// **'Link Scanned QR'**
  String get totpScanQrLink;

  /// No description provided for @totpManualUri.
  ///
  /// In en, this message translates to:
  /// **'Paste otpauth:// URI or Secret'**
  String get totpManualUri;

  /// No description provided for @totpMatchAccount.
  ///
  /// In en, this message translates to:
  /// **'Select account to link 2FA'**
  String get totpMatchAccount;

  /// No description provided for @totpCreateNewLogin.
  ///
  /// In en, this message translates to:
  /// **'Create new Login with 2FA'**
  String get totpCreateNewLogin;

  /// No description provided for @watchtowerWeak.
  ///
  /// In en, this message translates to:
  /// **'Weak Passwords'**
  String get watchtowerWeak;

  /// No description provided for @watchtowerReused.
  ///
  /// In en, this message translates to:
  /// **'Reused Passwords'**
  String get watchtowerReused;

  /// No description provided for @watchtowerBreached.
  ///
  /// In en, this message translates to:
  /// **'HIBP Breaches'**
  String get watchtowerBreached;

  /// No description provided for @watchtowerMissing2Fa.
  ///
  /// In en, this message translates to:
  /// **'Missing 2FA'**
  String get watchtowerMissing2Fa;

  /// No description provided for @watchtowerFixNow.
  ///
  /// In en, this message translates to:
  /// **'Fix Now'**
  String get watchtowerFixNow;

  /// No description provided for @watchtowerAllClear.
  ///
  /// In en, this message translates to:
  /// **'No critical password issues found!'**
  String get watchtowerAllClear;

  /// No description provided for @generatorPassphraseTab.
  ///
  /// In en, this message translates to:
  /// **'EFF Passphrase'**
  String get generatorPassphraseTab;

  /// No description provided for @generatorPasswordTab.
  ///
  /// In en, this message translates to:
  /// **'Random Password'**
  String get generatorPasswordTab;

  /// No description provided for @generatorWordsCount.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get generatorWordsCount;

  /// No description provided for @generatorLength.
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get generatorLength;

  /// No description provided for @generatorRegenerate.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get generatorRegenerate;

  /// No description provided for @generatorUsePassword.
  ///
  /// In en, this message translates to:
  /// **'Use Password'**
  String get generatorUsePassword;

  /// No description provided for @vaultPlusSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Protect Your Vault+'**
  String get vaultPlusSetupTitle;

  /// No description provided for @vaultPlusPassphraseLabel.
  ///
  /// In en, this message translates to:
  /// **'Vault+ Passphrase (min 8 chars, rec 20+)'**
  String get vaultPlusPassphraseLabel;

  /// No description provided for @vaultPlusPassphraseHint.
  ///
  /// In en, this message translates to:
  /// **'Dedicated passphrase — no PIN on mobile for maximum security.'**
  String get vaultPlusPassphraseHint;

  /// No description provided for @vaultPlusUnlockButton.
  ///
  /// In en, this message translates to:
  /// **'Unlock Vault+'**
  String get vaultPlusUnlockButton;

  /// No description provided for @vaultPlusCaptureCamera.
  ///
  /// In en, this message translates to:
  /// **'RAM Camera Scan'**
  String get vaultPlusCaptureCamera;

  /// No description provided for @vaultPlusAddPhoto.
  ///
  /// In en, this message translates to:
  /// **'Encrypt Photo'**
  String get vaultPlusAddPhoto;

  /// No description provided for @vaultPlusAddPdf.
  ///
  /// In en, this message translates to:
  /// **'Encrypt PDF'**
  String get vaultPlusAddPdf;

  /// No description provided for @vaultPlusQuickNote.
  ///
  /// In en, this message translates to:
  /// **'Quick Encrypted Note'**
  String get vaultPlusQuickNote;

  /// No description provided for @vaultPlusFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get vaultPlusFilterAll;

  /// No description provided for @vaultPlusFilterDocs.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get vaultPlusFilterDocs;

  /// No description provided for @vaultPlusFilterPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get vaultPlusFilterPhotos;

  /// No description provided for @vaultPlusFilterNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get vaultPlusFilterNotes;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsGeneral.
  ///
  /// In en, this message translates to:
  /// **'General & Appearance'**
  String get settingsGeneral;

  /// No description provided for @settingsSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security & Biometrics'**
  String get settingsSecurity;

  /// No description provided for @settingsAutofill.
  ///
  /// In en, this message translates to:
  /// **'Autofill & Anti-Phishing'**
  String get settingsAutofill;

  /// No description provided for @settingsBackup.
  ///
  /// In en, this message translates to:
  /// **'Backup & Import (OVBK)'**
  String get settingsBackup;

  /// No description provided for @settingsDevices.
  ///
  /// In en, this message translates to:
  /// **'Devices & Sessions'**
  String get settingsDevices;

  /// No description provided for @settingsSync.
  ///
  /// In en, this message translates to:
  /// **'Sync Engine & Conflicts'**
  String get settingsSync;

  /// No description provided for @settingsRecovery.
  ///
  /// In en, this message translates to:
  /// **'Unified Recovery Kit'**
  String get settingsRecovery;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About & Privacy'**
  String get settingsAbout;

  /// No description provided for @settingsSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get settingsSignOut;

  /// No description provided for @settingsReplayTour.
  ///
  /// In en, this message translates to:
  /// **'Replay Interactive Tour'**
  String get settingsReplayTour;

  /// No description provided for @settingsDynamicBackground.
  ///
  /// In en, this message translates to:
  /// **'Dynamic 3D Background'**
  String get settingsDynamicBackground;

  /// No description provided for @settingsBgDotWave.
  ///
  /// In en, this message translates to:
  /// **'3D Dot Wave'**
  String get settingsBgDotWave;

  /// No description provided for @settingsBgCleanGrid.
  ///
  /// In en, this message translates to:
  /// **'Clean Grid'**
  String get settingsBgCleanGrid;

  /// No description provided for @settingsAppIcon.
  ///
  /// In en, this message translates to:
  /// **'Launcher Icon'**
  String get settingsAppIcon;

  /// No description provided for @settingsNeverSaveDomains.
  ///
  /// In en, this message translates to:
  /// **'Never-Save Domains'**
  String get settingsNeverSaveDomains;

  /// No description provided for @settingsAntiPhishingToggle.
  ///
  /// In en, this message translates to:
  /// **'Warn on lookalike phishing domains'**
  String get settingsAntiPhishingToggle;

  /// No description provided for @settingsExportBackup.
  ///
  /// In en, this message translates to:
  /// **'Export Encrypted OVBK Backup'**
  String get settingsExportBackup;

  /// No description provided for @settingsImportBitwarden.
  ///
  /// In en, this message translates to:
  /// **'Import Bitwarden JSON'**
  String get settingsImportBitwarden;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'vi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
