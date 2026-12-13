import 'dart:async';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import 'service_models.dart';
import 'widgets/service_action_views.dart';
import 'widgets/service_feature_frame.dart';

export '../../data/runtime_lifecycle.dart'
    show RuntimeOperationPriority, RuntimeReadScope;

@immutable
class ServiceFeature {
  const ServiceFeature(
    this.key,
    this.title,
    this.icon, {
    this.requiredAnyCapabilities,
  });
  final String key;
  final String title;
  final IconData icon;

  /// When set, this consolidated workspace mounts if ANY of these capability
  /// keys is advertised in the Rust service catalog. Inner sections remain
  /// individually gated on their exact capability keys.
  final List<String>? requiredAnyCapabilities;

  List<String> get capabilityKeys =>
      requiredAnyCapabilities == null || requiredAnyCapabilities!.isEmpty
      ? [key]
      : requiredAnyCapabilities!;

  bool isAuthorizedBy(Iterable<String> advertisedCapabilities) {
    final set = advertisedCapabilities is Set<String>
        ? advertisedCapabilities
        : advertisedCapabilities.toSet();
    return capabilityKeys.any(set.contains);
  }
}

/// UI destinations are not permissions. A page mounts its reader only after
/// the current Rust catalog advertises the selected capability.
const serviceWorkspaceFeatures = <String, List<ServiceFeature>>{
  'learn': [
    ServiceFeature('read_courses', '我的课程', Icons.auto_stories_outlined),
    ServiceFeature('read_term_calendar', '学期时间线', Icons.date_range_outlined),
    ServiceFeature(
      'read_school_calendar',
      '学校校历',
      Icons.calendar_view_month_outlined,
    ),
    ServiceFeature('read_announcements', '课程公告', Icons.campaign_outlined),
    ServiceFeature('read_schedule', '课表', Icons.calendar_month_outlined),
  ],
  'registrar': [
    ServiceFeature(
      'read_grades',
      '教务系统',
      Icons.school_outlined,
      requiredAnyCapabilities: ['read_grades', 'read_exams'],
    ),
  ],
  'info': [
    ServiceFeature('read_announcements', '校园资讯', Icons.newspaper_outlined),
  ],
  'library': [
    ServiceFeature('read_library_seats', '座位查询', Icons.event_seat_outlined),
  ],
  'campus_card': [
    ServiceFeature(
      'read_card_balance',
      '我的校园卡',
      Icons.credit_card_outlined,
      requiredAnyCapabilities: ['read_card_balance', 'read_card_transactions'],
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
    ServiceFeature(
      'read_electricity_remainder',
      '宿舍电费',
      Icons.bolt_outlined,
      requiredAnyCapabilities: [
        'read_electricity_remainder',
        'read_electricity_history',
      ],
    ),
  ],
  'usereg': [
    ServiceFeature(
      'manage_online_devices',
      '网络自助',
      Icons.devices_outlined,
      requiredAnyCapabilities: [
        'manage_online_devices',
        'read_network_balance',
        'read_network_account',
      ],
    ),
  ],
  'tunet': [
    ServiceFeature('read_network_status', 'TUNet 门户状态', Icons.wifi_outlined),
  ],
};

/// Old shortcuts still open the complete, capability-checked workspace.
/// Supporting views are consolidated into single scrollable pages.
String? serviceWorkspaceFeatureKey(String serviceId, String? feature) =>
    switch ((serviceId, feature)) {
      ('library', 'read_library_areas' || 'read_library_socket_status') =>
        'read_library_seats',
      ('electricity', 'read_electricity_history') =>
        'read_electricity_remainder',
      ('campus_card', 'read_card_transactions') => 'read_card_balance',
      ('usereg', 'read_network_balance' || 'read_network_account') =>
        'manage_online_devices',
      ('registrar', 'read_exams') => 'read_grades',
      _ => feature,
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
    this.connectFeature,
    this.initialService,
    this.initialFeature,
    this.embedded = false,
  });

  final String serviceId;
  final Future<List<ServiceItem>> Function() loadCatalog;
  final ServiceFeatureBuilder buildFeature;
  final Future<void> Function(ServiceItem service) connect;
  final Future<void> Function(ServiceItem service, String feature)?
  connectFeature;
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
  int _readerRefreshRevision = 0;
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
    final initialFeature = serviceWorkspaceFeatureKey(
      widget.serviceId,
      widget.initialFeature,
    );
    _selected = _features.any((item) => item.key == initialFeature)
        ? initialFeature!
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
    if (!TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }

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
      unawaited(_load(quiet: true, refreshSelected: true));
    }
  }

  Future<void> _load({
    bool resetContent = false,
    bool quiet = false,
    bool refreshSelected = false,
  }) async {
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
      final selectedFeature = _features
          .where((item) => item.key == _selected)
          .firstOrNull;
      final capabilitiesChanged = _authorizedCapabilitiesChanged(
        _service,
        latest,
        selectedFeature,
      );
      final readerRevoked =
          _service?.canRead == true &&
          (!latest.canRead ||
              selectedFeature == null ||
              !selectedFeature.isAuthorizedBy(latest.capabilities) ||
              capabilitiesChanged);
      setState(() {
        _service = latest;
        _loading = false;
        _error = null;
        if (!_initialFeatureChosen && latest.canRead) {
          final explicit = _features.any(
            (feature) =>
                feature.key ==
                serviceWorkspaceFeatureKey(
                  widget.serviceId,
                  widget.initialFeature,
                ),
          );
          // Opening a service should land on an operation the current
          // account can actually use. An explicitly requested operation is
          // never silently replaced by a different feature.
          if (!explicit &&
              (selectedFeature == null ||
                  !selectedFeature.isAuthorizedBy(latest.capabilities))) {
            final firstAllowed = _features
                .where((feature) => feature.isAuthorizedBy(latest.capabilities))
                .firstOrNull;
            if (firstAllowed != null) _selected = firstAllowed.key;
          }
          _initialFeatureChosen = true;
        }
        final activeFeature = _features
            .where((item) => item.key == _selected)
            .firstOrNull;
        // A lazy reader establishing its service must not remount itself and
        // issue the same request a second time after the catalog changes.
        if (resetContent || readerRevoked) {
          _feature = null;
          _contentRevision++;
        } else if (refreshSelected &&
            latest.canRead &&
            activeFeature != null &&
            activeFeature.isAuthorizedBy(latest.capabilities) &&
            activeFeature.capabilityKeys.any(
              (cap) =>
                  cap.startsWith('read_') && latest.capabilities.contains(cap),
            )) {
          // The retained reader refreshes in place. Do not destroy its state
          // and do not send this signal to auth, connection or write actions.
          _readerRefreshRevision++;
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

  bool _authorizedCapabilitiesChanged(
    ServiceItem? previous,
    ServiceItem latest,
    ServiceFeature? feature,
  ) {
    if (previous == null || !previous.canRead || feature == null) {
      return false;
    }
    final prevAllowed = feature.capabilityKeys
        .where(previous.capabilities.contains)
        .toSet();
    final nextAllowed = feature.capabilityKeys
        .where(latest.capabilities.contains)
        .toSet();
    return prevAllowed.length != nextAllowed.length ||
        !prevAllowed.containsAll(nextAllowed);
  }

  Future<void> _connect() async {
    final service = _service;
    if (_connecting || _loading || service == null) return;
    // Confirmation is a state transition, not a message: the handoff is only
    // reported once the catalog itself has moved this service from
    // "not readable" to "readable".  A service that was already readable is
    // never re-announced.
    setState(() {
      _connecting = true;
      _error = null;
      _feature = null;
    });
    String? error;
    try {
      if (widget.connectFeature case final connect?) {
        await connect(service, _selected);
      } else {
        await widget.connect(service);
      }
    } on Object catch (_) {
      error = '登录未完成，请重试。';
    }
    if (!mounted) return;
    await _load(resetContent: true);
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _error = error ?? _error;
    });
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
        onLogin: service == null ? null : () => unawaited(_connect()),
        sessionExpired: service != null && !service.canRead,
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
    } else if (!service.canRead) {
      final secondFactor = service.availability == 'requires_second_factor';
      body = _WorkspaceConnectionCard(
        service: service,
        feature: selected,
        secondFactor: secondFactor,
        onConnect: () => unawaited(_connect()),
      );
    } else if (!selected.isAuthorizedBy(service.capabilities)) {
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
      body = _feature!;
    }
    return ServicePageHost(
      key: ValueKey('workspace-${widget.serviceId}'),
      title: Text(selected?.title ?? '校园服务'),
      showBack: !widget.embedded,
      onLogin: () => unawaited(_connect()),
      readRefreshRevision: _readerRefreshRevision,
      actions: [
        if (widget.serviceId == 'learn' && _features.length > 1)
          ThudoPopoverMenu<String>(
            tooltip: '更多课程功能',
            icon: Icons.more_horiz,
            onSelected: _select,
            triggerBuilder: (context, toggle) => ThudoIconButton(
              icon: const Icon(Icons.more_horiz),
              tooltip: '更多课程功能',
              onPressed: (!_loading && !_connecting) ? toggle : null,
            ),
            items: [
              for (final feature in _features)
                if (feature.key != _selected)
                  ThudoMenuItem<String>(
                    value: feature.key,
                    label: feature.title,
                    icon: feature.icon,
                    enabled: !_loading && !_connecting,
                  ),
            ],
          ),
      ],
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.serviceId != 'learn' && _features.length > 1)
              _WorkspaceFeatureNav(
                features: _features,
                selected: _selected,
                disabled: _loading || _connecting,
                onSelected: _select,
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 0, 0, 8),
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
        borderRadius: ThudoRadius.pillRadius,
        child: ThudoTappable(
          onTap: disabled ? null : onTap,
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
          child: ThudoSurface(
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
                      : '登录后查看${feature.title}',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 22),
                ThudoButton(
                  key: const ValueKey('workspace-connect'),
                  variant: FButtonVariant.primary,
                  size: FButtonSizeVariant.md,
                  onPress: onConnect,
                  prefix: Icon(
                    secondFactor ? Icons.verified_user_outlined : Icons.login,
                    size: 18,
                  ),
                  child: Text(
                    secondFactor
                        ? '继续验证'
                        : service.availability == 'requires_service_session'
                        ? '登录并查看'
                        : '登录',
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
