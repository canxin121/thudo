import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/features/services/teaching_study_room_page.dart';

class _FakeTeachingStudyRoomGateway implements TeachingStudyRoomGateway {
  final List<Map<String, dynamic>> addCalls = [];
  final List<Map<String, dynamic>> cancelCalls = [];
  final List<String> availabilityDatesRequested = [];
  final List<String> availabilityScenesRequested = [];

  List<Map<String, dynamic>> activeReservations = [
    {
      'uuid': 'res-active-1',
      'order_no': 'ORD-20261216-01',
      'scene_name': '第六教学楼',
      'site_name': '六教6A201研讨间',
      'reserve_date': '2026-12-16',
      'start_time': '14:00',
      'end_time': '15:00',
      'status': '1',
      'status_name': '已预约',
      'can_cancel': true,
      'remark': '期中讨论',
    },
  ];

  @override
  Future<String> scenesJson() async => jsonEncode([
    {
      'uuid': 'scene-6j',
      'name': '第六教学楼',
      'campus': '校本部',
      'building': '六教',
      'open_time': '08:00-22:00',
    },
    {
      'uuid': 'scene-3j',
      'name': '第三教学楼',
      'campus': '校本部',
      'building': '三教',
      'open_time': '08:00-22:00',
    },
  ]);

  @override
  Future<String> chooseSitesJson({String sceneUuid = ''}) async =>
      jsonEncode(const []);

  @override
  Future<String> availabilityJson({
    required String sceneUuid,
    required String date,
    int pageNum = 1,
    int pageSize = 50,
  }) async {
    availabilityScenesRequested.add(sceneUuid);
    availabilityDatesRequested.add(date);
    if (sceneUuid == 'scene-3j') {
      return jsonEncode([
        {
          'uuid': 'site-3j-101',
          'scene_uuid': 'scene-3j',
          'name': '三教3101研讨间',
          'building': '三教',
          'floor': '1层',
          'capacity': 6,
          'equipment': '白板',
          'open_status': '开放',
          'reserve_status': '可约',
          'open_time': '08:00-22:00',
          'slots': [
            {
              'start_time': '10:00',
              'end_time': '11:00',
              'time_session': '10:00-11:00',
              'available': true,
              'status': '可约',
            },
          ],
        },
      ]);
    }
    return jsonEncode([
      {
        'uuid': 'site-6a-201',
        'scene_uuid': 'scene-6j',
        'name': '六教6A201研讨间',
        'building': '六教',
        'floor': '2层',
        'capacity': 8,
        'equipment': '大屏/白板',
        'open_status': '开放',
        'reserve_status': '可约',
        'open_time': '08:00-22:00',
        'slots': [
          {
            'start_time': '09:00',
            'end_time': '10:00',
            'time_session': '09:00-10:00',
            'available': true,
            'status': '可约',
          },
          {
            'start_time': '10:00',
            'end_time': '11:00',
            'time_session': '10:00-11:00',
            'available': false,
            'status': '已满',
          },
        ],
      },
    ]);
  }

  @override
  Future<String> myReservationsJson({
    int pageNum = 1,
    int pageSize = 20,
  }) async => jsonEncode(activeReservations);

  @override
  Future<String> historyReservationsJson({
    String year = '',
    String startDate = '',
    String endDate = '',
    int pageNum = 1,
    int pageSize = 20,
  }) async => jsonEncode([
    {
      'uuid': 'res-hist-1',
      'order_no': 'ORD-20261201-09',
      'scene_name': '第三教学楼',
      'site_name': '三教3205研讨间',
      'reserve_date': '2026-12-01',
      'start_time': '16:00',
      'end_time': '17:00',
      'status': '3',
      'status_name': '已完成',
      'can_cancel': false,
    },
  ]);

  @override
  Future<String> addReserveJson({
    required String sceneUuid,
    required String siteUuid,
    required String reserveDate,
    required String startTime,
    required String endTime,
    String title = '',
    List<String> memberIds = const <String>[],
    String? remark,
  }) async {
    addCalls.add({
      'sceneUuid': sceneUuid,
      'siteUuid': siteUuid,
      'reserveDate': reserveDate,
      'startTime': startTime,
      'endTime': endTime,
      'title': title,
      'memberIds': memberIds,
      'remark': remark,
    });
    return jsonEncode({
      'accepted': true,
      'order_uuid': 'ord-new-1',
      'message': '预约提交成功',
    });
  }

  @override
  Future<String> cancelReserveJson({
    required String reserveUuid,
    String? reason,
  }) async {
    cancelCalls.add({'reserveUuid': reserveUuid, 'reason': reason});
    activeReservations = activeReservations
        .where((r) => r['uuid'] != reserveUuid)
        .toList();
    return jsonEncode({
      'accepted': true,
      'order_uuid': reserveUuid,
      'message': '已取消预约',
    });
  }
}

Widget _wrapPage(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        child: child,
      ),
    ),
  );
}

void main() {
  testWidgets(
    'TeachingStudyRoomPage loads scenes, switches scene/date, books slot, and cancels reservation offline',
    (tester) async {
      final fake = _FakeTeachingStudyRoomGateway();
      await tester.pumpWidget(
        _wrapPage(
          TeachingStudyRoomPage(
            gateway: fake,
            nowProvider: () => DateTime(2026, 12, 16, 8, 30),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Top bar fallback web button + initial scenes & rooms
      expect(find.text('打开网页'), findsOneWidget);
      expect(find.text('第六教学楼'), findsOneWidget);
      expect(find.text('第三教学楼'), findsOneWidget);
      expect(find.text('六教6A201研讨间'), findsOneWidget);
      expect(find.text('09:00-10:00'), findsOneWidget);

      // Switch scene to 第三教学楼
      await tester.tap(find.byKey(const Key('teaching_study_room_scene_scene-3j')));
      await tester.pumpAndSettle();
      expect(find.text('三教3101研讨间'), findsOneWidget);

      // Switch date to tomorrow
      await tester.tap(find.byKey(const Key('teaching_study_room_date_2026-12-17')));
      await tester.pumpAndSettle();
      expect(fake.availabilityDatesRequested.last, '2026-12-17');

      // Tap available slot and confirm reservation
      await tester.tap(
        find.byKey(const Key('teaching_study_room_slot_site-3j-101_10:00')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('teaching_study_room_reserve_title_input')),
        '课程项目讨论',
      );
      await tester.enterText(
        find.byKey(const Key('teaching_study_room_reserve_members_input')),
        '2023010001,2023010002',
      );
      await tester.tap(
        find.byKey(const Key('teaching_study_room_confirm_reserve_btn')),
      );
      await tester.pumpAndSettle();

      expect(fake.addCalls, hasLength(1));
      expect(fake.addCalls.first['sceneUuid'], 'scene-3j');
      expect(fake.addCalls.first['siteUuid'], 'site-3j-101');
      expect(fake.addCalls.first['reserveDate'], '2026-12-17');
      expect(fake.addCalls.first['startTime'], '10:00');
      expect(fake.addCalls.first['endTime'], '11:00');
      expect(fake.addCalls.first['title'], '课程项目讨论');
      expect(fake.addCalls.first['memberIds'], ['2023010001', '2023010002']);

      // Switch to 我的预约 and cancel reservation
      await tester.tap(find.byKey(const Key('teaching_study_room_tab_1')));
      await tester.pumpAndSettle();
      expect(find.text('六教6A201研讨间'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('teaching_study_room_cancel_btn_res-active-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('teaching_study_room_confirm_cancel_btn')),
      );
      await tester.pumpAndSettle();

      expect(fake.cancelCalls, hasLength(1));
      expect(fake.cancelCalls.first['reserveUuid'], 'res-active-1');
      expect(find.text('当前暂无进行中的教学楼研讨间预约'), findsOneWidget);

      // Switch to 历史预约
      await tester.tap(find.byKey(const Key('teaching_study_room_tab_2')));
      await tester.pumpAndSettle();
      expect(find.text('三教3205研讨间'), findsOneWidget);
      expect(find.text('已完成'), findsOneWidget);
    },
  );

  testWidgets(
    'TeachingStudyRoomPage notifies classroom sync bus on reserve and resets state on ServiceDataSyncBus.reset()',
    (tester) async {
      final fake = _FakeTeachingStudyRoomGateway();
      await tester.pumpWidget(
        _wrapPage(
          TeachingStudyRoomPage(
            gateway: fake,
            nowProvider: () => DateTime(2026, 12, 16, 8, 30),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('六教6A201研讨间'), findsOneWidget);

      final revBefore = ServiceDataSyncBus.instance.revisionOf('classroom');
      await tester.tap(
        find.byKey(const Key('teaching_study_room_slot_site-6a-201_09:00')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('teaching_study_room_confirm_reserve_btn')),
      );
      await tester.pumpAndSettle();
      expect(ServiceDataSyncBus.instance.revisionOf('classroom'), revBefore + 1);

      // Account switch / reset clears cached scenes & reloads cleanly.
      final scenesRequestedBefore = fake.availabilityScenesRequested.length;
      ServiceDataSyncBus.instance.reset();
      await tester.pumpAndSettle();
      expect(
        fake.availabilityScenesRequested.length,
        greaterThan(scenesRequestedBefore),
      );
    },
  );
}
