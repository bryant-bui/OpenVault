import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../l10n/app_localizations.dart';

List<BoxShadow> _royalOrbShadow(OpenVaultThemeTokens ov) => [
      BoxShadow(
        color: ov.primaryContainer.withValues(alpha: 0.44),
        blurRadius: 32,
        spreadRadius: -8,
        offset: const Offset(0, 16),
      ),
    ];

/// 1:1 Stitch Login (`LOGIN.html`) & Register (`REGISTER.html` Opt A).
class LoginRegisterScreen extends ConsumerStatefulWidget {
  const LoginRegisterScreen({
    super.key,
    this.initialRegister = false,
  });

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
    final storedServer = auth.serverUrl;
    _serverCtrl = TextEditingController(
      text: storedServer.isNotEmpty
          ? storedServer
          : 'https://vault.openvault.workers.dev',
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
    final isVi = ref.read(appLocaleProvider).languageCode == 'vi';
    setState(() => _localError = null);

    if (_isRegister) {
      if (_passwordCtrl.text.length < 8) {
        setState(() {
          _localError = isVi
              ? 'Mật khẩu chính cần tối thiểu 8 ký tự.'
              : 'Master password must be at least 8 characters.';
        });
        return;
      }
      if (_passwordCtrl.text != _confirmCtrl.text) {
        setState(() {
          _localError = isVi
              ? 'Mật khẩu xác nhận không khớp.'
              : 'Confirmation password does not match.';
        });
        return;
      }
    }

    final notifier = ref.read(authStateProvider.notifier);
    final ok = _isRegister
        ? await notifier.registerAccount(
            serverUrl: _serverCtrl.text,
            email: _emailCtrl.text,
            masterPassword: _passwordCtrl.text,
            displayName: _displayNameCtrl.text.trim(),
            passwordHint: _hintCtrl.text.trim(),
          )
        : await notifier.signIn(
            serverUrl: _serverCtrl.text,
            email: _emailCtrl.text,
            masterPassword: _passwordCtrl.text,
          );
    if (!mounted || !ok) return;

    if (_isRegister) {
      final recoveryCode = ref.read(authStateProvider).recoveryKitCode;
      if (recoveryCode != null && recoveryCode.isNotEmpty) {
        await showDialog<void>(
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
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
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
              ? _buildRegisterBody(context, ov, auth, isVi, errorMsg)
              : _buildLoginBody(context, ov, auth, isVi, errorMsg),
        ),
      ),
    );
  }

  Widget _buildLoginBody(
    BuildContext context,
    OpenVaultThemeTokens ov,
    AuthState auth,
    bool isVi,
    String? errorMsg,
  ) {
    final textTheme = Theme.of(context).textTheme;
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _GlassBackOrb(onTap: _handleBack),
              Text(
                'Zero-Knowledge',
                style: textTheme.labelSmall?.copyWith(color: ov.onSurfaceVariant),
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
                      // Brand Identity
                      Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          color: ov.primaryContainer,
                          borderRadius: BorderRadius.circular(OvRadius.xl),
                          boxShadow: _royalOrbShadow(ov),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Symbols.shield_lock,
                          size: 36,
                          color: ov.onPrimary,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterMd),
                      Text(
                        AppLocalizations.of(context).appName,
                        style: textTheme.displayLarge?.copyWith(color: ov.onSurface),
                      ),
                      const SizedBox(height: OvSpacing.gutterXs),
                      Text(
                        isVi
                            ? 'Kho mật khẩu Zero-Knowledge chuẩn Bitwarden'
                            : 'Zero-Knowledge Bitwarden-compatible Vault',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                      const SizedBox(height: OvSpacing.gutterXl),
                      // Sign-In Liquid Glass Card
                      OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.80),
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
                                color: ov.surfaceContainerLow
                                    .withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(OvRadius.md),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Symbols.cloud,
                                    size: 18,
                                    color: ov.primary,
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Expanded(
                                    child: Text(
                                      isVi
                                          ? 'Máy chủ đám mây OpenVault'
                                          : 'OpenVault Cloud Server',
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.bodySmall
                                          ?.copyWith(color: ov.onSurface),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  InkWell(
                                    onTap: () => setState(
                                      () => _showCustomServer =
                                          !_showCustomServer,
                                    ),
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.sm),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        _showCustomServer
                                            ? (isVi ? 'Ẩn' : 'Hide')
                                            : (isVi ? 'Tùy chỉnh' : 'Custom'),
                                        style: textTheme.labelSmall
                                            ?.copyWith(color: ov.primary),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_showCustomServer) ...[
                              const SizedBox(height: OvSpacing.gutterMd),
                              _LabeledField(
                                label: isVi ? 'URL Máy chủ' : 'Server URL',
                                child: _StitchInput(
                                  controller: _serverCtrl,
                                  mono: true,
                                  keyboardType: TextInputType.url,
                                ),
                              ),
                            ],
                            const SizedBox(height: OvSpacing.gutterMd),
                            _LabeledField(
                              label: isVi
                                  ? 'Email hoặc Tên đăng nhập'
                                  : 'Email or Username',
                              child: _StitchInput(
                                controller: _emailCtrl,
                                hintText: isVi
                                    ? 'Email hoặc username'
                                    : 'Email or username',
                                keyboardType: TextInputType.emailAddress,
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterMd),
                            _LabeledField(
                              label:
                                  isVi ? 'Mật khẩu chính' : 'Master Password',
                              child: _StitchInput(
                                controller: _passwordCtrl,
                                mono: true,
                                obscureText: _obscure,
                                onSubmitted: (_) => _submit(),
                                suffix: IconButton(
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: Icon(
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
                                style: textTheme.bodySmall
                                    ?.copyWith(color: ov.error),
                              ),
                            ],
                            const SizedBox(height: OvSpacing.gutterLg),
                            Row(
                              children: [
                                Expanded(
                                  child: _PrimaryActionButton(
                                    label: isVi ? 'Đăng nhập' : 'Sign in',
                                    busy: auth.isBusy,
                                    borderRadius: OvRadius.xl,
                                    onTap: auth.isBusy ? null : _submit,
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Expanded(
                                  child: Material(
                                    color: ov.surfaceContainerLow,
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.xl),
                                    child: InkWell(
                                      onTap: () => setState(() {
                                        _isRegister = true;
                                        _localError = null;
                                      }),
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.xl),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: OvSpacing.gutterMd,
                                          horizontal: OvSpacing.gutterMd,
                                        ),
                                        child: Center(
                                          child: Text(
                                            isVi
                                                ? 'Tạo tài khoản'
                                                : 'Create account',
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
                      _EncryptionFooter(isVi: isVi),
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
    bool isVi,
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
                              color: ov.surfaceContainerLowest
                                  .withValues(alpha: 0.80),
                              borderRadius: BorderRadius.circular(OvRadius.full),
                            ),
                            child: Text(
                              'Zero-Knowledge',
                              style: textTheme.labelSmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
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
                          boxShadow: _royalOrbShadow(ov),
                        ),
                        alignment: Alignment.center,
                        child: const OpenVaultVaultEmblem(size: 40),
                      ),
                      const SizedBox(height: OvSpacing.gutterMd),
                      Text(
                        isVi ? 'Tạo tài khoản mới' : 'Create Account',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineLarge
                            ?.copyWith(color: ov.onSurface),
                      ),
                      const SizedBox(height: OvSpacing.gutterXs),
                      Text(
                        isVi
                            ? 'Thiết lập kho mật khẩu mã hóa đầu cuối'
                            : 'Set up your end-to-end encrypted password vault',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium
                            ?.copyWith(color: ov.onSurfaceVariant),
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
                        color:
                            ov.surfaceContainerLowest.withValues(alpha: 0.90),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(OvRadius.xl),
                        ),
                        border: Border(
                          top: BorderSide(
                            color: ov.outlineVariant.withValues(alpha: 0.35),
                          ),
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
                              color: ov.surfaceContainerHigh
                                  .withValues(alpha: 0.80),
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
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.sm),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: OvSpacing.gutterSm,
                                      ),
                                      child: Center(
                                        child: Text(
                                          isVi ? 'Đăng nhập' : 'Sign in',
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
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.sm),
                                      boxShadow: [
                                        BoxShadow(
                                          color: ov.secondary
                                              .withValues(alpha: 0.10),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Center(
                                      child: Text(
                                        isVi
                                            ? 'Tạo tài khoản'
                                            : 'Create account',
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.labelLarge
                                            ?.copyWith(color: ov.primary),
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
                                isVi ? 'URL Máy chủ' : 'Server URL',
                                style: textTheme.labelSmall
                                    ?.copyWith(color: ov.primary),
                              ),
                              Flexible(
                                child: Text(
                                  isVi
                                      ? 'Đám mây OpenVault'
                                      : 'OpenVault Cloud',
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall
                                      ?.copyWith(color: ov.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterXs),
                          _StitchInput(
                            controller: _serverCtrl,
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
                            label: isVi
                                ? 'Tên đăng nhập (Username)'
                                : 'Username',
                            child: _StitchInput(
                              controller: _usernameCtrl,
                              prefixIcon: Symbols.alternate_email,
                              mono: true,
                              height: 44,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _LabeledField(
                            label: isVi ? 'Tên hiển thị' : 'Display Name',
                            child: _StitchInput(
                              controller: _displayNameCtrl,
                              prefixIcon: Symbols.person,
                              height: 44,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _LabeledField(
                            label:
                                isVi ? 'Mật khẩu chính' : 'Master Password',
                            child: _StitchInput(
                              controller: _passwordCtrl,
                              prefixIcon: Symbols.lock,
                              mono: true,
                              height: 44,
                              obscureText: _obscure,
                              suffix: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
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
                            label: isVi
                                ? 'Xác nhận mật khẩu chính'
                                : 'Confirm Master Password',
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
                            label: isVi
                                ? 'Gợi ý mật khẩu (tùy chọn)'
                                : 'Password Hint (optional)',
                            child: _StitchInput(
                              controller: _hintCtrl,
                              prefixIcon: Symbols.lightbulb,
                              hintText: isVi
                                  ? 'Căn hộ đầu tiên + năm may mắn'
                                  : 'First apartment + lucky year',
                              height: 44,
                            ),
                          ),
                          if (errorMsg != null) ...[
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              errorMsg,
                              style:
                                  textTheme.bodySmall?.copyWith(color: ov.error),
                            ),
                          ],
                          const SizedBox(height: OvSpacing.gutterLg),
                          _PrimaryActionButton(
                            label: isVi ? 'Tạo kho mật khẩu' : 'Create Vault',
                            iconAfter: Symbols.arrow_forward,
                            busy: auth.isBusy,
                            height: 48,
                            borderRadius: OvRadius.md,
                            onTap: auth.isBusy ? null : _submit,
                          ),
                          const SizedBox(height: OvSpacing.gutterLg),
                          _EncryptionFooter(isVi: isVi),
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
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    return AlertDialog(
      title: Text(l10n.authRecoveryKitSavedTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.authRecoveryKitSavedBody),
          const SizedBox(height: OvSpacing.gutterMd),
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
                color: ov.primaryContainer,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            ref.read(clipboardCountdownProvider.notifier).copySensitive(
                  label: isVi ? 'Khóa khôi phục' : 'Recovery Key',
                  value: widget.code,
                );
            setState(() => _copied = true);
          },
          icon: Icon(
            _copied ? Symbols.check : Symbols.content_copy,
            size: 18,
          ),
          label: Text(
            _copied ? (isVi ? 'Đã sao chép' : 'Copied') : l10n.copyCode,
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tourDone),
        ),
      ],
    );
  }
}

/// 1:1 Stitch Unlock (`UNLOCK.html` + `UNLOCK_BIOMETRIC.html`).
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
  bool _showBiometricModal = false;
  String? _biometricError;

  @override
  void dispose() {
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _openBiometricAndAuth() async {
    final isVi = ref.read(appLocaleProvider).languageCode == 'vi';
    setState(() {
      _showBiometricModal = true;
      _biometricError = null;
    });
    final reason = AppLocalizations.of(context).fingerprintUnlock;
    bool passed = false;
    try {
      if (widget.biometricAuthenticator != null) {
        passed = await widget.biometricAuthenticator!(reason);
      } else {
        final localAuth = LocalAuthentication();
        final supported = await localAuth.isDeviceSupported();
        if (supported) {
          passed = await localAuth.authenticate(localizedReason: reason);
        } else {
          passed = false;
        }
      }
    } catch (_) {
      passed = false;
    }
    if (!mounted) return;
    if (passed && _showBiometricModal) {
      final ok = await ref.read(authStateProvider.notifier).unlockWithBiometrics();
      if (ok && mounted) {
        context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
        return;
      }
    }
    if (!mounted) return;
    if (_showBiometricModal) {
      setState(() {
        _biometricError = isVi
            ? 'Xác thực sinh trắc học không thành công hoặc thiết bị không hỗ trợ.'
            : 'Biometric authentication failed or is unavailable on this device.';
      });
    }
  }

  Future<void> _unlockPassword() async {
    final ok = await ref
        .read(authStateProvider.notifier)
        .unlockWithMasterPassword(_pwCtrl.text);
    if (ok && mounted) {
      context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
    }
  }

  String _displayName(String email, bool isVi) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return isVi ? 'Người dùng' : 'User';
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
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final auth = ref.watch(authStateProvider);
    final textTheme = Theme.of(context).textTheme;
    final name = _displayName(auth.email, isVi);
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'O';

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
                        child: Container(
                          width: 88,
                          height: 88,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: ov.surfaceContainerLowest,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: ov.secondary.withValues(alpha: 0.16),
                                blurRadius: 40,
                                spreadRadius: -14,
                                offset: const Offset(0, 18),
                              ),
                            ],
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: ov.primaryContainer,
                              shape: BoxShape.circle,
                              boxShadow: _royalOrbShadow(ov),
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
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: ov.secondaryContainer
                                    .withValues(alpha: 0.50),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                initial,
                                style: textTheme.titleMedium?.copyWith(
                                  fontFamily: OpenVaultTheme.displayFontFamily,
                                  color: ov.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterMd),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isVi ? 'Xin Chào,' : 'Welcome back,',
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
                          borderRadius: BorderRadius.circular(OvRadius.md),
                          tintColor:
                              ov.surfaceContainerLowest.withValues(alpha: 0.90),
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterMd,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 56),
                            child: Row(
                              children: [
                                Icon(
                                  Symbols.lock,
                                  size: 20,
                                  color: ov.onSurfaceVariant,
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Expanded(
                                  child: TextField(
                                    controller: _pwCtrl,
                                    obscureText: _obscure,
                                    style: textTheme.bodyMedium
                                        ?.copyWith(color: ov.onSurface),
                                    decoration: InputDecoration(
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                      hintText: isVi
                                          ? 'Mật khẩu chính'
                                          : 'Master password',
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
                                  icon: Icon(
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
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.error),
                          ),
                        ],
                        const SizedBox(height: OvSpacing.gutterLg),
                        // Primary Unlock + Fingerprint Action Row
                        Row(
                          children: [
                            Expanded(
                              child: _PrimaryActionButton(
                                label: isVi ? 'Đăng nhập' : 'Unlock',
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
                                  borderRadius:
                                      BorderRadius.circular(OvRadius.md),
                                  tintColor: ov.surfaceContainerLowest
                                      .withValues(alpha: 0.90),
                                  onTap: _openBiometricAndAuth,
                                  child: Center(
                                    child: Icon(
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
                                  isVi ? 'Quên mật khẩu?' : 'Forgot password?',
                                  style: textTheme.labelSmall
                                      ?.copyWith(color: ov.primary),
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
                                  isVi ? 'Đăng xuất' : 'Sign out',
                                  style: textTheme.labelSmall
                                      ?.copyWith(color: ov.onSurfaceVariant),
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
          // Biometric Modal Overlay (`UNLOCK_BIOMETRIC.html`)
          if (_showBiometricModal)
            Positioned.fill(
              child: GestureDetector(
                onTap: () => setState(() => _showBiometricModal = false),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: Container(
                    color: ov.onSurface.withValues(alpha: 0.35),
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.pageMargin,
                    ),
                    alignment: Alignment.center,
                    child: GestureDetector(
                      onTap: () {},
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: OvLiquidGlassSurface(
                          style: OvGlassStyle.sheet,
                          borderRadius: BorderRadius.circular(OvRadius.xl),
                          tintColor:
                              ov.surfaceContainerLowest.withValues(alpha: 0.95),
                          padding: const EdgeInsets.all(OvSpacing.gutterXl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: ov.primaryContainer
                                      .withValues(alpha: 0.10),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Symbols.fingerprint,
                                  size: 32,
                                  color: ov.primary,
                                ),
                              ),
                              const SizedBox(height: OvSpacing.gutterLg),
                              Text(
                                isVi
                                    ? 'Vui lòng quét vân tay để tiếp tục'
                                    : 'Please scan your fingerprint to continue',
                                textAlign: TextAlign.center,
                                style: textTheme.bodyMedium
                                    ?.copyWith(color: ov.onSurface),
                              ),
                              if (_biometricError != null) ...[
                                const SizedBox(height: OvSpacing.gutterSm),
                                Text(
                                  _biometricError!,
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall
                                      ?.copyWith(color: ov.error),
                                ),
                              ],
                              const SizedBox(height: OvSpacing.gutterLg),
                              _PrimaryActionButton(
                                label:
                                    isVi ? 'Dùng mật khẩu' : 'Use Password',
                                height: 48,
                                borderRadius: OvRadius.md,
                                onTap: () => setState(
                                  () => _showBiometricModal = false,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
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
    final isVi = ref.read(appLocaleProvider).languageCode == 'vi';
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
        _localError = isVi ? 'Bộ nhớ tạm đang trống.' : 'Clipboard is empty.';
      });
    }
  }

  Future<void> _submit() async {
    final isVi = ref.read(appLocaleProvider).languageCode == 'vi';
    if (_emailCtrl.text.trim().isEmpty || _keyCtrl.text.trim().isEmpty) {
      setState(() {
        _localError = isVi
            ? 'Vui lòng nhập email và Khóa khôi phục.'
            : 'Please enter your email and Recovery Key.';
      });
      return;
    }
    if (_newPwCtrl.text.length < 8) {
      setState(() {
        _localError = isVi
            ? 'Mật khẩu mới cần tối thiểu 8 ký tự.'
            : 'New password must be at least 8 characters.';
      });
      return;
    }
    if (_newPwCtrl.text != _confirmPwCtrl.text) {
      setState(() {
        _localError = isVi
            ? 'Mật khẩu xác nhận không khớp.'
            : 'Confirmation password does not match.';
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
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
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
                              borderRadius:
                                  BorderRadius.circular(OvRadius.full),
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color:
                                      ov.inverseSurface.withValues(alpha: 0.35),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Icon(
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
                                color:
                                    ov.inverseSurface.withValues(alpha: 0.40),
                                borderRadius:
                                    BorderRadius.circular(OvRadius.full),
                              ),
                              child: Text(
                                isVi
                                    ? 'KHÔI PHỤC TÀI KHOẢN'
                                    : 'ACCOUNT RECOVERY',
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
                          isVi
                              ? 'Quên Mật khẩu chính'
                              : 'Forgot Master Password',
                          style: textTheme.headlineLarge
                              ?.copyWith(color: ov.onPrimary),
                        ),
                        const SizedBox(height: OvSpacing.gutterXs),
                        Text(
                          isVi
                              ? 'Sử dụng Khóa Khôi Phục 32 ký tự để giải mã lại kho lưu trữ và đặt Mật khẩu chính mới.'
                              : 'Use your 32-character Recovery Key to re-decrypt your vault and set a new Master Password.',
                          style: textTheme.bodyMedium
                              ?.copyWith(color: ov.onPrimary),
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
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                    tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                    padding: const EdgeInsets.all(OvSpacing.gutterLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LabeledField(
                          label: isVi ? 'Email tài khoản' : 'Account Email',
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
                                isVi
                                    ? 'Khóa Khôi Phục (32 ký tự)'
                                    : 'Recovery Key (32 chars)',
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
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
                                    Icon(
                                      Symbols.content_paste,
                                      size: 15,
                                      color: ov.primary,
                                    ),
                                    const SizedBox(width: OvSpacing.gutterXs),
                                    Text(
                                      isVi ? 'Dán khóa' : 'Paste key',
                                      style: textTheme.labelSmall
                                          ?.copyWith(color: ov.primary),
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
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                    tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                    padding: const EdgeInsets.all(OvSpacing.gutterLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LabeledField(
                          label: isVi
                              ? 'Mật khẩu chính mới'
                              : 'New Master Password',
                          child: _StitchInput(
                            controller: _newPwCtrl,
                            hintText: isVi
                                ? 'Tối thiểu 12 ký tự'
                                : 'Minimum 12 characters',
                            height: 48,
                            obscureText: _obscure,
                            suffix: IconButton(
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(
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
                          label: isVi
                              ? 'Xác nhận Mật khẩu chính'
                              : 'Confirm Master Password',
                          child: _StitchInput(
                            controller: _confirmPwCtrl,
                            hintText: isVi
                                ? 'Nhập lại mật khẩu mới'
                                : 'Re-enter new password',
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
                              Icon(
                                Symbols.info,
                                size: 16,
                                color: ov.primary,
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: Text(
                                  isVi
                                      ? 'OpenVault không lưu mật khẩu chính trên máy chủ. Chỉ Khóa Khôi Phục mới giải mã được kho của bạn.'
                                      : 'OpenVault never stores your master password on our servers. Only your Recovery Key can decrypt your vault.',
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
                        ? (isVi
                            ? 'Đang giải mã & cập nhật kho...'
                            : 'Decrypting & updating vault...')
                        : (isVi
                            ? 'Khôi phục & Đặt lại Mật khẩu'
                            : 'Recover & Reset Password'),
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
        isCircle: true,
        tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.80),
        onTap: onTap,
        child: Center(
          child: Icon(
            Symbols.arrow_back,
            size: 20,
            color: ov.onSurface,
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
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context)
              .textTheme
              .labelSmall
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
              : Icon(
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
    return Material(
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
            boxShadow: _royalOrbShadow(ov),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: ((height ?? 48) - OvSpacing.gutterMd * 2)
                  .clamp(0.0, double.infinity),
            ),
            child: Center(
              child: busy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ov.onPrimary,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (iconBefore != null) ...[
                          Icon(iconBefore, size: 18, color: ov.onPrimary),
                          const SizedBox(width: OvSpacing.gutterSm),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(color: ov.onPrimary),
                          ),
                        ),
                        if (iconAfter != null) ...[
                          const SizedBox(width: OvSpacing.gutterSm),
                          Icon(iconAfter, size: 18, color: ov.onPrimary),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EncryptionFooter extends StatelessWidget {
  const _EncryptionFooter({required this.isVi});

  final bool isVi;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Symbols.lock, size: 16, color: ov.success),
        const SizedBox(width: OvSpacing.gutterXs),
        Flexible(
          child: Text(
            isVi
                ? 'Mã hóa AES-256-CBC + HMAC-SHA256'
                : 'AES-256-CBC + HMAC-SHA256 Encrypted',
            overflow: TextOverflow.ellipsis,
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
