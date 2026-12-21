import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:openvault_app/core/router/app_router.dart';
import 'package:openvault_app/core/router/tab_back_stack.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/floating_pill_nav_bar.dart';
import 'package:openvault_app/core/widgets/ov_animations.dart';
import 'package:openvault_app/features/items/new_item_picker_sheet.dart';
import 'package:openvault_app/l10n/app_localizations.dart';

Future<ProviderContainer> _pumpTabShell(
  WidgetTester tester, {
  required String initialRoute,
  bool dark = false,
  bool reduceMotion = false,
  bool unlockVaultPlus = false,
}) async {
  TabBackStack.visit(MainTab.home, freshUnlock: true);
  OpenVaultFloatingPillNavBar.resetMotionHandoffForTest();
  tester.view.physicalSize = const Size(460, 900);
  tester.view.devicePixelRatio = 1;
  tester.view.viewPadding = const FakeViewPadding(top: 32, bottom: 16);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewPadding);
  addTearDown(OpenVaultFloatingPillNavBar.resetMotionHandoffForTest);

  final container = ProviderContainer();
  addTearDown(container.dispose);

  // Put auth into unlocked state (tour seen) so GoRouter stays on the root tabs.
  container.read(authStateProvider.notifier).state = const AuthState(
    isAuthenticated: true,
    isUnlocked: true,
    onboardingCompleted: true,
    mobileTourSeen: true,
    vaultPlusTourSeen: true,
    email: 'a@b.c',
  );
  if (unlockVaultPlus) {
    container.read(vaultPlusStateProvider.notifier).state = const VaultPlusState(
      isConfigured: true,
      configStatusKnown: true,
      recoveryConfirmed: true,
      isUnlocked: true,
    );
  }
  final router = container.read(appRouterProvider);
  router.go(initialRoute);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: dark ? OpenVaultTheme.dark() : OpenVaultTheme.light(),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: const TextScaler.linear(0.85),
          ),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<bool> _sendSystemBack(WidgetTester tester) async {
  var handled = false;
  final data = const JSONMethodCodec().encodeMethodCall(
    const MethodCall('popRoute'),
  );
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    data,
    (ByteData? reply) {
      if (reply != null) {
        handled = const JSONMethodCodec().decodeEnvelope(reply) == true;
      }
    },
  );
  return handled;
}

void main() {
  testWidgets(
    'Home & Kho Add sheet shrinks/blurs/dims page behind (0.888, statusBar+12) and system Back closes sheet one step without exiting',
    (tester) async {
      final container = await _pumpTabShell(tester, initialRoute: '/home');
      final router = container.read(appRouterProvider);

      expect(find.byType(OvSheetUnderlayEffect), findsOneWidget);
      expect(ovSheetPresentationProgress.value, closeTo(0.0, 0.01));

      // Open Add sheet from Home '+' orb.
      await tester.tap(find.bySemanticsLabel('New Item'));
      await tester.pumpAndSettle();
      expect(find.byType(NewItemPickerSheet), findsOneWidget);
      expect(ovSheetPresentationProgress.value, closeTo(1.0, 0.01));
      expect(find.byKey(const ValueKey('ov-sheet-grey-backdrop')), findsOneWidget);

      // Verify exact underlay shrink scale (0.888) and top offset (statusBar 32 + 12 = 44).
      final backdropFinder = find.byKey(const ValueKey('ov-sheet-grey-backdrop'));
      final transforms = tester
          .widgetList<Transform>(
            find.descendant(of: backdropFinder, matching: find.byType(Transform)),
          )
          .toList();
      expect(
        transforms.any((t) => (t.transform.storage[0] - 0.888).abs() < 0.005),
        isTrue,
      );
      expect(
        transforms.any((t) => (t.transform.storage[13] - 44.0).abs() < 0.5),
        isTrue,
      );

      // System/predictive Back must handle pop (not exit app) and close ONLY the sheet.
      final handledHome = await _sendSystemBack(tester);
      await tester.pumpAndSettle();
      expect(handledHome, isTrue);
      expect(find.byType(NewItemPickerSheet), findsNothing);
      expect(ovSheetPresentationProgress.value, closeTo(0.0, 0.01));
      expect(router.state.uri.path, '/home');

      // Switch to Kho (/items), open Add sheet, press Back -> closes sheet only, stays on Kho.
      await tester.tap(find.bySemanticsLabel('Items'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/items');

      await tester.tap(find.bySemanticsLabel('New Item'));
      await tester.pumpAndSettle();
      expect(find.byType(NewItemPickerSheet), findsOneWidget);
      expect(ovSheetPresentationProgress.value, closeTo(1.0, 0.01));

      final handledKhoSheet = await _sendSystemBack(tester);
      await tester.pumpAndSettle();
      expect(handledKhoSheet, isTrue);
      expect(find.byType(NewItemPickerSheet), findsNothing);
      expect(ovSheetPresentationProgress.value, closeTo(0.0, 0.01));
      expect(router.state.uri.path, '/items');

      // Next Back (no sheet open) walks TabBackStack from Kho -> Home without exiting.
      final handledKhoBack = await _sendSystemBack(tester);
      await tester.pumpAndSettle();
      expect(handledKhoBack, isTrue);
      expect(router.state.uri.path, '/home');

      // Back on Home with empty TabBackStack and no sheet open bubbles cleanly.
      final handledExit = await _sendSystemBack(tester);
      expect(handledExit, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Vault+ Add Document sheet shrinks page behind and system Back closes sheet preserving Vault+ unlocked state',
    (tester) async {
      final container = await _pumpTabShell(
        tester,
        initialRoute: '/vault-plus',
        dark: true,
        unlockVaultPlus: true,
      );
      final router = container.read(appRouterProvider);

      // Open Vault+ Add Document sheet via '+' orb.
      await tester.tap(find.bySemanticsLabel('New Item'));
      await tester.pumpAndSettle();
      expect(ovSheetPresentationProgress.value, closeTo(1.0, 0.01));
      expect(find.byKey(const ValueKey('ov-sheet-grey-backdrop')), findsOneWidget);

      // System Back closes ONLY the Vault+ Add sheet, keeps Vault+ tab & unlocked state.
      final handled = await _sendSystemBack(tester);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      expect(handled, isTrue);
      expect(ovSheetPresentationProgress.value, closeTo(0.0, 0.01));
      expect(router.state.uri.path, '/vault-plus');
      expect(container.read(vaultPlusStateProvider).isUnlocked, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Add sheet respects reduced motion and closes cleanly on Back',
    (tester) async {
      await _pumpTabShell(tester, initialRoute: '/home', reduceMotion: true);

      await tester.tap(find.bySemanticsLabel('New Item'));
      await tester.pumpAndSettle();
      expect(find.byType(NewItemPickerSheet), findsOneWidget);
      // Reduced motion disables the underlay shrink/blur backdrop.
      expect(find.byKey(const ValueKey('ov-sheet-grey-backdrop')), findsNothing);

      final handled = await _sendSystemBack(tester);
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(find.byType(NewItemPickerSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
