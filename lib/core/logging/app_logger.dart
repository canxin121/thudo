import 'app_log_entry.dart';
import 'app_log_service.dart';

/// Ergonomic scoped logger facade (e.g. `const AppLogger('webview')`).
class AppLogger {
  const AppLogger(this.tag, {AppLogService? service})
    : _customService = service;

  final String tag;
  final AppLogService? _customService;

  AppLogService get _target => _customService ?? AppLogService.instance;

  AppLogEntry trace(
    String message, {
    String? diagnosticId,
    Map<String, Object?>? fields,
    Object? error,
    StackTrace? stackTrace,
  }) => _target.log(
    level: AppLogLevel.trace,
    tag: tag,
    message: message,
    diagnosticId: diagnosticId,
    fields: fields,
    error: error,
    stackTrace: stackTrace,
  );

  AppLogEntry debug(
    String message, {
    String? diagnosticId,
    Map<String, Object?>? fields,
    Object? error,
    StackTrace? stackTrace,
  }) => _target.log(
    level: AppLogLevel.debug,
    tag: tag,
    message: message,
    diagnosticId: diagnosticId,
    fields: fields,
    error: error,
    stackTrace: stackTrace,
  );

  AppLogEntry info(
    String message, {
    String? diagnosticId,
    Map<String, Object?>? fields,
    Object? error,
    StackTrace? stackTrace,
  }) => _target.log(
    level: AppLogLevel.info,
    tag: tag,
    message: message,
    diagnosticId: diagnosticId,
    fields: fields,
    error: error,
    stackTrace: stackTrace,
  );

  AppLogEntry warn(
    String message, {
    String? diagnosticId,
    Map<String, Object?>? fields,
    Object? error,
    StackTrace? stackTrace,
  }) => _target.log(
    level: AppLogLevel.warn,
    tag: tag,
    message: message,
    diagnosticId: diagnosticId,
    fields: fields,
    error: error,
    stackTrace: stackTrace,
  );

  AppLogEntry error(
    String message, {
    String? diagnosticId,
    Map<String, Object?>? fields,
    Object? error,
    StackTrace? stackTrace,
  }) => _target.log(
    level: AppLogLevel.error,
    tag: tag,
    message: message,
    diagnosticId: diagnosticId,
    fields: fields,
    error: error,
    stackTrace: stackTrace,
  );
}
