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
import '../../core/widgets/brand_marks.dart';
import '../../core/widgets/list_sort.dart';
import '../../core/widgets/tour_coachmark_overlay.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../tour/tour_specs.dart';
import 'vault_plus_doc_viewer.dart';
import 'vault_plus_sheets.dart';
import '../../core/widgets/ov_icon.dart';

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
  final _searchFocusNode = FocusNode();
  final _passFocusNode = FocusNode();
  final _onboardPageCtrl = PageController();
  final _activityTick = ValueNotifier<int>(0);

  int _onboardPage = 0;
  bool _showSetupForm = false;
  bool _setupBiometric = false;
  bool _recoveryAck = false;
  bool _obscure = true;
  bool _showPasswordDrawer = false;
  // Search mode (Bùi 2026-12-19): tapping the Vault+ search pill
  // expands it horizontally (settings gear folds away) while the
  // storage block, scan/lock circles and filter pills collapse,
  // so results get the space. Stays on while a query is present.
  bool _searchMode = false;
  String? _setupError;

  @override
  void initState() {
    super.initState();
    // Refresh the server Vault+ config on entry: local state starts
    // unconfigured on a fresh app start, and without this the screen
    // offered setup again for an already-configured Vault+ (server
    // then answered 409 already_initialized). With the refresh an
    // existing Vault+ goes straight to the unlock view.
    _searchFocusNode.addListener(_onSearchFocusChanged);
    // System back closes search first (one level at a time); the
    // shell tab handler asks the notifier, which forwards here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(vaultPlusStateProvider.notifier).onBackPressed = () {
        if (!_searchMode && _searchCtrl.text.trim().isEmpty) return false;
        _searchCtrl.clear();
        _searchFocusNode.unfocus();
        setState(() => _searchMode = false);
        return true;
      };
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!ref.read(vaultPlusStateProvider).isUnlocked) {
        ref.read(vaultPlusStateProvider.notifier).syncSafeFromServer();
      }
    });
  }

  void _onSearchFocusChanged() {
    if (!mounted) return;
    if (_searchFocusNode.hasFocus) {
      if (!_searchMode) setState(() => _searchMode = true);
    } else if (_searchCtrl.text.trim().isEmpty && _searchMode) {
      setState(() => _searchMode = false);
    }
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _passFocusNode.dispose();
    _onboardPageCtrl.dispose();
    _activityTick.dispose();
    super.dispose();
  }

  bool _biometricBusy = false;

  Future<void> _unlockBiometric() async {
    if (_biometricBusy) return;
    setState(() => _biometricBusy = true);
    try {
      await _unlockBiometricOnce();
    } finally {
      if (mounted) setState(() => _biometricBusy = false);
    }
  }

  /// Waits for the background config check when the user acts
  /// before it finishes. Returns true only when a safe is known to
  /// exist; never lets an unknown/error state into setup or unlock.
  Future<bool> _ensureConfigKnown() async {
    var safe = ref.read(vaultPlusStateProvider);
    if (!safe.configStatusKnown) {
      await ref.read(vaultPlusStateProvider.notifier).syncSafeFromServer();
      if (!mounted) return false;
      safe = ref.read(vaultPlusStateProvider);
    }
    return safe.configStatusKnown && safe.isConfigured;
  }

  Future<void> _unlockBiometricOnce() async {
    if (!await _ensureConfigKnown() || !mounted) return;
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
    final auth = ref.watch(authStateProvider);
    return _buildContent(ov, l10n, safe, auth);
  }

  Widget _buildContent(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    VaultPlusState safe,
    AuthState auth,
  ) {
    if (!safe.isConfigured) {
      // Config check runs in the background.
      // While unknown, show the fingerprint view (actions wait for
      // the check) — never setup, and no checking screen. Only a
      // finished-but-failed check surfaces the retry view.
      if (!safe.configStatusKnown) {
        if (!safe.isCheckingConfig && safe.lastError != null) {
          return _buildConfigCheckView(ov, l10n, safe);
        }
        return _buildUnlockView(ov, l10n, safe);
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

    return _buildStorageView(ov, l10n, safe, auth);
  }

  // ---- Group 13 (Stitch 102-106, 101, 036, 037) shared pieces ----
  // Flat adaptation: solid royal-blue hero, flat white cards, no grey
  // borders, gradients or shadows on cards/buttons. The page background
  // stays transparent so the shell's static dot-wave / grid pattern
  // (Settings choice) shows through on every Vault+ view, like the
  // other tabs (Bùi 2026-12-19: Vault+ background was missing it).
  static const _vpBg = Colors.transparent;

  Widget _vpHero(
    OpenVaultThemeTokens ov,
    List<Widget> children, {
    List<Color>? gradientColors,
    Color? glowColor,
  }) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors ?? ov.accentHeroGradient,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: _VaultPlusHeroPatternPainter()),
          ),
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
                color: (glowColor ?? ov.secondaryContainer).withValues(
                  alpha: 0.20,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.pageMargin,
              OvSpacing.gutterXl,
              OvSpacing.pageMargin,
              40,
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
    Color? dotColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.35),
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
                color: dotColor ?? ov.successSoft,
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
          child: OvIcon(icon, size: 20, color: ov.onPrimary),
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
              alignment: Alignment.center,
              child: icon == Symbols.shield_lock
                  ? VaultPlusIcon(size: 30, color: ov.warningSoft)
                  : OvIcon(icon, size: 26, color: ov.warningSoft),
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
              OvIcon(icon, size: 20),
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
          OvIcon(Symbols.warning, size: 18, color: ov.error),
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
    final sessionExpired = ref.watch(
      authStateProvider.select((s) => s.sessionExpired),
    );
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
                sessionExpired
                    ? 'Phiên đăng nhập đã hết hạn. Đăng nhập lại bằng mật khẩu chính để kiểm tra két Vault+ — két hiện có vẫn an toàn, đừng khởi tạo két mới.'
                    : checking
                    ? l10n.vaultPlusCheckingSafeBody
                    : l10n.vaultPlusCheckingSafeFailed,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: ov.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              if (checking && !sessionExpired)
                Center(
                  child: CircularProgressIndicator(color: ov.primaryContainer),
                )
              else if (sessionExpired)
                _vpCta(
                  ov,
                  'Đăng nhập lại',
                  icon: Symbols.key,
                  onPressed: () =>
                      ref.read(authStateProvider.notifier).lockVault(),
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
                        VaultPlusIcon(size: 19, color: ov.primaryContainer),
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
            alignment: Alignment.center,
            child: icon == Symbols.shield_lock
                ? VaultPlusIcon(size: 68, color: ov.onPrimary)
                : OvIcon(icon, size: 62, color: ov.onPrimary),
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
        .setupWithMasterPassword(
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
                l10n.localeName.startsWith('vi')
                    ? 'Vault+ mở bằng mật khẩu chính của tài khoản và vân tay. Nhập mật khẩu chính để tạo két.'
                    : 'Vault+ unlocks with your account master password and fingerprint. Enter your master password to create it.',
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
                    label: l10n.masterPassword,
                    controller: _passCtrl,
                    icon: Symbols.key,
                    obscureText: _obscure,
                    hintText: l10n.vaultPlusEnterMasterPasswordDots,
                    badgeText: strengthText.isNotEmpty ? strengthText : null,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  _OvFlatField(
                    label: l10n.authConfirmMasterPassword,
                    controller: _confirmCtrl,
                    icon: Symbols.check_circle,
                    obscureText: _obscure,
                    hintText: l10n.vaultPlusEnterMasterPasswordDots,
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
                            foregroundColor: ov.primary,
                            minimumSize: const Size.fromHeight(48),
                            elevation: 0,
                            shape: const StadiumBorder(),
                          ),
                          icon: const OvIcon(Symbols.content_copy, size: 19),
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
                          icon: const OvIcon(Symbols.print, size: 19),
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
                        OvIcon(Symbols.warning, color: ov.warning, size: 20),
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

  /// Vault+ · Chờ khóa 15 phút (Stitch HTML 2026-12-20):
  /// amber/orange/rose hero, centered timer title, countdown with
  /// progress bar, recovery CTA, rose reset card. Real cooldown
  /// state/countdown/routes unchanged.
  Widget _buildCooldownView(OpenVaultThemeTokens ov, VaultPlusState safe) {
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    return ColoredBox(
      color: _vpBg,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: OvSpacing.dockClearance),
          children: [
            _vpHero(
              ov,
              [
                Row(
                  children: [
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _vpHeroPill(
                          ov,
                          l10n.vaultPlus15MinuteCooldown,
                          dot: true,
                          dotColor: const Color(0xFFFCD34D),
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    _vpHeroPill(
                      ov,
                      '${l10n.vaultPlusFailed} ${safe.failedAttempts} / 5',
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterXl),
                Column(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      child: const OvIcon(
                        Symbols.timer,
                        size: 28,
                        color: Color(0xFFFDE68A),
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    Text(
                      l10n.vaultPlusTooManyAttempts,
                      textAlign: TextAlign.center,
                      style: textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Text(
                        l10n.vaultPlusMultipleIncorrectPassphrasesDetectedWaitFor,
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.90),
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterXl),
                Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                const SizedBox(height: OvSpacing.gutterXl),
                _CooldownCountdownCard(cooldownUntil: safe.cooldownUntil),
              ],
              gradientColors: const [
                Color(0xFF92400E),
                Color(0xFF9A3412),
                Color(0xFF9F1239),
              ],
              glowColor: const Color(0xFFFBBF24),
            ),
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
                  FilledButton(
                    onPressed: () => context.push('/vault-plus/recover'),
                    style: FilledButton.styleFrom(
                      backgroundColor: ov.primaryContainer,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      elevation: 0,
                      shape: const StadiumBorder(),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const OvIcon(Symbols.key, size: 20),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Text(
                            l10n.vaultPlusRecoverWithRecoveryKey,
                            maxLines: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  Material(
                    color: const Color(0xFFFFE4E6).withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(OvRadius.md),
                    child: InkWell(
                      onTap: () => context.push('/vault-plus/delete'),
                      borderRadius: BorderRadius.circular(OvRadius.md),
                      child: Padding(
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF43F5E)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(
                                  OvRadius.md,
                                ),
                              ),
                              child: const OvIcon(
                                Symbols.delete_forever,
                                color: Color(0xFFBE123C),
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterLg),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.vaultPlusResetVault,
                                    style: textTheme.titleMedium?.copyWith(
                                      color: const Color(0xFF9F1239),
                                    ),
                                  ),
                                  Text(
                                    l10n.vaultPlusResetVaultSubtitle,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: const Color(0xFF9F1239),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const OvIcon(
                              Symbols.chevron_right,
                              color: Color(0xFFBE123C),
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
    if (!await _ensureConfigKnown()) return;
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .unlockWithMasterPassword(_passCtrl.text);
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

  /// Vault+ Opt B · Mở Khóa Vân Tay Nổi Bật (Stitch updated
  /// 2026-12-19): fingerprint hero with pulse rings and split-vault
  /// seam, password fallback collapsed into a pill drawer.
  /// Real fingerprint-only prompt and master-password unlock are
  /// unchanged; no fake scan success.
  Widget _buildUnlockView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final biometricReady = safe.biometricFetchEnabled;
    final needsMasterMigration = safe.needsMasterMigration;
    // No master wrapper yet: a master-password field can only fail,
    // so hide it and guide via fingerprint/recovery/Extension PIN.
    final showPassword =
        !needsMasterMigration && (_showPasswordDrawer || !biometricReady);
    final scanning = _biometricBusy || safe.isBusy || safe.isCheckingConfig;
    // Android Vault+ is master password + fingerprint only. A PIN
    // exists solely on the Extension and is never shown here.
    final unlockLabel = l10n.vaultPlusUnlockWithPassword;
    final unlockHint = l10n.vaultPlusEnterMasterPasswordDots;

    return ColoredBox(
      color: _vpBg,
      child: SafeArea(
        bottom: false,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          // Cluster vertically centred in the usable area above the
          // bottom nav; scrollable + keyboard-safe when the password
          // field expands or the screen is short.
          child: LayoutBuilder(
            builder: (context, constraints) {
              final keyboard = MediaQuery.viewInsetsOf(context).bottom;
              final bottomPad = OvSpacing.dockClearance + keyboard;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterLg,
                  OvSpacing.pageMargin,
                  bottomPad,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        (constraints.maxHeight - OvSpacing.gutterLg - bottomPad)
                            .clamp(0.0, double.infinity),
                  ),
                  child: Center(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: ov.isDark
                                  ? ov.accentSurface
                                  : ov.accentSoft,
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: ov.isDark
                                        ? ov.onAccentSurface
                                        : ov.primaryContainer,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    biometricReady
                                        ? l10n.vaultPlusBiometricReady
                                        : l10n.vaultPlusAES256GCMLocked,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelSmall?.copyWith(
                                      color: ov.isDark
                                          ? ov.onAccentSurface
                                          : ov.primaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterLg),
                        SizedBox(
                          height: 176,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Center(
                                child: Container(
                                  height: 1,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 0,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        ov.primaryContainer.withValues(
                                          alpha: 0,
                                        ),
                                        ov.primaryContainer.withValues(
                                          alpha: 0.35,
                                        ),
                                        ov.primaryContainer.withValues(
                                          alpha: 0,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const _BioPulseRing(delay: 0),
                              const _BioPulseRing(delay: 0.5),
                              Material(
                                color: Colors.transparent,
                                shape: const CircleBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: scanning
                                      ? null
                                      : biometricReady
                                      ? _unlockBiometric
                                      : needsMasterMigration
                                      ? null
                                      : () => setState(
                                          () => _showPasswordDrawer = true,
                                        ),
                                  customBorder: const CircleBorder(),
                                  child: Container(
                                    width: 128,
                                    height: 128,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: ov.isDark
                                          ? Colors.white.withValues(alpha: 0.14)
                                          : ov.surfaceContainerLowest
                                                .withValues(alpha: 0.55),
                                      border: Border.all(
                                        color: ov.isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.35,
                                              )
                                            : ov.surfaceContainerLowest
                                                  .withValues(alpha: 0.85),
                                      ),
                                    ),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        // Dark Mode: white orb with an
                                        // accent fingerprint (Bùi
                                        // 2026-12-21). Light keeps the
                                        // accent gradient orb.
                                        color: ov.isDark ? Colors.white : null,
                                        gradient: ov.isDark
                                            ? null
                                            : LinearGradient(
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                                colors: [
                                                  ov.primary,
                                                  ov.primaryContainer,
                                                ],
                                              ),
                                      ),
                                      child: scanning
                                          ? Center(
                                              child: SizedBox(
                                                width: 34,
                                                height: 34,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 3,
                                                      color: ov.isDark
                                                          ? ov.accentSurface
                                                          : ov.onPrimary,
                                                    ),
                                              ),
                                            )
                                          : OvIcon(
                                              Symbols.fingerprint,
                                              size: 46,
                                              color: ov.isDark
                                                  ? ov.accentSurface
                                                  : ov.onPrimary,
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterSm),
                        Text(
                          l10n.vaultPlusUnlockWithFingerprintTitle,
                          textAlign: TextAlign.center,
                          style: textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          scanning
                              ? l10n.vaultPlusScanningFingerprint
                              : biometricReady
                              ? l10n.vaultPlusTapSensorToConfirm
                              : needsMasterMigration
                              ? l10n.vaultPlusAES256GCMLocked
                              : unlockLabel,
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                        if (safe.lastError != null &&
                            !(needsMasterMigration &&
                                safe.lastError ==
                                    'vault_plus_master_migration_required')) ...[
                          const SizedBox(height: OvSpacing.gutterLg),
                          _vpErrorRow(
                            ov,
                            localizeVaultPlusError(safe.lastError!, l10n),
                          ),
                        ],
                        if (safe.needsMasterMigration) ...[
                          const SizedBox(height: OvSpacing.gutterLg),
                          Text(
                            l10n.localeName.startsWith('vi')
                                ? biometricReady
                                      ? 'Chưa bật mở bằng mật khẩu chính. Hãy chạm vân tay tại đây, hoặc mở Vault+ trên Extension bằng mã PIN một lần để bật mật khẩu chính.'
                                      : 'Chưa bật mở bằng mật khẩu chính. Hãy mở Vault+ trên Extension bằng mã PIN một lần để bật, hoặc dùng khóa khôi phục tại đây.'
                                : biometricReady
                                ? 'Master-password unlock is not enabled yet. Use fingerprint here, or open Vault+ in the Extension with your PIN once to enable it.'
                                : 'Master-password unlock is not enabled yet. Open Vault+ in the Extension with your PIN once to enable it, or use your recovery key here.',
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                        ],
                        if (!needsMasterMigration) ...[
                          const SizedBox(height: OvSpacing.gutterXl),
                          Center(
                            child: TextButton.icon(
                              onPressed: () {
                                setState(
                                  () => _showPasswordDrawer =
                                      !_showPasswordDrawer,
                                );
                                if (!_showPasswordDrawer) {
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (mounted) _passFocusNode.requestFocus();
                                  });
                                } else {
                                  _passFocusNode.unfocus();
                                }
                              },
                              icon: const OvIcon(Symbols.key, size: 18),
                              label: Text(unlockLabel),
                              style: TextButton.styleFrom(
                                foregroundColor: ov.primaryContainer,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                shape: const StadiumBorder(),
                              ),
                            ),
                          ),
                        ],
                        AnimatedSize(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: showPassword
                              ? Padding(
                                  padding: const EdgeInsets.only(
                                    top: OvSpacing.gutterSm,
                                  ),
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 310,
                                      ),
                                      child: Container(
                                        height: 48,
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          6,
                                          6,
                                          6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: ov.surfaceContainerLowest,
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.full,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: TextField(
                                                controller: _passCtrl,
                                                focusNode: _passFocusNode,
                                                obscureText: _obscure,
                                                autocorrect: false,
                                                enableSuggestions: false,
                                                textInputAction:
                                                    TextInputAction.go,
                                                keyboardType:
                                                    TextInputType.text,
                                                onSubmitted: (_) =>
                                                    _submitUnlock(),
                                                decoration: InputDecoration(
                                                  isDense: true,
                                                  border: InputBorder.none,
                                                  enabledBorder:
                                                      InputBorder.none,
                                                  focusedBorder:
                                                      InputBorder.none,
                                                  hintText: unlockHint,
                                                  hintStyle: textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        color:
                                                            ov.onSurfaceVariant,
                                                      ),
                                                ),
                                                style: textTheme.bodyMedium,
                                              ),
                                            ),
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: () => setState(
                                                () => _obscure = !_obscure,
                                              ),
                                              icon: OvIcon(
                                                _obscure
                                                    ? Symbols.visibility
                                                    : Symbols.visibility_off,
                                                size: 20,
                                                color: ov.onSurfaceVariant,
                                              ),
                                            ),
                                            Material(
                                              color: ov.primaryContainer,
                                              shape: const CircleBorder(),
                                              clipBehavior: Clip.antiAlias,
                                              child: InkWell(
                                                onTap: safe.isBusy
                                                    ? null
                                                    : _submitUnlock,
                                                customBorder:
                                                    const CircleBorder(),
                                                child: SizedBox(
                                                  width: 36,
                                                  height: 36,
                                                  child: safe.isBusy
                                                      ? Center(
                                                          child: SizedBox(
                                                            width: 18,
                                                            height: 18,
                                                            child:
                                                                CircularProgressIndicator(
                                                                  strokeWidth:
                                                                      2,
                                                                  color: ov
                                                                      .onPrimary,
                                                                ),
                                                          ),
                                                        )
                                                      : OvIcon(
                                                          Symbols.arrow_forward,
                                                          size: 20,
                                                          color: ov.onPrimary,
                                                        ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        // Text secondary actions (Bùi 2026-12-19):
                        // shown only together with the password field;
                        // reset is red to mark the destructive action.
                        if (showPassword || needsMasterMigration) ...[
                          const SizedBox(height: OvSpacing.gutterLg),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                child: TextButton(
                                  onPressed: () =>
                                      context.push('/vault-plus/recover'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: ov.primaryContainer,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    l10n.vaultPlusRecoverWithRecoveryKey,
                                    textAlign: TextAlign.center,
                                    style: textTheme.labelSmall,
                                  ),
                                ),
                              ),
                              Text(
                                '·',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                              SizedBox(
                                child: TextButton(
                                  onPressed: () =>
                                      context.push('/vault-plus/delete'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: ov.error,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    l10n.vaultPlusResetVault,
                                    textAlign: TextAlign.center,
                                    style: textTheme.labelSmall?.copyWith(
                                      color: ov.error,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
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
    AuthState auth,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final vi = l10n.localeName.startsWith('vi');
    final query = _searchCtrl.text.trim().toLowerCase();
    final hasActiveFilter =
        query.isNotEmpty ||
        safe.selectedLabel != null ||
        safe.selectedFolder != null;
    // Root (Tất cả, no folder open, no search): filed documents live
    // inside their folder cards only. Search and category/favorite
    // filters still span every document.
    final atRoot =
        safe.selectedFolder == null &&
        query.isEmpty &&
        safe.selectedLabel == null;
    final sortChoice = ref.watch(listSortProvider('vaultplus'));
    final docs = sortSafeDocuments(
      safe.filteredDocuments
          .where(
            (d) =>
                (!atRoot || (d.folderId ?? '').trim().isEmpty) &&
                (query.isEmpty ||
                    d.title.toLowerCase().contains(query) ||
                    (d.noteContent ?? '').toLowerCase().contains(query) ||
                    d.labels.any((l) => l.name.toLowerCase().contains(query)) ||
                    // Favourites stay reachable via search (no chip).
                    (d.isFavorite &&
                        ('yêu thích'.contains(query) ||
                            'favorite'.contains(query) ||
                            'favourite'.contains(query)))),
          )
          .toList(growable: false),
      sortChoice,
    );

    // Stitch 100: folder cards share the grid on Tất cả / Thư mục;
    // category filters show matching documents only.
    final showFolders =
        safe.selectedFolder == null &&
        query.isEmpty &&
        safe.selectedLabel == null;
    // Existing labels must always appear in the filter row: merge
    // the synced label entities with labels assigned on documents,
    // so a failed label-entity fetch (or a locked placeholder sync
    // clearing state) never hides labels the user already created.
    final displayedLabels = mergeSafeLabels(
      serverLabels: safe.labels,
      documentLabels: [for (final d in safe.documents) ...d.labels],
    );
    // Built-in categories present on documents are converted into
    // real user labels on sync (see migrateSafeCategoryLabels);
    // the filter row below shows only those converted/custom
    // labels. This mapping only labels a row chip before the
    // one-time conversion has run.
    (String, Color) categoryFilterMeta(SafeStorageFilter filter) =>
        switch (filter) {
          SafeStorageFilter.idCard => ('CCCD / ID', const Color(0xFF0369A1)),
          SafeStorageFilter.passport => (
            vi ? 'Hộ chiếu' : 'Passport',
            const Color(0xFF0F766E),
          ),
          SafeStorageFilter.finance => (
            vi ? 'Tài chính' : 'Finance',
            const Color(0xFF047857),
          ),
          SafeStorageFilter.photos => (
            vi ? 'Ảnh' : 'Photo',
            const Color(0xFF0369A1),
          ),
          SafeStorageFilter.notes => (vi ? 'Ghi chú' : 'Note', ov.primary),
          _ => (vi ? 'Tài liệu' : 'Document', ov.onSurfaceVariant),
        };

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

    // Row chip and filter chip share one mapping, so a document
    // always filters under the label printed on it.
    (String, Color) categoryOf(SafeDocumentItem doc) =>
        categoryFilterMeta(safeCategoryFilterOf(doc));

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
                  onTap: () => unawaited(
                    ref
                        .read(vaultPlusStateProvider.notifier)
                        .toggleFavoriteDocument(doc.id),
                  ),
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: OvIcon(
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
          if (listTile && doc.labels.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final label in doc.labels.take(2))
                  InkWell(
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    onTap: () {
                      final n = ref.read(vaultPlusStateProvider.notifier);
                      n.setSelectedFolder(null);
                      n.setSelectedLabel(label.name);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Color(label.colorValue).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: Color(label.colorValue),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              label.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall?.copyWith(
                                color: Color(label.colorValue),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (doc.labels.length > 2)
                  Text(
                    '+${doc.labels.length - 2}',
                    style: textTheme.labelSmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ],
        ],
      );
      // Once converted, the custom label chip above is the label;
      // never show the built-in category chip beside it (also after
      // rename/delete of the converted label).
      final showCategoryChip =
          !safe.convertedCategoryFilters.contains(safeCategoryFilterOf(doc)) &&
          !doc.labels.any((l) => l.key == catLabel.trim().toLowerCase());
      Widget labelChip(SafeLabel label) => InkWell(
        borderRadius: BorderRadius.circular(OvRadius.full),
        onTap: () {
          final n = ref.read(vaultPlusStateProvider.notifier);
          n.setSelectedFolder(null);
          n.setSelectedLabel(label.name);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: Color(label.colorValue).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(OvRadius.full),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: Color(label.colorValue),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                label.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  color: Color(label.colorValue),
                ),
              ),
            ],
          ),
        ),
      );
      // One fixed-height footer row: chips scroll/truncate on the
      // left, the ellipsis stays pinned on the same row at right.
      final foot = SizedBox(
        height: 28,
        child: Row(
          mainAxisSize: listTile ? MainAxisSize.min : MainAxisSize.max,
          children: [
            if (!listTile)
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    if (showCategoryChip) ...[
                      categoryChip(catLabel, catColor),
                      const SizedBox(width: 4),
                    ],
                    for (final label in doc.labels) ...[
                      labelChip(label),
                      const SizedBox(width: 4),
                    ],
                  ],
                ),
              )
            else if (showCategoryChip)
              Flexible(child: categoryChip(catLabel, catColor)),
            if (doc.isOfflineReady) ...[
              const SizedBox(width: 4),
              OvIcon(Symbols.cloud_done, size: 16, color: ov.success),
            ],
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              onPressed: () =>
                  showVaultPlusDocOptionsSheet(context, ref: ref, doc: doc),
              icon: OvIcon(
                Symbols.more_horiz,
                size: 20,
                color: ov.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
      return Material(
        // List view rows are flat on the app background (no white
        // card); grid view keeps the white card.
        color: listTile ? Colors.transparent : ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(listTile ? 0 : OvRadius.xl),
        child: InkWell(
          onTap: () =>
              openVaultPlusDocumentViewer(context, doc: doc, documents: docs),
          onLongPress: () =>
              showVaultPlusDocOptionsSheet(context, ref: ref, doc: doc),
          borderRadius: BorderRadius.circular(listTile ? 0 : OvRadius.xl),
          child: Padding(
            padding: listTile
                ? const EdgeInsets.symmetric(vertical: OvSpacing.gutterSm)
                : const EdgeInsets.all(OvSpacing.gutterSm),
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
                      const Spacer(),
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
      final thumb = ColoredBox(
        color: ov.surfaceContainerLow,
        child: Stack(
          children: [
            Center(
              child: Container(
                width: listTile ? 36 : 44,
                height: listTile ? 36 : 44,
                decoration: BoxDecoration(
                  color: ov.iconChipBg,
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: OvIcon(
                  Symbols.folder,
                  size: listTile ? 20 : 26,
                  color: ov.iconChipFg,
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
                      child: OvIcon(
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
      final foot = SizedBox(
        height: 28,
        child: Row(
          mainAxisSize: listTile ? MainAxisSize.min : MainAxisSize.max,
          children: [
            if (!listTile)
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: categoryChip(
                    vi ? 'Thư mục' : 'Folder',
                    ov.onSurfaceVariant,
                  ),
                ),
              )
            else
              Flexible(
                child: categoryChip(
                  vi ? 'Thư mục' : 'Folder',
                  ov.onSurfaceVariant,
                ),
              ),
            OvIcon(Symbols.arrow_forward, size: 20, color: ov.primary),
          ],
        ),
      );
      return Material(
        // List view rows are flat on the app background (no white
        // card); grid view keeps the white card.
        color: listTile ? Colors.transparent : ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(listTile ? 0 : OvRadius.xl),
        child: InkWell(
          onTap: openFolder,
          onLongPress: openOptions,
          borderRadius: BorderRadius.circular(listTile ? 0 : OvRadius.xl),
          child: Padding(
            padding: listTile
                ? const EdgeInsets.symmetric(vertical: OvSpacing.gutterSm)
                : const EdgeInsets.all(OvSpacing.gutterSm),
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
                      const Spacer(),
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
              key: const PageStorageKey('vault-plus-list'),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: _searchMode ? 1 : 0),
                      duration: const Duration(milliseconds: 340),
                      curve: Curves.easeOutCubic,
                      builder: (context, collapse, _) => ClipPath(
                        clipper: _VaultPlusHeroClipper(collapse: collapse),
                        child: Container(
                          width: double.infinity,
                          height: 212 - 140 * collapse,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: ov.accentHeroGradient,
                              stops: const [0.0, 0.55, 1.0],
                            ),
                          ),
                          child: CustomPaint(
                            painter: const _VaultPlusRadarPainter(),
                            child: Stack(
                              children: [
                                Positioned(
                                  top: 16,
                                  left: 16,
                                  right: 16,
                                  height: 40,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        // Tap anywhere on the pill
                                        // focuses search and raises the
                                        // keyboard (Bùi 2026-12-20).
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () =>
                                              _searchFocusNode.requestFocus(),
                                          child: Container(
                                            height: 40,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: OvSpacing.gutterMd,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Color.lerp(
                                                ov.accentSurfaceDeep,
                                                Colors.black,
                                                0.35,
                                              )!.withValues(alpha: 0.60),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    OvRadius.full,
                                                  ),
                                            ),
                                            child: Row(
                                              children: [
                                                OvIcon(
                                                  Symbols.search,
                                                  size: 20,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.65),
                                                ),
                                                const SizedBox(
                                                  width: OvSpacing.gutterSm,
                                                ),
                                                Expanded(
                                                  child: TextField(
                                                    controller: _searchCtrl,
                                                    focusNode: _searchFocusNode,
                                                    onTapOutside: (_) =>
                                                        FocusManager
                                                            .instance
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
                                                if (query.isNotEmpty ||
                                                    _searchMode)
                                                  InkWell(
                                                    customBorder:
                                                        const CircleBorder(),
                                                    onTap: () {
                                                      _searchCtrl.clear();
                                                      _searchFocusNode
                                                          .unfocus();
                                                      setState(
                                                        () =>
                                                            _searchMode = false,
                                                      );
                                                    },
                                                    child: OvIcon(
                                                      Symbols.close,
                                                      size: 18,
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: 0.75,
                                                          ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: 48 * (1 - collapse),
                                        child: ClipRect(
                                          child: OverflowBox(
                                            maxWidth: 48,
                                            alignment: Alignment.centerRight,
                                            child: Opacity(
                                              opacity: (1 - collapse).clamp(
                                                0.0,
                                                1.0,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const SizedBox(
                                                    width: OvSpacing.gutterSm,
                                                  ),
                                                  Tooltip(
                                                    message: l10n.quickSettings,
                                                    child: InkWell(
                                                      customBorder:
                                                          const CircleBorder(),
                                                      onTap: () => context.push(
                                                        '/vault-plus/settings',
                                                      ),
                                                      child: const SizedBox(
                                                        width: 40,
                                                        height: 40,
                                                        child: OvIcon(
                                                          Symbols.settings,
                                                          size: 24,
                                                          color: Colors.white,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Positioned(
                                  left: 16,
                                  bottom: 20,
                                  width: infoW,
                                  child: IgnorePointer(
                                    ignoring: collapse > 0.05,
                                    child: Opacity(
                                      opacity: (1 - collapse * 1.8).clamp(
                                        0.0,
                                        1.0,
                                      ),
                                      child: Transform.translate(
                                        offset: Offset(0, collapse * 14),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Color.lerp(
                                                  ov.accentSurfaceDeep,
                                                  Colors.black,
                                                  0.35,
                                                )!.withValues(alpha: 0.70),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      OvRadius.full,
                                                    ),
                                              ),
                                              child: Text(
                                                'Vault+',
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
                                              style: textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: Colors.white
                                                        .withValues(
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
                                            // The label starts at the left and
                                            // travels with the leading edge of
                                            // the fill, clamping inside the bar
                                            // near full so it never clips.
                                            TweenAnimationBuilder<double>(
                                              tween: Tween<double>(
                                                begin: 0,
                                                end: usedRatio.toDouble(),
                                              ),
                                              duration: const Duration(
                                                milliseconds: 450,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              builder: (context, animatedRatio, _) {
                                                return LayoutBuilder(
                                                  builder: (context, constraints) {
                                                    const labelReserve = 46.0;
                                                    final fillWidth =
                                                        constraints.maxWidth *
                                                        animatedRatio;
                                                    final labelLeft =
                                                        (fillWidth + 6).clamp(
                                                          8.0,
                                                          (constraints.maxWidth -
                                                                  labelReserve -
                                                                  8)
                                                              .clamp(
                                                                8.0,
                                                                double.infinity,
                                                              ),
                                                        );
                                                    return Stack(
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      children: [
                                                        ClipRRect(
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                OvRadius.full,
                                                              ),
                                                          child: SizedBox(
                                                            height: 18,
                                                            child: Stack(
                                                              fit: StackFit
                                                                  .expand,
                                                              children: [
                                                                ColoredBox(
                                                                  color:
                                                                      Color.lerp(
                                                                        ov.accentSurfaceDeep,
                                                                        Colors
                                                                            .black,
                                                                        0.35,
                                                                      )!.withValues(
                                                                        alpha:
                                                                            0.45,
                                                                      ),
                                                                ),
                                                                FractionallySizedBox(
                                                                  alignment:
                                                                      Alignment
                                                                          .centerLeft,
                                                                  widthFactor:
                                                                      animatedRatio,
                                                                  child: ColoredBox(
                                                                    color: ov
                                                                        .onPrimaryContainer,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                        Positioned(
                                                          left: labelLeft,
                                                          child: Text(
                                                            usedLabel,
                                                            maxLines: 1,
                                                            style:
                                                                OpenVaultTheme.monoStyle(
                                                                  fontSize: 11,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: Colors
                                                                      .white,
                                                                ).copyWith(),
                                                          ),
                                                        ),
                                                      ],
                                                    );
                                                  },
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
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
                      child: IgnorePointer(
                        ignoring: _searchMode,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 220),
                          opacity: _searchMode ? 0 : 1,
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 340),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.bottomRight,
                            scale: _searchMode ? 0.6 : 1,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Tooltip(
                                  message: l10n.vaultPlusCaptureCamera,
                                  child: Material(
                                    key: TourTargets.key('vp-ram-camera'),
                                    color: ov.primaryContainer,
                                    shape: const CircleBorder(),
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () =>
                                          captureVaultPlusRamPhotoAndImport(
                                            context,
                                            ref: ref,
                                          ),
                                      child: const SizedBox(
                                        width: 52,
                                        height: 52,
                                        child: OvIcon(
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
                                    key: TourTargets.key('vp-autolock'),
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
                                        child: OvIcon(
                                          Symbols.lock,
                                          size: 24,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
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
                if (safe.pendingMetadataSync || safe.metadataConflict) ...[
                  const SizedBox(height: OvSpacing.gutterMd),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterMd,
                      vertical: OvSpacing.gutterSm,
                    ),
                    decoration: BoxDecoration(
                      color: safe.metadataConflict
                          ? ov.errorContainer
                          : ov.warningSoft,
                      borderRadius: BorderRadius.circular(OvRadius.md),
                    ),
                    child: Row(
                      children: [
                        OvIcon(
                          safe.metadataConflict
                              ? Symbols.warning
                              : Symbols.sync,
                          size: 18,
                          color: safe.metadataConflict ? ov.error : ov.warning,
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Expanded(
                          child: Text(
                            safe.metadataConflict
                                ? (vi
                                      ? 'Thay đổi đang chờ xử lý xung đột. Bản trên máy này vẫn được giữ, chưa ghi đè máy khác.'
                                      : 'A change is waiting on a conflict. This device\'s version is kept and has not overwritten the other device.')
                                : (vi
                                      ? 'Thay đổi đã lưu trên máy, đang chờ đồng bộ.'
                                      : 'Changes are saved on this device and waiting to sync.'),
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurface,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => ref
                              .read(vaultPlusStateProvider.notifier)
                              .syncSafeFromServer(),
                          child: Text(vi ? 'Thử lại' : 'Retry'),
                        ),
                      ],
                    ),
                  ),
                ],
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: _searchMode ? 1 : 0),
                  duration: const Duration(milliseconds: 340),
                  curve: Curves.easeOutCubic,
                  builder: (context, collapse, _) => ClipRect(
                    child: SizedBox(
                      // Keep breathing room above the section toolbar
                      // when the filter row has collapsed in search mode.
                      height: 72 * (1 - collapse) + 20 * collapse,
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        maxHeight: 72,
                        child: Opacity(
                          opacity: (1 - collapse * 1.6).clamp(0.0, 1.0),
                          child: Column(
                            children: [
                              const SizedBox(height: OvSpacing.gutterLg),
                              // Label row: only user labels
                              // (including converted category
                              // labels), then create. Tap filters,
                              // tap again clears; long-press manages.
                              IgnorePointer(
                                ignoring: _searchMode,
                                child: GestureDetector(
                                  onLongPress: () =>
                                      showVaultPlusManageLabelsSheet(
                                        context,
                                        ref: ref,
                                      ),
                                  child: SingleChildScrollView(
                                    key: TourTargets.key('vp-filter-view'),
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        for (final label
                                            in displayedLabels) ...[
                                          _LabelFilterChip(
                                            label: label,
                                            selected:
                                                safe.selectedLabel
                                                    ?.trim()
                                                    .toLowerCase() ==
                                                label.key,
                                            onTap: () {
                                              final n = ref.read(
                                                vaultPlusStateProvider.notifier,
                                              );
                                              final isSelected =
                                                  safe.selectedLabel
                                                      ?.trim()
                                                      .toLowerCase() ==
                                                  label.key;
                                              n.setSelectedFolder(null);
                                              n.setSelectedLabel(
                                                isSelected ? null : label.name,
                                              );
                                            },
                                            onLongPress: () =>
                                                showVaultPlusManageLabelsSheet(
                                                  context,
                                                  ref: ref,
                                                ),
                                          ),
                                          const SizedBox(
                                            width: OvSpacing.gutterXs,
                                          ),
                                        ],
                                        _LabelCreateChip(
                                          label: vi
                                              ? 'Tạo label'
                                              : 'Create label',
                                          tooltip: vi
                                              ? 'Tạo label'
                                              : 'Create label',
                                          onTap: () =>
                                              showVaultPlusCreateLabelDialog(
                                                context,
                                                ref: ref,
                                              ),
                                        ),
                                        if (displayedLabels.isNotEmpty) ...[
                                          const SizedBox(
                                            width: OvSpacing.gutterXs,
                                          ),
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints:
                                                const BoxConstraints.tightFor(
                                                  width: 32,
                                                  height: 32,
                                                ),
                                            tooltip: vi
                                                ? 'Tuỳ biến nhãn'
                                                : 'Customise labels',
                                            onPressed: () =>
                                                showVaultPlusManageLabelsSheet(
                                                  context,
                                                  ref: ref,
                                                ),
                                            icon: OvIcon(
                                              Symbols.tune,
                                              size: 18,
                                              color: ov.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: OvSpacing.gutterLg),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Breadcrumb (Vault+ / folder) + count + view toggle.
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          if (safe.selectedFolder != null ||
                              safe.selectedLabel != null)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 26,
                                height: 36,
                              ),
                              tooltip: vi ? 'Quay lại' : 'Back',
                              onPressed: () {
                                final n = ref.read(
                                  vaultPlusStateProvider.notifier,
                                );
                                // One level: folder, then label.
                                if (safe.selectedFolder != null) {
                                  n.setSelectedFolder(null);
                                } else {
                                  n.setSelectedLabel(null);
                                }
                              },
                              icon: OvIcon(
                                Symbols.arrow_back,
                                size: 20,
                                color: ov.onSurface,
                              ),
                            ),
                          Expanded(
                            child: Row(
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.sm,
                                  ),
                                  onTap:
                                      safe.selectedFolder == null &&
                                          safe.selectedLabel == null
                                      ? null
                                      : () {
                                          final n = ref.read(
                                            vaultPlusStateProvider.notifier,
                                          );
                                          n.setSelectedFolder(null);
                                          n.setSelectedLabel(null);
                                        },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      'Vault+',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.titleSmall?.copyWith(
                                        color:
                                            safe.selectedFolder == null &&
                                                safe.selectedLabel == null
                                            ? ov.onSurface
                                            : ov.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                if (safe.selectedFolder != null ||
                                    safe.selectedLabel != null) ...[
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: Text(
                                      '/',
                                      style: textTheme.titleSmall?.copyWith(
                                        color: ov.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: Text(
                                      safe.selectedFolder ??
                                          safe.selectedLabel!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.titleSmall?.copyWith(
                                        color: ov.onSurface,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const OvSortButton(contextKey: 'vaultplus', iconOnly: true),
                    const SizedBox(width: OvSpacing.gutterSm),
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
                            Tooltip(
                              message: label,
                              child: Semantics(
                                button: true,
                                selected: safe.isGridView == isGrid,
                                label: label,
                                child: Material(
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
                                            .read(
                                              vaultPlusStateProvider.notifier,
                                            )
                                            .toggleGridView();
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      child: OvIcon(
                                        icon,
                                        size: 18,
                                        color: safe.isGridView == isGrid
                                            ? ov.onPrimary
                                            : ov.onSurfaceVariant,
                                      ),
                                    ),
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
                            color: ov.primaryContainer.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: hasActiveFilter
                              ? OvIcon(
                                  Symbols.search_off,
                                  size: 26,
                                  color: ov.primaryContainer,
                                )
                              : VaultPlusIcon(
                                  size: 28,
                                  color: ov.primaryContainer,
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
                              n.setSelectedFolder(null);
                              n.setSelectedLabel(null);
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
                  // Flat rows on the background, hairline dividers.
                  if (showFolders)
                    for (final folder in safe.folders) ...[
                      buildFolderCard(folder, listTile: true),
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 72,
                        color: ov.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ],
                  for (final doc in docs) ...[
                    buildDocCard(doc, listTile: true),
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 72,
                      color: ov.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ],
                ],

                const SizedBox(height: OvSpacing.gutterLg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const OvIcon(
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
          if (!auth.vaultPlusTourSeen && auth.mobileTourSeen)
            TourCoachmarkOverlay(
              steps: OpenVaultTourSpecs.vaultPlusTour(l10n),
              onComplete: () =>
                  ref.read(authStateProvider.notifier).markVaultPlusTourSeen(),
              onSkip: () =>
                  ref.read(authStateProvider.notifier).markVaultPlusTourSeen(),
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
  const _VaultPlusHeroClipper({this.collapse = 0});

  /// 0 = full notched hero, 1 = search mode: the notch flattens
  /// into a plain rounded rectangle as the hero shrinks.
  final double collapse;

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
    final n = 1 - collapse.clamp(0.0, 1.0);
    return Path()
      ..moveTo(26, 0)
      ..lineTo(w - 26, 0)
      ..quadraticBezierTo(w, 0, w, 26)
      ..lineTo(w, h - 26 - 58 * n)
      ..quadraticBezierTo(w, h - 58 * n, w - 26, h - 58 * n)
      ..lineTo(w - 86, h - 58 * n)
      // Cubic approximation of the concentric circular arc.
      // Scaling every vertical offset by n morphs it into the
      // straight bottom edge in search mode; an arcToPoint with a
      // shrinking radius instead became a white semicircle bite.
      ..cubicTo(
        w - 103.67,
        h - 58 * n,
        w - 118,
        h - 43.67 * n,
        w - 118,
        h - 26 * n,
      )
      ..quadraticBezierTo(w - 118, h, w - 144, h)
      ..lineTo(26, h)
      ..quadraticBezierTo(0, h, 0, h - 26)
      ..lineTo(0, 26)
      ..quadraticBezierTo(0, 0, 26, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant _VaultPlusHeroClipper oldClipper) =>
      oldClipper.collapse != collapse;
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

/// Static dot + grid pattern inside Vault+ heroes (Stitch HTML:
/// 16px dots, 48px grid). Painted once, no animation.
class _VaultPlusHeroPatternPainter extends CustomPainter {
  const _VaultPlusHeroPatternPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.125)
      ..style = PaintingStyle.fill;
    for (double y = 8; y < size.height; y += 16) {
      for (double x = 8; x < size.width; x += 16) {
        canvas.drawCircle(Offset(x, y), 1, dotPaint);
      }
    }
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.033)
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += 48) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += 48) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
    final textTheme = Theme.of(context).textTheme;
    final rem = widget.cooldownUntil == null
        ? 0
        : widget.cooldownUntil!
              .difference(DateTime.now())
              .inSeconds
              .clamp(0, 900);
    final m = (rem ~/ 60).toString().padLeft(2, '0');
    final s = (rem % 60).toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(OvRadius.md),
      ),
      child: Column(
        children: [
          Text(
            context.l10n.vaultPlusTimeRemainingUntilAutoUnlock.toUpperCase(),
            textAlign: TextAlign.center,
            style: textTheme.labelSmall?.copyWith(
              color: const Color(0xFFFDE68A),
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Text(
            '$m:$s',
            style:
                OpenVaultTheme.monoStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ).copyWith(
                  height: 52 / 48,
                  letterSpacing: -1,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(OvRadius.full),
              child: LinearProgressIndicator(
                value: (rem / 900).clamp(0.02, 1.0),
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.25),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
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
    final icon = doc.isPdf
        ? Symbols.picture_as_pdf
        : doc.isImage
        ? Symbols.image
        : doc.isQuickNote
        ? Symbols.sticky_note_2
        : Symbols.description;
    return ColoredBox(
      color: ov.surfaceContainerLow,
      child: Center(
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: ov.iconChipBg,
            borderRadius: BorderRadius.circular(OvRadius.standard),
          ),
          child: OvIcon(icon, size: 24, color: ov.iconChipFg),
        ),
      ),
    );
  }
}

class _LabelFilterChip extends StatelessWidget {
  const _LabelFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final SafeLabel label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final color = Color(label.colorValue);
    return Material(
      color: selected
          ? color
          : ov.surfaceContainerLowest.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(OvRadius.full),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(OvRadius.full),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterMd,
            vertical: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: selected ? Colors.white : color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  label.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: selected ? Colors.white : ov.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LabelCreateChip extends StatelessWidget {
  const _LabelCreateChip({
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final String? label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: ov.surfaceContainerLowest.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(OvRadius.full),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(OvRadius.full),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterMd,
              vertical: 6,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OvIcon(Symbols.add, size: 16, color: ov.primary),
                if (label != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    label!,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: ov.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Stitch field pattern (106): label above, matte rounded-2xl container,
/// transparent input, optional strength badge pill. No nested boxy outline.

/// Expanding pulse ring behind the Vault+ fingerprint orb
/// (Opt B). Small, short-lived visual only; respects reduced motion.
class _BioPulseRing extends StatefulWidget {
  const _BioPulseRing({required this.delay});

  final double delay;

  @override
  State<_BioPulseRing> createState() => _BioPulseRingState();
}

class _BioPulseRingState extends State<_BioPulseRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    if (MediaQuery.disableAnimationsOf(context)) {
      return Container(
        width: 144,
        height: 144,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: ov.primaryContainer.withValues(alpha: 0.22),
          ),
        ),
      );
    }
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = (_ctrl.value + widget.delay) % 1.0;
        final eased = Curves.easeOutCubic.transform(t);
        return Transform.scale(
          scale: 0.92 + 0.30 * eased,
          child: Container(
            width: 144,
            height: 144,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: ov.primaryContainer.withValues(
                  alpha: (0.32 * (1 - eased)).clamp(0.0, 1.0),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OvFlatField extends StatelessWidget {
  const _OvFlatField({
    required this.label,
    required this.controller,
    required this.icon,
    this.hintText,
    this.obscureText = false,
    this.badgeText,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final String? hintText;
  final bool obscureText;
  final String? badgeText;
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
              OvIcon(icon, size: 20, color: ov.primary),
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
            OvIcon(icon, color: ov.primary),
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
                  ? OvIcon(Symbols.check, size: 16, color: ov.onPrimary)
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
