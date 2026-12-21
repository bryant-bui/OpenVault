import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../platform/native_android_bridge.dart';
import '../theme/ov_theme.dart';
import 'ov_icon.dart';

/// Shared motion tokens + helpers for OpenVault.
///
/// - [OvEntrance]: one-shot staggered fade + slide-up for list/card content.
/// - [OvPageTransition]: route transition builders (fade + slight slide +
///   subtle scale) for use with go_router's `CustomTransitionPage`.
///
/// Both respect `MediaQuery.disableAnimations` (render child directly).

/// Staggered entrance: fade in while sliding up 12px.
///
/// Delay is `index * 45ms`, capped at [maxDelay] so long lists do not keep
/// later items waiting. Runs once on first mount; rebuilds do not replay it.
/// Uses only [Transform] + [Opacity], so there is no layout shift.
class OvEntrance extends StatefulWidget {
  const OvEntrance({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  static const Duration duration = Duration(milliseconds: 320);
  static const Duration staggerStep = Duration(milliseconds: 45);
  static const Duration maxDelay = Duration(milliseconds: 360);
  static const Curve curve = Curves.easeOutCubic;
  static const double slideDistance = 12;

  @override
  State<OvEntrance> createState() => _OvEntranceState();
}

class _OvEntranceState extends State<OvEntrance>
    with SingleTickerProviderStateMixin {
  late final Duration _delay;
  late final AnimationController _controller;
  late final Animation<double> _progress;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final rawDelay = OvEntrance.staggerStep * math.max(0, widget.index);
    _delay = rawDelay > OvEntrance.maxDelay ? OvEntrance.maxDelay : rawDelay;
    final total = _delay + OvEntrance.duration;
    _controller = AnimationController(vsync: this, duration: total);
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        total.inMilliseconds == 0
            ? 0
            : _delay.inMilliseconds / total.inMilliseconds,
        1,
        curve: OvEntrance.curve,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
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
      return widget.child;
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _progress,
        child: widget.child,
        builder: (context, child) {
          final t = _progress.value.clamp(0.0, 1.0);
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, OvEntrance.slideDistance * (1 - t)),
              child: child,
            ),
          );
        },
      ),
    );
  }
}

/// Route transition tokens and `transitionsBuilder` helpers.
///
/// Signature matches `CustomTransitionPage.transitionsBuilder` /
/// `PageRouteBuilder.transitionsBuilder`:
/// `(context, animation, secondaryAnimation, child) -> Widget`.
abstract final class OvPageTransition {
  static const Duration duration = Duration(milliseconds: 280);
  static const Duration reverseDuration = Duration(milliseconds: 280);
  static const Duration fadeDuration = Duration(milliseconds: 280);
  static const Duration tabFadeDuration = Duration(milliseconds: 180);
  static const Duration waveDuration = Duration(milliseconds: 540);
  static const Curve curve = Curves.easeOutCubic;
  static const Offset slideBegin = Offset(0, 0.015);
  static const double scaleBegin = 0.992;

  /// Fade + slight slide-up + subtle scale. Reverse plays the same in
  /// reverse (the route animation runs 1 -> 0 on pop).
  static Widget build(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return OvSheetUnderlayEffect(child: child);
    }
    final curved = CurvedAnimation(parent: animation, curve: curve);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: slideBegin,
          end: Offset.zero,
        ).animate(curved),
        child: ScaleTransition(
          scale: Tween<double>(begin: scaleBegin, end: 1).animate(curved),
          child: OvSheetUnderlayEffect(child: child),
        ),
      ),
    );
  }

  /// Fade only — for splash / onboarding / auth, where slide+scale would
  /// fight the door-reveal and lock-screen feel.
  static Widget buildFade(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return OvSheetUnderlayEffect(child: child);
    }
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: curve),
      child: OvSheetUnderlayEffect(child: child),
    );
  }

  /// Tab switch: gentle fade + barely-there scale, no slide, so the
  /// floating dock does not travel with the page.
  static Widget buildTab(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return OvSheetUnderlayEffect(child: child);
    }
    final curved = CurvedAnimation(parent: animation, curve: curve);
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.995, end: 1).animate(curved),
        child: OvSheetUnderlayEffect(child: child),
      ),
    );
  }

  /// Vault+ wave reveal (option 4): a sine-wave front sweeps
  /// left-to-right, clipping the incoming page in behind it. The
  /// wave amplitude settles to zero as the sweep completes so the
  /// final frame is the untouched page. Reverse plays backwards.
  static Widget buildWave(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = curve.transform(animation.value.clamp(0.0, 1.0));
        if (t >= 1) return child!;
        return ClipPath(
          clipper: _OvWaveRevealClipper(progress: t),
          child: child,
        );
      },
    );
  }
}

/// Sine-wave leading edge for [OvPageTransition.buildWave].
class _OvWaveRevealClipper extends CustomClipper<Path> {
  const _OvWaveRevealClipper({required this.progress});

  final double progress;

  @override
  Path getClip(Size size) {
    final t = progress.clamp(0.0, 1.0);
    // Overshoot the front by the wave amplitude so the crest fully
    // clears the right edge before the transition ends.
    final amplitude = 26.0 * math.sin(t * math.pi);
    final front = (size.width + amplitude * 2) * t - amplitude;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(front + amplitude * math.sin(0), 0);
    const steps = 28;
    for (var i = 1; i <= steps; i++) {
      final y = size.height * i / steps;
      final phase = (y / size.height) * math.pi * 3.2;
      path.lineTo(front + amplitude * math.sin(phase), y);
    }
    path
      ..lineTo(0, size.height)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant _OvWaveRevealClipper oldClipper) =>
      oldClipper.progress != progress;
}

/// [PageTransitionsBuilder] for imperative `MaterialPageRoute` pushes,
/// so they match the go_router [OvPageTransition] feel.
class OvPageTransitionsBuilder extends PageTransitionsBuilder {
  const OvPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => OvPageTransition.build(context, animation, secondaryAnimation, child);
}

/// Short press feedback for shared buttons and list rows: the child
/// scales down a touch and fades slightly while a finger is down, then
/// springs back on release. Pointer events only ([Listener]) — taps,
/// long-presses and scrolls keep working exactly as before, and a
/// drag past a small threshold cancels the pressed look. One-shot and
/// cheap (transform + opacity); honours reduce-motion.
class OvPressable extends StatefulWidget {
  const OvPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.97,
    this.pressedOpacity = 0.88,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;
  final double pressedOpacity;

  @override
  State<OvPressable> createState() => _OvPressableState();
}

class _OvPressableState extends State<OvPressable> {
  bool _pressed = false;
  Offset? _downAt;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final active = _pressed && widget.enabled && !reduceMotion;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled
          ? (event) {
              _downAt = event.position;
              _setPressed(true);
            }
          : null,
      onPointerMove: (event) {
        final downAt = _downAt;
        if (downAt != null && (event.position - downAt).distance > 14) {
          _setPressed(false);
        }
      },
      onPointerUp: (_) {
        _downAt = null;
        _setPressed(false);
      },
      onPointerCancel: (_) {
        _downAt = null;
        _setPressed(false);
      },
      child: AnimatedScale(
        scale: active ? widget.pressedScale : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: active ? widget.pressedOpacity : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// One-shot count-up number: animates 0 -> [value] on first mount and
/// from the old value when [value] changes (e.g. after a rescan).
/// Never loops; reduce-motion shows the final value immediately.
class OvCountUpText extends StatelessWidget {
  const OvCountUpText({
    super.key,
    required this.value,
    this.style,
    this.formatter,
    this.duration = const Duration(milliseconds: 900),
    this.textAlign,
    this.maxLines = 1,
  });

  final int value;
  final TextStyle? style;
  final String Function(int value)? formatter;
  final Duration duration;
  final TextAlign? textAlign;
  final int maxLines;

  String _format(int v) => formatter?.call(v) ?? '$v';

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Text(
        _format(value),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) => Text(
        _format(animated.round()),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
      ),
    );
  }
}

/// [AnimatedSwitcher] with the shared OpenVault state-change feel:
/// short fade + slight scale. Give the child a [ValueKey] that changes
/// with the state. Reduce-motion swaps instantly.
class OvSwitcher extends StatelessWidget {
  const OvSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 200),
  });

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Shared entrance for modal bottom sheets: a calm 260ms rise with the
/// Stitch surface curve, 200ms back down. Reduce-motion = no animation.
AnimationStyle _ovSheetAnimationStyle(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(
        duration: Duration(milliseconds: 260),
        reverseDuration: Duration(milliseconds: 200),
        curve: Cubic(0.16, 1, 0.3, 1),
        reverseCurve: Curves.easeInCubic,
      );

/// Shared entrance for dialogs: short fade/scale via the route's own
/// animation style. Reduce-motion = no animation.
AnimationStyle _ovDialogAnimationStyle(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(
        duration: Duration(milliseconds: 220),
        reverseDuration: Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );

/// Presentation progress (0..1) of the topmost modal bottom sheet,
/// driven by the sheet route's own animation so open, drag and
/// dismiss all move the underlay in sync.
final ValueNotifier<double> ovSheetPresentationProgress = ValueNotifier<double>(
  0,
);

final Map<Object, double> _ovSheetProgressByRoute = <Object, double>{};

void _ovPublishSheetProgress() {
  var top = 0.0;
  for (final value in _ovSheetProgressByRoute.values) {
    if (value > top) top = value;
  }
  if ((ovSheetPresentationProgress.value - top).abs() > 0.0005) {
    ovSheetPresentationProgress.value = top;
  }
}

/// Reports this sheet route's animation value into
/// [ovSheetPresentationProgress]. Nested sheets stack by max value.
class _OvSheetProgressReporter extends StatefulWidget {
  const _OvSheetProgressReporter({required this.child});

  final Widget child;

  @override
  State<_OvSheetProgressReporter> createState() =>
      _OvSheetProgressReporterState();
}

class _OvSheetProgressReporterState extends State<_OvSheetProgressReporter> {
  final Object _token = Object();
  Animation<double>? _animation;

  void _onTick() {
    _ovSheetProgressByRoute[_token] = (_animation?.value ?? 0).clamp(0.0, 1.0);
    _ovPublishSheetProgress();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ModalRoute.of(context)?.animation;
    if (!identical(next, _animation)) {
      _animation?.removeListener(_onTick);
      _animation = next;
      _animation?.addListener(_onTick);
      _onTick();
    }
  }

  @override
  void dispose() {
    _animation?.removeListener(_onTick);
    _ovSheetProgressByRoute.remove(_token);
    _ovPublishSheetProgress();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Underlying-page effect while a bottom sheet is presented: the page
/// scales down slightly, blurs and dims; reversing the sheet (close
/// or drag) reverses it smoothly. Reduce-motion disables it (the
/// sheet barrier still dims). The child is passed through untouched
/// so page state/scroll/nav are never rebuilt by the effect.
class OvSheetUnderlayEffect extends StatelessWidget {
  const OvSheetUnderlayEffect({super.key, required this.child});

  /// Clearly visible iOS-like page shrink, with only a light blur/dim.
  static const double targetScale = 0.888;

  /// Gap below the Android status bar for the shrunken page top.
  static const double statusBarGap = 12;
  static const double cornerRadius = 32;
  static const double blurSigma = 2.5;
  static const double dimAlpha = 0.08;
  static const double backdropDarkenAlpha = 0.32;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return ValueListenableBuilder<double>(
      valueListenable: ovSheetPresentationProgress,
      child: RepaintBoundary(child: child),
      builder: (context, progress, child) {
        final t = Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));
        if (t <= 0.001) return child!;
        final scale = 1 - (1 - targetScale) * t;
        // Top edge lands below the status bar: safe-area top + gap.
        // viewPadding stays stable while the keyboard is open.
        final viewTop = MediaQuery.viewPaddingOf(context).top;
        final safeTop = viewTop > 0
            ? viewTop
            : MediaQuery.paddingOf(context).top;
        final topOffset = (safeTop + statusBarGap) * t;
        final ov = context.ov;
        // Noticeably darker stage behind the shrunken page so its
        // rounded shape reads clearly against the backdrop in both
        // themes, while the page itself keeps only a light blur/dim.
        final backdrop = Color.alphaBlend(
          Colors.black.withValues(alpha: backdropDarkenAlpha * t),
          ov.background,
        );
        return ColoredBox(
          key: const ValueKey('ov-sheet-grey-backdrop'),
          color: backdrop,
          child: Transform.translate(
            offset: Offset(0, topOffset),
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.topCenter,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(cornerRadius * t),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(
                        sigmaX: blurSigma * t,
                        sigmaY: blurSigma * t,
                        tileMode: TileMode.clamp,
                      ),
                      child: child,
                    ),
                    IgnorePointer(
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: dimAlpha * t),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Inner rounded surface inside a flush bottom sheet: the sheet stays
/// flush to the bottom/edges, the content sits in this card.
class OvSheetInnerCard extends StatelessWidget {
  const OvSheetInnerCard({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.all(inset),
    this.padding = EdgeInsets.zero,
    this.outerRadius = defaultOuterRadius,
  });

  /// One inset on every side keeps the grey frame concentric with
  /// the outer sheet: inner radius = outer radius - inset.
  static const double inset = 12;
  static const double defaultOuterRadius = 32;

  final Widget child;
  final EdgeInsets margin;
  final EdgeInsetsGeometry padding;
  final double outerRadius;

  double get innerRadius {
    // Callers with a grabber strip supply that strip as the top inset
    // and pass the same horizontal inset in [margin].
    final radius = outerRadius - margin.left;
    return radius < 0 ? 0 : radius;
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final radius = BorderRadius.circular(innerRadius);
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ov.surfaceContainerLow,
          borderRadius: radius,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Large sheet title kept on the outer (white/dark) sheet surface,
/// centred independently of any leading/trailing actions. Only the
/// options/content below it sit inside [OvSheetInnerCard].
class OvSheetTitle extends StatelessWidget {
  const OvSheetTitle({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
    this.singleLine = false,
  });

  final String title;
  final Widget? leading;
  final Widget? trailing;

  /// Keep the title on exactly one line, shrinking to fit narrow
  /// screens instead of wrapping.
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final titleText = Text(
      title,
      maxLines: singleLine ? 1 : 2,
      softWrap: !singleLine,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(color: ov.onSurface, fontWeight: FontWeight.w700),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 56),
            child: Semantics(
              header: true,
              child: singleLine
                  ? FittedBox(fit: BoxFit.scaleDown, child: titleText)
                  : titleText,
            ),
          ),
          if (leading != null) Positioned(left: 8, child: leading!),
          if (trailing != null) Positioned(right: 8, child: trailing!),
        ],
      ),
    );
  }
}

/// Divider between selector rows, aligned to the row text column.
class OvSheetDivider extends StatelessWidget {
  const OvSheetDivider({super.key, this.indent = 52});

  /// Aligns with the row text column: 52 with a leading icon,
  /// 16 for icon-less rows such as the language picker.
  final double indent;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Divider(
      height: 1,
      thickness: 1,
      indent: indent,
      endIndent: 16,
      color: ov.outlineVariant.withValues(alpha: 0.65),
    );
  }
}

/// Shared selector/list row for the grey inner sheet shape: clear
/// leading icon, consistent text alignment, selected check pinned
/// to the far right, and the same trailing slot reserved when the
/// row is unselected so labels never shift.
class OvSheetOptionRow extends StatelessWidget {
  const OvSheetOptionRow({
    super.key,
    required this.title,
    this.icon,
    this.leading,
    this.subtitle,
    this.selected = false,
    this.enabled = true,
    this.destructive = false,
    this.showCheck = true,
    this.trailing,
    this.onTap,
  });

  final String title;
  final IconData? icon;
  final Widget? leading;
  final String? subtitle;
  final bool selected;
  final bool enabled;
  final bool destructive;
  final bool showCheck;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final foreground = !enabled
        ? ov.onSurfaceVariant
        : destructive
        ? ov.error
        : ov.onSurface;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                if (leading != null || icon != null) ...[
                  SizedBox(
                    width: 24,
                    child: Center(
                      child:
                          leading ?? OvIcon(icon, size: 22, color: foreground),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyLarge?.copyWith(
                          color: foreground,
                          // Regular for every row; selection is
                          // shown only by the tick indicator.
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                if (showCheck)
                  SizedBox(
                    width: 32,
                    child: selected
                        ? Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: ov.accentSurface,
                                shape: BoxShape.circle,
                              ),
                              child: OvIcon(
                                Symbols.check,
                                size: 16,
                                color: ov.onAccentSurface,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

double _ovSheetOuterRadius(BuildContext context, ShapeBorder? shape) {
  final effectiveShape = shape ?? Theme.of(context).bottomSheetTheme.shape;
  if (effectiveShape is RoundedRectangleBorder) {
    return effectiveShape.borderRadius
        .resolve(Directionality.of(context))
        .topLeft
        .x;
  }
  return OvSheetInnerCard.defaultOuterRadius;
}

/// [showModalBottomSheet] with the shared OpenVault entrance.
/// Sheet shape/flush edges still come from the app theme (or [shape]).
Future<T?> ovShowModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  Color? backgroundColor,
  Color? barrierColor,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  bool useRootNavigator = false,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  bool innerCard = true,
  String? title,
  bool titleSingleLine = false,
  WidgetBuilder? titleLeadingBuilder,
  WidgetBuilder? titleTrailingBuilder,
  bool showCloseButton = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    builder: (sheetContext) {
      Widget content = builder(sheetContext);
      if (innerCard) {
        content = OvSheetInnerCard(
          margin: title == null
              ? const EdgeInsets.all(OvSheetInnerCard.inset)
              : const EdgeInsets.fromLTRB(
                  OvSheetInnerCard.inset,
                  0,
                  OvSheetInnerCard.inset,
                  OvSheetInnerCard.inset,
                ),
          outerRadius: _ovSheetOuterRadius(sheetContext, shape),
          child: content,
        );
      }
      if (title != null) {
        content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OvSheetTitle(
              title: title,
              singleLine: titleSingleLine,
              leading: titleLeadingBuilder?.call(sheetContext),
              trailing:
                  titleTrailingBuilder?.call(sheetContext) ??
                  (showCloseButton
                      ? IconButton(
                          tooltip: MaterialLocalizations.of(sheetContext)
                              .closeButtonTooltip,
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const OvIcon(Symbols.close),
                        )
                      : null),
            ),
            Flexible(child: content),
          ],
        );
      }
      return _OvSheetProgressReporter(child: content);
    },
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    backgroundColor: backgroundColor,
    barrierColor: barrierColor ?? Colors.black.withValues(alpha: 0.12),
    elevation: 0,
    shape: shape,
    clipBehavior: clipBehavior,
    constraints: constraints,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    sheetAnimationStyle: _ovSheetAnimationStyle(context),
  );
}

/// [showDialog] with the shared OpenVault entrance.
Future<T?> ovShowDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useSafeArea = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
}) {
  return showDialog<T>(
    context: context,
    builder: builder,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor,
    barrierLabel: barrierLabel,
    useSafeArea: useSafeArea,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    animationStyle: _ovDialogAnimationStyle(context),
  );
}

/// Central haptics gate, kept in sync with the persisted
/// `hapticsEnabled` app setting by `AppSettingsNotifier`
/// (load / toggle / reset). All haptic call sites should go through
/// [ovHapticSelection] / [ovHapticMedium] so the Settings toggle
/// actually silences the app; direct `HapticFeedback.*` calls bypass it.
abstract final class OvHaptics {
  static bool enabled = true;
}

/// Light haptic for gesture milestones (swipe threshold, long-press).
/// Goes through the native vibrator: Flutter's HapticFeedback is a
/// touch-feedback hint that Samsung silences when system touch
/// feedback is off, so the toggle appeared to do nothing.
void ovHapticSelection() {
  if (!OvHaptics.enabled) return;
  NativeAndroidBridge.vibrate(18);
  HapticFeedback.selectionClick();
}

/// Firmer haptic for destructive/confirming gesture milestones.
void ovHapticMedium() {
  if (!OvHaptics.enabled) return;
  NativeAndroidBridge.vibrate(45);
  HapticFeedback.mediumImpact();
}
