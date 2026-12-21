import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/ov_animations.dart';
import 'package:openvault_app/core/widgets/ov_icon.dart';
import 'package:openvault_app/features/settings/settings_screens.dart';
import 'package:openvault_app/l10n/app_localizations.dart';

void main() {
  testWidgets('account basic-info labels share one left edge', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: OpenVaultTheme.light(),
          locale: const Locale('vi'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const SettingsAccountScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    final labels = [
      'Tên hiển thị',
      'Tên đăng nhập',
      'Email',
      'Máy chủ đồng bộ',
    ];
    for (final label in labels) {
      await tester.ensureVisible(find.text(label));
      await tester.pump(const Duration(seconds: 1));
    }

    final leftEdges = labels
        .map((label) => tester.getTopLeft(find.text(label)).dx)
        .toList();
    for (final left in leftEdges.skip(1)) {
      expect(left, closeTo(leftEdges.first, 0.01));
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('account sheets use outside title, no X, white inputs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: OpenVaultTheme.light(),
          locale: const Locale('vi'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const SettingsAccountScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    // Row icons render through OvIcon (Twotone), not Material Icon.
    final changePasswordIcon = find.byWidgetPredicate(
      (w) => w is OvIcon && w.icon == Symbols.key,
    );
    await tester.ensureVisible(changePasswordIcon.first);
    await tester.tap(changePasswordIcon.first);
    await tester.pumpAndSettle();

    expect(find.byType(OvSheetTitle), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is OvIcon && w.icon == Symbols.close),
      findsNothing,
    );
    expect(find.byIcon(Symbols.close), findsNothing);
    final titleRect = tester.getRect(find.byType(OvSheetTitle));
    final cardRect = tester.getRect(find.byType(OvSheetInnerCard));
    expect(titleRect.bottom, lessThanOrEqualTo(cardRect.top));
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields, hasLength(3));
    for (final field in fields) {
      expect(field.decoration?.filled, isTrue);
      expect(
        field.decoration?.fillColor,
        OpenVaultTheme.light()
            .extension<OpenVaultThemeTokens>()!
            .surfaceContainerLowest,
      );
      expect(field.decoration?.hintText, isNotEmpty);
      expect(field.decoration?.suffixIcon, isNotNull);
    }

    // Swipe down still dismisses without an X button.
    await tester.drag(find.byType(OvSheetInnerCard), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.byType(OvSheetTitle), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
