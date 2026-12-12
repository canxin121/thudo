import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/assessment.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/physical_exam.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/program.dart' hide ReadResult, ThuKitClient;

import '../../core/widgets/thudo_surface.dart';
import '../../state/thukit_academic_extra_controller.dart';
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

class CourseScoreLookupPage extends StatelessWidget {
  const CourseScoreLookupPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _AcademicStandaloneScaffold(
      title: '单科成绩速查',
      child: _CourseScoreTab(),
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
    final colors = ThudoColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(title),
        actions: showRefresh
            ? [
                IconButton(
                  tooltip: '刷新',
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ]
            : null,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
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

class _AcademicExtraPageState extends ConsumerState<AcademicExtraPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      initialIndex: widget.initialTabIndex.clamp(0, 3).toInt(),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('学业拓展'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          dividerColor: Colors.transparent,
          labelPadding: const EdgeInsets.symmetric(horizontal: 16),
          tabs: const [
            Tab(text: '培养方案'),
            Tab(text: '体测成绩'),
            Tab(text: '课程评教'),
            Tab(text: '课程成绩'),
          ],
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: TabBarView(
              controller: _tabController,
              children: const [
                _ProgramCompletionTab(),
                _PhysicalExamTab(),
                _AssessmentTab(),
                _CourseScoreTab(),
              ],
            ),
          ),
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
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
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
                  _IconBadge(
                    icon: Icons.fitness_center_outlined,
                    backgroundColor: colors.primarySoft,
                    foregroundColor: colors.primary,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('体测总分', style: textTheme.bodySmall),
                        const SizedBox(height: 2),
                        Text(
                          report.total?.isNotEmpty == true ? report.total! : '—',
                          style: textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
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
              Wrap(
                spacing: 10,
                runSpacing: 10,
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
                ...report.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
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
                            item.score?.isNotEmpty == true
                                ? '${item.score} 分'
                                : '—',
                            textAlign: TextAlign.right,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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

class _AssessmentListView extends ConsumerWidget {
  const _AssessmentListView({required this.list});

  final AssessmentList list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
            ],
          ),
        ),
        const SizedBox(height: 14),
        ...list.items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ThudoSurface(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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
                  FilledButton.tonal(
                    onPressed: () => _openAssessmentDialog(context, ref, item),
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
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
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
                  OutlinedButton(onPressed: _loadForm, child: const Text('重试')),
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
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        if (!_loading && _loadError == null && _form != null)
          FilledButton(
            onPressed: _submitting ? null : _submit,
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
    final colors = ThudoColors.of(context);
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
            _StatusPill(
              label: person.assistant ? '助教' : '授课教师',
              backgroundColor: colors.surfaceSubtle,
              foregroundColor: colors.muted,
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

// ---------------------------------------------------------------------------
// Tab 4: 课程成绩
// ---------------------------------------------------------------------------

class _CourseScoreTab extends ConsumerStatefulWidget {
  const _CourseScoreTab();

  @override
  ConsumerState<_CourseScoreTab> createState() => _CourseScoreTabState();
}

class _CourseScoreTabState extends ConsumerState<_CourseScoreTab> {
  final TextEditingController _courseIdController = TextEditingController();

  @override
  void dispose() {
    _courseIdController.dispose();
    super.dispose();
  }

  void _submitLookup() {
    ref.read(thosCourseScoreProvider.notifier).lookup(_courseIdController.text);
  }

  @override
  Widget build(BuildContext context) {
    final asyncScore = ref.watch(thosCourseScoreProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(thosCourseScoreProvider.notifier).refresh();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        children: [
          ThudoSurface(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '按课程号查询单科成绩',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _courseIdController,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _submitLookup(),
                        decoration: const InputDecoration(
                          hintText: '输入课程号，例如 10421055',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: _submitLookup,
                      child: const Text('查询'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          asyncScore.when(
            loading: () => const _LoadingCard(label: '正在查询课程成绩…'),
            error: (error, _) => _ErrorCard(
              message: academicExtraErrorMessage(error),
              onRetry: _submitLookup,
            ),
            data: (score) {
              if (score == null) {
                return const _EmptyCard(
                  icon: Icons.search_rounded,
                  title: '输入课程号开始查询',
                  subtitle: '实时查询该课程的成绩与学分信息。',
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
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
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
          const CircularProgressIndicator(),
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
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('重试'),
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
