import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../design_system/thudo_radius.dart';
import '../design_system/thudo_spacing.dart';
import '../design_system/thudo_theme_extension.dart';
import 'thudo_forui_primitives.dart';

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
    final isLight = theme.brightness == Brightness.light;
    final color = switch (tone) {
      ThudoSurfaceTone.canvas => tokens.canvas,
      ThudoSurfaceTone.subtle => tokens.surfaceSubtle,
      ThudoSurfaceTone.raised => tokens.surfaceRaised,
    };
    final hairline = BorderSide(
      color: theme.colorScheme.outlineVariant.withValues(
        alpha: isLight ? 0.75 : 0.65,
      ),
      width: 1,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: borderRadius,
      side: border ?? hairline,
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
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: elevation,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : ThudoTappable(
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
      ),
    );
  }
}
