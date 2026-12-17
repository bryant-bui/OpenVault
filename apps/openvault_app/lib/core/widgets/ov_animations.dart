import 'dart:math' as math;

import 'package:flutter/material.dart';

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
  static const Curve curve = Curves.easeOutCubic;
  static const Offset slideBegin = Offset(0, 0.02);
  static const double scaleBegin = 0.99;

  /// Fade + slight slide-up + subtle scale. Reverse plays the same in
  /// reverse (the route animation runs 1 -> 0 on pop).
  static Widget build(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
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
          child: child,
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
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: curve),
      child: child,
    );
  }
}
