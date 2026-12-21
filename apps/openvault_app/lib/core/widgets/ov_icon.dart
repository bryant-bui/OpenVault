import 'package:flutter/material.dart';

import 'package:flutter_svg/flutter_svg.dart';

import 'ov_glyph_registry.dart';
import 'twotone_map.dart';

/// App-wide icon: dark-navy rounded outline, consistent medium stroke,
/// large corner radius, minimal connected forms, with a selective
/// solid accent inside the outline (duotone).
///
/// The accent is the same glyph's filled form painted faintly behind
/// the outline, so every semantic glyph keeps its meaning while
/// gaining the soft filled-inside look. Light: near-black/navy
/// outline with navy accent; Dark: white outline with stronger solid
/// accent. Selected states pass the accent colour, which tints both
/// layers. An explicit [fill] of 1 (favourite, torch, severity)
/// renders fully solid as before.
class OvIcon extends StatelessWidget {
  const OvIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.fill,
    this.weight,
    this.grade,
    this.opticalSize,
    this.semanticLabel,
    this.textDirection,
    this.shadows,
    this.applyTextScaling,
    this.blendMode,
  });

  final IconData? icon;
  final double? size;
  final Color? color;
  final double? fill;
  final double? weight;
  final double? grade;
  final double? opticalSize;
  final String? semanticLabel;
  final TextDirection? textDirection;
  final List<Shadow>? shadows;
  final bool? applyTextScaling;
  final BlendMode? blendMode;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final resolvedSize = size ?? theme.size ?? 24;
    final resolvedColor = color ?? theme.color;
    final resolvedFill = fill ?? theme.fill ?? 0;
    final resolvedWeight = weight ?? theme.weight ?? 450;
    final resolvedGrade = grade ?? theme.grade;
    final resolvedOptical = opticalSize ?? theme.opticalSize;

    Icon glyph({
      required double fillValue,
      Color? glyphColor,
      bool a11y = false,
    }) {
      return Icon(
        icon,
        size: resolvedSize,
        color: glyphColor ?? resolvedColor,
        fill: fillValue,
        weight: resolvedWeight,
        grade: resolvedGrade,
        opticalSize: resolvedOptical,
        semanticLabel: a11y ? semanticLabel : null,
        textDirection: textDirection,
        shadows: a11y ? shadows : null,
        applyTextScaling: applyTextScaling,
        blendMode: blendMode,
      );
    }

    // Mapped Twotone SVG wins; srcIn tint preserves the glyph's
    // own .34-opacity accent layer (duotone) in the icon colour.
    // Align(sizeFactor 1) stops the SVG filling larger tight parent
    // boxes (buttons/orbs); glyph stays exactly at resolvedSize.
    final twotoneAsset = icon == null ? null : twotoneIconAssets[icon];
    if (twotoneAsset != null && resolvedFill < 1) {
      return Semantics(
        label: semanticLabel,
        child: Align(
          alignment: Alignment.center,
          widthFactor: 1,
          heightFactor: 1,
          child: SvgPicture.asset(
            twotoneAsset,
            width: resolvedSize,
            height: resolvedSize,
            colorFilter: ColorFilter.mode(
              resolvedColor ?? Colors.black,
              BlendMode.srcIn,
            ),
          ),
        ),
      );
    }
    // Mapped Twotone glyph wins over the interim Material Symbol.
    final mapped = icon == null ? null : ovTwotoneGlyphs[icon!.codePoint];
    if (mapped != null && resolvedFill < 1) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      return Semantics(
        label: semanticLabel,
        child: Align(
          alignment: Alignment.center,
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox(
            width: resolvedSize,
            height: resolvedSize,
            child: CustomPaint(
              painter: OvTwotoneGlyphPainter(
                glyph: mapped,
                color: resolvedColor ?? Colors.black,
                accentAlpha: dark ? 0.38 : 0.28,
              ),
            ),
          ),
        ),
      );
    }
    if (icon == null || resolvedFill >= 1) {
      return glyph(fillValue: resolvedFill, a11y: true);
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = (resolvedColor ?? Colors.black).withValues(
      alpha: dark ? 0.30 : 0.18,
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        ExcludeSemantics(child: glyph(fillValue: 1, glyphColor: accent)),
        glyph(fillValue: 0, a11y: true),
      ],
    );
  }
}
