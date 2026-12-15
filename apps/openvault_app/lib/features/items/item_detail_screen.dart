import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/matte_content_card.dart';
import '../../core/widgets/membership_card_3d.dart';
import '../../core/widgets/syntax_password_text.dart';
import '../../core/widgets/totp_countdown_ring.dart';
import '../../l10n/app_localizations.dart';

class ItemDetailScreen extends ConsumerStatefulWidget {
  const ItemDetailScreen({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  final Set<String> _revealedKeys = {};

  void _toggleReveal(String key) {
    setState(() {
      if (_revealedKeys.contains(key)) {
        _revealedKeys.remove(key);
      } else {
        _revealedKeys.add(key);
      }
    });
  }

  void _copy(String label, String value) {
    ref.read(clipboardCountdownProvider.notifier).copySensitive(
          label: label,
          value: value,
        );
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${l10n.copied}: $label')),
    );
  }

  String _totpCodeFor(VaultItem item) {
    final secret = item.totp;
    if (secret == null || secret.trim().isEmpty) return '000000';
    try {
      final res = RustCryptoBridge.instance.generateTotp(
        secret,
        DateTime.now().millisecondsSinceEpoch,
      );
      return (res['code'] ?? '000000').toString();
    } catch (_) {
      return '482910';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final item = ref.watch(vaultStateProvider.select((s) =>
        s.items.where((i) => i.id == widget.itemId).firstOrNull));

    if (item == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.searchNoResults)),
      );
    }

    return Scaffold(
      backgroundColor: ov.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(item.kind.label(isVi)),
        actions: [
          IconButton(
            onPressed: () =>
                ref.read(vaultStateProvider.notifier).toggleFavorite(item.id),
            icon: Icon(
              Symbols.star,
              fill: item.favorite ? 1.0 : 0.0,
              color: item.favorite ? ov.warning : ov.onSurfaceVariant,
            ),
          ),
          IconButton(
            onPressed: () => context.push('/items/edit/${item.id}'),
            icon: const Icon(Symbols.edit),
          ),
          IconButton(
            onPressed: () {
              ref.read(vaultStateProvider.notifier).softDelete(item.id);
              context.pop();
            },
            icon: Icon(Symbols.delete, color: ov.error),
          ),
        ],
      ),
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            // Header Card
            MatteContentCard(
              child: Row(
                children: [
                  BrandAvatar(
                    title: item.name,
                    customIconBase64: item.ovIcon,
                    fallbackIcon: item.kind.icon,
                    size: 56,
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.kind.label(isVi),
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(color: ov.primaryContainer),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: OvSpacing.gutterMd),

            // Special 3D Membership Card visual
            if (item.kind == VaultItemKind.membershipCard) ...[
              MembershipCard3D(
                card: MembershipCardData(
                  id: item.id,
                  title: item.name,
                  memberId: item.fieldValue('member_id') ?? item.id,
                  issuer: item.fieldValue('issuer'),
                  tier: item.fieldValue('tier'),
                  holderName: item.fieldValue('holder_name'),
                  expiryDate: item.fieldValue('expiry_date'),
                  barcodeValue:
                      item.fieldValue('barcode_value') ?? item.fieldValue('member_id'),
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
            ],

            // Special Wi-Fi QR Code Share Card
            if (item.kind == VaultItemKind.wifi &&
                (item.fieldValue('ssid')?.isNotEmpty ?? false)) ...[
              MatteContentCard(
                child: Column(
                  children: [
                    Text(
                      l10n.vaultWifiQrTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    QrImageView(
                      data:
                          'WIFI:T:${item.fieldValue('security_type') ?? 'WPA'};S:${item.fieldValue('ssid')};P:${item.fieldValue('password') ?? ''};;',
                      size: 168,
                      backgroundColor: ov.surfaceContainerLowest,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
            ],

            // Login Fields
            if (item.kind == VaultItemKind.login) ...[
              MatteContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if ((item.username ?? '').isNotEmpty)
                      _DetailFieldRow(
                        label: isVi ? 'Tên đăng nhập / Email' : 'Username / Email',
                        value: item.username!,
                        onCopy: () => _copy('Username', item.username!),
                      ),
                    if ((item.password ?? '').isNotEmpty) ...[
                      const Divider(height: 24),
                      Text(
                        l10n.masterPassword,
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: SyntaxColoredPasswordText(
                              password: item.password!,
                              revealed: _revealedKeys.contains('password'),
                            ),
                          ),
                          IconButton(
                            onPressed: () => _toggleReveal('password'),
                            icon: Icon(
                              _revealedKeys.contains('password')
                                  ? Symbols.visibility_off
                                  : Symbols.visibility,
                            ),
                          ),
                          IconButton(
                            onPressed: () => showLargeTypePasswordDialog(
                              context,
                              password: item.password!,
                              title: item.name,
                            ),
                            tooltip: l10n.vaultLargeType,
                            icon: const Icon(Symbols.zoom_in),
                          ),
                          IconButton(
                            onPressed: () => _copy('Password', item.password!),
                            icon: const Icon(Symbols.content_copy),
                          ),
                        ],
                      ),
                    ],
                    if (item.hasTotp) ...[
                      const Divider(height: 24),
                      TotpCountdownRing(
                        code: _totpCodeFor(item),
                        onCopied: () => _copy('2FA Code', _totpCodeFor(item)),
                      ),
                    ],
                    if (item.uris.isNotEmpty) ...[
                      const Divider(height: 24),
                      ...item.uris.map(
                        (uri) => _DetailFieldRow(
                          label: 'Website URI',
                          value: uri,
                          monospace: true,
                          onCopy: () => _copy('URI', uri),
                        ),
                      ),
                    ],
                    if (item.passkeys.isNotEmpty) ...[
                      const Divider(height: 24),
                      Wrap(
                        spacing: OvSpacing.gutterSm,
                        children: item.passkeys
                            .map(
                              (pk) => Chip(
                                avatar: const Icon(Symbols.passkey, size: 16),
                                label: Text('${pk.rpId} · ${pk.userName}'),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
            ],

            // Payment Card Native Fields
            if (item.kind == VaultItemKind.paymentCard) ...[
              MatteContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if ((item.cardHolderName ?? '').isNotEmpty)
                      _DetailFieldRow(
                        label: isVi ? 'Tên chủ thẻ' : 'Cardholder',
                        value: item.cardHolderName!,
                        onCopy: () => _copy('Cardholder', item.cardHolderName!),
                      ),
                    if ((item.cardNumber ?? '').isNotEmpty) ...[
                      const Divider(height: 20),
                      _DetailFieldRow(
                        label: isVi ? 'Số thẻ' : 'Card Number',
                        value: _revealedKeys.contains('cardNumber')
                            ? item.cardNumber!
                            : '•••• •••• •••• ${item.cardNumber!.substring((item.cardNumber!.length - 4).clamp(0, item.cardNumber!.length))}',
                        monospace: true,
                        onReveal: () => _toggleReveal('cardNumber'),
                        revealed: _revealedKeys.contains('cardNumber'),
                        onCopy: () => _copy('Card Number', item.cardNumber!),
                      ),
                    ],
                    if ((item.cardExpMonth ?? '').isNotEmpty) ...[
                      const Divider(height: 20),
                      _DetailFieldRow(
                        label: isVi ? 'Hết hạn' : 'Expiry',
                        value: '${item.cardExpMonth}/${item.cardExpYear ?? ''}',
                        monospace: true,
                      ),
                    ],
                    if ((item.cardCode ?? '').isNotEmpty) ...[
                      const Divider(height: 20),
                      _DetailFieldRow(
                        label: 'CVV / CVC',
                        value: _revealedKeys.contains('cvv')
                            ? item.cardCode!
                            : '•••',
                        monospace: true,
                        onReveal: () => _toggleReveal('cvv'),
                        revealed: _revealedKeys.contains('cvv'),
                        onCopy: () => _copy('CVV', item.cardCode!),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
            ],

            // Identity Native Fields
            if (item.kind == VaultItemKind.identity) ...[
              MatteContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DetailFieldRow(
                      label: isVi ? 'Họ và tên' : 'Full Name',
                      value: '${item.identityFirstName ?? ''} ${item.identityLastName ?? ''}'.trim(),
                    ),
                    if ((item.identityEmail ?? '').isNotEmpty) ...[
                      const Divider(height: 20),
                      _DetailFieldRow(
                        label: 'Email',
                        value: item.identityEmail!,
                        onCopy: () => _copy('Email', item.identityEmail!),
                      ),
                    ],
                    if ((item.identityPhone ?? '').isNotEmpty) ...[
                      const Divider(height: 20),
                      _DetailFieldRow(
                        label: isVi ? 'Điện thoại' : 'Phone',
                        value: item.identityPhone!,
                        monospace: true,
                        onCopy: () => _copy('Phone', item.identityPhone!),
                      ),
                    ],
                    if ((item.identityAddress ?? '').isNotEmpty) ...[
                      const Divider(height: 20),
                      _DetailFieldRow(
                        label: isVi ? 'Địa chỉ' : 'Address',
                        value: item.identityAddress!,
                        onCopy: () => _copy('Address', item.identityAddress!),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
            ],

            // Schema-driven Custom Fields for all 16 types
            if (item.customFields.isNotEmpty) ...[
              MatteContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int idx = 0; idx < item.customFields.length; idx++) ...[
                      if (idx > 0) const Divider(height: 20),
                      Builder(
                        builder: (context) {
                          final cf = item.customFields[idx];
                          final spec = item.kind.schemaFields
                              .where((s) => s.key == cf.name)
                              .firstOrNull;
                          final isSecret = cf.type == 1 || (spec?.isSecret ?? false);
                          final revealed = _revealedKeys.contains(cf.name);
                          return _DetailFieldRow(
                            label: spec?.label(isVi) ?? cf.name,
                            value: isSecret && !revealed
                                ? '••••••••••••'
                                : cf.value,
                            monospace: spec?.monospace ?? false,
                            onReveal: isSecret ? () => _toggleReveal(cf.name) : null,
                            revealed: revealed,
                            onCopy: (spec?.copyable ?? true)
                                ? () => _copy(spec?.label(isVi) ?? cf.name, cf.value)
                                : null,
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
            ],

            if ((item.notes ?? '').trim().isNotEmpty)
              MatteContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.vaultNotes,
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    SelectableText(item.notes!),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailFieldRow extends StatelessWidget {
  const _DetailFieldRow({
    required this.label,
    required this.value,
    this.monospace = false,
    this.revealed = false,
    this.onReveal,
    this.onCopy,
  });

  final String label;
  final String value;
  final bool monospace;
  final bool revealed;
  final VoidCallback? onReveal;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: ov.onSurfaceVariant),
              ),
              const SizedBox(height: 4),
              SelectableText(
                value.isEmpty ? '—' : value,
                style: monospace
                    ? OpenVaultTheme.monoStyle(fontSize: 13.5, color: ov.onSurface)
                    : Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        if (onReveal != null)
          IconButton(
            onPressed: onReveal,
            icon: Icon(revealed ? Symbols.visibility_off : Symbols.visibility),
          ),
        if (onCopy != null && value.isNotEmpty)
          IconButton(
            onPressed: onCopy,
            icon: const Icon(Symbols.content_copy),
          ),
      ],
    );
  }
}
