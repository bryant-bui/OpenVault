import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/matte_content_card.dart';
import '../../l10n/app_localizations.dart';

class WatchtowerScreen extends ConsumerWidget {
  const WatchtowerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    // Watch items so Watchtower updates immediately after remediation edits.
    ref.watch(vaultStateProvider);
    final summary = ref.read(vaultStateProvider.notifier).computeWatchtower();

    return Scaffold(
      backgroundColor: ov.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(l10n.watchtower),
      ),
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            PatternedRoyalHeroBanner(
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Row(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: ov.onPrimary.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                      border: Border.all(color: ov.onPrimary, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${summary.score}',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: ov.onPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterLg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.securityScore,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(color: ov.onPrimary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isVi
                              ? 'Quét ngoại tuyến Zero-Knowledge + HIBP k-Anonymity'
                              : 'Zero-Knowledge offline audit + HIBP k-Anonymity',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: ov.onPrimary.withValues(alpha: 0.85),
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: OvSpacing.gutterMd,
              crossAxisSpacing: OvSpacing.gutterMd,
              childAspectRatio: 2.0,
              children: [
                _MetricTile(
                  icon: Symbols.password,
                  label: l10n.watchtowerWeak,
                  count: summary.weakCount,
                  toneColor: summary.weakCount > 0 ? ov.error : ov.success,
                ),
                _MetricTile(
                  icon: Symbols.content_copy,
                  label: l10n.watchtowerReused,
                  count: summary.reusedCount,
                  toneColor: summary.reusedCount > 0 ? ov.warning : ov.success,
                ),
                _MetricTile(
                  icon: Symbols.warning,
                  label: l10n.watchtowerBreached,
                  count: summary.breachedCount,
                  toneColor: summary.breachedCount > 0 ? ov.error : ov.success,
                ),
                _MetricTile(
                  icon: Symbols.qr_code_2,
                  label: l10n.watchtowerMissing2Fa,
                  count: summary.missingTotpCount,
                  toneColor:
                      summary.missingTotpCount > 0 ? ov.primaryContainer : ov.success,
                ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterLg),
            if (summary.findings.isEmpty)
              MatteContentCard(
                child: Row(
                  children: [
                    Icon(Symbols.verified, color: ov.success),
                    const SizedBox(width: OvSpacing.gutterMd),
                    Expanded(child: Text(l10n.watchtowerAllClear)),
                  ],
                ),
              )
            else
              ...summary.findings.map((finding) {
                final badge = switch (finding.kind) {
                  WatchtowerIssueKind.weakPassword => l10n.watchtowerWeak,
                  WatchtowerIssueKind.reusedPassword => l10n.watchtowerReused,
                  WatchtowerIssueKind.breachedPassword => l10n.watchtowerBreached,
                  WatchtowerIssueKind.missingTotp => l10n.watchtowerMissing2Fa,
                  WatchtowerIssueKind.missingPasskey => 'Passkey',
                  WatchtowerIssueKind.phishingRisk => 'Phishing',
                };
                return Padding(
                  padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                  child: MatteContentCard(
                    padding: const EdgeInsets.all(OvSpacing.gutterMd),
                    child: Row(
                      children: [
                        Icon(
                          Symbols.shield_lock,
                          color: finding.kind == WatchtowerIssueKind.missingTotp
                              ? ov.primaryContainer
                              : ov.error,
                        ),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                finding.itemName,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                badge,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: () =>
                              context.push('/items/edit/${finding.itemId}'),
                          child: Text(l10n.watchtowerFixNow),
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

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.label,
    required this.count,
    required this.toneColor,
  });

  final IconData icon;
  final String label;
  final int count;
  final Color toneColor;

  @override
  Widget build(BuildContext context) {
    return MatteContentCard(
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      child: Row(
        children: [
          Icon(icon, color: toneColor),
          const SizedBox(width: OvSpacing.gutterSm),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: toneColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
