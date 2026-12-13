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
  late DateTime _date = widget.event == null
      ? _first.add(
          Duration(
            days:
                ((widget.selectedWeek ??
                        widget.workspace.schedule.currentWeek) -
                    1) *
                7,
          ),
        )
      : campusWallDate(widget.event!.startsAt)!;
  late TimeOfDay _start = widget.event == null
      ? const TimeOfDay(hour: 8, minute: 0)
      : TimeOfDay.fromDateTime(campusWallDateTime(widget.event!.startsAt)!);
  late TimeOfDay _end = widget.event == null
      ? const TimeOfDay(hour: 9, minute: 35)
      : TimeOfDay.fromDateTime(campusWallDateTime(widget.event!.endsAt!)!);
  final _weeks = <int>{};
  bool _repeat = false;
  bool _busy = false;
  String _scope = 'single';
  String? _courseId;
  String? _message;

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
      final value = await widget.gateway.saveScheduleEvent(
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
      if (mounted) Navigator.pop(context, value);
    } catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: ThudoDialog(
      title: Text(widget.event == null ? '添加课程安排' : '编辑课程安排'),
      constraints: const BoxConstraints(minWidth: 320, maxWidth: 580),
      body: SizedBox(
        width: 520,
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
              if (widget.event == null &&
                  widget.workspace.courses.isNotEmpty) ...[
                ThudoSelect<String>(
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
              _foruiButton(
        context,
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                prefix: const Icon(Icons.calendar_today, size: 16),
                onPress: _busy
                    ? null
                    : () async {
                        final day = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: _first,
                          lastDate: _last,
                        );
                        if (day != null && mounted) setState(() => _date = day);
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
              const SizedBox(height: 10),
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
              if (widget.event == null) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('按周重复'),
                  value: _repeat,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          _repeat = value;
                          if (value && _weeks.isEmpty) {
                            _weeks.addAll(
                              List.generate(
                                widget.workspace.schedule.weekCount,
                                (i) => i + 1,
                              ),
                            );
                          }
                        }),
                ),
                if (_repeat) ...[
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final mode in ['每周', '单周', '双周', '清空'])
                        _foruiButton(
        context,
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: _busy
                              ? null
                              : () => setState(() {
                                  _weeks.clear();
                                  for (
                                    var i = 1;
                                    i <= widget.workspace.schedule.weekCount;
                                    i++
                                  ) {
                                    if (mode == '每周' ||
                                        (mode == '单周' && i.isOdd) ||
                                        (mode == '双周' && i.isEven)) {
                                      _weeks.add(i);
                                    }
                                  }
                                }),
                          child: Text(mode),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      for (
                        var week = 1;
                        week <= widget.workspace.schedule.weekCount;
                        week++
                      )
                        ThudoFilterPill(
                          label: '$week',
                          selected: _weeks.contains(week),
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
              ],
              if (widget.event != null &&
                  (_link(widget.workspace, widget.event!.id)?.seriesCount ??
                          1) >
                      1) ...[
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
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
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
          onPress: _busy ? null : () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        _foruiButton(
        context,
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: _busy ? null : _save,
          child: Text(_busy ? '保存中…' : '保存到我的课表'),
        ),
      ],
    ),
  );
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
    return PopScope(
      canPop: !_busy,
      child: ThudoDialog(
        title: const Text('关联网络学堂课程'),
        constraints: const BoxConstraints(minWidth: 320, maxWidth: 580),
        body: SizedBox(
          width: 520,
          height: 390,
          child: Column(
            children: [
              ThudoTextField(
                hint: '搜索课程、教师或课程号',
                prefixIcon: const Icon(Icons.search),
                onChanged: (value) => setState(() => _query = value),
              ),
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
              if (_busy) const LinearProgressIndicator(),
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
  builder: (_) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540, maxHeight: 640),
      child: _ScheduleDetails(
        event: event,
        workspace: workspace,
        gateway: gateway,
        runtime: runtime,
        onChanged: onChanged,
        onLogin: onLogin,
      ),
    ),
  ),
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
  bool _busy = false;
  String? _message;
  void _changed(ScheduleWorkspace value) {
    if (mounted) setState(() => _workspace = value);
    widget.onChanged(value);
  }

  Future<void> _change(String action, String scope) async {
    setState(() => _busy = true);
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
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final event =
        _workspace.schedule.events
            .where((e) => e.id == widget.event.id)
            .firstOrNull ??
        widget.event;
    final course = _course(_workspace, event.id);
    final link = _link(_workspace, event.id);
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                event.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(scheduleEventWhen(event)),
              if (event.location?.isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(event.location!),
                ),
              if (event.description?.isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(event.description!),
                ),
              if (_workspace.conflictIds.contains(event.id))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '与其他安排时间重叠',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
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
              if (course != null)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (widget.runtime
                        case final LearnAnnouncementsRuntimeGateway gateway)
                      _foruiButton(
        context,
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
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
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _foruiButton(
        context,
                    variant: FButtonVariant.primary,
                    size: FButtonSizeVariant.sm,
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
                    _foruiButton(
        context,
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      onPress: _busy
                          ? null
                          : () => _change('reset', 'single'),
                      child: const Text('恢复教务安排'),
                    ),
                  ThudoPopoverMenu<String>(
                    tooltip: '删除安排',
                    onSelected: (scope) => _change('delete', scope),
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
                      child: ThudoButton(
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                        onPress: _busy ? null : toggle,
                        child: const Text('删除'),
                      ),
                    ),
                  ),
                ],
              ),
              if (_message != null)
                Text(
                  _message!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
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
  bool _busy = false;
  String? _message;
  void _changed(ScheduleWorkspace value) {
    if (mounted) setState(() => _workspace = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final events =
        (_removed ? _workspace.removedEvents : _workspace.schedule.events)
            .where(
              (e) => '${e.title} ${e.location ?? ''} ${e.description ?? ''}'
                  .toLowerCase()
                  .contains(_query.toLowerCase()),
            )
            .toList();
    return ThudoDialog(
      title: const Text('课程与安排'),
      constraints: const BoxConstraints(minWidth: 340, maxWidth: 720),
      body: SizedBox(
        width: 660,
        height: 520,
        child: Column(
          children: [
            ThudoTextField(
              hint: '搜索课程、地点或教师',
              prefixIcon: const Icon(Icons.search),
              onChanged: (value) => setState(() => _query = value),
            ),
            Row(
              children: [
                ThudoFilterPill(
                  label: '已删除 ${_workspace.removedEvents.length}',
                  selected: _removed,
                  onPressed: () => setState(() => _removed = !_removed),
                ),
                const Spacer(),
                Text('${events.length} 次安排'),
              ],
            ),
            if (_message != null) Text(_message!),
            Expanded(
              child: events.isEmpty
                  ? const Center(child: Text('没有符合条件的安排'))
                  : ListView.builder(
                      itemCount: events.length,
                      itemBuilder: (context, index) {
                        final event = events[index];
                        final course = _course(_workspace, event.id);
                        return ThudoTile(
                          title: Text(event.title),
                          subtitle: Text(
                            '${scheduleEventWhen(event)}${event.location == null ? '' : ' · ${event.location}'}${_removed ? '' : '\n${course == null ? '未关联网络学堂' : '网络学堂：${course.title}'}'}',
                          ),
                          suffix: _removed
                              ? _foruiButton(
        context,
                                  variant: FButtonVariant.ghost,
                                  size: FButtonSizeVariant.sm,
                                  onPress: _busy
                                      ? null
                                      : () async {
                                          setState(() => _busy = true);
                                          try {
                                            _changed(
                                              await widget.gateway
                                                  .changeScheduleEvent(
                                                    eventId: event.id,
                                                    scope: 'single',
                                                    action: 'restore',
                                                  ),
                                            );
                                          } catch (error) {
                                            if (mounted) {
                                              setState(
                                                () => _message = _error(error),
                                              );
                                            }
                                          } finally {
                                            if (mounted) {
                                              setState(() => _busy = false);
                                            }
                                          }
                                        },
                                  child: const Text('恢复'),
                                )
                              : const Icon(Icons.chevron_right),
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
