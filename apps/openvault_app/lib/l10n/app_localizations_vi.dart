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
  String get onboardingZeroKnowledgeTitle => 'Mã hóa Zero-Knowledge Thực thụ';

  @override
  String get onboardingZeroKnowledgeBody =>
      'Mọi mật khẩu, thẻ và khóa riêng được mã hóa tại thiết bị trước khi đồng bộ.';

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
  String get authRegisterTitle => 'Tạo tài khoản Zero-Knowledge';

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
  String get homeSyncBadge => 'Đồng bộ E2EE đang bật';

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
  String get vaultEditItem => 'Chỉnh sửa mục';

  @override
  String get vaultSaveItem => 'Lưu & Mã hóa';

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
  String get vaultAllowSubdomain => 'Cho phép tự điền tên miền phụ';

  @override
  String get vaultWifiQrTitle => 'Mã QR chia sẻ Wi-Fi';

  @override
  String get vaultLargeType => 'Chữ phóng lớn';

  @override
  String get vaultConflictTitle => 'Phát hiện xung đột đồng bộ (409)';

  @override
  String get vaultConflictSubtitle =>
      'Một thiết bị khác vừa chỉnh sửa mục này. Chọn phiên bản mã hóa bạn muốn giữ.';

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
  String get vaultPlusCaptureCamera => 'Chụp RAM Camera';

  @override
  String get vaultPlusAddPhoto => 'Mã hóa Ảnh';

  @override
  String get vaultPlusAddPdf => 'Mã hóa PDF';

  @override
  String get vaultPlusQuickNote => 'Ghi chú nhanh E2EE';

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
  String get settingsGeneral => 'Chung & Giao diện';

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
}
