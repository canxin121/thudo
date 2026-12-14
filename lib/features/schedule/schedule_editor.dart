import 'dart:typed_data';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import 'schedule_layout.dart';
import '../../data/campus_runtime.dart';
import '../../src/rust/api/campus.dart';
import '../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../learn_announcements/learn_announcements_page.dart';
import '../learn_files/learn_course_files_dialog.dart';
import '../learn_homework/learn_course_homework_dialog.dart';
import '../services/widgets/service_feature_frame.dart';

const _days = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
String _time(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

String scheduleEventWhen(CampusScheduleDto event) {
  final start = campusWallDateTime(event.startsAt)!;
  final end = campusWallDateTime(event.endsAt!)!;
  return '${start.month}/${start.day} ${_days[start.weekday - 1]} ${_time(start)}–${_time(end)}';
}

ScheduleCourseLink? _link(ScheduleWorkspace value, String id) =>
    value.links.where((item) => item.eventId == id).firstOrNull;
LearnCourse? _course(ScheduleWorkspace value, String id) {
  final linked = _link(value, id)?.courseId;
  return value.courses.where((course) => course.courseId == linked).firstOrNull;
}

Color _courseAccentColor(BuildContext context, String title) {
  const palette = <Color>[
    Color(0xFF6366F1),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF8B5CF6),
    Color(0xFF14B8A6),
    Color(0xFFEF4444),
  ];
  var hash = 0;
  for (final code in title.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return palette[hash % palette.length];
}

int? _teachingWeekOf(DateTime date, DateTime firstDay, int weekCount) {
  final diff = date.difference(firstDay).inDays;
  if (diff < 0) return null;
  final week = (diff ~/ 7) + 1;
  if (week < 1 || week > weekCount) return null;
  return week;
}

TimeOfDay _timeOfDayFromMinute(int minute) =>
    TimeOfDay(hour: minute ~/ 60, minute: minute % 60);

int _minuteOfDay(TimeOfDay time) => time.hour * 60 + time.minute;

String _periodRangeLabel(int startPeriod, int endPeriod) {
  final start = schedulePeriods[startPeriod - 1];
  final end = schedulePeriods[endPeriod - 1];
  String fmt(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  return '第 $startPeriod–$endPeriod 节（${fmt(start.beginMinute)}–${fmt(end.endMinute)}）';
}

String _error(Object error) {
  final text = error.toString();
  for (final message in const [
    '结束时间须晚于开始时间，且在同一天',
    '上课日期须在当前学期内',
    '重复周次须在当前学期内',
    '课程名称、地点或备注无效',
    '课表保存失败，请检查本地存储后重试',
    '该上课安排已变化，请重新加载',
    '本地课表账号或学期不匹配',
    '请从当前学期网络学堂课程中选择',
  ]) {
    if (text.contains(message)) return message;
  }
  return runtimeErrorMessage(error);
}

Future<void> editScheduleEvent(
  BuildContext context, {
  required ScheduleWorkspace workspace,
  required ScheduleEditingRuntimeGateway gateway,
  required ValueChanged<ScheduleWorkspace> onChanged,
  CampusScheduleDto? event,
  int? selectedWeek,
}) async {
  final value = await showThudoDialog<ScheduleWorkspace>(
    context: context,
    builder: (_) => _ScheduleEditor(
      workspace: workspace,
      gateway: gateway,
      event: event,
      selectedWeek: selectedWeek,
    ),
  );
  if (value != null) onChanged(value);
}

class _ScheduleEditor extends StatefulWidget {
  const _ScheduleEditor({
    required this.workspace,
    required this.gateway,
    this.event,
    this.selectedWeek,
  });
  final ScheduleWorkspace workspace;
  final ScheduleEditingRuntimeGateway gateway;
  final CampusScheduleDto? event;
  final int? selectedWeek;
  @override
  State<_ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<_ScheduleEditor> {
  late final _title = TextEditingController(text: widget.event?.title);
  late final _location = TextEditingController(text: widget.event?.location);
  late final _notes = TextEditingController(text: widget.event?.description);
  late final _first = campusWallDate(widget.workspace.schedule.firstDay)!;
  late final _last = campusWallDate(widget.workspace.schedule.lastDay)!;
  late DateTime _date;
  late TimeOfDay _start;
  late TimeOfDay _end;
  int _startPeriod = 1;
  int _endPeriod = 2;
  bool _customTimeMode = false;

  final _weeks = <int>{};
  bool _repeat = false;
  bool _busy = false;
  String _scope = 'single';
  String? _courseId;
  String? _initialCourseId;
  String? _message;

  @override
  void initState() {
    super.initState();
    final event = widget.event;
    final weekCount = widget.workspace.schedule.weekCount;
    if (event == null) {
      final targetWeek =
          widget.selectedWeek ?? widget.workspace.schedule.currentWeek;
      _date = _first.add(Duration(days: (targetWeek - 1) * 7));
      if (_date.isAfter(_last)) _date = _last;
      _startPeriod = 1;
      _endPeriod = 2;
      _start = _timeOfDayFromMinute(schedulePeriods[0].beginMinute);
      _end = _timeOfDayFromMinute(schedulePeriods[1].endMinute);
    } else {
      _date = campusWallDate(event.startsAt)!;
      _start = TimeOfDay.fromDateTime(campusWallDateTime(event.startsAt)!);
      _end = TimeOfDay.fromDateTime(campusWallDateTime(event.endsAt!)!);
      final matched = _matchStandardPeriods(_start, _end);
      if (matched != null) {
        _startPeriod = matched.$1;
        _endPeriod = matched.$2;
        _customTimeMode = false;
      } else {
        _startPeriod = _nearestPeriod(_minuteOfDay(_start));
        _endPeriod = _nearestPeriod(
          _minuteOfDay(_end),
          minPeriod: _startPeriod,
        );
        _customTimeMode = true;
      }
      _initialCourseId = _link(widget.workspace, event.id)?.courseId;
      _courseId = _initialCourseId;

      // Pre-populate repeat weeks from matching sessions of the same course & slot.
      final startMin = _minuteOfDay(_start);
      final endMin = _minuteOfDay(_end);
      final weekday = _date.weekday;
      for (final other in widget.workspace.schedule.events) {
        if (other.title != event.title) continue;
        final oStart = campusWallDateTime(other.startsAt);
        final oEnd = other.endsAt == null
            ? null
            : campusWallDateTime(other.endsAt!);
        if (oStart == null || oEnd == null) continue;
        if (oStart.weekday == weekday &&
            oStart.hour * 60 + oStart.minute == startMin &&
            oEnd.hour * 60 + oEnd.minute == endMin) {
          final w = _teachingWeekOf(
            DateTime.utc(oStart.year, oStart.month, oStart.day),
            _first,
            weekCount,
          );
          if (w != null) _weeks.add(w);
        }
      }
      if (_weeks.length > 1) {
        _repeat = true;
      }
    }
  }

  (int, int)? _matchStandardPeriods(TimeOfDay start, TimeOfDay end) {
    final sMin = _minuteOfDay(start);
    final eMin = _minuteOfDay(end);
    int? sIdx;
    int? eIdx;
    for (final p in schedulePeriods) {
      if (p.beginMinute == sMin) sIdx = p.number;
      if (p.endMinute == eMin) eIdx = p.number;
    }
    if (sIdx != null && eIdx != null && eIdx >= sIdx) {
      return (sIdx, eIdx);
    }
    return null;
  }

  int _nearestPeriod(int minute, {int minPeriod = 1}) {
    var best = minPeriod;
    var bestDiff = 1 << 30;
    for (final p in schedulePeriods) {
      if (p.number < minPeriod) continue;
      final diff = (p.beginMinute - minute).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = p.number;
      }
    }
    return best;
  }

  void _applyPeriods(int startPeriod, int endPeriod) {
    final s = startPeriod.clamp(1, schedulePeriods.length);
    final e = endPeriod.clamp(s, schedulePeriods.length);
    setState(() {
      _startPeriod = s;
      _endPeriod = e;
      _start = _timeOfDayFromMinute(schedulePeriods[s - 1].beginMinute);
      _end = _timeOfDayFromMinute(schedulePeriods[e - 1].endMinute);
    });
  }

  void _selectWeekday(int weekday) {
    final delta = weekday - _date.weekday;
    var next = _date.add(Duration(days: delta));
    if (next.isBefore(_first)) next = _first;
    if (next.isAfter(_last)) next = _last;
    setState(() => _date = next);
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  String _timestamp(TimeOfDay time) =>
      '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}T${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00+08:00';

  Future<void> _save() async {
    if (_busy) return;
    if (_title.text.trim().isEmpty || (_repeat && _weeks.isEmpty)) {
      setState(
        () => _message = _title.text.trim().isEmpty ? '请填写课程名称' : '请选择上课周次',
      );
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      var value = await widget.gateway.saveScheduleEvent(
        ScheduleEdit(
          eventId: widget.event?.id,
          scope: _scope,
          title: _title.text.trim(),
          startsAt: _timestamp(_start),
          endsAt: _timestamp(_end),
          location: _location.text,
          description: _notes.text,
          repeatWeeks: Uint32List.fromList(
            _repeat ? (_weeks.toList()..sort()) : [],
          ),
          courseId: _courseId,
        ),
      );
      if (widget.event != null && _courseId != _initialCourseId) {
        value = await widget.gateway.linkScheduleCourse(
          eventId: widget.event!.id,
          courseId: _courseId,
          automatic: false,
        );
      }
      if (mounted) Navigator.pop(context, value);
    } catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final weekCount = widget.workspace.schedule.weekCount;
    final isSeriesEvent =
        widget.event != null &&
        (_link(widget.workspace, widget.event!.id)?.seriesCount ?? 1) > 1;

    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width - 48).clamp(300.0, 560.0);
    final maxBodyHeight = (screen.height * 0.72).clamp(280.0, 640.0);

    return PopScope(
      canPop: !_busy,
      child: ThudoDialog(
        title: Text(widget.event == null ? '添加课程安排' : '编辑课程安排'),
        constraints: BoxConstraints(
          minWidth: 300,
          maxWidth: (screen.width - 32).clamp(300.0, 608.0),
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
                ThudoTextField(
                  controller: _title,
                  enabled: !_busy,
                  label: const Text('课程名称'),
                ),
                const SizedBox(height: 12),
                if (widget.workspace.courses.isNotEmpty) ...[
                  ThudoSelect<String>(
                    key: const ValueKey<String>('schedule-editor-course-select'),
                    label: '关联网络学堂课程（可选）',
                    value: _courseId ?? '',
                    enabled: !_busy,
                    options: [
                      const ThudoSelectOption(value: '', label: '暂不关联'),
                      for (final course in widget.workspace.courses)
                        ThudoSelectOption(
                          value: course.courseId,
                          label:
                              '${course.title}${course.instructor == null ? '' : ' · ${course.instructor}'}',
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            final normalized = (value == null || value.isEmpty)
                                ? null
                                : value;
                            setState(() {
                              _courseId = normalized;
                              if (_title.text.trim().isEmpty &&
                                  normalized != null) {
                                _title.text = widget.workspace.courses
                                    .firstWhere((c) => c.courseId == normalized)
                                    .title;
                              }
                            });
                          },
                  ),
                  const SizedBox(height: 12),
                ],
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _customTimeMode ? '自定义日期与时间' : '节次快选（清华标准节次）',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    _foruiButton(
                      context,
                      key: const ValueKey<String>(
                        'schedule-editor-toggle-time-mode',
                      ),
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      onPress: _busy
                          ? null
                          : () => setState(
                              () => _customTimeMode = !_customTimeMode,
                            ),
                      prefix: Icon(
                        _customTimeMode
                            ? Icons.grid_view_outlined
                            : Icons.schedule_outlined,
                        size: 15,
                      ),
                      child: Text(_customTimeMode ? '切换节次快选' : '自定义精确时间'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ThudoAnimatedSwitcher(
                  duration: ThudoMotion.normal,
                  alignment: Alignment.topCenter,
                  child: !_customTimeMode
                      ? Column(
                          key: const ValueKey<String>(
                            'schedule-editor-period-mode',
                          ),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ThudoEqualRow(
                              spacing: 6,
                              runSpacing: 6,
                              minItemWidth: 56,
                              maxColumns: 7,
                              children: [
                                for (var day = 1; day <= 7; day++)
                                  ThudoFilterPill(
                                    label: _days[day - 1],
                                    selected: _date.weekday == day,
                                    expand: true,
                                    onPressed: _busy
                                        ? null
                                        : () => _selectWeekday(day),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: ThudoSelect<int>(
                                    key: const ValueKey<String>(
                                      'schedule-editor-start-period',
                                    ),
                                    label: '开始节次',
                                    value: _startPeriod,
                                    enabled: !_busy,
                                    options: [
                                      for (final p in schedulePeriods)
                                        ThudoSelectOption<int>(
                                          value: p.number,
                                          label:
                                              '第 ${p.number} 节 (${_time(_timeOfDayAsDateTime(p.beginMinute))})',
                                        ),
                                    ],
                                    onChanged: _busy
                                        ? null
                                        : (value) {
                                            if (value != null) {
                                              _applyPeriods(
                                                value,
                                                _endPeriod < value
                                                    ? value
                                                    : _endPeriod,
                                              );
                                            }
                                          },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ThudoSelect<int>(
                                    key: const ValueKey<String>(
                                      'schedule-editor-end-period',
                                    ),
                                    label: '结束节次',
                                    value: _endPeriod,
                                    enabled: !_busy,
                                    options: [
                                      for (final p in schedulePeriods)
                                        if (p.number >= _startPeriod)
                                          ThudoSelectOption<int>(
                                            value: p.number,
                                            label:
                                                '第 ${p.number} 节 (${_time(_timeOfDayAsDateTime(p.endMinute))})',
                                          ),
                                    ],
                                    onChanged: _busy
                                        ? null
                                        : (value) {
                                            if (value != null) {
                                              _applyPeriods(
                                                _startPeriod,
                                                value,
                                              );
                                            }
                                          },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ThudoEqualRow(
                              spacing: 6,
                              runSpacing: 6,
                              minItemWidth: 74,
                              maxColumns: 5,
                              children: [
                                for (final preset in const [
                                  (1, 2, '1–2节'),
                                  (3, 4, '3–4节'),
                                  (6, 7, '6–7节'),
                                  (8, 9, '8–9节'),
                                  (12, 13, '12–13节'),
                                ])
                                  ThudoFilterPill(
                                    label: preset.$3,
                                    selected:
                                        _startPeriod == preset.$1 &&
                                        _endPeriod == preset.$2,
                                    expand: true,
                                    onPressed: _busy
                                        ? null
                                        : () => _applyPeriods(
                                            preset.$1,
                                            preset.$2,
                                          ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${_date.year}/${_date.month}/${_date.day} ${_days[_date.weekday - 1]} · ${_periodRangeLabel(_startPeriod, _endPeriod)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          key: const ValueKey<String>(
                            'schedule-editor-custom-mode',
                          ),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _foruiButton(
                              context,
                              variant: FButtonVariant.outline,
                              size: FButtonSizeVariant.sm,
                              expand: true,
                              prefix: const Icon(
                                Icons.calendar_today,
                                size: 16,
                              ),
                              onPress: _busy
                                  ? null
                                  : () async {
                                      final day = await showDatePicker(
                                        context: context,
                                        initialDate: _date,
                                        firstDate: _first,
                                        lastDate: _last,
                                      );
                                      if (day != null && mounted) {
                                        setState(() => _date = day);
                                      }
                                    },
                              child: Text(
                                '${_date.year}/${_date.month}/${_date.day} ${_days[_date.weekday - 1]}',
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _foruiButton(
                                    context,
                                    variant: FButtonVariant.outline,
                                    size: FButtonSizeVariant.sm,
                                    expand: true,
                                    onPress: _busy
                                        ? null
                                        : () async {
                                            final value = await showTimePicker(
                                              context: context,
                                              initialTime: _start,
                                            );
                                            if (value != null && mounted) {
                                              setState(() => _start = value);
                                            }
                                          },
                                    child: Text('开始 ${_start.format(context)}'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _foruiButton(
                                    context,
                                    variant: FButtonVariant.outline,
                                    size: FButtonSizeVariant.sm,
                                    expand: true,
                                    onPress: _busy
                                        ? null
                                        : () async {
                                            final value = await showTimePicker(
                                              context: context,
                                              initialTime: _end,
                                            );
                                            if (value != null && mounted) {
                                              setState(() => _end = value);
                                            }
                                          },
                                    child: Text('结束 ${_end.format(context)}'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ThudoTextField(
                  controller: _location,
                  enabled: !_busy,
                  label: const Text('上课地点'),
                ),
                const SizedBox(height: 12),
                ThudoTextField(
                  controller: _notes,
                  enabled: !_busy,
                  label: const Text('教师 / 备注'),
                ),
                const SizedBox(height: 12),
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('按周重复'),
                        subtitle: _repeat && _weeks.isNotEmpty
                            ? Text('已选 ${_weeks.length} 周')
                            : null,
                        value: _repeat,
                        onChanged: _busy
                            ? null
                            : (value) => setState(() {
                                _repeat = value;
                                if (value && _weeks.isEmpty) {
                                  _weeks.addAll(
                                    List.generate(weekCount, (i) => i + 1),
                                  );
                                }
                              }),
                      ),
                      ThudoCollapsibleSection(
                        expanded: _repeat,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ThudoEqualRow(
                              spacing: 6,
                              runSpacing: 6,
                              minItemWidth: 64,
                              maxColumns: 6,
                              children: [
                                for (final mode in [
                                  '每周',
                                  '单周',
                                  '双周',
                                  if (weekCount >= 16) ...['前8周', '后8周'],
                                  '清空',
                                ])
                                  _foruiButton(
                                    context,
                                    key: ValueKey<String>(
                                      'schedule-editor-week-preset-$mode',
                                    ),
                                    variant: FButtonVariant.ghost,
                                    size: FButtonSizeVariant.sm,
                                    expand: true,
                                    onPress: _busy
                                        ? null
                                        : () => setState(() {
                                            _weeks.clear();
                                            for (
                                              var i = 1;
                                              i <= weekCount;
                                              i++
                                            ) {
                                              if (mode == '每周' ||
                                                  (mode == '单周' && i.isOdd) ||
                                                  (mode == '双周' && i.isEven) ||
                                                  (mode == '前8周' && i <= 8) ||
                                                  (mode == '后8周' &&
                                                      i >= 9 &&
                                                      i <= 16)) {
                                                _weeks.add(i);
                                              }
                                            }
                                          }),
                                    child: Text(mode),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ThudoEqualRow(
                              spacing: 6,
                              runSpacing: 6,
                              minItemWidth: 42,
                              maxColumns: 8,
                              children: [
                                for (var week = 1; week <= weekCount; week++)
                                  ThudoFilterPill(
                                    label: '$week',
                                    selected: _weeks.contains(week),
                                    expand: true,
                                    onPressed: _busy
                                        ? null
                                        : () => setState(() {
                                            if (_weeks.contains(week)) {
                                              _weeks.remove(week);
                                            } else {
                                              _weeks.add(week);
                                            }
                                          }),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (isSeriesEvent) ...[
                  const SizedBox(height: 12),
                  ThudoSelect<String>(
                    label: '修改范围',
                    value: _scope,
                    enabled: !_busy,
                    options: const [
                      ThudoSelectOption(value: 'single', label: '仅本次安排'),
                      ThudoSelectOption(value: 'series', label: '所有重复周次'),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _scope = value);
                            }
                          },
                  ),
                ],
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _message!,
                      style: TextStyle(color: scheme.error),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _busy ? null : () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            loading: _busy,
            loadingLabel: '保存中…',
            onPress: _busy ? null : _save,
            child: const Text('保存到我的课表'),
          ),
        ],
      ),
    );
  }

  DateTime _timeOfDayAsDateTime(int minute) =>
      DateTime(2000, 1, 1, minute ~/ 60, minute % 60);
}

Future<ScheduleWorkspace?> _chooseCourse(
  BuildContext context,
  ScheduleWorkspace workspace,
  ScheduleEditingRuntimeGateway gateway,
  CampusScheduleDto event,
) => showThudoDialog<ScheduleWorkspace>(
  context: context,
  builder: (_) =>
      _CourseMatcher(workspace: workspace, gateway: gateway, event: event),
);

class _CourseMatcher extends StatefulWidget {
  const _CourseMatcher({
    required this.workspace,
    required this.gateway,
    required this.event,
  });
  final ScheduleWorkspace workspace;
  final ScheduleEditingRuntimeGateway gateway;
  final CampusScheduleDto event;
  @override
  State<_CourseMatcher> createState() => _CourseMatcherState();
}

class _CourseMatcherState extends State<_CourseMatcher> {
  String _query = '';
  String? _message;
  bool _busy = false;
  Future<void> _select(String? id, {bool automatic = false}) async {
    setState(() => _busy = true);
    try {
      final value = await widget.gateway.linkScheduleCourse(
        eventId: widget.event.id,
        courseId: id,
        automatic: automatic,
      );
      if (mounted) Navigator.pop(context, value);
    } catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = _link(widget.workspace, widget.event.id);
    final courses =
        widget.workspace.courses
            .where(
              (c) => '${c.title} ${c.instructor ?? ''} ${c.courseCode ?? ''}'
                  .toLowerCase()
                  .contains(_query.toLowerCase()),
            )
            .toList()
          ..sort(
            (a, b) => (link?.candidateIds.contains(b.courseId) == true ? 1 : 0)
                .compareTo(
                  link?.candidateIds.contains(a.courseId) == true ? 1 : 0,
                ),
          );
    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width - 48).clamp(300.0, 540.0);
    final dialogHeight = (screen.height * 0.55).clamp(260.0, 440.0);
    return PopScope(
      canPop: !_busy,
      child: ThudoDialog(
        title: const Text('关联网络学堂课程'),
        constraints: BoxConstraints(
          minWidth: 300,
          maxWidth: (screen.width - 32).clamp(300.0, 588.0),
        ),
        body: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Column(
            children: [
              ThudoTextField(
                hint: '搜索课程、教师或课程号',
                prefixIcon: const Icon(Icons.search),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 8),
              if (widget.workspace.courseError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '课程列表未能完整更新，请返回课表刷新后重试',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (_message != null) Text(_message!),
              ThudoFixedProgressSlot(active: _busy),
              Expanded(
                child: courses.isEmpty
                    ? const Center(child: Text('没有符合条件的网络学堂课程'))
                    : ListView.builder(
                        itemCount: courses.length,
                        itemBuilder: (_, index) {
                          final course = courses[index];
                          return ThudoTile(
                            title: Text(course.title),
                            subtitle: Text(
                              [
                                ?course.instructor,
                                ?course.courseCode,
                              ].join(' · '),
                            ),
                            suffix: link?.courseId == course.courseId
                                ? const Icon(Icons.check_circle)
                                : null,
                            onTap: _busy
                                ? null
                                : () => _select(course.courseId),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        actions: [
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _busy ? null : () => _select(null),
            child: const Text('不关联'),
          ),
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _busy ? null : () => _select(null, automatic: true),
            child: const Text('恢复自动匹配'),
          ),
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _busy ? null : () => Navigator.pop(context),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }
}

Future<void> showEditableScheduleDetails(
  BuildContext context, {
  required CampusScheduleDto event,
  required ScheduleWorkspace workspace,
  required ScheduleEditingRuntimeGateway gateway,
  required Object runtime,
  required ValueChanged<ScheduleWorkspace> onChanged,
  VoidCallback? onLogin,
}) => showThudoDialog<void>(
  context: context,
  builder: (dialogContext) {
    final screen = MediaQuery.sizeOf(dialogContext);
    final maxWidth = (screen.width - 32).clamp(300.0, 540.0);
    final maxHeight = (screen.height * 0.82).clamp(340.0, 680.0);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: _ScheduleDetails(
          event: event,
          workspace: workspace,
          gateway: gateway,
          runtime: runtime,
          onChanged: onChanged,
          onLogin: onLogin,
        ),
      ),
    );
  },
);

class _ScheduleDetails extends StatefulWidget {
  const _ScheduleDetails({
    required this.event,
    required this.workspace,
    required this.gateway,
    required this.runtime,
    required this.onChanged,
    this.onLogin,
  });
  final CampusScheduleDto event;
  final ScheduleWorkspace workspace;
  final ScheduleEditingRuntimeGateway gateway;
  final Object runtime;
  final ValueChanged<ScheduleWorkspace> onChanged;
  final VoidCallback? onLogin;
  @override
  State<_ScheduleDetails> createState() => _ScheduleDetailsState();
}

class _ScheduleDetailsState extends State<_ScheduleDetails> {
  late ScheduleWorkspace _workspace = widget.workspace;
  String? _busyAction;
  String? _message;

  bool get _busy => _busyAction != null;

  void _changed(ScheduleWorkspace value) {
    if (mounted) setState(() => _workspace = value);
    widget.onChanged(value);
  }

  Future<void> _confirmAndDelete(
    CampusScheduleDto event,
    ScheduleCourseLink? link,
    String scope,
  ) async {
    if (scope == 'series') {
      final count = link?.seriesCount ?? 0;
      final confirmed = await showThudoDialog<bool>(
        context: context,
        builder: (dialogContext) => ThudoDialog(
          key: const ValueKey<String>('schedule-delete-series-confirm'),
          title: const Text('确认删除所有重复周次？'),
          body: Text(
            '将删除「${event.title}」的全部${count > 1 ? ' $count 次' : ''}重复课程安排。删除后仍可在「课程与安排 → 已删除」中恢复。',
          ),
          actions: [
            _foruiButton(
              dialogContext,
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            _foruiButton(
              dialogContext,
              variant: FButtonVariant.destructive,
              size: FButtonSizeVariant.sm,
              onPress: () => Navigator.of(dialogContext).pop(true),
              child: const Text('确认删除'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _change('delete', scope);
  }

  Future<void> _change(String action, String scope) async {
    if (_busy) return;
    setState(() {
      _busyAction = action;
      _message = null;
    });
    try {
      final value = await widget.gateway.changeScheduleEvent(
        eventId: widget.event.id,
        scope: scope,
        action: action,
      );
      _changed(value);
      if (mounted && action == 'delete') Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final event =
        _workspace.schedule.events
            .where((e) => e.id == widget.event.id)
            .firstOrNull ??
        widget.event;
    final course = _course(_workspace, event.id);
    final link = _link(_workspace, event.id);
    final accent = _courseAccentColor(context, event.title);
    final hasConflict = _workspace.conflictIds.contains(event.id);
    final firstDay = campusWallDate(_workspace.schedule.firstDay);
    final eventDate = campusWallDate(event.startsAt);
    final teachingWeek = (firstDay != null && eventDate != null)
        ? _teachingWeekOf(
            eventDate,
            firstDay,
            _workspace.schedule.weekCount,
          )
        : null;

    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 5,
                    height: 36,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.title,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (teachingWeek != null)
                              _DetailPill(
                                label: '第 $teachingWeek 周',
                                color: accent,
                              ),
                            if ((link?.seriesCount ?? 1) > 1)
                              _DetailPill(
                                label: '共 ${link!.seriesCount} 次重复',
                                color: scheme.primary,
                              ),
                            if (link?.locallyEdited == true)
                              _DetailPill(
                                label: '本地编辑',
                                color: scheme.tertiary,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ThudoIconButton(
                    tooltip: '关闭',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: _busy ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ThudoSurface(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DetailInfoRow(
                      icon: Icons.schedule_rounded,
                      color: accent,
                      text: scheduleEventWhen(event),
                    ),
                    if (event.location?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 10),
                      _DetailInfoRow(
                        icon: Icons.location_on_outlined,
                        color: accent,
                        text: event.location!.trim(),
                      ),
                    ],
                    if (event.description?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 10),
                      _DetailInfoRow(
                        icon: Icons.notes_rounded,
                        color: accent,
                        text: event.description!.trim(),
                      ),
                    ],
                  ],
                ),
              ),
              if (hasConflict) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.error.withValues(alpha: 0.1),
                    borderRadius: ThudoRadius.medium,
                    border: Border.all(
                      color: scheme.error.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: scheme.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '与其他安排时间重叠，请留意上课时间冲突',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const ThudoDivider(),
              const SizedBox(height: 14),
              ThudoTile(
                prefix: const Icon(Icons.school_outlined),
                title: Text(
                  course?.title ??
                      (link?.method == 'ambiguous'
                          ? '有多门同名课程，请选择'
                          : '尚未关联网络学堂课程'),
                ),
                subtitle: course == null
                    ? null
                    : Text(
                        '${course.instructor ?? '网络学堂'} · ${link?.method == 'manual' ? '手动关联' : '自动匹配'}',
                      ),
                suffix: _foruiButton(
                  context,
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: _busy
                      ? null
                      : () async {
                          final value = await _chooseCourse(
                            context,
                            _workspace,
                            widget.gateway,
                            event,
                          );
                          if (value != null) _changed(value);
                        },
                  child: Text(course == null ? '关联' : '更换'),
                ),
              ),
              if (course != null) ...[
                const SizedBox(height: 8),
                ThudoEqualRow(
                  spacing: 8,
                  runSpacing: 8,
                  minItemWidth: 120,
                  children: [
                    if (widget.runtime
                        case final LearnAnnouncementsRuntimeGateway gateway)
                      _foruiButton(
                        context,
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        expand: true,
                        prefix: const Icon(Icons.campaign_outlined, size: 16),
                        onPress: () => showServicePage(
                          context: context,
                          builder: (_) => LearnAnnouncementsDialog(
                            gatewayFuture: Future.value(gateway),
                            initialCourseId: course.courseId,
                            onSessionExpired: widget.onLogin ?? () {},
                          ),
                        ),
                        child: const Text('课程公告'),
                      ),
                    if (widget.runtime
                        case final LearnHomeworkRuntimeGateway gateway)
                      _foruiButton(
                        context,
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        expand: true,
                        prefix: const Icon(Icons.assignment_outlined, size: 16),
                        onPress: () => showServicePage(
                          context: context,
                          builder: (_) => LearnCourseHomeworkDialog(
                            course: course,
                            gateway: gateway,
                            onSessionExpired: widget.onLogin ?? () {},
                          ),
                        ),
                        child: const Text('课程作业'),
                      ),
                    if (widget.runtime
                        case final LearnFilesRuntimeGateway gateway)
                      _foruiButton(
                        context,
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        expand: true,
                        prefix: const Icon(Icons.folder_outlined, size: 16),
                        onPress: () => showServicePage(
                          context: context,
                          builder: (_) => LearnCourseFilesDialog(
                            course: course,
                            gateway: gateway,
                            onSessionExpired: widget.onLogin ?? () {},
                          ),
                        ),
                        child: const Text('课程文件'),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              ThudoEqualRow(
                spacing: 8,
                runSpacing: 8,
                minItemWidth: 110,
                children: [
                  _foruiButton(
                    context,
                    variant: FButtonVariant.primary,
                    size: FButtonSizeVariant.sm,
                    expand: true,
                    onPress: _busy
                        ? null
                        : () => editScheduleEvent(
                            context,
                            workspace: _workspace,
                            gateway: widget.gateway,
                            event: event,
                            onChanged: _changed,
                          ),
                    prefix: const Icon(Icons.edit_outlined, size: 16),
                    child: const Text('编辑'),
                  ),
                  if (link?.locallyEdited == true &&
                      !event.id.startsWith('local:'))
                    ThudoButton(
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.max,
                      loading: _busyAction == 'reset',
                      loadingLabel: '恢复中…',
                      onPress: _busy ? null : () => _change('reset', 'single'),
                      child: const Text('恢复教务安排'),
                    ),
                  ThudoPopoverMenu<String>(
                    tooltip: '删除安排',
                    onSelected: (scope) =>
                        _confirmAndDelete(event, link, scope),
                    items: [
                      ThudoMenuItem(
                        value: 'single',
                        label: '删除本次安排',
                        destructive: true,
                        enabled: !_busy,
                      ),
                      if ((link?.seriesCount ?? 1) > 1)
                        ThudoMenuItem(
                          value: 'series',
                          label: '删除所有重复周次',
                          destructive: true,
                          enabled: !_busy,
                        ),
                    ],
                    triggerBuilder: (context, toggle) => Tooltip(
                      message: '删除安排',
                      child: SizedBox(
                        width: double.infinity,
                        child: ThudoButton(
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.max,
                          loading: _busyAction == 'delete',
                          loadingLabel: '删除中…',
                          onPress: _busy ? null : toggle,
                          child: const Text('删除'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _message!,
                    style: TextStyle(color: scheme.error),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailInfoRow extends StatelessWidget {
  const _DetailInfoRow({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: ThudoRadius.small,
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ),
      ],
    );
  }
}

class _DetailPill extends StatelessWidget {
  const _DetailPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: ThudoRadius.pillRadius,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

Future<void> showScheduleManager(
  BuildContext context, {
  required ScheduleWorkspace workspace,
  required ScheduleEditingRuntimeGateway gateway,
  required Object runtime,
  required ValueChanged<ScheduleWorkspace> onChanged,
  VoidCallback? onLogin,
}) => showThudoDialog<void>(
  context: context,
  builder: (_) => _ScheduleManager(
    workspace: workspace,
    gateway: gateway,
    runtime: runtime,
    onChanged: onChanged,
    onLogin: onLogin,
  ),
);

class _ScheduleManager extends StatefulWidget {
  const _ScheduleManager({
    required this.workspace,
    required this.gateway,
    required this.runtime,
    required this.onChanged,
    this.onLogin,
  });
  final ScheduleWorkspace workspace;
  final ScheduleEditingRuntimeGateway gateway;
  final Object runtime;
  final ValueChanged<ScheduleWorkspace> onChanged;
  final VoidCallback? onLogin;
  @override
  State<_ScheduleManager> createState() => _ScheduleManagerState();
}

class _ScheduleManagerState extends State<_ScheduleManager> {
  late ScheduleWorkspace _workspace = widget.workspace;
  String _query = '';
  bool _removed = false;
  String? _restoringEventId;
  String? _message;
  final Set<String> _expandedCourses = <String>{};

  bool get _busy => _restoringEventId != null;

  void _changed(ScheduleWorkspace value) {
    if (mounted) setState(() => _workspace = value);
    widget.onChanged(value);
  }

  Future<void> _restoreEvent(CampusScheduleDto event) async {
    if (_busy) return;
    setState(() {
      _restoringEventId = event.id;
      _message = null;
    });
    try {
      _changed(
        await widget.gateway.changeScheduleEvent(
          eventId: event.id,
          scope: 'single',
          action: 'restore',
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _message = _error(error));
      }
    } finally {
      if (mounted && _restoringEventId == event.id) {
        setState(() => _restoringEventId = null);
      }
    }
  }

  String _weekRangeSummary(List<CampusScheduleDto> groupEvents) {
    final firstDay = campusWallDate(_workspace.schedule.firstDay);
    if (firstDay == null) return '${groupEvents.length} 次安排';
    final weeks = <int>{};
    for (final e in groupEvents) {
      final d = campusWallDate(e.startsAt);
      if (d == null) continue;
      final w = _teachingWeekOf(d, firstDay, _workspace.schedule.weekCount);
      if (w != null) weeks.add(w);
    }
    if (weeks.isEmpty) return '${groupEvents.length} 次安排';
    final sorted = weeks.toList()..sort();
    if (sorted.length == 1) {
      return '第 ${sorted.first} 周 · ${groupEvents.length} 次';
    }
    return '第 ${sorted.first}–${sorted.last} 周 · ${groupEvents.length} 次';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final q = _query.trim().toLowerCase();
    final events =
        (_removed ? _workspace.removedEvents : _workspace.schedule.events)
            .where(
              (e) => '${e.title} ${e.location ?? ''} ${e.description ?? ''}'
                  .toLowerCase()
                  .contains(q),
            )
            .toList();

    final grouped = <String, List<CampusScheduleDto>>{};
    for (final event in events) {
      final key = event.title.trim().isEmpty ? '未命名课程' : event.title.trim();
      (grouped[key] ??= <CampusScheduleDto>[]).add(event);
    }
    final groupKeys = grouped.keys.toList();

    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width - 48).clamp(300.0, 680.0);
    final dialogHeight = (screen.height * 0.68).clamp(320.0, 560.0);

    return ThudoDialog(
      title: const Text('课程与安排'),
      constraints: BoxConstraints(
        minWidth: 300,
        maxWidth: (screen.width - 32).clamp(300.0, 728.0),
      ),
      body: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          children: [
            ThudoTextField(
              key: const ValueKey<String>('schedule-manager-search'),
              hint: '搜索课程、地点或教师',
              prefixIcon: const Icon(Icons.search),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 8),
            ThudoEqualRow(
              spacing: 8,
              runSpacing: 8,
              minItemWidth: 110,
              maxColumns: 2,
              children: [
                ThudoFilterPill(
                  label: '当前安排 ${_workspace.schedule.events.length}',
                  selected: !_removed,
                  expand: true,
                  onPressed: () => setState(() => _removed = false),
                ),
                ThudoFilterPill(
                  label: '已删除 ${_workspace.removedEvents.length}',
                  selected: _removed,
                  expand: true,
                  onPressed: () => setState(() => _removed = true),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${groupKeys.length} 门课程 · ${events.length} 次安排',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 6),
            ThudoFixedProgressSlot(active: _busy),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  _message!,
                  style: TextStyle(color: scheme.error),
                ),
              ),
            Expanded(
              child: groupKeys.isEmpty
                  ? const Center(child: Text('没有符合条件的安排'))
                  : ListView.separated(
                      itemCount: groupKeys.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final title = groupKeys[index];
                        final groupEvents = grouped[title]!;
                        final expanded =
                            _expandedCourses.contains(title) ||
                            q.isNotEmpty && groupKeys.length <= 3;
                        final firstEvent = groupEvents.first;
                        final course = _course(_workspace, firstEvent.id);
                        final accent = _courseAccentColor(context, title);
                        final locations = groupEvents
                            .map((e) => e.location?.trim() ?? '')
                            .where((l) => l.isNotEmpty)
                            .toSet()
                            .take(2)
                            .join(' / ');

                        return ThudoSurface(
                          key: ValueKey<String>('schedule-group-$title'),
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              InkWell(
                                borderRadius: ThudoRadius.medium,
                                onTap: () => setState(() {
                                  if (_expandedCourses.contains(title)) {
                                    _expandedCourses.remove(title);
                                  } else {
                                    _expandedCourses.add(title);
                                  }
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 4,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: accent,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              title,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              [
                                                _weekRangeSummary(groupEvents),
                                                if (locations.isNotEmpty)
                                                  locations,
                                                if (!_removed)
                                                  course == null
                                                      ? '未关联学堂'
                                                      : '已关联学堂',
                                              ].join(' · '),
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      ThudoExpandChevron(
                                        expanded: expanded,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              ThudoCollapsibleSection(
                                expanded: expanded,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const ThudoDivider(),
                                    for (final event in groupEvents)
                                      ThudoTile(
                                        title: Text(scheduleEventWhen(event)),
                                        subtitle:
                                            event.location?.trim().isNotEmpty ==
                                                true
                                            ? Text(event.location!.trim())
                                            : null,
                                        suffix: _removed
                                            ? ThudoButton(
                                                variant: FButtonVariant.ghost,
                                                size: FButtonSizeVariant.sm,
                                                loading:
                                                    _restoringEventId ==
                                                    event.id,
                                                loadingLabel: '恢复中…',
                                                onPress: _busy
                                                    ? null
                                                    : () =>
                                                          _restoreEvent(event),
                                                child: const Text('恢复'),
                                              )
                                            : const Icon(
                                                Icons.chevron_right,
                                                size: 18,
                                              ),
                                        onTap: _removed
                                            ? null
                                            : () => showEditableScheduleDetails(
                                                context,
                                                event: event,
                                                workspace: _workspace,
                                                gateway: widget.gateway,
                                                runtime: widget.runtime,
                                                onChanged: _changed,
                                                onLogin: widget.onLogin,
                                              ),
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
        ),
      ),
      actions: [
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
        _foruiButton(
          context,
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: () => editScheduleEvent(
            context,
            workspace: _workspace,
            gateway: widget.gateway,
            onChanged: _changed,
          ),
          prefix: const Icon(Icons.add, size: 16),
          child: const Text('添加'),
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
