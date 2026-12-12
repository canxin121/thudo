import 'dart:async';

import 'package:flutter/material.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_extra_services.dart';

/// Public campus services backed by ThuKit extra-services endpoints.
enum PublicCampusServiceKind {
  libraryTraffic,
  cloud,
  hall,
  career,
  discover,
  bus;

  /// Standalone page AppBar title for this public campus service.
  String get title => switch (this) {
    PublicCampusServiceKind.libraryTraffic => '图书馆馆情',
    PublicCampusServiceKind.cloud => '清华云盘',
    PublicCampusServiceKind.hall => '新清华学堂',
    PublicCampusServiceKind.career => '今日宣讲会',
    PublicCampusServiceKind.discover => '水木搜索',
    PublicCampusServiceKind.bus => '校园班车',
  };
}

/// Standalone single-purpose page for a [PublicCampusServiceKind] using
/// Stale-While-Revalidate (SWR): instantiates and loads ONLY that single
/// service's [SwrController], showing cached data immediately (0ms) and
/// revalidating in the background without wiping visible content on error.
class PublicCampusServicePage extends StatefulWidget {
  const PublicCampusServicePage({
    super.key,
    required this.kind,
    this.repository = const ThukitExtraServicesRepository(),
  });

  final PublicCampusServiceKind kind;
  final ThukitExtraServicesRepository repository;

  @override
  State<PublicCampusServicePage> createState() =>
      _PublicCampusServicePageState();
}

/// Compatibility entry point mapping legacy [initialTabIndex] values onto a
/// standalone [PublicCampusServicePage].
///
/// Legacy indices:
/// 0 = 图书馆馆情, 1 = 新清华学堂, 2 = 今日宣讲会, 3 = 水木搜索, 4 = 校园班车,
/// 5 = 清华云盘.
class ExtraCampusServicesPage extends StatelessWidget {
  const ExtraCampusServicesPage({
    super.key,
    this.repository = const ThukitExtraServicesRepository(),
    this.initialTabIndex = 0,
  });

  final ThukitExtraServicesRepository repository;
  final int initialTabIndex;

  static PublicCampusServiceKind kindForTabIndex(int index) => switch (index) {
    1 => PublicCampusServiceKind.hall,
    2 => PublicCampusServiceKind.career,
    3 => PublicCampusServiceKind.discover,
    4 => PublicCampusServiceKind.bus,
    5 => PublicCampusServiceKind.cloud,
    _ => PublicCampusServiceKind.libraryTraffic,
  };

  @override
  Widget build(BuildContext context) {
    return PublicCampusServicePage(
      kind: kindForTabIndex(initialTabIndex),
      repository: repository,
    );
  }
}

class _PublicCampusServicePageState extends State<PublicCampusServicePage> {
  SwrController<LibraryTrafficDto>? _trafficCtrl;
  SwrController<CloudServerInfoDto>? _cloudCtrl;
  SwrController<CampusBusInfoDto>? _busCtrl;
  SwrController<List<HallEventDto>>? _hallCtrl;
  SwrController<List<CareerTalkDto>>? _careerCtrl;
  SwrController<List<DiscoverSearchHitDto>>? _discoverCtrl;
  TextEditingController? _searchController;

  String _activeDiscoverQuery = '';
  bool _discoverSearched = false;

  @override
  void initState() {
    super.initState();
    _initActiveService();
  }

  @override
  void didUpdateWidget(covariant PublicCampusServicePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind ||
        oldWidget.repository != widget.repository) {
      _disposeActiveService();
      _initActiveService();
    }
  }

  @override
  void dispose() {
    _disposeActiveService();
    super.dispose();
  }

  void _initActiveService() {
    switch (widget.kind) {
      case PublicCampusServiceKind.libraryTraffic:
        _trafficCtrl = SwrController<LibraryTrafficDto>(
          loadCache: () => widget.repository.fetchLibraryTrafficWithPolicy(
            policy: ExtraReadPolicy.cacheOnly,
          ),
          fetchLive: () async {
            final res = await widget.repository.fetchLibraryTrafficWithPolicy(
              policy: ExtraReadPolicy.refresh,
            );
            if (res == null) {
              throw StateError('未返回图书馆馆情数据');
            }
            return res;
          },
        );
        unawaited(_trafficCtrl!.load());
      case PublicCampusServiceKind.cloud:
        _cloudCtrl = SwrController<CloudServerInfoDto>(
          loadCache: () => widget.repository.fetchCloudServerInfoWithPolicy(
            policy: ExtraReadPolicy.cacheOnly,
          ),
          fetchLive: () async {
            final res = await widget.repository.fetchCloudServerInfoWithPolicy(
              policy: ExtraReadPolicy.refresh,
            );
            if (res == null) {
              throw StateError('未返回清华云盘服务信息');
            }
            return res;
          },
        );
        unawaited(_cloudCtrl!.load());
      case PublicCampusServiceKind.hall:
        _hallCtrl = SwrController<List<HallEventDto>>(
          loadCache: () => widget.repository.fetchHallEventsWithPolicy(
            page: 1,
            policy: ExtraReadPolicy.cacheOnly,
          ),
          fetchLive: () async {
            final res = await widget.repository.fetchHallEventsWithPolicy(
              page: 1,
              policy: ExtraReadPolicy.refresh,
            );
            if (res == null) {
              throw StateError('未返回新清华学堂演出数据');
            }
            return res;
          },
        );
        unawaited(_hallCtrl!.load());
      case PublicCampusServiceKind.career:
        _careerCtrl = SwrController<List<CareerTalkDto>>(
          loadCache: () => widget.repository.fetchCareerTalksWithPolicy(
            dateYyyymmdd: _todayYyyymmdd(),
            policy: ExtraReadPolicy.cacheOnly,
          ),
          fetchLive: () async {
            final res = await widget.repository.fetchCareerTalksWithPolicy(
              dateYyyymmdd: _todayYyyymmdd(),
              policy: ExtraReadPolicy.refresh,
            );
            if (res == null) {
              throw StateError('未返回今日宣讲会数据');
            }
            return res;
          },
        );
        unawaited(_careerCtrl!.load());
      case PublicCampusServiceKind.discover:
        _searchController = TextEditingController();
        _discoverCtrl = _createDiscoverController('');
      case PublicCampusServiceKind.bus:
        _busCtrl = SwrController<CampusBusInfoDto>(
          loadCache: () => widget.repository.fetchCampusBusInfoWithPolicy(
            policy: ExtraReadPolicy.cacheOnly,
          ),
          fetchLive: () async {
            final res = await widget.repository.fetchCampusBusInfoWithPolicy(
              policy: ExtraReadPolicy.refresh,
            );
            if (res == null) {
              throw StateError('未返回校园班车信息');
            }
            return res;
          },
        );
        unawaited(_busCtrl!.load());
    }
  }

  SwrController<List<DiscoverSearchHitDto>> _createDiscoverController(
    String query,
  ) {
    return SwrController<List<DiscoverSearchHitDto>>(
      loadCache: () => widget.repository.searchDiscoverLibWithPolicy(
        query: query,
        policy: ExtraReadPolicy.cacheOnly,
      ),
      fetchLive: () async {
        final res = await widget.repository.searchDiscoverLibWithPolicy(
          query: query,
          policy: ExtraReadPolicy.refresh,
        );
        if (res == null) {
          throw StateError('未返回水木搜索结果');
        }
        return res;
      },
    );
  }

  void _disposeActiveService() {
    _trafficCtrl?.dispose();
    _trafficCtrl = null;
    _cloudCtrl?.dispose();
    _cloudCtrl = null;
    _busCtrl?.dispose();
    _busCtrl = null;
    _hallCtrl?.dispose();
    _hallCtrl = null;
    _careerCtrl?.dispose();
    _careerCtrl = null;
    _discoverCtrl?.dispose();
    _discoverCtrl = null;
    _searchController?.dispose();
    _searchController = null;
    _activeDiscoverQuery = '';
    _discoverSearched = false;
  }

  String _todayYyyymmdd() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  Future<void> _handleRefresh() {
    return switch (widget.kind) {
      PublicCampusServiceKind.libraryTraffic => _trafficCtrl!.refresh(),
      PublicCampusServiceKind.cloud => _cloudCtrl!.refresh(),
      PublicCampusServiceKind.hall => _hallCtrl!.refresh(),
      PublicCampusServiceKind.career => _careerCtrl!.refresh(),
      PublicCampusServiceKind.bus => _busCtrl!.refresh(),
      PublicCampusServiceKind.discover => _refreshDiscover(),
    };
  }

  Future<void> _refreshDiscover() {
    final pendingQuery = _searchController?.text.trim() ?? '';
    if (pendingQuery.isNotEmpty && pendingQuery != _activeDiscoverQuery) {
      return _runDiscoverSearch();
    }
    if (_activeDiscoverQuery.isNotEmpty && _discoverCtrl != null) {
      return _discoverCtrl!.refresh();
    }
    return Future<void>.value();
  }

  Future<void> _runDiscoverSearch() async {
    final query = _searchController?.text.trim() ?? '';
    if (query.isEmpty) return;

    if (_discoverCtrl != null && _activeDiscoverQuery == query) {
      if (!_discoverSearched) {
        setState(() => _discoverSearched = true);
      }
      await _discoverCtrl!.refresh();
      return;
    }

    _discoverCtrl?.dispose();
    final nextController = _createDiscoverController(query);
    setState(() {
      _discoverCtrl = nextController;
      _activeDiscoverQuery = query;
      _discoverSearched = true;
    });
    await nextController.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.kind.title),
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: _handleRefresh,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _handleRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: SizedBox(
                    width: double.infinity,
                    child: _buildBody(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) => switch (widget.kind) {
    PublicCampusServiceKind.libraryTraffic => _buildLibraryTrafficBody(context),
    PublicCampusServiceKind.cloud => _buildCloudBody(context),
    PublicCampusServiceKind.hall => _buildHallBody(context),
    PublicCampusServiceKind.career => _buildCareerBody(context),
    PublicCampusServiceKind.discover => _buildDiscoverBody(context),
    PublicCampusServiceKind.bus => _buildBusBody(context),
  };

  Widget _buildLibraryTrafficBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = _trafficCtrl!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final data = state.data;
        final occupancy = data != null && data.totalSeats > 0
            ? (data.usedSeats / data.totalSeats).clamp(0.0, 1.0)
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwrStatusBanner<LibraryTrafficDto>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在加载图书馆实时馆情…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '图书馆实时在馆人数加载失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (data == null)
              const _ExtraCompactStatus(text: '暂无馆情数据')
            else ...[
              ThudoSurface(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.local_library_outlined,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '实时在馆概况',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '当前在馆 ${data.inLibraryCount} 人',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '座位已用 ${data.usedSeats}/${data.totalSeats}（剩余 ${data.availableSeats}）',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (occupancy != null) ...[
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: occupancy,
                          minHeight: 8,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ThudoCardGrid(
                minCardWidth: 160,
                maxColumns: 3,
                gap: 10,
                equalHeights: true,
                children: [
                  _MetricTile(label: '已用座位', value: '${data.usedSeats}'),
                  _MetricTile(label: '剩余座位', value: '${data.availableSeats}'),
                  _MetricTile(label: '总座位数', value: '${data.totalSeats}'),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCloudBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = _cloudCtrl!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final data = state.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwrStatusBanner<CloudServerInfoDto>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在加载清华云盘信息…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '清华云盘信息加载失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (data == null)
              const _ExtraCompactStatus(text: '暂无云盘服务信息')
            else ...[
              ThudoSurface(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.cloud_outlined,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '服务端信息',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Seafile ${data.version}',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '已启用特性：${data.features.length} 项',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (data.features.isNotEmpty) ...[
                const SizedBox(height: 12),
                ThudoSurface(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '已启用特性',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final feature in data.features)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest
                                    .withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                feature,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        );
      },
    );
  }

  Widget _buildHallBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = _hallCtrl!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final events = state.data ?? const [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwrStatusBanner<List<HallEventDto>>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在加载新清华学堂演出…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '加载新清华学堂失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (events.isEmpty)
              const _ExtraCompactStatus(text: '暂无近期演出活动')
            else ...[
              _ExtraSectionSummary(
                icon: Icons.theater_comedy_outlined,
                title: '近期演出',
                trailing: '${events.length} 场演出',
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < events.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                ThudoSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(events[i].title, style: theme.textTheme.titleSmall),
                      if (events[i].category.isNotEmpty ||
                          events[i].showTime.isNotEmpty ||
                          events[i].venue.isNotEmpty ||
                          events[i].priceInfo.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (events[i].category.isNotEmpty)
                              events[i].category,
                            if (events[i].showTime.isNotEmpty)
                              events[i].showTime,
                            if (events[i].venue.isNotEmpty) events[i].venue,
                            if (events[i].priceInfo.isNotEmpty)
                              events[i].priceInfo,
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
        );
      },
    );
  }

  Widget _buildCareerBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = _careerCtrl!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final talks = state.data ?? const [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwrStatusBanner<List<CareerTalkDto>>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在加载今日宣讲会…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '加载宣讲会失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (talks.isEmpty)
              const _ExtraCompactStatus(text: '今日暂无宣讲会安排')
            else ...[
              _ExtraSectionSummary(
                icon: Icons.work_outline_rounded,
                title: '宣讲会列表',
                trailing: '${talks.length} 场',
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < talks.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                ThudoSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(talks[i].title, style: theme.textTheme.titleSmall),
                      if (talks[i].time.isNotEmpty ||
                          talks[i].location.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (talks[i].time.isNotEmpty) talks[i].time,
                            if (talks[i].location.isNotEmpty) talks[i].location,
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
        );
      },
    );
  }

  Widget _buildDiscoverBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = _discoverCtrl!;
    final searchController = _searchController!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final hits = state.data ?? const [];
        final busy = state.isInitialLoading || state.isRefreshing;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ThudoSurface(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '清华图书馆馆藏书目',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchController,
                          textInputAction: TextInputAction.search,
                          decoration: const InputDecoration(
                            hintText: '搜索清华图书馆馆藏书目…',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: (_) => unawaited(_runDiscoverSearch()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: busy
                            ? null
                            : () => unawaited(_runDiscoverSearch()),
                        child: const Text('检索'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwrStatusBanner<List<DiscoverSearchHitDto>>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在检索馆藏书目…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '检索失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (!_discoverSearched)
              const _ExtraCompactStatus(text: '输入关键词以检索清华图书馆馆藏书目')
            else if (hits.isEmpty)
              const _ExtraCompactStatus(text: '未找到匹配的馆藏书目')
            else ...[
              _ExtraSectionSummary(
                icon: Icons.menu_book_outlined,
                title: '检索结果',
                trailing: '${hits.length} 条',
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < hits.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                ThudoSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(hits[i].title, style: theme.textTheme.titleSmall),
                      if (hits[i].author.isNotEmpty ||
                          hits[i].publisher.isNotEmpty ||
                          hits[i].year.isNotEmpty ||
                          hits[i].materialType.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (hits[i].materialType.isNotEmpty)
                              hits[i].materialType,
                            if (hits[i].author.isNotEmpty) hits[i].author,
                            if (hits[i].publisher.isNotEmpty) hits[i].publisher,
                            if (hits[i].year.isNotEmpty) hits[i].year,
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
        );
      },
    );
  }

  Widget _buildBusBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = _busCtrl!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final bus = state.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwrStatusBanner<CampusBusInfoDto>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在加载校园班车信息…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '加载校园班车信息失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (bus == null)
              const _ExtraCompactStatus(text: '暂无校园班车信息')
            else ...[
              ThudoSurface(
                tone: ThudoSurfaceTone.subtle,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.schedule_outlined,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('运营时间', style: theme.textTheme.titleSmall),
                          const SizedBox(height: 3),
                          Text(
                            '工作日：${bus.weekdayHours}\n周末及节假日：${bus.weekendHours}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (bus.routes.isNotEmpty) ...[
                const SizedBox(height: 14),
                _ExtraSectionSummary(
                  icon: Icons.directions_bus_outlined,
                  title: '班车线路',
                  trailing: '${bus.routes.length} 条线路',
                ),
              ],
              for (final route in bus.routes) ...[
                const SizedBox(height: 8),
                ThudoSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(route.name, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (route.departure.isNotEmpty)
                            '发车点：${route.departure}',
                          if (route.scheduleSummary.isNotEmpty)
                            route.scheduleSummary,
                          if (route.stops.isNotEmpty)
                            '站点：${route.stops.join(" → ")}',
                        ].join('\n'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              for (final notice in bus.notices) ...[
                const SizedBox(height: 8),
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.all(12),
                  child: Text(notice, style: theme.textTheme.bodySmall),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExtraSectionSummary extends StatelessWidget {
  const _ExtraSectionSummary({
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _ExtraCompactStatus extends StatelessWidget {
  const _ExtraCompactStatus({this.loading = false, required this.text});

  final bool loading;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          if (loading) ...[
            const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExtraCompactError extends StatelessWidget {
  const _ExtraCompactError({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: scheme.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
