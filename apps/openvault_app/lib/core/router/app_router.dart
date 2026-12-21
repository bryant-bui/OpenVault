import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/l10n_ext.dart';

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
import '../../features/vault_plus/vault_plus_sheets.dart';
import '../../features/vault_plus/vault_plus_subscreens.dart';
import '../../features/watchtower/watchtower_screen.dart';
import '../data/vault_item_models.dart';
import '../data/vault_repository.dart';
import '../theme/ov_theme.dart';
import '../widgets/adaptive_scaffold.dart';
import '../widgets/floating_pill_nav_bar.dart';
import '../widgets/ov_animations.dart';
import '../widgets/tour_coachmark_overlay.dart';
import '../widgets/vault_door_reveal.dart';
import 'tab_back_stack.dart';

/// Standard pushed route: fade + slight slide-up + subtle scale
/// (see [OvPageTransition]). Reverse plays the same transition backwards.
CustomTransitionPage<void> _ovPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: OvPageTransition.duration,
    reverseTransitionDuration: OvPageTransition.reverseDuration,
    transitionsBuilder: OvPageTransition.build,
    child: child,
  );
}

/// Fade-only route for splash / onboarding / auth.
CustomTransitionPage<void> _ovFadePage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: OvPageTransition.fadeDuration,
    reverseTransitionDuration: OvPageTransition.fadeDuration,
    transitionsBuilder: OvPageTransition.buildFade,
    child: child,
  );
}

/// Resolves the cold-start route: onboarding/login when unauthenticated,
/// unlock when authenticated-but-locked, and the configured start tab once unlocked.
String resolveAuthInitialRoute(AuthState auth, String startTab) {
  if (!auth.isAuthenticated) {
    return auth.onboardingCompleted ? '/auth/login' : '/onboarding';
  }
  if (!auth.isUnlocked) {
    return '/auth/unlock';
  }
  return startTabRoute(startTab);
}

const _publicUnauthRoutes = <String>{
  '/splash',
  '/onboarding',
  '/auth/login',
  '/auth/register',
  '/auth/recovery',
};

const _lockedAllowedRoutes = <String>{
  '/splash',
  '/auth/unlock',
  '/auth/login',
  '/auth/register',
  '/auth/recovery',
};

/// Cold start from a system credential/autofill flow goes straight
/// to that route: showing splash/logo first reads as a black/white
/// intermediate screen before the fingerprint prompt.
String _initialLocation() {
  try {
    final route = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    if (route.startsWith('/autofill/')) return route;
  } catch (_) {
    // No binding yet (tests): normal splash start.
  }
  return '/splash';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ValueNotifier<int>(0);
  ref.listen<AuthState>(authStateProvider, (_, _) {
    refreshListenable.value++;
  });
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    initialLocation: _initialLocation(),
    refreshListenable: refreshListenable,
    // Unknown locations (e.g. a stale external deep link) must never
    // surface a GoException screen; splash re-resolves auth state.
    errorBuilder: (context, state) => const SplashScreen(),
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      final loc = state.matchedLocation;
      if (loc.startsWith('/autofill/')) return null;
      if (loc == '/splash') return null;

      if (!auth.isAuthenticated) {
        if (_publicUnauthRoutes.contains(loc)) return null;
        return auth.onboardingCompleted ? '/auth/login' : '/onboarding';
      }
      if (!auth.isUnlocked) {
        if (_lockedAllowedRoutes.contains(loc)) return null;
        return '/auth/unlock';
      }
      if (_lockedAllowedRoutes.contains(loc) || loc == '/onboarding') {
        return startTabRoute(ref.read(appSettingsProvider).startTab);
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        pageBuilder: (context, state) =>
            _ovFadePage(state, const SplashScreen()),
      ),
      GoRoute(
        path: '/onboarding',
        pageBuilder: (context, state) =>
            _ovFadePage(state, const OnboardingScreen()),
      ),
      // Replay of the welcome tour from Settings > About while
      // unlocked. Separate from '/onboarding', which the redirect
      // above bounces to the start tab once unlocked (that bounce
      // is why "Xem lại hướng dẫn chào mừng" appeared to do
      // nothing). Locked/signed-out users are still redirected
      // away by the guards above.
      GoRoute(
        path: '/welcome-tour',
        pageBuilder: (context, state) =>
            _ovFadePage(state, const OnboardingScreen(replay: true)),
      ),
      GoRoute(
        path: '/auth/login',
        // Longer fade gives the Splash logo Hero time to fly into
        // the login header (112 -> 80) instead of snapping.
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 620),
          reverseTransitionDuration: OvPageTransition.fadeDuration,
          transitionsBuilder: OvPageTransition.buildFade,
          child: const LoginRegisterScreen(initialRegister: false),
        ),
      ),
      GoRoute(
        path: '/auth/register',
        pageBuilder: (context, state) => _ovFadePage(
          state,
          const LoginRegisterScreen(initialRegister: true),
        ),
      ),
      GoRoute(
        path: '/auth/unlock',
        // Longer fade gives the Splash logo Hero time to fly into
        // the unlock emblem instead of snapping (cold start lands
        // here, not on Login).
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 620),
          reverseTransitionDuration: OvPageTransition.fadeDuration,
          transitionsBuilder: OvPageTransition.buildFade,
          child: const UnlockScreen(),
        ),
      ),
      GoRoute(
        path: '/auth/recovery',
        pageBuilder: (context, state) =>
            _ovFadePage(state, const ForgotPasswordRecoveryScreen()),
      ),
      // Persistent shell for the 3 root tabs so mid-screen horizontal swipe
      // slides live pages pixel-for-pixel while preserving scroll, filters,
      // Vault+ unlock state, and one continuous Liquid Glass nav bar.
      ShellRoute(
        builder: (context, state, child) {
          final tab = switch (state.uri.path) {
            '/vault-plus' => MainTab.vaultPlus,
            '/items' => MainTab.items,
            _ => MainTab.home,
          };
          // Wrap the tab shell in OvSheetUnderlayEffect so Add sheets and all
          // other sheets opened from Home/Vault+/Kho shrink/blur/dim the page
          // identically to _ovPage routes. Keep `child` mounted offstage inside
          // _ShellTabScaffold so GoRouterDelegate._findCurrentNavigators() never
          // hits a null shell NavigatorState on system/predictive Back.
          return OvSheetUnderlayEffect(
            child: _ShellTabScaffold(tab: tab, shellChild: child),
          );
        },
        routes: [
          GoRoute(
            path: '/home',
            pageBuilder: (context, state) => const NoTransitionPage<void>(
              key: ValueKey('tab-home'),
              child: SizedBox.shrink(),
            ),
          ),
          GoRoute(
            path: '/vault-plus',
            pageBuilder: (context, state) => const NoTransitionPage<void>(
              key: ValueKey('tab-vaultPlus'),
              child: SizedBox.shrink(),
            ),
          ),
          GoRoute(
            path: '/items',
            pageBuilder: (context, state) => const NoTransitionPage<void>(
              key: ValueKey('tab-items'),
              child: SizedBox.shrink(),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/items/types',
        pageBuilder: (context, state) =>
            _ovPage(state, const AllItemTypesScreen()),
      ),
      GoRoute(
        path: '/items/pins',
        pageBuilder: (context, state) =>
            _ovPage(state, const CustomizePinnedKindsScreen()),
      ),
      GoRoute(
        path: '/items/folder/:id',
        pageBuilder: (context, state) => _ovPage(
          state,
          VaultFolderDetailScreen(folderId: state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/items/category/:kind',
        pageBuilder: (context, state) => _ovPage(
          state,
          VaultCategoryListScreen(
            kind: VaultItemKind.fromWireId(state.pathParameters['kind']),
          ),
        ),
      ),
      GoRoute(
        path: '/items/trash',
        pageBuilder: (context, state) =>
            _ovPage(state, const VaultTrashScreen()),
      ),
      GoRoute(
        path: '/items/new',
        pageBuilder: (context, state) {
          final kindParam = state.uri.queryParameters['kind'];
          return _ovPage(
            state,
            ItemEditorScreen(initialKind: VaultItemKind.fromWireId(kindParam)),
          );
        },
      ),
      GoRoute(
        path: '/items/detail/:id',
        pageBuilder: (context, state) => _ovPage(
          state,
          ItemDetailScreen(itemId: state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/items/edit/:id',
        pageBuilder: (context, state) => _ovPage(
          state,
          ItemEditorScreen(itemId: state.pathParameters['id']),
        ),
      ),
      GoRoute(
        path: '/search',
        pageBuilder: (context, state) =>
            _ovPage(state, const VaultSearchScreen()),
      ),
      GoRoute(
        path: '/favorites',
        pageBuilder: (context, state) =>
            _ovPage(state, const FavoritesListScreen()),
      ),
      GoRoute(
        path: '/conflicts',
        pageBuilder: (context, state) =>
            _ovPage(state, const SyncConflictScreen()),
      ),
      GoRoute(
        path: '/totp',
        pageBuilder: (context, state) => _ovPage(state, const TotpHubScreen()),
      ),
      GoRoute(
        path: '/totp/scan',
        pageBuilder: (context, state) => _ovPage(
          state,
          QrTotpScanScreen(targetItemId: state.uri.queryParameters['itemId']),
        ),
      ),
      GoRoute(
        path: '/totp/link',
        pageBuilder: (context, state) => _ovPage(
          state,
          QrTotpLinkScreen(
            initialUri: state.uri.queryParameters['uri'],
            targetItemId: state.uri.queryParameters['itemId'],
          ),
        ),
      ),
      GoRoute(
        path: '/watchtower',
        pageBuilder: (context, state) => _ovPage(
          state,
          WatchtowerScreen(initialFilter: state.uri.queryParameters['filter']),
        ),
      ),
      GoRoute(
        path: '/watchtower/remediate/:itemId',
        pageBuilder: (context, state) => _ovPage(
          state,
          WatchtowerRemediateScreen(
            itemId: state.pathParameters['itemId'] ?? '',
            issueKind: state.uri.queryParameters['kind'],
          ),
        ),
      ),
      GoRoute(
        path: '/generator',
        pageBuilder: (context, state) =>
            _ovPage(state, const PasswordGeneratorScreen()),
      ),
      GoRoute(
        path: '/vault-plus/camera',
        pageBuilder: (context, state) =>
            _ovPage(state, const VaultPlusCameraScreen()),
      ),
      GoRoute(
        path: '/vault-plus/pick/:mode',
        pageBuilder: (context, state) => _ovPage(
          state,
          VaultPlusMediaPickerScreen(
            mode: state.pathParameters['mode'] ?? 'photo',
          ),
        ),
      ),
      GoRoute(
        path: '/vault-plus/settings',
        pageBuilder: (context, state) =>
            _ovPage(state, const VaultPlusSettingsScreen()),
      ),
      GoRoute(
        path: '/vault-plus/change-passphrase',
        pageBuilder: (context, state) =>
            _ovPage(state, const VaultPlusChangePassphraseScreen()),
      ),
      GoRoute(
        path: '/vault-plus/recovery-key',
        pageBuilder: (context, state) =>
            _ovPage(state, const VaultPlusEmergencyKeyScreen()),
      ),
      GoRoute(
        path: '/vault-plus/recover',
        pageBuilder: (context, state) =>
            _ovPage(state, const VaultPlusRecoverScreen()),
      ),
      GoRoute(
        path: '/vault-plus/delete',
        pageBuilder: (context, state) =>
            _ovPage(state, const VaultPlusDeleteScreen()),
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (context, state) =>
            _ovPage(state, const SettingsHubScreen()),
      ),
      GoRoute(
        path: '/settings/:section',
        pageBuilder: (context, state) => _ovPage(
          state,
          SettingsDetailScreen(
            sectionName: state.pathParameters['section'] ?? 'general',
          ),
        ),
      ),
      GoRoute(
        path: '/autofill/picker',
        pageBuilder: (context, state) => _ovPage(
          state,
          AutofillPickerScreen(
            targetDomain: state.uri.queryParameters['domain'],
            targetPackage: state.uri.queryParameters['package'],
            authToken: state.uri.queryParameters['token'],
          ),
        ),
      ),
      // System-auth gate: no page to tap through, it fires the
      // Android biometric prompt on entry (master password only as
      // fallback). The old quick-unlock page/route are gone;
      // MainActivity maps legacy intents here.
      GoRoute(
        path: '/autofill/auth',
        pageBuilder: (context, state) => _ovFadePage(
          state,
          AutofillUnlockGateScreen(
            targetDomain: state.uri.queryParameters['domain'],
            targetPackage: state.uri.queryParameters['package'],
            origin: state.uri.queryParameters['origin'] ?? 'internal',
            authToken: state.uri.queryParameters['token'],
            external: state.uri.queryParameters['external'] == '1',
          ),
        ),
      ),
      GoRoute(
        path: '/autofill/save',
        pageBuilder: (context, state) => _ovPage(
          state,
          AutofillSavePasswordScreen(
            initialDomain: state.uri.queryParameters['domain'],
            initialUsername: state.uri.queryParameters['username'],
          ),
        ),
      ),
      GoRoute(
        path: '/autofill/passkey',
        pageBuilder: (context, state) =>
            _ovPage(state, const PasskeyProviderEntryScreen()),
      ),
      GoRoute(
        path: '/autofill/phishing',
        pageBuilder: (context, state) => _ovPage(
          state,
          AntiPhishingWarningScreen(
            suspiciousDomain: state.uri.queryParameters['suspicious'],
            savedDomain: state.uri.queryParameters['saved'],
            external: state.uri.queryParameters['external'] == '1',
          ),
        ),
      ),
    ],
  );
});

class _ShellTabScaffold extends ConsumerStatefulWidget {
  const _ShellTabScaffold({required this.tab, required this.shellChild});

  final MainTab tab;
  final Widget shellChild;

  @override
  ConsumerState<_ShellTabScaffold> createState() => _ShellTabScaffoldState();
}

class _ShellTabScaffoldState extends ConsumerState<_ShellTabScaffold> {
  bool _showDoorReveal = false;

  /// Mobile tour position survives the tab switches the tour itself
  /// makes (step 5/6 on Vault+, step 9 on Kho, the rest on Home).
  static int _mobileTourIndex = 0;

  @override
  void initState() {
    super.initState();
    if (vaultDoorRevealPending) {
      vaultDoorRevealPending = false;
      _showDoorReveal = true;
    }
    // Tabs are sibling routes switched with go(), so the system
    // back swipe has no Navigator history to walk and used to
    // exit the app from Vault+/Kho. Record the visit order;
    // the door reveal marks a fresh unlock, which resets it.
    TabBackStack.visit(widget.tab, freshUnlock: _showDoorReveal);
  }

  @override
  void didUpdateWidget(covariant _ShellTabScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      TabBackStack.visit(widget.tab);
    }
  }

  static String _tabRoute(MainTab tab) => switch (tab) {
    MainTab.home => '/home',
    MainTab.vaultPlus => '/vault-plus',
    MainTab.items => '/items',
  };

  // Vault+ stays unlocked while switching tabs (Bùi 2026-12-19):
  // it only locks via the explicit lock button, the auto-lock
  // timer, sign-out, or when the app process fully exits.

  /// System back at a tab root: walk the tab history backwards,
  /// landing on Home last; only back on Home (empty history)
  /// exits, which PopScope lets through via canPop.
  void _handleTabBack() {
    // Inside a Vault+ folder, back (swipe or system) returns to the
    // Vault+ list first, preserving unlocked state/filter/view mode;
    // only the next back walks the tab history to Home.
    final safe = ref.read(vaultPlusStateProvider);
    final notifier = ref.read(vaultPlusStateProvider.notifier);
    // One level at a time: search closes first, then the open
    // folder, then the label filter; only then tab history.
    if (widget.tab == MainTab.vaultPlus &&
        safe.isUnlocked &&
        (notifier.onBackPressed?.call() ?? false)) {
      return;
    }
    switch (vaultPlusBackAction(
      tab: widget.tab,
      isUnlocked: safe.isUnlocked,
      searchActive: false,
      selectedLabel: safe.selectedLabel,
      selectedFolder: safe.selectedFolder,
    )) {
      case VaultPlusBackAction.closeFolder:
        notifier.setSelectedFolder(null);
        return;
      case VaultPlusBackAction.clearLabel:
        notifier.setSelectedLabel(null);
        return;
      case VaultPlusBackAction.closeSearch:
      case VaultPlusBackAction.none:
        break;
    }
    final target = TabBackStack.backTarget(widget.tab);
    if (target == null || target == widget.tab) return;
    context.go(_tabRoute(target));
  }

  static Widget _buildTabBody(MainTab t) => switch (t) {
    MainTab.home => const HomeBentoScreen(),
    MainTab.vaultPlus => const VaultPlusScreen(),
    MainTab.items => const VaultBentoScreen(),
  };

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final bgMode = ref.watch(dynamicBackgroundProvider);
    final bgEnabled = ref.watch(dynamicBgEnabledProvider);
    final auth = ref.watch(authStateProvider);

    final showMobileTour = auth.isAuthenticated && !auth.mobileTourSeen;

    final scaffold = AdaptiveScaffold(
      selectedTab: tab,
      backgroundMode: bgMode,
      backgroundEnabled: bgEnabled,
      onSelectTab: (next) {
        context.go(_tabRoute(next));
      },
      onNewItem: () {
        if (tab == MainTab.vaultPlus) {
          // Stitch Vault+ · Add Document (Light): the + button in Vault+
          // adds documents, not regular vault items. Only when unlocked;
          // while locked the unlock screen is already showing.
          if (ref.read(vaultPlusStateProvider).isUnlocked) {
            showVaultPlusAddDocumentSheet(context, ref: ref);
          }
          return;
        }
        showNewItemPickerSheet(context);
      },
      body: _buildTabBody(tab),
      tabBodyBuilder: _buildTabBody,
      tourOverlay: showMobileTour
          ? TourCoachmarkOverlay(
              steps: OpenVaultTourSpecs.mobileTour(context.l10n),
              initialIndex: _mobileTourIndex,
              onIndexChanged: (next) {
                _mobileTourIndex = next;
                // Step 5 (index 4) navigates to the Vault+ tab and
                // step 6 stays there for the + button; step 9
                // (index 8) goes to the Kho tab folders; every
                // other step lives on Home.
                final target = switch (next) {
                  4 || 5 => MainTab.vaultPlus,
                  8 => MainTab.items,
                  _ => MainTab.home,
                };
                if (target != tab) context.go(_tabRoute(target));
              },
              onComplete: () {
                _mobileTourIndex = 0;
                ref.read(authStateProvider.notifier).markMobileTourSeen(true);
                if (tab != MainTab.home) context.go(_tabRoute(MainTab.home));
              },
              onSkip: () {
                _mobileTourIndex = 0;
                ref.read(authStateProvider.notifier).markMobileTourSeen(true);
                if (tab != MainTab.home) context.go(_tabRoute(MainTab.home));
              },
            )
          : null,
    );
    final content = !_showDoorReveal
        ? scaffold
        : Stack(
            fit: StackFit.expand,
            children: [
              scaffold,
              VaultDoorRevealOverlay(
                onFinished: () {
                  if (mounted) setState(() => _showDoorReveal = false);
                },
              ),
            ],
          );
    // Pushed pages/sheets above the tab pop first as usual;
    // this only intercepts back at the tab root itself.
    // Mount ShellRoute's nested Navigator offstage (no focus/semantics) so
    // GoRouter's popRoute() sees a live NavigatorState instead of throwing.
    return PopScope(
      canPop: TabBackStack.canExit(tab),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleTabBack();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: true,
            child: ExcludeSemantics(
              child: ExcludeFocus(child: widget.shellChild),
            ),
          ),
          content,
        ],
      ),
    );
  }
}
