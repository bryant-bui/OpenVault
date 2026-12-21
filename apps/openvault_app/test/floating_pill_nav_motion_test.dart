import 'package:flutter/material.dart';
import 'package:openvault_app/core/widgets/ov_icon.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/adaptive_scaffold.dart';
import 'package:openvault_app/core/widgets/dot_wave_background.dart';
import 'package:openvault_app/core/widgets/floating_pill_nav_bar.dart';
import 'package:openvault_app/features/vault/vault_bento_screen.dart';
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

  testWidgets(
    'mid-screen horizontal swipe switches tabs and ignores edge Back',
    (tester) async {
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
    },
  );

  testWidgets(
    'mid-screen swipe slides live pages, preserves tab state, cancels short drag, and keeps bold +',
    (tester) async {
      OpenVaultFloatingPillNavBar.resetMotionHandoffForTest();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(OpenVaultFloatingPillNavBar.resetMotionHandoffForTest);

      var current = MainTab.home;
      var homeMounts = 0;

      Widget buildTab(MainTab tab) => switch (tab) {
        MainTab.home => _MountCounterPage(
          key: const ValueKey('page-home'),
          label: 'HOME_PAGE',
          onMount: () => homeMounts++,
        ),
        MainTab.vaultPlus => const ColoredBox(
          key: ValueKey('page-vault'),
          color: Colors.transparent,
          child: Center(child: Text('VAULT_PAGE')),
        ),
        MainTab.items => const ColoredBox(
          key: ValueKey('page-items'),
          color: Colors.transparent,
          child: Center(child: Text('ITEMS_PAGE')),
        ),
      };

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
              body: buildTab(current),
              tabBodyBuilder: buildTab,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(homeMounts, 1);

      // Verify fallback '+' icon uses bold stroke weight when shader unavailable.
      final addIcon = tester.widget<Icon>(
        find.descendant(
          of: find.bySemanticsLabel('New Item'),
          matching: find.byType(Icon),
        ),
      );
      expect(addIcon.weight, greaterThanOrEqualTo(700));

      // Short drag (< 22% threshold) cancels cleanly back to Home.
      await tester.dragFrom(const Offset(260, 400), const Offset(-45, 0));
      await tester.pumpAndSettle();
      expect(current, MainTab.home);

      // Live mid-drag from Home left reveals Vault+ from the right following finger.
      final gesture = await tester.startGesture(const Offset(300, 400));
      await gesture.moveBy(const Offset(-140, 0));
      await tester.pump();

      final homeRect = tester.getRect(find.byKey(const ValueKey('page-home')));
      final vaultRect = tester.getRect(
        find.byKey(const ValueKey('page-vault')),
      );
      expect(homeRect.left, lessThan(0));
      expect(vaultRect.left, greaterThan(0));
      expect(vaultRect.left, lessThan(390));
      // Pages stay edge-to-edge contiguous during drag.
      expect(vaultRect.left - homeRect.right, closeTo(0, 1.0));

      // Releasing past 22% commits to Vault+ and preserves Home mount state.
      await gesture.up();
      await tester.pumpAndSettle();
      expect(current, MainTab.vaultPlus);

      // Swipe back right to Home: Home must still be mounted (not rebuilt).
      await tester.dragFrom(const Offset(100, 400), const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(current, MainTab.home);
      expect(homeMounts, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Kho shares AdaptiveScaffold single DotWaveBackground without vertical seam',
    (tester) async {
      OpenVaultFloatingPillNavBar.resetMotionHandoffForTest();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(OpenVaultFloatingPillNavBar.resetMotionHandoffForTest);

      var current = MainTab.vaultPlus;
      Widget buildTab(MainTab tab) => switch (tab) {
        MainTab.home => const SizedBox.expand(),
        MainTab.vaultPlus => const ColoredBox(
          color: Colors.transparent,
          child: Center(child: Text('VP_SLOT')),
        ),
        MainTab.items => const VaultBentoScreen(),
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: OpenVaultTheme.dark(),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: StatefulBuilder(
              builder: (context, setState) => AdaptiveScaffold(
                selectedTab: current,
                onSelectTab: (next) => setState(() => current = next),
                onNewItem: () {},
                backgroundEnabled: true,
                body: buildTab(current),
                tabBodyBuilder: buildTab,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DotWaveBackground), findsOneWidget);

      // Mid-swipe Vault+ -> Kho: Kho mounts beside Vault+, still ONE shared background.
      final drag = await tester.startGesture(const Offset(300, 400));
      await drag.moveBy(const Offset(-150, 0));
      await tester.pump();
      expect(find.byType(VaultBentoScreen), findsOneWidget);
      expect(find.byType(DotWaveBackground), findsOneWidget);

      final khoScaffold = tester.widget<Scaffold>(
        find.descendant(
          of: find.byType(VaultBentoScreen),
          matching: find.byType(Scaffold),
        ),
      );
      expect(khoScaffold.backgroundColor, Colors.transparent);

      // Release to settle on Kho: still ONE shared DotWaveBackground.
      await drag.up();
      await tester.pumpAndSettle();
      expect(current, MainTab.items);
      expect(find.byType(DotWaveBackground), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'selected icon, label, and + use accentSurface on Light and white on Dark fallback',
    (tester) async {
      OpenVaultFloatingPillNavBar.resetMotionHandoffForTest();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(OpenVaultFloatingPillNavBar.resetMotionHandoffForTest);

      // Verify exact system accentSurface token values for both modes.
      expect(
        OpenVaultThemeTokens.light(accent: OpenVaultAccentPreset.royalBlue)
            .accentSurface,
        const Color(0xFF003BC3),
      );
      expect(
        OpenVaultThemeTokens.dark(accent: OpenVaultAccentPreset.royalBlue)
            .accentSurface,
        const Color(0xFF2454E8),
      );

      final cases = <(ThemeData, Color)>[
        (
          OpenVaultTheme.light(accent: OpenVaultAccentPreset.royalBlue),
          const Color(0xFF003BC3),
        ),
        (
          OpenVaultTheme.dark(accent: OpenVaultAccentPreset.royalBlue),
          Colors.white,
        ),
        (
          OpenVaultTheme.light(accent: OpenVaultAccentPreset.emerald),
          OpenVaultThemeTokens.light(accent: OpenVaultAccentPreset.emerald)
              .accentSurface,
        ),
        (
          OpenVaultTheme.dark(accent: OpenVaultAccentPreset.amber),
          Colors.white,
        ),
      ];

      for (final (theme, expectedColor) in cases) {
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
                  onNewItem: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final homeLabel = tester.widget<Text>(find.text('Home'));
        expect(homeLabel.style?.color, expectedColor);

        final homeIcon = tester.widget<OvIcon>(
          find.byWidgetPredicate(
            (w) => w is OvIcon && w.icon == MainTab.home.icon,
          ),
        );
        expect(homeIcon.color, expectedColor);
        // Twotone in both states: selection never solid-fills Home.
        expect(homeIcon.fill, 0);

        final addIcon = tester.widget<Icon>(
          find.descendant(
            of: find.bySemanticsLabel('New Item'),
            matching: find.byType(Icon),
          ),
        );
        expect(addIcon.color, expectedColor);
      }
      expect(tester.takeException(), isNull);
    },
  );
}

class _MountCounterPage extends StatefulWidget {
  const _MountCounterPage({
    super.key,
    required this.label,
    required this.onMount,
  });

  final String label;
  final VoidCallback onMount;

  @override
  State<_MountCounterPage> createState() => _MountCounterPageState();
}

class _MountCounterPageState extends State<_MountCounterPage> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => Center(child: Text(widget.label));
}
