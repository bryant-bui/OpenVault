import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'l10n/app_localizations.dart';
import 'core/data/vault_repository.dart';
import 'core/platform/native_android_bridge.dart';
import 'core/router/app_router.dart';
import 'core/theme/ov_theme.dart';

class OpenVaultApp extends ConsumerStatefulWidget {
  const OpenVaultApp({super.key});

  @override
  ConsumerState<OpenVaultApp> createState() => _OpenVaultAppState();
}

class _OpenVaultAppState extends ConsumerState<OpenVaultApp>
    with WidgetsBindingObserver {
  Timer? _autoLockTimer;
  DateTime? _backgroundedAt;
  DateTime _lastActivityReset = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Native -> Dart: Credential Manager activities persist through
    // the vault repository before returning a credential to the
    // relying party; MainActivity forwards autofill/passkey routes
    // so the picker/auth-gate/save/phishing screens are reached
    // from real native flows, not only from Settings.
    NativeAndroidBridge.registerNativeRequestHandler((method, args) async {
      final vault = ref.read(vaultStateProvider.notifier);
      switch (method) {
        case 'persistPasskey':
          return vault.persistNativePasskey(args);
        case 'persistPasskeyCounter':
          return vault.persistNativePasskeyCounter(
            args['credentialId']?.toString() ?? '',
            (args['counter'] as num?)?.toInt() ?? 0,
          );
        case 'persistPasswordCredential':
          return vault.persistNativePassword(args);
        case 'openRoute':
          return _openNativeRoute(args['route']?.toString() ?? '');
        default:
          return null;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final route = await NativeAndroidBridge.consumePendingRoute();
      if (!mounted || route == null || route.isEmpty) return;
      _openNativeRoute(route);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoLockTimer?.cancel();
    super.dispose();
  }

  /// Auto-lock enforcement for the Settings timeout
  /// (`auth.autoLockMinutes`): 0 = lock as soon as the app is
  /// backgrounded, >0 = lock after that many minutes without a
  /// pointer-down, counting time spent in the background. Previously
  /// the setting was only persisted and never acted on.
  void _scheduleAutoLock([Duration? after]) {
    _autoLockTimer?.cancel();
    final auth = ref.read(authStateProvider);
    if (!auth.isUnlocked || auth.autoLockMinutes <= 0) return;
    _autoLockTimer = Timer(
      after ?? Duration(minutes: auth.autoLockMinutes),
      () {
        if (mounted) ref.read(authStateProvider.notifier).lockVault();
      },
    );
  }

  void _noteUserActivity() {
    final now = DateTime.now();
    // Throttle timer churn from frequent taps; 20s granularity is
    // far below the shortest (1 minute) timeout.
    if (now.difference(_lastActivityReset) < const Duration(seconds: 20)) {
      return;
    }
    _lastActivityReset = now;
    _scheduleAutoLock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final auth = ref.read(authStateProvider);
    if (!auth.isUnlocked) return;
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        // Not `inactive`: biometric prompts / notification shade
        // pass through it and must not lock the vault mid-unlock.
        _backgroundedAt = DateTime.now();
        _autoLockTimer?.cancel();
        if (auth.autoLockMinutes <= 0) {
          ref.read(authStateProvider.notifier).lockVault();
        }
      case AppLifecycleState.resumed:
        final since = _backgroundedAt;
        _backgroundedAt = null;
        if (since == null || auth.autoLockMinutes <= 0) return;
        final elapsed = DateTime.now().difference(since);
        final limit = Duration(minutes: auth.autoLockMinutes);
        if (elapsed >= limit) {
          ref.read(authStateProvider.notifier).lockVault();
        } else {
          _scheduleAutoLock(limit - elapsed);
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Only known native routes are pushed; anything else (stale or
  /// malformed deep links) is ignored instead of throwing a
  /// GoException. Legacy /autofill/unlock maps to the auth gate.
  bool _openNativeRoute(String route) {
    var uri = Uri.tryParse(route);
    if (uri == null) return false;
    if (uri.path == '/autofill/unlock') {
      uri = uri.replace(
        path: '/autofill/auth',
        queryParameters: {
          ...uri.queryParameters,
          'origin': uri.queryParameters['origin'] ?? 'credential',
          'external': '1',
        },
      );
    }
    const allowed = {
      '/autofill/auth',
      '/autofill/picker',
      '/autofill/save',
      '/autofill/passkey',
      '/autofill/phishing',
    };
    if (!allowed.contains(uri.path) && !uri.path.startsWith('/settings')) {
      return false;
    }
    final router = ref.read(appRouterProvider);
    // Cold start may already be on this exact external route
    // (initialLocation); pushing again would stack a second gate.
    if (router.state.uri.toString() == uri.toString()) return true;
    router.push(uri.toString());
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final accent = ref.watch(accentPresetProvider);
    final locale = ref.watch(appLocaleProvider);
    final router = ref.watch(appRouterProvider);
    // Autofill SaveInfo captures wait in native RAM. The system
    // save dialog already confirmed, so after a normal unlock the
    // auth gate persists it directly (save form only if the site is
    // unknown or the save fails). Never interrupt an autofill /
    // credential flow already on screen.
    ref.listen<AuthState>(authStateProvider, (prev, next) {
      // (Re)arm auto-lock on unlock and on timeout changes; disarm
      // on lock/sign-out (the scheduler no-ops while locked).
      if (next.isUnlocked != prev?.isUnlocked ||
          next.autoLockMinutes != prev?.autoLockMinutes) {
        _lastActivityReset = DateTime.now();
        _scheduleAutoLock();
      }
      if (next.isUnlocked && !(prev?.isUnlocked ?? false)) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final loc = ref.read(appRouterProvider).state.matchedLocation;
          if (loc.startsWith('/autofill/')) return;
          if (await NativeAndroidBridge.hasPendingAutofillSave()) {
            if (mounted) {
              ref.read(appRouterProvider).push('/autofill/auth?origin=save');
            }
          }
        });
      }
    });

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      theme: OpenVaultTheme.light(accent: accent),
      themeMode: ThemeMode.light,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: router,
      // Any pointer-down counts as activity for auto-lock. The
      // AnnotatedRegion reasserts dark system icons on the light UI
      // (Android dark mode otherwise flips them white/invisible);
      // screens with a dark surface (camera/QR) can still override
      // it with their own nested AnnotatedRegion.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.dark,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarContrastEnforced: false,
        ),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _noteUserActivity(),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
