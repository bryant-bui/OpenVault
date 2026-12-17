import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../core/widgets/tour_coachmark_overlay.dart';
import '../../l10n/app_localizations.dart';
import '../items/item_shared_widgets.dart';
import '../tour/tour_specs.dart';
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
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _searchCtrl.dispose();
    _onboardPageCtrl.dispose();
    _activityTick.dispose();
    super.dispose();
  }

  Future<void> _unlockBiometric(bool isVi) async {
    final reason = AppLocalizations.of(context).fingerprintUnlock;
    bool ok = false;
    try {
      if (widget.biometricAuthenticator != null) {
        ok = await widget.biometricAuthenticator!(reason);
      } else {
        final localAuth = LocalAuthentication();
        final supported = await localAuth.isDeviceSupported();
        final canCheck = await localAuth.canCheckBiometrics;
        if (supported && canCheck) {
          ok = await localAuth.authenticate(localizedReason: reason);
        }
      }
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    final unlocked = ref
        .read(vaultPlusStateProvider.notifier)
        .unlockWithBiometrics(authenticated: ok);
    if (!unlocked) {
      final errCode =
          ref.read(vaultPlusStateProvider).lastError ?? 'biometric_failed';
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(localizeVaultPlusError(errCode, isVi))),
        );
    } else {
      _activityTick.value++;
      final synced = await ref.read(vaultPlusStateProvider.notifier).syncSafeFromServer();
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
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final safe = ref.watch(vaultPlusStateProvider);

    if (!safe.isConfigured) {
      if (!_showSetupForm) {
        return _buildOnboardingView(ov, l10n, isVi);
      }
      return _buildSetupPassphraseView(ov, l10n, isVi, safe);
    }

    if (!safe.recoveryConfirmed) {
      return _buildInlineEmergencyKeyView(ov, isVi, safe);
    }

    if (!safe.isUnlocked) {
      if (safe.isInCooldown) {
        return _buildCooldownView(ov, isVi, safe);
      }
      return _buildUnlockView(ov, l10n, isVi, safe);
    }

    return _buildStorageView(ov, l10n, isVi, safe);
  }

  /// 133–136 | Vault+ · Onboarding 1..4 (Light)
  Widget _buildOnboardingView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final slides = isVi
        ? [
            (
              Symbols.shield_lock,
              'Két Cá Nhân Tách Biệt',
              'Lưu trữ những tài liệu nhạy cảm nhất — CCCD, hộ chiếu, bằng lái xe, hồ sơ y tế PDF và ảnh riêng tư (tối đa 5 MB mỗi tệp).',
            ),
            (
              Symbols.vpn_key,
              'Kiến Trúc SafeKey Độc Lập',
              'Vận hành bằng khóa SafeKey 64-byte độc lập, tách biệt hoàn toàn khỏi kho chính. Mọi tệp đều được mã hóa AES-256-GCM trước khi tải lên.',
            ),
            (
              Symbols.verified_user,
              'Bảo Vệ Chủ Động Đa Lớp',
              'Chống chụp màn hình, tự động khóa thông minh, khóa chờ 15 phút khi nhập sai mật khẩu 5 lần và khôi phục ngoại tuyến qua Khóa Khôi Phục.',
            ),
            (
              Symbols.key,
              'Sẵn Sàng Tạo Vault+',
              'Thiết lập Mật Khẩu Chính riêng ngay bây giờ. Bạn có thể bật Mở khóa bằng Vân tay trong phần Cài đặt Vault+ ngay sau đó.',
            ),
          ]
        : [
            (
              Symbols.shield_lock,
              'Isolated Personal Safe',
              'Store your most sensitive documents — national IDs, passports, driver licenses, medical PDFs, and private photos (up to 5 MB per file).',
            ),
            (
              Symbols.vpn_key,
              'Independent SafeKey Architecture',
              'Powered by an independent 64-byte SafeKey isolated from your main vault with AES-256-GCM encryption.',
            ),
            (
              Symbols.verified_user,
              'Active Multi-Layer Defense',
              'Screenshot blocking, smart auto-lock, 15-minute cooldown after 5 wrong attempts, and offline recovery.',
            ),
            (
              Symbols.key,
              'Ready to Create Vault+',
              'Set a dedicated master passphrase now. Biometric unlock can be toggled anytime in Vault+ Settings.',
            ),
          ];

    final isLast = _onboardPage == slides.length - 1;

    return SafeArea(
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
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Symbols.shield_lock,
                        size: 18,
                        fill: 1.0,
                        color: ov.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.tabVaultPlus,
                        style: textTheme.labelLarge?.copyWith(color: ov.primary),
                      ),
                    ],
                  ),
                ),
                if (!isLast)
                  TextButton(
                    onPressed: () => setState(() => _showSetupForm = true),
                    child: Text(l10n.tourSkip),
                  ),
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
                        constraints:
                            BoxConstraints(minHeight: constraints.maxHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildHeroIllustration(ov, icon),
                            const SizedBox(height: OvSpacing.gutterLg),
                            Text(
                              title,
                              textAlign: TextAlign.center,
                              style: textTheme.headlineMedium,
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              body,
                              textAlign: TextAlign.center,
                              style: textTheme.bodyMedium
                                  ?.copyWith(color: ov.onSurfaceVariant),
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
                    width: _onboardPage == i ? 22 : 8,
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
            FilledButton.icon(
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
              style: FilledButton.styleFrom(
                backgroundColor: ov.primaryContainer,
                foregroundColor: ov.onPrimary,
                minimumSize: const Size.fromHeight(50),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Symbols.arrow_forward),
              label: Text(
                isLast
                    ? (isVi ? 'Thiết lập ngay' : 'Set up now')
                    : (isVi ? 'Tiếp theo' : 'Next'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroIllustration(OpenVaultThemeTokens ov, IconData icon) {
    return SizedBox(
      width: 210,
      height: 168,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 168,
            height: 168,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  ov.primaryContainer.withValues(alpha: 0.20),
                  ov.background.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          Transform.rotate(
            angle: -0.12,
            child: Container(
              width: 136,
              height: 92,
              decoration: BoxDecoration(
                color: ov.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(OvRadius.md),
                border: Border.all(
                  color: ov.secondaryContainer,
                  width: 2.0,
                ),
              ),
            ),
          ),
          Transform.rotate(
            angle: 0.04,
            child: Container(
              width: 136,
              height: 94,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ov.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(OvRadius.md),
                border: Border.all(
                  color: ov.primaryContainer,
                  width: 2.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: ov.primaryContainer.withValues(alpha: 0.18),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 38,
                    decoration: BoxDecoration(
                      color: ov.accentSoft,
                      borderRadius: BorderRadius.circular(OvRadius.sm),
                    ),
                    child: Icon(icon, color: ov.primaryContainer, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: ov.primaryContainer.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 6,
                          width: 44,
                          decoration: BoxDecoration(
                            color: ov.outlineVariant,
                            borderRadius: BorderRadius.circular(3),
                          ),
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

  Future<void> _submitSetup(bool isVi) async {
    if (ref.read(vaultPlusStateProvider).isBusy) return;
    if (_passCtrl.text != _confirmCtrl.text) {
      setState(
        () => _setupError = isVi
            ? 'Mật khẩu xác nhận không khớp'
            : 'Passphrases do not match',
      );
      return;
    }
    setState(() => _setupError = null);
    final ok = await ref.read(vaultPlusStateProvider.notifier).setupPassphrase(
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

  /// 139 | Vault+ · Thiết Lập Mật Khẩu Chính (Light)
  Widget _buildSetupPassphraseView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final rawLevel = _passCtrl.text.isEmpty
        ? ''
        : (RustCryptoBridge.instance
                .call('classify_password_strength', {'password': _passCtrl.text})[
                    'strength']
                ?.toString() ??
            '');
    final strengthText = localizeStrengthLevel(rawLevel, isVi);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          OvSpacing.pageMargin,
          OvSpacing.gutterMd,
          OvSpacing.pageMargin,
          OvSpacing.dockClearance,
        ),
        children: [
          Row(
            children: [
              ItemGlassCircleButton(
                icon: Symbols.arrow_back,
                onTap: () => setState(() => _showSetupForm = false),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Text(
                  isVi ? 'Khởi tạo SafeKey' : 'Initialize SafeKey',
                  style: textTheme.titleMedium,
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
          const SizedBox(height: OvSpacing.gutterMd),
          OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            showBorder: false,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Symbols.shield_lock, color: ov.primary, size: 28),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        l10n.vaultPlusSetupTitle,
                        style: textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  isVi
                      ? 'Tạo mật khẩu chính độc lập cho Két Cá Nhân. Khóa SafeKey 64-byte sẽ được sinh và mã hóa cục bộ ngay trên thiết bị.'
                      : 'Create an independent passphrase for your Personal Safe. A 64-byte SafeKey is generated and wrapped locally.',
                  style:
                      textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                Wrap(
                  spacing: OvSpacing.gutterSm,
                  runSpacing: OvSpacing.gutterXs,
                  children: [
                    _OvInfoPill(
                      label: isVi
                          ? 'Khuyến nghị 12+ ký tự'
                          : '12+ chars recommended',
                    ),
                    _OvInfoPill(
                      label:
                          isVi ? 'AES-256-GCM Cục bộ' : 'Local AES-256-GCM',
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                _OvFlatField(
                  label: l10n.vaultPlusPassphraseLabel,
                  controller: _passCtrl,
                  icon: Symbols.key,
                  obscureText: _obscure,
                  hintText: isVi ? 'Tối thiểu 12 ký tự' : 'At least 12 characters',
                  badgeText: strengthText.isNotEmpty ? strengthText : null,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                _OvFlatField(
                  label: isVi ? 'Xác nhận mật khẩu' : 'Confirm passphrase',
                  controller: _confirmCtrl,
                  icon: Symbols.check_circle,
                  obscureText: _obscure,
                  hintText: isVi
                      ? 'Nhập lại mật khẩu chính'
                      : 'Re-enter master passphrase',
                  onSubmitted: (_) => _submitSetup(isVi),
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                _OvSwitchRow(
                  icon: Symbols.fingerprint,
                  title: isVi
                      ? 'Mở khóa bằng Vân tay'
                      : 'Unlock with Biometrics',
                  subtitle: isVi
                      ? 'Mở nhanh két sau khi khởi tạo'
                      : 'Quick unlock after setup',
                  value: _setupBiometric,
                  onChanged: (v) => setState(() => _setupBiometric = v),
                ),
                if ((_setupError ?? safe.lastError) != null) ...[
                  const SizedBox(height: OvSpacing.gutterSm),
                  Text(
                    _setupError ??
                        localizeVaultPlusError(safe.lastError!, isVi),
                    style: textTheme.bodySmall?.copyWith(color: ov.error),
                  ),
                ],
                const SizedBox(height: OvSpacing.gutterLg),
                FilledButton.icon(
                  onPressed: safe.isBusy ? null : () => _submitSetup(isVi),
                  style: FilledButton.styleFrom(
                    backgroundColor: ov.primaryContainer,
                    foregroundColor: ov.onPrimary,
                    minimumSize: const Size.fromHeight(50),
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
                  label: Text(
                    isVi
                        ? 'Tạo Vault+ & Lấy Khóa Khôi Phục'
                        : 'Create Vault+ & Get Recovery Key',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 129 | Vault+ · Khóa Khôi Phục Khẩn Cấp (Onboarding Step)
  Widget _buildInlineEmergencyKeyView(
    OpenVaultThemeTokens ov,
    bool isVi,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final code = safe.safeRecoveryCode?.trim();
    final hasCode = code != null && code.isNotEmpty;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          OvSpacing.pageMargin,
          OvSpacing.gutterMd,
          OvSpacing.pageMargin,
          OvSpacing.dockClearance,
        ),
        children: [
          OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            showBorder: false,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: ov.successSoft,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      isVi ? 'AES-256 · Ngoại tuyến' : 'AES-256 · Offline',
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: ov.success,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                Row(
                  children: [
                    Icon(Symbols.key, color: ov.primary, size: 28),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        isVi
                            ? 'Khóa Khôi Phục Khẩn Cấp'
                            : 'Emergency Recovery Key',
                        style: textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  isVi
                      ? 'Dùng mã dự phòng duy nhất này để mở khóa và khôi phục quyền truy cập Vault+ khi bạn quên mật khẩu chính.'
                      : 'Use this unique backup code to unlock and restore Vault+ if you forget your passphrase.',
                  style:
                      textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                Text(
                  isVi ? 'Mã khôi phục 32 ký tự' : '32-character recovery key',
                  style: textTheme.labelSmall
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                _OvRecoveryKeyStrip(
                  code: hasCode ? code : null,
                  isVi: isVi,
                ),
                const SizedBox(height: OvSpacing.gutterMd),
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
                                      value: code!,
                                    );
                                ScaffoldMessenger.of(context)
                                  ..clearSnackBars()
                                  ..showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        isVi
                                            ? 'Đã sao chép Khóa Khôi Phục'
                                            : 'Copied recovery key',
                                      ),
                                    ),
                                  );
                              },
                        icon: const Icon(Symbols.content_copy),
                        label: Text(
                          isVi ? 'Sao chép khóa' : 'Copy key',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(side: BorderSide.none),
                        // No print/PDF pipeline wired yet: fail closed instead
                        // of pretending a recovery sheet was produced.
                        onPressed: null,
                        icon: const Icon(Symbols.print),
                        label: Text(
                          isVi ? 'Lưu / In PDF' : 'Save / Print PDF',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                Row(
                  children: [
                    Icon(Symbols.warning, color: ov.warning, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isVi
                            ? 'Không chia sẻ khóa này với bất kỳ ai. OpenVault không thể đặt lại khóa giúp bạn.'
                            : 'Never share this key. OpenVault cannot reset it for you.',
                        style: textTheme.bodySmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                _OvCheckRow(
                  value: _recoveryAck && hasCode,
                  enabled: hasCode,
                  label: isVi
                      ? 'Tôi đã sao lưu Khóa Khôi Phục ở nơi an toàn'
                      : 'I saved my Recovery Key in a safe place',
                  onChanged: (v) => setState(() => _recoveryAck = v),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                FilledButton.icon(
                  onPressed: (_recoveryAck && hasCode)
                      ? () => ref
                          .read(vaultPlusStateProvider.notifier)
                          .confirmRecoveryBackup()
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: ov.primaryContainer,
                    foregroundColor: ov.onPrimary,
                    minimumSize: const Size.fromHeight(50),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Symbols.arrow_forward),
                  label: Text(
                    isVi ? 'Tiếp tục vào Vault+' : 'Continue to Vault+',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 123 | Vault+ · Chờ Khóa 15 Phút (Light)
  Widget _buildCooldownView(
    OpenVaultThemeTokens ov,
    bool isVi,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          OvSpacing.pageMargin,
          OvSpacing.gutterXl,
          OvSpacing.pageMargin,
          OvSpacing.dockClearance,
        ),
        children: [
          OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            showBorder: false,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: ov.error.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Text(
                        isVi ? 'Tạm khóa 15 phút' : '15-minute cooldown',
                        style: textTheme.labelSmall?.copyWith(color: ov.error),
                      ),
                    ),
                    Text(
                      '${isVi ? 'Sai' : 'Failed'} ${safe.failedAttempts} / 5',
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 12,
                        color: ov.error,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterLg),
                Icon(Symbols.timer, size: 52, color: ov.error),
                const SizedBox(height: OvSpacing.gutterSm),
                Text(
                  isVi ? 'Thử quá nhiều lần' : 'Too many attempts',
                  textAlign: TextAlign.center,
                  style: textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  isVi
                      ? 'Phát hiện nhiều lần nhập sai mật khẩu liên tiếp. Vui lòng chờ hết thời gian hoặc khôi phục ngay.'
                      : 'Multiple incorrect passphrases detected. Wait for the timer or recover with your key.',
                  textAlign: TextAlign.center,
                  style:
                      textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
                ),
                const SizedBox(height: OvSpacing.gutterLg),
                _CooldownCountdownCard(
                  cooldownUntil: safe.cooldownUntil,
                  isVi: isVi,
                ),
                const SizedBox(height: OvSpacing.gutterLg),
                FilledButton.icon(
                  onPressed: () => context.push('/vault-plus/recover'),
                  style: FilledButton.styleFrom(
                    backgroundColor: ov.primaryContainer,
                    foregroundColor: ov.onPrimary,
                    minimumSize: const Size.fromHeight(48),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Symbols.key),
                  label: Text(
                    isVi
                        ? 'Khôi phục bằng Khóa Khôi Phục'
                        : 'Recover with Recovery Key',
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                OutlinedButton.icon(
                  onPressed: () => context.push('/vault-plus/delete'),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide.none,
                    foregroundColor: ov.error,
                    minimumSize: const Size.fromHeight(48),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Symbols.delete_forever),
                  label: Text(isVi ? 'Đặt lại Vault+' : 'Reset Vault+'),
                ),
              ],
            ),
          ),
        ],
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
      final synced = await ref.read(vaultPlusStateProvider.notifier).syncSafeFromServer();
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

  /// 132 | Vault+ · Mở Khóa Mật Khẩu & Vân Tay (Light)
  Widget _buildUnlockView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final authEmail = ref.watch(authStateProvider).email.trim();
    final userLabel = authEmail.isNotEmpty ? authEmail : l10n.tabVaultPlus;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          OvSpacing.pageMargin,
          OvSpacing.gutterXl,
          OvSpacing.pageMargin,
          OvSpacing.dockClearance,
        ),
        children: [
          OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            showBorder: false,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: ov.secondaryContainer.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      isVi
                          ? 'AES-256-GCM · Đang khóa'
                          : 'AES-256-GCM · Locked',
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: ov.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: ov.primaryContainer,
                        borderRadius: BorderRadius.circular(OvRadius.lg),
                      ),
                      child: Center(
                        child: Text(
                          'V+',
                          style: textTheme.titleMedium
                              ?.copyWith(color: ov.onPrimary),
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
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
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
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterLg),
                _OvFlatField(
                  label: l10n.vaultPlusPassphraseLabel,
                  controller: _passCtrl,
                  icon: Symbols.lock,
                  obscureText: _obscure,
                  hintText: isVi
                      ? 'Nhập mật khẩu chính Vault+'
                      : 'Enter Vault+ master passphrase',
                  onSubmitted: (_) => _submitUnlock(),
                  trailing: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure ? Symbols.visibility : Symbols.visibility_off,
                    ),
                  ),
                ),
                if (safe.lastError != null) ...[
                  const SizedBox(height: OvSpacing.gutterSm),
                  Text(
                    localizeVaultPlusError(safe.lastError!, isVi),
                    style: textTheme.bodySmall?.copyWith(color: ov.error),
                  ),
                ],
                const SizedBox(height: OvSpacing.gutterLg),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: ov.primaryContainer,
                    foregroundColor: ov.onPrimary,
                    minimumSize: const Size.fromHeight(50),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: safe.isBusy ? null : _submitUnlock,
                  child: safe.isBusy
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ov.onPrimary,
                          ),
                        )
                      : Text(l10n.vaultPlusUnlockButton),
                ),
                if (safe.biometricFetchEnabled) ...[
                  const SizedBox(height: OvSpacing.gutterSm),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide.none,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => _unlockBiometric(isVi),
                    icon: const Icon(Symbols.fingerprint),
                    label: Text(l10n.fingerprintUnlock),
                  ),
                ],
                const SizedBox(height: OvSpacing.gutterSm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => context.push('/vault-plus/recover'),
                      child: Text(isVi ? 'Quên mật khẩu?' : 'Forgot passphrase?'),
                    ),
                    TextButton(
                      onPressed: () => context.push('/vault-plus/delete'),
                      style: TextButton.styleFrom(foregroundColor: ov.error),
                      child: Text(isVi ? 'Đặt lại Vault+' : 'Reset Vault+'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 131 | Vault+ · Không Gian Lưu Trữ Opt A — Bento & Thẻ Ghim (Light)
  Widget _buildStorageView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final query = _searchCtrl.text.trim().toLowerCase();
    final hasActiveFilter = query.isNotEmpty ||
        safe.storageFilter != SafeStorageFilter.all ||
        safe.selectedFolder != null;
    final docs = safe.filteredDocuments
        .where(
          (d) =>
              query.isEmpty ||
              d.title.toLowerCase().contains(query) ||
              (d.noteContent ?? '').toLowerCase().contains(query),
        )
        .toList(growable: false);

    final totalBytes =
        safe.documents.fold<int>(0, (acc, d) => acc + d.byteLength);
    final mbText = totalBytes >= 1024 * 1024
        ? '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(totalBytes / 1024).clamp(0, 999).toStringAsFixed(0)} KB';
    final rawRatio = totalBytes / (2 * 1024 * 1024 * 1024);
    final usedRatio = totalBytes == 0 ? 0.0 : rawRatio.clamp(0.01, 1.0);
    final usedLabel = totalBytes == 0
        ? '0%'
        : (rawRatio < 0.01 ? '<1%' : '${(rawRatio * 100).round()}%');

    Widget buildGridCard(SafeDocumentItem doc) {
      return OvLiquidGlassSurface(
        style: OvGlassStyle.surface,
        showBorder: false,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
        padding: const EdgeInsets.all(OvSpacing.gutterMd),
        onTap: () => showVaultPlusDocDetailSheet(
          context,
          doc: doc,
          isVi: isVi,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  doc.isPdf
                      ? Symbols.picture_as_pdf
                      : doc.isImage
                          ? Symbols.image
                          : Symbols.description,
                  color: ov.primaryContainer,
                ),
                if (doc.isFavorite) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Symbols.star,
                    size: 16,
                    fill: 1.0,
                    color: ov.warning,
                  ),
                ],
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showVaultPlusDocOptionsSheet(
                    context,
                    ref: ref,
                    doc: doc,
                    isVi: isVi,
                  ),
                  icon: Icon(
                    Symbols.more_horiz,
                    size: 18,
                    color: ov.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            Text(
              doc.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall,
            ),
            const SizedBox(height: 2),
            Text(
              'OVSF v1 · ${(doc.byteLength / 1024).toStringAsFixed(1)} KB',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(color: ov.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _activityTick.value++,
      child: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterMd,
                OvSpacing.pageMargin,
                OvSpacing.dockClearance,
              ),
              children: [
                // Header: Emerald shield + Vault+ + isolated countdown + Settings + Help + Lock
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: ov.successSoft,
                        borderRadius: BorderRadius.circular(OvRadius.standard),
                      ),
                      child: Icon(
                        Symbols.shield_lock,
                        size: 22,
                        fill: 1.0,
                        color: ov.success,
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  l10n.tabVaultPlus,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.headlineMedium,
                                ),
                              ),
                              const SizedBox(width: 6),
                              _AutoLockCountdownPill(
                                minutes: safe.autoLockMinutes,
                                activityTick: _activityTick,
                                onExpired: () {
                                  if (mounted) {
                                    ref
                                        .read(vaultPlusStateProvider.notifier)
                                        .lockSafe();
                                  }
                                },
                              ),
                            ],
                          ),
                          Text(
                            isVi
                                ? 'Không gian tài liệu bảo mật'
                                : 'Isolated document space',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => context.push('/vault-plus/settings'),
                      icon: const Icon(Symbols.settings),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _showTour = true),
                      icon: const Icon(Symbols.help_outline),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      onTap: () =>
                          ref.read(vaultPlusStateProvider.notifier).lockSafe(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: ov.errorContainer.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Symbols.lock, size: 15, color: ov.error),
                            const SizedBox(width: 4),
                            Text(
                              isVi ? 'Khóa' : 'Lock',
                              style: textTheme.labelSmall
                                  ?.copyWith(color: ov.error),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: OvSpacing.gutterMd),

                // Search & New Folder row
                Row(
                  children: [
                    Expanded(
                      child: _OvSearchField(
                        controller: _searchCtrl,
                        hintText: isVi
                            ? 'Tìm tài liệu trong Vault+...'
                            : 'Search Vault+ documents...',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    ItemGlassCircleButton(
                      icon: Symbols.create_new_folder,
                      onTap: () => showVaultPlusCreateFolderSheet(
                        context,
                        ref: ref,
                        isVi: isVi,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: OvSpacing.gutterMd),

                // Asymmetric 6:6 Bento Overview Strip
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(OvSpacing.gutterLg),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(OvRadius.xl),
                            color: ov.surfaceContainerLowest.withValues(
                              alpha: 0.92,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    ov.primaryContainer.withValues(alpha: 0.12),
                                blurRadius: 24,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.accentSoft,
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.full),
                                    ),
                                    child: Text(
                                      'AES-256',
                                      style: OpenVaultTheme.monoStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: ov.primary,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Symbols.verified_user,
                                    color: ov.primary,
                                    size: 20,
                                  ),
                                ],
                              ),
                              const SizedBox(height: OvSpacing.gutterMd),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    mbText,
                                    style: textTheme.headlineMedium?.copyWith(
                                      color: ov.onSurface,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    isVi
                                        ? '${safe.documents.length} tệp · ${safe.folders.length} thư mục'
                                        : '${safe.documents.length} files · ${safe.folders.length} folders',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: ov.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: OvSpacing.gutterSm),
                              Row(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.full),
                                      child: LinearProgressIndicator(
                                        value: usedRatio,
                                        minHeight: 6,
                                        backgroundColor: ov.primaryContainer
                                            .withValues(alpha: 0.16),
                                        color: ov.primaryContainer,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    usedLabel,
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 11,
                                      color: ov.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Expanded(
                        child: Column(
                          children: [
                            Expanded(
                              child: OvLiquidGlassSurface(
                                style: OvGlassStyle.surface,
                                showBorder: false,
                                borderRadius: BorderRadius.circular(OvRadius.xl),
                                tintColor: ov.surfaceContainerLowest
                                    .withValues(alpha: 0.92),
                                padding: const EdgeInsets.all(OvSpacing.gutterMd),
                                onTap: () {
                                  final next = safe.selectedFolder == null
                                      ? safe.folders.firstOrNull
                                      : null;
                                  ref
                                      .read(vaultPlusStateProvider.notifier)
                                      .setSelectedFolder(next);
                                },
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: ov.warningSoft,
                                            borderRadius: BorderRadius.circular(
                                              OvRadius.sm,
                                            ),
                                          ),
                                          child: Icon(
                                            Symbols.folder,
                                            size: 18,
                                            fill: 1.0,
                                            color: ov.warning,
                                          ),
                                        ),
                                        Icon(
                                          Symbols.chevron_right,
                                          size: 18,
                                          color: ov.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          safe.selectedFolder ??
                                              (isVi
                                                  ? 'Tất cả thư mục'
                                                  : 'All folders'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.titleSmall,
                                        ),
                                        Text(
                                          isVi
                                              ? '${safe.folders.length} thư mục'
                                              : '${safe.folders.length} folders',
                                          style: textTheme.bodySmall?.copyWith(
                                            color: ov.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            OvLiquidGlassSurface(
                              style: OvGlassStyle.surface,
                              showBorder: false,
                              borderRadius: BorderRadius.circular(OvRadius.xl),
                              tintColor: ov.surfaceContainerLowest
                                  .withValues(alpha: 0.92),
                              padding: const EdgeInsets.all(OvSpacing.gutterMd),
                              onTap: () => context.push('/vault-plus/camera'),
                              child: Row(
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: ov.accentSoft,
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.sm),
                                    ),
                                    child: Icon(
                                      Symbols.document_scanner,
                                      size: 18,
                                      color: ov.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          l10n.vaultPlusCaptureCamera,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.labelLarge
                                              ?.copyWith(fontSize: 12.5),
                                        ),
                                        Text(
                                          isVi ? 'Không lưu tạm' : 'RAM-only',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodySmall?.copyWith(
                                            fontSize: 11,
                                            color: ov.onSurfaceVariant,
                                          ),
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
                    ],
                  ),
                ),

                const SizedBox(height: OvSpacing.gutterMd),

                // Storage Filter Pills + Folders
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChipPill(
                        label: l10n.vaultPlusFilterAll,
                        selected: safe.storageFilter == SafeStorageFilter.all &&
                            safe.selectedFolder == null,
                        onTap: () {
                          final n = ref.read(vaultPlusStateProvider.notifier);
                          n.setFilter(SafeStorageFilter.all);
                          n.setSelectedFolder(null);
                        },
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      _FilterChipPill(
                        label: isVi ? 'Yêu thích' : 'Favorites',
                        selected:
                            safe.storageFilter == SafeStorageFilter.favorites,
                        onTap: () => ref
                            .read(vaultPlusStateProvider.notifier)
                            .setFilter(SafeStorageFilter.favorites),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      _FilterChipPill(
                        label: l10n.vaultPlusFilterDocs,
                        selected:
                            safe.storageFilter == SafeStorageFilter.documents,
                        onTap: () => ref
                            .read(vaultPlusStateProvider.notifier)
                            .setFilter(SafeStorageFilter.documents),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      _FilterChipPill(
                        label: l10n.vaultPlusFilterPhotos,
                        selected: safe.storageFilter == SafeStorageFilter.photos,
                        onTap: () => ref
                            .read(vaultPlusStateProvider.notifier)
                            .setFilter(SafeStorageFilter.photos),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      _FilterChipPill(
                        label: l10n.vaultPlusFilterNotes,
                        selected: safe.storageFilter == SafeStorageFilter.notes,
                        onTap: () => ref
                            .read(vaultPlusStateProvider.notifier)
                            .setFilter(SafeStorageFilter.notes),
                      ),
                      for (final folder in safe.folders) ...[
                        const SizedBox(width: OvSpacing.gutterSm),
                        _FilterChipPill(
                          label: folder,
                          selected: safe.selectedFolder == folder,
                          onTap: () => ref
                              .read(vaultPlusStateProvider.notifier)
                              .setSelectedFolder(
                                safe.selectedFolder == folder ? null : folder,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: OvSpacing.gutterMd),

                // Section Header: Tài liệu & Thư mục + Folder Options + Grid/List + Add
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${isVi ? 'Tài liệu & Thư mục' : 'Documents & Folders'} (${docs.length})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall,
                      ),
                    ),
                    if (safe.selectedFolder != null)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => showVaultPlusFolderOptionsSheet(
                          context,
                          ref: ref,
                          folderName: safe.selectedFolder!,
                          itemCount: safe.documents
                              .where((d) => d.folderId == safe.selectedFolder)
                              .length,
                          isVi: isVi,
                        ),
                        icon: const Icon(Symbols.more_horiz),
                      ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => ref
                          .read(vaultPlusStateProvider.notifier)
                          .toggleGridView(),
                      icon: Icon(
                        safe.isGridView
                            ? Symbols.view_agenda
                            : Symbols.grid_view,
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => showVaultPlusAddDocumentSheet(
                        context,
                        ref: ref,
                        isVi: isVi,
                      ),
                      icon: const Icon(Symbols.add, size: 18),
                      label: Text(isVi ? 'Thêm' : 'Add'),
                    ),
                  ],
                ),

                const SizedBox(height: OvSpacing.gutterSm),

                // Visible folder cards with one-tap more_horiz menu
                if (safe.folders.isNotEmpty &&
                    safe.selectedFolder == null &&
                    query.isEmpty) ...[
                  for (final folder in safe.folders)
                    Padding(
                      padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                      child: OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        showBorder: false,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.90),
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterMd,
                          vertical: OvSpacing.gutterSm,
                        ),
                        onTap: () => ref
                            .read(vaultPlusStateProvider.notifier)
                            .setSelectedFolder(folder),
                        child: Row(
                          children: [
                            Icon(Symbols.folder, color: ov.warning),
                            const SizedBox(width: OvSpacing.gutterMd),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    folder,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleSmall,
                                  ),
                                  Text(
                                    '${safe.documents.where((d) => d.folderId == folder).length} ${isVi ? 'tài liệu' : 'items'}',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: ov.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => showVaultPlusFolderOptionsSheet(
                                context,
                                ref: ref,
                                folderName: folder,
                                itemCount: safe.documents
                                    .where((d) => d.folderId == folder)
                                    .length,
                                isVi: isVi,
                              ),
                              icon: Icon(
                                Symbols.more_horiz,
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],

                if (docs.isEmpty)
                  OvLiquidGlassSurface(
                    style: OvGlassStyle.surface,
                    showBorder: false,
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                    tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                    padding: const EdgeInsets.all(OvSpacing.gutterXl),
                    child: Column(
                      children: [
                        Icon(
                          hasActiveFilter
                              ? Symbols.search_off
                              : Symbols.shield_lock,
                          size: 40,
                          color: ov.onSurfaceVariant,
                        ),
                        const SizedBox(height: OvSpacing.gutterSm),
                        Text(
                          hasActiveFilter
                              ? (isVi
                                  ? 'Không tìm thấy tài liệu phù hợp'
                                  : 'No matching documents')
                              : (isVi
                                  ? 'Chưa có tài liệu trong Vault+'
                                  : 'No documents in Vault+ yet'),
                          textAlign: TextAlign.center,
                          style: textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hasActiveFilter
                              ? (isVi
                                  ? 'Thử đổi từ khóa hoặc xóa bộ lọc đang chọn.'
                                  : 'Try another keyword or clear active filters.')
                              : (isVi
                                  ? 'Thêm PDF, ảnh từ thư viện, chụp Camera RAM hoặc tạo ghi chú nhanh mã hóa.'
                                  : 'Add PDFs, gallery photos, RAM camera scans, or encrypted quick notes.'),
                          textAlign: TextAlign.center,
                          style: textTheme.bodySmall
                              ?.copyWith(color: ov.onSurfaceVariant),
                        ),
                        const SizedBox(height: OvSpacing.gutterMd),
                        if (hasActiveFilter)
                          OutlinedButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              final n =
                                  ref.read(vaultPlusStateProvider.notifier);
                              n.setFilter(SafeStorageFilter.all);
                              n.setSelectedFolder(null);
                              setState(() {});
                            },
                            style: OutlinedButton.styleFrom(
                              side: BorderSide.none,
                              shape: const StadiumBorder(),
                            ),
                            child: Text(isVi ? 'Xem tất cả' : 'Show all'),
                          )
                        else
                          FilledButton.icon(
                            onPressed: () => showVaultPlusAddDocumentSheet(
                              context,
                              ref: ref,
                              isVi: isVi,
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: ov.primaryContainer,
                              foregroundColor: ov.onPrimary,
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Symbols.add),
                            label: Text(
                              isVi ? 'Thêm tài liệu' : 'Add document',
                            ),
                          ),
                      ],
                    ),
                  )
                else if (safe.isGridView)
                  Column(
                    children: [
                      for (int i = 0; i < docs.length; i += 2) ...[
                        if (i > 0) const SizedBox(height: OvSpacing.gutterMd),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: buildGridCard(docs[i])),
                              const SizedBox(width: OvSpacing.gutterMd),
                              Expanded(
                                child: i + 1 < docs.length
                                    ? buildGridCard(docs[i + 1])
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  )
                else
                  ...docs.map((doc) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                      child: OvLiquidGlassSurface(
                        style: OvGlassStyle.surface,
                        showBorder: false,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        tintColor:
                            ov.surfaceContainerLowest.withValues(alpha: 0.92),
                        padding: const EdgeInsets.all(OvSpacing.gutterMd),
                        onTap: () => showVaultPlusDocDetailSheet(
                          context,
                          doc: doc,
                          isVi: isVi,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              doc.isPdf
                                  ? Symbols.picture_as_pdf
                                  : doc.isImage
                                      ? Symbols.image
                                      : Symbols.description,
                              color: ov.primaryContainer,
                            ),
                            const SizedBox(width: OvSpacing.gutterMd),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    doc.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleSmall,
                                  ),
                                  Text(
                                    '${doc.createdAt} · OVSF v1',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.bodySmall
                                        ?.copyWith(color: ov.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            if (doc.isFavorite)
                              Icon(
                                Symbols.star,
                                size: 18,
                                fill: 1.0,
                                color: ov.warning,
                              ),
                            IconButton(
                              onPressed: () => showVaultPlusDocOptionsSheet(
                                context,
                                ref: ref,
                                doc: doc,
                                isVi: isVi,
                              ),
                              icon: Icon(
                                Symbols.more_horiz,
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),

                const SizedBox(height: OvSpacing.gutterLg),
                Text(
                  isVi
                      ? 'Mã hóa cục bộ AES-256-GCM trước khi đồng bộ'
                      : 'Encrypted locally with AES-256-GCM before sync',
                  textAlign: TextAlign.center,
                  style: textTheme.labelSmall
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (_showTour)
            TourCoachmarkOverlay(
              steps: OpenVaultTourSpecs.vaultPlusTour(isVi),
              onComplete: () => setState(() => _showTour = false),
              onSkip: () => setState(() => _showTour = false),
            ),
        ],
      ),
    );
  }
}

class _AutoLockCountdownPill extends StatefulWidget {
  const _AutoLockCountdownPill({
    required this.minutes,
    required this.activityTick,
    required this.onExpired,
  });

  final int minutes;
  final ValueNotifier<int> activityTick;
  final VoidCallback onExpired;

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
        setState(() => _remaining--);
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
    final ov = context.ov;
    final m = (_remaining ~/ 60).toString();
    final s = (_remaining % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: ov.successSoft,
        borderRadius: BorderRadius.circular(OvRadius.full),
      ),
      child: Text(
        '$m:$s',
        style: OpenVaultTheme.monoStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: ov.success,
        ),
      ),
    );
  }
}

class _CooldownCountdownCard extends StatefulWidget {
  const _CooldownCountdownCard({
    required this.cooldownUntil,
    required this.isVi,
  });

  final DateTime? cooldownUntil;
  final bool isVi;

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
        color: ov.surfaceContainerLow,
        borderRadius: BorderRadius.circular(OvRadius.lg),
      ),
      child: Column(
        children: [
          Text(
            widget.isVi
                ? 'Thời gian mở khóa tự động còn lại'
                : 'Time remaining until auto-unlock',
            style: textTheme.labelSmall?.copyWith(color: ov.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text(
            '$m:$s',
            style: textTheme.displaySmall?.copyWith(
              color: ov.error,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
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
            maxLines: 1,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ],
    );
  }
}

class _OvSearchField extends StatelessWidget {
  const _OvSearchField({
    required this.controller,
    required this.hintText,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterMd),
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest.withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(OvRadius.full),
      ),
      child: Row(
        children: [
          Icon(Symbols.search, size: 20, color: ov.onSurfaceVariant),
          const SizedBox(width: OvSpacing.gutterSm),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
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
        ],
      ),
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
        style: Theme.of(context)
            .textTheme
            .labelSmall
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
                    style: textTheme.bodySmall
                        ?.copyWith(color: ov.onSurfaceVariant),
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
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: enabled ? null : ov.onSurfaceVariant,
                    ),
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
  const _OvRecoveryKeyStrip({required this.code, required this.isVi});
  final String? code;
  final bool isVi;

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
              isVi
                  ? 'Khóa khôi phục chưa sẵn sàng trên phiên này. Không thể tiếp tục cho tới khi khóa thật được tạo.'
                  : 'Recovery key is not available in this session. You cannot continue until a real key is generated.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: ov.surfaceContainerLowest),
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
