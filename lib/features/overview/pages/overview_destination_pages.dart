import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../../core/core.dart' as core;
import '../../../data/experience_preferences.dart';
import '../../../data/residence_preferences.dart';
import '../../services/peer_service_registry.dart';
import '../overview_data.dart';
import '../overview_theme.dart';
import '../widgets/overview_components.dart';
import '../widgets/residence_settings_dialog.dart';
import '../widgets/overview_states.dart';

class SchedulePage extends StatelessWidget {
  const SchedulePage({
    super.key,
    required this.data,
    this.sectionErrors,
    this.onRetry,
    this.selectedSemester,
    this.availableSemesters,
    this.onSemesterChanged,
  });

  final OverviewData data;
  final OverviewSectionErrors? sectionErrors;
  final VoidCallback? onRetry;
  final String? selectedSemester;
  final List<String>? availableSemesters;
  final ValueChanged<String>? onSemesterChanged;

  Future<void> _showSemesterDialog(BuildContext context) async {
    final callback = onSemesterChanged;
    if (callback == null) return;
    final active = selectedSemester?.trim().isNotEmpty == true
        ? selectedSemester!.trim()
        : 'auto';
    final options = <String>['auto'];
    final provided = availableSemesters;
    if (provided != null && provided.isNotEmpty) {
      for (final item in provided) {
        final trimmed = item.trim();
        if (trimmed.isNotEmpty && !options.contains(trimmed)) {
          options.add(trimmed);
        }
      }
    } else if (active != 'auto' && !options.contains(active)) {
      options.add(active);
    }
    final picked = await core.showThudoDialog<String>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return core.ThudoDialog(
          key: const ValueKey('overview-schedule-semester-dialog'),
          title: const Text('切换学期'),
          constraints: const BoxConstraints(minWidth: 300, maxWidth: 380),
          body: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final option in options)
                  core.ThudoTile(
                    key: ValueKey<String>(
                      'overview-schedule-semester-option-$option',
                    ),
                    selected: option == active,
                    title: Text(option == 'auto' ? '自动当前学期' : option),
                    suffix: option == active
                        ? Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: scheme.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(dialogContext).pop(option),
                  ),
              ],
            ),
          ),
          actions: [
            FButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
          ],
        );
      },
    );
    if (picked != null) {
      callback(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final errors = sectionErrors ?? data.sectionErrors;
    final scheduleError = _overviewSectionError(data, errors.schedule);
    final status = resolveOverviewSectionStatus(
      isLoading: data.isLoading,
      isEmpty: data.courses.isEmpty,
      errorMessage: scheduleError,
    );
    final activeSemester = selectedSemester?.trim();
    final effectiveSubtitle =
        activeSemester != null &&
            activeSemester.isNotEmpty &&
            activeSemester != 'auto'
        ? activeSemester
        : data.semesterLabel;

    return _DestinationPage(
      title: '课表',
      subtitle: effectiveSubtitle,
      child: ThudoSurface(
        leadingAccentColor: status == OverviewSectionStatus.error
            ? ThudoColors.of(context).danger
            : ThudoColors.of(context).primary,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ThudoSectionHeader(
              title: '今日课程',
              statusBuilder: status != null
                  ? null
                  : (compact) => core.ThudoStatusPill(
                      label: '${data.courses.length} 节',
                      tone: core.ThudoStatusTone.primary,
                      compact: true,
                    ),
              actionLabel: onSemesterChanged == null
                  ? null
                  : (activeSemester == null ||
                            activeSemester.isEmpty ||
                            activeSemester == 'auto'
                        ? '切换学期'
                        : activeSemester),
              onAction: onSemesterChanged == null
                  ? null
                  : () => _showSemesterDialog(context),
            ),
            if (status != null)
              OverviewSectionStateView(
                status: status,
                emptyIcon: Icons.event_available_outlined,
                emptyTitle: '今天没有课程',
                emptyMessage: '留一点时间给自己',
                errorMessage: scheduleError ?? '请稍后再试',
                onRetry: onRetry,
                compact: false,
                loadingRows: 3,
              )
            else
              ...List.generate(
                data.courses.length,
                (index) => _ScheduleRow(
                  course: data.courses[index],
                  isLast: index == data.courses.length - 1,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CoursesPage extends StatelessWidget {
  const CoursesPage({
    super.key,
    required this.data,
    this.sectionErrors,
    this.onRetry,
  });

  final OverviewData data;
  final OverviewSectionErrors? sectionErrors;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final errors = sectionErrors ?? data.sectionErrors;
    final coursesError = _overviewSectionError(data, errors.courses);
    final status = resolveOverviewSectionStatus(
      isLoading: data.isLoading,
      isEmpty: data.courses.isEmpty,
      errorMessage: coursesError,
    );

    return _DestinationPage(
      title: '课程',
      subtitle: data.semesterLabel,
      child: status == null
          ? core.ThudoCardGrid(
              minCardWidth: 260,
              maxColumns: 3,
              gap: 16,
              children: [
                for (final course in data.courses)
                  _CourseSummary(course: course),
              ],
            )
          : ThudoSurface(
              leadingAccentColor: status == OverviewSectionStatus.error
                  ? ThudoColors.of(context).danger
                  : ThudoColors.of(context).primary,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: OverviewSectionStateView(
                status: status,
                emptyIcon: Icons.auto_stories_outlined,
                emptyTitle: '暂无课程',
                emptyMessage: '课程数据准备好后会显示在这里',
                errorMessage: coursesError ?? '请稍后再试',
                onRetry: onRetry,
                compact: false,
                loadingVariant: OverviewLoadingVariant.grid,
              ),
            ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.data,
    this.preferences = const DashboardPreferences(),
    this.preferencesReady = true,
    this.preferencesError,
    this.onCustomize,
    this.residencePreferences = const ResidencePreferences(),
    this.residencePreferencesReady = true,
    this.residencePreferencesError,
    this.onOpenLaundry,
    this.accountLabel,
    this.accountManagement,
    this.onLogout,
  });

  final OverviewData data;
  final DashboardPreferences preferences;
  final bool preferencesReady;
  final String? preferencesError;
  final VoidCallback? onCustomize;
  final ResidencePreferences residencePreferences;
  final bool residencePreferencesReady;
  final String? residencePreferencesError;
  final VoidCallback? onOpenLaundry;
  final String? accountLabel;
  final Widget? accountManagement;
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final tokens = core.ThudoThemeExtension.of(context);
    final freshnessAccent = data.source == OverviewSource.unknown
        ? tokens.warning
        : switch (data.freshness) {
            OverviewFreshness.ready => tokens.success,
            OverviewFreshness.stale => tokens.info,
          };

    return _DestinationPage(
      title: '设置',
      subtitle: '个性化你的校园工作台',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          accountManagement ??
              ThudoSurface(
                leadingAccentColor: ThudoColors.of(context).primary,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 21,
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.primaryContainer,
                      child: Text(
                        core.AppBrand.monogram,
                        style: TextStyle(
                          color: Theme.of(
                            context,
                          ).colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            accountLabel?.trim().isNotEmpty == true
                                ? accountLabel!.trim()
                                : '统一认证账户',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            data.semesterLabel,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 10),
          _HomePreferencesCard(
            value: preferences,
            ready: preferencesReady,
            error: preferencesError,
            onCustomize: onCustomize,
          ),
          const SizedBox(height: 10),
          _ResidencePreferencesCard(
            value: residencePreferences,
            ready: residencePreferencesReady,
            error: residencePreferencesError,
            onOpenLaundry: onOpenLaundry,
            onEdit: () => core.showThudoDialog<void>(
              context: context,
              builder: (_) =>
                  ResidenceSettingsDialog(initialValue: residencePreferences),
            ),
          ),
          const SizedBox(height: 10),
          ThudoSurface(
            leadingAccentColor: freshnessAccent,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ThudoSectionHeader(title: '数据状态'),
                const SizedBox(height: 2),
                _SettingRow(
                  icon: Icons.cloud_done_outlined,
                  title: '概览数据',
                  value: _freshnessLabel(data.source, data.freshness),
                  pillTone: _freshnessTone(data.source, data.freshness),
                ),
                const core.ThudoDivider(),
                const _SettingRow(
                  icon: Icons.sync_outlined,
                  title: '同步方式',
                  value: '按需刷新',
                  pillTone: core.ThudoStatusTone.info,
                  pillVariant: core.ThudoPillVariant.outlined,
                ),
              ],
            ),
          ),
          if (accountManagement == null && onLogout != null) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: FButton(
                variant: .outline,
                mainAxisSize: MainAxisSize.min,
                onPress: onLogout,
                child: const Text('退出登录'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResidencePreferencesCard extends StatelessWidget {
  const _ResidencePreferencesCard({
    required this.value,
    required this.ready,
    required this.error,
    required this.onOpenLaundry,
    required this.onEdit,
  });

  final ResidencePreferences value;
  final bool ready;
  final String? error;
  final VoidCallback? onOpenLaundry;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final dormitory = value.dormitory;
    final laundry = value.laundryBuilding;
    final scheme = Theme.of(context).colorScheme;
    final tokens = core.ThudoThemeExtension.of(context);
    return ThudoSurface(
      leadingAccentColor: tokens.success,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SettingsCardHeader(
            title: '宿舍位置',
            description: '选择常住宿舍和默认洗衣楼栋。',
            actionsBuilder: (_) => [
              if (onOpenLaundry != null)
                core.ThudoIconButton(
                  variant: FButtonVariant.secondary,
                  tooltip: '查看洗衣设备',
                  onPressed: onOpenLaundry,
                  icon: const Icon(Icons.local_laundry_service_outlined),
                ),
              FButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: ready ? onEdit : null,
                prefix: const Icon(Icons.edit_location_alt_outlined, size: 16),
                child: Text(ready ? '设置位置' : '正在读取'),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(
              error!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
          if (error == null)
            core.ThudoAnimatedSwitcher(
              duration: core.ThudoMotion.normal,
              child: !ready
                  ? const KeyedSubtree(
                      key: ValueKey('residence-prefs-loading'),
                      child: _SettingsCardLoadingSkeleton(label: '正在读取宿舍位置设置'),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('residence-prefs-ready'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 10),
                          _ResidenceValueRow(
                            icon: Icons.apartment_outlined,
                            label: '常住位置',
                            value: dormitory?.label ?? '尚未选择宿舍楼',
                            isConfigured: dormitory != null,
                          ),
                          const core.ThudoDivider(),
                          _ResidenceValueRow(
                            icon: Icons.local_laundry_service_outlined,
                            label: '默认洗衣楼',
                            value: laundry?.label ?? '尚未选择洗衣楼栋',
                            isConfigured: laundry != null,
                          ),
                        ],
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

class _ResidenceValueRow extends StatelessWidget {
  const _ResidenceValueRow({
    required this.icon,
    required this.label,
    required this.value,
    this.isConfigured = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool isConfigured;

  @override
  Widget build(BuildContext context) {
    final tokens = core.ThudoThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 18, color: tokens.success),
          const SizedBox(width: 8),
          SizedBox(
            width: 74,
            child: Text(label, style: Theme.of(context).textTheme.labelLarge),
          ),
          const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(width: 8),
        core.ThudoStatusPill(
          label: isConfigured ? '已绑定' : '未设置',
          tone: isConfigured
              ? core.ThudoStatusTone.success
              : core.ThudoStatusTone.neutral,
          variant: isConfigured
              ? core.ThudoPillVariant.tonal
              : core.ThudoPillVariant.outlined,
            compact: true,
          ),
        ],
      ),
    );
  }
}

class _HomePreferencesCard extends StatelessWidget {
  const _HomePreferencesCard({
    required this.value,
    required this.ready,
    required this.error,
    required this.onCustomize,
  });

  final DashboardPreferences value;
  final bool ready;
  final String? error;
  final VoidCallback? onCustomize;

  static const _sectionLabels = {
    'schedule': '课程',
    'todos': '待办',
    'services': '常用服务',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasSavedPreferences = ready && error == null;
    final visibleSections = hasSavedPreferences
        ? value.sectionOrder
              .where((id) => !value.hiddenSections.contains(id))
              .map((id) => _sectionLabels[id])
              .whereType<String>()
              .toList(growable: false)
        : const <String>[];
    final visibleServices = hasSavedPreferences
        ? value.pinnedServices
              .map((id) => allDashboardServiceLabels[id])
              .whereType<String>()
              .toList(growable: false)
        : const <String>[];

    return ThudoSurface(
      leadingAccentColor: ThudoColors.of(context).violet,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SettingsCardHeader(
            title: '首页与常用服务',
            description: '已启用内容会直接显示在首页入口卡片中。',
            actionsBuilder: (_) => [
              FButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: ready ? onCustomize : null,
                prefix: const Icon(Icons.tune_rounded, size: 16),
                child: Text(error == null ? '定制首页' : '重新设置'),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(
              error!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 10),
            Text(
              '已保存设置暂不可读。编辑器将从默认选项开始；保存后会写回此账户。',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (error == null)
            core.ThudoAnimatedSwitcher(
              duration: core.ThudoMotion.normal,
              child: !hasSavedPreferences
                  ? const KeyedSubtree(
                      key: ValueKey('home-prefs-loading'),
                      child: _SettingsCardLoadingSkeleton(label: '正在读取首页设置'),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('home-prefs-ready'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 12),
                          Text(
                            '首页模块',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 6),
                          if (visibleSections.isEmpty)
                            const Text('暂未启用首页模块')
                          else
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final label in visibleSections)
                                  _PreferenceChip(
                                    label: label,
                                    icon: Icons.dashboard_outlined,
                                    tone: core.ThudoStatusTone.primary,
                                  ),
                              ],
                            ),
                          const SizedBox(height: 10),
                          Text(
                            '常用服务',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 6),
                          if (visibleServices.isEmpty)
                            const Text('暂未选择常用服务')
                          else
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final label in visibleServices)
                                  _PreferenceChip(
                                    label: label,
                                    icon: Icons.bolt_outlined,
                                    tone: core.ThudoStatusTone.info,
                                  ),
                              ],
                            ),
                          const SizedBox(height: 10),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _PreferenceChip(
                                label: value.autoRefresh ? '按需自动更新' : '手动更新',
                                icon: value.autoRefresh
                                    ? Icons.sync_rounded
                                    : Icons.sync_disabled_rounded,
                                tone: value.autoRefresh
                                    ? core.ThudoStatusTone.success
                                    : core.ThudoStatusTone.neutral,
                              ),
                              _PreferenceChip(
                                label: value.preload ? '自动获取摘要' : '仅显示已读摘要',
                                icon: value.preload
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                tone: value.preload
                                    ? core.ThudoStatusTone.primary
                                    : core.ThudoStatusTone.neutral,
                              ),
                              _PreferenceChip(
                                label: value.compact ? '紧凑布局' : '标准布局',
                                icon: Icons.view_agenda_outlined,
                                tone: core.ThudoStatusTone.neutral,
                                variant: core.ThudoPillVariant.outlined,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

class _SettingsCardLoadingSkeleton extends StatelessWidget {
  const _SettingsCardLoadingSkeleton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: label,
      child: const core.ThudoShimmerScope(
        child: Padding(
          padding: EdgeInsets.only(top: 12, bottom: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  core.ThudoSkeletonBox(width: 18, height: 18, radius: 5),
                  SizedBox(width: 8),
                  core.ThudoSkeletonBox(width: 64, height: 12, radius: 4),
                  SizedBox(width: 10),
                  Expanded(
                    child: core.ThudoSkeletonLine(widthFactor: 0.72, height: 12),
                  ),
                ],
              ),
              SizedBox(height: 12),
              Row(
                children: [
                  core.ThudoSkeletonBox(width: 18, height: 18, radius: 5),
                  SizedBox(width: 8),
                  core.ThudoSkeletonBox(width: 64, height: 12, radius: 4),
                  SizedBox(width: 10),
                  Expanded(
                    child: core.ThudoSkeletonLine(widthFactor: 0.56, height: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsCardHeader extends StatelessWidget {
  const _SettingsCardHeader({
    required this.title,
    required this.description,
    required this.actionsBuilder,
  });

  final String title;
  final String description;
  final List<Widget> Function(bool fullWidth) actionsBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final heading = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
      if (constraints.maxWidth < 560) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading,
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: actionsBuilder(false),
            ),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: heading),
          const SizedBox(width: 12),
          Wrap(spacing: 8, runSpacing: 8, children: actionsBuilder(false)),
        ],
      );
    },
  );
}

class _PreferenceChip extends StatelessWidget {
  const _PreferenceChip({
    required this.label,
    required this.icon,
    this.tone = core.ThudoStatusTone.neutral,
    this.variant = core.ThudoPillVariant.tonal,
  });

  final String label;
  final IconData icon;
  final core.ThudoStatusTone tone;
  final core.ThudoPillVariant variant;

  @override
  Widget build(BuildContext context) {
    return core.ThudoStatusPill(
      icon: icon,
      label: label,
      tone: tone,
      variant: variant,
      compact: true,
    );
  }
}

class _DestinationPage extends StatelessWidget {
  const _DestinationPage({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: core.ThudoContent(
        maxWidth: ThudoMetrics.pageMaxWidth,
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.displaySmall),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.course, required this.isLast});

  final Course course;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: 18, bottom: isLast ? 0 : 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.startTime,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  course.endTime,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 4,
            height: 54,
            margin: const EdgeInsets.only(right: 16),
            decoration: BoxDecoration(
              color: course.accent,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: ThudoColors.of(context).muted,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        course.location,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (course.isCurrent)
            core.ThudoStatusPill(
              icon: Icons.play_circle_outline_rounded,
              label: '进行中',
              customColor: course.accent,
              compact: true,
            ),
        ],
      ),
    );
  }
}

class _CourseSummary extends StatelessWidget {
  const _CourseSummary({required this.course});

  final Course course;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      leadingAccentColor: course.accent,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: course.accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  course.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (course.isCurrent) ...[
                const SizedBox(width: 8),
                core.ThudoStatusPill(
                  label: '进行中',
                  customColor: course.accent,
                  compact: true,
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          Text(
            '${course.startTime} – ${course.endTime}',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 15,
                color: ThudoColors.of(context).muted,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  course.location,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    required this.value,
    this.pillTone,
    this.pillVariant = core.ThudoPillVariant.tonal,
  });

  final IconData icon;
  final String title;
  final String value;
  final core.ThudoStatusTone? pillTone;
  final core.ThudoPillVariant pillVariant;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, color: ThudoColors.of(context).primary, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.bodyMedium),
          ),
          if (pillTone != null)
            core.ThudoStatusPill(
              label: value,
              tone: pillTone!,
              variant: pillVariant,
              compact: true,
            )
          else
            Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

core.ThudoStatusTone _freshnessTone(
  OverviewSource source,
  OverviewFreshness freshness,
) {
  if (source == OverviewSource.unknown) {
    return core.ThudoStatusTone.neutral;
  }
  return switch (freshness) {
    OverviewFreshness.ready => core.ThudoStatusTone.success,
    OverviewFreshness.stale => core.ThudoStatusTone.warning,
  };
}

String _freshnessLabel(OverviewSource source, OverviewFreshness freshness) {
  if (source == OverviewSource.unknown) {
    return '未确认';
  }
  return switch (freshness) {
    OverviewFreshness.ready => '可用',
    OverviewFreshness.stale => '缓存数据',
  };
}

String? _overviewSectionError(OverviewData data, String? supplied) {
  if (supplied != null) {
    return supplied;
  }
  if (!data.isLoading && data.source == OverviewSource.unknown) {
    return '概览数据未确认';
  }
  return null;
}
