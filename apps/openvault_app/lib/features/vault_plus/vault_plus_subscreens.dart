import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../l10n/l10n_ext.dart';
import '../items/item_shared_widgets.dart';
import 'vault_plus_sheets.dart';

/// 038 + 039 | Vault+ · Camera RAM Bảo Mật & Xem Trước Ảnh RAM (Light)
/// System camera is not wired yet (plan: D screens are system-drawn only).
/// Fail closed: show the Stitch framing and an honest unavailable state —
/// never fabricate capture bytes or upload a fake photo.
class VaultPlusCameraScreen extends ConsumerWidget {
  const VaultPlusCameraScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.pageMargin,
              OvSpacing.gutterXl,
              OvSpacing.pageMargin,
              OvSpacing.gutterXl,
            ),
            children: [
              Row(
                children: [
                  ItemGlassCircleButton(
                    icon: Symbols.close,
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go('/vault-plus'),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterMd,
                        vertical: OvSpacing.gutterXs,
                      ),
                      decoration: BoxDecoration(
                        color: ov.success.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Text(
                        context.l10n.vaultPlusNoDiskWriteRAMOnly,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.success,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              OvLiquidGlassSurface(
                style: OvGlassStyle.surface,
                showBorder: false,
                borderRadius: BorderRadius.circular(OvRadius.xl),
                tintColor: ov.inverseSurface.withValues(alpha: 0.92),
                padding: const EdgeInsets.all(OvSpacing.gutterXl),
                child: Column(
                  children: [
                    const SizedBox(
                      height: 200,
                      child: Center(
                        child: Icon(
                          Symbols.photo_camera,
                          size: 64,
                          color: Colors.white54,
                        ),
                      ),
                    ),
                    Text(
                      context.l10n.vaultPlusAlignDocumentInsideFrameNeverSaved,
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium?.copyWith(
                        color: ov.surfaceContainerLowest,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              Container(
                padding: const EdgeInsets.all(OvSpacing.gutterMd),
                decoration: BoxDecoration(
                  color: ov.warningSoft,
                  borderRadius: BorderRadius.circular(OvRadius.lg),
                ),
                child: Row(
                  children: [
                    Icon(Symbols.warning, color: ov.warning, size: 20),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        context.l10n.vaultPlusTheSystemCameraIsNotConnected,
                        style: textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              FilledButton.icon(
                onPressed: null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Symbols.photo_camera),
                label: Text(context.l10n.vaultPlusCaptureToRAM),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 040 + 041 | Vault+ · Chọn Ảnh Thư Viện & Chọn Tệp PDF (Light)
/// System picker / SAF is not wired yet (plan: D screens are system-drawn).
/// Fail closed with an honest empty state — no sample files, no fake import.
class VaultPlusMediaPickerScreen extends ConsumerWidget {
  const VaultPlusMediaPickerScreen({super.key, required this.mode});

  final String mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final isPdfMode = mode == 'pdf';
    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.pageMargin,
              OvSpacing.gutterXl,
              OvSpacing.pageMargin,
              OvSpacing.gutterXl,
            ),
            children: [
              Row(
                children: [
                  ItemGlassCircleButton(
                    icon: Symbols.arrow_back,
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go('/vault-plus'),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isPdfMode
                              ? (context.l10n.vaultPlusRecentPDFs)
                              : (context.l10n.vaultPlusChoosePhotos),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.headlineMedium,
                        ),
                        Text(
                          context.l10n.vaultPlusSystemFiles,
                          style: textTheme.bodySmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              OvLiquidGlassSurface(
                style: OvGlassStyle.surface,
                showBorder: false,
                borderRadius: BorderRadius.circular(OvRadius.xl),
                tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                padding: const EdgeInsets.all(OvSpacing.gutterXl),
                child: Column(
                  children: [
                    Icon(
                      isPdfMode
                          ? Symbols.picture_as_pdf
                          : Symbols.photo_library,
                      size: 40,
                      color: ov.onSurfaceVariant,
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    Text(
                      context.l10n.vaultPlusSystemFilePickerIsNotConnected,
                      textAlign: TextAlign.center,
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.l10n.vaultPlusThisBuildCannotReadPhotosPDFs,
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              FilledButton.icon(
                onPressed: null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: const StadiumBorder(),
                ),
                icon: Icon(
                  isPdfMode ? Symbols.folder_open : Symbols.photo_library,
                ),
                label: Text(
                  isPdfMode
                      ? (context.l10n.vaultPlusBrowseSystemFilesSAF)
                      : (context.l10n.vaultPlusContinue),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 120 | Vault+ · Cài Đặt Vault+ (Light)
class VaultPlusSettingsScreen extends ConsumerWidget {
  const VaultPlusSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);
    final notifier = ref.read(vaultPlusStateProvider.notifier);

    final totalBytes = safe.documents.fold<int>(
      0,
      (acc, d) => acc + d.byteLength,
    );
    final usedText = totalBytes >= 1024 * 1024
        ? '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(totalBytes / 1024).toStringAsFixed(1)} KB';

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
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
                    ItemGlassCircleButton(
                      icon: Symbols.close,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.vaultPlusVaultSettings,
                            style: textTheme.headlineMedium,
                          ),
                          Text(
                            context.l10n.vaultPlusSecurityPassphrasePreferences,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.90,
                      ),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Row(
                        children: [
                          Icon(Symbols.cloud_done, color: ov.primary),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Expanded(
                            child: Text(
                              context.l10n.vaultPlusUsed(usedText),
                              style: textTheme.titleSmall,
                            ),
                          ),
                          Text(
                            'E2EE · R2',
                            style: OpenVaultTheme.monoStyle(
                              fontSize: 11,
                              color: ov.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    Text(
                      context.l10n.vaultPlusSecurityAutoLock,
                      style: textTheme.titleSmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.90,
                      ),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Symbols.timer, color: ov.primary),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Text(
                                context.l10n.vaultPlusAutoLockAfter,
                                style: textTheme.titleSmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Wrap(
                            spacing: OvSpacing.gutterSm,
                            runSpacing: OvSpacing.gutterSm,
                            children: [
                              for (final mins in const [1, 3, 5, 10])
                                _OvSelectPill(
                                  label: context.l10n.vaultPlusMin(mins),
                                  selected: safe.autoLockMinutes == mins,
                                  onTap: () => notifier.updateSettings(
                                    autoLockMinutes: mins,
                                  ),
                                ),
                            ],
                          ),
                          itemHairlineDivider(ov),
                          // shortcut: native Android FLAG_SECURE hook deferred to Group 9 host integration
                          _OvSwitchRow(
                            icon: Symbols.lock,
                            title: context.l10n.vaultPlusLockOnExit,
                            subtitle: context
                                .l10n
                                .vaultPlusLockImmediatelyWhenLeavingVault,
                            value: safe.lockOnExit,
                            onChanged: (v) =>
                                notifier.updateSettings(lockOnExit: v),
                          ),
                          itemHairlineDivider(ov),
                          // shortcut: native Android FLAG_SECURE hook deferred to Group 9 host integration
                          _OvSwitchRow(
                            icon: Symbols.visibility_off,
                            title:
                                context.l10n.vaultPlusScreenCaptureProtection,
                            subtitle: context
                                .l10n
                                .vaultPlusBlockScreenshotsRecordingInVault,
                            value: safe.antiScreenshot,
                            onChanged: (v) =>
                                notifier.updateSettings(antiScreenshot: v),
                          ),
                          itemHairlineDivider(ov),
                          // shortcut: native Android FLAG_SECURE hook deferred to Group 9 host integration
                          _OvSwitchRow(
                            icon: Symbols.gpp_maybe,
                            iconColor: ov.warning,
                            title:
                                context.l10n.vaultPlusLockoutOnFailedAttempts,
                            subtitle: context
                                .l10n
                                .vaultPlus15MinuteCooldownAfter5Wrong,
                            value: safe.lockOnFailedAttempts,
                            onChanged: (v) => notifier.updateSettings(
                              lockOnFailedAttempts: v,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    Text(
                      context.l10n.vaultPlusAuthenticationPassphrase,
                      style: textTheme.titleSmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.90,
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterLg,
                            ),
                            child: _OvSwitchRow(
                              icon: Symbols.fingerprint,
                              title: context.l10n.vaultPlusBiometricUnlock,
                              subtitle: context
                                  .l10n
                                  .vaultPlusUseBiometricsInsteadOfTypingPassphrase,
                              value: safe.biometricFetchEnabled,
                              onChanged: (v) => notifier.updateSettings(
                                biometricFetchEnabled: v,
                              ),
                            ),
                          ),
                          itemHairlineDivider(ov),
                          _OvNavRow(
                            icon: Symbols.key,
                            title: context.l10n.vaultPlusChangeMasterPassphrase,
                            subtitle:
                                context.l10n.vaultPlusReWrapSafeKeyWithANew,
                            onTap: () =>
                                context.push('/vault-plus/change-passphrase'),
                          ),
                          itemHairlineDivider(ov),
                          _OvNavRow(
                            icon: Symbols.vpn_key,
                            title: context.l10n.vaultPlusEmergencyRecoveryKey,
                            subtitle: context
                                .l10n
                                .vaultPlusViewOrRegenerate32CharBackup,
                            onTap: () =>
                                context.push('/vault-plus/recovery-key'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    Text(
                      context.l10n.vaultPlusDangerZone,
                      style: textTheme.titleSmall?.copyWith(color: ov.error),
                    ),
                    const SizedBox(height: OvSpacing.gutterSm),
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.errorContainer.withValues(alpha: 0.45),
                      onTap: () => context.push('/vault-plus/delete'),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Row(
                        children: [
                          Icon(Symbols.warning, color: ov.error),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.l10n.vaultPlusPermanentlyDeleteVault,
                                  style: textTheme.titleSmall?.copyWith(
                                    color: ov.error,
                                  ),
                                ),
                                Text(
                                  context
                                      .l10n
                                      .vaultPlusEraseAllFilesFoldersKeys,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Symbols.chevron_right, color: ov.error),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 127 | Vault+ · Đổi Mật Khẩu Chính (Light)
class VaultPlusChangePassphraseScreen extends ConsumerStatefulWidget {
  const VaultPlusChangePassphraseScreen({super.key});

  @override
  ConsumerState<VaultPlusChangePassphraseScreen> createState() =>
      _VaultPlusChangePassphraseScreenState();
}

class _VaultPlusChangePassphraseScreenState
    extends ConsumerState<VaultPlusChangePassphraseScreen> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  String? _localError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(vaultPlusStateProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(vaultPlusStateProvider).isBusy) return;
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _localError = context.l10n.vaultPlusPassphrasesDoNotMatch);
      return;
    }
    setState(() => _localError = null);
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .changePassphrase(_currentCtrl.text, _newCtrl.text);
    if (ok && mounted) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/vault-plus');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);
    final strengthLevel = _newCtrl.text.isEmpty
        ? ''
        : (RustCryptoBridge.instance.call('classify_password_strength', {
                'password': _newCtrl.text,
              })['strength']?.toString() ??
              '');

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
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
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus/settings'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        context.l10n.vaultPlusChangeVaultPassphrase,
                        style: textTheme.headlineMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure ? Symbols.visibility : Symbols.visibility_off,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(OvSpacing.pageMargin),
                  children: [
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.92,
                      ),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context
                                .l10n
                                .vaultPlusUpdateYourSafePassphraseSafeKeyIs,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Wrap(
                            spacing: OvSpacing.gutterSm,
                            runSpacing: OvSpacing.gutterXs,
                            children: [
                              _OvInfoPill(
                                label: context.l10n.vaultPlusPassphraseStandard,
                              ),
                              _OvInfoPill(
                                label: context.l10n.vaultPlus12CharsRecommended,
                              ),
                              _OvInfoPill(
                                label: context.l10n.vaultPlusLocalAES256,
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _OvFlatField(
                            label: context.l10n.vaultPlusCurrentPassphrase,
                            controller: _currentCtrl,
                            icon: Symbols.lock,
                            obscureText: _obscure,
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _OvFlatField(
                            label: context.l10n.vaultPlusNewPassphrase,
                            controller: _newCtrl,
                            icon: Symbols.key,
                            obscureText: _obscure,
                            badgeText: strengthLevel.isNotEmpty
                                ? localizeStrengthLevel(
                                    strengthLevel,
                                    context.l10n,
                                  )
                                : null,
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _OvFlatField(
                            label: context.l10n.vaultPlusConfirmNewPassphrase,
                            controller: _confirmCtrl,
                            icon: Symbols.check_circle,
                            obscureText: _obscure,
                            onSubmitted: (_) => _submit(),
                          ),
                          if ((_localError ?? safe.lastError) != null) ...[
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              _localError ??
                                  localizeVaultPlusError(
                                    safe.lastError!,
                                    context.l10n,
                                  ),
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.error,
                              ),
                            ),
                          ],
                          const SizedBox(height: OvSpacing.gutterLg),
                          FilledButton.icon(
                            onPressed: safe.isBusy ? null : () => _submit(),
                            style: FilledButton.styleFrom(
                              backgroundColor: ov.primaryContainer,
                              foregroundColor: ov.onPrimary,
                              minimumSize: const Size.fromHeight(48),
                              shape: const StadiumBorder(),
                            ),
                            icon: safe.isBusy
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: ov.onPrimary,
                                    ),
                                  )
                                : const Icon(Symbols.arrow_forward),
                            label: Text(context.l10n.vaultPlusUpdatePassphrase),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 129 | Vault+ · Khóa Khôi Phục Khẩn Cấp (Light)
class VaultPlusEmergencyKeyScreen extends ConsumerWidget {
  const VaultPlusEmergencyKeyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);
    final code = safe.safeRecoveryCode?.trim();
    final hasCode = code != null && code.isNotEmpty;

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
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
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus/settings'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        context.l10n.vaultPlusEmergencyRecoveryKey,
                        style: textTheme.headlineMedium,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(OvSpacing.pageMargin),
                  children: [
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.92,
                      ),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.l10n.vaultPlus32CharacterRecoveryKey,
                            style: textTheme.labelSmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          _OvRecoveryKeyStrip(code: hasCode ? code : null),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  onPressed: !hasCode
                                      ? null
                                      : () {
                                          ref
                                              .read(
                                                clipboardCountdownProvider
                                                    .notifier,
                                              )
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
                                  icon: const Icon(Symbols.content_copy),
                                  label: Text(context.l10n.vaultPlusCopyKey),
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide.none,
                                  ),
                                  // No print/PDF pipeline wired yet.
                                  onPressed: null,
                                  icon: const Icon(Symbols.print),
                                  label: Text(
                                    context.l10n.vaultPlusSavePrintPDF,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          OutlinedButton.icon(
                            onPressed: safe.isBusy
                                ? null
                                : () => ref
                                      .read(vaultPlusStateProvider.notifier)
                                      .regenerateRecoveryKey(),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide.none,
                              minimumSize: const Size.fromHeight(48),
                              shape: const StadiumBorder(),
                            ),
                            icon: safe.isBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Symbols.refresh),
                            label: Text(context.l10n.vaultPlusRegenerateKey),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Row(
                            children: [
                              Icon(
                                Symbols.warning,
                                color: ov.warning,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  context
                                      .l10n
                                      .vaultPlusNeverShareThisKeyOpenVaultCannot,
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 130 | Vault+ · Khôi Phục Bằng Khóa (Light)
class VaultPlusRecoverScreen extends ConsumerStatefulWidget {
  const VaultPlusRecoverScreen({super.key});

  @override
  ConsumerState<VaultPlusRecoverScreen> createState() =>
      _VaultPlusRecoverScreenState();
}

class _VaultPlusRecoverScreenState
    extends ConsumerState<VaultPlusRecoverScreen> {
  final _keyCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _regenerate = true;
  String? _localError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(vaultPlusStateProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(vaultPlusStateProvider).isBusy) return;
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _localError = context.l10n.vaultPlusPassphrasesDoNotMatch);
      return;
    }
    setState(() => _localError = null);
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .recoverWithKey(
          recoveryKey: _keyCtrl.text,
          newPassphrase: _newCtrl.text,
          regenerateKey: _regenerate,
        );
    if (ok && mounted) {
      context.go('/vault-plus');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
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
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        context.l10n.vaultPlusRecoverWithKey,
                        style: textTheme.headlineMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure ? Symbols.visibility : Symbols.visibility_off,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(OvSpacing.pageMargin),
                  children: [
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.surfaceContainerLowest.withValues(
                        alpha: 0.92,
                      ),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.l10n.vaultPlusEnterYour32CharRecoveryKey,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _OvFlatField(
                            label: context.l10n.vaultPlusEnterRecoveryKey,
                            controller: _keyCtrl,
                            icon: Symbols.history,
                            mono: true,
                            hintText: 'OVRK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _OvFlatField(
                            label: context.l10n.vaultPlusNewMasterPassphrase,
                            controller: _newCtrl,
                            icon: Symbols.lock,
                            obscureText: _obscure,
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _OvFlatField(
                            label: context.l10n.vaultPlusConfirmNewPassphrase,
                            controller: _confirmCtrl,
                            icon: Symbols.check,
                            obscureText: _obscure,
                            onSubmitted: (_) => _submit(),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          _OvCheckRow(
                            value: _regenerate,
                            label: context
                                .l10n
                                .vaultPlusGenerateNewRecoveryKeyAfterRecovery,
                            onChanged: (v) => setState(() => _regenerate = v),
                          ),
                          if ((_localError ?? safe.lastError) != null) ...[
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              _localError ??
                                  localizeVaultPlusError(
                                    safe.lastError!,
                                    context.l10n,
                                  ),
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.error,
                              ),
                            ),
                          ],
                          const SizedBox(height: OvSpacing.gutterLg),
                          FilledButton.icon(
                            onPressed: safe.isBusy ? null : () => _submit(),
                            style: FilledButton.styleFrom(
                              backgroundColor: ov.primaryContainer,
                              foregroundColor: ov.onPrimary,
                              minimumSize: const Size.fromHeight(48),
                              shape: const StadiumBorder(),
                            ),
                            icon: safe.isBusy
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: ov.onPrimary,
                                    ),
                                  )
                                : const Icon(Symbols.arrow_forward),
                            label: Text(context.l10n.vaultPlusRecoverVault),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 143 | Vault+ · Xóa Vĩnh Viễn Vault+ (Light)
class VaultPlusDeleteScreen extends ConsumerStatefulWidget {
  const VaultPlusDeleteScreen({super.key});

  @override
  ConsumerState<VaultPlusDeleteScreen> createState() =>
      _VaultPlusDeleteScreenState();
}

class _VaultPlusDeleteScreenState extends ConsumerState<VaultPlusDeleteScreen> {
  final _passCtrl = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(vaultPlusStateProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    super.dispose();
  }

  void _submitDelete() {
    final ok = ref
        .read(vaultPlusStateProvider.notifier)
        .resetVaultPlus(confirmPassphrase: _passCtrl.text);
    if (ok && mounted) {
      context.go('/vault-plus');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final safe = ref.watch(vaultPlusStateProvider);

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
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
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        context.l10n.vaultPlusPermanentlyDeleteVault,
                        style: textTheme.headlineMedium,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(OvSpacing.pageMargin),
                  children: [
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      showBorder: false,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor: ov.errorContainer.withValues(alpha: 0.45),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(Symbols.warning, color: ov.error),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: Text(
                                  context.l10n.vaultPlusCannotBeUndone,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: ov.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            context.l10n.vaultPlusThisErasesAllFilesFoldersAnd,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Wrap(
                            spacing: OvSpacing.gutterSm,
                            runSpacing: OvSpacing.gutterSm,
                            children: [
                              for (final scope in [
                                context.l10n.vaultPlusFilesFolders2,
                                context.l10n.vaultPlusSafeKey,
                                context.l10n.vaultPlusR2D1Data,
                              ])
                                _OvInfoPill(label: scope),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _OvFlatField(
                            label: context.l10n.vaultPlusMasterPassword,
                            controller: _passCtrl,
                            icon: Symbols.lock,
                            obscureText: _obscure,
                            onSubmitted: (_) => _submitDelete(),
                            trailing: IconButton(
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(
                                _obscure
                                    ? Symbols.visibility
                                    : Symbols.visibility_off,
                              ),
                            ),
                          ),
                          if (safe.lastError != null) ...[
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              localizeVaultPlusError(
                                safe.lastError!,
                                context.l10n,
                              ),
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.error,
                              ),
                            ),
                          ],
                          const SizedBox(height: OvSpacing.gutterLg),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => context.canPop()
                                      ? context.pop()
                                      : context.go('/vault-plus'),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide.none,
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(context.l10n.vaultCancel),
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _submitDelete,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: ov.error,
                                    foregroundColor: ov.onError,
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(Symbols.delete_forever),
                                  label: Text(
                                    context.l10n.vaultPlusDeleteForever,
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
            ],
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
    this.mono = false,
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
  final bool mono;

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
            color: ov.surfaceContainerLowest.withValues(alpha: 0.90),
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
                  style: mono ? OpenVaultTheme.monoStyle(fontSize: 13) : null,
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

class _OvInfoPill extends StatelessWidget {
  const _OvInfoPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterMd,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: ov.surfaceContainerLow,
        borderRadius: BorderRadius.circular(OvRadius.full),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: ov.onSurfaceVariant),
      ),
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
    this.iconColor,
  });

  final IconData icon;
  final Color? iconColor;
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
            Icon(icon, color: iconColor ?? ov.primary),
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
  });

  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return InkWell(
      onTap: () => onChanged(!value),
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
              child: Text(label, style: Theme.of(context).textTheme.bodySmall),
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
        color: ov.inverseSurface.withValues(alpha: 0.92),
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

class _OvSelectPill extends StatelessWidget {
  const _OvSelectPill({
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
      color: selected ? ov.primaryContainer : ov.surfaceContainerLow,
      borderRadius: BorderRadius.circular(OvRadius.full),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OvRadius.full),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterMd,
            vertical: OvSpacing.gutterSm,
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: selected ? ov.onPrimary : ov.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _OvNavRow extends StatelessWidget {
  const _OvNavRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterLg,
          vertical: OvSpacing.gutterMd,
        ),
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
            Icon(Symbols.chevron_right, color: ov.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
