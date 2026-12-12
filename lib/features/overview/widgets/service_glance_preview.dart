import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:thudo/core/refresh_policy.dart';
import '../../../data/campus_clock.dart';
import '../../../data/experience_preferences.dart';
import '../../../data/runtime_lifecycle.dart';
import '../../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../../services/service_models.dart';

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

class ServiceGlancePreview extends StatefulWidget {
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

  void _triggerPeek() {
    final peek = widget.peek;
    if (_peekAttempted || peek == null || _value != null) return;
    _peekAttempted = true;
    final generation = _generation;
    unawaited(_runPeek(peek, generation));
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

  Future<void> _runPeek(
    Future<ServiceGlanceData?> Function(String) peek,
    int generation,
  ) async {
    try {
      final cached = await peek(widget.serviceId);
      if (!mounted || generation != _generation || cached == null) return;
      if (_value == null) {
        final observedAt = parseCampusInstant(cached.generatedAt);
        final shouldRefresh = _coordinator.shouldAutoRefresh(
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
      if (_coordinator.shouldAutoRefresh(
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
    if (!_visible || _loading || _scheduled || _failed) return;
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
    setState(() {
      _loading = true;
      _failed = false;
      _needsLoad = false;
    });
    final loader = (forceRefresh || interactive)
        ? (widget.refresh ?? widget.load)
        : widget.load;
    try {
      final result = await scope.run(() => loader(widget.serviceId));
      if (forceRefresh || interactive || result.source != 'cache') {
        _coordinator.recordSuccess(
          widget.serviceId,
          at: parseCampusInstant(result.generatedAt),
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
          if (_coordinator.shouldAutoRefresh(
            widget.serviceId,
            observedAt: observedAt,
          )) {
            _scheduleStagedLiveRefresh(generation);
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
        // Cancellation alone is not a retry trigger. A later visibility
        // transition can safely resubmit because nothing was dispatched.
        if (!cancelled || (_visible && _visibilityEpoch != visibilityEpoch)) {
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

  String _inlineStatusText(ServiceGlanceData value, DateTime? date) {
    if (_loading) return '同步中…';
    if (_failed) return '更新失败';
    final shortSource = switch (value.source) {
      'live' => '在线',
      'cache' => '缓存',
      _ => '',
    };
    final clock = date == null
        ? ''
        : DateFormat('HH:mm').format(campusWallTime(date));
    if (shortSource.isNotEmpty && clock.isNotEmpty) {
      return '$shortSource · $clock';
    }
    if (shortSource.isNotEmpty) return shortSource;
    return clock;
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final date = value == null ? null : parseCampusInstant(value.generatedAt);
    final scheme = Theme.of(context).colorScheme;
    final accent = widget.accent ?? scheme.primary;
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
    if (value == null && !_loading && !_failed) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          widget.enabled ? '正在读取概况…' : widget.disabledMessage,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    final isLowBalance =
        value != null &&
        (value.headline.contains('余额偏低') ||
            value.headline.contains('电费偏低') ||
            value.detail.contains('余额偏低') ||
            value.detail.contains('电费偏低'));
    final inlineStatus = value == null ? '' : _inlineStatusText(value, date);
    final inlineStatusColor = _failed
        ? scheme.error.withValues(alpha: 0.85)
        : _loading
        ? accent
        : value?.source == 'live'
        ? scheme.onSurfaceVariant
        : scheme.onSurfaceVariant.withValues(alpha: 0.78);
    final inlineDotColor = _failed
        ? scheme.error
        : _loading
        ? accent
        : value?.source == 'live'
        ? accent
        : scheme.onSurfaceVariant.withValues(alpha: 0.45);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (value != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    value.headline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: isLowBalance ? scheme.error : null,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (metadata.isNotEmpty)
                  Tooltip(
                    message: metadata,
                    triggerMode: TooltipTriggerMode.tap,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        _failed || value.status == 'partial'
                            ? Icons.error_outline
                            : value.source == 'cache'
                            ? Icons.history
                            : Icons.info_outline,
                        size: 14,
                        color: _failed
                            ? scheme.error
                            : isLowBalance
                            ? scheme.error
                            : accent,
                      ),
                    ),
                  ),
                // A per-card refresh for a summary that is already on screen.
                // It bypasses cache via [widget.refresh] when available while
                // staying inside the runtime's bounded dispatch.
                if (widget.enabled)
                  IconButton(
                    tooltip: '刷新概况',
                    onPressed: !_visible || _loading
                        ? null
                        : () => _load(interactive: true, forceRefresh: true),
                    icon: _loading
                        ? const SizedBox.square(
                            dimension: 13,
                            child: CircularProgressIndicator(strokeWidth: 1.6),
                          )
                        : const Icon(Icons.refresh_rounded, size: 15),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 26,
                      height: 26,
                    ),
                  ),
              ],
            ),
            if (value.detail.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                value.detail,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: isLowBalance
                      ? scheme.error.withValues(alpha: 0.85)
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (inlineStatus.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: inlineDotColor,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      inlineStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        height: 1.2,
                        color: inlineStatusColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
          if (_loading && value == null)
            const Row(
              children: [
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
                SizedBox(width: 8),
                Text('读取中…'),
              ],
            ),
          if (_failed && value == null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _errorMessage?.contains('登录') == true ||
                            _errorMessage?.contains('会话') == true
                        ? '登录后查看'
                        : widget.serviceId == 'tunet'
                        ? '无法确认本机网络'
                        : '概况读取失败',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                Tooltip(
                  message: _errorMessage ?? '概况读取失败',
                  child: IconButton(
                    tooltip: '重试',
                    onPressed: !_visible || _loading
                        ? null
                        : () => _load(interactive: true, forceRefresh: true),
                    icon: const Icon(Icons.refresh, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
