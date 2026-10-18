import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/campus_clock.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/data/registrar_repository.dart';
import 'package:shuimuli/data/semester_schedule_repository.dart';
import 'package:shuimuli/features/schedule/schedule_layout.dart';
import 'schedule_editor.dart';
import 'package:shuimuli/src/rust/api/campus.dart' as campus_api;
import '../services/widgets/service_feature_frame.dart';

const _weekdays = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const _desktopAxisWidth = 66.0;
const _compactAxisWidth = 30.0;
const _desktopHeaderHeight = 58.0;
const _compactHeaderHeight = 50.0;

class SemesterSchedulePage extends StatefulWidget {
  const SemesterSchedulePage({
    super.key,
    required this.gateway,
    this.onSessionExpired,
    this.onChanged,
    this.deadlinesBuilder,
  });

  final SemesterScheduleRuntimeGateway gateway;
  final VoidCallback? onSessionExpired;
  final VoidCallback? onChanged;
  final Widget Function(DateTime firstDay, DateTime lastDay)? deadlinesBuilder;

  @override
  State<SemesterSchedulePage> createState() => _SemesterSchedulePageState();
}

class _SemesterSchedulePageState extends State<SemesterSchedulePage> {
  late Future<SemesterScheduleReport> _future;
  int? _selectedWeek;
  ScheduleWorkspace? _workspace;

  Future<SemesterScheduleReport> _load() async {
    final gateway = widget.gateway;
    if (gateway is ScheduleEditingRuntimeGateway) {
      final workspace = await (gateway as ScheduleEditingRuntimeGateway)
          .loadScheduleWorkspace();
      _workspace = workspace;
      return validateSemesterSchedule(workspace.schedule);
    }
    return SemesterScheduleRepository(gateway: gateway).load();
  }

  void _changed(ScheduleWorkspace value) {
    if (!mounted) return;
    setState(() {
      _workspace = value;
      _future = Future.value(validateSemesterSchedule(value.schedule));
    });
    widget.onChanged?.call();
  }

  void _openEvent(campus_api.CampusScheduleDto event) {
    final workspace = _workspace;
    final gateway = widget.gateway;
    if (workspace != null && gateway is ScheduleEditingRuntimeGateway) {
      showEditableScheduleDetails(
        context,
        event: event,
        workspace: workspace,
        gateway: gateway as ScheduleEditingRuntimeGateway,
        runtime: gateway,
        onChanged: _changed,
        onLogin: widget.onSessionExpired,
      );
    } else {
      _showEventDetails(context, event);
    }
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant SemesterSchedulePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gateway != widget.gateway) {
      _selectedWeek = null;
      _workspace = null;
      _future = _load();
    }
  }

  void _retry() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SemesterScheduleReport>(
      future: _future,
      builder: (context, snapshot) {
        Widget body() {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _ScheduleLoading();
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return _ScheduleError(
              error: snapshot.error ?? StateError('学期课表响应未确认'),
              onRetry: _retry,
              onSessionExpired: widget.onSessionExpired,
            );
          }
          return _ScheduleReady(
            report: snapshot.data!,
            selectedWeek: _selectedWeek,
            onWeekChanged: (value) => setState(() => _selectedWeek = value),
            onRetry: _retry,
            onEventTap: _openEvent,
            deadlinesBuilder: widget.deadlinesBuilder,
          );
        }

        return ServicePageActions(
          title: const Text('课表'),
          actions: [
            if (_workspace != null &&
                widget.gateway is ScheduleEditingRuntimeGateway) ...[
              IconButton(
                tooltip: '课程与安排',
                icon: const Icon(Icons.manage_search),
                onPressed: () => showScheduleManager(
                  context,
                  workspace: _workspace!,
                  gateway: widget.gateway as ScheduleEditingRuntimeGateway,
                  runtime: widget.gateway,
                  onChanged: _changed,
                  onLogin: widget.onSessionExpired,
                ),
              ),
              IconButton(
                tooltip: '添加课程安排',
                icon: const Icon(Icons.add),
                onPressed: () => editScheduleEvent(
                  context,
                  workspace: _workspace!,
                  gateway: widget.gateway as ScheduleEditingRuntimeGateway,
                  onChanged: _changed,
                  selectedWeek: _selectedWeek,
                ),
              ),
            ],
            if (snapshot.hasData &&
                snapshot.connectionState != ConnectionState.waiting)
              IconButton(
                tooltip: '刷新课表',
                onPressed: _retry,
                icon: const Icon(Icons.refresh_rounded),
              ),
          ],
          child: body(),
        );
      },
    );
  }
}

class _ScheduleLoading extends StatelessWidget {
  const _ScheduleLoading();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: ShuimuliSpacing.screen,
      children: [
        _Skeleton(width: 230, height: 28, color: scheme.surfaceContainerHigh),
        const SizedBox(height: 10),
        _Skeleton(width: 180, height: 18, color: scheme.surfaceContainerHigh),
        const SizedBox(height: 20),
        ShuimuliSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _Skeleton(
                height: _desktopHeaderHeight,
                color: scheme.surfaceContainer,
              ),
              const SizedBox(height: 1),
              for (var index = 0; index < 8; index++) ...[
                _Skeleton(height: 68, color: scheme.surfaceContainerLow),
                if (index != 7) const Divider(height: 1),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({this.width, required this.height, required this.color});

  final double? width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: ShuimuliRadius.small,
      ),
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
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: ShuimuliSpacing.screen,
          child: ShuimuliSurface(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  needsSession
                      ? Icons.lock_clock_outlined
                      : Icons.cloud_off_outlined,
                  size: 42,
                  color: needsSession ? scheme.tertiary : scheme.error,
                ),
                const SizedBox(height: 14),
                Text(
                  needsSession ? '登录后查看课表' : '课表暂时无法显示',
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
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  children: [
                    if (!needsSession || onSessionExpired == null)
                      OutlinedButton(
                        onPressed: onRetry,
                        child: const Text('重试'),
                      ),
                    if (needsSession && onSessionExpired != null)
                      FilledButton(
                        onPressed: onSessionExpired,
                        child: const Text('登录'),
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
    required this.selectedWeek,
    required this.onWeekChanged,
    required this.onRetry,
    required this.onEventTap,
    this.deadlinesBuilder,
  });

  final SemesterScheduleReport report;
  final int? selectedWeek;
  final ValueChanged<int> onWeekChanged;
  final VoidCallback onRetry;
  final ValueChanged<campus_api.CampusScheduleDto> onEventTap;
  final Widget Function(DateTime firstDay, DateTime lastDay)? deadlinesBuilder;

  @override
  State<_ScheduleReady> createState() => _ScheduleReadyState();
}

class _ScheduleReadyState extends State<_ScheduleReady> {
  late final PageController _pageController;
  late int _week;

  @override
  void initState() {
    super.initState();
    _week = _clampWeek(
      widget.selectedWeek ?? widget.report.currentWeek,
      widget.report,
    );
    _pageController = PageController(initialPage: _week - 1);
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
    _pageController.dispose();
    super.dispose();
  }

  void _setWeek(int value) {
    final week = _clampWeek(value, widget.report);
    if (_week != week) setState(() => _week = week);
    widget.onWeekChanged(week);
    if (!_pageController.hasClients) return;
    _pageController.jumpToPage(week - 1);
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
                ServiceReadMetadata(
                  label:
                      '${_semesterLabel(widget.report.semester)} · '
                      '${widget.report.stage == 'graduate' ? '研究生' : '本科生'} · '
                      '${widget.report.source == 'cache' ? '上次课表' : '在线课表'}',
                  error: widget.report.error,
                ),
              _ScheduleWeekStrip(
                report: widget.report,
                week: week,
                onSelected: _setWeek,
              ),
              const SizedBox(height: 6),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: widget.report.weekCount,
                  onPageChanged: (index) {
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
                      deadlines: widget.deadlinesBuilder?.call(
                        pageStart,
                        pageEnd,
                      ),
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
            ],
          ),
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
  });

  final SemesterScheduleReport report;
  final int week;
  final ValueChanged<int> onSelected;

  @override
  State<_ScheduleWeekStrip> createState() => _ScheduleWeekStripState();
}

class _ScheduleWeekStripState extends State<_ScheduleWeekStrip> {
  static const _itemExtent = 72.0;
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _revealSelected();
  }

  @override
  void didUpdateWidget(covariant _ScheduleWeekStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.week != widget.week || oldWidget.report != widget.report) {
      _revealSelected();
    }
  }

  void _revealSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final position = _controller.position;
      final left = (widget.week - 1) * _itemExtent;
      final right = left + _itemExtent;
      if (left >= position.pixels &&
          right <= position.pixels + position.viewportDimension) {
        return;
      }
      _controller.jumpTo(
        (left - (position.viewportDimension - _itemExtent) / 2).clamp(
          0.0,
          position.maxScrollExtent,
        ),
      );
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
                      child: Material(
                        color: selected
                            ? scheme.primaryContainer
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          key: ValueKey('schedule-week-${index + 1}'),
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => widget.onSelected(index + 1),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Column(
                              children: [
                                Text(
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
                                        : scheme.onSurfaceVariant,
                                  ),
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
            _arrow(
              '回到本周',
              Icons.today_outlined,
              () => widget.onSelected(widget.report.currentWeek),
            ),
        ],
      ),
    );
  }

  Widget _arrow(String label, IconData icon, VoidCallback? onPressed) =>
      IconButton(
        tooltip: label,
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 30, height: 48),
        visualDensity: VisualDensity.compact,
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
        borderRadius: ShuimuliRadius.pillRadius,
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
    this.deadlines,
  });

  final List<DateTime> days;
  final DateTime firstDay;
  final DateTime lastDay;
  final List<campus_api.CampusScheduleDto> events;
  final ValueChanged<campus_api.CampusScheduleDto> onEventTap;
  final Widget? deadlines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?deadlines,
        if (events.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: ShuimuliRadius.medium,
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
                    deadlines == null ? '本周暂无安排' : '本周暂无课程安排',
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
  final List<campus_api.CampusScheduleDto> events;
  final ValueChanged<campus_api.CampusScheduleDto> onEventTap;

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
    final layout = buildScheduleBoardLayout(
      firstMinute: hasEarly ? 0 : 420,
      periodHeight: math.max(
        64,
        scaler.scale(14) * 1.3 + scaler.scale(11) * 2.4 + 12,
      ),
    );
    final grouped = <int, List<campus_api.CampusScheduleDto>>{
      for (var i = 0; i < widget.days.length; i++)
        i: timedEvents
            .where((event) => scheduleEventOverlapsDay(event, widget.days[i]))
            .toList(),
    };
    final allDayGrouped = <int, List<campus_api.CampusScheduleDto>>{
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
        final dayLayouts = <List<PlacedScheduleEvent>>[
          for (var index = 0; index < widget.days.length; index++)
            placeScheduleEvents(
              layout,
              grouped[index]!,
              day: widget.days[index],
            ),
        ];
        final hasAllDay = allDayEvents.isNotEmpty;

        return ClipRRect(
          borderRadius: ShuimuliRadius.large,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: ShuimuliRadius.large,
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
                    thumbVisibility: !compact,
                    child: SingleChildScrollView(
                      key: const ValueKey('schedule-grid-vertical-scroll'),
                      controller: _bodyVerticalController,
                      primary: false,
                      child: SizedBox(
                        height: layout.height,
                        child: Row(
                          children: [
                            SizedBox(
                              width: axisWidth,
                              child: _ScheduleTimeAxis(
                                rows: layout.rows,
                                compact: compact,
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
  final Map<int, List<campus_api.CampusScheduleDto>> allDayGrouped;
  final bool hasAllDay;
  final double axisWidth;
  final double dayWidth;
  final double bodyWidth;
  final bool compact;
  final ValueChanged<campus_api.CampusScheduleDto> onEventTap;

  @override
  Widget build(BuildContext context) {
    final headerHeight = math.max(
      compact ? _compactHeaderHeight : _desktopHeaderHeight,
      (MediaQuery.textScalerOf(context).scale(compact ? 11 : 14) +
                  MediaQuery.textScalerOf(context).scale(compact ? 10 : 12)) *
              1.2 +
          (compact ? 14 : 26),
    );
    final allDayHeight = math.max(
      compact ? 42.0 : 48.0,
      MediaQuery.textScalerOf(context).scale(compact ? 9 : 12) * 2.6 + 12,
    );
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
    final scheme = Theme.of(context).colorScheme;
    final isToday =
        active && DateUtils.isSameDay(campusWallTime(DateTime.now()), day);
    final foreground = !active
        ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
        : isToday
        ? scheme.primary
        : scheme.onSurface;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 3 : 10,
        vertical: compact ? 4 : 8,
      ),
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
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _weekdays[day.weekday - 1],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
              fontSize: compact ? 11 : 14,
              height: 1.2,
            ),
          ),
          SizedBox(height: compact ? 1 : 2),
          DecoratedBox(
            decoration: BoxDecoration(
              color: isToday ? scheme.primary : Colors.transparent,
              borderRadius: ShuimuliRadius.pillRadius,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 4 : 6,
                vertical: compact ? 1 : 2,
              ),
              child: Text(
                compact ? '${day.day}' : '${day.month}/${day.day}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: isToday
                      ? scheme.onPrimary
                      : foreground.withValues(alpha: 0.72),
                  fontSize: compact ? 10 : 12,
                  height: 1.2,
                  fontWeight: isToday ? FontWeight.w700 : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AllDayCell extends StatelessWidget {
  const _AllDayCell({
    required this.events,
    required this.onEventTap,
    required this.compact,
  });

  final List<campus_api.CampusScheduleDto> events;
  final ValueChanged<campus_api.CampusScheduleDto> onEventTap;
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
          : InkWell(
              onTap: () async {
                if (events.length == 1) {
                  onEventTap(events.single);
                  return;
                }
                final event =
                    await showModalBottomSheet<campus_api.CampusScheduleDto>(
                      context: context,
                      showDragHandle: true,
                      builder: (context) => ListView(
                        shrinkWrap: true,
                        children: [
                          for (final event in events)
                            ListTile(
                              title: Text(event.title),
                              onTap: () => Navigator.of(context).pop(event),
                            ),
                        ],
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
  const _ScheduleTimeAxis({required this.rows, required this.compact});

  final List<ScheduleTimelineRow> rows;
  final bool compact;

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
                compact: compact,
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
    required this.compact,
  });

  final ScheduleTimelineRow row;
  final Color color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (row.kind != ScheduleTimelineKind.period) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Column(
        children: [
          Text(
            '${row.period}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: compact ? 12 : 14,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _formatMinute(row.beginMinute),
            style: theme.textTheme.labelSmall?.copyWith(
              color: color.withValues(alpha: 0.72),
              fontSize: compact ? 8 : 11,
              height: 1.2,
            ),
          ),
          if (row.height >= 58)
            Text(
              _formatMinute(row.endMinute),
              style: theme.textTheme.labelSmall?.copyWith(
                color: color.withValues(alpha: 0.55),
                fontSize: compact ? 8 : 11,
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
    required this.onEventTap,
    required this.compact,
  });

  final ScheduleBoardLayout layout;
  final List<DateTime> days;
  final DateTime firstDay;
  final DateTime lastDay;
  final double dayWidth;
  final List<List<PlacedScheduleEvent>> dayLayouts;
  final ValueChanged<campus_api.CampusScheduleDto> onEventTap;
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
                  27,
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
                          borderRadius: ShuimuliRadius.pillRadius,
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
    campus_api.CampusScheduleDto event, {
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

  final campus_api.CampusScheduleDto event;
  final VoidCallback onTap;
  final bool compact;
  final double completedRatio;
  final bool hasConflict;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = _eventColor(context, event);
    final textColor = Color.lerp(scheme.onSurface, color, 0.22)!;
    final start = campusWallDateTime(event.startsAt);
    final end = event.endsAt == null ? null : campusWallDateTime(event.endsAt!);
    final timeLabel = start == null
        ? null
        : '${_formatMinute(start.hour * 60 + start.minute)}'
              '${end == null ? '' : '–${DateUtils.isSameDay(start, end) ? '' : '${end.month}/${end.day} '}${_formatMinute(end.hour * 60 + end.minute)}'}';
    final location = event.location?.trim();
    final label = [
      event.title,
      timeLabel,
      location,
      if (hasConflict) '与其他课程重叠',
    ].whereType<String>().where((value) => value.isNotEmpty).join('，');

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: color.withValues(alpha: compact ? 0.25 : 0.22),
        borderRadius: ShuimuliRadius.small,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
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
              final showLocation =
                  location != null &&
                  location.isNotEmpty &&
                  available >= titleHeight * 2 + detailHeight * 2 + 4;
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
                  border: Border.all(color: color.withValues(alpha: 0.58)),
                  borderRadius: ShuimuliRadius.small,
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
                        Container(width: narrow ? 1.5 : 3, color: color),
                        Expanded(
                          child: Padding(
                            padding: padding,
                            child: ClipRect(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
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
  campus_api.CampusScheduleDto event,
) async {
  final day = campusWallDate(event.startsAt);
  final start = campusWallDateTime(event.startsAt);
  final end = event.endsAt == null ? null : campusWallDateTime(event.endsAt!);
  final scheme = Theme.of(context).colorScheme;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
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
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    _ScheduleBadge(
                      icon: _eventIcon(event),
                      label: _eventKindLabel(event.kind),
                      color: _eventColor(context, event),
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
                if (event.location?.trim().isNotEmpty == true)
                  _DetailLine(
                    icon: Icons.location_on_outlined,
                    text: event.location!.trim(),
                  ),
                if (event.courseId?.trim().isNotEmpty == true)
                  _DetailLine(
                    icon: Icons.tag_outlined,
                    text: '课程号 ${event.courseId!.trim()}',
                  ),
                if (event.description?.trim().isNotEmpty == true)
                  _DetailLine(
                    icon: Icons.notes_outlined,
                    text: event.description!.trim(),
                  ),
                if (day == null &&
                    event.location?.trim().isNotEmpty != true &&
                    event.description?.trim().isNotEmpty != true)
                  Text(
                    '暂无更多信息',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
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

List<campus_api.CampusScheduleDto> _eventsForWeek(
  List<campus_api.CampusScheduleDto> events,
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

int _clampWeek(int value, SemesterScheduleReport report) =>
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

Color _eventColor(BuildContext context, campus_api.CampusScheduleDto event) {
  final scheme = Theme.of(context).colorScheme;
  final tokens = ShuimuliThemeExtension.of(context);
  return switch (event.kind.trim()) {
    'exam' => scheme.error,
    'deadline' => scheme.tertiary,
    'event' => scheme.secondary,
    'reminder' => scheme.primary,
    _ => <Color>[
      scheme.primary,
      scheme.secondary,
      scheme.tertiary,
      tokens.info,
      tokens.success,
    ][event.id.hashCode.abs() % 5],
  };
}

IconData _eventIcon(campus_api.CampusScheduleDto event) {
  return switch (event.kind.trim()) {
    'exam' => Icons.assignment_outlined,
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
