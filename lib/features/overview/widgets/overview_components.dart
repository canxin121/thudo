import 'package:flutter/material.dart';

import 'package:thudo/core/widgets/thudo_surface.dart' as core_surface;

import '../overview_theme.dart';

enum ThudoSurfaceTone { canvas, subtle, raised }

class ThudoSurface extends StatelessWidget {
  const ThudoSurface({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.tone = ThudoSurfaceTone.raised,
    this.borderColor,
    this.radius = ThudoMetrics.cardRadius,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final ThudoSurfaceTone tone;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return core_surface.ThudoSurface(
      tone: switch (tone) {
        ThudoSurfaceTone.canvas => core_surface.ThudoSurfaceTone.canvas,
        ThudoSurfaceTone.subtle => core_surface.ThudoSurfaceTone.subtle,
        ThudoSurfaceTone.raised => core_surface.ThudoSurfaceTone.raised,
      },
      padding: padding,
      borderRadius: BorderRadius.circular(radius),
      border: BorderSide(
        color: borderColor ?? ThudoColors.of(context).border,
      ),
      onTap: onTap,
      child: child,
    );
  }
}

class ThudoSectionHeader extends StatelessWidget {
  const ThudoSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.statusBuilder,
    this.onRefresh,
    this.refreshing = false,
    this.refreshTooltip = '刷新',
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Source/freshness marker for the data this card shows.  It receives the
  /// header's own compact flag so a 320px-wide card can drop its short tag
  /// instead of squeezing the title.
  final Widget Function(bool compact)? statusBuilder;

  /// Card-level refresh.  It must reuse the controller that already owns this
  /// card's data; a card never opens its own request path.
  final VoidCallback? onRefresh;

  /// True while this card's controller is already re-reading its data.  The
  /// button stays in place but cannot queue a second read.
  final bool refreshing;
  final String refreshTooltip;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 260;
        return Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: compact
                    ? Theme.of(context).textTheme.titleSmall
                    : Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (statusBuilder != null) statusBuilder!(compact),
            if (onRefresh != null)
              IconButton(
                tooltip: refreshTooltip,
                onPressed: refreshing ? null : onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 26,
                  height: 32,
                ),
              ),
            if (actionLabel != null && onAction != null)
              if (compact)
                IconButton(
                  tooltip: actionLabel,
                  onPressed: onAction,
                  icon: const Icon(Icons.chevron_right, size: 18),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 24,
                    height: 32,
                  ),
                )
              else
                TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        );
      },
    );
  }
}

class ThudoStatusPill extends StatelessWidget {
  const ThudoStatusPill({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foregroundColor),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: foregroundColor),
          ),
        ],
      ),
    );
  }
}
