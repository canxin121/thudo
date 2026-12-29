import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/core.dart';

import '../../core/core.dart';
import '../../core/refresh_policy.dart';
import '../../state/cache_ttl_settings_provider.dart';

/// Opens the Cache TTL & Policy settings page as a full-screen route.
Future<void> openCacheTtlSettingsPage(BuildContext context) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const CacheTtlSettingsPage()),
  );
}

class _CacheTtlCategorySpec {
  const _CacheTtlCategorySpec({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.presetsSecs,
    required this.readValue,
    required this.writeValue,
    this.syncServiceId,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<int> presetsSecs;
  final int Function(CacheTtlConfig config) readValue;
  final CacheTtlConfig Function(CacheTtlConfig config, int seconds) writeValue;

  /// Optional [ServiceRefreshCoordinator] key enabling a per-feature
  /// "启动时自动刷新" toggle.
  final String? syncServiceId;
}

class _CacheTtlGroupSpec {
  const _CacheTtlGroupSpec({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.items,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<_CacheTtlCategorySpec> items;
}

const int _minute = 60;
const int _hour = 3600;
const int _day = 24 * 3600;

final List<_CacheTtlGroupSpec> _kCacheTtlGroups = <_CacheTtlGroupSpec>[
  _CacheTtlGroupSpec(
    id: 'core',
    title: '课表与学业核心',
    subtitle: '打开应用后立即展示缓存并按此间隔后台刷新',
    items: <_CacheTtlCategorySpec>[
      _CacheTtlCategorySpec(
        id: 'schedule',
        title: '课表',
        subtitle: '完整学期课程表与上课时间地点安排',
        icon: Icons.calendar_today_outlined,
        syncServiceId: 'schedule',
        presetsSecs: const [
          6 * _hour,
          1 * _day,
          3 * _day,
          7 * _day,
          14 * _day,
          30 * _day,
        ],
        readValue: (c) => c.scheduleSecs ?? defaultCacheTtlConfig.scheduleSecs!,
        writeValue: (c, v) => c.copyWith(scheduleSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'grades',
        title: '成绩',
        subtitle: '已出课程成绩与 GPA 汇总',
        icon: Icons.school_outlined,
        syncServiceId: 'grades',
        presetsSecs: const [6 * _hour, 1 * _day, 3 * _day, 7 * _day, 14 * _day],
        readValue: (c) => c.gradesSecs ?? defaultCacheTtlConfig.gradesSecs!,
        writeValue: (c, v) => c.copyWith(gradesSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'exams',
        title: '考试安排',
        subtitle: '期末与课程考试时间、考场座位信息',
        icon: Icons.event_note_outlined,
        syncServiceId: 'exams',
        presetsSecs: const [6 * _hour, 1 * _day, 3 * _day, 7 * _day],
        readValue: (c) => c.examsSecs ?? defaultCacheTtlConfig.examsSecs!,
        writeValue: (c, v) => c.copyWith(examsSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'overview',
        title: '首页每日概览',
        subtitle: '今日课程、即将到来日程与待办汇总',
        icon: Icons.home_outlined,
        syncServiceId: 'overview',
        presetsSecs: const [
          3 * _minute,
          10 * _minute,
          30 * _minute,
          1 * _hour,
          3 * _hour,
        ],
        readValue: (c) =>
            c.overviewSecs ??
            c.liveBalanceSecs ??
            defaultCacheTtlConfig.overviewSecs!,
        writeValue: (c, v) => c.copyWith(overviewSecs: v),
      ),
    ],
  ),
  _CacheTtlGroupSpec(
    id: 'academic',
    title: '网络学堂与雨课堂',
    subtitle: '课程目录、公告作业与雨课堂数据',
    items: <_CacheTtlCategorySpec>[
      _CacheTtlCategorySpec(
        id: 'courses',
        title: '网络学堂课程列表',
        subtitle: '本学期已选课程目录与基本信息',
        icon: Icons.menu_book_outlined,
        syncServiceId: 'learn',
        presetsSecs: const [1 * _day, 3 * _day, 7 * _day, 14 * _day, 30 * _day],
        readValue: (c) => c.coursesSecs ?? defaultCacheTtlConfig.coursesSecs!,
        writeValue: (c, v) => c.copyWith(coursesSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'announcements',
        title: '网络学堂公告',
        subtitle: '课程公告与教师通知列表',
        icon: Icons.campaign_outlined,
        syncServiceId: 'learn_announcements',
        presetsSecs: const [
          15 * _minute,
          30 * _minute,
          1 * _hour,
          2 * _hour,
          6 * _hour,
        ],
        readValue: (c) =>
            c.announcementsSecs ?? defaultCacheTtlConfig.announcementsSecs!,
        writeValue: (c, v) => c.copyWith(announcementsSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'yuketang',
        title: '雨课堂课程',
        subtitle: '雨课堂课程列表与状态',
        icon: Icons.cast_for_education_outlined,
        presetsSecs: const [
          15 * _minute,
          30 * _minute,
          2 * _hour,
          6 * _hour,
          1 * _day,
        ],
        readValue: (c) => c.yuketangSecs ?? defaultCacheTtlConfig.yuketangSecs!,
        writeValue: (c, v) => c.copyWith(yuketangSecs: v),
      ),
    ],
  ),
  _CacheTtlGroupSpec(
    id: 'finance',
    title: '校园卡与宿舍电费',
    subtitle: '余额、电量与流水记录均持久化至本地，打开即见',
    items: <_CacheTtlCategorySpec>[
      _CacheTtlCategorySpec(
        id: 'campusCardAccount',
        title: '校园卡余额',
        subtitle: '卡余额、卡状态与首页卡片速览',
        icon: Icons.credit_card_outlined,
        syncServiceId: 'campus_card',
        presetsSecs: const [
          5 * _minute,
          15 * _minute,
          30 * _minute,
          1 * _hour,
          3 * _hour,
        ],
        readValue: (c) =>
            c.campusCardAccountSecs ??
            c.liveBalanceSecs ??
            defaultCacheTtlConfig.campusCardAccountSecs!,
        writeValue: (c, v) =>
            c.copyWith(campusCardAccountSecs: v, liveBalanceSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'campusCardTransactions',
        title: '校园卡消费流水',
        subtitle: '近期刷卡消费与充值明细',
        icon: Icons.receipt_long_outlined,
        presetsSecs: const [
          30 * _minute,
          1 * _hour,
          2 * _hour,
          6 * _hour,
          1 * _day,
        ],
        readValue: (c) =>
            c.campusCardTransactionsSecs ??
            c.transactionsSecs ??
            defaultCacheTtlConfig.campusCardTransactionsSecs!,
        writeValue: (c, v) =>
            c.copyWith(campusCardTransactionsSecs: v, transactionsSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'electricityRemainder',
        title: '宿舍剩余电量',
        subtitle: '宿舍当前剩余电量读数与更新时间',
        icon: Icons.bolt_outlined,
        syncServiceId: 'electricity',
        presetsSecs: const [
          15 * _minute,
          30 * _minute,
          1 * _hour,
          3 * _hour,
          6 * _hour,
        ],
        readValue: (c) =>
            c.electricityRemainderSecs ??
            c.liveBalanceSecs ??
            defaultCacheTtlConfig.electricityRemainderSecs!,
        writeValue: (c, v) => c.copyWith(electricityRemainderSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'electricityHistory',
        title: '电费充值记录',
        subtitle: '历史购电与缴费流水',
        icon: Icons.history_outlined,
        presetsSecs: const [6 * _hour, 12 * _hour, 1 * _day, 3 * _day, 7 * _day],
        readValue: (c) =>
            c.electricityHistorySecs ??
            c.transactionsSecs ??
            defaultCacheTtlConfig.electricityHistorySecs!,
        writeValue: (c, v) => c.copyWith(electricityHistorySecs: v),
      ),
    ],
  ),
  _CacheTtlGroupSpec(
    id: 'info',
    title: '资讯、邮件与活动',
    subtitle: 'INFO 门户通知、清华邮箱、学堂演出与就业信息',
    items: <_CacheTtlCategorySpec>[
      _CacheTtlCategorySpec(
        id: 'news',
        title: 'INFO 校内通知列表',
        subtitle: '校内通知、办公信息与首页资讯卡片',
        icon: Icons.newspaper_outlined,
        syncServiceId: 'info',
        presetsSecs: const [
          10 * _minute,
          30 * _minute,
          1 * _hour,
          2 * _hour,
          6 * _hour,
        ],
        readValue: (c) =>
            c.newsSecs ?? c.announcementsSecs ?? defaultCacheTtlConfig.newsSecs!,
        writeValue: (c, v) => c.copyWith(newsSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'newsDetail',
        title: 'INFO 通知正文详情',
        subtitle: '已读通知正文内容与附件元数据',
        icon: Icons.article_outlined,
        presetsSecs: const [1 * _day, 3 * _day, 7 * _day, 14 * _day, 30 * _day],
        readValue: (c) =>
            c.newsDetailSecs ??
            c.coursesSecs ??
            defaultCacheTtlConfig.newsDetailSecs!,
        writeValue: (c, v) => c.copyWith(newsDetailSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'mail',
        title: '清华邮箱',
        subtitle: '收件箱邮件列表与文件夹',
        icon: Icons.mail_outline_rounded,
        presetsSecs: const [
          2 * _minute,
          5 * _minute,
          15 * _minute,
          30 * _minute,
          1 * _hour,
        ],
        readValue: (c) => c.mailSecs ?? defaultCacheTtlConfig.mailSecs!,
        writeValue: (c, v) => c.copyWith(mailSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'hall',
        title: '新清华学堂演出',
        subtitle: '演出日历、近期活动与详情',
        icon: Icons.theater_comedy_outlined,
        syncServiceId: 'hall',
        presetsSecs: const [
          15 * _minute,
          30 * _minute,
          2 * _hour,
          6 * _hour,
          1 * _day,
        ],
        readValue: (c) => c.hallSecs ?? defaultCacheTtlConfig.hallSecs!,
        writeValue: (c, v) => c.copyWith(hallSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'career',
        title: '就业招聘与宣讲',
        subtitle: '校园宣讲会与招聘岗位信息',
        icon: Icons.work_outline_rounded,
        syncServiceId: 'career',
        presetsSecs: const [
          15 * _minute,
          30 * _minute,
          2 * _hour,
          6 * _hour,
          1 * _day,
        ],
        readValue: (c) => c.careerSecs ?? defaultCacheTtlConfig.careerSecs!,
        writeValue: (c, v) => c.copyWith(careerSecs: v),
      ),
    ],
  ),
  _CacheTtlGroupSpec(
    id: 'campus_spaces',
    title: '图书馆与教室',
    subtitle: '馆内余座、区域结构、图书借阅与教学楼目录',
    items: <_CacheTtlCategorySpec>[
      _CacheTtlCategorySpec(
        id: 'libraryTraffic',
        title: '图书馆实时余座与人流',
        subtitle: '各馆实时入馆人数与余座统计',
        icon: Icons.groups_outlined,
        syncServiceId: 'library_traffic',
        presetsSecs: const [
          2 * _minute,
          5 * _minute,
          15 * _minute,
          30 * _minute,
          1 * _hour,
        ],
        readValue: (c) =>
            c.libraryTrafficSecs ?? defaultCacheTtlConfig.libraryTrafficSecs!,
        writeValue: (c, v) => c.copyWith(libraryTrafficSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'libraryAreas',
        title: '图书馆场馆与区域结构',
        subtitle: '楼层、阅览区与时段静态结构',
        icon: Icons.local_library_outlined,
        syncServiceId: 'library',
        presetsSecs: const [1 * _day, 3 * _day, 7 * _day, 14 * _day, 30 * _day],
        readValue: (c) =>
            c.libraryAreasSecs ??
            c.coursesSecs ??
            defaultCacheTtlConfig.libraryAreasSecs!,
        writeValue: (c, v) => c.copyWith(libraryAreasSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'discoverLib',
        title: '图书检索与借阅记录',
        subtitle: '水木搜索馆藏结果与当前借阅列表',
        icon: Icons.manage_search_outlined,
        presetsSecs: const [
          15 * _minute,
          30 * _minute,
          2 * _hour,
          6 * _hour,
          1 * _day,
        ],
        readValue: (c) =>
            c.discoverLibSecs ?? defaultCacheTtlConfig.discoverLibSecs!,
        writeValue: (c, v) => c.copyWith(discoverLibSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'classroomBuildings',
        title: '教学楼与教室目录',
        subtitle: '各教学楼列表与教室静态信息',
        icon: Icons.apartment_outlined,
        syncServiceId: 'classroom',
        presetsSecs: const [1 * _day, 3 * _day, 7 * _day, 14 * _day, 30 * _day],
        readValue: (c) =>
            c.classroomBuildingsSecs ??
            c.coursesSecs ??
            defaultCacheTtlConfig.classroomBuildingsSecs!,
        writeValue: (c, v) => c.copyWith(classroomBuildingsSecs: v),
      ),
    ],
  ),
  _CacheTtlGroupSpec(
    id: 'extra',
    title: '体育场馆与云盘',
    subtitle: '场馆预约记录与清华云盘目录',
    items: <_CacheTtlCategorySpec>[
      _CacheTtlCategorySpec(
        id: 'sports',
        title: '体育场馆与预约记录',
        subtitle: '场馆可约状态、信用与历史订单',
        icon: Icons.sports_tennis_outlined,
        presetsSecs: const [
          5 * _minute,
          10 * _minute,
          30 * _minute,
          1 * _hour,
          6 * _hour,
        ],
        readValue: (c) => c.sportsSecs ?? defaultCacheTtlConfig.sportsSecs!,
        writeValue: (c, v) => c.copyWith(sportsSecs: v),
      ),
      _CacheTtlCategorySpec(
        id: 'cloud',
        title: '清华云盘',
        subtitle: '云盘资料库与文件目录缓存',
        icon: Icons.cloud_outlined,
        syncServiceId: 'cloud',
        presetsSecs: const [
          15 * _minute,
          30 * _minute,
          2 * _hour,
          6 * _hour,
          1 * _day,
        ],
        readValue: (c) => c.cloudSecs ?? defaultCacheTtlConfig.cloudSecs!,
        writeValue: (c, v) => c.copyWith(cloudSecs: v),
      ),
    ],
  ),
];

/// Full-featured per-feature cache policy, TTL, startup refresh, and
/// disk storage diagnostics page.
class CacheTtlSettingsPage extends ConsumerStatefulWidget {
  const CacheTtlSettingsPage({super.key});

  @override
  ConsumerState<CacheTtlSettingsPage> createState() =>
      _CacheTtlSettingsPageState();
}

class _CacheTtlSettingsPageState extends ConsumerState<CacheTtlSettingsPage> {
  bool _saving = false;
  bool _clearing = false;
  String? _statusMessage;

  Future<void> _applyUpdate(CacheTtlConfig next, {String? toast}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(cacheTtlSettingsProvider.notifier).updateConfig(next);
      if (mounted && toast != null) {
        showThudoToast(context, toast);
      }
    } on Object {
      if (mounted) {
        showThudoToast(context, '缓存设置保存失败，请重试');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _applyPreset(CachePolicyPreset preset) async {
    await _applyUpdate(
      cacheTtlConfigForPreset(preset),
      toast: '已切换为「${preset.label}」缓存方案',
    );
  }

  Future<void> _resetDefaults() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(cacheAutoRefreshSettingsProvider.notifier).resetAll();
      await ref.read(cacheTtlSettingsProvider.notifier).resetToDefaults();
      if (mounted) {
        setState(() => _statusMessage = '已恢复默认缓存有效期并立即生效');
      }
    } on Object {
      if (mounted) {
        showThudoToast(context, '恢复默认失败，请重试');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _clearCache() async {
    if (_clearing) return;
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: const Text('清理本地数据缓存'),
        body: const Text(
          '将清除所有本地缓存的课表、成绩、概览、余额、资讯等数据文件，不影响登录状态与个人设置。下次打开页面将重新从校园服务拉取。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认清理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearing = true);
    try {
      final removed = await ref
          .read(cacheTtlSettingsProvider.notifier)
          .clearAllLocalCache();
      if (mounted) {
        showThudoToast(context, '已清理 $removed 项本地缓存文件');
      }
    } on Object {
      if (mounted) {
        showThudoToast(context, '清理缓存失败，请重试');
      }
    } finally {
      if (mounted) {
        setState(() => _clearing = false);
      }
    }
  }

  Future<void> _showCustomDurationDialog({
    required String title,
    required int currentSecs,
    required int minSecs,
    required ValueChanged<int> onConfirm,
  }) async {
    String unit = 'hours';
    int initialVal;
    if (currentSecs % _day == 0) {
      unit = 'days';
      initialVal = currentSecs ~/ _day;
    } else if (currentSecs % _hour == 0) {
      unit = 'hours';
      initialVal = currentSecs ~/ _hour;
    } else {
      unit = 'minutes';
      initialVal = (currentSecs / _minute).round().clamp(1, 99999);
    }
    final controller = TextEditingController(text: '$initialVal');

    final pickedSecs = await showThudoDialog<int>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final multiplier = switch (unit) {
              'minutes' => _minute,
              'hours' => _hour,
              _ => _day,
            };
            final parsed = int.tryParse(controller.text.trim());
            final totalSecs = parsed == null ? null : parsed * multiplier;
            final valid =
                totalSecs != null &&
                totalSecs >= minSecs &&
                totalSecs <= kMaxCacheTtlSecs;
            return ThudoDialog(
              title: Text('自定义「$title」缓存时长'),
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: '时长数值',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      for (final entry in const [
                        ('minutes', '分钟'),
                        ('hours', '小时'),
                        ('days', '天'),
                      ])
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: unit == entry.$1,
                          onSelected: (_) =>
                              setDialogState(() => unit = entry.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    valid
                        ? '生效时长：${formatCacheTtlDuration(totalSecs)}'
                        : '请输入 ${formatCacheTtlDuration(minSecs)} 至 365天 之间的有效时长',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: valid
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: valid
                      ? () => Navigator.of(dialogContext).pop(totalSecs)
                      : null,
                  child: const Text('确定'),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    if (pickedSecs != null) {
      onConfirm(pickedSecs);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final asyncConfig = ref.watch(cacheTtlSettingsProvider);
    final config = normalizeCacheTtlConfig(
      asyncConfig.asData?.value ?? defaultCacheTtlConfig,
    );
    final autoRefreshMap =
        ref.watch(cacheAutoRefreshSettingsProvider).asData?.value ??
        const <String, bool>{};
    final diskStatsAsync = ref.watch(cacheDiskStatsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('缓存有效期设置'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              key: const ValueKey<String>('cache-ttl-reset-defaults-button'),
              onPressed: _saving ? null : _resetDefaults,
              child: const Text('恢复默认'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (_statusMessage != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _statusMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          // 1. Storage diagnostics & SWR explainer card
          ThudoSurface(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.bolt_rounded, size: 20, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '打开应用立即显示本地缓存并标注「多久前更新」，超过下列缓存时长后才在后台静默拉取新数据。手动下拉刷新始终立即获取最新数据。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.45,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: diskStatsAsync.when(
                          skipLoadingOnReload: true,
                          data: (stats) => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '本地缓存占用：${formatCacheByteSize(stats.totalBytes)}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '磁盘 ${stats.fileCount} 项 · 内存热缓存 ${stats.memoryEntries} 项',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          loading: () => Text(
                            '正在统计本地缓存占用…',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          error: (_, _) => Text(
                            '本地磁盘缓存已就绪',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        key: const ValueKey<String>('cache-ttl-clear-button'),
                        onPressed: _clearing ? null : _clearCache,
                        child: Text(_clearing ? '清理中…' : '清理缓存'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // 2. 6 Grouped granular per-feature sections (core schedule/grades/exams first)
          for (final group in _kCacheTtlGroups) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    group.subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            for (final spec in group.items) ...[
              _CacheTtlCategoryCard(
                spec: spec,
                currentSecs: spec.readValue(config),
                saving: _saving,
                autoRefreshEnabled: spec.syncServiceId == null
                    ? null
                    : (autoRefreshMap[spec.syncServiceId!] ??
                          ServiceRefreshCoordinator.instance
                              .specFor(spec.syncServiceId!)
                              .autoRefreshOnStartup),
                onAutoRefreshChanged: spec.syncServiceId == null
                    ? null
                    : (enabled) {
                        unawaited(
                          ref
                              .read(cacheAutoRefreshSettingsProvider.notifier)
                              .setServiceAutoRefresh(
                                spec.syncServiceId!,
                                enabled,
                              ),
                        );
                      },
                onSelected: (secs) => _applyUpdate(spec.writeValue(config, secs)),
                onCustom: () => _showCustomDurationDialog(
                  title: spec.title,
                  currentSecs: spec.readValue(config),
                  minSecs: kMinCacheTtlSecs,
                  onConfirm: (secs) =>
                      _applyUpdate(spec.writeValue(config, secs)),
                ),
              ),
              const SizedBox(height: 6),
            ],
            const SizedBox(height: 8),
          ],

          // 3. Global 4 presets
          Text(
            '全局快捷方案',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in CachePolicyPreset.values)
                _PresetCard(
                  preset: preset,
                  active: config == cacheTtlConfigForPreset(preset),
                  disabled: _saving,
                  onTap: () => _applyPreset(preset),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // 4. Global Offline Stale Retention (Stale-TTL)
          _StaleRetentionCard(
            currentSecs:
                config.staleRetentionSecs ??
                defaultCacheTtlConfig.staleRetentionSecs!,
            saving: _saving,
            onSelected: (secs) => _applyUpdate(
              config.copyWith(staleRetentionSecs: secs),
              toast: '离线保留时长已更新为 ${formatCacheTtlDuration(secs)}',
            ),
            onCustom: () => _showCustomDurationDialog(
              title: '离线缓存保留时长',
              currentSecs:
                  config.staleRetentionSecs ??
                  defaultCacheTtlConfig.staleRetentionSecs!,
              minSecs: kMinStaleRetentionSecs,
              onConfirm: (secs) => _applyUpdate(
                config.copyWith(staleRetentionSecs: secs),
                toast: '离线保留时长已更新为 ${formatCacheTtlDuration(secs)}',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.preset,
    required this.active,
    required this.disabled,
    required this.onTap,
  });

  final CachePolicyPreset preset;
  final bool active;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      width: 164,
      child: Material(
        color: active
            ? scheme.primary.withValues(alpha: 0.12)
            : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey<String>('cache-ttl-preset-${preset.name}'),
          borderRadius: BorderRadius.circular(12),
          onTap: disabled ? null : onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: active
                    ? scheme.primary
                    : scheme.outlineVariant.withValues(alpha: 0.6),
                width: active ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      preset.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: active ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                    const Spacer(),
                    if (active)
                      Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  preset.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StaleRetentionCard extends StatelessWidget {
  const _StaleRetentionCard({
    required this.currentSecs,
    required this.saving,
    required this.onSelected,
    required this.onCustom,
  });

  final int currentSecs;
  final bool saving;
  final ValueChanged<int> onSelected;
  final VoidCallback onCustom;

  static const _presets = <int>[
    7 * _day,
    14 * _day,
    30 * _day,
    90 * _day,
    365 * _day,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.offline_pin_outlined, size: 20, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '离线缓存保留上限 (Stale-TTL)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '即使数据超过刷新周期，在此期限内仍可离线或冷启动秒开展示',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '当前 ${formatCacheTtlDuration(currentSecs)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in _presets)
                _TtlPill(
                  pillKey: ValueKey<String>(
                    'cache-ttl-option-staleRetention-$preset',
                  ),
                  label: formatCacheTtlDuration(preset),
                  selected: preset == currentSecs,
                  disabled: saving,
                  onTap: () => onSelected(preset),
                ),
              _TtlPill(
                pillKey: const ValueKey<String>(
                  'cache-ttl-custom-staleRetention',
                ),
                label: '自定义…',
                selected: !_presets.contains(currentSecs),
                disabled: saving,
                onTap: onCustom,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CacheTtlCategoryCard extends StatelessWidget {
  const _CacheTtlCategoryCard({
    required this.spec,
    required this.currentSecs,
    required this.saving,
    required this.onSelected,
    required this.onCustom,
    this.autoRefreshEnabled,
    this.onAutoRefreshChanged,
  });

  final _CacheTtlCategorySpec spec;
  final int currentSecs;
  final bool saving;
  final ValueChanged<int> onSelected;
  final VoidCallback onCustom;
  final bool? autoRefreshEnabled;
  final ValueChanged<bool>? onAutoRefreshChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isCustom = !spec.presetsSecs.contains(currentSecs);

    return ThudoSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(spec.icon, size: 20, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spec.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      spec.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  currentSecs == spec.readValue(defaultCacheTtlConfig)
                      ? '当前 ${formatCacheTtlDuration(currentSecs)}（默认）'
                      : '当前 ${formatCacheTtlDuration(currentSecs)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in spec.presetsSecs)
                _TtlPill(
                  pillKey: ValueKey<String>(
                    'cache-ttl-option-${spec.id}-$preset',
                  ),
                  label: formatCacheTtlDuration(preset),
                  selected: preset == currentSecs,
                  disabled: saving,
                  onTap: () => onSelected(preset),
                ),
              _TtlPill(
                pillKey: ValueKey<String>('cache-ttl-custom-${spec.id}'),
                label: isCustom
                    ? '自定义 (${formatCacheTtlDuration(currentSecs)})'
                    : '自定义…',
                selected: isCustom,
                disabled: saving,
                onTap: onCustom,
              ),
            ],
          ),
          if (autoRefreshEnabled != null && onAutoRefreshChanged != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.sync_rounded,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '启动时过期自动后台刷新',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Switch.adaptive(
                  key: ValueKey<String>('cache-ttl-autorefresh-${spec.id}'),
                  value: autoRefreshEnabled!,
                  onChanged: saving ? null : onAutoRefreshChanged,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TtlPill extends StatelessWidget {
  const _TtlPill({
    required this.pillKey,
    required this.label,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final Key pillKey;
  final String label;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected
          ? scheme.primary
          : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        key: pillKey,
        borderRadius: BorderRadius.circular(999),
        onTap: disabled ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: selected ? scheme.onPrimary : scheme.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}
