import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/logging/logging.dart';
import 'package:thudo/data/app_storage_layout.dart';

void main() {
  group('AppLogRedactor', () {
    test('scrubs cookies, authorization, bearer, password, ticket, csrf, jsessionid, and URL queries', () {
      const raw =
          'Cookie: JSESSIONID=ABC123456; path=/\n'
          'Set-Cookie: sid=topsecret; HttpOnly\n'
          'Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.payload12345.sig67890\n'
          'login failed password=mySuperSecret123&ticket=ST-998877&csrf=xyz999 '
          'url=https://id.tsinghua.edu.cn/auth?ticket=ST-123&token=secret999';

      final redacted = AppLogRedactor.redactText(raw);

      expect(redacted, isNot(contains('ABC123456')));
      expect(redacted, isNot(contains('topsecret')));
      expect(redacted, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
      expect(redacted, isNot(contains('mySuperSecret123')));
      expect(redacted, isNot(contains('ST-998877')));
      expect(redacted, isNot(contains('xyz999')));
      expect(redacted, isNot(contains('ST-123')));
      expect(redacted, isNot(contains('secret999')));
      expect(redacted, contains('https://id.tsinghua.edu.cn/auth?[REDACTED]'));
      expect(redacted, contains('[REDACTED]'));
    });

    test('redacts sensitive field keys and truncates overly long payloads', () {
      final longText = 'x' * 600;
      final fields = AppLogRedactor.redactFields(<String, Object?>{
        'cookie': 'raw-cookie',
        'csrf_token': 'csrf-val',
        'passwd': 'pw',
        'safe_note': longText,
        'nested': <String, Object?>{
          'authorization': 'Bearer secret',
          'status': 200,
        },
      });

      expect(fields['cookie'], AppLogRedactor.redacted);
      expect(fields['csrf_token'], AppLogRedactor.redacted);
      expect(fields['passwd'], AppLogRedactor.redacted);
      expect(
        fields['safe_note'].toString(),
        contains('...[truncated '),
      );
      final nested = fields['nested'] as Map<String, Object?>;
      expect(nested['authorization'], AppLogRedactor.redacted);
      expect(nested['status'], 200);
    });
  });

  group('AppLogRingBuffer', () {
    test('enforces fixed capacity and notifies listeners', () {
      final buffer = AppLogRingBuffer(capacity: 3);
      var notifications = 0;
      buffer.addListener(() => notifications++);

      for (var i = 1; i <= 5; i++) {
        buffer.add(
          AppLogEntry(
            id: i,
            timestamp: DateTime.utc(2026, 1, 1, 0, 0, i),
            level: AppLogLevel.info,
            source: AppLogSource.flutter,
            tag: i.isEven ? 'even' : 'odd',
            message: 'msg $i',
          ),
        );
      }

      expect(buffer.length, 3);
      expect(buffer.droppedCount, 2);
      expect(buffer.entries.map((e) => e.id).toList(), <int>[3, 4, 5]);
      expect(buffer.distinctTags, <String>['even', 'odd']);
      expect(notifications, 5);

      buffer.clear();
      expect(buffer.isEmpty, isTrue);
      expect(notifications, 6);
    });
  });

  group('RustLogBridge', () {
    test('deduplicates strictly by monotonic rustSeq and 500ms fallback content hash', () async {
      var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
      final bridge = RustLogBridge.forTest(clock: () => now);
      final received = <RustLogBridgeEvent>[];
      bridge.setEventSink(received.add);

      final controller = StreamController<RustLogBridgeEvent>.broadcast();
      bridge.attachStream(controller.stream);
      // Duplicate attach without replace=true is ignored (process-once).
      bridge.attachStream(controller.stream);

      controller.add(
        RustLogBridgeEvent(
          seq: 10,
          timestamp: now,
          level: AppLogLevel.info,
          tag: 'thukit.auth',
          message: 'first',
        ),
      );
      controller.add(
        RustLogBridgeEvent(
          seq: 10, // duplicate seq
          timestamp: now,
          level: AppLogLevel.info,
          tag: 'thukit.auth',
          message: 'duplicate seq 10',
        ),
      );
      controller.add(
        RustLogBridgeEvent(
          seq: 9, // out-of-order / replayed lower seq
          timestamp: now,
          level: AppLogLevel.info,
          tag: 'thukit.auth',
          message: 'stale seq 9',
        ),
      );
      controller.add(
        RustLogBridgeEvent(
          seq: 11,
          timestamp: now,
          level: AppLogLevel.warn,
          tag: 'thukit.auth',
          message: 'second',
        ),
      );

      // Events without seq use 500ms fallback content hash guard.
      controller.add(
        RustLogBridgeEvent(
          timestamp: now,
          level: AppLogLevel.debug,
          tag: 'thukit.http',
          message: 'no-seq ping',
        ),
      );
      controller.add(
        RustLogBridgeEvent(
          timestamp: now,
          level: AppLogLevel.debug,
          tag: 'thukit.http',
          message: 'no-seq ping',
        ),
      );

      await Future<void>.delayed(Duration.zero);
      expect(received.length, 3);
      expect(received.map((e) => e.message).toList(), <String>[
        'first',
        'second',
        'no-seq ping',
      ]);

      // After >500ms window, identical no-seq event is accepted again.
      now = now.add(const Duration(milliseconds: 600));
      controller.add(
        RustLogBridgeEvent(
          timestamp: now,
          level: AppLogLevel.debug,
          tag: 'thukit.http',
          message: 'no-seq ping',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(received.length, 4);

      await controller.close();
      await bridge.resetForTest();
    });
  });

  group('AppLogFileSink & AppLogService', () {
    test('rotates log files, supports suspendAndReset, and prints once per entry', () async {
      final tempRoot = await Directory.systemTemp.createTemp('thudo_log_test_');
      addTearDown(() async {
        if (await tempRoot.exists()) {
          await tempRoot.delete(recursive: true);
        }
      });

      final printed = <String>[];
      final service = AppLogService.forTest(
        consolePrinter: printed.add,
        isDebugMode: true,
      );
      addTearDown(service.disposeForTest);

      final layout = AppStorageLayout(tempRoot);
      await service.init(
        layout: layout,
        installErrorHooks: false,
        maxFileBytes: 220,
        maxRotatedFiles: 3,
        enableDevSymlink: false,
      );

      const logger = AppLogger('webview');
      // Use service directly via scoped logger bound to test service.
      final scoped = AppLogger('webview', service: service);
      expect(logger.tag, 'webview');

      for (var i = 0; i < 8; i++) {
        scoped.info(
          'loading page #$i with secret=my_password_$i',
          diagnosticId: 'diag-$i',
        );
      }
      await service.flush();

      // Single-path console output: exactly 8 lines printed.
      expect(printed.length, 8);
      for (final line in printed) {
        expect(line, isNot(contains('my_password_')));
        expect(line, contains('[INFO ] [flutter] [webview]'));
        expect(line, contains('diag='));
      }

      // Rotation occurred cleanly.
      final sink = service.fileSink!;
      expect(await sink.currentLogFile.exists(), isTrue);
      expect(await sink.rotatedLogFile(1).exists(), isTrue);

      // JSONL serialization round-trip.
      final firstEntry = service.buffer.entries.first;
      final decoded = jsonDecode(firstEntry.toJsonLine()) as Map<String, Object?>;
      expect(decoded['tag'], 'webview');
      expect(decoded['source'], 'flutter');
      expect(decoded['diagnostic_id'], 'diag-0');

      // suspendAndReset allows deleting supportDir cleanly.
      await service.suspendAndResetFileSink();
      await layout.logsDir.delete(recursive: true);
      expect(await layout.logsDir.exists(), isFalse);
    });

    test('suppresses trace/debug console output in release mode', () async {
      final printed = <String>[];
      final service = AppLogService.forTest(
        consolePrinter: printed.add,
        isDebugMode: false,
      );
      addTearDown(service.disposeForTest);

      final log = AppLogger('auth', service: service);
      log.trace('trace msg');
      log.debug('debug msg');
      log.info('info msg');
      log.warn('warn msg');
      log.error('error msg');

      expect(service.buffer.length, 5);
      expect(printed.length, 3);
      expect(printed[0], contains('[INFO ]'));
      expect(printed[1], contains('[WARN ]'));
      expect(printed[2], contains('[ERROR]'));
    });

    test(
      'ensureFileSinkAttached recovers from cold-start init failure, backfills buffered logs, and resumes suspended sink',
      () async {
        final tempRoot = await Directory.systemTemp.createTemp(
          'thudo_log_attach_test_',
        );
        addTearDown(() async {
          if (await tempRoot.exists()) {
            await tempRoot.delete(recursive: true);
          }
        });

        final service = AppLogService.forTest(
          consolePrinter: (_) {},
          isDebugMode: false,
        );
        addTearDown(service.disposeForTest);

        // Simulate cold-start init where path_provider fails.
        await service.init(
          supportDirectoryProvider: () async =>
              throw const FileSystemException('path_provider unavailable'),
          installErrorHooks: false,
        );
        expect(service.isInitialized, isTrue);
        expect(service.fileSink, isNull);

        // Early startup logs accumulate in memory buffer (redacted).
        final bootLog = AppLogger('boot', service: service);
        bootLog.info('startup ready cookie=JSESSIONID=SECRET_COOKIE_123');
        bootLog.warn('degraded mode', diagnosticId: 'diag-boot-1');

        // Later provider resolves storage layout and attaches file sink.
        final layout = AppStorageLayout(tempRoot);
        await service.ensureFileSinkAttached(layout, enableDevSymlink: false);
        expect(service.fileSink, isNotNull);

        final logFile = File('${layout.logsDir.path}/thudo.current.log');
        expect(await logFile.exists(), isTrue);
        final backfilled = await logFile.readAsString();
        expect(backfilled, contains('startup ready'));
        expect(backfilled, contains('diag=diag-boot-1'));
        expect(backfilled, isNot(contains('SECRET_COOKIE_123')));

        // Calling ensureFileSinkAttached again is idempotent (no duplicate backfill).
        final lengthBefore = await logFile.length();
        await service.ensureFileSinkAttached(layout, enableDevSymlink: false);
        expect(await logFile.length(), lengthBefore);

        // Suspending and calling ensureFileSinkAttached resumes writing.
        await service.suspendAndResetFileSink();
        expect(service.fileSink!.isSuspended, isTrue);
        await service.ensureFileSinkAttached(layout, enableDevSymlink: false);
        expect(service.fileSink!.isSuspended, isFalse);

        bootLog.info('after resume line');
        await service.flush();
        final afterResume = await logFile.readAsString();
        expect(afterResume, contains('after resume line'));
      },
    );
  });
}
