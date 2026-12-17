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
// the wave plots real per-category health (x = category, not time),
// unscanned remote categories are gaps, and an empty vault shows a
// no-data state instead of a score.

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
    return Material(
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final repo = ref.read(vaultStateProvider.notifier);
      final last = await repo.loadWatchtowerScanState();
      if (!mounted) return;
      setState(() {});
      if (last != null && !repo.watchtowerRemoteScanned) {
        await _rescan(silent: true);
      }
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
          SnackBar(content: Text(res.error ?? 'Watchtower remote scan failed')),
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
      _ => summary.findings,
    };
    final affectedLoginIds = summary.findings.map((f) => f.itemId).toSet();
    final safeCount = (summary.totalLogins - affectedLoginIds.length).clamp(
      0,
      summary.totalLogins,
    );
    final hasLogins = summary.totalLogins > 0;
    final repo = ref.read(vaultStateProvider.notifier);
    final scanned = repo.watchtowerRemoteScanned;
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
                      child: Material(
                        color: ov.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          hoverColor: ov.primaryContainer.withValues(
                            alpha: 0.08,
                          ),
                          onTap: _scanning ? null : () => _rescan(),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterMd,
                              vertical: OvSpacing.gutterSm,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_scanning)
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: ov.primary,
                                    ),
                                  )
                                else
                                  Icon(
                                    Symbols.refresh,
                                    size: 16,
                                    color: ov.primary,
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
                  ],
                ),
              ),

              Expanded(
                child: ListView(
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
                        safeCount: safeCount,
                        issuesCount: affectedLoginIds.length,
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                              padding: const EdgeInsets.all(OvSpacing.gutterLg),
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  context.l10n.watchtowerComprehensiveAudit,
                                  style: textTheme.titleMedium,
                                ),
                                Text(
                                  !hasLogins
                                      ? (context.l10n.watchtowerNoDataYet)
                                      : (affectedLoginIds.isEmpty
                                            ? (context.l10n.watchtowerAllStable)
                                            : (context.l10n.watchtowerToFix(
                                                affectedLoginIds.length,
                                              ))),
                                  style: textTheme.bodySmall?.copyWith(
                                    color: !hasLogins
                                        ? ov.onSurfaceVariant
                                        : (affectedLoginIds.isEmpty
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
                                _AuditCategoryRow(
                                  icon: Symbols.verified_user,
                                  iconColor: !scanned
                                      ? ov.onSurfaceVariant
                                      : (summary.breachedCount > 0
                                            ? ov.error
                                            : ov.success),
                                  title:
                                      context.l10n.watchtowerDataBreachesHIBP,
                                  countLabel: !scanned
                                      ? (context.l10n.watchtowerHIBPNotScanned)
                                      : (context.l10n.watchtowerBreached2(
                                          summary.breachedCount,
                                        )),
                                  countColor: !scanned
                                      ? ov.onSurfaceVariant
                                      : (summary.breachedCount > 0
                                            ? ov.error
                                            : ov.success),
                                ),
                                itemHairlineDivider(ov),
                                _AuditCategoryRow(
                                  icon: Symbols.password,
                                  iconColor: summary.weakCount > 0
                                      ? ov.error
                                      : ov.success,
                                  title: l10n.watchtowerWeak,
                                  countLabel: context.l10n.watchtowerWeak2(
                                    summary.weakCount,
                                  ),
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
                                  countLabel: context.l10n.watchtowerReused2(
                                    summary.reusedCount,
                                  ),
                                  countColor: summary.reusedCount > 0
                                      ? ov.warning
                                      : ov.success,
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
                                  countLabel: !scanned
                                      ? (context.l10n.watchtowerNoDataYet)
                                      : '${summary.missingTotpCount}/${summary.totalLogins}',
                                  countColor: !scanned
                                      ? ov.onSurfaceVariant
                                      : (summary.missingTotpCount > 0
                                            ? ov.warning
                                            : ov.success),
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
                                  countLabel: !scanned
                                      ? (context.l10n.watchtowerNoDataYet)
                                      : context.l10n.watchtowerWithout(
                                          summary.missingPasskeyCount,
                                        ),
                                  countColor: !scanned
                                      ? ov.onSurfaceVariant
                                      : ov.primary,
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
            ],
          ),
        ),
      ),
    );
  }

  /// Stitch hero: eyebrow + score /1000 + royal badge, wave chart,
  /// surface-container-low footer. No fake delta or month history.
  Widget _buildHeroCard({
    required OpenVaultThemeTokens ov,
    required TextTheme textTheme,
    required WatchtowerSummary summary,
    required bool scanned,
    required int safeCount,
    required int issuesCount,
  }) {
    final hasLogins = summary.totalLogins > 0;
    final score = summary.score;
    final score1000 = score * 10;
    return _WtCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.gutterLg,
              OvSpacing.gutterLg,
              OvSpacing.gutterLg,
              OvSpacing.gutterXs,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (context.l10n.watchtowerVaultHealth).toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.onSurfaceVariant,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterXs),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            hasLogins ? '$score1000' : '—',
                            style: textTheme.displayLarge?.copyWith(
                              color: ov.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Text(
                            '/ 1000',
                            style: textTheme.bodyMedium?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterMd),
                _WtPill(
                  label: hasLogins
                      ? (score >= 80 ? (context.l10n.vaultPlusStrong) : (context.l10n.watchtowerNeedsFix))
                      : (context.l10n.watchtowerNoDataYet),
                  background: hasLogins ? ov.royalBlue : ov.surfaceContainerLow,
                  foreground: hasLogins ? ov.onPrimary : ov.onSurfaceVariant,
                ),
              ],
            ),
          ),

          // Breakdown wave: one point per real category (score, weak,
          // reused, breached, missing 2FA, missing passkey). The x axis
          // is categories, not time — no invented history or trend.
          // Breached / 2FA / passkey are unknown until a remote scan, so
          // those points are gaps in the wave, never plotted as 0.
          if (hasLogins)
            _buildBreakdownChart(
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
                        context.l10n.watchtowerAddALoginSoWatchtowerCan,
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

          // Footer strip (Stitch: px-16 py-12, surface-container-low/55).
          ColoredBox(
            color: ov.surfaceContainerLow.withValues(alpha: 0.55),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterMd,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.l10n.watchtowerNow,
                    style: OpenVaultTheme.monoStyle(
                      color: hasLogins ? ov.primary : ov.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    hasLogins
                        ? (context.l10n.watchtowerSafeNeedAttention(
                            safeCount,
                            issuesCount,
                          ))
                        : (context.l10n.watchtower0Safe0ToFix),
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }


  /// Visual breakdown: donut (safe vs needs attention) + category
  /// bars with the health wave running across them. Icons and counts
  /// only — tapping a bar shows one short caption. Unscanned remote
  /// categories stay hollow with a dash, never plotted as zero.
  Widget _buildBreakdownChart({
    required OpenVaultThemeTokens ov,
    required TextTheme textTheme,
    required WatchtowerSummary summary,
    required bool scanned,
  }) {
    final l10n = context.l10n;
    final total = summary.totalLogins;
    double health(int count) => total == 0
        ? 100.0
        : (100 - count / total * 100).clamp(0.0, 100.0).toDouble();
    final points = <_ChartPoint>[
      _ChartPoint(
        label: l10n.watchtowerWeak,
        icon: Symbols.password,
        count: summary.weakCount,
        health: health(summary.weakCount),
        color: ov.error,
      ),
      _ChartPoint(
        label: l10n.watchtowerReused,
        icon: Symbols.content_copy,
        count: summary.reusedCount,
        health: health(summary.reusedCount),
        color: ov.warning,
      ),
      _ChartPoint(
        label: l10n.watchtowerBreached,
        icon: Symbols.gpp_bad,
        count: scanned ? summary.breachedCount : null,
        health: scanned ? health(summary.breachedCount) : null,
        color: ov.error,
      ),
      _ChartPoint(
        label: l10n.watchtowerMissing2Fa,
        icon: Symbols.phonelink_lock,
        count: scanned ? summary.missingTotpCount : null,
        health: scanned ? health(summary.missingTotpCount) : null,
        color: const Color(0xFFE11D48),
      ),
      _ChartPoint(
        label: l10n.watchtowerNoPasskeyYet,
        icon: Symbols.passkey,
        count: scanned ? summary.missingPasskeyCount : null,
        health: scanned ? health(summary.missingPasskeyCount) : null,
        color: ov.primary,
      ),
    ];
    final selected = _chartSelected.clamp(0, points.length - 1);
    final point = points[selected];
    final affected = summary.findings.map((f) => f.itemId).toSet().length;
    final safeRatio = total == 0 ? 1.0 : (total - affected) / total;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.gutterLg,
        OvSpacing.gutterSm,
        OvSpacing.gutterLg,
        OvSpacing.gutterMd,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Donut: safe share of the vault, score in the middle.
          SizedBox(
            width: 92,
            height: 92,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _SafeDonutPainter(
                      safeRatio: safeRatio.clamp(0.0, 1.0),
                      safeColor: ov.success,
                      issueColor: ov.error,
                      trackColor: ov.surfaceContainerLow,
                    ),
                  ),
                ),
                Icon(
                  Symbols.shield,
                  size: 30,
                  fill: 1,
                  color: ov.success,
                ),
              ],
            ),
          ),
          const SizedBox(width: OvSpacing.gutterLg),
          // Bars + wave, one column per category.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 112,
                  child: LayoutBuilder(
                    builder: (context, constraints) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) {
                        final slot = constraints.maxWidth / points.length;
                        final index = (d.localPosition.dx / slot)
                            .floor()
                            .clamp(0, points.length - 1);
                        if (index != _chartSelected) {
                          setState(() => _chartSelected = index);
                        }
                      },
                      child: CustomPaint(
                        painter: _AreaWavePainter(
                          points: points,
                          selected: selected,
                          score: summary.score.toDouble(),
                          lineColor: ov.royalBlue,
                          gridColor: ov.outlineVariant,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterXs),
                Row(
                  children: [
                    for (int i = 0; i < points.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _chartSelected = i),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                points[i].icon,
                                size: 16,
                                fill: i == selected ? 1 : 0,
                                color: points[i].health == null
                                    ? ov.outlineVariant
                                    : points[i].color,
                              ),
                              Text(
                                points[i].count == null
                                    ? '—'
                                    : '${points[i].count}',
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
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                // One short caption for the selected category.
                Center(
                  child: DecoratedBox(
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
                        point.count == null
                            ? '${point.label} · —'
                            : '${point.label} · ${point.count}/$total',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.onSurface,
                          fontFeatures: const [
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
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

  Widget _buildFindingRow(
    BuildContext context,
    WatchtowerFinding finding,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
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

/// One real category on the breakdown wave. [health] is null when the
/// category is unknown (remote scan not run yet) — rendered as a gap.
class _ChartPoint {
  const _ChartPoint({
    required this.label,
    required this.icon,
    required this.count,
    required this.health,
    required this.color,
  });

  final String label;
  final IconData icon;
  final int? count;

  /// 0–100, higher is healthier (score, or 100 minus affected ratio).
  final double? health;
  final Color color;
}

/// Donut of safe vs needs-attention share.
class _SafeDonutPainter extends CustomPainter {
  const _SafeDonutPainter({
    required this.safeRatio,
    required this.safeColor,
    required this.issueColor,
    required this.trackColor,
  });

  final double safeRatio;
  final Color safeColor;
  final Color issueColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2 + 1);
    Paint arc(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, 0, pi * 2, false, arc(trackColor));
    const start = -pi / 2;
    final issueRatio = 1 - safeRatio;
    if (issueRatio > 0) {
      canvas.drawArc(
        arcRect,
        start + pi * 2 * safeRatio,
        pi * 2 * issueRatio,
        false,
        arc(issueColor),
      );
    }
    if (safeRatio > 0) {
      canvas.drawArc(arcRect, start, pi * 2 * safeRatio, false, arc(safeColor));
    }
  }

  @override
  bool shouldRepaint(covariant _SafeDonutPainter oldDelegate) =>
      oldDelegate.safeRatio != safeRatio ||
      oldDelegate.safeColor != safeColor ||
      oldDelegate.issueColor != issueColor ||
      oldDelegate.trackColor != trackColor;
}

/// Smooth area wave in the reference style: gradient fill under a
/// Catmull-Rom health curve, ring dots per category, a dotted line at
/// the overall score, and faint horizontal guides. Unscanned
/// categories are gaps, never plotted as zero.
class _AreaWavePainter extends CustomPainter {
  const _AreaWavePainter({
    required this.points,
    required this.selected,
    required this.score,
    required this.lineColor,
    required this.gridColor,
  });

  final List<_ChartPoint> points;
  final int selected;
  final double score;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || points.isEmpty) return;
    const top = 12.0;
    final bottom = size.height - 6;
    final plotH = bottom - top;
    final slot = size.width / points.length;

    double yFor(double health) =>
        top + plotH * (1 - health.clamp(0.0, 100.0) / 100);
    Offset offsetFor(int i) =>
        Offset(slot * i + slot / 2, yFor(points[i].health ?? 0));

    // Faint guides at 100 / 50 / 0.
    final guide = Paint()
      ..color = gridColor.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (final level in [100.0, 50.0, 0.0]) {
      final y = yFor(level);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guide);
    }

    // Dotted overall-score line (reference comparison line, real data).
    final scoreY = yFor(score);
    final dotPaint = Paint()..color = gridColor.withValues(alpha: 0.9);
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawCircle(Offset(x, scoreY), 1.1, dotPaint);
    }

    final known = <int>[
      for (int i = 0; i < points.length; i++)
        if (points[i].health != null) i,
    ];
    if (known.isEmpty) return;
    final offsets = [for (final i in known) offsetFor(i)];

    Path smoothPath() {
      final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      if (offsets.length == 1) return path;
      for (int i = 0; i < offsets.length - 1; i++) {
        final p0 = offsets[max(0, i - 1)];
        final p1 = offsets[i];
        final p2 = offsets[i + 1];
        final p3 = offsets[min(offsets.length - 1, i + 2)];
        path.cubicTo(
          p1.dx + (p2.dx - p0.dx) / 6,
          p1.dy + (p2.dy - p0.dy) / 6,
          p2.dx - (p3.dx - p1.dx) / 6,
          p2.dy - (p3.dy - p1.dy) / 6,
          p2.dx,
          p2.dy,
        );
      }
      return path;
    }

    final curve = smoothPath();
    if (offsets.length >= 2) {
      final area = Path.from(curve)
        ..lineTo(offsets.last.dx, bottom)
        ..lineTo(offsets.first.dx, bottom)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFF22D3EE).withValues(alpha: 0.38),
              lineColor.withValues(alpha: 0.20),
              lineColor.withValues(alpha: 0.02),
            ],
          ).createShader(Offset.zero & size),
      );
      canvas.drawPath(
        curve,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    for (final i in known) {
      final offset = offsetFor(i);
      final isSelected = i == selected;
      if (isSelected) {
        canvas.drawCircle(
          offset,
          10,
          Paint()..color = points[i].color.withValues(alpha: 0.16),
        );
      }
      canvas.drawCircle(
        offset,
        isSelected ? 5.5 : 4.5,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        offset,
        isSelected ? 5.5 : 4.5,
        Paint()
          ..color = points[i].color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
      if (isSelected) {
        canvas.drawCircle(offset, 2, Paint()..color = points[i].color);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AreaWavePainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.selected != selected ||
      oldDelegate.score != score ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor;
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
          Text(
            countLabel,
            maxLines: 1,
            style: textTheme.labelSmall?.copyWith(
              color: countColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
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
  bool _saving = false;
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

  /// Stitch inner strip: radius 20, p-12, surface-container-low.
  Widget _strip(OpenVaultThemeTokens ov, Widget child) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ov.surfaceContainerLow,
        borderRadius: BorderRadius.circular(OvRadius.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.all(OvSpacing.gutterMd),
        child: child,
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
                      child: _WtCard(
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        child: Text(
                          l10n.searchNoResults,
                          style: textTheme.bodyMedium,
                        ),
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
                    // Breach alert hero card (Stitch p-24, gap-16).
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
                                    size: 20,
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
                                        style: textTheme.titleMedium,
                                      ),
                                      if ((item.username ?? '').isNotEmpty)
                                        Text(
                                          item.username!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodySmall?.copyWith(
                                            color: ov.onSurfaceVariant,
                                          ),
                                        ),
                                      if ((item.primaryDomain ?? '')
                                              .isNotEmpty &&
                                          item.primaryDomain !=
                                              item.username)
                                        Text(
                                          item.primaryDomain!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: OpenVaultTheme.monoStyle(
                                            color: ov.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterMd),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: _WtPill(
                                label: switch (widget.issueKind) {
                                  'breachedPassword' =>
                                    context.l10n.watchtowerBreached,
                                  'reusedPassword' =>
                                    context.l10n.watchtowerReused,
                                  _ => context.l10n.watchtowerWeak,
                                },
                                background: ov.errorContainer,
                                foreground: ov.onErrorContainer,
                                horizontalPadding: OvSpacing.gutterSm,
                                verticalPadding: OvSpacing.gutterXs,
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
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
                            _strip(
                              ov,
                              Row(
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
                                          style: textTheme.bodySmall?.copyWith(
                                            color: ov.onSurfaceVariant,
                                          ),
                                        ),
                                        Text(
                                          _revealCurrent
                                              ? currentPassword
                                              : '•' *
                                                    max(
                                                      currentPassword.length,
                                                      8,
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
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),

                    // Suggested strong password card (Stitch p-16).
                    OvEntrance(
                      index: 1,
                      child: _WtCard(
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                            _strip(
                              ov,
                              Row(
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
                                    tooltip:
                                        context.l10n.watchtowerCopyNewPassword,
                                    onTap: () {
                                      setState(() => _copied = true);
                                      ref
                                          .read(
                                            clipboardCountdownProvider.notifier,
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
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),

                    // Action buttons (Stitch: royal h-48, then low h-44).
                    OvEntrance(
                      index: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (launchUri != null) ...[
                            DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  OvRadius.full,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: ov.royalBlue.withValues(alpha: 0.45),
                                    blurRadius: 28,
                                    spreadRadius: -6,
                                    offset: const Offset(0, 12),
                                  ),
                                ],
                              ),
                              child: FilledButton.icon(
                                onPressed: () => launchUrl(
                                  launchUri,
                                  mode: LaunchMode.externalApplication,
                                ),
                                style:
                                    FilledButton.styleFrom(
                                      backgroundColor: ov.royalBlue,
                                      foregroundColor: ov.onPrimary,
                                      minimumSize: const Size.fromHeight(48),
                                      shape: const StadiumBorder(),
                                      textStyle: textTheme.labelLarge,
                                    ).copyWith(
                                      overlayColor:
                                          WidgetStatePropertyAll<Color>(
                                            ov.onPrimary.withValues(
                                              alpha: 0.10,
                                            ),
                                          ),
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
                            const SizedBox(height: OvSpacing.gutterSm),
                          ],
                          FilledButton.icon(
                            onPressed: _saving
                                ? null
                                : () async {
                                    setState(() => _saving = true);
                                    final saved = await ref
                                        .read(vaultStateProvider.notifier)
                                        .syncUpsertItem(
                                          item.copyWith(
                                            password: _suggestedPassword,
                                          ),
                                        );
                                    if (!context.mounted) return;
                                    setState(() => _saving = false);
                                    if (saved == null) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                ref
                                                    .read(vaultStateProvider)
                                                    .syncStatus,
                                              ),
                                            ),
                                          );
                                      return;
                                    }
                                    if (context.canPop()) {
                                      context.pop();
                                    } else {
                                      context.go('/watchtower');
                                    }
                                  },
                            style:
                                FilledButton.styleFrom(
                                  // Stitch secondary when the site button is
                                  // present; royal when it is the only action.
                                  backgroundColor: launchUri != null
                                      ? ov.surfaceContainerLow
                                      : ov.royalBlue,
                                  foregroundColor: launchUri != null
                                      ? ov.onSurface
                                      : ov.onPrimary,
                                  minimumSize: const Size.fromHeight(44),
                                  shape: const StadiumBorder(),
                                  textStyle: textTheme.labelLarge,
                                ).copyWith(
                                  overlayColor: WidgetStatePropertyAll<Color>(
                                    ov.primaryContainer.withValues(alpha: 0.08),
                                  ),
                                ),
                            icon: _saving
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: launchUri != null
                                          ? ov.success
                                          : ov.onPrimary,
                                    ),
                                  )
                                : Icon(
                                    Symbols.check_circle,
                                    size: 20,
                                    color: launchUri != null
                                        ? ov.success
                                        : ov.onPrimary,
                                  ),
                            label: Text(
                              context.l10n.watchtowerMarkAsUpdated,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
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
}
