import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/service_glance_service.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/thukit.dart' as sdk;

final _t0 = DateTime.utc(2026, 12, 17, 10, 0, 0);

sdk.ReadMetadata _meta({
  sdk.ReadSource source = sdk.ReadSource.live,
  DateTime? observedAt,
}) => sdk.ReadMetadata(
  source: source,
  freshness: sdk.CacheFreshness.fresh,
  observedAt: observedAt ?? _t0,
  coverage: sdk.ReadCoverage.complete,
);

class _FakeLearnCourseRef implements sdk.LearnCourseReference {
  const _FakeLearnCourseRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNewsArticleRef implements sdk.NewsArticleReference {
  const _FakeNewsArticleRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCampusCardClient implements sdk.CampusCardClient {
  int calls = 0;
  final List<sdk.ReadPolicy?> policies = <sdk.ReadPolicy?>[];
  sdk.ReadResult<sdk.CampusCardAccount>? cached;
  Future<sdk.ReadResult<sdk.CampusCardAccount>> Function()? handler;

  @override
  Future<sdk.ReadResult<sdk.CampusCardAccount>> account({
    sdk.ReadPolicy? policy,
  }) async {
    policies.add(policy);
    if (policy == sdk.ReadPolicy.cacheOnly) {
      final hit = cached;
      if (hit == null) throw StateError('cache_miss');
      return sdk.ReadResult(
        data: hit.data,
        metadata: _meta(
          source: sdk.ReadSource.clientCache,
          observedAt: hit.metadata.observedAt,
        ),
      );
    }
    if (policy == sdk.ReadPolicy.preferFreshCache && cached != null) {
      return sdk.ReadResult(
        data: cached!.data,
        metadata: _meta(
          source: sdk.ReadSource.clientCache,
          observedAt: cached!.metadata.observedAt,
        ),
      );
    }
    calls++;
    final res = await handler!();
    cached = res;
    return res;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeElectricityClient implements sdk.ElectricityClient {
  int calls = 0;
  Future<sdk.ReadResult<sdk.ElectricityRemainder>> Function()? handler;

  @override
  Future<sdk.ReadResult<sdk.ElectricityRemainder>> remainder({
    sdk.ReadPolicy? policy,
  }) async {
    if (policy == sdk.ReadPolicy.cacheOnly) {
      throw StateError('cache_miss');
    }
    calls++;
    return handler!();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLibraryClient implements sdk.LibraryClient {
  Future<sdk.ReadResult<sdk.LibraryDirectory>> Function()? handler;

  @override
  Future<sdk.ReadResult<sdk.LibraryDirectory>> directory({
    sdk.ReadPolicy? policy,
  }) async => handler!();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClassroomsClient implements sdk.ClassroomsClient {
  Future<sdk.ReadResult<sdk.ClassroomBuildings>> Function()? handler;

  @override
  Future<sdk.ReadResult<sdk.ClassroomBuildings>> buildings({
    sdk.ReadPolicy? policy,
  }) async => handler!();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNewsClient implements sdk.NewsClient {
  sdk.ReadPolicy? lastPolicy;
  int? lastPage;
  Future<sdk.ReadResult<sdk.NewsPage>> Function()? handler;

  @override
  Future<sdk.ReadResult<sdk.NewsPage>> articles({
    int page = 1,
    int pageSize = 20,
    sdk.NewsSourceReference? source,
    sdk.NewsChannelReference? channel,
    sdk.ReadPolicy? policy,
  }) async {
    if (policy == sdk.ReadPolicy.cacheOnly) {
      throw StateError('cache_miss');
    }
    lastPage = page;
    lastPolicy = policy;
    return handler!();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRegistrarClient implements sdk.RegistrarClient {
  Future<sdk.ReadResult<sdk.GradeReport>> Function()? handler;

  @override
  Future<sdk.ReadResult<sdk.GradeReport>> grades({
    sdk.GradeSource? source,
    sdk.ReadPolicy? policy,
  }) async => handler!();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLearnClient implements sdk.LearnClient {
  Future<sdk.ReadResult<sdk.LearnCourseCatalog>> Function()? handler;

  @override
  Future<sdk.ReadResult<sdk.LearnCourseCatalog>> courses({
    sdk.ReadPolicy? policy,
  }) async => handler!();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeServiceHallClient implements sdk.ServiceHallClient {
  sdk.ServiceHallReadPolicy? lastPolicy;
  Future<sdk.ReadResult<sdk.ServiceHallPending>> Function()? handler;

  @override
  Future<sdk.ReadResult<sdk.ServiceHallPending>> pending({
    sdk.ServiceHallReadPolicy policy = sdk.ServiceHallReadPolicy.preferFreshCache,
  }) async {
    if (policy == sdk.ServiceHallReadPolicy.cacheOnly) {
      throw StateError('cache_miss');
    }
    lastPolicy = policy;
    return handler!();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNetworkClient implements sdk.NetworkClient {
  Future<sdk.PortalObservation> Function()? handler;

  @override
  Future<sdk.PortalObservation> observePortalStatus() async => handler!();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSelfServiceClient implements sdk.SelfServiceClient {
  Future<sdk.ReadResult<sdk.SelfServiceUsage>> Function()? handler;

  @override
  Future<sdk.ReadResult<sdk.SelfServiceUsage>> usage({
    sdk.ReadPolicy? policy,
  }) async => handler!();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCloudClient implements sdk.CloudClient {
  Future<List<Map<String, dynamic>>> Function()? handler;

  @override
  Future<List<Map<String, dynamic>>> repos() async => handler!();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements sdk.ThuKitClient {
  @override
  final _FakeCampusCardClient campusCard = _FakeCampusCardClient();
  @override
  final _FakeElectricityClient electricity = _FakeElectricityClient();
  @override
  final _FakeLibraryClient library = _FakeLibraryClient();
  @override
  final _FakeClassroomsClient classrooms = _FakeClassroomsClient();
  @override
  final _FakeNewsClient news = _FakeNewsClient();
  @override
  final _FakeRegistrarClient registrar = _FakeRegistrarClient();
  @override
  final _FakeLearnClient learn = _FakeLearnClient();
  @override
  final _FakeServiceHallClient serviceHall = _FakeServiceHallClient();
  @override
  final _FakeNetworkClient network = _FakeNetworkClient();
  @override
  final _FakeSelfServiceClient selfService = _FakeSelfServiceClient();
  @override
  final _FakeCloudClient cloud = _FakeCloudClient();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

sdk.CampusCardAccount _cardAccount({
  required int balanceCents,
  String cardStatus = '正常',
}) => sdk.CampusCardAccount(
  displayName: '张三',
  departmentName: '计算机系',
  departmentId: BigInt.from(1),
  effectiveAt: '2024-09-01',
  validUntil: '2028-07-01',
  balanceCents: BigInt.from(balanceCents),
  cardStatus: cardStatus,
  lastTransactionAt: '2026-12-17',
  dailyLimitCents: BigInt.from(10000),
  oneTimeLimitCents: BigInt.from(5000),
);

void main() {
  setUp(() {
    ServiceDataSyncBus.instance.reset();
  });

  group('ServiceGlanceService glance aggregation', () {
    test('campus_card formats balance, status, and warning threshold', () async {
      final client = _FakeThuKitClient();
      client.campusCard.handler = () async => sdk.ReadResult(
        data: _cardAccount(balanceCents: 2550, cardStatus: ' 正常 '),
        metadata: _meta(source: sdk.ReadSource.live),
      );
      final service = ServiceGlanceService(client);

      final low = await service.loadServiceGlance('campus_card');
      expect(low.headline, '¥25.50');
      expect(low.detail, '卡状态：正常');
      expect(low.source, 'live');
      expect(low.status, 'ok');
      expect(low.generatedAt, _t0.toIso8601String());
      final spec = low.visualSpec as GlanceThresholdBarSpec;
      expect(spec.value, closeTo(25.5, 0.001));
      expect(spec.isWarning, isTrue);

      client.campusCard.handler = () async => sdk.ReadResult(
        data: _cardAccount(balanceCents: 12000, cardStatus: '   '),
        metadata: _meta(source: sdk.ReadSource.clientCache),
      );
      final high = await service.refreshServiceGlance('campus_card');
      expect(high.headline, '¥120.00');
      expect(high.detail, '校园卡余额');
      expect(high.source, 'cache');
      expect((high.visualSpec as GlanceThresholdBarSpec).isWarning, isFalse);
    });

    test('electricity formats remainder, updateTime, and warning threshold', () async {
      final client = _FakeThuKitClient();
      client.electricity.handler = () async => sdk.ReadResult(
        data: const sdk.ElectricityRemainder(value: 15.2, updateTime: '12:30'),
        metadata: _meta(),
      );
      final service = ServiceGlanceService(client);

      final low = await service.loadServiceGlance('electricity');
      expect(low.headline, '15.20');
      expect(low.detail, '更新于 12:30');
      expect((low.visualSpec as GlanceThresholdBarSpec).isWarning, isTrue);

      client.electricity.handler = () async => sdk.ReadResult(
        data: const sdk.ElectricityRemainder(value: 88.0, updateTime: ''),
        metadata: _meta(),
      );
      final ok = await service.refreshServiceGlance('electricity');
      expect(ok.headline, '88.00');
      expect(ok.detail, '宿舍剩余电量');
      expect((ok.visualSpec as GlanceThresholdBarSpec).isWarning, isFalse);
    });

    test('library aggregates seats across venues and handles zero-seat fallback', () async {
      final client = _FakeThuKitClient();
      client.library.handler = () async => sdk.ReadResult(
        data: sdk.LibraryDirectory(
          libraries: [
            sdk.LibraryPlace(
              name: '北馆',
              totalSeats: BigInt.from(200),
              availableSeats: BigInt.from(50),
            ),
            sdk.LibraryPlace(
              name: '西馆',
              totalSeats: BigInt.from(100),
              availableSeats: BigInt.from(25),
            ),
            const sdk.LibraryPlace(name: '文图'),
            const sdk.LibraryPlace(name: '法图'),
          ],
        ),
        metadata: _meta(),
      );
      final service = ServiceGlanceService(client);

      final withSeats = await service.loadServiceGlance('library');
      expect(withSeats.headline, '余座 75 / 300');
      expect(withSeats.detail, '北馆 · 西馆 · 文图');
      final donut = withSeats.visualSpec as GlanceDonutSpec;
      expect(donut.ratio, closeTo(0.75, 0.001));
      expect(donut.centerLabel, '75');

      client.library.handler = () async => sdk.ReadResult(
        data: sdk.LibraryDirectory(libraries: const []),
        metadata: _meta(),
      );
      final empty = await service.refreshServiceGlance('library');
      expect(empty.headline, '0 个场馆');
      expect(empty.detail, '暂无场馆数据');
      expect(empty.visualSpec, isNull);
    });

    test('classroom builds chips for up to 3 buildings and detail for up to 4', () async {
      final client = _FakeThuKitClient();
      client.classrooms.handler = () async => sdk.ReadResult(
        data: sdk.ClassroomBuildings(
          items: const [
            sdk.ClassroomBuilding(name: '一教'),
            sdk.ClassroomBuilding(name: '二教'),
            sdk.ClassroomBuilding(name: '三教'),
            sdk.ClassroomBuilding(name: '四教'),
            sdk.ClassroomBuilding(name: '六教'),
          ],
        ),
        metadata: _meta(),
      );
      final service = ServiceGlanceService(client);

      final res = await service.loadServiceGlance('classroom');
      expect(res.headline, '5 栋教学楼');
      expect(res.detail, '一教 · 二教 · 三教 · 四教');
      expect((res.visualSpec as GlanceChipsSpec).chips, ['一教', '二教', '三教']);

      client.classrooms.handler = () async => sdk.ReadResult(
        data: sdk.ClassroomBuildings(items: const []),
        metadata: _meta(),
      );
      final empty = await service.refreshServiceGlance('classroom');
      expect(empty.headline, '0 栋教学楼');
      expect(empty.detail, '暂无教学楼列表');
      expect(empty.visualSpec, isNull);
    });

    test('info, registrar, learn, thos, tunet, usereg, extra_cloud, and default', () async {
      final client = _FakeThuKitClient();
      client.news.handler = () async => sdk.ReadResult(
        data: sdk.NewsPage(
          page: 1,
          articles: [
            const sdk.NewsArticle(
              reference: _FakeNewsArticleRef('a1'),
              title: '期末考试安排',
              publishedAt: '2026-12-17',
              source: '教务处',
              topped: true,
              channel: '教务',
              favorited: false,
            ),
          ],
        ),
        metadata: _meta(),
      );
      client.registrar.handler = () async => sdk.ReadResult(
        data: sdk.GradeReport(
          stage: sdk.AcademicStage.undergraduate,
          kind: null,
          courses: const [
            sdk.CourseGrade(
              courseName: '微积分',
              credit: 4.0,
              grade: 'A',
              gradePoint: 4.0,
              oldGradePoint: 4.0,
              semester: '2026-秋',
            ),
            sdk.CourseGrade(
              courseName: '线代',
              credit: 3.5,
              grade: 'A-',
              gradePoint: 3.7,
              oldGradePoint: 3.7,
              semester: '2026-秋',
            ),
          ],
        ),
        metadata: _meta(),
      );
      client.learn.handler = () async => sdk.ReadResult(
        data: sdk.LearnCourseCatalog(
          semester: '2026-秋',
          courses: const [
            sdk.LearnCourse(reference: _FakeLearnCourseRef('c1'), title: '操作系统'),
            sdk.LearnCourse(reference: _FakeLearnCourseRef('c2'), title: '编译原理'),
            sdk.LearnCourse(reference: _FakeLearnCourseRef('c3'), title: '数据库'),
          ],
        ),
        metadata: _meta(),
      );
      client.serviceHall.handler = () async => sdk.ReadResult(
        data: sdk.ServiceHallPending(
          tasks: const [
            sdk.ServiceHallTask(
              title: '出国审批',
              status: '办理中',
              step: '院系审核',
              applicationTime: '2026-12-16',
            ),
          ],
          reportedPendingCount: 3,
          coverage: sdk.ReadCoverage.complete,
        ),
        metadata: _meta(),
      );
      client.network.handler = () async => sdk.PortalObservation(
        registration: sdk.PortalAddressRegistration.registered,
        observedAt: _t0,
      );
      client.selfService.handler = () async => sdk.ReadResult(
        data: const sdk.SelfServiceUsage(
          productName: '校园网免费',
          usedBytes: '12.50G',
          usedSeconds: '3600',
          accountBalance: '0.00',
          settlementDate: '2026-12-31',
        ),
        metadata: _meta(),
      );
      client.cloud.handler = () async => [
        {'name': '论文资料'},
        {'name': '课程PPT'},
        {'name': '第三库'},
      ];

      final service = ServiceGlanceService(client);

      final info = await service.loadServiceGlance('info');
      expect(client.news.lastPage, 1);
      expect(client.news.lastPolicy, sdk.ReadPolicy.preferFreshCache);
      expect(info.headline, '期末考试安排');
      expect(info.detail, '教务处 · 1 条通知');

      final reg = await service.loadServiceGlance('registrar');
      expect(reg.headline, '2 门课程成绩');
      expect(reg.detail, '累计学分 7.5');

      final learn = await service.loadServiceGlance('learn');
      expect(learn.headline, '3 门本学期课程');
      expect(learn.detail, '操作系统 · 编译原理');

      final thos = await service.loadServiceGlance('thos');
      expect(client.serviceHall.lastPolicy, sdk.ServiceHallReadPolicy.preferFreshCache);
      expect(thos.headline, '3 项待办');
      expect(thos.detail, '出国审批');

      final tunet = await service.loadServiceGlance('tunet');
      expect(tunet.headline, '校园网已连接');
      expect((tunet.visualSpec as GlancePulseSpec).online, isTrue);

      final usereg = await service.loadServiceGlance('usereg');
      expect(usereg.status, 'ok');
      expect(usereg.headline, contains('12.5'));

      final cloud = await service.loadServiceGlance('extra_cloud');
      expect(cloud.headline, '3 个资料库');
      expect(cloud.detail, '论文资料 · 课程PPT');

      // Regression test: repos without names should not produce empty detail.
      client.cloud.handler = () async => [{'id': 'r1'}, {'name': '  '}];
      final unnamedCloud = await service.refreshServiceGlance('extra_cloud');
      expect(unnamedCloud.headline, '2 个资料库');
      expect(unnamedCloud.detail, '云盘资料库');

      final fallback = await service.loadServiceGlance('unknown_service');
      expect(fallback.headline, '已就绪');
      expect(fallback.detail, '点击查看服务详情');
    });
  });

  group('ServiceGlanceService caching, sync bus, and error isolation', () {
    test('peek, load cache hit, refresh cache update, clearCache, and sync bus', () async {
      final client = _FakeThuKitClient();
      var balance = 5000;
      var source = sdk.ReadSource.live;
      client.campusCard.handler = () async => sdk.ReadResult(
        data: _cardAccount(balanceCents: balance),
        metadata: _meta(source: source),
      );
      final service = ServiceGlanceService(client);

      expect(await service.peekServiceGlance('campus_card'), isNull);

      final first = await service.loadServiceGlance('campus_card');
      expect(first.headline, '¥50.00');
      expect(client.campusCard.calls, 1);
      expect(ServiceDataSyncBus.instance.revisionOf('campus_card'), 1);
      expect((await service.peekServiceGlance('campus_card'))?.headline, '¥50.00');

      // Second load hits session cache without calling SDK.
      balance = 9900;
      final cached = await service.loadServiceGlance('campus_card');
      expect(cached.headline, '¥50.00');
      expect(client.campusCard.calls, 1);

      // Refresh with cache source updates cache without notifying sync bus.
      source = sdk.ReadSource.clientCache;
      final refreshedCache = await service.refreshServiceGlance('campus_card');
      expect(refreshedCache.headline, '¥99.00');
      expect(refreshedCache.source, 'cache');
      expect(client.campusCard.calls, 2);
      expect(ServiceDataSyncBus.instance.revisionOf('campus_card'), 1);

      // Dart ServiceGlanceService is stateless; clearing Rust cache forces a live fetch.
      service.clearCache();
      client.campusCard.cached = null;
      expect(await service.peekServiceGlance('campus_card'), isNull);
      source = sdk.ReadSource.live;
      await service.loadServiceGlance('campus_card');
      expect(client.campusCard.calls, 3);
      expect(ServiceDataSyncBus.instance.revisionOf('campus_card'), 2);
    });

    test('errors in one service do not corrupt other cached services or prior cache', () async {
      final client = _FakeThuKitClient();
      client.campusCard.handler = () async => sdk.ReadResult(
        data: _cardAccount(balanceCents: 6000),
        metadata: _meta(),
      );
      client.electricity.handler = () async =>
          throw StateError('electricity backend down');

      final service = ServiceGlanceService(client);
      await service.loadServiceGlance('campus_card');
      expect(ServiceDataSyncBus.instance.revisionOf('campus_card'), 1);

      // Failing service throws without affecting campus_card cache or bus.
      await expectLater(
        service.loadServiceGlance('electricity'),
        throwsA(isA<StateError>()),
      );
      expect(await service.peekServiceGlance('electricity'), isNull);
      expect(ServiceDataSyncBus.instance.revisionOf('electricity'), 0);
      expect((await service.peekServiceGlance('campus_card'))?.headline, '¥60.00');

      // Refresh failure on campus_card preserves prior cached value.
      client.campusCard.handler = () async => throw StateError('timeout');
      await expectLater(
        service.refreshServiceGlance('campus_card'),
        throwsA(isA<StateError>()),
      );
      expect((await service.peekServiceGlance('campus_card'))?.headline, '¥60.00');
      expect(ServiceDataSyncBus.instance.revisionOf('campus_card'), 1);
    });

    test('thuKitServiceGlanceProvider wires ServiceGlanceService from client provider', () async {
      final client = _FakeThuKitClient();
      client.electricity.handler = () async => sdk.ReadResult(
        data: const sdk.ElectricityRemainder(value: 42.5, updateTime: '09:00'),
        metadata: _meta(),
      );
      final container = ProviderContainer(
        overrides: [
          thuKitClientProvider.overrideWith((ref) async => client),
        ],
      );
      addTearDown(container.dispose);

      final service = await container.read(thuKitServiceGlanceProvider.future);
      final glance = await service.loadServiceGlance('electricity');
      expect(glance.headline, '42.50');
    });
  });
}
