import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/matte_content_card.dart';
import '../../core/widgets/totp_countdown_ring.dart';
import '../../l10n/app_localizations.dart';

class TotpHubScreen extends ConsumerWidget {
  const TotpHubScreen({super.key});

  String _codeFor(String secret) {
    try {
      final res = RustCryptoBridge.instance.generateTotp(
        secret,
        DateTime.now().millisecondsSinceEpoch,
      );
      return (res['code'] ?? '000000').toString();
    } catch (_) {
      return '000000';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final totpItems = ref.watch(vaultStateProvider.select((s) => s.totpItems));

    return Scaffold(
      backgroundColor: ov.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(l10n.totpHubTitle),
        actions: [
          FilledButton.tonalIcon(
            onPressed: () => context.push('/totp/link'),
            icon: const Icon(Symbols.qr_code_scanner, size: 18),
            label: Text(l10n.totpScanQrLink),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            if (totpItems.isEmpty)
              MatteContentCard(
                child: Column(
                  children: [
                    Icon(Symbols.qr_code_2, size: 48, color: ov.primaryContainer),
                    const SizedBox(height: OvSpacing.gutterSm),
                    Text(
                      l10n.vaultEmptyTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    FilledButton.icon(
                      onPressed: () => context.push('/totp/link'),
                      icon: const Icon(Symbols.add),
                      label: Text(l10n.totpScanQrLink),
                    ),
                  ],
                ),
              )
            else
              ...totpItems.map((item) {
                final code = _codeFor(item.totp ?? '');
                return Padding(
                  padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                  child: MatteContentCard(
                    onTap: () => context.push('/items/detail/${item.id}'),
                    child: Row(
                      children: [
                        BrandAvatar(
                          title: item.name,
                          customIconBase64: item.ovIcon,
                          fallbackIcon: Symbols.passkey,
                          size: 44,
                        ),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                item.subtitle(isVi),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        TotpCountdownRing(
                          code: code,
                          onCopied: () {
                            ref
                                .read(clipboardCountdownProvider.notifier)
                                .copySensitive(
                                  label: '${item.name} 2FA',
                                  value: code,
                                  seconds: 20,
                                );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class QrTotpLinkScreen extends ConsumerStatefulWidget {
  const QrTotpLinkScreen({super.key});

  @override
  ConsumerState<QrTotpLinkScreen> createState() => _QrTotpLinkScreenState();
}

class _QrTotpLinkScreenState extends ConsumerState<QrTotpLinkScreen> {
  final _uriCtrl = TextEditingController(
    text: 'otpauth://totp/Cloudflare:ops@openvault.io?secret=JBSWY3DPEHPK3PXP&issuer=Cloudflare',
  );

  @override
  void dispose() {
    _uriCtrl.dispose();
    super.dispose();
  }

  String _extractLabel(String uriText) {
    final parsed = Uri.tryParse(uriText.trim());
    if (parsed == null) return '';
    return parsed.queryParameters['issuer'] ??
        parsed.pathSegments.firstOrNull ??
        '';
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final logins = ref.watch(
      vaultStateProvider.select(
        (s) => s.activeItems
            .where((i) => i.kind == VaultItemKind.login)
            .toList(),
      ),
    );
    final detectedIssuer = _extractLabel(_uriCtrl.text).toLowerCase();

    return Scaffold(
      backgroundColor: ov.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(l10n.totpScanQrLink),
      ),
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            MatteContentCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: ov.accentSoft,
                          borderRadius: BorderRadius.circular(OvRadius.standard),
                        ),
                        child: Icon(
                          Symbols.qr_code_scanner,
                          color: ov.primaryContainer,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Text(
                          isVi
                              ? 'Quét hoặc dán otpauth:// URI để liên kết ngay vào tài khoản có sẵn.'
                              : 'Scan or paste an otpauth:// URI to attach 2FA directly to a matching account.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  TextField(
                    controller: _uriCtrl,
                    onChanged: (_) => setState(() {}),
                    style: OpenVaultTheme.monoStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      labelText: l10n.totpManualUri,
                      prefixIcon: const Icon(Symbols.link),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: OvSpacing.gutterLg),
            Text(
              l10n.totpMatchAccount,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            ...logins.map((item) {
              final isSuggested = detectedIssuer.isNotEmpty &&
                  item.name.toLowerCase().contains(detectedIssuer);
              return Padding(
                padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                child: MatteContentCard(
                  backgroundColor: isSuggested ? ov.accentSoft : null,
                  onTap: () {
                    ref.read(vaultStateProvider.notifier).linkTotpToItem(
                          itemId: item.id,
                          otpauthUri: _uriCtrl.text.trim(),
                        );
                    context.go('/items/detail/${item.id}');
                  },
                  child: Row(
                    children: [
                      BrandAvatar(title: item.name, size: 40),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              item.username ?? '',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      if (isSuggested)
                        Chip(
                          label: Text(isVi ? 'Khớp đề xuất' : 'Best match'),
                        ),
                      const Icon(Symbols.add_link),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: OvSpacing.gutterMd),
            FilledButton.icon(
              onPressed: () {
                final title = detectedIssuer.isNotEmpty
                    ? '${detectedIssuer[0].toUpperCase()}${detectedIssuer.substring(1)}'
                    : 'New 2FA Account';
                final saved = ref.read(vaultStateProvider.notifier).upsertItem(
                      VaultItem(
                        id: '',
                        kind: VaultItemKind.login,
                        name: title,
                        totp: _uriCtrl.text.trim(),
                      ),
                    );
                context.go('/items/detail/${saved.id}');
              },
              icon: const Icon(Symbols.add),
              label: Text(l10n.totpCreateNewLogin),
            ),
          ],
        ),
      ),
    );
  }
}
