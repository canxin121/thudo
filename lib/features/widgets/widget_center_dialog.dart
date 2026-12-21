import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgets_kit/widgets_kit.dart';

import '../../core/design_system/thudo_colors.dart';
import '../../core/design_system/thudo_motion.dart';
import '../../core/design_system/thudo_radius.dart';
import '../../core/design_system/thudo_spacing.dart';
import '../../core/design_system/thudo_theme_extension.dart';
import '../../core/widgets/thudo_activity_indicator.dart';
import '../../core/widgets/thudo_forui_primitives.dart';
import '../../core/widgets/thudo_surface.dart';
import '../../data/campus_clock.dart';
import 'thudo_widget_config_controller.dart';
import 'thudo_widget_coordinator.dart';
import 'widget_snapshot.dart';

/// Opens the centered Forui widget customization studio & live preview dialog.
Future<void> showThudoWidgetCenterDialog(BuildContext context) {
  return showThudoDialog<void>(
    context: context,
    builder: (_) => const ThudoWidgetCenterDialog(),
  );
}

/// Formats a freshness label for a given section timestamp and staleness window.
String formatWidgetFreshnessLabel({
  required int? fetchedAtMs,
  required int staleAfterSec,
  required DateTime now,
}) {
  if (fetchedAtMs == null || fetchedAtMs <= 0) {
    return '尚未同步';
  }
  if (isStale(fetchedAtMs, staleAfterSec, now)) {
    return '数据已过期';
  }
  final diffMs = now.millisecondsSinceEpoch - fetchedAtMs;
  if (diffMs < 60 * 1000) {
    return '刚刚同步';
  }
  final minutes = diffMs ~/ (60 * 1000);
  if (minutes < 60) {
    return '$minutes 分钟前';
  }
  final hours = minutes ~/ 60;
  if (hours < 24) {
    return '$hours 小时前';
  }
  final days = hours ~/ 24;
  return '$days 天前';
}

class ThudoWidgetCenterDialog extends ConsumerStatefulWidget {
  const ThudoWidgetCenterDialog({super.key});

  @override
  ConsumerState<ThudoWidgetCenterDialog> createState() =>
      _ThudoWidgetCenterDialogState();
}

class _ThudoWidgetCenterDialogState
    extends ConsumerState<ThudoWidgetCenterDialog> {
  ThudoWidgetKind? _selectedKind;
  int _activeTabIndex = 0;
  String _previewSize = 'medium'; // 'small' | 'medium' | 'large'
  bool _darkWallpaper = false;
  bool? _useSampleDataOverride;

  ThudoWidgetSnapshot _buildStudioSampleSnapshot(
    DateTime now,
    ThudoWidgetConfig config,
  ) {
    final nowMs = now.millisecondsSinceEpoch;
    final dayMs = const Duration(days: 1).inMilliseconds;
    final hourMs = const Duration(hours: 1).inMilliseconds;
    return ThudoWidgetSnapshot(
      generatedAtMs: nowMs - 2 * 60 * 1000,
      authState: ThudoWidgetAuthState.authenticated,
      accountLabel: '2024010888',
      semesterLabel: '2026-2027 秋季学期',
      currentWeek: 11,
      weekCount: 16,
      semesterFirstDayMs: nowMs - 72 * dayMs,
      semesterLastDayMs: nowMs + 40 * dayMs,
      config: config,
      schedule: ThudoWidgetScheduleSection(
        fetchedAtMs: nowMs - 2 * 60 * 1000,
        events: [
          ThudoWidgetScheduleEvent(
            id: 'sample-c1',
            title: '高等微积分 (1)',
            location: '六教 6A201',
            startLabel: '09:50',
            endLabel: '12:15',
            startsAtMs: nowMs - 35 * 60 * 1000,
            endsAtMs: nowMs + 65 * 60 * 1000,
            kind: 'course',
            accentHex: '#7A2E8A',
          ),
          ThudoWidgetScheduleEvent(
            id: 'sample-c2',
            title: '数据结构与算法',
            location: '三教 3201',
            startLabel: '13:30',
            endLabel: '15:05',
            startsAtMs: nowMs + 2 * hourMs,
            endsAtMs: nowMs + 4 * hourMs,
            kind: 'course',
            accentHex: '#0EA5E9',
          ),
          ThudoWidgetScheduleEvent(
            id: 'sample-e1',
            title: '线性代数 期末考试',
            location: '主楼后厅 102',
            startLabel: '09:00',
            endLabel: '11:00',
            startsAtMs: nowMs + 4 * dayMs,
            endsAtMs: nowMs + 4 * dayMs + 2 * hourMs,
            kind: 'exam',
            accentHex: '#EF4444',
          ),
          ThudoWidgetScheduleEvent(
            id: 'sample-e2',
            title: '大学物理 (2) 期末考试',
            location: '四教 4302',
            startLabel: '14:00',
            endLabel: '16:00',
            startsAtMs: nowMs + 8 * dayMs,
            endsAtMs: nowMs + 8 * dayMs + 2 * hourMs,
            kind: 'exam',
            accentHex: '#F59E0B',
          ),
        ],
      ),
      todos: ThudoWidgetTodosSection(
        fetchedAtMs: nowMs - 2 * 60 * 1000,
        pendingCount: 4,
        items: [
          ThudoWidgetTodoItem(
            title: 'Lab 4 实验报告提交',
            description: '操作系统',
            dueAtMs: nowMs + 6 * hourMs,
            dueLabel: '今天 23:59',
          ),
          ThudoWidgetTodoItem(
            title: '第 11 周习题课作业',
            description: '高等微积分',
            dueAtMs: nowMs + 30 * hourMs,
            dueLabel: '明天 20:00',
          ),
          ThudoWidgetTodoItem(
            title: '课程项目开题 PPT',
            description: '软件工程',
            dueAtMs: nowMs + 4 * dayMs,
            dueLabel: '周五 18:00',
          ),
        ],
      ),
      campusStatus: ThudoWidgetCampusStatusSection(
        fetchedAtMs: nowMs - 4 * 60 * 1000,
        campusCardBalance: 168.40,
        electricityRemain: 42.5,
        electricityLow: false,
        libraryBooking: ThudoWidgetLibraryBooking(
          title: '北馆 3F-088',
          status: '已预约',
          startsAtMs: nowMs + 30 * 60 * 1000,
          endsAtMs: nowMs + 3 * hourMs,
          checkInDeadlineMs: nowMs + 45 * 60 * 1000,
        ),
        thosPendingCount: 1,
      ),
      laundry: ThudoWidgetLaundrySection(
        fetchedAtMs: nowMs - 3 * 60 * 1000,
        buildingName: '紫荆 1 号楼',
        freeWashers: 5,
        totalWashers: 8,
        freeDryers: 2,
        totalDryers: 4,
      ),
      tunet: ThudoWidgetTunetSection(
        fetchedAtMs: nowMs - 5 * 60 * 1000,
        usedGb: 28.4,
        freeQuotaGb: 50.0,
        balanceYuan: 46.80,
        onlineDevices: 3,
      ),
      learnUpdates: ThudoWidgetLearnUpdatesSection(
        fetchedAtMs: nowMs - 6 * 60 * 1000,
        unreadCount: 3,
        items: [
          ThudoWidgetLearnUpdateItem(
            id: 'sample-l1',
            courseName: '操作系统',
            title: 'Lab 4 测试脚本已更新',
            kind: 'homework',
            publishedAtMs: nowMs - 25 * 60 * 1000,
          ),
          ThudoWidgetLearnUpdateItem(
            id: 'sample-l2',
            courseName: '数据结构',
            title: '第 11 讲 红黑树与 B 树课件.pdf',
            kind: 'file',
            publishedAtMs: nowMs - 2 * hourMs,
          ),
          ThudoWidgetLearnUpdateItem(
            id: 'sample-l3',
            courseName: '高等微积分',
            title: '期中成绩已公布，请查收',
            kind: 'grade',
            publishedAtMs: nowMs - 5 * hourMs,
          ),
        ],
      ),
    );
  }

  Future<void> _handleSyncNow() async {
    await ref
        .read(thudoWidgetCoordinatorProvider.notifier)
        .syncNow(forceRefresh: true);
    if (!mounted) return;
    final error = ref.read(thudoWidgetCoordinatorProvider).lastError;
    if (error != null) {
      showThudoToast(
        context,
        '小组件同步未完成',
        description: error.trim().isNotEmpty ? error : '已保留上次快照，稍后可重试',
        isError: true,
      );
    } else {
      showThudoToast(context, '小组件数据已同步');
    }
  }

  Future<void> _handlePin(ThudoWidgetKind kind) async {
    final ok = await ref
        .read(thudoWidgetCoordinatorProvider.notifier)
        .requestPinWidget(kind);
    if (!mounted) return;
    if (ok) {
      showThudoToast(context, '已请求添加「${kind.title}」', description: '请在系统弹窗中确认');
    } else {
      showThudoToast(
        context,
        '无法直接添加到桌面',
        description: '请长按桌面空白处，从小组件列表手动添加 THUdo',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final coordinatorState = ref.watch(thudoWidgetCoordinatorProvider);
    final config = ref.watch(thudoWidgetConfigProvider);
    final configNotifier = ref.read(thudoWidgetConfigProvider.notifier);
    final now = ref.watch(thudoWidgetClockProvider)();
    final snapshot = coordinatorState.snapshot.copyWith(config: config);
    final theme = Theme.of(context);

    final overallSyncMs =
        coordinatorState.lastSyncedAt?.millisecondsSinceEpoch ??
        (snapshot.generatedAtMs > 0 ? snapshot.generatedAtMs : null);
    final overallFreshness = formatWidgetFreshnessLabel(
      fetchedAtMs: overallSyncMs,
      staleAfterSec: kThudoTodosStaleAfterSec,
      now: now,
    );

    final screenSize = MediaQuery.sizeOf(context);
    final isWide = screenSize.width >= 860;
    final horizontalMargin = isWide ? 40.0 : 24.0;
    final verticalMargin = isWide ? 48.0 : 40.0;
    final dialogMaxWidth = (screenSize.width - horizontalMargin).clamp(
      300.0,
      isWide ? 980.0 : 640.0,
    );
    final dialogMaxHeight = (screenSize.height - verticalMargin).clamp(
      420.0,
      780.0,
    );
    final bodyWidth = (dialogMaxWidth - 40).clamp(
      260.0,
      isWide ? 940.0 : 600.0,
    );
    final bodyHeight = (dialogMaxHeight - 180).clamp(280.0, 590.0);
    final settingsTabIndex = _activeTabIndex > 1 ? 1 : _activeTabIndex;

    return ThudoDialog(
      constraints: BoxConstraints(
        minWidth: 300,
        maxWidth: dialogMaxWidth,
        maxHeight: dialogMaxHeight,
      ),
      title: Row(
        children: [
          Icon(Icons.widgets_outlined, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: ThudoSpacing.xs),
          const Expanded(child: Text('桌面小组件')),
          _FreshnessBadge(
            label: overallFreshness,
            isStale: overallFreshness == '数据已过期',
            isUnset: overallFreshness == '尚未同步',
          ),
        ],
      ),
      subtitle: Text(
        snapshot.accountLabel.isNotEmpty
            ? '当前账号 ${snapshot.accountLabel} · 10 款小组件实时预览与外观定制'
            : '10 款小组件实时预览、外观隐私与刷新策略管理',
      ),
      body: SizedBox(
        width: bodyWidth,
        height: bodyHeight,
        child: isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 11,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.grid_view_rounded,
                              size: 16,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: ThudoSpacing.xs),
                            Text(
                              '组件预览',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: ThudoSpacing.xs),
                            Text(
                              '实时联动右侧配置',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: ThudoSpacing.xs),
                        Expanded(
                          child: _buildPreviewTab(
                            context: context,
                            coordinatorState: coordinatorState,
                            snapshot: snapshot,
                            now: now,
                            isWide: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: ThudoSpacing.md,
                    ),
                    child: VerticalDivider(
                      width: 1,
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  Expanded(
                    flex: 9,
                    child: ThudoTabs(
                      index: settingsTabIndex,
                      onChanged: (idx) => setState(() => _activeTabIndex = idx),
                      expands: true,
                      tabs: [
                        ThudoTabItem(
                          label: '外观与隐私',
                          icon: Icons.palette_outlined,
                          child: _buildAppearanceTab(
                            context: context,
                            config: config,
                            notifier: configNotifier,
                          ),
                        ),
                        ThudoTabItem(
                          label: '内容与刷新',
                          icon: Icons.tune_rounded,
                          child: _buildContentTab(
                            context: context,
                            config: config,
                            notifier: configNotifier,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : ThudoTabs(
                index: _activeTabIndex,
                onChanged: (idx) => setState(() => _activeTabIndex = idx),
                expands: true,
                tabs: [
                  ThudoTabItem(
                    label: '组件预览',
                    icon: Icons.grid_view_rounded,
                    child: _buildPreviewTab(
                      context: context,
                      coordinatorState: coordinatorState,
                      snapshot: snapshot,
                      now: now,
                      isWide: false,
                    ),
                  ),
                  ThudoTabItem(
                    label: '外观与隐私',
                    icon: Icons.palette_outlined,
                    child: _buildAppearanceTab(
                      context: context,
                      config: config,
                      notifier: configNotifier,
                    ),
                  ),
                  ThudoTabItem(
                    label: '内容与刷新',
                    icon: Icons.tune_rounded,
                    child: _buildContentTab(
                      context: context,
                      config: config,
                      notifier: configNotifier,
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ThudoButton(
              variant: FButtonVariant.outline,
              mainAxisSize: MainAxisSize.min,
              onPress: () => Navigator.of(context).maybePop(),
              child: const Text('关闭'),
            ),
            const SizedBox(width: 8),
            ThudoButton(
              variant: FButtonVariant.primary,
              mainAxisSize: MainAxisSize.min,
              prefix: coordinatorState.isSyncing
                  ? const ThudoActivityIndicator(size: 14, label: '正在同步')
                  : const Icon(Icons.sync_rounded, size: 16),
              onPress: coordinatorState.isSyncing ? null : _handleSyncNow,
              child: Text(coordinatorState.isSyncing ? '同步中…' : '立即同步'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPreviewTab({
    required BuildContext context,
    required ThudoWidgetCoordinatorState coordinatorState,
    required ThudoWidgetSnapshot snapshot,
    required DateTime now,
    required bool isWide,
  }) {
    final tokens = ThudoThemeExtension.of(context);
    final isSignedOut =
        snapshot.authState != ThudoWidgetAuthState.authenticated;
    final useSampleData = _useSampleDataOverride ?? isSignedOut;
    final effectiveSnapshot = useSampleData
        ? _buildStudioSampleSnapshot(now, snapshot.config)
        : snapshot;
    final visibleKinds = _selectedKind == null
        ? ThudoWidgetKind.values
        : <ThudoWidgetKind>[_selectedKind!];

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        top: isWide ? ThudoSpacing.xs : ThudoSpacing.sm,
        right: isWide ? 4 : 0,
        bottom: ThudoSpacing.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isSignedOut) ...[
            ThudoAlertBanner(
              destructive: snapshot.authState == ThudoWidgetAuthState.expired,
              icon: Icon(
                snapshot.authState == ThudoWidgetAuthState.signedOut
                    ? Icons.lock_outline_rounded
                    : Icons.info_outline_rounded,
                size: 18,
              ),
              title: Text(_authBannerTitle(snapshot.authState)),
              subtitle: Text(_authBannerSubtitle(snapshot.authState)),
            ),
            const SizedBox(height: ThudoSpacing.md),
          ],
          // Studio Preview Toolbar: Size switcher + Wallpaper toggle + Sample Data toggle
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            borderRadius: ThudoRadius.medium,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    ThudoFilterPill(
                      label: '小 2×2',
                      selected: _previewSize == 'small',
                      expand: false,
                      onPressed: () => setState(() => _previewSize = 'small'),
                    ),
                    ThudoFilterPill(
                      label: '中 4×2',
                      selected: _previewSize == 'medium',
                      expand: false,
                      onPressed: () => setState(() => _previewSize = 'medium'),
                    ),
                    ThudoFilterPill(
                      label: '大 4×4',
                      selected: _previewSize == 'large',
                      expand: false,
                      onPressed: () => setState(() => _previewSize = 'large'),
                    ),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.xs),
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    ThudoFilterPill(
                      label: _darkWallpaper ? '深色壁纸' : '浅色壁纸',
                      selected: _darkWallpaper,
                      expand: false,
                      onPressed: () =>
                          setState(() => _darkWallpaper = !_darkWallpaper),
                    ),
                    ThudoFilterPill(
                      label: '示例数据',
                      selected: useSampleData,
                      expand: false,
                      onPressed: () => setState(
                        () => _useSampleDataOverride = !useSampleData,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.sm),
          Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
              ThudoFilterPill(
                label: '全部 (${ThudoWidgetKind.values.length})',
                selected: _selectedKind == null,
                expand: false,
                onPressed: () => setState(() => _selectedKind = null),
              ),
              for (final kind in ThudoWidgetKind.values)
                ThudoFilterPill(
                  label: kind.title,
                  selected: _selectedKind == kind,
                  expand: false,
                  onPressed: () => setState(() => _selectedKind = kind),
                ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.sm),
          _DesktopWallpaperStage(
            darkWallpaper: _darkWallpaper,
            isWide: isWide,
            child: ThudoAnimatedSwitcher(
              duration: ThudoMotion.normal,
              alignment: Alignment.topCenter,
              child: KeyedSubtree(
                key: ValueKey<String>(
                  'preview-$_previewSize-${_selectedKind?.name ?? 'all'}',
                ),
                child: _previewSize == 'small'
                    ? Center(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: ThudoSpacing.sm,
                          runSpacing: ThudoSpacing.sm,
                          children: [
                            for (final kind in visibleKinds)
                              SizedBox(
                                width: isWide ? 204 : 216,
                                child: _WidgetPreviewCard(
                                  kind: kind,
                                  snapshot: effectiveSnapshot,
                                  now: now,
                                  previewSize: _previewSize,
                                  isSampleData: useSampleData,
                                  pinSupported: coordinatorState.pinSupported,
                                  installedCount: _countInstalled(
                                    coordinatorState.installedWidgets,
                                    kind,
                                  ),
                                  onPin: () => _handlePin(kind),
                                ),
                              ),
                          ],
                        ),
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: _previewSize == 'large' ? 460 : 440,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < visibleKinds.length; i++) ...[
                                _WidgetPreviewCard(
                                  kind: visibleKinds[i],
                                  snapshot: effectiveSnapshot,
                                  now: now,
                                  previewSize: _previewSize,
                                  isSampleData: useSampleData,
                                  pinSupported: coordinatorState.pinSupported,
                                  installedCount: _countInstalled(
                                    coordinatorState.installedWidgets,
                                    visibleKinds[i],
                                  ),
                                  onPin: () => _handlePin(visibleKinds[i]),
                                ),
                                if (i < visibleKinds.length - 1)
                                  const SizedBox(height: ThudoSpacing.sm),
                              ],
                            ],
                          ),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: ThudoSpacing.sm),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(ThudoSpacing.xs),
            borderRadius: ThudoRadius.medium,
            child: ThudoTile(
              prefix: Icon(
                _platformHintIcon(),
                size: 18,
                color: tokens.info,
              ),
              title: Text(_platformHintTitle(coordinatorState.pinSupported)),
              subtitle: Text(
                _platformHintDescription(coordinatorState.pinSupported),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceTab({
    required BuildContext context,
    required ThudoWidgetConfig config,
    required ThudoWidgetConfigController notifier,
  }) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.only(
        top: ThudoSpacing.sm,
        right: 4,
        bottom: ThudoSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(ThudoSpacing.sm),
            borderRadius: ThudoRadius.medium,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SectionLabel(title: '主题风格', subtitle: '控制桌面小组件的底色与对比度'),
                const SizedBox(height: 6),
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    for (final entry in _themeStyleLabels.entries)
                      ThudoFilterPill(
                        label: entry.value,
                        selected: config.themeStyle == entry.key,
                        expand: false,
                        onPressed: () => notifier.setThemeStyle(entry.key),
                      ),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.sm),
                const _SectionLabel(title: '强调色', subtitle: '应用于角标、进度条与高亮时间'),
                const SizedBox(height: 6),
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    for (final entry in _accentPresets.entries)
                      ThudoFilterPill(
                        label: entry.value.label,
                        selected: config.accentPreset == entry.key,
                        expand: false,
                        leading: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: entry.value.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        onPressed: () => notifier.setAccentPreset(entry.key),
                      ),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _SectionLabel(title: '背景不透明度'),
                          const SizedBox(height: 6),
                          Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                              for (final opacity
                                  in ThudoWidgetConfig.allowedBackgroundOpacities)
                                ThudoFilterPill(
                                  label: '$opacity%',
                                  selected: config.backgroundOpacity == opacity,
                                  expand: false,
                                  onPressed: () =>
                                      notifier.setBackgroundOpacity(opacity),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: ThudoSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _SectionLabel(title: '排版密度'),
                          const SizedBox(height: 6),
                          Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                              for (final entry in _densityLabels.entries)
                                ThudoFilterPill(
                                  label: entry.value,
                                  selected: config.density == entry.key,
                                  expand: false,
                                  onPressed: () => notifier.setDensity(entry.key),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.sm),
          Text(
            '隐私与细节展示',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.symmetric(
              horizontal: ThudoSpacing.sm,
              vertical: 10,
            ),
            borderRadius: ThudoRadius.medium,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ThudoCheckbox(
                  value: config.hideSensitiveAmounts,
                  onChanged: notifier.setHideSensitiveAmounts,
                  label: const Text('隐藏敏感金额'),
                  description: const Text('遮罩校园卡余额、电费度数与校园网账户余额'),
                ),
                const SizedBox(height: 6),
                ThudoCheckbox(
                  value: config.showCourseLocation,
                  onChanged: notifier.setShowCourseLocation,
                  label: const Text('显示上课地点'),
                  description: const Text('在课表与概览小组件中显示教学楼与教室'),
                ),
                const SizedBox(height: 6),
                ThudoCheckbox(
                  value: config.showTomorrowPreview,
                  onChanged: notifier.setShowTomorrowPreview,
                  label: const Text('今日无课时预告明日课程'),
                ),
                const SizedBox(height: 6),
                ThudoCheckbox(
                  value: config.showSyncTimestamp,
                  onChanged: notifier.setShowSyncTimestamp,
                  label: const Text('显示数据同步时间'),
                ),
                const SizedBox(height: 6),
                ThudoCheckbox(
                  value: config.showRefreshButton,
                  onChanged: notifier.setShowRefreshButton,
                  label: const Text('显示小组件快捷刷新按钮'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContentTab({
    required BuildContext context,
    required ThudoWidgetConfig config,
    required ThudoWidgetConfigController notifier,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(
        top: ThudoSpacing.sm,
        right: 4,
        bottom: ThudoSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(ThudoSpacing.sm),
            borderRadius: ThudoRadius.medium,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionLabel(
                  title: '校园状态指标 (${config.campusStatusSlots.length}/4)',
                  subtitle: '至少保留 2 项，最多选择 4 项展示在「校园状态」组件中',
                ),
                const SizedBox(height: 6),
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    for (final slot
                        in ThudoWidgetConfig.allowedCampusStatusSlots)
                      ThudoFilterPill(
                        label: _campusSlotLabels[slot] ?? slot,
                        selected: config.campusStatusSlots.contains(slot),
                        expand: false,
                        onPressed: () => notifier.toggleCampusStatusSlot(slot),
                      ),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.sm),
                _SectionLabel(
                  title: '快捷启动入口 (${config.quickLaunchTargets.length}/4)',
                  subtitle: '最多选择 4 个常用功能用于「快捷启动栏」一键直达',
                ),
                const SizedBox(height: 6),
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    for (final target
                        in ThudoWidgetConfig.allowedQuickLaunchTargets)
                      ThudoFilterPill(
                        label: _quickLaunchLabels[target] ?? target,
                        selected: config.quickLaunchTargets.contains(target),
                        expand: false,
                        onPressed: () =>
                            notifier.toggleQuickLaunchTarget(target),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.sm),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(ThudoSpacing.sm),
            borderRadius: ThudoRadius.medium,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SectionLabel(
                  title: 'DDL 紧急提醒窗口',
                  subtitle: '截止前进入高亮状态并触发小组件刷新',
                ),
                const SizedBox(height: 6),
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    for (final hours in ThudoWidgetConfig.allowedDdlUrgentHours)
                      ThudoFilterPill(
                        label: '$hours 小时内',
                        selected: config.ddlUrgentHours == hours,
                        expand: false,
                        onPressed: () => notifier.setDdlUrgentHours(hours),
                      ),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.sm),
                const _SectionLabel(title: '低电费预警阈值'),
                const SizedBox(height: 6),
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    for (final threshold in const [10.0, 20.0, 30.0, 50.0])
                      ThudoFilterPill(
                        label: '< ${threshold.toInt()} 度',
                        selected:
                            (config.electricityLowThreshold - threshold).abs() <
                            0.01,
                        expand: false,
                        onPressed: () =>
                            notifier.setElectricityLowThreshold(threshold),
                      ),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.sm),
                const _SectionLabel(title: '校园卡低余额预警'),
                const SizedBox(height: 6),
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    for (final threshold in const [10.0, 30.0, 50.0, 100.0])
                      ThudoFilterPill(
                        label: '< ¥${threshold.toInt()}',
                        selected:
                            (config.campusCardLowThreshold - threshold).abs() <
                            0.01,
                        expand: false,
                        onPressed: () =>
                            notifier.setCampusCardLowThreshold(threshold),
                      ),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.sm),
                const _SectionLabel(
                  title: '桌面端后台定时刷新',
                  subtitle: 'macOS / Windows / Linux 定时推送频率',
                ),
                const SizedBox(height: 6),
                Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                    for (final minutes
                        in ThudoWidgetConfig.allowedDesktopRefreshMinutes)
                      ThudoFilterPill(
                        label: '每 $minutes 分钟',
                        selected: config.desktopRefreshMinutes == minutes,
                        expand: false,
                        onPressed: () =>
                            notifier.setDesktopRefreshMinutes(minutes),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: ThudoSpacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              prefix: const Icon(Icons.restart_alt_rounded, size: 15),
              onPress: () async {
                await notifier.resetToDefaults();
                if (!context.mounted) return;
                showThudoToast(context, '已恢复小组件默认配置');
              },
              child: const Text('恢复默认设置'),
            ),
          ),
        ],
      ),
    );
  }

  int _countInstalled(List<WidgetsKitInfo> installed, ThudoWidgetKind kind) {
    var count = 0;
    for (final info in installed) {
      if (info.iOSKind == kind.appleKindName ||
          info.androidClassName == kind.androidProviderName ||
          (info.androidClassName?.endsWith(kind.appleKindName) ?? false)) {
        count++;
      }
    }
    return count;
  }

  String _authBannerTitle(ThudoWidgetAuthState authState) => switch (authState) {
    ThudoWidgetAuthState.signedOut => '尚未登录校园账号',
    ThudoWidgetAuthState.expired => '登录会话已过期',
    ThudoWidgetAuthState.secondFactor => '需要完成二次验证',
    ThudoWidgetAuthState.authenticated => '',
  };

  String _authBannerSubtitle(ThudoWidgetAuthState authState) =>
      switch (authState) {
        ThudoWidgetAuthState.signedOut => '退出后已自动清除小组件个人数据，登录后将立即同步。',
        ThudoWidgetAuthState.expired => '小组件当前仅显示最近一次缓存，重新登录后恢复自动刷新。',
        ThudoWidgetAuthState.secondFactor => '请先在应用内完成二次认证以继续同步小组件数据。',
        ThudoWidgetAuthState.authenticated => '',
      };

  IconData _platformHintIcon() {
    if (kIsWeb) return Icons.info_outline_rounded;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => Icons.add_to_home_screen_rounded,
      TargetPlatform.iOS => Icons.phone_iphone_rounded,
      TargetPlatform.macOS => Icons.desktop_mac_rounded,
      TargetPlatform.windows || TargetPlatform.linux => Icons.computer_rounded,
      TargetPlatform.fuchsia => Icons.devices_other_rounded,
    };
  }

  String _platformHintTitle(bool pinSupported) {
    if (kIsWeb) return 'Web 端仅支持预览';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android =>
        pinSupported ? '支持一键添加到 Android 桌面' : '如何添加到 Android 桌面',
      TargetPlatform.iOS => '如何添加到 iOS 主屏幕',
      TargetPlatform.macOS => '如何添加到 macOS 通知中心',
      TargetPlatform.windows || TargetPlatform.linux => '桌面平台说明',
      TargetPlatform.fuchsia => '添加小组件说明',
    };
  }

  String _platformHintDescription(bool pinSupported) {
    if (kIsWeb) return '请在 Android、iOS 或 macOS 客户端中使用原生桌面小组件。';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android =>
        pinSupported
            ? '点击上方任意卡片的「添加到桌面」，或在桌面长按空白处进入小组件列表选择 THUdo。'
            : '在桌面长按空白处，打开「小组件」列表并搜索 THUdo 即可拖放到桌面。',
      TargetPlatform.iOS => '在主屏幕长按空白处，轻点左上角「+」按钮并搜索 THUdo 即可添加。',
      TargetPlatform.macOS => '点击屏幕右上角时间打开通知中心，选择「编辑小组件」并搜索 THUdo。',
      TargetPlatform.windows || TargetPlatform.linux =>
        '当前平台暂不支持系统原生桌面小组件，快照仍会按设定频率定时更新。',
      TargetPlatform.fuchsia => '当前平台暂不支持系统原生小组件。',
    };
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }
}

class _PreviewPalette {
  const _PreviewPalette({
    required this.background,
    this.backgroundGradient,
    required this.surfaceSubtle,
    required this.border,
    required this.foreground,
    required this.mutedForeground,
    required this.accent,
  });

  final Color background;
  final Gradient? backgroundGradient;
  final Color surfaceSubtle;
  final Color border;
  final Color foreground;
  final Color mutedForeground;
  final Color accent;
}

_PreviewPalette _resolvePreviewPalette(
  BuildContext context,
  ThudoWidgetConfig config,
) {
  final theme = Theme.of(context);
  final systemDark = theme.brightness == Brightness.dark;
  final accent = _accentPresets[config.accentPreset]?.color ?? ThudoPalette.brand;
  final alpha = (config.backgroundOpacity / 100.0).clamp(0.8, 1.0);

  return switch (config.themeStyle) {
    'light' => _PreviewPalette(
      background: const Color(0xFFFFFFFF).withValues(alpha: alpha),
      surfaceSubtle: const Color(0xFFF4F4F6).withValues(alpha: alpha),
      border: const Color(0xFFE4E4E7),
      foreground: const Color(0xFF18181B),
      mutedForeground: const Color(0xFF52525B),
      accent: accent,
    ),
    'dark' => _PreviewPalette(
      background: const Color(0xFF18181B).withValues(alpha: alpha),
      surfaceSubtle: const Color(0xFF27272A).withValues(alpha: alpha),
      border: const Color(0xFF3F3F46),
      foreground: const Color(0xFFFAFAFA),
      mutedForeground: const Color(0xFFA1A1AA),
      accent: accent,
    ),
    'tsinghua_purple' => _PreviewPalette(
      background: const Color(0xFF6A1B7A).withValues(alpha: alpha),
      backgroundGradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFF6A1B7A).withValues(alpha: alpha),
          const Color(0xFF4B1158).withValues(alpha: alpha),
        ],
      ),
      surfaceSubtle: const Color(0xFFFFFFFF).withValues(alpha: 0.14),
      border: const Color(0xFFE9D5FF).withValues(alpha: 0.28),
      foreground: const Color(0xFFFFFFFF),
      mutedForeground: const Color(0xFFE9D5FF),
      accent: config.accentPreset == 'purple'
          ? const Color(0xFFE9D5FF)
          : accent,
    ),
    'high_contrast' => _PreviewPalette(
      background: (systemDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF))
          .withValues(alpha: alpha),
      surfaceSubtle: systemDark
          ? const Color(0xFF18181B)
          : const Color(0xFFF4F4F5),
      border: systemDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
      foreground: systemDark
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF000000),
      mutedForeground: systemDark
          ? const Color(0xFFE4E4E7)
          : const Color(0xFF27272A),
      accent: accent,
    ),
    _ => _PreviewPalette(
      background: theme.colorScheme.surface.withValues(alpha: alpha),
      surfaceSubtle: theme.colorScheme.surfaceContainerHighest.withValues(
        alpha: 0.55 * alpha,
      ),
      border: theme.colorScheme.outlineVariant,
      foreground: theme.colorScheme.onSurface,
      mutedForeground: theme.colorScheme.onSurfaceVariant,
      accent: accent,
    ),
  };
}

class _WidgetPreviewCard extends StatelessWidget {
  const _WidgetPreviewCard({
    required this.kind,
    required this.snapshot,
    required this.now,
    required this.previewSize,
    required this.isSampleData,
    required this.pinSupported,
    required this.installedCount,
    required this.onPin,
  });

  final ThudoWidgetKind kind;
  final ThudoWidgetSnapshot snapshot;
  final DateTime now;
  final String previewSize;
  final bool isSampleData;
  final bool pinSupported;
  final int installedCount;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final config = snapshot.config;
    final palette = _resolvePreviewPalette(context, config);
    final freshness = _sectionFreshness();
    final isSmall = previewSize == 'small';
    final isLarge = previewSize == 'large';
    final pad = switch (config.density) {
      'compact' => const EdgeInsets.all(10),
      'relaxed' => const EdgeInsets.all(16),
      _ => ThudoSpacing.compactCard,
    };

    return AnimatedContainer(
      duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
      curve: ThudoMotion.standard,
      constraints: BoxConstraints(
        minHeight: isLarge ? 210 : (isSmall ? 176 : 126),
      ),
      padding: pad,
      decoration: BoxDecoration(
        color: palette.backgroundGradient == null ? palette.background : null,
        gradient: palette.backgroundGradient,
        borderRadius: ThudoRadius.large,
        border: Border.all(
          color: palette.border,
          width: config.themeStyle == 'high_contrast' ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(_kindIcon(), size: 17, color: palette.accent),
              const SizedBox(width: ThudoSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: palette.foreground,
                      ),
                    ),
                    if (!isSmall)
                      Text(
                        kind.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.mutedForeground,
                        ),
                      ),
                  ],
                ),
              ),
              if (isSampleData) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.accent.withValues(alpha: 0.16),
                    borderRadius: ThudoRadius.pillRadius,
                  ),
                  child: Text(
                    '示例数据',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.accent,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              if (installedCount > 0 && !isSmall) ...[
                _InstalledBadge(count: installedCount, accent: palette.accent),
                const SizedBox(width: ThudoSpacing.xs),
              ],
              if (config.showSyncTimestamp && !isSmall)
                _FreshnessBadge(
                  label: freshness,
                  isStale: freshness == '数据已过期',
                  isUnset: freshness == '尚未同步',
                ),
              if (config.showRefreshButton) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.refresh_rounded,
                  size: 15,
                  color: palette.mutedForeground,
                ),
              ],
            ],
          ),
          const SizedBox(height: ThudoSpacing.sm),
          Divider(height: 1, color: palette.border),
          const SizedBox(height: ThudoSpacing.sm),
          _buildPreviewBody(context, palette),
          if (pinSupported) ...[
            const SizedBox(height: ThudoSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                prefix: const Icon(Icons.add_to_home_screen_rounded, size: 15),
                onPress: onPin,
                child: const Text('添加到桌面'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  IconData _kindIcon() => switch (kind) {
    ThudoWidgetKind.schedule => Icons.calendar_today_rounded,
    ThudoWidgetKind.todos => Icons.checklist_rounded,
    ThudoWidgetKind.campusStatus => Icons.account_balance_wallet_outlined,
    ThudoWidgetKind.overview => Icons.dashboard_outlined,
    ThudoWidgetKind.exam => Icons.timer_outlined,
    ThudoWidgetKind.termProgress => Icons.timelapse_rounded,
    ThudoWidgetKind.laundry => Icons.local_laundry_service_outlined,
    ThudoWidgetKind.tunet => Icons.wifi_rounded,
    ThudoWidgetKind.learnUpdates => Icons.school_outlined,
    ThudoWidgetKind.quickLaunch => Icons.bolt_rounded,
  };

  String _sectionFreshness() => switch (kind) {
    ThudoWidgetKind.schedule || ThudoWidgetKind.exam =>
      formatWidgetFreshnessLabel(
        fetchedAtMs: snapshot.schedule.fetchedAtMs,
        staleAfterSec: snapshot.schedule.staleAfterSec,
        now: now,
      ),
    ThudoWidgetKind.todos => formatWidgetFreshnessLabel(
      fetchedAtMs: snapshot.todos.fetchedAtMs,
      staleAfterSec: snapshot.todos.staleAfterSec,
      now: now,
    ),
    ThudoWidgetKind.campusStatus => formatWidgetFreshnessLabel(
      fetchedAtMs: snapshot.campusStatus.fetchedAtMs,
      staleAfterSec: snapshot.campusStatus.staleAfterSec,
      now: now,
    ),
    ThudoWidgetKind.laundry => formatWidgetFreshnessLabel(
      fetchedAtMs: snapshot.laundry.fetchedAtMs,
      staleAfterSec: snapshot.laundry.staleAfterSec,
      now: now,
    ),
    ThudoWidgetKind.tunet => formatWidgetFreshnessLabel(
      fetchedAtMs: snapshot.tunet.fetchedAtMs,
      staleAfterSec: snapshot.tunet.staleAfterSec,
      now: now,
    ),
    ThudoWidgetKind.learnUpdates => formatWidgetFreshnessLabel(
      fetchedAtMs: snapshot.learnUpdates.fetchedAtMs,
      staleAfterSec: snapshot.learnUpdates.staleAfterSec,
      now: now,
    ),
    ThudoWidgetKind.overview ||
    ThudoWidgetKind.termProgress ||
    ThudoWidgetKind.quickLaunch => formatWidgetFreshnessLabel(
      fetchedAtMs: snapshot.generatedAtMs,
      staleAfterSec: kThudoTodosStaleAfterSec,
      now: now,
    ),
  };

  Widget _buildPreviewBody(BuildContext context, _PreviewPalette palette) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final config = snapshot.config;
    final nowMs = now.millisecondsSinceEpoch;
    final masked = config.hideSensitiveAmounts;

    if (kind == ThudoWidgetKind.quickLaunch) {
      final targets = config.quickLaunchTargets.take(4).toList();
      return Row(
        children: [
          for (var i = 0; i < targets.length; i++) ...[
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: palette.surfaceSubtle,
                  borderRadius: ThudoRadius.medium,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: _quickLaunchSemanticColor(
                          targets[i],
                          palette,
                          tokens,
                        ).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        _quickLaunchIcons[targets[i]] ??
                            Icons.open_in_new_rounded,
                        size: 16,
                        color: _quickLaunchSemanticColor(
                          targets[i],
                          palette,
                          tokens,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _quickLaunchLabels[targets[i]] ?? targets[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.foreground,
                        fontWeight: FontWeight.w600,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (i < targets.length - 1) const SizedBox(width: 6),
          ],
        ],
      );
    }

    if (snapshot.authState == ThudoWidgetAuthState.signedOut) {
      return Text(
        '登录后显示实时校园信息',
        style: theme.textTheme.bodySmall?.copyWith(
          color: palette.mutedForeground,
        ),
      );
    }

    switch (kind) {
      case ThudoWidgetKind.schedule:
        if (snapshot.schedule.fetchedAtMs <= 0 ||
            snapshot.schedule.source == ThudoWidgetDataSource.unavailable) {
          return Text(
            '正在同步课表，稍后自动刷新',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        final upcoming = snapshot.schedule.events
            .where(
              (e) =>
                  e.endsAtMs > nowMs &&
                  e.kind != 'exam' &&
                  e.kind != 'deadline' &&
                  e.kind != 'reminder',
            )
            .take(3)
            .toList();
        if (upcoming.isEmpty) {
          return Text(
            config.showTomorrowPreview ? '今日暂无后续课程，已就绪明日预告' : '今日暂无后续课程安排',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < upcoming.length; i++) ...[
              _SchedulePreviewRow(
                event: upcoming[i],
                nowMs: nowMs,
                palette: palette,
                showLocation: config.showCourseLocation,
              ),
              if (i < upcoming.length - 1)
                const SizedBox(height: ThudoSpacing.xs),
            ],
          ],
        );

      case ThudoWidgetKind.todos:
        if (snapshot.todos.fetchedAtMs <= 0 ||
            snapshot.todos.source == ThudoWidgetDataSource.unavailable) {
          return Text(
            '正在同步待办 DDL，稍后自动刷新',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        final upcomingItems = snapshot.todos.items
            .where((t) => !t.isCompleted && (!t.hasDeadline || t.dueAtMs > nowMs))
            .toList()
          ..sort((a, b) {
            if (a.hasDeadline != b.hasDeadline) {
              return a.hasDeadline ? -1 : 1;
            }
            return a.dueAtMs.compareTo(b.dueAtMs);
          });
        final overdueCountTotal = snapshot.todos.items
            .where((t) => !t.isCompleted && t.hasDeadline && t.dueAtMs <= nowMs)
            .length;
        final pending = upcomingItems
            .take(previewSize == 'large' ? 5 : (previewSize == 'small' ? 2 : 3))
            .toList();
        if (pending.isEmpty) {
          return Text(
            overdueCountTotal > 0
                ? '暂无未过期待办（另有 $overdueCountTotal 项已过期）'
                : (snapshot.todos.pendingCount > 0
                      ? '还有 ${snapshot.todos.pendingCount} 项待办待同步'
                      : '当前没有未完成待办'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        final urgentCutoffMs = nowMs + config.ddlUrgentHours * 3600 * 1000;
        var urgentCount = 0.0;
        var upcomingCount = 0.0;
        for (final t in upcomingItems) {
          if (t.hasDeadline && t.dueAtMs <= urgentCutoffMs) {
            urgentCount += 1;
          } else {
            upcomingCount += 1;
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StudioSegmentedBar(
              segments: [
                (urgentCount, tokens.warning),
                (upcomingCount, palette.accent),
              ],
              trackColor: palette.border,
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < pending.length; i++) ...[
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: pending[i].hasDeadline &&
                              pending[i].dueAtMs <= urgentCutoffMs
                          ? tokens.danger
                          : palette.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: ThudoSpacing.xs),
                  Expanded(
                    child: Text(
                      pending[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: palette.foreground,
                      ),
                    ),
                  ),
                  const SizedBox(width: ThudoSpacing.xs),
                  Text(
                    pending[i].dueLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: pending[i].hasDeadline &&
                              pending[i].dueAtMs <= urgentCutoffMs
                          ? tokens.danger
                          : palette.mutedForeground,
                    ),
                  ),
                ],
              ),
              if (i < pending.length - 1) const SizedBox(height: 6),
            ],
          ],
        );

      case ThudoWidgetKind.campusStatus:
        return _buildCampusStatusPreview(
          context: context,
          palette: palette,
          tokens: tokens,
          masked: masked,
        );

      case ThudoWidgetKind.overview:
        final nextEvent = snapshot.schedule.events
            .where(
              (e) =>
                  e.endsAtMs > nowMs &&
                  e.kind != 'deadline' &&
                  e.kind != 'reminder',
            )
            .firstOrNull;
        final weekText =
            snapshot.currentWeek != null && snapshot.weekCount != null
            ? '第 ${snapshot.currentWeek}/${snapshot.weekCount} 周'
            : snapshot.semesterLabel;
        final cardLabel = snapshot.campusStatus.campusCardBalance != null
            ? (masked
                  ? ' · 校园卡 ••••'
                  : ' · 校园卡 ¥${snapshot.campusStatus.campusCardBalance!.toStringAsFixed(2)}')
            : '';
        final elecLabel = snapshot.campusStatus.electricityRemain != null
            ? (masked
                  ? ' · 电费 ••••'
                  : ' · 电费 ${snapshot.campusStatus.electricityRemain!.toStringAsFixed(1)}')
            : '';
        final upcomingCount = snapshot.todos.items
            .where((t) => !t.isCompleted && (!t.hasDeadline || t.dueAtMs > nowMs))
            .length;
        final expiredSinceSync = snapshot.todos.items
            .where((t) => !t.isCompleted && t.hasDeadline && t.dueAtMs <= nowMs)
            .length;
        final adjustedPending = snapshot.todos.pendingCount - expiredSinceSync;
        final activeTodoCount = upcomingCount > adjustedPending
            ? upcomingCount
            : (adjustedPending > 0 ? adjustedPending : 0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (weekText.isNotEmpty)
              Text(
                weekText,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: palette.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              nextEvent != null
                  ? '下节：${nextEvent.startLabel} ${nextEvent.title}'
                  : '今日暂无后续课程',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
                color: palette.foreground,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '待办 $activeTodoCount 项$cardLabel$elecLabel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.mutedForeground,
              ),
            ),
          ],
        );

      case ThudoWidgetKind.exam:
        final exams = snapshot.schedule.events
            .where((e) => e.kind == 'exam' && e.endsAtMs > nowMs)
            .take(previewSize == 'small' ? 1 : 2)
            .toList();
        if (exams.isEmpty) {
          return Text(
            '近期暂无考试安排',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        final first = exams.first;
        final examDate = campusWallTime(
          DateTime.fromMillisecondsSinceEpoch(first.startsAtMs, isUtc: true),
        );
        final diffDays = ((first.startsAtMs - nowMs) / (24 * 3600 * 1000)).ceil();
        final badgeColor = diffDays <= 1
            ? tokens.danger
            : (diffDays <= 5 ? tokens.warning : palette.accent);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _StudioTearOffCalendarBadge(
                  monthText: '${examDate.month}月',
                  dayText: '${examDate.day}',
                  headerColor: badgeColor,
                  palette: palette,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              first.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: palette.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _formatExamCountdown(first.startsAtMs, nowMs),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: badgeColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        config.showCourseLocation && first.location.isNotEmpty
                            ? '${first.startLabel}-${first.endLabel} · ${first.location}'
                            : '${first.startLabel}-${first.endLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (exams.length > 1) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      exams[1].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.foreground,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    _formatExamCountdown(exams[1].startsAtMs, nowMs),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.mutedForeground,
                    ),
                  ),
                ],
              ),
            ],
          ],
        );

      case ThudoWidgetKind.termProgress:
        final currentWeek = snapshot.currentWeek;
        final weekCount = snapshot.weekCount;
        final progress =
            (currentWeek != null && weekCount != null && weekCount > 0)
            ? (currentWeek / weekCount).clamp(0.0, 1.0)
            : 0.0;
        final pct = (progress * 100).round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 44,
                  height: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(44, 44),
                        painter: _StudioArcGaugePainter(
                          progress: progress,
                          sweepDegrees: 360,
                          strokeWidth: 5,
                          fillColor: palette.accent,
                          trackColor: palette.border,
                        ),
                      ),
                      Text(
                        '$pct%',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.foreground,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentWeek != null && weekCount != null
                            ? '第 $currentWeek 周 / 共 $weekCount 周'
                            : '待同步校历',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: palette.foreground,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        snapshot.semesterLabel.isNotEmpty
                            ? snapshot.semesterLabel
                            : '当前学期',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _StudioDotMatrix(
              activeCount: currentWeek ?? 0,
              totalCount: weekCount ?? 16,
              activeColor: palette.accent,
              inactiveColor: palette.border,
              maxPerRow: 8,
              capThreshold: 24,
            ),
          ],
        );

      case ThudoWidgetKind.laundry:
        final laundry = snapshot.laundry;
        if (laundry.fetchedAtMs <= 0) {
          return Text(
            laundry.buildingName.isNotEmpty
                ? '${laundry.buildingName} · 等待刷新洗衣机状态'
                : '请先在宿舍洗衣页选择宿舍楼',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        final washerColor = laundry.freeWashers > 0
            ? tokens.success
            : tokens.warning;
        final dryerColor = laundry.freeDryers > 0
            ? tokens.info
            : tokens.warning;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (laundry.buildingName.isNotEmpty)
              Text(
                laundry.buildingName,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: palette.mutedForeground,
                ),
              ),
            const SizedBox(height: 5),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: palette.surfaceSubtle,
                      borderRadius: ThudoRadius.medium,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '洗衣机 ${laundry.freeWashers}/${laundry.totalWashers}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: washerColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 5),
                        _StudioDotMatrix(
                          activeCount: laundry.freeWashers,
                          totalCount: laundry.totalWashers,
                          activeColor: washerColor,
                          inactiveColor: palette.border,
                        ),
                      ],
                    ),
                  ),
                ),
                if (previewSize != 'small') ...[
                  const SizedBox(width: ThudoSpacing.xs),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: palette.surfaceSubtle,
                        borderRadius: ThudoRadius.medium,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '烘干机 ${laundry.freeDryers}/${laundry.totalDryers}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: dryerColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          _StudioDotMatrix(
                            activeCount: laundry.freeDryers,
                            totalCount: laundry.totalDryers,
                            activeColor: dryerColor,
                            inactiveColor: palette.border,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (laundry.freeWashers == 0 &&
                laundry.soonestFreeMinutes != null &&
                laundry.soonestFreeMinutes! > 0) ...[
              const SizedBox(height: 4),
              Text(
                '全部使用中 · 约 ${laundry.soonestFreeMinutes}m 后空闲',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: palette.mutedForeground,
                ),
              ),
            ],
          ],
        );

      case ThudoWidgetKind.tunet:
        final tunet = snapshot.tunet;
        if (tunet.fetchedAtMs <= 0) {
          return Text(
            '校园网流量尚未同步',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        final quota = tunet.freeQuotaGb;
        final used = tunet.usedGb ?? 0.0;
        final ratio = (quota != null && quota > 0)
            ? (used / quota).clamp(0.0, 1.0)
            : 0.0;
        final isOver = quota != null && used > quota;
        final gaugeColor = isOver
            ? tokens.danger
            : (ratio >= 0.85 ? tokens.warning : palette.accent);
        final balanceText = tunet.balanceYuan == null
            ? '未同步'
            : (masked ? '••••' : '¥${tunet.balanceYuan!.toStringAsFixed(2)}');
        return Row(
          children: [
            SizedBox(
              width: 82,
              height: 46,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  CustomPaint(
                    size: const Size(82, 46),
                    painter: _StudioArcGaugePainter(
                      progress: ratio,
                      sweepDegrees: 180,
                      strokeWidth: 7,
                      fillColor: gaugeColor,
                      trackColor: palette.border,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '${used.toStringAsFixed(1)}G',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    quota != null
                        ? '免费额度 ${quota.toStringAsFixed(0)} GB'
                        : '免费额度未同步',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.mutedForeground,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(
                        (tunet.balanceYuan ?? 0) > 0.005
                            ? '余额 $balanceText'
                            : '校园网免费',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.foreground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (tunet.onlineDevices != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '${tunet.onlineDevices} 台在线',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: tokens.success,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        );

      case ThudoWidgetKind.learnUpdates:
        final learn = snapshot.learnUpdates;
        if (learn.items.isEmpty) {
          return Text(
            learn.unreadCount > 0
                ? '有 ${learn.unreadCount} 条未读学堂动态'
                : '网络学堂暂无最新动态',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        var hwCount = 0.0;
        var fileCount = 0.0;
        var noticeCount = 0.0;
        for (final item in learn.items) {
          switch (item.kind.toLowerCase()) {
            case 'homework':
            case 'assignment':
            case 'ddl':
              hwCount += 1;
            case 'file':
            case 'document':
            case 'courseware':
              fileCount += 1;
            default:
              noticeCount += 1;
          }
        }
        final shown = learn.items
            .take(previewSize == 'large' ? 4 : (previewSize == 'small' ? 1 : 2))
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StudioSegmentedBar(
              segments: [
                (hwCount, tokens.warning),
                (fileCount, tokens.info),
                (noticeCount, palette.accent),
              ],
              trackColor: palette.border,
            ),
            const SizedBox(height: 7),
            for (var i = 0; i < shown.length; i++) ...[
              Opacity(
                opacity: i >= learn.unreadCount ? 0.72 : 1.0,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${shown[i].courseName} · ${shown[i].title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.foreground,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (i < shown.length - 1) const SizedBox(height: 4),
            ],
          ],
        );

      case ThudoWidgetKind.quickLaunch:
        return const SizedBox.shrink();
    }
  }

  Widget _buildCampusStatusPreview({
    required BuildContext context,
    required _PreviewPalette palette,
    required ThudoThemeExtension tokens,
    required bool masked,
  }) {
    final status = snapshot.campusStatus;
    final slots = snapshot.config.campusStatusSlots;
    final chips = <Widget>[];
    for (final slot in slots) {
      switch (slot) {
        case 'campus_card':
          final cardLow =
              status.campusCardBalance != null &&
              status.campusCardBalance! <
                  snapshot.config.campusCardLowThreshold;
          chips.add(
            _StatusMetricChip(
              label: cardLow ? '校园卡偏低' : '校园卡',
              value: status.campusCardBalance == null
                  ? '未同步'
                  : (masked
                        ? '••••'
                        : '¥${status.campusCardBalance!.toStringAsFixed(2)}'),
              accentColor: cardLow ? tokens.warning : palette.accent,
              palette: palette,
            ),
          );
        case 'electricity':
          chips.add(
            _StatusMetricChip(
              label: status.electricityLow ? '电费偏低' : '宿舍电费',
              value: status.electricityRemain == null
                  ? '未同步'
                  : (masked
                        ? '••••'
                        : status.electricityRemain!.toStringAsFixed(1)),
              accentColor: status.electricityLow
                  ? tokens.warning
                  : tokens.success,
              palette: palette,
            ),
          );
        case 'library':
          final booking = status.libraryBooking;
          chips.add(
            _StatusMetricChip(
              label: '图书馆',
              value: booking == null ? '无预约' : booking.title,
              accentColor: palette.accent,
              palette: palette,
            ),
          );
        case 'tunet':
          chips.add(
            _StatusMetricChip(
              label: '校园网',
              value: snapshot.tunet.usedGb == null
                  ? '未同步'
                  : '${snapshot.tunet.usedGb!.toStringAsFixed(1)} GB',
              accentColor: palette.accent,
              palette: palette,
            ),
          );
        case 'laundry':
          chips.add(
            _StatusMetricChip(
              label: '洗衣机',
              value: snapshot.laundry.fetchedAtMs <= 0
                  ? '未同步'
                  : '${snapshot.laundry.freeWashers} 台空闲',
              accentColor: tokens.success,
              palette: palette,
            ),
          );
        case 'thos':
          chips.add(
            _StatusMetricChip(
              label: '服务大厅',
              value: status.thosPendingCount == null
                  ? '未同步'
                  : '${status.thosPendingCount} 项待办',
              accentColor: palette.accent,
              palette: palette,
            ),
          );
      }
    }

    return Wrap(
      spacing: ThudoSpacing.xs,
      runSpacing: ThudoSpacing.xs,
      children: [
        for (final chip in chips) SizedBox(width: 132, child: chip),
      ],
    );
  }

  String _formatExamCountdown(int startsAtMs, int nowMs) {
    final diffMs = startsAtMs - nowMs;
    if (diffMs <= 0) return '进行中';
    final totalMinutes = (diffMs / (60 * 1000)).ceil();
    if (totalMinutes < 60) return '${totalMinutes}m后';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (hours < 24) {
      return mins == 0 ? '${hours}h后' : '${hours}h${mins}m后';
    }
    final days = (hours / 24).ceil();
    return '$days天后';
  }
}

class _SchedulePreviewRow extends StatelessWidget {
  const _SchedulePreviewRow({
    required this.event,
    required this.nowMs,
    required this.palette,
    required this.showLocation,
  });

  final ThudoWidgetScheduleEvent event;
  final int nowMs;
  final _PreviewPalette palette;
  final bool showLocation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _parseHexColor(event.accentHex) ?? palette.accent;
    final isCurrent = event.startsAtMs <= nowMs && event.endsAtMs > nowMs;
    return Row(
      children: [
        Container(
          width: 3,
          height: 28,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: ThudoRadius.pillRadius,
          ),
        ),
        const SizedBox(width: ThudoSpacing.xs),
        SizedBox(
          width: 44,
          child: Text(
            event.startLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: isCurrent ? palette.accent : palette.mutedForeground,
            ),
          ),
        ),
        Expanded(
          child: Text(
            event.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
              color: palette.foreground,
            ),
          ),
        ),
        if (showLocation && event.location.isNotEmpty) ...[
          const SizedBox(width: ThudoSpacing.xs),
          Text(
            event.location,
            style: theme.textTheme.labelSmall?.copyWith(
              color: palette.mutedForeground,
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusMetricChip extends StatelessWidget {
  const _StatusMetricChip({
    required this.label,
    required this.value,
    required this.accentColor,
    required this.palette,
  });

  final String label;
  final String value;
  final Color accentColor;
  final _PreviewPalette palette;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: ThudoSpacing.sm,
        vertical: ThudoSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: palette.surfaceSubtle,
        borderRadius: ThudoRadius.medium,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: palette.mutedForeground,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              color: accentColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _FreshnessBadge extends StatelessWidget {
  const _FreshnessBadge({
    required this.label,
    required this.isStale,
    required this.isUnset,
  });

  final String label;
  final bool isStale;
  final bool isUnset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final fg = isStale
        ? tokens.warning
        : isUnset
        ? theme.colorScheme.onSurfaceVariant
        : tokens.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.12),
        borderRadius: ThudoRadius.pillRadius,
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _InstalledBadge extends StatelessWidget {
  const _InstalledBadge({required this.count, required this.accent});

  final int count;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: ThudoRadius.pillRadius,
      ),
      child: Text(
        '已添加 $count',
        style: theme.textTheme.labelSmall?.copyWith(
          color: accent,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

Color? _parseHexColor(String hex) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length != 6) return null;
  final value = int.tryParse(cleaned, radix: 16);
  if (value == null) return null;
  return Color(0xFF000000 | value);
}

const Map<String, String> _themeStyleLabels = {
  'system': '跟随系统',
  'light': '浅色',
  'dark': '深色',
  'tsinghua_purple': '清华紫',
  'high_contrast': '高对比度',
};

const Map<String, ({String label, Color color})> _accentPresets = {
  'purple': (label: '清华紫', color: Color(0xFF6A1B7A)),
  'cyan': (label: '青蓝', color: Color(0xFF0891B2)),
  'green': (label: '翠绿', color: Color(0xFF059669)),
  'amber': (label: '琥珀', color: Color(0xFFD97706)),
  'slate': (label: '石板灰', color: Color(0xFF475569)),
};

const Map<String, String> _densityLabels = {
  'compact': '紧凑',
  'standard': '标准',
  'relaxed': '宽松',
};

const Map<String, String> _campusSlotLabels = {
  'electricity': '宿舍电费',
  'campus_card': '校园卡',
  'library': '图书馆',
  'tunet': '校园网',
  'laundry': '洗衣机',
  'thos': '服务大厅',
};

const Map<String, String> _quickLaunchLabels = {
  'schedule': '今日课表',
  'todos': '待办 DDL',
  'library': '图书馆',
  'classrooms': '空教室',
  'laundry': '洗衣机',
  'electricity': '宿舍电费',
  'learn': '网络学堂',
  'tunet': '校园网',
  'campus_card': '校园卡',
};

const Map<String, IconData> _quickLaunchIcons = {
  'schedule': Icons.calendar_today_rounded,
  'todos': Icons.checklist_rounded,
  'library': Icons.local_library_outlined,
  'classrooms': Icons.meeting_room_outlined,
  'laundry': Icons.local_laundry_service_outlined,
  'electricity': Icons.bolt_rounded,
  'learn': Icons.school_outlined,
  'tunet': Icons.wifi_rounded,
  'campus_card': Icons.credit_card_rounded,
};

Color _quickLaunchSemanticColor(
  String target,
  _PreviewPalette palette,
  ThudoThemeExtension tokens,
) {
  return switch (target) {
    'todos' => tokens.danger,
    'library' || 'tunet' => tokens.success,
    'electricity' || 'campus_card' => tokens.warning,
    'classrooms' || 'laundry' => tokens.info,
    _ => palette.accent,
  };
}

class _DesktopWallpaperStage extends StatelessWidget {
  const _DesktopWallpaperStage({
    required this.darkWallpaper,
    required this.isWide,
    required this.child,
  });

  final bool darkWallpaper;
  final bool isWide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gradient = darkWallpaper
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF141226),
              Color(0xFF23173B),
              Color(0xFF102033),
            ],
          )
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFEDE7F6),
              Color(0xFFE3F2FD),
              Color(0xFFF3E5F5),
            ],
          );

    return ClipRRect(
      borderRadius: ThudoRadius.large,
      child: Container(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: ThudoRadius.large,
          border: Border.all(
            color: (darkWallpaper ? Colors.white : Colors.black).withValues(
              alpha: darkWallpaper ? 0.12 : 0.07,
            ),
          ),
        ),
        child: CustomPaint(
          painter: _WallpaperGridPainter(darkWallpaper: darkWallpaper),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isWide ? ThudoSpacing.lg : ThudoSpacing.md,
              vertical: isWide ? ThudoSpacing.lg : ThudoSpacing.md,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _WallpaperGridPainter extends CustomPainter {
  const _WallpaperGridPainter({required this.darkWallpaper});

  final bool darkWallpaper;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = (darkWallpaper ? Colors.white : Colors.black).withValues(
        alpha: darkWallpaper ? 0.05 : 0.04,
      )
      ..strokeWidth = 1;
    const step = 24.0;
    for (var x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WallpaperGridPainter oldDelegate) =>
      oldDelegate.darkWallpaper != darkWallpaper;
}

class _StudioArcGaugePainter extends CustomPainter {
  const _StudioArcGaugePainter({
    required this.progress,
    required this.sweepDegrees,
    required this.strokeWidth,
    required this.fillColor,
    required this.trackColor,
  });

  final double progress;
  final double sweepDegrees;
  final double strokeWidth;
  final Color fillColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final clamped = progress.clamp(0.0, 1.0);
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final pad = strokeWidth / 2 + 1;
    if (sweepDegrees <= 185) {
      final diameter = math.min(size.width - pad * 2, (size.height - pad * 2) * 2);
      final rect = Rect.fromLTWH(
        (size.width - diameter) / 2,
        pad,
        diameter,
        diameter,
      );
      canvas.drawArc(rect, math.pi, math.pi, false, trackPaint);
      if (clamped > 0.005) {
        canvas.drawArc(rect, math.pi, math.pi * clamped, false, fillPaint);
      }
    } else {
      final diameter = math.min(size.width, size.height) - pad * 2;
      final rect = Rect.fromCenter(
        center: Offset(size.width / 2, size.height / 2),
        width: diameter,
        height: diameter,
      );
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2, false, trackPaint);
      if (clamped > 0.005) {
        canvas.drawArc(
          rect,
          -math.pi / 2,
          math.pi * 2 * clamped,
          false,
          fillPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StudioArcGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.sweepDegrees != sweepDegrees ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.trackColor != trackColor;
}

class _StudioSegmentedBar extends StatelessWidget {
  const _StudioSegmentedBar({
    required this.segments,
    required this.trackColor,
  });

  final List<(double, Color)> segments;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final nonZero = segments.where((s) => s.$1 > 0).toList();
    if (nonZero.isEmpty) {
      return Container(
        height: 4,
        decoration: BoxDecoration(
          color: trackColor,
          borderRadius: ThudoRadius.pillRadius,
        ),
      );
    }
    return SizedBox(
      height: 4,
      child: Row(
        children: [
          for (var i = 0; i < nonZero.length; i++) ...[
            Expanded(
              flex: math.max(1, (nonZero[i].$1 * 10).round()),
              child: Container(
                decoration: BoxDecoration(
                  color: nonZero[i].$2,
                  borderRadius: ThudoRadius.pillRadius,
                ),
              ),
            ),
            if (i < nonZero.length - 1) const SizedBox(width: 2.5),
          ],
        ],
      ),
    );
  }
}

class _StudioDotMatrix extends StatelessWidget {
  const _StudioDotMatrix({
    required this.activeCount,
    required this.totalCount,
    required this.activeColor,
    required this.inactiveColor,
    this.maxPerRow = 6,
    this.capThreshold = 12,
  });

  final int activeCount;
  final int totalCount;
  final Color activeColor;
  final Color inactiveColor;
  final int maxPerRow;
  final int capThreshold;

  @override
  Widget build(BuildContext context) {
    final safeTotal = math.max(0, totalCount);
    final safeActive = activeCount.clamp(0, safeTotal);
    if (safeTotal == 0) {
      return Container(
        height: 5,
        decoration: BoxDecoration(
          color: inactiveColor,
          borderRadius: ThudoRadius.pillRadius,
        ),
      );
    }
    if (safeTotal > capThreshold) {
      const slots = 10;
      final filled = ((safeActive / safeTotal) * slots).round().clamp(0, slots);
      return Row(
        children: [
          for (var i = 0; i < slots; i++) ...[
            Expanded(
              child: Container(
                height: 5,
                decoration: BoxDecoration(
                  color: i < filled ? activeColor : inactiveColor,
                  borderRadius: ThudoRadius.pillRadius,
                ),
              ),
            ),
            if (i < slots - 1) const SizedBox(width: 2.5),
          ],
        ],
      );
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var i = 0; i < safeTotal; i++)
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: i < safeActive ? activeColor : inactiveColor,
              shape: BoxShape.circle,
            ),
          ),
      ],
    );
  }
}

class _StudioTearOffCalendarBadge extends StatelessWidget {
  const _StudioTearOffCalendarBadge({
    required this.monthText,
    required this.dayText,
    required this.headerColor,
    required this.palette,
  });

  final String monthText;
  final String dayText;
  final Color headerColor;
  final _PreviewPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 48,
      decoration: BoxDecoration(
        color: palette.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: headerColor.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 16,
            width: double.infinity,
            color: headerColor,
            alignment: Alignment.center,
            child: Text(
              monthText,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                dayText,
                style: TextStyle(
                  color: palette.foreground,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
