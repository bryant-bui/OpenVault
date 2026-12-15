import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../l10n/app_localizations.dart';
import '../theme/ov_theme.dart';

class MembershipCardData {
  const MembershipCardData({
    required this.id,
    required this.title,
    required this.memberId,
    this.issuer,
    this.tier,
    this.holderName,
    this.expiryDate,
    this.barcodeValue,
    this.brandColor,
  });

  final String id;
  final String title;
  final String memberId;
  final String? issuer;
  final String? tier;
  final String? holderName;
  final String? expiryDate;
  final String? barcodeValue;
  final Color? brandColor;
}

class MembershipCard3D extends StatefulWidget {
  const MembershipCard3D({
    super.key,
    required this.card,
    this.height = 200,
    this.onTapFlip,
  });

  final MembershipCardData card;
  final double height;
  final VoidCallback? onTapFlip;

  @override
  State<MembershipCard3D> createState() => _MembershipCard3DState();
}

class _MembershipCard3DState extends State<MembershipCard3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _isFlipped = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: OvMotion.surfaceEnter,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleFlip() {
    setState(() {
      _isFlipped = !_isFlipped;
      if (_isFlipped) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
    widget.onTapFlip?.call();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final baseColor = widget.card.brandColor ?? ov.primaryContainer;

    return GestureDetector(
      onTap: _toggleFlip,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final angle = _controller.value * math.pi;
          final showBack = angle > math.pi / 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0014)
              ..rotateY(angle),
            child: showBack
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: _buildBackFace(ov, l10n, baseColor),
                  )
                : _buildFrontFace(ov, l10n, baseColor),
          );
        },
      ),
    );
  }

  Widget _buildFrontFace(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    Color baseColor,
  ) {
    return Container(
      height: widget.height,
      width: double.infinity,
      padding: const EdgeInsets.all(OvSpacing.gutterXl),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(OvRadius.xl),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            baseColor,
            Color.lerp(baseColor, ov.primary, 0.45) ?? ov.primary,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: baseColor.withValues(alpha: 0.34),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.card.issuer ?? widget.card.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: OpenVaultTheme.displayFontFamily,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: ov.onPrimary,
                  ),
                ),
              ),
              if (widget.card.tier != null && widget.card.tier!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: OvSpacing.gutterXs,
                  ),
                  decoration: BoxDecoration(
                    color: ov.onPrimary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Text(
                    widget.card.tier!.toUpperCase(),
                    style: TextStyle(
                      fontFamily: OpenVaultTheme.sansFontFamily,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: ov.onPrimary,
                    ),
                  ),
                ),
            ],
          ),
          const Spacer(),
          Text(
            widget.card.memberId,
            style: OpenVaultTheme.monoStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: ov.onPrimary,
            ),
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.card.holderName ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: OpenVaultTheme.sansFontFamily,
                    fontSize: 13,
                    color: ov.onPrimary.withValues(alpha: 0.85),
                  ),
                ),
              ),
              Icon(
                Symbols.flip,
                size: 18,
                color: ov.onPrimary.withValues(alpha: 0.85),
              ),
              const SizedBox(width: OvSpacing.gutterXs),
              Text(
                l10n.flipCard,
                style: TextStyle(
                  fontFamily: OpenVaultTheme.sansFontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: ov.onPrimary.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBackFace(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    Color baseColor,
  ) {
    final qrPayload =
        (widget.card.barcodeValue != null && widget.card.barcodeValue!.isNotEmpty)
            ? widget.card.barcodeValue!
            : widget.card.memberId;

    return Container(
      height: widget.height,
      width: double.infinity,
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(OvRadius.xl),
        color: ov.surfaceContainerLowest,
        border: Border.all(
          color: baseColor.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: baseColor.withValues(alpha: 0.24),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(OvSpacing.gutterSm),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLow,
              borderRadius: BorderRadius.circular(OvRadius.md),
            ),
            child: QrImageView(
              data: qrPayload,
              version: QrVersions.auto,
              size: widget.height - 64,
              eyeStyle: QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: ov.onSurface,
              ),
              dataModuleStyle: QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: ov.onSurface,
              ),
            ),
          ),
          const SizedBox(width: OvSpacing.gutterLg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  widget.card.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: OvSpacing.gutterXs),
                Text(
                  widget.card.memberId,
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 13,
                    color: ov.primary,
                  ),
                ),
                if (widget.card.expiryDate != null) ...[
                  const SizedBox(height: OvSpacing.gutterXs),
                  Text(
                    widget.card.expiryDate!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const Spacer(),
                Row(
                  children: [
                    Icon(Symbols.flip, size: 16, color: ov.primaryContainer),
                    const SizedBox(width: OvSpacing.gutterXs),
                    Text(
                      l10n.flipCard,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: ov.primaryContainer,
                          ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MembershipWalletStack extends StatefulWidget {
  const MembershipWalletStack({
    super.key,
    required this.cards,
    this.onSelectCard,
  });

  final List<MembershipCardData> cards;
  final ValueChanged<MembershipCardData>? onSelectCard;

  @override
  State<MembershipWalletStack> createState() => _MembershipWalletStackState();
}

class _MembershipWalletStackState extends State<MembershipWalletStack> {
  bool _walletMode = true;
  int _expandedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ov = context.ov;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment<bool>(
                value: true,
                icon: const Icon(Symbols.style, size: 18),
                label: Text(l10n.walletStack),
              ),
              ButtonSegment<bool>(
                value: false,
                icon: const Icon(Symbols.view_list, size: 18),
                label: Text(l10n.listView),
              ),
            ],
            selected: {_walletMode},
            onSelectionChanged: (s) => setState(() => _walletMode = s.first),
          ),
        ),
        const SizedBox(height: OvSpacing.gutterMd),
        if (_walletMode)
          SizedBox(
            height: 220 + (widget.cards.length.clamp(1, 5) - 1) * 44.0,
            child: Stack(
              children: [
                for (var i = 0; i < widget.cards.length; i++)
                  AnimatedPositioned(
                    duration: OvMotion.surfaceEnter,
                    curve: OvMotion.surfaceEnterCurve,
                    top: i <= _expandedIndex ? i * 44.0 : i * 44.0 + 130.0,
                    left: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _expandedIndex = i);
                        widget.onSelectCard?.call(widget.cards[i]);
                      },
                      child: i == _expandedIndex
                          ? MembershipCard3D(card: widget.cards[i], height: 196)
                          : Container(
                              height: 76,
                              padding: const EdgeInsets.symmetric(
                                horizontal: OvSpacing.gutterLg,
                                vertical: OvSpacing.gutterMd,
                              ),
                              decoration: BoxDecoration(
                                color: widget.cards[i].brandColor ??
                                    ov.primaryContainer,
                                borderRadius:
                                    BorderRadius.circular(OvRadius.xl),
                              ),
                              child: Text(
                                widget.cards[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: OpenVaultTheme.displayFontFamily,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: ov.onPrimary,
                                ),
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          )
        else
          Column(
            children: [
              for (final card in widget.cards) ...[
                MembershipCard3D(card: card, height: 188),
                const SizedBox(height: OvSpacing.gutterMd),
              ],
            ],
          ),
      ],
    );
  }
}
