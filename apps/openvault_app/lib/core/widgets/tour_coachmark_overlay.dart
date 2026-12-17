import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';
import 'matte_content_card.dart';

class TourStepSpec {
  const TourStepSpec({
    required this.id,
    required this.title,
    required this.description,
    this.icon = Symbols.lightbulb,
    this.alignment = Alignment.center,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Alignment alignment;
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

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) return const SizedBox.shrink();
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final step = widget.steps[_index];
    final isLast = _index == widget.steps.length - 1;

    return Positioned.fill(
      child: Material(
        color: ov.inverseSurface.withValues(alpha: 0.62),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(OvSpacing.pageMargin),
            child: Align(
              alignment: step.alignment,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: MatteContentCard(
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
                                borderRadius: BorderRadius.circular(
                                  OvRadius.sm,
                                ),
                              ),
                              child: Icon(
                                step.icon,
                                size: 20,
                                color: ov.primaryContainer,
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterSm),
                            Expanded(
                              child: Text(
                                l10n.tourStepOf(
                                  _index + 1,
                                  widget.steps.length,
                                ),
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
                        Text(
                          step.title,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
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
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.full,
                                  ),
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
                                onPressed: () => setState(() => _index--),
                                child: Text(l10n.tourBack),
                              ),
                            const SizedBox(width: OvSpacing.gutterXs),
                            FilledButton(
                              onPressed: () {
                                if (isLast) {
                                  widget.onComplete();
                                } else {
                                  setState(() => _index++);
                                }
                              },
                              child: Text(
                                isLast ? l10n.tourDone : l10n.tourNext,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
