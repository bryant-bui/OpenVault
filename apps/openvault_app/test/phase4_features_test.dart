import 'dart:io';

import 'package:openvault_app/l10n/l10n_ext.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openvault_app/core/crypto/rust_crypto_bridge.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/ov_icon.dart';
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

import 'support/rust_library_path.dart';

/// Icons render through OvIcon (Twotone SVG when mapped), so there is
/// no Material [Icon] widget for find.byIcon to match. Match the
/// semantic glyph on OvIcon instead; plain Icon is accepted too.
Finder ovIcon(IconData icon) => find.byWidgetPredicate(
  (w) => (w is OvIcon && w.icon == icon) || (w is Icon && w.icon == icon),
);

void main() {
  setUp(() {
    // Isolate SharedPreferences per test: several notifiers now
    // persist prefs during setup/unlock and must not leak state (or
    // hit the missing platform channel) across tests.
    SharedPreferences.setMockInitialValues({});
    // Same for path_provider: Vault+ metadata cache/outbox and the
    // offline cache live under the app-support dir and must start
    // empty for every test.
    TestWidgetsFlutterBinding.ensureInitialized();
    final supportDir = Directory.systemTemp.createTempSync('ov_phase4_');
    addTearDown(() {
      try {
        supportDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => supportDir.path,
        );
    // In-memory stand-in for the Keystore-backed biometric blob.
    // Production unlock must read this blob after lock; it may not
    // reuse a vault/safe key retained in RAM.
    final secureStorage = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async {
            final args = (call.arguments as Map).cast<String, Object?>();
            final key = args['key']?.toString() ?? '';
            switch (call.method) {
              case 'read':
                return secureStorage[key];
              case 'write':
                secureStorage[key] = args['value']?.toString() ?? '';
                return null;
              case 'delete':
                secureStorage.remove(key);
                return null;
              case 'deleteAll':
                secureStorage.clear();
                return null;
              case 'containsKey':
                return secureStorage.containsKey(key);
              case 'readAll':
                return secureStorage;
              default:
                return null;
            }
          },
        );
    // Native bridge: fingerprint enrollment prompt succeeds and
    // notifications are granted, unless a test overrides the handler.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('io.openvault.app/native'),
          (call) async {
            switch (call.method) {
              case 'authenticateFingerprint':
                return true;
              case 'areNotificationsEnabled':
                return true;
              case 'requestNotificationPermission':
                return 'granted';
              default:
                return null;
            }
          },
        );
  });

  setUpAll(() {
    RustCryptoBridge.instance = RustCryptoBridge(
      explicitLibraryPath: resolveRustCoreLibraryPath(),
    );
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
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final vault = container.read(vaultStateProvider.notifier);
      vault.seedDefaultDemoIfEmpty();
      expect(container.read(vaultStateProvider).activeItems.length, 7);

      // Demo logins are strong/unique now; add two weak logins sharing
      // one password so weak + reused detection is really exercised.
      for (final id in ['wt-weak-a', 'wt-weak-b']) {
        vault.upsertItem(
          VaultItem(
            id: id,
            kind: VaultItemKind.login,
            name: id,
            username: '$id@example.com',
            password: '123456',
          ),
        );
      }
      final summary = vault.computeWatchtower();
      expect(summary.totalLogins, 5);
      expect(summary.weakCount, greaterThanOrEqualTo(2));
      expect(summary.reusedCount, greaterThanOrEqualTo(2));

      vault.simulateDemoConflict();
      expect(container.read(vaultStateProvider).pendingConflicts.length, 1);
      final conflictItemId = container
          .read(vaultStateProvider)
          .pendingConflicts
          .first
          .itemId;
      await vault.resolveConflict(conflictItemId, keepLocal: false);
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
        expect(await safe.unlockWithPassphrase('wrong-passphrase'), isFalse);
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

    // Default mode is Random; EFF is a tab and regenerate is the
    // header refresh icon (no text button anymore).
    expect(find.text('EFF Passphrase'), findsOneWidget);
    expect(find.text('Random Password'), findsOneWidget);
    expect(ovIcon(Symbols.refresh), findsOneWidget);

    await tester.tap(find.text('EFF Passphrase'));
    await tester.pump();
    expect(find.text('WORDS'), findsOneWidget);
    expect(find.text('4 words'), findsWidgets);

    // Regenerate produces a new passphrase output.
    final before = tester
        .widget<SyntaxColoredPasswordText>(
          find.byType(SyntaxColoredPasswordText).first,
        )
        .password;
    await tester.tap(ovIcon(Symbols.refresh));
    await tester.pump();
    final after = tester
        .widget<SyntaxColoredPasswordText>(
          find.byType(SyntaxColoredPasswordText).first,
        )
        .password;
    expect(after, isNot(before));
    expect(after.split('-').length, greaterThanOrEqualTo(4));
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
      // Staggered entrance timers run to ~270ms.
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Cài đặt'), findsOneWidget);
      expect(find.text('Chưa đăng nhập'), findsOneWidget);
      expect(find.text('user@example.com'), findsNothing);
      expect(find.text('Pro'), findsNothing);
      expect(find.text('Bảo mật'), findsOneWidget);
      expect(find.text('Quyền riêng tư'), findsOneWidget);
      expect(find.text('Tự động điền'), findsOneWidget);
      expect(find.text('Thông báo'), findsOneWidget);
      expect(find.text('Giao diện'), findsOneWidget);
      expect(find.text('Sao lưu & Khôi phục'), findsOneWidget);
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

  /// Same as [pumpViScreen] but inside a GoRouter, for screens that
  /// call context.canPop()/go()/push() during build or on entry
  /// (QR scan, Vault+ camera launcher). Unknown destinations land on
  /// a placeholder so navigation never throws in the harness.
  Future<void> pumpViRouterScreen(
    WidgetTester tester,
    Widget home, {
    ProviderContainer? container,
  }) async {
    Widget placeholder(String label) =>
        Scaffold(body: Center(child: Text(label)));
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => home),
        GoRoute(
          path: '/totp/link',
          builder: (_, state) => QrTotpLinkScreen(
            initialUri: state.uri.queryParameters['uri'] ?? '',
          ),
        ),
        for (final path in [
          '/home',
          '/items',
          '/settings',
          '/vault-plus',
          '/auth/login',
          '/auth/unlock',
        ])
          GoRoute(path: path, builder: (_, _) => placeholder(path)),
      ],
      errorBuilder: (_, state) => placeholder(state.uri.path),
    );
    addTearDown(router.dispose);
    final app = MaterialApp.router(
      theme: OpenVaultTheme.light(),
      locale: const Locale('vi'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: router,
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
    // Footer copy is plain-language now; the old jargon line is gone.
    expect(find.text('Riêng tư & an toàn'), findsOneWidget);
    expect(find.text('Zero-Knowledge · AES-256'), findsNothing);
    // Dispose before the splash routing timer fires (no GoRouter here).
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 700));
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
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final auth = container.read(authStateProvider.notifier);
    // Fingerprint enrollment needs a master-password session first.
    final signedIn = await tester.runAsync(
      () => auth.signIn(
        serverUrl: 'local',
        email: 'unlock.user@openvault.org',
        masterPassword: 'UnlockMaster!2026',
      ),
    );
    expect(signedIn, isTrue);
    expect(await auth.setBiometricEnabled(true), isTrue);
    auth.lockVault();

    await pumpViScreen(
      tester,
      UnlockScreen(biometricAuthenticator: (_) async => false),
      container: container,
    );
    expect(find.text('Xin Chào,'), findsOneWidget);
    expect(find.text('Quên mật khẩu?'), findsOneWidget);
    expect(ovIcon(Symbols.fingerprint), findsOneWidget);

    // No custom biometric modal anymore: only the Android system
    // prompt, and failure falls back to the master-password field.
    await tester.tap(ovIcon(Symbols.fingerprint));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Vui lòng quét vân tay để tiếp tục'), findsNothing);
    expect(
      find.text(
        'Xác thực sinh trắc học không thành công hoặc thiết bị không hỗ trợ.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(container.read(authStateProvider).isUnlocked, isFalse);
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
      expect(find.text('Tất cả loại mục'), findsOneWidget);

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
    expect(find.text('Tùy chỉnh'), findsOneWidget);
    expect(find.text('Chọn tối đa 4 mục hiển thị'), findsOneWidget);
    expect(find.text('4 / 4'), findsOneWidget);

    await tester.tap(ovIcon(Symbols.remove).first);
    await tester.pump();
    expect(find.text('3 / 4'), findsOneWidget);
  });

  testWidgets('AllItemTypesScreen filters 16 item types cleanly', (
    tester,
  ) async {
    await pumpViScreen(tester, const AllItemTypesScreen());
    expect(find.text('Tất cả loại mục'), findsOneWidget);
    expect(find.textContaining('16 loại mục'), findsOneWidget);
    // No search field anymore: kinds are grouped in sections, and a
    // kind legitimately appears in both Popular and its group.
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Phổ biến'), findsOneWidget);
    expect(find.text('Tài chính & Thành viên'), findsOneWidget);
    expect(find.text('Thẻ thành viên'), findsOneWidget);
    expect(find.text('Thẻ thanh toán'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('SSH Key'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Kỹ thuật & Mạng'), findsOneWidget);
    expect(find.text('SSH Key'), findsOneWidget);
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
    // No restore/delete icon buttons on rows anymore: swipe right
    // restores, swipe left deletes (with confirmation).
    final row = find.byKey(ValueKey('trash-$firstId'));
    expect(row, findsOneWidget);
    await tester.drag(row, const Offset(420, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(vaultStateProvider).trashedItems, isEmpty);
    expect(find.text('Không có mục nào đã xóa'), findsOneWidget);
    // Let the Undo snackbar expire.
    await tester.pump(const Duration(seconds: 5));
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
      expect(find.text('Có hai bản khác nhau'), findsOneWidget);
      expect(find.text('Bản trên thiết bị này'), findsOneWidget);
      expect(find.text('Bản từ Đám mây'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -320));
      await tester.pump();
      await tester.ensureVisible(find.text('Giữ cả hai thành 2 mục riêng'));
      await tester.pump();
      await tester.tap(find.text('Giữ cả hai thành 2 mục riêng'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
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
    expect(find.text('Thẻ thanh toán'), findsWidgets);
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
    expect(find.text('Ví tiền điện tử'), findsWidgets);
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
      expect(find.text('JetBrains'), findsOneWidget);
      // No invented activation badge in the category list.
      expect(find.text('Kích hoạt'), findsNothing);
      expect(find.text('Đang kích hoạt'), findsNothing);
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
      // Codes are masked XXXX XXXX cells until revealed.
      expect(find.text('8492 a1f4'), findsNothing);
      expect(find.text('•••• ••••'), findsWidgets);
      await tester.ensureVisible(find.byTooltip('Hiện nội dung'));
      await tester.tap(find.byTooltip('Hiện nội dung'));
      await tester.pump();
      expect(find.text('8492 a1f4'), findsOneWidget);
      expect(find.text('3910 c8e2'), findsOneWidget);

      await pumpViScreen(
        tester,
        const ItemDetailScreen(itemId: 'crypto-detail-1'),
        container: container,
      );
      expect(find.text('MetaMask'), findsOneWidget);
      expect(find.text('Cụm từ khôi phục'), findsWidgets);
      expect(find.text('12 từ bí mật (BIP-39)'), findsOneWidget);
      expect(find.text('1. alpha'), findsNothing);
      expect(find.text('1. •••••'), findsOneWidget);

      await tester.ensureVisible(ovIcon(Symbols.visibility).first);
      await tester.tap(ovIcon(Symbols.visibility).first);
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
      expect(ovIcon(Symbols.content_copy), findsNWidgets(3));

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
      // Recovery cells stay masked (XXXX XXXX) until revealed.
      expect(find.text('8492 a1f4'), findsNothing);
      expect(find.text('•••• ••••'), findsWidgets);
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
      // Secure-note reveal is a text pill now, not an eye icon.
      expect(find.text('Hiện nội dung'), findsOneWidget);
      expect(find.text('482910#'), findsNothing);
      await tester.tap(find.text('Hiện nội dung'));
      await tester.pump();
      expect(find.text('Ẩn nội dung'), findsOneWidget);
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
      expect(ovIcon(Symbols.open_in_new), findsOneWidget);

      await pumpViScreen(
        tester,
        const ItemDetailScreen(key: ValueKey('f11-js'), itemId: 'f11-js'),
        container: container,
      );
      expect(ovIcon(Symbols.open_in_new), findsNothing);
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

      await pumpViRouterScreen(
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

      await pumpViRouterScreen(
        tester,
        const QrTotpLinkScreen(
          initialUri: 'otpauth://totp/Cloudflare:ops@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Cloudflare',
        ),
        container: container,
      );
      expect(find.text('Đã nhận diện mã QR 2FA'), findsOneWidget);
      expect(find.text('Khớp tự động'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Gắn vào Cloudflare'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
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
      // Eyebrow is upper-case; score is uncapped points, not /1000.
      expect(find.text('SỨC KHỎE KHO LƯU TRỮ'), findsOneWidget);
      expect(find.text('ĐIỂM'), findsOneWidget);
      expect(find.text('/ 1000'), findsNothing);
      expect(find.text('Shopee Test'), findsWidgets);

      await pumpViScreen(
        tester,
        const WatchtowerRemediateScreen(itemId: 'wt-weak-1'),
        container: container,
      );
      expect(find.text('Xử lý cảnh báo'), findsOneWidget);
      expect(find.text('Mật khẩu mạnh đề xuất'), findsOneWidget);
      expect(find.text('Mở Shopee Test để đổi mật khẩu'), findsOneWidget);

      // "Mark as updated" is gone: the flow is copy the suggested
      // password, then open the site to change it there.
      expect(find.text('Đánh dấu đã cập nhật'), findsNothing);
      expect(find.byTooltip('Sao chép mật khẩu mới'), findsOneWidget);
      expect(find.byTooltip('Tạo mật khẩu khác'), findsOneWidget);
    },
  );

  testWidgets(
    'Group 6: PasswordGeneratorScreen switches 4 modes cleanly with zero overflow',
    (tester) async {
      await pumpViScreen(tester, const PasswordGeneratorScreen());
      // Short tab labels; default mode is Random.
      expect(find.text('Ngẫu nhiên'), findsOneWidget);
      expect(find.text('Cụm từ'), findsOneWidget);
      expect(find.text('Sao chép & Dùng mật khẩu'), findsOneWidget);
      expect(find.text('Chữ hoa'), findsOneWidget);

      await tester.tap(find.text('Cụm từ'));
      await tester.pump();
      expect(find.text('SỐ TỪ'), findsOneWidget);
      expect(find.text('Viết hoa chữ cái đầu'), findsOneWidget);

      await tester.tap(find.text('Ngẫu nhiên'));
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Tránh ký tự dễ nhầm'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text('Tránh ký tự dễ nhầm'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pump();
      await tester.tap(find.text('Dễ đọc'));
      await tester.pump();
      // Preset chip is label + value as separate texts.
      expect(find.text('Chuẩn'), findsOneWidget);
      expect(find.text('20'), findsWidgets);

      await tester.tap(find.text('Mã PIN'));
      await tester.pump();
      expect(find.text('ĐỘ DÀI'), findsOneWidget);
      expect(find.text('6 số'), findsWidgets);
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

      // Same weak password on a second login: weak + reused findings
      // (2 findings per affected login). Missing-2FA/passkey only
      // count once a remote scan knows the domain supports them.
      notifier.upsertItem(
        const VaultItem(
          id: 'wt-weak-3',
          kind: VaultItemKind.login,
          name: 'Weak Reused',
          username: 'weak2@example.com',
          password: '123',
        ),
      );

      final summary = notifier.computeWatchtower();
      final affected = summary.findings.map((f) => f.itemId).toSet().length;
      expect(summary.totalLogins, 3);
      expect(affected, 2);
      expect(summary.findings.length, greaterThan(affected));

      await pumpViScreen(
        tester,
        const WatchtowerScreen(),
        container: container,
      );
      // Header pill counts findings; audit row counts total issues.
      expect(
        find.text('${summary.findings.length} mục'),
        findsOneWidget,
      );
      expect(
        find.text('${summary.findings.length} cần sửa'),
        findsOneWidget,
      );

      await tester.tap(find.text('Quét lại'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(container.read(vaultStateProvider).activeItems.length, 3);
      // Header pill counts findings; audit row counts total issues.
      expect(
        find.text('${summary.findings.length} mục'),
        findsOneWidget,
      );
      expect(
        find.text('${summary.findings.length} cần sửa'),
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

      await tester.tap(find.text('Ngẫu nhiên'));
      await tester.pump();

      // Settle scroll before each tap: at 1.5x scale stale tap
      // coordinates land on a neighbouring charset chip.
      for (final label in ['Chữ hoa', 'Chữ thường', 'Ký tự']) {
        await tester.ensureVisible(find.text(label));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text(label));
        await tester.pump();
      }
      // Attempt to turn off the last remaining charset (Digits) -> must be ignored.
      await tester.ensureVisible(find.text('Chữ số'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Chữ số'));
      await tester.pump();

      await tester.ensureVisible(find.text('Tránh ký tự dễ nhầm'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Tránh ký tự dễ nhầm'));
      await tester.pump();
      await tester.ensureVisible(find.text('Không lặp ký tự liền kề'));
      await tester.pump(const Duration(milliseconds: 300));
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

      await pumpViRouterScreen(
        tester,
        const QrTotpScanScreen(),
        container: container,
      );
      expect(find.text('Quét mã QR 2FA'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pumpViRouterScreen(
        tester,
        const QrTotpLinkScreen(initialUri: '!!!invalid!!!'),
        container: container,
      );
      expect(find.text('Khóa 2FA hoặc URI không hợp lệ'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Tạo mục mới'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      final attachBtn = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Tạo mục mới'),
          matching: find.byType(FilledButton),
        ),
      );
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
      reason: 'lastError=${container.read(vaultPlusStateProvider).lastError}',
    );
    expect(container.read(vaultPlusStateProvider).isUnlocked, isTrue);
    expect(
      await notifier.resetVaultPlus(confirmPassphrase: 'Recovered-Pass-2026'),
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
      // Config check runs first (fail-closed unlock view while
      // unknown); local sandbox then resolves to onboarding.
      for (
        var i = 0;
        i < 50 && find.text('Két Cá Nhân Tách Biệt').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(find.text('Két Cá Nhân Tách Biệt'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Bỏ qua'));
      await tester.pump();
      expect(find.text('Khởi tạo SafeKey'), findsOneWidget);
      expect(find.text('Thiết lập Két Vault+'), findsOneWidget);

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
      // Acknowledgement is a custom check row, not CheckboxListTile.
      await tester.ensureVisible(
        find.text('Tôi đã sao lưu Khóa Khôi Phục ở nơi an toàn'),
      );
      await tester.tap(
        find.text('Tôi đã sao lưu Khóa Khôi Phục ở nơi an toàn'),
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Tiếp tục vào Vault+'));
      await tester.tap(find.text('Tiếp tục vào Vault+'));
      await tester.pump();

      // Storage hero has no title anymore (search + usage only).
      expect(find.text('Vault+'), findsWidgets);
      expect(find.text('0%'), findsOneWidget);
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

      // Camera route is a launcher: it pushes the real RAM camera
      // page (no camera on the test host -> honest error + retry).
      await pumpViRouterScreen(
        tester,
        const VaultPlusCameraScreen(),
        container: container,
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Không lưu tạm'), findsOneWidget);
      // No camera on the test host: init fails and offers retry.
      for (
        var i = 0;
        i < 50 && find.text('Thử lại').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(find.text('Thử lại'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pumpViScreen(
        tester,
        const VaultPlusSettingsScreen(),
        container: container,
      );
      expect(find.text('Cài đặt Vault+'), findsOneWidget);
      // Anti-screenshot toggle is gone from Settings; the security
      // toggles are biometric unlock + lockout on failed attempts.
      expect(find.text('Chống chụp màn hình'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Tạm khóa khi nhập sai'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text('Tạm khóa khi nhập sai'), findsOneWidget);
      expect(find.text('Mở khóa bằng vân tay'), findsWidgets);

      await pumpViScreen(
        tester,
        const VaultPlusChangePassphraseScreen(),
        container: container,
      );
      expect(find.text('Bật mở bằng mật khẩu chính'), findsOneWidget);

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
      expect(find.text('Tạm khóa 15 phút'), findsWidgets);
      expect(find.text('Thử quá nhiều lần'), findsOneWidget);
    },
  );

  test('Group 7 regression: biometric fails closed & respects cooldown, delete requires passphrase, PDF byteLength & folder rename guarded', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(vaultPlusStateProvider.notifier);

    expect(
      await notifier.setupPassphrase(
        'VaultPlus-Pass-2026',
        biometricEnabled: true,
      ),
      isTrue,
    );

    // PDF note update preserves original byteLength
    notifier.addEncryptedDocument(
      title: 'Passport.pdf',
      mimeType: 'application/pdf',
      plainBytes: Uint8List.fromList(List.filled(2048, 7)),
    );
    expect(
      container.read(vaultPlusStateProvider).documents.single.digestHex,
      hasLength(64),
      reason: 'Vault+ document digest must be SHA-256, not SHA-1',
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

    // Biometric fails closed when the fingerprint prompt fails
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('io.openvault.app/native'),
          (call) async => call.method == 'authenticateFingerprint'
              ? false
              : null,
        );
    notifier.lockSafe();
    expect(await notifier.unlockWithBiometrics(), isFalse);
    expect(container.read(vaultPlusStateProvider).isUnlocked, isFalse);

    // Biometric succeeds only when authenticated & not in cooldown
    expect(await notifier.unlockWithBiometrics(authenticated: true), isTrue);
    expect(container.read(vaultPlusStateProvider).isUnlocked, isTrue);

    // Permanent delete rejects empty/wrong passphrase while unlocked
    expect(await notifier.resetVaultPlus(confirmPassphrase: ''), isFalse);
    expect(
      await notifier.resetVaultPlus(confirmPassphrase: 'wrong-pass'),
      isFalse,
    );
    expect(container.read(vaultPlusStateProvider).isConfigured, isTrue);

    // Cooldown blocks biometric even if authenticated == true, and delete still requires passphrase
    notifier.lockSafe();
    for (int i = 0; i < 5; i++) {
      await notifier.unlockWithPassphrase('wrong-pass');
    }
    expect(container.read(vaultPlusStateProvider).isInCooldown, isTrue);
    expect(await notifier.unlockWithBiometrics(authenticated: true), isFalse);
    expect(container.read(vaultPlusStateProvider).isUnlocked, isFalse);
    expect(await notifier.resetVaultPlus(confirmPassphrase: ''), isFalse);
    expect(
      await notifier.resetVaultPlus(confirmPassphrase: 'wrong-pass'),
      isFalse,
    );
    expect(container.read(vaultPlusStateProvider).isConfigured, isTrue);

    // Real passphrase deletes Vault+ cleanly
    expect(
      await notifier.resetVaultPlus(confirmPassphrase: 'VaultPlus-Pass-2026'),
      isTrue,
      reason: 'lastError=${container.read(vaultPlusStateProvider).lastError}',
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
      expect(find.text('< 0.1%'), findsOneWidget);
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
      await tester.ensureVisible(ovIcon(Symbols.fingerprint).first);
      await tester.tap(ovIcon(Symbols.fingerprint).first);
      await tester.pump(const Duration(milliseconds: 200));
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
      expect(find.text('Mật khẩu chính không đúng.'), findsOneWidget);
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
      // Let staggered row entrance finish before swiping.
      await tester.pump(const Duration(milliseconds: 600));

      Future<void> swipeTrashRowLeft() async {
        final rect = tester.getRect(
          find.byKey(const ValueKey('trash-trash-reg-1')),
        );
        await tester.timedDragFrom(
          Offset(rect.left + 60, rect.center.dy),
          const Offset(-520, 0),
          const Duration(milliseconds: 300),
        );
        for (
          var i = 0;
          i < 30 &&
              find.text('Xóa vĩnh viễn mục này?').evaluate().isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      // Swipe left -> confirmation; Cancel keeps item.
      await swipeTrashRowLeft();
      expect(find.text('Xóa vĩnh viễn mục này?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(container.read(vaultStateProvider).trashedItems.length, 1);

      // Swipe left -> Confirm purges item.
      await swipeTrashRowLeft();
      await tester.tap(find.text('Xóa vĩnh viễn').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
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

      await tester.tap(ovIcon(Symbols.delete_sweep));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Dọn sạch thùng rác?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(vaultStateProvider).trashedItems.length, 1);

      await tester.tap(ovIcon(Symbols.delete_sweep));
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
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final authNotifier = container.read(authStateProvider.notifier);
      final signedIn = await tester.runAsync(
        () => authNotifier.signIn(
          serverUrl: 'local',
          email: 'groups.user@openvault.org',
          masterPassword: 'GroupsMaster!2026',
        ),
      );
      expect(signedIn, isTrue);
      expect(await authNotifier.setBiometricEnabled(true), isTrue);
      authNotifier.lockVault();
      expect(container.read(authStateProvider).isUnlocked, isFalse);

      await pumpViScreen(
        tester,
        UnlockScreen(biometricAuthenticator: (_) async => false),
        container: container,
      );
      await tester.tap(ovIcon(Symbols.fingerprint));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(container.read(authStateProvider).isUnlocked, isFalse);
      expect(
        find.text(
          'Xác thực sinh trắc học không thành công hoặc thiết bị không hỗ trợ.',
        ),
        findsOneWidget,
      );

      // Default UnlockScreen also fails closed when the system
      // fingerprint prompt fails.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('io.openvault.app/native'),
            (call) async => call.method == 'authenticateFingerprint'
                ? false
                : null,
          );
      await pumpViScreen(
        tester,
        const UnlockScreen(key: ValueKey('default-unlock')),
        container: container,
      );
      await tester.tap(ovIcon(Symbols.fingerprint).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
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
        // Let staggered entrance timers finish before next screen.
        await tester.pump(const Duration(milliseconds: 500));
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

      // 1. Sign-out lives on the Account screen now and requires
      // confirmation.
      await pumpViScreen(
        tester,
        const SettingsAccountScreen(),
        container: container,
      );
      await tester.scrollUntilVisible(
        find.text('Đăng xuất'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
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
      await tester.scrollUntilVisible(
        find.text('Khóa khôi phục'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.tap(find.text('Khóa khôi phục'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.text('Chưa có khóa khôi phục nào được tạo trên phiên này.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Tạo khóa mới'));
      for (
        var i = 0;
        i < 100 &&
            container.read(authStateProvider).recoveryKitCode == null;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(container.read(authStateProvider).recoveryKitCode, isNotNull);

      await tester.pump(const Duration(milliseconds: 500));
      await tester.ensureVisible(find.text('Sao chép'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Sao chép'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(container.read(clipboardCountdownProvider).isActive, isTrue);
      await tester.runAsync(
        () => container.read(clipboardCountdownProvider.notifier).clearNow(),
      );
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
        i < 300 && find.text('Xuất OVBK').evaluate().isEmpty;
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
        i < 300 && container.read(appSettingsProvider).localBackups.isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 250));
      expect(container.read(appSettingsProvider).localBackups.length, 1);
      // Export dialog pops once the backup is persisted; wait for it
      // so the swipe below reaches the backup row, not the barrier.
      for (
        var i = 0;
        i < 100 && find.text('Xuất OVBK').evaluate().isNotEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Xuất OVBK'), findsNothing);

      // Delete backup is swipe-left now and requires confirmation.
      final backupId =
          container.read(appSettingsProvider).localBackups.single.id;
      await tester.scrollUntilVisible(
        find.byKey(ValueKey(backupId)),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(find.byKey(ValueKey(backupId)));
      await tester.pump(const Duration(milliseconds: 300));
      final rowRect = tester.getRect(find.byKey(ValueKey(backupId)));
      await tester.timedDragFrom(
        Offset(rowRect.left + 60, rowRect.center.dy),
        const Offset(-520, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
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
      // onUnlocked fires after the autofill snapshot sync completes.
      for (var i = 0; i < 50 && unlockedCallbackCount == 0; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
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

  test('native autofill target always uses picker, web does not', () {
    expect(isNativeAutofillTarget(targetPackage: 'vn.example.app'), isTrue);
    expect(
      isNativeAutofillTarget(
        targetDomain: 'example.com',
        targetPackage: 'com.android.chrome',
      ),
      isFalse,
    );
    expect(isNativeAutofillTarget(), isFalse);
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

      // Biometric alone must not unlock a vault with no cached key:
      // enabling the toggle without a signed-in session fails closed.
      final auth = container.read(authStateProvider.notifier);
      await auth.setBiometricEnabled(true);
      final noKeyUnlock = await tester.runAsync(
        () => auth.unlockWithBiometrics(skipPromptForTest: true),
      );
      expect(noKeyUnlock, isFalse);
      expect(container.read(authStateProvider).isUnlocked, isFalse);

      // Real unlock path: sign in (caches the biometric key), lock,
      // then biometric-unlock with the prompt stubbed for the test.
      final signedIn = await tester.runAsync(
        () => auth.signIn(
          serverUrl: 'local',
          email: 'picker.user@openvault.org',
          masterPassword: 'PickerMaster!2026',
        ),
      );
      expect(signedIn, isTrue);
      await auth.setBiometricEnabled(true);
      auth.lockVault();
      expect(container.read(authStateProvider).isUnlocked, isFalse);
      final unlocked = await tester.runAsync(
        () => auth.unlockWithBiometrics(skipPromptForTest: true),
      );
      expect(unlocked, isTrue);
      expect(container.read(authStateProvider).isUnlocked, isTrue);

      // Locking wipes items from RAM; re-seed as the post-unlock sync
      // would, then test the lookalike phishing block.
      vault.upsertItem(
        const VaultItem(
          id: 'real-portal-1',
          kind: VaultItemKind.login,
          name: 'Real Portal',
          username: 'u@portal.org',
          password: 'PortalPass!2026',
          uris: ['https://portal.org/login'],
        ),
      );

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
