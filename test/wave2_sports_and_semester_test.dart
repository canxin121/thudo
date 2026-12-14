import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/features/registrar/registrar_read_pages.dart';
import 'package:thudo/features/schedule/semester_schedule_page.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/features/sports/sports_page.dart';
import 'package:thudo/src/rust/api/academic.dart' as academic_api;
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_sports_controller.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/sports.dart' as sdk;

final _transparentPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

provenance.ReadMetadata _metadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 12, 13, 3),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeSlotReference implements sdk.SportsSlotReference {
  const _FakeSlotReference(this.tag);
  final String tag;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLegacySportsGateway implements SportsGateway {
  @override
  Future<sdk.ReadResult<sdk.SportsResources>> resources({
    required String gymId,
    required String itemId,
    required String date,
  }) async {
    return sdk.ReadResult(
      data: sdk.SportsResources(
        count: 1,
        init: 1,
        phone: '13800000000',
        data: const [
          sdk.SportsResource(
            resId: '101',
            resHash: 'opaque-hash',
            timeSession: '18:00-19:00',
            fieldName: '1号场地',
            overlaySize: null,
            canNetBook: true,
            cost: '40',
            bookId: null,
            locked: false,
            userType: '校内',
            paymentStatus: null,
            bookable: _FakeSlotReference('slot-101'),
          ),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<sdk.ReadResult<List<sdk.SportsReservationRecord>>> records() async {
    return sdk.ReadResult(
      data: const [
        sdk.SportsReservationRecord(
          name: '综合体育馆',
          field: '3号场地',
          time: '2026-12-13 19:00-20:00',
          price: '60',
          method: '已支付',
          bookTimestamp: null,
          bookId: null,
          payId: null,
          withdrawable: null,
        ),
      ],
      metadata: _metadata(),
    );
  }

  @override
  Future<sdk.SportsCaptcha> captcha() async =>
      sdk.SportsCaptcha(bytes: _transparentPng, contentType: 'image/png');

  @override
  Future<void> makeOrder(sdk.SportsSlotReference slot, String captcha) async {}

  @override
  Future<void> cancelReservation(sdk.SportsReservationReference record) async {}
}

class _FakeP3SportsRuntime
    implements CampusRuntimeGateway, P3CampusRuntimeGateway {
  int creditCalls = 0;
  final List<
    ({String year, String startDate, String endDate, int pageNum, int pageSize})
  >
  historyCalls = [];

  List<runtime_api.SportsVenueCreditRecordDto> creditRecords = const [
    runtime_api.SportsVenueCreditRecordDto(
      sceneName: '气膜馆',
      occurDate: '2026-11-10',
      score: 2,
      kindType: '爽约扣分',
      active: true,
      memo: '未按时签到',
    ),
    runtime_api.SportsVenueCreditRecordDto(
      sceneName: '西体育馆',
      occurDate: '2025-09-01',
      score: 1,
      kindType: '迟到',
      active: false,
      memo: '已过有效期',
    ),
  ];

  Map<String, List<runtime_api.SportsVenueHistoryRecordDto>> historyByYear = {
    '2026': const [
      runtime_api.SportsVenueHistoryRecordDto(
        resvUuid: 'secret-uuid-2026',
        sceneName: '气膜馆',
        siteNames: ['1号场地', '2号场地'],
        title: '羽毛球场地预约',
        resvTime: '2026-12-01 18:00-19:00',
        status: '已完成',
      ),
    ],
    '2025': const [
      runtime_api.SportsVenueHistoryRecordDto(
        resvUuid: 'secret-uuid-2025',
        sceneName: '综合体育馆',
        siteNames: ['A区3号'],
        title: '乒乓球历史预约',
        resvTime: '2025-10-15 16:00-17:00',
        status: '已完成',
      ),
    ],
  };

  Object? creditError;

  @override
  Future<runtime_api.SportsVenueCreditResultDto> loadSportsVenueCredit({
    required int pageNum,
    required int pageSize,
  }) async {
    creditCalls++;
    if (creditError != null) throw creditError!;
    return runtime_api.SportsVenueCreditResultDto(
      pageNum: pageNum,
      pageSize: pageSize,
      records: creditRecords,
      generatedAt: '2026-12-13T11:00:00+08:00',
      source: 'live',
      status: 'live_confirmed',
    );
  }

  @override
  Future<runtime_api.SportsVenueHistoryResultDto> loadSportsVenueHistory({
    required String year,
    required String startDate,
    required String endDate,
    required int pageNum,
    required int pageSize,
  }) async {
    historyCalls.add((
      year: year,
      startDate: startDate,
      endDate: endDate,
      pageNum: pageNum,
      pageSize: pageSize,
    ));
    return runtime_api.SportsVenueHistoryResultDto(
      year: year,
      pageNum: pageNum,
      pageSize: pageSize,
      records: historyByYear[year] ?? const [],
      generatedAt: '2026-12-13T11:00:00+08:00',
      source: 'live',
      status: 'live_confirmed',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSemesterScheduleGateway implements SemesterScheduleRuntimeGateway {
  _FakeSemesterScheduleGateway(this._schedule);

  final CampusSemesterSchedule _schedule;
  int calls = 0;

  @override
  Future<CampusSemesterSchedule> loadSemesterSchedule() async {
    calls++;
    return _schedule;
  }
}

class _FakeRegistrarGateway implements RegistrarRuntimeGateway {
  _FakeRegistrarGateway({this.grades, this.exams});

  final RegistrarGradeReport? grades;
  final RegistrarExamReport? exams;
  int gradeCalls = 0;
  int examCalls = 0;

  @override
  Future<RegistrarGradeReport> loadRegistrarGrades() async {
    gradeCalls++;
    return grades ??
        const academic_api.CampusGradeReportDto(
          stage: 'undergraduate',
          courses: [],
        );
  }

  @override
  Future<RegistrarExamReport> loadRegistrarUndergraduateExams() async {
    examCalls++;
    return exams ??
        const runtime_api.CampusExamReportDto(
          stage: 'undergraduate',
          examCount: 0,
          exams: [],
        );
  }
}

CampusSemesterSchedule _sampleSchedule() {
  return const campus_api.CampusSemesterScheduleDto(
    semester: '2026-2027-1',
    stage: 'undergraduate',
    firstDay: '2026-09-14',
    lastDay: '2027-01-17',
    weekCount: 18,
    currentWeek: 1,
    generatedAt: '2026-12-13T10:00:00+08:00',
    source: 'live',
    status: 'ready',
    events: [
      campus_api.CampusScheduleDto(
        id: 'course-1',
        title: '编译原理',
        startsAt: '2026-09-14T08:00:00+08:00',
        endsAt: '2026-09-14T09:35:00+08:00',
        location: '六教 6A101',
        kind: 'course',
        allDay: false,
      ),
    ],
  );
}

void main() {
  tearDown(() {
    AppWebViewBridge.instance.reset();
  });

  group('Wave 2 SportsPage credit & history integration', () {
    testWidgets(
      'renders sports credit score, violation records, and supports refresh',
      (tester) async {
        final legacyGateway = _FakeLegacySportsGateway();
        final p3Runtime = _FakeP3SportsRuntime();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              thuKitSportsGatewayProvider.overrideWith(
                (_) async => legacyGateway,
              ),
              campusRuntimeProvider.overrideWith((_) async => p3Runtime),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: SportsPage(
                initialDate: DateTime(2026, 12, 13),
                initialTabIndex: 1,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(p3Runtime.creditCalls, 1);
        expect(find.text('体育信用分与违约记录'), findsOneWidget);
        expect(find.text('当前信用分 98 分'), findsOneWidget);
        expect(find.text('气膜馆'), findsOneWidget);
        expect(find.text('爽约扣分'), findsOneWidget);
        expect(find.text('生效中'), findsOneWidget);
        expect(find.text('-2 分'), findsOneWidget);
        expect(find.textContaining('未按时签到'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('sports-credit-refresh')));
        await tester.pumpAndSettle();

        expect(p3Runtime.creditCalls, 2);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders new-system venue history, switches year, refreshes, and keeps WebView booking boundary',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1000, 1200));
        String? openedWebViewUrl;
        AppWebViewBridge.instance.registerSessionLoader((url) async {
          openedWebViewUrl = url;
          return CampusWebViewSession(
            targetUrl: url,
            authenticated: true,
            cookies: const [],
          );
        });
        AppWebViewBridge.instance.configureTestingOverrides(
          cookieInjector: (_, _) async {},
          webViewBuilder: (context, buildCtx) =>
              Center(child: Text('MOCK_WEBVIEW:${buildCtx.session.targetUrl}')),
        );

        final legacyGateway = _FakeLegacySportsGateway();
        final p3Runtime = _FakeP3SportsRuntime();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              thuKitSportsGatewayProvider.overrideWith(
                (_) async => legacyGateway,
              ),
              campusRuntimeProvider.overrideWith((_) async => p3Runtime),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: SportsPage(initialDate: DateTime(2026, 12, 13)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tab 0 should focus on venue availability without duplicate history/credit sections.
        expect(find.text('新系统场馆历史预约'), findsNothing);

        // Switch to Tab 1 (预约记录与信用) to verify history & year switching.
        await tester.tap(find.text('预约记录与信用'));
        await tester.pumpAndSettle();

        expect(p3Runtime.historyCalls, hasLength(1));
        expect(p3Runtime.historyCalls.first.year, '2026');
        expect(p3Runtime.historyCalls.first.startDate, '2026-01-01');
        expect(p3Runtime.historyCalls.first.endDate, '2026-12-31');

        final historyTitle = find.text('羽毛球场地预约');
        await tester.scrollUntilVisible(historyTitle, 200);
        await tester.pumpAndSettle();
        expect(historyTitle, findsOneWidget);
        expect(find.textContaining('1号场地、2号场地'), findsOneWidget);
        expect(find.textContaining('secret-uuid-2026'), findsNothing);

        // Switch history year to 2025.
        final year2025Chip = find.byKey(
          const ValueKey('sports-history-year-2025'),
        );
        await tester.ensureVisible(year2025Chip);
        await tester.tap(year2025Chip);
        await tester.pumpAndSettle();

        expect(p3Runtime.historyCalls, hasLength(2));
        expect(p3Runtime.historyCalls.last.year, '2025');
        expect(p3Runtime.historyCalls.last.startDate, '2025-01-01');
        expect(p3Runtime.historyCalls.last.endDate, '2025-12-31');
        expect(find.text('乒乓球历史预约'), findsOneWidget);
        expect(find.text('羽毛球场地预约'), findsNothing);

        // Refresh history.
        await tester.tap(find.byKey(const ValueKey('sports-history-refresh')));
        await tester.pumpAndSettle();
        expect(p3Runtime.historyCalls, hasLength(3));

        // Switch back to Tab 0 for paid venue booking via authenticated WebView.
        await tester.tap(find.text('场馆余量'));
        await tester.pumpAndSettle();

        // Paid venue booking still goes through authenticated WebView.
        final bookBtn = find.widgetWithText(ThudoButton, '预约');
        await tester.scrollUntilVisible(
          bookBtn,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(bookBtn);
        await tester.pumpAndSettle();

        expect(openedWebViewUrl, CampusWebViewRegistry.sportsVenueBookingUrl);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Wave 2 historical semester switchers', () {
    testWidgets(
      'SemesterSchedulePage switches semester via centered AlertDialog and triggers refresh',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final gateway = _FakeSemesterScheduleGateway(_sampleSchedule());
        final switched = <String>[];

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: ServicePageHost(
              child: SemesterSchedulePage(
                gateway: gateway,
                onSemesterChanged: switched.add,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(gateway.calls, 1);
        final switcher = find.byKey(
          const ValueKey('schedule-semester-switcher'),
        );
        expect(switcher, findsOneWidget);

        await tester.tap(switcher);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('自动当前学期'), findsOneWidget);

        final option = find.byKey(
          const ValueKey('schedule-semester-option-2025-2026-2'),
        );
        expect(option, findsOneWidget);
        await tester.tap(option);
        await tester.pumpAndSettle();

        expect(switched, ['2025-2026-2']);
        expect(gateway.calls, 2);
        expect(find.text('2025–2026 春季学期'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RegistrarGradesActionDialog switches semester via AlertDialog, filters grades, and refreshes',
      (tester) async {
        final gateway = _FakeRegistrarGateway(
          grades: const academic_api.CampusGradeReportDto(
            stage: 'undergraduate',
            courses: [
              academic_api.CampusGradeDto(
                courseName: '操作系统',
                credit: 4,
                grade: 'A',
                gradePoint: 4.0,
                semester: '2026-2027-1',
              ),
              academic_api.CampusGradeDto(
                courseName: '计算机网络',
                credit: 3,
                grade: 'A-',
                gradePoint: 3.7,
                semester: '2025-2026-2',
              ),
            ],
          ),
        );
        final repository = RegistrarReadRepository(gateway: gateway);
        final switched = <String>[];

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Scaffold(
              body: RegistrarGradesActionDialog(
                repository: repository,
                onSemesterChanged: switched.add,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(gateway.gradeCalls, 1);
        expect(find.text('操作系统'), findsOneWidget);
        expect(find.text('计算机网络'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('registrar-grades-semester-switcher')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('registrar-grades-semester-dialog')),
          findsOneWidget,
        );
        expect(find.text('自动当前学期'), findsOneWidget);

        await tester.tap(
          find.byKey(
            const ValueKey('registrar-grades-semester-option-2025-2026-2'),
          ),
        );
        await tester.pumpAndSettle();

        expect(switched, ['2025-2026-2']);
        expect(gateway.gradeCalls, 2);
        expect(find.text('计算机网络'), findsOneWidget);
        expect(find.text('操作系统'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RegistrarExamsActionDialog switches semester via AlertDialog and triggers refresh',
      (tester) async {
        final gateway = _FakeRegistrarGateway(
          exams: const runtime_api.CampusExamReportDto(
            stage: 'undergraduate',
            examCount: 1,
            exams: [
              runtime_api.CampusExamDto(
                courseCode: 'CS301',
                courseSequence: '01',
                courseName: '人工智能导论',
                examMonth: 1,
                examDay: 12,
                examWeekday: '周一',
                examSession: '上午',
                scheduleRaw: '01.12 08:30-10:30',
                location: '六教 6C201',
              ),
            ],
          ),
        );
        final repository = RegistrarReadRepository(gateway: gateway);
        final switched = <String>[];

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Scaffold(
              body: RegistrarExamsActionDialog(
                repository: repository,
                onSemesterChanged: switched.add,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(gateway.examCalls, 1);
        expect(find.text('人工智能导论'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('registrar-exams-semester-switcher')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('registrar-exams-semester-dialog')),
          findsOneWidget,
        );
        expect(find.text('自动当前学期'), findsOneWidget);

        await tester.tap(
          find.byKey(
            const ValueKey('registrar-exams-semester-option-2025-2026-1'),
          ),
        );
        await tester.pumpAndSettle();

        expect(switched, ['2025-2026-1']);
        expect(gateway.examCalls, 2);
        expect(find.text('2025-2026 秋季'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
