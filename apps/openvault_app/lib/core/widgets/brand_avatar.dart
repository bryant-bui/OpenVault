import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../data/vault_repository.dart';
import '../theme/ov_theme.dart';

class BrandAvatar extends StatelessWidget {
  const BrandAvatar({
    super.key,
    required this.title,
    this.customIconBase64,
    this.fallbackIcon = Symbols.passkey,
    this.size = 44,
    this.tintColor,
  });

  final String title;
  final String? customIconBase64;
  final IconData fallbackIcon;
  final double size;
  final Color? tintColor;

  Uint8List? _decodeBase64Icon() {
    final raw = customIconBase64?.trim();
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
    final ov = context.ov;
    var showFavicons = true;
    try {
      showFavicons = ProviderScope.containerOf(context)
          .read(appSettingsProvider)
          .showFavicons;
    } catch (_) {
      // Safe fallback when pumped without ProviderScope in isolated widget tests.
    }
    final bytes = showFavicons ? _decodeBase64Icon() : null;
    final radius = BorderRadius.circular(size >= 48 ? OvRadius.md : OvRadius.standard);
    final bgColor = tintColor ?? ov.accentSoft;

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
    return _buildFallback(ov, radius, bgColor);
  }

  Widget _buildFallback(
    OpenVaultThemeTokens ov,
    BorderRadius radius,
    Color bgColor,
  ) {
    final cleanTitle = title.trim();
    final initial = cleanTitle.isNotEmpty ? cleanTitle[0].toUpperCase() : null;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: radius,
      ),
      alignment: Alignment.center,
      child: initial != null
          ? Text(
              initial,
              style: TextStyle(
                fontFamily: OpenVaultTheme.displayFontFamily,
                fontSize: size * 0.42,
                fontWeight: FontWeight.w700,
                color: ov.primaryContainer,
              ),
            )
          : Icon(
              fallbackIcon,
              size: size * 0.52,
              color: ov.primaryContainer,
            ),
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [ov.primaryContainer, ov.primary],
        ),
        boxShadow: [
          BoxShadow(
            color: ov.primaryContainer.withValues(alpha: 0.32),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Icon(
        Symbols.shield_lock,
        size: size * 0.54,
        fill: 1.0,
        color: ov.onPrimary,
      ),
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [ov.surfaceContainerLowest, ov.surfaceContainerHigh],
        ),
        border: Border.all(
          color: ov.primaryContainer.withValues(alpha: 0.24),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: ov.primaryContainer.withValues(alpha: 0.22),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: AnimatedRotation(
        turns: unlocked ? 0.25 : 0.0,
        duration: OvMotion.surfaceEnter,
        curve: OvMotion.surfaceEnterCurve,
        child: Icon(
          unlocked ? Symbols.lock_open : Symbols.lock,
          size: size * 0.42,
          fill: 1.0,
          color: ov.primaryContainer,
        ),
      ),
    );
  }
}

/// Exact 64×64 vector OpenVault circular ring + inner disc + keyhole emblem from Stitch.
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
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _VaultEmblemPainter(
          ringColor: ringColor ?? ov.onPrimary,
          keyholeColor: keyholeColor ?? ov.primaryContainer,
          outerRingRadius: outerRingRadius,
        ),
      ),
    );
  }
}

class _VaultEmblemPainter extends CustomPainter {
  const _VaultEmblemPainter({
    required this.ringColor,
    required this.keyholeColor,
    required this.outerRingRadius,
  });

  final Color ringColor;
  final Color keyholeColor;
  final double outerRingRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 64.0;
    canvas.save();
    canvas.scale(s);

    final ringPaint = Paint()
      ..color = ringColor.withValues(alpha: 0.96)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0;
    canvas.drawCircle(const Offset(32, 32), outerRingRadius, ringPaint);

    final discPaint = Paint()..color = ringColor;
    canvas.drawCircle(const Offset(32, 32), 14.0, discPaint);

    final keyPaint = Paint()..color = keyholeColor;
    canvas.drawCircle(const Offset(32, 28.5), 3.6, keyPaint);

    // Rounded trapezoid stem matching SVG `M29.6 31.2H34.4L35.4 39.2C35.5 40 34.9 40.7 34.1 40.7H29.9C29.1 40.7 28.5 40 28.6 39.2L29.6 31.2Z`.
    final path = Path()
      ..moveTo(29.6, 31.2)
      ..lineTo(34.4, 31.2)
      ..lineTo(35.4, 39.2)
      ..cubicTo(35.5, 40.0, 34.9, 40.7, 34.1, 40.7)
      ..lineTo(29.9, 40.7)
      ..cubicTo(29.1, 40.7, 28.5, 40.0, 28.6, 39.2)
      ..close();
    canvas.drawPath(path, keyPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VaultEmblemPainter oldDelegate) {
    return ringColor != oldDelegate.ringColor ||
        keyholeColor != oldDelegate.keyholeColor ||
        outerRingRadius != oldDelegate.outerRingRadius;
  }
}
