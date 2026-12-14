import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import 'package:thudo/core/core.dart' hide ThudoSurface;
import 'package:thudo/state/service_action_state.dart';

import '../overview/widgets/overview_components.dart' show ThudoSurface;
import 'service_detail_mapping.dart';
import 'service_models.dart';
import 'widgets/service_state_views.dart';
import 'widgets/service_card.dart';

class ServiceDetailPage extends StatelessWidget {
  const ServiceDetailPage({
    super.key,
    required this.state,
    this.title = '服务详情',
    this.onBack,
    this.onRetry,
    this.onAction,
  });

  /// Creates a ready detail page from safe catalog metadata.
  ///
  /// The mapper only prepares local sections and callback actions. The
  /// callback owner decides whether an action should navigate or load data.
  factory ServiceDetailPage.fromService({
    Key? key,
    required ServiceItem service,
    ServiceDetailMapper mapper = const ServiceDetailMapper(),
    String title = '服务详情',
    VoidCallback? onBack,
    VoidCallback? onRetry,
    ValueChanged<ServiceAction>? onAction,
  }) {
    return ServiceDetailPage(
      key: key,
      state: ServiceDetailState.ready(mapper.map(service)),
      title: title,
      onBack: onBack,
      onRetry: onRetry,
      onAction: onAction,
    );
  }

  final ServiceDetailState state;
  final String title;
  final VoidCallback? onBack;
  final VoidCallback? onRetry;
  final ValueChanged<ServiceAction>? onAction;

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: Text(title),
      maxWidth: ThudoBreakpoints.maxContentWidth,
      showBackButton: false,
      leading: onBack == null
          ? null
          : ThudoButton.icon(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              semanticsLabel: '返回',
              onPress: onBack,
              child: const Icon(Icons.arrow_back),
            ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: ThudoSpacing.lg,
            vertical: ThudoSpacing.md,
          ),
          child: _DetailStateContent(
            state: state,
            onRetry: onRetry,
            onAction: onAction,
          ),
        ),
      ),
    );
  }
}

class _DetailStateContent extends StatefulWidget {
  const _DetailStateContent({
    required this.state,
    required this.onRetry,
    required this.onAction,
  });

  final ServiceDetailState state;
  final VoidCallback? onRetry;
  final ValueChanged<ServiceAction>? onAction;

  @override
  State<_DetailStateContent> createState() => _DetailStateContentState();
}

class _DetailStateContentState extends State<_DetailStateContent> {
  ServiceDetailData? _lastReadyData;

  @override
  void initState() {
    super.initState();
    if (widget.state case ServiceDetailReadyState(:final data)) {
      _lastReadyData = data;
    }
  }

  @override
  void didUpdateWidget(covariant _DetailStateContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state case ServiceDetailReadyState(:final data)) {
      _lastReadyData = data;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final cachedData = _lastReadyData;
    final isRefreshingWithCache =
        state is ServiceDetailLoadingState && cachedData != null;

    final Widget child;
    if (state is ServiceDetailLoadingState && cachedData == null) {
      child = const KeyedSubtree(
        key: ValueKey<String>('detail-loading'),
        child: ServiceDetailLoadingView(),
      );
    } else if (state case ServiceDetailErrorState(:final message)) {
      child = KeyedSubtree(
        key: const ValueKey<String>('detail-error'),
        child: _StateSurface(
          leadingAccentColor: ThudoThemeExtension.of(context).danger,
          child: ServiceErrorState(
            message: message.trim().isEmpty ? '请稍后再试' : message,
            onRetry: widget.onRetry,
          ),
        ),
      );
    } else {
      final data = state is ServiceDetailReadyState ? state.data : cachedData!;
      child = KeyedSubtree(
        key: ValueKey<String>('detail-ready-${data.service.id}'),
        child: _ServiceDetailContent(data: data, onAction: widget.onAction),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ThudoFixedProgressSlot(active: isRefreshingWithCache, height: 2),
        ThudoAnimatedSwitcher(child: child),
      ],
    );
  }
}

class _ServiceDetailContent extends StatelessWidget {
  const _ServiceDetailContent({required this.data, required this.onAction});

  final ServiceDetailData data;
  final ValueChanged<ServiceAction>? onAction;

  @override
  Widget build(BuildContext context) {
    // A detail page can be reused in a read-only preview or fixture. Do not
    // render action buttons when no runtime callback is wired; a disabled
    // button would look like an available service operation without a real
    // execution path.
    final actions = onAction == null
        ? const <ServiceAction>[]
        : _effectiveActions(data);
    final accent = serviceCategoryAccent(context, data.service.category);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ServiceHero(data: data, actions: actions, onAction: onAction),
        if (data.facts.isNotEmpty) ...[
          const SizedBox(height: ThudoSpacing.md),
          _DetailEntriesCard(
            title: '信息',
            entries: data.facts,
            leadingAccentColor: accent,
          ),
        ],
        for (final section in data.sections)
          if (section.entries.isNotEmpty) ...[
            const SizedBox(height: ThudoSpacing.md),
            _DetailEntriesCard(
              title: section.title,
              entries: section.entries,
              leadingAccentColor: accent,
            ),
          ],
      ],
    );
  }

  /// The Rust catalog's [ServiceItem.availability] is the authoritative
  /// lifecycle signal.  The normal mapper already turns it into an action,
  /// but this last boundary also handles old or partially localized catalog
  /// entries that only arrive with a status such as “未登录”.
  ///
  /// Every fallback uses an ID consumed by the existing application action
  /// router.  Pressing the button therefore invokes the real runtime flow;
  /// this page never marks a session successful by itself.
  List<ServiceAction> _effectiveActions(ServiceDetailData data) {
    final actions = List<ServiceAction>.of(data.actions);
    final fallback = _authenticationFallback(data.service);
    if (fallback != null &&
        actions.every((action) => action.id != fallback.id)) {
      actions.insert(0, fallback);
    }
    return List<ServiceAction>.unmodifiable(actions);
  }

  ServiceAction? _authenticationFallback(ServiceItem service) {
    final serviceId = service.id.trim().toLowerCase();
    final availability = _wireKey(service.availability);

    switch (availability) {
      case 'requires_authentication':
        return _supportsSharedIdentity(serviceId)
            ? const ServiceAction(
                id: ServiceActionId.authenticate,
                label: '登录',
                icon: Icons.login,
                style: ServiceActionStyle.primary,
              )
            : null;
      case 'requires_second_factor':
        return _supportsSharedIdentity(serviceId)
            ? const ServiceAction(
                id: ServiceActionId.secondFactor,
                label: '继续认证',
                icon: Icons.verified_user_outlined,
                style: ServiceActionStyle.primary,
              )
            : null;
      case 'requires_service_session':
        return _supportsSharedIdentity(serviceId)
            ? const ServiceAction(
                id: ServiceActionId.establishIdentitySession,
                label: '使用统一认证建立会话',
                icon: Icons.verified_user_outlined,
                style: ServiceActionStyle.primary,
              )
            : null;
      case 'requires_independent_login':
        return _independentLoginAction(serviceId);
    }

    // Older catalog payloads may have lost the wire availability while
    // retaining the explicit user-facing status. Limit this compatibility
    // path to the known service IDs so an arbitrary future entry cannot gain
    // a button whose backend route has not been audited.
    final statusLabel = service.statusLabel?.trim();
    if (availability == 'unknown' &&
        (statusLabel == '未登录' || statusLabel == '未认证')) {
      if (_supportsSharedIdentity(serviceId)) {
        return const ServiceAction(
          id: ServiceActionId.authenticate,
          label: '登录',
          icon: Icons.login,
          style: ServiceActionStyle.primary,
        );
      }
      return _independentLoginAction(serviceId);
    }
    return null;
  }

  ServiceAction? _independentLoginAction(String serviceId) {
    return switch (serviceId) {
      'usereg' => const ServiceAction(
        id: ServiceActionId.loginService,
        label: '登录网络自助',
        icon: Icons.login,
        style: ServiceActionStyle.primary,
      ),
      'tunet' => const ServiceAction(
        id: ServiceActionId.loginService,
        label: '登录 TUNet 门户',
        icon: Icons.login,
        style: ServiceActionStyle.primary,
      ),
      _ => null,
    };
  }

  bool _supportsSharedIdentity(String serviceId) {
    return switch (serviceId) {
      'identity' ||
      'learn' ||
      'registrar' ||
      'info' ||
      'classroom' ||
      'electricity' ||
      'library' ||
      'campus_card' => true,
      _ => false,
    };
  }

  String _wireKey(String value) {
    final text = value.trim();
    if (text.isEmpty) {
      return 'unknown';
    }
    final separator = text.lastIndexOf('.');
    return (separator == -1 ? text : text.substring(separator + 1))
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (match) => '${match.group(1)}_${match.group(2)}',
        )
        .replaceAll('-', '_')
        .toLowerCase();
  }
}

class _ServiceHero extends StatelessWidget {
  const _ServiceHero({
    required this.data,
    required this.actions,
    required this.onAction,
  });

  final ServiceDetailData data;
  final List<ServiceAction> actions;
  final ValueChanged<ServiceAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final service = data.service;
    final accent = serviceCategoryAccent(context, service.category);
    final (statusTone, statusIcon) = switch (service.status) {
      ServiceStatus.available => (
        ThudoStatusTone.success,
        Icons.check_circle_outline_rounded,
      ),
      ServiceStatus.degraded => (
        ThudoStatusTone.warning,
        Icons.warning_amber_rounded,
      ),
      ServiceStatus.unavailable => (
        ThudoStatusTone.danger,
        Icons.error_outline_rounded,
      ),
      ServiceStatus.unknown => (
        ThudoStatusTone.neutral,
        Icons.help_outline_rounded,
      ),
    };

    return ThudoSurface(
      padding: ThudoSpacing.card,
      leadingAccentColor: accent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final identity = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: ThudoRadius.large,
                  border: Border.all(
                    color: accent.withValues(alpha: 0.22),
                    width: 1,
                  ),
                ),
                child: SizedBox.square(
                  dimension: compact ? 56 : 64,
                  child: Icon(
                    service.icon.data,
                    color: accent,
                    size: compact ? 27 : 30,
                  ),
                ),
              ),
              const SizedBox(width: ThudoSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      service.title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: ThudoSpacing.sm),
                    Wrap(
                      spacing: ThudoSpacing.xs,
                      runSpacing: ThudoSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ThudoStatusPill(
                          label: service.category.label,
                          customColor: accent,
                          compact: true,
                        ),
                        if (data.updatedLabel case final label?
                            when label.trim().isNotEmpty)
                          ThudoStatusPill(
                            icon: Icons.schedule_rounded,
                            label: label,
                            tone: ThudoStatusTone.neutral,
                            compact: true,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
          final status = ThudoStatusPill(
            icon: statusIcon,
            label: service.resolvedStatusLabel,
            tone: statusTone,
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (compact) ...[
                identity,
                const SizedBox(height: ThudoSpacing.md),
                status,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: identity),
                    const SizedBox(width: ThudoSpacing.md),
                    status,
                  ],
                ),
              if (data.description case final description?
                  when description.trim().isNotEmpty) ...[
                const SizedBox(height: ThudoSpacing.lg),
                const ThudoDivider(),
                const SizedBox(height: ThudoSpacing.lg),
                Text(
                  description,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: ThudoSpacing.lg),
                ThudoEqualRow(
                  spacing: ThudoSpacing.sm,
                  runSpacing: ThudoSpacing.sm,
                  minItemWidth: 140,
                  maxColumns: 4,
                  children: [
                    for (final action in actions)
                      ThudoButton(
                        key: ValueKey<String>('service-action-${action.id}'),
                        variant: _buttonVariant(action.style),
                        size: FButtonSizeVariant.md,
                        mainAxisSize: MainAxisSize.max,
                        semanticsLabel: action.label,
                        onPress: onAction == null || !action.enabled
                            ? null
                            : () => onAction!(action),
                        prefix: action.icon == null
                            ? null
                            : Icon(action.icon, size: 18),
                        child: Text(
                          action.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  FButtonVariant _buttonVariant(ServiceActionStyle style) {
    return switch (style) {
      ServiceActionStyle.primary => FButtonVariant.primary,
      ServiceActionStyle.secondary => FButtonVariant.outline,
      ServiceActionStyle.destructive => FButtonVariant.destructive,
    };
  }
}

class _DetailEntriesCard extends StatelessWidget {
  const _DetailEntriesCard({
    required this.title,
    required this.entries,
    this.leadingAccentColor,
  });

  final String title;
  final List<ServiceDetailEntry> entries;
  final Color? leadingAccentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = leadingAccentColor ?? theme.colorScheme.primary;
    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      leadingAccentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: ThudoSpacing.sm),
              ThudoStatusPill(
                label: '${entries.length} 项',
                tone: ThudoStatusTone.neutral,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.sm),
          const ThudoDivider(),
          const SizedBox(height: ThudoSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final maxColumns = constraints.maxWidth >= 860
                  ? 3
                  : constraints.maxWidth >= 500
                  ? 2
                  : 1;
              if (maxColumns == 1 || entries.length <= 1) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < entries.length; index++) ...[
                      if (index > 0) const SizedBox(height: ThudoSpacing.sm),
                      _DetailEntryTile(
                        entry: entries[index],
                        accent: accent,
                      ),
                    ],
                  ],
                );
              }
              final rows = <Widget>[];
              var i = 0;
              while (i < entries.length) {
                final first = entries[i];
                final firstIsLong = first.value.trim().length > 34;
                if (rows.isNotEmpty) {
                  rows.add(const SizedBox(height: ThudoSpacing.sm));
                }
                if (firstIsLong) {
                  rows.add(_DetailEntryTile(entry: first, accent: accent));
                  i += 1;
                  continue;
                }
                final rowEntries = <ServiceDetailEntry>[first];
                while (rowEntries.length < maxColumns &&
                    i + rowEntries.length < entries.length &&
                    entries[i + rowEntries.length].value.trim().length <= 34) {
                  rowEntries.add(entries[i + rowEntries.length]);
                }
                if (rowEntries.length == 1) {
                  rows.add(_DetailEntryTile(entry: first, accent: accent));
                } else {
                  rows.add(
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var col = 0; col < rowEntries.length; col++) ...[
                            if (col > 0)
                              const SizedBox(width: ThudoSpacing.sm),
                            Expanded(
                              child: _DetailEntryTile(
                                entry: rowEntries[col],
                                accent: accent,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }
                i += rowEntries.length;
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rows,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DetailEntryTile extends StatelessWidget {
  const _DetailEntryTile({required this.entry, required this.accent});

  final ServiceDetailEntry entry;
  final Color accent;

  ThudoStatusTone? _inferStatusTone(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty || normalized.length > 14) return null;
    const successValues = {
      '已连接',
      '可用',
      '正常',
      '已登录',
      '在线',
      '已启用',
      '已开启',
      '已同步',
      '运行正常',
    };
    const warningValues = {
      '未登录',
      '待认证',
      '受限',
      '需二次认证',
      '需要二次认证',
      '维护中',
      '降级',
      '部分可用',
      '待确认',
    };
    const dangerValues = {
      '不可用',
      '失败',
      '已过期',
      '会话已过期',
      '离线',
      '异常',
      '已断开',
    };
    if (successValues.contains(normalized)) return ThudoStatusTone.success;
    if (warningValues.contains(normalized)) return ThudoStatusTone.warning;
    if (dangerValues.contains(normalized)) return ThudoStatusTone.danger;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final statusTone = _inferStatusTone(entry.value);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark
            ? scheme.surfaceContainerHigh.withValues(alpha: 0.65)
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 11,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (statusTone != null)
              ThudoStatusPill(
                label: entry.value,
                tone: statusTone,
                compact: true,
              )
            else
              Text(
                entry.value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                  height: 1.35,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StateSurface extends StatelessWidget {
  const _StateSurface({
    required this.child,
    this.leadingAccentColor,
  });

  final Widget child;
  final Color? leadingAccentColor;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      padding: EdgeInsets.zero,
      leadingAccentColor: leadingAccentColor,
      child: child,
    );
  }
}
