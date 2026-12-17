import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Per-item avatar/logo customization (Stitch 028 avatar picker sheet):
/// background color, quick icon, or an uploaded image.
///
/// Persisted inside the existing encrypted `_ov_icon` custom field
/// (see cipher_codec.dart / vault_repository.dart), so it syncs E2EE
/// exactly like every other item field and the Bitwarden-standard
/// encryption is unchanged. Wire format:
///
///   ovavatar:v1:{"c":"#2454E8","i":"account_balance","img":"base64"}
///
/// Legacy values (a bare base64 image with no prefix, written before
/// this sheet existed) still parse as an uploaded image. Items with
/// no customization keep a null/empty `_ov_icon` and render exactly
/// as before.
class ItemAvatarCustomization {
  const ItemAvatarCustomization({
    this.colorHex,
    this.iconName,
    this.imageBase64,
  });

  /// `#RRGGBB` background color, or null for the default tint.
  final String? colorHex;

  /// Key into [itemAvatarIcons], or null for letter/kind-icon fallback.
  final String? iconName;

  /// Downscaled uploaded image, base64 (no data-URI prefix).
  final String? imageBase64;

  static const String _prefix = 'ovavatar:v1:';

  bool get isEmpty =>
      (colorHex == null || colorHex!.isEmpty) &&
      (iconName == null || iconName!.isEmpty) &&
      (imageBase64 == null || imageBase64!.isEmpty);

  Color? get color {
    final hex = colorHex?.trim().replaceFirst('#', '');
    if (hex == null || hex.length != 6) return null;
    final value = int.tryParse(hex, radix: 16);
    if (value == null) return null;
    return Color(0xFF000000 | value);
  }

  IconData? get icon => iconName == null ? null : itemAvatarIcons[iconName];

  ItemAvatarCustomization copyWith({
    String? colorHex,
    bool clearColor = false,
    String? iconName,
    bool clearIcon = false,
    String? imageBase64,
    bool clearImage = false,
  }) {
    return ItemAvatarCustomization(
      colorHex: clearColor ? null : (colorHex ?? this.colorHex),
      iconName: clearIcon ? null : (iconName ?? this.iconName),
      imageBase64: clearImage ? null : (imageBase64 ?? this.imageBase64),
    );
  }

  /// Encoded `_ov_icon` value, or null when nothing is customized
  /// (so saving an untouched item writes no field at all).
  String? encode() {
    if (isEmpty) return null;
    return '$_prefix${jsonEncode({if (colorHex != null && colorHex!.isNotEmpty) 'c': colorHex, if (iconName != null && iconName!.isNotEmpty) 'i': iconName, if (imageBase64 != null && imageBase64!.isNotEmpty) 'img': imageBase64})}';
  }

  static ItemAvatarCustomization parse(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return const ItemAvatarCustomization();
    if (!value.startsWith(_prefix)) {
      // Legacy: bare base64 image (possibly a data URI).
      final clean = value.contains(',') ? value.split(',').last : value;
      return ItemAvatarCustomization(imageBase64: clean);
    }
    try {
      final decoded = jsonDecode(value.substring(_prefix.length));
      if (decoded is! Map) return const ItemAvatarCustomization();
      String? read(String key) {
        final v = decoded[key]?.toString().trim();
        return (v == null || v.isEmpty) ? null : v;
      }

      return ItemAvatarCustomization(
        colorHex: read('c'),
        iconName: read('i'),
        imageBase64: read('img'),
      );
    } catch (_) {
      return const ItemAvatarCustomization();
    }
  }
}

/// Stitch 028 quick colors (3x4 grid, last cell is the custom-color
/// rainbow swatch rendered by the sheet itself).
const List<String> itemAvatarQuickColors = [
  '#2454E8', // Xanh dương
  '#4F46E5', // Chàm
  '#7B3FF2', // Tím
  '#BE185D', // Hồng đậm
  '#D91E2A', // Đỏ
  '#EA580C', // Cam
  '#D97706', // Hổ phách
  '#006B3F', // Xanh lá
  '#0F766E', // Xanh ngọc
  '#0284C7', // Xanh da trời
  '#1E293B', // Xám đậm
];

/// Quick icons offered by the sheet: the Stitch 028 bank set first,
/// then the 031 crypto / 033 membership extras and generic kinds, so
/// every item kind gets sensible choices in the same grid.
const Map<String, IconData> itemAvatarIcons = {
  'account_balance': Symbols.account_balance,
  'savings': Symbols.savings,
  'account_balance_wallet': Symbols.account_balance_wallet,
  'payments': Symbols.payments,
  'credit_card': Symbols.credit_card,
  'storefront': Symbols.storefront,
  'currency_exchange': Symbols.currency_exchange,
  'trending_up': Symbols.trending_up,
  'receipt_long': Symbols.receipt_long,
  'shield_lock': Symbols.shield_lock,
  'corporate_fare': Symbols.corporate_fare,
  'language': Symbols.language,
  'passkey': Symbols.passkey,
  'key': Symbols.key,
  'person': Symbols.person,
  'mail': Symbols.mail,
  'badge': Symbols.badge,
  'directions_car': Symbols.directions_car,
  'medical_information': Symbols.medical_information,
  'description': Symbols.description,
  'menu_book': Symbols.menu_book,
  'loyalty': Symbols.loyalty,
  'card_membership': Symbols.card_membership,
  'flight_takeoff': Symbols.flight_takeoff,
  'shopping_bag': Symbols.shopping_bag,
  'fitness_center': Symbols.fitness_center,
  'hotel': Symbols.hotel,
  'currency_bitcoin': Symbols.currency_bitcoin,
  'token': Symbols.token,
  'hub': Symbols.hub,
  'wifi': Symbols.wifi,
  'terminal': Symbols.terminal,
  'api': Symbols.api,
  'dns': Symbols.dns,
  'lock': Symbols.lock,
  'router': Symbols.router,
};
