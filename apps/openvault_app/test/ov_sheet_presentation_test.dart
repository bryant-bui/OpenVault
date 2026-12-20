import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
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
    expect(OvSheetUnderlayEffect.targetScale, inInclusiveRange(0.93, 0.95));
    expect(OvSheetUnderlayEffect.blurSigma, lessThanOrEqualTo(2));
    expect(OvSheetUnderlayEffect.dimAlpha, lessThanOrEqualTo(0.08));
    final filtered = tester.widget<ImageFiltered>(find.byType(ImageFiltered));
    expect(filtered.imageFilter.toString(), contains('2'));
    final clip = tester.widget<ClipRRect>(find.byType(ClipRRect).first);
    expect(
      clip.borderRadius,
      BorderRadius.circular(OvSheetUnderlayEffect.cornerRadius),
    );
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

  testWidgets('inner card inset and radius are concentric with sheet', (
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
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                builder: (_) => const SizedBox(
                  height: 120,
                  width: double.infinity,
                  child: Text('geometry body'),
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

    final sheetRect = tester.getRect(find.byType(BottomSheet));
    final frameFinder = find.descendant(
      of: find.byType(OvSheetInnerCard),
      matching: find.byType(DecoratedBox),
    );
    final frameRect = tester.getRect(frameFinder.first);
    expect(frameRect.left - sheetRect.left, OvSheetInnerCard.inset);
    expect(sheetRect.right - frameRect.right, OvSheetInnerCard.inset);
    expect(frameRect.top - sheetRect.top, OvSheetInnerCard.inset);
    expect(sheetRect.bottom - frameRect.bottom, OvSheetInnerCard.inset);

    final frame = tester.widget<DecoratedBox>(frameFinder.first);
    final decoration = frame.decoration as BoxDecoration;
    expect(decoration.borderRadius, BorderRadius.circular(12));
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

  testWidgets('title sits above grey card and selected check is far right', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ovShowModalBottomSheet<void>(
                context: context,
                title: 'Appearance',
                showCloseButton: true,
                builder: (_) => const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OvSheetOptionRow(
                      icon: Icons.light_mode,
                      title: 'Light',
                      selected: true,
                    ),
                    OvSheetDivider(),
                    OvSheetOptionRow(icon: Icons.dark_mode, title: 'Dark'),
                  ],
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

    final titleRect = tester.getRect(find.text('Appearance'));
    final cardRect = tester.getRect(find.byType(OvSheetInnerCard));
    expect(titleRect.bottom, lessThanOrEqualTo(cardRect.top));
    expect(titleRect.center.dx, closeTo(180, 1));
    expect(find.byIcon(Icons.light_mode), findsOneWidget);
    expect(find.byIcon(Icons.dark_mode), findsOneWidget);
    expect(find.byType(OvSheetDivider), findsOneWidget);
    final checkRect = tester.getRect(find.byIcon(Symbols.check));
    expect(checkRect.right, greaterThan(cardRect.right - 32));
    expect(
      tester.getRect(find.text('Light')).left,
      closeTo(tester.getRect(find.text('Dark')).left, 0.01),
    );
  });
}
