import 'dart:async';

import 'package:flutter/material.dart';
import 'package:thudo/core/swr_resource.dart';
import 'package:thudo/data/thukit_extra_services.dart';

/// Read-only dashboard for newly added ThuKit campus services using unified
/// Stale-While-Revalidate (SWR): shows cached data instantaneously (0ms),
/// then refreshes in the background and updates smoothly without wiping cached
/// content if a refresh fails.
class ExtraCampusServicesPage extends StatefulWidget {
  const ExtraCampusServicesPage({
    super.key,
    this.repository = const ThukitExtraServicesRepository(),
  });

  final ThukitExtraServicesRepository repository;

  @override
  State<ExtraCampusServicesPage> createState() =>
      _ExtraCampusServicesPageState();
}

class _ExtraCampusServicesPageState extends State<ExtraCampusServicesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 5,
    vsync: this,
  );
  final TextEditingController _searchController = TextEditingController();

  late final SwrController<LibraryTrafficDto> _trafficCtrl;
  late final SwrController<CloudServerInfoDto> _cloudCtrl;
  late final SwrController<CampusBusInfoDto> _busCtrl;
  late final SwrController<List<HallEventDto>> _hallCtrl;
  late final SwrController<List<CareerTalkDto>> _careerCtrl;

  bool _searchingDiscover = false;
  String? _discoverError;
  List<DiscoverSearchHitDto> _discoverHits = const [];

  @override
  void initState() {
    super.initState();
    _trafficCtrl = SwrController<LibraryTrafficDto>(
      loadCache: () => widget.repository.fetchLibraryTrafficWithPolicy(
        policy: ExtraReadPolicy.cacheOnly,
      ),
      fetchLive: () async {
        final res = await widget.repository.fetchLibraryTrafficWithPolicy(
          policy: ExtraReadPolicy.refresh,
        );
        return res!;
      },
    );
    _cloudCtrl = SwrController<CloudServerInfoDto>(
      loadCache: () => widget.repository.fetchCloudServerInfoWithPolicy(
        policy: ExtraReadPolicy.cacheOnly,
      ),
      fetchLive: () async {
        final res = await widget.repository.fetchCloudServerInfoWithPolicy(
          policy: ExtraReadPolicy.refresh,
        );
        return res!;
      },
    );
    _busCtrl = SwrController<CampusBusInfoDto>(
      loadCache: () => widget.repository.fetchCampusBusInfoWithPolicy(
        policy: ExtraReadPolicy.cacheOnly,
      ),
      fetchLive: () async {
        final res = await widget.repository.fetchCampusBusInfoWithPolicy(
          policy: ExtraReadPolicy.refresh,
        );
        return res!;
      },
    );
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
        return res!;
      },
    );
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
        return res!;
      },
    );

    unawaited(_loadAll());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _trafficCtrl.dispose();
    _cloudCtrl.dispose();
    _busCtrl.dispose();
    _hallCtrl.dispose();
    _careerCtrl.dispose();
    super.dispose();
  }

  String _todayYyyymmdd() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  Future<void> _loadAll() async {
    await Future.wait<void>([
      _trafficCtrl.load(),
      _cloudCtrl.load(),
      _busCtrl.load(),
      _hallCtrl.load(),
      _careerCtrl.load(),
    ]);
  }

  Future<void> _refreshAll() async {
    await Future.wait<void>([
      _trafficCtrl.refresh(),
      _cloudCtrl.refresh(),
      _busCtrl.refresh(),
      _hallCtrl.refresh(),
      _careerCtrl.refresh(),
    ]);
  }

  Future<void> _runDiscoverSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searchingDiscover = true;
      _discoverError = null;
    });
    try {
      final cached = await widget.repository.searchDiscoverLibWithPolicy(
        query: query,
        policy: ExtraReadPolicy.cacheOnly,
      );
      if (cached != null && mounted) {
        setState(() {
          _discoverHits = cached.data;
        });
      }
      final fresh = await widget.repository.searchDiscoverLibWithPolicy(
        query: query,
        policy: ExtraReadPolicy.refresh,
      );
      if (!mounted) return;
      setState(() {
        if (fresh != null) {
          _discoverHits = fresh.data;
        }
        _searchingDiscover = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _discoverError = e.toString();
        _searchingDiscover = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('更多校园服务'),
        actions: [
          IconButton(
            tooltip: '强制刷新',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshAll,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: '馆情与云盘'),
            Tab(text: '新清华学堂'),
            Tab(text: '今日宣讲会'),
            Tab(text: '水木搜索'),
            Tab(text: '校园班车'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOverviewTab(),
          _buildHallTab(),
          _buildCareerTab(),
          _buildDiscoverTab(),
          _buildBusTab(),
        ],
      ),
    );
  }

  Widget _buildOverviewTab() {
    return ListenableBuilder(
      listenable: Listenable.merge([_trafficCtrl, _cloudCtrl]),
      builder: (context, _) {
        final tState = _trafficCtrl.state;
        final cState = _cloudCtrl.state;
        if (tState.isInitialLoading && cState.isInitialLoading) {
          return const Center(child: CircularProgressIndicator());
        }
        return RefreshIndicator(
          onRefresh: () => Future.wait([
            _trafficCtrl.refresh(),
            _cloudCtrl.refresh(),
          ]),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SwrStatusBanner<LibraryTrafficDto>(
                state: tState,
                onRetry: _trafficCtrl.refresh,
                onDismissError: _trafficCtrl.dismissRefreshError,
              ),
              if (tState.data != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.local_library_outlined),
                    title: const Text('图书馆实时在馆人数'),
                    subtitle: Text(
                      '当前在馆：${tState.data!.inLibraryCount} 人 · '
                      '座位已用 ${tState.data!.usedSeats}/${tState.data!.totalSeats}'
                      '（剩余 ${tState.data!.availableSeats}）',
                    ),
                  ),
                )
              else if (tState.error != null)
                Card(
                  child: ListTile(
                    title: const Text('图书馆实时在馆人数加载失败'),
                    subtitle: Text(tState.error!),
                  ),
                ),
              const SizedBox(height: 8),
              if (cState.data != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.cloud_outlined),
                    title: Text('清华云盘 Seafile ${cState.data!.version}'),
                    subtitle: Text('已启用特性：${cState.data!.features.length} 项'),
                  ),
                )
              else if (cState.error != null)
                Card(
                  child: ListTile(
                    title: const Text('清华云盘信息加载失败'),
                    subtitle: Text(cState.error!),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHallTab() {
    return ListenableBuilder(
      listenable: _hallCtrl,
      builder: (context, _) {
        final state = _hallCtrl.state;
        if (state.isInitialLoading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.error != null && !state.hasData) {
          return Center(child: Text('加载新清华学堂失败：${state.error}'));
        }
        final events = state.data ?? const [];
        return RefreshIndicator(
          onRefresh: _hallCtrl.refresh,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              SwrStatusBanner<List<HallEventDto>>(
                state: state,
                onRetry: _hallCtrl.refresh,
                onDismissError: _hallCtrl.dismissRefreshError,
              ),
              if (events.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('暂无近期演出活动')),
                )
              else
                for (final ev in events)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        title: Text(ev.title),
                        subtitle: Text(
                          [
                            if (ev.category.isNotEmpty) ev.category,
                            if (ev.showTime.isNotEmpty) ev.showTime,
                            if (ev.venue.isNotEmpty) ev.venue,
                            if (ev.priceInfo.isNotEmpty) ev.priceInfo,
                          ].join(' · '),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCareerTab() {
    return ListenableBuilder(
      listenable: _careerCtrl,
      builder: (context, _) {
        final state = _careerCtrl.state;
        if (state.isInitialLoading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.error != null && !state.hasData) {
          return Center(child: Text('加载宣讲会失败：${state.error}'));
        }
        final talks = state.data ?? const [];
        return RefreshIndicator(
          onRefresh: _careerCtrl.refresh,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              SwrStatusBanner<List<CareerTalkDto>>(
                state: state,
                onRetry: _careerCtrl.refresh,
                onDismissError: _careerCtrl.dismissRefreshError,
              ),
              if (talks.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('今日暂无宣讲会安排')),
                )
              else
                for (final talk in talks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        title: Text(talk.title),
                        subtitle: Text(
                          [
                            if (talk.time.isNotEmpty) talk.time,
                            if (talk.location.isNotEmpty) talk.location,
                          ].join(' · '),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDiscoverTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    hintText: '搜索清华图书馆馆藏书目…',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _runDiscoverSearch(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _searchingDiscover ? null : _runDiscoverSearch,
                child: const Text('检索'),
              ),
            ],
          ),
        ),
        if (_searchingDiscover && _discoverHits.isEmpty)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_discoverError != null && _discoverHits.isEmpty)
          Expanded(child: Center(child: Text('检索失败：$_discoverError')))
        else if (_discoverHits.isEmpty)
          const Expanded(child: Center(child: Text('输入关键词搜索水木搜索馆藏')))
        else
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _discoverHits.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final hit = _discoverHits[index];
                return Card(
                  child: ListTile(
                    title: Text(hit.title),
                    subtitle: Text(
                      [
                        if (hit.author.isNotEmpty) hit.author,
                        if (hit.publisher.isNotEmpty) hit.publisher,
                        if (hit.year.isNotEmpty) hit.year,
                      ].join(' · '),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildBusTab() {
    return ListenableBuilder(
      listenable: _busCtrl,
      builder: (context, _) {
        final state = _busCtrl.state;
        if (state.isInitialLoading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.error != null && !state.hasData) {
          return Center(child: Text('加载校园班车信息失败：${state.error}'));
        }
        final bus = state.data;
        if (bus == null) {
          return const Center(child: Text('暂无校园班车信息'));
        }
        return RefreshIndicator(
          onRefresh: _busCtrl.refresh,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              SwrStatusBanner<CampusBusInfoDto>(
                state: state,
                onRetry: _busCtrl.refresh,
                onDismissError: _busCtrl.dismissRefreshError,
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.directions_bus_outlined),
                  title: const Text('运营时间'),
                  subtitle: Text(
                    '工作日：${bus.weekdayHours}\n周末及节假日：${bus.weekendHours}',
                  ),
                ),
              ),
              for (final route in bus.routes)
                Card(
                  child: ListTile(
                    title: Text(route.name),
                    subtitle: Text(
                      [
                        if (route.departure.isNotEmpty)
                          '发车点：${route.departure}',
                        if (route.scheduleSummary.isNotEmpty)
                          route.scheduleSummary,
                        if (route.stops.isNotEmpty)
                          '站点：${route.stops.join(" → ")}',
                      ].join('\n'),
                    ),
                  ),
                ),
              for (final notice in bus.notices)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(notice),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
