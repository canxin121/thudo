import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import 'package:thyou/core/widgets/thyou_surface.dart' as core_surface;

import '../overview_theme.dart';

enum ThyouSurfaceTone { canvas, subtle, raised }

class ThyouSurface extends StatelessWidget {
  const ThyouSurface({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.tone = ThyouSurfaceTone.raised,
    this.borderColor = ThyouColors.border,
    this.radius = ThyouMetrics.cardRadius,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final ThyouSurfaceTone tone;
  final Color borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return core_surface.ThyouSurface(
      tone: switch (tone) {
        ThyouSurfaceTone.canvas => core_surface.ThyouSurfaceTone.canvas,
        ThyouSurfaceTone.subtle => core_surface.ThyouSurfaceTone.subtle,
        ThyouSurfaceTone.raised => core_surface.ThyouSurfaceTone.raised,
      },
      padding: padding,
      borderRadius: BorderRadius.circular(radius),
      border: BorderSide(color: borderColor),
      onTap: onTap,
      child: child,
    );
  }
}

class ThyouSectionHeader extends StatelessWidget {
  const ThyouSectionHeader({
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
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (actionLabel != null && onAction != null)
          FButton(
            variant: .ghost,
            size: .sm,
            mainAxisSize: .min,
            onPress: onAction!,
            child: Text(actionLabel!),
          ),
      ],
    );
  }
}

class ThyouStatusPill extends StatelessWidget {
  const ThyouStatusPill({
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
