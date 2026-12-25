import '../../core/widgets/ov_animations.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/platform/native_android_bridge.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../l10n/l10n_ext.dart';
import '../../core/widgets/ov_icon.dart';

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

/// Native-app autofill target: a package with no web host. These
/// always go through the account picker after unlock (never silent
/// single-match fill); web targets carry a domain instead.
bool isNativeAutofillTarget({String? targetDomain, String? targetPackage}) =>
    normalizeAutofillHost(targetDomain ?? '').isEmpty &&
    (targetPackage?.trim().isNotEmpty ?? false);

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
/// domain matches normalized host, or a subdomain when the global
/// Settings → Bảo mật toggle is on (default on).
List<VaultItem> matchAutofillLogins({
  required List<VaultItem> activeItems,
  String? targetDomain,
  String? targetPackage,
  bool allowSubdomain = true,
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
            if (allowSubdomain && domain.endsWith('.$host')) {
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

void _syncNativeSafetyState(WidgetRef ref) {
  // Must go through the repository snapshot builder: a hand-rolled
  // map here previously overwrote the native snapshot with entries
  // missing id/domains/packages/passkeys, silently breaking
  // Credential Manager matching after any save/phishing action.
  ref.read(vaultStateProvider.notifier).syncAutofillSnapshot();
}

/// Ends a system-launched autofill/credential flow: hand control
/// back to the calling app first, then reset navigation to a normal
/// screen (the Flutter engine stays cached while the external
/// activity finishes). Resetting first flashed the Home screen in
/// the calling task before the Credential Manager selector
/// reappeared after fingerprint unlock.
Future<void> _finishExternalFlow(
  BuildContext context,
  WidgetRef ref, {
  required bool success,
}) async {
  final unlocked = ref.read(authStateProvider).isUnlocked;
  final route = unlocked
      ? startTabRoute(ref.read(appSettingsProvider).startTab)
      : '/auth/unlock';
  await NativeAndroidBridge.finishExternalAuth(success: success);
  // Let the external activity actually finish before resetting
  // navigation: going Home immediately rendered one Home frame in
  // the finishing activity (the Home flash behind the Credential
  // Manager selector). The cached engine keeps this state alive,
  // so the delayed reset still lands before the next app open.
  await Future<void>.delayed(const Duration(milliseconds: 450));
  if (context.mounted) context.go(route);
}

// ---------------------------------------------------------------------------
// Screen 1 — Android · Tự Động Điền Trên Ứng Dụng (Autofill Picker)
// ---------------------------------------------------------------------------

class AutofillPickerScreen extends ConsumerStatefulWidget {
  const AutofillPickerScreen({
    super.key,
    this.targetDomain,
    this.targetPackage,
    this.onSelectItem,
    this.authToken,
  });

  final String? targetDomain;
  final String? targetPackage;
  final ValueChanged<VaultItem>? onSelectItem;

  /// Set when Android launched this picker as a dataset-authentication
  /// activity: selecting an item fills it directly in the calling app
  /// (EXTRA_AUTHENTICATION_RESULT) instead of just popping.
  final String? authToken;

  @override
  ConsumerState<AutofillPickerScreen> createState() =>
      _AutofillPickerScreenState();
}

class _AutofillPickerScreenState extends ConsumerState<AutofillPickerScreen> {
  String _query = '';
  bool _selecting = false;

  // Build cache: lookalike detection (Levenshtein over every saved
  // URI), matching and sorting the whole vault ran on every build
  // (each search keystroke, each parent rebuild), which made the
  // picker feel sluggish with 150+ logins. Recompute only when the
  // inputs actually change.
  (int, String, bool, String, String?, bool)? _cacheKey;
  String? _cachedSpoofedFrom;
  List<VaultItem> _cachedMatches = const [];
  List<VaultItem> _cachedAllLogins = const [];

  Future<void> _selectItem(VaultItem item, {required bool isMatch}) async {
    if (_selecting) return;
    final onSelectItem = widget.onSelectItem;
    if (onSelectItem != null) {
      onSelectItem(item);
      return;
    }
    _selecting = true;
    try {
      var selected = item;
      Future<VaultItem?>? linkFuture;
      if (!isMatch) {
        final pkg = widget.targetPackage?.trim().toLowerCase() ?? '';
        final domain = normalizeAutofillHost(widget.targetDomain ?? '');
        final uri = domain.isNotEmpty
            ? 'https://$domain'
            : (pkg.isNotEmpty ? 'androidapp://$pkg' : '');
        if (uri.isNotEmpty &&
            !item.uris.any((u) => u.trim().toLowerCase() == uri)) {
          // Linking is best-effort and must not sit on the fill
          // critical path: awaiting the server round-trip here
          // made tapping an account hang for seconds before the
          // field filled (and a slow/failed save looked like a
          // broken picker). Start it now, fill first below; the
          // cached engine keeps Dart alive after the auth activity
          // finishes, so the link still lands. Native explicit-id
          // fill does not require the link to exist yet.
          final linked = ref
              .read(vaultStateProvider.notifier)
              .saveItemOptimistic(item.copyWith(uris: [...item.uris, uri]));
          linkFuture = Future<VaultItem?>.value(linked);
        }
      }
      final token = widget.authToken;
      if (token != null && token.isNotEmpty) {
        final filled = await NativeAndroidBridge.completeAutofillAuth(
          token: token,
          itemId: selected.id,
        );
        if (!mounted) return;
        if (filled) {
          if (linkFuture != null) unawaited(linkFuture);
          context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
          return;
        }
        // One retry after the link save + snapshot refresh land:
        // the first attempt can race the snapshot sync that
        // follows unlock/link, and native then has no entry yet.
        if (linkFuture != null) {
          final saved = await linkFuture;
          if (!mounted) return;
          if (saved != null) selected = saved;
          await ref
              .read(vaultStateProvider.notifier)
              .syncAutofillSnapshotAndWait();
          if (!mounted) return;
          final retried = await NativeAndroidBridge.completeAutofillAuth(
            token: token,
            itemId: selected.id,
          );
          if (!mounted) return;
          if (retried) {
            context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
            return;
          }
        }
        // Native could not build the fill dataset (stale request,
        // account has nothing for this field, vault locked). Stay
        // in the picker and say so instead of popping silently,
        // which dropped the authentication result with no fill
        // and no explanation.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.autofillFillFailed)),
        );
        return;
      }
      if (linkFuture != null) {
        final saved = await linkFuture;
        if (saved != null) selected = saved;
      }
      if (mounted) Navigator.of(context).maybePop(selected);
    } finally {
      _selecting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetDomain = widget.targetDomain;
    final targetPackage = widget.targetPackage;
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final auth = ref.watch(authStateProvider);
    final vault = ref.watch(vaultStateProvider);
    final normDomain = normalizeAutofillHost(targetDomain ?? '');
    final cacheKey = (
      identityHashCode(vault.items),
      _query,
      auth.isUnlocked,
      normDomain,
      targetPackage,
      vault.antiPhishingEnabled,
    );
    if (_cacheKey != cacheKey) {
      _cacheKey = cacheKey;
      final activeItems = vault.activeItems;
      _cachedSpoofedFrom =
          (auth.isUnlocked &&
              vault.antiPhishingEnabled &&
              normDomain.isNotEmpty)
          ? detectLookalikeDomain(
              normDomain,
              activeItems
                  .where((i) => i.kind == VaultItemKind.login)
                  .expand((i) => i.uris),
            )
          : null;
      _cachedMatches = (!auth.isUnlocked || _cachedSpoofedFrom != null)
          ? const <VaultItem>[]
          : matchAutofillLogins(
              activeItems: activeItems,
              targetDomain: targetDomain,
              targetPackage: targetPackage,
              allowSubdomain: ref
                  .read(appSettingsProvider)
                  .allowSubdomainAutofill,
            );
      // Top section: every login in the vault, searchable and
      // selectable even when it does not match this app/domain yet.
      // Bottom section: only matched suggestions. Selecting a
      // non-matched login links this exact app/domain to it
      // (explicit user choice), then fills immediately.
      _cachedAllLogins = (!auth.isUnlocked || _cachedSpoofedFrom != null)
          ? const <VaultItem>[]
          : (activeItems
                .where((i) => i.kind == VaultItemKind.login)
                .where((i) {
                  final q = _query.trim().toLowerCase();
                  if (q.isEmpty) return true;
                  return i.name.toLowerCase().contains(q) ||
                      (i.username ?? '').toLowerCase().contains(q) ||
                      i.uris.any((u) => u.toLowerCase().contains(q));
                })
                .toList(growable: false)
              ..sort(
                (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              ));
    }
    final spoofedFrom = _cachedSpoofedFrom;
    final matches = _cachedMatches;
    final matchIds = matches.map((i) => i.id).toSet();
    final allLogins = _cachedAllLogins;
    final targetLabel = (targetDomain?.trim().isNotEmpty ?? false)
        ? targetDomain!.trim()
        : (targetPackage?.trim() ?? '');

    return _OvSheetScaffold(
      // Full-screen Activity (not an overlay on the calling app): the
      // sheet fills the space under the header so the match list sits
      // directly below the domain pill instead of being bottom-anchored
      // under a giant blank area that reads as an empty list.
      fullScreen: true,
      // Short title only: "Tự động điền OpenVault" clipped on the
      // narrow cover screen (Bùi, 2026-12-18).
      title: l10n.settingsAutofillTitle,
      headerExtra: targetLabel.isEmpty
          ? null
          // Stitch 125 URL bar: h-10 pill, surface-container-low, lock+host.
          : Container(
              height: 40,
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterMd,
              ),
              decoration: BoxDecoration(
                color: ov.surfaceContainerLow,
                borderRadius: BorderRadius.circular(OvRadius.full),
              ),
              child: Row(
                children: [
                  OvIcon(Symbols.lock, size: 18, color: ov.success),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(
                    child: Text(
                      targetLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // TOP: full selectable login list with search.
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.pageMargin,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.totpAllAccounts,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(color: ov.primary),
                  ),
                ),
                Text(
                  l10n.searchCountAccounts(allLogins.length),
                  maxLines: 1,
                  style: textTheme.bodySmall?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          if (auth.isUnlocked && spoofedFrom == null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.pageMargin,
              ),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                textAlignVertical: TextAlignVertical.center,
                style: textTheme.bodyMedium?.copyWith(color: ov.onSurface),
                decoration: InputDecoration(
                  hintText: l10n.searchPlaceholder,
                  hintStyle: textTheme.bodyMedium?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                  prefixIcon: OvIcon(
                    Symbols.search,
                    size: 20,
                    color: ov.onSurfaceVariant,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  filled: true,
                  fillColor: ov.surfaceContainerLow,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    borderSide: BorderSide.none,
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(height: OvSpacing.gutterSm),
          ],
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.pageMargin,
              ),
              child: !auth.isUnlocked
                  ? _PickerNotice(
                      icon: Symbols.lock,
                      text: l10n
                          .autofillVaultIsLockedUnlockToViewAutofillSuggestions,
                      actionLabel: l10n.autofillUnlockToAutofill,
                      actionIcon: Symbols.fingerprint,
                      onAction: () {
                        final q = Uri(
                          queryParameters: {
                            'origin': 'internal',
                            if (normDomain.isNotEmpty) 'domain': normDomain,
                            if ((targetPackage ?? '').isNotEmpty)
                              'package': targetPackage!,
                          },
                        ).query;
                        context.push('/autofill/auth?$q');
                      },
                    )
                  : spoofedFrom != null
                  ? _PickerNotice(
                      icon: Symbols.gpp_maybe,
                      text: l10n
                          .autofillSuspiciousDomainLooksLikeAutofillSuggestions(
                            normDomain,
                            spoofedFrom,
                          ),
                      isError: true,
                      actionLabel: l10n.autofillViewWarning,
                      actionIcon: Symbols.shield,
                      onAction: () => context.push(
                        '/autofill/phishing?suspicious=${Uri.encodeQueryComponent(normDomain)}&saved=${Uri.encodeQueryComponent(spoofedFrom)}',
                      ),
                    )
                  : allLogins.isEmpty
                  ? _PickerNotice(
                      icon: Symbols.key_off,
                      text: l10n.homeNoLoginAccountsYet,
                    )
                  : ListView.separated(
                      itemCount: allLogins.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: OvSpacing.gutterSm),
                      itemBuilder: (context, i) {
                        final item = allLogins[i];
                        return _AutofillMatchTile(
                          item: item,
                          onTap: () => _selectItem(
                            item,
                            isMatch: matchIds.contains(item.id),
                          ),
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          // BOTTOM: matched suggestions grouped in a flat white
          // sheet flush to the left, right and bottom edges, so the
          // section reads clearly separate from the full list above.
          // No border, shadow or gradient (design rules).
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(OvRadius.xl),
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              OvSpacing.pageMargin,
              OvSpacing.gutterMd,
              OvSpacing.pageMargin,
              OvSpacing.gutterMd + MediaQuery.viewPaddingOf(context).bottom,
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
                const SizedBox(height: OvSpacing.gutterMd),
                Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: ov.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: OvIcon(
                        Symbols.shield,
                        size: 13,
                        color: ov.onPrimary,
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterXs),
                    Expanded(
                      child: Text(
                        l10n.autofillOpenVaultSuggestions,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: ov.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Text(
                      l10n.autofillMatchingItems(matches.length),
                      maxLines: 1,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                if (matches.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(OvSpacing.gutterMd),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(OvRadius.md),
                    ),
                    child: Text(
                      (normDomain.isEmpty &&
                              (targetPackage?.trim().isNotEmpty ?? false))
                          ? l10n.autofillNoMatchForApp(targetPackage!.trim())
                          : l10n.autofillNoSavedLoginsMatchThisAppOrDomain,
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 168),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: matches.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: OvSpacing.gutterSm),
                      itemBuilder: (context, i) => _AutofillMatchTile(
                        item: matches[i],
                        // All suggestions sit on the flat tinted surface so
                        // the section reads separately from the plain list.
                        highlighted: true,
                        onTap: () => _selectItem(matches[i], isMatch: true),
                      ),
                    ),
                  ),
                const SizedBox(height: OvSpacing.gutterSm),
                // Stitch 125 footer: plain text links, open-vault left
                // (primary), create-password right (variant). No pills.
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterXs,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final openVaultBtn = TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: ov.primary,
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: textTheme.labelSmall,
                        ),
                        onPressed: () => context.go('/items'),
                        icon: const OvIcon(Symbols.open_in_new, size: 16),
                        label: Text(
                          l10n.autofillOpenOpenVault,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      final createBtn = TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: ov.onSurfaceVariant,
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: textTheme.bodySmall,
                        ),
                        onPressed: () => context.push('/generator'),
                        child: Text(
                          l10n.autofillNewPassword,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      // Both actions always share one row (Bùi, 2026-12-18):
                      // open-vault left, create-password right, each half
                      // truncates its own label instead of stacking.
                      return Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: openVaultBtn,
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: createBtn,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerNotice extends StatelessWidget {
  const _PickerNotice({
    required this.icon,
    required this.text,
    this.isError = false,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final bool isError;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(OvSpacing.gutterLg),
        decoration: BoxDecoration(
          color: isError ? ov.errorContainer : ov.surfaceContainerLow,
          borderRadius: BorderRadius.circular(OvRadius.md),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OvIcon(icon, size: 28, color: isError ? ov.error : ov.primary),
            const SizedBox(height: OvSpacing.gutterSm),
            Text(
              text,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: isError ? ov.error : ov.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: OvSpacing.gutterMd),
              FilledButton.icon(
                style: _ovPrimaryButtonStyle(ov),
                onPressed: onAction,
                icon: OvIcon(actionIcon ?? Symbols.arrow_forward, size: 18),
                label: Text(
                  actionLabel!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AutofillMatchTile extends StatelessWidget {
  const _AutofillMatchTile({
    required this.item,
    required this.onTap,
    this.highlighted = false,
  });

  final VaultItem item;
  final VoidCallback onTap;

  /// Stitch 125: first option sits on surface-container-low, rest on white.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: highlighted ? ov.surfaceContainerLow : Colors.transparent,
      borderRadius: BorderRadius.circular(OvRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OvRadius.lg),
        child: Padding(
          padding: const EdgeInsets.all(OvSpacing.gutterSm),
          child: Row(
            children: [
              BrandAvatar(
                title: item.name,
                customIconBase64: item.ovIcon,
                domain: item.primaryDomain,
                size: 36,
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelLarge,
                    ),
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
                      color: ov.secondaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      item.hasPasskey ? 'Passkey' : '2FA',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: ov.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: OvSpacing.gutterXs),
              OvIcon(Symbols.arrow_forward, size: 20, color: ov.primary),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 2 — System-auth gate (replaces the old quick-unlock page)
// ---------------------------------------------------------------------------

/// No intermediate page to tap through: entering this route fires the
/// Android system biometric prompt immediately (one prompt only —
/// [AuthNotifier.unlockWithBiometrics] owns it, with device-PIN
/// fallback on warm lock). The master-password form below is only a
/// fallback for when biometric unlock is unavailable, not enrolled,
/// or cancelled. On success the flow continues by [origin]:
/// native-app autofill opens the account picker; web autofill may
/// fill a single exact match directly,
/// credential returns to Credential Manager, save persists the
/// pending password the system dialog already confirmed.
class AutofillUnlockGateScreen extends ConsumerStatefulWidget {
  const AutofillUnlockGateScreen({
    super.key,
    this.targetDomain,
    this.targetPackage,
    this.origin = 'internal',
    this.authToken,
    this.external = false,
    this.biometricUnlocker,
    this.onUnlocked,
  });

  final String? targetDomain;
  final String? targetPackage;

  /// internal | autofill | credential | save
  final String origin;
  final String? authToken;

  /// True when Android launched us: finish MainActivity on completion
  /// so the user lands back in the calling app.
  final bool external;

  /// Test seam replacing the real biometric unlock.
  final Future<bool> Function()? biometricUnlocker;
  final VoidCallback? onUnlocked;

  @override
  ConsumerState<AutofillUnlockGateScreen> createState() =>
      _AutofillUnlockGateScreenState();
}

class _AutofillUnlockGateScreenState
    extends ConsumerState<AutofillUnlockGateScreen> {
  final _pwCtrl = TextEditingController();
  bool _busy = true;
  bool _showPassword = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    await ref.read(authStateProvider.notifier).prefsReady;
    if (!mounted) return;
    final auth = ref.read(authStateProvider);
    if (auth.isUnlocked) {
      await _afterUnlock();
      return;
    }
    if (auth.biometricEnabled || widget.biometricUnlocker != null) {
      await _tryBiometric();
    } else {
      setState(() {
        _busy = false;
        _showPassword = true;
        _error = context.l10n.autofillBiometricUnlockIsNotEnabledInSettings;
      });
    }
  }

  Future<void> _tryBiometric() async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    bool ok = false;
    try {
      ok = widget.biometricUnlocker != null
          ? await widget.biometricUnlocker!()
          : await ref.read(authStateProvider.notifier).unlockWithBiometrics();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      await _afterUnlock();
      return;
    }
    setState(() {
      _busy = false;
      _showPassword = true;
      _error =
          ref.read(authStateProvider).lastError ??
          context.l10n.autofillBiometricAuthenticationFailed;
    });
  }

  Future<void> _unlockWithPassword() async {
    if (_busy) return;
    final pw = _pwCtrl.text;
    if (pw.isEmpty) {
      setState(() {
        _error = context.l10n.settingsPleaseEnterYourMasterPassword;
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
    if (!ok) {
      setState(() {
        _busy = false;
        _error =
            ref.read(authStateProvider).lastError ??
            context.l10n.autofillIncorrectMasterPassword;
      });
      return;
    }
    await _afterUnlock();
  }

  Future<void> _afterUnlock() async {
    // Awaited: native must hold the unlocked snapshot before
    // _continueAutofill asks it to build the fill dataset,
    // otherwise it answers no_single_match from an empty snapshot
    // and the user lands in the picker for no reason.
    await ref.read(vaultStateProvider.notifier).syncAutofillSnapshotAndWait();
    if (!mounted) return;
    if (widget.onUnlocked != null) {
      widget.onUnlocked!();
      return;
    }
    switch (widget.origin) {
      case 'credential':
        await _finishExternalFlow(context, ref, success: true);
      case 'save':
        await _autoSavePending();
      case 'autofill':
        await _continueAutofill();
      default:
        if (!await Navigator.of(context).maybePop(true) && mounted) {
          context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
        }
    }
  }

  Future<void> _continueAutofill() async {
    final vault = ref.read(vaultStateProvider);
    final lookalike =
        vault.antiPhishingEnabled &&
        detectLookalikeDomain(
              widget.targetDomain ?? '',
              vault.activeItems
                  .where((i) => i.kind == VaultItemKind.login)
                  .expand((i) => i.uris),
            ) !=
            null;
    final matches = lookalike
        ? const <VaultItem>[]
        : matchAutofillLogins(
            activeItems: vault.activeItems,
            targetDomain: widget.targetDomain,
            targetPackage: widget.targetPackage,
            allowSubdomain: ref
                .read(appSettingsProvider)
                .allowSubdomainAutofill,
          );
    final token = widget.authToken;
    // Native apps: never auto-fill the sole package-linked login.
    // A stale/wrong androidapp:// link (or an account that exists on
    // the service's website but not in its app) filled silently with
    // no suggestion list to choose from (VTVgo, 2026-12-25). After
    // unlock the picker shows matched suggestions plus every login;
    // the user picks, then both fields fill from that explicit choice.
    final nativeApp = isNativeAutofillTarget(
      targetDomain: widget.targetDomain,
      targetPackage: widget.targetPackage,
    );
    if (!nativeApp &&
        token != null &&
        token.isNotEmpty &&
        matches.length == 1) {
      // Fill the one Dart-matched login by explicit id. The old
      // empty-itemId path made native re-run its own matching,
      // which can disagree with Dart (www/subdomain/package
      // rules) and answer no_single_match despite one clear match.
      final filled = await NativeAndroidBridge.completeAutofillAuth(
        token: token,
        itemId: matches.first.id,
      );
      if (!mounted) return;
      if (filled) {
        context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
        return;
      }
    }
    if (!mounted) return;
    final q = Uri(
      queryParameters: {
        if ((widget.targetDomain ?? '').isNotEmpty)
          'domain': widget.targetDomain!,
        if ((widget.targetPackage ?? '').isNotEmpty)
          'package': widget.targetPackage!,
        if (token != null && token.isNotEmpty) 'token': token,
      },
    ).query;
    context.pushReplacement('/autofill/picker?$q');
  }

  Future<void> _autoSavePending() async {
    final pending = await NativeAndroidBridge.peekPendingAutofillSave();
    if (!mounted) return;
    if (pending == null) {
      await _finishSaveFlow(success: true);
      return;
    }
    final rawDomain = (pending['domain'] ?? '').trim();
    final isPackage = rawDomain.startsWith('androidapp://');
    final domain = isPackage ? '' : normalizeAutofillHost(rawDomain);
    final packageName = isPackage
        ? rawDomain.substring('androidapp://'.length).split('/').first
        : '';
    final password = pending['password'] ?? '';
    if (password.isEmpty || (domain.isEmpty && packageName.isEmpty)) {
      context.pushReplacement('/autofill/save');
      return;
    }
    final saved = await ref
        .read(vaultStateProvider.notifier)
        .persistNativePassword({
          'domain': domain,
          'packageName': packageName,
          'username': pending['username'] ?? '',
          'password': password,
        });
    if (!mounted) return;
    if (saved) {
      await NativeAndroidBridge.consumePendingAutofillSave();
      if (mounted) await _finishSaveFlow(success: true);
    } else {
      context.pushReplacement('/autofill/save');
    }
  }

  Future<void> _finishSaveFlow({required bool success}) async {
    if (widget.external) {
      await _finishExternalFlow(context, ref, success: success);
    } else if (!await Navigator.of(context).maybePop(success) && mounted) {
      context.go(startTabRoute(ref.read(appSettingsProvider).startTab));
    }
  }

  Future<void> _cancel() async {
    if (widget.external || widget.origin == 'credential') {
      await _finishExternalFlow(context, ref, success: false);
    } else {
      await Navigator.of(context).maybePop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final auth = ref.watch(authStateProvider);

    if (!_showPassword) {
      // External (Credential Manager / autofill) entry: no white
      // loading page. The activity window is translucent and this
      // scaffold transparent, so tapping "Mở khóa" in the system
      // selector goes straight to the fingerprint prompt over the
      // calling app. The password fallback below is opaque and
      // only appears if fingerprint is cancelled/unavailable.
      if (widget.external) {
        return const Scaffold(
          backgroundColor: Colors.transparent,
          body: SizedBox.shrink(),
        );
      }
      return Scaffold(
        backgroundColor: ov.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: ov.primary,
                ),
              ),
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                l10n.autofillOpenVaultAutofill,
                style: textTheme.bodyMedium?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return _OvSheetScaffold(
      title: l10n.autofillUnlockToAutofill,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (auth.email.isNotEmpty) ...[
            Text(
              auth.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
            ),
            const SizedBox(height: OvSpacing.gutterMd),
          ],
          if (_error != null) ...[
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
            const SizedBox(height: OvSpacing.gutterMd),
          ],
          _OvFlatField(
            label: l10n.autofillOpenVaultMasterPassword,
            controller: _pwCtrl,
            icon: Symbols.lock,
            obscureText: true,
            enabled: !_busy,
            onSubmitted: (_) => _unlockWithPassword(),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          FilledButton(
            style: _ovPrimaryButtonStyle(ov),
            onPressed: _busy ? null : _unlockWithPassword,
            child: Text(l10n.autofillUnlockToAutofill),
          ),
          if (auth.biometricEnabled) ...[
            const SizedBox(height: OvSpacing.gutterSm),
            FilledButton.icon(
              style: _ovSecondaryButtonStyle(ov),
              onPressed: _busy ? null : _tryBiometric,
              icon: const OvIcon(Symbols.fingerprint, size: 18),
              label: Text(l10n.autofillUnlockVault),
            ),
          ],
          const SizedBox(height: OvSpacing.gutterSm),
          FilledButton(
            style: _ovSecondaryButtonStyle(ov).copyWith(
              foregroundColor: WidgetStatePropertyAll(ov.onSurfaceVariant),
            ),
            onPressed: _busy ? null : _cancel,
            child: Text(l10n.vaultCancel),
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
    // Optimistic: saved locally at once, encrypted change queues
    // for background sync (offline-safe, conflict-reported).
    final saved = ref
        .read(vaultStateProvider.notifier)
        .saveItemOptimistic(item);
    if (!mounted) return;

    _syncNativeSafetyState(ref);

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
      _syncNativeSafetyState(ref);
    }
    Navigator.of(context).maybePop(false);
  }

  /// Stitch 127 folder row opens a picker; sheet is flush (theme), flat
  /// white, top radius only. Returns '' for no-folder, null on dismiss.
  Future<void> _pickFolder(List<VaultFolder> folders) async {
    final l10n = context.l10n;
    final picked = await ovShowModalBottomSheet<String>(
      context: context,
      title: l10n.autofillFolder,
      builder: (sheetContext) {
        Widget row(String? id, String label, IconData icon) {
          final selected = _selectedFolderId == id;
          return OvSheetOptionRow(
            icon: icon,
            title: label,
            selected: selected,
            onTap: () => Navigator.of(sheetContext).pop(id ?? ''),
          );
        }

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: OvSpacing.gutterSm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        row(null, l10n.autofillNoFolder, Symbols.folder_off),
                        for (final f in folders) ...[
                          const OvSheetDivider(),
                          row(f.id, f.name, Symbols.folder),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || picked == null) return;
    setState(() => _selectedFolderId = picked.isEmpty ? null : picked);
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
    var selectedFolderLabel = l10n.autofillNoFolder;
    for (final f in folders) {
      if (f.id == _selectedFolderId) selectedFolderLabel = f.name;
    }

    return _OvSheetScaffold(
      title: l10n.autofillSaveNewPassword,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Stitch 127 header: 44px shield badge, headline-md title,
          // body-sm subtitle, 36px surface-low close disc.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _OvIconBadge(icon: Symbols.shield),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.autofillSaveToOpenVault2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.headlineMedium,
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
              Material(
                color: ov.surfaceContainerLow,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).maybePop(false),
                  child: Tooltip(
                    message: l10n.settingsClose,
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: OvIcon(
                        Symbols.close,
                        size: 20,
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterLg),
          // Stitch 127 summary card: rounded-xl surface-low p-lg.
          // Fields stay editable (pending-save values can be wrong),
          // drawn white inside the card; new/update pill top-right.
          Container(
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLow,
              borderRadius: BorderRadius.circular(OvRadius.xl),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterSm,
                      vertical: OvSpacing.gutterXs,
                    ),
                    decoration: BoxDecoration(
                      color: ov.secondaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      isDuplicate ? l10n.autofillUpdate : l10n.autofillNewItem,
                      maxLines: 1,
                      style: textTheme.labelSmall?.copyWith(
                        color: ov.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                _OvFlatField(
                  label: l10n.autofillSiteApp,
                  controller: _domainCtrl,
                  icon: Symbols.public,
                  backgroundColor: ov.surfaceContainerLowest,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                _OvFlatField(
                  label: l10n.autofillUsername,
                  controller: _userCtrl,
                  icon: Symbols.person,
                  backgroundColor: ov.surfaceContainerLowest,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                _OvFlatField(
                  label: l10n.autofillPassword,
                  controller: _pwCtrl,
                  icon: Symbols.password,
                  backgroundColor: ov.surfaceContainerLowest,
                  obscureText: _obscurePw,
                  trailing: IconButton(
                    tooltip: _obscurePw
                        ? l10n.autofillShowPassword
                        : l10n.autofillHidePassword,
                    onPressed: () => setState(() => _obscurePw = !_obscurePw),
                    icon: OvIcon(
                      _obscurePw ? Symbols.visibility : Symbols.visibility_off,
                      size: 18,
                      color: ov.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: OvSpacing.gutterLg),
          // Stitch 127 folder row: folder icon + label left,
          // surface-low selector pill + arrow-down right.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
            child: Row(
              children: [
                OvIcon(Symbols.folder, size: 20, color: ov.primary),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Text(
                    l10n.autofillFolder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterMd),
                Flexible(
                  flex: 0,
                  child: Material(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      onTap: () => _pickFolder(folders),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterMd,
                          vertical: OvSpacing.gutterXs,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                selectedFolderLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  color: ov.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterXs),
                            OvIcon(
                              Symbols.expand_more,
                              size: 18,
                              color: ov.onSurfaceVariant,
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
            icon: const OvIcon(Symbols.check_circle, size: 20),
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
              final notNowBtn = FilledButton(
                style: _ovSecondaryButtonStyle(ov),
                onPressed: () => Navigator.of(context).maybePop(false),
                child: Text(
                  l10n.autofillNotNow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
              // Stitch 127: never-save is surface-low, variant text.
              final neverBtn = FilledButton(
                style: _ovSecondaryButtonStyle(ov).copyWith(
                  foregroundColor: WidgetStatePropertyAll(ov.onSurfaceVariant),
                ),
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
          // Stitch 128 order: segmented tabs first, then header.
          // Tab labels stay Saved/System (create-passkey is not
          // available yet, so Stitch 'Tạo Passkey mới' would fake it).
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
                const SizedBox(width: OvSpacing.gutterXs),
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
          Row(
            children: [
              const _OvIconBadge(icon: Symbols.key),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.autofillSignInWithPasskey,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.headlineMedium,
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
              const SizedBox(width: OvSpacing.gutterSm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterSm,
                  vertical: OvSpacing.gutterXs,
                ),
                decoration: BoxDecoration(
                  color: ov.secondaryContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(OvRadius.full),
                ),
                child: Text(
                  'FIDO2',
                  style: textTheme.labelSmall?.copyWith(
                    color: ov.onSecondaryContainer,
                  ),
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
              color: ov.surfaceContainer,
              borderRadius: BorderRadius.circular(OvRadius.lg),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OvIcon(Symbols.shield, size: 18, color: ov.primary),
                const SizedBox(width: OvSpacing.gutterSm),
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
                    OvIcon(Symbols.lock, size: 28, color: ov.primary),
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
                      onPressed: () =>
                          context.push('/autofill/auth?origin=internal'),
                      icon: const OvIcon(Symbols.fingerprint, size: 18),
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
                    OvIcon(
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
                    borderRadius: BorderRadius.circular(OvRadius.xl),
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
                              style: textTheme.labelLarge,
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
                      OvIcon(
                        Symbols.fingerprint,
                        size: 20,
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
                  Text(l10n.settingsAutofillSetup, style: textTheme.titleSmall),
                  const SizedBox(height: OvSpacing.gutterXs),
                  Text(
                    l10n.settingsOpenVaultAutofillsUsernamesPasswordsAnd2FA,
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  _OvSetupStep(number: 1, label: l10n.autofillSetupStep1),
                  const SizedBox(height: OvSpacing.gutterSm),
                  _OvSetupStep(number: 2, label: l10n.autofillSetupStep2),
                  const SizedBox(height: OvSpacing.gutterSm),
                  _OvSetupStep(number: 3, label: l10n.autofillSetupStep3),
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
            icon: const OvIcon(Symbols.settings, size: 18),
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
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterSm),
        decoration: BoxDecoration(
          color: selected ? ov.primaryContainer : Colors.transparent,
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
    this.external = false,
  });

  final String? suspiciousDomain;
  final String? savedDomain;

  /// Launched from the autofill warning dataset: closing returns to
  /// the calling app instead of staying in OpenVault.
  final bool external;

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
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: ov.errorContainer,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: OvIcon(
                Symbols.gpp_maybe,
                size: 32,
                color: ov.onErrorContainer,
              ),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          // Stitch 129: error-container uppercase warning pill.
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterMd,
                vertical: OvSpacing.gutterXs,
              ),
              decoration: BoxDecoration(
                color: ov.errorContainer,
                borderRadius: BorderRadius.circular(OvRadius.full),
              ),
              child: Text(
                l10n.autofillSecurityWarning.toUpperCase(),
                maxLines: 1,
                style: textTheme.labelSmall?.copyWith(
                  color: ov.onErrorContainer,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Text(
            l10n.autofillSuspiciousDomainAutofillBlocked,
            textAlign: TextAlign.center,
            style: textTheme.headlineMedium,
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Text(
            _blocked
                ? (l10n.autofillOpenVaultHasBlockedPasswordAndPasskeyAutofill)
                : (l10n.autofillTheCurrentPageLooksLikeALookalikeAnd),
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: ov.onSurfaceVariant),
          ),
          const SizedBox(height: OvSpacing.gutterLg),
          Container(
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLow,
              borderRadius: BorderRadius.circular(OvRadius.xl),
            ),
            child: Column(
              children: [
                _DomainComparisonCard(
                  icon: Symbols.warning,
                  iconColor: ov.error,
                  iconBg: ov.errorContainer,
                  domainColor: ov.error,
                  label: l10n.autofillCurrentPage,
                  domain: suspicious.isNotEmpty
                      ? suspicious
                      : l10n.autofillUnverifiedDomain,
                  badge: l10n.autofillSuspicious,
                  badgeBg: ov.errorContainer,
                  badgeFg: ov.onErrorContainer,
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                _DomainComparisonCard(
                  icon: Symbols.verified_user,
                  iconColor: ov.success,
                  iconBg: ov.secondaryContainer.withValues(alpha: 0.7),
                  domainColor: ov.onSurface,
                  label: l10n.autofillSavedDomain,
                  domain: saved.isNotEmpty
                      ? saved
                      : l10n.autofillSavedDomainNotIdentified,
                  badge: saved.isNotEmpty
                      ? l10n.autofillTrusted
                      : l10n.autofillUnverified,
                  badgeBg: saved.isNotEmpty
                      ? ov.secondaryContainer.withValues(alpha: 0.6)
                      : ov.surfaceContainerHigh,
                  badgeFg: saved.isNotEmpty
                      ? ov.onSecondaryContainer
                      : ov.onSurfaceVariant,
                ),
              ],
            ),
          ),
          const SizedBox(height: OvSpacing.gutterLg),
          FilledButton.icon(
            style: _ovPrimaryButtonStyle(ov),
            onPressed: () async {
              if (suspicious.isNotEmpty) {
                ref
                    .read(vaultStateProvider.notifier)
                    .addNeverSaveDomain(suspicious);
                _syncNativeSafetyState(ref);
              }
              setState(() => _blocked = true);
              if (widget.external) {
                await _finishExternalFlow(context, ref, success: false);
              } else {
                await Navigator.of(context).maybePop(true);
              }
            },
            icon: const OvIcon(Symbols.shield, size: 20),
            label: Text(
              _blocked
                  ? (l10n.autofillAutofillBlocked)
                  : (l10n.autofillCloseStaySafe),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          FilledButton(
            style: _ovSecondaryButtonStyle(ov).copyWith(
              foregroundColor: WidgetStatePropertyAll(ov.onSurfaceVariant),
            ),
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
    required this.iconBg,
    required this.domainColor,
    required this.label,
    required this.domain,
    required this.badge,
    required this.badgeBg,
    required this.badgeFg,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final Color domainColor;
  final String label;
  final String domain;
  final String badge;
  final Color badgeBg;
  final Color badgeFg;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: OvIcon(icon, size: 20, color: iconColor),
        ),
        const SizedBox(width: OvSpacing.gutterSm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
              Text(
                domain,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OpenVaultTheme.monoStyle(color: domainColor),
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
    );
  }
}

/// Flat primary button (Stitch royal-blue pill h-12, no gradient/border/shadow).
/// Royal blue is `primaryContainer` (#2454E8); `primary` is the darker #003BC3.
ButtonStyle _ovPrimaryButtonStyle(OpenVaultThemeTokens ov) {
  return FilledButton.styleFrom(
    backgroundColor: ov.primaryContainer,
    foregroundColor: ov.onPrimary,
    elevation: 0,
    minimumSize: const Size(0, 48),
    padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
    shape: const StadiumBorder(),
  );
}

/// Flat secondary button (Stitch surface-container-low pill h-11, no border).
ButtonStyle _ovSecondaryButtonStyle(OpenVaultThemeTokens ov) {
  return FilledButton.styleFrom(
    backgroundColor: ov.surfaceContainerLow,
    foregroundColor: ov.onSurface,
    elevation: 0,
    minimumSize: const Size(0, 44),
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
      decoration: BoxDecoration(
        color: ov.primaryContainer,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: OvIcon(icon, size: 22, color: ov.onPrimary),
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
            color: ov.secondaryContainer.withValues(alpha: 0.7),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            '$number',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: ov.onSecondaryContainer),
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
    this.fullScreen = false,
  });

  final String title;
  final Widget child;
  final Widget? headerExtra;

  /// True: plain full-screen page (no sheet card/handle/radius).
  final bool fullScreen;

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
              child: fullScreen
                  ? Padding(
                      // Bottom 0: the picker suggestions sheet sits
                      // flush to the bottom edge (it pads itself).
                      // No horizontal padding: picker pads its top
                      // content itself and the suggestions sheet must
                      // sit flush full-width (Transform hacks offset it).
                      padding: EdgeInsets.zero,
                      child: child,
                    )
                  : LayoutBuilder(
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(OvRadius.xl)),
      ),
      // Stitch 127-129 sheet padding is gutter-xl on all sides.
      padding: EdgeInsets.fromLTRB(
        OvSpacing.gutterXl,
        OvSpacing.gutterMd,
        OvSpacing.gutterXl,
        OvSpacing.gutterXl + bottomInset,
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
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Material(
          color: ov.surfaceContainerLowest,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => Navigator.of(context).maybePop(),
            child: const SizedBox(
              width: 44,
              height: 44,
              child: OvIcon(Symbols.arrow_back, size: 20),
            ),
          ),
        ),
        const SizedBox(width: OvSpacing.gutterMd),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // height 1 + strut: title optical centre aligns with the
            // back disc instead of sitting low in its line box.
            strutStyle: const StrutStyle(height: 1, forceStrutHeight: true),
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(height: 1),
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
    this.backgroundColor,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final bool obscureText;
  final bool enabled;
  final Widget? trailing;

  /// Defaults to surface-container-low; white when inside the 127 card.
  final Color? backgroundColor;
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
          style: textTheme.labelSmall?.copyWith(color: ov.onSurfaceVariant),
        ),
        const SizedBox(height: OvSpacing.gutterXs),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterMd,
            vertical: OvSpacing.gutterXs,
          ),
          decoration: BoxDecoration(
            color: backgroundColor ?? ov.surfaceContainerLow,
            borderRadius: BorderRadius.circular(OvRadius.md),
          ),
          child: Row(
            children: [
              OvIcon(icon, size: 20, color: ov.primary),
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
