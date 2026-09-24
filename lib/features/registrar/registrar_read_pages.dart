import 'package:flutter/material.dart';

import 'package:thyou/core/core.dart';
import 'package:thyou/data/registrar_repository.dart';
import 'package:thyou/features/services/widgets/service_action_views.dart';

/// The macOS action surface for a verified Registrar grade read.
///
/// [ServiceActionDialog] owns the loading, retry, empty-result, and error
/// states. This wrapper supplies the Registrar repository and the shared
/// identity-session recovery callback, so the page cannot turn a failed read
/// into a blank grade list.
class RegistrarGradesActionDialog extends StatelessWidget {
  const RegistrarGradesActionDialog({
    super.key,
    required this.repository,
    this.onSessionExpired,
    this.onError,
  });

  final RegistrarReadRepository repository;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onError;

  @override
  Widget build(BuildContext context) {
    return ServiceActionDialog<RegistrarGradeReport>(
      title: '成绩',
      width: 620,
      height: 460,
      load: repository.loadGrades,
      errorMessage: registrarErrorMessage,
      onError: onError,
      onSessionExpired: onSessionExpired,
      contentBuilder: (_, report) => RegistrarGradeReportView(report: report),
    );
  }
}

/// The real Registrar calendar read is exposed by Rust as
/// `CampusRuntime.loadOverview(date)`. This dialog renders the returned
/// `todaySchedule` records directly and keeps the source/freshness metadata
/// visible, so a cache or a proven empty day cannot be mistaken for a failed
/// request.
class RegistrarScheduleActionDialog extends StatelessWidget {
  const RegistrarScheduleActionDialog({
    super.key,
    required this.repository,
    this.date,
    this.onSessionExpired,
    this.onError,
  });

  final RegistrarReadRepository repository;
  final String? date;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onError;

  @override
  Widget build(BuildContext context) {
    return ServiceActionDialog<RegistrarScheduleReport>(
      title: '课表',
      width: 700,
      height: 520,
      load: () => repository.loadSchedule(date: date),
      errorMessage: registrarErrorMessage,
      onError: onError,
      onSessionExpired: onSessionExpired,
      contentBuilder: (_, report) =>
          RegistrarScheduleReportView(report: report),
    );
  }
}

/// The examination surface. Rust selects the account-bound academic stage
/// and source; Flutter only presents the normalized report.
class RegistrarExamsActionDialog extends StatelessWidget {
  const RegistrarExamsActionDialog({
    super.key,
    required this.repository,
    this.onSessionExpired,
    this.onError,
  });

  final RegistrarReadRepository repository;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onError;

  @override
  Widget build(BuildContext context) {
    return ServiceActionDialog<RegistrarExamReport>(
      title: '考试安排',
      width: 700,
      height: 500,
      load: repository.loadExams,
      errorMessage: registrarErrorMessage,
      onError: onError,
      onSessionExpired: onSessionExpired,
      contentBuilder: (_, report) => RegistrarExamReportView(report: report),
    );
  }
}

class RegistrarGradeReportView extends StatelessWidget {
  const RegistrarGradeReportView({super.key, required this.report});

  final RegistrarGradeReport report;

  @override
  Widget build(BuildContext context) {
    final provenance = _registrarProvenanceNotice(
      context,
      generatedAt: report.generatedAt,
      source: report.source,
      status: report.status,
      error: report.error,
    );
    if (report.courses.isEmpty) {
      final emptyMessage = report.source == null
          ? '教务页面已确认当前账户没有可显示的成绩'
          : '教务页面已确认当前没有成绩记录';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?provenance,
          Expanded(
            child: ServiceActionEmptyView(
              title: '当前没有成绩记录',
              message: emptyMessage,
            ),
          ),
        ],
      );
    }

    final graded = report.courses
        .where((course) => course.gradePoint != null)
        .toList(growable: false);
    final credits = report.courses.fold<double>(
      0,
      (sum, course) => sum + course.credit,
    );
    final gpa = graded.isEmpty
        ? null
        : graded
                  .map((course) => course.gradePoint!)
                  .reduce((left, right) => left + right) /
              graded.length;
    final stageLabel = _academicStageLabel(report.stage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?provenance,
        Row(
          children: [
            Icon(
              Icons.school_outlined,
              size: 18,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 7),
            Text(
              '$stageLabel成绩',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _RegistrarMetricStrip(
          items: [
            _RegistrarMetric(label: '课程数', value: '${report.courses.length}'),
            _RegistrarMetric(label: '学分', value: _formatNumber(credits)),
            _RegistrarMetric(
              label: '平均绩点',
              value: gpa == null ? '—' : gpa.toStringAsFixed(2),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: ListView.separated(
            itemCount: report.courses.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, index) {
              final grade = report.courses[index];
              final point = grade.gradePoint == null
                  ? ''
                  : ' · 绩点 ${grade.gradePoint!.toStringAsFixed(2)}';
              final color = _registrarGradeColor(context, grade.grade);
              return ThyouSurface(
                padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.13),
                        borderRadius: ThyouRadius.medium,
                      ),
                      child: SizedBox(
                        width: 56,
                        height: 54,
                        child: Center(
                          child: Icon(
                            Icons.workspace_premium_outlined,
                            color: color,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            grade.courseName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${grade.semester} · ${_formatNumber(grade.credit)} 学分$point',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _RegistrarPill(label: grade.grade, color: color),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class RegistrarScheduleReportView extends StatelessWidget {
  const RegistrarScheduleReportView({super.key, required this.report});

  final RegistrarScheduleReport report;

  @override
  Widget build(BuildContext context) {
    final overview = report.overview;
    final provenance = _registrarProvenanceNotice(
      context,
      generatedAt: overview?.generatedAt,
      source: report.source,
      status: report.status,
      error: report.error,
    );
    if (overview == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?provenance,
          const Expanded(child: Center(child: Text('课表暂时无法显示，请重试'))),
        ],
      );
    }
    final records = overview.todaySchedule;
    if (records.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?provenance,
          const Expanded(child: Center(child: Text('今天没有课程或校园安排'))),
        ],
      );
    }

    final semester = overview.semester?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?provenance,
        Text(
          '来源：${_scheduleSourceLabel(report.source)} · ${_scheduleStatusLabel(report.status)}'
          '${semester == null || semester.isEmpty ? '' : ' · 学期 $semester'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.separated(
            itemCount: records.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, index) {
              final record = records[index];
              final details = <String>[
                _scheduleTimeLabel(record),
                if (record.location case final value?
                    when value.trim().isNotEmpty)
                  value,
                if (record.kind.trim() != 'course')
                  _scheduleKindLabel(record.kind),
              ].join(' · ');
              final description = record.description?.trim();
              return ThyouSurface(
                padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 7),
                    Text(
                      description == null || description.isEmpty
                          ? details
                          : '$details\n$description',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class RegistrarExamReportView extends StatelessWidget {
  const RegistrarExamReportView({super.key, required this.report});

  final RegistrarExamReport report;

  @override
  Widget build(BuildContext context) {
    if (report.exams.isEmpty) {
      final provenance = _registrarProvenanceNotice(
        context,
        generatedAt: report.generatedAt,
        source: report.source,
        status: report.status,
        error: report.error,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?provenance,
          Expanded(
            child: ServiceActionEmptyView(
              title: report.stage == 'graduate'
                  ? '当前学期教学日历未列出考试安排'
                  : '当前没有本科考试安排',
              message: report.stage == 'graduate'
                  ? '已读取研究生教学日历；仅展示学校明确标为考试的记录'
                  : '教务页面已确认当前没有本科考试安排',
            ),
          ),
        ],
      );
    }

    final provenance = _registrarProvenanceNotice(
      context,
      generatedAt: report.generatedAt,
      source: report.source,
      status: report.status,
      error: report.error,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?provenance,
        Expanded(
          child: ListView.separated(
            itemCount: report.exams.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, index) {
              final exam = report.exams[index];
              final date =
                  '${exam.examMonth.toString().padLeft(2, '0')}.${exam.examDay.toString().padLeft(2, '0')}';
              final details = <String>[
                exam.examWeekday,
                exam.examSession,
                exam.location.trim().isEmpty ? '地点未提供' : exam.location,
                if (exam.instructor case final value?
                    when value.trim().isNotEmpty)
                  '教师 $value',
                if (exam.headcount case final value?) '人数 $value',
              ].join(' · ');
              final rawSchedule = exam.scheduleRaw.trim();
              final scheduleTail = rawSchedule.startsWith(date)
                  ? rawSchedule.substring(date.length).trim()
                  : rawSchedule;
              return ThyouSurface(
                padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: ThyouRadius.medium,
                      ),
                      child: SizedBox(
                        width: 60,
                        height: 58,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              date,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            exam.courseName,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            scheduleTail.isEmpty
                                ? details
                                : '$details\n$scheduleTail',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    if (exam.courseCode.isNotEmpty ||
                        exam.courseSequence.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        [
                          exam.courseCode,
                          exam.courseSequence,
                        ].where((value) => value.isNotEmpty).join('-'),
                        style: Theme.of(context).textTheme.labelMedium,
                        textAlign: TextAlign.end,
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
  }
}

class _RegistrarMetric {
  const _RegistrarMetric({required this.label, required this.value});

  final String label;
  final String value;
}

class _RegistrarMetricStrip extends StatelessWidget {
  const _RegistrarMetricStrip({required this.items});

  final List<_RegistrarMetric> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0) const SizedBox(width: 9),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: ThyouRadius.medium,
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      items[index].label,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      items[index].value,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RegistrarPill extends StatelessWidget {
  const _RegistrarPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: ThyouRadius.pillRadius,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

Color _registrarGradeColor(BuildContext context, String grade) {
  final scheme = Theme.of(context).colorScheme;
  final normalized = grade.trim().toUpperCase();
  if (normalized == 'F' || normalized == 'D' || normalized == 'W') {
    return scheme.error;
  }
  if (normalized == 'A+' || normalized == 'A') return scheme.primary;
  if (normalized == 'P' || normalized == 'EX') {
    return ThyouThemeExtension.of(context).success;
  }
  return scheme.tertiary;
}

/// Renders a route that has been audited but deliberately remains unavailable.
/// It contains no login action: the missing capability is a route contract
/// issue, so asking the user to log in would misclassify it as a session error.
class RegistrarUnsupportedPage extends StatelessWidget {
  const RegistrarUnsupportedPage({
    super.key,
    required this.capability,
    this.onBack,
  });

  final RegistrarCapability capability;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(capability.title),
        leading: onBack == null
            ? null
            : IconButton(
                tooltip: '返回',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back),
              ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 48,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  '此功能暂未开放',
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  capability.unavailableReason,
                  style: theme.textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatNumber(double value) {
  return value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();
}

Widget? _registrarProvenanceNotice(
  BuildContext context, {
  required String? generatedAt,
  required String? source,
  required String? status,
  String? error,
}) {
  if (source == null || status == null) {
    return null;
  }
  final stale = status == 'stale';
  final label = source == 'live'
      ? '实时服务 · 已验证'
      : stale
      ? '实时读取失败，当前显示已验证缓存'
      : '当前显示缓存数据';
  final generated = generatedAt == null ? '' : '\n生成时间：$generatedAt';
  final normalizedError = error?.trim();
  final detail = normalizedError == null || normalizedError.isEmpty
      ? ''
      : '\n$normalizedError';
  final scheme = Theme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: ThyouRadius.medium,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Text(
          '$label$generated$detail',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ),
  );
}

String _scheduleSourceLabel(String source) {
  return switch (source.trim()) {
    'live' => '实时服务',
    'cache' => '缓存',
    _ => '未确认',
  };
}

String _scheduleStatusLabel(String status) {
  return switch (status.trim()) {
    'ready' => '已验证',
    'stale' => '已过期缓存',
    _ => '未确认',
  };
}

String _academicStageLabel(String stage) {
  return switch (stage.trim()) {
    'graduate' => '研究生',
    'undergraduate' => '本科生',
    _ => '学段未确认',
  };
}

String _scheduleKindLabel(String kind) {
  return switch (kind.trim()) {
    'exam' => '考试',
    'event' => '活动',
    'deadline' => '截止提醒',
    'reminder' => '提醒',
    _ => '校园安排',
  };
}

String _scheduleTimeLabel(RegistrarSchedule record) {
  final start = DateTime.tryParse(record.startsAt)?.toLocal();
  if (start == null) {
    return record.startsAt;
  }
  if (record.allDay) {
    return '${start.year.toString().padLeft(4, '0')}-'
        '${start.month.toString().padLeft(2, '0')}-'
        '${start.day.toString().padLeft(2, '0')} · 全天';
  }
  final startText = _clockLabel(start);
  final end = record.endsAt == null
      ? null
      : DateTime.tryParse(record.endsAt!)?.toLocal();
  return end == null ? startText : '$startText–${_clockLabel(end)}';
}

String _clockLabel(DateTime value) {
  return '${value.hour.toString().padLeft(2, '0')}'
      ':${value.minute.toString().padLeft(2, '0')}';
}
