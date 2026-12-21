import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';
import 'ov_animations.dart';
import 'tour_coachmark_overlay.dart';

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

/// Exact Figma 11:3093 + Semantic/Light tokens for the floating pill nav.
abstract final class _NavGlassColors {
  static Color glassTint(bool dark) =>
      dark ? const Color(0x4020242F) : const Color(0x73FFFFFF);

  static Color glassBorder(bool dark) =>
      dark ? const Color(0x1AFFFFFF) : const Color(0x1420242F);

  static Color fallbackBg(bool dark) =>
      dark ? const Color(0xBF20242F) : const Color(0xD9FFFFFF);

  static Color fallbackActive(bool dark) =>
      dark ? const Color(0x40FFFFFF) : const Color(0xB8FFFFFF);

  static Color inactiveFg(bool dark) =>
      dark ? const Color(0xFF8E9AAD) : const Color(0xFF6B778C);

  /// User-selected accent, slightly lifted in Dark Mode so active icon,
  /// label, and '+' glyph stay crisp over dark translucent glass.
  static Color accentFg(OpenVaultThemeTokens ov) => ov.isDark
      ? Color.lerp(ov.primaryContainer, Colors.white, 0.24)!
      : ov.primaryContainer;
}

/// Compose `spring(dampingRatio, stiffness)` equivalent: mass 1,
/// damping = ratio * 2 * sqrt(stiffness).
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

/// Fallback painter used only when Impeller `ImageFilter.shader` is unavailable
/// (API 28 / Skia / widget tests). Draws translucent nav fill (`#20242F@75%`
/// Dark / `#FFFFFF@85%` Light), clear sculpted active capsule, glass border,
/// and `-45deg` specular rim (no drop shadow).
class _FallbackNavGlassPainter extends CustomPainter {
  const _FallbackNavGlassPainter({
    required this.outerRect,
    required this.activeRect,
    required this.addRect,
    required this.isDark,
    required this.accent,
  });

  final Rect outerRect;
  final Rect activeRect;
  final Rect addRect;
  final bool isDark;
  final Color accent;

  void _drawCapsuleSurface(
    Canvas canvas,
    Rect rect, {
    required Color fill,
    required bool isActiveLens,
  }) {
    if (rect.width <= 0 || rect.height <= 0) return;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height * 0.5),
    );

    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.45, 1.0],
          colors: isActiveLens
              ? [
                  Colors.white.withValues(alpha: isDark ? 0.24 : 0.78),
                  isDark
                      ? fill
                      : Color.alphaBlend(
                          accent.withValues(alpha: 0.14),
                          fill,
                        ),
                  Colors.white.withValues(alpha: isDark ? 0.06 : 0.36),
                ]
              : [
                  Color.alphaBlend(
                    Colors.white.withValues(alpha: isDark ? 0.08 : 0.25),
                    fill,
                  ),
                  fill,
                  fill,
                ],
        ).createShader(rect),
    );

    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = isActiveLens && !isDark
            ? const Color(0x2E20242F)
            : _NavGlassColors.glassBorder(isDark),
    );

    canvas.drawRRect(
      rrect.deflate(0.55),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.05
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.5, 1.0],
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.52 : 0.90),
            Colors.white.withValues(alpha: isDark ? 0.10 : 0.24),
            accent.withValues(alpha: isDark ? 0.30 : 0.26),
          ],
        ).createShader(rect),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    _drawCapsuleSurface(
      canvas,
      outerRect,
      fill: _NavGlassColors.fallbackBg(isDark),
      isActiveLens: false,
    );
    _drawCapsuleSurface(
      canvas,
      activeRect,
      fill: _NavGlassColors.fallbackActive(isDark),
      isActiveLens: true,
    );
    _drawCapsuleSurface(
      canvas,
      addRect,
      fill: _NavGlassColors.fallbackBg(isDark),
      isActiveLens: false,
    );
  }

  @override
  bool shouldRepaint(_FallbackNavGlassPainter old) =>
      old.outerRect != outerRect ||
      old.activeRect != activeRect ||
      old.addRect != addRect ||
      old.isDark != isDark ||
      old.accent != accent;
}

/// Floating Pill 3-tab Bottom Navigation Bar + detached circular '+' CTA
/// rendered in a single ClipRect-bounded Impeller `BackdropFilter(ImageFilter.shader)`
/// footer strip (`shaders/liquid_glass_nav.frag`) matching Figma 11:3093.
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

  static Future<ui.FragmentProgram>? _programFuture;
  static Future<ui.FragmentProgram> _loadProgram() => _programFuture ??=
      ui.FragmentProgram.fromAsset('shaders/liquid_glass_nav.frag');

  @override
  State<OpenVaultFloatingPillNavBar> createState() =>
      _OpenVaultFloatingPillNavBarState();
}

class _OpenVaultFloatingPillNavBarState
    extends State<OpenVaultFloatingPillNavBar> {
  /// Internal comparison toggle (no user setting): false keeps footer blur
  /// OFF by clipping BackdropFilter strictly to the pill/+ union path.
  static const bool _enableFooterProgressiveBlur = false;

  /// Hardware separable Gaussian blur applied BEFORE refraction (matching
  /// legacy LiquidGlass.kt), band-limiting thin 1px strokes/text so curved
  /// refraction stays silky smooth with 1-3 shader taps and zero milkiness.
  static const double _preBlurSigmaDp = 2.2;

  final GlobalKey _stripKey = GlobalKey();
  Offset? _measuredStripOrigin;
  Size? _lastScreenSize;
  ui.FragmentProgram? _program;
  bool _isDragging = false;
  double _dragFingerX = 0.0;
  late MainTab _hoveredTab;
  bool _isPressingAdd = false;

  @override
  void initState() {
    super.initState();
    _hoveredTab = widget.selectedTab;
    if (ui.ImageFilter.isShaderFilterSupported) {
      OpenVaultFloatingPillNavBar._loadProgram()
          .then((program) {
            if (mounted) setState(() => _program = program);
          })
          .catchError((_) {});
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncStripOrigin());
  }

  @override
  void didUpdateWidget(covariant OpenVaultFloatingPillNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && oldWidget.selectedTab != widget.selectedTab) {
      _hoveredTab = widget.selectedTab;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncStripOrigin());
  }

  void _syncStripOrigin() {
    if (!mounted) return;
    final box = _stripKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero);
    final prev = _measuredStripOrigin;
    if (prev == null ||
        (prev.dx - origin.dx).abs() > 0.5 ||
        (prev.dy - origin.dy).abs() > 0.5) {
      setState(() => _measuredStripOrigin = origin);
    }
  }

  ui.ImageFilter _buildStripFilter({
    required ui.FragmentProgram program,
    required Rect stripRect,
    required Rect outerRect,
    required Rect activeRect,
    required Rect addRect,
    required double topFeather,
    required OpenVaultThemeTokens ov,
    required double pr,
    required double dragStretch,
  }) {
    final tint = _NavGlassColors.glassTint(ov.isDark);
    final border = _NavGlassColors.glassBorder(ov.isDark);
    final accent = _NavGlassColors.accentFg(ov);
    final ox = stripRect.left;
    final oy = stripRect.top;
    final shader = program.fragmentShader()
      // 0..1 are engine-injected u_size (backdrop texture size in physical px).
      // Pass all geometry in screen-space physical px; shader shifts to
      // clip-local automatically if a backend crops u_texture to ClipRect.
      ..setFloat(2, ox * pr)
      ..setFloat(3, oy * pr)
      ..setFloat(4, stripRect.width * pr)
      ..setFloat(5, stripRect.height * pr)
      ..setFloat(6, (ox + outerRect.left) * pr)
      ..setFloat(7, (oy + outerRect.top) * pr)
      ..setFloat(8, outerRect.width * pr)
      ..setFloat(9, outerRect.height * pr)
      ..setFloat(10, (ox + activeRect.left) * pr)
      ..setFloat(11, (oy + activeRect.top) * pr)
      ..setFloat(12, activeRect.width * pr)
      ..setFloat(13, activeRect.height * pr)
      ..setFloat(14, (ox + addRect.left) * pr)
      ..setFloat(15, (oy + addRect.top) * pr)
      ..setFloat(16, addRect.width * pr)
      ..setFloat(17, addRect.height * pr)
      ..setFloat(18, tint.r)
      ..setFloat(19, tint.g)
      ..setFloat(20, tint.b)
      ..setFloat(21, tint.a)
      ..setFloat(22, border.r)
      ..setFloat(23, border.g)
      ..setFloat(24, border.b)
      ..setFloat(25, border.a)
      ..setFloat(26, accent.r)
      ..setFloat(27, accent.g)
      ..setFloat(28, accent.b)
      ..setFloat(29, accent.a)
      ..setFloat(30, pr)
      ..setFloat(31, ov.isDark ? 1.0 : 0.0)
      ..setFloat(32, dragStretch)
      ..setFloat(33, topFeather * pr);
    // Hardware bilinear sampling avoids nearest-neighbor shimmer on refraction.
    return ui.ImageFilter.shader(shader, filterQuality: FilterQuality.low);
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final screenSize = MediaQuery.sizeOf(context);
    final screenW = screenSize.width;
    if (screenW <= 0) return const SizedBox.shrink();

    final pr = MediaQuery.devicePixelRatioOf(context);
    // Use viewPadding (immune to soft keyboard viewInsets) so the footer
    // strip stays anchored to the physical bottom edge when keyboard opens.
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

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
    final pillW = widget.showAddButton
        ? math.max(160.0, rowMaxW - addGap - pillHeight)
        : (isNarrow ? 228.0 : 280.0);

    // Full-width footer strip matching Figma 11:3093 Frame 65 (390x98):
    // minimal 4dp top feather for rim AA so cards above the nav stay crisp
    // while full-screen u_texture supplies real pixels for top-edge refraction.
    const topFeather = 4.0;
    const bottomGap = 8.0;
    final stripH = topFeather + pillHeight + bottomGap + bottomInset;
    if (_lastScreenSize != screenSize) {
      _lastScreenSize = screenSize;
      _measuredStripOrigin = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncStripOrigin());
    }
    final defaultOrigin = Offset(0.0, math.max(0.0, screenSize.height - stripH));
    final stripOrigin = _measuredStripOrigin ?? defaultOrigin;
    final stripRect = stripOrigin & Size(screenW, stripH);
    final rowLeft = (screenW - rowMaxW) * 0.5;
    final pillTop = topFeather;

    final padH = isNarrow ? 6.0 : 8.0;
    final padV = isNarrow ? 6.0 : 7.0;
    final innerW = math.max(0.0, pillW - padH * 2);
    final innerH = math.max(0.0, pillHeight - padV * 2);

    final tabs = MainTab.values;
    final activeTab = _isDragging ? _hoveredTab : widget.selectedTab;
    final activeIndex = tabs.indexOf(activeTab);
    final targetActiveW = innerW > 0
        ? _activeSlotWidth(
            context: context,
            label: activeTab.label(l10n),
            isNarrow: isNarrow,
            innerWidth: innerW,
          )
        : 0.0;
    final restingLeft =
        activeIndex * math.max(0.0, innerW - targetActiveW) / 2.0;
    final targetLeft = innerW > 0
        ? (_isDragging
              ? (_dragFingerX - targetActiveW * 0.5)
                    .clamp(0.0, math.max(0.0, innerW - targetActiveW))
                    .toDouble()
              : restingLeft)
        : 0.0;

    final outerLeft = widget.showAddButton
        ? (widget.addButtonOnLeft ? rowLeft + rowMaxW - pillW : rowLeft)
        : (screenW - pillW) * 0.5;
    final outerRect = Rect.fromLTWH(outerLeft, pillTop, pillW, pillHeight);
    final baseAddLeft = widget.addButtonOnLeft
        ? rowLeft
        : rowLeft + rowMaxW - pillHeight;
    final baseAddCenter = Offset(
      baseAddLeft + pillHeight * 0.5,
      pillTop + pillHeight * 0.5,
    );

    final accentFg = _NavGlassColors.accentFg(ov);
    final program = _program;

    return SizedBox(
      key: _stripKey,
      width: screenW,
      height: stripH,
      child: _LegacySpringValue(
        target: targetLeft,
        dampingRatio: _isDragging ? 0.88 : 0.72,
        stiffness: _isDragging ? 10000 : 400,
        builder: (context, pillLeft) => _LegacySpringValue(
          target: targetActiveW,
          dampingRatio: 0.78,
          stiffness: 400,
          builder: (context, pillWidth) => _LegacySpringValue(
            target: _isDragging ? 1.0 : 0.0,
            dampingRatio: 0.65,
            stiffness: 1500,
            builder: (context, dragT) => _LegacySpringValue(
              target: _isPressingAdd ? 0.92 : 1.0,
              dampingRatio: 0.55,
              stiffness: 1500,
              builder: (context, addScale) {
                final travel = (targetLeft - pillLeft).abs();
                final stretch = (travel / 140.0).clamp(0.0, 0.10);
                final sx = 1.0 + stretch + 0.03 * dragT;
                final sy = 1.0 - stretch * 0.5 - 0.03 * dragT;
                final stretchedW = math.min(pillWidth * sx, innerW + padH);
                final stretchedH = math.max(1.0, innerH * sy);
                final rawCx = outerRect.left + padH + pillLeft + pillWidth * 0.5;
                final minCx = outerRect.left + 2.0 + stretchedW * 0.5;
                final maxCx = outerRect.right - 2.0 - stretchedW * 0.5;
                final clampedCx = maxCx >= minCx
                    ? rawCx.clamp(minCx, maxCx).toDouble()
                    : outerRect.center.dx;
                final activeRect = innerW > 0
                    ? Rect.fromCenter(
                        center: Offset(clampedCx, outerRect.center.dy),
                        width: stretchedW,
                        height: stretchedH,
                      )
                    : Rect.zero;
                final addRect = widget.showAddButton
                    ? Rect.fromCenter(
                        center: baseAddCenter,
                        width: pillHeight * addScale,
                        height: pillHeight * addScale,
                      )
                    : Rect.zero;
                final dragStretch = (stretch * 10.0 + dragT).clamp(0.0, 1.0);

                final navPillInteractive = TourTarget(
                  id: 'items-vault-plus',
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: padH,
                      vertical: padV,
                    ),
                    child: GestureDetector(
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
                        clipBehavior: Clip.none,
                        children: [
                          for (var i = 0; i < tabs.length; i++)
                            _buildTabSlot(
                              tab: tabs[i],
                              active: tabs[i] == activeTab,
                              innerWidth: innerW,
                              targetLeft: () {
                                final inactiveW = (innerW - targetActiveW) / 2;
                                if (i < activeIndex) return i * inactiveW;
                                if (i == activeIndex) {
                                  return activeIndex * inactiveW;
                                }
                                return activeIndex * inactiveW +
                                    targetActiveW +
                                    (i - activeIndex - 1) * inactiveW;
                              }(),
                              targetWidth: i == activeIndex
                                  ? targetActiveW
                                  : (innerW - targetActiveW) / 2,
                              isNarrow: isNarrow,
                              l10n: l10n,
                              ov: ov,
                              accentFg: accentFg,
                            ),
                        ],
                      ),
                    ),
                  ),
                );

                final addButtonInteractive = TourTarget(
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
                      child: Semantics(
                        button: true,
                        label: l10n.newItem,
                        child: Transform.scale(
                          scale: addScale,
                          child: Center(
                            child: Icon(
                              Symbols.add,
                              size: isNarrow ? 26.0 : 30.0,
                              color: accentFg,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Clipped glass backdrop: hardware separable Gaussian pre-blur
                    // (sigma 2.2dp) followed by 1-3 tap Impeller refraction shader
                    // (outer pill + clear elastic active lens + '+' orb).
                    // ClipPath keeps footer outside pills 100% crisp & unshaded
                    // when _enableFooterProgressiveBlur is false.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: program != null
                            ? _buildShaderBackdrop(
                                program: program,
                                stripRect: stripRect,
                                outerRect: outerRect,
                                activeRect: activeRect,
                                addRect: addRect,
                                topFeather: topFeather,
                                ov: ov,
                                pr: pr,
                                dragStretch: dragStretch,
                              )
                            : ClipRect(
                                child: _buildFallbackBackdrop(
                                  outerRect: outerRect,
                                  activeRect: activeRect,
                                  addRect: addRect,
                                  isDark: ov.isDark,
                                  accent: accentFg,
                                ),
                              ),
                      ),
                    ),
                    Positioned.fromRect(
                      rect: outerRect,
                      child: navPillInteractive,
                    ),
                    if (widget.showAddButton)
                      Positioned(
                        left: baseAddLeft,
                        top: pillTop,
                        width: pillHeight,
                        height: pillHeight,
                        child: addButtonInteractive,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildShaderBackdrop({
    required ui.FragmentProgram program,
    required Rect stripRect,
    required Rect outerRect,
    required Rect activeRect,
    required Rect addRect,
    required double topFeather,
    required OpenVaultThemeTokens ov,
    required double pr,
    required double dragStretch,
  }) {
    final pillClip = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          outerRect,
          Radius.circular(outerRect.height * 0.5),
        ),
      );
    if (addRect.width > 0 && addRect.height > 0) {
      pillClip.addRRect(
        RRect.fromRectAndRadius(
          addRect,
          Radius.circular(addRect.height * 0.5),
        ),
      );
    }

    final layers = Stack(
      fit: StackFit.expand,
      children: [
        // Stage 1: hardware separable Gaussian pre-blur inside pills only.
        BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: _preBlurSigmaDp,
            sigmaY: _preBlurSigmaDp,
            tileMode: TileMode.clamp,
          ),
          child: const SizedBox.expand(),
        ),
        // Stage 2: 1-3 tap Impeller refraction + active lens + rim + gloss.
        BackdropFilter(
          filter: _buildStripFilter(
            program: program,
            stripRect: stripRect,
            outerRect: outerRect,
            activeRect: activeRect,
            addRect: addRect,
            topFeather: topFeather,
            ov: ov,
            pr: pr,
            dragStretch: dragStretch,
          ),
          child: const SizedBox.expand(),
        ),
      ],
    );

    if (_enableFooterProgressiveBlur) {
      return ClipRect(child: layers);
    }
    return ClipPath(
      clipBehavior: Clip.antiAlias,
      clipper: _StaticPathClipper(pillClip),
      child: layers,
    );
  }

  Widget _buildFallbackBackdrop({
    required Rect outerRect,
    required Rect activeRect,
    required Rect addRect,
    required bool isDark,
    required Color accent,
  }) {
    final pillClip = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          outerRect,
          Radius.circular(outerRect.height * 0.5),
        ),
      );
    if (addRect.width > 0 && addRect.height > 0) {
      pillClip.addRRect(
        RRect.fromRectAndRadius(
          addRect,
          Radius.circular(addRect.height * 0.5),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipPath(
          clipper: _StaticPathClipper(pillClip),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: const SizedBox.expand(),
          ),
        ),
        CustomPaint(
          painter: _FallbackNavGlassPainter(
            outerRect: outerRect,
            activeRect: activeRect,
            addRect: addRect,
            isDark: isDark,
            accent: accent,
          ),
        ),
      ],
    );
  }

  /// Wrap-content width of the active slot: horizontal padding + icon +
  /// gap + label (~140.4dp at 390dp for "Trang chủ"), capped so inactive
  /// tabs keep comfortable tap targets.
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
        (isNarrow ? 10.0 : 12.0) * 2 +
        (isNarrow ? 24.0 : 30.0) +
        (isNarrow ? 5.0 : 6.0) +
        painter.width;
    final minInactiveReserve = isNarrow ? 76.0 : 96.0;
    final maxActiveWidth = math.max(84.0, innerWidth - minInactiveReserve);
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
    required Color accentFg,
  }) {
    final label = tab.label(l10n);
    final inactiveFg = _NavGlassColors.inactiveFg(ov.isDark);
    final maxActiveWidth = innerWidth > 0
        ? math.max(84.0, innerWidth - (isNarrow ? 76.0 : 96.0))
        : 220.0;

    final innerRow = Container(
      width: targetWidth,
      constraints: BoxConstraints(maxWidth: maxActiveWidth),
      height: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: isNarrow ? 6 : 8),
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
                      inactiveFg,
                      accentFg,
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
                          SizedBox(width: isNarrow ? 5 : 6),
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
                                inactiveFg,
                                accentFg,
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

class _StaticPathClipper extends CustomClipper<Path> {
  const _StaticPathClipper(this.path);
  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(_StaticPathClipper old) => true;
}
