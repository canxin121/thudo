import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart'
    show
        ThudoActivityIndicator,
        ThudoCardHeaderIconButton,
        ThudoCardHeaderInfoIcon,
        ThudoCardHeaderStatusPill,
        ThudoCardHeaderTools;
import 'package:intl/intl.dart';
import 'package:thudo/core/refresh_policy.dart';
import '../../../data/campus_clock.dart';
import '../../../data/experience_preferences.dart';
import '../../../data/runtime_lifecycle.dart';
import '../../../state/campus_auth_controller.dart' show runtimeErrorMessage;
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

  String _compactStatusText(
    ServiceGlanceData? value,
    DateTime? date, {
    required bool compactClockOnly,
  }) {
    if (_loading) return '同步中';
    if (_failed) return compactClockOnly ? '失败' : '更新失败';
    if (value == null) return '';
    final clock = date == null
        ? ''
        : DateFormat('HH:mm').format(campusWallTime(date));
    if (compactClockOnly) {
      return clock.isNotEmpty
          ? clock
          : switch (value.source) {
              'live' => '在线',
              'cache' => '缓存',
              _ => '',
            };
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

  Widget _buildHeaderTools({
    required BuildContext context,
    required ServiceGlanceData? value,
    required DateTime? date,
    required Color accent,
    required bool isLowBalance,
    required String metadata,
    required double maxWidth,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final veryNarrow = maxWidth < 165;
    final compactClockOnly = maxWidth < 225;
    final statusText = veryNarrow
        ? ''
        : _compactStatusText(value, date, compactClockOnly: compactClockOnly);
    final statusTextColor = _failed
        ? scheme.error.withValues(alpha: 0.9)
        : _loading
        ? accent
        : value?.source == 'live'
        ? scheme.onSurfaceVariant
        : scheme.onSurfaceVariant.withValues(alpha: 0.8);
    final statusDotColor = _failed
        ? scheme.error
        : _loading
        ? accent
        : value?.source == 'live'
        ? accent
        : scheme.onSurfaceVariant.withValues(alpha: 0.5);
    final iconDimension = veryNarrow ? 24.0 : 26.0;

    final infoTooltip = metadata.isNotEmpty
        ? metadata
        : (_failed && value == null ? (_errorMessage ?? '概况读取失败') : '');

    final infoWidget = infoTooltip.isEmpty
        ? null
        : ThudoCardHeaderInfoIcon(
            dimension: iconDimension,
            message: infoTooltip,
            icon: Icon(
              _failed || value?.status == 'partial'
                  ? Icons.error_outline
                  : value?.source == 'cache'
                  ? Icons.history
                  : Icons.info_outline,
              size: 14.5,
              color: _failed
                  ? scheme.error
                  : isLowBalance
                  ? scheme.error
                  : accent,
            ),
          );

    final refreshWidget = widget.enabled && (value != null || _loading || _failed)
        ? ThudoCardHeaderIconButton(
            dimension: iconDimension,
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
          )
        : null;

    final statusWidget = statusText.isEmpty
        ? null
        : ThudoCardHeaderStatusPill(
            label: statusText,
            dotColor: statusDotColor,
            textColor: statusTextColor,
          );

    return ThudoCardHeaderTools(
      status: statusWidget,
      info: infoWidget,
      refresh: refreshWidget,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cardHeader = ServiceCardHeaderContext.maybeOf(context);
    final value = _value;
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
    final isLowBalance =
        value != null &&
        (value.headline.contains('余额偏低') ||
            value.headline.contains('电费偏低') ||
            value.detail.contains('余额偏低') ||
            value.detail.contains('电费偏低'));

    Widget buildBody() {
      if (value == null && !_loading && !_failed) {
        return Text(
          widget.enabled ? '正在读取概况…' : widget.disabledMessage,
          style: theme.textTheme.bodySmall,
        );
      }
      if (_loading && value == null) {
        return const Row(
          children: [
            ThudoActivityIndicator(size: 14, label: '正在读取概况'),
            SizedBox(width: 8),
            Text('读取中…'),
          ],
        );
      }
      if (_failed && value == null) {
        return Text(
          _errorMessage?.contains('登录') == true ||
                  _errorMessage?.contains('会话') == true
              ? '登录后查看'
              : widget.serviceId == 'tunet'
              ? '无法确认本机网络'
              : '概况读取失败',
          style: theme.textTheme.bodySmall,
        );
      }
      final isBalanceService = const {
        'campus_card',
        'electricity',
        'usereg',
      }.contains(widget.serviceId);
      final isMetricCountService = const {
        'laundry',
        'library',
        'extra_library_traffic',
        'classroom',
        'learn',
        'thos',
        'tunet',
        'registrar',
      }.contains(widget.serviceId);
      final microBar = _resolveGlanceMicroBar(
        serviceId: widget.serviceId,
        headline: value!.headline,
        detail: value.detail,
        isLowBalance: isLowBalance,
        accent: accent,
        scheme: scheme,
      );
      final headlineStyle = isBalanceService
          ? theme.textTheme.titleLarge?.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              height: 1.18,
              color: isLowBalance ? scheme.error : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            )
          : isMetricCountService
          ? theme.textTheme.titleMedium?.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              height: 1.22,
              color: isLowBalance ? scheme.error : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            )
          : theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: isLowBalance ? scheme.error : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  value.headline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: headlineStyle,
                ),
              ),
              if (isLowBalance) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.error.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: scheme.error.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '预警',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.error,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ],
          ),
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
          if (value.detail.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              widget.serviceId == 'thos' && value.detail.trim() == '办事大厅'
                  ? '网上服务大厅'
                  : value.detail,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isLowBalance
                    ? scheme.error.withValues(alpha: 0.85)
                    : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    }

    if (cardHeader != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final tools = _buildHeaderTools(
            context: context,
            value: value,
            date: date,
            accent: accent,
            isLowBalance: isLowBalance,
            metadata: metadata,
            maxWidth: constraints.maxWidth,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          cardHeader.icon,
                          color: cardHeader.accent,
                          size: 19,
                        ),
                        const SizedBox(width: 6),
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
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  tools,
                ],
              ),
              const SizedBox(height: 10),
              buildBody(),
            ],
          );
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final tools = _buildHeaderTools(
          context: context,
          value: value,
          date: date,
          accent: accent,
          isLowBalance: isLowBalance,
          metadata: metadata,
          maxWidth: constraints.maxWidth,
        );
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (value != null || _loading || _failed) ...[
                Align(alignment: Alignment.centerRight, child: tools),
                const SizedBox(height: 4),
              ],
              buildBody(),
            ],
          ),
        );
      },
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
    case 'usereg':
      if (isLowBalance) {
        return (ratio: 0.16, color: scheme.error);
      }
      final numMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(headline);
      final value = numMatch == null ? null : double.tryParse(numMatch.group(1)!);
      if (value != null) {
        final baseline = serviceId == 'usereg' ? 50.0 : 100.0;
        final ratio = (value / baseline).clamp(0.12, 1.0);
        final color = value < (serviceId == 'usereg' ? 10 : 20)
            ? scheme.error
            : accent;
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
            FractionallySizedBox(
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
