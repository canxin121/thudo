import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/state/service_action_state.dart';

void main() {
  test(
    'recognizes THOS public authentication failures without matching stale record references',
    () {
      for (final message in const [
        '网上服务大厅会话已失效，请重新建立登录会话',
        '网上服务大厅会话续接未确认，请重新建立登录会话',
        '网上服务大厅所需的门户会话未建立，请重试',
        '请先完成统一认证后读取网上服务大厅待办',
        '网上服务大厅阶段步骤账号会话未确认',
      ]) {
        expect(isServiceSessionProblem(message), isTrue, reason: message);
      }
      expect(isServiceSessionProblem('阶段性事项引用已失效，请刷新列表后重试'), isFalse);
      expect(isServiceSessionProblem('网上服务大厅网络连接失败，请稍后重试'), isFalse);
      expect(isServiceSessionProblem('服务会话结果未确认，请重试'), isFalse);
    },
  );

  test('recognizes the service-session errors returned by each adapter', () {
    for (final message in const [
      '网络自助服务会话未建立，请重试',
      '校园网服务会话未建立，请先登录校园网',
      '校园卡服务会话已过期，请重新建立',
      'INFO 服务会话未建立，请先建立服务会话',
      '统一认证自动续接需要交互认证，请完成当前验证',
      '请先完成网络自助登录',
      '需要二次验证后继续',
      '请重新验证身份',
    ]) {
      expect(isServiceSessionProblem(message), isTrue, reason: message);
    }
    expect(isServiceSessionProblem('服务会话结果未确认，请重试'), isFalse);
    expect(isServiceSessionProblem('请求参数无效'), isFalse);

    expect(
      isServiceSessionError(
        const ThuKitFailure(service: 'identity', code: 'session_required'),
      ),
      isTrue,
    );
    expect(
      isServiceSessionError(
        const ThuKitFailure(service: 'learn', code: 'session_expired'),
      ),
      isTrue,
    );
    expect(
      isServiceSessionError(
        const ThuKitFailure(service: 'identity', code: 'interaction_required'),
      ),
      isTrue,
    );
    expect(
      isServiceSessionError(
        const ThuKitFailure(service: 'learn', code: 'network_unavailable'),
      ),
      isFalse,
    );
    expect(
      isServiceSessionError(StateError('请先完成网络自助登录')),
      isTrue,
    );
  });

  testWidgets('keeps the first real request in a visible loading state', (
    tester,
  ) async {
    final result = Completer<int>();
    await tester.pumpWidget(
      _host(
        ServiceActionDialog<int>(
          title: '真实读取',
          load: () => result.future,
          contentBuilder: (_, value) => Text('结果 $value'),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(ServiceActionLoadingView), findsOneWidget);
    expect(find.text('真实读取'), findsOneWidget);

    result.complete(7);
    await tester.pumpAndSettle();

    expect(find.text('结果 7'), findsOneWidget);
    expect(find.byType(ServiceActionLoadingView), findsNothing);
  });

  testWidgets('distinguishes an authenticated empty result from an error', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ServiceActionDialog<List<int>>(
          title: '真实列表',
          load: () async => const <int>[],
          isEmpty: (value) => value.isEmpty,
          emptyTitle: '没有记录',
          emptyMessage: '服务已确认没有记录',
          contentBuilder: (_, value) => Text('不应显示 ${value.length}'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ServiceActionEmptyView), findsOneWidget);
    expect(find.text('服务已确认没有记录'), findsOneWidget);
    expect(find.textContaining('不应显示'), findsNothing);
    expect(find.byType(ServiceActionErrorView), findsNothing);
  });

  testWidgets('shows a session-expired error and retries the same action', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(
        ServiceActionDialog<int>(
          title: '图书馆',
          load: () async {
            calls++;
            if (calls == 1) {
              throw StateError('图书馆服务会话已过期，请重新建立');
            }
            return 3;
          },
          errorMessage: (error) =>
              error.toString().replaceFirst('Bad state: ', ''),
          contentBuilder: (_, value) => Text('座位 $value'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(find.byType(ServiceActionErrorView), findsOneWidget);
    expect(find.text('登录后继续查看'), findsOneWidget);
    expect(find.text('图书馆服务会话已过期，请重新建立'), findsOneWidget);

    await tester.tap(find.text('重试').first);
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('座位 3'), findsOneWidget);
    expect(find.byType(ServiceActionErrorView), findsNothing);
  });

  testWidgets('offers the real session recovery callback', (tester) async {
    var recoveryCalls = 0;
    await tester.pumpWidget(
      _host(
        ServiceActionDialog<int>(
          title: '图书馆',
          load: () async => throw StateError('图书馆服务会话已过期，请重新建立'),
          errorMessage: (error) =>
              error.toString().replaceFirst('Bad state: ', ''),
          onSessionExpired: () => recoveryCalls++,
          contentBuilder: (_, value) => Text('座位 $value'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录'), findsOneWidget);
    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();

    expect(recoveryCalls, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('keeps an explicit initial error until the user retries', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(
        ServiceActionDialog<int>(
          title: '服务会话',
          initialMessage: '服务会话已过期，请重新建立',
          load: () async {
            calls += 1;
            return 8;
          },
          contentBuilder: (_, value) => Text('结果 $value'),
        ),
      ),
    );
    await tester.pump();

    expect(calls, 0);
    expect(find.byType(ServiceActionErrorView), findsOneWidget);
    expect(find.text('服务会话已过期，请重新建立'), findsOneWidget);

    await tester.tap(find.text('重试').first);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('结果 8'), findsOneWidget);
  });

  testWidgets(
    'triggers session recovery UI for structured ThuKitFailure session codes',
    (tester) async {
      var recoveryCalls = 0;
      await tester.pumpWidget(
        _host(
          ServiceActionDialog<int>(
            title: '网络学堂',
            load: () async => throw const ThuKitFailure(
              service: 'learn',
              code: 'session_expired',
            ),
            onSessionExpired: () => recoveryCalls++,
            contentBuilder: (_, value) => Text('课程 $value'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ServiceActionErrorView), findsOneWidget);
      expect(find.text('登录后继续查看'), findsOneWidget);
      expect(find.text('登录'), findsOneWidget);

      await tester.tap(find.text('登录'));
      await tester.pumpAndSettle();
      expect(recoveryCalls, 1);
    },
  );
}

Widget _host(Widget child) {
  return MaterialApp(home: child);
}
