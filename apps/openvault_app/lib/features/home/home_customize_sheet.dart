import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../../core/widgets/ov_animations.dart';

enum HomeWidgetId {
  securityScore,
  quickSearch,
  favorites,
  liveTotp,
  quickGenerator,
  recentActivity,
  frequent,
}

class HomeLayoutState {
  const HomeLayoutState({required this.order, required this.enabled});

  factory HomeLayoutState.defaults() => const HomeLayoutState(
    order: [
      HomeWidgetId.securityScore,
      HomeWidgetId.quickSearch,
      HomeWidgetId.favorites,
      HomeWidgetId.liveTotp,
      HomeWidgetId.quickGenerator,
      HomeWidgetId.recentActivity,
      HomeWidgetId.frequent,
    ],
    enabled: {
      HomeWidgetId.securityScore,
      HomeWidgetId.quickSearch,
      HomeWidgetId.favorites,
      HomeWidgetId.liveTotp,
      HomeWidgetId.quickGenerator,
      HomeWidgetId.recentActivity,
      HomeWidgetId.frequent,
    },
  );

  final List<HomeWidgetId> order;
  final Set<HomeWidgetId> enabled;

  bool isEnabled(HomeWidgetId id) => enabled.contains(id);

  HomeLayoutState copyWith({
    List<HomeWidgetId>? order,
    Set<HomeWidgetId>? enabled,
  }) {
    return HomeLayoutState(
      order: order ?? this.order,
      enabled: enabled ?? this.enabled,
    );
  }
}

class HomeLayoutNotifier extends Notifier<HomeLayoutState> {
  static const _orderKey = 'ov_home_layout_order';
  static const _enabledKey = 'ov_home_layout_enabled';

  bool _userChanged = false;

  @override
  HomeLayoutState build() {
    _loadPersisted();
    return HomeLayoutState.defaults();
  }

  Future<void> _loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final orderNames = prefs.getStringList(_orderKey);
      final enabledNames = prefs.getStringList(_enabledKey);
      if (_userChanged || orderNames == null || enabledNames == null) return;
      HomeWidgetId? byName(String name) {
        for (final id in HomeWidgetId.values) {
          if (id.name == name) return id;
        }
        return null;
      }

      final order = <HomeWidgetId>[];
      for (final name in orderNames) {
        final id = byName(name);
        if (id != null && !order.contains(id)) order.add(id);
      }
      for (final id in HomeLayoutState.defaults().order) {
        if (!order.contains(id)) order.add(id);
      }
      final enabled = <HomeWidgetId>{};
      for (final name in enabledNames) {
        final id = byName(name);
        if (id != null) enabled.add(id);
      }
      state = HomeLayoutState(
        order: List<HomeWidgetId>.unmodifiable(order),
        enabled: Set<HomeWidgetId>.unmodifiable(enabled),
      );
    } catch (_) {
      // No SharedPreferences channel (tests): keep the defaults.
    }
  }

  Future<void> _persist(HomeLayoutState layout) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _orderKey,
        layout.order.map((id) => id.name).toList(),
      );
      await prefs.setStringList(
        _enabledKey,
        layout.enabled.map((id) => id.name).toList(),
      );
    } catch (_) {}
  }

  void applyLayout(List<HomeWidgetId> order, Set<HomeWidgetId> enabled) {
    _userChanged = true;
    state = HomeLayoutState(
      order: List<HomeWidgetId>.unmodifiable(order),
      enabled: Set<HomeWidgetId>.unmodifiable(enabled),
    );
    _persist(state);
  }

  void resetDefaults() {
    _userChanged = true;
    state = HomeLayoutState.defaults();
    _persist(state);
  }
}

final homeLayoutProvider =
    NotifierProvider<HomeLayoutNotifier, HomeLayoutState>(
      HomeLayoutNotifier.new,
    );

/// 1:1 Stitch Customize Home Sheet (`CUSTOMIZE_HOME.html` / `Tùy Chỉnh Trang Chủ`).
Future<void> showCustomizeHomeSheet(BuildContext context) {
  return ovShowModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    backgroundColor: Colors.transparent,
    barrierColor: context.ov.onSurface.withValues(alpha: 0.18),
    builder: (ctx) => const _CustomizeHomeSheetBody(),
  );
}

class _CustomizeHomeSheetBody extends ConsumerStatefulWidget {
  const _CustomizeHomeSheetBody();

  @override
  ConsumerState<_CustomizeHomeSheetBody> createState() =>
      _CustomizeHomeSheetBodyState();
}

class _CustomizeHomeSheetBodyState
    extends ConsumerState<_CustomizeHomeSheetBody> {
  late List<HomeWidgetId> _draftOrder;
  late Set<HomeWidgetId> _draftEnabled;

  @override
  void initState() {
    super.initState();
    final current = ref.read(homeLayoutProvider);
    _draftOrder = List<HomeWidgetId>.from(current.order);
    _draftEnabled = Set<HomeWidgetId>.from(current.enabled);
  }

  ({
    IconData icon,
    bool fill,
    Color bg,
    Color fg,
    String title,
    String subtitle,
  })
  _metaFor(
    HomeWidgetId id,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    int alertsCount,
    int favCount,
  ) {
    return switch (id) {
      HomeWidgetId.securityScore => (
        icon: Symbols.ssid_chart,
        fill: false,
        bg: ov.primaryContainer,
        fg: ov.onPrimary,
        title: l10n.homeSecurityScore,
        subtitle: l10n.customizeWaveChartAndAlerts(alertsCount),
      ),
      HomeWidgetId.quickSearch => (
        icon: Symbols.search,
        fill: false,
        bg: ov.accentSoft,
        fg: ov.primary,
        title: l10n.customizeSearchAndQRScan,
        subtitle: l10n.customizeFindLoginsTwoFaAndKeys,
      ),
      HomeWidgetId.favorites => (
        icon: Symbols.star,
        fill: true,
        bg: ov.warningSoft,
        fg: ov.warning,
        title: l10n.customizeFavorites,
        subtitle: l10n.customizeFavCountPinnedAccounts(favCount),
      ),
      HomeWidgetId.liveTotp => (
        icon: Symbols.pin,
        fill: false,
        bg: ov.secondaryContainer.withValues(alpha: 0.45),
        fg: ov.primary,
        title: l10n.customizeLiveTwoFaCode,
        subtitle: l10n.customizeLiveTOTPCountdownAnd1,
      ),
      // Slot kept for layout compatibility; tile is now server storage.
      HomeWidgetId.quickGenerator => (
        icon: Symbols.cloud,
        fill: false,
        bg: ov.secondaryContainer,
        fg: ov.primary,
        title: l10n.homeServerStorage,
        subtitle: l10n.customizeServerStorage,
      ),
      HomeWidgetId.recentActivity => (
        icon: Symbols.schedule,
        fill: false,
        bg: ov.successSoft,
        fg: ov.success,
        title: l10n.homeRecentActivity,
        subtitle: l10n.customizeRecentlyCreatedAndEditedItems,
      ),
      HomeWidgetId.frequent => (
        icon: Symbols.trending_up,
        fill: false,
        bg: ov.accentSoft,
        fg: ov.primary,
        title: l10n.customizeFrequent,
        subtitle: l10n.customizeQuickAccessItemsFromYour,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final vault = ref.watch(vaultStateProvider);
    final watchtower = ref
        .read(vaultStateProvider.notifier)
        .computeWatchtower();
    final total = _draftOrder.length;
    final enabledCount = _draftEnabled.length;

    return Container(
      width: double.infinity,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: ov.secondary.withValues(alpha: 0.28),
            blurRadius: 48,
            offset: const Offset(0, -18),
          ),
        ],
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: OvSpacing.gutterLg + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle
            Padding(
              padding: const EdgeInsets.only(
                top: OvSpacing.gutterSm,
                bottom: OvSpacing.gutterXs,
              ),
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ov.outlineVariant.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                ),
              ),
            ),

            // Sheet Header
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterXs,
                OvSpacing.pageMargin,
                OvSpacing.gutterSm,
              ),
              child: Row(
                children: [
                  Material(
                    color: ov.surfaceContainerLowest.withValues(alpha: 0.85),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: ov.secondary.withValues(alpha: 0.14),
                              blurRadius: 32,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        child: Icon(
                          Symbols.close,
                          size: 18,
                          color: ov.onSurface,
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
                          context.l10n.customizeHomeTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        Text(
                          context.l10n.customizeToggleAndReorderWidgets,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: ov.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Material(
                    color: ov.primaryContainer,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      onTap: () {
                        ref
                            .read(homeLayoutProvider.notifier)
                            .applyLayout(_draftOrder, _draftEnabled);
                        Navigator.of(context).pop();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterLg,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          boxShadow: [
                            BoxShadow(
                              color: ov.primaryContainer.withValues(
                                alpha: 0.45,
                              ),
                              blurRadius: 28,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Text(
                          context.l10n.vaultSaveItem,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: ov.onPrimary),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Status & Hint Strip
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.pageMargin,
                vertical: OvSpacing.gutterXs,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.customizeChooseVisibleCardsAndReorder,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: ov.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterSm,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: ov.secondaryContainer.withValues(alpha: 0.80),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      context.l10n.customizeEnabledCountTotalOn(
                        enabledCount,
                        total,
                      ),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: ov.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: OvSpacing.gutterSm),

            // Grouped Reorderable Widget List
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.pageMargin,
              ),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                  boxShadow: [
                    BoxShadow(
                      color: ov.secondary.withValues(alpha: 0.14),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  buildDefaultDragHandles: false,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _draftOrder.length,
                  onReorder: (oldIdx, newIdx) {
                    setState(() {
                      if (newIdx > oldIdx) newIdx -= 1;
                      final moved = _draftOrder.removeAt(oldIdx);
                      _draftOrder.insert(newIdx, moved);
                    });
                  },
                  itemBuilder: (context, idx) {
                    final id = _draftOrder[idx];
                    final checked = _draftEnabled.contains(id);
                    final meta = _metaFor(
                      id,
                      ov,
                      context.l10n,
                      watchtower.totalIssues,
                      vault.favoriteItems.length,
                    );
                    return Column(
                      key: ValueKey(id),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (idx > 0)
                          Divider(
                            height: 1,
                            color: ov.outlineVariant.withValues(alpha: 0.40),
                          ),
                        Material(
                          color: Colors.transparent,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterMd,
                              vertical: OvSpacing.gutterSm,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.standard,
                                    ),
                                    onTap: () => setState(() {
                                      if (checked) {
                                        _draftEnabled.remove(id);
                                      } else {
                                        _draftEnabled.add(id);
                                      }
                                    }),
                                    child: Row(
                                      children: [
                                        AnimatedContainer(
                                          duration: OvMotion.stateChange,
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: checked
                                                ? ov.primaryContainer
                                                : ov.surfaceContainerLowest,
                                            borderRadius: BorderRadius.circular(
                                              OvRadius.sm,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: checked
                                              ? Icon(
                                                  Symbols.check,
                                                  size: 16,
                                                  color: ov.onPrimary,
                                                )
                                              : null,
                                        ),
                                        const SizedBox(
                                          width: OvSpacing.gutterSm,
                                        ),
                                        Container(
                                          width: 36,
                                          height: 36,
                                          decoration: BoxDecoration(
                                            color: meta.bg,
                                            borderRadius: BorderRadius.circular(
                                              OvRadius.standard,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Icon(
                                            meta.icon,
                                            size: 18,
                                            fill: meta.fill ? 1.0 : 0.0,
                                            color: meta.fg,
                                          ),
                                        ),
                                        const SizedBox(
                                          width: OvSpacing.gutterSm,
                                        ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                meta.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium,
                                              ),
                                              Text(
                                                meta.subtitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color:
                                                          ov.onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                ReorderableDragStartListener(
                                  index: idx,
                                  child: SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: Icon(
                                      Symbols.drag_indicator,
                                      size: 20,
                                      color: ov.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),

            const SizedBox(height: OvSpacing.gutterMd),

            // Reset Defaults Pill
            Center(
              child: Material(
                color: ov.surfaceContainerLowest.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(OvRadius.full),
                child: InkWell(
                  borderRadius: BorderRadius.circular(OvRadius.full),
                  onTap: () {
                    final def = HomeLayoutState.defaults();
                    setState(() {
                      _draftOrder = List<HomeWidgetId>.from(def.order);
                      _draftEnabled = Set<HomeWidgetId>.from(def.enabled);
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterLg,
                      vertical: OvSpacing.gutterSm,
                    ),
                    child: Text(
                      context.l10n.customizeResetToDefaults,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: ov.primary),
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
}
