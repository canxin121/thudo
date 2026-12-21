import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:thudo/core/core.dart';
import 'package:thudo/core/logging/app_logger.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/utils/relative_time.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/data/semester_schedule_repository.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/schedule/schedule_layout.dart';
import 'package:thudo/state/campus_auth_controller.dart'
    show runtimeErrorMessage;
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/core.dart' show ReadPolicy;
import 'package:thukit/learn.dart' as learn_sdk;
import 'schedule_editor.dart';
import '../services/widgets/service_feature_frame.dart';

const AppLogger _scheduleLogger = AppLogger('schedule');
const _defaultCampusSemester = 'auto';
const _weekdays = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const _desktopAxisWidth = 66.0;
const _compactAxisWidth = 30.0;
const _desktopHeaderHeight = 38.0;
const _compactHeaderHeight = 32.0;

/// Header heights for one board. The grid subtracts the same numbers the
/// frozen header consumes, so a fitted board is measured against the space the
/// timeline actually gets. The weekday and its date share one line, so the
/// header only needs room for the taller of the two.
({double header, double allDay}) _scheduleHeaderMetrics(
  BuildContext context, {
  required bool compact,
}) {
  final scaler = MediaQuery.textScalerOf(context);
  final weekdayLine = scaler.scale(compact ? 11 : 14) * 1.2;
  final dateLine = scaler.scale(compact ? 10 : 12) * 1.2 + (compact ? 2 : 4);
  return (
    header: math.max(
      compact ? _compactHeaderHeight : _desktopHeaderHeight,
      math.max(weekdayLine, dateLine) + (compact ? 8 : 16),
    ),
    allDay: math.max(
      compact ? 42.0 : 48.0,
      scaler.scale(compact ? 9 : 12) * 2.6 + 12,
    ),
  );
}

enum _ScheduleMoreAction { manage, exportIcs }

class SemesterSchedulePage extends StatefulWidget {
  const SemesterSchedulePage({
    super.key,
    this.gateway,
    this.onSessionExpired,
    this.onChanged,
    this.onReportLoaded,
    this.onOpenLearnCourse,
    this.onOpenExams,
    this.availableSemesters,
    this.initialSemester,
    this.onSemesterChanged,
  });

  /// Optional [ScheduleWorkspaceGateway] override (primarily for tests).
  /// When omitted or when a legacy gateway object is supplied, the page
  /// resolves [thuKitClientProvider] automatically.
  final Object? gateway;
  final VoidCallback? onSessionExpired;
  final VoidCallback? onChanged;
  final ValueChanged<SemesterScheduleReport>? onReportLoaded;
  final void Function(ScheduleEventModel event, String section)?
  onOpenLearnCourse;
  final VoidCallback? onOpenExams;
  final List<String>? availableSemesters;
  final String? initialSemester;
  final ValueChanged<String>? onSemesterChanged;

  @override
  State<SemesterSchedulePage> createState() => _SemesterSchedulePageState();
}

class _SemesterSchedulePageState extends State<SemesterSchedulePage> {
  late Future<SemesterScheduleModel> _future;
  int _loadGeneration = 0;

  /// The last verified report this page actually rendered. A re-read keeps it
  /// on screen (with an "updating" note) instead of dropping back to the
  /// skeleton, so a cache-first response never blanks a board the user was
  /// already reading.
  SemesterScheduleModel? _report;
  int? _selectedWeek;
  ScheduleWorkspace? _workspace;
  ScheduleWorkspaceGateway? _resolvedGateway;
  late String _selectedSemester;
  bool _switchingSemester = false;
  bool _backgroundRefreshing = false;
  String? _backgroundError;

  Future<ScheduleWorkspaceGateway> _resolveGateway() async {
    final explicit = widget.gateway;
    if (explicit is ScheduleWorkspaceGateway) {
      return explicit;
    }
    final container = _maybeProviderContainer();
    if (container == null) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.unsupported,
        '学期课表暂时无法使用，请重试',
      );
    }
    final client = await container.read(thuKitClientProvider.future);
    return ThuKitScheduleWorkspaceGateway(client);
  }

  bool _canFallbackToReadOnlySchedule(Object error, ReadPolicy? policy) {
    if (policy == ReadPolicy.cacheOnly) return false;
    if (error is UnimplementedError || error is UnsupportedError) return true;
    final failure = error is ThuKitFailure ? error : null;
    if (failure == null) return false;
    // Never swallow auth/session/interaction, network, timeout, rate-limit, or
    // cache-miss errors behind a fallback read.
    const nonFallbackCodes = <String>{
      'session_required',
      'session_expired',
      'unauthenticated',
      'unauthorized',
      'interaction_required',
      'interaction_in_progress',
      'network_unavailable',
      'network_error',
      'timeout',
      'rate_limited',
      'cache_miss',
      'cancelled',
    };
    return !nonFallbackCodes.contains(failure.code);
  }

  void _logScheduleLoadError(Object error, {ReadPolicy? policy}) {
    final failure = error is ThuKitFailure ? error : null;
    if (policy == ReadPolicy.cacheOnly && failure?.isCacheMiss == true) {
      return;
    }
    _scheduleLogger.warn(
      'semester schedule load failed',
      diagnosticId: failure?.diagnosticId,
      fields: <String, Object?>{
        if (failure != null) 'service': failure.service,
        if (failure != null) 'code': failure.code,
        'errorType': error.runtimeType.toString(),
        if (policy != null) 'policy': policy.name,
      },
    );
  }

  Future<SemesterScheduleModel> _load({ReadPolicy? policy}) async {
    final gateway = await _resolveGateway();
    _resolvedGateway = gateway;
    SemesterScheduleModel report;
    try {
      try {
        final workspace = await gateway.loadScheduleWorkspace(policy: policy);
        _workspace = workspace;
        report =
            validateSemesterSchedule(workspace.schedule)
                as SemesterScheduleModel;
      } on UnimplementedError {
        _workspace = null;
        report = await SemesterScheduleRepository(
          gateway: gateway,
        ).load(policy: policy);
      } on UnsupportedError {
        _workspace = null;
        report = await SemesterScheduleRepository(
          gateway: gateway,
        ).load(policy: policy);
      } on Object catch (workspaceError) {
        if (_canFallbackToReadOnlySchedule(workspaceError, policy)) {
          final failure = workspaceError is ThuKitFailure
              ? workspaceError
              : null;
          try {
            report = await SemesterScheduleRepository(
              gateway: gateway,
            ).load(policy: policy);
            _workspace = null;
            _scheduleLogger.warn(
              'schedule workspace unavailable; fell back to read-only semester schedule',
              diagnosticId: failure?.diagnosticId,
              fields: <String, Object?>{
                if (failure != null) 'service': failure.service,
                if (failure != null) 'code': failure.code,
                'errorType': workspaceError.runtimeType.toString(),
              },
            );
          } on Object {
            rethrow;
          }
        } else {
          rethrow;
        }
      }
    } on RegistrarRepositoryException catch (error) {
      _logScheduleLoadError(error, policy: policy);
      if (policy != ReadPolicy.cacheOnly) {
        ServiceRefreshCoordinator.instance.recordFailure('schedule');
      }
      rethrow;
    } on Object catch (error) {
      _logScheduleLoadError(error, policy: policy);
      if (policy != ReadPolicy.cacheOnly) {
        ServiceRefreshCoordinator.instance.recordFailure('schedule');
      }
      throw RegistrarRepositoryException.from(error);
    }
    if (report.source == 'live') {
      ServiceRefreshCoordinator.instance.recordSuccess(
        'schedule',
        at: parseCampusInstant(report.generatedAt),
      );
      ServiceDataSyncBus.instance.notifyUpdated('schedule');
    }
    if (mounted) {
      _report = report;
      widget.onReportLoaded?.call(report);
    }
    return report;
  }

  Future<SemesterScheduleModel> _loadInitial(int generation) async {
    // Phase 1: Instant 0ms local disk cache hydration (CacheOnly).
    SemesterScheduleModel? cached;
    try {
      cached = await _load(policy: ReadPolicy.cacheOnly);
    } on Object {
      cached = null;
    }
    if (cached != null) {
      final cachedAt = parseCampusInstant(cached.generatedAt);
      final shouldRevalidate =
          cached.source != 'live' &&
          (cached.status == 'stale' ||
              ServiceRefreshCoordinator.instance.shouldAutoRefresh(
                'schedule',
                observedAt: cachedAt,
              ));
      if (shouldRevalidate && mounted && generation == _loadGeneration) {
        unawaited(_refreshInBackground(generation));
      }
      return cached;
    }
    // Phase 2: Cache miss — fall back to PreferFreshCache/live load.
    return _load(policy: ReadPolicy.preferFreshCache);
  }

  Future<void> _refreshInBackground(int generation) async {
    if (!mounted || generation != _loadGeneration || _backgroundRefreshing) {
      return;
    }
    setState(() {
      _backgroundRefreshing = true;
      _backgroundError = null;
    });
    try {
      final fresh = await _load(policy: ReadPolicy.refresh);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _report = fresh;
        _future = Future<SemesterScheduleModel>.value(fresh);
        _backgroundRefreshing = false;
        _backgroundError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _backgroundRefreshing = false;
        _backgroundError = registrarErrorMessage(error);
      });
    }
  }

  void _changed(ScheduleWorkspace value) {
    if (!mounted) return;
    final report =
        validateSemesterSchedule(value.schedule) as SemesterScheduleModel;
    setState(() {
      _workspace = value;
      _report = report;
      _future = Future<SemesterScheduleModel>.value(report);
    });
    ServiceDataSyncBus.instance.notifyUpdated('schedule');
    widget.onReportLoaded?.call(report);
    widget.onChanged?.call();
  }

  void _openEvent(ScheduleEventModel event) {
    final workspace = _workspace;
    final gateway = _resolvedGateway;
    if (workspace != null && gateway != null) {
      showEditableScheduleDetails(
        context,
        event: event,
        workspace: workspace,
        gateway: gateway,
        onChanged: _changed,
        onOpenLearnCourse: widget.onOpenLearnCourse,
        onLogin: widget.onSessionExpired,
      );
    } else {
      _showEventDetails(
        context,
        event,
        onOpenLearnCourse: widget.onOpenLearnCourse,
        onOpenExams: widget.onOpenExams,
      );
    }
  }

  ProviderContainer? _maybeProviderContainer() {
    try {
      return ProviderScope.containerOf(context, listen: false);
    } on Object {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    final explicitInitial = widget.initialSemester?.trim();
    if (explicitInitial != null && explicitInitial.isNotEmpty) {
      _selectedSemester = explicitInitial;
    } else {
      final persisted = _maybeProviderContainer()
          ?.read(appSettingsProvider)
          .selectedSemester;
      _selectedSemester = persisted != null && persisted.trim().isNotEmpty
          ? persisted.trim()
          : _defaultCampusSemester;
    }
    _future = _loadInitial(++_loadGeneration);
  }

  List<String> _semesterOptions() {
    final result = <String>[_defaultCampusSemester];
    final provided = widget.availableSemesters;
    if (provided != null && provided.isNotEmpty) {
      for (final item in provided) {
        final trimmed = item.trim();
        if (trimmed.isNotEmpty && !result.contains(trimmed)) {
          result.add(trimmed);
        }
      }
    } else {
      final reportSem = _report?.semester.trim();
      if (reportSem != null &&
          reportSem.isNotEmpty &&
          !result.contains(reportSem)) {
        result.add(reportSem);
      }
      for (final item in _recentTsinghuaSemesters(DateTime.now())) {
        if (!result.contains(item)) {
          result.add(item);
        }
      }
    }
    return result;
  }

  Future<void> _showSemesterSwitcherDialog() async {
    final options = _semesterOptions();
    final picked = await showThudoDialog<String>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final scheme = theme.colorScheme;
        final screen = MediaQuery.sizeOf(dialogContext);
        final dialogWidth = (screen.width - 48).clamp(280.0, 380.0);
        final maxBodyHeight = (screen.height * 0.56).clamp(220.0, 420.0);
        return ThudoDialog(
          key: const ValueKey('schedule-semester-dialog'),
          title: const Text('切换学期'),
          constraints: BoxConstraints(
            minWidth: 280,
            maxWidth: (screen.width - 32).clamp(300.0, 428.0),
          ),
          body: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxBodyHeight),
            child: SizedBox(
              width: dialogWidth,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0) const SizedBox(height: 4),
                      ThudoTile(
                        key: ValueKey<String>(
                          'schedule-semester-option-${options[i]}',
                        ),
                        selected: options[i] == _selectedSemester,
                        title: Text(
                          options[i] == _defaultCampusSemester
                              ? '自动当前学期'
                              : _semesterLabel(options[i]),
                        ),
                        subtitle: options[i] == _defaultCampusSemester
                            ? const Text('由系统自动识别当前教学学期')
                            : Text(
                                options[i],
                                style: const TextStyle(
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                        suffix: options[i] == _selectedSemester
                            ? Icon(
                                Icons.check_rounded,
                                size: 18,
                                color: scheme.primary,
                              )
                            : null,
                        onTap: () =>
                            Navigator.of(dialogContext).pop(options[i]),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            _foruiButton(
              dialogContext,
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
          ],
        );
      },
    );
    if (picked == null || !mounted) return;
    final isDifferentSemester = picked != _selectedSemester;
    if (isDifferentSemester) {
      setState(() {
        _switchingSemester = true;
      });
    }
    final container = _maybeProviderContainer();
    if (container != null) {
      try {
        final client = await container.read(thuKitClientProvider.future);
        await ThuKitFailure.guard(() => client.setSemester(picked));
      } on Object {
        await syncSemesterToRuntimeWithContainer(container, picked);
      }
    }
    if (container != null) {
      await container
          .read(appSettingsProvider.notifier)
          .setSelectedSemester(picked);
    }
    if (!mounted) return;
    setState(() {
      _selectedSemester = picked;
      if (isDifferentSemester) {
        _selectedWeek = null;
      }
    });
    widget.onSemesterChanged?.call(picked);
    _retry(switchingSemester: isDifferentSemester);
  }

  @override
  void didUpdateWidget(covariant SemesterSchedulePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextInitial = widget.initialSemester?.trim();
    if (nextInitial != null &&
        nextInitial.isNotEmpty &&
        nextInitial != oldWidget.initialSemester?.trim()) {
      _selectedSemester = nextInitial;
    }
    if (oldWidget.gateway != widget.gateway) {
      _selectedWeek = null;
      _workspace = null;
      _report = null;
      _switchingSemester = false;
      _future = _loadInitial(++_loadGeneration);
    }
  }

  void _retry({bool switchingSemester = false}) {
    final generation = ++_loadGeneration;
    ServiceRefreshCoordinator.instance.clearBackoff('schedule');
    setState(() {
      _switchingSemester = switchingSemester;
      _backgroundRefreshing = false;
      _backgroundError = null;
      _future = _load(policy: ReadPolicy.refresh).whenComplete(() {
        if (mounted && generation == _loadGeneration && _switchingSemester) {
          setState(() => _switchingSemester = false);
        }
      });
    });
  }

  String _formatIcsTimestamp(String iso) {
    final dt = parseCampusWallTimestamp(iso) ?? DateTime.tryParse(iso);
    if (dt == null) {
      return iso.replaceAll(RegExp(r'[^0-9T]'), '');
    }
    String two(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}${two(dt.month)}${two(dt.day)}T${two(dt.hour)}${two(dt.minute)}${two(dt.second)}';
  }

  String _formatIcsUtcStamp(DateTime instant) {
    final utc = instant.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${utc.year}${two(utc.month)}${two(utc.day)}T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
  }

  String _escapeIcsText(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('\r\n', r'\n')
      .replaceAll('\r', r'\n')
      .replaceAll('\n', r'\n')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,');

  String _buildIcsContent(SemesterScheduleModel schedule) {
    const crlf = '\r\n';
    final dtStamp = _formatIcsUtcStamp(
      parseCampusInstant(schedule.generatedAt) ?? DateTime.now().toUtc(),
    );
    final calName = _escapeIcsText('THUdo ${_semesterLabel(schedule.semester)}');
    final buf = StringBuffer()
      ..write('BEGIN:VCALENDAR$crlf')
      ..write('VERSION:2.0$crlf')
      ..write('PRODID:-//THUdo//Campus Schedule//ZH$crlf')
      ..write('CALSCALE:GREGORIAN$crlf')
      ..write('X-WR-CALNAME:$calName$crlf')
      ..write('X-WR-TIMEZONE:Asia/Shanghai$crlf')
      ..write('BEGIN:VTIMEZONE$crlf')
      ..write('TZID:Asia/Shanghai$crlf')
      ..write('X-LIC-LOCATION:Asia/Shanghai$crlf')
      ..write('BEGIN:STANDARD$crlf')
      ..write('TZOFFSETFROM:+0800$crlf')
      ..write('TZOFFSETTO:+0800$crlf')
      ..write('TZNAME:CST$crlf')
      ..write('DTSTART:19700101T000000$crlf')
      ..write('END:STANDARD$crlf')
      ..write('END:VTIMEZONE$crlf');
    for (final event in schedule.events) {
      final dtStart = _formatIcsTimestamp(event.startsAt);
      final dtEnd = event.endsAt != null && event.endsAt!.trim().isNotEmpty
          ? _formatIcsTimestamp(event.endsAt!)
          : dtStart;
      final uid = event.id.replaceAll(RegExp(r'[\r\n]'), '');
      buf
        ..write('BEGIN:VEVENT$crlf')
        ..write('UID:$uid@thudo.tsinghua.edu.cn$crlf')
        ..write('DTSTAMP:$dtStamp$crlf')
        ..write('SUMMARY:${_escapeIcsText(event.title)}$crlf')
        ..write('DTSTART;TZID=Asia/Shanghai:$dtStart$crlf')
        ..write('DTEND;TZID=Asia/Shanghai:$dtEnd$crlf');
      if (event.location != null && event.location!.trim().isNotEmpty) {
        buf.write('LOCATION:${_escapeIcsText(event.location!.trim())}$crlf');
      }
      if (event.description != null && event.description!.trim().isNotEmpty) {
        buf.write(
          'DESCRIPTION:${_escapeIcsText(event.description!.trim())}$crlf',
        );
      }
      buf.write('END:VEVENT$crlf');
    }
    buf.write('END:VCALENDAR$crlf');
    return buf.toString();
  }

  Future<String> _resolveIcsContent(SemesterScheduleModel schedule) async {
    final container = _maybeProviderContainer();
    if (container != null) {
      try {
        final client = await container.read(thuKitClientProvider.future);
        final inputs = <learn_sdk.LearnIcsEventInput>[
          for (final event in schedule.events)
            learn_sdk.LearnIcsEventInput(
              uid: '${event.id}@thudo.tsinghua.edu.cn',
              summary: event.title,
              startIso: event.startsAt,
              endIso: event.endsAt != null && event.endsAt!.trim().isNotEmpty
                  ? event.endsAt
                  : null,
              location:
                  event.location != null && event.location!.trim().isNotEmpty
                      ? event.location!.trim()
                      : null,
              description: event.description != null &&
                      event.description!.trim().isNotEmpty
                  ? event.description!.trim()
                  : null,
            ),
        ];
        final generated = await ThuKitFailure.guard(
          () => client.learn.buildIcsCalendar(
            calendarName: 'THUdo ${_semesterLabel(schedule.semester)}',
            events: inputs,
          ),
        );
        if (generated.trim().isNotEmpty) {
          return generated;
        }
      } on Object {
        // Fall back to local RFC 5545 serializer when SDK client is unavailable.
      }
    }
    return _buildIcsContent(schedule);
  }

  Future<void> _exportScheduleIcs(SemesterScheduleModel schedule) async {
    final ics = await _resolveIcsContent(schedule);
    if (!mounted) return;
    final suggestedName = 'thudo_schedule_${schedule.semester}.ics';
    final uniqueCourses = schedule.events
        .map((e) => e.title.trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .length;
    final icsKb = (ics.length / 1024).toStringAsFixed(1);
    var showRaw = false;

    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final theme = Theme.of(dialogContext);
          final scheme = theme.colorScheme;
          final screen = MediaQuery.sizeOf(dialogContext);
          final dialogWidth = (screen.width - 48).clamp(300.0, 520.0);
          final maxBodyHeight = (screen.height * 0.68).clamp(240.0, 520.0);
          return ThudoDialog(
            key: const ValueKey<String>('schedule-export-ics-dialog'),
            title: const Text('导出课表 ICS'),
            constraints: BoxConstraints(
              minWidth: 300,
              maxWidth: (screen.width - 32).clamp(300.0, 568.0),
            ),
            body: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxBodyHeight),
              child: SizedBox(
                width: dialogWidth,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ThudoSurface(
                        tone: ThudoSurfaceTone.subtle,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.calendar_month_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _semesterLabel(schedule.semester),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '$icsKb KB',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '共 $uniqueCourses 门课程 · ${schedule.events.length} 条日程安排',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '学期区间：${schedule.firstDay} 至 ${schedule.lastDay}（${schedule.weekCount} 周）',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '支持导入 Apple 日历、Google 日历、Outlook 等标准 iCalendar (.ics) 客户端。',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ThudoEqualRow(
                      children: [
                        _foruiButton(
                          dialogContext,
                          key: const ValueKey<String>(
                            'schedule-ics-toggle-raw',
                          ),
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          expand: true,
                          onPress: () =>
                              setDialogState(() => showRaw = !showRaw),
                          prefix: Icon(
                            showRaw
                                ? Icons.expand_less_rounded
                                : Icons.code_rounded,
                            size: 16,
                          ),
                          child: Text(showRaw ? '收起 ICS 原文' : '查看 / 复制原文'),
                        ),
                      ],
                    ),
                      if (showRaw) ...[
                        const SizedBox(height: 6),
                        ThudoSurface(
                          padding: const EdgeInsets.all(10),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 200),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                ics,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              _foruiButton(
                dialogContext,
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: () => Navigator.of(dialogContext).pop(),
                child: const Text('关闭'),
              ),
              _foruiButton(
                dialogContext,
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: () async {
                  await Clipboard.setData(ClipboardData(text: ics));
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop();
                  if (!mounted) return;
                  showThudoToast(context, '已复制课表 ICS 到剪贴板');
                },
                prefix: const Icon(Icons.copy_rounded, size: 16),
                child: const Text('复制 ICS'),
              ),
              _foruiButton(
                dialogContext,
                key: const ValueKey<String>('schedule-ics-save-file'),
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                onPress: () async {
                  try {
                    final location = await getSaveLocation(
                      suggestedName: suggestedName,
                      acceptedTypeGroups: const [
                        XTypeGroup(label: 'iCalendar', extensions: ['ics']),
                      ],
                    );
                    if (location == null) return;
                    await File(location.path).writeAsString(ics);
                    if (!dialogContext.mounted) return;
                    Navigator.of(dialogContext).pop();
                    if (!mounted) return;
                    showThudoToast(context, '已保存课表文件 $suggestedName');
                  } on Object catch (error) {
                    if (!mounted) return;
                    showThudoToast(
                      context,
                      '保存失败：${runtimeErrorMessage(error)}',
                      isError: true,
                    );
                  }
                },
                prefix: const Icon(Icons.save_alt_rounded, size: 16),
                child: const Text('保存 .ics 文件'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SemesterScheduleModel>(
      future: _future,
      builder: (context, snapshot) {
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        // Keep the last verified report while a re-read is in flight or after
        // it failed; only a first load without any report shows the skeleton.
        final report = snapshot.data ?? _report;
        Widget body() {
          final Widget content;
          if (report == null) {
            if (waiting) {
              content = const KeyedSubtree(
                key: ValueKey<String>('schedule-loading'),
                child: ThudoScheduleGridSkeleton(),
              );
            } else {
              content = KeyedSubtree(
                key: const ValueKey<String>('schedule-error'),
                child: _ScheduleError(
                  error: snapshot.error ?? StateError('学期课表响应未确认'),
                  onRetry: _retry,
                  onSessionExpired: widget.onSessionExpired,
                ),
              );
            }
          } else {
            content = KeyedSubtree(
              key: const ValueKey<String>('schedule-ready'),
              child: _ScheduleReady(
                report: report,
                selectedSemester: _selectedSemester,
                updating: waiting || _backgroundRefreshing,
                switchingSemester: _switchingSemester,
                updateError: snapshot.hasError
                    ? registrarErrorMessage(snapshot.error!)
                    : _backgroundError,
                selectedWeek: _selectedWeek,
                onWeekChanged: (value) => setState(() => _selectedWeek = value),
                onSwitchSemester: _showSemesterSwitcherDialog,
                onRetry: _retry,
                onEventTap: _openEvent,
              ),
            );
          }
          return ThudoAnimatedSwitcher(
            duration: ThudoMotion.normal,
            child: content,
          );
        }

        final isCompact = context.thudoWidth < 640;
        final canEdit = _workspace != null && _resolvedGateway != null;
        final hasReport = snapshot.hasData || _report != null;
        final semesterLabel = _selectedSemester == _defaultCampusSemester
            ? '切换学期'
            : _semesterLabel(_selectedSemester);
        final compactMoreItems = <ThudoMenuItem<_ScheduleMoreAction>>[
          if (canEdit)
            const ThudoMenuItem(
              value: _ScheduleMoreAction.manage,
              label: '课程与安排',
              icon: Icons.manage_search,
            ),
          if (_report != null)
            const ThudoMenuItem(
              value: _ScheduleMoreAction.exportIcs,
              label: '导出课表 ICS',
              icon: Icons.event_note_outlined,
            ),
        ];

        void openManager() => showScheduleManager(
          context,
          workspace: _workspace!,
          gateway: _resolvedGateway!,
          onChanged: _changed,
          onOpenLearnCourse: widget.onOpenLearnCourse,
          onLogin: widget.onSessionExpired,
        );

        void openAddEvent() => editScheduleEvent(
          context,
          workspace: _workspace!,
          gateway: _resolvedGateway!,
          onChanged: _changed,
          selectedWeek: _selectedWeek,
        );

        return ServicePageActions(
          title: const Text('课表'),
          actions: [
            if (isCompact) ...[
              ThudoIconButton(
                key: const ValueKey('schedule-semester-switcher'),
                tooltip: _selectedSemester == _defaultCampusSemester
                    ? '切换学期'
                    : '切换学期（$semesterLabel）',
                icon: const Icon(Icons.calendar_month_outlined, size: 19),
                onPressed: _showSemesterSwitcherDialog,
              ),
              if (canEdit)
                ThudoIconButton(
                  tooltip: '添加课程安排',
                  icon: const Icon(Icons.add),
                  onPressed: openAddEvent,
                ),
              if (hasReport)
                ThudoIconButton(
                  tooltip: waiting ? '正在更新课表' : '刷新课表',
                  onPressed: waiting ? null : _retry,
                  icon: waiting
                      ? const ThudoActivityIndicator(size: 18)
                      : const Icon(Icons.refresh_rounded),
                ),
              if (compactMoreItems.isNotEmpty)
                ThudoPopoverMenu<_ScheduleMoreAction>(
                  key: const ValueKey('schedule-more-menu'),
                  tooltip: '更多课表操作',
                  icon: Icons.more_horiz,
                  items: compactMoreItems,
                  onSelected: (action) {
                    switch (action) {
                      case _ScheduleMoreAction.manage:
                        if (canEdit) openManager();
                      case _ScheduleMoreAction.exportIcs:
                        if (_report != null) _exportScheduleIcs(_report!);
                    }
                  },
                ),
            ] else ...[
              _foruiButton(
                context,
                key: const ValueKey('schedule-semester-switcher'),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: _showSemesterSwitcherDialog,
                prefix: const Icon(Icons.calendar_month_outlined, size: 16),
                child: Text(semesterLabel),
              ),
              if (canEdit) ...[
                ThudoIconButton(
                  tooltip: '课程与安排',
                  icon: const Icon(Icons.manage_search),
                  onPressed: openManager,
                ),
                ThudoIconButton(
                  tooltip: '添加课程安排',
                  icon: const Icon(Icons.add),
                  onPressed: openAddEvent,
                ),
              ],
              if (_report != null)
                ThudoIconButton(
                  tooltip: '导出课表 ICS',
                  icon: const Icon(Icons.event_note_outlined),
                  onPressed: () => _exportScheduleIcs(_report!),
                ),
              if (hasReport)
                ThudoIconButton(
                  tooltip: waiting ? '正在更新课表' : '刷新课表',
                  onPressed: waiting ? null : _retry,
                  icon: waiting
                      ? const ThudoActivityIndicator(size: 18)
                      : const Icon(Icons.refresh_rounded),
                ),
            ],
          ],
          child: body(),
        );
      },
    );
  }
}

class _ScheduleError extends StatelessWidget {
  const _ScheduleError({
    required this.error,
    required this.onRetry,
    required this.onSessionExpired,
  });

  final Object error;
  final VoidCallback onRetry;
  final VoidCallback? onSessionExpired;

  @override
  Widget build(BuildContext context) {
    final exception = error is RegistrarRepositoryException
        ? error as RegistrarRepositoryException
        : RegistrarRepositoryException.from(error);
    final needsSession = exception.isSessionExpired;
    final needsInteraction = exception.isInteractionRequired;
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: ThudoSpacing.screen,
          child: ThudoSurface(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  needsSession
                      ? Icons.lock_clock_outlined
                      : needsInteraction
                      ? Icons.verified_user_outlined
                      : Icons.cloud_off_outlined,
                  size: 42,
                  color: (needsSession || needsInteraction)
                      ? scheme.tertiary
                      : scheme.error,
                ),
                const SizedBox(height: 14),
                Text(
                  needsSession
                      ? '登录后查看课表'
                      : needsInteraction
                      ? '需要完成安全验证'
                      : '课表暂时无法显示',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                if (!needsSession)
                  Text(
                    exception.userMessage,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                const SizedBox(height: 20),
                ThudoEqualRow(
                  spacing: 10,
                  runSpacing: 8,
                  minItemWidth: 120,
                  children: [
                    if (!needsSession || onSessionExpired == null)
                      _foruiButton(
                        context,
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        expand: true,
                        onPress: onRetry,
                        child: const Text('重试'),
                      ),
                    if ((needsSession || needsInteraction) &&
                        onSessionExpired != null)
                      _foruiButton(
                        context,
                        variant: FButtonVariant.primary,
                        size: FButtonSizeVariant.sm,
                        expand: true,
                        onPress: onSessionExpired,
                        child: Text(needsInteraction ? '前往验证' : '登录'),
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

class _ScheduleReady extends StatefulWidget {
  const _ScheduleReady({
    required this.report,
    required this.selectedSemester,
    required this.selectedWeek,
    required this.onWeekChanged,
    required this.onSwitchSemester,
    required this.onRetry,
    required this.onEventTap,
    this.updating = false,
    this.switchingSemester = false,
    this.updateError,
  });

  final SemesterScheduleModel report;
  final String selectedSemester;
  final int? selectedWeek;
  final ValueChanged<int> onWeekChanged;
  final VoidCallback onSwitchSemester;
  final VoidCallback onRetry;
  final ValueChanged<ScheduleEventModel> onEventTap;

  /// True while this board is being re-read; the board itself stays visible.
  final bool updating;
  final bool switchingSemester;
  final String? updateError;

  @override
  State<_ScheduleReady> createState() => _ScheduleReadyState();
}

class _ScheduleReadyState extends State<_ScheduleReady> {
  late final PageController _pageController;
  late int _week;
  bool _programmaticAnimating = false;
  int _pageAnimationToken = 0;

  @override
  void initState() {
    super.initState();
    _week = _clampWeek(
      widget.selectedWeek ?? widget.report.currentWeek,
      widget.report,
    );
    _pageController = PageController(initialPage: _week - 1);
    AppNavigationBus.instance.pushPageKeyHandler(_handlePageKey);
  }

  @override
  void didUpdateWidget(covariant _ScheduleReady oldWidget) {
    super.didUpdateWidget(oldWidget);
    final requested = widget.selectedWeek;
    if (requested != null && requested != _week) {
      _week = _clampWeek(requested, widget.report);
      if (_pageController.hasClients) {
        _pageController.jumpToPage(_week - 1);
      }
    }
    if (oldWidget.report.generatedAt != widget.report.generatedAt ||
        oldWidget.report.weekCount != widget.report.weekCount) {
      _week = _clampWeek(
        widget.selectedWeek ?? widget.report.currentWeek,
        widget.report,
      );
      if (_pageController.hasClients) {
        _pageController.jumpToPage(_week - 1);
      }
    }
  }

  @override
  void dispose() {
    AppNavigationBus.instance.removePageKeyHandler(_handlePageKey);
    _pageController.dispose();
    super.dispose();
  }

  bool _handlePageKey(KeyEvent event) {
    if (!mounted || !TickerMode.valuesOf(context).enabled) {
      return false;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed) {
      return false;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      if (_week > 1) {
        _setWeek(_week - 1);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      if (_week < widget.report.weekCount) {
        _setWeek(_week + 1);
      }
      return true;
    }
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.home || key == LogicalKeyboardKey.keyT)) {
      _setWeek(widget.report.currentWeek);
      return true;
    }
    return false;
  }

  void _setWeek(int value) {
    final week = _clampWeek(value, widget.report);
    final previousWeek = _week;
    if (_week != week) setState(() => _week = week);
    widget.onWeekChanged(week);
    if (!_pageController.hasClients) return;
    final targetPage = week - 1;
    final currentPage = _pageController.page?.round() ?? (previousWeek - 1);
    if (currentPage == targetPage) return;
    final duration = ThudoMotion.durationOf(context, ThudoMotion.medium);
    if (duration == Duration.zero) {
      _pageController.jumpToPage(targetPage);
      return;
    }
    final distance = (targetPage - currentPage).abs();
    final token = ++_pageAnimationToken;
    _programmaticAnimating = true;
    if (distance > 3) {
      final preJumpPage = targetPage > currentPage
          ? targetPage - 1
          : targetPage + 1;
      _pageController.jumpToPage(preJumpPage);
    }
    unawaited(
      _pageController
          .animateToPage(
            targetPage,
            duration: duration,
            curve: ThudoMotion.standard,
          )
          .whenComplete(() {
            if (mounted && token == _pageAnimationToken) {
              _programmaticAnimating = false;
            }
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final firstDay = campusWallDate(widget.report.firstDay);
    final lastDay = campusWallDate(widget.report.lastDay);
    if (firstDay == null || lastDay == null) {
      return _ScheduleError(
        error: const FormatException('学期课表日期未确认'),
        onRetry: widget.onRetry,
        onSessionExpired: null,
      );
    }

    final week = _clampWeek(_week, widget.report);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ServicePageScope.toolbarOf(context) != null)
                Builder(
                  builder: (context) {
                    final updatedAt = parseCampusInstant(
                      widget.report.generatedAt,
                    );
                    final ageText = updatedAt == null
                        ? ''
                        : ' · ${formatRelativeCacheAge(updatedAt)}更新';
                    return ServiceReadMetadata(
                      label:
                          '${_semesterLabel(widget.selectedSemester == _defaultCampusSemester ? widget.report.semester : widget.selectedSemester)} · '
                          '${widget.report.stage == 'graduate' ? '研究生' : '本科生'} · '
                          '${widget.report.source == 'cache' ? '本地缓存' : '在线课表'}'
                          '$ageText'
                          '${widget.updating ? ' · 正在更新' : ''}',
                      error: widget.updateError ?? widget.report.error,
                    );
                  },
                ),
              ThudoAnimatedReveal(
                visible: widget.updating || widget.updateError != null,
                child: _ScheduleUpdateNotice(
                  updating: widget.updating,
                  error: widget.updateError,
                ),
              ),
              ThudoFixedProgressSlot(
                active: widget.updating || widget.switchingSemester,
              ),
              _ScheduleWeekStrip(
                report: widget.report,
                week: week,
                onSelected: _setWeek,
                onSwitchSemester: ServicePageScope.toolbarOf(context) == null
                    ? widget.onSwitchSemester
                    : null,
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ThudoStaleOverlay(
                  stale: widget.switchingSemester,
                  staleOpacity: 0.9,
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: widget.report.weekCount,
                    onPageChanged: (index) {
                      if (_programmaticAnimating) return;
                      setState(() => _week = index + 1);
                      widget.onWeekChanged(index + 1);
                    },
                    itemBuilder: (context, index) {
                      final pageWeek = index + 1;
                      final pageStart = firstDay.add(
                        Duration(days: (pageWeek - 1) * 7),
                      );
                      final pageEnd = _minDate(
                        lastDay,
                        pageStart.add(const Duration(days: 6)),
                      );
                      return _ScheduleWeekPage(
                        days: [
                          for (var day = 0; day < 7; day++)
                            pageStart.add(Duration(days: day)),
                        ],
                        firstDay: firstDay,
                        lastDay: lastDay,
                        events: _eventsForWeek(
                          widget.report.events,
                          pageStart,
                          pageEnd,
                        ),
                        onEventTap: widget.onEventTap,
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One slim line above the board.  It reports a re-read in progress, or a
/// re-read that failed while the previous verified board stays on screen.
class _ScheduleUpdateNotice extends StatelessWidget {
  const _ScheduleUpdateNotice({required this.updating, this.error});

  final bool updating;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final message = updating ? '正在更新课表' : '更新未完成，正在显示上次读取的课表';
    return Semantics(
      container: true,
      liveRegion: true,
      label: error == null ? message : '$message。$error',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            if (updating)
              const ThudoActivityIndicator(size: 13)
            else
              Icon(Icons.error_outline, size: 15, color: scheme.error),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                message,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: updating ? scheme.onSurfaceVariant : scheme.error,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The strip and the board use the same semester report and selected week.
/// Only this week selector scrolls horizontally; every board fits seven days.
class _ScheduleWeekStrip extends StatefulWidget {
  const _ScheduleWeekStrip({
    required this.report,
    required this.week,
    required this.onSelected,
    this.onSwitchSemester,
  });

  final SemesterScheduleModel report;
  final int week;
  final ValueChanged<int> onSelected;
  final VoidCallback? onSwitchSemester;

  @override
  State<_ScheduleWeekStrip> createState() => _ScheduleWeekStripState();
}

class _ScheduleWeekStripState extends State<_ScheduleWeekStrip> {
  static const _itemExtent = 72.0;
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _revealSelected(animate: false);
  }

  @override
  void didUpdateWidget(covariant _ScheduleWeekStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.week != widget.week || oldWidget.report != widget.report) {
      _revealSelected(animate: true);
    }
  }

  void _revealSelected({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final position = _controller.position;
      final left = (widget.week - 1) * _itemExtent;
      final right = left + _itemExtent;
      if (left >= position.pixels &&
          right <= position.pixels + position.viewportDimension) {
        return;
      }
      final target = (left - (position.viewportDimension - _itemExtent) / 2)
          .clamp(0.0, position.maxScrollExtent);
      final duration = animate
          ? ThudoMotion.durationOf(context, const Duration(milliseconds: 240))
          : Duration.zero;
      if (duration == Duration.zero) {
        _controller.jumpTo(target);
      } else {
        unawaited(
          _controller.animateTo(
            target,
            duration: duration,
            curve: ThudoMotion.standard,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final first = campusWallDate(widget.report.firstDay)!;
    final labelHeight = MediaQuery.textScalerOf(context).scale(12) * 1.3;
    return SizedBox(
      key: const ValueKey('schedule-week-strip'),
      height: 48 + labelHeight,
      child: Row(
        children: [
          _arrow(
            '上一周',
            Icons.chevron_left_rounded,
            widget.week > 1 ? () => widget.onSelected(widget.week - 1) : null,
          ),
          Expanded(
            child: ListView.builder(
              controller: _controller,
              scrollDirection: Axis.horizontal,
              itemExtent: _itemExtent,
              itemCount: widget.report.weekCount,
              itemBuilder: (context, index) {
                final start = first.add(Duration(days: index * 7));
                final end = start.add(const Duration(days: 6));
                final events = _eventsForWeek(widget.report.events, start, end);
                final selected = index + 1 == widget.week;
                final current = index + 1 == widget.report.currentWeek;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Semantics(
                    button: true,
                    selected: selected,
                    label:
                        '第 ${index + 1} 周，${events.length} 项安排'
                        '${current ? '，本周' : ''}',
                    child: Tooltip(
                      message:
                          '${_semesterLabel(widget.report.semester)} · '
                          '${_dateRangeLabel(start, end)}'
                          '${current ? ' · 本周' : ''}',
                      child: AnimatedContainer(
                        duration: ThudoMotion.durationOf(
                          context,
                          ThudoMotion.fast,
                        ),
                        curve: ThudoMotion.standard,
                        decoration: BoxDecoration(
                          color: selected
                              ? scheme.primaryContainer
                              : current
                              ? scheme.primary.withValues(alpha: 0.08)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: current
                              ? Border.all(
                                  color: selected
                                      ? scheme.primary
                                      : scheme.primary.withValues(alpha: 0.65),
                                  width: 1.5,
                                )
                              : null,
                        ),
                        child: ThudoTappable(
                          key: ValueKey('schedule-week-${index + 1}'),
                          onTap: () => widget.onSelected(index + 1),
                          child: Padding(
                            padding: const EdgeInsets.all(5),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        '第 ${index + 1} 周',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: selected || current
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: selected
                                              ? scheme.onPrimaryContainer
                                              : current
                                              ? scheme.primary
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    if (current) ...[
                                      const SizedBox(width: 3),
                                      Container(
                                        key: const ValueKey<String>(
                                          'schedule-current-week-badge',
                                        ),
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? scheme.onPrimaryContainer
                                              : scheme.primary,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Expanded(
                                  child: CustomPaint(
                                    key: ValueKey(
                                      'schedule-week-preview-${index + 1}',
                                    ),
                                    size: const Size(
                                      double.infinity,
                                      double.infinity,
                                    ),
                                    painter: _WeekPreviewPainter(
                                      occupancy: scheduleWeekOccupancy(
                                        events,
                                        start,
                                      ),
                                      active: selected
                                          ? scheme.onPrimaryContainer
                                          : scheme.primary,
                                      vacant: scheme.outlineVariant.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          _arrow(
            '下一周',
            Icons.chevron_right_rounded,
            widget.week < widget.report.weekCount
                ? () => widget.onSelected(widget.week + 1)
                : null,
          ),
          if (widget.week != widget.report.currentWeek)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Tooltip(
                message: '回到本周',
                child: _foruiButton(
                  context,
                  key: const ValueKey<String>('schedule-back-to-current-week'),
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: () => widget.onSelected(widget.report.currentWeek),
                  prefix: const Icon(Icons.today_outlined, size: 15),
                  child: const Text('回到本周'),
                ),
              ),
            ),
          if (widget.onSwitchSemester != null)
            ThudoIconButton(
              key: const ValueKey('schedule-semester-switcher'),
              tooltip: '切换学期',
              onPressed: widget.onSwitchSemester,
              icon: const Icon(Icons.calendar_month_outlined, size: 19),
            ),
        ],
      ),
    );
  }

  Widget _arrow(String label, IconData icon, VoidCallback? onPressed) =>
      ThudoIconButton(
        tooltip: label,
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
      );
}

class _WeekPreviewPainter extends CustomPainter {
  const _WeekPreviewPainter({
    required this.occupancy,
    required this.active,
    required this.vacant,
  });
  final List<bool> occupancy;
  final Color active;
  final Color vacant;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final width = size.width / 7;
    final height = size.height / 5;
    for (var row = 0; row < 5; row++) {
      for (var day = 0; day < 7; day++) {
        paint.color = occupancy[row * 7 + day] ? active : vacant;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              day * width + 0.8,
              row * height + 0.8,
              math.max(0, width - 1.6),
              math.max(0, height - 1.6),
            ),
            const Radius.circular(1.2),
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WeekPreviewPainter oldDelegate) =>
      oldDelegate.occupancy != occupancy ||
      oldDelegate.active != active ||
      oldDelegate.vacant != vacant;
}

class _ScheduleBadge extends StatelessWidget {
  const _ScheduleBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final background = Color.lerp(
      Theme.of(context).colorScheme.surface,
      color,
      0.12,
    )!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: ThudoRadius.pillRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _ScheduleWeekPage extends StatelessWidget {
  const _ScheduleWeekPage({
    required this.days,
    required this.firstDay,
    required this.lastDay,
    required this.events,
    required this.onEventTap,
  });

  final List<DateTime> days;
  final DateTime firstDay;
  final DateTime lastDay;
  final List<ScheduleEventModel> events;
  final ValueChanged<ScheduleEventModel> onEventTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (events.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: ThudoRadius.medium,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.event_available_outlined,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 9),
                  Text(
                    '本周暂无课程安排',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: _ScheduleGrid(
            days: days,
            firstDay: firstDay,
            lastDay: lastDay,
            events: events,
            onEventTap: onEventTap,
          ),
        ),
      ],
    );
  }
}

class _ScheduleGrid extends StatefulWidget {
  const _ScheduleGrid({
    required this.days,
    required this.firstDay,
    required this.lastDay,
    required this.events,
    required this.onEventTap,
  });

  final List<DateTime> days;
  final DateTime firstDay;
  final DateTime lastDay;
  final List<ScheduleEventModel> events;
  final ValueChanged<ScheduleEventModel> onEventTap;

  @override
  State<_ScheduleGrid> createState() => _ScheduleGridState();
}

class _ScheduleGridState extends State<_ScheduleGrid> {
  final _bodyVerticalController = ScrollController();

  @override
  void dispose() {
    _bodyVerticalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timedEvents = widget.events.where((event) => !event.allDay).toList();
    final allDayEvents = widget.events.where((event) => event.allDay).toList();
    final hasEarly = timedEvents.any((event) {
      final start = campusWallDateTime(event.startsAt);
      final end = event.endsAt == null
          ? null
          : campusWallDateTime(event.endsAt!);
      return start != null &&
          end != null &&
          (start.hour < 7 || !DateUtils.isSameDay(start, end));
    });
    final scaler = MediaQuery.textScalerOf(context);
    final periodHeight = math.max(
      schedulePeriodHeight,
      scaler.scale(14) * 1.3 + scaler.scale(11) * 2.4 + 12,
    );
    final grouped = <int, List<ScheduleEventModel>>{
      for (var i = 0; i < widget.days.length; i++)
        i: timedEvents
            .where((event) => scheduleEventOverlapsDay(event, widget.days[i]))
            .toList(),
    };
    final allDayGrouped = <int, List<ScheduleEventModel>>{
      for (var i = 0; i < widget.days.length; i++)
        i: allDayEvents
            .where((event) => scheduleEventOverlapsDay(event, widget.days[i]))
            .toList(),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 620;
        final timeLabel = TextPainter(
          text: TextSpan(
            text: '00:00',
            style: TextStyle(fontSize: compact ? 8 : 11),
          ),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: Directionality.of(context),
        )..layout();
        final axisWidth = math.max(
          compact ? _compactAxisWidth : _desktopAxisWidth,
          timeLabel.width.ceilToDouble() + 6,
        );
        timeLabel.dispose();
        final dayWidth = (constraints.maxWidth - axisWidth) / 7;
        final bodyWidth = dayWidth * widget.days.length;
        final hasAllDay = allDayEvents.isNotEmpty;

        // A viewport tall enough for the whole day shows it without scrolling;
        // a shorter one scales every row down until the period rows reach their
        // readable floor, and only then keeps the vertical scroll.
        final natural = buildScheduleBoardLayout(
          firstMinute: hasEarly ? 0 : 420,
          periodHeight: periodHeight,
        );
        final header = _scheduleHeaderMetrics(context, compact: compact);
        final timelineHeight =
            constraints.maxHeight -
            header.header -
            (hasAllDay ? header.allDay : 0);
        final scale = fitScheduleBoardScale(
          natural,
          timelineHeight,
          periodHeight: periodHeight,
          minimumPeriodHeight: scheduleMinimumPeriodHeight(
            scaler,
            naturalPeriodHeight: periodHeight,
          ),
        );
        final layout = natural.scaled(scale);
        final boardHeight =
            timelineHeight > 0 && (layout.height - timelineHeight).abs() < 0.01
            ? timelineHeight
            : layout.height;
        final axis = ScheduleAxisType.forPeriodHeight(
          layout.periodRowHeight,
          maxNumberSize: compact ? 12 : 14,
          maxTimeSize: compact ? 8 : 11,
        );
        final minimumEventHeight = math.max(18.0, 30 * scale);
        final dayLayouts = <List<PlacedScheduleEvent>>[
          for (var index = 0; index < widget.days.length; index++)
            placeScheduleEvents(
              layout,
              grouped[index]!,
              day: widget.days[index],
              minimumEventHeight: minimumEventHeight,
            ),
        ];

        return ClipRRect(
          borderRadius: ThudoRadius.large,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: ThudoRadius.large,
            ),
            child: Column(
              children: [
                _FrozenScheduleHeader(
                  days: widget.days,
                  firstDay: widget.firstDay,
                  lastDay: widget.lastDay,
                  allDayGrouped: allDayGrouped,
                  hasAllDay: hasAllDay,
                  axisWidth: axisWidth,
                  dayWidth: dayWidth,
                  bodyWidth: bodyWidth,
                  compact: compact,
                  onEventTap: widget.onEventTap,
                ),
                Expanded(
                  child: Scrollbar(
                    controller: _bodyVerticalController,
                    // The fitted board already shows the whole day, so a thumb
                    // would only claim there is more to scroll.
                    thumbVisibility: !compact && boardHeight > timelineHeight,
                    child: SingleChildScrollView(
                      key: const ValueKey('schedule-grid-vertical-scroll'),
                      controller: _bodyVerticalController,
                      primary: false,
                      child: SizedBox(
                        height: boardHeight,
                        child: Row(
                          children: [
                            SizedBox(
                              width: axisWidth,
                              child: _ScheduleTimeAxis(
                                rows: layout.rows,
                                axis: axis,
                              ),
                            ),
                            SizedBox(
                              width: bodyWidth,
                              child: _ScheduleGridBody(
                                layout: layout,
                                days: widget.days,
                                firstDay: widget.firstDay,
                                lastDay: widget.lastDay,
                                dayWidth: dayWidth,
                                dayLayouts: dayLayouts,
                                minimumEventHeight: minimumEventHeight,
                                onEventTap: widget.onEventTap,
                                compact: compact,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FrozenScheduleHeader extends StatelessWidget {
  const _FrozenScheduleHeader({
    required this.days,
    required this.firstDay,
    required this.lastDay,
    required this.allDayGrouped,
    required this.hasAllDay,
    required this.axisWidth,
    required this.dayWidth,
    required this.bodyWidth,
    required this.compact,
    required this.onEventTap,
  });

  final List<DateTime> days;
  final DateTime firstDay;
  final DateTime lastDay;
  final Map<int, List<ScheduleEventModel>> allDayGrouped;
  final bool hasAllDay;
  final double axisWidth;
  final double dayWidth;
  final double bodyWidth;
  final bool compact;
  final ValueChanged<ScheduleEventModel> onEventTap;

  @override
  Widget build(BuildContext context) {
    final header = _scheduleHeaderMetrics(context, compact: compact);
    final headerHeight = header.header;
    final allDayHeight = header.allDay;
    return SizedBox(
      height: headerHeight + (hasAllDay ? allDayHeight : 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: axisWidth,
            child: Column(
              children: [
                SizedBox(
                  height: headerHeight,
                  child: Center(child: Icon(Icons.schedule_outlined, size: 19)),
                ),
                if (hasAllDay)
                  Expanded(
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerLow,
                        border: Border(
                          top: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                      child: Text(
                        '全天',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontSize: compact ? 10 : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: headerHeight,
                  child: Row(
                    children: [
                      for (final day in days)
                        Expanded(
                          child: _DayHeader(
                            day: day,
                            active:
                                !day.isBefore(firstDay) &&
                                !day.isAfter(lastDay),
                            compact: compact,
                          ),
                        ),
                    ],
                  ),
                ),
                if (hasAllDay)
                  SizedBox(
                    height: allDayHeight,
                    child: Row(
                      children: [
                        for (var index = 0; index < days.length; index++)
                          Expanded(
                            child: _AllDayCell(
                              events: allDayGrouped[index] ?? const [],
                              onEventTap: onEventTap,
                              compact: compact,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.day,
    required this.active,
    required this.compact,
  });

  final DateTime day;
  final bool active;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    final isToday =
        active && DateUtils.isSameDay(campusWallTime(DateTime.now()), day);
    final foreground = !active
        ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
        : isToday
        ? scheme.primary
        : scheme.onSurface;
    final weekdayStyle = theme.textTheme.labelLarge?.copyWith(
      color: foreground,
      fontWeight: FontWeight.w700,
      fontSize: compact ? 11 : 14,
      height: 1.2,
    );
    final dateStyle = theme.textTheme.bodySmall?.copyWith(
      color: isToday ? scheme.onPrimary : foreground.withValues(alpha: 0.72),
      fontSize: compact ? 10 : 12,
      height: 1.2,
      fontWeight: isToday ? FontWeight.w700 : null,
    );

    // One line per day: the weekday and its date sit side by side so the
    // header stays short and leaves the height to the timetable itself. The
    // fullest date that still fits the column is used, so a narrow column
    // shows the day of month instead of truncating "10/19" to "1…". When even
    // that pair needs more than a slight shrink, the date is dropped rather
    // than rendered illegibly small.
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = math.max(
          0.0,
          constraints.maxWidth - (compact ? 6 : 12),
        );
        double measure(String text, TextStyle? style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textScaler: scaler,
            textDirection: Directionality.of(context),
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }

        final weekdayWidth = measure(_weekdays[day.weekday - 1], weekdayStyle);
        final gap = compact ? 2.0 : 4.0;
        String? date;
        var pillPadding = 0.0;
        for (final candidate in [
          if (!compact) '${day.month}/${day.day}',
          '${day.day}',
        ]) {
          final horizontal = candidate.contains('/') ? 6.0 : 3.0;
          final needed =
              weekdayWidth +
              gap +
              horizontal * 2 +
              measure(candidate, dateStyle);
          // A pair that only needs a slight shrink still reads well; past
          // that, keep the weekday at full size without its date.
          if (needed <= available || needed * 0.75 <= available) {
            date = candidate;
            pillPadding = horizontal;
            break;
          }
        }

        return Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 6),
          decoration: BoxDecoration(
            color: !active
                ? scheme.surfaceContainerLow.withValues(alpha: 0.65)
                : isToday
                ? scheme.primaryContainer.withValues(alpha: 0.55)
                : scheme.surfaceContainerLow,
            border: Border(
              left: BorderSide(color: scheme.outlineVariant),
              bottom: BorderSide(color: scheme.outlineVariant),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _weekdays[day.weekday - 1],
                  maxLines: 1,
                  style: weekdayStyle,
                ),
                if (date != null) ...[
                  SizedBox(width: gap),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: isToday ? scheme.primary : Colors.transparent,
                      borderRadius: ThudoRadius.pillRadius,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: pillPadding,
                        vertical: compact ? 1 : 2,
                      ),
                      child: Text(date, maxLines: 1, style: dateStyle),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AllDayCell extends StatelessWidget {
  const _AllDayCell({
    required this.events,
    required this.onEventTap,
    required this.compact,
  });

  final List<ScheduleEventModel> events;
  final ValueChanged<ScheduleEventModel> onEventTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          left: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: events.isEmpty
          ? const SizedBox.shrink()
          : ThudoTappable(
              onTap: () async {
                if (events.length == 1) {
                  onEventTap(events.single);
                  return;
                }
                final event = await showThudoDialog<ScheduleEventModel>(
                  context: context,
                  builder: (dialogContext) => Dialog(
                    insetPadding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 440,
                        maxHeight: 480,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '全天日程',
                                    style: Theme.of(
                                      dialogContext,
                                    ).textTheme.titleMedium,
                                  ),
                                ),
                                ThudoIconButton(
                                  tooltip: '关闭',
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(),
                                  icon: const Icon(Icons.close, size: 20),
                                ),
                              ],
                            ),
                          ),
                          const ThudoDivider(),
                          Flexible(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                for (final item in events)
                                  ThudoTile(
                                    title: Text(item.title),
                                    subtitle: item.location == null
                                        ? null
                                        : Text(item.location!),
                                    onTap: () =>
                                        Navigator.of(dialogContext).pop(item),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
                if (event != null) onEventTap(event);
              },
              child: Tooltip(
                message: events.map((event) => event.title).join('、'),
                child: Text(
                  events.length == 1
                      ? events.single.title
                      : '${events.length} 项全天安排',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 9 : 12,
                    color: scheme.primary,
                  ),
                ),
              ),
            ),
    );
  }
}

class _ScheduleTimeAxis extends StatelessWidget {
  const _ScheduleTimeAxis({required this.rows, required this.axis});

  final List<ScheduleTimelineRow> rows;
  final ScheduleAxisType axis;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final row in rows)
          if (row.height > 0)
            Positioned(
              top: row.top,
              left: 0,
              right: 0,
              height: row.height,
              child: _TimeAxisRow(
                row: row,
                color: scheme.onSurfaceVariant,
                axis: axis,
              ),
            ),
        Positioned(
          top: 0,
          right: 0,
          bottom: 0,
          width: 1,
          child: ColoredBox(color: scheme.outlineVariant),
        ),
        Positioned(
          right: 4,
          bottom: 3,
          child: Text(
            '24:00',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
              fontSize: 9,
            ),
          ),
        ),
      ],
    );
  }
}

class _TimeAxisRow extends StatelessWidget {
  const _TimeAxisRow({
    required this.row,
    required this.color,
    required this.axis,
  });

  final ScheduleTimelineRow row;
  final Color color;
  final ScheduleAxisType axis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (row.kind != ScheduleTimelineKind.period) {
      return const SizedBox.shrink();
    }
    // A fitted board shrinks the rows; drop the times the row can no longer
    // hold instead of clipping them into the neighbouring period.
    final scaler = MediaQuery.textScalerOf(context);
    return Padding(
      padding: EdgeInsets.only(top: axis.padding),
      child: Column(
        children: [
          Text(
            '${row.period}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: axis.numberSize,
              height: 1.2,
            ),
          ),
          if (axis.showsStart(row.height, scaler)) ...[
            const SizedBox(height: 2),
            Text(
              _formatMinute(row.beginMinute),
              style: theme.textTheme.labelSmall?.copyWith(
                color: color.withValues(alpha: 0.72),
                fontSize: axis.timeSize,
                height: 1.2,
              ),
            ),
          ],
          if (axis.showsEnd(row.height, scaler))
            Text(
              _formatMinute(row.endMinute),
              style: theme.textTheme.labelSmall?.copyWith(
                color: color.withValues(alpha: 0.55),
                fontSize: axis.timeSize,
                height: 1.2,
              ),
            ),
        ],
      ),
    );
  }
}

class _ScheduleGridBody extends StatelessWidget {
  const _ScheduleGridBody({
    required this.layout,
    required this.days,
    required this.firstDay,
    required this.lastDay,
    required this.dayWidth,
    required this.dayLayouts,
    required this.minimumEventHeight,
    required this.onEventTap,
    required this.compact,
  });

  final ScheduleBoardLayout layout;
  final List<DateTime> days;
  final DateTime firstDay;
  final DateTime lastDay;
  final double dayWidth;
  final List<List<PlacedScheduleEvent>> dayLayouts;
  final double minimumEventHeight;
  final ValueChanged<ScheduleEventModel> onEventTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final todayIndex = days.indexWhere(
      (day) => DateUtils.isSameDay(day, campusWallTime(DateTime.now())),
    );
    final now = campusWallTime(DateTime.now());
    final currentMinute = now.hour * 60 + now.minute;
    final todayIsInSemester =
        todayIndex >= 0 &&
        !days[todayIndex].isBefore(firstDay) &&
        !days[todayIndex].isAfter(lastDay);
    final showCurrentTime =
        todayIsInSemester &&
        currentMinute >= layout.rows.first.beginMinute &&
        currentMinute <= layout.rows.last.endMinute;
    final currentTimeTop = showCurrentTime
        ? layout.offsetForMinute(currentMinute)
        : 0.0;
    final inactiveDays = <int>{
      for (var index = 0; index < days.length; index++)
        if (days[index].isBefore(firstDay) || days[index].isAfter(lastDay))
          index,
    };
    final width = dayWidth * days.length;
    return CustomPaint(
      painter: _ScheduleGridPainter(
        rows: layout.rows,
        dayCount: days.length,
        dayWidth: dayWidth,
        scheme: scheme,
        todayIndex: todayIndex,
        inactiveDays: inactiveDays,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final row in layout.rows)
            if (row.label != null && row.kind != ScheduleTimelineKind.period)
              Positioned(
                top: row.top + 4,
                left: 6,
                right: 6,
                height: 16,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Text(
                      row.label!,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.62),
                        fontSize: compact ? 8 : 10,
                      ),
                    ),
                  ),
                ),
              ),
          for (var dayIndex = 0; dayIndex < dayLayouts.length; dayIndex++)
            for (final placed in dayLayouts[dayIndex])
              Positioned(
                top: placed.top + 3,
                left:
                    dayIndex * dayWidth +
                    dayWidth * placed.lane / placed.laneCount +
                    (compact ? 1 : 3),
                width: math.max(
                  0,
                  dayWidth / placed.laneCount - (compact ? 2 : 6),
                ),
                height: math.max(
                  math.min(minimumEventHeight, layout.height - placed.top - 3),
                  math.min(placed.height - 6, layout.height - placed.top - 5),
                ),
                child: _CourseBlock(
                  key: ValueKey('schedule-course-${placed.event.id}-$dayIndex'),
                  event: placed.event,
                  onTap: () => onEventTap(placed.event),
                  compact: compact,
                  completedRatio: _completedRatio(placed.event, now: now),
                  hasConflict: placed.laneCount > 1,
                ),
              ),
          if (showCurrentTime)
            Positioned(
              top: currentTimeTop - 1,
              left: todayIndex * dayWidth,
              width: dayWidth,
              height: 4,
              child: IgnorePointer(
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.error,
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.surface, width: 1),
                      ),
                      child: const SizedBox.square(dimension: 6),
                    ),
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.error,
                          borderRadius: ThudoRadius.pillRadius,
                        ),
                        child: const SizedBox(height: 2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (width <= 0) const SizedBox.shrink(),
        ],
      ),
    );
  }

  double _completedRatio(
    ScheduleEventModel event, {
    required DateTime now,
  }) {
    final day = campusWallDate(event.startsAt);
    final start = campusWallDateTime(event.startsAt);
    final end = event.endsAt == null ? null : campusWallDateTime(event.endsAt!);
    if (day == null || start == null || end == null) return 0;

    final duration = end.difference(start).inMicroseconds;
    if (duration <= 0) return 0;
    return (now.difference(start).inMicroseconds / duration)
        .clamp(0.0, 1.0)
        .toDouble();
  }
}

class _ScheduleGridPainter extends CustomPainter {
  const _ScheduleGridPainter({
    required this.rows,
    required this.dayCount,
    required this.dayWidth,
    required this.scheme,
    required this.todayIndex,
    required this.inactiveDays,
  });

  final List<ScheduleTimelineRow> rows;
  final int dayCount;
  final double dayWidth;
  final ColorScheme scheme;
  final int todayIndex;
  final Set<int> inactiveDays;

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()..color = scheme.surface;
    canvas.drawRect(Offset.zero & size, background);

    final periodPaint = Paint()..color = scheme.surfaceContainerLow;
    for (var index = 0; index < rows.length; index++) {
      final row = rows[index];
      if (row.kind == ScheduleTimelineKind.period && (row.period ?? 0).isEven) {
        canvas.drawRect(
          Rect.fromLTWH(0, row.top, size.width, row.height),
          periodPaint,
        );
      }
    }

    final inactivePaint = Paint()
      ..color = scheme.surfaceContainerHigh.withValues(alpha: 0.42);
    for (final index in inactiveDays) {
      canvas.drawRect(
        Rect.fromLTWH(index * dayWidth, 0, dayWidth, size.height),
        inactivePaint,
      );
    }

    if (todayIndex >= 0) {
      final todayPaint = Paint()
        ..color = scheme.primaryContainer.withValues(alpha: 0.12);
      canvas.drawRect(
        Rect.fromLTWH(todayIndex * dayWidth, 0, dayWidth, size.height),
        todayPaint,
      );
    }

    final verticalPaint = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 1;
    for (var index = 0; index <= dayCount; index++) {
      final x = index * dayWidth;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), verticalPaint);
    }

    final periodLinePaint = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 1;
    final gapLinePaint = Paint()
      ..color = scheme.outlineVariant.withValues(alpha: 0.48)
      ..strokeWidth = 1;
    for (final row in rows) {
      final paint = row.kind == ScheduleTimelineKind.period
          ? periodLinePaint
          : gapLinePaint;
      canvas.drawLine(Offset(0, row.top), Offset(size.width, row.top), paint);
    }
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      periodLinePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScheduleGridPainter oldDelegate) {
    return oldDelegate.rows != rows ||
        oldDelegate.dayCount != dayCount ||
        oldDelegate.dayWidth != dayWidth ||
        oldDelegate.scheme != scheme ||
        oldDelegate.todayIndex != todayIndex ||
        oldDelegate.inactiveDays != inactiveDays;
  }
}

class _CourseBlock extends StatelessWidget {
  const _CourseBlock({
    super.key,
    required this.event,
    required this.onTap,
    required this.compact,
    required this.completedRatio,
    required this.hasConflict,
  });

  final ScheduleEventModel event;
  final VoidCallback onTap;
  final bool compact;
  final double completedRatio;
  final bool hasConflict;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isExam = isExamScheduleEvent(kind: event.kind, title: event.title);
    final detail = parseScheduleDetailInfo(
      location: event.location,
      description: event.description,
    );
    final color = _eventColor(context, event);
    final textColor = Color.lerp(scheme.onSurface, color, isExam ? 0.32 : 0.22)!;
    final start = campusWallDateTime(event.startsAt);
    final end = event.endsAt == null ? null : campusWallDateTime(event.endsAt!);
    final timeLabel = start == null
        ? null
        : '${_formatMinute(start.hour * 60 + start.minute)}'
              '${end == null ? '' : '–${DateUtils.isSameDay(start, end) ? '' : '${end.month}/${end.day} '}${_formatMinute(end.hour * 60 + end.minute)}'}';
    final rawLocation = event.location?.trim();
    final location = [
      if (rawLocation != null && rawLocation.isNotEmpty) rawLocation,
      if (isExam && detail.seat != null && detail.seat!.isNotEmpty)
        '座 ${detail.seat!}',
    ].join(' · ');
    final label = [
      if (isExam) '考试',
      event.title,
      timeLabel,
      if (location.isNotEmpty) location,
      if (hasConflict) '与其他课程重叠',
    ].whereType<String>().where((value) => value.isNotEmpty).join('，');

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: color.withValues(alpha: compact ? 0.25 : 0.22),
        borderRadius: ThudoRadius.small,
        clipBehavior: Clip.antiAlias,
        child: ThudoTappable(
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 56;
              final tiny = constraints.maxWidth < 30;
              final titleSize = tiny
                  ? 9.0
                  : narrow
                  ? 10.0
                  : 13.0;
              final detailSize = narrow ? 8.0 : 10.0;
              final scaler = MediaQuery.textScalerOf(context);
              final titleHeight = scaler.scale(titleSize) * 1.15;
              final detailHeight = scaler.scale(detailSize) * 1.2;
              final available = constraints.maxHeight - 8;
              // The time axis already supplies times on narrow columns.
              // Prioritize the course name and room; the full details remain
              // available on tap and through the semantics label.
              final showTime =
                  !narrow &&
                  timeLabel != null &&
                  available >= titleHeight * 2 + detailHeight * 3 + 6;
              final showExamTag = isExam && available >= titleHeight + detailHeight + 4;
              final showLocation =
                  location.isNotEmpty &&
                  available >=
                      titleHeight * 2 +
                          detailHeight * 2 +
                          (showExamTag ? detailHeight + 4 : 4);
              final titleLines =
                  ((available -
                              (showLocation ? detailHeight * 2 + 3 : 0) -
                              (showTime ? detailHeight + 3 : 0)) /
                          titleHeight)
                      .floor()
                      .clamp(1, narrow ? 5 : 3);
              final timeText = timeLabel;
              final padding = EdgeInsets.symmetric(
                horizontal: narrow ? 2 : 6,
                vertical: 3,
              );
              return Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: color.withValues(alpha: isExam ? 0.85 : 0.58),
                    width: isExam ? 1.5 : 1.0,
                  ),
                  borderRadius: ThudoRadius.small,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (completedRatio > 0)
                      Align(
                        alignment: Alignment.topCenter,
                        child: FractionallySizedBox(
                          heightFactor: completedRatio,
                          widthFactor: 1,
                          child: ColoredBox(
                            color: color.withValues(
                              alpha: compact ? 0.18 : 0.14,
                            ),
                          ),
                        ),
                      ),
                    if (hasConflict)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.error,
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 4),
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: isExam
                              ? (narrow ? 2.5 : 4.5)
                              : (narrow ? 1.5 : 3),
                          color: color,
                        ),
                        Expanded(
                          child: Padding(
                            padding: padding,
                            child: ClipRect(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (showExamTag) ...[
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: narrow ? 3 : 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: color,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '考试',
                                        maxLines: 1,
                                        style: TextStyle(
                                          color: scheme.onError,
                                          fontSize: narrow ? 8 : 9.5,
                                          fontWeight: FontWeight.w700,
                                          height: 1.15,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                  ],
                                  Flexible(
                                    child: Text(
                                      event.title,
                                      maxLines: titleLines,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textColor,
                                        fontWeight: FontWeight.w700,
                                        height: 1.15,
                                        fontSize: titleSize,
                                      ),
                                    ),
                                  ),
                                  if (showTime) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      timeText!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: color,
                                            fontSize: detailSize,
                                            height: 1.2,
                                          ),
                                    ),
                                  ],
                                  if (showLocation) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      location,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                            fontSize: detailSize,
                                            height: 1.2,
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
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

Future<void> _showEventDetails(
  BuildContext context,
  ScheduleEventModel event, {
  void Function(ScheduleEventModel event, String section)?
  onOpenLearnCourse,
  VoidCallback? onOpenExams,
}) async {
  final day = campusWallDate(event.startsAt);
  final start = campusWallDateTime(event.startsAt);
  final end = event.endsAt == null ? null : campusWallDateTime(event.endsAt!);
  final scheme = Theme.of(context).colorScheme;
  final isExam = isExamScheduleEvent(kind: event.kind, title: event.title);
  final detail = parseScheduleDetailInfo(
    location: event.location,
    description: event.description,
  );
  final kind = event.kind.trim();
  final isCourseLike = isExam || kind == 'course' || kind == 'event';

  await showThudoDialog<void>(
    context: context,
    builder: (sheetContext) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      event.title,
                      style: Theme.of(sheetContext).textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _ScheduleBadge(
                    icon: _eventIcon(event),
                    label: isExam ? '考试' : _eventKindLabel(event.kind),
                    color: _eventColor(sheetContext, event),
                  ),
                  const SizedBox(width: 4),
                  ThudoIconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
                const SizedBox(height: 18),
                if (day != null)
                  _DetailLine(
                    icon: Icons.calendar_today_outlined,
                    text:
                        '${_weekdays[day.weekday - 1]} ${day.month}/${day.day}'
                        '${start == null ? '' : ' · ${_formatMinute(start.hour * 60 + start.minute)}'}'
                        '${end == null ? '' : '–${DateUtils.isSameDay(start, end) ? '' : '${end.month}/${end.day} '}${_formatMinute(end.hour * 60 + end.minute)}'}',
                  ),
                if (detail.room != null)
                  _DetailLine(
                    icon: Icons.location_on_outlined,
                    text: isExam ? '考场：${detail.room!}' : detail.room!,
                  ),
                if (detail.seat != null)
                  _DetailLine(
                    icon: Icons.event_seat_outlined,
                    text: '座位号：${detail.seat!}',
                  ),
                if (detail.instructor != null)
                  _DetailLine(
                    icon: Icons.person_outline_rounded,
                    text: '教师：${detail.instructor!}',
                  ),
                if (event.courseId?.trim().isNotEmpty == true)
                  _DetailLine(
                    icon: Icons.tag_outlined,
                    text: '课程号 ${event.courseId!.trim()}',
                  ),
                for (final note in detail.notes)
                  _DetailLine(icon: Icons.notes_outlined, text: note),
                if (day == null && !detail.hasAny)
                  Text(
                    '暂无更多信息',
                    style: Theme.of(sheetContext).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                if ((isExam && onOpenExams != null) ||
                    (isCourseLike && onOpenLearnCourse != null)) ...[
                  const SizedBox(height: 16),
                  ThudoEqualRow(
                    spacing: 8,
                    runSpacing: 8,
                    minItemWidth: 130,
                    children: [
                      if (isExam && onOpenExams != null)
                        _foruiButton(
                          context,
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          expand: true,
                          onPress: () {
                            Navigator.of(sheetContext).pop();
                            onOpenExams();
                          },
                          prefix: const Icon(
                            Icons.fact_check_outlined,
                            size: 16,
                          ),
                          child: const Text('教务考试安排'),
                        ),
                      if (isCourseLike && onOpenLearnCourse != null) ...[
                        _foruiButton(
                          context,
                          variant: FButtonVariant.secondary,
                          size: FButtonSizeVariant.sm,
                          expand: true,
                          onPress: () {
                            Navigator.of(sheetContext).pop();
                            onOpenLearnCourse(event, 'announcements');
                          },
                          prefix: const Icon(
                            Icons.campaign_outlined,
                            size: 16,
                          ),
                          child: const Text('网络学堂公告'),
                        ),
                        _foruiButton(
                          context,
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          expand: true,
                          onPress: () {
                            Navigator.of(sheetContext).pop();
                            onOpenLearnCourse(event, 'homework');
                          },
                          prefix: const Icon(
                            Icons.assignment_outlined,
                            size: 16,
                          ),
                          child: const Text('课程作业'),
                        ),
                        _foruiButton(
                          context,
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          expand: true,
                          onPress: () {
                            Navigator.of(sheetContext).pop();
                            onOpenLearnCourse(event, 'files');
                          },
                          prefix: const Icon(
                            Icons.folder_outlined,
                            size: 16,
                          ),
                          child: const Text('课程课件'),
                        ),
                      ],
                    ],
                  ),
                ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

List<ScheduleEventModel> _eventsForWeek(
  List<ScheduleEventModel> events,
  DateTime first,
  DateTime last,
) {
  return events
      .where((event) {
        final start = campusWallDateTime(event.startsAt);
        final end = event.endsAt == null
            ? null
            : campusWallDateTime(event.endsAt!);
        return start != null &&
            end != null &&
            end.isAfter(start) &&
            start.isBefore(last.add(const Duration(days: 1))) &&
            end.isAfter(first);
      })
      .toList(growable: false);
}

int _clampWeek(int value, SemesterScheduleModel report) =>
    value.clamp(1, math.max(1, report.weekCount)).toInt();

DateTime _minDate(DateTime left, DateTime right) =>
    left.isBefore(right) ? left : right;

String _formatMinute(int minute) {
  final safe = minute.clamp(0, 1439).toInt();
  return '${(safe ~/ 60).toString().padLeft(2, '0')}:${(safe % 60).toString().padLeft(2, '0')}';
}

String _dateRangeLabel(DateTime start, DateTime end) {
  final left = '${start.month}/${start.day}';
  final right = '${end.month}/${end.day}';
  return left == right ? left : '$left–$right';
}

String _semesterLabel(String semester) {
  final parts = semester.split('-');
  if (parts.length == 3) {
    final term = switch (parts.last) {
      '1' => '秋季学期',
      '2' => '春季学期',
      '3' => '夏季学期',
      _ => parts.last,
    };
    return '${parts[0]}–${parts[1]} $term';
  }
  return semester;
}

Color _eventColor(BuildContext context, ScheduleEventModel event) {
  return scheduleEventAccent(
    context,
    kind: event.kind,
    title: event.title,
    courseId: event.courseId,
  );
}

IconData _eventIcon(ScheduleEventModel event) {
  if (isExamScheduleEvent(kind: event.kind, title: event.title)) {
    return Icons.edit_calendar_outlined;
  }
  return switch (event.kind.trim()) {
    'deadline' => Icons.alarm_outlined,
    'event' => Icons.event_outlined,
    'reminder' => Icons.notifications_none_outlined,
    _ => Icons.menu_book_outlined,
  };
}

String _eventKindLabel(String kind) {
  return switch (kind.trim()) {
    'exam' => '考试',
    'deadline' => '截止',
    'event' => '活动',
    'reminder' => '提醒',
    _ => '课程',
  };
}

List<String> _recentTsinghuaSemesters(DateTime anchor, {int count = 6}) {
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

Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  bool expand = false,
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
