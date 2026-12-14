import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/info_portal/info_workbench_page.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thukit/info_portal.dart';

// 1x1 transparent PNG (67 bytes)
const _kValidPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

class _ProfileEnrichmentGateway implements ThuKitInfoPortalGateway {
  _ProfileEnrichmentGateway(this._profile);

  final InfoUserProfile _profile;

  Future<InfoUserProfile> userProfile() async => _profile;

  @override
  Future<InfoWorkbenchSummary> workbenchSummary() async =>
      InfoWorkbenchSummary(
        calendar: null,
        lastLoginTime: null,
        totalTodoCount: 0,
        unreadMessageCount: 0,
        todoGroups: const <InfoWorkbenchTodoGroup>[],
        deadlines: const <InfoWorkbenchDeadline>[],
        recentUnreadMessages: const <InfoPortalMessage>[],
      );

  @override
  Future<InfoWorkbenchApps> workbenchApps() async => InfoWorkbenchApps(
    frequent: const <InfoWorkbenchApp>[],
    favorite: const <InfoWorkbenchApp>[],
  );

  Future<List<InfoFavoriteDepartment>> favoriteDepartments() async =>
      const <InfoFavoriteDepartment>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Widget _wrapTestApp(Widget child, InfoUserProfile profile) {
  final gateway = _ProfileEnrichmentGateway(profile);
  return ProviderScope(
    overrides: [
      thuKitInfoPortalProvider.overrideWith((ref) async => gateway),
      infoUserProfileProvider.overrideWith((ref) async => profile),
      infoWorkbenchSummaryProvider.overrideWith(
        (ref) async => gateway.workbenchSummary(),
      ),
      infoWorkbenchAppsProvider.overrideWith(
        (ref) async => gateway.workbenchApps(),
      ),
    ],
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: FToaster(child: Scaffold(body: child)),
      ),
    ),
  );
}

void main() {
  test('InfoUserProfile.fromJson parses enriched fields and helpers', () {
    final profile = InfoUserProfile.fromJson(<String, dynamic>{
      'user_id': '2024210002',
      'name': '李四',
      'unit_code': '400',
      'unit_name': '软件学院',
      'identity_type': '硕士研究生',
      'email': 'lisi24@mails.tsinghua.edu.cn',
      'username': 'lisi24',
      'avatar_base64': _kValidPngBase64,
      'avatar_content_type': 'image/png',
      'academic_stage': 'graduate',
      'masked_phone': '139****5678',
      'en_name': 'Si Li',
      'major': '软件工程',
      'enrollment_ym': '202409',
      'campus': '校本部',
      'raw_fields': <String, dynamic>{'ryh': '2024210002'},
    });

    expect(profile.userId, '2024210002');
    expect(profile.username, 'lisi24');
    expect(profile.avatarContentType, 'image/png');
    expect(profile.avatarBytes, equals(base64Decode(_kValidPngBase64)));
    expect(profile.displayAcademicStage, '硕士研究生');
    expect(profile.displayPhone, '139****5678');
    expect(profile.enName, 'Si Li');
    expect(profile.major, '软件工程');
    expect(profile.enrollmentYm, '202409');
    expect(profile.campus, '校本部');
  });

  test('InfoUserProfile.avatarBytes returns null on malformed base64', () {
    const broken = InfoUserProfile(
      userId: '2024210002',
      avatarBase64: '!!!not-valid-base64!!!',
      academicStage: 'undergraduate',
      rawFields: <String, String>{},
    );
    expect(broken.avatarBytes, isNull);
    expect(broken.displayAcademicStage, '本科生');
  });

  testWidgets(
    'InfoWorkbenchPage renders real IC card avatar and enriched metadata',
    (tester) async {
      const profile = InfoUserProfile(
        userId: '2024210002',
        name: '李四',
        unitName: '软件学院',
        identityType: '硕士研究生',
        username: 'lisi24',
        email: 'lisi24@mails.tsinghua.edu.cn',
        avatarBase64: _kValidPngBase64,
        avatarContentType: 'image/png',
        academicStage: 'graduate',
        maskedPhone: '139****5678',
        rawFields: <String, String>{},
      );

      await tester.pumpWidget(
        _wrapTestApp(const InfoWorkbenchPage(), profile),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('info_workbench_user_profile_header')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('info_workbench_user_profile_avatar')),
        findsOneWidget,
      );
      expect(find.text('李四'), findsOneWidget);
      expect(find.text('硕士研究生'), findsOneWidget);
      expect(find.textContaining('软件学院'), findsOneWidget);
      expect(find.textContaining('lisi24@mails.tsinghua.edu.cn'), findsOneWidget);
      expect(find.textContaining('139****5678'), findsOneWidget);
    },
  );

  testWidgets(
    'InfoWorkbenchPage falls back to monogram when avatar base64 is invalid',
    (tester) async {
      const profile = InfoUserProfile(
        userId: '2024210003',
        name: '王五',
        unitName: '计算机系',
        username: 'wangwu24',
        avatarBase64: '%%%broken%%%',
        rawFields: <String, String>{},
      );

      await tester.pumpWidget(
        _wrapTestApp(const InfoWorkbenchPage(), profile),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('info_workbench_user_profile_avatar')),
        findsNothing,
      );
      expect(find.text('王'), findsOneWidget);
      expect(find.textContaining('@wangwu24'), findsOneWidget);
    },
  );
}
