import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_screens.dart';
import '../../features/autofill/autofill_passkey_screens.dart';
import '../../features/generator/password_generator_screen.dart';
import '../../features/home/favorites_list_screen.dart';
import '../../features/home/home_bento_screen.dart';
import '../../features/home/search_screen.dart';
import '../../features/items/item_detail_screen.dart';
import '../../features/items/item_editor_screen.dart';
import '../../features/items/new_item_picker_sheet.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/onboarding/splash_screen.dart';
import '../../features/settings/settings_screens.dart';
import '../../features/totp/totp_screens.dart';
import '../../features/tour/tour_specs.dart';
import '../../features/vault/sync_conflict_screen.dart';
import '../../features/vault/vault_bento_screen.dart';
import '../../features/vault_plus/vault_plus_screen.dart';
import '../../features/vault_plus/vault_plus_subscreens.dart';
import '../../features/watchtower/watchtower_screen.dart';
import '../data/vault_item_models.dart';
import '../data/vault_repository.dart';
import '../theme/ov_theme.dart';
import '../widgets/adaptive_scaffold.dart';
import '../widgets/floating_pill_nav_bar.dart';
import '../widgets/tour_coachmark_overlay.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final initialRoute = startTabRoute(ref.read(appSettingsProvider).startTab);
  return GoRouter(
    initialLocation: initialRoute,
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/auth/login',
        builder: (context, state) => const LoginRegisterScreen(
          initialRegister: false,
        ),
      ),
      GoRoute(
        path: '/auth/register',
        builder: (context, state) => const LoginRegisterScreen(
          initialRegister: true,
        ),
      ),
      GoRoute(
        path: '/auth/unlock',
        builder: (context, state) => const UnlockScreen(),
      ),
      GoRoute(
        path: '/auth/recovery',
        builder: (context, state) => const ForgotPasswordRecoveryScreen(),
      ),
      GoRoute(
        path: '/home',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: _ShellTabScaffold(tab: MainTab.home),
        ),
      ),
      GoRoute(
        path: '/vault-plus',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: _ShellTabScaffold(tab: MainTab.vaultPlus),
        ),
      ),
      GoRoute(
        path: '/items',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: _ShellTabScaffold(tab: MainTab.items),
        ),
      ),
      GoRoute(
        path: '/items/types',
        builder: (context, state) => const AllItemTypesScreen(),
      ),
      GoRoute(
        path: '/items/pins',
        builder: (context, state) => const CustomizePinnedKindsScreen(),
      ),
      GoRoute(
        path: '/items/folder/:id',
        builder: (context, state) => VaultFolderDetailScreen(
          folderId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/items/category/:kind',
        builder: (context, state) => VaultCategoryListScreen(
          kind: VaultItemKind.fromWireId(state.pathParameters['kind']),
        ),
      ),
      GoRoute(
        path: '/items/trash',
        builder: (context, state) => const VaultTrashScreen(),
      ),
      GoRoute(
        path: '/items/new',
        builder: (context, state) {
          final kindParam = state.uri.queryParameters['kind'];
          return ItemEditorScreen(
            initialKind: VaultItemKind.fromWireId(kindParam),
          );
        },
      ),
      GoRoute(
        path: '/items/detail/:id',
        builder: (context, state) => ItemDetailScreen(
          itemId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/items/edit/:id',
        builder: (context, state) => ItemEditorScreen(
          itemId: state.pathParameters['id'],
        ),
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) => const VaultSearchScreen(),
      ),
      GoRoute(
        path: '/favorites',
        builder: (context, state) => const FavoritesListScreen(),
      ),
      GoRoute(
        path: '/conflicts',
        builder: (context, state) => const SyncConflictScreen(),
      ),
      GoRoute(
        path: '/totp',
        builder: (context, state) => const TotpHubScreen(),
      ),
      GoRoute(
        path: '/totp/scan',
        builder: (context, state) => QrTotpScanScreen(
          targetItemId: state.uri.queryParameters['itemId'],
        ),
      ),
      GoRoute(
        path: '/totp/link',
        builder: (context, state) => QrTotpLinkScreen(
          initialUri: state.uri.queryParameters['uri'],
          targetItemId: state.uri.queryParameters['itemId'],
        ),
      ),
      GoRoute(
        path: '/watchtower',
        builder: (context, state) => const WatchtowerScreen(),
      ),
      GoRoute(
        path: '/watchtower/remediate/:itemId',
        builder: (context, state) => WatchtowerRemediateScreen(
          itemId: state.pathParameters['itemId'] ?? '',
          issueKind: state.uri.queryParameters['kind'],
        ),
      ),
      GoRoute(
        path: '/generator',
        builder: (context, state) => const PasswordGeneratorScreen(),
      ),
      GoRoute(
        path: '/vault-plus/camera',
        builder: (context, state) => const VaultPlusCameraScreen(),
      ),
      GoRoute(
        path: '/vault-plus/pick/:mode',
        builder: (context, state) => VaultPlusMediaPickerScreen(
          mode: state.pathParameters['mode'] ?? 'photo',
        ),
      ),
      GoRoute(
        path: '/vault-plus/settings',
        builder: (context, state) => const VaultPlusSettingsScreen(),
      ),
      GoRoute(
        path: '/vault-plus/change-passphrase',
        builder: (context, state) => const VaultPlusChangePassphraseScreen(),
      ),
      GoRoute(
        path: '/vault-plus/recovery-key',
        builder: (context, state) => const VaultPlusEmergencyKeyScreen(),
      ),
      GoRoute(
        path: '/vault-plus/recover',
        builder: (context, state) => const VaultPlusRecoverScreen(),
      ),
      GoRoute(
        path: '/vault-plus/delete',
        builder: (context, state) => const VaultPlusDeleteScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsHubScreen(),
      ),
      GoRoute(
        path: '/settings/:section',
        builder: (context, state) => SettingsDetailScreen(
          sectionName: state.pathParameters['section'] ?? 'general',
        ),
      ),
      GoRoute(
        path: '/autofill/picker',
        builder: (context, state) => AutofillPickerScreen(
          targetDomain: state.uri.queryParameters['domain'],
          targetPackage: state.uri.queryParameters['package'],
        ),
      ),
      GoRoute(
        path: '/autofill/unlock',
        builder: (context, state) => AutofillQuickUnlockScreen(
          targetDomain: state.uri.queryParameters['domain'],
        ),
      ),
      GoRoute(
        path: '/autofill/save',
        builder: (context, state) => AutofillSavePasswordScreen(
          initialDomain: state.uri.queryParameters['domain'],
          initialUsername: state.uri.queryParameters['username'],
        ),
      ),
      GoRoute(
        path: '/autofill/passkey',
        builder: (context, state) => const PasskeyProviderEntryScreen(),
      ),
      GoRoute(
        path: '/autofill/phishing',
        builder: (context, state) => AntiPhishingWarningScreen(
          suspiciousDomain: state.uri.queryParameters['suspicious'],
          savedDomain: state.uri.queryParameters['saved'],
        ),
      ),
    ],
  );
});

class _ShellTabScaffold extends ConsumerWidget {
  const _ShellTabScaffold({required this.tab});

  final MainTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bgMode = ref.watch(dynamicBackgroundProvider);
    final bgEnabled = ref.watch(dynamicBgEnabledProvider);
    final auth = ref.watch(authStateProvider);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';

    final body = switch (tab) {
      MainTab.home => const HomeBentoScreen(),
      MainTab.vaultPlus => const VaultPlusScreen(),
      MainTab.items => const VaultBentoScreen(),
    };

    final showMobileTour = tab == MainTab.home &&
        auth.isAuthenticated &&
        !auth.mobileTourSeen;

    return AdaptiveScaffold(
      selectedTab: tab,
      backgroundMode: bgMode,
      backgroundEnabled: bgEnabled,
      onSelectTab: (next) {
        if (tab == MainTab.vaultPlus && next != MainTab.vaultPlus) {
          final safe = ref.read(vaultPlusStateProvider);
          if (safe.isUnlocked && safe.lockOnExit) {
            ref.read(vaultPlusStateProvider.notifier).lockSafe();
          }
        }
        switch (next) {
          case MainTab.home:
            context.go('/home');
          case MainTab.vaultPlus:
            context.go('/vault-plus');
          case MainTab.items:
            context.go('/items');
        }
      },
      onNewItem: () {
        showNewItemPickerSheet(context);
      },
      onTriggerQuickAction: (action) {
        switch (action) {
          case QuickMenuAction.lock:
            ref.read(authStateProvider.notifier).lockVault();
            context.go('/auth/unlock');
          case QuickMenuAction.generator:
            context.push('/generator');
          case QuickMenuAction.qrScanner:
            context.push('/totp/link');
          case QuickMenuAction.settings:
            context.push('/settings');
        }
      },
      body: body,
      tourOverlay: showMobileTour
          ? TourCoachmarkOverlay(
              steps: OpenVaultTourSpecs.mobileTour(isVi),
              onComplete: () =>
                  ref.read(authStateProvider.notifier).markMobileTourSeen(true),
              onSkip: () =>
                  ref.read(authStateProvider.notifier).markMobileTourSeen(true),
            )
          : null,
    );
  }
}
