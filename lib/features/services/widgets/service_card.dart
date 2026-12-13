import 'package:material_ui/material_ui.dart';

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

/// Returns the user-facing display title for a service card by ID.
///
/// The `thos` card surfaces pending tasks from 网上服务大厅, so naming the card
/// "办事待办" makes its role immediately clear while the subtitle notes the
/// source system.
String serviceDisplayTitleById(String id, String fallbackTitle) {
  if (id == 'thos' && fallbackTitle.trim() == '网上服务大厅') {
    return '办事待办';
  }
  return fallbackTitle;
}

/// Returns the user-facing display title for a [ServiceItem] card.
String serviceCardDisplayTitle(ServiceItem service) =>
    serviceDisplayTitleById(service.id, service.title);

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

/// Marker interface implemented by preview widgets (such as
/// [ServiceGlancePreview]) that render the card's unified top header row
/// (`[Icon + Title]` on the left, aligned `[Status/Time] [Info] [Refresh]`
/// tools on the right).
abstract interface class ServiceCardHeaderConsumer {}

/// Inherited header metadata provided by [ServiceCard] to a
/// [ServiceCardHeaderConsumer] preview widget.
class ServiceCardHeaderContext extends InheritedWidget {
  const ServiceCardHeaderContext({
    super.key,
    required this.icon,
    required this.title,
    required this.accent,
    required this.compact,
    required super.child,
  });

  final IconData icon;
  final String title;
  final Color accent;
  final bool compact;

  static ServiceCardHeaderContext? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ServiceCardHeaderContext>();

  @override
  bool updateShouldNotify(ServiceCardHeaderContext oldWidget) =>
      icon != oldWidget.icon ||
      title != oldWidget.title ||
      accent != oldWidget.accent ||
      compact != oldWidget.compact;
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
    final displayTitle = serviceCardDisplayTitle(service);
    final summaryText = service.summary?.trim();
    final hasSummary = summaryText != null && summaryText.isNotEmpty;
    final previewHandlesHeader =
        !editMode && preview is ServiceCardHeaderConsumer;
    return Semantics(
      container: true,
      button: !editMode && onTap != null,
      label: displayTitle,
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
            if (!previewHandlesHeader)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(service.resolvedIcon, color: accent, size: 19),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: compact
                          ? theme.textTheme.titleSmall
                          : theme.textTheme.titleMedium,
                    ),
                  ),
                  if (editMode)
                    ThudoCardHeaderIconButton(
                      tooltip: '移除$displayTitle',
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
                    ),
                ],
              ),
            if (preview != null)
              if (previewHandlesHeader)
                ServiceCardHeaderContext(
                  icon: service.resolvedIcon,
                  title: displayTitle,
                  accent: accent,
                  compact: compact,
                  child: preview!,
                )
              else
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
                  ThudoIconButton(
                    tooltip: '前移${service.title}',
                    onPressed: onMoveBackward,
                    icon: const Icon(Icons.arrow_back_rounded, size: 16),
                  ),
                  const SizedBox(width: 4),
                  ThudoIconButton(
                    tooltip: '后移${service.title}',
                    onPressed: onMoveForward,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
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
