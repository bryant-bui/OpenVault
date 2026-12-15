import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/matte_content_card.dart';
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

class _ItemEditorScreenState extends ConsumerState<ItemEditorScreen> {
  late VaultItemKind _kind;
  late TextEditingController _nameCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _usernameCtrl;
  late TextEditingController _passwordCtrl;
  late TextEditingController _totpCtrl;
  late TextEditingController _uriCtrl;
  late TextEditingController _cardHolderCtrl;
  late TextEditingController _cardNumberCtrl;
  late TextEditingController _cardExpCtrl;
  late TextEditingController _cardCvvCtrl;
  late TextEditingController _idFirstCtrl;
  late TextEditingController _idLastCtrl;
  late TextEditingController _idEmailCtrl;
  final Map<String, TextEditingController> _customCtrls = {};
  final Map<String, bool> _boolFields = {};
  String? _folderId;
  bool _allowSubdomain = false;
  bool _favorite = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.itemId != null
        ? ref.read(vaultStateProvider.notifier).findById(widget.itemId!)
        : null;
    _kind = existing?.kind ?? widget.initialKind;
    _folderId = existing?.folderId;
    _allowSubdomain = existing?.allowSubdomain ?? false;
    _favorite = existing?.favorite ?? false;

    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _notesCtrl = TextEditingController(text: existing?.notes ?? '');
    _usernameCtrl = TextEditingController(text: existing?.username ?? '');
    _passwordCtrl = TextEditingController(text: existing?.password ?? '');
    _totpCtrl = TextEditingController(text: existing?.totp ?? '');
    _uriCtrl = TextEditingController(text: existing?.uris.firstOrNull ?? '');
    _cardHolderCtrl = TextEditingController(text: existing?.cardHolderName ?? '');
    _cardNumberCtrl = TextEditingController(text: existing?.cardNumber ?? '');
    _cardExpCtrl = TextEditingController(
      text: existing?.cardExpMonth != null
          ? '${existing!.cardExpMonth}/${existing.cardExpYear ?? ''}'
          : '',
    );
    _cardCvvCtrl = TextEditingController(text: existing?.cardCode ?? '');
    _idFirstCtrl = TextEditingController(text: existing?.identityFirstName ?? '');
    _idLastCtrl = TextEditingController(text: existing?.identityLastName ?? '');
    _idEmailCtrl = TextEditingController(text: existing?.identityEmail ?? '');

    _initCustomControllers(existing);
  }

  void _initCustomControllers(VaultItem? existing) {
    for (final spec in _kind.schemaFields) {
      if (spec.isBoolean) {
        _boolFields[spec.key] = existing?.fieldValue(spec.key) == 'true';
      } else {
        _customCtrls[spec.key] = TextEditingController(
          text: existing?.fieldValue(spec.key) ?? '',
        );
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
    _cardExpCtrl.dispose();
    _cardCvvCtrl.dispose();
    _idFirstCtrl.dispose();
    _idLastCtrl.dispose();
    _idEmailCtrl.dispose();
    for (final c in _customCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _generatePassword() {
    final generated = RustCryptoBridge.instance.generateRandomPassword(length: 18);
    setState(() => _passwordCtrl.text = generated);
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

    final expParts = _cardExpCtrl.text.split('/');
    final saved = ref.read(vaultStateProvider.notifier).upsertItem(
          VaultItem(
            id: widget.itemId ?? '',
            kind: _kind,
            name: title,
            folderId: _folderId,
            favorite: _favorite,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            username: _usernameCtrl.text.trim().isEmpty
                ? null
                : _usernameCtrl.text.trim(),
            password: _passwordCtrl.text.isEmpty ? null : _passwordCtrl.text,
            totp: _totpCtrl.text.trim().isEmpty ? null : _totpCtrl.text.trim(),
            uris: _uriCtrl.text.trim().isEmpty ? const [] : [_uriCtrl.text.trim()],
            cardHolderName: _cardHolderCtrl.text.trim().isEmpty
                ? null
                : _cardHolderCtrl.text.trim(),
            cardNumber: _cardNumberCtrl.text.trim().isEmpty
                ? null
                : _cardNumberCtrl.text.trim(),
            cardExpMonth: expParts.isNotEmpty ? expParts[0].trim() : null,
            cardExpYear: expParts.length > 1 ? expParts[1].trim() : null,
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
            customFields: customFields,
            allowSubdomain: _allowSubdomain,
          ),
        );
    context.go('/items/detail/${saved.id}');
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final folders = ref.watch(vaultStateProvider.select((s) => s.folders));

    return Scaffold(
      backgroundColor: ov.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          widget.itemId == null ? _kind.label(isVi) : l10n.vaultEditItem,
        ),
        actions: [
          TextButton(
            onPressed: _save,
            child: Text(l10n.vaultSaveItem),
          ),
        ],
      ),
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            MatteContentCard(
              child: Column(
                children: [
                  TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      labelText: '${l10n.vaultItemName} *',
                      prefixIcon: Icon(_kind.icon),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  DropdownButtonFormField<String?>(
                    initialValue: _folderId,
                    decoration: InputDecoration(
                      labelText: l10n.vaultFolder,
                      prefixIcon: const Icon(Symbols.folder),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(l10n.vaultNoFolder),
                      ),
                      ...folders.map(
                        (f) => DropdownMenuItem<String?>(
                          value: f.id,
                          child: Text(f.name),
                        ),
                      ),
                    ],
                    onChanged: (val) => setState(() => _folderId = val),
                  ),
                ],
              ),
            ),

            const SizedBox(height: OvSpacing.gutterMd),

            if (_kind == VaultItemKind.login)
              MatteContentCard(
                child: Column(
                  children: [
                    TextField(
                      controller: _usernameCtrl,
                      decoration: InputDecoration(
                        labelText: isVi ? 'Tên đăng nhập / Email' : 'Username / Email',
                        prefixIcon: const Icon(Symbols.person),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    TextField(
                      controller: _passwordCtrl,
                      style: OpenVaultTheme.monoStyle(fontSize: 14),
                      decoration: InputDecoration(
                        labelText: l10n.masterPassword,
                        prefixIcon: const Icon(Symbols.password),
                        suffixIcon: IconButton(
                          onPressed: _generatePassword,
                          tooltip: l10n.quickGenerator,
                          icon: const Icon(Symbols.autorenew),
                        ),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    TextField(
                      controller: _totpCtrl,
                      style: OpenVaultTheme.monoStyle(fontSize: 13),
                      decoration: InputDecoration(
                        labelText: '2FA Secret / otpauth://',
                        prefixIcon: const Icon(Symbols.qr_code_2),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    TextField(
                      controller: _uriCtrl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Website URL',
                        prefixIcon: Icon(Symbols.link),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.vaultAllowSubdomain),
                      value: _allowSubdomain,
                      onChanged: (v) => setState(() => _allowSubdomain = v),
                    ),
                  ],
                ),
              ),

            if (_kind == VaultItemKind.paymentCard)
              MatteContentCard(
                child: Column(
                  children: [
                    TextField(
                      controller: _cardHolderCtrl,
                      decoration: InputDecoration(
                        labelText: isVi ? 'Chủ thẻ' : 'Cardholder Name',
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    TextField(
                      controller: _cardNumberCtrl,
                      keyboardType: TextInputType.number,
                      style: OpenVaultTheme.monoStyle(fontSize: 14),
                      decoration: InputDecoration(
                        labelText: isVi ? 'Số thẻ' : 'Card Number',
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _cardExpCtrl,
                            decoration: const InputDecoration(
                              labelText: 'MM/YYYY',
                            ),
                          ),
                        ),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          child: TextField(
                            controller: _cardCvvCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'CVV'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

            if (_kind == VaultItemKind.identity)
              MatteContentCard(
                child: Column(
                  children: [
                    TextField(
                      controller: _idFirstCtrl,
                      decoration: InputDecoration(
                        labelText: isVi ? 'Tên' : 'First Name',
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    TextField(
                      controller: _idLastCtrl,
                      decoration: InputDecoration(
                        labelText: isVi ? 'Họ' : 'Last Name',
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    TextField(
                      controller: _idEmailCtrl,
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                  ],
                ),
              ),

            if (_kind.schemaFields.isNotEmpty) ...[
              const SizedBox(height: OvSpacing.gutterMd),
              MatteContentCard(
                child: Column(
                  children: _kind.schemaFields.map((spec) {
                    if (spec.isBoolean) {
                      return SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(spec.label(isVi)),
                        value: _boolFields[spec.key] ?? false,
                        onChanged: (v) =>
                            setState(() => _boolFields[spec.key] = v),
                      );
                    }
                    final ctrl = _customCtrls[spec.key];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: OvSpacing.gutterMd),
                      child: TextField(
                        controller: ctrl,
                        style: spec.monospace
                            ? OpenVaultTheme.monoStyle(fontSize: 13.5)
                            : null,
                        decoration: InputDecoration(
                          labelText:
                              '${spec.label(isVi)}${spec.required ? ' *' : ''}',
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],

            const SizedBox(height: OvSpacing.gutterMd),
            MatteContentCard(
              child: TextField(
                controller: _notesCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: l10n.vaultNotes,
                  alignLabelWithHint: true,
                ),
              ),
            ),
            const SizedBox(height: OvSpacing.gutterLg),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: ov.primaryContainer,
                foregroundColor: ov.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(OvRadius.full),
                ),
              ),
              onPressed: _save,
              icon: const Icon(Symbols.lock),
              label: Text(l10n.vaultSaveItem),
            ),
          ],
        ),
      ),
    );
  }
}
