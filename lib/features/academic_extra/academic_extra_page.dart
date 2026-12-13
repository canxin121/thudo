import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/assessment.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/info_portal.dart';
import 'package:thukit/physical_exam.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/program.dart' hide ReadResult, ThuKitClient;

import '../../core/core.dart' hide ThudoColors, ThudoSurface, ThudoSurfaceTone;
import '../../data/campus_runtime.dart';
import '../../src/rust/api/runtime.dart' as runtime_api;
import '../../src/rust/program_read.dart' as rust_program;
import 'package:thukit/registrar_calendar.dart' as registrar_sdk;

import '../../state/campus_auth_controller.dart';
import '../../state/thukit_academic_extra_controller.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../../state/thukit_registrar_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart'
    show ThudoSurface, ThudoSurfaceTone;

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
                        child: const _CourseScoreTab(initialModeIndex: 1),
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
    final tokens = colors.tokens;
    final textTheme = Theme.of(context).textTheme;

    double totalRequiredCredit = 0;
    int completedSetCount = 0;
    for (final set in completion.courseSets) {
      if (set.fullCompleted) {
        completedSetCount++;
      }
      if (set.kind != ProgramCourseSetKind.excluded &&
          set.requiredCredit != null &&
          set.requiredCredit! > 0) {
        totalRequiredCredit += set.requiredCredit!;
      }
    }
    final allSetsCompleted =
        completion.courseSets.isNotEmpty &&
        completedSetCount == completion.courseSets.length;
    final double? overallProgress = totalRequiredCredit > 0
        ? (completion.completedCredit / totalRequiredCredit).clamp(0.0, 1.0)
        : completion.courseSets.isNotEmpty
        ? (completedSetCount / completion.courseSets.length).clamp(0.0, 1.0)
        : null;
    final overallAccent = allSetsCompleted
        ? tokens.success
        : (overallProgress ?? 0.0) >= 0.8
        ? colors.primary
        : tokens.warning;
    final overallTone = allSetsCompleted
        ? ThudoStatusTone.success
        : (overallProgress ?? 0.0) >= 0.8
        ? ThudoStatusTone.primary
        : ThudoStatusTone.warning;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          padding: const EdgeInsets.all(20),
          leadingAccentColor: overallAccent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ThudoProgressRing(
                    value: overallProgress ?? 0.0,
                    size: 64,
                    strokeWidth: 6,
                    activeColor: overallAccent,
                    centerText: overallProgress != null
                        ? '${(overallProgress * 100).round()}%'
                        : '—',
                    centerTextStyle: textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: overallAccent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '方案内已完成学分',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                            if (completion.courseSets.isNotEmpty)
                              ThudoStatusPill(
                                label: allSetsCompleted
                                    ? '已完成'
                                    : '已完成 $completedSetCount/${completion.courseSets.length} 组',
                                tone: overallTone,
                                icon: allSetsCompleted
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.school_outlined,
                                compact: true,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(
                              child: Text(
                                '${_formatCredit(completion.completedCredit)} 学分',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: overallAccent,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            if (totalRequiredCredit > 0) ...[
                              const SizedBox(width: 6),
                              Text(
                                '/ ${_formatCredit(totalRequiredCredit)} 学分',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (completion.completedCredit > 0) ...[
                ThudoSegmentedBar(
                  height: 8,
                  borderRadius: 4,
                  showLegend: true,
                  segments: [
                    if (completion.compulsoryCredit > 0)
                      ThudoSegment(
                        value: completion.compulsoryCredit,
                        color: colors.primary,
                        label: '必修 ${_formatCredit(completion.compulsoryCredit)}',
                      ),
                    if (completion.restrictedCredit > 0)
                      ThudoSegment(
                        value: completion.restrictedCredit,
                        color: colors.violet,
                        label: '限选 ${_formatCredit(completion.restrictedCredit)}',
                      ),
                    if (completion.electiveCredit > 0)
                      ThudoSegment(
                        value: completion.electiveCredit,
                        color: colors.amber,
                        label: '任选 ${_formatCredit(completion.electiveCredit)}',
                      ),
                  ],
                ),
                const SizedBox(height: 14),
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
            leadingAccentColor: tokens.warning,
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
    final tokens = colors.tokens;
    final textTheme = Theme.of(context).textTheme;
    final requiredCredit = courseSet.requiredCredit;
    final completedCredit = courseSet.completedCredit;
    final hasCreditProgress =
        requiredCredit != null &&
        requiredCredit > 0 &&
        completedCredit != null;
    final electedCredit = courseSet.courses
        .where((c) => c.state == ProgramCourseState.elected)
        .fold<double>(0.0, (sum, c) => sum + c.credit);
    final remainingCredit = hasCreditProgress
        ? math.max(0.0, requiredCredit - completedCredit - electedCredit)
        : 0.0;

    final completedCourseCount = courseSet.courses
        .where((c) => c.state == ProgramCourseState.completed)
        .length;
    final electedCourseCount = courseSet.courses
        .where((c) => c.state == ProgramCourseState.elected)
        .length;
    final notCompletedCourseCount = courseSet.courses
        .where((c) => c.state == ProgramCourseState.notCompleted)
        .length;

    final trackColor = colors.border.withValues(alpha: 0.45);
    final accentColor = courseSet.fullCompleted
        ? tokens.success
        : (hasCreditProgress && completedCredit > 0) ||
              completedCourseCount > 0 ||
              electedCourseCount > 0
        ? tokens.warning
        : colors.muted;
    final kindTone = switch (courseSet.kind) {
      ProgramCourseSetKind.compulsory => ThudoStatusTone.primary,
      ProgramCourseSetKind.restricted => ThudoStatusTone.info,
      ProgramCourseSetKind.elective => ThudoStatusTone.warning,
      ProgramCourseSetKind.excluded => ThudoStatusTone.neutral,
    };

    final List<ThudoSegment> barSegments;
    if (hasCreditProgress) {
      barSegments = [
        if (completedCredit > 0)
          ThudoSegment(
            value: completedCredit,
            color: courseSet.fullCompleted ? tokens.success : colors.primary,
          ),
        if (electedCredit > 0)
          ThudoSegment(value: electedCredit, color: colors.violet),
        if (remainingCredit > 0)
          ThudoSegment(value: remainingCredit, color: trackColor),
      ];
    } else if (courseSet.courses.isNotEmpty) {
      barSegments = [
        if (completedCourseCount > 0)
          ThudoSegment(
            value: completedCourseCount.toDouble(),
            color: courseSet.fullCompleted ? tokens.success : colors.primary,
          ),
        if (electedCourseCount > 0)
          ThudoSegment(
            value: electedCourseCount.toDouble(),
            color: colors.violet,
          ),
        if (notCompletedCourseCount > 0)
          ThudoSegment(
            value: notCompletedCourseCount.toDouble(),
            color: trackColor,
          ),
      ];
    } else {
      barSegments = const [];
    }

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
      leadingAccentColor: accentColor,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  courseSet.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ThudoStatusPill(
                label: _courseSetKindLabel(courseSet.kind),
                tone: kindTone,
                compact: true,
              ),
              const SizedBox(width: 6),
              ThudoStatusPill(
                label: courseSet.fullCompleted ? '已完成' : '进行中',
                tone: courseSet.fullCompleted
                    ? ThudoStatusTone.success
                    : ThudoStatusTone.warning,
                icon: courseSet.fullCompleted
                    ? Icons.check_circle_outline_rounded
                    : Icons.schedule_rounded,
                compact: true,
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
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
              if (barSegments.isNotEmpty) ...[
                const SizedBox(height: 8),
                ThudoSegmentedBar(
                  height: 6,
                  borderRadius: 3,
                  trackColor: trackColor,
                  segments: barSegments,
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
    final (stateLabel, stateTone) = switch (course.state) {
      ProgramCourseState.completed => ('已修', ThudoStatusTone.success),
      ProgramCourseState.elected => ('已选', ThudoStatusTone.info),
      ProgramCourseState.notCompleted => ('未修', ThudoStatusTone.neutral),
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
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ThudoStatusPill(label: stateLabel, tone: stateTone, compact: true),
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
    final tokens = colors.tokens;
    final textTheme = Theme.of(context).textTheme;
    final hasExemption =
        (report.exemption != null && report.exemption!.trim().isNotEmpty) ||
        (report.exemptionReason != null &&
            report.exemptionReason!.trim().isNotEmpty);

    final rawTotal = report.total?.trim() ?? '';
    final totalScore = _parseNumericScore(rawTotal);
    final totalProgress = totalScore == null
        ? 0.0
        : (totalScore / 100.0).clamp(0.0, 1.0);
    final totalTier = _resolvePhysicalScoreTier(context, totalScore);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          padding: const EdgeInsets.all(20),
          leadingAccentColor: totalTier.color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ThudoProgressRing(
                    value: totalProgress,
                    size: 68,
                    strokeWidth: 6,
                    activeColor: totalTier.color,
                    center: Icon(
                      Icons.fitness_center_outlined,
                      size: 22,
                      color: totalTier.color,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '体测总分',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          rawTotal.isNotEmpty ? rawTotal : '—',
                          style: textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: totalTier.color,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (totalTier.label != null)
                              ThudoStatusPill(
                                label: totalTier.label!,
                                tone: totalTier.tone,
                                icon: totalTier.icon,
                                compact: true,
                              ),
                            if (report.physicalEducationGrade != null &&
                                report.physicalEducationGrade!.isNotEmpty)
                              ThudoStatusPill(
                                label: '体育成绩 ${report.physicalEducationGrade}',
                                tone: ThudoStatusTone.primary,
                                compact: true,
                              ),
                          ],
                        ),
                      ],
                    ),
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
            leadingAccentColor: tokens.warning,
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
        const SizedBox(height: 16),
        if (report.items.isEmpty)
          const _EmptyCard(
            icon: Icons.list_alt_outlined,
            title: '暂无分项体测数据',
            subtitle: '系统未返回具体分项测试记录。',
          )
        else ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              '分项测试详情',
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (var i = 0; i < report.items.length; i++) ...[
            Builder(
              builder: (context) {
                final item = report.items[i];
                final rawScore = item.score?.trim() ?? '';
                final numericScore = _parseNumericScore(rawScore);
                final ratio = numericScore == null
                    ? null
                    : (numericScore / 100.0).clamp(0.0, 1.0);
                final tier = _resolvePhysicalScoreTier(context, numericScore);
                final trackColor = colors.border.withValues(alpha: 0.4);
                return ThudoSurface(
                  leadingAccentColor: tier.color,
                  padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  _physicalExamItemLabel(item.key),
                                  style: textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (tier.label != null)
                                  ThudoStatusPill(
                                    label: tier.label!,
                                    tone: tier.tone,
                                    compact: true,
                                  ),
                              ],
                            ),
                          ),
                          if (item.measurement != null &&
                              item.measurement!.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text(
                              item.measurement!,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(width: 12),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 56),
                            child: Text(
                              rawScore.isNotEmpty ? '$rawScore 分' : '—',
                              textAlign: TextAlign.right,
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: tier.color,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (ratio != null) ...[
                        const SizedBox(height: 8),
                        ThudoSegmentedBar(
                          height: 5,
                          borderRadius: 3,
                          gap: 0,
                          trackColor: trackColor,
                          segments: [
                            if (ratio > 0)
                              ThudoSegment(value: ratio, color: tier.color),
                            if (ratio < 1.0)
                              ThudoSegment(
                                value: 1.0 - ratio,
                                color: trackColor,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            if (i != report.items.length - 1) const SizedBox(height: 10),
          ],
        ],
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
    final tokens = colors.tokens;
    final textTheme = Theme.of(context).textTheme;
    final evaluatedCount = list.items.where((item) => item.evaluated).length;
    final pendingCount = list.length - evaluatedCount;
    final allEvaluated = pendingCount == 0;
    final summaryAccent = allEvaluated ? tokens.success : tokens.warning;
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
          leadingAccentColor: summaryAccent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _IconBadge(
                    icon: allEvaluated
                        ? Icons.check_circle_outline_rounded
                        : Icons.rate_review_outlined,
                    backgroundColor: summaryAccent.withValues(alpha: 0.14),
                    foregroundColor: summaryAccent,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '共 ${list.length} 门评教课程',
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            ThudoStatusPill(
                              label: allEvaluated
                                  ? '全部完成'
                                  : '待评 $pendingCount 门',
                              tone: allEvaluated
                                  ? ThudoStatusTone.success
                                  : ThudoStatusTone.warning,
                              compact: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '已评 $evaluatedCount 门 · 待评 $pendingCount 门',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ThudoFilterPill(
                    key: const ValueKey('assessment-only-pending-toggle'),
                    label: '仅看待评教 ($pendingCount)',
                    selected: _onlyPending,
                    onPressed: () =>
                        setState(() => _onlyPending = !_onlyPending),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ThudoSegmentedBar(
                height: 8,
                borderRadius: 4,
                showLegend: true,
                segments: [
                  if (evaluatedCount > 0)
                    ThudoSegment(
                      value: evaluatedCount.toDouble(),
                      color: tokens.success,
                      label: '已评 $evaluatedCount',
                    ),
                  if (pendingCount > 0)
                    ThudoSegment(
                      value: pendingCount.toDouble(),
                      color: tokens.warning,
                      label: '待评 $pendingCount',
                    ),
                ],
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
                leadingAccentColor: item.evaluated
                    ? tokens.success
                    : tokens.warning,
                padding: const EdgeInsets.fromLTRB(18, 14, 16, 14),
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
                          ThudoStatusPill(
                            label: item.evaluated ? '已评教' : '待评教',
                            tone: item.evaluated
                                ? ThudoStatusTone.success
                                : ThudoStatusTone.warning,
                            icon: item.evaluated
                                ? Icons.check_circle_outline_rounded
                                : Icons.pending_actions_rounded,
                            compact: true,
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
    final submitted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AssessmentFormDialog(item: item),
    );
    if (submitted == true && context.mounted) {
      ref.invalidate(assessmentListProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已提交「${item.name}」的评教')),
      );
    }
  }
}

class _AssessmentFormDialog extends ConsumerStatefulWidget {
  const _AssessmentFormDialog({required this.item});

  final AssessmentItem item;

  @override
  ConsumerState<_AssessmentFormDialog> createState() =>
      _AssessmentFormDialogState();
}

class _AssessmentFormDialogState extends ConsumerState<_AssessmentFormDialog> {
  AssessmentForm? _form;
  bool _loading = true;
  bool _submitting = false;
  String? _loadError;
  String? _submitError;

  int _overallScore = AssessmentClient.maxScore;
  TextEditingController? _overallCommentController;
  final List<List<int>> _teacherScores = [];
  final List<List<TextEditingController?>> _teacherComments = [];
  final List<List<int>> _assistantScores = [];
  final List<List<TextEditingController?>> _assistantComments = [];

  @override
  void initState() {
    super.initState();
    _loadForm();
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  void _disposeControllers() {
    _overallCommentController?.dispose();
    _overallCommentController = null;
    for (final list in _teacherComments) {
      for (final controller in list) {
        controller?.dispose();
      }
    }
    _teacherComments.clear();
    for (final list in _assistantComments) {
      for (final controller in list) {
        controller?.dispose();
      }
    }
    _assistantComments.clear();
  }

  Future<void> _loadForm() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _submitError = null;
    });
    try {
      final gateway = await ref.read(thuKitAcademicExtraGatewayProvider.future);
      final form = await gateway.assessmentForm(
        referenceId: widget.item.referenceId,
      );
      if (!mounted) return;
      _initFormState(form);
      setState(() {
        _form = form;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = academicExtraErrorMessage(error);
        _loading = false;
      });
    }
  }

  void _initFormState(AssessmentForm form) {
    _disposeControllers();
    _teacherScores.clear();
    _assistantScores.clear();

    _overallScore = _clampScore(form.score);
    if (form.commentEditable) {
      _overallCommentController = TextEditingController(
        text: form.comment ?? '',
      );
    }

    for (final teacher in form.teachers) {
      _teacherScores.add(
        teacher.questions.map((q) => _clampScore(q.score)).toList(),
      );
      _teacherComments.add(
        teacher.questions
            .map(
              (q) => q.commentEditable
                  ? TextEditingController(text: q.comment ?? '')
                  : null,
            )
            .toList(),
      );
    }

    for (final assistant in form.assistants) {
      _assistantScores.add(
        assistant.questions.map((q) => _clampScore(q.score)).toList(),
      );
      _assistantComments.add(
        assistant.questions
            .map(
              (q) => q.commentEditable
                  ? TextEditingController(text: q.comment ?? '')
                  : null,
            )
            .toList(),
      );
    }
  }

  int _clampScore(int raw) =>
      raw.clamp(AssessmentClient.minScore, AssessmentClient.maxScore);

  Future<void> _submit() async {
    final form = _form;
    if (form == null || _submitting) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });

    final answers = AssessmentAnswers(
      referenceId: form.referenceId,
      score: _overallScore,
      comment: form.commentEditable ? _overallCommentController?.text : null,
      teachers: List.generate(
        form.teachers.length,
        (personIndex) => AssessmentPersonAnswers(
          questions: List.generate(
            form.teachers[personIndex].questions.length,
            (qIndex) => AssessmentQuestionAnswer(
              score: _teacherScores[personIndex][qIndex],
              comment: _teacherComments[personIndex][qIndex]?.text,
            ),
          ),
        ),
      ),
      assistants: List.generate(
        form.assistants.length,
        (personIndex) => AssessmentPersonAnswers(
          questions: List.generate(
            form.assistants[personIndex].questions.length,
            (qIndex) => AssessmentQuestionAnswer(
              score: _assistantScores[personIndex][qIndex],
              comment: _assistantComments[personIndex][qIndex]?.text,
            ),
          ),
        ),
      ),
    );

    try {
      final gateway = await ref.read(thuKitAcademicExtraGatewayProvider.future);
      await gateway.submitAssessment(answers: answers);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = academicExtraErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      title: Text(widget.item.name),
      content: SizedBox(
        width: 520,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThudoActivityIndicator(),
                    SizedBox(height: 12),
                    Text('正在加载评教问卷…'),
                  ],
                ),
              )
            : _loadError != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline_rounded, color: colors.danger),
                  const SizedBox(height: 8),
                  Text(_loadError!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  _foruiButton(
                    context,
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    onPress: _loadForm,
                    child: const Text('重试'),
                  ),
                ],
              )
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '总体评分（${AssessmentClient.minScore}–${AssessmentClient.maxScore} 分）',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ScorePicker(
                      value: _overallScore,
                      enabled: !_submitting,
                      onChanged: (value) =>
                          setState(() => _overallScore = value),
                    ),
                    if (_form!.commentEditable &&
                        _overallCommentController != null) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _overallCommentController,
                        enabled: !_submitting,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: '课程总体评语（选填）',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                    for (var i = 0; i < _form!.teachers.length; i++) ...[
                      const SizedBox(height: 16),
                      _buildPersonSection(
                        context,
                        person: _form!.teachers[i],
                        scores: _teacherScores[i],
                        comments: _teacherComments[i],
                        onScoreChanged: (qIndex, value) =>
                            setState(() => _teacherScores[i][qIndex] = value),
                      ),
                    ],
                    for (var i = 0; i < _form!.assistants.length; i++) ...[
                      const SizedBox(height: 16),
                      _buildPersonSection(
                        context,
                        person: _form!.assistants[i],
                        scores: _assistantScores[i],
                        comments: _assistantComments[i],
                        onScoreChanged: (qIndex, value) =>
                            setState(() => _assistantScores[i][qIndex] = value),
                      ),
                    ],
                    if (_submitError != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _submitError!,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.danger,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        if (!_loading && _loadError == null && _form != null)
          _foruiButton(
            context,
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: _submitting ? null : _submit,
            child: Text(_submitting ? '提交中…' : '提交评教'),
          ),
      ],
    );
  }

  Widget _buildPersonSection(
    BuildContext context, {
    required AssessmentPerson person,
    required List<int> scores,
    required List<TextEditingController?> comments,
    required void Function(int questionIndex, int value) onScoreChanged,
  }) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              person.name,
              style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 8),
            ThudoStatusPill(
              label: person.assistant ? '助教' : '授课教师',
              tone: person.assistant
                  ? ThudoStatusTone.info
                  : ThudoStatusTone.primary,
              compact: true,
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var q = 0; q < person.questions.length; q++) ...[
          Text(person.questions[q].text, style: textTheme.bodySmall),
          const SizedBox(height: 6),
          _ScorePicker(
            value: scores[q],
            enabled: !_submitting,
            onChanged: (value) => onScoreChanged(q, value),
          ),
          if (comments[q] != null) ...[
            const SizedBox(height: 8),
            TextField(
              controller: comments[q],
              enabled: !_submitting,
              decoration: const InputDecoration(
                labelText: '评语（选填）',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ScorePicker extends StatelessWidget {
  const _ScorePicker({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var score = AssessmentClient.minScore;
            score <= AssessmentClient.maxScore;
            score++)
          ChoiceChip(
            label: Text('$score'),
            selected: value == score,
            onSelected: enabled ? (_) => onChanged(score) : null,
          ),
      ],
    );
  }
}

class _CourseScoreTab extends ConsumerStatefulWidget {
  const _CourseScoreTab({this.initialModeIndex = 0});

  final int initialModeIndex;

  @override
  ConsumerState<_CourseScoreTab> createState() => _CourseScoreTabState();
}

class _CourseScoreTabState extends ConsumerState<_CourseScoreTab> {
  final TextEditingController _courseIdController = TextEditingController();
  late int _modeIndex; // 0 = 我的成绩 (默认首屏), 1 = 课程给分查询
  String? _selectedSemester;
  String _lookupFilter = '';
  registrar_sdk.CourseGrade? _quickSelectedGrade;

  @override
  void initState() {
    super.initState();
    _modeIndex = widget.initialModeIndex;
  }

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
                Flexible(
                  child: Text(
                    '自动加载本人成绩单',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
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
              final gpaTier = _resolveGpaTier(context, weightedGpa);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ThudoSurface(
                    padding: const EdgeInsets.all(20),
                    leadingAccentColor: gpaTier.color,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            ThudoProgressRing(
                              value: weightedGpa != null
                                  ? (weightedGpa / 4.0).clamp(0.0, 1.0)
                                  : 0.0,
                              size: 68,
                              strokeWidth: 6,
                              activeColor: gpaTier.color,
                              centerText: weightedGpa != null
                                  ? weightedGpa.toStringAsFixed(2)
                                  : '—',
                              centerTextStyle: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: gpaTier.color,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        '个人成绩总览',
                                        style: textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (gpaTier.label != null)
                                        ThudoStatusPill(
                                          label: gpaTier.label!,
                                          tone: gpaTier.tone,
                                          compact: true,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    activeSemester == null
                                        ? '共 ${visibleCourses.length} 门课程 · 全部学期'
                                        : '共 ${visibleCourses.length} 门课程 · $activeSemester',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colors.muted,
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
                  title: '输入课程号开始查询',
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
              final gradeStyle = _resolveGradeStyle(context, score.grade);
              final gradeTierLabel = switch (gradeStyle.tone) {
                ThudoStatusTone.success => '优秀',
                ThudoStatusTone.primary => '良好',
                ThudoStatusTone.info => '通过',
                ThudoStatusTone.warning => '及格',
                ThudoStatusTone.danger => '不及格',
                ThudoStatusTone.neutral => null,
              };
              return ThudoSurface(
                padding: const EdgeInsets.all(20),
                leadingAccentColor: gradeStyle.color,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _IconBadge(
                          icon: Icons.grade_outlined,
                          backgroundColor: gradeStyle.color.withValues(
                            alpha: 0.14,
                          ),
                          foregroundColor: gradeStyle.color,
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
                        if (score.grade.trim().isNotEmpty &&
                            gradeTierLabel != null) ...[
                          const SizedBox(width: 8),
                          ThudoStatusPill(
                            label: gradeTierLabel,
                            tone: gradeStyle.tone,
                            compact: true,
                          ),
                        ],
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

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final gradeStyle = _resolveGradeStyle(
      context,
      course.grade,
      gradePoint: course.gradePoint,
    );
    final gradeText = course.grade.trim().isEmpty ? '—' : course.grade.trim();
    final gpText = course.gradePoint != null
        ? '绩点 ${course.gradePoint!.toStringAsFixed(1)}'
        : '无绩点';

    return ThudoSurface(
      leadingAccentColor: gradeStyle.color,
      leadingAccentWidth: 4,
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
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
                const SizedBox(height: 5),
                Text(
                  '${course.semester} · ${_formatCredit(course.credit)} 学分',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ThudoStatusPill(
                label: gradeText,
                tone: gradeStyle.tone,
                compact: true,
              ),
              const SizedBox(height: 4),
              Text(
                gpText,
                textAlign: TextAlign.right,
                style: textTheme.labelSmall?.copyWith(
                  color: colors.muted,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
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
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

double? _parseNumericScore(String raw) {
  final match = RegExp(r'\d+(?:\.\d+)?').firstMatch(raw);
  return match == null ? null : double.tryParse(match.group(0)!);
}

({String? label, ThudoStatusTone tone, Color color, IconData? icon})
_resolvePhysicalScoreTier(BuildContext context, double? score) {
  final colors = ThudoColors.of(context);
  final tokens = colors.tokens;
  if (score == null) {
    return (
      label: null,
      tone: ThudoStatusTone.neutral,
      color: colors.muted,
      icon: null,
    );
  }
  if (score >= 90) {
    return (
      label: '优秀',
      tone: ThudoStatusTone.success,
      color: tokens.success,
      icon: Icons.emoji_events_outlined,
    );
  }
  if (score >= 80) {
    return (
      label: '良好',
      tone: ThudoStatusTone.primary,
      color: colors.primary,
      icon: Icons.thumb_up_alt_outlined,
    );
  }
  if (score >= 60) {
    return (
      label: '及格',
      tone: ThudoStatusTone.warning,
      color: tokens.warning,
      icon: Icons.check_circle_outline_rounded,
    );
  }
  return (
    label: '不及格',
    tone: ThudoStatusTone.danger,
    color: tokens.danger,
    icon: Icons.warning_amber_rounded,
  );
}

({String? label, ThudoStatusTone tone, Color color}) _resolveGpaTier(
  BuildContext context,
  double? gpa,
) {
  final colors = ThudoColors.of(context);
  final tokens = colors.tokens;
  if (gpa == null) {
    return (label: null, tone: ThudoStatusTone.neutral, color: colors.primary);
  }
  if (gpa >= 3.7) {
    return (label: '优秀', tone: ThudoStatusTone.success, color: tokens.success);
  }
  if (gpa >= 3.0) {
    return (label: '良好', tone: ThudoStatusTone.primary, color: colors.primary);
  }
  if (gpa >= 2.0) {
    return (label: '中等', tone: ThudoStatusTone.warning, color: tokens.warning);
  }
  return (label: '需关注', tone: ThudoStatusTone.danger, color: tokens.danger);
}

({ThudoStatusTone tone, Color color}) _resolveGradeStyle(
  BuildContext context,
  String grade, {
  double? gradePoint,
}) {
  final colors = ThudoColors.of(context);
  final tokens = colors.tokens;
  final g = grade.trim().toUpperCase();
  if (g.startsWith('A')) {
    return (tone: ThudoStatusTone.success, color: tokens.success);
  }
  if (g.startsWith('B')) {
    return (tone: ThudoStatusTone.primary, color: colors.primary);
  }
  if (g == 'P' || g == 'EX' || g == '通过' || g == '免修') {
    return (tone: ThudoStatusTone.info, color: tokens.info);
  }
  if (g.startsWith('C') || g.startsWith('D')) {
    return (tone: ThudoStatusTone.warning, color: tokens.warning);
  }
  if (g == 'F' || g == 'W' || g == '不及格') {
    return (tone: ThudoStatusTone.danger, color: tokens.danger);
  }
  if (gradePoint != null) {
    if (gradePoint >= 3.7) {
      return (tone: ThudoStatusTone.success, color: tokens.success);
    }
    if (gradePoint >= 3.0) {
      return (tone: ThudoStatusTone.primary, color: colors.primary);
    }
    if (gradePoint >= 2.0) {
      return (tone: ThudoStatusTone.warning, color: tokens.warning);
    }
    return (tone: ThudoStatusTone.danger, color: tokens.danger);
  }
  final numeric = _parseNumericScore(g);
  if (numeric != null) {
    if (numeric >= 90) {
      return (tone: ThudoStatusTone.success, color: tokens.success);
    }
    if (numeric >= 80) {
      return (tone: ThudoStatusTone.primary, color: colors.primary);
    }
    if (numeric >= 60) {
      return (tone: ThudoStatusTone.warning, color: tokens.warning);
    }
    return (tone: ThudoStatusTone.danger, color: tokens.danger);
  }
  return (tone: ThudoStatusTone.primary, color: colors.primary);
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
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ThudoSurface(
                        tone: ThudoSurfaceTone.subtle,
                        leadingAccentColor: colors.primary,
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
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '共 $totalCourses 门课',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ThudoSegmentedBar(
                              height: 6,
                              borderRadius: 3,
                              showLegend: true,
                              segments: [
                                if (compulsoryCredits > 0)
                                  ThudoSegment(
                                    value: compulsoryCredits,
                                    color: colors.primary,
                                    label:
                                        '必修 ${_formatCredit(compulsoryCredits)}',
                                  ),
                                if (restrictedCredits > 0)
                                  ThudoSegment(
                                    value: restrictedCredits,
                                    color: colors.violet,
                                    label:
                                        '限选 ${_formatCredit(restrictedCredits)}',
                                  ),
                                if (electiveCredits > 0)
                                  ThudoSegment(
                                    value: electiveCredits,
                                    color: colors.amber,
                                    label:
                                        '任选 ${_formatCredit(electiveCredits)}',
                                  ),
                              ],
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
  const GraduateProgressAndSelfPrintPage({super.key, this.onSavePdf});

  /// Optional override for saving downloaded transcript PDF bytes (used in tests).
  final Future<String?> Function(String suggestedName, Uint8List bytes)?
  onSavePdf;

  @override
  ConsumerState<GraduateProgressAndSelfPrintPage> createState() =>
      _GraduateProgressAndSelfPrintPageState();
}

class _GraduateProgressAndSelfPrintPageState
    extends ConsumerState<GraduateProgressAndSelfPrintPage> {
  String _selectedPrintKind = 'transcript';
  final Set<String> _downloadingSqids = <String>{};

  void _refreshAll() {
    ref.invalidate(infoGraduateProgressProvider);
    ref.invalidate(infoSelfPrintApplicationsProvider('transcript'));
    ref.invalidate(infoSelfPrintApplicationsProvider('enrollment'));
    ref.invalidate(infoGraduateEnglishTranscriptProvider);
  }

  Future<void> _onPullRefresh() async {
    _refreshAll();
    try {
      await Future.wait([
        ref.read(infoGraduateProgressProvider.future),
        if (_selectedPrintKind == 'english_transcript')
          ref.read(infoGraduateEnglishTranscriptProvider.future)
        else
          ref.read(
            infoSelfPrintApplicationsProvider(_selectedPrintKind).future,
          ),
      ]);
    } on Object {
      // Error states are rendered by each section watcher.
    }
  }

  Future<void> _downloadTranscriptPdf(SelfPrintApplication record) async {
    final sqid = record.id.trim();
    if (sqid.isEmpty || _downloadingSqids.contains(sqid)) return;
    setState(() => _downloadingSqids.add(sqid));
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      final bytes = await gateway.downloadSelfPrintTranscriptPdf(sqid);
      if (!mounted) return;
      final suggestedName = 'transcript_$sqid.pdf';
      String? savedPath;
      if (widget.onSavePdf != null) {
        savedPath = await widget.onSavePdf!(suggestedName, bytes);
      } else {
        try {
          final location = await getSaveLocation(
            suggestedName: suggestedName,
            acceptedTypeGroups: const <XTypeGroup>[
              XTypeGroup(label: 'PDF', extensions: <String>['pdf']),
            ],
          );
          if (location != null) {
            savedPath = location.path;
          }
        } on Object {
          try {
            final dir = await getApplicationDocumentsDirectory();
            savedPath = '${dir.path}/$suggestedName';
          } on Object {
            savedPath = null;
          }
        }
        if (savedPath != null && savedPath.isNotEmpty) {
          await File(savedPath).writeAsBytes(bytes, flush: true);
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedPath != null && savedPath.isNotEmpty
                ? '已保存电子成绩单 PDF：$savedPath'
                : '已下载电子成绩单 PDF（${bytes.length} 字节）',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(infoPortalFailureMessage(error))),
      );
    } finally {
      if (mounted) {
        setState(() => _downloadingSqids.remove(sqid));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final progressAsync = ref.watch(infoGraduateProgressProvider);
    final isEnglishTab = _selectedPrintKind == 'english_transcript';
    final printAsync = isEnglishTab
        ? null
        : ref.watch(infoSelfPrintApplicationsProvider(_selectedPrintKind));
    final englishTranscriptAsync = isEnglishTab
        ? ref.watch(infoGraduateEnglishTranscriptProvider)
        : null;
    final isLoading =
        progressAsync.isLoading ||
        (printAsync?.isLoading ?? false) ||
        (englishTranscriptAsync?.isLoading ?? false);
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
              leadingAccentColor: colors.primary,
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
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  '自助打印记录',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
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
                    _foruiButton(
                      context,
                      key: const ValueKey('self-print-kind-english-transcript'),
                      variant: isEnglishTab
                          ? FButtonVariant.primary
                          : FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress: () => setState(
                        () => _selectedPrintKind = 'english_transcript',
                      ),
                      child: const Text('英文成绩单'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (isEnglishTab)
              englishTranscriptAsync!.when(
                loading: () => const _LoadingCard(label: '正在读取英文成绩单…'),
                error: (error, _) => _ErrorCard(
                  message: infoPortalFailureMessage(error),
                  onRetry: () =>
                      ref.invalidate(infoGraduateEnglishTranscriptProvider),
                ),
                data: (transcript) =>
                    _GraduateEnglishTranscriptSection(transcript: transcript),
              )
            else
              printAsync!.when(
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
                  downloadingIds: _downloadingSqids,
                  onDownloadPdf: _downloadTranscriptPdf,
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

  ({String label, ThudoStatusTone tone, Color fg, Color bg, IconData icon})
  _resolveSectionStatus(
    BuildContext context,
    OverviewColors colors,
    List<List<String>> rows,
  ) {
    final tokens = colors.tokens;
    final joined = rows.expand((r) => r).join(' ');
    if (joined.contains('通过') ||
        joined.contains('已完成') ||
        joined.contains('合格') ||
        joined.contains('已提交')) {
      return (
        label: '已达标',
        tone: ThudoStatusTone.success,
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
        tone: ThudoStatusTone.warning,
        fg: tokens.warning,
        bg: colors.amberSoft,
        icon: Icons.hourglass_bottom_rounded,
      );
    }
    if (rows.isNotEmpty) {
      return (
        label: '已记录',
        tone: ThudoStatusTone.primary,
        fg: colors.primary,
        bg: colors.primarySoft,
        icon: Icons.article_outlined,
      );
    }
    return (
      label: '未开始',
      tone: ThudoStatusTone.neutral,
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
                          leadingAccentColor: status.fg,
                          padding: const EdgeInsets.fromLTRB(18, 14, 16, 14),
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
                                  ThudoStatusPill(
                                    label: status.label,
                                    tone: status.tone,
                                    icon: status.icon,
                                    compact: true,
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
                                for (var r = 0; r < section.rows.length; r++) ...[
                                  if (r > 0)
                                    Divider(
                                      height: 12,
                                      thickness: 0.6,
                                      color: colors.border.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 2,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            section.rows[r].isNotEmpty
                                                ? section.rows[r].first
                                                : '',
                                            style: textTheme.bodyMedium
                                                ?.copyWith(color: colors.ink),
                                          ),
                                        ),
                                        if (section.rows[r].length > 1) ...[
                                          const SizedBox(width: 12),
                                          Flexible(
                                            child: Text(
                                              section.rows[r]
                                                  .skip(1)
                                                  .join(' · '),
                                              textAlign: TextAlign.right,
                                              style: textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: colors.muted,
                                                    fontWeight: FontWeight.w600,
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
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
  const _SelfPrintRecordsList({
    required this.kind,
    required this.records,
    this.downloadingIds = const <String>{},
    this.onDownloadPdf,
  });

  final String kind;
  final List<SelfPrintApplication> records;
  final Set<String> downloadingIds;
  final ValueChanged<SelfPrintApplication>? onDownloadPdf;

  ({ThudoStatusTone tone, Color accent, IconData icon}) _resolvePrintStatus(
    OverviewColors colors,
    String rawStatus,
  ) {
    final tokens = colors.tokens;
    final s = rawStatus.trim();
    if (s.contains('完成') ||
        s.contains('已打印') ||
        s.contains('通过') ||
        s.contains('成功') ||
        s.contains('已审核')) {
      return (
        tone: ThudoStatusTone.success,
        accent: tokens.success,
        icon: Icons.check_circle_outline_rounded,
      );
    }
    if (s.contains('待') ||
        s.contains('审核') ||
        s.contains('处理') ||
        s.contains('进行') ||
        s.contains('申请')) {
      return (
        tone: ThudoStatusTone.warning,
        accent: tokens.warning,
        icon: Icons.schedule_rounded,
      );
    }
    if (s.contains('拒绝') ||
        s.contains('失败') ||
        s.contains('取消') ||
        s.contains('驳回') ||
        s.contains('退回')) {
      return (
        tone: ThudoStatusTone.danger,
        accent: tokens.danger,
        icon: Icons.error_outline_rounded,
      );
    }
    return (
      tone: ThudoStatusTone.primary,
      accent: colors.primary,
      icon: Icons.description_outlined,
    );
  }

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
          Builder(
            builder: (context) {
              final record = records[i];
              final statusText = record.status.trim();
              final statusStyle = _resolvePrintStatus(colors, statusText);
              return ThudoSurface(
                leadingAccentColor: statusStyle.accent,
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                child: Row(
                  children: [
                    _IconBadge(
                      icon: statusStyle.icon,
                      backgroundColor: statusStyle.accent.withValues(
                        alpha: 0.14,
                      ),
                      foregroundColor: statusStyle.accent,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            record.titleOrType.isEmpty
                                ? (kind == 'transcript' ? '成绩单申请' : '在学证明申请')
                                : record.titleOrType,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (record.createdAt.trim().isNotEmpty)
                                record.createdAt.trim(),
                              if (record.copies > 0) '${record.copies} 份',
                            ].join(' · '),
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (statusText.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      ThudoStatusPill(
                        label: statusText,
                        tone: statusStyle.tone,
                        compact: true,
                      ),
                    ],
                    if (kind == 'transcript' &&
                        record.id.trim().isNotEmpty &&
                        onDownloadPdf != null) ...[
                      const SizedBox(width: 8),
                      _foruiButton(
                        context,
                        key: ValueKey('self-print-download-pdf-${record.id}'),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.xs,
                        onPress: downloadingIds.contains(record.id.trim())
                            ? null
                            : () => onDownloadPdf!(record),
                        prefix: downloadingIds.contains(record.id.trim())
                            ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 14),
                        child: Text(
                          downloadingIds.contains(record.id.trim())
                              ? '下载中…'
                              : '下载电子成绩单 PDF',
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          if (i != records.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}


class _GraduateEnglishTranscriptSection extends StatelessWidget {
  const _GraduateEnglishTranscriptSection({required this.transcript});

  final GraduateEnglishTranscript transcript;

  ThudoStatusTone _gradeTone(String grade) {
    final normalized = grade.trim().toUpperCase();
    if (normalized.startsWith('A') ||
        normalized == 'P' ||
        normalized.contains('通过') ||
        normalized.contains('优')) {
      return ThudoStatusTone.success;
    }
    if (normalized.startsWith('F') ||
        normalized.contains('不及格') ||
        normalized.contains('不通过')) {
      return ThudoStatusTone.danger;
    }
    if (normalized.startsWith('C') ||
        normalized.startsWith('D') ||
        normalized.contains('中') ||
        normalized.contains('及格')) {
      return ThudoStatusTone.warning;
    }
    return ThudoStatusTone.primary;
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final stage = transcript.stage.trim();
    final undergradReport = transcript.undergraduateReport?.trim() ?? '';

    if (transcript.courses.isEmpty && undergradReport.isEmpty) {
      return const _EmptyCard(
        icon: Icons.translate_outlined,
        title: '暂无英文成绩单记录',
        subtitle: '当前培养阶段暂无可展示的英文课程成绩。',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          tone: ThudoSurfaceTone.subtle,
          leadingAccentColor: colors.primary,
          leadingAccentWidth: 3.5,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (stage.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.school_outlined,
                  label: '培养阶段：$stage',
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              ThudoStatusPill(
                icon: Icons.menu_book_outlined,
                label: '共 ${transcript.courses.length} 门课程',
                tone: ThudoStatusTone.neutral,
                compact: true,
              ),
              if (undergradReport.isNotEmpty)
                Text(
                  undergradReport,
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
        if (transcript.courses.isNotEmpty) ...[
          const SizedBox(height: 10),
          ThudoSurface(
            leadingAccentColor: colors.primary,
            leadingAccentWidth: 3.5,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < transcript.courses.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: colors.border),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                transcript.courses[i].courseName,
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                [
                                  if (transcript.courses[i].semester
                                      .trim()
                                      .isNotEmpty)
                                    transcript.courses[i].semester.trim(),
                                  '${transcript.courses[i].credit} 学分',
                                  if (transcript.courses[i].gradePoint != null)
                                    '绩点 ${transcript.courses[i].gradePoint}',
                                ].join(' · '),
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (transcript.courses[i].grade.trim().isNotEmpty) ...[
                          const SizedBox(width: 8),
                          ThudoStatusPill(
                            label: transcript.courses[i].grade.trim(),
                            tone: _gradeTone(transcript.courses[i].grade),
                            compact: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
