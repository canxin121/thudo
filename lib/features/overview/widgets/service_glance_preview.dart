import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart'
    show
        ThudoAnimatedSwitcher,
        ThudoArcGauge,
        ThudoCardHeaderIconButton,
        ThudoCardHeaderStatusPill,
        ThudoCardHeaderTools,
        ThudoDotMatrix,
        ThudoGlanceCardSkeleton,
        ThudoMiniSparkline,
        ThudoMotion,
        ThudoProgressRing,
        ThudoPulseDot,
        ThudoStatusPill,
        ThudoStatusTone,
        ThudoTearOffDateBadge,
        ThudoThemeExtension,
        courseAccentColor;
import 'package:intl/intl.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/campus_clock.dart';
import '../../../data/campus_runtime.dart' show P2ReadOnlyCampusRuntimeGateway;
import '../../../data/experience_preferences.dart';
import '../../../data/runtime_lifecycle.dart';
import '../../../data/service_glance_cache.dart';
import '../../../src/rust/api/runtime.dart' as runtime_api;
import '../../../state/campus_auth_controller.dart'
    show
        CampusAuthPhase,
        campusAuthProvider,
        campusRuntimeProvider,
        runtimeErrorMessage;
import '../../services/service_models.dart';
import '../../services/widgets/service_card.dart'
    show ServiceCardHeaderConsumer, ServiceCardHeaderContext;

/// A preview uses only the read capability advertised for this service.
bool serviceSupportsGlance(ServiceItem service) =>
    service.canRead &&
    service.capabilities.contains(
      const {
        'learn': 'read_courses',
        'registrar': 'read_grades',
        'campus_card': 'read_card_balance',
        'electricity': 'read_electricity_remainder',
        'library': 'read_library_areas',
        'classroom': 'read_classroom_availability',
        'info': 'read_announcements',
        'usereg': 'read_network_balance',
        'tunet': 'read_network_status',
        'thos': 'read_pending',
        'laundry': 'read_laundry',
        'extra_library_traffic': 'read_library_traffic',
        'extra_cloud': 'read_cloud_info',
        'extra_hall': 'read_hall_events',
        'extra_career': 'read_career_talks',
        'extra_bus': 'read_campus_bus',
      }[service.id],
    );

class ServiceGlancePreview extends StatefulWidget
    implements ServiceCardHeaderConsumer {
  const ServiceGlancePreview({
    super.key,
    required this.serviceId,
    required this.load,
    this.peek,
    this.refresh,
    required this.enabled,
    this.accent,
    this.autoRefresh = true,
    this.refreshKey,
    this.refreshInterval = const Duration(minutes: 15),
    this.disabledMessage = '点开查看概况',
    this.refreshCoordinator,
  });
  final String serviceId;
  final Future<ServiceGlanceData> Function(String) load;
  final Future<ServiceGlanceData?> Function(String serviceId)? peek;
  final Future<ServiceGlanceData> Function(String serviceId)? refresh;
  final bool enabled;
  final Color? accent;
  final bool autoRefresh;
  final Object? refreshKey;
  final Duration refreshInterval;
  final String disabledMessage;
  final ServiceRefreshCoordinator? refreshCoordinator;
  @override
  State<ServiceGlancePreview> createState() => _ServiceGlancePreviewState();
}

class _ServiceGlancePreviewState extends State<ServiceGlancePreview>
    with WidgetsBindingObserver {
  ServiceGlanceData? _value;
  bool _loading = false;
  bool _failed = false;
  String? _errorMessage;
  bool _needsLoad = true;
  bool _pendingForceRefresh = false;
  bool _peekAttempted = false;
  bool _peekInFlight = false;
  bool _liveRefreshAttempted = false;
  bool _scheduled = false;
  bool _foreground = true;
  bool _tickerEnabled = false;
  bool _routeCurrent = false;
  bool _wasVisible = false;
  int _visibilityEpoch = 0;
  int _generation = 0;
  DateTime? _nextRefresh;
  Timer? _timer;
  Timer? _stagedRefreshTimer;
  RuntimeReadScope? _readScope;

  ServiceRefreshCoordinator get _coordinator =>
      widget.refreshCoordinator ?? ServiceRefreshCoordinator.instance;

  bool get _visible =>
      mounted &&
      widget.enabled &&
      _foreground &&
      _tickerEnabled &&
      _routeCurrent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground = !const {
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.detached,
    }.contains(WidgetsBinding.instance.lifecycleState);
    _triggerPeek();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    _visibilityChanged();
  }

  @override
  void didUpdateWidget(covariant ServiceGlancePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serviceId != widget.serviceId) {
      _generation++;
      _readScope?.dispose();
      _timer?.cancel();
      _stagedRefreshTimer?.cancel();
      _stagedRefreshTimer = null;
      _value = null;
      _loading = false;
      _failed = false;
      _errorMessage = null;
      _needsLoad = true;
      _pendingForceRefresh = false;
      _peekAttempted = false;
      _peekInFlight = false;
      _liveRefreshAttempted = false;
      _nextRefresh = null;
      _triggerPeek();
    } else if (oldWidget.refreshKey != widget.refreshKey &&
        (_failed || _value != null)) {
      // A new completed overview refresh asks for one independent, cache-aware
      // summary read while keeping the currently displayed value on screen.
      // It also gives an initial failure another chance without retrying on
      // ordinary rebuilds or lifecycle notifications.
      _stagedRefreshTimer?.cancel();
      _stagedRefreshTimer = null;
      _needsLoad = true;
      _pendingForceRefresh = false;
      _failed = false;
    } else if (oldWidget.peek == null &&
        widget.peek != null &&
        _value == null) {
      _peekAttempted = false;
      _triggerPeek();
    }
    _visibilityChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (const {
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.detached,
    }.contains(state)) {
      _foreground = false;
    } else if (state == AppLifecycleState.resumed) {
      _foreground = true;
    } else {
      return;
    }
    _visibilityChanged();
  }

  String? _resolveAccountScope() {
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      return container.read(campusAuthProvider).value?.username;
    } catch (_) {
      return null;
    }
  }

  bool _isValueStale(ServiceGlanceData? value, DateTime? date) {
    if (value == null) return false;
    if (value.status == 'stale') return true;
    if (value.source == 'cache') {
      if (date == null) return true;
      final softTtl = _coordinator.specFor(widget.serviceId).softTtl;
      return DateTime.now().difference(date) >= softTtl;
    }
    return false;
  }

  void _triggerPeek() {
    if (_peekAttempted || _value != null) return;
    final account = _resolveAccountScope();
    final syncCached = account == null
        ? null
        : ServiceGlanceCacheStore.instance.peekSync(
            account: account,
            serviceId: widget.serviceId,
          );
    if (syncCached != null && !_isLegacyCloudServerGlance(syncCached)) {
      _peekAttempted = true;
      final observedAt = parseCampusInstant(syncCached.generatedAt);
      final shouldRefresh =
          _isValueStale(syncCached, observedAt) ||
          _coordinator.shouldAutoRefresh(
            widget.serviceId,
            observedAt: observedAt,
          );
      _value = syncCached;
      _needsLoad = shouldRefresh;
      _pendingForceRefresh = shouldRefresh;
      if (!shouldRefresh) {
        _liveRefreshAttempted = true;
        _nextRefresh = DateTime.now().add(widget.refreshInterval);
      }
      return;
    }
    if (widget.peek == null && account == null) {
      _peekAttempted = true;
      return;
    }
    _peekAttempted = true;
    _peekInFlight = true;
    final generation = _generation;
    unawaited(_runPeek(widget.peek, generation));
  }

  void _scheduleStagedLiveRefresh(int generation) {
    if (!_visible || _loading || _failed) return;
    _stagedRefreshTimer?.cancel();
    _needsLoad = false;
    _pendingForceRefresh = false;
    final delay = _coordinator.startupDelayFor(widget.serviceId);
    _stagedRefreshTimer = Timer(delay, () {
      _stagedRefreshTimer = null;
      if (!mounted ||
          generation != _generation ||
          !_visible ||
          _loading ||
          _failed) {
        return;
      }
      unawaited(_load(forceRefresh: true));
    });
  }

  bool _isLegacyCloudServerGlance(ServiceGlanceData data) {
    final headline = data.headline.trim();
    return widget.serviceId == 'extra_cloud' &&
        (headline.startsWith('Seafile ') ||
            data.detail.contains('项服务特性') ||
            data.detail == '清华云盘服务正常');
  }

  static String _formatCloudBytes(BigInt bytes) {
    final value = bytes.toDouble();
    if (value < 1024) return '${bytes.toInt()} B';
    if (value < 1024 * 1024) {
      return '${(value / 1024).toStringAsFixed(1)} KB';
    }
    if (value < 1024 * 1024 * 1024) {
      return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  ServiceGlanceData _buildCloudFallbackGlance(
    ServiceGlanceData base, {
    required bool authenticated,
  }) {
    return ServiceGlanceData(
      headline: authenticated ? '暂未获取资料库' : '登录后查看资料库',
      detail: authenticated
          ? '点开重试加载或免登录打开清华云盘'
          : '点开支持资料库浏览与免登录网页打开',
      source: base.source,
      status: base.status,
      generatedAt: base.generatedAt,
      visualSpec: null,
    );
  }

  Future<({ServiceGlanceData? data, bool authenticated})>
  _tryLoadCloudLibrariesGlance() async {
    ProviderContainer? container;
    try {
      container = ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      return (data: null, authenticated: false);
    }
    final auth = container.read(campusAuthProvider).value;
    final isAuthenticated = auth?.phase == CampusAuthPhase.authenticated;
    if (!isAuthenticated) {
      return (data: null, authenticated: false);
    }
    try {
      final gw = await container.read(campusRuntimeProvider.future);
      final p2 = gw is P2ReadOnlyCampusRuntimeGateway
          ? gw as P2ReadOnlyCampusRuntimeGateway
          : null;
      if (p2 == null) {
        return (data: null, authenticated: true);
      }
      final res = await p2.loadCloudLibraries();
      if (res.error != null && res.error!.trim().isNotEmpty && res.libraries.isEmpty) {
        return (data: null, authenticated: true);
      }
      if (res.libraries.isEmpty) {
        return (
          data: ServiceGlanceData(
            headline: '暂无资料库',
            detail: '点开进入清华云盘创建或同步文件',
            source: res.source,
            status: res.status,
            generatedAt: res.generatedAt,
            visualSpec: null,
          ),
          authenticated: true,
        );
      }
      final sorted = List<runtime_api.CloudLibraryDto>.of(res.libraries)
        ..sort((a, b) => b.mtime.compareTo(a.mtime));
      final totalBytes = sorted.fold<BigInt>(
        BigInt.zero,
        (acc, lib) => acc + lib.size,
      );
      final usageLabel =
          totalBytes > BigInt.zero ? '已用 ${_formatCloudBytes(totalBytes)}' : null;
      final chips = <String>[
        for (final lib in sorted.take(2)) lib.name,
        if (sorted.length > 2) '+${sorted.length - 2}',
      ];
      return (
        data: ServiceGlanceData(
          headline: '${sorted.length} 个资料库',
          detail: usageLabel != null
              ? '$usageLabel · 最近：${sorted.first.name}'
              : '最近：${sorted.first.name}',
          source: res.source,
          status: res.status,
          generatedAt: res.generatedAt,
          visualSpec: GlanceChipsSpec(
            chips: chips,
            headerChip: usageLabel ?? '云盘资料库',
          ),
        ),
        authenticated: true,
      );
    } on Object {
      return (data: null, authenticated: true);
    }
  }

  Future<void> _runPeek(
    Future<ServiceGlanceData?> Function(String)? peek,
    int generation,
  ) async {
    try {
      ServiceGlanceData? cached;
      if (peek != null) {
        try {
          cached = await peek(widget.serviceId);
        } on Object {
          cached = null;
        }
      }
      final account = _resolveAccountScope();
      if (account != null &&
          (cached == null || _isLegacyCloudServerGlance(cached))) {
        final diskCached = await ServiceGlanceCacheStore.instance.read(
          account: account,
          serviceId: widget.serviceId,
        );
        if (diskCached != null && !_isLegacyCloudServerGlance(diskCached)) {
          cached = diskCached;
        }
      }
      if (!mounted || generation != _generation || cached == null) return;
      if (_value == null) {
        if (_isLegacyCloudServerGlance(cached)) {
          // Do not display Seafile version/features; let _load fetch user's libraries.
          return;
        }
        final observedAt = parseCampusInstant(cached.generatedAt);
        final shouldRefresh =
            _isValueStale(cached, observedAt) ||
            _coordinator.shouldAutoRefresh(
              widget.serviceId,
              observedAt: observedAt,
            );
        setState(() {
          _value = cached;
          _needsLoad = shouldRefresh;
          _pendingForceRefresh = shouldRefresh;
          if (!shouldRefresh) {
            _liveRefreshAttempted = true;
            _nextRefresh = DateTime.now().add(widget.refreshInterval);
          }
        });
        if (!shouldRefresh) {
          if (_visible && !_loading && !_failed) {
            _armRefresh();
          }
          return;
        }
        if (_visible && !_loading && !_failed && !_liveRefreshAttempted) {
          _scheduleStagedLiveRefresh(generation);
        }
      }
    } on Object {
      // Cache peek is strictly best-effort and never marks the card as failed.
    } finally {
      if (generation == _generation) {
        _peekInFlight = false;
        if (mounted && _value == null && _visible && !_loading && !_failed) {
          _prepare();
        }
      }
    }
  }

  void _visibilityChanged() {
    final visible = _visible;
    if (visible && !_wasVisible) {
      _visibilityEpoch++;
      _triggerPeek();
    }
    _wasVisible = visible;
    if (!visible) {
      _timer?.cancel();
      _stagedRefreshTimer?.cancel();
      _stagedRefreshTimer = null;
      _readScope?.dispose(); // Only queued reads with no other consumer.
      return;
    }
    if (_value?.source == 'cache' &&
        !_liveRefreshAttempted &&
        !_failed &&
        !_loading) {
      final observedAt = parseCampusInstant(_value!.generatedAt);
      if (_isValueStale(_value!, observedAt) ||
          _coordinator.shouldAutoRefresh(
            widget.serviceId,
            observedAt: observedAt,
          )) {
        _scheduleStagedLiveRefresh(_generation);
        return;
      }
      _liveRefreshAttempted = true;
      _needsLoad = false;
      _pendingForceRefresh = false;
      _nextRefresh ??= DateTime.now().add(widget.refreshInterval);
    } else if (widget.autoRefresh &&
        !_failed &&
        _nextRefresh != null &&
        !DateTime.now().isBefore(_nextRefresh!)) {
      _needsLoad = true;
      _pendingForceRefresh = false;
    }
    _prepare();
  }

  void _prepare() {
    if (!_visible || _loading || _scheduled || _failed || _peekInFlight) return;
    if (!_needsLoad) {
      _armRefresh();
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      // Visibility must be checked at actual dispatch, not only at scheduling.
      if (!_visible || _loading || !_needsLoad || _failed) return;
      final forceRefresh = _pendingForceRefresh;
      _pendingForceRefresh = false;
      unawaited(_load(forceRefresh: forceRefresh));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _armRefresh() {
    _timer?.cancel();
    if (!_visible ||
        !widget.autoRefresh ||
        _failed ||
        _loading ||
        _nextRefresh == null) {
      return;
    }
    final delay = _nextRefresh!.difference(DateTime.now());
    _timer = Timer(delay.isNegative ? Duration.zero : delay, () {
      _needsLoad = true;
      _pendingForceRefresh = false;
      _prepare();
    });
  }

  Future<void> _load({
    bool interactive = false,
    bool forceRefresh = false,
  }) async {
    if (!_visible || _loading) return;
    final generation = _generation;
    final visibilityEpoch = _visibilityEpoch;
    final scope = RuntimeReadScope(
      priority: interactive ? RuntimeOperationPriority.foreground : null,
    );
    _readScope = scope;
    _timer?.cancel();
    _stagedRefreshTimer?.cancel();
    _stagedRefreshTimer = null;
    if (interactive) {
      _coordinator.clearBackoff(widget.serviceId);
    }
    if (forceRefresh || interactive) {
      _liveRefreshAttempted = true;
    }
    var cancelled = false;
    var scheduleStagedRefresh = false;
    setState(() {
      _loading = true;
      _failed = false;
      _needsLoad = false;
    });
    final loader = (forceRefresh || interactive)
        ? (widget.refresh ?? widget.load)
        : widget.load;
    try {
      ServiceGlanceData result;
      if (widget.serviceId == 'extra_cloud') {
        final cloud = await scope.run(_tryLoadCloudLibrariesGlance);
        if (cloud.data != null) {
          result = cloud.data!;
        } else {
          final fallback = await scope.run(() => loader(widget.serviceId));
          result = _isLegacyCloudServerGlance(fallback)
              ? _buildCloudFallbackGlance(
                  fallback,
                  authenticated: cloud.authenticated,
                )
              : fallback;
        }
      } else {
        result = await scope.run(() => loader(widget.serviceId));
      }
      if (forceRefresh || interactive || result.source != 'cache') {
        _coordinator.recordSuccess(
          widget.serviceId,
          at: parseCampusInstant(result.generatedAt),
        );
      }
      final account = _resolveAccountScope();
      if (account != null && !_isLegacyCloudServerGlance(result)) {
        unawaited(
          ServiceGlanceCacheStore.instance.write(
            account: account,
            serviceId: widget.serviceId,
            data: result,
          ),
        );
      }
      if (mounted && generation == _generation) {
        setState(() {
          _value = result;
          _nextRefresh = DateTime.now().add(widget.refreshInterval);
        });
        if (!forceRefresh &&
            !interactive &&
            result.source == 'cache' &&
            widget.refresh != null &&
            !_liveRefreshAttempted) {
          final observedAt = parseCampusInstant(result.generatedAt);
          if (_isValueStale(result, observedAt) ||
              _coordinator.shouldAutoRefresh(
                widget.serviceId,
                observedAt: observedAt,
              )) {
            scheduleStagedRefresh = true;
          } else {
            _liveRefreshAttempted = true;
          }
        }
      }
    } on RuntimeOperationCancelled catch (error) {
      cancelled = error.mayResumeWhenVisible;
      if (mounted && generation == _generation) {
        setState(() {
          _needsLoad = cancelled;
          _pendingForceRefresh = cancelled && forceRefresh;
          _failed = !cancelled;
        });
      }
    } on Object catch (error) {
      _coordinator.recordFailure(widget.serviceId);
      if (mounted && generation == _generation) {
        setState(() {
          _failed = true;
          _errorMessage = runtimeErrorMessage(error);
        });
      }
    } finally {
      scope.dispose();
      if (identical(_readScope, scope)) _readScope = null;
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
        if (scheduleStagedRefresh) {
          _scheduleStagedLiveRefresh(generation);
        } else if (!cancelled ||
            (_visible && _visibilityEpoch != visibilityEpoch)) {
          // Cancellation alone is not a retry trigger. A later visibility
          // transition can safely resubmit because nothing was dispatched.
          _prepare();
        }
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    _stagedRefreshTimer?.cancel();
    _stagedRefreshTimer = null;
    _readScope?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _compactStatusText(
    ServiceGlanceData? value,
    DateTime? date, {
    required bool isStale,
  }) {
    final clock = date == null
        ? ''
        : DateFormat('HH:mm').format(campusWallTime(date));
    if (_loading) {
      return isStale ? '过期同步' : '同步中';
    }
    if (_failed) {
      return clock.isNotEmpty ? '过期 $clock' : '更新失败';
    }
    if (value == null) return '';
    if (isStale) {
      return clock.isNotEmpty ? '过期 $clock' : '已过期';
    }
    final shortSource = switch (value.source) {
      'live' => '在线',
      'cache' => '缓存',
      _ => '',
    };
    if (shortSource.isNotEmpty && clock.isNotEmpty) {
      return '$shortSource $clock';
    }
    if (shortSource.isNotEmpty) return shortSource;
    return clock;
  }

  Widget? _buildRefreshButton(BuildContext context, ServiceGlanceData? value) {
    if (!widget.enabled || (value == null && !_loading && !_failed)) {
      return null;
    }
    final scheme = Theme.of(context).colorScheme;
    return ThudoCardHeaderIconButton(
      dimension: 26,
      tooltip: _failed && value == null ? '重试' : '刷新概况',
      loading: _loading,
      loadingLabel: '正在刷新概况',
      onPressed: !_visible || _loading
          ? null
          : () => _load(interactive: true, forceRefresh: true),
      icon: Icon(
        Icons.refresh_rounded,
        size: 15,
        color: scheme.onSurfaceVariant,
      ),
    );
  }

  Widget? _buildHeaderStatusPill({
    required BuildContext context,
    required ServiceGlanceData? value,
    required DateTime? date,
    required bool isStale,
    required Color accent,
    required String metadata,
  }) {
    final statusText = _compactStatusText(value, date, isStale: isStale);
    if (statusText.isEmpty) return null;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final showRedAlert = _failed || isStale;
    final dotColor = showRedAlert
        ? tokens.danger
        : _loading
        ? accent
        : value?.source == 'live'
        ? tokens.success
        : scheme.onSurfaceVariant.withValues(alpha: 0.6);
    final textColor = showRedAlert
        ? tokens.danger
        : _loading
        ? accent
        : scheme.onSurfaceVariant;
    final tooltipMessage = metadata.isNotEmpty
        ? metadata
        : (_failed && value == null ? (_errorMessage ?? '概况读取失败') : statusText);

    return Tooltip(
      message: tooltipMessage,
      triggerMode: TooltipTriggerMode.tap,
      waitDuration: const Duration(milliseconds: 300),
      child: ThudoCardHeaderStatusPill(
        label: statusText,
        dotColor: dotColor,
        textColor: textColor,
        isStale: showRedAlert,
        pulsing: _loading,
      ),
    );
  }

  void _syncCardWarning(ServiceCardHeaderContext? header, bool isWarning) {
    final notifier = header?.warningNotifier;
    if (notifier == null || notifier.value == isWarning) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && notifier.value != isWarning) {
        notifier.value = isWarning;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cardHeader = ServiceCardHeaderContext.maybeOf(context);
    final value = _value == null
        ? null
        : (widget.serviceId == 'usereg'
              ? normalizeUseregGlanceData(_value!)
              : _value!);
    final date = value == null ? null : parseCampusInstant(value.generatedAt);
    final accent = widget.accent ?? cardHeader?.accent ?? scheme.primary;
    final sourceLabel = switch (value?.source) {
      null => null,
      'cache' => '本地缓存',
      'live' => '在线数据',
      _ => '来源待确认',
    };
    final statusLabel = switch (value?.status) {
      'stale' => ' · 可能已变化',
      'partial' => ' · 部分数据',
      _ => '',
    };
    final provenance = value == null || sourceLabel == null
        ? null
        : '$sourceLabel$statusLabel';
    final metadata = [
      ?provenance,
      if (date != null)
        '${DateFormat('M/d HH:mm').format(campusWallTime(date))} 更新',
      if (_failed) '更新失败${value == null ? '' : '，当前显示上次结果'}',
    ].join(' · ');

    final spec = value?.visualSpec;
    final isLowBalance =
        value != null &&
        (value.headline.contains('余额偏低') ||
            value.headline.contains('电费偏低') ||
            value.detail.contains('余额偏低') ||
            value.detail.contains('电费偏低') ||
            (spec is GlanceThresholdBarSpec && spec.isWarning) ||
            (spec is GlanceSparklineSpec && spec.isWarning));

    _syncCardWarning(cardHeader, isLowBalance);

    Widget buildBody() {
      if (value == null && !_failed) {
        if (!widget.enabled && !_loading) {
          return Text(
            widget.disabledMessage,
            key: ValueKey('glance-disabled-${widget.disabledMessage}'),
            style: theme.textTheme.bodySmall,
          );
        }
        return Semantics(
          key: const ValueKey('glance-loading'),
          container: true,
          liveRegion: true,
          label: '正在读取概况',
          child: ThudoGlanceCardSkeleton(compact: cardHeader?.compact ?? false),
        );
      }
      if (_failed && value == null) {
        final errorLabel =
            _errorMessage?.contains('登录') == true ||
                _errorMessage?.contains('会话') == true
            ? '登录后查看'
            : widget.serviceId == 'tunet'
            ? '无法确认本机网络'
            : '概况读取失败';
        return Text(
          errorLabel,
          key: ValueKey('glance-error-$errorLabel'),
          style: theme.textTheme.bodySmall,
        );
      }

      final detailText =
          widget.serviceId == 'thos' && value!.detail.trim() == '办事大厅'
          ? '网上服务大厅'
          : value!.detail.trim();

      return _GlanceVisualBody(
        key: const ValueKey('glance-data'),
        serviceId: widget.serviceId,
        headline: value.headline,
        detail: detailText,
        visualSpec: spec,
        isWarning: isLowBalance,
        accent: accent,
      );
    }

    final animatedBody = ThudoAnimatedSwitcher(
      duration: ThudoMotion.normal,
      alignment: Alignment.topLeft,
      child: buildBody(),
    );

    final isStale = _isValueStale(value, date);
    final enrichedMetadata = isStale && !metadata.contains('过期') && !metadata.contains('变化')
        ? [if (metadata.isNotEmpty) metadata, '缓存已过期，等待刷新'].join(' · ')
        : metadata;
    final refreshButton = _buildRefreshButton(context, value);
    final statusPill = _buildHeaderStatusPill(
      context: context,
      value: value,
      date: date,
      isStale: isStale,
      accent: accent,
      metadata: enrichedMetadata,
    );
    final headerTools = (statusPill != null || refreshButton != null)
        ? ThudoCardHeaderTools(
            status: statusPill,
            refresh: refreshButton,
          )
        : null;

    if (cardHeader != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final maxToolsWidth = constraints.hasBoundedWidth
                  ? (constraints.maxWidth - 42).clamp(0.0, double.infinity)
                  : double.infinity;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: cardHeader.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      cardHeader.icon,
                      color: cardHeader.accent,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cardHeader.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: cardHeader.compact
                          ? theme.textTheme.titleSmall
                          : theme.textTheme.titleMedium,
                    ),
                  ),
                  if (headerTools != null) ...[
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxToolsWidth),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: headerTools,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          animatedBody,
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (headerTools != null) ...[
            Align(alignment: Alignment.centerRight, child: headerTools),
            const SizedBox(height: 6),
          ],
          animatedBody,
        ],
      ),
    );
  }
}

class _GlanceVisualBody extends StatelessWidget {
  const _GlanceVisualBody({
    super.key,
    required this.serviceId,
    required this.headline,
    required this.detail,
    required this.visualSpec,
    required this.isWarning,
    required this.accent,
  });

  final String serviceId;
  final String headline;
  final String detail;
  final GlanceVisualSpec? visualSpec;
  final bool isWarning;
  final Color accent;

  TextStyle _headlineStyle(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isBalanceService = const {
      'campus_card',
      'electricity',
    }.contains(serviceId);
    final isMetricCountService = const {
      'laundry',
      'library',
      'extra_library_traffic',
      'extra_cloud',
      'classroom',
      'learn',
      'thos',
      'tunet',
      'usereg',
      'registrar',
    }.contains(serviceId);
    if (isBalanceService) {
      return (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        height: 1.18,
        color: isWarning ? scheme.error : null,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
    }
    if (isMetricCountService) {
      return (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
        fontSize: 16.5,
        fontWeight: FontWeight.w700,
        height: 1.22,
        color: isWarning ? scheme.error : null,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
    }
    return (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w700,
      height: 1.25,
      color: isWarning ? scheme.error : null,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  Widget _buildHeadlineRow(BuildContext context, {Widget? trailing}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            headline,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _headlineStyle(context),
          ),
        ),
        if (isWarning) ...[
          const SizedBox(width: 6),
          const ThudoStatusPill(
            label: '预警',
            tone: ThudoStatusTone.danger,
            compact: true,
          ),
        ] else if (trailing != null) ...[
          const SizedBox(width: 6),
          trailing,
        ],
      ],
    );
  }

  Widget _buildDetailText(BuildContext context, {int maxLines = 2}) {
    if (detail.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Text(
      detail,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: isWarning
            ? scheme.error.withValues(alpha: 0.85)
            : scheme.onSurfaceVariant,
      ),
    );
  }

  Color _toneColor(BuildContext context, String? tone) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return switch (tone) {
      'success' => tokens.success,
      'warning' => tokens.warning,
      'danger' => tokens.danger,
      'info' => tokens.info,
      'primary' => scheme.primary,
      'neutral' => scheme.onSurfaceVariant,
      _ => accent,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);

    switch (visualSpec) {
      case final GlanceSparklineSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(context),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: ThudoMiniSparkline(
                values: spec.points,
                lineColor: spec.isWarning ? scheme.error : accent,
                width: double.infinity,
                height: 28,
                thresholdValue: spec.warningThreshold,
                thresholdColor: scheme.error.withValues(alpha: 0.55),
              ),
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 4),
              _buildDetailText(context, maxLines: 1),
            ],
          ],
        );

      case final GlanceThresholdBarSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(context),
            const SizedBox(height: 7),
            _GlanceThresholdGauge(spec: spec, accent: accent),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 5),
              _buildDetailText(context, maxLines: 1),
            ],
          ],
        );

      case final GlanceDonutSpec spec:
        final ringColor = _toneColor(context, spec.tone);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ThudoProgressRing(
              value: spec.ratio,
              size: 46,
              strokeWidth: 4.5,
              activeColor: ringColor,
              centerText: spec.centerLabel,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _headlineStyle(context),
                  ),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    _buildDetailText(context, maxLines: 2),
                  ],
                ],
              ),
            ),
          ],
        );

      case final GlanceMultiBarSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(
              context,
              trailing: spec.badgeText != null && spec.badgeText!.isNotEmpty
                  ? ThudoStatusPill(
                      label: spec.badgeText!,
                      tone: ThudoStatusTone.info,
                      compact: true,
                    )
                  : null,
            ),
            const SizedBox(height: 7),
            for (var i = 0; i < spec.items.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              _GlanceMultiBarRow(item: spec.items[i], accent: accent),
            ],
          ],
        );

      case final GlanceDotMatrixSpec spec:
        final colors = spec.states
            .map(
              (s) => switch (s) {
                'idle' => tokens.success,
                'working' => tokens.warning,
                'error' => tokens.danger,
                _ => scheme.outlineVariant,
              },
            )
            .toList(growable: false);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(
              context,
              trailing: spec.legendText != null && spec.legendText!.isNotEmpty
                  ? ThudoStatusPill(
                      label: spec.legendText!,
                      tone: ThudoStatusTone.neutral,
                      compact: true,
                    )
                  : null,
            ),
            const SizedBox(height: 7),
            ThudoDotMatrix(
              dotColors: colors,
              dotSize: 7.5,
              spacing: 3.5,
              maxPerRow: 12,
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 5),
              _buildDetailText(context, maxLines: 1),
            ],
          ],
        );

      case final GlanceArcGaugeSpec spec:
        final ratio = spec.maxValue > 0
            ? (spec.value / spec.maxValue).clamp(0.0, 1.0)
            : 0.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 54,
              height: 36,
              child: ClipRect(
                child: OverflowBox(
                  maxHeight: 54,
                  alignment: Alignment.topCenter,
                  child: ThudoArcGauge(
                    value: ratio,
                    size: 54,
                    strokeWidth: 5,
                    startAngle: math.pi,
                    sweepAngle: math.pi,
                    activeColor: accent,
                    center: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        spec.centerText,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _headlineStyle(context),
                  ),
                  const SizedBox(height: 3),
                  if (spec.chipText != null && spec.chipText!.isNotEmpty)
                    ThudoStatusPill(
                      label: spec.chipText!,
                      tone: spec.chipWarning
                          ? ThudoStatusTone.warning
                          : ThudoStatusTone.info,
                      compact: true,
                    )
                  else
                    _buildDetailText(context, maxLines: 1),
                ],
              ),
            ),
          ],
        );

      case final GlanceCourseDotsSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(context),
            const SizedBox(height: 7),
            Row(
              children: [
                for (var i = 0; i < spec.courseKeys.length; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Container(
                    width: 8.5,
                    height: 8.5,
                    decoration: BoxDecoration(
                      color: courseAccentColor(
                        title: spec.courseKeys[i],
                        brightness: theme.brightness,
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
                if (spec.extraCount > 0) ...[
                  const SizedBox(width: 5),
                  Text(
                    '+${spec.extraCount}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 5),
              _buildDetailText(context, maxLines: 1),
            ],
          ],
        );

      case final GlancePulseSpec spec:
        final pulseColor = spec.online ? tokens.success : scheme.error;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ThudoPulseDot(
                  color: pulseColor,
                  size: 8,
                  animate: spec.online,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _headlineStyle(context),
                  ),
                ),
                const SizedBox(width: 6),
                ThudoStatusPill(
                  label: spec.statusLabel,
                  tone: spec.online
                      ? ThudoStatusTone.success
                      : ThudoStatusTone.danger,
                  compact: true,
                ),
              ],
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 5),
              _buildDetailText(context, maxLines: 2),
            ],
          ],
        );

      case final GlanceEventBadgeSpec spec:
        final isCleared = spec.chipLabel == '全部已清';
        final isThosWarn = serviceId == 'thos' && !isCleared && !spec.highlight;
        final badgeAccent = isCleared
            ? tokens.success
            : spec.highlight
            ? (serviceId == 'thos' ? tokens.danger : accent)
            : isThosWarn
            ? tokens.warning
            : accent;
        final chipTone = isCleared
            ? ThudoStatusTone.success
            : spec.highlight
            ? (serviceId == 'thos'
                  ? ThudoStatusTone.danger
                  : ThudoStatusTone.primary)
            : isThosWarn
            ? ThudoStatusTone.warning
            : ThudoStatusTone.neutral;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ThudoTearOffDateBadge(
              topLabel: spec.topLabel,
              dayText: spec.mainLabel,
              accentColor: badgeAccent,
              width: 46,
              compact: true,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _headlineStyle(context),
                  ),
                  if (spec.chipLabel != null && spec.chipLabel!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    ThudoStatusPill(
                      label: spec.chipLabel!,
                      tone: chipTone,
                      compact: true,
                    ),
                  ] else if (detail.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    _buildDetailText(context, maxLines: 1),
                  ],
                ],
              ),
            ),
          ],
        );

      case final GlanceChipsSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(
              context,
              trailing: spec.headerChip != null && spec.headerChip!.isNotEmpty
                  ? ThudoStatusPill(
                      label: spec.headerChip!,
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    )
                  : null,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 5,
              runSpacing: 4,
              children: [
                for (final chip in spec.chips)
                  ThudoStatusPill(
                    label: chip,
                    tone: ThudoStatusTone.neutral,
                    compact: true,
                  ),
              ],
            ),
          ],
        );

      case null:
        final microBar = _resolveGlanceMicroBar(
          serviceId: serviceId,
          headline: headline,
          detail: detail,
          isLowBalance: isWarning,
          accent: accent,
          scheme: scheme,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(context),
            if (microBar != null) ...[
              const SizedBox(height: 6),
              _GlanceMicroBar(
                ratio: microBar.ratio,
                color: microBar.color,
                trackColor: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.75,
                ),
              ),
            ],
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 4),
              _buildDetailText(context),
            ],
          ],
        );
    }
  }
}

class _GlanceThresholdGauge extends StatelessWidget {
  const _GlanceThresholdGauge({required this.spec, required this.accent});

  final GlanceThresholdBarSpec spec;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final maxVal = spec.maxValue <= 0 ? 100.0 : spec.maxValue;
    final ratio = (spec.value / maxVal).clamp(0.04, 1.0);
    final tickRatio = (spec.warningThreshold / maxVal).clamp(0.05, 0.95);
    final Color fillColor;
    if (spec.isWarning || spec.value < spec.warningThreshold) {
      fillColor = tokens.danger;
    } else if (spec.cautionThreshold != null &&
        spec.value < spec.cautionThreshold!) {
      fillColor = tokens.warning;
    } else {
      fillColor = tokens.success;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 120.0;
        final tickX = (w * tickRatio).clamp(2.0, w - 2.0);
        return SizedBox(
          height: 8,
          width: double.infinity,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 5,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: scheme.surfaceContainerHighest.withValues(
                          alpha: 0.85,
                        ),
                      ),
                      AnimatedFractionallySizedBox(
                        duration: ThudoMotion.durationOf(
                          context,
                          ThudoMotion.slow,
                        ),
                        curve: ThudoMotion.standard,
                        alignment: Alignment.centerLeft,
                        widthFactor: ratio,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: fillColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: tickX - 0.75,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 1.5,
                  decoration: BoxDecoration(
                    color: scheme.error.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GlanceMultiBarRow extends StatelessWidget {
  const _GlanceMultiBarRow({required this.item, required this.accent});

  final GlanceBarItem item;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final trimmedValue = item.valueLabel.trim();
    final hasMetric =
        item.ratio >= 0 &&
        trimmedValue.isNotEmpty &&
        trimmedValue != '—' &&
        trimmedValue != '-';
    if (!hasMetric) {
      return Row(
        children: [
          Expanded(
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '暂无实时余座',
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
            ),
          ),
        ],
      );
    }
    final barColor = item.ratio <= 0.1
        ? tokens.danger
        : item.ratio < 0.3
        ? tokens.warning
        : accent;
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 4,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.85,
                    ),
                  ),
                  if (item.ratio > 0)
                    AnimatedFractionallySizedBox(
                      duration: ThudoMotion.durationOf(
                        context,
                        ThudoMotion.slow,
                      ),
                      curve: ThudoMotion.standard,
                      alignment: Alignment.centerLeft,
                      widthFactor: item.ratio.clamp(0.05, 1.0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: barColor,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          item.valueLabel,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

({double ratio, Color color})? _resolveGlanceMicroBar({
  required String serviceId,
  required String headline,
  required String detail,
  required bool isLowBalance,
  required Color accent,
  required ColorScheme scheme,
}) {
  final combined = '$headline $detail';
  final fractionMatch = RegExp(r'(\d+)\s*/\s*(\d+)').firstMatch(combined);
  if (fractionMatch != null) {
    final numerator = double.tryParse(fractionMatch.group(1) ?? '');
    final denominator = double.tryParse(fractionMatch.group(2) ?? '');
    if (numerator != null && denominator != null && denominator > 0) {
      final ratio = (numerator / denominator).clamp(0.0, 1.0);
      final color = ratio <= 0.01
          ? scheme.error
          : (ratio < 0.25 ? scheme.tertiary : accent);
      return (ratio: ratio.clamp(0.06, 1.0), color: color);
    }
  }
  switch (serviceId) {
    case 'campus_card':
    case 'electricity':
      if (isLowBalance) {
        return (ratio: 0.16, color: scheme.error);
      }
      final numMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(headline);
      final value = numMatch == null ? null : double.tryParse(numMatch.group(1)!);
      if (value != null) {
        const baseline = 100.0;
        final ratio = (value / baseline).clamp(0.12, 1.0);
        final color = value < 20 ? scheme.error : accent;
        return (ratio: ratio, color: color);
      }
      return null;
    case 'laundry':
    case 'library':
    case 'extra_library_traffic':
    case 'classroom':
      final numMatch = RegExp(r'(\d+)').firstMatch(headline);
      final count = numMatch == null ? null : int.tryParse(numMatch.group(1)!);
      if (count == null) return null;
      if (count == 0) {
        return (ratio: 0.08, color: scheme.error);
      }
      final ratio = (count / (serviceId == 'laundry' ? 8.0 : 30.0)).clamp(
        0.18,
        1.0,
      );
      return (ratio: ratio, color: accent);
    case 'tunet':
      final offline =
          headline.contains('未连接') ||
          headline.contains('离线') ||
          headline.contains('断开');
      return (
        ratio: offline ? 0.18 : 1.0,
        color: offline ? scheme.error : accent,
      );
    case 'thos':
      final numMatch = RegExp(r'(\d+)').firstMatch(headline);
      final count = numMatch == null ? null : int.tryParse(numMatch.group(1)!);
      if (count == null) return null;
      return (
        ratio: count == 0 ? 1.0 : (count / 5.0).clamp(0.25, 1.0),
        color: count > 0 ? scheme.tertiary : accent,
      );
    default:
      return null;
  }
}

class _GlanceMicroBar extends StatelessWidget {
  const _GlanceMicroBar({
    required this.ratio,
    required this.color,
    required this.trackColor,
  });

  final double ratio;
  final Color color;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 3.5,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: trackColor),
            AnimatedFractionallySizedBox(
              duration: ThudoMotion.durationOf(context, ThudoMotion.slow),
              curve: ThudoMotion.standard,
              alignment: Alignment.centerLeft,
              widthFactor: ratio.clamp(0.05, 1.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clear action chip shown on the laundry card when no dormitory/laundry
/// building has been configured yet.
class LaundryBindLocationChip extends StatelessWidget {
  const LaundryBindLocationChip({
    super.key,
    this.message,
    this.accent,
  });

  final String? message;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (message != null && message!.trim().isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          message!,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final chipAccent = accent ?? scheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          key: const ValueKey('laundry-bind-location-chip'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: chipAccent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: chipAccent.withValues(alpha: 0.34)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_on_outlined, size: 14, color: chipAccent),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  '去绑定宿舍楼 →',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: chipAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
