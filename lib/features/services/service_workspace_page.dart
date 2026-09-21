import 'dart:async';
import 'package:flutter/material.dart';

import '../../core/core.dart';
import 'service_models.dart';
import 'widgets/service_action_views.dart';
import 'widgets/service_card.dart';
import 'widgets/service_feature_frame.dart';
import 'widgets/service_status_badge.dart';

@immutable
class ServiceFeature {
  const ServiceFeature(this.key, this.title, this.icon);
  final String key;
  final String title;
  final IconData icon;
}

/// UI destinations are not permissions. A page mounts its reader only after
/// the current Rust catalog advertises the selected capability.
const serviceWorkspaceFeatures = <String, List<ServiceFeature>>{
  'learn': [
    ServiceFeature('read_courses', '我的课程', Icons.auto_stories_outlined),
    ServiceFeature('read_announcements', '课程公告', Icons.campaign_outlined),
    ServiceFeature('read_schedule', '课表', Icons.calendar_month_outlined),
  ],
  'registrar': [
    ServiceFeature('read_grades', '成绩查询', Icons.school_outlined),
    ServiceFeature('read_exams', '考试安排', Icons.event_note_outlined),
  ],
  'info': [
    ServiceFeature('read_announcements', '校园资讯', Icons.newspaper_outlined),
  ],
  'library': [
    ServiceFeature('read_library_seats', '座位查询', Icons.event_seat_outlined),
    ServiceFeature('read_library_areas', '场馆与区域', Icons.local_library_outlined),
    ServiceFeature('read_library_socket_status', '插座状态', Icons.power_outlined),
  ],
  'campus_card': [
    ServiceFeature('read_card_balance', '我的校园卡', Icons.credit_card_outlined),
    ServiceFeature(
      'read_card_transactions',
      '交易明细',
      Icons.receipt_long_outlined,
    ),
  ],
  'classroom': [
    ServiceFeature(
      'read_classroom_availability',
      '空闲教室',
      Icons.meeting_room_outlined,
    ),
  ],
  'electricity': [
    ServiceFeature('read_electricity_remainder', '电费余额', Icons.bolt_outlined),
    ServiceFeature('read_electricity_history', '缴费记录', Icons.history_outlined),
  ],
  'usereg': [
    ServiceFeature('manage_online_devices', '在线设备', Icons.devices_outlined),
    ServiceFeature('read_network_balance', '用量与余额', Icons.data_usage_outlined),
    ServiceFeature(
      'read_network_account',
      '网络账户',
      Icons.manage_accounts_outlined,
    ),
  ],
  'tunet': [
    ServiceFeature('read_network_status', '校园网连接', Icons.wifi_outlined),
  ],
};

typedef ServiceFeatureBuilder =
    Widget Function(
      BuildContext context,
      ServiceItem service,
      ServiceFeature feature,
      VoidCallback recoverSession,
      VoidCallback stateChanged,
    );

class ServiceWorkspacePage extends StatefulWidget {
  const ServiceWorkspacePage({
    super.key,
    required this.serviceId,
    required this.loadCatalog,
    required this.buildFeature,
    required this.connect,
    this.initialService,
    this.initialFeature,
    this.embedded = false,
  });

  final String serviceId;
  final Future<List<ServiceItem>> Function() loadCatalog;
  final ServiceFeatureBuilder buildFeature;
  final Future<void> Function(ServiceItem service) connect;
  final ServiceItem? initialService;
  final String? initialFeature;
  final bool embedded;

  @override
  State<ServiceWorkspacePage> createState() => _ServiceWorkspacePageState();
}

class _ServiceWorkspacePageState extends State<ServiceWorkspacePage>
    with WidgetsBindingObserver {
  ServiceItem? _service;
  late String _selected;
  bool _loading = true;
  bool _connecting = false;
  String? _error;
  int _generation = 0;
  int _contentRevision = 0;
  Widget? _feature;
  bool _initialFeatureChosen = false;
  bool _wasBackgrounded = false;
  DateTime? _lastForegroundRefresh;

  static const _foregroundRefreshCooldown = Duration(seconds: 30);

  List<ServiceFeature> get _features =>
      serviceWorkspaceFeatures[widget.serviceId] ?? const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service = widget.initialService;
    _selected = _features.any((item) => item.key == widget.initialFeature)
        ? widget.initialFeature!
        : (_features.isEmpty ? '' : _features.first.key);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _wasBackgrounded = true;
      return;
    }
    if (state != AppLifecycleState.resumed || !_wasBackgrounded) return;
    _wasBackgrounded = false;

    final now = DateTime.now();
    final previous = _lastForegroundRefresh;
    if (previous != null &&
        now.difference(previous) < _foregroundRefreshCooldown) {
      return;
    }
    _lastForegroundRefresh = now;

    // Rebuild the selected reader through the existing Rust gateway.  A
    // foreground event is not permission for Flutter to establish a service:
    // the Rust reader still chooses fresh cache, bounded live refresh, or a
    // validated stale fallback for this feature.
    if (!_loading && !_connecting) {
      unawaited(_load(resetContent: true));
    }
  }

  Future<void> _load({bool resetContent = false, bool quiet = false}) async {
    final generation = ++_generation;
    if (!mounted) return;
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final items = await widget.loadCatalog();
      if (!mounted || generation != _generation) return;
      final matches = items
          .where((item) => item.id == widget.serviceId)
          .toList();
      if (matches.length != 1) throw StateError('服务目录未确认此功能');
      final latest = matches.single;
      final changed =
          _service?.availability != latest.availability ||
          _service?.capabilities.join('|') != latest.capabilities.join('|');
      setState(() {
        _service = latest;
        _loading = false;
        _error = null;
        if (!_initialFeatureChosen &&
            (latest.status == ServiceStatus.available ||
                latest.status == ServiceStatus.degraded)) {
          final explicit = _features.any(
            (feature) => feature.key == widget.initialFeature,
          );
          // Opening a service should land on an operation the current
          // account can actually use. An explicitly requested operation is
          // never silently replaced by a different feature.
          if (!explicit && !latest.capabilities.contains(_selected)) {
            final firstAllowed = _features
                .where((feature) => latest.capabilities.contains(feature.key))
                .firstOrNull;
            if (firstAllowed != null) _selected = firstAllowed.key;
          }
          _initialFeatureChosen = true;
        }
        if (resetContent || changed) {
          _feature = null;
          _contentRevision++;
        }
      });
    } on Object catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        // An unsuccessful background status refresh is not permission to
        // keep the old reader actionable or to automatically replay it.
        _feature = null;
        _error = '无法确认服务状态，请点击重试。';
      });
    }
  }

  Future<void> _connect() async {
    final service = _service;
    if (_connecting || _loading || service == null) return;
    final wasUsable =
        service.status == ServiceStatus.available ||
        service.status == ServiceStatus.degraded;
    setState(() {
      _connecting = true;
      _error = null;
      _feature = null;
    });
    String? error;
    try {
      await widget.connect(service);
    } on Object catch (_) {
      error = '服务连接未完成，请检查登录状态后重试。';
    }
    if (!mounted) return;
    await _load(resetContent: true);
    if (mounted) {
      final confirmed =
          error == null &&
          !wasUsable &&
          _service != null &&
          (_service!.status == ServiceStatus.available ||
              _service!.status == ServiceStatus.degraded);
      setState(() {
        _connecting = false;
        _error = error ?? _error;
      });
      if (confirmed) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${_service!.title}服务会话已确认'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    }
  }

  void _select(String key) {
    if (_selected == key || _connecting || _loading) return;
    setState(() {
      _initialFeatureChosen = true;
      _selected = key;
      _feature = null;
      _contentRevision++;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;
    final title = service?.title ?? '校园服务';
    final selected = _features
        .where((item) => item.key == _selected)
        .firstOrNull;
    Widget body;
    if (_loading || _connecting) {
      body = ServiceActionLoadingView(
        message: _connecting ? '正在连接服务…' : '正在确认服务状态…',
      );
    } else if (_error != null) {
      body = ServiceActionErrorView(
        message: _error!,
        onRetry: () => unawaited(_load(resetContent: true)),
      );
    } else if (service == null || selected == null) {
      body = const ServiceActionEmptyView(
        title: '暂时无法查看',
        message: '当前没有可用的数据入口，请稍后再试。',
      );
    } else if (service.availability == 'not_configured' ||
        service.availability == 'unsupported') {
      body = ServiceActionEmptyView(
        title: '${selected.title}尚未配置',
        message: '此服务暂未开放，当前无法查看这项功能。',
      );
    } else if (service.status != ServiceStatus.available &&
        service.status != ServiceStatus.degraded) {
      final secondFactor = service.availability == 'requires_second_factor';
      body = _WorkspaceConnectionCard(
        service: service,
        feature: selected,
        secondFactor: secondFactor,
        onConnect: () => unawaited(_connect()),
      );
    } else if (!service.capabilities.contains(selected.key)) {
      body = ServiceActionEmptyView(
        title: '当前账户未开放${selected.title}',
        message: '当前账户暂时无法使用这项功能。',
      );
    } else {
      _feature ??= KeyedSubtree(
        key: ValueKey('${widget.serviceId}:$_selected:$_contentRevision'),
        child: widget.buildFeature(
          context,
          service,
          selected,
          () => unawaited(_connect()),
          () => unawaited(_load(quiet: true)),
        ),
      );
      body = ServicePageScope(child: _feature!);
    }
    return Scaffold(
      key: ValueKey('workspace-${widget.serviceId}'),
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text(title),
        actions: [
          IconButton(
            tooltip: '更新服务状态',
            onPressed: _loading || _connecting
                ? null
                : () => unawaited(_load(resetContent: true)),
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (service != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: _WorkspaceHero(
                      service: service,
                      selectedFeature: selected,
                      loading: _loading,
                      connecting: _connecting,
                    ),
                  ),
                ),
              ),
            if (_features.length > 1)
              _WorkspaceFeatureNav(
                features: _features,
                selected: _selected,
                disabled: _loading || _connecting,
                onSelected: _select,
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: body,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkspaceHero extends StatelessWidget {
  const _WorkspaceHero({
    required this.service,
    required this.selectedFeature,
    required this.loading,
    required this.connecting,
  });

  final ServiceItem service;
  final ServiceFeature? selectedFeature;
  final bool loading;
  final bool connecting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThyouThemeExtension.of(context);
    final accent = serviceCategoryAccent(context, service.category);
    final subtitle = service.summary?.trim();
    return ThyouSurface(
      tone: ThyouSurfaceTone.subtle,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 620;
          final identity = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: ThyouRadius.medium,
                ),
                child: SizedBox.square(
                  dimension: 48,
                  child: Icon(service.icon.data, color: accent, size: 24),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      service.category.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(service.title, style: theme.textTheme.titleLarge),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: compact ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
          final status = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ServiceStatusBadge(
                status: service.status,
                label: service.resolvedStatusLabel,
              ),
              const SizedBox(width: 8),
              Icon(
                service.status == ServiceStatus.available
                    ? Icons.verified_outlined
                    : Icons.info_outline,
                size: 18,
                color: service.status == ServiceStatus.available
                    ? tokens.success
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ],
          );
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [identity, const SizedBox(height: 12), status],
            );
          }
          return Row(
            children: [
              Expanded(child: identity),
              const SizedBox(width: 18),
              status,
            ],
          );
        },
      ),
    );
  }
}

class _WorkspaceFeatureNav extends StatelessWidget {
  const _WorkspaceFeatureNav({
    required this.features,
    required this.selected,
    required this.disabled,
    required this.onSelected,
  });

  final List<ServiceFeature> features;
  final String selected;
  final bool disabled;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          for (var index = 0; index < features.length; index++) ...[
            if (index > 0) const SizedBox(width: 8),
            Padding(
              // Keep the legacy action key as an addressable boundary for
              // routed service tests and accessibility clients. The visible
              // feature tab retains its descriptive workspace key.
              key: ValueKey('service-action-${features[index].key}'),
              padding: EdgeInsets.zero,
              child: _WorkspaceFeatureTab(
                key: ValueKey('workspace-tab-${features[index].key}'),
                feature: features[index],
                selected: selected == features[index].key,
                disabled: disabled,
                onTap: () => onSelected(features[index].key),
                scheme: scheme,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WorkspaceFeatureTab extends StatelessWidget {
  const _WorkspaceFeatureTab({
    super.key,
    required this.feature,
    required this.selected,
    required this.disabled,
    required this.onTap,
    required this.scheme,
  });

  final ServiceFeature feature;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final foreground = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: feature.title,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
        borderRadius: ThyouRadius.pillRadius,
        child: InkWell(
          onTap: disabled ? null : onTap,
          borderRadius: ThyouRadius.pillRadius,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(feature.icon, size: 17, color: foreground),
                const SizedBox(width: 7),
                Text(
                  feature.title,
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: foreground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkspaceConnectionCard extends StatelessWidget {
  const _WorkspaceConnectionCard({
    required this.service,
    required this.feature,
    required this.secondFactor,
    required this.onConnect,
  });

  final ServiceItem service;
  final ServiceFeature feature;
  final bool secondFactor;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ThyouSurface(
            padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: 68,
                    child: Icon(
                      secondFactor
                          ? Icons.verified_user_outlined
                          : feature.icon,
                      size: 32,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  secondFactor
                      ? '完成验证后查看${feature.title}'
                      : '连接${service.title}后查看${feature.title}',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 9),
                Text(
                  secondFactor ? '服务需要一次额外验证。完成后会回到当前功能。' : '连接成功后即可查看这项服务的数据。',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  key: const ValueKey('workspace-connect'),
                  onPressed: onConnect,
                  icon: Icon(
                    secondFactor ? Icons.verified_user_outlined : Icons.login,
                  ),
                  label: Text(
                    secondFactor
                        ? '继续验证'
                        : service.availability == 'requires_service_session'
                        ? '使用统一认证建立会话'
                        : '连接并查看',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
