import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/account_avatar.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/matte_content_card.dart';
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/syntax_password_text.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import 'home_customize_sheet.dart';

enum _HomeContextTab { overview, work, personal, finance, alerts }

class _HomeContextConfig {
  const _HomeContextConfig({
    required this.subtitle,
    required this.eyebrow,
    required this.score,
    required this.unit,
    required this.delta,
    required this.deltaIsPositive,
    required this.badge,
    required this.leftLabel,
    required this.leftValue,
    required this.rightLabel,
    required this.rightValue,
    required this.searchHint,
    required this.cardIcon,
    required this.cardIconColor,
    required this.cardTitle,
    required this.items,
    required this.totpItem,
    required this.showFrequent,
  });

  final String subtitle;
  final String eyebrow;
  final String score;
  final String unit;
  final String delta;
  final bool deltaIsPositive;
  final String badge;
  final String leftLabel;
  final String leftValue;
  final String rightLabel;
  final String rightValue;
  final String searchHint;
  final IconData cardIcon;
  final Color cardIconColor;
  final String cardTitle;
  final List<VaultItem> items;
  final VaultItem? totpItem;
  final bool showFrequent;
}

class _WavePoint {
  const _WavePoint({
    required this.xFrac,
    required this.yFrac,
    required this.riskYFrac,
    required this.score,
    required this.delta,
    required this.deltaPositive,
    required this.badge,
    required this.tooltipLabel,
  });

  final double xFrac;
  final double yFrac;
  final double riskYFrac;
  final int score;
  final String delta;
  final bool deltaPositive;
  final String badge;
  final String tooltipLabel;
}

class HomeBentoScreen extends ConsumerStatefulWidget {
  const HomeBentoScreen({super.key});

  @override
  ConsumerState<HomeBentoScreen> createState() => _HomeBentoScreenState();
}

class _HomeBentoScreenState extends ConsumerState<HomeBentoScreen> {
  _HomeContextTab _contextTab = _HomeContextTab.overview;
  bool _recentExpanded = true;
  bool _frequentExpanded = true;
  int _totpIndex = 0;
  int _favPage = 0;
  int _scrubIndex = 4;
  bool _hasScrubbed = false;
  bool _isRescanningHero = false;
  bool _justCheckedHero = false;

  String? _copiedFavItemId;
  bool _totpCopied = false;
  bool _genCopied = false;

  late String _quickGenPassword;
  Timer? _totpTicker;
  Timer? _favCopyTimer;
  Timer? _totpCopyTimer;
  Timer? _genCopyTimer;
  Timer? _rescanTimer1;
  Timer? _rescanTimer2;
  int _remainingSeconds = 30;

  @override
  void initState() {
    super.initState();
    _quickGenPassword = _generateQuickPassword();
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
    _totpTicker?.cancel();
    _favCopyTimer?.cancel();
    _totpCopyTimer?.cancel();
    _genCopyTimer?.cancel();
    _rescanTimer1?.cancel();
    _rescanTimer2?.cancel();
    super.dispose();
  }

  int _computeRemaining() {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return 30 - (nowSec % 30);
  }

  String _generateQuickPassword({bool digitsOnly = false}) {
    if (digitsOnly) {
      final r = math.Random.secure();
      final p1 = (100 + r.nextInt(900)).toString();
      final p2 = (100 + r.nextInt(900)).toString();
      return '$p1 $p2';
    }
    try {
      return RustCryptoBridge.instance.generateRandomPassword(
        length: 10,
        upper: true,
        lower: true,
        digits: true,
        symbols: true,
      );
    } catch (_) {
      const digits = '23456789';
      const chars =
          'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789!@#%^&*';
      final pool = digitsOnly ? digits : chars;
      final len = digitsOnly ? 6 : 12;
      final rng = math.Random.secure();
      return List.generate(len, (_) => pool[rng.nextInt(pool.length)]).join();
    }
  }

  String? _totpCodeFor(VaultItem? item) {
    final secret = item?.totp;
    if (secret == null || secret.trim().isEmpty) return null;
    try {
      final res = RustCryptoBridge.instance.generateTotp(
        secret,
        DateTime.now().millisecondsSinceEpoch,
      );
      final code = res['code']?.toString().trim() ?? '';
      return code.isEmpty ? null : code;
    } catch (_) {
      return null;
    }
  }

  String _formatTotp(String raw) {
    final clean = raw.replaceAll(RegExp(r'\s+'), '');
    if (clean.length == 6) {
      return '${clean.substring(0, 3)} ${clean.substring(3)}';
    }
    return clean;
  }

  String _contextTabLabel(_HomeContextTab tab, AppLocalizations l10n) =>
      switch (tab) {
        _HomeContextTab.overview => l10n.homeOverview,
        _HomeContextTab.work => l10n.homeWork,
        _HomeContextTab.personal => l10n.homePersonal,
        _HomeContextTab.finance => l10n.homeFinance,
        _HomeContextTab.alerts => l10n.homeTabAlerts,
      };

  void _selectContextTab(_HomeContextTab next) {
    if (_contextTab == next) return;
    setState(() {
      _contextTab = next;
      _favPage = 0;
      _hasScrubbed = false;
      _scrubIndex = 4;
      if (next == _HomeContextTab.finance) {
        _quickGenPassword = _generateQuickPassword(digitsOnly: true);
      } else {
        _quickGenPassword = _generateQuickPassword();
      }
    });
  }

  List<VaultItem> _filterItemsForTab(
    _HomeContextTab tab,
    VaultState vault,
    WatchtowerSummary watchtower,
  ) {
    final active = vault.activeItems;
    // Quick-filter tabs map 1:1 to the default folders in Vault
    // (Công việc / Cá nhân / Tài chính), matched by folder name so the
    // tabs always show exactly what is inside those folders.
    Set<String> folderIdsFor(List<String> aliases) => vault.folders
        .where((f) => aliases.contains(f.name.trim().toLowerCase()))
        .map((f) => f.id)
        .toSet();

    switch (tab) {
      case _HomeContextTab.overview:
        return vault.favoriteItems.isNotEmpty ? vault.favoriteItems : active;
      case _HomeContextTab.work:
        final ids = folderIdsFor(const ['công việc', 'work']);
        return active
            .where((i) => ids.contains(i.folderId))
            .toList(growable: false);
      case _HomeContextTab.personal:
        final ids = folderIdsFor(const ['cá nhân', 'personal']);
        return active
            .where((i) => ids.contains(i.folderId))
            .toList(growable: false);
      case _HomeContextTab.finance:
        final ids = folderIdsFor(const ['tài chính', 'finance']);
        return active
            .where((i) => ids.contains(i.folderId))
            .toList(growable: false);
      case _HomeContextTab.alerts:
        final flaggedIds = watchtower.findings.map((f) => f.itemId).toSet();
        return active
            .where((i) => flaggedIds.contains(i.id))
            .toList(growable: false);
    }
  }

  _HomeContextConfig _buildContextConfig(
    VaultState vault,
    WatchtowerSummary watchtower,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
  ) {
    final active = vault.activeItems;
    final totpItems = vault.totpItems;
    final passkeyCount = active.fold<int>(
      0,
      (acc, item) => acc + item.passkeys.length,
    );
    String gradeFor(int p) {
      if (p >= 90) return l10n.homeExcellent;
      if (p >= 80) return l10n.homeScoreStrong;
      if (p >= 65) return l10n.homeFair;
      return l10n.homeWeak;
    }

    final hasLogins = watchtower.totalLogins > 0;
    final score1000 = (watchtower.score * 10).clamp(0, 1000);
    final pct = (score1000 / 10).round();
    final scoreLabel = hasLogins ? '$score1000' : '—';
    final scoreBadge = hasLogins ? gradeFor(pct) : (l10n.homeNoDataYet);
    final tabItems = _filterItemsForTab(_contextTab, vault, watchtower);
    final weakPlusReused = watchtower.weakCount + watchtower.reusedCount;
    final contextTotp =
        tabItems.where((i) => i.hasTotp).firstOrNull ??
        ((_contextTab == _HomeContextTab.overview ||
                    _contextTab == _HomeContextTab.alerts) &&
                totpItems.isNotEmpty
            ? totpItems[_totpIndex % totpItems.length]
            : null);

    switch (_contextTab) {
      case _HomeContextTab.overview:
        return _HomeContextConfig(
          subtitle: l10n.homeCountItemsProtected(active.length),
          eyebrow: l10n.homeSecurityScore,
          score: scoreLabel,
          unit: '/ 1000',
          delta: '',
          deltaIsPositive: true,
          badge: scoreBadge,
          leftLabel: l10n.homeActionNeeded,
          leftValue: l10n.homeWeakAndReused(weakPlusReused),
          rightLabel: l10n.homeAuthReady,
          rightValue: '${totpItems.length} TOTP · $passkeyCount Key',
          searchHint: l10n.homeSearchPasswordsTwoFa,
          cardIcon: Symbols.star,
          cardIconColor: ov.warning,
          cardTitle: l10n.favoritesTitle,
          items: tabItems,
          totpItem: totpItems.isEmpty
              ? null
              : totpItems[_totpIndex % totpItems.length],
          showFrequent: true,
        );

      case _HomeContextTab.work:
        final workTotps = tabItems.where((i) => i.hasTotp).length;
        final workKeys = tabItems.fold<int>(
          0,
          (acc, i) => acc + i.passkeys.length,
        );
        return _HomeContextConfig(
          subtitle: l10n.homeCountWorkItems(tabItems.length),
          eyebrow: l10n.homeWorkSecurity,
          score: scoreLabel,
          unit: '/ 1000',
          delta: '',
          deltaIsPositive: true,
          badge: scoreBadge,
          leftLabel: l10n.homeActionNeeded,
          leftValue: l10n.homeWeakAndReused(weakPlusReused),
          rightLabel: l10n.homeTeamAuth,
          rightValue: '$workTotps TOTP · $workKeys Key',
          searchHint: l10n.homeSearchSSHAPIKeyGitHub,
          cardIcon: Symbols.star,
          cardIconColor: ov.warning,
          cardTitle: l10n.homeWork,
          items: tabItems,
          totpItem: contextTotp,
          showFrequent: true,
        );

      case _HomeContextTab.personal:
        final personalTotps = tabItems.where((i) => i.hasTotp).length;
        final personalKeys = tabItems.fold<int>(
          0,
          (acc, i) => acc + i.passkeys.length,
        );
        return _HomeContextConfig(
          subtitle: l10n.homeCountPersonalItems(tabItems.length),
          eyebrow: l10n.homePersonalSecurity,
          score: scoreLabel,
          unit: '/ 1000',
          delta: '',
          deltaIsPositive: true,
          badge: scoreBadge,
          leftLabel: l10n.homeReview,
          leftValue: l10n.homeWeakCountWeak(watchtower.weakCount),
          rightLabel: 'Passkey',
          rightValue: '$personalTotps TOTP · $personalKeys Key',
          searchHint: l10n.homeSearchGmailWiFiDocs,
          cardIcon: Symbols.star,
          cardIconColor: ov.warning,
          cardTitle: l10n.homePersonal,
          items: tabItems,
          totpItem: contextTotp,
          showFrequent: true,
        );

      case _HomeContextTab.finance:
        final financeTotps = tabItems.where((i) => i.hasTotp).length;
        final financeKeys = tabItems.fold<int>(
          0,
          (acc, i) => acc + i.passkeys.length,
        );
        return _HomeContextConfig(
          subtitle: l10n.homeCountFinanceItems(tabItems.length),
          eyebrow: l10n.homeFinanceProtection,
          score: scoreLabel,
          unit: '/ 1000',
          delta: '',
          deltaIsPositive: true,
          badge: scoreBadge,
          leftLabel: l10n.homeActionNeeded,
          leftValue: l10n.homeWeakAndReused(weakPlusReused),
          rightLabel: l10n.homeAuthReady,
          rightValue: '$financeTotps TOTP · $financeKeys Key',
          searchHint: l10n.homeSearchBankCardsWallets,
          cardIcon: Symbols.account_balance,
          cardIconColor: ov.primary,
          cardTitle: l10n.homeFinance,
          items: tabItems,
          totpItem: contextTotp,
          showFrequent: true,
        );

      case _HomeContextTab.alerts:
        return _HomeContextConfig(
          subtitle: l10n.homeAlertsToResolveHighPriority(
            watchtower.totalIssues,
          ),
          eyebrow: l10n.homeActionItems,
          score: '${watchtower.totalIssues}',
          unit: l10n.homeAlerts,
          delta: l10n.watchtower,
          deltaIsPositive: watchtower.totalIssues == 0,
          badge: watchtower.totalIssues == 0
              ? (l10n.homeAllClear)
              : (l10n.homeActionNeededBadge),
          leftLabel: l10n.watchtowerWeak,
          leftValue: l10n.homeWeakCountAccounts(watchtower.weakCount),
          rightLabel: l10n.homeReused,
          rightValue: l10n.homeReusedCountAccounts(watchtower.reusedCount),
          searchHint: l10n.homeSearchWeakReusedOrBreached,
          cardIcon: Symbols.gpp_maybe,
          cardIconColor: ov.error,
          cardTitle: l10n.homeFixPasswords,
          items: tabItems,
          totpItem: contextTotp,
          showFrequent: false,
        );
    }
  }

  /// Real per-category security coverage for the hero wave.
  ///
  /// The app keeps no score history, so the wave must not invent a trend
  /// over time. Each point is one current, measurable category: the share
  /// of logins that are strong / unique / not breached / 2FA-covered /
  /// passkey-covered. The red risk line plots the complementary issue
  /// share of the same category. The painter builds both paths from these
  /// exact points, so every dot sits on its line.
  List<_WavePoint> _wavePointsFor(
    WatchtowerSummary watchtower,
    VaultState vault,
    AppLocalizations l10n, {
    Set<String>? onlyItemIds,
  }) {
    final total = watchtower.totalLogins;
    if (total <= 0) {
      // No logins yet: one honest flat point, no fabricated series.
      return [
        _WavePoint(
          xFrac: 0.5,
          yFrac: 48 / 96,
          riskYFrac: 48 / 96,
          score: 0,
          delta: '',
          deltaPositive: true,
          badge: l10n.homeNoDataYet,
          tooltipLabel: l10n.homeNoLoginAccountsYet,
        ),
      ];
    }

    final logins = vault.activeItems
        .where(
          (item) =>
              item.kind == VaultItemKind.login &&
              (onlyItemIds == null || onlyItemIds.contains(item.id)),
        )
        .toList(growable: false);
    final totpCovered = logins.where((item) => item.hasTotp).length;
    final passkeyCovered = logins.where((item) => item.hasPasskey).length;

    // (short label, tooltip label, healthy count) per category.
    final categories = <(String, String, int)>[
      (l10n.homeStrong, l10n.homeStrongPasswords, total - watchtower.weakCount),
      (
        l10n.homeUnique,
        l10n.homeUniquePasswords,
        total - watchtower.reusedCount,
      ),
      (
        l10n.homeNotBreached,
        l10n.homeNotBreached,
        total - watchtower.breachedCount,
      ),
      ('2FA', l10n.homeTwoFaEnabled, totpCovered),
      ('Passkey', l10n.homePasskeyEnabled, passkeyCovered),
    ];
    const xFracs = [42 / 360, 110 / 360, 186 / 360, 260 / 360, 332 / 360];

    // Chart band: 100% coverage sits at y=16/96, 0% at y=80/96.
    double yFor(double share) => (80 - share.clamp(0.0, 1.0) * 64) / 96;

    return [
      for (var i = 0; i < categories.length; i++)
        () {
          final (shortLabel, label, healthyRaw) = categories[i];
          final healthy = healthyRaw.clamp(0, total);
          final issues = total - healthy;
          final share = healthy / total;
          final pct = (share * 100).round();
          return _WavePoint(
            xFrac: xFracs[i],
            yFrac: yFor(share),
            riskYFrac: yFor(issues / total),
            score: (share * 1000).round(),
            delta: issues == 0
                ? (l10n.homeAllClearWave)
                : (l10n.homeIssuesToFix(issues)),
            deltaPositive: issues == 0,
            badge: '$pct% $shortLabel',
            tooltipLabel: l10n.homeLabelHealthyTotalAccounts(
              label,
              healthy,
              total,
            ),
          );
        }(),
    ];
  }

  void _triggerHeroRescan() {
    if (_isRescanningHero) return;
    _rescanTimer1?.cancel();
    _rescanTimer2?.cancel();
    setState(() {
      _isRescanningHero = true;
      _justCheckedHero = false;
    });
    _rescanTimer1 = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      setState(() {
        _isRescanningHero = false;
        _justCheckedHero = true;
        _scrubIndex = 4;
        _hasScrubbed = false;
      });
      _rescanTimer2 = Timer(const Duration(milliseconds: 1400), () {
        if (!mounted) return;
        setState(() => _justCheckedHero = false);
      });
    });
  }

  void _snapWaveToX(double dx, double width, List<_WavePoint> points) {
    if (width <= 0) return;
    final rel = (dx / width).clamp(0.0, 1.0);
    var bestIdx = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final d = (points[i].xFrac - rel).abs();
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }
    setState(() {
      _scrubIndex = bestIdx;
      _hasScrubbed = true;
    });
  }

  void _triggerFavCopy(VaultItem item) {
    final copyVal =
        item.password ??
        item.fieldValue('member_id') ??
        item.cardNumber ??
        item.username ??
        item.name;
    ref
        .read(clipboardCountdownProvider.notifier)
        .copySensitive(label: item.name, value: copyVal);
    _favCopyTimer?.cancel();
    setState(() => _copiedFavItemId = item.id);
    _favCopyTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copiedFavItemId = null);
    });
  }

  void _triggerTotpCopy(VaultItem? item, String? code) {
    if (code == null || code.isEmpty) return;
    ref
        .read(clipboardCountdownProvider.notifier)
        .copySensitive(
          label: '${item?.name ?? '2FA'} 2FA',
          value: code,
          seconds: 20,
        );
    _totpCopyTimer?.cancel();
    setState(() => _totpCopied = true);
    _totpCopyTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _totpCopied = false);
    });
  }

  void _triggerGenCopy(AppLocalizations l10n) {
    ref
        .read(clipboardCountdownProvider.notifier)
        .copySensitive(
          label: l10n.homeGeneratedPassword,
          value: _quickGenPassword,
        );
    _genCopyTimer?.cancel();
    setState(() => _genCopied = true);
    _genCopyTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _genCopied = false);
    });
  }

  Future<void> _openRecentDetailModal(VaultItem item, VaultState vault) async {
    final l10n = context.l10n;
    final ov = context.ov;
    String folderName = l10n.homeGeneral;
    for (final f in vault.folders) {
      if (f.id == item.folderId) {
        folderName = f.name;
        break;
      }
    }

    final secret =
        (item.password?.isNotEmpty == true ? item.password : null) ??
        item.fieldValue('password') ??
        item.fieldValue('login_password') ??
        item.fieldValue('secret') ??
        item.fieldValue('private_key') ??
        item.fieldValue('api_key') ??
        item.cardNumber ??
        item.notes ??
        '';
    final accountLabel = switch (item.kind) {
      VaultItemKind.apiCredential => l10n.homeEnvironment,
      VaultItemKind.paymentCard => l10n.homeCardholder,
      VaultItemKind.wifi => 'SSID',
      _ => l10n.homeAccount,
    };
    final secretLabel = switch (item.kind) {
      VaultItemKind.apiCredential => l10n.homeSecretKey,
      VaultItemKind.paymentCard => l10n.homeCardNumber,
      _ => l10n.homePassword,
    };

    var revealed = false;
    var copiedInModal = false;
    Timer? modalTimer;

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Recent item quick detail',
      barrierColor: ov.onSurface.withValues(alpha: 0.25),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogCtx, _, _) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              // Bottom sheet flush to the screen edges: full width,
              // no side/bottom margin, only top corners rounded.
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: double.infinity,
                  child: Material(
                    color: ov.surfaceContainerLowest,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(32),
                    ),
                    elevation: 0,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        OvSpacing.pageMargin,
                        OvSpacing.gutterXl,
                        OvSpacing.pageMargin,
                        OvSpacing.gutterXl +
                            MediaQuery.viewPaddingOf(ctx).bottom,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              BrandAvatar(
                                title: item.name,
                                customIconBase64: item.ovIcon,
                                domain: item.primaryDomain,
                                fallbackIcon: item.kind.icon,
                                preferKindIcon:
                                    item.kind != VaultItemKind.login,
                                size: 44,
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
                                            style: Theme.of(ctx)
                                                .textTheme
                                                .titleMedium,
                                          ),
                                        ),
                                        const SizedBox(
                                          width: OvSpacing.gutterXs,
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: OvSpacing.gutterSm,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: ov.surfaceContainerLow,
                                            borderRadius: BorderRadius.circular(
                                              OvRadius.full,
                                            ),
                                          ),
                                          child: Text(
                                            l10n.homeUpdated,
                                            style: Theme.of(ctx)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(color: ov.primary),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _formatRecentTimestamp(
                                        item.revisionDate,
                                        l10n,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(ctx).textTheme.bodySmall
                                          ?.copyWith(
                                            color: ov.onSurfaceVariant,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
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
                                  onTap: () => Navigator.of(ctx).pop(),
                                  child: SizedBox(
                                    width: 32,
                                    height: 32,
                                    child: Icon(
                                      Symbols.close,
                                      size: 18,
                                      color: ov.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Container(
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLow.withValues(
                                alpha: 0.85,
                              ),
                              borderRadius: BorderRadius.circular(OvRadius.md),
                            ),
                            child: Column(
                              children: [
                                _ModalDetailRow(
                                  label: accountLabel,
                                  value: Text(
                                    item.subtitleL10n(context.l10n),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.end,
                                    style: Theme.of(ctx).textTheme.labelLarge,
                                  ),
                                ),
                                Divider(
                                  height: 1,
                                  color: ov.outlineVariant.withValues(
                                    alpha: 0.40,
                                  ),
                                ),
                                _ModalDetailRow(
                                  label: secretLabel,
                                  value: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Flexible(
                                        child: secret.isEmpty
                                            ? Text(
                                                '—',
                                                style:
                                                    OpenVaultTheme.monoStyle(),
                                              )
                                            : SyntaxColoredPasswordText(
                                                password: secret,
                                                revealed: revealed,
                                                maxLines: 1,
                                              ),
                                      ),
                                      const SizedBox(width: 4),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(
                                          OvRadius.full,
                                        ),
                                        onTap: () => setModalState(
                                          () => revealed = !revealed,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(10),
                                          child: Icon(
                                            revealed
                                                ? Symbols.visibility_off
                                                : Symbols.visibility,
                                            size: 18,
                                            color: ov.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Divider(
                                  height: 1,
                                  color: ov.outlineVariant.withValues(
                                    alpha: 0.40,
                                  ),
                                ),
                                _ModalDetailRow(
                                  label: l10n.vaultFolder,
                                  value: Text(
                                    folderName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.end,
                                    style: Theme.of(ctx).textTheme.labelLarge
                                        ?.copyWith(color: ov.primary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Row(
                            children: [
                              Expanded(
                                child: Material(
                                  color: ov.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.full,
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.full,
                                    ),
                                    onTap: () {
                                      if (secret.isNotEmpty) {
                                        ref
                                            .read(
                                              clipboardCountdownProvider
                                                  .notifier,
                                            )
                                            .copySensitive(
                                              label: item.name,
                                              value: secret,
                                            );
                                      }
                                      modalTimer?.cancel();
                                      setModalState(() => copiedInModal = true);
                                      modalTimer = Timer(
                                        const Duration(milliseconds: 1400),
                                        () {
                                          if (ctx.mounted) {
                                            setModalState(
                                              () => copiedInModal = false,
                                            );
                                          }
                                        },
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 11,
                                        horizontal: OvSpacing.gutterMd,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            copiedInModal
                                                ? Symbols.check
                                                : Symbols.content_copy,
                                            size: 16,
                                            color: ov.primary,
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              copiedInModal
                                                  ? (l10n.homeCopiedCheck)
                                                  : (l10n.homeCopy),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(ctx)
                                                  .textTheme
                                                  .labelLarge
                                                  ?.copyWith(color: ov.primary),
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
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.full,
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.full,
                                    ),
                                    onTap: () {
                                      Navigator.of(ctx).pop();
                                      if (mounted) {
                                        context.push(
                                          '/items/detail/${item.id}',
                                        );
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 11,
                                        horizontal: OvSpacing.gutterMd,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              l10n.homeViewDetails,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(ctx)
                                                  .textTheme
                                                  .labelLarge
                                                  ?.copyWith(
                                                    color: ov.onPrimary,
                                                  ),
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
                  ),
                ),
              ),
            );
          },
        );
      },
      transitionBuilder: (ctx, anim, _, child) {
        final curved = Curves.easeOutBack.transform(anim.value.clamp(0.0, 1.0));
        return FadeTransition(
          opacity: anim,
          child: Transform.translate(
            offset: Offset(0, (1 - curved) * 42),
            child: child,
          ),
        );
      },
    );
    modalTimer?.cancel();
  }

  String _formatRecentTimestamp(String? iso, AppLocalizations l10n) {
    if (iso == null || iso.isEmpty) {
      return l10n.homeNoUpdateTime;
    }
    final parsed = DateTime.tryParse(iso)?.toLocal();
    if (parsed == null) return l10n.homeNoUpdateTime;
    final hh = parsed.hour.toString().padLeft(2, '0');
    final mm = parsed.minute.toString().padLeft(2, '0');
    return l10n.homeDayMonthHourMinuteUpdated(parsed.day, parsed.month, hh, mm);
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authStateProvider);
    final vault = ref.watch(vaultStateProvider);
    final clipboard = ref.watch(clipboardCountdownProvider);
    final homeLayout = ref.watch(homeLayoutProvider);
    final globalWatchtower = ref
        .read(vaultStateProvider.notifier)
        .computeWatchtower();
    // Score, wave and tiles follow the selected filter category.
    // Tổng quan and Cần xử lý are whole-vault views.
    final categoryIds = switch (_contextTab) {
      _HomeContextTab.overview || _HomeContextTab.alerts => null,
      _ => _filterItemsForTab(
        _contextTab,
        vault,
        globalWatchtower,
      ).map((i) => i.id).toSet(),
    };
    final watchtower = categoryIds == null
        ? globalWatchtower
        : ref
              .read(vaultStateProvider.notifier)
              .computeWatchtower(onlyItemIds: categoryIds);

    final screenWidth = MediaQuery.sizeOf(context).width;
    final isNarrow = screenWidth < 360;
    final hPad = isNarrow ? OvSpacing.gutterMd : OvSpacing.pageMargin;

    // Prefer the display name set in Settings. `auth` is watched above,
    // so renaming there rebuilds Home immediately; the email prefix is
    // only a fallback when no display name has been set.
    final displayName = auth.displayName.trim();
    final profileName = displayName.isNotEmpty
        ? displayName
        : (auth.email.isNotEmpty
              ? auth.email.split('@').first
              : (l10n.homeAccount));
    final cfg = _buildContextConfig(vault, watchtower, ov, l10n);
    final wavePoints = _wavePointsFor(
      watchtower,
      vault,
      l10n,
      onlyItemIds: categoryIds,
    );
    final activePoint = wavePoints[_scrubIndex.clamp(0, wavePoints.length - 1)];

    // Score + badge stay stable while scrubbing the wave; the selected
    // metric is shown in the caption row above the chart instead.
    final displayedScore = cfg.score;
    final displayedDelta = cfg.delta;
    final displayedDeltaPos = cfg.deltaIsPositive;
    final String displayedBadge;
    if (_isRescanningHero) {
      displayedBadge = l10n.homeScanning;
    } else if (_justCheckedHero) {
      displayedBadge = l10n.homeCheckedCheck;
    } else {
      displayedBadge = cfg.badge;
    }

    // Left Bento Card Pagination — items/page follows available height
    // (Bùi 2026-12-17: fill the card instead of fixed 3 with empty space).
    final screenH = MediaQuery.sizeOf(context).height;
    final favPageSize = screenH >= 820 ? 5 : (screenH >= 700 ? 4 : 3);
    final listItems = cfg.items;
    final pages = <List<VaultItem>>[];
    for (var i = 0; i < listItems.length; i += favPageSize) {
      pages.add(
        listItems.sublist(i, math.min(i + favPageSize, listItems.length)),
      );
    }
    final safePageCount = math.max(1, pages.length);
    final currentFavPage = _favPage.clamp(0, safePageCount - 1);

    // 2FA Tile values
    final totpItems = vault.totpItems;
    final activeTotp =
        cfg.totpItem ??
        (totpItems.isEmpty ? null : totpItems[_totpIndex % totpItems.length]);
    final rawTotpCode = _contextTab == _HomeContextTab.alerts
        ? null
        : _totpCodeFor(activeTotp);
    final totpCodeFormatted = _contextTab == _HomeContextTab.alerts
        ? (l10n.homeDisabled)
        : (rawTotpCode == null ? '— —' : _formatTotp(rawTotpCode));

    // Frequent (top 4) & Recent (top 2). Dedupe first so a duplicated
    // vault entry never shows twice in the same widget.
    final homeItems = _dedupeHomeItems(vault.activeItems);

    // Frequent keeps the deduped vault order; recent is newest first.
    final frequentItems = homeItems.take(4).toList(growable: false);
    final recentSorted = List<VaultItem>.from(homeItems)
      ..sort((a, b) => (b.revisionDate ?? '').compareTo(a.revisionDate ?? ''));
    final topRecent = recentSorted.take(2).toList(growable: false);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(hPad, OvSpacing.gutterXl, hPad, 128),
        children: [
          // ── Top Atmospheric Header (HOME_BENTO.html L372-390) ──────────────
          OvEntrance(
            key: const ValueKey('home-entrance-header'),
            index: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/images/openvault_logo.png',
                          width: 40,
                          height: 40,
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Text(
                          l10n.appName,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                    Material(
                      color: ov.surfaceContainerLowest.withValues(alpha: 0.80),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      elevation: 0,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        onTap: () => context.push('/settings'),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(OvRadius.full),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AccountAvatar(
                                email: auth.email,
                                displayName: profileName,
                                avatarBase64: auth.avatarBase64,
                                size: 32,
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 110,
                                ),
                                child: Text(
                                  profileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: ov.onSurface),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: OvSpacing.gutterMd),

                Text(
                  l10n.homeSecurityVault,
                  style: Theme.of(context).textTheme.displayLarge
                      ?.copyWith(color: ov.onSurface),
                ),
                const SizedBox(height: OvSpacing.gutterXs),
                Text(
                  cfg.subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: ov.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: OvSpacing.gutterMd),

          // Horizontal Scrollable Context Tabs (5 tabs), aligned to the
          // same horizontal edges as the cards below (ListView hPad).
          OvEntrance(
            key: const ValueKey('home-entrance-filter'),
            index: 1,
            child: SingleChildScrollView(
              key: const Key('home-context-tabs'),
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.hardEdge,
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  for (
                    var idx = 0;
                    idx < _HomeContextTab.values.length;
                    idx++
                  ) ...[
                    if (idx > 0) const SizedBox(width: OvSpacing.gutterSm),
                    Builder(
                      builder: (context) {
                        final tab = _HomeContextTab.values[idx];
                        final selected = _contextTab == tab;
                        return Material(
                          color: selected
                              ? ov.primaryContainer
                              : ov.surfaceContainerLowest.withValues(
                                  alpha: 0.78,
                                ),
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            onTap: () => _selectContextTab(tab),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterLg,
                                vertical: OvSpacing.gutterSm,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                _contextTabLabel(tab, l10n),
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      color: selected
                                          ? ov.onPrimary
                                          : ov.onSurfaceVariant,
                                    ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),

          if (clipboard.isActive &&
              ref.watch(
                appSettingsProvider.select((s) => s.clipboardBannerEnabled),
              )) ...[
            const SizedBox(height: OvSpacing.gutterMd),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterLg,
                vertical: OvSpacing.gutterSm,
              ),
              decoration: BoxDecoration(
                color: ov.accentSoft,
                borderRadius: BorderRadius.circular(OvRadius.full),
              ),
              child: Row(
                children: [
                  Icon(Symbols.timer, size: 18, color: ov.primaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.clipboardClearIn(
                        clipboard.label ?? '',
                        clipboard.remainingSeconds,
                      ),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: ov.primaryContainer,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref
                        .read(clipboardCountdownProvider.notifier)
                        .clearNow(),
                    child: Text(l10n.clipboardClearNow),
                  ),
                ],
              ),
            ),
          ],

          if (vault.pendingConflicts.isNotEmpty) ...[
            const SizedBox(height: OvSpacing.gutterMd),
            MatteContentCard(
              backgroundColor: ov.errorContainer.withValues(alpha: 0.72),
              onTap: () => context.push('/conflicts'),
              child: Row(
                children: [
                  Icon(Symbols.sync_problem, color: ov.error),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Text(
                      l10n.vaultConflictTitle,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: ov.onErrorContainer),
                    ),
                  ),
                  const Icon(Symbols.chevron_right),
                ],
              ),
            ),
          ],

          // ── Ordered Home Widgets (honors homeLayout.order & toggles) ──────
          ...(() {
            final sections = <Widget>[];
            bool bentoAdded = false;

            final heroSection =
                !homeLayout.isEnabled(HomeWidgetId.securityScore)
                ? null
                : OvEntrance(
                    key: const ValueKey('home-entrance-score'),
                    index: 2,
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLowest.withValues(
                          alpha: 0.90,
                        ),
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
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              OvSpacing.gutterLg,
                              OvSpacing.gutterLg,
                              OvSpacing.gutterLg,
                              OvSpacing.gutterXs,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cfg.eyebrow.toUpperCase(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: ov.onSurfaceVariant,
                                              letterSpacing: 0.8,
                                            ),
                                      ),
                                      const SizedBox(
                                        height: OvSpacing.gutterXs,
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.baseline,
                                          textBaseline: TextBaseline.alphabetic,
                                          children: [
                                            Text(
                                              displayedScore,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .displayLarge
                                                  ?.copyWith(
                                                    color: ov.onSurface,
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                            const SizedBox(
                                              width: OvSpacing.gutterSm,
                                            ),
                                            Text(
                                              cfg.unit,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(
                                                    color: ov.onSurfaceVariant,
                                                  ),
                                            ),
                                            if (displayedDelta.isNotEmpty) ...[
                                              const SizedBox(
                                                width: OvSpacing.gutterSm,
                                              ),
                                              Text(
                                                displayedDelta,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: displayedDeltaPos
                                                          ? ov.success
                                                          : ov.error,
                                                      fontFeatures: const [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterSm),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    InkWell(
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                      onTap: _triggerHeroRescan,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: OvSpacing.gutterMd,
                                          vertical: OvSpacing.gutterXs,
                                        ),
                                        decoration: BoxDecoration(
                                          color: ov.primaryContainer,
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.full,
                                          ),
                                        ),
                                        child: Text(
                                          displayedBadge,
                                          maxLines: 1,
                                          softWrap: false,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(color: ov.onPrimary),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: OvSpacing.gutterXs),
                                    Material(
                                      color: ov.surfaceContainerLow,
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: () =>
                                            context.push('/watchtower'),
                                        child: SizedBox(
                                          width: 32,
                                          height: 32,
                                          child: Icon(
                                            Symbols.radar,
                                            size: 18,
                                            color: ov.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          // Selected-metric caption: fixed-height single line so the
                          // card never jumps or wraps while scrubbing.
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              OvSpacing.gutterLg,
                              OvSpacing.gutterXs,
                              OvSpacing.gutterLg,
                              OvSpacing.gutterXs,
                            ),
                            child: SizedBox(
                              height: 20,
                              child: Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: _hasScrubbed
                                          ? ov.primaryContainer
                                          : ov.outlineVariant,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Expanded(
                                    child: Text(
                                      _hasScrubbed
                                          ? activePoint.tooltipLabel
                                          : (l10n.homeTapTheChartForDetails),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: _hasScrubbed
                                                ? ov.onSurface
                                                : ov.onSurfaceVariant,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                  if (_hasScrubbed)
                                    Text(
                                      activePoint.badge,
                                      maxLines: 1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: ov.primary,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                ],
                              ),
                            ),
                          ),

                          // Multi-Layer Blue Royal + Red Risk Wave Chart (Interactive Scrub)
                          LayoutBuilder(
                            builder: (context, constraints) {
                              return GestureDetector(
                                onTapDown: (d) => _snapWaveToX(
                                  d.localPosition.dx,
                                  constraints.maxWidth,
                                  wavePoints,
                                ),
                                onHorizontalDragStart: (d) => _snapWaveToX(
                                  d.localPosition.dx,
                                  constraints.maxWidth,
                                  wavePoints,
                                ),
                                onHorizontalDragUpdate: (d) => _snapWaveToX(
                                  d.localPosition.dx,
                                  constraints.maxWidth,
                                  wavePoints,
                                ),
                                child: SizedBox(
                                  height: 96,
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: CustomPaint(
                                          painter: _HeroDualWavePainter(
                                            primaryColor: ov.primaryContainer,
                                            secondaryColor:
                                                ov.secondaryContainer,
                                            riskColor: ov.error,
                                            gridColor: ov.outlineVariant
                                                .withValues(alpha: 0.45),
                                            haloStrokeColor:
                                                ov.surfaceContainerLowest,
                                            points: wavePoints,
                                            activePoint: activePoint,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                          // 2 Integrated Footer Sub-Tiles
                          Container(
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLow.withValues(
                                alpha: 0.55,
                              ),
                              border: Border(
                                top: BorderSide(
                                  color: ov.outlineVariant.withValues(
                                    alpha: 0.40,
                                  ),
                                ),
                              ),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      onTap: () =>
                                          _contextTab == _HomeContextTab.alerts
                                          ? context.push(
                                              '/watchtower?filter=weak',
                                            )
                                          : _selectContextTab(
                                              _HomeContextTab.alerts,
                                            ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(
                                          OvSpacing.gutterMd,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(
                                                  Symbols.gpp_maybe,
                                                  size: 16,
                                                  color: ov.error,
                                                ),
                                                const SizedBox(
                                                  width: OvSpacing.gutterXs,
                                                ),
                                                Expanded(
                                                  child: Text(
                                                    cfg.leftLabel,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: ov
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(
                                              height: OvSpacing.gutterXs,
                                            ),
                                            Text(
                                              cfg.leftValue,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  VerticalDivider(
                                    width: 1,
                                    color: ov.outlineVariant.withValues(
                                      alpha: 0.40,
                                    ),
                                  ),
                                  Expanded(
                                    child: InkWell(
                                      onTap: () =>
                                          _contextTab == _HomeContextTab.alerts
                                          ? context.push(
                                              '/watchtower?filter=reused',
                                            )
                                          : context.push('/totp'),
                                      child: Padding(
                                        padding: const EdgeInsets.all(
                                          OvSpacing.gutterMd,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(
                                                  Symbols.fingerprint,
                                                  size: 16,
                                                  color: ov.primary,
                                                ),
                                                const SizedBox(
                                                  width: OvSpacing.gutterXs,
                                                ),
                                                Expanded(
                                                  child: Text(
                                                    cfg.rightLabel,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: ov
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(
                                              height: OvSpacing.gutterXs,
                                            ),
                                            Text(
                                              cfg.rightValue,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );

            final searchSection =
                !homeLayout.isEnabled(HomeWidgetId.quickSearch)
                ? null
                : OvEntrance(
                    key: const ValueKey('home-entrance-search'),
                    index: 3,
                    child: Row(
                      children: [
                        Material(
                          color: ov.primaryContainer,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => context.push('/generator'),
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(shape: BoxShape.circle),
                              alignment: Alignment.center,
                              child: Icon(
                                Symbols.key,
                                size: 20,
                                color: ov.onPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Expanded(
                          child: Material(
                            color: ov.surfaceContainerLowest.withValues(
                              alpha: 0.80,
                            ),
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                              onTap: () => context.push('/search'),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OvSpacing.gutterLg,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.full,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: ov.secondary.withValues(
                                        alpha: 0.14,
                                      ),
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
                                      child: Text(
                                        cfg.searchHint,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: ov.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () =>
                                          context.push('/totp/scan'),
                                      icon: Icon(
                                        Symbols.qr_code_scanner,
                                        size: 18,
                                        color: ov.primary,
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
                  );

            // ── Asymmetric 12-Col Bento Grid (7 cols Favorites : 5 cols Tools) ──
            final showFavTile = homeLayout.isEnabled(HomeWidgetId.favorites);
            final showTotpTile = homeLayout.isEnabled(HomeWidgetId.liveTotp);
            final showQuickGenTile = homeLayout.isEnabled(
              HomeWidgetId.quickGenerator,
            );
            final favCard = Container(
              clipBehavior: Clip.antiAlias,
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      OvSpacing.gutterLg,
                      OvSpacing.gutterLg,
                      OvSpacing.gutterLg,
                      OvSpacing.gutterSm,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          cfg.cardIcon,
                          size: 18,
                          fill: 1.0,
                          color: cfg.cardIconColor,
                        ),
                        const SizedBox(width: OvSpacing.gutterXs),
                        Expanded(
                          child: Text(
                            cfg.cardTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterSm,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: ov.secondaryContainer.withValues(
                              alpha: 0.75,
                            ),
                            borderRadius: BorderRadius.circular(OvRadius.full),
                          ),
                          child: Text(
                            '${listItems.length}',
                            style: Theme.of(context).textTheme.labelSmall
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
                  ),

                  // Swipeable 3-item pages (auto-sizes for large font scales)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 0),
                    child: listItems.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterLg,
                                vertical: OvSpacing.gutterMd,
                              ),
                              child: Text(
                                l10n.vaultEmptyTitle,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ),
                          )
                        : GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragEnd: safePageCount <= 1
                                ? null
                                : (details) {
                                    final v = details.primaryVelocity ?? 0;
                                    if (v < -150) {
                                      setState(() {
                                        _favPage =
                                            (currentFavPage + 1) %
                                            safePageCount;
                                      });
                                    } else if (v > 150) {
                                      setState(() {
                                        _favPage =
                                            (currentFavPage -
                                                1 +
                                                safePageCount) %
                                            safePageCount;
                                      });
                                    }
                                  },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterLg,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (
                                    var i = 0;
                                    i < pages[currentFavPage].length;
                                    i++
                                  ) ...[
                                    if (i > 0)
                                      Divider(
                                        height: 1,
                                        color: ov.outlineVariant.withValues(
                                          alpha: 0.35,
                                        ),
                                      ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 7,
                                      ),
                                      child: _buildFavBentoRow(
                                        item: pages[currentFavPage][i],
                                        ov: ov,
                                        isAlertMode:
                                            _contextTab ==
                                            _HomeContextTab.alerts,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                  ),

                  // Horizontal Swipe Pager Indicator
                  if (safePageCount > 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterLg,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              for (var i = 0; i < safePageCount; i++) ...[
                                if (i > 0) const SizedBox(width: 4),
                                AnimatedContainer(
                                  duration: OvMotion.stateChange,
                                  width: i == currentFavPage ? 16 : 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: i == currentFavPage
                                        ? ov.primaryContainer
                                        : ov.outlineVariant.withValues(
                                            alpha: 0.80,
                                          ),
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.full,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            onTap: () {
                              setState(() {
                                _favPage = (currentFavPage + 1) % safePageCount;
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (currentFavPage >= safePageCount - 1) ...[
                                    Icon(
                                      Symbols.chevron_left,
                                      size: 15,
                                      color: ov.primary,
                                    ),
                                    Text(
                                      l10n.homeBack,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontSize: 11,
                                            color: ov.primary,
                                          ),
                                    ),
                                  ] else ...[
                                    Text(
                                      l10n.homeSwipe,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontSize: 11,
                                            color: ov.primary,
                                          ),
                                    ),
                                    Icon(
                                      Symbols.chevron_right,
                                      size: 15,
                                      color: ov.primary,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  const Spacer(),
                  // Footer Link Row: Xem tất cả
                  Material(
                    color: ov.surfaceContainerLow.withValues(alpha: 0.55),
                    child: InkWell(
                      onTap: () => context.push('/favorites'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterLg,
                          vertical: OvSpacing.gutterSm,
                        ),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: ov.outlineVariant.withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              l10n.homeViewAll,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: ov.primary),
                            ),
                            Icon(
                              Symbols.chevron_right,
                              size: 18,
                              color: ov.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );

            final totpTile = Container(
              constraints: const BoxConstraints(minHeight: 144),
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
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(OvRadius.xl),
                child: InkWell(
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                  onTap: () => context.push('/totp'),
                  child: Padding(
                    padding: const EdgeInsets.all(OvSpacing.gutterMd),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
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
                                '2FA',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(fontSize: 11, color: ov.primary),
                              ),
                            ),
                            if (rawTotpCode != null)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CustomPaint(
                                      painter: _MiniTotpRingPainter(
                                        progress: _remainingSeconds / 30.0,
                                        trackColor: ov.surfaceVariant,
                                        arcColor: _remainingSeconds <= 5
                                            ? ov.error
                                            : ov.primaryContainer,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${_remainingSeconds}s',
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: _remainingSeconds <= 5
                                          ? ov.error
                                          : ov.primary,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    activeTotp?.name ?? (l10n.homeNoTwoFaYet),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: ov.onSurfaceVariant),
                                  ),
                                ),
                                if (totpItems.length > 1) ...[
                                  _MiniCircleIconBtn(
                                    icon: Symbols.chevron_left,
                                    onTap: () => setState(() {
                                      _totpIndex =
                                          (_totpIndex - 1 + totpItems.length) %
                                          totpItems.length;
                                    }),
                                    ov: ov,
                                  ),
                                  const SizedBox(width: 2),
                                  _MiniCircleIconBtn(
                                    icon: Symbols.chevron_right,
                                    onTap: () => setState(() {
                                      _totpIndex =
                                          (_totpIndex + 1) % totpItems.length;
                                    }),
                                    ov: ov,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                totpCodeFormatted,
                                style: OpenVaultTheme.monoStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  color: rawTotpCode == null
                                      ? ov.onSurfaceVariant
                                      : ov.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _CopyPillButton(
                          label: _totpCopied
                              ? (l10n.homeCopied)
                              : (l10n.homeCopy),
                          copied: _totpCopied,
                          onTap: rawTotpCode == null
                              ? null
                              : () => _triggerTotpCopy(activeTotp, rawTotpCode),
                          ov: ov,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );

            final quickGenTile = Container(
              constraints: const BoxConstraints(minHeight: 144),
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
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(OvRadius.xl),
                child: InkWell(
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                  onTap: () => context.push('/generator'),
                  child: Padding(
                    padding: const EdgeInsets.all(OvSpacing.gutterMd),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Container(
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
                                  _contextTab == _HomeContextTab.finance
                                      ? (l10n.homePIN)
                                      : (_contextTab == _HomeContextTab.alerts
                                            ? (l10n.homeNew)
                                            : (l10n.homeQuickGen)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        fontSize: 11,
                                        color: ov.primary,
                                      ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: ov.successSoft,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Symbols.verified_user,
                                size: 14,
                                fill: 1.0,
                                color: ov.success,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _contextTab == _HomeContextTab.finance
                                        ? (l10n.home6DigitRandom)
                                        : (l10n.homeRandom),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: ov.onSurfaceVariant),
                                  ),
                                ),
                                _MiniCircleIconBtn(
                                  icon: Symbols.refresh,
                                  onTap: () => setState(() {
                                    _quickGenPassword = _generateQuickPassword(
                                      digitsOnly:
                                          _contextTab ==
                                          _HomeContextTab.finance,
                                    );
                                  }),
                                  ov: ov,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            SyntaxColoredPasswordText(
                              password: _quickGenPassword,
                              fontSize: 14.5,
                              maxLines: 1,
                            ),
                          ],
                        ),
                        _CopyPillButton(
                          label: _genCopied
                              ? (l10n.homeCopied)
                              : (l10n.homeCopy),
                          copied: _genCopied,
                          onTap: () => _triggerGenCopy(l10n),
                          ov: ov,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );

            final bentoSection =
                (!showFavTile && !showTotpTile && !showQuickGenTile)
                ? null
                : OvEntrance(
                    key: const ValueKey('home-entrance-bento'),
                    index: 4,
                    child: (() {
                      final rightTiles = <Widget>[
                        for (final id in homeLayout.order)
                          if (id == HomeWidgetId.liveTotp && showTotpTile)
                            totpTile
                          else if (id == HomeWidgetId.quickGenerator &&
                              showQuickGenTile)
                            quickGenTile,
                      ];
                      if (showFavTile && rightTiles.isNotEmpty) {
                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 7, child: favCard),
                              const SizedBox(width: OvSpacing.gutterMd),
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (
                                      var i = 0;
                                      i < rightTiles.length;
                                      i++
                                    ) ...[
                                      if (i > 0)
                                        const SizedBox(
                                          height: OvSpacing.gutterMd,
                                        ),
                                      Expanded(child: rightTiles[i]),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      if (showFavTile) return IntrinsicHeight(child: favCard);
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < rightTiles.length; i++) ...[
                            if (i > 0)
                              const SizedBox(width: OvSpacing.gutterMd),
                            Expanded(child: rightTiles[i]),
                          ],
                        ],
                      );
                    })(),
                  );

            final frequentSection =
                !(cfg.showFrequent &&
                    homeLayout.isEnabled(HomeWidgetId.frequent))
                ? null
                : OvEntrance(
                    key: const ValueKey('home-entrance-frequent'),
                    index: 6,
                    child: Container(
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLowest.withValues(
                          alpha: 0.78,
                        ),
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
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(
                                      Symbols.trending_up,
                                      size: 18,
                                      color: ov.primary,
                                    ),
                                    const SizedBox(width: OvSpacing.gutterSm),
                                    Flexible(
                                      child: Text(
                                        l10n.homeFrequentlyUsed,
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
                              _buildCollapseToggle(
                                ov: ov,
                                l10n: l10n,
                                expanded: _frequentExpanded,
                                onTap: () => setState(
                                  () => _frequentExpanded = !_frequentExpanded,
                                ),
                              ),
                            ],
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: _frequentExpanded
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const SizedBox(
                                        height: OvSpacing.gutterMd,
                                      ),
                                      if (frequentItems.isEmpty)
                                        Text(
                                          l10n.homeNoFrequentItemsYet,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: ov.onSurfaceVariant,
                                              ),
                                        )
                                      else
                                        _buildFrequentGrid(frequentItems, ov),
                                    ],
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  );

            final recentSection =
                !homeLayout.isEnabled(HomeWidgetId.recentActivity)
                ? null
                : OvEntrance(
                    key: const ValueKey('home-entrance-recent'),
                    index: 5,
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLowest.withValues(
                          alpha: 0.78,
                        ),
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
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              OvSpacing.gutterLg,
                              OvSpacing.gutterLg,
                              OvSpacing.gutterLg,
                              OvSpacing.gutterSm,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Icon(
                                        Symbols.schedule,
                                        size: 18,
                                        color: ov.primary,
                                      ),
                                      const SizedBox(width: OvSpacing.gutterSm),
                                      Flexible(
                                        child: Text(
                                          l10n.homeRecentActivity,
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
                                _buildCollapseToggle(
                                  ov: ov,
                                  l10n: l10n,
                                  expanded: _recentExpanded,
                                  onTap: () => setState(
                                    () => _recentExpanded = !_recentExpanded,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: _recentExpanded
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (topRecent.isEmpty)
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            OvSpacing.gutterLg,
                                            0,
                                            OvSpacing.gutterLg,
                                            OvSpacing.gutterLg,
                                          ),
                                          child: Text(
                                            l10n.vaultEmptyTitle,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  color: ov.onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      for (
                                        var i = 0;
                                        i < topRecent.length;
                                        i++
                                      ) ...[
                                        if (i > 0)
                                          Divider(
                                            height: 1,
                                            color: ov.outlineVariant.withValues(
                                              alpha: 0.40,
                                            ),
                                          ),
                                        _buildRecentRow(
                                          topRecent[i],
                                          vault,
                                          ov,
                                        ),
                                      ],
                                    ],
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  );

            for (final id in homeLayout.order) {
              Widget? w;
              switch (id) {
                case HomeWidgetId.securityScore:
                  w = heroSection;
                case HomeWidgetId.quickSearch:
                  w = searchSection;
                case HomeWidgetId.favorites:
                case HomeWidgetId.liveTotp:
                case HomeWidgetId.quickGenerator:
                  if (!bentoAdded) {
                    bentoAdded = true;
                    w = bentoSection;
                  }
                case HomeWidgetId.frequent:
                  w = frequentSection;
                case HomeWidgetId.recentActivity:
                  w = recentSection;
              }
              if (w != null) {
                sections.add(const SizedBox(height: OvSpacing.gutterLg));
                sections.add(w);
              }
            }
            return sections;
          })(),

          // ── Centered Customize Home Text Link (HOME_BENTO.html L810-815) ──
          const SizedBox(height: OvSpacing.gutterLg),
          OvEntrance(
            key: const ValueKey('home-entrance-customize'),
            index: 7,
            child: Center(
              child: InkWell(
                borderRadius: BorderRadius.circular(OvRadius.full),
                onTap: () => showCustomizeHomeSheet(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: OvSpacing.gutterXs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Symbols.dashboard_customize,
                        size: 18,
                        color: ov.onSurfaceVariant,
                      ),
                      const SizedBox(width: OvSpacing.gutterXs),
                      Flexible(
                        child: Text(
                          l10n.homeCustomizeTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: ov.onSurfaceVariant),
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
    );
  }

  Widget _buildFavBentoRow({
    required VaultItem item,
    required OpenVaultThemeTokens ov,
    required bool isAlertMode,
  }) {
    final isCopied = _copiedFavItemId == item.id;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(OvRadius.sm),
            onTap: () => context.push('/items/detail/${item.id}'),
            child: Row(
              children: [
                BrandAvatar(
                  title: item.name,
                  customIconBase64: item.ovIcon,
                  domain: item.primaryDomain,
                  fallbackIcon: item.kind.icon,
                  preferKindIcon: item.kind != VaultItemKind.login,
                  size: 32,
                  tintColor: isAlertMode ? ov.errorContainer : null,
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      Text(
                        item.subtitleL10n(context.l10n),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: OvSpacing.gutterXs),
        Material(
          color: isAlertMode
              ? ov.error.withValues(alpha: 0.10)
              : ov.surfaceContainerLow,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: isAlertMode
                ? () => context.push('/watchtower')
                : () => _triggerFavCopy(item),
            child: SizedBox(
              width: 32,
              height: 32,
              child: Icon(
                isAlertMode
                    ? Symbols.lock_reset
                    : (isCopied ? Symbols.check : Symbols.content_copy),
                size: 15,
                color: isAlertMode
                    ? ov.error
                    : (isCopied ? ov.success : ov.primary),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Drops duplicate entries for the Home widgets: same id, or
  /// identical-looking ciphers stored under different ids (e.g. created
  /// or imported twice). Keeps the newest revision of each and the
  /// original position. Display only — vault data itself is untouched.
  List<VaultItem> _dedupeHomeItems(List<VaultItem> items) {
    final byKey = <String, VaultItem>{};
    for (final item in items) {
      final keys = <String>[
        if (item.id.isNotEmpty) 'id:${item.id}',
        [
          item.kind.wireId,
          item.name.trim().toLowerCase(),
          (item.username ?? '').trim().toLowerCase(),
          item.primaryDomain ?? '',
          (item.identityEmail ?? '').trim().toLowerCase(),
          if (item.cardNumber != null && item.cardNumber!.length >= 4)
            item.cardNumber!.substring(item.cardNumber!.length - 4),
        ].join('|'),
      ];
      VaultItem? existing;
      for (final key in keys) {
        existing = byKey[key];
        if (existing != null) break;
      }
      if (existing == null) {
        for (final key in keys) {
          byKey[key] = item;
        }
      } else if ((item.revisionDate ?? '').compareTo(
            existing.revisionDate ?? '',
          ) >
          0) {
        // Newer copy wins; repoint every key of the old copy to it.
        for (final entry in byKey.entries.toList()) {
          if (identical(entry.value, existing)) {
            byKey[entry.key] = item;
          }
        }
        for (final key in keys) {
          byKey[key] = item;
        }
      }
    }
    final seen = <VaultItem>{};
    return [
      for (final item in byKey.values)
        if (seen.add(item)) item,
    ];
  }

  /// Collapse/expand toggle for a Home widget header: flat circular
  /// button, no outline border; chevron points down when expanded and
  /// rotates to point right when collapsed.
  Widget _buildCollapseToggle({
    required OpenVaultThemeTokens ov,
    required AppLocalizations l10n,
    required bool expanded,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: expanded ? (l10n.homeCollapse) : (l10n.homeExpand),
      child: Material(
        color: ov.surfaceContainerLow.withValues(alpha: 0.80),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: AnimatedRotation(
              turns: expanded ? 0 : -0.25,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              child: Icon(
                Symbols.keyboard_arrow_down,
                size: 20,
                color: ov.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFrequentGrid(List<VaultItem> items, OpenVaultThemeTokens ov) {
    Widget tileFor(int index) {
      final item = items[index];
      final badgeBg = switch (index) {
        0 => ov.primaryContainer,
        1 => ov.errorContainer,
        2 => ov.successSoft,
        _ => ov.primary,
      };
      final iconData = item.kind.icon;

      return Material(
        color: ov.surfaceContainerLow.withValues(alpha: 0.80),
        borderRadius: BorderRadius.circular(OvRadius.standard),
        child: InkWell(
          borderRadius: BorderRadius.circular(OvRadius.standard),
          onTap: () => context.push('/items/detail/${item.id}'),
          child: Padding(
            padding: const EdgeInsets.all(OvSpacing.gutterSm),
            child: Row(
              children: [
                BrandAvatar(
                  title: item.name,
                  customIconBase64: item.ovIcon,
                  domain: item.primaryDomain,
                  fallbackIcon: iconData,
                  preferKindIcon: item.kind != VaultItemKind.login,
                  size: 32,
                  tintColor: badgeBg,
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
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      Text(
                        item.subtitleL10n(context.l10n),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: ov.onSurfaceVariant),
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

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: tileFor(0)),
            const SizedBox(width: OvSpacing.gutterSm),
            Expanded(
              child: items.length > 1 ? tileFor(1) : const SizedBox.shrink(),
            ),
          ],
        ),
        if (items.length > 2) ...[
          const SizedBox(height: OvSpacing.gutterSm),
          Row(
            children: [
              Expanded(child: tileFor(2)),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: items.length > 3 ? tileFor(3) : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildRecentRow(
    VaultItem item,
    VaultState vault,
    OpenVaultThemeTokens ov,
  ) {
    final tag = item.kind.labelL10n(context.l10n);
    return InkWell(
      onTap: () => _openRecentDetailModal(item, vault),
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
              preferKindIcon: item.kind != VaultItemKind.login,
              size: 36,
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
                    _formatRecentTimestamp(item.revisionDate, context.l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: OvSpacing.gutterSm),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterSm,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: ov.surfaceContainerLow,
                borderRadius: BorderRadius.circular(OvRadius.full),
              ),
              child: Text(
                tag,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: ov.primary),
              ),
            ),
            const SizedBox(width: OvSpacing.gutterXs),
            Icon(Symbols.chevron_right, size: 18, color: ov.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _ModalDetailRow extends StatelessWidget {
  const _ModalDetailRow({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterMd,
        vertical: OvSpacing.gutterSm,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: ov.onSurfaceVariant),
          ),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: value),
          ),
        ],
      ),
    );
  }
}

class _MiniCircleIconBtn extends StatelessWidget {
  const _MiniCircleIconBtn({
    required this.icon,
    required this.onTap,
    required this.ov,
  });

  final IconData icon;
  final VoidCallback onTap;
  final OpenVaultThemeTokens ov;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ov.surfaceContainerLow,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 20,
          height: 20,
          child: Icon(icon, size: 13, color: ov.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _CopyPillButton extends StatelessWidget {
  const _CopyPillButton({
    required this.label,
    required this.copied,
    required this.onTap,
    required this.ov,
  });

  final String label;
  final bool copied;
  final VoidCallback? onTap;
  final OpenVaultThemeTokens ov;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Opacity(
      opacity: disabled ? 0.45 : 1.0,
      child: Material(
        color: copied ? ov.primaryContainer : ov.surfaceContainerLow,
        borderRadius: BorderRadius.circular(OvRadius.full),
        child: InkWell(
          borderRadius: BorderRadius.circular(OvRadius.full),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  copied ? Symbols.check : Symbols.content_copy,
                  size: 14,
                  color: copied ? ov.onPrimary : ov.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: copied ? ov.onPrimary : ov.primary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniTotpRingPainter extends CustomPainter {
  const _MiniTotpRingPainter({
    required this.progress,
    required this.trackColor,
    required this.arcColor,
  });

  final double progress;
  final Color trackColor;
  final Color arcColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.5 - 2.0;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = trackColor,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = arcColor,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniTotpRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.arcColor != arcColor;
}

/// Hero wave painter. Both lines are built from [points] (real
/// per-category coverage from `_wavePointsFor`) and the dots are drawn at
/// those same coordinates, so markers always sit exactly on the lines.
class _HeroDualWavePainter extends CustomPainter {
  const _HeroDualWavePainter({
    required this.primaryColor,
    required this.secondaryColor,
    required this.riskColor,
    required this.gridColor,
    required this.haloStrokeColor,
    required this.points,
    required this.activePoint,
  });

  final Color primaryColor;
  final Color secondaryColor;
  final Color riskColor;
  final Color gridColor;
  final Color haloStrokeColor;
  final List<_WavePoint> points;
  final _WavePoint activePoint;

  /// Smooth (Catmull-Rom) path through [pts], extended flat to both edges
  /// so the fill reaches the card sides. The curve passes through every
  /// point in [pts] — exactly where the dots are drawn.
  Path _smoothPath(List<Offset> pts, Size size) {
    final all = <Offset>[
      Offset(0, pts.first.dy),
      ...pts,
      Offset(size.width, pts.last.dy),
    ];
    double clampY(double y) => y.clamp(2.0, size.height - 2.0);
    final path = Path()..moveTo(all.first.dx, all.first.dy);
    for (var i = 0; i < all.length - 1; i++) {
      final p0 = i == 0 ? all[i] : all[i - 1];
      final p1 = all[i];
      final p2 = all[i + 1];
      final p3 = i + 2 < all.length ? all[i + 2] : all[i + 1];
      path.cubicTo(
        p1.dx + (p2.dx - p0.dx) / 6,
        clampY(p1.dy + (p2.dy - p0.dy) / 6),
        p2.dx - (p3.dx - p1.dx) / 6,
        clampY(p2.dy - (p3.dy - p1.dy) / 6),
        p2.dx,
        p2.dy,
      );
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || points.isEmpty) return;

    final w = size.width;
    final h = size.height;
    double sy(double y) => (y / 96.0) * h;

    // The exact data coordinates both lines and dots are drawn from.
    final primaryPts = [
      for (final p in points) Offset(p.xFrac * w, p.yFrac * h),
    ];
    final riskPts = [
      for (final p in points) Offset(p.xFrac * w, p.riskYFrac * h),
    ];

    // 1. Subtle Dashed Reference Lines (y = 22, 50, 78)
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    for (final yVal in const [22.0, 50.0, 78.0]) {
      final y = sy(yVal);
      for (double x = 0; x < w; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(math.min(w, x + 4), y), gridPaint);
      }
    }

    // 2. Back secondary wave: the same real series shifted down, so the
    // layered look never implies a second, invented trend.
    final backPts = [
      for (final pt in primaryPts)
        Offset(pt.dx, math.min(h - 4, pt.dy + h * 0.14)),
    ];
    final backPath = _smoothPath(backPts, size)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      backPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            secondaryColor.withValues(alpha: 0.45),
            secondaryColor.withValues(alpha: 0.04),
          ],
        ).createShader(Offset.zero & size),
    );

    // 3. Red needs-attention / risk wave: per-category issue share.
    final riskStrokePath = _smoothPath(riskPts, size);
    final riskFillPath = Path.from(riskStrokePath)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      riskFillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            riskColor.withValues(alpha: 0.16),
            riskColor.withValues(alpha: 0.01),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      riskStrokePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..color = riskColor.withValues(alpha: 0.82),
    );

    // 4. Front primary wave + crest stroke, through the data points.
    final primaryStrokePath = _smoothPath(primaryPts, size);
    final primaryFillPath = Path.from(primaryStrokePath)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      primaryFillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.65, 1.0],
          colors: [
            primaryColor.withValues(alpha: 0.34),
            secondaryColor.withValues(alpha: 0.14),
            primaryColor.withValues(alpha: 0.02),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      primaryStrokePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round
        ..color = primaryColor,
    );

    // 5. Milestone dots at the exact data points both paths were built
    // from, so each dot sits on its line.
    final dotPaint = Paint()..color = primaryColor.withValues(alpha: 0.35);
    for (final pt in primaryPts) {
      canvas.drawCircle(pt, 3.0, dotPaint);
    }
    final riskDotPaint = Paint()..color = riskColor.withValues(alpha: 0.45);
    for (final pt in riskPts) {
      canvas.drawCircle(pt, 2.5, riskDotPaint);
    }

    // 6. Active Vertical Highlight Line + Risk & Security Glowing Points
    final ax = activePoint.xFrac * w;
    final ay = activePoint.yFrac * h;
    final ary = activePoint.riskYFrac * h;

    final vertPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.22)
      ..strokeWidth = 1.5;
    for (double y = ay; y < h; y += 6) {
      canvas.drawLine(Offset(ax, y), Offset(ax, math.min(h, y + 3)), vertPaint);
    }

    // Glowing Risk Point
    canvas.drawCircle(
      Offset(ax, ary),
      7.0,
      Paint()..color = riskColor.withValues(alpha: 0.16),
    );
    canvas.drawCircle(Offset(ax, ary), 3.5, Paint()..color = riskColor);
    canvas.drawCircle(
      Offset(ax, ary),
      3.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = haloStrokeColor,
    );

    // Glowing Primary Security Point
    canvas.drawCircle(
      Offset(ax, ay),
      10.0,
      Paint()..color = primaryColor.withValues(alpha: 0.16),
    );
    canvas.drawCircle(Offset(ax, ay), 5.0, Paint()..color = primaryColor);
    canvas.drawCircle(
      Offset(ax, ay),
      5.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = haloStrokeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _HeroDualWavePainter oldDelegate) {
    if (oldDelegate.primaryColor != primaryColor ||
        oldDelegate.secondaryColor != secondaryColor ||
        oldDelegate.riskColor != riskColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.haloStrokeColor != haloStrokeColor ||
        oldDelegate.activePoint.xFrac != activePoint.xFrac ||
        oldDelegate.activePoint.yFrac != activePoint.yFrac ||
        oldDelegate.activePoint.riskYFrac != activePoint.riskYFrac ||
        oldDelegate.points.length != points.length) {
      return true;
    }
    for (var i = 0; i < points.length; i++) {
      final a = oldDelegate.points[i];
      final b = points[i];
      if (a.xFrac != b.xFrac ||
          a.yFrac != b.yFrac ||
          a.riskYFrac != b.riskYFrac) {
        return true;
      }
    }
    return false;
  }
}
