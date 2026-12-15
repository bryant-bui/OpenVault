import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../l10n/app_localizations.dart';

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
      for (final cf in existing.customFields) {
        if (!schemaKeys.contains(cf.name) && !cf.name.startsWith('_ov_')) {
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

  ({IconData icon, Color color}) _passwordStrengthMeta(
    String password,
    OpenVaultThemeTokens ov,
  ) {
    if (password.length >= 12 &&
        RegExp(r'\d').hasMatch(password) &&
        RegExp(r'[^A-Za-z0-9]').hasMatch(password)) {
      return (icon: Symbols.verified_user, color: ov.success);
    }
    if (password.length >= 8) {
      return (icon: Symbols.shield, color: ov.warning);
    }
    return (icon: Symbols.warning, color: ov.error);
  }

  void _save() {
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

    final saved = ref.read(vaultStateProvider.notifier).upsertItem(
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
            deletedDate: _existing?.deletedDate,
            rawEncryptedJson: _existing?.rawEncryptedJson,
          ),
        );
    context.go('/items/detail/${saved.id}');
  }

  Future<void> _openFolderPicker(
    List<VaultFolder> folders,
    bool isVi,
  ) async {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final picked = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: Container(
            margin: const EdgeInsets.all(OvSpacing.gutterMd),
            child: OvLiquidGlassSurface(
              style: OvGlassStyle.sheet,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.96),
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isVi ? 'Chọn thư mục' : 'Select Folder',
                      style: textTheme.titleLarge,
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    ListTile(
                      leading: Icon(Symbols.folder_off, color: ov.onSurfaceVariant),
                      title: Text(isVi ? 'Chưa phân loại' : 'Unfiled'),
                      trailing: _folderId == null
                          ? Icon(Symbols.check, color: ov.primary)
                          : null,
                      onTap: () => Navigator.of(ctx).pop('__unfiled__'),
                    ),
                    for (final f in folders)
                      ListTile(
                        leading: Icon(Symbols.folder, color: ov.primary),
                        title: Text(f.name),
                        trailing: _folderId == f.id
                            ? Icon(Symbols.check, color: ov.primary)
                            : null,
                        onTap: () => Navigator.of(ctx).pop(f.id),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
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
            icon: Symbols.call,
            labelVi: 'Hotline ngân hàng',
            labelEn: 'Bank Hotline',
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
        ],
      VaultItemKind.passport ||
      VaultItemKind.idCard ||
      VaultItemKind.driverLicense =>
        const [
          _FieldPreset(
            icon: Symbols.flight_takeoff,
            labelVi: 'Thị thực (Visa) đính kèm',
            labelEn: 'Attached Visa',
          ),
          _FieldPreset(
            icon: Symbols.badge,
            labelVi: 'Số định danh cá nhân',
            labelEn: 'Personal ID Number',
            isSecret: true,
          ),
        ],
      VaultItemKind.sshKey ||
      VaultItemKind.server ||
      VaultItemKind.apiCredential =>
        const [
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
      _ => const <_FieldPreset>[],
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
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final presets = _presetsForKind();
    final picked = await showModalBottomSheet<_FieldPreset>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: Container(
            margin: const EdgeInsets.all(OvSpacing.gutterMd),
            child: OvLiquidGlassSurface(
              style: OvGlassStyle.sheet,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.96),
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            isVi ? 'Chọn loại thông tin' : 'Choose field type',
                            style: textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Symbols.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterXs),
                    for (final preset in presets)
                      ListTile(
                        leading: Icon(preset.icon, color: ov.primary),
                        title: Text(isVi ? preset.labelVi : preset.labelEn),
                        trailing: preset.isSecret
                            ? Icon(
                                Symbols.lock,
                                size: 16,
                                color: ov.onSurfaceVariant,
                              )
                            : null,
                        onTap: () => Navigator.of(ctx).pop(preset),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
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
    final ov = context.ov;
    final formats = const [
      'Code 128',
      'QR Code',
      'Code 39',
      'EAN-13',
      'UPC-A',
      'PDF417',
      'Aztec',
    ];
    final ctrl = _customCtrls['barcode_format'];
    if (ctrl == null) return;
    final current = ctrl.text.isEmpty ? 'Code 128' : ctrl.text;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: Container(
            margin: const EdgeInsets.all(OvSpacing.gutterMd),
            child: OvLiquidGlassSurface(
              style: OvGlassStyle.sheet,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.96),
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isVi ? 'Định dạng mã' : 'Barcode Format',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    for (final fmt in formats)
                      ListTile(
                        leading: Icon(
                          fmt == 'QR Code' || fmt == 'Aztec'
                              ? Symbols.qr_code_2
                              : Symbols.barcode,
                          color: ov.primary,
                        ),
                        title: Text(fmt),
                        trailing: current == fmt
                            ? Icon(Symbols.check, color: ov.primary)
                            : null,
                        onTap: () => Navigator.of(ctx).pop(fmt),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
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
    final accountEmail =
        auth.email.trim().isNotEmpty ? auth.email.trim() : 'alex@openvault.dev';
    final accountInitial = accountEmail[0].toUpperCase();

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
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: OvLiquidGlassSurface(
                        style: OvGlassStyle.pill,
                        isCircle: true,
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.85),
                        onTap: () => context.canPop()
                            ? context.pop()
                            : context.go('/items'),
                        child: Center(
                          child: Icon(
                            Symbols.close,
                            size: 20,
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        widget.itemId == null
                            ? (isVi
                                ? 'Thêm ${_kind.label(true)}'
                                : 'New ${_kind.label(false)}')
                            : (isVi ? 'Đang sửa' : 'Editing'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineMedium
                            ?.copyWith(color: ov.onSurface),
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: OvLiquidGlassSurface(
                        style: OvGlassStyle.pill,
                        isCircle: true,
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.85),
                        onTap: () => setState(() => _favorite = !_favorite),
                        child: Center(
                          child: Icon(
                            Symbols.star,
                            size: 20,
                            fill: _favorite ? 1.0 : 0.0,
                            color: _favorite ? ov.warning : ov.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    FilledButton(
                      onPressed: _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: ov.primaryContainer,
                        foregroundColor: ov.onPrimary,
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
                    48,
                  ),
                  children: [
                    // Account & Interactive Folder Picker Strip
                    Padding(
                      padding: const EdgeInsets.only(
                        left: OvSpacing.gutterXs,
                        bottom: OvSpacing.gutterMd,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: ov.primaryContainer,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                accountInitial,
                                style: textTheme.labelSmall
                                    ?.copyWith(color: ov.onPrimary),
                              ),
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Flexible(
                            child: Text(
                              accountEmail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium
                                  ?.copyWith(color: ov.onSurface),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterSm,
                            ),
                            child: Text(
                              '|',
                              style: textTheme.bodyMedium
                                  ?.copyWith(color: ov.outlineVariant),
                            ),
                          ),
                          OvLiquidGlassSurface(
                            style: OvGlassStyle.pill,
                            borderRadius:
                                BorderRadius.circular(OvRadius.full),
                            tintColor: ov.surfaceContainerLowest
                                .withValues(alpha: 0.85),
                            onTap: () => _openFolderPicker(folders, isVi),
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterSm,
                              vertical: 5,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _folderId == null
                                      ? Symbols.folder_off
                                      : Symbols.verified_user,
                                  size: 16,
                                  color: _folderId == null
                                      ? ov.onSurfaceVariant
                                      : ov.success,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  folderLabel,
                                  style: textTheme.labelSmall
                                      ?.copyWith(color: ov.primary),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Symbols.expand_more,
                                  size: 16,
                                  color: ov.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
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
                                    BorderRadius.circular(OvRadius.lg),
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
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: ov.surfaceContainerLowest,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Symbols.star,
                                    size: 14,
                                    fill: 1.0,
                                    color: ov.warning,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          child: OvLiquidGlassSurface(
                            style: OvGlassStyle.surface,
                            borderRadius: BorderRadius.circular(OvRadius.lg),
                            tintColor: ov.surfaceContainerLowest
                                .withValues(alpha: 0.85),
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterLg,
                              vertical: OvSpacing.gutterXs,
                            ),
                            child: TextField(
                              controller: _nameCtrl,
                              textInputAction: TextInputAction.next,
                              style: textTheme.titleMedium,
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                hintText: '${l10n.vaultItemName} *',
                                labelText: l10n.vaultItemName,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: OvSpacing.gutterLg),

                    // Unified Liquid Glass Form Card
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.88),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ..._buildKindFormRows(ov, l10n, isVi, textTheme),
                          for (int i = 0; i < _extraFields.length; i++) ...[
                            _formDivider(ov),
                            _buildExtraFieldRow(_extraFields[i], ov, isVi),
                          ],
                          _formDivider(ov),
                          InkWell(
                            onTap: () => _openAddFieldTypeSheet(isVi),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterLg,
                                vertical: OvSpacing.gutterMd,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Symbols.add,
                                    size: 20,
                                    color: ov.primary,
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Text(
                                    isVi ? 'Thêm trường mới' : 'Add new field',
                                    style: textTheme.titleSmall
                                        ?.copyWith(color: ov.primary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterLg),

                    // Notes Liquid Glass Card
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.88),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: TextField(
                        controller: _notesCtrl,
                        maxLines: 4,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          labelText: _kind == VaultItemKind.secureNote
                              ? (isVi
                                  ? 'Nội dung ghi chú bảo mật'
                                  : 'Secure Note Content')
                              : l10n.vaultNotes,
                          alignLabelWithHint: true,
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
    );
  }

  Widget _formDivider(OpenVaultThemeTokens ov) => Divider(
        height: 1,
        thickness: 1,
        color: ov.outlineVariant.withValues(alpha: 0.40),
      );

  List<Widget> _buildKindFormRows(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    TextTheme textTheme,
  ) {
    final rows = <Widget>[];
    if (_kind == VaultItemKind.login) {
      final pw = _passwordCtrl.text;
      final strength = _passwordStrengthMeta(pw, ov);
      rows.addAll([
        _FormInputRow(
          controller: _usernameCtrl,
          label: isVi ? 'Tên đăng nhập / Email' : 'Username / Email',
          prefixIcon: Symbols.person,
        ),
        _formDivider(ov),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterSm,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _passwordCtrl,
                  obscureText: !_revealedKeys.contains('password'),
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                  style: OpenVaultTheme.monoStyle(fontSize: 14),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    labelText: isVi ? 'Mật khẩu' : 'Password',
                  ),
                ),
              ),
              if (pw.isNotEmpty)
                Icon(strength.icon, size: 18, fill: 1.0, color: strength.color),
              IconButton(
                onPressed: () => _toggleReveal('password'),
                icon: Icon(
                  _revealedKeys.contains('password')
                      ? Symbols.visibility_off
                      : Symbols.visibility,
                  color: ov.onSurfaceVariant,
                ),
              ),
              IconButton(
                onPressed: _generatePassword,
                tooltip: l10n.quickGenerator,
                icon: Icon(Symbols.autorenew, color: ov.primary),
              ),
            ],
          ),
        ),
        _formDivider(ov),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterSm,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _totpCtrl,
                  textInputAction: TextInputAction.next,
                  style: OpenVaultTheme.monoStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    labelText: isVi
                        ? 'Mã xác thực một lần (2FA)'
                        : '2FA Secret / otpauth://',
                  ),
                ),
              ),
              IconButton(
                onPressed: () => context.push('/totp/link'),
                icon: Icon(Symbols.qr_code_scanner, color: ov.primary),
              ),
            ],
          ),
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _uriCtrl,
          label: isVi ? 'Trang web' : 'Website URL',
          prefixIcon: Symbols.link,
          keyboardType: TextInputType.url,
          monospace: true,
        ),
        _formDivider(ov),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
          ),
          title: Text(l10n.vaultAllowSubdomain, style: textTheme.bodyMedium),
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
            vertical: OvSpacing.gutterSm,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cardNumberCtrl,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                  style: OpenVaultTheme.monoStyle(fontSize: 14),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    labelText: isVi ? 'Số thẻ' : 'Card Number',
                  ),
                ),
              ),
              if (detected != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: 3,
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
          label: 'Email',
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
          label: isVi ? 'Địa chỉ' : 'Address',
        ),
        _formDivider(ov),
        _FormInputRow(
          controller: _idCountryCtrl,
          label: isVi ? 'Quốc gia' : 'Country',
        ),
      ]);
    }

    // Schema fields for all 16 kinds (including paymentCard `_ov_pin` etc.)
    final visibleSpecs = _kind.schemaFields
        .where(
          (s) =>
              s.key != '_ov_card_theme' && s.key != '_ov_card_brand_color',
        )
        .toList(growable: false);

    for (int i = 0; i < visibleSpecs.length; i++) {
      final spec = visibleSpecs[i];
      if (rows.isNotEmpty) rows.add(_formDivider(ov));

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
              child: Row(
                children: [
                  Icon(Symbols.barcode, size: 20, color: ov.primary),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          spec.label(isVi),
                          style: textTheme.labelSmall
                              ?.copyWith(color: ov.onSurfaceVariant),
                        ),
                        Text(current, style: textTheme.titleMedium),
                      ],
                    ),
                  ),
                  Icon(Symbols.expand_more, color: ov.onSurfaceVariant),
                ],
              ),
            ),
          ),
        );
      } else if (spec.isBoolean) {
        rows.add(
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterLg,
            ),
            title: Text(spec.label(isVi), style: textTheme.bodyMedium),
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
              vertical: OvSpacing.gutterSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    obscureText: isSecret && !revealed,
                    maxLines: isMultiline ? 3 : 1,
                    textInputAction: isMultiline
                        ? TextInputAction.newline
                        : TextInputAction.next,
                    style: spec.monospace
                        ? OpenVaultTheme.monoStyle(fontSize: 13.5)
                        : null,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      labelText:
                          '${spec.label(isVi)}${spec.required ? ' *' : ''}',
                    ),
                  ),
                ),
                if (isSecret)
                  IconButton(
                    onPressed: () => _toggleReveal(spec.key),
                    icon: Icon(
                      revealed ? Symbols.visibility_off : Symbols.visibility,
                      color: ov.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        );
      }
    }
    return rows;
  }

  Widget _buildExtraFieldRow(
    _ExtraFieldEntry entry,
    OpenVaultThemeTokens ov,
    bool isVi,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterSm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                TextField(
                  controller: entry.labelCtrl,
                  textInputAction: TextInputAction.next,
                  style: Theme.of(context)
                      .textTheme
                      .labelMedium
                      ?.copyWith(color: ov.primary),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    hintText: isVi ? 'Tên trường' : 'Field label',
                  ),
                ),
                TextField(
                  controller: entry.valueCtrl,
                  obscureText: entry.isSecret && !entry.revealed,
                  textInputAction: TextInputAction.next,
                  style: entry.isSecret
                      ? OpenVaultTheme.monoStyle(fontSize: 13.5)
                      : null,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    hintText: isVi ? 'Nhập giá trị...' : 'Enter value...',
                  ),
                ),
              ],
            ),
          ),
          if (entry.isSecret)
            IconButton(
              onPressed: () => setState(() => entry.revealed = !entry.revealed),
              icon: Icon(
                entry.revealed ? Symbols.visibility_off : Symbols.visibility,
                color: ov.onSurfaceVariant,
              ),
            ),
          IconButton(
            onPressed: () {
              setState(() {
                _extraFields.removeWhere((e) => e.id == entry.id);
              });
              WidgetsBinding.instance.addPostFrameCallback((_) {
                entry.dispose();
              });
            },
            icon: Icon(Symbols.delete, color: ov.error),
          ),
        ],
      ),
    );
  }
}

class _FormInputRow extends StatelessWidget {
  const _FormInputRow({
    required this.controller,
    required this.label,
    this.prefixIcon,
    this.keyboardType,
    this.monospace = false,
  });

  final TextEditingController controller;
  final String label;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterSm,
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        textInputAction: TextInputAction.next,
        style: monospace ? OpenVaultTheme.monoStyle(fontSize: 13.5) : null,
        decoration: InputDecoration(
          border: InputBorder.none,
          labelText: label,
          prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 20) : null,
        ),
      ),
    );
  }
}
