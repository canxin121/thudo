import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/thukit.dart' as sdk;

import '../core/service_data_sync.dart';
import '../state/thukit_client_provider.dart';
import 'experience_preferences.dart';
import 'money_format.dart';
import 'thukit_failure.dart';

/// SDK-backed homepage service glance loader implementing
/// [SwrGlanceRuntimeGateway] directly on [sdk.ThuKitClient].
class ServiceGlanceService implements SwrGlanceRuntimeGateway {
  ServiceGlanceService(this._client);

  final sdk.ThuKitClient _client;

  /// No-op: all L1 memory and L2 persistent caching is owned by Rust
  /// `thukit::ServiceCache` (cleared via `ThuKitClient.clearLocalCache`).
  void clearCache() {}

  @override
  Future<ServiceGlanceData?> peekServiceGlance(String serviceId) async {
    // Direct Rust L1 memory / L2 disk CacheOnly read (0ms, zero network).
    try {
      return await ThuKitFailure.guard(
        () => _fetchGlance(serviceId, policy: sdk.ReadPolicy.cacheOnly),
        notifyAuthObserver: false,
      );
    } on Object {
      // Cache miss or unsupported CacheOnly service: return null cleanly.
      return null;
    }
  }

  @override
  Future<ServiceGlanceData> loadServiceGlance(String serviceId) async {
    final data = await ThuKitFailure.guard(
      () async =>
          (await _fetchGlance(
            serviceId,
            policy: sdk.ReadPolicy.preferFreshCache,
          ))!,
      notifyAuthObserver: false,
    );
    if (data.source == 'live') {
      ServiceDataSyncBus.instance.notifyUpdated(serviceId);
    }
    return data;
  }

  @override
  Future<ServiceGlanceData> refreshServiceGlance(String serviceId) async {
    final data = await ThuKitFailure.guard(
      () async =>
          (await _fetchGlance(serviceId, policy: sdk.ReadPolicy.refresh))!,
      notifyAuthObserver: false,
    );
    if (data.source == 'live') {
      ServiceDataSyncBus.instance.notifyUpdated(serviceId);
    }
    return data;
  }

  String _sourceLabel(sdk.ReadMetadata metadata) =>
      metadata.source == sdk.ReadSource.live ? 'live' : 'cache';

  String _statusLabel(sdk.ReadMetadata metadata) =>
      metadata.freshness == sdk.CacheFreshness.stale ? 'stale' : 'ok';

  String _timestamp(sdk.ReadMetadata metadata) =>
      metadata.observedAt.toUtc().toIso8601String();

  Future<ServiceGlanceData?> _fetchGlance(
    String serviceId, {
    required sdk.ReadPolicy policy,
  }) async {
    final hallPolicy = switch (policy) {
      sdk.ReadPolicy.cacheOnly => sdk.ServiceHallReadPolicy.cacheOnly,
      sdk.ReadPolicy.preferFreshCache =>
        sdk.ServiceHallReadPolicy.preferFreshCache,
      sdk.ReadPolicy.refresh || sdk.ReadPolicy.refreshOrCached =>
        sdk.ServiceHallReadPolicy.refresh,
    };
    switch (serviceId) {
      case 'campus_card':
        final res = await _client.campusCard.account(policy: policy);
        final account = res.data;
        final yuan = account.balanceCents.toDouble() / 100.0;
        final headline = formatCents(account.balanceCents);
        final detail = account.cardStatus.trim().isNotEmpty
            ? '卡状态：${account.cardStatus.trim()}'
            : '校园卡余额';
        return ServiceGlanceData(
          headline: headline,
          detail: detail,
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
          visualSpec: GlanceThresholdBarSpec(
            value: yuan,
            maxValue: 500,
            warningThreshold: 30,
            cautionThreshold: 80,
            isWarning: yuan < 30,
          ),
        );

      case 'electricity':
        final res = await _client.electricity.remainder(policy: policy);
        final remainder = res.data;
        final headline = remainder.value.isFinite
            ? remainder.value.toStringAsFixed(2)
            : '--';
        final detail = remainder.updateTime.trim().isNotEmpty
            ? '更新于 ${remainder.updateTime.trim()}'
            : '宿舍剩余电量';
        return ServiceGlanceData(
          headline: headline,
          detail: detail,
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
          visualSpec: GlanceThresholdBarSpec(
            value: remainder.value,
            maxValue: 200,
            warningThreshold: 20,
            cautionThreshold: 50,
            isWarning: remainder.value < 20,
          ),
        );

      case 'library':
        final res = await _client.library.directory(policy: policy);
        final libs = res.data.libraries;
        var total = 0;
        var available = 0;
        for (final lib in libs) {
          total += lib.totalSeats?.toInt() ?? 0;
          available += lib.availableSeats?.toInt() ?? 0;
        }
        final headline = total > 0
            ? '余座 $available / $total'
            : '${libs.length} 个场馆';
        final ratio = total > 0 ? (total - available).clamp(0, total) / total : 0.0;
        return ServiceGlanceData(
          headline: headline,
          detail: libs.isEmpty
              ? '暂无场馆数据'
              : libs.take(3).map((e) => e.name).join(' · '),
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
          visualSpec: total > 0
              ? GlanceDonutSpec(
                  ratio: ratio,
                  centerLabel: '$available',
                )
              : null,
        );

      case 'classroom':
        final res = await _client.classrooms.buildings(policy: policy);
        final buildings = res.data.items;
        return ServiceGlanceData(
          headline: '${buildings.length} 栋教学楼',
          detail: buildings.isEmpty
              ? '暂无教学楼列表'
              : buildings.take(4).map((b) => b.name).join(' · '),
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
          visualSpec: buildings.isEmpty
              ? null
              : GlanceChipsSpec(
                  chips: buildings.take(3).map((b) => b.name).toList(),
                ),
        );

      case 'info':
        final res = await _client.news.articles(
          page: 1,
          policy: policy,
        );
        final items = res.data.articles;
        final latest = items.isNotEmpty ? items.first.title : '暂无最新校内信息';
        return ServiceGlanceData(
          headline: latest,
          detail: items.isNotEmpty
              ? '${items.first.source} · ${items.length} 条通知'
              : '点击查看校内通知',
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
        );

      case 'registrar':
      case 'grades':
        final res = await _client.registrar.grades(policy: policy);
        final grades = res.data.courses;
        final credits = grades.fold<double>(0, (sum, g) => sum + g.credit);
        return ServiceGlanceData(
          headline: grades.isEmpty ? '暂无成绩' : '${grades.length} 门课程成绩',
          detail: '累计学分 ${credits.toStringAsFixed(1)}',
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
        );

      case 'exams':
        final res = await _client.registrar.exams(policy: policy);
        final exams = res.data.exams;
        final first = exams.isNotEmpty ? exams.first : null;
        return ServiceGlanceData(
          headline: exams.isEmpty ? '暂无考试安排' : '${exams.length} 场考试安排',
          detail: first == null
              ? '当前学期暂无已公布考场'
              : [
                  first.courseName.trim(),
                  if (first.month > 0 && first.day > 0) '${first.month}/${first.day}',
                  if (first.scheduleLabel.trim().isNotEmpty) first.scheduleLabel.trim(),
                  if (first.location.trim().isNotEmpty) first.location.trim(),
                ].where((e) => e.isNotEmpty).join(' · '),
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
        );

      case 'learn':
        final res = await _client.learn.courses(policy: policy);
        final courses = res.data.courses;
        return ServiceGlanceData(
          headline: '${courses.length} 门本学期课程',
          detail: courses.isEmpty
              ? '暂无课程'
              : courses.take(2).map((c) => c.title).join(' · '),
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
        );

      case 'thos':
        final res = await _client.serviceHall.pending(
          policy: hallPolicy,
        );
        final count = res.data.tasks.length > res.data.reportedPendingCount
            ? res.data.tasks.length
            : res.data.reportedPendingCount;
        final detail = res.data.tasks.isNotEmpty
            ? res.data.tasks.first.title
            : '当前无待办事项';
        return ServiceGlanceData(
          headline: count > 0 ? '$count 项待办' : '暂无待办',
          detail: detail,
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
        );

      case 'tunet':
        if (policy == sdk.ReadPolicy.cacheOnly) return null;
        final obs = await _client.network.observePortalStatus();
        final connected =
            obs.registration == sdk.PortalAddressRegistration.registered;
        return ServiceGlanceData(
          headline: connected ? '校园网已连接' : '校园网未连接',
          detail: connected ? '校园网在线' : '点击管理校园网连接',
          source: 'live',
          status: 'ok',
          generatedAt: obs.observedAt.toUtc().toIso8601String(),
          visualSpec: GlancePulseSpec(
            online: connected,
            statusLabel: connected ? '已在线' : '未连接',
          ),
        );

      case 'usereg':
        if (policy == sdk.ReadPolicy.cacheOnly) return null;
        final res = await _client.selfService.usage();
        final usage = res.data;
        final raw = ServiceGlanceData(
          headline: '已用流量 ${usage.usedBytes}',
          detail: '${usage.productName} · 时长 ${usage.usedSeconds}',
          source: _sourceLabel(res.metadata),
          status: _statusLabel(res.metadata),
          generatedAt: _timestamp(res.metadata),
        );
        return normalizeUseregGlanceData(raw);

      case 'extra_cloud':
        if (policy == sdk.ReadPolicy.cacheOnly) return null;
        final repos = await _client.cloud.repos();
        final repoNames = repos
            .take(2)
            .map((r) => (r['name'] ?? '').toString().trim())
            .where((s) => s.isNotEmpty)
            .join(' · ');
        return ServiceGlanceData(
          headline: '${repos.length} 个资料库',
          detail: repoNames.isNotEmpty
              ? repoNames
              : (repos.isEmpty ? '暂无资料库' : '云盘资料库'),
          source: 'live',
          status: 'ok',
          generatedAt: DateTime.now().toUtc().toIso8601String(),
        );

      default:
        if (policy == sdk.ReadPolicy.cacheOnly) return null;
        return ServiceGlanceData(
          headline: '已就绪',
          detail: '点击查看服务详情',
          source: 'live',
          status: 'ok',
          generatedAt: DateTime.now().toUtc().toIso8601String(),
        );
    }
  }
}

final thuKitServiceGlanceProvider = FutureProvider<ServiceGlanceService>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ServiceGlanceService(client);
}, retry: (_, _) => null);
