import 'dart:async';

import 'package:flutter/material.dart';

import 'package:thudo/core/core.dart';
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
  });

  final ThukitExtraServicesRepository repository;
  final VoidCallback? onTap;

  @override
  State<ExtraServicesGlanceCard> createState() =>
      _ExtraServicesGlanceCardState();
}

class _ExtraServicesGlanceCardState extends State<ExtraServicesGlanceCard> {
  int? _libraryInCount;
  int? _hallEventCount;
  int? _careerTalkCount;
  int? _busRouteCount;
  bool _refreshing = false;
  int _generation = 0;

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

  Future<void> _loadSwr() async {
    final generation = ++_generation;
    await _fetchAll(ExtraReadPolicy.cacheOnly, generation);
    if (!mounted || generation != _generation) return;
    await _refreshAll(generation: generation);
  }

  Future<void> _refreshAll({int? generation}) async {
    final activeGen = generation ?? ++_generation;
    if (mounted) {
      setState(() => _refreshing = true);
    }
    try {
      await _fetchAll(ExtraReadPolicy.refresh, activeGen);
    } finally {
      if (mounted && activeGen == _generation) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _fetchAll(ExtraReadPolicy policy, int generation) async {
    final today = _todayYyyymmdd();
    await Future.wait<void>([
      _fetchLibraryTraffic(policy, generation),
      _fetchHallEvents(policy, generation),
      _fetchCareerTalks(policy, today, generation),
      _fetchBusInfo(policy, generation),
    ]);
  }

  Future<void> _fetchLibraryTraffic(
    ExtraReadPolicy policy,
    int generation,
  ) async {
    try {
      final res = await widget.repository.fetchLibraryTrafficWithPolicy(
        policy: policy,
      );
      if (res != null && mounted && generation == _generation) {
        setState(() => _libraryInCount = res.data.inLibraryCount);
      }
    } catch (_) {
      // Preserve existing cached metric on error.
    }
  }

  Future<void> _fetchHallEvents(ExtraReadPolicy policy, int generation) async {
    try {
      final res = await widget.repository.fetchHallEventsWithPolicy(
        page: 1,
        policy: policy,
      );
      if (res != null && mounted && generation == _generation) {
        setState(() => _hallEventCount = res.data.length);
      }
    } catch (_) {
      // Preserve existing cached metric on error.
    }
  }

  Future<void> _fetchCareerTalks(
    ExtraReadPolicy policy,
    String dateYyyymmdd,
    int generation,
  ) async {
    try {
      final res = await widget.repository.fetchCareerTalksWithPolicy(
        dateYyyymmdd: dateYyyymmdd,
        policy: policy,
      );
      if (res != null && mounted && generation == _generation) {
        setState(() => _careerTalkCount = res.data.length);
      }
    } catch (_) {
      // Preserve existing cached metric on error.
    }
  }

  Future<void> _fetchBusInfo(ExtraReadPolicy policy, int generation) async {
    try {
      final res = await widget.repository.fetchCampusBusInfoWithPolicy(
        policy: policy,
      );
      if (res != null && mounted && generation == _generation) {
        setState(() => _busRouteCount = res.data.routes.length);
      }
    } catch (_) {
      // Preserve existing cached metric on error.
    }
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
              children: [
                Icon(Icons.explore_outlined, color: accent, size: 20),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '扩展校园服务',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: '刷新扩展服务概况',
                  onPressed: _refreshing ? null : () => unawaited(_refreshAll()),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: _refreshing
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accent,
                          ),
                        )
                      : Icon(Icons.refresh_rounded, size: 18, color: muted),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: muted),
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
