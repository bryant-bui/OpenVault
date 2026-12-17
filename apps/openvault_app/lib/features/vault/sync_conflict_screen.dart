import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';

/// 1:1 Stitch Sync Conflict Resolution Screen (`SYNC_CONFLICT.html`).
class SyncConflictScreen extends ConsumerStatefulWidget {
  const SyncConflictScreen({super.key});

  @override
  ConsumerState<SyncConflictScreen> createState() => _SyncConflictScreenState();
}

class _SyncConflictScreenState extends ConsumerState<SyncConflictScreen> {
  bool _selectedLocal = true;

  String _maskPreview(String? raw) {
    // Fully masked: never leak a password prefix on the conflict screen.
    return '••••••••';
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final vault = ref.watch(vaultStateProvider);
    final conflicts = vault.pendingConflicts;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: ov.background,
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Material(
                            color: ov.surfaceContainerLowest,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              hoverColor: ov.surfaceContainerLow.withValues(
                                alpha: 0.55,
                              ),
                              onTap: () {
                                if (context.canPop()) {
                                  context.pop();
                                } else {
                                  context.go('/items');
                                }
                              },
                              child: SizedBox(
                                width: 40,
                                height: 40,
                                child: Center(
                                  child: Icon(
                                    Symbols.arrow_back,
                                    size: 20,
                                    color: ov.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Flexible(
                            child: Text(
                              l10n.syncConflictTitleShort,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.headlineMedium?.copyWith(
                                color: ov.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterSm,
                        vertical: OvSpacing.gutterXs,
                      ),
                      decoration: BoxDecoration(
                        color: conflicts.isEmpty
                            ? ov.surfaceContainerHigh
                            : ov.errorContainer,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Text(
                        l10n.favoritesCountItems(conflicts.length),
                        style: textTheme.labelSmall?.copyWith(
                          color: conflicts.isEmpty
                              ? ov.onSurfaceVariant
                              : ov.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: conflicts.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(
                          OvSpacing.pageMargin,
                          0,
                          OvSpacing.pageMargin,
                          OvSpacing.section,
                        ),
                        children: [
                          _FlatCard(
                            padding: const EdgeInsets.all(OvSpacing.gutterXl),
                            child: Column(
                              children: [
                                Icon(
                                  Symbols.check_circle,
                                  size: 48,
                                  color: ov.success,
                                ),
                                const SizedBox(height: OvSpacing.gutterSm),
                                Text(
                                  l10n.syncNoPendingSyncConflicts,
                                  textAlign: TextAlign.center,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: ov.onSurface,
                                  ),
                                ),
                                const SizedBox(height: OvSpacing.gutterXs),
                                Text(
                                  l10n.vaultConflictSubtitle,
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : _buildConflictResolver(context, ov, conflicts.first),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatRevisionTime(String? raw, AppLocalizations l10n) {
    final parsed = DateTime.tryParse(raw ?? '')?.toLocal();
    if (parsed == null) {
      return l10n.syncUnknownTime;
    }
    final hh = parsed.hour.toString().padLeft(2, '0');
    final mm = parsed.minute.toString().padLeft(2, '0');
    return l10n.syncDayMonthYearHourMinute(
      parsed.day,
      parsed.month,
      parsed.year,
      hh,
      mm,
    );
  }

  Widget _buildConflictResolver(
    BuildContext context,
    OpenVaultThemeTokens ov,
    VaultConflict conflict,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        0,
        OvSpacing.pageMargin,
        OvSpacing.section,
      ),
      children: [
        // Target Item Summary
        _FlatCard(
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: ov.primaryContainer,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Symbols.sync_problem,
                  size: 22,
                  color: ov.onPrimary,
                ),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conflict.localVersion.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                    Text(
                      context.l10n.syncThisItemWasModifiedOn,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: OvSpacing.gutterLg),

        // Version 1: Local Device
        _VersionCard(
          icon: Symbols.smartphone,
          title: context.l10n.syncVersionOnThisDevice,
          deviceLabel: context.l10n.syncAndroidMobile,
          timeLabel: _formatRevisionTime(
            conflict.localVersion.revisionDate,
            context.l10n,
          ),
          passwordPreview: _maskPreview(conflict.localVersion.password),
          notesPreview: conflict.localVersion.notes?.trim().isNotEmpty == true
              ? conflict.localVersion.notes!
              : conflict.localVersion.subtitleL10n(context.l10n),
          selected: _selectedLocal,
          onTap: () => setState(() => _selectedLocal = true),
        ),
        const SizedBox(height: OvSpacing.gutterLg),

        // Version 2: Cloud
        _VersionCard(
          icon: Symbols.cloud,
          title: context.l10n.syncCloudVersion,
          deviceLabel: context.l10n.syncCloudSync,
          timeLabel: _formatRevisionTime(
            conflict.serverRevisionDate,
            context.l10n,
          ),
          passwordPreview: _maskPreview(conflict.serverVersion.password),
          notesPreview: conflict.serverVersion.notes?.trim().isNotEmpty == true
              ? conflict.serverVersion.notes!
              : conflict.serverVersion.subtitleL10n(context.l10n),
          selected: !_selectedLocal,
          onTap: () => setState(() => _selectedLocal = false),
        ),
        const SizedBox(height: OvSpacing.gutterLg),

        // Apply Selected CTA
        SizedBox(
          width: double.infinity,
          child: Material(
            color: ov.primaryContainer,
            borderRadius: BorderRadius.circular(OvRadius.full),
            child: InkWell(
              onTap: () => ref
                  .read(vaultStateProvider.notifier)
                  .resolveConflict(conflict.itemId, keepLocal: _selectedLocal),
              borderRadius: BorderRadius.circular(OvRadius.full),
              hoverColor: Colors.white.withValues(alpha: 0.08),
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterMd,
                  vertical: OvSpacing.gutterSm,
                ),
                decoration: BoxDecoration(
                  color: ov.primaryContainer,
                  borderRadius: BorderRadius.circular(OvRadius.full),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Symbols.check_circle, size: 20, color: ov.onPrimary),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Flexible(
                        child: Text(
                          context.l10n.syncApplySelectedVersion,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: ov.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        // Keep Both CTA
        SizedBox(
          width: double.infinity,
          child: Material(
            color: ov.surfaceContainerLow,
            borderRadius: BorderRadius.circular(OvRadius.full),
            child: InkWell(
              onTap: () => ref
                  .read(vaultStateProvider.notifier)
                  .resolveConflictKeepBoth(conflict.itemId),
              borderRadius: BorderRadius.circular(OvRadius.full),
              hoverColor: ov.surfaceContainer,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterMd,
                    vertical: OvSpacing.gutterSm,
                  ),
                  child: Center(
                    child: Text(
                      context.l10n.syncKeepBothAs2Separate,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.icon,
    required this.title,
    required this.deviceLabel,
    required this.timeLabel,
    required this.passwordPreview,
    required this.notesPreview,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String deviceLabel;
  final String timeLabel;
  final String passwordPreview;
  final String notesPreview;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        hoverColor: ov.surfaceContainerLow.withValues(alpha: 0.55),
        child: _FlatCard(
          tint: selected
              ? ov.primaryContainer.withValues(alpha: 0.07)
              : ov.surfaceContainerLowest,
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          size: 20,
                          color: selected
                              ? ov.primaryContainer
                              : ov.onSurfaceVariant,
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              color: ov.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  AnimatedContainer(
                    duration: OvMotion.stateChange,
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterSm,
                      vertical: OvSpacing.gutterXs,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? ov.primaryContainer
                          : ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      selected
                          ? (context.l10n.syncSelected)
                          : (context.l10n.syncSelect),
                      style: textTheme.labelSmall?.copyWith(
                        color: selected ? ov.onPrimary : ov.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      deviceLabel,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Text(
                    timeLabel,
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Container(
                padding: const EdgeInsets.all(OvSpacing.gutterMd),
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(OvRadius.lg),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          context.l10n.homePassword,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Flexible(
                          child: Text(
                            passwordPreview,
                            overflow: TextOverflow.ellipsis,
                            style: OpenVaultTheme.monoStyle(
                              fontSize: 13,
                              color: ov.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterXs),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          context.l10n.vaultPlusFilterNotes,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Flexible(
                          child: Text(
                            notesPreview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurface,
                            ),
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
}

// Flat white Stitch card: solid fill, no grey outline, no gradient.
class _FlatCard extends StatelessWidget {
  const _FlatCard({required this.child, this.padding, this.tint});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Container(
      decoration: BoxDecoration(
        color: tint ?? ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        boxShadow: [
          BoxShadow(
            color: ov.onSurface.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(OvRadius.xl),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: padding ?? const EdgeInsets.all(OvSpacing.gutterLg),
            child: child,
          ),
        ),
      ),
    );
  }
}
