import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../l10n/app_localizations.dart';
import '../items/item_shared_widgets.dart';

class VaultSearchScreen extends ConsumerStatefulWidget {
  const VaultSearchScreen({super.key});

  @override
  ConsumerState<VaultSearchScreen> createState() => _VaultSearchScreenState();
}

class _VaultSearchScreenState extends ConsumerState<VaultSearchScreen> {
  final _ctrl = TextEditingController();
  String _query = '';
  String? _copiedKey;
  Timer? _copyTimer;
  Timer? _totpTicker;
  int _remainingSeconds = 30;
  WatchtowerSummary? _watchtowerCache;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = _computeRemaining();
    _totpTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final next = _computeRemaining();
      if (next != _remainingSeconds) {
        setState(() => _remainingSeconds = next);
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _copyTimer?.cancel();
    _totpTicker?.cancel();
    super.dispose();
  }

  int _computeRemaining() {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return 30 - (nowSec % 30);
  }

  String _totpCodeFor(VaultItem item) {
    final secret = item.totp;
    if (secret == null || secret.trim().isEmpty) return '096 236';
    try {
      final res = RustCryptoBridge.instance.generateTotp(
        secret,
        DateTime.now().millisecondsSinceEpoch,
      );
      final raw = (res['code'] ?? '096236').toString().replaceAll(' ', '');
      if (raw.length == 6) {
        return '${raw.substring(0, 3)} ${raw.substring(3)}';
      }
      return raw;
    } catch (_) {
      return '096 236';
    }
  }

  void _copyWithFeedback(String key, String label, String value, {int seconds = 30}) {
    ref.read(clipboardCountdownProvider.notifier).copySensitive(
          label: label,
          value: value,
          seconds: seconds,
        );
    _copyTimer?.cancel();
    setState(() => _copiedKey = key);
    _copyTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copiedKey = null);
    });
  }

  List<VaultItem> _matchVaultItems(List<VaultItem> active, String q, bool isVi) {
    final scored = <({VaultItem item, int rank})>[];
    for (final item in active) {
      final nameL = item.name.toLowerCase();
      final userL = (item.username ?? '').toLowerCase();
      final notesL = (item.notes ?? '').toLowerCase();
      final kindL = item.kind.label(isVi).toLowerCase();
      final uriHit = item.uris.any((u) => u.toLowerCase().contains(q));
      final fieldHit =
          item.customFields.any((f) => f.value.toLowerCase().contains(q));

      int rank = -1;
      if (nameL.startsWith(q)) {
        rank = 0;
      } else if (nameL.contains(q)) {
        rank = 1;
      } else if (userL.contains(q) || uriHit) {
        rank = 2;
      } else if (kindL.contains(q) || notesL.contains(q) || fieldHit) {
        rank = 3;
      }
      if (rank >= 0) {
        scored.add((item: item, rank: rank));
      }
    }
    scored.sort((a, b) => a.rank.compareTo(b.rank));
    return scored.map((e) => e.item).toList(growable: false);
  }

  String _secretFor(VaultItem item) =>
      item.password ??
      item.fieldValue('password') ??
      item.fieldValue('private_key') ??
      item.cardNumber ??
      item.username ??
      item.name;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final safe = ref.watch(vaultPlusStateProvider);
    // Cache: computeWatchtower() calls the Rust bridge per login; running it
    // on every rebuild (1s TOTP ticker, typing) janks/ANRs the search screen.
    WatchtowerSummary watchtower;
    try {
      watchtower = _watchtowerCache ??=
          ref.read(vaultStateProvider.notifier).computeWatchtower();
    } catch (_) {
      watchtower = const WatchtowerSummary(
        score: 100,
        totalLogins: 0,
        weakCount: 0,
        reusedCount: 0,
        breachedCount: 0,
        missingTotpCount: 0,
        missingPasskeyCount: 0,
        findings: [],
      );
    }
    final q = _query.trim().toLowerCase();

    final recentChips = vault.recentSearches;

    final matchedVault = q.isEmpty
        ? const <VaultItem>[]
        : _matchVaultItems(vault.activeItems, q, isVi);
    final matchedSafe = (q.isEmpty || !safe.isUnlocked)
        ? const <SafeDocumentItem>[]
        : safe.documents
            .where(
              (d) =>
                  d.title.toLowerCase().contains(q) ||
                  (d.folderId ?? '').toLowerCase().contains(q) ||
                  (d.noteContent ?? '').toLowerCase().contains(q),
            )
            .toList(growable: false);

    return Scaffold(
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Sticky Floating Search Header (SEARCH_EMPTY & SEARCH_ACTIVE)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterSm,
                ),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                  ),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    boxShadow: [
                      BoxShadow(
                        color: ov.secondary.withValues(alpha: 0.14),
                        blurRadius: 32,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Material(
                        color: Colors.transparent,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => context.canPop()
                              ? context.pop()
                              : context.go('/home'),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Symbols.arrow_back,
                              size: 20,
                              color: ov.onSurface,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          autofocus: false,
                          onChanged: (val) => setState(() => _query = val),
                          onSubmitted: (val) => ref
                              .read(vaultStateProvider.notifier)
                              .recordSearchQuery(val),
                          style: Theme.of(context).textTheme.bodyMedium,
                          decoration: InputDecoration(
                            filled: false,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterXs,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: isVi
                                ? 'Tìm mật khẩu, 2FA, thẻ, ghi chú...'
                                : 'Search passwords, 2FA, cards, notes...',
                            hintStyle: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        Material(
                          color: ov.surfaceContainerLow,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              _ctrl.clear();
                              setState(() => _query = '');
                            },
                            child: SizedBox(
                              width: 32,
                              height: 32,
                              child: Icon(
                                Symbols.close,
                                size: 17,
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              Expanded(
                child: q.isEmpty
                    ? _buildIdleBody(
                        context: context,
                        ov: ov,
                        isVi: isVi,
                        vault: vault,
                        safe: safe,
                        watchtower: watchtower,
                        recentChips: recentChips,
                      )
                    : _buildActiveBody(
                        context: context,
                        ov: ov,
                        l10n: l10n,
                        isVi: isVi,
                        query: q,
                        matchedVault: matchedVault,
                        matchedSafe: matchedSafe,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIdleBody({
    required BuildContext context,
    required OpenVaultThemeTokens ov,
    required bool isVi,
    required VaultState vault,
    required VaultPlusState safe,
    required WatchtowerSummary watchtower,
    required List<String> recentChips,
  }) {
    final active = vault.activeItems;
    final loginCount = active.where((i) => i.kind == VaultItemKind.login).length;
    final bankCount =
        active.where((i) => i.kind == VaultItemKind.bankAccount).length;
    final cardCount = active
        .where(
          (i) =>
              i.kind == VaultItemKind.paymentCard ||
              i.kind == VaultItemKind.membershipCard,
        )
        .length;
    final cryptoCount =
        active.where((i) => i.kind == VaultItemKind.cryptoWallet).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterXs,
        OvSpacing.pageMargin,
        OvSpacing.gutterXl,
      ),
      children: [
        // Recent Searches
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(Symbols.history, size: 18, color: ov.primary),
                  const SizedBox(width: OvSpacing.gutterXs),
                  Flexible(
                    child: Text(
                      isVi ? 'Tìm kiếm gần đây' : 'Recent Searches',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            if (recentChips.isNotEmpty)
              InkWell(
                onTap: () {
                  ref.read(vaultStateProvider.notifier).clearRecentSearches();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Text(
                    isVi ? 'Xóa lịch sử' : 'Clear history',
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: ov.primary),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        if (recentChips.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
            child: Text(
              isVi
                  ? 'Chưa có lịch sử tìm kiếm gần đây.'
                  : 'No recent searches.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: ov.onSurfaceVariant),
            ),
          )
        else
          Wrap(
            spacing: OvSpacing.gutterSm,
            runSpacing: OvSpacing.gutterSm,
            children: [
              for (final chip in recentChips)
                Material(
                  color: ov.surfaceContainerLowest.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(OvRadius.full),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    onTap: () {
                      _ctrl.text = chip;
                      setState(() => _query = chip);
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterMd,
                          vertical: OvSpacing.gutterXs + 2,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Symbols.search,
                              size: 14,
                              color: ov.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                chip,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelLarge,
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

        const SizedBox(height: OvSpacing.gutterLg),

        // Browse by Category (2x3 Bento Grid)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                isVi ? 'Tìm nhanh theo loại mục' : 'Browse by category',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Text(
              isVi ? '${active.length} mục' : '${active.length} items',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: ov.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        Row(
          children: [
            Expanded(
              child: _CategoryTile(
                icon: Symbols.key,
                bg: ov.primaryContainer,
                fg: ov.onPrimary,
                title: isVi ? 'Đăng nhập' : 'Logins',
                count: isVi ? '$loginCount mục' : '$loginCount items',
                ov: ov,
                onTap: () {
                  ref
                      .read(vaultStateProvider.notifier)
                      .setSelectedKindFilter(VaultItemKind.login);
                  context.go('/items');
                },
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: _CategoryTile(
                icon: Symbols.pin,
                bg: ov.secondaryContainer.withValues(alpha: 0.45),
                fg: ov.primary,
                title: isVi ? 'Mã 2FA' : '2FA Codes',
                count: isVi
                    ? '${vault.totpItems.length} mã'
                    : '${vault.totpItems.length} codes',
                ov: ov,
                onTap: () => context.push('/totp'),
              ),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        Row(
          children: [
            Expanded(
              child: _CategoryTile(
                icon: Symbols.account_balance,
                bg: ov.successSoft,
                fg: ov.success,
                title: isVi ? 'Ngân hàng' : 'Banks',
                count: isVi ? '$bankCount tài khoản' : '$bankCount accounts',
                ov: ov,
                onTap: () {
                  ref
                      .read(vaultStateProvider.notifier)
                      .setSelectedKindFilter(VaultItemKind.bankAccount);
                  context.go('/items');
                },
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: _CategoryTile(
                icon: Symbols.credit_card,
                bg: ov.accentSoft,
                fg: ov.primary,
                title: isVi ? 'Thẻ' : 'Cards',
                count: isVi ? '$cardCount thẻ' : '$cardCount cards',
                ov: ov,
                onTap: () {
                  ref
                      .read(vaultStateProvider.notifier)
                      .setSelectedKindFilter(VaultItemKind.paymentCard);
                  context.go('/items');
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        Row(
          children: [
            Expanded(
              child: _CategoryTile(
                icon: Symbols.currency_bitcoin,
                bg: ov.warningSoft,
                fg: ov.warning,
                title: isVi ? 'Ví Crypto' : 'Crypto',
                count: isVi ? '$cryptoCount ví' : '$cryptoCount wallets',
                ov: ov,
                onTap: () {
                  ref
                      .read(vaultStateProvider.notifier)
                      .setSelectedKindFilter(VaultItemKind.cryptoWallet);
                  context.go('/items');
                },
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: _CategoryTile(
                icon: Symbols.shield_lock,
                fillIcon: true,
                bg: ov.primary,
                fg: ov.onPrimary,
                title: 'Vault+',
                count: !safe.isUnlocked
                    ? (isVi ? 'Đã khóa' : 'Locked')
                    : (isVi
                        ? '${safe.documents.length} tài liệu'
                        : '${safe.documents.length} docs'),
                ov: ov,
                onTap: () => context.go('/vault-plus'),
              ),
            ),
          ],
        ),

        const SizedBox(height: OvSpacing.gutterLg),

        // Smart Suggestions
        Text(
          isVi ? 'Gợi ý thông minh' : 'Smart Suggestions',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: OvSpacing.gutterSm),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: ov.surfaceContainerLowest.withValues(alpha: 0.80),
            borderRadius: BorderRadius.circular(OvRadius.xl),
            boxShadow: [
              BoxShadow(
                color: ov.secondary.withValues(alpha: 0.14),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            children: [
              InkWell(
                onTap: () => context.push('/watchtower'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterLg,
                    vertical: OvSpacing.gutterMd,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: ov.warningSoft,
                          borderRadius:
                              BorderRadius.circular(OvRadius.standard),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Symbols.gpp_maybe,
                          fill: 1.0,
                          size: 20,
                          color: ov.warning,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isVi
                                  ? 'Mật khẩu yếu & trùng lặp'
                                  : 'Weak & reused passwords',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              watchtower.totalIssues == 0
                                  ? (isVi
                                      ? 'Không có mục cần kiểm tra'
                                      : 'Nothing to review')
                                  : (isVi
                                      ? '${watchtower.totalIssues} mục cần kiểm tra ngay'
                                      : '${watchtower.totalIssues} items to review'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Symbols.chevron_right,
                        size: 20,
                        color: ov.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              Divider(
                height: 1,
                color: ov.outlineVariant.withValues(alpha: 0.40),
              ),
              InkWell(
                onTap: () => context.push('/favorites'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterLg,
                    vertical: OvSpacing.gutterMd,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: ov.warningSoft,
                          borderRadius:
                              BorderRadius.circular(OvRadius.standard),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Symbols.star,
                          fill: 1.0,
                          size: 20,
                          color: ov.warning,
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isVi
                                  ? 'Mục hay truy cập & Yêu thích'
                                  : 'Frequent & Favorites',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              vault.favoriteItems.isEmpty
                                  ? (isVi
                                      ? 'Chưa có mục yêu thích'
                                      : 'No favorites yet')
                                  : (isVi
                                      ? '${vault.favoriteItems.length} tài khoản đã ghim'
                                      : '${vault.favoriteItems.length} pinned items'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Symbols.chevron_right,
                        size: 20,
                        color: ov.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActiveBody({
    required BuildContext context,
    required OpenVaultThemeTokens ov,
    required AppLocalizations l10n,
    required bool isVi,
    required String query,
    required List<VaultItem> matchedVault,
    required List<SafeDocumentItem> matchedSafe,
  }) {
    final total = matchedVault.length + matchedSafe.length;

    if (total == 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(OvSpacing.gutterXl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Symbols.search_off, size: 42, color: ov.onSurfaceVariant),
              const SizedBox(height: OvSpacing.gutterSm),
              Text(
                l10n.searchNoResults,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(color: ov.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }

    final bestMatch = matchedVault.isNotEmpty ? matchedVault.first : null;
    final otherMatches = matchedVault.length > 1
        ? matchedVault.sublist(1)
        : const <VaultItem>[];

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.pageMargin,
        OvSpacing.gutterXs,
        OvSpacing.pageMargin,
        OvSpacing.gutterXl,
      ),
      children: [
        // Result Count & Sort
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                isVi
                    ? '$total kết quả cho "$query"'
                    : '$total results for "$query"',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: ov.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Symbols.sort, size: 15, color: ov.primary),
                const SizedBox(width: 4),
                Text(
                  isVi ? 'Phù hợp nhất' : 'Best match',
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: ov.primary),
                ),
              ],
            ),
          ],
        ),

        // Best Match Hero Card (SEARCH_ACTIVE.html L291-344)
        if (bestMatch != null) ...[
          const SizedBox(height: OvSpacing.gutterMd),
          Container(
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(OvRadius.xl),
              boxShadow: [
                BoxShadow(
                  color: ov.secondary.withValues(alpha: 0.14),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterSm,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: ov.secondaryContainer.withValues(alpha: 0.70),
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Symbols.auto_awesome,
                              fill: 1.0,
                              size: 13,
                              color: ov.primary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                isVi ? 'Khớp chính xác nhất' : 'Best match',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: ov.primary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (bestMatch.password != null &&
                        bestMatch.password!.isNotEmpty) ...[
                      const SizedBox(width: OvSpacing.gutterSm),
                      Builder(
                        builder: (context) {
                          final strength = itemPasswordStrengthMeta(
                            bestMatch.password!,
                            ov,
                            isVi,
                          );
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                strength.icon,
                                fill: 1.0,
                                size: 14,
                                color: strength.color,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                strength.label,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: strength.color),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: OvSpacing.gutterMd),
                InkWell(
                  borderRadius: BorderRadius.circular(OvRadius.md),
                  onTap: () {
                    ref.read(vaultStateProvider.notifier).recordSearchQuery(_query);
                    context.push('/items/detail/${bestMatch.id}');
                  },
                  child: Row(
                    children: [
                      BrandAvatar(
                        title: bestMatch.name,
                        customIconBase64: bestMatch.ovIcon,
                        domain: bestMatch.primaryDomain,
                        fallbackIcon: bestMatch.kind.icon,
                        size: 48,
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    bestMatch.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                if (bestMatch.hasPasskey) ...[
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: OvSpacing.gutterSm,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.secondaryContainer
                                          .withValues(alpha: 0.60),
                                      borderRadius:
                                          BorderRadius.circular(OvRadius.full),
                                    ),
                                    child: Text(
                                      'Passkey',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontSize: 11,
                                            color: ov.onSecondaryContainer,
                                          ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              bestMatch.primaryDomain != null
                                  ? '${bestMatch.subtitle(isVi)} · ${bestMatch.primaryDomain}'
                                  : bestMatch.subtitle(isVi),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Symbols.chevron_right,
                        size: 20,
                        color: ov.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),

                // Inline Live 2FA Strip
                if (bestMatch.hasTotp) ...[
                  const SizedBox(height: OvSpacing.gutterMd),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterMd,
                      vertical: OvSpacing.gutterSm,
                    ),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(OvRadius.standard),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: ov.secondaryContainer
                                    .withValues(alpha: 0.80),
                                borderRadius:
                                    BorderRadius.circular(OvRadius.full),
                              ),
                              child: Text(
                                '2FA',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: ov.primary),
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterSm),
                            Text(
                              _totpCodeFor(bestMatch),
                              style: OpenVaultTheme.monoStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                                color: ov.onSurface,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${_remainingSeconds}s',
                              style: OpenVaultTheme.monoStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _remainingSeconds <= 5
                                    ? ov.error
                                    : ov.primary,
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterSm),
                            Material(
                              color: ov.surfaceContainerLowest,
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => _copyWithFeedback(
                                  'hero_totp',
                                  '${bestMatch.name} 2FA',
                                  _totpCodeFor(bestMatch).replaceAll(' ', ''),
                                  seconds: 20,
                                ),
                                child: SizedBox(
                                  width: 32,
                                  height: 32,
                                  child: Icon(
                                    _copiedKey == 'hero_totp'
                                        ? Symbols.check
                                        : Symbols.content_copy,
                                    size: 16,
                                    color: _copiedKey == 'hero_totp'
                                        ? ov.success
                                        : ov.primary,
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

                const SizedBox(height: OvSpacing.gutterMd),
                // Quick Action Pills
                Row(
                  children: [
                    Expanded(
                      child: Material(
                        color: ov.surfaceContainerLow.withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          onTap: () => _copyWithFeedback(
                            'hero_pw',
                            bestMatch.name,
                            _secretFor(bestMatch),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: OvSpacing.gutterMd,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _copiedKey == 'hero_pw'
                                      ? Symbols.check
                                      : Symbols.key,
                                  size: 16,
                                  color: _copiedKey == 'hero_pw'
                                      ? ov.success
                                      : ov.onSurface,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    _copiedKey == 'hero_pw'
                                        ? l10n.copied
                                        : (isVi
                                            ? 'Chép mật khẩu'
                                            : 'Copy password'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: _copiedKey == 'hero_pw'
                                              ? ov.success
                                              : ov.onSurface,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Material(
                        color: ov.primaryContainer,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          onTap: () {
                            ref
                                .read(vaultStateProvider.notifier)
                                .recordSearchQuery(_query);
                            context.push('/items/detail/${bestMatch.id}');
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: OvSpacing.gutterMd,
                            ),
                            decoration: BoxDecoration(
                              borderRadius:
                                  BorderRadius.circular(OvRadius.full),
                              boxShadow: [
                                BoxShadow(
                                  color: ov.primaryContainer
                                      .withValues(alpha: 0.40),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    isVi ? 'Xem chi tiết' : 'View details',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(color: ov.onPrimary),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Symbols.arrow_forward,
                                  size: 16,
                                  color: ov.onPrimary,
                                ),
                              ],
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
        ],

        // Grouped Other Matches
        if (otherMatches.isNotEmpty) ...[
          const SizedBox(height: OvSpacing.gutterLg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
            child: Text(
              isVi
                  ? 'TÀI KHOẢN & KHÓA (${otherMatches.length})'
                  : 'ACCOUNTS & KEYS (${otherMatches.length})',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: ov.onSurfaceVariant,
                    letterSpacing: 0.8,
                  ),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest.withValues(alpha: 0.80),
              borderRadius: BorderRadius.circular(OvRadius.xl),
              boxShadow: [
                BoxShadow(
                  color: ov.secondary.withValues(alpha: 0.14),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              children: [
                for (var i = 0; i < otherMatches.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color: ov.outlineVariant.withValues(alpha: 0.40),
                    ),
                  _buildOtherMatchRow(otherMatches[i], ov, isVi),
                ],
              ],
            ),
          ),
        ],

        // Vault+ Document Matches
        if (matchedSafe.isNotEmpty) ...[
          const SizedBox(height: OvSpacing.gutterLg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
            child: Text(
              isVi
                  ? 'TÀI LIỆU VAULT+ (${matchedSafe.length})'
                  : 'VAULT+ DOCUMENTS (${matchedSafe.length})',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: ov.onSurfaceVariant,
                    letterSpacing: 0.8,
                  ),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest.withValues(alpha: 0.80),
              borderRadius: BorderRadius.circular(OvRadius.xl),
              boxShadow: [
                BoxShadow(
                  color: ov.secondary.withValues(alpha: 0.14),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              children: [
                for (var i = 0; i < matchedSafe.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color: ov.outlineVariant.withValues(alpha: 0.40),
                    ),
                  InkWell(
                    onTap: () => context.go('/vault-plus'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterLg,
                        vertical: OvSpacing.gutterMd,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: ov.warningSoft,
                              borderRadius:
                                  BorderRadius.circular(OvRadius.standard),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Symbols.description,
                              size: 20,
                              color: ov.warning,
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  matchedSafe[i].title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  isVi
                                      ? 'Vault+ · Đã mã hóa'
                                      : 'Vault+ · Encrypted',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: ov.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Symbols.chevron_right,
                            size: 20,
                            color: ov.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOtherMatchRow(
    VaultItem item,
    OpenVaultThemeTokens ov,
    bool isVi,
  ) {
    final key = 'other_${item.id}';
    final copied = _copiedKey == key;
    return InkWell(
      onTap: () {
        ref.read(vaultStateProvider.notifier).recordSearchQuery(_query);
        context.push('/items/detail/${item.id}');
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterLg,
          vertical: OvSpacing.gutterMd,
        ),
        child: Row(
          children: [
            BrandAvatar(
              title: item.name,
              customIconBase64: item.ovIcon,
              domain: item.primaryDomain,
              fallbackIcon: item.kind.icon,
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
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    item.subtitle(isVi),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: ov.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Material(
              color: ov.surfaceContainerLow.withValues(alpha: 0.90),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _copyWithFeedback(
                  key,
                  item.name,
                  _secretFor(item),
                ),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    copied ? Symbols.check : Symbols.content_copy,
                    size: 18,
                    color: copied ? ov.success : ov.primary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.icon,
    this.fillIcon = false,
    required this.bg,
    required this.fg,
    required this.title,
    required this.count,
    required this.ov,
    required this.onTap,
  });

  final IconData icon;
  final bool fillIcon;
  final Color bg;
  final Color fg;
  final String title;
  final String count;
  final OpenVaultThemeTokens ov;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest.withValues(alpha: 0.80),
        borderRadius: BorderRadius.circular(OvRadius.xl),
        boxShadow: [
          BoxShadow(
            color: ov.secondary.withValues(alpha: 0.14),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        child: InkWell(
          borderRadius: BorderRadius.circular(OvRadius.xl),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(OvSpacing.gutterMd),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(OvRadius.standard),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    icon,
                    size: 20,
                    fill: fillIcon ? 1.0 : 0.0,
                    color: fg,
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      Text(
                        count,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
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
      ),
    );
  }
}
