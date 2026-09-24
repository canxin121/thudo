import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:thyou/core/core.dart';
import 'package:thyou/data/campus_clock.dart';
import 'package:thyou/data/campus_runtime.dart';
import 'package:thyou/data/registrar_repository.dart';
import 'package:thyou/data/semester_schedule_repository.dart';
import 'package:thyou/features/schedule/schedule_layout.dart';
import 'package:thyou/src/rust/api/campus.dart' as campus_api;

const _weekdays = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const _desktopAxisWidth = 66.0;
const _compactAxisWidth = 36.0;
const _desktopHeaderHeight = 58.0;
const _compactHeaderHeight = 50.0;
const _minimumDayWidth = 122.0;
const _maximumDayWidth = 176.0;
// Seven columns at a phone's full width leave course cards too narrow to be
// useful. Keep the complete week in the same board, but let the user pan
// horizontally through readable day columns, as in the reference app.
const _minimumCompactDayWidth = 78.0;

class SemesterSchedulePage extends StatefulWidget {
  const SemesterSchedulePage({
    super.key,
    required this.gateway,
    this.onSessionExpired,
  });

  final SemesterScheduleRuntimeGateway gateway;
  final VoidCallback? onSessionExpired;

  @override
  State<SemesterSchedulePage> createState() => _SemesterSchedulePageState();
}

class _SemesterSchedulePageState extends State<SemesterSchedulePage> {
  late Future<SemesterScheduleReport> _future;
  int? _selectedWeek;

  @override
  void initState() {
    super.initState();
    _future = SemesterScheduleRepository(gateway: widget.gateway).load();
  }

  @override
  void didUpdateWidget(covariant SemesterSchedulePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gateway != widget.gateway) {
      _selectedWeek = null;
      _future = SemesterScheduleRepository(gateway: widget.gateway).load();
    }
  }

  void _retry() {
    setState(() {
      _selectedWeek = null;
      _future = SemesterScheduleRepository(gateway: widget.gateway).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SemesterScheduleReport>(
      future: _future,
      builder: (context, snapshot) {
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
      padding: ThyouSpacing.screen,
      children: [
        _Skeleton(width: 230, height: 28, color: scheme.surfaceContainerHigh),
        const SizedBox(height: 10),
        _Skeleton(width: 180, height: 18, color: scheme.surfaceContainerHigh),
        const SizedBox(height: 20),
        ThyouSurface(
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
      decoration: BoxDecoration(color: color, borderRadius: ThyouRadius.small),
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
          padding: ThyouSpacing.screen,
          child: ThyouSurface(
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
                  needsSession ? '课表服务需要重新建立' : '课表暂时无法显示',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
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
                    OutlinedButton(onPressed: onRetry, child: const Text('重试')),
                    if (needsSession && onSessionExpired != null)
                      FilledButton(
                        onPressed: onSessionExpired,
                        child: const Text('重试连接'),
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
  });

  final SemesterScheduleReport report;
  final int? selectedWeek;
  final ValueChanged<int> onWeekChanged;
  final VoidCallback onRetry;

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

  void _setWeek(int value, {bool animate = true}) {
    final week = _clampWeek(value, widget.report);
    if (_week != week) setState(() => _week = week);
    widget.onWeekChanged(week);
    if (!_pageController.hasClients) return;
    if (animate) {
      _pageController.animateToPage(
        week - 1,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pageController.jumpToPage(week - 1);
    }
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
    final weekStart = firstDay.add(Duration(days: (week - 1) * 7));
    final weekEnd = _minDate(lastDay, weekStart.add(const Duration(days: 6)));
    final weekEvents = _eventsForWeek(widget.report.events, weekStart, weekEnd);
    final stage = widget.report.stage == 'graduate' ? '研究生' : '本科生';

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ScheduleHero(
                report: widget.report,
                stage: stage,
                week: week,
                weekStart: weekStart,
                weekEnd: weekEnd,
                eventCount: weekEvents.length,
                onPrevious: week > 1 ? () => _setWeek(week - 1) : null,
                onNext: week < widget.report.weekCount
                    ? () => _setWeek(week + 1)
                    : null,
                onCurrentWeek: week == widget.report.currentWeek
                    ? null
                    : () => _setWeek(widget.report.currentWeek),
                onRetry: widget.onRetry,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: widget.report.weekCount,
                  onPageChanged: (index) => _setWeek(index + 1, animate: false),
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
                      onEventTap: (event) => _showEventDetails(context, event),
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

class _ScheduleHero extends StatelessWidget {
  const _ScheduleHero({
    required this.report,
    required this.stage,
    required this.week,
    required this.weekStart,
    required this.weekEnd,
    required this.eventCount,
    required this.onPrevious,
    required this.onNext,
    required this.onCurrentWeek,
    required this.onRetry,
  });

  final SemesterScheduleReport report;
  final String stage;
  final int week;
  final DateTime weekStart;
  final DateTime weekEnd;
  final int eventCount;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onCurrentWeek;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _semesterLabel(report.semester),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 3),
            Text(
              '$stage · ${_dateRangeLabel(weekStart, weekEnd)}',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        );
        final refreshButton = IconButton(
          tooltip: '刷新课表',
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
        );
        final statusBlock = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '$eventCount 项安排',
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            if (!compact) refreshButton,
          ],
        );
        final weekControls = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: '上一周',
              onPressed: onPrevious,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              tooltip: '下一周',
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
            if (onCurrentWeek != null)
              OutlinedButton.icon(
                onPressed: onCurrentWeek,
                icon: const Icon(Icons.today_outlined, size: 18),
                label: const Text('回到本周'),
              ),
            if (!compact)
              Text(
                '左右滑动可切换周次',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
          ],
        );

        return ThyouSurface(
          padding: EdgeInsets.fromLTRB(
            compact ? 14 : 20,
            compact ? 13 : 18,
            compact ? 14 : 20,
            compact ? 12 : 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: titleBlock),
                    refreshButton,
                  ],
                ),
                const SizedBox(height: 9),
                statusBlock,
              ] else
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  runSpacing: 12,
                  children: [titleBlock, statusBlock],
                ),
              SizedBox(height: compact ? 11 : 16),
              weekControls,
              if (compact) ...[
                const SizedBox(height: 4),
                Text(
                  '左右滑动可切换周次',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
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
        borderRadius: ThyouRadius.pillRadius,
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
  final List<campus_api.CampusScheduleDto> events;
  final ValueChanged<campus_api.CampusScheduleDto> onEventTap;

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
                borderRadius: ThyouRadius.medium,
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
                    '本周暂无已确认的安排，课表仍保留完整时间轴。',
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
  late final ScrollController _headerHorizontalController;
  late final ScrollController _bodyHorizontalController;
  late final ScrollController _axisVerticalController;
  late final ScrollController _bodyVerticalController;
  bool _syncingControllers = false;
  String? _lastDayRevealKey;

  @override
  void initState() {
    super.initState();
    _headerHorizontalController = ScrollController();
    _bodyHorizontalController = ScrollController();
    _axisVerticalController = ScrollController();
    _bodyVerticalController = ScrollController();
    _headerHorizontalController.addListener(_syncHeaderToBody);
    _bodyHorizontalController.addListener(_syncBodyToHeader);
    _axisVerticalController.addListener(_syncAxisToBody);
    _bodyVerticalController.addListener(_syncBodyToAxis);
  }

  @override
  void dispose() {
    _headerHorizontalController.dispose();
    _bodyHorizontalController.dispose();
    _axisVerticalController.dispose();
    _bodyVerticalController.dispose();
    super.dispose();
  }

  void _syncHeaderToBody() =>
      _copyOffset(_headerHorizontalController, _bodyHorizontalController);

  void _syncBodyToHeader() =>
      _copyOffset(_bodyHorizontalController, _headerHorizontalController);

  void _syncAxisToBody() =>
      _copyOffset(_axisVerticalController, _bodyVerticalController);

  void _syncBodyToAxis() =>
      _copyOffset(_bodyVerticalController, _axisVerticalController);

  void _copyOffset(ScrollController source, ScrollController target) {
    if (_syncingControllers || !source.hasClients || !target.hasClients) return;
    final offset = source.offset
        .clamp(0.0, target.position.maxScrollExtent)
        .toDouble();
    if ((target.offset - offset).abs() < 0.5) return;
    _syncingControllers = true;
    target.jumpTo(offset);
    _syncingControllers = false;
  }

  void _revealUsefulDayIfNeeded({
    required bool compact,
    required double dayWidth,
    required double viewportWidth,
  }) {
    final key = '${widget.days.first}-$compact';
    if (_lastDayRevealKey == key) return;
    _lastDayRevealKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_bodyHorizontalController.hasClients) return;
      final today = campusWallTime(DateTime.now());
      final todayIndex = widget.days.indexWhere(
        (day) => DateUtils.isSameDay(day, today),
      );
      final eventDayIndexes = <int>{};
      for (final event in widget.events) {
        final eventDay = campusWallDate(event.startsAt);
        if (eventDay == null) continue;
        final index = eventDay.difference(widget.days.first).inDays;
        if (index >= 0 && index < widget.days.length) {
          eventDayIndexes.add(index);
        }
      }
      final focusIndex = todayIndex >= 0 && eventDayIndexes.contains(todayIndex)
          ? todayIndex
          : eventDayIndexes.isNotEmpty
          ? eventDayIndexes.reduce(math.min)
          : todayIndex;
      final target = !compact || focusIndex < 0
          ? 0.0
          : focusIndex * dayWidth - (viewportWidth - dayWidth) / 2;
      final clamped = target
          .clamp(0.0, _bodyHorizontalController.position.maxScrollExtent)
          .toDouble();
      if ((_bodyHorizontalController.offset - clamped).abs() > 0.5) {
        _bodyHorizontalController.jumpTo(clamped);
      }
    });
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
    final layout = buildScheduleBoardLayout(firstMinute: hasEarly ? 0 : 420);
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
        // XDUYou keeps all seven days visible on a phone and lets the cards
        // become compact.  On desktop, preserve a comfortable minimum column
        // width and allow the board to scroll horizontally when necessary.
        final compact = constraints.maxWidth < 620;
        final axisWidth = compact ? _compactAxisWidth : _desktopAxisWidth;
        final availableDayWidth =
            (constraints.maxWidth - axisWidth) / widget.days.length;
        final dayWidth = compact
            ? math.max(_minimumCompactDayWidth, availableDayWidth)
            : math.max(
                _minimumDayWidth,
                math.min(_maximumDayWidth, availableDayWidth),
              );
        _revealUsefulDayIfNeeded(
          compact: compact,
          dayWidth: dayWidth,
          viewportWidth: constraints.maxWidth - axisWidth,
        );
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
          borderRadius: ThyouRadius.large,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: ThyouRadius.large,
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
                  controller: _headerHorizontalController,
                  onEventTap: widget.onEventTap,
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: axisWidth,
                        child: ClipRect(
                          child: SingleChildScrollView(
                            controller: _axisVerticalController,
                            physics: const NeverScrollableScrollPhysics(),
                            child: SizedBox(
                              height: layout.height,
                              child: _ScheduleTimeAxis(rows: layout.rows),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Scrollbar(
                          controller: _bodyVerticalController,
                          thumbVisibility: true,
                          child: SingleChildScrollView(
                            controller: _bodyVerticalController,
                            primary: false,
                            child: Scrollbar(
                              key: const ValueKey(
                                'schedule-grid-horizontal-scrollbar',
                              ),
                              controller: _bodyHorizontalController,
                              thumbVisibility: compact,
                              child: SingleChildScrollView(
                                key: const ValueKey(
                                  'schedule-grid-horizontal-scroll',
                                ),
                                controller: _bodyHorizontalController,
                                primary: false,
                                scrollDirection: Axis.horizontal,
                                child: SizedBox(
                                  width: bodyWidth,
                                  height: layout.height,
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
                              ),
                            ),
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
    required this.controller,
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
  final ScrollController controller;
  final ValueChanged<campus_api.CampusScheduleDto> onEventTap;

  @override
  Widget build(BuildContext context) {
    final headerHeight = compact ? _compactHeaderHeight : _desktopHeaderHeight;
    final allDayHeight = compact ? 42.0 : 48.0;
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
            child: ClipRect(
              child: SingleChildScrollView(
                controller: controller,
                primary: false,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: bodyWidth,
                  child: Column(
                    children: [
                      SizedBox(
                        height: headerHeight,
                        child: Row(
                          children: [
                            for (final day in days)
                              SizedBox(
                                width: dayWidth,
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
                                SizedBox(
                                  width: dayWidth,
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
              ),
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
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
              fontSize: compact ? 11 : null,
            ),
          ),
          SizedBox(height: compact ? 1 : 2),
          DecoratedBox(
            decoration: BoxDecoration(
              color: isToday ? scheme.primary : Colors.transparent,
              borderRadius: ThyouRadius.pillRadius,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 4 : 6,
                vertical: compact ? 1 : 2,
              ),
              child: Text(
                compact ? '${day.day}' : '${day.month}/${day.day}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: isToday
                      ? scheme.onPrimary
                      : foreground.withValues(alpha: 0.72),
                  fontSize: compact ? 10 : null,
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
          : Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final event in events)
                  Material(
                    color: _eventColor(context, event).withValues(alpha: 0.14),
                    borderRadius: ThyouRadius.small,
                    child: InkWell(
                      onTap: () => onEventTap(event),
                      borderRadius: ThyouRadius.small,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 4 : 7,
                          vertical: compact ? 2 : 4,
                        ),
                        child: Text(
                          event.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(fontSize: compact ? 9 : null),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _ScheduleTimeAxis extends StatelessWidget {
  const _ScheduleTimeAxis({required this.rows});

  final List<ScheduleTimelineRow> rows;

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
              child: _TimeAxisRow(row: row, color: scheme.onSurfaceVariant),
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
  const _TimeAxisRow({required this.row, required this.color});

  final ScheduleTimelineRow row;
  final Color color;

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
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _formatMinute(row.beginMinute),
            style: theme.textTheme.labelSmall?.copyWith(
              color: color.withValues(alpha: 0.72),
            ),
          ),
          if (row.height >= 58)
            Text(
              _formatMinute(row.endMinute),
              style: theme.textTheme.labelSmall?.copyWith(
                color: color.withValues(alpha: 0.55),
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
                    3,
                width: math.max(22, dayWidth / placed.laneCount - 6),
                height: math.max(
                  27,
                  math.min(placed.height - 6, layout.height - placed.top - 5),
                ),
                child: _CourseBlock(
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
                          borderRadius: ThyouRadius.pillRadius,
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
        borderRadius: ThyouRadius.small,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final dense = constraints.maxHeight < (compact ? 62 : 52);
              final showTime =
                  timeLabel != null &&
                  constraints.maxHeight >= (compact ? 68 : 52);
              final showLocation =
                  location != null &&
                  location.isNotEmpty &&
                  constraints.maxHeight >= (compact ? 102 : 76);
              final titleLines = compact
                  ? showLocation || (showTime && constraints.maxHeight >= 96)
                        ? 2
                        : 1
                  : dense
                  ? 1
                  : 3;
              final timeText = compact && timeLabel != null
                  ? timeLabel.replaceFirst('–', '\n')
                  : timeLabel;
              final padding = EdgeInsets.fromLTRB(
                compact ? 4 : 8,
                dense ? 4 : 7,
                compact ? 3 : 7,
                dense ? 3 : 6,
              );
              return Container(
                decoration: BoxDecoration(
                  border: Border.all(color: color.withValues(alpha: 0.58)),
                  borderRadius: ThyouRadius.small,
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
                        top: compact ? 2 : 4,
                        right: compact ? 2 : 4,
                        child: Tooltip(
                          message: '与其他课程重叠',
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: scheme.errorContainer,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: scheme.surface.withValues(alpha: 0.9),
                                width: 1,
                              ),
                            ),
                            child: SizedBox.square(
                              dimension: compact ? 13 : 18,
                              child: Icon(
                                Icons.layers_rounded,
                                size: compact ? 8 : 11,
                                color: scheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(width: compact ? 3 : 4, color: color),
                        Expanded(
                          child: Padding(
                            padding: padding,
                            child: ClipRect(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    event.title,
                                    maxLines: titleLines,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: textColor,
                                          fontWeight: FontWeight.w700,
                                          height: 1.12,
                                          fontSize: compact ? 10 : null,
                                        ),
                                  ),
                                  if (showTime) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      timeText!,
                                      maxLines: compact ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: color,
                                            fontSize: compact ? 8 : null,
                                            height: compact ? 1.08 : null,
                                          ),
                                    ),
                                  ],
                                  if (showLocation) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      location,
                                      maxLines: compact ? 1 : 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                            fontSize: compact ? 8 : null,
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
                  '这条安排没有更多可展示的字段。',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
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
  final tokens = ThyouThemeExtension.of(context);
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
