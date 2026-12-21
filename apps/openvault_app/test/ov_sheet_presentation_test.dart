import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/ov_animations.dart';
import 'package:openvault_app/core/widgets/ov_icon.dart';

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
    expect(OvSheetUnderlayEffect.targetScale, closeTo(0.888, 0.0001));
    expect(OvSheetUnderlayEffect.blurSigma, 2.5);
    expect(OvSheetUnderlayEffect.dimAlpha, lessThanOrEqualTo(0.08));
    final filtered = tester.widget<ImageFiltered>(find.byType(ImageFiltered));
    expect(filtered.imageFilter.toString(), contains('2.5'));
    final clip = tester.widget<ClipRRect>(find.byType(ClipRRect).first);
    expect(
      clip.borderRadius,
      BorderRadius.circular(OvSheetUnderlayEffect.cornerRadius),
    );
    expect(find.byType(ImageFiltered), findsOneWidget);
    final backdrop = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('ov-sheet-grey-backdrop')),
    );
    expect(
      backdrop.color,
      Color.alphaBlend(
        Colors.black.withValues(
          alpha: OvSheetUnderlayEffect.backdropDarkenAlpha,
        ),
        const Color(0xFFF4F5F7),
      ),
    );
    // Page content is scaled toward the top centre: its painted
    // rect is narrower than the full test surface (800 wide).
    final rect = tester.getRect(find.text('page'));
    expect(rect.left, greaterThan(0));
    final clipRect = tester.getRect(find.byType(ClipRRect).first);
    expect(clipRect.top, closeTo(OvSheetUnderlayEffect.statusBarGap, 0.01));

    ovSheetPresentationProgress.value = 0;
    await tester.pump();
    expect(find.byType(ImageFiltered), findsNothing);
  });

  testWidgets('page top sits below status bar with gap', (tester) async {
    const statusBarHeight = 24.0;
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: const EdgeInsets.only(top: statusBarHeight),
            viewPadding: const EdgeInsets.only(top: statusBarHeight),
          ),
          child: child!,
        ),
        home: const Scaffold(body: Text('page')),
      ),
    );
    ovSheetPresentationProgress.value = 1;
    await tester.pump();
    final clipRect = tester.getRect(find.byType(ClipRRect).first);
    expect(
      clipRect.top,
      closeTo(statusBarHeight + OvSheetUnderlayEffect.statusBarGap, 0.01),
    );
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
    expect(find.byIcon(Icons.light_mode), findsNWidgets(2));
    expect(find.byIcon(Icons.dark_mode), findsNWidgets(2));
    expect(find.byType(OvSheetDivider), findsOneWidget);
    final checkRect = tester.getRect(
      find.byWidgetPredicate((w) => w is OvIcon && w.icon == Symbols.check),
    );
    expect(checkRect.right, greaterThan(cardRect.right - 32));
    expect(
      tester.getRect(find.text('Light')).left,
      closeTo(tester.getRect(find.text('Dark')).left, 0.01),
    );
  });

  testWidgets('icon-less selector rows align text, divider and check', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        home: const Scaffold(
          body: OvSheetInnerCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OvSheetOptionRow(title: 'Tiếng Việt', selected: true),
                OvSheetDivider(indent: 16),
                OvSheetOptionRow(
                  title: 'Français',
                  enabled: false,
                  showCheck: false,
                  trailing: Text('Sắp có'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final cardRect = tester.getRect(find.byType(OvSheetInnerCard));
    expect(
      tester.getRect(find.text('Tiếng Việt')).left,
      closeTo(cardRect.left + 28, 0.01),
    );
    expect(
      tester.getRect(find.text('Français')).left,
      closeTo(cardRect.left + 28, 0.01),
    );
    final divider = tester.widget<Divider>(find.byType(Divider));
    expect(divider.indent, 16);
    expect(divider.color!.a, greaterThan(0.6));
    final check = find.byWidgetPredicate(
      (w) => w is OvIcon && w.icon == Symbols.check,
    );
    expect(check, findsOneWidget);
    expect(tester.getRect(check).right, greaterThan(cardRect.right - 32));
    final circle = tester.widget<Container>(
      find.ancestor(of: check, matching: find.byType(Container)).first,
    );
    expect((circle.decoration! as BoxDecoration).shape, BoxShape.circle);
    final selectedMaterial = tester.widget<Material>(
      find
          .ancestor(
            of: find.text('Tiếng Việt'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(selectedMaterial.color, Colors.transparent);
  });

  testWidgets('single-line sheet title fits narrow width on one line', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(280, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: OpenVaultTheme.light(),
        home: const Scaffold(
          body: OvSheetTitle(title: 'Thiết bị đã đăng nhập', singleLine: true),
        ),
      ),
    );
    final text = tester.widget<Text>(find.text('Thiết bị đã đăng nhập'));
    expect(text.maxLines, 1);
    expect(text.softWrap, isFalse);
    expect(find.byType(FittedBox), findsOneWidget);
    expect(tester.getSize(find.byType(OvSheetTitle)).height, lessThan(57));
    expect(
      tester.getRect(find.text('Thiết bị đã đăng nhập')).width,
      lessThanOrEqualTo(280 - 112),
    );
  });
}
