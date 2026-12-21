import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../data/item_avatar_customization.dart';
import '../data/vault_repository.dart';
import '../theme/ov_theme.dart';
import 'brand_marks.dart';
import 'ov_icon.dart';

class BrandAvatar extends StatelessWidget {
  const BrandAvatar({
    super.key,
    required this.title,
    this.customIconBase64,
    this.domain,
    this.fallbackIcon = Symbols.passkey,
    this.size = 44,
    this.tintColor,
    this.foregroundColor,
    this.preferKindIcon = false,
    this.avatarColor,
    this.avatarIcon,
  });

  final String title;
  final String? customIconBase64;

  /// Website domain from the item URI (e.g. `VaultItem.primaryDomain`).
  /// When website icons are enabled and there is no custom icon, the
  /// favicon for this domain is fetched and shown instead of the letter.
  final String? domain;
  final IconData fallbackIcon;
  final double size;
  final Color? tintColor;

  /// Explicit letter/icon colour for neutral tiles. Real favicon
  /// artwork is never recoloured.
  final Color? foregroundColor;

  /// Non-login kinds (passport, card, note, …): show the kind icon
  /// instead of a favicon/letter avatar.
  final bool preferKindIcon;

  /// Explicit avatar customization overrides. When null, the values
  /// encoded in [customIconBase64] (`_ov_icon`, see
  /// [ItemAvatarCustomization]) are used, so existing call sites that
  /// already pass the item's `ovIcon` show the customized avatar.
  final Color? avatarColor;
  final IconData? avatarIcon;

  /// Google favicon service URL for [domain], or null when the domain is
  /// missing or not a plausible public hostname (no dot, spaces, IP, …).
  String? get _faviconUrl {
    final host = domain?.trim().toLowerCase().replaceFirst(
      RegExp(r'^www\.'),
      '',
    );
    if (host == null || host.isEmpty) return null;
    final valid = RegExp(
      r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$',
    ).hasMatch(host);
    final tld = host.split('.').last;
    if (!valid || tld.length < 2 || int.tryParse(tld) != null) return null;
    return 'https://www.google.com/s2/favicons'
        '?domain=${Uri.encodeQueryComponent(host)}&sz=128';
  }

  ItemAvatarCustomization get _customization =>
      ItemAvatarCustomization.parse(customIconBase64);

  Uint8List? _decodeBase64Icon() {
    final raw = _customization.imageBase64?.trim();
    if (raw == null || raw.isEmpty) return null;
    try {
      final clean = raw.contains(',') ? raw.split(',').last : raw;
      return base64Decode(clean);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    var hasProviderScope = true;
    try {
      ProviderScope.containerOf(context);
    } catch (_) {
      // Safe fallback when pumped without ProviderScope in isolated widget tests.
      hasProviderScope = false;
    }
    if (!hasProviderScope) return _build(context, showFavicons: true);
    // Watch (not read) so toggling "Show website icons" in Settings
    // immediately shows/hides favicons on already-built avatars.
    return Consumer(
      builder: (ctx, ref, _) => _build(
        ctx,
        showFavicons: ref.watch(
          appSettingsProvider.select((s) => s.showFavicons),
        ),
      ),
    );
  }

  Widget _build(BuildContext context, {required bool showFavicons}) {
    final ov = context.ov;
    // A user-uploaded logo is not a website favicon: it always shows,
    // even when "Show website icons" is off.
    final bytes = _decodeBase64Icon();
    final radius = BorderRadius.circular(
      size >= 48 ? OvRadius.md : OvRadius.standard,
    );
    final customColor = avatarColor ?? _customization.color;
    final bgColor = customColor ?? tintColor ?? ov.accentSoft;

    if (bytes != null && bytes.isNotEmpty) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _buildFallback(ov, radius, bgColor),
        ),
      );
    }

    // A chosen color/icon overrides the fetched favicon.
    final hasCustomStyle =
        customColor != null ||
        avatarIcon != null ||
        _customization.icon != null;
    final faviconUrl = (showFavicons && !preferKindIcon && !hasCustomStyle)
        ? _faviconUrl
        : null;
    if (faviconUrl != null) {
      return ClipRRect(
        borderRadius: radius,
        child: Container(
          width: size,
          height: size,
          color: bgColor,
          padding: EdgeInsets.all(size * 0.12),
          child: Image.network(
            faviconUrl,
            width: size,
            height: size,
            fit: BoxFit.contain,
            // Letter avatar while loading and if the fetch/decode fails
            // (offline, unknown domain, non-image response).
            loadingBuilder: (_, child, progress) =>
                progress == null ? child : _buildFallback(ov, radius, bgColor),
            errorBuilder: (_, _, _) => _buildFallback(ov, radius, bgColor),
          ),
        ),
      );
    }
    return _buildFallback(ov, radius, bgColor);
  }

  Widget _buildFallback(
    OpenVaultThemeTokens ov,
    BorderRadius radius,
    Color bgColor,
  ) {
    final cleanTitle = title.trim();
    final initial = cleanTitle.isNotEmpty ? cleanTitle[0].toUpperCase() : null;
    // Saturated tints (e.g. primaryContainer in the frequent grid) need a
    // light foreground, otherwise the letter/icon vanishes into the tile.
    final fgColor =
        foregroundColor ??
        (bgColor.computeLuminance() < 0.35 ? ov.onAccentSurface : ov.primary);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bgColor, borderRadius: radius),
      alignment: Alignment.center,
      child: (avatarIcon ?? _customization.icon) != null
          ? OvIcon(
              avatarIcon ?? _customization.icon,
              size: size * 0.52,
              color: fgColor,
            )
          : (!preferKindIcon && initial != null)
          ? Text(
              initial,
              style: TextStyle(
                fontFamily: OpenVaultTheme.displayFontFamily,
                fontSize: size * 0.42,
                fontWeight: FontWeight.w700,
                color: fgColor,
              ),
            )
          : OvIcon(fallbackIcon, size: size * 0.52, color: fgColor),
    );
  }
}

class OpenVaultBrandCrest extends StatelessWidget {
  const OpenVaultBrandCrest({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        color: ov.accentSurface,
      ),
      alignment: Alignment.center,
      child: OpenVaultMark(size: size * 0.62, color: ov.onAccentSurface),
    );
  }
}

class OpenVaultKeyholeDial extends StatelessWidget {
  const OpenVaultKeyholeDial({
    super.key,
    this.size = 76,
    this.unlocked = false,
  });

  final double size;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ov.surfaceContainerLowest,
        border: Border.all(
          color: ov.primaryContainer.withValues(alpha: 0.24),
          width: 2,
        ),
      ),
      child: AnimatedRotation(
        turns: unlocked ? 0.25 : 0.0,
        duration: OvMotion.surfaceEnter,
        curve: OvMotion.surfaceEnterCurve,
        child: OvIcon(
          unlocked ? Symbols.lock_open : Symbols.lock,
          size: size * 0.42,
          color: ov.primaryContainer,
        ),
      ),
    );
  }
}

/// Logo 1A split-O mark inside its container (unlock emblem,
/// register tile, vault-door reveal). [keyholeColor] and
/// [outerRingRadius] are kept for call-site compatibility.
class OpenVaultVaultEmblem extends StatelessWidget {
  const OpenVaultVaultEmblem({
    super.key,
    this.size = 64,
    this.ringColor,
    this.keyholeColor,
    this.outerRingRadius = 21.0,
  });

  final double size;
  final Color? ringColor;
  final Color? keyholeColor;
  final double outerRingRadius;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return OpenVaultMark(size: size * 0.78, color: ringColor ?? ov.onPrimary);
  }
}
