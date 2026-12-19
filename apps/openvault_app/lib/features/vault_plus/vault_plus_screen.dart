import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/tour_coachmark_overlay.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../tour/tour_specs.dart';
import 'vault_plus_doc_viewer.dart';
import 'vault_plus_sheets.dart';

class VaultPlusScreen extends ConsumerStatefulWidget {
  const VaultPlusScreen({super.key, this.biometricAuthenticator});

  final Future<bool> Function(String reason)? biometricAuthenticator;

  @override
  ConsumerState<VaultPlusScreen> createState() => _VaultPlusScreenState();
}

class _VaultPlusScreenState extends ConsumerState<VaultPlusScreen> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _onboardPageCtrl = PageController();
  final _activityTick = ValueNotifier<int>(0);

  int _onboardPage = 0;
  bool _showSetupForm = false;
  bool _setupBiometric = true;
  bool _recoveryAck = false;
  bool _obscure = true;
  bool _showTour = false;
  String? _setupError;

  @override
  void initState() {
    super.initState();
    // Refresh the server Vault+ config on entry: local state starts
    // unconfigured on a fresh app start, and without this the screen
    // offered setup again for an already-configured Vault+ (server
    // then answered 409 already_initialized). With the refresh an
    // existing Vault+ goes straight to the unlock view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!ref.read(vaultPlusStateProvider).isUnlocked) {
        ref.read(vaultPlusStateProvider.notifier).syncSafeFromServer();
      }
    });
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _searchCtrl.dispose();
    _onboardPageCtrl.dispose();
    _activityTick.dispose();
    super.dispose();
  }

  bool _biometricBusy = false;

  Future<void> _unlockBiometric() async {
    if (_biometricBusy) return;
    _biometricBusy = true;
    try {
      await _unlockBiometricOnce();
    } finally {
      _biometricBusy = false;
    }
  }

  Future<void> _unlockBiometricOnce() async {
    final l10n = context.l10n;
    final reason = l10n.fingerprintUnlock;
    // The notifier owns the single system prompt: warm process it
    // gates the RAM key, cold process reading the Keystore
    // biometric-bound blob prompts. Authenticating here first
    // showed two prompts / failed after process death.
    bool? injectedOk;
    if (widget.biometricAuthenticator != null) {
      try {
        injectedOk = await widget.biometricAuthenticator!(reason);
      } catch (_) {
        injectedOk = false;
      }
    }
    if (!mounted) return;
    final unlocked = await ref
        .read(vaultPlusStateProvider.notifier)
        .unlockWithBiometrics(authenticated: injectedOk ?? false);
    if (!mounted) return;
    if (!unlocked) {
      final errCode =
          ref.read(vaultPlusStateProvider).lastError ?? 'biometric_failed';
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(localizeVaultPlusError(errCode, l10n))),
        );
    } else {
      _activityTick.value++;
      final synced = await ref
          .read(vaultPlusStateProvider.notifier)
          .syncSafeFromServer();
      if (!synced && mounted) {
        final err = ref.read(vaultPlusStateProvider).lastError;
        if (err != null && err.isNotEmpty) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(SnackBar(content: Text(err)));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final safe = ref.watch(vaultPlusStateProvider);

    if (!safe.isConfigured) {
      // Until the server confirms whether a safe exists, never offer
      // setup: an expired session or network error must not make an
      // existing Vault+ look like it needs initializing again.
      if (!safe.configStatusKnown) {
        return _buildConfigCheckView(ov, l10n, safe);
      }
      if (!_showSetupForm) {
        return _buildOnboardingView(ov, l10n);
      }
      return _buildSetupPassphraseView(ov, l10n, safe);
    }

    if (!safe.recoveryConfirmed) {
      return _buildInlineEmergencyKeyView(ov, safe);
    }

    if (!safe.isUnlocked) {
      if (safe.isInCooldown) {
        return _buildCooldownView(ov, safe);
      }
      return _buildUnlockView(ov, l10n, safe);
    }

    return _buildStorageView(ov, l10n, safe);
  }

  // ---- Group 13 (Stitch 102-106, 101, 036, 037) shared pieces ----
  // Flat adaptation: solid royal-blue hero, flat white cards on #F4F5F7,
  // no grey borders, gradients or shadows on cards/buttons.
  static const _vpBg = Color(0xFFF4F5F7);

  Widget _vpHero(OpenVaultThemeTokens ov, List<Widget> children) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: ov.primaryContainer,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -70,
            right: -50,
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ov.onPrimary.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            top: -30,
            right: -10,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ov.onPrimary.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            left: -60,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ov.onPrimary.withValues(alpha: 0.05),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.pageMargin,
              OvSpacing.gutterXl,
              OvSpacing.pageMargin,
              36,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  Widget _vpHeroPill(
    OpenVaultThemeTokens ov,
    String label, {
    bool dot = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(OvRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ov.successSoft,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: OpenVaultTheme.monoStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ov.onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _vpHeroCircleBtn(
    OpenVaultThemeTokens ov,
    IconData icon,
    VoidCallback onTap,
  ) {
    return Material(
      color: Colors.black.withValues(alpha: 0.30),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, size: 20, color: ov.onPrimary),
        ),
      ),
    );
  }

  Widget _vpHeroTitle(
    OpenVaultThemeTokens ov,
    IconData icon,
    String title,
    String body,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(OvRadius.lg),
              ),
              child: Icon(icon, size: 26, color: ov.warningSoft),
            ),
            const SizedBox(width: OvSpacing.gutterMd),
            Expanded(
              child: Text(
                title,
                style: textTheme.headlineSmall?.copyWith(color: ov.onPrimary),
              ),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        Text(
          body,
          style: textTheme.bodyMedium?.copyWith(
            color: ov.onPrimary.withValues(alpha: 0.92),
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _vpDarkStrip(OpenVaultThemeTokens ov, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterMd,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(OvRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _vpCta(
    OpenVaultThemeTokens ov,
    String label, {
    required VoidCallback? onPressed,
    IconData icon = Symbols.arrow_forward,
    bool busy = false,
  }) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: ov.primaryContainer,
        foregroundColor: ov.onPrimary,
        disabledBackgroundColor: ov.primaryContainer.withValues(alpha: 0.35),
        disabledForegroundColor: ov.onPrimary,
        minimumSize: const Size.fromHeight(52),
        elevation: 0,
        shape: const StadiumBorder(),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, maxLines: 1),
            const SizedBox(width: 8),
            if (busy)
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: ov.onPrimary,
                ),
              )
            else
              Icon(icon, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _vpErrorRow(OpenVaultThemeTokens ov, String message) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterMd,
        vertical: OvSpacing.gutterSm,
      ),
      decoration: BoxDecoration(
        color: ov.errorContainer,
        borderRadius: BorderRadius.circular(OvRadius.md),
      ),
      child: Row(
        children: [
          Icon(Symbols.warning, size: 18, color: ov.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: ov.error),
            ),
          ),
        ],
      ),
    );
  }

  /// Shown while it is still unknown whether a Vault+ safe exists
  /// on the server (cold start, expired session, network error).
  /// Fail-closed: checking/retry only, never the setup flow.
  Widget _buildConfigCheckView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final checking = safe.isCheckingConfig || safe.lastError == null;
    return ColoredBox(
      color: _vpBg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.pageMargin,
            OvSpacing.gutterMd,
            OvSpacing.pageMargin,
            OvSpacing.dockClearance,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: _buildHeroIllustration(ov, Symbols.shield_lock)),
              const SizedBox(height: OvSpacing.gutterXl),
              Text(
                l10n.vaultPlusCheckingSafeTitle,
                textAlign: TextAlign.center,
                style: textTheme.headlineMedium,
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                checking
                    ? l10n.vaultPlusCheckingSafeBody
                    : l10n.vaultPlusCheckingSafeFailed,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: ov.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              if (checking)
                Center(
                  child: CircularProgressIndicator(color: ov.primaryContainer),
                )
              else
                _vpCta(
                  ov,
                  l10n.homeStorageRetry,
                  icon: Symbols.refresh,
                  onPressed: () => ref
                      .read(vaultPlusStateProvider.notifier)
                      .syncSafeFromServer(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Stitch 102-105 | Vault+ onboarding 1..4
  Widget _buildOnboardingView(OpenVaultThemeTokens ov, AppLocalizations l10n) {
    final textTheme = Theme.of(context).textTheme;
    final slides = [
      (
        Symbols.shield_lock,
        l10n.vaultPlusOnboardingSlide1Title,
        l10n.vaultPlusOnboardingSlide1Body,
      ),
      (
        Symbols.vpn_key,
        l10n.vaultPlusOnboardingSlide2Title,
        l10n.vaultPlusOnboardingSlide2Body,
      ),
      (
        Symbols.verified_user,
        l10n.vaultPlusOnboardingSlide3Title,
        l10n.vaultPlusOnboardingSlide3Body,
      ),
      (
        Symbols.key,
        l10n.vaultPlusOnboardingSlide4Title,
        l10n.vaultPlusOnboardingSlide4Body,
      ),
    ];
    final isLast = _onboardPage == slides.length - 1;

    return ColoredBox(
      color: _vpBg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.pageMargin,
            OvSpacing.gutterMd,
            OvSpacing.pageMargin,
            OvSpacing.dockClearance,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterMd,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Symbols.shield_lock,
                          size: 18,
                          fill: 1.0,
                          color: ov.primaryContainer,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          l10n.tabVaultPlus,
                          style: textTheme.labelLarge?.copyWith(
                            color: ov.primaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isLast)
                    TextButton(
                      onPressed: () => setState(() => _showSetupForm = true),
                      style: TextButton.styleFrom(
                        foregroundColor: ov.onSurfaceVariant,
                      ),
                      child: Text(l10n.tourSkip),
                    )
                  else
                    const SizedBox(height: 40),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: _onboardPageCtrl,
                  itemCount: slides.length,
                  onPageChanged: (i) => setState(() => _onboardPage = i),
                  itemBuilder: (context, idx) {
                    final (icon, title, body) = slides[idx];
                    return LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildHeroIllustration(ov, icon),
                              const SizedBox(height: OvSpacing.gutterXl),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: textTheme.headlineMedium,
                              ),
                              const SizedBox(height: OvSpacing.gutterMd),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 320,
                                ),
                                child: Text(
                                  body,
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: ov.onSurfaceVariant,
                                    height: 1.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (int i = 0; i < slides.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: _onboardPage == i ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _onboardPage == i
                            ? ov.primaryContainer
                            : ov.outlineVariant,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              _vpCta(
                ov,
                isLast ? l10n.vaultPlusSetUpNow : l10n.tourNext,
                icon: isLast ? Symbols.shield_lock : Symbols.arrow_forward,
                onPressed: () {
                  if (isLast) {
                    setState(() => _showSetupForm = true);
                  } else {
                    _onboardPageCtrl.nextPage(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroIllustration(OpenVaultThemeTokens ov, IconData icon) {
    return SizedBox(
      width: 208,
      height: 208,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 208,
            height: 208,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ov.accentSoft,
            ),
          ),
          Container(
            width: 164,
            height: 164,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ov.surfaceContainerLowest,
            ),
          ),
          Container(
            width: 124,
            height: 124,
            decoration: BoxDecoration(
              color: ov.primaryContainer,
              borderRadius: BorderRadius.circular(36),
            ),
            child: Icon(icon, size: 62, fill: 1.0, color: ov.onPrimary),
          ),
        ],
      ),
    );
  }

  Future<void> _submitSetup() async {
    if (ref.read(vaultPlusStateProvider).isBusy) return;
    if (_passCtrl.text != _confirmCtrl.text) {
      setState(() => _setupError = context.l10n.vaultPlusPassphrasesDoNotMatch);
      return;
    }
    setState(() => _setupError = null);
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .setupPassphrase(
          _passCtrl.text,
          biometricEnabled: _setupBiometric,
          requireRecoveryConfirmation: true,
        );
    if (!mounted) return;
    if (ok) {
      _passCtrl.clear();
      _confirmCtrl.clear();
      _recoveryAck = false;
      _activityTick.value++;
    }
  }

  /// Stitch 106 | Vault+ · Thiết lập mật khẩu chính
  Widget _buildSetupPassphraseView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    VaultPlusState safe,
  ) {
    final rawLevel = _passCtrl.text.isEmpty
        ? ''
        : (RustCryptoBridge.instance.call('classify_password_strength', {
                'password': _passCtrl.text,
              })['strength']?.toString() ??
              '');
    final strengthText = localizeStrengthLevel(rawLevel, l10n);
    final error =
        _setupError ??
        (safe.lastError == null
            ? null
            : localizeVaultPlusError(safe.lastError!, l10n));

    return ColoredBox(
      color: _vpBg,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: OvSpacing.dockClearance),
          children: [
            _vpHero(ov, [
              Row(
                children: [
                  _vpHeroCircleBtn(
                    ov,
                    Symbols.arrow_back,
                    () => setState(() => _showSetupForm = false),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(
                    child: Align(
                      alignment: Alignment.center,
                      child: _vpHeroPill(
                        ov,
                        l10n.vaultPlusInitializeSafeKey,
                        dot: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  _vpHeroCircleBtn(
                    ov,
                    _obscure ? Symbols.visibility : Symbols.visibility_off,
                    () => setState(() => _obscure = !_obscure),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterXl),
              _vpHeroTitle(
                ov,
                Symbols.shield_lock,
                l10n.vaultPlusSetupTitle,
                l10n.vaultPlusCreateAnIndependentPassphraseForYour,
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              Container(height: 1, color: ov.onPrimary.withValues(alpha: 0.2)),
              const SizedBox(height: OvSpacing.gutterLg),
              _vpDarkStrip(ov, [
                Wrap(
                  spacing: OvSpacing.gutterSm,
                  runSpacing: OvSpacing.gutterSm,
                  children: [
                    _vpHeroPill(ov, l10n.vaultPlus12CharsRecommended),
                    _vpHeroPill(ov, l10n.vaultPlusLocalAES256GCM),
                  ],
                ),
              ]),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterXl,
                OvSpacing.pageMargin,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _OvFlatField(
                    label: l10n.vaultPlusPassphraseLabel,
                    controller: _passCtrl,
                    icon: Symbols.key,
                    obscureText: _obscure,
                    hintText: l10n.vaultPlusAtLeast12Characters,
                    badgeText: strengthText.isNotEmpty ? strengthText : null,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  _OvFlatField(
                    label: l10n.vaultPlusConfirmPassphrase,
                    controller: _confirmCtrl,
                    icon: Symbols.check_circle,
                    obscureText: _obscure,
                    hintText: l10n.vaultPlusReEnterMasterPassphrase,
                    onSubmitted: (_) => _submitSetup(),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterLg,
                      vertical: OvSpacing.gutterSm,
                    ),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(OvRadius.lg),
                    ),
                    child: _OvSwitchRow(
                      icon: Symbols.fingerprint,
                      title: l10n.vaultPlusUnlockWithBiometrics,
                      subtitle: l10n.vaultPlusQuickUnlockAfterSetup,
                      value: _setupBiometric,
                      onChanged: (v) => setState(() => _setupBiometric = v),
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: OvSpacing.gutterLg),
                    _vpErrorRow(ov, error),
                  ],
                  const SizedBox(height: OvSpacing.gutterXl),
                  _vpCta(
                    ov,
                    l10n.vaultPlusCreateVaultGetRecoveryKey,
                    busy: safe.isBusy,
                    onPressed: safe.isBusy ? null : () => _submitSetup(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Stitch 036 | Vault+ · Khóa khôi phục khẩn cấp
  Widget _buildInlineEmergencyKeyView(
    OpenVaultThemeTokens ov,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final code = safe.safeRecoveryCode?.trim();
    final hasCode = code != null && code.isNotEmpty;
    return ColoredBox(
      color: _vpBg,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: OvSpacing.dockClearance),
          children: [
            _vpHero(ov, [
              Align(
                alignment: Alignment.centerLeft,
                child: _vpHeroPill(
                  ov,
                  context.l10n.vaultPlusAES256Offline,
                  dot: true,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterXl),
              _vpHeroTitle(
                ov,
                Symbols.key,
                context.l10n.vaultPlusEmergencyRecoveryKey,
                context.l10n.vaultPlusUseThisUniqueBackupCodeTo,
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              Text(
                context.l10n.vaultPlus32CharacterRecoveryKey.toUpperCase(),
                style: textTheme.labelSmall?.copyWith(
                  color: ov.warningSoft,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              _OvRecoveryKeyStrip(code: hasCode ? code : null),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterXl,
                OvSpacing.pageMargin,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: !hasCode
                              ? null
                              : () {
                                  ref
                                      .read(clipboardCountdownProvider.notifier)
                                      .copySensitive(
                                        label: 'Vault+ Recovery Key',
                                        value: code,
                                      );
                                  ScaffoldMessenger.of(context)
                                    ..clearSnackBars()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          context
                                              .l10n
                                              .vaultPlusCopiedRecoveryKey,
                                        ),
                                      ),
                                    );
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor: ov.accentSoft,
                            foregroundColor: ov.primaryContainer,
                            minimumSize: const Size.fromHeight(48),
                            elevation: 0,
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Symbols.content_copy, size: 19),
                          label: Text(
                            context.l10n.vaultPlusCopyKey,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          // No print/PDF pipeline wired yet: fail closed
                          // instead of pretending a sheet was produced.
                          onPressed: null,
                          style: FilledButton.styleFrom(
                            backgroundColor: ov.surfaceContainerLowest,
                            foregroundColor: ov.onSurfaceVariant,
                            disabledBackgroundColor: ov.surfaceContainerLowest,
                            disabledForegroundColor: ov.onSurfaceVariant,
                            minimumSize: const Size.fromHeight(48),
                            elevation: 0,
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Symbols.print, size: 19),
                          label: Text(
                            context.l10n.vaultPlusSavePrintPDF,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  Container(
                    padding: const EdgeInsets.all(OvSpacing.gutterMd),
                    decoration: BoxDecoration(
                      color: ov.warningSoft,
                      borderRadius: BorderRadius.circular(OvRadius.lg),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Symbols.warning, color: ov.warning, size: 20),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Expanded(
                          child: Text(
                            context
                                .l10n
                                .vaultPlusNeverShareThisKeyOpenVaultCannot,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurface,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterLg,
                      vertical: OvSpacing.gutterSm,
                    ),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(OvRadius.lg),
                    ),
                    child: _OvCheckRow(
                      value: _recoveryAck && hasCode,
                      enabled: hasCode,
                      label: context.l10n.vaultPlusISavedMyRecoveryKeyIn,
                      onChanged: (v) => setState(() => _recoveryAck = v),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterXl),
                  _vpCta(
                    ov,
                    context.l10n.vaultPlusContinueToVault,
                    onPressed: (_recoveryAck && hasCode)
                        ? () => ref
                              .read(vaultPlusStateProvider.notifier)
                              .confirmRecoveryBackup()
                        : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Stitch 037 | Vault+ · Chờ khóa 15 phút
  Widget _buildCooldownView(OpenVaultThemeTokens ov, VaultPlusState safe) {
    final textTheme = Theme.of(context).textTheme;
    return ColoredBox(
      color: _vpBg,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: OvSpacing.dockClearance),
          children: [
            _vpHero(ov, [
              Row(
                children: [
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _vpHeroPill(
                        ov,
                        context.l10n.vaultPlus15MinuteCooldown,
                      ),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Text(
                    '${context.l10n.vaultPlusFailed} ${safe.failedAttempts} / 5',
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: ov.onPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterXl),
              _vpHeroTitle(
                ov,
                Symbols.timer,
                context.l10n.vaultPlusTooManyAttempts,
                context
                    .l10n
                    .vaultPlusMultipleIncorrectPassphrasesDetectedWaitFor,
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              _CooldownCountdownCard(cooldownUntil: safe.cooldownUntil),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterXl,
                OvSpacing.pageMargin,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _vpCta(
                    ov,
                    context.l10n.vaultPlusRecoverWithRecoveryKey,
                    icon: Symbols.key,
                    onPressed: () => context.push('/vault-plus/recover'),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  Material(
                    color: ov.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(OvRadius.lg),
                    child: InkWell(
                      onTap: () => context.push('/vault-plus/delete'),
                      borderRadius: BorderRadius.circular(OvRadius.lg),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterLg,
                          vertical: OvSpacing.gutterMd,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Symbols.delete_forever,
                              color: ov.error,
                              size: 22,
                            ),
                            const SizedBox(width: OvSpacing.gutterMd),
                            Expanded(
                              child: Text(
                                context.l10n.vaultPlusResetVault,
                                style: textTheme.titleSmall?.copyWith(
                                  color: ov.error,
                                ),
                              ),
                            ),
                            Icon(
                              Symbols.chevron_right,
                              color: ov.error,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitUnlock() async {
    if (ref.read(vaultPlusStateProvider).isBusy) return;
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .unlockWithPassphrase(_passCtrl.text);
    if (!mounted) return;
    if (ok) {
      _passCtrl.clear();
      _activityTick.value++;
      final synced = await ref
          .read(vaultPlusStateProvider.notifier)
          .syncSafeFromServer();
      if (!synced && mounted) {
        final err = ref.read(vaultPlusStateProvider).lastError;
        if (err != null && err.isNotEmpty) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(SnackBar(content: Text(err)));
        }
      }
    }
  }

  /// Stitch 101 | Vault+ · Mở khóa mật khẩu & vân tay
  Widget _buildUnlockView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final authEmail = ref.watch(authStateProvider).email.trim();
    final userLabel = authEmail.isNotEmpty ? authEmail : l10n.tabVaultPlus;

    return ColoredBox(
      color: _vpBg,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: OvSpacing.dockClearance),
          children: [
            Stack(
              alignment: Alignment.topCenter,
              children: [
                Container(
                  width: double.infinity,
                  height: 188,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: ov.accentSoft,
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(32),
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: -60,
                        right: -40,
                        child: Container(
                          width: 170,
                          height: 170,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: ov.surfaceContainerLowest.withValues(
                              alpha: 0.55,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: -80,
                        left: -50,
                        child: Container(
                          width: 180,
                          height: 180,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: ov.surfaceContainerLowest.withValues(
                              alpha: 0.45,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          OvSpacing.pageMargin,
                          OvSpacing.gutterXl,
                          OvSpacing.pageMargin,
                          0,
                        ),
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: ov.successSoft,
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: ov.success,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    l10n.vaultPlusAES256GCMLocked,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: ov.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 118),
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ov.surfaceContainerLowest,
                    ),
                    padding: const EdgeInsets.all(6),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ov.primaryContainer,
                      ),
                      child: Icon(
                        Symbols.shield_lock,
                        size: 42,
                        fill: 1.0,
                        color: ov.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterLg,
                OvSpacing.pageMargin,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: ov.accentSoft,
                        ),
                        child: Center(
                          child: Text(
                            'V+',
                            style: textTheme.titleSmall?.copyWith(
                              color: ov.primaryContainer,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.vaultPlusWelcomeBack,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              userLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: ov.accentSoft,
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Symbols.verified_user,
                              size: 14,
                              color: ov.primaryContainer,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              l10n.tabVaultPlus,
                              style: textTheme.labelSmall?.copyWith(
                                color: ov.primaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterXl),
                  _OvFlatField(
                    label: l10n.vaultPlusPassphraseLabel,
                    controller: _passCtrl,
                    icon: Symbols.lock,
                    obscureText: _obscure,
                    hintText: l10n.vaultPlusEnterVaultMasterPassphrase,
                    onSubmitted: (_) => _submitUnlock(),
                    trailing: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure ? Symbols.visibility : Symbols.visibility_off,
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (safe.lastError != null) ...[
                    const SizedBox(height: OvSpacing.gutterMd),
                    _vpErrorRow(
                      ov,
                      localizeVaultPlusError(safe.lastError!, l10n),
                    ),
                  ],
                  const SizedBox(height: OvSpacing.gutterXl),
                  Row(
                    children: [
                      Expanded(
                        child: _vpCta(
                          ov,
                          l10n.vaultPlusUnlockButton,
                          icon: Symbols.arrow_forward,
                          busy: safe.isBusy,
                          onPressed: safe.isBusy ? null : _submitUnlock,
                        ),
                      ),
                      if (safe.biometricFetchEnabled) ...[
                        const SizedBox(width: OvSpacing.gutterMd),
                        Material(
                          color: ov.accentSoft,
                          borderRadius: BorderRadius.circular(OvRadius.lg),
                          child: InkWell(
                            onTap: () => _unlockBiometric(),
                            borderRadius: BorderRadius.circular(OvRadius.lg),
                            child: SizedBox(
                              width: 52,
                              height: 52,
                              child: Icon(
                                Symbols.fingerprint,
                                size: 28,
                                color: ov.primaryContainer,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: TextButton(
                          onPressed: () => context.push('/vault-plus/recover'),
                          child: Text(
                            l10n.vaultPlusForgotPassphrase,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      Flexible(
                        child: TextButton(
                          onPressed: () => context.push('/vault-plus/delete'),
                          style: TextButton.styleFrom(
                            foregroundColor: ov.error,
                          ),
                          child: Text(
                            l10n.vaultPlusResetVault,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Vault+ · Không Gian Lưu Trữ (Light) — Opt A (Stitch updated
  /// 2026-12-19): notched royal-blue hero with dot/radar pattern,
  /// search + settings, AES-256 storage bottom-left, scan/lock
  /// circles in the notch; no title/countdown/tiles. Six filter
  /// pills, section header with count + Lưới/Danh sách,
  /// document/folder cards, empty state, encryption footer.
  /// Flat: no grey borders or shadows on cards/buttons. Real
  /// decrypted data; in-folder documents are not duplicated at
  /// root; long-press still opens options.
  Widget _buildStorageView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final vi = l10n.localeName.startsWith('vi');
    final query = _searchCtrl.text.trim().toLowerCase();
    final hasActiveFilter =
        query.isNotEmpty ||
        safe.storageFilter != SafeStorageFilter.all ||
        safe.selectedFolder != null;
    // Root (Tất cả, no folder open, no search): filed documents live
    // inside their folder cards only. Search and category/favorite
    // filters still span every document.
    final atRoot =
        safe.selectedFolder == null &&
        query.isEmpty &&
        safe.storageFilter == SafeStorageFilter.all;
    final docs = safe.filteredDocuments
        .where(
          (d) =>
              (!atRoot || (d.folderId ?? '').trim().isEmpty) &&
              (query.isEmpty ||
                  d.title.toLowerCase().contains(query) ||
                  (d.noteContent ?? '').toLowerCase().contains(query)),
        )
        .toList(growable: false);

    // Stitch 100: folder cards share the grid on Tất cả / Thư mục;
    // category filters show matching documents only.
    final showFolders =
        safe.selectedFolder == null &&
        query.isEmpty &&
        (safe.storageFilter == SafeStorageFilter.all ||
            safe.storageFilter == SafeStorageFilter.folders);
    final shownCount = docs.length + (showFolders ? safe.folders.length : 0);

    // Hero usage is the server-measured Vault+ footprint (encrypted
    // blobs + thumbnails in R2, incl. trashed items still stored)
    // over the server-enforced quota. Local decrypted sizes are only
    // a fallback while that request is loading / in local mode.
    final serverUsage = ref.watch(serverStorageProvider).asData?.value;
    final localBytes = safe.documents.fold<int>(
      0,
      (acc, d) => acc + d.byteLength,
    );
    final totalBytes = serverUsage?.documentsR2Bytes ?? localBytes;
    const fallbackQuotaBytes = 10 * 1024 * 1024 * 1024;
    final quotaBytes = (serverUsage?.documentsQuotaBytes ?? 0) > 0
        ? serverUsage!.documentsQuotaBytes
        : fallbackQuotaBytes;
    String fmtSize(int bytes) {
      if (bytes >= 1024 * 1024 * 1024) {
        return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
      }
      if (bytes >= 1024 * 1024) {
        return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
      if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
      return '$bytes B';
    }

    final mbText = fmtSize(totalBytes);
    final rawRatio = quotaBytes > 0 ? totalBytes / quotaBytes : 0.0;
    // Exact fraction: no artificial 1% floor, so the bar matches
    // the printed percent (e.g. 20 MB of 10 GB is a sliver, < 1%).
    final usedRatio = rawRatio.clamp(0.0, 1.0);
    final usedPercent = rawRatio * 100;
    final usedLabel = totalBytes == 0
        ? '0%'
        : usedPercent < 0.1
        ? '< 0.1%'
        : '${usedPercent.toStringAsFixed(usedPercent < 10 ? 1 : 0)}%';

    String fmtDate(String raw) {
      final dt = DateTime.tryParse(raw);
      if (dt == null) return '';
      return vi ? '${dt.day} Thg ${dt.month}' : '${dt.day}/${dt.month}';
    }

    (String, Color) categoryOf(SafeDocumentItem doc) {
      return switch (doc.category) {
        'id_card' => ('CCCD / ID', const Color(0xFF0369A1)),
        'passport' => (vi ? 'Hộ chiếu' : 'Passport', const Color(0xFF0F766E)),
        'financial' => (vi ? 'Tài chính' : 'Finance', const Color(0xFF047857)),
        _ when doc.isQuickNote => (vi ? 'Ghi chú' : 'Note', ov.primary),
        _ when doc.isImage => (vi ? 'Ảnh' : 'Photo', const Color(0xFF0369A1)),
        _ => (vi ? 'Tài liệu' : 'Document', ov.onSurfaceVariant),
      };
    }

    String extOf(SafeDocumentItem doc) {
      final name = doc.fileName ?? '';
      final dot = name.lastIndexOf('.');
      if (dot >= 0 && dot < name.length - 1) {
        return name.substring(dot + 1).toUpperCase();
      }
      if (doc.isPdf) return 'PDF';
      if (doc.isQuickNote) return 'TXT';
      final sub = doc.mimeType.split('/').last.toUpperCase();
      return sub.length > 5 ? sub.substring(0, 5) : sub;
    }

    Widget categoryChip(String label, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(OvRadius.full),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(color: color),
        ),
      );
    }

    // Stitch 100 document card: white card, thumbnail with format
    // badge + star, title, size · date, category chip + "...".
    // Long-press still opens the same options sheet.
    Widget buildDocCard(SafeDocumentItem doc, {bool listTile = false}) {
      final (catLabel, catColor) = categoryOf(doc);
      final date = fmtDate(doc.createdAt);
      final meta = date.isEmpty
          ? fmtSize(doc.byteLength)
          : '${fmtSize(doc.byteLength)} · $date';
      final thumb = Stack(
        children: [
          Positioned.fill(child: _VaultPlusThumb(doc: doc)),
          if (!listTile) ...[
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: doc.isPdf
                      ? const Color(0xFFE11D48)
                      : const Color(0xFF0F172A).withValues(alpha: 0.80),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  extOf(doc),
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: Material(
                color: ov.surfaceContainerLowest.withValues(alpha: 0.95),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => ref
                      .read(vaultPlusStateProvider.notifier)
                      .toggleFavoriteDocument(doc.id),
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: Icon(
                      Symbols.star,
                      size: 17,
                      fill: doc.isFavorite ? 1.0 : 0.0,
                      color: doc.isFavorite
                          ? const Color(0xFFF59E0B)
                          : ov.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            doc.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: 2),
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
          ),
        ],
      );
      final foot = Row(
        mainAxisSize: listTile ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Flexible(child: categoryChip(catLabel, catColor)),
          if (!listTile) const Spacer(),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            onPressed: () =>
                showVaultPlusDocOptionsSheet(context, ref: ref, doc: doc),
            icon: Icon(
              Symbols.more_horiz,
              size: 20,
              color: ov.onSurfaceVariant,
            ),
          ),
        ],
      );
      return Material(
        color: ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        child: InkWell(
          onTap: () => openVaultPlusDocumentViewer(context, doc: doc),
          onLongPress: () =>
              showVaultPlusDocOptionsSheet(context, ref: ref, doc: doc),
          borderRadius: BorderRadius.circular(OvRadius.xl),
          child: Padding(
            padding: const EdgeInsets.all(OvSpacing.gutterSm),
            child: listTile
                ? Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(OvRadius.lg),
                        child: SizedBox(width: 56, height: 56, child: thumb),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(child: body),
                      const SizedBox(width: OvSpacing.gutterSm),
                      foot,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(OvRadius.lg),
                        child: SizedBox(height: 96, child: thumb),
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterXs,
                        ),
                        child: body,
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterXs,
                        ),
                        child: foot,
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    // Stitch 100 folder card: amber thumb area with folder icon,
    // "..." overlay, name, "N mục · date", Thư mục chip + arrow.
    Widget buildFolderCard(String folder, {bool listTile = false}) {
      final folderDocs = safe.documents
          .where((d) => d.folderId == folder)
          .toList();
      void openFolder() =>
          ref.read(vaultPlusStateProvider.notifier).setSelectedFolder(folder);
      void openOptions() => showVaultPlusFolderOptionsSheet(
        context,
        ref: ref,
        folderName: folder,
        itemCount: folderDocs.length,
      );
      final latest = folderDocs.isEmpty
          ? ''
          : fmtDate(folderDocs.last.createdAt);
      final meta = latest.isEmpty
          ? l10n.favoritesCountItems(folderDocs.length)
          : '${l10n.favoritesCountItems(folderDocs.length)} · $latest';
      const amber = Color(0xFFD97706);
      final thumb = ColoredBox(
        color: amber.withValues(alpha: 0.10),
        child: Stack(
          children: [
            Center(
              child: Container(
                width: listTile ? 36 : 44,
                height: listTile ? 36 : 44,
                decoration: BoxDecoration(
                  color: amber.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: Icon(
                  Symbols.folder,
                  size: listTile ? 20 : 26,
                  fill: 1.0,
                  color: amber,
                ),
              ),
            ),
            if (!listTile)
              Positioned(
                top: 6,
                right: 6,
                child: Material(
                  color: ov.surfaceContainerLowest.withValues(alpha: 0.95),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: openOptions,
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: Icon(
                        Symbols.more_horiz,
                        size: 17,
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            folder,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: 2),
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
          ),
        ],
      );
      final foot = Row(
        mainAxisSize: listTile ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Flexible(child: categoryChip(vi ? 'Thư mục' : 'Folder', amber)),
          if (!listTile) const Spacer(),
          Icon(Symbols.arrow_forward, size: 20, color: ov.primary),
        ],
      );
      return Material(
        color: ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        child: InkWell(
          onTap: openFolder,
          onLongPress: openOptions,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          child: Padding(
            padding: const EdgeInsets.all(OvSpacing.gutterSm),
            child: listTile
                ? Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(OvRadius.lg),
                        child: SizedBox(width: 56, height: 56, child: thumb),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(child: body),
                      const SizedBox(width: OvSpacing.gutterSm),
                      foot,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(OvRadius.lg),
                        child: SizedBox(height: 96, child: thumb),
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterXs,
                        ),
                        child: body,
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterXs,
                        ),
                        child: foot,
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    final gridEntries = <Widget>[
      if (showFolders)
        for (final folder in safe.folders) buildFolderCard(folder),
      for (final doc in docs) buildDocCard(doc),
    ];

    // Opt A hero storage column: capped at 200, and on the narrow
    // cover screen it shrinks so the progress bar + % label always
    // clear the two 52dp notch circles (never clipped by them).
    final heroW = MediaQuery.sizeOf(context).width - 32;
    final infoW = (heroW - 144).clamp(128.0, 200.0);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _activityTick.value++,
      child: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: ListView(
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.gutterLg,
                OvSpacing.gutterLg,
                OvSpacing.gutterLg,
                OvSpacing.dockClearance,
              ),
              children: [
                // Opt A hero (Stitch updated 2026-12-19): notched
                // royal-blue shape, dot/radar pattern kept per Bùi,
                // search + settings on top, storage bottom-left,
                // scan/lock circles in the notch. No title, no
                // visible countdown (timer still runs, hidden).
                Stack(
                  children: [
                    ClipPath(
                      clipper: const _VaultPlusHeroClipper(),
                      child: Container(
                        height: 212,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF0E44D9),
                              Color(0xFF2454E8),
                              Color(0xFF3562EE),
                            ],
                            stops: [0.0, 0.55, 1.0],
                          ),
                        ),
                        child: CustomPaint(
                          painter: const _VaultPlusRadarPainter(),
                          child: Padding(
                            // Even 16dp frame inset; 20dp at the bottom
                            // (Stitch p-4 pb-5) so the progress row
                            // clears the hero's bottom edge.
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        height: 40,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: OvSpacing.gutterMd,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF092891)
                                              .withValues(alpha: 0.60),
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.full,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Symbols.search,
                                              size: 20,
                                              color: Colors.white.withValues(
                                                alpha: 0.65,
                                              ),
                                            ),
                                            const SizedBox(
                                              width: OvSpacing.gutterSm,
                                            ),
                                            Expanded(
                                              child: TextField(
                                                controller: _searchCtrl,
                                                onTapOutside: (_) =>
                                                    FocusManager.instance
                                                        .primaryFocus
                                                        ?.unfocus(),
                                                onChanged: (_) =>
                                                    setState(() {}),
                                                style: textTheme.bodyMedium
                                                    ?.copyWith(
                                                      color: Colors.white,
                                                    ),
                                                cursorColor: Colors.white,
                                                decoration: InputDecoration(
                                                  hintText: l10n
                                                      .vaultPlusSearchDocumentsPhotos,
                                                  hintStyle: textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        color: Colors.white
                                                            .withValues(
                                                              alpha: 0.55,
                                                            ),
                                                      ),
                                                  border: InputBorder.none,
                                                  enabledBorder:
                                                      InputBorder.none,
                                                  focusedBorder:
                                                      InputBorder.none,
                                                  filled: false,
                                                  isDense: true,
                                                  contentPadding:
                                                      EdgeInsets.zero,
                                                ),
                                              ),
                                            ),
                                            if (query.isNotEmpty)
                                              InkWell(
                                                customBorder:
                                                    const CircleBorder(),
                                                onTap: () {
                                                  _searchCtrl.clear();
                                                  setState(() {});
                                                },
                                                child: Icon(
                                                  Symbols.close,
                                                  size: 18,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.75),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterSm),
                                    Tooltip(
                                      message: l10n.quickSettings,
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: () => context.push(
                                          '/vault-plus/settings',
                                        ),
                                        child: const SizedBox(
                                          width: 40,
                                          height: 40,
                                          child: Icon(
                                            Symbols.settings,
                                            size: 24,
                                            fill: 1.0,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                SizedBox(
                                  width: infoW,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF092891)
                                              .withValues(alpha: 0.70),
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.full,
                                          ),
                                        ),
                                        child: Text(
                                          'AES-256',
                                          style: OpenVaultTheme.monoStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        mbText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.headlineLarge
                                            ?.copyWith(
                                              color: Colors.white,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                      Text(
                                        l10n.vaultPlusFilesFolders(
                                          safe.documents.length,
                                          safe.folders.length,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: Colors.white.withValues(
                                            alpha: 0.90,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      // Percent merged into the bar itself
                                      // (Bùi 2026-12-19): a separate label
                                      // beside the bar sat on the hero's
                                      // curved bottom-right corner and got
                                      // clipped on the narrow cover screen.
                                      Stack(
                                        alignment: Alignment.centerRight,
                                        children: [
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(
                                                  OvRadius.full,
                                                ),
                                            child: LinearProgressIndicator(
                                              value: usedRatio,
                                              minHeight: 18,
                                              backgroundColor: const Color(
                                                0xFF092891,
                                              ).withValues(alpha: 0.45),
                                              color: const Color(0xFF6B89FF),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              right: 8,
                                            ),
                                            child: Text(
                                              usedLabel,
                                              style: OpenVaultTheme.monoStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ).copyWith(
                                                shadows: const [
                                                  Shadow(
                                                    color: Color(0x66092891),
                                                    blurRadius: 4,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Tooltip(
                            message: l10n.vaultPlusCaptureCamera,
                            child: Material(
                              color: ov.primaryContainer,
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => captureVaultPlusRamPhotoAndImport(
                                  context,
                                  ref: ref,
                                ),
                                child: const SizedBox(
                                  width: 52,
                                  height: 52,
                                  child: Icon(
                                    Symbols.document_scanner,
                                    size: 24,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Tooltip(
                            message: l10n.vaultPlusLockVaultPlus,
                            child: Material(
                              color: ov.primaryContainer,
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => ref
                                    .read(vaultPlusStateProvider.notifier)
                                    .lockSafe(),
                                child: const SizedBox(
                                  width: 52,
                                  height: 52,
                                  child: Icon(
                                    Symbols.lock,
                                    size: 24,
                                    fill: 1.0,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Auto-lock timer keeps running; display removed
                    // in Opt A.
                    Positioned(
                      left: 0,
                      top: 0,
                      child: _AutoLockCountdownPill(
                        minutes: safe.autoLockMinutes,
                        activityTick: _activityTick,
                        visible: false,
                        onExpired: () {
                          if (mounted) {
                            ref
                                .read(vaultPlusStateProvider.notifier)
                                .lockSafe();
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterLg),
                // Stitch 100 filter pills, exact set and order.
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (filter, label)
                          in <(SafeStorageFilter, String)>[
                            (SafeStorageFilter.all, l10n.vaultPlusFilterAll),
                            (
                              SafeStorageFilter.favorites,
                              l10n.vaultPlusFavorites,
                            ),
                            (SafeStorageFilter.idCard, 'CCCD / ID'),
                            (
                              SafeStorageFilter.passport,
                              vi ? 'Hộ chiếu' : 'Passport',
                            ),
                            (
                              SafeStorageFilter.finance,
                              vi ? 'Tài chính' : 'Finance',
                            ),
                            (
                              SafeStorageFilter.folders,
                              vi ? 'Thư mục' : 'Folders',
                            ),
                          ]) ...[
                        if (filter != SafeStorageFilter.all)
                          const SizedBox(width: OvSpacing.gutterXs),
                        _FilterChipPill(
                          label: label,
                          selected:
                              safe.storageFilter == filter &&
                              safe.selectedFolder == null,
                          onTap: () {
                            final n = ref.read(vaultPlusStateProvider.notifier);
                            n.setFilter(filter);
                            n.setSelectedFolder(null);
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterLg),

                // Section header + count badge + Lưới/Danh sách.
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              l10n.vaultPlusDocumentsFolders,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                            ),
                            child: Text(
                              '$shownCount',
                              style: OpenVaultTheme.monoStyle(
                                fontSize: 11,
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (safe.selectedFolder != null)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 28,
                                height: 28,
                              ),
                              onPressed: () => showVaultPlusFolderOptionsSheet(
                                context,
                                ref: ref,
                                folderName: safe.selectedFolder!,
                                itemCount: safe.documents
                                    .where(
                                      (d) => d.folderId == safe.selectedFolder,
                                    )
                                    .length,
                              ),
                              icon: Icon(
                                Symbols.more_horiz,
                                size: 20,
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (isGrid, icon, label)
                              in <(bool, IconData, String)>[
                                (true, Symbols.grid_view, vi ? 'Lưới' : 'Grid'),
                                (
                                  false,
                                  Symbols.view_agenda,
                                  vi ? 'Danh sách' : 'List',
                                ),
                              ])
                            Material(
                              color: safe.isGridView == isGrid
                                  ? ov.primaryContainer
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  OvRadius.full,
                                ),
                                onTap: () {
                                  if (safe.isGridView != isGrid) {
                                    ref
                                        .read(vaultPlusStateProvider.notifier)
                                        .toggleGridView();
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: OvSpacing.gutterSm,
                                    vertical: OvSpacing.gutterXs,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        icon,
                                        size: 17,
                                        color: safe.isGridView == isGrid
                                            ? ov.onPrimary
                                            : ov.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        label,
                                        style: textTheme.labelSmall?.copyWith(
                                          color: safe.isGridView == isGrid
                                              ? ov.onPrimary
                                              : ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterSm),

                if (docs.isEmpty && !(showFolders && safe.folders.isNotEmpty))
                  Container(
                    padding: const EdgeInsets.all(OvSpacing.gutterXl),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0EA5E9)
                                .withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            hasActiveFilter
                                ? Symbols.search_off
                                : Symbols.shield_lock,
                            size: 26,
                            color: const Color(0xFF0284C7),
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterSm),
                        Text(
                          hasActiveFilter
                              ? l10n.vaultPlusNoMatchingDocuments
                              : l10n.vaultPlusNoDocumentsInVaultYet,
                          textAlign: TextAlign.center,
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: OvSpacing.gutterXs),
                        Text(
                          hasActiveFilter
                              ? l10n.vaultPlusTryAnotherKeywordOrClearActive
                              : l10n.vaultPlusAddPDFsGalleryPhotosRAMCamera,
                          textAlign: TextAlign.center,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterMd),
                        FilledButton(
                          onPressed: () {
                            if (hasActiveFilter) {
                              _searchCtrl.clear();
                              final n = ref.read(
                                vaultPlusStateProvider.notifier,
                              );
                              n.setFilter(SafeStorageFilter.all);
                              n.setSelectedFolder(null);
                              setState(() {});
                            } else {
                              showVaultPlusAddDocumentSheet(context, ref: ref);
                            }
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: ov.primaryContainer,
                            foregroundColor: ov.onPrimary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterLg,
                              vertical: OvSpacing.gutterSm,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            hasActiveFilter
                                ? l10n.vaultPlusShowAll
                                : l10n.vaultPlusAddDocument,
                            style: textTheme.labelSmall?.copyWith(
                              color: ov.onPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (safe.isGridView)
                  Column(
                    children: [
                      for (int i = 0; i < gridEntries.length; i += 2) ...[
                        if (i > 0) const SizedBox(height: OvSpacing.gutterSm),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: gridEntries[i]),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: i + 1 < gridEntries.length
                                    ? gridEntries[i + 1]
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  )
                else ...[
                  if (showFolders)
                    for (final folder in safe.folders)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: OvSpacing.gutterSm,
                        ),
                        child: buildFolderCard(folder, listTile: true),
                      ),
                  for (final doc in docs)
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: OvSpacing.gutterSm,
                      ),
                      child: buildDocCard(doc, listTile: true),
                    ),
                ],

                const SizedBox(height: OvSpacing.gutterLg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Symbols.verified_user,
                      size: 19,
                      color: Color(0xFF059669),
                    ),
                    const SizedBox(width: OvSpacing.gutterXs),
                    Flexible(
                      child: Text(
                        l10n.vaultPlusEncryptedLocallyWithAES256GCM,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: ov.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_showTour)
            TourCoachmarkOverlay(
              steps: OpenVaultTourSpecs.vaultPlusTour(l10n),
              onComplete: () => setState(() => _showTour = false),
              onSkip: () => setState(() => _showTour = false),
            ),
        ],
      ),
    );
  }
}

/// Opt A hero shape: Stitch SVG path (viewBox 358x212) scaled to
/// the actual hero width; concave notch at bottom-right holds the
/// scan/lock circles.
class _VaultPlusHeroClipper extends CustomClipper<Path> {
  const _VaultPlusHeroClipper();

  @override
  Path getClip(Size size) {
    // Notch anchored bottom-right at every width (scaling the
    // 358-wide SVG shrank it below the two fixed 52dp circles).
    // Concave corner is a true circular arc concentric with the
    // scan circle: centre (w - 86, h - 26), circle radius 26,
    // notch arc radius 32, so an even 6dp white gap hugs the
    // circle with matching curvature. Notch edges sit 6dp left
    // of / above the circles: x = w - 118, y = h - 58.
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(26, 0)
      ..lineTo(w - 26, 0)
      ..quadraticBezierTo(w, 0, w, 26)
      ..lineTo(w, h - 84)
      ..quadraticBezierTo(w, h - 58, w - 26, h - 58)
      ..lineTo(w - 86, h - 58)
      ..arcToPoint(
        Offset(w - 118, h - 26),
        radius: const Radius.circular(32),
        clockwise: false,
      )
      ..quadraticBezierTo(w - 118, h, w - 144, h)
      ..lineTo(26, h)
      ..quadraticBezierTo(0, h, 0, h - 26)
      ..lineTo(0, 26)
      ..quadraticBezierTo(0, 0, 26, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant _VaultPlusHeroClipper oldClipper) => false;
}

/// Dot/radar pattern kept on the hero per Bùi — same painter as the
/// Home server-storage widget. Static, painted once.
class _VaultPlusRadarPainter extends CustomPainter {
  const _VaultPlusRadarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint();
    for (double y = 7; y < size.height; y += 14) {
      for (double x = 7; x < size.width; x += 14) {
        final fade = ((x / size.width) * 0.7 + 0.3).clamp(0.15, 0.9);
        dotPaint.color = Colors.white.withValues(alpha: 0.13 * fade);
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }
    final center = Offset(size.width * 0.84, size.height * 0.49);
    for (final spec in [
      (r: 18.0, a: 0.06, fill: true),
      (r: 36.0, a: 0.16, fill: false),
      (r: 62.0, a: 0.12, fill: false),
      (r: 90.0, a: 0.08, fill: false),
    ]) {
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: spec.a)
        ..style = spec.fill ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawCircle(center, spec.r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VaultPlusRadarPainter oldDelegate) => false;
}

class _AutoLockCountdownPill extends StatefulWidget {
  const _AutoLockCountdownPill({
    required this.minutes,
    required this.activityTick,
    required this.onExpired,
    this.visible = true,
  });

  final int minutes;
  final ValueNotifier<int> activityTick;
  final VoidCallback onExpired;

  /// Opt A hides the countdown display; the auto-lock timer itself
  /// keeps running exactly as before.
  final bool visible;

  @override
  State<_AutoLockCountdownPill> createState() => _AutoLockCountdownPillState();
}

class _AutoLockCountdownPillState extends State<_AutoLockCountdownPill> {
  Timer? _timer;
  late int _remaining;

  @override
  void initState() {
    super.initState();
    _remaining = widget.minutes * 60;
    widget.activityTick.addListener(_onActivity);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remaining > 1) {
        _remaining--;
        if (widget.visible) setState(() {});
      } else {
        _timer?.cancel();
        widget.onExpired();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _AutoLockCountdownPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.minutes != widget.minutes) {
      setState(() => _remaining = widget.minutes * 60);
    }
  }

  void _onActivity() {
    if (!mounted) return;
    _remaining = widget.minutes * 60;
  }

  @override
  void dispose() {
    widget.activityTick.removeListener(_onActivity);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final ov = context.ov;
    final m = (_remaining ~/ 60).toString();
    final s = (_remaining % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: ov.successSoft,
        borderRadius: BorderRadius.circular(OvRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ov.success,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '$m:$s',
            style: OpenVaultTheme.monoStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: ov.success,
            ),
          ),
        ],
      ),
    );
  }
}

class _CooldownCountdownCard extends StatefulWidget {
  const _CooldownCountdownCard({required this.cooldownUntil});

  final DateTime? cooldownUntil;

  @override
  State<_CooldownCountdownCard> createState() => _CooldownCountdownCardState();
}

class _CooldownCountdownCardState extends State<_CooldownCountdownCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final rem = widget.cooldownUntil == null
        ? 0
        : widget.cooldownUntil!
              .difference(DateTime.now())
              .inSeconds
              .clamp(0, 900);
    final m = (rem ~/ 60).toString();
    final s = (rem % 60).toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(OvRadius.lg),
      ),
      child: Column(
        children: [
          Text(
            context.l10n.vaultPlusTimeRemainingUntilAutoUnlock.toUpperCase(),
            textAlign: TextAlign.center,
            style: textTheme.labelSmall?.copyWith(
              color: ov.warningSoft,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$m:$s',
            style: textTheme.displaySmall?.copyWith(
              color: ov.onPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Card thumbnail: decrypted legacy thumbnail when available,
/// otherwise a flat type-icon tile. Bytes stay in RAM only.
class _VaultPlusThumb extends ConsumerStatefulWidget {
  const _VaultPlusThumb({required this.doc});

  final SafeDocumentItem doc;

  @override
  ConsumerState<_VaultPlusThumb> createState() => _VaultPlusThumbState();
}

class _VaultPlusThumbState extends ConsumerState<_VaultPlusThumb> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_VaultPlusThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.doc.id != widget.doc.id) {
      _bytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    final bytes = await ref
        .read(vaultPlusStateProvider.notifier)
        .downloadSafeThumbnail(widget.doc);
    if (!mounted || bytes == null) return;
    setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final bytes = _bytes;
    if (bytes != null) {
      return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
    }
    final doc = widget.doc;
    final (icon, color) = doc.isPdf
        ? (Symbols.picture_as_pdf, const Color(0xFFE11D48))
        : doc.isImage
        ? (Symbols.image, const Color(0xFF0284C7))
        : doc.isQuickNote
        ? (Symbols.sticky_note_2, const Color(0xFF2563EB))
        : (Symbols.description, ov.onSurfaceVariant);
    return ColoredBox(
      color: color.withValues(alpha: 0.10),
      child: Center(
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(OvRadius.standard),
          ),
          child: Icon(icon, size: 24, color: color),
        ),
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Material(
      color: selected
          ? ov.primaryContainer
          : ov.surfaceContainerLowest.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(OvRadius.full),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OvRadius.full),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterMd,
            vertical: 6,
          ),
          child: Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: selected ? ov.onPrimary : ov.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Stitch field pattern (106): label above, matte rounded-2xl container,
/// transparent input, optional strength badge pill. No nested boxy outline.
class _OvFlatField extends StatelessWidget {
  const _OvFlatField({
    required this.label,
    required this.controller,
    required this.icon,
    this.hintText,
    this.obscureText = false,
    this.badgeText,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final String? hintText;
  final bool obscureText;
  final String? badgeText;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(color: ov.primary),
        ),
        const SizedBox(height: OvSpacing.gutterXs),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterXs,
          ),
          decoration: BoxDecoration(
            color: ov.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(OvRadius.lg),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: ov.primary),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: obscureText,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  decoration: InputDecoration(
                    hintText: hintText,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: OvSpacing.gutterSm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: ov.successSoft,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Text(
                    badgeText!,
                    style: textTheme.labelSmall?.copyWith(color: ov.success),
                  ),
                ),
              ],
              ?trailing,
            ],
          ),
        ),
      ],
    );
  }
}

class _OvSwitchRow extends StatelessWidget {
  const _OvSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(OvRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: OvSpacing.gutterSm),
        child: Row(
          children: [
            Icon(icon, color: ov.primary),
            const SizedBox(width: OvSpacing.gutterMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleSmall),
                  Text(
                    subtitle,
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            _OvToggle(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _OvToggle extends StatelessWidget {
  const _OvToggle({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 48,
        height: 28,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: value ? ov.primaryContainer : ov.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(OvRadius.full),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 150),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _OvCheckRow extends StatelessWidget {
  const _OvCheckRow({
    required this.value,
    required this.label,
    required this.onChanged,
    this.enabled = true,
  });

  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      borderRadius: BorderRadius.circular(OvRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: OvSpacing.gutterSm),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: value ? ov.primaryContainer : ov.surfaceContainerLow,
                borderRadius: BorderRadius.circular(OvRadius.sm),
              ),
              child: value
                  ? Icon(Symbols.check, size: 16, color: ov.onPrimary)
                  : null,
            ),
            const SizedBox(width: OvSpacing.gutterMd),
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: enabled ? null : ov.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stitch 036: recovery key in a dark slate strip, two centred mono lines
/// split on a group boundary so no 4-char group wraps mid-group.
class _OvRecoveryKeyStrip extends StatelessWidget {
  const _OvRecoveryKeyStrip({required this.code});
  final String? code;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final groups = (code ?? '')
        .split('-')
        .where((g) => g.isNotEmpty)
        .toList(growable: false);
    final half = (groups.length / 2).ceil();
    final lines = groups.isEmpty
        ? const <String>[]
        : [
            groups.take(half).join('-'),
            if (groups.length > half) groups.skip(half).join('-'),
          ];
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterLg,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(OvRadius.lg),
      ),
      child: lines.isEmpty
          ? Text(
              context.l10n.vaultPlusRecoveryKeyIsNotAvailableIn,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: ov.surfaceContainerLowest,
              ),
            )
          : Column(
              children: [
                for (final line in lines)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SelectableText(
                      line,
                      maxLines: 1,
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ov.surfaceContainerLowest,
                      ).copyWith(letterSpacing: 2),
                    ),
                  ),
              ],
            ),
    );
  }
}
