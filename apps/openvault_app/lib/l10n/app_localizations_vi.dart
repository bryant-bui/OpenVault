// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appName => 'OpenVault';

  @override
  String get tabHome => 'Trang chủ';

  @override
  String get tabVaultPlus => 'Vault+';

  @override
  String get tabItems => 'Kho';

  @override
  String get quickLock => 'Khóa kho';

  @override
  String get quickGenerator => 'Tạo mật khẩu';

  @override
  String get quickQrScanner => 'Quét mã QR 2FA';

  @override
  String get quickSettings => 'Cài đặt';

  @override
  String get newItem => 'Thêm mục mới';

  @override
  String get searchPlaceholder => 'Tìm kiếm trong kho...';

  @override
  String get unlockVault => 'Mở khóa kho';

  @override
  String get masterPassword => 'Mật khẩu chính';

  @override
  String get fingerprintUnlock => 'Mở khóa bằng Vân tay';

  @override
  String get recoveryKey => 'Khóa Khôi Phục';

  @override
  String get tourSkip => 'Bỏ qua';

  @override
  String get tourBack => 'Trước';

  @override
  String get tourNext => 'Tiếp theo';

  @override
  String get tourDone => 'Hoàn tất';

  @override
  String tourStepOf(int current, int total) {
    return 'Bước $current/$total';
  }

  @override
  String get flipCard => 'Lật thẻ';

  @override
  String get walletStack => 'Xếp thẻ';

  @override
  String get listView => 'Danh sách';

  @override
  String get copyCode => 'Sao chép mã';

  @override
  String get copied => 'Đã sao chép';

  @override
  String get securityScore => 'Điểm bảo mật';

  @override
  String get watchtower => 'Watchtower';

  @override
  String get homeGreeting => 'Kho mật khẩu của bạn đang an toàn';

  @override
  String get vaultEmptyTitle => 'Chưa có mục nào';

  @override
  String get vaultEmptySubtitle =>
      'Chạm nút + để lưu tài khoản, thẻ hoặc giấy tờ đầu tiên.';

  @override
  String get vaultPlusBannerTitle => 'Két sắt Vault+ Tách Biệt';

  @override
  String get vaultPlusBannerSubtitle =>
      'Kiến trúc SafeKey 64-byte bảo vệ bằng Passphrase & Sinh trắc học.';

  @override
  String get accentBlueRoyal => 'Blue Royal';

  @override
  String get accentIndigo => 'Indigo';

  @override
  String get accentEmerald => 'Ngọc lục bảo';

  @override
  String get accentAmber => 'Hổ phách';

  @override
  String get accentCoral => 'Hồng san hô';

  @override
  String get accentGraphite => 'Graphite';

  @override
  String get onboardingGetStarted => 'Bắt đầu ngay';

  @override
  String get onboardingSignIn => 'Tôi đã có tài khoản';

  @override
  String get onboardingZeroKnowledgeTitle => 'Chỉ bạn mở được kho của mình';

  @override
  String get onboardingZeroKnowledgeBody =>
      'Mật khẩu, thẻ và khóa của bạn được bảo vệ ngay trên thiết bị trước khi đồng bộ.';

  @override
  String get onboardingTwoFaTitle => 'Tích hợp 2FA & Passkey';

  @override
  String get onboardingTwoFaBody =>
      'Lấy mã TOTP chỉ với 1 chạm và đăng nhập không mật khẩu bằng Passkey.';

  @override
  String get onboardingVaultPlusTitle => 'Két tài liệu Vault+ Riêng biệt';

  @override
  String get onboardingVaultPlusBody =>
      'Lưu trữ hộ chiếu, PDF và ảnh riêng tư với SafeKey tách biệt hoàn toàn.';

  @override
  String get onboardingRecoveryTitle => 'Bộ Khôi Phục Thống Nhất';

  @override
  String get onboardingRecoveryBody =>
      'Một khóa OVRK duy nhất bảo vệ cả Kho chính và Vault+ để không bao giờ mất dữ liệu.';

  @override
  String get authServerUrl => 'Địa chỉ Máy chủ Self-Hosted';

  @override
  String get authEmail => 'Địa chỉ Email';

  @override
  String get authSignInTitle => 'Đăng nhập OpenVault';

  @override
  String get authRegisterTitle => 'Tạo tài khoản';

  @override
  String get authSwitchToRegister => 'Tạo tài khoản mới';

  @override
  String get authSwitchToLogin => 'Đã có tài khoản? Đăng nhập';

  @override
  String get authForgotPassword => 'Quên Mật khẩu chính?';

  @override
  String get authRecoveryTitle => 'Khôi phục Không Biết Trước';

  @override
  String get authRecoveryHint =>
      'Nhập Khóa Khôi Phục Thống Nhất (OVRK-...) để đặt lại mật khẩu mà không mất dữ liệu đã mã hóa.';

  @override
  String get authNewMasterPassword => 'Mật khẩu chính mới';

  @override
  String get authRecoverSubmit => 'Khôi phục & Bọc lại khóa';

  @override
  String get authRecoveryKitSavedTitle => 'Lưu ngay Bộ Khôi Phục Thống Nhất';

  @override
  String get authRecoveryKitSavedBody =>
      'Lưu khóa OVRK ngoại tuyến. Máy chủ không thể tự đặt lại Mật khẩu chính cho bạn.';

  @override
  String get homeFavorites => 'Yêu thích & Mã 2FA 1 chạm';

  @override
  String get homeQuickTiles => 'Danh mục nhanh';

  @override
  String get homeCustomize => 'Tùy chỉnh Trang chủ';

  @override
  String get homeSyncBadge => 'Đang đồng bộ an toàn';

  @override
  String clipboardClearIn(String label, int seconds) {
    return 'Tự xóa $label sau ${seconds}s';
  }

  @override
  String get clipboardClearNow => 'Xóa ngay';

  @override
  String get searchRecent => 'Tìm kiếm gần đây';

  @override
  String searchResultsCount(int count) {
    return '$count kết quả khớp';
  }

  @override
  String get searchNoResults => 'Không tìm thấy mục nào trong kho';

  @override
  String get vaultAllTypes => 'Tất cả 16 loại mục';

  @override
  String get vaultFolders => 'Thư mục';

  @override
  String get vaultTrash => 'Thùng rác';

  @override
  String get vaultRestore => 'Khôi phục';

  @override
  String get vaultDeleteForever => 'Xóa vĩnh viễn';

  @override
  String get vaultMoveToTrash => 'Chuyển vào Thùng rác';

  @override
  String get vaultNewFolder => 'Tạo thư mục mới';

  @override
  String get vaultRenameFolder => 'Đổi tên thư mục';

  @override
  String get vaultDeleteFolder => 'Xóa thư mục';

  @override
  String get vaultDeleteFolderTitle => 'Xóa thư mục này?';

  @override
  String vaultDeleteFolderBody(String name, int count) {
    return 'Thư mục \'$name\' sẽ bị xóa. $count mục bên trong không bị xóa mà chuyển thành không thuộc thư mục.';
  }

  @override
  String homeCountFolderItems(int count, String folder) {
    return '$count mục trong $folder';
  }

  @override
  String get vaultEditItem => 'Chỉnh sửa mục';

  @override
  String get vaultSaveItem => 'Lưu';

  @override
  String get vaultCancel => 'Hủy';

  @override
  String get vaultItemName => 'Tiêu đề mục';

  @override
  String get vaultNotes => 'Ghi chú mã hóa';

  @override
  String get vaultFolder => 'Thư mục';

  @override
  String get vaultNoFolder => 'Không thuộc thư mục';

  @override
  String get vaultAllowSubdomain => 'Tự điền trên tên miền phụ';

  @override
  String get vaultAllowSubdomainHelper =>
      'Ví dụ: mục lưu cho example.com cũng tự điền trên login.example.com.';

  @override
  String get vaultWifiQrTitle => 'Mã QR chia sẻ Wi-Fi';

  @override
  String get vaultLargeType => 'Chữ phóng lớn';

  @override
  String get vaultConflictTitle => 'Có hai bản khác nhau';

  @override
  String get vaultConflictSubtitle =>
      'Một thiết bị khác vừa sửa mục này. Chọn bản bạn muốn giữ.';

  @override
  String get vaultKeepLocal => 'Giữ bản trên máy';

  @override
  String get vaultKeepServer => 'Giữ bản trên máy chủ';

  @override
  String get totpHubTitle => 'Xác thực 2FA (TOTP)';

  @override
  String get totpScanQrLink => 'Gắn mã QR vừa quét';

  @override
  String get totpManualUri => 'Dán liên kết otpauth:// hoặc Secret';

  @override
  String get totpMatchAccount => 'Chọn tài khoản để gắn 2FA';

  @override
  String get totpCreateNewLogin => 'Tạo mục Đăng nhập mới với 2FA';

  @override
  String get watchtowerWeak => 'Mật khẩu yếu';

  @override
  String get homeAlertWeakShort => 'Mật khẩu yếu';

  @override
  String get homeAlertReusedShort => 'Mật khẩu trùng';

  @override
  String get homeAlertBreachedShort => 'Mật khẩu rò rỉ';

  @override
  String get homeAlertEnable2FaShort => 'Bật xác thực';

  @override
  String get homeAlertPasskeyShort => 'Thêm Passkey';

  @override
  String get homeAlertPhishingShort => 'Giả mạo web';

  @override
  String get homeZeroIssues => '0 Vấn đề';

  @override
  String get homeIssueUnit => 'Vấn đề';

  @override
  String get homeToFixUnit => 'cần xử lý';

  @override
  String get watchtowerReused => 'Dùng lại mật khẩu';

  @override
  String get watchtowerBreached => 'Rò rỉ HIBP';

  @override
  String get watchtowerMissing2Fa => 'Thiếu bảo mật 2FA';

  @override
  String get watchtowerFixNow => 'Khắc phục';

  @override
  String get watchtowerAllClear =>
      'Không phát hiện lỗ hổng mật khẩu nghiêm trọng!';

  @override
  String get generatorPassphraseTab => 'Cụm từ EFF';

  @override
  String get generatorPasswordTab => 'Mật khẩu ngẫu nhiên';

  @override
  String get generatorWordsCount => 'Số từ';

  @override
  String get generatorLength => 'Độ dài';

  @override
  String get generatorRegenerate => 'Tạo lại';

  @override
  String get generatorUsePassword => 'Dùng mật khẩu này';

  @override
  String get vaultPlusSetupTitle => 'Thiết lập Két Vault+';

  @override
  String get vaultPlusPassphraseLabel =>
      'Passphrase Vault+ (tối thiểu 8 ký tự, khuyến nghị >=20)';

  @override
  String get vaultPlusPassphraseHint =>
      'Dùng Passphrase mạnh + Sinh trắc học, tuyệt đối không dùng PIN trên di động.';

  @override
  String get vaultPlusUnlockButton => 'Mở khóa Vault+';

  @override
  String get vaultPlusCaptureCamera => 'Chụp tài liệu';

  @override
  String get vaultPlusAddPhoto => 'Mã hóa Ảnh';

  @override
  String get vaultPlusAddPdf => 'Mã hóa PDF';

  @override
  String get vaultPlusQuickNote => 'Ghi chú';

  @override
  String get vaultPlusFilterAll => 'Tất cả';

  @override
  String get vaultPlusFilterDocs => 'Tài liệu';

  @override
  String get vaultPlusFilterPhotos => 'Hình ảnh';

  @override
  String get vaultPlusFilterNotes => 'Ghi chú';

  @override
  String get settingsTitle => 'Cài đặt';

  @override
  String get settingsGeneral => 'Giao diện';

  @override
  String get settingsSecurity => 'Bảo mật & Sinh trắc học';

  @override
  String get settingsAutofill => 'Tự động điền & Chống lừa đảo';

  @override
  String get settingsBackup => 'Sao lưu & Nhập (OVBK)';

  @override
  String get settingsDevices => 'Thiết bị & Phiên đăng nhập';

  @override
  String get settingsSync => 'Đồng bộ & Xung đột';

  @override
  String get settingsRecovery => 'Bộ Khôi Phục Thống Nhất';

  @override
  String get settingsAbout => 'Thông tin & Quyền riêng tư';

  @override
  String get settingsSignOut => 'Đăng xuất';

  @override
  String get settingsReplayTour => 'Xem lại Hướng dẫn Tương tác';

  @override
  String get settingsDynamicBackground => 'Nền 3D động';

  @override
  String get settingsBgDotWave => 'Sóng chấm 3D';

  @override
  String get settingsBgCleanGrid => 'Lưới tối giản';

  @override
  String get settingsAppIcon => 'Biểu tượng Ứng dụng';

  @override
  String get settingsNeverSaveDomains => 'Tên miền Không bao giờ lưu';

  @override
  String get settingsAntiPhishingToggle =>
      'Cảnh báo tên miền giả mạo (Typosquatting)';

  @override
  String get settingsExportBackup => 'Xuất bản sao lưu mã hóa OVBK';

  @override
  String get settingsImportBitwarden => 'Nhập file JSON Bitwarden';

  @override
  String get autofillAndroidAutofill => 'Tự động điền Android';

  @override
  String get autofillAutofillBlocked => 'Đã chặn tự động điền';

  @override
  String get autofillBiometricAuthenticationFailed =>
      'Xác thực sinh trắc học không thành công.';

  @override
  String get autofillBiometricUnlockIsNotEnabledInSettings =>
      'Mở khóa sinh trắc học chưa được bật trong Cài đặt.';

  @override
  String get autofillCloseStaySafe => 'Đóng & Giữ an toàn';

  @override
  String get autofillCurrentPage => 'Trang đang mở';

  @override
  String get autofillEndToEndEncryptedBeforeSync =>
      'Được bảo vệ trước khi đồng bộ';

  @override
  String get autofillFillFailed =>
      'Chưa điền được tài khoản này. Chạm lại vào ô nhập rồi chọn gợi ý.';

  @override
  String get autofillFolder => 'Thư mục lưu trữ';

  @override
  String get autofillHidePassword => 'Ẩn mật khẩu';

  @override
  String get autofillIncorrectMasterPassword =>
      'Mật khẩu chính không chính xác.';

  @override
  String get autofillKeyProtectionInOpenVault => 'Bảo vệ khóa trong OpenVault';

  @override
  String autofillMatchingItems(int count) {
    return '$count mục khớp';
  }

  @override
  String get autofillNeverSave => 'Không bao giờ lưu';

  @override
  String get autofillNewItem => 'Mục mới';

  @override
  String get autofillNewPassword => 'Tạo mật khẩu mới';

  @override
  String get autofillNoFolder => 'Không có thư mục';

  @override
  String get autofillNoSavedLoginsMatchThisAppOrDomain =>
      'Chưa có thông tin đăng nhập khớp với trang này.';

  @override
  String get autofillNoSavedPasskeysInYourVaultYet =>
      'Chưa có Passkey nào trong kho.';

  @override
  String get autofillNotNow => 'Không phải lúc này';

  @override
  String get autofillOpenCredentialManagerSettings =>
      'Mở Cài đặt Credential Manager';

  @override
  String get autofillOpenOpenVault => 'Mở kho OpenVault';

  @override
  String get autofillOpenVaultAndroid14Provider =>
      'OpenVault · Trình cung cấp Android 14+';

  @override
  String get autofillOpenVaultAutofill => 'OpenVault · Tự động điền';

  @override
  String get autofillOpenVaultAutofill2 => 'Tự động điền OpenVault';

  @override
  String get autofillOpenVaultHasBlockedPasswordAndPasskeyAutofill =>
      'OpenVault đã khóa điền mật khẩu và Passkey trên trang này.';

  @override
  String get autofillOpenVaultMasterPassword => 'Mật khẩu chính OpenVault';

  @override
  String get autofillOpenVaultSuggestions => 'Gợi ý từ OpenVault';

  @override
  String get autofillOpenVaultToInspect => 'Mở kho để tự kiểm tra';

  @override
  String get autofillPasskeyPromptsAreRenderedByAndroidCredential =>
      'Hộp thoại xác thực Passkey do hệ điều hành Android Credential Manager vẽ. Khóa riêng tư được lưu mã hóa đầu cuối trong OpenVault.';

  @override
  String get autofillPassword => 'Mật khẩu';

  @override
  String get autofillPleaseEnterBothDomainAndPassword =>
      'Vui lòng nhập tên miền và mật khẩu.';

  @override
  String get autofillSaveNewPassword => 'Lưu mật khẩu mới';

  @override
  String get autofillSaveToOpenVault => 'Lưu vào OpenVault';

  @override
  String get autofillSaveToOpenVault2 => 'Lưu vào OpenVault?';

  @override
  String get autofillSavedDomain => 'Tên miền đã lưu';

  @override
  String get autofillSavedDomainNotIdentified =>
      'Chưa xác định tên miền đã lưu';

  @override
  String get autofillSavedPasskeys => 'Passkey đã lưu';

  @override
  String get autofillSecurityWarning => 'Cảnh báo bảo mật';

  @override
  String get autofillShowPassword => 'Hiện mật khẩu';

  @override
  String get autofillSignInWithPasskey => 'Đăng nhập bằng Passkey';

  @override
  String get autofillSiteApp => 'Trang web / Ứng dụng';

  @override
  String get autofillSuspicious => 'Đáng ngờ';

  @override
  String get autofillSuspiciousDomainAutofillBlocked =>
      'Tên miền lạ — Ngăn tự động điền';

  @override
  String autofillSuspiciousDomainLooksLikeAutofillSuggestions(
    String domain,
    String spoofedFrom,
  ) {
    return 'Tên miền lạ ($domain) gần giống $spoofedFrom — đã chặn gợi ý tự động điền.';
  }

  @override
  String get autofillSystemCredentialManagerSettingsCouldNotBe =>
      'Không thể mở Trình quản lý thông tin xác thực hệ thống trên thiết bị này. Vào Cài đặt Android → Mật khẩu, khóa truy cập & tài khoản để chọn OpenVault.';

  @override
  String get autofillSystemSetup => 'Cài đặt hệ thống';

  @override
  String get autofillTheCurrentPageLooksLikeALookalikeAnd =>
      'Trang đang mở có dấu hiệu giả mạo và không khớp với tên miền đã lưu trong OpenVault.';

  @override
  String get autofillTrusted => 'An toàn';

  @override
  String get autofillUnableToUnlockVault => 'Không thể mở khóa kho.';

  @override
  String get autofillUnlockToAutofill => 'Mở khóa để tự động điền';

  @override
  String get autofillUnlockVault => 'Mở khóa để xem Passkey';

  @override
  String get autofillUnverified => 'Chưa xác minh';

  @override
  String get autofillUnverifiedDomain => 'Tên miền không xác định';

  @override
  String get autofillUpdate => 'Cập nhật';

  @override
  String get autofillUpdateInOpenVault => 'Cập nhật trong OpenVault';

  @override
  String get autofillUsername => 'Tài khoản';

  @override
  String get autofillVaultIsLockedUnlockToViewAutofillSuggestions =>
      'Kho đang khóa — hãy mở khóa để xem gợi ý tự động điền.';

  @override
  String get autofillVaultIsLockedUnlockToViewSavedPasskeys =>
      'Kho đang khóa — mở khóa để xem Passkey đã lưu.';

  @override
  String get autofillViewWarning => 'Xem cảnh báo bảo mật';

  @override
  String get settings15Min => '15 phút';

  @override
  String get settings15Sec => '15 giây';

  @override
  String get settings1AndroidSettingsPasswordsPasskeysAccounts =>
      '1. Cài đặt Android -> Mật khẩu, khóa truy cập & tài khoản -> Chọn OpenVault.\n2. Chrome -> Cài đặt -> Dịch vụ tự động điền -> Tự động điền bằng dịch vụ khác.';

  @override
  String get settings1Min => '1 phút';

  @override
  String get settings256Bit => '256-bit';

  @override
  String get settings2Min => '2 phút';

  @override
  String get settings30Days => '30 ngày';

  @override
  String get settings30Min => '30 phút';

  @override
  String get settings30Sec => '30 giây';

  @override
  String get settings3DFloatingWave => 'Sóng hạt nổi 3D';

  @override
  String get settings5Min => '5 phút';

  @override
  String get settings60Days => '60 ngày';

  @override
  String get settings64MiB3Iterations => '64 MiB · 3 lượt';

  @override
  String get settings6Months => '6 tháng';

  @override
  String get settingsAbout2 => 'Giới thiệu';

  @override
  String get settingsAccentColor => 'Màu nhấn chủ đạo';

  @override
  String get settingsAccount => 'Thông tin tài khoản';

  @override
  String get settingsAccountSecurity => 'Tài khoản & Bảo mật';

  @override
  String get settingsAdvanced => 'Nâng cao';

  @override
  String get settingsAlertImmediatelyWhenWatchtowerDetectsExposure =>
      'Báo ngay khi Watchtower phát hiện lộ';

  @override
  String get settingsAllAppearanceSecurityAndNotification =>
      'Tất cả tùy chọn giao diện, bảo mật và thông báo sẽ về mặc định. Dữ liệu kho vẫn giữ nguyên.';

  @override
  String get settingsAllWatchtowerPasswordAndStrengthChecksRun100 =>
      'Mọi kiểm tra mật khẩu và độ mạnh Watchtower đều chạy 100% cục bộ trên thiết bị của bạn.';

  @override
  String get settingsAllowScreenshots => 'Cho phép chụp màn hình';

  @override
  String settingsAndroid14CredentialManagerSavedPasskeys(int passkeyCount) {
    return 'Android 14+ Credential Manager · $passkeyCount passkey đã lưu';
  }

  @override
  String get settingsAntiPhishingProtection =>
      'Cảnh báo giả mạo (Anti-Phishing)';

  @override
  String get settingsAppIcon2 => 'Biểu tượng';

  @override
  String get settingsAppIconChangeFailed =>
      'Chưa đổi được biểu tượng. Thử lại sau nhé.';

  @override
  String get settingsAppearance => 'Chủ đề';

  @override
  String settingsAutoClearSensitiveDataAfterS(int seconds) {
    return 'Tự xóa dữ liệu nhạy cảm sau ${seconds}s';
  }

  @override
  String get settingsAutoLock => 'Tự động khóa';

  @override
  String get settingsAutoLockTimeout => 'Khóa khi thoát';

  @override
  String get settingsAutofillPasskey => 'Tự động điền';

  @override
  String get settingsAutofillSetup => 'Thiết lập Tự động điền';

  @override
  String get settingsBackgroundPattern => 'Họa tiết nền';

  @override
  String get settingsBgTheme => 'Chủ đề nền';

  @override
  String get settingsBackupImportExport => 'Sao lưu & Khôi phục';

  @override
  String get settingsBackupPassword => 'Mật khẩu sao lưu (≥ 8 ký tự)';

  @override
  String get settingsBackupPassword8Chars => 'Mật khẩu mã hóa (≥ 8 ký tự)';

  @override
  String get settingsBackupPasswordMustBeAtLeast8Characters =>
      'Mật khẩu sao lưu cần tối thiểu 8 ký tự.';

  @override
  String get settingsBasicInfo => 'Thông tin cơ bản';

  @override
  String get settingsBiometricUnlock => 'Mở khóa sinh trắc học';

  @override
  String get settingsBiometrics => 'Sinh trắc học';

  @override
  String get settingsBuiltByOpenVaultCommunity =>
      'Phát triển bởi cộng đồng OpenVault';

  @override
  String get settingsCacheCleared => 'Đã dọn bộ nhớ đệm.';

  @override
  String get settingsCardsDocuments => 'Thẻ & Giấy tờ tùy thân';

  @override
  String get settingsChangeMasterPassword => 'Đổi mật khẩu chính';

  @override
  String get settingsClear => 'Dọn dẹp';

  @override
  String get settingsClearAfter => 'Xóa sau';

  @override
  String get settingsClearClipboard => 'Xóa bộ nhớ tạm';

  @override
  String get settingsClearImageCacheAndRecentSearchHistory =>
      'Xóa bộ nhớ đệm ảnh và lịch sử tìm kiếm';

  @override
  String get settingsClearInMemoryCache => 'Dọn bộ nhớ đệm';

  @override
  String get settingsClipboard => 'Bộ nhớ tạm';

  @override
  String get settingsClipboardNotification => 'Thông báo bộ nhớ tạm';

  @override
  String get settingsClose => 'Đóng';

  @override
  String get settingsCloudSync => 'Đồng bộ đám mây';

  @override
  String get settingsConfirm => 'Xác nhận';

  @override
  String get settingsConfirmMasterPassword => 'Xác nhận mật khẩu chính';

  @override
  String get settingsConfirmNewPassword => 'Xác nhận mật khẩu mới';

  @override
  String get settingsConfirmationPasswordDoesNotMatch =>
      'Mật khẩu xác nhận không khớp.';

  @override
  String settingsCopied(String fileName) {
    return 'Đã sao chép $fileName';
  }

  @override
  String get settingsCopied2 => 'Đã chép';

  @override
  String get settingsCopy => 'Sao chép';

  @override
  String get settingsCreateEncryptedBackup => 'Tạo bản sao lưu mã hóa';

  @override
  String get settingsCreateEncryptedBackup2 => 'Tạo bản sao lưu mã hóa';

  @override
  String get settingsCreatedOVBKV1EncryptedBackup =>
      'Đã tạo bản sao lưu mã hóa OVBK v1.';

  @override
  String get settingsCryptoStorage => 'Mã hóa & Bộ nhớ';

  @override
  String get settingsCurrentPassword => 'Mật khẩu hiện tại';

  @override
  String get settingsDataSystem => 'Dữ liệu & Hệ thống';

  @override
  String get settingsDark => 'Tối';

  @override
  String get settingsDefault => 'Mặc định';

  @override
  String get settingsDelete => 'Xóa';

  @override
  String get settingsDeleteBackup => 'Xóa bản sao lưu?';

  @override
  String get settingsDevices2 => 'Thiết bị';

  @override
  String get settingsDisplayName => 'Tên hiển thị';

  @override
  String get settingsDisplayQuietHours => 'Hiển thị & Thời gian';

  @override
  String get settingsEditDisplayName => 'Đổi tên hiển thị';

  @override
  String get settingsEn => 'vi';

  @override
  String get settingsEnableChromeAutofillUsingAnotherServiceIfUsing =>
      'Bật Chrome Autofill using another service nếu dùng Chrome';

  @override
  String get settingsEnableNotifications => 'Cho phép thông báo';

  @override
  String get settingsEndToEndEncryption => 'Mã hóa đầu cuối';

  @override
  String get settingsEnterAValidDomainEGExampleCom =>
      'Nhập tên miền hợp lệ (ví dụ: example.com) chưa có trong danh sách.';

  @override
  String get settingsExpiryReminders => 'Nhắc nhở hết hạn';

  @override
  String get settingsExportOVBK => 'Xuất OVBK';

  @override
  String get settingsExportVault => 'Xuất kho mật khẩu';

  @override
  String get settingsFetchFaviconsForSavedLoginItems =>
      'Tải favicon cho các mục đăng nhập đã lưu';

  @override
  String get settingsGenerateNewKey => 'Tạo khóa mới';

  @override
  String get settingsGenerateNewRecoveryKey => 'Tạo khóa khôi phục mới?';

  @override
  String get settingsGotIt => 'Đã hiểu';

  @override
  String get settingsGrid => 'Lưới';

  @override
  String get settingsGuides => 'Hướng dẫn';

  @override
  String get settingsHapticFeedback => 'Phản hồi xúc giác';

  @override
  String get settingsHide => 'Ẩn';

  @override
  String get settingsHideSensitiveDetails => 'Ẩn nội dung nhạy cảm';

  @override
  String get settingsImmediately => 'Ngay lập tức';

  @override
  String get settingsImportExport => 'Nhập & Xuất dữ liệu';

  @override
  String get settingsImportFailed => 'Không thể nhập dữ liệu.';

  @override
  String get settingsImportFromOtherApps => 'Nhập từ ứng dụng khác';

  @override
  String get settingsImportRestore => 'Nhập & Khôi phục dữ liệu';

  @override
  String settingsImportedItemsIntoVault(int importedCount) {
    return 'Đã nhập $importedCount mục vào kho.';
  }

  @override
  String get settingsInMemoryDecryptionKeysWillBeWipedYou =>
      'Kho sẽ khóa lại. Bạn cần Mật khẩu chính để mở lại.';

  @override
  String get settingsIncorrectMasterPassword => 'Mật khẩu chính không đúng.';

  @override
  String get settingsInteractiveDotGrid => 'Lưới chấm hắt sáng';

  @override
  String get settingsItems => 'mục';

  @override
  String get settingsJSONOvbkPayload => 'Nội dung JSON / .ovbk';

  @override
  String get settingsKeepOffToProtectSecretsFromScreenshots =>
      'Nên tắt để tránh lộ ảnh chụp màn hình và ảnh thu nhỏ.';

  @override
  String get settingsLanguage => 'Ngôn ngữ';

  @override
  String get settingsLanguageApp => 'Ngôn ngữ & Trải nghiệm';

  @override
  String get settingsLight => 'Sáng';

  @override
  String get settingsLiveCountdownInTheStatusBar =>
      'Đếm ngược trực tiếp trên thanh trạng thái';

  @override
  String get settingsLockVaultNow => 'Khóa kho ngay';

  @override
  String get settingsMasterPassword => 'Mật khẩu chính';

  @override
  String get settingsMasterPasswordUpdated => 'Đã cập nhật mật khẩu chính.';

  @override
  String get settingsMasterPasswordsDecryptionKeysAndVaultRecords =>
      'Mọi mật khẩu chính, khóa giải mã và dữ liệu kho đều được mã hóa trên thiết bị trước khi rời máy.';

  @override
  String get settingsMinimal => 'Tối giản';

  @override
  String get settingsMissing2FAAlerts => 'Cảnh báo xác thực 2 bước';

  @override
  String get settingsMonthly => 'Hàng tháng';

  @override
  String get settingsNeverSaveDomains2 => 'Danh sách \"Không bao giờ lưu\"';

  @override
  String get settingsNewPassword => 'Mật khẩu mới';

  @override
  String get settingsNewPasswordMustBeAtLeast8Characters =>
      'Mật khẩu mới cần tối thiểu 8 ký tự.';

  @override
  String get settingsNoActiveDevicesRecorded =>
      'Chưa có thiết bị nào được ghi nhận.';

  @override
  String get settingsNoBackupsExportedInThisSessionYet =>
      'Chưa có bản sao lưu nào trên máy này. Tạo bản sao lưu mã hoá ở trên, danh sách sẽ hiện tại đây.';

  @override
  String get settingsNoExcludedDomains => 'Chưa có tên miền loại trừ.';

  @override
  String get settingsNoRecoveryKeyHasBeenGeneratedInThis =>
      'Chưa có khóa khôi phục nào được tạo trên phiên này.';

  @override
  String get settingsNotSet => 'Chưa có';

  @override
  String get settingsNotSignedIn => 'Chưa đăng nhập';

  @override
  String get settingsNotificationsPaused => 'Đã tạm tắt thông báo';

  @override
  String get settingsNotify3DaysBeforePermanentPurge =>
      'Báo trước 3 ngày khi sắp xóa vĩnh viễn';

  @override
  String get settingsNotifyOnNewDeviceLoginOrSyncSession =>
      'Khi có phiên truy cập hoặc đồng bộ mới';

  @override
  String get settingsOVBKV1EncryptedJSON => 'JSON mã hóa OVBK v1';

  @override
  String get settingsOVBKV1FormatPasswordProtected =>
      'Định dạng OVBK v1 · Bảo vệ mật khẩu sao lưu';

  @override
  String get settingsOff => 'Đang tắt';

  @override
  String get settingsOff2 => 'Tắt';

  @override
  String get settingsOfflineBackup => 'Sao lưu ngoại tuyến';

  @override
  String get settingsOn => 'Đang bật';

  @override
  String get settingsOnlyYourCurrentDeviceSessionWillRemainActive =>
      'Chỉ phiên trên thiết bị hiện tại được giữ lại.';

  @override
  String get settingsOpenSettings => 'Mở Cài đặt';

  @override
  String get settingsOpenSourceLicenses => 'Ghi nhận & Giấy phép mở';

  @override
  String get settingsOpenVaultAutofillsUsernamesPasswordsAnd2FA =>
      'OpenVault tự động điền tên đăng nhập, mật khẩu và mã 2FA mượt mà trên mọi ứng dụng Android và Chrome.';

  @override
  String settingsOpenVaultForAndroid(String version) {
    return 'OpenVault cho Android $version';
  }

  @override
  String get settingsPasskeyProvider => 'Trình cung cấp Passkey';

  @override
  String get settingsPassportsDriverLicensesPaymentCards =>
      'Passport, GPLX, thẻ thanh toán';

  @override
  String get settingsPasswordBreachAlerts => 'Rò rỉ mật khẩu';

  @override
  String get settingsPauseAlertsFrom22000700 => 'Tạm dừng từ 22:00 – 07:00';

  @override
  String get settingsPeriodicCheckup => 'Kiểm tra định kỳ';

  @override
  String get settingsPleaseEnterYourMasterPassword =>
      'Vui lòng nhập Mật khẩu chính.';

  @override
  String get settingsPleasePasteJSONOVBKBackupContent =>
      'Vui lòng dán nội dung JSON / OVBK.';

  @override
  String get settingsPrivacy => 'Quyền riêng tư';

  @override
  String get settingsQuietHours => 'Giờ yên tĩnh';

  @override
  String get settingsReEncryptLocallyWithArgon2id =>
      'Mã hóa lại cục bộ bằng Argon2id';

  @override
  String get settingsRecentlyDeletedItems => 'Mục đã xóa gần đây';

  @override
  String get settingsRecoveryKey => 'Khóa khôi phục';

  @override
  String get settingsRedactAccountNamesOnTheLockScreen =>
      'Che tên tài khoản trên màn hình khóa';

  @override
  String get settingsRegenerate => 'Tạo khóa mới';

  @override
  String get settingsRemindBeforeExpiry => 'Nhắc trước hạn';

  @override
  String get settingsRemindersNotifications => 'Thông báo';

  @override
  String get settingsReplayQuickTour => 'Xem lại hướng dẫn nhanh';

  @override
  String get settingsReplayWelcomeOnboarding => 'Xem lại hướng dẫn chào mừng';

  @override
  String get settingsReset => 'Đặt lại';

  @override
  String get settingsResetAllSettings => 'Đặt lại cài đặt mặc định?';

  @override
  String get settingsResetSettingsToDefaults => 'Đặt lại cài đặt mặc định';

  @override
  String get settingsResets9StepMobile4StepVaultTours =>
      'Đặt lại hướng dẫn 9 bước Mobile & 4 bước Vault+';

  @override
  String get settingsRestoreFromOvbkBackup => 'Khôi phục từ tệp .ovbk';

  @override
  String get settingsReusedPasswordAlerts => 'Cảnh báo mật khẩu trùng';

  @override
  String get settingsReveal => 'Hiện';

  @override
  String get settingsRevoke => 'Thu hồi';

  @override
  String get settingsRevokeAll => 'Thu hồi tất cả';

  @override
  String get settingsRevokeDevice => 'Thu hồi thiết bị?';

  @override
  String get settingsRevokeCurrentDevice => 'Thu hồi thiết bị này?';

  @override
  String get settingsRevokeCurrentDeviceMessage =>
      'Thiết bị này sẽ bị đăng xuất ngay. Bạn cần đăng nhập lại để tiếp tục.';

  @override
  String get settingsSaveMobileData => 'Tiết kiệm dữ liệu di động';

  @override
  String get settingsSavedItems => 'Mục đã lưu';

  @override
  String get settingsSecurity2 => 'Bảo mật';

  @override
  String get settingsSecurityAlerts => 'Cảnh báo bảo mật';

  @override
  String get settingsSecurityExpiryRemindersActive =>
      'Đang bật cảnh báo & nhắc hạn';

  @override
  String get settingsSecurityKeys => 'Bảo mật & Riêng tư';

  @override
  String get settingsSelectOpenVaultInAndroidPasswordsPasskeys =>
      'Chọn OpenVault trong Android Passwords, passkeys & accounts';

  @override
  String get settingsSessionExportsNotSavedToDisk =>
      'Bản sao lưu phiên này (chưa lưu ra tệp)';

  @override
  String get settingsSettingsResetToDefaults =>
      'Đã khôi phục cài đặt mặc định.';

  @override
  String get settingsShowWebsiteIcons => 'Hiển thị biểu tượng web';

  @override
  String get settingsSignInToSyncYourVault => 'Đăng nhập để đồng bộ kho';

  @override
  String get settingsSignOut2 => 'Đăng xuất tài khoản?';

  @override
  String get settingsSignOutAllOtherDevices =>
      'Đăng xuất khỏi tất cả thiết bị khác';

  @override
  String get settingsSignOutOfAllOtherDevices =>
      'Đăng xuất khỏi tất cả thiết bị khác?';

  @override
  String get settingsSignedInDevices => 'Thiết bị đã đăng nhập';

  @override
  String get settingsSignedInDevices2 => 'Thiết bị đã đăng nhập';

  @override
  String get settingsStartScreen => 'Màn hình khởi đầu';

  @override
  String get settingsStaticWaveOrGridPattern => 'Họa tiết sóng hoặc lưới tĩnh';

  @override
  String get settingsSubtleVibrationOnCopyOrUnlock =>
      'Rung nhẹ khi sao chép hoặc mở khóa';

  @override
  String get settingsSystemMode => 'Hệ thống';

  @override
  String get settingsSync2 => 'Đồng bộ';

  @override
  String get settingsSyncConflicts => 'Xung đột đồng bộ';

  @override
  String get settingsSyncServer => 'Máy chủ đồng bộ';

  @override
  String get settingsTapOpenSettingsBelow => 'Chạm Mở Cài đặt ở bên dưới';

  @override
  String get settingsTermsPrivacy => 'Điều khoản & Chính sách';

  @override
  String get settingsThemeColors => 'Giao diện & Màu sắc';

  @override
  String get settingsThisDeviceActive => 'Thiết bị này · Đang hoạt động';

  @override
  String get settingsUnableToChangePassword => 'Không thể đổi mật khẩu.';

  @override
  String get settingsUnableToGenerateRecoveryKey =>
      'Không thể tạo khóa khôi phục.';

  @override
  String get settingsUnlock => 'Mở khóa';

  @override
  String get settingsUnlockWithFingerprintOrFace =>
      'Mở khóa bằng vân tay hoặc khuôn mặt';

  @override
  String get settingsUnrecognizedSignIns => 'Thiết bị lạ đăng nhập';

  @override
  String get settingsUpdateMasterPassword => 'Cập nhật mật khẩu chính';

  @override
  String get settingsUseThisKeyToRecoverYourVaultIf =>
      'Dùng khóa này để mở lại kho nếu bạn quên mật khẩu chính. Không chia sẻ cho bất kỳ ai.';

  @override
  String get settingsVault => 'Kho lưu trữ';

  @override
  String get settingsVerify => 'Xác nhận';

  @override
  String get settingsVerifyAutofillService => 'Kiểm tra Dịch vụ Tự động điền';

  @override
  String get settingsVerifyMasterPassword => 'Xác minh Mật khẩu chính';

  @override
  String get settingsWarnOnLookalikeDomainsBeforeAutofilling =>
      'Cảnh báo tên miền tương tự trước khi tự động điền';

  @override
  String get settingsWave => 'Sóng';

  @override
  String get settingsWeakPasswordAlerts => 'Cảnh báo mật khẩu yếu';

  @override
  String get settingsWeekly => 'Hàng tuần';

  @override
  String get settingsWiFiOnlySync => 'Chỉ đồng bộ qua Wi-Fi';

  @override
  String get settingsYourPreviousRecoveryKeyWillNoLongerWork =>
      'Khóa khôi phục cũ sẽ không còn hiệu lực.';

  @override
  String get settingsYourVaultIsReEncryptedLocallyWithArgon2id =>
      'Kho dữ liệu sẽ được mã hóa lại cục bộ bằng Argon2id trước khi đồng bộ.';

  @override
  String get settingsZeroKnowledgePolicy => 'Chính sách Zero-Knowledge';

  @override
  String get tourAddEncryptedDocuments => 'Thêm tài liệu mã hóa';

  @override
  String get tourAutoLockLockNow => 'Tự khóa phiên & Khóa ngay';

  @override
  String get tourCaptureIDsAndPassportsStraightIntoEncryptedRAM =>
      'Chụp giấy tờ, tự nhận diện góc. Ảnh chỉ ở bộ nhớ tạm.';

  @override
  String get tourContextFilters => 'Bộ lọc ngữ cảnh';

  @override
  String get tourCustomizeQuickView => 'Tùy chỉnh & Xem nhanh';

  @override
  String get tourFavorites1Tap2FA => 'Yêu Thích & 2FA 1 chạm';

  @override
  String get tourFilterDocumentsByIDPassportOrFinanceOr =>
      'Lọc tài liệu, đổi xem Lưới hoặc Danh sách.';

  @override
  String get tourFilterGridListToggle => 'Lọc & Đổi Lưới / Danh sách';

  @override
  String get tourFoldersAddNewItem => 'Thư mục & Thêm mục mới';

  @override
  String get tourGroupItemsIntoFoldersWithCreateOrTap =>
      'Tab Kho: gom mục theo thư mục, chạm + thêm mới.';

  @override
  String get tourItemsVaultVaultSafe => 'Kho Items & Két sắt Vault+';

  @override
  String get tourQuicklyCopyPinnedAccountsAnd2FACodesRight =>
      'Sao chép nhanh tài khoản đã ghim và mã 2FA.';

  @override
  String get tourQuicklyFilterAccountsByWorkPersonalFinanceOr =>
      'Lọc theo Công việc, Cá nhân, Tài chính hoặc Thư mục.';

  @override
  String get tourRAMOnlyPrivateCamera => 'Chụp tài liệu';

  @override
  String get tourSafetyScoreWatchtower => 'Điểm an toàn & Watchtower';

  @override
  String get tourSearchSwipeRight => 'Tìm kiếm nhanh';

  @override
  String get tourSwipeLeftForAccountAutofill => 'Avatar, Cài đặt & Khóa nhanh';

  @override
  String get tourSwipeLeftToOpenYourProfileEnableAutofill =>
      'Chạm avatar mở Cài đặt. Vuốt phải để khóa nhanh.';

  @override
  String get tourSwipeRightOrTapTheSearchBarTo =>
      'Chạm để tìm kiếm. Khóa: tạo mật khẩu. QR: quét 2FA.';

  @override
  String get tourSwitchQuicklyBetweenTheRegularItemVaultAnd =>
      'Chuyển giữa Kho và két tài liệu Vault+.';

  @override
  String get tourTapCustomizeToPinFrequentGroupsSwipeThe =>
      'Sắp xếp, ẩn/hiện widget Trang chủ tại đây.';

  @override
  String get tourTapOrHoldForQuickMenu => 'Nút + thêm mới';

  @override
  String get tourTapToAddANewItemHoldFor =>
      'Chạm + chọn loại thêm nhanh. Vault+: thêm tài liệu.';

  @override
  String get tourTapToCaptureWithTheRAMCameraPick =>
      'Chạm + để thêm ảnh, PDF hoặc ghi chú.';

  @override
  String get tourTapToCheckWeakOrReusedPasswordsAnd =>
      'Chạm biểu đồ xem điểm; chạm cảnh báo mở Watchtower.';

  @override
  String get tourVaultLocksAgainWhenTheCountdownEndsTap =>
      'Vault+ tự khóa theo hẹn giờ. Chạm khóa để khóa ngay.';

  @override
  String get itemAddField => 'Thêm thông tin';

  @override
  String get itemAddNewField => 'Thêm trường mới';

  @override
  String get itemAddress => 'Địa chỉ';

  @override
  String get itemAddressLabel => 'Địa chỉ giao hàng & Hóa đơn';

  @override
  String get itemAutofillBadge => 'Tự động điền';

  @override
  String get itemAvatarImageLoadFailed => 'Không tải được ảnh, thử lại sau.';

  @override
  String get itemAvatarImageTooLarge => 'Ảnh quá lớn, hãy chọn ảnh nhỏ hơn.';

  @override
  String get itemAvatarLoading => 'Đang tải…';

  @override
  String get itemAvatarQuickColors => 'Màu nền nhanh';

  @override
  String get itemAvatarQuickIcons => 'Biểu tượng nhanh';

  @override
  String get itemAvatarTitle => 'Ảnh đại diện';

  @override
  String get itemAvatarUpload => 'Tải ảnh';

  @override
  String get itemAvatarUsingUploaded =>
      'Đang dùng ảnh đã tải lên. Chọn màu/biểu tượng để thay ảnh, hoặc bấm thùng rác để về mặc định.';

  @override
  String get itemBadgeBank => 'Ngân hàng';

  @override
  String get itemBadgeCrypto => 'Ví crypto';

  @override
  String get itemBadgeEncrypted => 'Mã hóa';

  @override
  String get itemBadgeIdentity => 'Danh tính';

  @override
  String get itemBadgeLogin => 'Đăng nhập';

  @override
  String get itemBadgeMedical => 'Y tế';

  @override
  String get itemBadgeMember => 'Thành viên';

  @override
  String get itemBadgeServer => 'Máy chủ';

  @override
  String get itemBadgeSoftware => 'Phần mềm';

  @override
  String get itemBarcodeFastScan => 'Mã vạch quét nhanh';

  @override
  String get itemBarcodeFormat => 'Định dạng mã';

  @override
  String get itemBarcodePresentAtScanner => 'Đưa vào máy quét tại quầy';

  @override
  String get itemCardCvv => 'Mã CVV';

  @override
  String get itemCardExpiry => 'Hết hạn';

  @override
  String get itemCardNumber => 'Số thẻ';

  @override
  String get itemCardPin => 'Mã PIN thẻ';

  @override
  String get itemCardholder => 'Chủ thẻ';

  @override
  String get itemCardholderName => 'Chủ thẻ';

  @override
  String get itemCategory => 'Phân loại';

  @override
  String get itemChooseFieldType => 'Chọn loại thông tin';

  @override
  String get itemCompanyTitle => 'Công ty · Chức danh';

  @override
  String get itemCopiedAutoClear => 'Đã sao chép · tự xóa sau 30s';

  @override
  String get itemCopy => 'Sao chép';

  @override
  String get itemCountry => 'Quốc gia';

  @override
  String get itemCreated => 'Tạo lúc';

  @override
  String get itemDateOfBirth => 'Ngày sinh';

  @override
  String get itemDelete => 'Xóa';

  @override
  String itemDeleteFieldBody(String label) {
    return 'Trường \"$label\" sẽ bị xóa khỏi mục này khi bạn lưu.';
  }

  @override
  String get itemDeleteFieldTitle => 'Xóa trường này?';

  @override
  String get itemDetailTitle => 'Chi Tiết';

  @override
  String get itemEditing => 'Đang sửa';

  @override
  String get itemEncryptedContent => 'Nội dung mã hóa';

  @override
  String get itemExpiryMonthYear => 'Tháng/Năm';

  @override
  String get itemExtraProtection => 'Bảo vệ thêm';

  @override
  String get itemHintTitle => 'Nhập tên mục';

  @override
  String get itemHintUsername => 'Tên đăng nhập hoặc email';

  @override
  String get itemHintPassword => 'Nhập mật khẩu';

  @override
  String get itemHintTotp => 'Khóa bí mật hoặc otpauth://...';

  @override
  String get itemHintWebsite => 'https://example.com';

  @override
  String get itemHintAndroidApp => 'com.example.app';

  @override
  String get itemHintNotes => 'Viết ghi chú...';

  @override
  String get itemHintValue => 'Nhập thông tin...';

  @override
  String get itemHintSecret => 'Nhập giá trị bí mật...';

  @override
  String get itemHintCardNumber => '1234 5678 9012 3456';

  @override
  String get itemFieldLabelHint => 'Tên trường';

  @override
  String get itemFieldValueHint => 'Nhập giá trị...';

  @override
  String get itemFirstName => 'Tên';

  @override
  String get itemFullName => 'Họ và tên';

  @override
  String get itemGender => 'Giới tính';

  @override
  String get itemHide => 'Ẩn';

  @override
  String get itemHideContent => 'Ẩn nội dung';

  @override
  String get itemLastName => 'Họ';

  @override
  String itemLastUpdated(String value) {
    return 'Cập nhật lần cuối: $value';
  }

  @override
  String itemLicenseClass(String cls) {
    return 'Hạng $cls';
  }

  @override
  String get itemMonth => 'Tháng';

  @override
  String get itemMoveToTrash => 'Xóa vào thùng rác';

  @override
  String get itemMoveToTrashBody => 'Mục này sẽ chuyển vào thùng rác.';

  @override
  String get itemMoveToTrashTitle => 'Xóa vào thùng rác?';

  @override
  String get itemMovedToTrash => 'Đã chuyển vào thùng rác';

  @override
  String get itemUndo => 'Hoàn tác';

  @override
  String get itemNewAccount => 'Thêm tài khoản';

  @override
  String get itemNewApiCredential => 'Thêm API Credential';

  @override
  String get itemNewCryptoWallet => 'Thêm ví crypto';

  @override
  String get itemNewDriverLicense => 'Thêm bằng lái xe';

  @override
  String get itemNewIdCard => 'Thêm ID Card';

  @override
  String get itemNewIdentity => 'Thêm danh tính';

  @override
  String get itemNewLogin => 'Thêm đăng nhập';

  @override
  String get itemNewMedicalRecord => 'Thêm hồ sơ y tế';

  @override
  String get itemNewMembershipCard => 'Thêm thẻ hội viên';

  @override
  String get itemNewPassport => 'Thêm hộ chiếu';

  @override
  String get itemNewPaymentCard => 'Tạo thẻ thanh toán';

  @override
  String get itemNewSecureNote => 'Thêm ghi chú';

  @override
  String get itemNewServer => 'Thêm máy chủ';

  @override
  String get itemNewSoftwareLicense => 'Thêm mã phần mềm';

  @override
  String get itemNewSshKey => 'Thêm SSH Key';

  @override
  String get itemNewWifiNetwork => 'Thêm mạng Wi-Fi';

  @override
  String get itemNo => 'Không';

  @override
  String get itemNoCodesYet => 'Chưa có mã';

  @override
  String get itemNoUpdateInfo => 'Chưa có thông tin cập nhật';

  @override
  String get itemNoteContent => 'Nội dung ghi chú';

  @override
  String get itemPassword => 'Mật khẩu';

  @override
  String get itemPasswordStrengthFair => 'Trung bình';

  @override
  String get itemPasswordStrengthStrong => 'Xuất sắc';

  @override
  String get itemPasswordStrengthWeak => 'Yếu';

  @override
  String get itemPasteCodes => 'Dán mã';

  @override
  String get itemPhone => 'Số điện thoại';

  @override
  String get itemPickerDeveloperSection => 'Kỹ thuật & Mạng';

  @override
  String get itemPickerDocumentsSection => 'Giấy tờ & Hồ sơ';

  @override
  String get itemPickerFinanceSection => 'Tài chính & Thành viên';

  @override
  String get itemPickerLoginSection => 'Đăng nhập';

  @override
  String get itemPickerNoMatches => 'Không tìm thấy loại mục phù hợp';

  @override
  String get itemPickerSearchHint => 'Tìm loại mục...';

  @override
  String get itemPickerSubtitle => 'Bạn muốn thêm loại thông tin nào?';

  @override
  String get itemPrimaryEmail => 'Email chính';

  @override
  String get itemQuickConnectCommand => 'Lệnh kết nối nhanh';

  @override
  String get itemRecoveryCodes => 'Mã khôi phục';

  @override
  String itemRecoveryCodesActive(int remaining, int total) {
    return '$remaining/$total mã còn hiệu lực';
  }

  @override
  String get itemRecoveryPhrase => 'Cụm từ khôi phục';

  @override
  String get itemRevealContent => 'Hiện nội dung';

  @override
  String get itemSeedPhrase => 'Cụm từ khôi phục';

  @override
  String itemSeedWordCount(int count) {
    return '$count từ bí mật (BIP-39)';
  }

  @override
  String get itemSelectFolder => 'Chọn thư mục';

  @override
  String get itemShippingBillingAddress => 'Địa chỉ giao hàng & Hóa đơn';

  @override
  String get itemShow => 'Hiện';

  @override
  String get itemStatusActive => 'Đang kích hoạt';

  @override
  String get itemStatusExpired => 'Hết hạn';

  @override
  String get itemStatusPinned => 'Ghim';

  @override
  String get itemStatusValid => 'Còn hạn';

  @override
  String get itemTotpGenerateFailed => 'Không tạo được mã 2FA từ khóa đã lưu';

  @override
  String get itemTotpLabel => 'Mã xác thực một lần (2FA)';

  @override
  String get itemUnfiled => 'Chưa phân loại';

  @override
  String get itemUpdated => 'Cập nhật';

  @override
  String get itemUsername => 'Tên đăng nhập';

  @override
  String get itemWalletType => 'Loại ví';

  @override
  String get itemWebsite => 'Trang web';

  @override
  String get itemAndroidApp => 'Ứng dụng Android';

  @override
  String get itemAndroidAppHint =>
      'Tên gói của app để tự động điền, ví dụ com.facebook.katana. Nhiều app cách nhau bằng dấu phẩy.';

  @override
  String get itemAndroidAppInvalid =>
      'Tên gói ứng dụng chưa đúng. Ví dụ đúng: com.facebook.katana';

  @override
  String autofillNoMatchForApp(String packageName) {
    return 'Chưa có mục nào gắn với app này ($packageName). Mở mục đăng nhập, bấm Sửa và nhập tên gói này vào ô Ứng dụng Android.';
  }

  @override
  String itemWifiQrScanHint(String ssid) {
    return 'Quét để kết nối $ssid không cần nhập mật khẩu';
  }

  @override
  String get itemYear => 'Năm';

  @override
  String get itemYes => 'Có';

  @override
  String get favoritesLogins => 'Đăng nhập';

  @override
  String get favoritesCards => 'Thẻ';

  @override
  String get favoritesTitle => 'Yêu Thích';

  @override
  String favoritesCountItems(int count) {
    return '$count mục';
  }

  @override
  String get favoritesPriorityPinsShownOnHome =>
      'Ghim ưu tiên · Hiển thị trên trang chủ';

  @override
  String get favoritesSearchFavorites => 'Tìm trong mục yêu thích...';

  @override
  String get favoritesNoFavoritesYet => 'Chưa có mục yêu thích';

  @override
  String get favoritesStarAnItemToPin =>
      'Đánh dấu sao một mục để ghim tại đây và trên Trang chủ.';

  @override
  String get favoritesTryAnotherKeywordOrFilter =>
      'Thử từ khóa hoặc bộ lọc khác.';

  @override
  String get favoritesPinnedOnHome => 'Ghim trên Trang chủ';

  @override
  String favoritesCountTop(int count) {
    return '$count mục đầu';
  }

  @override
  String get favoritesOtherFavorites => 'Yêu thích khác';

  @override
  String get favoritesCardBadge => 'Thẻ';

  @override
  String get walletDeleteThisCard => 'Xoá thẻ này?';

  @override
  String walletWillBeMovedToTrash(String name) {
    return '\"$name\" sẽ được đưa vào thùng rác.';
  }

  @override
  String get walletCancel => 'Huỷ';

  @override
  String get walletDelete => 'Xoá';

  @override
  String walletNameDeleted(String name) {
    return 'Đã xoá $name';
  }

  @override
  String get walletCouldNotDeleteTryAgain => 'Chưa xoá được, thử lại sau';

  @override
  String walletLabelCopied(String label) {
    return 'Đã sao chép $label';
  }

  @override
  String get walletPaymentCard => 'Thẻ thanh toán';

  @override
  String get walletCardNumber => 'Số thẻ';

  @override
  String get walletExpires => 'Hết hạn';

  @override
  String get walletBankAccount => 'Tài khoản ngân hàng';

  @override
  String get walletAccountNo => 'Số tài khoản';

  @override
  String get walletCryptoWallet => 'Ví tiền mã hóa';

  @override
  String get walletWalletAddress => 'Địa chỉ ví';

  @override
  String get walletMembershipCard => 'Thẻ hội viên';

  @override
  String get walletMemberID => 'Mã hội viên';

  @override
  String walletNameCardDetails(String name) {
    return '$name · Chi tiết thẻ';
  }

  @override
  String walletNameAccount(String name) {
    return '$name · Tài khoản';
  }

  @override
  String walletNameRecoveryPhrase(String name) {
    return '$name · Cụm từ khôi phục';
  }

  @override
  String walletNameScanCode(String name) {
    return '$name · Quét mã';
  }

  @override
  String get walletTapCardToFlip => 'Chạm thẻ để lật lại';

  @override
  String get walletDetails => 'Chi tiết';

  @override
  String get walletNoMemberIDSaved => 'Chưa có mã hội viên';

  @override
  String get walletNoRecoveryPhraseSaved => 'Chưa lưu cụm từ khôi phục';

  @override
  String get walletCardHolder => 'Chủ thẻ';

  @override
  String get walletAccountHolder => 'Chủ TK';

  @override
  String get walletCardNumberShort => 'Số thẻ';

  @override
  String get walletAccountNumberShort => 'Số TK';

  @override
  String get walletExpiryShort => 'Hết hạn';

  @override
  String get walletBranch => 'Chi nhánh';

  @override
  String get homeOverview => 'Tổng quan';

  @override
  String get homeWork => 'Công việc';

  @override
  String get homePersonal => 'Cá nhân';

  @override
  String get homeFinance => 'Tài chính';

  @override
  String get homeTabAlerts => 'Cần xử lý';

  @override
  String get homeExcellent => 'Rất tốt';

  @override
  String get homeScoreStrong => 'Xuất sắc';

  @override
  String get homeFair => 'Khá';

  @override
  String get homeWeak => 'Cần tăng';

  @override
  String get homeNoDataYet => 'Chưa có dữ liệu';

  @override
  String homeCountItemsProtected(int count) {
    return '$count mục đang được bảo vệ';
  }

  @override
  String get homeSecurityScore => 'Điểm an toàn';

  @override
  String get homeActionNeeded => 'Cần xử lý';

  @override
  String homeWeakAndReused(int weakPlusReused) {
    return '$weakPlusReused Yếu & Trùng';
  }

  @override
  String get homeAuthReady => 'Xác thực';

  @override
  String get homeSearchPasswordsTwoFa => 'Tìm mật khẩu, 2FA...';

  @override
  String homeCountWorkItems(int count) {
    return '$count mục Công việc';
  }

  @override
  String get homeWorkSecurity => 'An toàn công việc';

  @override
  String get homeTeamAuth => 'Xác thực nhóm';

  @override
  String get homeSearchSSHAPIKeyGitHub => 'Tìm SSH, API Key, GitHub...';

  @override
  String homeCountPersonalItems(int count) {
    return '$count mục Cá nhân';
  }

  @override
  String get homePersonalSecurity => 'An toàn cá nhân';

  @override
  String get homeReview => 'Kiểm tra';

  @override
  String homeWeakCountWeak(int weakCount) {
    return '$weakCount Mật khẩu yếu';
  }

  @override
  String get homeSearchGmailWiFiDocs => 'Tìm Gmail, Wi-Fi, giấy tờ...';

  @override
  String homeCountFinanceItems(int count) {
    return '$count mục Tài chính';
  }

  @override
  String get homeFinanceProtection => 'Bảo mật tài chính';

  @override
  String get homeSearchBankCardsWallets => 'Tìm thẻ ngân hàng, ví...';

  @override
  String homeAlertsToResolveHighPriority(int totalIssues) {
    return '$totalIssues cảnh báo cần xử lý ngay · Ưu tiên cao';
  }

  @override
  String get homeActionItems => 'Mục cần xử lý';

  @override
  String get homeAlerts => 'cảnh báo';

  @override
  String get homeAllClear => 'An toàn';

  @override
  String get homeActionNeededBadge => 'Cần hành động';

  @override
  String homeWeakCountAccounts(int weakCount) {
    return '$weakCount Tài khoản';
  }

  @override
  String get homeReused => 'Trùng lặp';

  @override
  String homeReusedCountAccounts(int reusedCount) {
    return '$reusedCount Tài khoản';
  }

  @override
  String get homeSearchWeakReusedOrBreached =>
      'Tìm mục yếu, trùng hoặc rò rỉ...';

  @override
  String get homeFixPasswords => 'Đổi mật khẩu';

  @override
  String get homeNoLoginAccountsYet => 'Chưa có tài khoản đăng nhập';

  @override
  String get homeStrong => 'Mạnh';

  @override
  String get homeStrongPasswords => 'Mật khẩu mạnh';

  @override
  String get homeUnique => 'Không trùng';

  @override
  String get homeUniquePasswords => 'Không trùng lặp';

  @override
  String get homeNotBreached => 'Chưa rò rỉ';

  @override
  String get homeTwoFaEnabled => 'Có 2FA';

  @override
  String get homePasskeyEnabled => 'Có Passkey';

  @override
  String get homeAllClearWave => 'Đạt hết';

  @override
  String homeIssuesToFix(int issues) {
    return '$issues cần xử lý';
  }

  @override
  String homeLabelHealthyTotalAccounts(String label, int healthy, int total) {
    return '$label · $healthy/$total tài khoản';
  }

  @override
  String get homeGeneratedPassword => 'Mật khẩu tạo nhanh';

  @override
  String get homeGeneral => 'Chung';

  @override
  String get homeEnvironment => 'Môi trường';

  @override
  String get homeCardholder => 'Chủ thẻ';

  @override
  String get homeAccount => 'Tài khoản';

  @override
  String get homeSecretKey => 'Khóa bí mật';

  @override
  String get homeCardNumber => 'Số thẻ';

  @override
  String get homePassword => 'Mật khẩu';

  @override
  String get homeUpdated => 'Mới sửa';

  @override
  String get homeCopiedCheck => 'Đã chép ✓';

  @override
  String get homeCopy => 'Sao chép';

  @override
  String get homeViewDetails => 'Xem chi tiết';

  @override
  String get homeNoUpdateTime => 'Chưa có thời gian cập nhật';

  @override
  String homeDayMonthHourMinuteUpdated(
    int day,
    int month,
    String hour,
    String minute,
  ) {
    return 'Cập nhật · $day/$month $hour:$minute';
  }

  @override
  String get homeScanning => 'Đang quét...';

  @override
  String get homeCheckedCheck => 'Đã kiểm tra ✓';

  @override
  String get homeDisabled => 'Chưa bật';

  @override
  String get homeSecurityVault => 'Kho bảo mật';

  @override
  String get homeTapTheChartForDetails => 'Chạm biểu đồ để xem chi tiết';

  @override
  String get homeChartTotalScore => 'Tổng điểm';

  @override
  String get homeChartNeedsAction => 'Vấn đề';

  @override
  String get homeChartPeriodWeek => 'Tuần';

  @override
  String get homeChartPeriodMonth => 'Tháng';

  @override
  String get homeChartPeriodQuarter => 'Quý';

  @override
  String get homeChartPeriodYear => 'Năm';

  @override
  String homeChartWeekLabel(int week, int year) {
    return 'Tuần $week/$year';
  }

  @override
  String homeChartQuarterLabel(int quarter, int year) {
    return 'Quý $quarter/$year';
  }

  @override
  String homeChartYearLabel(int year) {
    return 'Năm $year';
  }

  @override
  String homeChartMonthYear(int month, int year) {
    return 'Tháng $month/$year';
  }

  @override
  String homeChartScoreIssues(String score, int issues) {
    return 'Tổng điểm $score · $issues vấn đề cần xử lý';
  }

  @override
  String get homeChartHistoryStartsThisMonth => 'Lịch sử bắt đầu từ tháng này';

  @override
  String homeChartMonthLabel(int month, int year) {
    return 'Tháng $month/$year';
  }

  @override
  String homeChartYearTimeline(int year) {
    return 'Điểm an toàn theo tháng · $year';
  }

  @override
  String get homeBack => 'Quay lại';

  @override
  String get homeSwipe => 'Vuốt thêm';

  @override
  String get homeViewAll => 'Xem tất cả';

  @override
  String get homeNoTwoFaYet => 'Chưa có mã 2FA';

  @override
  String get homeCopied => 'Đã chép';

  @override
  String get homePIN => 'Mã PIN';

  @override
  String get homeNew => 'Đổi ngay';

  @override
  String get homeQuickGen => 'Tạo nhanh';

  @override
  String get home6DigitRandom => '6 số ngẫu nhiên';

  @override
  String get homeRandom => 'Ngẫu nhiên';

  @override
  String get homeFrequentlyUsed => 'Thường dùng';

  @override
  String get homeNoFrequentItemsYet => 'Chưa có mục thường dùng';

  @override
  String get homeRecentActivity => 'Mới tạo & Cập nhật';

  @override
  String get homeCustomizeTitle => 'Tùy biến giao diện Home';

  @override
  String get homeCollapse => 'Thu gọn';

  @override
  String get homeExpand => 'Mở rộng';

  @override
  String customizeWaveChartAndAlerts(int alertsCount) {
    return 'Biểu đồ sóng & $alertsCount mục cần xử lý';
  }

  @override
  String get customizeSearchAndQRScan => 'Tìm kiếm & Quét QR';

  @override
  String get customizeFindLoginsTwoFaAndKeys => 'Tìm mật khẩu, 2FA & tạo khóa';

  @override
  String get customizeFavorites => 'Yêu thích';

  @override
  String customizeFavCountPinnedAccounts(int favCount) {
    return '$favCount tài khoản ghim vuốt ngang';
  }

  @override
  String get customizeLiveTwoFaCode => 'Mã 2FA trực tiếp';

  @override
  String get customizeLiveTOTPCountdownAnd1 =>
      'Đếm ngược TOTP & sao chép 1 chạm';

  @override
  String get customizeQuickGenerator => 'Tạo nhanh mật khẩu';

  @override
  String get customizeGenerateAndCopyRightOn => 'Sinh & sao chép ngay tại đây';

  @override
  String get customizeRecentlyCreatedAndEditedItems =>
      'Hoạt động thay đổi gần đây';

  @override
  String get customizeFrequent => 'Thường dùng';

  @override
  String get customizeQuickAccessItemsFromYour =>
      'Mục truy cập nhanh trong kho';

  @override
  String get customizeHomeTitle => 'Tùy chỉnh trang chủ';

  @override
  String get customizeToggleAndReorderWidgets => 'Bật/tắt & sắp xếp widget';

  @override
  String get customizeChooseVisibleCardsAndReorder =>
      'Chọn thẻ hiển thị và đổi thứ tự trên Trang chủ.';

  @override
  String customizeEnabledCountTotalOn(int enabledCount, int total) {
    return '$enabledCount / $total bật';
  }

  @override
  String get customizeResetToDefaults => 'Khôi phục mặc định';

  @override
  String get searchSearchPasswordsTwoFaCardsNotes =>
      'Tìm mật khẩu, 2FA, thẻ, ghi chú...';

  @override
  String get searchClearHistory => 'Xóa lịch sử';

  @override
  String get searchNoRecentSearches => 'Chưa có lịch sử tìm kiếm gần đây.';

  @override
  String get searchBrowseByCategory => 'Tìm nhanh theo loại mục';

  @override
  String get searchTwoFaCodes => 'Mã 2FA';

  @override
  String searchCountCodes(int count) {
    return '$count mã';
  }

  @override
  String get searchBanks => 'Ngân hàng';

  @override
  String searchCountAccounts(int count) {
    return '$count tài khoản';
  }

  @override
  String searchCountCards(int count) {
    return '$count thẻ';
  }

  @override
  String get searchCrypto => 'Ví Crypto';

  @override
  String searchCountWallets(int count) {
    return '$count ví';
  }

  @override
  String get searchLocked => 'Đã khóa';

  @override
  String searchCountDocs(int count) {
    return '$count tài liệu';
  }

  @override
  String get searchSmartSuggestions => 'Gợi ý thông minh';

  @override
  String get searchWeakAndReusedPasswords => 'Mật khẩu yếu & trùng lặp';

  @override
  String get searchNothingToReview => 'Không có mục cần kiểm tra';

  @override
  String searchItemsToReview(int totalIssues) {
    return '$totalIssues mục cần kiểm tra ngay';
  }

  @override
  String get searchFrequentAndFavorites => 'Mục hay truy cập & Yêu thích';

  @override
  String searchCountPinnedItems(int count) {
    return '$count tài khoản đã ghim';
  }

  @override
  String searchTotalQueryResultsFor(int total, String query) {
    return '$total kết quả cho \"$query\"';
  }

  @override
  String get searchBestMatch => 'Phù hợp nhất';

  @override
  String get searchBestMatchExact => 'Khớp chính xác nhất';

  @override
  String get searchCopyPassword => 'Chép mật khẩu';

  @override
  String searchACCOUNTSAndKEYS(int count) {
    return 'TÀI KHOẢN & KHÓA ($count)';
  }

  @override
  String searchCountVAULTDOCUMENTS(int count) {
    return 'TÀI LIỆU VAULT+ ($count)';
  }

  @override
  String get searchVaultPlusEncrypted => 'Vault+ · Đã mã hóa';

  @override
  String get syncConflictTitleShort => 'Có hai bản khác nhau';

  @override
  String get syncNoPendingSyncConflicts =>
      'Không có xung đột đồng bộ nào đang chờ.';

  @override
  String get syncSimulate409Conflict => 'Mô phỏng xung đột 409';

  @override
  String get syncUnknownTime => 'Không rõ thời gian';

  @override
  String syncDayMonthYearHourMinute(
    int day,
    int month,
    int year,
    String hour,
    String minute,
  ) {
    return '$day/$month/$year · $hour:$minute';
  }

  @override
  String get syncThisItemWasModifiedOn =>
      'Mục này đã được chỉnh sửa trên 2 thiết bị khi ngoại tuyến.';

  @override
  String get syncVersionOnThisDevice => 'Bản trên thiết bị này';

  @override
  String get syncAndroidMobile => 'Android · OpenVault Mobile';

  @override
  String get syncCloudVersion => 'Bản từ Đám mây';

  @override
  String get syncCloudSync => 'Máy chủ đồng bộ';

  @override
  String get syncApplySelectedVersion => 'Áp dụng phiên bản đã chọn';

  @override
  String get syncKeepBothAs2Separate => 'Giữ cả hai thành 2 mục riêng';

  @override
  String get syncSelected => 'Đã chọn';

  @override
  String get syncSelect => 'Chọn';

  @override
  String vaultNameCopied(String name) {
    return 'Đã sao chép $name';
  }

  @override
  String get vaultFolderName => 'Tên thư mục';

  @override
  String get vaultCreate => 'Tạo';

  @override
  String get vaultVault => 'Kho lưu trữ';

  @override
  String get vault0SavedItems => '0 mục đã lưu';

  @override
  String get vaultYourVaultIsEmpty => 'Kho lưu trữ của bạn đang trống';

  @override
  String get vaultStartStoringYourFirstPasswords =>
      'Bắt đầu lưu mật khẩu, thẻ thanh toán và khóa bảo mật đầu tiên chỉ trong vài giây.';

  @override
  String get vaultAddFirstItem => 'Thêm mục đầu tiên';

  @override
  String get vaultVaultItems => 'Kho Lưu Trữ';

  @override
  String vaultEncryptedItemsAES256(int count) {
    return '$count mục trong kho';
  }

  @override
  String get vaultQuickSearchInVault => 'Tìm nhanh trong kho...';

  @override
  String get vaultPinnedCategories => 'Loại mục đã ghim';

  @override
  String get vaultCustomize => 'Tùy chỉnh';

  @override
  String get vaultAllItemTypes => 'Tất cả loại mục';

  @override
  String get vaultIdentitiesAPIsCryptoWalletsServers =>
      'Danh tính, API, Ví crypto, Máy chủ...';

  @override
  String get vaultNew => '+ Tạo mới';

  @override
  String get vaultAccountsAndPasswords => 'Tài khoản & mật khẩu';

  @override
  String get vaultCardsAndPayments => 'Thẻ & thanh toán';

  @override
  String get vaultAccountsAndBanks => 'Số tài khoản & ngân hàng';

  @override
  String get vaultNotesAndDocuments => 'Ghi chú & tài liệu';

  @override
  String get vaultPersonalDetails => 'Thông tin cá nhân';

  @override
  String get vaultWiFiNetworks => 'Mạng & mật khẩu Wi-Fi';

  @override
  String get vaultSavedItems => 'Mục đã lưu';

  @override
  String vaultCountSubtitleItems(int count, String subtitle) {
    return '$count mục · $subtitle';
  }

  @override
  String get vaultUnpin1ItemBeforeAdding =>
      'Bỏ ghim 1 mục trước khi thêm mới (tối đa 4)';

  @override
  String get vaultChooseUpTo4Items => 'Chọn tối đa 4 mục hiển thị';

  @override
  String get vaultPinned => 'Đang ghim';

  @override
  String get vaultDragARowToReorder =>
      'Kéo một hàng để đổi thứ tự · tự động lưu';

  @override
  String get vaultPrimary => 'Thẻ chính';

  @override
  String get vaultTile1 => 'Ô nhỏ 1';

  @override
  String get vaultTile2 => 'Ô nhỏ 2';

  @override
  String get vaultFullStrip => 'Dải ngang';

  @override
  String vaultCountSlotTagItems(int count, String slotTag) {
    return '$count mục · $slotTag';
  }

  @override
  String get vaultCategories => 'Danh mục';

  @override
  String get vaultUnpin1ToAdd => 'Bỏ ghim 1 mục để thêm';

  @override
  String get vaultRecentlyDeleted => 'Mục đã xóa gần đây';

  @override
  String vaultItemTypesCount(int count) {
    return '16 loại mục · $count mục';
  }

  @override
  String get vaultPopular => 'Phổ biến';

  @override
  String get vaultFinanceAndMemberships => 'Tài chính & Thành viên';

  @override
  String get vaultDocumentsAndPersonal => 'Giấy tờ & Hồ sơ';

  @override
  String get vaultDeveloperAndNetwork => 'Kỹ thuật & Mạng';

  @override
  String get vaultRestoreDeletedItemsWithin30 =>
      'Khôi phục mục đã xóa trong 30 ngày';

  @override
  String vaultCountAll(int count) {
    return 'Tất cả ($count)';
  }

  @override
  String vaultCountLogins(int count) {
    return 'Đăng nhập ($count)';
  }

  @override
  String vaultAPIAndKey(int count) {
    return 'API & Key ($count)';
  }

  @override
  String vaultCountServers(int count) {
    return 'Máy chủ ($count)';
  }

  @override
  String get vaultEndToEndAES256 => 'Được bảo vệ an toàn';

  @override
  String get vaultNoMatchingItemsInFolder => 'Chưa có mục nào phù hợp';

  @override
  String get vaultQuickAccess => 'Truy cập nhanh';

  @override
  String get vaultMoreInFolder => 'Tài khoản & Hạ tầng';

  @override
  String get vaultCardNumbersExpiryAndCVV => 'Số thẻ, hạn dùng & mã CVV';

  @override
  String get vaultAccountNumbersSWIFTAndBranch =>
      'Số tài khoản, SWIFT & chi nhánh';

  @override
  String get vaultWalletAddressesAndRecoveryPhrases =>
      'Địa chỉ ví & cụm từ khôi phục';

  @override
  String get vaultMemberIDsAndFastScan => 'Mã hội viên & mã vạch quét nhanh';

  @override
  String get vaultPassportsAndTravelDocuments =>
      'Hộ chiếu & thông tin xuất nhập cảnh';

  @override
  String get vaultNationalIDAndIdentityCards =>
      'Căn cước công dân & giấy tờ định danh';

  @override
  String get vaultNationalAndInternationalLicenses =>
      'Giấy phép lái xe quốc gia & quốc tế';

  @override
  String get vaultHealthInsuranceBloodTypeAnd =>
      'Bảo hiểm y tế, nhóm máu & liên hệ khẩn cấp';

  @override
  String get vaultRecoveryKeysSafeCodesAnd =>
      'Mã khôi phục, khóa két & văn bản riêng tư';

  @override
  String get vaultAddressAndContactAutofillProfiles =>
      'Hồ sơ tự động điền địa chỉ & liên hệ';

  @override
  String get vaultSoftwareLicenseKeysAndSubscriptions =>
      'License key bản quyền & gói đăng ký';

  @override
  String get vaultPublicKeysPrivateKeysAnd =>
      'Khóa công khai, khóa bí mật & fingerprint';

  @override
  String get vaultSecretTokensWebhookSecretsAnd =>
      'Secret token, webhook secret & OAuth key';

  @override
  String get vaultIPsSSHPortsRootCredentials =>
      'IP, cổng SSH, tài khoản root & cơ sở dữ liệu';

  @override
  String get vaultSSIDsPasswordsAndQRSharing =>
      'Tên mạng SSID, mật khẩu & mã QR chia sẻ';

  @override
  String get vaultSavedPassports => 'Hồ sơ đang lưu';

  @override
  String get vaultIdentityCards => 'Thẻ định danh';

  @override
  String get vaultAvailableLicenses => 'Giấy phép hiện có';

  @override
  String get vaultHealthRecords => 'Hồ sơ sức khỏe';

  @override
  String get vaultAllNotes => 'Tất cả ghi chú';

  @override
  String get vaultAutofillProfiles => 'Hồ sơ tự động điền';

  @override
  String get vaultActiveLicenses => 'Bản quyền đang dùng';

  @override
  String get vaultAuthenticationKeys => 'Khóa xác thực';

  @override
  String get vaultTokensAndAPIKeys => 'Token & API Key';

  @override
  String get vaultServerInfrastructure => 'Hạ tầng máy chủ';

  @override
  String get vaultSavedNetworks => 'Điểm phát đã lưu';

  @override
  String get vaultChecking => 'Thanh toán';

  @override
  String get vaultSavings => 'Tiết kiệm';

  @override
  String get vaultValid => 'Còn hiệu lực';

  @override
  String get vaultExpiring => 'Sắp hết hạn';

  @override
  String get vaultChipID => 'CCCD gắn chip';

  @override
  String get vaultClassB2 => 'Hạng B2';

  @override
  String get vaultInsurance => 'Bảo hiểm';

  @override
  String get vaultRecovery => 'Mã khôi phục';

  @override
  String get vaultDeveloper => 'Lập trình';

  @override
  String get vaultUtilitiesAndDesign => 'Tiện ích & Thiết kế';

  @override
  String get vaultInfraAndGit => 'Hạ tầng & Git';

  @override
  String get vaultOffice => 'Văn phòng';

  @override
  String get vaultHome => 'Nhà riêng';

  @override
  String vaultNoItemsYet(String kindLabel) {
    return 'Chưa có mục $kindLabel';
  }

  @override
  String get vaultAddItem => 'Thêm mục mới';

  @override
  String get vaultAutomaticRenewalReminder6Months =>
      'Nhắc gia hạn tự động trước 6 tháng khi hộ chiếu sắp hết hiệu lực.';

  @override
  String vaultCountExpiring(int count) {
    return 'Sắp hết hạn ($count)';
  }

  @override
  String vaultCountDeveloper(int count) {
    return 'Kỹ thuật ($count)';
  }

  @override
  String vaultCountFinance(int count) {
    return 'Tài chính ($count)';
  }

  @override
  String get vaultTrashRecentlyDeleted => 'Đã xóa gần đây';

  @override
  String get vaultPermanentlyPurgedAfter30Days =>
      'Tự động xóa vĩnh viễn sau 30 ngày';

  @override
  String get vaultEmptyTrashTitle => 'Dọn sạch thùng rác?';

  @override
  String vaultAllItemsInTrashWill(int count) {
    return 'Tất cả $count mục trong thùng rác sẽ bị xóa vĩnh viễn và không thể khôi phục.';
  }

  @override
  String get vaultEmptyTrashAction => 'Xóa tất cả';

  @override
  String get vaultTrashEmptied => 'Đã dọn sạch thùng rác';

  @override
  String get vaultPendingRestore => 'Chờ khôi phục';

  @override
  String get vaultNoDeletedItems => 'Không có mục nào đã xóa';

  @override
  String get vaultDeletedItemsRemainSafelyHere =>
      'Mọi mục đã xóa sẽ được giữ an toàn tại đây trong 30 ngày trước khi hủy vĩnh viễn.';

  @override
  String get vaultDeleted => 'Đã xóa';

  @override
  String vaultDaysDLeft(int days) {
    return 'Còn $days ngày';
  }

  @override
  String get vaultDeleteItemPermanently => 'Xóa vĩnh viễn mục này?';

  @override
  String vaultWillBePermanentlyDeletedAnd(String name) {
    return 'Mục \"$name\" sẽ bị xóa vĩnh viễn và không thể khôi phục.';
  }

  @override
  String get vaultDeleteForeverConfirm => 'Xóa vĩnh viễn';

  @override
  String get vaultRestoredItemsReturnToTheir =>
      'Khi khôi phục, mục sẽ trở lại đúng thư mục ban đầu và đồng bộ ngay trên các thiết bị của bạn.';

  @override
  String get generator6Digits => '6 số';

  @override
  String get generatorADVANCEDRULES => 'QUY TẮC NÂNG CAO';

  @override
  String get generatorAvoidAa11InARow => 'Tránh aa, 11, ## liên tiếp';

  @override
  String get generatorAvoidAmbiguousCharacters => 'Tránh ký tự dễ nhầm';

  @override
  String get generatorCHARACTERSETS => 'THÀNH PHẦN KÝ TỰ';

  @override
  String get generatorCapitalizeWords => 'Viết hoa chữ cái đầu';

  @override
  String generatorChars(int outputLength) {
    return '$outputLength ký tự';
  }

  @override
  String get generatorCopyUsePassword => 'Sao chép & Dùng mật khẩu';

  @override
  String generatorDigits(int pinLength) {
    return '$pinLength số';
  }

  @override
  String get generatorDigits2 => 'Chữ số';

  @override
  String get generatorEFFPassphrase => 'Cụm từ';

  @override
  String get generatorExclude0O1LI => 'Loại bỏ 0, O, 1, l, I';

  @override
  String get generatorIncludeNumber => 'Chèn kèm chữ số';

  @override
  String get generatorLENGTH => 'ĐỘ DÀI';

  @override
  String get generatorLegacySystemCompatibility => 'Tương thích hệ thống cũ';

  @override
  String get generatorLowercase => 'Chữ thường';

  @override
  String get generatorMax => 'Tối đa';

  @override
  String get generatorMemorable => 'Dễ đọc';

  @override
  String get generatorNoAdjacentDuplicates => 'Không lặp ký tự liền kề';

  @override
  String get generatorPIN => 'Mã PIN';

  @override
  String get generatorPassword => 'Mật khẩu';

  @override
  String get generatorPasswordGenerator => 'Tạo Mật Khẩu';

  @override
  String get generatorQUICKPRESETS => 'MẪU NHANH';

  @override
  String get generatorQuickDashboard => 'Bảng điều khiển nhanh';

  @override
  String get generatorRandomPassword => 'Ngẫu nhiên';

  @override
  String get generatorSpace => 'Khoảng trắng';

  @override
  String get generatorStandard => 'Chuẩn';

  @override
  String get generatorStartWithLetter => 'Bắt đầu bằng chữ cái';

  @override
  String get generatorStrong => 'Tuyệt vời';

  @override
  String get generatorSymbolCharacterSet => 'Nhóm ký tự đặc biệt';

  @override
  String get generatorSymbolPresetBasicLabel => 'Cơ bản (!@#)';

  @override
  String get generatorSymbolPresetBasicShortLabel => 'Cơ bản';

  @override
  String get generatorSymbolPresetFullLabel => '!@#\$%&*?';

  @override
  String get generatorSymbolPresetFullShortLabel => 'Đầy đủ';

  @override
  String get generatorSymbolPresetUrlSafe => 'An toàn URL';

  @override
  String get generatorSymbols => 'Ký tự';

  @override
  String get generatorUppercase => 'Chữ hoa';

  @override
  String get generatorWORDS => 'SỐ TỪ';

  @override
  String generatorWords(int words) {
    return '$words từ';
  }

  @override
  String get totp2FAAuthenticator => 'Mã Xác Thực 2FA';

  @override
  String get totp2FAQRCodeRecognized => 'Đã nhận diện mã QR 2FA';

  @override
  String get totpAlignThe2FAQRCodeInside =>
      'Căn chỉnh mã QR 2FA vào trong khung';

  @override
  String get totpAllAccounts => 'Tất cả tài khoản';

  @override
  String get totpAttachThis2FACodeToA => 'Gắn mã 2FA vào mục đăng nhập đã lưu';

  @override
  String totpAttachTo(String name) {
    return 'Gắn vào $name';
  }

  @override
  String get totpAutoMatched => 'Khớp tự động';

  @override
  String get totpBase32SecretOrOtpauthURI => 'Khóa Base32 hoặc otpauth://';

  @override
  String get totpCameraPermissionIsOffEnableIt =>
      'OpenVault chưa được cấp quyền camera. Vào Cài đặt hệ thống > Ứng dụng > OpenVault > Quyền > Camera để bật, hoặc nhập khóa thủ công bên dưới.';

  @override
  String get totpCameraUnavailableOnThisDeviceEnter =>
      'Không mở được camera trên thiết bị này. Anh nhập khóa thủ công bên dưới nhé.';

  @override
  String get totpChange => 'Đổi';

  @override
  String get totpChooseAnAccountToSaveThe =>
      'Chọn tài khoản để lưu khóa xác thực vừa quét';

  @override
  String get totpChooseAnotherLoginAccount => 'Chọn tài khoản đăng nhập khác';

  @override
  String get totpClipboardIsEmptyEnterKeyManually =>
      'Clipboard đang trống — hãy chọn Nhập thủ công';

  @override
  String totpCodes(int listItemsLength) {
    return '$listItemsLength mã';
  }

  @override
  String get totpContinueToLink => 'Tiếp tục liên kết';

  @override
  String totpCopied2FAAutoClearsIn20s(String name) {
    return 'Đã sao chép mã 2FA $name · tự xóa sau 20s';
  }

  @override
  String get totpCopy => 'Sao chép';

  @override
  String totpCreateANewItemWithThis(String issuerName) {
    return 'Tạo mới mục $issuerName và lưu sẵn khóa 2FA này';
  }

  @override
  String get totpCreateNewItem => 'Tạo mục mới';

  @override
  String get totpCreateNewLoginItem => 'Tạo mục đăng nhập mới';

  @override
  String get totpEnterSecretKeyManually => 'Nhập khóa bí mật thủ công';

  @override
  String get totpExpiresIn => 'Còn';

  @override
  String get totpHas2FAOverwrite => 'Đã có 2FA (ghi đè)';

  @override
  String get totpInvalid2FASecretOrOtpauthURI =>
      'Khóa 2FA hoặc URI không hợp lệ';

  @override
  String get totpLink2FACode => 'Liên kết mã 2FA';

  @override
  String get totpLinkingOption => 'Phương án liên kết';

  @override
  String get totpNo2FACodesYet => 'Chưa có mã xác thực 2FA';

  @override
  String get totpNo2FAYet => 'Chưa có 2FA';

  @override
  String get totpPasteURIKeyFromClipboard => 'Dán URI / Khóa từ Clipboard';

  @override
  String get totpScan2FAQRCode => 'Quét mã QR 2FA';

  @override
  String get totpSearchServiceOrEmail => 'Tìm dịch vụ hoặc email...';

  @override
  String get totpTapAnyRowToCopyIts =>
      'Chạm vào bất kỳ dòng nào để sao chép mã 2FA';

  @override
  String get totpTryAnotherKeyword => 'Thử từ khóa khác.';

  @override
  String get totpUpdateExistingAccount => 'Cập nhật tài khoản có sẵn';

  @override
  String get vaultPlus12CharsRecommended => 'Khuyến nghị 12+ ký tự';

  @override
  String get vaultPlus15MinuteCooldown => 'Tạm khóa 15 phút';

  @override
  String get vaultPlus15MinuteCooldownAfter5Wrong =>
      'Khóa 15 phút sau 5 lần thử sai liên tiếp';

  @override
  String get vaultPlus32CharacterRecoveryKey => 'Mã khôi phục 32 ký tự';

  @override
  String get vaultPlusAES256GCMLocked => 'Đang khóa';

  @override
  String get vaultPlusAES256Offline => 'Ngoại tuyến';

  @override
  String get vaultPlusAdd => 'Thêm';

  @override
  String get vaultPlusAddDocument => 'Thêm tài liệu';

  @override
  String get vaultPlusAddChooseContent => 'Chọn nội dung muốn thêm';

  @override
  String get vaultPlusCaptureDocument => 'Chụp tài liệu';

  @override
  String get vaultPlusAddPDFsGalleryPhotosRAMCamera =>
      'Thêm PDF, ảnh, chụp tài liệu hoặc ghi chú.';

  @override
  String get vaultPlusAddToVault => 'Thêm vào Vault+';

  @override
  String get vaultPlusAlignDocumentInsideFrameNeverSaved =>
      'Căn chỉnh tài liệu vào khung — không bao giờ lưu vào Thư viện ảnh';

  @override
  String get vaultPlusAllFolders => 'Tất cả thư mục';

  @override
  String get vaultPlusAtLeast12Characters => 'Tối thiểu 12 ký tự';

  @override
  String get vaultPlusAuthenticationPassphrase => 'Xác thực & Mật khẩu';

  @override
  String get vaultPlusAutoLockAfter => 'Tự động khóa sau';

  @override
  String get vaultPlusAvailableOffline => 'Đã lưu xem ngoại tuyến';

  @override
  String get vaultPlusAvailableOffline2 => 'Sẵn sàng ngoại tuyến';

  @override
  String get vaultPlusBiometricAuthenticationFailedOrUnavailable =>
      'Xác thực sinh trắc học thất bại hoặc chưa khả dụng';

  @override
  String get vaultPlusBiometricUnlock => 'Mở khóa bằng vân tay';

  @override
  String get vaultPlusBlockScreenshotsRecordingInVault =>
      'Chặn chụp & quay màn hình trong Vault+';

  @override
  String get vaultPlusBrowseSystemFilesSAF => 'Duyệt tệp hệ thống (SAF)';

  @override
  String get vaultPlusCannotBeUndone => 'Không thể hoàn tác';

  @override
  String get vaultPlusCaptureDirectlyIntoRAMNeverSaved =>
      'Chụp và lưu vào Vault+';

  @override
  String get vaultPlusCaptureToRAM => 'Chụp tài liệu';

  @override
  String get vaultPlusChangeMasterPassphrase => 'Đổi mật khẩu chính';

  @override
  String get vaultPlusChangeVaultPassphrase => 'Đổi mật khẩu Vault+';

  @override
  String get vaultPlusChooseDestinationFolder => 'Chọn thư mục đích';

  @override
  String get vaultPlusChoosePDFDocumentsOrRecords => 'Thêm tệp PDF từ thiết bị';

  @override
  String get vaultPlusChoosePhotos => 'Chọn ảnh';

  @override
  String get vaultPlusClose => 'Đóng';

  @override
  String get vaultPlusCloudOnly => 'Chỉ đám mây';

  @override
  String get vaultPlusConfirmNewPassphrase => 'Xác nhận mật khẩu mới';

  @override
  String get vaultPlusConfirmPassphrase => 'Xác nhận mật khẩu';

  @override
  String get vaultPlusContainedFilesRemainSafeInRoot =>
      'Tệp bên trong vẫn được giữ an toàn ở Thư mục gốc';

  @override
  String get vaultPlusContinue => 'Tiếp tục';

  @override
  String get vaultPlusContinueToVault => 'Tiếp tục vào Vault+';

  @override
  String get vaultPlusCooldownActive15MinLockAfter =>
      'Đang tạm khóa 15 phút sau nhiều lần nhập sai';

  @override
  String get vaultPlusCopiedRecoveryKey => 'Đã sao chép Khóa Khôi Phục';

  @override
  String get vaultPlusCopyKey => 'Sao chép khóa';

  @override
  String get vaultPlusCreateAnIndependentPassphraseForYour =>
      'Tạo mật khẩu riêng cho Vault+. Mật khẩu này tách biệt với kho chính.';

  @override
  String get vaultPlusCreateFolder => 'Tạo thư mục';

  @override
  String get vaultPlusCreateNewFolder => 'Tạo thư mục mới';

  @override
  String get vaultPlusCreateNewFolderMove => 'Tạo thư mục mới & Di chuyển';

  @override
  String get vaultPlusCreateVaultGetRecoveryKey =>
      'Tạo Vault+ & Lấy Khóa Khôi Phục';

  @override
  String get vaultPlusCreated => 'Ngày tạo';

  @override
  String get vaultPlusCurrentPassphrase => 'Mật khẩu hiện tại';

  @override
  String get vaultPlusCurrentPassphraseDoesNotMatch =>
      'Mật khẩu hiện tại không đúng';

  @override
  String get vaultPlusDangerZone => 'Vùng nguy hiểm';

  @override
  String vaultPlusDecryptedBytesInRAM(int bytesLength) {
    return 'Đã mở tài liệu ($bytesLength byte).';
  }

  @override
  String get vaultPlusDeleteFile => 'Xóa tệp';

  @override
  String get vaultPlusDeleteFolder => 'Xóa thư mục';

  @override
  String get vaultPlusDeleteForever => 'Xóa vĩnh viễn';

  @override
  String get vaultPlusDocumentDetails => 'Chi tiết tài liệu';

  @override
  String get vaultPlusDocumentTitle => 'Tên tài liệu';

  @override
  String get vaultPlusDocuments => 'tài liệu';

  @override
  String get vaultPlusDocumentsFolders => 'Tài liệu & Thư mục';

  @override
  String get vaultPlusDownload => 'Tải xuống';

  @override
  String get vaultPlusDownloadDecryptInRAMNoPlaintext => 'Mở tài liệu để xem';

  @override
  String get vaultPlusDownloadDecryptRAM => 'Mở tài liệu';

  @override
  String get vaultPlusEditingADocumentNoteDoesNot =>
      'Sửa ghi chú của tài liệu hiện chưa đồng bộ lên máy chủ trong bản này.';

  @override
  String get vaultPlusEmergencyRecoveryKey => 'Khóa Khôi Phục Khẩn Cấp';

  @override
  String get vaultPlusEncryptedContainerMetadata =>
      'Siêu dữ liệu vùng chứa mã hóa';

  @override
  String get vaultPlusEncryptedLocallyWithAES256GCM =>
      'Tài liệu được bảo vệ trong Vault+';

  @override
  String get vaultPlusEncryptedLocallyWithAES256GCM2 =>
      'Tài liệu được bảo vệ trong Vault+';

  @override
  String get vaultPlusEncryptedQuickNote => 'Ghi chú';

  @override
  String get vaultPlusEncryptedQuickNote2 => 'Ghi chú mới';

  @override
  String get vaultPlusEnterRecoveryKey => 'Nhập khóa khôi phục';

  @override
  String get vaultPlusEnterVaultMasterPassphrase =>
      'Nhập mật khẩu chính Vault+';

  @override
  String get vaultPlusEnterYour32CharRecoveryKey =>
      'Nhập Khóa Khôi Phục 32 ký tự để mở khóa và thiết lập mật khẩu chính mới cho Vault+.';

  @override
  String get vaultPlusEraseAllFilesFoldersKeys =>
      'Xóa toàn bộ tệp, thư mục & khóa';

  @override
  String get vaultPlusFailed => 'Sai';

  @override
  String get vaultPlusFair => 'Trung bình';

  @override
  String get vaultPlusFavorite => 'Yêu thích';

  @override
  String get vaultPlusFavorites => 'Yêu thích';

  @override
  String get vaultPlusFilesAreEncryptedLocallyOnDevice =>
      'Tài liệu được bảo vệ trong Vault+';

  @override
  String vaultPlusFilesFolders(int documentsLength, int foldersLength) {
    return '$documentsLength tệp | $foldersLength Thư mục';
  }

  @override
  String get vaultPlusFilesFolders2 => 'Tệp & Thư mục';

  @override
  String get vaultPlusFolderName => 'Tên thư mục';

  @override
  String vaultPlusFolders(int foldersLength) {
    return '$foldersLength thư mục';
  }

  @override
  String get vaultPlusFoldersSyncEncryptedAcrossYourSigned =>
      'Thư mục có trên các thiết bị đã đăng nhập.';

  @override
  String get vaultPlusForgotPassphrase => 'Quên mật khẩu?';

  @override
  String get vaultPlusGenerateNewRecoveryKeyAfterRecovery =>
      'Tạo Khóa Khôi Phục mới sau khi khôi phục';

  @override
  String get vaultPlusGood => 'Khá';

  @override
  String get vaultPlusGroupDocumentsIntoAnEncryptedFolder =>
      'Tạo thư mục để sắp xếp';

  @override
  String get vaultPlusGroupRelatedVaultDocumentsTogether =>
      'Nhóm các tài liệu Vault+ liên quan lại với nhau';

  @override
  String get vaultPlusISavedMyRecoveryKeyIn =>
      'Tôi đã sao lưu Khóa Khôi Phục ở nơi an toàn';

  @override
  String get vaultPlusIncorrectVaultPassphrase => 'Mật khẩu Vault+ không đúng';

  @override
  String get vaultPlusInitializeSafeKey => 'Khởi tạo SafeKey';

  @override
  String get vaultPlusCheckingSafeTitle => 'Đang kiểm tra két Vault+';

  @override
  String get vaultPlusCheckingSafeBody =>
      'Đang xác nhận với máy chủ xem két của anh đã tồn tại chưa. Két và tài liệu hiện có không bị thay đổi.';

  @override
  String get vaultPlusCheckingSafeFailed =>
      'Chưa kiểm tra được két trên máy chủ. Kiểm tra kết nối rồi thử lại — đừng khởi tạo két mới, két hiện có vẫn an toàn.';

  @override
  String get vaultPlusInvalidRecoveryKey => 'Khóa khôi phục không hợp lệ';

  @override
  String get vaultPlusIsolatedDocumentSpace => 'Không gian tài liệu bảo mật';

  @override
  String get vaultPlusItems => 'tài liệu';

  @override
  String get vaultPlusLocalAES256 => 'Vault+';

  @override
  String get vaultPlusLocalAES256GCM => 'Vault+';

  @override
  String get vaultPlusLocallyEncryptedPrivateNote =>
      'Ghi chú cục bộ được mã hóa';

  @override
  String get vaultPlusLock => 'Khóa';

  @override
  String get vaultPlusLockImmediatelyWhenLeavingVault =>
      'Tự khóa ngay khi rời khỏi Vault+';

  @override
  String get vaultPlusLockOnExit => 'Khóa khi thoát';

  @override
  String get vaultPlusLockoutOnFailedAttempts => 'Tạm khóa khi nhập sai';

  @override
  String get vaultPlusMIMEType => 'Định dạng MIME';

  @override
  String get vaultPlusMasterPassword => 'Mật khẩu chính (Master Password)';

  @override
  String vaultPlusMin(int mins) {
    return '$mins phút';
  }

  @override
  String vaultPlusMove(String title) {
    return 'Di chuyển \"$title\"';
  }

  @override
  String get vaultPlusMoveToFolder => 'Di chuyển vào thư mục';

  @override
  String get vaultPlusMultipleIncorrectPassphrasesDetectedWaitFor =>
      'Phát hiện nhiều lần nhập sai mật khẩu liên tiếp. Vui lòng chờ hết thời gian hoặc khôi phục ngay.';

  @override
  String get vaultPlusNeverShareThisKeyOpenVaultCannot =>
      'Không chia sẻ khóa này với bất kỳ ai. OpenVault không thể đặt lại khóa giúp bạn.';

  @override
  String get vaultPlusNewFolder => 'Thư mục mới';

  @override
  String get vaultPlusNewMasterPassphrase => 'Mật khẩu chính mới';

  @override
  String get vaultPlusNewPassphrase => 'Mật khẩu mới';

  @override
  String get vaultPlusNoDiskWriteRAMOnly => 'Không lưu tạm';

  @override
  String get vaultPlusNoDocumentsInVaultYet => 'Chưa có tài liệu trong Vault+';

  @override
  String get vaultPlusNoMatchingDocuments => 'Không tìm thấy tài liệu phù hợp';

  @override
  String vaultPlusNote(String title) {
    return 'Ghi chú · $title';
  }

  @override
  String get vaultPlusNoteTitle => 'Tiêu đề ghi chú';

  @override
  String get vaultPlusOfflineStorage => 'Bộ nhớ ngoại tuyến';

  @override
  String get vaultPlusOnboardingSlide1Body =>
      'Lưu trữ những tài liệu nhạy cảm nhất — CCCD, hộ chiếu, bằng lái xe, hồ sơ y tế PDF và ảnh riêng tư (tối đa 5 MB mỗi tệp).';

  @override
  String get vaultPlusOnboardingSlide1Title => 'Két Cá Nhân Tách Biệt';

  @override
  String get vaultPlusOnboardingSlide2Body =>
      'Vault+ có mật khẩu riêng, tách biệt với kho chính. Tài liệu được bảo vệ trước khi tải lên.';

  @override
  String get vaultPlusOnboardingSlide2Title => 'Kiến Trúc SafeKey Độc Lập';

  @override
  String get vaultPlusOnboardingSlide3Body =>
      'Chống chụp màn hình, tự động khóa thông minh, khóa chờ 15 phút khi nhập sai mật khẩu 5 lần và khôi phục ngoại tuyến qua Khóa Khôi Phục.';

  @override
  String get vaultPlusOnboardingSlide3Title => 'Bảo Vệ Chủ Động Đa Lớp';

  @override
  String get vaultPlusOnboardingSlide4Body =>
      'Thiết lập Mật Khẩu Chính riêng ngay bây giờ. Bạn có thể bật Mở khóa bằng Vân tay trong phần Cài đặt Vault+ ngay sau đó.';

  @override
  String get vaultPlusOnboardingSlide4Title => 'Sẵn Sàng Tạo Vault+';

  @override
  String get vaultPlusOpenFolder => 'Mở thư mục';

  @override
  String get vaultPlusOriginalSize => 'Kích thước gốc';

  @override
  String get vaultPlusPDFDocument => 'Tài liệu PDF';

  @override
  String get vaultPlusPassphraseMustBeAtLeast8 =>
      'Mật khẩu phải có ít nhất 8 ký tự';

  @override
  String get vaultPlusPassphraseStandard => 'Tiêu chuẩn mật khẩu';

  @override
  String get vaultPlusPassphrasesDoNotMatch => 'Mật khẩu xác nhận không khớp';

  @override
  String get vaultPlusPermanentlyDeleteVault => 'Xóa vĩnh viễn Vault+';

  @override
  String get vaultPlusPhotoFromLibrary => 'Ảnh từ thư viện';

  @override
  String get vaultPlusPickPhotosFromBuiltInSecure => 'Chọn ảnh từ thiết bị';

  @override
  String get vaultPlusQuickUnlockAfterSetup => 'Mở nhanh két sau khi khởi tạo';

  @override
  String get vaultPlusR2D1Data => 'Dữ liệu R2 & D1';

  @override
  String get vaultPlusRAMOnly => 'Không lưu tạm';

  @override
  String get vaultPlusRAMPrivateCamera => 'Chụp tài liệu';

  @override
  String get vaultPlusReEnterMasterPassphrase => 'Nhập lại mật khẩu chính';

  @override
  String get vaultPlusReWrapSafeKeyWithANew =>
      'Bọc lại SafeKey bằng mật khẩu mới';

  @override
  String get vaultPlusRecentPDFs => 'Tệp PDF gần đây';

  @override
  String get vaultPlusOfflineRecovery => 'Khôi phục ngoại tuyến';

  @override
  String get vaultPlusRecoverVault => 'Khôi phục Vault+';

  @override
  String get vaultPlusRecoverWithKey => 'Khôi phục bằng Khóa';

  @override
  String get vaultPlusRecoverWithRecoveryKey => 'Khôi phục bằng Khóa Khôi Phục';

  @override
  String get vaultPlusRecoveryKeyIsNotAvailableIn =>
      'Khóa khôi phục chưa sẵn sàng trên phiên này. Không thể tiếp tục cho tới khi khóa thật được tạo.';

  @override
  String get vaultPlusRegenerateKey => 'Tạo lại khóa';

  @override
  String get vaultPlusRecoveryKeyAlreadyExists =>
      'Tài khoản đã có Khóa Khôi Phục';

  @override
  String get vaultPlusRecoveryKeyAlreadyExistsBody =>
      'Vì bảo mật, app không lưu nguyên văn khóa nên không hiển thị lại được. Hãy dùng bản bạn đã sao lưu.';

  @override
  String get vaultPlusRegenerateKeyConfirmTitle => 'Tạo lại Khóa Khôi Phục?';

  @override
  String get vaultPlusRegenerateKeyConfirmBody =>
      'Khóa cũ sẽ không còn dùng được. Chỉ tạo lại khi bạn đã mất khóa cũ và sẵn sàng sao lưu khóa mới.';

  @override
  String get vaultPlusRemoveFavorite => 'Bỏ yêu thích';

  @override
  String get vaultPlusRename => 'Đổi tên';

  @override
  String get vaultPlusRenameDocument => 'Đổi tên tài liệu';

  @override
  String get vaultPlusRenameFolder => 'Đổi tên thư mục';

  @override
  String get vaultPlusResetVault => 'Đặt lại Vault+';

  @override
  String get vaultPlusResetVaultSubtitle =>
      'Xóa toàn bộ dữ liệu để tạo két mới';

  @override
  String get vaultPlusRoot => 'Thư mục gốc';

  @override
  String get vaultPlusRootFolderVault => 'Thư mục gốc (Vault+)';

  @override
  String get vaultPlusSafeKey => 'Khóa SafeKey';

  @override
  String get vaultPlusSaveForOffline => 'Lưu xem ngoại tuyến';

  @override
  String get vaultPlusSaveNote => 'Lưu ghi chú';

  @override
  String get vaultPlusSavePrintPDF => 'Lưu / In PDF';

  @override
  String get vaultPlusScreenCaptureProtection => 'Chống chụp màn hình';

  @override
  String get vaultPlusSearchVaultDocuments => 'Tìm tài liệu trong Vault+...';

  @override
  String get vaultPlusSecureNoteContent => 'Nội dung ghi chú bảo mật';

  @override
  String get vaultPlusSecurityAutoLock => 'Bảo mật & Tự động khóa';

  @override
  String get vaultPlusSecurityPassphrasePreferences =>
      'Tùy chọn bảo mật & mật khẩu';

  @override
  String get vaultPlusSetUpNow => 'Thiết lập ngay';

  @override
  String get vaultPlusShowAll => 'Xem tất cả';

  @override
  String get vaultPlusStrong => 'Mạnh';

  @override
  String get vaultPlusSystemFilePickerIsNotConnected =>
      'Trình chọn tệp hệ thống chưa được nối';

  @override
  String get vaultPlusSystemFiles => 'Tệp hệ thống';

  @override
  String get vaultPlusTheSystemCameraIsNotConnected =>
      'Camera hệ thống chưa được nối trong bản này nên chưa thể chụp. OpenVault không tạo ảnh giả thay thế.';

  @override
  String get vaultPlusThisBuildCannotReadPhotosPDFs =>
      'Bản này chưa đọc được ảnh/PDF từ thiết bị nên không hiển thị tệp mẫu và không nhập tệp giả vào Vault+.';

  @override
  String get vaultPlusThisErasesAllFilesFoldersAnd =>
      'Thao tác này sẽ xóa sạch toàn bộ dữ liệu được lưu trong Vault+ khỏi bộ nhớ đám mây và không thể khôi phục.';

  @override
  String get vaultPlusTimeRemainingUntilAutoUnlock =>
      'Thời gian mở khóa tự động còn lại';

  @override
  String get vaultPlusTitle => 'Tiêu đề';

  @override
  String get vaultPlusTooManyAttempts => 'Thử quá nhiều lần';

  @override
  String get vaultPlusTopLevelOfTheSafe => 'Cấp cao nhất trong két an toàn';

  @override
  String get vaultPlusTryAnotherKeywordOrClearActive =>
      'Thử đổi từ khóa hoặc xóa bộ lọc đang chọn.';

  @override
  String get vaultPlusUnableToDeleteFile => 'Không thể xóa tệp.';

  @override
  String get vaultPlusUnableToDownloadDecryptFile =>
      'Không thể tải & giải mã tệp.';

  @override
  String get vaultPlusUnableToUploadEncryptedNote =>
      'Không thể lưu ghi chú lên máy chủ.';

  @override
  String get vaultPlusUnlockWithBiometrics => 'Mở khóa bằng Vân tay';

  @override
  String get vaultPlusUnlocked => 'Đã mở khóa';

  @override
  String get vaultPlusUpdateDisplayName => 'Cập nhật tên hiển thị';

  @override
  String get vaultPlusUpdatePassphrase => 'Cập nhật mật khẩu';

  @override
  String get vaultPlusUpdateYourSafePassphraseSafeKeyIs =>
      'Cập nhật mật khẩu chính của két. SafeKey sẽ được mã hóa lại cục bộ ngay trên thiết bị.';

  @override
  String get vaultPlusUseBiometricsInsteadOfTypingPassphrase =>
      'Dùng sinh trắc học thay mật khẩu';

  @override
  String get vaultPlusUseThisUniqueBackupCodeTo =>
      'Dùng mã dự phòng duy nhất này để mở khóa và khôi phục quyền truy cập Vault+ khi bạn quên mật khẩu chính.';

  @override
  String vaultPlusUsed(String usedText) {
    return 'Đã dùng $usedText';
  }

  @override
  String get vaultPlusVaultNote => 'Ghi chú Vault+';

  @override
  String get vaultPlusCloudStorage => 'Dung lượng đám mây';

  @override
  String get vaultPlusSecurityLockSync => 'Bảo mật, khóa & đồng bộ';

  @override
  String get vaultPlusVaultSettings => 'Cài đặt Vault+';

  @override
  String get vaultPlusViewDocumentsInside => 'Xem các tài liệu bên trong';

  @override
  String get vaultPlusViewOrRegenerate32CharBackup =>
      'Xem hoặc tạo lại mã dự phòng 32 ký tự';

  @override
  String get vaultPlusWeak => 'Yếu';

  @override
  String get vaultPlusWelcomeBack => 'Xin Chào,';

  @override
  String get vaultPlusWriteAES256GCMEncryptedPrivate => 'Tạo ghi chú mới';

  @override
  String get watchtower0Safe0ToFix => '0 an toàn · 0 cần sửa';

  @override
  String get watchtower16Chars => '16 ký tự';

  @override
  String get watchtower2FANotEnabledYet => 'Chưa bật xác thực 2FA';

  @override
  String get watchtowerAddALoginSoWatchtowerCan =>
      'Thêm đăng nhập để Watchtower kiểm tra sức khỏe kho.';

  @override
  String get watchtowerAllStable => 'Đều ổn định';

  @override
  String get watchtowerBack => 'Quay lại';

  @override
  String watchtowerBreached2(int breachedCount) {
    return '$breachedCount lộ lọt';
  }

  @override
  String get watchtowerComprehensiveAudit => 'Kiểm tra toàn diện';

  @override
  String get watchtowerCopyNewPassword => 'Sao chép mật khẩu mới';

  @override
  String get watchtowerCurrentPassword => 'Mật khẩu hiện tại';

  @override
  String get watchtowerDataBreachesHIBP => 'Rò rỉ dữ liệu (Breach)';

  @override
  String get watchtowerEnable2FA => 'Bật 2FA';

  @override
  String get watchtowerFoundInDataBreach => 'Xuất hiện trong rò rỉ dữ liệu';

  @override
  String get watchtowerGenerateAnotherPassword => 'Tạo mật khẩu khác';

  @override
  String get watchtowerHIBPNotScanned => 'Chưa quét HIBP';

  @override
  String get watchtowerHighRisk => 'Nguy cơ cao';

  @override
  String watchtowerItems(int filteredFindingsLength) {
    return '$filteredFindingsLength mục';
  }

  @override
  String watchtowerLastAudit(String hour, String minute) {
    return 'Quét gần nhất: $hour:$minute';
  }

  @override
  String get watchtowerLastAuditNotScannedYet => 'Quét gần nhất: Chưa quét';

  @override
  String get watchtowerLocalScanOnlyHIBPNotChecked =>
      'Đã kiểm tra trên máy. Cần kết nối để kiểm tra rò rỉ và lừa đảo.';

  @override
  String get watchtowerMarkAsUpdated => 'Đánh dấu đã cập nhật';

  @override
  String get watchtowerNeedsActionNow => 'Cần xử lý ngay';

  @override
  String get watchtowerNeedsFix => 'Cần sửa';

  @override
  String get watchtowerNoDataYet => 'Chưa có dữ liệu';

  @override
  String get watchtowerNoLoginsToCheckYet =>
      'Chưa có đăng nhập nào để kiểm tra.';

  @override
  String get watchtowerNoPasskeyYet => 'Chưa có Passkey';

  @override
  String get watchtowerNow => 'Nay';

  @override
  String watchtowerNowPtsToFix(int score, int issuesCount) {
    return 'Nay · $score điểm · $issuesCount cần sửa';
  }

  @override
  String get watchtowerOpenItem => 'Xem mục';

  @override
  String watchtowerOpenToChangePassword(String name) {
    return 'Mở $name để đổi mật khẩu';
  }

  @override
  String get watchtowerPasskeyUpgradeAvailable => 'Hỗ trợ Passkey';

  @override
  String get watchtowerPhishingRisk => 'Nguy cơ lừa đảo (Phishing)';

  @override
  String get watchtowerPhishing => 'Chống giả mạo website';

  @override
  String get watchtowerRescan => 'Quét lại';

  @override
  String get watchtowerResolveAlert => 'Xử lý cảnh báo';

  @override
  String watchtowerReused2(int reusedCount) {
    return '$reusedCount trùng lặp';
  }

  @override
  String watchtowerReusedAcrossAccounts(int reusedCount) {
    return 'Dùng trùng với $reusedCount tài khoản';
  }

  @override
  String get watchtowerRevealCurrentPassword => 'Hiện mật khẩu cũ';

  @override
  String watchtowerSafeNeedAttention(int safeCount, int issuesCount) {
    return '$safeCount an toàn · $issuesCount cần sửa';
  }

  @override
  String get watchtowerSuggestedStrongPassword => 'Mật khẩu mạnh đề xuất';

  @override
  String get watchtowerThisPasswordAppearedInAPublic =>
      'Mật khẩu này đã xuất hiện trong vụ rò rỉ dữ liệu công khai. Hãy đổi sang mật khẩu mạnh mới ngay.';

  @override
  String get watchtowerThisPasswordIsReusedOnOther =>
      'Mật khẩu này đang dùng trùng với tài khoản khác. Hãy tách riêng bằng mật khẩu mạnh mới.';

  @override
  String get watchtowerThisPasswordIsWeakAndEasy =>
      'Mật khẩu hiện tại yếu, dễ đoán. Hãy đổi sang mật khẩu mạnh mới và cập nhật vào kho.';

  @override
  String watchtowerToFix(int affectedLoginIdsLength) {
    return '$affectedLoginIdsLength cần sửa';
  }

  @override
  String get watchtowerVaultHealth => 'Sức khỏe kho lưu trữ';

  @override
  String watchtowerWeak2(int weakCount) {
    return '$weakCount yếu';
  }

  @override
  String get watchtowerWeakPasswordEasyToGuess => 'Mật khẩu yếu · dễ đoán';

  @override
  String watchtowerWithout(int missingPasskeyCount) {
    return '$missingPasskeyCount chưa có';
  }

  @override
  String get authMasterPasswordTooShort =>
      'Mật khẩu chính cần tối thiểu 8 ký tự.';

  @override
  String get authConfirmPasswordMismatch => 'Mật khẩu xác nhận không khớp.';

  @override
  String get authVaultTagline => 'Kho mật khẩu an toàn, tương thích Bitwarden';

  @override
  String get authCloudServer => 'Máy chủ đám mây OpenVault';

  @override
  String get authServerHide => 'Ẩn';

  @override
  String get authServerCustom => 'Tùy chỉnh';

  @override
  String get authServerUrlLabel => 'URL Máy chủ';

  @override
  String get authEmailOrUsernameLabel => 'Email hoặc Tên đăng nhập';

  @override
  String get authEmailOrUsernameHint => 'Email hoặc username';

  @override
  String get authSignInButton => 'Đăng nhập';

  @override
  String get authCreateAccountButton => 'Tạo tài khoản';

  @override
  String get authCreateAccountTitle => 'Tạo tài khoản mới';

  @override
  String get authRegisterSubtitle => 'Thiết lập kho mật khẩu mã hóa đầu cuối';

  @override
  String get authCloudName => 'Đám mây OpenVault';

  @override
  String get authUsernameLabel => 'Tên đăng nhập (Username)';

  @override
  String get authDisplayNameLabel => 'Tên hiển thị';

  @override
  String get authConfirmMasterPassword => 'Xác nhận mật khẩu chính';

  @override
  String get authPasswordHintLabel => 'Gợi ý mật khẩu (tùy chọn)';

  @override
  String get authPasswordHintExample => 'Căn hộ đầu tiên + năm may mắn';

  @override
  String get authCreateVaultButton => 'Tạo kho mật khẩu';

  @override
  String get authRecoveryKeyLabel => 'Khóa khôi phục';

  @override
  String get authBiometricFailed =>
      'Xác thực sinh trắc học không thành công hoặc thiết bị không hỗ trợ.';

  @override
  String get authDefaultUserName => 'Người dùng';

  @override
  String get authUnlockWelcomeBack => 'Xin Chào,';

  @override
  String get authUnlockMasterPasswordHint => 'Mật khẩu chính';

  @override
  String get authUnlockButton => 'Đăng nhập';

  @override
  String get authForgotPasswordLink => 'Quên mật khẩu?';

  @override
  String get authSignOutButton => 'Đăng xuất';

  @override
  String get authClipboardEmpty => 'Bộ nhớ tạm đang trống.';

  @override
  String get authRecoveryMissingEmailOrKey =>
      'Vui lòng nhập email và Khóa khôi phục.';

  @override
  String get authNewPasswordTooShort => 'Mật khẩu mới cần tối thiểu 8 ký tự.';

  @override
  String get authRecoveryEyebrow => 'KHÔI PHỤC TÀI KHOẢN';

  @override
  String get authRecoveryForgotTitle => 'Quên Mật khẩu chính';

  @override
  String get authRecoverySubtitle =>
      'Sử dụng Khóa Khôi Phục 32 ký tự để giải mã lại kho lưu trữ và đặt Mật khẩu chính mới.';

  @override
  String get authAccountEmailLabel => 'Email tài khoản';

  @override
  String get authRecoveryKey32Label => 'Khóa Khôi Phục (32 ký tự)';

  @override
  String get authPasteKeyButton => 'Dán khóa';

  @override
  String get authNewPasswordMinLengthHint => 'Tối thiểu 8 ký tự';

  @override
  String get authRecoveryConfirmMasterPassword => 'Xác nhận Mật khẩu chính';

  @override
  String get authRecoveryReenterPasswordHint => 'Nhập lại mật khẩu mới';

  @override
  String get authRecoveryServerNote =>
      'OpenVault không lưu mật khẩu chính trên máy chủ. Chỉ Khóa Khôi Phục mới giải mã được kho của bạn.';

  @override
  String get authRecoveryDecrypting => 'Đang giải mã & cập nhật kho...';

  @override
  String get authRecoverySubmitButton => 'Khôi phục & Đặt lại Mật khẩu';

  @override
  String get authEncryptionFooter => 'Được bảo vệ an toàn';

  @override
  String get onboardingStartButton => 'Bắt đầu';

  @override
  String get onboardingAlreadyHaveAccount => 'Đã có tài khoản? Đăng nhập';

  @override
  String get onboardingWelcomeTo => 'Chào mừng đến với';

  @override
  String get onboardingWelcomeBody =>
      'Kho mật khẩu an toàn, tương thích Bitwarden, dùng trên mọi thiết bị.';

  @override
  String get onboardingYourAccount => 'Tài khoản của bạn';

  @override
  String get onboardingAutofill => 'Tự động điền';

  @override
  String get onboardingFastLoginTitle => 'Đăng nhập cực nhanh';

  @override
  String get onboardingFastLoginBody =>
      'Tạo mật khẩu mạnh tức thì và đăng nhập chỉ với một chạm.';

  @override
  String get onboardingDeviceMobile => 'Di động';

  @override
  String get onboardingDeviceBrowser => 'Trình duyệt';

  @override
  String get onboardingAccessAnywhereTitle => 'Truy cập mọi nơi';

  @override
  String get onboardingAccessAnywhereBody =>
      'Tự động đồng bộ mọi tài khoản trên điện thoại, máy tính bảng và trình duyệt.';

  @override
  String get onboardingPaymentCards => 'Thẻ thanh toán';

  @override
  String get onboardingIdentities => 'Danh tính';

  @override
  String get onboardingIdPassport => 'CCCD · Hộ chiếu';

  @override
  String get onboardingTotpCodes => 'Mã 2FA TOTP';

  @override
  String get onboardingBiometrics => 'Sinh trắc học';

  @override
  String get onboardingMoreThanPasswordsTitle => 'Không chỉ là mật khẩu';

  @override
  String get onboardingMoreThanPasswordsBody =>
      'Lưu trữ an toàn thẻ tín dụng, danh tính, mã 2FA, passkey và ghi chú bảo mật.';

  @override
  String get onboardingSecureByDesignTitle => 'Bảo mật ngay từ thiết kế';

  @override
  String get onboardingSecureByDesignBody => 'Chỉ bạn mở được kho của mình.';

  @override
  String get vaultKindGroupLogin => 'Đăng nhập';

  @override
  String get vaultKindGroupFinancial => 'Tài chính';

  @override
  String get vaultKindGroupPersonal => 'Giấy tờ & Cá nhân';

  @override
  String get vaultKindGroupDeveloper => 'Kỹ thuật & Dev';

  @override
  String get vaultKindLogin => 'Đăng nhập';

  @override
  String get vaultKindPaymentCard => 'Thẻ thanh toán';

  @override
  String get vaultKindBankAccount => 'Tài khoản ngân hàng';

  @override
  String get vaultKindCryptoWallet => 'Ví tiền điện tử';

  @override
  String get vaultKindMembershipCard => 'Thẻ thành viên';

  @override
  String get vaultKindPassport => 'Hộ chiếu';

  @override
  String get vaultKindIdCard => 'CCCD / ID Card';

  @override
  String get vaultKindDriverLicense => 'Bằng lái xe';

  @override
  String get vaultKindMedicalRecord => 'Hồ sơ y tế';

  @override
  String get vaultKindSecureNote => 'Ghi chú bảo mật';

  @override
  String get vaultKindIdentity => 'Danh tính';

  @override
  String get vaultKindSoftwareLicense => 'Mã phần mềm';

  @override
  String get vaultKindSshKey => 'SSH Key';

  @override
  String get vaultKindApiCredential => 'API Credential';

  @override
  String get vaultKindServer => 'Máy chủ (Server)';

  @override
  String get vaultKindWifi => 'Mạng Wi-Fi';

  @override
  String get vaultFieldOvCardTheme => 'Giao diện thẻ';

  @override
  String get vaultFieldOvPin => 'Mã PIN thẻ';

  @override
  String get vaultFieldBankName => 'Tên ngân hàng';

  @override
  String get vaultFieldAccountNumber => 'Số tài khoản';

  @override
  String get vaultFieldAccountHolder => 'Tên chủ tài khoản';

  @override
  String get vaultFieldBranch => 'Chi nhánh';

  @override
  String get vaultFieldRoutingOrSwift => 'Mã SWIFT / Routing';

  @override
  String get vaultFieldIban => 'Số IBAN';

  @override
  String get vaultFieldPin => 'Mã PIN';

  @override
  String get vaultFieldNetwork => 'Mạng lưới / Chuỗi';

  @override
  String get vaultFieldTokenStandard => 'Chuẩn token';

  @override
  String get vaultFieldWalletAddress => 'Địa chỉ ví';

  @override
  String get vaultFieldSeedPhrase => 'Cụm từ khôi phục (Seed Phrase)';

  @override
  String get vaultFieldCryptoPrivateKey => 'Khóa riêng tư (Private Key)';

  @override
  String get vaultFieldCryptoPassphrase => 'Mật khẩu bổ sung (Passphrase)';

  @override
  String get vaultFieldIssuer => 'Đơn vị phát hành';

  @override
  String get vaultFieldMemberId => 'Mã thành viên';

  @override
  String get vaultFieldTier => 'Hạng thẻ';

  @override
  String get vaultFieldHolderName => 'Tên chủ thẻ';

  @override
  String get vaultFieldExpiryDate => 'Ngày hết hạn';

  @override
  String get vaultFieldBarcodeValue => 'Giá trị mã vạch / QR';

  @override
  String get vaultFieldBarcodeFormat => 'Định dạng mã';

  @override
  String get vaultFieldOvCardBrandColor => 'Màu thương hiệu thẻ';

  @override
  String get vaultFieldPassportNumber => 'Số hộ chiếu';

  @override
  String get vaultFieldFullName => 'Họ và tên';

  @override
  String get vaultFieldNationality => 'Quốc tịch';

  @override
  String get vaultFieldDateOfBirth => 'Ngày sinh';

  @override
  String get vaultFieldGender => 'Giới tính';

  @override
  String get vaultFieldPlaceOfBirth => 'Nơi sinh';

  @override
  String get vaultFieldIssuingAuthority => 'Nơi cấp';

  @override
  String get vaultFieldIssueDate => 'Ngày cấp';

  @override
  String get vaultFieldMrz => 'Mã MRZ';

  @override
  String get vaultFieldIdNumber => 'Số CCCD / Định danh';

  @override
  String get vaultFieldCardType => 'Loại thẻ';

  @override
  String get vaultFieldPlaceOfOrigin => 'Quê quán';

  @override
  String get vaultFieldAddressPermanent => 'Nơi thường trú';

  @override
  String get vaultFieldExpiryDateValidUntil => 'Có giá trị đến';

  @override
  String get vaultFieldLicenseNumber => 'Số giấy phép';

  @override
  String get vaultFieldLicenseClass => 'Hạng bằng';

  @override
  String get vaultFieldAddress => 'Nơi cư trú';

  @override
  String get vaultFieldBloodType => 'Nhóm máu';

  @override
  String get vaultFieldHeightWeight => 'Chiều cao · Cân nặng';

  @override
  String get vaultFieldAllergies => 'Dị ứng';

  @override
  String get vaultFieldMedications => 'Thuốc đang dùng';

  @override
  String get vaultFieldInsuranceNumber => 'Số BHYT';

  @override
  String get vaultFieldPhysicianName => 'Bác sĩ điều trị';

  @override
  String get vaultFieldEmergencyContact => 'Liên hệ khẩn cấp';

  @override
  String get vaultFieldLicenseKey => 'Khóa bản quyền (License Key)';

  @override
  String get vaultFieldVersion => 'Phiên bản';

  @override
  String get vaultFieldRegisteredEmail => 'Email đăng ký';

  @override
  String get vaultFieldPublisher => 'Nhà phát hành';

  @override
  String get vaultFieldPurchaseDate => 'Ngày mua';

  @override
  String get vaultFieldRenewalDate => 'Ngày gia hạn';

  @override
  String get vaultFieldKeyType => 'Thuật toán';

  @override
  String get vaultFieldComment => 'Nhãn (Comment)';

  @override
  String get vaultFieldPublicKey => 'Public Key';

  @override
  String get vaultFieldPrivateKey => 'Private Key';

  @override
  String get vaultFieldPassphrase => 'Passphrase';

  @override
  String get vaultFieldFingerprint => 'Dấu vân tay (Fingerprint)';

  @override
  String get vaultFieldProvider => 'Nhà cung cấp';

  @override
  String get vaultFieldApiKey => 'API Key / Client ID';

  @override
  String get vaultFieldApiSecret => 'API Secret / Token';

  @override
  String get vaultFieldBaseUrl => 'Endpoint / Base URL';

  @override
  String get vaultFieldScopes => 'Phạm vi quyền (Scopes)';

  @override
  String get vaultFieldEnvironment => 'Môi trường';

  @override
  String get vaultFieldHostname => 'Hostname / Địa chỉ IP';

  @override
  String get vaultFieldPort => 'Cổng (Port)';

  @override
  String get vaultFieldUsername => 'Tên đăng nhập';

  @override
  String get vaultFieldPassword => 'Mật khẩu';

  @override
  String get vaultFieldSshKeyRef => 'SSH Key liên kết';

  @override
  String get vaultFieldOs => 'Hệ điều hành';

  @override
  String get vaultFieldRegion => 'Khu vực';

  @override
  String get vaultFieldSsid => 'Tên mạng (SSID)';

  @override
  String get vaultFieldWifiPassword => 'Mật khẩu Wi-Fi';

  @override
  String get vaultFieldSecurityType => 'Chuẩn bảo mật';

  @override
  String get vaultFieldRouterIp => 'IP Router';

  @override
  String get vaultFieldFrequencyBand => 'Băng tần';

  @override
  String get vaultFieldRouterAdminPassword => 'Mật khẩu Admin Router';

  @override
  String get vaultFieldHiddenSsid => 'Mạng ẩn (Hidden SSID)';

  @override
  String get settingsAutofillTitle => 'Tự động điền';

  @override
  String get settingsBackupList => 'Danh sách bản sao lưu';

  @override
  String settingsBuildZeroKnowledge(String build) {
    return 'Bản $build';
  }

  @override
  String get settingsCache => 'Bộ nhớ đệm';

  @override
  String get settingsConfirmSystemAutofillPermission =>
      'Xác nhận quyền Tự động điền của hệ thống';

  @override
  String get settingsCopyrightMit => '© 2026 OpenVault · Mã nguồn mở MIT';

  @override
  String get settingsLatestBackup => 'Mới nhất';

  @override
  String get settingsPrivacyPolicy => 'Chính sách bảo mật';

  @override
  String get settingsReleaseNotes => 'Ghi chú phát hành';

  @override
  String get settingsSelectOpenVaultAsAutofillService =>
      'Chọn OpenVault làm dịch vụ Tự động điền';

  @override
  String get settingsSwipeToDelete =>
      'Vuốt sang phải để khôi phục · vuốt sang trái để xóa';

  @override
  String get settingsTermsBody =>
      'OpenVault là phần mềm mã nguồn mở theo giấy phép MIT, được cung cấp nguyên trạng. Bạn tự chịu trách nhiệm sao lưu Mật khẩu chính và dữ liệu kho của mình.';

  @override
  String get settingsTermsOfService => 'Điều khoản dịch vụ';

  @override
  String settingsVersionLabel(String version) {
    return 'Phiên bản $version';
  }

  @override
  String get autofillPasskeyNotYetAvailableTitle => 'Passkey chưa sẵn sàng';

  @override
  String get autofillPasskeyNotYetAvailableBody =>
      'OpenVault chưa hỗ trợ tạo hoặc dùng Passkey FIDO2 thật. Màn này chỉ liệt kê các mục đã được đánh dấu Passkey trong kho và mở Cài đặt hệ thống; hộp thoại Passkey thật sẽ do Android Credential Manager vẽ khi tính năng sẵn sàng.';

  @override
  String get autofillSetupStep1 => 'Chạm Mở Cài đặt ở bên dưới';

  @override
  String get autofillSetupStep2 => 'Chọn OpenVault làm dịch vụ Tự động điền';

  @override
  String get autofillSetupStep3 => 'Xác nhận quyền Tự động điền của hệ thống';

  @override
  String get settingsWatchtowerWeeklySundayScan =>
      'Quét Watchtower mỗi Chủ nhật';

  @override
  String get settingsWatchtowerWeeklySundayScanSubtitle =>
      '9 giờ sáng Chủ nhật hằng tuần, quét khi mở Watchtower lúc kho đang mở';

  @override
  String get watchtowerPoints => 'điểm';

  @override
  String watchtowerNextMilestone(String milestone) {
    return 'Mốc tiếp theo $milestone';
  }

  @override
  String get watchtowerHowScanWorksTitle => 'Cơ chế quét dữ liệu';

  @override
  String get watchtowerHowScanPasswordTitle => 'Mật khẩu không rời hệ thống';

  @override
  String get watchtowerHowScanPasswordBody =>
      'Mật khẩu thật không bao giờ được gửi ra ngoài để đối chiếu. Mọi kiểm tra bên dưới đều được thiết kế để không ai — kể cả máy chủ của bạn — thấy mật khẩu của bạn.';

  @override
  String get watchtowerHowScanBreachTitle => 'Kiểm tra rò rỉ (HIBP)';

  @override
  String get watchtowerHowScanBreachBody =>
      'Điện thoại băm mật khẩu (SHA-1) rồi chỉ gửi 5 ký tự đầu của mã băm, qua máy chủ của bạn, tới Have I Been Pwned. Phần còn lại được đối chiếu ngay trên điện thoại — đó là cách biết mật khẩu từng lộ mà không ai thấy mật khẩu thật.';

  @override
  String get watchtowerHowScanWeakReusedTitle => 'Yếu & dùng lại';

  @override
  String get watchtowerHowScanWeakReusedBody =>
      'Kiểm tra hoàn toàn trên điện thoại: độ mạnh của từng mật khẩu và việc dùng trùng một mật khẩu cho nhiều tài khoản.';

  @override
  String get watchtowerHowScanTwoFaPasskeyTitle => '2FA & Passkey';

  @override
  String get watchtowerHowScanTwoFaPasskeyBody =>
      'Đối chiếu với danh mục dịch vụ hỗ trợ 2FA/Passkey do máy chủ của bạn cung cấp, để biết tài khoản nào chưa bật 2FA và dịch vụ nào đã hỗ trợ Passkey.';

  @override
  String get watchtowerHowScanPhishingTitle => 'Lừa đảo (phishing)';

  @override
  String get watchtowerHowScanPhishingBody =>
      'Máy chủ của bạn tải danh sách domain lừa đảo công khai từ Phishing.Database rồi gửi nguyên danh sách chung đó xuống điện thoại. Điện thoại tự đối chiếu domain trong kho ngay trên máy: domain, địa chỉ trang, mật khẩu — kể cả mã băm của chúng — không bao giờ được gửi đi. Danh sách chỉ gồm các trang lừa đảo đã được ghi nhận nên không trùng không có nghĩa là chắc chắn an toàn.';

  @override
  String get watchtowerHowScanScoreTitle => 'Cách tính điểm';

  @override
  String get watchtowerHowScanScoreBody =>
      'Mỗi đăng nhập tối đa 100 điểm, trừ theo lỗi của chính mục đó (rò rỉ −80, lừa đảo −80, yếu −60, dùng lại −50, thiếu 2FA −20, chưa có Passkey −10), cộng dồn không giới hạn.';

  @override
  String get homeCardsAndWallet => 'Thẻ & Ví';

  @override
  String get homeNoExpiringItems => 'Không có mục sắp hết hạn';

  @override
  String get homeSwipeToLock => 'Vuốt để khóa';

  @override
  String get homeAvatarSettingsTip => 'Chạm avatar để mở Cài đặt';

  @override
  String get homeServerStorage => 'Dung lượng máy chủ';

  @override
  String get homeStorageDocuments => 'Tài liệu Vault+';

  @override
  String get homeStorageVaultItems => 'Mục kho';

  @override
  String homeStorageUsedOfQuota(String used, String quota) {
    return 'Tài liệu đã dùng $used / $quota';
  }

  @override
  String get homeStorageLoading => 'Đang tải dung lượng…';

  @override
  String get homeStorageLocalMode => 'Chế độ cục bộ — chưa kết nối máy chủ';

  @override
  String get homeStorageError => 'Không tải được dung lượng máy chủ';

  @override
  String get homeStorageRetry => 'Thử lại';

  @override
  String get homeStorageTotal => 'Tổng trên máy chủ';

  @override
  String get homeStorageVaultData => 'Dữ liệu kho mã hóa';

  @override
  String get homeStorageBackups => 'Bản sao lưu';

  @override
  String homeStorageDocumentCount(int count) {
    return '$count tài liệu';
  }

  @override
  String homeStorageItemCount(int count) {
    return '$count mục';
  }

  @override
  String homeStorageBackupCount(int count) {
    return '$count bản sao lưu';
  }

  @override
  String get homeStorageOpenVaultPlus => 'Mở Vault+';

  @override
  String get homeStorageOpenBackups => 'Sao lưu & khôi phục';

  @override
  String get customizeServerStorage => 'Dung lượng lưu trữ trên máy chủ';

  @override
  String get settingsUsername => 'Tên đăng nhập';

  @override
  String get settingsEditUsername => 'Sửa tên đăng nhập';

  @override
  String get settingsBackupDeleted => 'Đã xóa bản sao lưu';

  @override
  String get settingsBackupDeleteFailed =>
      'Không xóa được bản sao lưu. Kiểm tra kết nối rồi thử lại.';

  @override
  String get vaultPlusSearchDocumentsPhotos => 'Tài liệu, ảnh,...';

  @override
  String get vaultPlusLockVaultPlus => 'Khóa Vault+';

  @override
  String get vaultPlusBiometricReady => 'Sinh trắc học · Sẵn sàng';

  @override
  String get vaultPlusUnlockWithFingerprintTitle => 'Mở khóa bằng vân tay';

  @override
  String get vaultPlusTapSensorToConfirm =>
      'Chạm vào cảm biến phía trên để xác nhận';

  @override
  String get vaultPlusScanningFingerprint => 'Đang quét vân tay...';

  @override
  String get vaultPlusUnlockWithPassword => 'Mở khóa bằng mật khẩu';

  @override
  String get vaultPlusEnterMasterPasswordDots => 'Nhập mật khẩu chính...';

  @override
  String get vaultPlusUnlockWithPin => 'Mở khóa bằng mã PIN';

  @override
  String get vaultPlusEnterPinDots => 'Nhập mã PIN 6 số...';

  @override
  String get vaultPlusEnterPassphraseDots => 'Nhập mật khẩu Vault+...';

  @override
  String get vaultPlusUnlockWithPinOrPassphrase =>
      'Mở khóa bằng PIN hoặc mật khẩu Vault+';

  @override
  String get vaultPlusEnterPinOrPassphraseDots =>
      'Nhập PIN hoặc mật khẩu Vault+...';

  @override
  String get vaultPlusIncorrectPin => 'Mã PIN Vault+ không đúng';

  @override
  String get vaultPlusForgotPin => 'Quên mã PIN?';

  @override
  String get vaultPlusCurrentPin => 'Mã PIN hiện tại';

  @override
  String get vaultPlusCurrentCredential => 'PIN hoặc mật khẩu Vault+ hiện tại';

  @override
  String get vaultPlusChangeToPassphrase => 'Đổi sang mật khẩu Vault+';

  @override
  String settingsDeviceCount(int count) {
    return '$count thiết bị';
  }

  @override
  String settingsDeviceSessions(int count) {
    return '$count phiên';
  }

  @override
  String settingsDeviceSince(String date) {
    return 'Từ $date';
  }

  @override
  String settingsDeviceLastActive(String date) {
    return 'Hoạt động $date';
  }

  @override
  String get settingsDeviceActiveNow => 'Đang hoạt động';

  @override
  String get settingsMadeWithLoveByBryantBui => 'Làm với ❤️ bởi Bryant Bui';

  @override
  String get settingsContactSupport => 'Liên hệ & Hỗ trợ';

  @override
  String get settingsSourceCode => 'Mã nguồn';

  @override
  String get settingsBuyMeCoffee => 'Mời mình một ly cà phê';

  @override
  String get sortTitle => 'Sắp xếp';

  @override
  String get sortByUpdated => 'Ngày cập nhật';

  @override
  String get sortByName => 'Chữ cái';

  @override
  String get sortBySequence => 'Số thứ tự';

  @override
  String get sortByRelevance => 'Liên quan nhất';

  @override
  String get sortNewestFirst => 'Mới nhất trước';

  @override
  String get sortOldestFirst => 'Cũ nhất trước';

  @override
  String get sortNameAscending => 'A–Z';

  @override
  String get sortNameDescending => 'Z–A';

  @override
  String get sortAscending => 'Tăng dần';

  @override
  String get sortDescending => 'Giảm dần';

  @override
  String get sortDirection => 'Thứ tự';
}
