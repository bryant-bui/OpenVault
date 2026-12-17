import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Top-level grouping matching `spec/vault-item-schema-v2.json`.
enum VaultKindGroup {
  login,
  financial,
  personal,
  developer;

  String label(bool isVi) => switch (this) {
    VaultKindGroup.login => isVi ? 'Đăng nhập' : 'Logins',
    VaultKindGroup.financial => isVi ? 'Tài chính' : 'Financial',
    VaultKindGroup.personal => isVi ? 'Giấy tờ & Cá nhân' : 'Personal & Documents',
    VaultKindGroup.developer => isVi ? 'Kỹ thuật & Dev' : 'Developer & Technical',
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
    this.monospace = false,
    this.copyable = true,
    this.required = false,
  });

  final String key;

  /// 0 = text, 1 = hidden/secret, 2 = boolean.
  final int fieldType;
  final String labelVi;
  final String labelEn;
  final bool monospace;
  final bool copyable;
  final bool required;

  bool get isSecret => fieldType == 1;
  bool get isBoolean => fieldType == 2;

  String label(bool isVi) => isVi ? labelVi : labelEn;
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

  String label(bool isVi) => isVi ? labelVi : labelEn;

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
        copyable: false,
      ),
      VaultFieldSpec(
        key: '_ov_pin',
        fieldType: 1,
        labelVi: 'Mã PIN thẻ',
        labelEn: 'Card PIN',
        monospace: true,
      ),
    ],
    VaultItemKind.bankAccount => const [
      VaultFieldSpec(
        key: 'bank_name',
        fieldType: 0,
        labelVi: 'Tên ngân hàng',
        labelEn: 'Bank Name',
        required: true,
      ),
      VaultFieldSpec(
        key: 'account_number',
        fieldType: 1,
        labelVi: 'Số tài khoản',
        labelEn: 'Account Number',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'account_holder',
        fieldType: 0,
        labelVi: 'Tên chủ tài khoản',
        labelEn: 'Account Holder',
      ),
      VaultFieldSpec(
        key: 'branch',
        fieldType: 0,
        labelVi: 'Chi nhánh',
        labelEn: 'Branch',
      ),
      VaultFieldSpec(
        key: 'routing_or_swift',
        fieldType: 0,
        labelVi: 'Mã SWIFT / Routing',
        labelEn: 'SWIFT / Routing Number',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'iban',
        fieldType: 0,
        labelVi: 'Số IBAN',
        labelEn: 'IBAN',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'pin',
        fieldType: 1,
        labelVi: 'Mã PIN',
        labelEn: 'PIN',
        monospace: true,
      ),
    ],
    VaultItemKind.cryptoWallet => const [
      VaultFieldSpec(
        key: 'network',
        fieldType: 0,
        labelVi: 'Mạng lưới / Chuỗi',
        labelEn: 'Network / Chain',
      ),
      VaultFieldSpec(
        key: 'token_standard',
        fieldType: 0,
        labelVi: 'Chuẩn token',
        labelEn: 'Token Standard',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'wallet_address',
        fieldType: 0,
        labelVi: 'Địa chỉ ví',
        labelEn: 'Wallet Address',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'seed_phrase',
        fieldType: 1,
        labelVi: 'Cụm từ khôi phục (Seed Phrase)',
        labelEn: 'Seed Phrase',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'private_key',
        fieldType: 1,
        labelVi: 'Khóa riêng tư (Private Key)',
        labelEn: 'Private Key',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'passphrase',
        fieldType: 1,
        labelVi: 'Mật khẩu bổ sung (Passphrase)',
        labelEn: 'Passphrase',
        monospace: true,
      ),
    ],
    VaultItemKind.membershipCard => const [
      VaultFieldSpec(
        key: 'issuer',
        fieldType: 0,
        labelVi: 'Đơn vị phát hành',
        labelEn: 'Issuer',
      ),
      VaultFieldSpec(
        key: 'member_id',
        fieldType: 0,
        labelVi: 'Mã thành viên',
        labelEn: 'Member ID',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'tier',
        fieldType: 0,
        labelVi: 'Hạng thẻ',
        labelEn: 'Tier',
      ),
      VaultFieldSpec(
        key: 'holder_name',
        fieldType: 0,
        labelVi: 'Tên chủ thẻ',
        labelEn: 'Cardholder Name',
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Ngày hết hạn',
        labelEn: 'Expiry Date',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'barcode_value',
        fieldType: 0,
        labelVi: 'Giá trị mã vạch / QR',
        labelEn: 'Barcode / QR Value',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'barcode_format',
        fieldType: 0,
        labelVi: 'Định dạng mã',
        labelEn: 'Barcode Format',
        copyable: false,
      ),
      VaultFieldSpec(
        key: '_ov_card_brand_color',
        fieldType: 1,
        labelVi: 'Màu thương hiệu thẻ',
        labelEn: 'Card Brand Color',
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
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'full_name',
        fieldType: 0,
        labelVi: 'Họ và tên',
        labelEn: 'Full Name',
        required: true,
      ),
      VaultFieldSpec(
        key: 'nationality',
        fieldType: 0,
        labelVi: 'Quốc tịch',
        labelEn: 'Nationality',
      ),
      VaultFieldSpec(
        key: 'date_of_birth',
        fieldType: 0,
        labelVi: 'Ngày sinh',
        labelEn: 'Date of Birth',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'gender',
        fieldType: 0,
        labelVi: 'Giới tính',
        labelEn: 'Gender',
      ),
      VaultFieldSpec(
        key: 'place_of_birth',
        fieldType: 0,
        labelVi: 'Nơi sinh',
        labelEn: 'Place of Birth',
      ),
      VaultFieldSpec(
        key: 'issuing_authority',
        fieldType: 0,
        labelVi: 'Nơi cấp',
        labelEn: 'Issuing Authority',
      ),
      VaultFieldSpec(
        key: 'issue_date',
        fieldType: 0,
        labelVi: 'Ngày cấp',
        labelEn: 'Issue Date',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Ngày hết hạn',
        labelEn: 'Expiry Date',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'mrz',
        fieldType: 1,
        labelVi: 'Mã MRZ',
        labelEn: 'MRZ',
        monospace: true,
      ),
    ],
    VaultItemKind.idCard => const [
      VaultFieldSpec(
        key: 'id_number',
        fieldType: 1,
        labelVi: 'Số CCCD / Định danh',
        labelEn: 'ID Number',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'card_type',
        fieldType: 0,
        labelVi: 'Loại thẻ',
        labelEn: 'Card Type',
      ),
      VaultFieldSpec(
        key: 'full_name',
        fieldType: 0,
        labelVi: 'Họ và tên',
        labelEn: 'Full Name',
        required: true,
      ),
      VaultFieldSpec(
        key: 'date_of_birth',
        fieldType: 0,
        labelVi: 'Ngày sinh',
        labelEn: 'Date of Birth',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'gender',
        fieldType: 0,
        labelVi: 'Giới tính',
        labelEn: 'Gender',
      ),
      VaultFieldSpec(
        key: 'place_of_origin',
        fieldType: 0,
        labelVi: 'Quê quán',
        labelEn: 'Place of Origin',
      ),
      VaultFieldSpec(
        key: 'address',
        fieldType: 0,
        labelVi: 'Nơi thường trú',
        labelEn: 'Permanent Address',
      ),
      VaultFieldSpec(
        key: 'issue_date',
        fieldType: 0,
        labelVi: 'Ngày cấp',
        labelEn: 'Issue Date',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Có giá trị đến',
        labelEn: 'Expiry Date',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'issuing_authority',
        fieldType: 0,
        labelVi: 'Nơi cấp',
        labelEn: 'Issuing Authority',
      ),
    ],
    VaultItemKind.driverLicense => const [
      VaultFieldSpec(
        key: 'license_number',
        fieldType: 1,
        labelVi: 'Số giấy phép',
        labelEn: 'License Number',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'full_name',
        fieldType: 0,
        labelVi: 'Họ và tên',
        labelEn: 'Full Name',
        required: true,
      ),
      VaultFieldSpec(
        key: 'license_class',
        fieldType: 0,
        labelVi: 'Hạng bằng',
        labelEn: 'License Class',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'date_of_birth',
        fieldType: 0,
        labelVi: 'Ngày sinh',
        labelEn: 'Date of Birth',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'nationality',
        fieldType: 0,
        labelVi: 'Quốc tịch',
        labelEn: 'Nationality',
      ),
      VaultFieldSpec(
        key: 'address',
        fieldType: 0,
        labelVi: 'Nơi cư trú',
        labelEn: 'Address',
      ),
      VaultFieldSpec(
        key: 'issue_date',
        fieldType: 0,
        labelVi: 'Ngày cấp',
        labelEn: 'Issue Date',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Ngày hết hạn',
        labelEn: 'Expiry Date',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'issuing_authority',
        fieldType: 0,
        labelVi: 'Nơi cấp',
        labelEn: 'Issuing Authority',
      ),
    ],
    VaultItemKind.medicalRecord => const [
      VaultFieldSpec(
        key: 'blood_type',
        fieldType: 0,
        labelVi: 'Nhóm máu',
        labelEn: 'Blood Type',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'height_weight',
        fieldType: 0,
        labelVi: 'Chiều cao · Cân nặng',
        labelEn: 'Height & Weight',
      ),
      VaultFieldSpec(
        key: 'allergies',
        fieldType: 0,
        labelVi: 'Dị ứng',
        labelEn: 'Allergies',
      ),
      VaultFieldSpec(
        key: 'medications',
        fieldType: 0,
        labelVi: 'Thuốc đang dùng',
        labelEn: 'Medications',
      ),
      VaultFieldSpec(
        key: 'insurance_number',
        fieldType: 1,
        labelVi: 'Số BHYT',
        labelEn: 'Insurance Number',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'physician_name',
        fieldType: 0,
        labelVi: 'Bác sĩ điều trị',
        labelEn: 'Physician',
      ),
      VaultFieldSpec(
        key: 'emergency_contact',
        fieldType: 0,
        labelVi: 'Liên hệ khẩn cấp',
        labelEn: 'Emergency Contact',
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
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'version',
        fieldType: 0,
        labelVi: 'Phiên bản',
        labelEn: 'Version',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'registered_email',
        fieldType: 0,
        labelVi: 'Email đăng ký',
        labelEn: 'Registered Email',
      ),
      VaultFieldSpec(
        key: 'publisher',
        fieldType: 0,
        labelVi: 'Nhà phát hành',
        labelEn: 'Publisher',
      ),
      VaultFieldSpec(
        key: 'purchase_date',
        fieldType: 0,
        labelVi: 'Ngày mua',
        labelEn: 'Purchase Date',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'renewal_date',
        fieldType: 0,
        labelVi: 'Ngày gia hạn',
        labelEn: 'Renewal Date',
        monospace: true,
      ),
    ],
    VaultItemKind.sshKey => const [
      VaultFieldSpec(
        key: 'key_type',
        fieldType: 0,
        labelVi: 'Thuật toán',
        labelEn: 'Key Type',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'comment',
        fieldType: 0,
        labelVi: 'Nhãn (Comment)',
        labelEn: 'Comment',
      ),
      VaultFieldSpec(
        key: 'public_key',
        fieldType: 0,
        labelVi: 'Public Key',
        labelEn: 'Public Key',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'private_key',
        fieldType: 1,
        labelVi: 'Private Key',
        labelEn: 'Private Key',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'passphrase',
        fieldType: 1,
        labelVi: 'Passphrase',
        labelEn: 'Passphrase',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'fingerprint',
        fieldType: 0,
        labelVi: 'Dấu vân tay (Fingerprint)',
        labelEn: 'Fingerprint',
        monospace: true,
      ),
    ],
    VaultItemKind.apiCredential => const [
      VaultFieldSpec(
        key: 'provider',
        fieldType: 0,
        labelVi: 'Nhà cung cấp',
        labelEn: 'Provider',
      ),
      VaultFieldSpec(
        key: 'api_key',
        fieldType: 1,
        labelVi: 'API Key / Client ID',
        labelEn: 'API Key / Client ID',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'api_secret',
        fieldType: 1,
        labelVi: 'API Secret / Token',
        labelEn: 'API Secret / Token',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'base_url',
        fieldType: 0,
        labelVi: 'Endpoint / Base URL',
        labelEn: 'Endpoint / Base URL',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'scopes',
        fieldType: 0,
        labelVi: 'Phạm vi quyền (Scopes)',
        labelEn: 'Scopes',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'environment',
        fieldType: 0,
        labelVi: 'Môi trường',
        labelEn: 'Environment',
      ),
      VaultFieldSpec(
        key: 'expiry_date',
        fieldType: 0,
        labelVi: 'Ngày hết hạn',
        labelEn: 'Expiry Date',
        monospace: true,
      ),
    ],
    VaultItemKind.server => const [
      VaultFieldSpec(
        key: 'hostname',
        fieldType: 0,
        labelVi: 'Hostname / Địa chỉ IP',
        labelEn: 'Hostname / IP Address',
        monospace: true,
        required: true,
      ),
      VaultFieldSpec(
        key: 'port',
        fieldType: 0,
        labelVi: 'Cổng (Port)',
        labelEn: 'Port',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'username',
        fieldType: 0,
        labelVi: 'Tên đăng nhập',
        labelEn: 'Username',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'password',
        fieldType: 1,
        labelVi: 'Mật khẩu',
        labelEn: 'Password',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'ssh_key_ref',
        fieldType: 0,
        labelVi: 'SSH Key liên kết',
        labelEn: 'Linked SSH Key',
        monospace: true,
        copyable: false,
      ),
      VaultFieldSpec(
        key: 'os',
        fieldType: 0,
        labelVi: 'Hệ điều hành',
        labelEn: 'Operating System',
      ),
      VaultFieldSpec(
        key: 'region',
        fieldType: 0,
        labelVi: 'Khu vực',
        labelEn: 'Region',
      ),
    ],
    VaultItemKind.wifi => const [
      VaultFieldSpec(
        key: 'ssid',
        fieldType: 0,
        labelVi: 'Tên mạng (SSID)',
        labelEn: 'Network Name (SSID)',
        required: true,
      ),
      VaultFieldSpec(
        key: 'password',
        fieldType: 1,
        labelVi: 'Mật khẩu Wi-Fi',
        labelEn: 'Wi-Fi Password',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'security_type',
        fieldType: 0,
        labelVi: 'Chuẩn bảo mật',
        labelEn: 'Security Type',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'router_ip',
        fieldType: 0,
        labelVi: 'IP Router',
        labelEn: 'Router IP',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'frequency_band',
        fieldType: 0,
        labelVi: 'Băng tần',
        labelEn: 'Frequency Band',
      ),
      VaultFieldSpec(
        key: 'router_admin_password',
        fieldType: 1,
        labelVi: 'Mật khẩu Admin Router',
        labelEn: 'Router Admin Password',
        monospace: true,
      ),
      VaultFieldSpec(
        key: 'hidden_ssid',
        fieldType: 2,
        labelVi: 'Mạng ẩn (Hidden SSID)',
        labelEn: 'Hidden Network',
        copyable: false,
      ),
    ],
  };
}

class VaultFolder {
  const VaultFolder({
    required this.id,
    required this.name,
    this.revisionDate,
  });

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

class VaultPasskeySummary {
  const VaultPasskeySummary({
    required this.credentialId,
    required this.rpId,
    required this.userName,
    this.creationDate,
    this.counter = 0,
  });

  final String credentialId;
  final String rpId;
  final String userName;
  final String? creationDate;
  final int counter;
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

  String subtitle(bool isVi) {
    return switch (kind) {
      VaultItemKind.login => username?.isNotEmpty == true ? username! : (primaryDomain ?? kind.label(isVi)),
      VaultItemKind.paymentCard => cardNumber != null && cardNumber!.length >= 4
          ? '${cardBrand ?? "Card"} •••• ${cardNumber!.substring(cardNumber!.length - 4)}'
          : (cardHolderName ?? kind.label(isVi)),
      VaultItemKind.identity => identityEmail ?? '${identityFirstName ?? ''} ${identityLastName ?? ''}'.trim(),
      VaultItemKind.membershipCard => fieldValue('issuer') ?? fieldValue('member_id') ?? kind.label(isVi),
      VaultItemKind.bankAccount => fieldValue('bank_name') ?? kind.label(isVi),
      VaultItemKind.cryptoWallet => fieldValue('network') ?? fieldValue('wallet_address') ?? kind.label(isVi),
      VaultItemKind.wifi => fieldValue('ssid') ?? kind.label(isVi),
      VaultItemKind.server => fieldValue('hostname') ?? kind.label(isVi),
      VaultItemKind.apiCredential => fieldValue('provider') ?? kind.label(isVi),
      VaultItemKind.passport || VaultItemKind.idCard || VaultItemKind.driverLicense =>
        fieldValue('full_name') ?? kind.label(isVi),
      VaultItemKind.softwareLicense => fieldValue('publisher') ?? kind.label(isVi),
      VaultItemKind.sshKey => fieldValue('key_type') ?? fieldValue('comment') ?? kind.label(isVi),
      VaultItemKind.medicalRecord => fieldValue('blood_type') ?? kind.label(isVi),
      VaultItemKind.secureNote => notes?.trim().split('\n').firstOrNull ?? kind.label(isVi),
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
  });

  final String id;
  final String deviceLabel;
  final String createdAt;
  final String lastUsedAt;
  final bool isCurrent;
}

enum SafeStorageFilter {
  all,
  favorites,
  documents,
  photos,
  notes,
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
    this.isOfflineReady = true,
    this.noteContent,
    this.previewTag,
    this.digestHex,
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
    required this.missingTotpCount,
    required this.missingPasskeyCount,
    required this.findings,
  });

  final int score;
  final int totalLogins;
  final int weakCount;
  final int reusedCount;
  final int breachedCount;
  final int missingTotpCount;
  final int missingPasskeyCount;
  final List<WatchtowerFinding> findings;

  int get totalIssues => findings.length;
}
