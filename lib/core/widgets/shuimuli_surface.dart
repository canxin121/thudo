import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../design_system/shuimuli_radius.dart';
import '../design_system/shuimuli_spacing.dart';
import '../design_system/shuimuli_theme_extension.dart';

enum ShuimuliSurfaceTone { canvas, subtle, raised }

class ShuimuliSurface extends StatelessWidget {
  const ShuimuliSurface({
    super.key,
    required this.child,
    this.tone = ShuimuliSurfaceTone.raised,
    this.padding = ShuimuliSpacing.card,
    this.borderRadius = ShuimuliRadius.large,
    this.border,
    this.elevation = 0,
    this.onTap,
  });

  final Widget child;
  final ShuimuliSurfaceTone tone;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final BorderSide? border;
  final double elevation;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ShuimuliThemeExtension.of(context);
    final color = switch (tone) {
      ShuimuliSurfaceTone.canvas => tokens.canvas,
      ShuimuliSurfaceTone.subtle => tokens.surfaceSubtle,
      ShuimuliSurfaceTone.raised => tokens.surfaceRaised,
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
