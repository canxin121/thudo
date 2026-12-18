import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/logging/logging.dart';
import 'package:thudo/features/diagnostics/log_viewer_page.dart';

void main() {
  testWidgets('LogViewerPage filters by source, level, keyword, expands and copies', (
    tester,
  ) async {
    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<Object?, Object?>;
          copiedText = args['text']?.toString();
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    final service = AppLogService.forTest(
      consolePrinter: (_) {},
      isDebugMode: true,
    );
    addTearDown(service.disposeForTest);

    service.log(
      level: AppLogLevel.info,
      source: AppLogSource.flutter,
      tag: 'webview',
      message: 'WebView opened cleanly',
      diagnosticId: 'diag-web-1',
    );
    service.log(
      level: AppLogLevel.error,
      source: AppLogSource.rust,
      tag: 'thukit.auth',
      message: '2FA verification failed',
      diagnosticId: 'diag-2fa-99',
      fields: const <String, Object?>{'attempt': 2},
    );
    service.log(
      level: AppLogLevel.debug,
      source: AppLogSource.flutter,
      tag: 'widget_sync',
      message: 'Widget snapshot pushed',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LogViewerPage(logService: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('WebView opened cleanly'), findsOneWidget);
    expect(find.text('2FA verification failed'), findsOneWidget);
    expect(find.text('Widget snapshot pushed'), findsOneWidget);

    // Filter by Rust source.
    await tester.tap(find.byKey(const ValueKey<String>('log-source-rust')));
    await tester.pumpAndSettle();
    expect(find.text('2FA verification failed'), findsOneWidget);
    expect(find.text('WebView opened cleanly'), findsNothing);

    // Reset source to All, filter by ERROR level.
    await tester.tap(find.byKey(const ValueKey<String>('log-source-all')));
    await tester.pumpAndSettle();
    final errorLevelPill = find.byKey(const ValueKey<String>('log-level-error'));
    await tester.ensureVisible(errorLevelPill);
    await tester.pumpAndSettle();
    await tester.tap(errorLevelPill);
    await tester.pumpAndSettle();
    expect(find.text('2FA verification failed'), findsOneWidget);
    expect(find.text('Widget snapshot pushed'), findsNothing);

    // Expand the error entry to inspect diagnosticId and fields, then copy it.
    await tester.tap(find.text('2FA verification failed'));
    await tester.pumpAndSettle();
    expect(find.textContaining('diag-2fa-99'), findsOneWidget);
    expect(find.textContaining('attempt: 2'), findsOneWidget);

    await tester.tap(find.text('复制此条'));
    await tester.pumpAndSettle();
    expect(copiedText, isNotNull);
    expect(copiedText, contains('2FA verification failed'));
    expect(copiedText, contains('diag=diag-2fa-99'));

    // Reset level to ALL and search by keyword matching diagnosticId.
    final allLevelPill = find.byKey(const ValueKey<String>('log-level-all'));
    await tester.ensureVisible(allLevelPill);
    await tester.pumpAndSettle();
    await tester.tap(allLevelPill);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('log-viewer-search')),
      'diag-web-1',
    );
    await tester.pumpAndSettle();
    expect(find.text('WebView opened cleanly'), findsOneWidget);
    expect(find.text('2FA verification failed'), findsNothing);

    // Copy all filtered logs.
    await tester.tap(find.byKey(const ValueKey<String>('log-viewer-copy-all')));
    await tester.pumpAndSettle();
    expect(copiedText, contains('WebView opened cleanly'));
    expect(copiedText, isNot(contains('2FA verification failed')));
  });
}
