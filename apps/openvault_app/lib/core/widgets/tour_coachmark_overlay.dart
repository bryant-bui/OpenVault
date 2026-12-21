import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';
import 'brand_marks.dart';
import 'ov_icon.dart';

/// Registry of live tour targets. Attach with
/// `key: TourTargets.key('step-id')` on the real widget, or wrap it
/// in [TourTarget]. The overlay measures the actual rect on screen,
/// so the spotlight stays exact on the narrow cover screen and any
/// other size instead of using fixed Stitch pixel coordinates.
///
/// [TourTarget] deliberately does NOT use a shared [GlobalKey]:
/// every tab route builds its own nav bar, and during a tab
/// transition the outgoing and incoming bars are in the tree at
/// the same time. Two widgets sharing one GlobalKey made the
/// incoming bar vanish on Vault+/Kho (Bui 2026-12-20). A plain
/// context registry tolerates duplicates and returns the most
/// recently mounted one.
class TourTargets {
  static final Map<String, GlobalKey> _keys = {};
  static final Map<String, List<BuildContext>> _contexts = {};
  static final Map<String, List<ScrollController>> _scrollControllers = {};

  static GlobalKey key(String id) =>
      _keys.putIfAbsent(id, () => GlobalKey(debugLabel: 'tour-$id'));

  static void registerContext(String id, BuildContext context) {
    final list = _contexts.putIfAbsent(id, () => <BuildContext>[]);
    list.remove(context);
    list.add(context);
  }

  static void unregisterContext(String id, BuildContext context) {
    _contexts[id]?.remove(context);
  }

  static BuildContext? contextOf(String id) {
    final list = _contexts[id];
    if (list != null) {
      list.removeWhere((c) => !c.mounted);
      if (list.isNotEmpty) return list.last;
    }
    return _keys[id]?.currentContext;
  }

  /// Scroll controllers for lists whose tour target sits below the
  /// fold (and may not even be built yet), e.g. the Customize link
  /// at the very bottom of Home.
  static void registerScrollController(String id, ScrollController c) {
    final list = _scrollControllers.putIfAbsent(id, () => <ScrollController>[]);
    list.remove(c);
    list.add(c);
  }

  static void unregisterScrollController(String id, ScrollController c) {
    _scrollControllers[id]?.remove(c);
  }

  static ScrollController? scrollControllerOf(String id) {
    final list = _scrollControllers[id];
    if (list == null || list.isEmpty) return null;
    for (final c in list.reversed) {
      if (c.hasClients) return c;
    }
    return list.last;
  }
}

class TourTarget extends StatefulWidget {
  const TourTarget({super.key, required this.id, required this.child});
  final String id;
  final Widget child;
  @override
  State<TourTarget> createState() => _TourTargetState();
}

class _TourTargetState extends State<TourTarget> {
  @override
  void initState() {
    super.initState();
    TourTargets.registerContext(widget.id, context);
  }

  @override
  void didUpdateWidget(covariant TourTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      TourTargets.unregisterContext(oldWidget.id, context);
      TourTargets.registerContext(widget.id, context);
    }
  }

  @override
  void dispose() {
    TourTargets.unregisterContext(widget.id, context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class TourStepSpec {
  const TourStepSpec({
    required this.id,
    required this.title,
    required this.description,
    this.icon = Symbols.lightbulb,
    this.alignment = Alignment.center,
    this.targetId,
    this.cardTop,
    this.cardBottom,
    this.scrollControllerId,
    this.scrollToBottom = false,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Alignment alignment;

  /// Spotlight target; defaults to [id].
  final String? targetId;

  /// Stitch coachmark card position (390x844 reference), scaled to
  /// the real screen height and clamped inside the safe area.
  final double? cardTop;
  final double? cardBottom;

  /// Registered list to scroll before measuring, for targets at
  /// the bottom of a long list that are not built until scrolled
  /// into the cache extent (Home Customize link, Kho folders).
  final String? scrollControllerId;
  final bool scrollToBottom;
}

class TourCoachmarkOverlay extends StatefulWidget {
  const TourCoachmarkOverlay({
    super.key,
    required this.steps,
    required this.onComplete,
    required this.onSkip,
    this.initialIndex = 0,
    this.onIndexChanged,
  });

  final List<TourStepSpec> steps;
  final VoidCallback onComplete;
  final VoidCallback onSkip;

  /// Resume point when the tour itself navigates between tabs
  /// (step 5 goes to Vault+, step 7 returns Home).
  final int initialIndex;
  final ValueChanged<int>? onIndexChanged;

  @override
  State<TourCoachmarkOverlay> createState() => _TourCoachmarkOverlayState();
}

class _TourCoachmarkOverlayState extends State<TourCoachmarkOverlay> {
  late int _index = widget.initialIndex.clamp(0, widget.steps.length - 1);
  Rect? _targetRect;

  TourStepSpec get _step => widget.steps[_index];

  @override
  void initState() {
    super.initState();
    _scheduleMeasure(scroll: true);
  }

  void _goTo(int next) {
    setState(() {
      _index = next;
      _targetRect = null;
    });
    // May navigate to another tab and unmount this overlay; the
    // resumed overlay there measures its own target.
    widget.onIndexChanged?.call(next);
    if (mounted) _scheduleMeasure(scroll: true);
  }

  void _scheduleMeasure({required bool scroll}) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _measure(scroll: scroll);
      // Entrance animations / late layout can move the target;
      // re-measure once settled.
      await Future<void>.delayed(const Duration(milliseconds: 420));
      if (mounted) await _measure(scroll: false);
    });
  }

  Future<void> _scrollRegisteredListToBottom(String id) async {
    ScrollController? controller;
    // The tab route / list may still be mounting when the resumed
    // overlay schedules its first measure.
    for (var attempt = 0; attempt < 20; attempt++) {
      controller = TourTargets.scrollControllerOf(id);
      if (controller != null && controller.hasClients) break;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!mounted) return;
    }
    if (controller == null || !controller.hasClients) return;
    final position = controller.position;
    final target = position.maxScrollExtent;
    if ((position.pixels - target).abs() > 1) {
      await controller.animateTo(
        target,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
    // Let the newly revealed target build/layout before measuring.
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _measure({required bool scroll}) async {
    if (scroll && _step.scrollToBottom && _step.scrollControllerId != null) {
      await _scrollRegisteredListToBottom(_step.scrollControllerId!);
      if (!mounted) return;
    }
    final ctx = TourTargets.contextOf(_step.targetId ?? _step.id);
    if (ctx == null || !ctx.mounted) return;
    var rect = _rectOf(ctx);
    if (rect == null) return;
    final screen = MediaQuery.sizeOf(context);
    // Keep the whole target (plus its spotlight ring) on screen,
    // not just its centre, so the card never covers a half-hidden
    // filter row at the edge.
    final visible = Rect.fromLTRB(
      12,
      MediaQuery.paddingOf(context).top + 12,
      screen.width - 12,
      screen.height - MediaQuery.paddingOf(context).bottom - 12,
    );
    if (scroll &&
        (!visible.contains(rect.topLeft) ||
            !visible.contains(rect.bottomRight))) {
      try {
        await Scrollable.ensureVisible(
          ctx,
          // Bottom targets sit just above the nav dock; keep them
          // low so the card fits above without covering the ring.
          alignment: _step.scrollToBottom ? 0.72 : 0.32,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        );
      } catch (_) {
        // No scrollable ancestor (e.g. nav bar): rect is already final.
      }
      if (!mounted || !ctx.mounted) return;
      rect = _rectOf(ctx) ?? rect;
    }
    if (mounted && rect != _targetRect) {
      setState(() => _targetRect = rect);
    }
  }

  Rect? _rectOf(BuildContext ctx) {
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final topLeft = box.localToGlobal(Offset.zero);
    return topLeft & box.size;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) return const SizedBox.shrink();
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final step = _step;
    final isLast = _index == widget.steps.length - 1;
    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final rect = _targetRect;
    // Card hugs the highlighted target (Bui 2026-12-20: fixed
    // Stitch offsets left it far from, or overlapping, the target
    // on the narrow cover screen). Below when it fits, otherwise
    // directly above, always a small gap clear of the ring.
    const cardEstHeight = 188.0;
    const gap = 14.0;
    double? cardTop;
    double? cardBottom;
    if (rect != null) {
      final spaceBelow = size.height - safe.bottom - rect.bottom;
      final spaceAbove = rect.top - safe.top;
      final placeBelow =
          spaceBelow >= cardEstHeight + gap || spaceBelow >= spaceAbove;
      if (placeBelow) {
        cardTop = (rect.bottom + gap).clamp(
          safe.top + 8,
          math.max(safe.top + 8, size.height - safe.bottom - cardEstHeight - 8),
        );
      } else {
        cardBottom = (size.height - rect.top + gap).clamp(
          safe.bottom + 8,
          math.max(safe.bottom + 8, size.height - safe.top - cardEstHeight - 8),
        );
      }
    } else if (step.cardBottom != null) {
      cardBottom = math.max(safe.bottom + 12, step.cardBottom!);
    } else if (step.cardTop != null) {
      cardTop = step.cardTop!.clamp(
        safe.top + 12,
        math.max(safe.top + 12, size.height - safe.bottom - cardEstHeight),
      );
    } // Arrow points from the card edge toward the target centre.
    final arrowX = rect == null
        ? size.width / 2
        : rect.center.dx.clamp(44.0, size.width - 44.0);
    final cardCenterY = cardTop != null
        ? cardTop + cardEstHeight / 2
        : size.height - (cardBottom ?? 120) - cardEstHeight / 2;
    final arrowOnTop = rect == null || rect.center.dy < cardCenterY;

    final card = Container(
      constraints: const BoxConstraints(maxWidth: 300),
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x590F172A),
            blurRadius: 44,
            offset: Offset(0, 20),
            spreadRadius: -10,
          ),
        ],
      ),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: ov.accentSoft,
                    borderRadius: BorderRadius.circular(OvRadius.sm),
                  ),
                  alignment: Alignment.center,
                  child: step.id == 'items-vault-plus'
                      ? VaultPlusIcon(size: 18, color: ov.primary)
                      : OvIcon(step.icon, size: 17, color: ov.primary),
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Text(
                    l10n.tourStepOf(_index + 1, widget.steps.length),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: ov.primary),
                  ),
                ),
                TextButton(
                  onPressed: widget.onSkip,
                  child: Text(l10n.tourSkip),
                ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterXs),
            Text(
              step.title,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontSize: 17, height: 1.15),
            ),
            const SizedBox(height: 2),
            Text(
              step.description,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: ov.onSurfaceVariant, height: 1.3),
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var i = 0; i < widget.steps.length; i++)
                  Container(
                    width: i == _index ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? ov.primaryContainer
                          : ov.outlineVariant,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (_index > 0)
                  TextButton(
                    onPressed: () => _goTo(_index - 1),
                    child: Text(l10n.tourBack),
                  ),
                const SizedBox(width: OvSpacing.gutterXs),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () =>
                      isLast ? widget.onComplete() : _goTo(_index + 1),
                  child: Text(isLast ? l10n.tourDone : l10n.tourNext),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return Positioned.fill(
      child: Stack(
        children: [
          // Stitch scrim rgba(15,23,42,0.56) with a cutout so the
          // highlighted target stays fully lit.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: CustomPaint(
                painter: _SpotlightPainter(rect: rect?.inflate(4), radius: 20),
              ),
            ),
          ),
          if (rect != null) ...[
            // Stitch ring: 0 0 0 4px white, 0 0 0 9px blue 35%.
            Positioned.fromRect(
              rect: rect.inflate(9),
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(25),
                    border: Border.all(
                      color: const Color(0x592454E8),
                      width: 5,
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: rect.inflate(4),
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.95),
                      width: 4,
                    ),
                  ),
                ),
              ),
            ),
          ],
          Positioned(
            left: OvSpacing.pageMargin,
            right: OvSpacing.pageMargin,
            top: cardTop,
            bottom: cardBottom,
            child: Align(
              alignment: cardTop == null && cardBottom == null
                  ? step.alignment
                  : Alignment.topCenter,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  card,
                  if (rect != null)
                    Positioned(
                      left:
                          (arrowX -
                                  (size.width -
                                          math.min(
                                            300.0,
                                            size.width -
                                                OvSpacing.pageMargin * 2,
                                          )) /
                                      2 -
                                  7)
                              .clamp(10.0, 270.0),
                      top: arrowOnTop ? -7 : null,
                      bottom: arrowOnTop ? null : -7,
                      child: Transform.rotate(
                        angle: 0.7853981633974483,
                        child: Container(
                          width: 14,
                          height: 14,
                          color: ov.surfaceContainerLowest,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({required this.rect, required this.radius});
  final Rect? rect;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x8F0F172A);
    if (rect == null) {
      canvas.drawRect(Offset.zero & size, paint);
      return;
    }
    final path = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(rect!, Radius.circular(radius)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter old) =>
      old.rect != rect || old.radius != radius;
}
