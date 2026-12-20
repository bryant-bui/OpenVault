import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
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
}
