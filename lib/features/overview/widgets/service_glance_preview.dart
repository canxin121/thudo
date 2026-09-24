import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/thyou_activity_indicator.dart';
import '../../../data/campus_clock.dart';
import '../../../data/experience_preferences.dart';
import '../../../data/runtime_lifecycle.dart';

class ServiceGlancePreview extends StatefulWidget {
  const ServiceGlancePreview({
    super.key,
    required this.serviceId,
    required this.load,
    required this.enabled,
    this.autoRefresh = true,
    this.refreshKey,
    this.refreshInterval = const Duration(minutes: 15),
  });
  final String serviceId;
  final Future<ServiceGlanceData> Function(String) load;
  final bool enabled;
  final bool autoRefresh;
  final Object? refreshKey;
  final Duration refreshInterval;
  @override
  State<ServiceGlancePreview> createState() => _ServiceGlancePreviewState();
}

class _ServiceGlancePreviewState extends State<ServiceGlancePreview>
    with WidgetsBindingObserver {
  ServiceGlanceData? _value;
  bool _loading = false;
  bool _failed = false;
  bool _needsLoad = true;
  bool _scheduled = false;
  bool _foreground = true;
  bool _tickerEnabled = false;
  bool _routeCurrent = false;
  bool _wasVisible = false;
  int _visibilityEpoch = 0;
  int _generation = 0;
  DateTime? _nextRefresh;
  Timer? _timer;
  RuntimeReadScope? _readScope;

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
      _value = null;
      _loading = false;
      _failed = false;
      _needsLoad = true;
      _nextRefresh = null;
    } else if (oldWidget.refreshKey != widget.refreshKey &&
        !_failed &&
        _value != null) {
      // A new completed overview refresh asks for one independent, cache-aware
      // summary read. Ordinary widget rebuilds do not cause another request.
      _needsLoad = true;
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

  void _visibilityChanged() {
    final visible = _visible;
    if (visible && !_wasVisible) _visibilityEpoch++;
    _wasVisible = visible;
    if (!visible) {
      _timer?.cancel();
      _readScope?.dispose(); // Only queued reads with no other consumer.
      return;
    }
    if (widget.autoRefresh &&
        !_failed &&
        _nextRefresh != null &&
        !DateTime.now().isBefore(_nextRefresh!)) {
      _needsLoad = true;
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
      unawaited(_load());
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
      _prepare();
    });
  }

  Future<void> _load({bool interactive = false}) async {
    if (!_visible || _loading) return;
    final generation = _generation;
    final visibilityEpoch = _visibilityEpoch;
    final scope = RuntimeReadScope(
      priority: interactive ? RuntimeOperationPriority.foreground : null,
    );
    _readScope = scope;
    _timer?.cancel();
    var cancelled = false;
    setState(() {
      _loading = true;
      _failed = false;
      _needsLoad = false;
    });
    try {
      final result = await scope.run(() => widget.load(widget.serviceId));
      if (mounted && generation == _generation) {
        setState(() {
          _value = result;
          _nextRefresh = DateTime.now().add(widget.refreshInterval);
        });
      }
    } on RuntimeOperationCancelled catch (error) {
      cancelled = error.mayResumeWhenVisible;
      if (mounted && generation == _generation) {
        setState(() {
          _needsLoad = cancelled;
          _failed = !cancelled;
        });
      }
    } on Object {
      if (mounted && generation == _generation) setState(() => _failed = true);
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
    _readScope?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final date = value == null ? null : DateTime.tryParse(value.generatedAt);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (value != null) ...[
            Text(value.headline, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(value.detail, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(
              '${value.source == 'cache' ? '缓存' : '在线'}'
              '${value.status == 'stale' ? ' · 可能已变化' : ''}'
              '${date == null ? '' : ' · ${DateFormat('M/d HH:mm').format(campusWallTime(date))} 北京时间'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (_loading || (value == null && !_failed && widget.enabled))
            const ThyouActivityIndicator(label: '正在读取服务摘要'),
          if (_failed)
            Row(
              children: [
                Expanded(
                  child: Text(value == null ? '摘要暂不可用' : '更新未完成，保留上次结果'),
                ),
                TextButton(
                  onPressed: !_visible || _loading
                      ? null
                      : () => _load(interactive: true),
                  child: const Text('重试'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
