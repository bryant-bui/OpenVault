export type AppLanguage = "en" | "vi";
export type LanguagePreference = AppLanguage | null;

/** Normalizes a BCP-47/browser locale to a language OpenVault ships. */
export function normalizeAppLanguage(value: unknown): AppLanguage | null {
  if (typeof value !== "string") return null;
  const primary = value.trim().toLowerCase().split(/[-_]/)[0];
  return primary === "vi" ? "vi" : primary === "en" ? "en" : null;
}

/** Picks the first supported browser locale; unsupported locales use English. */
export function detectBrowserLanguage(...candidates: unknown[]): AppLanguage {
  for (const candidate of candidates) {
    const language = normalizeAppLanguage(candidate);
    if (language) return language;
  }
  return "en";
}

/**
 * Chrome UI language is authoritative for the default. navigator.language is
 * only a fallback for non-extension/test contexts where chrome.i18n is absent.
 */
export function getBrowserLanguage(): AppLanguage {
  const candidates: unknown[] = [];
  try {
    candidates.push(
      (globalThis as { chrome?: { i18n?: { getUILanguage?: () => string } } }).chrome?.i18n
        ?.getUILanguage?.(),
    );
  } catch {
    // Fall through to navigator below.
  }
  try {
    candidates.push(globalThis.navigator?.language, ...(globalThis.navigator?.languages ?? []));
  } catch {
    // Unsupported/test environment: detectBrowserLanguage falls back to English.
  }
  return detectBrowserLanguage(...candidates);
}

/**
 * A stored language only wins when the user explicitly chose it in Settings.
 * Older builds persisted the old English default alongside unrelated settings,
 * so a non-explicit stored value must not override Chrome's UI language.
 */
export function resolveAppLanguage(
  preference: unknown,
  explicit = false,
  browserLanguage: AppLanguage = getBrowserLanguage(),
): AppLanguage {
  return explicit ? (normalizeAppLanguage(preference) ?? browserLanguage) : browserLanguage;
}

export interface ExtStrings {
  isVi: boolean;
  // Common
  loadingApp: string;
  searchPlaceholder: string;
  clearSearch: string;
  newItem: string;
  addAccount: string;
  save: string;
  saving: string;
  cancel: string;
  delete: string;
  remove: string;
  edit: string;
  close: string;
  back: string;
  copy: string;
  done: string;
  // Filters
  allItems: string;
  favorites: string;
  logins: string;
  totpCodes: string;
  passkeys: string;
  creditCards: string;
  identities: string;
  secureNotes: string;
  categorySoftware: string;
  categoryNotes: string;
  categoryPassport: string;
  categoryIdCard: string;
  trash: string;
  folders: string;
  weakOrReused: string;
  suggestedFor: string;
  results: string;
  noMatchingItems: string;
  emptyVaultTitle: string;
  tryOtherKeyword: string;
  emptyVaultHint: string;
  welcomeTitle: string;
  welcomeSubtitle: string;
  importBtn: string;
  // Top bar & account menu
  syncNow: string;
  passwordGenerator: string;
  watchtower: string;
  watchtowerAlerts: (n: number) => string;
  settingsAndImport: string;
  lockVault: string;
  pendingSaveTitle: string;
  pendingUpdateTitle: string;
  dismiss: string;
  // Detail pane
  personalVault: string;
  fillNow: string;
  openAndFill: string;
  itemOptions: string;
  editItem: string;
  addFavorite: string;
  removeFavorite: string;
  fillCurrentTab: string;
  restoreFromTrash: string;
  deletePermanently: string;
  moveToTrash: string;
  inTrash: string;
  largeType: string;
  showPassword: string;
  hidePassword: string;
  openWebsite: string;
  lastEdited: string;
  added: string;
  customFields: string;
  deletePermTitle: string;
  moveTrashTitle: string;
  deletePermDesc: (name: string) => string;
  moveTrashDesc: (name: string) => string;
  strengthLabels: Record<number, string>;
  // Editor
  editItemTitle: string;
  newItemTitle: string;
  itemNameLabel: string;
  itemNamePlaceholder: string;
  folderLabel: string;
  noFolder: string;
  favoriteLabel: string;
  usernameLabel: string;
  passwordLabel: string;
  generateStrong: string;
  passwordPlaceholder: string;
  totpLabel: string;
  totpFieldShortLabel: string;
  websitesLabel: string;
  addWebsite: string;
  notesLabel: string;
  notesPlaceholder: string;
  addMore: string;
  changeIcon: string;
  resetIcon: string;
  removePasskeyTitle: string;
  removePasskeyDesc: string;
  fieldLabelPlaceholder: string;
  fieldValuePlaceholder: string;
  // Add More menu & Recovery Codes
  addRecoveryCodes: string;
  recoveryCodesTitle: string;
  pasteAll: string;
  clearAll: string;
  copyAll: string;
  showCodes: string;
  hideCodes: string;
  addSecQuestion: string;
  addText: string;
  addUrl: string;
  addEmail: string;
  addAddress: string;
  addDate: string;
  addOtp: string;
  addPasswordField: string;
  addPhone: string;
  // Settings Tabs & Sections
  settingsTitle: string;
  settingsTabGeneral: string;
  settingsTabAutofill: string;
  settingsTabSecurity: string;
  settingsTabData: string;
  settingsTabAbout: string;
  // Watchtower
  watchtowerTitle: string;
  vaultHealthScore: string;
  watchtowerLocalNote: (total: number) => string;
  weakAndReusedCard: string;
  weakReusedSummary: (weak: number, reused: number) => string;
  twoFaAndPasskeyCard: string;
  twoFaPasskeySummary: (totp: number, passkeys: number) => string;
  // Unlock
  unlockHeading: string;
  enterPinPrompt: string;
  enterMasterPrompt: string;
  unlocking: string;
  useMasterPassword: string;
  usePin: (remaining: number) => string;
  signOut: string;
  signOutTitle: string;
  signOutDesc: string;
  pinRestartNotice: string;
  autoSyncActive: string;
  changeAvatar: string;
  removeAvatar: string;
  appearanceAndLang: string;
  themeSystem: string;
  themeLight: string;
  themeDark: string;
  languageLabel: string;
  autofillSection: string;
  autosuggestSection: string;
  passkeysSection: string;
  browserSection: string;
  securitySection: string;
  backupSection: string;
  backupEncryptedTitle: string;
  backupEncryptedDesc: string;
  backupEncryptedBtn: string;
  backupUploadOvbkBtn: string;
  backupRestoreBtn: string;
  backupR2ModeClientEncrypted: string;
  backupR2ModeLegacySnapshot: string;
  backupR2DownloadBtn: string;
  backupR2DownloadPrompt: string;
  backupStandardWarning: string;
  backupRestored: (folders: number, ciphers: number) => string;
  aboutSection: string;
  lockNow: string;
  // Vault+
  vaultPlus: string;
  vaultPlusSubtitle: string;
  vaultPlusSetupTitle: string;
  vaultPlusSetupDesc: string;
  vaultPlusCreatePin: string;
  vaultPlusConfirmPin: string;
  vaultPlusRecoveryTitle: string;
  vaultPlusRecoveryDesc: string;
  vaultPlusRecoverySavedCheck: string;
  vaultPlusSaveKit: string;
  vaultPlusLockedTitle: string;
  vaultPlusEnterPin: string;
  vaultPlusCooldownTitle: string;
  vaultPlusRecoveryRequiredTitle: string;
  vaultPlusRecoveryRequiredDesc: string;
  vaultPlusRecoverCta: string;
  vaultPlusWipeCta: string;
  vaultPlusAddDoc: string;
  vaultPlusEmptyTitle: string;
  vaultPlusEmptyHint: string;
  vaultPlusLoadErrorTitle: string;
  vaultPlusRetry: string;
  vaultPlusReunlockCta: string;
  antiPhishingAlert: (savedDomain: string) => string;
  openSidePanel: string;
  accentPaletteTitle: string;
  replayTour: string;
  tourSkip: string;
  tourNext: string;
  tourDone: string;
  itemTypeSelectLabel: string;
}

const EN: ExtStrings = {
  isVi: false,
  loadingApp: "Starting OpenVault...",
  searchPlaceholder: "Search in OpenVault",
  clearSearch: "Clear search",
  newItem: "New Item",
  addAccount: "+ Add account",
  save: "Save",
  saving: "Saving...",
  cancel: "Cancel",
  delete: "Delete",
  remove: "Remove",
  edit: "Edit",
  close: "Close",
  back: "Back",
  copy: "Copy",
  done: "Done",
  allItems: "All Items",
  favorites: "Favorites",
  logins: "Logins",
  totpCodes: "2FA Codes (TOTP)",
  passkeys: "Passkeys",
  creditCards: "Credit Cards",
  identities: "Identities",
  secureNotes: "Notes",
  categorySoftware: "Software",
  categoryNotes: "Notes",
  categoryPassport: "Passport",
  categoryIdCard: "ID Card",
  trash: "Trash",
  folders: "Folders",
  weakOrReused: "Weak / Reused",
  suggestedFor: "Suggested",
  results: "Results",
  noMatchingItems: "No Matching Items",
  emptyVaultTitle: "No Items Yet",
  tryOtherKeyword: "Try a different keyword.",
  emptyVaultHint: "Click + New Item or open Settings to import your vault.",
  welcomeTitle: "Welcome to OpenVault",
  welcomeSubtitle: "Select an item on the left, or add a new item.",
  importBtn: "Import Proton / Bitwarden",
  syncNow: "Sync",
  passwordGenerator: "Password Generator",
  watchtower: "Watchtower",
  watchtowerAlerts: (n) => `Watchtower (${n} Alerts)`,
  settingsAndImport: "Settings",
  lockVault: "Lock",
  pendingSaveTitle: "Save New Login?",
  pendingUpdateTitle: "Update Saved Password?",
  dismiss: "Dismiss",
  personalVault: "Personal",
  fillNow: "Autofill",
  openAndFill: "Open & Fill",
  itemOptions: "Item Options",
  editItem: "Edit Item",
  addFavorite: "Add to Favorites",
  removeFavorite: "Remove from Favorites",
  fillCurrentTab: "Autofill Current Tab",
  restoreFromTrash: "Restore from Trash",
  deletePermanently: "Delete Permanently",
  moveToTrash: "Move to Trash",
  inTrash: "In Trash",
  largeType: "Large Type",
  showPassword: "Show Password",
  hidePassword: "Hide Password",
  openWebsite: "Open Website",
  lastEdited: "Last Edited",
  added: "Added",
  customFields: "Custom Fields",
  deletePermTitle: "Delete Permanently?",
  moveTrashTitle: "Move to Trash?",
  deletePermDesc: (name) => `"${name}" will be permanently deleted and cannot be recovered.`,
  moveTrashDesc: (name) => `"${name}" will be moved to Trash and can be restored later.`,
  strengthLabels: {
    0: "Weak",
    1: "Fair",
    2: "Good",
    3: "Strong",
    4: "Fantastic",
  },
  editItemTitle: "Edit Item",
  newItemTitle: "New Item",
  itemNameLabel: "Title *",
  itemNamePlaceholder: "GitHub, Gmail, Bank...",
  folderLabel: "Folder",
  noFolder: "No Folder",
  favoriteLabel: "Favorite",
  usernameLabel: "Username / Email",
  passwordLabel: "Password",
  generateStrong: "Generate Strong",
  passwordPlaceholder: "Enter or Generate Password",
  totpLabel: "One-Time Password (TOTP Secret or otpauth://)",
  totpFieldShortLabel: "One-Time Password",
  websitesLabel: "Websites (URL)",
  addWebsite: "Add URL",
  notesLabel: "Notes",
  notesPlaceholder: "Additional notes...",
  addMore: "Add More",
  changeIcon: "Custom Icon",
  resetIcon: "Reset Icon",
  removePasskeyTitle: "Remove Passkey?",
  removePasskeyDesc: "This passkey will be permanently removed when you click Save.",
  fieldLabelPlaceholder: "Field Label",
  fieldValuePlaceholder: "Enter Value",
  addRecoveryCodes: "Recovery Codes",
  recoveryCodesTitle: "Recovery Codes",
  pasteAll: "Paste",
  clearAll: "Clear",
  copyAll: "Copy All",
  showCodes: "Show Codes",
  hideCodes: "Hide Codes",
  addSecQuestion: "Security Question",
  addText: "Text",
  addUrl: "URL",
  addEmail: "Email",
  addAddress: "Address",
  addDate: "Date",
  addOtp: "One-Time Password",
  addPasswordField: "Password (Hidden)",
  addPhone: "Phone",
  settingsTitle: "Settings",
  settingsTabGeneral: "Appearance",
  settingsTabAutofill: "Autofill",
  settingsTabSecurity: "Security",
  settingsTabData: "Backup & Restore",
  settingsTabAbout: "About",
  watchtowerTitle: "Watchtower Security",
  vaultHealthScore: "Vault Health Score",
  watchtowerLocalNote: (total) =>
    `Analyzed 100% locally in your browser across ${total} logins — zero data leaves your device.`,
  weakAndReusedCard: "Weak / Reused",
  weakReusedSummary: (w, r) => `${w} weak passwords · ${r} reused passwords.`,
  twoFaAndPasskeyCard: "2FA & Passkeys",
  twoFaPasskeySummary: (t, p) => `${t} built-in TOTP · ${p} FIDO2 Passkeys.`,
  unlockHeading: "Unlock",
  enterPinPrompt: "Enter your PIN",
  enterMasterPrompt: "Enter master password",
  unlocking: "Unlocking OpenVault...",
  useMasterPassword: "Use master password",
  usePin: (rem) => `Use PIN (${rem})`,
  signOut: "Sign out",
  signOutTitle: "Sign out of OpenVault?",
  signOutDesc: "Local encrypted cache on this browser will be cleared. Your vault on the server remains safe.",
  pinRestartNotice: "Browser restarted — enter Master Password once to re-activate quick PIN unlock.",
  autoSyncActive: "Auto-sync active",
  changeAvatar: "Photo",
  removeAvatar: "Remove",
  appearanceAndLang: "Appearance",
  themeSystem: "System",
  themeLight: "Light",
  themeDark: "Dark",
  languageLabel: "Language",
  autofillSection: "Autofill",
  autosuggestSection: "Autosuggest",
  passkeysSection: "Passkeys (WebAuthn)",
  browserSection: "Browser Integration",
  securitySection: "Security & Unlock",
  backupSection: "Backup & Restore",
  backupEncryptedTitle: "Encrypted backup (.ovbk)",
  backupEncryptedDesc: "Chỉ bạn mở được bản sao lưu này. Hỗ trợ tệp .ovbk và .ovbk.json cũ.",
  backupEncryptedBtn: "Download .ovbk Backup",
  backupUploadOvbkBtn: "Upload encrypted backup",
  backupRestoreBtn: "Restore .ovbk or .ovbk.json Backup",
  backupR2ModeClientEncrypted: "OVBK:v1",
  backupR2ModeLegacySnapshot: "Snapshot",
  backupR2DownloadBtn: "Download",
  backupR2DownloadPrompt: "Enter your Master Password to download this R2 backup:",
  backupStandardWarning:
    "Standard R2 snapshot: generated on the server from your stored vault data. It contains your wrapped keys and KDF parameters, so its safety depends entirely on the R2 bucket staying private.",
  backupRestored: (folders, ciphers) =>
    `Restored ${folders} folders and ${ciphers} items from the encrypted backup.`,
  aboutSection: "About OpenVault",
  lockNow: "Lock now",
  vaultPlus: "Vault+",
  vaultPlusSubtitle: "Private documents",
  vaultPlusSetupTitle: "Set Up Vault+",
  vaultPlusSetupDesc: "Store sensitive IDs, passports, driver's licenses, medical PDFs, and photos (max 5 MB each) in a private safe.",
  vaultPlusCreatePin: "Create 6-Digit PIN",
  vaultPlusConfirmPin: "Confirm 6-Digit PIN",
  vaultPlusRecoveryTitle: "Save Your Recovery Key",
  vaultPlusRecoveryDesc: "Vault+ uses an independent key. If you forget your 6-digit PIN, this Recovery Key is the ONLY way to unlock your files.",
  vaultPlusRecoverySavedCheck: "I have saved this Recovery Key safely offline",
  vaultPlusSaveKit: "Download .txt",
  vaultPlusLockedTitle: "Vault+ Locked",
  vaultPlusEnterPin: "Enter 6-Digit Vault+ PIN",
  vaultPlusCooldownTitle: "Cooldown Active (15 Min)",
  vaultPlusRecoveryRequiredTitle: "PIN Locked After 15 Failed Attempts",
  vaultPlusRecoveryRequiredDesc: "PIN unlock is disabled. Restore access with your Recovery Key or permanently wipe Vault+.",
  vaultPlusRecoverCta: "Recover With Recovery Key",
  vaultPlusWipeCta: "Wipe Vault+ Data",
  vaultPlusAddDoc: "Add Document",
  vaultPlusEmptyTitle: "Vault+ Is Empty",
  vaultPlusEmptyHint: "Drop a PDF or image (<= 5 MB) here to encrypt and store it safely.",
  vaultPlusLoadErrorTitle: "Unable to connect to Vault+",
  vaultPlusRetry: "Retry",
  vaultPlusReunlockCta: "Lock & Unlock with Master Password",
  antiPhishingAlert: (savedDomain) =>
    `Lookalike phishing warning: this site imitates "${savedDomain}". Autofill blocked.`,
  openSidePanel: "Side Panel",
  accentPaletteTitle: "Accent Color (6 Presets)",
  replayTour: "Replay 3-Step Guide",
  tourSkip: "Skip",
  tourNext: "Next",
  tourDone: "Done",
  itemTypeSelectLabel: "Item Kind (16 Types)",
};

const VI: ExtStrings = {
  isVi: true,
  loadingApp: "Đang khởi động OpenVault...",
  searchPlaceholder: "Tìm nhanh...",
  clearSearch: "Xóa tìm kiếm",
  newItem: "Thêm",
  addAccount: "+ Thêm tài khoản",
  save: "Lưu",
  saving: "Đang lưu...",
  cancel: "Hủy",
  delete: "Xóa",
  remove: "Xóa",
  edit: "Sửa",
  close: "Đóng",
  back: "Quay lại",
  copy: "Sao chép",
  done: "Xong",
  allItems: "Tất cả",
  favorites: "Yêu thích",
  logins: "Đăng nhập",
  totpCodes: "Mã 2FA (TOTP)",
  passkeys: "Passkeys",
  creditCards: "Thẻ thanh toán",
  identities: "Danh tính",
  secureNotes: "Ghi chú",
  categorySoftware: "Mã phần mềm",
  categoryNotes: "Ghi chú",
  categoryPassport: "Passport",
  categoryIdCard: "ID Card",
  trash: "Mục đã xóa",
  folders: "Thư mục",
  weakOrReused: "Mật khẩu yếu / trùng",
  suggestedFor: "Gợi ý cho trang này",
  results: "Kết quả",
  noMatchingItems: "Không tìm thấy mục nào",
  emptyVaultTitle: "Kho đang trống",
  tryOtherKeyword: "Thử từ khóa khác.",
  emptyVaultHint: "Thêm mục đầu tiên, hoặc nhập dữ liệu trong Cài đặt.",
  welcomeTitle: "Kho bảo mật của bạn",
  welcomeSubtitle: "Chọn một mục để xem chi tiết, hoặc thêm mục mới.",
  importBtn: "Import Proton / Bitwarden",
  syncNow: "Đồng bộ ngay",
  passwordGenerator: "Tạo mật khẩu",
  watchtower: "Watchtower",
  watchtowerAlerts: (n) => `Watchtower (${n} cảnh báo)`,
  settingsAndImport: "Cài đặt",
  lockVault: "Khóa OpenVault",
  pendingSaveTitle: "Lưu mật khẩu này?",
  pendingUpdateTitle: "Cập nhật mật khẩu đã lưu?",
  dismiss: "Lúc khác",
  personalVault: "Cá nhân",
  fillNow: "Điền ngay",
  openAndFill: "Mở và điền",
  itemOptions: "Tùy Chọn Mục",
  editItem: "Sửa mục",
  addFavorite: "Thêm vào yêu thích",
  removeFavorite: "Bỏ yêu thích",
  fillCurrentTab: "Điền vào tab hiện tại",
  restoreFromTrash: "Khôi phục",
  deletePermanently: "Xóa hẳn",
  moveToTrash: "Chuyển vào mục đã xóa",
  inTrash: "Đã xóa",
  largeType: "Phóng To Mật Khẩu",
  showPassword: "Hiện Mật Khẩu",
  hidePassword: "Ẩn Mật Khẩu",
  openWebsite: "Mở Trang Web",
  lastEdited: "Chỉnh Sửa Lần Cuối",
  added: "Đã Thêm",
  customFields: "Trường Tùy Chỉnh",
  deletePermTitle: "Xóa Vĩnh Viễn Mục Này?",
  moveTrashTitle: "Chuyển Vào Thùng Rác?",
  deletePermDesc: (name) => `"${name}" sẽ bị xóa hoàn toàn khỏi server và không thể khôi phục.`,
  moveTrashDesc: (name) => `"${name}" sẽ được chuyển vào Thùng rác. Bạn vẫn có thể khôi phục lại sau.`,
  strengthLabels: {
    0: "Yếu",
    1: "Trung Bình",
    2: "Khá Tốt",
    3: "Mạnh",
    4: "Tuyệt Vời",
  },
  editItemTitle: "Sửa mục",
  newItemTitle: "Thêm mục mới",
  itemNameLabel: "Tên mục *",
  itemNamePlaceholder: "GitHub, Gmail, Ngân Hàng...",
  folderLabel: "Thư mục",
  noFolder: "Chưa phân loại",
  favoriteLabel: "Yêu thích",
  usernameLabel: "Tên đăng nhập / Email",
  passwordLabel: "Mật khẩu",
  generateStrong: "Tạo ngẫu nhiên",
  passwordPlaceholder: "Nhập hoặc tạo mật khẩu",
  totpLabel: "Mã xác thực 2FA",
  totpFieldShortLabel: "Mã xác thực 2FA",
  websitesLabel: "Trang web",
  addWebsite: "Thêm trang web",
  notesLabel: "Ghi chú",
  notesPlaceholder: "Ghi chú bảo mật...",
  addMore: "Thêm trường",
  changeIcon: "Đổi Ảnh",
  resetIcon: "Mặc Định",
  removePasskeyTitle: "Xóa Khóa Truy Cập (Passkey)?",
  removePasskeyDesc: "Passkey này sẽ bị xóa vĩnh viễn khi bạn nhấn Lưu.",
  fieldLabelPlaceholder: "Tên Trường",
  fieldValuePlaceholder: "Nội Dung",
  addRecoveryCodes: "Mã Khôi Phục",
  recoveryCodesTitle: "Mã Khôi Phục",
  pasteAll: "Dán Nhanh",
  clearAll: "Xóa Hết",
  copyAll: "Sao Chép Tất Cả",
  showCodes: "Hiện Mã",
  hideCodes: "Ẩn Mã",
  addSecQuestion: "Câu Hỏi Bảo Mật",
  addText: "Văn Bản (Text)",
  addUrl: "Đường Dẫn (URL)",
  addEmail: "Email",
  addAddress: "Địa Chỉ",
  addDate: "Ngày Tháng",
  addOtp: "Mã 2FA (OTP)",
  addPasswordField: "Mật Khẩu Ẩn",
  addPhone: "Số Điện Thoại",
  watchtowerTitle: "Watchtower",
  vaultHealthScore: "Điểm bảo mật",
  watchtowerLocalNote: (total) =>
    `Phân tích 100% cục bộ trên trình duyệt đối với ${total} tài khoản đăng nhập — không gửi dữ liệu lên mạng.`,
  weakAndReusedCard: "Mật khẩu yếu / trùng",
  weakReusedSummary: (w, r) => `${w} Mật Khẩu Yếu · ${r} Mật Khẩu Dùng Lặp Lại.`,
  twoFaAndPasskeyCard: "2FA & Passkey",
  twoFaPasskeySummary: (t, p) => `${t} Mã TOTP Tích Hợp · ${p} Passkey FIDO2.`,
  unlockHeading: "Mở Khóa",
  enterPinPrompt: "Nhập Mã PIN",
  enterMasterPrompt: "Nhập mật khẩu chính",
  unlocking: "Đang Mở Khóa OpenVault...",
  useMasterPassword: "Dùng mật khẩu chính",
  usePin: (rem) => `Mở Bằng Mã PIN (${rem})`,
  signOut: "Đăng Xuất",
  signOutTitle: "Đăng Xuất Khỏi OpenVault?",
  signOutDesc: "Bộ nhớ đệm mã hóa cục bộ trên trình duyệt này sẽ bị xóa sạch. Dữ liệu trên server vẫn an toàn.",
  pinRestartNotice: "Trình duyệt vừa khởi động lại. Nhập mật khẩu chính một lần để dùng lại mã PIN.",
  settingsTitle: "Cài Đặt",
  settingsTabGeneral: "Giao diện",
  settingsTabAutofill: "Tự động điền",
  settingsTabSecurity: "Bảo mật",
  settingsTabData: "Sao lưu & Khôi phục",
  settingsTabAbout: "Giới thiệu",
  autoSyncActive: "Đang tự động đồng bộ",
  changeAvatar: "Đổi Ảnh",
  removeAvatar: "Xóa",
  appearanceAndLang: "Giao diện",
  themeSystem: "Hệ Thống",
  themeLight: "Sáng",
  themeDark: "Tối",
  languageLabel: "Ngôn Ngữ",
  autofillSection: "Tự Động Điền",
  autosuggestSection: "Tự Động Đề Xuất",
  passkeysSection: "Mã Khóa (Passkeys)",
  browserSection: "Thiết Lập Trình Duyệt",
  securitySection: "Bảo Mật & Mở Khóa",
  backupSection: "Sao lưu & Khôi phục",
  backupEncryptedTitle: "Sao lưu mã hóa (.ovbk)",
  backupEncryptedDesc:
    "Niêm phong ngay trên thiết bị sang định dạng nhị phân chuẩn OVBK:v1 bằng khóa AES-256-GCM dẫn xuất từ vault và gắn chặt với ID tài khoản. Hỗ trợ khôi phục cả tệp .ovbk mới lẫn .ovbk.json cũ.",
  backupEncryptedBtn: "Tải Xuống Tệp .ovbk",
  backupUploadOvbkBtn: "Tải bản sao lưu mã hóa lên",
  backupRestoreBtn: "Khôi Phục Từ .ovbk Hoặc .ovbk.json",
  backupR2ModeClientEncrypted: "OVBK:v1",
  backupR2ModeLegacySnapshot: "Snapshot",
  backupR2DownloadBtn: "Tải về",
  backupR2DownloadPrompt: "Nhập Master Password để tải bản sao lưu R2 này:",
  backupStandardWarning:
    "Snapshot R2 chuẩn: do server tạo từ dữ liệu vault đã lưu. Nó chứa khóa đã bọc và tham số KDF của anh, nên an toàn của nó hoàn toàn phụ thuộc vào việc bucket R2 luôn ở chế độ riêng tư.",
  backupRestored: (folders, ciphers) =>
    `Đã khôi phục ${folders} thư mục và ${ciphers} mục từ bản sao lưu mã hóa.`,
  aboutSection: "Giới Thiệu OpenVault",
  lockNow: "Khóa",
  vaultPlus: "Vault+",
  vaultPlusSubtitle: "Tài liệu riêng tư",
  vaultPlusSetupTitle: "Thiết Lập Vault+",
  vaultPlusSetupDesc: "Lưu giữ CCCD, hộ chiếu, bằng lái xe, hồ sơ y tế, PDF và ảnh riêng tư (tối đa 5 MB/tệp) trong két mã hóa độc lập.",
  vaultPlusCreatePin: "Tạo Mã PIN 6 Số",
  vaultPlusConfirmPin: "Xác Nhận Lại PIN 6 Số",
  vaultPlusRecoveryTitle: "Lưu Ngay Mã Khôi Phục (Recovery Key)",
  vaultPlusRecoveryDesc: "Vault+ dùng khóa mật mã độc lập. Nếu quên mã PIN 6 số, đây là CÁCH DUY NHẤT để khôi phục lại giấy tờ của bạn.",
  vaultPlusRecoverySavedCheck: "Tôi xác nhận đã lưu giữ Recovery Key an toàn ngoại tuyến",
  vaultPlusSaveKit: "Tải tệp .txt",
  vaultPlusLockedTitle: "Vault+ Đang Khóa",
  vaultPlusEnterPin: "Nhập Mã PIN 6 Số Vault+",
  vaultPlusCooldownTitle: "Đang Tạm Khóa 15 Phút",
  vaultPlusRecoveryRequiredTitle: "Đã Khóa PIN Sau 15 Lần Nhập Sai",
  vaultPlusRecoveryRequiredDesc: "Mở khóa bằng PIN đã bị vô hiệu hóa. Hãy dùng Recovery Key để đặt mã mới hoặc xóa toàn bộ dữ liệu Vault+.",
  vaultPlusRecoverCta: "Khôi Phục Bằng Recovery Key",
  vaultPlusWipeCta: "Xóa Hoàn Toàn Dữ Liệu Vault+",
  vaultPlusAddDoc: "Thêm Tài Liệu",
  vaultPlusEmptyTitle: "Két Vault+ Chưa Có Tài Liệu",
  vaultPlusEmptyHint: "Kéo thả PDF hoặc ảnh (<= 5 MB) vào đây để mã hóa và lưu trữ an toàn.",
  vaultPlusLoadErrorTitle: "Không thể kết nối Vault+",
  vaultPlusRetry: "Thử lại",
  vaultPlusReunlockCta: "Khóa & Mở bằng Mật khẩu chính",
  antiPhishingAlert: (savedDomain) =>
    `Cảnh báo giả mạo (Phishing): trang web này giống "${savedDomain}". Đã chặn tự điền.`,
  openSidePanel: "Mở Side Panel",
  accentPaletteTitle: "Màu Chủ Đạo (6 Tùy Chọn)",
  replayTour: "Xem Lại Hướng Dẫn 3 Bước",
  tourSkip: "Bỏ qua",
  tourNext: "Tiếp theo",
  tourDone: "Hoàn tất",
  itemTypeSelectLabel: "Loại mục",
};

export function getStrings(language?: AppLanguage | null): ExtStrings {
  return (language ?? getBrowserLanguage()) === "vi" ? VI : EN;
}

/**
 * Formats an ISO-8601 UTC timestamp from server in the user's local device timezone.
 */
export function formatLocalTimestamp(
  iso: string | null | undefined,
  lang: AppLanguage = getBrowserLanguage(),
): string {
  if (!iso) return "";
  const trimmed = iso.trim();
  const parsed = new Date(trimmed.includes("T") || trimmed.endsWith("Z") ? trimmed : `${trimmed.replace(" ", "T")}Z`);
  if (Number.isNaN(parsed.getTime())) return trimmed;
  return new Intl.DateTimeFormat(lang === "vi" ? "vi-VN" : "en-US", {
    weekday: "short",
    year: "numeric",
    month: "short",
    day: "numeric",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
  }).format(parsed);
}
