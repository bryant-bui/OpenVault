import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_repository.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../l10n/app_localizations.dart';

/// 1:1 Stitch Splash Screen (`SPLASH.html` / `Splash Screen — Liquid Glass (Light)`).
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(_route());
  }

  Future<void> _route() async {
    final started = DateTime.now();
    await ref.read(authStateProvider.notifier).prefsReady;
    final elapsed = DateTime.now().difference(started);
    // The Flutter logo below sits exactly where the native Android
    // splash logo was (112dp, centred), so it reads as the same
    // logo continuing — not a third logo — then Hero flies it into
    // the unlock emblem / login header. Keep the hold brief.
    const minShow = Duration(milliseconds: 550);
    if (elapsed < minShow) await Future<void>.delayed(minShow - elapsed);
    if (!mounted) return;
    // A system-launched autofill/credential route may already be on
    // top of splash (cold start): never replace it mid-auth.
    if (GoRouter.of(context).state.matchedLocation != '/splash') return;
    context.go(
      resolveAuthInitialRoute(
        ref.read(authStateProvider),
        ref.read(appSettingsProvider).startTab,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: Stack(
          children: [
            // Same size/position as the native launch logo
            // (launch_background.xml: 112dp centred), so the
            // handover is seamless and Hero can fly it onwards.
            const Center(
              child: Hero(
                tag: 'openvault-splash-logo',
                child: Image(
                  image: AssetImage('assets/images/openvault_logo.png'),
                  width: 112,
                  height: 112,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.pageMargin,
                  vertical: OvSpacing.section,
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.appName,
                        style: textTheme.titleMedium?.copyWith(
                          fontFamily: OpenVaultTheme.displayFontFamily,
                          color: ov.onSurface,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterXs),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Symbols.verified_user,
                            size: 14,
                            fill: 1.0,
                            color: ov.primary,
                          ),
                          const SizedBox(width: OvSpacing.gutterXs),
                          Flexible(
                            child: Text(
                              'Zero-Knowledge · AES-256',
                              overflow: TextOverflow.ellipsis,
                              style: OpenVaultTheme.monoStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
