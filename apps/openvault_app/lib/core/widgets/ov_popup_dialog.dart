import 'package:flutter/material.dart';

import '../theme/ov_theme.dart';
import 'ov_icon.dart';

/// Shared compact popup (dialog) for OpenVault.
///
/// One visual system for every centred popup: flat white surface, no
/// grey outline border, no gradient, no drop shadow (the shadow
/// exception is only for dropdown/popup menus, see the app theme),
/// royal-blue primary action, clear icon + title + message, and
/// actions that stack full-width instead of truncating on narrow
/// screens (320dp cover screen included). Content scrolls inside a
/// height cap that shrinks with the keyboard, so input popups stay
/// usable while typing. Bottom sheets keep their own flush style;
/// this is only for centred popups shown via `ovShowDialog`.
enum OvPopupTone { primary, destructive, neutral }

enum OvPopupActionKind { primary, destructive, secondary }

class OvPopupAction {
  const OvPopupAction({
    required this.label,
    required this.onPressed,
    this.kind = OvPopupActionKind.secondary,
    this.icon,
    this.busy = false,
  });

  const OvPopupAction.primary({
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
  }) : kind = OvPopupActionKind.primary;

  const OvPopupAction.destructive({
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
  }) : kind = OvPopupActionKind.destructive;

  const OvPopupAction.secondary({
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
  }) : kind = OvPopupActionKind.secondary;

  final String label;

  /// Null disables the action (flat, no shadow either way).
  final VoidCallback? onPressed;
  final OvPopupActionKind kind;
  final IconData? icon;

  /// Shows a small spinner next to the label; pair with a null
  /// [onPressed] while the work runs.
  final bool busy;
}

class OvPopupDialog extends StatelessWidget {
  const OvPopupDialog({
    super.key,
    required this.title,
    this.icon,
    this.tone = OvPopupTone.primary,
    this.message,
    this.child,
    this.actions = const [],
  });

  final String title;
  final IconData? icon;
  final OvPopupTone tone;

  /// Plain explanation text. Wraps fully, never ellipsised.
  final String? message;

  /// Custom content (fields, code block, large-type grid, ...).
  /// Rendered below [message] inside the scrollable area.
  final Widget? child;

  final List<OvPopupAction> actions;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final media = MediaQuery.of(context);
    // Keyboard-safe cap: the popup shrinks and its content scrolls
    // instead of sliding under the keyboard.
    final maxHeight = (media.size.height - media.viewInsets.bottom - 48)
        .clamp(220.0, double.infinity)
        .toDouble();

    final (chipBg, chipFg) = switch (tone) {
      OvPopupTone.destructive => (ov.errorContainer, ov.error),
      OvPopupTone.neutral => (ov.surfaceContainerLow, ov.onSurfaceVariant),
      OvPopupTone.primary => (ov.accentSoft, ov.primary),
    };

    return Dialog(
      backgroundColor: ov.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 400, maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.gutterLg,
            OvSpacing.gutterLg,
            OvSpacing.gutterLg,
            OvSpacing.gutterLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: chipBg,
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      alignment: Alignment.center,
                      child: OvIcon(icon, size: 21, color: chipFg),
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
                  ],
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(top: icon == null ? 0 : 8),
                      child: Text(
                        title,
                        softWrap: true,
                        style: textTheme.titleMedium?.copyWith(
                          fontSize: 17,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          color: ov.onSurface,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (message != null || child != null) ...[
                const SizedBox(height: OvSpacing.gutterMd),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (message != null)
                          Text(
                            message!,
                            softWrap: true,
                            style: textTheme.bodyMedium?.copyWith(
                              height: 1.45,
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        if (message != null && child != null)
                          const SizedBox(height: OvSpacing.gutterMd),
                        ?child,
                      ],
                    ),
                  ),
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: OvSpacing.gutterLg),
                _OvPopupActions(actions: actions),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OvPopupActions extends StatelessWidget {
  const _OvPopupActions({required this.actions});

  final List<OvPopupAction> actions;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalChars = actions.fold<int>(
          0,
          (sum, a) => sum + a.label.length,
        );
        // Stack instead of squeezing/truncating labels on narrow
        // widths or with long (e.g. Vietnamese) action text.
        final stack =
            actions.length > 2 ||
            totalChars > 30 ||
            (constraints.maxWidth < 272 && totalChars > 22);
        if (stack) {
          // Primary/destructive first on top, cancel below it.
          final ordered = actions.reversed.toList(growable: false);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < ordered.length; i++) ...[
                if (i > 0) const SizedBox(height: OvSpacing.gutterSm),
                _OvPopupButton(action: ordered[i]),
              ],
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < actions.length; i++) ...[
              if (i > 0) const SizedBox(width: OvSpacing.gutterSm),
              Expanded(child: _OvPopupButton(action: actions[i])),
            ],
          ],
        );
      },
    );
  }
}

class _OvPopupButton extends StatelessWidget {
  const _OvPopupButton({required this.action});

  final OvPopupAction action;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final (bg, fg) = switch (action.kind) {
      OvPopupActionKind.primary => (ov.primaryContainer, ov.onPrimary),
      OvPopupActionKind.destructive => (ov.error, ov.onError),
      OvPopupActionKind.secondary => (ov.surfaceContainerLow, ov.onSurface),
    };
    return FilledButton(
      onPressed: action.onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: bg.withValues(alpha: 0.45),
        disabledForegroundColor: fg.withValues(alpha: 0.8),
        elevation: 0,
        shadowColor: Colors.transparent,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterLg,
          vertical: OvSpacing.gutterMd,
        ),
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.labelLarge
            ?.copyWith(fontWeight: FontWeight.w600, height: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (action.busy) ...[
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
          ] else if (action.icon != null) ...[
            OvIcon(action.icon, size: 18),
            const SizedBox(width: OvSpacing.gutterSm),
          ],
          Flexible(
            child: Text(
              action.label,
              softWrap: true,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
