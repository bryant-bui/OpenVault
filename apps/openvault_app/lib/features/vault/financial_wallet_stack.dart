import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/data/item_avatar_customization.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../l10n/l10n_ext.dart';
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/ov_popup_dialog.dart';

/// 1:1 Stitch 3D Depth Wallet Stack supporting all 4 Financial categories:
/// Payment Cards, Bank Accounts, Crypto Wallets, and 3D Membership Cards.
class FinancialWalletStack extends ConsumerStatefulWidget {
  const FinancialWalletStack({
    super.key,
    required this.items,
    this.expanded = false,
    this.onExpandedChanged,
  });

  final List<VaultItem> items;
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
  String? _swipeFocusId;
  bool get _expanded => _expandedOverride ?? widget.expanded;

  void _setExpanded(bool value) {
    if (_expanded == value) {
      if (!value && (_flippedIds.isNotEmpty || _activeIndex != null)) {
        setState(() {
          _flippedIds.clear();
          _activeIndex = null;
        });
      }
      return;
    }
    setState(() {
      _expandedOverride = value;
      _openDeleteId = null;
      _swipeFocusId = null;
      if (!value) {
        _flippedIds.clear();
        _activeIndex = null;
      }
    });
    widget.onExpandedChanged?.call(value);
    HapticFeedback.selectionClick();
  }

  Future<void> _confirmDelete(VaultItem item) async {
    final l10n = context.l10n;
    final ok = await ovShowDialog<bool>(
      context: context,
      builder: (context) => OvPopupDialog(
        icon: Symbols.delete_outline,
        tone: OvPopupTone.destructive,
        title: l10n.walletDeleteThisCard,
        message: l10n.walletWillBeMovedToTrash(item.name),
        actions: [
          OvPopupAction.secondary(
            label: l10n.walletCancel,
            onPressed: () => Navigator.pop(context, false),
          ),
          OvPopupAction.destructive(
            label: l10n.walletDelete,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final done = await ref
        .read(vaultStateProvider.notifier)
        .syncSoftDelete(item.id);
    if (!mounted) return;
    setState(() {
      _openDeleteId = null;
      _swipeFocusId = null;
    });
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            done
                ? (l10n.walletNameDeleted(item.name))
                : (l10n.walletCouldNotDeleteTryAgain),
          ),
          behavior: SnackBarBehavior.floating,
          action: done
              ? SnackBarAction(
                  label: context.l10n.localeName.startsWith('vi')
                      ? 'Hoàn tác'
                      : 'Undo',
                  onPressed: () => ref
                      .read(vaultStateProvider.notifier)
                      .syncRestore(item.id),
                )
              : null,
        ),
      );
  }

  Widget _swipeWrap(VaultItem item, Widget child) {
    final dimmed = _swipeFocusId != null && _swipeFocusId != item.id;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: dimmed ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder: (context, t, inner) {
        Widget result = inner!;
        if (t > 0.001) {
          result = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: 3 * t,
              sigmaY: 3 * t,
              tileMode: TileMode.decal,
            ),
            child: result,
          );
        }
        return Opacity(opacity: 1 - 0.68 * t, child: result);
      },
      child: IgnorePointer(
        ignoring: dimmed,
        child: _SwipeDeleteCard(
          key: ValueKey('swipe-${item.id}'),
          open: _openDeleteId == item.id,
          onOpenChanged: (open) => setState(() {
            _openDeleteId = open ? item.id : null;
            if (!open && _swipeFocusId == item.id) _swipeFocusId = null;
          }),
          onFocusChanged: (focused) => setState(() {
            if (focused) {
              _swipeFocusId = item.id;
            } else if (_swipeFocusId == item.id && _openDeleteId != item.id) {
              _swipeFocusId = null;
            }
          }),
          onDelete: () => _confirmDelete(item),
          child: child,
        ),
      ),
    );
  }

  final Set<String> _flippedIds = <String>{};

  /// Persisted wallet order lives in an encrypted custom field on
  /// each item (synced through the optimistic outbox), so long-press
  /// reorder survives restart and reaches other devices.
  List<VaultItem> _orderedItems(List<VaultItem> items) {
    final indexed = items.asMap().entries.toList()
      ..sort((a, b) {
        final ao = int.tryParse(a.value.fieldValue('_ov_wallet_order') ?? '');
        final bo = int.tryParse(b.value.fieldValue('_ov_wallet_order') ?? '');
        if (ao != null && bo != null && ao != bo) return ao.compareTo(bo);
        if (ao != null && bo == null) return -1;
        if (ao == null && bo != null) return 1;
        return a.key.compareTo(b.key);
      });
    return [for (final e in indexed) e.value];
  }

  void _reorder(String draggedId, String targetId) {
    final items = _orderedItems(widget.items);
    final from = items.indexWhere((i) => i.id == draggedId);
    final to = items.indexWhere((i) => i.id == targetId);
    if (from < 0 || to < 0 || from == to) return;
    final moved = items.removeAt(from);
    items.insert(to, moved);
    final notifier = ref.read(vaultStateProvider.notifier);
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.fieldValue('_ov_wallet_order') == '$i') continue;
      final fields = [
        for (final f in item.customFields)
          if (f.name != '_ov_wallet_order') f,
        VaultCustomField(name: '_ov_wallet_order', value: '$i', type: 0),
      ];
      notifier.saveItemOptimistic(item.copyWith(customFields: fields));
    }
    HapticFeedback.selectionClick();
    setState(() => _activeIndex = null);
  }

  final Set<String> _revealedIds = <String>{};

  void _handleCardTap(int index, String id) {
    setState(() {
      if (_expanded || _activeIndex == index || widget.items.length == 1) {
        final wasFlipped = _flippedIds.contains(id);
        _flippedIds.clear();
        if (!wasFlipped) _flippedIds.add(id);
      } else {
        _flippedIds.clear();
        _activeIndex = index;
      }
    });
  }

  void _toggleFlip(String id) {
    setState(() {
      final wasFlipped = _flippedIds.contains(id);
      _flippedIds.clear();
      if (!wasFlipped) _flippedIds.add(id);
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
    ref
        .read(clipboardCountdownProvider.notifier)
        .copySensitive(label: label, value: value);
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(context.l10n.walletLabelCopied(label)),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1600),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final items = _orderedItems(widget.items);
    if (items.isEmpty) return const SizedBox.shrink();

    if (_expanded || items.length == 1) {
      return _VerticalSwipeRegion(
        onSwipeUp: () => _setExpanded(false),
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: OvSpacing.gutterMd),
              DragTarget<String>(
                onAcceptWithDetails: (details) =>
                    _reorder(details.data, items[i].id),
                builder: (context, candidate, rejected) =>
                    LongPressDraggable<String>(
                      data: items[i].id,
                      feedback: Material(
                        color: Colors.transparent,
                        child: SizedBox(
                          width: MediaQuery.sizeOf(context).width - 48,
                          child: Opacity(
                            opacity: 0.92,
                            child: _WalletFlipCard(
                              index: i,
                              item: items[i],
                              flipped: false,
                              revealed: false,
                              onTapCard: () {},
                              onToggleFlip: () {},
                              onToggleReveal: () {},
                              onCopy: (val, lbl) {},
                            ),
                          ),
                        ),
                      ),
                      childWhenDragging: Opacity(
                        opacity: 0.35,
                        child: _swipeWrap(
                          items[i],
                          _WalletFlipCard(
                            index: i,
                            item: items[i],
                            flipped: _flippedIds.contains(items[i].id),
                            revealed: _revealedIds.contains(items[i].id),
                            onTapCard: () => _handleCardTap(i, items[i].id),
                            onToggleFlip: () => _toggleFlip(items[i].id),
                            onToggleReveal: () => _toggleReveal(items[i].id),
                            onCopy: (val, lbl) => _copyValue(context, val, lbl),
                          ),
                        ),
                      ),
                      child: _swipeWrap(
                        items[i],
                        _WalletFlipCard(
                          index: i,
                          item: items[i],
                          flipped: _flippedIds.contains(items[i].id),
                          revealed: _revealedIds.contains(items[i].id),
                          onTapCard: () => _handleCardTap(i, items[i].id),
                          onToggleFlip: () => _toggleFlip(items[i].id),
                          onToggleReveal: () => _toggleReveal(items[i].id),
                          onCopy: (val, lbl) => _copyValue(context, val, lbl),
                        ),
                      ),
                    ),
              ),
            ],
            if (items.length > 1) ...[
              const SizedBox(height: OvSpacing.gutterMd),
              Text(
                context.l10n.localeName.startsWith('vi')
                    ? 'Chạm để lật thẻ · Vuốt lên để thu gọn · Nhấn giữ để sắp xếp'
                    : 'Tap to flip · Swipe up to collapse · Long-press to reorder',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: context.ov.onSurfaceVariant),
              ),
            ],
          ],
        ),
      );
    }

    return _VerticalSwipeRegion(
      onSwipeUp: () => _setExpanded(false),
      onSwipeDown: () => _setExpanded(true),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 350.0;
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
                    duration: const Duration(milliseconds: 540),
                    curve: const Cubic(0.34, 1.56, 0.64, 1),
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
    final rotateX = isSelected
        ? 0.0
        : -(depth * 2.8 + (hasOtherActive ? 2.0 : 0.0)) * math.pi / 180;
    final translateY = isSelected ? 0.0 : depth * -2.0;
    final translateZ = isSelected ? 16.0 : depth * -26.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 540),
      curve: const Cubic(0.34, 1.56, 0.64, 1),
      transformAlignment: Alignment.topCenter,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 1 / 1100)
        ..translateByDouble(0.0, translateY, translateZ, 1.0)
        ..scaleByDouble(scale, scale, 1.0, 1.0)
        ..rotateX(rotateX),
      child: _swipeWrap(
        item,
        _WalletFlipCard(
          index: index,
          item: item,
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

/// Stitch 026 vertical gesture: axis-locked pointer tracking (raw Listener,
/// so the page scroll view / flip tap cannot steal the swipe), rubber-band
/// follow at 0.3x clamped to +/-24, release past 30px (or a fast flick)
/// expands/collapses, then springs back with a bounce.
class _VerticalSwipeRegion extends StatefulWidget {
  const _VerticalSwipeRegion({
    required this.onSwipeUp,
    this.onSwipeDown,
    required this.child,
  });
  final VoidCallback onSwipeUp;
  final VoidCallback? onSwipeDown;
  final Widget child;
  @override
  State<_VerticalSwipeRegion> createState() => _VerticalSwipeRegionState();
}

class _VerticalSwipeRegionState extends State<_VerticalSwipeRegion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spring;
  int? _pointer;
  Offset _start = Offset.zero;
  Offset _last = Offset.zero;
  Duration _startTime = Duration.zero;
  Duration _lastTime = Duration.zero;
  double _velocityY = 0;
  bool? _verticalAxis;

  @override
  void initState() {
    super.initState();
    _spring = AnimationController.unbounded(vsync: this);
  }

  @override
  void dispose() {
    _spring.dispose();
    super.dispose();
  }

  void _springBack(double velocity) {
    _spring.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 190, damping: 13),
        _spring.value,
        0,
        velocity * 0.3,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (_pointer != null) return;
        _pointer = event.pointer;
        _start = event.position;
        _last = event.position;
        _startTime = event.timeStamp;
        _lastTime = event.timeStamp;
        _velocityY = 0;
        _verticalAxis = null;
        _spring.stop();
      },
      onPointerMove: (event) {
        if (event.pointer != _pointer) return;
        final dx = event.position.dx - _start.dx;
        final dy = event.position.dy - _start.dy;
        if (_verticalAxis == null && (dx.abs() > 10 || dy.abs() > 10)) {
          _verticalAxis = dy.abs() >= dx.abs();
        }
        final dt = (event.timeStamp - _lastTime).inMicroseconds / 1e6;
        if (dt > 0) {
          _velocityY = (event.position.dy - _last.dy) / dt;
        }
        _last = event.position;
        _lastTime = event.timeStamp;
        if (_verticalAxis == true) {
          _spring.value = (dy * 0.3).clamp(-24.0, 24.0);
        }
      },
      onPointerUp: (event) {
        if (event.pointer != _pointer) return;
        _pointer = null;
        final dy = event.position.dy - _start.dy;
        final elapsed = (event.timeStamp - _startTime).inMicroseconds / 1e6;
        final avgVelocity = elapsed > 0 ? dy / elapsed : 0.0;
        final velocity = _velocityY.abs() > avgVelocity.abs()
            ? _velocityY
            : avgVelocity;
        if (_verticalAxis == true) {
          if (dy < -30 || (dy < -12 && velocity < -500)) {
            HapticFeedback.selectionClick();
            widget.onSwipeUp();
          } else if (dy > 30 || (dy > 12 && velocity > 500)) {
            HapticFeedback.selectionClick();
            widget.onSwipeDown?.call();
          }
        }
        _verticalAxis = null;
        _springBack(velocity);
      },
      onPointerCancel: (event) {
        if (event.pointer != _pointer) return;
        _pointer = null;
        _verticalAxis = null;
        _springBack(0);
      },
      child: AnimatedBuilder(
        animation: _spring,
        builder: (context, child) =>
            Transform.translate(offset: Offset(0, _spring.value), child: child),
        child: widget.child,
      ),
    );
  }
}

/// Stitch 026 swipe tray: drag card left/right (>48) snaps to 76 revealing
/// a round red delete button on the opposite side; tap it to confirm delete.
class _SwipeDeleteCard extends StatefulWidget {
  const _SwipeDeleteCard({
    super.key,
    required this.open,
    required this.onOpenChanged,
    required this.onFocusChanged,
    required this.onDelete,
    required this.child,
  });
  final bool open;
  final ValueChanged<bool> onOpenChanged;
  final ValueChanged<bool> onFocusChanged;
  final VoidCallback onDelete;
  final Widget child;
  @override
  State<_SwipeDeleteCard> createState() => _SwipeDeleteCardState();
}

class _SwipeDeleteCardState extends State<_SwipeDeleteCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spring;
  bool _dragging = false;
  bool _thresholdBuzzed = false;

  double get _dx => _spring.value;

  @override
  void initState() {
    super.initState();
    _spring = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void didUpdateWidget(covariant _SwipeDeleteCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.open && oldWidget.open && !_dragging) {
      _springTo(0, 0);
    }
  }

  @override
  void dispose() {
    _spring.dispose();
    super.dispose();
  }

  void _springTo(double target, double velocity) {
    _spring.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 230, damping: 15),
        _spring.value,
        target,
        velocity,
      ),
    );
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
              alignment: _dx > 0 ? Alignment.centerLeft : Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: AnimatedScale(
                  scale: (_dx.abs() / 76).clamp(0.6, 1.0),
                  duration: const Duration(milliseconds: 180),
                  curve: const Cubic(0.34, 1.56, 0.64, 1),
                  child: Material(
                    color: ov.error,
                    shape: const CircleBorder(),
                    elevation: 0,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: widget.onDelete,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          Symbols.delete,
                          color: ov.onError,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) {
            _dragging = true;
            _thresholdBuzzed = false;
            _spring.stop();
          },
          onHorizontalDragUpdate: (details) {
            var next = _spring.value + details.delta.dx;
            // Rubber-band resistance past the 76px snap point.
            if (next.abs() > 76) {
              final over = next.abs() - 76;
              next = next.sign * (76 + over * 0.35);
            }
            _spring.value = next.clamp(-110.0, 110.0);
            if (!_thresholdBuzzed && _dx.abs() > 48) {
              _thresholdBuzzed = true;
              HapticFeedback.selectionClick();
            }
            widget.onFocusChanged(_dx.abs() > 12);
          },
          onHorizontalDragEnd: (details) {
            _dragging = false;
            final velocity = details.velocity.pixelsPerSecond.dx;
            final double target;
            if (_dx > 48 || velocity > 450) {
              target = 76;
            } else if (_dx < -48 || velocity < -450) {
              target = -76;
            } else {
              target = 0;
            }
            if (target != 0 && !widget.open) {
              HapticFeedback.mediumImpact();
            }
            _springTo(target, velocity);
            widget.onOpenChanged(target != 0);
            widget.onFocusChanged(target != 0);
          },
          onHorizontalDragCancel: () {
            _dragging = false;
            _springTo(widget.open ? _dx.sign * 76 : 0, 0);
          },
          child: Transform.translate(
            offset: Offset(_dx, 0),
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
    required this.flipped,
    required this.revealed,
    required this.onTapCard,
    required this.onToggleFlip,
    required this.onToggleReveal,
    required this.onCopy,
  });

  final int index;
  final VaultItem item;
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
      duration: const Duration(milliseconds: 600),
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
            final angle =
                const Cubic(0.34, 1.25, 0.64, 1).transform(_flipCtrl.value) *
                math.pi;
            final showBack = angle > math.pi / 2;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 1 / 1200)
                ..rotateY(angle),
              child: showBack
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.rotationY(math.pi),
                      child: _WalletCardBack(
                        item: widget.item,
                        revealed: widget.revealed,
                        onToggleFlip: widget.onToggleFlip,
                        onToggleReveal: widget.onToggleReveal,
                        onCopy: widget.onCopy,
                      ),
                    )
                  : _WalletCardFront(
                      index: widget.index,
                      item: widget.item,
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

/// Parses a `#RRGGBB` (or `RRGGBB`) hex color, else null.
Color? _parseHexColor(String? raw) {
  final hex = raw?.trim().replaceFirst('#', '') ?? '';
  if (hex.length != 6) return null;
  final value = int.tryParse(hex, radix: 16);
  return value == null ? null : Color(0xFF000000 | value);
}

/// The color the user customized for this item in the editor, if any:
/// the avatar color (`_ov_icon`) first, then the membership brand color.
/// Null means untouched, so the card keeps its default palette.
Color? _customCardColor(
  VaultItem item,
  ItemAvatarCustomization customization,
) =>
    customization.color ??
    _parseHexColor(item.fieldValue('_ov_card_brand_color'));

({List<Color> colors, Color shadow}) _cardGradient(
  int index,
  OpenVaultThemeTokens ov, {
  Color? customColor,
}) {
  if (customColor != null) {
    // Derive a card-face gradient from the customized color: a lighter
    // shade top-left deepening to a darker shade bottom-right. Lightness
    // is capped so the white card text stays readable even when the user
    // picked a pale color; near-grey picks keep their low saturation.
    final hsl = HSLColor.fromColor(customColor);
    final saturation = hsl.saturation < 0.12
        ? hsl.saturation
        : hsl.saturation.clamp(0.35, 1.0);
    final baseLightness = hsl.lightness.clamp(0.18, 0.38);
    final lighter = hsl
        .withSaturation(saturation)
        .withLightness((baseLightness + 0.08).clamp(0.0, 0.46))
        .toColor();
    final darker = hsl
        .withSaturation(saturation)
        .withLightness((baseLightness - 0.12).clamp(0.08, 1.0))
        .toColor();
    return (colors: [lighter, darker], shadow: Colors.black);
  }
  return switch (index % 4) {
    0 => (colors: [ov.primary, ov.primaryContainer], shadow: Colors.black),
    1 => (
      colors: [ov.onSecondaryContainer, ov.secondary],
      shadow: Colors.black,
    ),
    2 => (colors: [ov.tertiary, ov.tertiaryContainer], shadow: ov.tertiary),
    _ => (colors: [ov.inverseSurface, ov.primary], shadow: ov.inverseSurface),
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
    return words.first
        .substring(0, math.min(3, words.first.length))
        .toUpperCase();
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
    required this.revealed,
    required this.onToggleReveal,
    required this.onCopy,
  });

  final int index;
  final VaultItem item;
  final bool revealed;
  final VoidCallback onToggleReveal;
  final void Function(String value, String label) onCopy;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    // Sync with the editor customization: custom color drives the card
    // face, custom image/icon replaces the initials tile. Untouched
    // items parse empty and render exactly as before.
    final customization = ItemAvatarCustomization.parse(item.ovIcon);
    final palette = _cardGradient(
      index,
      ov,
      customColor: _customCardColor(item, customization),
    );
    final hasCustomImage =
        customization.imageBase64?.trim().isNotEmpty ?? false;
    final customIcon = customization.icon;
    final isCrypto = item.kind == VaultItemKind.cryptoWallet;

    final (
      subtitle,
      leftLabel,
      leftValue,
      rightLabel,
      rightValue,
      copyTarget,
    ) = switch (item.kind) {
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
              : (context.l10n.walletPaymentCard),
          context.l10n.walletCardNumber,
          num.isEmpty ? '—' : (revealed ? _groupDigits(num) : _maskMiddle(num)),
          context.l10n.walletExpires,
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
              : (context.l10n.walletBankAccount),
          context.l10n.walletAccountNo,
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
          net.isNotEmpty ? net : (context.l10n.walletCryptoWallet),
          context.l10n.walletWalletAddress,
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
              : (context.l10n.walletMembershipCard),
          context.l10n.walletMemberID,
          memberId.isEmpty
              ? '—'
              : (revealed ? _groupDigits(memberId) : _maskMiddle(memberId)),
          context.l10n.walletExpires,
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
                    if (hasCustomImage)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(OvRadius.md),
                        child: BrandAvatar(
                          title: item.name,
                          customIconBase64: item.ovIcon,
                          fallbackIcon: item.kind.icon,
                          preferKindIcon: true,
                          size: 40,
                        ),
                      )
                    else
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: ov.surfaceBright.withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(OvRadius.md),
                        ),
                        alignment: Alignment.center,
                        child: customIcon != null
                            ? Icon(customIcon, size: 20, color: ov.onPrimary)
                            : isCrypto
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
                            style: textTheme.titleMedium?.copyWith(
                              color: ov.onPrimary,
                            ),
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
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.onSurface,
                          ),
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
    required this.revealed,
    required this.onToggleFlip,
    required this.onToggleReveal,
    required this.onCopy,
  });

  final VaultItem item;
  final bool revealed;
  final VoidCallback onToggleFlip;
  final VoidCallback onToggleReveal;
  final void Function(String value, String label) onCopy;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;

    // Same editor customization as the front face (see _WalletCardFront).
    final customization = ItemAvatarCustomization.parse(item.ovIcon);
    final customColor = _customCardColor(item, customization);
    final hasCustomImage =
        customization.imageBase64?.trim().isNotEmpty ?? false;
    final customIcon = customization.icon;
    final customTileFg = customColor == null
        ? null
        : (customColor.computeLuminance() < 0.35 ? ov.onPrimary : ov.onSurface);

    final copyText = switch (item.kind) {
      VaultItemKind.paymentCard => item.cardNumber?.trim() ?? '',
      VaultItemKind.bankAccount =>
        item.fieldValue('account_number')?.trim() ?? '',
      VaultItemKind.cryptoWallet =>
        item.fieldValue('seed_phrase')?.trim() ?? '',
      _ => item.fieldValue('member_id')?.trim() ?? '',
    };

    final backSubtitle = switch (item.kind) {
      VaultItemKind.paymentCard => context.l10n.walletNameCardDetails(
        item.name,
      ),
      VaultItemKind.bankAccount => context.l10n.walletNameAccount(item.name),
      VaultItemKind.cryptoWallet => context.l10n.walletNameRecoveryPhrase(
        item.name,
      ),
      _ => context.l10n.walletNameScanCode(item.name),
    };

    return Container(
      decoration: BoxDecoration(
        color: ov.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(OvRadius.xl),
      ),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Back Header
          Row(
            children: [
              if (hasCustomImage)
                ClipRRect(
                  borderRadius: BorderRadius.circular(OvRadius.sm),
                  child: BrandAvatar(
                    title: item.name,
                    customIconBase64: item.ovIcon,
                    fallbackIcon: item.kind.icon,
                    preferKindIcon: true,
                    size: 28,
                  ),
                )
              else
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color:
                        customColor ??
                        (item.kind == VaultItemKind.cryptoWallet
                            ? ov.warningSoft
                            : ov.secondaryContainer.withValues(alpha: 0.75)),
                    borderRadius: BorderRadius.circular(OvRadius.sm),
                  ),
                  alignment: Alignment.center,
                  child: customIcon != null
                      ? Icon(
                          customIcon,
                          size: 16,
                          color: customTileFg ?? ov.primary,
                        )
                      : item.kind == VaultItemKind.cryptoWallet &&
                            customColor == null
                      ? Icon(Symbols.key, size: 16, color: ov.warning)
                      : Text(
                          _initials(item.name),
                          style: textTheme.labelSmall?.copyWith(
                            fontFamily: OpenVaultTheme.displayFontFamily,
                            color: customTileFg ?? ov.primary,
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
                  context.l10n.walletTapCardToFlip,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                ),
              ),
              InkWell(
                onTap: () => context.push('/items/detail/${item.id}'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.l10n.walletDetails,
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
      final qrData =
          (item.fieldValue('barcode_value')?.trim().isNotEmpty == true)
          ? item.fieldValue('barcode_value')!.trim()
          : memberId;
      if (qrData.isEmpty) {
        return Center(
          child: Text(
            context.l10n.walletNoMemberIDSaved,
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
                    painter: _Code128Painter(data: qrData, color: ov.onSurface),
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
            context.l10n.walletNoRecoveryPhraseSaved,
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
        ? (context.l10n.walletCardHolder)
        : (context.l10n.walletAccountHolder);
    final rawHolder = isCard
        ? item.cardHolderName?.trim()
        : item.fieldValue('holder_name')?.trim();
    final row1Value = (rawHolder == null || rawHolder.isEmpty)
        ? '—'
        : rawHolder;
    final row2Label = isCard
        ? (context.l10n.walletCardNumberShort)
        : (context.l10n.walletAccountNumberShort);
    final rawNum = isCard
        ? (item.cardNumber?.trim() ?? '')
        : (item.fieldValue('account_number')?.trim() ?? '');
    final row2Value = rawNum.isEmpty
        ? '—'
        : (revealed ? _groupDigits(rawNum) : _maskMiddle(rawNum));
    final leftBottomLabel = isCard
        ? (context.l10n.walletExpiryShort)
        : (context.l10n.walletBranch);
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
                        style: textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: ov.onSurfaceVariant,
                        ),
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
                        style: textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: ov.onSurfaceVariant,
                        ),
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
            style: textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: ov.onSurfaceVariant,
            ),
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
    return OvPressable(
      pressedScale: 0.9,
      child: InkWell(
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

/// Real Code 128 (subset B) barcode encoding of the actual member
/// code — scannable, never decorative stripes.
class _Code128Painter extends CustomPainter {
  const _Code128Painter({required this.data, required this.color});

  final String data;
  final Color color;

  static const _patterns = [
    '212222',
    '222122',
    '222221',
    '121223',
    '121322',
    '131222',
    '122213',
    '122312',
    '132212',
    '221213',
    '221312',
    '231212',
    '112232',
    '122132',
    '122231',
    '113222',
    '123122',
    '123221',
    '223211',
    '221132',
    '221231',
    '213212',
    '223112',
    '312131',
    '311222',
    '321122',
    '321221',
    '312212',
    '322112',
    '322211',
    '212123',
    '212321',
    '232121',
    '111323',
    '131123',
    '131321',
    '112313',
    '132113',
    '132311',
    '211313',
    '231113',
    '231311',
    '112133',
    '112331',
    '132131',
    '113123',
    '113321',
    '133121',
    '313121',
    '211331',
    '231131',
    '213113',
    '213311',
    '213131',
    '311123',
    '311321',
    '331121',
    '312113',
    '312311',
    '332111',
    '314111',
    '221411',
    '431111',
    '111224',
    '111422',
    '121124',
    '121421',
    '141122',
    '141221',
    '112214',
    '112412',
    '122114',
    '122411',
    '142112',
    '142211',
    '241211',
    '221114',
    '413111',
    '241112',
    '134111',
    '111242',
    '121142',
    '121241',
    '114212',
    '124112',
    '124211',
    '411212',
    '421112',
    '421211',
    '212141',
    '214121',
    '412121',
    '111143',
    '111341',
    '131141',
    '114113',
    '114311',
    '411113',
    '411311',
    '113141',
    '114131',
    '311141',
    '411131',
    '211412',
    '211214',
    '211232',
    '2331112',
  ];

  /// Symbol values: Start B (104), data, checksum, Stop (106).
  static List<int> encode(String input) {
    final values = <int>[104];
    var checksum = 104;
    var position = 1;
    for (final unit in input.codeUnits) {
      final value = unit >= 32 && unit <= 126 ? unit - 32 : 0;
      values.add(value);
      checksum += value * position;
      position++;
    }
    values.add(checksum % 103);
    values.add(106);
    return values;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final values = encode(data);
    var modules = 0;
    for (final v in values) {
      for (final digit in _patterns[v].split('')) {
        modules += int.parse(digit);
      }
    }
    if (modules == 0) return;
    final unit = size.width / modules;
    final paint = Paint()..color = color;
    var x = 0.0;
    for (final v in values) {
      final pattern = _patterns[v];
      for (var i = 0; i < pattern.length; i++) {
        final w = int.parse(pattern[i]) * unit;
        if (i.isEven) {
          canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
        }
        x += w;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Code128Painter oldDelegate) =>
      color != oldDelegate.color || data != oldDelegate.data;
}
