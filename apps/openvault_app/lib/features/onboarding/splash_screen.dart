import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../l10n/app_localizations.dart';

/// 1:1 Stitch Splash Screen (`SPLASH.html` / `Splash Screen — Liquid Glass (Light)`).
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.pageMargin,
              vertical: OvSpacing.section,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SizedBox(height: 24),
                Center(
                  child: Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      color: ov.primaryContainer,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      boxShadow: [
                        BoxShadow(
                          color: ov.primaryContainer.withValues(alpha: 0.45),
                          blurRadius: 40,
                          spreadRadius: -10,
                          offset: const Offset(0, 20),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: const OpenVaultVaultEmblem(size: 64),
                  ),
                ),
                Column(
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
