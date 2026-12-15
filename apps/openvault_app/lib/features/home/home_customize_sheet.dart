import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';

enum HomeWidgetId {
  securityScore,
  quickSearch,
  favorites,
  liveTotp,
  quickGenerator,
  recentActivity,
  frequent,
}

class HomeLayoutState {
  const HomeLayoutState({
    required this.order,
    required this.enabled,
  });

  factory HomeLayoutState.defaults() => const HomeLayoutState(
        order: [
          HomeWidgetId.securityScore,
          HomeWidgetId.quickSearch,
          HomeWidgetId.favorites,
          HomeWidgetId.liveTotp,
          HomeWidgetId.quickGenerator,
          HomeWidgetId.recentActivity,
          HomeWidgetId.frequent,
        ],
        enabled: {
          HomeWidgetId.securityScore,
          HomeWidgetId.quickSearch,
          HomeWidgetId.favorites,
          HomeWidgetId.liveTotp,
          HomeWidgetId.quickGenerator,
          HomeWidgetId.recentActivity,
          HomeWidgetId.frequent,
        },
      );

  final List<HomeWidgetId> order;
  final Set<HomeWidgetId> enabled;

  bool isEnabled(HomeWidgetId id) => enabled.contains(id);

  HomeLayoutState copyWith({
    List<HomeWidgetId>? order,
    Set<HomeWidgetId>? enabled,
  }) {
    return HomeLayoutState(
      order: order ?? this.order,
      enabled: enabled ?? this.enabled,
    );
  }
}

class HomeLayoutNotifier extends Notifier<HomeLayoutState> {
  @override
  HomeLayoutState build() => HomeLayoutState.defaults();

  void applyLayout(List<HomeWidgetId> order, Set<HomeWidgetId> enabled) {
    state = HomeLayoutState(
      order: List<HomeWidgetId>.unmodifiable(order),
      enabled: Set<HomeWidgetId>.unmodifiable(enabled),
    );
  }

  void resetDefaults() {
    state = HomeLayoutState.defaults();
  }
}

final homeLayoutProvider =
    NotifierProvider<HomeLayoutNotifier, HomeLayoutState>(
  HomeLayoutNotifier.new,
);

/// 1:1 Stitch Customize Home Sheet (`CUSTOMIZE_HOME.html` / `Tùy Chỉnh Trang Chủ`).
Future<void> showCustomizeHomeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.ov.onSurface.withValues(alpha: 0.18),
    builder: (ctx) => const _CustomizeHomeSheetBody(),
  );
}

class _CustomizeHomeSheetBody extends ConsumerStatefulWidget {
  const _CustomizeHomeSheetBody();

  @override
  ConsumerState<_CustomizeHomeSheetBody> createState() =>
      _CustomizeHomeSheetBodyState();
}

class _CustomizeHomeSheetBodyState
    extends ConsumerState<_CustomizeHomeSheetBody> {
  late List<HomeWidgetId> _draftOrder;
  late Set<HomeWidgetId> _draftEnabled;

  @override
  void initState() {
    super.initState();
    final current = ref.read(homeLayoutProvider);
    _draftOrder = List<HomeWidgetId>.from(current.order);
    _draftEnabled = Set<HomeWidgetId>.from(current.enabled);
  }

  ({
    IconData icon,
    bool fill,
    Color bg,
    Color fg,
    String title,
    String subtitle,
  }) _metaFor(
    HomeWidgetId id,
    OpenVaultThemeTokens ov,
    bool isVi,
    int alertsCount,
    int favCount,
  ) {
    return switch (id) {
      HomeWidgetId.securityScore => (
          icon: Symbols.ssid_chart,
          fill: false,
          bg: ov.primaryContainer,
          fg: ov.onPrimary,
          title: isVi ? 'Điểm an toàn' : 'Security Score',
          subtitle: isVi
              ? 'Biểu đồ sóng & $alertsCount mục cần xử lý'
              : 'Wave chart & $alertsCount alerts',
        ),
      HomeWidgetId.quickSearch => (
          icon: Symbols.search,
          fill: false,
          bg: ov.accentSoft,
          fg: ov.primary,
          title: isVi ? 'Tìm kiếm & Quét QR' : 'Search & QR Scan',
          subtitle: isVi
              ? 'Tìm mật khẩu, 2FA & tạo khóa'
              : 'Find logins, 2FA & keys',
        ),
      HomeWidgetId.favorites => (
          icon: Symbols.star,
          fill: true,
          bg: ov.warningSoft,
          fg: ov.warning,
          title: isVi ? 'Yêu thích' : 'Favorites',
          subtitle: isVi
              ? '$favCount tài khoản ghim vuốt ngang'
              : '$favCount pinned accounts',
        ),
      HomeWidgetId.liveTotp => (
          icon: Symbols.pin,
          fill: false,
          bg: ov.secondaryContainer.withValues(alpha: 0.45),
          fg: ov.primary,
          title: isVi ? 'Mã 2FA trực tiếp' : 'Live 2FA Code',
          subtitle: isVi
              ? 'Đếm ngược TOTP & sao chép 1 chạm'
              : 'Live TOTP countdown & 1-tap copy',
        ),
      HomeWidgetId.quickGenerator => (
          icon: Symbols.key,
          fill: false,
          bg: ov.warningSoft,
          fg: ov.warning,
          title: isVi ? 'Tạo nhanh mật khẩu' : 'Quick Generator',
          subtitle: isVi
              ? 'Sinh & sao chép ngay trên Bento'
              : 'Generate & copy right on Home',
        ),
      HomeWidgetId.recentActivity => (
          icon: Symbols.schedule,
          fill: false,
          bg: ov.successSoft,
          fg: ov.success,
          title: isVi ? 'Mới tạo & Cập nhật' : 'Recent Activity',
          subtitle: isVi
              ? 'Hoạt động thay đổi gần đây'
              : 'Recently created & edited items',
        ),
      HomeWidgetId.frequent => (
          icon: Symbols.trending_up,
          fill: false,
          bg: ov.accentSoft,
          fg: ov.primary,
          title: isVi ? 'Thường dùng' : 'Frequent',
          subtitle: isVi
              ? 'Tài khoản đăng nhập nhiều nhất'
              : 'Most frequently accessed logins',
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final vault = ref.watch(vaultStateProvider);
    final watchtower = ref.read(vaultStateProvider.notifier).computeWatchtower();
    final total = _draftOrder.length;
    final enabledCount = _draftEnabled.length;

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        decoration: BoxDecoration(
          color: ov.surface.withValues(alpha: 0.96),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(color: ov.outlineVariant.withValues(alpha: 0.45)),
          ),
          boxShadow: [
            BoxShadow(
              color: ov.secondary.withValues(alpha: 0.28),
              blurRadius: 48,
              offset: const Offset(0, -18),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: OvSpacing.gutterLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag Handle
              Padding(
                padding: const EdgeInsets.only(
                  top: OvSpacing.gutterSm,
                  bottom: OvSpacing.gutterXs,
                ),
                child: Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: ov.outlineVariant.withValues(alpha: 0.90),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                  ),
                ),
              ),

              // Sheet Header
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterXs,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterSm,
                ),
                child: Row(
                  children: [
                    Material(
                      color: ov.surfaceContainerLowest.withValues(alpha: 0.85),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: ov.secondary.withValues(alpha: 0.14),
                                blurRadius: 32,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: Icon(
                            Symbols.close,
                            size: 18,
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVi ? 'Tùy chỉnh trang chủ' : 'Customize Home',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          Text(
                            isVi
                                ? 'Bật/tắt & sắp xếp widget'
                                : 'Toggle & reorder widgets',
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
                      color: ov.primaryContainer,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        onTap: () {
                          ref
                              .read(homeLayoutProvider.notifier)
                              .applyLayout(_draftOrder, _draftEnabled);
                          Navigator.of(context).pop();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterLg,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    ov.primaryContainer.withValues(alpha: 0.45),
                                blurRadius: 28,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          child: Text(
                            isVi ? 'Lưu' : 'Save',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(color: ov.onPrimary),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Status & Hint Strip
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.pageMargin,
                  vertical: OvSpacing.gutterXs,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        isVi
                            ? 'Chọn thẻ hiển thị và đổi thứ tự trên Trang chủ.'
                            : 'Choose visible cards and reorder your Home view.',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterSm,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: ov.secondaryContainer.withValues(alpha: 0.80),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Text(
                        isVi
                            ? '$enabledCount / $total bật'
                            : '$enabledCount / $total on',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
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

              const SizedBox(height: OvSpacing.gutterSm),

              // Grouped Reorderable Widget List
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.pageMargin,
                ),
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLowest.withValues(alpha: 0.90),
                    borderRadius: BorderRadius.circular(OvRadius.xl),
                    boxShadow: [
                      BoxShadow(
                        color: ov.secondary.withValues(alpha: 0.14),
                        blurRadius: 32,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: ReorderableListView.builder(
                    shrinkWrap: true,
                    buildDefaultDragHandles: false,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _draftOrder.length,
                    onReorder: (oldIdx, newIdx) {
                      setState(() {
                        if (newIdx > oldIdx) newIdx -= 1;
                        final moved = _draftOrder.removeAt(oldIdx);
                        _draftOrder.insert(newIdx, moved);
                      });
                    },
                    itemBuilder: (context, idx) {
                      final id = _draftOrder[idx];
                      final checked = _draftEnabled.contains(id);
                      final meta = _metaFor(
                        id,
                        ov,
                        isVi,
                        watchtower.totalIssues,
                        vault.favoriteItems.length,
                      );
                      return Column(
                        key: ValueKey(id),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (idx > 0)
                            Divider(
                              height: 1,
                              color: ov.outlineVariant.withValues(alpha: 0.40),
                            ),
                          Material(
                            color: Colors.transparent,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterMd,
                                vertical: OvSpacing.gutterSm,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.standard,
                                      ),
                                      onTap: () => setState(() {
                                        if (checked) {
                                          _draftEnabled.remove(id);
                                        } else {
                                          _draftEnabled.add(id);
                                        }
                                      }),
                                      child: Row(
                                        children: [
                                          AnimatedContainer(
                                            duration: OvMotion.stateChange,
                                            width: 24,
                                            height: 24,
                                            decoration: BoxDecoration(
                                              color: checked
                                                  ? ov.primaryContainer
                                                  : ov.surfaceContainerLowest,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                OvRadius.sm,
                                              ),
                                              border: checked
                                                  ? null
                                                  : Border.all(
                                                      color: ov.outlineVariant,
                                                    ),
                                            ),
                                            alignment: Alignment.center,
                                            child: checked
                                                ? Icon(
                                                    Symbols.check,
                                                    size: 16,
                                                    color: ov.onPrimary,
                                                  )
                                                : null,
                                          ),
                                          const SizedBox(
                                            width: OvSpacing.gutterSm,
                                          ),
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: meta.bg,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                OvRadius.standard,
                                              ),
                                            ),
                                            alignment: Alignment.center,
                                            child: Icon(
                                              meta.icon,
                                              size: 18,
                                              fill: meta.fill ? 1.0 : 0.0,
                                              color: meta.fg,
                                            ),
                                          ),
                                          const SizedBox(
                                            width: OvSpacing.gutterSm,
                                          ),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  meta.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium,
                                                ),
                                                Text(
                                                  meta.subtitle,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color:
                                                            ov.onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  ReorderableDragStartListener(
                                    index: idx,
                                    child: SizedBox(
                                      width: 36,
                                      height: 36,
                                      child: Icon(
                                        Symbols.drag_indicator,
                                        size: 20,
                                        color: ov.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),

              const SizedBox(height: OvSpacing.gutterMd),

              // Reset Defaults Pill
              Center(
                child: Material(
                  color: ov.surfaceContainerLowest.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(OvRadius.full),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    onTap: () {
                      final def = HomeLayoutState.defaults();
                      setState(() {
                        _draftOrder = List<HomeWidgetId>.from(def.order);
                        _draftEnabled = Set<HomeWidgetId>.from(def.enabled);
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterLg,
                        vertical: OvSpacing.gutterSm,
                      ),
                      child: Text(
                        isVi ? 'Khôi phục mặc định' : 'Reset to defaults',
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(color: ov.primary),
                      ),
                    ),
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
