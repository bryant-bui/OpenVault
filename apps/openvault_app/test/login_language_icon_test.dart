import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/ov_icon.dart';
import 'package:openvault_app/features/auth/auth_screens.dart';
import 'package:openvault_app/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _buildTestApp({required ThemeData theme, required ProviderContainer container}) {
  return UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (context, ref, _) => MaterialApp(
        theme: theme,
        locale: ref.watch(appLocaleProvider),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const LoginRegisterScreen(),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('language icon sits at top-right without overlap on narrow cover (light & dark)', (tester) async {
    tester.view.physicalSize = const Size(280, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in [OpenVaultTheme.light(), OpenVaultTheme.dark()]) {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(_buildTestApp(theme: theme, container: container));
      await tester.pumpAndSettle();

      final langIcon = find.byTooltip('Ngôn ngữ');
      final backIcon = find.byWidgetPredicate(
        (w) => w is OvIcon && w.icon == Symbols.arrow_back,
      );
      final zkLabel = find.text('Zero-Knowledge');

      expect(langIcon, findsOneWidget);
      expect(backIcon, findsOneWidget);
      expect(zkLabel, findsOneWidget);

      final backRect = tester.getRect(backIcon);
      final zkRect = tester.getRect(zkLabel);
      final langRect = tester.getRect(langIcon);

      expect(langRect.left, greaterThanOrEqualTo(zkRect.right - 0.1));
      expect(langRect.left, greaterThan(backRect.right));
      expect(langRect.overlaps(backRect), isFalse);
      expect(langRect.overlaps(zkRect), isFalse);
      expect(langRect.right, lessThanOrEqualTo(280));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('selecting language applies immediately and persists to ov_locale', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(_buildTestApp(theme: OpenVaultTheme.light(), container: container));
    await tester.pumpAndSettle();

    expect(container.read(appLocaleProvider).languageCode, 'vi');
    expect(find.text('Đăng nhập'), findsOneWidget);

    await tester.tap(find.byTooltip('Ngôn ngữ'));
    await tester.pumpAndSettle();

    expect(find.text('Tiếng Việt'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(container.read(appLocaleProvider).languageCode, 'en');
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byTooltip('Language'), findsOneWidget);
    final prefsAfterEn = await SharedPreferences.getInstance();
    expect(prefsAfterEn.getString('ov_locale'), 'en');

    await tester.tap(find.byTooltip('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếng Việt'));
    await tester.pumpAndSettle();

    expect(container.read(appLocaleProvider).languageCode, 'vi');
    expect(find.text('Đăng nhập'), findsOneWidget);
    final prefsAfterVi = await SharedPreferences.getInstance();
    expect(prefsAfterVi.getString('ov_locale'), 'vi');
  });
}
