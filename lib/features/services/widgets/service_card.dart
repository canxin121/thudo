import 'package:flutter/material.dart';

import 'package:thyou/core/core.dart';

import '../service_models.dart';
import 'service_status_badge.dart';

const double serviceCardGridGap = ThyouSpacing.lg;

int serviceGridColumnCount(double width) {
  if (width >= 1100) {
    return 4;
  }
  if (width >= 760) {
    return 3;
  }
  if (width >= 500) {
    return 2;
  }
  return 1;
}

Color serviceCategoryAccent(BuildContext context, ServiceCategory category) {
  final theme = Theme.of(context);
  final tokens = ThyouThemeExtension.of(context);
  return switch (category) {
    ServiceCategory.academics => theme.colorScheme.primary,
    ServiceCategory.campus => tokens.info,
    ServiceCategory.connectivity => tokens.success,
    ServiceCategory.library => theme.colorScheme.tertiary,
    ServiceCategory.administration => theme.colorScheme.secondary,
    ServiceCategory.life => tokens.warning,
    ServiceCategory.other => theme.colorScheme.onSurfaceVariant,
  };
}

class ServiceCard extends StatelessWidget {
  const ServiceCard({
    super.key,
    required this.service,
    this.onTap,
    this.compact = false,
  });

  final ServiceItem service;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = serviceCategoryAccent(context, service.category);
    final padding = compact ? ThyouSpacing.compactCard : ThyouSpacing.card;
    final iconSize = compact ? 40.0 : 44.0;

    return Semantics(
      container: true,
      button: onTap != null,
      label: service.title,
      child: ThyouSurface(
        onTap: onTap,
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: ThyouRadius.medium,
                  ),
                  child: SizedBox.square(
                    dimension: iconSize,
                    child: Icon(
                      service.icon.data,
                      color: accent,
                      size: compact ? 20 : 22,
                    ),
                  ),
                ),
                const Spacer(),
                ServiceStatusBadge(
                  status: service.status,
                  label: service.resolvedStatusLabel,
                ),
              ],
            ),
            SizedBox(height: compact ? ThyouSpacing.md : ThyouSpacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    service.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: ThyouSpacing.sm),
                  Icon(
                    Icons.arrow_outward,
                    size: 17,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ],
            ),
            const SizedBox(height: ThyouSpacing.xs),
            Text(
              service.category.label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (service.summary case final summary?
                when summary.trim().isNotEmpty) ...[
              const SizedBox(height: ThyouSpacing.sm),
              Text(
                summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
