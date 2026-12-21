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

  testWidgets('single BackdropFilter and 390dp geometry in Dark and Light', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var addTapped = 0;
    for (final theme in [OpenVaultTheme.dark(), OpenVaultTheme.light()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: OpenVaultFloatingPillNavBar(
                selectedTab: MainTab.home,
                onSelect: (_) {},
                onNewItem: () => addTapped++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(BackdropFilter), findsOneWidget);
      final addRect = tester.getRect(find.bySemanticsLabel('New Item'));
      expect(addRect.width, closeTo(66, 0.5));
      expect(addRect.height, closeTo(66, 0.5));
      expect(844 - addRect.bottom, closeTo(8, 0.5));
      expect(addRect.right, closeTo(390 - 19, 0.5));
    }

    await tester.tap(find.bySemanticsLabel('New Item'));
    await tester.pump();
    expect(addTapped, 1);
    expect(tester.takeException(), isNull);
  });
}
