import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';

/// 1:1 Stitch 3D Depth Wallet Stack supporting all 4 Financial categories:
/// Payment Cards, Bank Accounts, Crypto Wallets, and 3D Membership Cards.
class FinancialWalletStack extends ConsumerStatefulWidget {
  const FinancialWalletStack({
    super.key,
    required this.items,
    required this.isVi,
    this.expanded = false,
    this.onExpandedChanged,
  });

  final List<VaultItem> items;
  final bool isVi;
  final bool expanded;
  final ValueChanged<bool>? onExpandedChanged;

  @override
  ConsumerState<FinancialWalletStack> createState() =>
      _FinancialWalletStackState();
}

class _FinancialWalletStackState extends ConsumerState<FinancialWalletStack> {
  int? _activeIndex;
  bool? _expandedOverride;
  String? _openDeleteId;
  bool get _expanded => _expandedOverride ?? widget.expanded;

  void _setExpanded(bool value) {
    if (_expanded == value) return;
    setState(() {
      _expandedOverride = value;
      _openDeleteId = null;
    });
    widget.onExpandedChanged?.call(value);
    HapticFeedback.selectionClick();
  }

  Future<void> _confirmDelete(VaultItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(widget.isVi ? 'Xoá thẻ này?' : 'Delete this card?'),
        content: Text(widget.isVi
            ? '"${item.name}" sẽ được đưa vào thùng rác.'
            : '"${item.name}" will be moved to trash.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(widget.isVi ? 'Huỷ' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(widget.isVi ? 'Xoá' : 'Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final done =
        await ref.read(vaultStateProvider.notifier).syncSoftDelete(item.id);
    if (!mounted) return;
    setState(() => _openDeleteId = null);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text(done
            ? (widget.isVi ? 'Đã xoá ${item.name}' : 'Deleted ${item.name}')
            : (widget.isVi
                ? 'Chưa xoá được, thử lại sau'
                : 'Could not delete, try again')),
        behavior: SnackBarBehavior.floating,
      ));
  }

  Widget _swipeWrap(VaultItem item, Widget child) {
    return _SwipeDeleteCard(
      key: ValueKey('swipe-${item.id}'),
      isVi: widget.isVi,
      open: _openDeleteId == item.id,
      onOpenChanged: (open) =>
          setState(() => _openDeleteId = open ? item.id : null),
      onDelete: () => _confirmDelete(item),
      child: child,
    );
  }

  final Set<String> _flippedIds = <String>{};
  final Set<String> _revealedIds = <String>{};

  void _handleCardTap(int index, String id) {
    setState(() {
      if (_expanded || _activeIndex == index || widget.items.length == 1) {
        if (_flippedIds.contains(id)) {
          _flippedIds.remove(id);
        } else {
          _flippedIds.add(id);
        }
      } else {
        _activeIndex = index;
      }
    });
  }

  void _toggleFlip(String id) {
    setState(() {
      if (_flippedIds.contains(id)) {
        _flippedIds.remove(id);
      } else {
        _flippedIds.add(id);
      }
    });
  }

  void _toggleReveal(String id) {
    setState(() {
      if (_revealedIds.contains(id)) {
        _revealedIds.remove(id);
      } else {
        _revealedIds.add(id);
      }
    });
  }

  void _copyValue(BuildContext context, String value, String label) {
    if (value.trim().isEmpty) return;
    ref.read(clipboardCountdownProvider.notifier).copySensitive(
          label: label,
          value: value,
        );
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            widget.isVi ? 'Đã sao chép $label' : 'Copied $label',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1600),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();

    if (_expanded || items.length == 1) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragEnd: (details) {
          final dy = details.velocity.pixelsPerSecond.dy;
          if (dy < -250) _setExpanded(false);
        },
        child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: OvSpacing.gutterMd),
            _swipeWrap(
              items[i],
              _WalletFlipCard(
                index: i,
                item: items[i],
                isVi: widget.isVi,
                flipped: _flippedIds.contains(items[i].id),
                revealed: _revealedIds.contains(items[i].id),
                onTapCard: () => _handleCardTap(i, items[i].id),
                onToggleFlip: () => _toggleFlip(items[i].id),
                onToggleReveal: () => _toggleReveal(items[i].id),
                onCopy: (val, lbl) => _copyValue(context, val, lbl),
              ),
            ),
          ],
        ],
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragEnd: (details) {
        final dy = details.velocity.pixelsPerSecond.dy;
        if (dy > 250) {
          _setExpanded(true);
        } else if (dy < -250) {
          _setExpanded(false);
        }
      },
      child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 350.0;
        final cardHeight = width / (85.6 / 53.98);
        const collapsedStep = 66.0;
        final activeIdx = _activeIndex;
        final hasActive = activeIdx != null && activeIdx < items.length;

        final tops = <double>[];
        double cursor = 0.0;
        for (var i = 0; i < items.length; i++) {
          tops.add(cursor);
          if (hasActive && i == activeIdx) {
            cursor += cardHeight + 16.0;
          } else {
            cursor += collapsedStep;
          }
        }
        final totalHeight = tops.last + cardHeight + 12.0;

        return SizedBox(
          height: totalHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < items.length; i++)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 380),
                  curve: OvMotion.surfaceEnterCurve,
                  top: tops[i],
                  left: 0,
                  right: 0,
                  child: _buildDepthTransformedCard(
                    context,
                    index: i,
                    item: items[i],
                    activeIndex: activeIdx,
                    total: items.length,
                  ),
                ),
            ],
          ),
        );
      },
      ),
    );
  }

  Widget _buildDepthTransformedCard(
    BuildContext context, {
    required int index,
    required VaultItem item,
    required int? activeIndex,
    required int total,
  }) {
    final isSelected = activeIndex == index;
    final hasOtherActive = activeIndex != null && !isSelected;
    final depth = (total - 1 - index).toDouble();
    final scale = isSelected
        ? 1.02
        : (hasOtherActive
            ? (0.94 - depth * 0.03).clamp(0.82, 0.96)
            : (1.0 - depth * 0.036).clamp(0.84, 1.0));
    final rotateX = isSelected ? 0.0 : -(depth * 0.045);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 380),
      curve: OvMotion.surfaceEnterCurve,
      transformAlignment: Alignment.topCenter,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0009)
        ..scaleByDouble(scale, scale, 1.0, 1.0)
        ..rotateX(rotateX),
      child: _swipeWrap(
        item,
        _WalletFlipCard(
        index: index,
        item: item,
        isVi: widget.isVi,
        flipped: _flippedIds.contains(item.id),
        revealed: _revealedIds.contains(item.id),
        onTapCard: () => _handleCardTap(index, item.id),
        onToggleFlip: () => _toggleFlip(item.id),
        onToggleReveal: () => _toggleReveal(item.id),
        onCopy: (val, lbl) => _copyValue(context, val, lbl),
        ),
      ),
    );
  }
}

/// Stitch 026 swipe tray: drag card left/right (>48) snaps to 76 revealing
/// a round red delete button on the opposite side; tap it to confirm delete.
class _SwipeDeleteCard extends StatefulWidget {
  const _SwipeDeleteCard({
    super.key,
    required this.isVi,
    required this.open,
    required this.onOpenChanged,
    required this.onDelete,
    required this.child,
  });
  final bool isVi;
  final bool open;
  final ValueChanged<bool> onOpenChanged;
  final VoidCallback onDelete;
  final Widget child;
  @override
  State<_SwipeDeleteCard> createState() => _SwipeDeleteCardState();
}

class _SwipeDeleteCardState extends State<_SwipeDeleteCard> {
  double _dx = 0;
  bool _dragging = false;

  @override
  void didUpdateWidget(covariant _SwipeDeleteCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.open && oldWidget.open && !_dragging) {
      setState(() => _dx = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (_dx.abs() > 12)
          Positioned.fill(
            child: Align(
              alignment:
                  _dx > 0 ? Alignment.centerLeft : Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Material(
                  color: ov.error,
                  shape: const CircleBorder(),
                  elevation: 4,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: widget.onDelete,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(Symbols.delete,
                          color: ov.onError, size: 24),
                    ),
                  ),
                ),
              ),
            ),
          ),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => _dragging = true,
          onHorizontalDragUpdate: (details) {
            setState(() {
              _dx = (_dx + details.delta.dx).clamp(-110.0, 110.0);
            });
          },
          onHorizontalDragEnd: (_) {
            _dragging = false;
            setState(() {
              if (_dx > 48) {
                _dx = 76;
              } else if (_dx < -48) {
                _dx = -76;
              } else {
                _dx = 0;
              }
            });
            widget.onOpenChanged(_dx != 0);
          },
          onHorizontalDragCancel: () {
            _dragging = false;
            setState(() => _dx = widget.open ? _dx.sign * 76 : 0);
          },
          child: AnimatedContainer(
            duration: _dragging
                ? Duration.zero
                : const Duration(milliseconds: 250),
            curve: const Cubic(0.22, 1, 0.36, 1),
            transform: Matrix4.translationValues(_dx, 0, 0),
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _WalletFlipCard extends StatefulWidget {
  const _WalletFlipCard({
    required this.index,
    required this.item,
    required this.isVi,
    required this.flipped,
    required this.revealed,
    required this.onTapCard,
    required this.onToggleFlip,
    required this.onToggleReveal,
    required this.onCopy,
  });

  final int index;
  final VaultItem item;
  final bool isVi;
  final bool flipped;
  final bool revealed;
  final VoidCallback onTapCard;
  final VoidCallback onToggleFlip;
  final VoidCallback onToggleReveal;
  final void Function(String value, String label) onCopy;

  @override
  State<_WalletFlipCard> createState() => _WalletFlipCardState();
}

class _WalletFlipCardState extends State<_WalletFlipCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipCtrl;

  @override
  void initState() {
    super.initState();
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: widget.flipped ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant _WalletFlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.flipped != oldWidget.flipped) {
      if (widget.flipped) {
        _flipCtrl.forward();
      } else {
        _flipCtrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _flipCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTapCard,
      child: AspectRatio(
        aspectRatio: 85.6 / 53.98,
        child: AnimatedBuilder(
          animation: _flipCtrl,
          builder: (context, _) {
            final angle = _flipCtrl.value * math.pi;
            final showBack = angle > math.pi / 2;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..rotateY(angle),
              child: showBack
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.rotationY(math.pi),
                      child: _WalletCardBack(
                        item: widget.item,
                        isVi: widget.isVi,
                        revealed: widget.revealed,
                        onToggleFlip: widget.onToggleFlip,
                        onToggleReveal: widget.onToggleReveal,
                        onCopy: widget.onCopy,
                      ),
                    )
                  : _WalletCardFront(
                      index: widget.index,
                      item: widget.item,
                      isVi: widget.isVi,
                      revealed: widget.revealed,
                      onToggleReveal: widget.onToggleReveal,
                      onCopy: widget.onCopy,
                    ),
            );
          },
        ),
      ),
    );
  }
}

({List<Color> colors, Color shadow}) _cardGradient(
  int index,
  OpenVaultThemeTokens ov,
) {
  return switch (index % 4) {
    0 => (
        colors: [ov.primary, ov.primaryContainer],
        shadow: ov.primaryContainer,
      ),
    1 => (
        colors: [ov.onSecondaryContainer, ov.secondary],
        shadow: ov.secondary,
      ),
    2 => (
        colors: [ov.tertiary, ov.tertiaryContainer],
        shadow: ov.tertiary,
      ),
    _ => (
        colors: [ov.inverseSurface, ov.primary],
        shadow: ov.inverseSurface,
      ),
  };
}

String _initials(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return 'OV';
  if (words.length == 1) {
    return words.first.substring(0, math.min(3, words.first.length)).toUpperCase();
  }
  return '${words.first[0]}${words[1][0]}'.toUpperCase();
}

String _maskMiddle(String raw) {
  final clean = raw.replaceAll(RegExp(r'\s+'), '');
  if (clean.length <= 4) return '••••';
  return '•••• •••• ${clean.substring(clean.length - 4)}';
}

String _groupDigits(String raw) {
  final clean = raw.replaceAll(RegExp(r'\s+'), '');
  final buf = StringBuffer();
  for (var i = 0; i < clean.length; i++) {
    if (i > 0 && i % 4 == 0) buf.write(' ');
    buf.write(clean[i]);
  }
  return buf.toString();
}

class _WalletCardFront extends StatelessWidget {
  const _WalletCardFront({
    required this.index,
    required this.item,
    required this.isVi,
    required this.revealed,
    required this.onToggleReveal,
    required this.onCopy,
  });

  final int index;
  final VaultItem item;
  final bool isVi;
  final bool revealed;
  final VoidCallback onToggleReveal;
  final void Function(String value, String label) onCopy;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final palette = _cardGradient(index, ov);
    final isCrypto = item.kind == VaultItemKind.cryptoWallet;

    final (subtitle, leftLabel, leftValue, rightLabel, rightValue, copyTarget) =
        switch (item.kind) {
      VaultItemKind.paymentCard => () {
          final brand = item.cardBrand?.trim() ?? '';
          final holder = item.cardHolderName?.trim() ?? '';
          final subParts = [
            if (brand.isNotEmpty) brand,
            if (holder.isNotEmpty) holder,
          ];
          final num = item.cardNumber?.trim() ?? '';
          final expM = item.cardExpMonth?.trim() ?? '';
          final expY = item.cardExpYear?.trim() ?? '';
          final exp = (expM.isNotEmpty && expY.isNotEmpty) ? '$expM/$expY' : '—';
          return (
            subParts.isNotEmpty
                ? subParts.join(' · ')
                : (isVi ? 'Thẻ thanh toán' : 'Payment Card'),
            isVi ? 'Số thẻ' : 'Card Number',
            num.isEmpty
                ? '—'
                : (revealed ? _groupDigits(num) : _maskMiddle(num)),
            isVi ? 'Hết hạn' : 'Expires',
            exp,
            num,
          );
        }(),
      VaultItemKind.bankAccount => () {
          final type = item.fieldValue('account_type')?.trim() ?? '';
          final branch = item.fieldValue('branch')?.trim() ?? '';
          final subParts = [
            if (type.isNotEmpty) type,
            if (branch.isNotEmpty) branch,
          ];
          final acct = item.fieldValue('account_number')?.trim() ?? '';
          final swift = item.fieldValue('swift_bic')?.trim() ?? '';
          return (
            subParts.isNotEmpty
                ? subParts.join(' · ')
                : (isVi ? 'Tài khoản ngân hàng' : 'Bank Account'),
            isVi ? 'Số tài khoản' : 'Account No.',
            acct.isEmpty
                ? '—'
                : (revealed ? _groupDigits(acct) : _maskMiddle(acct)),
            'SWIFT',
            swift.isEmpty ? '—' : swift,
            acct,
          );
        }(),
      VaultItemKind.cryptoWallet => () {
          final net = item.fieldValue('network')?.trim() ?? '';
          final addr = item.fieldValue('address')?.trim() ?? '';
          final sym = item.fieldValue('symbol')?.trim() ?? '';
          return (
            net.isNotEmpty
                ? net
                : (isVi ? 'Ví tiền mã hóa' : 'Crypto Wallet'),
            isVi ? 'Địa chỉ ví' : 'Wallet Address',
            addr.isEmpty ? '—' : _shortAddress(addr),
            'TOKEN',
            sym.isEmpty ? '—' : sym,
            addr,
          );
        }(),
      _ => () {
          final issuer = item.fieldValue('issuer')?.trim() ?? '';
          final tier = item.fieldValue('tier')?.trim() ?? '';
          final subParts = [
            if (issuer.isNotEmpty) issuer,
            if (tier.isNotEmpty) tier,
          ];
          final memberId = item.fieldValue('member_id')?.trim() ?? '';
          final exp = item.fieldValue('expiry_date')?.trim() ?? '';
          return (
            subParts.isNotEmpty
                ? subParts.join(' · ')
                : (isVi ? 'Thẻ hội viên' : 'Membership Card'),
            isVi ? 'Mã hội viên' : 'Member ID',
            memberId.isEmpty
                ? '—'
                : (revealed ? _groupDigits(memberId) : _maskMiddle(memberId)),
            isVi ? 'Hết hạn' : 'Expires',
            exp.isEmpty ? '—' : exp,
            memberId,
          );
        }(),
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(OvRadius.xl),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: palette.colors,
          ),
          borderRadius: BorderRadius.circular(OvRadius.xl),
          border: Border.all(
            color: ov.onPrimary.withValues(alpha: 0.28),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: palette.shadow.withValues(alpha: 0.36),
              blurRadius: 28,
              spreadRadius: -8,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: CustomPaint(
          painter: _CardRingsPainter(color: ov.onPrimary),
          child: Padding(
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: ov.surfaceBright.withValues(alpha: 0.20),
                        borderRadius: BorderRadius.circular(OvRadius.md),
                      ),
                      alignment: Alignment.center,
                      child: isCrypto
                          ? Icon(
                              Symbols.account_balance_wallet,
                              size: 20,
                              color: ov.onPrimary,
                            )
                          : Text(
                              _initials(item.name),
                              style: textTheme.labelLarge?.copyWith(
                                fontFamily: OpenVaultTheme.displayFontFamily,
                                color: ov.onPrimary,
                              ),
                            ),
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
                            style: textTheme.titleMedium
                                ?.copyWith(color: ov.onPrimary),
                          ),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onPrimary.withValues(alpha: 0.90),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    InkWell(
                      onTap: isCrypto
                          ? (copyTarget.isEmpty
                              ? null
                              : () => onCopy(copyTarget, item.name))
                          : onToggleReveal,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isCrypto
                              ? ov.surfaceBright
                              : ov.surfaceBright.withValues(alpha: 0.20),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          isCrypto
                              ? Symbols.content_copy
                              : (revealed
                                  ? Symbols.visibility_off
                                  : Symbols.visibility),
                          size: 18,
                          color: isCrypto ? ov.onSurface : ov.onPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            leftLabel,
                            style: textTheme.labelSmall?.copyWith(
                              color: ov.onPrimary.withValues(alpha: 0.88),
                            ),
                          ),
                          Text(
                            leftValue,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OpenVaultTheme.monoStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: ov.onPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    if (isCrypto)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OvSpacing.gutterSm,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: ov.surfaceBright,
                          borderRadius: BorderRadius.circular(OvRadius.full),
                        ),
                        child: Text(
                          rightValue,
                          style: textTheme.labelSmall
                              ?.copyWith(color: ov.onSurface),
                        ),
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            rightLabel,
                            style: textTheme.labelSmall?.copyWith(
                              color: ov.onPrimary.withValues(alpha: 0.88),
                            ),
                          ),
                          Text(
                            rightValue,
                            style: OpenVaultTheme.monoStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ov.onPrimary,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _shortAddress(String raw) {
    final s = raw.trim();
    if (s.length <= 12) return s;
    return '${s.substring(0, 5)}...${s.substring(s.length - 4)}';
  }
}

class _WalletCardBack extends StatelessWidget {
  const _WalletCardBack({
    required this.item,
    required this.isVi,
    required this.revealed,
    required this.onToggleFlip,
    required this.onToggleReveal,
    required this.onCopy,
  });

  final VaultItem item;
  final bool isVi;
  final bool revealed;
  final VoidCallback onToggleFlip;
  final VoidCallback onToggleReveal;
  final void Function(String value, String label) onCopy;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;

    final copyText = switch (item.kind) {
      VaultItemKind.paymentCard => item.cardNumber?.trim() ?? '',
      VaultItemKind.bankAccount =>
        item.fieldValue('account_number')?.trim() ?? '',
      VaultItemKind.cryptoWallet =>
        item.fieldValue('seed_phrase')?.trim() ?? '',
      _ => item.fieldValue('member_id')?.trim() ?? '',
    };

    final backSubtitle = switch (item.kind) {
      VaultItemKind.paymentCard =>
        isVi ? '${item.name} · Chi tiết thẻ' : '${item.name} · Card Details',
      VaultItemKind.bankAccount =>
        isVi ? '${item.name} · Tài khoản' : '${item.name} · Account',
      VaultItemKind.cryptoWallet => isVi
          ? '${item.name} · Cụm từ khôi phục'
          : '${item.name} · Recovery Phrase',
      _ => isVi ? '${item.name} · Quét mã' : '${item.name} · Scan Code',
    };

    return Container(
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(OvRadius.xl),
        boxShadow: [
          BoxShadow(
            color: ov.secondary.withValues(alpha: 0.14),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Back Header
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: item.kind == VaultItemKind.cryptoWallet
                      ? ov.warningSoft
                      : ov.secondaryContainer.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(OvRadius.sm),
                ),
                alignment: Alignment.center,
                child: item.kind == VaultItemKind.cryptoWallet
                    ? Icon(Symbols.key, size: 16, color: ov.warning)
                    : Text(
                        _initials(item.name),
                        style: textTheme.labelSmall?.copyWith(
                          fontFamily: OpenVaultTheme.displayFontFamily,
                          color: ov.primary,
                        ),
                      ),
              ),
              const SizedBox(width: OvSpacing.gutterXs),
              Expanded(
                child: Text(
                  backSubtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(color: ov.onSurface),
                ),
              ),
              if (item.kind == VaultItemKind.cryptoWallet ||
                  item.kind == VaultItemKind.paymentCard ||
                  item.kind == VaultItemKind.bankAccount) ...[
                _BackActionBtn(
                  icon: revealed ? Symbols.visibility_off : Symbols.visibility,
                  color: ov.onSurfaceVariant,
                  onTap: onToggleReveal,
                ),
                const SizedBox(width: 4),
              ],
              if (copyText.isNotEmpty) ...[
                _BackActionBtn(
                  icon: Symbols.content_copy,
                  color: ov.primary,
                  onTap: () => onCopy(copyText, item.name),
                ),
                const SizedBox(width: 4),
              ],
              _BackActionBtn(
                icon: Symbols.threesixty,
                color: ov.onSurfaceVariant,
                onTap: onToggleFlip,
              ),
            ],
          ),
          // Center Back Content per Kind
          Flexible(child: _buildBackCenter(context, ov)),
          // Back Footer
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  isVi ? 'Chạm thẻ để lật lại' : 'Tap card to flip',
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
              ),
              InkWell(
                onTap: () => context.push('/items/detail/${item.id}'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isVi ? 'Chi tiết' : 'Details',
                      style: textTheme.labelSmall?.copyWith(color: ov.primary),
                    ),
                    const SizedBox(width: 2),
                    Icon(Symbols.arrow_forward, size: 15, color: ov.primary),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBackCenter(BuildContext context, OpenVaultThemeTokens ov) {
    final textTheme = Theme.of(context).textTheme;
    if (item.kind == VaultItemKind.membershipCard) {
      final memberId = item.fieldValue('member_id')?.trim() ?? '';
      final qrData = (item.fieldValue('barcode_value')?.trim().isNotEmpty == true)
          ? item.fieldValue('barcode_value')!.trim()
          : memberId;
      if (qrData.isEmpty) {
        return Center(
          child: Text(
            isVi ? 'Chưa có mã hội viên' : 'No member ID saved',
            style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
          ),
        );
      }
      return Row(
        children: [
          QrImageView(
            data: qrData,
            size: 68,
            padding: EdgeInsets.zero,
            eyeStyle: QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: ov.onSurface,
            ),
            dataModuleStyle: QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: ov.onSurface,
            ),
          ),
          const SizedBox(width: OvSpacing.gutterMd),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 32,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _BarcodeStripesPainter(color: ov.onSurface),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  memberId.isEmpty ? qrData : memberId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 12,
                    color: ov.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (item.kind == VaultItemKind.cryptoWallet) {
      final seedStr = item.fieldValue('seed_phrase')?.trim() ?? '';
      final words = seedStr.isEmpty
          ? const <String>[]
          : seedStr
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .take(12)
              .toList();
      if (words.isEmpty) {
        return Center(
          child: Text(
            isVi ? 'Chưa lưu cụm từ khôi phục' : 'No recovery phrase saved',
            style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
          ),
        );
      }
      final rowCount = (words.length / 3).ceil();
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var row = 0; row < rowCount; row++) ...[
            if (row > 0) const SizedBox(height: 3),
            Row(
              children: [
                for (var col = 0; col < 3; col++) ...[
                  if (col > 0) const SizedBox(width: 4),
                  Expanded(
                    child: (row * 3 + col) >= words.length
                        ? const SizedBox.shrink()
                        : Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${row * 3 + col + 1}. ${revealed ? words[row * 3 + col] : "•••••"}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OpenVaultTheme.monoStyle(
                                fontSize: 10,
                                color: ov.onSurface,
                              ),
                            ),
                          ),
                  ),
                ],
              ],
            ),
          ],
        ],
      );
    }

    final isCard = item.kind == VaultItemKind.paymentCard;
    final row1Label = isCard
        ? (isVi ? 'Chủ thẻ' : 'Holder')
        : (isVi ? 'Chủ TK' : 'Holder');
    final rawHolder = isCard
        ? item.cardHolderName?.trim()
        : item.fieldValue('holder_name')?.trim();
    final row1Value =
        (rawHolder == null || rawHolder.isEmpty) ? '—' : rawHolder;
    final row2Label = isCard
        ? (isVi ? 'Số thẻ' : 'Number')
        : (isVi ? 'Số TK' : 'Account');
    final rawNum = isCard
        ? (item.cardNumber?.trim() ?? '')
        : (item.fieldValue('account_number')?.trim() ?? '');
    final row2Value = rawNum.isEmpty
        ? '—'
        : (revealed ? _groupDigits(rawNum) : _maskMiddle(rawNum));
    final leftBottomLabel = isCard
        ? (isVi ? 'Hết hạn' : 'Exp')
        : (isVi ? 'Chi nhánh' : 'Branch');
    final rawExpM = item.cardExpMonth?.trim() ?? '';
    final rawExpY = item.cardExpYear?.trim() ?? '';
    final rawBranch = item.fieldValue('branch')?.trim() ?? '';
    final leftBottomValue = isCard
        ? ((rawExpM.isNotEmpty && rawExpY.isNotEmpty)
            ? '$rawExpM/$rawExpY'
            : '—')
        : (rawBranch.isEmpty ? '—' : rawBranch);
    final rightBottomLabel = isCard ? 'CVV' : 'SWIFT';
    final rawCvv = item.cardCode?.trim() ?? '';
    final rawSwift = item.fieldValue('swift_bic')?.trim() ?? '';
    final rightBottomValue = isCard
        ? (rawCvv.isEmpty ? '—' : (revealed ? rawCvv : '•••'))
        : (rawSwift.isEmpty ? '—' : rawSwift);

    return Container(
      decoration: BoxDecoration(
        color: ov.surfaceContainerLow.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(OvRadius.sm),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TableLine(label: row1Label, value: row1Value, mono: false),
          Divider(height: 1, color: ov.outlineVariant.withValues(alpha: 0.45)),
          _TableLine(label: row2Label, value: row2Value, mono: true),
          Divider(height: 1, color: ov.outlineVariant.withValues(alpha: 0.45)),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        leftBottomLabel,
                        style: textTheme.bodySmall
                            ?.copyWith(fontSize: 11, color: ov.onSurfaceVariant),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          leftBottomValue,
                          overflow: TextOverflow.ellipsis,
                          style: OpenVaultTheme.monoStyle(
                            fontSize: 11,
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 22,
                color: ov.outlineVariant.withValues(alpha: 0.45),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        rightBottomLabel,
                        style: textTheme.bodySmall
                            ?.copyWith(fontSize: 11, color: ov.onSurfaceVariant),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          rightBottomValue,
                          overflow: TextOverflow.ellipsis,
                          style: OpenVaultTheme.monoStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: ov.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TableLine extends StatelessWidget {
  const _TableLine({
    required this.label,
    required this.value,
    required this.mono,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterSm,
        vertical: 4,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: textTheme.bodySmall
                ?.copyWith(fontSize: 11, color: ov.onSurfaceVariant),
          ),
          const SizedBox(width: OvSpacing.gutterSm),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mono
                  ? OpenVaultTheme.monoStyle(fontSize: 12, color: ov.onSurface)
                  : textTheme.labelSmall?.copyWith(color: ov.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}

class _BackActionBtn extends StatelessWidget {
  const _BackActionBtn({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OvRadius.full),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: ov.surfaceContainerLow,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

class _CardRingsPainter extends CustomPainter {
  const _CardRingsPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.88, size.height * 0.24);
    for (final spec in [
      (r: 40.0, a: 0.14),
      (r: 74.0, a: 0.10),
      (r: 108.0, a: 0.06),
    ]) {
      canvas.drawCircle(
        center,
        spec.r,
        Paint()
          ..color = color.withValues(alpha: spec.a)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CardRingsPainter oldDelegate) =>
      color != oldDelegate.color;
}

class _BarcodeStripesPainter extends CustomPainter {
  const _BarcodeStripesPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const widths = [3, 5, 2, 4, 3, 6, 2, 4, 5, 2, 4, 3, 5, 2, 4, 6, 3, 4, 2, 5];
    final paint = Paint()..color = color;
    double x = 0;
    for (var i = 0; i < widths.length && x < size.width; i++) {
      final w = widths[i].toDouble();
      canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      x += w + (i.isEven ? 3.5 : 2.5);
    }
  }

  @override
  bool shouldRepaint(covariant _BarcodeStripesPainter oldDelegate) =>
      color != oldDelegate.color;
}
