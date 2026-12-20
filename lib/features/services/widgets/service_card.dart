import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart';

import '../service_models.dart';

const double serviceCardGridGap = 12.0;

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
  if (width >= 320) {
    return 2;
  }
  return 1;
}

/// Returns a domain-specific quick action label for peer/non-glance cards.
String serviceQuickActionLabel(ServiceItem service) {
  return switch (service.id) {
    'campus_mail' => '进入收件箱',
    'academic_yuketang' => '查看课程回放',
    'sports_availability' => '查询空闲场馆',
    'sports_my_records' => '查看预约记录',
    'academic_assessment' => '查看待评课程',
    'academic_program' => '查看修读进度',
    'academic_physical_exam' => '查询体测记录',
    'academic_course_selection' => '查看选课目录',
    'finance_graduate_income' => '查看发放明细',
    'finance_bank_ledger' => '查看代发记录',
    'finance_invoices' => '查看电子票据',
    'campus_reserves' => '检索电子教参',
    'campus_library_rooms' => '预约研讨间',
    'campus_water' => '查看订水余量',
    'extra_discover' => '检索馆藏文献',
    'extra_discover_library_account' => '查看借阅账户',
    _ => '点开查看',
  };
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
    this.warningNotifier,
    required super.child,
  });

  final IconData icon;
  final String title;
  final Color accent;
  final bool compact;
  final ValueNotifier<bool>? warningNotifier;

  static ServiceCardHeaderContext? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ServiceCardHeaderContext>();

  @override
  bool updateShouldNotify(ServiceCardHeaderContext oldWidget) =>
      icon != oldWidget.icon ||
      title != oldWidget.title ||
      accent != oldWidget.accent ||
      compact != oldWidget.compact ||
      warningNotifier != oldWidget.warningNotifier;
}

class ServiceCard extends StatefulWidget {
  const ServiceCard({
    super.key,
    required this.service,
    this.onTap,
    this.compact = false,
    this.dense = false,
    this.preview,
    this.editMode = false,
    this.onRemove,
    this.onMoveBackward,
    this.onMoveForward,
  });

  final ServiceItem service;
  final VoidCallback? onTap;
  final bool compact;
  final bool dense;
  final Widget? preview;
  final bool editMode;
  final VoidCallback? onRemove;
  final VoidCallback? onMoveBackward;
  final VoidCallback? onMoveForward;

  @override
  State<ServiceCard> createState() => _ServiceCardState();
}

class _ServiceCardState extends State<ServiceCard> {
  final ValueNotifier<bool> _warningNotifier = ValueNotifier<bool>(false);
  bool _hovered = false;

  @override
  void didUpdateWidget(covariant ServiceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service.id != widget.service.id || widget.preview == null) {
      if (_warningNotifier.value) {
        _warningNotifier.value = false;
      }
    }
  }

  @override
  void dispose() {
    _warningNotifier.dispose();
    super.dispose();
  }

  Widget _wrapCompactPreview({
    required BuildContext context,
    required bool compact,
    required Widget child,
  }) {
    if (!compact) return child;
    final mediaQuery = MediaQuery.of(context);
    final baseFactor = mediaQuery.textScaler.scale(14.0) / 14.0;
    final compactFactor = (baseFactor * 0.88).clamp(0.84, 1.15);
    return MediaQuery(
      data: mediaQuery.copyWith(
        textScaler: TextScaler.linear(compactFactor),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final service = widget.service;
    final editMode = widget.editMode;
    final compact = widget.compact;
    final preview = widget.preview;
    final accent = serviceCategoryAccent(context, service.category);
    final displayTitle = serviceCardDisplayTitle(service);
    final summaryText = service.summary?.trim();
    final hasSummary = summaryText != null && summaryText.isNotEmpty;
    if (widget.dense && !editMode && preview == null) {
      final colors = theme.colorScheme;
      final subtitle = hasSummary
          ? summaryText
          : (service.id == 'laundry'
                ? '去绑定宿舍楼 →'
                : service.canRead
                ? serviceQuickActionLabel(service)
                : service.resolvedStatusLabel);
      return Semantics(
        container: true,
        button: widget.onTap != null,
        label: displayTitle,
        child: ThudoSurface(
          onTap: widget.onTap,
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 7)
              : const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
          borderRadius: ThudoRadius.medium,
          child: Row(
            children: [
              Container(
                width: compact ? 28 : 30,
                height: compact ? 28 : 30,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.10),
                  borderRadius: ThudoRadius.small,
                ),
                alignment: Alignment.center,
                child: Icon(
                  service.resolvedIcon,
                  size: compact ? 15 : 17,
                  color: accent,
                ),
              ),
              SizedBox(width: compact ? 8 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: compact ? 13 : null,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: compact ? 11.5 : null,
                        color: service.canRead || service.id == 'laundry'
                            ? colors.onSurfaceVariant
                            : accent,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: compact ? 2 : ThudoSpacing.xs),
              Icon(
                Icons.chevron_right_rounded,
                size: compact ? 14 : 16,
                color: colors.onSurfaceVariant.withValues(alpha: 0.55),
              ),
            ],
          ),
        ),
      );
    }
    final previewHandlesHeader =
        !editMode && preview is ServiceCardHeaderConsumer;

    final cardChild = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: !editMode && preview == null
          ? MainAxisAlignment.spaceBetween
          : MainAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!previewHandlesHeader)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: compact ? 24 : 28,
                    height: compact ? 24 : 28,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(compact ? 7 : 8),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      service.resolvedIcon,
                      color: accent,
                      size: compact ? 14 : 16,
                    ),
                  ),
                  SizedBox(width: compact ? 6 : 8),
                  Expanded(
                    child: Text(
                      displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: compact
                          ? theme.textTheme.titleSmall?.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            )
                          : theme.textTheme.titleMedium,
                    ),
                  ),
                  if (editMode)
                    ThudoCardHeaderIconButton(
                      tooltip: '移除$displayTitle',
                      onPressed: widget.onRemove,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: widget.onRemove == null
                            ? theme.colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.35,
                              )
                            : theme.colorScheme.error,
                      ),
                    ),
                ],
              ),
            if (preview != null)
              _wrapCompactPreview(
                context: context,
                compact: compact,
                child: previewHandlesHeader
                    ? ServiceCardHeaderContext(
                        icon: service.resolvedIcon,
                        title: displayTitle,
                        accent: accent,
                        compact: compact,
                        warningNotifier: _warningNotifier,
                        child: preview,
                      )
                    : preview,
              )
            else ...[
              SizedBox(height: compact ? 5 : 6),
              if (hasSummary)
                Text(
                  summaryText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: compact ? 11.5 : null,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                Text(
                  service.id == 'laundry'
                      ? '去绑定宿舍楼 →'
                      : service.canRead
                      ? serviceQuickActionLabel(service)
                      : service.resolvedStatusLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: compact ? 11.5 : null,
                    color: service.canRead || service.id == 'laundry'
                        ? theme.colorScheme.onSurfaceVariant
                        : accent,
                  ),
                ),
            ],
          ],
        ),
        if (preview == null && hasSummary && !editMode) ...[
          SizedBox(height: compact ? 6 : 8),
          if (service.id != 'laundry' && !service.canRead)
            Text(
              service.resolvedStatusLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontSize: compact ? 11.5 : null,
                color: accent,
              ),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      serviceQuickActionLabel(service),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: compact ? 11 : null,
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: compact ? 13 : 14,
                    color: accent,
                  ),
                ],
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
                onPressed: widget.onMoveBackward,
                icon: const Icon(Icons.arrow_back_rounded, size: 16),
              ),
              const SizedBox(width: 4),
              ThudoIconButton(
                tooltip: '后移${service.title}',
                onPressed: widget.onMoveForward,
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
              ),
            ],
          ),
        ],
      ],
    );

    return Semantics(
      container: true,
      button: !editMode && widget.onTap != null,
      label: displayTitle,
      child: ValueListenableBuilder<bool>(
        valueListenable: _warningNotifier,
        builder: (context, hasWarning, child) {
          final tokens = ThudoThemeExtension.of(context);
          final isLight = theme.brightness == Brightness.light;
          final Color borderColor;
          final double borderWidth;
          if (editMode) {
            borderColor = theme.colorScheme.primary.withValues(alpha: 0.45);
            borderWidth = 1.2;
          } else if (hasWarning) {
            borderColor = theme.colorScheme.error.withValues(alpha: 0.55);
            borderWidth = 1.2;
          } else if (_hovered && widget.onTap != null) {
            borderColor = accent.withValues(alpha: isLight ? 0.42 : 0.55);
            borderWidth = 1.0;
          } else {
            borderColor = tokens.border.withValues(alpha: isLight ? 0.36 : 0.48);
            borderWidth = 0.75;
          }
          return MouseRegion(
            cursor: !editMode && widget.onTap != null
                ? SystemMouseCursors.click
                : MouseCursor.defer,
            onEnter: (_) {
              if (!_hovered) setState(() => _hovered = true);
            },
            onExit: (_) {
              if (_hovered) setState(() => _hovered = false);
            },
            child: AnimatedContainer(
              duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
              curve: ThudoMotion.standard,
              decoration: BoxDecoration(
                borderRadius: ThudoRadius.large,
                border: Border.all(color: borderColor, width: borderWidth),
              ),
              child: ThudoSurface(
                onTap: editMode ? null : widget.onTap,
                border: BorderSide.none,
                padding: EdgeInsets.all(compact ? 10 : 12),
                child: child!,
              ),
            ),
          );
        },
        child: cardChild,
      ),
    );
  }
}
