import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../l10n/app_localizations.dart';
import 'item_shared_widgets.dart';

class ItemEditorScreen extends ConsumerStatefulWidget {
  const ItemEditorScreen({
    super.key,
    this.itemId,
    this.initialKind = VaultItemKind.login,
  });

  final String? itemId;
  final VaultItemKind initialKind;

  @override
  ConsumerState<ItemEditorScreen> createState() => _ItemEditorScreenState();
}

class _ExtraFieldEntry {
  _ExtraFieldEntry({
    required this.id,
    required String label,
    required String value,
    required this.isSecret,
  })  : labelCtrl = TextEditingController(text: label),
        valueCtrl = TextEditingController(text: value);

  final String id;
  final TextEditingController labelCtrl;
  final TextEditingController valueCtrl;
  final bool isSecret;
  bool revealed = false;

  void dispose() {
    labelCtrl.dispose();
    valueCtrl.dispose();
  }
}

class _FieldPreset {
  const _FieldPreset({
    required this.icon,
    required this.labelVi,
    required this.labelEn,
    this.isSecret = false,
  });

  final IconData icon;
  final String labelVi;
  final String labelEn;
  final bool isSecret;
}

class _ItemEditorScreenState extends ConsumerState<ItemEditorScreen> {
  VaultItem? _existing;
  late VaultItemKind _kind;
  late TextEditingController _nameCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _usernameCtrl;
  late TextEditingController _passwordCtrl;
  late TextEditingController _totpCtrl;
  late TextEditingController _uriCtrl;
  late TextEditingController _cardHolderCtrl;
  late TextEditingController _cardNumberCtrl;
  late TextEditingController _cardExpMonthCtrl;
  late TextEditingController _cardExpYearCtrl;
  late TextEditingController _cardCvvCtrl;
  late TextEditingController _idFirstCtrl;
  late TextEditingController _idLastCtrl;
  late TextEditingController _idEmailCtrl;
  late TextEditingController _idPhoneCtrl;
  late TextEditingController _idAddressCtrl;
  late TextEditingController _idCountryCtrl;

  final Map<String, TextEditingController> _customCtrls = {};
  final Map<String, bool> _boolFields = {};
  final Set<String> _revealedKeys = {};
  final List<_ExtraFieldEntry> _extraFields = [];

  String? _folderId;
  bool _allowSubdomain = false;
  bool _favorite = false;
  String? _cardBrand;
  int _extraCounter = 0;
  bool _noteMonospace = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.itemId != null
        ? ref.read(vaultStateProvider.notifier).findById(widget.itemId!)
        : null;
    _existing = existing;
    _kind = existing?.kind ?? widget.initialKind;
    _folderId = existing?.folderId;
    _allowSubdomain = existing?.allowSubdomain ?? false;
    _favorite = existing?.favorite ?? false;
    _cardBrand = existing?.cardBrand;

    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _notesCtrl = TextEditingController(text: existing?.notes ?? '');
    _usernameCtrl = TextEditingController(text: existing?.username ?? '');
    _passwordCtrl = TextEditingController(text: existing?.password ?? '');
    _totpCtrl = TextEditingController(text: existing?.totp ?? '');
    _uriCtrl = TextEditingController(text: existing?.uris.firstOrNull ?? '');
    _cardHolderCtrl = TextEditingController(text: existing?.cardHolderName ?? '');
    _cardNumberCtrl = TextEditingController(text: existing?.cardNumber ?? '');
    _cardExpMonthCtrl = TextEditingController(text: existing?.cardExpMonth ?? '');
    _cardExpYearCtrl = TextEditingController(text: existing?.cardExpYear ?? '');
    _cardCvvCtrl = TextEditingController(text: existing?.cardCode ?? '');
    _idFirstCtrl = TextEditingController(text: existing?.identityFirstName ?? '');
    _idLastCtrl = TextEditingController(text: existing?.identityLastName ?? '');
    _idEmailCtrl = TextEditingController(text: existing?.identityEmail ?? '');
    _idPhoneCtrl = TextEditingController(text: existing?.identityPhone ?? '');
    _idAddressCtrl = TextEditingController(text: existing?.identityAddress ?? '');
    _idCountryCtrl = TextEditingController(text: existing?.identityCountry ?? '');

    _initCustomControllers(existing);
  }

  void _initCustomControllers(VaultItem? existing) {
    final schemaKeys = _kind.schemaFields.map((e) => e.key).toSet();
    for (final spec in _kind.schemaFields) {
      if (spec.isBoolean) {
        _boolFields[spec.key] = existing?.fieldValue(spec.key) == 'true';
      } else {
        _customCtrls[spec.key] = TextEditingController(
          text: existing?.fieldValue(spec.key) ?? '',
        );
      }
    }
    if (existing != null) {
      final seenExtra = <String>{};
      for (final cf in existing.customFields) {
        if (schemaKeys.contains(cf.name) || cf.name.startsWith('_ov_')) {
          continue;
        }
        // A custom field that merely mirrors a native/schema field (e.g.
        // imported cardholder/number/brand/expiry, identity email, login
        // username) must not render twice. Migrate into the native field
        // when that is empty; keep the row only when values truly differ.
        if (_absorbDuplicateCustomField(cf.name, cf.value)) continue;
        final dedupeKey =
            '${cf.name.trim().toLowerCase()}\u0000${cf.value.trim()}';
        if (!seenExtra.add(dedupeKey)) continue;
        _extraFields.add(
          _ExtraFieldEntry(
            id: 'extra_${_extraCounter++}',
            label: cf.name,
            value: cf.value,
            isSecret: cf.type == 1,
          ),
        );
      }
    }
  }

  /// Returns true when [name]/[value] duplicates a native or schema field
  /// already shown in the editor, migrating the value when the canonical
  /// field is still empty so nothing is lost on save.
  bool _absorbDuplicateCustomField(String name, String value) {
    final v = value.trim();
    String norm(String x) =>
        x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9à-ỹ]'), '');
    final n = norm(name);
    bool absorbInto(TextEditingController ctrl) {
      if (ctrl.text.trim().isEmpty) {
        if (v.isNotEmpty) ctrl.text = v;
        return true;
      }
      return norm(ctrl.text) == norm(v);
    }

    // Schema field under a differently-cased key.
    for (final spec in _kind.schemaFields) {
      if (norm(spec.key) == n) {
        final ctrl = _customCtrls[spec.key];
        return ctrl == null ? true : absorbInto(ctrl);
      }
    }

    final native = <String, TextEditingController>{};
    void alias(List<String> names, TextEditingController ctrl) {
      for (final a in names) {
        native[norm(a)] = ctrl;
      }
    }

    switch (_kind) {
      case VaultItemKind.login:
        alias(['username', 'Tên đăng nhập', 'user'], _usernameCtrl);
        alias(['password', 'Mật khẩu'], _passwordCtrl);
        alias(['totp', '2fa', 'Mã xác thực một lần (2FA)'], _totpCtrl);
        alias(['uri', 'url', 'website', 'Trang web'], _uriCtrl);
      case VaultItemKind.paymentCard:
        alias(
          ['cardholderName', 'cardholder', 'holderName', 'nameOnCard',
           'Chủ thẻ', 'Họ tên trên thẻ'],
          _cardHolderCtrl,
        );
        alias(['cardNumber', 'number', 'Số thẻ'], _cardNumberCtrl);
        alias(['expMonth', 'expiryMonth', 'Tháng'], _cardExpMonthCtrl);
        alias(['expYear', 'expiryYear', 'Năm'], _cardExpYearCtrl);
        alias(['cardCode', 'cvv', 'cvc', 'Mã CVV'], _cardCvvCtrl);
        // Brand/type is derived from the number and shown as a chip.
        if (['cardBrand', 'brand', 'cardType', 'type', 'Loại thẻ']
            .map(norm)
            .contains(n)) {
          if ((_cardBrand ?? '').isEmpty && v.isNotEmpty) _cardBrand = v;
          return true;
        }
        if (['expiry', 'expiration', 'expiryDate', 'Hết hạn', 'Ngày hết hạn']
            .map(norm)
            .contains(n)) {
          final m = RegExp(r'^(\d{1,2})\D+(\d{2,4})$').firstMatch(v);
          if (_cardExpMonthCtrl.text.trim().isEmpty &&
              _cardExpYearCtrl.text.trim().isEmpty &&
              m != null) {
            _cardExpMonthCtrl.text = m.group(1)!;
            _cardExpYearCtrl.text = m.group(2)!;
            return true;
          }
          final month = _cardExpMonthCtrl.text.trim();
          final year = _cardExpYearCtrl.text.trim();
          return month.isNotEmpty &&
              year.isNotEmpty &&
              v.contains(month) &&
              (v.contains(year) ||
                  (year.length == 4 && v.contains(year.substring(2))));
        }
      case VaultItemKind.identity:
        alias(['firstName', 'Tên'], _idFirstCtrl);
        alias(['lastName', 'Họ'], _idLastCtrl);
        alias(['email', 'Email chính'], _idEmailCtrl);
        alias(['phone', 'Số điện thoại'], _idPhoneCtrl);
        alias(['address', 'Địa chỉ', 'Địa chỉ giao hàng & Hóa đơn'],
            _idAddressCtrl);
        alias(['country', 'Quốc gia'], _idCountryCtrl);
        if (['fullName', 'Họ và tên'].map(norm).contains(n)) {
          final combined =
              '${_idFirstCtrl.text.trim()} ${_idLastCtrl.text.trim()}'.trim();
          return combined.isNotEmpty && norm(combined) == norm(v);
        }
      case VaultItemKind.secureNote:
        alias(['notes', 'note', 'Nội dung mã hóa', 'Ghi chú'], _notesCtrl);
      default:
        break;
    }
    final ctrl = native[n];
    return ctrl != null && absorbInto(ctrl);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _notesCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _totpCtrl.dispose();
    _uriCtrl.dispose();
    _cardHolderCtrl.dispose();
    _cardNumberCtrl.dispose();
    _cardExpMonthCtrl.dispose();
    _cardExpYearCtrl.dispose();
    _cardCvvCtrl.dispose();
    _idFirstCtrl.dispose();
    _idLastCtrl.dispose();
    _idEmailCtrl.dispose();
    _idPhoneCtrl.dispose();
    _idAddressCtrl.dispose();
    _idCountryCtrl.dispose();
    for (final c in _customCtrls.values) {
      c.dispose();
    }
    for (final e in _extraFields) {
      e.dispose();
    }
    super.dispose();
  }

  void _toggleReveal(String key) {
    setState(() {
      if (_revealedKeys.contains(key)) {
        _revealedKeys.remove(key);
      } else {
        _revealedKeys.add(key);
      }
    });
  }

  void _generatePassword() {
    final generated =
        RustCryptoBridge.instance.generateRandomPassword(length: 18);
    setState(() => _passwordCtrl.text = generated);
  }

  String? _detectCardBrand(String number) {
    final digits = number.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    if (digits.startsWith('4')) return 'Visa';
    if (RegExp(r'^(5[1-5]|2[2-7])').hasMatch(digits)) return 'Mastercard';
    if (RegExp(r'^3[47]').hasMatch(digits)) return 'American Express';
    if (digits.startsWith('35')) return 'JCB';
    return _cardBrand;
  }

  Future<void> _save() async {
    final title = _nameCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).vaultItemName)),
      );
      return;
    }

    final customFields = <VaultCustomField>[];
    for (final spec in _kind.schemaFields) {
      if (spec.isBoolean) {
        customFields.add(
          VaultCustomField(
            name: spec.key,
            value: (_boolFields[spec.key] ?? false) ? 'true' : 'false',
            type: spec.fieldType,
          ),
        );
      } else {
        final v = _customCtrls[spec.key]?.text.trim() ?? '';
        if (v.isNotEmpty) {
          customFields.add(
            VaultCustomField(name: spec.key, value: v, type: spec.fieldType),
          );
        }
      }
    }

    // Preserve system `_ov_*` custom fields from existing item if not in schema
    if (_existing != null) {
      final schemaKeys = _kind.schemaFields.map((e) => e.key).toSet();
      for (final cf in _existing!.customFields) {
        if (cf.name.startsWith('_ov_') && !schemaKeys.contains(cf.name)) {
          customFields.add(cf);
        }
      }
    }

    for (final extra in _extraFields) {
      final k = extra.labelCtrl.text.trim();
      final v = extra.valueCtrl.text.trim();
      if (k.isNotEmpty && v.isNotEmpty) {
        customFields.add(
          VaultCustomField(name: k, value: v, type: extra.isSecret ? 1 : 0),
        );
      }
    }

    final expMonthText = _cardExpMonthCtrl.text.trim();
    final expYearText = _cardExpYearCtrl.text.trim();
    final expMonth = expMonthText.isNotEmpty ? expMonthText : null;
    final expYear = expYearText.isNotEmpty ? expYearText : null;
    final detectedBrand = _kind == VaultItemKind.paymentCard
        ? (_detectCardBrand(_cardNumberCtrl.text) ?? _cardBrand)
        : _cardBrand;

    final saved = await ref.read(vaultStateProvider.notifier).syncUpsertItem(
          VaultItem(
            id: widget.itemId ?? '',
            kind: _kind,
            name: title,
            folderId: _folderId,
            favorite: _favorite,
            notes: _notesCtrl.text.trim().isEmpty
                ? null
                : _notesCtrl.text.trim(),
            username: _usernameCtrl.text.trim().isEmpty
                ? null
                : _usernameCtrl.text.trim(),
            password: _passwordCtrl.text.isEmpty ? null : _passwordCtrl.text,
            totp: _totpCtrl.text.trim().isEmpty ? null : _totpCtrl.text.trim(),
            uris: _uriCtrl.text.trim().isEmpty
                ? (_existing != null && _existing!.uris.length > 1
                    ? _existing!.uris.skip(1).toList()
                    : const [])
                : [
                    _uriCtrl.text.trim(),
                    if ((_existing?.uris.length ?? 0) > 1)
                      ..._existing!.uris.skip(1),
                  ],
            passkeys: _existing?.passkeys ?? const [],
            cardHolderName: _cardHolderCtrl.text.trim().isEmpty
                ? null
                : _cardHolderCtrl.text.trim(),
            cardNumber: _cardNumberCtrl.text.trim().isEmpty
                ? null
                : _cardNumberCtrl.text.trim(),
            cardBrand: detectedBrand,
            cardExpMonth: expMonth,
            cardExpYear: expYear,
            cardCode: _cardCvvCtrl.text.trim().isEmpty
                ? null
                : _cardCvvCtrl.text.trim(),
            identityFirstName: _idFirstCtrl.text.trim().isEmpty
                ? null
                : _idFirstCtrl.text.trim(),
            identityLastName: _idLastCtrl.text.trim().isEmpty
                ? null
                : _idLastCtrl.text.trim(),
            identityEmail: _idEmailCtrl.text.trim().isEmpty
                ? null
                : _idEmailCtrl.text.trim(),
            identityPhone: _idPhoneCtrl.text.trim().isEmpty
                ? null
                : _idPhoneCtrl.text.trim(),
            identityAddress: _idAddressCtrl.text.trim().isEmpty
                ? null
                : _idAddressCtrl.text.trim(),
            identityCountry: _idCountryCtrl.text.trim().isEmpty
                ? null
                : _idCountryCtrl.text.trim(),
            customFields: customFields,
            ovIcon: _existing?.ovIcon,
            allowSubdomain: _allowSubdomain,
            revisionDate: _existing?.revisionDate,
            deletedDate: _existing?.deletedDate,
            rawEncryptedJson: _existing?.rawEncryptedJson,
          ),
        );
    if (!mounted) return;
    if (saved == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ref.read(vaultStateProvider).syncStatus)),
      );
      return;
    }
    context.go('/items/detail/${saved.id}');
  }

  Future<void> _openFolderPicker(
    List<VaultFolder> folders,
    bool isVi,
  ) async {
    final ov = context.ov;
    final picked = await showItemGlassSheet<String?>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHeader(
            ctx,
            isVi ? 'Chọn thư mục' : 'Select Folder',
            () => Navigator.of(ctx).pop(),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _sheetOptionRow(
            ctx,
            icon: Symbols.folder_off,
            iconColor: ov.onSurfaceVariant,
            label: isVi ? 'Chưa phân loại' : 'Unfiled',
            selected: _folderId == null,
            onTap: () => Navigator.of(ctx).pop('__unfiled__'),
          ),
          for (final f in folders)
            _sheetOptionRow(
              ctx,
              icon: Symbols.verified_user,
              iconColor: ov.success,
              label: f.name,
              selected: _folderId == f.id,
              onTap: () => Navigator.of(ctx).pop(f.id),
            ),
        ],
      ),
    );
    if (picked == null) return;
    setState(() {
      _folderId = picked == '__unfiled__' ? null : picked;
    });
  }

  List<_FieldPreset> _presetsForKind() {
    final specific = switch (_kind) {
      VaultItemKind.login => const [
          _FieldPreset(
            icon: Symbols.key,
            labelVi: 'Mã khôi phục',
            labelEn: 'Recovery Codes',
            isSecret: true,
          ),
          _FieldPreset(
            icon: Symbols.help,
            labelVi: 'Câu hỏi bảo mật',
            labelEn: 'Security Question',
            isSecret: true,
          ),
          _FieldPreset(
            icon: Symbols.mail,
            labelVi: 'Email phụ',
            labelEn: 'Secondary Email',
          ),
          _FieldPreset(
            icon: Symbols.call,
            labelVi: 'Số điện thoại',
            labelEn: 'Phone Number',
          ),
        ],
      VaultItemKind.paymentCard => const [
          _FieldPreset(
            icon: Symbols.account_balance,
            labelVi: 'Ngân hàng phát hành',
            labelEn: 'Issuing Bank',
          ),
          _FieldPreset(
            icon: Symbols.payments,
            labelVi: 'Hạn mức tín dụng',
            labelEn: 'Credit Limit',
          ),
          _FieldPreset(
            icon: Symbols.calendar_today,
            labelVi: 'Ngày sao kê',
            labelEn: 'Statement Date',
          ),
          _FieldPreset(
            icon: Symbols.location_on,
            labelVi: 'Địa chỉ thanh toán',
            labelEn: 'Billing Address',
          ),
          _FieldPreset(
            icon: Symbols.call,
            labelVi: 'Hotline ngân hàng',
            labelEn: 'Bank Hotline',
          ),
        ],
      VaultItemKind.bankAccount => const [
          _FieldPreset(
            icon: Symbols.payments,
            labelVi: 'Loại tiền tệ',
            labelEn: 'Currency',
          ),
          _FieldPreset(
            icon: Symbols.speed,
            labelVi: 'Hạn mức chuyển',
            labelEn: 'Transfer Limit',
          ),
          _FieldPreset(
            icon: Symbols.call,
            labelVi: 'Hotline ngân hàng',
            labelEn: 'Bank Hotline',
          ),
          _FieldPreset(
            icon: Symbols.mail,
            labelVi: 'Email đăng ký',
            labelEn: 'Registered Email',
          ),
        ],
      VaultItemKind.cryptoWallet => const [
          _FieldPreset(
            icon: Symbols.lock,
            labelVi: 'Mật khẩu mở ví',
            labelEn: 'Wallet Password',
            isSecret: true,
          ),
          _FieldPreset(
            icon: Symbols.pin,
            labelVi: 'Hardware PIN',
            labelEn: 'Hardware PIN',
            isSecret: true,
          ),
          _FieldPreset(
            icon: Symbols.account_tree,
            labelVi: 'Đường dẫn dẫn xuất (Path)',
            labelEn: 'Derivation Path',
          ),
          _FieldPreset(
            icon: Symbols.alternate_email,
            labelVi: 'Tên miền ENS / SNS',
            labelEn: 'ENS / SNS Name',
          ),
          _FieldPreset(
            icon: Symbols.hub,
            labelVi: 'Ứng dụng / Sàn liên kết',
            labelEn: 'Linked App / Exchange',
          ),
        ],
      VaultItemKind.membershipCard => const [
          _FieldPreset(
            icon: Symbols.stars,
            labelVi: 'Điểm tích lũy',
            labelEn: 'Reward Points',
          ),
          _FieldPreset(
            icon: Symbols.share,
            labelVi: 'Mã giới thiệu',
            labelEn: 'Referral Code',
          ),
          _FieldPreset(
            icon: Symbols.mail,
            labelVi: 'Email đăng ký',
            labelEn: 'Registered Email',
          ),
          _FieldPreset(
            icon: Symbols.call,
            labelVi: 'Số điện thoại đăng ký',
            labelEn: 'Registered Phone',
          ),
          _FieldPreset(
            icon: Symbols.card_giftcard,
            labelVi: 'Quyền lợi / Hạng ưu đãi',
            labelEn: 'Benefits / Tier Perks',
          ),
        ],
      VaultItemKind.passport => const [
          _FieldPreset(
            icon: Symbols.badge,
            labelVi: 'Số định danh cá nhân',
            labelEn: 'Personal ID Number',
            isSecret: true,
          ),
          _FieldPreset(
            icon: Symbols.flight_takeoff,
            labelVi: 'Thị thực (Visa) đính kèm',
            labelEn: 'Attached Visa',
          ),
        ],
      VaultItemKind.idCard => const [
          _FieldPreset(
            icon: Symbols.tag,
            labelVi: 'Số CMND cũ',
            labelEn: 'Old ID Number',
            isSecret: true,
          ),
          _FieldPreset(
            icon: Symbols.face,
            labelVi: 'Đặc điểm nhận dạng',
            labelEn: 'Identifying Features',
          ),
        ],
      VaultItemKind.driverLicense => const [
          _FieldPreset(
            icon: Symbols.folder_open,
            labelVi: 'Số hồ sơ gốc',
            labelEn: 'Original File Number',
          ),
          _FieldPreset(
            icon: Symbols.public,
            labelVi: 'Bằng quốc tế (IDP)',
            labelEn: 'International Driving Permit',
          ),
        ],
      VaultItemKind.medicalRecord => const [
          _FieldPreset(
            icon: Symbols.health_and_safety,
            labelVi: 'Bảo hiểm tư nhân',
            labelEn: 'Private Insurance',
          ),
          _FieldPreset(
            icon: Symbols.vaccines,
            labelVi: 'Lịch sử tiêm chủng',
            labelEn: 'Vaccination History',
          ),
        ],
      VaultItemKind.secureNote => const [
          _FieldPreset(
            icon: Symbols.pin,
            labelVi: 'Mã PIN / Passcode',
            labelEn: 'PIN / Passcode',
            isSecret: true,
          ),
          _FieldPreset(
            icon: Symbols.link,
            labelVi: 'Liên kết tham chiếu',
            labelEn: 'Reference Link',
          ),
        ],
      VaultItemKind.identity => const [
          _FieldPreset(
            icon: Symbols.cake,
            labelVi: 'Ngày sinh',
            labelEn: 'Date of Birth',
          ),
          _FieldPreset(
            icon: Symbols.work,
            labelVi: 'Công ty · Chức danh',
            labelEn: 'Company · Title',
          ),
          _FieldPreset(
            icon: Symbols.receipt_long,
            labelVi: 'Mã số thuế cá nhân',
            labelEn: 'Personal Tax ID',
            isSecret: true,
          ),
          _FieldPreset(
            icon: Symbols.language,
            labelVi: 'Website cá nhân',
            labelEn: 'Personal Website',
          ),
        ],
      VaultItemKind.softwareLicense => const [
          _FieldPreset(
            icon: Symbols.receipt,
            labelVi: 'Mã đơn hàng (Order ID)',
            labelEn: 'Order ID',
          ),
          _FieldPreset(
            icon: Symbols.download,
            labelVi: 'Trang tải xuống',
            labelEn: 'Download Page',
          ),
        ],
      VaultItemKind.sshKey => const [
          _FieldPreset(
            icon: Symbols.dns,
            labelVi: 'Host đích (Target Host)',
            labelEn: 'Target Host',
          ),
          _FieldPreset(
            icon: Symbols.autorenew,
            labelVi: 'Ngày xoay vòng khóa',
            labelEn: 'Key Rotation Date',
          ),
        ],
      VaultItemKind.apiCredential => const [
          _FieldPreset(
            icon: Symbols.webhook,
            labelVi: 'Webhook Signing Secret',
            labelEn: 'Webhook Signing Secret',
            isSecret: true,
          ),
          _FieldPreset(
            icon: Symbols.speed,
            labelVi: 'Hạn mức (Rate Limit)',
            labelEn: 'Rate Limit',
          ),
        ],
      VaultItemKind.server => const [
          _FieldPreset(
            icon: Symbols.link,
            labelVi: 'Bảng điều khiển (URL)',
            labelEn: 'Control Panel (URL)',
          ),
        ],
      VaultItemKind.wifi => const [
          _FieldPreset(
            icon: Symbols.router,
            labelVi: 'DNS tùy chỉnh',
            labelEn: 'Custom DNS',
          ),
          _FieldPreset(
            icon: Symbols.lan,
            labelVi: 'Địa chỉ MAC Router',
            labelEn: 'Router MAC Address',
          ),
        ],
    };

    return [
      ...specific,
      const _FieldPreset(
        icon: Symbols.notes,
        labelVi: 'Văn bản (tự định nghĩa)',
        labelEn: 'Custom Text Field',
      ),
      const _FieldPreset(
        icon: Symbols.visibility_off,
        labelVi: 'Trường ẩn (bảo mật)',
        labelEn: 'Hidden Secret Field',
        isSecret: true,
      ),
    ];
  }

  Future<void> _openAddFieldTypeSheet(bool isVi) async {
    final presets = _presetsForKind();
    final picked = await showItemGlassSheet<_FieldPreset>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHeader(
            ctx,
            isVi ? 'Chọn loại thông tin' : 'Choose field type',
            () => Navigator.of(ctx).pop(),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          for (final preset in presets)
            _sheetOptionRow(
              ctx,
              icon: preset.icon,
              label: isVi ? preset.labelVi : preset.labelEn,
              showLock: preset.isSecret,
              onTap: () => Navigator.of(ctx).pop(preset),
            ),
        ],
      ),
    );
    if (picked == null) return;
    setState(() {
      _extraFields.add(
        _ExtraFieldEntry(
          id: 'extra_${_extraCounter++}',
          label: isVi ? picked.labelVi : picked.labelEn,
          value: '',
          isSecret: picked.isSecret,
        ),
      );
    });
  }

  Future<void> _openBarcodeFormatPicker(bool isVi) async {
    final formats = const [
      'Code 128',
      'Code 39',
      'Code 11',
      'EAN-13',
      'UPC-A',
      'PDF417',
      'QR Code',
      'Aztec',
      'Codabar',
    ];
    final ctrl = _customCtrls['barcode_format'];
    if (ctrl == null) return;
    final current = ctrl.text.isEmpty ? 'Code 128' : ctrl.text;
    final picked = await showItemGlassSheet<String>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHeader(
            ctx,
            isVi ? 'Định dạng mã' : 'Barcode Format',
            () => Navigator.of(ctx).pop(),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          for (final fmt in formats)
            _sheetOptionRow(
              ctx,
              icon: fmt == 'QR Code' || fmt == 'Aztec' || fmt == 'PDF417'
                  ? Symbols.qr_code_2
                  : Symbols.barcode,
              label: fmt,
              selected: current == fmt,
              onTap: () => Navigator.of(ctx).pop(fmt),
            ),
        ],
      ),
    );
    if (picked != null) {
      setState(() => ctrl.text = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final auth = ref.watch(authStateProvider);
    final folders = ref.watch(vaultStateProvider.select((s) => s.folders));
    final activeFolderName = _folderId != null
        ? folders.where((f) => f.id == _folderId).firstOrNull?.name
        : null;
    final folderLabel =
        activeFolderName ?? (isVi ? 'Chưa phân loại' : 'Unfiled');
    final accountEmail = auth.email.trim();
    // Stitch create titles per kind (015/025/028/031/033/065-081).
    final createTitle = switch (_kind) {
      VaultItemKind.login => isVi ? 'Thêm đăng nhập' : 'New Login',
      VaultItemKind.paymentCard =>
        isVi ? 'Tạo thẻ thanh toán' : 'New Payment Card',
      VaultItemKind.bankAccount => isVi ? 'Thêm tài khoản' : 'New Account',
      VaultItemKind.cryptoWallet =>
        isVi ? 'Thêm ví crypto' : 'New Crypto Wallet',
      VaultItemKind.membershipCard =>
        isVi ? 'Thêm thẻ hội viên' : 'New Membership Card',
      VaultItemKind.passport => isVi ? 'Thêm hộ chiếu' : 'New Passport',
      VaultItemKind.idCard => isVi ? 'Thêm ID Card' : 'New ID Card',
      VaultItemKind.driverLicense =>
        isVi ? 'Thêm bằng lái xe' : 'New Driver License',
      VaultItemKind.medicalRecord =>
        isVi ? 'Thêm hồ sơ y tế' : 'New Medical Record',
      VaultItemKind.secureNote => isVi ? 'Thêm ghi chú' : 'New Secure Note',
      VaultItemKind.identity => isVi ? 'Thêm danh tính' : 'New Identity',
      VaultItemKind.softwareLicense =>
        isVi ? 'Thêm mã phần mềm' : 'New Software License',
      VaultItemKind.sshKey => isVi ? 'Thêm SSH Key' : 'New SSH Key',
      VaultItemKind.apiCredential =>
        isVi ? 'Thêm API Credential' : 'New API Credential',
      VaultItemKind.server => isVi ? 'Thêm máy chủ' : 'New Server',
      VaultItemKind.wifi => isVi ? 'Thêm mạng Wi-Fi' : 'New Wi-Fi Network',
    };

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Stitch Light Editor Header
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.close,
                      iconSize: 16,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/items'),
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
                    Expanded(
                      // Scale down instead of truncating ("Thê...") at
                      // 360px with star + Save pill beside the title.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          widget.itemId == null
                              ? createTitle
                              : (isVi ? 'Đang sửa' : 'Editing'),
                          maxLines: 1,
                          style: textTheme.headlineMedium
                              ?.copyWith(color: ov.onSurface),
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    ItemGlassCircleButton(
                      icon: Symbols.star,
                      iconSize: 16,
                      fill: _favorite ? 1.0 : 0.0,
                      iconColor: ov.primaryContainer,
                      onTap: () => setState(() => _favorite = !_favorite),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    FilledButton(
                      onPressed: _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: ov.primaryContainer,
                        foregroundColor: ov.onPrimary,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterLg,
                          vertical: OvSpacing.gutterSm,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        l10n.vaultSaveItem,
                        style: textTheme.labelLarge
                            ?.copyWith(color: ov.onPrimary),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    // Account & Interactive Folder Picker Strip
                    ItemAccountFolderStrip(
                      accountEmail: accountEmail,
                      folderLabel: folderLabel,
                      isUnfiled: _folderId == null,
                      onTapFolder: () => _openFolderPicker(folders, isVi),
                    ),

                    // Title & Icon Row
                    Row(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: ov.primaryContainer,
                                borderRadius:
                                    BorderRadius.circular(OvRadius.xl),
                              ),
                              child: Icon(
                                _kind.icon,
                                size: 28,
                                color: ov.onPrimary,
                              ),
                            ),
                            if (_favorite)
                              Positioned(
                                right: -4,
                                bottom: -4,
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: ov.surfaceContainerLowest,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Symbols.star,
                                    size: 12,
                                    fill: 1.0,
                                    color: ov.tertiary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          // Flat white title field: no glass/gradient/border.
                          child: Container(
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLowest,
                              borderRadius:
                                  BorderRadius.circular(OvRadius.xl),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterLg,
                              vertical: OvSpacing.gutterMd,
                            ),
                            child: TextField(
                              controller: _nameCtrl,
                              textInputAction: TextInputAction.next,
                              style: textTheme.titleMedium
                                  ?.copyWith(color: ov.onSurface),
                              decoration: InputDecoration(
                                filled: false,
                                isDense: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.zero,
                                hintText: '${l10n.vaultItemName} *',
                                hintStyle: textTheme.titleMedium
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: OvSpacing.gutterLg),

                    // Flat white form card: solid surface, no grey border,
                    // no gradient/glass. Clipped so swipe-reveal delete
                    // stays inside the rounded corners.
                    Container(
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ..._buildKindFormRows(ov, l10n, isVi, textTheme),
                          for (int i = 0; i < _extraFields.length; i++) ...[
                            _formDivider(ov),
                            _buildExtraFieldRow(_extraFields[i], ov, isVi),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterLg),

                    // Stitch add-field: centered text pill below the card.
                    Center(
                      child: InkWell(
                        onTap: () => _openAddFieldTypeSheet(isVi),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterMd,
                            vertical: OvSpacing.gutterXs,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Symbols.add, size: 14, color: ov.primary),
                              const SizedBox(width: OvSpacing.gutterXs),
                              Text(
                                _kind == VaultItemKind.login
                                    ? (isVi ? 'Thêm thông tin' : 'Add field')
                                    : (isVi
                                        ? 'Thêm trường mới'
                                        : 'Add new field'),
                                style: textTheme.labelLarge
                                    ?.copyWith(color: ov.primary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    if (_kind != VaultItemKind.secureNote) ...[
                      const SizedBox(height: OvSpacing.gutterLg),

                      // Stitch notes: plain px4 label + borderless field,
                      // no nested card.
                      Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterXs,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _fieldLabel(context, l10n.vaultNotes),
                          const SizedBox(height: OvSpacing.gutterXs),
                          TextField(
                            controller: _notesCtrl,
                            maxLines: 4,
                            style: textTheme.bodyMedium
                                ?.copyWith(color: ov.onSurface),
                            decoration: const InputDecoration(
                              filled: false,
                              isDense: true,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                      ),
                      ),
                    ],
                    if (_existing?.revisionDate != null &&
                        DateTime.tryParse(_existing!.revisionDate!) !=
                            null) ...[
                      const SizedBox(height: OvSpacing.gutterLg),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterXs,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Symbols.history,
                              size: 14,
                              color: ov.onSurfaceVariant,
                            ),
                            const SizedBox(width: OvSpacing.gutterXs),
                            Text(
                              '${isVi ? 'Cập nhật' : 'Updated'}: '
                              '${_formatRevisionDate(_existing!.revisionDate!)}',
                              style: textTheme.bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatRevisionDate(String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year}, '
        '${two(dt.hour)}:${two(dt.minute)}';
  }

  Widget _formDivider(OpenVaultThemeTokens ov) => itemHairlineDivider(ov);

  List<Widget> _buildKindFormRows(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    TextTheme textTheme,
  ) {
    final rows = <Widget>[];
    if (_kind == VaultItemKind.login) {
      final pw = _passwordCtrl.text;
      final strength = itemPasswordStrengthMeta(pw, ov, isVi);
      rows.addAll([
        _FormInputRow(
          controller: _usernameCtrl,
          label: isVi ? 'Tên đăng nhập' : 'Username',
        ),
        _formDivider(ov),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterMd,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel(context, isVi ? 'Mật khẩu' : 'Password'),
                    const SizedBox(height: OvSpacing.gutterXs),
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: !_revealedKeys.contains('password'),
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 13,
                        color: ov.onSurface,
                      ),
                      decoration: const InputDecoration(
                        filled: false,
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ),
              if (pw.isNotEmpty)
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: strength.color.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    strength.icon,
                    size: 14,
                    fill: 1.0,
                    color: strength.color,
                  ),
                ),
              _editorIconButton(
                icon: _revealedKeys.contains('password')
                    ? Symbols.visibility_off
                    : Symbols.visibility,
                color: ov.onSurfaceVariant,
                onTap: () => _toggleReveal('password'),
              ),
              _editorIconButton(
                icon: Symbols.autorenew,
                color: ov.primary,
                tooltip: l10n.quickGenerator,
                onTap: _generatePassword,
              ),
            ],
          ),
        ),
        _formDivider(ov),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterMd,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel(
                      context,
                      isVi
                          ? 'Mã xác thực một lần (2FA)'
                          : 'One-Time Password (2FA)',
                    ),
                    const SizedBox(height: OvSpacing.gutterXs),
                    TextField(
                      controller: _totpCtrl,
                      textInputAction: TextInputAction.next,
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 13,
                        color: ov.onSurface,
                      ),
                      decoration: const InputDecoration(
                        filled: false,
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              _editorIconButton(
                icon: Symbols.qr_code_scanner,
                color: ov.primary,
                size: 36,
                background: ov.secondaryContainer.withValues(alpha: 0.65),
                onTap: () => context.push('/totp/link'),
              ),
            ],
          ),
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _uriCtrl,
          label: isVi ? 'Trang web' : 'Website',
          keyboardType: TextInputType.url,
        ),
        _formDivider(ov),
        _switchRow(
          context,
          label: l10n.vaultAllowSubdomain,
          value: _allowSubdomain,
          onChanged: (v) => setState(() => _allowSubdomain = v),
        ),
      ]);
    } else if (_kind == VaultItemKind.paymentCard) {
      final detected = _detectCardBrand(_cardNumberCtrl.text) ?? _cardBrand;
      rows.addAll([
        _FormInputRow(
          controller: _cardHolderCtrl,
          label: isVi ? 'Chủ thẻ' : 'Cardholder Name',
        ),
        _formDivider(ov),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterMd,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel(context, isVi ? 'Số thẻ' : 'Card Number'),
                    const SizedBox(height: OvSpacing.gutterXs),
                    TextField(
                      controller: _cardNumberCtrl,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 13,
                        color: ov.onSurface,
                      ),
                      decoration: const InputDecoration(
                        filled: false,
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ),
              if (detected != null) ...[
                const SizedBox(width: OvSpacing.gutterMd),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: ov.secondaryContainer.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Text(
                    detected,
                    style: textTheme.labelSmall?.copyWith(color: ov.primary),
                  ),
                ),
              ],
            ],
          ),
        ),
        _formDivider(ov),
        IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: _FormInputRow(
                  controller: _cardExpMonthCtrl,
                  label: isVi ? 'Tháng' : 'Month',
                  keyboardType: TextInputType.number,
                  monospace: true,
                ),
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: ov.outlineVariant.withValues(alpha: 0.40),
              ),
              Expanded(
                child: _FormInputRow(
                  controller: _cardExpYearCtrl,
                  label: isVi ? 'Năm' : 'Year',
                  keyboardType: TextInputType.number,
                  monospace: true,
                ),
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: ov.outlineVariant.withValues(alpha: 0.40),
              ),
              Expanded(
                child: _FormInputRow(
                  controller: _cardCvvCtrl,
                  label: isVi ? 'Mã CVV' : 'CVV',
                  keyboardType: TextInputType.number,
                  monospace: true,
                ),
              ),
            ],
          ),
        ),
      ]);
    } else if (_kind == VaultItemKind.identity) {
      rows.addAll([
        _FormInputRow(
          controller: _idFirstCtrl,
          label: isVi ? 'Tên' : 'First Name',
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _idLastCtrl,
          label: isVi ? 'Họ' : 'Last Name',
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _idEmailCtrl,
          label: isVi ? 'Email chính' : 'Primary Email',
          keyboardType: TextInputType.emailAddress,
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _idPhoneCtrl,
          label: isVi ? 'Số điện thoại' : 'Phone',
          keyboardType: TextInputType.phone,
          monospace: true,
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _idAddressCtrl,
          label: isVi ? 'Địa chỉ giao hàng & Hóa đơn' : 'Shipping & Billing Address',
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _idCountryCtrl,
          label: isVi ? 'Quốc gia' : 'Country',
        ),
      ]);
    }

    if (_kind == VaultItemKind.secureNote) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterMd,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _fieldLabel(
                      context,
                      isVi ? 'Nội dung mã hóa' : 'Encrypted Content',
                    ),
                  ),
                  InkWell(
                    onTap: () =>
                        setState(() => _noteMonospace = !_noteMonospace),
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterSm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _noteMonospace
                            ? ov.secondaryContainer
                            : ov.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Text(
                        'Monospace',
                        style: OpenVaultTheme.monoStyle(
                          fontSize: 11,
                          color: _noteMonospace
                              ? ov.primary
                              : ov.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterXs),
              TextField(
                controller: _notesCtrl,
                maxLines: 7,
                minLines: 4,
                textInputAction: TextInputAction.newline,
                style: _noteMonospace
                    ? OpenVaultTheme.monoStyle(
                        fontSize: 13,
                        color: ov.onSurface,
                      )
                    : textTheme.bodyMedium?.copyWith(color: ov.onSurface),
                decoration: const InputDecoration(
                  filled: false,
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Schema fields for all kinds (including paymentCard `_ov_pin` etc.),
    // ordered and labelled as in the Stitch create screens; schema fields
    // Stitch only offers via add-field stay after the main rows so existing
    // values remain editable instead of being silently dropped.
    final order = _stitchFieldOrder(_kind);
    final visibleSpecs = _kind.schemaFields
        .where(
          (s) =>
              s.key != '_ov_card_theme' && s.key != '_ov_card_brand_color',
        )
        .toList()
      ..sort((a, b) {
        int rank(String key) {
          final i = order.indexOf(key);
          return i < 0 ? order.length : i;
        }

        return rank(a.key).compareTo(rank(b.key));
      });

    for (int i = 0; i < visibleSpecs.length; i++) {
      final spec = visibleSpecs[i];
      if (_kind == VaultItemKind.membershipCard && spec.key == 'tier') {
        continue; // rendered beside issuer below (Stitch 033 grid-cols-2)
      }
      if (rows.isNotEmpty) rows.add(_formDivider(ov));

      if (_kind == VaultItemKind.membershipCard && spec.key == 'issuer') {
        final tierSpec = visibleSpecs
            .where((e) => e.key == 'tier')
            .firstOrNull;
        rows.add(
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _FormInputRow(
                    controller: _customCtrls[spec.key]!,
                    label: _stitchSpecLabel(spec, isVi),
                  ),
                ),
                if (tierSpec != null) ...[
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: ov.outlineVariant.withValues(alpha: 0.40),
                  ),
                  Expanded(
                    child: _FormInputRow(
                      controller: _customCtrls[tierSpec.key]!,
                      label: _stitchSpecLabel(tierSpec, isVi),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
        continue;
      }

      if (_kind == VaultItemKind.membershipCard &&
          spec.key == 'barcode_format') {
        final current =
            (_customCtrls[spec.key]?.text ?? '').isEmpty
                ? 'Code 128'
                : _customCtrls[spec.key]!.text;
        rows.add(
          InkWell(
            onTap: () => _openBarcodeFormatPicker(isVi),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterMd,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(context, _stitchSpecLabel(spec, isVi)),
                  const SizedBox(height: OvSpacing.gutterXs),
                  Row(
                    children: [
                      Icon(Symbols.barcode, size: 14, color: ov.primary),
                      const SizedBox(width: OvSpacing.gutterXs),
                      Expanded(
                        child: Text(
                          current,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OpenVaultTheme.monoStyle(
                            fontSize: 13,
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                      Icon(
                        Symbols.expand_more,
                        size: 14,
                        color: ov.onSurfaceVariant,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      } else if (spec.isBoolean) {
        rows.add(
          _switchRow(
            context,
            label: _stitchSpecLabel(spec, isVi),
            value: _boolFields[spec.key] ?? false,
            onChanged: (v) => setState(() => _boolFields[spec.key] = v),
          ),
        );
      } else {
        final ctrl = _customCtrls[spec.key]!;
        final isMultiline = spec.key == 'seed_phrase' ||
            spec.key == 'public_key' ||
            spec.key == 'private_key' ||
            spec.key == 'mrz';
        final isSecret = spec.isSecret && !isMultiline;
        final revealed = _revealedKeys.contains(spec.key);
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterLg,
              vertical: OvSpacing.gutterMd,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel(
                        context,
                        '${_stitchSpecLabel(spec, isVi)}'
                        '${spec.required ? ' *' : ''}',
                      ),
                      const SizedBox(height: OvSpacing.gutterXs),
                      TextField(
                        controller: ctrl,
                        obscureText: isSecret && !revealed,
                        maxLines: isMultiline ? 3 : 1,
                        textInputAction: isMultiline
                            ? TextInputAction.newline
                            : TextInputAction.next,
                        style: spec.monospace
                            ? OpenVaultTheme.monoStyle(
                                fontSize: 13,
                                color: ov.onSurface,
                              )
                            : textTheme.bodyMedium
                                ?.copyWith(color: ov.onSurface),
                        decoration: const InputDecoration(
                          filled: false,
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isSecret)
                  _editorIconButton(
                    icon: revealed
                        ? Symbols.visibility_off
                        : Symbols.visibility,
                    color: ov.onSurfaceVariant,
                    onTap: () => _toggleReveal(spec.key),
                  ),
              ],
            ),
          ),
        );
      }
    }
    return rows;
  }


  /// Stitch create-screen field order per kind (025/028/031/033/065-081).
  List<String> _stitchFieldOrder(VaultItemKind kind) => switch (kind) {
        VaultItemKind.bankAccount => const [
            'bank_name', 'account_holder', 'account_number', 'branch',
            'routing_or_swift',
          ],
        VaultItemKind.cryptoWallet => const [
            'network', 'token_standard', 'wallet_address', 'seed_phrase',
            'private_key',
          ],
        VaultItemKind.membershipCard => const [
            'issuer', 'tier', 'member_id', 'holder_name', 'expiry_date',
            'barcode_format',
          ],
        VaultItemKind.passport => const [
            'passport_number', 'nationality', 'full_name', 'date_of_birth',
            'gender', 'place_of_birth', 'issue_date', 'expiry_date',
            'issuing_authority',
          ],
        VaultItemKind.idCard => const [
            'id_number', 'card_type', 'full_name', 'date_of_birth', 'gender',
            'place_of_origin', 'address', 'issue_date', 'expiry_date',
          ],
        VaultItemKind.driverLicense => const [
            'license_number', 'license_class', 'full_name', 'date_of_birth',
            'nationality', 'address', 'issue_date', 'expiry_date',
            'issuing_authority',
          ],
        VaultItemKind.medicalRecord => const [
            'blood_type', 'height_weight', 'insurance_number', 'allergies',
            'medications', 'emergency_contact', 'physician_name',
          ],
        VaultItemKind.softwareLicense => const [
            'license_key', 'version', 'publisher', 'registered_email',
            'purchase_date', 'renewal_date',
          ],
        VaultItemKind.sshKey => const [
            'key_type', 'comment', 'fingerprint', 'public_key',
            'private_key', 'passphrase',
          ],
        VaultItemKind.apiCredential => const [
            'provider', 'environment', 'api_key', 'api_secret', 'base_url',
            'scopes',
          ],
        VaultItemKind.server => const [
            'hostname', 'port', 'username', 'password', 'os', 'region',
          ],
        VaultItemKind.wifi => const [
            'ssid', 'security_type', 'password', 'router_ip',
            'frequency_band', 'router_admin_password',
          ],
        _ => const [],
      };

  /// Stitch VN/EN label for a schema field; falls back to the model label.
  String _stitchSpecLabel(VaultFieldSpec spec, bool isVi) {
    final vi = switch ((_kind, spec.key)) {
      (VaultItemKind.bankAccount, 'bank_name') => 'Ngân hàng',
      (VaultItemKind.bankAccount, 'account_holder') => 'Chủ tài khoản',
      (VaultItemKind.bankAccount, 'routing_or_swift') => 'Mã SWIFT',
      (VaultItemKind.cryptoWallet, 'network') => 'Mạng lưới',
      (VaultItemKind.cryptoWallet, 'seed_phrase') =>
        'Cụm từ khôi phục (12 từ)',
      (VaultItemKind.cryptoWallet, 'private_key') => 'Private Key',
      (VaultItemKind.membershipCard, 'member_id') => 'Mã hội viên',
      (VaultItemKind.membershipCard, 'holder_name') => 'Họ tên trên thẻ',
      (VaultItemKind.membershipCard, 'expiry_date') => 'Hết hạn',
      (VaultItemKind.passport, 'nationality') => 'Quốc gia cấp',
      (VaultItemKind.passport, 'issuing_authority') => 'Cơ quan cấp',
      (VaultItemKind.passport, 'expiry_date') => 'Ngày hết hạn',
      (VaultItemKind.idCard, 'id_number') => 'Số CCCD / ID',
      (VaultItemKind.driverLicense, 'license_number') => 'Số GPLX',
      (VaultItemKind.driverLicense, 'expiry_date') => 'Có giá trị đến',
      (VaultItemKind.medicalRecord, 'insurance_number') => 'Số thẻ BHYT',
      (VaultItemKind.medicalRecord, 'physician_name') =>
        'Bác sĩ / Cơ sở khám',
      (VaultItemKind.softwareLicense, 'license_key') =>
        'Mã bản quyền (License Key)',
      (VaultItemKind.softwareLicense, 'renewal_date') => 'Hết hạn gia hạn',
      (VaultItemKind.sshKey, 'fingerprint') => 'Fingerprint (SHA256)',
      (VaultItemKind.apiCredential, 'api_key') =>
        'Publishable Key / Client ID',
      (VaultItemKind.apiCredential, 'api_secret') => 'Secret Key / Token',
      (VaultItemKind.apiCredential, 'base_url') => 'Endpoint URL',
      (VaultItemKind.apiCredential, 'scopes') => 'Phạm vi quyền (Scopes)',
      (VaultItemKind.server, 'hostname') => 'Địa chỉ IP / Host',
      (VaultItemKind.server, 'username') => 'Tên đăng nhập (Username)',
      (VaultItemKind.server, 'password') => 'Mật khẩu / Root Pass',
      (VaultItemKind.server, 'region') => 'Khu vực',
      _ => null,
    };
    if (isVi && vi != null) return vi;
    return spec.label(isVi);
  }

  Widget _buildExtraFieldRow(
    _ExtraFieldEntry entry,
    OpenVaultThemeTokens ov,
    bool isVi,
  ) {
    final labelLower = entry.labelCtrl.text.toLowerCase();
    final isMultiline = labelLower.contains('khôi phục') ||
        labelLower.contains('recovery') ||
        entry.valueCtrl.text.contains('\n');
    // Stitch 015: swipe left reveals an 88px red delete action; there is
    // no always-visible trash icon on custom-field rows.
    return _SwipeRevealDelete(
      key: ValueKey('extra-swipe-${entry.id}'),
      isVi: isVi,
      onDelete: () => _confirmDeleteExtraField(entry, isVi),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterLg,
          vertical: OvSpacing.gutterMd,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: entry.labelCtrl,
                  textInputAction: TextInputAction.next,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: ov.onSurfaceVariant),
                  decoration: InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    isDense: true,
                    hintText: isVi ? 'Tên trường' : 'Field label',
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterXs),
                TextField(
                  controller: entry.valueCtrl,
                  obscureText: !isMultiline && entry.isSecret && !entry.revealed,
                  maxLines: isMultiline ? 3 : 1,
                  textInputAction: isMultiline
                      ? TextInputAction.newline
                      : TextInputAction.next,
                  style: (entry.isSecret || isMultiline)
                      ? OpenVaultTheme.monoStyle(
                          fontSize: 13,
                          color: ov.onSurface,
                        )
                      : Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: ov.onSurface),
                  decoration: InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    isDense: true,
                    hintText: isVi ? 'Nhập giá trị...' : 'Enter value...',
                  ),
                ),
              ],
            ),
          ),
          if (isMultiline)
            _editorIconButton(
              icon: Symbols.content_paste,
              color: ov.primary,
              tooltip: isVi ? 'Dán mã' : 'Paste codes',
              onTap: () async {
                final data = await Clipboard.getData('text/plain');
                final text = data?.text?.trim() ?? '';
                if (text.isNotEmpty) {
                  setState(() => entry.valueCtrl.text = text);
                }
              },
            ),
          if (entry.isSecret && !isMultiline)
            _editorIconButton(
              icon: entry.revealed
                  ? Symbols.visibility_off
                  : Symbols.visibility,
              color: ov.onSurfaceVariant,
              onTap: () => setState(() => entry.revealed = !entry.revealed),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteExtraField(
    _ExtraFieldEntry entry,
    bool isVi,
  ) async {
    final hasContent = entry.labelCtrl.text.trim().isNotEmpty ||
        entry.valueCtrl.text.trim().isNotEmpty;
    if (hasContent) {
      final ov = context.ov;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: ov.surfaceContainerLowest,
          title: Text(isVi ? 'Xóa trường này?' : 'Delete this field?'),
          content: Text(
            isVi
                ? 'Trường "${entry.labelCtrl.text.trim()}" sẽ bị xóa khỏi '
                    'mục này khi bạn lưu.'
                : 'The field "${entry.labelCtrl.text.trim()}" will be '
                    'removed from this item when you save.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(isVi ? 'Hủy' : 'Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: TextButton.styleFrom(foregroundColor: ov.error),
              child: Text(isVi ? 'Xóa' : 'Delete'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _extraFields.removeWhere((e) => e.id == entry.id);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      entry.dispose();
    });
  }
}

/// Swipe-left-to-reveal delete (Stitch editor rows): foreground slides
/// 88px left over a flat error-red action; tapping it deletes (the caller
/// confirms first when the field has content). Vertical scrolling and
/// text-field taps are untouched.
class _SwipeRevealDelete extends StatefulWidget {
  const _SwipeRevealDelete({
    super.key,
    required this.child,
    required this.onDelete,
    required this.isVi,
  });

  final Widget child;
  final VoidCallback onDelete;
  final bool isVi;

  @override
  State<_SwipeRevealDelete> createState() => _SwipeRevealDeleteState();
}

class _SwipeRevealDeleteState extends State<_SwipeRevealDelete> {
  static const double _actionWidth = 88;
  double _offset = 0;
  bool _dragging = false;

  void _snap() {
    setState(() {
      _offset = _offset < -_actionWidth / 2 ? -_actionWidth : 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return ClipRect(
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: _actionWidth,
                child: Material(
                  color: ov.error,
                  child: InkWell(
                    onTap: widget.onDelete,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Symbols.delete, size: 20, color: ov.onError),
                        const SizedBox(height: 2),
                        Text(
                          widget.isVi ? 'Xóa' : 'Delete',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: ov.onError),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => _dragging = true,
            onHorizontalDragUpdate: (details) {
              setState(() {
                _offset = (_offset + details.delta.dx)
                    .clamp(-_actionWidth, 0.0);
              });
            },
            onHorizontalDragEnd: (_) {
              _dragging = false;
              _snap();
            },
            onHorizontalDragCancel: () {
              _dragging = false;
              _snap();
            },
            child: AnimatedContainer(
              duration: _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(_offset, 0, 0),
              // Opaque flat white so the red action only shows on swipe.
              color: ov.surfaceContainerLowest,
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

/// Stitch sheet header: label-sm variant + 28 circle close.
Widget _sheetHeader(
  BuildContext context,
  String title,
  VoidCallback onClose,
) {
  final ov = context.ov;
  return Row(
    children: [
      Expanded(
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: ov.onSurfaceVariant),
        ),
      ),
      InkWell(
        onTap: onClose,
        customBorder: const CircleBorder(),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: ov.surfaceContainerLow,
            shape: BoxShape.circle,
          ),
          child: Icon(Symbols.close, size: 14, color: ov.onSurfaceVariant),
        ),
      ),
    ],
  );
}

/// Stitch sheet/menu row: px4-8 py6-8 radius 12-20, icon tile 32 radius 16
/// tinted, label-md truncate, check 14 primary when selected.
Widget _sheetOptionRow(
  BuildContext context, {
  required IconData icon,
  required String label,
  required VoidCallback onTap,
  bool selected = false,
  bool showLock = false,
  Color? iconColor,
}) {
  final ov = context.ov;
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(OvRadius.md),
    child: Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterXs,
        vertical: OvSpacing.gutterSm,
      ),
      decoration: BoxDecoration(
        color: selected
            ? ov.secondaryContainer.withValues(alpha: 0.40)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(OvRadius.md),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: (iconColor ?? ov.primary).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(OvRadius.md),
            ),
            child: Icon(icon, size: 16, color: iconColor ?? ov.primary),
          ),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(color: ov.onSurface),
            ),
          ),
          if (showLock)
            Icon(Symbols.lock, size: 14, color: ov.onSurfaceVariant),
          if (selected) Icon(Symbols.check, size: 14, color: ov.primary),
        ],
      ),
    ),
  );
}

/// Stitch trailing field action: p4 circle, icon 16 (QR: 36 circle).
Widget _editorIconButton({
  required IconData icon,
  required VoidCallback onTap,
  required Color color,
  String? tooltip,
  Color? background,
  double size = 32,
}) {
  return IconButton(
    onPressed: onTap,
    tooltip: tooltip,
    iconSize: 16,
    padding: const EdgeInsets.all(4),
    constraints: BoxConstraints.tightFor(width: size, height: size),
    style: background == null
        ? null
        : IconButton.styleFrom(backgroundColor: background),
    icon: Icon(icon, color: color),
  );
}

Widget _switchRow(
  BuildContext context, {
  required String label,
  required bool value,
  required ValueChanged<bool> onChanged,
}) {
  final ov = context.ov;
  return Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: OvSpacing.gutterLg,
      vertical: OvSpacing.gutterSm,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: ov.onSurface),
          ),
        ),
        const SizedBox(width: OvSpacing.gutterMd),
        Switch(value: value, onChanged: onChanged),
      ],
    ),
  );
}

Widget _fieldLabel(BuildContext context, String label) {
  final ov = context.ov;
  return Text(
    label,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context)
        .textTheme
        .labelSmall
        ?.copyWith(color: ov.onSurfaceVariant),
  );
}

/// Stitch field row: px16 py12, label-sm above borderless body-md value
/// inside the group card (no filled box, no floating Material label).
class _FormInputRow extends StatelessWidget {
  const _FormInputRow({
    required this.controller,
    required this.label,
    this.keyboardType,
    this.monospace = false,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(context, label),
          const SizedBox(height: OvSpacing.gutterXs),
          TextField(
            controller: controller,
            keyboardType: keyboardType,
            textInputAction: TextInputAction.next,
            style: monospace
                ? OpenVaultTheme.monoStyle(fontSize: 13, color: ov.onSurface)
                : Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: ov.onSurface),
            decoration: const InputDecoration(
              filled: false,
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }
}
