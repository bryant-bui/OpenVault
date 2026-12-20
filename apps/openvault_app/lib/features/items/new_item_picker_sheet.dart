import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/theme/ov_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../../core/widgets/ov_animations.dart';

/// Shared semantic category badge palette derived strictly from theme tokens.
({Color bg, Color fg}) ovKindPalette(
  VaultItemKind kind,
  OpenVaultThemeTokens ov,
) {
  return switch (kind) {
    VaultItemKind.login => (
      bg: ov.secondaryContainer.withValues(alpha: 0.60),
      fg: ov.primary,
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
    VaultItemKind.passport => (bg: ov.successSoft, fg: ov.success),
    VaultItemKind.cryptoWallet ||
    VaultItemKind.secureNote ||
    VaultItemKind.driverLicense ||
    VaultItemKind.sshKey => (bg: ov.warningSoft, fg: ov.warning),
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
  return ovShowModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    backgroundColor: Colors.transparent,
    barrierColor: ov.onSurface.withValues(alpha: 0.20),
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
  final _searchFocusNode = FocusNode();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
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
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final q = _query.trim().toLowerCase();

    bool matches(VaultItemKind kind) =>
        q.isEmpty ||
        kind.labelVi.toLowerCase().contains(q) ||
        kind.labelEn.toLowerCase().contains(q) ||
        kind.wireId.toLowerCase().contains(q);

    final sections = <({String title, List<VaultItemKind> kinds})>[
      (
        title: l10n.itemPickerLoginSection,
        kinds: [VaultItemKind.login].where(matches).toList(),
      ),
      (
        title: l10n.itemPickerFinanceSection,
        kinds: [
          VaultItemKind.paymentCard,
          VaultItemKind.bankAccount,
          VaultItemKind.cryptoWallet,
          VaultItemKind.membershipCard,
        ].where(matches).toList(),
      ),
      (
        title: l10n.itemPickerDocumentsSection,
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
        title: l10n.itemPickerDeveloperSection,
        kinds: [
          VaultItemKind.softwareLicense,
          VaultItemKind.sshKey,
          VaultItemKind.apiCredential,
          VaultItemKind.server,
          VaultItemKind.wifi,
        ].where(matches).toList(),
      ),
    ];

    final visibleSections = sections
        .where((s) => s.kinds.isNotEmpty)
        .toList(growable: false);

    return FractionallySizedBox(
      widthFactor: 1.0,
      heightFactor: 0.90,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(OvRadius.xl),
        ),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(OvRadius.xl),
              ),
              boxShadow: [
                BoxShadow(
                  color: ov.shadow(0.14),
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
                              l10n.newItem,
                              style: textTheme.headlineMedium?.copyWith(
                                color: ov.onSurface,
                              ),
                            ),
                            const SizedBox(height: OvSpacing.gutterXs),
                            Text(
                              l10n.itemPickerSubtitle,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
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
                            size: 16,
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
                      // Tap anywhere on the search box focuses it
                      // and raises the keyboard (Bùi 2026-12-20).
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _searchFocusNode.requestFocus(),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          decoration: BoxDecoration(
                            color: ov.surfaceContainerLow.withValues(
                              alpha: 0.80,
                            ),
                            borderRadius: BorderRadius.circular(OvRadius.md),
                          ),
                          child: TextField(
                            controller: _searchCtrl,
                            focusNode: _searchFocusNode,
                            onChanged: (v) => setState(() => _query = v),
                            style: textTheme.bodyMedium?.copyWith(
                              color: ov.onSurface,
                            ),
                            decoration: InputDecoration(
                              filled: false,
                              isDense: true,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: OvSpacing.gutterMd,
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 44,
                              ),
                              prefixIcon: Icon(
                                Symbols.search,
                                size: 16,
                                color: ov.onSurfaceVariant,
                              ),
                              hintText: l10n.itemPickerSearchHint,
                              hintStyle: textTheme.bodyMedium?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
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
                              l10n.itemPickerNoMatches,
                              style: textTheme.bodyMedium?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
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
                              style: textTheme.labelSmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          for (final kind in sec.kinds)
                            _PickerRow(
                              kind: kind,
                              l10n: l10n,
                              onTap: () => _pickKind(kind),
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
    required this.l10n,
    required this.onTap,
  });

  final VaultItemKind kind;
  final AppLocalizations l10n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final palette = ovKindPalette(kind, ov);
    final textTheme = Theme.of(context).textTheme;

    return OvPressable(
      pressedScale: 0.99,
      child: InkWell(
        onTap: onTap,
        splashColor: Colors.transparent,
        highlightColor: ov.primary.withValues(alpha: 0.06),
        hoverColor: ov.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(OvRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterSm,
            vertical: OvSpacing.gutterMd,
          ),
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
                child: Icon(kind.icon, size: 16, color: palette.fg),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              Expanded(
                child: Text(
                  kind.labelL10n(l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelLarge?.copyWith(color: ov.onSurface),
                ),
              ),
              Icon(Symbols.chevron_right, size: 16, color: ov.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
