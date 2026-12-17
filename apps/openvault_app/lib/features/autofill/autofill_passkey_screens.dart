import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/platform/native_android_bridge.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/liquid_glass_surface.dart';

/// Normalizes a raw URL or host string to lowercase host without scheme, path, port, or `www.`.
String normalizeAutofillHost(String raw) {
  var value = raw.trim().toLowerCase();
  if (value.isEmpty || value.startsWith('androidapp://')) return '';
  value = value
      .replaceFirst(RegExp(r'^https?://'), '')
      .split('/')
      .first
      .split(':')
      .first
      .replaceFirst(RegExp(r'^www\.'), '');
  return value;
}

int _levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  var cur = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    cur[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = math.min(
        math.min(cur[j - 1] + 1, prev[j] + 1),
        prev[j - 1] + cost,
      );
    }
    final tmp = prev;
    prev = cur;
    cur = tmp;
  }
  return prev[b.length];
}

/// Detects lookalike/phishing domains against saved vault domains (mirrors `SmartAutofillClassifier`).
String? detectLookalikeDomain(
  String currentDomain,
  Iterable<String> savedDomains,
) {
  final current = normalizeAutofillHost(currentDomain);
  if (current.isEmpty) return null;

  final normalizedSaved = savedDomains
      .map(normalizeAutofillHost)
      .where((d) => d.isNotEmpty)
      .toSet()
      .toList(growable: false);
  if (normalizedSaved.any((s) => current == s || current.endsWith('.$s'))) {
    return null;
  }

  if (current.startsWith('xn--')) {
    return normalizedSaved.isNotEmpty ? normalizedSaved.first : 'punycode-domain';
  }

  for (final saved in normalizedSaved) {
    if (current.startsWith('$saved.')) {
      return saved;
    }
    final savedBrand = saved.split('.').first;
    final parts = current.split('.');
    final curRegistrable = parts.length >= 2
        ? parts.sublist(parts.length - 2).join('.')
        : current;
    if (savedBrand.length >= 4 && curRegistrable != saved) {
      if (current.startsWith('$savedBrand.') ||
          current.contains('-$savedBrand.')) {
        return saved;
      }
    }
    if ((current.length - saved.length).abs() <= 1 &&
        _levenshtein(current, saved) == 1) {
      return saved;
    }
  }
  return null;
}

/// Strict zero-leak credential matching for Android Autofill.
/// Empty target fails closed; package matches exact `androidapp://<pkg>`;
/// domain matches normalized host or subdomain only when `item.allowSubdomain == true`.
List<VaultItem> matchAutofillLogins({
  required List<VaultItem> activeItems,
  String? targetDomain,
  String? targetPackage,
}) {
  final domain = normalizeAutofillHost(targetDomain ?? '');
  final pkg = targetPackage?.trim().toLowerCase() ?? '';
  if (domain.isEmpty && pkg.isEmpty) {
    return const [];
  }

  final logins = activeItems.where((i) => i.kind == VaultItemKind.login);
  return logins.where((item) {
    for (final rawUri in item.uris) {
      final trimmedUri = rawUri.trim().toLowerCase();
      if (pkg.isNotEmpty && trimmedUri == 'androidapp://$pkg') {
        return true;
      }
      if (domain.isNotEmpty) {
        final host = normalizeAutofillHost(rawUri);
        if (host.isEmpty) continue;
        if (host == domain) {
          return true;
        }
        if (item.allowSubdomain && domain.endsWith('.$host')) {
          return true;
        }
      }
    }
    return false;
  }).toList(growable: false);
}

VaultItem? findExistingLoginForSave({
  required List<VaultItem> activeItems,
  required String domain,
  required String username,
}) {
  final normDomain = normalizeAutofillHost(domain);
  final normUser = username.trim().toLowerCase();
  if (normDomain.isEmpty) return null;
  for (final item in activeItems) {
    if (item.kind != VaultItemKind.login) continue;
    final itemUser = (item.username ?? '').trim().toLowerCase();
    if (itemUser != normUser) continue;
    final matchesDomain = item.uris.any(
      (u) => normalizeAutofillHost(u) == normDomain,
    );
    if (matchesDomain) return item;
  }
  return null;
}

void _syncNativeSafetyState(VaultState vault) {
  NativeAndroidBridge.syncAutofillSnapshot(
    entries: vault.activeItems
        .where((i) => i.kind == VaultItemKind.login)
        .map(
          (i) => {
            'title': i.name,
            'domain': i.primaryDomain ?? '',
            'username': i.username ?? '',
            'password': i.password ?? '',
          },
        )
        .toList(growable: false),
    antiPhishingEnabled: vault.antiPhishingEnabled,
    neverSaveDomains: vault.neverSaveDomains,
  );
}

// ---------------------------------------------------------------------------
// Screen 1 — Android · Tự Động Điền Trên Ứng Dụng (Autofill Picker)
// ---------------------------------------------------------------------------

class AutofillPickerScreen extends ConsumerWidget {
  const AutofillPickerScreen({
    super.key,
    this.targetDomain,
    this.targetPackage,
    this.onSelectItem,
  });

  final String? targetDomain;
  final String? targetPackage;
  final ValueChanged<VaultItem>? onSelectItem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final auth = ref.watch(authStateProvider);
    final vault = ref.watch(vaultStateProvider);
    final normDomain = normalizeAutofillHost(targetDomain ?? '');
    final spoofedFrom = (auth.isUnlocked &&
            vault.antiPhishingEnabled &&
            normDomain.isNotEmpty)
        ? detectLookalikeDomain(
            normDomain,
            vault.activeItems
                .where((i) => i.kind == VaultItemKind.login)
                .expand((i) => i.uris),
          )
        : null;
    final matches = (!auth.isUnlocked || spoofedFrom != null)
        ? const <VaultItem>[]
        : matchAutofillLogins(
            activeItems: vault.activeItems,
            targetDomain: targetDomain,
            targetPackage: targetPackage,
          );
    final targetLabel = (targetDomain?.trim().isNotEmpty ?? false)
        ? targetDomain!.trim()
        : (targetPackage?.trim() ?? '');

    return Scaffold(
      backgroundColor: ov.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            _OvOverlayHeader(title: isVi ? 'Tự động điền OpenVault' : 'OpenVault Autofill'),
            const SizedBox(height: OvSpacing.gutterLg),
            if (targetLabel.isNotEmpty) ...[
              OvLiquidGlassSurface(
                style: OvGlassStyle.pill,
                showBorder: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterMd,
                  vertical: OvSpacing.gutterSm,
                ),
                child: Row(
                  children: [
                    Icon(Symbols.lock, size: 16, color: ov.success),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Text(
                        targetLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelMedium?.copyWith(
                          color: ov.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Flexible(
                      flex: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterSm,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: ov.accentSoft,
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                        child: Text(
                          isVi ? 'Tự động điền Android' : 'Android Autofill',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterLg),
            ],
            OvLiquidGlassSurface(
              style: OvGlassStyle.sheet,
              showBorder: false,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ov.accentSoft,
                          borderRadius: BorderRadius.circular(OvRadius.standard),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Symbols.shield,
                          size: 20,
                          color: ov.primary,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isVi
                                  ? 'Gợi ý từ OpenVault'
                                  : 'OpenVault Suggestions',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                            Text(
                              isVi
                                  ? '${matches.length} mục khớp'
                                  : '${matches.length} matching items',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  if (!auth.isUnlocked)
                    Container(
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Symbols.lock,
                            size: 28,
                            color: ov.primary,
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            isVi
                                ? 'Kho đang khóa — hãy mở khóa để xem gợi ý tự động điền.'
                                : 'Vault is locked — unlock to view autofill suggestions.',
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          FilledButton.icon(
                            onPressed: () {
                              final q = normDomain.isNotEmpty
                                  ? '?domain=${Uri.encodeQueryComponent(normDomain)}'
                                  : '';
                              context.push('/autofill/unlock$q');
                            },
                            icon: const Icon(Symbols.fingerprint, size: 18),
                            label: Text(
                              isVi
                                  ? 'Mở khóa để tự động điền'
                                  : 'Unlock to Autofill',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (spoofedFrom != null)
                    Container(
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      decoration: BoxDecoration(
                        color: ov.errorContainer.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Symbols.gpp_maybe,
                            size: 28,
                            color: ov.error,
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            isVi
                                ? 'Tên miền lạ ($normDomain) gần giống $spoofedFrom — đã chặn gợi ý tự động điền.'
                                : 'Suspicious domain ($normDomain) looks like $spoofedFrom — autofill suggestions blocked.',
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.error,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          FilledButton.icon(
                            onPressed: () => context.push(
                              '/autofill/phishing?suspicious=${Uri.encodeQueryComponent(normDomain)}&saved=${Uri.encodeQueryComponent(spoofedFrom)}',
                            ),
                            icon: const Icon(Symbols.shield, size: 18),
                            label: Text(
                              isVi ? 'Xem cảnh báo bảo mật' : 'View Warning',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (matches.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Symbols.key_off,
                            size: 28,
                            color: ov.onSurfaceVariant,
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            isVi
                                ? 'Chưa có thông tin đăng nhập khớp với trang này.'
                                : 'No saved logins match this app or domain yet.',
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    for (var i = 0; i < matches.length; i++) ...[
                      if (i > 0) const SizedBox(height: OvSpacing.gutterSm),
                      _AutofillMatchTile(
                        item: matches[i],
                        isVi: isVi,
                        onTap: () {
                          if (onSelectItem != null) {
                            onSelectItem!(matches[i]);
                          } else {
                            Navigator.of(context).maybePop(matches[i]);
                          }
                        },
                      ),
                    ],
                  const SizedBox(height: OvSpacing.gutterLg),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final scale = MediaQuery.textScalerOf(context).scale(1);
                      final stacked = constraints.maxWidth < 300 || scale > 1.3;
                      final openVaultBtn = OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(side: BorderSide.none),
                        onPressed: () => context.go('/items'),
                        icon: const Icon(Symbols.open_in_new, size: 18),
                        label: Text(
                          isVi ? 'Mở kho OpenVault' : 'Open OpenVault',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      final genBtn = FilledButton.tonalIcon(
                        onPressed: () => context.push('/generator'),
                        icon: const Icon(Symbols.password, size: 18),
                        label: Text(
                          isVi ? 'Tạo mật khẩu mới' : 'New Password',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      if (stacked) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            openVaultBtn,
                            const SizedBox(height: OvSpacing.gutterSm),
                            genBtn,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: openVaultBtn),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Expanded(child: genBtn),
                        ],
                      );
                    },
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

class _AutofillMatchTile extends StatelessWidget {
  const _AutofillMatchTile({
    required this.item,
    required this.isVi,
    required this.onTap,
  });

  final VaultItem item;
  final bool isVi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: ov.surfaceContainerLow,
      borderRadius: BorderRadius.circular(OvRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OvRadius.md),
        child: Padding(
          padding: const EdgeInsets.all(OvSpacing.gutterMd),
          child: Row(
            children: [
              BrandAvatar(
                title: item.name,
                customIconBase64: item.ovIcon,
                domain: item.primaryDomain,
                size: 40,
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle(isVi),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.hasTotp || item.hasPasskey) ...[
                const SizedBox(width: OvSpacing.gutterSm),
                Flexible(
                  flex: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterSm,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: ov.secondaryContainer.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      item.hasPasskey ? 'Passkey' : '2FA',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(color: ov.primary),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: OvSpacing.gutterXs),
              Icon(
                Symbols.arrow_forward,
                size: 18,
                color: ov.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 2 — Android · Mở Khóa Nhanh Tự Động Điền (Quick Unlock)
// ---------------------------------------------------------------------------

class AutofillQuickUnlockScreen extends ConsumerStatefulWidget {
  const AutofillQuickUnlockScreen({
    super.key,
    this.targetDomain,
    this.biometricAuthenticator,
    this.onUnlocked,
  });

  final String? targetDomain;
  final Future<bool> Function(String reason)? biometricAuthenticator;
  final VoidCallback? onUnlocked;

  @override
  ConsumerState<AutofillQuickUnlockScreen> createState() =>
      _AutofillQuickUnlockScreenState();
}

class _AutofillQuickUnlockScreenState
    extends ConsumerState<AutofillQuickUnlockScreen> {
  final _pwCtrl = TextEditingController();
  bool _showMasterPassword = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _unlockWithBiometric() async {
    if (_busy) return;
    final isVi = ref.read(appLocaleProvider).languageCode == 'vi';
    final auth = ref.read(authStateProvider);
    if (!auth.biometricEnabled) {
      setState(() {
        _error = isVi
            ? 'Mở khóa sinh trắc học chưa được bật trong Cài đặt.'
            : 'Biometric unlock is not enabled in Settings.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final reason = isVi
        ? 'Xác thực để tự động điền từ OpenVault'
        : 'Authenticate to autofill from OpenVault';
    bool passed = false;
    try {
      if (widget.biometricAuthenticator != null) {
        passed = await widget.biometricAuthenticator!(reason);
      } else {
        final localAuth = LocalAuthentication();
        final supported = await localAuth.isDeviceSupported();
        if (supported) {
          passed = await localAuth.authenticate(localizedReason: reason);
        }
      }
    } catch (_) {
      passed = false;
    }

    if (!mounted) return;
    if (!passed) {
      setState(() {
        _busy = false;
        _error = isVi
            ? 'Xác thực sinh trắc học không thành công.'
            : 'Biometric authentication failed.';
      });
      return;
    }

    final ok = await ref.read(authStateProvider.notifier).unlockWithBiometrics();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      setState(() {
        _error = isVi
            ? 'Không thể mở khóa kho.'
            : 'Unable to unlock vault.';
      });
      return;
    }
    _finishUnlock();
  }

  Future<void> _unlockWithPassword() async {
    if (_busy) return;
    final isVi = ref.read(appLocaleProvider).languageCode == 'vi';
    final pw = _pwCtrl.text;
    if (pw.isEmpty) {
      setState(() {
        _error = isVi
            ? 'Vui lòng nhập Mật khẩu chính.'
            : 'Please enter your Master Password.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(authStateProvider.notifier)
        .unlockWithMasterPassword(pw);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      setState(() {
        _error = ref.read(authStateProvider).lastError ??
            (isVi
                ? 'Mật khẩu chính không chính xác.'
                : 'Incorrect Master Password.');
      });
      return;
    }
    _finishUnlock();
  }

  void _finishUnlock() {
    if (widget.onUnlocked != null) {
      widget.onUnlocked!();
    } else {
      Navigator.of(context).maybePop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final auth = ref.watch(authStateProvider);
    final domain = widget.targetDomain?.trim() ?? '';

    return Scaffold(
      backgroundColor: ov.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            _OvOverlayHeader(title: isVi ? 'Mở khóa nhanh' : 'Quick Unlock'),
            const SizedBox(height: OvSpacing.gutterLg),
            OvLiquidGlassSurface(
              style: OvGlassStyle.sheet,
              showBorder: false,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              padding: const EdgeInsets.all(OvSpacing.gutterXl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: ov.accentSoft,
                          borderRadius: BorderRadius.circular(OvRadius.standard),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Symbols.shield,
                          size: 22,
                          color: ov.primary,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isVi
                                  ? 'OpenVault · Tự động điền'
                                  : 'OpenVault · Autofill',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                            if (auth.email.isNotEmpty)
                              Text(
                                auth.email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (domain.isNotEmpty) ...[
                    const SizedBox(height: OvSpacing.gutterMd),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterMd,
                        vertical: OvSpacing.gutterSm,
                      ),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Symbols.public,
                            size: 16,
                            color: ov.primary,
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Expanded(
                            child: Text(
                              domain,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: OvSpacing.gutterXl),
                  Center(
                    child: InkWell(
                      onTap: _busy ? null : _unlockWithBiometric,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: ov.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: _busy
                            ? SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: ov.onPrimary,
                                ),
                              )
                            : Icon(
                                Symbols.fingerprint,
                                size: 36,
                                color: ov.onPrimary,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Text(
                    isVi
                        ? 'Mở khóa để tự động điền'
                        : 'Unlock to Autofill',
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: OvSpacing.gutterXs),
                  Text(
                    domain.isNotEmpty
                        ? (isVi
                            ? 'Chạm cảm biến vân tay để mở khóa và điền vào $domain.'
                            : 'Touch the fingerprint sensor to unlock and fill into $domain.')
                        : (isVi
                            ? 'Chạm cảm biến vân tay để mở khóa nhanh.'
                            : 'Touch the fingerprint sensor for quick unlock.'),
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: OvSpacing.gutterMd),
                    Container(
                      padding: const EdgeInsets.all(OvSpacing.gutterMd),
                      decoration: BoxDecoration(
                        color: ov.errorContainer.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      child: Text(
                        _error!,
                        style: textTheme.bodySmall?.copyWith(color: ov.error),
                      ),
                    ),
                  ],
                  if (_showMasterPassword) ...[
                    const SizedBox(height: OvSpacing.gutterLg),
                    _OvFlatField(
                      label: isVi
                          ? 'Mật khẩu chính OpenVault'
                          : 'OpenVault Master Password',
                      controller: _pwCtrl,
                      icon: Symbols.lock,
                      obscureText: true,
                      enabled: !_busy,
                      onSubmitted: (_) => _unlockWithPassword(),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    FilledButton.icon(
                      onPressed: _busy ? null : _unlockWithPassword,
                      icon: const Icon(Symbols.lock, size: 18),
                      label: Text(
                        isVi ? 'Mở khóa & Điền ngay' : 'Unlock & Fill',
                      ),
                    ),
                  ],
                  const SizedBox(height: OvSpacing.gutterMd),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final scale = MediaQuery.textScalerOf(context).scale(1);
                      final stacked = constraints.maxWidth < 300 || scale > 1.3;
                      final cancelBtn = OutlinedButton(
                        style: OutlinedButton.styleFrom(side: BorderSide.none),
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).maybePop(false),
                        child: Text(isVi ? 'Hủy' : 'Cancel'),
                      );
                      final toggleBtn = TextButton.icon(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _showMasterPassword = !_showMasterPassword;
                                  _error = null;
                                }),
                        icon: const Icon(Symbols.password, size: 18),
                        label: Text(
                          _showMasterPassword
                              ? (isVi ? 'Ẩn mật khẩu chính' : 'Hide password')
                              : (isVi
                                  ? 'Dùng Mật khẩu chính'
                                  : 'Use Master Password'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      if (stacked) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            toggleBtn,
                            const SizedBox(height: OvSpacing.gutterXs),
                            cancelBtn,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          cancelBtn,
                          const SizedBox(width: OvSpacing.gutterSm),
                          Expanded(child: toggleBtn),
                        ],
                      );
                    },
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

// ---------------------------------------------------------------------------
// Screen 3 — Android · Lưu Mật Khẩu Mới (Save New Password)
// ---------------------------------------------------------------------------

class AutofillSavePasswordScreen extends ConsumerStatefulWidget {
  const AutofillSavePasswordScreen({
    super.key,
    this.initialDomain,
    this.initialUsername,
    this.initialPassword,
    this.onSaved,
  });

  final String? initialDomain;
  final String? initialUsername;
  final String? initialPassword;
  final ValueChanged<VaultItem>? onSaved;

  @override
  ConsumerState<AutofillSavePasswordScreen> createState() =>
      _AutofillSavePasswordScreenState();
}

class _AutofillSavePasswordScreenState
    extends ConsumerState<AutofillSavePasswordScreen> {
  late final TextEditingController _domainCtrl;
  late final TextEditingController _userCtrl;
  late final TextEditingController _pwCtrl;
  bool _obscurePw = true;
  String? _selectedFolderId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _domainCtrl = TextEditingController(text: widget.initialDomain ?? '');
    _userCtrl = TextEditingController(text: widget.initialUsername ?? '');
    _pwCtrl = TextEditingController(text: widget.initialPassword ?? '');
    if (_domainCtrl.text.isEmpty &&
        _userCtrl.text.isEmpty &&
        _pwCtrl.text.isEmpty) {
      _loadPendingSave();
    }
  }

  Future<void> _loadPendingSave() async {
    final pending = await NativeAndroidBridge.consumePendingAutofillSave();
    if (!mounted || pending == null) return;
    setState(() {
      if (_domainCtrl.text.isEmpty) {
        _domainCtrl.text = pending['domain'] ?? '';
      }
      if (_userCtrl.text.isEmpty) {
        _userCtrl.text = pending['username'] ?? '';
      }
      if (_pwCtrl.text.isEmpty) {
        _pwCtrl.text = pending['password'] ?? '';
      }
    });
  }

  @override
  void dispose() {
    _domainCtrl.dispose();
    _userCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveToVault() async {
    final isVi = ref.read(appLocaleProvider).languageCode == 'vi';
    final domain = _domainCtrl.text.trim();
    final username = _userCtrl.text.trim();
    final password = _pwCtrl.text;

    if (domain.isEmpty || password.isEmpty) {
      setState(() {
        _error = isVi
            ? 'Vui lòng nhập tên miền và mật khẩu.'
            : 'Please enter both domain and password.';
      });
      return;
    }

    final cleanHost = normalizeAutofillHost(domain);
    final displayHost = cleanHost.isNotEmpty ? cleanHost : domain;
    final vaultState = ref.read(vaultStateProvider);
    final existing = findExistingLoginForSave(
      activeItems: vaultState.activeItems,
      domain: domain,
      username: username,
    );
    final item = existing != null
        ? existing.copyWith(
            folderId: _selectedFolderId ?? existing.folderId,
            password: password,
          )
        : VaultItem(
            id: '',
            kind: VaultItemKind.login,
            name: displayHost,
            folderId: _selectedFolderId,
            username: username.isNotEmpty ? username : null,
            password: password,
            uris: [domain.contains('://') ? domain : 'https://$displayHost'],
          );
    final saved = await ref
        .read(vaultStateProvider.notifier)
        .syncUpsertItem(item);
    if (!mounted) return;
    if (saved == null) {
      setState(() {
        _error = ref.read(vaultStateProvider).syncStatus;
      });
      return;
    }

    _syncNativeSafetyState(ref.read(vaultStateProvider));

    if (widget.onSaved != null) {
      widget.onSaved!(saved);
    } else {
      Navigator.of(context).maybePop(true);
    }
  }

  void _neverSave() {
    final domain = _domainCtrl.text.trim();
    if (domain.isNotEmpty) {
      ref.read(vaultStateProvider.notifier).addNeverSaveDomain(domain);
      _syncNativeSafetyState(ref.read(vaultStateProvider));
    }
    Navigator.of(context).maybePop(false);
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final folders = vault.folders;
    final isDuplicate = findExistingLoginForSave(
          activeItems: vault.activeItems,
          domain: _domainCtrl.text,
          username: _userCtrl.text,
        ) !=
        null;

    return Scaffold(
      backgroundColor: ov.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            _OvOverlayHeader(title: isVi ? 'Lưu mật khẩu mới' : 'Save New Password'),
            const SizedBox(height: OvSpacing.gutterLg),
            OvLiquidGlassSurface(
              style: OvGlassStyle.sheet,
              showBorder: false,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ov.accentSoft,
                          borderRadius: BorderRadius.circular(OvRadius.standard),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Symbols.shield,
                          size: 20,
                          color: ov.primary,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isVi
                                  ? 'Lưu vào OpenVault?'
                                  : 'Save to OpenVault?',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                            Text(
                              isVi
                                  ? 'Mã hóa đầu cuối trước khi đồng bộ'
                                  : 'End-to-end encrypted before sync',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Flexible(
                        flex: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterSm,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: ov.accentSoft,
                            borderRadius: BorderRadius.circular(OvRadius.full),
                          ),
                          child: Text(
                            isDuplicate
                                ? (isVi ? 'Cập nhật' : 'Update')
                                : (isVi ? 'Mục mới' : 'New item'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: ov.primary,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: isVi ? 'Đóng' : 'Close',
                        onPressed: () => Navigator.of(context).maybePop(false),
                        icon: const Icon(Symbols.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  _OvFlatField(
                    label: isVi ? 'Trang web / Ứng dụng' : 'Site / App',
                    controller: _domainCtrl,
                    icon: Symbols.public,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  _OvFlatField(
                    label: isVi ? 'Tài khoản' : 'Username',
                    controller: _userCtrl,
                    icon: Symbols.person,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  _OvFlatField(
                    label: isVi ? 'Mật khẩu' : 'Password',
                    controller: _pwCtrl,
                    icon: Symbols.password,
                    obscureText: _obscurePw,
                    trailing: IconButton(
                      tooltip: _obscurePw
                          ? (isVi ? 'Hiện mật khẩu' : 'Show password')
                          : (isVi ? 'Ẩn mật khẩu' : 'Hide password'),
                      onPressed: () =>
                          setState(() => _obscurePw = !_obscurePw),
                      icon: Icon(
                        _obscurePw
                            ? Symbols.visibility
                            : Symbols.visibility_off,
                      ),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      isVi ? 'Thư mục lưu trữ' : 'Folder',
                      style: textTheme.labelSmall
                          ?.copyWith(color: ov.primary),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterXs),
                  Wrap(
                    spacing: OvSpacing.gutterSm,
                    runSpacing: OvSpacing.gutterSm,
                    children: [
                      _OvSelectPill(
                        icon: Symbols.folder_off,
                        label: isVi ? 'Không có thư mục' : 'No folder',
                        selected: _selectedFolderId == null,
                        onTap: () =>
                            setState(() => _selectedFolderId = null),
                      ),
                      for (final f in folders)
                        _OvSelectPill(
                          icon: Symbols.folder,
                          label: f.name,
                          selected: _selectedFolderId == f.id,
                          onTap: () =>
                              setState(() => _selectedFolderId = f.id),
                        ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: OvSpacing.gutterSm),
                    Text(
                      _error!,
                      style: textTheme.bodySmall?.copyWith(color: ov.error),
                    ),
                  ],
                  const SizedBox(height: OvSpacing.gutterLg),
                  FilledButton.icon(
                    onPressed: _saveToVault,
                    icon: const Icon(Symbols.check_circle, size: 18),
                    label: Text(
                      isDuplicate
                          ? (isVi
                              ? 'Cập nhật trong OpenVault'
                              : 'Update in OpenVault')
                          : (isVi ? 'Lưu vào OpenVault' : 'Save to OpenVault'),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final scale = MediaQuery.textScalerOf(context).scale(1);
                      final stacked = constraints.maxWidth < 300 || scale > 1.3;
                      final notNowBtn = OutlinedButton(
                        style: OutlinedButton.styleFrom(side: BorderSide.none),
                        onPressed: () => Navigator.of(context).maybePop(false),
                        child: Text(
                          isVi ? 'Không phải lúc này' : 'Not now',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      final neverBtn = TextButton(
                        onPressed: _neverSave,
                        child: Text(
                          isVi ? 'Không bao giờ lưu' : 'Never save',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      if (stacked) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            notNowBtn,
                            const SizedBox(height: OvSpacing.gutterXs),
                            neverBtn,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: notNowBtn),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Expanded(child: neverBtn),
                        ],
                      );
                    },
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

// ---------------------------------------------------------------------------
// Screen 4 — Android · Credential Manager Passkey (OS-drawn boundary)
// ---------------------------------------------------------------------------

class PasskeyProviderEntryScreen extends ConsumerStatefulWidget {
  const PasskeyProviderEntryScreen({super.key});

  @override
  ConsumerState<PasskeyProviderEntryScreen> createState() =>
      _PasskeyProviderEntryScreenState();
}

class _PasskeyProviderEntryScreenState
    extends ConsumerState<PasskeyProviderEntryScreen> {
  int _tabIndex = 0;
  String? _statusMessage;

  Future<void> _openCredentialSettings(bool isVi) async {
    final opened = await NativeAndroidBridge.openCredentialProviderSettings();
    if (!mounted) return;
    if (!opened) {
      setState(() {
        _statusMessage = isVi
            ? 'Không thể mở Trình quản lý thông tin xác thực hệ thống trên thiết bị này. Vào Cài đặt Android → Mật khẩu, khóa truy cập & tài khoản để chọn OpenVault.'
            : 'System Credential Manager settings could not be opened on this device. Open Android Settings → Passwords, passkeys & accounts to select OpenVault.';
      });
    } else {
      setState(() => _statusMessage = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final isUnlocked = ref.watch(
      authStateProvider.select((a) => a.isUnlocked),
    );
    final passkeyItems = isUnlocked
        ? ref
            .watch(vaultStateProvider)
            .activeItems
            .where((i) => i.hasPasskey)
            .toList(growable: false)
        : const <VaultItem>[];

    return Scaffold(
      backgroundColor: ov.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            _OvOverlayHeader(title: isVi ? 'Trình cung cấp Passkey' : 'Passkey Provider'),
            const SizedBox(height: OvSpacing.gutterLg),
            OvLiquidGlassSurface(
              style: OvGlassStyle.sheet,
              showBorder: false,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: ov.accentSoft,
                          borderRadius: BorderRadius.circular(OvRadius.standard),
                        ),
                        alignment: Alignment.center,
                        child: Icon(Symbols.key, size: 22, color: ov.primary),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isVi
                                  ? 'Đăng nhập bằng Passkey'
                                  : 'Sign in with Passkey',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                            Text(
                              isVi
                                  ? 'OpenVault · Trình cung cấp Android 14+'
                                  : 'OpenVault · Android 14+ Provider',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Row(
                    children: [
                      Expanded(
                        child: _PasskeyTabPill(
                          label: isVi ? 'Passkey đã lưu' : 'Saved Passkeys',
                          selected: _tabIndex == 0,
                          onTap: () => setState(() => _tabIndex = 0),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Expanded(
                        child: _PasskeyTabPill(
                          label: isVi ? 'Cài đặt hệ thống' : 'System Setup',
                          selected: _tabIndex == 1,
                          onTap: () => setState(() => _tabIndex = 1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  if (_tabIndex == 0) ...[
                    if (!isUnlocked)
                      Container(
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        decoration: BoxDecoration(
                          color: ov.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(OvRadius.md),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Symbols.lock,
                              size: 28,
                              color: ov.primary,
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              isVi
                                  ? 'Kho đang khóa — mở khóa để xem Passkey đã lưu.'
                                  : 'Vault is locked — unlock to view saved passkeys.',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterMd),
                            FilledButton.icon(
                              onPressed: () => context.push('/autofill/unlock'),
                              icon: const Icon(Symbols.fingerprint, size: 18),
                              label: Text(
                                isVi ? 'Mở khóa để xem Passkey' : 'Unlock Vault',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (passkeyItems.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        decoration: BoxDecoration(
                          color: ov.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(OvRadius.md),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Symbols.passkey,
                              size: 28,
                              color: ov.onSurfaceVariant,
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              isVi
                                  ? 'Chưa có Passkey nào trong kho.'
                                  : 'No saved passkeys in your vault yet.',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      for (var i = 0; i < passkeyItems.length; i++) ...[
                        if (i > 0) const SizedBox(height: OvSpacing.gutterSm),
                        Container(
                          padding: const EdgeInsets.all(OvSpacing.gutterMd),
                          decoration: BoxDecoration(
                            color: ov.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(OvRadius.md),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Symbols.verified_user,
                                size: 20,
                                color: ov.primary,
                              ),
                              const SizedBox(width: OvSpacing.gutterMd),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      passkeyItems[i].name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.titleSmall,
                                    ),
                                    Text(
                                      passkeyItems[i].primaryDomain ??
                                          passkeyItems[i].subtitle(isVi),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: ov.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Symbols.passkey,
                                size: 18,
                                color: ov.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ],
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(OvSpacing.gutterMd),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Symbols.shield,
                                size: 18,
                                color: ov.primary,
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: Text(
                                  isVi
                                      ? 'Bảo vệ khóa trong OpenVault'
                                      : 'Key protection in OpenVault',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterXs),
                          Text(
                            isVi
                                ? 'Hộp thoại xác thực Passkey do hệ điều hành Android Credential Manager vẽ. Khóa riêng tư được lưu mã hóa đầu cuối trong OpenVault.'
                                : 'Passkey prompts are rendered by Android Credential Manager. Private keys stay end-to-end encrypted inside OpenVault.',
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_statusMessage != null) ...[
                    const SizedBox(height: OvSpacing.gutterMd),
                    Container(
                      padding: const EdgeInsets.all(OvSpacing.gutterMd),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      child: Text(
                        _statusMessage!,
                        style: textTheme.bodySmall?.copyWith(
                          color: ov.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: OvSpacing.gutterLg),
                  FilledButton.icon(
                    onPressed: () => _openCredentialSettings(isVi),
                    icon: const Icon(Symbols.settings, size: 18),
                    label: Text(
                      isVi
                          ? 'Mở Cài đặt Credential Manager'
                          : 'Open Credential Manager Settings',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
}

class _PasskeyTabPill extends StatelessWidget {
  const _PasskeyTabPill({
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OvRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterSm,
          vertical: OvSpacing.gutterSm,
        ),
        decoration: BoxDecoration(
          color: selected ? ov.primaryContainer : ov.surfaceContainerLow,
          borderRadius: BorderRadius.circular(OvRadius.md),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: selected ? ov.onPrimary : ov.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 5 — Android · Cảnh Báo Tên Miền Lạ (Anti-Phishing Warning)
// ---------------------------------------------------------------------------

class AntiPhishingWarningScreen extends ConsumerStatefulWidget {
  const AntiPhishingWarningScreen({
    super.key,
    this.suspiciousDomain,
    this.savedDomain,
  });

  final String? suspiciousDomain;
  final String? savedDomain;

  @override
  ConsumerState<AntiPhishingWarningScreen> createState() =>
      _AntiPhishingWarningScreenState();
}

class _AntiPhishingWarningScreenState
    extends ConsumerState<AntiPhishingWarningScreen> {
  bool _blocked = false;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final suspicious = widget.suspiciousDomain?.trim() ?? '';
    final saved = widget.savedDomain?.trim() ?? '';

    return Scaffold(
      backgroundColor: ov.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            _OvOverlayHeader(title: isVi ? 'Cảnh báo bảo mật' : 'Security Warning'),
            const SizedBox(height: OvSpacing.gutterLg),
            OvLiquidGlassSurface(
              style: OvGlassStyle.sheet,
              showBorder: false,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              padding: const EdgeInsets.all(OvSpacing.gutterXl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: ov.errorContainer,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Symbols.gpp_maybe,
                        size: 32,
                        color: ov.error,
                      ),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Text(
                    isVi ? 'Cảnh báo bảo mật' : 'Security Warning',
                    textAlign: TextAlign.center,
                    style: textTheme.labelLarge?.copyWith(color: ov.error),
                  ),
                  const SizedBox(height: OvSpacing.gutterXs),
                  Text(
                    isVi
                        ? 'Tên miền lạ — Ngăn tự động điền'
                        : 'Suspicious Domain — Autofill Blocked',
                    textAlign: TextAlign.center,
                    style: textTheme.titleLarge,
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  Text(
                    _blocked
                        ? (isVi
                            ? 'OpenVault đã khóa điền mật khẩu và Passkey trên trang này.'
                            : 'OpenVault has blocked password and passkey autofill on this page.')
                        : (isVi
                            ? 'Trang đang mở có dấu hiệu giả mạo và không khớp với tên miền đã lưu trong OpenVault.'
                            : 'The current page looks like a lookalike and does not match your saved domain in OpenVault.'),
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  _DomainComparisonCard(
                    icon: Symbols.warning,
                    iconColor: ov.error,
                    label: isVi ? 'Trang đang mở' : 'Current page',
                    domain: suspicious.isNotEmpty
                        ? suspicious
                        : (isVi
                            ? 'Tên miền không xác định'
                            : 'Unverified domain'),
                    badge: isVi ? 'Đáng ngờ' : 'Suspicious',
                    badgeBg: ov.errorContainer,
                    badgeFg: ov.error,
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  _DomainComparisonCard(
                    icon: Symbols.verified_user,
                    iconColor: ov.success,
                    label: isVi ? 'Tên miền đã lưu' : 'Saved domain',
                    domain: saved.isNotEmpty
                        ? saved
                        : (isVi
                            ? 'Chưa xác định tên miền đã lưu'
                            : 'Saved domain not identified'),
                    badge: saved.isNotEmpty
                        ? (isVi ? 'An toàn' : 'Trusted')
                        : (isVi ? 'Chưa xác minh' : 'Unverified'),
                    badgeBg:
                        saved.isNotEmpty ? ov.accentSoft : ov.surfaceContainerHigh,
                    badgeFg:
                        saved.isNotEmpty ? ov.success : ov.onSurfaceVariant,
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  FilledButton.icon(
                    onPressed: () {
                      if (suspicious.isNotEmpty) {
                        ref
                            .read(vaultStateProvider.notifier)
                            .addNeverSaveDomain(suspicious);
                        _syncNativeSafetyState(ref.read(vaultStateProvider));
                      }
                      setState(() => _blocked = true);
                      Navigator.of(context).maybePop(true);
                    },
                    icon: const Icon(Symbols.shield, size: 18),
                    label: Text(
                      _blocked
                          ? (isVi
                              ? 'Đã chặn tự động điền'
                              : 'Autofill Blocked')
                          : (isVi
                              ? 'Đóng & Giữ an toàn'
                              : 'Close & Stay Safe'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(side: BorderSide.none),
                    onPressed: () => context.go('/items'),
                    child: Text(
                      isVi
                          ? 'Mở kho để tự kiểm tra'
                          : 'Open Vault to Inspect',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
}

class _DomainComparisonCard extends StatelessWidget {
  const _DomainComparisonCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.domain,
    required this.badge,
    required this.badgeBg,
    required this.badgeFg,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String domain;
  final String badge;
  final Color badgeBg;
  final Color badgeFg;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      decoration: BoxDecoration(
        color: ov.surfaceContainerLow,
        borderRadius: BorderRadius.circular(OvRadius.md),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                ),
                Text(
                  domain,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: OvSpacing.gutterSm),
          Flexible(
            flex: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterSm,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(OvRadius.full),
              ),
              child: Text(
                badge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(color: badgeFg),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Overlay header replacing stock AppBar (Stitch 125–129 are sheets/overlays).
class _OvOverlayHeader extends StatelessWidget {
  const _OvOverlayHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Row(
      children: [
        Material(
          color: ov.surfaceContainerLowest.withValues(alpha: 0.90),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => Navigator.of(context).maybePop(),
            child: const SizedBox(
              width: 40,
              height: 40,
              child: Icon(Symbols.arrow_back, size: 20),
            ),
          ),
        ),
        const SizedBox(width: OvSpacing.gutterMd),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
      ],
    );
  }
}

/// Stitch field pattern: label above, matte rounded container, flat input.
class _OvFlatField extends StatelessWidget {
  const _OvFlatField({
    required this.label,
    required this.controller,
    required this.icon,
    this.obscureText = false,
    this.enabled = true,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final bool obscureText;
  final bool enabled;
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
            color: ov.surfaceContainerLow.withValues(alpha: 0.72),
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
                  enabled: enabled,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ],
    );
  }
}

class _OvSelectPill extends StatelessWidget {
  const _OvSelectPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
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
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? ov.onPrimary : ov.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color:
                            selected ? ov.onPrimary : ov.onSurfaceVariant,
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
