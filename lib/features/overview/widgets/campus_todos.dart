import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import '../../info_portal/workbench_deadline_status.dart';

import '../../../core/core.dart'
    show
        ThudoActivityIndicator,
        ThudoAnimatedSwitcher,
        ThudoBreakpoints,
        ThudoCheckbox,
        ThudoCollapsibleSection,
        ThudoDialog,
        ThudoDivider,
        ThudoEqualRow,
        ThudoExpandChevron,
        ThudoFilterPill,
        ThudoIconButton,
        ThudoListSkeleton,
        ThudoMenuItem,
        ThudoMotion,
        ThudoPageScaffold,
        ThudoPopoverMenu,
        ThudoSegment,
        ThudoSegmentedBar,
        ThudoStatusPill,
        ThudoStatusTone,
        ThudoTappable,
        ThudoTextField,
        ThudoThemeExtension,
        hasForuiTheme,
        showThudoDialog;
import '../../../core/course_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:thukit/info_portal.dart' show InfoWorkbenchDeadline;
import 'package:thukit/registrar_calendar.dart' as registrar_sdk;

import '../../../core/service_data_sync.dart';
import '../../../data/app_storage_layout.dart';
import '../../../data/campus_clock.dart';
import '../../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../../../state/overview_controller.dart';

import '../../../state/thos_controller.dart';
import '../../../core/webview/campus_webview_models.dart'
    show openAuthenticatedWebView;
import '../../../state/thukit_info_portal_controller.dart'
    show infoPortalFailureMessage, infoWorkbenchSummaryProvider;
import '../../../state/thukit_registrar_controller.dart';
import '../../../data/experience_preferences.dart';
import '../../thos/thos_pending.dart';
import '../overview_data.dart';
import '../overview_theme.dart';
import 'overview_components.dart' hide ThudoStatusPill;
import 'overview_freshness.dart';
import 'overview_states.dart';

/// Filter options for campus todos across all sources.
enum CampusTodoSourceFilter {
  all,
  homework,
  exam,
  countdown,
  thos,
  custom;

  String get label => switch (this) {
    CampusTodoSourceFilter.all => '全部',
    CampusTodoSourceFilter.homework => '学堂作业',
    CampusTodoSourceFilter.exam => '考试',
    CampusTodoSourceFilter.countdown => '倒计时',
    CampusTodoSourceFilter.thos => 'THOS',
    CampusTodoSourceFilter.custom => '自定义',
  };
}

/// Normalized upcoming exam entry projected into the campus todos stream.
class ExamTodoItem {
  const ExamTodoItem({
    required this.id,
    required this.courseName,
    required this.courseCode,
    required this.courseSequence,
    required this.scheduleLabel,
    required this.location,
    required this.startWall,
    required this.endWall,
  });

  final String id;
  final String courseName;
  final String courseCode;
  final String courseSequence;
  final String scheduleLabel;
  final String location;
  final DateTime startWall;
  final DateTime endWall;
}

final RegExp _examTimeRangePattern = RegExp(
  r'(\d{1,2}):(\d{2})\s*(?:[-~–—至到]\s*(\d{1,2}):(\d{2}))?',
);

/// Projects registrar [exams] into deduplicated, chronologically sorted
/// upcoming [ExamTodoItem] entries, filtering out exams that have already ended.
List<ExamTodoItem> upcomingExamTodos(
  List<registrar_sdk.Exam> exams, {
  DateTime? now,
}) {
  if (exams.isEmpty) return const <ExamTodoItem>[];
  final nowWall = campusWallTime(now ?? DateTime.now());
  final todayWall = DateTime.utc(nowWall.year, nowWall.month, nowWall.day);
  final seenKeys = <String>{};
  final items = <ExamTodoItem>[];

  for (final exam in exams) {
    final name = exam.courseName.trim();
    if (name.isEmpty) continue;
    final month = exam.month;
    final day = exam.day;
    if (month < 1 || month > 12 || day < 1 || day > 31) {
      continue;
    }

    var year = todayWall.year;
    var examDate = DateTime.utc(year, month, day);
    if (examDate.month != month || examDate.day != day) {
      continue;
    }
    if (examDate.isBefore(todayWall.subtract(const Duration(days: 60)))) {
      year += 1;
      examDate = DateTime.utc(year, month, day);
    }

    final scheduleLabel = exam.scheduleLabel.trim();
    final match = _examTimeRangePattern.firstMatch(scheduleLabel);
    var startHour = 8;
    var startMinute = 0;
    var endHour = 23;
    var endMinute = 59;
    if (match != null) {
      startHour = (int.tryParse(match.group(1) ?? '') ?? 8).clamp(0, 23);
      startMinute = (int.tryParse(match.group(2) ?? '') ?? 0).clamp(0, 59);
      if (match.group(3) != null && match.group(4) != null) {
        endHour = (int.tryParse(match.group(3) ?? '') ?? startHour).clamp(0, 23);
        endMinute = (int.tryParse(match.group(4) ?? '') ?? startMinute).clamp(0, 59);
      } else {
        final endEstimate = DateTime.utc(
          examDate.year,
          examDate.month,
          examDate.day,
          startHour,
          startMinute,
        ).add(const Duration(hours: 2));
        endHour = endEstimate.hour;
        endMinute = endEstimate.minute;
      }
    }

    final startWall = DateTime.utc(
      examDate.year,
      examDate.month,
      examDate.day,
      startHour,
      startMinute,
    );
    final endWall = DateTime.utc(
      examDate.year,
      examDate.month,
      examDate.day,
      endHour,
      endMinute,
    );
    if (endWall.isBefore(nowWall)) {
      continue;
    }

    final code = exam.courseCode.trim();
    final seq = exam.courseSequence.trim();
    final dedupeKey = code.isNotEmpty
        ? '$code|$seq|$year-$month-$day|$startHour:$startMinute'
        : '$name|$year-$month-$day|$startHour:$startMinute';
    if (!seenKeys.add(dedupeKey)) continue;

    items.add(
      ExamTodoItem(
        id: dedupeKey,
        courseName: name,
        courseCode: code,
        courseSequence: seq,
        scheduleLabel: scheduleLabel.isNotEmpty
            ? scheduleLabel
            : '$month月$day日',
        location: exam.location.trim(),
        startWall: startWall,
        endWall: endWall,
      ),
    );
  }

  items.sort((a, b) => a.startWall.compareTo(b.startWall));
  return items;
}

/// Builds the aggregated ServiceCard glance data for the `thos` ("待办事项" / "办事待办")
/// card by combining upcoming homework, upcoming exams, THOS pending tasks, and
/// uncompleted custom todos so the card count matches [CampusTodosPage].
ServiceGlanceData buildAggregatedTodosGlance({
  OverviewData? overview,
  int thosCount = 0,
  String? firstThosTitle,
  List<CustomTodoItem> customTodos = const <CustomTodoItem>[],
  List<registrar_sdk.Exam> exams = const <registrar_sdk.Exam>[],
  List<InfoWorkbenchDeadline> deadlines = const <InfoWorkbenchDeadline>[],
  String source = 'live',
  String status = 'complete',
  String generatedAt = '',
  DateTime? now,
}) {
  final homeworkCount = () {
    if (overview == null) return 0;
    if (overview.todos.isNotEmpty) {
      return partitionTodos(overview.todos, now: now).upcoming.length;
    }
    return overview.pendingTodoCount ?? 0;
  }();
  final upcomingExams = upcomingExamTodos(exams, now: now);
  final examCount = upcomingExams.length;
  final countdownCount = deadlines.length;
  final customCount = customTodos.where((item) => !item.completed).length;
  final totalCount =
      homeworkCount + examCount + countdownCount + thosCount + customCount;

  final parts = <String>[
    if (homeworkCount > 0) '作业 $homeworkCount',
    if (examCount > 0) '考试 $examCount',
    if (countdownCount > 0) '倒计时 $countdownCount',
    if (thosCount > 0) '办事 $thosCount',
    if (customCount > 0) '自定义 $customCount',
  ];

  final detail = parts.isNotEmpty
      ? parts.join(' · ')
      : (firstThosTitle != null && firstThosTitle.trim().isNotEmpty
            ? firstThosTitle.trim()
            : '学堂作业 · 考试 · 办事待办');

  final chipLabel = totalCount == 0
      ? '全部已清'
      : examCount > 0
      ? '含 $examCount 场考试'
      : (totalCount <= 3 ? '待处理' : '待办较多');

  return ServiceGlanceData(
    headline: totalCount == 0 ? '暂无待办' : '$totalCount 项待办',
    detail: detail,
    source: source,
    status: status,
    generatedAt: generatedAt,
    visualSpec: GlanceEventBadgeSpec(
      topLabel: '待办',
      mainLabel: '$totalCount',
      chipLabel: chipLabel,
      highlight: totalCount > 0,
    ),
  );
}

/// Locally persisted user-created todo item.
class CustomTodoItem {
  const CustomTodoItem({
    required this.id,
    required this.title,
    this.dueAt,
    this.note,
    this.completed = false,
    required this.createdAt,
  });

  final String id;
  final String title;
  final DateTime? dueAt;
  final String? note;
  final bool completed;
  final DateTime createdAt;

  CustomTodoItem copyWith({
    String? id,
    String? title,
    DateTime? dueAt,
    bool clearDueAt = false,
    String? note,
    bool clearNote = false,
    bool? completed,
    DateTime? createdAt,
  }) {
    return CustomTodoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
      note: clearNote ? null : (note ?? this.note),
      completed: completed ?? this.completed,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    if (dueAt != null) 'dueAt': dueAt!.toUtc().toIso8601String(),
    if (note != null && note!.isNotEmpty) 'note': note,
    'completed': completed,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  static CustomTodoItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    if (id is! String || id.isEmpty || title is! String || title.trim().isEmpty) {
      return null;
    }
    final rawDue = raw['dueAt'];
    final rawNote = raw['note'];
    final rawCreated = raw['createdAt'];
    return CustomTodoItem(
      id: id,
      title: title.trim(),
      dueAt: rawDue is String ? DateTime.tryParse(rawDue) : null,
      note: rawNote is String && rawNote.trim().isNotEmpty
          ? rawNote.trim()
          : null,
      completed: raw['completed'] == true,
      createdAt: (rawCreated is String ? DateTime.tryParse(rawCreated) : null) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CustomTodoItem &&
      other.id == id &&
      other.title == title &&
      other.dueAt == dueAt &&
      other.note == note &&
      other.completed == completed &&
      other.createdAt == createdAt;

  @override
  int get hashCode =>
      Object.hash(id, title, dueAt, note, completed, createdAt);
}

abstract interface class CustomTodoStore {
  Future<List<CustomTodoItem>> load();

  Future<void> save(List<CustomTodoItem> items);
}

class FileCustomTodoStore implements CustomTodoStore {
  const FileCustomTodoStore({this.supportDirectoryProvider});

  final Future<Directory> Function()? supportDirectoryProvider;

  Future<File?> _resolveFile() async {
    final layout = await AppStorageLayout.resolveDefault(
      supportDirectoryProvider: supportDirectoryProvider,
    );
    return layout?.campusTodosFile;
  }

  @override
  Future<List<CustomTodoItem>> load() async {
    final file = await _resolveFile();
    if (file == null || !await file.exists()) {
      return const <CustomTodoItem>[];
    }
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      final List<Object?>? entries;
      if (decoded is Map<String, dynamic> && decoded['items'] is List) {
        entries = (decoded['items'] as List).cast<Object?>();
      } else if (decoded is List) {
        entries = decoded.cast<Object?>();
      } else {
        entries = null;
      }
      if (entries == null) return const <CustomTodoItem>[];
      return [
        for (final entry in entries) ?CustomTodoItem.fromJson(entry),
      ];
    } on Object {
      return const <CustomTodoItem>[];
    }
  }

  @override
  Future<void> save(List<CustomTodoItem> items) async {
    final file = await _resolveFile();
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode(<String, Object?>{
          'version': 1,
          'items': [for (final item in items) item.toJson()],
        }),
        flush: true,
      );
      if (await file.exists()) {
        await file.delete();
      }
      await tmp.rename(file.path);
    } on Object {
      // Keep in-memory todo updates responsive even if disk write fails.
    }
  }
}

final customTodoStoreProvider = Provider<CustomTodoStore>(
  (ref) => const FileCustomTodoStore(),
);

final customTodosProvider =
    NotifierProvider<CustomTodosController, List<CustomTodoItem>>(
      CustomTodosController.new,
    );

class CustomTodosController extends Notifier<List<CustomTodoItem>> {
  int _mutationVersion = 0;
  int _idSequence = 0;

  @override
  List<CustomTodoItem> build() {
    _mutationVersion = 0;
    final store = ref.watch(customTodoStoreProvider);
    unawaited(_hydrate(store, version: _mutationVersion));
    return const <CustomTodoItem>[];
  }

  Future<void> _hydrate(CustomTodoStore store, {required int version}) async {
    final loaded = await store.load();
    if (!ref.mounted || _mutationVersion != version) return;
    state = List.unmodifiable(_sorted(loaded));
    ServiceDataSyncBus.instance.notifyUpdated('thos');
  }

  /// Explicitly reloads persisted custom todos from [CustomTodoStore].
  Future<void> reload() async {
    final version = ++_mutationVersion;
    final store = ref.read(customTodoStoreProvider);
    final loaded = await store.load();
    if (!ref.mounted || _mutationVersion != version) return;
    state = List.unmodifiable(_sorted(loaded));
    ServiceDataSyncBus.instance.notifyUpdated('thos');
  }

  Future<CustomTodoItem> add({
    required String title,
    DateTime? dueAt,
    String? note,
    DateTime? now,
  }) async {
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title', '待办标题不能为空');
    }
    final normalizedNote = note?.trim();
    final createdAt = (now ?? DateTime.now()).toUtc();
    _idSequence++;
    final item = CustomTodoItem(
      id: 'custom-${createdAt.microsecondsSinceEpoch}-$_idSequence',
      title: normalizedTitle,
      dueAt: dueAt,
      note: normalizedNote == null || normalizedNote.isEmpty
          ? null
          : normalizedNote,
      completed: false,
      createdAt: createdAt,
    );
    _mutationVersion++;
    final next = List<CustomTodoItem>.unmodifiable(_sorted([...state, item]));
    state = next;
    await ref.read(customTodoStoreProvider).save(next);
    return item;
  }

  Future<void> toggleCompleted(String id) async {
    final idx = state.indexWhere((item) => item.id == id);
    if (idx < 0) return;
    _mutationVersion++;
    final updated = [
      for (final item in state)
        if (item.id == id)
          item.copyWith(completed: !item.completed)
        else
          item,
    ];
    final next = List<CustomTodoItem>.unmodifiable(_sorted(updated));
    state = next;
    await ref.read(customTodoStoreProvider).save(next);
  }

  Future<void> update({
    required String id,
    required String title,
    DateTime? dueAt,
    bool clearDueAt = false,
    String? note,
    bool clearNote = false,
  }) async {
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title', '待办标题不能为空');
    }
    final idx = state.indexWhere((item) => item.id == id);
    if (idx < 0) return;
    final normalizedNote = note?.trim();
    _mutationVersion++;
    final updated = [
      for (final item in state)
        if (item.id == id)
          item.copyWith(
            title: normalizedTitle,
            dueAt: dueAt,
            clearDueAt: clearDueAt,
            note: normalizedNote == null || normalizedNote.isEmpty
                ? null
                : normalizedNote,
            clearNote:
                clearNote ||
                normalizedNote == null ||
                normalizedNote.isEmpty,
          )
        else
          item,
    ];
    final next = List<CustomTodoItem>.unmodifiable(_sorted(updated));
    state = next;
    await ref.read(customTodoStoreProvider).save(next);
  }

  Future<void> restore(CustomTodoItem item) async {
    if (state.any((existing) => existing.id == item.id)) return;
    _mutationVersion++;
    final next = List<CustomTodoItem>.unmodifiable(_sorted([...state, item]));
    state = next;
    await ref.read(customTodoStoreProvider).save(next);
  }

  Future<void> remove(String id) async {
    final updated = [
      for (final item in state)
        if (item.id != id) item,
    ];
    if (updated.length == state.length) return;
    _mutationVersion++;
    final next = List<CustomTodoItem>.unmodifiable(_sorted(updated));
    state = next;
    await ref.read(customTodoStoreProvider).save(next);
  }

  static List<CustomTodoItem> _sorted(List<CustomTodoItem> items) {
    final copy = [...items];
    copy.sort((a, b) {
      if (a.completed != b.completed) {
        return a.completed ? 1 : -1;
      }
      if (a.dueAt != null && b.dueAt != null) {
        final cmp = a.dueAt!.compareTo(b.dueAt!);
        if (cmp != 0) return cmp;
      } else if (a.dueAt != null || b.dueAt != null) {
        return a.dueAt != null ? -1 : 1;
      }
      return b.createdAt.compareTo(a.createdAt);
    });
    return copy;
  }
}

/// Opens a [ThudoDialog] to create a new custom personal todo.
Future<CustomTodoItem?> showCreateCustomTodoDialog(
  BuildContext context,
  WidgetRef ref, {
  DateTime? now,
}) async {
  final result = await showThudoDialog<_CreateCustomTodoDraft>(
    context: context,
    builder: (context) => _CreateCustomTodoDialog(now: now),
  );
  if (result == null) return null;
  return ref
      .read(customTodosProvider.notifier)
      .add(
        title: result.title,
        dueAt: result.dueAt,
        note: result.note,
        now: now,
      );
}

/// Opens a [ThudoDialog] to edit an existing custom personal todo.
Future<void> showEditCustomTodoDialog(
  BuildContext context,
  WidgetRef ref,
  CustomTodoItem item, {
  DateTime? now,
}) async {
  final result = await showThudoDialog<_CreateCustomTodoDraft>(
    context: context,
    builder: (context) => _CreateCustomTodoDialog(
      initialItem: item,
      now: now,
    ),
  );
  if (result == null) return;
  await ref
      .read(customTodosProvider.notifier)
      .update(
        id: item.id,
        title: result.title,
        dueAt: result.dueAt,
        clearDueAt: result.dueAt == null,
        note: result.note,
        clearNote: result.note == null,
      );
}

class _CreateCustomTodoDraft {
  const _CreateCustomTodoDraft({
    required this.title,
    this.dueAt,
    this.note,
  });

  final String title;
  final DateTime? dueAt;
  final String? note;
}

class _CreateCustomTodoDialog extends StatefulWidget {
  const _CreateCustomTodoDialog({this.initialItem, this.now});

  final CustomTodoItem? initialItem;
  final DateTime? now;

  @override
  State<_CreateCustomTodoDialog> createState() =>
      _CreateCustomTodoDialogState();
}

class _CreateCustomTodoDialogState extends State<_CreateCustomTodoDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _noteController;
  DateTime? _dueAt;
  String? _validationError;

  bool get _isEditing => widget.initialItem != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialItem;
    _titleController = TextEditingController(text: initial?.title ?? '');
    _noteController = TextEditingController(text: initial?.note ?? '');
    _dueAt = initial?.dueAt?.toLocal();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final anchor = widget.now ?? DateTime.now();
    final initial = _dueAt ?? anchor;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(anchor.year - 1),
      lastDate: DateTime(anchor.year + 5),
    );
    if (picked == null || !mounted) return;
    final hour = _dueAt?.hour ?? 23;
    final minute = _dueAt?.minute ?? 59;
    setState(() {
      _dueAt = DateTime(picked.year, picked.month, picked.day, hour, minute);
    });
  }

  void _applyQuickDueDate(DateTime targetDate) {
    final hour = _dueAt?.hour ?? 23;
    final minute = _dueAt?.minute ?? 59;
    setState(() {
      _dueAt = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        hour,
        minute,
      );
    });
  }

  bool _isSameCalendarDay(DateTime? a, DateTime b) =>
      a != null && a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _pickDueTime() async {
    final base = _dueAt ?? widget.now ?? DateTime.now();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _dueAt?.hour ?? 23,
        minute: _dueAt?.minute ?? 59,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dueAt = DateTime(
        base.year,
        base.month,
        base.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  void _submit() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _validationError = '请输入待办标题');
      return;
    }
    final note = _noteController.text.trim();
    Navigator.of(context).pop(
      _CreateCustomTodoDraft(
        title: title,
        dueAt: _dueAt,
        note: note.isEmpty ? null : note,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final dialogMinWidth = viewportWidth < 360 ? 260.0 : 320.0;
    final dialogMaxWidth = (viewportWidth * 0.92).clamp(320.0, 480.0);

    final anchor = widget.now ?? DateTime.now();
    final today = DateTime(anchor.year, anchor.month, anchor.day);
    final tomorrow = today.add(const Duration(days: 1));
    final thisSunday = today.add(
      Duration(days: DateTime.sunday - today.weekday),
    );

    final dueLabel = _dueAt == null
        ? '未设置截止日期'
        : DateFormat('yyyy年M月d日').format(_dueAt!);
    final timeLabel = _dueAt == null
        ? '23:59'
        : DateFormat('HH:mm').format(_dueAt!);
    return ThudoDialog(
      title: Text(_isEditing ? '编辑待办' : '新建待办'),
      constraints: BoxConstraints(
        minWidth: dialogMinWidth,
        maxWidth: dialogMaxWidth,
      ),
      body: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ThudoTextField(
              key: CampusTodoCard.customTodoTitleFieldKey,
              controller: _titleController,
              autofocus: true,
              textInputAction: TextInputAction.next,
              label: const Text('待办标题'),
              hint: '例如：准备组会汇报材料',
              error: _validationError == null ? null : Text(_validationError!),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            Text(
              '截止时间',
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                ThudoFilterPill(
                  key: const ValueKey('custom-todo-quick-today'),
                  label: '今天',
                  icon: Icons.today_rounded,
                  selected: _isSameCalendarDay(_dueAt, today),
                  expand: false,
                  onPressed: () => _applyQuickDueDate(today),
                ),
                ThudoFilterPill(
                  key: const ValueKey('custom-todo-quick-tomorrow'),
                  label: '明天',
                  icon: Icons.wb_sunny_outlined,
                  selected: _isSameCalendarDay(_dueAt, tomorrow),
                  expand: false,
                  onPressed: () => _applyQuickDueDate(tomorrow),
                ),
                ThudoFilterPill(
                  key: const ValueKey('custom-todo-quick-sunday'),
                  label: '本周日',
                  icon: Icons.weekend_outlined,
                  selected: _isSameCalendarDay(_dueAt, thisSunday),
                  expand: false,
                  onPressed: () => _applyQuickDueDate(thisSunday),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _foruiSafe(
                    context,
                    FButton(
                      key: CampusTodoCard.customTodoDueDateButtonKey,
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.max,
                      onPress: _pickDueDate,
                      prefix: const Icon(Icons.event_outlined, size: 16),
                      child: Text(
                        dueLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                if (_dueAt != null) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: _foruiSafe(
                      context,
                      FButton(
                        key: CampusTodoCard.customTodoDueTimeButtonKey,
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.max,
                        onPress: _pickDueTime,
                        prefix: const Icon(Icons.schedule_outlined, size: 15),
                        child: Text(
                          timeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  ThudoIconButton(
                    tooltip: '清除截止时间',
                    onPressed: () => setState(() => _dueAt = null),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            ThudoTextField(
              key: CampusTodoCard.customTodoNoteFieldKey,
              controller: _noteController,
              minLines: 2,
              maxLines: 4,
              label: const Text('备注（可选）'),
              hint: '补充地点、注意事项或链接说明',
            ),
          ],
        ),
      ),
      actions: [
        _foruiSafe(
          context,
          FButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ),
        _foruiSafe(
          context,
          FButton(
            key: CampusTodoCard.customTodoSubmitButtonKey,
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: _submit,
            child: const Text('保存'),
          ),
        ),
      ],
    );
  }
}

/// One card for Rust-owned assignment deadlines, online service hall tasks,
/// and locally persisted custom personal todos. Each source keeps its own
/// loading, error and provenance state, so an unavailable source is never
/// rendered as a verified empty list.
class CampusTodosSection extends StatelessWidget {
  const CampusTodosSection({
    super.key,
    this.onViewAll,
    this.onHomeworkTap,
    this.onLogin,
    this.now,
  });

  final VoidCallback? onViewAll;
  final ValueChanged<TodoItem>? onHomeworkTap;
  final VoidCallback? onLogin;
  final DateTime? now;

  @override
  Widget build(BuildContext context) => CampusTodoCard(
    onViewAll: onViewAll,
    onHomeworkTap: onHomeworkTap,
    onLogin: onLogin,
    now: now,
  );
}

class CampusTodoCard extends ConsumerStatefulWidget {
  const CampusTodoCard({
    super.key,
    this.preview = true,
    this.title = '待办事项',
    this.onViewAll,
    this.onHomeworkTap,
    this.onHallTap,
    this.onLogin,
    this.now,
  });

  static const previewTotalLimit = 3;

  static const Key overdueCountBadgeKey = Key('campus_todos_overdue_badge');
  static const Key overdueSectionToggleKey = Key('campus_todos_overdue_toggle');
  static const Key overdueSectionCountKey = Key('campus_todos_overdue_count');
  static const Key addCustomTodoButtonKey = Key('campus_todos_add_custom');
  static const Key customTodoTitleFieldKey = Key('custom_todo_title_field');
  static const Key customTodoNoteFieldKey = Key('custom_todo_note_field');
  static const Key customTodoDueDateButtonKey = Key('custom_todo_due_button');
  static const Key customTodoDueTimeButtonKey = Key('custom_todo_time_button');
  static const Key customTodoSubmitButtonKey = Key('custom_todo_submit_button');

  static Key filterChipKey(CampusTodoSourceFilter filter) =>
      Key('campus_todos_filter_${filter.name}');

  final bool preview;

  /// `null` suppresses the card header, for pages whose app bar already names
  /// the section.
  final String? title;
  final VoidCallback? onViewAll;
  final ValueChanged<TodoItem>? onHomeworkTap;
  final VoidCallback? onHallTap;
  final VoidCallback? onLogin;
  final DateTime? now;

  @override
  ConsumerState<CampusTodoCard> createState() => _CampusTodoCardState();
}

class _CampusTodoCardState extends ConsumerState<CampusTodoCard> {
  CampusTodoSourceFilter _filter = CampusTodoSourceFilter.all;

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(overviewProvider);
    final thos = ref.watch(thosPendingProvider);
    final customTodos = ref.watch(customTodosProvider);
    final examsAsync = ref.watch(thuKitExamsProvider);
    final workbenchAsync = ref.watch(infoWorkbenchSummaryProvider);
    final data = overview.value;
    final thosData = thos.value;
    final examsData =
        examsAsync.value?.data.exams ?? const <registrar_sdk.Exam>[];
    final workbenchDeadlines =
        [
          ...(workbenchAsync.value?.deadlines ??
              const <InfoWorkbenchDeadline>[]),
        ]..sort((a, b) => compareWorkbenchDeadlines(a, b, now: widget.now));

    final homework = data?.todos ?? const <TodoItem>[];
    final hall = thosData?.items ?? const <ThosTaskData>[];
    final upcomingExams = upcomingExamTodos(examsData, now: widget.now);
    final (:upcoming, :overdue) = partitionTodos(homework, now: widget.now);
    final upcomingHomework = upcoming;
    final overdueHomework = overdue;

    final showHomework =
        _filter == CampusTodoSourceFilter.all ||
        _filter == CampusTodoSourceFilter.homework;
    final showExam =
        _filter == CampusTodoSourceFilter.all ||
        _filter == CampusTodoSourceFilter.exam;
    final showCountdown =
        _filter == CampusTodoSourceFilter.all ||
        _filter == CampusTodoSourceFilter.countdown;
    final showHall =
        _filter == CampusTodoSourceFilter.all ||
        _filter == CampusTodoSourceFilter.thos;
    final showCustom =
        _filter == CampusTodoSourceFilter.all ||
        _filter == CampusTodoSourceFilter.custom;

    final homeworkLoading = showHomework && overview.isLoading && data == null;
    final examLoading =
        _filter == CampusTodoSourceFilter.exam &&
        examsAsync.isLoading &&
        !examsAsync.hasValue;
    final hallLoading = showHall && thos.isLoading && thosData == null;
    final countdownLoading =
        _filter == CampusTodoSourceFilter.countdown &&
        workbenchAsync.isLoading &&
        !workbenchAsync.hasValue;
    final String? countdownError =
        _filter == CampusTodoSourceFilter.countdown &&
            workbenchAsync.hasError &&
            !workbenchAsync.hasValue
        ? infoPortalFailureMessage(workbenchAsync.error!)
        : null;
    final String? examError =
        _filter == CampusTodoSourceFilter.exam &&
            examsAsync.hasError &&
            !examsAsync.hasValue
        ? registrarFailureMessage(examsAsync.error!)
        : null;

    final String? homeworkError;
    if (!showHomework) {
      homeworkError = null;
    } else if (overview.hasError && data == null) {
      homeworkError = runtimeErrorMessage(overview.error!);
    } else if (!homeworkLoading &&
        (data == null || data.source == OverviewSource.unknown)) {
      homeworkError = '概览数据未确认';
    } else {
      homeworkError = data?.sectionErrors.todos;
    }

    final String? hallError;
    if (!showHall) {
      hallError = null;
    } else if (thos.hasError && thosData == null) {
      hallError = thosErrorMessage(thos.error!);
    } else if (!hallLoading && thosData == null) {
      hallError = '待办暂时无法加载';
    } else {
      hallError = null;
    }

    final pendingCustomCount = customTodos
        .where((item) => !item.completed)
        .length;

    final verifiedEmpty = switch (_filter) {
      CampusTodoSourceFilter.all =>
        !homeworkLoading &&
            homeworkError == null &&
            data != null &&
            data.source != OverviewSource.unknown &&
            upcomingHomework.isEmpty &&
            overdueHomework.isEmpty &&
            upcomingExams.isEmpty &&
            workbenchDeadlines.isEmpty &&
            !hallLoading &&
            hallError == null &&
            thosData != null &&
            thosData.complete &&
            hall.isEmpty &&
            customTodos.isEmpty,
      CampusTodoSourceFilter.homework =>
        !homeworkLoading &&
            homeworkError == null &&
            data != null &&
            data.source != OverviewSource.unknown &&
            upcomingHomework.isEmpty &&
            overdueHomework.isEmpty,
      CampusTodoSourceFilter.exam =>
        !examLoading && examError == null && upcomingExams.isEmpty,
      CampusTodoSourceFilter.countdown =>
        !countdownLoading &&
            countdownError == null &&
            workbenchDeadlines.isEmpty,
      CampusTodoSourceFilter.thos =>
        !hallLoading &&
            hallError == null &&
            thosData != null &&
            thosData.complete &&
            hall.isEmpty,
      CampusTodoSourceFilter.custom => customTodos.isEmpty,
    };

    final eligibleCustom = showCustom ? customTodos : const <CustomTodoItem>[];
    final eligibleExams = showExam && examError == null
        ? upcomingExams
        : const <ExamTodoItem>[];
    final eligibleCountdowns = showCountdown && countdownError == null
        ? workbenchDeadlines
        : const <InfoWorkbenchDeadline>[];
    final eligibleHomework = showHomework && homeworkError == null
        ? upcomingHomework
        : const <TodoItem>[];
    final eligibleHall = showHall && hallError == null
        ? hall
        : const <ThosTaskData>[];
    var remainingPreviewSlots = widget.preview
        ? CampusTodoCard.previewTotalLimit
        : null;
    List<T> slicePreview<T>(List<T> items) {
      final limit = remainingPreviewSlots;
      if (limit == null) return items;
      if (limit <= 0) return const [];
      final taken = items.take(limit).toList(growable: false);
      remainingPreviewSlots = limit - taken.length;
      return taken;
    }

    final customRows = slicePreview(eligibleCustom);
    final examRows = slicePreview(eligibleExams);
    final countdownRows = slicePreview(eligibleCountdowns);
    final homeworkRows = slicePreview(eligibleHomework);
    final hallRows = slicePreview(eligibleHall);
    final visibleOverdueHomework = showHomework && homeworkError == null
        ? overdueHomework
        : const <TodoItem>[];

    final hallTap = widget.onHallTap ?? widget.onViewAll;
    final refreshing =
        (data?.isRefreshing ?? false) ||
        (overview.isLoading && data != null) ||
        (thos.isLoading && thosData != null);

    final allHomeworkOverdueOnly =
        widget.preview &&
        showHomework &&
        !homeworkLoading &&
        homeworkError == null &&
        data != null &&
        upcomingHomework.isEmpty &&
        visibleOverdueHomework.isNotEmpty &&
        (!showExam || upcomingExams.isEmpty) &&
        (!showCountdown || workbenchDeadlines.isEmpty) &&
        (!showHall || (!hallLoading && hallError == null && hall.isEmpty)) &&
        (!showCustom || customTodos.isEmpty);

    void refreshCard() {
      unawaited(ref.read(overviewProvider.notifier).refresh());
      if (thosData != null || thos.hasError) {
        unawaited(ref.read(thosPendingProvider.notifier).refresh());
      }
      if (examsAsync.hasValue || examsAsync.hasError) {
        unawaited(ref.read(thuKitExamsProvider.notifier).refresh());
      }
      if (workbenchAsync.hasValue || workbenchAsync.hasError) {
        ref.invalidate(infoWorkbenchSummaryProvider);
      }
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);

    final showSummaryOverdueChip =
        !verifiedEmpty &&
        !allHomeworkOverdueOnly &&
        showHomework &&
        data != null &&
        homeworkError == null &&
        visibleOverdueHomework.isNotEmpty;

    final segments = <ThudoSegment>[
      if (!verifiedEmpty &&
          !allHomeworkOverdueOnly &&
          showHomework &&
          data != null &&
          homeworkError == null &&
          upcomingHomework.isNotEmpty)
        ThudoSegment(
          value: upcomingHomework.length.toDouble(),
          color: scheme.primary,
          label: '作业 ${upcomingHomework.length}',
          onTap: () => setState(() => _filter = CampusTodoSourceFilter.homework),
        ),
      if (!verifiedEmpty &&
          !allHomeworkOverdueOnly &&
          showExam &&
          examError == null &&
          upcomingExams.isNotEmpty)
        ThudoSegment(
          value: upcomingExams.length.toDouble(),
          color: tokens.warning,
          label: '考试 ${upcomingExams.length}',
          onTap: () => setState(() => _filter = CampusTodoSourceFilter.exam),
        ),
      if (!verifiedEmpty &&
          !allHomeworkOverdueOnly &&
          showCountdown &&
          countdownError == null &&
          workbenchDeadlines.isNotEmpty)
        ThudoSegment(
          value: workbenchDeadlines.length.toDouble(),
          color: tokens.info,
          label: '倒计时 ${workbenchDeadlines.length}',
          onTap: () =>
              setState(() => _filter = CampusTodoSourceFilter.countdown),
        ),
      if (!verifiedEmpty &&
          !allHomeworkOverdueOnly &&
          showHall &&
          thosData != null &&
          hallError == null &&
          hall.isNotEmpty)
        ThudoSegment(
          value: hall.length.toDouble(),
          color: tokens.info,
          label: thosData.complete
              ? '服务大厅 ${hall.length}'
              : '服务大厅已读 ${hall.length}',
          onTap: () => setState(() => _filter = CampusTodoSourceFilter.thos),
        ),
      if (!verifiedEmpty &&
          !allHomeworkOverdueOnly &&
          showCustom &&
          pendingCustomCount > 0)
        ThudoSegment(
          value: pendingCustomCount.toDouble(),
          color: tokens.success,
          label: '自定义 $pendingCustomCount',
          onTap: () => setState(() => _filter = CampusTodoSourceFilter.custom),
        ),
      if (showSummaryOverdueChip)
        ThudoSegment(
          value: visibleOverdueHomework.length.toDouble(),
          color: tokens.danger,
          onTap: widget.preview ? widget.onViewAll : null,
        ),
    ];

    final emptyMessage = switch (_filter) {
      CampusTodoSourceFilter.all => '暂无待办',
      CampusTodoSourceFilter.homework => '暂无学堂作业',
      CampusTodoSourceFilter.exam => '暂无即将到来的考试',
      CampusTodoSourceFilter.countdown => '暂无重要倒计时',
      CampusTodoSourceFilter.thos => '暂无 THOS 待办',
      CampusTodoSourceFilter.custom => '暂无自定义待办',
    };

    final hasCachedOverview =
        data != null && data.source != OverviewSource.unknown;
    final showInitialSkeleton =
        !hasCachedOverview &&
        (homeworkLoading || examLoading || countdownLoading || hallLoading) &&
        customRows.isEmpty &&
        examRows.isEmpty &&
        countdownRows.isEmpty &&
        homeworkRows.isEmpty &&
        hallRows.isEmpty &&
        visibleOverdueHomework.isEmpty &&
        homeworkError == null &&
        examError == null &&
        countdownError == null &&
        hallError == null;
    final showSwrProgress =
        !showInitialSkeleton &&
        (refreshing ||
            homeworkLoading ||
            examLoading ||
            countdownLoading ||
            hallLoading);

    return ThudoSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.title != null)
            ThudoSectionHeader(
              title: widget.title!,
              actionLabel: '全部',
              onAction: widget.onViewAll,
              statusBuilder: data != null && data.source != OverviewSource.unknown
                  ? (compact) => OverviewFreshnessBadge(
                      scope: '待办',
                      source: data.source,
                      freshness: data.freshness,
                      generatedAt: data.generatedAt,
                      showTag: !compact,
                    )
                  : null,
              onRefresh: refreshCard,
              refreshing: refreshing || showSwrProgress,
              refreshTooltip: '刷新待办事项',
            ),
          _TodoToolbar(
            selectedFilter: _filter,
            onFilterChanged: (next) => setState(() => _filter = next),
            onAddCustomTodo: () =>
                showCreateCustomTodoDialog(context, ref, now: widget.now),
          ),
          const SizedBox(height: 4),
          ThudoAnimatedSwitcher(
            duration: ThudoMotion.normal,
            child: showInitialSkeleton
                ? Semantics(
                    key: ValueKey(('todos-loading', _filter)),
                    container: true,
                    liveRegion: true,
                    label: '正在加载待办事项',
                    child: const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: ThudoListSkeleton(itemCount: 3, dense: true),
                    ),
                  )
                : verifiedEmpty
                ? KeyedSubtree(
                    key: ValueKey(('todos-empty', _filter)),
                    child: OverviewInlineEmptyState(
                      icon: Icons.task_alt,
                      message: emptyMessage,
                      accentColor: tokens.success,
                    ),
                  )
                : KeyedSubtree(
                    key: ValueKey(('todos-content', _filter)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
            if (allHomeworkOverdueOnly)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.task_alt,
                      size: 18,
                      color: ThudoColors.of(context).muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '暂无未过期作业',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: ThudoColors.of(context).muted,
                            ),
                          ),
                          _OverdueCountBadge(
                            key: CampusTodoCard.overdueCountBadgeKey,
                            count: visibleOverdueHomework.length,
                            onTap: widget.onViewAll,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else if (segments.isNotEmpty || showSummaryOverdueChip)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (segments.isNotEmpty)
                      ThudoSegmentedBar(
                        segments: segments,
                        height: 6,
                        gap: 2,
                        borderRadius: 3,
                        showLegend: true,
                      ),
                    if (showSummaryOverdueChip)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _OverdueCountBadge(
                            key: CampusTodoCard.overdueCountBadgeKey,
                            count: visibleOverdueHomework.length,
                            onTap: widget.preview ? widget.onViewAll : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            for (final item in customRows)
              _CustomTodoRow(
                item: item,
                now: widget.now,
                onToggle: () => ref
                    .read(customTodosProvider.notifier)
                    .toggleCompleted(item.id),
                onEdit: () =>
                    showEditCustomTodoDialog(context, ref, item, now: widget.now),
                onDelete: () {
                  unawaited(
                    ref.read(customTodosProvider.notifier).remove(item.id),
                  );
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  if (messenger != null) {
                    messenger
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text('已删除「${item.title}」'),
                          duration: const Duration(seconds: 4),
                          action: SnackBarAction(
                            label: '撤销',
                            onPressed: () {
                              unawaited(
                                ref
                                    .read(customTodosProvider.notifier)
                                    .restore(item),
                              );
                            },
                          ),
                        ),
                      );
                  }
                },
              ),
            for (final exam in examRows)
              _ExamTodoRow(exam: exam, now: widget.now),
            if (examError != null)
              _TodoSourceMessage(
                message: examError,
                onAction: () =>
                    ref.read(thuKitExamsProvider.notifier).refresh(),
              ),
            for (final deadline in countdownRows)
              _WorkbenchCountdownTodoRow(deadline: deadline, now: widget.now),
            if (countdownError != null)
              _TodoSourceMessage(
                message: countdownError,
                onAction: () => ref.invalidate(infoWorkbenchSummaryProvider),
              ),
            for (final item in homeworkRows)
              _HomeworkTodoRow(
                item: item,
                now: widget.now,
                onTap: widget.onHomeworkTap == null
                    ? null
                    : () => widget.onHomeworkTap!(item),
              ),
            if (!widget.preview &&
                showHomework &&
                homeworkError == null &&
                data != null &&
                upcomingHomework.isEmpty &&
                visibleOverdueHomework.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '暂无未过期作业',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: ThudoColors.of(context).muted,
                  ),
                ),
              ),
            if (homeworkError != null)
              _TodoSourceMessage(
                message: homeworkError,
                onAction: () => ref.read(overviewProvider.notifier).refresh(),
              ),
            for (final task in hallRows)
              _HallTodoRow(task: task, onTap: hallTap),
            if (hallError != null)
              _TodoSourceMessage(
                message: hallError,
                actionLabel: '重试',
                onAction: () => ref.read(thosPendingProvider.notifier).refresh(),
              )
            else if (showHall &&
                thosData != null &&
                !thosData.complete &&
                thosData.error != null)
              _TodoSourceMessage(message: thosData.error!, warning: true),
            if (!widget.preview && visibleOverdueHomework.isNotEmpty)
              _OverdueHomeworkSection(
                items: visibleOverdueHomework,
                now: widget.now,
                onHomeworkTap: widget.onHomeworkTap,
              ),
            ...() {
              final totalEligible =
                  eligibleCustom.length +
                  eligibleExams.length +
                  eligibleCountdowns.length +
                  eligibleHomework.length +
                  eligibleHall.length;
              final shownCount =
                  customRows.length +
                  examRows.length +
                  countdownRows.length +
                  homeworkRows.length +
                  hallRows.length;
              final hiddenCount = widget.preview
                  ? (totalEligible - shownCount).clamp(0, totalEligible)
                  : 0;
              final statusParts = <String>[
                if (showHomework && data?.isRefreshing == true) '正在同步…',
                if (showHomework && data?.refreshError != null)
                  data!.refreshError!
                else if (showHomework &&
                    data?.freshness == OverviewFreshness.stale)
                  '上次同步记录，内容可能已更新',
              ];
              if (hiddenCount <= 0 && statusParts.isEmpty) {
                return const <Widget>[];
              }
              return <Widget>[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (hiddenCount > 0)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: ThudoTappable(
                          onTap: widget.onViewAll,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '另有 $hiddenCount 项待办未展开',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (widget.onViewAll != null) ...[
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 15,
                                    color: scheme.primary,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (statusParts.isNotEmpty)
                      Text(
                        statusParts.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: ThudoColors.of(context).muted,
                        ),
                      ),
                  ],
                ),
              ];
            }(),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TodoToolbar extends StatelessWidget {
  const _TodoToolbar({
    required this.selectedFilter,
    required this.onFilterChanged,
    required this.onAddCustomTodo,
  });

  final CampusTodoSourceFilter selectedFilter;
  final ValueChanged<CampusTodoSourceFilter> onFilterChanged;
  final VoidCallback onAddCustomTodo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final addButton = ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: ThudoTappable(
        key: CampusTodoCard.addCustomTodoButtonKey,
        onTap: onAddCustomTodo,
        child: Container(
          constraints: const BoxConstraints(minHeight: 30),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: scheme.primary.withValues(alpha: 0.22),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Icons.add_rounded,
                size: 14,
                color: scheme.onPrimaryContainer,
              ),
              const SizedBox(width: 3),
              Text(
                '新建待办',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 260) {
            return Row(
              children: [
                ThudoPopoverMenu<CampusTodoSourceFilter>(
                  tooltip: '筛选待办来源',
                  onSelected: onFilterChanged,
                  items: [
                    for (final filter in CampusTodoSourceFilter.values)
                      ThudoMenuItem<CampusTodoSourceFilter>(
                        value: filter,
                        label: filter.label,
                      ),
                  ],
                  triggerBuilder: (context, toggle) => Tooltip(
                    message: '筛选待办来源',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: ThudoTappable(
                        onTap: toggle,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 30),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                selectedFilter.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Icon(
                                Icons.arrow_drop_down_rounded,
                                size: 15,
                                color: scheme.onSecondaryContainer,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                addButton,
              ],
            );
          }
          if (constraints.maxWidth < 480) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (
                          var i = 0;
                          i < CampusTodoSourceFilter.values.length;
                          i++
                        ) ...[
                          if (i > 0) const SizedBox(width: 6),
                          _FilterPill(
                            key: CampusTodoCard.filterChipKey(
                              CampusTodoSourceFilter.values[i],
                            ),
                            label: CampusTodoSourceFilter.values[i].label,
                            selected:
                                CampusTodoSourceFilter.values[i] ==
                                selectedFilter,
                            onTap: () =>
                                onFilterChanged(CampusTodoSourceFilter.values[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                addButton,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: ThudoEqualRow(
                  spacing: 5,
                  runSpacing: 5,
                  minItemWidth: 36,
                  maxColumns: CampusTodoSourceFilter.values.length,
                  children: [
                    for (final filter in CampusTodoSourceFilter.values)
                      _FilterPill(
                        key: CampusTodoCard.filterChipKey(filter),
                        label: filter.label,
                        selected: filter == selectedFilter,
                        onTap: () => onFilterChanged(filter),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              addButton,
            ],
          );
        },
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: ThudoTappable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
          curve: ThudoMotion.standard,
          constraints: const BoxConstraints(minHeight: 30),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: selected
                ? scheme.secondaryContainer
                : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Center(
            heightFactor: 1,
            child: AnimatedDefaultTextStyle(
              duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
              curve: ThudoMotion.standard,
              style: (theme.textTheme.labelSmall ?? const TextStyle()).copyWith(
                color: selected
                    ? scheme.onSecondaryContainer
                    : scheme.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TodoSourcePill extends StatelessWidget {
  const _TodoSourcePill({required this.label, required this.color});

  const _TodoSourcePill.homework(this.color) : label = '作业';

  const _TodoSourcePill.hall(this.color) : label = '办事';

  const _TodoSourcePill.custom(this.color) : label = '自定义';

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 10.5,
          color: color,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
    );
  }
}

class _TodoCountdownBadge extends StatelessWidget {
  const _TodoCountdownBadge({
    required this.dueAt,
    required this.now,
    this.completed = false,
  });

  final DateTime? dueAt;
  final DateTime now;
  final bool completed;

  static String? formatRemaining(DateTime dueAt, DateTime now) {
    final diff = dueAt.difference(now);
    if (diff.isNegative) {
      return '已过期';
    }
    if (diff.inMinutes < 60) {
      return '剩 ${diff.inMinutes.clamp(1, 59)} 分钟';
    }
    if (diff.inHours < 24) {
      return '剩 ${diff.inHours} 小时';
    }
    if (diff.inDays < 3) {
      return '剩 ${diff.inDays} 天';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (completed || dueAt == null) return const SizedBox.shrink();
    final label = formatRemaining(dueAt!, now);
    if (label == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final diff = dueAt!.difference(now);
    final bool critical = diff.isNegative || diff.inHours < 6;
    final bool urgent = !critical && diff.inHours < 24;
    final Color tint = critical
        ? tokens.danger
        : urgent
        ? tokens.warning
        : colors.muted;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(999),
        border: (critical || urgent)
            ? Border.all(color: tint.withValues(alpha: isDark ? 0.45 : 0.30))
            : null,
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 10.5,
          color: tint,
          fontWeight: (critical || urgent) ? FontWeight.w700 : FontWeight.w500,
          fontFeatures: const [FontFeature.tabularFigures()],
          height: 1.2,
        ),
      ),
    );
  }
}

class _CustomTodoRow extends StatelessWidget {
  const _CustomTodoRow({
    required this.item,
    required this.onToggle,
    required this.onDelete,
    this.onEdit,
    this.now,
  });

  final CustomTodoItem item;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final VoidCallback? onEdit;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final referenceNow = now ?? DateTime.now();
    final localDue = item.dueAt?.toLocal();
    final isOverdue =
        !item.completed &&
        localDue != null &&
        localDue.isBefore(referenceNow);
    final dueText = localDue == null
        ? null
        : DateFormat('M月d日 HH:mm').format(localDue);

    final body = AnimatedOpacity(
      opacity: item.completed ? 0.62 : 1.0,
      duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
      curve: ThudoMotion.standard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedDefaultTextStyle(
            duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
            curve: ThudoMotion.standard,
            style: (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              decoration: item.completed ? TextDecoration.lineThrough : null,
              color: item.completed ? colors.muted : theme.colorScheme.onSurface,
            ),
            child: Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (item.note != null && item.note!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              item.note!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _TodoSourcePill.custom(theme.colorScheme.secondary),
              _TodoCountdownBadge(
                dueAt: localDue,
                now: referenceNow,
                completed: item.completed,
              ),
              if (dueText != null)
                Text(
                  '截止 $dueText',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isOverdue ? colors.danger : colors.muted,
                    fontWeight: isOverdue ? FontWeight.w600 : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Center(
              child: ThudoCheckbox(
                key: ValueKey<String>('custom-todo-checkbox-${item.id}'),
                value: item.completed,
                onChanged: (_) => onToggle(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: onEdit == null
                ? body
                : ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ThudoTappable(
                      key: ValueKey<String>('custom-todo-edit-${item.id}'),
                      onTap: onEdit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 1,
                        ),
                        child: body,
                      ),
                    ),
                  ),
          ),
          ThudoIconButton(
            key: ValueKey<String>('custom-todo-delete-${item.id}'),
            tooltip: '删除待办',
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline, size: 18, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _OverdueCountBadge extends StatelessWidget {
  const _OverdueCountBadge({
    super.key,
    required this.count,
    this.labelPrefix = '已过期 ',
    this.onTap,
  });

  final int count;
  final String labelPrefix;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final danger = ThudoColors.of(context).danger;
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: danger.withValues(alpha: isDark ? 0.45 : 0.28),
        ),
      ),
      child: Text(
        '$labelPrefix$count',
        style: theme.textTheme.labelMedium?.copyWith(
          color: danger,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    if (onTap == null) {
      return badge;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: ThudoTappable(
        onTap: onTap,
        child: badge,
      ),
    );
  }
}

class _OverdueHomeworkSection extends StatefulWidget {
  const _OverdueHomeworkSection({
    required this.items,
    this.now,
    this.onHomeworkTap,
  });

  final List<TodoItem> items;
  final DateTime? now;
  final ValueChanged<TodoItem>? onHomeworkTap;

  @override
  State<_OverdueHomeworkSection> createState() =>
      _OverdueHomeworkSectionState();
}

class _OverdueHomeworkSectionState extends State<_OverdueHomeworkSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final danger = colors.danger;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: danger.withValues(alpha: isDark ? 0.08 : 0.04),
          borderRadius: BorderRadius.circular(ThudoMetrics.smallRadius),
          border: Border.all(
            color: danger.withValues(alpha: isDark ? 0.28 : 0.20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(ThudoMetrics.smallRadius),
              child: ThudoTappable(
                key: CampusTodoCard.overdueSectionToggleKey,
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.history_toggle_off_rounded,
                        size: 18,
                        color: danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '已过期作业',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      _OverdueCountBadge(
                        key: CampusTodoCard.overdueSectionCountKey,
                        count: widget.items.length,
                        labelPrefix: '',
                      ),
                      const SizedBox(width: 6),
                      ThudoExpandChevron(
                        expanded: _expanded,
                        size: 20,
                        color: colors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            ThudoCollapsibleSection(
              expanded: _expanded,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ThudoDivider(),
                    for (final item in widget.items)
                      _HomeworkTodoRow(
                        item: item,
                        overdue: true,
                        now: widget.now,
                        onTap: widget.onHomeworkTap == null
                            ? null
                            : () => widget.onHomeworkTap!(item),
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

class _HomeworkTodoRow extends StatelessWidget {
  const _HomeworkTodoRow({
    required this.item,
    this.overdue = false,
    this.now,
    this.onTap,
  });

  final TodoItem item;
  final bool overdue;
  final DateTime? now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final deadlineText = item.dueAtUtc == null
        ? item.dueLabel
        : '截止 ${item.dueLabel}';
    final courseTitle = extractCourseTitleFromTodoDescription(item.description);
    final courseDotColor = courseTitle == null
        ? null
        : courseAccentColor(title: courseTitle, brightness: theme.brightness);
    final row = Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            overdue
                ? Icons.assignment_late_outlined
                : Icons.assignment_outlined,
            size: 18,
            color: overdue ? colors.danger : theme.colorScheme.primary,
            semanticLabel: overdue ? '已过期作业' : '课程作业',
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (item.description != null) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (courseDotColor != null) ...[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: courseDotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          item.description!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: courseDotColor ?? colors.muted,
                            fontWeight: courseDotColor != null
                                ? FontWeight.w500
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _TodoSourcePill.homework(theme.colorScheme.primary),
                    if (item.dueAtUtc != null)
                      _TodoCountdownBadge(
                        dueAt: item.dueAtUtc,
                        now: referenceNow,
                      ),
                    Text(
                      deadlineText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: overdue ? colors.danger : colors.muted,
                        fontWeight: overdue ? FontWeight.w600 : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (onTap != null)
            Padding(
              padding: const EdgeInsets.only(top: 2, left: 4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: colors.muted,
              ),
            ),
        ],
      ),
    );
    if (onTap == null) {
      return row;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ThudoTappable(
        onTap: onTap,
        child: row,
      ),
    );
  }
}

class _HallTodoRow extends StatelessWidget {
  const _HallTodoRow({required this.task, this.onTap});

  final ThosTaskData task;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final returned = task.status == '退回修改';
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            returned
                ? Icons.assignment_return_outlined
                : Icons.pending_actions_outlined,
            size: 18,
            color: returned ? tokens.danger : tokens.info,
            semanticLabel: '服务大厅',
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _TodoSourcePill.hall(
                      returned ? tokens.danger : tokens.info,
                    ),
                    if (task.status.trim().isNotEmpty)
                      ThudoStatusPill(
                        label: task.status,
                        tone: returned
                            ? ThudoStatusTone.danger
                            : ThudoStatusTone.warning,
                        compact: true,
                      ),
                    if (task.node.isNotEmpty)
                      Text(
                        task.node,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (onTap != null)
            Icon(
              Icons.chevron_right,
              size: 16,
              color: colors.faint,
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: onTap == null
          ? content
          : ClipRRect(
              borderRadius: BorderRadius.circular(ThudoMetrics.smallRadius),
              child: ThudoTappable(
                onTap: onTap,
                child: content,
              ),
            ),
    );
  }
}

class _TodoSourceMessage extends StatelessWidget {
  const _TodoSourceMessage({
    required this.message,
    this.actionLabel = '重试',
    this.onAction,
    this.warning = false,
  });

  final String message;
  final String actionLabel;
  final VoidCallback? onAction;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final color = warning
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                warning ? Icons.info_outline : Icons.error_outline,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: color),
                ),
              ),
            ],
          ),
          if (onAction != null) ...[
            const SizedBox(height: 8),
            Center(
              child: _foruiSafe(
                context,
                FButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: onAction,
                  prefix: Icon(
                    Icons.refresh,
                    size: 16,
                  ),
                  child: Text(actionLabel),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class CampusTodosPage extends ConsumerWidget {
  const CampusTodosPage({
    super.key,
    this.onLogin,
    this.onHomeworkTap,
    this.now,
  });

  static const Key pageAddCustomTodoButtonKey = Key(
    'campus_todos_page_add_custom',
  );

  final VoidCallback? onLogin;
  final ValueChanged<TodoItem>? onHomeworkTap;
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(overviewProvider);
    final thos = ref.watch(thosPendingProvider);
    final data = overview.value;
    void openHall() => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ThosPendingPage()),
    );
    return ThudoPageScaffold(
      title: const Text('待办事项'),
      maxWidth: ThudoBreakpoints.maxContentWidth,
      actions: [
        if (data != null && data.source != OverviewSource.unknown)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: OverviewFreshnessBadge(
                scope: '待办',
                source: data.source,
                freshness: data.freshness,
                generatedAt: data.generatedAt,
              ),
            ),
          ),
        _foruiSafe(
          context,
          FButton(
            key: pageAddCustomTodoButtonKey,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            mainAxisSize: MainAxisSize.min,
            onPress: () => showCreateCustomTodoDialog(context, ref, now: now),
            prefix: const Icon(Icons.add_rounded, size: 16),
            child: const Text('新建待办'),
          ),
        ),
        _foruiSafe(
          context,
          FButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            mainAxisSize: MainAxisSize.min,
            onPress: openHall,
            child: const Text('服务大厅'),
          ),
        ),
        Builder(
          builder: (context) {
            final isRefreshing =
                overview.isLoading ||
                overview.value?.isRefreshing == true ||
                thos.isLoading;
            return ThudoIconButton(
              tooltip: '刷新待办事项',
              onPressed: isRefreshing
                  ? null
                  : () async {
                      await Future.wait([
                        ref.read(overviewProvider.notifier).refresh(),
                        ref.read(thosPendingProvider.notifier).refresh(),
                        ref.read(thuKitExamsProvider.notifier).refresh(),
                      ]);
                    },
              icon: AnimatedSwitcher(
                duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
                switchInCurve: ThudoMotion.standard,
                switchOutCurve: Curves.easeInCubic,
                child: isRefreshing
                    ? const ThudoActivityIndicator(
                        key: ValueKey('campus-todos-refresh-loading'),
                        size: 18,
                        label: '正在刷新待办事项',
                      )
                    : const Icon(
                        Icons.refresh,
                        key: ValueKey('campus-todos-refresh-icon'),
                      ),
              ),
            );
          },
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        children: [
          CampusTodoCard(
            preview: false,
            title: null,
            onLogin: onLogin,
            onHomeworkTap: onHomeworkTap,
            onHallTap: openHall,
            now: now,
          ),
        ],
      ),
    );
  }
}

Widget _foruiSafe(BuildContext context, Widget child) {
  if (hasForuiTheme(context)) return child;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: child,
  );
}


class _ExamTodoRow extends StatelessWidget {
  const _ExamTodoRow({required this.exam, this.now});

  final ExamTodoItem exam;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final nowWall = campusWallTime(now ?? DateTime.now());
    final todayWall = DateTime.utc(nowWall.year, nowWall.month, nowWall.day);
    final examDay = DateTime.utc(
      exam.startWall.year,
      exam.startWall.month,
      exam.startWall.day,
    );
    final diffDays = examDay.difference(todayWall).inDays;
    final countdownLabel = switch (diffDays) {
      <= 0 => '今天考试',
      1 => '明天考试',
      _ => '$diffDays 天后',
    };
    final countdownTone = diffDays <= 1
        ? ThudoStatusTone.danger
        : diffDays <= 7
        ? ThudoStatusTone.warning
        : ThudoStatusTone.info;
    final subtitleParts = <String>[
      exam.scheduleLabel,
      if (exam.location.isNotEmpty) exam.location,
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: DecoratedBox(
        key: ValueKey<String>('campus-todo-exam-${exam.id}'),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: tokens.warning.withValues(alpha: 0.35),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Icons.event_note_rounded,
                size: 18,
                color: tokens.warning,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      exam.courseName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitleParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const ThudoStatusPill(
                    label: '考试',
                    tone: ThudoStatusTone.warning,
                    compact: true,
                  ),
                  const SizedBox(width: 6),
                  ThudoStatusPill(
                    label: countdownLabel,
                    tone: countdownTone,
                    compact: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String? _resolveWorkbenchDeadlineUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  if (trimmed.startsWith('//')) {
    return 'https:$trimmed';
  }
  if (trimmed.startsWith('/')) {
    return 'https://info.tsinghua.edu.cn$trimmed';
  }
  return 'https://info.tsinghua.edu.cn/$trimmed';
}

String? _formatWorkbenchDeadlineDate(int? timestampMs) {
  if (timestampMs == null || timestampMs <= 0) return null;
  final dt = campusWallTime(
    DateTime.fromMillisecondsSinceEpoch(timestampMs, isUtc: true),
  );
  return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}

class _WorkbenchCountdownTodoRow extends StatelessWidget {
  const _WorkbenchCountdownTodoRow({required this.deadline, this.now});

  final InfoWorkbenchDeadline deadline;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final status = resolveWorkbenchDeadlineStatus(deadline, now: now);
    final dateHint = [
      if (deadline.datePrefix.trim().isNotEmpty) deadline.datePrefix.trim(),
      if (deadline.dateSuffix.trim().isNotEmpty) deadline.dateSuffix.trim(),
    ].join(' ');
    final formattedStart = _formatWorkbenchDeadlineDate(deadline.startAtMs);
    final formattedEnd = _formatWorkbenchDeadlineDate(deadline.deadlineMs);
    final subtitleParts = <String>[
      if (dateHint.isNotEmpty) dateHint,
      if (formattedStart != null && formattedEnd != null)
        '$formattedStart ~ $formattedEnd'
      else if (formattedEnd != null)
        '截止 $formattedEnd'
      else if (formattedStart != null)
        '开始 $formattedStart',
    ];
    final resolvedUrl = _resolveWorkbenchDeadlineUrl(deadline.url);

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: DecoratedBox(
        key: ValueKey<String>(
          'campus-todo-countdown-${deadline.id.isNotEmpty ? deadline.id : deadline.title}',
        ),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: tokens.info.withValues(alpha: 0.35),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ThudoTappable(
            onTap: resolvedUrl == null
                ? null
                : () => openAuthenticatedWebView(
                    context,
                    title: deadline.title.isNotEmpty
                        ? deadline.title
                        : '重要倒计时详情',
                    url: resolvedUrl,
                  ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.timer_outlined,
                    size: 18,
                    color: tokens.info,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          deadline.title.isNotEmpty
                              ? deadline.title
                              : '重要倒计时',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (subtitleParts.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitleParts.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: ThudoColors.of(context).muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const ThudoStatusPill(
                        label: '倒计时',
                        tone: ThudoStatusTone.info,
                      ),
                      const SizedBox(width: 6),
                      ThudoStatusPill(
                        label: status.pillLabel,
                        tone: status.tone,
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
