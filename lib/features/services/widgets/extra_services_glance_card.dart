import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/thukit_extra_services.dart';

import '../extra_campus_services_page.dart';

/// Live SWR glance card for Extra Campus Services displayed on the Services tab.
///
/// Immediately hydrates from 0ms `ExtraReadPolicy.cacheOnly`, then automatically
/// revalidates in the background via `ExtraReadPolicy.refresh`. Preserves cached
/// metrics during refresh and on error, and provides a compact manual refresh
/// button.
class ExtraServicesGlanceCard extends StatefulWidget {
  const ExtraServicesGlanceCard({
    super.key,
    this.repository = const ThukitExtraServicesRepository(),
    this.onTap,
    this.refreshCoordinator,
  });

  final ThukitExtraServicesRepository repository;
  final VoidCallback? onTap;
  final ServiceRefreshCoordinator? refreshCoordinator;

  @override
  State<ExtraServicesGlanceCard> createState() =>
      _ExtraServicesGlanceCardState();
}

class _ExtraServicesGlanceCardState extends State<ExtraServicesGlanceCard> {
  int? _libraryInCount;
  int? _hallEventCount;
  int? _careerTalkCount;
  int? _busRouteCount;
  DateTime? _lastObservedAt;
  bool _fromCache = true;
  bool _refreshing = false;
  int _generation = 0;

  void _recordObserved(DateTime? observedAt, ExtraReadPolicy policy) {
    if (observedAt != null &&
        (_lastObservedAt == null || observedAt.isAfter(_lastObservedAt!))) {
      _lastObservedAt = observedAt;
    }
    if (policy == ExtraReadPolicy.refresh) {
      _fromCache = false;
    }
  }

  bool get _hasAnyMetric =>
      _libraryInCount != null ||
      _hallEventCount != null ||
      _careerTalkCount != null ||
      _busRouteCount != null;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSwr());
  }

  @override
  void didUpdateWidget(covariant ExtraServicesGlanceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      unawaited(_loadSwr());
    }
  }

  String _todayYyyymmdd() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  static const _metricKeys = <String>[
    'library_traffic',
    'hall',
    'career',
    'campus_bus',
  ];

  ServiceRefreshCoordinator get _coordinator =>
      widget.refreshCoordinator ?? ServiceRefreshCoordinator.instance;

  Future<void> _loadSwr() async {
    final generation = ++_generation;
    final today = _todayYyyymmdd();
    final observed = await Future.wait<DateTime?>([
      _fetchLibraryTraffic(ExtraReadPolicy.cacheOnly, generation),
      _fetchHallEvents(ExtraReadPolicy.cacheOnly, generation),
      _fetchCareerTalks(ExtraReadPolicy.cacheOnly, today, generation),
      _fetchBusInfo(ExtraReadPolicy.cacheOnly, generation),
    ]);
    if (!mounted || generation != _generation) return;

    final refreshLibrary = _coordinator.shouldAutoRefresh(
      'library_traffic',
      observedAt: observed[0],
    );
    final refreshHall = _coordinator.shouldAutoRefresh(
      'hall',
      observedAt: observed[1],
    );
    final refreshCareer = _coordinator.shouldAutoRefresh(
      'career',
      observedAt: observed[2],
    );
    final refreshBus = _coordinator.shouldAutoRefresh(
      'campus_bus',
      observedAt: observed[3],
    );

    if (!refreshLibrary && !refreshHall && !refreshCareer && !refreshBus) {
      return;
    }

    await _refreshMetrics(
      generation: generation,
      refreshLibrary: refreshLibrary,
      refreshHall: refreshHall,
      refreshCareer: refreshCareer,
      refreshBus: refreshBus,
    );
  }

  Future<void> _refreshAll({bool manual = false}) async {
    final activeGen = ++_generation;
    if (manual) {
      for (final key in _metricKeys) {
        _coordinator.clearBackoff(key);
      }
    }
    await _refreshMetrics(
      generation: activeGen,
      refreshLibrary: true,
      refreshHall: true,
      refreshCareer: true,
      refreshBus: true,
    );
  }

  Future<void> _refreshMetrics({
    required int generation,
    required bool refreshLibrary,
    required bool refreshHall,
    required bool refreshCareer,
    required bool refreshBus,
  }) async {
    if (mounted) {
      setState(() => _refreshing = true);
    }
    try {
      final today = _todayYyyymmdd();
      await Future.wait<void>([
        if (refreshLibrary)
          _fetchLibraryTraffic(ExtraReadPolicy.refresh, generation),
        if (refreshHall) _fetchHallEvents(ExtraReadPolicy.refresh, generation),
        if (refreshCareer)
          _fetchCareerTalks(ExtraReadPolicy.refresh, today, generation),
        if (refreshBus) _fetchBusInfo(ExtraReadPolicy.refresh, generation),
      ]);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<DateTime?> _fetchLibraryTraffic(
    ExtraReadPolicy policy,
    int generation,
  ) async {
    try {
      final res = await widget.repository.fetchLibraryTrafficWithPolicy(
        policy: policy,
      );
      if (res != null) {
        if (policy == ExtraReadPolicy.refresh) {
          _coordinator.recordSuccess(
            'library_traffic',
            at: res.metadata.observedAt,
          );
        }
        if (mounted && generation == _generation) {
          setState(() {
            _libraryInCount = res.data.inLibraryCount;
            _recordObserved(res.metadata.observedAt, policy);
          });
        }
        return res.metadata.observedAt;
      }
    } catch (_) {
      if (policy == ExtraReadPolicy.refresh) {
        _coordinator.recordFailure('library_traffic');
      }
      // Preserve existing cached metric on error.
    }
    return null;
  }

  Future<DateTime?> _fetchHallEvents(
    ExtraReadPolicy policy,
    int generation,
  ) async {
    try {
      final res = await widget.repository.fetchHallEventsWithPolicy(
        page: 1,
        policy: policy,
      );
      if (res != null) {
        if (policy == ExtraReadPolicy.refresh) {
          _coordinator.recordSuccess('hall', at: res.metadata.observedAt);
        }
        if (mounted && generation == _generation) {
          setState(() {
            _hallEventCount = res.data.length;
            _recordObserved(res.metadata.observedAt, policy);
          });
        }
        return res.metadata.observedAt;
      }
    } catch (_) {
      if (policy == ExtraReadPolicy.refresh) {
        _coordinator.recordFailure('hall');
      }
      // Preserve existing cached metric on error.
    }
    return null;
  }

  Future<DateTime?> _fetchCareerTalks(
    ExtraReadPolicy policy,
    String dateYyyymmdd,
    int generation,
  ) async {
    try {
      final res = await widget.repository.fetchCareerTalksWithPolicy(
        dateYyyymmdd: dateYyyymmdd,
        policy: policy,
      );
      if (res != null) {
        if (policy == ExtraReadPolicy.refresh) {
          _coordinator.recordSuccess('career', at: res.metadata.observedAt);
        }
        if (mounted && generation == _generation) {
          setState(() {
            _careerTalkCount = res.data.length;
            _recordObserved(res.metadata.observedAt, policy);
          });
        }
        return res.metadata.observedAt;
      }
    } catch (_) {
      if (policy == ExtraReadPolicy.refresh) {
        _coordinator.recordFailure('career');
      }
      // Preserve existing cached metric on error.
    }
    return null;
  }

  Future<DateTime?> _fetchBusInfo(
    ExtraReadPolicy policy,
    int generation,
  ) async {
    try {
      final res = await widget.repository.fetchCampusBusInfoWithPolicy(
        policy: policy,
      );
      if (res != null) {
        if (policy == ExtraReadPolicy.refresh) {
          _coordinator.recordSuccess('campus_bus', at: res.metadata.observedAt);
        }
        if (mounted && generation == _generation) {
          setState(() {
            _busRouteCount = res.data.routes.length;
            _recordObserved(res.metadata.observedAt, policy);
          });
        }
        return res.metadata.observedAt;
      }
    } catch (_) {
      if (policy == ExtraReadPolicy.refresh) {
        _coordinator.recordFailure('campus_bus');
      }
      // Preserve existing cached metric on error.
    }
    return null;
  }

  void _handleTap() {
    if (widget.onTap != null) {
      widget.onTap!();
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ExtraCampusServicesPage(repository: widget.repository),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Semantics(
      container: true,
      button: true,
      label: '扩展校园服务',
      child: ThudoSurface(
        onTap: _handleTap,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(Icons.explore_outlined, color: accent, size: 19),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '扩展校园服务',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                ThudoCardHeaderTools(
                  status: _refreshing
                      ? ThudoCardHeaderStatusPill(
                          label: '同步中',
                          dotColor: accent,
                          textColor: accent,
                        )
                      : _lastObservedAt == null
                      ? null
                      : ThudoCardHeaderStatusPill(
                          label:
                              '${_fromCache ? '缓存' : '在线'} ${DateFormat('HH:mm').format(campusWallTime(_lastObservedAt!))}',
                          dotColor: _fromCache
                              ? muted.withValues(alpha: 0.5)
                              : accent,
                          textColor: muted,
                        ),
                  info: _lastObservedAt == null
                      ? null
                      : ThudoCardHeaderInfoIcon(
                          message:
                              '${_fromCache ? '本地缓存' : '在线数据'} · ${DateFormat('M/d HH:mm').format(campusWallTime(_lastObservedAt!))} 更新',
                          icon: Icon(
                            _fromCache ? Icons.history : Icons.info_outline,
                            size: 14.5,
                            color: accent,
                          ),
                        ),
                  refresh: ThudoCardHeaderIconButton(
                    tooltip: '刷新扩展服务概况',
                    loading: _refreshing,
                    loadingLabel: '正在刷新',
                    onPressed: _refreshing
                        ? null
                        : () => unawaited(_refreshAll(manual: true)),
                    icon: Icon(Icons.refresh_rounded, size: 15, color: muted),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_hasAnyMetric)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_libraryInCount != null)
                    _MetricPill(
                      icon: Icons.local_library_outlined,
                      label: '在馆 $_libraryInCount 人',
                    ),
                  if (_hallEventCount != null)
                    _MetricPill(
                      icon: Icons.theater_comedy_outlined,
                      label: '演出 $_hallEventCount 场',
                    ),
                  if (_careerTalkCount != null)
                    _MetricPill(
                      icon: Icons.work_outline_rounded,
                      label: '就业 $_careerTalkCount 条',
                    ),
                  if (_busRouteCount != null)
                    _MetricPill(
                      icon: Icons.directions_bus_outlined,
                      label: '校车 $_busRouteCount 条',
                    ),
                ],
              )
            else
              Text(
                '新清华学堂 · 宣讲会 · 图书馆馆情 · 水木搜索 · 校园班车 · 云盘',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
          ],
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
