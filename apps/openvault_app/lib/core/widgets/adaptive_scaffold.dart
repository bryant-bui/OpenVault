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

  final bool showNavBar;
  final DynamicBackgroundMode backgroundMode;
  final bool backgroundEnabled;
  final Widget? tourOverlay;

  @override
  State<AdaptiveScaffold> createState() => _AdaptiveScaffoldState();
}

class _AdaptiveScaffoldState extends State<AdaptiveScaffold> {
  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isTwoPane = width >= 580;
    if (isTwoPane) {
      return Scaffold(
        // The keyboard overlays the shell instead of resizing it, so
        // the navigation stays anchored to the physical bottom edge.
        // Nested page scaffolds can still resize their own content.
        resizeToAvoidBottomInset: false,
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
                      backgroundColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.72,
                      ),
                      indicatorColor: ov.accentSoft,
                      labelType: NavigationRailLabelType.all,
                      leading: Padding(
                        padding: const EdgeInsets.only(
                          bottom: OvSpacing.gutterLg,
                        ),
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
                    Expanded(flex: 5, child: widget.secondaryPane!),
                ],
              ),
              if (widget.tourOverlay != null) widget.tourOverlay!,
            ],
          ),
        ),
      );
    }

    return Scaffold(
      // Keep the floating pill nav at the physical bottom edge when
      // the keyboard opens; the keyboard overlays it instead of
      // pushing it up. Nested page scaffolds can still resize.
      resizeToAvoidBottomInset: false,
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: widget.backgroundMode,
        enabled: widget.backgroundEnabled,
        child: Stack(
          children: [
            Positioned.fill(child: widget.body),
            if (widget.tourOverlay != null) widget.tourOverlay!,
            // Nav paints above the tour scrim so it never looks
            // missing during the tour (Bui 2026-12-20); taps stay
            // blocked while the tour is up.
            if (widget.showNavBar)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: widget.tourOverlay != null,
                  child: Center(
                    child: OpenVaultFloatingPillNavBar(
                      selectedTab: widget.selectedTab,
                      onSelect: widget.onSelectTab,
                      onNewItem: widget.onNewItem,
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
