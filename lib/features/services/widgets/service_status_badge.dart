import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart';

import '../service_models.dart';

class ServiceStatusBadge extends StatelessWidget {
  const ServiceStatusBadge({
    super.key,
    required this.status,
    this.label,
    this.showDot = true,
  });

  final ServiceStatus status;
  final String? label;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final foreground = switch (status) {
      ServiceStatus.available => tokens.success,
      ServiceStatus.degraded => tokens.warning,
      ServiceStatus.unavailable => tokens.danger,
      ServiceStatus.unknown => theme.colorScheme.onSurfaceVariant,
    };
    final isUnavailable = status == ServiceStatus.unavailable;
    final background = isUnavailable
        ? foreground.withValues(alpha: 0.12)
        : Colors.transparent;
    final borderColor = isUnavailable
        ? foreground.withValues(alpha: 0.42)
        : tokens.border.withValues(alpha: 0.36);
    final duration = ThudoMotion.durationOf(context, ThudoMotion.fast);

    return AnimatedContainer(
      duration: duration,
      curve: ThudoMotion.standard,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            AnimatedContainer(
              duration: duration,
              curve: ThudoMotion.standard,
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: foreground,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          AnimatedDefaultTextStyle(
            duration: duration,
            curve: ThudoMotion.standard,
            style:
                theme.textTheme.labelMedium?.copyWith(color: foreground) ??
                TextStyle(color: foreground),
            child: Text(label ?? status.label),
          ),
        ],
      ),
    );
  }
}
