import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:openvault_app/app.dart';
import 'package:openvault_app/core/crypto/rust_crypto_bridge.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/floating_pill_nav_bar.dart';
import 'package:openvault_app/core/widgets/membership_card_3d.dart';
import 'package:openvault_app/core/widgets/syntax_password_text.dart';
import 'package:openvault_app/core/widgets/totp_countdown_ring.dart';
import 'package:openvault_app/core/widgets/tour_coachmark_overlay.dart';
import 'package:openvault_app/features/home/favorites_list_screen.dart';
import 'package:openvault_app/features/home/search_screen.dart';
import 'package:openvault_app/l10n/app_localizations.dart';

class _UnlockedAuthNotifier extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
        email: 'demo@example.org',
        isAuthenticated: true,
        isUnlocked: true,
        onboardingCompleted: true,
        mobileTourSeen: true,
        vaultPlusTourSeen: true,
      );
}

Widget _wrapTestApp(
  Widget child, {
  Locale locale = const Locale('vi'),
  OpenVaultAccentPreset accent = OpenVaultAccentPreset.royalBlue,
}) {
  return MaterialApp(
    theme: OpenVaultTheme.light(accent: accent),
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Scaffold(body: child),
  );
}

void main() {
  test('Theme tokens define 6 accent presets and zero pure #000000', () {
    expect(OpenVaultAccentPreset.values.length, 6);
    for (final preset in OpenVaultAccentPreset.values) {
      final t = OpenVaultThemeTokens.light(accent: preset);
      expect(t.isDark, isFalse);
      expect(t.background.toARGB32(), isNot(0xFF000000));
      expect(t.onSurface.toARGB32(), isNot(0xFF000000));
      expect(t.primaryContainer, preset.primary);
    }
  });

  testWidgets('OpenVaultApp boots in VI Light mode with Stitch Bento & Figma nav tabs', (tester) async {
    tester.view.physicalSize = const Size(390, 884);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final container = ProviderContainer(
      overrides: [authStateProvider.overrideWith(_UnlockedAuthNotifier.new)],
    );
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const OpenVaultApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Kho Bảo Mật'), findsOneWidget);
    expect(find.text('Trang chủ'), findsOneWidget);
    // Inactive tabs are icon-only (no stacked label below icon).
    expect(find.text('Kho'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Kho'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Kho Lưu Trữ'), findsOneWidget);
    expect(find.text('Loại mục đã ghim'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Vault+'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Két sắt Vault+ Tách Biệt'), findsOneWidget);
  });

  testWidgets('OpenVaultFloatingPillNavBar displays expanding EN pill and triggers callbacks', (tester) async {
    MainTab current = MainTab.home;
    var addTapped = false;

    await tester.pumpWidget(
      _wrapTestApp(
        StatefulBuilder(
          builder: (context, setState) {
            return Align(
              alignment: Alignment.bottomCenter,
              child: OpenVaultFloatingPillNavBar(
                selectedTab: current,
                onSelect: (t) => setState(() => current = t),
                onNewItem: () => addTapped = true,
              ),
            );
          },
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Items'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Items'));
    await tester.pumpAndSettle();
    expect(current, MainTab.items);
    expect(find.text('Items'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('New Item'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(addTapped, isTrue);
  });

  testWidgets('MembershipCard3D flips between front member info and back QR', (tester) async {
    await tester.pumpWidget(
      _wrapTestApp(
        const Padding(
          padding: EdgeInsets.all(16),
          child: MembershipCard3D(
            card: MembershipCardData(
              id: 'm1',
              title: 'AirMiles Club',
              issuer: 'AirMiles',
              memberId: 'AM-9940-2210',
              tier: 'Gold',
              holderName: 'Nguyen Van A',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AirMiles'), findsOneWidget);
    expect(find.text('AM-9940-2210'), findsOneWidget);

    await tester.tap(find.byType(MembershipCard3D));
    await tester.pumpAndSettle();
    expect(find.text('AirMiles Club'), findsOneWidget);
  });

  testWidgets('TourCoachmarkOverlay advances steps and invokes completion', (tester) async {
    var completed = false;

    await tester.pumpWidget(
      _wrapTestApp(
        Stack(
          children: [
            const SizedBox.expand(),
            TourCoachmarkOverlay(
              steps: const [
                TourStepSpec(id: '1', title: 'Bước một', description: 'Mô tả 1'),
                TourStepSpec(id: '2', title: 'Bước hai', description: 'Mô tả 2'),
              ],
              onComplete: () => completed = true,
              onSkip: () {},
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bước một'), findsOneWidget);
    await tester.tap(find.text('Tiếp theo'));
    await tester.pumpAndSettle();
    expect(find.text('Bước hai'), findsOneWidget);

    await tester.tap(find.text('Hoàn tất'));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
  });

  testWidgets('SyntaxColoredPasswordText & TotpCountdownRing render cleanly', (tester) async {
    await tester.pumpWidget(
      _wrapTestApp(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SyntaxColoredPasswordText(password: 'Abc123!@#', revealed: true),
            TotpCountdownRing(code: '482916', periodSeconds: 30, remainingSeconds: 18),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('482 916'), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
  });

  test('RustCryptoBridge FFI executes real Rust crypto, TOTP, EFF passphrase, and Anti-Phishing', () {
    final dllPath =
        '${Directory.current.path}\\..\\..\\crates\\openvault-core\\target\\debug\\openvault_core.dll';
    if (!File(dllPath).existsSync()) {
      fail('Expected Rust test DLL at $dllPath');
    }
    final bridge = RustCryptoBridge(explicitLibraryPath: dllPath);

    final symKey = bridge.generateUserSymmetricKeyB64();
    final ct2 = bridge.encryptString('OpenVault Flutter Rust FFI!', symKey);
    expect(ct2.startsWith('2.'), isTrue);
    expect(bridge.decryptString(ct2, symKey), 'OpenVault Flutter Rust FFI!');

    final ct7 = bridge.encryptStringWithAad('AAD Secret', symKey, 'cipher:c1:password');
    expect(ct7.startsWith('7.'), isTrue);
    expect(
      bridge.decryptStringAuto(ct7, symKey, aad: 'cipher:c1:password'),
      'AAD Secret',
    );

    final totp = bridge.generateTotp('GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ', 59 * 1000);
    expect(totp['code'], '287082');

    final phrase = bridge.generateEffPassphrase(wordCount: 5);
    expect(phrase.split('-').length, 5);

    final phish = bridge.detectLookalikeDomain('https://githuh.com/login', ['github.com']);
    expect(phish, isNotNull);
    expect(phish!['reason'], 'typosquatting');
  });

  testWidgets('HomeBentoScreen supports 5 context tabs, hides Frequent on Alerts, and opens Recent Quick Modal', (tester) async {
    tester.view.physicalSize = const Size(390, 884);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final container = ProviderContainer(
      overrides: [authStateProvider.overrideWith(_UnlockedAuthNotifier.new)],
    );
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const OpenVaultApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Kho Bảo Mật'), findsOneWidget);
    expect(find.text('Tổng quan'), findsOneWidget);
    expect(find.text('Công việc'), findsOneWidget);

    await tester.drag(find.byKey(const Key('home-context-tabs')), const Offset(-260, 0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Cá nhân'), findsOneWidget);
    expect(find.text('Tài chính'), findsOneWidget);
    expect(find.text('Cần xử lý'), findsWidgets);

    await tester.drag(find.byKey(const Key('home-context-tabs')), const Offset(260, 0));
    await tester.pump(const Duration(milliseconds: 100));

    // Frequent (2x2) & Recent Activity sections appear on Overview
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Thường dùng'), findsOneWidget);
    expect(find.text('Mới tạo & Cập nhật'), findsOneWidget);
    expect(find.text('Tùy biến giao diện Home'), findsOneWidget);

    // Open Recent Quick Detail Modal from Recent row and close it
    await tester.tap(find.text('Mới sửa').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Xem chi tiết'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Switch back up and tap 'Cần xử lý' tab -> Thường dùng hides
    await tester.drag(find.byType(ListView).first, const Offset(0, 400));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Cần xử lý').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Thường dùng'), findsNothing);
  });

  testWidgets('OpenVaultFloatingPillNavBar opens 4-action Radial Menu on 500ms hold', (tester) async {
    tester.view.physicalSize = const Size(390, 884);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authStateProvider.overrideWith(_UnlockedAuthNotifier.new)],
        child: const OpenVaultApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final addCenter = tester.getCenter(find.bySemanticsLabel('Thêm mục mới'));
    final gesture = await tester.startGesture(addCenter);
    await tester.pump(const Duration(milliseconds: 560));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.bySemanticsLabel('Khóa kho'), findsOneWidget);
    expect(find.bySemanticsLabel('Tạo mật khẩu'), findsOneWidget);
    expect(find.bySemanticsLabel('Quét mã QR 2FA'), findsOneWidget);
    expect(find.bySemanticsLabel('Cài đặt'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Hủy'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(find.bySemanticsLabel('Khóa kho'), findsNothing);
  });

  testWidgets('CustomizeHomeSheet opens with 7 widgets and saves toggled state', (tester) async {
    tester.view.physicalSize = const Size(390, 884);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final container = ProviderContainer(
      overrides: [authStateProvider.overrideWith(_UnlockedAuthNotifier.new)],
    );
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const OpenVaultApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.drag(find.byType(ListView).first, const Offset(0, -450));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Thường dùng'), findsOneWidget);

    await tester.tap(find.text('Tùy biến giao diện Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Tùy chỉnh trang chủ'), findsOneWidget);
    expect(find.text('7 / 7 bật'), findsOneWidget);

    // Toggle last widget ('Thường dùng') off inside sheet
    await tester.tap(find.text('Thường dùng').last);
    await tester.pump();
    // Save button
    await tester.tap(find.text('Lưu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Tùy chỉnh trang chủ'), findsNothing);
  });

  testWidgets('VaultSearchScreen transitions between Idle and Active Stitch states cleanly', (tester) async {
    tester.view.physicalSize = const Size(390, 884);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final container = ProviderContainer(
      overrides: [authStateProvider.overrideWith(_UnlockedAuthNotifier.new)],
    );
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: OpenVaultTheme.light(),
          locale: const Locale('vi'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const VaultSearchScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Idle state: recent searches + 6 category tiles + smart suggestions
    expect(find.text('Tìm kiếm gần đây'), findsOneWidget);
    expect(find.text('Tìm nhanh theo loại mục'), findsOneWidget);
    expect(find.text('Gợi ý thông minh'), findsOneWidget);

    // Enter query -> Active state shows Best Match + 2FA strip
    await tester.enterText(find.byType(TextField), 'github');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Khớp chính xác nhất'), findsOneWidget);
    expect(find.text('Chép mật khẩu'), findsOneWidget);
    expect(find.text('GitHub'), findsOneWidget);

    // Clear query back to Idle state
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text('Tìm kiếm gần đây'), findsOneWidget);
  });

  testWidgets('FavoritesListScreen filters pinned items and searches cleanly', (tester) async {
    tester.view.physicalSize = const Size(390, 884);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final container = ProviderContainer(
      overrides: [authStateProvider.overrideWith(_UnlockedAuthNotifier.new)],
    );
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: OpenVaultTheme.light(),
          locale: const Locale('vi'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const FavoritesListScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Yêu Thích'), findsOneWidget);
    expect(find.text('Ghim trên Trang chủ'), findsOneWidget);
    expect(find.text('GitHub'), findsOneWidget);

    await tester.drag(find.textContaining('Đăng nhập ('), const Offset(-180, 0));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.textContaining('2FA ('));
    await tester.pump();
    expect(find.text('GitHub'), findsOneWidget);
    expect(find.text('Cloudflare'), findsNothing);
  });
}
