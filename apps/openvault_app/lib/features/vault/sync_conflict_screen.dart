import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../l10n/app_localizations.dart';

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
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final conflicts = vault.pendingConflicts;
    final textTheme = Theme.of(context).textTheme;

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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          SizedBox(
                            width: 40,
                            height: 40,
                            child: OvLiquidGlassSurface(
                              style: OvGlassStyle.pill,
                              showBorder: false,
                              isCircle: true,
                              tintColor: ov.surfaceContainerLowest
                                  .withValues(alpha: 0.85),
                              onTap: () {
                                if (context.canPop()) {
                                  context.pop();
                                } else {
                                  context.go('/items');
                                }
                              },
                              child: Center(
                                child: Icon(
                                  Symbols.arrow_back,
                                  size: 20,
                                  color: ov.onSurface,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Flexible(
                            child: Text(
                              isVi
                                  ? 'Xung đột đồng bộ'
                                  : l10n.vaultConflictTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.headlineMedium
                                  ?.copyWith(color: ov.onSurface),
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
                        isVi
                            ? '${conflicts.length} mục'
                            : '${conflicts.length} items',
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
                          OvLiquidGlassSurface(
                            style: OvGlassStyle.surface,
                            showBorder: false,
                            borderRadius: BorderRadius.circular(OvRadius.xl),
                            tintColor: ov.surfaceContainerLowest
                                .withValues(alpha: 0.90),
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
                                  isVi
                                      ? 'Không có xung đột đồng bộ nào đang chờ.'
                                      : 'No pending sync conflicts.',
                                  textAlign: TextAlign.center,
                                  style: textTheme.titleMedium
                                      ?.copyWith(color: ov.onSurface),
                                ),
                                const SizedBox(height: OvSpacing.gutterXs),
                                Text(
                                  l10n.vaultConflictSubtitle,
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: OvSpacing.gutterLg),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide.none,
                                  ),
                                  onPressed: () => ref
                                      .read(vaultStateProvider.notifier)
                                      .simulateDemoConflict(),
                                  child: Text(
                                    isVi
                                        ? 'Mô phỏng xung đột 409'
                                        : 'Simulate 409 Conflict',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : _buildConflictResolver(
                        context,
                        ov,
                        isVi,
                        conflicts.first,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatRevisionTime(String? raw, bool isVi) {
    final parsed = DateTime.tryParse(raw ?? '')?.toLocal();
    if (parsed == null) {
      return isVi ? 'Không rõ thời gian' : 'Unknown time';
    }
    final hh = parsed.hour.toString().padLeft(2, '0');
    final mm = parsed.minute.toString().padLeft(2, '0');
    return isVi
        ? '${parsed.day}/${parsed.month}/${parsed.year} · $hh:$mm'
        : '${parsed.month}/${parsed.day}/${parsed.year} · $hh:$mm';
  }

  Widget _buildConflictResolver(
    BuildContext context,
    OpenVaultThemeTokens ov,
    bool isVi,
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
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          showBorder: false,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: ov.primaryContainer,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: ov.primaryContainer.withValues(alpha: 0.44),
                      blurRadius: 32,
                      spreadRadius: -8,
                      offset: const Offset(0, 14),
                    ),
                  ],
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
                      style:
                          textTheme.titleMedium?.copyWith(color: ov.onSurface),
                    ),
                    Text(
                      isVi
                          ? 'Mục này đã được chỉnh sửa trên 2 thiết bị khi ngoại tuyến.'
                          : 'This item was modified on 2 devices while offline.',
                      style: textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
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
          title: isVi ? 'Bản trên thiết bị này' : 'Version on This Device',
          deviceLabel: isVi ? 'Android · OpenVault Mobile' : 'Android · Mobile',
          timeLabel: _formatRevisionTime(
            conflict.localVersion.revisionDate,
            isVi,
          ),
          passwordPreview: _maskPreview(conflict.localVersion.password),
          notesPreview: conflict.localVersion.notes?.trim().isNotEmpty == true
              ? conflict.localVersion.notes!
              : conflict.localVersion.subtitle(isVi),
          selected: _selectedLocal,
          isVi: isVi,
          onTap: () => setState(() => _selectedLocal = true),
        ),
        const SizedBox(height: OvSpacing.gutterLg),

        // Version 2: Cloud
        _VersionCard(
          icon: Symbols.cloud,
          title: isVi ? 'Bản từ Đám mây' : 'Cloud Version',
          deviceLabel: isVi ? 'Máy chủ đồng bộ' : 'Cloud sync',
          timeLabel: _formatRevisionTime(conflict.serverRevisionDate, isVi),
          passwordPreview: _maskPreview(conflict.serverVersion.password),
          notesPreview: conflict.serverVersion.notes?.trim().isNotEmpty == true
              ? conflict.serverVersion.notes!
              : conflict.serverVersion.subtitle(isVi),
          selected: !_selectedLocal,
          isVi: isVi,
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
                  .resolveConflict(
                    conflict.itemId,
                    keepLocal: _selectedLocal,
                  ),
              borderRadius: BorderRadius.circular(OvRadius.full),
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterMd,
                  vertical: OvSpacing.gutterSm,
                ),
                decoration: BoxDecoration(
                  color: ov.primaryContainer,
                  borderRadius: BorderRadius.circular(OvRadius.full),
                  boxShadow: [
                    BoxShadow(
                      color: ov.primaryContainer.withValues(alpha: 0.44),
                      blurRadius: 32,
                      spreadRadius: -8,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 32),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Symbols.check_circle, size: 20, color: ov.onPrimary),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Flexible(
                        child: Text(
                          isVi
                              ? 'Áp dụng phiên bản đã chọn'
                              : 'Apply Selected Version',
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge
                              ?.copyWith(color: ov.onPrimary),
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
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterMd,
                    vertical: OvSpacing.gutterSm,
                  ),
                  child: Center(
                    child: Text(
                      isVi
                          ? 'Giữ cả hai thành 2 mục riêng'
                          : 'Keep Both as 2 Separate Items',
                      overflow: TextOverflow.ellipsis,
                      style:
                          textTheme.labelLarge?.copyWith(color: ov.onSurface),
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
    required this.isVi,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String deviceLabel;
  final String timeLabel;
  final String passwordPreview;
  final String notesPreview;
  final bool selected;
  final bool isVi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      child: OvLiquidGlassSurface(
        style: OvGlassStyle.surface,
        showBorder: false,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        tintColor: ov.surfaceContainerLowest
            .withValues(alpha: selected ? 0.96 : 0.85),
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
                          style: textTheme.titleMedium
                              ?.copyWith(color: ov.onSurface),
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
                        ? (isVi ? 'Đã chọn' : 'Selected')
                        : (isVi ? 'Chọn' : 'Select'),
                    style: textTheme.labelSmall?.copyWith(
                      color:
                          selected ? ov.onPrimary : ov.onSurfaceVariant,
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
                    style: textTheme.bodySmall
                        ?.copyWith(color: ov.onSurfaceVariant),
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
                        isVi ? 'Mật khẩu' : 'Password',
                        style: textTheme.bodySmall
                            ?.copyWith(color: ov.onSurfaceVariant),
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
                        isVi ? 'Ghi chú' : 'Notes',
                        style: textTheme.bodySmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Flexible(
                        child: Text(
                          notesPreview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: textTheme.bodySmall
                              ?.copyWith(color: ov.onSurface),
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
    );
  }
}
