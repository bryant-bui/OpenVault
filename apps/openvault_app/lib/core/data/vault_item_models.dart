import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';

/// Top-level grouping matching `spec/vault-item-schema-v2.json`.
enum VaultKindGroup {
  login,
  financial,
  personal,
  developer;

  /// Localized group label. Prefer this over [label].
  String labelL10n(AppLocalizations l10n) => switch (this) {
    VaultKindGroup.login => l10n.vaultKindGroupLogin,
    VaultKindGroup.financial => l10n.vaultKindGroupFinancial,
    VaultKindGroup.personal => l10n.vaultKindGroupPersonal,
    VaultKindGroup.developer => l10n.vaultKindGroupDeveloper,
  };

  IconData get icon => switch (this) {
    VaultKindGroup.login => Symbols.passkey,
    VaultKindGroup.financial => Symbols.account_balance,
    VaultKindGroup.personal => Symbols.badge,
    VaultKindGroup.developer => Symbols.terminal,
  };
}

/// Custom E2EE field schema descriptor from `spec/vault-item-schema-v2.json`.
class VaultFieldSpec {
  const VaultFieldSpec({
    required this.key,
    required this.fieldType,
    required this.labelVi,
    required this.labelEn,
    this.labelL10nKey,
    this.monospace = false,
    this.copyable = true,
    this.required = false,
  });

  final String key;

  /// 0 = text, 1 = hidden/secret, 2 = boolean.
  final int fieldType;
  final String labelVi;
  final String labelEn;

  /// ARB key for the localized label, resolved by [labelL10n].
  /// Null for ad-hoc specs, which fall back to [labelVi]/[labelEn].
  final String? labelL10nKey;
  final bool monospace;
  final bool copyable;
  final bool required;

  bool get isSecret => fieldType == 1;
  bool get isBoolean => fieldType == 2;

  /// Localized field label. Prefer this over [label].
  String labelL10n(AppLocalizations l10n) => switch (labelL10nKey) {
    'vaultFieldOvCardTheme' => l10n.vaultFieldOvCardTheme,
    'vaultFieldOvPin' => l10n.vaultFieldOvPin,
    'vaultFieldBankName' => l10n.vaultFieldBankName,
    'vaultFieldAccountNumber' => l10n.vaultFieldAccountNumber,
    'vaultFieldAccountHolder' => l10n.vaultFieldAccountHolder,
    'vaultFieldBranch' => l10n.vaultFieldBranch,
    'vaultFieldRoutingOrSwift' => l10n.vaultFieldRoutingOrSwift,
    'vaultFieldIban' => l10n.vaultFieldIban,
    'vaultFieldPin' => l10n.vaultFieldPin,
    'vaultFieldNetwork' => l10n.vaultFieldNetwork,
    'vaultFieldTokenStandard' => l10n.vaultFieldTokenStandard,
    'vaultFieldWalletAddress' => l10n.vaultFieldWalletAddress,
    'vaultFieldSeedPhrase' => l10n.vaultFieldSeedPhrase,
    'vaultFieldCryptoPrivateKey' => l10n.vaultFieldCryptoPrivateKey,
    'vaultFieldCryptoPassphrase' => l10n.vaultFieldCryptoPassphrase,
    'vaultFieldIssuer' => l10n.vaultFieldIssuer,
    'vaultFieldMemberId' => l10n.vaultFieldMemberId,
    'vaultFieldTier' => l10n.vaultFieldTier,
    'vaultFieldHolderName' => l10n.vaultFieldHolderName,
    'vaultFieldExpiryDate' => l10n.vaultFieldExpiryDate,
    'vaultFieldBarcodeValue' => l10n.vaultFieldBarcodeValue,
    'vaultFieldBarcodeFormat' => l10n.vaultFieldBarcodeFormat,
    'vaultFieldOvCardBrandColor' => l10n.vaultFieldOvCardBrandColor,
    'vaultFieldPassportNumber' => l10n.vaultFieldPassportNumber,
    'vaultFieldFullName' => l10n.vaultFieldFullName,
    'vaultFieldNationality' => l10n.vaultFieldNationality,
    'vaultFieldDateOfBirth' => l10n.vaultFieldDateOfBirth,
    'vaultFieldGender' => l10n.vaultFieldGender,
    'vaultFieldPlaceOfBirth' => l10n.vaultFieldPlaceOfBirth,
    'vaultFieldIssuingAuthority' => l10n.vaultFieldIssuingAuthority,
    'vaultFieldIssueDate' => l10n.vaultFieldIssueDate,
    'vaultFieldMrz' => l10n.vaultFieldMrz,
    'vaultFieldIdNumber' => l10n.vaultFieldIdNumber,
    'vaultFieldCardType' => l10n.vaultFieldCardType,
    'vaultFieldPlaceOfOrigin' => l10n.vaultFieldPlaceOfOrigin,
    'vaultFieldAddressPermanent' => l10n.vaultFieldAddressPermanent,
    'vaultFieldExpiryDateValidUntil' => l10n.vaultFieldExpiryDateValidUntil,
    'vaultFieldLicenseNumber' => l10n.vaultFieldLicenseNumber,
    'vaultFieldLicenseClass' => l10n.vaultFieldLicenseClass,
    'vaultFieldAddress' => l10n.vaultFieldAddress,
    'vaultFieldBloodType' => l10n.vaultFieldBloodType,
    'vaultFieldHeightWeight' => l10n.vaultFieldHeightWeight,
    'vaultFieldAllergies' => l10n.vaultFieldAllergies,
    'vaultFieldMedications' => l10n.vaultFieldMedications,
    'vaultFieldInsuranceNumber' => l10n.vaultFieldInsuranceNumber,
    'vaultFieldPhysicianName' => l10n.vaultFieldPhysicianName,
    'vaultFieldEmergencyContact' => l10n.vaultFieldEmergencyContact,
    'vaultFieldLicenseKey' => l10n.vaultFieldLicenseKey,
    'vaultFieldVersion' => l10n.vaultFieldVersion,
    'vaultFieldRegisteredEmail' => l10n.vaultFieldRegisteredEmail,
    'vaultFieldPublisher' => l10n.vaultFieldPublisher,
    'vaultFieldPurchaseDate' => l10n.vaultFieldPurchaseDate,
    'vaultFieldRenewalDate' => l10n.vaultFieldRenewalDate,
    'vaultFieldKeyType' => l10n.vaultFieldKeyType,
    'vaultFieldComment' => l10n.vaultFieldComment,
    'vaultFieldPublicKey' => l10n.vaultFieldPublicKey,
    'vaultFieldPrivateKey' => l10n.vaultFieldPrivateKey,
    'vaultFieldPassphrase' => l10n.vaultFieldPassphrase,
    'vaultFieldFingerprint' => l10n.vaultFieldFingerprint,
    'vaultFieldProvider' => l10n.vaultFieldProvider,
    'vaultFieldApiKey' => l10n.vaultFieldApiKey,
    'vaultFieldApiSecret' => l10n.vaultFieldApiSecret,
    'vaultFieldBaseUrl' => l10n.vaultFieldBaseUrl,
    'vaultFieldScopes' => l10n.vaultFieldScopes,
    'vaultFieldEnvironment' => l10n.vaultFieldEnvironment,
    'vaultFieldHostname' => l10n.vaultFieldHostname,
    'vaultFieldPort' => l10n.vaultFieldPort,
    'vaultFieldUsername' => l10n.vaultFieldUsername,
    'vaultFieldPassword' => l10n.vaultFieldPassword,
    'vaultFieldSshKeyRef' => l10n.vaultFieldSshKeyRef,
    'vaultFieldOs' => l10n.vaultFieldOs,
    'vaultFieldRegion' => l10n.vaultFieldRegion,
    'vaultFieldSsid' => l10n.vaultFieldSsid,
    'vaultFieldWifiPassword' => l10n.vaultFieldWifiPassword,
    'vaultFieldSecurityType' => l10n.vaultFieldSecurityType,
    'vaultFieldRouterIp' => l10n.vaultFieldRouterIp,
    'vaultFieldFrequencyBand' => l10n.vaultFieldFrequencyBand,
    'vaultFieldRouterAdminPassword' => l10n.vaultFieldRouterAdminPassword,
    'vaultFieldHiddenSsid' => l10n.vaultFieldHiddenSsid,
    _ => l10n.localeName == 'vi' ? labelVi : labelEn,
  };
}

/// All 16 canonical `_ov_kind` types backed by Bitwarden CipherType 1/2/3/4.
enum VaultItemKind {
  login(
    wireId: 'login',
    baseCipherType: 1,
    group: VaultKindGroup.login,
    icon: Symbols.passkey,
    labelVi: 'Đăng nhập',
    labelEn: 'Login',
  ),
  paymentCard(
    wireId: 'payment_card',
    baseCipherType: 3,
    group: VaultKindGroup.financial,
    icon: Symbols.credit_card,
    labelVi: 'Thẻ thanh toán',
    labelEn: 'Payment Card',
  ),
  bankAccount(
    wireId: 'bank_account',
    baseCipherType: 2,
    group: VaultKindGroup.financial,
    icon: Symbols.account_balance,
    labelVi: 'Tài khoản ngân hàng',
    labelEn: 'Bank Account',
  ),
  cryptoWallet(
    wireId: 'crypto_wallet',
    baseCipherType: 2,
    group: VaultKindGroup.financial,
    icon: Symbols.account_balance_wallet,
    labelVi: 'Ví tiền điện tử',
    labelEn: 'Crypto Wallet',
  ),
  membershipCard(
    wireId: 'membership_card',
    baseCipherType: 2,
    group: VaultKindGroup.financial,
    icon: Symbols.loyalty,
    labelVi: 'Thẻ thành viên',
    labelEn: 'Membership Card',
  ),
  passport(
    wireId: 'passport',
    baseCipherType: 2,
    secureNoteType: 2,
    group: VaultKindGroup.personal,
    icon: Symbols.menu_book,
    labelVi: 'Hộ chiếu',
    labelEn: 'Passport',
  ),
  idCard(
    wireId: 'id_card',
    baseCipherType: 2,
    secureNoteType: 3,
    group: VaultKindGroup.personal,
    icon: Symbols.badge,
    labelVi: 'CCCD / ID Card',
    labelEn: 'ID Card',
  ),
  driverLicense(
    wireId: 'driver_license',
    baseCipherType: 2,
    group: VaultKindGroup.personal,
    icon: Symbols.directions_car,
    labelVi: 'Bằng lái xe',
    labelEn: "Driver's License",
  ),
  medicalRecord(
    wireId: 'medical_record',
    baseCipherType: 2,
    group: VaultKindGroup.personal,
    icon: Symbols.medical_information,
    labelVi: 'Hồ sơ y tế',
    labelEn: 'Medical Record',
  ),
  secureNote(
    wireId: 'secure_note',
    baseCipherType: 2,
    secureNoteType: 0,
    group: VaultKindGroup.personal,
    icon: Symbols.description,
    labelVi: 'Ghi chú bảo mật',
    labelEn: 'Secure Note',
  ),
  identity(
    wireId: 'identity',
    baseCipherType: 4,
    group: VaultKindGroup.personal,
    icon: Symbols.person,
    labelVi: 'Danh tính',
    labelEn: 'Identity',
  ),
  softwareLicense(
    wireId: 'software_license',
    baseCipherType: 2,
    secureNoteType: 1,
    group: VaultKindGroup.developer,
    icon: Symbols.terminal,
    labelVi: 'Mã phần mềm',
    labelEn: 'Software License',
  ),
  sshKey(
    wireId: 'ssh_key',
    baseCipherType: 2,
    group: VaultKindGroup.developer,
    icon: Symbols.key,
    labelVi: 'SSH Key',
    labelEn: 'SSH Key',
  ),
  apiCredential(
    wireId: 'api_credential',
    baseCipherType: 2,
    group: VaultKindGroup.developer,
    icon: Symbols.api,
    labelVi: 'API Credential',
    labelEn: 'API Credential',
  ),
  server(
    wireId: 'server',
    baseCipherType: 2,
    group: VaultKindGroup.developer,
    icon: Symbols.dns,
    labelVi: 'Máy chủ (Server)',
    labelEn: 'Server',
  ),
  wifi(
    wireId: 'wifi',
    baseCipherType: 2,
    group: VaultKindGroup.developer,
    icon: Symbols.wifi,
    labelVi: 'Mạng Wi-Fi',
    labelEn: 'Wi-Fi Network',
  );

  const VaultItemKind({
    required this.wireId,
    required this.baseCipherType,
    this.secureNoteType = 0,
    required this.group,
    required this.icon,
    required this.labelVi,
    required this.labelEn,
  });

  final String wireId;
  final int baseCipherType;
  final int secureNoteType;
  final VaultKindGroup group;
  final IconData icon;
  final String labelVi;
  final String labelEn;

  /// Localized kind label. Prefer this over [label].
  String labelL10n(AppLocalizations l10n) => switch (this) {
    VaultItemKind.login => l10n.vaultKindLogin,
    VaultItemKind.paymentCard => l10n.vaultKindPaymentCard,
    VaultItemKind.bankAccount => l10n.vaultKindBankAccount,
    VaultItemKind.cryptoWallet => l10n.vaultKindCryptoWallet,
    VaultItemKind.membershipCard => l10n.vaultKindMembershipCard,
    VaultItemKind.passport => l10n.vaultKindPassport,
    VaultItemKind.idCard => l10n.vaultKindIdCard,
    VaultItemKind.driverLicense => l10n.vaultKindDriverLicense,
    VaultItemKind.medicalRecord => l10n.vaultKindMedicalRecord,
    VaultItemKind.secureNote => l10n.vaultKindSecureNote,
    VaultItemKind.identity => l10n.vaultKindIdentity,
    VaultItemKind.softwareLicense => l10n.vaultKindSoftwareLicense,
    VaultItemKind.sshKey => l10n.vaultKindSshKey,
    VaultItemKind.apiCredential => l10n.vaultKindApiCredential,
    VaultItemKind.server => l10n.vaultKindServer,
    VaultItemKind.wifi => l10n.vaultKindWifi,
  };

  static VaultItemKind fromWireId(String? wireId) {
    if (wireId == null) return VaultItemKind.login;
    for (final kind in VaultItemKind.values) {
      if (kind.wireId == wireId) return kind;
    }
    return VaultItemKind.login;
  }

  /// Resolves legacy items missing `_ov_kind` per `spec/vault-item-schema-v2.json`.
  static VaultItemKind resolve({
    required int cipherType,
    int? secureNoteType,
    String? ovKind,
  }) {
    if (ovKind != null && ovKind.isNotEmpty) {
      for (final kind in VaultItemKind.values) {
        if (kind.wireId == ovKind) return kind;
      }
    }
    return switch (cipherType) {
      1 => VaultItemKind.login,
      3 => VaultItemKind.paymentCard,
      4 => VaultItemKind.identity,
      2 => switch (secureNoteType) {
        1 => VaultItemKind.softwareLicense,
        2 => VaultItemKind.passport,
        3 => VaultItemKind.idCard,
        _ => VaultItemKind.secureNote,
      },
      _ => VaultItemKind.secureNote,
    };
  }

  List<VaultFieldSpec> get schemaFields => switch (this) {
    VaultItemKind.login => const [],
    VaultItemKind.paymentCard => const [
      VaultFieldSpec(
        key: '_ov_card_theme',
        fieldType: 1,
        labelVi: 'Giao diện thẻ',
        labelEn: 'Card Theme',
        labelL10nKey: 'vaultFieldOvCardTheme',
        copyable: false,
      ),
      VaultFieldSpec(
        key: '_ov_pin',
        fieldType: 1,
        labelVi: 'Mã PIN thẻ',
        labelEn: 'Card PIN',
        labelL10nKey: 'vaultFieldOvPin',
        monospace: true,
      ),
    ],
    VaultItemKind.bankAccount => const [
      VaultFieldSpec(
        key: 'bank_name',
        fieldType: 0,
        labelVi: 'Tên ngân hàng',
        labelEn: 'Bank Name',
        labelL10nKey: 'vaultFieldBankName',
        required: true,
      ),
      VaultFieldSpec(
        key: 'account_number',
        fieldType: 1,
        labelVi: 'Số tài khoản',
        labelEn: 'Account Number',
        labelL10nKey: 'vaultFieldAccountNumber',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'account_holder',
        fieldType: 0,
        labelVi: 'Tên chủ tài khoản',
        labelEn: 'Account Holder',
        labelL10nKey: 'vaultFieldAccountHolder',
      ),
      VaultFieldSpec(
        key: 'branch',
        fieldType: 0,
        labelVi: 'Chi nhánh',
        labelEn: 'Branch',
        labelL10nKey: 'vaultFieldBranch',
      ),
      VaultFieldSpec(
        key: 'routing_or_swift',
        fieldType: 0,
        labelVi: 'Mã SWIFT / Routing',
        labelEn: 'SWIFT / Routing Number',
        labelL10nKey: 'vaultFieldRoutingOrSwift',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'iban',
        fieldType: 0,
        labelVi: 'Số IBAN',
        labelEn: 'IBAN',
        labelL10nKey: 'vaultFieldIban',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'pin',
        fieldType: 1,
        labelVi: 'Mã PIN',
        labelEn: 'PIN',
        labelL10nKey: 'vaultFieldPin',
        monospace: true,
      ),
    ],
    VaultItemKind.cryptoWallet => const [
      VaultFieldSpec(
        key: 'network',
        fieldType: 0,
        labelVi: 'Mạng lưới / Chuỗi',
        labelEn: 'Network / Chain',
        labelL10nKey: 'vaultFieldNetwork',
      ),
      VaultFieldSpec(
        key: 'token_standard',
        fieldType: 0,
        labelVi: 'Chuẩn token',
        labelEn: 'Token Standard',
        labelL10nKey: 'vaultFieldTokenStandard',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'wallet_address',
        fieldType: 0,
        labelVi: 'Địa chỉ ví',
        labelEn: 'Wallet Address',
        labelL10nKey: 'vaultFieldWalletAddress',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'seed_phrase',
        fieldType: 1,
        labelVi: 'Cụm từ khôi phục (Seed Phrase)',
        labelEn: 'Seed Phrase',
        labelL10nKey: 'vaultFieldSeedPhrase',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'private_key',
        fieldType: 1,
        labelVi: 'Khóa riêng tư (Private Key)',
        labelEn: 'Private Key',
        labelL10nKey: 'vaultFieldCryptoPrivateKey',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'passphrase',
        fieldType: 1,
        labelVi: 'Mật khẩu bổ sung (Passphrase)',
        labelEn: 'Passphrase',
        labelL10nKey: 'vaultFieldCryptoPassphrase',
        monospace: true,
      ),
    ],
    VaultItemKind.membershipCard => const [
      VaultFieldSpec(
        key: 'issuer',
        fieldType: 0,
        labelVi: 'Đơn vị phát hành',
        labelEn: 'Issuer',
        labelL10nKey: 'vaultFieldIssuer',
      ),
      VaultFieldSpec(
        key: 'member_id',
        fieldType: 0,
        labelVi: 'Mã thành viên',
        labelEn: 'Member ID',
        labelL10nKey: 'vaultFieldMemberId',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'tier',
        fieldType: 0,
        labelVi: 'Hạng thẻ',
        labelEn: 'Tier',
        labelL10nKey: 'vaultFieldTier',
      ),
      VaultFieldSpec(
        key: 'holder_name',
        fieldType: 0,
        labelVi: 'Tên chủ thẻ',
        labelEn: 'Cardholder Name',
        labelL10nKey: 'vaultFieldHolderName',
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Ngày hết hạn',
        labelEn: 'Expiry Date',
        labelL10nKey: 'vaultFieldExpiryDate',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'barcode_value',
        fieldType: 0,
        labelVi: 'Giá trị mã vạch / QR',
        labelEn: 'Barcode / QR Value',
        labelL10nKey: 'vaultFieldBarcodeValue',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'barcode_format',
        fieldType: 0,
        labelVi: 'Định dạng mã',
        labelEn: 'Barcode Format',
        labelL10nKey: 'vaultFieldBarcodeFormat',
        copyable: false,
      ),
      VaultFieldSpec(
        key: '_ov_card_brand_color',
        fieldType: 1,
        labelVi: 'Màu thương hiệu thẻ',
        labelEn: 'Card Brand Color',
        labelL10nKey: 'vaultFieldOvCardBrandColor',
        monospace: true,
        copyable: false,
      ),
    ],
    VaultItemKind.passport => const [
      VaultFieldSpec(
        key: 'passport_number',
        fieldType: 1,
        labelVi: 'Số hộ chiếu',
        labelEn: 'Passport Number',
        labelL10nKey: 'vaultFieldPassportNumber',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'full_name',
        fieldType: 0,
        labelVi: 'Họ và tên',
        labelEn: 'Full Name',
        labelL10nKey: 'vaultFieldFullName',
        required: true,
      ),
      VaultFieldSpec(
        key: 'nationality',
        fieldType: 0,
        labelVi: 'Quốc tịch',
        labelEn: 'Nationality',
        labelL10nKey: 'vaultFieldNationality',
      ),
      VaultFieldSpec(
        key: 'date_of_birth',
        fieldType: 0,
        labelVi: 'Ngày sinh',
        labelEn: 'Date of Birth',
        labelL10nKey: 'vaultFieldDateOfBirth',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'gender',
        fieldType: 0,
        labelVi: 'Giới tính',
        labelEn: 'Gender',
        labelL10nKey: 'vaultFieldGender',
      ),
      VaultFieldSpec(
        key: 'place_of_birth',
        fieldType: 0,
        labelVi: 'Nơi sinh',
        labelEn: 'Place of Birth',
        labelL10nKey: 'vaultFieldPlaceOfBirth',
      ),
      VaultFieldSpec(
        key: 'issuing_authority',
        fieldType: 0,
        labelVi: 'Nơi cấp',
        labelEn: 'Issuing Authority',
        labelL10nKey: 'vaultFieldIssuingAuthority',
      ),
      VaultFieldSpec(
        key: 'issue_date',
        fieldType: 0,
        labelVi: 'Ngày cấp',
        labelEn: 'Issue Date',
        labelL10nKey: 'vaultFieldIssueDate',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Ngày hết hạn',
        labelEn: 'Expiry Date',
        labelL10nKey: 'vaultFieldExpiryDate',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'mrz',
        fieldType: 1,
        labelVi: 'Mã MRZ',
        labelEn: 'MRZ',
        labelL10nKey: 'vaultFieldMrz',
        monospace: true,
      ),
    ],
    VaultItemKind.idCard => const [
      VaultFieldSpec(
        key: 'id_number',
        fieldType: 1,
        labelVi: 'Số CCCD / Định danh',
        labelEn: 'ID Number',
        labelL10nKey: 'vaultFieldIdNumber',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'card_type',
        fieldType: 0,
        labelVi: 'Loại thẻ',
        labelEn: 'Card Type',
        labelL10nKey: 'vaultFieldCardType',
      ),
      VaultFieldSpec(
        key: 'full_name',
        fieldType: 0,
        labelVi: 'Họ và tên',
        labelEn: 'Full Name',
        labelL10nKey: 'vaultFieldFullName',
        required: true,
      ),
      VaultFieldSpec(
        key: 'date_of_birth',
        fieldType: 0,
        labelVi: 'Ngày sinh',
        labelEn: 'Date of Birth',
        labelL10nKey: 'vaultFieldDateOfBirth',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'gender',
        fieldType: 0,
        labelVi: 'Giới tính',
        labelEn: 'Gender',
        labelL10nKey: 'vaultFieldGender',
      ),
      VaultFieldSpec(
        key: 'place_of_origin',
        fieldType: 0,
        labelVi: 'Quê quán',
        labelEn: 'Place of Origin',
        labelL10nKey: 'vaultFieldPlaceOfOrigin',
      ),
      VaultFieldSpec(
        key: 'address',
        fieldType: 0,
        labelVi: 'Nơi thường trú',
        labelEn: 'Permanent Address',
        labelL10nKey: 'vaultFieldAddressPermanent',
      ),
      VaultFieldSpec(
        key: 'issue_date',
        fieldType: 0,
        labelVi: 'Ngày cấp',
        labelEn: 'Issue Date',
        labelL10nKey: 'vaultFieldIssueDate',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Có giá trị đến',
        labelEn: 'Expiry Date',
        labelL10nKey: 'vaultFieldExpiryDateValidUntil',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'issuing_authority',
        fieldType: 0,
        labelVi: 'Nơi cấp',
        labelEn: 'Issuing Authority',
        labelL10nKey: 'vaultFieldIssuingAuthority',
      ),
    ],
    VaultItemKind.driverLicense => const [
      VaultFieldSpec(
        key: 'license_number',
        fieldType: 1,
        labelVi: 'Số giấy phép',
        labelEn: 'License Number',
        labelL10nKey: 'vaultFieldLicenseNumber',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'full_name',
        fieldType: 0,
        labelVi: 'Họ và tên',
        labelEn: 'Full Name',
        labelL10nKey: 'vaultFieldFullName',
        required: true,
      ),
      VaultFieldSpec(
        key: 'license_class',
        fieldType: 0,
        labelVi: 'Hạng bằng',
        labelEn: 'License Class',
        labelL10nKey: 'vaultFieldLicenseClass',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'date_of_birth',
        fieldType: 0,
        labelVi: 'Ngày sinh',
        labelEn: 'Date of Birth',
        labelL10nKey: 'vaultFieldDateOfBirth',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'nationality',
        fieldType: 0,
        labelVi: 'Quốc tịch',
        labelEn: 'Nationality',
        labelL10nKey: 'vaultFieldNationality',
      ),
      VaultFieldSpec(
        key: 'address',
        fieldType: 0,
        labelVi: 'Nơi cư trú',
        labelEn: 'Address',
        labelL10nKey: 'vaultFieldAddress',
      ),
      VaultFieldSpec(
        key: 'issue_date',
        fieldType: 0,
        labelVi: 'Ngày cấp',
        labelEn: 'Issue Date',
        labelL10nKey: 'vaultFieldIssueDate',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Ngày hết hạn',
        labelEn: 'Expiry Date',
        labelL10nKey: 'vaultFieldExpiryDate',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'issuing_authority',
        fieldType: 0,
        labelVi: 'Nơi cấp',
        labelEn: 'Issuing Authority',
        labelL10nKey: 'vaultFieldIssuingAuthority',
      ),
    ],
    VaultItemKind.medicalRecord => const [
      VaultFieldSpec(
        key: 'blood_type',
        fieldType: 0,
        labelVi: 'Nhóm máu',
        labelEn: 'Blood Type',
        labelL10nKey: 'vaultFieldBloodType',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'height_weight',
        fieldType: 0,
        labelVi: 'Chiều cao · Cân nặng',
        labelEn: 'Height & Weight',
        labelL10nKey: 'vaultFieldHeightWeight',
      ),
      VaultFieldSpec(
        key: 'allergies',
        fieldType: 0,
        labelVi: 'Dị ứng',
        labelEn: 'Allergies',
        labelL10nKey: 'vaultFieldAllergies',
      ),
      VaultFieldSpec(
        key: 'medications',
        fieldType: 0,
        labelVi: 'Thuốc đang dùng',
        labelEn: 'Medications',
        labelL10nKey: 'vaultFieldMedications',
      ),
      VaultFieldSpec(
        key: 'insurance_number',
        fieldType: 1,
        labelVi: 'Số BHYT',
        labelEn: 'Insurance Number',
        labelL10nKey: 'vaultFieldInsuranceNumber',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'physician_name',
        fieldType: 0,
        labelVi: 'Bác sĩ điều trị',
        labelEn: 'Physician',
        labelL10nKey: 'vaultFieldPhysicianName',
      ),
      VaultFieldSpec(
        key: 'emergency_contact',
        fieldType: 0,
        labelVi: 'Liên hệ khẩn cấp',
        labelEn: 'Emergency Contact',
        labelL10nKey: 'vaultFieldEmergencyContact',
        monospace: true,
      ),
    ],
    VaultItemKind.secureNote => const [],
    VaultItemKind.identity => const [],
    VaultItemKind.softwareLicense => const [
      VaultFieldSpec(
        key: 'license_key',
        fieldType: 1,
        labelVi: 'Khóa bản quyền (License Key)',
        labelEn: 'License Key',
        labelL10nKey: 'vaultFieldLicenseKey',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'version',
        fieldType: 0,
        labelVi: 'Phiên bản',
        labelEn: 'Version',
        labelL10nKey: 'vaultFieldVersion',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'registered_email',
        fieldType: 0,
        labelVi: 'Email đăng ký',
        labelEn: 'Registered Email',
        labelL10nKey: 'vaultFieldRegisteredEmail',
      ),
      VaultFieldSpec(
        key: 'publisher',
        fieldType: 0,
        labelVi: 'Nhà phát hành',
        labelEn: 'Publisher',
        labelL10nKey: 'vaultFieldPublisher',
      ),
      VaultFieldSpec(
        key: 'purchase_date',
        fieldType: 0,
        labelVi: 'Ngày mua',
        labelEn: 'Purchase Date',
        labelL10nKey: 'vaultFieldPurchaseDate',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'renewal_date',
        fieldType: 0,
        labelVi: 'Ngày gia hạn',
        labelEn: 'Renewal Date',
        labelL10nKey: 'vaultFieldRenewalDate',
        monospace: true,
      ),
    ],
    VaultItemKind.sshKey => const [
      VaultFieldSpec(
        key: 'key_type',
        fieldType: 0,
        labelVi: 'Thuật toán',
        labelEn: 'Key Type',
        labelL10nKey: 'vaultFieldKeyType',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'comment',
        fieldType: 0,
        labelVi: 'Nhãn (Comment)',
        labelEn: 'Comment',
        labelL10nKey: 'vaultFieldComment',
      ),
      VaultFieldSpec(
        key: 'public_key',
        fieldType: 0,
        labelVi: 'Public Key',
        labelEn: 'Public Key',
        labelL10nKey: 'vaultFieldPublicKey',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'private_key',
        fieldType: 1,
        labelVi: 'Private Key',
        labelEn: 'Private Key',
        labelL10nKey: 'vaultFieldPrivateKey',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'passphrase',
        fieldType: 1,
        labelVi: 'Passphrase',
        labelEn: 'Passphrase',
        labelL10nKey: 'vaultFieldPassphrase',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'fingerprint',
        fieldType: 0,
        labelVi: 'Dấu vân tay (Fingerprint)',
        labelEn: 'Fingerprint',
        labelL10nKey: 'vaultFieldFingerprint',
        monospace: true,
      ),
    ],
    VaultItemKind.apiCredential => const [
      VaultFieldSpec(
        key: 'provider',
        fieldType: 0,
        labelVi: 'Nhà cung cấp',
        labelEn: 'Provider',
        labelL10nKey: 'vaultFieldProvider',
      ),
      VaultFieldSpec(
        key: 'api_key',
        fieldType: 1,
        labelVi: 'API Key / Client ID',
        labelEn: 'API Key / Client ID',
        labelL10nKey: 'vaultFieldApiKey',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'api_secret',
        fieldType: 1,
        labelVi: 'API Secret / Token',
        labelEn: 'API Secret / Token',
        labelL10nKey: 'vaultFieldApiSecret',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'base_url',
        fieldType: 0,
        labelVi: 'Endpoint / Base URL',
        labelEn: 'Endpoint / Base URL',
        labelL10nKey: 'vaultFieldBaseUrl',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'scopes',
        fieldType: 0,
        labelVi: 'Phạm vi quyền (Scopes)',
        labelEn: 'Scopes',
        labelL10nKey: 'vaultFieldScopes',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'environment',
        fieldType: 0,
        labelVi: 'Môi trường',
        labelEn: 'Environment',
        labelL10nKey: 'vaultFieldEnvironment',
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Ngày hết hạn',
        labelEn: 'Expiry Date',
        labelL10nKey: 'vaultFieldExpiryDate',
        monospace: true,
      ),
    ],
    VaultItemKind.server => const [
      VaultFieldSpec(
        key: 'hostname',
        fieldType: 0,
        labelVi: 'Hostname / Địa chỉ IP',
        labelEn: 'Hostname / IP Address',
        labelL10nKey: 'vaultFieldHostname',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'port',
        fieldType: 0,
        labelVi: 'Cổng (Port)',
        labelEn: 'Port',
        labelL10nKey: 'vaultFieldPort',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'username',
        fieldType: 0,
        labelVi: 'Tên đăng nhập',
        labelEn: 'Username',
        labelL10nKey: 'vaultFieldUsername',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'password',
        fieldType: 1,
        labelVi: 'Mật khẩu',
        labelEn: 'Password',
        labelL10nKey: 'vaultFieldPassword',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'ssh_key_ref',
        fieldType: 0,
        labelVi: 'SSH Key liên kết',
        labelEn: 'Linked SSH Key',
        labelL10nKey: 'vaultFieldSshKeyRef',
        monospace: true,
        copyable: false,
      ),
      VaultFieldSpec(
        key: 'os',
        fieldType: 0,
        labelVi: 'Hệ điều hành',
        labelEn: 'Operating System',
        labelL10nKey: 'vaultFieldOs',
      ),
      VaultFieldSpec(
        key: 'region',
        fieldType: 0,
        labelVi: 'Khu vực',
        labelEn: 'Region',
        labelL10nKey: 'vaultFieldRegion',
      ),
    ],
    VaultItemKind.wifi => const [
      VaultFieldSpec(
        key: 'ssid',
        fieldType: 0,
        labelVi: 'Tên mạng (SSID)',
        labelEn: 'Network Name (SSID)',
        labelL10nKey: 'vaultFieldSsid',
        required: true,
      ),
      VaultFieldSpec(
        key: 'password',
        fieldType: 1,
        labelVi: 'Mật khẩu Wi-Fi',
        labelEn: 'Wi-Fi Password',
        labelL10nKey: 'vaultFieldWifiPassword',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'security_type',
        fieldType: 0,
        labelVi: 'Chuẩn bảo mật',
        labelEn: 'Security Type',
        labelL10nKey: 'vaultFieldSecurityType',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'router_ip',
        fieldType: 0,
        labelVi: 'IP Router',
        labelEn: 'Router IP',
        labelL10nKey: 'vaultFieldRouterIp',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'frequency_band',
        fieldType: 0,
        labelVi: 'Băng tần',
        labelEn: 'Frequency Band',
        labelL10nKey: 'vaultFieldFrequencyBand',
      ),
      VaultFieldSpec(
        key: 'router_admin_password',
        fieldType: 1,
        labelVi: 'Mật khẩu Admin Router',
        labelEn: 'Router Admin Password',
        labelL10nKey: 'vaultFieldRouterAdminPassword',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'hidden_ssid',
        fieldType: 2,
        labelVi: 'Mạng ẩn (Hidden SSID)',
        labelEn: 'Hidden Network',
        labelL10nKey: 'vaultFieldHiddenSsid',
        copyable: false,
      ),
    ],
  };
}

class VaultFolder {
  const VaultFolder({required this.id, required this.name, this.revisionDate});

  final String id;
  final String name;
  final String? revisionDate;
}

class VaultCustomField {
  const VaultCustomField({
    required this.name,
    required this.value,
    this.type = 0,
  });

  final String name;
  final String value;

  /// 0 = text, 1 = hidden, 2 = boolean.
  final int type;

  VaultCustomField copyWith({String? name, String? value, int? type}) {
    return VaultCustomField(
      name: name ?? this.name,
      value: value ?? this.value,
      type: type ?? this.type,
    );
  }
}

/// One Bitwarden-compatible FIDO2 credential (`login.fido2Credentials[]`).
/// [keyValue] is the base64url PKCS#8 ES256 private key; it only ever
/// exists decrypted in RAM while the vault is unlocked (and in the
/// in-RAM autofill snapshot pushed to native), never on disk plaintext.
class VaultPasskeySummary {
  const VaultPasskeySummary({
    required this.credentialId,
    required this.rpId,
    required this.userName,
    this.creationDate,
    this.counter = 0,
    this.keyValue = '',
    this.userHandle = '',
    this.rpName = '',
    this.userDisplayName = '',
    this.discoverable = true,
  });

  /// Base64url credential id.
  final String credentialId;
  final String rpId;
  final String userName;
  final String? creationDate;
  final int counter;
  final String keyValue;

  /// Base64url user handle from creation options.
  final String userHandle;
  final String rpName;
  final String userDisplayName;
  final bool discoverable;

  VaultPasskeySummary copyWith({int? counter}) {
    return VaultPasskeySummary(
      credentialId: credentialId,
      rpId: rpId,
      userName: userName,
      creationDate: creationDate,
      counter: counter ?? this.counter,
      keyValue: keyValue,
      userHandle: userHandle,
      rpName: rpName,
      userDisplayName: userDisplayName,
      discoverable: discoverable,
    );
  }
}

class VaultItem {
  const VaultItem({
    required this.id,
    required this.kind,
    required this.name,
    this.folderId,
    this.favorite = false,
    this.notes,
    this.username,
    this.password,
    this.totp,
    this.uris = const [],
    this.passkeys = const [],
    this.cardHolderName,
    this.cardNumber,
    this.cardBrand,
    this.cardExpMonth,
    this.cardExpYear,
    this.cardCode,
    this.identityFirstName,
    this.identityLastName,
    this.identityEmail,
    this.identityPhone,
    this.identityAddress,
    this.identityCountry,
    this.customFields = const [],
    this.creationDate,
    this.revisionDate,
    this.deletedDate,
    this.ovIcon,
    this.allowSubdomain = false,
    this.rawEncryptedJson,
  });

  final String id;
  final VaultItemKind kind;
  final String name;
  final String? folderId;
  final bool favorite;
  final String? notes;

  // Login fields
  final String? username;
  final String? password;
  final String? totp;
  final List<String> uris;
  final List<VaultPasskeySummary> passkeys;

  // Card fields
  final String? cardHolderName;
  final String? cardNumber;
  final String? cardBrand;
  final String? cardExpMonth;
  final String? cardExpYear;
  final String? cardCode;

  // Identity fields
  final String? identityFirstName;
  final String? identityLastName;
  final String? identityEmail;
  final String? identityPhone;
  final String? identityAddress;
  final String? identityCountry;

  // Schema v2 custom fields
  final List<VaultCustomField> customFields;
  final String? creationDate;
  final String? revisionDate;
  final String? deletedDate;
  final String? ovIcon;
  final bool allowSubdomain;
  final Map<String, dynamic>? rawEncryptedJson;

  bool get isDeleted => deletedDate != null && deletedDate!.isNotEmpty;

  bool get hasTotp => totp != null && totp!.trim().isNotEmpty;

  bool get hasPasskey => passkeys.isNotEmpty;

  String? fieldValue(String key) {
    for (final field in customFields) {
      if (field.name == key) return field.value;
    }
    return null;
  }

  String? get primaryDomain {
    // Favicons only make sense for login/web items; other kinds
    // (passport, card, note, …) show their kind icon instead.
    if (kind != VaultItemKind.login) return null;
    for (final uri in uris) {
      final parsed = Uri.tryParse(uri.contains('://') ? uri : 'https://$uri');
      if (parsed != null && parsed.host.isNotEmpty) {
        return parsed.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
      }
    }
    final n = name.trim().toLowerCase();
    if (RegExp(r'^[a-z0-9-]+\.[a-z]{2,}$').hasMatch(n)) return n;
    const known = {
      'zalo': 'zalo.me',
      'cloudflare': 'cloudflare.com',
      'facebook': 'facebook.com',
      'google': 'google.com',
      'github': 'github.com',
      'apple': 'apple.com',
      'adobe': 'adobe.com',
      'microsoft': 'microsoft.com',
      'amazon': 'amazon.com',
      'netflix': 'netflix.com',
      'spotify': 'spotify.com',
      'telegram': 'telegram.org',
      'whatsapp': 'whatsapp.com',
      'instagram': 'instagram.com',
      'tiktok': 'tiktok.com',
      'youtube': 'youtube.com',
    };
    return known[n];
  }

  /// Localized subtitle (falls back to the kind label). Prefer this
  /// over [subtitle].
  String subtitleL10n(AppLocalizations l10n) {
    return switch (kind) {
      VaultItemKind.login =>
        username?.isNotEmpty == true
            ? username!
            : (primaryDomain ?? kind.labelL10n(l10n)),
      VaultItemKind.paymentCard =>
        cardNumber != null && cardNumber!.length >= 4
            ? '${cardBrand ?? "Card"} •••• ${cardNumber!.substring(cardNumber!.length - 4)}'
            : (cardHolderName ?? kind.labelL10n(l10n)),
      VaultItemKind.identity =>
        identityEmail ??
            '${identityFirstName ?? ''} ${identityLastName ?? ''}'.trim(),
      VaultItemKind.membershipCard =>
        fieldValue('issuer') ?? fieldValue('member_id') ?? kind.labelL10n(l10n),
      VaultItemKind.bankAccount =>
        fieldValue('bank_name') ?? kind.labelL10n(l10n),
      VaultItemKind.cryptoWallet =>
        fieldValue('network') ??
            fieldValue('wallet_address') ??
            kind.labelL10n(l10n),
      VaultItemKind.wifi => fieldValue('ssid') ?? kind.labelL10n(l10n),
      VaultItemKind.server => fieldValue('hostname') ?? kind.labelL10n(l10n),
      VaultItemKind.apiCredential =>
        fieldValue('provider') ?? kind.labelL10n(l10n),
      VaultItemKind.passport ||
      VaultItemKind.idCard ||
      VaultItemKind.driverLicense =>
        fieldValue('full_name') ?? kind.labelL10n(l10n),
      VaultItemKind.softwareLicense =>
        fieldValue('publisher') ?? kind.labelL10n(l10n),
      VaultItemKind.sshKey =>
        fieldValue('key_type') ?? fieldValue('comment') ?? kind.labelL10n(l10n),
      VaultItemKind.medicalRecord =>
        fieldValue('blood_type') ?? kind.labelL10n(l10n),
      VaultItemKind.secureNote =>
        notes?.trim().split('\n').firstOrNull ?? kind.labelL10n(l10n),
    };
  }

  VaultItem copyWith({
    String? id,
    VaultItemKind? kind,
    String? name,
    String? folderId,
    bool clearFolder = false,
    bool? favorite,
    String? notes,
    String? username,
    String? password,
    String? totp,
    List<String>? uris,
    List<VaultPasskeySummary>? passkeys,
    String? cardHolderName,
    String? cardNumber,
    String? cardBrand,
    String? cardExpMonth,
    String? cardExpYear,
    String? cardCode,
    String? identityFirstName,
    String? identityLastName,
    String? identityEmail,
    String? identityPhone,
    String? identityAddress,
    String? identityCountry,
    List<VaultCustomField>? customFields,
    String? creationDate,
    String? revisionDate,
    String? deletedDate,
    bool clearDeletedDate = false,
    String? ovIcon,
    bool? allowSubdomain,
  }) {
    return VaultItem(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      folderId: clearFolder ? null : (folderId ?? this.folderId),
      favorite: favorite ?? this.favorite,
      notes: notes ?? this.notes,
      username: username ?? this.username,
      password: password ?? this.password,
      totp: totp ?? this.totp,
      uris: uris ?? this.uris,
      passkeys: passkeys ?? this.passkeys,
      cardHolderName: cardHolderName ?? this.cardHolderName,
      cardNumber: cardNumber ?? this.cardNumber,
      cardBrand: cardBrand ?? this.cardBrand,
      cardExpMonth: cardExpMonth ?? this.cardExpMonth,
      cardExpYear: cardExpYear ?? this.cardExpYear,
      cardCode: cardCode ?? this.cardCode,
      identityFirstName: identityFirstName ?? this.identityFirstName,
      identityLastName: identityLastName ?? this.identityLastName,
      identityEmail: identityEmail ?? this.identityEmail,
      identityPhone: identityPhone ?? this.identityPhone,
      identityAddress: identityAddress ?? this.identityAddress,
      identityCountry: identityCountry ?? this.identityCountry,
      customFields: customFields ?? this.customFields,
      creationDate: creationDate ?? this.creationDate,
      revisionDate: revisionDate ?? this.revisionDate,
      deletedDate: clearDeletedDate ? null : (deletedDate ?? this.deletedDate),
      ovIcon: ovIcon ?? this.ovIcon,
      allowSubdomain: allowSubdomain ?? this.allowSubdomain,
      rawEncryptedJson: rawEncryptedJson,
    );
  }
}

class VaultConflict {
  const VaultConflict({
    required this.itemId,
    required this.localVersion,
    required this.serverVersion,
    required this.serverRevisionDate,
  });

  final String itemId;
  final VaultItem localVersion;
  final VaultItem serverVersion;
  final String serverRevisionDate;
}

class DeviceSession {
  const DeviceSession({
    required this.id,
    required this.deviceLabel,
    required this.createdAt,
    required this.lastUsedAt,
    this.isCurrent = false,
    this.deviceId = '',
    this.firstLoginAt = '',
    this.sessionIds = const [],
    this.currentSessionId = '',
  });

  /// Representative session id (the current one when this is the
  /// signed-in device, otherwise the most recently used session).
  final String id;
  final String deviceLabel;
  final String createdAt;
  final String lastUsedAt;
  final bool isCurrent;

  /// Stable client device identifier when the server has one.
  final String deviceId;

  /// Earliest known sign-in for this device. Falls back to
  /// [createdAt] for older servers that do not report it.
  final String firstLoginAt;

  /// Every active session grouped under this device. Revoking the
  /// device revokes all of these, not just the representative row.
  final List<String> sessionIds;
  final String currentSessionId;

  int get sessionCount => sessionIds.isEmpty ? 1 : sessionIds.length;
}

enum SafeStorageFilter {
  all,
  favorites,
  idCard,
  passport,
  finance,
  folders,
  documents,
  photos,
  notes,
}

/// A Vault+ label ("gắn nhãn"): name + colour, stored encrypted in
/// the label entity and in each assigned document's metadata.
/// Identity is the case-insensitive name, like Vault+ folders.
class SafeLabel {
  const SafeLabel({required this.name, required this.colorValue});

  final String name;

  /// ARGB colour value chosen from the label palette.
  final int colorValue;

  String get key => name.trim().toLowerCase();

  Map<String, dynamic> toJson() => {'name': name, 'color': colorValue};

  static SafeLabel? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final name = raw['name']?.toString().trim() ?? '';
    if (name.isEmpty) return null;
    final color = (raw['color'] as num?)?.toInt() ?? 0xFF2563EB;
    return SafeLabel(name: name, colorValue: color);
  }

  @override
  bool operator ==(Object other) =>
      other is SafeLabel && other.key == key && other.colorValue == colorValue;

  @override
  int get hashCode => Object.hash(key, colorValue);
}

class SafeDocumentItem {
  const SafeDocumentItem({
    required this.id,
    required this.title,
    required this.mimeType,
    required this.byteLength,
    required this.createdAt,
    this.folderId,
    this.isFavorite = false,
    this.isQuickNote = false,
    this.isOfflineReady = false,
    this.noteContent,
    this.previewTag,
    this.digestHex,
    this.category = 'other',
    this.fileName,
    this.fileKeyB64,
    this.thumbKeyB64,
    this.hasThumbnail = false,
    this.notes,
    this.expiresAt,
    this.labels = const [],
  });

  final String id;
  final String title;
  final String mimeType;
  final int byteLength;
  final String createdAt;
  final String? folderId;
  final bool isFavorite;
  final bool isQuickNote;
  final bool isOfflineReady;
  final String? noteContent;
  final String? previewTag;
  final String? digestHex;

  /// Legacy SafeItemMetadata fields (RAM only, never persisted in
  /// plaintext): document category wire value, original file name,
  /// per-file OVSF key, thumbnail key, notes and expiry. Legacy
  /// Android encrypts every blob with its own random file key stored
  /// inside the encrypted metadata — without [fileKeyB64] those
  /// documents cannot be decrypted at all.
  final String category;
  final String? fileName;
  final String? fileKeyB64;
  final String? thumbKeyB64;
  final bool hasThumbnail;
  final String? notes;
  final String? expiresAt;

  /// Assigned Vault+ labels, from the encrypted document metadata.
  final List<SafeLabel> labels;

  bool get isImage => mimeType.startsWith('image/');
  bool get isPdf => mimeType == 'application/pdf';

  SafeDocumentItem copyWith({
    String? title,
    String? folderId,
    bool clearFolder = false,
    bool? isFavorite,
    bool? isOfflineReady,
    String? noteContent,
    int? byteLength,
    String? category,
    String? fileName,
    String? fileKeyB64,
    String? thumbKeyB64,
    bool? hasThumbnail,
    String? notes,
    String? expiresAt,
    List<SafeLabel>? labels,
  }) {
    return SafeDocumentItem(
      id: id,
      title: title ?? this.title,
      mimeType: mimeType,
      byteLength: byteLength ?? this.byteLength,
      createdAt: createdAt,
      folderId: clearFolder ? null : (folderId ?? this.folderId),
      isFavorite: isFavorite ?? this.isFavorite,
      isQuickNote: isQuickNote,
      isOfflineReady: isOfflineReady ?? this.isOfflineReady,
      noteContent: noteContent ?? this.noteContent,
      previewTag: previewTag,
      digestHex: digestHex,
      category: category ?? this.category,
      fileName: fileName ?? this.fileName,
      fileKeyB64: fileKeyB64 ?? this.fileKeyB64,
      thumbKeyB64: thumbKeyB64 ?? this.thumbKeyB64,
      hasThumbnail: hasThumbnail ?? this.hasThumbnail,
      notes: notes ?? this.notes,
      expiresAt: expiresAt ?? this.expiresAt,
      labels: labels ?? this.labels,
    );
  }
}

enum WatchtowerIssueKind {
  weakPassword,
  reusedPassword,
  breachedPassword,
  missingTotp,
  missingPasskey,
  phishingRisk,
}

class WatchtowerFinding {
  const WatchtowerFinding({
    required this.itemId,
    required this.itemName,
    required this.kind,
    this.domain,
    this.breachCount = 0,
    this.reusedCount = 0,
  });

  final String itemId;
  final String itemName;
  final WatchtowerIssueKind kind;
  final String? domain;
  final int breachCount;
  final int reusedCount;
}

class WatchtowerSummary {
  const WatchtowerSummary({
    required this.score,
    required this.totalLogins,
    required this.weakCount,
    required this.reusedCount,
    required this.breachedCount,
    this.phishingCount = 0,
    required this.missingTotpCount,
    required this.missingPasskeyCount,
    required this.findings,
  });

  final int score;
  final int totalLogins;
  final int weakCount;
  final int reusedCount;
  final int breachedCount;

  /// Logins whose domain matched the public phishing list in the
  /// last Watchtower scan (matched locally on-device). Meaningful
  /// only when that scan actually ran — the UI shows a dash before.
  final int phishingCount;
  final int missingTotpCount;
  final int missingPasskeyCount;
  final List<WatchtowerFinding> findings;

  int get totalIssues => findings.length;

  /// Uncapped points: every login can earn up to 100, so the ceiling
  /// for a given vault is [maxScore] and the total grows with the
  /// vault instead of being squeezed into a fixed /1000 scale.
  int get maxScore => totalLogins * 100;

  /// 0–1 quality share behind the points, for the grade badge and
  /// arc fill only — never shown as a second headline number.
  double get healthRatio =>
      maxScore <= 0 ? 0 : (score / maxScore).clamp(0.0, 1.0).toDouble();

  /// Point milestones the total climbs through, with no top tier.
  static const scoreMilestones = <int>[
    1000,
    5000,
    10000,
    20000,
    50000,
    100000,
    200000,
    500000,
    1000000,
  ];

  /// Next milestone above the current score, or null past the last
  /// listed one (the score itself keeps counting either way).
  int? get nextMilestone {
    for (final milestone in scoreMilestones) {
      if (score < milestone) return milestone;
    }
    return null;
  }
}

/// One persisted month of Watchtower history for the Home timeline.
///
/// Only aggregate counts are stored locally: the total score, how many
/// findings needed action, and the login count needed to place the
/// uncapped score on a stable 0–1 chart band. No item names, domains,
/// passwords, or other vault contents are included.
class WatchtowerMonthlySnapshot {
  const WatchtowerMonthlySnapshot({
    required this.year,
    required this.month,
    required this.score,
    required this.totalIssues,
    required this.totalLogins,
    required this.recordedAt,
  });

  final int year;
  final int month;
  final int score;
  final int totalIssues;
  final int totalLogins;
  final DateTime recordedAt;

  int get maxScore => totalLogins * 100;

  double get healthRatio =>
      maxScore <= 0 ? 0 : (score / maxScore).clamp(0.0, 1.0).toDouble();

  /// Findings per login, capped for chart placement only. The tooltip
  /// always shows the exact [totalIssues] count.
  double get issueRatio => totalLogins <= 0
      ? 0
      : (totalIssues / totalLogins).clamp(0.0, 1.0).toDouble();

  Map<String, Object> toJson() => {
    'year': year,
    'month': month,
    'score': score,
    'issues': totalIssues,
    'logins': totalLogins,
    'recordedAt': recordedAt.millisecondsSinceEpoch,
  };

  static WatchtowerMonthlySnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    int readInt(String key) => (raw[key] as num?)?.toInt() ?? 0;
    final year = readInt('year');
    final month = readInt('month');
    final recordedAt = readInt('recordedAt');
    if (year <= 0 || month < 1 || month > 12 || recordedAt <= 0) {
      return null;
    }
    return WatchtowerMonthlySnapshot(
      year: year,
      month: month,
      score: readInt('score').clamp(0, 1 << 62),
      totalIssues: readInt('issues').clamp(0, 1 << 62),
      totalLogins: readInt('logins').clamp(0, 1 << 62),
      recordedAt: DateTime.fromMillisecondsSinceEpoch(recordedAt),
    );
  }
}

/// Thousands-grouped score text: 15.500 in Vietnamese, 15,500 in
/// English. No cap, no unit baked in.
String formatWatchtowerScore(int score, String localeName) {
  final separator = localeName.toLowerCase().startsWith('vi') ? '.' : ',';
  final digits = score.abs().toString();
  final buffer = StringBuffer(score < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(separator);
    buffer.write(digits[i]);
  }
  return buffer.toString();
}
