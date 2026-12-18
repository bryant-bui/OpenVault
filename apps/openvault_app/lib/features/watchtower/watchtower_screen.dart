import 'dart:math';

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
import '../../core/widgets/ov_animations.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../items/item_detail_screen.dart' show parseLaunchableHttpUri;
import '../items/item_shared_widgets.dart';

// Stitch 018 + 133, redrawn 1:1 within Bùi's 17/12 constraints:
// white flat cards/buttons, no grey borders, no gradient fills,
// background token #F4F5F7 (ov.background), static dot-wave stays.
// Honest data only: no invented trend history, delta, or counts —
// the arc plots real per-category health, unscanned remote
// categories draw no segment, and an empty vault shows a no-data
// state instead of a score. The score is an uncapped points total
// (100 per healthy login, summed), never a fixed /1000 scale.

/// Flat white Stitch card: radius 24, soft indigo shadow
/// (0 14px 32px -12px rgba(27,43,104,.14)), no border, no gradient.
class _WtCard extends StatelessWidget {
  const _WtCard({required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final radius = BorderRadius.circular(OvRadius.xl);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: ov.secondary.withValues(alpha: 0.14),
            blurRadius: 32,
            spreadRadius: -12,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Material(
        color: ov.surfaceContainerLowest,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Small flat pill (Stitch status / action pills), subtle hover.
class _WtPill extends StatelessWidget {
  const _WtPill({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.onTap,
    this.horizontalPadding = OvSpacing.gutterMd,
    this.verticalPadding = OvSpacing.gutterXs,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback? onTap;
  final double horizontalPadding;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final radius = BorderRadius.circular(OvRadius.full);
    final content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      child: Text(
        label,
        maxLines: 1,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: foreground),
      ),
    );
    if (onTap == null) {
      return DecoratedBox(
        decoration: BoxDecoration(color: background, borderRadius: radius),
        child: content,
      );
    }
    return OvPressable(
      pressedScale: 0.94,
      child: Material(
        color: background,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          hoverColor: ov.primaryContainer.withValues(alpha: 0.08),
          splashColor: ov.primaryContainer.withValues(alpha: 0.12),
          onTap: onTap,
          child: content,
        ),
      ),
    );
  }
}

/// 018 | Watchtower Opt A — Immediate Actions List (Light)
class WatchtowerScreen extends ConsumerStatefulWidget {
  const WatchtowerScreen({super.key, this.initialFilter});
  final String? initialFilter;

  @override
  ConsumerState<WatchtowerScreen> createState() => _WatchtowerScreenState();
}

class _WatchtowerScreenState extends ConsumerState<WatchtowerScreen> {
  bool _scanning = false;
  int _chartSelected = 0;
  bool _chartTouched = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final repo = ref.read(vaultStateProvider.notifier);
      await repo.loadWatchtowerScanState();
      if (!mounted) return;
      setState(() {});
      // No auto-scan on open (Bùi 18/12): scans run only from the
      // weekly Sunday schedule or the manual Rescan button. A due
      // flag never triggers a scan just by opening this page.
    });
  }

  Future<void> _rescan({bool silent = false}) async {
    final l10n = context.l10n;
    if (_scanning) return;
    setState(() => _scanning = true);
    final messenger = ScaffoldMessenger.of(context);
    final res = await ref
        .read(vaultStateProvider.notifier)
        .scanWatchtowerRemote();
    if (!mounted) return;
    setState(() => _scanning = false);
    if (!res.ok) {
      if (!silent) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(res.error ?? 'Watchtower remote scan failed'),
            duration: const Duration(seconds: 10),
          ),
        );
      }
      return;
    }
    setState(() {});
    if (!res.ranRemote && !silent) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.watchtowerLocalScanOnlyHIBPNotChecked)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    ref.watch(vaultStateProvider);
    final summary = ref.read(vaultStateProvider.notifier).computeWatchtower();
    // Per-filter routing from Home (weak / reused) — unchanged.
    final filteredFindings = switch (widget.initialFilter) {
      'reused' =>
        summary.findings
            .where((f) => f.kind == WatchtowerIssueKind.reusedPassword)
            .toList(),
      'weak' =>
        summary.findings
            .where((f) => f.kind == WatchtowerIssueKind.weakPassword)
            .toList(),
      // Passkey upgrades are opportunities, not urgent actions:
      // they live in the comprehensive section + its sheet only.
      _ =>
        summary.findings
            .where((f) => f.kind != WatchtowerIssueKind.missingPasskey)
            .toList(),
    };
    // Header counts every issue across all six categories (an
    // account with two issues counts twice), matching the rows
    // below: e.g. 2 reused + 1 missing 2FA + 9 passkey = 12.
    final totalIssues =
        summary.phishingCount +
        summary.breachedCount +
        summary.weakCount +
        summary.reusedCount +
        summary.missingTotpCount +
        summary.missingPasskeyCount;
    final hasLogins = summary.totalLogins > 0;
    final repo = ref.read(vaultStateProvider.notifier);
    final scanned = repo.watchtowerRemoteScanned;
    final phishingScanned = repo.watchtowerPhishingScanned;
    final lastAuditAt = repo.watchtowerLastScanAt;
    final auditLabel = lastAuditAt == null
        ? (context.l10n.watchtowerLastAuditNotScannedYet)
        : (context.l10n.watchtowerLastAudit(
            lastAuditAt.hour.toString().padLeft(2, '0'),
            lastAuditAt.minute.toString().padLeft(2, '0'),
          ));

    return Scaffold(
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Stitch header: royal shield orb + title/subtitle + rescan pill.
              // The orb doubles as the back affordance (this screen is
              // pushed from Home's weak/reused alerts).
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: context.l10n.watchtowerBack,
                      child: OvPressable(
                        pressedScale: 0.9,
                        child: Material(
                          color: ov.royalBlue,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            hoverColor: ov.onPrimary.withValues(alpha: 0.12),
                            onTap: () => context.canPop()
                                ? context.pop()
                                : context.go('/home'),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Icon(
                                Symbols.shield,
                                size: 20,
                                fill: 1,
                                color: ov.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.watchtower,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.headlineMedium?.copyWith(
                              color: ov.onSurface,
                            ),
                          ),
                          Text(
                            auditLabel,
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
                    // White flat rescan pill (Stitch: px-12 py-8).
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        boxShadow: [
                          BoxShadow(
                            color: ov.secondary.withValues(alpha: 0.14),
                            blurRadius: 32,
                            spreadRadius: -12,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: OvPressable(
                        enabled: !_scanning,
                        pressedScale: 0.94,
                        child: Material(
                          color: ov.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            hoverColor: ov.primaryContainer.withValues(
                              alpha: 0.08,
                            ),
                            onTap: _scanning
                                ? null
                                : () {
                                    ovHapticSelection();
                                    _rescan();
                                  },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterMd,
                                vertical: OvSpacing.gutterSm,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  OvSwitcher(
                                    child: _scanning
                                        ? SizedBox(
                                            key: const ValueKey('scanning'),
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: ov.primary,
                                            ),
                                          )
                                        : Icon(
                                            Symbols.refresh,
                                            key: const ValueKey('idle'),
                                            size: 16,
                                            color: ov.primary,
                                          ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  Text(
                                    context.l10n.watchtowerRescan,
                                    style: textTheme.labelSmall?.copyWith(
                                      color: ov.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: RefreshIndicator(
                  color: ov.primary,
                  onRefresh: () => _rescan(),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      OvSpacing.pageMargin,
                      0,
                      OvSpacing.pageMargin,
                      128, // Stitch pb-32, clears the floating dock.
                    ),
                    children: [
                      OvEntrance(
                        index: 0,
                        child: _buildHeroCard(
                          ov: ov,
                          textTheme: textTheme,
                          summary: summary,
                          scanned: scanned,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),

                      // Cần xử lý ngay
                      OvEntrance(
                        index: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterXs,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    context.l10n.watchtowerNeedsActionNow,
                                    style: textTheme.titleMedium,
                                  ),
                                  _WtPill(
                                    label: context.l10n.watchtowerItems(
                                      filteredFindings.length,
                                    ),
                                    background: filteredFindings.isEmpty
                                        ? ov.surfaceContainerLow
                                        : ov.errorContainer,
                                    foreground: filteredFindings.isEmpty
                                        ? ov.onSurfaceVariant
                                        : ov.onErrorContainer,
                                    horizontalPadding: OvSpacing.gutterSm,
                                    verticalPadding: 2,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            if (filteredFindings.isEmpty)
                              _WtCard(
                                padding: const EdgeInsets.all(
                                  OvSpacing.gutterLg,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      hasLogins
                                          ? Symbols.verified
                                          : Symbols.shield_lock,
                                      size: 20,
                                      fill: 1,
                                      color: hasLogins
                                          ? ov.success
                                          : ov.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: OvSpacing.gutterMd),
                                    Expanded(
                                      child: Text(
                                        hasLogins
                                            ? l10n.watchtowerAllClear
                                            : (context
                                                  .l10n
                                                  .watchtowerNoLoginsToCheckYet),
                                        style: textTheme.bodyMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              _WtCard(
                                child: Column(
                                  children: [
                                    for (
                                      int i = 0;
                                      i < filteredFindings.length;
                                      i++
                                    ) ...[
                                      if (i > 0) itemHairlineDivider(ov),
                                      _buildFindingRow(
                                        context,
                                        filteredFindings[i],
                                        ov,
                                        l10n,
                                        textTheme,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),

                      // Kiểm tra toàn diện
                      OvEntrance(
                        index: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterXs,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    context.l10n.watchtowerComprehensiveAudit,
                                    style: textTheme.titleMedium,
                                  ),
                                  Text(
                                    !hasLogins
                                        ? (context.l10n.watchtowerNoDataYet)
                                        : (totalIssues == 0
                                              ? (context
                                                    .l10n
                                                    .watchtowerAllStable)
                                              : (context.l10n.watchtowerToFix(
                                                  totalIssues,
                                                ))),
                                    style: textTheme.bodySmall?.copyWith(
                                      color: !hasLogins
                                          ? ov.onSurfaceVariant
                                          : (totalIssues == 0
                                                ? ov.success
                                                : ov.error),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            _WtCard(
                              child: Column(
                                children: [
                                  // Phishing is known only after a scan
                                  // downloaded the public list and
                                  // matched locally; before that: dash.
                                  _AuditCategoryRow(
                                    icon: Symbols.phishing,
                                    iconColor: !phishingScanned
                                        ? ov.onSurfaceVariant
                                        : (summary.phishingCount > 0
                                              ? ov.error
                                              : ov.success),
                                    title: context.l10n.watchtowerPhishing,
                                    count: phishingScanned
                                        ? summary.phishingCount
                                        : null,
                                    countLabel: '—',
                                    countColor: !phishingScanned
                                        ? ov.onSurfaceVariant
                                        : (summary.phishingCount > 0
                                              ? ov.error
                                              : ov.success),
                                    onTap: () => _showCategorySheet(
                                      context,
                                      kind: WatchtowerIssueKind.phishingRisk,
                                      title: context.l10n.watchtowerPhishing,
                                      scanned: phishingScanned,
                                      summary: summary,
                                    ),
                                  ),
                                  itemHairlineDivider(ov),
                                  _AuditCategoryRow(
                                    icon: Symbols.verified_user,
                                    iconColor: !scanned
                                        ? ov.onSurfaceVariant
                                        : (summary.breachedCount > 0
                                              ? ov.error
                                              : ov.success),
                                    title:
                                        context.l10n.watchtowerDataBreachesHIBP,
                                    count: scanned
                                        ? summary.breachedCount
                                        : null,
                                    countLabel: '—',
                                    countColor: !scanned
                                        ? ov.onSurfaceVariant
                                        : (summary.breachedCount > 0
                                              ? ov.error
                                              : ov.success),
                                    onTap: () => _showCategorySheet(
                                      context,
                                      kind:
                                          WatchtowerIssueKind.breachedPassword,
                                      title: context
                                          .l10n
                                          .watchtowerDataBreachesHIBP,
                                      scanned: scanned,
                                      summary: summary,
                                    ),
                                  ),
                                  itemHairlineDivider(ov),
                                  _AuditCategoryRow(
                                    icon: Symbols.password,
                                    iconColor: summary.weakCount > 0
                                        ? ov.error
                                        : ov.success,
                                    title: l10n.watchtowerWeak,
                                    count: summary.weakCount,
                                    countLabel: '${summary.weakCount}',
                                    countColor: summary.weakCount > 0
                                        ? ov.error
                                        : ov.success,
                                    onTap: () => _showCategorySheet(
                                      context,
                                      kind: WatchtowerIssueKind.weakPassword,
                                      title: l10n.watchtowerWeak,
                                      scanned: true,
                                      summary: summary,
                                    ),
                                  ),
                                  itemHairlineDivider(ov),
                                  _AuditCategoryRow(
                                    icon: Symbols.content_copy,
                                    iconColor: summary.reusedCount > 0
                                        ? ov.warning
                                        : ov.success,
                                    title: l10n.watchtowerReused,
                                    count: summary.reusedCount,
                                    countLabel: '${summary.reusedCount}',
                                    countColor: summary.reusedCount > 0
                                        ? ov.warning
                                        : ov.success,
                                    onTap: () => _showCategorySheet(
                                      context,
                                      kind: WatchtowerIssueKind.reusedPassword,
                                      title: l10n.watchtowerReused,
                                      scanned: true,
                                      summary: summary,
                                    ),
                                  ),
                                  itemHairlineDivider(ov),
                                  // Missing-2FA is only known after the
                                  // security-index scan; before that the
                                  // honest state is "no data", not 0.
                                  _AuditCategoryRow(
                                    icon: Symbols.phonelink_lock,
                                    iconColor: !scanned
                                        ? ov.onSurfaceVariant
                                        : (summary.missingTotpCount > 0
                                              ? ov.warning
                                              : ov.success),
                                    title: context.l10n.watchtowerMissing2Fa,
                                    count: scanned
                                        ? summary.missingTotpCount
                                        : null,
                                    countLabel: '—',
                                    countColor: !scanned
                                        ? ov.onSurfaceVariant
                                        : (summary.missingTotpCount > 0
                                              ? ov.warning
                                              : ov.success),
                                    onTap: () => _showCategorySheet(
                                      context,
                                      kind: WatchtowerIssueKind.missingTotp,
                                      title: context.l10n.watchtowerMissing2Fa,
                                      scanned: scanned,
                                      summary: summary,
                                    ),
                                  ),
                                  itemHairlineDivider(ov),
                                  _AuditCategoryRow(
                                    icon: Symbols.passkey,
                                    iconColor: !scanned
                                        ? ov.onSurfaceVariant
                                        : ov.primary,
                                    title: context
                                        .l10n
                                        .watchtowerPasskeyUpgradeAvailable,
                                    count: scanned
                                        ? summary.missingPasskeyCount
                                        : null,
                                    countLabel: '—',
                                    countColor: !scanned
                                        ? ov.onSurfaceVariant
                                        : ov.primary,
                                    onTap: () => _showCategorySheet(
                                      context,
                                      kind: WatchtowerIssueKind.missingPasskey,
                                      title: context
                                          .l10n
                                          .watchtowerPasskeyUpgradeAvailable,
                                      scanned: scanned,
                                      summary: summary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),

                      // Cách quét & quyền riêng tư: một hàng nút gọn,
                      // chạm để mở sheet giải thích nguồn dữ liệu và
                      // vì sao mật khẩu không rời khỏi hệ thống.
                      OvEntrance(
                        index: 3,
                        child: _WtCard(
                          child: OvPressable(
                            pressedScale: 0.99,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () {
                                  ovHapticSelection();
                                  _showHowScanSheet(context);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: OvSpacing.gutterLg,
                                    vertical: OvSpacing.gutterMd,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: ov.accentSoft,
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.standard,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Symbols.info,
                                          size: 19,
                                          fill: 1,
                                          color: ov.primary,
                                        ),
                                      ),
                                      const SizedBox(width: OvSpacing.gutterMd),
                                      Expanded(
                                        child: Text(
                                          context
                                              .l10n
                                              .watchtowerHowScanWorksTitle,
                                          style: textTheme.titleMedium,
                                        ),
                                      ),
                                      Icon(
                                        Symbols.chevron_right,
                                        size: 20,
                                        color: ov.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tap a comprehensive category: sheet listing its accounts;
  /// tapping one goes to the matching update flow (change
  /// password / add 2FA / item detail for Passkey).
  void _showCategorySheet(
    BuildContext context, {
    required WatchtowerIssueKind kind,
    required String title,
    required bool scanned,
    required WatchtowerSummary summary,
  }) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final rows = summary.findings.where((f) => f.kind == kind).toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.75,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.gutterLg,
                  OvSpacing.gutterLg,
                  OvSpacing.gutterLg,
                  OvSpacing.gutterSm,
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(title, style: textTheme.titleMedium)),
                    _WtPill(
                      label: scanned ? '${rows.length}' : '—',
                      background: ov.surfaceContainerLow,
                      foreground: ov.onSurfaceVariant,
                      horizontalPadding: OvSpacing.gutterSm,
                      verticalPadding: 2,
                    ),
                  ],
                ),
              ),
              if (!scanned || rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(OvSpacing.gutterLg),
                  child: Text(
                    scanned
                        ? l10n.watchtowerAllClear
                        : l10n.watchtowerLastAuditNotScannedYet,
                    style: textTheme.bodyMedium?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (int i = 0; i < rows.length; i++) ...[
                        if (i > 0) itemHairlineDivider(ov),
                        _buildFindingRow(
                          context,
                          rows[i],
                          ov,
                          l10n,
                          textTheme,
                          onBeforeOpen: () => Navigator.of(sheetContext).pop(),
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: OvSpacing.gutterMd),
            ],
          ),
        ),
      ),
    );
  }

  /// "Cách quét & quyền riêng tư" sheet: same explanation as the old
  /// card, restructured into headed sections. Flush to the screen
  /// edges/bottom (app bottom-sheet theme: white flat, top corners
  /// only), scrollable when the content is taller than the sheet.
  void _showHowScanSheet(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final sections = <({IconData icon, String title, String body})>[
      (
        icon: Symbols.lock,
        title: l10n.watchtowerHowScanPasswordTitle,
        body: l10n.watchtowerHowScanPasswordBody,
      ),
      (
        icon: Symbols.gpp_bad,
        title: l10n.watchtowerHowScanBreachTitle,
        body: l10n.watchtowerHowScanBreachBody,
      ),
      (
        icon: Symbols.password,
        title: l10n.watchtowerHowScanWeakReusedTitle,
        body: l10n.watchtowerHowScanWeakReusedBody,
      ),
      (
        icon: Symbols.phonelink_lock,
        title: l10n.watchtowerHowScanTwoFaPasskeyTitle,
        body: l10n.watchtowerHowScanTwoFaPasskeyBody,
      ),
      (
        icon: Symbols.phishing,
        title: l10n.watchtowerHowScanPhishingTitle,
        body: l10n.watchtowerHowScanPhishingBody,
      ),
      (
        icon: Symbols.stars,
        title: l10n.watchtowerHowScanScoreTitle,
        body: l10n.watchtowerHowScanScoreBody,
      ),
    ];
    ovShowModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: false,
      constraints: const BoxConstraints(maxWidth: double.infinity),
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.88;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: OvSpacing.gutterMd),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ov.outlineVariant.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterLg,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterSm,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: ov.accentSoft,
                        borderRadius: BorderRadius.circular(OvRadius.standard),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Symbols.info,
                        size: 19,
                        fill: 1,
                        color: ov.primary,
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
                    Expanded(
                      child: Text(
                        l10n.watchtowerHowScanWorksTitle,
                        style: textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    ItemGlassCircleButton(
                      icon: Symbols.close,
                      onTap: () => Navigator.of(sheetContext).pop(),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    OvSpacing.gutterSm,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl +
                        MediaQuery.viewPaddingOf(sheetContext).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < sections.length; i++) ...[
                        if (i > 0) const SizedBox(height: OvSpacing.gutterLg),
                        _HowScanSection(
                          icon: sections[i].icon,
                          title: sections[i].title,
                          body: sections[i].body,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Hero: eyebrow + grade badge, legacy-style 240° arc gauge with
  /// the uncapped points total in the middle, category legend below.
  /// No fake delta or month history.
  Widget _buildHeroCard({
    required OpenVaultThemeTokens ov,
    required TextTheme textTheme,
    required WatchtowerSummary summary,
    required bool scanned,
  }) {
    final l10n = context.l10n;
    final hasLogins = summary.totalLogins > 0;
    final ratio = summary.healthRatio;
    final grade = !hasLogins
        ? l10n.watchtowerNoDataYet
        : ratio >= 0.95
        ? l10n.homeExcellent
        : ratio >= 0.85
        ? l10n.homeScoreStrong
        : ratio >= 0.65
        ? l10n.homeFair
        : l10n.homeWeak;
    return _WtCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.gutterLg,
              OvSpacing.gutterLg,
              OvSpacing.gutterLg,
              0,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    l10n.watchtowerVaultHealth.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: ov.onSurfaceVariant,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterMd),
                OvSwitcher(
                  child: _WtPill(
                    key: ValueKey(grade),
                    label: grade,
                    background: hasLogins
                        ? ov.royalBlue
                        : ov.surfaceContainerLow,
                    foreground: hasLogins ? ov.onPrimary : ov.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (hasLogins)
            _buildArcChart(
              ov: ov,
              textTheme: textTheme,
              summary: summary,
              scanned: scanned,
            )
          else
            SizedBox(
              height: 112,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterLg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Symbols.shield_lock,
                        size: 24,
                        color: ov.onSurfaceVariant,
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      Text(
                        l10n.watchtowerAddALoginSoWatchtowerCan,
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(
                          color: ov.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Legacy Android gauge, ported: 240° arc (start 150°, thick
  /// stroke, tick marks, centre score), split into one segment per
  /// category in its own colour. A segment fills by the share of
  /// logins NOT affected by that category, so a full segment means
  /// zero issues there; unscanned categories draw no fill at all
  /// (track only, dash in the legend) instead of faking a zero.
  Widget _buildArcChart({
    required OpenVaultThemeTokens ov,
    required TextTheme textTheme,
    required WatchtowerSummary summary,
    required bool scanned,
  }) {
    final l10n = context.l10n;
    final total = summary.totalLogins;
    double fillFor(int count) =>
        total <= 0 ? 0 : ((total - count) / total).clamp(0.0, 1.0).toDouble();
    final segments = <_ChartSegment>[
      _ChartSegment(
        label: l10n.watchtowerWeak,
        icon: Symbols.password,
        count: summary.weakCount,
        fill: fillFor(summary.weakCount),
        color: const Color(0xFFF97316),
      ),
      _ChartSegment(
        label: l10n.watchtowerReused,
        icon: Symbols.content_copy,
        count: summary.reusedCount,
        fill: fillFor(summary.reusedCount),
        color: const Color(0xFFF59E0B),
      ),
      _ChartSegment(
        label: l10n.watchtowerBreached,
        icon: Symbols.gpp_bad,
        count: scanned ? summary.breachedCount : null,
        fill: scanned ? fillFor(summary.breachedCount) : null,
        color: const Color(0xFFDC2626),
      ),
      _ChartSegment(
        label: l10n.watchtowerPhishing,
        icon: Symbols.phishing,
        count: ref.read(vaultStateProvider.notifier).watchtowerPhishingScanned
            ? summary.phishingCount
            : null,
        fill: ref.read(vaultStateProvider.notifier).watchtowerPhishingScanned
            ? fillFor(summary.phishingCount)
            : null,
        color: const Color(0xFFE11D48),
      ),
      _ChartSegment(
        label: l10n.watchtowerMissing2Fa,
        icon: Symbols.phonelink_lock,
        count: scanned ? summary.missingTotpCount : null,
        fill: scanned ? fillFor(summary.missingTotpCount) : null,
        color: const Color(0xFF8B5CF6),
      ),
      _ChartSegment(
        label: l10n.watchtowerNoPasskeyYet,
        icon: Symbols.passkey,
        count: scanned ? summary.missingPasskeyCount : null,
        fill: scanned ? fillFor(summary.missingPasskeyCount) : null,
        color: ov.royalBlue,
      ),
    ];
    // Default to the first category that actually has issues.
    final firstIssue = segments.indexWhere((seg) => (seg.count ?? 0) > 0);
    final selected = _chartTouched
        ? _chartSelected.clamp(0, segments.length - 1)
        : (firstIssue >= 0 ? firstIssue : 0);
    final segment = segments[selected];
    final nextMilestone = summary.nextMilestone;

    void select(int index) {
      if (index != selected) ovHapticSelection();
      setState(() {
        _chartSelected = index;
        _chartTouched = true;
      });
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 950),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => Padding(
        padding: const EdgeInsets.fromLTRB(
          OvSpacing.gutterLg,
          OvSpacing.gutterXs,
          OvSpacing.gutterLg,
          OvSpacing.gutterLg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = min(constraints.maxWidth, 224.0);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) {
                      final centre = Offset(size / 2, size / 2);
                      final delta = details.localPosition - centre;
                      var degrees = atan2(delta.dy, delta.dx) * 180 / pi;
                      if (degrees < 0) degrees += 360;
                      final relative = (degrees - 150 + 360) % 360;
                      if (relative <= 240) {
                        select(
                          (relative / (240 / segments.length)).floor().clamp(
                            0,
                            segments.length - 1,
                          ),
                        );
                      }
                    },
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: Size.square(size),
                            painter: _ArcGaugePainter(
                              segments: segments,
                              selected: selected,
                              trackColor: ov.outlineVariant,
                              markerColor: ov.royalBlue,
                              progress: progress,
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 18),
                              OvCountUpText(
                                value: summary.score,
                                formatter: (v) =>
                                    formatWatchtowerScore(v, l10n.localeName),
                                duration: const Duration(milliseconds: 950),
                                style: textTheme.displayMedium?.copyWith(
                                  color: ov.onSurface,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.5,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              Text(
                                l10n.watchtowerPoints.toUpperCase(),
                                style: textTheme.labelSmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                  letterSpacing: 1.3,
                                ),
                              ),
                              if (nextMilestone != null)
                                Text(
                                  l10n.watchtowerNextMilestone(
                                    formatWatchtowerScore(
                                      nextMilestone,
                                      l10n.localeName,
                                    ),
                                  ),
                                  maxLines: 1,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Row(
              children: [
                for (int i = 0; i < segments.length; i++)
                  Expanded(
                    child: OvPressable(
                      pressedScale: 0.9,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => select(i),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              segments[i].icon,
                              size: 16,
                              fill: i == selected ? 1 : 0,
                              color: segments[i].count == null
                                  ? ov.outlineVariant
                                  : segments[i].color,
                            ),
                            if (segments[i].count == null)
                              Text(
                                '—',
                                style: textTheme.labelSmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              )
                            else
                              OvCountUpText(
                                value: segments[i].count!,
                                duration: const Duration(milliseconds: 950),
                                style: textTheme.labelSmall?.copyWith(
                                  color: i == selected
                                      ? ov.onSurface
                                      : ov.onSurfaceVariant,
                                  fontWeight: i == selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            // One short caption for the selected category.
            Center(
              child: OvSwitcher(
                child: DecoratedBox(
                  key: ValueKey('caption-$selected-${segment.count}'),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterMd,
                      vertical: 4,
                    ),
                    child: Text(
                      segment.count == null
                          ? '${segment.label} · —'
                          : '${segment.label} · ${segment.count}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: ov.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFindingRow(
    BuildContext context,
    WatchtowerFinding finding,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme, {
    VoidCallback? onBeforeOpen,
  }) {
    final isTotp = finding.kind == WatchtowerIssueKind.missingTotp;
    final isNonPassword =
        finding.kind == WatchtowerIssueKind.missingPasskey ||
        finding.kind == WatchtowerIssueKind.phishingRisk;
    final iconData = switch (finding.kind) {
      WatchtowerIssueKind.missingTotp => Symbols.phonelink_lock,
      WatchtowerIssueKind.missingPasskey => Symbols.passkey,
      WatchtowerIssueKind.phishingRisk => Symbols.phishing,
      _ => Symbols.password,
    };
    // Stitch: weak = error-container tile; missing 2FA = rose-500/15 tile.
    final (tileBg, iconColor, subtitleColor) = switch (finding.kind) {
      WatchtowerIssueKind.missingTotp => (
        const Color(0xFFF43F5E).withValues(alpha: 0.15),
        const Color(0xFFE11D48),
        ov.primary,
      ),
      WatchtowerIssueKind.missingPasskey => (
        ov.secondaryContainer.withValues(alpha: 0.6),
        ov.onSecondaryContainer,
        ov.primary,
      ),
      WatchtowerIssueKind.phishingRisk => (
        ov.warningSoft,
        ov.warning,
        ov.warning,
      ),
      _ => (ov.errorContainer, ov.onErrorContainer, ov.error),
    };
    final subtitle = switch (finding.kind) {
      WatchtowerIssueKind.weakPassword =>
        l10n.watchtowerWeakPasswordEasyToGuess,
      WatchtowerIssueKind.reusedPassword => l10n.watchtowerReusedAcrossAccounts(
        finding.reusedCount,
      ),
      WatchtowerIssueKind.breachedPassword => l10n.watchtowerFoundInDataBreach,
      WatchtowerIssueKind.missingTotp => l10n.watchtower2FANotEnabledYet,
      WatchtowerIssueKind.missingPasskey => l10n.watchtowerNoPasskeyYet,
      WatchtowerIssueKind.phishingRisk => l10n.watchtowerPhishingRisk,
    };

    void open() {
      onBeforeOpen?.call();
      if (isTotp) {
        context.push(
          '/totp/scan?itemId=${Uri.encodeQueryComponent(finding.itemId)}',
        );
      } else if (isNonPassword) {
        context.push('/items/detail/${finding.itemId}');
      } else {
        context.push(
          '/watchtower/remediate/${finding.itemId}?kind=${finding.kind.name}',
        );
      }
    }

    final isPrimaryAction = !isTotp && !isNonPassword;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.7),
        splashColor: ov.primaryContainer.withValues(alpha: 0.08),
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  BrandAvatar(
                    title: finding.itemName,
                    domain: finding.domain,
                    fallbackIcon: iconData,
                    size: 40,
                    tintColor: tileBg,
                  ),
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: tileBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(iconData, size: 10, color: iconColor),
                    ),
                  ),
                ],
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
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: subtitleColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              _WtPill(
                label: isTotp
                    ? (l10n.watchtowerEnable2FA)
                    : (isNonPassword
                          ? (l10n.watchtowerOpenItem)
                          : l10n.watchtowerFixNow),
                background: isPrimaryAction
                    ? ov.royalBlue
                    : ov.surfaceContainerLow,
                foreground: isPrimaryAction ? ov.onPrimary : ov.primary,
                onTap: open,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One category segment on the arc gauge. [count]/[fill] are null
/// when the category is unknown (remote scan not run yet) — the
/// segment then stays an empty track, never plotted as zero.
class _ChartSegment {
  const _ChartSegment({
    required this.label,
    required this.icon,
    required this.count,
    required this.fill,
    required this.color,
  });

  final String label;
  final IconData icon;
  final int? count;

  /// 0–1 share of logins not affected by this category.
  final double? fill;
  final Color color;
}

/// Legacy 240° gauge painter: equal category segments with
/// small gaps on a pale track, white tick marks across the ring,
/// and the small marker triangle above the centre score. Flat
/// solid colours only — no gradient.
class _ArcGaugePainter extends CustomPainter {
  const _ArcGaugePainter({
    required this.segments,
    required this.selected,
    required this.trackColor,
    required this.markerColor,
    this.progress = 1,
  });

  final List<_ChartSegment> segments;
  final int selected;
  final Color trackColor;
  final Color markerColor;

  /// 0–1 entrance sweep: segments fill in one after another.
  final double progress;

  static const _startDegrees = 150.0;
  static const _sweepDegrees = 240.0;
  static const _gapDegrees = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || segments.isEmpty) return;
    final centre = Offset(size.width / 2, size.height / 2);
    final radius = (min(size.width, size.height) - 28) / 2;
    final rect = Rect.fromCircle(center: centre, radius: radius);
    final slotSweep =
        (_sweepDegrees - _gapDegrees * (segments.length - 1)) / segments.length;

    double rad(double degrees) => degrees * pi / 180;

    for (int i = 0; i < segments.length; i++) {
      final start = _startDegrees + i * (slotSweep + _gapDegrees);
      final isSelected = i == selected;
      final strokeWidth = isSelected ? 26.0 : 20.0;
      // Pale track for the whole slot.
      canvas.drawArc(
        rect,
        rad(start),
        rad(slotSweep),
        false,
        Paint()
          ..color = trackColor.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.butt,
      );
      final fill = segments[i].fill;
      // Stagger: each segment starts a little after the previous one.
      final localProgress = segments.length <= 1
          ? progress
          : ((progress - i * 0.07) / (1 - 0.07 * (segments.length - 1)))
                .clamp(0.0, 1.0)
                .toDouble();
      if (fill != null && fill > 0 && localProgress > 0) {
        canvas.drawArc(
          rect,
          rad(start),
          rad(slotSweep * fill.clamp(0.0, 1.0) * localProgress),
          false,
          Paint()
            ..color = segments[i].color.withValues(alpha: isSelected ? 1 : 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..strokeCap = StrokeCap.butt,
        );
      }
    }

    // Legacy tick marks across the ring centreline.
    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55 * progress.clamp(0.0, 1.0))
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (int i = 1; i < 24; i++) {
      final angle = rad(_startDegrees + _sweepDegrees * i / 24);
      canvas.drawLine(
        centre + Offset(cos(angle), sin(angle)) * (radius - 7),
        centre + Offset(cos(angle), sin(angle)) * (radius + 7),
        tickPaint,
      );
    }

    // Legacy marker triangle above the score.
    final triangleY = centre.dy - radius * 0.44;
    final triangle = Path()
      ..moveTo(centre.dx, triangleY - 6)
      ..lineTo(centre.dx - 6, triangleY + 4)
      ..lineTo(centre.dx + 6, triangleY + 4)
      ..close();
    canvas.drawPath(triangle, Paint()..color = markerColor);
  }

  @override
  bool shouldRepaint(covariant _ArcGaugePainter oldDelegate) =>
      oldDelegate.segments != segments ||
      oldDelegate.selected != selected ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.markerColor != markerColor ||
      oldDelegate.progress != progress;
}

/// One headed section inside the "Cách quét & quyền riêng tư" sheet:
/// tinted icon tile, bold heading, readable body text. Flat, no border.
class _HowScanSection extends StatelessWidget {
  const _HowScanSection({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: ov.accentSoft,
            borderRadius: BorderRadius.circular(OvRadius.standard),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 19, fill: 1, color: ov.primary),
        ),
        const SizedBox(width: OvSpacing.gutterMd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterXs),
              Text(
                body,
                style: textTheme.bodyMedium?.copyWith(
                  color: ov.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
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
    this.count,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String countLabel;
  final Color countColor;

  /// When known, the count counts up on page entry; null shows
  /// [countLabel] (the honest unscanned dash).
  final int? count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterMd,
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, fill: 1, color: iconColor),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium,
            ),
          ),
          const SizedBox(width: OvSpacing.gutterMd),
          if (count != null)
            OvCountUpText(
              value: count!,
              duration: const Duration(milliseconds: 950),
              style: textTheme.labelSmall?.copyWith(
                color: countColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            )
          else
            Text(
              countLabel,
              maxLines: 1,
              style: textTheme.labelSmall?.copyWith(
                color: countColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          if (onTap != null) ...[
            const SizedBox(width: OvSpacing.gutterXs),
            Icon(Symbols.chevron_right, size: 18, color: ov.onSurfaceVariant),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.7),
        splashColor: ov.primaryContainer.withValues(alpha: 0.08),
        onTap: onTap,
        child: row,
      ),
    );
  }
}

/// 133 | Watchtower · Xử lý cảnh báo (Light)
class WatchtowerRemediateScreen extends ConsumerStatefulWidget {
  const WatchtowerRemediateScreen({
    super.key,
    required this.itemId,
    this.issueKind,
  });

  final String itemId;
  final String? issueKind;

  @override
  ConsumerState<WatchtowerRemediateScreen> createState() =>
      _WatchtowerRemediateScreenState();
}

class _WatchtowerRemediateScreenState
    extends ConsumerState<WatchtowerRemediateScreen> {
  final _rng = Random.secure();
  bool _revealCurrent = false;
  bool _copied = false;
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
      const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
      const lower = 'abcdefghijkmnpqrstuvwxyz';
      const digits = '23456789';
      const symbols = '!@#\$%&*?';
      const all = '$upper$lower$digits$symbols';
      final chars = <String>[
        upper[_rng.nextInt(upper.length)],
        lower[_rng.nextInt(lower.length)],
        digits[_rng.nextInt(digits.length)],
        symbols[_rng.nextInt(symbols.length)],
        for (int i = 4; i < 16; i++) all[_rng.nextInt(all.length)],
      ];
      for (int i = chars.length - 1; i > 0; i--) {
        final j = _rng.nextInt(i + 1);
        final tmp = chars[i];
        chars[i] = chars[j];
        chars[j] = tmp;
      }
      return chars.join();
    }
  }

  Widget _header(
    BuildContext context,
    OpenVaultThemeTokens ov,
    TextTheme textTheme, {
    required bool showBadge,
  }) {
    return Padding(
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
            onTap: () =>
                context.canPop() ? context.pop() : context.go('/watchtower'),
          ),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(
            child: Text(
              context.l10n.watchtowerResolveAlert,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.headlineMedium?.copyWith(color: ov.onSurface),
            ),
          ),
          if (showBadge) ...[
            const SizedBox(width: OvSpacing.gutterMd),
            _WtPill(
              label: context.l10n.watchtowerHighRisk,
              background: ov.errorContainer,
              foreground: ov.onErrorContainer,
              horizontalPadding: OvSpacing.gutterSm,
              verticalPadding: OvSpacing.gutterXs,
            ),
          ],
        ],
      ),
    );
  }

  Widget _circleButton({
    required IconData icon,
    required Color background,
    required Color foreground,
    required VoidCallback onTap,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          hoverColor: foreground.withValues(alpha: 0.10),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 20, color: foreground),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final item = ref.watch(
      vaultStateProvider.select(
        (s) => s.items.where((i) => i.id == widget.itemId).firstOrNull,
      ),
    );

    if (item == null) {
      return Scaffold(
        backgroundColor: ov.background,
        body: DotWaveBackground(
          mode: ref.watch(dynamicBackgroundProvider),
          enabled: ref.watch(dynamicBgEnabledProvider),
          child: SafeArea(
            child: Column(
              children: [
                _header(context, ov, textTheme, showBadge: false),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.pageMargin,
                    ),
                    child: Center(
                      child: Text(
                        l10n.searchNoResults,
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final launchUri = item.uris.isNotEmpty
        ? parseLaunchableHttpUri(item.uris.first)
        : null;
    final currentPassword = item.password ?? '';

    return Scaffold(
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              _header(context, ov, textTheme, showBadge: true),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.section, // Stitch pb-section.
                  ),
                  children: [
                    // Stitch 133 exact: hero alert card, suggested
                    // password card, royal action. White "mark updated"
                    // button removed per Bùi.
                    OvEntrance(
                      index: 0,
                      child: _WtCard(
                        padding: const EdgeInsets.all(OvSpacing.gutterXl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: ov.errorContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Symbols.gpp_bad,
                                    size: 28,
                                    color: ov.error,
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterMd),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.titleMedium?.copyWith(
                                          color: ov.onSurface,
                                        ),
                                      ),
                                      Text(
                                        (item.username ?? '').isNotEmpty
                                            ? item.username!
                                            : (item.primaryDomain ?? ''),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterMd),
                            Text(
                              switch (widget.issueKind) {
                                'breachedPassword' =>
                                  context
                                      .l10n
                                      .watchtowerThisPasswordAppearedInAPublic,
                                'reusedPassword' =>
                                  context
                                      .l10n
                                      .watchtowerThisPasswordIsReusedOnOther,
                                _ =>
                                  context
                                      .l10n
                                      .watchtowerThisPasswordIsWeakAndEasy,
                              },
                              style: textTheme.bodyMedium?.copyWith(
                                color: ov.onSurface,
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterMd),
                            Material(
                              color: ov.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(OvRadius.lg),
                              clipBehavior: Clip.antiAlias,
                              child: Padding(
                                padding: const EdgeInsets.all(
                                  OvSpacing.gutterMd,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            context
                                                .l10n
                                                .watchtowerCurrentPassword,
                                            style: textTheme.bodySmall
                                                ?.copyWith(
                                                  color: ov.onSurfaceVariant,
                                                ),
                                          ),
                                          Text(
                                            _revealCurrent
                                                ? currentPassword
                                                : '•' *
                                                      max(
                                                        currentPassword.length,
                                                        10,
                                                      ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: OpenVaultTheme.monoStyle(
                                              color: ov.error,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterSm),
                                    _circleButton(
                                      icon: _revealCurrent
                                          ? Symbols.visibility_off
                                          : Symbols.visibility,
                                      background: ov.surfaceContainerLowest,
                                      foreground: ov.onSurfaceVariant,
                                      tooltip: context
                                          .l10n
                                          .watchtowerRevealCurrentPassword,
                                      onTap: () => setState(
                                        () => _revealCurrent = !_revealCurrent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    OvEntrance(
                      index: 1,
                      child: _WtCard(
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    context
                                        .l10n
                                        .watchtowerSuggestedStrongPassword,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelLarge?.copyWith(
                                      color: ov.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                _WtPill(
                                  label: context.l10n.watchtower16Chars,
                                  background: ov.secondaryContainer.withValues(
                                    alpha: 0.6,
                                  ),
                                  foreground: ov.onSecondaryContainer,
                                  horizontalPadding: OvSpacing.gutterSm,
                                  verticalPadding: OvSpacing.gutterXs,
                                ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterMd),
                            Material(
                              color: ov.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(OvRadius.lg),
                              clipBehavior: Clip.antiAlias,
                              child: Padding(
                                padding: const EdgeInsets.all(
                                  OvSpacing.gutterMd,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _suggestedPassword,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: OpenVaultTheme.monoStyle(
                                          color: ov.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterSm),
                                    _circleButton(
                                      icon: Symbols.refresh,
                                      background: ov.surfaceContainerLowest,
                                      foreground: ov.onSurface,
                                      tooltip: context
                                          .l10n
                                          .watchtowerGenerateAnotherPassword,
                                      onTap: () => setState(() {
                                        _suggestedPassword =
                                            _generateStrong16();
                                        _copied = false;
                                      }),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterXs),
                                    _circleButton(
                                      icon: _copied
                                          ? Symbols.check
                                          : Symbols.content_copy,
                                      background: ov.royalBlue,
                                      foreground: ov.onPrimary,
                                      tooltip: context
                                          .l10n
                                          .watchtowerCopyNewPassword,
                                      onTap: () {
                                        setState(() => _copied = true);
                                        ref
                                            .read(
                                              clipboardCountdownProvider
                                                  .notifier,
                                            )
                                            .copySensitive(
                                              label: item.name,
                                              value: _suggestedPassword,
                                            );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(content: Text(l10n.copied)),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (launchUri != null) ...[
                      const SizedBox(height: OvSpacing.gutterLg),
                      OvEntrance(
                        index: 2,
                        child: FilledButton.icon(
                          onPressed: () => launchUrl(
                            launchUri,
                            mode: LaunchMode.externalApplication,
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: ov.royalBlue,
                            foregroundColor: ov.onPrimary,
                            minimumSize: const Size.fromHeight(48),
                            elevation: 0,
                            shadowColor: Colors.transparent,
                            shape: const StadiumBorder(),
                            textStyle: textTheme.labelLarge,
                          ),
                          icon: const Icon(Symbols.open_in_new, size: 20),
                          label: Text(
                            context.l10n.watchtowerOpenToChangePassword(
                              item.name,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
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
}
