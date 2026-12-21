import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/widgets/ov_glyph_registry.dart';
import 'package:openvault_app/core/widgets/ov_icon.dart';
import 'package:material_symbols_icons/symbols.dart';

void main() {
  test('parseSvgPath handles Figma-style commands', () {
    final p = parseSvgPath(
      'M4 4h16v16H4z M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18 '
      'M6 12c2-3 4-3 6 0s4 3 6 0 q2 2 0 4t-4 0',
    );
    final b = p.getBounds();
    expect(b.left, lessThanOrEqualTo(3.1));
    expect(b.right, greaterThanOrEqualTo(20.9));
    expect(b.top, lessThanOrEqualTo(3.1));
    expect(b.bottom, greaterThanOrEqualTo(20.9));
  });

  testWidgets('OvIcon renders interim glyph and VaultPlus-sized box', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: OvIcon(Symbols.lock, size: 24))),
    );
    expect(find.byType(OvIcon), findsOneWidget);
    expect(tester.getSize(find.byType(OvIcon)), const Size(24, 24));
  });
  testWidgets('glyph keeps size inside larger tight box', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 52,
            height: 52,
            child: OvIcon(Symbols.lock, size: 24),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(SvgPicture)), const Size(24, 24));
    expect(
      tester.getCenter(find.byType(SvgPicture)),
      tester.getCenter(find.byType(OvIcon)),
    );
  });
}
