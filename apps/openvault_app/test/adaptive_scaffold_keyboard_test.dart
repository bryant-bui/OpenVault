import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/adaptive_scaffold.dart';
import 'package:openvault_app/core/widgets/floating_pill_nav_bar.dart';
import 'package:openvault_app/core/widgets/tour_coachmark_overlay.dart';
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

  testWidgets('nav stays visible above tour on narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        locale: const Locale('vi'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: AdaptiveScaffold(
          selectedTab: MainTab.items,
          onSelectTab: (_) {},
          onNewItem: () {},
          backgroundEnabled: false,
          body: const SizedBox.expand(),
          tourOverlay: TourCoachmarkOverlay(
            steps: const [
              TourStepSpec(id: 'x', title: 'Title', description: 'Desc'),
            ],
            onComplete: () {},
            onSkip: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final nav = tester.getRect(find.byType(OpenVaultFloatingPillNavBar));
    expect(nav.bottom, 844);
    expect(nav.height, greaterThan(40));
    expect(find.text('Kho'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('tour card hugs target above and below', (tester) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Future<void> pumpAt(double top) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: OpenVaultTheme.light(),
          locale: const Locale('vi'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Stack(
              children: [
                Positioned(
                  left: 20,
                  top: top,
                  width: 80,
                  height: 40,
                  child: const TourTarget(
                    id: 'tgt',
                    child: ColoredBox(color: Colors.blue),
                  ),
                ),
                TourCoachmarkOverlay(
                  steps: const [
                    TourStepSpec(
                      id: 's',
                      targetId: 'tgt',
                      title: 'CardTitle',
                      description: 'Short',
                    ),
                  ],
                  onComplete: () {},
                  onSkip: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpAt(100);
    var title = tester.getRect(find.text('CardTitle'));
    expect(title.top, greaterThan(140));
    expect(title.top, lessThan(230));
    await pumpAt(760);
    title = tester.getRect(find.text('CardTitle'));
    expect(title.bottom, lessThan(760));
    expect(title.bottom, greaterThan(570));
  });

  testWidgets('two nav bars during tab transition both render', (tester) async {
    // Route transitions keep the outgoing and incoming tab scaffolds
    // in the tree together. Shared GlobalKeys on the nav made the
    // incoming bar vanish on Vault+/Kho; the registry must tolerate
    // duplicates.
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget scaffold(MainTab tab) => AdaptiveScaffold(
      selectedTab: tab,
      onSelectTab: (_) {},
      onNewItem: () {},
      backgroundEnabled: false,
      body: const SizedBox.expand(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        locale: const Locale('vi'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Stack(
          children: [scaffold(MainTab.home), scaffold(MainTab.vaultPlus)],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.byType(OpenVaultFloatingPillNavBar), findsNWidgets(2));
    // Liquid Glass surface is back: backdrop refraction/blur present.
    expect(find.byType(BackdropFilter), findsWidgets);
  });

  testWidgets('tour scrolls list to bottom to highlight customize', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ScrollController();
    TourTargets.registerScrollController('test-home-scroll', controller);
    addTearDown(() {
      TourTargets.unregisterScrollController('test-home-scroll', controller);
      controller.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        locale: const Locale('vi'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Stack(
            children: [
              ListView(
                controller: controller,
                children: [
                  for (var i = 0; i < 30; i++)
                    SizedBox(height: 100, child: Text('row $i')),
                  const TourTarget(
                    id: 'test-customize',
                    child: SizedBox(
                      height: 48,
                      child: Center(child: Text('CustomizeBtn')),
                    ),
                  ),
                  const SizedBox(height: 128),
                ],
              ),
              TourCoachmarkOverlay(
                steps: const [
                  TourStepSpec(
                    id: 's',
                    targetId: 'test-customize',
                    title: 'CardTitle',
                    description: 'Short',
                    scrollControllerId: 'test-home-scroll',
                    scrollToBottom: true,
                  ),
                ],
                onComplete: () {},
                onSkip: () {},
              ),
            ],
          ),
        ),
      ),
    );
    // Post-frame measure + 420ms scroll + re-measure.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    final btn = tester.getRect(find.text('CustomizeBtn'));
    expect(btn.top, greaterThan(0));
    expect(btn.bottom, lessThanOrEqualTo(844));
    final title = tester.getRect(find.text('CardTitle'));
    // Card sits above the bottom target, not covering it.
    expect(title.bottom, lessThan(btn.top));
  });
}
