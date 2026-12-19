import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/services/yuketang_read_page.dart';
import 'package:thukit/thukit.dart' as thukit;

class _FakeQrService implements YuketangQrLoginService {
  @override
  Future<thukit.YuketangLoginStatus> checkLoginStatus() async =>
      const thukit.YuketangLoginStatus(
        authenticated: true,
        hasSessionCookie: true,
      );

  @override
  Future<thukit.YuketangQrLoginPoll> pollQrLogin({
    required String token,
    int timeoutSecs = 10,
  }) async => const thukit.YuketangQrLoginPoll(
    status: 'pending',
    hasSessionCookie: true,
  );

  @override
  Future<thukit.YuketangQrLoginSession> startQrLogin() async =>
      const thukit.YuketangQrLoginSession(
        qrContent: 'https://pro.yuketang.cn/qr',
        token: 'tok',
      );
}

class _FakeYuketangDataSource implements YuketangReadDataSource {
  _FakeYuketangDataSource({
    required this.courseList,
    required this.onLearnLogs,
  });

  final List<Map<String, dynamic>> courseList;
  final Future<Map<String, dynamic>> Function(
    BigInt classroomId,
    int page,
    int offset,
  )
  onLearnLogs;

  final List<(BigInt classroomId, int page, int offset)> requestedPages = [];
  int cardDetailCalls = 0;

  @override
  Future<Map<String, dynamic>> userInfo() async => <String, dynamic>{
    'user_id': 22466675,
    'name': '测试同学',
    'school_name': '清华大学',
  };

  @override
  Future<List<Map<String, dynamic>>> courses() async => courseList;

  @override
  Future<Map<String, dynamic>> learnLogs({
    required BigInt classroomId,
    required int page,
    required int offset,
  }) {
    requestedPages.add((classroomId, page, offset));
    return onLearnLogs(classroomId, page, offset);
  }

  @override
  Future<Map<String, dynamic>> cardDetail({
    required BigInt classroomId,
    required BigInt cardId,
  }) async {
    cardDetailCalls++;
    return <String, dynamic>{
      'card_id': cardId.toInt(),
      'classroom_id': classroomId.toInt(),
      'title': 'Card',
      'slide_count': 0,
      'slides': const <dynamic>[],
    };
  }

  @override
  Future<Map<String, dynamic>> presentation(BigInt presentationId) async =>
      <String, dynamic>{
        'presentation_id': presentationId.toInt(),
        'title': 'Slides',
        'slides': const <dynamic>[],
      };

  @override
  Future<Map<String, dynamic>> replayInfo(BigInt lessonId) async =>
      <String, dynamic>{
        'lesson_id': lessonId.toInt(),
        'title': 'Replay',
      };
}

Widget _wrapPage(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'selecting 积极分子 course requests 0-based page=0 and displays all activities',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dataSource = _FakeYuketangDataSource(
        courseList: const <Map<String, dynamic>>[
          <String, dynamic>{
            'classroom_id': 3210131,
            'course_id': 1381421,
            'classroom_name': '清华大学',
            'course_name': '2026秋季学期积极分子学习班',
            'teacher_name': '清华大学',
            'term': '202601',
          },
        ],
        onLearnLogs: (classroomId, page, offset) async {
          if (page != 0) {
            return <String, dynamic>{
              'classroom_id': classroomId.toInt(),
              'page': page,
              'offset': offset,
              'total': 0,
              'has_more': false,
              'activities': const <dynamic>[],
            };
          }
          return <String, dynamic>{
            'classroom_id': classroomId.toInt(),
            'page': 0,
            'offset': offset,
            'total': 3,
            'has_more': false,
            'activities': const <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 9209465,
                'classroom_id': 3210131,
                'courseware_id': '1839656501130950528',
                'kind': 'replay',
                'raw_type': 14,
                'title': '2026秋季学期积极分子学习班（下午场）',
                'status': '已签到',
              },
              <String, dynamic>{
                'id': 9209120,
                'classroom_id': 3210131,
                'courseware_id': '1839489223059961728',
                'kind': 'replay',
                'raw_type': 14,
                'title': '2026秋季学期积极分子学习班（上午场）',
                'status': '缺勤',
              },
              <String, dynamic>{
                'id': 9194202,
                'classroom_id': 3210131,
                'courseware_id': '18930',
                'kind': 'homework',
                'raw_type': 15,
                'title': '如何撰写《思想汇报》——严鸢飞 等',
                'status': '包含1章 · 4小节 · 8个学习单元',
                'deadline': '2026-12-30T15:59:59Z',
              },
            ],
          };
        },
      );

      await tester.pumpWidget(
        _wrapPage(
          YuketangReadPage(
            embedded: true,
            qrLoginService: _FakeQrService(),
            dataSource: dataSource,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2026秋季学期积极分子学习班'), findsOneWidget);
      await tester.tap(find.text('2026秋季学期积极分子学习班'));
      await tester.pumpAndSettle();

      // Regression guard: Yuketang /v2/api/web/logs/learn is 0-indexed.
      expect(dataSource.requestedPages, hasLength(1));
      expect(dataSource.requestedPages.first.$1, BigInt.from(3210131));
      expect(dataSource.requestedPages.first.$2, 0);

      expect(find.text('该课程暂无课堂活动'), findsNothing);
      expect(find.text('共 3 项'), findsOneWidget);
      expect(find.text('2026秋季学期积极分子学习班（下午场）'), findsOneWidget);
      expect(find.text('2026秋季学期积极分子学习班（上午场）'), findsOneWidget);
      expect(find.text('如何撰写《思想汇报》——严鸢飞 等'), findsOneWidget);
      expect(find.text('已签到'), findsOneWidget);
      expect(find.text('缺勤'), findsOneWidget);
      expect(find.text('包含1章 · 4小节 · 8个学习单元'), findsOneWidget);

      // Tapping type=15 MOOC unit opens summary dialog without hitting cardDetail.
      await tester.tap(find.text('如何撰写《思想汇报》——严鸢飞 等'));
      await tester.pumpAndSettle();
      expect(dataSource.cardDetailCalls, 0);
      expect(find.textContaining('截止时间：2026-12-30T15:59:59Z'), findsOneWidget);
    },
  );

  testWidgets('paginates from page=0 to page=1 when has_more is true', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dataSource = _FakeYuketangDataSource(
      courseList: const <Map<String, dynamic>>[
        <String, dynamic>{
          'classroom_id': 1498406,
          'course_id': 935063,
          'classroom_name': '清华大学',
          'course_name': '网络安全培训',
          'teacher_name': '清华大学',
        },
      ],
      onLearnLogs: (classroomId, page, offset) async {
        if (page == 0) {
          return <String, dynamic>{
            'classroom_id': classroomId.toInt(),
            'page': 0,
            'offset': offset,
            'total': 0,
            'has_more': true,
            'activities': const <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 9206680,
                'classroom_id': 1498406,
                'kind': 'presentation',
                'raw_type': 2,
                'title': '第十期 共同守护网络安全',
              },
            ],
          };
        }
        return <String, dynamic>{
          'classroom_id': classroomId.toInt(),
          'page': 1,
          'offset': offset,
          'total': 0,
          'has_more': false,
          'activities': const <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 8633005,
              'classroom_id': 1498406,
              'kind': 'announcement',
              'raw_type': 9,
              'title': '2025年度网络安全培训通知',
              'status': '已读',
            },
          ],
        };
      },
    );

    await tester.pumpWidget(
      _wrapPage(
        YuketangReadPage(
          embedded: true,
          qrLoginService: _FakeQrService(),
          dataSource: dataSource,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('网络安全培训'));
    await tester.pumpAndSettle();
    expect(find.text('第十期 共同守护网络安全'), findsOneWidget);
    expect(find.text('加载更多活动'), findsOneWidget);

    await tester.tap(find.text('加载更多活动'));
    await tester.pumpAndSettle();

    expect(
      dataSource.requestedPages.map((e) => e.$2).toList(),
      equals(<int>[0, 1]),
    );
    expect(find.text('2025年度网络安全培训通知'), findsOneWidget);
    expect(find.text('共 2 项'), findsOneWidget);
  });
}
