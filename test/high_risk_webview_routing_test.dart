import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/learn_homework/learn_course_homework_dialog.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;

class _FakeHomeworkGateway implements LearnHomeworkRuntimeGateway {
  int listCalls = 0;

  @override
  Future<LearnHomeworkList> loadLearnHomework({required String courseId}) async {
    listCalls++;
    return LearnHomeworkList(
      courseId: courseId,
      items: const [
        LearnHomework(
          selector: 'hw_001',
          title: '第一次书面作业',
          state: 'pending',
          dueAt: '2026-12-20T23:59:00+08:00',
          detailAvailable: true,
        ),
      ],
      source: 'live',
      status: 'ready',
      generatedAt: '2026-12-13T10:00:00+08:00',
    );
  }

  @override
  Future<LearnHomeworkDetail> loadLearnHomeworkDetail({
    required String selector,
  }) async {
    return LearnHomeworkDetail(
      selector: selector,
      description: '请完成第 1-3 题并上传 PDF',
      attachments: const [],
      source: 'live',
      status: 'ready',
      generatedAt: '2026-12-13T10:00:00+08:00',
    );
  }
}

void main() {
  tearDown(() {
    AppWebViewBridge.instance.reset();
  });

  test('exact high-risk write URLs point to verified tsinghua.edu.cn endpoints', () {
    expect(
      CampusWebViewRegistry.courseAssessmentUrl,
      contains('yyfwid=0D8B99BA23FD2BA22428D9C8AA0AB508'),
    );
    expect(
      CampusWebViewRegistry.sportsVenueBookingUrl,
      contains('yyfwid=5539ECF8CD815C7D3F5A8EE0A2D72441'),
    );
    expect(
      CampusWebViewRegistry.campusCardServiceUrl,
      contains('yyfwid=2815F1713C4E71AADC36A84055CE273D'),
    );
    expect(
      CampusWebViewRegistry.dormElectricityPurchaseUrl,
      'https://myhome.tsinghua.edu.cn/netweb_user/recharge_ele.aspx',
    );
    expect(
      CampusWebViewRegistry.learnHomeworkUrl('c_123', 'hw_456'),
      'https://learn.tsinghua.edu.cn/f/wlxt/kczy/zy/student/tijiao?wlkcid=c_123&xszyid=hw_456',
    );
    expect(
      CampusWebViewRegistry.learnHomeworkUrl(
        'c_123',
        'hw_456',
        state: 'graded',
      ),
      'https://learn.tsinghua.edu.cn/f/wlxt/kczy/zy/student/viewCj?wlkcid=c_123&xszyid=hw_456',
    );
    expect(
      CampusWebViewRegistry.thosServiceUrl('svc_789'),
      'https://thos.tsinghua.edu.cn/fp/view?m=fp#from=hall&serveID=svc_789',
    );
  });

  testWidgets(
    'LearnCourseHomeworkDialog routes homework submission to exact AuthenticatedWebViewPage and refreshes on close',
    (tester) async {
      String? loadedUrl;
      AppWebViewBridge.instance.registerSessionLoader((url) async {
        loadedUrl = url;
        return CampusWebViewSession(
          targetUrl: url,
          authenticated: true,
          cookies: const [
            CampusWebViewCookie(
              name: 'JSESSIONID',
              value: 'test-session',
              domain: 'learn.tsinghua.edu.cn',
              path: '/',
              secure: true,
              httpOnly: true,
            ),
          ],
        );
      });
      AppWebViewBridge.instance.configureTestingOverrides(
        cookieInjector: (_, _) async {},
        webViewBuilder: (context, buildCtx) => Center(
          child: Text('MOCK_WEBVIEW:${buildCtx.session.targetUrl}'),
        ),
      );

      final gateway = _FakeHomeworkGateway();
      const course = runtime_api.LearnCourseDto(
        courseId: '2026-CS-101',
        title: '高等算法设计',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LearnCourseHomeworkDialog(
              course: course,
              gateway: gateway,
              onSessionExpired: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(gateway.listCalls, 1);
      expect(find.text('学堂作业页'), findsOneWidget);

      await tester.tap(find.text('第一次书面作业'));
      await tester.pumpAndSettle();

      expect(find.text('在免登录学堂提交/查看'), findsOneWidget);
      await tester.tap(find.text('在免登录学堂提交/查看'));
      await tester.pumpAndSettle();

      expect(
        loadedUrl,
        CampusWebViewRegistry.learnHomeworkUrl('2026-CS-101', 'hw_001'),
      );
      expect(find.text('已同步校园登录态'), findsOneWidget);

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(gateway.listCalls, 2);
    },
  );
}
