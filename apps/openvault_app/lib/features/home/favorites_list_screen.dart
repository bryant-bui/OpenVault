import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';

enum _FavFilter { all, login, twoFa, card }

/// 1:1 Stitch Favorites Screen (`FAVORITES_LIST.html` / `Yêu Thích — Liquid Glass Light`).
class FavoritesListScreen extends ConsumerStatefulWidget {
  const FavoritesListScreen({super.key});

  @override
  ConsumerState<FavoritesListScreen> createState() =>
      _FavoritesListScreenState();
}

class _FavoritesListScreenState extends ConsumerState<FavoritesListScreen> {
  final _searchCtrl = TextEditingController();
  final _searchFocusNode = FocusNode();
  _FavFilter _filter = _FavFilter.all;
  String _query = '';
  String? _copiedId;
  Timer? _copyTimer;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    _copyTimer?.cancel();
    super.dispose();
  }

  void _copyItem(VaultItem item) {
    final val =
        item.password ??
        item.fieldValue('member_id') ??
        item.cardNumber ??
        item.username ??
        item.name;
    ref
        .read(clipboardCountdownProvider.notifier)
        .copySensitive(label: item.name, value: val);
    _copyTimer?.cancel();
    setState(() => _copiedId = item.id);
    _copyTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copiedId = null);
    });
  }

  bool _matchesFilter(VaultItem item, _FavFilter f) {
    return switch (f) {
      _FavFilter.all => true,
      _FavFilter.login => item.kind == VaultItemKind.login,
      _FavFilter.twoFa => item.hasTotp,
      _FavFilter.card =>
        item.kind == VaultItemKind.paymentCard ||
            item.kind == VaultItemKind.membershipCard,
    };
  }

  String _filterLabel(_FavFilter f, int count, AppLocalizations l10n) =>
      switch (f) {
        _FavFilter.all => '${l10n.vaultPlusFilterAll} ($count)',
        _FavFilter.login => '${l10n.favoritesLogins} ($count)',
        _FavFilter.twoFa => '2FA ($count)',
        _FavFilter.card => '${l10n.favoritesCards} ($count)',
      };

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final vault = ref.watch(vaultStateProvider);
    final favs = vault.favoriteItems;
    final q = _query.trim().toLowerCase();

    final countAll = favs.length;
    final countLogin = favs
        .where((i) => _matchesFilter(i, _FavFilter.login))
        .length;
    final countTwoFa = favs
        .where((i) => _matchesFilter(i, _FavFilter.twoFa))
        .length;
    final countCard = favs
        .where((i) => _matchesFilter(i, _FavFilter.card))
        .length;

    final filtered = favs
        .where((item) {
          if (!_matchesFilter(item, _filter)) return false;
          if (q.isEmpty) return true;
          return item.name.toLowerCase().contains(q) ||
              (item.username ?? '').toLowerCase().contains(q) ||
              item.subtitleL10n(context.l10n).toLowerCase().contains(q);
        })
        .toList(growable: false);

    final pinnedTop3 = filtered.take(3).toList(growable: false);
    final restFavs = filtered.length > 3
        ? filtered.sublist(3)
        : const <VaultItem>[];

    return Scaffold(
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Contextual Header (FAVORITES_LIST.html L184-217)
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
                    Row(
                      children: [
                        Material(
                          color: ov.surfaceContainerLowest.withValues(
                            alpha: 0.85,
                          ),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => context.canPop()
                                ? context.pop()
                                : context.go('/home'),
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: ov.shadow(0.14),
                                    blurRadius: 32,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              child: Icon(
                                Symbols.arrow_back,
                                size: 20,
                                color: ov.onSurface,
                              ),
                            ),
                          ),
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
                                      l10n.favoritesTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium,
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterXs),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: ov.secondaryContainer.withValues(
                                        alpha: 0.75,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                    ),
                                    child: Text(
                                      l10n.favoritesCountItems(countAll),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: ov.primary,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                l10n.favoritesPriorityPinsShownOnHome,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Material(
                          color: ov.primaryContainer,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => context.push('/items/types'),
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: ov.shadow(0.22),
                                    blurRadius: 28,
                                    offset: const Offset(0, 12),
                                  ),
                                ],
                              ),
                              child: Icon(
                                Symbols.add,
                                size: 20,
                                color: ov.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: OvSpacing.gutterMd),

                    // Inline Search — tap anywhere on the pill
                    // focuses the field and raises the keyboard
                    // (Bùi 2026-12-20).
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _searchFocusNode.requestFocus(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterMd,
                          vertical: OvSpacing.gutterXs,
                        ),
                        decoration: BoxDecoration(
                          color: ov.surfaceContainerLowest.withValues(
                            alpha: 0.85,
                          ),
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          boxShadow: [
                            BoxShadow(
                              color: ov.shadow(0.14),
                              blurRadius: 32,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Symbols.search,
                              size: 18,
                              color: ov.onSurfaceVariant,
                            ),
                            const SizedBox(width: OvSpacing.gutterSm),
                            Expanded(
                              child: TextField(
                                controller: _searchCtrl,
                                focusNode: _searchFocusNode,
                                onChanged: (val) =>
                                    setState(() => _query = val),
                                style: Theme.of(context).textTheme.bodyMedium,
                                decoration: InputDecoration(
                                  filled: false,
                                  isDense: true,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: OvSpacing.gutterXs,
                                  ),
                                  hintText: l10n.favoritesSearchFavorites,
                                  hintStyle: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(color: ov.onSurfaceVariant),
                                ),
                              ),
                            ),
                            if (_query.isNotEmpty)
                              InkWell(
                                onTap: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                                child: Icon(
                                  Symbols.close,
                                  size: 16,
                                  color: ov.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterMd),

                    // 4 Filter Pills
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final entry in [
                            (_FavFilter.all, countAll),
                            (_FavFilter.login, countLogin),
                            (_FavFilter.twoFa, countTwoFa),
                            (_FavFilter.card, countCard),
                          ]) ...[
                            if (entry.$1 != _FavFilter.all)
                              const SizedBox(width: OvSpacing.gutterSm),
                            Material(
                              color: _filter == entry.$1
                                  ? ov.primaryContainer
                                  : ov.surfaceContainerLowest.withValues(
                                      alpha: 0.85,
                                    ),
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  OvRadius.full,
                                ),
                                onTap: () => setState(() => _filter = entry.$1),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: OvSpacing.gutterMd,
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    _filterLabel(entry.$1, entry.$2, l10n),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: _filter == entry.$1
                                              ? ov.onPrimary
                                              : ov.onSurfaceVariant,
                                        ),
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

              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(OvSpacing.gutterXl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Symbols.star,
                                size: 40,
                                color: ov.onSurfaceVariant,
                              ),
                              const SizedBox(height: OvSpacing.gutterSm),
                              Text(
                                favs.isEmpty
                                    ? (l10n.favoritesNoFavoritesYet)
                                    : l10n.searchNoResults,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                              const SizedBox(height: OvSpacing.gutterXs),
                              Text(
                                favs.isEmpty
                                    ? (l10n.favoritesStarAnItemToPin)
                                    : (l10n.favoritesTryAnotherKeywordOrFilter),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(
                          OvSpacing.pageMargin,
                          0,
                          OvSpacing.pageMargin,
                          OvSpacing.gutterXl,
                        ),
                        children: [
                          // Pinned on Home (Top 3)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(
                                      Symbols.star,
                                      fill: 1.0,
                                      size: 17,
                                      color: ov.warning,
                                    ),
                                    const SizedBox(width: OvSpacing.gutterXs),
                                    Flexible(
                                      child: Text(
                                        l10n.favoritesPinnedOnHome,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Text(
                                l10n.favoritesCountTop(pinnedTop3.length),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          _buildGroupedCard(pinnedTop3, ov, alpha: 0.90),

                          if (restFavs.isNotEmpty) ...[
                            const SizedBox(height: OvSpacing.gutterLg),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    l10n.favoritesOtherFavorites,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Text(
                                  l10n.favoritesCountItems(restFavs.length),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: ov.onSurfaceVariant),
                                ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            _buildGroupedCard(restFavs, ov, alpha: 0.85),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGroupedCard(
    List<VaultItem> items,
    OpenVaultThemeTokens ov, {
    required double alpha,
  }) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest.withValues(alpha: alpha),
        borderRadius: BorderRadius.circular(OvRadius.xl),
        boxShadow: [
          BoxShadow(
            color: ov.shadow(0.14),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                color: ov.outlineVariant.withValues(alpha: 0.40),
              ),
            _buildFavRow(items[i], ov),
          ],
        ],
      ),
    );
  }

  Widget _buildFavRow(VaultItem item, OpenVaultThemeTokens ov) {
    final isCopied = _copiedId == item.id;
    String? badge;
    Color? badgeBg;
    Color? badgeFg;
    if (item.hasPasskey) {
      badge = 'Passkey';
      badgeBg = ov.secondaryContainer.withValues(alpha: 0.75);
      badgeFg = ov.primary;
    } else if (item.hasTotp) {
      badge = '2FA';
      badgeBg = ov.surfaceContainerLow;
      badgeFg = ov.success;
    } else if (item.kind == VaultItemKind.paymentCard ||
        item.kind == VaultItemKind.membershipCard) {
      badge = context.l10n.favoritesCardBadge;
      badgeBg = ov.surfaceContainerLow;
      badgeFg = ov.onSurfaceVariant;
    }

    return InkWell(
      onTap: () => context.push('/items/detail/${item.id}'),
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
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: OvSpacing.gutterXs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(OvRadius.full),
                          ),
                          child: Text(
                            badge,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(fontSize: 10, color: badgeFg),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    item.subtitleL10n(context.l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: item.kind == VaultItemKind.paymentCard
                        ? OpenVaultTheme.monoStyle(
                            fontSize: 12,
                            color: ov.onSurfaceVariant,
                          )
                        : Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: ov.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: OvSpacing.gutterXs),
            Material(
              color: ov.surfaceContainerLow,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _copyItem(item),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    isCopied ? Symbols.check : Symbols.content_copy,
                    size: 18,
                    color: isCopied ? ov.success : ov.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: OvSpacing.gutterXs),
            Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await ref
                      .read(vaultStateProvider.notifier)
                      .syncToggleFavorite(item.id);
                  if (!ok) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(ref.read(vaultStateProvider).syncStatus),
                      ),
                    );
                  }
                },
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    Symbols.star,
                    fill: item.favorite ? 1.0 : 0.0,
                    size: 20,
                    color: item.favorite ? ov.warning : ov.onSurfaceVariant,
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
