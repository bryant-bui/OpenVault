import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/adaptive_scaffold.dart';
import 'package:openvault_app/core/widgets/floating_pill_nav_bar.dart';
import 'package:openvault_app/l10n/app_localizations.dart';

void main() {
  testWidgets('keyboard overlays shell without moving bottom nav', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        locale: const Locale('vi'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: AdaptiveScaffold(
          selectedTab: MainTab.home,
          onSelectTab: (_) {},
          onNewItem: () {},
          backgroundEnabled: false,
          body: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final navBefore = tester.getRect(find.byType(OpenVaultFloatingPillNavBar));

    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    final navAfter = tester.getRect(find.byType(OpenVaultFloatingPillNavBar));

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.resizeToAvoidBottomInset, isFalse);
    expect(navAfter, navBefore);
    expect(navAfter.bottom, 844);
  });
}
