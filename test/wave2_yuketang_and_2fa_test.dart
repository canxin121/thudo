import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/service_second_factor_dialog.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/yuketang_read_page.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;

class _FakeP3Gateway implements P3CampusRuntimeGateway {
  int coursesLoadCount = 0;
  final List<({BigInt classroomId, int page, int offset})> activityCalls = [];
  final List<BigInt> replayCalls = [];
  final List<BigInt> presentationCalls = [];
  final List<({BigInt classroomId, BigInt cardId})> cardCalls = [];
  final List<String> sent2faMethods = [];
  final List<String> submitted2faCodes = [];

  bool failNext2faSubmit = false;
  String? next2faSubmitError;

  @override
  Future<runtime_api.YuketangCoursesResultDto> loadYuketangCourses() async {
    coursesLoadCount++;
    return runtime_api.YuketangCoursesResultDto(
      courses: [
        runtime_api.YuketangCourseDto(
          classroomId: BigInt.from(1001),
          courseId: BigInt.from(501),
          classroomName: '2026秋-数据结构01班',
          courseName: '数据结构与算法',
          teacherName: '邓俊辉',
          term: '2026-2027秋',
        ),
        runtime_api.YuketangCourseDto(
          classroomId: BigInt.from(1002),
          courseId: BigInt.from(502),
          classroomName: '2026秋-操作系统02班',
          courseName: '操作系统原理',
          teacherName: '陈渝',
          term: '2026-2027秋',
        ),
      ],
      generatedAt: '2026-12-13T11:00:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.YuketangActivitiesResultDto> loadYuketangActivities({
    required BigInt classroomId,
    required int page,
    required int offset,
  }) async {
    activityCalls.add((classroomId: classroomId, page: page, offset: offset));
    return runtime_api.YuketangActivitiesResultDto(
      classroomId: classroomId,
      page: page,
      offset: offset,
      total: BigInt.from(3),
      hasMore: false,
      activities: [
        runtime_api.YuketangActivityDto(
          id: BigInt.from(9001),
          classroomId: classroomId,
          kind: 'replay',
          rawType: PlatformInt64Util.from(14),
          title: '第 1 讲：绪论与复杂度分析回放',
          createdAt: '2026-09-16 08:00',
          status: '可回看',
        ),
        runtime_api.YuketangActivityDto(
          id: BigInt.from(9002),
          classroomId: classroomId,
          kind: 'presentation',
          rawType: PlatformInt64Util.from(2),
          title: '第 2 讲：向量与列表课件',
          createdAt: '2026-09-18 09:50',
          problemCount: 2,
        ),
        runtime_api.YuketangActivityDto(
          id: BigInt.from(9003),
          classroomId: classroomId,
          kind: 'homework',
          rawType: PlatformInt64Util.from(3),
          title: '第一次书面与上机练习',
          deadline: '2026-09-25 23:59',
          status: '未提交',
        ),
      ],
      generatedAt: '2026-12-13T11:01:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.YuketangReplayInfoResultDto> loadYuketangReplayInfo({
    required BigInt lessonId,
  }) async {
    replayCalls.add(lessonId);
    return runtime_api.YuketangReplayInfoResultDto(
      replay: runtime_api.YuketangReplayInfoDto(
        lessonId: lessonId,
        title: '第 1 讲：绪论与复杂度分析回放',
        durationSeconds: BigInt.from(5430),
        videoUrl: 'https://pro.yuketang.cn/v2/web/replay/9001',
        createdAt: '2026-09-16 08:00',
      ),
      generatedAt: '2026-12-13T11:02:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.YuketangPresentationDetailResultDto>
  loadYuketangPresentationDetail({required BigInt presentationId}) async {
    presentationCalls.add(presentationId);
    return runtime_api.YuketangPresentationDetailResultDto(
      presentation: runtime_api.YuketangPresentationDetailDto(
        presentationId: presentationId,
        title: '第 2 讲：向量与列表课件',
        slides: const [
          runtime_api.YuketangSlideDto(index: 0, hasProblem: false),
          runtime_api.YuketangSlideDto(index: 1, hasProblem: true),
        ],
      ),
      generatedAt: '2026-12-13T11:03:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.YuketangCardDetailResultDto> loadYuketangCardDetail({
    required BigInt classroomId,
    required BigInt cardId,
  }) async {
    cardCalls.add((classroomId: classroomId, cardId: cardId));
    return runtime_api.YuketangCardDetailResultDto(
      card: runtime_api.YuketangCardDetailDto(
        cardId: cardId,
        classroomId: classroomId,
        title: '第一次书面与上机练习',
        slideCount: 1,
        slides: const [runtime_api.YuketangSlideDto(index: 0, hasProblem: true)],
      ),
      generatedAt: '2026-12-13T11:04:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendServiceSecondFactorCode({
    required String method,
  }) async {
    sent2faMethods.add(method);
    return const runtime_api.CampusRuntimeStatusDto(
      state: 'second_factor_required',
      secondFactorMethods: ['sms', 'totp', 'wechat'],
      maskedPhone: '138****0000',
      overviewAvailable: true,
      automaticRecoveryEnabled: false,
    );
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeServiceSecondFactor({
    required String verificationCode,
  }) async {
    submitted2faCodes.add(verificationCode);
    if (failNext2faSubmit) {
      failNext2faSubmit = false;
      return runtime_api.CampusRuntimeStatusDto(
        state: 'second_factor_required',
        secondFactorMethods: const ['sms', 'totp', 'wechat'],
        maskedPhone: '138****0000',
        overviewAvailable: true,
        automaticRecoveryEnabled: false,
        error: next2faSubmitError ?? '验证码错误，请重新输入',
      );
    }
    return const runtime_api.CampusRuntimeStatusDto(
      state: 'authenticated',
      secondFactorMethods: [],
      overviewAvailable: true,
      automaticRecoveryEnabled: false,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _appHost(Widget child) => ProviderScope(
  child: MaterialApp(theme: ThudoTheme.light(), home: child),
);

void main() {
  group('YuketangReadPage', () {
    testWidgets(
      'loads courses, activities, and opens AlertDialog details for replay, presentation, and card',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final gateway = _FakeP3Gateway();
        await tester.pumpWidget(_appHost(YuketangReadPage(gateway: gateway)));
        await tester.pumpAndSettle();

        expect(gateway.coursesLoadCount, 1);
        expect(find.text('荷塘雨课堂'), findsOneWidget);
        expect(find.text('在浏览器中打开雨课堂'), findsOneWidget);
        expect(find.text('数据结构与算法'), findsOneWidget);
        expect(find.textContaining('邓俊辉'), findsOneWidget);
        expect(find.text('操作系统原理'), findsOneWidget);

        // Select first course -> loads activities with page=1, offset=20.
        await tester.tap(find.text('数据结构与算法'));
        await tester.pumpAndSettle();

        expect(gateway.activityCalls, hasLength(1));
        expect(gateway.activityCalls.first.classroomId, BigInt.from(1001));
        expect(gateway.activityCalls.first.page, 1);
        expect(gateway.activityCalls.first.offset, 20);
        expect(find.text('第 1 讲：绪论与复杂度分析回放'), findsOneWidget);
        expect(find.text('第 2 讲：向量与列表课件'), findsOneWidget);
        expect(find.text('第一次书面与上机练习'), findsOneWidget);

        // Open replay detail AlertDialog.
        await tester.tap(find.text('第 1 讲：绪论与复杂度分析回放'));
        await tester.pumpAndSettle();

        expect(find.byType(ThudoDialog), findsOneWidget);
        expect(gateway.replayCalls, [BigInt.from(9001)]);
        expect(find.text('时长：01:30:30'), findsOneWidget);
        expect(find.text('打开回放'), findsOneWidget);
        expect(find.text('复制链接'), findsOneWidget);
        expect(
          find.textContaining('https://pro.yuketang.cn/v2/web/replay/9001'),
          findsNothing,
        );
        expect(find.text('在 WebView 中打开'), findsOneWidget);

        await tester.tap(find.text('关闭'));
        await tester.pumpAndSettle();
        expect(find.byType(ThudoDialog), findsNothing);

        // Open presentation detail AlertDialog.
        await tester.tap(find.text('第 2 讲：向量与列表课件'));
        await tester.pumpAndSettle();

        expect(find.byType(ThudoDialog), findsOneWidget);
        expect(gateway.presentationCalls, [BigInt.from(9002)]);
        expect(find.text('总页数：2 页'), findsOneWidget);
        expect(find.text('含随堂习题：1 页'), findsOneWidget);
        expect(find.text('第 2 页 · 含随堂习题'), findsOneWidget);
        expect(find.text('打开雨课堂网页'), findsOneWidget);

        await tester.tap(find.text('关闭'));
        await tester.pumpAndSettle();

        // Open card/homework detail AlertDialog.
        await tester.tap(find.text('第一次书面与上机练习'));
        await tester.pumpAndSettle();

        expect(find.byType(ThudoDialog), findsOneWidget);
        expect(gateway.cardCalls, [
          (classroomId: BigInt.from(1001), cardId: BigInt.from(9003)),
        ]);
        expect(find.text('共 1 页内容'), findsOneWidget);

        await tester.tap(find.text('关闭'));
        await tester.pumpAndSettle();

        // Refresh reloads courses and selected course activities.
        await tester.tap(find.byTooltip('刷新'));
        await tester.pumpAndSettle();
        expect(gateway.coursesLoadCount, 2);
        expect(gateway.activityCalls, hasLength(2));
      },
    );
  });

  group('peer_service_registry academic_yuketang', () {
    test('registers academic_yuketang with expected metadata and keywords', () {
      final spec = peerServiceById['academic_yuketang'];
      expect(spec, isNotNull);
      expect(spec!.title, '荷塘雨课堂');
      expect(spec.category, ServiceCategory.academics);
      final corpus = peerServiceSearchText(spec);
      expect(corpus, contains('雨课堂'));
      expect(corpus, contains('yuketang'));
      expect(corpus, contains('课件'));
      expect(corpus, contains('回放'));
    });

    testWidgets('openPeerService opens YuketangReadPage', (tester) async {
      await tester.pumpWidget(
        _appHost(
          Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  final handled = openPeerService(context, 'academic_yuketang');
                  expect(handled, isTrue);
                },
                child: const Text('打开雨课堂'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开雨课堂'));
      await tester.pumpAndSettle();

      expect(find.byType(YuketangReadPage), findsOneWidget);
    });
  });

  group('showServiceSecondFactorDialog', () {
    testWidgets(
      'sends code, handles failure feedback, and completes verification returning true',
      (tester) async {
        final gateway = _FakeP3Gateway()..failNext2faSubmit = true;
        bool? dialogResult;

        await tester.pumpWidget(
          _appHost(
            Consumer(
              builder: (context, ref, _) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    dialogResult = await showServiceSecondFactorDialog(
                      context,
                      ref,
                      serviceTitle: '荷塘雨课堂',
                      gateway: gateway,
                    );
                  },
                  child: const Text('触发二次验证'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('触发二次验证'));
        await tester.pumpAndSettle();

        expect(find.byType(ThudoDialog), findsOneWidget);
        expect(find.text('荷塘雨课堂 · 二次验证'), findsOneWidget);

        // Switch to 动态码 then back to 短信验证码 and send code.
        await tester.tap(find.text('动态码'));
        await tester.pumpAndSettle();
        expect(find.text('发送验证码'), findsNothing);
        await tester.tap(find.text('短信验证码'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('发送验证码'));
        await tester.pumpAndSettle();

        expect(gateway.sent2faMethods, ['sms']);
        expect(find.textContaining('验证码已发送'), findsOneWidget);
        expect(find.text('绑定手机号：138****0000'), findsOneWidget);

        // Enter wrong code -> shows failure feedback and stays open.
        await tester.enterText(find.byType(ThudoTextField), '000000');
        await tester.tap(find.text('提交验证'));
        await tester.pumpAndSettle();

        expect(gateway.submitted2faCodes, ['000000']);
        expect(find.text('验证码错误，请重试'), findsOneWidget);
        expect(find.byType(ThudoDialog), findsOneWidget);
        expect(dialogResult, isNull);

        // Enter valid code -> completes and pops true.
        await tester.enterText(find.byType(ThudoTextField), '123456');
        await tester.tap(find.text('提交验证'));
        await tester.pumpAndSettle();

        expect(gateway.submitted2faCodes, ['000000', '123456']);
        expect(find.byType(ThudoDialog), findsNothing);
        expect(dialogResult, isTrue);
      },
    );
  });
}
