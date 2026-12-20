import 'dart:math' as math;

import 'tour_coachmark_overlay.dart';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';
import 'ov_animations.dart';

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
/// Liquid Glass nav surface — port of legacy main-branch
/// LiquidGlass.kt GlassStyle.PILL + LIQUID_GLASS_REFRACT_AGSL
/// (verified identical to local legacy copy 2026-12-19).
/// Legacy scaling: refraction 70 -> 20.3dp, dispersion 45 ->
/// 3.24dp, frost 4dp -> 2.88dp blur before refraction, depth
/// 20dp, rim 1.05dp, light -45deg @80%, inner white@20%.
/// The earlier rainbow distortion came from using raw 70/45 as
/// dp. Shader: shaders/liquid_glass_nav.frag. Falls back to
/// frosted blur + specular gradient + rim when the shader is
/// unsupported or still loading.
class _LegacyNavSurface extends StatefulWidget {
  const _LegacyNavSurface({
    required this.child,
    required this.color,
    this.padding = EdgeInsets.zero,
    this.refract = true,
  });
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;

  /// False for the active pill: legacy sampled the content layer
  /// directly, but a nested Flutter BackdropFilter would refract
  /// the already-refracted outer pill (double distortion).
  final bool refract;

  static Future<ui.FragmentProgram>? _programFuture;
  static Future<ui.FragmentProgram> _loadProgram() => _programFuture ??=
      ui.FragmentProgram.fromAsset('shaders/liquid_glass_nav.frag');

  @override
  State<_LegacyNavSurface> createState() => _LegacyNavSurfaceState();
}

class _LegacyNavSurfaceState extends State<_LegacyNavSurface> {
  ui.FragmentProgram? _program;
  Size? _pillSize;
  final _contentKey = GlobalKey();

  /// Backdrop region extends this far beyond the pill so the
  /// shader can sample real content outside it (legacy Compose
  /// sampled the full content layer; a bounds-clipped texture
  /// smeared edge pixels into ghost text / white wedges).
  static const double _margin = 30;

  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported) {
      _LegacyNavSurface._loadProgram()
          .then((program) {
            if (mounted) setState(() => _program = program);
          })
          .catchError((_) {});
    }
  }

  ui.ImageFilter _filter(BuildContext context, Size pillSize) {
    final ov = context.ov;
    final program = _program;
    if (program == null) {
      return ui.ImageFilter.blur(sigmaX: 2.88, sigmaY: 2.88);
    }
    final tint = widget.color;
    // Neutral grey rim — no blue/accent border on the nav.
    const accent = Color(0xFF8A9199);
    final pr = MediaQuery.devicePixelRatioOf(context);
    final shader = program.fragmentShader()
      // Indices 0-1 are u_size, set by the engine to the bound
      // texture size; do not set them here. 2-5: u_rect, the
      // pill rect inside the extended backdrop region (px).
      ..setFloat(2, _margin * pr)
      ..setFloat(3, _margin * pr)
      ..setFloat(4, pillSize.width * pr)
      ..setFloat(5, pillSize.height * pr)
      ..setFloat(6, tint.r)
      ..setFloat(7, tint.g)
      ..setFloat(8, tint.b)
      ..setFloat(9, tint.a)
      ..setFloat(10, accent.r)
      ..setFloat(11, accent.g)
      ..setFloat(12, accent.b)
      ..setFloat(13, accent.a)
      ..setFloat(14, pr)
      ..setFloat(15, ov.isDark ? 1.0 : 0.0);
    return ui.ImageFilter.shader(shader);
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final radius = BorderRadius.circular(OvRadius.full);
    if (!widget.refract) {
      // Active pill: clear liquid glass — translucent white over a
      // backdrop blur with a specular sheen and rim, never a solid
      // blue/accent fill (Bùi 2026-12-20). Icon/label carry accent.
      return ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: CustomPaint(
            foregroundPainter: _LiquidGlassRimPainter(
              isDark: ov.isDark,
              accent: const Color(0xFF8A9199),
            ),
            child: Container(
              padding: widget.padding,
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const [0.0, 0.45, 1.0],
                  colors: [
                    Colors.white.withValues(alpha: ov.isDark ? 0.22 : 0.55),
                    widget.color,
                    Colors.white.withValues(alpha: ov.isDark ? 0.06 : 0.18),
                  ],
                ),
              ),
              child: widget.child,
            ),
          ),
        ),
      );
    }
    final usingShader = _program != null && _pillSize != null;
    final content = NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final size = _contentKey.currentContext?.size;
          if (mounted && size != null && size != _pillSize) {
            setState(() => _pillSize = size);
          }
        });
        return true;
      },
      child: SizeChangedLayoutNotifier(
        child: Container(
          key: _contentKey,
          padding: widget.padding,
          decoration: usingShader
              ? null
              : BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    stops: const [0.0, 0.45, 1.0],
                    colors: [
                      Color.alphaBlend(
                        Colors.white.withValues(alpha: ov.isDark ? 0.10 : 0.35),
                        widget.color,
                      ),
                      widget.color,
                      widget.color,
                    ],
                  ),
                ),
          child: widget.child,
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius),
      child: usingShader
          ? Stack(
              clipBehavior: Clip.none,
              children: [
                // Extended backdrop: shader is transparent
                // outside the pill, so surrounding content is
                // untouched; IgnorePointer keeps touches on
                // the pill content only.
                Positioned(
                  left: -_margin,
                  top: -_margin,
                  width: _pillSize!.width + _margin * 2,
                  height: _pillSize!.height + _margin * 2,
                  child: IgnorePointer(
                    child: BackdropFilter(
                      filter: _filter(context, _pillSize!),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                content,
              ],
            )
          : ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 2.88, sigmaY: 2.88),
                child: CustomPaint(
                  foregroundPainter: _LiquidGlassRimPainter(
                    isDark: ov.isDark,
                    accent: const Color(0xFF8A9199),
                  ),
                  child: content,
                ),
              ),
            ),
    );
  }
}

class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({required this.isDark, required this.accent});
  final bool isDark;
  final Color accent;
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
        stops: const [0.0, 0.5, 1.0],
        colors: [
          Colors.white.withValues(alpha: isDark ? 0.50 : 0.92),
          Colors.white.withValues(alpha: isDark ? 0.11 : 0.27),
          accent.withValues(alpha: isDark ? 0.32 : 0.35),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, rimPaint);
    final innerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
      ..color = Colors.white.withValues(alpha: 0.20);
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2)),
    );
    canvas.drawRRect(rrect.deflate(3), innerPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LiquidGlassRimPainter old) =>
      old.isDark != isDark || old.accent != accent;
}

/// Compose `spring(dampingRatio, stiffness)` equivalent (legacy nav
/// motion): mass 1, damping = ratio * 2 * sqrt(stiffness). Compose
/// stiffness constants: MediumLow 400, Medium 1500, High 10000.
class _LegacySpringValue extends StatefulWidget {
  const _LegacySpringValue({
    required this.target,
    required this.dampingRatio,
    required this.stiffness,
    required this.builder,
  });
  final double target;
  final double dampingRatio;
  final double stiffness;
  final Widget Function(BuildContext context, double value) builder;
  @override
  State<_LegacySpringValue> createState() => _LegacySpringValueState();
}

class _LegacySpringValueState extends State<_LegacySpringValue>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: widget.target,
  );

  void _animate() {
    final simulation = SpringSimulation(
      SpringDescription(
        mass: 1,
        stiffness: widget.stiffness,
        damping: widget.dampingRatio * 2 * math.sqrt(widget.stiffness),
      ),
      _controller.value,
      widget.target,
      _controller.velocity,
    );
    _controller.animateWith(simulation);
  }

  @override
  void didUpdateWidget(covariant _LegacySpringValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = widget.target;
      return;
    }
    if (oldWidget.target != widget.target ||
        oldWidget.dampingRatio != widget.dampingRatio ||
        oldWidget.stiffness != widget.stiffness) {
      _animate();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.builder(context, widget.target);
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => widget.builder(context, _controller.value),
    );
  }
}

class _LegacyNavColors {
  /// Neutral grey nav background, independent of accent colour.
  static Color pillBg(bool dark) =>
      dark ? const Color(0x40272A2E) : const Color(0x8CE8EAED);

  /// Grey glass tint for the active pill — no blue/accent fill
  /// or border; icon/label still carry the accent.
  static Color active(bool dark) =>
      dark ? const Color(0x33B8BDC4) : const Color(0x73D9DDE2);
  static Color inactive(bool dark) =>
      dark ? const Color(0xFF8E9AAD) : const Color(0xFF6B778C);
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

    final navPill = TourTarget(
      id: 'items-vault-plus',
      child: _LegacySpringValue(
        target: targetPillW,
        dampingRatio: 0.78,
        stiffness: 400,
        builder: (context, pillW) => SizedBox(
          width: pillW,
          height: pillHeight,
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
                    ovHapticSelection();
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
                        ovHapticSelection();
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
                        _LegacySpringValue(
                          target: targetLeft,
                          dampingRatio: _isDragging ? 0.88 : 0.72,
                          stiffness: _isDragging ? 10000 : 400,
                          builder: (context, pillLeft) => _LegacySpringValue(
                            target: targetWidth,
                            dampingRatio: 0.78,
                            stiffness: 400,
                            builder: (context, pillWidth) => _LegacySpringValue(
                              target: _isDragging ? 1.0 : 0.0,
                              dampingRatio: 0.65,
                              stiffness: 1500,
                              builder: (context, dragT) {
                                final travel = (targetLeft - pillLeft).abs();
                                final stretch = (travel / 140).clamp(0.0, 0.10);
                                return Positioned(
                                  left: pillLeft,
                                  top: 0,
                                  bottom: 0,
                                  width: pillWidth,
                                  child: Transform.scale(
                                    scaleX: 1.0 + stretch + 0.03 * dragT,
                                    scaleY: 1.0 - stretch * 0.5 - 0.03 * dragT,
                                    child: _LegacyNavSurface(
                                      color: _LegacyNavColors.active(ov.isDark),
                                      refract: false,
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      for (var i = 0; i < tabs.length; i++)
                        _buildTabSlot(
                          tab: tabs[i],
                          active: tabs[i] == activeTab,
                          innerWidth: innerW,
                          targetLeft: () {
                            final inactiveWidth = (innerW - targetWidth) / 2;
                            if (i < activeIndex) return i * inactiveWidth;
                            if (i == activeIndex) {
                              return activeIndex * inactiveWidth;
                            }
                            return activeIndex * inactiveWidth +
                                targetWidth +
                                (i - activeIndex - 1) * inactiveWidth;
                          }(),
                          targetWidth: i == activeIndex
                              ? targetWidth
                              : (innerW - targetWidth) / 2,
                          isNarrow: isNarrow,
                          l10n: l10n,
                          ov: ov,
                          fallbackActiveBg: !hasMeasuredPill,
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    final addButton = TourTarget(
      id: 'vp-add-encrypted',
      child: TourTarget(
        id: 'quick-menu',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _isPressingAdd = true),
          onTapUp: (_) => setState(() => _isPressingAdd = false),
          onTapCancel: () => setState(() => _isPressingAdd = false),
          onTap: () {
            ovHapticSelection();
            widget.onNewItem();
          },
          child: SizedBox(
            width: pillHeight,
            height: pillHeight,
            child: Semantics(
              button: true,
              label: l10n.newItem,
              // Legacy '+' exactly (Bùi 2026-12-19, no quick action):
              // GlassStyle.PILL circle tinted floatingPillBg, rounded add
              // icon 26/30 in floatingAddFg, press scale spring
              // (damping 0.55, stiffness Medium) to 0.92. Tap only — no
              // hold, no charge ring, no radial menu.
              child: _LegacySpringValue(
                target: _isPressingAdd ? 0.92 : 1.0,
                dampingRatio: 0.55,
                stiffness: 1500,
                builder: (context, pressScale) => Transform.scale(
                  scale: pressScale,
                  child: _LegacyNavSurface(
                    color: _LegacyNavColors.pillBg(ov.isDark),
                    child: Center(
                      child: Icon(
                        Symbols.add,
                        size: isNarrow ? 26.0 : 30.0,
                        color: ov.primaryContainer,
                      ),
                    ),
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
    required double targetLeft,
    required double targetWidth,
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

    final innerRow = Container(
      key: slotKey,
      width: targetWidth,
      constraints: BoxConstraints(maxWidth: maxActiveWidth),
      height: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8),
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
            ovHapticSelection();
            widget.onSelect(tab);
          }
        },
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Legacy: icon scale spring (0.52, Medium) 0.94<->1.08,
              // tint spring (MediumLow), label expand spring
              // (0.75, MediumLow) + fadeIn 180 / shrink (0.85, Medium)
              // + fadeOut 110.
              _LegacySpringValue(
                target: active ? 1.0 : 0.0,
                dampingRatio: 0.52,
                stiffness: 1500,
                builder: (context, iconT) => Transform.scale(
                  scale: 0.94 + 0.14 * iconT,
                  child: Icon(
                    tab.icon,
                    size:
                        20.0 +
                        ((isNarrow ? 24.0 : 30.0) - 20.0) *
                            iconT.clamp(0.0, 1.0),
                    fill: iconT.clamp(0.0, 1.0),
                    color: Color.lerp(
                      _LegacyNavColors.inactive(ov.isDark),
                      ov.primaryContainer,
                      iconT.clamp(0.0, 1.0),
                    ),
                  ),
                ),
              ),
              _LegacySpringValue(
                target: active ? 1.0 : 0.0,
                dampingRatio: active ? 0.75 : 0.85,
                stiffness: active ? 400 : 1500,
                builder: (context, labelT) => ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: labelT.clamp(0.0, 1.0),
                    child: AnimatedOpacity(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : Duration(milliseconds: active ? 180 : 110),
                      opacity: active ? 1 : 0,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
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
                              color: Color.lerp(
                                _LegacyNavColors.inactive(ov.isDark),
                                ov.primaryContainer,
                                labelT.clamp(0.0, 1.0),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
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

    return _LegacySpringValue(
      target: targetLeft,
      dampingRatio: 0.72,
      stiffness: 400,
      builder: (context, left) => _LegacySpringValue(
        target: targetWidth,
        dampingRatio: 0.78,
        stiffness: 400,
        builder: (context, width) => Positioned(
          left: left,
          top: 0,
          bottom: 0,
          width: width,
          child: wrapped,
        ),
      ),
    );
  }
}
