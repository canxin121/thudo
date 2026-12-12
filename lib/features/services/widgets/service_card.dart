import 'package:flutter/material.dart';

import 'package:thudo/core/core.dart';

import '../service_models.dart';

const double serviceCardGridGap = ThudoSpacing.lg;

const laundryServiceItem = ServiceItem(
  id: 'laundry',
  title: '洗衣机',
  category: ServiceCategory.life,
  summary: '查看默认宿舍楼空闲洗衣机与烘干机',
  icon: ServiceIcon.laundry,
  keywords: ['洗衣机', '烘干机', '洗衣房', '宿舍', '生活', 'laundry'],
  status: ServiceStatus.available,
  availability: 'available',
  capabilities: ['read_laundry'],
);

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
  final tokens = ThudoThemeExtension.of(context);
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
    this.preview,
    this.editMode = false,
    this.onRemove,
    this.onMoveBackward,
    this.onMoveForward,
  });

  final ServiceItem service;
  final VoidCallback? onTap;
  final bool compact;
  final Widget? preview;
  final bool editMode;
  final VoidCallback? onRemove;
  final VoidCallback? onMoveBackward;
  final VoidCallback? onMoveForward;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = serviceCategoryAccent(context, service.category);
    final summaryText = service.summary?.trim();
    final hasSummary = summaryText != null && summaryText.isNotEmpty;
    return Semantics(
      container: true,
      button: !editMode && onTap != null,
      label: service.title,
      child: ThudoSurface(
        onTap: editMode ? null : onTap,
        border: editMode
            ? BorderSide(
                color: theme.colorScheme.primary.withValues(alpha: 0.45),
                width: 1.2,
              )
            : null,
        padding: EdgeInsets.all(compact ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(service.resolvedIcon, color: accent, size: 20),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    service.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: compact
                        ? theme.textTheme.titleSmall
                        : theme.textTheme.titleMedium,
                  ),
                ),
                if (editMode)
                  IconButton(
                    tooltip: '移除${service.title}',
                    onPressed: onRemove,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: onRemove == null
                          ? theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.35,
                            )
                          : theme.colorScheme.error,
                    ),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 26,
                      height: 26,
                    ),
                  ),
              ],
            ),
            if (preview != null)
              preview!
            else ...[
              const SizedBox(height: 8),
              if (hasSummary) ...[
                Text(
                  summaryText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (!editMode) ...[
                  const SizedBox(height: 6),
                  if (service.id != 'laundry' && !service.canRead)
                    Text(
                      service.resolvedStatusLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: accent,
                      ),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '点开查看',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: accent.withValues(alpha: 0.88),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 14,
                          color: accent.withValues(alpha: 0.88),
                        ),
                      ],
                    ),
                ],
              ] else
                Text(
                  service.id == 'laundry'
                      ? '选择宿舍楼栋'
                      : service.canRead
                      ? '点开查看'
                      : service.resolvedStatusLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: service.canRead || service.id == 'laundry'
                        ? theme.colorScheme.onSurfaceVariant
                        : accent,
                  ),
                ),
            ],
            if (service.id != 'laundry' &&
                !service.canRead &&
                preview != null) ...[
              const SizedBox(height: 6),
              Text(
                const {
                      'requires_authentication',
                      'requires_service_session',
                      'requires_independent_login',
                      'requires_second_factor',
                    }.contains(service.availability)
                    ? '登录查看'
                    : service.resolvedStatusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(color: accent),
              ),
            ],
            if (editMode) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: '前移${service.title}',
                    onPressed: onMoveBackward,
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 26,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: '后移${service.title}',
                    onPressed: onMoveForward,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 26,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
