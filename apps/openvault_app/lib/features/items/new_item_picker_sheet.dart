import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/liquid_glass_surface.dart';

/// Shared semantic category badge palette derived strictly from theme tokens.
({Color bg, Color fg}) ovKindPalette(
  VaultItemKind kind,
  OpenVaultThemeTokens ov,
) {
  return switch (kind) {
    VaultItemKind.login => (
        bg: ov.primaryContainer,
        fg: ov.onPrimary,
      ),
    VaultItemKind.paymentCard ||
    VaultItemKind.membershipCard ||
    VaultItemKind.idCard ||
    VaultItemKind.identity => (
        bg: ov.secondaryContainer.withValues(alpha: 0.60),
        fg: ov.primary,
      ),
    VaultItemKind.bankAccount ||
    VaultItemKind.wifi ||
    VaultItemKind.passport => (
        bg: ov.successSoft,
        fg: ov.success,
      ),
    VaultItemKind.cryptoWallet ||
    VaultItemKind.secureNote ||
    VaultItemKind.driverLicense ||
    VaultItemKind.sshKey => (
        bg: ov.warningSoft,
        fg: ov.warning,
      ),
    VaultItemKind.medicalRecord => (
        bg: ov.errorContainer.withValues(alpha: 0.70),
        fg: ov.error,
      ),
    VaultItemKind.softwareLicense ||
    VaultItemKind.apiCredential ||
    VaultItemKind.server => (
        bg: ov.tertiaryContainer.withValues(alpha: 0.16),
        fg: ov.tertiary,
      ),
  };
}

/// 1:1 Stitch Modal Bottom Sheet (`NEW_ITEM_PICKER.html` / `Thêm Mục Mới — Liquid Glass (Light)`).
Future<void> showNewItemPickerSheet(BuildContext context) {
  final ov = context.ov;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    barrierColor: ov.onSurface.withValues(alpha: 0.22),
    builder: (_) => const NewItemPickerSheet(),
  );
}

class NewItemPickerSheet extends ConsumerStatefulWidget {
  const NewItemPickerSheet({super.key});

  @override
  ConsumerState<NewItemPickerSheet> createState() => _NewItemPickerSheetState();
}

class _NewItemPickerSheetState extends ConsumerState<NewItemPickerSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _pickKind(VaultItemKind kind) {
    final router = GoRouter.maybeOf(context);
    Navigator.of(context).pop();
    router?.push('/items/new?kind=${kind.wireId}');
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final q = _query.trim().toLowerCase();

    bool matches(VaultItemKind kind) =>
        q.isEmpty ||
        kind.labelVi.toLowerCase().contains(q) ||
        kind.labelEn.toLowerCase().contains(q) ||
        kind.wireId.toLowerCase().contains(q);

    final sections = <({String title, List<VaultItemKind> kinds})>[
      (
        title: isVi ? 'Đăng nhập' : 'Logins',
        kinds: [VaultItemKind.login].where(matches).toList(),
      ),
      (
        title: isVi ? 'Tài chính & Thành viên' : 'Finance & Memberships',
        kinds: [
          VaultItemKind.paymentCard,
          VaultItemKind.bankAccount,
          VaultItemKind.cryptoWallet,
          VaultItemKind.membershipCard,
        ].where(matches).toList(),
      ),
      (
        title: isVi ? 'Giấy tờ & Hồ sơ' : 'Documents & Personal',
        kinds: [
          VaultItemKind.passport,
          VaultItemKind.idCard,
          VaultItemKind.driverLicense,
          VaultItemKind.medicalRecord,
          VaultItemKind.secureNote,
          VaultItemKind.identity,
        ].where(matches).toList(),
      ),
      (
        title: isVi ? 'Kỹ thuật & Mạng' : 'Developer & Network',
        kinds: [
          VaultItemKind.softwareLicense,
          VaultItemKind.sshKey,
          VaultItemKind.apiCredential,
          VaultItemKind.server,
          VaultItemKind.wifi,
        ].where(matches).toList(),
      ),
    ];

    final visibleSections =
        sections.where((s) => s.kinds.isNotEmpty).toList(growable: false);

    return FractionallySizedBox(
      heightFactor: 0.90,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(OvRadius.xl),
        ),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest.withValues(alpha: 0.95),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(OvRadius.xl),
              ),
              border: Border(
                top: BorderSide(
                  color: ov.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
              boxShadow: [
                BoxShadow(
                  color: ov.secondary.withValues(alpha: 0.14),
                  blurRadius: 32,
                  offset: const Offset(0, -8),
                ),
              ],
            ),
            child: Column(
              children: [
                // Drag Handle
                Padding(
                  padding: const EdgeInsets.only(
                    top: OvSpacing.gutterSm,
                    bottom: OvSpacing.gutterXs,
                  ),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: ov.outlineVariant.withValues(alpha: 0.80),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                  ),
                ),
                // Sheet Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXs,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterMd,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isVi ? 'Thêm mục mới' : 'New Item',
                              style: textTheme.headlineMedium
                                  ?.copyWith(color: ov.onSurface),
                            ),
                            const SizedBox(height: OvSpacing.gutterXs),
                            Text(
                              isVi
                                  ? 'Bạn muốn thêm loại thông tin nào?'
                                  : 'Which item type would you like to add?',
                              style: textTheme.bodySmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      InkWell(
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: ov.surfaceContainerLow,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Symbols.close,
                            size: 20,
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Search Filter Pill + Grouped Sections
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      OvSpacing.pageMargin,
                      0,
                      OvSpacing.pageMargin,
                      OvSpacing.gutterXl +
                          MediaQuery.viewPaddingOf(context).bottom,
                    ),
                    children: [
                      Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        decoration: BoxDecoration(
                          color: ov.surfaceContainerLow.withValues(alpha: 0.80),
                          borderRadius: BorderRadius.circular(OvRadius.md),
                        ),
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v),
                          decoration: InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            prefixIcon: Icon(
                              Symbols.search,
                              size: 20,
                              color: ov.onSurfaceVariant,
                            ),
                            hintText: isVi
                                ? 'Tìm loại mục...'
                                : 'Search item type...',
                          ),
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                      if (visibleSections.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: OvSpacing.section,
                          ),
                          child: Center(
                            child: Text(
                              isVi
                                  ? 'Không tìm thấy loại mục phù hợp'
                                  : 'No matching item types',
                              style: textTheme.bodyMedium
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ),
                        )
                      else
                        for (final sec in visibleSections) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterXs,
                            ),
                            child: Text(
                              sec.title,
                              style: textTheme.labelSmall
                                  ?.copyWith(color: ov.onSurfaceVariant),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          OvLiquidGlassSurface(
                            style: OvGlassStyle.surface,
                            borderRadius: BorderRadius.circular(OvRadius.xl),
                            tintColor: ov.surfaceContainerLowest,
                            child: Column(
                              children: [
                                for (var i = 0; i < sec.kinds.length; i++) ...[
                                  if (i > 0)
                                    Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: ov.outlineVariant
                                          .withValues(alpha: 0.40),
                                    ),
                                  _PickerRow(
                                    kind: sec.kinds[i],
                                    isVi: isVi,
                                    onTap: () => _pickKind(sec.kinds[i]),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterLg),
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

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.kind,
    required this.isVi,
    required this.onTap,
  });

  final VaultItemKind kind;
  final bool isVi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final palette = ovKindPalette(kind, ov);
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(OvSpacing.gutterMd),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: palette.bg,
                borderRadius: BorderRadius.circular(OvRadius.md),
              ),
              alignment: Alignment.center,
              child: Icon(kind.icon, size: 18, color: palette.fg),
            ),
            const SizedBox(width: OvSpacing.gutterMd),
            Expanded(
              child: Text(
                kind.label(isVi),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelLarge?.copyWith(color: ov.onSurface),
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
    );
  }
}
