import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/floating_pill_nav_bar.dart';
import 'package:openvault_app/l10n/app_localizations.dart';

Widget _app({required bool reduceMotion}) {
  var current = MainTab.home;
  return MaterialApp(
    theme: OpenVaultTheme.light(),
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: Scaffold(
      body: StatefulBuilder(
        builder: (context, setState) => Align(
          alignment: Alignment.bottomCenter,
          child: OpenVaultFloatingPillNavBar(
            selectedTab: current,
            onSelect: (tab) => setState(() => current = tab),
            onNewItem: () {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('active pill and labels slide between tabs', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(_app(reduceMotion: false));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Items'));
    await tester.pump(const Duration(milliseconds: 60));
    final mid = tester.getCenter(find.text('Items')).dx;
    await tester.pumpAndSettle();
    final settled = tester.getCenter(find.text('Items')).dx;
    expect((settled - mid).abs(), greaterThan(1));
    expect(find.byType(OpenVaultFloatingPillNavBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion snaps nav without disappearing', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(_app(reduceMotion: true));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Vault+'));
    await tester.pump();
    expect(find.text('Vault+'), findsOneWidget);
    expect(find.byType(OpenVaultFloatingPillNavBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
