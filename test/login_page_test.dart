import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/app_data_reset.dart';
import 'package:thudo/features/auth/login_page.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: .macOS,
      child: child,
    ),
  );
}

void main() {
  testWidgets('opens network login from the login page', (tester) async {
    var opened = false;
    await tester.pumpWidget(
      _host(
        LoginPage(
          onOpenNetworkLogin: () async {
            opened = true;
            return NetworkLoginEntryResult.handled;
          },
          onSubmit: (_, _, _, _, _, _) async {},
        ),
      ),
    );

    final entry = find.byKey(const ValueKey('login-network-entry'));
    expect(entry, findsOneWidget);
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(opened, isTrue);
    expect(find.widgetWithText(FButton, '登录校园账号'), findsOneWidget);
    expect(find.widgetWithText(FButton, '登录网络自助'), findsOneWidget);
    expect(find.text('洗衣机查询'), findsNothing);
    expect(find.text('管理登录账号'), findsNothing);
  });

  testWidgets(
    'always renders compact academic stage segmented control and infers stage',
    (tester) async {
      await tester.pumpWidget(
        _host(
          LoginPage(
            onInferAcademicStage: (_) async => true,
            onSubmit: (_, _, _, _, _, _) async {},
          ),
        ),
      );

      // Segmented control is permanently visible before typing (no layout jump).
      expect(
        find.byKey(const ValueKey('login-stage-segmented')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('login-stage-undergraduate')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('login-stage-graduate')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('login-username-field')),
        '2026000000',
      );
      await tester.pumpAndSettle();

      expect(find.text('自动推断：研究生，可根据需要手动修改'), findsOneWidget);
    },
  );

  testWidgets('toggles password visibility with eye icon button', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(LoginPage(onSubmit: (_, _, _, _, _, _) async {})),
    );

    final passwordFinder = find.byKey(const ValueKey('login-password-field'));
    expect(
      tester.widget<FTextFormField>(passwordFinder).obscureText,
      isTrue,
    );

    final toggle = find.byKey(
      const ValueKey('login-password-visibility-toggle'),
    );
    expect(toggle, findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(
      tester.widget<FTextFormField>(passwordFinder).obscureText,
      isFalse,
    );
  });

  testWidgets(
    'shows inline validation error instead of returning silently when invalid',
    (tester) async {
      var submitted = false;
      await tester.pumpWidget(
        _host(
          LoginPage(
            onInferAcademicStage: (_) async => null,
            onSubmit: (_, _, _, _, _, _) async {
              submitted = true;
            },
          ),
        ),
      );

      final submitButton = find.byKey(const ValueKey('login-campus-submit'));
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(submitted, isFalse);
      expect(find.byKey(const ValueKey('login-validation-error')), findsOneWidget);
      expect(find.text('请输入用户名和密码'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('login-username-field')),
        'alice',
      );
      await tester.enterText(
        find.byKey(const ValueKey('login-password-field')),
        'secret',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(submitted, isFalse);
      expect(
        find.text('请先选择学段（本科生或研究生）再登录'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'submits a manual stage with mandatory local credentials and no save switch',
    (tester) async {
      bool? submittedGraduate;
      bool? submittedStageSelectionExplicit;
      bool? submittedTrustDevice;
      bool? submittedRememberCredentials;
      await tester.pumpWidget(
        _host(
          LoginPage(
            onInferAcademicStage: (_) async => true,
            onSubmit:
                (
                  _,
                  _,
                  graduate,
                  stageSelectionExplicit,
                  trustDevice,
                  rememberCredentials,
                ) async {
                  submittedGraduate = graduate;
                  submittedStageSelectionExplicit = stageSelectionExplicit;
                  submittedTrustDevice = trustDevice;
                  submittedRememberCredentials = rememberCredentials;
                },
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const ValueKey('login-username-field')),
        '2026000000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('login-password-field')),
        'password',
      );
      await tester.pumpAndSettle();

      expect(find.text('自动推断：研究生，可根据需要手动修改'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('login-stage-undergraduate')));
      await tester.pumpAndSettle();
      expect(find.text('在此设备保存统一身份凭据'), findsNothing);
      expect(find.textContaining('明文保存在'), findsNothing);
      final submitButton = find.byKey(const ValueKey('login-campus-submit'));
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(submittedGraduate, isFalse);
      expect(submittedStageSelectionExplicit, isTrue);
      expect(submittedTrustDevice, isFalse);
      expect(submittedRememberCredentials, isTrue);
    },
  );

  testWidgets('clears the old stage choice when the username changes', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        LoginPage(
          onInferAcademicStage: (username) async => username == '2026000000',
          onSubmit: (_, _, _, _, _, _) async {},
        ),
      ),
    );

    final username = find.byKey(const ValueKey('login-username-field'));
    await tester.enterText(username, '2026000000');
    await tester.pumpAndSettle();
    expect(find.text('自动推断：研究生，可根据需要手动修改'), findsOneWidget);

    await tester.enterText(username, '2026113469');
    await tester.pumpAndSettle();
    expect(find.text('自动推断：本科生，可根据需要手动修改'), findsOneWidget);
  });

  testWidgets('ignores a stale inference result for an older username', (
    tester,
  ) async {
    final pending = <String, Completer<bool?>>{};
    await tester.pumpWidget(
      _host(
        LoginPage(
          onInferAcademicStage: (username) {
            final completer = Completer<bool?>();
            pending[username] = completer;
            return completer.future;
          },
          onSubmit: (_, _, _, _, _, _) async {},
        ),
      ),
    );

    final username = find.byKey(const ValueKey('login-username-field'));
    await tester.enterText(username, '2026000000');
    await tester.pump();
    await tester.enterText(username, '2026113469');
    await tester.pump();

    pending['2026000000']!.complete(true);
    await tester.pump();
    pending['2026113469']!.complete(false);
    await tester.pumpAndSettle();

    expect(find.text('自动推断：本科生，可根据需要手动修改'), findsOneWidget);
  });

  testWidgets(
    'reset local data action stays enabled when service is unavailable and requires confirmation',
    (tester) async {
      var resetCalls = 0;
      await tester.pumpWidget(
        _host(
          LoginPage(
            isServiceReady: false,
            errorMessage: 'THUdo 本地缓存目录配置异常，可尝试清除本地数据并恢复后重试',
            onRetry: () {},
            onResetLocalData: () async {
              resetCalls++;
              return const AppDataResetReport(
                clearedDirectoriesCount: 2,
                deletedEntriesCount: 5,
                widgetStorageCleared: true,
              );
            },
            onSubmit: (_, _, _, _, _, _) async {},
          ),
        ),
      );

      final resetButton = find.byKey(const ValueKey('login-reset-local-data'));
      expect(resetButton, findsOneWidget);
      await tester.ensureVisible(resetButton);
      await tester.tap(resetButton);
      await tester.pumpAndSettle();

      // Confirmation dialog opens; cancel must not trigger reset.
      expect(find.text('清除全部本地数据并恢复'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cancel-reset-local-data')));
      await tester.pumpAndSettle();
      expect(resetCalls, 0);

      // Re-open and confirm triggers reset and displays recovery notice.
      await tester.ensureVisible(resetButton);
      await tester.tap(resetButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-reset-local-data')));
      await tester.pumpAndSettle();

      expect(resetCalls, 1);
      expect(find.byKey(const ValueKey('login-reset-notice')), findsOneWidget);
    },
  );
}
