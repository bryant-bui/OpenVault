import 'package:flutter/material.dart';

import '../theme/ov_theme.dart';

class SyntaxColoredPasswordText extends StatelessWidget {
  const SyntaxColoredPasswordText({
    super.key,
    required this.password,
    this.revealed = true,
    this.fontSize = 14,
    this.maxLines,
  });

  final String password;
  final bool revealed;
  final double fontSize;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final baseStyle = OpenVaultTheme.monoStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w500,
      color: ov.onSurface,
    );

    if (!revealed) {
      return Text(
        '•' * password.length.clamp(8, 16),
        maxLines: maxLines ?? 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle.copyWith(letterSpacing: 2.0),
      );
    }

    final spans = <TextSpan>[];
    for (final rune in password.runes) {
      final ch = String.fromCharCode(rune);
      final isDigit = rune >= 48 && rune <= 57;
      final isLetter =
          (rune >= 65 && rune <= 90) || (rune >= 97 && rune <= 122);
      final Color color;
      if (isDigit) {
        color = ov.passwordDigit;
      } else if (!isLetter) {
        color = ov.passwordSymbol;
      } else {
        color = ov.onSurface;
      }
      spans.add(
        TextSpan(
          text: ch,
          style: baseStyle.copyWith(
            color: color,
            fontWeight: isLetter ? FontWeight.w500 : FontWeight.w600,
          ),
        ),
      );
    }

    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: maxLines == null ? TextOverflow.visible : TextOverflow.ellipsis,
    );
  }
}

Future<void> showLargeTypePasswordDialog(
  BuildContext context, {
  required String password,
  required String title,
}) {
  final ov = context.ov;
  final runes = password.runes.toList(growable: false);
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(runes.length, (idx) {
            final ch = String.fromCharCode(runes[idx]);
            final rune = runes[idx];
            final isDigit = rune >= 48 && rune <= 57;
            final isLetter =
                (rune >= 65 && rune <= 90) || (rune >= 97 && rune <= 122);
            final color = isDigit
                ? ov.passwordDigit
                : (!isLetter ? ov.passwordSymbol : ov.onSurface);
            return Container(
              width: 42,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: ov.surfaceContainerLow,
                borderRadius: BorderRadius.circular(OvRadius.sm),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ch,
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  Text(
                    '${idx + 1}',
                    style: Theme.of(ctx)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: ov.onSurfaceVariant),
                  ),
                ],
              ),
            );
          }),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
