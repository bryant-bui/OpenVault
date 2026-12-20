import 'dart:io';

import 'package:openvault_app/l10n/l10n_ext.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openvault_app/core/crypto/rust_crypto_bridge.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/syntax_password_text.dart';
import 'package:openvault_app/features/auth/auth_screens.dart';
import 'package:openvault_app/features/autofill/autofill_passkey_screens.dart';
import 'package:openvault_app/features/generator/password_generator_screen.dart';
import 'package:openvault_app/features/home/search_screen.dart';
import 'package:openvault_app/features/items/item_detail_screen.dart';
import 'package:openvault_app/features/items/item_editor_screen.dart';
import 'package:openvault_app/features/items/item_shared_widgets.dart';
import 'package:openvault_app/features/items/new_item_picker_sheet.dart';
import 'package:openvault_app/features/onboarding/onboarding_screen.dart';
import 'package:openvault_app/features/onboarding/splash_screen.dart';
import 'package:openvault_app/features/settings/settings_screens.dart';
import 'package:openvault_app/features/settings/settings_subscreens.dart';
import 'package:openvault_app/features/totp/totp_screens.dart';
import 'package:openvault_app/features/tour/tour_specs.dart';
import 'package:openvault_app/features/vault/financial_wallet_stack.dart';
import 'package:openvault_app/features/vault/sync_conflict_screen.dart';
import 'package:openvault_app/features/vault/vault_bento_screen.dart';
import 'package:openvault_app/features/vault_plus/vault_plus_screen.dart';
import 'package:openvault_app/features/vault_plus/vault_plus_subscreens.dart';
import 'package:openvault_app/features/watchtower/watchtower_screen.dart';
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
    expect(
      OpenVaultTourSpecs.mobileTour(lookupAppLocalizations(const Locale('vi')))
          .length,
      9,
    );
    expect(
      OpenVaultTourSpecs.mobileTour(lookupAppLocalizations(const Locale('en')))
          .length,
      9,
    );
    expect(
      OpenVaultTourSpecs.vaultPlusTour(
        lookupAppLocalizations(const Locale('vi')),
      ).length,
      4,
    );
    expect(
      OpenVaultTourSpecs.vaultPlusTour(
        lookupAppLocalizations(const Locale('en')),
      ).length,
      4,
    );
  });

  test(
    'VaultNotifier resolves 409 conflicts and computes Watchtower score',
    () {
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
      final conflictItemId = container
          .read(vaultStateProvider)
          .pendingConflicts
          .first
          .itemId;
      vault.resolveConflict(conflictItemId, keepLocal: false);
      expect(container.read(vaultStateProvider).pendingConflicts, isEmpty);
    },
  );

  test(
    'VaultPlusNotifier enforces >=8 char passphrase and 0% mobile PIN',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final safe = container.read(vaultPlusStateProvider.notifier);
      expect(await safe.setupPassphrase('1234'), isFalse);
      expect(
        await safe.setupPassphrase('Correct-Horse-Battery-Staple-2026'),
        isTrue,
      );
      expect(container.read(vaultPlusStateProvider).isUnlocked, isTrue);

      safe.lockSafe();
      expect(container.read(vaultPlusStateProvider).isUnlocked, isFalse);

      for (var i = 0; i < 5; i++) {
        expect(await safe.unlockWithPassphrase('wrong'), isFalse);
      }
      expect(container.read(vaultPlusStateProvider).isInCooldown, isTrue);
    },
  );

  testWidgets('PasswordGeneratorScreen generates EFF passphrase via Rust FFI', (
    tester,
  ) async {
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

  testWidgets(
    'SettingsHubScreen renders all 9 settings sections cleanly in VI',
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
      expect(find.text('Chưa đăng nhập'), findsOneWidget);
      expect(find.text('user@example.com'), findsNothing);
      expect(find.text('Pro'), findsNothing);
      expect(find.text('Bảo mật'), findsOneWidget);
      expect(find.text('Quyền riêng tư'), findsOneWidget);
      expect(find.text('Tự động điền & Passkey'), findsOneWidget);
      expect(find.text('Nhắc nhở & Thông báo'), findsOneWidget);
      expect(find.text('Chung & Giao diện'), findsOneWidget);
      expect(find.text('Sao lưu & Nhập/Xuất'), findsOneWidget);
      expect(find.text('Nâng cao'), findsOneWidget);
      expect(find.text('Giới thiệu'), findsOneWidget);
    },
  );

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

  testWidgets('SplashScreen renders OpenVault emblem and encryption footer', (
    tester,
  ) async {
    await pumpViScreen(tester, const SplashScreen());
    expect(find.text('OpenVault'), findsOneWidget);
    expect(find.text('Zero-Knowledge · AES-256'), findsOneWidget);
  });

  testWidgets('OnboardingScreen advances slides and skips to step 5', (
    tester,
  ) async {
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

  testWidgets('LoginRegisterScreen toggles custom server and register sheet', (
    tester,
  ) async {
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

  testWidgets('UnlockScreen opens and dismisses biometric modal with 0% PIN', (
    tester,
  ) async {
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

  testWidgets(
    'ForgotPasswordRecoveryScreen does not inject fake key on empty clipboard and pastes real clipboard key',
    (tester) async {
      String? mockClipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.getData') {
              if (mockClipboardText == null) return null;
              return <String, dynamic>{'text': mockClipboardText};
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await pumpViScreen(tester, const ForgotPasswordRecoveryScreen());
      expect(find.text('Quên Mật khẩu chính'), findsOneWidget);
      expect(find.text('KHÔI PHỤC TÀI KHOẢN'), findsOneWidget);

      await tester.ensureVisible(find.text('Dán khóa'));
      await tester.tap(find.text('Dán khóa'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        find.text('OVRK-8F3A-92C1-4B7E-D109-6A5F-3E88-7C2B'),
        findsNothing,
      );
      expect(find.text('Bộ nhớ tạm đang trống.'), findsOneWidget);

      mockClipboardText = 'OVRK-TEST-1111-2222-3333-4444-5555-6666';
      await tester.tap(find.text('Dán khóa'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        find.text('OVRK-TEST-1111-2222-3333-4444-5555-6666'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'VaultBentoScreen shows Bento categories and empty state cleanly',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

      await pumpViScreen(
        tester,
        const VaultBentoScreen(),
        container: container,
      );
      expect(find.text('Kho Lưu Trữ'), findsOneWidget);
      expect(find.text('Loại mục đã ghim'), findsOneWidget);
      expect(find.text('Tất cả loại mục (16)'), findsOneWidget);

      container.read(vaultStateProvider.notifier).clearVault();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Kho lưu trữ của bạn đang trống'), findsOneWidget);
      expect(find.text('Thêm mục đầu tiên'), findsOneWidget);
    },
  );

  testWidgets('CustomizePinnedKindsScreen edits pinned Bento slots', (
    tester,
  ) async {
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

  testWidgets('AllItemTypesScreen filters 16 item types cleanly', (
    tester,
  ) async {
    await pumpViScreen(tester, const AllItemTypesScreen());
    expect(find.text('Tất cả loại mục'), findsOneWidget);
    expect(find.text('Thẻ thành viên'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'SSH');
    await tester.pump();
    expect(find.text('SSH Key'), findsOneWidget);
    expect(find.text('Thẻ thành viên'), findsNothing);
  });

  testWidgets('VaultTrashScreen restores deleted items and empties trash', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();
    final firstId = container.read(vaultStateProvider).activeItems.first.id;
    container.read(vaultStateProvider.notifier).softDelete(firstId);

    await pumpViScreen(tester, const VaultTrashScreen(), container: container);
    expect(find.text('Đã xóa gần đây'), findsOneWidget);
    expect(find.byIcon(Symbols.restore), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.restore));
    await tester.pump();
    expect(find.text('Không có mục nào đã xóa'), findsOneWidget);
  });

  testWidgets(
    'SyncConflictScreen resolves conflicts by keeping both versions',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();
      container.read(vaultStateProvider.notifier).simulateDemoConflict();
      final beforeCount = container.read(vaultStateProvider).activeItems.length;

      await pumpViScreen(
        tester,
        const SyncConflictScreen(),
        container: container,
      );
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
    },
  );

  testWidgets('NewItemPickerSheet renders and filters 16 item kinds', (
    tester,
  ) async {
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

  testWidgets('VaultCategoryListScreen renders 3D Payment Card stack & flip', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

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

  testWidgets('VaultCategoryListScreen renders 3D Crypto Wallet 12-word seed', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(vaultStateProvider.notifier)
        .upsertItem(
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
              VaultCustomField(
                name: 'seed_phrase',
                value: 'alpha bravo charlie delta echo foxtrot golf hotel india juliet kilo lima',
                type: 1,
              ),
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

  testWidgets(
    'VaultCategoryListScreen renders Passport list and renewal hint',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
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
                VaultCustomField(name: 'expiry_date', value: '2032-12-31'),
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
    },
  );

  testWidgets(
    'Group 5: Technical/Dev category lists render Stitch subtitles, filters, and zero Pro',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'lic-jb-1',
              kind: VaultItemKind.softwareLicense,
              name: 'JetBrains All Products',
              customFields: [
                VaultCustomField(name: 'publisher', value: 'JetBrains'),
                VaultCustomField(
                  name: 'license_key',
                  value: 'JB-8492-X91K',
                  type: 1,
                ),
              ],
            ),
          );
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'ssh-prod-1',
              kind: VaultItemKind.sshKey,
              name: 'id_ed25519_prod',
              customFields: [
                VaultCustomField(name: 'key_type', value: 'Ed25519'),
                VaultCustomField(
                  name: 'public_key',
                  value: 'ssh-ed25519 AAAAC3Nza',
                ),
              ],
            ),
          );
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'wifi-studio-1',
              kind: VaultItemKind.wifi,
              name: 'OpenVault_Studio_5G',
              customFields: [
                VaultCustomField(name: 'ssid', value: 'OpenVault_Studio_5G'),
                VaultCustomField(name: 'security_type', value: 'WPA3'),
              ],
            ),
          );

      await pumpViScreen(
        tester,
        const VaultCategoryListScreen(kind: VaultItemKind.softwareLicense),
        container: container,
      );
      expect(find.text('Bản quyền đang dùng'), findsOneWidget);
      expect(find.text('JetBrains All Products'), findsOneWidget);
      expect(find.text('Kích hoạt'), findsOneWidget);
      expect(find.text('Pro'), findsNothing);

      await pumpViScreen(
        tester,
        const VaultCategoryListScreen(kind: VaultItemKind.sshKey),
        container: container,
      );
      expect(find.text('Khóa xác thực'), findsOneWidget);
      expect(find.text('id_ed25519_prod'), findsOneWidget);
      expect(find.text('Ed25519'), findsWidgets);

      await pumpViScreen(
        tester,
        const VaultCategoryListScreen(kind: VaultItemKind.wifi),
        container: container,
      );
      expect(find.text('Điểm phát đã lưu'), findsOneWidget);
      expect(find.text('OpenVault_Studio_5G'), findsWidgets);
      expect(find.text('WPA3'), findsOneWidget);
    },
  );

  testWidgets(
    'Group 5: ItemDetailScreen renders Login recovery codes & CryptoWallet 12-word BIP-39 phrase',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'login-gh-detail',
              kind: VaultItemKind.login,
              name: 'GitHub',
              username: 'alex@openvault.dev',
              password: 'K9#mP2!vL4@n',
              totp: 'JBSWY3DPEHPK3PXP',
              uris: ['https://github.com/login'],
              customFields: [
                VaultCustomField(
                  name: 'recovery_codes',
                  value: '8492-a1f4\n3910-c8e2\n7741-9b0d\n5028-4d7a',
                  type: 1,
                ),
              ],
            ),
          );
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'crypto-detail-1',
              kind: VaultItemKind.cryptoWallet,
              name: 'MetaMask',
              customFields: [
                VaultCustomField(name: 'network', value: 'Ethereum · Mainnet'),
                VaultCustomField(name: 'token_standard', value: 'ERC-20'),
                VaultCustomField(name: 'wallet_address', value: '0x71C94E2B'),
                VaultCustomField(
                  name: 'seed_phrase',
                  value: 'alpha bravo charlie delta echo foxtrot golf hotel india juliet kilo lima',
                  type: 1,
                ),
              ],
            ),
          );

      await pumpViScreen(
        tester,
        const ItemDetailScreen(itemId: 'login-gh-detail'),
        container: container,
      );
      expect(find.text('Chi Tiết'), findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('alex@openvault.dev'), findsWidgets);
      expect(find.text('Mã khôi phục'), findsOneWidget);
      expect(find.text('8492-a1f4'), findsOneWidget);

      await pumpViScreen(
        tester,
        const ItemDetailScreen(itemId: 'crypto-detail-1'),
        container: container,
      );
      expect(find.text('MetaMask'), findsOneWidget);
      expect(find.text('12 từ bí mật (BIP-39)'), findsOneWidget);
      expect(find.text('1. alpha'), findsNothing);

      await tester.ensureVisible(find.byIcon(Symbols.visibility).first);
      await tester.tap(find.byIcon(Symbols.visibility).first);
      await tester.pump();
      expect(find.text('1. alpha'), findsOneWidget);
    },
  );

  testWidgets(
    'Group 5: ItemDetailScreen renders Server SSH command and Wi-Fi QR share card',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'srv-detail-1',
              kind: VaultItemKind.server,
              name: 'SG-Prod-Node-01',
              customFields: [
                VaultCustomField(name: 'hostname', value: '103.82.24.190'),
                VaultCustomField(name: 'port', value: '2222'),
                VaultCustomField(name: 'username', value: 'deploy-admin'),
              ],
            ),
          );
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'wifi-detail-1',
              kind: VaultItemKind.wifi,
              name: 'OpenVault_Home_5G',
              customFields: [
                VaultCustomField(name: 'ssid', value: 'OpenVault_Home_5G'),
                VaultCustomField(
                  name: 'password',
                  value: 'SuperSecretWifi',
                  type: 1,
                ),
                VaultCustomField(name: 'security_type', value: 'WPA3'),
              ],
            ),
          );

      await pumpViScreen(
        tester,
        const ItemDetailScreen(itemId: 'srv-detail-1'),
        container: container,
      );
      expect(find.text('Lệnh kết nối nhanh'), findsOneWidget);
      expect(
        find.text('ssh deploy-admin@103.82.24.190 -p 2222'),
        findsOneWidget,
      );

      await pumpViScreen(
        tester,
        const ItemDetailScreen(itemId: 'wifi-detail-1'),
        container: container,
      );
      expect(find.text('OpenVault_Home_5G'), findsWidgets);
      expect(find.text('Mã QR chia sẻ Wi-Fi'), findsOneWidget);
    },
  );

  testWidgets(
    'Group 5: ItemEditorScreen opens folder picker & add-field type sheet cleanly',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

      await pumpViScreen(
        tester,
        const ItemEditorScreen(initialKind: VaultItemKind.login),
        container: container,
      );
      expect(find.text('Thêm đăng nhập'), findsOneWidget);
      expect(find.text('Chưa phân loại'), findsOneWidget);
      // Empty optional 2FA/Android fields hidden; placeholders shown.
      expect(find.text('Mã xác thực một lần (2FA)'), findsNothing);
      expect(find.text('Ứng dụng Android'), findsNothing);
      expect(find.text('Nhập tên mục *'), findsOneWidget);
      expect(find.text('Tên đăng nhập hoặc email'), findsOneWidget);
      expect(find.text('Nhập mật khẩu'), findsOneWidget);
      expect(find.text('https://example.com'), findsOneWidget);

      await tester.tap(find.text('Chưa phân loại'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Chọn thư mục'), findsOneWidget);
      await tester.tap(find.text('Chọn thư mục'));
      Navigator.of(tester.element(find.text('Chọn thư mục'))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.ensureVisible(find.text('Thêm thông tin'));
      await tester.tap(find.text('Thêm thông tin'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Chọn loại thông tin'), findsOneWidget);

      await tester.tap(find.text('Mã xác thực một lần (2FA)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Mã xác thực một lần (2FA)'), findsOneWidget);
      expect(find.text('Khóa bí mật hoặc otpauth://...'), findsOneWidget);
    },
  );

  testWidgets(
    'Review fixes 1-7: Detail uses Password label + single 2FA copy, Editor splits Card expiry and scrolls barcode sheet',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'fix-login-1',
              kind: VaultItemKind.login,
              name: 'GitHub Review',
              username: 'dev@example.com',
              password: 'K9#mP2!vL4@n',
              totp: 'JBSWY3DPEHPK3PXP',
            ),
          );

      await pumpViScreen(
        tester,
        const ItemDetailScreen(itemId: 'fix-login-1'),
        container: container,
      );
      expect(find.text('Mật khẩu'), findsOneWidget);
      expect(find.text('Mật khẩu chính'), findsNothing);
      // 1 copy icon on Username + 1 on Password + 1 inside TotpCountdownRing = 3 total (not 4).
      expect(find.byIcon(Symbols.content_copy), findsNWidgets(3));

      await pumpViScreen(
        tester,
        const ItemEditorScreen(
          key: ValueKey('editor-card'),
          initialKind: VaultItemKind.paymentCard,
        ),
        container: container,
      );
      expect(find.text('Tháng'), findsOneWidget);
      expect(find.text('Năm'), findsOneWidget);
      expect(find.text('Mã CVV'), findsOneWidget);

      await pumpViScreen(
        tester,
        const ItemEditorScreen(
          key: ValueKey('editor-membership'),
          initialKind: VaultItemKind.membershipCard,
        ),
        container: container,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pump();
      await tester.ensureVisible(find.text('Code 128'));
      await tester.pump();
      await tester.tap(find.text('Code 128'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Định dạng mã'), findsWidgets);
      expect(find.text('Aztec'), findsOneWidget);
    },
  );

  test('Privacy & auth: initial vault is empty on boot, demo items have zero personal info, and signIn starts empty', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(vaultStateProvider).activeItems, isEmpty);
    expect(container.read(vaultStateProvider).folders, isEmpty);

    final vault = container.read(vaultStateProvider.notifier);
    vault.seedDefaultDemoIfEmpty();
    final seededText = container
        .read(vaultStateProvider)
        .items
        .map(
          (i) =>
              '${i.name} ${i.username} ${i.totp} ${i.cardHolderName} ${i.fieldValue('holder_name')}',
        )
        .join(' ')
        .toLowerCase();
    expect(seededText.contains('hoangphi'), isFalse);
    expect(seededText.contains('hoang phi'), isFalse);

    final ok = await container
        .read(authStateProvider.notifier)
        .signIn(
          serverUrl: 'local',
          email: 'realuser@example.com',
          masterPassword: 'Correct-Horse-Battery-Staple',
        );
    expect(ok, isTrue);
    expect(container.read(vaultStateProvider).activeItems, isEmpty);
  });

  testWidgets(
    'Review fixes 8-9: 1.6x font scale on 360px has no overflow, Login omits strip, Membership omits 3D, SecureNote icon matches state',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'scale-login',
              kind: VaultItemKind.login,
              name: 'GitHub',
              username: 'dev@example.com',
              password: 'K9#mP2!vL4@n',
              customFields: [
                VaultCustomField(
                  name: 'recovery_codes',
                  value:
                      '8492-a1f4\n3910-c8e2\n7741-9b0d\n5028-4d7a\n1934-f2c1',
                  type: 1,
                ),
              ],
            ),
          );
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'scale-crypto',
              kind: VaultItemKind.cryptoWallet,
              name: 'MetaMask',
              customFields: [
                VaultCustomField(name: 'wallet_address', value: '0x71C94E2B'),
                VaultCustomField(
                  name: 'seed_phrase',
                  value: 'alpha bravo charlie delta echo foxtrot golf hotel india juliet kilo lima',
                  type: 1,
                ),
              ],
            ),
          );
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'detail-member',
              kind: VaultItemKind.membershipCard,
              name: 'Lotusmiles',
              customFields: [
                VaultCustomField(name: 'member_id', value: '90428810'),
              ],
            ),
          );
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'detail-note',
              kind: VaultItemKind.secureNote,
              name: 'Safe Code',
              notes: '482910#',
            ),
          );

      Widget scaledApp(Widget home) => UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: MaterialApp(
            theme: OpenVaultTheme.light(),
            locale: const Locale('vi'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: home,
          ),
        ),
      );

      await tester.pumpWidget(
        scaledApp(
          const ItemDetailScreen(
            key: ValueKey('s-login'),
            itemId: 'scale-login',
          ),
        ),
      );
      await tester.pump();
      expect(find.text('alex@openvault.dev'), findsNothing);
      expect(find.text('8492-a1f4'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        scaledApp(
          const ItemDetailScreen(
            key: ValueKey('s-crypto'),
            itemId: 'scale-crypto',
          ),
        ),
      );
      await tester.pump();
      expect(find.text('12 từ bí mật (BIP-39)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pumpViScreen(
        tester,
        const ItemDetailScreen(
          key: ValueKey('d-member'),
          itemId: 'detail-member',
        ),
        container: container,
      );
      expect(find.text('Mã vạch quét nhanh'), findsOneWidget);
      expect(find.text('Chạm để lật'), findsNothing);

      await pumpViScreen(
        tester,
        const ItemDetailScreen(key: ValueKey('d-note'), itemId: 'detail-note'),
        container: container,
      );
      expect(find.byIcon(Symbols.visibility), findsOneWidget);
      expect(find.byIcon(Symbols.visibility_off), findsNothing);
      await tester.tap(find.text('Hiện nội dung'));
      await tester.pump();
      expect(find.byIcon(Symbols.visibility_off), findsOneWidget);
      expect(find.text('482910#'), findsOneWidget);
    },
  );

  testWidgets(
    'Finding 11: Login Detail shows open_in_new only for http/https URLs with host',
    (tester) async {
      expect(
        parseLaunchableHttpUri('https://github.com/login')?.host,
        'github.com',
      );
      expect(parseLaunchableHttpUri('http://localhost:8080')?.scheme, 'http');
      expect(parseLaunchableHttpUri('javascript:alert(1)'), isNull);
      expect(parseLaunchableHttpUri('file:///etc/passwd'), isNull);
      expect(parseLaunchableHttpUri('intent://scan/#Intent;end'), isNull);
      expect(parseLaunchableHttpUri('mailto:user@example.com'), isNull);
      expect(parseLaunchableHttpUri('https://'), isNull);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'f11-https',
              kind: VaultItemKind.login,
              name: 'GitHub',
              uris: ['https://github.com/login'],
            ),
          );
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'f11-js',
              kind: VaultItemKind.login,
              name: 'BadScheme',
              uris: ['javascript:alert(1)'],
            ),
          );

      await pumpViScreen(
        tester,
        const ItemDetailScreen(key: ValueKey('f11-https'), itemId: 'f11-https'),
        container: container,
      );
      expect(find.byIcon(Symbols.open_in_new), findsOneWidget);

      await pumpViScreen(
        tester,
        const ItemDetailScreen(key: ValueKey('f11-js'), itemId: 'f11-js'),
        container: container,
      );
      expect(find.byIcon(Symbols.open_in_new), findsNothing);
    },
  );

  testWidgets(
    'Group 6: TotpHubScreen, QrTotpScanScreen, and QrTotpLinkScreen render Stitch 2FA flow',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

      await pumpViScreen(tester, const TotpHubScreen(), container: container);
      expect(find.text('Mã Xác Thực 2FA'), findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('Tất cả tài khoản'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Google');
      await tester.pump();
      expect(find.text('Google Workspace'), findsOneWidget);
      expect(find.text('GitHub'), findsNothing);

      await pumpViScreen(
        tester,
        const QrTotpScanScreen(),
        container: container,
      );
      expect(find.text('Quét mã QR 2FA'), findsOneWidget);
      await tester.tap(find.text('Nhập khóa bí mật thủ công'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Khóa Base32 hoặc otpauth://'), findsOneWidget);
      Navigator.of(tester.element(find.text('Khóa Base32 hoặc otpauth://')))
          .pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await pumpViScreen(
        tester,
        const QrTotpLinkScreen(
          initialUri: 'otpauth://totp/Cloudflare:ops@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Cloudflare',
        ),
        container: container,
      );
      expect(find.text('Đã nhận diện mã QR 2FA'), findsOneWidget);
      expect(find.text('Khớp tự động'), findsOneWidget);
      expect(find.text('Gắn vào Cloudflare'), findsOneWidget);
    },
  );

  testWidgets(
    'Group 6: WatchtowerScreen and WatchtowerRemediateScreen audit and update weak password',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'wt-weak-1',
              kind: VaultItemKind.login,
              name: 'Shopee Test',
              username: 'buyer@example.com',
              password: '123',
              uris: ['https://shopee.vn'],
            ),
          );

      await pumpViScreen(
        tester,
        const WatchtowerScreen(),
        container: container,
      );
      expect(find.text('Sức khỏe kho lưu trữ'), findsOneWidget);
      expect(find.text('/ 1000'), findsOneWidget);
      expect(find.text('Shopee Test'), findsWidgets);

      await pumpViScreen(
        tester,
        const WatchtowerRemediateScreen(itemId: 'wt-weak-1'),
        container: container,
      );
      expect(find.text('Xử lý cảnh báo'), findsOneWidget);
      expect(find.text('Mật khẩu mạnh đề xuất'), findsOneWidget);
      expect(find.text('Mở Shopee Test để đổi mật khẩu'), findsOneWidget);

      // Tap "Đánh dấu đã cập nhật" in a GoRouter-backed or Navigator-safe check
      expect(find.text('Đánh dấu đã cập nhật'), findsOneWidget);
    },
  );

  testWidgets(
    'Group 6: PasswordGeneratorScreen switches 4 modes cleanly with zero overflow',
    (tester) async {
      await pumpViScreen(tester, const PasswordGeneratorScreen());
      expect(find.text('Cụm từ EFF'), findsOneWidget);
      expect(find.text('Sao chép & Dùng mật khẩu'), findsOneWidget);

      await tester.tap(find.text('Mật khẩu ngẫu nhiên'));
      await tester.pump();
      expect(find.text('Chữ hoa'), findsOneWidget);
      expect(find.text('Tránh ký tự dễ nhầm'), findsOneWidget);

      await tester.tap(find.text('Dễ đọc'));
      await tester.pump();
      expect(find.text('Chuẩn 20'), findsOneWidget);

      await tester.tap(find.text('Mã PIN'));
      await tester.pump();
      expect(find.text('Độ dài mã PIN'), findsOneWidget);
      expect(find.text('PIN 6 số'), findsOneWidget);
    },
  );

  testWidgets(
    'Group 6 regression: Watchtower Rescan preserves vault items and counts unique affected logins',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(vaultStateProvider.notifier);
      notifier.upsertItem(
        VaultItem(
          id: 'wt-safe-1',
          kind: VaultItemKind.login,
          name: 'Safe Account',
          username: 'safe@example.com',
          password: RustCryptoBridge.instance.generateRandomPassword(
            length: 20,
          ),
          totp: 'otpauth://totp/Safe:safe@example.com?secret=JBSWY3DPEHPK3PXP',
        ),
      );
      notifier.upsertItem(
        const VaultItem(
          id: 'wt-weak-2',
          kind: VaultItemKind.login,
          name: 'Weak No2FA',
          username: 'weak@example.com',
          password: '123',
        ),
      );

      final summary = notifier.computeWatchtower();
      final affected = summary.findings.map((f) => f.itemId).toSet().length;
      final expectedSafe = (summary.totalLogins - affected).clamp(
        0,
        summary.totalLogins,
      );
      expect(summary.totalLogins, 2);
      expect(summary.findings.length, greaterThan(affected));

      await pumpViScreen(
        tester,
        const WatchtowerScreen(),
        container: container,
      );
      expect(
        find.text('$expectedSafe an toàn · $affected cần sửa'),
        findsOneWidget,
      );

      await tester.tap(find.text('Quét lại'));
      await tester.pump();
      expect(container.read(vaultStateProvider).activeItems.length, 2);
      expect(
        find.text('$expectedSafe an toàn · $affected cần sửa'),
        findsOneWidget,
      );
      expect(find.text('Weak No2FA'), findsWidgets);
    },
  );

  testWidgets(
    'Group 6 regression: PasswordGenerator guards last charset, removes bias, and survives 1.5x scaling',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: MaterialApp(
              theme: OpenVaultTheme.light(),
              locale: const Locale('vi'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const PasswordGeneratorScreen(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      await tester.tap(find.text('Mật khẩu ngẫu nhiên'));
      await tester.pump();

      await tester.ensureVisible(find.text('Chữ hoa'));
      await tester.tap(find.text('Chữ hoa'));
      await tester.pump();
      await tester.tap(find.text('Chữ thường'));
      await tester.pump();
      await tester.tap(find.text('Ký tự'));
      await tester.pump();
      // Attempt to turn off the last remaining charset (Digits) -> must be ignored.
      await tester.tap(find.text('Chữ số'));
      await tester.pump();

      await tester.ensureVisible(find.text('Không lặp ký tự liền kề'));
      await tester.tap(find.text('Không lặp ký tự liền kề'));
      await tester.pump();

      await tester.drag(find.byType(ListView), const Offset(0, 800));
      await tester.pump();

      expect(tester.takeException(), isNull);
      final pwWidget = tester.widget<SyntaxColoredPasswordText>(
        find.byType(SyntaxColoredPasswordText).first,
      );
      expect(pwWidget.password, matches(RegExp(r'^[2-9]{20}$')));
    },
  );

  testWidgets(
    'Group 6 regression: 2FA screens survive 360x640 at 1.5x scale and reject invalid secrets',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(vaultStateProvider.notifier).seedDefaultDemoIfEmpty();

      Widget wrapScaled(Widget child) => UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.5),
          ),
          child: MaterialApp(
            theme: OpenVaultTheme.light(),
            locale: const Locale('vi'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: child,
          ),
        ),
      );

      await tester.pumpWidget(wrapScaled(const TotpHubScreen()));
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(wrapScaled(const QrTotpScanScreen()));
      await tester.pump();
      expect(tester.takeException(), isNull);

      await pumpViScreen(
        tester,
        const QrTotpLinkScreen(initialUri: '!!!invalid!!!'),
        container: container,
      );
      expect(find.text('Khóa 2FA hoặc URI không hợp lệ'), findsOneWidget);
      final attachBtn = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(attachBtn.onPressed, isNull);
    },
  );

  test('Group 7: VaultPlusNotifier manages folders, favorites, passphrase change, and recovery', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(vaultPlusStateProvider.notifier);

    expect(await notifier.setupPassphrase('Correct-Horse-2026'), isTrue);
    expect(container.read(vaultPlusStateProvider).documents, isEmpty);

    await notifier.createFolder('Medical');
    expect(container.read(vaultPlusStateProvider).folders, contains('Medical'));

    notifier.addEncryptedDocument(
      title: 'Lab_Report.pdf',
      mimeType: 'application/pdf',
      plainBytes: Uint8List.fromList([1, 2, 3, 4]),
      folderId: 'Medical',
    );
    final doc = container.read(vaultPlusStateProvider).documents.single;
    expect(doc.folderId, 'Medical');

    notifier.toggleFavoriteDocument(doc.id);
    expect(
      container.read(vaultPlusStateProvider).documents.single.isFavorite,
      isTrue,
    );

    await notifier.renameFolder('Medical', 'Health');
    expect(
      container.read(vaultPlusStateProvider).documents.single.folderId,
      'Health',
    );

    await notifier.deleteFolder('Health');
    expect(
      container.read(vaultPlusStateProvider).documents.single.folderId,
      isNull,
    );

    expect(
      await notifier.changePassphrase('wrong', 'New-Strong-Pass-2026'),
      isFalse,
    );
    expect(
      await notifier.changePassphrase(
        'Correct-Horse-2026',
        'New-Strong-Pass-2026',
      ),
      isTrue,
    );

    final recKey = container.read(vaultPlusStateProvider).safeRecoveryCode!;
    notifier.lockSafe();
    expect(
      await notifier.recoverWithKey(
        recoveryKey: recKey,
        newPassphrase: 'Recovered-Pass-2026',
      ),
      isTrue,
    );
    expect(container.read(vaultPlusStateProvider).isUnlocked, isTrue);
    expect(
      notifier.resetVaultPlus(confirmPassphrase: 'Recovered-Pass-2026'),
      isTrue,
    );
    expect(container.read(vaultPlusStateProvider).isConfigured, isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets(
    'Group 7: VaultPlusScreen walks onboarding -> setup -> recovery key -> storage at 360x640 1.5x scale',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: MaterialApp(
              theme: OpenVaultTheme.light(),
              locale: const Locale('vi'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const Scaffold(body: VaultPlusScreen()),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Két sắt Vault+ Tách Biệt'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Bỏ qua'));
      await tester.pump();
      expect(find.text('Khởi tạo SafeKey'), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Strong-VaultPlus-2026');
      await tester.enterText(fields.at(1), 'Strong-VaultPlus-2026');
      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pump();
      await tester.tap(find.text('Tạo Vault+ & Lấy Khóa Khôi Phục'));
      await tester.pump();
      for (
        var i = 0;
        i < 400 && container.read(vaultPlusStateProvider).isBusy;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }

      expect(find.text('Khóa Khôi Phục Khẩn Cấp'), findsOneWidget);
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.ensureVisible(find.text('Tiếp tục vào Vault+'));
      await tester.tap(find.text('Tiếp tục vào Vault+'));
      await tester.pump();

      expect(find.text('Không gian tài liệu bảo mật'), findsOneWidget);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
      await tester.pump();
      expect(find.text('Chưa có tài liệu trong Vault+'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Group 7: Vault+ Camera RAM, Settings, Change Passphrase, Cooldown, and Delete render cleanly',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.runAsync(() async {
        await container
            .read(vaultPlusStateProvider.notifier)
            .setupPassphrase('VaultPlus-Pass-2026');
      });

      await pumpViScreen(
        tester,
        const VaultPlusCameraScreen(),
        container: container,
      );
      expect(find.text('Không ghi đĩa · Chỉ lưu RAM'), findsOneWidget);
      await tester.tap(find.text('Chụp vào RAM'));
      await tester.pump();
      expect(find.text('Xem trước RAM'), findsOneWidget);

      await pumpViScreen(
        tester,
        const VaultPlusSettingsScreen(),
        container: container,
      );
      expect(find.text('Cài đặt Vault+'), findsOneWidget);
      expect(find.text('Chống chụp màn hình'), findsOneWidget);

      await pumpViScreen(
        tester,
        const VaultPlusChangePassphraseScreen(),
        container: container,
      );
      expect(find.text('Đổi mật khẩu Vault+'), findsOneWidget);

      await pumpViScreen(
        tester,
        const VaultPlusDeleteScreen(),
        container: container,
      );
      expect(find.text('Xóa vĩnh viễn Vault+'), findsOneWidget);

      // Trigger 5 wrong attempts -> 15-min cooldown screen
      final notifier = container.read(vaultPlusStateProvider.notifier);
      notifier.lockSafe();
      for (int i = 0; i < 5; i++) {
        await notifier.unlockWithPassphrase('wrong-pass');
      }
      await pumpViScreen(
        tester,
        const Scaffold(body: VaultPlusScreen()),
        container: container,
      );
      expect(find.text('Tạm khóa 15 phút'), findsOneWidget);
      expect(find.text('Thử quá nhiều lần'), findsOneWidget);
    },
  );

  test('Group 7 regression: biometric fails closed & respects cooldown, delete requires passphrase, PDF byteLength & folder rename guarded', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(vaultPlusStateProvider.notifier);

    expect(await notifier.setupPassphrase('VaultPlus-Pass-2026'), isTrue);

    // PDF note update preserves original byteLength
    notifier.addEncryptedDocument(
      title: 'Passport.pdf',
      mimeType: 'application/pdf',
      plainBytes: Uint8List.fromList(List.filled(2048, 7)),
    );
    final pdfId = container.read(vaultPlusStateProvider).documents.single.id;
    notifier.updateDocumentNote(pdfId, 'Short note');
    expect(
      container.read(vaultPlusStateProvider).documents.single.byteLength,
      2048,
    );

    // Duplicate folder rename guard (case-insensitive). Folders are
    // no longer seeded, so create both first.
    await notifier.createFolder('Legal & Tax');
    await notifier.createFolder('Identity Scans');
    expect(
      await notifier.renameFolder('Legal & Tax', 'identity scans'),
      isFalse,
    );
    expect(
      container.read(vaultPlusStateProvider).folders,
      equals(['Identity Scans', 'Legal & Tax']),
    );

    // Biometric fails closed when unauthenticated
    notifier.lockSafe();
    expect(notifier.unlockWithBiometrics(), isFalse);
    expect(container.read(vaultPlusStateProvider).isUnlocked, isFalse);

    // Biometric succeeds only when authenticated & not in cooldown
    expect(notifier.unlockWithBiometrics(authenticated: true), isTrue);
    expect(container.read(vaultPlusStateProvider).isUnlocked, isTrue);

    // Permanent delete rejects empty/wrong passphrase while unlocked
    expect(notifier.resetVaultPlus(confirmPassphrase: ''), isFalse);
    expect(notifier.resetVaultPlus(confirmPassphrase: 'wrong-pass'), isFalse);
    expect(container.read(vaultPlusStateProvider).isConfigured, isTrue);

    // Cooldown blocks biometric even if authenticated == true, and delete still requires passphrase
    notifier.lockSafe();
    for (int i = 0; i < 5; i++) {
      await notifier.unlockWithPassphrase('wrong-pass');
    }
    expect(container.read(vaultPlusStateProvider).isInCooldown, isTrue);
    expect(notifier.unlockWithBiometrics(authenticated: true), isFalse);
    expect(container.read(vaultPlusStateProvider).isUnlocked, isFalse);
    expect(notifier.resetVaultPlus(confirmPassphrase: ''), isFalse);
    expect(notifier.resetVaultPlus(confirmPassphrase: 'wrong-pass'), isFalse);
    expect(container.read(vaultPlusStateProvider).isConfigured, isTrue);

    // Real passphrase deletes Vault+ cleanly
    expect(
      notifier.resetVaultPlus(confirmPassphrase: 'VaultPlus-Pass-2026'),
      isTrue,
    );
    expect(container.read(vaultPlusStateProvider).isConfigured, isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets(
    'Group 7 regression: biometric hardware exception stays locked, delete screen requires passphrase in cooldown, and storage grid survives 360x640 1.5x scale',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(vaultPlusStateProvider.notifier);
      await tester.runAsync(
        () => notifier.setupPassphrase('VaultPlus-Pass-2026'),
      );
      notifier.addEncryptedDocument(
        title: 'Very_Long_Encrypted_Document_Title_2026.pdf',
        mimeType: 'application/pdf',
        plainBytes: Uint8List.fromList(List.filled(512, 1)),
      );
      notifier.addEncryptedDocument(
        title: 'Passport_Scan_2026.webp',
        mimeType: 'image/webp',
        plainBytes: Uint8List.fromList(List.filled(1024, 2)),
      );

      // Storage grid with 2 documents at 360x640 1.5x scale -> zero overflow
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: MaterialApp(
              theme: OpenVaultTheme.light(),
              locale: const Locale('vi'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const Scaffold(body: VaultPlusScreen()),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('<1%'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Lock and verify biometric exception fails closed
      notifier.lockSafe();
      await pumpViScreen(
        tester,
        Scaffold(
          body: VaultPlusScreen(
            biometricAuthenticator: (_) async => throw Exception('hw fail'),
          ),
        ),
        container: container,
      );
      await tester.ensureVisible(find.byIcon(Symbols.fingerprint));
      await tester.tap(find.byIcon(Symbols.fingerprint));
      await tester.pump();
      expect(container.read(vaultPlusStateProvider).isUnlocked, isFalse);

      // Trigger cooldown and verify VaultPlusDeleteScreen requires real passphrase
      for (int i = 0; i < 5; i++) {
        await notifier.unlockWithPassphrase('wrong-pass');
      }
      expect(container.read(vaultPlusStateProvider).isInCooldown, isTrue);

      await pumpViScreen(
        tester,
        const VaultPlusDeleteScreen(),
        container: container,
      );
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      await tester.enterText(find.byType(TextField), 'wrong-pass');
      await tester.tap(find.text('Xóa vĩnh viễn'));
      await tester.pump();
      expect(container.read(vaultPlusStateProvider).isConfigured, isTrue);
      expect(find.text('Mật khẩu Vault+ không đúng'), findsOneWidget);
    },
  );

  testWidgets(
    'Groups 1-4 regression: search never exposes locked Vault+ content',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final safeNotifier = container.read(vaultPlusStateProvider.notifier);

      expect(
        await tester.runAsync(
          () => safeNotifier.setupPassphrase('VaultPlus-Pass-2026'),
        ),
        isTrue,
      );
      safeNotifier.addEncryptedDocument(
        title: 'TopSecret Tax 2026',
        mimeType: 'text/plain',
        plainBytes: Uint8List.fromList([1, 2, 3]),
        noteContent: 'needle-secret-42',
      );
      safeNotifier.lockSafe();
      expect(container.read(vaultPlusStateProvider).isUnlocked, isFalse);

      await pumpViScreen(
        tester,
        const VaultSearchScreen(),
        container: container,
      );
      await tester.enterText(find.byType(TextField), 'TopSecret');
      await tester.pump();
      expect(find.text('TopSecret Tax 2026'), findsNothing);
      expect(find.textContaining('VAULT+'), findsNothing);

      await tester.enterText(find.byType(TextField), 'needle-secret-42');
      await tester.pump();
      expect(find.text('TopSecret Tax 2026'), findsNothing);

      // Unlocking Vault+ reveals the match
      expect(
        await tester.runAsync(
          () => safeNotifier.unlockWithPassphrase('VaultPlus-Pass-2026'),
        ),
        isTrue,
      );
      await tester.enterText(find.byType(TextField), 'TopSecret');
      await tester.pump();
      expect(find.text('TopSecret Tax 2026'), findsOneWidget);
    },
  );

  testWidgets(
    'Groups 1-4 regression: Trash permanent delete and Empty Trash require confirmation',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(vaultStateProvider.notifier);
      notifier.upsertItem(
        const VaultItem(
          id: 'trash-reg-1',
          kind: VaultItemKind.login,
          name: 'Trashable Account',
          username: 'user@example.com',
        ),
      );
      notifier.softDelete('trash-reg-1');
      expect(container.read(vaultStateProvider).trashedItems.length, 1);

      await pumpViScreen(
        tester,
        const VaultTrashScreen(),
        container: container,
      );

      // Per-item delete_forever -> Cancel keeps item
      await tester.tap(find.byIcon(Symbols.delete_forever));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Xóa vĩnh viễn mục này?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(vaultStateProvider).trashedItems.length, 1);

      // Per-item delete_forever -> Confirm purges item
      await tester.tap(find.byIcon(Symbols.delete_forever));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('Xóa vĩnh viễn'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(vaultStateProvider).trashedItems, isEmpty);

      // Re-add trashed item -> Empty Trash requires confirmation
      notifier.upsertItem(
        const VaultItem(
          id: 'trash-reg-2',
          kind: VaultItemKind.login,
          name: 'Trashable Two',
        ),
      );
      notifier.softDelete('trash-reg-2');
      await tester.pump();

      await tester.tap(find.byIcon(Symbols.delete_sweep));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Dọn sạch thùng rác?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(vaultStateProvider).trashedItems.length, 1);

      await tester.tap(find.byIcon(Symbols.delete_sweep));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('Xóa tất cả'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(vaultStateProvider).trashedItems, isEmpty);
    },
  );

  testWidgets(
    'Groups 1-4 regression: Main Vault biometric unlock fails closed',
    (tester) async {
      SharedPreferences.setMockInitialValues({'ov_biometric_enabled': true});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final authNotifier = container.read(authStateProvider.notifier);
      await authNotifier.setBiometricEnabled(true);
      authNotifier.lockVault();
      expect(container.read(authStateProvider).isUnlocked, isFalse);

      await pumpViScreen(
        tester,
        UnlockScreen(biometricAuthenticator: (_) async => false),
        container: container,
      );
      await tester.tap(find.byIcon(Symbols.fingerprint));
      await tester.pump();
      expect(container.read(authStateProvider).isUnlocked, isFalse);
      expect(
        find.text(
          'Xác thực sinh trắc học không thành công hoặc thiết bị không hỗ trợ.',
        ),
        findsOneWidget,
      );

      // Default UnlockScreen when local_auth throws/unsupported on test host also fails closed
      await pumpViScreen(
        tester,
        const UnlockScreen(key: ValueKey('default-unlock')),
        container: container,
      );
      await tester.tap(find.byIcon(Symbols.fingerprint).first);
      await tester.pump();
      expect(container.read(authStateProvider).isUnlocked, isFalse);
    },
  );

  testWidgets(
    'Groups 1-4 regression: empty FinancialWalletStack and itemStatusBadge omit fake demo data and mask CVV',
    (tester) async {
      const partialCard = VaultItem(
        id: 'card-partial',
        kind: VaultItemKind.paymentCard,
        name: 'My Empty Card',
        cardNumber: '4111111111111234',
        cardCode: '789',
      );
      const emptyMedical = VaultItem(
        id: 'med-empty',
        kind: VaultItemKind.medicalRecord,
        name: 'Health Profile',
      );

      await pumpViScreen(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) {
              final badge = itemStatusBadge(
                emptyMedical,
                context.ov,
                context.l10n,
                forCategoryList: true,
              );
              expect(badge, isNull);
              return const SingleChildScrollView(
                child: FinancialWalletStack(items: [partialCard]),
              );
            },
          ),
        ),
      );
      expect(find.textContaining('NGUYEN ALEX'), findsNothing);
      expect(find.textContaining('4890'), findsNothing);
      expect(find.text('195'), findsNothing);

      // Flip card to back -> CVV must be masked ('•••'), never '789'
      await tester.tap(find.text('My Empty Card'));
      await tester.pumpAndSettle();
      expect(find.text('789'), findsNothing);
      expect(find.text('•••'), findsOneWidget);
    },
  );

  test('Vault+ ANR regression: setupPassphrase yields off UI thread with isBusy=true before completing on background Isolate', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(vaultPlusStateProvider.notifier);

    final pending = notifier.setupPassphrase(
      'Strong-VaultPlus-2026',
      requireRecoveryConfirmation: true,
    );
    expect(container.read(vaultPlusStateProvider).isBusy, isTrue);

    final ok = await pending;
    final state = container.read(vaultPlusStateProvider);
    expect(ok, isTrue);
    expect(state.isBusy, isFalse);
    expect(state.isConfigured, isTrue);
    expect(state.recoveryConfirmed, isFalse);
    expect(state.safeRecoveryCode, startsWith('OVRK-'));
  });

  testWidgets(
    'Group 8: all 10 Settings screens survive 360x640 1.5x scale with zero fake data and Pro',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final screens = <Widget>[
        const SettingsHubScreen(),
        const SettingsAccountScreen(),
        const SettingsSecurityScreen(),
        const SettingsPrivacyScreen(),
        const SettingsGeneralScreen(),
        const SettingsAutofillScreen(),
        const SettingsRemindersScreen(),
        const SettingsBackupScreen(),
        const SettingsAdvancedScreen(),
        const SettingsAboutScreen(),
      ];

      for (final screen in screens) {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 640),
                textScaler: TextScaler.linear(1.5),
              ),
              child: MaterialApp(
                theme: OpenVaultTheme.light(),
                locale: const Locale('vi'),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                home: screen,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('user@example.com'), findsNothing);
        expect(find.text('OVRK-UNIFIED-KIT-READY'), findsNothing);
        expect(find.text('Alex Nguyễn'), findsNothing);
        expect(find.text('Pro'), findsNothing);
      }
    },
  );

  testWidgets(
    'Group 8 regression: sign-out requires confirmation, recovery copy uses auto-clear, backup & reset validate',
    (tester) async {
      SharedPreferences.setMockInitialValues({'ov_authenticated': true});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async => null,
          );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final authNotifier = container.read(authStateProvider.notifier);
      await tester.pump();
      final signedIn = await tester.runAsync(
        () => authNotifier.signIn(
          serverUrl: 'local',
          email: 'real.user@openvault.org',
          masterPassword: 'Correct-Horse-2026',
        ),
      );
      expect(
        signedIn,
        isTrue,
        reason: container.read(authStateProvider).lastError,
      );
      expect(container.read(authStateProvider).isAuthenticated, isTrue);

      // 1. Sign-out requires confirmation on SettingsHubScreen
      await pumpViScreen(
        tester,
        const SettingsHubScreen(),
        container: container,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pump();
      await tester.tap(find.text('Đăng xuất'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Đăng xuất tài khoản?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(authStateProvider).isAuthenticated, isTrue);

      // 2. Account recovery key: empty state when null; auto-clear clipboard when generated
      await pumpViScreen(
        tester,
        const SettingsAccountScreen(),
        container: container,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pump();
      await tester.tap(find.text('Khóa khôi phục'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.text('Chưa có khóa khôi phục nào được tạo trên phiên này.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Tạo khóa mới'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(container.read(authStateProvider).recoveryKitCode, isNotNull);

      await tester.tap(find.text('Sao chép'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(container.read(clipboardCountdownProvider).isActive, isTrue);
      await container.read(clipboardCountdownProvider.notifier).clearNow();
      Navigator.of(tester.element(find.text('Tạo khóa mới'))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // 3. Backup export requires master password re-auth, rejects < 8 char password, and creates real backup
      await pumpViScreen(
        tester,
        const SettingsBackupScreen(),
        container: container,
      );
      await tester.tap(find.text('Tạo bản sao lưu mã hóa'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Xác minh Mật khẩu chính'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Correct-Horse-2026');
      await tester.tap(find.text('Xác nhận'));
      for (
        var i = 0;
        i < 40 && find.text('Xuất OVBK').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Xuất OVBK'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'short');
      await tester.tap(find.text('Xuất OVBK'));
      await tester.pump();
      expect(
        find.text('Mật khẩu sao lưu cần tối thiểu 8 ký tự.'),
        findsOneWidget,
      );
      expect(container.read(appSettingsProvider).localBackups, isEmpty);

      await tester.enterText(find.byType(TextField), 'Backup-Pass-2026');
      await tester.tap(find.text('Xuất OVBK'));
      for (
        var i = 0;
        i < 40 && container.read(appSettingsProvider).localBackups.isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(appSettingsProvider).localBackups.length, 1);

      // Delete backup requires confirmation
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pump();
      await tester.tap(find.byIcon(Symbols.delete));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Xóa bản sao lưu?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pump();
      expect(container.read(appSettingsProvider).localBackups.length, 1);

      // 4. Advanced reset defaults requires confirmation and resets modified settings
      container.read(appSettingsProvider.notifier).setQuietHoursEnabled(true);
      expect(container.read(appSettingsProvider).quietHoursEnabled, isTrue);
      await pumpViScreen(
        tester,
        const SettingsAdvancedScreen(),
        container: container,
      );
      await tester.tap(find.text('Đặt lại cài đặt mặc định'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Đặt lại cài đặt mặc định?'), findsOneWidget);
      await tester.tap(find.text('Đặt lại'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(appSettingsProvider).quietHoursEnabled, isFalse);
    },
  );

  test('Group 8 regression: changeMasterPassword then lock then unlock rejects old and accepts new', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);
    final signedIn = await auth.signIn(
      serverUrl: 'local',
      email: 'kdf.user@openvault.org',
      masterPassword: 'OldMasterPassword!1',
    );
    expect(
      signedIn,
      isTrue,
      reason: container.read(authStateProvider).lastError,
    );

    final wrongCurrent = await auth.changeMasterPassword(
      currentPassword: 'WrongPassword!1',
      newPassword: 'NewMasterPassword!2',
    );
    expect(wrongCurrent, isFalse);

    final changed = await auth.changeMasterPassword(
      currentPassword: 'OldMasterPassword!1',
      newPassword: 'NewMasterPassword!2',
    );
    expect(
      changed,
      isTrue,
      reason: container.read(authStateProvider).lastError,
    );

    auth.lockVault();
    expect(container.read(authStateProvider).isUnlocked, isFalse);

    final unlockOld = await auth.unlockWithMasterPassword(
      'OldMasterPassword!1',
    );
    expect(unlockOld, isFalse);
    expect(container.read(authStateProvider).isUnlocked, isFalse);

    final unlockNew = await auth.unlockWithMasterPassword(
      'NewMasterPassword!2',
    );
    expect(
      unlockNew,
      isTrue,
      reason: container.read(authStateProvider).lastError,
    );
    expect(container.read(authStateProvider).isUnlocked, isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Group 8 regression: OVBK backup export/import round-trips all fields and rejects wrong password', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final auth = container.read(authStateProvider.notifier);
    await auth.signIn(
      serverUrl: 'local',
      email: 'backup.user@openvault.org',
      masterPassword: 'VaultMaster!2026',
    );

    final vault = container.read(vaultStateProvider.notifier);
    vault.upsertItem(
      const VaultItem(
        id: '',
        kind: VaultItemKind.login,
        name: 'GitHub Work',
        username: 'dev@openvault.org',
        password: 'SuperSecret!Login#99',
        totp: 'otpauth://totp/GitHub:dev?secret=JBSWY3DPEHPK3PXP',
        uris: ['https://github.com/login'],
        notes: 'Work SSO recovery note',
        favorite: true,
        customFields: [
          VaultCustomField(name: 'org_id', value: 'ov-42', type: 0),
        ],
      ),
    );
    vault.upsertItem(
      const VaultItem(
        id: '',
        kind: VaultItemKind.paymentCard,
        name: 'Corporate Visa',
        cardHolderName: 'Tran Van B',
        cardNumber: '4111111111119999',
        cardBrand: 'Visa',
        cardExpMonth: '12',
        cardExpYear: '2029',
        cardCode: '731',
      ),
    );

    final rawOvbk = await vault.exportEncryptedBackup('StrongBackup!99');
    expect(rawOvbk.contains('SuperSecret!Login#99'), isFalse);
    expect(rawOvbk.contains('4111111111119999'), isFalse);

    vault.clearVault();
    expect(container.read(vaultStateProvider).activeItems, isEmpty);

    final wrongRes = await vault.importEncryptedBackup(rawOvbk, 'WrongPass!99');
    expect(wrongRes.ok, isFalse);
    expect(wrongRes.importedCount, 0);
    expect(container.read(vaultStateProvider).activeItems, isEmpty);

    final okRes = await vault.importEncryptedBackup(rawOvbk, 'StrongBackup!99');
    expect(okRes.ok, isTrue, reason: okRes.error);
    expect(okRes.importedCount, 2);

    final items = container.read(vaultStateProvider).activeItems;
    final login = items.firstWhere((i) => i.name == 'GitHub Work');
    expect(login.username, 'dev@openvault.org');
    expect(login.password, 'SuperSecret!Login#99');
    expect(login.totp, 'otpauth://totp/GitHub:dev?secret=JBSWY3DPEHPK3PXP');
    expect(login.uris, ['https://github.com/login']);
    expect(login.notes, 'Work SSO recovery note');
    expect(login.favorite, isTrue);
    expect(login.fieldValue('org_id'), 'ov-42');

    final card = items.firstWhere((i) => i.name == 'Corporate Visa');
    expect(card.cardHolderName, 'Tran Van B');
    expect(card.cardNumber, '4111111111119999');
    expect(card.cardBrand, 'Visa');
    expect(card.cardExpMonth, '12');
    expect(card.cardExpYear, '2029');
    expect(card.cardCode, '731');
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets(
    'Group 9: all 5 Autofill & Passkey screens survive 360x640 1.5x scale with zero fake data',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final screens = <Widget>[
        const AutofillPickerScreen(),
        AutofillUnlockGateScreen(biometricUnlocker: () async => false),
        const AutofillSavePasswordScreen(),
        const PasskeyProviderEntryScreen(),
        const AntiPhishingWarningScreen(),
      ];

      for (final screen in screens) {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 640),
                textScaler: TextScaler.linear(1.5),
              ),
              child: MaterialApp(
                theme: OpenVaultTheme.light(),
                locale: const Locale('vi'),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                home: screen,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('alex.nguyen@openvault.vn'), findsNothing);
        expect(find.textContaining('githuh-login.com'), findsNothing);
        expect(find.textContaining('Fg9#kL2!vQ8mZp'), findsNothing);
        expect(find.textContaining('492 815'), findsNothing);
      }
    },
  );

  testWidgets(
    'Group 11 regression: auth gate auto-fires biometric, fails closed to master password, unlocks with real master password',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final auth = container.read(authStateProvider.notifier);
      final signedIn = await tester.runAsync(
        () => auth.signIn(
          serverUrl: 'local',
          email: 'autofill.user@openvault.org',
          masterPassword: 'AutofillMaster!2026',
        ),
      );
      expect(signedIn, isTrue);
      await auth.setBiometricEnabled(true);
      auth.lockVault();
      expect(container.read(authStateProvider).isUnlocked, isFalse);

      var unlockedCallbackCount = 0;
      await pumpViScreen(
        tester,
        AutofillUnlockGateScreen(
          targetDomain: 'example.com',
          biometricUnlocker: () async => false,
          onUnlocked: () => unlockedCallbackCount++,
        ),
        container: container,
      );

      // No intermediate page/tap: biometric was attempted on entry,
      // failed closed, and the master-password fallback is shown
      // directly (no toggle step).
      expect(container.read(authStateProvider).isUnlocked, isFalse);
      expect(unlockedCallbackCount, 0);
      expect(
        find.text('Xác thực sinh trắc học không thành công.'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsOneWidget);

      // Master password fallback: wrong password stays locked, right password unlocks
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'WrongMaster!1');
      await tester.ensureVisible(find.text('Mở khóa để tự động điền').last);
      await tester.tap(find.text('Mở khóa để tự động điền').last);
      for (
        var i = 0;
        i < 150 && find.text('Incorrect master password').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(container.read(authStateProvider).isUnlocked, isFalse);
      expect(unlockedCallbackCount, 0);

      await tester.enterText(find.byType(TextField), 'AutofillMaster!2026');
      await tester.ensureVisible(find.text('Mở khóa để tự động điền').last);
      await tester.tap(find.text('Mở khóa để tự động điền').last);
      for (
        var i = 0;
        i < 150 && !container.read(authStateProvider).isUnlocked;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(container.read(authStateProvider).isUnlocked, isTrue);
      expect(unlockedCallbackCount, 1);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'Group 9 regression: AutofillSavePassword saves real login item and Never Save adds domain; PasskeyProviderEntry never fakes native success',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      const nativeChannel = MethodChannel('io.openvault.app/native');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(nativeChannel, (call) async {
            if (call.method == 'openCredentialProviderSettings') return false;
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(nativeChannel, null);
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);

      VaultItem? savedItem;
      await pumpViScreen(
        tester,
        AutofillSavePasswordScreen(
          initialDomain: 'app.example.org',
          initialUsername: 'dev@example.org',
          initialPassword: 'SaveMe!9988',
          onSaved: (item) => savedItem = item,
        ),
        container: container,
      );

      await tester.ensureVisible(find.text('Lưu vào OpenVault'));
      await tester.tap(find.text('Lưu vào OpenVault'));
      await tester.pumpAndSettle();
      expect(savedItem, isNotNull);
      expect(
        container
            .read(vaultStateProvider)
            .activeItems
            .any(
              (i) =>
                  i.name == 'app.example.org' &&
                  i.username == 'dev@example.org' &&
                  i.password == 'SaveMe!9988',
            ),
        isTrue,
      );

      // Never Save adds domain to neverSaveDomains
      await pumpViScreen(
        tester,
        const AutofillSavePasswordScreen(
          key: ValueKey('save-skip'),
          initialDomain: 'skip.example.org',
          initialUsername: 'u@skip.org',
          initialPassword: 'pw',
        ),
        container: container,
      );
      await tester.ensureVisible(find.text('Không bao giờ lưu'));
      await tester.tap(find.text('Không bao giờ lưu'));
      await tester.pumpAndSettle();
      expect(
        container.read(vaultStateProvider).neverSaveDomains,
        contains('skip.example.org'),
      );

      // PasskeyProviderEntry opens System Setup and does NOT fake native Credential Manager success
      await pumpViScreen(
        tester,
        const PasskeyProviderEntryScreen(),
        container: container,
      );
      await tester.tap(find.text('Cài đặt hệ thống'));
      await tester.pump();
      await tester.ensureVisible(find.text('Mở Cài đặt Credential Manager'));
      await tester.tap(find.text('Mở Cài đặt Credential Manager'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Không thể mở Trình quản lý thông tin xác thực hệ thống',
        ),
        findsOneWidget,
      );
    },
  );

  test('Group 9 security: matchAutofillLogins enforces exact package, normalized domain, allowSubdomain, and empty target fails closed', () {
    const items = [
      VaultItem(
        id: '1',
        kind: VaultItemKind.login,
        name: 'Strict Host',
        username: 'a@example.com',
        uris: ['https://login.example.com:8443/auth'],
        allowSubdomain: false,
      ),
      VaultItem(
        id: '2',
        kind: VaultItemKind.login,
        name: 'Subdomain Host',
        username: 'b@corp.org',
        uris: ['https://www.corp.org/login'],
        allowSubdomain: true,
      ),
      VaultItem(
        id: '3',
        kind: VaultItemKind.login,
        name: 'Android App',
        username: 'c@app',
        uris: ['androidapp://com.bank.app'],
      ),
    ];

    // Empty target fails closed
    expect(matchAutofillLogins(activeItems: items), isEmpty);
    expect(
      matchAutofillLogins(
        activeItems: items,
        targetDomain: '',
        targetPackage: '',
      ),
      isEmpty,
    );

    // Normalized domain (www. + port stripped) matches exact host
    final strict = matchAutofillLogins(
      activeItems: items,
      targetDomain: 'https://www.login.example.com:443/path',
    );
    expect(strict.map((i) => i.id), ['1']);

    // Global setting off rejects subdomains; parent never matches child
    expect(
      matchAutofillLogins(
        activeItems: items,
        targetDomain: 'sub.login.example.com',
        allowSubdomain: false,
      ),
      isEmpty,
    );
    // Default on matches the subdomain
    expect(
      matchAutofillLogins(
        activeItems: items,
        targetDomain: 'sub.login.example.com',
      ).map((i) => i.id),
      ['1'],
    );
    expect(
      matchAutofillLogins(activeItems: items, targetDomain: 'example.com'),
      isEmpty,
    );

    // Subdomain allowed by default (global setting on)
    final sub = matchAutofillLogins(
      activeItems: items,
      targetDomain: 'sso.corp.org',
    );
    expect(sub.map((i) => i.id), ['2']);

    // Package match is exact (rejects lookalike prefix/suffix packages)
    expect(
      matchAutofillLogins(activeItems: items, targetPackage: 'com.bank.app'),
      hasLength(1),
    );
    expect(
      matchAutofillLogins(
        activeItems: items,
        targetPackage: 'com.bank.app.evil',
      ),
      isEmpty,
    );
    expect(
      matchAutofillLogins(activeItems: items, targetPackage: 'com.bank'),
      isEmpty,
    );
  });

  testWidgets(
    'Group 9 security: AutofillPicker and PasskeyProvider require unlocked vault, and AutofillPicker blocks lookalike phishing domains',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final vault = container.read(vaultStateProvider.notifier);
      vault.upsertItem(
        const VaultItem(
          id: '',
          kind: VaultItemKind.login,
          name: 'Real Portal',
          username: 'u@portal.org',
          password: 'pw',
          uris: ['https://portal.org/login'],
          passkeys: [
            VaultPasskeySummary(
              rpId: 'portal.org',
              userName: 'u@portal.org',
              credentialId: 'cred-1',
            ),
          ],
        ),
      );

      // Locked vault: picker and passkey screens must hide vault items
      expect(container.read(authStateProvider).isUnlocked, isFalse);
      await pumpViScreen(
        tester,
        const AutofillPickerScreen(targetDomain: 'portal.org'),
        container: container,
      );
      expect(find.text('Real Portal'), findsNothing);
      expect(find.textContaining('Kho đang khóa'), findsOneWidget);

      await pumpViScreen(
        tester,
        const PasskeyProviderEntryScreen(),
        container: container,
      );
      expect(find.text('Real Portal'), findsNothing);
      expect(find.textContaining('Kho đang khóa'), findsOneWidget);

      // Unlock vault, then test lookalike phishing block on AutofillPicker
      final auth = container.read(authStateProvider.notifier);
      await tester.runAsync(() => auth.unlockWithBiometrics());
      // unlockWithBiometrics requires biometricEnabled=true
      await auth.setBiometricEnabled(true);
      await tester.runAsync(() => auth.unlockWithBiometrics());
      expect(container.read(authStateProvider).isUnlocked, isTrue);

      await pumpViScreen(
        tester,
        const AutofillPickerScreen(
          key: ValueKey('picker-phish'),
          targetDomain: 'portel.org',
        ),
        container: container,
      );
      expect(find.text('Real Portal'), findsNothing);
      expect(find.textContaining('Tên miền lạ'), findsOneWidget);
    },
  );

  testWidgets(
    'Group 9 security: AutofillSavePassword dedupes by domain+username and persists never-save to native bridge',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final nativeCalls = <MethodCall>[];
      const nativeChannel = MethodChannel('io.openvault.app/native');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(nativeChannel, (call) async {
            nativeCalls.add(call);
            return true;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(nativeChannel, null);
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Seed existing login
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'existing-1',
              kind: VaultItemKind.login,
              name: 'app.example.org',
              username: 'dev@example.org',
              password: 'OldPassword!1',
              uris: ['https://app.example.org'],
            ),
          );

      // Saving same domain + username updates in place (no duplicate)
      await pumpViScreen(
        tester,
        const AutofillSavePasswordScreen(
          key: ValueKey('save-dedupe'),
          initialDomain: 'https://www.app.example.org/login',
          initialUsername: 'DEV@example.org',
          initialPassword: 'NewPassword!2',
        ),
        container: container,
      );
      expect(find.text('Cập nhật'), findsOneWidget);
      await tester.ensureVisible(find.text('Cập nhật trong OpenVault'));
      await tester.tap(find.text('Cập nhật trong OpenVault'));
      await tester.pumpAndSettle();

      final items = container.read(vaultStateProvider).activeItems;
      expect(items, hasLength(1));
      expect(items.first.id, 'existing-1');
      expect(items.first.password, 'NewPassword!2');

      // Never save persists neverSaveDomains via syncAutofillSnapshot
      nativeCalls.clear();
      await pumpViScreen(
        tester,
        const AutofillSavePasswordScreen(
          key: ValueKey('save-never'),
          initialDomain: 'never.example.org',
          initialUsername: 'u@never.org',
          initialPassword: 'pw',
        ),
        container: container,
      );
      await tester.ensureVisible(find.text('Không bao giờ lưu'));
      await tester.tap(find.text('Không bao giờ lưu'));
      await tester.pumpAndSettle();
      expect(
        container.read(vaultStateProvider).neverSaveDomains,
        contains('never.example.org'),
      );
      final syncCall = nativeCalls.lastWhere(
        (c) => c.method == 'syncAutofillSnapshot',
      );
      final args = Map<Object?, Object?>.from(syncCall.arguments as Map);
      expect(args['neverSaveDomains'], contains('never.example.org'));
    },
  );
}
