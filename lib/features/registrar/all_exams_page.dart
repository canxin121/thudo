import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as sdk;

import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import 'package:thudo/core/utils/relative_time.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/features/overview/widgets/overview_components.dart'
    show ThudoSurface;
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';

/// Filter modes for [AllExamsView].
enum AllExamsFilter {
  all,
  upcoming,
  past;

  String get label => switch (this) {
    AllExamsFilter.all => '全部',
    AllExamsFilter.upcoming => '即将到来',
    AllExamsFilter.past => '已结束',
  };
}

/// Data provenance for an aggregated exam entry.
enum UnifiedExamSource {
  registrar,
  schedule,
  merged;

  String get label => switch (this) {
    UnifiedExamSource.registrar => '教务考试',
    UnifiedExamSource.schedule => '课表日程',
    UnifiedExamSource.merged => '教务 · 课表',
  };
}

/// Normalized exam item aggregated from [thuKitExamsProvider] and
/// [thuKitSemesterScheduleProvider].
class UnifiedExamItem {
  const UnifiedExamItem({
    required this.id,
    required this.courseName,
    required this.courseCode,
    required this.courseSequence,
    required this.year,
    required this.month,
    required this.day,
    required this.weekdayLabel,
    required this.timeRange,
    required this.scheduleLabel,
    required this.location,
    this.seat,
    this.instructor,
    this.department,
    this.category,
    this.headcount,
    required this.startWall,
    required this.endWall,
    required this.source,
    this.metadata,
  });

  final String id;
  final String courseName;
  final String courseCode;
  final String courseSequence;
  final int year;
  final int month;
  final int day;
  final String weekdayLabel;
  final String timeRange;
  final String scheduleLabel;
  final String location;
  final String? seat;
  final String? instructor;
  final String? department;
  final String? category;
  final int? headcount;

  /// Campus wall-clock start instant (stored as UTC for DST-free arithmetic).
  final DateTime startWall;

  /// Campus wall-clock end instant (stored as UTC for DST-free arithmetic).
  final DateTime endWall;

  final UnifiedExamSource source;
  final provenance.ReadMetadata? metadata;

  /// Calendar day difference from [nowWall]'s calendar date.
  int daysFromToday(DateTime nowWall) {
    final today = DateTime.utc(nowWall.year, nowWall.month, nowWall.day);
    final examDay = DateTime.utc(year, month, day);
    return examDay.difference(today).inDays;
  }

  /// Whether this exam has already finished relative to [nowWall].
  bool isPast(DateTime nowWall) => endWall.isBefore(nowWall);

  /// Formatted `MM.dd` date string.
  String get shortDate =>
      '${month.toString().padLeft(2, '0')}.${day.toString().padLeft(2, '0')}';

  /// Formatted `M月d日` date string.
  String get chineseDate => '$month月$day日';

  /// Combined course code and sequence when available.
  String get courseCodeText => [
    courseCode.trim(),
    courseSequence.trim(),
  ].where((v) => v.isNotEmpty).join('-');
}

final _examTimeRangeRegex = RegExp(
  r'(\d{1,2})[:：](\d{2})(?:\s*[-~～至—–]\s*(\d{1,2})[:：](\d{2}))?',
);

final _seatPatterns = <RegExp>[
  RegExp(r'座位[号：:\s#]*([A-Za-z0-9\-]+)', caseSensitive: false),
  RegExp(r'([A-Za-z0-9\-]+)\s*号座(?:位)?', caseSensitive: false),
  RegExp(r'\bseat\s*[:：#\s]*([A-Za-z0-9\-]+)', caseSensitive: false),
];

/// Extracts an exam seat identifier from a location or description string.
String? extractExamSeat(String? text) {
  final raw = text?.trim();
  if (raw == null || raw.isEmpty) return null;
  for (final pattern in _seatPatterns) {
    final match = pattern.firstMatch(raw);
    final value = match?.group(1)?.trim();
    if (value != null && value.isNotEmpty) {
      return value;
    }
  }
  return null;
}

ServiceReadFreshness? _examFreshnessFromMetadata(
  provenance.ReadMetadata? metadata, {
  bool updating = false,
}) {
  if (metadata == null) return null;
  final source = switch (metadata.source) {
    provenance.ReadSource.live => 'live',
    provenance.ReadSource.memoryCache ||
    provenance.ReadSource.clientCache ||
    provenance.ReadSource.persistentCache => 'cache',
    provenance.ReadSource.unknown => null,
  };
  final status = metadata.freshness == provenance.CacheFreshness.stale
      ? 'stale'
      : 'ready';
  return ServiceReadFreshness(
    source: source,
    status: status,
    generatedAt: metadata.observedAt,
    updating: updating,
  );
}

/// Formats a concise relative freshness string from [provenance.ReadMetadata].
String formatExamRelativeFreshness(
  provenance.ReadMetadata? metadata, {
  DateTime? now,
}) {
  if (metadata == null) return '';
  final relative = formatRelativeCacheAge(metadata.observedAt, now: now);
  final sourcePrefix = switch (metadata.source) {
    provenance.ReadSource.live => '在线',
    provenance.ReadSource.memoryCache ||
    provenance.ReadSource.clientCache ||
    provenance.ReadSource.persistentCache => '缓存',
    provenance.ReadSource.unknown => '',
  };

  if (sourcePrefix.isEmpty) return relative;
  return '$sourcePrefix $relative';
}

String _weekdayFromSdk(sdk.ExamWeekday weekday, DateTime fallbackDate) {
  return switch (weekday) {
    sdk.ExamWeekday.monday => '周一',
    sdk.ExamWeekday.tuesday => '周二',
    sdk.ExamWeekday.wednesday => '周三',
    sdk.ExamWeekday.thursday => '周四',
    sdk.ExamWeekday.friday => '周五',
    sdk.ExamWeekday.saturday => '周六',
    sdk.ExamWeekday.sunday => '周日',
    sdk.ExamWeekday.unknown => _weekdayFromDateTime(fallbackDate),
  };
}

String _weekdayFromDateTime(DateTime dt) {
  return switch (dt.weekday) {
    DateTime.monday => '周一',
    DateTime.tuesday => '周二',
    DateTime.wednesday => '周三',
    DateTime.thursday => '周四',
    DateTime.friday => '周五',
    DateTime.saturday => '周六',
    DateTime.sunday => '周日',
    _ => '待定',
  };
}

final _examParenthesizedNoise = RegExp(
  r'[\(（\[【]\s*(?:期末考试|期中考试|随堂考试|补考|重修考试?|考试|期末|期中)\s*[\)）\]】]',
  caseSensitive: false,
);

String _dedupeKey({
  required String courseName,
  required int year,
  required int month,
  required int day,
  required String startTimeKey,
}) {
  final cleaned = courseName.replaceAll(_examParenthesizedNoise, '').trim();
  final normalizedCourse = normalizeCourseTitle(cleaned);
  final coursePart = normalizedCourse.isNotEmpty
      ? normalizedCourse
      : courseName.trim().toLowerCase();
  final datePart =
      '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
  return '$coursePart|$datePart|$startTimeKey';
}

/// Aggregates and deduplicates exams from [examReport] and [semesterSchedule].
///
/// Entries are deduplicated by normalized course title + calendar date + start
/// time. When an exam appears in both sources, the Registrar entry is kept as
/// primary and enriched with any missing location, end time, or seat info from
/// the semester schedule event.
List<UnifiedExamItem> aggregateUnifiedExams({
  provenance.ReadResult<sdk.ExamReport>? examReport,
  provenance.ReadResult<sdk.SemesterSchedule>? semesterSchedule,
  DateTime? now,
}) {
  final nowWall = campusWallTime(now ?? DateTime.now());
  final todayWall = DateTime.utc(nowWall.year, nowWall.month, nowWall.day);
  final byKey = <String, UnifiedExamItem>{};

  // 1. Registrar exams (primary source for undergraduate / structured exams).
  final registrarExams = examReport?.data.exams ?? const <sdk.Exam>[];
  final registrarMeta = examReport?.metadata;
  for (final exam in registrarExams) {
    final name = exam.courseName.trim();
    if (name.isEmpty) continue;
    final month = exam.month;
    final day = exam.day;
    if (month < 1 || month > 12 || day < 1 || day > 31) continue;

    var year = todayWall.year;
    var examDate = DateTime.utc(year, month, day);
    if (examDate.month != month || examDate.day != day) continue;

    if (examDate.isBefore(todayWall.subtract(const Duration(days: 150)))) {
      year += 1;
      examDate = DateTime.utc(year, month, day);
    } else if (examDate.isAfter(todayWall.add(const Duration(days: 210)))) {
      year -= 1;
      examDate = DateTime.utc(year, month, day);
    }

    final rawSchedule = exam.scheduleLabel.trim();
    final match = _examTimeRangeRegex.firstMatch(rawSchedule);
    var startHour = 8;
    var startMinute = 0;
    var endHour = 23;
    var endMinute = 59;
    var startTimeKey = '';
    String timeRange;

    if (match != null) {
      startHour = (int.tryParse(match.group(1) ?? '') ?? 8).clamp(0, 23);
      startMinute = (int.tryParse(match.group(2) ?? '') ?? 0).clamp(0, 59);
      final startStr =
          '${startHour.toString().padLeft(2, '0')}:${startMinute.toString().padLeft(2, '0')}';
      startTimeKey = startStr;
      if (match.group(3) != null && match.group(4) != null) {
        endHour = (int.tryParse(match.group(3) ?? '') ?? startHour).clamp(
          0,
          23,
        );
        endMinute = (int.tryParse(match.group(4) ?? '') ?? startMinute).clamp(
          0,
          59,
        );
        final endStr =
            '${endHour.toString().padLeft(2, '0')}:${endMinute.toString().padLeft(2, '0')}';
        timeRange = '$startStr-$endStr';
      } else {
        final endEstimate = DateTime.utc(
          year,
          month,
          day,
          startHour,
          startMinute,
        ).add(const Duration(hours: 2));
        endHour = endEstimate.hour;
        endMinute = endEstimate.minute;
        timeRange = startStr;
      }
    } else {
      timeRange = rawSchedule.isNotEmpty ? rawSchedule : '时间待定';
    }

    final startWall = DateTime.utc(year, month, day, startHour, startMinute);
    final endWall = DateTime.utc(year, month, day, endHour, endMinute);
    final key = _dedupeKey(
      courseName: name,
      year: year,
      month: month,
      day: day,
      startTimeKey: startTimeKey,
    );

    final location = exam.location.trim();
    final seat =
        extractExamSeat(location) ??
        extractExamSeat(rawSchedule) ??
        extractExamSeat(exam.category);

    final existingRegistrar = byKey[key];
    if (existingRegistrar != null) {
      final mergedLocation = _mergeExamLocations(
        existingRegistrar.location,
        location,
      );
      final mergedSeat = existingRegistrar.seat ?? seat;
      final mergedInstructor = _mergeOptionalExamField(
        existingRegistrar.instructor,
        exam.instructor,
      );
      byKey[key] = UnifiedExamItem(
        id: existingRegistrar.id,
        courseName: existingRegistrar.courseName,
        courseCode: existingRegistrar.courseCode.isNotEmpty
            ? existingRegistrar.courseCode
            : exam.courseCode.trim(),
        courseSequence: existingRegistrar.courseSequence.isNotEmpty
            ? existingRegistrar.courseSequence
            : exam.courseSequence.trim(),
        year: existingRegistrar.year,
        month: existingRegistrar.month,
        day: existingRegistrar.day,
        weekdayLabel: existingRegistrar.weekdayLabel,
        timeRange: existingRegistrar.timeRange,
        scheduleLabel: existingRegistrar.scheduleLabel,
        location: mergedLocation,
        seat: mergedSeat,
        instructor: mergedInstructor,
        department: existingRegistrar.department ??
            (exam.department?.trim().isNotEmpty == true
                ? exam.department!.trim()
                : null),
        category: existingRegistrar.category ??
            (exam.category?.trim().isNotEmpty == true
                ? exam.category!.trim()
                : null),
        headcount: existingRegistrar.headcount ?? exam.headcount,
        startWall: existingRegistrar.startWall,
        endWall: existingRegistrar.endWall,
        source: existingRegistrar.source,
        metadata: existingRegistrar.metadata,
      );
    } else {
      byKey[key] = UnifiedExamItem(
        id: key,
        courseName: name,
        courseCode: exam.courseCode.trim(),
        courseSequence: exam.courseSequence.trim(),
        year: year,
        month: month,
        day: day,
        weekdayLabel: _weekdayFromSdk(exam.weekday, examDate),
        timeRange: timeRange,
        scheduleLabel: rawSchedule.isNotEmpty ? rawSchedule : '$month月$day日',
        location: location,
        seat: seat,
        instructor: exam.instructor?.trim().isNotEmpty == true
            ? exam.instructor!.trim()
            : null,
        department: exam.department?.trim().isNotEmpty == true
            ? exam.department!.trim()
            : null,
        category: exam.category?.trim().isNotEmpty == true
            ? exam.category!.trim()
            : null,
        headcount: exam.headcount,
        startWall: startWall,
        endWall: endWall,
        source: UnifiedExamSource.registrar,
        metadata: registrarMeta,
      );
    }
  }

  // 2. Semester schedule exam events (graduate students & schedule-only exams).
  final scheduleEvents =
      semesterSchedule?.data.events ?? const <sdk.ScheduleEvent>[];
  final scheduleMeta = semesterSchedule?.metadata;
  for (final event in scheduleEvents) {
    final isExam =
        event.kind == sdk.ScheduleEventKind.exam ||
        isExamScheduleEvent(kind: event.kind.name, title: event.title);
    if (!isExam) continue;

    final title = event.title.trim();
    if (title.isEmpty) continue;

    final startWallRaw = campusWallTime(event.startsAtUtc);
    final year = startWallRaw.year;
    final month = startWallRaw.month;
    final day = startWallRaw.day;

    final DateTime startWall;
    final DateTime endWall;
    final String startTimeKey;
    final String timeRange;

    if (event.isAllDay) {
      startWall = DateTime.utc(year, month, day, 8, 0);
      endWall = DateTime.utc(year, month, day, 23, 59);
      startTimeKey = '';
      timeRange = '全天';
    } else {
      startWall = DateTime.utc(
        year,
        month,
        day,
        startWallRaw.hour,
        startWallRaw.minute,
      );
      final startStr = DateFormat('HH:mm').format(startWall);
      startTimeKey = startStr;
      if (event.endsAtUtc != null) {
        final endRaw = campusWallTime(event.endsAtUtc!);
        endWall = DateTime.utc(
          endRaw.year,
          endRaw.month,
          endRaw.day,
          endRaw.hour,
          endRaw.minute,
        );
        timeRange = '$startStr-${DateFormat('HH:mm').format(endWall)}';
      } else {
        endWall = startWall.add(const Duration(hours: 2));
        timeRange = startStr;
      }
    }

    final key = _dedupeKey(
      courseName: title,
      year: year,
      month: month,
      day: day,
      startTimeKey: startTimeKey,
    );

    final location = event.location?.trim() ?? '';
    final seat =
        extractExamSeat(location) ?? extractExamSeat(event.description);

    final existing = byKey[key];
    if (existing != null) {
      final mergedLocation = _mergeExamLocations(existing.location, location);
      final mergedSeat = existing.seat ?? seat;
      final mergedTimeRange =
          (!existing.timeRange.contains('-') && timeRange.contains('-'))
          ? timeRange
          : existing.timeRange;
      final mergedEndWall =
          (!existing.timeRange.contains('-') && timeRange.contains('-'))
          ? endWall
          : existing.endWall;
      final mergedMeta = _newerMetadata(existing.metadata, scheduleMeta);
      byKey[key] = UnifiedExamItem(
        id: existing.id,
        courseName: existing.courseName,
        courseCode: existing.courseCode,
        courseSequence: existing.courseSequence,
        year: existing.year,
        month: existing.month,
        day: existing.day,
        weekdayLabel: existing.weekdayLabel,
        timeRange: mergedTimeRange,
        scheduleLabel: existing.scheduleLabel,
        location: mergedLocation,
        seat: mergedSeat,
        instructor: existing.instructor,
        department: existing.department,
        category: existing.category,
        headcount: existing.headcount,
        startWall: existing.startWall,
        endWall: mergedEndWall,
        source: UnifiedExamSource.merged,
        metadata: mergedMeta,
      );
      continue;
    }

    byKey[key] = UnifiedExamItem(
      id: key,
      courseName: title,
      courseCode: '',
      courseSequence: '',
      year: year,
      month: month,
      day: day,
      weekdayLabel: _weekdayFromDateTime(startWall),
      timeRange: timeRange,
      scheduleLabel: '$month月$day日 $timeRange',
      location: location,
      seat: seat,
      instructor: null,
      department: null,
      category: event.description?.trim().isNotEmpty == true
          ? event.description!.trim()
          : null,
      headcount: null,
      startWall: startWall,
      endWall: endWall,
      source: UnifiedExamSource.schedule,
      metadata: scheduleMeta,
    );
  }

  final upcoming = <UnifiedExamItem>[];
  final past = <UnifiedExamItem>[];
  for (final item in byKey.values) {
    if (item.isPast(nowWall)) {
      past.add(item);
    } else {
      upcoming.add(item);
    }
  }
  upcoming.sort((a, b) => a.startWall.compareTo(b.startWall));
  past.sort((a, b) => b.startWall.compareTo(a.startWall));
  return [...upcoming, ...past];
}

provenance.ReadMetadata? _newerMetadata(
  provenance.ReadMetadata? a,
  provenance.ReadMetadata? b,
) {
  if (a == null) return b;
  if (b == null) return a;
  return b.observedAt.isAfter(a.observedAt) ? b : a;
}

/// Filters [items] by [filter] (upcoming/past/all) and search [query].
List<UnifiedExamItem> filterUnifiedExams(
  List<UnifiedExamItem> items, {
  required AllExamsFilter filter,
  String query = '',
  DateTime? now,
}) {
  final nowWall = campusWallTime(now ?? DateTime.now());
  final normalizedQuery = query.trim().toLowerCase();

  return items
      .where((item) {
        final past = item.isPast(nowWall);
        final matchesFilter = switch (filter) {
          AllExamsFilter.all => true,
          AllExamsFilter.upcoming => !past,
          AllExamsFilter.past => past,
        };
        if (!matchesFilter) return false;
        if (normalizedQuery.isEmpty) return true;
        return item.courseName.toLowerCase().contains(normalizedQuery) ||
            item.location.toLowerCase().contains(normalizedQuery) ||
            item.courseCode.toLowerCase().contains(normalizedQuery) ||
            (item.seat?.toLowerCase().contains(normalizedQuery) ?? false) ||
            (item.instructor?.toLowerCase().contains(normalizedQuery) ?? false);
      })
      .toList(growable: false);
}

/// Refreshes both registrar exam and semester schedule providers concurrently.
Future<void> refreshAllExams(WidgetRef ref) async {
  await Future.wait<void>([
    ref.read(thuKitExamsProvider.notifier).refresh(),
    ref.read(thuKitSemesterScheduleProvider.notifier).refresh(),
  ]);
}

/// Standalone full-screen Exam Viewer page.
class AllExamsPage extends ConsumerWidget {
  const AllExamsPage({
    super.key,
    this.onBack,
    this.now,
    this.title = '全部考试',
  });

  static const refreshButtonKey = ValueKey('all-exams-refresh-button');
  static const refreshLoadingKey = ValueKey('all-exams-refresh-loading');
  static const refreshIconKey = ValueKey('all-exams-refresh-icon');

  final VoidCallback? onBack;

  /// Optional wall-clock override for deterministic tests.
  final DateTime? now;

  /// AppBar title. Defaults to '全部考试'; service entry passes '考试安排'.
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final examsAsync = ref.watch(thuKitExamsProvider);
    final scheduleAsync = ref.watch(thuKitSemesterScheduleProvider);
    final isRefreshing = examsAsync.isLoading || scheduleAsync.isLoading;
    final latestMeta = _newerMetadata(
      examsAsync.value?.metadata,
      scheduleAsync.value?.metadata,
    );
    final freshness = _examFreshnessFromMetadata(
      latestMeta,
      updating: isRefreshing,
    );

    return ThudoPageScaffold(
      title: Text(title),
      onBack: onBack,
      maxWidth: ThudoBreakpoints.maxContentWidth,
      actions: [
        if (freshness != null)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ServiceFreshnessPill(freshness: freshness, now: now),
            ),
          ),
        ThudoIconButton(
          key: refreshButtonKey,
          tooltip: '刷新考试安排',
          onPressed: isRefreshing
              ? null
              : () => unawaited(refreshAllExams(ref)),
          icon: AnimatedSwitcher(
            duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
            switchInCurve: ThudoMotion.standard,
            switchOutCurve: Curves.easeInCubic,
            child: isRefreshing
                ? const ThudoActivityIndicator(
                    key: refreshLoadingKey,
                    size: 18,
                    label: '正在刷新考试安排',
                  )
                : const Icon(Icons.refresh_rounded, key: refreshIconKey),
          ),
        ),
      ],
      child: AllExamsView(now: now, showInlineFreshness: false),
    );
  }
}

/// Reusable Exam Viewer body widget that can be embedded inside the unified
/// Exam & Grades page or hosted inside [AllExamsPage].
class AllExamsView extends ConsumerStatefulWidget {
  const AllExamsView({
    super.key,
    this.now,
    this.padding,
    this.onRefresh,
    this.showInlineFreshness = true,
  });

  static const searchFieldKey = ValueKey('all-exams-search-field');
  static const retryButtonKey = ValueKey('all-exams-retry-button');
  static const clearFiltersButtonKey = ValueKey('all-exams-clear-filters');
  static const summaryHeaderKey = ValueKey('all-exams-summary-header');

  /// Optional wall-clock override for deterministic tests.
  final DateTime? now;

  /// Optional outer list padding.
  final EdgeInsetsGeometry? padding;

  /// Optional custom refresh callback; defaults to refreshing both exam
  /// providers.
  final Future<void> Function()? onRefresh;

  /// Whether to render a compact freshness pill inside the summary header when
  /// not hosted by [AllExamsPage] or [ServicePageHost].
  final bool showInlineFreshness;

  @override
  ConsumerState<AllExamsView> createState() => _AllExamsViewState();
}

class _AllExamsViewState extends ConsumerState<AllExamsView> {
  AllExamsFilter _filter = AllExamsFilter.all;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() {
    final custom = widget.onRefresh;
    if (custom != null) return custom();
    return refreshAllExams(ref);
  }

  @override
  Widget build(BuildContext context) {
    final examsAsync = ref.watch(thuKitExamsProvider);
    final scheduleAsync = ref.watch(thuKitSemesterScheduleProvider);

    final hasExamData = examsAsync.hasValue;
    final hasScheduleData = scheduleAsync.hasValue;
    final isInitialLoading =
        !hasExamData &&
        !hasScheduleData &&
        (examsAsync.isLoading || scheduleAsync.isLoading);

    if (isInitialLoading) {
      return Padding(
        padding: widget.padding ?? const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: const ThudoListSkeleton(itemCount: 4),
      );
    }

    if (!hasExamData && !hasScheduleData) {
      final error = examsAsync.error ?? scheduleAsync.error;
      if (error != null) {
        return _AllExamsErrorState(
          message: registrarFailureMessage(error),
          onRetry: _handleRefresh,
        );
      }
    }

    final now = widget.now ?? DateTime.now();
    final nowWall = campusWallTime(now);
    final examReport = examsAsync.value;
    final semesterSchedule = scheduleAsync.value;

    final allExams = aggregateUnifiedExams(
      examReport: examReport,
      semesterSchedule: semesterSchedule,
      now: now,
    );
    final upcomingExams = allExams
        .where((e) => !e.isPast(nowWall))
        .toList(growable: false);
    final filteredExams = filterUnifiedExams(
      allExams,
      filter: _filter,
      query: _searchQuery,
      now: now,
    );

    final latestMeta = _newerMetadata(
      examReport?.metadata,
      semesterSchedule?.metadata,
    );
    final latestFreshness = _examFreshnessFromMetadata(
      latestMeta,
      updating: examsAsync.isLoading || scheduleAsync.isLoading,
    );
    final hasHostToolbar = ServicePageScope.toolbarOf(context) != null;
    final nearestUpcoming = upcomingExams.isEmpty ? null : upcomingExams.first;

    final listPadding =
        widget.padding ?? const EdgeInsets.fromLTRB(16, 12, 16, 28);

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: listPadding,
        children: [
          if (hasHostToolbar && latestFreshness != null)
            ServiceReadMetadata(
              source: latestFreshness.source,
              status: latestFreshness.status,
              generatedAt: latestFreshness.generatedAt,
              updating: latestFreshness.updating,
            ),
          _AllExamsSummaryHeader(
            key: AllExamsView.summaryHeaderKey,
            totalCount: allExams.length,
            upcomingCount: upcomingExams.length,
            nearestExam: nearestUpcoming,
            nowWall: nowWall,
            freshness: widget.showInlineFreshness && !hasHostToolbar
                ? latestFreshness
                : null,
            now: now,
          ),
          const SizedBox(height: 12),
          _AllExamsToolbar(
            selectedFilter: _filter,
            onFilterChanged: (next) => setState(() => _filter = next),
            searchController: _searchController,
            searchQuery: _searchQuery,
            onSearchChanged: (value) => setState(() => _searchQuery = value),
            onClearSearch: () {
              _searchController.clear();
              setState(() => _searchQuery = '');
            },
          ),
          const SizedBox(height: 12),
          if (allExams.isEmpty)
            _AllExamsEmptyState(
              title: '暂无考试安排',
              subtitle: '当前学期尚未同步到教务考试或课表中的考试日程。',
              actionLabel: '刷新',
              onAction: () => unawaited(_handleRefresh()),
            )
          else if (filteredExams.isEmpty)
            _AllExamsEmptyState(
              title: '未找到匹配的考试',
              subtitle: '请调整筛选条件或更换课程名、考场关键词重试。',
              actionLabel: '清除筛选',
              actionKey: AllExamsView.clearFiltersButtonKey,
              onAction: () {
                _searchController.clear();
                setState(() {
                  _filter = AllExamsFilter.all;
                  _searchQuery = '';
                });
              },
            )
          else
            for (var i = 0; i < filteredExams.length; i++) ...[
              UnifiedExamCard(exam: filteredExams[i], now: now),
              if (i != filteredExams.length - 1) const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _AllExamsSummaryHeader extends StatelessWidget {
  const _AllExamsSummaryHeader({
    super.key,
    required this.totalCount,
    required this.upcomingCount,
    required this.nearestExam,
    required this.nowWall,
    this.freshness,
    this.now,
  });

  final int totalCount;
  final int upcomingCount;
  final UnifiedExamItem? nearestExam;
  final DateTime nowWall;
  final ServiceReadFreshness? freshness;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);

    final (String countdownText, ThudoStatusTone tone, IconData icon) =
        switch (nearestExam) {
          null => ('暂无待考', ThudoStatusTone.neutral, Icons.event_available_rounded),
          final exam => () {
            final days = exam.daysFromToday(nowWall);
            if (days <= 0) {
              return (
                '今日开考',
                ThudoStatusTone.danger,
                Icons.priority_high_rounded,
              );
            }
            if (days <= 3) {
              return (
                '距下场 $days 天',
                ThudoStatusTone.danger,
                Icons.alarm_rounded,
              );
            }
            if (days <= 10) {
              return (
                '距下场 $days 天',
                ThudoStatusTone.warning,
                Icons.schedule_rounded,
              );
            }
            return (
              '距下场 $days 天',
              ThudoStatusTone.primary,
              Icons.event_available_outlined,
            );
          }(),
        };

    final accentColor = switch (tone) {
      ThudoStatusTone.danger => tokens.danger,
      ThudoStatusTone.warning => tokens.warning,
      ThudoStatusTone.primary => scheme.primary,
      _ => scheme.outline,
    };

    return ThudoSurface(
      radius: 14,
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SummaryMetric(label: '考试总数', value: '$totalCount'),
                  const SizedBox(width: 22),
                  _SummaryMetric(
                    label: '即将到来',
                    value: '$upcomingCount',
                    highlightColor: upcomingCount > 0 ? scheme.primary : null,
                  ),
                ],
              ),
              ThudoStatusPill(
                key: const ValueKey('all-exams-nearest-countdown-pill'),
                icon: icon,
                label: countdownText,
                tone: tone,
                variant: tone == ThudoStatusTone.danger
                    ? ThudoPillVariant.solid
                    : ThudoPillVariant.tonal,
              ),
            ],
          ),
          if (nearestExam != null || freshness != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (nearestExam != null)
                  Text(
                    '最近一场：${nearestExam!.courseName} · ${nearestExam!.chineseDate} ${nearestExam!.timeRange}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                if (freshness != null)
                  ServiceFreshnessPill(freshness: freshness!, now: now),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    this.highlightColor,
  });

  final String label;
  final String value;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: highlightColor ?? scheme.onSurface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _AllExamsToolbar extends StatelessWidget {
  const _AllExamsToolbar({
    required this.selectedFilter,
    required this.onFilterChanged,
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onClearSearch,
  });

  final AllExamsFilter selectedFilter;
  final ValueChanged<AllExamsFilter> onFilterChanged;
  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final filter in AllExamsFilter.values)
              ThudoFilterPill(
                key: ValueKey('all-exams-filter-${filter.name}'),
                label: filter.label,
                selected: selectedFilter == filter,
                onPressed: () => onFilterChanged(filter),
              ),
          ],
        ),
        const SizedBox(height: 10),
        ThudoTextField(
          key: AllExamsView.searchFieldKey,
          controller: searchController,
          hint: '搜索课程名称或考场地点',
          prefixIcon: const Icon(Icons.search_rounded, size: 18),
          suffixIcon: searchQuery.isNotEmpty
              ? IconButton(
                  tooltip: '清除搜索',
                  onPressed: onClearSearch,
                  icon: const Icon(Icons.close_rounded, size: 18),
                )
              : null,
          onChanged: onSearchChanged,
        ),
      ],
    );
  }
}

/// Rich exam card displaying course title, date, weekday, time range, location,
/// optional seat, countdown badge, and relative freshness badge.
class UnifiedExamCard extends StatelessWidget {
  const UnifiedExamCard({super.key, required this.exam, this.now});

  final UnifiedExamItem exam;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final nowInstant = now ?? DateTime.now();
    final nowWall = campusWallTime(nowInstant);

    final isPast = exam.isPast(nowWall);
    final daysDiff = exam.daysFromToday(nowWall);
    final (countdownLabel, countdownColor, countdownTone, countdownIcon) =
        isPast
        ? (
            '已结束',
            scheme.onSurfaceVariant,
            ThudoStatusTone.neutral,
            Icons.check_circle_outline_rounded,
          )
        : daysDiff <= 0
        ? (
            '今日开考',
            tokens.danger,
            ThudoStatusTone.danger,
            Icons.priority_high_rounded,
          )
        : daysDiff <= 3
        ? (
            '距开考 $daysDiff 天',
            tokens.danger,
            ThudoStatusTone.danger,
            Icons.alarm_rounded,
          )
        : daysDiff <= 10
        ? (
            '距开考 $daysDiff 天',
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

    final locationText = exam.location.isEmpty ? '地点未提供' : exam.location;
    final secondaryDetails = <String>[
      if (exam.courseCodeText.isNotEmpty) exam.courseCodeText,
      if (exam.instructor != null) '教师 ${exam.instructor}',
      if (exam.headcount != null) '人数 ${exam.headcount}',
    ].join(' · ');

    return ThudoSurface(
      radius: 12,
      leadingAccentColor: countdownColor,
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThudoTearOffDateBadge(
            topLabel: '${exam.month}月',
            dayText: exam.day.toString().padLeft(2, '0'),
            bottomLabel: exam.weekdayLabel,
            accentColor: countdownColor,
            width: 52,
          ),
          const SizedBox(width: 12),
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
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ThudoStatusPill(
                      icon: countdownIcon,
                      label: countdownLabel,
                      tone: countdownTone,
                      variant: !isPast && daysDiff <= 0
                          ? ThudoPillVariant.solid
                          : ThudoPillVariant.tonal,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '${exam.chineseDate} · ${exam.weekdayLabel} · ${exam.timeRange}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        locationText,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                if (secondaryDetails.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    secondaryDetails,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                const SizedBox(height: 7),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (exam.seat != null)
                      ThudoStatusPill(
                        icon: Icons.event_seat_outlined,
                        label: '座位 ${exam.seat}',
                        tone: ThudoStatusTone.info,
                        compact: true,
                      ),
                    if (exam.source == UnifiedExamSource.schedule)
                      const ThudoStatusPill(
                        icon: Icons.calendar_today_outlined,
                        label: '课表',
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
  }
}

class _AllExamsEmptyState extends StatelessWidget {
  const _AllExamsEmptyState({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
    this.actionKey,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.event_note_outlined,
            size: 36,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          _allExamsButton(
            context,
            key: actionKey,
            variant: FButtonVariant.secondary,
            onPress: onAction,
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

class _AllExamsErrorState extends StatelessWidget {
  const _AllExamsErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ThudoSurface(
            radius: 14,
            leadingAccentColor: tokens.danger,
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 36,
                  color: tokens.danger,
                ),
                const SizedBox(height: 10),
                Text(
                  '无法加载考试安排',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                _allExamsButton(
                  context,
                  key: AllExamsView.retryButtonKey,
                  variant: FButtonVariant.primary,
                  onPress: () => unawaited(onRetry()),
                  prefix: const Icon(Icons.refresh_rounded, size: 16),
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _allExamsButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: FButtonSizeVariant.sm,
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

String _mergeExamLocations(String first, String second) {
  final parts = <String>[];
  final seen = <String>{};
  for (final raw in [first, second]) {
    for (final piece in raw.split(RegExp(r'\s*/\s*'))) {
      final trimmed = piece.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        parts.add(trimmed);
      }
    }
  }
  parts.sort();
  return parts.join(' / ');
}

String? _mergeOptionalExamField(String? first, String? second) {
  final merged = _mergeExamLocations(first ?? '', second ?? '');
  return merged.isEmpty ? null : merged;
}
