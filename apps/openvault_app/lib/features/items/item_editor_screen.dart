import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/item_avatar_customization.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import 'item_avatar_sheet.dart';
import 'item_shared_widgets.dart';
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/ov_popup_dialog.dart';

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
  }) : labelCtrl = TextEditingController(text: label),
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
    this.schemaKey,
  });

  final IconData icon;
  final String labelVi;
  final String labelEn;
  final bool isSecret;

  /// When set, picking this preset reveals the existing schema field
  /// with this storage key instead of creating a duplicate custom field.
  final String? schemaKey;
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
  late TextEditingController _appPackageCtrl;

  /// Web URIs beyond the first. These used to be preserved hidden
  /// on save, so a link added by the autofill picker (e.g. a second
  /// website) was invisible in the editor and could never be
  /// removed there — swiping the empty Android-app field deleted
  /// nothing and the hidden link stayed. Each extra website is now
  /// its own editable, swipe-deletable row.
  final List<TextEditingController> _extraUriCtrls = [];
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

  /// Avatar/logo customization (Stitch 028 picker sheet), persisted
  /// in the encrypted `_ov_icon` field on save.
  ItemAvatarCustomization _avatar = const ItemAvatarCustomization();
  late List<VaultPasskeySummary> _passkeys;
  bool _favorite = false;
  String? _cardBrand;
  int _extraCounter = 0;
  bool _noteMonospace = true;

  /// Picker-only schema fields (Stitch add-field options) the user has
  /// revealed in this session; ones already holding a value always show.
  final Set<String> _shownPickerKeys = {};

  /// Identity country is not a Stitch field: shown only when it already
  /// holds a value or is re-added from the add-field picker.
  bool _showCountry = false;

  /// Snapshot of every editable value at open; back/close with
  /// unsaved changes prompts save/discard/cancel (Bùi 2026-12-20).
  String _initialSnapshot = '';
  bool _allowPop = false;
  bool _saving = false;

  String _snapshot() => jsonEncode({
    'kind': _kind.name,
    'folderId': _folderId,
    'favorite': _favorite,
    'cardBrand': _cardBrand,
    'avatar': _avatar.encode(),
    'passkeys': [for (final p in _passkeys) p.credentialId],
    'fields': [
      _nameCtrl.text,
      _notesCtrl.text,
      _usernameCtrl.text,
      _passwordCtrl.text,
      _totpCtrl.text,
      _uriCtrl.text,
      _appPackageCtrl.text,
      _cardHolderCtrl.text,
      _cardNumberCtrl.text,
      _cardExpMonthCtrl.text,
      _cardExpYearCtrl.text,
      _cardCvvCtrl.text,
      _idFirstCtrl.text,
      _idLastCtrl.text,
      _idEmailCtrl.text,
      _idPhoneCtrl.text,
      _idAddressCtrl.text,
      _idCountryCtrl.text,
      for (final c in _extraUriCtrls) c.text,
    ],
    'custom': {for (final e in _customCtrls.entries) e.key: e.value.text},
    'bools': _boolFields,
    'extra': [
      for (final e in _extraFields)
        [e.labelCtrl.text, e.valueCtrl.text, e.isSecret],
    ],
  });

  bool get _isDirty =>
      _initialSnapshot.isNotEmpty && _snapshot() != _initialSnapshot;

  Future<void> _requestClose() async {
    if (!_isDirty) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/items');
      }
      return;
    }
    final vi = context.l10n.localeName.startsWith('vi');
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(vi ? 'Chưa lưu thay đổi' : 'Unsaved changes'),
        content: Text(
          vi
              ? 'Bạn có thay đổi chưa lưu. Lưu lại hay bỏ?'
              : 'You have unsaved changes. Save or discard them?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: Text(vi ? 'Huỷ' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('discard'),
            child: Text(vi ? 'Bỏ' : 'Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: Text(vi ? 'Lưu' : 'Save'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'save':
        await _save();
      case 'discard':
        setState(() => _allowPop = true);
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/items');
        }
    }
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.itemId != null
        ? ref.read(vaultStateProvider.notifier).findById(widget.itemId!)
        : null;
    _existing = existing;
    _kind = existing?.kind ?? widget.initialKind;
    _folderId = existing?.folderId;
    _passkeys = [...?existing?.passkeys];
    _favorite = existing?.favorite ?? false;
    _cardBrand = existing?.cardBrand;
    _avatar = ItemAvatarCustomization.parse(existing?.ovIcon);

    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _notesCtrl = TextEditingController(text: existing?.notes ?? '');
    _usernameCtrl = TextEditingController(text: existing?.username ?? '');
    _passwordCtrl = TextEditingController(text: existing?.password ?? '');
    _totpCtrl = TextEditingController(text: existing?.totp ?? '');
    // Split stored URIs: androidapp://<package> entries are the linked
    // Android apps (Bitwarden-standard URI form, encrypted with the
    // item); everything else is a website. Previously an androidapp
    // URI showed up raw in the Website field, or stayed invisible
    // when it was not the first URI, so there was no way to link an
    // app to a login from the editor.
    final existingUris = existing?.uris ?? const <String>[];
    bool isAppUri(String u) =>
        u.trim().toLowerCase().startsWith('androidapp://');
    final webUris = existingUris.where((u) => !isAppUri(u)).toList();
    _extraUriCtrls.addAll(
      webUris.skip(1).map((u) => TextEditingController(text: u)),
    );
    _uriCtrl = TextEditingController(text: webUris.firstOrNull ?? '');
    _appPackageCtrl = TextEditingController(
      text: existingUris
          .where(isAppUri)
          .map(
            (u) => u
                .trim()
                .substring('androidapp://'.length)
                .split('/')
                .first
                .trim(),
          )
          .where((p) => p.isNotEmpty)
          .join(', '),
    );
    _cardHolderCtrl = TextEditingController(
      text: existing?.cardHolderName ?? '',
    );
    _cardNumberCtrl = TextEditingController(text: existing?.cardNumber ?? '');
    _cardExpMonthCtrl = TextEditingController(
      text: existing?.cardExpMonth ?? '',
    );
    _cardExpYearCtrl = TextEditingController(text: existing?.cardExpYear ?? '');
    _cardCvvCtrl = TextEditingController(text: existing?.cardCode ?? '');
    _idFirstCtrl = TextEditingController(
      text: existing?.identityFirstName ?? '',
    );
    _idLastCtrl = TextEditingController(text: existing?.identityLastName ?? '');
    _idEmailCtrl = TextEditingController(text: existing?.identityEmail ?? '');
    _idPhoneCtrl = TextEditingController(text: existing?.identityPhone ?? '');
    _idAddressCtrl = TextEditingController(
      text: existing?.identityAddress ?? '',
    );
    _idCountryCtrl = TextEditingController(
      text: existing?.identityCountry ?? '',
    );

    _initCustomControllers(existing);
    _showCountry = _idCountryCtrl.text.trim().isNotEmpty;
    if (_totpCtrl.text.trim().isNotEmpty) _shownPickerKeys.add('__totp__');
    if (_appPackageCtrl.text.trim().isNotEmpty) {
      _shownPickerKeys.add('__android_app__');
    }
    for (final spec in _kind.schemaFields) {
      if (!_pickerOnlyKeys.contains(spec.key)) continue;
      final hasValue = spec.isBoolean
          ? (_boolFields[spec.key] ?? false)
          : (_customCtrls[spec.key]?.text.trim().isNotEmpty ?? false);
      if (hasValue) _shownPickerKeys.add(spec.key);
    }
    // Empty promoted optional fields stay hidden; existing values
    // render, and “Thêm thông tin” re-adds them.
    if (_kind == VaultItemKind.login && existing != null) {
      final stored =
          existing.fieldValue('_ov_recovery_codes') ??
          existing.fieldValue('recovery_codes') ??
          '';
      final hasRecoveryEntry = _extraFields.any(
        (f) =>
            f.labelCtrl.text.toLowerCase().contains('khôi phục') ||
            f.labelCtrl.text.toLowerCase().contains('recovery'),
      );
      if (stored.trim().isNotEmpty && !hasRecoveryEntry) {
        // Stored custom-field label: resolve by locale, no context yet.
        final l10n = lookupAppLocalizations(ref.read(appLocaleProvider));
        _extraFields.add(
          _ExtraFieldEntry(
            id: 'extra_${_extraCounter++}',
            label: l10n.itemRecoveryCodes,
            value: stored.trim(),
            isSecret: true,
          ),
        );
      }
    }
    _initialSnapshot = _snapshot();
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

  /// Schema keys Stitch only offers through the add-field picker, per
  /// kind. Hidden while empty so the create screen matches Stitch;
  /// storage keys are unchanged and existing values always render.
  Set<String> get _pickerOnlyKeys => switch (_kind) {
    VaultItemKind.paymentCard => const {'_ov_pin'},
    VaultItemKind.bankAccount => const {'pin', 'iban'},
    VaultItemKind.cryptoWallet => const {'passphrase'},
    VaultItemKind.membershipCard => const {'barcode_value'},
    VaultItemKind.passport => const {'mrz'},
    VaultItemKind.idCard => const {'issuing_authority'},
    VaultItemKind.apiCredential => const {'expiry_date'},
    VaultItemKind.server => const {'ssh_key_ref'},
    VaultItemKind.wifi => const {'hidden_ssid'},
    _ => const {},
  };

  /// Stitch fields with no native/schema storage (identity date of
  /// birth / company, secure-note category / extra protection) live as
  /// labelled custom fields, rendered in Stitch position. Empty ones
  /// are dropped on save, so nothing fake is persisted.
  List<String> get _promotedLabelsVi => switch (_kind) {
    VaultItemKind.identity => const ['Ngày sinh', 'Công ty · Chức danh'],
    VaultItemKind.secureNote => const ['Phân loại', 'Bảo vệ thêm'],
    _ => const [],
  };

  bool _isPromotedExtra(_ExtraFieldEntry entry) {
    if (_promotedLabelsVi.isEmpty) return false;
    final label = entry.labelCtrl.text.trim().toLowerCase();
    const aliases = {
      'ngày sinh',
      'date of birth',
      'công ty · chức danh',
      'công ty/chức danh',
      'company · title',
      'phân loại',
      'category',
      'bảo vệ thêm',
      'extra protection',
    };
    return aliases.contains(label);
  }

  _ExtraFieldEntry? _promotedEntry(String labelVi, String labelEn) {
    const extraAliases = {
      'Công ty · Chức danh': {'công ty/chức danh', 'công ty - chức danh'},
    };
    final wanted = {
      labelVi.toLowerCase(),
      labelEn.toLowerCase(),
      ...?extraAliases[labelVi],
    };
    for (final e in _extraFields) {
      if (wanted.contains(e.labelCtrl.text.trim().toLowerCase())) return e;
    }
    return null;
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
        alias([
          'cardholderName',
          'cardholder',
          'holderName',
          'nameOnCard',
          'Chủ thẻ',
          'Họ tên trên thẻ',
        ], _cardHolderCtrl);
        alias(['cardNumber', 'number', 'Số thẻ'], _cardNumberCtrl);
        alias(['expMonth', 'expiryMonth', 'Tháng'], _cardExpMonthCtrl);
        alias(['expYear', 'expiryYear', 'Năm'], _cardExpYearCtrl);
        alias(['cardCode', 'cvv', 'cvc', 'Mã CVV'], _cardCvvCtrl);
        // Brand/type is derived from the number and shown as a chip.
        if ([
          'cardBrand',
          'brand',
          'cardType',
          'type',
          'Loại thẻ',
        ].map(norm).contains(n)) {
          if ((_cardBrand ?? '').isEmpty && v.isNotEmpty) _cardBrand = v;
          return true;
        }
        if ([
          'expiry',
          'expiration',
          'expiryDate',
          'Hết hạn',
          'Ngày hết hạn',
        ].map(norm).contains(n)) {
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
        alias([
          'address',
          'Địa chỉ',
          'Địa chỉ giao hàng & Hóa đơn',
        ], _idAddressCtrl);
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
    for (final ctrl in _extraUriCtrls) {
      ctrl.dispose();
    }
    _appPackageCtrl.dispose();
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
    final generated = RustCryptoBridge.instance.generateRandomPassword(
      length: 18,
    );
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

  /// Browser packages can never be an autofill target (native refuses
  /// package-only matching for them: without a web host the site is
  /// unknown), so linking one would silently never fill. Reject it
  /// here instead of storing a dead link. Keep in sync with
  /// AutofillSnapshot.BROWSER_PACKAGES.
  static const _browserPackages = {
    'com.android.chrome',
    'com.chrome.beta',
    'com.chrome.dev',
    'com.chrome.canary',
    'org.chromium.chrome',
    'com.microsoft.emmx',
    'com.microsoft.emmx.beta',
    'com.microsoft.emmx.dev',
    'com.microsoft.emmx.canary',
    'com.brave.browser',
    'com.brave.browser_beta',
    'com.brave.browser_nightly',
    'com.sec.android.app.sbrowser',
    'com.sec.android.app.sbrowser.beta',
    'org.mozilla.firefox',
    'org.mozilla.firefox_beta',
    'org.mozilla.fenix',
    'org.mozilla.focus',
    'org.mozilla.klar',
    'com.opera.browser',
    'com.opera.browser.beta',
    'com.opera.mini.native',
    'com.opera.gx',
    'com.vivaldi.browser',
    'com.duckduckgo.mobile.android',
    'com.kiwibrowser.browser',
    'com.coccoc.trinhduyet',
    'com.yandex.browser',
    'com.naver.whale',
    'net.quetta.browser',
    'net.waterfox.android.release',
    'com.amazon.cloud9',
  };

  /// Parses the Android-app field into exact package names, or null
  /// when any entry is not a valid package. Accepts a bare package
  /// (com.example.app), an androidapp:// URI, or a Play Store link
  /// (the id= parameter is the package). Matching stays exact
  /// package equality natively; nothing here widens it.
  List<String>? _parseAppPackages(String raw) {
    final packages = <String>[];
    final seen = <String>{};
    for (final token in raw.split(RegExp(r'[\s,;]+'))) {
      var value = token.trim();
      if (value.isEmpty) continue;
      if (value.toLowerCase().startsWith('androidapp://')) {
        value = value.substring('androidapp://'.length).split('/').first;
      } else if (value.contains('play.google.com')) {
        value = Uri.tryParse(value)?.queryParameters['id'] ?? '';
      }
      final valid = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$')
          .hasMatch(value);
      if (!valid || _browserPackages.contains(value.toLowerCase())) {
        return null;
      }
      if (seen.add(value.toLowerCase())) packages.add(value);
    }
    return packages;
  }

  Future<void> _save() async {
    final title = _nameCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.vaultItemName)));
      return;
    }

    // An androidapp:// value typed into Website is a linked app, not
    // a website: move it to the package list instead of storing it
    // as a broken web URI.
    var webUri = _uriCtrl.text.trim();
    var appPackagesRaw = _appPackageCtrl.text;
    if (webUri.toLowerCase().startsWith('androidapp://')) {
      appPackagesRaw = '$appPackagesRaw $webUri';
      webUri = '';
    }
    final extraWebUris = <String>[];
    for (final ctrl in _extraUriCtrls) {
      final value = ctrl.text.trim();
      if (value.isEmpty) continue;
      if (value.toLowerCase().startsWith('androidapp://')) {
        appPackagesRaw = '$appPackagesRaw $value';
      } else if (!extraWebUris.contains(value)) {
        extraWebUris.add(value);
      }
    }
    final appPackages = _parseAppPackages(appPackagesRaw);
    if (appPackages == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.itemAndroidAppInvalid)),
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
          final replacedByRecoveryEntry =
              cf.name == '_ov_recovery_codes' &&
              _extraFields.any(
                (f) =>
                    f.labelCtrl.text.toLowerCase().contains('recovery') ||
                    f.labelCtrl.text.contains('Khôi') ||
                    f.labelCtrl.text.contains('khôi'),
              );
          // Used-index state survives edits unless the codes
          // themselves changed (indexes would no longer line up).
          final recoveryEntry = _extraFields.where(
            (f) =>
                f.labelCtrl.text.toLowerCase().contains('recovery') ||
                f.labelCtrl.text.contains('Khôi') ||
                f.labelCtrl.text.contains('khôi'),
          );
          final codesChanged =
              cf.name == '_ov_recovery_used' &&
              recoveryEntry.isNotEmpty &&
              recoveryEntry.first.valueCtrl.text.trim() !=
                  (_existing!.fieldValue('_ov_recovery_codes') ??
                          _existing!.fieldValue('recovery_codes') ??
                          '')
                      .trim();
          if (!replacedByRecoveryEntry && !codesChanged) {
            customFields.add(cf);
          }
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

    if (_saving) return;
    _saving = true;
    // Optimistic save: encrypt + apply locally + queue the encrypted
    // change for background sync, then return immediately instead of
    // waiting for the server round-trip.
    final saved = ref
        .read(vaultStateProvider.notifier)
        .saveItemOptimistic(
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
            uris: [
              if (webUri.isNotEmpty) webUri,
              ...extraWebUris,
              // Linked Android apps, Bitwarden-standard form; native
              // autofill exact-matches these package names.
              for (final pkg in appPackages) 'androidapp://$pkg',
            ],
            passkeys: _passkeys,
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
            ovIcon: _avatar.encode(),
            // Subdomain autofill is a global Security setting now; the
            // legacy per-item flag is preserved untouched for compatibility.
            allowSubdomain: _existing?.allowSubdomain ?? false,
            revisionDate: _existing?.revisionDate,
            deletedDate: _existing?.deletedDate,
            rawEncryptedJson: _existing?.rawEncryptedJson,
          ),
        );
    if (!mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Preserve the navigation stack below the editor: using go() here
      // replaced the whole stack with the detail screen as root, so the
      // Android back gesture exited the app instead of returning to the
      // vault/list the user came from.
      if (widget.itemId != null && context.canPop()) {
        // Editing: return to the detail screen already below.
        context.pop();
      } else if (context.canPop()) {
        // Creating: swap the editor for the new item's detail, keeping
        // the vault/list underneath for the back gesture.
        context.pushReplacement('/items/detail/${saved.id}');
      } else {
        // Deep-linked editor with nothing below: land on the vault tab
        // first, then push detail so back returns there, not out of app.
        final router = GoRouter.of(context);
        router.go('/items');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          router.push('/items/detail/${saved.id}');
        });
      }
    });
  }

  /// Move-to-trash from the editor (existing items only). The
  /// editor previously had no item delete at all — only the
  /// detail screen did — so deleting from the login edit screen
  /// was impossible. Same confirm/sync/error contract as detail.
  Future<void> _confirmDeleteItem() async {
    final itemId = widget.itemId;
    if (itemId == null) return;
    final l10n = context.l10n;
    final confirmed = await ovShowDialog<bool>(
      context: context,
      builder: (ctx) => OvPopupDialog(
        icon: Symbols.delete_outline,
        tone: OvPopupTone.destructive,
        title: l10n.itemMoveToTrashTitle,
        message: l10n.itemMoveToTrashBody,
        actions: [
          OvPopupAction.secondary(
            label: l10n.vaultCancel,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          OvPopupAction.destructive(
            label: l10n.itemDelete,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final notifier = ref.read(vaultStateProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await notifier.syncSoftDelete(itemId);
    if (!mounted) return;
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(content: Text(ref.read(vaultStateProvider).syncStatus)),
      );
      return;
    }
    // Editor sits above the detail screen, which would still
    // render the trashed item: land on the vault list instead of
    // popping once back into it. Unsaved edits are discarded only
    // after the explicit trash confirmation above.
    context.go('/items');
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.itemMovedToTrash),
          action: SnackBarAction(
            label: l10n.itemUndo,
            onPressed: () => notifier.syncRestore(itemId),
          ),
        ),
      );
  }

  Future<void> _openFolderPicker(List<VaultFolder> folders) async {
    final l10n = context.l10n;
    final ov = context.ov;
    final picked = await showItemGlassSheet<String?>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHeader(
            ctx,
            l10n.itemSelectFolder,
            () => Navigator.of(ctx).pop(),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          _sheetOptionRow(
            ctx,
            icon: Symbols.folder_off,
            iconColor: ov.onSurfaceVariant,
            label: l10n.itemUnfiled,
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
          icon: Symbols.timer,
          labelVi: 'Mã xác thực một lần (2FA)',
          labelEn: 'One-Time Password (2FA)',
          isSecret: true,
          schemaKey: '__totp__',
        ),
        _FieldPreset(
          icon: Symbols.android,
          labelVi: 'Ứng dụng Android',
          labelEn: 'Android app',
          schemaKey: '__android_app__',
        ),
        _FieldPreset(icon: Symbols.notes, labelVi: 'Văn bản', labelEn: 'Text'),
        _FieldPreset(
          icon: Symbols.language,
          labelVi: 'Trang web',
          labelEn: 'Website',
        ),
        _FieldPreset(icon: Symbols.mail, labelVi: 'Email', labelEn: 'Email'),
        _FieldPreset(
          icon: Symbols.visibility_off,
          labelVi: 'Mật khẩu ẩn',
          labelEn: 'Hidden Password',
          isSecret: true,
        ),
        _FieldPreset(
          icon: Symbols.call,
          labelVi: 'Số điện thoại',
          labelEn: 'Phone Number',
        ),
        _FieldPreset(
          icon: Symbols.help,
          labelVi: 'Câu hỏi bảo mật',
          labelEn: 'Security Question',
          isSecret: true,
        ),
        _FieldPreset(
          icon: Symbols.key,
          labelVi: 'Mã khôi phục',
          labelEn: 'Recovery Codes',
          isSecret: true,
        ),
      ],
      VaultItemKind.paymentCard => const [
        _FieldPreset(
          icon: Symbols.pin,
          labelVi: 'Mã PIN thẻ',
          labelEn: 'Card PIN',
          isSecret: true,
          schemaKey: '_ov_pin',
        ),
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
          icon: Symbols.pin,
          labelVi: 'Mã PIN giao dịch',
          labelEn: 'Transaction PIN',
          isSecret: true,
          schemaKey: 'pin',
        ),
        _FieldPreset(
          icon: Symbols.tag,
          labelVi: 'Số IBAN',
          labelEn: 'IBAN',
          schemaKey: 'iban',
        ),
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
          icon: Symbols.password,
          labelVi: 'Passphrase',
          labelEn: 'Passphrase',
          isSecret: true,
          schemaKey: 'passphrase',
        ),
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
          icon: Symbols.barcode,
          labelVi: 'Giá trị mã vạch / QR',
          labelEn: 'Barcode / QR Value',
          schemaKey: 'barcode_value',
        ),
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
        _FieldPreset(
          icon: Symbols.document_scanner,
          labelVi: 'Mã MRZ',
          labelEn: 'MRZ',
          isSecret: true,
          schemaKey: 'mrz',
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
        _FieldPreset(
          icon: Symbols.approval,
          labelVi: 'Nơi cấp',
          labelEn: 'Issuing Authority',
          schemaKey: 'issuing_authority',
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
          icon: Symbols.category,
          labelVi: 'Phân loại',
          labelEn: 'Category',
        ),
        _FieldPreset(
          icon: Symbols.shield_lock,
          labelVi: 'Bảo vệ thêm',
          labelEn: 'Extra Protection',
        ),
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
        _FieldPreset(
          icon: Symbols.public,
          labelVi: 'Quốc gia',
          labelEn: 'Country',
          schemaKey: '__country__',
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
        _FieldPreset(
          icon: Symbols.calendar_today,
          labelVi: 'Ngày hết hạn',
          labelEn: 'Expiry Date',
          schemaKey: 'expiry_date',
        ),
      ],
      VaultItemKind.server => const [
        _FieldPreset(
          icon: Symbols.key,
          labelVi: 'SSH Key liên kết',
          labelEn: 'Linked SSH Key',
          schemaKey: 'ssh_key_ref',
        ),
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
        _FieldPreset(
          icon: Symbols.visibility_off,
          labelVi: 'Mạng ẩn (Hidden SSID)',
          labelEn: 'Hidden Network',
          schemaKey: 'hidden_ssid',
        ),
      ],
    };

    if (_kind == VaultItemKind.login) return specific;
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

  Future<void> _openAddFieldTypeSheet() async {
    final l10n = context.l10n;
    // Only for preset labelVi/labelEn, whose pick is stored as data.
    final isVi = l10n.localeName == 'vi';
    // Never offer a field that is already on screen (promoted, extra,
    // or a revealed picker-only schema field) — no duplicate rows.
    final existingLabels = _extraFields
        .map((e) => e.labelCtrl.text.trim().toLowerCase())
        .toSet();
    final presets = _presetsForKind().where((preset) {
      if (preset.schemaKey == '__country__') return !_showCountry;
      if (preset.schemaKey != null) {
        return !_shownPickerKeys.contains(preset.schemaKey);
      }
      return !existingLabels.contains(preset.labelVi.toLowerCase()) &&
          !existingLabels.contains(preset.labelEn.toLowerCase());
    }).toList();
    final picked = await showItemGlassSheet<_FieldPreset>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHeader(
            ctx,
            l10n.itemChooseFieldType,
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
      if (picked.schemaKey == '__country__') {
        _showCountry = true;
      } else if (picked.schemaKey != null) {
        _shownPickerKeys.add(picked.schemaKey!);
      } else {
        _extraFields.add(
          _ExtraFieldEntry(
            id: 'extra_${_extraCounter++}',
            label: isVi ? picked.labelVi : picked.labelEn,
            value: '',
            isSecret: picked.isSecret,
          ),
        );
      }
    });
  }

  Future<void> _openBarcodeFormatPicker() async {
    final l10n = context.l10n;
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
            l10n.itemBarcodeFormat,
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
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final folders = ref.watch(vaultStateProvider.select((s) => s.folders));
    final activeFolderName = _folderId != null
        ? folders.where((f) => f.id == _folderId).firstOrNull?.name
        : null;
    final folderLabel = activeFolderName ?? (l10n.itemUnfiled);
    // Stitch create titles per kind (015/025/028/031/033/065-081).
    final createTitle = switch (_kind) {
      VaultItemKind.login => l10n.itemNewLogin,
      VaultItemKind.paymentCard => l10n.itemNewPaymentCard,
      VaultItemKind.bankAccount => l10n.itemNewAccount,
      VaultItemKind.cryptoWallet => l10n.itemNewCryptoWallet,
      VaultItemKind.membershipCard => l10n.itemNewMembershipCard,
      VaultItemKind.passport => l10n.itemNewPassport,
      VaultItemKind.idCard => l10n.itemNewIdCard,
      VaultItemKind.driverLicense => l10n.itemNewDriverLicense,
      VaultItemKind.medicalRecord => l10n.itemNewMedicalRecord,
      VaultItemKind.secureNote => l10n.itemNewSecureNote,
      VaultItemKind.identity => l10n.itemNewIdentity,
      VaultItemKind.softwareLicense => l10n.itemNewSoftwareLicense,
      VaultItemKind.sshKey => l10n.itemNewSshKey,
      VaultItemKind.apiCredential => l10n.itemNewApiCredential,
      VaultItemKind.server => l10n.itemNewServer,
      VaultItemKind.wifi => l10n.itemNewWifiNetwork,
    };

    return PopScope(
      canPop: _allowPop || !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestClose();
      },
      child: Scaffold(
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
                        onTap: _requestClose,
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Expanded(
                        // Same title size/layout as other screens
                        // (headlineMedium, never scaled down by the
                        // star + Save buttons beside it). A long
                        // create title truncates with an ellipsis
                        // instead of shrinking the whole title.
                        child: Text(
                          widget.itemId == null
                              ? createTitle
                              : (l10n.itemEditing),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.headlineMedium?.copyWith(
                            color: ov.onSurface,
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
                      if (widget.itemId != null) ...[
                        const SizedBox(width: OvSpacing.gutterSm),
                        Tooltip(
                          message: l10n.itemMoveToTrash,
                          child: Semantics(
                            button: true,
                            label: l10n.itemMoveToTrash,
                            child: Material(
                              color: ov.errorContainer.withValues(alpha: 0.75),
                              shape: const CircleBorder(),
                              child: InkWell(
                                onTap: _confirmDeleteItem,
                                customBorder: const CircleBorder(),
                                child: SizedBox(
                                  width: 40,
                                  height: 40,
                                  child: Icon(
                                    Symbols.delete_outline,
                                    size: 18,
                                    color: ov.error,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: OvSpacing.gutterSm),
                      FilledButton(
                        onPressed: _save,
                        style: FilledButton.styleFrom(
                          backgroundColor: ov.primaryContainer,
                          foregroundColor: ov.onPrimary,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.fromLTRB(
                            OvSpacing.gutterLg,
                            OvSpacing.gutterSm,
                            OvSpacing.gutterSm,
                            OvSpacing.gutterSm,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          l10n.vaultSaveItem,
                          style: textTheme.labelLarge?.copyWith(
                            color: ov.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      OvSpacing.pageMargin,
                      0,
                      OvSpacing.pageMargin,
                      OvSpacing.gutterXl +
                          MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    children: [
                      // Stitch identity row for every kind: avatar
                      // initial (kind icon while unnamed) + editable
                      // name + folder chip opening the real-folder picker.
                      _buildIdentityRow(
                        ov,
                        l10n,
                        textTheme,
                        folders,
                        folderLabel,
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
                            ..._buildKindFormRows(ov, l10n, textTheme),
                            for (final entry in _extraFields.where(
                              (e) => !_isPromotedExtra(e),
                            )) ...[
                              _formDivider(ov),
                              _buildExtraFieldRow(entry, ov, l10n),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: OvSpacing.gutterLg),

                      // Stitch add-field: centered text pill below the card.
                      Center(
                        child: InkWell(
                          onTap: () => _openAddFieldTypeSheet(),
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
                                      ? (l10n.itemAddField)
                                      : (l10n.itemAddNewField),
                                  style: textTheme.labelLarge?.copyWith(
                                    color: ov.primary,
                                  ),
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
                                // Auto-grows with content; the page
                                // scrolls so long notes stay reachable.
                                maxLines: null,
                                minLines: 6,
                                keyboardType: TextInputType.multiline,
                                textInputAction: TextInputAction.newline,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: ov.onSurface,
                                ),
                                decoration: _editorHintDecoration(
                                  context,
                                  l10n.itemHintNotes,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Updated date pinned centered near the bottom edge,
                // outside the scroll view; hidden while the keyboard
                // is up so it never crowds the notes field.
                if (_existing?.revisionDate != null &&
                    DateTime.tryParse(_existing!.revisionDate!) != null &&
                    MediaQuery.viewInsetsOf(context).bottom == 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      OvSpacing.pageMargin,
                      OvSpacing.gutterSm,
                      OvSpacing.pageMargin,
                      OvSpacing.gutterMd,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Symbols.history,
                          size: 14,
                          color: ov.onSurfaceVariant,
                        ),
                        const SizedBox(width: OvSpacing.gutterXs),
                        Flexible(
                          child: Text(
                            '${l10n.itemUpdated}: '
                            '${_formatRevisionDate(_existing!.revisionDate!)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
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
    TextTheme textTheme,
  ) {
    // Only for model field-spec labels, until cluster E converts label().
    final rows = <Widget>[];
    if (_kind == VaultItemKind.login) {
      final loginRows = <Widget>[
        _FormInputRow(controller: _usernameCtrl, label: l10n.itemUsername),
        _formDivider(ov),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.gutterLg,
            OvSpacing.gutterSm,
            OvSpacing.gutterSm,
            OvSpacing.gutterSm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel(context, l10n.itemPassword),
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
                      decoration: _editorHintDecoration(
                        context,
                        l10n.itemHintPassword,
                      ),
                    ),
                  ],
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
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.gutterLg,
            OvSpacing.gutterSm,
            OvSpacing.gutterSm,
            OvSpacing.gutterSm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel(context, l10n.itemTotpLabel),
                    const SizedBox(height: OvSpacing.gutterXs),
                    TextField(
                      controller: _totpCtrl,
                      textInputAction: TextInputAction.next,
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 13,
                        color: ov.onSurface,
                      ),
                      decoration: _editorHintDecoration(
                        context,
                        l10n.itemHintTotp,
                      ),
                    ),
                  ],
                ),
              ),
              _editorIconButton(
                icon: Symbols.qr_code_scanner,
                color: ov.primary,
                onTap: () => context.push('/totp/link'),
              ),
            ],
          ),
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _uriCtrl,
          label: l10n.itemWebsite,
          keyboardType: TextInputType.url,
          onChanged: (_) => setState(() {}),
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _appPackageCtrl,
          label: l10n.itemAndroidApp,
          helper: l10n.itemAndroidAppHint,
          keyboardType: TextInputType.visiblePassword,
          monospace: true,
          autocorrect: false,
        ),
      ];
      // Stitch 015: every login field row carries a drag handle and
      // swipe-left red Xóa. Deleting a core field clears its value
      // (row stays editable); deleting a passkey removes it on save.
      rows.addAll([
        _fieldSwipe(
          keyId: 'username',
          label: l10n.itemUsername,
          hasContent: _usernameCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(_usernameCtrl.clear),
          child: loginRows[0],
        ),
        loginRows[1],
        _fieldSwipe(
          keyId: 'password',
          label: l10n.itemPassword,
          hasContent: _passwordCtrl.text.isNotEmpty,
          onDelete: () => setState(_passwordCtrl.clear),
          child: loginRows[2],
        ),
        if (_shownPickerKeys.contains('__totp__')) ...[
          loginRows[3],
          _fieldSwipe(
            keyId: 'totp',
            label: l10n.itemTotpLabel,
            hasContent: _totpCtrl.text.trim().isNotEmpty,
            deletable: true,
            showDeleteIcon: false,
            onDelete: () => setState(() {
              _totpCtrl.clear();
              _shownPickerKeys.remove('__totp__');
            }),
            child: loginRows[4],
          ),
        ],
        for (final pk in _passkeys) ...[
          _formDivider(ov),
          _fieldSwipe(
            keyId: 'passkey-${pk.credentialId}',
            label: 'Passkey',
            hasContent: true,
            deletable: true,
            onDelete: () => setState(() => _passkeys.remove(pk)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.gutterLg,
                OvSpacing.gutterSm,
                OvSpacing.gutterSm,
                OvSpacing.gutterSm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel(context, 'Passkey'),
                        const SizedBox(height: OvSpacing.gutterXs),
                        Text(
                          '${pk.rpId} · ${pk.userName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            color: ov.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Symbols.passkey, size: 16, color: ov.primary),
                ],
              ),
            ),
          ),
        ],
        loginRows[5],
        _fieldSwipe(
          keyId: 'website',
          label: l10n.itemWebsite,
          hasContent: _uriCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(_uriCtrl.clear),
          child: loginRows[6],
        ),
        for (var i = 0; i < _extraUriCtrls.length; i++) ...[
          _formDivider(ov),
          _fieldSwipe(
            keyId: 'website-extra-$i',
            label: l10n.itemWebsite,
            hasContent: _extraUriCtrls[i].text.trim().isNotEmpty,
            deletable: true,
            onDelete: () => setState(() {
              final removed = _extraUriCtrls.removeAt(i);
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => removed.dispose(),
              );
            }),
            child: _FormInputRow(
              controller: _extraUriCtrls[i],
              label: l10n.itemWebsite,
              keyboardType: TextInputType.url,
            ),
          ),
        ],
        if (_shownPickerKeys.contains('__android_app__')) ...[
          loginRows[7],
          _fieldSwipe(
            keyId: 'android-app',
            label: l10n.itemAndroidApp,
            hasContent: _appPackageCtrl.text.trim().isNotEmpty,
            deletable: true,
            onDelete: () => setState(() {
              _appPackageCtrl.clear();
              _shownPickerKeys.remove('__android_app__');
            }),
            child: loginRows[8],
          ),
        ],
      ]);
    } else if (_kind == VaultItemKind.paymentCard) {
      final detected = _detectCardBrand(_cardNumberCtrl.text) ?? _cardBrand;
      rows.addAll([
        _fieldSwipe(
          keyId: 'card-holder',
          label: l10n.itemCardholderName,
          hasContent: _cardHolderCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(_cardHolderCtrl.clear),
          child: _FormInputRow(
            controller: _cardHolderCtrl,
            label: l10n.itemCardholderName,
          ),
        ),
        _formDivider(ov),
        _fieldSwipe(
          keyId: 'card-number',
          label: l10n.itemCardNumber,
          hasContent: _cardNumberCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(_cardNumberCtrl.clear),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.gutterLg,
              OvSpacing.gutterSm,
              OvSpacing.gutterSm,
              OvSpacing.gutterSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel(context, l10n.itemCardNumber),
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
                        decoration: _editorHintDecoration(
                          context,
                          l10n.itemHintCardNumber,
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
        ),
        _formDivider(ov),
        // Stitch expiry split: Tháng | Năm in one row, CVV below.
        _fieldSwipe(
          keyId: 'card-expiry',
          label: l10n.itemExpiryMonthYear,
          hasContent:
              _cardExpMonthCtrl.text.trim().isNotEmpty ||
              _cardExpYearCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(() {
            _cardExpMonthCtrl.clear();
            _cardExpYearCtrl.clear();
          }),
          child: IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _FormInputRow(
                    controller: _cardExpMonthCtrl,
                    label: l10n.itemMonth,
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
                    label: l10n.itemYear,
                    keyboardType: TextInputType.number,
                    monospace: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        _formDivider(ov),
        _fieldSwipe(
          keyId: 'card-cvv',
          label: l10n.itemCardCvv,
          hasContent: _cardCvvCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(_cardCvvCtrl.clear),
          child: _FormInputRow(
            controller: _cardCvvCtrl,
            label: l10n.itemCardCvv,
            keyboardType: TextInputType.number,
            monospace: true,
          ),
        ),
      ]);
    } else if (_kind == VaultItemKind.identity) {
      final dob = _promotedEntry('Ngày sinh', 'Date of Birth');
      final company = _promotedEntry('Công ty · Chức danh', 'Company · Title');
      rows.addAll([
        // Stitch 'Họ và tên' one row; storage stays first/last name.
        _fieldSwipe(
          keyId: 'identity-name',
          label: l10n.itemFullName,
          hasContent:
              _idFirstCtrl.text.trim().isNotEmpty ||
              _idLastCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(() {
            _idFirstCtrl.clear();
            _idLastCtrl.clear();
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.gutterLg,
              OvSpacing.gutterSm,
              OvSpacing.gutterSm,
              OvSpacing.gutterSm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _fieldLabel(context, l10n.itemFullName),
                const SizedBox(height: OvSpacing.gutterXs),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _idLastCtrl,
                          textInputAction: TextInputAction.next,
                          style: textTheme.bodyMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                          decoration: InputDecoration(
                            filled: false,
                            isDense: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            hintText: l10n.itemLastName,
                            hintStyle: textTheme.bodyMedium?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      VerticalDivider(
                        width: OvSpacing.gutterLg,
                        thickness: 1,
                        color: ov.outlineVariant.withValues(alpha: 0.40),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _idFirstCtrl,
                          textInputAction: TextInputAction.next,
                          style: textTheme.bodyMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                          decoration: InputDecoration(
                            filled: false,
                            isDense: true,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            hintText: l10n.itemFirstName,
                            hintStyle: textTheme.bodyMedium?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _formDivider(ov),
        _fieldSwipe(
          keyId: 'identity-email',
          label: l10n.itemPrimaryEmail,
          hasContent: _idEmailCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(_idEmailCtrl.clear),
          child: _FormInputRow(
            controller: _idEmailCtrl,
            label: l10n.itemPrimaryEmail,
            keyboardType: TextInputType.emailAddress,
          ),
        ),
        _formDivider(ov),
        _fieldSwipe(
          keyId: 'identity-phone',
          label: l10n.itemPhone,
          hasContent: _idPhoneCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(_idPhoneCtrl.clear),
          child: _FormInputRow(
            controller: _idPhoneCtrl,
            label: l10n.itemPhone,
            keyboardType: TextInputType.phone,
            monospace: true,
          ),
        ),
        if (dob != null) ...[
          _formDivider(ov),
          _buildExtraFieldRow(dob, ov, l10n, fixedLabel: true),
        ],
        _formDivider(ov),
        _fieldSwipe(
          keyId: 'identity-address',
          label: l10n.itemShippingBillingAddress,
          hasContent: _idAddressCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(_idAddressCtrl.clear),
          child: _FormInputRow(
            controller: _idAddressCtrl,
            label: l10n.itemShippingBillingAddress,
          ),
        ),
        if (company != null) ...[
          _formDivider(ov),
          _buildExtraFieldRow(company, ov, l10n, fixedLabel: true),
        ],
        if (_showCountry) ...[
          _formDivider(ov),
          _fieldSwipe(
            keyId: 'identity-country',
            label: l10n.itemCountry,
            hasContent: _idCountryCtrl.text.trim().isNotEmpty,
            onDelete: () => setState(() {
              _idCountryCtrl.clear();
              _showCountry = false;
            }),
            child: _FormInputRow(
              controller: _idCountryCtrl,
              label: l10n.itemCountry,
            ),
          ),
        ],
      ]);
    }

    if (_kind == VaultItemKind.secureNote) {
      final category = _promotedEntry('Phân loại', 'Category');
      final extraProtection = _promotedEntry('Bảo vệ thêm', 'Extra Protection');
      rows.addAll([
        _fieldSwipe(
          keyId: 'note-content',
          label: l10n.itemEncryptedContent,
          hasContent: _notesCtrl.text.trim().isNotEmpty,
          onDelete: () => setState(_notesCtrl.clear),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.gutterLg,
              OvSpacing.gutterSm,
              OvSpacing.gutterSm,
              OvSpacing.gutterSm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _fieldLabel(context, l10n.itemEncryptedContent),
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
                  maxLines: null,
                  minLines: 8,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  style: _noteMonospace
                      ? OpenVaultTheme.monoStyle(
                          fontSize: 13,
                          color: ov.onSurface,
                        )
                      : textTheme.bodyMedium?.copyWith(color: ov.onSurface),
                  decoration: _editorHintDecoration(
                    context,
                    l10n.itemHintNotes,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (category != null) ...[
          _formDivider(ov),
          _buildExtraFieldRow(category, ov, l10n, fixedLabel: true),
        ],
        if (extraProtection != null) ...[
          _formDivider(ov),
          _buildExtraFieldRow(extraProtection, ov, l10n, fixedLabel: true),
        ],
      ]);
    }

    // Schema fields for all kinds, ordered and labelled as in the
    // Stitch create screens. Picker-only fields (PIN/IBAN/MRZ/…) stay
    // hidden while empty and appear via 'Thêm trường mới'; existing
    // values always render so nothing is silently dropped. Every row
    // carries drag_indicator + swipe-left red Xóa like login: deleting
    // a core field clears its value, deleting a picker-only field also
    // removes its row.
    final order = _stitchFieldOrder(_kind);
    final visibleSpecs =
        _kind.schemaFields
            .where(
              (s) =>
                  s.key != '_ov_card_theme' &&
                  s.key != '_ov_card_brand_color' &&
                  (!_pickerOnlyKeys.contains(s.key) ||
                      _shownPickerKeys.contains(s.key)),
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
        continue; // rendered beside issuer below (Stitch grid-cols-2)
      }
      if (rows.isNotEmpty) rows.add(_formDivider(ov));

      final label = _stitchSpecLabel(spec, context.l10n);
      final Widget row;
      final bool hasContent;
      final VoidCallback clearField;

      if (_kind == VaultItemKind.membershipCard && spec.key == 'issuer') {
        final tierSpec = visibleSpecs.where((e) => e.key == 'tier').firstOrNull;
        hasContent =
            _customCtrls[spec.key]!.text.trim().isNotEmpty ||
            (tierSpec != null &&
                _customCtrls[tierSpec.key]!.text.trim().isNotEmpty);
        final tierKey = tierSpec?.key;
        clearField = () => setState(() {
          _customCtrls[spec.key]!.clear();
          if (tierKey != null) _customCtrls[tierKey]!.clear();
        });
        row = IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: _FormInputRow(
                  controller: _customCtrls[spec.key]!,
                  label: label,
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
                    label: _stitchSpecLabel(tierSpec, context.l10n),
                  ),
                ),
              ],
            ],
          ),
        );
      } else if (_kind == VaultItemKind.membershipCard &&
          spec.key == 'barcode_format') {
        final current = (_customCtrls[spec.key]?.text ?? '').isEmpty
            ? 'Code 128'
            : _customCtrls[spec.key]!.text;
        hasContent = _customCtrls[spec.key]!.text.trim().isNotEmpty;
        clearField = () => setState(_customCtrls[spec.key]!.clear);
        row = InkWell(
          onTap: () => _openBarcodeFormatPicker(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.gutterLg,
              OvSpacing.gutterSm,
              OvSpacing.gutterSm,
              OvSpacing.gutterSm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _fieldLabel(context, label),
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
        );
      } else if (spec.isBoolean) {
        hasContent = _boolFields[spec.key] ?? false;
        clearField = () => setState(() {
          _boolFields[spec.key] = false;
          _shownPickerKeys.remove(spec.key);
        });
        row = _switchRow(
          context,
          label: label,
          value: _boolFields[spec.key] ?? false,
          onChanged: (v) => setState(() => _boolFields[spec.key] = v),
        );
      } else {
        final ctrl = _customCtrls[spec.key]!;
        final isMultiline =
            spec.key == 'seed_phrase' ||
            spec.key == 'public_key' ||
            spec.key == 'private_key' ||
            spec.key == 'mrz';
        final isSecret = spec.isSecret;
        final revealed = _revealedKeys.contains(spec.key);
        final isSeed = spec.key == 'seed_phrase';
        hasContent = ctrl.text.trim().isNotEmpty;
        clearField = () => setState(() {
          ctrl.clear();
          _shownPickerKeys.remove(spec.key);
        });
        row = Padding(
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.gutterLg,
            OvSpacing.gutterSm,
            OvSpacing.gutterSm,
            OvSpacing.gutterSm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel(context, '$label${spec.required ? ' *' : ''}'),
                    const SizedBox(height: OvSpacing.gutterXs),
                    TextField(
                      controller: ctrl,
                      obscureText: isSecret && !revealed,
                      // Obscured fields must stay single-line; revealed
                      // multiline secrets expand to 3 lines.
                      maxLines: isMultiline && (!isSecret || revealed) ? 3 : 1,
                      textInputAction: isMultiline
                          ? TextInputAction.newline
                          : TextInputAction.next,
                      style: spec.monospace || isMultiline
                          ? OpenVaultTheme.monoStyle(
                              fontSize: 13,
                              color: ov.onSurface,
                            )
                          : textTheme.bodyMedium?.copyWith(color: ov.onSurface),
                      decoration: _editorHintDecoration(
                        context,
                        isSecret ? l10n.itemHintSecret : l10n.itemHintValue,
                      ),
                    ),
                  ],
                ),
              ),
              // Stitch bank row carries a photo_camera affordance
              // opening the avatar/logo picker sheet.
              if (_kind == VaultItemKind.bankAccount && spec.key == 'bank_name')
                InkWell(
                  onTap: () => _openAvatarSheet(),
                  customBorder: const CircleBorder(),
                  child: Padding(
                    padding: const EdgeInsets.all(OvSpacing.gutterXs),
                    child: Icon(
                      Symbols.photo_camera,
                      size: 16,
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ),
              if (isSeed)
                InkWell(
                  onTap: () => _toggleReveal(spec.key),
                  borderRadius: BorderRadius.circular(OvRadius.full),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterSm,
                      vertical: OvSpacing.gutterXs,
                    ),
                    child: Text(
                      revealed ? (l10n.itemHide) : (l10n.itemShow),
                      style: textTheme.labelLarge?.copyWith(color: ov.primary),
                    ),
                  ),
                )
              else if (isSecret)
                _editorIconButton(
                  icon: revealed ? Symbols.visibility_off : Symbols.visibility,
                  color: ov.onSurfaceVariant,
                  onTap: () => _toggleReveal(spec.key),
                ),
            ],
          ),
        );
      }

      rows.add(
        _fieldSwipe(
          keyId: 'schema-${spec.key}',
          label: label,
          hasContent: hasContent,
          deletable: !spec.required,
          onDelete: clearField,
          child: row,
        ),
      );
    }
    return rows;
  }

  /// Stitch create-screen field order per kind (025/028/031/033/065-081).
  List<String> _stitchFieldOrder(VaultItemKind kind) => switch (kind) {
    VaultItemKind.paymentCard => const ['_ov_pin'],
    VaultItemKind.bankAccount => const [
      'bank_name',
      'account_holder',
      'account_number',
      'branch',
      'routing_or_swift',
      'pin',
      'iban',
    ],
    VaultItemKind.cryptoWallet => const [
      'network',
      'token_standard',
      'wallet_address',
      'seed_phrase',
      'private_key',
      'passphrase',
    ],
    VaultItemKind.membershipCard => const [
      'issuer',
      'tier',
      'member_id',
      'holder_name',
      'expiry_date',
      'barcode_format',
      'barcode_value',
    ],
    VaultItemKind.passport => const [
      'passport_number',
      'nationality',
      'full_name',
      'date_of_birth',
      'gender',
      'place_of_birth',
      'issue_date',
      'expiry_date',
      'issuing_authority',
      'mrz',
    ],
    VaultItemKind.idCard => const [
      'id_number',
      'card_type',
      'full_name',
      'date_of_birth',
      'gender',
      'place_of_origin',
      'address',
      'issue_date',
      'expiry_date',
      'issuing_authority',
    ],
    VaultItemKind.driverLicense => const [
      'license_number',
      'license_class',
      'full_name',
      'date_of_birth',
      'nationality',
      'address',
      'issue_date',
      'expiry_date',
      'issuing_authority',
    ],
    VaultItemKind.medicalRecord => const [
      'blood_type',
      'height_weight',
      'insurance_number',
      'allergies',
      'medications',
      'emergency_contact',
      'physician_name',
    ],
    VaultItemKind.softwareLicense => const [
      'license_key',
      'version',
      'publisher',
      'registered_email',
      'purchase_date',
      'renewal_date',
    ],
    VaultItemKind.sshKey => const [
      'key_type',
      'comment',
      'fingerprint',
      'public_key',
      'private_key',
      'passphrase',
    ],
    VaultItemKind.apiCredential => const [
      'provider',
      'environment',
      'api_key',
      'api_secret',
      'base_url',
      'scopes',
      'expiry_date',
    ],
    VaultItemKind.server => const [
      'hostname',
      'port',
      'username',
      'password',
      'os',
      'region',
      'ssh_key_ref',
    ],
    VaultItemKind.wifi => const [
      'ssid',
      'security_type',
      'password',
      'router_ip',
      'frequency_band',
      'router_admin_password',
      'hidden_ssid',
    ],
    _ => const [],
  };

  /// Stitch VN/EN label for a schema field; falls back to the model label.
  String _stitchSpecLabel(VaultFieldSpec spec, AppLocalizations l10n) {
    final isVi = l10n.localeName == 'vi';
    final vi = switch ((_kind, spec.key)) {
      (VaultItemKind.bankAccount, 'bank_name') => 'Ngân hàng',
      (VaultItemKind.bankAccount, 'account_holder') => 'Chủ tài khoản',
      (VaultItemKind.bankAccount, 'account_number') => 'Số tài khoản',
      (VaultItemKind.bankAccount, 'branch') => 'Chi nhánh',
      (VaultItemKind.bankAccount, 'routing_or_swift') => 'Mã SWIFT',
      (VaultItemKind.bankAccount, 'pin') => 'Mã PIN giao dịch',
      (VaultItemKind.bankAccount, 'iban') => 'Số IBAN',
      (VaultItemKind.cryptoWallet, 'network') => 'Mạng lưới',
      (VaultItemKind.cryptoWallet, 'token_standard') => 'Chuẩn token',
      (VaultItemKind.cryptoWallet, 'wallet_address') => 'Địa chỉ ví',
      (VaultItemKind.cryptoWallet, 'seed_phrase') => 'Cụm từ khôi phục (12 từ)',
      (VaultItemKind.cryptoWallet, 'private_key') => 'Private Key',
      (VaultItemKind.membershipCard, 'issuer') => 'Đơn vị phát hành',
      (VaultItemKind.membershipCard, 'tier') => 'Hạng thẻ',
      (VaultItemKind.membershipCard, 'member_id') => 'Mã hội viên',
      (VaultItemKind.membershipCard, 'holder_name') => 'Họ tên trên thẻ',
      (VaultItemKind.membershipCard, 'expiry_date') => 'Hết hạn',
      (VaultItemKind.membershipCard, 'barcode_format') => 'Định dạng mã',
      (VaultItemKind.passport, 'passport_number') => 'Số hộ chiếu',
      (VaultItemKind.passport, 'nationality') => 'Quốc gia cấp',
      (VaultItemKind.passport, 'full_name') => 'Họ và tên',
      (VaultItemKind.passport, 'date_of_birth') => 'Ngày sinh',
      (VaultItemKind.passport, 'gender') => 'Giới tính',
      (VaultItemKind.passport, 'place_of_birth') => 'Nơi sinh',
      (VaultItemKind.passport, 'issue_date') => 'Ngày cấp',
      (VaultItemKind.passport, 'expiry_date') => 'Ngày hết hạn',
      (VaultItemKind.passport, 'issuing_authority') => 'Cơ quan cấp',
      (VaultItemKind.idCard, 'id_number') => 'Số CCCD/ID',
      (VaultItemKind.idCard, 'card_type') => 'Loại thẻ',
      (VaultItemKind.idCard, 'full_name') => 'Họ và tên',
      (VaultItemKind.idCard, 'date_of_birth') => 'Ngày sinh',
      (VaultItemKind.idCard, 'gender') => 'Giới tính',
      (VaultItemKind.idCard, 'place_of_origin') => 'Quê quán',
      (VaultItemKind.idCard, 'address') => 'Nơi thường trú',
      (VaultItemKind.idCard, 'issue_date') => 'Ngày cấp',
      (VaultItemKind.idCard, 'expiry_date') => 'Có giá trị đến',
      (VaultItemKind.driverLicense, 'license_number') => 'Số GPLX',
      (VaultItemKind.driverLicense, 'license_class') => 'Hạng bằng',
      (VaultItemKind.driverLicense, 'full_name') => 'Họ và tên',
      (VaultItemKind.driverLicense, 'date_of_birth') => 'Ngày sinh',
      (VaultItemKind.driverLicense, 'nationality') => 'Quốc tịch',
      (VaultItemKind.driverLicense, 'address') => 'Nơi cư trú',
      (VaultItemKind.driverLicense, 'issue_date') => 'Ngày cấp',
      (VaultItemKind.driverLicense, 'expiry_date') => 'Có giá trị đến',
      (VaultItemKind.driverLicense, 'issuing_authority') => 'Nơi cấp',
      (VaultItemKind.medicalRecord, 'blood_type') => 'Nhóm máu',
      (VaultItemKind.medicalRecord, 'height_weight') => 'Chiều cao · Cân nặng',
      (VaultItemKind.medicalRecord, 'insurance_number') => 'Số thẻ BHYT',
      (VaultItemKind.medicalRecord, 'allergies') => 'Dị ứng',
      (VaultItemKind.medicalRecord, 'medications') => 'Thuốc đang dùng',
      (VaultItemKind.medicalRecord, 'emergency_contact') => 'Liên hệ khẩn cấp',
      (VaultItemKind.medicalRecord, 'physician_name') => 'Bác sĩ/Cơ sở khám',
      (VaultItemKind.softwareLicense, 'license_key') => 'Mã bản quyền',
      (VaultItemKind.softwareLicense, 'version') => 'Phiên bản',
      (VaultItemKind.softwareLicense, 'publisher') => 'Nhà phát hành',
      (VaultItemKind.softwareLicense, 'registered_email') => 'Email đăng ký',
      (VaultItemKind.softwareLicense, 'purchase_date') => 'Ngày mua',
      (VaultItemKind.softwareLicense, 'renewal_date') => 'Hết hạn gia hạn',
      (VaultItemKind.sshKey, 'key_type') => 'Thuật toán',
      (VaultItemKind.sshKey, 'comment') => 'Nhãn (Comment)',
      (VaultItemKind.sshKey, 'fingerprint') => 'Fingerprint SHA256',
      (VaultItemKind.sshKey, 'public_key') => 'Public Key',
      (VaultItemKind.sshKey, 'private_key') => 'Private Key',
      (VaultItemKind.sshKey, 'passphrase') => 'Passphrase',
      (VaultItemKind.apiCredential, 'provider') => 'Nhà cung cấp',
      (VaultItemKind.apiCredential, 'environment') => 'Môi trường',
      (VaultItemKind.apiCredential, 'api_key') => 'Publishable Key/Client ID',
      (VaultItemKind.apiCredential, 'api_secret') => 'Secret Key/Token',
      (VaultItemKind.apiCredential, 'base_url') => 'Endpoint URL',
      (VaultItemKind.apiCredential, 'scopes') => 'Phạm vi quyền (Scopes)',
      (VaultItemKind.server, 'hostname') => 'Địa chỉ IP/Host',
      (VaultItemKind.server, 'port') => 'Cổng',
      (VaultItemKind.server, 'username') => 'Tên đăng nhập',
      (VaultItemKind.server, 'password') => 'Mật khẩu/Root Pass',
      (VaultItemKind.server, 'os') => 'Hệ điều hành',
      (VaultItemKind.server, 'region') => 'Khu vực',
      (VaultItemKind.wifi, 'ssid') => 'Tên mạng (SSID)',
      (VaultItemKind.wifi, 'security_type') => 'Chuẩn bảo mật',
      (VaultItemKind.wifi, 'password') => 'Mật khẩu Wi-Fi',
      (VaultItemKind.wifi, 'router_ip') => 'IP Router',
      (VaultItemKind.wifi, 'frequency_band') => 'Băng tần',
      (VaultItemKind.wifi, 'router_admin_password') => 'Mật khẩu Admin Router',
      _ => null,
    };
    if (isVi && vi != null) return vi;
    return spec.labelL10n(l10n);
  }

  Future<void> _openAvatarSheet() {
    return showItemAvatarSheet(
      context: context,
      kind: _kind,
      initial: _avatar,
      onChanged: (next) {
        if (mounted) setState(() => _avatar = next);
      },
    );
  }

  /// Stitch identity row (all kinds): avatar initial, editable name,
  /// folder chip (folder icon + expand) opening the real-folder
  /// picker. Login rendering is unchanged from the 015 redesign.
  Widget _buildIdentityRow(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
    List<VaultFolder> folders,
    String folderLabel,
  ) {
    final name = _nameCtrl.text.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: OvSpacing.gutterLg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          InkWell(
            onTap: () => _openAvatarSheet(),
            customBorder: const CircleBorder(),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Same avatar as list/detail: custom image/icon first,
                // then website favicon, letter only as true fallback.
                ClipOval(
                  child: BrandAvatar(
                    title: name,
                    customIconBase64: _avatar.encode(),
                    domain:
                        Uri.tryParse(
                          _uriCtrl.text.trim().contains('://')
                              ? _uriCtrl.text.trim()
                              : 'https://${_uriCtrl.text.trim()}',
                        )?.host ??
                        _existing?.primaryDomain,
                    fallbackIcon: _kind.icon,
                    size: 56,
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLowest,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Symbols.photo_camera,
                      size: 12,
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _nameCtrl,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                  style: textTheme.titleMedium?.copyWith(color: ov.onSurface),
                  decoration: InputDecoration(
                    filled: false,
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: '${l10n.itemHintTitle} *',
                    hintStyle: textTheme.titleMedium?.copyWith(
                      color: ov.onSurfaceVariant.withValues(alpha: 0.55),
                    ),
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterXs),
                InkWell(
                  onTap: () => _openFolderPicker(folders),
                  borderRadius: BorderRadius.circular(OvRadius.full),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterSm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _folderId == null
                              ? Symbols.folder_off
                              : Symbols.folder,
                          size: 14,
                          color: _folderId == null
                              ? ov.onSurfaceVariant
                              : ov.primary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            folderLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: ov.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Symbols.expand_more,
                          size: 14,
                          color: ov.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldSwipe({
    required String keyId,
    required String label,
    required bool hasContent,
    required VoidCallback onDelete,
    required Widget child,
    bool deletable = false,
    bool showDeleteIcon = true,
  }) {
    final ov = context.ov;
    return _SwipeRevealDelete(
      key: ValueKey('field-swipe-$keyId'),
      onDelete: () => _confirmClearField(label, hasContent, onDelete),
      child: Row(
        children: [
          Expanded(child: child),
          if (deletable && showDeleteIcon)
            _editorIconButton(
              icon: Symbols.delete_outline,
              color: ov.error,
              tooltip: context.l10n.itemDelete,
              onTap: () => _confirmClearField(label, hasContent, onDelete),
            ),
          // Drag handle in the same 32dp column as every other
          // row's trailing icons, 8dp from the card edge.
          Padding(
            padding: const EdgeInsets.only(right: OvSpacing.gutterSm),
            child: SizedBox(
              width: 32,
              child: Icon(
                Symbols.drag_indicator,
                size: 16,
                color: ov.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmClearField(
    String label,
    bool hasContent,
    VoidCallback onDelete,
  ) async {
    if (hasContent) {
      final l10n = context.l10n;
      final confirmed = await ovShowDialog<bool>(
        context: context,
        builder: (ctx) => OvPopupDialog(
          icon: Symbols.delete_outline,
          tone: OvPopupTone.destructive,
          title: l10n.itemDeleteFieldTitle,
          message: l10n.itemDeleteFieldBody(label),
          actions: [
            OvPopupAction.secondary(
              label: l10n.vaultCancel,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            OvPopupAction.destructive(
              label: l10n.itemDelete,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    onDelete();
  }

  /// Stitch 015 recovery codes: numbered 01.. grid, real count,
  /// 'Dán mã' paste button. Stored codes only — no sample codes.
  Widget _buildRecoveryGrid(
    _ExtraFieldEntry entry,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final codes = entry.valueCtrl.text
        .split(RegExp(r'[\n,;]+'))
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    final cells = codes.isEmpty ? const [''] : codes;
    void updateCell(int index, String value) {
      final next = [...cells];
      next[index] = value.trim();
      entry.valueCtrl.text = next.where((c) => c.isNotEmpty).join('\n');
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.gutterLg,
        OvSpacing.gutterSm,
        OvSpacing.gutterSm,
        OvSpacing.gutterSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.labelCtrl.text.trim().isEmpty
                          ? (l10n.itemRecoveryCodes)
                          : entry.labelCtrl.text.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                    Text(
                      codes.isEmpty
                          ? (l10n.itemNoCodesYet)
                          : (l10n.itemRecoveryCodesActive(
                              codes.length,
                              codes.length,
                            )),
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () async {
                  final data = await Clipboard.getData('text/plain');
                  final text = data?.text?.trim() ?? '';
                  if (text.isNotEmpty) {
                    setState(() => entry.valueCtrl.text = text);
                  }
                },
                borderRadius: BorderRadius.circular(OvRadius.full),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterMd,
                    vertical: OvSpacing.gutterXs,
                  ),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Symbols.content_paste, size: 14, color: ov.primary),
                      const SizedBox(width: OvSpacing.gutterXs),
                      Text(
                        l10n.itemPasteCodes,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _editorIconButton(
                icon: Symbols.delete_outline,
                color: ov.error,
                tooltip: l10n.itemDelete,
                onTap: () => _confirmDeleteExtraField(entry),
              ),
              SizedBox(
                width: 32,
                child: Icon(
                  Symbols.drag_indicator,
                  size: 16,
                  color: ov.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          for (int r = 0; r < cells.length; r += 2)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int c = r; c < r + 2; c++)
                  Expanded(
                    child: c < cells.length
                        ? Padding(
                            padding: EdgeInsets.only(
                              right: c == r ? OvSpacing.gutterMd : 0,
                              bottom: OvSpacing.gutterSm,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (c + 1).toString().padLeft(2, '0'),
                                  style: OpenVaultTheme.monoStyle(
                                    fontSize: 11,
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                                TextFormField(
                                  key: ValueKey(
                                    '${entry.id}-code-$c-${cells[c]}',
                                  ),
                                  initialValue: cells[c],
                                  onChanged: (v) => updateCell(c, v),
                                  style: OpenVaultTheme.monoStyle(
                                    fontSize: 13,
                                    color: ov.onSurface,
                                  ),
                                  decoration: _editorHintDecoration(
                                    context,
                                    l10n.itemHintValue,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox(),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildExtraFieldRow(
    _ExtraFieldEntry entry,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n, {
    bool fixedLabel = false,
  }) {
    final labelLower = entry.labelCtrl.text.toLowerCase();
    final isMultiline =
        labelLower.contains('khôi phục') ||
        labelLower.contains('recovery') ||
        entry.valueCtrl.text.contains('\n');
    // Stitch 015: swipe left reveals an 88px red delete action; there is
    // no always-visible trash icon on custom-field rows.
    if (_kind == VaultItemKind.login &&
        (labelLower.contains('khôi phục') || labelLower.contains('recovery'))) {
      return _SwipeRevealDelete(
        key: ValueKey('extra-swipe-${entry.id}'),
        onDelete: () => _confirmDeleteExtraField(entry),
        child: _buildRecoveryGrid(entry, ov, l10n),
      );
    }
    return _SwipeRevealDelete(
      key: ValueKey('extra-swipe-${entry.id}'),
      onDelete: () => _confirmDeleteExtraField(entry),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          OvSpacing.gutterLg,
          OvSpacing.gutterSm,
          OvSpacing.gutterSm,
          OvSpacing.gutterSm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (fixedLabel)
                    _fieldLabel(context, entry.labelCtrl.text.trim())
                  else
                    TextField(
                      controller: entry.labelCtrl,
                      textInputAction: TextInputAction.next,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                      decoration: InputDecoration(
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        isDense: true,
                        hintText: l10n.itemFieldLabelHint,
                        hintStyle: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(
                              color: ov.onSurfaceVariant.withValues(
                                alpha: 0.55,
                              ),
                            ),
                      ),
                    ),
                  const SizedBox(height: OvSpacing.gutterXs),
                  TextField(
                    controller: entry.valueCtrl,
                    obscureText:
                        !isMultiline && entry.isSecret && !entry.revealed,
                    maxLines: isMultiline ? 3 : 1,
                    textInputAction: isMultiline
                        ? TextInputAction.newline
                        : TextInputAction.next,
                    style: (entry.isSecret || isMultiline)
                        ? OpenVaultTheme.monoStyle(
                            fontSize: 13,
                            color: ov.onSurface,
                          )
                        : Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: ov.onSurface),
                    decoration: InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      isDense: true,
                      hintText: entry.isSecret
                          ? l10n.itemHintSecret
                          : l10n.itemHintValue,
                      hintStyle: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(
                            color: ov.onSurfaceVariant.withValues(alpha: 0.55),
                          ),
                    ),
                  ),
                ],
              ),
            ),
            if (isMultiline)
              _editorIconButton(
                icon: Symbols.content_paste,
                color: ov.primary,
                tooltip: l10n.itemPasteCodes,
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
            _editorIconButton(
              icon: Symbols.delete_outline,
              color: ov.error,
              tooltip: l10n.itemDelete,
              onTap: () => _confirmDeleteExtraField(entry),
            ),
            SizedBox(
              width: 32,
              child: Icon(
                Symbols.drag_indicator,
                size: 16,
                color: ov.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteExtraField(_ExtraFieldEntry entry) async {
    final l10n = context.l10n;
    final hasContent =
        entry.labelCtrl.text.trim().isNotEmpty ||
        entry.valueCtrl.text.trim().isNotEmpty;
    if (hasContent) {
      final confirmed = await ovShowDialog<bool>(
        context: context,
        builder: (ctx) => OvPopupDialog(
          icon: Symbols.delete_outline,
          tone: OvPopupTone.destructive,
          title: l10n.itemDeleteFieldTitle,
          message: l10n.itemDeleteFieldBody(entry.labelCtrl.text.trim()),
          actions: [
            OvPopupAction.secondary(
              label: l10n.vaultCancel,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            OvPopupAction.destructive(
              label: l10n.itemDelete,
              onPressed: () => Navigator.of(ctx).pop(true),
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
  });

  final Widget child;
  final VoidCallback onDelete;

  @override
  State<_SwipeRevealDelete> createState() => _SwipeRevealDeleteState();
}

class _SwipeRevealDeleteState extends State<_SwipeRevealDelete> {
  static const double _actionWidth = 88;
  double _offset = 0;
  bool _dragging = false;
  bool _thresholdBuzzed = false;

  void _snap() {
    final open = _offset < -_actionWidth / 2;
    if (open) ovHapticSelection();
    setState(() {
      _offset = open ? -_actionWidth : 0;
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
                // Full row height: only the icon/label column was
                // tappable before, the rest of the red strip was dead.
                height: double.infinity,
                child: Material(
                  color: ov.error,
                  child: InkWell(
                    onTap: () {
                      setState(() => _offset = 0);
                      widget.onDelete();
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Symbols.delete, size: 20, color: ov.onError),
                        const SizedBox(height: 2),
                        Text(
                          context.l10n.itemDelete,
                          style: Theme.of(context).textTheme.labelSmall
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
            // deferToChild, never opaque: the detector spans the
            // full row width, so opaque claimed every hit across
            // the row and the red delete action underneath never
            // received its tap (swipe revealed Xóa, tapping it did
            // nothing). The transformed foreground still claims
            // hits where it actually covers the row.
            behavior: HitTestBehavior.deferToChild,
            onHorizontalDragStart: (_) {
              _dragging = true;
              _thresholdBuzzed = false;
            },
            onHorizontalDragUpdate: (details) {
              setState(() {
                _offset = (_offset + details.delta.dx).clamp(
                  -_actionWidth,
                  0.0,
                );
              });
              if (!_thresholdBuzzed && _offset < -_actionWidth / 2) {
                _thresholdBuzzed = true;
                ovHapticSelection();
              }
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
Widget _sheetHeader(BuildContext context, String title, VoidCallback onClose) {
  final ov = context.ov;
  return Row(
    children: [
      Expanded(
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall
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
              style: Theme.of(context).textTheme.labelLarge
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

/// Trailing field action: plain 16px icon in a consistent 32dp
/// slot so eye/generate/QR/trash/drag form one straight column
/// with even spacing and no circular background.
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
    padding: const EdgeInsets.all(8),
    constraints: BoxConstraints.tightFor(width: size, height: size),
    style: IconButton.styleFrom(
      backgroundColor: background,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: Size(size, size),
      fixedSize: Size(size, size),
      visualDensity: VisualDensity.compact,
    ),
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
    padding: const EdgeInsets.fromLTRB(
      OvSpacing.gutterLg,
      OvSpacing.gutterSm,
      OvSpacing.gutterSm,
      OvSpacing.gutterSm,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: ov.onSurface),
          ),
        ),
        const SizedBox(width: OvSpacing.gutterMd),
        Switch(value: value, onChanged: onChanged),
      ],
    ),
  );
}

InputDecoration _editorHintDecoration(BuildContext context, String hint) {
  final ov = context.ov;
  return InputDecoration(
    filled: false,
    isDense: true,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    contentPadding: EdgeInsets.zero,
    hintText: hint,
    hintMaxLines: 1,
    hintStyle: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: ov.onSurfaceVariant.withValues(alpha: 0.55)),
  );
}

Widget _fieldLabel(BuildContext context, String label) {
  final ov = context.ov;
  return Text(
    label,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.labelSmall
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
    this.helper,
    this.autocorrect = true,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;
  final bool monospace;
  final String? helper;
  final bool autocorrect;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    final hint = label == l10n.itemUsername
        ? l10n.itemHintUsername
        : label == l10n.itemWebsite
        ? l10n.itemHintWebsite
        : label == l10n.itemAndroidApp
        ? l10n.itemHintAndroidApp
        : monospace
        ? l10n.itemHintSecret
        : l10n.itemHintValue;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.gutterLg,
        OvSpacing.gutterSm,
        OvSpacing.gutterSm,
        OvSpacing.gutterSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(context, label),
          const SizedBox(height: OvSpacing.gutterXs),
          TextField(
            controller: controller,
            onChanged: onChanged,
            keyboardType: keyboardType,
            autocorrect: autocorrect,
            enableSuggestions: autocorrect,
            textInputAction: TextInputAction.next,
            style: monospace
                ? OpenVaultTheme.monoStyle(fontSize: 13, color: ov.onSurface)
                : Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: ov.onSurface),
            decoration: _editorHintDecoration(context, hint),
          ),
          if (helper != null) ...[
            const SizedBox(height: OvSpacing.gutterXs),
            Text(
              helper!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: ov.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}
