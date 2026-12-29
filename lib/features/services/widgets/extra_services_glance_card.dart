import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/extra_services_repository.dart';
import 'package:thudo/data/thukit_failure.dart';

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
  double? _libraryOccupancyRatio;
  int? _hallEventCount;
  int? _careerTalkCount;
  int? _busRouteCount;
  bool? _busOperating;
  DateTime? _lastObservedAt;
  bool _fromCache = true;
  bool _isStale = false;
  bool _refreshing = false;
  String? _errorMessage;
  bool _lastRefreshManual = false;
  int _generation = 0;
  final Map<String, int> _seenRevisions = <String, int>{};
  int _seenResetGeneration = 0;
  bool _selfNotifying = false;

  static const _syncKeys = <String>[
    'extra_library_traffic',
    'extra_hall',
    'extra_career',
    'extra_bus',
  ];

  void _captureSyncState() {
    final bus = ServiceDataSyncBus.instance;
    _seenResetGeneration = bus.resetGeneration;
    for (final key in _syncKeys) {
      _seenRevisions[key] = bus.revisionOf(key);
    }
  }

  void _notifySyncUpdated(List<String> keys) {
    _selfNotifying = true;
    try {
      if (keys.length == 1) {
        ServiceDataSyncBus.instance.notifyUpdated(keys.first);
      } else {
        ServiceDataSyncBus.instance.notifyMany(keys);
      }
      _captureSyncState();
    } finally {
      _selfNotifying = false;
    }
  }

  void _onServiceDataSync() {
    if (!mounted || _selfNotifying) return;
    final bus = ServiceDataSyncBus.instance;
    final currentResetGen = bus.resetGeneration;
    final didReset = currentResetGen != _seenResetGeneration;
    final changedLibrary =
        bus.revisionOf('extra_library_traffic') !=
        (_seenRevisions['extra_library_traffic'] ?? 0);
    final changedHall =
        bus.revisionOf('extra_hall') != (_seenRevisions['extra_hall'] ?? 0);
    final changedCareer =
        bus.revisionOf('extra_career') != (_seenRevisions['extra_career'] ?? 0);
    final changedBus =
        bus.revisionOf('extra_bus') != (_seenRevisions['extra_bus'] ?? 0);
    if (!didReset &&
        !changedLibrary &&
        !changedHall &&
        !changedCareer &&
        !changedBus) {
      return;
    }
    _captureSyncState();
    if (didReset) {
      final generation = ++_generation;
      setState(() {
        _libraryInCount = null;
        _libraryOccupancyRatio = null;
        _hallEventCount = null;
        _careerTalkCount = null;
        _busRouteCount = null;
        _busOperating = null;
        _lastObservedAt = null;
        _fromCache = true;
        _isStale = false;
        _errorMessage = null;
        _lastRefreshManual = false;
      });
      unawaited(
        _repeekChanged(
          generation: generation,
          library: true,
          hall: true,
          career: true,
          bus: true,
        ),
      );
      return;
    }
    if (_refreshing) return;
    final generation = _generation;
    unawaited(
      _repeekChanged(
        generation: generation,
        library: changedLibrary,
        hall: changedHall,
        career: changedCareer,
        bus: changedBus,
      ),
    );
  }

  Future<void> _repeekChanged({
    required int generation,
    required bool library,
    required bool hall,
    required bool career,
    required bool bus,
  }) async {
    final today = _todayYyyymmdd();
    await Future.wait<void>([
      if (library) _fetchLibraryTraffic(ExtraReadPolicy.cacheOnly, generation),
      if (hall) _fetchHallEvents(ExtraReadPolicy.cacheOnly, generation),
      if (career)
        _fetchCareerTalks(ExtraReadPolicy.cacheOnly, today, generation),
      if (bus) _fetchBusInfo(ExtraReadPolicy.cacheOnly, generation),
    ]);
  }

  void _recordObserved(DateTime? observedAt, ExtraReadPolicy policy) {
    if (observedAt != null &&
        (_lastObservedAt == null || observedAt.isAfter(_lastObservedAt!))) {
      _lastObservedAt = observedAt;
    }
    if (policy == ExtraReadPolicy.refresh) {
      _fromCache = false;
      _isStale = false;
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
    _captureSyncState();
    ServiceDataSyncBus.instance.addListener(_onServiceDataSync);
    unawaited(_loadSwr());
  }

  @override
  void didUpdateWidget(covariant ExtraServicesGlanceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      unawaited(_loadSwr());
    }
  }

  @override
  void dispose() {
    _generation++;
    ServiceDataSyncBus.instance.removeListener(_onServiceDataSync);
    super.dispose();
  }

  String _todayYyyymmdd() {
    final now = campusWallTime(DateTime.now());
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
    final metas = await Future.wait<SwrMetadata?>([
      _fetchLibraryTraffic(ExtraReadPolicy.cacheOnly, generation),
      _fetchHallEvents(ExtraReadPolicy.cacheOnly, generation),
      _fetchCareerTalks(ExtraReadPolicy.cacheOnly, today, generation),
      _fetchBusInfo(ExtraReadPolicy.cacheOnly, generation),
    ]);
    if (!mounted || generation != _generation) return;

    bool needsRefresh(String serviceId, SwrMetadata? meta) =>
        _coordinator.shouldRevalidateCached(
          serviceId,
          status: meta?.isStale == true ? 'stale' : 'ready',
          observedAt: meta?.observedAt,
          startup: meta != null,
        );

    final refreshLibrary = needsRefresh('library_traffic', metas[0]);
    final refreshHall = needsRefresh('hall', metas[1]);
    final refreshCareer = needsRefresh('career', metas[2]);
    final refreshBus = needsRefresh('campus_bus', metas[3]);

    final anyStale = refreshLibrary || refreshHall || refreshCareer || refreshBus;
    if (!anyStale) {
      if (mounted && generation == _generation && _isStale) {
        setState(() => _isStale = false);
      }
      return;
    }
    if (mounted && generation == _generation && _hasAnyMetric) {
      setState(() => _isStale = true);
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
      manual: manual,
    );
  }

  Future<void> _refreshMetrics({
    required int generation,
    required bool refreshLibrary,
    required bool refreshHall,
    required bool refreshCareer,
    required bool refreshBus,
    bool manual = false,
  }) async {
    if (mounted) {
      setState(() {
        _refreshing = true;
        _lastRefreshManual = manual;
        _errorMessage = null;
      });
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

  Future<SwrMetadata?> _fetchLibraryTraffic(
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
          _notifySyncUpdated(const ['extra_library_traffic', 'library']);
        }
        if (mounted && generation == _generation) {
          setState(() {
            _libraryInCount = res.data.inLibraryCount;
            _libraryOccupancyRatio = res.data.totalSeats > 0
                ? (res.data.usedSeats / res.data.totalSeats).clamp(0.0, 1.0)
                : null;
            _recordObserved(res.metadata.observedAt, policy);
          });
        }
        return res.metadata;
      }
    } on Object catch (error) {
      if (policy == ExtraReadPolicy.refresh) {
        _coordinator.recordFailure('library_traffic');
      }
      if (mounted && generation == _generation) {
        _errorMessage ??= thuKitErrorMessage(error);
      }
      // Preserve existing cached metric on error.
    }
    return null;
  }

  Future<SwrMetadata?> _fetchHallEvents(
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
          _notifySyncUpdated(const ['extra_hall']);
        }
        if (mounted && generation == _generation) {
          setState(() {
            _hallEventCount = res.data.length;
            _recordObserved(res.metadata.observedAt, policy);
          });
        }
        return res.metadata;
      }
    } on Object catch (error) {
      if (policy == ExtraReadPolicy.refresh) {
        _coordinator.recordFailure('hall');
      }
      if (mounted && generation == _generation) {
        _errorMessage ??= thuKitErrorMessage(error);
      }
      // Preserve existing cached metric on error.
    }
    return null;
  }

  Future<SwrMetadata?> _fetchCareerTalks(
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
          _notifySyncUpdated(const ['extra_career']);
        }
        if (mounted && generation == _generation) {
          setState(() {
            _careerTalkCount = res.data.length;
            _recordObserved(res.metadata.observedAt, policy);
          });
        }
        return res.metadata;
      }
    } on Object catch (error) {
      if (policy == ExtraReadPolicy.refresh) {
        _coordinator.recordFailure('career');
      }
      if (mounted && generation == _generation) {
        _errorMessage ??= thuKitErrorMessage(error);
      }
      // Preserve existing cached metric on error.
    }
    return null;
  }

  Future<SwrMetadata?> _fetchBusInfo(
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
          _notifySyncUpdated(const ['extra_bus']);
        }
        if (mounted && generation == _generation) {
          setState(() {
            _busRouteCount = res.data.routes.length;
            _busOperating = _isBusOperating(
              res.data.weekdayHours,
              res.data.weekendHours,
            );
            _recordObserved(res.metadata.observedAt, policy);
          });
        }
        return res.metadata;
      }
    } on Object catch (error) {
      if (policy == ExtraReadPolicy.refresh) {
        _coordinator.recordFailure('campus_bus');
      }
      if (mounted && generation == _generation) {
        _errorMessage ??= thuKitErrorMessage(error);
      }
      // Preserve existing cached metric on error.
    }
    return null;
  }

  bool? _isBusOperating(String weekdayHours, String weekendHours) {
    final now = campusWallTime(DateTime.now());
    final isWeekend =
        now.weekday == DateTime.saturday || now.weekday == DateTime.sunday;
    final raw = isWeekend
        ? (weekendHours.trim().isNotEmpty ? weekendHours : weekdayHours)
        : (weekdayHours.trim().isNotEmpty ? weekdayHours : weekendHours);
    final matches = RegExp(r'(\d{1,2}):(\d{2})').allMatches(raw).toList();
    if (matches.length < 2) {
      return null;
    }
    final startMin =
        int.parse(matches.first.group(1)!) * 60 +
        int.parse(matches.first.group(2)!);
    final endMin =
        int.parse(matches[1].group(1)!) * 60 + int.parse(matches[1].group(2)!);
    final nowMin = now.hour * 60 + now.minute;
    return nowMin >= startMin && nowMin <= endMin;
  }

  void _handleTap() {
    if (widget.onTap != null) {
      widget.onTap!();
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PublicCampusServicePage(kind: PublicCampusServiceKind.libraryTraffic, repository: widget.repository),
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
                Builder(
                  builder: (context) {
                    final tokens = ThudoThemeExtension.of(context);
                    final clock = _lastObservedAt == null
                        ? ''
                        : DateFormat(
                            'HH:mm',
                          ).format(campusWallTime(_lastObservedAt!));
                    final tooltipMsg = _lastObservedAt == null
                        ? (_refreshing ? '正在同步扩展服务概况' : '')
                        : '${_fromCache ? '本地缓存' : '在线数据'}${_isStale ? ' · 已过期' : ''} · ${DateFormat('M/d HH:mm').format(campusWallTime(_lastObservedAt!))} 更新';
                    final Widget? statusPill;
                    if (_refreshing && !_hasAnyMetric) {
                      statusPill = ThudoCardHeaderStatusPill(
                        label: _isStale ? '过期同步' : '同步中',
                        dotColor: _isStale ? tokens.danger : accent,
                        textColor: _isStale ? tokens.danger : accent,
                        isStale: _isStale,
                        pulsing: true,
                      );
                    } else if (_lastObservedAt != null) {
                      statusPill = Tooltip(
                        message: tooltipMsg,
                        triggerMode: TooltipTriggerMode.tap,
                        child: ThudoCardHeaderStatusPill(
                          label: _isStale
                              ? '过期 $clock'
                              : '${_fromCache ? '缓存' : '在线'} $clock',
                          dotColor: _isStale
                              ? tokens.danger
                              : _fromCache
                              ? muted.withValues(alpha: 0.6)
                              : tokens.success,
                          textColor: _isStale ? tokens.danger : muted,
                          isStale: _isStale,
                        ),
                      );
                    } else {
                      statusPill = null;
                    }
                    return ThudoCardHeaderTools(
                      status: statusPill,
                      refresh: ThudoCardHeaderIconButton(
                        tooltip: '刷新扩展服务概况',
                        loading: _refreshing,
                        loadingLabel: '正在刷新',
                        onPressed: _refreshing
                            ? null
                            : () => unawaited(_refreshAll(manual: true)),
                        icon: Icon(
                          Icons.refresh_rounded,
                          size: 15,
                          color: muted,
                        ),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: muted,
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                final showError =
                    _errorMessage != null &&
                    (_lastRefreshManual || !_hasAnyMetric);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ThudoAnimatedSwitcher(
                      child: _hasAnyMetric
                          ? KeyedSubtree(
                              key: const ValueKey<String>('extra-glance-kpis'),
                              child: _buildBentoKpiGrid(context),
                            )
                          : _refreshing && !showError
                          ? Semantics(
                              key: const ValueKey<String>('extra-glance-loading'),
                              container: true,
                              liveRegion: true,
                              label: '正在读取扩展服务概况',
                              child: const ThudoGlanceCardSkeleton(compact: true),
                            )
                          : KeyedSubtree(
                              key: ValueKey<String>(
                                showError
                                    ? 'extra-glance-error'
                                    : 'extra-glance-placeholder',
                              ),
                              child: Text(
                                showError
                                    ? _errorMessage!
                                    : '新清华学堂 · 宣讲会 · 图书馆馆情 · 水木搜索 · 校园班车 · 云盘',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: showError
                                      ? theme.colorScheme.error
                                      : muted,
                                ),
                              ),
                            ),
                    ),
                    if (showError && _hasAnyMetric) ...[
                      const SizedBox(height: 8),
                      Text(
                        _errorMessage!,
                        key: const ValueKey<String>(
                          'extra-glance-refresh-error',
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBentoKpiGrid(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final tiles = <Widget>[
      if (_libraryInCount != null)
        _BentoMicroKpiTile(
          icon: Icons.local_library_outlined,
          accent: scheme.tertiary,
          label: '图书馆在馆',
          value: '$_libraryInCount 人',
          cue: _libraryOccupancyRatio != null
              ? _MiniOccupancyBar(
                  ratio: _libraryOccupancyRatio!,
                  color: _libraryOccupancyRatio! < 0.6
                      ? tokens.success
                      : (_libraryOccupancyRatio! < 0.85
                            ? tokens.warning
                            : tokens.danger),
                )
              : null,
        ),
      if (_hallEventCount != null)
        _BentoMicroKpiTile(
          icon: Icons.theater_comedy_outlined,
          accent: scheme.primary,
          label: '新清华学堂',
          value: '$_hallEventCount 场',
          cue: const ThudoStatusPill(
            label: '近期演出',
            tone: ThudoStatusTone.primary,
            compact: true,
          ),
        ),
      if (_careerTalkCount != null)
        _BentoMicroKpiTile(
          icon: Icons.work_outline_rounded,
          accent: tokens.info,
          label: '就业宣讲',
          value: '$_careerTalkCount 场',
          cue: ThudoStatusPill(
            label: _careerTalkCount! > 0 ? '今日' : '暂无',
            tone: _careerTalkCount! > 0
                ? ThudoStatusTone.info
                : ThudoStatusTone.neutral,
            compact: true,
          ),
        ),
      if (_busRouteCount != null)
        _BentoMicroKpiTile(
          icon: Icons.directions_bus_outlined,
          accent: tokens.success,
          label: '校园班车',
          value: '$_busRouteCount 条',
          cue: _busOperating == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThudoPulseDot(
                      color: _busOperating! ? tokens.success : scheme.error,
                      size: 6.5,
                      animate: _busOperating!,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _busOperating! ? '运营中' : '已停运',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _busOperating! ? tokens.success : scheme.error,
                      ),
                    ),
                  ],
                ),
        ),
    ];

    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 8));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: tiles[i]),
              const SizedBox(width: 8),
              if (i + 1 < tiles.length)
                Expanded(child: tiles[i + 1])
              else
                const Spacer(),
            ],
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _BentoMicroKpiTile extends StatelessWidget {
  const _BentoMicroKpiTile({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    this.cue,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final Widget? cue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      borderRadius: ThudoRadius.medium,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 13.5, color: accent),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (cue != null) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Align(alignment: Alignment.centerRight, child: cue!),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniOccupancyBar extends StatelessWidget {
  const _MiniOccupancyBar({required this.ratio, required this.color});

  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 46),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          height: 4,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: scheme.outlineVariant.withValues(alpha: 0.35),
              ),
              AnimatedFractionallySizedBox(
                duration: ThudoMotion.durationOf(context, ThudoMotion.slow),
                curve: ThudoMotion.standard,
                alignment: Alignment.centerLeft,
                widthFactor: ratio.clamp(0.06, 1.0),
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
      ),
    );
  }
}
