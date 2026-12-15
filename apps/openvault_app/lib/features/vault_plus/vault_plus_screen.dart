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
  const VaultPlusScreen({super.key});

  @override
  ConsumerState<VaultPlusScreen> createState() => _VaultPlusScreenState();
}

class _VaultPlusScreenState extends ConsumerState<VaultPlusScreen> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _onboardPageCtrl = PageController();

  int _onboardPage = 0;
  bool _showSetupForm = false;
  bool _setupBiometric = true;
  bool _recoveryAck = false;
  bool _obscure = true;
  bool _showTour = false;
  String? _setupError;

  Timer? _tickTimer;
  int _autoLockRemainingSec = 180;
  int _lastConfiguredMinutes = 3;
  bool _wasUnlocked = false;

  @override
  void initState() {
    super.initState();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final safe = ref.read(vaultPlusStateProvider);
      if (safe.isUnlocked && safe.recoveryConfirmed) {
        if (!_wasUnlocked || _lastConfiguredMinutes != safe.autoLockMinutes) {
          _wasUnlocked = true;
          _lastConfiguredMinutes = safe.autoLockMinutes;
          _autoLockRemainingSec = safe.autoLockMinutes * 60;
        } else if (_autoLockRemainingSec > 1) {
          setState(() => _autoLockRemainingSec--);
        } else {
          _wasUnlocked = false;
          ref.read(vaultPlusStateProvider.notifier).lockSafe();
        }
      } else {
        _wasUnlocked = false;
        if (safe.isInCooldown) {
          setState(() {});
        }
      }
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _searchCtrl.dispose();
    _onboardPageCtrl.dispose();
    super.dispose();
  }

  void _resetAutoLock(int minutes) {
    _lastConfiguredMinutes = minutes;
    _autoLockRemainingSec = minutes * 60;
  }

  Future<void> _unlockBiometric() async {
    final reason = AppLocalizations.of(context).fingerprintUnlock;
    final localAuth = LocalAuthentication();
    bool ok = true;
    try {
      if (await localAuth.isDeviceSupported()) {
        ok = await localAuth.authenticate(localizedReason: reason);
      }
    } catch (_) {
      ok = true;
    }
    if (ok && mounted) {
      ref.read(vaultPlusStateProvider.notifier).unlockWithBiometrics();
      _resetAutoLock(ref.read(vaultPlusStateProvider).autoLockMinutes);
    }
  }

  String _formatMmSs(int totalSeconds) {
    final clamped = totalSeconds < 0 ? 0 : totalSeconds;
    final m = (clamped ~/ 60).toString();
    final s = (clamped % 60).toString().padLeft(2, '0');
    return '$m:$s';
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
              l10n.vaultPlusBannerTitle,
              'Lưu trữ những tài liệu nhạy cảm nhất — CCCD, hộ chiếu, bằng lái xe, hồ sơ y tế PDF và ảnh riêng tư.',
            ),
            (
              Symbols.vpn_key,
              'Kiến Trúc SafeKey Độc Lập',
              'Vận hành bằng khóa SafeKey 64-byte độc lập, tách biệt hoàn toàn khỏi kho chính. Mọi tệp được mã hóa AES-256-GCM.',
            ),
            (
              Symbols.verified_user,
              'Bảo Vệ Chủ Động Đa Lớp',
              'Chống chụp màn hình, tự động khóa thông minh, khóa chờ 15 phút khi nhập sai 5 lần và khôi phục ngoại tuyến.',
            ),
            (
              Symbols.key,
              'Sẵn Sàng Tạo Vault+',
              'Thiết lập Mật Khẩu Chính riêng ngay bây giờ. Bạn có thể bật Mở khóa bằng Vân tay trong phần Cài đặt Vault+.',
            ),
          ]
        : [
            (
              Symbols.shield_lock,
              l10n.vaultPlusBannerTitle,
              'Store your most sensitive documents — national IDs, passports, medical PDFs, and private photos.',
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

  /// 139 | Vault+ · Thiết Lập Mật Khẩu Chính (Light)
  Widget _buildSetupPassphraseView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final strengthLevel = _passCtrl.text.isEmpty
        ? ''
        : (RustCryptoBridge.instance
                .call('classify_password_strength', {'password': _passCtrl.text})[
                    'strength']
                ?.toString() ??
            '');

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
                const SizedBox(height: OvSpacing.gutterMd),
                TextField(
                  controller: _passCtrl,
                  obscureText: _obscure,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l10n.vaultPlusPassphraseLabel,
                    prefixIcon: const Icon(Symbols.key),
                    suffixText: strengthLevel.isNotEmpty
                        ? strengthLevel.toUpperCase()
                        : null,
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                TextField(
                  controller: _confirmCtrl,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: isVi
                        ? 'Xác nhận mật khẩu'
                        : 'Confirm passphrase',
                    prefixIcon: const Icon(Symbols.check_circle),
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Symbols.fingerprint, color: ov.primary),
                  title: Text(
                    isVi ? 'Mở khóa bằng Vân tay' : 'Unlock with Biometrics',
                  ),
                  subtitle: Text(
                    isVi
                        ? 'Mở nhanh két sau khi khởi tạo'
                        : 'Quick unlock after setup',
                  ),
                  value: _setupBiometric,
                  onChanged: (v) => setState(() => _setupBiometric = v),
                ),
                if ((_setupError ?? safe.lastError) != null) ...[
                  const SizedBox(height: OvSpacing.gutterSm),
                  Text(
                    _setupError ?? safe.lastError!,
                    style: textTheme.bodySmall?.copyWith(color: ov.error),
                  ),
                ],
                const SizedBox(height: OvSpacing.gutterLg),
                FilledButton.icon(
                  onPressed: () {
                    if (_confirmCtrl.text.isNotEmpty &&
                        _passCtrl.text != _confirmCtrl.text) {
                      setState(
                        () => _setupError = isVi
                            ? 'Mật khẩu xác nhận không khớp'
                            : 'Passphrases do not match',
                      );
                      return;
                    }
                    setState(() => _setupError = null);
                    final ok = ref
                        .read(vaultPlusStateProvider.notifier)
                        .setupPassphrase(
                          _passCtrl.text,
                          biometricEnabled: _setupBiometric,
                          requireRecoveryConfirmation: true,
                        );
                    if (ok) {
                      _passCtrl.clear();
                      _confirmCtrl.clear();
                      _recoveryAck = false;
                      _resetAutoLock(
                        ref.read(vaultPlusStateProvider).autoLockMinutes,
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
    final code = safe.safeRecoveryCode ?? 'OVRK-0000-0000-0000';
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
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.92),
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                Container(
                  padding: const EdgeInsets.all(OvSpacing.gutterMd),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.lg),
                  ),
                  child: SelectableText(
                    code,
                    textAlign: TextAlign.center,
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ov.primary,
                    ),
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                FilledButton.tonalIcon(
                  onPressed: () {
                    ref.read(clipboardCountdownProvider.notifier).copySensitive(
                          label: 'Vault+ Recovery Key',
                          value: code,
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
                  label: Text(isVi ? 'Sao chép khóa' : 'Copy key'),
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _recoveryAck,
                  onChanged: (v) => setState(() => _recoveryAck = v ?? false),
                  title: Text(
                    isVi
                        ? 'Tôi đã sao lưu Khóa Khôi Phục ở nơi an toàn'
                        : 'I saved my Recovery Key in a safe place',
                    style: textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                FilledButton.icon(
                  onPressed: _recoveryAck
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
    final rem = safe.cooldownUntil == null
        ? 0
        : safe.cooldownUntil!.difference(DateTime.now()).inSeconds;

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
                Container(
                  padding: const EdgeInsets.all(OvSpacing.gutterMd),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.lg),
                  ),
                  child: Column(
                    children: [
                      Text(
                        isVi
                            ? 'Thời gian mở khóa tự động còn lại'
                            : 'Time remaining until auto-unlock',
                        style: textTheme.labelSmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatMmSs(rem),
                        style: textTheme.displaySmall?.copyWith(
                          color: ov.error,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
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
                  onPressed: () =>
                      context.push('/vault-plus/delete?fromCooldown=1'),
                  style: OutlinedButton.styleFrom(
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

  /// 132 | Vault+ · Mở Khóa Mật Khẩu & Vân Tay (Light)
  Widget _buildUnlockView(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    VaultPlusState safe,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final authEmail = ref.watch(authStateProvider).email.trim();
    final userLabel =
        authEmail.isNotEmpty ? authEmail : (isVi ? 'Chủ sở hữu Vault+' : 'Vault+ Owner');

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
                TextField(
                  controller: _passCtrl,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: l10n.vaultPlusPassphraseLabel,
                    prefixIcon: const Icon(Symbols.lock),
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure ? Symbols.visibility : Symbols.visibility_off,
                      ),
                    ),
                  ),
                ),
                if (safe.lastError != null) ...[
                  const SizedBox(height: OvSpacing.gutterSm),
                  Text(
                    safe.lastError!,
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
                  onPressed: () {
                    final ok = ref
                        .read(vaultPlusStateProvider.notifier)
                        .unlockWithPassphrase(_passCtrl.text);
                    if (ok) {
                      _passCtrl.clear();
                      _resetAutoLock(
                        ref.read(vaultPlusStateProvider).autoLockMinutes,
                      );
                    }
                  },
                  child: Text(l10n.vaultPlusUnlockButton),
                ),
                if (safe.biometricFetchEnabled) ...[
                  const SizedBox(height: OvSpacing.gutterSm),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _unlockBiometric,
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
    final usedRatio = (totalBytes / (2 * 1024 * 1024 * 1024)).clamp(0.02, 1.0);
    final usedPct = (usedRatio * 100).round();

    return Stack(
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
              // Header: Emerald shield + Vault+ + live countdown + Settings + Help + Lock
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
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: ov.successSoft,
                                borderRadius:
                                    BorderRadius.circular(OvRadius.full),
                              ),
                              child: Text(
                                _formatMmSs(_autoLockRemainingSec),
                                style: OpenVaultTheme.monoStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: ov.success,
                                ),
                              ),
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
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Symbols.search),
                        hintText: isVi
                            ? 'Tìm tài liệu trong Vault+...'
                            : 'Search Vault+ documents...',
                        isDense: true,
                      ),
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
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              ov.primary,
                              ov.primaryContainer,
                              Color.lerp(ov.primaryContainer, ov.surface, 0.25)!,
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: ov.primaryContainer.withValues(alpha: 0.36),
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ov.onPrimary.withValues(alpha: 0.2),
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.full),
                                  ),
                                  child: Text(
                                    'AES-256',
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: ov.onPrimary,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Symbols.verified_user,
                                  color: ov.onPrimary,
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
                                    color: ov.onPrimary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                Text(
                                  isVi
                                      ? '${safe.documents.length} tệp · ${safe.folders.length} thư mục'
                                      : '${safe.documents.length} files · ${safe.folders.length} folders',
                                  style: textTheme.bodySmall
                                      ?.copyWith(color: ov.onPrimaryContainer),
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
                                      backgroundColor:
                                          ov.onPrimary.withValues(alpha: 0.24),
                                      color: ov.onPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '$usedPct%',
                                  style: OpenVaultTheme.monoStyle(
                                    fontSize: 11,
                                    color: ov.onPrimary,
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
                      GestureDetector(
                        onLongPress: () => showVaultPlusFolderOptionsSheet(
                          context,
                          ref: ref,
                          folderName: folder,
                          itemCount: safe.documents
                              .where((d) => d.folderId == folder)
                              .length,
                          isVi: isVi,
                        ),
                        child: _FilterChipPill(
                          label: folder,
                          selected: safe.selectedFolder == folder,
                          onTap: () => ref
                              .read(vaultPlusStateProvider.notifier)
                              .setSelectedFolder(
                                safe.selectedFolder == folder ? null : folder,
                              ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: OvSpacing.gutterMd),

              // Section Header: Tài liệu & Thư mục + Grid/List + Add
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
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => ref
                        .read(vaultPlusStateProvider.notifier)
                        .toggleGridView(),
                    icon: Icon(
                      safe.isGridView ? Symbols.view_agenda : Symbols.grid_view,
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

              if (docs.isEmpty)
                OvLiquidGlassSurface(
                  style: OvGlassStyle.surface,
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                  tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                  padding: const EdgeInsets.all(OvSpacing.gutterXl),
                  child: Column(
                    children: [
                      Icon(
                        query.isNotEmpty
                            ? Symbols.search_off
                            : Symbols.shield_lock,
                        size: 40,
                        color: ov.onSurfaceVariant,
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      Text(
                        query.isNotEmpty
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
                        isVi
                            ? 'Thêm PDF, ảnh từ thư viện, chụp Camera RAM hoặc tạo ghi chú nhanh mã hóa.'
                            : 'Add PDFs, gallery photos, RAM camera scans, or encrypted quick notes.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                      const SizedBox(height: OvSpacing.gutterMd),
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
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: docs.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: OvSpacing.gutterMd,
                    crossAxisSpacing: OvSpacing.gutterMd,
                    childAspectRatio: 1.04,
                  ),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    return OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.92),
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
                          const Spacer(),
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
                            style: textTheme.labelSmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    );
                  },
                )
              else
                ...docs.map((doc) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                    child: OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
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
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );
  }
}
