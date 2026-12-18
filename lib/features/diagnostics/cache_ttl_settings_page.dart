import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/core.dart';

import '../../core/core.dart';
import '../../state/cache_ttl_settings_provider.dart';

/// Opens the Cache TTL settings page as a full-screen route.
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
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<int> presetsSecs;
  final int Function(CacheTtlConfig config) readValue;
  final CacheTtlConfig Function(CacheTtlConfig config, int seconds) writeValue;
}

const int _minute = 60;
const int _hour = 3600;
const int _day = 24 * 3600;

final List<_CacheTtlCategorySpec> _kCacheTtlCategories = <_CacheTtlCategorySpec>[
  _CacheTtlCategorySpec(
    id: 'schedule',
    title: '课表',
    subtitle: '学期课程表与上课时间安排',
    icon: Icons.calendar_today_outlined,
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
    subtitle: '教务成绩单与绩点汇总',
    icon: Icons.school_outlined,
    presetsSecs: const [6 * _hour, 1 * _day, 3 * _day, 7 * _day, 14 * _day],
    readValue: (c) => c.gradesSecs ?? defaultCacheTtlConfig.gradesSecs!,
    writeValue: (c, v) => c.copyWith(gradesSecs: v),
  ),
  _CacheTtlCategorySpec(
    id: 'exams',
    title: '考试安排',
    subtitle: '期末与课程考试时间、考场信息',
    icon: Icons.event_note_outlined,
    presetsSecs: const [6 * _hour, 1 * _day, 3 * _day, 7 * _day],
    readValue: (c) => c.examsSecs ?? defaultCacheTtlConfig.examsSecs!,
    writeValue: (c, v) => c.copyWith(examsSecs: v),
  ),
  _CacheTtlCategorySpec(
    id: 'courses',
    title: '课程与场馆结构',
    subtitle: '网络学堂课程列表、教学楼与图书馆区域结构',
    icon: Icons.account_tree_outlined,
    presetsSecs: const [1 * _day, 3 * _day, 7 * _day, 14 * _day, 30 * _day],
    readValue: (c) => c.coursesSecs ?? defaultCacheTtlConfig.coursesSecs!,
    writeValue: (c, v) => c.copyWith(coursesSecs: v),
  ),
  _CacheTtlCategorySpec(
    id: 'announcements',
    title: '公告与资讯',
    subtitle: '网络学堂公告、INFO 资讯与校内通知列表',
    icon: Icons.campaign_outlined,
    presetsSecs: const [
      30 * _minute,
      1 * _hour,
      2 * _hour,
      6 * _hour,
      1 * _day,
    ],
    readValue: (c) =>
        c.announcementsSecs ?? defaultCacheTtlConfig.announcementsSecs!,
    writeValue: (c, v) => c.copyWith(announcementsSecs: v),
  ),
  _CacheTtlCategorySpec(
    id: 'liveBalance',
    title: '概览与实时余额',
    subtitle: '校园概览、宿舍电费余量与校园卡余额',
    icon: Icons.account_balance_wallet_outlined,
    presetsSecs: const [
      15 * _minute,
      30 * _minute,
      1 * _hour,
      3 * _hour,
      6 * _hour,
    ],
    readValue: (c) =>
        c.liveBalanceSecs ?? defaultCacheTtlConfig.liveBalanceSecs!,
    writeValue: (c, v) => c.copyWith(liveBalanceSecs: v),
  ),
  _CacheTtlCategorySpec(
    id: 'transactions',
    title: '流水与账单记录',
    subtitle: '校园卡消费流水与购电账单历史',
    icon: Icons.receipt_long_outlined,
    presetsSecs: const [
      30 * _minute,
      1 * _hour,
      2 * _hour,
      6 * _hour,
      1 * _day,
    ],
    readValue: (c) =>
        c.transactionsSecs ?? defaultCacheTtlConfig.transactionsSecs!,
    writeValue: (c, v) => c.copyWith(transactionsSecs: v),
  ),
];

/// Full-page settings screen for configuring per-category SDK cache TTLs.
class CacheTtlSettingsPage extends ConsumerStatefulWidget {
  const CacheTtlSettingsPage({super.key});

  @override
  ConsumerState<CacheTtlSettingsPage> createState() =>
      _CacheTtlSettingsPageState();
}

class _CacheTtlSettingsPageState extends ConsumerState<CacheTtlSettingsPage> {
  bool _saving = false;
  String? _statusMessage;

  Future<void> _applyUpdate(
    Future<CacheTtlConfig> Function() action, {
    required String successMessage,
  }) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _statusMessage = null;
    });
    try {
      await action();
      if (!mounted) return;
      setState(() {
        _statusMessage = successMessage;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = '保存失败：$error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ttlAsync = ref.watch(cacheTtlSettingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final currentConfig = ttlAsync.asData?.value;
    final isDefault =
        currentConfig != null &&
        normalizeCacheTtlConfig(currentConfig) == defaultCacheTtlConfig;

    return ThudoPageScaffold(
      title: const Text('缓存有效期设置'),
      maxWidth: 760,
      actions: [
        ThudoButton(
          key: const ValueKey<String>('cache-ttl-reset-defaults-button'),
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.min,
          loading: _saving,
          loadingLabel: '正在恢复默认设置',
          onPress: (_saving || currentConfig == null || isDefault)
              ? null
              : () => unawaited(
                  _applyUpdate(
                    () => ref
                        .read(cacheTtlSettingsProvider.notifier)
                        .resetToDefaults(),
                    successMessage: '已恢复默认缓存有效期并立即生效',
                  ),
                ),
          prefix: const Icon(Icons.restore_rounded, size: 15),
          child: const Text('恢复默认'),
        ),
      ],
      child: ttlAsync.when(
        loading: () => const Center(child: ThudoActivityIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ThudoErrorStateCard(
              title: '无法加载缓存有效期设置',
              subtitle: '$error',
              actionLabel: '重试',
              onAction: () => ref.invalidate(cacheTtlSettingsProvider),
            ),
          ),
        ),
        data: (config) {
          final normalized = normalizeCacheTtlConfig(config);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              ThudoSurface(
                tone: ThudoSurfaceTone.subtle,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_outlined,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '按数据类型控制本地缓存的有效时长',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '较长的缓存有效期可加快页面打开速度并减少重复网络请求；修改后立即对后续请求生效，无需重启应用。',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _statusMessage!,
                        key: const ValueKey<String>('cache-ttl-status-message'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              for (final spec in _kCacheTtlCategories) ...[
                _CacheTtlCategoryCard(
                  spec: spec,
                  currentSecs: spec.readValue(normalized),
                  saving: _saving,
                  onSelect: (seconds) => unawaited(
                    _applyUpdate(
                      () => ref
                          .read(cacheTtlSettingsProvider.notifier)
                          .updateConfig(spec.writeValue(normalized, seconds)),
                      successMessage:
                          '已将「${spec.title}」缓存有效期设为 ${formatCacheTtlDuration(seconds)}',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _CacheTtlCategoryCard extends StatelessWidget {
  const _CacheTtlCategoryCard({
    required this.spec,
    required this.currentSecs,
    required this.saving,
    required this.onSelect,
  });

  final _CacheTtlCategorySpec spec;
  final int currentSecs;
  final bool saving;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final defaultSecs = spec.readValue(defaultCacheTtlConfig);
    final currentLabel = formatCacheTtlDuration(currentSecs);
    final isDefault = currentSecs == defaultSecs;

    return ThudoSurface(
      key: ValueKey<String>('cache-ttl-card-${spec.id}'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(spec.icon, size: 18, color: scheme.primary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spec.title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      spec.subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                key: ValueKey<String>('cache-ttl-current-${spec.id}'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isDefault ? '当前 $currentLabel（默认）' : '当前 $currentLabel',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in spec.presetsSecs)
                ThudoFilterPill(
                  key: ValueKey<String>('cache-ttl-option-${spec.id}-$preset'),
                  label: formatCacheTtlDuration(preset),
                  selected: currentSecs == preset,
                  onPressed: saving || currentSecs == preset
                      ? null
                      : () => onSelect(preset),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
