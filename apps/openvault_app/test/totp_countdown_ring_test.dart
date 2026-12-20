import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/totp_countdown_ring.dart';
import 'package:openvault_app/l10n/app_localizations.dart';

void main() {
  testWidgets('cap-height ring is 16px with no cramped seconds label', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Center(
            child: TotpCountdownRing(
              code: '123456',
              layout: TotpRingLayout.ringOnly,
              ringSize: 16,
              remainingSeconds: 18,
              showCopyIcon: false,
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(
        find.descendant(
          of: find.byType(TotpCountdownRing),
          matching: find.byType(CustomPaint),
        ),
      ),
      const Size(16, 16),
    );
    expect(find.text('18'), findsNothing);
    expect(find.text('18s'), findsNothing);
  });
}
