import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thyou/core/core.dart';
import 'package:thyou/features/auth/login_page.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThyouTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: .macOS,
      child: child,
    ),
  );
}

void main() {
  testWidgets('hides academic stage until a username is entered', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        LoginPage(
          onInferAcademicStage: (_) async => true,
          onSubmit: (_, _, _, _, _, _) async {},
        ),
      ),
    );

    expect(find.byType(DropdownButtonFormField<bool>), findsNothing);

    await tester.enterText(find.byType(TextFormField).first, '2026213469');
    await tester.pumpAndSettle();

    final stageField = tester.widget<DropdownButtonFormField<bool>>(
      find.byType(DropdownButtonFormField<bool>),
    );
    expect(stageField.initialValue, isTrue);
    expect(find.text('自动推断：研究生，可根据需要手动修改'), findsOneWidget);
  });

  testWidgets(
    'uses the inferred stage by default and submits a manual override',
    (tester) async {
      bool? submittedGraduate;
      bool? submittedStageSelectionExplicit;
      bool? submittedTrustDevice;
      await tester.pumpWidget(
        _host(
          LoginPage(
            onInferAcademicStage: (_) async => true,
            onSubmit:
                (_, _, graduate, stageSelectionExplicit, trustDevice, _) async {
                  submittedGraduate = graduate;
                  submittedStageSelectionExplicit = stageSelectionExplicit;
                  submittedTrustDevice = trustDevice;
                },
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField).first, '2026213469');
      await tester.enterText(find.byType(TextFormField).last, 'password');
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<DropdownButtonFormField<bool>>(
              find.byType(DropdownButtonFormField<bool>),
            )
            .initialValue,
        isTrue,
      );

      await tester.tap(find.byType(DropdownButtonFormField<bool>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('本科生').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(FButton));
      await tester.tap(find.byType(FButton));
      await tester.pumpAndSettle();

      expect(submittedGraduate, isFalse);
      expect(submittedStageSelectionExplicit, isTrue);
      expect(submittedTrustDevice, isFalse);
    },
  );

  testWidgets(
    'defaults automatic recovery to the private vault and submits it',
    (tester) async {
      bool? submittedRememberCredentials;
      await tester.pumpWidget(
        _host(
          LoginPage(
            onInferAcademicStage: (_) async => false,
            onSubmit: (_, _, _, _, _, rememberCredentials) async {
              submittedRememberCredentials = rememberCredentials;
            },
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField).first, '2026113469');
      await tester.enterText(find.byType(TextFormField).last, 'password');
      await tester.pumpAndSettle();
      expect(find.text('允许自动续接（THYou 私有凭证库）'), findsOneWidget);

      final recoveryTile = find.ancestor(
        of: find.text('允许自动续接（THYou 私有凭证库）'),
        matching: find.byType(CheckboxListTile),
      );
      expect(tester.widget<CheckboxListTile>(recoveryTile).value, isTrue);
      await tester.ensureVisible(recoveryTile);
      await tester.ensureVisible(find.byType(FButton));
      await tester.tap(find.byType(FButton));
      await tester.pumpAndSettle();

      expect(submittedRememberCredentials, isTrue);
    },
  );

  testWidgets('inherits saved recovery opt-in but allows manual cancellation', (
    tester,
  ) async {
    bool? submittedRememberCredentials;
    await tester.pumpWidget(
      _host(
        LoginPage(
          initialUsername: '2026213469',
          initialRememberCredentials: true,
          onInferAcademicStage: (_) async => true,
          onSubmit: (_, _, _, _, _, rememberCredentials) async {
            submittedRememberCredentials = rememberCredentials;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField).last, 'password');
    await tester.pumpAndSettle();
    final recoveryTile = find.ancestor(
      of: find.text('允许自动续接（THYou 私有凭证库）'),
      matching: find.byType(CheckboxListTile),
    );
    expect(tester.widget<CheckboxListTile>(recoveryTile).value, isTrue);
    await tester.ensureVisible(recoveryTile);
    await tester.tap(recoveryTile);
    await tester.ensureVisible(find.byType(FButton));
    await tester.tap(find.byType(FButton));
    await tester.pumpAndSettle();

    expect(submittedRememberCredentials, isFalse);
  });

  testWidgets('clears the old stage choice when the username changes', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        LoginPage(
          onInferAcademicStage: (username) async => username == '2026213469',
          onSubmit: (_, _, _, _, _, _) async {},
        ),
      ),
    );

    final username = find.byType(TextFormField).first;
    await tester.enterText(username, '2026213469');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButtonFormField<bool>>(
            find.byType(DropdownButtonFormField<bool>),
          )
          .initialValue,
      isTrue,
    );

    await tester.enterText(username, '2026113469');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButtonFormField<bool>>(
            find.byType(DropdownButtonFormField<bool>),
          )
          .initialValue,
      isFalse,
    );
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

    final username = find.byType(TextFormField).first;
    await tester.enterText(username, '2026213469');
    await tester.pump();
    await tester.enterText(username, '2026113469');
    await tester.pump();

    pending['2026213469']!.complete(true);
    await tester.pump();
    pending['2026113469']!.complete(false);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<DropdownButtonFormField<bool>>(
            find.byType(DropdownButtonFormField<bool>),
          )
          .initialValue,
      isFalse,
    );
  });
}
