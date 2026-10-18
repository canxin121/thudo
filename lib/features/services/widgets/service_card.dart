import 'package:flutter/material.dart';

import 'package:shuimuli/core/core.dart';

import '../service_models.dart';

const double serviceCardGridGap = ShuimuliSpacing.lg;

const laundryServiceItem = ServiceItem(
  id: 'laundry',
  title: '洗衣机',
  category: ServiceCategory.life,
  summary: '选择宿舍楼栋，查看空闲设备',
  icon: ServiceIcon.laundry,
  status: ServiceStatus.available,
  availability: 'available',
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
  final tokens = ShuimuliThemeExtension.of(context);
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
  });

  final ServiceItem service;
  final VoidCallback? onTap;
  final bool compact;
  final Widget? preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = serviceCategoryAccent(context, service.category);
    return Semantics(
      container: true,
      button: onTap != null,
      label: service.title,
      child: ShuimuliSurface(
        onTap: onTap,
        padding: EdgeInsets.all(compact ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(service.icon.data, color: accent, size: 20),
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
              ],
            ),
            if (preview != null)
              preview!
            else ...[
              const SizedBox(height: 8),
              Text(
                service.id == 'laundry'
                    ? '选择宿舍楼栋'
                    : service.canRead
                    ? '点开读取最新概况'
                    : '登录后查看概况',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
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
          ],
        ),
      ),
    );
  }
}
