import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';
import 'brand_marks.dart';
import 'ov_animations.dart';
import 'ov_icon.dart';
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

/// Optical glass tint tokens for the floating pill nav: clearer center
/// (Dark 11%, Light 10%) so edge refraction, saturation/contrast lift, and
/// directional specular rim separate the glass without shadows or outlines.
abstract final class _NavGlassColors {
  static Color glassTint(bool dark) =>
      dark ? const Color(0x1C20242F) : const Color(0x1AFFFFFF);

  static Color glassBorder(bool dark) =>
      dark ? const Color(0x1AFFFFFF) : const Color(0x1420242F);

  static Color fallbackBg(bool dark) =>
      dark ? const Color(0xBF20242F) : const Color(0xD9FFFFFF);

  static Color fallbackActive(bool dark) =>
      dark ? const Color(0x40FFFFFF) : const Color(0xB8FFFFFF);

  static Color inactiveFg(bool dark) =>
      dark ? const Color(0xFF8E9AAD) : const Color(0xFF6B778C);

  /// Matches the system filled-button `accentSurface` token across Light/Dark
  /// and all accent presets (Royal Blue: Light #003BC3, Dark #2454E8). Passed
  /// to the shader as the light-backdrop target for selected tab & '+' glyph.
  static Color accentFg(OpenVaultThemeTokens ov) => ov.accentSurface;

  /// Non-shader fallback foreground when Impeller shaders are unavailable:
  /// white on dark glass, exact system accentSurface on light glass.
  static Color fallbackActiveFg(OpenVaultThemeTokens ov) =>
      ov.isDark ? Colors.white : ov.accentSurface;
}

/// Compose `spring(dampingRatio, stiffness)` equivalent: mass 1,
/// damping = ratio * 2 * sqrt(stiffness). Supports handing off live
/// mid-flight position/velocity across sibling tab GoRoutes.
class _LegacySpringValue extends StatefulWidget {
  const _LegacySpringValue({
    required this.target,
    required this.dampingRatio,
    required this.stiffness,
    required this.builder,
    this.initialValue,
    this.initialVelocity = 0.0,
    this.onTick,
  });

  final double target;
  final double dampingRatio;
  final double stiffness;
  final Widget Function(BuildContext context, double value) builder;
  final double? initialValue;
  final double initialVelocity;
  final void Function(double value, double velocity)? onTick;

  @override
  State<_LegacySpringValue> createState() => _LegacySpringValueState();
}

class _LegacySpringValueState extends State<_LegacySpringValue>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: widget.initialValue ?? widget.target,
  );
  bool _startedInitial = false;

  void _animate({double? velocity}) {
    final simulation = SpringSimulation(
      SpringDescription(
        mass: 1,
        stiffness: widget.stiffness,
        damping: widget.dampingRatio * 2 * math.sqrt(widget.stiffness),
      ),
      _controller.value,
      widget.target,
      velocity ?? _controller.velocity,
    );
    _controller.animateWith(simulation);
  }

  void _handleTick() {
    widget.onTick?.call(_controller.value, _controller.velocity);
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_startedInitial) return;
    _startedInitial = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = widget.target;
      return;
    }
    if ((_controller.value - widget.target).abs() > 0.001 ||
        widget.initialVelocity.abs() > 0.01) {
      _animate(velocity: widget.initialVelocity);
    }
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
    _controller.removeListener(_handleTick);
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

/// Carries the active pill's live position & velocity across sibling tab
/// GoRoute transitions so tapping a tab slides elastically from the exact
/// current position (interruptible mid-flight) instead of snapping.
class _NavMotionHandoff {
  static MainTab? sourceTab;
  static double? pillLeft;
  static double pillLeftVel = 0.0;
  static double? pillWidth;
  static double pillWidthVel = 0.0;
  static double? innerWidth;
  static DateTime? updatedAt;

  static void record({
    required MainTab tab,
    required double left,
    required double leftVel,
    required double width,
    required double widthVel,
    required double innerW,
  }) {
    sourceTab = tab;
    pillLeft = left;
    pillLeftVel = leftVel;
    pillWidth = width;
    pillWidthVel = widthVel;
    innerWidth = innerW;
    updatedAt = DateTime.now();
  }

  static void reset() {
    sourceTab = null;
    pillLeft = null;
    pillLeftVel = 0.0;
    pillWidth = null;
    pillWidthVel = 0.0;
    innerWidth = null;
    updatedAt = null;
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
                      : Color.alphaBlend(accent.withValues(alpha: 0.14), fill),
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
            ? const Color(0x1F20242F)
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
    this.externalSwipeProgress,
  });

  final MainTab selectedTab;
  final ValueChanged<MainTab> onSelect;
  final VoidCallback onNewItem;
  final bool showAddButton;
  final bool addButtonOnLeft;

  /// Continuous fractional tab index (`0.0..2.0`, with slight rubber-band
  /// overscroll at ends) driven by mid-screen horizontal swipe in
  /// `AdaptiveScaffold`. Null when no body swipe is active.
  final double? externalSwipeProgress;

  static Future<ui.FragmentProgram>? _programFuture;
  static Future<ui.FragmentProgram> _loadProgram() => _programFuture ??=
      ui.FragmentProgram.fromAsset('shaders/liquid_glass_nav.frag');

  @visibleForTesting
  static void resetMotionHandoffForTest() => _NavMotionHandoff.reset();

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
  /// legacy LiquidGlass.kt): clearer center in both Dark (1.35dp) and Light
  /// (1.05dp) while keeping curved edge refraction smooth and alias-free.
  static const double _darkPreBlurSigmaDp = 1.35;
  static const double _lightPreBlurSigmaDp = 1.05;

  final GlobalKey _stripKey = GlobalKey();
  Offset? _measuredStripOrigin;
  Size? _lastScreenSize;
  ui.FragmentProgram? _program;
  final Map<MainTab, ui.Image> _fgMaskCache = {};
  String _fgMaskLayoutKey = '';
  bool _isDragging = false;
  double _dragFingerX = 0.0;
  late MainTab _hoveredTab;
  MainTab? _pendingTapTab;
  bool _isPressingAdd = false;

  // Captured once on mount if arriving from another tab's GoRoute.
  bool _checkedHandoff = false;
  double? _handoffLeft;
  double _handoffLeftVel = 0.0;
  double? _handoffWidth;
  double _handoffWidthVel = 0.0;
  bool _arrivedFromOtherTab = false;

  // Live spring values for immediate interruptible handoff on rapid taps.
  double _livePillLeft = 0.0;
  double _livePillLeftVel = 0.0;
  double _livePillWidth = 0.0;
  double _livePillWidthVel = 0.0;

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
  void dispose() {
    for (final img in _fgMaskCache.values) {
      img.dispose();
    }
    _fgMaskCache.clear();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant OpenVaultFloatingPillNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && oldWidget.selectedTab != widget.selectedTab) {
      _hoveredTab = widget.selectedTab;
      _pendingTapTab = null;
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

  /// Builds/retrieves a cached retina two-channel glyph mask for [outerRect]:
  /// Red channel = active tab icon + label, Green channel = inactive tab icons.
  /// Cached per tab (at most 3 images) so scrolling and 120fps pill slides incur
  /// zero per-frame rasterization or CPU readbacks.
  ui.Image? _obtainFgMask({
    required BuildContext context,
    required Rect outerRect,
    required double padH,
    required double padV,
    required double innerW,
    required double targetActiveW,
    required MainTab activeTab,
    required bool isNarrow,
    required AppLocalizations l10n,
    required double pr,
  }) {
    final pw = (outerRect.width * pr).round();
    final ph = (outerRect.height * pr).round();
    if (pw <= 0 || ph <= 0 || innerW <= 0) return null;

    final textScaler = MediaQuery.textScalerOf(context);
    final textDir = Directionality.of(context);
    final layoutKey =
        '$pw:$ph:${pr.toStringAsFixed(3)}:${l10n.localeName}:${textScaler.scale(17.0).toStringAsFixed(2)}:$isNarrow';
    if (_fgMaskLayoutKey != layoutKey) {
      final stale = List<ui.Image>.of(_fgMaskCache.values);
      _fgMaskCache.clear();
      _fgMaskLayoutKey = layoutKey;
      if (stale.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          for (final img in stale) {
            img.dispose();
          }
        });
      }
    }

    final existing = _fgMaskCache[activeTab];
    if (existing != null) return existing;

    final tabs = MainTab.values;
    final activeIndex = tabs.indexOf(activeTab);
    final inactiveW = (innerW - targetActiveW) / 2.0;
    final innerH = math.max(1.0, outerRect.height - padV * 2);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      Rect.fromLTWH(0, 0, pw.toDouble(), ph.toDouble()),
    );
    canvas.scale(pr, pr);

    for (var i = 0; i < tabs.length; i++) {
      final tab = tabs[i];
      final isActive = i == activeIndex;
      final slotLeft =
          padH +
          (i < activeIndex
              ? i * inactiveW
              : (i == activeIndex
                    ? activeIndex * inactiveW
                    : activeIndex * inactiveW +
                          targetActiveW +
                          (i - activeIndex - 1) * inactiveW));
      final slotW = isActive ? targetActiveW : inactiveW;
      final slotPadH = isNarrow ? 6.0 : 8.0;
      final availW = math.max(1.0, slotW - slotPadH * 2);
      final channelColor = isActive
          ? const Color(0xFFFF0000)
          : const Color(0xFF00FF00);

      final iconSize = isActive ? (isNarrow ? 25.0 : 30.0) : 20.5;
      // Vault+ tab draws the KET-3 brand mark; Home/Kho draw the same
      // Twotone glyphs as the fallback widgets (soft outline + faint
      // fill layer), never the solid/thin Material font forms.
      final isVaultPlus = tab == MainTab.vaultPlus;
      final iconW = iconSize;
      final iconH = iconSize;

      if (!isActive) {
        final dx = slotLeft + (slotW - iconW) * 0.5;
        final dy = padV + (innerH - iconH) * 0.5;
        if (isVaultPlus) {
          // Pale arcs read smaller than Home/Kho full-strength outlines;
          // paint Vault+ 12% larger (layout slot unchanged).
          const vaultScale = 1.12;
          paintBrandMark(
            canvas,
            Rect.fromCenter(
              center: Offset(dx + iconW / 2, dy + iconH / 2),
              width: iconW * vaultScale,
              height: iconH * vaultScale,
            ),
            channelColor,
            ticks: true,
            outline: true,
            strokeScale: 1 / vaultScale,
          );
        } else {
          _paintNavTwotoneGlyph(
            canvas,
            tab,
            Rect.fromLTWH(dx, dy, iconW, iconH),
            channelColor,
          );
        }
        continue;
      }

      final gap = isNarrow ? 5.0 : 6.0;
      final labelPainter = TextPainter(
        text: TextSpan(
          text: tab.label(l10n),
          style: TextStyle(
            inherit: false,
            fontFamily: OpenVaultTheme.sansFontFamily,
            fontSize: isNarrow ? 14.0 : 17.0,
            fontWeight: FontWeight.w600,
            color: channelColor,
          ),
        ),
        maxLines: 1,
        textDirection: textDir,
        textScaler: textScaler,
      )..layout();

      final contentW = iconW + gap + labelPainter.width;
      final contentH = math.max(iconH, labelPainter.height);
      final fitScale = contentW > availW ? (availW / contentW) : 1.0;

      canvas.save();
      final centerX = slotLeft + slotW * 0.5;
      final centerY = padV + innerH * 0.5;
      canvas.translate(centerX, centerY);
      if (fitScale < 1.0) canvas.scale(fitScale, fitScale);
      canvas.translate(-contentW * 0.5, -contentH * 0.5);
      if (isVaultPlus) {
        const vaultScale = 1.12;
        paintBrandMark(
          canvas,
          Rect.fromCenter(
            center: Offset(iconW / 2, contentH / 2),
            width: iconW * vaultScale,
            height: iconH * vaultScale,
          ),
          channelColor,
          ticks: true,
          strokeScale: 1 / vaultScale,
        );
      } else {
        _paintNavTwotoneGlyph(
          canvas,
          tab,
          Rect.fromLTWH(0, (contentH - iconH) * 0.5, iconW, iconH),
          channelColor,
        );
      }
      labelPainter.paint(
        canvas,
        Offset(iconW + gap, (contentH - labelPainter.height) * 0.5),
      );
      canvas.restore();
      labelPainter.dispose();
    }

    final picture = recorder.endRecording();
    final image = picture.toImageSync(pw, ph);
    picture.dispose();
    _fgMaskCache[activeTab] = image;
    return image;
  }

  ui.ImageFilter _buildStripFilter({
    required ui.FragmentProgram program,
    required Rect stripRect,
    required Rect outerRect,
    required Rect activeRect,
    required Rect addRect,
    required List<double> slotCentersX,
    required double activeSlotCenterX,
    required ui.Image fgMask,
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
      ..setFloat(33, topFeather * pr)
      ..setFloat(34, (ox + slotCentersX[0]) * pr)
      ..setFloat(35, (ox + slotCentersX[1]) * pr)
      ..setFloat(36, (ox + slotCentersX[2]) * pr)
      ..setFloat(37, (ox + activeSlotCenterX) * pr)
      ..setImageSampler(1, fgMask);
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
    final defaultOrigin = Offset(
      0.0,
      math.max(0.0, screenSize.height - stripH),
    );
    final stripOrigin = _measuredStripOrigin ?? defaultOrigin;
    final stripRect = stripOrigin & Size(screenW, stripH);
    final rowLeft = (screenW - rowMaxW) * 0.5;
    final pillTop = topFeather;

    final padH = isNarrow ? 6.0 : 8.0;
    final padV = isNarrow ? 6.0 : 7.0;
    final innerW = math.max(0.0, pillW - padH * 2);
    final innerH = math.max(0.0, pillHeight - padV * 2);

    final tabs = MainTab.values;
    final extProgress = widget.externalSwipeProgress;
    final isExternalSwiping = !_isDragging && extProgress != null;
    final activeTab = _isDragging
        ? _hoveredTab
        : (isExternalSwiping
              ? tabs[extProgress.round().clamp(0, tabs.length - 1)]
              : (_pendingTapTab ?? widget.selectedTab));
    final activeIndex = tabs.indexOf(activeTab);

    double slotWidthFor(MainTab t) => innerW > 0
        ? _activeSlotWidth(
            context: context,
            label: t.label(l10n),
            isNarrow: isNarrow,
            innerWidth: innerW,
          )
        : 0.0;
    double restingLeftFor(int idx, double w) =>
        idx * math.max(0.0, innerW - w) / 2.0;

    double targetActiveW = slotWidthFor(activeTab);
    double targetLeft = innerW > 0
        ? (_isDragging
              ? (_dragFingerX - targetActiveW * 0.5)
                    .clamp(0.0, math.max(0.0, innerW - targetActiveW))
                    .toDouble()
              : restingLeftFor(activeIndex, targetActiveW))
        : 0.0;
    double externalStretch = 0.0;
    if (isExternalSwiping && innerW > 0) {
      final maxIdx = (tabs.length - 1).toDouble();
      final clamped = extProgress.clamp(0.0, maxIdx).toDouble();
      final lo = clamped.floor();
      final hi = clamped.ceil();
      final frac = clamped - lo;
      final wLo = slotWidthFor(tabs[lo]);
      final wHi = slotWidthFor(tabs[hi]);
      final lLo = restingLeftFor(lo, wLo);
      final lHi = restingLeftFor(hi, wHi);
      final overscroll = extProgress - clamped;
      targetActiveW = wLo + (wHi - wLo) * frac;
      targetLeft = (lLo + (lHi - lLo) * frac + overscroll * 18.0)
          .clamp(0.0, math.max(0.0, innerW - targetActiveW))
          .toDouble();
      final distFromBase = (extProgress - tabs.indexOf(widget.selectedTab))
          .abs();
      externalStretch = (distFromBase * 0.10).clamp(0.0, 0.10);
    }

    // On first build of an incoming tab route, pick up the outgoing bar's
    // live pill position & velocity so tap switches glide elastically instead
    // of snapping (disabled immediately under reduced motion).
    if (!_checkedHandoff && innerW > 0) {
      _checkedHandoff = true;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      final updatedAt = _NavMotionHandoff.updatedAt;
      final fresh =
          updatedAt != null &&
          DateTime.now().difference(updatedAt).inMilliseconds < 400;
      final sameWidth =
          _NavMotionHandoff.innerWidth != null &&
          (_NavMotionHandoff.innerWidth! - innerW).abs() < 4.0;
      if (!reduceMotion &&
          fresh &&
          sameWidth &&
          _NavMotionHandoff.sourceTab != widget.selectedTab &&
          _NavMotionHandoff.pillLeft != null &&
          _NavMotionHandoff.pillWidth != null) {
        _handoffLeft = _NavMotionHandoff.pillLeft!.clamp(
          0.0,
          math.max(0.0, innerW - targetActiveW),
        );
        _handoffLeftVel = _NavMotionHandoff.pillLeftVel;
        _handoffWidth = _NavMotionHandoff.pillWidth!;
        _handoffWidthVel = _NavMotionHandoff.pillWidthVel;
        _arrivedFromOtherTab = true;
      }
      _livePillLeft = _handoffLeft ?? targetLeft;
      _livePillWidth = _handoffWidth ?? targetActiveW;
    }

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

    final fallbackActiveFg = _NavGlassColors.fallbackActiveFg(ov);
    final program = _program;

    return SizedBox(
      key: _stripKey,
      width: screenW,
      height: stripH,
      child: _LegacySpringValue(
        target: targetLeft,
        initialValue: _handoffLeft,
        initialVelocity: _handoffLeftVel,
        dampingRatio: (_isDragging || isExternalSwiping) ? 0.88 : 0.68,
        stiffness: _isDragging ? 10000 : (isExternalSwiping ? 4500 : 420),
        onTick: (v, vel) {
          _livePillLeft = v;
          _livePillLeftVel = vel;
          if (_pendingTapTab == null) {
            _NavMotionHandoff.record(
              tab: widget.selectedTab,
              left: v,
              leftVel: vel,
              width: _livePillWidth,
              widthVel: _livePillWidthVel,
              innerW: innerW,
            );
          }
        },
        builder: (context, pillLeft) => _LegacySpringValue(
          target: targetActiveW,
          initialValue: _handoffWidth,
          initialVelocity: _handoffWidthVel,
          dampingRatio: isExternalSwiping ? 0.88 : 0.74,
          stiffness: isExternalSwiping ? 4500 : 420,
          onTick: (v, vel) {
            _livePillWidth = v;
            _livePillWidthVel = vel;
          },
          builder: (context, pillWidth) => _LegacySpringValue(
            target: (_isDragging || isExternalSwiping) ? 1.0 : 0.0,
            dampingRatio: 0.65,
            stiffness: 1500,
            builder: (context, dragT) => _LegacySpringValue(
              target: _isPressingAdd ? 0.92 : 1.0,
              dampingRatio: 0.55,
              stiffness: 1500,
              builder: (context, addScale) {
                final travel = (targetLeft - pillLeft).abs();
                final stretch = math.max(
                  (travel / 120.0).clamp(0.0, 0.12),
                  externalStretch,
                );
                final sx = 1.0 + stretch + 0.03 * dragT;
                final sy = 1.0 - stretch * 0.45 - 0.03 * dragT;
                final stretchedW = math.min(pillWidth * sx, innerW + padH);
                final stretchedH = math.max(1.0, innerH * sy);
                final rawCx =
                    outerRect.left + padH + pillLeft + pillWidth * 0.5;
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

                final inactiveSlotW = (innerW - targetActiveW) / 2.0;
                final slotCentersX = List<double>.generate(tabs.length, (i) {
                  final left = i < activeIndex
                      ? i * inactiveSlotW
                      : (i == activeIndex
                            ? activeIndex * inactiveSlotW
                            : activeIndex * inactiveSlotW +
                                  targetActiveW +
                                  (i - activeIndex - 1) * inactiveSlotW);
                  final w = i == activeIndex ? targetActiveW : inactiveSlotW;
                  return outerRect.left + padH + left + w * 0.5;
                });
                final activeSlotCenterX = slotCentersX[activeIndex];
                final fgMask = program != null
                    ? _obtainFgMask(
                        context: context,
                        outerRect: outerRect,
                        padH: padH,
                        padV: padV,
                        innerW: innerW,
                        targetActiveW: targetActiveW,
                        activeTab: activeTab,
                        isNarrow: isNarrow,
                        l10n: l10n,
                        pr: pr,
                      )
                    : null;
                final shaderDrawsFg = program != null && fgMask != null;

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
                        final idx =
                            ((d.localPosition.dx / innerW) * tabs.length)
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
                        final idx =
                            ((d.localPosition.dx / innerW) * tabs.length)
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
                        _NavMotionHandoff.record(
                          tab: widget.selectedTab,
                          left: _livePillLeft,
                          leftVel: _livePillLeftVel,
                          width: _livePillWidth,
                          widthVel: _livePillWidthVel,
                          innerW: innerW,
                        );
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
                      // When Impeller shader composites u_fgMask adaptively,
                      // keep the real widget slots at opacity 0 (semantics +
                      // hit-testing preserved) to avoid double-drawing glyphs.
                      child: Opacity(
                        opacity: shaderDrawsFg ? 0.0 : 1.0,
                        alwaysIncludeSemantics: true,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (var i = 0; i < tabs.length; i++)
                              _buildTabSlot(
                                tab: tabs[i],
                                active: tabs[i] == activeTab,
                                innerWidth: innerW,
                                targetLeft: () {
                                  final inactiveW =
                                      (innerW - targetActiveW) / 2;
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
                                accentFg: fallbackActiveFg,
                              ),
                          ],
                        ),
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
                        // When Impeller shader is active, liquid_glass_nav.frag
                        // renders the bold '+' glyph so it adapts smoothly to the
                        // live backdrop luminance/color without CPU readbacks.
                        child: shaderDrawsFg
                            ? const SizedBox.expand()
                            : Transform.scale(
                                scale: addScale,
                                child: Center(
                                  child: Icon(
                                    Symbols.add,
                                    weight: 700,
                                    grade: 200,
                                    size: isNarrow ? 26.0 : 30.0,
                                    color: fallbackActiveFg,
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
                        child: shaderDrawsFg
                            ? _buildShaderBackdrop(
                                program: program,
                                stripRect: stripRect,
                                outerRect: outerRect,
                                activeRect: activeRect,
                                addRect: addRect,
                                slotCentersX: slotCentersX,
                                activeSlotCenterX: activeSlotCenterX,
                                fgMask: fgMask,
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
                                  accent: fallbackActiveFg,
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
    required List<double> slotCentersX,
    required double activeSlotCenterX,
    required ui.Image fgMask,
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
        RRect.fromRectAndRadius(addRect, Radius.circular(addRect.height * 0.5)),
      );
    }

    final preBlurSigma = ov.isDark ? _darkPreBlurSigmaDp : _lightPreBlurSigmaDp;
    final layers = Stack(
      fit: StackFit.expand,
      children: [
        // Stage 1: hardware separable Gaussian pre-blur inside pills only.
        BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: preBlurSigma,
            sigmaY: preBlurSigma,
            tileMode: TileMode.clamp,
          ),
          child: const SizedBox.expand(),
        ),
        // Stage 2: 1-3 tap Impeller refraction + active lens + rim + adaptive fg.
        BackdropFilter(
          filter: _buildStripFilter(
            program: program,
            stripRect: stripRect,
            outerRect: outerRect,
            activeRect: activeRect,
            addRect: addRect,
            slotCentersX: slotCentersX,
            activeSlotCenterX: activeSlotCenterX,
            fgMask: fgMask,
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
        RRect.fromRectAndRadius(addRect, Radius.circular(addRect.height * 0.5)),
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
            // Snapshot live pill kinematics before GoRoute swaps tab pages so
            // the incoming bar slides elastically from the exact current pos.
            _NavMotionHandoff.record(
              tab: widget.selectedTab,
              left: _livePillLeft,
              leftVel: _livePillLeftVel,
              width: _livePillWidth,
              widthVel: _livePillWidthVel,
              innerW: innerWidth,
            );
            setState(() => _pendingTapTab = tab);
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
                initialValue: (_arrivedFromOtherTab && active) ? 0.0 : null,
                dampingRatio: 0.52,
                stiffness: 1500,
                builder: (context, iconT) => Transform.scale(
                  scale: 0.94 + 0.14 * iconT,
                  child: tab == MainTab.vaultPlus
                      ? Transform.scale(
                          // Match Home/Kho optical footprint; pale arcs
                          // otherwise read smaller. Layout unchanged.
                          scale: 1.12,
                          child: VaultPlusIcon(
                            outline: !active,
                            strokeScale: 1 / 1.12,
                            size:
                                20.0 +
                                ((isNarrow ? 24.0 : 30.0) - 20.0) *
                                    iconT.clamp(0.0, 1.0),
                            color: Color.lerp(
                              inactiveFg,
                              accentFg,
                              iconT.clamp(0.0, 1.0),
                            )!,
                          ),
                        )
                      : OvIcon(
                          tab.icon,
                          size:
                              20.0 +
                              ((isNarrow ? 24.0 : 30.0) - 20.0) *
                                  iconT.clamp(0.0, 1.0),
                          // Always Twotone (outline + faint layer);
                          // selection is colour/size, never solid fill.
                          fill: 0,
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
                initialValue: (_arrivedFromOtherTab && active) ? 0.0 : null,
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

/// Paints the Home / Kho Twotone glyphs into the shader foreground mask,
/// matching `assets/icons/twotone/home.svg` and `folder-open.svg`:
/// soft rounded outline (1.8 stroke on a 24 grid, optically matched to
/// the Vault+ dial) over a faint fill layer, with a solid accent detail.
/// [color] is the mask channel colour; layer alphas carry the duotone.
void _paintNavTwotoneGlyph(Canvas canvas, MainTab tab, Rect rect, Color color) {
  canvas.save();
  canvas.translate(rect.left, rect.top);
  canvas.scale(rect.width / 24.0, rect.height / 24.0);
  Paint stroke(double alpha) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color.withValues(alpha: alpha);
  Paint fill(double alpha) => Paint()
    ..style = PaintingStyle.fill
    ..color = color.withValues(alpha: alpha);

  if (tab == MainTab.home) {
    final body = Path()
      ..moveTo(10.07, 2.82)
      ..lineTo(3.14, 8.37)
      ..cubicTo(2.36, 8.99, 1.86, 10.30, 2.03, 11.28)
      ..lineTo(3.36, 19.24)
      ..cubicTo(3.60, 20.66, 4.96, 21.81, 6.40, 21.81)
      ..lineTo(17.60, 21.81)
      ..cubicTo(19.03, 21.81, 20.40, 20.65, 20.64, 19.24)
      ..lineTo(21.97, 11.28)
      ..cubicTo(22.13, 10.30, 21.63, 8.99, 20.86, 8.37)
      ..lineTo(13.93, 2.83)
      ..cubicTo(12.86, 1.97, 11.13, 1.97, 10.07, 2.82)
      ..close();
    canvas.drawPath(body, fill(0.16));
    canvas.drawPath(body, stroke(1));
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(10.3, 15.2, 3.4, 6.61),
        topLeft: const Radius.circular(1.7),
        topRight: const Radius.circular(1.7),
      ),
      fill(0.55),
    );
  } else if (tab == MainTab.items) {
    final back = Path()
      ..moveTo(3.5, 11.43)
      ..lineTo(3.5, 6.28)
      ..cubicTo(3.5, 2.88, 4.35, 2.03, 7.75, 2.03)
      ..lineTo(9.02, 2.03)
      ..cubicTo(10.29, 2.03, 10.58, 2.41, 11.06, 3.05)
      ..lineTo(12.33, 4.75)
      ..cubicTo(12.65, 5.17, 12.84, 5.43, 13.69, 5.43)
      ..lineTo(16.24, 5.43)
      ..cubicTo(19.64, 5.43, 20.49, 6.28, 20.49, 9.68)
      ..lineTo(20.49, 11.47);
    canvas.drawPath(back, stroke(0.45));
    final front = Path()
      ..moveTo(21.67, 14.3)
      ..lineTo(21.27, 19.3)
      ..cubicTo(21.12, 20.83, 21.0, 22.0, 18.29, 22.0)
      ..lineTo(5.71, 22.0)
      ..cubicTo(3.0, 22.0, 2.88, 20.83, 2.73, 19.3)
      ..lineTo(2.33, 14.3)
      ..cubicTo(2.25, 13.47, 2.51, 12.7, 2.98, 12.11)
      ..cubicTo(3.55, 11.42, 4.38, 11.0, 5.31, 11.0)
      ..lineTo(18.69, 11.0)
      ..cubicTo(19.62, 11.0, 20.44, 11.42, 20.98, 12.07)
      ..cubicTo(21.49, 12.69, 21.76, 13.46, 21.67, 14.3)
      ..close();
    canvas.drawPath(front, fill(0.16));
    canvas.drawPath(front, stroke(1));
    canvas.drawLine(
      const Offset(9.43, 17),
      const Offset(14.57, 17),
      stroke(0.45),
    );
  }
  canvas.restore();
}
