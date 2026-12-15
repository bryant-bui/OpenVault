import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';
import 'dot_wave_background.dart';
import 'floating_pill_nav_bar.dart';

class AdaptiveScaffold extends StatefulWidget {
  const AdaptiveScaffold({
    super.key,
    required this.selectedTab,
    required this.onSelectTab,
    required this.onNewItem,
    required this.body,
    this.secondaryPane,
    this.onTriggerQuickAction,
    this.showNavBar = true,
    this.backgroundMode = DynamicBackgroundMode.wave,
    this.backgroundEnabled = true,
    this.tourOverlay,
  });

  final MainTab selectedTab;
  final ValueChanged<MainTab> onSelectTab;
  final VoidCallback onNewItem;
  final Widget body;
  final Widget? secondaryPane;
  final ValueChanged<QuickMenuAction>? onTriggerQuickAction;
  final bool showNavBar;
  final DynamicBackgroundMode backgroundMode;
  final bool backgroundEnabled;
  final Widget? tourOverlay;

  @override
  State<AdaptiveScaffold> createState() => _AdaptiveScaffoldState();
}

class _AdaptiveScaffoldState extends State<AdaptiveScaffold> {
  bool _quickMenuOpen = false;
  QuickMenuAction? _hoveredQuickAction;
  Offset _addBtnCenter = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isTwoPane = width >= 580;

    if (isTwoPane) {
      return Scaffold(
        backgroundColor: ov.background,
        body: DotWaveBackground(
          mode: widget.backgroundMode,
          enabled: widget.backgroundEnabled,
          child: Stack(
            children: [
              Row(
                children: [
                  SafeArea(
                    child: NavigationRail(
                      selectedIndex: MainTab.values.indexOf(widget.selectedTab),
                      onDestinationSelected: (idx) =>
                          widget.onSelectTab(MainTab.values[idx]),
                      backgroundColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.72),
                      indicatorColor: ov.accentSoft,
                      labelType: NavigationRailLabelType.all,
                      leading: Padding(
                        padding:
                            const EdgeInsets.only(bottom: OvSpacing.gutterLg),
                        child: FloatingActionButton.small(
                          onPressed: widget.onNewItem,
                          backgroundColor: ov.primaryContainer,
                          foregroundColor: ov.onPrimary,
                          child: const Icon(Symbols.add),
                        ),
                      ),
                      destinations: [
                        for (final tab in MainTab.values)
                          NavigationRailDestination(
                            icon: Icon(tab.icon, fill: 0.0),
                            selectedIcon: Icon(
                              tab.icon,
                              fill: 1.0,
                              color: ov.navActiveFg,
                            ),
                            label: Text(tab.label(l10n)),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: widget.secondaryPane == null ? 1 : 4,
                    child: widget.body,
                  ),
                  if (widget.secondaryPane != null)
                    Expanded(
                      flex: 5,
                      child: widget.secondaryPane!,
                    ),
                ],
              ),
              if (widget.tourOverlay != null) widget.tourOverlay!,
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: widget.backgroundMode,
        enabled: widget.backgroundEnabled,
        child: Stack(
          children: [
            Positioned.fill(child: widget.body),
            if (widget.showNavBar) ...[
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: OpenVaultFooterBlurScrim(isNarrowCover: width < 360),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Center(
                  child: OpenVaultFloatingPillNavBar(
                    selectedTab: widget.selectedTab,
                    onSelect: widget.onSelectTab,
                    onNewItem: widget.onNewItem,
                    quickMenuOpen: _quickMenuOpen,
                    hoveredQuickAction: _hoveredQuickAction,
                    onHoveredQuickActionChange: (action) =>
                        setState(() => _hoveredQuickAction = action),
                    onQuickMenuOpenChange: (open) => setState(() {
                      _quickMenuOpen = open;
                      if (!open) _hoveredQuickAction = null;
                    }),
                    onTriggerQuickAction: (action) {
                      setState(() {
                        _quickMenuOpen = false;
                        _hoveredQuickAction = null;
                      });
                      widget.onTriggerQuickAction?.call(action);
                    },
                    onAddButtonCenterPositioned: (center) =>
                        _addBtnCenter = center,
                  ),
                ),
              ),
              AddItemsRadialMenuOverlay(
                visible: _quickMenuOpen,
                anchorCenter: _addBtnCenter,
                hoveredAction: _hoveredQuickAction,
                onSelectAction: (action) {
                  setState(() {
                    _quickMenuOpen = false;
                    _hoveredQuickAction = null;
                  });
                  widget.onTriggerQuickAction?.call(action);
                },
                onDismiss: () => setState(() {
                  _quickMenuOpen = false;
                  _hoveredQuickAction = null;
                }),
              ),
            ],
            if (widget.tourOverlay != null) widget.tourOverlay!,
          ],
        ),
      ),
    );
  }
}
