import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/ov_theme.dart';
import 'brand_avatar.dart';

/// Set by the unlock screen before an unlock attempt; consumed once by the
/// shell scaffold so the vault-door split plays over the revealed home.
/// Cleared by the unlock screen when the attempt fails.
bool vaultDoorRevealPending = false;

/// Legacy Android vault-door reveal (UnlockScreen.kt): keyhole dial on the
/// horizontal seam rotates 90° clockwise (270ms FastOutSlowIn), 55ms pause,
/// then the top plate (25% height, min 136dp) glides up and the bottom
/// plate glides down (360ms FastOutSlowIn), revealing home underneath.
class VaultDoorRevealOverlay extends StatefulWidget {
  const VaultDoorRevealOverlay({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<VaultDoorRevealOverlay> createState() => _VaultDoorRevealOverlayState();
}

class _VaultDoorRevealOverlayState extends State<VaultDoorRevealOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _rotation;
  late final Animation<double> _split;

  @override
  void initState() {
    super.initState();
    // Total 270 + 55 + 360 = 685ms, matching legacy timings.
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 685),
    );
    _rotation = Tween<double>(begin: 0, end: math.pi / 2).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0, 270 / 685, curve: Curves.fastOutSlowIn),
      ),
    );
    _split = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(325 / 685, 1, curve: Curves.fastOutSlowIn),
      ),
    );
    HapticFeedback.heavyImpact();
    _controller.forward().whenComplete(widget.onFinished);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final size = MediaQuery.sizeOf(context);
    final topHeight = math.max(size.height * 0.25, 136.0);
    final bottomHeight = size.height - topHeight;
    const dialSize = 94.0;

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final split = _split.value;
          return Stack(
            fit: StackFit.expand,
            children: [
              // Bottom plate (slides down), legacy light #F5F7FA.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: bottomHeight,
                child: Transform.translate(
                  offset: Offset(0, split * (bottomHeight + 48)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ov.surface,
                      border: Border(
                        top: BorderSide(
                          color: ov.outlineVariant.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Top plate (slides up), legacy light #EAEEF4.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: topHeight,
                child: Transform.translate(
                  offset: Offset(0, -split * (topHeight + dialSize / 2 + 48)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerHigh,
                      border: Border(
                        bottom: BorderSide(
                          color: ov.outlineVariant.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Keyhole dial centered on the seam, rides with the top plate.
              Positioned(
                top: topHeight - dialSize / 2,
                left: (size.width - dialSize) / 2,
                width: dialSize,
                height: dialSize,
                child: Transform.translate(
                  offset: Offset(0, -split * (topHeight + dialSize / 2 + 48)),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLowest,
                      shape: BoxShape.circle,
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: ov.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Transform.rotate(
                        angle: _rotation.value,
                        child: OpenVaultVaultEmblem(
                          size: 52,
                          outerRingRadius: 24,
                          keyholeColor: ov.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
