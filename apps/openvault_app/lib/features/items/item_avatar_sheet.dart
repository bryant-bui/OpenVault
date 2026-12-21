import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/item_avatar_customization.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/theme/ov_theme.dart';
import '../../l10n/l10n_ext.dart';
import 'item_shared_widgets.dart';
import '../../core/widgets/ov_icon.dart';

/// Stitch 028 avatar picker sheet ("Ảnh đại diện"): upload pill +
/// reset in the header, two-column bento with quick colors (3x4,
/// rainbow custom-color swatch last) and quick icons (3x4).
///
/// Selections apply live through [onChanged] (the editor preview
/// updates behind the sheet); closing the sheet keeps them, and the
/// editor persists them on Save like every other field.
Future<void> showItemAvatarSheet({
  required BuildContext context,
  required VaultItemKind kind,
  required ItemAvatarCustomization initial,
  required ValueChanged<ItemAvatarCustomization> onChanged,
}) {
  var current = initial;
  var showHueSlider = false;
  var uploading = false;

  void apply(
    ItemAvatarCustomization next,
    void Function(void Function()) setSheetState,
  ) {
    current = next;
    onChanged(next);
    setSheetState(() {});
  }

  return showItemGlassSheet<void>(
    context: context,
    builder: (sheetContext) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final l10n = ctx.l10n;
        final ov = ctx.ov;
        final textTheme = Theme.of(ctx).textTheme;
        final selectedColor = current.color;

        Future<void> uploadImage() async {
          if (uploading) return;
          uploading = true;
          setSheetState(() {});
          try {
            final picked = await ImagePicker().pickImage(
              source: ImageSource.gallery,
              maxWidth: 256,
              maxHeight: 256,
              imageQuality: 80,
            );
            if (picked == null) return;
            final bytes = await picked.readAsBytes();
            // The image lives inside the encrypted item field, so keep
            // it small: 256px JPEG at q80 is normally well under this.
            if (bytes.length > 128 * 1024) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text(l10n.itemAvatarImageTooLarge)),
                );
              }
              return;
            }
            apply(
              current.copyWith(imageBase64: base64Encode(bytes)),
              setSheetState,
            );
          } catch (_) {
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(content: Text(l10n.itemAvatarImageLoadFailed)),
              );
            }
          } finally {
            uploading = false;
            if (ctx.mounted) setSheetState(() {});
          }
        }

        Widget sectionCard({required String label, required Widget child}) {
          return Container(
            padding: const EdgeInsets.all(OvSpacing.gutterMd),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLow,
              borderRadius: BorderRadius.circular(OvRadius.xl),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelLarge?.copyWith(color: ov.onSurface),
                ),
                const SizedBox(height: OvSpacing.gutterSm),
                child,
              ],
            ),
          );
        }

        Widget colorSwatch(String hex) {
          final color = ItemAvatarCustomization(colorHex: hex).color!;
          final selected =
              current.colorHex?.toUpperCase() == hex &&
              current.imageBase64 == null;
          return InkWell(
            onTap: () => apply(
              current.copyWith(colorHex: hex, clearImage: true),
              setSheetState,
            ),
            customBorder: const CircleBorder(),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: selected
                  ? OvIcon(Symbols.check, size: 18, color: ov.onPrimary)
                  : null,
            ),
          );
        }

        Widget customColorSwatch() {
          final isCustom =
              current.colorHex != null &&
              !itemAvatarQuickColors.contains(current.colorHex!.toUpperCase());
          return InkWell(
            onTap: () => setSheetState(() => showHueSlider = !showHueSlider),
            customBorder: const CircleBorder(),
            child: Container(
              width: 40,
              height: 40,
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  colors: [
                    Color(0xFFEF4444),
                    Color(0xFFF59E0B),
                    Color(0xFF10B981),
                    Color(0xFF3B82F6),
                    Color(0xFF8B5CF6),
                    Color(0xFFEC4899),
                    Color(0xFFEF4444),
                  ],
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: isCustom ? selectedColor : ov.surfaceContainerLowest,
                  shape: BoxShape.circle,
                ),
                child: OvIcon(
                  Symbols.palette,
                  size: 16,
                  color: isCustom ? ov.onPrimary : ov.onSurface,
                ),
              ),
            ),
          );
        }

        Widget iconCell(String name) {
          final selected =
              current.iconName == name && current.imageBase64 == null;
          return InkWell(
            onTap: () => apply(
              selected
                  ? current.copyWith(clearIcon: true)
                  : current.copyWith(iconName: name, clearImage: true),
              setSheetState,
            ),
            borderRadius: BorderRadius.circular(OvRadius.md),
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: selected
                    ? (selectedColor ?? ov.accentSurface)
                    : ov.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(OvRadius.md),
              ),
              child: OvIcon(
                itemAvatarIcons[name],
                size: 20,
                color: selected ? ov.onPrimary : ov.onSurfaceVariant,
              ),
            ),
          );
        }

        final hue = selectedColor == null
            ? 220.0
            : HSVColor.fromColor(selectedColor).hue;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.itemAvatarTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleLarge?.copyWith(color: ov.onSurface),
                  ),
                ),
                if (!current.isEmpty) ...[
                  InkWell(
                    onTap: () =>
                        apply(const ItemAvatarCustomization(), setSheetState),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: ov.errorContainer,
                        shape: BoxShape.circle,
                      ),
                      child: OvIcon(Symbols.delete, size: 18, color: ov.error),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                ],
                InkWell(
                  onTap: uploadImage,
                  borderRadius: BorderRadius.circular(OvRadius.full),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterMd,
                    ),
                    decoration: BoxDecoration(
                      color: ov.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OvIcon(
                          Symbols.add_photo_alternate,
                          size: 18,
                          color: ov.primary,
                        ),
                        const SizedBox(width: OvSpacing.gutterXs),
                        Text(
                          uploading
                              ? (l10n.itemAvatarLoading)
                              : (l10n.itemAvatarUpload),
                          style: textTheme.labelLarge?.copyWith(
                            color: ov.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                InkWell(
                  onTap: () => Navigator.of(ctx).pop(),
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      shape: BoxShape.circle,
                    ),
                    child: OvIcon(
                      Symbols.close,
                      size: 18,
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: sectionCard(
                    label: l10n.itemAvatarQuickColors,
                    child: GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      children: [
                        for (final hex in itemAvatarQuickColors)
                          Center(child: colorSwatch(hex)),
                        Center(child: customColorSwatch()),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                Expanded(
                  child: sectionCard(
                    label: l10n.itemAvatarQuickIcons,
                    child: GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.15,
                      children: [
                        for (final name in _quickIconNames(kind))
                          iconCell(name),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (showHueSlider) ...[
              const SizedBox(height: OvSpacing.gutterMd),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: selectedColor ?? ov.accentSurface,
                      shape: BoxShape.circle,
                    ),
                    child: OvIcon(
                      current.icon ?? Symbols.palette,
                      size: 18,
                      color: ov.onPrimary,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: hue.clamp(0, 360),
                      min: 0,
                      max: 360,
                      activeColor: selectedColor ?? ov.accentSurface,
                      onChanged: (value) {
                        final color = HSVColor.fromAHSV(
                          1,
                          value,
                          0.72,
                          0.82,
                        ).toColor();
                        final hex =
                            '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
                        apply(
                          current.copyWith(colorHex: hex, clearImage: true),
                          setSheetState,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
            if (current.imageBase64 != null) ...[
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                l10n.itemAvatarUsingUploaded,
                style: textTheme.bodySmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// 12 quick icons per kind (3x4 like Stitch 028; bank set is the
/// exact Stitch 028 grid, crypto/membership extend 031/033).
List<String> _quickIconNames(VaultItemKind kind) => switch (kind) {
  VaultItemKind.bankAccount => const [
    'account_balance',
    'savings',
    'account_balance_wallet',
    'payments',
    'credit_card',
    'storefront',
    'currency_exchange',
    'trending_up',
    'receipt_long',
    'shield_lock',
    'corporate_fare',
    'language',
  ],
  VaultItemKind.cryptoWallet => const [
    'currency_bitcoin',
    'account_balance_wallet',
    'token',
    'hub',
    'shield_lock',
    'key',
    'trending_up',
    'currency_exchange',
    'language',
    'api',
    'terminal',
    'description',
  ],
  VaultItemKind.membershipCard => const [
    'card_membership',
    'flight_takeoff',
    'loyalty',
    'shopping_bag',
    'fitness_center',
    'hotel',
    'storefront',
    'credit_card',
    'person',
    'receipt_long',
    'shield_lock',
    'language',
  ],
  VaultItemKind.paymentCard => const [
    'credit_card',
    'payments',
    'account_balance_wallet',
    'shopping_bag',
    'storefront',
    'flight_takeoff',
    'hotel',
    'loyalty',
    'receipt_long',
    'trending_up',
    'shield_lock',
    'person',
  ],
  VaultItemKind.passport ||
  VaultItemKind.idCard ||
  VaultItemKind.driverLicense => const [
    'badge',
    'person',
    'flight_takeoff',
    'directions_car',
    'description',
    'shield_lock',
    'language',
    'mail',
    'corporate_fare',
    'hotel',
    'loyalty',
    'key',
  ],
  VaultItemKind.medicalRecord => const [
    'medical_information',
    'person',
    'description',
    'shield_lock',
    'badge',
    'mail',
    'language',
    'corporate_fare',
    'hotel',
    'fitness_center',
    'key',
    'loyalty',
  ],
  VaultItemKind.secureNote => const [
    'description',
    'menu_book',
    'shield_lock',
    'key',
    'person',
    'mail',
    'language',
    'receipt_long',
    'corporate_fare',
    'storefront',
    'loyalty',
    'hub',
  ],
  VaultItemKind.identity => const [
    'person',
    'badge',
    'mail',
    'corporate_fare',
    'language',
    'description',
    'shield_lock',
    'key',
    'hotel',
    'flight_takeoff',
    'storefront',
    'loyalty',
  ],
  VaultItemKind.softwareLicense => const [
    'key',
    'description',
    'terminal',
    'api',
    'hub',
    'language',
    'corporate_fare',
    'shield_lock',
    'receipt_long',
    'storefront',
    'person',
    'mail',
  ],
  VaultItemKind.sshKey => const [
    'terminal',
    'key',
    'shield_lock',
    'dns',
    'api',
    'hub',
    'language',
    'description',
    'corporate_fare',
    'person',
    'mail',
    'lock',
  ],
  VaultItemKind.apiCredential => const [
    'api',
    'key',
    'hub',
    'terminal',
    'dns',
    'language',
    'shield_lock',
    'corporate_fare',
    'description',
    'person',
    'mail',
    'token',
  ],
  VaultItemKind.server => const [
    'dns',
    'terminal',
    'hub',
    'api',
    'language',
    'shield_lock',
    'key',
    'corporate_fare',
    'description',
    'trending_up',
    'person',
    'mail',
  ],
  VaultItemKind.wifi => const [
    'wifi',
    'router',
    'language',
    'shield_lock',
    'key',
    'hub',
    'corporate_fare',
    'hotel',
    'storefront',
    'person',
    'mail',
    'description',
  ],
  VaultItemKind.login => const [
    'passkey',
    'key',
    'shield_lock',
    'language',
    'mail',
    'person',
    'storefront',
    'shopping_bag',
    'corporate_fare',
    'description',
    'loyalty',
    'hotel',
  ],
};
