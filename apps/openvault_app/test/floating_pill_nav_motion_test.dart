import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/adaptive_scaffold.dart';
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

  testWidgets('tap handoff slides elastically across remounted tab routes', (
    tester,
  ) async {
    OpenVaultFloatingPillNavBar.resetMotionHandoffForTest();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(OpenVaultFloatingPillNavBar.resetMotionHandoffForTest);

    var tab = MainTab.home;
    Widget buildRoute(MainTab current) => MaterialApp(
      theme: OpenVaultTheme.light(),
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: OpenVaultFloatingPillNavBar(
            key: ValueKey('route-$current'),
            selectedTab: current,
            onSelect: (next) => tab = next,
            onNewItem: () {},
          ),
        ),
      ),
    );

    await tester.pumpWidget(buildRoute(tab));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Items'));
    expect(tab, MainTab.items);

    // Mount brand-new nav instance (as GoRoute does on tab switch) and verify
    // it animates smoothly from Home rather than snapping immediately.
    await tester.pumpWidget(buildRoute(tab));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Items'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mid-screen horizontal swipe switches tabs and ignores edge Back', (
    tester,
  ) async {
    OpenVaultFloatingPillNavBar.resetMotionHandoffForTest();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(OpenVaultFloatingPillNavBar.resetMotionHandoffForTest);

    var current = MainTab.home;
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: StatefulBuilder(
          builder: (context, setState) => AdaptiveScaffold(
            selectedTab: current,
            onSelectTab: (next) => setState(() => current = next),
            onNewItem: () {},
            backgroundEnabled: false,
            body: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Edge drag (x=12 < 36dp) must NOT switch tabs (Android edge Back guard).
    await tester.dragFrom(const Offset(12, 400), const Offset(220, 0));
    await tester.pumpAndSettle();
    expect(current, MainTab.home);

    // Mid-screen swipe left: Home -> Vault+ -> Items.
    await tester.dragFrom(const Offset(260, 400), const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(current, MainTab.vaultPlus);

    await tester.dragFrom(const Offset(260, 400), const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(current, MainTab.items);

    // Mid-screen swipe right reverses: Items -> Vault+ -> Home.
    await tester.dragFrom(const Offset(130, 400), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(current, MainTab.vaultPlus);

    await tester.dragFrom(const Offset(130, 400), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(current, MainTab.home);
    expect(tester.takeException(), isNull);
  });
}
