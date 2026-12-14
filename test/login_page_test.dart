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
    'does not render manual undergraduate/graduate selector and allows English username login',
    (tester) async {
      String? submittedUsername;
      String? submittedPassword;
      bool? submittedGraduate = true;
      bool? submittedStageSelectionExplicit;
      bool? submittedTrustDevice;
      bool? submittedRememberCredentials;

      await tester.pumpWidget(
        _host(
          LoginPage(
            onInferAcademicStage: (_) async => null,
            onSubmit:
                (
                  username,
                  password,
                  graduate,
                  stageSelectionExplicit,
                  trustDevice,
                  rememberCredentials,
                ) async {
                  submittedUsername = username;
                  submittedPassword = password;
                  submittedGraduate = graduate;
                  submittedStageSelectionExplicit = stageSelectionExplicit;
                  submittedTrustDevice = trustDevice;
                  submittedRememberCredentials = rememberCredentials;
                },
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('login-stage-segmented')),
        findsNothing,
      );
      expect(find.text('本科生'), findsNothing);
      expect(find.text('研究生'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('login-username-field')),
        'zhang-xd26',
      );
      await tester.enterText(
        find.byKey(const ValueKey('login-password-field')),
        'secret-pass',
      );
      await tester.pumpAndSettle();

      final submitButton = find.byKey(const ValueKey('login-campus-submit'));
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(submittedUsername, 'zhang-xd26');
      expect(submittedPassword, 'secret-pass');
      expect(submittedGraduate, isNull);
      expect(submittedStageSelectionExplicit, isFalse);
      expect(submittedTrustDevice, isFalse);
      expect(submittedRememberCredentials, isTrue);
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
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(
      tester.widget<FTextFormField>(passwordFinder).obscureText,
      isFalse,
    );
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

      expect(find.text('清除全部本地数据并恢复'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cancel-reset-local-data')));
      await tester.pumpAndSettle();
      expect(resetCalls, 0);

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
