import 'dart:async';
import 'dart:io';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/app_data_reset.dart';
import 'package:thudo/data/campus_native_bridge.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/login_page.dart';
import 'package:thudo/features/services/laundry_page.dart';
import 'package:thudo/features/widgets/thudo_widget_coordinator.dart';
import 'package:thudo/features/widgets/thudo_widget_sync_service.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';

class _SignedOutRuntime implements CampusRuntimeGateway {
  @override
  Future<CampusRuntimeStatus> status() async => const CampusRuntimeStatus(
    state: 'signed_out',
    username: null,
    secondFactorMethods: [],
    maskedPhone: null,
    overviewAvailable: false,
    automaticRecoveryEnabled: false,
    error: null,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('login entries stay visible when campus connection fails', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async {
            attempts++;
            throw const CampusNativeBridgeException('synthetic unavailable');
          }),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('登录校园账号'), findsOneWidget);
    expect(find.text('登录网络自助'), findsOneWidget);
    expect(find.text('管理登录账号'), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    expect(attempts, 1);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('重试连接'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('app paints the login form before native services are ready', (
    tester,
  ) async {
    final pending = Completer<CampusRuntimeGateway>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) => pending.future),
        ],
        child: const ThudoApp(),
      ),
    );
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('登录校园服务'), findsOneWidget);
    expect(find.text('正在连接校园服务…'), findsOneWidget);
    expect(find.text('启动未完成，请重试'), findsNothing);
    expect(find.byKey(const ValueKey('login-network-entry')), findsOneWidget);
    await tester.enterText(find.byType(FTextFormField).first, '2026000000');
    await tester.enterText(
      find.byType(FTextFormField).last,
      'synthetic-test-only',
    );
    // Enter must not submit while the service connection is still pending.
    await tester.testTextInput.receiveAction(TextInputAction.done);
    pending.complete(_SignedOutRuntime());
    await tester.pumpAndSettle();
    expect(find.text('正在连接校园服务…'), findsNothing);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byType(FTextFormField).first,
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      '2026000000',
    );
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byType(FTextFormField).last,
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      'synthetic-test-only',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('native failure stays in login and retry preserves the form', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async {
            if (++attempts == 1) {
              throw CampusNativeBridgeException(
                StateError('synthetic mismatch'),
              );
            }
            return _SignedOutRuntime();
          }),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(CampusNativeBridgeException.message), findsOneWidget);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('重新启动'), findsNothing);
    expect(attempts, 1);
    await tester.pump(const Duration(seconds: 30));
    expect(attempts, 1);
    await tester.enterText(find.byType(FTextFormField).first, '2026000000');
    await tester.enterText(
      find.byType(FTextFormField).last,
      'synthetic-test-only',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(find.text('重试连接'), findsOneWidget);
    await tester.ensureVisible(find.text('重试连接'));
    await tester.tap(find.text('重试连接'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text(CampusNativeBridgeException.message), findsNothing);
    expect(find.text('正在连接校园服务…'), findsNothing);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byType(FTextFormField).last,
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      'synthetic-test-only',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('login does not expose laundry when campus connection fails', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async {
            attempts++;
            throw const CampusNativeBridgeException('synthetic unavailable');
          }),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login-laundry-entry')), findsNothing);
    expect(find.byType(LaundryPage), findsNothing);
    expect(attempts, 1);
    expect(find.text(CampusNativeBridgeException.message), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reset local data recovers from startup storage failure', (
    tester,
  ) async {
    final supportDir = Directory.systemTemp.createTempSync(
      'thudo_startup_support_',
    );
    final rustDir = Directory.systemTemp.createTempSync('thudo_startup_rust_');
    final tempDir = Directory.systemTemp.createTempSync('thudo_startup_temp_');
    addTearDown(() {
      for (final dir in [supportDir, rustDir, tempDir]) {
        if (dir.existsSync()) {
          dir.deleteSync(recursive: true);
        }
      }
    });
    final staleFile = File(
      '${rustDir.path}${Platform.pathSeparator}campus-session-v1.json',
    );
    staleFile.writeAsStringSync('{broken');

    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appSupportDirectoryProvider.overrideWithValue(() async => supportDir),
          rustApplicationDataDirectoryProvider.overrideWithValue(
            () async => rustDir,
          ),
          appTempDirectoryProvider.overrideWithValue(() async => tempDir),
          extraServiceCacheClearerProvider.overrideWithValue(() async {}),
          thudoWidgetSyncServiceProvider.overrideWithValue(
            ThudoWidgetSyncService(isWebOverride: true),
          ),
          campusRuntimeProvider.overrideWith((ref) async {
            attempts++;
            if (staleFile.existsSync()) {
              throw StateError('缓存路径必须位于应用私有数据目录');
            }
            return _SignedOutRuntime();
          }),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(attempts, 1);
    expect(
      find.text('THUdo 本地缓存目录配置异常，可尝试清除本地数据并恢复后重试'),
      findsOneWidget,
    );

    final resetButton = find.byKey(const ValueKey('login-reset-local-data'));
    expect(resetButton, findsOneWidget);
    await tester.ensureVisible(resetButton);
    await tester.tap(resetButton);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('confirm-reset-local-data')));
    // Let the Forui dialog close and each async dart:io step advance cleanly.
    for (var i = 0; i < 20 && (staleFile.existsSync() || attempts < 2); i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(staleFile.existsSync(), isFalse);
    expect(
      find.text('THUdo 本地缓存目录配置异常，可尝试清除本地数据并恢复后重试'),
      findsNothing,
    );
    expect(find.byType(LoginPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
