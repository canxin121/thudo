import 'package:material_ui/material_ui.dart';

import 'design_system/thudo_theme_extension.dart';

/// Deterministic, harmonious course palette tuned for Tsinghua-purple surfaces.
/// Deliberately excludes exam crimson so exams always stand out visually.
const _lightCoursePalette = <Color>[
  Color(0xFF6A1B7A), // Tsinghua purple
  Color(0xFF1D6F8A), // Deep teal-blue
  Color(0xFF2E7D5B), // Pine green
  Color(0xFF3949AB), // Indigo
  Color(0xFF8D5524), // Warm amber-brown
  Color(0xFF00796B), // Jade teal
  Color(0xFF5E35B1), // Royal violet
  Color(0xFF2874A6), // Cerulean
  Color(0xFF558B2F), // Olive green
  Color(0xFF8E24AA), // Orchid
];

const _darkCoursePalette = <Color>[
  Color(0xFFC58AF9), // Soft purple
  Color(0xFF5BC0EB), // Sky cyan
  Color(0xFF66BB6A), // Soft green
  Color(0xFF8C9EFF), // Periwinkle
  Color(0xFFFFB74D), // Warm amber
  Color(0xFF4DB6AC), // Mint teal
  Color(0xFFB388FF), // Lavender
  Color(0xFF64B5F6), // Light blue
  Color(0xFF9CCC65), // Light olive
  Color(0xFFCE93D8), // Light orchid
];

final _examKeywordPattern = RegExp(
  r'(考试|补考|重修考|随堂考|期中测验|期末测验|\bexam\b)',
  caseSensitive: false,
);

final _courseSuffixNoisePattern = RegExp(
  r'[\(（\[【]\s*(?:考试|期中|期末|补考|单周|双周|实验|习题课?|讨论课?|上机|重修)\s*[\)）\]】]|\s*(?:期末考试|期中考试|随堂考试|补考|考试)$',
  caseSensitive: false,
);

/// Stable 32-bit FNV-1a hash so the same course always receives the same color
/// across sessions, days, weeks, and pages.
int stableCourseHash(String input) {
  var hash = 0x811c9dc5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

/// Normalizes a course's title or ID into a stable color & matching key.
String normalizeCourseKey({required String title, String? courseId}) {
  final trimmedId = courseId?.trim();
  if (trimmedId != null && trimmedId.isNotEmpty) {
    return 'id:${trimmedId.toLowerCase()}';
  }
  return 'title:${normalizeCourseTitle(title)}';
}

/// Strips trailing exam/section suffixes and normalizes whitespace for fuzzy
/// course matching between Schedule, Todos, and Web Learning.
String normalizeCourseTitle(String title) {
  var cleaned = title.trim();
  cleaned = cleaned.replaceFirst(RegExp(r'^课程[：:]\s*'), '');
  cleaned = cleaned.replaceAll(_courseSuffixNoisePattern, '').trim();
  cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ');
  return cleaned.toLowerCase();
}

/// Extracts the course title from a todo description such as `课程：工程硕士数学`.
String? extractCourseTitleFromTodoDescription(String? description) {
  final trimmed = description?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  final match = RegExp(r'^课程[：:]\s*(.+)$').firstMatch(trimmed);
  if (match != null) {
    final value = match.group(1)?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }
  return null;
}

/// Whether a schedule entry represents an exam (by explicit kind or title).
bool isExamScheduleEvent({required String kind, required String title}) {
  if (kind.trim().toLowerCase() == 'exam') {
    return true;
  }
  return _examKeywordPattern.hasMatch(title);
}

/// Returns a deterministic color for a course. The same course always resolves
/// to the exact same color in Overview, Today's Schedule, and Semester Schedule.
Color courseAccentColor({
  required String title,
  String? courseId,
  Brightness brightness = Brightness.light,
}) {
  final palette = brightness == Brightness.dark
      ? _darkCoursePalette
      : _lightCoursePalette;
  final key = normalizeCourseKey(title: title, courseId: courseId);
  return palette[stableCourseHash(key) % palette.length];
}

/// Resolves the accent color for any schedule item, distinguishing exams from
/// regular courses and giving every occurrence of the same course one color.
Color scheduleEventAccent(
  BuildContext context, {
  required String kind,
  required String title,
  String? courseId,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  if (isExamScheduleEvent(kind: kind, title: title)) {
    return scheme.error;
  }
  return switch (kind.trim()) {
    'deadline' => scheme.tertiary,
    'event' => ThudoThemeExtension.of(context).info,
    'reminder' => scheme.secondary,
    _ => courseAccentColor(
      title: title,
      courseId: courseId,
      brightness: theme.brightness,
    ),
  };
}

/// Parsed structured metadata for exam and course detail sheets.
class ScheduleDetailInfo {
  const ScheduleDetailInfo({
    this.room,
    this.seat,
    this.instructor,
    this.notes = const [],
  });

  final String? room;
  final String? seat;
  final String? instructor;
  final List<String> notes;

  bool get hasAny =>
      (room != null && room!.isNotEmpty) ||
      (seat != null && seat!.isNotEmpty) ||
      (instructor != null && instructor!.isNotEmpty) ||
      notes.isNotEmpty;
}

final _seatPattern = RegExp(
  r'(?:座位号|座位|座号)\s*[：:=]?\s*([A-Za-z0-9\-]+)|([A-Za-z]?\d+)\s*号座',
);

/// Extracts structured room, seat number, instructor, and remaining notes from
/// a schedule event's `location` and `description`.
ScheduleDetailInfo parseScheduleDetailInfo({
  String? location,
  String? description,
}) {
  var room = location?.trim();
  if (room != null && room.isEmpty) {
    room = null;
  }

  String? seat;
  String? instructor;
  final notes = <String>[];

  String? extractSeat(String text) {
    final match = _seatPattern.firstMatch(text);
    return match?.group(1) ?? match?.group(2);
  }

  if (room != null) {
    seat ??= extractSeat(room);
  }

  final rawDesc = description?.trim();
  if (rawDesc != null && rawDesc.isNotEmpty) {
    for (final rawLine in rawDesc.split(RegExp(r'[\r\n]+'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final teacherMatch = RegExp(r'^教师[：:]\s*(.+)$').firstMatch(line);
      if (teacherMatch != null) {
        instructor ??= teacherMatch.group(1)?.trim();
        continue;
      }
      final seatLineMatch = RegExp(
        r'^(?:座位号|座位|座号)[：:]\s*(.+)$',
      ).firstMatch(line);
      if (seatLineMatch != null) {
        seat ??= seatLineMatch.group(1)?.trim();
        continue;
      }
      seat ??= extractSeat(line);
      notes.add(line);
    }
  }

  return ScheduleDetailInfo(
    room: room,
    seat: seat,
    instructor: instructor,
    notes: notes,
  );
}
