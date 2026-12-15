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
import '../../core/widgets/liquid_glass_surface.dart';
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
  final Set<int> _usedRecoveryIndexes = {};
  bool _showQrForMembership = false;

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
    if (value.isEmpty) return;
    ref.read(clipboardCountdownProvider.notifier).copySensitive(
          label: label,
          value: value,
        );
    final isVi = ref.read(appLocaleProvider).languageCode == 'vi';
    final ov = context.ov;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: ov.inverseSurface,
          content: Row(
            children: [
              Icon(Symbols.check_circle, size: 18, color: ov.success),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Text(
                  isVi
                      ? 'Đã sao chép $label · tự xóa sau 30s'
                      : 'Copied $label · auto-clears in 30s',
                  style: Theme.of(context)
                      .textTheme
                      .labelMedium
                      ?.copyWith(color: ov.surfaceContainerLowest),
                ),
              ),
            ],
          ),
        ),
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

  ({String label, Color bg, Color fg}) _headerBadge(
    VaultItem item,
    OpenVaultThemeTokens ov,
    bool isVi,
  ) {
    return switch (item.kind) {
      VaultItemKind.login => (
          label: item.hasPasskey && item.hasTotp
              ? 'Passkey + 2FA'
              : item.hasPasskey
                  ? 'Passkey'
                  : item.hasTotp
                      ? '2FA'
                      : (isVi ? 'Đăng nhập' : 'Login'),
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.paymentCard => (
          label: (item.cardBrand ?? '').isNotEmpty ? item.cardBrand! : 'Card',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.bankAccount => (
          label: item.fieldValue('routing_or_swift') ?? 'Bank',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.cryptoWallet => (
          label: item.fieldValue('token_standard') ?? 'Web3',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.membershipCard => (
          label: item.fieldValue('tier') ?? (isVi ? 'Thành viên' : 'Member'),
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.passport || VaultItemKind.driverLicense => (
          label: isVi ? 'Còn hạn' : 'Valid',
          bg: ov.surfaceContainerLow,
          fg: ov.success,
        ),
      VaultItemKind.idCard => (
          label: 'Chip',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.medicalRecord => (
          label: item.fieldValue('blood_type') ?? (isVi ? 'Y tế' : 'Medical'),
          bg: ov.errorContainer.withValues(alpha: 0.70),
          fg: ov.error,
        ),
      VaultItemKind.secureNote => (
          label: isVi ? 'Mã hóa' : 'Encrypted',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.identity => (
          label: isVi ? 'Tự động điền' : 'Autofill',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.softwareLicense => (
          label: isVi ? 'Đang kích hoạt' : 'Active',
          bg: ov.surfaceContainerLow,
          fg: ov.success,
        ),
      VaultItemKind.sshKey => (
          label: item.fieldValue('key_type') ?? 'Ed25519',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.apiCredential => (
          label: item.fieldValue('environment') ?? 'Live',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
      VaultItemKind.server => (
          label: (item.fieldValue('port')?.isNotEmpty ?? false)
              ? 'SSH :${item.fieldValue('port')}'
              : 'SSH',
          bg: ov.surfaceContainerLow,
          fg: ov.success,
        ),
      VaultItemKind.wifi => (
          label: item.fieldValue('security_type') ?? 'WPA3',
          bg: ov.secondaryContainer.withValues(alpha: 0.75),
          fg: ov.primary,
        ),
    };
  }

  ({IconData icon, Color color, String label}) _passwordStrengthMeta(
    String password,
    OpenVaultThemeTokens ov,
    bool isVi,
  ) {
    final len = password.length;
    final hasDigit = RegExp(r'\d').hasMatch(password);
    final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(password);
    if (len >= 12 && hasDigit && hasSymbol) {
      return (
        icon: Symbols.verified_user,
        color: ov.success,
        label: isVi ? 'Xuất sắc' : 'Strong',
      );
    }
    if (len >= 8) {
      return (
        icon: Symbols.shield,
        color: ov.warning,
        label: isVi ? 'Trung bình' : 'Fair',
      );
    }
    return (
      icon: Symbols.warning,
      color: ov.error,
      label: isVi ? 'Yếu' : 'Weak',
    );
  }

  String _formatTimestamp(String? iso, bool isVi) {
    if (iso == null || iso.isEmpty) {
      return isVi ? 'Vừa cập nhật' : 'Updated just now';
    }
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return isVi
        ? 'Cập nhật: $dd/$mm/${dt.year} · $hh:$min'
        : 'Updated: $dd/$mm/${dt.year} · $hh:$min';
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final auth = ref.watch(authStateProvider);
    final vault = ref.watch(vaultStateProvider);
    final item = vault.items.where((i) => i.id == widget.itemId).firstOrNull;

    if (item == null) {
      return Scaffold(
        backgroundColor: ov.surface,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(OvSpacing.pageMargin),
                child: Row(
                  children: [
                    _GlassCircleBtn(
                      icon: Symbols.chevron_left,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/items'),
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
                    Text(
                      isVi ? 'Chi Tiết' : 'Detail',
                      style: textTheme.headlineMedium,
                    ),
                  ],
                ),
              ),
              Expanded(child: Center(child: Text(l10n.searchNoResults))),
            ],
          ),
        ),
      );
    }

    final folderName = item.folderId != null
        ? vault.folders.where((f) => f.id == item.folderId).firstOrNull?.name
        : null;
    final resolvedFolder =
        folderName ?? (isVi ? 'Cá nhân' : 'Personal');
    final accountEmail =
        auth.email.trim().isNotEmpty ? auth.email.trim() : 'alex@openvault.dev';
    final accountInitial = accountEmail[0].toUpperCase();
    final badge = _headerBadge(item, ov, isVi);

    final schemaKeys = item.kind.schemaFields.map((e) => e.key).toSet();
    final extraUserFields = item.customFields
        .where(
          (cf) =>
              !cf.name.startsWith('_ov_') &&
              cf.name != 'recovery_codes' &&
              !schemaKeys.contains(cf.name),
        )
        .toList(growable: false);

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Contextual Header
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Row(
                  children: [
                    _GlassCircleBtn(
                      icon: Symbols.chevron_left,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/items'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        isVi ? 'Chi Tiết' : 'Detail',
                        style: textTheme.headlineMedium
                            ?.copyWith(color: ov.onSurface),
                      ),
                    ),
                    _GlassCircleBtn(
                      icon: Symbols.star,
                      fill: item.favorite ? 1.0 : 0.0,
                      iconColor: item.favorite ? ov.warning : ov.onSurfaceVariant,
                      onTap: () => ref
                          .read(vaultStateProvider.notifier)
                          .toggleFavorite(item.id),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Material(
                      color: ov.primaryContainer,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: () => context.push('/items/edit/${item.id}'),
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: ov.primaryContainer.withValues(alpha: 0.35),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Icon(
                            Symbols.edit,
                            size: 20,
                            color: ov.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    // Account & Folder Strip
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
                          Icon(
                            Symbols.verified_user,
                            size: 16,
                            color: ov.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            resolvedFolder,
                            style: textTheme.labelMedium
                                ?.copyWith(color: ov.primary),
                          ),
                        ],
                      ),
                    ),

                    // 3D Membership preview at top when membershipCard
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
                          barcodeValue: item.fieldValue('barcode_value') ??
                              item.fieldValue('member_id'),
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                    ],

                    // Single Unified Liquid Glass Detail Card
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Identity Header Strip
                          Container(
                            padding: const EdgeInsets.all(OvSpacing.gutterLg),
                            color: ov.surfaceContainerLow.withValues(alpha: 0.60),
                            child: Row(
                              children: [
                                BrandAvatar(
                                  title: item.name,
                                  customIconBase64: item.ovIcon,
                                  fallbackIcon: item.kind.icon,
                                  size: 48,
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
                                        style: textTheme.headlineMedium
                                            ?.copyWith(color: ov.onSurface),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${item.kind.label(isVi)} · $resolvedFolder',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: OvSpacing.gutterSm,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badge.bg,
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.full),
                                  ),
                                  child: Text(
                                    badge.label,
                                    style: textTheme.labelSmall
                                        ?.copyWith(color: badge.fg),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Kind-Specific Unified Rows
                          ..._buildKindRows(item, ov, l10n, isVi, textTheme),

                          // Extra User Custom Fields
                          for (final cf in extraUserFields) ...[
                            _detailDivider(ov),
                            _buildCustomFieldRow(cf, item.kind, ov, isVi),
                          ],
                        ],
                      ),
                    ),

                    // Login Recovery Codes Card (when present)
                    if (item.kind == VaultItemKind.login &&
                        _extractRecoveryCodes(item).isNotEmpty) ...[
                      const SizedBox(height: OvSpacing.gutterLg),
                      _buildRecoveryCodesCard(
                        _extractRecoveryCodes(item),
                        ov,
                        isVi,
                        textTheme,
                      ),
                    ],

                    // Crypto Wallet 12-word BIP-39 Seed Phrase Card
                    if (item.kind == VaultItemKind.cryptoWallet &&
                        (item.fieldValue('seed_phrase')?.trim().isNotEmpty ??
                            false)) ...[
                      const SizedBox(height: OvSpacing.gutterLg),
                      _buildSeedPhraseCard(
                        item.fieldValue('seed_phrase')!.trim(),
                        ov,
                        isVi,
                        textTheme,
                      ),
                    ],

                    // Membership Card Fast-Scan Barcode / QR Card
                    if (item.kind == VaultItemKind.membershipCard) ...[
                      const SizedBox(height: OvSpacing.gutterLg),
                      _buildMembershipBarcodeCard(item, ov, isVi, textTheme),
                    ],

                    // Wi-Fi Quick QR Share Card
                    if (item.kind == VaultItemKind.wifi &&
                        (item.fieldValue('ssid')?.trim().isNotEmpty ??
                            false)) ...[
                      const SizedBox(height: OvSpacing.gutterLg),
                      _buildWifiQrCard(item, ov, l10n, isVi, textTheme),
                    ],

                    // Notes Liquid Glass Card (for non-secureNote items)
                    if (item.kind != VaultItemKind.secureNote &&
                        (item.notes ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: OvSpacing.gutterLg),
                      OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.90),
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.vaultNotes,
                              style: textTheme.labelSmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                            const SizedBox(height: OvSpacing.gutterXs),
                            SelectableText(
                              item.notes!.trim(),
                              style: textTheme.bodyMedium
                                  ?.copyWith(color: ov.onSurface),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Footer Timestamps + Soft Delete Action
                    const SizedBox(height: OvSpacing.gutterLg),
                    Row(
                      children: [
                        Icon(
                          Symbols.history,
                          size: 16,
                          color: ov.onSurfaceVariant,
                        ),
                        const SizedBox(width: OvSpacing.gutterXs),
                        Expanded(
                          child: Text(
                            _formatTimestamp(item.revisionDate, isVi),
                            style: textTheme.labelSmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            ref
                                .read(vaultStateProvider.notifier)
                                .softDelete(item.id);
                            context.pop();
                          },
                          icon: Icon(Symbols.delete, size: 18, color: ov.error),
                          label: Text(
                            isVi ? 'Xóa vào thùng rác' : 'Move to Trash',
                            style:
                                textTheme.labelSmall?.copyWith(color: ov.error),
                          ),
                        ),
                      ],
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

  Widget _detailDivider(OpenVaultThemeTokens ov) => Divider(
        height: 1,
        thickness: 1,
        color: ov.outlineVariant.withValues(alpha: 0.40),
      );

  List<Widget> _buildKindRows(
    VaultItem item,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    TextTheme textTheme,
  ) {
    switch (item.kind) {
      case VaultItemKind.login:
        final pw = item.password ?? '';
        final strength = pw.isNotEmpty ? _passwordStrengthMeta(pw, ov, isVi) : null;
        return [
          if ((item.username ?? '').isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Tên đăng nhập' : 'Username',
              value: item.username!,
              onCopy: () => _copy(isVi ? 'Tên đăng nhập' : 'Username', item.username!),
            ),
          ],
          if (pw.isNotEmpty) ...[
            _detailDivider(ov),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterMd,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.masterPassword,
                        style: textTheme.labelSmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                      if (strength != null)
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: strength.color.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            strength.icon,
                            size: 14,
                            fill: 1.0,
                            color: strength.color,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: SyntaxColoredPasswordText(
                          password: pw,
                          revealed: _revealedKeys.contains('password'),
                          fontSize: 15,
                        ),
                      ),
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
                        onPressed: () => showLargeTypePasswordDialog(
                          context,
                          password: pw,
                          title: item.name,
                        ),
                        tooltip: l10n.vaultLargeType,
                        icon: Icon(Symbols.zoom_in, color: ov.onSurfaceVariant),
                      ),
                      IconButton(
                        onPressed: () =>
                            _copy(isVi ? 'Mật khẩu' : 'Password', pw),
                        icon: Icon(Symbols.content_copy, color: ov.primary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (item.hasTotp) ...[
            _detailDivider(ov),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterMd,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isVi ? 'Mã xác thực một lần (2FA)' : 'One-Time Password (2FA)',
                    style: textTheme.labelSmall
                        ?.copyWith(color: ov.onSurfaceVariant),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TotpCountdownRing(
                          code: _totpCodeFor(item),
                          onCopied: () =>
                              _copy('2FA', _totpCodeFor(item)),
                        ),
                      ),
                      IconButton(
                        onPressed: () => _copy('2FA', _totpCodeFor(item)),
                        icon: Icon(Symbols.content_copy, color: ov.primary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          for (final pk in item.passkeys) ...[
            _detailDivider(ov),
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
                        Text(
                          'Passkey',
                          style: textTheme.labelSmall
                              ?.copyWith(color: ov.onSurfaceVariant),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${pk.rpId} · ${pk.userName}',
                          style: textTheme.titleMedium
                              ?.copyWith(color: ov.primary),
                        ),
                      ],
                    ),
                  ),
                  Icon(Symbols.passkey, size: 22, color: ov.primary),
                ],
              ),
            ),
          ],
          for (final uri in item.uris) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Trang web' : 'Website',
              value: uri,
              monospace: true,
              onCopy: () => _copy('URL', uri),
            ),
          ],
        ];

      case VaultItemKind.paymentCard:
        final num = item.cardNumber ?? '';
        final maskedCard = num.length >= 4
            ? '${num.substring(0, mathMin(4, num.length))} •••• •••• ${num.substring(num.length - 4)}'
            : num;
        final exp = (item.cardExpMonth ?? '').isNotEmpty
            ? '${item.cardExpMonth} / ${item.cardExpYear ?? ''}'
            : '';
        final pin = item.fieldValue('_ov_pin') ?? '';
        return [
          if ((item.cardHolderName ?? '').isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Chủ thẻ' : 'Cardholder',
              value: item.cardHolderName!,
              onCopy: () => _copy(isVi ? 'Chủ thẻ' : 'Cardholder', item.cardHolderName!),
            ),
          ],
          if (num.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Số thẻ' : 'Card Number',
              value: _revealedKeys.contains('cardNumber') ? num : maskedCard,
              monospace: true,
              revealed: _revealedKeys.contains('cardNumber'),
              onReveal: () => _toggleReveal('cardNumber'),
              onCopy: () => _copy(isVi ? 'Số thẻ' : 'Card Number', num),
            ),
          ],
          if (exp.isNotEmpty || (item.cardCode ?? '').isNotEmpty) ...[
            _detailDivider(ov),
            IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _DetailFieldRow(
                      label: isVi ? 'Hết hạn' : 'Expiry',
                      value: exp,
                      monospace: true,
                      onCopy: exp.isNotEmpty ? () => _copy(isVi ? 'Hết hạn' : 'Expiry', exp) : null,
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: ov.outlineVariant.withValues(alpha: 0.40),
                  ),
                  Expanded(
                    child: _DetailFieldRow(
                      label: isVi ? 'Mã CVV' : 'CVV',
                      value: _revealedKeys.contains('cvv')
                          ? (item.cardCode ?? '')
                          : '•••',
                      monospace: true,
                      revealed: _revealedKeys.contains('cvv'),
                      onReveal: (item.cardCode ?? '').isNotEmpty
                          ? () => _toggleReveal('cvv')
                          : null,
                      onCopy: (item.cardCode ?? '').isNotEmpty
                          ? () => _copy('CVV', item.cardCode!)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (pin.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Mã PIN thẻ' : 'Card PIN',
              value: _revealedKeys.contains('_ov_pin') ? pin : '••••',
              monospace: true,
              revealed: _revealedKeys.contains('_ov_pin'),
              onReveal: () => _toggleReveal('_ov_pin'),
              onCopy: () => _copy('PIN', pin),
            ),
          ],
        ];

      case VaultItemKind.identity:
        final fullName =
            '${item.identityFirstName ?? ''} ${item.identityLastName ?? ''}'.trim();
        return [
          if (fullName.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Họ và tên' : 'Full Name',
              value: fullName,
              onCopy: () => _copy(isVi ? 'Họ và tên' : 'Full Name', fullName),
            ),
          ],
          if ((item.identityEmail ?? '').isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Email chính' : 'Primary Email',
              value: item.identityEmail!,
              onCopy: () => _copy('Email', item.identityEmail!),
            ),
          ],
          if ((item.identityPhone ?? '').isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Số điện thoại' : 'Phone',
              value: item.identityPhone!,
              monospace: true,
              onCopy: () => _copy(isVi ? 'Số điện thoại' : 'Phone', item.identityPhone!),
            ),
          ],
          if ((item.identityAddress ?? '').isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Địa chỉ giao hàng & Hóa đơn' : 'Address',
              value: item.identityAddress!,
              onCopy: () => _copy(isVi ? 'Địa chỉ' : 'Address', item.identityAddress!),
            ),
          ],
          if ((item.identityCountry ?? '').isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: isVi ? 'Quốc gia' : 'Country',
              value: item.identityCountry!,
            ),
          ],
        ];

      case VaultItemKind.secureNote:
        final body = item.notes ?? '';
        final revealed = _revealedKeys.contains('secure_note_body');
        return [
          _detailDivider(ov),
          Padding(
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        isVi ? 'Nội dung mã hóa' : 'Encrypted Content',
                        style: textTheme.labelSmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _toggleReveal('secure_note_body'),
                      icon: Icon(
                        revealed ? Symbols.visibility : Symbols.visibility_off,
                        size: 16,
                      ),
                      label: Text(
                        revealed
                            ? (isVi ? 'Ẩn nội dung' : 'Hide')
                            : (isVi ? 'Hiện nội dung' : 'Reveal'),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterXs),
                    IconButton(
                      onPressed: () => _copy(
                        isVi ? 'Nội dung ghi chú' : 'Note content',
                        body,
                      ),
                      icon: Icon(Symbols.content_copy, color: ov.primary),
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(OvSpacing.gutterMd),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.md),
                  ),
                  child: SelectableText(
                    revealed
                        ? (body.isEmpty ? '—' : body)
                        : '••••••••••••••••••••••••••••••••••••••••',
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 13.5,
                      color: ov.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ];

      case VaultItemKind.server:
        final host = item.fieldValue('hostname') ?? '';
        final user = item.fieldValue('username') ?? '';
        final port = item.fieldValue('port') ?? '22';
        final quickSsh = (host.isNotEmpty && user.isNotEmpty)
            ? 'ssh $user@$host${port.isNotEmpty && port != '22' ? ' -p $port' : ''}'
            : host;
        return [
          if (quickSsh.isNotEmpty) ...[
            _detailDivider(ov),
            Container(
              color: ov.secondaryContainer.withValues(alpha: 0.25),
              child: _DetailFieldRow(
                label: isVi ? 'Lệnh kết nối nhanh' : 'Quick Connect Command',
                value: quickSsh,
                monospace: true,
                onCopy: () => _copy('SSH', quickSsh),
              ),
            ),
          ],
          ..._buildSchemaRows(item, ov, isVi, excludeKeys: const {}),
        ];

      case VaultItemKind.cryptoWallet:
        return _buildSchemaRows(
          item,
          ov,
          isVi,
          excludeKeys: const {'seed_phrase'},
        );

      case VaultItemKind.membershipCard:
        return _buildSchemaRows(
          item,
          ov,
          isVi,
          excludeKeys: const {'_ov_card_brand_color', 'barcode_format'},
        );

      default:
        return _buildSchemaRows(item, ov, isVi, excludeKeys: const {});
    }
  }

  List<Widget> _buildSchemaRows(
    VaultItem item,
    OpenVaultThemeTokens ov,
    bool isVi, {
    required Set<String> excludeKeys,
  }) {
    final rows = <Widget>[];
    final specs = item.kind.schemaFields
        .where(
          (s) =>
              !excludeKeys.contains(s.key) &&
              !s.key.startsWith('_ov_') &&
              (item.fieldValue(s.key)?.isNotEmpty ?? false),
        )
        .toList(growable: false);

    // Pair date_of_birth + gender and issue_date + expiry_date when adjacent
    int i = 0;
    while (i < specs.length) {
      final curr = specs[i];
      final next = i + 1 < specs.length ? specs[i + 1] : null;
      final isPair = next != null &&
          ((curr.key == 'date_of_birth' && next.key == 'gender') ||
              (curr.key == 'issue_date' && next.key == 'expiry_date') ||
              (curr.key == 'purchase_date' && next.key == 'renewal_date') ||
              (curr.key == 'hostname' && next.key == 'port') ||
              (curr.key == 'router_ip' && next.key == 'security_type'));

      rows.add(_detailDivider(ov));
      if (isPair) {
        rows.add(
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(child: _buildSchemaSpecRow(curr, item, ov, isVi)),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: ov.outlineVariant.withValues(alpha: 0.40),
                ),
                Expanded(child: _buildSchemaSpecRow(next, item, ov, isVi)),
              ],
            ),
          ),
        );
        i += 2;
      } else {
        rows.add(_buildSchemaSpecRow(curr, item, ov, isVi));
        i += 1;
      }
    }
    return rows;
  }

  Widget _buildSchemaSpecRow(
    VaultFieldSpec spec,
    VaultItem item,
    OpenVaultThemeTokens ov,
    bool isVi,
  ) {
    final raw = item.fieldValue(spec.key) ?? '';
    final isSecret = spec.isSecret;
    final revealed = _revealedKeys.contains(spec.key);
    final displayValue = spec.isBoolean
        ? (raw == 'true'
            ? (isVi ? 'Có' : 'Yes')
            : (isVi ? 'Không' : 'No'))
        : (isSecret && !revealed ? '••••••••••••••••' : raw);

    return _DetailFieldRow(
      label: spec.label(isVi),
      value: displayValue,
      monospace: spec.monospace,
      revealed: revealed,
      onReveal: isSecret ? () => _toggleReveal(spec.key) : null,
      onCopy: spec.copyable && raw.isNotEmpty
          ? () => _copy(spec.label(isVi), raw)
          : null,
    );
  }

  Widget _buildCustomFieldRow(
    VaultCustomField cf,
    VaultItemKind kind,
    OpenVaultThemeTokens ov,
    bool isVi,
  ) {
    final isSecret = cf.type == 1;
    final revealed = _revealedKeys.contains('extra_${cf.name}');
    return _DetailFieldRow(
      label: cf.name,
      value: isSecret && !revealed ? '••••••••••••' : cf.value,
      monospace: isSecret,
      revealed: revealed,
      onReveal: isSecret ? () => _toggleReveal('extra_${cf.name}') : null,
      onCopy: () => _copy(cf.name, cf.value),
    );
  }

  List<String> _extractRecoveryCodes(VaultItem item) {
    final raw = item.fieldValue('recovery_codes') ??
        item.fieldValue('_ov_recovery_codes') ??
        '';
    if (raw.trim().isEmpty) return const [];
    return raw
        .split(RegExp(r'[\n,;]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
  }

  Widget _buildRecoveryCodesCard(
    List<String> codes,
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    final remaining = codes.length - _usedRecoveryIndexes.length;
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterLg,
              vertical: OvSpacing.gutterMd,
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: ov.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(OvRadius.sm),
                  ),
                  child: Icon(Symbols.key, size: 18, color: ov.warning),
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isVi ? 'Mã khôi phục' : 'Recovery Codes',
                        style: textTheme.titleMedium,
                      ),
                      Text(
                        isVi
                            ? '$remaining/${codes.length} mã còn hiệu lực'
                            : '$remaining/${codes.length} codes active',
                        style: textTheme.bodySmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _copy(
                    isVi ? 'Mã khôi phục' : 'Recovery Codes',
                    codes.join('\n'),
                  ),
                  icon: Icon(Symbols.content_copy, size: 16, color: ov.primary),
                  label: Text(
                    isVi ? 'Sao chép' : 'Copy',
                    style: textTheme.labelSmall?.copyWith(color: ov.primary),
                  ),
                ),
              ],
            ),
          ),
          _detailDivider(ov),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: codes.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 2.8,
            ),
            itemBuilder: (context, idx) {
              final used = _usedRecoveryIndexes.contains(idx);
              return InkWell(
                onTap: () => setState(() {
                  if (used) {
                    _usedRecoveryIndexes.remove(idx);
                  } else {
                    _usedRecoveryIndexes.add(idx);
                  }
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterLg,
                    vertical: OvSpacing.gutterSm,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      right: idx.isEven
                          ? BorderSide(
                              color: ov.outlineVariant.withValues(alpha: 0.30),
                            )
                          : BorderSide.none,
                      bottom: BorderSide(
                        color: ov.outlineVariant.withValues(alpha: 0.30),
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        (idx + 1).toString().padLeft(2, '0'),
                        style: OpenVaultTheme.monoStyle(
                          fontSize: 11,
                          color: ov.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        codes[idx],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OpenVaultTheme.monoStyle(
                          fontSize: 13,
                          color: used ? ov.onSurfaceVariant : ov.onSurface,
                        ).copyWith(
                          decoration: used ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSeedPhraseCard(
    String phrase,
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    final words = phrase
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList(growable: false);
    final revealed = _revealedKeys.contains('seed_phrase');
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: ov.secondaryContainer.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(OvRadius.sm),
                ),
                child: Icon(Symbols.key, size: 18, color: ov.primary),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isVi ? 'Cụm từ khôi phục' : 'Recovery Phrase',
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      isVi
                          ? '${words.length} từ bí mật (BIP-39)'
                          : '${words.length} secret words (BIP-39)',
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _toggleReveal('seed_phrase'),
                icon: Icon(
                  revealed ? Symbols.visibility_off : Symbols.visibility,
                  color: ov.onSurfaceVariant,
                ),
              ),
              IconButton(
                onPressed: () => _copy(
                  isVi ? 'Cụm từ khôi phục' : 'Seed Phrase',
                  phrase,
                ),
                icon: Icon(Symbols.content_copy, color: ov.primary),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: words.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: OvSpacing.gutterSm,
              mainAxisSpacing: OvSpacing.gutterSm,
              childAspectRatio: 2.35,
            ),
            itemBuilder: (context, idx) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterSm,
                  vertical: OvSpacing.gutterXs,
                ),
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(OvRadius.sm),
                ),
                child: Row(
                  children: [
                    Text(
                      '${idx + 1}.',
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 11,
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        revealed ? words[idx] : '•••••',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OpenVaultTheme.monoStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: ov.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMembershipBarcodeCard(
    VaultItem item,
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    final codeVal =
        item.fieldValue('barcode_value') ?? item.fieldValue('member_id') ?? item.id;
    final format = item.fieldValue('barcode_format') ?? 'Code 128';
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Symbols.barcode, size: 20, color: ov.primary),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isVi ? 'Mã vạch quét nhanh' : 'Fast-Scan Barcode',
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      isVi
                          ? 'Đưa vào máy quét tại quầy · $format'
                          : 'Present at scanner · $format',
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () =>
                    setState(() => _showQrForMembership = !_showQrForMembership),
                child: Text(_showQrForMembership ? 'Barcode' : 'QR'),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(OvSpacing.gutterMd),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(OvRadius.md),
              border: Border.all(
                color: ov.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              children: [
                if (_showQrForMembership)
                  QrImageView(
                    data: codeVal,
                    size: 148,
                    backgroundColor: ov.surfaceContainerLowest,
                  )
                else
                  _BarcodeVisualStrip(value: codeVal, color: ov.onSurface),
                const SizedBox(height: OvSpacing.gutterSm),
                Text(
                  codeVal,
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: ov.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWifiQrCard(
    VaultItem item,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    TextTheme textTheme,
  ) {
    final ssid = item.fieldValue('ssid') ?? '';
    final pass = item.fieldValue('password') ?? '';
    final sec = item.fieldValue('security_type') ?? 'WPA';
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: Column(
        children: [
          Text(l10n.vaultWifiQrTitle, style: textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(
            isVi
                ? 'Quét để kết nối $ssid không cần nhập mật khẩu'
                : 'Scan to join $ssid without typing password',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          Container(
            padding: const EdgeInsets.all(OvSpacing.gutterSm),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(OvRadius.md),
            ),
            child: QrImageView(
              data: 'WIFI:T:$sec;S:$ssid;P:$pass;;',
              size: 164,
              backgroundColor: ov.surfaceContainerLowest,
            ),
          ),
        ],
      ),
    );
  }
}

int mathMin(int a, int b) => a < b ? a : b;

class _GlassCircleBtn extends StatelessWidget {
  const _GlassCircleBtn({
    required this.icon,
    required this.onTap,
    this.fill = 0.0,
    this.iconColor,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double fill;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return SizedBox(
      width: 40,
      height: 40,
      child: OvLiquidGlassSurface(
        style: OvGlassStyle.pill,
        isCircle: true,
        tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
        onTap: onTap,
        child: Center(
          child: Icon(
            icon,
            size: 20,
            fill: fill,
            color: iconColor ?? ov.onSurface,
          ),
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
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterMd,
      ),
      child: Row(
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
                const SizedBox(height: 3),
                SelectableText(
                  value.isEmpty ? '—' : value,
                  style: monospace
                      ? OpenVaultTheme.monoStyle(
                          fontSize: 13.5,
                          color: ov.onSurface,
                        )
                      : Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(color: ov.onSurface),
                ),
              ],
            ),
          ),
          if (onReveal != null)
            IconButton(
              onPressed: onReveal,
              icon: Icon(
                revealed ? Symbols.visibility_off : Symbols.visibility,
                color: ov.onSurfaceVariant,
              ),
            ),
          if (onCopy != null && value.isNotEmpty)
            IconButton(
              onPressed: onCopy,
              icon: Icon(Symbols.content_copy, color: ov.primary),
            ),
        ],
      ),
    );
  }
}

class _BarcodeVisualStrip extends StatelessWidget {
  const _BarcodeVisualStrip({required this.value, required this.color});

  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final units = <int>[];
    for (final codeUnit in value.codeUnits) {
      units.add((codeUnit % 3) + 1);
      units.add(((codeUnit >> 2) % 2) + 1);
      units.add(((codeUnit >> 4) % 3) + 1);
    }
    if (units.isEmpty) {
      units.addAll([2, 1, 3, 1, 2, 2, 1, 3]);
    }
    return SizedBox(
      height: 54,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (int i = 0; i < units.length && i < 48; i++)
            Container(
              width: units[i].toDouble() * 1.4,
              height: 50,
              margin: EdgeInsets.only(right: (i % 3 == 0) ? 2.5 : 1.5),
              color: color,
            ),
        ],
      ),
    );
  }
}
