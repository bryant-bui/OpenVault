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

/// 100% Legacy Android Floating Pill 3-tab Bottom Navigation Bar + detached circular '+' CTA
/// (`android/.../OnePassComponents.kt#OpenVaultFloatingPillNavBar`):
/// - Measured sliding Liquid Glass active pill under finger scrub + squash-and-stretch
/// - Active tab expands (`wrapContentWidth`, `30dp` filled icon + `17sp SemiBold` label)
/// - Inactive tabs stay compact (`weight(1f)`, `20dp` outline icon, no text)
/// - '+' orb tap creates a new item.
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
  });
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;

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

/// Bold '+' glyph for the add button: two round-capped strokes.
class _BoldPlusPainter extends CustomPainter {
  const _BoldPlusPainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final c = size.center(Offset.zero);
    final half = size.width / 2;
    canvas.drawLine(
      Offset(c.dx - half, c.dy),
      Offset(c.dx + half, c.dy),
      paint,
    );
    canvas.drawLine(
      Offset(c.dx, c.dy - half),
      Offset(c.dx, c.dy + half),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BoldPlusPainter old) =>
      old.color != color || old.strokeWidth != strokeWidth;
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
  static const addBg = Color(0xFF2454E8);
  static const addFg = Colors.white;
}

class OpenVaultFloatingPillNavBar extends StatefulWidget {
  const OpenVaultFloatingPillNavBar({
    super.key,
    required this.selectedTab,
    required this.onSelect,
    required this.onNewItem,
    this.showAddButton = true,
    this.addButtonOnLeft = false,
  });

  final MainTab selectedTab;
  final ValueChanged<MainTab> onSelect;
  final VoidCallback onNewItem;
  final bool showAddButton;
  final bool addButtonOnLeft;

  @override
  State<OpenVaultFloatingPillNavBar> createState() =>
      _OpenVaultFloatingPillNavBarState();
}

class _OpenVaultFloatingPillNavBarState
    extends State<OpenVaultFloatingPillNavBar> {
  final GlobalKey _pillInnerKey = GlobalKey();
  final Map<MainTab, GlobalKey> _slotKeys = {
    for (final tab in MainTab.values) tab: GlobalKey(),
  };
  final Map<MainTab, ({double left, double width})> _slotBounds = {};

  bool _isDragging = false;
  double _dragFingerX = 0.0;
  late MainTab _hoveredTab;

  bool _isPressingAdd = false;

  @override
  void initState() {
    super.initState();
    _hoveredTab = widget.selectedTab;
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
    final addGap = isNarrow
        ? OvGlassParams.navNarrowAddGapDp
        : OvGlassParams.navAddGapDp;
    final hPad = isNarrow ? OvSpacing.gutterMd : OvSpacing.gutterLg;
    final rowMaxW = math.max(
      0.0,
      math.min(OvGlassParams.navMaxWidthDp, screenW - hPad * 2),
    );
    final normalPillW = widget.showAddButton
        ? math.max(160.0, rowMaxW - addGap - pillHeight)
        : (isNarrow ? 228.0 : 280.0);
    final targetPillW = normalPillW;

    final tabs = MainTab.values;
    final activeTab = _isDragging ? _hoveredTab : widget.selectedTab;
    const activePillAlpha = 1.0;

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
                if (innerW <= 0) return;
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
                if (!_isDragging || innerW <= 0) return;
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
                          active: tab == activeTab,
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

    final addButton = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _isPressingAdd = true),
      onTapUp: (_) => setState(() => _isPressingAdd = false),
      onTapCancel: () => setState(() => _isPressingAdd = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onNewItem();
      },
      child: SizedBox(
        width: pillHeight,
        height: pillHeight,
        child: Semantics(
          button: true,
          label: l10n.newItem,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutBack,
            scale: _isPressingAdd ? 0.92 : 1.0,
            // Bùi 2026-12-18: '+' is flat solid blue — no Liquid Glass
            // (no blur, gradient, rim or shadow) on this button — with
            // a white border ring and a bold, thick-stroke plus glyph
            // (drawn, so the stroke weight is exact on every font).
            child: Container(
              decoration: BoxDecoration(
                color: _LegacyNavColors.addBg,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.05),
              ),
              child: Center(
                child: CustomPaint(
                  size: Size.square(isNarrow ? 20.0 : 22.0),
                  painter: _BoldPlusPainter(
                    color: _LegacyNavColors.addFg,
                    strokeWidth: isNarrow ? 4.0 : 4.4,
                  ),
                ),
              ),
            ),
          ),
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
        onTap: () {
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
