import 'dart:async';
import 'dart:math' as math;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:thudo/core/core.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';

/// The macOS action surface for a verified Registrar grade read.
///
/// [ServiceActionDialog] owns the loading, retry, empty-result, and error
/// states. This wrapper supplies the Registrar repository and the shared
/// identity-session recovery callback, so the page cannot turn a failed read
/// into a blank grade list.
class RegistrarGradesActionDialog extends StatefulWidget {
  const RegistrarGradesActionDialog({
    super.key,
    required this.repository,
    this.onSessionExpired,
    this.onError,
    this.availableSemesters,
    this.initialSemester,
    this.onSemesterChanged,
  });

  final RegistrarReadRepository repository;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onError;
  final List<String>? availableSemesters;
  final String? initialSemester;
  final ValueChanged<String>? onSemesterChanged;

  @override
  State<RegistrarGradesActionDialog> createState() =>
      _RegistrarGradesActionDialogState();
}

ProviderContainer? _maybeRegistrarProviderContainer(BuildContext context) {
  try {
    return ProviderScope.containerOf(context, listen: false);
  } on Object {
    return null;
  }
}

class _RegistrarGradesActionDialogState
    extends State<RegistrarGradesActionDialog> {
  late String _selectedSemester;
  int _reloadEpoch = 0;

  @override
  void initState() {
    super.initState();
    final explicitInitial = widget.initialSemester?.trim();
    if (explicitInitial != null && explicitInitial.isNotEmpty) {
      _selectedSemester = explicitInitial;
    } else {
      final persisted = _maybeRegistrarProviderContainer(
        context,
      )?.read(appSettingsProvider).selectedSemester;
      _selectedSemester = persisted != null && persisted.trim().isNotEmpty
          ? persisted.trim()
          : _registrarAutoSemester;
    }
  }

  @override
  void didUpdateWidget(covariant RegistrarGradesActionDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextInitial = widget.initialSemester?.trim();
    if (nextInitial != null &&
        nextInitial.isNotEmpty &&
        nextInitial != oldWidget.initialSemester?.trim()) {
      _selectedSemester = nextInitial;
    }
  }

  Future<void> _handleSemesterChanged(String semester) async {
    final container = _maybeRegistrarProviderContainer(context);
    if (container != null) {
      await syncSemesterToRuntimeWithContainer(container, semester);
      await container
          .read(appSettingsProvider.notifier)
          .setSelectedSemester(semester);
    }
    if (!mounted) return;
    setState(() {
      _selectedSemester = semester;
      _reloadEpoch++;
    });
    widget.onSemesterChanged?.call(semester);
  }

  @override
  Widget build(BuildContext context) {
    return ServiceActionDialog<RegistrarGradeReport>(
      key: ValueKey<String>('registrar-grades-$_selectedSemester-$_reloadEpoch'),
      title: '成绩',
      width: 620,
      height: 460,
      load: _reloadEpoch == 0
          ? widget.repository.loadGrades
          : widget.repository.refreshGrades,
      peekCached: _reloadEpoch == 0 ? widget.repository.peekCachedGrades : null,
      refresh: widget.repository.refreshGrades,
      errorMessage: registrarErrorMessage,
      onError: widget.onError,
      onSessionExpired: widget.onSessionExpired,
      contentBuilder: (_, report) => RegistrarGradeReportView(
        report: report,
        availableSemesters: widget.availableSemesters,
        initialSemester: _selectedSemester,
        onSemesterChanged: (semester) =>
            unawaited(_handleSemesterChanged(semester)),
      ),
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
class RegistrarExamsActionDialog extends StatefulWidget {
  const RegistrarExamsActionDialog({
    super.key,
    required this.repository,
    this.onSessionExpired,
    this.onError,
    this.availableSemesters,
    this.initialSemester,
    this.onSemesterChanged,
  });

  final RegistrarReadRepository repository;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onError;
  final List<String>? availableSemesters;
  final String? initialSemester;
  final ValueChanged<String>? onSemesterChanged;

  @override
  State<RegistrarExamsActionDialog> createState() =>
      _RegistrarExamsActionDialogState();
}

class _RegistrarExamsActionDialogState
    extends State<RegistrarExamsActionDialog> {
  late String _selectedSemester;
  int _reloadEpoch = 0;

  @override
  void initState() {
    super.initState();
    final explicitInitial = widget.initialSemester?.trim();
    if (explicitInitial != null && explicitInitial.isNotEmpty) {
      _selectedSemester = explicitInitial;
    } else {
      final persisted = _maybeRegistrarProviderContainer(
        context,
      )?.read(appSettingsProvider).selectedSemester;
      _selectedSemester = persisted != null && persisted.trim().isNotEmpty
          ? persisted.trim()
          : _registrarAutoSemester;
    }
  }

  @override
  void didUpdateWidget(covariant RegistrarExamsActionDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextInitial = widget.initialSemester?.trim();
    if (nextInitial != null &&
        nextInitial.isNotEmpty &&
        nextInitial != oldWidget.initialSemester?.trim()) {
      _selectedSemester = nextInitial;
    }
  }

  Future<void> _handleSemesterChanged(String semester) async {
    final container = _maybeRegistrarProviderContainer(context);
    if (container != null) {
      await syncSemesterToRuntimeWithContainer(container, semester);
      await container
          .read(appSettingsProvider.notifier)
          .setSelectedSemester(semester);
    }
    if (!mounted) return;
    setState(() {
      _selectedSemester = semester;
      _reloadEpoch++;
    });
    widget.onSemesterChanged?.call(semester);
  }

  @override
  Widget build(BuildContext context) {
    return ServiceActionDialog<RegistrarExamReport>(
      key: ValueKey<String>('registrar-exams-$_selectedSemester-$_reloadEpoch'),
      title: '考试安排',
      width: 700,
      height: 500,
      load: _reloadEpoch == 0
          ? widget.repository.loadExams
          : widget.repository.refreshExams,
      peekCached: _reloadEpoch == 0 ? widget.repository.peekCachedExams : null,
      refresh: widget.repository.refreshExams,
      errorMessage: registrarErrorMessage,
      onError: widget.onError,
      onSessionExpired: widget.onSessionExpired,
      contentBuilder: (_, report) => RegistrarExamReportView(
        report: report,
        availableSemesters: widget.availableSemesters,
        initialSemester: _selectedSemester,
        onSemesterChanged: (semester) =>
            unawaited(_handleSemesterChanged(semester)),
      ),
    );
  }
}

class RegistrarGradeReportView extends StatefulWidget {
  const RegistrarGradeReportView({
    super.key,
    required this.report,
    this.availableSemesters,
    this.initialSemester,
    this.onSemesterChanged,
  });

  final RegistrarGradeReport report;
  final List<String>? availableSemesters;
  final String? initialSemester;
  final ValueChanged<String>? onSemesterChanged;

  @override
  State<RegistrarGradeReportView> createState() =>
      _RegistrarGradeReportViewState();
}

class _RegistrarGradeReportViewState extends State<RegistrarGradeReportView> {
  late String _selectedSemester;

  @override
  void initState() {
    super.initState();
    _selectedSemester = widget.initialSemester?.trim().isNotEmpty == true
        ? widget.initialSemester!.trim()
        : _registrarAutoSemester;
  }

  @override
  void didUpdateWidget(covariant RegistrarGradeReportView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextInitial = widget.initialSemester?.trim();
    if (nextInitial != null &&
        nextInitial.isNotEmpty &&
        nextInitial != oldWidget.initialSemester?.trim()) {
      _selectedSemester = nextInitial;
    }
  }

  List<String> _semesterOptions() {
    final options = <String>[_registrarAutoSemester];
    final provided = widget.availableSemesters;
    if (provided != null && provided.isNotEmpty) {
      for (final item in provided) {
        final trimmed = item.trim();
        if (trimmed.isNotEmpty && !options.contains(trimmed)) {
          options.add(trimmed);
        }
      }
      return options;
    }
    final fromCourses =
        widget.report.courses
            .map((course) => course.semester.trim())
            .where((sem) => sem.isNotEmpty)
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    if (fromCourses.isNotEmpty) {
      options.addAll(fromCourses);
      return options;
    }
    options.addAll(_recentRegistrarSemesters(DateTime.now()));
    return options;
  }

  Future<void> _pickSemester() async {
    final picked = await _showRegistrarSemesterDialog(
      context,
      options: _semesterOptions(),
      selected: _selectedSemester,
      dialogKey: const ValueKey('registrar-grades-semester-dialog'),
      optionKeyPrefix: 'registrar-grades-semester-option-',
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedSemester = picked);
    widget.onSemesterChanged?.call(picked);
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final provenance = _registrarProvenanceNotice(
      context,
      generatedAt: report.generatedAt,
      source: report.source,
      status: report.status,
      error: report.error,
    );
    const gradeShortcuts = <_RegistrarQuickAction>[
      _RegistrarQuickAction(
        keyName: 'registrar-shortcut-chinese-transcript',
        label: '中文成绩单',
        url: CampusWebViewRegistry.chineseTranscriptUrl,
        icon: Icons.description_outlined,
      ),
      _RegistrarQuickAction(
        keyName: 'registrar-shortcut-english-transcript',
        label: '英文成绩单',
        url: CampusWebViewRegistry.englishTranscriptUrl,
        icon: Icons.translate_outlined,
      ),
      _RegistrarQuickAction(
        keyName: 'registrar-shortcut-enrollment-certificate',
        label: '在读证明',
        url: CampusWebViewRegistry.enrollmentCertificateUrl,
        icon: Icons.verified_user_outlined,
      ),
    ];
    final stageLabel = _academicStageLabel(report.stage);
    final switcherButton = _foruiButton(
        context,
      key: const ValueKey('registrar-grades-semester-switcher'),
      variant: FButtonVariant.outline,
      size: FButtonSizeVariant.sm,
      onPress: _pickSemester,
      prefix: const Icon(Icons.calendar_month_outlined, size: 16),
      child: Text(
        _selectedSemester == _registrarAutoSemester
            ? '切换学期'
            : _registrarSemesterLabel(_selectedSemester),
      ),
    );

    if (report.courses.isEmpty) {
      final emptyMessage = report.source == null ? '暂无成绩' : '暂无成绩';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?provenance,
          Row(
            children: [
              Expanded(
                child: const _RegistrarQuickActionsBar(actions: gradeShortcuts),
              ),
              const SizedBox(width: 8),
              switcherButton,
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ServiceActionEmptyView(
              title: '当前没有成绩记录',
              message: emptyMessage,
            ),
          ),
        ],
      );
    }

    final visibleCourses = _selectedSemester == _registrarAutoSemester
        ? report.courses
        : report.courses
              .where((course) => course.semester.trim() == _selectedSemester)
              .toList(growable: false);

    final credits = visibleCourses.fold<double>(
      0,
      (sum, course) => sum + course.credit,
    );
    double gpaCredits = 0;
    double gpaWeighted = 0;
    for (final course in visibleCourses) {
      if (course.gradePoint != null && course.credit > 0) {
        gpaCredits += course.credit;
        gpaWeighted += course.gradePoint! * course.credit;
      }
    }
    final gpa = gpaCredits > 0 ? gpaWeighted / gpaCredits : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?provenance,
        const _RegistrarQuickActionsBar(actions: gradeShortcuts),
        const SizedBox(height: 12),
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
            const Spacer(),
            switcherButton,
          ],
        ),
        const SizedBox(height: 12),
        _RegistrarGpaDashboard(
          courses: visibleCourses,
          credits: credits,
          gpa: gpa,
        ),
        const SizedBox(height: 14),
        Expanded(
          child: visibleCourses.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '所选学期（${_registrarSemesterLabel(_selectedSemester)}）暂无成绩记录',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      _foruiButton(
                        context,
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                        onPress: () {
                          setState(
                            () => _selectedSemester = _registrarAutoSemester,
                          );
                          widget.onSemesterChanged?.call(
                            _registrarAutoSemester,
                          );
                        },
                        child: const Text('查看全部学期'),
                      ),
                    ],
                  ),
                )
              : SingleChildScrollView(
                  child: ThudoCardGrid(
                    minCardWidth: 260,
                    maxColumns: 2,
                    gap: 10,
                    equalHeights: true,
                    children: [
                      for (final grade in visibleCourses)
                        _RegistrarGradeCard(grade: grade),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class RegistrarScheduleReportView extends StatefulWidget {
  const RegistrarScheduleReportView({super.key, required this.report});

  final RegistrarScheduleReport report;

  @override
  State<RegistrarScheduleReportView> createState() =>
      _RegistrarScheduleReportViewState();
}

class _RegistrarScheduleReportViewState
    extends State<RegistrarScheduleReportView> {
  int _dayOffset = 0;

  DateTime _anchorDate() {
    final overview = widget.report.overview;
    if (overview != null && overview.todaySchedule.isNotEmpty) {
      final parsed = DateTime.tryParse(overview.todaySchedule.first.startsAt);
      if (parsed != null) {
        return DateTime(parsed.year, parsed.month, parsed.day);
      }
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  String _formatDateLabel(DateTime date) {
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    final wd = weekdays[(date.weekday - 1).clamp(0, 6)];
    return '${date.year}-$mm-$dd 周$wd';
  }

  String _periodTag(RegistrarSchedule record) {
    if (record.allDay) return '全天';
    final start = DateTime.tryParse(record.startsAt);
    if (start == null) return '课程';
    final minutes = start.hour * 60 + start.minute;
    if (minutes < 10 * 60) return '第1-2节';
    if (minutes < 12 * 60 + 30) return '第3-5节';
    if (minutes < 15 * 60 + 30) return '第6-7节';
    if (minutes < 18 * 60) return '第8-9节';
    return '第10-12节';
  }

  Color _periodAccent(BuildContext context, RegistrarSchedule record) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    if (record.kind.trim() != 'course') return tokens.info;
    final start = DateTime.tryParse(record.startsAt);
    if (start == null) return scheme.primary;
    if (start.hour < 12) return scheme.primary;
    if (start.hour < 18) return tokens.success;
    return tokens.warning;
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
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

    final anchor = _anchorDate();
    final selectedDate = anchor.add(Duration(days: _dayOffset));
    final allRecords = overview.todaySchedule;
    final records = _dayOffset == 0
        ? allRecords
        : allRecords
              .where((item) {
                final dt = DateTime.tryParse(item.startsAt);
                if (dt == null) return false;
                return dt.year == selectedDate.year &&
                    dt.month == selectedDate.month &&
                    dt.day == selectedDate.day;
              })
              .toList(growable: false);

    final semester = overview.semester?.trim();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?provenance,
        Row(
          children: [
            _foruiButton(
              context,
              key: const ValueKey('registrar-schedule-prev-day'),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: () => setState(() => _dayOffset--),
              prefix: const Icon(Icons.chevron_left_rounded, size: 16),
              child: const Text('前一天'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Center(
                child: Text(
                  _dayOffset == 0
                      ? '今天 · ${_formatDateLabel(selectedDate)}'
                      : _formatDateLabel(selectedDate),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (_dayOffset != 0) ...[
              _foruiButton(
                context,
                key: const ValueKey('registrar-schedule-today'),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: () => setState(() => _dayOffset = 0),
                child: const Text('今天'),
              ),
              const SizedBox(width: 6),
            ],
            _foruiButton(
              context,
              key: const ValueKey('registrar-schedule-next-day'),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: () => setState(() => _dayOffset++),
              child: const Text('后一天'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '来源：${_scheduleSourceLabel(report.source)} · ${_scheduleStatusLabel(report.status)}'
          '${semester == null || semester.isEmpty ? '' : ' · 学期 $semester'}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Expanded(
          child: records.isEmpty
              ? Center(
                  child: Text(
                    _dayOffset == 0
                        ? '今天没有课程或校园安排'
                        : '${_formatDateLabel(selectedDate)} 暂无课程或校园安排',
                  ),
                )
              : ListView.separated(
                  itemCount: records.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, index) {
                    final record = records[index];
                    final accent = _periodAccent(context, record);
                    final periodTag = _periodTag(record);
                    final timeText = _scheduleTimeLabel(record);
                    final details = <String>[
                      if (record.location case final value?
                          when value.trim().isNotEmpty)
                        value,
                      if (record.kind.trim() != 'course')
                        _scheduleKindLabel(record.kind),
                    ].join(' · ');
                    final description = record.description?.trim();
                    return ThudoSurface(
                      padding: EdgeInsets.zero,
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              width: 86,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                borderRadius: const BorderRadius.only(
                                  topLeft: Radius.circular(14),
                                  bottomLeft: Radius.circular(14),
                                ),
                                border: Border(
                                  left: BorderSide(color: accent, width: 4),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    periodTag,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: accent,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    timeText,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  12,
                                  14,
                                  12,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      record.title,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    if (details.isNotEmpty ||
                                        (description != null &&
                                            description.isNotEmpty)) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        [
                                          if (details.isNotEmpty) details,
                                          if (description != null &&
                                              description.isNotEmpty)
                                            description,
                                        ].join('\n'),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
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
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class RegistrarExamReportView extends StatefulWidget {
  const RegistrarExamReportView({
    super.key,
    required this.report,
    this.availableSemesters,
    this.initialSemester,
    this.onSemesterChanged,
  });

  final RegistrarExamReport report;
  final List<String>? availableSemesters;
  final String? initialSemester;
  final ValueChanged<String>? onSemesterChanged;

  static const _examShortcuts = <_RegistrarQuickAction>[
    _RegistrarQuickAction(
      keyName: 'registrar-shortcut-exam-deferment',
      label: '缓考申请',
      url: CampusWebViewRegistry.examDefermentUrl,
      icon: Icons.event_busy_outlined,
    ),
    _RegistrarQuickAction(
      keyName: 'registrar-shortcut-cet-ticket',
      label: '四六级准考证',
      url: CampusWebViewRegistry.cetAdmissionTicketUrl,
      icon: Icons.badge_outlined,
    ),
  ];

  @override
  State<RegistrarExamReportView> createState() =>
      _RegistrarExamReportViewState();
}

class _RegistrarExamReportViewState extends State<RegistrarExamReportView> {
  late String _selectedSemester;

  @override
  void initState() {
    super.initState();
    _selectedSemester = widget.initialSemester?.trim().isNotEmpty == true
        ? widget.initialSemester!.trim()
        : _registrarAutoSemester;
  }

  @override
  void didUpdateWidget(covariant RegistrarExamReportView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextInitial = widget.initialSemester?.trim();
    if (nextInitial != null &&
        nextInitial.isNotEmpty &&
        nextInitial != oldWidget.initialSemester?.trim()) {
      _selectedSemester = nextInitial;
    }
  }

  List<String> _semesterOptions() {
    final options = <String>[_registrarAutoSemester];
    final provided = widget.availableSemesters;
    if (provided != null && provided.isNotEmpty) {
      for (final item in provided) {
        final trimmed = item.trim();
        if (trimmed.isNotEmpty && !options.contains(trimmed)) {
          options.add(trimmed);
        }
      }
      return options;
    }
    options.addAll(_recentRegistrarSemesters(DateTime.now()));
    return options;
  }

  Future<void> _pickSemester() async {
    final picked = await _showRegistrarSemesterDialog(
      context,
      options: _semesterOptions(),
      selected: _selectedSemester,
      dialogKey: const ValueKey('registrar-exams-semester-dialog'),
      optionKeyPrefix: 'registrar-exams-semester-option-',
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedSemester = picked);
    widget.onSemesterChanged?.call(picked);
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final provenance = _registrarProvenanceNotice(
      context,
      generatedAt: report.generatedAt,
      source: report.source,
      status: report.status,
      error: report.error,
    );
    final switcherButton = _foruiButton(
        context,
      key: const ValueKey('registrar-exams-semester-switcher'),
      variant: FButtonVariant.outline,
      size: FButtonSizeVariant.sm,
      onPress: _pickSemester,
      prefix: const Icon(Icons.calendar_month_outlined, size: 16),
      child: Text(
        _selectedSemester == _registrarAutoSemester
            ? '切换学期'
            : _registrarSemesterLabel(_selectedSemester),
      ),
    );
    final headerRow = Row(
      children: [
        const Expanded(
          child: _RegistrarQuickActionsBar(
            actions: RegistrarExamReportView._examShortcuts,
          ),
        ),
        const SizedBox(width: 8),
        switcherButton,
      ],
    );

    if (report.exams.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?provenance,
          headerRow,
          const SizedBox(height: 12),
          Expanded(
            child: ServiceActionEmptyView(
              title: report.stage == 'graduate'
                  ? '当前学期教学日历未列出考试安排'
                  : '当前没有本科考试安排',
              message: report.stage == 'graduate'
                  ? '考试安排以学校通知为准'
                  : '考试安排以学校通知为准',
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?provenance,
        headerRow,
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            itemCount: report.exams.length,
            separatorBuilder: (_, _) => const ThudoDivider(),
            itemBuilder: (_, index) =>
                RegistrarExamCard(exam: report.exams[index]),
          ),
        ),
      ],
    );
  }
}

class _RegistrarQuickAction {
  const _RegistrarQuickAction({
    required this.keyName,
    required this.label,
    required this.url,
    required this.icon,
  });

  final String keyName;
  final String label;
  final String url;
  final IconData icon;
}

class _RegistrarQuickActionsBar extends StatelessWidget {
  const _RegistrarQuickActionsBar({required this.actions});

  final List<_RegistrarQuickAction> actions;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _foruiButton(
              context,
              key: ValueKey<String>(actions[i].keyName),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: () => openAuthenticatedWebView(
                context,
                title: actions[i].label,
                url: actions[i].url,
                subtitle: '教务服务 · 免登录直达',
              ),
              prefix: Icon(actions[i].icon, size: 16),
              child: Text(actions[i].label),
            ),
          ],
        ],
      ),
    );
  }
}

/// Reusable exam item card shared between the standalone dialog view and the
/// consolidated Registrar workspace page. Styled as a skeuomorphic tear-off
/// calendar leaf with a countdown badge.
class RegistrarExamCard extends StatelessWidget {
  const RegistrarExamCard({super.key, required this.exam});

  final RegistrarExam exam;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final monthStr = exam.examMonth.toString().padLeft(2, '0');
    final dayStr = exam.examDay.toString().padLeft(2, '0');
    final date = '$monthStr.$dayStr';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var examDate = DateTime(now.year, exam.examMonth.clamp(1, 12), exam.examDay.clamp(1, 31));
    if (examDate.isBefore(today.subtract(const Duration(days: 150)))) {
      examDate = DateTime(now.year + 1, exam.examMonth.clamp(1, 12), exam.examDay.clamp(1, 31));
    }
    final daysDiff = examDate.difference(today).inDays;
    final (countdownLabel, countdownColor) = daysDiff < 0
        ? ('已结束', scheme.onSurfaceVariant)
        : daysDiff == 0
        ? ('今天考试', tokens.danger)
        : daysDiff <= 3
        ? ('倒计时 $daysDiff 天', tokens.danger)
        : daysDiff <= 10
        ? ('倒计时 $daysDiff 天', tokens.warning)
        : ('还有 $daysDiff 天', scheme.primary);

    final details = <String>[
      exam.examWeekday,
      exam.examSession,
      exam.location.trim().isEmpty ? '地点未提供' : exam.location,
      if (exam.instructor case final value? when value.trim().isNotEmpty)
        '教师 $value',
      if (exam.headcount case final value?) '人数 $value',
    ].join(' · ');
    final rawSchedule = exam.scheduleRaw.trim();
    final scheduleTail = rawSchedule.startsWith(date)
        ? rawSchedule.substring(date.length).trim()
        : rawSchedule;

    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Skeuomorphic tear-off calendar leaf
          Container(
            width: 62,
            decoration: BoxDecoration(
              color: isDark
                  ? scheme.surfaceContainerHigh
                  : scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: countdownColor.withValues(alpha: 0.35),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    color: countdownColor,
                    child: Text(
                      '${exam.examMonth}月',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 10,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 5, 4, 6),
                    child: Column(
                      children: [
                        Text(
                          dayStr,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          date,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ],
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        exam.courseName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: countdownColor.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: countdownColor.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Text(
                        countdownLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: countdownColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  scheduleTail.isEmpty ? details : '$details\n$scheduleTail',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (exam.courseCode.isNotEmpty ||
                    exam.courseSequence.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    [
                      exam.courseCode,
                      exam.courseSequence,
                    ].where((value) => value.isNotEmpty).join('-'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RegistrarGpaDashboard extends StatelessWidget {
  const _RegistrarGpaDashboard({
    required this.courses,
    required this.credits,
    required this.gpa,
  });

  final List<RegistrarGrade> courses;
  final double credits;
  final double? gpa;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);

    var tierA = 0;
    var tierB = 0;
    var tierPass = 0;
    var tierOther = 0;
    for (final c in courses) {
      final g = c.grade.trim().toUpperCase();
      if (g.startsWith('A')) {
        tierA++;
      } else if (g.startsWith('B')) {
        tierB++;
      } else if (g == 'P' || g == 'EX') {
        tierPass++;
      } else {
        tierOther++;
      }
    }
    final total = courses.length;

    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 82,
                height: 62,
                child: CustomPaint(
                  painter: _RegistrarGpaArcPainter(
                    progress: gpa == null ? 0.0 : (gpa! / 4.0).clamp(0.0, 1.0),
                    accent: scheme.primary,
                    secondary: tokens.success,
                    trackColor: scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                  child: Align(
                    alignment: const Alignment(0, 0.72),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          gpa == null ? '—' : gpa!.toStringAsFixed(2),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                            height: 1.0,
                          ),
                        ),
                        Text(
                          'GPA',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontSize: 9.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _RegistrarMetricStrip(
                  items: [
                    _RegistrarMetric(label: '课程数', value: '${courses.length}'),
                    _RegistrarMetric(
                      label: '学分',
                      value: _formatNumber(credits),
                    ),
                    _RegistrarMetric(
                      label: '平均绩点',
                      value: gpa == null ? '—' : gpa!.toStringAsFixed(2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (total > 0) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 7,
                child: Row(
                  children: [
                    if (tierA > 0)
                      Expanded(
                        flex: tierA,
                        child: ColoredBox(color: scheme.primary),
                      ),
                    if (tierB > 0)
                      Expanded(
                        flex: tierB,
                        child: ColoredBox(color: tokens.info),
                      ),
                    if (tierPass > 0)
                      Expanded(
                        flex: tierPass,
                        child: ColoredBox(color: tokens.success),
                      ),
                    if (tierOther > 0)
                      Expanded(
                        flex: tierOther,
                        child: ColoredBox(color: tokens.warning),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                if (tierA > 0)
                  _GradeLegendDot(
                    label: 'A档 $tierA',
                    color: scheme.primary,
                  ),
                if (tierB > 0)
                  _GradeLegendDot(
                    label: 'B档 $tierB',
                    color: tokens.info,
                  ),
                if (tierPass > 0)
                  _GradeLegendDot(
                    label: 'P/EX $tierPass',
                    color: tokens.success,
                  ),
                if (tierOther > 0)
                  _GradeLegendDot(
                    label: '其他 $tierOther',
                    color: tokens.warning,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _GradeLegendDot extends StatelessWidget {
  const _GradeLegendDot({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _RegistrarGpaArcPainter extends CustomPainter {
  const _RegistrarGpaArcPainter({
    required this.progress,
    required this.accent,
    required this.secondary,
    required this.trackColor,
  });

  final double progress;
  final Color accent;
  final Color secondary;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width / 2 - 5, size.height - 6);
    final center = Offset(size.width / 2, size.height - 4);
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round,
    );

    if (progress > 0) {
      canvas.drawArc(
        rect,
        math.pi,
        math.pi * progress,
        false,
        Paint()
          ..shader = LinearGradient(
            colors: [accent, secondary],
          ).createShader(rect)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RegistrarGpaArcPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.secondary != secondary ||
      oldDelegate.trackColor != trackColor;
}

class _RegistrarGradeCard extends StatelessWidget {
  const _RegistrarGradeCard({required this.grade});

  final RegistrarGrade grade;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = _registrarGradeColor(context, grade.grade);
    final point = grade.gradePoint == null
        ? ''
        : ' · 绩点 ${grade.gradePoint!.toStringAsFixed(2)}';

    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: color.withValues(alpha: 0.28),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        grade.grade,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: color,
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
                            grade.courseName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${grade.semester} · ${_formatNumber(grade.credit)} 学分$point',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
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
                borderRadius: ThudoRadius.medium,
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

Color _registrarGradeColor(BuildContext context, String grade) {
  final scheme = Theme.of(context).colorScheme;
  final normalized = grade.trim().toUpperCase();
  if (normalized == 'F' || normalized == 'D' || normalized == 'W') {
    return scheme.error;
  }
  if (normalized == 'A+' || normalized == 'A') return scheme.primary;
  if (normalized == 'P' || normalized == 'EX') {
    return ThudoThemeExtension.of(context).success;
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
    return ThudoPageScaffold(
      title: Text(capability.title),
      leading: onBack == null
          ? null
          : ThudoIconButton(
              tooltip: '返回',
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
            ),
      child: Center(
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
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    _foruiButton(
                      context,
                      key: const ValueKey('registrar-unsupported-open-web'),
                      variant: FButtonVariant.primary,
                      size: FButtonSizeVariant.sm,
                      onPress: () => openAuthenticatedWebView(
                        context,
                        title: '网页版教务 · ${capability.title}',
                        url: CampusWebViewRegistry.undergradCourseSelectionUrl,
                        subtitle: '在网页版教务系统中继续操作',
                      ),
                      prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
                      child: const Text('前往网页版教务'),
                    ),
                    _foruiButton(
                      context,
                      key: const ValueKey('registrar-unsupported-back'),
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress:
                          onBack ?? () => Navigator.of(context).maybePop(),
                      prefix: const Icon(Icons.arrow_back_rounded, size: 16),
                      child: const Text('返回'),
                    ),
                  ],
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
  final generated = generatedAt == null ? '' : ' · $generatedAt';
  return ServiceReadMetadata(label: '$label$generated', error: error);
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


const _registrarAutoSemester = 'auto';

List<String> _recentRegistrarSemesters(DateTime anchor, {int count = 6}) {
  var startYear = anchor.month >= 8 ? anchor.year : anchor.year - 1;
  var term = anchor.month >= 8 ? 1 : 2;
  final items = <String>[];
  for (var i = 0; i < count; i++) {
    items.add('$startYear-${startYear + 1}-$term');
    if (term == 2) {
      term = 1;
    } else {
      startYear -= 1;
      term = 2;
    }
  }
  return items;
}

String _registrarSemesterLabel(String semester) {
  if (semester == _registrarAutoSemester) return '自动当前学期';
  final parts = semester.split('-');
  if (parts.length == 3) {
    final term = switch (parts[2]) {
      '1' => '秋季',
      '2' => '春季',
      '3' => '夏季',
      _ => parts[2],
    };
    return '${parts[0]}-${parts[1]} $term';
  }
  return semester;
}

Future<String?> _showRegistrarSemesterDialog(
  BuildContext context, {
  required List<String> options,
  required String selected,
  required Key dialogKey,
  required String optionKeyPrefix,
}) {
  return showThudoDialog<String>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return ThudoDialog(
        key: dialogKey,
        title: const Text('切换学期'),
        body: SizedBox(
          width: 340,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final option in options)
                  ThudoTile(
                    key: ValueKey<String>('$optionKeyPrefix$option'),
                    selected: option == selected,
                    title: Text(_registrarSemesterLabel(option)),
                    subtitle: option == _registrarAutoSemester
                        ? const Text('自动识别或显示全部当前学期记录')
                        : Text(option),
                    suffix: option == selected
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
        ),
        actions: [
          _foruiButton(
        context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
        ],
      );
    },
  );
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
