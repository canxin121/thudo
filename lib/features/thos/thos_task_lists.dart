import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/core.dart';
import '../../data/campus_clock.dart';
import '../../data/campus_runtime.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/thos_controller.dart';
import '../overview/widgets/overview_components.dart' as overview;

/// Read-only THOS views. Workflow URLs and any action tokens stay in Rust.
class ThosTaskListsPage extends ConsumerStatefulWidget {
  const ThosTaskListsPage({super.key});

  @override
  ConsumerState<ThosTaskListsPage> createState() => _ThosTaskListsPageState();
}

class _ThosTaskCategory {
  const _ThosTaskCategory({
    required this.kind,
    required this.label,
    required this.value,
  });

  final String kind;
  final String label;
  final AsyncValue<ThosTaskList> value;
}

class _ThosTaskListsPageState extends ConsumerState<ThosTaskListsPage> {
  String? _selectedKind;

  @override
  Widget build(BuildContext context) {
    final categories = <_ThosTaskCategory>[
      _ThosTaskCategory(
        kind: 'completed',
        label: '已办',
        value: ref.watch(thosCompletedProvider),
      ),
      _ThosTaskCategory(
        kind: 'drafts',
        label: '草稿',
        value: ref.watch(thosDraftsProvider),
      ),
      _ThosTaskCategory(
        kind: 'unread',
        label: '抄送待阅',
        value: ref.watch(thosUnreadProvider),
      ),
      _ThosTaskCategory(
        kind: 'phases',
        label: '阶段性事项',
        value: ref.watch(thosPhasesProvider),
      ),
    ];

    final anyLoading = categories.any((c) => c.value.isLoading);
    final allInitialLoading = categories.every(
      (c) => c.value.isLoading && !c.value.hasValue && !c.value.hasError,
    );

    final nonEmptyCategories = categories
        .where((c) => (c.value.value?.items.isNotEmpty ?? false))
        .toList(growable: false);
    final effectiveSelectedKind =
        nonEmptyCategories.any((c) => c.kind == _selectedKind)
        ? _selectedKind
        : null;

    return ThudoPageScaffold(
      title: const Text('网上服务大厅 · 我的事项'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新事项',
          onPressed: anyLoading ? null : _refreshAll,
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            child: allInitialLoading
                ? const Center(child: ThudoActivityIndicator())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSummaryStrip(context, categories),
                      if (nonEmptyCategories.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        ThudoEqualRow(
                          spacing: 6,
                          runSpacing: 6,
                          minItemWidth: 96,
                          maxColumns: 5,
                          children: [
                            if (nonEmptyCategories.length > 1)
                              ThudoFilterPill(
                                label: '全部',
                                selected: effectiveSelectedKind == null,
                                expand: true,
                                onPressed: () =>
                                    setState(() => _selectedKind = null),
                              ),
                            for (final cat in nonEmptyCategories)
                              ThudoFilterPill(
                                label: cat.label,
                                selected:
                                    effectiveSelectedKind == cat.kind ||
                                    (nonEmptyCategories.length == 1 &&
                                        effectiveSelectedKind == null),
                                expand: true,
                                onPressed: () => setState(() {
                                  _selectedKind =
                                      effectiveSelectedKind == cat.kind
                                      ? null
                                      : cat.kind;
                                }),
                              ),
                          ],
                        ),
                      ],
                      if (anyLoading) ...[
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(minHeight: 2),
                      ],
                      const SizedBox(height: 10),
                      Expanded(
                        child: _buildUnifiedBody(
                          context,
                          categories: categories,
                          nonEmptyCategories: nonEmptyCategories,
                          selectedKind: effectiveSelectedKind,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _refreshAll() {
    return Future.wait<void>([
      ref.read(thosCompletedProvider.notifier).refresh(),
      ref.read(thosDraftsProvider.notifier).refresh(),
      ref.read(thosUnreadProvider.notifier).refresh(),
      ref.read(thosPhasesProvider.notifier).refresh(),
    ]);
  }

  Future<void> _refreshKind(String kind) {
    return switch (kind) {
      'completed' => ref.read(thosCompletedProvider.notifier).refresh(),
      'drafts' => ref.read(thosDraftsProvider.notifier).refresh(),
      'unread' => ref.read(thosUnreadProvider.notifier).refresh(),
      _ => ref.read(thosPhasesProvider.notifier).refresh(),
    };
  }

  Widget _buildSummaryStrip(
    BuildContext context,
    List<_ThosTaskCategory> categories,
  ) {
    final theme = Theme.of(context);
    final parts = <String>[];
    for (final cat in categories) {
      if (cat.value.hasError) {
        parts.add('${cat.label} 读取失败');
      } else if (cat.value.value case final data?) {
        parts.add('${cat.label} ${data.items.length}');
      } else {
        parts.add('${cat.label} …');
      }
    }
    return Text(
      parts.join(' · '),
      key: const ValueKey('thos-task-lists-summary-strip'),
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }

  Widget _buildUnifiedBody(
    BuildContext context, {
    required List<_ThosTaskCategory> categories,
    required List<_ThosTaskCategory> nonEmptyCategories,
    required String? selectedKind,
  }) {
    final theme = Theme.of(context);
    final errorCategories = categories
        .where(
          (c) =>
              c.value.hasError &&
              (selectedKind == null || c.kind == selectedKind),
        )
        .toList(growable: false);
    final partialErrorCategories = categories
        .where(
          (c) =>
              c.value.value?.error != null &&
              (selectedKind == null || c.kind == selectedKind),
        )
        .toList(growable: false);
    final visibleNonEmpty = nonEmptyCategories
        .where((c) => selectedKind == null || c.kind == selectedKind)
        .toList(growable: false);

    final anyStillLoading = categories.any((c) => c.value.isLoading);
    final allEmptyAndClean =
        !anyStillLoading &&
        visibleNonEmpty.isEmpty &&
        errorCategories.isEmpty &&
        partialErrorCategories.isEmpty;

    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: allEmptyAndClean
          ? LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: constraints.maxHeight,
                  child: const Center(
                    child: ThudoEmptyStateCard(
                      icon: Icons.inbox_outlined,
                      title: '暂无其他办事事项',
                      subtitle: '已办、草稿、抄送待阅与阶段性事项当前均为空。',
                    ),
                  ),
                ),
              ),
            )
          : ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                for (final cat in errorCategories) ...[
                  overview.ThudoSurface(
                    padding: const EdgeInsets.all(14),
                    radius: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${cat.label}读取失败',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          thosErrorMessage(cat.value.error!),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: _foruiButton(
                            context,
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            expand: true,
                            onPress: () => _refreshKind(cat.kind),
                            prefix: const Icon(Icons.refresh, size: 16),
                            child: const Text('重试'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                for (final cat in partialErrorCategories) ...[
                  if (cat.value.value!.items.isEmpty) ...[
                    Text(
                      '${cat.label}：${cat.value.value!.error!}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
                for (var idx = 0; idx < visibleNonEmpty.length; idx++) ...[
                  if (idx > 0) const SizedBox(height: 14),
                  _buildCategorySection(context, visibleNonEmpty[idx]),
                ],
              ],
            ),
    );
  }

  Widget _buildCategorySection(BuildContext context, _ThosTaskCategory cat) {
    final theme = Theme.of(context);
    final result = cat.value.requireValue;
    final time = DateFormat(
      'M月d日 HH:mm',
    ).format(campusWallTime(DateTime.parse(result.generatedAt)));
    return Column(
      key: ValueKey('thos-task-section-${cat.kind}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              cat.label,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            ThudoStatusPill(
              label:
                  '${result.complete ? result.items.length : '已读取 ${result.items.length}'} 项',
              tone: ThudoStatusTone.primary,
              compact: true,
            ),
            const Spacer(),
            Text(
              '${result.source == 'cache' ? '上次读取' : '更新于'} $time',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        if (result.error != null) ...[
          const SizedBox(height: 6),
          Text(
            result.error!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 8),
        for (final task in result.items)
          _TaskRow(
            key: ValueKey('${result.generatedAt}:${task.id}'),
            task: task,
            loadSteps: result.kind == 'phases' && result.complete,
          ),
      ],
    );
  }
}

class _TaskRow extends ConsumerStatefulWidget {
  const _TaskRow({super.key, required this.task, required this.loadSteps});

  final ThosTask task;
  final bool loadSteps;

  @override
  ConsumerState<_TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends ConsumerState<_TaskRow> {
  Future<ThosPhaseSteps>? _steps;

  void _requestSteps(bool forceRefresh) {
    final taskId = widget.task.id;
    final request = () async {
      final gateway = await ref.read(campusRuntimeProvider.future);
      if (gateway is! ThosRuntimeGateway) {
        throw StateError('当前版本不支持网上服务大厅阶段步骤');
      }
      return validateThosPhaseSteps(
        await (gateway as ThosRuntimeGateway).loadThosPhaseSteps(
          taskId: taskId,
          forceRefresh: forceRefresh,
        ),
        expectedTaskId: taskId,
      );
    }();
    // The gateway can fail before FutureBuilder attaches during expansion.
    request.ignore();
    setState(() {
      _steps = request;
    });
  }

  ThudoStatusTone _statusTone(String status) {
    if (status.contains('完成') ||
        status.contains('通过') ||
        status.contains('已办') ||
        status.contains('已阅')) {
      return ThudoStatusTone.success;
    }
    if (status.contains('退回') ||
        status.contains('驳回') ||
        status.contains('拒绝') ||
        status.contains('终止')) {
      return ThudoStatusTone.danger;
    }
    if (status.contains('待') ||
        status.contains('审核') ||
        status.contains('进行') ||
        status.contains('草稿')) {
      return ThudoStatusTone.warning;
    }
    return ThudoStatusTone.primary;
  }

  Color _statusAccent(BuildContext context, String status) {
    final tokens = ThudoThemeExtension.of(context);
    final scheme = Theme.of(context).colorScheme;
    return switch (_statusTone(status)) {
      ThudoStatusTone.success => tokens.success,
      ThudoStatusTone.danger => tokens.danger,
      ThudoStatusTone.warning => tokens.warning,
      _ => scheme.primary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusTone = _statusTone(widget.task.status);
    final statusAccent = _statusAccent(context, widget.task.status);
    final statusText = widget.task.status.trim().isEmpty
        ? '处理中'
        : widget.task.status.trim();

    final tokens = ThudoThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: overview.ThudoSurface(
        padding: EdgeInsets.zero,
        radius: 14,
        leadingAccentColor: statusAccent,
        leadingAccentWidth: 3.5,
        child: Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            visualDensity: VisualDensity.compact,
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 2,
            ),
            onExpansionChanged: (expanded) {
              if (expanded && widget.loadSteps && _steps == null) {
                _requestSteps(false);
              }
            },
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ThudoStatusPill(
                  label: statusText,
                  tone: statusTone,
                  compact: true,
                ),
              ],
            ),
            subtitle:
                widget.task.node.isNotEmpty || widget.task.date.isNotEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (widget.task.node.isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.account_tree_outlined,
                                size: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                widget.task.node,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        if (widget.task.date.isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                widget.task.date,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  )
                : null,
            childrenPadding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: tokens.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.task.id.isNotEmpty)
                      _TaskListMetaPill(
                        icon: Icons.tag_rounded,
                        text: '流程号 ${widget.task.id}',
                        tabular: true,
                      ),
                    if (widget.task.node.isNotEmpty)
                      _TaskListMetaPill(
                        icon: Icons.account_tree_outlined,
                        text: '当前节点：${widget.task.node}',
                        accent: statusAccent,
                      ),
                    if (widget.task.date.isNotEmpty)
                      _TaskListMetaPill(
                        icon: Icons.schedule_rounded,
                        text: '时间：${widget.task.date}',
                        tabular: true,
                      ),
                  ],
                ),
              ),
              if (widget.task.progress != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      '办理进度：${widget.task.progress}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (widget.task.progress! / 100).clamp(0.0, 1.0),
                          minHeight: 5,
                          color: statusAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: _foruiButton(
                  context,
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  expand: true,
                  onPress: () => openAuthenticatedWebView(
                    context,
                    title: widget.task.title,
                    url: CampusWebViewRegistry.thosTaskUrl(widget.task.id),
                    subtitle: '在线服务系统 · 办事详情',
                  ),
                  prefix: const Icon(Icons.open_in_new_rounded, size: 15),
                  child: const Text('在免登录网页中查看/办理'),
                ),
              ),
              if (widget.loadSteps) ...[
                const SizedBox(height: 12),
                Text(
                  '阶段步骤',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (_steps != null)
                  FutureBuilder<ThosPhaseSteps>(
                    future: _steps,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: ThudoActivityIndicator());
                      }
                      if (snapshot.hasError) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              thosErrorMessage(snapshot.error!),
                              style: TextStyle(color: scheme.error),
                            ),
                            const SizedBox(height: 8),
                            _foruiButton(
                              context,
                              variant: FButtonVariant.ghost,
                              size: FButtonSizeVariant.sm,
                              onPress: () => _requestSteps(true),
                              prefix: const Icon(Icons.refresh, size: 16),
                              child: const Text('重试步骤'),
                            ),
                          ],
                        );
                      }
                      final steps = snapshot.requireData.steps;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (steps.isEmpty) const Text('暂无阶段步骤'),
                          for (var i = 0; i < steps.length; i++)
                            Builder(
                              builder: (context) {
                                final step = steps[i];
                                final isLast = i == steps.length - 1;
                                final stepTone = _statusTone(step.state);
                                final stepAccent = _statusAccent(
                                  context,
                                  step.state,
                                );
                                return IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        child: Column(
                                          children: [
                                            Container(
                                              width: 20,
                                              height: 20,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: stepAccent.withValues(
                                                  alpha: 0.15,
                                                ),
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: stepAccent,
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: Text(
                                                step.order,
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: stepAccent,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 10,
                                                      fontFeatures: const [
                                                        FontFeature
                                                            .tabularFigures(),
                                                      ],
                                                    ),
                                              ),
                                            ),
                                            if (!isLast)
                                              Expanded(
                                                child: Container(
                                                  width: 1.5,
                                                  margin:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 2,
                                                      ),
                                                  color: scheme.outlineVariant,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Padding(
                                          padding: EdgeInsets.only(
                                            bottom: isLast ? 2 : 9,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '${step.order}. ${step.name}',
                                                      style: theme
                                                          .textTheme
                                                          .bodySmall
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  ThudoStatusPill(
                                                    label: step.state,
                                                    tone: stepTone,
                                                    compact: true,
                                                  ),
                                                ],
                                              ),
                                              if (step.items.isNotEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 4,
                                                      ),
                                                  child: Wrap(
                                                    spacing: 6,
                                                    runSpacing: 4,
                                                    children: [
                                                      for (final item
                                                          in step.items)
                                                        Container(
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                horizontal: 7,
                                                                vertical: 2,
                                                              ),
                                                          decoration: BoxDecoration(
                                                            color: tokens
                                                                .surfaceSubtle,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  6,
                                                                ),
                                                            border: Border.all(
                                                              color: scheme
                                                                  .outlineVariant
                                                                  .withValues(
                                                                    alpha: 0.55,
                                                                  ),
                                                            ),
                                                          ),
                                                          child: Text(
                                                            '${item.name} · ${item.state}',
                                                            style: theme
                                                                .textTheme
                                                                .labelSmall
                                                                ?.copyWith(
                                                                  color: scheme
                                                                      .onSurfaceVariant,
                                                                ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            child: _foruiButton(
                              context,
                              variant: FButtonVariant.ghost,
                              size: FButtonSizeVariant.sm,
                              expand: true,
                              onPress: () => _requestSteps(true),
                              prefix: const Icon(Icons.refresh, size: 15),
                              child: const Text('刷新步骤'),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskListMetaPill extends StatelessWidget {
  const _TaskListMetaPill({
    required this.icon,
    required this.text,
    this.accent,
    this.tabular = false,
  });

  final IconData icon;
  final String text;
  final Color? accent;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = accent ?? scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent != null
            ? accent!.withValues(alpha: 0.1)
            : scheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accent != null
              ? accent!.withValues(alpha: 0.28)
              : scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: accent ?? scheme.onSurface,
              fontWeight: accent != null ? FontWeight.w600 : FontWeight.w500,
              fontFeatures: tabular
                  ? const [FontFeature.tabularFigures()]
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  bool expand = false,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: button,
  );
}
