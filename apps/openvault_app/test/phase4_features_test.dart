import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openvault_app/core/crypto/rust_crypto_bridge.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/features/auth/auth_screens.dart';
import 'package:openvault_app/features/generator/password_generator_screen.dart';
import 'package:openvault_app/features/items/new_item_picker_sheet.dart';
import 'package:openvault_app/features/onboarding/onboarding_screen.dart';
import 'package:openvault_app/features/onboarding/splash_screen.dart';
import 'package:openvault_app/features/settings/settings_screens.dart';
import 'package:openvault_app/features/tour/tour_specs.dart';
import 'package:openvault_app/features/vault/sync_conflict_screen.dart';
import 'package:openvault_app/features/vault/vault_bento_screen.dart';
import 'package:openvault_app/l10n/app_localizations.dart';

void main() {
  setUpAll(() {
    final debugDll = File(
      '../../crates/openvault-core/target/debug/openvault_core.dll',
    );
    if (debugDll.existsSync()) {
      RustCryptoBridge.instance = RustCryptoBridge(
        explicitLibraryPath: debugDll.absolute.path,
      );
    }
  });

  test('VaultItemKind covers all 16 schema v2 kinds and legacy fallback', () {
    expect(VaultItemKind.values.length, 16);
    expect(VaultItemKind.resolve(cipherType: 1), VaultItemKind.login);
    expect(VaultItemKind.resolve(cipherType: 3), VaultItemKind.paymentCard);
    expect(VaultItemKind.resolve(cipherType: 4), VaultItemKind.identity);
    expect(
      VaultItemKind.resolve(cipherType: 2, secureNoteType: 1),
      VaultItemKind.softwareLicense,
    );
    expect(
      VaultItemKind.resolve(cipherType: 2, secureNoteType: 2),
      VaultItemKind.passport,
    );
    expect(
      VaultItemKind.resolve(cipherType: 2, secureNoteType: 3),
      VaultItemKind.idCard,
    );
    expect(
      VaultItemKind.resolve(cipherType: 2, ovKind: 'wifi'),
      VaultItemKind.wifi,
    );
    expect(VaultItemKind.wifi.schemaFields.isNotEmpty, isTrue);
  });

  test('Tour specs define 9 mobile steps and 4 Vault+ steps', () {
    expect(OpenVaultTourSpecs.mobileTour(true).length, 9);
    expect(OpenVaultTourSpecs.mobileTour(false).length, 9);
    expect(OpenVaultTourSpecs.vaultPlusTour(true).length, 4);
    expect(OpenVaultTourSpecs.vaultPlusTour(false).length, 4);
  });

  test('VaultNotifier resolves 409 conflicts and computes Watchtower score', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final vault = container.read(vaultStateProvider.notifier);
    vault.seedDefaultDemoIfEmpty();
    expect(container.read(vaultStateProvider).activeItems.length, 7);

    final summary = vault.computeWatchtower();
    expect(summary.totalLogins, 3);
    expect(summary.weakCount, greaterThanOrEqualTo(2));
    expect(summary.reusedCount, greaterThanOrEqualTo(2));

    vault.simulateDemoConflict();
    expect(container.read(vaultStateProvider).pendingConflicts.length, 1);
    final conflictItemId =
        container.read(vaultStateProvider).pendingConflicts.first.itemId;
    vault.resolveConflict(conflictItemId, keepLocal: false);
    expect(container.read(vaultStateProvider).pendingConflicts, isEmpty);
  });

  test('VaultPlusNotifier enforces >=8 char passphrase and 0% mobile PIN', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final safe = container.read(vaultPlusStateProvider.notifier);
    expect(safe.setupPassphrase('1234'), isFalse);
    expect(safe.setupPassphrase('Correct-Horse-Battery-Staple-2026'), isTrue);
    expect(container.read(vaultPlusStateProvider).isUnlocked, isTrue);

    safe.lockSafe();
    expect(container.read(vaultPlusStateProvider).isUnlocked, isFalse);

    for (var i = 0; i < 5; i++) {
      expect(safe.unlockWithPassphrase('wrong'), isFalse);
    }
    expect(container.read(vaultPlusStateProvider).isInCooldown, isTrue);
  });

  testWidgets('PasswordGeneratorScreen generates EFF passphrase via Rust FFI',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: OpenVaultTheme.light(),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const PasswordGeneratorScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('EFF Passphrase'), findsOneWidget);
    expect(find.text('Regenerate'), findsOneWidget);

    await tester.tap(find.text('Random Password'));
    await tester.pump();
    expect(find.text('Length'), findsOneWidget);
  });

  testWidgets('SettingsHubScreen renders all 9 settings sections cleanly in VI',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: OpenVaultTheme.light(),
          locale: const Locale('vi'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const SettingsHubScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.text('Chung & Giao diện'), findsOneWidget);
    expect(find.text('Bảo mật & Sinh trắc học'), findsOneWidget);
    expect(find.text('Bộ Khôi Phục Thống Nhất'), findsOneWidget);
  });

  Future<void> pumpViScreen(
    WidgetTester tester,
    Widget home, {
    ProviderContainer? container,
  }) async {
    final app = MaterialApp(
      theme: OpenVaultTheme.light(),
      locale: const Locale('vi'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
    );
    await tester.pumpWidget(
      container != null
          ? UncontrolledProviderScope(container: container, child: app)
          : ProviderScope(child: app),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
  }

  testWidgets('SplashScreen renders OpenVault emblem and encryption footer',
      (tester) async {
    await pumpViScreen(tester, const SplashScreen());
    expect(find.text('OpenVault'), findsOneWidget);
    expect(find.text('Zero-Knowledge · AES-256'), findsOneWidget);
  });

  testWidgets('OnboardingScreen advances slides and skips to step 5',
      (tester) async {
    await pumpViScreen(tester, const OnboardingScreen());
    expect(find.text('1 / 5'), findsOneWidget);
    expect(find.text('Chào mừng đến với'), findsOneWidget);

    await tester.tap(find.text('Bắt đầu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('2 / 5'), findsOneWidget);
    expect(find.text('Đăng nhập cực nhanh'), findsOneWidget);

    await tester.tap(find.text('Bỏ qua'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('5 / 5'), findsOneWidget);
    expect(find.text('Bảo mật ngay từ thiết kế'), findsOneWidget);
    expect(find.text('Tạo tài khoản mới'), findsOneWidget);
  });

  testWidgets('LoginRegisterScreen toggles custom server and register sheet',
      (tester) async {
    await pumpViScreen(tester, const LoginRegisterScreen());
    expect(find.text('Máy chủ đám mây OpenVault'), findsOneWidget);
    expect(find.text('URL Máy chủ'), findsNothing);

    await tester.tap(find.text('Tùy chỉnh'));
    await tester.pump();
    expect(find.text('URL Máy chủ'), findsOneWidget);

    await tester.tap(find.text('Tạo tài khoản'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Tạo tài khoản mới'), findsOneWidget);
    expect(find.text('Tạo kho mật khẩu'), findsOneWidget);
  });

  testWidgets('UnlockScreen opens and dismisses biometric modal with 0% PIN',
      (tester) async {
    SharedPreferences.setMockInitialValues({'ov_biometric_enabled': true});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(authStateProvider.notifier).setBiometricEnabled(true);

    await pumpViScreen(tester, const UnlockScreen(), container: container);
    expect(find.text('Xin Chào,'), findsOneWidget);
    expect(find.text('Quên mật khẩu?'), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.fingerprint));
    await tester.pump();
    expect(find.text('Vui lòng quét vân tay để tiếp tục'), findsOneWidget);

    await tester.tap(find.text('Dùng mật khẩu'));
    await tester.pump();
    expect(find.text('Vui lòng quét vân tay để tiếp tục'), findsNothing);
  });

  testWidgets('ForgotPasswordRecoveryScreen renders hero and pastes key',
      (tester) async {
    await pumpViScreen(tester, const ForgotPasswordRecoveryScreen());
    expect(find.text('Quên Mật khẩu chính'), findsOneWidget);
    expect(find.text('KHÔI PHỤC TÀI KHOẢN'), findsOneWidget);

    await tester.ensureVisible(find.text('Dán khóa'));
    await tester.tap(find.text('Dán khóa'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      find.text('OVRK-8F3A-92C1-4B7E-D109-6A5F-3E88-7C2B'),
      findsOneWidget,
    );
  });

  testWidgets('VaultBentoScreen shows Bento categories and empty state cleanly',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await pumpViScreen(tester, const VaultBentoScreen(), container: container);
    expect(find.text('Kho Lưu Trữ'), findsOneWidget);
    expect(find.text('Loại mục đã ghim'), findsOneWidget);
    expect(find.text('Tất cả loại mục (16)'), findsOneWidget);

    container.read(vaultStateProvider.notifier).clearVault();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Kho lưu trữ của bạn đang trống'), findsOneWidget);
    expect(find.text('Thêm mục đầu tiên'), findsOneWidget);
  });

  testWidgets('CustomizePinnedKindsScreen edits pinned Bento slots',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await pumpViScreen(
      tester,
      const CustomizePinnedKindsScreen(),
      container: container,
    );
    expect(find.text('Tùy chỉnh mục ghim'), findsOneWidget);
    expect(find.text('4 / 4'), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.remove).first);
    await tester.pump();
    expect(find.text('3 / 4'), findsOneWidget);
  });

  testWidgets('AllItemTypesScreen filters 16 item types cleanly',
      (tester) async {
    await pumpViScreen(tester, const AllItemTypesScreen());
    expect(find.text('Tất cả loại mục'), findsOneWidget);
    expect(find.text('Thẻ thành viên'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'SSH');
    await tester.pump();
    expect(find.text('SSH Key'), findsOneWidget);
    expect(find.text('Thẻ thành viên'), findsNothing);
  });

  testWidgets('VaultTrashScreen restores deleted items and empties trash',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final firstId = container.read(vaultStateProvider).activeItems.first.id;
    container.read(vaultStateProvider.notifier).softDelete(firstId);

    await pumpViScreen(tester, const VaultTrashScreen(), container: container);
    expect(find.text('Đã xóa gần đây'), findsOneWidget);
    expect(find.byIcon(Symbols.restore), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.restore));
    await tester.pump();
    expect(find.text('Không có mục nào đã xóa'), findsOneWidget);
  });

  testWidgets('SyncConflictScreen resolves conflicts by keeping both versions',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).simulateDemoConflict();
    final beforeCount = container.read(vaultStateProvider).activeItems.length;

    await pumpViScreen(tester, const SyncConflictScreen(), container: container);
    expect(find.text('Xung đột đồng bộ'), findsOneWidget);
    expect(find.text('Bản trên thiết bị này'), findsOneWidget);
    expect(find.text('Bản từ Đám mây'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -320));
    await tester.pump();
    await tester.ensureVisible(find.text('Giữ cả hai thành 2 mục riêng'));
    await tester.pump();
    await tester.tap(find.text('Giữ cả hai thành 2 mục riêng'));
    await tester.pump();
    expect(container.read(vaultStateProvider).pendingConflicts, isEmpty);
    expect(
      container.read(vaultStateProvider).activeItems.length,
      beforeCount + 1,
    );
  });

  testWidgets('NewItemPickerSheet renders and filters 16 item kinds',
      (tester) async {
    await pumpViScreen(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showNewItemPickerSheet(context),
              child: const Text('Open Picker'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Picker'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Thêm mục mới'), findsOneWidget);
    expect(find.text('Bạn muốn thêm loại thông tin nào?'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Passport');
    await tester.pump();
    expect(find.text('Hộ chiếu'), findsOneWidget);
    expect(find.text('Thẻ thanh toán'), findsNothing);
  });

  testWidgets('VaultCategoryListScreen renders 3D Payment Card stack & flip',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await pumpViScreen(
      tester,
      const VaultCategoryListScreen(kind: VaultItemKind.paymentCard),
      container: container,
    );
    expect(find.text('Thẻ thanh toán'), findsOneWidget);
    expect(find.text('Số thẻ, hạn dùng & mã CVV'), findsOneWidget);

    final cardName = container
        .read(vaultStateProvider)
        .activeItems
        .firstWhere((i) => i.kind == VaultItemKind.paymentCard)
        .name;
    await tester.tap(find.text(cardName));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('CVV'), findsOneWidget);
    expect(find.text('Chi tiết'), findsOneWidget);
  });

  testWidgets('VaultCategoryListScreen renders 3D Crypto Wallet 12-word seed',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).upsertItem(
          const VaultItem(
            id: 'crypto-ledger-1',
            kind: VaultItemKind.cryptoWallet,
            name: 'Ledger Nano X',
            customFields: [
              VaultCustomField(name: 'network', value: 'Bitcoin · SegWit'),
              VaultCustomField(
                name: 'address',
                value: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh8v2k',
              ),
              VaultCustomField(name: 'symbol', value: 'BTC'),
            ],
          ),
        );

    await pumpViScreen(
      tester,
      const VaultCategoryListScreen(kind: VaultItemKind.cryptoWallet),
      container: container,
    );
    expect(find.text('Ví tiền điện tử'), findsOneWidget);
    expect(find.text('Ledger Nano X'), findsOneWidget);

    await tester.tap(find.text('Ledger Nano X'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Ledger Nano X · Cụm từ khôi phục'), findsOneWidget);
    expect(find.text('1. •••••'), findsOneWidget);
  });

  testWidgets('VaultCategoryListScreen renders Passport list and renewal hint',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).upsertItem(
          const VaultItem(
            id: 'passport-vn-1',
            kind: VaultItemKind.passport,
            name: 'Hộ chiếu Việt Nam',
            customFields: [
              VaultCustomField(
                name: 'passport_number',
                value: 'C01849203',
                type: 1,
              ),
            ],
          ),
        );

    await pumpViScreen(
      tester,
      const VaultCategoryListScreen(kind: VaultItemKind.passport),
      container: container,
    );
    expect(find.text('Hồ sơ đang lưu'), findsOneWidget);
    expect(find.text('Hộ chiếu Việt Nam'), findsOneWidget);
    expect(find.text('Còn hạn'), findsOneWidget);
    expect(
      find.text(
        'Nhắc gia hạn tự động trước 6 tháng khi hộ chiếu sắp hết hiệu lực.',
      ),
      findsOneWidget,
    );
  });
}
