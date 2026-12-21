import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';
import 'dot_wave_background.dart';
import 'floating_pill_nav_bar.dart';
import 'ov_animations.dart';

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
  /// Generous inset guarding Android system edge-back gestures on both sides.
  static const double _edgeBackExclusionDp = 36.0;

  bool _swipeActive = false;
  double _swipeDx = 0.0;
  double? _swipeProgress;
  MainTab? _swipeHapticTab;

  bool _canStartBodyTabSwipe(BuildContext context, double globalX, double width) {
    if (!widget.showNavBar || widget.tourOverlay != null) return false;
    if (globalX < _edgeBackExclusionDp || globalX > width - _edgeBackExclusionDp) {
      return false;
    }
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return false;
    final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
    if (focusedWidget is EditableText) return false;
    return true;
  }

  void _onBodyHorizontalDragStart(DragStartDetails d, double width) {
    if (!_canStartBodyTabSwipe(context, d.globalPosition.dx, width)) {
      _swipeActive = false;
      return;
    }
    _swipeActive = true;
    _swipeDx = 0.0;
    _swipeHapticTab = widget.selectedTab;
    setState(() {
      _swipeProgress = MainTab.values.indexOf(widget.selectedTab).toDouble();
    });
  }

  void _onBodyHorizontalDragUpdate(DragUpdateDetails d, double width) {
    if (!_swipeActive || width <= 0) return;
    _swipeDx += d.delta.dx;
    final tabs = MainTab.values;
    final baseIdx = tabs.indexOf(widget.selectedTab).toDouble();
    // Swipe left (dx < 0) advances Home -> Vault+ -> Kho; swipe right reverses.
    final rawDelta = (-_swipeDx / (width * 0.62)).clamp(-1.0, 1.0);
    var nextProgress = baseIdx + rawDelta;
    final maxIdx = (tabs.length - 1).toDouble();
    if (nextProgress < 0.0) {
      nextProgress *= 0.22;
    } else if (nextProgress > maxIdx) {
      nextProgress = maxIdx + (nextProgress - maxIdx) * 0.22;
    }
    final hovered = tabs[nextProgress.round().clamp(0, tabs.length - 1)];
    if (hovered != _swipeHapticTab) {
      _swipeHapticTab = hovered;
      ovHapticSelection();
    }
    setState(() => _swipeProgress = nextProgress);
  }

  void _onBodyHorizontalDragEnd(DragEndDetails d, double width) {
    if (!_swipeActive) return;
    final dx = _swipeDx;
    final vx = d.velocity.pixelsPerSecond.dx;
    _swipeActive = false;
    _swipeDx = 0.0;
    _swipeHapticTab = null;

    final tabs = MainTab.values;
    final curIdx = tabs.indexOf(widget.selectedTab);
    final triggerDist = width * 0.20;
    const triggerVel = 420.0;
    var step = 0;
    if (dx <= -triggerDist || (vx <= -triggerVel && dx < -24.0)) {
      step = 1;
    } else if (dx >= triggerDist || (vx >= triggerVel && dx > 24.0)) {
      step = -1;
    }
    final nextIdx = (curIdx + step).clamp(0, tabs.length - 1);
    setState(() => _swipeProgress = null);
    if (nextIdx != curIdx) {
      ovHapticSelection();
      widget.onSelectTab(tabs[nextIdx]);
    }
  }

  void _onBodyHorizontalDragCancel() {
    if (!_swipeActive && _swipeProgress == null) return;
    _swipeActive = false;
    _swipeDx = 0.0;
    _swipeHapticTab = null;
    setState(() => _swipeProgress = null);
  }

  @override
  void didUpdateWidget(covariant AdaptiveScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedTab != widget.selectedTab) {
      _swipeActive = false;
      _swipeDx = 0.0;
      _swipeProgress = null;
      _swipeHapticTab = null;
    }
  }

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
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (d) =>
                    _onBodyHorizontalDragStart(d, width),
                onHorizontalDragUpdate: (d) =>
                    _onBodyHorizontalDragUpdate(d, width),
                onHorizontalDragEnd: (d) =>
                    _onBodyHorizontalDragEnd(d, width),
                onHorizontalDragCancel: _onBodyHorizontalDragCancel,
                child: widget.body,
              ),
            ),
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
                      externalSwipeProgress: _swipeProgress,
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
