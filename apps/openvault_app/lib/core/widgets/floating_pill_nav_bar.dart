import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';

enum MainTab {
  home(Symbols.home),
  vaultPlus(Symbols.shield_lock),
  items(Symbols.folder_open);

  const MainTab(this.icon);
  final IconData icon;

  String label(AppLocalizations l10n) => switch (this) {
    MainTab.home => l10n.tabHome,
    MainTab.vaultPlus => l10n.tabVaultPlus,
    MainTab.items => l10n.tabItems,
  };
}

enum QuickMenuAction {
  lock(Symbols.lock),
  generator(Symbols.key),
  qrScanner(Symbols.qr_code_scanner),
  settings(Symbols.settings);

  const QuickMenuAction(this.icon);
  final IconData icon;

  String label(AppLocalizations l10n) => switch (this) {
    QuickMenuAction.lock => l10n.quickLock,
    QuickMenuAction.generator => l10n.quickGenerator,
    QuickMenuAction.qrScanner => l10n.quickQrScanner,
    QuickMenuAction.settings => l10n.quickSettings,
  };
}

Offset _quickActionOffsetDp(QuickMenuAction action, bool isNarrowCover) {
  if (isNarrowCover) {
    return switch (action) {
      QuickMenuAction.lock => const Offset(20, -96),
      QuickMenuAction.generator => const Offset(-43, -88),
      QuickMenuAction.qrScanner => const Offset(-88, -43),
      QuickMenuAction.settings => const Offset(-96, 20),
    };
  }
  return switch (action) {
    QuickMenuAction.lock => const Offset(24, -116),
    QuickMenuAction.generator => const Offset(-52, -106),
    QuickMenuAction.qrScanner => const Offset(-106, -52),
    QuickMenuAction.settings => const Offset(-115, 24),
  };
}

double _quickExpandedSizeDp(bool isNarrowCover) => isNarrowCover ? 86.0 : 103.0;

double _quickExpandedShiftDp(double pillHeight, bool isNarrowCover) =>
    -(_quickExpandedSizeDp(isNarrowCover) - pillHeight) / 2.0;

class OpenVaultFooterBlurScrim extends StatelessWidget {
  const OpenVaultFooterBlurScrim({super.key, this.isNarrowCover = false});

  final bool isNarrowCover;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final height =
        (isNarrowCover
            ? OvGlassParams.footerBlurNarrowHeightDp
            : OvGlassParams.footerBlurHeightDp) +
        bottomInset;

    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                ov.background.withValues(alpha: 0.0),
                ov.background.withValues(alpha: 0.84),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 100% Legacy Android Floating Pill 3-tab Bottom Navigation Bar + detached circular '+' CTA
/// (`android/.../OnePassComponents.kt#OpenVaultFloatingPillNavBar`):
/// - Measured sliding Liquid Glass active pill under finger scrub + squash-and-stretch
/// - Active tab expands (`wrapContentWidth`, `30dp` filled icon + `17sp SemiBold` label)
/// - Inactive tabs stay compact (`weight(1f)`, `20dp` outline icon, no text)
/// - '+' orb supports tap (new item) OR 0.5s hold charge ring -> drag-and-release onto 4 radial actions
/// Liquid Glass nav surface — port of legacy LiquidGlass.kt GlassStyle.PILL:
/// light -45deg @80%, refraction 70, depth 20dp, dispersion 45, frost 4dp,
/// rim 1.05dp, inner white@20% offsetY2 blur8, drop black@25% offsetY8 blur20.
/// Bùi 2026-12-17 wants liquid glass nav (overrides earlier no-blur rule).
/// Flutter approximation (no fragment shader — removed 2026-12-17 per Bùi:
/// rainbow distortion): frost blur sigma 2.88 (4dp x 0.72, legacy formula),
/// -45deg specular gradient, 1.05dp rim, inner white@20%, drop black@25%.
class _LegacyNavSurface extends StatelessWidget {
  const _LegacyNavSurface({
    required this.child,
    required this.color,
    this.padding = EdgeInsets.zero,
    this.isCircle = false,
  });
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final bool isCircle;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final radius = BorderRadius.circular(OvRadius.full);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 2.88, sigmaY: 2.88),
          child: CustomPaint(
            foregroundPainter: _LiquidGlassRimPainter(isDark: ov.isDark),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const [0.0, 0.45, 1.0],
                  colors: [
                    Color.alphaBlend(
                      Colors.white.withValues(alpha: ov.isDark ? 0.10 : 0.35),
                      color,
                    ),
                    color,
                    color,
                  ],
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({required this.isDark});
  final bool isDark;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.55),
      Radius.circular(size.height / 2),
    );
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.35, 0.7, 1.0],
        colors: [
          Colors.white.withValues(alpha: isDark ? 0.55 : 0.95),
          Colors.white.withValues(alpha: isDark ? 0.18 : 0.45),
          Colors.white.withValues(alpha: isDark ? 0.05 : 0.15),
          Colors.white.withValues(alpha: isDark ? 0.28 : 0.60),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, rimPaint);
    final innerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
      ..color = Colors.white.withValues(alpha: isDark ? 0.10 : 0.20);
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2)),
    );
    canvas.drawRRect(rrect.deflate(3), innerPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LiquidGlassRimPainter old) => old.isDark != isDark;
}

class _LegacyNavColors {
  static Color pillBg(bool dark) =>
      dark ? const Color(0x1AFFFFFF) : const Color(0x33FFFFFF);
  static Color active(bool dark) =>
      dark ? const Color(0x33FFFFFF) : const Color(0x80DCE4FD);
  static Color activeFg(bool dark) =>
      dark ? Colors.white : const Color(0xFF3559C6);
  static Color inactive(bool dark) =>
      dark ? const Color(0xFF8E9AAD) : const Color(0xFF6B778C);
  static const addFg = Color(0xFF4169E1);
}

class OpenVaultFloatingPillNavBar extends StatefulWidget {
  const OpenVaultFloatingPillNavBar({
    super.key,
    required this.selectedTab,
    required this.onSelect,
    required this.onNewItem,
    this.showAddButton = true,
    this.addButtonOnLeft = false,
    this.quickMenuOpen = false,
    this.onQuickMenuOpenChange,
    this.hoveredQuickAction,
    this.onHoveredQuickActionChange,
    this.onTriggerQuickAction,
    this.onAddButtonCenterPositioned,
  });

  final MainTab selectedTab;
  final ValueChanged<MainTab> onSelect;
  final VoidCallback onNewItem;
  final bool showAddButton;
  final bool addButtonOnLeft;
  final bool quickMenuOpen;
  final ValueChanged<bool>? onQuickMenuOpenChange;
  final QuickMenuAction? hoveredQuickAction;
  final ValueChanged<QuickMenuAction?>? onHoveredQuickActionChange;
  final ValueChanged<QuickMenuAction>? onTriggerQuickAction;
  final ValueChanged<Offset>? onAddButtonCenterPositioned;

  @override
  State<OpenVaultFloatingPillNavBar> createState() =>
      _OpenVaultFloatingPillNavBarState();
}

class _OpenVaultFloatingPillNavBarState
    extends State<OpenVaultFloatingPillNavBar>
    with SingleTickerProviderStateMixin {
  final GlobalKey _addBtnKey = GlobalKey();
  final GlobalKey _pillInnerKey = GlobalKey();
  final Map<MainTab, GlobalKey> _slotKeys = {
    for (final tab in MainTab.values) tab: GlobalKey(),
  };
  final Map<MainTab, ({double left, double width})> _slotBounds = {};

  late final AnimationController _holdController;
  Timer? _holdTimer;
  Timer? _midTickTimer;

  bool _isDragging = false;
  double _dragFingerX = 0.0;
  late MainTab _hoveredTab;

  bool _isHoldingAdd = false;
  bool _addActivated = false;
  bool _closingOnUp = false;
  int? _activePointer;
  QuickMenuAction? _currentHoveredQuick;
  double _currentPillHeight = OvGlassParams.navPillHeightDp;
  bool _currentIsNarrow = false;

  @override
  void initState() {
    super.initState();
    _hoveredTab = widget.selectedTab;
    _holdController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: OvGlassParams.navHoldDurationMs),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureLayout());
  }

  @override
  void didUpdateWidget(covariant OpenVaultFloatingPillNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && oldWidget.selectedTab != widget.selectedTab) {
      _hoveredTab = widget.selectedTab;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureLayout());
  }

  void _measureLayout() {
    if (!mounted) return;
    _reportAddCenter();
    if (widget.quickMenuOpen) return;

    final innerBox =
        _pillInnerKey.currentContext?.findRenderObject() as RenderBox?;
    if (innerBox == null || !innerBox.hasSize) return;

    var changed = false;
    final nextBounds = Map<MainTab, ({double left, double width})>.from(
      _slotBounds,
    );

    for (final tab in MainTab.values) {
      final slotBox =
          _slotKeys[tab]?.currentContext?.findRenderObject() as RenderBox?;
      if (slotBox == null || !slotBox.hasSize) continue;
      final localTopLeft = innerBox.globalToLocal(
        slotBox.localToGlobal(Offset.zero),
      );
      final left = localTopLeft.dx;
      final width = slotBox.size.width;
      final prev = nextBounds[tab];
      if (prev == null ||
          (prev.left - left).abs() > 0.5 ||
          (prev.width - width).abs() > 0.5) {
        nextBounds[tab] = (left: left, width: width);
        changed = true;
      }
    }

    if (changed && mounted) {
      setState(() {
        _slotBounds
          ..clear()
          ..addAll(nextBounds);
      });
    }
  }

  void _reportAddCenter() {
    final ctx = _addBtnKey.currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final center = box.localToGlobal(box.size.center(Offset.zero));
    widget.onAddButtonCenterPositioned?.call(center);
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _midTickTimer?.cancel();
    _holdController.dispose();
    super.dispose();
  }

  void _cancelHoldTimers() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _midTickTimer?.cancel();
    _midTickTimer = null;
  }

  void _handleAddPointerDown(PointerDownEvent e) {
    if (_activePointer != null) return;
    _activePointer = e.pointer;

    if (widget.quickMenuOpen) {
      _closingOnUp = true;
      return;
    }

    _closingOnUp = false;
    _addActivated = false;
    _currentHoveredQuick = null;
    setState(() => _isHoldingAdd = true);

    HapticFeedback.selectionClick();
    _holdController.forward(from: 0.0);
    _cancelHoldTimers();

    _midTickTimer = Timer(
      const Duration(milliseconds: OvGlassParams.navHoldDurationMs ~/ 2),
      () {
        if (!mounted) return;
        HapticFeedback.selectionClick();
      },
    );

    _holdTimer = Timer(
      const Duration(milliseconds: OvGlassParams.navHoldDurationMs),
      () {
        if (!mounted) return;
        _addActivated = true;
        setState(() => _isHoldingAdd = false);
        HapticFeedback.mediumImpact();
        _reportAddCenter();
        widget.onQuickMenuOpenChange?.call(true);
      },
    );
  }

  void _handleAddPointerMove(PointerMoveEvent e) {
    if (e.pointer != _activePointer || _closingOnUp) return;

    final box = _addBtnKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final btnCenter = box.size.center(Offset.zero);
    final deltaFromCenter = e.localPosition - btnCenter;

    if (!_addActivated) {
      if (_isHoldingAdd && deltaFromCenter.distance > box.size.width * 0.90) {
        _cancelHoldTimers();
        _holdController.animateBack(
          0.0,
          duration: const Duration(milliseconds: 140),
        );
        setState(() => _isHoldingAdd = false);
      }
      return;
    }

    final hitRadius = _currentIsNarrow ? 44.0 : 52.0;
    final shift = _quickExpandedShiftDp(_currentPillHeight, _currentIsNarrow);
    final xSign = widget.addButtonOnLeft ? -1.0 : 1.0;

    QuickMenuAction? nearest;
    double bestDist = double.infinity;
    for (final action in QuickMenuAction.values) {
      final offset = _quickActionOffsetDp(action, _currentIsNarrow);
      final targetCenter = Offset(
        (shift + offset.dx) * xSign,
        shift + offset.dy,
      );
      final dist = (deltaFromCenter - targetCenter).distance;
      if (dist <= hitRadius && dist < bestDist) {
        bestDist = dist;
        nearest = action;
      }
    }

    if (nearest != _currentHoveredQuick) {
      _currentHoveredQuick = nearest;
      widget.onHoveredQuickActionChange?.call(nearest);
      if (nearest != null) {
        HapticFeedback.selectionClick();
      }
    }
  }

  void _handleAddPointerUp(PointerUpEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;

    if (_closingOnUp) {
      _closingOnUp = false;
      widget.onQuickMenuOpenChange?.call(false);
      return;
    }

    _cancelHoldTimers();

    if (!_addActivated) {
      final wasHolding = _isHoldingAdd;
      setState(() => _isHoldingAdd = false);
      _holdController.animateBack(
        0.0,
        duration: const Duration(milliseconds: 140),
      );

      final box = _addBtnKey.currentContext?.findRenderObject() as RenderBox?;
      final withinBounds =
          box == null ||
          !box.hasSize ||
          (e.localPosition - box.size.center(Offset.zero)).distance <=
              box.size.width * 0.90;
      if (wasHolding && withinBounds && !widget.quickMenuOpen) {
        HapticFeedback.selectionClick();
        widget.onNewItem();
      }
      return;
    }

    setState(() => _isHoldingAdd = false);
    _holdController.value = 0.0;
    final chosen = _currentHoveredQuick;
    _currentHoveredQuick = null;
    _addActivated = false;
    widget.onHoveredQuickActionChange?.call(null);
    if (chosen != null) {
      HapticFeedback.mediumImpact();
      widget.onQuickMenuOpenChange?.call(false);
      widget.onTriggerQuickAction?.call(chosen);
    }
  }

  void _handleAddPointerCancel(PointerCancelEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _closingOnUp = false;
    _addActivated = false;
    _currentHoveredQuick = null;
    _cancelHoldTimers();
    _holdController.animateBack(
      0.0,
      duration: const Duration(milliseconds: 140),
    );
    widget.onHoveredQuickActionChange?.call(null);
    setState(() => _isHoldingAdd = false);
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final screenW = MediaQuery.sizeOf(context).width;
    if (screenW <= 0) {
      return const SizedBox.shrink();
    }
    final isNarrow = screenW < 360;
    final pillHeight = isNarrow
        ? OvGlassParams.navNarrowPillHeightDp
        : OvGlassParams.navPillHeightDp;
    _currentPillHeight = pillHeight;
    _currentIsNarrow = isNarrow;

    final addGap = isNarrow
        ? OvGlassParams.navNarrowAddGapDp
        : OvGlassParams.navAddGapDp;
    final compactPillW = isNarrow
        ? OvGlassParams.navNarrowCompactPillWidthDp
        : OvGlassParams.navCompactPillWidthDp;
    final hPad = isNarrow ? OvSpacing.gutterMd : OvSpacing.gutterLg;
    final rowMaxW = math.max(
      0.0,
      math.min(OvGlassParams.navMaxWidthDp, screenW - hPad * 2),
    );
    final normalPillW = widget.showAddButton
        ? math.max(160.0, rowMaxW - addGap - pillHeight)
        : (isNarrow ? 228.0 : 280.0);
    final targetPillW = (widget.quickMenuOpen && widget.showAddButton)
        ? compactPillW
        : normalPillW;

    final tabs = MainTab.values;
    final activeTab = _isDragging ? _hoveredTab : widget.selectedTab;
    final activePillAlpha = widget.quickMenuOpen ? 0.0 : 1.0;

    final navPill = AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutBack,
      width: targetPillW,
      height: pillHeight,
      onEnd: () =>
          WidgetsBinding.instance.addPostFrameCallback((_) => _measureLayout()),
      child: _LegacyNavSurface(
        color: _LegacyNavColors.pillBg(ov.isDark),
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 6 : 8,
          vertical: isNarrow ? 6 : 7,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final innerW = constraints.maxWidth;
            // Compute the active pill from icon + label metrics instead of
            // measured slot bounds: measurement during the AnimatedSize
            // expansion captured a mid-animation (too narrow) width, so
            // the label spilled past the pill background.
            final hasMeasuredPill = innerW > 0;
            final targetWidth = hasMeasuredPill
                ? _activeSlotWidth(
                    context: context,
                    label: activeTab.label(l10n),
                    isNarrow: isNarrow,
                    innerWidth: innerW,
                  )
                : 0.0;
            final activeIndex = tabs.indexOf(activeTab);
            final restingLeft =
                activeIndex * math.max(0.0, innerW - targetWidth) / 2.0;
            final double targetLeft = hasMeasuredPill
                ? (_isDragging
                      ? (_dragFingerX - targetWidth / 2.0)
                            .clamp(0.0, math.max(0.0, innerW - targetWidth))
                            .toDouble()
                      : restingLeft)
                : 0.0;

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (d) {
                if (widget.quickMenuOpen || innerW <= 0) return;
                final idx = ((d.localPosition.dx / innerW) * tabs.length)
                    .floor()
                    .clamp(0, tabs.length - 1);
                setState(() {
                  _isDragging = true;
                  _dragFingerX = d.localPosition.dx;
                  _hoveredTab = tabs[idx];
                });
                HapticFeedback.selectionClick();
              },
              onHorizontalDragUpdate: (d) {
                if (!_isDragging || widget.quickMenuOpen || innerW <= 0) return;
                final idx = ((d.localPosition.dx / innerW) * tabs.length)
                    .floor()
                    .clamp(0, tabs.length - 1);
                setState(() {
                  _dragFingerX = d.localPosition.dx;
                  if (tabs[idx] != _hoveredTab) {
                    _hoveredTab = tabs[idx];
                    HapticFeedback.selectionClick();
                  }
                });
              },
              onHorizontalDragEnd: (_) {
                if (!_isDragging) return;
                final committed = _hoveredTab;
                setState(() => _isDragging = false);
                if (committed != widget.selectedTab) {
                  widget.onSelect(committed);
                }
              },
              onHorizontalDragCancel: () {
                setState(() {
                  _isDragging = false;
                  _hoveredTab = widget.selectedTab;
                });
              },
              child: Stack(
                key: _pillInnerKey,
                clipBehavior: Clip.none,
                children: [
                  if (hasMeasuredPill)
                    AnimatedPositioned(
                      duration: Duration(milliseconds: _isDragging ? 75 : 240),
                      curve: _isDragging
                          ? Curves.easeOut
                          : OvMotion.surfaceEnterCurve,
                      left: targetLeft,
                      top: 0,
                      bottom: 0,
                      width: targetWidth,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 160),
                        opacity: activePillAlpha,
                        child: AnimatedScale(
                          duration: const Duration(milliseconds: 150),
                          curve: Curves.easeOutBack,
                          scale: 1.0,
                          child: Transform.scale(
                            scaleX: _isDragging ? 1.04 : 1.0,
                            scaleY: _isDragging ? 0.96 : 1.0,
                            child: _LegacyNavSurface(
                              color: _LegacyNavColors.active(ov.isDark),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      for (final tab in tabs)
                        _buildTabSlot(
                          tab: tab,
                          active: !widget.quickMenuOpen && tab == activeTab,
                          innerWidth: innerW,
                          isNarrow: isNarrow,
                          l10n: l10n,
                          ov: ov,
                          fallbackActiveBg: !hasMeasuredPill,
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );

    final addButton = Listener(
      onPointerDown: _handleAddPointerDown,
      onPointerMove: _handleAddPointerMove,
      onPointerUp: _handleAddPointerUp,
      onPointerCancel: _handleAddPointerCancel,
      child: SizedBox(
        key: _addBtnKey,
        width: pillHeight,
        height: pillHeight,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: _holdController,
              builder: (context, _) {
                final pulseFraction = _holdController.value;
                if (pulseFraction <= 0.01 || widget.quickMenuOpen) {
                  return const SizedBox.shrink();
                }
                return OverflowBox(
                  maxWidth: pillHeight + 12,
                  maxHeight: pillHeight + 12,
                  child: CustomPaint(
                    size: Size.square(pillHeight + 12),
                    painter: _HoldChargeRingPainter(
                      progress: pulseFraction,
                      ringColor: ov.primary,
                      haloColor: _LegacyNavColors.active(ov.isDark)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                );
              },
            ),
            Semantics(
              button: true,
              label: l10n.newItem,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 110),
                opacity: widget.quickMenuOpen ? 0.0 : 1.0,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeOutBack,
                  scale: _isHoldingAdd ? 0.92 : 1.0,
                  child: _LegacyNavSurface(
                    isCircle: true,
                    color: _LegacyNavColors.pillBg(ov.isDark),
                    child: Center(
                      child: AnimatedBuilder(
                        animation: _holdController,
                        builder: (context, child) {
                          return Transform.rotate(
                            angle:
                                (_holdController.value * 20.0) *
                                math.pi /
                                180.0,
                            child: child,
                          );
                        },
                        child: Icon(
                          Symbols.add,
                          size: isNarrow ? 26.0 : 30.0,
                          color: _LegacyNavColors.addFg,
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
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 14),
        child: SizedBox(
          width: rowMaxW,
          height: pillHeight,
          child: Row(
            mainAxisAlignment: widget.showAddButton
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (widget.showAddButton && widget.addButtonOnLeft) ...[
                addButton,
                navPill,
              ] else ...[
                navPill,
                if (widget.showAddButton) addButton,
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Wrap-content width of the active slot: horizontal padding + icon +
  /// gap + label, capped so the two inactive tabs keep room.
  double _activeSlotWidth({
    required BuildContext context,
    required String label,
    required bool isNarrow,
    required double innerWidth,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: OpenVaultTheme.sansFontFamily,
          fontSize: isNarrow ? 14.0 : 17.0,
          fontWeight: FontWeight.w600,
        ),
      ),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final content =
        (isNarrow ? 14.0 : 18.0) * 2 +
        (isNarrow ? 24.0 : 30.0) +
        (isNarrow ? 6.0 : 8.0) +
        painter.width;
    final maxActiveWidth = math.max(84.0, innerWidth - 64.0);
    return math.min(content, maxActiveWidth);
  }

  Widget _buildTabSlot({
    required MainTab tab,
    required bool active,
    required double innerWidth,
    required bool isNarrow,
    required AppLocalizations l10n,
    required OpenVaultThemeTokens ov,
    required bool fallbackActiveBg,
  }) {
    final label = tab.label(l10n);
    final slotKey = _slotKeys[tab]!;
    final maxActiveWidth = innerWidth > 0
        ? math.max(84.0, innerWidth - 64.0)
        : 220.0;

    final activeWidth = active && innerWidth > 0
        ? _activeSlotWidth(
            context: context,
            label: label,
            isNarrow: isNarrow,
            innerWidth: innerWidth,
          )
        : null;
    final innerRow = Container(
      key: slotKey,
      width: activeWidth,
      constraints: active
          ? BoxConstraints(maxWidth: maxActiveWidth)
          : const BoxConstraints(),
      height: double.infinity,
      padding: active
          ? EdgeInsets.symmetric(horizontal: isNarrow ? 14 : 18)
          : EdgeInsets.zero,
      decoration: active && fallbackActiveBg
          ? BoxDecoration(
              color: _LegacyNavColors.active(ov.isDark),
              borderRadius: BorderRadius.circular(OvRadius.full),
            )
          : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.quickMenuOpen
            ? null
            : () {
                if (tab != widget.selectedTab) {
                  HapticFeedback.selectionClick();
                  widget.onSelect(tab);
                }
              },
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: OvMotion.surfaceEnterCurve,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.scale(
                  scale: active ? 1.08 : 0.94,
                  child: Icon(
                    tab.icon,
                    size: active ? (isNarrow ? 24.0 : 30.0) : 20.0,
                    fill: active ? 1.0 : 0.0,
                    color: active
                        ? _LegacyNavColors.activeFg(ov.isDark)
                        : _LegacyNavColors.inactive(ov.isDark),
                  ),
                ),
                if (active) ...[
                  SizedBox(width: isNarrow ? 6 : 8),
                  Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: OpenVaultTheme.sansFontFamily,
                      fontSize: isNarrow ? 14.0 : 17.0,
                      fontWeight: FontWeight.w600,
                      color: _LegacyNavColors.activeFg(ov.isDark),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    final wrapped = Semantics(
      button: true,
      selected: active,
      label: label,
      child: innerRow,
    );

    return active ? wrapped : Expanded(flex: 1, child: wrapped);
  }
}

class _HoldChargeRingPainter extends CustomPainter {
  const _HoldChargeRingPainter({
    required this.progress,
    required this.ringColor,
    required this.haloColor,
  });

  final double progress;
  final Color ringColor;
  final Color haloColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final strokePx = 3.5;
    final inset = strokePx / 2.0;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      size.width - strokePx,
      size.height - strokePx,
    );

    canvas.drawCircle(
      center,
      size.shortestSide / 2.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = haloColor,
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokePx
        ..strokeCap = StrokeCap.round
        ..color = ringColor,
    );
  }

  @override
  bool shouldRepaint(covariant _HoldChargeRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.ringColor != ringColor ||
      oldDelegate.haloColor != haloColor;
}

/// 100% Legacy Android Radial Speed-Dial Menu Overlay (`OnePassComponents.kt#AddItemsRadialMenuOverlay`)
/// with smooth reverse close animation, drag-hover illumination, burst halo ring, and morphed '+' -> '×' orb.
class AddItemsRadialMenuOverlay extends StatefulWidget {
  const AddItemsRadialMenuOverlay({
    super.key,
    required this.visible,
    required this.anchorCenter,
    this.hoveredAction,
    required this.onSelectAction,
    required this.onDismiss,
  });

  final bool visible;
  final Offset anchorCenter;
  final QuickMenuAction? hoveredAction;
  final ValueChanged<QuickMenuAction> onSelectAction;
  final VoidCallback onDismiss;

  @override
  State<AddItemsRadialMenuOverlay> createState() =>
      _AddItemsRadialMenuOverlayState();
}

class _AddItemsRadialMenuOverlayState extends State<AddItemsRadialMenuOverlay>
    with TickerProviderStateMixin {
  final GlobalKey _overlayKey = GlobalKey();
  late final AnimationController _openController;
  late final AnimationController _burstController;
  bool _keepMounted = false;
  QuickMenuAction? _activatedAction;

  @override
  void initState() {
    super.initState();
    _keepMounted = widget.visible;
    _openController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 200),
      value: widget.visible ? 1.0 : 0.0,
    );
    _openController.addStatusListener((status) {
      if (status == AnimationStatus.dismissed &&
          !widget.visible &&
          _keepMounted &&
          mounted) {
        setState(() {
          _keepMounted = false;
          _activatedAction = null;
        });
      }
    });
    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
  }

  @override
  void didUpdateWidget(covariant AddItemsRadialMenuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      setState(() {
        _keepMounted = true;
        _activatedAction = null;
      });
      _burstController.reset();
      _openController.forward();
    } else if (!widget.visible && oldWidget.visible) {
      _openController.reverse().then((_) {
        if (mounted && !widget.visible) {
          setState(() {
            _keepMounted = false;
            _activatedAction = null;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _openController.dispose();
    _burstController.dispose();
    super.dispose();
  }

  Future<void> _activateByTap(QuickMenuAction action) async {
    if (!widget.visible || _activatedAction != null) return;
    setState(() => _activatedAction = action);
    HapticFeedback.mediumImpact();
    await _burstController.forward(from: 0.0);
    if (!mounted) return;
    widget.onSelectAction(action);
  }

  @override
  Widget build(BuildContext context) {
    if (!_keepMounted || widget.anchorCenter == Offset.zero) {
      return const SizedBox.shrink();
    }

    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final screenW = MediaQuery.sizeOf(context).width;
    if (screenW <= 0) {
      return const SizedBox.shrink();
    }
    final isNarrow = screenW < 360;
    final pillH = isNarrow
        ? OvGlassParams.navNarrowPillHeightDp
        : OvGlassParams.navPillHeightDp;
    final expandedSize = _quickExpandedSizeDp(isNarrow);
    final actionSize = isNarrow ? 55.0 : 64.0;
    final shift = _quickExpandedShiftDp(pillH, isNarrow);

    final overlayBox =
        _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    final localAnchor = overlayBox != null && overlayBox.hasSize
        ? overlayBox.globalToLocal(widget.anchorCenter)
        : widget.anchorCenter;
    final isAnchorOnLeft = localAnchor.dx < screenW * 0.5;
    final xSign = isAnchorOnLeft ? -1.0 : 1.0;
    final expandedCenter = localAnchor + Offset(shift * xSign, shift);

    return Positioned.fill(
      key: _overlayKey,
      child: AnimatedBuilder(
        animation: Listenable.merge([_openController, _burstController]),
        builder: (context, _) {
          final p = Curves.easeOutBack.transform(
            _openController.value.clamp(0.0, 1.0),
          );
          final pClamped = _openController.value.clamp(0.0, 1.0);
          final scrimAlpha = 0.55 * pClamped;

          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (widget.visible && _activatedAction == null) {
                      HapticFeedback.selectionClick();
                      widget.onDismiss();
                    }
                  },
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(
                      sigmaX: 4.0 * pClamped,
                      sigmaY: 4.0 * pClamped,
                    ),
                    child: ColoredBox(
                      color: ov.inverseSurface.withValues(alpha: scrimAlpha),
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < QuickMenuAction.values.length; i++)
                _buildRadialAction(
                  context: context,
                  action: QuickMenuAction.values[i],
                  index: i,
                  p: p,
                  burst: _burstController.value,
                  localAnchor: localAnchor,
                  expandedCenter: expandedCenter,
                  actionSize: actionSize,
                  xSign: xSign,
                  isNarrow: isNarrow,
                  l10n: l10n,
                  ov: ov,
                ),
              _buildMorphedCloseButton(
                p: p,
                pClamped: pClamped,
                pillH: pillH,
                expandedSize: expandedSize,
                localAnchor: localAnchor,
                expandedCenter: expandedCenter,
                isNarrow: isNarrow,
                l10n: l10n,
                ov: ov,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRadialAction({
    required BuildContext context,
    required QuickMenuAction action,
    required int index,
    required double p,
    required double burst,
    required Offset localAnchor,
    required Offset expandedCenter,
    required double actionSize,
    required double xSign,
    required bool isNarrow,
    required AppLocalizations l10n,
    required OpenVaultThemeTokens ov,
  }) {
    final delayStart = index * 0.06;
    final itemProg = ((p - delayStart) / (1.0 - delayStart)).clamp(0.0, 1.08);
    final itemAlpha = itemProg.clamp(0.0, 1.0);
    final isHovered = widget.hoveredAction == action;
    final isActivated = _activatedAction == action;
    final isLit = isHovered || isActivated;
    final otherActivated = _activatedAction != null && !isActivated;

    final offsetDp = _quickActionOffsetDp(action, isNarrow);
    final targetCenter =
        expandedCenter + Offset(offsetDp.dx * xSign, offsetDp.dy);
    final currentCenter = Offset.lerp(localAnchor, targetCenter, itemProg)!;

    final hoverScale = isActivated ? 1.24 : (isLit ? 1.16 : 1.0);
    final dimFactor = otherActivated ? 0.42 : 1.0;
    final actionHalf = actionSize / 2.0;
    final glowSize = actionSize + 44.0;
    final glowHalf = glowSize / 2.0;

    final actionBg = isLit
        ? ov.onPrimaryContainer.withValues(alpha: 0.92)
        : ov.surfaceContainerLowest;
    final actionBorder = isActivated
        ? ov.navActiveFg
        : ov.navActiveFg.withValues(alpha: 0.75);
    final iconTint = isLit ? ov.navActiveFg : ov.onSurfaceVariant;
    final iconSize = switch (action) {
      QuickMenuAction.generator => isNarrow ? 27.0 : 31.0,
      _ => isNarrow ? 25.0 : 29.0,
    };

    return Stack(
      children: [
        if (isLit)
          Positioned(
            left: currentCenter.dx - glowHalf,
            top: currentCenter.dy - glowHalf,
            width: glowSize,
            height: glowSize,
            child: IgnorePointer(
              child: Opacity(
                opacity: itemAlpha,
                child: CustomPaint(
                  painter: _QuickGlowPainter(
                    haloPrimary: ov.onPrimaryContainer.withValues(
                      alpha: isActivated ? 0.72 : 0.45,
                    ),
                    haloSecondary: ov.primary.withValues(
                      alpha: isActivated ? 0.34 : 0.18,
                    ),
                    ringColor: ov.navActiveFg,
                    actionRadius: actionHalf,
                    burst: isActivated ? burst : null,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: currentCenter.dx - actionHalf,
          top: currentCenter.dy - actionHalf,
          width: actionSize,
          height: actionSize,
          child: Opacity(
            opacity: itemAlpha * dimFactor,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutBack,
              scale: math.max(0.0, itemProg) * hoverScale,
              child: Semantics(
                button: true,
                label: action.label(l10n),
                child: Tooltip(
                  message: action.label(l10n),
                  child: Material(
                    color: actionBg,
                    shape: CircleBorder(
                      side: isLit
                          ? BorderSide(
                              color: actionBorder,
                              width: isActivated ? 2.0 : 1.5,
                            )
                          : BorderSide.none,
                    ),
                    elevation: isActivated ? 14 : (isLit ? 10 : 4),
                    shadowColor: ov.secondary.withValues(alpha: 0.25),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _activateByTap(action),
                      child: Center(
                        child: Icon(
                          action.icon,
                          size: iconSize,
                          color: iconTint,
                        ),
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

  Widget _buildMorphedCloseButton({
    required double p,
    required double pClamped,
    required double pillH,
    required double expandedSize,
    required Offset localAnchor,
    required Offset expandedCenter,
    required bool isNarrow,
    required AppLocalizations l10n,
    required OpenVaultThemeTokens ov,
  }) {
    final currentSize = ui.lerpDouble(pillH, expandedSize, p.clamp(0.0, 1.06))!;
    final currentCenter = Offset.lerp(localAnchor, expandedCenter, p)!;
    final half = currentSize / 2.0;
    final currentIconSize = ui.lerpDouble(
      isNarrow ? 24.0 : 28.0,
      isNarrow ? 36.0 : 44.0,
      pClamped,
    )!;

    return Positioned(
      left: currentCenter.dx - half,
      top: currentCenter.dy - half,
      width: currentSize,
      height: currentSize,
      child: Semantics(
        button: true,
        label: l10n.vaultCancel,
        child: Material(
          color: ov.onPrimaryContainer.withValues(alpha: 0.94),
          shape: const CircleBorder(),
          elevation: 14,
          shadowColor: ov.secondary.withValues(alpha: 0.28),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              if (widget.visible && _activatedAction == null) {
                HapticFeedback.selectionClick();
                widget.onDismiss();
              }
            },
            child: Center(
              child: Transform.rotate(
                angle: (45.0 * p) * math.pi / 180.0,
                child: Icon(
                  Symbols.add,
                  size: currentIconSize,
                  color: ov.navActiveFg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickGlowPainter extends CustomPainter {
  const _QuickGlowPainter({
    required this.haloPrimary,
    required this.haloSecondary,
    required this.ringColor,
    required this.actionRadius,
    this.burst,
  });

  final Color haloPrimary;
  final Color haloSecondary;
  final Color ringColor;
  final double actionRadius;
  final double? burst;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2.0;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          stops: const [0.0, 0.55, 1.0],
          colors: [
            haloPrimary,
            haloSecondary,
            haloSecondary.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );

    if (burst != null) {
      final b = burst!;
      final ringAlpha = (1.0 - b).clamp(0.0, 1.0) * 0.85;
      final ringRadius = actionRadius * (0.95 + 0.67 * b);
      canvas.drawCircle(
        center,
        ringRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = ringColor.withValues(alpha: ringAlpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _QuickGlowPainter oldDelegate) =>
      oldDelegate.burst != burst ||
      oldDelegate.haloPrimary != haloPrimary ||
      oldDelegate.ringColor != ringColor;
}
