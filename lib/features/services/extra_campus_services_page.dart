import 'dart:async';

import 'package:flutter/material.dart';
import 'package:thudo/data/thukit_extra_services.dart';

/// Read-only dashboard for newly added ThuKit campus services:
/// New Tsinghua Hall, Career talks, Library occupancy, Shuimu Discover search,
/// Campus Bus timetable, and Tsinghua Cloud server status.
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

  bool _loadingOverview = true;
  String? _overviewError;
  LibraryTrafficDto? _libraryTraffic;
  CloudServerInfoDto? _cloudInfo;
  CampusBusInfoDto? _busInfo;

  bool _loadingHall = true;
  String? _hallError;
  List<HallEventDto> _hallEvents = const [];

  bool _loadingCareer = true;
  String? _careerError;
  List<CareerTalkDto> _careerTalks = const [];

  bool _searchingDiscover = false;
  String? _discoverError;
  List<DiscoverSearchHitDto> _discoverHits = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_loadAll());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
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
      _loadOverview(),
      _loadHall(),
      _loadCareer(),
    ]);
  }

  Future<void> _loadOverview() async {
    setState(() {
      _loadingOverview = true;
      _overviewError = null;
    });
    try {
      final results = await Future.wait<Object>([
        widget.repository.fetchLibraryTraffic(),
        widget.repository.fetchCloudServerInfo(),
        widget.repository.fetchCampusBusInfo(),
      ]);
      if (!mounted) return;
      setState(() {
        _libraryTraffic = results[0] as LibraryTrafficDto;
        _cloudInfo = results[1] as CloudServerInfoDto;
        _busInfo = results[2] as CampusBusInfoDto;
        _loadingOverview = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _overviewError = e.toString();
        _loadingOverview = false;
      });
    }
  }

  Future<void> _loadHall() async {
    setState(() {
      _loadingHall = true;
      _hallError = null;
    });
    try {
      final events = await widget.repository.fetchHallEvents(page: 1);
      if (!mounted) return;
      setState(() {
        _hallEvents = events;
        _loadingHall = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hallError = e.toString();
        _loadingHall = false;
      });
    }
  }

  Future<void> _loadCareer() async {
    setState(() {
      _loadingCareer = true;
      _careerError = null;
    });
    try {
      final talks = await widget.repository.fetchCareerTalks(
        dateYyyymmdd: _todayYyyymmdd(),
      );
      if (!mounted) return;
      setState(() {
        _careerTalks = talks;
        _loadingCareer = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _careerError = e.toString();
        _loadingCareer = false;
      });
    }
  }

  Future<void> _runDiscoverSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searchingDiscover = true;
      _discoverError = null;
    });
    try {
      final hits = await widget.repository.searchDiscoverLib(query: query);
      if (!mounted) return;
      setState(() {
        _discoverHits = hits;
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
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: _loadAll,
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
    if (_loadingOverview) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_overviewError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('加载失败：$_overviewError'),
        ),
      );
    }
    final traffic = _libraryTraffic;
    final cloud = _cloudInfo;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (traffic != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.local_library_outlined),
              title: const Text('图书馆实时在馆人数'),
              subtitle: Text(
                '当前在馆：${traffic.inLibraryCount} 人 · '
                '座位已用 ${traffic.usedSeats}/${traffic.totalSeats}'
                '（剩余 ${traffic.availableSeats}）',
              ),
            ),
          ),
        if (cloud != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_outlined),
              title: Text('清华云盘 Seafile ${cloud.version}'),
              subtitle: Text('已启用特性：${cloud.features.length} 项'),
            ),
          ),
      ],
    );
  }

  Widget _buildHallTab() {
    if (_loadingHall) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_hallError != null) {
      return Center(child: Text('加载新清华学堂失败：$_hallError'));
    }
    if (_hallEvents.isEmpty) {
      return const Center(child: Text('暂无近期演出活动'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _hallEvents.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final ev = _hallEvents[index];
        return Card(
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
        );
      },
    );
  }

  Widget _buildCareerTab() {
    if (_loadingCareer) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_careerError != null) {
      return Center(child: Text('加载宣讲会失败：$_careerError'));
    }
    if (_careerTalks.isEmpty) {
      return const Center(child: Text('今日暂无宣讲会安排'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _careerTalks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final talk = _careerTalks[index];
        return Card(
          child: ListTile(
            title: Text(talk.title),
            subtitle: Text(
              [
                if (talk.time.isNotEmpty) talk.time,
                if (talk.location.isNotEmpty) talk.location,
              ].join(' · '),
            ),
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
        if (_searchingDiscover)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_discoverError != null)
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
    if (_loadingOverview) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_overviewError != null) {
      return Center(child: Text('加载校园班车信息失败：$_overviewError'));
    }
    final bus = _busInfo;
    if (bus == null) {
      return const Center(child: Text('暂无校园班车信息'));
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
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
                  if (route.departure.isNotEmpty) '发车点：${route.departure}',
                  if (route.scheduleSummary.isNotEmpty) route.scheduleSummary,
                  if (route.stops.isNotEmpty) '站点：${route.stops.join(" → ")}',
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
    );
  }
}
