import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/ov_animations.dart';

void main() {
  tearDown(() => ovSheetPresentationProgress.value = 0);

  testWidgets('underlay scales/blurs/dims with sheet progress', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        home: const Scaffold(body: Text('page')),
      ),
    );
    expect(find.byType(ImageFiltered), findsNothing);

    ovSheetPresentationProgress.value = 1;
    await tester.pump();
    expect(find.byType(ImageFiltered), findsOneWidget);
    // Page content is scaled toward the top centre: its painted
    // rect is narrower than the full test surface (800 wide).
    final rect = tester.getRect(find.text('page'));
    expect(rect.left, greaterThan(0));

    ovSheetPresentationProgress.value = 0;
    await tester.pump();
    expect(find.byType(ImageFiltered), findsNothing);
  });

  testWidgets('reduce motion disables underlay effect', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const Scaffold(body: Text('page')),
      ),
    );
    ovSheetPresentationProgress.value = 1;
    await tester.pump();
    expect(find.byType(ImageFiltered), findsNothing);
  });

  testWidgets('sheet route reports progress and wraps inner card', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ovShowModalBottomSheet<void>(
                context: context,
                builder: (_) => const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('sheet body'),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('sheet body'), findsOneWidget);
    expect(find.byType(OvSheetInnerCard), findsOneWidget);
    expect(ovSheetPresentationProgress.value, 1);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('sheet body'), findsNothing);
    expect(ovSheetPresentationProgress.value, 0);
  });

  testWidgets('innerCard false keeps add-sheet layout unwrapped', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ovShowModalBottomSheet<void>(
                context: context,
                innerCard: false,
                builder: (_) => const Text('add body'),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('add body'), findsOneWidget);
    expect(find.byType(OvSheetInnerCard), findsNothing);
  });
}
