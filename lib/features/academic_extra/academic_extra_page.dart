import 'dart:math' as math;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/assessment.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/info_portal.dart';
import 'package:thukit/physical_exam.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/program.dart' hide ReadResult, ThuKitClient;

import '../../core/core.dart' hide ThudoColors;
import '../../data/campus_runtime.dart';
import '../../src/rust/api/runtime.dart' as runtime_api;
import '../../src/rust/program_read.dart' as rust_program;
import 'package:thukit/registrar_calendar.dart' as registrar_sdk;

import '../../state/campus_auth_controller.dart';
import '../../state/thukit_academic_extra_controller.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../../state/thukit_registrar_controller.dart';
import '../overview/overview_theme.dart';

class ProgramCompletionPage extends ConsumerWidget {
  const ProgramCompletionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(
      programCompletionProvider.select((state) => state.isLoading),
    );
    return _AcademicStandaloneScaffold(
      title: '培养方案',
      showRefresh: true,
      onRefresh: isLoading
          ? null
          : () => ref.invalidate(programCompletionProvider),
      child: const _ProgramCompletionTab(),
    );
  }
}

class PhysicalExamPage extends ConsumerWidget {
  const PhysicalExamPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(
      physicalExamProvider.select((state) => state.isLoading),
    );
    return _AcademicStandaloneScaffold(
      title: '体测成绩',
      showRefresh: true,
      onRefresh: isLoading ? null : () => ref.invalidate(physicalExamProvider),
      child: const _PhysicalExamTab(),
    );
  }
}

class AssessmentPage extends ConsumerWidget {
  const AssessmentPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(
      assessmentListProvider.select((state) => state.isLoading),
    );
    return _AcademicStandaloneScaffold(
      title: '课程评教',
      showRefresh: true,
      onRefresh: isLoading
          ? null
          : () => ref.invalidate(assessmentListProvider),
      child: const _AssessmentTab(),
    );
  }
}

class CourseScoreLookupPage extends ConsumerWidget {
  const CourseScoreLookupPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(
      thuKitGradesProvider.select((state) => state.isLoading),
    );
    return _AcademicStandaloneScaffold(
      title: '我的成绩',
      showRefresh: true,
      onRefresh: isLoading
          ? null
          : () => ref.read(thuKitGradesProvider.notifier).refresh(),
      child: const _CourseScoreTab(),
    );
  }
}

class _AcademicStandaloneScaffold extends StatelessWidget {
  const _AcademicStandaloneScaffold({
    required this.title,
    required this.child,
    this.showRefresh = false,
    this.onRefresh,
  });

  final String title;
  final Widget child;
  final bool showRefresh;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: Text(title),
      actions: showRefresh
          ? [
              ThudoIconButton(
                tooltip: '刷新',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ]
          : const [],
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: child,
          ),
        ),
      ),
    );
  }
}

class AcademicExtraPage extends ConsumerStatefulWidget {
  const AcademicExtraPage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  ConsumerState<AcademicExtraPage> createState() => _AcademicExtraPageState();
}

class _AcademicExtraPageState extends ConsumerState<AcademicExtraPage> {
  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('学业拓展'),
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ThudoTabs(
                initialIndex: widget.initialTabIndex.clamp(0, 3).toInt(),
                scrollable: true,
                expands: true,
                tabs: [
                  ThudoTabItem(
                    label: '培养方案',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: const _ProgramCompletionTab(),
                      ),
                    ),
                  ),
                  ThudoTabItem(
                    label: '体测成绩',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: const _PhysicalExamTab(),
                      ),
                    ),
                  ),
                  ThudoTabItem(
                    label: '课程评教',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: const _AssessmentTab(),
                      ),
                    ),
                  ),
                  ThudoTabItem(
                    label: '课程成绩',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: const _CourseScoreTab(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 1: 培养方案
// ---------------------------------------------------------------------------

class _ProgramCompletionTab extends ConsumerWidget {
  const _ProgramCompletionTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncCompletion = ref.watch(programCompletionProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(programCompletionProvider);
        try {
          await ref.read(programCompletionProvider.future);
        } on Object {
          // Error state is rendered by the provider watcher.
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        children: [
          const _ProgramPlanActionsBar(),
          const SizedBox(height: 14),
          asyncCompletion.when(
            loading: () => const _LoadingCard(label: '正在读取培养方案完成情况…'),
            error: (error, _) => _ErrorCard(
              message: academicExtraErrorMessage(error),
              onRetry: () => ref.invalidate(programCompletionProvider),
            ),
            data: (completion) => _ProgramCompletionView(completion: completion),
          ),
        ],
      ),
    );
  }
}

class _ProgramCompletionView extends StatelessWidget {
  const _ProgramCompletionView({required this.completion});

  final ProgramCompletion completion;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _IconBadge(
                    icon: Icons.school_outlined,
                    backgroundColor: colors.primarySoft,
                    foregroundColor: colors.primary,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('方案内已完成学分', style: textTheme.bodySmall),
                        const SizedBox(height: 2),
                        Text(
                          '${_formatCredit(completion.completedCredit)} 学分',
                          style: textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (completion.completedCredit > 0) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 8,
                    child: Row(
                      children: [
                        if (completion.compulsoryCredit > 0)
                          Expanded(
                            flex: (completion.compulsoryCredit * 10).round().clamp(1, 10000),
                            child: ColoredBox(color: colors.primary),
                          ),
                        if (completion.restrictedCredit > 0)
                          Expanded(
                            flex: (completion.restrictedCredit * 10).round().clamp(1, 10000),
                            child: ColoredBox(color: colors.violet),
                          ),
                        if (completion.electiveCredit > 0)
                          Expanded(
                            flex: (completion.electiveCredit * 10).round().clamp(1, 10000),
                            child: ColoredBox(color: colors.amber),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              ThudoCardGrid(
                minCardWidth: 120,
                maxColumns: 4,
                gap: 10,
                equalHeights: true,
                children: [
                  _MetricChip(
                    label: '必修',
                    value: '${_formatCredit(completion.compulsoryCredit)} 学分',
                  ),
                  _MetricChip(
                    label: '限选',
                    value: '${_formatCredit(completion.restrictedCredit)} 学分',
                  ),
                  _MetricChip(
                    label: '任选',
                    value: '${_formatCredit(completion.electiveCredit)} 学分',
                  ),
                  if (completion.excludedCredit != null)
                    _MetricChip(
                      label: '计划外',
                      value: '${_formatCredit(completion.excludedCredit!)} 学分',
                    ),
                ],
              ),
            ],
          ),
        ),
        if (completion.duplicatedCourses.isNotEmpty) ...[
          const SizedBox(height: 12),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, color: colors.amber, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '重复计入课程：${completion.duplicatedCourses.join('、')}',
                    style: textTheme.bodySmall?.copyWith(color: colors.ink),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (completion.courseSets.isEmpty)
          const _EmptyCard(
            icon: Icons.menu_book_outlined,
            title: '暂无培养方案课程组',
            subtitle: '下拉刷新以重新同步培养方案数据。',
          )
        else
          ...completion.courseSets.map(
            (courseSet) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ProgramCourseSetCard(courseSet: courseSet),
            ),
          ),
      ],
    );
  }
}

class _ProgramCourseSetCard extends StatelessWidget {
  const _ProgramCourseSetCard({required this.courseSet});

  final ProgramCourseSet courseSet;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final requiredCredit = courseSet.requiredCredit;
    final completedCredit = courseSet.completedCredit;
    final progress = (requiredCredit != null &&
            requiredCredit > 0 &&
            completedCredit != null)
        ? (completedCredit / requiredCredit).clamp(0.0, 1.0)
        : null;

    final progressParts = <String>[
      if (completedCredit != null && requiredCredit != null)
        '学分 ${_formatCredit(completedCredit)} / ${_formatCredit(requiredCredit)}'
      else if (completedCredit != null)
        '已修 ${_formatCredit(completedCredit)} 学分',
      if (courseSet.completedCourseCount != null &&
          courseSet.requiredCourseCount != null)
        '课程 ${courseSet.completedCourseCount} / ${courseSet.requiredCourseCount} 门',
    ];

    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  courseSet.name,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _StatusPill(
                label: _courseSetKindLabel(courseSet.kind),
                backgroundColor: colors.surfaceSubtle,
                foregroundColor: colors.muted,
              ),
              const SizedBox(width: 6),
              _StatusPill(
                label: courseSet.fullCompleted ? '已完成' : '进行中',
                backgroundColor: courseSet.fullCompleted
                    ? colors.primarySoft
                    : colors.amberSoft,
                foregroundColor: courseSet.fullCompleted
                    ? colors.primary
                    : colors.amber,
              ),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (progressParts.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  progressParts.join(' · '),
                  style: textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              ],
              if (progress != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: colors.surfaceSubtle,
                    color: courseSet.fullCompleted
                        ? colors.primary
                        : colors.amber,
                  ),
                ),
              ],
            ],
          ),
          children: [
            if (courseSet.courses.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '该课程组暂无课程记录',
                  style: textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              )
            else
              ...courseSet.courses.map((course) => _ProgramCourseRow(course)),
          ],
        ),
      ),
    );
  }
}

class _ProgramCourseRow extends StatelessWidget {
  const _ProgramCourseRow(this.course);

  final ProgramCourse course;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final (stateLabel, stateBg, stateFg) = switch (course.state) {
      ProgramCourseState.completed => ('已修', colors.primarySoft, colors.primary),
      ProgramCourseState.elected => ('已选', colors.violetSoft, colors.violet),
      ProgramCourseState.notCompleted => (
        '未修',
        colors.surfaceSubtle,
        colors.muted,
      ),
    };

    final meta = <String>[
      course.courseId,
      '${_formatCredit(course.credit)} 学分',
      if (course.grade != null && course.grade!.isNotEmpty)
        '成绩 ${course.grade}',
      if (course.point != null) '绩点 ${course.point!.toStringAsFixed(1)}',
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(course.name, style: textTheme.bodyMedium),
                const SizedBox(height: 2),
                Text(
                  meta.join(' · '),
                  style: textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _StatusPill(
            label: stateLabel,
            backgroundColor: stateBg,
            foregroundColor: stateFg,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: 体测成绩
// ---------------------------------------------------------------------------

class _PhysicalExamTab extends ConsumerWidget {
  const _PhysicalExamTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncReport = ref.watch(physicalExamProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(physicalExamProvider);
        try {
          await ref.read(physicalExamProvider.future);
        } on Object {
          // Error state is rendered by the provider watcher.
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        children: [
          asyncReport.when(
            loading: () => const _LoadingCard(label: '正在读取体测成绩…'),
            error: (error, _) => _ErrorCard(
              message: academicExtraErrorMessage(error),
              onRetry: () => ref.invalidate(physicalExamProvider),
            ),
            data: (report) => _PhysicalExamView(report: report),
          ),
        ],
      ),
    );
  }
}

class _PhysicalExamView extends StatelessWidget {
  const _PhysicalExamView({required this.report});

  final PhysicalExamReport report;

  @override
  Widget build(BuildContext context) {
    if (report.noResult) {
      return const _EmptyCard(
        icon: Icons.directions_run_outlined,
        title: '暂无体测成绩记录',
        subtitle: '当前账号尚未查询到体质测试成绩。',
      );
    }

    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final hasExemption =
        (report.exemption != null && report.exemption!.trim().isNotEmpty) ||
        (report.exemptionReason != null &&
            report.exemptionReason!.trim().isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _PhysicalScoreRing(
                    scoreText: report.total?.isNotEmpty == true
                        ? report.total!
                        : '—',
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('体测总分', style: textTheme.bodySmall),
                        const SizedBox(height: 2),
                        Text(
                          report.total?.isNotEmpty == true ? report.total! : '—',
                          style: textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (report.physicalEducationGrade != null &&
                      report.physicalEducationGrade!.isNotEmpty)
                    _StatusPill(
                      label: '体育成绩 ${report.physicalEducationGrade}',
                      backgroundColor: colors.primarySoft,
                      foregroundColor: colors.primary,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              ThudoCardGrid(
                minCardWidth: 110,
                maxColumns: 3,
                gap: 10,
                equalHeights: true,
                children: [
                  if (report.standardScore != null &&
                      report.standardScore!.isNotEmpty)
                    _MetricChip(label: '标准分', value: report.standardScore!),
                  if (report.bonusScore != null &&
                      report.bonusScore!.isNotEmpty)
                    _MetricChip(label: '附加分', value: report.bonusScore!),
                  if (report.longRunBonusScore != null &&
                      report.longRunBonusScore!.isNotEmpty)
                    _MetricChip(
                      label: '长跑加分',
                      value: report.longRunBonusScore!,
                    ),
                  if (report.height != null && report.height!.isNotEmpty)
                    _MetricChip(label: '身高', value: report.height!),
                  if (report.weight != null && report.weight!.isNotEmpty)
                    _MetricChip(label: '体重', value: report.weight!),
                  if (report.referenceTotal != null)
                    _MetricChip(
                      label: report.referenceTotalLabel,
                      value: report.referenceTotal!.toStringAsFixed(1),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (hasExemption) ...[
          const SizedBox(height: 12),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.verified_user_outlined, color: colors.amber, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    [
                      if (report.exemption?.isNotEmpty == true)
                        '免测状态：${report.exemption}',
                      if (report.exemptionReason?.isNotEmpty == true)
                        '原因：${report.exemptionReason}',
                    ].join(' · '),
                    style: textTheme.bodySmall?.copyWith(color: colors.ink),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (report.items.isEmpty)
          const _EmptyCard(
            icon: Icons.list_alt_outlined,
            title: '暂无分项体测数据',
            subtitle: '系统未返回具体分项测试记录。',
          )
        else
          ThudoSurface(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '分项测试详情',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                ...report.items.map((item) {
                  final rawScore = item.score?.trim() ?? '';
                  final scoreMatch = RegExp(
                    r'\d+(?:\.\d+)?',
                  ).firstMatch(rawScore);
                  final numericScore = scoreMatch == null
                      ? null
                      : double.tryParse(scoreMatch.group(0)!);
                  final ratio = numericScore == null
                      ? null
                      : (numericScore / 100.0).clamp(0.0, 1.0);
                  final tokens = ThudoThemeExtension.of(context);
                  final levelColor = numericScore == null
                      ? colors.muted
                      : numericScore >= 90
                      ? tokens.success
                      : numericScore >= 80
                      ? colors.primary
                      : numericScore >= 60
                      ? colors.amber
                      : colors.danger;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _physicalExamItemLabel(item.key),
                                style: textTheme.bodyMedium,
                              ),
                            ),
                            if (item.measurement != null &&
                                item.measurement!.isNotEmpty)
                              Text(
                                item.measurement!,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                            const SizedBox(width: 14),
                            SizedBox(
                              width: 64,
                              child: Text(
                                rawScore.isNotEmpty ? '$rawScore 分' : '—',
                                textAlign: TextAlign.right,
                                style: textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: levelColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (ratio != null) ...[
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 5,
                              backgroundColor: colors.border.withValues(
                                alpha: 0.35,
                              ),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                levelColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 3: 课程评教
// ---------------------------------------------------------------------------

class _AssessmentTab extends ConsumerWidget {
  const _AssessmentTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncList = ref.watch(assessmentListProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(assessmentListProvider);
        try {
          await ref.read(assessmentListProvider.future);
        } on Object {
          // Error state is rendered by the provider watcher.
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        children: [
          asyncList.when(
            loading: () => const _LoadingCard(label: '正在读取课程评教列表…'),
            error: (error, _) => _ErrorCard(
              message: academicExtraErrorMessage(error),
              onRetry: () => ref.invalidate(assessmentListProvider),
            ),
            data: (list) => _AssessmentListView(list: list),
          ),
        ],
      ),
    );
  }
}

class _AssessmentListView extends ConsumerStatefulWidget {
  const _AssessmentListView({required this.list});

  final AssessmentList list;

  @override
  ConsumerState<_AssessmentListView> createState() =>
      _AssessmentListViewState();
}

class _AssessmentListViewState extends ConsumerState<_AssessmentListView> {
  bool _onlyPending = false;

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    if (list.isEmpty) {
      return const _EmptyCard(
        icon: Icons.rate_review_outlined,
        title: '暂无待填写的教学评估',
        subtitle: '当前列表为空，可下拉刷新查看最新评教任务。',
      );
    }

    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final evaluatedCount = list.items.where((item) => item.evaluated).length;
    final pendingCount = list.length - evaluatedCount;
    final sortedItems = [...list.items]
      ..sort((a, b) {
        if (a.evaluated == b.evaluated) return 0;
        return a.evaluated ? 1 : -1;
      });
    final visibleItems = _onlyPending
        ? sortedItems.where((item) => !item.evaluated).toList(growable: false)
        : sortedItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              _IconBadge(
                icon: Icons.rate_review_outlined,
                backgroundColor: colors.primarySoft,
                foregroundColor: colors.primary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '共 ${list.length} 门评教课程',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '已评 $evaluatedCount 门 · 待评 $pendingCount 门',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ThudoFilterPill(
                key: const ValueKey('assessment-only-pending-toggle'),
                label: '仅看待评教 ($pendingCount)',
                selected: _onlyPending,
                onPressed: () => setState(() => _onlyPending = !_onlyPending),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (visibleItems.isEmpty)
          const _EmptyCard(
            icon: Icons.check_circle_outline_rounded,
            title: '全部课程已完成评教',
            subtitle: '当前没有待评教的课程，可关闭“仅看待评教”查看已评记录。',
          )
        else
          ...visibleItems.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ThudoSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _StatusPill(
                            label: item.evaluated ? '已评教' : '待评教',
                            backgroundColor: item.evaluated
                                ? colors.primarySoft
                                : colors.amberSoft,
                            foregroundColor: item.evaluated
                                ? colors.primary
                                : colors.amber,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _foruiButton(
                      context,
                      variant: FButtonVariant.secondary,
                      size: FButtonSizeVariant.sm,
                      onPress: () => _openAssessmentDialog(context, ref, item),
                      child: Text(item.evaluated ? '修改评教' : '去评教'),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _openAssessmentDialog(
    BuildContext context,
    WidgetRef ref,
    AssessmentItem item,
  ) async {
    await openAuthenticatedWebView(
      context,
      title: '学生课程学习反馈（评教）',
      url: CampusWebViewRegistry.courseAssessmentUrl,
      subtitle: item.name,
      onClosed: () {
        if (!mounted) return;
        ref.invalidate(assessmentListProvider);
      },
    );
  }
}

class _CourseScoreTab extends ConsumerStatefulWidget {
  const _CourseScoreTab();

  @override
  ConsumerState<_CourseScoreTab> createState() => _CourseScoreTabState();
}

class _CourseScoreTabState extends ConsumerState<_CourseScoreTab> {
  final TextEditingController _courseIdController = TextEditingController();
  int _modeIndex = 0; // 0 = 我的成绩 (默认首屏), 1 = 课程给分查询
  String? _selectedSemester;
  String _lookupFilter = '';
  registrar_sdk.CourseGrade? _quickSelectedGrade;

  @override
  void dispose() {
    _courseIdController.dispose();
    super.dispose();
  }

  void _submitLookup() {
    setState(() => _quickSelectedGrade = null);
    ref.read(thosCourseScoreProvider.notifier).lookup(_courseIdController.text);
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Row(
            children: [
              ThudoFilterPill(
                label: '我的成绩',
                selected: _modeIndex == 0,
                onPressed: () => setState(() => _modeIndex = 0),
              ),
              const SizedBox(width: 8),
              ThudoFilterPill(
                label: '课程给分查询',
                selected: _modeIndex == 1,
                onPressed: () => setState(() => _modeIndex = 1),
              ),
              const Spacer(),
              if (_modeIndex == 0)
                Text(
                  '自动加载本人成绩单',
                  style: textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
            ],
          ),
        ),
        Expanded(
          child: _modeIndex == 0
              ? _buildMyGradesView(context)
              : _buildCourseLookupView(context),
        ),
      ],
    );
  }

  Widget _buildMyGradesView(BuildContext context) {
    final asyncGrades = ref.watch(thuKitGradesProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () => ref.read(thuKitGradesProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        children: [
          asyncGrades.when(
            loading: () => const _LoadingCard(label: '正在加载我的成绩单…'),
            error: (error, _) => _ErrorCard(
              message: registrarFailureMessage(error),
              onRetry: () => ref.read(thuKitGradesProvider.notifier).refresh(),
            ),
            data: (result) {
              final allCourses = result.data.courses;
              if (allCourses.isEmpty) {
                return const _EmptyCard(
                  icon: Icons.school_outlined,
                  title: '暂无已发布成绩',
                  subtitle: '当前教务系统尚未查询到已发布的课程成绩记录。',
                );
              }
              final semesters = allCourses
                  .map((c) => c.semester.trim())
                  .where((s) => s.isNotEmpty)
                  .toSet()
                  .toList()
                ..sort((a, b) => b.compareTo(a));
              final activeSemester =
                  _selectedSemester != null &&
                      semesters.contains(_selectedSemester)
                  ? _selectedSemester
                  : null;
              final visibleCourses = activeSemester == null
                  ? allCourses
                  : allCourses
                        .where((c) => c.semester.trim() == activeSemester)
                        .toList(growable: false);

              double totalCredits = 0;
              double gpaCredits = 0;
              double gpaWeighted = 0;
              for (final c in visibleCourses) {
                totalCredits += c.credit;
                if (c.gradePoint != null && c.credit > 0) {
                  gpaCredits += c.credit;
                  gpaWeighted += c.gradePoint! * c.credit;
                }
              }
              final weightedGpa =
                  gpaCredits > 0 ? gpaWeighted / gpaCredits : null;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ThudoSurface(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _PhysicalScoreRing(
                              scoreText: weightedGpa != null
                                  ? weightedGpa.toStringAsFixed(2)
                                  : '—',
                              maxScore: 4.0,
                              icon: Icons.school_outlined,
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '个人成绩总览',
                                    style: textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    activeSemester == null
                                        ? '共 ${visibleCourses.length} 门课程 · 全部学期'
                                        : '共 ${visibleCourses.length} 门课程 · $activeSemester',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ThudoCardGrid(
                          minCardWidth: 160,
                          maxColumns: 3,
                          gap: 10,
                          equalHeights: true,
                          children: [
                            _MetricChip(
                              label: '已修课程',
                              value: '${visibleCourses.length} 门',
                            ),
                            _MetricChip(
                              label: '累计学分',
                              value: '${_formatCredit(totalCredits)} 学分',
                            ),
                            _MetricChip(
                              label: '加权绩点',
                              value: weightedGpa != null
                                  ? weightedGpa.toStringAsFixed(2)
                                  : '—',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (semesters.length > 1) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ThudoFilterPill(
                          label: '全部学期',
                          selected: activeSemester == null,
                          onPressed: () =>
                              setState(() => _selectedSemester = null),
                        ),
                        for (final sem in semesters)
                          ThudoFilterPill(
                            label: sem,
                            selected: activeSemester == sem,
                            onPressed: () =>
                                setState(() => _selectedSemester = sem),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  ThudoCardGrid(
                    minCardWidth: 320,
                    maxColumns: 2,
                    gap: 10,
                    equalHeights: true,
                    children: [
                      for (final course in visibleCourses)
                        _MyGradeCourseCard(course: course),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCourseLookupView(BuildContext context) {
    final asyncScore = ref.watch(thosCourseScoreProvider);
    final gradesAsync = ref.watch(thuKitGradesProvider);
    final programAsync = ref.watch(programCompletionProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    // Build courseName -> courseId lookup from program completion if available.
    final courseIdByName = <String, String>{};
    final planCourses = <({String name, String courseId})>[];
    final plan = programAsync.value;
    if (plan != null) {
      final seenIds = <String>{};
      for (final group in plan.courseSets) {
        for (final course in group.courses) {
          final id = course.courseId.trim();
          final name = course.name.trim();
          if (id.isNotEmpty && name.isNotEmpty) {
            courseIdByName.putIfAbsent(name, () => id);
            if (seenIds.add(id)) {
              planCourses.add((name: name, courseId: id));
            }
          }
        }
      }
    }

    final myCourses = gradesAsync.value?.data.courses ?? const [];
    final normalizedFilter = _lookupFilter.trim().toLowerCase();
    final filteredMyCourses = normalizedFilter.isEmpty
        ? myCourses
        : myCourses
              .where((c) {
                final id = courseIdByName[c.courseName] ?? '';
                return c.courseName.toLowerCase().contains(normalizedFilter) ||
                    id.toLowerCase().contains(normalizedFilter);
              })
              .toList(growable: false);
    final filteredPlanCourses = normalizedFilter.isEmpty
        ? planCourses
        : planCourses
              .where(
                (c) =>
                    c.name.toLowerCase().contains(normalizedFilter) ||
                    c.courseId.toLowerCase().contains(normalizedFilter),
              )
              .toList(growable: false);

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(thosCourseScoreProvider.notifier).refresh();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        children: [
          ThudoSurface(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '按课程号或课程名查询单科成绩',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: ThudoTextField(
                        key: const ValueKey('course-score-lookup-input'),
                        controller: _courseIdController,
                        textInputAction: TextInputAction.search,
                        onChanged: (value) =>
                            setState(() => _lookupFilter = value),
                        onSubmitted: (_) => _submitLookup(),
                        hint: '输入 8 位课程号或课程名称过滤，例如 10421055 / 微积分',
                      ),
                    ),
                    const SizedBox(width: 10),
                    _foruiButton(
                      context,
                      variant: FButtonVariant.primary,
                      size: FButtonSizeVariant.sm,
                      onPress: _submitLookup,
                      child: const Text('查询'),
                    ),
                  ],
                ),
                if (filteredMyCourses.isNotEmpty ||
                    filteredPlanCourses.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    normalizedFilter.isEmpty
                        ? '从我的成绩快捷点选'
                        : '匹配的课程（点击即查）',
                    style: textTheme.labelMedium?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final course in filteredMyCourses.take(20)) ...[
                          ThudoFilterPill(
                            label: courseIdByName[course.courseName] != null
                                ? '${course.courseName} (${courseIdByName[course.courseName]})'
                                : course.courseName,
                            selected:
                                _quickSelectedGrade?.courseName ==
                                    course.courseName &&
                                _quickSelectedGrade?.semester ==
                                    course.semester,
                            onPressed: () {
                              final matchedId =
                                  courseIdByName[course.courseName];
                              if (matchedId != null && matchedId.isNotEmpty) {
                                _courseIdController.text = matchedId;
                                setState(() {
                                  _lookupFilter = matchedId;
                                  _quickSelectedGrade = course;
                                });
                                ref
                                    .read(thosCourseScoreProvider.notifier)
                                    .lookup(matchedId);
                              } else {
                                setState(() => _quickSelectedGrade = course);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                        for (final item in filteredPlanCourses.take(15))
                          if (!filteredMyCourses.any(
                            (c) => c.courseName == item.name,
                          )) ...[
                            ThudoFilterPill(
                              label: '${item.name} (${item.courseId})',
                              selected:
                                  _courseIdController.text.trim() ==
                                  item.courseId,
                              onPressed: () {
                                _courseIdController.text = item.courseId;
                                setState(() {
                                  _lookupFilter = item.courseId;
                                  _quickSelectedGrade = null;
                                });
                                _submitLookup();
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_quickSelectedGrade != null) ...[
            const SizedBox(height: 12),
            _MyGradeCourseCard(course: _quickSelectedGrade!),
          ],
          const SizedBox(height: 14),
          asyncScore.when(
            loading: () => const _LoadingCard(label: '正在查询课程成绩…'),
            error: (error, _) => _ErrorCard(
              message: academicExtraErrorMessage(error),
              onRetry: _submitLookup,
            ),
            data: (score) {
              if (score == null) {
                if (_quickSelectedGrade != null) {
                  return const SizedBox.shrink();
                }
                return const _EmptyCard(
                  icon: Icons.search_rounded,
                  title: '输入课程号或点选上方课程开始查询',
                  subtitle: '支持从我的成绩快捷点选，或输入 8 位课程号实时查询单科成绩与学分。',
                );
              }
              if (score.empty) {
                return const _EmptyCard(
                  icon: Icons.inbox_outlined,
                  title: '未查询到该课程成绩',
                  subtitle: '请核对课程号或等待教务系统发布成绩后重试。',
                );
              }
              return ThudoSurface(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _IconBadge(
                          icon: Icons.grade_outlined,
                          backgroundColor: colors.primarySoft,
                          foregroundColor: colors.primary,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            score.name,
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ThudoCardGrid(
                      minCardWidth: 160,
                      maxColumns: 2,
                      gap: 10,
                      equalHeights: true,
                      children: [
                        _MetricChip(
                          label: '成绩',
                          value: score.grade.isNotEmpty ? score.grade : '—',
                        ),
                        _MetricChip(
                          label: '学分',
                          value: score.credit != null
                              ? '${_formatCredit(score.credit!)} 学分'
                              : '—',
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MyGradeCourseCard extends StatelessWidget {
  const _MyGradeCourseCard({required this.course});

  final registrar_sdk.CourseGrade course;

  Color _gradeAccent(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final g = course.grade.trim().toUpperCase();
    if (g.startsWith('A')) return tokens.success;
    if (g.startsWith('B')) return scheme.primary;
    if (g == 'P' || g == 'EX' || g == '通过' || g == '免修') {
      return tokens.info;
    }
    if (g.startsWith('C') || g.startsWith('D')) return tokens.warning;
    if (g == 'F' || g == 'W') return tokens.danger;
    return scheme.primary;
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final accent = _gradeAccent(context);
    final gradeText = course.grade.trim().isEmpty ? '—' : course.grade.trim();
    final gpText = course.gradePoint != null
        ? '绩点 ${course.gradePoint!.toStringAsFixed(1)}'
        : '无绩点';

    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        gradeText,
                        style: textTheme.titleSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            course.courseName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${course.semester} · ${_formatCredit(course.credit)} 学分 · $gpText',
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.muted,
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
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared UI helpers
// ---------------------------------------------------------------------------

class _IconBadge extends StatelessWidget {
  const _IconBadge({
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: SizedBox.square(
        dimension: 46,
        child: Icon(icon, color: foregroundColor),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: textTheme.labelSmall?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhysicalScoreRing extends StatelessWidget {
  const _PhysicalScoreRing({
    required this.scoreText,
    this.maxScore = 100.0,
    this.icon = Icons.fitness_center_outlined,
  });

  final String scoreText;
  final double maxScore;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final match = RegExp(r'\d+(?:\.\d+)?').firstMatch(scoreText);
    final score = match == null ? null : double.tryParse(match.group(0)!);
    final progress = score == null
        ? 0.0
        : (score / maxScore).clamp(0.0, 1.0);
    final accent = score == null
        ? scheme.primary
        : progress >= 0.9
        ? tokens.success
        : progress >= 0.8
        ? scheme.primary
        : progress >= 0.6
        ? tokens.warning
        : tokens.danger;

    return SizedBox(
      width: 64,
      height: 64,
      child: CustomPaint(
        painter: _PhysicalScoreRingPainter(
          progress: progress,
          accent: accent,
          trackColor: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
        child: Center(
          child: icon != null
              ? Icon(icon, size: 22, color: accent)
              : Text(
                  scoreText,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
      ),
    );
  }
}

class _PhysicalScoreRingPainter extends CustomPainter {
  const _PhysicalScoreRingPainter({
    required this.progress,
    required this.accent,
    required this.trackColor,
  });

  final double progress;
  final Color accent;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 4;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5,
    );
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PhysicalScoreRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.trackColor != trackColor;
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: foregroundColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        children: [
          const ThudoActivityIndicator(),
          const SizedBox(height: 14),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 26),
      child: Column(
        children: [
          Icon(icon, size: 34, color: colors.muted),
          const SizedBox(height: 10),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
      child: Column(
        children: [
          Icon(Icons.error_outline_rounded, size: 34, color: colors.danger),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          _foruiButton(
        context,
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: onRetry,
            prefix: const Icon(Icons.refresh_rounded, size: 16),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

String _formatCredit(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toString();

String _courseSetKindLabel(ProgramCourseSetKind kind) => switch (kind) {
  ProgramCourseSetKind.compulsory => '必修',
  ProgramCourseSetKind.restricted => '限选',
  ProgramCourseSetKind.elective => '任选',
  ProgramCourseSetKind.excluded => '计划外',
};

String _physicalExamItemLabel(String key) => switch (key) {
  'bmi' => '身体质量指数 (BMI)',
  'vital_capacity' => '肺活量',
  'sprint_50m' => '50米跑',
  'sit_and_reach' => '坐位体前屈',
  'standing_long_jump' => '立定跳远',
  'pull_up' => '引体向上',
  'sit_up' => '一分钟仰卧起坐',
  'run_800m' => '800米跑',
  'run_1000m' => '1000米跑',
  _ => key,
};


class _ProgramPlanActionsBar extends StatelessWidget {
  const _ProgramPlanActionsBar();

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(14),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _foruiButton(
        context,
            key: const ValueKey('program-major-plan-btn'),
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: () => openAuthenticatedWebView(
              context,
              title: '本专业培养方案',
              url: CampusWebViewRegistry.majorCurriculumPlanUrl,
              subtitle: '免登录培养方案查询',
            ),
            prefix: const Icon(Icons.menu_book_outlined, size: 16),
            child: const Text('本专业培养方案'),
          ),
          _foruiButton(
        context,
            key: const ValueKey('program-personal-plan-btn'),
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: () => openAuthenticatedWebView(
              context,
              title: '制定个人培养计划',
              url: CampusWebViewRegistry.personalStudyPlanUrl,
              subtitle: '免登录个人培养计划',
            ),
            prefix: const Icon(Icons.edit_note_rounded, size: 16),
            child: const Text('制定个人培养计划'),
          ),
          _foruiButton(
        context,
            key: const ValueKey('program-graduate-full-plan-btn'),
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: () => showThudoDialog<void>(
              context: context,
              builder: (_) => const _GraduateFullPlanDialog(),
            ),
            prefix: const Icon(Icons.school_outlined, size: 16),
            child: const Text('查看研究生完整培养计划'),
          ),
          _foruiButton(
            context,
            key: const ValueKey('program-graduate-progress-print-btn'),
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const GraduateProgressAndSelfPrintPage(),
              ),
            ),
            prefix: const Icon(Icons.fact_check_outlined, size: 16),
            child: const Text('培养环节与自助打印'),
          ),
        ],
      ),
    );
  }
}

class _GraduateFullPlanDialog extends ConsumerStatefulWidget {
  const _GraduateFullPlanDialog();

  @override
  ConsumerState<_GraduateFullPlanDialog> createState() =>
      _GraduateFullPlanDialogState();
}

class _GraduateFullPlanDialogState
    extends ConsumerState<_GraduateFullPlanDialog> {
  runtime_api.FullProgramResultDto? _result;
  String? _error;
  bool _loading = true;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  rust_program.CourseSetKind? _selectedKind;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      if (runtime is! SafeCampusActionsRuntimeGateway) {
        throw StateError('当前运行时暂不支持读取研究生完整培养计划');
      }
      final safeGateway = runtime as SafeCampusActionsRuntimeGateway;
      final result = await safeGateway.loadGraduateFullPlan();
      if (!mounted) return;
      if (result.error != null && result.error!.trim().isNotEmpty) {
        setState(() {
          _result = result;
          _error = result.error!.trim();
          _loading = false;
        });
        return;
      }
      setState(() {
        _result = result;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = runtimeErrorMessage(error);
        _loading = false;
      });
    }
  }

  String _kindLabel(rust_program.CourseSetKind kind) => switch (kind) {
    rust_program.CourseSetKind.compulsory => '必修',
    rust_program.CourseSetKind.restricted => '限选',
    rust_program.CourseSetKind.elective => '任选',
    rust_program.CourseSetKind.excluded => '计划外',
  };

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final courseSets = _result?.plan.courseSets ?? const [];

    return ThudoDialog(
      title: const Text('研究生完整培养计划'),
      constraints: const BoxConstraints(minWidth: 320, maxWidth: 620),
      body: SizedBox(
        width: 560,
        height: 440,
        child: _loading
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThudoActivityIndicator(),
                    SizedBox(height: 12),
                    Text('正在读取研究生完整培养计划…'),
                  ],
                ),
              )
            : _error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _foruiButton(
        context,
                      variant: FButtonVariant.secondary,
                      size: FButtonSizeVariant.sm,
                      onPress: _load,
                      child: const Text('重试'),
                    ),
                  ],
                ),
              )
            : courseSets.isEmpty
            ? const Center(child: Text('暂无研究生完整培养计划数据'))
            : Builder(
                builder: (context) {
                  double totalCredits = 0;
                  double compulsoryCredits = 0;
                  double restrictedCredits = 0;
                  double electiveCredits = 0;
                  int totalCourses = 0;
                  for (final group in courseSets) {
                    for (final c in group.courses) {
                      totalCourses++;
                      totalCredits += c.credit;
                      switch (group.kind) {
                        case rust_program.CourseSetKind.compulsory:
                          compulsoryCredits += c.credit;
                        case rust_program.CourseSetKind.restricted:
                          restrictedCredits += c.credit;
                        case rust_program.CourseSetKind.elective:
                          electiveCredits += c.credit;
                        case rust_program.CourseSetKind.excluded:
                          break;
                      }
                    }
                  }
                  final query = _searchQuery.trim().toLowerCase();
                  final filteredGroups = [
                    for (final group in courseSets)
                      if (_selectedKind == null || group.kind == _selectedKind)
                        () {
                          final matchingCourses = query.isEmpty
                              ? group.courses
                              : group.courses
                                    .where(
                                      (c) =>
                                          c.name.toLowerCase().contains(
                                            query,
                                          ) ||
                                          c.courseId.toLowerCase().contains(
                                            query,
                                          ) ||
                                          group.name.toLowerCase().contains(
                                            query,
                                          ),
                                    )
                                    .toList(growable: false);
                          if (query.isEmpty || matchingCourses.isNotEmpty) {
                            return (group: group, courses: matchingCourses);
                          }
                          return null;
                        }(),
                  ].nonNulls.toList(growable: false);
                  final compulsoryRatio = totalCredits > 0
                      ? (compulsoryCredits / totalCredits).clamp(0.0, 1.0)
                      : 0.0;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ThudoSurface(
                        tone: ThudoSurfaceTone.subtle,
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '计划总学分 ${_formatCredit(totalCredits)}',
                                  style: textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '共 $totalCourses 门课',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: compulsoryRatio,
                                minHeight: 6,
                                backgroundColor: colors.border.withValues(
                                  alpha: 0.4,
                                ),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  colors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '必修 ${_formatCredit(compulsoryCredits)} · 限选 ${_formatCredit(restrictedCredits)} · 任选 ${_formatCredit(electiveCredits)} 学分',
                              style: textTheme.labelSmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      ThudoTextField(
                        key: const ValueKey('graduate-full-plan-search'),
                        controller: _searchController,
                        hint: '搜索课程名称或课程号…',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ThudoFilterPill(
                              label: '全部',
                              selected: _selectedKind == null,
                              onPressed: () =>
                                  setState(() => _selectedKind = null),
                            ),
                            const SizedBox(width: 6),
                            for (final kind
                                in rust_program.CourseSetKind.values) ...[
                              ThudoFilterPill(
                                label: _kindLabel(kind),
                                selected: _selectedKind == kind,
                                onPressed: () =>
                                    setState(() => _selectedKind = kind),
                              ),
                              const SizedBox(width: 6),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: filteredGroups.isEmpty
                            ? const Center(child: Text('未找到匹配的培养计划课程'))
                            : ListView.separated(
                                itemCount: filteredGroups.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final entry = filteredGroups[index];
                                  final group = entry.group;
                                  final courses = entry.courses;
                                  return ThudoSurface(
                                    tone: ThudoSurfaceTone.subtle,
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                group.name,
                                                style: textTheme.titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: colors.primarySoft,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                _kindLabel(group.kind),
                                                style: textTheme.labelSmall
                                                    ?.copyWith(
                                                      color: colors.primary,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (courses.isEmpty) ...[
                                          const SizedBox(height: 8),
                                          Text(
                                            '该课程组暂无课程',
                                            style: textTheme.bodySmall
                                                ?.copyWith(color: colors.muted),
                                          ),
                                        ] else ...[
                                          const SizedBox(height: 8),
                                          for (final course in courses)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 4,
                                                  ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '${course.name} (${course.courseId})',
                                                      style: textTheme.bodySmall
                                                          ?.copyWith(
                                                            color: colors.ink,
                                                          ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    '${_formatCredit(course.credit)} 学分',
                                                    style: textTheme.labelSmall
                                                        ?.copyWith(
                                                          color: colors.muted,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),
      ),
      actions: [
        if (!_loading)
          _foruiButton(
        context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _load,
            child: const Text('刷新'),
          ),
        _foruiButton(
        context,
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: MainAxisSize.min,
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

// ---------------------------------------------------------------------------
// 研究生培养环节总览与自助打印记录（只读视图，打印申请在免登录 WebView 中完成）
// ---------------------------------------------------------------------------

class GraduateProgressAndSelfPrintPage extends ConsumerStatefulWidget {
  const GraduateProgressAndSelfPrintPage({super.key});

  @override
  ConsumerState<GraduateProgressAndSelfPrintPage> createState() =>
      _GraduateProgressAndSelfPrintPageState();
}

class _GraduateProgressAndSelfPrintPageState
    extends ConsumerState<GraduateProgressAndSelfPrintPage> {
  String _selectedPrintKind = 'transcript';

  void _refreshAll() {
    ref.invalidate(infoGraduateProgressProvider);
    ref.invalidate(infoSelfPrintApplicationsProvider('transcript'));
    ref.invalidate(infoSelfPrintApplicationsProvider('enrollment'));
  }

  Future<void> _onPullRefresh() async {
    _refreshAll();
    try {
      await Future.wait([
        ref.read(infoGraduateProgressProvider.future),
        ref.read(infoSelfPrintApplicationsProvider(_selectedPrintKind).future),
      ]);
    } on Object {
      // Error states are rendered by each section watcher.
    }
  }

  @override
  Widget build(BuildContext context) {
    final progressAsync = ref.watch(infoGraduateProgressProvider);
    final printAsync = ref.watch(
      infoSelfPrintApplicationsProvider(_selectedPrintKind),
    );
    final isLoading = progressAsync.isLoading || printAsync.isLoading;
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return _AcademicStandaloneScaffold(
      title: '培养环节与自助打印',
      showRefresh: true,
      onRefresh: isLoading ? null : _refreshAll,
      child: RefreshIndicator(
        onRefresh: _onPullRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            ThudoSurface(
              tone: ThudoSurfaceTone.subtle,
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '本页仅提供培养环节进度与自助打印记录的只读查询，新增打印或盖章申请请前往免登录官方页面办理。',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _foruiButton(
                    context,
                    key: const ValueKey('self-print-webview-apply-btn'),
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    onPress: () => openAuthenticatedWebView(
                      context,
                      title: '打印成绩单申请',
                      url: CampusWebViewRegistry.printTranscriptRequestUrl,
                      subtitle: '免登录自助打印申请',
                    ),
                    prefix: const Icon(Icons.open_in_new_rounded, size: 15),
                    child: const Text('前往打印申请'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '培养环节总览',
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            progressAsync.when(
              loading: () => const _LoadingCard(label: '正在读取研究生培养环节总览…'),
              error: (error, _) => _ErrorCard(
                message: infoPortalFailureMessage(error),
                onRetry: () => ref.invalidate(infoGraduateProgressProvider),
              ),
              data: (overview) => _GraduateProgressSections(overview: overview),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '自助打印记录',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    _foruiButton(
                      context,
                      key: const ValueKey('self-print-kind-transcript'),
                      variant: _selectedPrintKind == 'transcript'
                          ? FButtonVariant.primary
                          : FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress: () =>
                          setState(() => _selectedPrintKind = 'transcript'),
                      child: const Text('成绩单记录'),
                    ),
                    _foruiButton(
                      context,
                      key: const ValueKey('self-print-kind-enrollment'),
                      variant: _selectedPrintKind == 'enrollment'
                          ? FButtonVariant.primary
                          : FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress: () =>
                          setState(() => _selectedPrintKind = 'enrollment'),
                      child: const Text('在学证明记录'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            printAsync.when(
              loading: () => const _LoadingCard(label: '正在读取自助打印记录…'),
              error: (error, _) => _ErrorCard(
                message: infoPortalFailureMessage(error),
                onRetry: () => ref.invalidate(
                  infoSelfPrintApplicationsProvider(_selectedPrintKind),
                ),
              ),
              data: (records) => _SelfPrintRecordsList(
                kind: _selectedPrintKind,
                records: records,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GraduateProgressSections extends StatelessWidget {
  const _GraduateProgressSections({required this.overview});

  final GraduateProgressOverview overview;

  ({String label, Color fg, Color bg, IconData icon}) _resolveSectionStatus(
    BuildContext context,
    OverviewColors colors,
    List<List<String>> rows,
  ) {
    final tokens = ThudoThemeExtension.of(context);
    final joined = rows.expand((r) => r).join(' ');
    if (joined.contains('通过') ||
        joined.contains('已完成') ||
        joined.contains('合格') ||
        joined.contains('已提交')) {
      return (
        label: '已完成',
        fg: tokens.success,
        bg: tokens.success.withValues(alpha: 0.14),
        icon: Icons.check_rounded,
      );
    }
    if (joined.contains('进行中') ||
        joined.contains('审核') ||
        joined.contains('待')) {
      return (
        label: '进行中',
        fg: colors.amber,
        bg: colors.amberSoft,
        icon: Icons.hourglass_bottom_rounded,
      );
    }
    if (rows.isNotEmpty) {
      return (
        label: '已记录',
        fg: colors.primary,
        bg: colors.primarySoft,
        icon: Icons.article_outlined,
      );
    }
    return (
      label: '未开始',
      fg: colors.muted,
      bg: colors.surfaceSubtle,
      icon: Icons.radio_button_unchecked_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    if (overview.sections.isEmpty) {
      return const _EmptyCard(
        icon: Icons.fact_check_outlined,
        title: '暂无培养环节总览记录',
        subtitle: '如为研究生身份，下拉刷新可重新同步培养环节状态。',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < overview.sections.length; i++) ...[
          Builder(
            builder: (context) {
              final section = overview.sections[i];
              final status = _resolveSectionStatus(
                context,
                colors,
                section.rows,
              );
              final isLast = i == overview.sections.length - 1;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 28,
                      child: Column(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: status.bg,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: status.fg.withValues(alpha: 0.6),
                                width: 1.5,
                              ),
                            ),
                            child: Icon(
                              status.icon,
                              size: 14,
                              color: status.fg,
                            ),
                          ),
                          if (!isLast)
                            Expanded(
                              child: Container(
                                width: 2,
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                color: colors.border,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                        child: ThudoSurface(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      section.title.isEmpty
                                          ? '培养环节 ${i + 1}'
                                          : section.title,
                                      style: textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _StatusPill(
                                    label: status.label,
                                    backgroundColor: status.bg,
                                    foregroundColor: status.fg,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              if (section.rows.isEmpty)
                                Text(
                                  '暂无明细',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                  ),
                                )
                              else
                                for (final row in section.rows)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 5,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            row.isNotEmpty ? row.first : '',
                                            style: textTheme.bodyMedium
                                                ?.copyWith(color: colors.ink),
                                          ),
                                        ),
                                        if (row.length > 1) ...[
                                          const SizedBox(width: 12),
                                          Text(
                                            row.skip(1).join(' · '),
                                            style: textTheme.bodySmall
                                                ?.copyWith(
                                                  color: colors.muted,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _SelfPrintRecordsList extends StatelessWidget {
  const _SelfPrintRecordsList({required this.kind, required this.records});

  final String kind;
  final List<SelfPrintApplication> records;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    if (records.isEmpty) {
      return _EmptyCard(
        icon: Icons.print_outlined,
        title: kind == 'transcript' ? '暂无成绩单打印记录' : '暂无在学证明打印记录',
        subtitle: '可通过上方“前往打印申请”在官方免登录页面发起新申请。',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < records.length; i++) ...[
          ThudoSurface(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _IconBadge(
                  icon: Icons.description_outlined,
                  backgroundColor: colors.primarySoft,
                  foregroundColor: colors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        records[i].titleOrType.isEmpty
                            ? (kind == 'transcript' ? '成绩单申请' : '在学证明申请')
                            : records[i].titleOrType,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          if (records[i].createdAt.trim().isNotEmpty)
                            records[i].createdAt.trim(),
                          if (records[i].copies > 0) '${records[i].copies} 份',
                        ].join(' · '),
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (records[i].status.trim().isNotEmpty) ...[
                  const SizedBox(width: 8),
                  _StatusPill(
                    label: records[i].status.trim(),
                    backgroundColor: colors.primarySoft,
                    foregroundColor: colors.primary,
                  ),
                ],
              ],
            ),
          ),
          if (i != records.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}
