import 'dart:async';
import 'dart:math' as math;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as sdk;

import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/overview_repository.dart'
    show isOverviewScheduleCourseKind;
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/features/overview/widgets/overview_components.dart'
    show ThudoSurface;
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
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

({double width, double height}) _responsiveRegistrarDialogSize(
  BuildContext context, {
  double widthFactor = 0.80,
  double heightFactor = 0.74,
  double minWidth = 560,
  double maxWidth = 980,
  double minHeight = 420,
  double maxHeight = 760,
}) {
  final size = MediaQuery.sizeOf(context);
  final maxAvailWidth = (size.width - 80).clamp(320.0, maxWidth);
  final maxAvailHeight = (size.height - 150).clamp(320.0, maxHeight);
  return (
    width: (size.width * widthFactor)
        .clamp(minWidth, maxWidth)
        .clamp(320.0, maxAvailWidth),
    height: (size.height * heightFactor)
        .clamp(minHeight, maxHeight)
        .clamp(320.0, maxAvailHeight),
  );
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
    final normalized = semester.trim();
    if (normalized == _selectedSemester) return;
    final container = _maybeRegistrarProviderContainer(context);
    if (container != null) {
      await syncSemesterToRuntimeWithContainer(container, normalized);
      await container
          .read(appSettingsProvider.notifier)
          .setSelectedSemester(normalized);
    }
    if (!mounted) return;
    setState(() {
      _selectedSemester = normalized;
      _reloadEpoch++;
    });
    widget.onSemesterChanged?.call(normalized);
  }

  @override
  Widget build(BuildContext context) {
    final dialogSize = _responsiveRegistrarDialogSize(context);
    return ServiceActionDialog<RegistrarGradeReport>(
      key: ValueKey<String>('registrar-grades-$_selectedSemester-$_reloadEpoch'),
      title: '成绩',
      width: dialogSize.width,
      height: dialogSize.height,
      load: _reloadEpoch == 0
          ? widget.repository.loadGrades
          : widget.repository.refreshGrades,
      peekCached: widget.repository.peekCachedGrades,
      refresh: widget.repository.refreshGrades,
      refreshPolicyKey: 'grades',
      shouldRefreshCached: (report) => ServiceRefreshCoordinator.instance
          .shouldRevalidateCached(
            'grades',
            status: report.status,
            generatedAt: report.generatedAt,
          ),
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
    final dialogSize = _responsiveRegistrarDialogSize(
      context,
      maxWidth: 1020,
      maxHeight: 780,
    );
    return ServiceActionDialog<RegistrarScheduleReport>(
      title: '课表',
      width: dialogSize.width,
      height: dialogSize.height,
      load: () => repository.loadSchedule(date: date),
      errorMessage: registrarErrorMessage,
      onError: onError,
      onSessionExpired: onSessionExpired,
      contentBuilder: (_, report) => RegistrarScheduleReportView(
        report: report,
        onLoadDate: (targetDate) => repository.loadSchedule(date: targetDate),
      ),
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
    final normalized = semester.trim();
    if (normalized == _selectedSemester) return;
    final container = _maybeRegistrarProviderContainer(context);
    if (container != null) {
      await syncSemesterToRuntimeWithContainer(container, normalized);
      await container
          .read(appSettingsProvider.notifier)
          .setSelectedSemester(normalized);
    }
    if (!mounted) return;
    setState(() {
      _selectedSemester = normalized;
      _reloadEpoch++;
    });
    widget.onSemesterChanged?.call(normalized);
  }

  @override
  Widget build(BuildContext context) {
    final dialogSize = _responsiveRegistrarDialogSize(
      context,
      maxWidth: 960,
      maxHeight: 760,
    );
    return ServiceActionDialog<RegistrarExamReport>(
      key: ValueKey<String>('registrar-exams-$_selectedSemester-$_reloadEpoch'),
      title: '考试安排',
      width: dialogSize.width,
      height: dialogSize.height,
      load: _reloadEpoch == 0
          ? widget.repository.loadExams
          : widget.repository.refreshExams,
      peekCached: widget.repository.peekCachedExams,
      refresh: widget.repository.refreshExams,
      refreshPolicyKey: 'exams',
      shouldRefreshCached: (report) => ServiceRefreshCoordinator.instance
          .shouldRevalidateCached(
            'exams',
            status: report.status,
            generatedAt: report.generatedAt,
          ),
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
    final fromCourses = <String>{
      for (final course in widget.report.courses as Iterable<dynamic>)
        if ((course.semester as String).trim().isNotEmpty)
          (course.semester as String).trim(),
    }.toList()..sort((a, b) => b.compareTo(a));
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
      final emptyMessage = report.source == null
          ? '教务页面已确认当前账户没有可显示的成绩'
          : '暂无成绩';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?provenance,
          _RegistrarQuickActionsBar(
            actions: gradeShortcuts,
            trailingActions: [switcherButton],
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

    final allCourses = (report.courses as Iterable<dynamic>).toList(
      growable: false,
    );
    final visibleCourses = _selectedSemester == _registrarAutoSemester
        ? allCourses
        : <RegistrarGrade>[
            for (final course in allCourses)
              if ((course.semester as String).trim() == _selectedSemester)
                course,
          ];

    double credits = 0.0;
    double gpaCredits = 0.0;
    double gpaWeighted = 0.0;
    for (final course in visibleCourses) {
      final credit = (course.credit as num).toDouble();
      credits += credit;
      if (course.gradePoint != null && credit > 0) {
        gpaCredits += credit;
        gpaWeighted += (course.gradePoint as num).toDouble() * credit;
      }
    }
    final gpa = gpaCredits > 0 ? gpaWeighted / gpaCredits : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?provenance,
        Row(
          children: [
            Icon(
              Icons.school_outlined,
              size: 17,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Text(
              '$stageLabel成绩',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _RegistrarQuickActionsBar(
          actions: gradeShortcuts,
          trailingActions: [switcherButton],
        ),
        const SizedBox(height: 8),
        _RegistrarGpaDashboard(
          courses: visibleCourses,
          credits: credits,
          gpa: gpa,
        ),
        const SizedBox(height: 10),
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
                    minCardWidth: 250,
                    maxColumns: 3,
                    gap: 8,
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
  const RegistrarScheduleReportView({
    super.key,
    required this.report,
    this.onLoadDate,
  });

  final RegistrarScheduleReport report;
  final Future<RegistrarScheduleReport> Function(String date)? onLoadDate;

  @override
  State<RegistrarScheduleReportView> createState() =>
      _RegistrarScheduleReportViewState();
}

class _RegistrarScheduleReportViewState
    extends State<RegistrarScheduleReportView> {
  int _dayOffset = 0;
  int _daySlideDirection = 1;
  RegistrarScheduleReport? _activeReport;
  bool _loadingDay = false;
  String? _dayLoadError;
  int _dayLoadGeneration = 0;

  @override
  void didUpdateWidget(covariant RegistrarScheduleReportView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report != widget.report) {
      _dayLoadGeneration++;
      _dayOffset = 0;
      _activeReport = null;
      _loadingDay = false;
      _dayLoadError = null;
    }
  }

  @override
  void dispose() {
    _dayLoadGeneration++;
    super.dispose();
  }

  Future<void> _selectDayOffset(int nextOffset, int slideDirection) async {
    final anchor = _anchorDate();
    final selectedDate = anchor.add(Duration(days: nextOffset));
    final loader = widget.onLoadDate;
    if (loader == null) {
      setState(() {
        _daySlideDirection = slideDirection;
        _dayOffset = nextOffset;
        _dayLoadError = null;
      });
      return;
    }
    final generation = ++_dayLoadGeneration;
    final dateText = campusDate(
      DateTime.utc(selectedDate.year, selectedDate.month, selectedDate.day),
    );
    setState(() {
      _daySlideDirection = slideDirection;
      _dayOffset = nextOffset;
      _loadingDay = true;
      _dayLoadError = null;
    });
    try {
      final nextReport = await loader(dateText);
      if (!mounted || generation != _dayLoadGeneration) return;
      setState(() {
        _activeReport = nextReport;
        _loadingDay = false;
        _dayLoadError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _dayLoadGeneration) return;
      setState(() {
        _loadingDay = false;
        _dayLoadError = registrarErrorMessage(error);
      });
    }
  }

  DateTime? _parseWallTimestamp(String value) =>
      parseCampusWallTimestamp(value) ?? DateTime.tryParse(value);

  DateTime _anchorDate() {
    final overview = widget.report.overview;
    if (overview != null) {
      final overviewDate = parseCampusCalendarDate(overview.date);
      if (overviewDate != null) {
        return DateTime(
          overviewDate.year,
          overviewDate.month,
          overviewDate.day,
        );
      }
      if (overview.todaySchedule.isNotEmpty) {
        final parsed = _parseWallTimestamp(
          overview.todaySchedule.first.startsAt,
        );
        if (parsed != null) {
          return DateTime(parsed.year, parsed.month, parsed.day);
        }
      }
    }
    final now = campusWallTime(DateTime.now());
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
    final start = _parseWallTimestamp(record.startsAt);
    if (start == null) return '课程';
    final minutes = start.hour * 60 + start.minute;
    if (minutes < 9 * 60 + 45) return '第1-2节';
    if (minutes < 13 * 60) return '第3-5节';
    if (minutes < 15 * 60 + 15) return '第6-7节';
    if (minutes < 17 * 60) return '第8-9节';
    if (minutes < 19 * 60) return '第10-11节';
    return '第12-14节';
  }

  Color _periodAccent(BuildContext context, RegistrarSchedule record) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final kind = record.kind.trim();
    if (kind == 'exam') return tokens.danger;
    if (!isOverviewScheduleCourseKind(kind)) return tokens.info;
    final start = _parseWallTimestamp(record.startsAt);
    if (start == null) return scheme.primary;
    if (start.hour < 12) return scheme.primary;
    if (start.hour < 18) return tokens.success;
    return tokens.warning;
  }

  @override
  Widget build(BuildContext context) {
    final report = _activeReport ?? widget.report;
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
    final allRecords = (overview.todaySchedule as Iterable<dynamic>).toList(
      growable: false,
    );
    final records = widget.onLoadDate != null || _dayOffset == 0
        ? allRecords
        : <dynamic>[
            for (final item in allRecords)
              if (() {
                final dt = _parseWallTimestamp(item.startsAt);
                if (dt == null) return false;
                return dt.year == selectedDate.year &&
                    dt.month == selectedDate.month &&
                    dt.day == selectedDate.day;
              }())
                item,
          ];

    final semester = overview.semester?.trim();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?provenance,
        Center(
          child: Text(
            _dayOffset == 0
                ? '今天 · ${_formatDateLabel(selectedDate)}'
                : _formatDateLabel(selectedDate),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _foruiButton(
              context,
              key: const ValueKey('registrar-schedule-prev-day'),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: _loadingDay
                  ? null
                  : () => unawaited(_selectDayOffset(_dayOffset - 1, -1)),
              prefix: const Icon(Icons.chevron_left_rounded, size: 16),
              child: const Text('前一天'),
            ),
            const SizedBox(width: 8),
            _foruiButton(
              context,
              key: const ValueKey('registrar-schedule-today'),
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: _dayOffset == 0 || _loadingDay
                  ? null
                  : () => unawaited(
                      _selectDayOffset(
                        0,
                        _dayOffset > 0 ? -1 : 1,
                      ),
                    ),
              child: const Text('今天'),
            ),
            const SizedBox(width: 8),
            _foruiButton(
              context,
              key: const ValueKey('registrar-schedule-next-day'),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: _loadingDay
                  ? null
                  : () => unawaited(_selectDayOffset(_dayOffset + 1, 1)),
              child: const Text('后一天'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ThudoStatusPill(
              icon: report.status.trim() == 'ready'
                  ? Icons.verified_outlined
                  : report.source.trim() == 'live'
                  ? Icons.cloud_done_outlined
                  : Icons.history_rounded,
              label:
                  '来源：${_scheduleSourceLabel(report.source)} · ${_scheduleStatusLabel(report.status)}',
              tone: report.status.trim() == 'ready'
                  ? ThudoStatusTone.success
                  : report.status.trim() == 'stale'
                  ? ThudoStatusTone.warning
                  : ThudoStatusTone.neutral,
              compact: true,
            ),
            if (semester != null && semester.isNotEmpty)
              ThudoStatusPill(
                icon: Icons.calendar_today_outlined,
                label: '学期 $semester',
                tone: ThudoStatusTone.primary,
                compact: true,
              ),
          ],
        ),
        const SizedBox(height: 10),
        ThudoFixedProgressSlot(active: _loadingDay),
        Expanded(
          child: ThudoAnimatedSwitcher(
            slideOffset: Offset(0.04 * _daySlideDirection, 0),
            alignment: Alignment.topCenter,
            child: SizedBox.expand(
              key: ValueKey<String>(
                '$_dayOffset-${_loadingDay ? 'loading' : _dayLoadError ?? 'ready'}',
              ),
              child: _loadingDay
                  ? const ThudoListSkeleton(itemCount: 4, showLeadingAccent: true)
                  : _dayLoadError != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_dayLoadError!),
                          const SizedBox(height: 10),
                          _foruiButton(
                            context,
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            onPress: () => unawaited(
                              _selectDayOffset(_dayOffset, _daySlideDirection),
                            ),
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    )
                  : records.isEmpty
                  ? Center(
                      child: Text(
                        _dayOffset == 0
                            ? '今天没有课程或校园安排'
                            : '${_formatDateLabel(selectedDate)} 暂无课程或校园安排',
                      ),
                    )
                  : SingleChildScrollView(
                  child: ThudoCardGrid(
                    minCardWidth: 320,
                    maxColumns: 3,
                    gap: 10,
                    equalHeights: true,
                    perRowHeights: true,
                    children: [
                      for (var index = 0; index < records.length; index++)
                        Builder(
                          builder: (_) {
                            final record = records[index];
                    final accent = _periodAccent(context, record);
                    final periodTag = _periodTag(record);
                    final timeText = _scheduleTimeLabel(record);
                    final location = record.location?.trim() ?? '';
                    final kind = record.kind.trim();
                    final isCourse = kind == 'course' || kind == 'event';
                    final description = record.description?.trim();
                    return ThudoSurface(
                      radius: 14,
                      leadingAccentColor: accent,
                      padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        record.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    ThudoStatusPill(
                                      label: periodTag,
                                      customColor: accent,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.schedule_rounded,
                                          size: 13,
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          timeText,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                        ),
                                      ],
                                    ),
                                    if (location.isNotEmpty)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.location_on_outlined,
                                            size: 13,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            location,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    if (!isCourse)
                                      ThudoStatusPill(
                                        label: _scheduleKindLabel(record.kind),
                                        tone: ThudoStatusTone.info,
                                        variant: ThudoPillVariant.outlined,
                                        compact: true,
                                      ),
                                  ],
                                ),
                                if (description != null &&
                                    description.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(
                                    description,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                          },
                        ),
                    ],
                  ),
                ),
            ),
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

  Future<void> _openExamCourseLookup() async {
    final initialTerm = _selectedSemester == _registrarAutoSemester
        ? _recentRegistrarSemesters(DateTime.now()).first
        : _selectedSemester;
    await showThudoDialog<void>(
      context: context,
      builder: (_) => _RegistrarExamCourseLookupDialog(
        initialTerm: initialTerm,
        quickExams: widget.report.exams,
      ),
    );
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
    final courseLookupButton = _foruiButton(
      context,
      key: const ValueKey('registrar-exam-course-lookup-button'),
      variant: FButtonVariant.outline,
      size: FButtonSizeVariant.sm,
      onPress: _openExamCourseLookup,
      prefix: const Icon(Icons.search_rounded, size: 16),
      child: const Text('单课考试查询'),
    );
    final headerRow = _RegistrarQuickActionsBar(
      actions: RegistrarExamReportView._examShortcuts,
      trailingActions: [courseLookupButton, switcherButton],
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
        const SizedBox(height: 8),
        Expanded(
          child: SingleChildScrollView(
            child: ThudoCardGrid(
              minCardWidth: 320,
              maxColumns: 3,
              gap: 10,
              equalHeights: true,
              perRowHeights: true,
              children: [
                for (final exam in report.exams)
                  RegistrarExamCard(exam: exam),
              ],
            ),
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
  const _RegistrarQuickActionsBar({
    required this.actions,
    this.trailingActions = const [],
  });

  final List<_RegistrarQuickAction> actions;
  final List<Widget> trailingActions;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final action in actions)
          _foruiButton(
            context,
            key: ValueKey<String>(action.keyName),
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: () => openAuthenticatedWebView(
              context,
              title: action.label,
              url: action.url,
              subtitle: '教务服务 · 免登录直达',
            ),
            prefix: Icon(action.icon, size: 16),
            child: Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ...trailingActions,
      ],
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
    final monthStr = exam.examMonth.toString().padLeft(2, '0');
    final dayStr = exam.examDay.toString().padLeft(2, '0');
    final date = '$monthStr.$dayStr';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var examDate = DateTime(
      now.year,
      exam.examMonth.clamp(1, 12),
      exam.examDay.clamp(1, 31),
    );
    if (examDate.isBefore(today.subtract(const Duration(days: 150)))) {
      examDate = DateTime(
        now.year + 1,
        exam.examMonth.clamp(1, 12),
        exam.examDay.clamp(1, 31),
      );
    }
    final daysDiff = examDate.difference(today).inDays;
    final (countdownLabel, countdownColor, countdownTone, countdownIcon) =
        daysDiff < 0
        ? (
            '已结束',
            scheme.onSurfaceVariant,
            ThudoStatusTone.neutral,
            Icons.check_circle_outline_rounded,
          )
        : daysDiff == 0
        ? (
            '今天考试',
            tokens.danger,
            ThudoStatusTone.danger,
            Icons.priority_high_rounded,
          )
        : daysDiff <= 3
        ? (
            '倒计时 $daysDiff 天',
            tokens.danger,
            ThudoStatusTone.danger,
            Icons.alarm_rounded,
          )
        : daysDiff <= 10
        ? (
            '倒计时 $daysDiff 天',
            tokens.warning,
            ThudoStatusTone.warning,
            Icons.schedule_rounded,
          )
        : (
            '还有 $daysDiff 天',
            scheme.primary,
            ThudoStatusTone.primary,
            Icons.event_available_outlined,
          );

    final details = <String>[
      exam.examWeekday,
      exam.examSession,
      exam.location.trim().isEmpty ? '地点未提供' : exam.location,
      if (exam.instructor case final value? when value.trim().isNotEmpty)
        '教师 $value',
      if (exam.headcount case final value?) '人数 $value',
    ].join(' · ');
    final examSession = exam.examSession.trim();
    final rawSchedule = exam.scheduleRaw.trim();
    final strippedSchedule = rawSchedule.startsWith(date)
        ? rawSchedule.substring(date.length).trim()
        : rawSchedule;
    final scheduleTail =
        strippedSchedule.isEmpty ||
            strippedSchedule == examSession ||
            (examSession.isNotEmpty && rawSchedule == examSession)
        ? ''
        : strippedSchedule;
    final courseCodeText = [
      exam.courseCode,
      exam.courseSequence,
    ].where((value) => value.isNotEmpty).join('-');

    return ThudoSurface(
      radius: 12,
      leadingAccentColor: countdownColor,
      padding: const EdgeInsets.fromLTRB(13, 9, 12, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThudoTearOffDateBadge(
            topLabel: '${exam.examMonth}月',
            dayText: dayStr,
            bottomLabel: date,
            accentColor: countdownColor,
            width: 50,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        exam.courseName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ThudoStatusPill(
                      icon: countdownIcon,
                      label: countdownLabel,
                      tone: countdownTone,
                      variant: daysDiff == 0
                          ? ThudoPillVariant.solid
                          : ThudoPillVariant.tonal,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  scheduleTail.isEmpty ? details : '$details\n$scheduleTail',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (courseCodeText.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    courseCodeText,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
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
    final dashboardAccent = gpa == null
        ? scheme.primary
        : gpa! >= 3.7
        ? tokens.success
        : gpa! >= 3.0
        ? scheme.primary
        : gpa! >= 2.0
        ? tokens.warning
        : tokens.danger;

    return ThudoSurface(
      radius: 14,
      leadingAccentColor: dashboardAccent,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 74,
                height: 54,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(
                    begin: 0.0,
                    end: gpa == null ? 0.0 : (gpa! / 4.0).clamp(0.0, 1.0),
                  ),
                  duration: ThudoMotion.durationOf(context, ThudoMotion.slow),
                  curve: ThudoMotion.standard,
                  builder: (context, animatedProgress, child) => CustomPaint(
                    painter: _RegistrarGpaArcPainter(
                      progress: animatedProgress,
                      accent: scheme.primary,
                      secondary: tokens.success,
                      trackColor: scheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                    child: child,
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
                            fontFeatures: const [FontFeature.tabularFigures()],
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
            ThudoSegmentedBar(
              height: 8,
              showLegend: true,
              segments: [
                if (tierA > 0)
                  ThudoSegment(
                    value: tierA.toDouble(),
                    color: scheme.primary,
                    label: 'A档 $tierA',
                  ),
                if (tierB > 0)
                  ThudoSegment(
                    value: tierB.toDouble(),
                    color: tokens.info,
                    label: 'B档 $tierB',
                  ),
                if (tierPass > 0)
                  ThudoSegment(
                    value: tierPass.toDouble(),
                    color: tokens.success,
                    label: 'P/EX $tierPass',
                  ),
                if (tierOther > 0)
                  ThudoSegment(
                    value: tierOther.toDouble(),
                    color: tokens.warning,
                    label: '其他 $tierOther',
                  ),
              ],
            ),
          ],
        ],
      ),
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
    final (tierColor, tierTone) = _registrarGradeStyle(
      context,
      grade.grade,
      grade.gradePoint,
    );
    final point = grade.gradePoint == null
        ? ''
        : ' · 绩点 ${grade.gradePoint!.toStringAsFixed(2)}';

    return ThudoSurface(
      radius: 12,
      leadingAccentColor: tierColor,
      padding: const EdgeInsets.fromLTRB(13, 9, 12, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  grade.courseName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${grade.semester} · ${_formatNumber(grade.credit)} 学分$point',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              ThudoStatusPill(
                label: grade.grade,
                tone: tierTone,
                variant: ThudoPillVariant.tonal,
                compact: true,
              ),
              if (grade.gradePoint != null) ...[
                const SizedBox(height: 5),
                Text(
                  grade.gradePoint!.toStringAsFixed(2),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tierColor,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ],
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      items[index].value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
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

(Color, ThudoStatusTone) _registrarGradeStyle(
  BuildContext context,
  String grade,
  double? gradePoint,
) {
  final scheme = Theme.of(context).colorScheme;
  final tokens = ThudoThemeExtension.of(context);
  final normalized = grade.trim().toUpperCase();
  if (normalized == 'F' || normalized == 'D' || normalized == 'W') {
    return (tokens.danger, ThudoStatusTone.danger);
  }
  if (normalized.startsWith('A')) {
    return (scheme.primary, ThudoStatusTone.primary);
  }
  if (normalized == 'P' || normalized == 'EX') {
    return (tokens.success, ThudoStatusTone.success);
  }
  if (normalized.startsWith('B')) {
    return (tokens.info, ThudoStatusTone.info);
  }
  if (gradePoint != null) {
    if (gradePoint >= 3.7) return (scheme.primary, ThudoStatusTone.primary);
    if (gradePoint >= 3.0) return (tokens.info, ThudoStatusTone.info);
    if (gradePoint < 2.0) return (tokens.danger, ThudoStatusTone.danger);
  }
  return (tokens.warning, ThudoStatusTone.warning);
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
      onBack: onBack,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ThudoSurface(
              radius: 18,
              leadingAccentColor: theme.colorScheme.primary,
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ThudoStatusPill(
                    icon: Icons.info_outline_rounded,
                    label: '暂未开放',
                    tone: ThudoStatusTone.info,
                    compact: true,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '此功能暂未开放',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    capability.unavailableReason,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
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
                        prefix: const Icon(
                          Icons.open_in_browser_outlined,
                          size: 16,
                        ),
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
  final start =
      parseCampusWallTimestamp(record.startsAt) ??
      DateTime.tryParse(record.startsAt);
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
      : (parseCampusWallTimestamp(record.endsAt!) ??
            DateTime.tryParse(record.endsAt!));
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
      final dialogWidth = (MediaQuery.sizeOf(dialogContext).width - 64).clamp(
        260.0,
        360.0,
      );
      return ThudoDialog(
        key: dialogKey,
        title: const Text('切换学期'),
        body: SizedBox(
          width: dialogWidth,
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


class _RegistrarExamCourseLookupDialog extends ConsumerStatefulWidget {
  const _RegistrarExamCourseLookupDialog({
    required this.initialTerm,
    this.quickExams = const <RegistrarExam>[],
  });

  final String initialTerm;
  final List<RegistrarExam> quickExams;

  @override
  ConsumerState<_RegistrarExamCourseLookupDialog> createState() =>
      _RegistrarExamCourseLookupDialogState();
}

class _RegistrarExamCourseLookupDialogState
    extends ConsumerState<_RegistrarExamCourseLookupDialog> {
  late final TextEditingController _courseCodeController;
  late final TextEditingController _courseSequenceController;
  late final TextEditingController _termController;

  bool _loading = false;
  String? _errorText;
  provenance.ReadResult<sdk.ExamReport>? _result;

  @override
  void initState() {
    super.initState();
    _courseCodeController = TextEditingController();
    _courseSequenceController = TextEditingController(text: '0');
    _termController = TextEditingController(text: widget.initialTerm);
  }

  @override
  void dispose() {
    _courseCodeController.dispose();
    _courseSequenceController.dispose();
    _termController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    final courseCode = _courseCodeController.text.trim();
    final courseSequence = _courseSequenceController.text.trim();
    final term = _termController.text.trim();
    if (courseCode.isEmpty) {
      setState(() => _errorText = '请输入课程号（例如 00740043）');
      return;
    }
    if (courseSequence.isEmpty) {
      setState(() => _errorText = '请输入课序号（例如 0 或 90）');
      return;
    }
    if (term.isEmpty) {
      setState(() => _errorText = '请输入学期代码（例如 2026-2027-1）');
      return;
    }

    setState(() {
      _loading = true;
      _errorText = null;
    });

    try {
      final gateway = await ref.read(thuKitExamCourseGatewayProvider.future);
      final result = await gateway.examCourse(
        courseCode: courseCode,
        courseSequence: courseSequence,
        term: term,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _result = result;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorText = registrarFailureMessage(error);
      });
    }
  }

  String _weekdayLabel(sdk.ExamWeekday weekday) => switch (weekday) {
    sdk.ExamWeekday.monday => '周一',
    sdk.ExamWeekday.tuesday => '周二',
    sdk.ExamWeekday.wednesday => '周三',
    sdk.ExamWeekday.thursday => '周四',
    sdk.ExamWeekday.friday => '周五',
    sdk.ExamWeekday.saturday => '周六',
    sdk.ExamWeekday.sunday => '周日',
    sdk.ExamWeekday.unknown => '待定',
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final report = _result?.data;
    final dialogWidth =
        (MediaQuery.sizeOf(context).width * 0.72).clamp(420.0, 580.0);

    final seenKeys = <String>{};
    final quickCandidates = <({String name, String code, String seq})>[];
    for (final exam in widget.quickExams) {
      final code = exam.courseCode.trim();
      if (code.isEmpty) continue;
      final seq = exam.courseSequence.trim().isEmpty
          ? '0'
          : exam.courseSequence.trim();
      final dedupeKey = '$code-$seq';
      if (seenKeys.add(dedupeKey)) {
        quickCandidates.add((name: exam.courseName, code: code, seq: seq));
      }
    }

    return ThudoDialog(
      key: const ValueKey('registrar-exam-course-lookup-dialog'),
      title: const Text('单课考试查询'),
      body: SizedBox(
        width: dialogWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '按课程号、课序号与学期查询教务系统中的单门课程考试安排。',
              style: textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (quickCandidates.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '快捷预填（已加载考试，点选免手输）',
                style: textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final candidate in quickCandidates)
                    ThudoFilterPill(
                      key: ValueKey(
                        'registrar-exam-course-quick-${candidate.code}-${candidate.seq}',
                      ),
                      label:
                          '${candidate.name} (${candidate.code}-${candidate.seq})',
                      selected:
                          _courseCodeController.text.trim() == candidate.code &&
                          _courseSequenceController.text.trim() ==
                              candidate.seq,
                      expand: false,
                      onPressed: _loading
                          ? null
                          : () {
                              setState(() {
                                _courseCodeController.text = candidate.code;
                                _courseSequenceController.text = candidate.seq;
                                _errorText = null;
                              });
                            },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.65),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: const ValueKey('registrar-exam-course-code-input'),
                          controller: _courseCodeController,
                          decoration: const InputDecoration(
                            labelText: '课程号',
                            hintText: '如 00740043',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: const ValueKey('registrar-exam-course-seq-input'),
                          controller: _courseSequenceController,
                          decoration: const InputDecoration(
                            labelText: '课序号',
                            hintText: '如 0',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('registrar-exam-course-term-input'),
                    controller: _termController,
                    decoration: const InputDecoration(
                      labelText: '学期',
                      hintText: '如 2026-2027-1',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => unawaited(_submit()),
                  ),
                ],
              ),
            ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: textTheme.bodySmall?.copyWith(color: cs.error),
            ),
          ],
          if (_loading && report != null) ...[
            const SizedBox(height: 10),
            ThudoFixedProgressSlot(
              active: true,
              borderRadius: BorderRadius.circular(999),
            ),
          ],
          if (_loading && report == null) ...[
            const SizedBox(height: 14),
            const ThudoGaugeWorkspaceSkeleton(listCount: 2),
          ] else if (report != null) ...[
            const SizedBox(height: 14),
            if (report.exams.isEmpty)
              ThudoSurface(
                leadingAccentColor: cs.outlineVariant,
                leadingAccentWidth: 2.5,
                padding: const EdgeInsets.all(14),
                child: Text(
                  '未查询到该课程的考试安排',
                  style: textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: report.exams.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final exam = report.exams[index];
                    final weekdayText = _weekdayLabel(exam.weekday);
                    final dateText =
                        '${exam.month}月${exam.day}日（$weekdayText）';
                    return ThudoSurface(
                      leadingAccentColor: cs.primary,
                      leadingAccentWidth: 2.5,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ThudoTearOffDateBadge(
                            topLabel: '${exam.month}月',
                            dayText: '${exam.day}',
                            bottomLabel: weekdayText,
                            accentColor: cs.primary,
                            compact: true,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${exam.courseName}（${exam.courseCode}-${exam.courseSequence}）',
                                  style: textTheme.titleSmall?.copyWith(
                                    color: cs.onSurface,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$dateText · ${exam.scheduleLabel}',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    ThudoStatusPill(
                                      icon: Icons.location_on_outlined,
                                      label:
                                          '考场：${exam.location.isEmpty ? "待定" : exam.location}',
                                      tone: exam.location.isEmpty
                                          ? ThudoStatusTone.warning
                                          : ThudoStatusTone.info,
                                      compact: true,
                                    ),
                                    if (exam.instructor != null &&
                                        exam.instructor!.trim().isNotEmpty)
                                      ThudoStatusPill(
                                        icon: Icons.person_outline_rounded,
                                        label: '任课教师：${exam.instructor}',
                                        tone: ThudoStatusTone.neutral,
                                        compact: true,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ],
        ),
      ),
      actions: [
        _foruiButton(
          context,
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        _foruiButton(
          context,
          key: const ValueKey('registrar-exam-course-submit-button'),
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: _loading ? null : () => unawaited(_submit()),
          child: Text(_loading ? '查询中…' : '查询'),
        ),
      ],
    );
  }
}
