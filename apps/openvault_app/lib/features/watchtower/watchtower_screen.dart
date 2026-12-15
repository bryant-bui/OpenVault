import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../core/widgets/syntax_password_text.dart';
import '../../l10n/app_localizations.dart';
import '../items/item_detail_screen.dart' show parseLaunchableHttpUri;
import '../items/item_shared_widgets.dart';

/// 019 | Watchtower Opt A — Hành Động Ngay & Danh Sách (Light)
class WatchtowerScreen extends ConsumerWidget {
  const WatchtowerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final vault = ref.watch(vaultStateProvider);
    final summary = ref.read(vaultStateProvider.notifier).computeWatchtower();
    final score1000 = summary.score * 10;
    final safeCount = (summary.totalLogins - summary.findings.length)
        .clamp(0, summary.totalLogins);
    final statusColor = summary.score >= 80
        ? ov.success
        : (summary.score >= 55 ? ov.warning : ov.error);

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Stitch Header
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
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/home'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.watchtower,
                            style: textTheme.headlineMedium
                                ?.copyWith(color: ov.onSurface),
                          ),
                          Text(
                            isVi
                                ? 'Quét gần nhất: Vừa xong'
                                : 'Last audit: Just now',
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.pill,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.85),
                      onTap: () {
                        ref.invalidate(vaultStateProvider);
                      },
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterMd,
                        vertical: OvSpacing.gutterSm,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Symbols.refresh, size: 16, color: ov.primary),
                          const SizedBox(width: 4),
                          Text(
                            isVi ? 'Quét lại' : 'Rescan',
                            style: textTheme.labelSmall
                                ?.copyWith(color: ov.primary),
                          ),
                        ],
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
                    // Hero Health Score Card (850 / 1000)
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.92),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isVi
                                    ? 'Sức khỏe kho lưu trữ'
                                    : 'Vault Health Score',
                                style: textTheme.titleMedium,
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OvSpacing.gutterSm,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.14),
                                  borderRadius:
                                      BorderRadius.circular(OvRadius.full),
                                ),
                                child: Text(
                                  '${summary.score}% ${summary.score >= 80 ? (isVi ? 'Mạnh' : 'Strong') : (isVi ? 'Cần sửa' : 'Needs fix')}',
                                  style: textTheme.labelSmall
                                      ?.copyWith(color: statusColor),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '$score1000',
                                style: textTheme.displaySmall?.copyWith(
                                  color: ov.primary,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '/ 1000',
                                style: textTheme.titleMedium
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            child: LinearProgressIndicator(
                              value: (summary.score / 100).clamp(0.0, 1.0),
                              minHeight: 8,
                              color: ov.primaryContainer,
                              backgroundColor: ov.surfaceContainerHigh,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            isVi
                                ? '$safeCount an toàn · ${summary.findings.length} cần sửa'
                                : '$safeCount safe · ${summary.findings.length} need attention',
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterLg),

                    // Actionable Findings Section
                    Padding(
                      padding: const EdgeInsets.only(
                        left: OvSpacing.gutterXs,
                        bottom: OvSpacing.gutterSm,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isVi ? 'Cần xử lý ngay' : 'Needs action now',
                            style: textTheme.titleMedium,
                          ),
                          Text(
                            isVi
                                ? '${summary.findings.length} mục'
                                : '${summary.findings.length} items',
                            style: textTheme.labelSmall
                                ?.copyWith(color: ov.primary),
                          ),
                        ],
                      ),
                    ),

                    if (summary.findings.isEmpty)
                      OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.90),
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        child: Row(
                          children: [
                            Icon(Symbols.verified, color: ov.success),
                            const SizedBox(width: OvSpacing.gutterMd),
                            Expanded(child: Text(l10n.watchtowerAllClear)),
                          ],
                        ),
                      )
                    else
                      OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.90),
                        child: Column(
                          children: [
                            for (int i = 0; i < summary.findings.length; i++) ...[
                              if (i > 0) itemHairlineDivider(ov),
                              _buildFindingRow(
                                context,
                                summary.findings[i],
                                ov,
                                l10n,
                                isVi,
                                textTheme,
                              ),
                            ],
                          ],
                        ),
                      ),

                    const SizedBox(height: OvSpacing.gutterLg),

                    // Comprehensive Audit Section
                    Padding(
                      padding: const EdgeInsets.only(
                        left: OvSpacing.gutterXs,
                        bottom: OvSpacing.gutterSm,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isVi ? 'Kiểm tra toàn diện' : 'Comprehensive audit',
                            style: textTheme.titleMedium,
                          ),
                          Text(
                            '${vault.activeItems.length} ${isVi ? 'mục' : 'items'}',
                            style: textTheme.labelSmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.90),
                      child: Column(
                        children: [
                          _AuditCategoryRow(
                            icon: Symbols.verified_user,
                            iconColor: summary.breachedCount > 0
                                ? ov.error
                                : ov.success,
                            title: isVi
                                ? 'Rò rỉ dữ liệu (Breach)'
                                : 'Data Breaches (HIBP)',
                            countLabel: isVi
                                ? '${summary.breachedCount} lộ lọt'
                                : '${summary.breachedCount} breached',
                            countColor: summary.breachedCount > 0
                                ? ov.error
                                : ov.success,
                          ),
                          itemHairlineDivider(ov),
                          _AuditCategoryRow(
                            icon: Symbols.password,
                            iconColor: summary.weakCount > 0
                                ? ov.error
                                : ov.success,
                            title: l10n.watchtowerWeak,
                            countLabel: '${summary.weakCount}',
                            countColor: summary.weakCount > 0
                                ? ov.error
                                : ov.success,
                          ),
                          itemHairlineDivider(ov),
                          _AuditCategoryRow(
                            icon: Symbols.content_copy,
                            iconColor: summary.reusedCount > 0
                                ? ov.warning
                                : ov.success,
                            title: l10n.watchtowerReused,
                            countLabel: isVi
                                ? '${summary.reusedCount} trùng lặp'
                                : '${summary.reusedCount} reused',
                            countColor: summary.reusedCount > 0
                                ? ov.warning
                                : ov.success,
                          ),
                          itemHairlineDivider(ov),
                          _AuditCategoryRow(
                            icon: Symbols.passkey,
                            iconColor: ov.primary,
                            title: isVi
                                ? 'Hỗ trợ nâng cấp Passkey'
                                : 'Passkey Upgrade Available',
                            countLabel: isVi
                                ? '${summary.missingPasskeyCount} khả dụng'
                                : '${summary.missingPasskeyCount} available',
                            countColor: ov.primary,
                          ),
                        ],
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

  Widget _buildFindingRow(
    BuildContext context,
    WatchtowerFinding finding,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    TextTheme textTheme,
  ) {
    final isTotp = finding.kind == WatchtowerIssueKind.missingTotp;
    final subtitle = switch (finding.kind) {
      WatchtowerIssueKind.weakPassword =>
        isVi ? 'Mật khẩu yếu · dễ đoán' : 'Weak password · easy to guess',
      WatchtowerIssueKind.reusedPassword => isVi
          ? 'Dùng trùng với ${finding.reusedCount} tài khoản'
          : 'Reused across ${finding.reusedCount} accounts',
      WatchtowerIssueKind.breachedPassword =>
        isVi ? 'Xuất hiện trong rò rỉ dữ liệu' : 'Found in data breach',
      WatchtowerIssueKind.missingTotp =>
        isVi ? 'Chưa bật xác thực 2FA' : '2FA not enabled yet',
      WatchtowerIssueKind.missingPasskey => 'Passkey',
      WatchtowerIssueKind.phishingRisk => 'Phishing',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterMd,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: (isTotp ? ov.primary : ov.error).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(OvRadius.md),
            ),
            child: Icon(
              isTotp ? Symbols.phonelink_lock : Symbols.password,
              size: 20,
              color: isTotp ? ov.primary : ov.error,
            ),
          ),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  finding.itemName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall,
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: OvSpacing.gutterSm),
          FilledButton.tonal(
            onPressed: () {
              if (isTotp) {
                context.push('/totp/scan');
              } else {
                context.push('/watchtower/remediate/${finding.itemId}');
              }
            },
            child: Text(
              isTotp ? (isVi ? 'Bật 2FA' : 'Enable 2FA') : l10n.watchtowerFixNow,
            ),
          ),
        ],
      ),
    );
  }
}

class _AuditCategoryRow extends StatelessWidget {
  const _AuditCategoryRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.countLabel,
    required this.countColor,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String countLabel;
  final Color countColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterMd,
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(child: Text(title, style: textTheme.titleSmall)),
          Text(
            countLabel,
            style: textTheme.labelSmall?.copyWith(color: countColor),
          ),
        ],
      ),
    );
  }
}

/// 134 | Watchtower · Xử Lý Cảnh Báo (Light)
class WatchtowerRemediateScreen extends ConsumerStatefulWidget {
  const WatchtowerRemediateScreen({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<WatchtowerRemediateScreen> createState() =>
      _WatchtowerRemediateScreenState();
}

class _WatchtowerRemediateScreenState
    extends ConsumerState<WatchtowerRemediateScreen> {
  bool _revealCurrent = false;
  late String _suggestedPassword;

  @override
  void initState() {
    super.initState();
    _suggestedPassword = _generateStrong16();
  }

  String _generateStrong16() {
    try {
      return RustCryptoBridge.instance.generateRandomPassword(length: 16);
    } catch (_) {
      return 'x9K#mP4!vQ7zR2@w';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final item = ref.watch(
      vaultStateProvider.select(
        (s) => s.items.where((i) => i.id == widget.itemId).firstOrNull,
      ),
    );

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
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/watchtower'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Text(
                      isVi ? 'Xử lý cảnh báo' : 'Resolve Alert',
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

    final launchUri = item.uris.isNotEmpty
        ? parseLaunchableHttpUri(item.uris.first)
        : null;

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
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
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/watchtower'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        isVi ? 'Xử lý cảnh báo' : 'Resolve Alert',
                        style: textTheme.headlineMedium
                            ?.copyWith(color: ov.onSurface),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterSm,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: ov.error.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Text(
                        isVi ? 'Nguy cơ cao' : 'High Risk',
                        style:
                            textTheme.labelSmall?.copyWith(color: ov.error),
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
                    // Alert Overview Card
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.90),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              BrandAvatar(
                                title: item.name,
                                customIconBase64: item.ovIcon,
                                fallbackIcon: Symbols.gpp_bad,
                                size: 44,
                              ),
                              const SizedBox(width: OvSpacing.gutterMd),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.name, style: textTheme.titleMedium),
                                    if ((item.username ?? '').isNotEmpty)
                                      Text(
                                        item.username!,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: ov.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Icon(Symbols.gpp_bad, color: ov.error),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Text(
                            isVi
                                ? 'Mật khẩu hiện tại yếu hoặc đang dùng trùng. Hãy đổi sang mật khẩu mạnh mới và cập nhật vào kho.'
                                : 'This password is weak or reused. Switch to a strong password and save it to your vault.',
                            style: textTheme.bodyMedium
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterMd),

                    // Current Password Card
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
                            isVi ? 'Mật khẩu hiện tại' : 'Current password',
                            style: textTheme.labelSmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: SyntaxColoredPasswordText(
                                  password: item.password ?? '',
                                  revealed: _revealCurrent,
                                ),
                              ),
                              IconButton(
                                onPressed: () => setState(
                                  () => _revealCurrent = !_revealCurrent,
                                ),
                                icon: Icon(
                                  _revealCurrent
                                      ? Symbols.visibility_off
                                      : Symbols.visibility,
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterMd),

                    // Suggested Strong 16-char Password Card
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.94),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isVi
                                    ? 'Mật khẩu mạnh đề xuất'
                                    : 'Suggested strong password',
                                style: textTheme.labelSmall
                                    ?.copyWith(color: ov.primary),
                              ),
                              Text(
                                isVi ? '16 ký tự' : '16 chars',
                                style: textTheme.labelSmall
                                    ?.copyWith(color: ov.success),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: SyntaxColoredPasswordText(
                                  password: _suggestedPassword,
                                  revealed: true,
                                  fontSize: 16,
                                ),
                              ),
                              IconButton(
                                onPressed: () => setState(
                                  () => _suggestedPassword = _generateStrong16(),
                                ),
                                icon: Icon(Symbols.refresh, color: ov.primary),
                              ),
                              IconButton(
                                onPressed: () {
                                  ref
                                      .read(clipboardCountdownProvider.notifier)
                                      .copySensitive(
                                        label: item.name,
                                        value: _suggestedPassword,
                                      );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(l10n.copied)),
                                  );
                                },
                                icon: Icon(
                                  Symbols.content_copy,
                                  color: ov.primary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterLg),

                    if (launchUri != null) ...[
                      OutlinedButton.icon(
                        onPressed: () => launchUrl(
                          launchUri,
                          mode: LaunchMode.externalApplication,
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          shape: const StadiumBorder(),
                        ),
                        icon: const Icon(Symbols.open_in_new),
                        label: Text(
                          isVi
                              ? 'Mở ${item.name} để đổi mật khẩu'
                              : 'Open ${item.name} to change password',
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                    ],

                    FilledButton.icon(
                      onPressed: () {
                        ref.read(vaultStateProvider.notifier).upsertItem(
                              item.copyWith(password: _suggestedPassword),
                            );
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/watchtower');
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: ov.primaryContainer,
                        foregroundColor: ov.onPrimary,
                        minimumSize: const Size.fromHeight(50),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Symbols.check_circle),
                      label: Text(
                        isVi
                            ? 'Đánh dấu đã cập nhật'
                            : 'Mark as updated',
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
}
