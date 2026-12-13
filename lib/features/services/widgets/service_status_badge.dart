import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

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
    final variant = status == ServiceStatus.unavailable
        ? FBadgeVariant.destructive
        : FBadgeVariant.outline;

    return FBadge(
      variant: variant,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                color: foreground,
                shape: BoxShape.circle,
              ),
              child: const SizedBox.square(dimension: 6),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label ?? status.label,
            style: theme.textTheme.labelMedium?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}
