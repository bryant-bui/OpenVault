import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/api_client.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/account_avatar.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/matte_content_card.dart';
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/syntax_password_text.dart';
import '../../core/widgets/tour_coachmark_overlay.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import 'home_customize_sheet.dart';
import '../../core/widgets/ov_icon.dart';

enum _HomeContextTab { overview, work, personal, finance, folder }

enum _ChartPeriod { week, month, quarter, year }

/// Full Monday-Sunday axis for the Week chart. Future days keep their
/// labels/ticks, but no data point is created for them.
List<String> homeWatchtowerWeekAxisLabels({required bool vietnamese}) =>
    vietnamese
    ? const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']
    : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// X position within the full axis, independent of how many real
/// data points exist so far (for example, only Monday on Monday).
double homeWatchtowerChartXFraction(int index, int axisSlots) =>
    axisSlots <= 1 ? 0.5 : 0.04 + index * (0.92 / (axisSlots - 1));

class _HomeContextConfig {
  const _HomeContextConfig({
    required this.subtitle,
    required this.eyebrow,
    required this.score,
    required this.unit,
    required this.delta,
    required this.deltaIsPositive,
    required this.badge,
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
    required this.label,
    required this.axisLabel,
    required this.issues,
    required this.total,
    required this.month,
    required this.year,
  });

  final double xFrac;
  final double yFrac;
  final double riskYFrac;
  final int score;
  final String delta;
  final bool deltaPositive;
  final String badge;
  final String tooltipLabel;

  /// Period label shown while this point is selected on the chart.
  final String label;
  final String axisLabel;

  /// Exact findings needing action in this month (red line).
  final int issues;
  final int total;
  final int month;
  final int year;
}

class HomeBentoScreen extends ConsumerStatefulWidget {
  const HomeBentoScreen({super.key});

  @override
  ConsumerState<HomeBentoScreen> createState() => _HomeBentoScreenState();
}

class _HomeBentoScreenState extends ConsumerState<HomeBentoScreen> {
  final ScrollController _homeScrollController = ScrollController();
  _HomeContextTab _contextTab = _HomeContextTab.overview;
  String? _selectedFolderId;
  bool _recentExpanded = true;
  bool _frequentExpanded = true;
  bool _widgetExpandTouched = false;
  int _totpIndex = 0;
  int _favPage = 0;
  int _scrubIndex = 999;
  bool _hasScrubbed = false;
  int _chartYear = DateTime.now().year;
  // Watchtower chart opens on the current week by default
  // (Bùi 2026-12-20).
  _ChartPeriod _chartPeriod = _ChartPeriod.week;
  bool _isRescanningHero = false;
  double _avatarDragX = 0;
  bool _avatarDragging = false;
  bool _avatarThresholdHit = false;
  bool _justCheckedHero = false;
  Map<String, List<WatchtowerMonthlySnapshot>> _monthlyHistoryByScope =
      const {};
  final Map<String, String> _monthlyHistoryRecordSignatures = {};

  /// History scope for the selected Home filter. Folder scopes key
  /// on the folder id, so a rename keeps its series and a deleted
  /// folder's series is never shown for another folder.
  String get _watchtowerScopeKey => switch (_contextTab) {
    _HomeContextTab.overview => 'overview',
    _HomeContextTab.work => 'work',
    _HomeContextTab.personal => 'personal',
    _HomeContextTab.finance => 'finance',
    _HomeContextTab.folder => 'folder:${_selectedFolderId ?? ''}',
  };

  String? _copiedFavItemId;
  bool _totpCopied = false;
  bool _avatarSettingsTipDismissed = false;
  bool _avatarSettingsTipPending = false;
  bool _homePrefsLoaded = false;

  Timer? _totpTicker;
  Timer? _favCopyTimer;
  Timer? _totpCopyTimer;
  Timer? _rescanTimer1;
  Timer? _rescanTimer2;
  int _remainingSeconds = 30;

  @override
  void initState() {
    super.initState();
    TourTargets.registerScrollController('home-scroll', _homeScrollController);
    _loadWidgetExpandState();
    _loadMonthlyHistory();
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
    TourTargets.unregisterScrollController(
      'home-scroll',
      _homeScrollController,
    );
    _homeScrollController.dispose();
    _totpTicker?.cancel();
    _favCopyTimer?.cancel();
    _totpCopyTimer?.cancel();
    _rescanTimer1?.cancel();
    _rescanTimer2?.cancel();
    super.dispose();
  }

  int _computeRemaining() {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return 30 - (nowSec % 30);
  }

  Future<void> _loadWidgetExpandState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        if (!_widgetExpandTouched) {
          _recentExpanded = prefs.getBool('ov_home_recent_expanded') ?? true;
          _frequentExpanded =
              prefs.getBool('ov_home_frequent_expanded') ?? true;
        }
        _avatarSettingsTipDismissed =
            prefs.getBool('ov_home_avatar_settings_tip_seen') ?? false;
        _avatarSettingsTipPending =
            prefs.getBool('ov_home_avatar_settings_tip_pending') ?? false;
        _homePrefsLoaded = true;
      });
      if (!ref.read(authStateProvider).mobileTourSeen &&
          !_avatarSettingsTipDismissed &&
          !_avatarSettingsTipPending) {
        _avatarSettingsTipPending = true;
        await prefs.setBool('ov_home_avatar_settings_tip_pending', true);
      }
    } catch (_) {}
  }

  bool _loadingWatchtowerState = false;

  Future<void> _loadMonthlyHistory() async {
    if (_loadingWatchtowerState) return;
    _loadingWatchtowerState = true;
    try {
      final repo = ref.read(vaultStateProvider.notifier);
      // Persisted last-scan results (breached/phishing/passkey/TOTP
      // aggregates) must load with Home, not only when the Watchtower
      // page opens — otherwise the alert slides show a stale dash
      // after login. This reads local storage only; no HIBP/network
      // scan runs on unlock.
      await repo.loadWatchtowerScanState();
      await repo.loadWatchtowerMonthlyHistory();
      if (!mounted) return;
      setState(() {
        _monthlyHistoryByScope = {
          for (final scope in const ['overview', 'work', 'personal', 'finance'])
            scope: repo.watchtowerMonthlyHistoryFor(scope),
          _watchtowerScopeKey: repo.watchtowerMonthlyHistoryFor(
            _watchtowerScopeKey,
          ),
        };
      });
    } finally {
      _loadingWatchtowerState = false;
    }
  }

  /// Persists the current month's aggregate for [scopeKey] only.
  /// Each Home filter keeps its own series (score/issues/logins),
  /// so Công việc never inherits Tổng quan's red line.
  void _recordMonthlyHistory(
    WatchtowerSummary summary, {
    required String scopeKey,
  }) {
    if (summary.totalLogins <= 0) return;
    final now = DateTime.now();
    final signature =
        '${now.year}-${now.month}:${summary.score}:'
        '${summary.totalIssues}:${summary.totalLogins}';
    if (_monthlyHistoryRecordSignatures[scopeKey] == signature) return;
    _monthlyHistoryRecordSignatures[scopeKey] = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final repo = ref.read(vaultStateProvider.notifier);
      await repo.recordWatchtowerMonthlySnapshot(summary, scopeKey: scopeKey);
      if (!mounted) return;
      final history = repo.watchtowerMonthlyHistoryFor(scopeKey);
      final previous = _monthlyHistoryByScope[scopeKey] ?? const [];
      if (history.length != previous.length ||
          history.lastOrNull?.score != previous.lastOrNull?.score ||
          history.lastOrNull?.totalIssues != previous.lastOrNull?.totalIssues) {
        setState(() {
          _monthlyHistoryByScope = {
            ..._monthlyHistoryByScope,
            scopeKey: history,
          };
        });
      }
    });
  }

  void _toggleRecentExpanded() {
    _widgetExpandTouched = true;
    setState(() => _recentExpanded = !_recentExpanded);
    SharedPreferences.getInstance()
        .then(
          (prefs) => prefs.setBool('ov_home_recent_expanded', _recentExpanded),
        )
        .catchError((_) => false);
  }

  void _toggleFrequentExpanded() {
    _widgetExpandTouched = true;
    setState(() => _frequentExpanded = !_frequentExpanded);
    SharedPreferences.getInstance()
        .then(
          (prefs) =>
              prefs.setBool('ov_home_frequent_expanded', _frequentExpanded),
        )
        .catchError((_) => false);
  }

  void _dismissAvatarSettingsTip() {
    if (_avatarSettingsTipDismissed) return;
    setState(() => _avatarSettingsTipDismissed = true);
    SharedPreferences.getInstance()
        .then((prefs) async {
          await prefs.setBool('ov_home_avatar_settings_tip_seen', true);
          await prefs.setBool('ov_home_avatar_settings_tip_pending', false);
        })
        .catchError((_) => null);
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
        _HomeContextTab.folder => l10n.vaultFolder,
      };

  void _selectContextTab(_HomeContextTab next, {String? folderId}) {
    if (_contextTab == next && _selectedFolderId == folderId) return;
    setState(() {
      _contextTab = next;
      _selectedFolderId = folderId;
      _favPage = 0;
      _hasScrubbed = false;
      _scrubIndex = 999;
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
      case _HomeContextTab.folder:
        // Any folder created in Vault appears here automatically:
        // the filter is the folder itself, matched by id.
        return active
            .where((i) => i.folderId == _selectedFolderId)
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
    String gradeFor(int p) {
      if (p >= 90) return l10n.homeExcellent;
      if (p >= 80) return l10n.homeScoreStrong;
      if (p >= 65) return l10n.homeFair;
      return l10n.homeWeak;
    }

    final hasLogins = watchtower.totalLogins > 0;
    // Uncapped points total (100 per healthy login, summed); the
    // grade still comes from the quality share behind it.
    final scoreLabel = hasLogins
        ? formatWatchtowerScore(watchtower.score, l10n.localeName)
        : '—';
    final scoreBadge = hasLogins
        ? gradeFor((watchtower.healthRatio * 100).round())
        : (l10n.homeNoDataYet);
    final tabItems = _filterItemsForTab(_contextTab, vault, watchtower);
    final contextTotp =
        tabItems.where((i) => i.hasTotp).firstOrNull ??
        (_contextTab == _HomeContextTab.overview && totpItems.isNotEmpty
            ? totpItems[_totpIndex % totpItems.length]
            : null);
    switch (_contextTab) {
      case _HomeContextTab.overview:
        return _HomeContextConfig(
          subtitle: l10n.homeCountItemsProtected(active.length),
          eyebrow: l10n.homeSecurityScore,
          score: scoreLabel,
          unit: l10n.watchtowerPoints,
          delta: '',
          deltaIsPositive: true,
          badge: scoreBadge,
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
        return _HomeContextConfig(
          subtitle: l10n.homeCountWorkItems(tabItems.length),
          eyebrow: l10n.homeWorkSecurity,
          score: scoreLabel,
          unit: l10n.watchtowerPoints,
          delta: '',
          deltaIsPositive: true,
          badge: scoreBadge,
          searchHint: l10n.homeSearchSSHAPIKeyGitHub,
          cardIcon: Symbols.star,
          cardIconColor: ov.warning,
          cardTitle: l10n.homeWork,
          items: tabItems,
          totpItem: contextTotp,
          showFrequent: true,
        );

      case _HomeContextTab.personal:
        return _HomeContextConfig(
          subtitle: l10n.homeCountPersonalItems(tabItems.length),
          eyebrow: l10n.homePersonalSecurity,
          score: scoreLabel,
          unit: l10n.watchtowerPoints,
          delta: '',
          deltaIsPositive: true,
          badge: scoreBadge,
          searchHint: l10n.homeSearchGmailWiFiDocs,
          cardIcon: Symbols.star,
          cardIconColor: ov.warning,
          cardTitle: l10n.homePersonal,
          items: tabItems,
          totpItem: contextTotp,
          showFrequent: true,
        );

      case _HomeContextTab.finance:
        return _HomeContextConfig(
          subtitle: l10n.homeCountFinanceItems(tabItems.length),
          eyebrow: l10n.homeFinanceProtection,
          score: scoreLabel,
          unit: l10n.watchtowerPoints,
          delta: '',
          deltaIsPositive: true,
          badge: scoreBadge,
          searchHint: l10n.homeSearchBankCardsWallets,
          cardIcon: Symbols.account_balance,
          cardIconColor: ov.primary,
          cardTitle: l10n.homeFinance,
          items: tabItems,
          totpItem: contextTotp,
          showFrequent: true,
        );

      case _HomeContextTab.folder:
        final folderName =
            vault.folders
                .where((f) => f.id == _selectedFolderId)
                .firstOrNull
                ?.name ??
            l10n.vaultFolder;
        return _HomeContextConfig(
          subtitle: l10n.homeCountFolderItems(tabItems.length, folderName),
          eyebrow: folderName,
          score: scoreLabel,
          unit: l10n.watchtowerPoints,
          delta: '',
          deltaIsPositive: true,
          badge: scoreBadge,
          searchHint: l10n.homeSearchPasswordsTwoFa,
          cardIcon: Symbols.folder_open,
          cardIconColor: ov.primary,
          cardTitle: folderName,
          items: tabItems,
          totpItem: contextTotp,
          showFrequent: true,
        );
    }
  }

  /// Smart-alert slides for the two hero footer tiles: the six
  /// Watchtower comprehensive-check categories, in Watchtower order,
  /// with plain counts. Categories that only a remote/phishing scan
  /// can know stay null (shown as '—') until that scan has run —
  /// never a fake zero.
  List<_AlertSlide> _alertSlidesFor(
    WatchtowerSummary watchtower,
    AppLocalizations l10n,
    OpenVaultThemeTokens ov, {
    required bool remoteScanned,
    required bool phishingScanned,
  }) {
    _AlertSlide slide(
      IconData icon,
      String label,
      int? count,
      Color severity,
    ) => _AlertSlide(
      icon: icon,
      label: label,
      count: count,
      color: count == null
          ? ov.onSurfaceVariant
          : (count > 0 ? severity : ov.success),
    );
    return [
      slide(
        Symbols.phishing,
        l10n.homeAlertPhishingShort,
        phishingScanned ? watchtower.phishingCount : null,
        ov.error,
      ),
      slide(
        Symbols.verified_user,
        l10n.homeAlertBreachedShort,
        remoteScanned ? watchtower.breachedCount : null,
        ov.error,
      ),
      slide(
        Symbols.password,
        l10n.homeAlertWeakShort,
        watchtower.weakCount,
        ov.error,
      ),
      slide(
        Symbols.content_copy,
        l10n.homeAlertReusedShort,
        watchtower.reusedCount,
        ov.warning,
      ),
      slide(
        Symbols.phonelink_lock,
        l10n.homeAlertEnable2FaShort,
        remoteScanned ? watchtower.missingTotpCount : null,
        ov.warning,
      ),
      slide(
        Symbols.passkey,
        l10n.homeAlertPasskeyShort,
        remoteScanned ? watchtower.missingPasskeyCount : null,
        ov.primary,
      ),
    ];
  }

  /// Urgent slides for the 'Cần xử lý' hero tile: the exact
  /// findings Watchtower lists under 'Cần xử lý ngay', one slide
  /// per affected account/issue — not a copy of the comprehensive
  /// categories on the neighbouring tile.
  List<_AlertSlide> _urgentSlidesFor(
    WatchtowerSummary watchtower,
    AppLocalizations l10n,
    OpenVaultThemeTokens ov,
  ) {
    return [
      for (final finding in watchtower.findings)
        _AlertSlide(
          icon: switch (finding.kind) {
            WatchtowerIssueKind.missingTotp => Symbols.phonelink_lock,
            WatchtowerIssueKind.missingPasskey => Symbols.passkey,
            WatchtowerIssueKind.phishingRisk => Symbols.phishing,
            WatchtowerIssueKind.breachedPassword => Symbols.verified_user,
            WatchtowerIssueKind.reusedPassword => Symbols.content_copy,
            WatchtowerIssueKind.weakPassword => Symbols.password,
          },
          label: switch (finding.kind) {
            WatchtowerIssueKind.weakPassword => l10n.homeAlertWeakShort,
            WatchtowerIssueKind.reusedPassword => l10n.homeAlertReusedShort,
            WatchtowerIssueKind.breachedPassword => l10n.homeAlertBreachedShort,
            WatchtowerIssueKind.missingTotp => l10n.homeAlertEnable2FaShort,
            WatchtowerIssueKind.missingPasskey => l10n.homeAlertPasskeyShort,
            WatchtowerIssueKind.phishingRisk => l10n.homeAlertPhishingShort,
          },
          count: 1,
          value: finding.itemName,
          color: switch (finding.kind) {
            WatchtowerIssueKind.reusedPassword ||
            WatchtowerIssueKind.missingTotp => ov.warning,
            WatchtowerIssueKind.missingPasskey => ov.primary,
            _ => ov.error,
          },
        ),
    ];
  }

  static String _monthShortLabel(int month, String localeName) {
    if (localeName.toLowerCase().startsWith('vi')) return 'T$month';
    const labels = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return labels[(month - 1).clamp(0, 11)];
  }

  String _chartPeriodLabel(_ChartPeriod period, AppLocalizations l10n) {
    return switch (period) {
      _ChartPeriod.week => l10n.homeChartPeriodWeek,
      _ChartPeriod.month => l10n.homeChartPeriodMonth,
      _ChartPeriod.quarter => l10n.homeChartPeriodQuarter,
      _ChartPeriod.year => l10n.homeChartPeriodYear,
    };
  }

  IconData _chartPeriodIcon(_ChartPeriod period) {
    // Distinct silhouettes per scale: seven day columns, a month
    // grid, a quarter slice, and the yearly cycle.
    return switch (period) {
      _ChartPeriod.week => Symbols.view_week,
      _ChartPeriod.month => Symbols.calendar_month,
      _ChartPeriod.quarter => Symbols.pie_chart,
      _ChartPeriod.year => Symbols.event_repeat,
    };
  }

  List<String> _chartAxisLabels(
    List<_WavePoint> points,
    AppLocalizations l10n,
  ) {
    if (_chartPeriod == _ChartPeriod.week) {
      return homeWatchtowerWeekAxisLabels(
        vietnamese: l10n.localeName.toLowerCase().startsWith('vi'),
      );
    }
    return [for (final point in points) point.axisLabel];
  }

  /// Watchtower timeline for the selected period filter.
  ///
  /// Blue is the total Watchtower score; red is the exact number of
  /// findings needing action. Week plots Monday through today on a
  /// full Monday-Sunday axis, month
  /// January through the current month of the selected year, quarter
  /// the quarters of that year, and year every year with data. Past
  /// points are backfilled from item creation/revision dates, real
  /// recorded snapshots override the estimate, and the current point
  /// always uses the live summary. Everything is scoped to the
  /// selected Home filter: blue score, red issues, tooltip and the
  /// selected point all describe the same folder/category, and a
  /// scope with zero issues draws a flat red line at zero.
  List<_WavePoint> _wavePointsFor(
    WatchtowerSummary current,
    AppLocalizations l10n, {
    required String scopeKey,
    required Set<String>? onlyItemIds,
  }) {
    final now = DateTime.now();
    final repo = ref.read(vaultStateProvider.notifier);
    final vi = l10n.localeName.toLowerCase().startsWith('vi');

    WatchtowerMonthlySnapshot? recordedWhere(
      bool Function(WatchtowerMonthlySnapshot) test,
    ) {
      WatchtowerMonthlySnapshot? best;
      final recordedSeries =
          _monthlyHistoryByScope[scopeKey] ??
          repo.watchtowerMonthlyHistoryFor(scopeKey);
      for (final snapshot in recordedSeries) {
        if (!test(snapshot)) continue;
        if (best == null || snapshot.recordedAt.isAfter(best.recordedAt)) {
          best = snapshot;
        }
      }
      return best;
    }

    final specs =
        <
          ({
            DateTime cutoff,
            String label,
            String badge,
            String axisLabel,
            WatchtowerMonthlySnapshot? recorded,
            bool live,
          })
        >[];

    switch (_chartPeriod) {
      case _ChartPeriod.week:
        // Current calendar week, one real point per weekday from
        // Monday through today. Future days appear only on the axis;
        // no point or line is invented for them.
        final today = DateTime(now.year, now.month, now.day);
        final monday = today.subtract(Duration(days: now.weekday - 1));
        final shortLabels = homeWatchtowerWeekAxisLabels(vietnamese: vi);
        const viLong = [
          'Thứ 2',
          'Thứ 3',
          'Thứ 4',
          'Thứ 5',
          'Thứ 6',
          'Thứ 7',
          'Chủ nhật',
        ];
        const enLong = [
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
          'Saturday',
          'Sunday',
        ];
        for (var i = 0; i < now.weekday; i++) {
          final start = monday.add(Duration(days: i));
          final cutoff = start.add(const Duration(days: 1));
          final badge = shortLabels[i];
          final day = start.day.toString().padLeft(2, '0');
          final month = start.month.toString().padLeft(2, '0');
          specs.add((
            cutoff: cutoff,
            label: '${vi ? viLong[i] : enLong[i]} · $day/$month/${start.year}',
            badge: badge,
            axisLabel: badge,
            recorded: recordedWhere(
              (s) =>
                  !s.recordedAt.isBefore(start) &&
                  s.recordedAt.isBefore(cutoff),
            ),
            live: i == now.weekday - 1,
          ));
        }
      case _ChartPeriod.month:
        final year = _chartYear;
        final lastMonth = year == now.year ? now.month : 12;
        for (var month = 1; month <= lastMonth; month++) {
          specs.add((
            cutoff: DateTime(year, month + 1, 1),
            label: l10n.homeChartMonthYear(month, year),
            badge: _monthShortLabel(month, l10n.localeName),
            axisLabel: _monthShortLabel(month, l10n.localeName),
            recorded: recordedWhere((s) => s.year == year && s.month == month),
            live: year == now.year && month == now.month,
          ));
        }
      case _ChartPeriod.quarter:
        final year = _chartYear;
        final lastQuarter = year == now.year ? ((now.month - 1) ~/ 3) + 1 : 4;
        for (var quarter = 1; quarter <= lastQuarter; quarter++) {
          final firstMonth = (quarter - 1) * 3 + 1;
          specs.add((
            cutoff: DateTime(year, firstMonth + 3, 1),
            label: l10n.homeChartQuarterLabel(quarter, year),
            badge: 'Q$quarter',
            axisLabel: 'Q$quarter',
            recorded: recordedWhere(
              (s) =>
                  s.year == year &&
                  s.month >= firstMonth &&
                  s.month < firstMonth + 3,
            ),
            live: year == now.year && quarter == lastQuarter,
          ));
        }
      case _ChartPeriod.year:
        final years = repo.watchtowerChartYearsFor(
          scopeKey: scopeKey,
          onlyItemIds: onlyItemIds,
        );
        for (final year in years.isEmpty ? [now.year] : years) {
          specs.add((
            cutoff: DateTime(year + 1, 1, 1),
            label: l10n.homeChartYearLabel(year),
            badge: '$year',
            axisLabel: '$year',
            recorded: recordedWhere((s) => s.year == year),
            live: year == now.year,
          ));
        }
    }

    final summaries = repo.watchtowerBackfillSummaries([
      for (final spec in specs) spec.cutoff,
    ], onlyItemIds: onlyItemIds);

    // Chart band: 100% sits at y=16/96, 0% at y=80/96. Blue uses
    // score/maxScore so the uncapped total stays comparable when the
    // vault grows. Red is scaled to the busiest point shown (dual
    // axis): findings-per-login put 3 issues among ~150 logins at 2%
    // of the band, i.e. glued to the axis and invisible. Any point
    // with issues lifts at least 18% of the band so the red wave
    // always reads; the tooltip and legend keep the exact count.
    double yFor(double share) => (80 - share.clamp(0.0, 1.0) * 64) / 96;

    final values = <({int score, int issues, int total, double health})>[
      for (var i = 0; i < specs.length; i++)
        if (specs[i].live && current.totalLogins > 0)
          (
            score: current.score,
            issues: current.totalIssues,
            total: current.totalLogins,
            health: current.healthRatio,
          )
        else if (specs[i].recorded != null)
          (
            score: specs[i].recorded!.score,
            issues: specs[i].recorded!.totalIssues,
            total: specs[i].recorded!.totalLogins,
            health: specs[i].recorded!.healthRatio,
          )
        else
          (
            score: summaries[i].score,
            issues: summaries[i].totalIssues,
            total: summaries[i].totalLogins,
            health: summaries[i].healthRatio,
          ),
    ];
    final maxIssues = values.fold<int>(
      0,
      (peak, v) => v.issues > peak ? v.issues : peak,
    );
    double riskShare(int issues) => issues <= 0
        ? 0
        : 0.18 + 0.62 * (maxIssues <= 0 ? 0 : issues / maxIssues);
    final axisSlots = _chartPeriod == _ChartPeriod.week ? 7 : specs.length;
    double xFor(int index) => homeWatchtowerChartXFraction(index, axisSlots);

    return [
      for (var i = 0; i < specs.length; i++)
        () {
          final value = values[i];
          final scoreText = formatWatchtowerScore(value.score, l10n.localeName);
          return _WavePoint(
            xFrac: xFor(i),
            yFrac: yFor(value.health),
            riskYFrac: yFor(riskShare(value.issues)),
            score: value.score,
            delta: value.issues == 0
                ? l10n.homeAllClearWave
                : l10n.homeIssuesToFix(value.issues),
            deltaPositive: value.issues == 0,
            badge: specs[i].badge,
            tooltipLabel: value.total <= 0
                ? l10n.homeNoLoginAccountsYet
                : l10n.homeChartScoreIssues(scoreText, value.issues),
            label: specs[i].label,
            axisLabel: specs[i].axisLabel,
            issues: value.issues,
            total: value.total,
            // Point index + 1: the painter treats consecutive values
            // as one connected segment for every period filter.
            month: i + 1,
            year: specs[i].cutoff.year,
          );
        }(),
    ];
  }

  /// Human-readable byte size (B/KB/MB/GB/TB), locale decimal mark.
  String _formatStorageBytes(int bytes, String locale) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    var value = bytes / 1024;
    var unit = units.first;
    for (final u in units) {
      unit = u;
      if (value < 1024 || u == units.last) break;
      value /= 1024;
    }
    var text = value >= 100
        ? value.round().toString()
        : value.toStringAsFixed(1);
    if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
    if (locale.startsWith('vi')) text = text.replaceAll('.', ',');
    return '$text $unit';
  }

  /// Storage tile tap: informational breakdown sheet (Vault+ documents /
  /// vault data / backups) with concise count descriptions and no
  /// bottom actions (Bùi 2026-12-19). Swipe down or tap outside to close.
  void _showStorageDetail(ServerStorageUsage? usage) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    Widget row(IconData icon, String label, int bytes, String? sub) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            OvIcon(
              icon,
              size: 22,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (sub != null)
                    Text(
                      sub,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              _formatStorageBytes(bytes, locale),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
    }

    ovShowModalBottomSheet<void>(
      context: context,
      title: l10n.homeServerStorage,
      isScrollControlled: true,
      backgroundColor: context.ov.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (usage == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    l10n.homeStorageError,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else ...[
                row(
                  Symbols.cloud,
                  l10n.homeStorageTotal,
                  usage.totalBytes,
                  null,
                ),
                const OvSheetDivider(),
                row(
                  Symbols.folder,
                  l10n.homeStorageDocuments,
                  usage.documentsBytes,
                  l10n.homeStorageDocumentCount(usage.documentCount),
                ),
                const OvSheetDivider(),
                row(
                  Symbols.lock,
                  l10n.homeStorageVaultData,
                  usage.vaultBytes,
                  l10n.homeStorageItemCount(usage.vaultItemCount),
                ),
                const OvSheetDivider(),
                row(
                  Symbols.backup,
                  l10n.homeStorageBackups,
                  usage.backupsBytes,
                  l10n.homeStorageBackupCount(usage.backupCount),
                ),
              ],
            ],
          ),
        ),
      ),
    );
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
        _scrubIndex = 999;
        _hasScrubbed = false;
      });
      _rescanTimer2 = Timer(const Duration(milliseconds: 1400), () {
        if (!mounted) return;
        setState(() => _justCheckedHero = false);
      });
    });
  }

  void _snapWaveToX(
    double dx,
    double width,
    List<_WavePoint> points, {
    bool toggle = false,
  }) {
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
      // Tapping the already-selected point again returns to the total.
      // 999 is the "latest point" sentinel used after filter changes.
      final currentIdx = _scrubIndex.clamp(0, points.length - 1);
      if (toggle && _hasScrubbed && currentIdx == bestIdx) {
        _hasScrubbed = false;
      } else {
        _scrubIndex = bestIdx;
        _hasScrubbed = true;
      }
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
                                    child: OvIcon(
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
                                          child: OvIcon(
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
                                          OvIcon(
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
                                          OvIcon(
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
    // Lock clears the in-memory scan state; if Home stayed mounted
    // across lock/unlock, reload the persisted results once items
    // are back instead of leaving the alert slides on a dash.
    if (vault.activeItems.isNotEmpty &&
        !ref.read(vaultStateProvider.notifier).watchtowerScanStateLoaded &&
        !_loadingWatchtowerState) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadMonthlyHistory();
      });
    }
    final clipboard = ref.watch(clipboardCountdownProvider);
    final homeLayout = ref.watch(homeLayoutProvider);
    final storageAsync = ref.watch(serverStorageProvider);
    final globalWatchtower = ref
        .read(vaultStateProvider.notifier)
        .computeWatchtower();
    // Score, wave and tiles follow the selected filter category.
    // Tổng quan is the whole-vault view.
    final categoryIds = switch (_contextTab) {
      _HomeContextTab.overview => null,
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
    // Timeline follows the selected filter scope, exactly like the
    // headline score, tiles and alerts. Tổng quan also keeps its
    // whole-vault series fresh while another scope is selected.
    _recordMonthlyHistory(globalWatchtower, scopeKey: 'overview');
    if (_watchtowerScopeKey != 'overview') {
      _recordMonthlyHistory(watchtower, scopeKey: _watchtowerScopeKey);
    }
    final wavePoints = _wavePointsFor(
      watchtower,
      l10n,
      scopeKey: _watchtowerScopeKey,
      onlyItemIds: categoryIds,
    );
    final activePoint = wavePoints[_scrubIndex.clamp(0, wavePoints.length - 1)];

    // Hero footer smart alerts (both tiles): comprehensive-check
    // categories for the selected filter tab. All-zero (and fully
    // scanned) shows the green all-clear state instead of a carousel.
    final wtRepo = ref.read(vaultStateProvider.notifier);
    final alertSlides = _alertSlidesFor(
      watchtower,
      l10n,
      ov,
      remoteScanned: wtRepo.watchtowerRemoteScanned,
      phishingScanned: wtRepo.watchtowerPhishingScanned,
    );
    final alertAllClear = alertSlides.every((slide) => slide.count == 0);
    // 'Cần xử lý' tile mirrors Watchtower's 'Cần xử lý ngay' list.
    final urgentSlides = _urgentSlidesFor(watchtower, l10n, ov);
    final urgentAllClear = urgentSlides.isEmpty;

    // Headline number: current total score normally; while a month
    // is selected it shows that month's total Watchtower score.
    // Tapping the point again, or switching tab, returns to current.
    final displayedScoreValue = _hasScrubbed
        ? activePoint.score
        : watchtower.score;
    final displayedEyebrow = _hasScrubbed ? activePoint.label : cfg.eyebrow;
    final displayedUnit = cfg.unit;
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

    // Favorites pagination is computed inside the card from its real
    // available height (LayoutBuilder), so the rows always fill the
    // card instead of a fixed count leaving empty space.
    final screenH = MediaQuery.sizeOf(context).height;
    final listItems = cfg.items;

    // 2FA Tile values
    final totpItems = vault.totpItems;
    final activeTotp =
        cfg.totpItem ??
        (totpItems.isEmpty ? null : totpItems[_totpIndex % totpItems.length]);
    final rawTotpCode = _totpCodeFor(activeTotp);
    final totpCodeFormatted = rawTotpCode == null
        ? '— —'
        : _formatTotp(rawTotpCode);

    // Frequent & Recent (6 each). Dedupe first so a duplicated
    // vault entry never shows twice in the same widget.
    final homeItems = _dedupeHomeItems(vault.activeItems);

    // Frequent keeps the deduped vault order; recent is newest first.
    final frequentItems = homeItems.take(6).toList(growable: false);
    final recentSorted = List<VaultItem>.from(homeItems)
      ..sort((a, b) => (b.revisionDate ?? '').compareTo(a.revisionDate ?? ''));
    final topRecent = recentSorted.take(6).toList(growable: false);

    // Every non-default folder gets its own Home filter pill, so a
    // folder created in Vault shows up here without extra setup.
    // The three default folders already have fixed tabs above.
    final defaultFolderIds = <String>{};
    for (final aliases in const [
      ['công việc', 'work'],
      ['cá nhân', 'personal'],
      ['tài chính', 'finance'],
    ]) {
      final match = vault.folders
          .where((f) => aliases.contains(f.name.trim().toLowerCase()))
          .firstOrNull;
      if (match != null) defaultFolderIds.add(match.id);
    }
    final extraFolders = vault.folders
        .where((f) => !defaultFolderIds.contains(f.id))
        .toList(growable: false);
    // If the selected folder was renamed it stays selected (matched
    // by id); if it was deleted, fall back to Tổng quan.
    if (_contextTab == _HomeContextTab.folder &&
        !vault.folders.any((f) => f.id == _selectedFolderId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _selectContextTab(_HomeContextTab.overview);
      });
    }

    return SafeArea(
      bottom: false,
      child: ListView(
        controller: _homeScrollController,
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
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            'assets/images/openvault_logo.png',
                            width: 40,
                            height: 40,
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Flexible(
                            child: Text(
                              l10n.appName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Material(
                      key: TourTargets.key('account-autofill-swipe-left'),
                      color: ov.surfaceContainerLowest.withValues(alpha: 0.80),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      elevation: 0,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        onTap: () {
                          _dismissAvatarSettingsTip();
                          context.push('/settings');
                        },
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(OvRadius.full),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Swipe avatar left->right to lock.
                              // Avatar follows the finger; past the
                              // 56px threshold (haptic) releasing
                              // locks, releasing early springs back.
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onHorizontalDragStart: (_) => setState(() {
                                  _avatarDragging = true;
                                  _avatarThresholdHit = false;
                                }),
                                onHorizontalDragUpdate: (d) {
                                  final next = (_avatarDragX + d.delta.dx)
                                      .clamp(0.0, 72.0);
                                  if (next >= 56 && !_avatarThresholdHit) {
                                    _avatarThresholdHit = true;
                                    ovHapticMedium();
                                  }
                                  setState(() => _avatarDragX = next);
                                },
                                onHorizontalDragEnd: (_) {
                                  final shouldLock = _avatarDragX >= 56;
                                  setState(() {
                                    _avatarDragging = false;
                                    _avatarDragX = 0;
                                    _avatarThresholdHit = false;
                                  });
                                  if (shouldLock) {
                                    ref
                                        .read(authStateProvider.notifier)
                                        .lockVault();
                                  }
                                },
                                onHorizontalDragCancel: () => setState(() {
                                  _avatarDragging = false;
                                  _avatarDragX = 0;
                                  _avatarThresholdHit = false;
                                }),
                                child: AnimatedContainer(
                                  duration: _avatarDragging
                                      ? Duration.zero
                                      : const Duration(milliseconds: 280),
                                  curve: Curves.easeOutBack,
                                  transform: Matrix4.translationValues(
                                    _avatarDragX,
                                    0,
                                    0,
                                  ),
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      AccountAvatar(
                                        email: auth.email,
                                        displayName: profileName,
                                        avatarBase64: auth.avatarBase64,
                                        size: 32,
                                      ),
                                      Positioned(
                                        right: -3,
                                        bottom: -3,
                                        child: Container(
                                          width: 14,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: ov.primaryContainer,
                                            shape: BoxShape.circle,
                                          ),
                                          child: OvIcon(
                                            Symbols.lock,
                                            size: 9,
                                            color: ov.onPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              // Fade the name + swipe hint out as the
                              // avatar drags right, so the moving avatar
                              // never overlaps visible text. The hint
                              // fades first (gone halfway to the 56px
                              // lock threshold); the whole column is
                              // gone at the threshold. Layout size is
                              // kept, so the pill does not jump, and the
                              // fade back matches the avatar spring.
                              AnimatedOpacity(
                                duration: _avatarDragging
                                    ? Duration.zero
                                    : const Duration(milliseconds: 280),
                                curve: Curves.easeOut,
                                opacity: (1 - _avatarDragX / 56).clamp(
                                  0.0,
                                  1.0,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 110,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        profileName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: ov.onSurface),
                                      ),
                                      AnimatedOpacity(
                                        duration: _avatarDragging
                                            ? Duration.zero
                                            : const Duration(milliseconds: 280),
                                        curve: Curves.easeOut,
                                        opacity: (1 - _avatarDragX / 28).clamp(
                                          0.0,
                                          1.0,
                                        ),
                                        child: Text(
                                          l10n.homeSwipeToLock,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                fontSize: 9,
                                                color: ov.onSurfaceVariant,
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
                      ),
                    ),
                  ],
                ),
                // First-login hint for a new account: the avatar is
                // the Settings entry point. Shown once until tapped
                // or dismissed; existing accounts that already saw
                // the mobile tour never see it (Bùi 2026-12-20).
                if (_homePrefsLoaded &&
                    auth.mobileTourSeen &&
                    _avatarSettingsTipPending &&
                    !_avatarSettingsTipDismissed) ...[
                  const SizedBox(height: OvSpacing.gutterSm),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 28),
                          child: Transform.rotate(
                            angle: 0.7853981633974483,
                            child: Container(
                              width: 10,
                              height: 10,
                              color: ov.accentSurface,
                            ),
                          ),
                        ),
                        Material(
                          color: ov.accentSurface,
                          borderRadius: BorderRadius.circular(14),
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              _dismissAvatarSettingsTip();
                              context.push('/settings');
                            },
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  OvIcon(
                                    Symbols.settings,
                                    size: 17,
                                    color: ov.onPrimary,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      l10n.homeAvatarSettingsTip,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: ov.onPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: l10n.settingsClose,
                                    visualDensity: VisualDensity.compact,
                                    onPressed: _dismissAvatarSettingsTip,
                                    icon: OvIcon(
                                      Symbols.close,
                                      size: 17,
                                      color: ov.onPrimary,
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
                ],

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
            child: TourTarget(
              id: 'context-filters',
              child: SingleChildScrollView(
                key: const Key('home-context-tabs'),
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.hardEdge,
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    for (var idx = 0; idx < 4; idx++) ...[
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
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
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
                    for (final folder in extraFolders) ...[
                      const SizedBox(width: OvSpacing.gutterSm),
                      Builder(
                        builder: (context) {
                          final selected =
                              _contextTab == _HomeContextTab.folder &&
                              _selectedFolderId == folder.id;
                          return Material(
                            color: selected
                                ? ov.primaryContainer
                                : ov.surfaceContainerLowest.withValues(
                                    alpha: 0.78,
                                  ),
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                              onTap: () => _selectContextTab(
                                _HomeContextTab.folder,
                                folderId: folder.id,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OvSpacing.gutterLg,
                                  vertical: OvSpacing.gutterSm,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  folder.name,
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
                  OvIcon(Symbols.timer, size: 18, color: ov.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.clipboardClearIn(
                        clipboard.label ?? '',
                        clipboard.remainingSeconds,
                      ),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: ov.primary,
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
                  OvIcon(Symbols.sync_problem, color: ov.error),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Text(
                      l10n.vaultConflictTitle,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: ov.onErrorContainer),
                    ),
                  ),
                  const OvIcon(Symbols.chevron_right),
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
                      key: TourTargets.key('security-score-watchtower'),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLowest.withValues(
                          alpha: 0.90,
                        ),
                        borderRadius: BorderRadius.circular(OvRadius.xl),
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
                                        displayedEyebrow.toUpperCase(),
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
                                            OvCountUpText(
                                              // One-shot count-up on first
                                              // Home open (OvCountUpText
                                              // honours reduce-motion);
                                              // value changes animate
                                              // between total/category.
                                              value: displayedScoreValue,
                                              formatter: (v) =>
                                                  (!_hasScrubbed &&
                                                      watchtower.totalLogins ==
                                                          0)
                                                  ? '—'
                                                  : formatWatchtowerScore(
                                                      v,
                                                      l10n.localeName,
                                                    ),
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
                                              displayedUnit,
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
                                          child: OvIcon(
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
                                      color: ov.primaryContainer,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Expanded(
                                    child: _hasScrubbed
                                        ? Text(
                                            activePoint.tooltipLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium
                                                ?.copyWith(
                                                  color: ov.onSurface,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                          )
                                        : Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  l10n.homeChartTotalScore,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelMedium
                                                      ?.copyWith(
                                                        color:
                                                            ov.onSurfaceVariant,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(
                                                width: OvSpacing.gutterMd,
                                              ),
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: BoxDecoration(
                                                  color: ov.error,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(
                                                width: OvSpacing.gutterSm,
                                              ),
                                              Flexible(
                                                child: Text(
                                                  l10n.homeChartNeedsAction,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelMedium
                                                      ?.copyWith(
                                                        color:
                                                            ov.onSurfaceVariant,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                  // Period filter (week / month /
                                  // quarter / year) only — no separate
                                  // year row: the year already shows on
                                  // the button/chart and the Year period
                                  // covers past years (Bùi 2026-12-20).
                                  // Leading icon per row, hairline
                                  // dividers, no tick, strong drop
                                  // shadow so the menu stands out.
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Theme(
                                    data: Theme.of(context).copyWith(
                                      splashColor: Colors.transparent,
                                      highlightColor: Colors.transparent,
                                      hoverColor: Colors.transparent,
                                      dividerColor: ov.outlineVariant
                                          .withValues(alpha: 0.35),
                                    ),
                                    child: PopupMenuButton<String>(
                                      initialValue:
                                          'period:${_chartPeriod.name}',
                                      tooltip: _chartPeriodLabel(
                                        _chartPeriod,
                                        l10n,
                                      ),
                                      padding: EdgeInsets.zero,
                                      // Same system rule as every
                                      // dropdown: at most 5 rows
                                      // visible (5 x 44 + 4 dividers +
                                      // top menu padding), scroll for
                                      // the rest (Bùi 2026-12-20).
                                      constraints: const BoxConstraints(
                                        minWidth: 168,
                                        maxWidth: 196,
                                        maxHeight: 232,
                                      ),
                                      offset: const Offset(0, 34),
                                      // Stronger elevation plus a hairline
                                      // edge on every side: Material shadow
                                      // falls mostly downward, so the top
                                      // edge needs the border to separate
                                      // from content behind (Bùi 2026-12-20).
                                      elevation: 24,
                                      shadowColor: ov.shadow(0.42),
                                      color: ov.surfaceContainerLowest,
                                      surfaceTintColor: Colors.transparent,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                        side: BorderSide(
                                          color: ov.outlineVariant.withValues(
                                            alpha: 0.65,
                                          ),
                                        ),
                                      ),
                                      onSelected: (value) => setState(() {
                                        _chartPeriod = _ChartPeriod.values
                                            .byName(value.substring(7));
                                        // Month/quarter always show the
                                        // current year, already printed
                                        // on the button.
                                        _chartYear = DateTime.now().year;
                                        _hasScrubbed = false;
                                        _scrubIndex = 999;
                                      }),
                                      itemBuilder: (context) {
                                        PopupMenuItem<String> menuRow({
                                          required String value,
                                          required IconData icon,
                                          required String label,
                                          required bool selected,
                                        }) {
                                          return PopupMenuItem<String>(
                                            value: value,
                                            height: 44,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                            ),
                                            child: Row(
                                              children: [
                                                OvIcon(
                                                  icon,
                                                  size: 19,
                                                  color: selected
                                                      ? ov.primary
                                                      : ov.onSurfaceVariant,
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Text(
                                                    label,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelMedium
                                                        ?.copyWith(
                                                          color: selected
                                                              ? ov.primary
                                                              : ov.onSurface,
                                                          fontWeight: selected
                                                              ? FontWeight.w700
                                                              : FontWeight.w500,
                                                          fontFeatures: const [
                                                            FontFeature.tabularFigures(),
                                                          ],
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        }

                                        PopupMenuItem<String> divider() {
                                          return PopupMenuItem<String>(
                                            enabled: false,
                                            height: 1,
                                            padding: EdgeInsets.zero,
                                            child: Divider(
                                              height: 1,
                                              indent: 14,
                                              endIndent: 14,
                                              color: ov.outlineVariant
                                                  .withValues(alpha: 0.4),
                                            ),
                                          );
                                        }

                                        return [
                                          for (final (index, period)
                                              in _ChartPeriod
                                                  .values
                                                  .indexed) ...[
                                            if (index > 0) divider(),
                                            menuRow(
                                              value: 'period:${period.name}',
                                              icon: _chartPeriodIcon(period),
                                              label: _chartPeriodLabel(
                                                period,
                                                l10n,
                                              ),
                                              selected: period == _chartPeriod,
                                            ),
                                          ],
                                        ];
                                      },
                                      child: Container(
                                        height: 24,
                                        padding: const EdgeInsets.only(
                                          left: 8,
                                          right: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: ov.primaryContainer.withValues(
                                            alpha: 0.08,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.full,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            OvIcon(
                                              _chartPeriodIcon(_chartPeriod),
                                              size: 14,
                                              color: ov.primary,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              switch (_chartPeriod) {
                                                _ChartPeriod.week =>
                                                  l10n.homeChartPeriodWeek,
                                                _ChartPeriod.month =>
                                                  '${l10n.homeChartPeriodMonth} $_chartYear',
                                                _ChartPeriod.quarter =>
                                                  '${l10n.homeChartPeriodQuarter} $_chartYear',
                                                _ChartPeriod.year =>
                                                  l10n.homeChartPeriodYear,
                                              },
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: ov.primary,
                                                    fontSize: 11.5,
                                                    height: 1,
                                                    letterSpacing: 0.2,
                                                    fontWeight: FontWeight.w600,
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                            const SizedBox(width: 1),
                                            OvIcon(
                                              Symbols.arrow_drop_down,
                                              size: 15,
                                              color: ov.primary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_hasScrubbed) ...[
                                    const SizedBox(width: OvSpacing.gutterSm),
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
                                  toggle: true,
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
                                  height: 112,
                                  child: TweenAnimationBuilder<double>(
                                    // Replay the draw-in when the underlying
                                    // category data changes (tab/filter),
                                    // not while scrubbing between points.
                                    key: ValueKey(
                                      '$_watchtowerScopeKey:'
                                      '${_chartPeriod.name}:$_chartYear:'
                                      '${wavePoints.map((p) => '${p.label}:${p.score}/${p.issues}').join(',')}',
                                    ),
                                    tween: Tween(begin: 0, end: 1),
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : const Duration(milliseconds: 900),
                                    curve: Curves.easeOutCubic,
                                    builder: (context, progress, _) {
                                      final chartWidth = constraints.maxWidth;
                                      const tooltipWidth = 184.0;
                                      final tooltipLeft =
                                          (activePoint.xFrac * chartWidth -
                                                  tooltipWidth / 2)
                                              .clamp(
                                                8.0,
                                                (chartWidth - tooltipWidth - 8)
                                                    .clamp(8.0, chartWidth),
                                              );
                                      final pointY = activePoint.yFrac * 112;
                                      final tooltipTop = pointY < 52
                                          ? (pointY + 14).clamp(4.0, 30.0)
                                          : (pointY - 70).clamp(4.0, 30.0);
                                      return Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Positioned.fill(
                                            child: CustomPaint(
                                              painter: _HeroDualWavePainter(
                                                primaryColor:
                                                    ov.primaryContainer,
                                                secondaryColor:
                                                    ov.secondaryContainer,
                                                riskColor: ov.error,
                                                gridColor: ov.outlineVariant
                                                    .withValues(alpha: 0.45),
                                                haloStrokeColor:
                                                    ov.surfaceContainerLowest,
                                                points: wavePoints,
                                                activePoint: activePoint,
                                                monthLabels: _chartAxisLabels(
                                                  wavePoints,
                                                  l10n,
                                                ),
                                                labelColor: ov.onSurfaceVariant,
                                                progress: progress,
                                              ),
                                            ),
                                          ),
                                          // Clear touch tooltip: what the
                                          // category is, how many accounts
                                          // pass (blue) and what still needs
                                          // fixing (red).
                                          AnimatedPositioned(
                                            duration: const Duration(
                                              milliseconds: 220,
                                            ),
                                            curve: Curves.easeOutCubic,
                                            left: tooltipLeft,
                                            top: tooltipTop,
                                            width: tooltipWidth,
                                            child: AnimatedOpacity(
                                              duration: const Duration(
                                                milliseconds: 180,
                                              ),
                                              opacity: _hasScrubbed ? 1 : 0,
                                              child: IgnorePointer(
                                                child: Semantics(
                                                  label:
                                                      activePoint.tooltipLabel,
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 10,
                                                          vertical: 8,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: ov.inverseSurface,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            12,
                                                          ),
                                                    ),
                                                    child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Container(
                                                              width: 8,
                                                              height: 8,
                                                              decoration:
                                                                  BoxDecoration(
                                                                    color: ov
                                                                        .primaryContainer,
                                                                    shape: BoxShape
                                                                        .circle,
                                                                  ),
                                                            ),
                                                            const SizedBox(
                                                              width: 6,
                                                            ),
                                                            Expanded(
                                                              child: Text(
                                                                activePoint
                                                                    .label,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style:
                                                                    Theme.of(
                                                                      context,
                                                                    ).textTheme.labelMedium?.copyWith(
                                                                      color: ov
                                                                          .inverseOnSurface,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w700,
                                                                    ),
                                                              ),
                                                            ),
                                                            Text(
                                                              activePoint.badge
                                                                  .split(' ')
                                                                  .first,
                                                              style: Theme.of(context)
                                                                  .textTheme
                                                                  .labelMedium
                                                                  ?.copyWith(
                                                                    color: ov
                                                                        .inverseOnSurface,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    fontFeatures:
                                                                        const [
                                                                          FontFeature.tabularFigures(),
                                                                        ],
                                                                  ),
                                                            ),
                                                          ],
                                                        ),
                                                        const SizedBox(
                                                          height: 3,
                                                        ),
                                                        Text(
                                                          activePoint
                                                              .tooltipLabel,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: Theme.of(context)
                                                              .textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                                color: ov
                                                                    .inverseOnSurface
                                                                    .withValues(
                                                                      alpha:
                                                                          0.85,
                                                                    ),
                                                                fontFeatures:
                                                                    const [
                                                                      FontFeature.tabularFigures(),
                                                                    ],
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),

                          // 2 Integrated Footer Sub-Tiles
                          Container(
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLowest.withValues(
                                alpha: 0.90,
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
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _SmartAlertTile(
                                      slides: urgentSlides,
                                      allClear: urgentAllClear,
                                      allClearTitle:
                                          l10n.watchtowerNeedsActionNow,
                                      allClearBody: l10n.watchtowerAllStable,
                                      startIndex: 0,
                                      onTap: () => context.push('/watchtower'),
                                    ),
                                  ),
                                  VerticalDivider(
                                    width: 1,
                                    color: ov.outlineVariant.withValues(
                                      alpha: 0.40,
                                    ),
                                  ),
                                  Expanded(
                                    child: _SmartAlertTile(
                                      slides: alertSlides,
                                      allClear: alertAllClear,
                                      allClearTitle:
                                          l10n.watchtowerComprehensiveAudit,
                                      allClearBody: l10n.homeZeroIssues,
                                      hideAllClearCheck: true,
                                      emphasizeCount: true,
                                      startIndex: 0,
                                      onTap: () => context.push('/watchtower'),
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
                      key: TourTargets.key('search-swipe-right'),
                      children: [
                        Material(
                          color: ov.primaryContainer,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => context.push('/generator'),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(shape: BoxShape.circle),
                              alignment: Alignment.center,
                              child: OvIcon(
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
                                ),
                                child: Row(
                                  children: [
                                    OvIcon(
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
                                      icon: OvIcon(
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
              key: TourTargets.key('favorites-2fa'),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: ov.surfaceContainerLowest.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(OvRadius.xl),
              ),
              // Rows/page follows the card's actual height: however
              // tall the bento row is, Favorites fills it with as
              // many rows as fit (swipe for the next page), instead
              // of a fixed count leaving a blank gap at the bottom.
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final cardHeight = constraints.hasBoundedHeight
                      ? constraints.maxHeight
                      : 320.0;
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(10) / 10;
                  // One row: two text lines + vertical padding/divider.
                  final rowHeight = 36 * textScale + 9;
                  final headerHeight =
                      OvSpacing.gutterMd + 24 * textScale + OvSpacing.gutterXs;
                  final footerHeight = 12 + 18 * textScale;
                  int rowsFor(double pagerHeight) =>
                      ((cardHeight -
                                  headerHeight -
                                  footerHeight -
                                  pagerHeight) /
                              rowHeight)
                          .floor()
                          .clamp(3, 8);
                  var favPageSize = rowsFor(12 + 20 * textScale);
                  if (listItems.length <= favPageSize) {
                    // No pager needed: reclaim its height for rows.
                    favPageSize = rowsFor(0);
                  }
                  final safePageCount = math.max(
                    1,
                    (listItems.length / favPageSize).ceil(),
                  );
                  final currentFavPage = _favPage.clamp(0, safePageCount - 1);
                  final pageItems = listItems.isEmpty
                      ? const <VaultItem>[]
                      : listItems.sublist(
                          currentFavPage * favPageSize,
                          math.min(
                            (currentFavPage + 1) * favPageSize,
                            listItems.length,
                          ),
                        );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => context.push('/favorites'),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            OvSpacing.gutterMd,
                            OvSpacing.gutterMd,
                            OvSpacing.gutterMd,
                            OvSpacing.gutterXs,
                          ),
                          child: Row(
                            children: [
                              OvIcon(
                                cfg.cardIcon,
                                size: 18,
                                color: cfg.cardIconColor,
                              ),
                              const SizedBox(width: OvSpacing.gutterXs),
                              Expanded(
                                child: Text(
                                  cfg.cardTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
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
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.full,
                                  ),
                                ),
                                child: Text(
                                  '${listItems.length}',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: ov.onSecondaryContainer,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: pageItems.isEmpty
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
                                    horizontal: OvSpacing.gutterMd,
                                  ),
                                  child: Column(
                                    children: [
                                      for (var i = 0; i < pageItems.length; i++)
                                        Expanded(
                                          child: Column(
                                            children: [
                                              if (i > 0)
                                                Divider(
                                                  height: 1,
                                                  color: ov.outlineVariant
                                                      .withValues(alpha: 0.35),
                                                ),
                                              Expanded(
                                                child: Center(
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          vertical: 4,
                                                        ),
                                                    child: _buildFavBentoRow(
                                                      item: pageItems[i],
                                                      ov: ov,
                                                      isAlertMode: false,
                                                    ),
                                                  ),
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
                                borderRadius: BorderRadius.circular(
                                  OvRadius.full,
                                ),
                                onTap: () {
                                  setState(() {
                                    _favPage =
                                        (currentFavPage + 1) % safePageCount;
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
                                      if (currentFavPage >=
                                          safePageCount - 1) ...[
                                        OvIcon(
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
                                        OvIcon(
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
                      // Footer Link Row: Xem tất cả
                      Material(
                        color: ov.surfaceContainerLowest,
                        child: InkWell(
                          onTap: () => context.push('/favorites'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterMd,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              border: Border(
                                top: BorderSide(
                                  color: ov.outlineVariant.withValues(
                                    alpha: 0.35,
                                  ),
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
                                OvIcon(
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
                  );
                },
              ),
            );

            final totpTile = Container(
              constraints: const BoxConstraints(minHeight: 116),
              decoration: BoxDecoration(
                color: ov.surfaceContainerLowest.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(OvRadius.xl),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(OvRadius.xl),
                child: InkWell(
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                  onTap: () => context.push('/totp'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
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
                                    ?.copyWith(
                                      fontSize: 11,
                                      color: ov.onSecondaryContainer,
                                    ),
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
                                      fontSize: 12,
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
                        const SizedBox(height: 2),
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
                        const SizedBox(height: 2),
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

            // Server storage tile (replaces the old 'Sắp hết hạn'
            // tile in this slot): real usage measured by the user's
            // server — Vault+ documents (R2) + encrypted vault
            // payloads (D1). Loading / local-mode / error states are
            // shown honestly; no placeholder numbers.
            Widget storageStateBody(IconData icon, String message) {
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OvIcon(icon, size: 26, color: ov.onPrimaryContainer),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: ov.onPrimaryContainer),
                  ),
                ],
              );
            }

            final storageTile = Container(
              constraints: const BoxConstraints(minHeight: 116),
              decoration: BoxDecoration(
                color: ov.accentSurface,
                borderRadius: BorderRadius.circular(OvRadius.xl),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(OvRadius.xl),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                    onTap: () => _showStorageDetail(storageAsync.asData?.value),
                    child: CustomPaint(
                      painter: _StorageRadarPainter(dotColor: ov.onPrimary),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.20),
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.lg,
                                    ),
                                  ),
                                  child: OvIcon(
                                    Symbols.cloud,
                                    size: 18,
                                    color: ov.onPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: storageAsync.when(
                                loading: () => Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: ov.onPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      l10n.homeStorageLoading,
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: ov.onPrimaryContainer,
                                          ),
                                    ),
                                  ],
                                ),
                                error: (error, _) => Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    storageStateBody(
                                      Symbols.cloud_off,
                                      l10n.homeStorageError,
                                    ),
                                    const SizedBox(height: 6),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                      onTap: () =>
                                          ref.invalidate(serverStorageProvider),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          l10n.homeStorageRetry,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(color: ov.onPrimary),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                data: (usage) {
                                  if (usage == null) {
                                    return storageStateBody(
                                      Symbols.cloud_off,
                                      l10n.homeStorageLocalMode,
                                    );
                                  }
                                  final quota = usage.documentsQuotaBytes;
                                  final quotaFraction = quota > 0
                                      ? (usage.documentsR2Bytes / quota).clamp(
                                          0.0,
                                          1.0,
                                        )
                                      : 0.0;
                                  return Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          _formatStorageBytes(
                                            usage.totalBytes,
                                            l10n.localeName,
                                          ),
                                          maxLines: 1,
                                          style: OpenVaultTheme.monoStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w700,
                                            color: ov.onPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Semantics(
                                        label: l10n.homeStorageUsedOfQuota(
                                          _formatStorageBytes(
                                            usage.documentsR2Bytes,
                                            l10n.localeName,
                                          ),
                                          _formatStorageBytes(
                                            quota,
                                            l10n.localeName,
                                          ),
                                        ),
                                        child: LayoutBuilder(
                                          builder: (context, constraints) {
                                            final pct = (quotaFraction * 100)
                                                .clamp(0, 100);
                                            final pctText = pct < 1 && pct > 0
                                                ? '<1%'
                                                : '${pct.round()}%';
                                            return ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    OvRadius.full,
                                                  ),
                                              child: Stack(
                                                children: [
                                                  Container(
                                                    height: 12,
                                                    color: ov.onPrimary
                                                        .withValues(
                                                          alpha: 0.25,
                                                        ),
                                                  ),
                                                  Container(
                                                    height: 12,
                                                    width:
                                                        constraints.maxWidth *
                                                        quotaFraction.clamp(
                                                          0.14,
                                                          1.0,
                                                        ),
                                                    color: ov.onPrimary,
                                                  ),
                                                  Positioned(
                                                    left: 6,
                                                    top: 0,
                                                    bottom: 0,
                                                    child: Center(
                                                      child: Text(
                                                        pctText,
                                                        style:
                                                            OpenVaultTheme.monoStyle(
                                                              fontSize: 8.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: ov
                                                                  .accentSurface,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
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
                      final rightTiles = <({HomeWidgetId id, Widget child})>[
                        for (final id in homeLayout.order)
                          if (id == HomeWidgetId.liveTotp && showTotpTile)
                            (id: id, child: totpTile)
                          else if (id == HomeWidgetId.quickGenerator &&
                              showQuickGenTile)
                            (id: id, child: storageTile),
                      ];
                      // Definite bento height (scaled with font size):
                      // Favorites fills it via LayoutBuilder. On the
                      // right, 2FA is only as tall as its content needs
                      // (Bùi 2026-12-19: it had too much empty space)
                      // and storage takes the remaining height, in
                      // whichever order the user arranged them.
                      final bentoTextScale =
                          MediaQuery.textScalerOf(context).scale(10) / 10;
                      final bentoHeight =
                          (screenH * 0.46).clamp(316.0, 384.0) *
                          bentoTextScale.clamp(1.0, 1.35);
                      final double totpHeight =
                          (128.0 * bentoTextScale.clamp(1.0, 1.35))
                              .clamp(
                                124.0,
                                math.max(
                                  124.0,
                                  bentoHeight - OvSpacing.gutterMd - 156.0,
                                ),
                              )
                              .toDouble();
                      if (showFavTile && rightTiles.isNotEmpty) {
                        return SizedBox(
                          height: bentoHeight,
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
                                      if (rightTiles.length == 1 ||
                                          rightTiles[i].id !=
                                              HomeWidgetId.liveTotp)
                                        Expanded(child: rightTiles[i].child)
                                      else
                                        SizedBox(
                                          height: totpHeight,
                                          child: rightTiles[i].child,
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      if (showFavTile) {
                        return SizedBox(height: bentoHeight, child: favCard);
                      }
                      // No Favorites: tiles sit side by side at their
                      // natural content height (IntrinsicHeight gives
                      // the storage tile's Expanded body a bound).
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < rightTiles.length; i++) ...[
                              if (i > 0)
                                const SizedBox(width: OvSpacing.gutterMd),
                              Expanded(child: rightTiles[i].child),
                            ],
                          ],
                        ),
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
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 320),
                      curve: Curves.easeInOutCubic,
                      padding: EdgeInsets.fromLTRB(
                        OvSpacing.gutterLg,
                        _frequentExpanded
                            ? OvSpacing.gutterLg
                            : OvSpacing.gutterMd,
                        OvSpacing.gutterLg,
                        _frequentExpanded
                            ? OvSpacing.gutterLg
                            : OvSpacing.gutterMd,
                      ),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLowest.withValues(
                          alpha: 0.78,
                        ),
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Whole header row toggles (Bùi 2026-12-20),
                          // not just the chevron button.
                          GestureDetector(
                            onTap: _toggleFrequentExpanded,
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      OvIcon(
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
                                  onTap: _toggleFrequentExpanded,
                                ),
                              ],
                            ),
                          ),
                          _buildExpandableBody(
                            expanded: _frequentExpanded,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: OvSpacing.gutterMd),
                                if (frequentItems.isEmpty)
                                  Text(
                                    l10n.homeNoFrequentItemsYet,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: ov.onSurfaceVariant),
                                  )
                                else
                                  _buildFrequentGrid(frequentItems, ov),
                              ],
                            ),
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
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AnimatedPadding(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 320),
                            curve: Curves.easeInOutCubic,
                            padding: EdgeInsets.fromLTRB(
                              OvSpacing.gutterLg,
                              _recentExpanded
                                  ? OvSpacing.gutterLg
                                  : OvSpacing.gutterMd,
                              OvSpacing.gutterLg,
                              _recentExpanded
                                  ? OvSpacing.gutterSm
                                  : OvSpacing.gutterMd,
                            ),
                            // Whole header row toggles (Bùi 2026-12-20).
                            child: GestureDetector(
                              onTap: _toggleRecentExpanded,
                              behavior: HitTestBehavior.opaque,
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        OvIcon(
                                          Symbols.schedule,
                                          size: 18,
                                          color: ov.primary,
                                        ),
                                        const SizedBox(
                                          width: OvSpacing.gutterSm,
                                        ),
                                        Flexible(
                                          child: Text(
                                            l10n.homeRecentActivity,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(height: 1.1),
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
                                    onTap: _toggleRecentExpanded,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          _buildExpandableBody(
                            expanded: _recentExpanded,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                for (var i = 0; i < topRecent.length; i++) ...[
                                  if (i > 0)
                                    Divider(
                                      height: 1,
                                      color: ov.outlineVariant.withValues(
                                        alpha: 0.40,
                                      ),
                                    ),
                                  _buildRecentRow(topRecent[i], vault, ov),
                                ],
                              ],
                            ),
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
                key: TourTargets.key('customize-quick-view'),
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
                      OvIcon(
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
                  tintColor: isAlertMode ? ov.iconChipBg : null,
                  foregroundColor: isAlertMode ? ov.iconChipFg : null,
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
              child: OvIcon(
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

  Widget _buildExpandableBody({required bool expanded, required Widget child}) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: expanded ? 1 : 0),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeInOutCubic,
      builder: (context, value, animatedChild) {
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: value,
            child: IgnorePointer(
              ignoring: value < 0.99,
              child: ExcludeSemantics(
                excluding: value < 0.01,
                child: Opacity(
                  opacity: (0.25 + 0.75 * value).clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, -8 * (1 - value)),
                    child: animatedChild,
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: child,
    );
  }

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
            padding: const EdgeInsets.all(4),
            child: AnimatedRotation(
              turns: expanded ? 0 : -0.25,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              curve: Curves.easeInOutCubic,
              child: OvIcon(
                Symbols.keyboard_arrow_down,
                size: 18,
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
        for (var row = 0; row * 2 < items.length; row++) ...[
          if (row > 0) const SizedBox(height: OvSpacing.gutterSm),
          Row(
            children: [
              Expanded(child: tileFor(row * 2)),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: items.length > row * 2 + 1
                    ? tileFor(row * 2 + 1)
                    : const SizedBox.shrink(),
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
            OvIcon(Symbols.chevron_right, size: 18, color: ov.onSurfaceVariant),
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
    return OvPressable(
      pressedScale: 0.88,
      child: Material(
        color: ov.surfaceContainerLow,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 20,
            height: 20,
            child: OvIcon(icon, size: 13, color: ov.onSurfaceVariant),
          ),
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
    return OvPressable(
      pressedScale: 0.95,
      child: Opacity(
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
                  OvSwitcher(
                    child: OvIcon(
                      copied ? Symbols.check : Symbols.content_copy,
                      key: ValueKey(copied),
                      size: 14,
                      color: copied ? ov.onPrimary : ov.primary,
                    ),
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

/// Monthly Watchtower timeline painter.
///
/// Blue is the total score, red is findings needing action.
/// Months run January through the current month (full year for
/// past years), backfilled from item dates.
class _HeroDualWavePainter extends CustomPainter {
  const _HeroDualWavePainter({
    required this.primaryColor,
    required this.secondaryColor,
    required this.riskColor,
    required this.gridColor,
    required this.haloStrokeColor,
    required this.points,
    required this.activePoint,
    required this.monthLabels,
    required this.labelColor,
    this.progress = 1,
  });

  /// Entrance draw-in 0..1: lines grow out of the flat midline and
  /// month dots pop in as the wave reaches them.
  final double progress;
  final Color primaryColor;
  final Color secondaryColor;
  final Color riskColor;
  final Color gridColor;
  final Color haloStrokeColor;
  final List<_WavePoint> points;
  final _WavePoint activePoint;
  final List<String> monthLabels;
  final Color labelColor;

  /// Smooth (Catmull-Rom) path through one consecutive-month segment.
  /// It deliberately does not extend to the card edges: before the
  /// first recorded month and after the current month there is no
  /// data to draw.
  Path _smoothPath(List<Offset> pts, Size size) {
    double clampY(double y) => y.clamp(2.0, size.height - 18.0);
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = i == 0 ? pts[i] : pts[i - 1];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      final p3 = i + 2 < pts.length ? pts[i + 2] : pts[i + 1];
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

  List<List<int>> _segments() {
    final segments = <List<int>>[];
    for (var i = 0; i < points.length; i++) {
      if (segments.isEmpty || points[i].month != points[i - 1].month + 1) {
        segments.add([i]);
      } else {
        segments.last.add(i);
      }
    }
    return segments;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || points.isEmpty) return;

    final w = size.width;
    final h = size.height;
    final chartBottom = h - 16;
    double sy(double y) => (y / 96.0) * chartBottom;

    final t = progress.clamp(0.0, 1.0);
    final midY = chartBottom * 48 / 96;
    double growY(double yFrac) => midY + (yFrac * chartBottom - midY) * t;
    final primaryPts = [
      for (final p in points) Offset(p.xFrac * w, growY(p.yFrac)),
    ];
    final riskPts = [
      for (final p in points) Offset(p.xFrac * w, growY(p.riskYFrac)),
    ];

    // Dashed reference lines + faint month ticks.
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    for (final yVal in const [22.0, 50.0, 78.0]) {
      final y = sy(yVal);
      for (double x = 0; x < w; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(math.min(w, x + 4), y), gridPaint);
      }
    }
    final tickPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.35)
      ..strokeWidth = 1.0;
    final monthCount = monthLabels.length;
    double monthX(int month) => monthCount <= 1
        ? w / 2
        : (0.04 + (month - 1) * (0.92 / (monthCount - 1))) * w;
    for (var month = 1; month <= monthCount; month++) {
      final x = monthX(month);
      canvas.drawLine(
        Offset(x, chartBottom - 4),
        Offset(x, chartBottom),
        tickPaint,
      );
    }

    // Red issues first, then blue total score on top. Each series is
    // drawn only across consecutive recorded months.
    for (final segment in _segments()) {
      if (segment.length < 2) continue;
      final riskSegment = [for (final i in segment) riskPts[i]];
      final riskPath = _smoothPath(riskSegment, size);
      final riskFill = Path.from(riskPath)
        ..lineTo(riskSegment.last.dx, chartBottom)
        ..lineTo(riskSegment.first.dx, chartBottom)
        ..close();
      canvas.drawPath(
        riskFill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              riskColor.withValues(alpha: 0.14),
              riskColor.withValues(alpha: 0.01),
            ],
          ).createShader(Offset.zero & size),
      );
      canvas.drawPath(
        riskPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round
          ..color = riskColor.withValues(alpha: 0.85),
      );

      final primarySegment = [for (final i in segment) primaryPts[i]];
      final primaryPath = _smoothPath(primarySegment, size);
      final primaryFill = Path.from(primaryPath)
        ..lineTo(primarySegment.last.dx, chartBottom)
        ..lineTo(primarySegment.first.dx, chartBottom)
        ..close();
      canvas.drawPath(
        primaryFill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.0, 0.65, 1.0],
            colors: [
              primaryColor.withValues(alpha: 0.30),
              secondaryColor.withValues(alpha: 0.12),
              primaryColor.withValues(alpha: 0.02),
            ],
          ).createShader(Offset.zero & size),
      );
      canvas.drawPath(
        primaryPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round
          ..color = primaryColor,
      );
      // Red stroke again on top: the blue area fill above is drawn
      // after the first red pass and washed it out (Bùi 2026-12-20).
      canvas.drawPath(
        riskPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = riskColor,
      );
    }

    // Month dots at the exact data points.
    for (var i = 0; i < primaryPts.length; i++) {
      final local = ((t - points[i].xFrac * 0.55) / 0.45).clamp(0.0, 1.0);
      if (local <= 0) continue;
      canvas.drawCircle(
        primaryPts[i],
        3.2 * local,
        Paint()..color = primaryColor.withValues(alpha: 0.55 * local),
      );
      canvas.drawCircle(
        riskPts[i],
        2.8 * local,
        Paint()..color = riskColor.withValues(alpha: 0.65 * local),
      );
    }

    // Active month highlight.
    final ax = activePoint.xFrac * w;
    final ay = growY(activePoint.yFrac);
    final ary = growY(activePoint.riskYFrac);
    final vertPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.22)
      ..strokeWidth = 1.5;
    for (double y = ay; y < chartBottom; y += 6) {
      canvas.drawLine(
        Offset(ax, y),
        Offset(ax, math.min(chartBottom, y + 3)),
        vertPaint,
      );
    }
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

    // Month axis labels. The selected month is blue and bold; future
    // months stay visible as the year's timeline but carry no point.
    for (var month = 1; month <= monthLabels.length; month++) {
      final isActive = month == activePoint.month;
      final painter = TextPainter(
        text: TextSpan(
          text: monthLabels[month - 1],
          style: TextStyle(
            color: isActive ? primaryColor : labelColor,
            fontSize: 9,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final x = monthX(month);
      painter.paint(
        canvas,
        Offset(
          (x - painter.width / 2).clamp(0.0, w - painter.width),
          h - painter.height - 1,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HeroDualWavePainter oldDelegate) {
    if (oldDelegate.primaryColor != primaryColor ||
        oldDelegate.secondaryColor != secondaryColor ||
        oldDelegate.riskColor != riskColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.haloStrokeColor != haloStrokeColor ||
        oldDelegate.labelColor != labelColor ||
        oldDelegate.activePoint.month != activePoint.month ||
        oldDelegate.activePoint.yFrac != activePoint.yFrac ||
        oldDelegate.activePoint.riskYFrac != activePoint.riskYFrac ||
        oldDelegate.progress != progress ||
        oldDelegate.points.length != points.length ||
        oldDelegate.monthLabels.join() != monthLabels.join()) {
      return true;
    }
    for (var i = 0; i < points.length; i++) {
      final a = oldDelegate.points[i];
      final b = points[i];
      if (a.month != b.month ||
          a.xFrac != b.xFrac ||
          a.yFrac != b.yFrac ||
          a.riskYFrac != b.riskYFrac) {
        return true;
      }
    }
    return false;
  }
}

class _StorageRadarPainter extends CustomPainter {
  const _StorageRadarPainter({required this.dotColor});
  final Color dotColor;
  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint();
    for (double y = 7; y < size.height; y += 14) {
      for (double x = 7; x < size.width; x += 14) {
        final fade = ((x / size.width) * 0.7 + 0.3).clamp(0.15, 0.9);
        dotPaint.color = dotColor.withValues(alpha: 0.13 * fade);
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }
    final center = Offset(size.width * 0.84, size.height * 0.49);
    for (final spec in [
      (r: 18.0, a: 0.06, fill: true),
      (r: 36.0, a: 0.16, fill: false),
      (r: 62.0, a: 0.12, fill: false),
      (r: 90.0, a: 0.08, fill: false),
    ]) {
      final paint = Paint()
        ..color = dotColor.withValues(alpha: spec.a)
        ..style = spec.fill ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawCircle(center, spec.r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StorageRadarPainter oldDelegate) =>
      dotColor != oldDelegate.dotColor;
}

/// One comprehensive-check category on a hero smart-alert tile.
/// [count] is null when that check has not scanned yet ('—').
class _AlertSlide {
  const _AlertSlide({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
    this.value,
  });

  final IconData icon;
  final String label;
  final int? count;
  final Color color;

  /// Headline text when it is not the plain count (urgent findings
  /// show the affected account name instead).
  final String? value;
}

/// Hero footer smart-alert tile (Bùi 2026-12-18): auto-sliding
/// carousel through the Watchtower comprehensive-check categories
/// with counts, swipeable by hand; tap opens Watchtower. When every
/// category is a known 0 it shows a green all-clear state instead.
/// Auto-advance pauses while a finger is on the tile and is off
/// under reduce-motion (swipe still works).
class _SmartAlertTile extends StatefulWidget {
  const _SmartAlertTile({
    required this.slides,
    required this.allClear,
    required this.allClearTitle,
    required this.allClearBody,
    required this.startIndex,
    required this.onTap,
    this.emphasizeCount = false,
    this.hideAllClearCheck = false,
  });

  final List<_AlertSlide> slides;
  final bool allClear;
  final String allClearTitle;
  final String allClearBody;
  final int startIndex;
  final VoidCallback onTap;

  /// Right tile: big count under the label, same fixed rows as
  /// the left tile so both stay aligned slide to slide.
  final bool emphasizeCount;
  final bool hideAllClearCheck;

  @override
  State<_SmartAlertTile> createState() => _SmartAlertTileState();
}

class _SmartAlertTileState extends State<_SmartAlertTile> {
  // Fixed geometry shared by both tiles (Bùi 2026-12-18): same tile
  // height, label row and value row on every slide, so nothing jumps
  // when labels or counts change. Labels are single-line ellipsis.
  static const _tileHeight = 79.0;
  static const _labelRowHeight = 18.0;
  static const _valueRowHeight = 34.0;
  static const _autoInterval = Duration(seconds: 5);

  late final PageController _controller;
  Timer? _timer;
  late int _page;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    // Start deep in an endless pager so swiping works both ways and
    // the carousel loops without a jump back.
    _page = widget.slides.length * 100 + widget.startIndex;
    _controller = PageController(initialPage: _page);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant _SmartAlertTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.allClear != widget.allClear) _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    if (widget.allClear || _reduceMotion || widget.slides.length < 2) return;
    _timer = Timer.periodic(_autoInterval, (_) {
      if (!mounted || !_controller.hasClients) return;
      _controller.nextPage(
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    if (widget.allClear) {
      return InkWell(
        onTap: widget.onTap,
        child: SizedBox(
          height: _tileHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterMd),
            child: Column(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: _labelRowHeight,
                        child: Row(
                          children: [
                            if (!widget.hideAllClearCheck) ...[
                              OvIcon(
                                Symbols.check_circle,
                                size: 16,
                                color: ov.success,
                              ),
                              const SizedBox(width: OvSpacing.gutterXs),
                            ],
                            Expanded(
                              child: Text(
                                widget.allClearTitle,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall?.copyWith(
                                  color: ov.onSurfaceVariant,
                                  height: 1.15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterXs),
                      SizedBox(
                        height: _valueRowHeight,
                        child: Row(
                          children: [
                            if (!widget.hideAllClearCheck) ...[
                              OvIcon(
                                Symbols.check_circle,
                                size: 20,
                                color: ov.success,
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                            ],
                            Expanded(
                              child: Text(
                                widget.allClearBody,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleMedium?.copyWith(
                                  color: ov.success,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Reserve the carousel dots strip so all-clear content
                // sits at the same height as sliding content.
                const SizedBox(height: 5 + OvSpacing.gutterSm),
              ],
            ),
          ),
        ),
      );
    }

    final activeIndex = _page % widget.slides.length;
    return InkWell(
      onTap: widget.onTap,
      child: SizedBox(
        height: _tileHeight,
        child: Listener(
          // Finger down pauses auto-slide; lifting restarts the
          // interval so a manual swipe gets a full beat to read.
          onPointerDown: (_) => _timer?.cancel(),
          onPointerUp: (_) => _restartTimer(),
          onPointerCancel: (_) => _restartTimer(),
          child: Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (context, index) {
                    final slide = widget.slides[index % widget.slides.length];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterMd,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: _labelRowHeight,
                            child: Row(
                              children: [
                                OvIcon(
                                  slide.icon,
                                  size: 16,
                                  color: slide.color,
                                ),
                                const SizedBox(width: OvSpacing.gutterXs),
                                Expanded(
                                  child: Text(
                                    slide.label,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelSmall?.copyWith(
                                      color: ov.onSurfaceVariant,
                                      height: 1.15,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterXs),
                          SizedBox(
                            height: _valueRowHeight,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: widget.emphasizeCount
                                        ? Row(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.baseline,
                                            textBaseline:
                                                TextBaseline.alphabetic,
                                            children: [
                                              Text(
                                                slide.count?.toString() ?? '—',
                                                maxLines: 1,
                                                softWrap: false,
                                                style: textTheme.headlineMedium
                                                    ?.copyWith(
                                                      color: slide.color,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 28,
                                                      height: 1,
                                                      fontFeatures: const [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    ),
                                              ),
                                              if (slide.count != null) ...[
                                                const SizedBox(
                                                  width: OvSpacing.gutterXs,
                                                ),
                                                Flexible(
                                                  child: Text(
                                                    slide.count == 0
                                                        ? l10n.homeIssueUnit
                                                        : l10n.homeToFixUnit,
                                                    maxLines: 1,
                                                    softWrap: false,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: textTheme.titleSmall
                                                        ?.copyWith(
                                                          color: slide.color,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          height: 1.15,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          )
                                        : Text(
                                            slide.value ??
                                                slide.count?.toString() ??
                                                '—',
                                            maxLines: 1,
                                            softWrap: false,
                                            overflow: TextOverflow.ellipsis,
                                            style: textTheme.titleMedium
                                                ?.copyWith(
                                                  color: slide.color,
                                                  fontWeight: FontWeight.w700,
                                                  height: 1.15,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < widget.slides.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        width: i == activeIndex ? 14 : 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: i == activeIndex
                              ? ov.primary
                              : ov.outlineVariant,
                          borderRadius: BorderRadius.circular(OvRadius.full),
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
