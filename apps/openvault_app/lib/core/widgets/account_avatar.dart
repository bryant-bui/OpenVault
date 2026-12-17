import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';

import '../theme/ov_theme.dart';

/// Account avatar. Prefers the E2EE-synced profile image (base64 from the
/// hidden `__openvault_profile__` item, like the legacy app); otherwise
/// resolves the Gravatar for the account email (SHA-256 of the trimmed
/// lowercase email, `d=404` so missing avatars fall back to the initial
/// letter instead of a generated placeholder).
///
/// Stateful on purpose: the decoded bytes / image provider are cached in
/// State and only rebuilt when the source actually changes. Decoding
/// base64 in build() created a brand-new MemoryImage on every rebuild
/// (Home rebuilds every second for the TOTP ticker), so the avatar
/// re-decoded and flickered continuously.
class AccountAvatar extends StatefulWidget {
  const AccountAvatar({
    super.key,
    required this.email,
    required this.displayName,
    this.avatarBase64,
    this.size = 44,
  });

  final String email;
  final String displayName;
  final String? avatarBase64;
  final double size;

  @override
  State<AccountAvatar> createState() => _AccountAvatarState();
}

class _AccountAvatarState extends State<AccountAvatar> {
  ImageProvider? _provider;
  String? _providerSource;

  String? get _gravatarUrl {
    final e = widget.email.trim().toLowerCase();
    if (e.isEmpty || !e.contains('@')) return null;
    final hash = sha256.convert(utf8.encode(e)).toString();
    return 'https://www.gravatar.com/avatar/$hash?s=256&d=404';
  }

  /// Returns a cached provider; re-decodes/re-fetches only when the
  /// base64 payload or email actually changed since last build.
  ImageProvider? _resolveProvider() {
    final b64 = widget.avatarBase64?.trim();
    if (b64 != null && b64.isNotEmpty) {
      if (_providerSource != b64) {
        try {
          final bytes = base64Decode(b64.split(',').last);
          _provider = ResizeImage(
            MemoryImage(bytes),
            width: (widget.size * 3).round(),
            height: (widget.size * 3).round(),
          );
          _providerSource = b64;
        } catch (_) {
          _provider = null;
          _providerSource = b64;
        }
      }
      if (_provider != null) return _provider;
    }
    final url = _gravatarUrl;
    if (url == null) return null;
    if (_providerSource != url) {
      _provider = ResizeImage(
        NetworkImage(url),
        width: (widget.size * 3).round(),
        height: (widget.size * 3).round(),
      );
      _providerSource = url;
    }
    return _provider;
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final size = widget.size;
    final name = widget.displayName.trim();
    final initial = name.isNotEmpty
        ? name[0].toUpperCase()
        : (widget.email.trim().isNotEmpty
              ? widget.email.trim()[0].toUpperCase()
              : 'O');
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ov.primaryContainer,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: OpenVaultTheme.displayFontFamily,
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          color: ov.onPrimaryContainer,
        ),
      ),
    );
    final provider = _resolveProvider();
    if (provider == null) return fallback;
    return ClipOval(
      child: Image(
        image: provider,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }
}
