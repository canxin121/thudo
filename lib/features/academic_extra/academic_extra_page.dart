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
import '../../state/student_capabilities_controller.dart';
import 'package:thukit/thukit.dart' show StudentKind;
import '../../state/thukit_client_provider.dart';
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
      extraActions: const [_ProgramPlanActionsMenuButton()],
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
    final canViewPhysicalExam = ref
        .watch(featureAvailabilityProvider('physical_exam_result'))
        .available;
    final isLoading = canViewPhysicalExam
        ? ref.watch(physicalExamProvider.select((state) => state.isLoading))
        : false;
    return _AcademicStandaloneScaffold(
      title: '体测成绩',
      showRefresh: canViewPhysicalExam,
      onRefresh: (!canViewPhysicalExam || isLoading)
          ? null
          : () => ref.invalidate(physicalExamProvider),
      child: const ThudoCapabilityGate(
        apiId: 'physical_exam_result',
        featureName: '体测成绩',
        child: _PhysicalExamTab(),
      ),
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
      title: '成绩查询',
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
    this.extraActions = const [],
  });

  final String title;
  final Widget child;
  final bool showRefresh;
  final VoidCallback? onRefresh;
  final List<Widget> extraActions;

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: Text(title),
      actions: [
        ...extraActions,
        if (showRefresh)
          ThudoIconButton(
            tooltip: '刷新',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
      ],
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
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
      actions: const [_ProgramPlanActionsMenuButton()],
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ThudoTabs(
                initialIndex: widget.initialTabIndex.clamp(0, 5).toInt(),
                scrollable: true,
                expands: true,
                tabs: [
                  ThudoTabItem(
                    label: '培养方案',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1440),
                        child: const _ProgramCompletionTab(),
                      ),
                    ),
                  ),
                  ThudoTabItem(
                    label: '体测成绩',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1440),
                        child: const ThudoCapabilityGate(
                          apiId: 'physical_exam_result',
                          featureName: '体测成绩',
                          child: _PhysicalExamTab(),
                        ),
                      ),
                    ),
                  ),
                  ThudoTabItem(
                    label: '课程评教',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1440),
                        child: const _AssessmentTab(),
                      ),
                    ),
                  ),
                  ThudoTabItem(
                    label: '成绩查询',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1440),
                        child: const _CourseScoreTab(),
                      ),
                    ),
                  ),
                  ThudoTabItem(
                    label: '学籍与教务',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1440),
                        child: const _ZhjwAcademicServicesTab(),
                      ),
                    ),
                  ),
                  ThudoTabItem(
                    label: '论文与毕业',
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1440),
                        child: const _ZhjwThesisGraduationTab(),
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
          ThudoFixedProgressSlot(
            active: asyncCompletion.isLoading && asyncCompletion.hasValue,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 6),
          asyncCompletion.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () => const ThudoGaugeWorkspaceSkeleton(listCount: 3),
            error: (error, _) => _ErrorCard(
              message: academicExtraErrorMessage(error),
              onRetry: () => ref.invalidate(programCompletionProvider),
            ),
            data: (completion) =>
                _ProgramCompletionView(completion: completion),
          ),
        ],
      ),
    );
  }
}

enum _ProgramCourseFilter {
  all,
  completed,
  inProgress,
  notCompleted,
}

class _ProgramCompletionView extends StatefulWidget {
  const _ProgramCompletionView({required this.completion});

  final ProgramCompletion completion;

  @override
  State<_ProgramCompletionView> createState() => _ProgramCompletionViewState();
}

class _ProgramCompletionViewState extends State<_ProgramCompletionView> {
  _ProgramCourseFilter _filter = _ProgramCourseFilter.all;

  @override
  Widget build(BuildContext context) {
    final completion = widget.completion;
    final colors = ThudoColors.of(context);
    final tokens = colors.tokens;
    final textTheme = Theme.of(context).textTheme;

    double totalRequiredCredit = 0;
    int completedSetCount = 0;
    int totalCourseCount = 0;
    int completedCourseCount = 0;
    int inProgressCourseCount = 0;
    int notCompletedCourseCount = 0;
    double inProgressCredit = 0;
    for (final set in completion.courseSets) {
      if (set.fullCompleted) {
        completedSetCount++;
      }
      if (set.kind != ProgramCourseSetKind.excluded &&
          set.requiredCredit != null &&
          set.requiredCredit! > 0) {
        totalRequiredCredit += set.requiredCredit!;
      }
      for (final course in set.courses) {
        totalCourseCount++;
        switch (course.state) {
          case ProgramCourseState.completed:
            completedCourseCount++;
          case ProgramCourseState.elected:
            inProgressCourseCount++;
            inProgressCredit += course.credit;
          case ProgramCourseState.notCompleted:
            notCompletedCourseCount++;
        }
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

    final trackColor = colors.border.withValues(alpha: 0.45);
    final remainingCredit = totalRequiredCredit > 0
        ? math.max(0.0, totalRequiredCredit - completion.completedCredit)
        : 0.0;

    final summaryColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
          leadingAccentColor: overallAccent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ThudoProgressRing(
                    value: overallProgress ?? 0.0,
                    size: 52,
                    strokeWidth: 5,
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
              if (completion.completedCredit > 0 || totalRequiredCredit > 0) ...[
                ThudoSegmentedBar(
                  height: 8,
                  borderRadius: 4,
                  showLegend: true,
                  trackColor: trackColor,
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
                    if (remainingCredit > 0)
                      ThudoSegment(
                        value: remainingCredit,
                        color: trackColor,
                        label: '待修 ${_formatCredit(remainingCredit)}',
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              ThudoCardGrid(
                minCardWidth: 112,
                maxColumns: 4,
                gap: 8,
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
                  _MetricChip(
                    key: const Key('program_in_progress_metric'),
                    label: '进行中',
                    value: inProgressCredit > 0
                        ? '$inProgressCourseCount 门 · ${_formatCredit(inProgressCredit)} 学分'
                        : '$inProgressCourseCount 门',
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
          const SizedBox(height: 8),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            leadingAccentColor: tokens.warning,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
      ],
    );

    final ProgramCourseState? requiredState = switch (_filter) {
      _ProgramCourseFilter.all => null,
      _ProgramCourseFilter.completed => ProgramCourseState.completed,
      _ProgramCourseFilter.inProgress => ProgramCourseState.elected,
      _ProgramCourseFilter.notCompleted => ProgramCourseState.notCompleted,
    };
    final visibleCourseSets = requiredState == null
        ? completion.courseSets
        : completion.courseSets
              .where(
                (set) => set.courses.any((c) => c.state == requiredState),
              )
              .toList(growable: false);

    final courseSetsColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (totalCourseCount > 0) ...[
          Wrap(
            key: const Key('program_course_filter_bar'),
            spacing: 8,
            runSpacing: 8,
            children: [
              ThudoFilterPill(
                key: const Key('program_filter_all'),
                label: '全部 ($totalCourseCount)',
                selected: _filter == _ProgramCourseFilter.all,
                expand: false,
                onPressed: () =>
                    setState(() => _filter = _ProgramCourseFilter.all),
              ),
              ThudoFilterPill(
                key: const Key('program_filter_completed'),
                label: '已修 ($completedCourseCount)',
                selected: _filter == _ProgramCourseFilter.completed,
                expand: false,
                onPressed: () =>
                    setState(() => _filter = _ProgramCourseFilter.completed),
              ),
              ThudoFilterPill(
                key: const Key('program_filter_in_progress'),
                label: '进行中 ($inProgressCourseCount)',
                selected: _filter == _ProgramCourseFilter.inProgress,
                expand: false,
                onPressed: () =>
                    setState(() => _filter = _ProgramCourseFilter.inProgress),
              ),
              ThudoFilterPill(
                key: const Key('program_filter_not_completed'),
                label: '未修 ($notCompletedCourseCount)',
                selected: _filter == _ProgramCourseFilter.notCompleted,
                expand: false,
                onPressed: () =>
                    setState(() => _filter = _ProgramCourseFilter.notCompleted),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        if (completion.courseSets.isEmpty)
          const _EmptyCard(
            icon: Icons.menu_book_outlined,
            title: '暂无培养方案课程组',
            subtitle: '下拉刷新以重新同步培养方案数据。',
          )
        else if (visibleCourseSets.isEmpty)
          _EmptyCard(
            icon: Icons.filter_list_off_rounded,
            title: switch (_filter) {
              _ProgramCourseFilter.inProgress => '当前没有进行中的课程',
              _ProgramCourseFilter.completed => '当前没有已修课程',
              _ProgramCourseFilter.notCompleted => '当前没有未修课程',
              _ProgramCourseFilter.all => '暂无课程记录',
            },
            subtitle: '可切换上方筛选标签查看其它状态的培养方案课程。',
          )
        else
          ...visibleCourseSets.map(
            (courseSet) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ProgramCourseSetCard(
                courseSet: courseSet,
                filterState: requiredState,
              ),
            ),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 960) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 340, child: summaryColumn),
              const SizedBox(width: 16),
              Expanded(child: courseSetsColumn),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            summaryColumn,
            const SizedBox(height: 12),
            courseSetsColumn,
          ],
        );
      },
    );
  }
}

class _ProgramCourseSetCard extends StatelessWidget {
  const _ProgramCourseSetCard({
    required this.courseSet,
    this.filterState,
  });

  final ProgramCourseSet courseSet;
  final ProgramCourseState? filterState;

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
      if (electedCourseCount > 0) '进行中 $electedCourseCount 门',
    ];

    return ThudoSurface(
      padding: EdgeInsets.zero,
      leadingAccentColor: accentColor,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: true,
          dense: true,
          visualDensity: VisualDensity.compact,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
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
            Builder(
              builder: (context) {
                final displayedCourses = filterState == null
                    ? courseSet.courses
                    : courseSet.courses
                          .where((c) => c.state == filterState)
                          .toList(growable: false);
                if (displayedCourses.isEmpty) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '该课程组暂无课程记录',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  );
                }
                return LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 680 &&
                        displayedCourses.length >= 2) {
                      return ThudoCardGrid(
                        minCardWidth: 320,
                        maxColumns: 2,
                        gap: 12,
                        equalHeights: false,
                        children: [
                          for (final course in displayedCourses)
                            _ProgramCourseRow(course),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final course in displayedCourses)
                          _ProgramCourseRow(course),
                      ],
                    );
                  },
                );
              },
            ),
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
      ProgramCourseState.elected => ('进行中', ThudoStatusTone.info),
      ProgramCourseState.notCompleted => ('未修', ThudoStatusTone.neutral),
    };

    final meta = <String>[
      course.courseId,
      '${_formatCredit(course.credit)} 学分',
      if (course.grade != null && course.grade!.isNotEmpty)
        '成绩 ${course.grade}',
      if (course.point != null) '绩点 ${course.point!.toStringAsFixed(1)}',
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: colors.border.withValues(alpha: 0.45),
            width: 0.6,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  meta.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: colors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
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
          ThudoFixedProgressSlot(
            active: asyncReport.isLoading && asyncReport.hasValue,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 6),
          asyncReport.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () => const ThudoGaugeWorkspaceSkeleton(listCount: 3),
            error: (error, _) => isPhysicalExamPermissionNotice(error)
                ? _PhysicalExamNoticeCard(
                    onRetry: () => ref.invalidate(physicalExamProvider),
                  )
                : _ErrorCard(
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

class _PhysicalExamNoticeCard extends StatelessWidget {
  const _PhysicalExamNoticeCard({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = colors.tokens;
    final textTheme = Theme.of(context).textTheme;
    return ThudoSurface(
      key: const Key('physical_exam_permission_notice'),
      tone: ThudoSurfaceTone.subtle,
      leadingAccentColor: tokens.info,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 20, color: tokens.info),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '当前账号暂无体测成绩查询权限',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '体质测试成绩查询通常仅面向本科生开放，研究生或暂未参加本学年体测的同学可能无法在体测系统中查到成绩记录。如有疑问可稍后重试或向体育部核实。',
            style: textTheme.bodySmall?.copyWith(
              color: colors.muted,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          ThudoButton(
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            mainAxisSize: MainAxisSize.min,
            onPress: onRetry,
            prefix: const Icon(Icons.refresh_rounded, size: 15),
            child: const Text('重新查询'),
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
        subtitle: '当前账号尚未查询到体质测试成绩。体测成绩通常仅面向本科生开放，研究生或本学年成绩尚未录入时也会显示为空。',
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
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
          leadingAccentColor: totalTier.color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ThudoProgressRing(
                    value: totalProgress,
                    size: 54,
                    strokeWidth: 5,
                    activeColor: totalTier.color,
                    center: Icon(
                      Icons.fitness_center_outlined,
                      size: 19,
                      color: totalTier.color,
                    ),
                  ),
                  const SizedBox(width: 14),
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
              const SizedBox(height: 10),
              ThudoCardGrid(
                minCardWidth: 104,
                maxColumns: 3,
                gap: 8,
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
        const SizedBox(height: 12),
        if (report.items.isEmpty)
          const _EmptyCard(
            icon: Icons.list_alt_outlined,
            title: '暂无分项体测数据',
            subtitle: '系统未返回具体分项测试记录。',
          )
        else ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '分项测试详情',
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ThudoCardGrid(
            minCardWidth: 360,
            maxColumns: 2,
            gap: 10,
            equalHeights: false,
            children: [
              for (final item in report.items)
                Builder(
                  builder: (context) {
                    final rawScore = item.score?.trim() ?? '';
                    final numericScore = _parseNumericScore(rawScore);
                    final ratio = numericScore == null
                        ? null
                        : (numericScore / 100.0).clamp(0.0, 1.0);
                    final tier = _resolvePhysicalScoreTier(
                      context,
                      numericScore,
                    );
                    final trackColor = colors.border.withValues(alpha: 0.4);
                    return ThudoSurface(
                      leadingAccentColor: tier.color,
                      padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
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
                            const SizedBox(height: 6),
                            ThudoSegmentedBar(
                              height: 4,
                              borderRadius: 2,
                              gap: 0,
                              trackColor: trackColor,
                              segments: [
                                if (ratio > 0)
                                  ThudoSegment(
                                    value: ratio,
                                    color: tier.color,
                                  ),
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
            ],
          ),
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
          ThudoFixedProgressSlot(
            active: asyncList.isLoading && asyncList.hasValue,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 6),
          asyncList.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () => const ThudoListSkeleton(itemCount: 4),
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
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: ThudoFilterPill(
                  key: const ValueKey('assessment-only-pending-toggle'),
                  label: '仅看待评教 ($pendingCount)',
                  selected: _onlyPending,
                  expand: false,
                  onPressed: () =>
                      setState(() => _onlyPending = !_onlyPending),
                ),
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
          ThudoCardGrid(
            minCardWidth: 360,
            maxColumns: 2,
            gap: 10,
            equalHeights: true,
            children: [
              for (final item in visibleItems)
                ThudoSurface(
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
            ],
          ),
      ],
    );
  }

  Future<void> _openAssessmentDialog(
    BuildContext context,
    WidgetRef ref,
    AssessmentItem item,
  ) async {
    final submitted = await showThudoDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AssessmentFormDialog(item: item),
    );
    if (submitted == true && context.mounted) {
      ref.invalidate(assessmentListProvider);
      showThudoToast(context, '已提交「${item.name}」的评教');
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

  int get _totalScoreItems {
    var count = 1;
    for (final list in _teacherScores) {
      count += list.length;
    }
    for (final list in _assistantScores) {
      count += list.length;
    }
    return count;
  }

  int get _maxScoreItems {
    var count = _overallScore == AssessmentClient.maxScore ? 1 : 0;
    for (final list in _teacherScores) {
      for (final score in list) {
        if (score == AssessmentClient.maxScore) count++;
      }
    }
    for (final list in _assistantScores) {
      for (final score in list) {
        if (score == AssessmentClient.maxScore) count++;
      }
    }
    return count;
  }

  void _fillAllMaxScore() {
    if (_submitting) return;
    setState(() {
      _overallScore = AssessmentClient.maxScore;
      for (final list in _teacherScores) {
        for (var q = 0; q < list.length; q++) {
          list[q] = AssessmentClient.maxScore;
        }
      }
      for (final list in _assistantScores) {
        for (var q = 0; q < list.length; q++) {
          list[q] = AssessmentClient.maxScore;
        }
      }
      _submitError = null;
    });
  }

  void _resetAllScores() {
    final form = _form;
    if (form == null || _submitting) return;
    setState(() {
      _overallScore = AssessmentClient.minScore;
      _overallCommentController?.clear();
      for (final list in _teacherScores) {
        for (var q = 0; q < list.length; q++) {
          list[q] = AssessmentClient.minScore;
        }
      }
      for (final list in _teacherComments) {
        for (final controller in list) {
          controller?.clear();
        }
      }
      for (final list in _assistantScores) {
        for (var q = 0; q < list.length; q++) {
          list[q] = AssessmentClient.minScore;
        }
      }
      for (final list in _assistantComments) {
        for (final controller in list) {
          controller?.clear();
        }
      }
      _submitError = null;
    });
  }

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
    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width * 0.72).clamp(440.0, 620.0);
    final dialogMaxHeight = (viewport.height * 0.74).clamp(320.0, 620.0);
    final totalItems = _totalScoreItems;
    final maxedItems = _maxScoreItems;
    final allMaxed = totalItems > 0 && maxedItems == totalItems;

    return ThudoDialog(
      constraints: BoxConstraints(minWidth: 300, maxWidth: dialogWidth + 40),
      title: Text(widget.item.name),
      body: SizedBox(
        width: dialogWidth,
        child: _loading
            ? const SingleChildScrollView(
                child: ThudoDetailDialogSkeleton(minHeight: 220, lineCount: 5),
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
            : ConstrainedBox(
                constraints: BoxConstraints(maxHeight: dialogMaxHeight),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThudoSurface(
                      key: const ValueKey('assessment-quick-fill-bar'),
                      tone: ThudoSurfaceTone.subtle,
                      leadingAccentColor: allMaxed
                          ? colors.tokens.success
                          : colors.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                allMaxed
                                    ? Icons.check_circle_rounded
                                    : Icons.bolt_rounded,
                                size: 18,
                                color: allMaxed
                                    ? colors.tokens.success
                                    : colors.primary,
                              ),
                              const SizedBox(width: 6),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '快捷评教填充',
                                    style: textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    allMaxed
                                        ? '共 $totalItems 项 · 已全部设为满分（可逐题微调）'
                                        : '共 $totalItems 项 · 当前 $maxedItems 项满分',
                                    style: textTheme.labelSmall?.copyWith(
                                      color: colors.muted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _foruiButton(
                                context,
                                key: const ValueKey('assessment-fill-all-max'),
                                variant: FButtonVariant.primary,
                                size: FButtonSizeVariant.sm,
                                onPress: _submitting ? null : _fillAllMaxScore,
                                prefix: const Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 15,
                                ),
                                child: const Text('一键全满分（好评）'),
                              ),
                              _foruiButton(
                                context,
                                key: const ValueKey('assessment-reset-scores'),
                                variant: FButtonVariant.outline,
                                size: FButtonSizeVariant.sm,
                                onPress: _submitting ? null : _resetAllScores,
                                child: const Text('清空/重置'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: SingleChildScrollView(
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
          ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            loading: _submitting,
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
  const _CourseScoreTab();

  @override
  ConsumerState<_CourseScoreTab> createState() => _CourseScoreTabState();
}

class _CourseScoreTabState extends ConsumerState<_CourseScoreTab> {
  final TextEditingController _courseIdController = TextEditingController();
  final TextEditingController _gradesSearchController = TextEditingController();
  int _modeIndex = 0; // 0 = 全部成绩 (默认首屏), 1 = 按课程号查
  String? _selectedSemester;
  String _gradesQuery = '';
  String _lookupFilter = '';
  registrar_sdk.CourseGrade? _quickSelectedGrade;

  @override
  void dispose() {
    _courseIdController.dispose();
    _gradesSearchController.dispose();
    super.dispose();
  }

  void _submitLookup() {
    setState(() => _quickSelectedGrade = null);
    ref.read(thosCourseScoreProvider.notifier).lookup(_courseIdController.text);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ThudoFilterPill(
                    label: '全部成绩',
                    selected: _modeIndex == 0,
                    expand: false,
                    onPressed: () => setState(() => _modeIndex = 0),
                  ),
                  ThudoFilterPill(
                    label: '按课程号查',
                    selected: _modeIndex == 1,
                    expand: false,
                    onPressed: () => setState(() => _modeIndex = 1),
                  ),
                ],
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
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: [
          ThudoFixedProgressSlot(
            active: asyncGrades.isLoading && asyncGrades.hasValue,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 6),
          asyncGrades.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () =>
                const ThudoMetricGridSkeleton(metricCount: 3, listItemCount: 4),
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
              final semesterCourses = activeSemester == null
                  ? allCourses
                  : allCourses
                        .where((c) => c.semester.trim() == activeSemester)
                        .toList(growable: false);
              final normalizedQuery = _gradesQuery.trim().toLowerCase();
              final visibleCourses = normalizedQuery.isEmpty
                  ? semesterCourses
                  : semesterCourses
                        .where(
                          (c) =>
                              c.courseName.toLowerCase().contains(
                                normalizedQuery,
                              ) ||
                              c.semester.toLowerCase().contains(
                                normalizedQuery,
                              ) ||
                              c.grade.toLowerCase().contains(normalizedQuery),
                        )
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
                    padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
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
                              size: 54,
                              strokeWidth: 5,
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
                        const SizedBox(height: 10),
                        ThudoCardGrid(
                          minCardWidth: 140,
                          maxColumns: 3,
                          gap: 8,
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
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ThudoFilterPill(
                          label: '全部学期',
                          selected: activeSemester == null,
                          expand: false,
                          onPressed: () =>
                              setState(() => _selectedSemester = null),
                        ),
                        for (final sem in semesters)
                          ThudoFilterPill(
                            label: sem,
                            selected: activeSemester == sem,
                            expand: false,
                            onPressed: () =>
                                setState(() => _selectedSemester = sem),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  ThudoTextField(
                    key: const ValueKey<String>('grades-search-input'),
                    controller: _gradesSearchController,
                    hint: '搜索课程名称、学期或成绩',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    suffixIcon: _gradesQuery.isNotEmpty
                        ? ThudoIconButton(
                            tooltip: '清除搜索',
                            onPressed: () {
                              _gradesSearchController.clear();
                              setState(() => _gradesQuery = '');
                            },
                            icon: const Icon(Icons.close_rounded, size: 16),
                          )
                        : null,
                    onChanged: (value) => setState(() => _gradesQuery = value),
                  ),
                  const SizedBox(height: 10),
                  if (visibleCourses.isEmpty)
                    const _EmptyCard(
                      icon: Icons.search_off_rounded,
                      title: '没有匹配的成绩记录',
                      subtitle: '请调整关键词或切换学期筛选条件。',
                    )
                  else
                    ThudoCardGrid(
                      minCardWidth: 300,
                      maxColumns: 2,
                      gap: 8,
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
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: [
          ThudoSurface(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '按课程号或课程名查询单科成绩',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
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
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final course in filteredMyCourses.take(20))
                        ThudoFilterPill(
                          label: courseIdByName[course.courseName] != null
                              ? '${course.courseName} (${courseIdByName[course.courseName]})'
                              : course.courseName,
                          selected:
                              _quickSelectedGrade?.courseName ==
                                  course.courseName &&
                              _quickSelectedGrade?.semester ==
                                  course.semester,
                          expand: false,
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
                      for (final item in filteredPlanCourses.take(15))
                        if (!filteredMyCourses.any(
                          (c) => c.courseName == item.name,
                        ))
                          ThudoFilterPill(
                            label: '${item.name} (${item.courseId})',
                            selected:
                                _courseIdController.text.trim() ==
                                item.courseId,
                            expand: false,
                            onPressed: () {
                              _courseIdController.text = item.courseId;
                              setState(() {
                                _lookupFilter = item.courseId;
                                _quickSelectedGrade = null;
                              });
                              _submitLookup();
                            },
                          ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (_quickSelectedGrade != null) ...[
            const SizedBox(height: 12),
            _MyGradeCourseCard(course: _quickSelectedGrade!),
          ],
          const SizedBox(height: 8),
          ThudoFixedProgressSlot(
            active: asyncScore.isLoading && asyncScore.hasValue,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 6),
          asyncScore.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () =>
                const ThudoMetricGridSkeleton(metricCount: 3, listItemCount: 1),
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
      leadingAccentWidth: 3.5,
      padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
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
  const _MetricChip({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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


enum _ProgramPlanAction {
  majorPlan,
  personalPlan,
  graduateFullPlan,
  graduateProgressPrint,
}

class _ProgramPlanActionsMenuButton extends ConsumerWidget {
  const _ProgramPlanActionsMenuButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final studentKind = ref.watch(currentStudentKindProvider);
    final gradPlanAvailability = ref.watch(
      featureAvailabilityProvider('info_graduate_personal_plan_json'),
    );
    final showGraduateFullPlan =
        studentKind == StudentKind.graduate ||
        (studentKind == StudentKind.unknown &&
            gradPlanAvailability.status?.available == true);
    return Material(
      type: MaterialType.transparency,
      child: PopupMenuButton<_ProgramPlanAction>(
        key: const ValueKey('program-plan-actions-menu-btn'),
        tooltip: '官方入口',
        onSelected: (action) {
          switch (action) {
            case _ProgramPlanAction.majorPlan:
              openAuthenticatedWebView(
                context,
                title: '本专业培养方案',
                url: CampusWebViewRegistry.majorCurriculumPlanUrl,
                subtitle: '免登录培养方案查询',
              );
            case _ProgramPlanAction.personalPlan:
              openAuthenticatedWebView(
                context,
                title: '制定个人培养计划',
                url: CampusWebViewRegistry.personalStudyPlanUrl,
                subtitle: '免登录个人培养计划',
              );
            case _ProgramPlanAction.graduateFullPlan:
              showThudoDialog<void>(
                context: context,
                builder: (_) => const _GraduateFullPlanDialog(),
              );
            case _ProgramPlanAction.graduateProgressPrint:
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const GraduateProgressAndSelfPrintPage(),
                ),
              );
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(
            key: ValueKey('program-major-plan-btn'),
            value: _ProgramPlanAction.majorPlan,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.menu_book_outlined, size: 18),
                SizedBox(width: 8),
                Text('本专业培养方案'),
              ],
            ),
          ),
          const PopupMenuItem(
            key: ValueKey('program-personal-plan-btn'),
            value: _ProgramPlanAction.personalPlan,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.edit_note_rounded, size: 18),
                SizedBox(width: 8),
                Text('制定个人培养计划'),
              ],
            ),
          ),
          if (showGraduateFullPlan)
            const PopupMenuItem(
              key: ValueKey('program-graduate-full-plan-btn'),
              value: _ProgramPlanAction.graduateFullPlan,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.school_outlined, size: 18),
                  SizedBox(width: 8),
                  Text('查看研究生完整培养计划'),
                ],
              ),
            ),
          const PopupMenuItem(
            key: ValueKey('program-graduate-progress-print-btn'),
            value: _ProgramPlanAction.graduateProgressPrint,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.fact_check_outlined, size: 18),
                SizedBox(width: 8),
                Text('培养环节与自助打印'),
              ],
            ),
          ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.open_in_new_rounded, size: 15, color: colors.ink),
              const SizedBox(width: 5),
              Text(
                '官方入口',
                style: textTheme.labelMedium?.copyWith(
                  color: colors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.arrow_drop_down_rounded, size: 16, color: colors.muted),
            ],
          ),
        ),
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

    final dialogWidth = (MediaQuery.sizeOf(context).width - 48).clamp(
      280.0,
      560.0,
    );

    return ThudoDialog(
      title: const Text('研究生完整培养计划'),
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 620),
      body: SizedBox(
        width: dialogWidth,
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
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final searchField = ThudoTextField(
                            key: const ValueKey('graduate-full-plan-search'),
                            controller: _searchController,
                            hint: '搜索课程名称或课程号…',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 18,
                            ),
                            onChanged: (value) =>
                                setState(() => _searchQuery = value),
                          );
                          final kindPills = Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ThudoFilterPill(
                                label: '全部',
                                selected: _selectedKind == null,
                                expand: false,
                                onPressed: () =>
                                    setState(() => _selectedKind = null),
                              ),
                              for (final kind
                                  in rust_program.CourseSetKind.values)
                                ThudoFilterPill(
                                  label: _kindLabel(kind),
                                  selected: _selectedKind == kind,
                                  expand: false,
                                  onPressed: () =>
                                      setState(() => _selectedKind = kind),
                                ),
                            ],
                          );
                          if (constraints.maxWidth >= 720) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: searchField),
                                const SizedBox(width: 8),
                                kindPills,
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              searchField,
                              const SizedBox(height: 8),
                              kindPills,
                            ],
                          );
                        },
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
      showThudoToast(
        context,
        savedPath != null && savedPath.isNotEmpty
            ? '已保存电子成绩单 PDF：$savedPath'
            : '已下载电子成绩单 PDF（${bytes.length} 字节）',
      );
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(context, infoPortalFailureMessage(error), isError: true);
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
            const SizedBox(height: 12),
            ThudoFixedProgressSlot(
              active:
                  (progressAsync.isLoading && progressAsync.hasValue) ||
                  (englishTranscriptAsync != null &&
                      englishTranscriptAsync.isLoading &&
                      englishTranscriptAsync.hasValue) ||
                  (printAsync != null &&
                      printAsync.isLoading &&
                      printAsync.hasValue),
              borderRadius: BorderRadius.circular(999),
            ),
            const SizedBox(height: 6),
            Text(
              '培养环节总览',
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            progressAsync.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const ThudoMetricGridSkeleton(
                metricCount: 3,
                listItemCount: 3,
              ),
              error: (error, _) => _ErrorCard(
                message: infoPortalFailureMessage(error),
                onRetry: () => ref.invalidate(infoGraduateProgressProvider),
              ),
              data: (overview) =>
                  _GraduateProgressSections(overview: overview),
            ),
            const SizedBox(height: 22),
            Text(
              '自助打印记录',
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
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
            const SizedBox(height: 10),
            if (isEnglishTab)
              englishTranscriptAsync!.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
                loading: () => const ThudoListSkeleton(itemCount: 3),
                error: (error, _) => _ErrorCard(
                  message: infoPortalFailureMessage(error),
                  onRetry: () =>
                      ref.invalidate(infoGraduateEnglishTranscriptProvider),
                ),
                data: (transcript) => _GraduateEnglishTranscriptSection(
                  transcript: transcript,
                ),
              )
            else
              printAsync!.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
                loading: () => const ThudoListSkeleton(itemCount: 3),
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
                                      height: 10,
                                      thickness: 0.6,
                                      color: colors.border.withValues(
                                        alpha: 0.5,
                                      ),
                                    ),
                                  _buildProgressRow(
                                    context,
                                    colors: colors,
                                    row: section.rows[r],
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

  Widget _buildProgressRow(
    BuildContext context, {
    required OverviewColors colors,
    required List<String> row,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final keyText = row.isNotEmpty ? row.first.trim() : '';
    final values = row
        .skip(1)
        .map((cell) => cell.trim())
        .where((cell) => cell.isNotEmpty)
        .toList(growable: false);

    if (values.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Text(
          keyText,
          style: textTheme.bodyMedium?.copyWith(color: colors.ink),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 96, maxWidth: 168),
            child: Text(
              keyText,
              style: textTheme.bodySmall?.copyWith(
                color: colors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final value in values) _buildProgressValueCell(
                  context,
                  colors: colors,
                  value: value,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressValueCell(
    BuildContext context, {
    required OverviewColors colors,
    required String value,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final tone = _resolveProgressValueTone(value);
    if (tone != null) {
      return ThudoStatusPill(
        label: value,
        tone: tone,
        compact: true,
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        value,
        textAlign: TextAlign.right,
        style: textTheme.bodySmall?.copyWith(
          color: colors.ink,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  ThudoStatusTone? _resolveProgressValueTone(String value) {
    if (value.contains('未通过') ||
        value.contains('不合格') ||
        value.contains('退回') ||
        value.contains('驳回')) {
      return ThudoStatusTone.danger;
    }
    if (value.contains('通过') ||
        value.contains('已完成') ||
        value.contains('合格') ||
        value.contains('已提交') ||
        value.contains('已达标') ||
        value.contains('已归档')) {
      return ThudoStatusTone.success;
    }
    if (value.contains('进行中') ||
        value.contains('审核') ||
        value.contains('待') ||
        value.contains('未完成') ||
        value.contains('未提交')) {
      return ThudoStatusTone.warning;
    }
    return null;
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
                      ThudoButton(
                        key: ValueKey('self-print-download-pdf-${record.id}'),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.xs,
                        loading: downloadingIds.contains(record.id.trim()),
                        onPress: downloadingIds.contains(record.id.trim())
                            ? null
                            : () => onDownloadPdf!(record),
                        prefix: const Icon(Icons.download_rounded, size: 14),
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

// ---------------------------------------------------------------------------
// Wave 3: ZHJW / BYLX Read-Only Providers & Tabs
// ---------------------------------------------------------------------------

final zhjwAllCompletedGradesProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.allCompletedGrades();
    });

final zhjwStudentStatusInfoProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.studentStatusInfo();
    });

final zhjwStudentPhotoBytesProvider =
    FutureProvider.autoDispose<InfoDownloadedFile>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.studentPhotoBytes();
    });

final zhjwOpenOfficeHoursProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.openOfficeHours();
    });

final zhjwCetTicketInfoProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.cetTicketInfo();
    });

final zhjwMajorTrainingPlanProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.majorTrainingPlan();
    });

final zhjwGraduatePersonalPlanProvider =
    FutureProvider.autoDispose<GraduatePersonalPlan>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.graduatePersonalPlan();
    });

final zhjwThesisReviewStatusProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.thesisReviewStatus();
    });

final zhjwThesisDefenseInfoProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.thesisDefenseInfo();
    });

final zhjwGraduationPreApplyStatusProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.graduationPreApplyStatus();
    });

final zhjwGraduationClearanceStatusProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.graduationClearanceStatus();
    });

final zhjwDegreeApplicationChecklistProvider =
    FutureProvider.autoDispose<DegreeApplicationChecklist>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return client.infoPortal.degreeApplicationChecklist();
    });

class _ZhjwAcademicServicesTab extends ConsumerWidget {
  const _ZhjwAcademicServicesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = <({String apiId, Widget card})>[
      (
        apiId: 'info_all_completed_grades_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-all-completed-grades'),
          icon: Icons.fact_check_outlined,
          title: '全部已修成绩',
          subtitle: '查看教务系统全部已修课程与学分绩点汇总',
          defaultExpandOnWide: true,
          onRefresh: (ref) => ref.invalidate(zhjwAllCompletedGradesProvider),
          bodyBuilder: (_) => const _ZhjwAllCompletedGradesBody(),
        ),
      ),
      (
        apiId: 'info_student_status_info_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-student-status-info'),
          icon: Icons.badge_outlined,
          title: '学籍基本信息',
          subtitle: '学号、院系、专业、导师及在籍状态',
          defaultExpandOnWide: true,
          onRefresh: (ref) => ref.invalidate(zhjwStudentStatusInfoProvider),
          bodyBuilder: (_) => const _ZhjwStudentStatusInfoBody(),
        ),
      ),
      (
        apiId: 'info_student_photo_bytes',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-student-photo'),
          icon: Icons.portrait_outlined,
          title: '学籍证件照',
          subtitle: '安全按需预览，默认不自动加载或暴露',
          bodyBuilder: (_) => const _ZhjwStudentPhotoBody(),
        ),
      ),
      (
        apiId: 'info_open_office_hours_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-open-office-hours'),
          icon: Icons.schedule_outlined,
          title: '教师开放交流时间',
          subtitle: '查看院系教师开放答疑与交流安排',
          onRefresh: (ref) => ref.invalidate(zhjwOpenOfficeHoursProvider),
          bodyBuilder: (_) => const _ZhjwOpenOfficeHoursBody(),
        ),
      ),
      (
        apiId: 'info_cet_ticket_info_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-cet-ticket-info'),
          icon: Icons.confirmation_number_outlined,
          title: '四六级准考证',
          subtitle: '查询四六级考场、座位号与准考证号',
          onRefresh: (ref) => ref.invalidate(zhjwCetTicketInfoProvider),
          bodyBuilder: (_) => const _ZhjwCetTicketInfoBody(),
        ),
      ),
      (
        apiId: 'info_major_training_plan_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-major-training-plan'),
          icon: Icons.menu_book_outlined,
          title: '本专业培养方案',
          subtitle: '按模块浏览本专业课程设置与学分要求',
          onRefresh: (ref) => ref.invalidate(zhjwMajorTrainingPlanProvider),
          bodyBuilder: (_) => const _ZhjwMajorTrainingPlanBody(),
        ),
      ),
      (
        apiId: 'info_graduate_personal_plan_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-graduate-personal-plan'),
          icon: Icons.assignment_outlined,
          title: '个人培养计划课程清单（PYXX_YJS）',
          subtitle: '查看研究生个人培养计划总学分、课程属性与修读状态',
          onRefresh: (ref) => ref.invalidate(zhjwGraduatePersonalPlanProvider),
          bodyBuilder: (_) => const _ZhjwGraduatePersonalPlanBody(),
        ),
      ),
    ];

    final visibleCards = <Widget>[
      for (final entry in entries)
        if (ref.watch(featureAvailabilityProvider(entry.apiId)).available)
          entry.card,
    ];

    return ListView(
      key: const ValueKey('zhjw-academic-services-list'),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      children: [
        if (visibleCards.isEmpty)
          const ThudoEmptyStateCard(
            icon: Icons.lock_person_outlined,
            title: '当前账号暂无可用学籍与教务卡片',
            subtitle: '当前账号身份暂无匹配的教务只读查询项。',
          )
        else
          for (var i = 0; i < visibleCards.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            visibleCards[i],
          ],
      ],
    );
  }
}

class _ZhjwThesisGraduationTab extends ConsumerWidget {
  const _ZhjwThesisGraduationTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = <({String apiId, Widget card})>[
      (
        apiId: 'info_thesis_review_status_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-thesis-review-status'),
          icon: Icons.rate_review_outlined,
          title: '学位论文评阅结果',
          subtitle: '查看论文送审进度、盲审评分与评阅结论',
          defaultExpandOnWide: true,
          onRefresh: (ref) => ref.invalidate(zhjwThesisReviewStatusProvider),
          bodyBuilder: (_) => const _ZhjwThesisReviewStatusBody(),
        ),
      ),
      (
        apiId: 'info_thesis_defense_info_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-thesis-defense-info'),
          icon: Icons.record_voice_over_outlined,
          title: '论文答辩信息',
          subtitle: '答辩时间地点、答辩委员会与最终结果',
          defaultExpandOnWide: true,
          onRefresh: (ref) => ref.invalidate(zhjwThesisDefenseInfoProvider),
          bodyBuilder: (_) => const _ZhjwThesisDefenseInfoBody(),
        ),
      ),
      (
        apiId: 'info_graduation_pre_apply_status_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-graduation-pre-apply'),
          icon: Icons.checklist_rtl_outlined,
          title: '毕业预申请核对进度',
          subtitle: '核对毕业预申请状态与各项资格审核结果',
          onRefresh: (ref) =>
              ref.invalidate(zhjwGraduationPreApplyStatusProvider),
          bodyBuilder: (_) => const _ZhjwGraduationPreApplyBody(),
        ),
      ),
      (
        apiId: 'info_graduation_clearance_status_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-graduation-clearance'),
          icon: Icons.verified_outlined,
          title: '毕业离校各部门办理进度',
          subtitle: '查看离校各职能部门手续完成情况与办理地点',
          onRefresh: (ref) =>
              ref.invalidate(zhjwGraduationClearanceStatusProvider),
          bodyBuilder: (_) => const _ZhjwGraduationClearanceBody(),
        ),
      ),
      (
        apiId: 'info_degree_application_checklist_json',
        card: _ZhjwExpandableCard(
          headerKey: const ValueKey('zhjw-card-degree-application-checklist'),
          icon: Icons.school_outlined,
          title: '学位申报检查单（只读）',
          subtitle: '查看学位申报资格核验与各项材料完成状态',
          onRefresh: (ref) =>
              ref.invalidate(zhjwDegreeApplicationChecklistProvider),
          bodyBuilder: (_) => const _ZhjwDegreeChecklistBody(),
        ),
      ),
    ];

    final visibleCards = <Widget>[
      for (final entry in entries)
        if (ref.watch(featureAvailabilityProvider(entry.apiId)).available)
          entry.card,
    ];

    return ListView(
      key: const ValueKey('zhjw-thesis-graduation-list'),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      children: [
        if (visibleCards.isEmpty)
          const ThudoEmptyStateCard(
            icon: Icons.lock_person_outlined,
            title: '当前账号暂无可用论文与毕业卡片',
            subtitle: '当前账号身份暂无匹配的论文或毕业查询项。',
          )
        else
          for (var i = 0; i < visibleCards.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            visibleCards[i],
          ],
      ],
    );
  }
}

class _ZhjwDegreeChecklistBody extends ConsumerWidget {
  const _ZhjwDegreeChecklistBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final async = ref.watch(zhjwDegreeApplicationChecklistProvider);
    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: ThudoFixedProgressSlot(active: true),
      ),
      error: (error, _) => ThudoErrorStateCard(
        title: '学位申报检查单读取失败',
        subtitle: error.toString(),
        actionLabel: '重试',
        onAction: () => ref.invalidate(zhjwDegreeApplicationChecklistProvider),
      ),
      data: (checklist) {
        if (checklist.items.isEmpty) {
          return const ThudoEmptyStateCard(
            icon: Icons.school_outlined,
            title: '暂无学位申报检查项',
            subtitle: '当前账号未处于学位申报阶段或教务系统暂无检查单数据。',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ThudoStatusPill(
                  label:
                      '已完成 ${checklist.completedCount} / ${checklist.totalCount}',
                  tone: checklist.completedCount == checklist.totalCount
                      ? ThudoStatusTone.success
                      : ThudoStatusTone.info,
                  compact: true,
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final item in checklist.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.itemName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.ink,
                              ),
                            ),
                            if (item.detail != null &&
                                item.detail!.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  item.detail!.trim(),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ThudoStatusPill(
                        label: item.status.isNotEmpty
                            ? item.status
                            : (item.completed ? '已完成' : '待处理'),
                        tone: item.completed
                            ? ThudoStatusTone.success
                            : ThudoStatusTone.warning,
                        compact: true,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ZhjwExpandableCard extends ConsumerStatefulWidget {
  const _ZhjwExpandableCard({
    required this.headerKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.bodyBuilder,
    this.onRefresh,
    this.defaultExpandOnWide = false,
  });

  final Key headerKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final WidgetBuilder bodyBuilder;
  final void Function(WidgetRef ref)? onRefresh;
  final bool defaultExpandOnWide;

  @override
  ConsumerState<_ZhjwExpandableCard> createState() =>
      _ZhjwExpandableCardState();
}

class _ZhjwExpandableCardState extends ConsumerState<_ZhjwExpandableCard> {
  bool _expanded = false;
  bool _initializedExpansion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedExpansion) {
      _initializedExpansion = true;
      _expanded =
          widget.defaultExpandOnWide && MediaQuery.sizeOf(context).width >= 960;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return ThudoSurface(
      leadingAccentColor: colors.primary,
      leadingAccentWidth: 3.5,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: widget.headerKey,
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(
                children: [
                  _IconBadge(
                    icon: widget.icon,
                    backgroundColor: colors.primary.withValues(alpha: 0.12),
                    foregroundColor: colors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.subtitle,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_expanded && widget.onRefresh != null)
                    ThudoIconButton(
                      tooltip: '刷新${widget.title}',
                      onPressed: () => widget.onRefresh!(ref),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                    ),
                  ThudoExpandChevron(expanded: _expanded, color: colors.muted),
                ],
              ),
            ),
          ),
          ThudoCollapsibleSection(
            expanded: _expanded,
            child: _expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(height: 1, color: colors.border),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: widget.bodyBuilder(context),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _ZhjwAllCompletedGradesBody extends ConsumerWidget {
  const _ZhjwAllCompletedGradesBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwAllCompletedGradesProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取全部已修成绩…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwAllCompletedGradesProvider),
      ),
      data: (data) {
        final summaryFields = _zhjwKeyValueList(data['summary_fields']);
        final courses = _zhjwMapList(data['courses']);
        if (summaryFields.isEmpty && courses.isEmpty) {
          return const _ZhjwEmptyInline(message: '暂无已修成绩记录');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (summaryFields.isNotEmpty) ...[
              _ZhjwKeyValueWrap(fields: summaryFields),
              const SizedBox(height: 12),
            ],
            if (courses.isNotEmpty) ...[
              Text(
                '共 ${courses.length} 门已修课程',
                style: textTheme.labelMedium?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < courses.length; i++) ...[
                if (i > 0) Divider(height: 16, color: colors.border),
                _ZhjwCompletedCourseRow(course: courses[i]),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _ZhjwCompletedCourseRow extends StatelessWidget {
  const _ZhjwCompletedCourseRow({required this.course});

  final Map<String, dynamic> course;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final name = _zhjwText(course['course_name']);
    final code = _zhjwText(course['course_code']);
    final semester = _zhjwText(course['semester']);
    final grade = _zhjwText(course['grade']);
    final credit = course['credit'];
    final gradePoint = course['grade_point'];
    final property = _zhjwText(course['course_property']);
    final examType = _zhjwText(course['exam_type']);

    final meta = <String>[
      if (semester.isNotEmpty) semester,
      if (code.isNotEmpty) code,
      if (credit is num) '${_formatCredit(credit.toDouble())} 学分',
      if (gradePoint is num) '绩点 $gradePoint',
      if (property.isNotEmpty) property,
      if (examType.isNotEmpty) examType,
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name.isEmpty ? '未知课程' : name,
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  meta.join(' · '),
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (grade.isNotEmpty) ...[
          const SizedBox(width: 8),
          ThudoStatusPill(
            label: grade,
            tone: _zhjwGradeTone(grade),
            compact: true,
          ),
        ],
      ],
    );
  }
}

class _ZhjwStudentStatusInfoBody extends ConsumerWidget {
  const _ZhjwStudentStatusInfoBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwStudentStatusInfoProvider);
    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取学籍基本信息…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwStudentStatusInfoProvider),
      ),
      data: (data) {
        final primaryFields = <(String, String)>[
          if (_zhjwText(data['name']).isNotEmpty) ('姓名', _zhjwText(data['name'])),
          if (_zhjwText(data['student_id']).isNotEmpty)
            ('学号', _zhjwText(data['student_id'])),
          if (_zhjwText(data['gender']).isNotEmpty)
            ('性别', _zhjwText(data['gender'])),
          if (_zhjwText(data['department']).isNotEmpty)
            ('院系', _zhjwText(data['department'])),
          if (_zhjwText(data['major']).isNotEmpty)
            ('专业', _zhjwText(data['major'])),
          if (_zhjwText(data['degree_type']).isNotEmpty)
            ('培养层次', _zhjwText(data['degree_type'])),
          if (_zhjwText(data['advisor']).isNotEmpty)
            ('导师', _zhjwText(data['advisor'])),
          if (_zhjwText(data['enrollment_date']).isNotEmpty)
            ('入学日期', _zhjwText(data['enrollment_date'])),
          if (_zhjwText(data['expected_graduation']).isNotEmpty)
            ('预计毕业', _zhjwText(data['expected_graduation'])),
          if (_zhjwText(data['status']).isNotEmpty)
            ('学籍状态', _zhjwText(data['status'])),
        ];
        final extraFields = _zhjwKeyValueList(data['fields']);
        final seenLabels = primaryFields.map((e) => e.$1).toSet();
        final merged = <(String, String)>[
          ...primaryFields,
          for (final item in extraFields)
            if (!seenLabels.contains(item.$1)) item,
        ];
        if (merged.isEmpty) {
          return const _ZhjwEmptyInline(message: '暂未获取到学籍基本信息');
        }
        return _ZhjwKeyValueWrap(fields: merged);
      },
    );
  }
}

class _ZhjwStudentPhotoBody extends StatefulWidget {
  const _ZhjwStudentPhotoBody();

  @override
  State<_ZhjwStudentPhotoBody> createState() => _ZhjwStudentPhotoBodyState();
}

class _ZhjwStudentPhotoBodyState extends State<_ZhjwStudentPhotoBody> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return AnimatedSize(
      duration: ThudoMotion.durationOf(context, ThudoMotion.normal),
      curve: ThudoMotion.standard,
      alignment: Alignment.topCenter,
      child: ThudoAnimatedSwitcher(
        child: !_revealed
            ? Column(
                key: const ValueKey('zhjw-photo-locked'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: colors.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '为保护个人隐私，学籍证件照默认隐藏，仅在您手动点击后按需加载。',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _foruiButton(
                        context,
                        key: const ValueKey('zhjw-photo-load-button'),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        onPress: () => setState(() => _revealed = true),
                        prefix: const Icon(Icons.visibility_outlined, size: 16),
                        child: const Text('加载证件照预览'),
                      ),
                    ],
                  ),
                ],
              )
            : _ZhjwStudentPhotoPreview(
                key: const ValueKey('zhjw-photo-preview'),
                onHide: () => setState(() => _revealed = false),
              ),
      ),
    );
  }
}

class _ZhjwStudentPhotoPreview extends ConsumerWidget {
  const _ZhjwStudentPhotoPreview({super.key, required this.onHide});

  final VoidCallback onHide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwStudentPhotoBytesProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在安全加载学籍证件照…'),
      error: (err, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ZhjwErrorInline(
            message: academicExtraErrorMessage(err),
            onRetry: () => ref.invalidate(zhjwStudentPhotoBytesProvider),
          ),
          const SizedBox(height: 8),
          _foruiButton(
            context,
            key: const ValueKey('zhjw-photo-hide-button'),
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: onHide,
            prefix: const Icon(Icons.visibility_off_outlined, size: 16),
            child: const Text('隐藏证件照'),
          ),
        ],
      ),
      data: (file) {
        if (file.bytes.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _ZhjwEmptyInline(message: '暂未获取到证件照图像数据'),
              const SizedBox(height: 8),
              _foruiButton(
                context,
                key: const ValueKey('zhjw-photo-hide-button'),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: onHide,
                child: const Text('收起'),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 108,
                    height: 144,
                    color: colors.muted.withValues(alpha: 0.1),
                    child: Image.memory(
                      file.bytes,
                      key: const ValueKey('zhjw-photo-image'),
                      fit: BoxFit.cover,
                      frameBuilder: thudoImageFrameBuilder(
                        placeholder: Container(
                          color: colors.muted.withValues(alpha: 0.1),
                        ),
                      ),
                      errorBuilder: (_, _, _) => Center(
                        child: Icon(
                          Icons.portrait_outlined,
                          size: 36,
                          color: colors.muted,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ThudoStatusPill(
                        icon: Icons.verified_user_outlined,
                        label: '已按需加载',
                        tone: ThudoStatusTone.success,
                        compact: true,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '格式：${file.contentType ?? 'image/*'} · '
                        '${(file.bytes.length / 1024).toStringAsFixed(1)} KB',
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _foruiButton(
                            context,
                            key: const ValueKey('zhjw-photo-hide-button'),
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            onPress: onHide,
                            prefix: const Icon(
                              Icons.visibility_off_outlined,
                              size: 16,
                            ),
                            child: const Text('隐藏证件照'),
                          ),
                          _foruiButton(
                            context,
                            variant: FButtonVariant.ghost,
                            size: FButtonSizeVariant.sm,
                            onPress: () =>
                                ref.invalidate(zhjwStudentPhotoBytesProvider),
                            prefix: const Icon(Icons.refresh_rounded, size: 16),
                            child: const Text('重新加载'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _ZhjwOpenOfficeHoursBody extends ConsumerWidget {
  const _ZhjwOpenOfficeHoursBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwOpenOfficeHoursProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取教师开放交流时间…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwOpenOfficeHoursProvider),
      ),
      data: (data) {
        final records = _zhjwMapList(data['records']);
        if (records.isEmpty) {
          return const _ZhjwEmptyInline(message: '当前暂无教师开放交流时间安排');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < records.length; i++) ...[
              if (i > 0) Divider(height: 16, color: colors.border),
              Builder(
                builder: (context) {
                  final rec = records[i];
                  final teacher = _zhjwText(rec['teacher_name']);
                  final dept = _zhjwText(rec['department']);
                  final officeTime = _zhjwText(rec['office_time']);
                  final location = _zhjwText(rec['location']);
                  final topic = _zhjwText(rec['topic']);
                  final contact = _zhjwText(rec['contact']);
                  final status = _zhjwText(rec['status']);
                  final semester = _zhjwText(rec['semester']);
                  final remarks = _zhjwText(rec['remarks']);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              [
                                if (teacher.isNotEmpty) teacher,
                                if (dept.isNotEmpty) dept,
                              ].join(' · '),
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (status.isNotEmpty)
                            ThudoStatusPill(
                              label: status,
                              tone: _zhjwStatusTone(status),
                              compact: true,
                            ),
                        ],
                      ),
                      if (officeTime.isNotEmpty || location.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (semester.isNotEmpty) semester,
                            if (officeTime.isNotEmpty) '时间：$officeTime',
                            if (location.isNotEmpty) '地点：$location',
                          ].join(' · '),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                      if (topic.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text('主题：$topic', style: textTheme.bodySmall),
                      ],
                      if (contact.isNotEmpty || remarks.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          [
                            if (contact.isNotEmpty) '联系：$contact',
                            if (remarks.isNotEmpty) remarks,
                          ].join(' · '),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ZhjwCetTicketInfoBody extends ConsumerWidget {
  const _ZhjwCetTicketInfoBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwCetTicketInfoProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取四六级准考证信息…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwCetTicketInfoProvider),
      ),
      data: (data) {
        final tickets = _zhjwMapList(data['tickets']);
        final fields = _zhjwKeyValueList(data['fields']);
        final notice = _zhjwText(data['notice']);
        if (tickets.isEmpty && fields.isEmpty && notice.isEmpty) {
          return const _ZhjwEmptyInline(message: '当前暂无四六级准考证信息');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (notice.isNotEmpty) ...[
              Text(
                notice,
                style: textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 10),
            ],
            if (fields.isNotEmpty) ...[
              _ZhjwKeyValueWrap(fields: fields),
              if (tickets.isNotEmpty) const SizedBox(height: 12),
            ],
            for (var i = 0; i < tickets.length; i++) ...[
              if (i > 0) Divider(height: 16, color: colors.border),
              Builder(
                builder: (context) {
                  final t = tickets[i];
                  final level = _zhjwText(t['exam_level']);
                  final session = _zhjwText(t['exam_session']);
                  final ticketNo = _zhjwText(t['ticket_number']);
                  final examDate = _zhjwText(t['exam_date']);
                  final room = _zhjwText(t['exam_room']);
                  final seat = _zhjwText(t['seat_number']);
                  final campus = _zhjwText(t['campus']);
                  final status = _zhjwText(t['status']);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              [
                                if (level.isNotEmpty) level,
                                if (session.isNotEmpty) session,
                              ].join(' · '),
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (status.isNotEmpty)
                            ThudoStatusPill(
                              label: status,
                              tone: _zhjwStatusTone(status),
                              compact: true,
                            ),
                        ],
                      ),
                      if (ticketNo.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '准考证号：$ticketNo',
                          style: textTheme.bodySmall?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                      if (examDate.isNotEmpty ||
                          room.isNotEmpty ||
                          seat.isNotEmpty ||
                          campus.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          [
                            if (examDate.isNotEmpty) '时间：$examDate',
                            if (campus.isNotEmpty) campus,
                            if (room.isNotEmpty) '考场：$room',
                            if (seat.isNotEmpty) '座位：$seat',
                          ].join(' · '),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ZhjwMajorTrainingPlanBody extends ConsumerWidget {
  const _ZhjwMajorTrainingPlanBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwMajorTrainingPlanProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取本专业培养方案…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwMajorTrainingPlanProvider),
      ),
      data: (data) {
        final title = _zhjwText(data['title']);
        final metadata = _zhjwKeyValueList(data['metadata']);
        final sections = _zhjwMapList(data['sections']);
        if (title.isEmpty && metadata.isEmpty && sections.isEmpty) {
          return const _ZhjwEmptyInline(message: '暂未获取到本专业培养方案');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title.isNotEmpty) ...[
              Text(
                title,
                style: textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (metadata.isNotEmpty) ...[
              _ZhjwKeyValueWrap(fields: metadata),
              const SizedBox(height: 12),
            ],
            for (var i = 0; i < sections.length; i++) ...[
              if (i > 0) Divider(height: 18, color: colors.border),
              Builder(
                builder: (context) {
                  final sec = sections[i];
                  final secTitle = _zhjwText(sec['title']);
                  final courses = _zhjwMapList(sec['courses']);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (secTitle.isNotEmpty) ...[
                        Text(
                          secTitle,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      for (final c in courses) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  [
                                    if (_zhjwText(c['course_name']).isNotEmpty)
                                      _zhjwText(c['course_name']),
                                    if (_zhjwText(c['course_code']).isNotEmpty)
                                      '(${_zhjwText(c['course_code'])})',
                                  ].join(' '),
                                  style: textTheme.bodySmall,
                                ),
                              ),
                              if (c['credit'] is num) ...[
                                const SizedBox(width: 8),
                                Text(
                                  '${_formatCredit((c['credit'] as num).toDouble())} 学分',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                              if (c['required'] is bool) ...[
                                const SizedBox(width: 6),
                                ThudoStatusPill(
                                  label: (c['required'] as bool) ? '必修' : '选修',
                                  tone: (c['required'] as bool)
                                      ? ThudoStatusTone.primary
                                      : ThudoStatusTone.neutral,
                                  compact: true,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ZhjwGraduatePersonalPlanBody extends ConsumerWidget {
  const _ZhjwGraduatePersonalPlanBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwGraduatePersonalPlanProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取个人培养计划课程清单…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwGraduatePersonalPlanProvider),
      ),
      data: (plan) {
        if (plan.courses.isEmpty && plan.totalCredit <= 0) {
          return const _ZhjwEmptyInline(message: '暂未获取到个人培养计划课程清单');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ThudoStatusPill(
                  icon: Icons.school_outlined,
                  label: '计划总学分 ${_formatCredit(plan.totalCredit)}',
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
                ThudoStatusPill(
                  icon: Icons.list_alt_rounded,
                  label: '共 ${plan.courses.length} 门课程',
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
              ],
            ),
            if (plan.courses.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (var i = 0; i < plan.courses.length; i++) ...[
                if (i > 0) Divider(height: 16, color: colors.border),
                _ZhjwPersonalPlanCourseRow(
                  course: plan.courses[i],
                  textTheme: textTheme,
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _ZhjwPersonalPlanCourseRow extends StatelessWidget {
  const _ZhjwPersonalPlanCourseRow({
    required this.course,
    required this.textTheme,
  });

  final GraduatePersonalPlanCourse course;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final attr = course.courseAttribute.trim();
    final status = course.status?.trim() ?? '';
    final secondaryParts = <String>[
      if (course.courseId.trim().isNotEmpty) '课程号：${course.courseId.trim()}',
      if (course.semester != null && course.semester!.trim().isNotEmpty)
        course.semester!.trim(),
      if (course.department != null && course.department!.trim().isNotEmpty)
        course.department!.trim(),
      if (course.assessmentMethod != null &&
          course.assessmentMethod!.trim().isNotEmpty)
        course.assessmentMethod!.trim(),
    ];

    final attrTone = (attr.contains('必修') || attr.contains('学位'))
        ? ThudoStatusTone.primary
        : ThudoStatusTone.neutral;
    final statusTone = (status.contains('已修') ||
            status.contains('通过') ||
            status.contains('完成'))
        ? ThudoStatusTone.success
        : (status.contains('在修') || status.contains('已选'))
        ? ThudoStatusTone.info
        : (status.contains('未通过') || status.contains('退'))
        ? ThudoStatusTone.danger
        : ThudoStatusTone.neutral;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                course.name.trim().isEmpty
                    ? (course.courseId.trim().isEmpty
                          ? '未命名课程'
                          : course.courseId.trim())
                    : course.name.trim(),
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${_formatCredit(course.credit)} 学分',
              style: textTheme.bodySmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (attr.isNotEmpty)
              ThudoStatusPill(
                label: attr,
                tone: attrTone,
                compact: true,
              ),
            if (status.isNotEmpty)
              ThudoStatusPill(
                label: status,
                tone: statusTone,
                compact: true,
              ),
            if (secondaryParts.isNotEmpty)
              Text(
                secondaryParts.join(' · '),
                style: textTheme.bodySmall?.copyWith(
                  color: colors.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ZhjwThesisReviewStatusBody extends ConsumerWidget {
  const _ZhjwThesisReviewStatusBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwThesisReviewStatusProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取学位论文评阅结果…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwThesisReviewStatusProvider),
      ),
      data: (data) {
        final thesisTitle = _zhjwText(data['thesis_title']);
        final overallStatus = _zhjwText(data['overall_status']);
        final metadata = _zhjwKeyValueList(data['metadata']);
        final reviews = _zhjwMapList(data['reviews']);
        if (thesisTitle.isEmpty &&
            overallStatus.isEmpty &&
            metadata.isEmpty &&
            reviews.isEmpty) {
          return const _ZhjwEmptyInline(message: '当前暂无学位论文评阅记录');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (thesisTitle.isNotEmpty || overallStatus.isNotEmpty) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (thesisTitle.isNotEmpty)
                    Expanded(
                      child: Text(
                        thesisTitle,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (overallStatus.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    ThudoStatusPill(
                      label: overallStatus,
                      tone: _zhjwStatusTone(overallStatus),
                      compact: true,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (metadata.isNotEmpty) ...[
              _ZhjwKeyValueWrap(fields: metadata),
              const SizedBox(height: 12),
            ],
            for (var i = 0; i < reviews.length; i++) ...[
              if (i > 0) Divider(height: 16, color: colors.border),
              Builder(
                builder: (context) {
                  final r = reviews[i];
                  final label = _zhjwText(r['reviewer_label']);
                  final reviewType = _zhjwText(r['review_type']);
                  final score = _zhjwText(r['score']);
                  final conclusion = _zhjwText(r['conclusion']);
                  final status = _zhjwText(r['status']);
                  final sentDate = _zhjwText(r['sent_date']);
                  final returnDate = _zhjwText(r['return_date']);
                  final comments = _zhjwText(r['comments']);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              [
                                if (label.isNotEmpty) label,
                                if (reviewType.isNotEmpty) reviewType,
                              ].join(' · '),
                              style: textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (score.isNotEmpty) ...[
                            ThudoStatusPill(
                              label: '评分 $score',
                              tone: ThudoStatusTone.primary,
                              compact: true,
                            ),
                            const SizedBox(width: 6),
                          ],
                          if (conclusion.isNotEmpty || status.isNotEmpty)
                            ThudoStatusPill(
                              label: conclusion.isNotEmpty ? conclusion : status,
                              tone: _zhjwStatusTone(
                                conclusion.isNotEmpty ? conclusion : status,
                              ),
                              compact: true,
                            ),
                        ],
                      ),
                      if (sentDate.isNotEmpty || returnDate.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (sentDate.isNotEmpty) '送审：$sentDate',
                            if (returnDate.isNotEmpty) '返回：$returnDate',
                          ].join(' · '),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                      if (comments.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('评语：$comments', style: textTheme.bodySmall),
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ZhjwThesisDefenseInfoBody extends ConsumerWidget {
  const _ZhjwThesisDefenseInfoBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwThesisDefenseInfoProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取论文答辩信息…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwThesisDefenseInfoProvider),
      ),
      data: (data) {
        final title = _zhjwText(data['thesis_title']);
        final englishTitle = _zhjwText(data['english_title']);
        final defenseStatus = _zhjwText(data['defense_status']);
        final result = _zhjwText(data['result']);
        final primaryFields = <(String, String)>[
          if (_zhjwText(data['defense_date']).isNotEmpty)
            ('答辩时间', _zhjwText(data['defense_date'])),
          if (_zhjwText(data['defense_location']).isNotEmpty)
            ('答辩地点', _zhjwText(data['defense_location'])),
          if (_zhjwText(data['committee_chair']).isNotEmpty)
            ('答辩主席', _zhjwText(data['committee_chair'])),
          if (_zhjwText(data['secretary']).isNotEmpty)
            ('答辩秘书', _zhjwText(data['secretary'])),
          if (result.isNotEmpty) ('答辩结果', result),
        ];
        final metadata = _zhjwKeyValueList(data['metadata']);
        final merged = <(String, String)>[...primaryFields, ...metadata];

        if (title.isEmpty &&
            englishTitle.isEmpty &&
            defenseStatus.isEmpty &&
            merged.isEmpty) {
          return const _ZhjwEmptyInline(message: '当前暂无论文答辩信息');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title.isNotEmpty || defenseStatus.isNotEmpty) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title.isNotEmpty)
                    Expanded(
                      child: Text(
                        title,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (defenseStatus.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    ThudoStatusPill(
                      label: defenseStatus,
                      tone: _zhjwStatusTone(defenseStatus),
                      compact: true,
                    ),
                  ],
                ],
              ),
              if (englishTitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  englishTitle,
                  style: textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              ],
              const SizedBox(height: 10),
            ],
            if (merged.isNotEmpty) _ZhjwKeyValueWrap(fields: merged),
          ],
        );
      },
    );
  }
}

class _ZhjwGraduationPreApplyBody extends ConsumerWidget {
  const _ZhjwGraduationPreApplyBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwGraduationPreApplyStatusProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取毕业预申请核对进度…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwGraduationPreApplyStatusProvider),
      ),
      data: (data) {
        final applyStatus = _zhjwText(data['apply_status']);
        final expectedDate = _zhjwText(data['expected_graduation_date']);
        final degreeType = _zhjwText(data['degree_type']);
        final verified = data['verified'];
        final fields = _zhjwKeyValueList(data['fields']);
        final checks = _zhjwMapList(data['checks']);
        final headerFields = <(String, String)>[
          if (applyStatus.isNotEmpty) ('申请状态', applyStatus),
          if (expectedDate.isNotEmpty) ('预计毕业日期', expectedDate),
          if (degreeType.isNotEmpty) ('学位类别', degreeType),
          if (verified is bool) ('核对结果', verified ? '已通过核对' : '待核对'),
          ...fields,
        ];
        if (headerFields.isEmpty && checks.isEmpty) {
          return const _ZhjwEmptyInline(message: '当前暂无毕业预申请核对信息');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (headerFields.isNotEmpty) ...[
              _ZhjwKeyValueWrap(fields: headerFields),
              if (checks.isNotEmpty) const SizedBox(height: 12),
            ],
            for (var i = 0; i < checks.length; i++) ...[
              if (i > 0) Divider(height: 14, color: colors.border),
              Builder(
                builder: (context) {
                  final check = checks[i];
                  final item = _zhjwText(check['item']);
                  final status = _zhjwText(check['status']);
                  final detail = _zhjwText(check['detail']);
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.isEmpty ? '核对项' : item,
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (detail.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                detail,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (status.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        ThudoStatusPill(
                          label: status,
                          tone: _zhjwStatusTone(status),
                          compact: true,
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ZhjwGraduationClearanceBody extends ConsumerWidget {
  const _ZhjwGraduationClearanceBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(zhjwGraduationClearanceStatusProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return async.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const _ZhjwLoadingInline(label: '正在读取毕业离校各部门办理进度…'),
      error: (err, _) => _ZhjwErrorInline(
        message: academicExtraErrorMessage(err),
        onRetry: () => ref.invalidate(zhjwGraduationClearanceStatusProvider),
      ),
      data: (data) {
        final studentInfo = _zhjwKeyValueList(data['student_info']);
        final steps = _zhjwMapList(data['steps']);
        final completedCount = (data['completed_count'] as num?)?.toInt() ?? 0;
        final totalCount =
            (data['total_count'] as num?)?.toInt() ?? steps.length;
        if (studentInfo.isEmpty && steps.isEmpty) {
          return const _ZhjwEmptyInline(message: '当前暂无毕业离校办理进度');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ThudoStatusPill(
                  icon: Icons.verified_outlined,
                  label: '已完成 $completedCount / $totalCount 项',
                  tone: totalCount > 0 && completedCount >= totalCount
                      ? ThudoStatusTone.success
                      : ThudoStatusTone.primary,
                  compact: true,
                ),
              ],
            ),
            if (studentInfo.isNotEmpty) ...[
              const SizedBox(height: 10),
              _ZhjwKeyValueWrap(fields: studentInfo),
            ],
            if (steps.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (var i = 0; i < steps.length; i++) ...[
                if (i > 0) Divider(height: 14, color: colors.border),
                Builder(
                  builder: (context) {
                    final step = steps[i];
                    final name = _zhjwText(step['step_name']);
                    final dept = _zhjwText(step['department']);
                    final status = _zhjwText(step['status']);
                    final completed = step['completed'];
                    final handledAt = _zhjwText(step['handled_at']);
                    final note = _zhjwText(step['location_or_note']);
                    final tone = completed is bool
                        ? (completed
                              ? ThudoStatusTone.success
                              : ThudoStatusTone.warning)
                        : _zhjwStatusTone(status);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                [
                                  if (name.isNotEmpty) name,
                                  if (dept.isNotEmpty) dept,
                                ].join(' · '),
                                style: textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (handledAt.isNotEmpty || note.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    if (handledAt.isNotEmpty) '办理：$handledAt',
                                    if (note.isNotEmpty) note,
                                  ].join(' · '),
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (status.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          ThudoStatusPill(
                            label: status,
                            tone: tone,
                            compact: true,
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _ZhjwKeyValueWrap extends StatelessWidget {
  const _ZhjwKeyValueWrap({required this.fields});

  final List<(String, String)> fields;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Wrap(
      spacing: 14,
      runSpacing: 8,
      children: [
        for (final entry in fields)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: colors.muted.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text.rich(
              TextSpan(
                style: textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurface),
                children: [
                  TextSpan(
                    text: '${entry.$1}：',
                    style: TextStyle(color: colors.muted),
                  ),
                  TextSpan(
                    text: entry.$2,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ZhjwLoadingInline extends StatelessWidget {
  const _ZhjwLoadingInline({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return const ThudoListSkeleton(itemCount: 3, dense: true);
  }
}

class _ZhjwEmptyInline extends StatelessWidget {
  const _ZhjwEmptyInline({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.muted,
        ),
      ),
    );
  }
}

class _ZhjwErrorInline extends StatelessWidget {
  const _ZhjwErrorInline({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: colors.danger,
          ),
        ),
        const SizedBox(height: 8),
        _foruiButton(
          context,
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: onRetry,
          prefix: const Icon(Icons.refresh_rounded, size: 16),
          child: const Text('重试'),
        ),
      ],
    );
  }
}

String _zhjwText(Object? value) {
  if (value == null) return '';
  return value.toString().trim();
}

List<Map<String, dynamic>> _zhjwMapList(Object? raw) {
  if (raw is! List) return const [];
  return raw.whereType<Map<String, dynamic>>().toList(growable: false);
}

List<(String, String)> _zhjwKeyValueList(Object? raw) {
  if (raw is! List) return const [];
  final result = <(String, String)>[];
  for (final item in raw) {
    if (item is Map<String, dynamic>) {
      final label = _zhjwText(item['label']);
      final value = _zhjwText(item['value']);
      if (label.isNotEmpty && value.isNotEmpty) {
        result.add((label, value));
      }
    }
  }
  return result;
}

ThudoStatusTone _zhjwStatusTone(String status) {
  if (status.contains('通过') ||
      status.contains('完成') ||
      status.contains('已办') ||
      status.contains('正常') ||
      status.contains('在籍') ||
      status.contains('同意')) {
    return ThudoStatusTone.success;
  }
  if (status.contains('未通过') ||
      status.contains('驳回') ||
      status.contains('失败') ||
      status.contains('不通过') ||
      status.contains('拒绝')) {
    return ThudoStatusTone.danger;
  }
  if (status.contains('待') ||
      status.contains('审核') ||
      status.contains('评阅中') ||
      status.contains('办理中')) {
    return ThudoStatusTone.warning;
  }
  return ThudoStatusTone.neutral;
}

ThudoStatusTone _zhjwGradeTone(String grade) {
  final upper = grade.trim().toUpperCase();
  if (upper.startsWith('A') ||
      upper == 'P' ||
      upper == 'EX' ||
      upper.contains('优') ||
      upper.contains('通过')) {
    return ThudoStatusTone.success;
  }
  if (upper == 'F' || upper == 'W' || upper.contains('不及格')) {
    return ThudoStatusTone.danger;
  }
  return ThudoStatusTone.primary;
}
