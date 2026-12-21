import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/logging/logging.dart';
import 'package:thudo/data/app_data_reset.dart';
import 'package:thudo/data/app_storage_layout.dart';
import 'package:thudo/features/widgets/thudo_widget_coordinator.dart';
import 'package:thudo/features/widgets/thudo_widget_sync_service.dart';
import 'package:thudo/features/widgets/widget_snapshot.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/thukit.dart' show ThuKitClient;

class _NoopWidgetSyncService extends ThudoWidgetSyncService {
  @override
  Future<bool> clearForSignedOut({
    ThudoWidgetConfig config = const ThudoWidgetConfig(),
    DateTime? now,
  }) async => true;
}

void main() {
  testWidgets(
    'resetAllLocalAppData resumes AppLogFileSink and recreates thudo.current.log',
    (tester) async {
      late Directory tempRoot;
      late Directory supportDir;
      late Directory rustDir;
      late Directory tempDir;
      late AppStorageLayout layout;
      late File logFile;

      await tester.runAsync(() async {
        tempRoot = await Directory.systemTemp.createTemp(
          'thudo_reset_log_test_',
        );
        supportDir = Directory('${tempRoot.path}/support')..createSync();
        rustDir = Directory('${tempRoot.path}/rust')..createSync();
        tempDir = Directory('${tempRoot.path}/temp')..createSync();
        layout = AppStorageLayout(supportDir);
        await AppLogService.instance.disposeForTest();
        await AppLogService.instance.init(
          layout: layout,
          installErrorHooks: false,
          enableDevSymlink: false,
        );
        const AppLogger('reset_test').info('before reset');
        await AppLogService.instance.flush();
        logFile = File('${layout.logsDir.path}/thudo.current.log');
        expect(await logFile.exists(), isTrue);
      });

      addTearDown(() async {
        await AppLogService.instance.disposeForTest();
        if (tempRoot.existsSync()) {
          tempRoot.deleteSync(recursive: true);
        }
      });

      late WidgetRef capturedRef;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitClientProvider.overrideWith((ref) => Completer<ThuKitClient>().future),
            appSupportDirectoryProvider.overrideWithValue(
              () async => supportDir,
            ),
            rustApplicationDataDirectoryProvider.overrideWithValue(
              () async => rustDir,
            ),
            appTempDirectoryProvider.overrideWithValue(() async => tempDir),
            extraServiceCacheClearerProvider.overrideWithValue(() async {}),
            thudoWidgetSyncServiceProvider.overrideWithValue(
              _NoopWidgetSyncService(),
            ),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      final report = await tester.runAsync(
        () => resetAllLocalAppData(capturedRef),
      );

      expect(report, isNotNull);
      expect(report!.isComplete, isTrue);
      expect(AppLogService.instance.fileSink, isNotNull);
      expect(AppLogService.instance.fileSink!.isSuspended, isFalse);

      await tester.runAsync(() async {
        const AppLogger('reset_test').info('after reset recovered');
        await AppLogService.instance.flush();
        expect(await logFile.exists(), isTrue);
        final content = await logFile.readAsString();
        expect(content, contains('after reset recovered'));
        expect(content, isNot(contains('before reset')));
      });
    },
  );
}
