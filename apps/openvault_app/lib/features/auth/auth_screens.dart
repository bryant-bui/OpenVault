import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/account_avatar.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../core/widgets/vault_door_reveal.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/ov_popup_dialog.dart';
import '../../core/widgets/ov_icon.dart';

/// 1:1 Stitch Login (`LOGIN.html`) & Register (`REGISTER.html` Opt A).
class LoginRegisterScreen extends ConsumerStatefulWidget {
  const LoginRegisterScreen({super.key, this.initialRegister = false});

  final bool initialRegister;

  @override
  ConsumerState<LoginRegisterScreen> createState() =>
      _LoginRegisterScreenState();
}

class _LoginRegisterScreenState extends ConsumerState<LoginRegisterScreen> {
  late bool _isRegister;
  bool _showCustomServer = false;
  bool _obscure = true;
  String? _localError;

  late final TextEditingController _serverCtrl;
  final _emailCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _hintCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _isRegister = widget.initialRegister;
    final auth = ref.read(authStateProvider);
    final storedServer = auth.serverUrl.trim();
    // Never prefill a placeholder/default host as if it were the user's
    // server: start from a bare 'https://' (host hint shows the rest)
    // until a real one is saved; a stored real URL is kept as-is.
    final isPlaceholderServer =
        storedServer.contains('example.com') ||
        storedServer.contains('vault.openvault.') ||
        storedServer.contains('127.0.0.1') ||
        storedServer.contains('localhost');
    _serverCtrl = TextEditingController(
      text: (isPlaceholderServer || storedServer.isEmpty)
          ? 'https://'
          : storedServer,
    );
    if (auth.email.isNotEmpty) {
      _emailCtrl.text = auth.email;
    }
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    _emailCtrl.dispose();
    _usernameCtrl.dispose();
    _displayNameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _hintCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _localError = null);

    if (_isRegister) {
      if (_passwordCtrl.text.length < 8) {
        setState(() {
          _localError = context.l10n.authMasterPasswordTooShort;
        });
        return;
      }
      if (_passwordCtrl.text != _confirmCtrl.text) {
        setState(() {
          _localError = context.l10n.authConfirmPasswordMismatch;
        });
        return;
      }
    }

    // Bare scheme prefill counts as no server entered (same as empty).
    final rawServer = _serverCtrl.text.trim();
    final serverUrl = (rawServer == 'https://' || rawServer == 'http://')
        ? ''
        : rawServer;
    final notifier = ref.read(authStateProvider.notifier);
    final ok = _isRegister
        ? await notifier.registerAccount(
            serverUrl: serverUrl,
            email: _emailCtrl.text,
            masterPassword: _passwordCtrl.text,
            displayName: _displayNameCtrl.text.trim(),
            username: _usernameCtrl.text.trim(),
            passwordHint: _hintCtrl.text.trim(),
          )
        : await notifier.signIn(
            serverUrl: serverUrl,
            email: _emailCtrl.text,
            masterPassword: _passwordCtrl.text,
          );
    if (!mounted || !ok) return;

    if (_isRegister) {
      final recoveryCode = ref.read(authStateProvider).recoveryKitCode;
      if (recoveryCode != null && recoveryCode.isNotEmpty) {
        await ovShowDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _RecoveryKitDialog(code: recoveryCode),
        );
      }
    }
    if (mounted) {
      context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
    }
  }

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else if (_isRegister) {
      setState(() {
        _isRegister = false;
        _localError = null;
      });
    } else {
      context.go('/onboarding');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final auth = ref.watch(authStateProvider);
    final errorMsg = _localError ?? auth.lastError;

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          bottom: !_isRegister,
          child: _isRegister
              ? _buildRegisterBody(context, ov, auth, errorMsg)
              : _buildLoginBody(context, ov, auth, errorMsg),
        ),
      ),
    );
  }

  Widget _buildLoginBody(
    BuildContext context,
    OpenVaultThemeTokens ov,
    AuthState auth,
    String? errorMsg,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final currentLocaleCode = ref.watch(appLocaleProvider).languageCode;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.pageMargin,
            OvSpacing.gutterXl,
            OvSpacing.pageMargin,
            OvSpacing.gutterMd,
          ),
          child: Row(
            children: [
              _GlassBackOrb(onTap: _handleBack),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                  ),
                  child: Text(
                    'Zero-Knowledge',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              _LoginLanguageButton(
                currentCode: currentLocaleCode,
                tooltip: context.l10n.settingsLanguage,
                onSelect: (code) =>
                    ref.read(appLocaleProvider.notifier).select(Locale(code)),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  0,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterXl,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - OvSpacing.gutterXl,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Brand Identity. The Hero tag matches Splash,
                      // so the logo flies from the centre of Splash
                      // into this login header and shrinks 112 -> 80.
                      Hero(
                        tag: 'openvault-splash-logo',
                        flightShuttleBuilder:
                            (
                              flightContext,
                              animation,
                              flightDirection,
                              fromHeroContext,
                              toHeroContext,
                            ) => const Material(
                              type: MaterialType.transparency,
                              child: Image(
                                image: AssetImage(
                                  'assets/images/openvault_logo.png',
                                ),
                                fit: BoxFit.contain,
                              ),
                            ),
                        child: Image.asset(
                          'assets/images/openvault_logo.png',
                          width: 80,
                          height: 80,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterMd),
                      Text(
                        context.l10n.appName,
                        style: textTheme.displayLarge?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterXs),
                      Text(
                        context.l10n.authVaultTagline,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: ov.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterXl),
                      // Sign-In Liquid Glass Card
                      OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        showBorder: false,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor: ov.surfaceContainerLowest.withValues(
                          alpha: 0.80,
                        ),
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Collapsible Server Selector
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterMd,
                                vertical: OvSpacing.gutterSm,
                              ),
                              decoration: BoxDecoration(
                                color: ov.surfaceContainerLow.withValues(
                                  alpha: 0.85,
                                ),
                                borderRadius: BorderRadius.circular(
                                  OvRadius.md,
                                ),
                              ),
                              child: Row(
                                children: [
                                  OvIcon(
                                    Symbols.cloud,
                                    size: 18,
                                    color: ov.primary,
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Expanded(
                                    child: Text(
                                      context.l10n.authCloudServer,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: ov.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  InkWell(
                                    onTap: () => setState(
                                      () => _showCustomServer =
                                          !_showCustomServer,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.sm,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        _showCustomServer
                                            ? (context.l10n.authServerHide)
                                            : (context.l10n.authServerCustom),
                                        style: textTheme.labelSmall?.copyWith(
                                          color: ov.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_showCustomServer) ...[
                              const SizedBox(height: OvSpacing.gutterMd),
                              _LabeledField(
                                label: context.l10n.authServerUrlLabel,
                                child: _StitchInput(
                                  controller: _serverCtrl,
                                  hintText: 'vault.example.com',
                                  mono: true,
                                  keyboardType: TextInputType.url,
                                ),
                              ),
                            ],
                            const SizedBox(height: OvSpacing.gutterMd),
                            _LabeledField(
                              label: context.l10n.authEmailOrUsernameLabel,
                              child: _StitchInput(
                                controller: _emailCtrl,
                                hintText: context.l10n.authEmailOrUsernameHint,
                                keyboardType: TextInputType.emailAddress,
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterMd),
                            _LabeledField(
                              label: context.l10n.masterPassword,
                              child: _StitchInput(
                                controller: _passwordCtrl,
                                mono: true,
                                obscureText: _obscure,
                                onSubmitted: (_) => _submit(),
                                suffix: IconButton(
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: OvIcon(
                                    _obscure
                                        ? Symbols.visibility
                                        : Symbols.visibility_off,
                                    size: 20,
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                            if (errorMsg != null) ...[
                              const SizedBox(height: OvSpacing.gutterSm),
                              Text(
                                errorMsg,
                                style: textTheme.bodySmall?.copyWith(
                                  color: ov.error,
                                ),
                              ),
                            ],
                            const SizedBox(height: OvSpacing.gutterLg),
                            Row(
                              children: [
                                Expanded(
                                  child: _PrimaryActionButton(
                                    label: context.l10n.authSignInButton,
                                    busy: auth.isBusy,
                                    borderRadius: OvRadius.xl,
                                    onTap: auth.isBusy ? null : _submit,
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Expanded(
                                  child: Material(
                                    color: ov.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.xl,
                                    ),
                                    child: InkWell(
                                      onTap: () => setState(() {
                                        _isRegister = true;
                                        _localError = null;
                                      }),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.xl,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: OvSpacing.gutterMd,
                                          horizontal: OvSpacing.gutterMd,
                                        ),
                                        child: Center(
                                          child: Text(
                                            context
                                                .l10n
                                                .authCreateAccountButton,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.labelLarge
                                                ?.copyWith(color: ov.primary),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterXl),
                      const _EncryptionFooter(),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRegisterBody(
    BuildContext context,
    OpenVaultThemeTokens ov,
    AuthState auth,
    String? errorMsg,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Top Atmospheric Vault Hero
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    OvSpacing.gutterLg,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _GlassBackOrb(onTap: _handleBack),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterMd,
                              vertical: OvSpacing.gutterXs,
                            ),
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLowest.withValues(
                                alpha: 0.80,
                              ),
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                            ),
                            child: Text(
                              'Zero-Knowledge',
                              style: textTheme.labelSmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: ov.primaryContainer,
                          borderRadius: BorderRadius.circular(OvRadius.xl),
                        ),
                        alignment: Alignment.center,
                        child: const OpenVaultVaultEmblem(size: 40),
                      ),
                      const SizedBox(height: OvSpacing.gutterMd),
                      Text(
                        context.l10n.authCreateAccountTitle,
                        textAlign: TextAlign.center,
                        style: textTheme.headlineLarge?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterXs),
                      Text(
                        context.l10n.authRegisterSubtitle,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: ov.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                // Elevated Liquid Glass Bottom Sheet
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(OvRadius.xl),
                  ),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLowest,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(OvRadius.xl),
                        ),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        OvSpacing.pageMargin,
                        OvSpacing.gutterLg,
                        OvSpacing.pageMargin,
                        OvSpacing.gutterXl +
                            MediaQuery.viewPaddingOf(context).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Segmented Mode Switcher
                          Container(
                            padding: const EdgeInsets.all(OvSpacing.gutterXs),
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerHigh.withValues(
                                alpha: 0.80,
                              ),
                              borderRadius: BorderRadius.circular(OvRadius.md),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () => setState(() {
                                      _isRegister = false;
                                      _localError = null;
                                    }),
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.sm,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: OvSpacing.gutterSm,
                                      ),
                                      child: Center(
                                        child: Text(
                                          context.l10n.authSignInButton,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.labelLarge?.copyWith(
                                            color: ov.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterXs),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: OvSpacing.gutterSm,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.surfaceContainerLowest,
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.sm,
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        context.l10n.authCreateAccountButton,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.labelLarge?.copyWith(
                                          color: ov.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterLg),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                context.l10n.authServerUrlLabel,
                                style: textTheme.labelSmall?.copyWith(
                                  color: ov.primary,
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  context.l10n.authCloudName,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterXs),
                          _StitchInput(
                            controller: _serverCtrl,
                            hintText: 'vault.example.com',
                            prefixIcon: Symbols.cloud,
                            prefixColor: ov.primary,
                            mono: true,
                            height: 44,
                            keyboardType: TextInputType.url,
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _LabeledField(
                            label: 'Email',
                            child: _StitchInput(
                              controller: _emailCtrl,
                              prefixIcon: Symbols.mail,
                              height: 44,
                              keyboardType: TextInputType.emailAddress,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _LabeledField(
                            label: context.l10n.authUsernameLabel,
                            child: _StitchInput(
                              controller: _usernameCtrl,
                              prefixIcon: Symbols.alternate_email,
                              mono: true,
                              height: 44,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _LabeledField(
                            label: context.l10n.authDisplayNameLabel,
                            child: _StitchInput(
                              controller: _displayNameCtrl,
                              prefixIcon: Symbols.person,
                              height: 44,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _LabeledField(
                            label: context.l10n.masterPassword,
                            child: _StitchInput(
                              controller: _passwordCtrl,
                              prefixIcon: Symbols.lock,
                              mono: true,
                              height: 44,
                              obscureText: _obscure,
                              suffix: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: OvIcon(
                                  _obscure
                                      ? Symbols.visibility
                                      : Symbols.visibility_off,
                                  size: 20,
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _LabeledField(
                            label: context.l10n.authConfirmMasterPassword,
                            child: _StitchInput(
                              controller: _confirmCtrl,
                              prefixIcon: Symbols.verified_user,
                              mono: true,
                              height: 44,
                              obscureText: true,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _LabeledField(
                            label: context.l10n.authPasswordHintLabel,
                            child: _StitchInput(
                              controller: _hintCtrl,
                              prefixIcon: Symbols.lightbulb,
                              hintText: context.l10n.authPasswordHintExample,
                              height: 44,
                            ),
                          ),
                          if (errorMsg != null) ...[
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              errorMsg,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.error,
                              ),
                            ),
                          ],
                          const SizedBox(height: OvSpacing.gutterLg),
                          _PrimaryActionButton(
                            label: context.l10n.authCreateVaultButton,
                            iconAfter: Symbols.arrow_forward,
                            busy: auth.isBusy,
                            height: 48,
                            borderRadius: OvRadius.md,
                            onTap: auth.isBusy ? null : _submit,
                          ),
                          const SizedBox(height: OvSpacing.gutterLg),
                          const _EncryptionFooter(),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RecoveryKitDialog extends ConsumerStatefulWidget {
  const _RecoveryKitDialog({required this.code});

  final String code;

  @override
  ConsumerState<_RecoveryKitDialog> createState() => _RecoveryKitDialogState();
}

class _RecoveryKitDialogState extends ConsumerState<_RecoveryKitDialog> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    return OvPopupDialog(
      icon: Symbols.key,
      title: l10n.authRecoveryKitSavedTitle,
      message: l10n.authRecoveryKitSavedBody,
      actions: [
        OvPopupAction.secondary(
          label: _copied ? (context.l10n.copied) : l10n.copyCode,
          icon: _copied ? Symbols.check : Symbols.content_copy,
          onPressed: () {
            ref
                .read(clipboardCountdownProvider.notifier)
                .copySensitive(
                  label: context.l10n.authRecoveryKeyLabel,
                  value: widget.code,
                );
            setState(() => _copied = true);
          },
        ),
        OvPopupAction.primary(
          label: l10n.tourDone,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(OvSpacing.gutterMd),
            decoration: BoxDecoration(
              color: ov.accentSoft,
              borderRadius: BorderRadius.circular(OvRadius.standard),
            ),
            child: SelectableText(
              widget.code,
              style: OpenVaultTheme.monoStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: ov.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 1:1 Stitch Unlock (`UNLOCK.html`); biometric uses the system prompt only.
/// Strictly Master Password + Biometrics (0% Mobile PIN).
class UnlockScreen extends ConsumerStatefulWidget {
  const UnlockScreen({super.key, this.biometricAuthenticator});

  final Future<bool> Function(String reason)? biometricAuthenticator;

  @override
  ConsumerState<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends ConsumerState<UnlockScreen> {
  final _pwCtrl = TextEditingController();
  bool _obscure = true;
  bool _biometricInFlight = false;
  String? _biometricError;

  @override
  void dispose() {
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _openBiometricAndAuth() async {
    if (_biometricInFlight) return;
    _biometricInFlight = true;
    // Only the Android system biometric prompt is shown; no custom dialog.
    setState(() => _biometricError = null);
    final reason = context.l10n.fingerprintUnlock;
    bool passed = true;
    var skipPrompt = false;
    if (widget.biometricAuthenticator != null) {
      try {
        passed = await widget.biometricAuthenticator!(reason);
        skipPrompt = passed;
      } catch (_) {
        passed = false;
      }
    }
    if (passed) {
      vaultDoorRevealPending = true;
      // Repository shows exactly one system prompt: local_auth for warm
      // lock, Keystore storage read for cold start.
      final ok = await ref
          .read(authStateProvider.notifier)
          .unlockWithBiometrics(skipPromptForTest: skipPrompt);
      _biometricInFlight = false;
      if (ok && mounted) {
        context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
        return;
      }
      vaultDoorRevealPending = false;
      // Fingerprint passed but vault could not restore (e.g. password
      // needed once after restart): auth.lastError already explains it.
      return;
    }
    _biometricInFlight = false;
    if (!mounted) return;
    {
      setState(() {
        _biometricError = context.l10n.authBiometricFailed;
      });
    }
  }

  Future<void> _unlockPassword() async {
    vaultDoorRevealPending = true;
    final ok = await ref
        .read(authStateProvider.notifier)
        .unlockWithMasterPassword(_pwCtrl.text);
    if (!ok) vaultDoorRevealPending = false;
    if (ok && mounted) {
      context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
    }
  }

  String _displayName(String email, AppLocalizations l10n) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return l10n.authDefaultUserName;
    final local = trimmed.split('@').first.replaceAll('.', ' ').trim();
    if (local.isEmpty) return trimmed;
    return local
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final auth = ref.watch(authStateProvider);
    final textTheme = Theme.of(context).textTheme;
    final name = auth.displayName.trim().isNotEmpty
        ? auth.displayName.trim()
        : _displayName(auth.email, context.l10n);

    return Scaffold(
      backgroundColor: ov.surface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          DotWaveBackground(
            mode: ref.watch(dynamicBackgroundProvider),
            enabled: ref.watch(dynamicBgEnabledProvider),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Vault Door Texture Band + Overlapping Emblem Seam
                  Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.bottomCenter,
                    children: [
                      Container(
                        height: 208,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0, -0.1),
                            radius: 0.9,
                            colors: [
                              ov.primaryContainer.withValues(alpha: 0.14),
                              ov.surface.withValues(alpha: 0.0),
                            ],
                          ),
                          border: Border(
                            bottom: BorderSide(
                              color: ov.outlineVariant.withValues(alpha: 0.45),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: -44,
                        // Same Hero tag as Splash: the logo flies
                        // up into exactly this emblem (the cold-start
                        // destination is Unlock, not Login).
                        child: Hero(
                          tag: 'openvault-splash-logo',
                          flightShuttleBuilder:
                              (
                                flightContext,
                                animation,
                                flightDirection,
                                fromHeroContext,
                                toHeroContext,
                              ) => AnimatedBuilder(
                                animation: animation,
                                builder: (context, _) {
                                  final t = Curves.easeOutCubic.transform(
                                    animation.value.clamp(0.0, 1.0),
                                  );
                                  return Material(
                                    type: MaterialType.transparency,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Opacity(
                                          opacity: 1 - t,
                                          child: const Image(
                                            image: AssetImage(
                                              'assets/images/openvault_logo.png',
                                            ),
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                        Opacity(
                                          opacity: t,
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: ov.surfaceContainerLowest,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: ov.primaryContainer,
                                                shape: BoxShape.circle,
                                              ),
                                              alignment: Alignment.center,
                                              child: OpenVaultVaultEmblem(
                                                size: 48,
                                                outerRingRadius: 22,
                                                keyholeColor: ov.onSurface,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                          child: Container(
                            width: 88,
                            height: 88,
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLowest,
                              shape: BoxShape.circle,
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                color: ov.primaryContainer,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: OpenVaultVaultEmblem(
                                size: 48,
                                outerRingRadius: 22,
                                keyholeColor: ov.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      OvSpacing.pageMargin,
                      64,
                      OvSpacing.pageMargin,
                      OvSpacing.section,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // User Greeting Row
                        Row(
                          children: [
                            AccountAvatar(
                              email: auth.email,
                              displayName: name,
                              avatarBase64: auth.avatarBase64,
                              size: 44,
                            ),
                            const SizedBox(width: OvSpacing.gutterMd),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.l10n.authUnlockWelcomeBack,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: ov.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleMedium?.copyWith(
                                      fontFamily:
                                          OpenVaultTheme.displayFontFamily,
                                      color: ov.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: OvSpacing.gutterXl),
                        // 56dp Liquid Glass Master Password Field
                        OvLiquidGlassSurface(
                          style: OvGlassStyle.surface,
                          showBorder: false,
                          borderRadius: BorderRadius.circular(OvRadius.md),
                          tintColor: ov.surfaceContainerLowest.withValues(
                            alpha: 0.90,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterMd,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 56),
                            child: Row(
                              children: [
                                OvIcon(
                                  Symbols.lock,
                                  size: 20,
                                  color: ov.onSurfaceVariant,
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Expanded(
                                  child: TextField(
                                    controller: _pwCtrl,
                                    obscureText: _obscure,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: ov.onSurface,
                                    ),
                                    decoration: InputDecoration(
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                      hintText: context
                                          .l10n
                                          .authUnlockMasterPasswordHint,
                                      hintStyle: textTheme.bodyMedium?.copyWith(
                                        color: ov.onSurfaceVariant,
                                      ),
                                    ),
                                    onSubmitted: (_) => _unlockPassword(),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: OvIcon(
                                    _obscure
                                        ? Symbols.visibility
                                        : Symbols.visibility_off,
                                    size: 20,
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (auth.lastError != null) ...[
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            auth.lastError!,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.error,
                            ),
                          ),
                        ],
                        if (_biometricError != null) ...[
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            _biometricError!,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: OvSpacing.gutterLg),
                        // Primary Unlock + Fingerprint Action Row
                        Row(
                          children: [
                            Expanded(
                              child: _PrimaryActionButton(
                                label: context.l10n.authUnlockButton,
                                busy: auth.isBusy,
                                height: 48,
                                borderRadius: OvRadius.md,
                                onTap: auth.isBusy ? null : _unlockPassword,
                              ),
                            ),
                            if (auth.biometricEnabled) ...[
                              const SizedBox(width: OvSpacing.gutterMd),
                              SizedBox(
                                width: 48,
                                height: 48,
                                child: OvLiquidGlassSurface(
                                  style: OvGlassStyle.surface,
                                  showBorder: false,
                                  showShadow: false,
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.md,
                                  ),
                                  tintColor: ov.surfaceContainerLowest
                                      .withValues(alpha: 0.90),
                                  onTap: _openBiometricAndAuth,
                                  child: Center(
                                    child: OvIcon(
                                      Symbols.fingerprint,
                                      size: 22,
                                      color: ov.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: OvSpacing.gutterMd),
                        // Secondary Links
                        Row(
                          children: [
                            InkWell(
                              onTap: () => context.push('/auth/recovery'),
                              borderRadius: BorderRadius.circular(OvRadius.sm),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                  horizontal: 2,
                                ),
                                child: Text(
                                  context.l10n.authForgotPasswordLink,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: ov.primary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterLg),
                            InkWell(
                              onTap: () async {
                                await ref
                                    .read(authStateProvider.notifier)
                                    .signOut();
                                if (context.mounted) {
                                  context.go('/auth/login');
                                }
                              },
                              borderRadius: BorderRadius.circular(OvRadius.sm),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                  horizontal: 2,
                                ),
                                child: Text(
                                  context.l10n.authSignOutButton,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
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
        ],
      ),
    );
  }
}

/// 1:1 Stitch Forgot Master Password (`FORGOT_PASSWORD.html`).
class ForgotPasswordRecoveryScreen extends ConsumerStatefulWidget {
  const ForgotPasswordRecoveryScreen({super.key});

  @override
  ConsumerState<ForgotPasswordRecoveryScreen> createState() =>
      _ForgotPasswordRecoveryScreenState();
}

class _ForgotPasswordRecoveryScreenState
    extends ConsumerState<ForgotPasswordRecoveryScreen> {
  final _emailCtrl = TextEditingController();
  final _keyCtrl = TextEditingController();
  final _newPwCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    final storedEmail = ref.read(authStateProvider).email;
    if (storedEmail.isNotEmpty) {
      _emailCtrl.text = storedEmail;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _keyCtrl.dispose();
    _newPwCtrl.dispose();
    _confirmPwCtrl.dispose();
    super.dispose();
  }

  Future<void> _pasteKey() async {
    String? pasted;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain)
          .timeout(const Duration(milliseconds: 500));
      pasted = data?.text?.trim();
    } catch (_) {
      pasted = null;
    }
    if (!mounted) return;
    if (pasted != null && pasted.isNotEmpty) {
      setState(() {
        _localError = null;
        _keyCtrl.text = pasted!;
      });
    } else {
      setState(() {
        _localError = context.l10n.authClipboardEmpty;
      });
    }
  }

  Future<void> _submit() async {
    if (_emailCtrl.text.trim().isEmpty || _keyCtrl.text.trim().isEmpty) {
      setState(() {
        _localError = context.l10n.authRecoveryMissingEmailOrKey;
      });
      return;
    }
    if (_newPwCtrl.text.length < 8) {
      setState(() {
        _localError = context.l10n.authNewPasswordTooShort;
      });
      return;
    }
    if (_newPwCtrl.text != _confirmPwCtrl.text) {
      setState(() {
        _localError = context.l10n.authConfirmPasswordMismatch;
      });
      return;
    }
    setState(() {
      _localError = null;
      _submitting = true;
    });

    final ok = await ref
        .read(authStateProvider.notifier)
        .recoverWithUnifiedKey(
          email: _emailCtrl.text,
          recoveryKey: _keyCtrl.text,
          newMasterPassword: _newPwCtrl.text,
        );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final auth = ref.watch(authStateProvider);
    final textTheme = Theme.of(context).textTheme;
    final errorMsg = _localError ?? auth.lastError;

    return Scaffold(
      backgroundColor: ov.surface,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Patterned Royal Blue Hero Banner
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(OvRadius.xl),
              ),
              child: CustomPaint(
                painter: _RoyalHeroGridPainter(
                  baseColor: ov.primary,
                  highlightColor: ov.primaryContainer,
                  dotColor: ov.onPrimary,
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      OvSpacing.pageMargin,
                      OvSpacing.gutterXl,
                      OvSpacing.pageMargin,
                      OvSpacing.section,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            InkWell(
                              onTap: () {
                                if (context.canPop()) {
                                  context.pop();
                                } else {
                                  context.go('/auth/login');
                                }
                              },
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: ov.inverseSurface.withValues(
                                    alpha: 0.35,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: OvIcon(
                                  Symbols.arrow_back,
                                  size: 20,
                                  color: ov.onPrimary,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterMd,
                                vertical: OvSpacing.gutterXs,
                              ),
                              decoration: BoxDecoration(
                                color: ov.inverseSurface.withValues(
                                  alpha: 0.40,
                                ),
                                borderRadius: BorderRadius.circular(
                                  OvRadius.full,
                                ),
                              ),
                              child: Text(
                                context.l10n.authRecoveryEyebrow,
                                style: textTheme.labelSmall?.copyWith(
                                  color: ov.onPrimary,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: OvSpacing.gutterLg),
                        Text(
                          context.l10n.authRecoveryForgotTitle,
                          style: textTheme.headlineLarge?.copyWith(
                            color: ov.onPrimary,
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterXs),
                        Text(
                          context.l10n.authRecoverySubtitle,
                          style: textTheme.bodyMedium?.copyWith(
                            color: ov.onPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Recovery Form Sections
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterXl,
                OvSpacing.pageMargin,
                OvSpacing.section,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Step 1: Account & Recovery Key
                  OvLiquidGlassSurface(
                    style: OvGlassStyle.surface,
                    showBorder: false,
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                    tintColor: ov.surfaceContainerLowest.withValues(
                      alpha: 0.90,
                    ),
                    padding: const EdgeInsets.all(OvSpacing.gutterLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LabeledField(
                          label: context.l10n.authAccountEmailLabel,
                          child: _StitchInput(
                            controller: _emailCtrl,
                            prefixIcon: Symbols.mail,
                            height: 48,
                            keyboardType: TextInputType.emailAddress,
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterMd),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                context.l10n.authRecoveryKey32Label,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: _pasteKey,
                              borderRadius: BorderRadius.circular(OvRadius.sm),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    OvIcon(
                                      Symbols.content_paste,
                                      size: 15,
                                      color: ov.primary,
                                    ),
                                    const SizedBox(width: OvSpacing.gutterXs),
                                    Text(
                                      context.l10n.authPasteKeyButton,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: ov.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: OvSpacing.gutterXs),
                        TextField(
                          controller: _keyCtrl,
                          maxLines: 2,
                          style: OpenVaultTheme.monoStyle(
                            fontSize: 13,
                            color: ov.onSurface,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: ov.surfaceContainerLow,
                            hintText: 'OVRK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
                            hintStyle: OpenVaultTheme.monoStyle(
                              fontSize: 13,
                              color: ov.outline,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterMd,
                              vertical: OvSpacing.gutterSm,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(OvRadius.md),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(OvRadius.md),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  // Step 2: New Master Password
                  OvLiquidGlassSurface(
                    style: OvGlassStyle.surface,
                    showBorder: false,
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                    tintColor: ov.surfaceContainerLowest.withValues(
                      alpha: 0.90,
                    ),
                    padding: const EdgeInsets.all(OvSpacing.gutterLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LabeledField(
                          label: context.l10n.authNewMasterPassword,
                          child: _StitchInput(
                            controller: _newPwCtrl,
                            hintText: context.l10n.authNewPasswordMinLengthHint,
                            height: 48,
                            obscureText: _obscure,
                            suffix: IconButton(
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: OvIcon(
                                _obscure
                                    ? Symbols.visibility
                                    : Symbols.visibility_off,
                                size: 20,
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterMd),
                        _LabeledField(
                          label: context.l10n.authRecoveryConfirmMasterPassword,
                          child: _StitchInput(
                            controller: _confirmPwCtrl,
                            hintText:
                                context.l10n.authRecoveryReenterPasswordHint,
                            height: 48,
                            obscureText: true,
                            onSubmitted: (_) => _submit(),
                          ),
                        ),
                        const SizedBox(height: OvSpacing.gutterMd),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterMd,
                            vertical: OvSpacing.gutterSm,
                          ),
                          decoration: BoxDecoration(
                            color: ov.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(OvRadius.lg),
                          ),
                          child: Row(
                            children: [
                              OvIcon(Symbols.info, size: 16, color: ov.primary),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: Text(
                                  context.l10n.authRecoveryServerNote,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: OvSpacing.gutterSm),
                    Text(
                      errorMsg,
                      style: textTheme.bodySmall?.copyWith(color: ov.error),
                    ),
                  ],
                  const SizedBox(height: OvSpacing.gutterLg),
                  _PrimaryActionButton(
                    label: _submitting
                        ? (context.l10n.authRecoveryDecrypting)
                        : (context.l10n.authRecoverySubmitButton),
                    iconBefore: Symbols.lock_reset,
                    height: 48,
                    borderRadius: OvRadius.full,
                    busy: _submitting,
                    onTap: _submitting ? null : _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoyalHeroGridPainter extends CustomPainter {
  const _RoyalHeroGridPainter({
    required this.baseColor,
    required this.highlightColor,
    required this.dotColor,
  });

  final Color baseColor;
  final Color highlightColor;
  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = baseColor);

    final glowPaint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width * 0.85, size.height * 0.20),
        size.width * 0.65,
        [
          highlightColor.withValues(alpha: 0.45),
          baseColor.withValues(alpha: 0.0),
        ],
      );
    canvas.drawRect(Offset.zero & size, glowPaint);

    final dotPaint = Paint()..color = dotColor.withValues(alpha: 0.14);
    const step = 16.0;
    for (double y = 8; y < size.height; y += step) {
      for (double x = 8; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoyalHeroGridPainter oldDelegate) {
    return baseColor != oldDelegate.baseColor ||
        highlightColor != oldDelegate.highlightColor ||
        dotColor != oldDelegate.dotColor;
  }
}

class _GlassBackOrb extends StatelessWidget {
  const _GlassBackOrb({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return SizedBox(
      width: 40,
      height: 40,
      child: OvLiquidGlassSurface(
        style: OvGlassStyle.pill,
        showBorder: false,
        isCircle: true,
        tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.80),
        onTap: onTap,
        child: Center(
          child: OvIcon(Symbols.arrow_back, size: 20, color: ov.onSurface),
        ),
      ),
    );
  }
}

class _LoginLanguageButton extends StatelessWidget {
  const _LoginLanguageButton({
    required this.currentCode,
    required this.tooltip,
    required this.onSelect,
  });

  final String currentCode;
  final String tooltip;
  final ValueChanged<String> onSelect;

  Future<void> _openLanguageSheet(BuildContext context) async {
    final picked = await ovShowModalBottomSheet<String>(
      context: context,
      title: tooltip,
      isScrollControlled: true,
      useSafeArea: false,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OvSheetOptionRow(
              title: 'Tiếng Việt',
              selected: currentCode == 'vi',
              showCheck: true,
              onTap: () => Navigator.of(sheetContext).pop('vi'),
            ),
            OvSheetOptionRow(
              title: 'English',
              selected: currentCode == 'en',
              showCheck: true,
              onTap: () => Navigator.of(sheetContext).pop('en'),
            ),
          ],
        ),
      ),
    );
    if (picked != null && picked != currentCode) {
      onSelect(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Material(
            color: ov.surfaceContainerLowest,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _openLanguageSheet(context),
              child: Center(
                child: OvIcon(
                  Symbols.language,
                  size: 20,
                  color: ov.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: ov.onSurfaceVariant),
        ),
        const SizedBox(height: OvSpacing.gutterXs),
        child,
      ],
    );
  }
}

class _StitchInput extends StatelessWidget {
  const _StitchInput({
    required this.controller,
    this.hintText,
    this.prefixIcon,
    this.prefixColor,
    this.suffix,
    this.obscureText = false,
    this.mono = false,
    this.height,
    this.keyboardType,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String? hintText;
  final IconData? prefixIcon;
  final Color? prefixColor;
  final Widget? suffix;
  final bool obscureText;
  final bool mono;
  final double? height;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height ?? 0),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        onSubmitted: onSubmitted,
        style: mono
            ? OpenVaultTheme.monoStyle(fontSize: 13, color: ov.onSurface)
            : textTheme.bodyMedium?.copyWith(color: ov.onSurface),
        decoration: InputDecoration(
          filled: true,
          fillColor: ov.surfaceContainerLow.withValues(alpha: 0.65),
          hintText: hintText,
          hintStyle: textTheme.bodyMedium?.copyWith(color: ov.outline),
          prefixIcon: prefixIcon == null
              ? null
              : OvIcon(
                  prefixIcon,
                  size: 20,
                  color: prefixColor ?? ov.onSurfaceVariant,
                ),
          suffixIcon: suffix,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterMd,
            vertical: OvSpacing.gutterSm,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(OvRadius.md),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(OvRadius.md),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(OvRadius.md),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class _PrimaryActionButton extends StatelessWidget {
  const _PrimaryActionButton({
    required this.label,
    required this.onTap,
    required this.borderRadius,
    this.height,
    this.busy = false,
    this.iconBefore,
    this.iconAfter,
  });

  final String label;
  final VoidCallback? onTap;
  final double borderRadius;
  final double? height;
  final bool busy;
  final IconData? iconBefore;
  final IconData? iconAfter;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return OvPressable(
      pressedScale: 0.98,
      child: Material(
        color: ov.primaryContainer,
        borderRadius: BorderRadius.circular(borderRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(borderRadius),
          child: Ink(
            padding: const EdgeInsets.symmetric(
              vertical: OvSpacing.gutterMd,
              horizontal: OvSpacing.gutterMd,
            ),
            decoration: BoxDecoration(
              color: ov.primaryContainer,
              borderRadius: BorderRadius.circular(borderRadius),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: ((height ?? 48) - OvSpacing.gutterMd * 2).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: Center(
                child: OvSwitcher(
                  child: busy
                      ? SizedBox(
                          key: const ValueKey('busy'),
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ov.onPrimary,
                          ),
                        )
                      : Row(
                          key: const ValueKey('idle'),
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (iconBefore != null) ...[
                              OvIcon(iconBefore, size: 18, color: ov.onPrimary),
                              const SizedBox(width: OvSpacing.gutterSm),
                            ],
                            Flexible(
                              child: Text(
                                label,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(color: ov.onPrimary),
                              ),
                            ),
                            if (iconAfter != null) ...[
                              const SizedBox(width: OvSpacing.gutterSm),
                              OvIcon(iconAfter, size: 18, color: ov.onPrimary),
                            ],
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EncryptionFooter extends StatelessWidget {
  const _EncryptionFooter();

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        OvIcon(Symbols.lock, size: 16, color: ov.success),
        const SizedBox(width: OvSpacing.gutterXs),
        Flexible(
          child: Text(
            context.l10n.authEncryptionFooter,
            textAlign: TextAlign.center,
            style: OpenVaultTheme.monoStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: ov.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
