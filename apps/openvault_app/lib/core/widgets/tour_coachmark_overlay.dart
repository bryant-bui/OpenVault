import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';

/// Registry of live tour targets. Attach with
/// `key: TourTargets.key('step-id')` on the real widget, or wrap it
/// in [TourTarget]. The overlay measures the actual rect on screen,
/// so the spotlight stays exact on the narrow cover screen and any
/// other size instead of using fixed Stitch pixel coordinates.
class TourTargets {
  static final Map<String, GlobalKey> _keys = {};
  static GlobalKey key(String id) =>
      _keys.putIfAbsent(id, () => GlobalKey(debugLabel: 'tour-$id'));
  static BuildContext? contextOf(String id) => _keys[id]?.currentContext;
}

class TourTarget extends StatelessWidget {
  const TourTarget({super.key, required this.id, required this.child});
  final String id;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: TourTargets.key(id), child: child);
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
}

class TourCoachmarkOverlay extends StatefulWidget {
  const TourCoachmarkOverlay({
    super.key,
    required this.steps,
    required this.onComplete,
    required this.onSkip,
  });

  final List<TourStepSpec> steps;
  final VoidCallback onComplete;
  final VoidCallback onSkip;

  @override
  State<TourCoachmarkOverlay> createState() => _TourCoachmarkOverlayState();
}

class _TourCoachmarkOverlayState extends State<TourCoachmarkOverlay> {
  int _index = 0;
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
    _scheduleMeasure(scroll: true);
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

  Future<void> _measure({required bool scroll}) async {
    final ctx = TourTargets.contextOf(_step.targetId ?? _step.id);
    if (ctx == null || !ctx.mounted) return;
    var rect = _rectOf(ctx);
    if (rect == null) return;
    final screen = MediaQuery.sizeOf(context);
    final visible = Rect.fromLTWH(0, 0, screen.width, screen.height);
    if (scroll && !visible.contains(rect.center)) {
      try {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.32,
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
    // Stitch reference height 844; scale card offsets, keep sane.
    final scale = (size.height / 844).clamp(0.78, 1.05);
    const cardEstHeight = 252.0;
    double? cardTop;
    double? cardBottom;
    if (step.cardBottom != null) {
      cardBottom = math.max(safe.bottom + 12, step.cardBottom! * scale);
    } else if (step.cardTop != null) {
      cardTop = (step.cardTop! * scale).clamp(
        safe.top + 12,
        math.max(safe.top + 12, size.height - safe.bottom - cardEstHeight),
      );
    }
    // Arrow points from the card edge toward the target centre.
    final arrowX = rect == null
        ? size.width / 2
        : rect.center.dx.clamp(44.0, size.width - 44.0);
    final cardCenterY = cardTop != null
        ? cardTop + cardEstHeight / 2
        : size.height - (cardBottom ?? 120) - cardEstHeight / 2;
    final arrowOnTop = rect == null || rect.center.dy < cardCenterY;

    final card = Container(
      constraints: const BoxConstraints(maxWidth: 360),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.97),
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
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: ov.accentSoft,
                    borderRadius: BorderRadius.circular(OvRadius.sm),
                  ),
                  child: Icon(step.icon, size: 20, color: ov.primaryContainer),
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Text(
                    l10n.tourStepOf(_index + 1, widget.steps.length),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: ov.primaryContainer),
                  ),
                ),
                TextButton(
                  onPressed: widget.onSkip,
                  child: Text(l10n.tourSkip),
                ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            Text(step.title, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: OvSpacing.gutterXs),
            Text(
              step.description,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: ov.onSurfaceVariant),
            ),
            const SizedBox(height: OvSpacing.gutterLg),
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
                      left: arrowX - OvSpacing.pageMargin - 7,
                      top: arrowOnTop ? -7 : null,
                      bottom: arrowOnTop ? null : -7,
                      child: Transform.rotate(
                        angle: 0.7853981633974483,
                        child: Container(
                          width: 14,
                          height: 14,
                          color: Colors.white.withValues(alpha: 0.97),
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
