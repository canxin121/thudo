import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../design_system/thudo_radius.dart';
import '../design_system/thudo_spacing.dart';
import '../design_system/thudo_theme_extension.dart';

enum ThudoSurfaceTone { canvas, subtle, raised }

class ThudoSurface extends StatelessWidget {
  const ThudoSurface({
    super.key,
    required this.child,
    this.tone = ThudoSurfaceTone.raised,
    this.padding = ThudoSpacing.card,
    this.borderRadius = ThudoRadius.large,
    this.border,
    this.elevation = 0,
    this.onTap,
  });

  final Widget child;
  final ThudoSurfaceTone tone;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final BorderSide? border;
  final double elevation;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final color = switch (tone) {
      ThudoSurfaceTone.canvas => tokens.canvas,
      ThudoSurfaceTone.subtle => tokens.surfaceSubtle,
      ThudoSurfaceTone.raised => tokens.surfaceRaised,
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
