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
import '../../l10n/l10n_ext.dart';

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
    return normalizedSaved.isNotEmpty
        ? normalizedSaved.first
        : 'punycode-domain';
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
  return logins
      .where((item) {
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
      })
      .toList(growable: false);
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
    final l10n = context.l10n;
    final auth = ref.watch(authStateProvider);
    final vault = ref.watch(vaultStateProvider);
    final normDomain = normalizeAutofillHost(targetDomain ?? '');
    final spoofedFrom =
        (auth.isUnlocked && vault.antiPhishingEnabled && normDomain.isNotEmpty)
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

    return _OvSheetScaffold(
      title: l10n.autofillOpenVaultAutofill2,
      headerExtra: targetLabel.isEmpty
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterMd,
                vertical: OvSpacing.gutterSm,
              ),
              decoration: BoxDecoration(
                color: ov.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(OvRadius.full),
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
                  l10n.autofillAndroidAutofill,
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
      child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _OvIconBadge(icon: Symbols.shield),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.autofillOpenVaultSuggestions,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                            Text(
                              l10n.autofillMatchingItems(matches.length),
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
                          Icon(Symbols.lock, size: 28, color: ov.primary),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            l10n.autofillVaultIsLockedUnlockToViewAutofillSuggestions,
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          FilledButton.icon(
                          style: _ovPrimaryButtonStyle(ov),
                            onPressed: () {
                              final q = normDomain.isNotEmpty
                                  ? '?domain=${Uri.encodeQueryComponent(normDomain)}'
                                  : '';
                              context.push('/autofill/unlock$q');
                            },
                            icon: const Icon(Symbols.fingerprint, size: 18),
                            label: Text(
                              l10n.autofillUnlockToAutofill,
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
                        color: ov.errorContainer,
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      child: Column(
                        children: [
                          Icon(Symbols.gpp_maybe, size: 28, color: ov.error),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Text(
                            l10n.autofillSuspiciousDomainLooksLikeAutofillSuggestions(
                              normDomain,
                              spoofedFrom,
                            ),
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.error,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          FilledButton.icon(
                          style: _ovPrimaryButtonStyle(ov),
                            onPressed: () => context.push(
                              '/autofill/phishing?suspicious=${Uri.encodeQueryComponent(normDomain)}&saved=${Uri.encodeQueryComponent(spoofedFrom)}',
                            ),
                            icon: const Icon(Symbols.shield, size: 18),
                            label: Text(
                              l10n.autofillViewWarning,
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
                            l10n.autofillNoSavedLoginsMatchThisAppOrDomain,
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
                        style: _ovSecondaryButtonStyle(ov),
                        onPressed: () => context.go('/items'),
                        icon: const Icon(Symbols.open_in_new, size: 18),
                        label: Text(
                          l10n.autofillOpenOpenVault,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      final genBtn = FilledButton.icon(
                        style: _ovSecondaryButtonStyle(ov),
                        onPressed: () => context.push('/generator'),
                        icon: const Icon(Symbols.password, size: 18),
                        label: Text(
                          l10n.autofillNewPassword,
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
    );
  }
}

class _AutofillMatchTile extends StatelessWidget {
  const _AutofillMatchTile({required this.item, required this.onTap});

  final VaultItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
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
                      item.subtitleL10n(l10n),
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
                      color: ov.secondaryContainer,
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
              Icon(Symbols.arrow_forward, size: 18, color: ov.onSurfaceVariant),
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
    final l10n = context.l10n;
    final auth = ref.read(authStateProvider);
    if (!auth.biometricEnabled) {
      setState(() {
        _error = l10n.autofillBiometricUnlockIsNotEnabledInSettings;
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final reason = l10n.autofillAuthenticateToAutofillFromOpenVault;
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
        _error = l10n.autofillBiometricAuthenticationFailed;
      });
      return;
    }

    final ok = await ref
        .read(authStateProvider.notifier)
        .unlockWithBiometrics();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      setState(() {
        _error = l10n.autofillUnableToUnlockVault;
      });
      return;
    }
    _finishUnlock();
  }

  Future<void> _unlockWithPassword() async {
    if (_busy) return;
    final l10n = context.l10n;
    final pw = _pwCtrl.text;
    if (pw.isEmpty) {
      setState(() {
        _error = l10n.settingsPleaseEnterYourMasterPassword;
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
        _error =
            ref.read(authStateProvider).lastError ??
            (l10n.autofillIncorrectMasterPassword);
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
    final l10n = context.l10n;
    final auth = ref.watch(authStateProvider);
    final domain = widget.targetDomain?.trim() ?? '';

    return _OvSheetScaffold(
      title: l10n.autofillQuickUnlock,
      child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _OvIconBadge(icon: Symbols.shield),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.autofillOpenVaultAutofill,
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
                          Icon(Symbols.public, size: 16, color: ov.primary),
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
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: ov.surfaceContainerLow,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: ov.primary,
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
                                size: 32,
                                color: ov.onPrimary,
                              ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Text(
                    l10n.autofillUnlockToAutofill,
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: OvSpacing.gutterXs),
                  Text(
                    domain.isNotEmpty
                        ? (l10n
                              .autofillTouchTheFingerprintSensorToUnlockAndFill(
                                domain,
                              ))
                        : (l10n
                              .autofillTouchTheFingerprintSensorForQuickUnlock),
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
                        color: ov.errorContainer,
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
                      label: l10n.autofillOpenVaultMasterPassword,
                      controller: _pwCtrl,
                      icon: Symbols.lock,
                      obscureText: true,
                      enabled: !_busy,
                      onSubmitted: (_) => _unlockWithPassword(),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    FilledButton.icon(
                          style: _ovPrimaryButtonStyle(ov),
                      onPressed: _busy ? null : _unlockWithPassword,
                      icon: const Icon(Symbols.lock, size: 18),
                      label: Text(l10n.autofillUnlockFill),
                    ),
                  ],
                  const SizedBox(height: OvSpacing.gutterMd),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final scale = MediaQuery.textScalerOf(context).scale(1);
                      final stacked = constraints.maxWidth < 300 || scale > 1.3;
                      final cancelBtn = OutlinedButton(
                        style: _ovSecondaryButtonStyle(ov),
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).maybePop(false),
                        child: Text(l10n.vaultCancel),
                      );
                      final toggleBtn = TextButton.icon(
                        style: _ovSecondaryButtonStyle(ov),
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _showMasterPassword = !_showMasterPassword;
                                _error = null;
                              }),
                        icon: const Icon(Symbols.password, size: 18),
                        label: Text(
                          _showMasterPassword
                              ? (l10n.autofillHidePassword2)
                              : (l10n.autofillUseMasterPassword),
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
    final l10n = context.l10n;
    final domain = _domainCtrl.text.trim();
    final username = _userCtrl.text.trim();
    final password = _pwCtrl.text;

    if (domain.isEmpty || password.isEmpty) {
      setState(() {
        _error = l10n.autofillPleaseEnterBothDomainAndPassword;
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
    final l10n = context.l10n;
    final vault = ref.watch(vaultStateProvider);
    final folders = vault.folders;
    final isDuplicate =
        findExistingLoginForSave(
          activeItems: vault.activeItems,
          domain: _domainCtrl.text,
          username: _userCtrl.text,
        ) !=
        null;

    return _OvSheetScaffold(
      title: l10n.autofillSaveNewPassword,
      child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _OvIconBadge(icon: Symbols.shield),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.autofillSaveToOpenVault2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                            Text(
                              l10n.autofillEndToEndEncryptedBeforeSync,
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
                                ? (l10n.autofillUpdate)
                                : (l10n.autofillNewItem),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: ov.primary,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.settingsClose,
                        onPressed: () => Navigator.of(context).maybePop(false),
                        icon: const Icon(Symbols.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  _OvFlatField(
                    label: l10n.autofillSiteApp,
                    controller: _domainCtrl,
                    icon: Symbols.public,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  _OvFlatField(
                    label: l10n.autofillUsername,
                    controller: _userCtrl,
                    icon: Symbols.person,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  _OvFlatField(
                    label: l10n.autofillPassword,
                    controller: _pwCtrl,
                    icon: Symbols.password,
                    obscureText: _obscurePw,
                    trailing: IconButton(
                      tooltip: _obscurePw
                          ? (l10n.autofillShowPassword)
                          : (l10n.autofillHidePassword),
                      onPressed: () => setState(() => _obscurePw = !_obscurePw),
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
                      l10n.autofillFolder,
                      style: textTheme.labelSmall?.copyWith(color: ov.primary),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterXs),
                  Wrap(
                    spacing: OvSpacing.gutterSm,
                    runSpacing: OvSpacing.gutterSm,
                    children: [
                      _OvSelectPill(
                        icon: Symbols.folder_off,
                        label: l10n.autofillNoFolder,
                        selected: _selectedFolderId == null,
                        onTap: () => setState(() => _selectedFolderId = null),
                      ),
                      for (final f in folders)
                        _OvSelectPill(
                          icon: Symbols.folder,
                          label: f.name,
                          selected: _selectedFolderId == f.id,
                          onTap: () => setState(() => _selectedFolderId = f.id),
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
                          style: _ovPrimaryButtonStyle(ov),
                    onPressed: _saveToVault,
                    icon: const Icon(Symbols.check_circle, size: 18),
                    label: Text(
                      isDuplicate
                          ? (l10n.autofillUpdateInOpenVault)
                          : (l10n.autofillSaveToOpenVault),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final scale = MediaQuery.textScalerOf(context).scale(1);
                      final stacked = constraints.maxWidth < 300 || scale > 1.3;
                      final notNowBtn = OutlinedButton(
                        style: _ovSecondaryButtonStyle(ov),
                        onPressed: () => Navigator.of(context).maybePop(false),
                        child: Text(
                          l10n.autofillNotNow,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      final neverBtn = TextButton(
                        style: _ovSecondaryButtonStyle(ov),
                        onPressed: _neverSave,
                        child: Text(
                          l10n.autofillNeverSave,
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

  Future<void> _openCredentialSettings() async {
    final l10n = context.l10n;
    final opened = await NativeAndroidBridge.openCredentialProviderSettings();
    if (!mounted) return;
    if (!opened) {
      setState(() {
        _statusMessage = l10n.autofillSystemCredentialManagerSettingsCouldNotBe;
      });
    } else {
      setState(() => _statusMessage = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final isUnlocked = ref.watch(authStateProvider.select((a) => a.isUnlocked));
    final passkeyItems = isUnlocked
        ? ref
              .watch(vaultStateProvider)
              .activeItems
              .where((i) => i.hasPasskey)
              .toList(growable: false)
        : const <VaultItem>[];

    return _OvSheetScaffold(
      title: l10n.settingsPasskeyProvider,
      child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _OvIconBadge(icon: Symbols.key),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.autofillSignInWithPasskey,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall,
                            ),
                            Text(
                              l10n.autofillPasskeyNotYetAvailableTitle,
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
                  Container(
                    padding: const EdgeInsets.all(OvSpacing.gutterMd),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(OvRadius.md),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Symbols.info, size: 20, color: ov.primary),
                        const SizedBox(width: OvSpacing.gutterMd),
                        Expanded(
                          child: Text(
                            l10n.autofillPasskeyNotYetAvailableBody,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Container(
                    padding: const EdgeInsets.all(OvSpacing.gutterXs),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Row(
                    children: [
                      Expanded(
                        child: _PasskeyTabPill(
                          label: l10n.autofillSavedPasskeys,
                          selected: _tabIndex == 0,
                          onTap: () => setState(() => _tabIndex = 0),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Expanded(
                        child: _PasskeyTabPill(
                          label: l10n.autofillSystemSetup,
                          selected: _tabIndex == 1,
                          onTap: () => setState(() => _tabIndex = 1),
                        ),
                      ),
                    ],
                    ),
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
                            Icon(Symbols.lock, size: 28, color: ov.primary),
                            const SizedBox(height: OvSpacing.gutterSm),
                            Text(
                              l10n.autofillVaultIsLockedUnlockToViewSavedPasskeys,
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterMd),
                            FilledButton.icon(
                          style: _ovPrimaryButtonStyle(ov),
                              onPressed: () => context.push('/autofill/unlock'),
                              icon: const Icon(Symbols.fingerprint, size: 18),
                              label: Text(
                                l10n.autofillUnlockVault,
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
                              l10n.autofillNoSavedPasskeysInYourVaultYet,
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
                              BrandAvatar(
                                title: passkeyItems[i].name,
                                customIconBase64: passkeyItems[i].ovIcon,
                                domain: passkeyItems[i].primaryDomain,
                                size: 40,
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
                                          passkeyItems[i].subtitleL10n(l10n),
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
                          Text(
                            l10n.settingsAutofillSetup,
                            style: textTheme.titleSmall,
                          ),
                          const SizedBox(height: OvSpacing.gutterXs),
                          Text(
                            l10n.settingsOpenVaultAutofillsUsernamesPasswordsAnd2FA,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          _OvSetupStep(
                            number: 1,
                            label: l10n.autofillSetupStep1,
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          _OvSetupStep(
                            number: 2,
                            label: l10n.autofillSetupStep2,
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          _OvSetupStep(
                            number: 3,
                            label: l10n.autofillSetupStep3,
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
                          style: _ovPrimaryButtonStyle(ov),
                    onPressed: () => _openCredentialSettings(),
                    icon: const Icon(Symbols.settings, size: 18),
                    label: Text(
                      l10n.autofillOpenCredentialManagerSettings,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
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
      borderRadius: BorderRadius.circular(OvRadius.full),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterSm,
          vertical: OvSpacing.gutterSm,
        ),
        decoration: BoxDecoration(
          color: selected ? ov.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(OvRadius.full),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: selected ? ov.onPrimary : ov.onSurfaceVariant),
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
    final l10n = context.l10n;
    final suspicious = widget.suspiciousDomain?.trim() ?? '';
    final saved = widget.savedDomain?.trim() ?? '';

    return _OvSheetScaffold(
      title: l10n.autofillSecurityWarning,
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
                      child: Icon(Symbols.gpp_maybe, size: 32, color: ov.error),
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Text(
                    l10n.autofillSecurityWarning,
                    textAlign: TextAlign.center,
                    style: textTheme.labelLarge?.copyWith(color: ov.error),
                  ),
                  const SizedBox(height: OvSpacing.gutterXs),
                  Text(
                    l10n.autofillSuspiciousDomainAutofillBlocked,
                    textAlign: TextAlign.center,
                    style: textTheme.titleLarge,
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  Text(
                    _blocked
                        ? (l10n
                              .autofillOpenVaultHasBlockedPasswordAndPasskeyAutofill)
                        : (l10n.autofillTheCurrentPageLooksLikeALookalikeAnd),
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  Container(
                    padding: const EdgeInsets.all(OvSpacing.gutterSm),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                    ),
                    child: Column(
                      children: [
                  _DomainComparisonCard(
                    icon: Symbols.warning,
                    iconColor: ov.error,
                    label: l10n.autofillCurrentPage,
                    domain: suspicious.isNotEmpty
                        ? suspicious
                        : (l10n.autofillUnverifiedDomain),
                    badge: l10n.autofillSuspicious,
                    badgeBg: ov.errorContainer,
                    badgeFg: ov.error,
                  ),
                  Divider(
                    height: OvSpacing.gutterMd,
                    color: ov.surfaceContainerHigh,
                  ),
                  _DomainComparisonCard(
                    icon: Symbols.verified_user,
                    iconColor: ov.success,
                    label: l10n.autofillSavedDomain,
                    domain: saved.isNotEmpty
                        ? saved
                        : (l10n.autofillSavedDomainNotIdentified),
                    badge: saved.isNotEmpty
                        ? (l10n.autofillTrusted)
                        : (l10n.autofillUnverified),
                    badgeBg: saved.isNotEmpty
                        ? ov.accentSoft
                        : ov.surfaceContainerHigh,
                    badgeFg: saved.isNotEmpty
                        ? ov.success
                        : ov.onSurfaceVariant,
                  ),
                      ],
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterLg),
                  FilledButton.icon(
                          style: _ovPrimaryButtonStyle(ov),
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
                          ? (l10n.autofillAutofillBlocked)
                          : (l10n.autofillCloseStaySafe),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  OutlinedButton(
                    style: _ovSecondaryButtonStyle(ov),
                    onPressed: () => context.go('/items'),
                    child: Text(
                      l10n.autofillOpenVaultToInspect,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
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
        color: Colors.transparent,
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

/// Flat primary button (Stitch royal-blue pill, no gradient, no border).
ButtonStyle _ovPrimaryButtonStyle(OpenVaultThemeTokens ov) {
  return FilledButton.styleFrom(
    backgroundColor: ov.primary,
    foregroundColor: ov.onPrimary,
    elevation: 0,
    minimumSize: const Size(0, 52),
    padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
    shape: const StadiumBorder(),
  );
}

/// Flat secondary button (Stitch surface-container-low pill, no border).
ButtonStyle _ovSecondaryButtonStyle(OpenVaultThemeTokens ov) {
  return FilledButton.styleFrom(
    backgroundColor: ov.surfaceContainerLow,
    foregroundColor: ov.onSurface,
    elevation: 0,
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
    shape: const StadiumBorder(),
    side: BorderSide.none,
  );
}

/// Stitch circular royal-blue icon badge, flat (no gradient orb).
class _OvIconBadge extends StatelessWidget {
  const _OvIconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(color: ov.primary, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(icon, size: 22, color: ov.onPrimary),
    );
  }
}

/// Numbered setup step (Stitch 010 settings autofill & passkeys).
class _OvSetupStep extends StatelessWidget {
  const _OvSetupStep({required this.number, required this.label});

  final int number;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: ov.secondaryContainer,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            '$number',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: ov.primary),
          ),
        ),
        const SizedBox(width: OvSpacing.gutterMd),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ),
      ],
    );
  }
}

/// Page shell for Stitch 125-129 overlays: flat background, overlay header,
/// and a white sheet flush to the screen edges and bottom (top radius only,
/// drag handle). The sheet scrolls when its content is taller than the
/// remaining space and otherwise hugs the bottom edge.
class _OvSheetScaffold extends StatelessWidget {
  const _OvSheetScaffold({
    required this.title,
    required this.child,
    this.headerExtra,
  });

  final String title;
  final Widget child;
  final Widget? headerExtra;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Scaffold(
      backgroundColor: ov.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterMd,
                OvSpacing.pageMargin,
                OvSpacing.gutterMd,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _OvOverlayHeader(title: title),
                  if (headerExtra != null) ...[
                    const SizedBox(height: OvSpacing.gutterMd),
                    headerExtra!,
                  ],
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [_OvFlushSheet(child: child)],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// White flat sheet flush to the left, right and bottom edges.
class _OvFlushSheet extends StatelessWidget {
  const _OvFlushSheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(OvRadius.xl),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterSm,
        OvSpacing.pageMargin,
        OvSpacing.gutterLg + bottomInset,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: ov.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(OvRadius.full),
              ),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterLg),
          child,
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
          color: ov.surfaceContainerLowest,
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
            color: ov.surfaceContainerLow,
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
              ?trailing,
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
                    color: selected ? ov.onPrimary : ov.onSurfaceVariant,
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
