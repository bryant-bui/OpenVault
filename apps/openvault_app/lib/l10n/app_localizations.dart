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
  /// In vi, this message translates to:
  /// **'OpenVault'**
  String get appName;

  /// No description provided for @tabHome.
  ///
  /// In vi, this message translates to:
  /// **'Trang chủ'**
  String get tabHome;

  /// No description provided for @tabVaultPlus.
  ///
  /// In vi, this message translates to:
  /// **'Vault+'**
  String get tabVaultPlus;

  /// No description provided for @tabItems.
  ///
  /// In vi, this message translates to:
  /// **'Kho'**
  String get tabItems;

  /// No description provided for @quickLock.
  ///
  /// In vi, this message translates to:
  /// **'Khóa kho'**
  String get quickLock;

  /// No description provided for @quickGenerator.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mật khẩu'**
  String get quickGenerator;

  /// No description provided for @quickQrScanner.
  ///
  /// In vi, this message translates to:
  /// **'Quét mã QR 2FA'**
  String get quickQrScanner;

  /// No description provided for @quickSettings.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt'**
  String get quickSettings;

  /// No description provided for @newItem.
  ///
  /// In vi, this message translates to:
  /// **'Thêm mục mới'**
  String get newItem;

  /// No description provided for @searchPlaceholder.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm trong kho...'**
  String get searchPlaceholder;

  /// No description provided for @unlockVault.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa kho'**
  String get unlockVault;

  /// No description provided for @masterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính'**
  String get masterPassword;

  /// No description provided for @fingerprintUnlock.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa bằng Vân tay'**
  String get fingerprintUnlock;

  /// No description provided for @recoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Khóa Khôi Phục'**
  String get recoveryKey;

  /// No description provided for @tourSkip.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ qua'**
  String get tourSkip;

  /// No description provided for @tourBack.
  ///
  /// In vi, this message translates to:
  /// **'Trước'**
  String get tourBack;

  /// No description provided for @tourNext.
  ///
  /// In vi, this message translates to:
  /// **'Tiếp theo'**
  String get tourNext;

  /// No description provided for @tourDone.
  ///
  /// In vi, this message translates to:
  /// **'Hoàn tất'**
  String get tourDone;

  /// No description provided for @tourStepOf.
  ///
  /// In vi, this message translates to:
  /// **'Bước {current}/{total}'**
  String tourStepOf(int current, int total);

  /// No description provided for @flipCard.
  ///
  /// In vi, this message translates to:
  /// **'Lật thẻ'**
  String get flipCard;

  /// No description provided for @walletStack.
  ///
  /// In vi, this message translates to:
  /// **'Xếp thẻ'**
  String get walletStack;

  /// No description provided for @listView.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách'**
  String get listView;

  /// No description provided for @copyCode.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép mã'**
  String get copyCode;

  /// No description provided for @copied.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép'**
  String get copied;

  /// No description provided for @securityScore.
  ///
  /// In vi, this message translates to:
  /// **'Điểm bảo mật'**
  String get securityScore;

  /// No description provided for @watchtower.
  ///
  /// In vi, this message translates to:
  /// **'Watchtower'**
  String get watchtower;

  /// No description provided for @homeGreeting.
  ///
  /// In vi, this message translates to:
  /// **'Kho mật khẩu của bạn đang an toàn'**
  String get homeGreeting;

  /// No description provided for @vaultEmptyTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mục nào'**
  String get vaultEmptyTitle;

  /// No description provided for @vaultEmptySubtitle.
  ///
  /// In vi, this message translates to:
  /// **'Chạm nút + để lưu tài khoản, thẻ hoặc giấy tờ đầu tiên.'**
  String get vaultEmptySubtitle;

  /// No description provided for @vaultPlusBannerTitle.
  ///
  /// In vi, this message translates to:
  /// **'Két sắt Vault+ Tách Biệt'**
  String get vaultPlusBannerTitle;

  /// No description provided for @vaultPlusBannerSubtitle.
  ///
  /// In vi, this message translates to:
  /// **'Kiến trúc SafeKey 64-byte bảo vệ bằng Passphrase & Sinh trắc học.'**
  String get vaultPlusBannerSubtitle;

  /// No description provided for @accentBlueRoyal.
  ///
  /// In vi, this message translates to:
  /// **'Blue Royal'**
  String get accentBlueRoyal;

  /// No description provided for @accentIndigo.
  ///
  /// In vi, this message translates to:
  /// **'Indigo'**
  String get accentIndigo;

  /// No description provided for @accentEmerald.
  ///
  /// In vi, this message translates to:
  /// **'Ngọc lục bảo'**
  String get accentEmerald;

  /// No description provided for @accentAmber.
  ///
  /// In vi, this message translates to:
  /// **'Hổ phách'**
  String get accentAmber;

  /// No description provided for @accentCoral.
  ///
  /// In vi, this message translates to:
  /// **'Hồng san hô'**
  String get accentCoral;

  /// No description provided for @accentGraphite.
  ///
  /// In vi, this message translates to:
  /// **'Graphite'**
  String get accentGraphite;

  /// No description provided for @onboardingGetStarted.
  ///
  /// In vi, this message translates to:
  /// **'Bắt đầu ngay'**
  String get onboardingGetStarted;

  /// No description provided for @onboardingSignIn.
  ///
  /// In vi, this message translates to:
  /// **'Tôi đã có tài khoản'**
  String get onboardingSignIn;

  /// No description provided for @onboardingZeroKnowledgeTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ bạn mở được kho của mình'**
  String get onboardingZeroKnowledgeTitle;

  /// No description provided for @onboardingZeroKnowledgeBody.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu, thẻ và khóa của bạn được bảo vệ ngay trên thiết bị trước khi đồng bộ.'**
  String get onboardingZeroKnowledgeBody;

  /// No description provided for @onboardingTwoFaTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tích hợp 2FA & Passkey'**
  String get onboardingTwoFaTitle;

  /// No description provided for @onboardingTwoFaBody.
  ///
  /// In vi, this message translates to:
  /// **'Lấy mã TOTP chỉ với 1 chạm và đăng nhập không mật khẩu bằng Passkey.'**
  String get onboardingTwoFaBody;

  /// No description provided for @onboardingVaultPlusTitle.
  ///
  /// In vi, this message translates to:
  /// **'Két tài liệu Vault+ Riêng biệt'**
  String get onboardingVaultPlusTitle;

  /// No description provided for @onboardingVaultPlusBody.
  ///
  /// In vi, this message translates to:
  /// **'Lưu trữ hộ chiếu, PDF và ảnh riêng tư với SafeKey tách biệt hoàn toàn.'**
  String get onboardingVaultPlusBody;

  /// No description provided for @onboardingRecoveryTitle.
  ///
  /// In vi, this message translates to:
  /// **'Bộ Khôi Phục Thống Nhất'**
  String get onboardingRecoveryTitle;

  /// No description provided for @onboardingRecoveryBody.
  ///
  /// In vi, this message translates to:
  /// **'Một khóa OVRK duy nhất bảo vệ cả Kho chính và Vault+ để không bao giờ mất dữ liệu.'**
  String get onboardingRecoveryBody;

  /// No description provided for @authServerUrl.
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ Máy chủ Self-Hosted'**
  String get authServerUrl;

  /// No description provided for @authEmail.
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ Email'**
  String get authEmail;

  /// No description provided for @authSignInTitle.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập OpenVault'**
  String get authSignInTitle;

  /// No description provided for @authRegisterTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tạo tài khoản'**
  String get authRegisterTitle;

  /// No description provided for @authSwitchToRegister.
  ///
  /// In vi, this message translates to:
  /// **'Tạo tài khoản mới'**
  String get authSwitchToRegister;

  /// No description provided for @authSwitchToLogin.
  ///
  /// In vi, this message translates to:
  /// **'Đã có tài khoản? Đăng nhập'**
  String get authSwitchToLogin;

  /// No description provided for @authForgotPassword.
  ///
  /// In vi, this message translates to:
  /// **'Quên Mật khẩu chính?'**
  String get authForgotPassword;

  /// No description provided for @authRecoveryTitle.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục Không Biết Trước'**
  String get authRecoveryTitle;

  /// No description provided for @authRecoveryHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập Khóa Khôi Phục Thống Nhất (OVRK-...) để đặt lại mật khẩu mà không mất dữ liệu đã mã hóa.'**
  String get authRecoveryHint;

  /// No description provided for @authNewMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính mới'**
  String get authNewMasterPassword;

  /// No description provided for @authRecoverSubmit.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục & Bọc lại khóa'**
  String get authRecoverSubmit;

  /// No description provided for @authRecoveryKitSavedTitle.
  ///
  /// In vi, this message translates to:
  /// **'Lưu ngay Bộ Khôi Phục Thống Nhất'**
  String get authRecoveryKitSavedTitle;

  /// No description provided for @authRecoveryKitSavedBody.
  ///
  /// In vi, this message translates to:
  /// **'Lưu khóa OVRK ngoại tuyến. Máy chủ không thể tự đặt lại Mật khẩu chính cho bạn.'**
  String get authRecoveryKitSavedBody;

  /// No description provided for @homeFavorites.
  ///
  /// In vi, this message translates to:
  /// **'Yêu thích & Mã 2FA 1 chạm'**
  String get homeFavorites;

  /// No description provided for @homeQuickTiles.
  ///
  /// In vi, this message translates to:
  /// **'Danh mục nhanh'**
  String get homeQuickTiles;

  /// No description provided for @homeCustomize.
  ///
  /// In vi, this message translates to:
  /// **'Tùy chỉnh Trang chủ'**
  String get homeCustomize;

  /// No description provided for @homeSyncBadge.
  ///
  /// In vi, this message translates to:
  /// **'Đang đồng bộ an toàn'**
  String get homeSyncBadge;

  /// No description provided for @clipboardClearIn.
  ///
  /// In vi, this message translates to:
  /// **'Tự xóa {label} sau {seconds}s'**
  String clipboardClearIn(String label, int seconds);

  /// No description provided for @clipboardClearNow.
  ///
  /// In vi, this message translates to:
  /// **'Xóa ngay'**
  String get clipboardClearNow;

  /// No description provided for @searchRecent.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm gần đây'**
  String get searchRecent;

  /// No description provided for @searchResultsCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} kết quả khớp'**
  String searchResultsCount(int count);

  /// No description provided for @searchNoResults.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy mục nào trong kho'**
  String get searchNoResults;

  /// No description provided for @vaultAllTypes.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả 16 loại mục'**
  String get vaultAllTypes;

  /// No description provided for @vaultFolders.
  ///
  /// In vi, this message translates to:
  /// **'Thư mục'**
  String get vaultFolders;

  /// No description provided for @vaultTrash.
  ///
  /// In vi, this message translates to:
  /// **'Thùng rác'**
  String get vaultTrash;

  /// No description provided for @vaultRestore.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục'**
  String get vaultRestore;

  /// No description provided for @vaultDeleteForever.
  ///
  /// In vi, this message translates to:
  /// **'Xóa vĩnh viễn'**
  String get vaultDeleteForever;

  /// No description provided for @vaultMoveToTrash.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển vào Thùng rác'**
  String get vaultMoveToTrash;

  /// No description provided for @vaultNewFolder.
  ///
  /// In vi, this message translates to:
  /// **'Tạo thư mục mới'**
  String get vaultNewFolder;

  /// No description provided for @vaultRenameFolder.
  ///
  /// In vi, this message translates to:
  /// **'Đổi tên thư mục'**
  String get vaultRenameFolder;

  /// No description provided for @vaultDeleteFolder.
  ///
  /// In vi, this message translates to:
  /// **'Xóa thư mục'**
  String get vaultDeleteFolder;

  /// No description provided for @vaultDeleteFolderTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xóa thư mục này?'**
  String get vaultDeleteFolderTitle;

  /// No description provided for @vaultDeleteFolderBody.
  ///
  /// In vi, this message translates to:
  /// **'Thư mục \'{name}\' sẽ bị xóa. {count} mục bên trong không bị xóa mà chuyển thành không thuộc thư mục.'**
  String vaultDeleteFolderBody(String name, int count);

  /// No description provided for @homeCountFolderItems.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục trong {folder}'**
  String homeCountFolderItems(int count, String folder);

  /// No description provided for @vaultEditItem.
  ///
  /// In vi, this message translates to:
  /// **'Chỉnh sửa mục'**
  String get vaultEditItem;

  /// No description provided for @vaultSaveItem.
  ///
  /// In vi, this message translates to:
  /// **'Lưu'**
  String get vaultSaveItem;

  /// No description provided for @vaultCancel.
  ///
  /// In vi, this message translates to:
  /// **'Hủy'**
  String get vaultCancel;

  /// No description provided for @vaultItemName.
  ///
  /// In vi, this message translates to:
  /// **'Tiêu đề mục'**
  String get vaultItemName;

  /// No description provided for @vaultNotes.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú mã hóa'**
  String get vaultNotes;

  /// No description provided for @vaultFolder.
  ///
  /// In vi, this message translates to:
  /// **'Thư mục'**
  String get vaultFolder;

  /// No description provided for @vaultNoFolder.
  ///
  /// In vi, this message translates to:
  /// **'Không thuộc thư mục'**
  String get vaultNoFolder;

  /// No description provided for @vaultAllowSubdomain.
  ///
  /// In vi, this message translates to:
  /// **'Tự điền trên tên miền phụ'**
  String get vaultAllowSubdomain;

  /// No description provided for @vaultAllowSubdomainHelper.
  ///
  /// In vi, this message translates to:
  /// **'Ví dụ: mục lưu cho example.com cũng tự điền trên login.example.com.'**
  String get vaultAllowSubdomainHelper;

  /// No description provided for @vaultWifiQrTitle.
  ///
  /// In vi, this message translates to:
  /// **'Mã QR chia sẻ Wi-Fi'**
  String get vaultWifiQrTitle;

  /// No description provided for @vaultLargeType.
  ///
  /// In vi, this message translates to:
  /// **'Chữ phóng lớn'**
  String get vaultLargeType;

  /// No description provided for @vaultConflictTitle.
  ///
  /// In vi, this message translates to:
  /// **'Có hai bản khác nhau'**
  String get vaultConflictTitle;

  /// No description provided for @vaultConflictSubtitle.
  ///
  /// In vi, this message translates to:
  /// **'Một thiết bị khác vừa sửa mục này. Chọn bản bạn muốn giữ.'**
  String get vaultConflictSubtitle;

  /// No description provided for @vaultKeepLocal.
  ///
  /// In vi, this message translates to:
  /// **'Giữ bản trên máy'**
  String get vaultKeepLocal;

  /// No description provided for @vaultKeepServer.
  ///
  /// In vi, this message translates to:
  /// **'Giữ bản trên máy chủ'**
  String get vaultKeepServer;

  /// No description provided for @totpHubTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xác thực 2FA (TOTP)'**
  String get totpHubTitle;

  /// No description provided for @totpScanQrLink.
  ///
  /// In vi, this message translates to:
  /// **'Gắn mã QR vừa quét'**
  String get totpScanQrLink;

  /// No description provided for @totpManualUri.
  ///
  /// In vi, this message translates to:
  /// **'Dán liên kết otpauth:// hoặc Secret'**
  String get totpManualUri;

  /// No description provided for @totpMatchAccount.
  ///
  /// In vi, this message translates to:
  /// **'Chọn tài khoản để gắn 2FA'**
  String get totpMatchAccount;

  /// No description provided for @totpCreateNewLogin.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mục Đăng nhập mới với 2FA'**
  String get totpCreateNewLogin;

  /// No description provided for @watchtowerWeak.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu yếu'**
  String get watchtowerWeak;

  /// No description provided for @homeAlertWeakShort.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu yếu'**
  String get homeAlertWeakShort;

  /// No description provided for @homeAlertReusedShort.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu trùng'**
  String get homeAlertReusedShort;

  /// No description provided for @homeAlertBreachedShort.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu rò rỉ'**
  String get homeAlertBreachedShort;

  /// No description provided for @homeAlertEnable2FaShort.
  ///
  /// In vi, this message translates to:
  /// **'Bật xác thực'**
  String get homeAlertEnable2FaShort;

  /// No description provided for @homeAlertPasskeyShort.
  ///
  /// In vi, this message translates to:
  /// **'Thêm Passkey'**
  String get homeAlertPasskeyShort;

  /// No description provided for @homeAlertPhishingShort.
  ///
  /// In vi, this message translates to:
  /// **'Giả mạo web'**
  String get homeAlertPhishingShort;

  /// No description provided for @homeZeroIssues.
  ///
  /// In vi, this message translates to:
  /// **'0 Vấn đề'**
  String get homeZeroIssues;

  /// No description provided for @homeIssueUnit.
  ///
  /// In vi, this message translates to:
  /// **'Vấn đề'**
  String get homeIssueUnit;

  /// No description provided for @homeToFixUnit.
  ///
  /// In vi, this message translates to:
  /// **'cần xử lý'**
  String get homeToFixUnit;

  /// No description provided for @watchtowerReused.
  ///
  /// In vi, this message translates to:
  /// **'Dùng lại mật khẩu'**
  String get watchtowerReused;

  /// No description provided for @watchtowerBreached.
  ///
  /// In vi, this message translates to:
  /// **'Rò rỉ HIBP'**
  String get watchtowerBreached;

  /// No description provided for @watchtowerMissing2Fa.
  ///
  /// In vi, this message translates to:
  /// **'Thiếu bảo mật 2FA'**
  String get watchtowerMissing2Fa;

  /// No description provided for @watchtowerFixNow.
  ///
  /// In vi, this message translates to:
  /// **'Khắc phục'**
  String get watchtowerFixNow;

  /// No description provided for @watchtowerAllClear.
  ///
  /// In vi, this message translates to:
  /// **'Không phát hiện lỗ hổng mật khẩu nghiêm trọng!'**
  String get watchtowerAllClear;

  /// No description provided for @generatorPassphraseTab.
  ///
  /// In vi, this message translates to:
  /// **'Cụm từ EFF'**
  String get generatorPassphraseTab;

  /// No description provided for @generatorPasswordTab.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu ngẫu nhiên'**
  String get generatorPasswordTab;

  /// No description provided for @generatorWordsCount.
  ///
  /// In vi, this message translates to:
  /// **'Số từ'**
  String get generatorWordsCount;

  /// No description provided for @generatorLength.
  ///
  /// In vi, this message translates to:
  /// **'Độ dài'**
  String get generatorLength;

  /// No description provided for @generatorRegenerate.
  ///
  /// In vi, this message translates to:
  /// **'Tạo lại'**
  String get generatorRegenerate;

  /// No description provided for @generatorUsePassword.
  ///
  /// In vi, this message translates to:
  /// **'Dùng mật khẩu này'**
  String get generatorUsePassword;

  /// No description provided for @vaultPlusSetupTitle.
  ///
  /// In vi, this message translates to:
  /// **'Thiết lập Két Vault+'**
  String get vaultPlusSetupTitle;

  /// No description provided for @vaultPlusPassphraseLabel.
  ///
  /// In vi, this message translates to:
  /// **'Passphrase Vault+ (tối thiểu 8 ký tự, khuyến nghị >=20)'**
  String get vaultPlusPassphraseLabel;

  /// No description provided for @vaultPlusPassphraseHint.
  ///
  /// In vi, this message translates to:
  /// **'Dùng Passphrase mạnh + Sinh trắc học, tuyệt đối không dùng PIN trên di động.'**
  String get vaultPlusPassphraseHint;

  /// No description provided for @vaultPlusUnlockButton.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa Vault+'**
  String get vaultPlusUnlockButton;

  /// No description provided for @vaultPlusCaptureCamera.
  ///
  /// In vi, this message translates to:
  /// **'Chụp tài liệu'**
  String get vaultPlusCaptureCamera;

  /// No description provided for @vaultPlusAddPhoto.
  ///
  /// In vi, this message translates to:
  /// **'Mã hóa Ảnh'**
  String get vaultPlusAddPhoto;

  /// No description provided for @vaultPlusAddPdf.
  ///
  /// In vi, this message translates to:
  /// **'Mã hóa PDF'**
  String get vaultPlusAddPdf;

  /// No description provided for @vaultPlusQuickNote.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú'**
  String get vaultPlusQuickNote;

  /// No description provided for @vaultPlusFilterAll.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả'**
  String get vaultPlusFilterAll;

  /// No description provided for @vaultPlusFilterDocs.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu'**
  String get vaultPlusFilterDocs;

  /// No description provided for @vaultPlusFilterPhotos.
  ///
  /// In vi, this message translates to:
  /// **'Hình ảnh'**
  String get vaultPlusFilterPhotos;

  /// No description provided for @vaultPlusFilterNotes.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú'**
  String get vaultPlusFilterNotes;

  /// No description provided for @settingsTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt'**
  String get settingsTitle;

  /// No description provided for @settingsGeneral.
  ///
  /// In vi, this message translates to:
  /// **'Giao diện'**
  String get settingsGeneral;

  /// No description provided for @settingsSecurity.
  ///
  /// In vi, this message translates to:
  /// **'Bảo mật & Sinh trắc học'**
  String get settingsSecurity;

  /// No description provided for @settingsAutofill.
  ///
  /// In vi, this message translates to:
  /// **'Tự động điền & Chống lừa đảo'**
  String get settingsAutofill;

  /// No description provided for @settingsBackup.
  ///
  /// In vi, this message translates to:
  /// **'Sao lưu & Nhập (OVBK)'**
  String get settingsBackup;

  /// No description provided for @settingsDevices.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị & Phiên đăng nhập'**
  String get settingsDevices;

  /// No description provided for @settingsSync.
  ///
  /// In vi, this message translates to:
  /// **'Đồng bộ & Xung đột'**
  String get settingsSync;

  /// No description provided for @settingsRecovery.
  ///
  /// In vi, this message translates to:
  /// **'Bộ Khôi Phục Thống Nhất'**
  String get settingsRecovery;

  /// No description provided for @settingsAbout.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin & Quyền riêng tư'**
  String get settingsAbout;

  /// No description provided for @settingsSignOut.
  ///
  /// In vi, this message translates to:
  /// **'Đăng xuất'**
  String get settingsSignOut;

  /// No description provided for @settingsReplayTour.
  ///
  /// In vi, this message translates to:
  /// **'Xem lại Hướng dẫn Tương tác'**
  String get settingsReplayTour;

  /// No description provided for @settingsDynamicBackground.
  ///
  /// In vi, this message translates to:
  /// **'Nền 3D động'**
  String get settingsDynamicBackground;

  /// No description provided for @settingsBgDotWave.
  ///
  /// In vi, this message translates to:
  /// **'Sóng chấm 3D'**
  String get settingsBgDotWave;

  /// No description provided for @settingsBgCleanGrid.
  ///
  /// In vi, this message translates to:
  /// **'Lưới tối giản'**
  String get settingsBgCleanGrid;

  /// No description provided for @settingsAppIcon.
  ///
  /// In vi, this message translates to:
  /// **'Biểu tượng Ứng dụng'**
  String get settingsAppIcon;

  /// No description provided for @settingsNeverSaveDomains.
  ///
  /// In vi, this message translates to:
  /// **'Tên miền Không bao giờ lưu'**
  String get settingsNeverSaveDomains;

  /// No description provided for @settingsAntiPhishingToggle.
  ///
  /// In vi, this message translates to:
  /// **'Cảnh báo tên miền giả mạo (Typosquatting)'**
  String get settingsAntiPhishingToggle;

  /// No description provided for @settingsExportBackup.
  ///
  /// In vi, this message translates to:
  /// **'Xuất bản sao lưu mã hóa OVBK'**
  String get settingsExportBackup;

  /// No description provided for @settingsImportBitwarden.
  ///
  /// In vi, this message translates to:
  /// **'Nhập file JSON Bitwarden'**
  String get settingsImportBitwarden;

  /// No description provided for @autofillAndroidAutofill.
  ///
  /// In vi, this message translates to:
  /// **'Tự động điền Android'**
  String get autofillAndroidAutofill;

  /// No description provided for @autofillAutofillBlocked.
  ///
  /// In vi, this message translates to:
  /// **'Đã chặn tự động điền'**
  String get autofillAutofillBlocked;

  /// No description provided for @autofillBiometricAuthenticationFailed.
  ///
  /// In vi, this message translates to:
  /// **'Xác thực sinh trắc học không thành công.'**
  String get autofillBiometricAuthenticationFailed;

  /// No description provided for @autofillBiometricUnlockIsNotEnabledInSettings.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa sinh trắc học chưa được bật trong Cài đặt.'**
  String get autofillBiometricUnlockIsNotEnabledInSettings;

  /// No description provided for @autofillCloseStaySafe.
  ///
  /// In vi, this message translates to:
  /// **'Đóng & Giữ an toàn'**
  String get autofillCloseStaySafe;

  /// No description provided for @autofillCurrentPage.
  ///
  /// In vi, this message translates to:
  /// **'Trang đang mở'**
  String get autofillCurrentPage;

  /// No description provided for @autofillEndToEndEncryptedBeforeSync.
  ///
  /// In vi, this message translates to:
  /// **'Được bảo vệ trước khi đồng bộ'**
  String get autofillEndToEndEncryptedBeforeSync;

  /// No description provided for @autofillFillFailed.
  ///
  /// In vi, this message translates to:
  /// **'Chưa điền được tài khoản này. Chạm lại vào ô nhập rồi chọn gợi ý.'**
  String get autofillFillFailed;

  /// No description provided for @autofillFolder.
  ///
  /// In vi, this message translates to:
  /// **'Thư mục lưu trữ'**
  String get autofillFolder;

  /// No description provided for @autofillHidePassword.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn mật khẩu'**
  String get autofillHidePassword;

  /// No description provided for @autofillIncorrectMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính không chính xác.'**
  String get autofillIncorrectMasterPassword;

  /// No description provided for @autofillKeyProtectionInOpenVault.
  ///
  /// In vi, this message translates to:
  /// **'Bảo vệ khóa trong OpenVault'**
  String get autofillKeyProtectionInOpenVault;

  /// No description provided for @autofillMatchingItems.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục khớp'**
  String autofillMatchingItems(int count);

  /// No description provided for @autofillNeverSave.
  ///
  /// In vi, this message translates to:
  /// **'Không bao giờ lưu'**
  String get autofillNeverSave;

  /// No description provided for @autofillNewItem.
  ///
  /// In vi, this message translates to:
  /// **'Mục mới'**
  String get autofillNewItem;

  /// No description provided for @autofillNewPassword.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mật khẩu mới'**
  String get autofillNewPassword;

  /// No description provided for @autofillNoFolder.
  ///
  /// In vi, this message translates to:
  /// **'Không có thư mục'**
  String get autofillNoFolder;

  /// No description provided for @autofillNoSavedLoginsMatchThisAppOrDomain.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có thông tin đăng nhập khớp với trang này.'**
  String get autofillNoSavedLoginsMatchThisAppOrDomain;

  /// No description provided for @autofillNoSavedPasskeysInYourVaultYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có Passkey nào trong kho.'**
  String get autofillNoSavedPasskeysInYourVaultYet;

  /// No description provided for @autofillNotNow.
  ///
  /// In vi, this message translates to:
  /// **'Không phải lúc này'**
  String get autofillNotNow;

  /// No description provided for @autofillOpenCredentialManagerSettings.
  ///
  /// In vi, this message translates to:
  /// **'Mở Cài đặt Credential Manager'**
  String get autofillOpenCredentialManagerSettings;

  /// No description provided for @autofillOpenOpenVault.
  ///
  /// In vi, this message translates to:
  /// **'Mở kho OpenVault'**
  String get autofillOpenOpenVault;

  /// No description provided for @autofillOpenVaultAndroid14Provider.
  ///
  /// In vi, this message translates to:
  /// **'OpenVault · Trình cung cấp Android 14+'**
  String get autofillOpenVaultAndroid14Provider;

  /// No description provided for @autofillOpenVaultAutofill.
  ///
  /// In vi, this message translates to:
  /// **'OpenVault · Tự động điền'**
  String get autofillOpenVaultAutofill;

  /// No description provided for @autofillOpenVaultAutofill2.
  ///
  /// In vi, this message translates to:
  /// **'Tự động điền OpenVault'**
  String get autofillOpenVaultAutofill2;

  /// No description provided for @autofillOpenVaultHasBlockedPasswordAndPasskeyAutofill.
  ///
  /// In vi, this message translates to:
  /// **'OpenVault đã khóa điền mật khẩu và Passkey trên trang này.'**
  String get autofillOpenVaultHasBlockedPasswordAndPasskeyAutofill;

  /// No description provided for @autofillOpenVaultMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính OpenVault'**
  String get autofillOpenVaultMasterPassword;

  /// No description provided for @autofillOpenVaultSuggestions.
  ///
  /// In vi, this message translates to:
  /// **'Gợi ý từ OpenVault'**
  String get autofillOpenVaultSuggestions;

  /// No description provided for @autofillOpenVaultToInspect.
  ///
  /// In vi, this message translates to:
  /// **'Mở kho để tự kiểm tra'**
  String get autofillOpenVaultToInspect;

  /// No description provided for @autofillPasskeyPromptsAreRenderedByAndroidCredential.
  ///
  /// In vi, this message translates to:
  /// **'Hộp thoại xác thực Passkey do hệ điều hành Android Credential Manager vẽ. Khóa riêng tư được lưu mã hóa đầu cuối trong OpenVault.'**
  String get autofillPasskeyPromptsAreRenderedByAndroidCredential;

  /// No description provided for @autofillPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu'**
  String get autofillPassword;

  /// No description provided for @autofillPleaseEnterBothDomainAndPassword.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập tên miền và mật khẩu.'**
  String get autofillPleaseEnterBothDomainAndPassword;

  /// No description provided for @autofillSaveNewPassword.
  ///
  /// In vi, this message translates to:
  /// **'Lưu mật khẩu mới'**
  String get autofillSaveNewPassword;

  /// No description provided for @autofillSaveToOpenVault.
  ///
  /// In vi, this message translates to:
  /// **'Lưu vào OpenVault'**
  String get autofillSaveToOpenVault;

  /// No description provided for @autofillSaveToOpenVault2.
  ///
  /// In vi, this message translates to:
  /// **'Lưu vào OpenVault?'**
  String get autofillSaveToOpenVault2;

  /// No description provided for @autofillSavedDomain.
  ///
  /// In vi, this message translates to:
  /// **'Tên miền đã lưu'**
  String get autofillSavedDomain;

  /// No description provided for @autofillSavedDomainNotIdentified.
  ///
  /// In vi, this message translates to:
  /// **'Chưa xác định tên miền đã lưu'**
  String get autofillSavedDomainNotIdentified;

  /// No description provided for @autofillSavedPasskeys.
  ///
  /// In vi, this message translates to:
  /// **'Passkey đã lưu'**
  String get autofillSavedPasskeys;

  /// No description provided for @autofillSecurityWarning.
  ///
  /// In vi, this message translates to:
  /// **'Cảnh báo bảo mật'**
  String get autofillSecurityWarning;

  /// No description provided for @autofillShowPassword.
  ///
  /// In vi, this message translates to:
  /// **'Hiện mật khẩu'**
  String get autofillShowPassword;

  /// No description provided for @autofillSignInWithPasskey.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập bằng Passkey'**
  String get autofillSignInWithPasskey;

  /// No description provided for @autofillSiteApp.
  ///
  /// In vi, this message translates to:
  /// **'Trang web / Ứng dụng'**
  String get autofillSiteApp;

  /// No description provided for @autofillSuspicious.
  ///
  /// In vi, this message translates to:
  /// **'Đáng ngờ'**
  String get autofillSuspicious;

  /// No description provided for @autofillSuspiciousDomainAutofillBlocked.
  ///
  /// In vi, this message translates to:
  /// **'Tên miền lạ — Ngăn tự động điền'**
  String get autofillSuspiciousDomainAutofillBlocked;

  /// No description provided for @autofillSuspiciousDomainLooksLikeAutofillSuggestions.
  ///
  /// In vi, this message translates to:
  /// **'Tên miền lạ ({domain}) gần giống {spoofedFrom} — đã chặn gợi ý tự động điền.'**
  String autofillSuspiciousDomainLooksLikeAutofillSuggestions(
    String domain,
    String spoofedFrom,
  );

  /// No description provided for @autofillSystemCredentialManagerSettingsCouldNotBe.
  ///
  /// In vi, this message translates to:
  /// **'Không thể mở Trình quản lý thông tin xác thực hệ thống trên thiết bị này. Vào Cài đặt Android → Mật khẩu, khóa truy cập & tài khoản để chọn OpenVault.'**
  String get autofillSystemCredentialManagerSettingsCouldNotBe;

  /// No description provided for @autofillSystemSetup.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt hệ thống'**
  String get autofillSystemSetup;

  /// No description provided for @autofillTheCurrentPageLooksLikeALookalikeAnd.
  ///
  /// In vi, this message translates to:
  /// **'Trang đang mở có dấu hiệu giả mạo và không khớp với tên miền đã lưu trong OpenVault.'**
  String get autofillTheCurrentPageLooksLikeALookalikeAnd;

  /// No description provided for @autofillTrusted.
  ///
  /// In vi, this message translates to:
  /// **'An toàn'**
  String get autofillTrusted;

  /// No description provided for @autofillUnableToUnlockVault.
  ///
  /// In vi, this message translates to:
  /// **'Không thể mở khóa kho.'**
  String get autofillUnableToUnlockVault;

  /// No description provided for @autofillUnlockToAutofill.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa để tự động điền'**
  String get autofillUnlockToAutofill;

  /// No description provided for @autofillUnlockVault.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa để xem Passkey'**
  String get autofillUnlockVault;

  /// No description provided for @autofillUnverified.
  ///
  /// In vi, this message translates to:
  /// **'Chưa xác minh'**
  String get autofillUnverified;

  /// No description provided for @autofillUnverifiedDomain.
  ///
  /// In vi, this message translates to:
  /// **'Tên miền không xác định'**
  String get autofillUnverifiedDomain;

  /// No description provided for @autofillUpdate.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật'**
  String get autofillUpdate;

  /// No description provided for @autofillUpdateInOpenVault.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật trong OpenVault'**
  String get autofillUpdateInOpenVault;

  /// No description provided for @autofillUsername.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản'**
  String get autofillUsername;

  /// No description provided for @autofillVaultIsLockedUnlockToViewAutofillSuggestions.
  ///
  /// In vi, this message translates to:
  /// **'Kho đang khóa — hãy mở khóa để xem gợi ý tự động điền.'**
  String get autofillVaultIsLockedUnlockToViewAutofillSuggestions;

  /// No description provided for @autofillVaultIsLockedUnlockToViewSavedPasskeys.
  ///
  /// In vi, this message translates to:
  /// **'Kho đang khóa — mở khóa để xem Passkey đã lưu.'**
  String get autofillVaultIsLockedUnlockToViewSavedPasskeys;

  /// No description provided for @autofillViewWarning.
  ///
  /// In vi, this message translates to:
  /// **'Xem cảnh báo bảo mật'**
  String get autofillViewWarning;

  /// No description provided for @settings15Min.
  ///
  /// In vi, this message translates to:
  /// **'15 phút'**
  String get settings15Min;

  /// No description provided for @settings15Sec.
  ///
  /// In vi, this message translates to:
  /// **'15 giây'**
  String get settings15Sec;

  /// No description provided for @settings1AndroidSettingsPasswordsPasskeysAccounts.
  ///
  /// In vi, this message translates to:
  /// **'1. Cài đặt Android -> Mật khẩu, khóa truy cập & tài khoản -> Chọn OpenVault.\n2. Chrome -> Cài đặt -> Dịch vụ tự động điền -> Tự động điền bằng dịch vụ khác.'**
  String get settings1AndroidSettingsPasswordsPasskeysAccounts;

  /// No description provided for @settings1Min.
  ///
  /// In vi, this message translates to:
  /// **'1 phút'**
  String get settings1Min;

  /// No description provided for @settings256Bit.
  ///
  /// In vi, this message translates to:
  /// **'256-bit'**
  String get settings256Bit;

  /// No description provided for @settings2Min.
  ///
  /// In vi, this message translates to:
  /// **'2 phút'**
  String get settings2Min;

  /// No description provided for @settings30Days.
  ///
  /// In vi, this message translates to:
  /// **'30 ngày'**
  String get settings30Days;

  /// No description provided for @settings30Min.
  ///
  /// In vi, this message translates to:
  /// **'30 phút'**
  String get settings30Min;

  /// No description provided for @settings30Sec.
  ///
  /// In vi, this message translates to:
  /// **'30 giây'**
  String get settings30Sec;

  /// No description provided for @settings3DFloatingWave.
  ///
  /// In vi, this message translates to:
  /// **'Sóng hạt nổi 3D'**
  String get settings3DFloatingWave;

  /// No description provided for @settings5Min.
  ///
  /// In vi, this message translates to:
  /// **'5 phút'**
  String get settings5Min;

  /// No description provided for @settings60Days.
  ///
  /// In vi, this message translates to:
  /// **'60 ngày'**
  String get settings60Days;

  /// No description provided for @settings64MiB3Iterations.
  ///
  /// In vi, this message translates to:
  /// **'64 MiB · 3 lượt'**
  String get settings64MiB3Iterations;

  /// No description provided for @settings6Months.
  ///
  /// In vi, this message translates to:
  /// **'6 tháng'**
  String get settings6Months;

  /// No description provided for @settingsAbout2.
  ///
  /// In vi, this message translates to:
  /// **'Giới thiệu'**
  String get settingsAbout2;

  /// No description provided for @settingsAccentColor.
  ///
  /// In vi, this message translates to:
  /// **'Màu nhấn chủ đạo'**
  String get settingsAccentColor;

  /// No description provided for @settingsAccount.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin tài khoản'**
  String get settingsAccount;

  /// No description provided for @settingsAccountSecurity.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản & Bảo mật'**
  String get settingsAccountSecurity;

  /// No description provided for @settingsAdvanced.
  ///
  /// In vi, this message translates to:
  /// **'Nâng cao'**
  String get settingsAdvanced;

  /// No description provided for @settingsAlertImmediatelyWhenWatchtowerDetectsExposure.
  ///
  /// In vi, this message translates to:
  /// **'Báo ngay khi Watchtower phát hiện lộ'**
  String get settingsAlertImmediatelyWhenWatchtowerDetectsExposure;

  /// No description provided for @settingsAllAppearanceSecurityAndNotification.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả tùy chọn giao diện, bảo mật và thông báo sẽ về mặc định. Dữ liệu kho vẫn giữ nguyên.'**
  String get settingsAllAppearanceSecurityAndNotification;

  /// No description provided for @settingsAllWatchtowerPasswordAndStrengthChecksRun100.
  ///
  /// In vi, this message translates to:
  /// **'Mọi kiểm tra mật khẩu và độ mạnh Watchtower đều chạy 100% cục bộ trên thiết bị của bạn.'**
  String get settingsAllWatchtowerPasswordAndStrengthChecksRun100;

  /// No description provided for @settingsAllowScreenshots.
  ///
  /// In vi, this message translates to:
  /// **'Cho phép chụp màn hình'**
  String get settingsAllowScreenshots;

  /// No description provided for @settingsAndroid14CredentialManagerSavedPasskeys.
  ///
  /// In vi, this message translates to:
  /// **'Android 14+ Credential Manager · {passkeyCount} passkey đã lưu'**
  String settingsAndroid14CredentialManagerSavedPasskeys(int passkeyCount);

  /// No description provided for @settingsAntiPhishingProtection.
  ///
  /// In vi, this message translates to:
  /// **'Cảnh báo giả mạo (Anti-Phishing)'**
  String get settingsAntiPhishingProtection;

  /// No description provided for @settingsAppIcon2.
  ///
  /// In vi, this message translates to:
  /// **'Biểu tượng'**
  String get settingsAppIcon2;

  /// No description provided for @settingsAppIconChangeFailed.
  ///
  /// In vi, this message translates to:
  /// **'Chưa đổi được biểu tượng. Thử lại sau nhé.'**
  String get settingsAppIconChangeFailed;

  /// No description provided for @settingsAppearance.
  ///
  /// In vi, this message translates to:
  /// **'Chủ đề'**
  String get settingsAppearance;

  /// No description provided for @settingsAutoClearSensitiveDataAfterS.
  ///
  /// In vi, this message translates to:
  /// **'Tự xóa dữ liệu nhạy cảm sau {seconds}s'**
  String settingsAutoClearSensitiveDataAfterS(int seconds);

  /// No description provided for @settingsAutoLock.
  ///
  /// In vi, this message translates to:
  /// **'Tự động khóa'**
  String get settingsAutoLock;

  /// No description provided for @settingsAutoLockTimeout.
  ///
  /// In vi, this message translates to:
  /// **'Khóa khi thoát'**
  String get settingsAutoLockTimeout;

  /// No description provided for @settingsAutofillPasskey.
  ///
  /// In vi, this message translates to:
  /// **'Tự động điền'**
  String get settingsAutofillPasskey;

  /// No description provided for @settingsAutofillSetup.
  ///
  /// In vi, this message translates to:
  /// **'Thiết lập Tự động điền'**
  String get settingsAutofillSetup;

  /// No description provided for @settingsBackgroundPattern.
  ///
  /// In vi, this message translates to:
  /// **'Họa tiết nền'**
  String get settingsBackgroundPattern;

  /// No description provided for @settingsBgTheme.
  ///
  /// In vi, this message translates to:
  /// **'Chủ đề nền'**
  String get settingsBgTheme;

  /// No description provided for @settingsBackupImportExport.
  ///
  /// In vi, this message translates to:
  /// **'Sao lưu & Khôi phục'**
  String get settingsBackupImportExport;

  /// No description provided for @settingsBackupPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu sao lưu (≥ 8 ký tự)'**
  String get settingsBackupPassword;

  /// No description provided for @settingsBackupPassword8Chars.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mã hóa (≥ 8 ký tự)'**
  String get settingsBackupPassword8Chars;

  /// No description provided for @settingsBackupPasswordMustBeAtLeast8Characters.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu sao lưu cần tối thiểu 8 ký tự.'**
  String get settingsBackupPasswordMustBeAtLeast8Characters;

  /// No description provided for @settingsBasicInfo.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin cơ bản'**
  String get settingsBasicInfo;

  /// No description provided for @settingsBiometricUnlock.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa sinh trắc học'**
  String get settingsBiometricUnlock;

  /// No description provided for @settingsBiometrics.
  ///
  /// In vi, this message translates to:
  /// **'Sinh trắc học'**
  String get settingsBiometrics;

  /// No description provided for @settingsBuiltByOpenVaultCommunity.
  ///
  /// In vi, this message translates to:
  /// **'Phát triển bởi cộng đồng OpenVault'**
  String get settingsBuiltByOpenVaultCommunity;

  /// No description provided for @settingsCacheCleared.
  ///
  /// In vi, this message translates to:
  /// **'Đã dọn bộ nhớ đệm.'**
  String get settingsCacheCleared;

  /// No description provided for @settingsCardsDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ & Giấy tờ tùy thân'**
  String get settingsCardsDocuments;

  /// No description provided for @settingsChangeMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Đổi mật khẩu chính'**
  String get settingsChangeMasterPassword;

  /// No description provided for @settingsClear.
  ///
  /// In vi, this message translates to:
  /// **'Dọn dẹp'**
  String get settingsClear;

  /// No description provided for @settingsClearAfter.
  ///
  /// In vi, this message translates to:
  /// **'Xóa sau'**
  String get settingsClearAfter;

  /// No description provided for @settingsClearClipboard.
  ///
  /// In vi, this message translates to:
  /// **'Xóa bộ nhớ tạm'**
  String get settingsClearClipboard;

  /// No description provided for @settingsClearImageCacheAndRecentSearchHistory.
  ///
  /// In vi, this message translates to:
  /// **'Xóa bộ nhớ đệm ảnh và lịch sử tìm kiếm'**
  String get settingsClearImageCacheAndRecentSearchHistory;

  /// No description provided for @settingsClearInMemoryCache.
  ///
  /// In vi, this message translates to:
  /// **'Dọn bộ nhớ đệm'**
  String get settingsClearInMemoryCache;

  /// No description provided for @settingsClipboard.
  ///
  /// In vi, this message translates to:
  /// **'Bộ nhớ tạm'**
  String get settingsClipboard;

  /// No description provided for @settingsClipboardNotification.
  ///
  /// In vi, this message translates to:
  /// **'Thông báo bộ nhớ tạm'**
  String get settingsClipboardNotification;

  /// No description provided for @settingsClose.
  ///
  /// In vi, this message translates to:
  /// **'Đóng'**
  String get settingsClose;

  /// No description provided for @settingsCloudSync.
  ///
  /// In vi, this message translates to:
  /// **'Đồng bộ đám mây'**
  String get settingsCloudSync;

  /// No description provided for @settingsConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận'**
  String get settingsConfirm;

  /// No description provided for @settingsConfirmMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận mật khẩu chính'**
  String get settingsConfirmMasterPassword;

  /// No description provided for @settingsConfirmNewPassword.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận mật khẩu mới'**
  String get settingsConfirmNewPassword;

  /// No description provided for @settingsConfirmationPasswordDoesNotMatch.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu xác nhận không khớp.'**
  String get settingsConfirmationPasswordDoesNotMatch;

  /// No description provided for @settingsCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép {fileName}'**
  String settingsCopied(String fileName);

  /// No description provided for @settingsCopied2.
  ///
  /// In vi, this message translates to:
  /// **'Đã chép'**
  String get settingsCopied2;

  /// No description provided for @settingsCopy.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép'**
  String get settingsCopy;

  /// No description provided for @settingsCreateEncryptedBackup.
  ///
  /// In vi, this message translates to:
  /// **'Tạo bản sao lưu mã hóa'**
  String get settingsCreateEncryptedBackup;

  /// No description provided for @settingsCreateEncryptedBackup2.
  ///
  /// In vi, this message translates to:
  /// **'Tạo bản sao lưu mã hóa'**
  String get settingsCreateEncryptedBackup2;

  /// No description provided for @settingsCreatedOVBKV1EncryptedBackup.
  ///
  /// In vi, this message translates to:
  /// **'Đã tạo bản sao lưu mã hóa OVBK v1.'**
  String get settingsCreatedOVBKV1EncryptedBackup;

  /// No description provided for @settingsCryptoStorage.
  ///
  /// In vi, this message translates to:
  /// **'Mã hóa & Bộ nhớ'**
  String get settingsCryptoStorage;

  /// No description provided for @settingsCurrentPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu hiện tại'**
  String get settingsCurrentPassword;

  /// No description provided for @settingsDataSystem.
  ///
  /// In vi, this message translates to:
  /// **'Dữ liệu & Hệ thống'**
  String get settingsDataSystem;

  /// No description provided for @settingsDark.
  ///
  /// In vi, this message translates to:
  /// **'Tối'**
  String get settingsDark;

  /// No description provided for @settingsDefault.
  ///
  /// In vi, this message translates to:
  /// **'Mặc định'**
  String get settingsDefault;

  /// No description provided for @settingsDelete.
  ///
  /// In vi, this message translates to:
  /// **'Xóa'**
  String get settingsDelete;

  /// No description provided for @settingsDeleteBackup.
  ///
  /// In vi, this message translates to:
  /// **'Xóa bản sao lưu?'**
  String get settingsDeleteBackup;

  /// No description provided for @settingsDevices2.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị'**
  String get settingsDevices2;

  /// No description provided for @settingsDisplayName.
  ///
  /// In vi, this message translates to:
  /// **'Tên hiển thị'**
  String get settingsDisplayName;

  /// No description provided for @settingsDisplayQuietHours.
  ///
  /// In vi, this message translates to:
  /// **'Hiển thị & Thời gian'**
  String get settingsDisplayQuietHours;

  /// No description provided for @settingsEditDisplayName.
  ///
  /// In vi, this message translates to:
  /// **'Đổi tên hiển thị'**
  String get settingsEditDisplayName;

  /// No description provided for @settingsEn.
  ///
  /// In vi, this message translates to:
  /// **'vi'**
  String get settingsEn;

  /// No description provided for @settingsEnableChromeAutofillUsingAnotherServiceIfUsing.
  ///
  /// In vi, this message translates to:
  /// **'Bật Chrome Autofill using another service nếu dùng Chrome'**
  String get settingsEnableChromeAutofillUsingAnotherServiceIfUsing;

  /// No description provided for @settingsEnableNotifications.
  ///
  /// In vi, this message translates to:
  /// **'Cho phép thông báo'**
  String get settingsEnableNotifications;

  /// No description provided for @settingsEndToEndEncryption.
  ///
  /// In vi, this message translates to:
  /// **'Mã hóa đầu cuối'**
  String get settingsEndToEndEncryption;

  /// No description provided for @settingsEnterAValidDomainEGExampleCom.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tên miền hợp lệ (ví dụ: example.com) chưa có trong danh sách.'**
  String get settingsEnterAValidDomainEGExampleCom;

  /// No description provided for @settingsExpiryReminders.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc nhở hết hạn'**
  String get settingsExpiryReminders;

  /// No description provided for @settingsExportOVBK.
  ///
  /// In vi, this message translates to:
  /// **'Xuất OVBK'**
  String get settingsExportOVBK;

  /// No description provided for @settingsExportVault.
  ///
  /// In vi, this message translates to:
  /// **'Xuất kho mật khẩu'**
  String get settingsExportVault;

  /// No description provided for @settingsFetchFaviconsForSavedLoginItems.
  ///
  /// In vi, this message translates to:
  /// **'Tải favicon cho các mục đăng nhập đã lưu'**
  String get settingsFetchFaviconsForSavedLoginItems;

  /// No description provided for @settingsGenerateNewKey.
  ///
  /// In vi, this message translates to:
  /// **'Tạo khóa mới'**
  String get settingsGenerateNewKey;

  /// No description provided for @settingsGenerateNewRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Tạo khóa khôi phục mới?'**
  String get settingsGenerateNewRecoveryKey;

  /// No description provided for @settingsGotIt.
  ///
  /// In vi, this message translates to:
  /// **'Đã hiểu'**
  String get settingsGotIt;

  /// No description provided for @settingsGrid.
  ///
  /// In vi, this message translates to:
  /// **'Lưới'**
  String get settingsGrid;

  /// No description provided for @settingsGuides.
  ///
  /// In vi, this message translates to:
  /// **'Hướng dẫn'**
  String get settingsGuides;

  /// No description provided for @settingsHapticFeedback.
  ///
  /// In vi, this message translates to:
  /// **'Phản hồi xúc giác'**
  String get settingsHapticFeedback;

  /// No description provided for @settingsHide.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn'**
  String get settingsHide;

  /// No description provided for @settingsHideSensitiveDetails.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn nội dung nhạy cảm'**
  String get settingsHideSensitiveDetails;

  /// No description provided for @settingsImmediately.
  ///
  /// In vi, this message translates to:
  /// **'Ngay lập tức'**
  String get settingsImmediately;

  /// No description provided for @settingsImportExport.
  ///
  /// In vi, this message translates to:
  /// **'Nhập & Xuất dữ liệu'**
  String get settingsImportExport;

  /// No description provided for @settingsImportFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không thể nhập dữ liệu.'**
  String get settingsImportFailed;

  /// No description provided for @settingsImportFromOtherApps.
  ///
  /// In vi, this message translates to:
  /// **'Nhập từ ứng dụng khác'**
  String get settingsImportFromOtherApps;

  /// No description provided for @settingsImportRestore.
  ///
  /// In vi, this message translates to:
  /// **'Nhập & Khôi phục dữ liệu'**
  String get settingsImportRestore;

  /// No description provided for @settingsImportedItemsIntoVault.
  ///
  /// In vi, this message translates to:
  /// **'Đã nhập {importedCount} mục vào kho.'**
  String settingsImportedItemsIntoVault(int importedCount);

  /// No description provided for @settingsInMemoryDecryptionKeysWillBeWipedYou.
  ///
  /// In vi, this message translates to:
  /// **'Kho sẽ khóa lại. Bạn cần Mật khẩu chính để mở lại.'**
  String get settingsInMemoryDecryptionKeysWillBeWipedYou;

  /// No description provided for @settingsIncorrectMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính không đúng.'**
  String get settingsIncorrectMasterPassword;

  /// No description provided for @settingsInteractiveDotGrid.
  ///
  /// In vi, this message translates to:
  /// **'Lưới chấm hắt sáng'**
  String get settingsInteractiveDotGrid;

  /// No description provided for @settingsItems.
  ///
  /// In vi, this message translates to:
  /// **'mục'**
  String get settingsItems;

  /// No description provided for @settingsJSONOvbkPayload.
  ///
  /// In vi, this message translates to:
  /// **'Nội dung JSON / .ovbk'**
  String get settingsJSONOvbkPayload;

  /// No description provided for @settingsKeepOffToProtectSecretsFromScreenshots.
  ///
  /// In vi, this message translates to:
  /// **'Nên tắt để tránh lộ ảnh chụp màn hình và ảnh thu nhỏ.'**
  String get settingsKeepOffToProtectSecretsFromScreenshots;

  /// No description provided for @settingsLanguage.
  ///
  /// In vi, this message translates to:
  /// **'Ngôn ngữ'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageApp.
  ///
  /// In vi, this message translates to:
  /// **'Ngôn ngữ & Trải nghiệm'**
  String get settingsLanguageApp;

  /// No description provided for @settingsLight.
  ///
  /// In vi, this message translates to:
  /// **'Sáng'**
  String get settingsLight;

  /// No description provided for @settingsLiveCountdownInTheStatusBar.
  ///
  /// In vi, this message translates to:
  /// **'Đếm ngược trực tiếp trên thanh trạng thái'**
  String get settingsLiveCountdownInTheStatusBar;

  /// No description provided for @settingsLockVaultNow.
  ///
  /// In vi, this message translates to:
  /// **'Khóa kho ngay'**
  String get settingsLockVaultNow;

  /// No description provided for @settingsMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính'**
  String get settingsMasterPassword;

  /// No description provided for @settingsMasterPasswordUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Đã cập nhật mật khẩu chính.'**
  String get settingsMasterPasswordUpdated;

  /// No description provided for @settingsMasterPasswordsDecryptionKeysAndVaultRecords.
  ///
  /// In vi, this message translates to:
  /// **'Mọi mật khẩu chính, khóa giải mã và dữ liệu kho đều được mã hóa trên thiết bị trước khi rời máy.'**
  String get settingsMasterPasswordsDecryptionKeysAndVaultRecords;

  /// No description provided for @settingsMinimal.
  ///
  /// In vi, this message translates to:
  /// **'Tối giản'**
  String get settingsMinimal;

  /// No description provided for @settingsMissing2FAAlerts.
  ///
  /// In vi, this message translates to:
  /// **'Cảnh báo xác thực 2 bước'**
  String get settingsMissing2FAAlerts;

  /// No description provided for @settingsMonthly.
  ///
  /// In vi, this message translates to:
  /// **'Hàng tháng'**
  String get settingsMonthly;

  /// No description provided for @settingsNeverSaveDomains2.
  ///
  /// In vi, this message translates to:
  /// **'Danh sách \"Không bao giờ lưu\"'**
  String get settingsNeverSaveDomains2;

  /// No description provided for @settingsNewPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mới'**
  String get settingsNewPassword;

  /// No description provided for @settingsNewPasswordMustBeAtLeast8Characters.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mới cần tối thiểu 8 ký tự.'**
  String get settingsNewPasswordMustBeAtLeast8Characters;

  /// No description provided for @settingsNoActiveDevicesRecorded.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có thiết bị nào được ghi nhận.'**
  String get settingsNoActiveDevicesRecorded;

  /// No description provided for @settingsNoBackupsExportedInThisSessionYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có bản sao lưu nào trên máy này. Tạo bản sao lưu mã hoá ở trên, danh sách sẽ hiện tại đây.'**
  String get settingsNoBackupsExportedInThisSessionYet;

  /// No description provided for @settingsNoExcludedDomains.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tên miền loại trừ.'**
  String get settingsNoExcludedDomains;

  /// No description provided for @settingsNoRecoveryKeyHasBeenGeneratedInThis.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có khóa khôi phục nào được tạo trên phiên này.'**
  String get settingsNoRecoveryKeyHasBeenGeneratedInThis;

  /// No description provided for @settingsNotSet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có'**
  String get settingsNotSet;

  /// No description provided for @settingsNotSignedIn.
  ///
  /// In vi, this message translates to:
  /// **'Chưa đăng nhập'**
  String get settingsNotSignedIn;

  /// No description provided for @settingsNotificationsPaused.
  ///
  /// In vi, this message translates to:
  /// **'Đã tạm tắt thông báo'**
  String get settingsNotificationsPaused;

  /// No description provided for @settingsNotify3DaysBeforePermanentPurge.
  ///
  /// In vi, this message translates to:
  /// **'Báo trước 3 ngày khi sắp xóa vĩnh viễn'**
  String get settingsNotify3DaysBeforePermanentPurge;

  /// No description provided for @settingsNotifyOnNewDeviceLoginOrSyncSession.
  ///
  /// In vi, this message translates to:
  /// **'Khi có phiên truy cập hoặc đồng bộ mới'**
  String get settingsNotifyOnNewDeviceLoginOrSyncSession;

  /// No description provided for @settingsOVBKV1EncryptedJSON.
  ///
  /// In vi, this message translates to:
  /// **'JSON mã hóa OVBK v1'**
  String get settingsOVBKV1EncryptedJSON;

  /// No description provided for @settingsOVBKV1FormatPasswordProtected.
  ///
  /// In vi, this message translates to:
  /// **'Định dạng OVBK v1 · Bảo vệ mật khẩu sao lưu'**
  String get settingsOVBKV1FormatPasswordProtected;

  /// No description provided for @settingsOff.
  ///
  /// In vi, this message translates to:
  /// **'Đang tắt'**
  String get settingsOff;

  /// No description provided for @settingsOff2.
  ///
  /// In vi, this message translates to:
  /// **'Tắt'**
  String get settingsOff2;

  /// No description provided for @settingsOfflineBackup.
  ///
  /// In vi, this message translates to:
  /// **'Sao lưu ngoại tuyến'**
  String get settingsOfflineBackup;

  /// No description provided for @settingsOn.
  ///
  /// In vi, this message translates to:
  /// **'Đang bật'**
  String get settingsOn;

  /// No description provided for @settingsOnlyYourCurrentDeviceSessionWillRemainActive.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ phiên trên thiết bị hiện tại được giữ lại.'**
  String get settingsOnlyYourCurrentDeviceSessionWillRemainActive;

  /// No description provided for @settingsOpenSettings.
  ///
  /// In vi, this message translates to:
  /// **'Mở Cài đặt'**
  String get settingsOpenSettings;

  /// No description provided for @settingsOpenSourceLicenses.
  ///
  /// In vi, this message translates to:
  /// **'Ghi nhận & Giấy phép mở'**
  String get settingsOpenSourceLicenses;

  /// No description provided for @settingsOpenVaultAutofillsUsernamesPasswordsAnd2FA.
  ///
  /// In vi, this message translates to:
  /// **'OpenVault tự động điền tên đăng nhập, mật khẩu và mã 2FA mượt mà trên mọi ứng dụng Android và Chrome.'**
  String get settingsOpenVaultAutofillsUsernamesPasswordsAnd2FA;

  /// No description provided for @settingsOpenVaultForAndroid.
  ///
  /// In vi, this message translates to:
  /// **'OpenVault cho Android {version}'**
  String settingsOpenVaultForAndroid(String version);

  /// No description provided for @settingsPasskeyProvider.
  ///
  /// In vi, this message translates to:
  /// **'Trình cung cấp Passkey'**
  String get settingsPasskeyProvider;

  /// No description provided for @settingsPassportsDriverLicensesPaymentCards.
  ///
  /// In vi, this message translates to:
  /// **'Passport, GPLX, thẻ thanh toán'**
  String get settingsPassportsDriverLicensesPaymentCards;

  /// No description provided for @settingsPasswordBreachAlerts.
  ///
  /// In vi, this message translates to:
  /// **'Rò rỉ mật khẩu'**
  String get settingsPasswordBreachAlerts;

  /// No description provided for @settingsPauseAlertsFrom22000700.
  ///
  /// In vi, this message translates to:
  /// **'Tạm dừng từ 22:00 – 07:00'**
  String get settingsPauseAlertsFrom22000700;

  /// No description provided for @settingsPeriodicCheckup.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra định kỳ'**
  String get settingsPeriodicCheckup;

  /// No description provided for @settingsPleaseEnterYourMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập Mật khẩu chính.'**
  String get settingsPleaseEnterYourMasterPassword;

  /// No description provided for @settingsPleasePasteJSONOVBKBackupContent.
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng dán nội dung JSON / OVBK.'**
  String get settingsPleasePasteJSONOVBKBackupContent;

  /// No description provided for @settingsPrivacy.
  ///
  /// In vi, this message translates to:
  /// **'Quyền riêng tư'**
  String get settingsPrivacy;

  /// No description provided for @settingsQuietHours.
  ///
  /// In vi, this message translates to:
  /// **'Giờ yên tĩnh'**
  String get settingsQuietHours;

  /// No description provided for @settingsReEncryptLocallyWithArgon2id.
  ///
  /// In vi, this message translates to:
  /// **'Mã hóa lại cục bộ bằng Argon2id'**
  String get settingsReEncryptLocallyWithArgon2id;

  /// No description provided for @settingsRecentlyDeletedItems.
  ///
  /// In vi, this message translates to:
  /// **'Mục đã xóa gần đây'**
  String get settingsRecentlyDeletedItems;

  /// No description provided for @settingsRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Khóa khôi phục'**
  String get settingsRecoveryKey;

  /// No description provided for @settingsRedactAccountNamesOnTheLockScreen.
  ///
  /// In vi, this message translates to:
  /// **'Che tên tài khoản trên màn hình khóa'**
  String get settingsRedactAccountNamesOnTheLockScreen;

  /// No description provided for @settingsRegenerate.
  ///
  /// In vi, this message translates to:
  /// **'Tạo khóa mới'**
  String get settingsRegenerate;

  /// No description provided for @settingsRemindBeforeExpiry.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc trước hạn'**
  String get settingsRemindBeforeExpiry;

  /// No description provided for @settingsRemindersNotifications.
  ///
  /// In vi, this message translates to:
  /// **'Thông báo'**
  String get settingsRemindersNotifications;

  /// No description provided for @settingsReplayQuickTour.
  ///
  /// In vi, this message translates to:
  /// **'Xem lại hướng dẫn nhanh'**
  String get settingsReplayQuickTour;

  /// No description provided for @settingsReplayWelcomeOnboarding.
  ///
  /// In vi, this message translates to:
  /// **'Xem lại hướng dẫn chào mừng'**
  String get settingsReplayWelcomeOnboarding;

  /// No description provided for @settingsReset.
  ///
  /// In vi, this message translates to:
  /// **'Đặt lại'**
  String get settingsReset;

  /// No description provided for @settingsResetAllSettings.
  ///
  /// In vi, this message translates to:
  /// **'Đặt lại cài đặt mặc định?'**
  String get settingsResetAllSettings;

  /// No description provided for @settingsResetSettingsToDefaults.
  ///
  /// In vi, this message translates to:
  /// **'Đặt lại cài đặt mặc định'**
  String get settingsResetSettingsToDefaults;

  /// No description provided for @settingsResets9StepMobile4StepVaultTours.
  ///
  /// In vi, this message translates to:
  /// **'Đặt lại hướng dẫn 9 bước Mobile & 4 bước Vault+'**
  String get settingsResets9StepMobile4StepVaultTours;

  /// No description provided for @settingsRestoreFromOvbkBackup.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục từ tệp .ovbk'**
  String get settingsRestoreFromOvbkBackup;

  /// No description provided for @settingsReusedPasswordAlerts.
  ///
  /// In vi, this message translates to:
  /// **'Cảnh báo mật khẩu trùng'**
  String get settingsReusedPasswordAlerts;

  /// No description provided for @settingsReveal.
  ///
  /// In vi, this message translates to:
  /// **'Hiện'**
  String get settingsReveal;

  /// No description provided for @settingsRevoke.
  ///
  /// In vi, this message translates to:
  /// **'Thu hồi'**
  String get settingsRevoke;

  /// No description provided for @settingsRevokeAll.
  ///
  /// In vi, this message translates to:
  /// **'Thu hồi tất cả'**
  String get settingsRevokeAll;

  /// No description provided for @settingsRevokeDevice.
  ///
  /// In vi, this message translates to:
  /// **'Thu hồi thiết bị?'**
  String get settingsRevokeDevice;

  /// No description provided for @settingsRevokeCurrentDevice.
  ///
  /// In vi, this message translates to:
  /// **'Thu hồi thiết bị này?'**
  String get settingsRevokeCurrentDevice;

  /// No description provided for @settingsRevokeCurrentDeviceMessage.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị này sẽ bị đăng xuất ngay. Bạn cần đăng nhập lại để tiếp tục.'**
  String get settingsRevokeCurrentDeviceMessage;

  /// No description provided for @settingsSaveMobileData.
  ///
  /// In vi, this message translates to:
  /// **'Tiết kiệm dữ liệu di động'**
  String get settingsSaveMobileData;

  /// No description provided for @settingsSavedItems.
  ///
  /// In vi, this message translates to:
  /// **'Mục đã lưu'**
  String get settingsSavedItems;

  /// No description provided for @settingsSecurity2.
  ///
  /// In vi, this message translates to:
  /// **'Bảo mật'**
  String get settingsSecurity2;

  /// No description provided for @settingsSecurityAlerts.
  ///
  /// In vi, this message translates to:
  /// **'Cảnh báo bảo mật'**
  String get settingsSecurityAlerts;

  /// No description provided for @settingsSecurityExpiryRemindersActive.
  ///
  /// In vi, this message translates to:
  /// **'Đang bật cảnh báo & nhắc hạn'**
  String get settingsSecurityExpiryRemindersActive;

  /// No description provided for @settingsSecurityKeys.
  ///
  /// In vi, this message translates to:
  /// **'Bảo mật & Riêng tư'**
  String get settingsSecurityKeys;

  /// No description provided for @settingsSelectOpenVaultInAndroidPasswordsPasskeys.
  ///
  /// In vi, this message translates to:
  /// **'Chọn OpenVault trong Android Passwords, passkeys & accounts'**
  String get settingsSelectOpenVaultInAndroidPasswordsPasskeys;

  /// No description provided for @settingsSessionExportsNotSavedToDisk.
  ///
  /// In vi, this message translates to:
  /// **'Bản sao lưu phiên này (chưa lưu ra tệp)'**
  String get settingsSessionExportsNotSavedToDisk;

  /// No description provided for @settingsSettingsResetToDefaults.
  ///
  /// In vi, this message translates to:
  /// **'Đã khôi phục cài đặt mặc định.'**
  String get settingsSettingsResetToDefaults;

  /// No description provided for @settingsShowWebsiteIcons.
  ///
  /// In vi, this message translates to:
  /// **'Hiển thị biểu tượng web'**
  String get settingsShowWebsiteIcons;

  /// No description provided for @settingsSignInToSyncYourVault.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập để đồng bộ kho'**
  String get settingsSignInToSyncYourVault;

  /// No description provided for @settingsSignOut2.
  ///
  /// In vi, this message translates to:
  /// **'Đăng xuất tài khoản?'**
  String get settingsSignOut2;

  /// No description provided for @settingsSignOutAllOtherDevices.
  ///
  /// In vi, this message translates to:
  /// **'Đăng xuất khỏi tất cả thiết bị khác'**
  String get settingsSignOutAllOtherDevices;

  /// No description provided for @settingsSignOutOfAllOtherDevices.
  ///
  /// In vi, this message translates to:
  /// **'Đăng xuất khỏi tất cả thiết bị khác?'**
  String get settingsSignOutOfAllOtherDevices;

  /// No description provided for @settingsSignedInDevices.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị đã đăng nhập'**
  String get settingsSignedInDevices;

  /// No description provided for @settingsSignedInDevices2.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị đã đăng nhập'**
  String get settingsSignedInDevices2;

  /// No description provided for @settingsStartScreen.
  ///
  /// In vi, this message translates to:
  /// **'Màn hình khởi đầu'**
  String get settingsStartScreen;

  /// No description provided for @settingsStaticWaveOrGridPattern.
  ///
  /// In vi, this message translates to:
  /// **'Họa tiết sóng hoặc lưới tĩnh'**
  String get settingsStaticWaveOrGridPattern;

  /// No description provided for @settingsSubtleVibrationOnCopyOrUnlock.
  ///
  /// In vi, this message translates to:
  /// **'Rung nhẹ khi sao chép hoặc mở khóa'**
  String get settingsSubtleVibrationOnCopyOrUnlock;

  /// No description provided for @settingsSystemMode.
  ///
  /// In vi, this message translates to:
  /// **'Hệ thống'**
  String get settingsSystemMode;

  /// No description provided for @settingsSync2.
  ///
  /// In vi, this message translates to:
  /// **'Đồng bộ'**
  String get settingsSync2;

  /// No description provided for @settingsSyncConflicts.
  ///
  /// In vi, this message translates to:
  /// **'Xung đột đồng bộ'**
  String get settingsSyncConflicts;

  /// No description provided for @settingsSyncServer.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ đồng bộ'**
  String get settingsSyncServer;

  /// No description provided for @settingsTapOpenSettingsBelow.
  ///
  /// In vi, this message translates to:
  /// **'Chạm Mở Cài đặt ở bên dưới'**
  String get settingsTapOpenSettingsBelow;

  /// No description provided for @settingsTermsPrivacy.
  ///
  /// In vi, this message translates to:
  /// **'Điều khoản & Chính sách'**
  String get settingsTermsPrivacy;

  /// No description provided for @settingsThemeColors.
  ///
  /// In vi, this message translates to:
  /// **'Giao diện & Màu sắc'**
  String get settingsThemeColors;

  /// No description provided for @settingsThisDeviceActive.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị này · Đang hoạt động'**
  String get settingsThisDeviceActive;

  /// No description provided for @settingsUnableToChangePassword.
  ///
  /// In vi, this message translates to:
  /// **'Không thể đổi mật khẩu.'**
  String get settingsUnableToChangePassword;

  /// No description provided for @settingsUnableToGenerateRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Không thể tạo khóa khôi phục.'**
  String get settingsUnableToGenerateRecoveryKey;

  /// No description provided for @settingsUnlock.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa'**
  String get settingsUnlock;

  /// No description provided for @settingsUnlockWithFingerprintOrFace.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa bằng vân tay hoặc khuôn mặt'**
  String get settingsUnlockWithFingerprintOrFace;

  /// No description provided for @settingsUnrecognizedSignIns.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị lạ đăng nhập'**
  String get settingsUnrecognizedSignIns;

  /// No description provided for @settingsUpdateMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật mật khẩu chính'**
  String get settingsUpdateMasterPassword;

  /// No description provided for @settingsUseThisKeyToRecoverYourVaultIf.
  ///
  /// In vi, this message translates to:
  /// **'Dùng khóa này để mở lại kho nếu bạn quên mật khẩu chính. Không chia sẻ cho bất kỳ ai.'**
  String get settingsUseThisKeyToRecoverYourVaultIf;

  /// No description provided for @settingsVault.
  ///
  /// In vi, this message translates to:
  /// **'Kho lưu trữ'**
  String get settingsVault;

  /// No description provided for @settingsVerify.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận'**
  String get settingsVerify;

  /// No description provided for @settingsVerifyAutofillService.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra Dịch vụ Tự động điền'**
  String get settingsVerifyAutofillService;

  /// No description provided for @settingsVerifyMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Xác minh Mật khẩu chính'**
  String get settingsVerifyMasterPassword;

  /// No description provided for @settingsWarnOnLookalikeDomainsBeforeAutofilling.
  ///
  /// In vi, this message translates to:
  /// **'Cảnh báo tên miền tương tự trước khi tự động điền'**
  String get settingsWarnOnLookalikeDomainsBeforeAutofilling;

  /// No description provided for @settingsWave.
  ///
  /// In vi, this message translates to:
  /// **'Sóng'**
  String get settingsWave;

  /// No description provided for @settingsWeakPasswordAlerts.
  ///
  /// In vi, this message translates to:
  /// **'Cảnh báo mật khẩu yếu'**
  String get settingsWeakPasswordAlerts;

  /// No description provided for @settingsWeekly.
  ///
  /// In vi, this message translates to:
  /// **'Hàng tuần'**
  String get settingsWeekly;

  /// No description provided for @settingsWiFiOnlySync.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ đồng bộ qua Wi-Fi'**
  String get settingsWiFiOnlySync;

  /// No description provided for @settingsYourPreviousRecoveryKeyWillNoLongerWork.
  ///
  /// In vi, this message translates to:
  /// **'Khóa khôi phục cũ sẽ không còn hiệu lực.'**
  String get settingsYourPreviousRecoveryKeyWillNoLongerWork;

  /// No description provided for @settingsYourVaultIsReEncryptedLocallyWithArgon2id.
  ///
  /// In vi, this message translates to:
  /// **'Kho dữ liệu sẽ được mã hóa lại cục bộ bằng Argon2id trước khi đồng bộ.'**
  String get settingsYourVaultIsReEncryptedLocallyWithArgon2id;

  /// No description provided for @settingsZeroKnowledgePolicy.
  ///
  /// In vi, this message translates to:
  /// **'Chính sách Zero-Knowledge'**
  String get settingsZeroKnowledgePolicy;

  /// No description provided for @tourAddEncryptedDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Thêm tài liệu mã hóa'**
  String get tourAddEncryptedDocuments;

  /// No description provided for @tourAutoLockLockNow.
  ///
  /// In vi, this message translates to:
  /// **'Tự khóa phiên & Khóa ngay'**
  String get tourAutoLockLockNow;

  /// No description provided for @tourCaptureIDsAndPassportsStraightIntoEncryptedRAM.
  ///
  /// In vi, this message translates to:
  /// **'Chụp giấy tờ, tự nhận diện góc. Ảnh chỉ ở bộ nhớ tạm.'**
  String get tourCaptureIDsAndPassportsStraightIntoEncryptedRAM;

  /// No description provided for @tourContextFilters.
  ///
  /// In vi, this message translates to:
  /// **'Bộ lọc ngữ cảnh'**
  String get tourContextFilters;

  /// No description provided for @tourCustomizeQuickView.
  ///
  /// In vi, this message translates to:
  /// **'Tùy chỉnh & Xem nhanh'**
  String get tourCustomizeQuickView;

  /// No description provided for @tourFavorites1Tap2FA.
  ///
  /// In vi, this message translates to:
  /// **'Yêu Thích & 2FA 1 chạm'**
  String get tourFavorites1Tap2FA;

  /// No description provided for @tourFilterDocumentsByIDPassportOrFinanceOr.
  ///
  /// In vi, this message translates to:
  /// **'Lọc tài liệu, đổi xem Lưới hoặc Danh sách.'**
  String get tourFilterDocumentsByIDPassportOrFinanceOr;

  /// No description provided for @tourFilterGridListToggle.
  ///
  /// In vi, this message translates to:
  /// **'Lọc & Đổi Lưới / Danh sách'**
  String get tourFilterGridListToggle;

  /// No description provided for @tourFoldersAddNewItem.
  ///
  /// In vi, this message translates to:
  /// **'Thư mục & Thêm mục mới'**
  String get tourFoldersAddNewItem;

  /// No description provided for @tourGroupItemsIntoFoldersWithCreateOrTap.
  ///
  /// In vi, this message translates to:
  /// **'Tab Kho: gom mục theo thư mục, chạm + thêm mới.'**
  String get tourGroupItemsIntoFoldersWithCreateOrTap;

  /// No description provided for @tourItemsVaultVaultSafe.
  ///
  /// In vi, this message translates to:
  /// **'Kho Items & Két sắt Vault+'**
  String get tourItemsVaultVaultSafe;

  /// No description provided for @tourQuicklyCopyPinnedAccountsAnd2FACodesRight.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép nhanh tài khoản đã ghim và mã 2FA.'**
  String get tourQuicklyCopyPinnedAccountsAnd2FACodesRight;

  /// No description provided for @tourQuicklyFilterAccountsByWorkPersonalFinanceOr.
  ///
  /// In vi, this message translates to:
  /// **'Lọc theo Công việc, Cá nhân, Tài chính hoặc Thư mục.'**
  String get tourQuicklyFilterAccountsByWorkPersonalFinanceOr;

  /// No description provided for @tourRAMOnlyPrivateCamera.
  ///
  /// In vi, this message translates to:
  /// **'Chụp tài liệu'**
  String get tourRAMOnlyPrivateCamera;

  /// No description provided for @tourSafetyScoreWatchtower.
  ///
  /// In vi, this message translates to:
  /// **'Điểm an toàn & Watchtower'**
  String get tourSafetyScoreWatchtower;

  /// No description provided for @tourSearchSwipeRight.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm nhanh'**
  String get tourSearchSwipeRight;

  /// No description provided for @tourSwipeLeftForAccountAutofill.
  ///
  /// In vi, this message translates to:
  /// **'Avatar, Cài đặt & Khóa nhanh'**
  String get tourSwipeLeftForAccountAutofill;

  /// No description provided for @tourSwipeLeftToOpenYourProfileEnableAutofill.
  ///
  /// In vi, this message translates to:
  /// **'Chạm avatar mở Cài đặt. Vuốt phải để khóa nhanh.'**
  String get tourSwipeLeftToOpenYourProfileEnableAutofill;

  /// No description provided for @tourSwipeRightOrTapTheSearchBarTo.
  ///
  /// In vi, this message translates to:
  /// **'Chạm để tìm kiếm. Khóa: tạo mật khẩu. QR: quét 2FA.'**
  String get tourSwipeRightOrTapTheSearchBarTo;

  /// No description provided for @tourSwitchQuicklyBetweenTheRegularItemVaultAnd.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển giữa Kho và két tài liệu Vault+.'**
  String get tourSwitchQuicklyBetweenTheRegularItemVaultAnd;

  /// No description provided for @tourTapCustomizeToPinFrequentGroupsSwipeThe.
  ///
  /// In vi, this message translates to:
  /// **'Sắp xếp, ẩn/hiện widget Trang chủ tại đây.'**
  String get tourTapCustomizeToPinFrequentGroupsSwipeThe;

  /// No description provided for @tourTapOrHoldForQuickMenu.
  ///
  /// In vi, this message translates to:
  /// **'Nút + thêm mới'**
  String get tourTapOrHoldForQuickMenu;

  /// No description provided for @tourTapToAddANewItemHoldFor.
  ///
  /// In vi, this message translates to:
  /// **'Chạm + chọn loại thêm nhanh. Vault+: thêm tài liệu.'**
  String get tourTapToAddANewItemHoldFor;

  /// No description provided for @tourTapToCaptureWithTheRAMCameraPick.
  ///
  /// In vi, this message translates to:
  /// **'Chạm + để thêm ảnh, PDF hoặc ghi chú.'**
  String get tourTapToCaptureWithTheRAMCameraPick;

  /// No description provided for @tourTapToCheckWeakOrReusedPasswordsAnd.
  ///
  /// In vi, this message translates to:
  /// **'Chạm biểu đồ xem điểm; chạm cảnh báo mở Watchtower.'**
  String get tourTapToCheckWeakOrReusedPasswordsAnd;

  /// No description provided for @tourVaultLocksAgainWhenTheCountdownEndsTap.
  ///
  /// In vi, this message translates to:
  /// **'Vault+ tự khóa theo hẹn giờ. Chạm khóa để khóa ngay.'**
  String get tourVaultLocksAgainWhenTheCountdownEndsTap;

  /// No description provided for @itemAddField.
  ///
  /// In vi, this message translates to:
  /// **'Thêm thông tin'**
  String get itemAddField;

  /// No description provided for @itemAddNewField.
  ///
  /// In vi, this message translates to:
  /// **'Thêm trường mới'**
  String get itemAddNewField;

  /// No description provided for @itemAddress.
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ'**
  String get itemAddress;

  /// No description provided for @itemAddressLabel.
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ giao hàng & Hóa đơn'**
  String get itemAddressLabel;

  /// No description provided for @itemAutofillBadge.
  ///
  /// In vi, this message translates to:
  /// **'Tự động điền'**
  String get itemAutofillBadge;

  /// No description provided for @itemAvatarImageLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được ảnh, thử lại sau.'**
  String get itemAvatarImageLoadFailed;

  /// No description provided for @itemAvatarImageTooLarge.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh quá lớn, hãy chọn ảnh nhỏ hơn.'**
  String get itemAvatarImageTooLarge;

  /// No description provided for @itemAvatarLoading.
  ///
  /// In vi, this message translates to:
  /// **'Đang tải…'**
  String get itemAvatarLoading;

  /// No description provided for @itemAvatarQuickColors.
  ///
  /// In vi, this message translates to:
  /// **'Màu nền nhanh'**
  String get itemAvatarQuickColors;

  /// No description provided for @itemAvatarQuickIcons.
  ///
  /// In vi, this message translates to:
  /// **'Biểu tượng nhanh'**
  String get itemAvatarQuickIcons;

  /// No description provided for @itemAvatarTitle.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh đại diện'**
  String get itemAvatarTitle;

  /// No description provided for @itemAvatarUpload.
  ///
  /// In vi, this message translates to:
  /// **'Tải ảnh'**
  String get itemAvatarUpload;

  /// No description provided for @itemAvatarUsingUploaded.
  ///
  /// In vi, this message translates to:
  /// **'Đang dùng ảnh đã tải lên. Chọn màu/biểu tượng để thay ảnh, hoặc bấm thùng rác để về mặc định.'**
  String get itemAvatarUsingUploaded;

  /// No description provided for @itemBadgeBank.
  ///
  /// In vi, this message translates to:
  /// **'Ngân hàng'**
  String get itemBadgeBank;

  /// No description provided for @itemBadgeCrypto.
  ///
  /// In vi, this message translates to:
  /// **'Ví crypto'**
  String get itemBadgeCrypto;

  /// No description provided for @itemBadgeEncrypted.
  ///
  /// In vi, this message translates to:
  /// **'Mã hóa'**
  String get itemBadgeEncrypted;

  /// No description provided for @itemBadgeIdentity.
  ///
  /// In vi, this message translates to:
  /// **'Danh tính'**
  String get itemBadgeIdentity;

  /// No description provided for @itemBadgeLogin.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập'**
  String get itemBadgeLogin;

  /// No description provided for @itemBadgeMedical.
  ///
  /// In vi, this message translates to:
  /// **'Y tế'**
  String get itemBadgeMedical;

  /// No description provided for @itemBadgeMember.
  ///
  /// In vi, this message translates to:
  /// **'Thành viên'**
  String get itemBadgeMember;

  /// No description provided for @itemBadgeServer.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ'**
  String get itemBadgeServer;

  /// No description provided for @itemBadgeSoftware.
  ///
  /// In vi, this message translates to:
  /// **'Phần mềm'**
  String get itemBadgeSoftware;

  /// No description provided for @itemBarcodeFastScan.
  ///
  /// In vi, this message translates to:
  /// **'Mã vạch quét nhanh'**
  String get itemBarcodeFastScan;

  /// No description provided for @itemBarcodeFormat.
  ///
  /// In vi, this message translates to:
  /// **'Định dạng mã'**
  String get itemBarcodeFormat;

  /// No description provided for @itemBarcodePresentAtScanner.
  ///
  /// In vi, this message translates to:
  /// **'Đưa vào máy quét tại quầy'**
  String get itemBarcodePresentAtScanner;

  /// No description provided for @itemCardCvv.
  ///
  /// In vi, this message translates to:
  /// **'Mã CVV'**
  String get itemCardCvv;

  /// No description provided for @itemCardExpiry.
  ///
  /// In vi, this message translates to:
  /// **'Hết hạn'**
  String get itemCardExpiry;

  /// No description provided for @itemCardNumber.
  ///
  /// In vi, this message translates to:
  /// **'Số thẻ'**
  String get itemCardNumber;

  /// No description provided for @itemCardPin.
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN thẻ'**
  String get itemCardPin;

  /// No description provided for @itemCardholder.
  ///
  /// In vi, this message translates to:
  /// **'Chủ thẻ'**
  String get itemCardholder;

  /// No description provided for @itemCardholderName.
  ///
  /// In vi, this message translates to:
  /// **'Chủ thẻ'**
  String get itemCardholderName;

  /// No description provided for @itemCategory.
  ///
  /// In vi, this message translates to:
  /// **'Phân loại'**
  String get itemCategory;

  /// No description provided for @itemChooseFieldType.
  ///
  /// In vi, this message translates to:
  /// **'Chọn loại thông tin'**
  String get itemChooseFieldType;

  /// No description provided for @itemCompanyTitle.
  ///
  /// In vi, this message translates to:
  /// **'Công ty · Chức danh'**
  String get itemCompanyTitle;

  /// No description provided for @itemCopiedAutoClear.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép · tự xóa sau 30s'**
  String get itemCopiedAutoClear;

  /// No description provided for @itemCopy.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép'**
  String get itemCopy;

  /// No description provided for @itemCountry.
  ///
  /// In vi, this message translates to:
  /// **'Quốc gia'**
  String get itemCountry;

  /// No description provided for @itemCreated.
  ///
  /// In vi, this message translates to:
  /// **'Tạo lúc'**
  String get itemCreated;

  /// No description provided for @itemDateOfBirth.
  ///
  /// In vi, this message translates to:
  /// **'Ngày sinh'**
  String get itemDateOfBirth;

  /// No description provided for @itemDelete.
  ///
  /// In vi, this message translates to:
  /// **'Xóa'**
  String get itemDelete;

  /// No description provided for @itemDeleteFieldBody.
  ///
  /// In vi, this message translates to:
  /// **'Trường \"{label}\" sẽ bị xóa khỏi mục này khi bạn lưu.'**
  String itemDeleteFieldBody(String label);

  /// No description provided for @itemDeleteFieldTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xóa trường này?'**
  String get itemDeleteFieldTitle;

  /// No description provided for @itemDetailTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chi Tiết'**
  String get itemDetailTitle;

  /// No description provided for @itemEditing.
  ///
  /// In vi, this message translates to:
  /// **'Đang sửa'**
  String get itemEditing;

  /// No description provided for @itemEncryptedContent.
  ///
  /// In vi, this message translates to:
  /// **'Nội dung mã hóa'**
  String get itemEncryptedContent;

  /// No description provided for @itemExpiryMonthYear.
  ///
  /// In vi, this message translates to:
  /// **'Tháng/Năm'**
  String get itemExpiryMonthYear;

  /// No description provided for @itemExtraProtection.
  ///
  /// In vi, this message translates to:
  /// **'Bảo vệ thêm'**
  String get itemExtraProtection;

  /// No description provided for @itemHintTitle.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tên mục'**
  String get itemHintTitle;

  /// No description provided for @itemHintUsername.
  ///
  /// In vi, this message translates to:
  /// **'Tên đăng nhập hoặc email'**
  String get itemHintUsername;

  /// No description provided for @itemHintPassword.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mật khẩu'**
  String get itemHintPassword;

  /// No description provided for @itemHintTotp.
  ///
  /// In vi, this message translates to:
  /// **'Khóa bí mật hoặc otpauth://...'**
  String get itemHintTotp;

  /// No description provided for @itemHintWebsite.
  ///
  /// In vi, this message translates to:
  /// **'https://example.com'**
  String get itemHintWebsite;

  /// No description provided for @itemHintAndroidApp.
  ///
  /// In vi, this message translates to:
  /// **'com.example.app'**
  String get itemHintAndroidApp;

  /// No description provided for @itemHintNotes.
  ///
  /// In vi, this message translates to:
  /// **'Viết ghi chú...'**
  String get itemHintNotes;

  /// No description provided for @itemHintValue.
  ///
  /// In vi, this message translates to:
  /// **'Nhập thông tin...'**
  String get itemHintValue;

  /// No description provided for @itemHintSecret.
  ///
  /// In vi, this message translates to:
  /// **'Nhập giá trị bí mật...'**
  String get itemHintSecret;

  /// No description provided for @itemHintCardNumber.
  ///
  /// In vi, this message translates to:
  /// **'1234 5678 9012 3456'**
  String get itemHintCardNumber;

  /// No description provided for @itemFieldLabelHint.
  ///
  /// In vi, this message translates to:
  /// **'Tên trường'**
  String get itemFieldLabelHint;

  /// No description provided for @itemFieldValueHint.
  ///
  /// In vi, this message translates to:
  /// **'Nhập giá trị...'**
  String get itemFieldValueHint;

  /// No description provided for @itemFirstName.
  ///
  /// In vi, this message translates to:
  /// **'Tên'**
  String get itemFirstName;

  /// No description provided for @itemFullName.
  ///
  /// In vi, this message translates to:
  /// **'Họ và tên'**
  String get itemFullName;

  /// No description provided for @itemGender.
  ///
  /// In vi, this message translates to:
  /// **'Giới tính'**
  String get itemGender;

  /// No description provided for @itemHide.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn'**
  String get itemHide;

  /// No description provided for @itemHideContent.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn nội dung'**
  String get itemHideContent;

  /// No description provided for @itemLastName.
  ///
  /// In vi, this message translates to:
  /// **'Họ'**
  String get itemLastName;

  /// No description provided for @itemLastUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật lần cuối: {value}'**
  String itemLastUpdated(String value);

  /// No description provided for @itemLicenseClass.
  ///
  /// In vi, this message translates to:
  /// **'Hạng {cls}'**
  String itemLicenseClass(String cls);

  /// No description provided for @itemMonth.
  ///
  /// In vi, this message translates to:
  /// **'Tháng'**
  String get itemMonth;

  /// No description provided for @itemMoveToTrash.
  ///
  /// In vi, this message translates to:
  /// **'Xóa vào thùng rác'**
  String get itemMoveToTrash;

  /// No description provided for @itemMoveToTrashBody.
  ///
  /// In vi, this message translates to:
  /// **'Mục này sẽ chuyển vào thùng rác.'**
  String get itemMoveToTrashBody;

  /// No description provided for @itemMoveToTrashTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xóa vào thùng rác?'**
  String get itemMoveToTrashTitle;

  /// No description provided for @itemMovedToTrash.
  ///
  /// In vi, this message translates to:
  /// **'Đã chuyển vào thùng rác'**
  String get itemMovedToTrash;

  /// No description provided for @itemUndo.
  ///
  /// In vi, this message translates to:
  /// **'Hoàn tác'**
  String get itemUndo;

  /// No description provided for @itemNewAccount.
  ///
  /// In vi, this message translates to:
  /// **'Thêm tài khoản'**
  String get itemNewAccount;

  /// No description provided for @itemNewApiCredential.
  ///
  /// In vi, this message translates to:
  /// **'Thêm API Credential'**
  String get itemNewApiCredential;

  /// No description provided for @itemNewCryptoWallet.
  ///
  /// In vi, this message translates to:
  /// **'Thêm ví crypto'**
  String get itemNewCryptoWallet;

  /// No description provided for @itemNewDriverLicense.
  ///
  /// In vi, this message translates to:
  /// **'Thêm bằng lái xe'**
  String get itemNewDriverLicense;

  /// No description provided for @itemNewIdCard.
  ///
  /// In vi, this message translates to:
  /// **'Thêm ID Card'**
  String get itemNewIdCard;

  /// No description provided for @itemNewIdentity.
  ///
  /// In vi, this message translates to:
  /// **'Thêm danh tính'**
  String get itemNewIdentity;

  /// No description provided for @itemNewLogin.
  ///
  /// In vi, this message translates to:
  /// **'Thêm đăng nhập'**
  String get itemNewLogin;

  /// No description provided for @itemNewMedicalRecord.
  ///
  /// In vi, this message translates to:
  /// **'Thêm hồ sơ y tế'**
  String get itemNewMedicalRecord;

  /// No description provided for @itemNewMembershipCard.
  ///
  /// In vi, this message translates to:
  /// **'Thêm thẻ hội viên'**
  String get itemNewMembershipCard;

  /// No description provided for @itemNewPassport.
  ///
  /// In vi, this message translates to:
  /// **'Thêm hộ chiếu'**
  String get itemNewPassport;

  /// No description provided for @itemNewPaymentCard.
  ///
  /// In vi, this message translates to:
  /// **'Tạo thẻ thanh toán'**
  String get itemNewPaymentCard;

  /// No description provided for @itemNewSecureNote.
  ///
  /// In vi, this message translates to:
  /// **'Thêm ghi chú'**
  String get itemNewSecureNote;

  /// No description provided for @itemNewServer.
  ///
  /// In vi, this message translates to:
  /// **'Thêm máy chủ'**
  String get itemNewServer;

  /// No description provided for @itemNewSoftwareLicense.
  ///
  /// In vi, this message translates to:
  /// **'Thêm mã phần mềm'**
  String get itemNewSoftwareLicense;

  /// No description provided for @itemNewSshKey.
  ///
  /// In vi, this message translates to:
  /// **'Thêm SSH Key'**
  String get itemNewSshKey;

  /// No description provided for @itemNewWifiNetwork.
  ///
  /// In vi, this message translates to:
  /// **'Thêm mạng Wi-Fi'**
  String get itemNewWifiNetwork;

  /// No description provided for @itemNo.
  ///
  /// In vi, this message translates to:
  /// **'Không'**
  String get itemNo;

  /// No description provided for @itemNoCodesYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mã'**
  String get itemNoCodesYet;

  /// No description provided for @itemNoUpdateInfo.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có thông tin cập nhật'**
  String get itemNoUpdateInfo;

  /// No description provided for @itemNoteContent.
  ///
  /// In vi, this message translates to:
  /// **'Nội dung ghi chú'**
  String get itemNoteContent;

  /// No description provided for @itemPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu'**
  String get itemPassword;

  /// No description provided for @itemPasswordStrengthFair.
  ///
  /// In vi, this message translates to:
  /// **'Trung bình'**
  String get itemPasswordStrengthFair;

  /// No description provided for @itemPasswordStrengthStrong.
  ///
  /// In vi, this message translates to:
  /// **'Xuất sắc'**
  String get itemPasswordStrengthStrong;

  /// No description provided for @itemPasswordStrengthWeak.
  ///
  /// In vi, this message translates to:
  /// **'Yếu'**
  String get itemPasswordStrengthWeak;

  /// No description provided for @itemPasteCodes.
  ///
  /// In vi, this message translates to:
  /// **'Dán mã'**
  String get itemPasteCodes;

  /// No description provided for @itemPhone.
  ///
  /// In vi, this message translates to:
  /// **'Số điện thoại'**
  String get itemPhone;

  /// No description provided for @itemPickerDeveloperSection.
  ///
  /// In vi, this message translates to:
  /// **'Kỹ thuật & Mạng'**
  String get itemPickerDeveloperSection;

  /// No description provided for @itemPickerDocumentsSection.
  ///
  /// In vi, this message translates to:
  /// **'Giấy tờ & Hồ sơ'**
  String get itemPickerDocumentsSection;

  /// No description provided for @itemPickerFinanceSection.
  ///
  /// In vi, this message translates to:
  /// **'Tài chính & Thành viên'**
  String get itemPickerFinanceSection;

  /// No description provided for @itemPickerLoginSection.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập'**
  String get itemPickerLoginSection;

  /// No description provided for @itemPickerNoMatches.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy loại mục phù hợp'**
  String get itemPickerNoMatches;

  /// No description provided for @itemPickerSearchHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm loại mục...'**
  String get itemPickerSearchHint;

  /// No description provided for @itemPickerSubtitle.
  ///
  /// In vi, this message translates to:
  /// **'Bạn muốn thêm loại thông tin nào?'**
  String get itemPickerSubtitle;

  /// No description provided for @itemPrimaryEmail.
  ///
  /// In vi, this message translates to:
  /// **'Email chính'**
  String get itemPrimaryEmail;

  /// No description provided for @itemQuickConnectCommand.
  ///
  /// In vi, this message translates to:
  /// **'Lệnh kết nối nhanh'**
  String get itemQuickConnectCommand;

  /// No description provided for @itemRecoveryCodes.
  ///
  /// In vi, this message translates to:
  /// **'Mã khôi phục'**
  String get itemRecoveryCodes;

  /// No description provided for @itemRecoveryCodesActive.
  ///
  /// In vi, this message translates to:
  /// **'{remaining}/{total} mã còn hiệu lực'**
  String itemRecoveryCodesActive(int remaining, int total);

  /// No description provided for @itemRecoveryPhrase.
  ///
  /// In vi, this message translates to:
  /// **'Cụm từ khôi phục'**
  String get itemRecoveryPhrase;

  /// No description provided for @itemRevealContent.
  ///
  /// In vi, this message translates to:
  /// **'Hiện nội dung'**
  String get itemRevealContent;

  /// No description provided for @itemSeedPhrase.
  ///
  /// In vi, this message translates to:
  /// **'Cụm từ khôi phục'**
  String get itemSeedPhrase;

  /// No description provided for @itemSeedWordCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} từ bí mật (BIP-39)'**
  String itemSeedWordCount(int count);

  /// No description provided for @itemSelectFolder.
  ///
  /// In vi, this message translates to:
  /// **'Chọn thư mục'**
  String get itemSelectFolder;

  /// No description provided for @itemShippingBillingAddress.
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ giao hàng & Hóa đơn'**
  String get itemShippingBillingAddress;

  /// No description provided for @itemShow.
  ///
  /// In vi, this message translates to:
  /// **'Hiện'**
  String get itemShow;

  /// No description provided for @itemStatusActive.
  ///
  /// In vi, this message translates to:
  /// **'Đang kích hoạt'**
  String get itemStatusActive;

  /// No description provided for @itemStatusExpired.
  ///
  /// In vi, this message translates to:
  /// **'Hết hạn'**
  String get itemStatusExpired;

  /// No description provided for @itemStatusPinned.
  ///
  /// In vi, this message translates to:
  /// **'Ghim'**
  String get itemStatusPinned;

  /// No description provided for @itemStatusValid.
  ///
  /// In vi, this message translates to:
  /// **'Còn hạn'**
  String get itemStatusValid;

  /// No description provided for @itemTotpGenerateFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tạo được mã 2FA từ khóa đã lưu'**
  String get itemTotpGenerateFailed;

  /// No description provided for @itemTotpLabel.
  ///
  /// In vi, this message translates to:
  /// **'Mã xác thực một lần (2FA)'**
  String get itemTotpLabel;

  /// No description provided for @itemUnfiled.
  ///
  /// In vi, this message translates to:
  /// **'Chưa phân loại'**
  String get itemUnfiled;

  /// No description provided for @itemUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật'**
  String get itemUpdated;

  /// No description provided for @itemUsername.
  ///
  /// In vi, this message translates to:
  /// **'Tên đăng nhập'**
  String get itemUsername;

  /// No description provided for @itemWalletType.
  ///
  /// In vi, this message translates to:
  /// **'Loại ví'**
  String get itemWalletType;

  /// No description provided for @itemWebsite.
  ///
  /// In vi, this message translates to:
  /// **'Trang web'**
  String get itemWebsite;

  /// No description provided for @itemAndroidApp.
  ///
  /// In vi, this message translates to:
  /// **'Ứng dụng Android'**
  String get itemAndroidApp;

  /// No description provided for @itemAndroidAppHint.
  ///
  /// In vi, this message translates to:
  /// **'Tên gói của app để tự động điền, ví dụ com.facebook.katana. Nhiều app cách nhau bằng dấu phẩy.'**
  String get itemAndroidAppHint;

  /// No description provided for @itemAndroidAppInvalid.
  ///
  /// In vi, this message translates to:
  /// **'Tên gói ứng dụng chưa đúng. Ví dụ đúng: com.facebook.katana'**
  String get itemAndroidAppInvalid;

  /// No description provided for @autofillNoMatchForApp.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mục nào gắn với app này ({packageName}). Mở mục đăng nhập, bấm Sửa và nhập tên gói này vào ô Ứng dụng Android.'**
  String autofillNoMatchForApp(String packageName);

  /// No description provided for @itemWifiQrScanHint.
  ///
  /// In vi, this message translates to:
  /// **'Quét để kết nối {ssid} không cần nhập mật khẩu'**
  String itemWifiQrScanHint(String ssid);

  /// No description provided for @itemYear.
  ///
  /// In vi, this message translates to:
  /// **'Năm'**
  String get itemYear;

  /// No description provided for @itemYes.
  ///
  /// In vi, this message translates to:
  /// **'Có'**
  String get itemYes;

  /// No description provided for @favoritesLogins.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập'**
  String get favoritesLogins;

  /// No description provided for @favoritesCards.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ'**
  String get favoritesCards;

  /// No description provided for @favoritesTitle.
  ///
  /// In vi, this message translates to:
  /// **'Yêu Thích'**
  String get favoritesTitle;

  /// No description provided for @favoritesCountItems.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục'**
  String favoritesCountItems(int count);

  /// No description provided for @favoritesPriorityPinsShownOnHome.
  ///
  /// In vi, this message translates to:
  /// **'Ghim ưu tiên · Hiển thị trên trang chủ'**
  String get favoritesPriorityPinsShownOnHome;

  /// No description provided for @favoritesSearchFavorites.
  ///
  /// In vi, this message translates to:
  /// **'Tìm trong mục yêu thích...'**
  String get favoritesSearchFavorites;

  /// No description provided for @favoritesNoFavoritesYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mục yêu thích'**
  String get favoritesNoFavoritesYet;

  /// No description provided for @favoritesStarAnItemToPin.
  ///
  /// In vi, this message translates to:
  /// **'Đánh dấu sao một mục để ghim tại đây và trên Trang chủ.'**
  String get favoritesStarAnItemToPin;

  /// No description provided for @favoritesTryAnotherKeywordOrFilter.
  ///
  /// In vi, this message translates to:
  /// **'Thử từ khóa hoặc bộ lọc khác.'**
  String get favoritesTryAnotherKeywordOrFilter;

  /// No description provided for @favoritesPinnedOnHome.
  ///
  /// In vi, this message translates to:
  /// **'Ghim trên Trang chủ'**
  String get favoritesPinnedOnHome;

  /// No description provided for @favoritesCountTop.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục đầu'**
  String favoritesCountTop(int count);

  /// No description provided for @favoritesOtherFavorites.
  ///
  /// In vi, this message translates to:
  /// **'Yêu thích khác'**
  String get favoritesOtherFavorites;

  /// No description provided for @favoritesCardBadge.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ'**
  String get favoritesCardBadge;

  /// No description provided for @walletDeleteThisCard.
  ///
  /// In vi, this message translates to:
  /// **'Xoá thẻ này?'**
  String get walletDeleteThisCard;

  /// No description provided for @walletWillBeMovedToTrash.
  ///
  /// In vi, this message translates to:
  /// **'\"{name}\" sẽ được đưa vào thùng rác.'**
  String walletWillBeMovedToTrash(String name);

  /// No description provided for @walletCancel.
  ///
  /// In vi, this message translates to:
  /// **'Huỷ'**
  String get walletCancel;

  /// No description provided for @walletDelete.
  ///
  /// In vi, this message translates to:
  /// **'Xoá'**
  String get walletDelete;

  /// No description provided for @walletNameDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá {name}'**
  String walletNameDeleted(String name);

  /// No description provided for @walletCouldNotDeleteTryAgain.
  ///
  /// In vi, this message translates to:
  /// **'Chưa xoá được, thử lại sau'**
  String get walletCouldNotDeleteTryAgain;

  /// No description provided for @walletLabelCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép {label}'**
  String walletLabelCopied(String label);

  /// No description provided for @walletPaymentCard.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ thanh toán'**
  String get walletPaymentCard;

  /// No description provided for @walletCardNumber.
  ///
  /// In vi, this message translates to:
  /// **'Số thẻ'**
  String get walletCardNumber;

  /// No description provided for @walletExpires.
  ///
  /// In vi, this message translates to:
  /// **'Hết hạn'**
  String get walletExpires;

  /// No description provided for @walletBankAccount.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản ngân hàng'**
  String get walletBankAccount;

  /// No description provided for @walletAccountNo.
  ///
  /// In vi, this message translates to:
  /// **'Số tài khoản'**
  String get walletAccountNo;

  /// No description provided for @walletCryptoWallet.
  ///
  /// In vi, this message translates to:
  /// **'Ví tiền mã hóa'**
  String get walletCryptoWallet;

  /// No description provided for @walletWalletAddress.
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ ví'**
  String get walletWalletAddress;

  /// No description provided for @walletMembershipCard.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ hội viên'**
  String get walletMembershipCard;

  /// No description provided for @walletMemberID.
  ///
  /// In vi, this message translates to:
  /// **'Mã hội viên'**
  String get walletMemberID;

  /// No description provided for @walletNameCardDetails.
  ///
  /// In vi, this message translates to:
  /// **'{name} · Chi tiết thẻ'**
  String walletNameCardDetails(String name);

  /// No description provided for @walletNameAccount.
  ///
  /// In vi, this message translates to:
  /// **'{name} · Tài khoản'**
  String walletNameAccount(String name);

  /// No description provided for @walletNameRecoveryPhrase.
  ///
  /// In vi, this message translates to:
  /// **'{name} · Cụm từ khôi phục'**
  String walletNameRecoveryPhrase(String name);

  /// No description provided for @walletNameScanCode.
  ///
  /// In vi, this message translates to:
  /// **'{name} · Quét mã'**
  String walletNameScanCode(String name);

  /// No description provided for @walletTapCardToFlip.
  ///
  /// In vi, this message translates to:
  /// **'Chạm thẻ để lật lại'**
  String get walletTapCardToFlip;

  /// No description provided for @walletDetails.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiết'**
  String get walletDetails;

  /// No description provided for @walletNoMemberIDSaved.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mã hội viên'**
  String get walletNoMemberIDSaved;

  /// No description provided for @walletNoRecoveryPhraseSaved.
  ///
  /// In vi, this message translates to:
  /// **'Chưa lưu cụm từ khôi phục'**
  String get walletNoRecoveryPhraseSaved;

  /// No description provided for @walletCardHolder.
  ///
  /// In vi, this message translates to:
  /// **'Chủ thẻ'**
  String get walletCardHolder;

  /// No description provided for @walletAccountHolder.
  ///
  /// In vi, this message translates to:
  /// **'Chủ TK'**
  String get walletAccountHolder;

  /// No description provided for @walletCardNumberShort.
  ///
  /// In vi, this message translates to:
  /// **'Số thẻ'**
  String get walletCardNumberShort;

  /// No description provided for @walletAccountNumberShort.
  ///
  /// In vi, this message translates to:
  /// **'Số TK'**
  String get walletAccountNumberShort;

  /// No description provided for @walletExpiryShort.
  ///
  /// In vi, this message translates to:
  /// **'Hết hạn'**
  String get walletExpiryShort;

  /// No description provided for @walletBranch.
  ///
  /// In vi, this message translates to:
  /// **'Chi nhánh'**
  String get walletBranch;

  /// No description provided for @homeOverview.
  ///
  /// In vi, this message translates to:
  /// **'Tổng quan'**
  String get homeOverview;

  /// No description provided for @homeWork.
  ///
  /// In vi, this message translates to:
  /// **'Công việc'**
  String get homeWork;

  /// No description provided for @homePersonal.
  ///
  /// In vi, this message translates to:
  /// **'Cá nhân'**
  String get homePersonal;

  /// No description provided for @homeFinance.
  ///
  /// In vi, this message translates to:
  /// **'Tài chính'**
  String get homeFinance;

  /// No description provided for @homeTabAlerts.
  ///
  /// In vi, this message translates to:
  /// **'Cần xử lý'**
  String get homeTabAlerts;

  /// No description provided for @homeExcellent.
  ///
  /// In vi, this message translates to:
  /// **'Rất tốt'**
  String get homeExcellent;

  /// No description provided for @homeScoreStrong.
  ///
  /// In vi, this message translates to:
  /// **'Xuất sắc'**
  String get homeScoreStrong;

  /// No description provided for @homeFair.
  ///
  /// In vi, this message translates to:
  /// **'Khá'**
  String get homeFair;

  /// No description provided for @homeWeak.
  ///
  /// In vi, this message translates to:
  /// **'Cần tăng'**
  String get homeWeak;

  /// No description provided for @homeNoDataYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có dữ liệu'**
  String get homeNoDataYet;

  /// No description provided for @homeCountItemsProtected.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục đang được bảo vệ'**
  String homeCountItemsProtected(int count);

  /// No description provided for @homeSecurityScore.
  ///
  /// In vi, this message translates to:
  /// **'Điểm an toàn'**
  String get homeSecurityScore;

  /// No description provided for @homeActionNeeded.
  ///
  /// In vi, this message translates to:
  /// **'Cần xử lý'**
  String get homeActionNeeded;

  /// No description provided for @homeWeakAndReused.
  ///
  /// In vi, this message translates to:
  /// **'{weakPlusReused} Yếu & Trùng'**
  String homeWeakAndReused(int weakPlusReused);

  /// No description provided for @homeAuthReady.
  ///
  /// In vi, this message translates to:
  /// **'Xác thực'**
  String get homeAuthReady;

  /// No description provided for @homeSearchPasswordsTwoFa.
  ///
  /// In vi, this message translates to:
  /// **'Tìm mật khẩu, 2FA...'**
  String get homeSearchPasswordsTwoFa;

  /// No description provided for @homeCountWorkItems.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục Công việc'**
  String homeCountWorkItems(int count);

  /// No description provided for @homeWorkSecurity.
  ///
  /// In vi, this message translates to:
  /// **'An toàn công việc'**
  String get homeWorkSecurity;

  /// No description provided for @homeTeamAuth.
  ///
  /// In vi, this message translates to:
  /// **'Xác thực nhóm'**
  String get homeTeamAuth;

  /// No description provided for @homeSearchSSHAPIKeyGitHub.
  ///
  /// In vi, this message translates to:
  /// **'Tìm SSH, API Key, GitHub...'**
  String get homeSearchSSHAPIKeyGitHub;

  /// No description provided for @homeCountPersonalItems.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục Cá nhân'**
  String homeCountPersonalItems(int count);

  /// No description provided for @homePersonalSecurity.
  ///
  /// In vi, this message translates to:
  /// **'An toàn cá nhân'**
  String get homePersonalSecurity;

  /// No description provided for @homeReview.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra'**
  String get homeReview;

  /// No description provided for @homeWeakCountWeak.
  ///
  /// In vi, this message translates to:
  /// **'{weakCount} Mật khẩu yếu'**
  String homeWeakCountWeak(int weakCount);

  /// No description provided for @homeSearchGmailWiFiDocs.
  ///
  /// In vi, this message translates to:
  /// **'Tìm Gmail, Wi-Fi, giấy tờ...'**
  String get homeSearchGmailWiFiDocs;

  /// No description provided for @homeCountFinanceItems.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục Tài chính'**
  String homeCountFinanceItems(int count);

  /// No description provided for @homeFinanceProtection.
  ///
  /// In vi, this message translates to:
  /// **'Bảo mật tài chính'**
  String get homeFinanceProtection;

  /// No description provided for @homeSearchBankCardsWallets.
  ///
  /// In vi, this message translates to:
  /// **'Tìm thẻ ngân hàng, ví...'**
  String get homeSearchBankCardsWallets;

  /// No description provided for @homeAlertsToResolveHighPriority.
  ///
  /// In vi, this message translates to:
  /// **'{totalIssues} cảnh báo cần xử lý ngay · Ưu tiên cao'**
  String homeAlertsToResolveHighPriority(int totalIssues);

  /// No description provided for @homeActionItems.
  ///
  /// In vi, this message translates to:
  /// **'Mục cần xử lý'**
  String get homeActionItems;

  /// No description provided for @homeAlerts.
  ///
  /// In vi, this message translates to:
  /// **'cảnh báo'**
  String get homeAlerts;

  /// No description provided for @homeAllClear.
  ///
  /// In vi, this message translates to:
  /// **'An toàn'**
  String get homeAllClear;

  /// No description provided for @homeActionNeededBadge.
  ///
  /// In vi, this message translates to:
  /// **'Cần hành động'**
  String get homeActionNeededBadge;

  /// No description provided for @homeWeakCountAccounts.
  ///
  /// In vi, this message translates to:
  /// **'{weakCount} Tài khoản'**
  String homeWeakCountAccounts(int weakCount);

  /// No description provided for @homeReused.
  ///
  /// In vi, this message translates to:
  /// **'Trùng lặp'**
  String get homeReused;

  /// No description provided for @homeReusedCountAccounts.
  ///
  /// In vi, this message translates to:
  /// **'{reusedCount} Tài khoản'**
  String homeReusedCountAccounts(int reusedCount);

  /// No description provided for @homeSearchWeakReusedOrBreached.
  ///
  /// In vi, this message translates to:
  /// **'Tìm mục yếu, trùng hoặc rò rỉ...'**
  String get homeSearchWeakReusedOrBreached;

  /// No description provided for @homeFixPasswords.
  ///
  /// In vi, this message translates to:
  /// **'Đổi mật khẩu'**
  String get homeFixPasswords;

  /// No description provided for @homeNoLoginAccountsYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tài khoản đăng nhập'**
  String get homeNoLoginAccountsYet;

  /// No description provided for @homeStrong.
  ///
  /// In vi, this message translates to:
  /// **'Mạnh'**
  String get homeStrong;

  /// No description provided for @homeStrongPasswords.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mạnh'**
  String get homeStrongPasswords;

  /// No description provided for @homeUnique.
  ///
  /// In vi, this message translates to:
  /// **'Không trùng'**
  String get homeUnique;

  /// No description provided for @homeUniquePasswords.
  ///
  /// In vi, this message translates to:
  /// **'Không trùng lặp'**
  String get homeUniquePasswords;

  /// No description provided for @homeNotBreached.
  ///
  /// In vi, this message translates to:
  /// **'Chưa rò rỉ'**
  String get homeNotBreached;

  /// No description provided for @homeTwoFaEnabled.
  ///
  /// In vi, this message translates to:
  /// **'Có 2FA'**
  String get homeTwoFaEnabled;

  /// No description provided for @homePasskeyEnabled.
  ///
  /// In vi, this message translates to:
  /// **'Có Passkey'**
  String get homePasskeyEnabled;

  /// No description provided for @homeAllClearWave.
  ///
  /// In vi, this message translates to:
  /// **'Đạt hết'**
  String get homeAllClearWave;

  /// No description provided for @homeIssuesToFix.
  ///
  /// In vi, this message translates to:
  /// **'{issues} cần xử lý'**
  String homeIssuesToFix(int issues);

  /// No description provided for @homeLabelHealthyTotalAccounts.
  ///
  /// In vi, this message translates to:
  /// **'{label} · {healthy}/{total} tài khoản'**
  String homeLabelHealthyTotalAccounts(String label, int healthy, int total);

  /// No description provided for @homeGeneratedPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu tạo nhanh'**
  String get homeGeneratedPassword;

  /// No description provided for @homeGeneral.
  ///
  /// In vi, this message translates to:
  /// **'Chung'**
  String get homeGeneral;

  /// No description provided for @homeEnvironment.
  ///
  /// In vi, this message translates to:
  /// **'Môi trường'**
  String get homeEnvironment;

  /// No description provided for @homeCardholder.
  ///
  /// In vi, this message translates to:
  /// **'Chủ thẻ'**
  String get homeCardholder;

  /// No description provided for @homeAccount.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản'**
  String get homeAccount;

  /// No description provided for @homeSecretKey.
  ///
  /// In vi, this message translates to:
  /// **'Khóa bí mật'**
  String get homeSecretKey;

  /// No description provided for @homeCardNumber.
  ///
  /// In vi, this message translates to:
  /// **'Số thẻ'**
  String get homeCardNumber;

  /// No description provided for @homePassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu'**
  String get homePassword;

  /// No description provided for @homeUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Mới sửa'**
  String get homeUpdated;

  /// No description provided for @homeCopiedCheck.
  ///
  /// In vi, this message translates to:
  /// **'Đã chép ✓'**
  String get homeCopiedCheck;

  /// No description provided for @homeCopy.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép'**
  String get homeCopy;

  /// No description provided for @homeViewDetails.
  ///
  /// In vi, this message translates to:
  /// **'Xem chi tiết'**
  String get homeViewDetails;

  /// No description provided for @homeNoUpdateTime.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có thời gian cập nhật'**
  String get homeNoUpdateTime;

  /// No description provided for @homeDayMonthHourMinuteUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật · {day}/{month} {hour}:{minute}'**
  String homeDayMonthHourMinuteUpdated(
    int day,
    int month,
    String hour,
    String minute,
  );

  /// No description provided for @homeScanning.
  ///
  /// In vi, this message translates to:
  /// **'Đang quét...'**
  String get homeScanning;

  /// No description provided for @homeCheckedCheck.
  ///
  /// In vi, this message translates to:
  /// **'Đã kiểm tra ✓'**
  String get homeCheckedCheck;

  /// No description provided for @homeDisabled.
  ///
  /// In vi, this message translates to:
  /// **'Chưa bật'**
  String get homeDisabled;

  /// No description provided for @homeSecurityVault.
  ///
  /// In vi, this message translates to:
  /// **'Kho bảo mật'**
  String get homeSecurityVault;

  /// No description provided for @homeTapTheChartForDetails.
  ///
  /// In vi, this message translates to:
  /// **'Chạm biểu đồ để xem chi tiết'**
  String get homeTapTheChartForDetails;

  /// No description provided for @homeChartTotalScore.
  ///
  /// In vi, this message translates to:
  /// **'Tổng điểm'**
  String get homeChartTotalScore;

  /// No description provided for @homeChartNeedsAction.
  ///
  /// In vi, this message translates to:
  /// **'Vấn đề'**
  String get homeChartNeedsAction;

  /// No description provided for @homeChartPeriodWeek.
  ///
  /// In vi, this message translates to:
  /// **'Tuần'**
  String get homeChartPeriodWeek;

  /// No description provided for @homeChartPeriodMonth.
  ///
  /// In vi, this message translates to:
  /// **'Tháng'**
  String get homeChartPeriodMonth;

  /// No description provided for @homeChartPeriodQuarter.
  ///
  /// In vi, this message translates to:
  /// **'Quý'**
  String get homeChartPeriodQuarter;

  /// No description provided for @homeChartPeriodYear.
  ///
  /// In vi, this message translates to:
  /// **'Năm'**
  String get homeChartPeriodYear;

  /// No description provided for @homeChartWeekLabel.
  ///
  /// In vi, this message translates to:
  /// **'Tuần {week}/{year}'**
  String homeChartWeekLabel(int week, int year);

  /// No description provided for @homeChartQuarterLabel.
  ///
  /// In vi, this message translates to:
  /// **'Quý {quarter}/{year}'**
  String homeChartQuarterLabel(int quarter, int year);

  /// No description provided for @homeChartYearLabel.
  ///
  /// In vi, this message translates to:
  /// **'Năm {year}'**
  String homeChartYearLabel(int year);

  /// No description provided for @homeChartMonthYear.
  ///
  /// In vi, this message translates to:
  /// **'Tháng {month}/{year}'**
  String homeChartMonthYear(int month, int year);

  /// No description provided for @homeChartScoreIssues.
  ///
  /// In vi, this message translates to:
  /// **'Tổng điểm {score} · {issues} vấn đề cần xử lý'**
  String homeChartScoreIssues(String score, int issues);

  /// No description provided for @homeChartHistoryStartsThisMonth.
  ///
  /// In vi, this message translates to:
  /// **'Lịch sử bắt đầu từ tháng này'**
  String get homeChartHistoryStartsThisMonth;

  /// No description provided for @homeChartMonthLabel.
  ///
  /// In vi, this message translates to:
  /// **'Tháng {month}/{year}'**
  String homeChartMonthLabel(int month, int year);

  /// No description provided for @homeChartYearTimeline.
  ///
  /// In vi, this message translates to:
  /// **'Điểm an toàn theo tháng · {year}'**
  String homeChartYearTimeline(int year);

  /// No description provided for @homeBack.
  ///
  /// In vi, this message translates to:
  /// **'Quay lại'**
  String get homeBack;

  /// No description provided for @homeSwipe.
  ///
  /// In vi, this message translates to:
  /// **'Vuốt thêm'**
  String get homeSwipe;

  /// No description provided for @homeViewAll.
  ///
  /// In vi, this message translates to:
  /// **'Xem tất cả'**
  String get homeViewAll;

  /// No description provided for @homeNoTwoFaYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mã 2FA'**
  String get homeNoTwoFaYet;

  /// No description provided for @homeCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã chép'**
  String get homeCopied;

  /// No description provided for @homePIN.
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN'**
  String get homePIN;

  /// No description provided for @homeNew.
  ///
  /// In vi, this message translates to:
  /// **'Đổi ngay'**
  String get homeNew;

  /// No description provided for @homeQuickGen.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhanh'**
  String get homeQuickGen;

  /// No description provided for @home6DigitRandom.
  ///
  /// In vi, this message translates to:
  /// **'6 số ngẫu nhiên'**
  String get home6DigitRandom;

  /// No description provided for @homeRandom.
  ///
  /// In vi, this message translates to:
  /// **'Ngẫu nhiên'**
  String get homeRandom;

  /// No description provided for @homeFrequentlyUsed.
  ///
  /// In vi, this message translates to:
  /// **'Thường dùng'**
  String get homeFrequentlyUsed;

  /// No description provided for @homeNoFrequentItemsYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mục thường dùng'**
  String get homeNoFrequentItemsYet;

  /// No description provided for @homeRecentActivity.
  ///
  /// In vi, this message translates to:
  /// **'Mới tạo & Cập nhật'**
  String get homeRecentActivity;

  /// No description provided for @homeCustomizeTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tùy biến giao diện Home'**
  String get homeCustomizeTitle;

  /// No description provided for @homeCollapse.
  ///
  /// In vi, this message translates to:
  /// **'Thu gọn'**
  String get homeCollapse;

  /// No description provided for @homeExpand.
  ///
  /// In vi, this message translates to:
  /// **'Mở rộng'**
  String get homeExpand;

  /// No description provided for @customizeWaveChartAndAlerts.
  ///
  /// In vi, this message translates to:
  /// **'Biểu đồ sóng & {alertsCount} mục cần xử lý'**
  String customizeWaveChartAndAlerts(int alertsCount);

  /// No description provided for @customizeSearchAndQRScan.
  ///
  /// In vi, this message translates to:
  /// **'Tìm kiếm & Quét QR'**
  String get customizeSearchAndQRScan;

  /// No description provided for @customizeFindLoginsTwoFaAndKeys.
  ///
  /// In vi, this message translates to:
  /// **'Tìm mật khẩu, 2FA & tạo khóa'**
  String get customizeFindLoginsTwoFaAndKeys;

  /// No description provided for @customizeFavorites.
  ///
  /// In vi, this message translates to:
  /// **'Yêu thích'**
  String get customizeFavorites;

  /// No description provided for @customizeFavCountPinnedAccounts.
  ///
  /// In vi, this message translates to:
  /// **'{favCount} tài khoản ghim vuốt ngang'**
  String customizeFavCountPinnedAccounts(int favCount);

  /// No description provided for @customizeLiveTwoFaCode.
  ///
  /// In vi, this message translates to:
  /// **'Mã 2FA trực tiếp'**
  String get customizeLiveTwoFaCode;

  /// No description provided for @customizeLiveTOTPCountdownAnd1.
  ///
  /// In vi, this message translates to:
  /// **'Đếm ngược TOTP & sao chép 1 chạm'**
  String get customizeLiveTOTPCountdownAnd1;

  /// No description provided for @customizeQuickGenerator.
  ///
  /// In vi, this message translates to:
  /// **'Tạo nhanh mật khẩu'**
  String get customizeQuickGenerator;

  /// No description provided for @customizeGenerateAndCopyRightOn.
  ///
  /// In vi, this message translates to:
  /// **'Sinh & sao chép ngay tại đây'**
  String get customizeGenerateAndCopyRightOn;

  /// No description provided for @customizeRecentlyCreatedAndEditedItems.
  ///
  /// In vi, this message translates to:
  /// **'Hoạt động thay đổi gần đây'**
  String get customizeRecentlyCreatedAndEditedItems;

  /// No description provided for @customizeFrequent.
  ///
  /// In vi, this message translates to:
  /// **'Thường dùng'**
  String get customizeFrequent;

  /// No description provided for @customizeQuickAccessItemsFromYour.
  ///
  /// In vi, this message translates to:
  /// **'Mục truy cập nhanh trong kho'**
  String get customizeQuickAccessItemsFromYour;

  /// No description provided for @customizeHomeTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tùy chỉnh trang chủ'**
  String get customizeHomeTitle;

  /// No description provided for @customizeToggleAndReorderWidgets.
  ///
  /// In vi, this message translates to:
  /// **'Bật/tắt & sắp xếp widget'**
  String get customizeToggleAndReorderWidgets;

  /// No description provided for @customizeChooseVisibleCardsAndReorder.
  ///
  /// In vi, this message translates to:
  /// **'Chọn thẻ hiển thị và đổi thứ tự trên Trang chủ.'**
  String get customizeChooseVisibleCardsAndReorder;

  /// No description provided for @customizeEnabledCountTotalOn.
  ///
  /// In vi, this message translates to:
  /// **'{enabledCount} / {total} bật'**
  String customizeEnabledCountTotalOn(int enabledCount, int total);

  /// No description provided for @customizeResetToDefaults.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục mặc định'**
  String get customizeResetToDefaults;

  /// No description provided for @searchSearchPasswordsTwoFaCardsNotes.
  ///
  /// In vi, this message translates to:
  /// **'Tìm mật khẩu, 2FA, thẻ, ghi chú...'**
  String get searchSearchPasswordsTwoFaCardsNotes;

  /// No description provided for @searchClearHistory.
  ///
  /// In vi, this message translates to:
  /// **'Xóa lịch sử'**
  String get searchClearHistory;

  /// No description provided for @searchNoRecentSearches.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có lịch sử tìm kiếm gần đây.'**
  String get searchNoRecentSearches;

  /// No description provided for @searchBrowseByCategory.
  ///
  /// In vi, this message translates to:
  /// **'Tìm nhanh theo loại mục'**
  String get searchBrowseByCategory;

  /// No description provided for @searchTwoFaCodes.
  ///
  /// In vi, this message translates to:
  /// **'Mã 2FA'**
  String get searchTwoFaCodes;

  /// No description provided for @searchCountCodes.
  ///
  /// In vi, this message translates to:
  /// **'{count} mã'**
  String searchCountCodes(int count);

  /// No description provided for @searchBanks.
  ///
  /// In vi, this message translates to:
  /// **'Ngân hàng'**
  String get searchBanks;

  /// No description provided for @searchCountAccounts.
  ///
  /// In vi, this message translates to:
  /// **'{count} tài khoản'**
  String searchCountAccounts(int count);

  /// No description provided for @searchCountCards.
  ///
  /// In vi, this message translates to:
  /// **'{count} thẻ'**
  String searchCountCards(int count);

  /// No description provided for @searchCrypto.
  ///
  /// In vi, this message translates to:
  /// **'Ví Crypto'**
  String get searchCrypto;

  /// No description provided for @searchCountWallets.
  ///
  /// In vi, this message translates to:
  /// **'{count} ví'**
  String searchCountWallets(int count);

  /// No description provided for @searchLocked.
  ///
  /// In vi, this message translates to:
  /// **'Đã khóa'**
  String get searchLocked;

  /// No description provided for @searchCountDocs.
  ///
  /// In vi, this message translates to:
  /// **'{count} tài liệu'**
  String searchCountDocs(int count);

  /// No description provided for @searchSmartSuggestions.
  ///
  /// In vi, this message translates to:
  /// **'Gợi ý thông minh'**
  String get searchSmartSuggestions;

  /// No description provided for @searchWeakAndReusedPasswords.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu yếu & trùng lặp'**
  String get searchWeakAndReusedPasswords;

  /// No description provided for @searchNothingToReview.
  ///
  /// In vi, this message translates to:
  /// **'Không có mục cần kiểm tra'**
  String get searchNothingToReview;

  /// No description provided for @searchItemsToReview.
  ///
  /// In vi, this message translates to:
  /// **'{totalIssues} mục cần kiểm tra ngay'**
  String searchItemsToReview(int totalIssues);

  /// No description provided for @searchFrequentAndFavorites.
  ///
  /// In vi, this message translates to:
  /// **'Mục hay truy cập & Yêu thích'**
  String get searchFrequentAndFavorites;

  /// No description provided for @searchCountPinnedItems.
  ///
  /// In vi, this message translates to:
  /// **'{count} tài khoản đã ghim'**
  String searchCountPinnedItems(int count);

  /// No description provided for @searchTotalQueryResultsFor.
  ///
  /// In vi, this message translates to:
  /// **'{total} kết quả cho \"{query}\"'**
  String searchTotalQueryResultsFor(int total, String query);

  /// No description provided for @searchBestMatch.
  ///
  /// In vi, this message translates to:
  /// **'Phù hợp nhất'**
  String get searchBestMatch;

  /// No description provided for @searchBestMatchExact.
  ///
  /// In vi, this message translates to:
  /// **'Khớp chính xác nhất'**
  String get searchBestMatchExact;

  /// No description provided for @searchCopyPassword.
  ///
  /// In vi, this message translates to:
  /// **'Chép mật khẩu'**
  String get searchCopyPassword;

  /// No description provided for @searchACCOUNTSAndKEYS.
  ///
  /// In vi, this message translates to:
  /// **'TÀI KHOẢN & KHÓA ({count})'**
  String searchACCOUNTSAndKEYS(int count);

  /// No description provided for @searchCountVAULTDOCUMENTS.
  ///
  /// In vi, this message translates to:
  /// **'TÀI LIỆU VAULT+ ({count})'**
  String searchCountVAULTDOCUMENTS(int count);

  /// No description provided for @searchVaultPlusEncrypted.
  ///
  /// In vi, this message translates to:
  /// **'Vault+ · Đã mã hóa'**
  String get searchVaultPlusEncrypted;

  /// No description provided for @syncConflictTitleShort.
  ///
  /// In vi, this message translates to:
  /// **'Có hai bản khác nhau'**
  String get syncConflictTitleShort;

  /// No description provided for @syncNoPendingSyncConflicts.
  ///
  /// In vi, this message translates to:
  /// **'Không có xung đột đồng bộ nào đang chờ.'**
  String get syncNoPendingSyncConflicts;

  /// No description provided for @syncSimulate409Conflict.
  ///
  /// In vi, this message translates to:
  /// **'Mô phỏng xung đột 409'**
  String get syncSimulate409Conflict;

  /// No description provided for @syncUnknownTime.
  ///
  /// In vi, this message translates to:
  /// **'Không rõ thời gian'**
  String get syncUnknownTime;

  /// No description provided for @syncDayMonthYearHourMinute.
  ///
  /// In vi, this message translates to:
  /// **'{day}/{month}/{year} · {hour}:{minute}'**
  String syncDayMonthYearHourMinute(
    int day,
    int month,
    int year,
    String hour,
    String minute,
  );

  /// No description provided for @syncThisItemWasModifiedOn.
  ///
  /// In vi, this message translates to:
  /// **'Mục này đã được chỉnh sửa trên 2 thiết bị khi ngoại tuyến.'**
  String get syncThisItemWasModifiedOn;

  /// No description provided for @syncVersionOnThisDevice.
  ///
  /// In vi, this message translates to:
  /// **'Bản trên thiết bị này'**
  String get syncVersionOnThisDevice;

  /// No description provided for @syncAndroidMobile.
  ///
  /// In vi, this message translates to:
  /// **'Android · OpenVault Mobile'**
  String get syncAndroidMobile;

  /// No description provided for @syncCloudVersion.
  ///
  /// In vi, this message translates to:
  /// **'Bản từ Đám mây'**
  String get syncCloudVersion;

  /// No description provided for @syncCloudSync.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ đồng bộ'**
  String get syncCloudSync;

  /// No description provided for @syncApplySelectedVersion.
  ///
  /// In vi, this message translates to:
  /// **'Áp dụng phiên bản đã chọn'**
  String get syncApplySelectedVersion;

  /// No description provided for @syncKeepBothAs2Separate.
  ///
  /// In vi, this message translates to:
  /// **'Giữ cả hai thành 2 mục riêng'**
  String get syncKeepBothAs2Separate;

  /// No description provided for @syncSelected.
  ///
  /// In vi, this message translates to:
  /// **'Đã chọn'**
  String get syncSelected;

  /// No description provided for @syncSelect.
  ///
  /// In vi, this message translates to:
  /// **'Chọn'**
  String get syncSelect;

  /// No description provided for @vaultNameCopied.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép {name}'**
  String vaultNameCopied(String name);

  /// No description provided for @vaultFolderName.
  ///
  /// In vi, this message translates to:
  /// **'Tên thư mục'**
  String get vaultFolderName;

  /// No description provided for @vaultCreate.
  ///
  /// In vi, this message translates to:
  /// **'Tạo'**
  String get vaultCreate;

  /// No description provided for @vaultVault.
  ///
  /// In vi, this message translates to:
  /// **'Kho lưu trữ'**
  String get vaultVault;

  /// No description provided for @vault0SavedItems.
  ///
  /// In vi, this message translates to:
  /// **'0 mục đã lưu'**
  String get vault0SavedItems;

  /// No description provided for @vaultYourVaultIsEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Kho lưu trữ của bạn đang trống'**
  String get vaultYourVaultIsEmpty;

  /// No description provided for @vaultStartStoringYourFirstPasswords.
  ///
  /// In vi, this message translates to:
  /// **'Bắt đầu lưu mật khẩu, thẻ thanh toán và khóa bảo mật đầu tiên chỉ trong vài giây.'**
  String get vaultStartStoringYourFirstPasswords;

  /// No description provided for @vaultAddFirstItem.
  ///
  /// In vi, this message translates to:
  /// **'Thêm mục đầu tiên'**
  String get vaultAddFirstItem;

  /// No description provided for @vaultVaultItems.
  ///
  /// In vi, this message translates to:
  /// **'Kho Lưu Trữ'**
  String get vaultVaultItems;

  /// No description provided for @vaultEncryptedItemsAES256.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục trong kho'**
  String vaultEncryptedItemsAES256(int count);

  /// No description provided for @vaultQuickSearchInVault.
  ///
  /// In vi, this message translates to:
  /// **'Tìm nhanh trong kho...'**
  String get vaultQuickSearchInVault;

  /// No description provided for @vaultPinnedCategories.
  ///
  /// In vi, this message translates to:
  /// **'Loại mục đã ghim'**
  String get vaultPinnedCategories;

  /// No description provided for @vaultCustomize.
  ///
  /// In vi, this message translates to:
  /// **'Tùy chỉnh'**
  String get vaultCustomize;

  /// No description provided for @vaultAllItemTypes.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả loại mục'**
  String get vaultAllItemTypes;

  /// No description provided for @vaultIdentitiesAPIsCryptoWalletsServers.
  ///
  /// In vi, this message translates to:
  /// **'Danh tính, API, Ví crypto, Máy chủ...'**
  String get vaultIdentitiesAPIsCryptoWalletsServers;

  /// No description provided for @vaultNew.
  ///
  /// In vi, this message translates to:
  /// **'+ Tạo mới'**
  String get vaultNew;

  /// No description provided for @vaultAccountsAndPasswords.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản & mật khẩu'**
  String get vaultAccountsAndPasswords;

  /// No description provided for @vaultCardsAndPayments.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ & thanh toán'**
  String get vaultCardsAndPayments;

  /// No description provided for @vaultAccountsAndBanks.
  ///
  /// In vi, this message translates to:
  /// **'Số tài khoản & ngân hàng'**
  String get vaultAccountsAndBanks;

  /// No description provided for @vaultNotesAndDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú & tài liệu'**
  String get vaultNotesAndDocuments;

  /// No description provided for @vaultPersonalDetails.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin cá nhân'**
  String get vaultPersonalDetails;

  /// No description provided for @vaultWiFiNetworks.
  ///
  /// In vi, this message translates to:
  /// **'Mạng & mật khẩu Wi-Fi'**
  String get vaultWiFiNetworks;

  /// No description provided for @vaultSavedItems.
  ///
  /// In vi, this message translates to:
  /// **'Mục đã lưu'**
  String get vaultSavedItems;

  /// No description provided for @vaultCountSubtitleItems.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục · {subtitle}'**
  String vaultCountSubtitleItems(int count, String subtitle);

  /// No description provided for @vaultUnpin1ItemBeforeAdding.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ ghim 1 mục trước khi thêm mới (tối đa 4)'**
  String get vaultUnpin1ItemBeforeAdding;

  /// No description provided for @vaultChooseUpTo4Items.
  ///
  /// In vi, this message translates to:
  /// **'Chọn tối đa 4 mục hiển thị'**
  String get vaultChooseUpTo4Items;

  /// No description provided for @vaultPinned.
  ///
  /// In vi, this message translates to:
  /// **'Đang ghim'**
  String get vaultPinned;

  /// No description provided for @vaultDragARowToReorder.
  ///
  /// In vi, this message translates to:
  /// **'Kéo một hàng để đổi thứ tự · tự động lưu'**
  String get vaultDragARowToReorder;

  /// No description provided for @vaultPrimary.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ chính'**
  String get vaultPrimary;

  /// No description provided for @vaultTile1.
  ///
  /// In vi, this message translates to:
  /// **'Ô nhỏ 1'**
  String get vaultTile1;

  /// No description provided for @vaultTile2.
  ///
  /// In vi, this message translates to:
  /// **'Ô nhỏ 2'**
  String get vaultTile2;

  /// No description provided for @vaultFullStrip.
  ///
  /// In vi, this message translates to:
  /// **'Dải ngang'**
  String get vaultFullStrip;

  /// No description provided for @vaultCountSlotTagItems.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục · {slotTag}'**
  String vaultCountSlotTagItems(int count, String slotTag);

  /// No description provided for @vaultCategories.
  ///
  /// In vi, this message translates to:
  /// **'Danh mục'**
  String get vaultCategories;

  /// No description provided for @vaultUnpin1ToAdd.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ ghim 1 mục để thêm'**
  String get vaultUnpin1ToAdd;

  /// No description provided for @vaultRecentlyDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Mục đã xóa gần đây'**
  String get vaultRecentlyDeleted;

  /// No description provided for @vaultItemTypesCount.
  ///
  /// In vi, this message translates to:
  /// **'16 loại mục · {count} mục'**
  String vaultItemTypesCount(int count);

  /// No description provided for @vaultPopular.
  ///
  /// In vi, this message translates to:
  /// **'Phổ biến'**
  String get vaultPopular;

  /// No description provided for @vaultFinanceAndMemberships.
  ///
  /// In vi, this message translates to:
  /// **'Tài chính & Thành viên'**
  String get vaultFinanceAndMemberships;

  /// No description provided for @vaultDocumentsAndPersonal.
  ///
  /// In vi, this message translates to:
  /// **'Giấy tờ & Hồ sơ'**
  String get vaultDocumentsAndPersonal;

  /// No description provided for @vaultDeveloperAndNetwork.
  ///
  /// In vi, this message translates to:
  /// **'Kỹ thuật & Mạng'**
  String get vaultDeveloperAndNetwork;

  /// No description provided for @vaultRestoreDeletedItemsWithin30.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục mục đã xóa trong 30 ngày'**
  String get vaultRestoreDeletedItemsWithin30;

  /// No description provided for @vaultCountAll.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả ({count})'**
  String vaultCountAll(int count);

  /// No description provided for @vaultCountLogins.
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập ({count})'**
  String vaultCountLogins(int count);

  /// No description provided for @vaultAPIAndKey.
  ///
  /// In vi, this message translates to:
  /// **'API & Key ({count})'**
  String vaultAPIAndKey(int count);

  /// No description provided for @vaultCountServers.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ ({count})'**
  String vaultCountServers(int count);

  /// No description provided for @vaultEndToEndAES256.
  ///
  /// In vi, this message translates to:
  /// **'Được bảo vệ an toàn'**
  String get vaultEndToEndAES256;

  /// No description provided for @vaultNoMatchingItemsInFolder.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mục nào phù hợp'**
  String get vaultNoMatchingItemsInFolder;

  /// No description provided for @vaultQuickAccess.
  ///
  /// In vi, this message translates to:
  /// **'Truy cập nhanh'**
  String get vaultQuickAccess;

  /// No description provided for @vaultMoreInFolder.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản & Hạ tầng'**
  String get vaultMoreInFolder;

  /// No description provided for @vaultCardNumbersExpiryAndCVV.
  ///
  /// In vi, this message translates to:
  /// **'Số thẻ, hạn dùng & mã CVV'**
  String get vaultCardNumbersExpiryAndCVV;

  /// No description provided for @vaultAccountNumbersSWIFTAndBranch.
  ///
  /// In vi, this message translates to:
  /// **'Số tài khoản, SWIFT & chi nhánh'**
  String get vaultAccountNumbersSWIFTAndBranch;

  /// No description provided for @vaultWalletAddressesAndRecoveryPhrases.
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ ví & cụm từ khôi phục'**
  String get vaultWalletAddressesAndRecoveryPhrases;

  /// No description provided for @vaultMemberIDsAndFastScan.
  ///
  /// In vi, this message translates to:
  /// **'Mã hội viên & mã vạch quét nhanh'**
  String get vaultMemberIDsAndFastScan;

  /// No description provided for @vaultPassportsAndTravelDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Hộ chiếu & thông tin xuất nhập cảnh'**
  String get vaultPassportsAndTravelDocuments;

  /// No description provided for @vaultNationalIDAndIdentityCards.
  ///
  /// In vi, this message translates to:
  /// **'Căn cước công dân & giấy tờ định danh'**
  String get vaultNationalIDAndIdentityCards;

  /// No description provided for @vaultNationalAndInternationalLicenses.
  ///
  /// In vi, this message translates to:
  /// **'Giấy phép lái xe quốc gia & quốc tế'**
  String get vaultNationalAndInternationalLicenses;

  /// No description provided for @vaultHealthInsuranceBloodTypeAnd.
  ///
  /// In vi, this message translates to:
  /// **'Bảo hiểm y tế, nhóm máu & liên hệ khẩn cấp'**
  String get vaultHealthInsuranceBloodTypeAnd;

  /// No description provided for @vaultRecoveryKeysSafeCodesAnd.
  ///
  /// In vi, this message translates to:
  /// **'Mã khôi phục, khóa két & văn bản riêng tư'**
  String get vaultRecoveryKeysSafeCodesAnd;

  /// No description provided for @vaultAddressAndContactAutofillProfiles.
  ///
  /// In vi, this message translates to:
  /// **'Hồ sơ tự động điền địa chỉ & liên hệ'**
  String get vaultAddressAndContactAutofillProfiles;

  /// No description provided for @vaultSoftwareLicenseKeysAndSubscriptions.
  ///
  /// In vi, this message translates to:
  /// **'License key bản quyền & gói đăng ký'**
  String get vaultSoftwareLicenseKeysAndSubscriptions;

  /// No description provided for @vaultPublicKeysPrivateKeysAnd.
  ///
  /// In vi, this message translates to:
  /// **'Khóa công khai, khóa bí mật & fingerprint'**
  String get vaultPublicKeysPrivateKeysAnd;

  /// No description provided for @vaultSecretTokensWebhookSecretsAnd.
  ///
  /// In vi, this message translates to:
  /// **'Secret token, webhook secret & OAuth key'**
  String get vaultSecretTokensWebhookSecretsAnd;

  /// No description provided for @vaultIPsSSHPortsRootCredentials.
  ///
  /// In vi, this message translates to:
  /// **'IP, cổng SSH, tài khoản root & cơ sở dữ liệu'**
  String get vaultIPsSSHPortsRootCredentials;

  /// No description provided for @vaultSSIDsPasswordsAndQRSharing.
  ///
  /// In vi, this message translates to:
  /// **'Tên mạng SSID, mật khẩu & mã QR chia sẻ'**
  String get vaultSSIDsPasswordsAndQRSharing;

  /// No description provided for @vaultSavedPassports.
  ///
  /// In vi, this message translates to:
  /// **'Hồ sơ đang lưu'**
  String get vaultSavedPassports;

  /// No description provided for @vaultIdentityCards.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ định danh'**
  String get vaultIdentityCards;

  /// No description provided for @vaultAvailableLicenses.
  ///
  /// In vi, this message translates to:
  /// **'Giấy phép hiện có'**
  String get vaultAvailableLicenses;

  /// No description provided for @vaultHealthRecords.
  ///
  /// In vi, this message translates to:
  /// **'Hồ sơ sức khỏe'**
  String get vaultHealthRecords;

  /// No description provided for @vaultAllNotes.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả ghi chú'**
  String get vaultAllNotes;

  /// No description provided for @vaultAutofillProfiles.
  ///
  /// In vi, this message translates to:
  /// **'Hồ sơ tự động điền'**
  String get vaultAutofillProfiles;

  /// No description provided for @vaultActiveLicenses.
  ///
  /// In vi, this message translates to:
  /// **'Bản quyền đang dùng'**
  String get vaultActiveLicenses;

  /// No description provided for @vaultAuthenticationKeys.
  ///
  /// In vi, this message translates to:
  /// **'Khóa xác thực'**
  String get vaultAuthenticationKeys;

  /// No description provided for @vaultTokensAndAPIKeys.
  ///
  /// In vi, this message translates to:
  /// **'Token & API Key'**
  String get vaultTokensAndAPIKeys;

  /// No description provided for @vaultServerInfrastructure.
  ///
  /// In vi, this message translates to:
  /// **'Hạ tầng máy chủ'**
  String get vaultServerInfrastructure;

  /// No description provided for @vaultSavedNetworks.
  ///
  /// In vi, this message translates to:
  /// **'Điểm phát đã lưu'**
  String get vaultSavedNetworks;

  /// No description provided for @vaultChecking.
  ///
  /// In vi, this message translates to:
  /// **'Thanh toán'**
  String get vaultChecking;

  /// No description provided for @vaultSavings.
  ///
  /// In vi, this message translates to:
  /// **'Tiết kiệm'**
  String get vaultSavings;

  /// No description provided for @vaultValid.
  ///
  /// In vi, this message translates to:
  /// **'Còn hiệu lực'**
  String get vaultValid;

  /// No description provided for @vaultExpiring.
  ///
  /// In vi, this message translates to:
  /// **'Sắp hết hạn'**
  String get vaultExpiring;

  /// No description provided for @vaultChipID.
  ///
  /// In vi, this message translates to:
  /// **'CCCD gắn chip'**
  String get vaultChipID;

  /// No description provided for @vaultClassB2.
  ///
  /// In vi, this message translates to:
  /// **'Hạng B2'**
  String get vaultClassB2;

  /// No description provided for @vaultInsurance.
  ///
  /// In vi, this message translates to:
  /// **'Bảo hiểm'**
  String get vaultInsurance;

  /// No description provided for @vaultRecovery.
  ///
  /// In vi, this message translates to:
  /// **'Mã khôi phục'**
  String get vaultRecovery;

  /// No description provided for @vaultDeveloper.
  ///
  /// In vi, this message translates to:
  /// **'Lập trình'**
  String get vaultDeveloper;

  /// No description provided for @vaultUtilitiesAndDesign.
  ///
  /// In vi, this message translates to:
  /// **'Tiện ích & Thiết kế'**
  String get vaultUtilitiesAndDesign;

  /// No description provided for @vaultInfraAndGit.
  ///
  /// In vi, this message translates to:
  /// **'Hạ tầng & Git'**
  String get vaultInfraAndGit;

  /// No description provided for @vaultOffice.
  ///
  /// In vi, this message translates to:
  /// **'Văn phòng'**
  String get vaultOffice;

  /// No description provided for @vaultHome.
  ///
  /// In vi, this message translates to:
  /// **'Nhà riêng'**
  String get vaultHome;

  /// No description provided for @vaultNoItemsYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mục {kindLabel}'**
  String vaultNoItemsYet(String kindLabel);

  /// No description provided for @vaultAddItem.
  ///
  /// In vi, this message translates to:
  /// **'Thêm mục mới'**
  String get vaultAddItem;

  /// No description provided for @vaultAutomaticRenewalReminder6Months.
  ///
  /// In vi, this message translates to:
  /// **'Nhắc gia hạn tự động trước 6 tháng khi hộ chiếu sắp hết hiệu lực.'**
  String get vaultAutomaticRenewalReminder6Months;

  /// No description provided for @vaultCountExpiring.
  ///
  /// In vi, this message translates to:
  /// **'Sắp hết hạn ({count})'**
  String vaultCountExpiring(int count);

  /// No description provided for @vaultCountDeveloper.
  ///
  /// In vi, this message translates to:
  /// **'Kỹ thuật ({count})'**
  String vaultCountDeveloper(int count);

  /// No description provided for @vaultCountFinance.
  ///
  /// In vi, this message translates to:
  /// **'Tài chính ({count})'**
  String vaultCountFinance(int count);

  /// No description provided for @vaultTrashRecentlyDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Đã xóa gần đây'**
  String get vaultTrashRecentlyDeleted;

  /// No description provided for @vaultPermanentlyPurgedAfter30Days.
  ///
  /// In vi, this message translates to:
  /// **'Tự động xóa vĩnh viễn sau 30 ngày'**
  String get vaultPermanentlyPurgedAfter30Days;

  /// No description provided for @vaultEmptyTrashTitle.
  ///
  /// In vi, this message translates to:
  /// **'Dọn sạch thùng rác?'**
  String get vaultEmptyTrashTitle;

  /// No description provided for @vaultAllItemsInTrashWill.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả {count} mục trong thùng rác sẽ bị xóa vĩnh viễn và không thể khôi phục.'**
  String vaultAllItemsInTrashWill(int count);

  /// No description provided for @vaultEmptyTrashAction.
  ///
  /// In vi, this message translates to:
  /// **'Xóa tất cả'**
  String get vaultEmptyTrashAction;

  /// No description provided for @vaultTrashEmptied.
  ///
  /// In vi, this message translates to:
  /// **'Đã dọn sạch thùng rác'**
  String get vaultTrashEmptied;

  /// No description provided for @vaultPendingRestore.
  ///
  /// In vi, this message translates to:
  /// **'Chờ khôi phục'**
  String get vaultPendingRestore;

  /// No description provided for @vaultNoDeletedItems.
  ///
  /// In vi, this message translates to:
  /// **'Không có mục nào đã xóa'**
  String get vaultNoDeletedItems;

  /// No description provided for @vaultDeletedItemsRemainSafelyHere.
  ///
  /// In vi, this message translates to:
  /// **'Mọi mục đã xóa sẽ được giữ an toàn tại đây trong 30 ngày trước khi hủy vĩnh viễn.'**
  String get vaultDeletedItemsRemainSafelyHere;

  /// No description provided for @vaultDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Đã xóa'**
  String get vaultDeleted;

  /// No description provided for @vaultDaysDLeft.
  ///
  /// In vi, this message translates to:
  /// **'Còn {days} ngày'**
  String vaultDaysDLeft(int days);

  /// No description provided for @vaultDeleteItemPermanently.
  ///
  /// In vi, this message translates to:
  /// **'Xóa vĩnh viễn mục này?'**
  String get vaultDeleteItemPermanently;

  /// No description provided for @vaultWillBePermanentlyDeletedAnd.
  ///
  /// In vi, this message translates to:
  /// **'Mục \"{name}\" sẽ bị xóa vĩnh viễn và không thể khôi phục.'**
  String vaultWillBePermanentlyDeletedAnd(String name);

  /// No description provided for @vaultDeleteForeverConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Xóa vĩnh viễn'**
  String get vaultDeleteForeverConfirm;

  /// No description provided for @vaultRestoredItemsReturnToTheir.
  ///
  /// In vi, this message translates to:
  /// **'Khi khôi phục, mục sẽ trở lại đúng thư mục ban đầu và đồng bộ ngay trên các thiết bị của bạn.'**
  String get vaultRestoredItemsReturnToTheir;

  /// No description provided for @generator6Digits.
  ///
  /// In vi, this message translates to:
  /// **'6 số'**
  String get generator6Digits;

  /// No description provided for @generatorADVANCEDRULES.
  ///
  /// In vi, this message translates to:
  /// **'QUY TẮC NÂNG CAO'**
  String get generatorADVANCEDRULES;

  /// No description provided for @generatorAvoidAa11InARow.
  ///
  /// In vi, this message translates to:
  /// **'Tránh aa, 11, ## liên tiếp'**
  String get generatorAvoidAa11InARow;

  /// No description provided for @generatorAvoidAmbiguousCharacters.
  ///
  /// In vi, this message translates to:
  /// **'Tránh ký tự dễ nhầm'**
  String get generatorAvoidAmbiguousCharacters;

  /// No description provided for @generatorCHARACTERSETS.
  ///
  /// In vi, this message translates to:
  /// **'THÀNH PHẦN KÝ TỰ'**
  String get generatorCHARACTERSETS;

  /// No description provided for @generatorCapitalizeWords.
  ///
  /// In vi, this message translates to:
  /// **'Viết hoa chữ cái đầu'**
  String get generatorCapitalizeWords;

  /// No description provided for @generatorChars.
  ///
  /// In vi, this message translates to:
  /// **'{outputLength} ký tự'**
  String generatorChars(int outputLength);

  /// No description provided for @generatorCopyUsePassword.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép & Dùng mật khẩu'**
  String get generatorCopyUsePassword;

  /// No description provided for @generatorDigits.
  ///
  /// In vi, this message translates to:
  /// **'{pinLength} số'**
  String generatorDigits(int pinLength);

  /// No description provided for @generatorDigits2.
  ///
  /// In vi, this message translates to:
  /// **'Chữ số'**
  String get generatorDigits2;

  /// No description provided for @generatorEFFPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Cụm từ'**
  String get generatorEFFPassphrase;

  /// No description provided for @generatorExclude0O1LI.
  ///
  /// In vi, this message translates to:
  /// **'Loại bỏ 0, O, 1, l, I'**
  String get generatorExclude0O1LI;

  /// No description provided for @generatorIncludeNumber.
  ///
  /// In vi, this message translates to:
  /// **'Chèn kèm chữ số'**
  String get generatorIncludeNumber;

  /// No description provided for @generatorLENGTH.
  ///
  /// In vi, this message translates to:
  /// **'ĐỘ DÀI'**
  String get generatorLENGTH;

  /// No description provided for @generatorLegacySystemCompatibility.
  ///
  /// In vi, this message translates to:
  /// **'Tương thích hệ thống cũ'**
  String get generatorLegacySystemCompatibility;

  /// No description provided for @generatorLowercase.
  ///
  /// In vi, this message translates to:
  /// **'Chữ thường'**
  String get generatorLowercase;

  /// No description provided for @generatorMax.
  ///
  /// In vi, this message translates to:
  /// **'Tối đa'**
  String get generatorMax;

  /// No description provided for @generatorMemorable.
  ///
  /// In vi, this message translates to:
  /// **'Dễ đọc'**
  String get generatorMemorable;

  /// No description provided for @generatorNoAdjacentDuplicates.
  ///
  /// In vi, this message translates to:
  /// **'Không lặp ký tự liền kề'**
  String get generatorNoAdjacentDuplicates;

  /// No description provided for @generatorPIN.
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN'**
  String get generatorPIN;

  /// No description provided for @generatorPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu'**
  String get generatorPassword;

  /// No description provided for @generatorPasswordGenerator.
  ///
  /// In vi, this message translates to:
  /// **'Tạo Mật Khẩu'**
  String get generatorPasswordGenerator;

  /// No description provided for @generatorQUICKPRESETS.
  ///
  /// In vi, this message translates to:
  /// **'MẪU NHANH'**
  String get generatorQUICKPRESETS;

  /// No description provided for @generatorQuickDashboard.
  ///
  /// In vi, this message translates to:
  /// **'Bảng điều khiển nhanh'**
  String get generatorQuickDashboard;

  /// No description provided for @generatorRandomPassword.
  ///
  /// In vi, this message translates to:
  /// **'Ngẫu nhiên'**
  String get generatorRandomPassword;

  /// No description provided for @generatorSpace.
  ///
  /// In vi, this message translates to:
  /// **'Khoảng trắng'**
  String get generatorSpace;

  /// No description provided for @generatorStandard.
  ///
  /// In vi, this message translates to:
  /// **'Chuẩn'**
  String get generatorStandard;

  /// No description provided for @generatorStartWithLetter.
  ///
  /// In vi, this message translates to:
  /// **'Bắt đầu bằng chữ cái'**
  String get generatorStartWithLetter;

  /// No description provided for @generatorStrong.
  ///
  /// In vi, this message translates to:
  /// **'Tuyệt vời'**
  String get generatorStrong;

  /// No description provided for @generatorSymbolCharacterSet.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm ký tự đặc biệt'**
  String get generatorSymbolCharacterSet;

  /// No description provided for @generatorSymbolPresetBasicLabel.
  ///
  /// In vi, this message translates to:
  /// **'Cơ bản (!@#)'**
  String get generatorSymbolPresetBasicLabel;

  /// No description provided for @generatorSymbolPresetBasicShortLabel.
  ///
  /// In vi, this message translates to:
  /// **'Cơ bản'**
  String get generatorSymbolPresetBasicShortLabel;

  /// No description provided for @generatorSymbolPresetFullLabel.
  ///
  /// In vi, this message translates to:
  /// **'!@#\$%&*?'**
  String get generatorSymbolPresetFullLabel;

  /// No description provided for @generatorSymbolPresetFullShortLabel.
  ///
  /// In vi, this message translates to:
  /// **'Đầy đủ'**
  String get generatorSymbolPresetFullShortLabel;

  /// No description provided for @generatorSymbolPresetUrlSafe.
  ///
  /// In vi, this message translates to:
  /// **'An toàn URL'**
  String get generatorSymbolPresetUrlSafe;

  /// No description provided for @generatorSymbols.
  ///
  /// In vi, this message translates to:
  /// **'Ký tự'**
  String get generatorSymbols;

  /// No description provided for @generatorUppercase.
  ///
  /// In vi, this message translates to:
  /// **'Chữ hoa'**
  String get generatorUppercase;

  /// No description provided for @generatorWORDS.
  ///
  /// In vi, this message translates to:
  /// **'SỐ TỪ'**
  String get generatorWORDS;

  /// No description provided for @generatorWords.
  ///
  /// In vi, this message translates to:
  /// **'{words} từ'**
  String generatorWords(int words);

  /// No description provided for @totp2FAAuthenticator.
  ///
  /// In vi, this message translates to:
  /// **'Mã Xác Thực 2FA'**
  String get totp2FAAuthenticator;

  /// No description provided for @totp2FAQRCodeRecognized.
  ///
  /// In vi, this message translates to:
  /// **'Đã nhận diện mã QR 2FA'**
  String get totp2FAQRCodeRecognized;

  /// No description provided for @totpAlignThe2FAQRCodeInside.
  ///
  /// In vi, this message translates to:
  /// **'Căn chỉnh mã QR 2FA vào trong khung'**
  String get totpAlignThe2FAQRCodeInside;

  /// No description provided for @totpAllAccounts.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả tài khoản'**
  String get totpAllAccounts;

  /// No description provided for @totpAttachThis2FACodeToA.
  ///
  /// In vi, this message translates to:
  /// **'Gắn mã 2FA vào mục đăng nhập đã lưu'**
  String get totpAttachThis2FACodeToA;

  /// No description provided for @totpAttachTo.
  ///
  /// In vi, this message translates to:
  /// **'Gắn vào {name}'**
  String totpAttachTo(String name);

  /// No description provided for @totpAutoMatched.
  ///
  /// In vi, this message translates to:
  /// **'Khớp tự động'**
  String get totpAutoMatched;

  /// No description provided for @totpBase32SecretOrOtpauthURI.
  ///
  /// In vi, this message translates to:
  /// **'Khóa Base32 hoặc otpauth://'**
  String get totpBase32SecretOrOtpauthURI;

  /// No description provided for @totpCameraPermissionIsOffEnableIt.
  ///
  /// In vi, this message translates to:
  /// **'OpenVault chưa được cấp quyền camera. Vào Cài đặt hệ thống > Ứng dụng > OpenVault > Quyền > Camera để bật, hoặc nhập khóa thủ công bên dưới.'**
  String get totpCameraPermissionIsOffEnableIt;

  /// No description provided for @totpCameraUnavailableOnThisDeviceEnter.
  ///
  /// In vi, this message translates to:
  /// **'Không mở được camera trên thiết bị này. Anh nhập khóa thủ công bên dưới nhé.'**
  String get totpCameraUnavailableOnThisDeviceEnter;

  /// No description provided for @totpChange.
  ///
  /// In vi, this message translates to:
  /// **'Đổi'**
  String get totpChange;

  /// No description provided for @totpChooseAnAccountToSaveThe.
  ///
  /// In vi, this message translates to:
  /// **'Chọn tài khoản để lưu khóa xác thực vừa quét'**
  String get totpChooseAnAccountToSaveThe;

  /// No description provided for @totpChooseAnotherLoginAccount.
  ///
  /// In vi, this message translates to:
  /// **'Chọn tài khoản đăng nhập khác'**
  String get totpChooseAnotherLoginAccount;

  /// No description provided for @totpClipboardIsEmptyEnterKeyManually.
  ///
  /// In vi, this message translates to:
  /// **'Clipboard đang trống — hãy chọn Nhập thủ công'**
  String get totpClipboardIsEmptyEnterKeyManually;

  /// No description provided for @totpCodes.
  ///
  /// In vi, this message translates to:
  /// **'{listItemsLength} mã'**
  String totpCodes(int listItemsLength);

  /// No description provided for @totpContinueToLink.
  ///
  /// In vi, this message translates to:
  /// **'Tiếp tục liên kết'**
  String get totpContinueToLink;

  /// No description provided for @totpCopied2FAAutoClearsIn20s.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép mã 2FA {name} · tự xóa sau 20s'**
  String totpCopied2FAAutoClearsIn20s(String name);

  /// No description provided for @totpCopy.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép'**
  String get totpCopy;

  /// No description provided for @totpCreateANewItemWithThis.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mới mục {issuerName} và lưu sẵn khóa 2FA này'**
  String totpCreateANewItemWithThis(String issuerName);

  /// No description provided for @totpCreateNewItem.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mục mới'**
  String get totpCreateNewItem;

  /// No description provided for @totpCreateNewLoginItem.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mục đăng nhập mới'**
  String get totpCreateNewLoginItem;

  /// No description provided for @totpEnterSecretKeyManually.
  ///
  /// In vi, this message translates to:
  /// **'Nhập khóa bí mật thủ công'**
  String get totpEnterSecretKeyManually;

  /// No description provided for @totpExpiresIn.
  ///
  /// In vi, this message translates to:
  /// **'Còn'**
  String get totpExpiresIn;

  /// No description provided for @totpHas2FAOverwrite.
  ///
  /// In vi, this message translates to:
  /// **'Đã có 2FA (ghi đè)'**
  String get totpHas2FAOverwrite;

  /// No description provided for @totpInvalid2FASecretOrOtpauthURI.
  ///
  /// In vi, this message translates to:
  /// **'Khóa 2FA hoặc URI không hợp lệ'**
  String get totpInvalid2FASecretOrOtpauthURI;

  /// No description provided for @totpLink2FACode.
  ///
  /// In vi, this message translates to:
  /// **'Liên kết mã 2FA'**
  String get totpLink2FACode;

  /// No description provided for @totpLinkingOption.
  ///
  /// In vi, this message translates to:
  /// **'Phương án liên kết'**
  String get totpLinkingOption;

  /// No description provided for @totpNo2FACodesYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có mã xác thực 2FA'**
  String get totpNo2FACodesYet;

  /// No description provided for @totpNo2FAYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có 2FA'**
  String get totpNo2FAYet;

  /// No description provided for @totpPasteURIKeyFromClipboard.
  ///
  /// In vi, this message translates to:
  /// **'Dán URI / Khóa từ Clipboard'**
  String get totpPasteURIKeyFromClipboard;

  /// No description provided for @totpScan2FAQRCode.
  ///
  /// In vi, this message translates to:
  /// **'Quét mã QR 2FA'**
  String get totpScan2FAQRCode;

  /// No description provided for @totpSearchServiceOrEmail.
  ///
  /// In vi, this message translates to:
  /// **'Tìm dịch vụ hoặc email...'**
  String get totpSearchServiceOrEmail;

  /// No description provided for @totpTapAnyRowToCopyIts.
  ///
  /// In vi, this message translates to:
  /// **'Chạm vào bất kỳ dòng nào để sao chép mã 2FA'**
  String get totpTapAnyRowToCopyIts;

  /// No description provided for @totpTryAnotherKeyword.
  ///
  /// In vi, this message translates to:
  /// **'Thử từ khóa khác.'**
  String get totpTryAnotherKeyword;

  /// No description provided for @totpUpdateExistingAccount.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật tài khoản có sẵn'**
  String get totpUpdateExistingAccount;

  /// No description provided for @vaultPlus12CharsRecommended.
  ///
  /// In vi, this message translates to:
  /// **'Khuyến nghị 12+ ký tự'**
  String get vaultPlus12CharsRecommended;

  /// No description provided for @vaultPlus15MinuteCooldown.
  ///
  /// In vi, this message translates to:
  /// **'Tạm khóa 15 phút'**
  String get vaultPlus15MinuteCooldown;

  /// No description provided for @vaultPlus15MinuteCooldownAfter5Wrong.
  ///
  /// In vi, this message translates to:
  /// **'Khóa 15 phút sau 5 lần thử sai liên tiếp'**
  String get vaultPlus15MinuteCooldownAfter5Wrong;

  /// No description provided for @vaultPlus32CharacterRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Mã khôi phục 32 ký tự'**
  String get vaultPlus32CharacterRecoveryKey;

  /// No description provided for @vaultPlusAES256GCMLocked.
  ///
  /// In vi, this message translates to:
  /// **'Đang khóa'**
  String get vaultPlusAES256GCMLocked;

  /// No description provided for @vaultPlusAES256Offline.
  ///
  /// In vi, this message translates to:
  /// **'Ngoại tuyến'**
  String get vaultPlusAES256Offline;

  /// No description provided for @vaultPlusAdd.
  ///
  /// In vi, this message translates to:
  /// **'Thêm'**
  String get vaultPlusAdd;

  /// No description provided for @vaultPlusAddDocument.
  ///
  /// In vi, this message translates to:
  /// **'Thêm tài liệu'**
  String get vaultPlusAddDocument;

  /// No description provided for @vaultPlusAddChooseContent.
  ///
  /// In vi, this message translates to:
  /// **'Chọn nội dung muốn thêm'**
  String get vaultPlusAddChooseContent;

  /// No description provided for @vaultPlusCaptureDocument.
  ///
  /// In vi, this message translates to:
  /// **'Chụp tài liệu'**
  String get vaultPlusCaptureDocument;

  /// No description provided for @vaultPlusAddPDFsGalleryPhotosRAMCamera.
  ///
  /// In vi, this message translates to:
  /// **'Thêm PDF, ảnh, chụp tài liệu hoặc ghi chú.'**
  String get vaultPlusAddPDFsGalleryPhotosRAMCamera;

  /// No description provided for @vaultPlusAddToVault.
  ///
  /// In vi, this message translates to:
  /// **'Thêm vào Vault+'**
  String get vaultPlusAddToVault;

  /// No description provided for @vaultPlusAlignDocumentInsideFrameNeverSaved.
  ///
  /// In vi, this message translates to:
  /// **'Căn chỉnh tài liệu vào khung — không bao giờ lưu vào Thư viện ảnh'**
  String get vaultPlusAlignDocumentInsideFrameNeverSaved;

  /// No description provided for @vaultPlusAllFolders.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả thư mục'**
  String get vaultPlusAllFolders;

  /// No description provided for @vaultPlusAtLeast12Characters.
  ///
  /// In vi, this message translates to:
  /// **'Tối thiểu 12 ký tự'**
  String get vaultPlusAtLeast12Characters;

  /// No description provided for @vaultPlusAuthenticationPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Xác thực & Mật khẩu'**
  String get vaultPlusAuthenticationPassphrase;

  /// No description provided for @vaultPlusAutoLockAfter.
  ///
  /// In vi, this message translates to:
  /// **'Tự động khóa sau'**
  String get vaultPlusAutoLockAfter;

  /// No description provided for @vaultPlusAvailableOffline.
  ///
  /// In vi, this message translates to:
  /// **'Đã lưu xem ngoại tuyến'**
  String get vaultPlusAvailableOffline;

  /// No description provided for @vaultPlusAvailableOffline2.
  ///
  /// In vi, this message translates to:
  /// **'Sẵn sàng ngoại tuyến'**
  String get vaultPlusAvailableOffline2;

  /// No description provided for @vaultPlusBiometricAuthenticationFailedOrUnavailable.
  ///
  /// In vi, this message translates to:
  /// **'Xác thực sinh trắc học thất bại hoặc chưa khả dụng'**
  String get vaultPlusBiometricAuthenticationFailedOrUnavailable;

  /// No description provided for @vaultPlusBiometricUnlock.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa bằng vân tay'**
  String get vaultPlusBiometricUnlock;

  /// No description provided for @vaultPlusBlockScreenshotsRecordingInVault.
  ///
  /// In vi, this message translates to:
  /// **'Chặn chụp & quay màn hình trong Vault+'**
  String get vaultPlusBlockScreenshotsRecordingInVault;

  /// No description provided for @vaultPlusBrowseSystemFilesSAF.
  ///
  /// In vi, this message translates to:
  /// **'Duyệt tệp hệ thống (SAF)'**
  String get vaultPlusBrowseSystemFilesSAF;

  /// No description provided for @vaultPlusCannotBeUndone.
  ///
  /// In vi, this message translates to:
  /// **'Không thể hoàn tác'**
  String get vaultPlusCannotBeUndone;

  /// No description provided for @vaultPlusCaptureDirectlyIntoRAMNeverSaved.
  ///
  /// In vi, this message translates to:
  /// **'Chụp và lưu vào Vault+'**
  String get vaultPlusCaptureDirectlyIntoRAMNeverSaved;

  /// No description provided for @vaultPlusCaptureToRAM.
  ///
  /// In vi, this message translates to:
  /// **'Chụp tài liệu'**
  String get vaultPlusCaptureToRAM;

  /// No description provided for @vaultPlusChangeMasterPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Đổi mật khẩu chính'**
  String get vaultPlusChangeMasterPassphrase;

  /// No description provided for @vaultPlusChangeVaultPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Đổi mật khẩu Vault+'**
  String get vaultPlusChangeVaultPassphrase;

  /// No description provided for @vaultPlusChooseDestinationFolder.
  ///
  /// In vi, this message translates to:
  /// **'Chọn thư mục đích'**
  String get vaultPlusChooseDestinationFolder;

  /// No description provided for @vaultPlusChoosePDFDocumentsOrRecords.
  ///
  /// In vi, this message translates to:
  /// **'Thêm tệp PDF từ thiết bị'**
  String get vaultPlusChoosePDFDocumentsOrRecords;

  /// No description provided for @vaultPlusChoosePhotos.
  ///
  /// In vi, this message translates to:
  /// **'Chọn ảnh'**
  String get vaultPlusChoosePhotos;

  /// No description provided for @vaultPlusClose.
  ///
  /// In vi, this message translates to:
  /// **'Đóng'**
  String get vaultPlusClose;

  /// No description provided for @vaultPlusCloudOnly.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ đám mây'**
  String get vaultPlusCloudOnly;

  /// No description provided for @vaultPlusConfirmNewPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận mật khẩu mới'**
  String get vaultPlusConfirmNewPassphrase;

  /// No description provided for @vaultPlusConfirmPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận mật khẩu'**
  String get vaultPlusConfirmPassphrase;

  /// No description provided for @vaultPlusContainedFilesRemainSafeInRoot.
  ///
  /// In vi, this message translates to:
  /// **'Tệp bên trong vẫn được giữ an toàn ở Thư mục gốc'**
  String get vaultPlusContainedFilesRemainSafeInRoot;

  /// No description provided for @vaultPlusContinue.
  ///
  /// In vi, this message translates to:
  /// **'Tiếp tục'**
  String get vaultPlusContinue;

  /// No description provided for @vaultPlusContinueToVault.
  ///
  /// In vi, this message translates to:
  /// **'Tiếp tục vào Vault+'**
  String get vaultPlusContinueToVault;

  /// No description provided for @vaultPlusCooldownActive15MinLockAfter.
  ///
  /// In vi, this message translates to:
  /// **'Đang tạm khóa 15 phút sau nhiều lần nhập sai'**
  String get vaultPlusCooldownActive15MinLockAfter;

  /// No description provided for @vaultPlusCopiedRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Đã sao chép Khóa Khôi Phục'**
  String get vaultPlusCopiedRecoveryKey;

  /// No description provided for @vaultPlusCopyKey.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép khóa'**
  String get vaultPlusCopyKey;

  /// No description provided for @vaultPlusCreateAnIndependentPassphraseForYour.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mật khẩu riêng cho Vault+. Mật khẩu này tách biệt với kho chính.'**
  String get vaultPlusCreateAnIndependentPassphraseForYour;

  /// No description provided for @vaultPlusCreateFolder.
  ///
  /// In vi, this message translates to:
  /// **'Tạo thư mục'**
  String get vaultPlusCreateFolder;

  /// No description provided for @vaultPlusCreateNewFolder.
  ///
  /// In vi, this message translates to:
  /// **'Tạo thư mục mới'**
  String get vaultPlusCreateNewFolder;

  /// No description provided for @vaultPlusCreateNewFolderMove.
  ///
  /// In vi, this message translates to:
  /// **'Tạo thư mục mới & Di chuyển'**
  String get vaultPlusCreateNewFolderMove;

  /// No description provided for @vaultPlusCreateVaultGetRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Tạo Vault+ & Lấy Khóa Khôi Phục'**
  String get vaultPlusCreateVaultGetRecoveryKey;

  /// No description provided for @vaultPlusCreated.
  ///
  /// In vi, this message translates to:
  /// **'Ngày tạo'**
  String get vaultPlusCreated;

  /// No description provided for @vaultPlusCurrentPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu hiện tại'**
  String get vaultPlusCurrentPassphrase;

  /// No description provided for @vaultPlusCurrentPassphraseDoesNotMatch.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu hiện tại không đúng'**
  String get vaultPlusCurrentPassphraseDoesNotMatch;

  /// No description provided for @vaultPlusDangerZone.
  ///
  /// In vi, this message translates to:
  /// **'Vùng nguy hiểm'**
  String get vaultPlusDangerZone;

  /// No description provided for @vaultPlusDecryptedBytesInRAM.
  ///
  /// In vi, this message translates to:
  /// **'Đã mở tài liệu ({bytesLength} byte).'**
  String vaultPlusDecryptedBytesInRAM(int bytesLength);

  /// No description provided for @vaultPlusDeleteFile.
  ///
  /// In vi, this message translates to:
  /// **'Xóa tệp'**
  String get vaultPlusDeleteFile;

  /// No description provided for @vaultPlusDeleteFolder.
  ///
  /// In vi, this message translates to:
  /// **'Xóa thư mục'**
  String get vaultPlusDeleteFolder;

  /// No description provided for @vaultPlusDeleteForever.
  ///
  /// In vi, this message translates to:
  /// **'Xóa vĩnh viễn'**
  String get vaultPlusDeleteForever;

  /// No description provided for @vaultPlusDocumentDetails.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiết tài liệu'**
  String get vaultPlusDocumentDetails;

  /// No description provided for @vaultPlusDocumentTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tên tài liệu'**
  String get vaultPlusDocumentTitle;

  /// No description provided for @vaultPlusDocuments.
  ///
  /// In vi, this message translates to:
  /// **'tài liệu'**
  String get vaultPlusDocuments;

  /// No description provided for @vaultPlusDocumentsFolders.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu & Thư mục'**
  String get vaultPlusDocumentsFolders;

  /// No description provided for @vaultPlusDownload.
  ///
  /// In vi, this message translates to:
  /// **'Tải xuống'**
  String get vaultPlusDownload;

  /// No description provided for @vaultPlusDownloadDecryptInRAMNoPlaintext.
  ///
  /// In vi, this message translates to:
  /// **'Mở tài liệu để xem'**
  String get vaultPlusDownloadDecryptInRAMNoPlaintext;

  /// No description provided for @vaultPlusDownloadDecryptRAM.
  ///
  /// In vi, this message translates to:
  /// **'Mở tài liệu'**
  String get vaultPlusDownloadDecryptRAM;

  /// No description provided for @vaultPlusEditingADocumentNoteDoesNot.
  ///
  /// In vi, this message translates to:
  /// **'Sửa ghi chú của tài liệu hiện chưa đồng bộ lên máy chủ trong bản này.'**
  String get vaultPlusEditingADocumentNoteDoesNot;

  /// No description provided for @vaultPlusEmergencyRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Khóa Khôi Phục Khẩn Cấp'**
  String get vaultPlusEmergencyRecoveryKey;

  /// No description provided for @vaultPlusEncryptedContainerMetadata.
  ///
  /// In vi, this message translates to:
  /// **'Siêu dữ liệu vùng chứa mã hóa'**
  String get vaultPlusEncryptedContainerMetadata;

  /// No description provided for @vaultPlusEncryptedLocallyWithAES256GCM.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu được bảo vệ trong Vault+'**
  String get vaultPlusEncryptedLocallyWithAES256GCM;

  /// No description provided for @vaultPlusEncryptedLocallyWithAES256GCM2.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu được bảo vệ trong Vault+'**
  String get vaultPlusEncryptedLocallyWithAES256GCM2;

  /// No description provided for @vaultPlusEncryptedQuickNote.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú'**
  String get vaultPlusEncryptedQuickNote;

  /// No description provided for @vaultPlusEncryptedQuickNote2.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú mới'**
  String get vaultPlusEncryptedQuickNote2;

  /// No description provided for @vaultPlusEnterRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Nhập khóa khôi phục'**
  String get vaultPlusEnterRecoveryKey;

  /// No description provided for @vaultPlusEnterVaultMasterPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mật khẩu chính Vault+'**
  String get vaultPlusEnterVaultMasterPassphrase;

  /// No description provided for @vaultPlusEnterYour32CharRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Nhập Khóa Khôi Phục 32 ký tự để mở khóa và thiết lập mật khẩu chính mới cho Vault+.'**
  String get vaultPlusEnterYour32CharRecoveryKey;

  /// No description provided for @vaultPlusEraseAllFilesFoldersKeys.
  ///
  /// In vi, this message translates to:
  /// **'Xóa toàn bộ tệp, thư mục & khóa'**
  String get vaultPlusEraseAllFilesFoldersKeys;

  /// No description provided for @vaultPlusFailed.
  ///
  /// In vi, this message translates to:
  /// **'Sai'**
  String get vaultPlusFailed;

  /// No description provided for @vaultPlusFair.
  ///
  /// In vi, this message translates to:
  /// **'Trung bình'**
  String get vaultPlusFair;

  /// No description provided for @vaultPlusFavorite.
  ///
  /// In vi, this message translates to:
  /// **'Yêu thích'**
  String get vaultPlusFavorite;

  /// No description provided for @vaultPlusFavorites.
  ///
  /// In vi, this message translates to:
  /// **'Yêu thích'**
  String get vaultPlusFavorites;

  /// No description provided for @vaultPlusFilesAreEncryptedLocallyOnDevice.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu được bảo vệ trong Vault+'**
  String get vaultPlusFilesAreEncryptedLocallyOnDevice;

  /// No description provided for @vaultPlusFilesFolders.
  ///
  /// In vi, this message translates to:
  /// **'{documentsLength} tệp | {foldersLength} Thư mục'**
  String vaultPlusFilesFolders(int documentsLength, int foldersLength);

  /// No description provided for @vaultPlusFilesFolders2.
  ///
  /// In vi, this message translates to:
  /// **'Tệp & Thư mục'**
  String get vaultPlusFilesFolders2;

  /// No description provided for @vaultPlusFolderName.
  ///
  /// In vi, this message translates to:
  /// **'Tên thư mục'**
  String get vaultPlusFolderName;

  /// No description provided for @vaultPlusFolders.
  ///
  /// In vi, this message translates to:
  /// **'{foldersLength} thư mục'**
  String vaultPlusFolders(int foldersLength);

  /// No description provided for @vaultPlusFoldersSyncEncryptedAcrossYourSigned.
  ///
  /// In vi, this message translates to:
  /// **'Thư mục có trên các thiết bị đã đăng nhập.'**
  String get vaultPlusFoldersSyncEncryptedAcrossYourSigned;

  /// No description provided for @vaultPlusForgotPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Quên mật khẩu?'**
  String get vaultPlusForgotPassphrase;

  /// No description provided for @vaultPlusGenerateNewRecoveryKeyAfterRecovery.
  ///
  /// In vi, this message translates to:
  /// **'Tạo Khóa Khôi Phục mới sau khi khôi phục'**
  String get vaultPlusGenerateNewRecoveryKeyAfterRecovery;

  /// No description provided for @vaultPlusGood.
  ///
  /// In vi, this message translates to:
  /// **'Khá'**
  String get vaultPlusGood;

  /// No description provided for @vaultPlusGroupDocumentsIntoAnEncryptedFolder.
  ///
  /// In vi, this message translates to:
  /// **'Tạo thư mục để sắp xếp'**
  String get vaultPlusGroupDocumentsIntoAnEncryptedFolder;

  /// No description provided for @vaultPlusGroupRelatedVaultDocumentsTogether.
  ///
  /// In vi, this message translates to:
  /// **'Nhóm các tài liệu Vault+ liên quan lại với nhau'**
  String get vaultPlusGroupRelatedVaultDocumentsTogether;

  /// No description provided for @vaultPlusISavedMyRecoveryKeyIn.
  ///
  /// In vi, this message translates to:
  /// **'Tôi đã sao lưu Khóa Khôi Phục ở nơi an toàn'**
  String get vaultPlusISavedMyRecoveryKeyIn;

  /// No description provided for @vaultPlusIncorrectVaultPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu Vault+ không đúng'**
  String get vaultPlusIncorrectVaultPassphrase;

  /// No description provided for @vaultPlusInitializeSafeKey.
  ///
  /// In vi, this message translates to:
  /// **'Khởi tạo SafeKey'**
  String get vaultPlusInitializeSafeKey;

  /// No description provided for @vaultPlusCheckingSafeTitle.
  ///
  /// In vi, this message translates to:
  /// **'Đang kiểm tra két Vault+'**
  String get vaultPlusCheckingSafeTitle;

  /// No description provided for @vaultPlusCheckingSafeBody.
  ///
  /// In vi, this message translates to:
  /// **'Đang xác nhận với máy chủ xem két của anh đã tồn tại chưa. Két và tài liệu hiện có không bị thay đổi.'**
  String get vaultPlusCheckingSafeBody;

  /// No description provided for @vaultPlusCheckingSafeFailed.
  ///
  /// In vi, this message translates to:
  /// **'Chưa kiểm tra được két trên máy chủ. Kiểm tra kết nối rồi thử lại — đừng khởi tạo két mới, két hiện có vẫn an toàn.'**
  String get vaultPlusCheckingSafeFailed;

  /// No description provided for @vaultPlusInvalidRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Khóa khôi phục không hợp lệ'**
  String get vaultPlusInvalidRecoveryKey;

  /// No description provided for @vaultPlusIsolatedDocumentSpace.
  ///
  /// In vi, this message translates to:
  /// **'Không gian tài liệu bảo mật'**
  String get vaultPlusIsolatedDocumentSpace;

  /// No description provided for @vaultPlusItems.
  ///
  /// In vi, this message translates to:
  /// **'tài liệu'**
  String get vaultPlusItems;

  /// No description provided for @vaultPlusLocalAES256.
  ///
  /// In vi, this message translates to:
  /// **'Vault+'**
  String get vaultPlusLocalAES256;

  /// No description provided for @vaultPlusLocalAES256GCM.
  ///
  /// In vi, this message translates to:
  /// **'Vault+'**
  String get vaultPlusLocalAES256GCM;

  /// No description provided for @vaultPlusLocallyEncryptedPrivateNote.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú cục bộ được mã hóa'**
  String get vaultPlusLocallyEncryptedPrivateNote;

  /// No description provided for @vaultPlusLock.
  ///
  /// In vi, this message translates to:
  /// **'Khóa'**
  String get vaultPlusLock;

  /// No description provided for @vaultPlusLockImmediatelyWhenLeavingVault.
  ///
  /// In vi, this message translates to:
  /// **'Tự khóa ngay khi rời khỏi Vault+'**
  String get vaultPlusLockImmediatelyWhenLeavingVault;

  /// No description provided for @vaultPlusLockOnExit.
  ///
  /// In vi, this message translates to:
  /// **'Khóa khi thoát'**
  String get vaultPlusLockOnExit;

  /// No description provided for @vaultPlusLockoutOnFailedAttempts.
  ///
  /// In vi, this message translates to:
  /// **'Tạm khóa khi nhập sai'**
  String get vaultPlusLockoutOnFailedAttempts;

  /// No description provided for @vaultPlusMIMEType.
  ///
  /// In vi, this message translates to:
  /// **'Định dạng MIME'**
  String get vaultPlusMIMEType;

  /// No description provided for @vaultPlusMasterPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính (Master Password)'**
  String get vaultPlusMasterPassword;

  /// No description provided for @vaultPlusMin.
  ///
  /// In vi, this message translates to:
  /// **'{mins} phút'**
  String vaultPlusMin(int mins);

  /// No description provided for @vaultPlusMove.
  ///
  /// In vi, this message translates to:
  /// **'Di chuyển \"{title}\"'**
  String vaultPlusMove(String title);

  /// No description provided for @vaultPlusMoveToFolder.
  ///
  /// In vi, this message translates to:
  /// **'Di chuyển vào thư mục'**
  String get vaultPlusMoveToFolder;

  /// No description provided for @vaultPlusMultipleIncorrectPassphrasesDetectedWaitFor.
  ///
  /// In vi, this message translates to:
  /// **'Phát hiện nhiều lần nhập sai mật khẩu liên tiếp. Vui lòng chờ hết thời gian hoặc khôi phục ngay.'**
  String get vaultPlusMultipleIncorrectPassphrasesDetectedWaitFor;

  /// No description provided for @vaultPlusNeverShareThisKeyOpenVaultCannot.
  ///
  /// In vi, this message translates to:
  /// **'Không chia sẻ khóa này với bất kỳ ai. OpenVault không thể đặt lại khóa giúp bạn.'**
  String get vaultPlusNeverShareThisKeyOpenVaultCannot;

  /// No description provided for @vaultPlusNewFolder.
  ///
  /// In vi, this message translates to:
  /// **'Thư mục mới'**
  String get vaultPlusNewFolder;

  /// No description provided for @vaultPlusNewMasterPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính mới'**
  String get vaultPlusNewMasterPassphrase;

  /// No description provided for @vaultPlusNewPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mới'**
  String get vaultPlusNewPassphrase;

  /// No description provided for @vaultPlusNoDiskWriteRAMOnly.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu tạm'**
  String get vaultPlusNoDiskWriteRAMOnly;

  /// No description provided for @vaultPlusNoDocumentsInVaultYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có tài liệu trong Vault+'**
  String get vaultPlusNoDocumentsInVaultYet;

  /// No description provided for @vaultPlusNoMatchingDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy tài liệu phù hợp'**
  String get vaultPlusNoMatchingDocuments;

  /// No description provided for @vaultPlusNote.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú · {title}'**
  String vaultPlusNote(String title);

  /// No description provided for @vaultPlusNoteTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tiêu đề ghi chú'**
  String get vaultPlusNoteTitle;

  /// No description provided for @vaultPlusOfflineStorage.
  ///
  /// In vi, this message translates to:
  /// **'Bộ nhớ ngoại tuyến'**
  String get vaultPlusOfflineStorage;

  /// No description provided for @vaultPlusOnboardingSlide1Body.
  ///
  /// In vi, this message translates to:
  /// **'Lưu trữ những tài liệu nhạy cảm nhất — CCCD, hộ chiếu, bằng lái xe, hồ sơ y tế PDF và ảnh riêng tư (tối đa 5 MB mỗi tệp).'**
  String get vaultPlusOnboardingSlide1Body;

  /// No description provided for @vaultPlusOnboardingSlide1Title.
  ///
  /// In vi, this message translates to:
  /// **'Két Cá Nhân Tách Biệt'**
  String get vaultPlusOnboardingSlide1Title;

  /// No description provided for @vaultPlusOnboardingSlide2Body.
  ///
  /// In vi, this message translates to:
  /// **'Vault+ có mật khẩu riêng, tách biệt với kho chính. Tài liệu được bảo vệ trước khi tải lên.'**
  String get vaultPlusOnboardingSlide2Body;

  /// No description provided for @vaultPlusOnboardingSlide2Title.
  ///
  /// In vi, this message translates to:
  /// **'Kiến Trúc SafeKey Độc Lập'**
  String get vaultPlusOnboardingSlide2Title;

  /// No description provided for @vaultPlusOnboardingSlide3Body.
  ///
  /// In vi, this message translates to:
  /// **'Chống chụp màn hình, tự động khóa thông minh, khóa chờ 15 phút khi nhập sai mật khẩu 5 lần và khôi phục ngoại tuyến qua Khóa Khôi Phục.'**
  String get vaultPlusOnboardingSlide3Body;

  /// No description provided for @vaultPlusOnboardingSlide3Title.
  ///
  /// In vi, this message translates to:
  /// **'Bảo Vệ Chủ Động Đa Lớp'**
  String get vaultPlusOnboardingSlide3Title;

  /// No description provided for @vaultPlusOnboardingSlide4Body.
  ///
  /// In vi, this message translates to:
  /// **'Thiết lập Mật Khẩu Chính riêng ngay bây giờ. Bạn có thể bật Mở khóa bằng Vân tay trong phần Cài đặt Vault+ ngay sau đó.'**
  String get vaultPlusOnboardingSlide4Body;

  /// No description provided for @vaultPlusOnboardingSlide4Title.
  ///
  /// In vi, this message translates to:
  /// **'Sẵn Sàng Tạo Vault+'**
  String get vaultPlusOnboardingSlide4Title;

  /// No description provided for @vaultPlusOpenFolder.
  ///
  /// In vi, this message translates to:
  /// **'Mở thư mục'**
  String get vaultPlusOpenFolder;

  /// No description provided for @vaultPlusOriginalSize.
  ///
  /// In vi, this message translates to:
  /// **'Kích thước gốc'**
  String get vaultPlusOriginalSize;

  /// No description provided for @vaultPlusPDFDocument.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu PDF'**
  String get vaultPlusPDFDocument;

  /// No description provided for @vaultPlusPassphraseMustBeAtLeast8.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu phải có ít nhất 8 ký tự'**
  String get vaultPlusPassphraseMustBeAtLeast8;

  /// No description provided for @vaultPlusPassphraseStandard.
  ///
  /// In vi, this message translates to:
  /// **'Tiêu chuẩn mật khẩu'**
  String get vaultPlusPassphraseStandard;

  /// No description provided for @vaultPlusPassphrasesDoNotMatch.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu xác nhận không khớp'**
  String get vaultPlusPassphrasesDoNotMatch;

  /// No description provided for @vaultPlusPermanentlyDeleteVault.
  ///
  /// In vi, this message translates to:
  /// **'Xóa vĩnh viễn Vault+'**
  String get vaultPlusPermanentlyDeleteVault;

  /// No description provided for @vaultPlusPhotoFromLibrary.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh từ thư viện'**
  String get vaultPlusPhotoFromLibrary;

  /// No description provided for @vaultPlusPickPhotosFromBuiltInSecure.
  ///
  /// In vi, this message translates to:
  /// **'Chọn ảnh từ thiết bị'**
  String get vaultPlusPickPhotosFromBuiltInSecure;

  /// No description provided for @vaultPlusQuickUnlockAfterSetup.
  ///
  /// In vi, this message translates to:
  /// **'Mở nhanh két sau khi khởi tạo'**
  String get vaultPlusQuickUnlockAfterSetup;

  /// No description provided for @vaultPlusR2D1Data.
  ///
  /// In vi, this message translates to:
  /// **'Dữ liệu R2 & D1'**
  String get vaultPlusR2D1Data;

  /// No description provided for @vaultPlusRAMOnly.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu tạm'**
  String get vaultPlusRAMOnly;

  /// No description provided for @vaultPlusRAMPrivateCamera.
  ///
  /// In vi, this message translates to:
  /// **'Chụp tài liệu'**
  String get vaultPlusRAMPrivateCamera;

  /// No description provided for @vaultPlusReEnterMasterPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Nhập lại mật khẩu chính'**
  String get vaultPlusReEnterMasterPassphrase;

  /// No description provided for @vaultPlusReWrapSafeKeyWithANew.
  ///
  /// In vi, this message translates to:
  /// **'Bọc lại SafeKey bằng mật khẩu mới'**
  String get vaultPlusReWrapSafeKeyWithANew;

  /// No description provided for @vaultPlusRecentPDFs.
  ///
  /// In vi, this message translates to:
  /// **'Tệp PDF gần đây'**
  String get vaultPlusRecentPDFs;

  /// No description provided for @vaultPlusOfflineRecovery.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục ngoại tuyến'**
  String get vaultPlusOfflineRecovery;

  /// No description provided for @vaultPlusRecoverVault.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục Vault+'**
  String get vaultPlusRecoverVault;

  /// No description provided for @vaultPlusRecoverWithKey.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục bằng Khóa'**
  String get vaultPlusRecoverWithKey;

  /// No description provided for @vaultPlusRecoverWithRecoveryKey.
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục bằng Khóa Khôi Phục'**
  String get vaultPlusRecoverWithRecoveryKey;

  /// No description provided for @vaultPlusRecoveryKeyIsNotAvailableIn.
  ///
  /// In vi, this message translates to:
  /// **'Khóa khôi phục chưa sẵn sàng trên phiên này. Không thể tiếp tục cho tới khi khóa thật được tạo.'**
  String get vaultPlusRecoveryKeyIsNotAvailableIn;

  /// No description provided for @vaultPlusRegenerateKey.
  ///
  /// In vi, this message translates to:
  /// **'Tạo lại khóa'**
  String get vaultPlusRegenerateKey;

  /// No description provided for @vaultPlusRecoveryKeyAlreadyExists.
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản đã có Khóa Khôi Phục'**
  String get vaultPlusRecoveryKeyAlreadyExists;

  /// No description provided for @vaultPlusRecoveryKeyAlreadyExistsBody.
  ///
  /// In vi, this message translates to:
  /// **'Vì bảo mật, app không lưu nguyên văn khóa nên không hiển thị lại được. Hãy dùng bản bạn đã sao lưu.'**
  String get vaultPlusRecoveryKeyAlreadyExistsBody;

  /// No description provided for @vaultPlusRegenerateKeyConfirmTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tạo lại Khóa Khôi Phục?'**
  String get vaultPlusRegenerateKeyConfirmTitle;

  /// No description provided for @vaultPlusRegenerateKeyConfirmBody.
  ///
  /// In vi, this message translates to:
  /// **'Khóa cũ sẽ không còn dùng được. Chỉ tạo lại khi bạn đã mất khóa cũ và sẵn sàng sao lưu khóa mới.'**
  String get vaultPlusRegenerateKeyConfirmBody;

  /// No description provided for @vaultPlusRemoveFavorite.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ yêu thích'**
  String get vaultPlusRemoveFavorite;

  /// No description provided for @vaultPlusRename.
  ///
  /// In vi, this message translates to:
  /// **'Đổi tên'**
  String get vaultPlusRename;

  /// No description provided for @vaultPlusRenameDocument.
  ///
  /// In vi, this message translates to:
  /// **'Đổi tên tài liệu'**
  String get vaultPlusRenameDocument;

  /// No description provided for @vaultPlusRenameFolder.
  ///
  /// In vi, this message translates to:
  /// **'Đổi tên thư mục'**
  String get vaultPlusRenameFolder;

  /// No description provided for @vaultPlusResetVault.
  ///
  /// In vi, this message translates to:
  /// **'Đặt lại Vault+'**
  String get vaultPlusResetVault;

  /// No description provided for @vaultPlusResetVaultSubtitle.
  ///
  /// In vi, this message translates to:
  /// **'Xóa toàn bộ dữ liệu để tạo két mới'**
  String get vaultPlusResetVaultSubtitle;

  /// No description provided for @vaultPlusRoot.
  ///
  /// In vi, this message translates to:
  /// **'Thư mục gốc'**
  String get vaultPlusRoot;

  /// No description provided for @vaultPlusRootFolderVault.
  ///
  /// In vi, this message translates to:
  /// **'Thư mục gốc (Vault+)'**
  String get vaultPlusRootFolderVault;

  /// No description provided for @vaultPlusSafeKey.
  ///
  /// In vi, this message translates to:
  /// **'Khóa SafeKey'**
  String get vaultPlusSafeKey;

  /// No description provided for @vaultPlusSaveForOffline.
  ///
  /// In vi, this message translates to:
  /// **'Lưu xem ngoại tuyến'**
  String get vaultPlusSaveForOffline;

  /// No description provided for @vaultPlusSaveNote.
  ///
  /// In vi, this message translates to:
  /// **'Lưu ghi chú'**
  String get vaultPlusSaveNote;

  /// No description provided for @vaultPlusSavePrintPDF.
  ///
  /// In vi, this message translates to:
  /// **'Lưu / In PDF'**
  String get vaultPlusSavePrintPDF;

  /// No description provided for @vaultPlusScreenCaptureProtection.
  ///
  /// In vi, this message translates to:
  /// **'Chống chụp màn hình'**
  String get vaultPlusScreenCaptureProtection;

  /// No description provided for @vaultPlusSearchVaultDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Tìm tài liệu trong Vault+...'**
  String get vaultPlusSearchVaultDocuments;

  /// No description provided for @vaultPlusSecureNoteContent.
  ///
  /// In vi, this message translates to:
  /// **'Nội dung ghi chú bảo mật'**
  String get vaultPlusSecureNoteContent;

  /// No description provided for @vaultPlusSecurityAutoLock.
  ///
  /// In vi, this message translates to:
  /// **'Bảo mật & Tự động khóa'**
  String get vaultPlusSecurityAutoLock;

  /// No description provided for @vaultPlusSecurityPassphrasePreferences.
  ///
  /// In vi, this message translates to:
  /// **'Tùy chọn bảo mật & mật khẩu'**
  String get vaultPlusSecurityPassphrasePreferences;

  /// No description provided for @vaultPlusSetUpNow.
  ///
  /// In vi, this message translates to:
  /// **'Thiết lập ngay'**
  String get vaultPlusSetUpNow;

  /// No description provided for @vaultPlusShowAll.
  ///
  /// In vi, this message translates to:
  /// **'Xem tất cả'**
  String get vaultPlusShowAll;

  /// No description provided for @vaultPlusStrong.
  ///
  /// In vi, this message translates to:
  /// **'Mạnh'**
  String get vaultPlusStrong;

  /// No description provided for @vaultPlusSystemFilePickerIsNotConnected.
  ///
  /// In vi, this message translates to:
  /// **'Trình chọn tệp hệ thống chưa được nối'**
  String get vaultPlusSystemFilePickerIsNotConnected;

  /// No description provided for @vaultPlusSystemFiles.
  ///
  /// In vi, this message translates to:
  /// **'Tệp hệ thống'**
  String get vaultPlusSystemFiles;

  /// No description provided for @vaultPlusTheSystemCameraIsNotConnected.
  ///
  /// In vi, this message translates to:
  /// **'Camera hệ thống chưa được nối trong bản này nên chưa thể chụp. OpenVault không tạo ảnh giả thay thế.'**
  String get vaultPlusTheSystemCameraIsNotConnected;

  /// No description provided for @vaultPlusThisBuildCannotReadPhotosPDFs.
  ///
  /// In vi, this message translates to:
  /// **'Bản này chưa đọc được ảnh/PDF từ thiết bị nên không hiển thị tệp mẫu và không nhập tệp giả vào Vault+.'**
  String get vaultPlusThisBuildCannotReadPhotosPDFs;

  /// No description provided for @vaultPlusThisErasesAllFilesFoldersAnd.
  ///
  /// In vi, this message translates to:
  /// **'Thao tác này sẽ xóa sạch toàn bộ dữ liệu được lưu trong Vault+ khỏi bộ nhớ đám mây và không thể khôi phục.'**
  String get vaultPlusThisErasesAllFilesFoldersAnd;

  /// No description provided for @vaultPlusTimeRemainingUntilAutoUnlock.
  ///
  /// In vi, this message translates to:
  /// **'Thời gian mở khóa tự động còn lại'**
  String get vaultPlusTimeRemainingUntilAutoUnlock;

  /// No description provided for @vaultPlusTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tiêu đề'**
  String get vaultPlusTitle;

  /// No description provided for @vaultPlusTooManyAttempts.
  ///
  /// In vi, this message translates to:
  /// **'Thử quá nhiều lần'**
  String get vaultPlusTooManyAttempts;

  /// No description provided for @vaultPlusTopLevelOfTheSafe.
  ///
  /// In vi, this message translates to:
  /// **'Cấp cao nhất trong két an toàn'**
  String get vaultPlusTopLevelOfTheSafe;

  /// No description provided for @vaultPlusTryAnotherKeywordOrClearActive.
  ///
  /// In vi, this message translates to:
  /// **'Thử đổi từ khóa hoặc xóa bộ lọc đang chọn.'**
  String get vaultPlusTryAnotherKeywordOrClearActive;

  /// No description provided for @vaultPlusUnableToDeleteFile.
  ///
  /// In vi, this message translates to:
  /// **'Không thể xóa tệp.'**
  String get vaultPlusUnableToDeleteFile;

  /// No description provided for @vaultPlusUnableToDownloadDecryptFile.
  ///
  /// In vi, this message translates to:
  /// **'Không thể tải & giải mã tệp.'**
  String get vaultPlusUnableToDownloadDecryptFile;

  /// No description provided for @vaultPlusUnableToUploadEncryptedNote.
  ///
  /// In vi, this message translates to:
  /// **'Không thể lưu ghi chú lên máy chủ.'**
  String get vaultPlusUnableToUploadEncryptedNote;

  /// No description provided for @vaultPlusUnlockWithBiometrics.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa bằng Vân tay'**
  String get vaultPlusUnlockWithBiometrics;

  /// No description provided for @vaultPlusUnlocked.
  ///
  /// In vi, this message translates to:
  /// **'Đã mở khóa'**
  String get vaultPlusUnlocked;

  /// No description provided for @vaultPlusUpdateDisplayName.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật tên hiển thị'**
  String get vaultPlusUpdateDisplayName;

  /// No description provided for @vaultPlusUpdatePassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật mật khẩu'**
  String get vaultPlusUpdatePassphrase;

  /// No description provided for @vaultPlusUpdateYourSafePassphraseSafeKeyIs.
  ///
  /// In vi, this message translates to:
  /// **'Cập nhật mật khẩu chính của két. SafeKey sẽ được mã hóa lại cục bộ ngay trên thiết bị.'**
  String get vaultPlusUpdateYourSafePassphraseSafeKeyIs;

  /// No description provided for @vaultPlusUseBiometricsInsteadOfTypingPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Dùng sinh trắc học thay mật khẩu'**
  String get vaultPlusUseBiometricsInsteadOfTypingPassphrase;

  /// No description provided for @vaultPlusUseThisUniqueBackupCodeTo.
  ///
  /// In vi, this message translates to:
  /// **'Dùng mã dự phòng duy nhất này để mở khóa và khôi phục quyền truy cập Vault+ khi bạn quên mật khẩu chính.'**
  String get vaultPlusUseThisUniqueBackupCodeTo;

  /// No description provided for @vaultPlusUsed.
  ///
  /// In vi, this message translates to:
  /// **'Đã dùng {usedText}'**
  String vaultPlusUsed(String usedText);

  /// No description provided for @vaultPlusVaultNote.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú Vault+'**
  String get vaultPlusVaultNote;

  /// No description provided for @vaultPlusCloudStorage.
  ///
  /// In vi, this message translates to:
  /// **'Dung lượng đám mây'**
  String get vaultPlusCloudStorage;

  /// No description provided for @vaultPlusSecurityLockSync.
  ///
  /// In vi, this message translates to:
  /// **'Bảo mật, khóa & đồng bộ'**
  String get vaultPlusSecurityLockSync;

  /// No description provided for @vaultPlusVaultSettings.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt Vault+'**
  String get vaultPlusVaultSettings;

  /// No description provided for @vaultPlusViewDocumentsInside.
  ///
  /// In vi, this message translates to:
  /// **'Xem các tài liệu bên trong'**
  String get vaultPlusViewDocumentsInside;

  /// No description provided for @vaultPlusViewOrRegenerate32CharBackup.
  ///
  /// In vi, this message translates to:
  /// **'Xem hoặc tạo lại mã dự phòng 32 ký tự'**
  String get vaultPlusViewOrRegenerate32CharBackup;

  /// No description provided for @vaultPlusWeak.
  ///
  /// In vi, this message translates to:
  /// **'Yếu'**
  String get vaultPlusWeak;

  /// No description provided for @vaultPlusWelcomeBack.
  ///
  /// In vi, this message translates to:
  /// **'Xin Chào,'**
  String get vaultPlusWelcomeBack;

  /// No description provided for @vaultPlusWriteAES256GCMEncryptedPrivate.
  ///
  /// In vi, this message translates to:
  /// **'Tạo ghi chú mới'**
  String get vaultPlusWriteAES256GCMEncryptedPrivate;

  /// No description provided for @watchtower0Safe0ToFix.
  ///
  /// In vi, this message translates to:
  /// **'0 an toàn · 0 cần sửa'**
  String get watchtower0Safe0ToFix;

  /// No description provided for @watchtower16Chars.
  ///
  /// In vi, this message translates to:
  /// **'16 ký tự'**
  String get watchtower16Chars;

  /// No description provided for @watchtower2FANotEnabledYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa bật xác thực 2FA'**
  String get watchtower2FANotEnabledYet;

  /// No description provided for @watchtowerAddALoginSoWatchtowerCan.
  ///
  /// In vi, this message translates to:
  /// **'Thêm đăng nhập để Watchtower kiểm tra sức khỏe kho.'**
  String get watchtowerAddALoginSoWatchtowerCan;

  /// No description provided for @watchtowerAllStable.
  ///
  /// In vi, this message translates to:
  /// **'Đều ổn định'**
  String get watchtowerAllStable;

  /// No description provided for @watchtowerBack.
  ///
  /// In vi, this message translates to:
  /// **'Quay lại'**
  String get watchtowerBack;

  /// No description provided for @watchtowerBreached2.
  ///
  /// In vi, this message translates to:
  /// **'{breachedCount} lộ lọt'**
  String watchtowerBreached2(int breachedCount);

  /// No description provided for @watchtowerComprehensiveAudit.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra toàn diện'**
  String get watchtowerComprehensiveAudit;

  /// No description provided for @watchtowerCopyNewPassword.
  ///
  /// In vi, this message translates to:
  /// **'Sao chép mật khẩu mới'**
  String get watchtowerCopyNewPassword;

  /// No description provided for @watchtowerCurrentPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu hiện tại'**
  String get watchtowerCurrentPassword;

  /// No description provided for @watchtowerDataBreachesHIBP.
  ///
  /// In vi, this message translates to:
  /// **'Rò rỉ dữ liệu (Breach)'**
  String get watchtowerDataBreachesHIBP;

  /// No description provided for @watchtowerEnable2FA.
  ///
  /// In vi, this message translates to:
  /// **'Bật 2FA'**
  String get watchtowerEnable2FA;

  /// No description provided for @watchtowerFoundInDataBreach.
  ///
  /// In vi, this message translates to:
  /// **'Xuất hiện trong rò rỉ dữ liệu'**
  String get watchtowerFoundInDataBreach;

  /// No description provided for @watchtowerGenerateAnotherPassword.
  ///
  /// In vi, this message translates to:
  /// **'Tạo mật khẩu khác'**
  String get watchtowerGenerateAnotherPassword;

  /// No description provided for @watchtowerHIBPNotScanned.
  ///
  /// In vi, this message translates to:
  /// **'Chưa quét HIBP'**
  String get watchtowerHIBPNotScanned;

  /// No description provided for @watchtowerHighRisk.
  ///
  /// In vi, this message translates to:
  /// **'Nguy cơ cao'**
  String get watchtowerHighRisk;

  /// No description provided for @watchtowerItems.
  ///
  /// In vi, this message translates to:
  /// **'{filteredFindingsLength} mục'**
  String watchtowerItems(int filteredFindingsLength);

  /// No description provided for @watchtowerLastAudit.
  ///
  /// In vi, this message translates to:
  /// **'Quét gần nhất: {hour}:{minute}'**
  String watchtowerLastAudit(String hour, String minute);

  /// No description provided for @watchtowerLastAuditNotScannedYet.
  ///
  /// In vi, this message translates to:
  /// **'Quét gần nhất: Chưa quét'**
  String get watchtowerLastAuditNotScannedYet;

  /// No description provided for @watchtowerLocalScanOnlyHIBPNotChecked.
  ///
  /// In vi, this message translates to:
  /// **'Đã kiểm tra trên máy. Cần kết nối để kiểm tra rò rỉ và lừa đảo.'**
  String get watchtowerLocalScanOnlyHIBPNotChecked;

  /// No description provided for @watchtowerMarkAsUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Đánh dấu đã cập nhật'**
  String get watchtowerMarkAsUpdated;

  /// No description provided for @watchtowerNeedsActionNow.
  ///
  /// In vi, this message translates to:
  /// **'Cần xử lý ngay'**
  String get watchtowerNeedsActionNow;

  /// No description provided for @watchtowerNeedsFix.
  ///
  /// In vi, this message translates to:
  /// **'Cần sửa'**
  String get watchtowerNeedsFix;

  /// No description provided for @watchtowerNoDataYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có dữ liệu'**
  String get watchtowerNoDataYet;

  /// No description provided for @watchtowerNoLoginsToCheckYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có đăng nhập nào để kiểm tra.'**
  String get watchtowerNoLoginsToCheckYet;

  /// No description provided for @watchtowerNoPasskeyYet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có Passkey'**
  String get watchtowerNoPasskeyYet;

  /// No description provided for @watchtowerNow.
  ///
  /// In vi, this message translates to:
  /// **'Nay'**
  String get watchtowerNow;

  /// No description provided for @watchtowerNowPtsToFix.
  ///
  /// In vi, this message translates to:
  /// **'Nay · {score} điểm · {issuesCount} cần sửa'**
  String watchtowerNowPtsToFix(int score, int issuesCount);

  /// No description provided for @watchtowerOpenItem.
  ///
  /// In vi, this message translates to:
  /// **'Xem mục'**
  String get watchtowerOpenItem;

  /// No description provided for @watchtowerOpenToChangePassword.
  ///
  /// In vi, this message translates to:
  /// **'Mở {name} để đổi mật khẩu'**
  String watchtowerOpenToChangePassword(String name);

  /// No description provided for @watchtowerPasskeyUpgradeAvailable.
  ///
  /// In vi, this message translates to:
  /// **'Hỗ trợ Passkey'**
  String get watchtowerPasskeyUpgradeAvailable;

  /// No description provided for @watchtowerPhishingRisk.
  ///
  /// In vi, this message translates to:
  /// **'Nguy cơ lừa đảo (Phishing)'**
  String get watchtowerPhishingRisk;

  /// No description provided for @watchtowerPhishing.
  ///
  /// In vi, this message translates to:
  /// **'Chống giả mạo website'**
  String get watchtowerPhishing;

  /// No description provided for @watchtowerRescan.
  ///
  /// In vi, this message translates to:
  /// **'Quét lại'**
  String get watchtowerRescan;

  /// No description provided for @watchtowerResolveAlert.
  ///
  /// In vi, this message translates to:
  /// **'Xử lý cảnh báo'**
  String get watchtowerResolveAlert;

  /// No description provided for @watchtowerReused2.
  ///
  /// In vi, this message translates to:
  /// **'{reusedCount} trùng lặp'**
  String watchtowerReused2(int reusedCount);

  /// No description provided for @watchtowerReusedAcrossAccounts.
  ///
  /// In vi, this message translates to:
  /// **'Dùng trùng với {reusedCount} tài khoản'**
  String watchtowerReusedAcrossAccounts(int reusedCount);

  /// No description provided for @watchtowerRevealCurrentPassword.
  ///
  /// In vi, this message translates to:
  /// **'Hiện mật khẩu cũ'**
  String get watchtowerRevealCurrentPassword;

  /// No description provided for @watchtowerSafeNeedAttention.
  ///
  /// In vi, this message translates to:
  /// **'{safeCount} an toàn · {issuesCount} cần sửa'**
  String watchtowerSafeNeedAttention(int safeCount, int issuesCount);

  /// No description provided for @watchtowerSuggestedStrongPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mạnh đề xuất'**
  String get watchtowerSuggestedStrongPassword;

  /// No description provided for @watchtowerThisPasswordAppearedInAPublic.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu này đã xuất hiện trong vụ rò rỉ dữ liệu công khai. Hãy đổi sang mật khẩu mạnh mới ngay.'**
  String get watchtowerThisPasswordAppearedInAPublic;

  /// No description provided for @watchtowerThisPasswordIsReusedOnOther.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu này đang dùng trùng với tài khoản khác. Hãy tách riêng bằng mật khẩu mạnh mới.'**
  String get watchtowerThisPasswordIsReusedOnOther;

  /// No description provided for @watchtowerThisPasswordIsWeakAndEasy.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu hiện tại yếu, dễ đoán. Hãy đổi sang mật khẩu mạnh mới và cập nhật vào kho.'**
  String get watchtowerThisPasswordIsWeakAndEasy;

  /// No description provided for @watchtowerToFix.
  ///
  /// In vi, this message translates to:
  /// **'{affectedLoginIdsLength} cần sửa'**
  String watchtowerToFix(int affectedLoginIdsLength);

  /// No description provided for @watchtowerVaultHealth.
  ///
  /// In vi, this message translates to:
  /// **'Sức khỏe kho lưu trữ'**
  String get watchtowerVaultHealth;

  /// No description provided for @watchtowerWeak2.
  ///
  /// In vi, this message translates to:
  /// **'{weakCount} yếu'**
  String watchtowerWeak2(int weakCount);

  /// No description provided for @watchtowerWeakPasswordEasyToGuess.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu yếu · dễ đoán'**
  String get watchtowerWeakPasswordEasyToGuess;

  /// No description provided for @watchtowerWithout.
  ///
  /// In vi, this message translates to:
  /// **'{missingPasskeyCount} chưa có'**
  String watchtowerWithout(int missingPasskeyCount);

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính cần tối thiểu 8 ký tự.'**
  String get authMasterPasswordTooShort;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu xác nhận không khớp.'**
  String get authConfirmPasswordMismatch;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Kho mật khẩu an toàn, tương thích Bitwarden'**
  String get authVaultTagline;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ đám mây OpenVault'**
  String get authCloudServer;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Ẩn'**
  String get authServerHide;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tùy chỉnh'**
  String get authServerCustom;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'URL Máy chủ'**
  String get authServerUrlLabel;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Email hoặc Tên đăng nhập'**
  String get authEmailOrUsernameLabel;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Email hoặc username'**
  String get authEmailOrUsernameHint;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập'**
  String get authSignInButton;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tạo tài khoản'**
  String get authCreateAccountButton;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tạo tài khoản mới'**
  String get authCreateAccountTitle;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Thiết lập kho mật khẩu mã hóa đầu cuối'**
  String get authRegisterSubtitle;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đám mây OpenVault'**
  String get authCloudName;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tên đăng nhập (Username)'**
  String get authUsernameLabel;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tên hiển thị'**
  String get authDisplayNameLabel;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận mật khẩu chính'**
  String get authConfirmMasterPassword;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Gợi ý mật khẩu (tùy chọn)'**
  String get authPasswordHintLabel;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Căn hộ đầu tiên + năm may mắn'**
  String get authPasswordHintExample;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tạo kho mật khẩu'**
  String get authCreateVaultButton;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Khóa khôi phục'**
  String get authRecoveryKeyLabel;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Xác thực sinh trắc học không thành công hoặc thiết bị không hỗ trợ.'**
  String get authBiometricFailed;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Người dùng'**
  String get authDefaultUserName;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Xin Chào,'**
  String get authUnlockWelcomeBack;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu chính'**
  String get authUnlockMasterPasswordHint;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập'**
  String get authUnlockButton;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Quên mật khẩu?'**
  String get authForgotPasswordLink;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đăng xuất'**
  String get authSignOutButton;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Bộ nhớ tạm đang trống.'**
  String get authClipboardEmpty;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Vui lòng nhập email và Khóa khôi phục.'**
  String get authRecoveryMissingEmailOrKey;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu mới cần tối thiểu 8 ký tự.'**
  String get authNewPasswordTooShort;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'KHÔI PHỤC TÀI KHOẢN'**
  String get authRecoveryEyebrow;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Quên Mật khẩu chính'**
  String get authRecoveryForgotTitle;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Sử dụng Khóa Khôi Phục 32 ký tự để giải mã lại kho lưu trữ và đặt Mật khẩu chính mới.'**
  String get authRecoverySubtitle;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Email tài khoản'**
  String get authAccountEmailLabel;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Khóa Khôi Phục (32 ký tự)'**
  String get authRecoveryKey32Label;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Dán khóa'**
  String get authPasteKeyButton;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tối thiểu 8 ký tự'**
  String get authNewPasswordMinLengthHint;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận Mật khẩu chính'**
  String get authRecoveryConfirmMasterPassword;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Nhập lại mật khẩu mới'**
  String get authRecoveryReenterPasswordHint;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'OpenVault không lưu mật khẩu chính trên máy chủ. Chỉ Khóa Khôi Phục mới giải mã được kho của bạn.'**
  String get authRecoveryServerNote;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đang giải mã & cập nhật kho...'**
  String get authRecoveryDecrypting;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Khôi phục & Đặt lại Mật khẩu'**
  String get authRecoverySubmitButton;

  /// features/auth/auth_screens.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Được bảo vệ an toàn'**
  String get authEncryptionFooter;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Bắt đầu'**
  String get onboardingStartButton;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đã có tài khoản? Đăng nhập'**
  String get onboardingAlreadyHaveAccount;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Chào mừng đến với'**
  String get onboardingWelcomeTo;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Kho mật khẩu an toàn, tương thích Bitwarden, dùng trên mọi thiết bị.'**
  String get onboardingWelcomeBody;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản của bạn'**
  String get onboardingYourAccount;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tự động điền'**
  String get onboardingAutofill;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập cực nhanh'**
  String get onboardingFastLoginTitle;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tạo mật khẩu mạnh tức thì và đăng nhập chỉ với một chạm.'**
  String get onboardingFastLoginBody;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Di động'**
  String get onboardingDeviceMobile;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Trình duyệt'**
  String get onboardingDeviceBrowser;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Truy cập mọi nơi'**
  String get onboardingAccessAnywhereTitle;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tự động đồng bộ mọi tài khoản trên điện thoại, máy tính bảng và trình duyệt.'**
  String get onboardingAccessAnywhereBody;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Thẻ thanh toán'**
  String get onboardingPaymentCards;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Danh tính'**
  String get onboardingIdentities;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'CCCD · Hộ chiếu'**
  String get onboardingIdPassport;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mã 2FA TOTP'**
  String get onboardingTotpCodes;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Sinh trắc học'**
  String get onboardingBiometrics;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Không chỉ là mật khẩu'**
  String get onboardingMoreThanPasswordsTitle;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Lưu trữ an toàn thẻ tín dụng, danh tính, mã 2FA, passkey và ghi chú bảo mật.'**
  String get onboardingMoreThanPasswordsBody;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Bảo mật ngay từ thiết kế'**
  String get onboardingSecureByDesignTitle;

  /// features/onboarding/onboarding_screen.dart (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Chỉ bạn mở được kho của mình.'**
  String get onboardingSecureByDesignBody;

  /// core/data/vault_item_models.dart VaultKindGroup.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập'**
  String get vaultKindGroupLogin;

  /// core/data/vault_item_models.dart VaultKindGroup.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tài chính'**
  String get vaultKindGroupFinancial;

  /// core/data/vault_item_models.dart VaultKindGroup.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Giấy tờ & Cá nhân'**
  String get vaultKindGroupPersonal;

  /// core/data/vault_item_models.dart VaultKindGroup.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Kỹ thuật & Dev'**
  String get vaultKindGroupDeveloper;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đăng nhập'**
  String get vaultKindLogin;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Thẻ thanh toán'**
  String get vaultKindPaymentCard;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tài khoản ngân hàng'**
  String get vaultKindBankAccount;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Ví tiền điện tử'**
  String get vaultKindCryptoWallet;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Thẻ thành viên'**
  String get vaultKindMembershipCard;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Hộ chiếu'**
  String get vaultKindPassport;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'CCCD / ID Card'**
  String get vaultKindIdCard;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Bằng lái xe'**
  String get vaultKindDriverLicense;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Hồ sơ y tế'**
  String get vaultKindMedicalRecord;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú bảo mật'**
  String get vaultKindSecureNote;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Danh tính'**
  String get vaultKindIdentity;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mã phần mềm'**
  String get vaultKindSoftwareLicense;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'SSH Key'**
  String get vaultKindSshKey;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'API Credential'**
  String get vaultKindApiCredential;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ (Server)'**
  String get vaultKindServer;

  /// core/data/vault_item_models.dart VaultItemKind.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mạng Wi-Fi'**
  String get vaultKindWifi;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Giao diện thẻ'**
  String get vaultFieldOvCardTheme;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN thẻ'**
  String get vaultFieldOvPin;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tên ngân hàng'**
  String get vaultFieldBankName;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Số tài khoản'**
  String get vaultFieldAccountNumber;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tên chủ tài khoản'**
  String get vaultFieldAccountHolder;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Chi nhánh'**
  String get vaultFieldBranch;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mã SWIFT / Routing'**
  String get vaultFieldRoutingOrSwift;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Số IBAN'**
  String get vaultFieldIban;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN'**
  String get vaultFieldPin;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mạng lưới / Chuỗi'**
  String get vaultFieldNetwork;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Chuẩn token'**
  String get vaultFieldTokenStandard;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ ví'**
  String get vaultFieldWalletAddress;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Cụm từ khôi phục (Seed Phrase)'**
  String get vaultFieldSeedPhrase;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Khóa riêng tư (Private Key)'**
  String get vaultFieldCryptoPrivateKey;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu bổ sung (Passphrase)'**
  String get vaultFieldCryptoPassphrase;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Đơn vị phát hành'**
  String get vaultFieldIssuer;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mã thành viên'**
  String get vaultFieldMemberId;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Hạng thẻ'**
  String get vaultFieldTier;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tên chủ thẻ'**
  String get vaultFieldHolderName;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Ngày hết hạn'**
  String get vaultFieldExpiryDate;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Giá trị mã vạch / QR'**
  String get vaultFieldBarcodeValue;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Định dạng mã'**
  String get vaultFieldBarcodeFormat;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Màu thương hiệu thẻ'**
  String get vaultFieldOvCardBrandColor;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Số hộ chiếu'**
  String get vaultFieldPassportNumber;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Họ và tên'**
  String get vaultFieldFullName;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Quốc tịch'**
  String get vaultFieldNationality;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Ngày sinh'**
  String get vaultFieldDateOfBirth;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Giới tính'**
  String get vaultFieldGender;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Nơi sinh'**
  String get vaultFieldPlaceOfBirth;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Nơi cấp'**
  String get vaultFieldIssuingAuthority;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Ngày cấp'**
  String get vaultFieldIssueDate;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mã MRZ'**
  String get vaultFieldMrz;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Số CCCD / Định danh'**
  String get vaultFieldIdNumber;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Loại thẻ'**
  String get vaultFieldCardType;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Quê quán'**
  String get vaultFieldPlaceOfOrigin;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Nơi thường trú'**
  String get vaultFieldAddressPermanent;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Có giá trị đến'**
  String get vaultFieldExpiryDateValidUntil;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Số giấy phép'**
  String get vaultFieldLicenseNumber;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Hạng bằng'**
  String get vaultFieldLicenseClass;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Nơi cư trú'**
  String get vaultFieldAddress;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Nhóm máu'**
  String get vaultFieldBloodType;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Chiều cao · Cân nặng'**
  String get vaultFieldHeightWeight;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Dị ứng'**
  String get vaultFieldAllergies;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Thuốc đang dùng'**
  String get vaultFieldMedications;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Số BHYT'**
  String get vaultFieldInsuranceNumber;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Bác sĩ điều trị'**
  String get vaultFieldPhysicianName;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Liên hệ khẩn cấp'**
  String get vaultFieldEmergencyContact;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Khóa bản quyền (License Key)'**
  String get vaultFieldLicenseKey;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Phiên bản'**
  String get vaultFieldVersion;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Email đăng ký'**
  String get vaultFieldRegisteredEmail;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Nhà phát hành'**
  String get vaultFieldPublisher;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Ngày mua'**
  String get vaultFieldPurchaseDate;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Ngày gia hạn'**
  String get vaultFieldRenewalDate;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Thuật toán'**
  String get vaultFieldKeyType;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Nhãn (Comment)'**
  String get vaultFieldComment;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Public Key'**
  String get vaultFieldPublicKey;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Private Key'**
  String get vaultFieldPrivateKey;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Passphrase'**
  String get vaultFieldPassphrase;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Dấu vân tay (Fingerprint)'**
  String get vaultFieldFingerprint;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Nhà cung cấp'**
  String get vaultFieldProvider;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'API Key / Client ID'**
  String get vaultFieldApiKey;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'API Secret / Token'**
  String get vaultFieldApiSecret;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Endpoint / Base URL'**
  String get vaultFieldBaseUrl;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Phạm vi quyền (Scopes)'**
  String get vaultFieldScopes;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Môi trường'**
  String get vaultFieldEnvironment;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Hostname / Địa chỉ IP'**
  String get vaultFieldHostname;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Cổng (Port)'**
  String get vaultFieldPort;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tên đăng nhập'**
  String get vaultFieldUsername;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu'**
  String get vaultFieldPassword;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'SSH Key liên kết'**
  String get vaultFieldSshKeyRef;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Hệ điều hành'**
  String get vaultFieldOs;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Khu vực'**
  String get vaultFieldRegion;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Tên mạng (SSID)'**
  String get vaultFieldSsid;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu Wi-Fi'**
  String get vaultFieldWifiPassword;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Chuẩn bảo mật'**
  String get vaultFieldSecurityType;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'IP Router'**
  String get vaultFieldRouterIp;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Băng tần'**
  String get vaultFieldFrequencyBand;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu Admin Router'**
  String get vaultFieldRouterAdminPassword;

  /// core/data/vault_item_models.dart VaultFieldSpec.labelL10n (cluster E)
  ///
  /// In vi, this message translates to:
  /// **'Mạng ẩn (Hidden SSID)'**
  String get vaultFieldHiddenSsid;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Tự động điền'**
  String get settingsAutofillTitle;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Danh sách bản sao lưu'**
  String get settingsBackupList;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Bản {build}'**
  String settingsBuildZeroKnowledge(String build);

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Bộ nhớ đệm'**
  String get settingsCache;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận quyền Tự động điền của hệ thống'**
  String get settingsConfirmSystemAutofillPermission;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'© 2026 OpenVault · Mã nguồn mở MIT'**
  String get settingsCopyrightMit;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Mới nhất'**
  String get settingsLatestBackup;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Chính sách bảo mật'**
  String get settingsPrivacyPolicy;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú phát hành'**
  String get settingsReleaseNotes;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Chọn OpenVault làm dịch vụ Tự động điền'**
  String get settingsSelectOpenVaultAsAutofillService;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Vuốt sang phải để khôi phục · vuốt sang trái để xóa'**
  String get settingsSwipeToDelete;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'OpenVault là phần mềm mã nguồn mở theo giấy phép MIT, được cung cấp nguyên trạng. Bạn tự chịu trách nhiệm sao lưu Mật khẩu chính và dữ liệu kho của mình.'**
  String get settingsTermsBody;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Điều khoản dịch vụ'**
  String get settingsTermsOfService;

  /// settings cluster C (Stitch 008-011)
  ///
  /// In vi, this message translates to:
  /// **'Phiên bản {version}'**
  String settingsVersionLabel(String version);

  /// autofill cluster A (Stitch 010, 125-129) honest passkey state
  ///
  /// In vi, this message translates to:
  /// **'Passkey chưa sẵn sàng'**
  String get autofillPasskeyNotYetAvailableTitle;

  /// autofill cluster A (Stitch 010, 125-129) honest passkey state
  ///
  /// In vi, this message translates to:
  /// **'OpenVault chưa hỗ trợ tạo hoặc dùng Passkey FIDO2 thật. Màn này chỉ liệt kê các mục đã được đánh dấu Passkey trong kho và mở Cài đặt hệ thống; hộp thoại Passkey thật sẽ do Android Credential Manager vẽ khi tính năng sẵn sàng.'**
  String get autofillPasskeyNotYetAvailableBody;

  /// autofill cluster A (Stitch 010 setup steps)
  ///
  /// In vi, this message translates to:
  /// **'Chạm Mở Cài đặt ở bên dưới'**
  String get autofillSetupStep1;

  /// autofill cluster A (Stitch 010 setup steps)
  ///
  /// In vi, this message translates to:
  /// **'Chọn OpenVault làm dịch vụ Tự động điền'**
  String get autofillSetupStep2;

  /// autofill cluster A (Stitch 010 setup steps)
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận quyền Tự động điền của hệ thống'**
  String get autofillSetupStep3;

  /// No description provided for @settingsWatchtowerWeeklySundayScan.
  ///
  /// In vi, this message translates to:
  /// **'Quét Watchtower mỗi Chủ nhật'**
  String get settingsWatchtowerWeeklySundayScan;

  /// No description provided for @settingsWatchtowerWeeklySundayScanSubtitle.
  ///
  /// In vi, this message translates to:
  /// **'9 giờ sáng Chủ nhật hằng tuần, quét khi mở Watchtower lúc kho đang mở'**
  String get settingsWatchtowerWeeklySundayScanSubtitle;

  /// No description provided for @watchtowerPoints.
  ///
  /// In vi, this message translates to:
  /// **'điểm'**
  String get watchtowerPoints;

  /// No description provided for @watchtowerNextMilestone.
  ///
  /// In vi, this message translates to:
  /// **'Mốc tiếp theo {milestone}'**
  String watchtowerNextMilestone(String milestone);

  /// No description provided for @watchtowerHowScanWorksTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cơ chế quét dữ liệu'**
  String get watchtowerHowScanWorksTitle;

  /// No description provided for @watchtowerHowScanPasswordTitle.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu không rời hệ thống'**
  String get watchtowerHowScanPasswordTitle;

  /// No description provided for @watchtowerHowScanPasswordBody.
  ///
  /// In vi, this message translates to:
  /// **'Mật khẩu thật không bao giờ được gửi ra ngoài để đối chiếu. Mọi kiểm tra bên dưới đều được thiết kế để không ai — kể cả máy chủ của bạn — thấy mật khẩu của bạn.'**
  String get watchtowerHowScanPasswordBody;

  /// No description provided for @watchtowerHowScanBreachTitle.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra rò rỉ (HIBP)'**
  String get watchtowerHowScanBreachTitle;

  /// No description provided for @watchtowerHowScanBreachBody.
  ///
  /// In vi, this message translates to:
  /// **'Điện thoại băm mật khẩu (SHA-1) rồi chỉ gửi 5 ký tự đầu của mã băm, qua máy chủ của bạn, tới Have I Been Pwned. Phần còn lại được đối chiếu ngay trên điện thoại — đó là cách biết mật khẩu từng lộ mà không ai thấy mật khẩu thật.'**
  String get watchtowerHowScanBreachBody;

  /// No description provided for @watchtowerHowScanWeakReusedTitle.
  ///
  /// In vi, this message translates to:
  /// **'Yếu & dùng lại'**
  String get watchtowerHowScanWeakReusedTitle;

  /// No description provided for @watchtowerHowScanWeakReusedBody.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra hoàn toàn trên điện thoại: độ mạnh của từng mật khẩu và việc dùng trùng một mật khẩu cho nhiều tài khoản.'**
  String get watchtowerHowScanWeakReusedBody;

  /// No description provided for @watchtowerHowScanTwoFaPasskeyTitle.
  ///
  /// In vi, this message translates to:
  /// **'2FA & Passkey'**
  String get watchtowerHowScanTwoFaPasskeyTitle;

  /// No description provided for @watchtowerHowScanTwoFaPasskeyBody.
  ///
  /// In vi, this message translates to:
  /// **'Đối chiếu với danh mục dịch vụ hỗ trợ 2FA/Passkey do máy chủ của bạn cung cấp, để biết tài khoản nào chưa bật 2FA và dịch vụ nào đã hỗ trợ Passkey.'**
  String get watchtowerHowScanTwoFaPasskeyBody;

  /// No description provided for @watchtowerHowScanPhishingTitle.
  ///
  /// In vi, this message translates to:
  /// **'Lừa đảo (phishing)'**
  String get watchtowerHowScanPhishingTitle;

  /// No description provided for @watchtowerHowScanPhishingBody.
  ///
  /// In vi, this message translates to:
  /// **'Máy chủ của bạn tải danh sách domain lừa đảo công khai từ Phishing.Database rồi gửi nguyên danh sách chung đó xuống điện thoại. Điện thoại tự đối chiếu domain trong kho ngay trên máy: domain, địa chỉ trang, mật khẩu — kể cả mã băm của chúng — không bao giờ được gửi đi. Danh sách chỉ gồm các trang lừa đảo đã được ghi nhận nên không trùng không có nghĩa là chắc chắn an toàn.'**
  String get watchtowerHowScanPhishingBody;

  /// No description provided for @watchtowerHowScanScoreTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cách tính điểm'**
  String get watchtowerHowScanScoreTitle;

  /// No description provided for @watchtowerHowScanScoreBody.
  ///
  /// In vi, this message translates to:
  /// **'Mỗi đăng nhập tối đa 100 điểm, trừ theo lỗi của chính mục đó (rò rỉ −80, lừa đảo −80, yếu −60, dùng lại −50, thiếu 2FA −20, chưa có Passkey −10), cộng dồn không giới hạn.'**
  String get watchtowerHowScanScoreBody;

  /// No description provided for @homeCardsAndWallet.
  ///
  /// In vi, this message translates to:
  /// **'Thẻ & Ví'**
  String get homeCardsAndWallet;

  /// No description provided for @homeNoExpiringItems.
  ///
  /// In vi, this message translates to:
  /// **'Không có mục sắp hết hạn'**
  String get homeNoExpiringItems;

  /// No description provided for @homeSwipeToLock.
  ///
  /// In vi, this message translates to:
  /// **'Vuốt để khóa'**
  String get homeSwipeToLock;

  /// No description provided for @homeAvatarSettingsTip.
  ///
  /// In vi, this message translates to:
  /// **'Chạm avatar để mở Cài đặt'**
  String get homeAvatarSettingsTip;

  /// No description provided for @homeServerStorage.
  ///
  /// In vi, this message translates to:
  /// **'Dung lượng máy chủ'**
  String get homeServerStorage;

  /// No description provided for @homeStorageDocuments.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu Vault+'**
  String get homeStorageDocuments;

  /// No description provided for @homeStorageVaultItems.
  ///
  /// In vi, this message translates to:
  /// **'Mục kho'**
  String get homeStorageVaultItems;

  /// No description provided for @homeStorageUsedOfQuota.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu đã dùng {used} / {quota}'**
  String homeStorageUsedOfQuota(String used, String quota);

  /// No description provided for @homeStorageLoading.
  ///
  /// In vi, this message translates to:
  /// **'Đang tải dung lượng…'**
  String get homeStorageLoading;

  /// No description provided for @homeStorageLocalMode.
  ///
  /// In vi, this message translates to:
  /// **'Chế độ cục bộ — chưa kết nối máy chủ'**
  String get homeStorageLocalMode;

  /// No description provided for @homeStorageError.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được dung lượng máy chủ'**
  String get homeStorageError;

  /// No description provided for @homeStorageRetry.
  ///
  /// In vi, this message translates to:
  /// **'Thử lại'**
  String get homeStorageRetry;

  /// No description provided for @homeStorageTotal.
  ///
  /// In vi, this message translates to:
  /// **'Tổng trên máy chủ'**
  String get homeStorageTotal;

  /// No description provided for @homeStorageVaultData.
  ///
  /// In vi, this message translates to:
  /// **'Dữ liệu kho mã hóa'**
  String get homeStorageVaultData;

  /// No description provided for @homeStorageBackups.
  ///
  /// In vi, this message translates to:
  /// **'Bản sao lưu'**
  String get homeStorageBackups;

  /// No description provided for @homeStorageDocumentCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} tài liệu'**
  String homeStorageDocumentCount(int count);

  /// No description provided for @homeStorageItemCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} mục'**
  String homeStorageItemCount(int count);

  /// No description provided for @homeStorageBackupCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} bản sao lưu'**
  String homeStorageBackupCount(int count);

  /// No description provided for @homeStorageOpenVaultPlus.
  ///
  /// In vi, this message translates to:
  /// **'Mở Vault+'**
  String get homeStorageOpenVaultPlus;

  /// No description provided for @homeStorageOpenBackups.
  ///
  /// In vi, this message translates to:
  /// **'Sao lưu & khôi phục'**
  String get homeStorageOpenBackups;

  /// No description provided for @customizeServerStorage.
  ///
  /// In vi, this message translates to:
  /// **'Dung lượng lưu trữ trên máy chủ'**
  String get customizeServerStorage;

  /// account username row
  ///
  /// In vi, this message translates to:
  /// **'Tên đăng nhập'**
  String get settingsUsername;

  /// edit username dialog
  ///
  /// In vi, this message translates to:
  /// **'Sửa tên đăng nhập'**
  String get settingsEditUsername;

  /// backup deleted confirmation
  ///
  /// In vi, this message translates to:
  /// **'Đã xóa bản sao lưu'**
  String get settingsBackupDeleted;

  /// backup delete failed
  ///
  /// In vi, this message translates to:
  /// **'Không xóa được bản sao lưu. Kiểm tra kết nối rồi thử lại.'**
  String get settingsBackupDeleteFailed;

  /// No description provided for @vaultPlusSearchDocumentsPhotos.
  ///
  /// In vi, this message translates to:
  /// **'Tài liệu, ảnh,...'**
  String get vaultPlusSearchDocumentsPhotos;

  /// No description provided for @vaultPlusLockVaultPlus.
  ///
  /// In vi, this message translates to:
  /// **'Khóa Vault+'**
  String get vaultPlusLockVaultPlus;

  /// No description provided for @vaultPlusBiometricReady.
  ///
  /// In vi, this message translates to:
  /// **'Sinh trắc học · Sẵn sàng'**
  String get vaultPlusBiometricReady;

  /// No description provided for @vaultPlusUnlockWithFingerprintTitle.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa bằng vân tay'**
  String get vaultPlusUnlockWithFingerprintTitle;

  /// No description provided for @vaultPlusTapSensorToConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Chạm vào cảm biến phía trên để xác nhận'**
  String get vaultPlusTapSensorToConfirm;

  /// No description provided for @vaultPlusScanningFingerprint.
  ///
  /// In vi, this message translates to:
  /// **'Đang quét vân tay...'**
  String get vaultPlusScanningFingerprint;

  /// No description provided for @vaultPlusUnlockWithPassword.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa bằng mật khẩu'**
  String get vaultPlusUnlockWithPassword;

  /// No description provided for @vaultPlusEnterMasterPasswordDots.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mật khẩu chính...'**
  String get vaultPlusEnterMasterPasswordDots;

  /// No description provided for @vaultPlusUnlockWithPin.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa bằng mã PIN'**
  String get vaultPlusUnlockWithPin;

  /// No description provided for @vaultPlusEnterPinDots.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mã PIN 6 số...'**
  String get vaultPlusEnterPinDots;

  /// No description provided for @vaultPlusEnterPassphraseDots.
  ///
  /// In vi, this message translates to:
  /// **'Nhập mật khẩu Vault+...'**
  String get vaultPlusEnterPassphraseDots;

  /// No description provided for @vaultPlusUnlockWithPinOrPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Mở khóa bằng PIN hoặc mật khẩu Vault+'**
  String get vaultPlusUnlockWithPinOrPassphrase;

  /// No description provided for @vaultPlusEnterPinOrPassphraseDots.
  ///
  /// In vi, this message translates to:
  /// **'Nhập PIN hoặc mật khẩu Vault+...'**
  String get vaultPlusEnterPinOrPassphraseDots;

  /// No description provided for @vaultPlusIncorrectPin.
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN Vault+ không đúng'**
  String get vaultPlusIncorrectPin;

  /// No description provided for @vaultPlusForgotPin.
  ///
  /// In vi, this message translates to:
  /// **'Quên mã PIN?'**
  String get vaultPlusForgotPin;

  /// No description provided for @vaultPlusCurrentPin.
  ///
  /// In vi, this message translates to:
  /// **'Mã PIN hiện tại'**
  String get vaultPlusCurrentPin;

  /// No description provided for @vaultPlusCurrentCredential.
  ///
  /// In vi, this message translates to:
  /// **'PIN hoặc mật khẩu Vault+ hiện tại'**
  String get vaultPlusCurrentCredential;

  /// No description provided for @vaultPlusChangeToPassphrase.
  ///
  /// In vi, this message translates to:
  /// **'Đổi sang mật khẩu Vault+'**
  String get vaultPlusChangeToPassphrase;

  /// No description provided for @settingsDeviceCount.
  ///
  /// In vi, this message translates to:
  /// **'{count} thiết bị'**
  String settingsDeviceCount(int count);

  /// No description provided for @settingsDeviceSessions.
  ///
  /// In vi, this message translates to:
  /// **'{count} phiên'**
  String settingsDeviceSessions(int count);

  /// No description provided for @settingsDeviceSince.
  ///
  /// In vi, this message translates to:
  /// **'Từ {date}'**
  String settingsDeviceSince(String date);

  /// No description provided for @settingsDeviceLastActive.
  ///
  /// In vi, this message translates to:
  /// **'Hoạt động {date}'**
  String settingsDeviceLastActive(String date);

  /// No description provided for @settingsDeviceActiveNow.
  ///
  /// In vi, this message translates to:
  /// **'Đang hoạt động'**
  String get settingsDeviceActiveNow;

  /// No description provided for @settingsMadeWithLoveByBryantBui.
  ///
  /// In vi, this message translates to:
  /// **'Làm với ❤️ bởi Bryant Bui'**
  String get settingsMadeWithLoveByBryantBui;

  /// No description provided for @settingsContactSupport.
  ///
  /// In vi, this message translates to:
  /// **'Liên hệ & Hỗ trợ'**
  String get settingsContactSupport;

  /// No description provided for @settingsSourceCode.
  ///
  /// In vi, this message translates to:
  /// **'Mã nguồn'**
  String get settingsSourceCode;

  /// No description provided for @settingsBuyMeCoffee.
  ///
  /// In vi, this message translates to:
  /// **'Mời mình một ly cà phê'**
  String get settingsBuyMeCoffee;

  /// No description provided for @sortTitle.
  ///
  /// In vi, this message translates to:
  /// **'Sắp xếp'**
  String get sortTitle;

  /// No description provided for @sortByUpdated.
  ///
  /// In vi, this message translates to:
  /// **'Ngày cập nhật'**
  String get sortByUpdated;

  /// No description provided for @sortByName.
  ///
  /// In vi, this message translates to:
  /// **'Chữ cái'**
  String get sortByName;

  /// No description provided for @sortBySequence.
  ///
  /// In vi, this message translates to:
  /// **'Số thứ tự'**
  String get sortBySequence;

  /// No description provided for @sortByRelevance.
  ///
  /// In vi, this message translates to:
  /// **'Liên quan nhất'**
  String get sortByRelevance;

  /// No description provided for @sortNewestFirst.
  ///
  /// In vi, this message translates to:
  /// **'Mới nhất trước'**
  String get sortNewestFirst;

  /// No description provided for @sortOldestFirst.
  ///
  /// In vi, this message translates to:
  /// **'Cũ nhất trước'**
  String get sortOldestFirst;

  /// No description provided for @sortNameAscending.
  ///
  /// In vi, this message translates to:
  /// **'A–Z'**
  String get sortNameAscending;

  /// No description provided for @sortNameDescending.
  ///
  /// In vi, this message translates to:
  /// **'Z–A'**
  String get sortNameDescending;

  /// No description provided for @sortAscending.
  ///
  /// In vi, this message translates to:
  /// **'Tăng dần'**
  String get sortAscending;

  /// No description provided for @sortDescending.
  ///
  /// In vi, this message translates to:
  /// **'Giảm dần'**
  String get sortDescending;

  /// No description provided for @sortDirection.
  ///
  /// In vi, this message translates to:
  /// **'Thứ tự'**
  String get sortDirection;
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
