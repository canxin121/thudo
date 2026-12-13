import 'package:thudo/src/rust/api/campus.dart' as campus_api;

import 'campus_runtime.dart';
import 'registrar_repository.dart';
import 'campus_clock.dart';

typedef SemesterScheduleReport = campus_api.CampusSemesterScheduleDto;

/// Validates the full-semester bridge envelope before the grid can render it.
/// An empty event list is valid only when Rust has returned a complete,
/// source-backed semester envelope; malformed records remain errors.
class SemesterScheduleRepository {
  const SemesterScheduleRepository({required this.gateway});

  final SemesterScheduleRuntimeGateway gateway;

  Future<SemesterScheduleReport> load() async {
    try {
      return validateSemesterSchedule(await gateway.loadSemesterSchedule());
    } on RegistrarRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw RegistrarRepositoryException.from(error);
    }
  }
}

SemesterScheduleReport validateSemesterSchedule(SemesterScheduleReport report) {
  final semester = report.semester.trim();
  final stage = report.stage.trim();
  final source = report.source.trim();
  final status = report.status.trim();
  final firstDay = _parseDate(report.firstDay);
  final lastDay = _parseDate(report.lastDay);
  final generatedAt = parseCampusInstant(report.generatedAt);
  const stages = {'undergraduate', 'graduate'};
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};

  if (semester.isEmpty ||
      !_safeText(semester) ||
      !stages.contains(stage) ||
      !sources.contains(source) ||
      !statuses.contains(status) ||
      firstDay == null ||
      lastDay == null ||
      firstDay.isAfter(lastDay) ||
      generatedAt == null ||
      report.weekCount < 1 ||
      report.currentWeek < 1 ||
      report.currentWeek > report.weekCount ||
      _weekCount(firstDay, lastDay) != report.weekCount ||
      (source == 'live' && status != 'ready') ||
      (report.error != null && !_safeText(report.error!))) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '学期课表暂时无法显示，请重试',
    );
  }

  final ids = <String>{};
  for (final event in report.events) {
    _validateSemesterScheduleEvent(
      event,
      firstDay: firstDay,
      lastDay: lastDay,
      ids: ids,
    );
  }
  return report;
}

void _validateSemesterScheduleEvent(
  campus_api.CampusScheduleDto event, {
  required DateTime firstDay,
  required DateTime lastDay,
  required Set<String> ids,
}) {
  final id = event.id.trim();
  final title = event.title.trim();
  final startsAt = parseCampusWallTimestamp(event.startsAt);
  final endsAt = event.endsAt == null
      ? null
      : parseCampusWallTimestamp(event.endsAt!);
  const kinds = {'course', 'exam', 'event', 'deadline', 'reminder'};
  if (id.isEmpty ||
      title.isEmpty ||
      !_safeText(id) ||
      !_safeText(title) ||
      !kinds.contains(event.kind.trim()) ||
      startsAt == null ||
      endsAt == null ||
      !endsAt.isAfter(startsAt) ||
      !endsAt.isAfter(firstDay) ||
      !startsAt.isBefore(lastDay.add(const Duration(days: 1))) ||
      !_safeOptionalText(event.location) ||
      !_safeOptionalMultilineText(event.description) ||
      !ids.add(id)) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '学期课表暂时无法显示，请重试',
    );
  }
}

DateTime? _parseDate(String value) {
  return parseCampusCalendarDate(value);
}

int _weekCount(DateTime firstDay, DateTime lastDay) {
  final days = lastDay.difference(firstDay).inDays + 1;
  return ((days + 6) ~/ 7).clamp(1, 0x7fffffff).toInt();
}

bool _safeText(String value) {
  return !value.contains(RegExp(r'[\u0000-\u001F\u007F]'));
}

bool _safeOptionalText(String? value) {
  if (value == null) {
    return true;
  }
  final trimmed = value.trim();
  return trimmed.isNotEmpty && _safeText(trimmed);
}

bool _safeOptionalMultilineText(String? value) {
  if (value == null) {
    return true;
  }
  final trimmed = value.trim();
  return trimmed.isNotEmpty &&
      !trimmed.contains(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'));
}
