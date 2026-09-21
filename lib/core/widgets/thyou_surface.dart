import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../design_system/thyou_radius.dart';
import '../design_system/thyou_spacing.dart';
import '../design_system/thyou_theme_extension.dart';

enum ThyouSurfaceTone { canvas, subtle, raised }

class ThyouSurface extends StatelessWidget {
  const ThyouSurface({
    super.key,
    required this.child,
    this.tone = ThyouSurfaceTone.raised,
    this.padding = ThyouSpacing.card,
    this.borderRadius = ThyouRadius.large,
    this.border,
    this.elevation = 0,
    this.onTap,
  });

  final Widget child;
  final ThyouSurfaceTone tone;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final BorderSide? border;
  final double elevation;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThyouThemeExtension.of(context);
    final color = switch (tone) {
      ThyouSurfaceTone.canvas => tokens.canvas,
      ThyouSurfaceTone.subtle => tokens.surfaceSubtle,
      ThyouSurfaceTone.raised => tokens.surfaceRaised,
    };
    final shape = RoundedRectangleBorder(
      borderRadius: borderRadius,
      side: border ?? BorderSide(color: theme.colorScheme.outlineVariant),
    );

    return FCard(
      style: FCardStyle(
        decoration: ShapeDecoration(color: color, shape: shape),
        titleTextStyle: theme.textTheme.titleMedium!,
        subtitleTextStyle: theme.textTheme.bodyMedium!,
        padding: EdgeInsets.zero,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        elevation: elevation,
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
