import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/session_lifecycle_observer.dart';
import 'package:thudo/features/auth/session_recovery_notice.dart';
import 'package:thudo/features/shell/app_error_state.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/session_error_messages.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thukit/info_portal.dart' show InfoUserProfile;

class _InMemorySettingsStore implements AppSettingsStore {
  AppSettingsState value = const AppSettingsState();

  @override
  Future<AppSettingsState> load() async => value;

  @override
  Future<void> save(AppSettingsState settings) async {
    value = settings;
  }
}

class _FakeStageRuntime
    implements CampusRuntimeGateway, AcademicStageInferenceRuntimeGateway {
  _FakeStageRuntime({required this.currentStatus, this.inferredGraduate});

  CampusRuntimeStatus currentStatus;
  bool? inferredGraduate;
  final List<String> inferredUsernames = <String>[];

  @override
  Future<CampusRuntimeStatus> status() async => currentStatus;

  @override
  Future<bool?> inferAcademicStage({required String username}) async {
    inferredUsernames.add(username);
    return inferredGraduate;
  }

  @override
  Future<CampusRuntimeStatus> logout() async {
    currentStatus = const CampusRuntimeStatus(
      state: 'signed_out',
      username: null,
      secondFactorMethods: <String>[],
      overviewAvailable: false,
      automaticRecoveryEnabled: false,
    );
    return currentStatus;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _host(Widget child, {Size? size}) {
  return MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: FPlatformVariant.macOS,
      child: Scaffold(
        body: size == null
            ? child
            : Center(
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: child,
                ),
              ),
      ),
    ),
  );
}

void main() {
  group('session_error_messages', () {
    test('maps known usereg and portal codes and safe Chinese phrases', () {
      expect(sessionErrorMessage(null), isNull);
      expect(
        sessionErrorMessage('Err(usereg_session_expired: detail)'),
        '网络自助登录已失效，请补充验证码',
      );
      expect(
        sessionErrorMessage('portal_resume_second_factor_required'),
        '登录恢复需要验证，请完成当前验证',
      );
      expect(
        sessionErrorMessage('portal_resume_network'),
        '登录恢复时连接失败，请检查网络后重试',
      );
      expect(
        sessionErrorMessage('wrap: 图书馆登录状态恢复未完成，请重试 (extra)'),
        '图书馆登录状态恢复未完成，请重试',
      );
      expect(
        sessionErrorMessage('raw https://internal.invalid?token=secret'),
        isNull,
      );
    });

    test('extractSafeDomainErrorMessage unwraps wrappers, enforces allowlist, and redacts secrets', () {
      expect(extractSafeDomainErrorMessage(null), isNull);
      expect(extractSafeDomainErrorMessage('   '), isNull);
      expect(
        extractSafeDomainErrorMessage(
          'AnyhowException(Bad state: 清华云盘尚未开通或配额不足\n#0 internal)',
        ),
        '清华云盘尚未开通或配额不足',
      );
      expect(
        extractSafeDomainErrorMessage('StateError: 校园卡余额查询暂不可用'),
        '校园卡余额查询暂不可用',
      );
      expect(
        extractSafeDomainErrorMessage('Exception: 未能获取当前账号学号，请重新登录'),
        '未能获取当前账号学号，请重新登录',
      );
      // Disallowed marker
      expect(
        extractSafeDomainErrorMessage('StateError: 未知内部错误'),
        isNull,
      );
      // Forbidden secret / URL / stack patterns must be rejected even with allowed marker
      for (final unsafe in const [
        '清华云盘失败 https://cloud.tsinghua.edu.cn/api',
        '校园卡 Cookie 过期',
        '校园卡 token=abc123',
        '清华云盘 Bearer xyz',
        '校园卡 password mismatch',
        '清华云盘 #0 main',
      ]) {
        expect(extractSafeDomainErrorMessage(unsafe), isNull, reason: unsafe);
      }
      // 160-character cap
      final longMsg = '清华云盘${'甲' * 200}';
      final extracted = extractSafeDomainErrorMessage(longMsg);
      expect(extracted, isNotNull);
      expect(extracted!.length, 160);
    });
  });

  group('SessionLifecycleObserver', () {
    testWidgets('dispatches onBackground and onResume only after backgrounding', (
      tester,
    ) async {
      var backgroundCalls = 0;
      var resumeCalls = 0;
      final runtime = _FakeStageRuntime(
        currentStatus: const CampusRuntimeStatus(
          state: 'signed_out',
          username: null,
          secondFactorMethods: <String>[],
          overviewAvailable: false,
          automaticRecoveryEnabled: false,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusRuntimeProvider.overrideWith((_) async => runtime),
          ],
          child: _host(
            SessionLifecycleObserver(
              onBackground: () => backgroundCalls++,
              onResume: () async {
                resumeCalls++;
                throw StateError('transient resume error must be swallowed');
              },
              child: const Text('observer-body'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Resuming without prior background must not trigger onResume.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(backgroundCalls, 0);
      expect(resumeCalls, 0);

      // Pause -> Resume triggers onBackground then onResume.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(backgroundCalls, 1);
      expect(resumeCalls, 0);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(resumeCalls, 1);

      // Second consecutive resume without pause does not re-trigger.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(resumeCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'auto-detects academic stage for English username from INFO profile and fallback studentId inference',
      (tester) async {
        final store = _InMemorySettingsStore();
        final runtime = _FakeStageRuntime(
          currentStatus: const CampusRuntimeStatus(
            state: 'authenticated',
            username: 'zhang-xd26',
            secondFactorMethods: <String>[],
            overviewAvailable: true,
            automaticRecoveryEnabled: true,
          ),
          inferredGraduate: true,
        );

        // Profile omits explicit academic_stage so observer must fall back to
        // inferAcademicStage(profile.userId) using the real numeric student ID.
        final profile = InfoUserProfile.fromJson(const <String, dynamic>{
          'user_id': '2026210099',
          'name': '张测试',
          'username': 'zhang-xd26',
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appSettingsStoreProvider.overrideWithValue(store),
              campusRuntimeProvider.overrideWith((_) async => runtime),
              infoUserProfileProvider.overrideWith((_) async => profile),
            ],
            child: _host(
              SessionLifecycleObserver(
                onResume: () async {},
                child: const Text('auto-stage'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(runtime.inferredUsernames, ['2026210099']);
        expect(store.value.academicStage, AcademicStage.graduate);
      },
    );

    testWidgets(
      'cancels stale in-flight profile enrichment when user logs out',
      (tester) async {
        final store = _InMemorySettingsStore();
        final profileCompleter = Completer<InfoUserProfile>();
        final runtime = _FakeStageRuntime(
          currentStatus: const CampusRuntimeStatus(
            state: 'authenticated',
            username: 'zhang-xd26',
            secondFactorMethods: <String>[],
            overviewAvailable: true,
            automaticRecoveryEnabled: true,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appSettingsStoreProvider.overrideWithValue(store),
              campusRuntimeProvider.overrideWith((_) async => runtime),
              infoUserProfileProvider.overrideWith(
                (_) => profileCompleter.future,
              ),
            ],
            child: _host(
              SessionLifecycleObserver(
                onResume: () async {},
                child: const Text('stale-cancel'),
              ),
            ),
          ),
        );
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.text('stale-cancel')),
          listen: false,
        );
        await container.read(campusAuthProvider.notifier).logout();
        await tester.pump();

        profileCompleter.complete(
          InfoUserProfile.fromJson(const <String, dynamic>{
            'user_id': '2026210099',
            'name': '张测试',
            'academic_stage': 'graduate',
          }),
        );
        await tester.pumpAndSettle();

        // Stale completion after logout must not overwrite settings.
        expect(store.value.academicStage, isNull);
      },
    );
  });

  group('SessionRecoveryNotice & ThudoErrorState', () {
    testWidgets('SessionRecoveryNotice renders recovering, scheduled, and manual-login states', (
      tester,
    ) async {
      var retries = 0;
      var logins = 0;

      // 1. Recovering state
      await tester.pumpWidget(
        _host(
          SessionRecoveryNotice(
            recovering: true,
            scheduled: false,
            onRetry: () => retries++,
            onLogin: () => logins++,
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('session-recovery-loading')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('正在恢复登录连接'), findsOneWidget);
      expect(find.text('重新登录'), findsNothing);

      // 2. Scheduled state (hides re-login button, exposes retry icon)
      await tester.pumpWidget(
        _host(
          SessionRecoveryNotice(
            recovering: false,
            scheduled: true,
            error: '网络暂时不可用',
            onRetry: () => retries++,
            onLogin: () => logins++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('稍后自动恢复连接'), findsOneWidget);
      expect(find.text('重新登录'), findsNothing);
      await tester.tap(find.byTooltip('重试连接'));
      await tester.pumpAndSettle();
      expect(retries, 1);

      // 3. Unscheduled narrow layout (<420px) & wide layout (>=420px)
      for (final width in const [320.0, 560.0]) {
        await tester.pumpWidget(
          _host(
            SessionRecoveryNotice(
              recovering: false,
              scheduled: false,
              onRetry: () => retries++,
              onLogin: () => logins++,
            ),
            size: Size(width, 160),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('连接恢复尚未完成'), findsOneWidget);
        expect(find.text('重新登录'), findsOneWidget);
        await tester.tap(find.text('重新登录'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(logins, 2);
    });

    testWidgets('ThudoErrorState renders cleanly and triggers retry callback', (
      tester,
    ) async {
      var retried = 0;
      await tester.binding.setSurfaceSize(const Size(380, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _host(ThudoErrorState(onRetry: () => retried++)),
      );
      await tester.pumpAndSettle();

      expect(find.text('加载失败'), findsOneWidget);
      expect(find.text('暂时无法加载概览'), findsOneWidget);
      await tester.tap(find.text('重新加载'));
      await tester.pumpAndSettle();
      expect(retried, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
