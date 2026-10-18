import 'package:flutter/material.dart';

import 'package:shuimuli/core/widgets/shuimuli_surface.dart' as core_surface;

import '../overview_theme.dart';

enum ShuimuliSurfaceTone { canvas, subtle, raised }

class ShuimuliSurface extends StatelessWidget {
  const ShuimuliSurface({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.tone = ShuimuliSurfaceTone.raised,
    this.borderColor,
    this.radius = ShuimuliMetrics.cardRadius,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final ShuimuliSurfaceTone tone;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return core_surface.ShuimuliSurface(
      tone: switch (tone) {
        ShuimuliSurfaceTone.canvas => core_surface.ShuimuliSurfaceTone.canvas,
        ShuimuliSurfaceTone.subtle => core_surface.ShuimuliSurfaceTone.subtle,
        ShuimuliSurfaceTone.raised => core_surface.ShuimuliSurfaceTone.raised,
      },
      padding: padding,
      borderRadius: BorderRadius.circular(radius),
      border: BorderSide(color: borderColor ?? ShuimuliColors.of(context).border),
      onTap: onTap,
      child: child,
    );
  }
}

class ShuimuliSectionHeader extends StatelessWidget {
  const ShuimuliSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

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

class ShuimuliStatusPill extends StatelessWidget {
  const ShuimuliStatusPill({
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
