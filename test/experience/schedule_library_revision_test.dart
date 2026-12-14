import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/schedule/semester_schedule_page.dart';
import 'package:thudo/features/services/library_seat_browser.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/src/rust/api/campus.dart';
import 'package:thudo/src/rust/library_read.dart';

const event = CampusScheduleDto(
  id: 'fixture-event',
  title: '数据库原理',
  kind: 'course',
  startsAt: '2026-09-14T08:00:00+08:00',
  endsAt: '2026-09-14T09:35:00+08:00',
  allDay: false,
  location: '一教 101',
);
const course = LearnCourse(
  courseId: 'learn-verified-id',
  title: '数据库原理',
  instructor: '测试教师',
  semester: '2026-2027-1',
);
final workspace = ScheduleWorkspace(
  schedule: CampusSemesterScheduleDto(
    semester: '2026-2027-1',
    stage: 'graduate',
    firstDay: '2026-09-14',
    lastDay: '2026-10-11',
    weekCount: 4,
    currentWeek: 1,
    generatedAt: '2026-09-14T08:00:00+08:00',
    source: 'cache',
    status: 'ready',
    events: [event],
  ),
  courses: [course],
  links: [
    const ScheduleCourseLink(
      eventId: 'fixture-event',
      courseId: 'learn-verified-id',
      method: 'auto_title',
      candidateIds: ['learn-verified-id'],
      locallyEdited: false,
      seriesCount: 2,
    ),
  ],
  removedEvents: [],
  conflictIds: [],
);

class _Gateway
    implements SemesterScheduleRuntimeGateway, ScheduleEditingRuntimeGateway {
  ScheduleEdit? saved;
  String? linked;
  int loads = 0;
  @override
  Future<CampusSemesterSchedule> loadSemesterSchedule() async =>
      workspace.schedule;
  @override
  Future<ScheduleWorkspace> loadScheduleWorkspace() async {
    loads++;
    return workspace;
  }

  @override
  Future<ScheduleWorkspace> saveScheduleEvent(ScheduleEdit input) async {
    saved = input;
    return workspace;
  }

  @override
  Future<ScheduleWorkspace> linkScheduleCourse({
    required String eventId,
    String? courseId,
    required bool automatic,
  }) async {
    linked = courseId;
    return workspace;
  }

  @override
  Future<ScheduleWorkspace> changeScheduleEvent({
    required String eventId,
    required String scope,
    required String action,
  }) async => workspace;
}

Future<void> mount(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 780),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: ServicePageHost(child: child)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'revision schedule opens verified course association and can change it',
    (tester) async {
      final gateway = _Gateway();
      await mount(tester, SemesterSchedulePage(gateway: gateway));
      await tester.tap(find.text('数据库原理').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('自动匹配'), findsOneWidget);
      await tester.tap(find.text('更换'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '测试教师');
      await tester.pumpAndSettle();
      await tester.tap(find.text('数据库原理').last);
      await tester.pumpAndSettle();
      expect(gateway.linked, 'learn-verified-id');
      expect(gateway.loads, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('revision schedule adds a recurring class from a narrow screen', (
    tester,
  ) async {
    final gateway = _Gateway();
    await mount(tester, SemesterSchedulePage(gateway: gateway));
    await tester.tap(find.byTooltip('添加课程安排'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.widgetWithText(ThudoTextField, '课程名称'), matching: find.byType(TextField)), '本地研讨');
    await tester.ensureVisible(find.text('按周重复'));
    await tester.tap(find.text('按周重复'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('单周'));
    await tester.tap(find.text('单周'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存到我的课表'));
    await tester.pumpAndSettle();
    expect(gateway.saved?.title, '本地研讨');
    expect(gateway.saved?.repeatWeeks, [1, 3]);
    expect(gateway.saved?.startsAt, endsWith('+08:00'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'revision schedule manager searches arrangements and retains seven day board',
    (tester) async {
      final gateway = _Gateway();
      await mount(
        tester,
        SemesterSchedulePage(gateway: gateway),
        size: const Size(430, 780),
      );
      expect(find.text('周日'), findsOneWidget);
      await tester.tap(find.byTooltip('课程与安排'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '不存在');
      await tester.pumpAndSettle();
      expect(find.text('没有符合条件的安排'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '一教');
      await tester.pumpAndSettle();
      expect(find.text('数据库原理'), findsWidgets);
      expect(find.textContaining('已关联学堂'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'revision library one scroll reaches last seat in a short window with open filters',
    (tester) async {
      final seats = List.generate(
        120,
        (i) => LibrarySeatDto(
          id: BigInt.from(i + 10000),
          name: '座位 ${i + 1}',
          status: 1,
          areaType: 9,
          isValid: i.isEven,
        ),
      );
      await mount(
        tester,
        LibrarySeatBrowser(
          summary: '北馆 · 二楼 · 08:00–22:00',
          filters: [
            for (final title in ['图书馆', '楼层', '日期', '座位分区', '时间段'])
              TextField(
                decoration: InputDecoration(labelText: title, isDense: true),
              ),
          ],
          availability: LibrarySeatAvailability(seats: seats),
          loading: false,
        ),
        size: const Size(620, 360),
      );
      expect(find.text('座位 1'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('library-filter-toggle')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('座位 120'),
        400,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('座位 120'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'revision library available filter and search work on mobile without raw ids',
    (tester) async {
      await mount(
        tester,
        LibrarySeatBrowser(
          summary: '北馆',
          filters: const [],
          loading: false,
          availability: LibrarySeatAvailability(
            seats: [
              LibrarySeatDto(
                id: BigInt.from(987654),
                name: 'A01',
                status: 1,
                areaType: 8,
                isValid: true,
              ),
              LibrarySeatDto(
                id: BigInt.from(987655),
                name: 'A02',
                status: 0,
                areaType: 8,
                isValid: false,
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('仅看可用'));
      await tester.pumpAndSettle();
      expect(find.text('A01'), findsOneWidget);
      expect(find.text('A02'), findsNothing);
      await tester.enterText(find.byType(TextField), 'A02');
      await tester.pumpAndSettle();
      expect(find.text('没有符合筛选条件的座位'), findsOneWidget);
      expect(find.textContaining('987654'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'revision network service cards load real glance and disabled cards show action',
    (tester) async {
      const network = ServiceItem(
        id: 'tunet',
        title: '校园网',
        category: ServiceCategory.connectivity,
        icon: ServiceIcon.wifi,
        status: ServiceStatus.available,
        availability: 'available',
        capabilities: ['read_network_status'],
      );
      expect(serviceSupportsGlance(network), isTrue);
      await mount(
        tester,
        ServiceCard(
          service: network,
          preview: ServiceGlancePreview(
            serviceId: 'tunet',
            enabled: true,
            autoRefresh: false,
            load: (_) async => const ServiceGlanceData(
              headline: '已连接校园网',
              detail: '本机网络在线',
              source: 'live',
              status: 'ready',
              generatedAt: '2026-10-04T08:00:00Z',
            ),
          ),
        ),
      );
      expect(find.text('已连接校园网'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceGlancePreview(
            serviceId: 'usereg',
            enabled: false,
            disabledMessage: '登录后查看',
            load: (_) => throw StateError('must not load'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('登录后查看'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
