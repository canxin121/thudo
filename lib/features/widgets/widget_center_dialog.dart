import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgets_kit/widgets_kit.dart';

import '../../core/design_system/thudo_colors.dart';
import '../../core/design_system/thudo_radius.dart';
import '../../core/design_system/thudo_spacing.dart';
import '../../core/design_system/thudo_theme_extension.dart';
import '../../core/widgets/thudo_activity_indicator.dart';
import '../../core/widgets/thudo_forui_primitives.dart';
import '../../core/widgets/thudo_surface.dart';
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
        description: '已保留上次快照，稍后可重试',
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
    final dialogMaxWidth = (screenSize.width - 32).clamp(
      300.0,
      isWide ? 940.0 : 640.0,
    );
    final dialogMaxHeight = (screenSize.height - 48).clamp(420.0, 760.0);
    final bodyWidth = (dialogMaxWidth - 48).clamp(260.0, 892.0);
    final bodyHeight = (dialogMaxHeight - 200).clamp(280.0, 560.0);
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
        ThudoButton(
          variant: FButtonVariant.outline,
          onPress: () => Navigator.of(context).maybePop(),
          child: const Text('关闭'),
        ),
        ThudoButton(
          variant: FButtonVariant.primary,
          prefix: coordinatorState.isSyncing
              ? const ThudoActivityIndicator(size: 14, label: '正在同步')
              : const Icon(Icons.sync_rounded, size: 16),
          onPress: coordinatorState.isSyncing ? null : _handleSyncNow,
          child: Text(coordinatorState.isSyncing ? '同步中…' : '立即同步'),
        ),
      ],
    );
  }

  Widget _buildPreviewTab({
    required BuildContext context,
    required ThudoWidgetCoordinatorState coordinatorState,
    required ThudoWidgetSnapshot snapshot,
    required DateTime now,
  }) {
    final tokens = ThudoThemeExtension.of(context);
    final visibleKinds = _selectedKind == null
        ? ThudoWidgetKind.values
        : <ThudoWidgetKind>[_selectedKind!];

    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: ThudoSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (snapshot.authState != ThudoWidgetAuthState.authenticated) ...[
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
          Wrap(
            spacing: ThudoSpacing.xs,
            runSpacing: ThudoSpacing.xs,
            children: [
              ThudoFilterPill(
                label: '全部 (${ThudoWidgetKind.values.length})',
                selected: _selectedKind == null,
                onPressed: () => setState(() => _selectedKind = null),
              ),
              for (final kind in ThudoWidgetKind.values)
                ThudoFilterPill(
                  label: kind.title,
                  selected: _selectedKind == kind,
                  onPressed: () => setState(() => _selectedKind = kind),
                ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.md),
          for (var i = 0; i < visibleKinds.length; i++) ...[
            _WidgetPreviewCard(
              kind: visibleKinds[i],
              snapshot: snapshot,
              now: now,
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
          const SizedBox(height: ThudoSpacing.md),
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
      padding: const EdgeInsets.only(top: ThudoSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionLabel(title: '主题风格', subtitle: '控制桌面小组件的底色与对比度'),
          const SizedBox(height: ThudoSpacing.xs),
          Wrap(
            spacing: ThudoSpacing.xs,
            runSpacing: ThudoSpacing.xs,
            children: [
              for (final entry in _themeStyleLabels.entries)
                ThudoFilterPill(
                  label: entry.value,
                  selected: config.themeStyle == entry.key,
                  onPressed: () => notifier.setThemeStyle(entry.key),
                ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.md),
          _SectionLabel(title: '强调色', subtitle: '应用于角标、进度条与高亮时间'),
          const SizedBox(height: ThudoSpacing.xs),
          Wrap(
            spacing: ThudoSpacing.xs,
            runSpacing: ThudoSpacing.xs,
            children: [
              for (final entry in _accentPresets.entries)
                ThudoFilterPill(
                  label: entry.value.label,
                  selected: config.accentPreset == entry.key,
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
          const SizedBox(height: ThudoSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionLabel(title: '背景不透明度'),
                    const SizedBox(height: ThudoSpacing.xs),
                    Wrap(
                      spacing: ThudoSpacing.xs,
                      runSpacing: ThudoSpacing.xs,
                      children: [
                        for (final opacity
                            in ThudoWidgetConfig.allowedBackgroundOpacities)
                          ThudoFilterPill(
                            label: '$opacity%',
                            selected: config.backgroundOpacity == opacity,
                            onPressed: () =>
                                notifier.setBackgroundOpacity(opacity),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ThudoSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionLabel(title: '排版密度'),
                    const SizedBox(height: ThudoSpacing.xs),
                    Wrap(
                      spacing: ThudoSpacing.xs,
                      runSpacing: ThudoSpacing.xs,
                      children: [
                        for (final entry in _densityLabels.entries)
                          ThudoFilterPill(
                            label: entry.value,
                            selected: config.density == entry.key,
                            onPressed: () => notifier.setDensity(entry.key),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.md),
          const ThudoDivider(),
          const SizedBox(height: ThudoSpacing.sm),
          Text(
            '隐私与细节展示',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: ThudoSpacing.xs),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(ThudoSpacing.sm),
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
                const SizedBox(height: ThudoSpacing.xs),
                ThudoCheckbox(
                  value: config.showCourseLocation,
                  onChanged: notifier.setShowCourseLocation,
                  label: const Text('显示上课地点'),
                  description: const Text('在课表与概览小组件中显示教学楼与教室'),
                ),
                const SizedBox(height: ThudoSpacing.xs),
                ThudoCheckbox(
                  value: config.showTomorrowPreview,
                  onChanged: notifier.setShowTomorrowPreview,
                  label: const Text('今日无课时预告明日课程'),
                ),
                const SizedBox(height: ThudoSpacing.xs),
                ThudoCheckbox(
                  value: config.showSyncTimestamp,
                  onChanged: notifier.setShowSyncTimestamp,
                  label: const Text('显示数据同步时间'),
                ),
                const SizedBox(height: ThudoSpacing.xs),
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
      padding: const EdgeInsets.only(top: ThudoSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionLabel(
            title: '校园状态指标 (${config.campusStatusSlots.length}/4)',
            subtitle: '至少保留 2 项，最多选择 4 项展示在「校园状态」组件中',
          ),
          const SizedBox(height: ThudoSpacing.xs),
          Wrap(
            spacing: ThudoSpacing.xs,
            runSpacing: ThudoSpacing.xs,
            children: [
              for (final slot in ThudoWidgetConfig.allowedCampusStatusSlots)
                ThudoFilterPill(
                  label: _campusSlotLabels[slot] ?? slot,
                  selected: config.campusStatusSlots.contains(slot),
                  onPressed: () => notifier.toggleCampusStatusSlot(slot),
                ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.md),
          _SectionLabel(
            title: '快捷启动入口 (${config.quickLaunchTargets.length}/4)',
            subtitle: '最多选择 4 个常用功能用于「快捷启动栏」一键直达',
          ),
          const SizedBox(height: ThudoSpacing.xs),
          Wrap(
            spacing: ThudoSpacing.xs,
            runSpacing: ThudoSpacing.xs,
            children: [
              for (final target in ThudoWidgetConfig.allowedQuickLaunchTargets)
                ThudoFilterPill(
                  label: _quickLaunchLabels[target] ?? target,
                  selected: config.quickLaunchTargets.contains(target),
                  onPressed: () => notifier.toggleQuickLaunchTarget(target),
                ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.md),
          const ThudoDivider(),
          const SizedBox(height: ThudoSpacing.sm),
          _SectionLabel(title: 'DDL 紧急提醒窗口', subtitle: '截止前进入高亮状态并触发小组件刷新'),
          const SizedBox(height: ThudoSpacing.xs),
          Wrap(
            spacing: ThudoSpacing.xs,
            runSpacing: ThudoSpacing.xs,
            children: [
              for (final hours in ThudoWidgetConfig.allowedDdlUrgentHours)
                ThudoFilterPill(
                  label: '$hours 小时内',
                  selected: config.ddlUrgentHours == hours,
                  onPressed: () => notifier.setDdlUrgentHours(hours),
                ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.md),
          _SectionLabel(title: '低电费预警阈值'),
          const SizedBox(height: ThudoSpacing.xs),
          Wrap(
            spacing: ThudoSpacing.xs,
            runSpacing: ThudoSpacing.xs,
            children: [
              for (final threshold in const [10.0, 20.0, 30.0, 50.0])
                ThudoFilterPill(
                  label: '< ${threshold.toInt()} 度',
                  selected:
                      (config.electricityLowThreshold - threshold).abs() < 0.01,
                  onPressed: () =>
                      notifier.setElectricityLowThreshold(threshold),
                ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.md),
          _SectionLabel(title: '校园卡低余额预警'),
          const SizedBox(height: ThudoSpacing.xs),
          Wrap(
            spacing: ThudoSpacing.xs,
            runSpacing: ThudoSpacing.xs,
            children: [
              for (final threshold in const [10.0, 30.0, 50.0, 100.0])
                ThudoFilterPill(
                  label: '< ¥${threshold.toInt()}',
                  selected:
                      (config.campusCardLowThreshold - threshold).abs() < 0.01,
                  onPressed: () =>
                      notifier.setCampusCardLowThreshold(threshold),
                ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.md),
          _SectionLabel(title: '桌面端后台定时刷新', subtitle: 'macOS / Windows / Linux 定时推送频率'),
          const SizedBox(height: ThudoSpacing.xs),
          Wrap(
            spacing: ThudoSpacing.xs,
            runSpacing: ThudoSpacing.xs,
            children: [
              for (final minutes
                  in ThudoWidgetConfig.allowedDesktopRefreshMinutes)
                ThudoFilterPill(
                  label: '每 $minutes 分钟',
                  selected: config.desktopRefreshMinutes == minutes,
                  onPressed: () => notifier.setDesktopRefreshMinutes(minutes),
                ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.md),
          Align(
            alignment: Alignment.centerRight,
            child: ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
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
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitle != null)
          Text(
            subtitle!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _PreviewPalette {
  const _PreviewPalette({
    required this.background,
    required this.surfaceSubtle,
    required this.border,
    required this.foreground,
    required this.mutedForeground,
    required this.accent,
  });

  final Color background;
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
      surfaceSubtle: const Color(0xFFF4F4F6),
      border: const Color(0xFFE4E4E7),
      foreground: const Color(0xFF18181B),
      mutedForeground: const Color(0xFF52525B),
      accent: accent,
    ),
    'dark' => _PreviewPalette(
      background: const Color(0xFF18181B).withValues(alpha: alpha),
      surfaceSubtle: const Color(0xFF27272A),
      border: const Color(0xFF3F3F46),
      foreground: const Color(0xFFFAFAFA),
      mutedForeground: const Color(0xFFA1A1AA),
      accent: accent,
    ),
    'tsinghua_purple' => _PreviewPalette(
      background: const Color(0xFF3B1347).withValues(alpha: alpha),
      surfaceSubtle: const Color(0xFF521B63),
      border: const Color(0xFF7B2F92),
      foreground: const Color(0xFFFFFFFF),
      mutedForeground: const Color(0xFFE9D5FF),
      accent: const Color(0xFFE9D5FF),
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
        alpha: 0.55,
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
    required this.pinSupported,
    required this.installedCount,
    required this.onPin,
  });

  final ThudoWidgetKind kind;
  final ThudoWidgetSnapshot snapshot;
  final DateTime now;
  final bool pinSupported;
  final int installedCount;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final config = snapshot.config;
    final palette = _resolvePreviewPalette(context, config);
    final freshness = _sectionFreshness();
    final pad = switch (config.density) {
      'compact' => const EdgeInsets.all(10),
      'relaxed' => const EdgeInsets.all(16),
      _ => ThudoSpacing.compactCard,
    };

    return Container(
      padding: pad,
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: ThudoRadius.large,
        border: Border.all(
          color: palette.border,
          width: config.themeStyle == 'high_contrast' ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(_kindIcon(), size: 18, color: palette.accent),
              const SizedBox(width: ThudoSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: palette.foreground,
                      ),
                    ),
                    Text(
                      kind.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              if (installedCount > 0) ...[
                _InstalledBadge(count: installedCount, accent: palette.accent),
                const SizedBox(width: ThudoSpacing.xs),
              ],
              if (config.showSyncTimestamp)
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
      return Wrap(
        spacing: ThudoSpacing.xs,
        runSpacing: ThudoSpacing.xs,
        children: [
          for (final target in config.quickLaunchTargets)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: palette.surfaceSubtle,
                borderRadius: ThudoRadius.medium,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _quickLaunchIcons[target] ?? Icons.open_in_new_rounded,
                    size: 14,
                    color: palette.accent,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _quickLaunchLabels[target] ?? target,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.foreground,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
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
        final upcoming = snapshot.schedule.events
            .where((e) => e.endsAtMs > nowMs && e.kind != 'exam')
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
        final pending = snapshot.todos.items
            .where((t) => !t.isCompleted)
            .take(3)
            .toList();
        if (pending.isEmpty) {
          return Text(
            snapshot.todos.pendingCount > 0
                ? '还有 ${snapshot.todos.pendingCount} 项待办待同步'
                : '当前没有未完成待办',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        final urgentCutoffMs = nowMs + config.ddlUrgentHours * 3600 * 1000;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            .where((e) => e.endsAtMs > nowMs)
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
                  : ' · 电费 ${snapshot.campusStatus.electricityRemain!.toStringAsFixed(1)} 度')
            : '';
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
              '待办 ${snapshot.todos.pendingCount} 项$cardLabel$elecLabel',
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
            .take(2)
            .toList();
        if (exams.isEmpty) {
          return Text(
            '近期暂无考试安排',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedForeground,
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < exams.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      exams[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: palette.foreground,
                      ),
                    ),
                  ),
                  const SizedBox(width: ThudoSpacing.xs),
                  Text(
                    _formatExamCountdown(exams[i].startsAtMs, nowMs),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: tokens.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (config.showCourseLocation && exams[i].location.isNotEmpty)
                Text(
                  '${exams[i].startLabel}-${exams[i].endLabel} · ${exams[i].location}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: palette.mutedForeground,
                  ),
                ),
              if (i < exams.length - 1) const SizedBox(height: 6),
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
                Expanded(
                  child: Text(
                    snapshot.semesterLabel.isNotEmpty
                        ? snapshot.semesterLabel
                        : '当前学期',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: palette.foreground,
                    ),
                  ),
                ),
                Text(
                  currentWeek != null && weekCount != null
                      ? '第 $currentWeek / $weekCount 周 ($pct%)'
                      : '待同步校历',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: palette.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: ThudoRadius.pillRadius,
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: palette.surfaceSubtle,
                valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
              ),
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
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: _StatusMetricChip(
                    label: '空闲洗衣机',
                    value: '${laundry.freeWashers}/${laundry.totalWashers}',
                    accentColor: laundry.freeWashers > 0
                        ? tokens.success
                        : tokens.warning,
                    palette: palette,
                  ),
                ),
                const SizedBox(width: ThudoSpacing.xs),
                Expanded(
                  child: _StatusMetricChip(
                    label: '空闲烘干机',
                    value: '${laundry.freeDryers}/${laundry.totalDryers}',
                    accentColor: laundry.freeDryers > 0
                        ? tokens.success
                        : tokens.warning,
                    palette: palette,
                  ),
                ),
              ],
            ),
            if (laundry.soonestFreeMinutes != null) ...[
              const SizedBox(height: 4),
              Text(
                '最快约 ${laundry.soonestFreeMinutes} 分钟后空闲',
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
        final usedText = tunet.usedGb == null
            ? '未同步'
            : '${tunet.usedGb!.toStringAsFixed(1)} GB'
                  '${tunet.freeQuotaGb != null ? ' / ${tunet.freeQuotaGb!.toStringAsFixed(0)} GB' : ''}';
        final balanceText = tunet.balanceYuan == null
            ? '未同步'
            : (masked ? '••••' : '¥${tunet.balanceYuan!.toStringAsFixed(2)}');
        return Row(
          children: [
            Expanded(
              child: _StatusMetricChip(
                label: '已用流量',
                value: usedText,
                accentColor: palette.accent,
                palette: palette,
              ),
            ),
            const SizedBox(width: ThudoSpacing.xs),
            Expanded(
              child: _StatusMetricChip(
                label: tunet.onlineDevices != null
                    ? '余额 · ${tunet.onlineDevices} 台在线'
                    : '账户余额',
                value: balanceText,
                accentColor: tokens.success,
                palette: palette,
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < learn.items.take(2).length; i++) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${learn.items[i].courseName} · ${learn.items[i].title}',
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
              if (i < learn.items.take(2).length - 1)
                const SizedBox(height: 4),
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
                        : '${status.electricityRemain!.toStringAsFixed(1)} 度'),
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
    final hours = diffMs ~/ (3600 * 1000);
    if (hours < 24) return '$hours 小时后';
    final days = (hours / 24).ceil();
    return '还有 $days 天';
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
