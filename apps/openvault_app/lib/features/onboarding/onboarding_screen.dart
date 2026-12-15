import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../l10n/app_localizations.dart';

/// 1:1 Stitch Onboarding Flow (`ONBOARDING_1..5.html` / `Onboarding 1–5 (Light)`).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    _pageController.animateToPage(
      index,
      duration: OvMotion.surfaceEnter,
      curve: OvMotion.surfaceEnterCurve,
    );
  }

  Future<void> _finishTo(String route) async {
    await ref.read(authStateProvider.notifier).completeOnboarding();
    if (mounted) {
      context.go(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final showSkip = _page >= 1 && _page <= 3;

    final primaryLabel = switch (_page) {
      0 => isVi ? 'Bắt đầu' : 'Get Started',
      4 => isVi ? 'Tạo tài khoản mới' : 'Create Account',
      _ => isVi ? 'Tiếp theo' : 'Next',
    };

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.pageMargin,
              vertical: OvSpacing.gutterXl,
            ),
            child: Column(
              children: [
                // Top Onboarding Header (counter + conditional Skip pill on slides 2..4)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_page + 1} / 5',
                        style: OpenVaultTheme.monoStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: ov.onSurfaceVariant,
                        ),
                      ),
                      if (showSkip)
                        InkWell(
                          onTap: () => _goToPage(4),
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterMd,
                              vertical: OvSpacing.gutterXs,
                            ),
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLowest.withValues(alpha: 0.80),
                              borderRadius: BorderRadius.circular(OvRadius.full),
                            ),
                            child: Text(
                              isVi ? 'Bỏ qua' : 'Skip',
                              style: textTheme.labelSmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: 32),
                    ],
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterLg),
                // Main 5-slide Pager
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (index) => setState(() => _page = index),
                    children: [
                      _SlideContainer(child: _SlideWelcome(isVi: isVi)),
                      _SlideContainer(child: _SlideFastLogin(isVi: isVi)),
                      _SlideContainer(child: _SlideAccessAnywhere(isVi: isVi)),
                      _SlideContainer(child: _SlideMoreThanPasswords(isVi: isVi)),
                      _SlideContainer(child: _SlideSecureByDesign(isVi: isVi)),
                    ],
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterLg),
                // Pager Dots + Primary Pill CTA + Secondary Sign-In Link
                Padding(
                  padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(5, (i) {
                          final active = i == _page;
                          return AnimatedContainer(
                            duration: OvMotion.stateChange,
                            curve: OvMotion.stateChangeCurve,
                            margin: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterXs,
                            ),
                            width: active ? 24 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: active
                                  ? ov.primaryContainer
                                  : ov.outlineVariant,
                              borderRadius: BorderRadius.circular(OvRadius.full),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                      SizedBox(
                        width: double.infinity,
                        child: Material(
                          color: ov.primaryContainer,
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          elevation: 0,
                          child: InkWell(
                            onTap: _page < 4
                                ? () => _goToPage(_page + 1)
                                : () => _finishTo('/auth/register'),
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            child: Ink(
                              padding: const EdgeInsets.symmetric(
                                vertical: OvSpacing.gutterMd,
                                horizontal: OvSpacing.gutterXl,
                              ),
                              decoration: BoxDecoration(
                                color: ov.primaryContainer,
                                borderRadius: BorderRadius.circular(OvRadius.full),
                                boxShadow: [
                                  BoxShadow(
                                    color: ov.primaryContainer.withValues(alpha: 0.44),
                                    blurRadius: 32,
                                    spreadRadius: -8,
                                    offset: const Offset(0, 16),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      primaryLabel,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.labelLarge?.copyWith(
                                        color: ov.onPrimary,
                                      ),
                                    ),
                                  ),
                                  if (_page > 0) ...[
                                    const SizedBox(width: OvSpacing.gutterSm),
                                    Icon(
                                      Symbols.arrow_forward,
                                      size: 16,
                                      color: ov.onPrimary,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_page == 4) ...[
                        const SizedBox(height: OvSpacing.gutterLg),
                        InkWell(
                          onTap: () => _finishTo('/auth/login'),
                          borderRadius: BorderRadius.circular(OvRadius.sm),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterSm,
                              vertical: OvSpacing.gutterXs,
                            ),
                            child: Text(
                              isVi
                                  ? 'Đã có tài khoản? Đăng nhập'
                                  : 'Already have an account? Sign in',
                              style: textTheme.labelSmall?.copyWith(
                                color: ov.primary,
                              ),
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
        ),
      ),
    );
  }
}

class _SlideContainer extends StatelessWidget {
  const _SlideContainer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: child),
          ),
        );
      },
    );
  }
}

class _SlideCopy extends StatelessWidget {
  const _SlideCopy({
    required this.title,
    required this.body,
    this.isDisplayTitle = false,
  });

  final String title;
  final String body;
  final bool isDisplayTitle;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: isDisplayTitle
              ? textTheme.displayLarge?.copyWith(color: ov.onSurface)
              : textTheme.headlineLarge?.copyWith(color: ov.onSurface),
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Text(
            body,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: ov.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _SlideWelcome extends StatelessWidget {
  const _SlideWelcome({required this.isVi});

  final bool isVi;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          isVi ? 'Chào mừng đến với' : 'Welcome to',
          textAlign: TextAlign.center,
          style: textTheme.headlineMedium?.copyWith(color: ov.onSurfaceVariant),
        ),
        const SizedBox(height: OvSpacing.gutterXl),
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: ov.primaryContainer,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            boxShadow: [
              BoxShadow(
                color: ov.primaryContainer.withValues(alpha: 0.44),
                blurRadius: 32,
                spreadRadius: -8,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const OpenVaultVaultEmblem(size: 56),
        ),
        const SizedBox(height: OvSpacing.gutterXl),
        _SlideCopy(
          title: l10n.appName,
          body: isVi
              ? 'Kho mật khẩu Zero-Knowledge chuẩn Bitwarden, an toàn và tối giản cho mọi thiết bị.'
              : 'Bitwarden-compatible Zero-Knowledge password vault, secure and minimal across devices.',
          isDisplayTitle: true,
        ),
      ],
    );
  }
}

class _SlideFastLogin extends StatelessWidget {
  const _SlideFastLogin({required this.isVi});

  final bool isVi;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _TrafficDot(color: ov.error.withValues(alpha: 0.6)),
                        const SizedBox(width: OvSpacing.gutterXs),
                        _TrafficDot(color: ov.warning.withValues(alpha: 0.6)),
                        const SizedBox(width: OvSpacing.gutterXs),
                        _TrafficDot(color: ov.success.withValues(alpha: 0.6)),
                      ],
                    ),
                    Text(
                      'github.com',
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterMd,
                    vertical: OvSpacing.gutterSm,
                  ),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.standard),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'alex@openvault.dev',
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(color: ov.onSurface),
                        ),
                      ),
                      Icon(
                        Symbols.check_circle,
                        size: 16,
                        fill: 1.0,
                        color: ov.success,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                Container(
                  padding: const EdgeInsets.all(OvSpacing.gutterMd),
                  decoration: BoxDecoration(
                    color: ov.primaryContainer.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(OvRadius.lg),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: ov.primaryContainer,
                          borderRadius: BorderRadius.circular(OvRadius.standard),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Symbols.bolt,
                          size: 16,
                          fill: 1.0,
                          color: ov.onPrimary,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isVi ? 'Tự động điền' : 'Autofill',
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall?.copyWith(
                                color: ov.primary,
                              ),
                            ),
                            Text(
                              '••••••••••••',
                              overflow: TextOverflow.ellipsis,
                              style: OpenVaultTheme.monoStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Symbols.touch_app,
                        size: 18,
                        color: ov.primary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterXl),
        _SlideCopy(
          title: isVi ? 'Đăng nhập cực nhanh' : 'Effortless Sign-In',
          body: isVi
              ? 'Tạo mật khẩu mạnh tức thì và đăng nhập chỉ với một chạm.'
              : 'Generate strong passwords instantly and sign in with a single tap.',
        ),
      ],
    );
  }
}

class _TrafficDot extends StatelessWidget {
  const _TrafficDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _SlideAccessAnywhere extends StatelessWidget {
  const _SlideAccessAnywhere({required this.isVi});

  final bool isVi;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final devices = [
      (icon: Symbols.smartphone, label: isVi ? 'Di động' : 'Mobile'),
      (icon: Symbols.tablet_mac, label: 'Tablet'),
      (icon: Symbols.web, label: isVi ? 'Trình duyệt' : 'Browser'),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: ov.primaryContainer,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: ov.primaryContainer.withValues(alpha: 0.44),
                        blurRadius: 32,
                        spreadRadius: -8,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Symbols.cloud_sync,
                    size: 28,
                    fill: 1.0,
                    color: ov.onPrimary,
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                Row(
                  children: [
                    for (var i = 0; i < devices.length; i++) ...[
                      if (i > 0) const SizedBox(width: OvSpacing.gutterSm),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(OvSpacing.gutterSm),
                          decoration: BoxDecoration(
                            color: ov.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(OvRadius.md),
                          ),
                          child: Column(
                            children: [
                              Icon(devices[i].icon, size: 18, color: ov.primary),
                              const SizedBox(height: OvSpacing.gutterXs),
                              Text(
                                devices[i].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: ov.onSurface,
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterXl),
        _SlideCopy(
          title: isVi ? 'Truy cập mọi nơi' : 'Access Anywhere',
          body: isVi
              ? 'Tự động đồng bộ mọi tài khoản trên điện thoại, máy tính bảng và trình duyệt.'
              : 'Automatically sync your credentials across phone, tablet, and browser.',
        ),
      ],
    );
  }
}

class _SlideMoreThanPasswords extends StatelessWidget {
  const _SlideMoreThanPasswords({required this.isVi});

  final bool isVi;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final tiles = [
      (
        icon: Symbols.credit_card,
        title: isVi ? 'Thẻ thanh toán' : 'Payment Cards',
        sub: '•••• 4829',
        mono: true,
        accentSub: false,
      ),
      (
        icon: Symbols.badge,
        title: isVi ? 'Danh tính' : 'Identities',
        sub: isVi ? 'CCCD · Hộ chiếu' : 'ID · Passport',
        mono: false,
        accentSub: false,
      ),
      (
        icon: Symbols.verified_user,
        title: isVi ? 'Mã 2FA TOTP' : '2FA TOTP Codes',
        sub: '482 910',
        mono: true,
        accentSub: true,
      ),
      (
        icon: Symbols.passkey,
        title: 'Passkey',
        sub: isVi ? 'Sinh trắc học' : 'Biometrics',
        mono: false,
        accentSub: false,
      ),
    ];

    Widget buildTile(({IconData icon, String title, String sub, bool mono, bool accentSub}) t) {
      return OvLiquidGlassSurface(
        style: OvGlassStyle.surface,
        borderRadius: BorderRadius.circular(OvRadius.lg),
        tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
        padding: const EdgeInsets.all(OvSpacing.gutterMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: ov.secondaryContainer.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(OvRadius.standard),
              ),
              alignment: Alignment.center,
              child: Icon(t.icon, size: 18, color: ov.primary),
            ),
            const SizedBox(height: OvSpacing.gutterXs),
            Text(
              t.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelLarge?.copyWith(color: ov.onSurface),
            ),
            Text(
              t.sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.mono
                  ? OpenVaultTheme.monoStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: t.accentSub ? ov.primary : ov.onSurfaceVariant,
                    )
                  : textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: buildTile(tiles[0])),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(child: buildTile(tiles[1])),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              Row(
                children: [
                  Expanded(child: buildTile(tiles[2])),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(child: buildTile(tiles[3])),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: OvSpacing.gutterXl),
        _SlideCopy(
          title: isVi ? 'Không chỉ là mật khẩu' : 'More Than Passwords',
          body: isVi
              ? 'Lưu trữ an toàn thẻ tín dụng, danh tính, mã 2FA, passkey và ghi chú bảo mật.'
              : 'Safely store payment cards, IDs, 2FA codes, passkeys, and secure notes.',
        ),
      ],
    );
  }
}

class _SlideSecureByDesign extends StatelessWidget {
  const _SlideSecureByDesign({required this.isVi});

  final bool isVi;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
          padding: const EdgeInsets.all(OvSpacing.gutterXl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: ov.primaryContainer,
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                  boxShadow: [
                    BoxShadow(
                      color: ov.primaryContainer.withValues(alpha: 0.44),
                      blurRadius: 32,
                      spreadRadius: -8,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  Symbols.shield_lock,
                  size: 36,
                  fill: 1.0,
                  color: ov.onPrimary,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterMd,
                      vertical: OvSpacing.gutterXs,
                    ),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      'AES-256',
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: ov.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterMd,
                      vertical: OvSpacing.gutterXs,
                    ),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      'Argon2id',
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: ov.success,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: OvSpacing.gutterXl),
        _SlideCopy(
          title: isVi ? 'Bảo mật ngay từ thiết kế' : 'Secure by Design',
          body: isVi
              ? 'Mã hóa Zero-Knowledge đầu cuối AES-256 & Argon2id giữ bí mật luôn an toàn.'
              : 'End-to-end Zero-Knowledge AES-256 & Argon2id encryption keeps your secrets safe.',
        ),
      ],
    );
  }
}
