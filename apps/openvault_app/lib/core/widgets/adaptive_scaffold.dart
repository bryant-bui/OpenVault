import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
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
    this.tabBodyBuilder,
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

  /// Optional builder for all 3 root tabs so mid-screen horizontal swipe can
  /// slide live outgoing and incoming pages pixel-for-pixel while preserving
  /// each tab's state (scroll offsets, filters, Vault+ unlock).
  final Widget Function(MainTab tab)? tabBodyBuilder;
  final Widget? secondaryPane;

  final bool showNavBar;
  final DynamicBackgroundMode backgroundMode;
  final bool backgroundEnabled;
  final Widget? tourOverlay;

  @override
  State<AdaptiveScaffold> createState() => _AdaptiveScaffoldState();
}

class _AdaptiveScaffoldState extends State<AdaptiveScaffold>
    with SingleTickerProviderStateMixin {
  /// Generous inset guarding Android system edge-back gestures on both sides.
  static const double _edgeBackExclusionDp = 36.0;

  late final AnimationController _pageCtrl = AnimationController.unbounded(
    vsync: this,
    value: MainTab.values.indexOf(widget.selectedTab).toDouble(),
  );
  late int _pageTargetIdx = MainTab.values.indexOf(widget.selectedTab);

  /// Lazy-mounted persistent tab widgets so adjacent pages slide in live and
  /// keep state/scroll/Vault+ unlock without mounting unvisited tabs on launch.
  final Map<MainTab, Widget> _cachedTabs = {};

  bool _swipeActive = false;
  double _swipeStartPage = 0.0;
  double _swipeDx = 0.0;
  MainTab? _swipeHapticTab;

  @override
  void initState() {
    super.initState();
    _ensureTabMounted(widget.selectedTab);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _ensureTabMounted(MainTab tab) {
    final builder = widget.tabBodyBuilder;
    if (builder == null) return;
    _cachedTabs.putIfAbsent(tab, () => builder(tab));
  }

  bool _canStartBodyTabSwipe(
    BuildContext context,
    double globalX,
    double width,
  ) {
    if (!widget.showNavBar || widget.tourOverlay != null) return false;
    if (globalX < _edgeBackExclusionDp ||
        globalX > width - _edgeBackExclusionDp) {
      return false;
    }
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return false;
    final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
    if (focusedWidget is EditableText) return false;
    return true;
  }

  void _animatePageTo(int targetIdx, {double velocityPagesPerSec = 0.0}) {
    _pageTargetIdx = targetIdx;
    final target = targetIdx.toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageCtrl.value = target;
      return;
    }
    final sim = SpringSimulation(
      const SpringDescription(mass: 1, stiffness: 460, damping: 40),
      _pageCtrl.value,
      target,
      velocityPagesPerSec.clamp(-6.0, 6.0),
    );
    _pageCtrl.animateWith(sim);
  }

  void _onBodyHorizontalDragStart(DragStartDetails d, double width) {
    if (!_canStartBodyTabSwipe(context, d.globalPosition.dx, width)) {
      _swipeActive = false;
      return;
    }
    _pageCtrl.stop();
    _swipeActive = true;
    _swipeStartPage = _pageCtrl.value;
    _swipeDx = 0.0;
    final tabs = MainTab.values;
    _swipeHapticTab = tabs[_pageCtrl.value.round().clamp(0, tabs.length - 1)];
    setState(() {});
  }

  void _onBodyHorizontalDragUpdate(DragUpdateDetails d, double width) {
    if (!_swipeActive || width <= 0) return;
    _swipeDx += d.delta.dx;
    final tabs = MainTab.values;
    final maxIdx = (tabs.length - 1).toDouble();
    // Swipe left (dx < 0) moves 0 -> 1 -> 2 (Home -> Vault+ -> Kho), revealing
    // the incoming page from the right 1:1 with the finger.
    var nextPos = _swipeStartPage - (_swipeDx / width);
    if (nextPos < 0.0) {
      nextPos *= 0.22;
    } else if (nextPos > maxIdx) {
      nextPos = maxIdx + (nextPos - maxIdx) * 0.22;
    }
    final clamped = nextPos.clamp(0.0, maxIdx).toDouble();
    final lo = clamped.floor();
    final hi = clamped.ceil();
    final mountedBefore = _cachedTabs.length;
    _ensureTabMounted(tabs[lo]);
    _ensureTabMounted(tabs[hi]);
    _pageCtrl.value = nextPos;

    final hovered = tabs[nextPos.round().clamp(0, tabs.length - 1)];
    if (hovered != _swipeHapticTab) {
      _swipeHapticTab = hovered;
      ovHapticSelection();
    }
    if (_cachedTabs.length != mountedBefore) {
      setState(() {});
    }
  }

  void _onBodyHorizontalDragEnd(DragEndDetails d, double width) {
    if (!_swipeActive || width <= 0) return;
    final vx = d.velocity.pixelsPerSecond.dx;
    final pagePos = _pageCtrl.value;
    _swipeActive = false;
    _swipeDx = 0.0;
    _swipeHapticTab = null;

    final tabs = MainTab.values;
    final curIdx = tabs.indexOf(widget.selectedTab);
    final baseIdx = _swipeStartPage.round().clamp(0, tabs.length - 1);
    const commitFraction = 0.22;
    const flingVel = 420.0;
    var nextIdx = baseIdx;
    if (pagePos >= baseIdx + commitFraction ||
        (vx <= -flingVel && pagePos > baseIdx + 0.05)) {
      nextIdx = (baseIdx + 1).clamp(0, tabs.length - 1);
    } else if (pagePos <= baseIdx - commitFraction ||
        (vx >= flingVel && pagePos < baseIdx - 0.05)) {
      nextIdx = (baseIdx - 1).clamp(0, tabs.length - 1);
    }
    _ensureTabMounted(tabs[nextIdx]);
    _animatePageTo(nextIdx, velocityPagesPerSec: -vx / width);
    setState(() {});
    if (nextIdx != curIdx) {
      ovHapticSelection();
      widget.onSelectTab(tabs[nextIdx]);
    }
  }

  void _onBodyHorizontalDragCancel() {
    if (!_swipeActive) return;
    _swipeActive = false;
    _swipeDx = 0.0;
    _swipeHapticTab = null;
    _animatePageTo(MainTab.values.indexOf(widget.selectedTab));
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant AdaptiveScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tabBodyBuilder == null) {
      _cachedTabs.clear();
    }
    _ensureTabMounted(widget.selectedTab);
    if (oldWidget.selectedTab != widget.selectedTab && !_swipeActive) {
      final targetIdx = MainTab.values.indexOf(widget.selectedTab);
      // Skip if _onBodyHorizontalDragEnd already launched the spring toward
      // targetIdx with the user's fling velocity.
      if (_pageTargetIdx != targetIdx ||
          (!_pageCtrl.isAnimating && (_pageCtrl.value - targetIdx).abs() > 0.01)) {
        if ((targetIdx - _pageCtrl.value).abs() > 1.05) {
          // Non-adjacent tap jump (Home <-> Kho): switch page body directly
          // so Vault+ does not flash past while the pill glides elastically.
          _pageTargetIdx = targetIdx;
          _pageCtrl.value = targetIdx.toDouble();
        } else {
          _animatePageTo(targetIdx);
        }
      }
    }
  }

  Widget _buildSlidingBody(double width) {
    if (widget.tabBodyBuilder == null) {
      return widget.body;
    }
    final tabs = MainTab.values;
    final activeIdx = tabs.indexOf(widget.selectedTab);
    return AnimatedBuilder(
      animation: _pageCtrl,
      builder: (context, _) {
        final pos = _pageCtrl.value;
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (var i = 0; i < tabs.length; i++)
                if (_cachedTabs.containsKey(tabs[i]))
                  () {
                    final dxPages = i - pos;
                    final isVisible = dxPages.abs() < 1.001;
                    final interactive =
                        !_swipeActive && i == activeIdx && dxPages.abs() < 0.02;
                    return Offstage(
                      key: ValueKey('tab-slot-${tabs[i].name}'),
                      offstage: !isVisible,
                      child: TickerMode(
                        enabled: isVisible,
                        child: IgnorePointer(
                          ignoring: !interactive,
                          child: Transform.translate(
                            offset: Offset(dxPages * width, 0),
                            child: RepaintBoundary(child: _cachedTabs[tabs[i]]),
                          ),
                        ),
                      ),
                    );
                  }(),
            ],
          ),
        );
      },
    );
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
                    child: widget.tabBodyBuilder == null
                        ? widget.body
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              for (final tab in MainTab.values)
                                if (_cachedTabs.containsKey(tab))
                                  Offstage(
                                    key: ValueKey('tab-slot-${tab.name}'),
                                    offstage: tab != widget.selectedTab,
                                    child: TickerMode(
                                      enabled: tab == widget.selectedTab,
                                      child: _cachedTabs[tab]!,
                                    ),
                                  ),
                            ],
                          ),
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
                child: _buildSlidingBody(width),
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
                    child: AnimatedBuilder(
                      animation: _pageCtrl,
                      builder: (context, _) => OpenVaultFloatingPillNavBar(
                        selectedTab: widget.selectedTab,
                        onSelect: widget.onSelectTab,
                        onNewItem: widget.onNewItem,
                        externalSwipeProgress: _swipeActive
                            ? _pageCtrl.value
                            : null,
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
