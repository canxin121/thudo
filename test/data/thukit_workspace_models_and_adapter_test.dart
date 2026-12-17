import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_workspace_adapter.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/thukit.dart' as sdk;

final _t0 = DateTime.utc(2026, 12, 17, 12, 0, 0);

sdk.ReadMetadata _meta([sdk.ReadSource source = sdk.ReadSource.live]) =>
    sdk.ReadMetadata(
      source: source,
      freshness: sdk.CacheFreshness.fresh,
      observedAt: _t0,
      coverage: sdk.ReadCoverage.complete,
    );

// --- Fake opaque SDK references ---

class _FakeLearnCourseRef implements sdk.LearnCourseReference {
  const _FakeLearnCourseRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBuildingRef implements sdk.ClassroomBuildingReference {
  const _FakeBuildingRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLibraryRef implements sdk.LibraryReference {
  const _FakeLibraryRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFloorRef implements sdk.LibraryFloorReference {
  const _FakeFloorRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSectionRef implements sdk.LibrarySectionReference {
  const _FakeSectionRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWindowRef implements sdk.LibraryTimeWindowReference {
  const _FakeWindowRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAvailabilityRef implements sdk.LibraryAvailabilityReference {
  const _FakeAvailabilityRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSeatRef implements sdk.LibrarySeatReference {
  const _FakeSeatRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeReservationRef implements sdk.LibraryReservationReference {
  const _FakeReservationRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNewsSourceRef implements sdk.NewsSourceReference {
  const _FakeNewsSourceRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNewsChannelRef implements sdk.NewsChannelReference {
  const _FakeNewsChannelRef(this.id);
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

class _FakeNewsSubRef implements sdk.NewsSubscriptionReference {
  const _FakeNewsSubRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePreparedProfile implements sdk.PreparedNetworkProfile {
  const _FakePreparedProfile(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDeviceRef implements sdk.SelfServiceDeviceReference {
  const _FakeDeviceRef(this.id);
  final String id;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// --- Fake SDK sub-clients ---

class _FakeIdentityAuthClient implements sdk.IdentityAuthClient {
  _FakeIdentityAuthClient(this._owner);
  final _FakeAuthClient _owner;
  sdk.SecondFactorMethod? lastSentMethod;
  sdk.SecondFactorMethod? lastCompletedMethod;
  String? lastCompletedCode;
  int revalidateCalls = 0;
  final List<String> establishedServices = <String>[];
  int cancelServiceSecondFactorCalls = 0;
  sdk.IdentityLoginResult? pendingInteraction;

  @override
  Future<sdk.AuthStatus> sendServiceSecondFactorCode(
    sdk.SecondFactorMethod method,
  ) async {
    lastSentMethod = method;
    return _owner.currentStatus;
  }

  @override
  Future<sdk.AuthStatus> completeServiceSecondFactor({
    sdk.SecondFactorMethod? method,
    required String verificationCode,
  }) async {
    lastCompletedMethod = method;
    lastCompletedCode = verificationCode;
    return _owner.currentStatus;
  }

  @override
  Future<sdk.IdentityLoginResult?> interaction() async => pendingInteraction;

  @override
  Future<sdk.AuthStatus> revalidateRestoredSession() async {
    revalidateCalls++;
    return _owner.currentStatus;
  }

  @override
  Future<sdk.AuthStatus> establishServiceSession(String service) async {
    establishedServices.add(service);
    return _owner.currentStatus;
  }

  @override
  Future<bool> cancelServiceSecondFactor() async {
    cancelServiceSecondFactorCalls++;
    final had = pendingInteraction != null;
    pendingInteraction = null;
    return had;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthClient implements sdk.AuthClient {
  _FakeAuthClient() {
    identity = _FakeIdentityAuthClient(this);
  }

  sdk.AuthStatus currentStatus = const sdk.AuthStatus(
    identity: sdk.AccountStatus(
      sdk.AccountState.authenticated,
      username: 'alice',
    ),
    selfService: sdk.AccountStatus(
      sdk.AccountState.authenticated,
      username: 'alice-net',
    ),
  );

  @override
  late final _FakeIdentityAuthClient identity;

  @override
  Future<sdk.AuthStatus> status() async => currentStatus;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLearnClient implements sdk.LearnClient {
  int coursesCalls = 0;

  @override
  Future<sdk.ReadResult<sdk.LearnCourseCatalog>> courses({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    coursesCalls++;
    return sdk.ReadResult(
    data: sdk.LearnCourseCatalog(
      semester: '2026-秋',
      courses: const [
        sdk.LearnCourse(
          reference: _FakeLearnCourseRef('c0'),
          title: '数据结构',
          code: 'CS101',
          instructor: '王教授',
          semester: '2026-秋',
        ),
        sdk.LearnCourse(
          reference: _FakeLearnCourseRef('c1'),
          title: '算法导论',
        ),
      ],
    ),
    metadata: _meta(),
  );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeElectricityClient implements sdk.ElectricityClient {
  int remainderCalls = 0;
  int historyCalls = 0;

  @override
  Future<sdk.ReadResult<sdk.ElectricityRemainder>> remainder({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    remainderCalls++;
    return sdk.ReadResult(
    data: const sdk.ElectricityRemainder(value: 63.5, updateTime: '2026-12-17'),
    metadata: _meta(),
  );
  }

  @override
  Future<sdk.ReadResult<sdk.ElectricityPaymentHistory>> paymentHistory({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    historyCalls++;
    return sdk.ReadResult(
    data: sdk.ElectricityPaymentHistory(
      isEmpty: false,
      records: const [
        sdk.ElectricityPaymentRecord(
          occurredAt: '2026-12-01',
          amount: 100.0,
          status: '成功',
        ),
      ],
    ),
    metadata: _meta(sdk.ReadSource.clientCache),
  );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCampusCardClient implements sdk.CampusCardClient {
  sdk.CampusCardTransactionType? lastType;
  int accountCalls = 0;
  int transactionsCalls = 0;

  @override
  Future<sdk.ReadResult<sdk.CampusCardAccount>> account({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    accountCalls++;
    return sdk.ReadResult(
    data: sdk.CampusCardAccount(
      displayName: '张三',
      displayNameLatin: 'Zhang San',
      departmentName: '电子系',
      departmentId: BigInt.from(42),
      effectiveAt: '2024-09-01',
      validUntil: '2028-07-01',
      balanceCents: BigInt.from(12345),
      cardStatus: '正常',
      lastTransactionAt: '2026-12-17',
      dailyLimitCents: BigInt.from(20000),
      oneTimeLimitCents: BigInt.from(5000),
    ),
    metadata: _meta(),
  );
  }

  @override
  Future<sdk.ReadResult<sdk.CampusCardTransactions>> transactions({
    required String startDate,
    required String endDate,
    sdk.CampusCardTransactionType type = sdk.CampusCardTransactionType.any,
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    transactionsCalls++;
    lastType = type;
    return sdk.ReadResult(
      data: sdk.CampusCardTransactions(
        startDate: startDate,
        endDate: endDate,
        transactionType: type,
        items: [
          sdk.CampusCardTransaction(
            summary: '桃李园午餐',
            occurredAt: '2026-12-17 12:00',
            postBalanceCents: BigInt.from(11000),
            amountCents: BigInt.from(-1345),
            merchantAddress: '桃李园二层',
            merchantName: '桃李园',
            transactionName: '消费',
          ),
        ],
      ),
      metadata: _meta(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClassroomsClient implements sdk.ClassroomsClient {
  static const buildingRef = _FakeBuildingRef('b-6');
  int buildingsCalls = 0;

  @override
  Future<sdk.ReadResult<sdk.ClassroomBuildings>> buildings({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    buildingsCalls++;
    return sdk.ReadResult(
      data: sdk.ClassroomBuildings(
        items: const [
          sdk.ClassroomBuilding(
            name: '六教',
            reference: buildingRef,
            defaultWeek: 14,
          ),
          sdk.ClassroomBuilding(name: '一教'),
        ],
      ),
      metadata: _meta(),
    );
  }

  @override
  Future<sdk.ReadResult<sdk.ClassroomAvailability>> availability({
    required sdk.ClassroomBuildingReference building,
    int? week,
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.ClassroomAvailability(
      week: week ?? 1,
      validWeeks: const [13, 14, 15],
      weekDates: const ['2026-12-14', '2026-12-15'],
      rooms: [
        sdk.ClassroomRoom(
          name: '6A101',
          slots: const [
            sdk.ClassroomSlot(status: sdk.ClassroomSlotStatus.free),
            sdk.ClassroomSlot(status: sdk.ClassroomSlotStatus.occupied),
          ],
        ),
      ],
    ),
    metadata: _meta(),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLibraryClient implements sdk.LibraryClient {
  static const libRef = _FakeLibraryRef('lib-1');
  static const floorRef = _FakeFloorRef('floor-1');
  static const secRef = _FakeSectionRef('sec-1');
  static const winRef = _FakeWindowRef('win-1');
  static const availRef = _FakeAvailabilityRef('avail-1');
  static const seat1Ref = _FakeSeatRef('seat-1');
  static const seat2Ref = _FakeSeatRef('seat-2');
  static const resRef = _FakeReservationRef('res-1');

  sdk.LibraryDay? lastSectionDay;
  Object? socketsError;
  int directoryCalls = 0;
  int reserveCalls = 0;
  int cancelCalls = 0;

  @override
  Future<sdk.ReadResult<sdk.LibraryDirectory>> directory({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    directoryCalls++;
    return sdk.ReadResult(
    data: sdk.LibraryDirectory(
      libraries: [
        sdk.LibraryPlace(
          name: '北馆',
          englishName: 'North Library',
          reference: libRef,
          isValid: true,
          totalSeats: BigInt.from(100),
          availableSeats: BigInt.from(40),
        ),
      ],
    ),
    metadata: _meta(),
  );
  }

  @override
  Future<sdk.ReadResult<sdk.LibraryFloors>> floors(
    sdk.LibraryReference library, {
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.LibraryFloors(
      items: [
        sdk.LibraryFloor(
          name: '三层',
          reference: floorRef,
          isValid: true,
          totalSeats: BigInt.from(50),
          availableSeats: BigInt.from(20),
        ),
      ],
    ),
    metadata: _meta(),
  );

  @override
  Future<sdk.ReadResult<sdk.LibrarySections>> sections({
    required sdk.LibraryFloorReference floor,
    required sdk.LibraryDay day,
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    lastSectionDay = day;
    return sdk.ReadResult(
      data: sdk.LibrarySections(
        campusDate: '2026-12-17',
        items: [
          sdk.LibrarySection(
            name: '东阅览区',
            reference: secRef,
            isValid: true,
            totalSeats: BigInt.from(30),
            availableSeats: BigInt.from(10),
          ),
        ],
      ),
      metadata: _meta(),
    );
  }

  @override
  Future<sdk.ReadResult<sdk.LibraryTimeWindows>> timeWindows(
    sdk.LibrarySectionReference section, {
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.LibraryTimeWindows(
      campusDate: '2026-12-17',
      items: const [
        sdk.LibraryTimeWindow(
          reference: winRef,
          startsAt: '08:00',
          endsAt: '22:00',
        ),
      ],
    ),
    metadata: _meta(),
  );

  @override
  Future<sdk.ReadResult<sdk.LibraryAvailability>> seats(
    sdk.LibraryTimeWindowReference window, {
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.LibraryAvailability(
      reference: availRef,
      campusDate: '2026-12-17',
      seats: const [
        sdk.LibrarySeat(reference: seat1Ref, name: 'A01', isAvailable: true),
        sdk.LibrarySeat(reference: seat2Ref, name: 'A02', isAvailable: false),
      ],
    ),
    metadata: _meta(),
  );

  @override
  Future<sdk.ReadResult<sdk.LibrarySockets>> sockets(
    sdk.LibraryAvailabilityReference availability, {
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    if (socketsError != null) throw socketsError!;
    return sdk.ReadResult(
      data: sdk.LibrarySockets(
        statuses: const [
          sdk.LibrarySocketStatus(
            seat: seat1Ref,
            state: sdk.LibrarySocketState.available,
          ),
          sdk.LibrarySocketStatus(
            seat: seat2Ref,
            state: sdk.LibrarySocketState.unavailable,
          ),
        ],
      ),
      metadata: _meta(),
    );
  }

  @override
  Future<sdk.ReadResult<sdk.LibraryReservations>> reservations({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.LibraryReservations(
      reservations: const [
        sdk.LibraryReservation(
          reference: resRef,
          position: '北馆三层 A01',
          time: '08:00-22:00',
          status: '已预约',
        ),
      ],
    ),
    metadata: _meta(),
  );

  @override
  Future<void> reserve(
    sdk.LibraryTimeWindowReference window,
    sdk.LibrarySeat seat,
  ) async {
    reserveCalls++;
  }

  @override
  Future<void> cancel(sdk.LibraryReservationReference reservation) async {
    cancelCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNewsClient implements sdk.NewsClient {
  static const srcRef = _FakeNewsSourceRef('src-jwc');
  static const chRef = _FakeNewsChannelRef('ch-jwc');
  static const artRef = _FakeNewsArticleRef('art-1');
  static const subRef = _FakeNewsSubRef('sub-1');

  sdk.ReadPolicy? lastArticlesPolicy;
  sdk.NewsSourceReference? lastArticlesSource;
  sdk.NewsChannelReference? lastArticlesChannel;
  sdk.NewsChannelReference? lastSearchChannel;
  int addFavCalls = 0;
  int removeFavCalls = 0;
  int addSubCalls = 0;
  int removeSubCalls = 0;

  @override
  Future<sdk.ReadResult<sdk.NewsCatalog>> catalog({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.NewsCatalog(
      sources: const [sdk.NewsSource(reference: srcRef, name: '教务处')],
      channels: const [sdk.NewsChannel(reference: chRef, title: '教务公告')],
      channelCoverage: sdk.NewsCatalogCoverage.complete,
    ),
    metadata: _meta(),
  );

  @override
  Future<sdk.ReadResult<sdk.NewsPage>> articles({
    int page = 1,
    int pageSize = 20,
    sdk.NewsSourceReference? source,
    sdk.NewsChannelReference? channel,
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    lastArticlesPolicy = policy;
    lastArticlesSource = source;
    lastArticlesChannel = channel;
    return sdk.ReadResult(
      data: sdk.NewsPage(
        page: page,
        articles: const [
          sdk.NewsArticle(
            reference: artRef,
            title: '选课通知',
            publishedAt: '2026-12-17',
            source: '教务处',
            topped: true,
            channel: '教务公告',
            favorited: false,
          ),
        ],
      ),
      metadata: _meta(),
    );
  }

  @override
  Future<sdk.ReadResult<sdk.NewsPage>> search({
    required String keyword,
    int page = 1,
    sdk.NewsChannelReference? channel,
    bool exactMatch = false,
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    lastSearchChannel = channel;
    return sdk.ReadResult(
      data: sdk.NewsPage(page: page, articles: const []),
      metadata: _meta(),
    );
  }

  @override
  Future<sdk.ReadResult<sdk.NewsArticleDetail>> article({
    required sdk.NewsArticleReference reference,
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.NewsArticleDetail(
      title: '选课通知',
      contentHtml: '<p>正文</p>',
      summary: '摘要',
      attachments: const [sdk.NewsAttachment(name: '指南.pdf')],
    ),
    metadata: _meta(),
  );

  @override
  Future<sdk.ReadResult<sdk.NewsFavorites>> favorites({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.NewsFavorites(
      articles: const [
        sdk.NewsArticle(
          reference: artRef,
          title: '收藏文章',
          publishedAt: '2026-12-16',
          source: '教务处',
          topped: false,
          channel: '教务公告',
          favorited: true,
        ),
      ],
    ),
    metadata: _meta(),
  );

  @override
  Future<sdk.ReadResult<sdk.NewsSubscriptions>> subscriptions({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.NewsSubscriptions(
      rules: [
        sdk.NewsSubscription(
          reference: subRef,
          title: '选课订阅',
          order: BigInt.from(1),
          sources: const ['教务处'],
          channels: const ['教务公告'],
          keyword: '选课',
        ),
      ],
    ),
    metadata: _meta(),
  );

  @override
  Future<sdk.ReadResult<sdk.NewsPage>> subscriptionArticles({
    required sdk.NewsSubscriptionReference reference,
    int page = 1,
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: sdk.NewsPage(page: page, articles: const []),
    metadata: _meta(),
  );

  @override
  Future<void> addFavorite(sdk.NewsArticleReference reference) async {
    addFavCalls++;
  }

  @override
  Future<void> removeFavorite(sdk.NewsArticleReference reference) async {
    removeFavCalls++;
  }

  @override
  Future<void> addSubscription({
    sdk.NewsChannelReference? channel,
    sdk.NewsSourceReference? source,
    String? keyword,
  }) async {
    addSubCalls++;
  }

  @override
  Future<void> removeSubscription(sdk.NewsSubscriptionReference reference) async {
    removeSubCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNetworkProfilesClient implements sdk.NetworkProfilesClient {
  List<sdk.NetworkProfile> stored = <sdk.NetworkProfile>[];
  int saveCalls = 0;

  @override
  Future<List<sdk.NetworkProfile>> list() async => stored;

  @override
  Future<sdk.NetworkProfile> save({
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  }) async {
    saveCalls++;
    final created = sdk.NetworkProfile(
      id: 'prof-new',
      label: label,
      method: method,
      hasSavedPassword: false,
    );
    stored = [...stored, created];
    return created;
  }

  @override
  Future<sdk.PreparedNetworkProfile> prepareFill(String id) async =>
      _FakePreparedProfile(id);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNetworkClient implements sdk.NetworkClient {
  @override
  final _FakeNetworkProfilesClient profiles = _FakeNetworkProfilesClient();
  sdk.PortalAddressRegistration registration =
      sdk.PortalAddressRegistration.registered;
  sdk.PortalConnectionState disconnectState =
      sdk.PortalConnectionState.disconnected;
  int connectCalls = 0;

  @override
  Future<sdk.PortalObservation> observePortalStatus() async =>
      sdk.PortalObservation(registration: registration, observedAt: _t0);

  @override
  Future<sdk.PortalConnectionResult> connectPortal({
    required sdk.PreparedNetworkProfile profile,
    String? password,
  }) async {
    connectCalls++;
    return sdk.PortalConnectionResult(
      state: sdk.PortalConnectionState.connected,
      observedAt: _t0,
    );
  }

  @override
  Future<sdk.PortalConnectionResult> disconnectPortal() async =>
      sdk.PortalConnectionResult(state: disconnectState, observedAt: _t0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSelfServiceClient implements sdk.SelfServiceClient {
  @override
  Future<sdk.ReadResult<sdk.SelfServiceAccount>> account({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: const sdk.SelfServiceAccount(
      contactEmail: 'alice@mails.tsinghua.edu.cn',
      contactPhone: '13800000000',
      contactLandline: '',
      realName: 'Alice',
      status: '正常',
      userGroup: '本科生',
      location: '紫荆',
      allowedDevices: 5,
    ),
    metadata: _meta(),
  );

  @override
  Future<sdk.ReadResult<sdk.SelfServiceUsage>> usage({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: const sdk.SelfServiceUsage(
      productName: '校园网免费',
      usedBytes: '20.5G',
      usedSeconds: '7200',
      accountBalance: '10.00',
      settlementDate: '2026-12-31',
    ),
    metadata: _meta(),
  );

  @override
  Future<sdk.ReadResult<List<sdk.SelfServiceDevice>>> onlineDevices({
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async => sdk.ReadResult(
    data: const [
      sdk.SelfServiceDevice(
        reference: _FakeDeviceRef('dev-0'),
        ipv4: '10.0.0.1',
        ipv6: '2402::1',
        loggedAt: '2026-12-17 08:00',
        authorization: 'allow',
        macSuffix: 'aa:bb',
      ),
    ],
    metadata: _meta(),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements sdk.ThuKitClient {
  @override
  final _FakeAuthClient auth = _FakeAuthClient();
  @override
  final _FakeLearnClient learn = _FakeLearnClient();
  @override
  final _FakeElectricityClient electricity = _FakeElectricityClient();
  @override
  final _FakeCampusCardClient campusCard = _FakeCampusCardClient();
  @override
  final _FakeClassroomsClient classrooms = _FakeClassroomsClient();
  @override
  final _FakeLibraryClient library = _FakeLibraryClient();
  @override
  final _FakeNewsClient news = _FakeNewsClient();
  @override
  final _FakeNetworkClient network = _FakeNetworkClient();
  @override
  final _FakeSelfServiceClient selfService = _FakeSelfServiceClient();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('thukit_workspace_models helpers & validators', () {
    test('learnCourseListFromLegacy handles populated, null-semester, and empty lists', () {
      final populated = learnCourseListFromLegacy(const [
        LearnCourse(courseId: 'c1', title: '微积分', semester: '2026-秋'),
      ]);
      expect(populated.semester, '2026-秋');
      expect(populated.source, 'live');
      expect(populated.status, 'ok');
      expect(populated.courses, hasLength(1));

      final nullSem = learnCourseListFromLegacy(const [
        LearnCourse(courseId: 'c2', title: '体育'),
      ]);
      expect(nullSem.semester, '');

      final empty = learnCourseListFromLegacy(const []);
      expect(empty.semester, '');
      expect(empty.courses, isEmpty);
    });

    test('identity pass-through validators return exact instances', () {
      const card = CampusCardAccountResult(
        account: CampusCardAccount(
          displayName: 'A',
          departmentName: 'D',
          departmentId: 1,
          effectiveAt: '',
          validUntil: '',
          balanceCents: 100,
          cardStatus: 'ok',
          lastTransactionAt: '',
          dailyLimitCents: 1000,
          oneTimeLimitCents: 500,
        ),
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(identical(validateCampusCardAccountResult(card), card), isTrue);

      const txns = CampusCardTransactionsResult(
        startDate: '2026-12-01',
        endDate: '2026-12-17',
        transactionType: 'any',
        transactions: [],
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(
        identical(
          validateCampusCardTransactionsResult(
            txns,
            startDate: '2026-12-01',
            endDate: '2026-12-17',
          ),
          txns,
        ),
        isTrue,
      );

      const buildings = ClassroomBuildingsResult(
        buildings: [],
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(
        identical(validateClassroomBuildingsResult(buildings), buildings),
        isTrue,
      );

      const elec = ElectricityRemainderResult(
        remainder: 10,
        updateTime: 't',
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(identical(validateElectricityRemainderResult(elec), elec), isTrue);

      const hist = ElectricityPaymentHistoryResult(
        records: [],
        empty: true,
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(
        identical(validateElectricityPaymentHistoryResult(hist), hist),
        isTrue,
      );

      const cat = InfoNewsCatalog(
        sources: [],
        channels: [],
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(identical(validateInfoNewsCatalog(cat), cat), isTrue);

      const favs = InfoNewsFavorites(
        items: [],
        empty: true,
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(identical(validateInfoNewsFavorites(favs), favs), isTrue);

      const page = InfoNewsPage(
        feed: 'articles',
        items: [],
        empty: true,
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(identical(validateInfoNewsPage(page), page), isTrue);

      const subs = InfoNewsSubscriptions(
        rules: [],
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(identical(validateInfoNewsSubscriptions(subs), subs), isTrue);

      const courses = LearnCourseList(
        semester: '2026-秋',
        stage: '',
        generatedAt: 't',
        source: 'live',
        status: 'ok',
        courses: [],
      );
      expect(identical(validateLearnCourseList(courses), courses), isTrue);

      const libTree = LibraryAreaTreeResult(
        areas: [],
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(identical(validateLibraryAreaTreeResult(libTree), libTree), isTrue);

      final segs = LibraryDaySegmentsResult(
        sectionId: BigInt.one,
        segments: const [],
        generatedAt: 't',
        source: 'live',
        status: 'ok',
      );
      expect(
        identical(validateLibraryDaySegmentsResult(segs, BigInt.one), segs),
        isTrue,
      );
    });
  });

  group('ThuKitWorkspaceAdapter auth, catalog, learn, electricity, card, classrooms', () {
    test('maps auth states, parses 2FA methods, revalidates, and builds serviceCatalog', () async {
      final client = _FakeThuKitClient();
      final adapter = ThuKitWorkspaceAdapter(client);

      final authed = await adapter.status();
      expect(authed.state, 'authenticated');
      expect(authed.username, 'alice');
      expect(authed.overviewAvailable, isTrue);

      final catalogReady = await adapter.serviceCatalog();
      final services = catalogReady['services'] as List<Map<String, Object?>>;
      expect(services, isNotEmpty);
      expect(services.every((s) => s['status'] == 'ready'), isTrue);
      final decodedReady = await ServiceCatalogRepository(
        loadBridgeCatalog: adapter.serviceCatalog,
      ).load();
      expect(decodedReady, isNotEmpty);

      client.auth.currentStatus = const sdk.AuthStatus(
        identity: sdk.AccountStatus(sdk.AccountState.needsInteraction),
        selfService: sdk.AccountStatus(sdk.AccountState.signedOut),
      );
      final needs2fa = await adapter.status();
      expect(needs2fa.state, 'requires_second_factor');
      expect(needs2fa.overviewAvailable, isFalse);

      final catalogLogin = await adapter.serviceCatalog();
      final loginServices =
          catalogLogin['services'] as List<Map<String, Object?>>;
      expect(loginServices.every((s) => s['status'] == 'requires_login'), isTrue);
      final decodedLogin = await ServiceCatalogRepository(
        loadBridgeCatalog: adapter.serviceCatalog,
      ).load();
      expect(decodedLogin, isNotEmpty);

      await adapter.sendSecondFactorCode(method: 'WeChat');
      expect(client.auth.identity.lastSentMethod, sdk.SecondFactorMethod.wechat);

      await adapter.completeSecondFactor(
        method: 'token',
        verificationCode: '123456',
      );
      expect(
        client.auth.identity.lastCompletedMethod,
        sdk.SecondFactorMethod.totp,
      );
      expect(client.auth.identity.lastCompletedCode, '123456');

      await expectLater(
        adapter.sendSecondFactorCode(method: 'unknown_method'),
        throwsA(
          isA<ThuKitFailure>()
              .having((f) => f.service, 'service', 'identity')
              .having((f) => f.code, 'code', 'unsupported'),
        ),
      );
      expect(client.auth.identity.lastSentMethod, sdk.SecondFactorMethod.wechat);

      await adapter.establishServiceSession(service: 'learn');
      expect(client.auth.identity.establishedServices, ['learn']);
      expect(client.auth.identity.revalidateCalls, 0);

      await adapter.establishServiceSession(service: 'custom_unknown');
      expect(client.auth.identity.revalidateCalls, 1);

      // Service-level 2FA while primary Identity stays authenticated projects
      // requires_second_factor + methods/maskedPhone through status(), and
      // cancelServiceSecondFactor() clears it cleanly.
      client.auth.currentStatus = const sdk.AuthStatus(
        identity: sdk.AccountStatus(
          sdk.AccountState.authenticated,
          username: 'alice',
        ),
        selfService: sdk.AccountStatus(sdk.AccountState.signedOut),
      );
      client.auth.identity.pendingInteraction = sdk.IdentityLoginResult(
        status: client.auth.currentStatus,
        requiresInteraction: true,
        methods: const [sdk.SecondFactorMethod.sms, sdk.SecondFactorMethod.wechat],
        maskedPhone: '138****9999',
      );
      final service2fa = await adapter.status();
      expect(service2fa.state, 'requires_second_factor');
      expect(service2fa.secondFactorMethods, ['sms', 'wechat']);
      expect(service2fa.maskedPhone, '138****9999');

      expect(await adapter.cancelServiceSecondFactor(), isTrue);
      expect(client.auth.identity.cancelServiceSecondFactorCalls, 1);
      final restored = await adapter.status();
      expect(restored.state, 'authenticated');
    });

    test('loads learn, electricity, campus card, and classrooms', () async {
      final client = _FakeThuKitClient();
      final adapter = ThuKitWorkspaceAdapter(client);

      final courses = await adapter.loadLearnCourses();
      expect(courses, hasLength(2));
      expect(courses[0].courseId, 'CS101');
      expect(courses[1].courseId, 'course-1');
      expect(courses[1].semester, '2026-秋');

      final elec = await adapter.loadElectricityRemainder();
      expect(elec.remainder, 63.5);
      final history = await adapter.loadElectricityPaymentHistory();
      expect(history.empty, isFalse);
      expect(history.records.single.sequence, BigInt.one);

      final card = await adapter.loadCampusCardAccount();
      expect(card.balanceCents, 12345);
      expect(card.departmentId, 42);

      final txns = await adapter.loadCampusCardTransactions(
        startDate: '2026-12-01',
        endDate: '2026-12-17',
        transactionType: 'consume',
      );
      expect(
        client.campusCard.lastType,
        sdk.CampusCardTransactionType.consumption,
      );
      expect(txns.transactions.single.transactionId, 'txn-0');

      await adapter.loadCampusCardTransactionsResult(
        startDate: '2026-12-01',
        endDate: '2026-12-17',
        transactionType: 'recharge',
      );
      expect(client.campusCard.lastType, sdk.CampusCardTransactionType.recharge);

      await adapter.loadCampusCardTransactionsResult(
        startDate: '2026-12-01',
        endDate: '2026-12-17',
        transactionType: 'subsidy',
      );
      expect(client.campusCard.lastType, sdk.CampusCardTransactionType.subsidy);

      // loadClassroomState auto-loads buildings when cache is empty.
      final state = await adapter.loadClassroomState(
        buildingIndex: 0,
        weekNumber: 14,
      );
      expect(client.classrooms.buildingsCalls, 1);
      expect(state.validWeekNumbers, Uint32List.fromList([13, 14, 15]));
      expect(state.classroomStates.single.statuses, ['free', 'occupied']);

      // Building without reference or out-of-range index throws StateError.
      await expectLater(
        adapter.loadClassroomState(buildingIndex: 1, weekNumber: 14),
        throwsStateError,
      );
      await expectLater(
        adapter.loadClassroomState(buildingIndex: 99, weekNumber: 14),
        throwsStateError,
      );
    });
  });

  group('ThuKitWorkspaceAdapter library flow', () {
    test('traverses directory -> floors -> sections -> segments -> seats -> sockets -> book -> cancel', () async {
      final client = _FakeThuKitClient();
      final adapter = ThuKitWorkspaceAdapter(client);

      // Missing refs throw StateError before loading.
      await expectLater(
        adapter.loadLibraryFloors(libraryId: BigInt.one),
        throwsStateError,
      );
      await expectLater(
        adapter.loadLibrarySectionsForDay(floorId: BigInt.one, dayOffset: 0),
        throwsStateError,
      );
      await expectLater(
        adapter.loadLibraryDaySegments(sectionId: BigInt.one),
        throwsStateError,
      );
      await expectLater(
        adapter.loadLibrarySeats(
          areaId: BigInt.one,
          segmentId: BigInt.one,
          day: '2026-12-17',
          startTime: '08:00',
          endTime: '22:00',
        ),
        throwsStateError,
      );
      await expectLater(
        adapter.bookLibrarySeat(
          sectionId: BigInt.one,
          segmentId: BigInt.one,
          seatId: BigInt.one,
        ),
        throwsStateError,
      );
      await expectLater(
        adapter.cancelLibraryBooking(selector: 'missing'),
        throwsStateError,
      );
      await expectLater(
        adapter.setLibrarySocketState(
          sectionId: BigInt.one,
          seatId: BigInt.one,
          isAvailable: true,
        ),
        throwsUnsupportedError,
      );

      final tree = await adapter.loadLibraryAreaTree();
      final libId = tree.areas.single.id;
      final floors = await adapter.loadLibraryFloors(libraryId: libId);
      final floorId = floors.areas.single.id;

      final sectionsTomorrow = await adapter.loadLibrarySectionsForDay(
        floorId: floorId,
        dayOffset: 1,
      );
      expect(client.library.lastSectionDay, sdk.LibraryDay.tomorrow);
      final sectionId = sectionsTomorrow.areas.single.id;

      final segments = await adapter.loadLibraryDaySegments(
        sectionId: sectionId,
      );
      final segId = segments.segments.single.id;

      final browse = await adapter.loadLibrarySeatsWithSockets(
        areaId: sectionId,
        segmentId: segId,
        day: '2026-12-17',
        startTime: '08:00',
        endTime: '22:00',
      );
      expect(browse.socketError, isNull);
      expect(browse.seats, hasLength(2));
      expect(browse.seats[0].status, 1);
      expect(browse.seats[0].socketStatus, LibrarySocketState.available);
      expect(browse.seats[1].status, 6);
      expect(browse.seats[1].socketStatus, LibrarySocketState.unavailable);

      // Socket error is isolated into socketError while seats still load.
      client.library.socketsError = StateError('socket service offline');
      final degraded = await adapter.loadLibrarySeatsWithSockets(
        areaId: sectionId,
        segmentId: segId,
        day: '2026-12-17',
        startTime: '08:00',
        endTime: '22:00',
      );
      expect(degraded.socketError, '操作未完成，请稍后重试');
      expect(degraded.seats, hasLength(2));
      expect(degraded.seats[0].socketStatus, LibrarySocketState.unknown);

      await adapter.bookLibrarySeat(
        sectionId: sectionId,
        segmentId: segId,
        seatId: browse.seats[0].id,
      );
      expect(client.library.reserveCalls, 1);

      final reservations = await adapter.loadLibraryReservations();
      final selector = reservations.reservations.single.selector!;
      await adapter.cancelLibraryBooking(selector: selector);
      expect(client.library.cancelCalls, 1);

      final socketRecords = await adapter.loadLibrarySocketStatus(
        sectionId: sectionId,
      );
      expect(socketRecords.records, isEmpty);
    });
  });

  group('ThuKitWorkspaceAdapter info news, network, and provider', () {
    test('news catalog, articles, search by ID and label, detail, favorites, subscriptions', () async {
      final client = _FakeThuKitClient();
      final adapter = ThuKitWorkspaceAdapter(client);

      final catalog = await adapter.loadInfoNewsCatalog();
      expect(catalog.sources.single.id, 'src-0');
      expect(catalog.channels.single.id, 'ch-0');
      expect(catalog.channels.single.label, '教务公告');

      final page = await adapter.loadInfoNewsWithPolicy(
        page: 1,
        sourceId: 'src-0',
        channelId: 'ch-0',
        policy: RuntimeReadPolicy.cacheOnly,
      );
      expect(client.news.lastArticlesPolicy, sdk.ReadPolicy.cacheOnly);
      expect(client.news.lastArticlesSource, _FakeNewsClient.srcRef);
      expect(client.news.lastArticlesChannel, _FakeNewsClient.chRef);

      // Regression test: searchInfoNews resolves channelFilterLabel by both label and ID.
      await adapter.searchInfoNews(
        page: 1,
        keyword: '选课',
        channelFilterLabel: '教务公告',
      );
      expect(client.news.lastSearchChannel, _FakeNewsClient.chRef);

      await adapter.searchInfoNews(
        page: 1,
        keyword: '选课',
        channelFilterLabel: 'ch-0',
      );
      expect(client.news.lastSearchChannel, _FakeNewsClient.chRef);

      final articleId = page.items.single.id;
      final detail = await adapter.loadInfoNewsDetail(articleId: articleId);
      expect(detail.title, '选课通知');
      expect(detail.attachments.single.name, '指南.pdf');

      await expectLater(
        adapter.loadInfoNewsDetail(articleId: 'stale'),
        throwsStateError,
      );

      final favs = await adapter.loadInfoNewsFavorites();
      expect(favs.items, hasLength(1));
      await adapter.addInfoNewsFavorite(
        generation: BigInt.one,
        articleId: articleId,
      );
      await adapter.removeInfoNewsFavorite(
        generation: BigInt.one,
        articleId: articleId,
      );
      expect(client.news.addFavCalls, 1);
      expect(client.news.removeFavCalls, 1);

      final subs = await adapter.loadInfoNewsSubscriptions();
      final selector = subs.rules.single.selector;
      await adapter.loadInfoNewsSubscriptionPage(selector: selector);
      await adapter.addInfoNewsSubscription(
        channelId: 'ch-0',
        sourceId: 'src-0',
        keyword: '考试',
      );
      await adapter.removeInfoNewsSubscription(selector: selector);
      expect(client.news.addSubCalls, 1);
      expect(client.news.removeSubCalls, 1);

      await expectLater(
        adapter.removeInfoNewsSubscription(selector: 'missing'),
        throwsStateError,
      );
    });

    test('TUNet and USEREG network operations plus glance delegation & provider', () async {
      final client = _FakeThuKitClient();
      final adapter = ThuKitWorkspaceAdapter(client);

      final online = await adapter.loadTunetStatus();
      expect(online.online, isTrue);
      expect(online.signal, 'online');

      // First loginTunet creates a new profile since none exists.
      await adapter.loginTunet(username: 'alice', password: 'secret');
      expect(client.network.profiles.saveCalls, 1);
      expect(client.network.connectCalls, 1);

      // Second loginTunet reuses the saved portal profile.
      await adapter.loginTunet(username: 'alice', password: 'secret');
      expect(client.network.profiles.saveCalls, 1);
      expect(client.network.connectCalls, 2);

      final disc = await adapter.disconnectTunet();
      expect(disc.online, isFalse);
      expect(disc.signal, 'disconnected');

      final account = await adapter.loadUseregAccount();
      expect(account.username, 'alice-net');
      expect(account.allowedDevices, 5);

      final balance = await adapter.loadUseregBalance();
      expect(balance.usedBytes, '20.5G');
      expect(balance.settlementDate, '2026-12-31');

      final devices = await adapter.loadUseregDevices();
      expect(devices.single.ip4, '10.0.0.1');
      await expectLater(
        adapter.disconnectUseregDevice(index: 0),
        throwsUnsupportedError,
      );
      await expectLater(
        adapter.disconnectUseregDevice(index: 99),
        throwsStateError,
      );

      // Glance delegation works through the adapter.
      expect(await adapter.peekServiceGlance('electricity'), isNull);
      final g = await adapter.loadServiceGlance('electricity');
      expect(g.headline, '63.50');
      expect((await adapter.peekServiceGlance('electricity'))?.headline, '63.50');

      // Provider wiring.
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);
      final provided = await container.read(
        thuKitWorkspaceAdapterProvider.future,
      );
      expect(identical(provided.client, client), isTrue);
    });

    test('honors RuntimeReadPolicy.cacheOnly without duplicate live calls and clears on clearLibraryRefs/account change', () async {
      final client = _FakeThuKitClient();
      final adapter = ThuKitWorkspaceAdapter(client);

      Matcher isCacheMiss(String service) => isA<ThuKitFailure>()
          .having((f) => f.service, 'service', service)
          .having((f) => f.isCacheMiss, 'isCacheMiss', isTrue);

      // Cold cacheOnly calls throw cache_miss without invoking SDK network methods.
      await expectLater(
        adapter.loadLearnCoursesWithPolicy(RuntimeReadPolicy.cacheOnly),
        throwsA(isCacheMiss('learn')),
      );
      await expectLater(
        adapter.loadElectricityRemainderWithPolicy(RuntimeReadPolicy.cacheOnly),
        throwsA(isCacheMiss('electricity')),
      );
      await expectLater(
        adapter.loadElectricityHistoryWithPolicy(RuntimeReadPolicy.cacheOnly),
        throwsA(isCacheMiss('electricity')),
      );
      await expectLater(
        adapter.loadCampusCardAccountWithPolicy(RuntimeReadPolicy.cacheOnly),
        throwsA(isCacheMiss('campus_card')),
      );
      await expectLater(
        adapter.loadCampusCardTransactionsWithPolicy(
          startDate: '2026-12-01',
          endDate: '2026-12-17',
          policy: RuntimeReadPolicy.cacheOnly,
        ),
        throwsA(isCacheMiss('campus_card')),
      );
      await expectLater(
        adapter.loadClassroomBuildingsWithPolicy(RuntimeReadPolicy.cacheOnly),
        throwsA(isCacheMiss('classrooms')),
      );
      await expectLater(
        adapter.loadLibraryAreaTreeWithPolicy(RuntimeReadPolicy.cacheOnly),
        throwsA(isCacheMiss('library')),
      );
      expect(client.learn.coursesCalls, 0);
      expect(client.electricity.remainderCalls, 0);
      expect(client.electricity.historyCalls, 0);
      expect(client.campusCard.accountCalls, 0);
      expect(client.campusCard.transactionsCalls, 0);
      expect(client.classrooms.buildingsCalls, 0);
      expect(client.library.directoryCalls, 0);

      // Populate caches via live refresh.
      await adapter.status(); // records username 'alice'
      await adapter.loadLearnCoursesWithPolicy(RuntimeReadPolicy.refresh);
      await adapter.loadElectricityRemainderWithPolicy(RuntimeReadPolicy.refresh);
      await adapter.loadElectricityHistoryWithPolicy(RuntimeReadPolicy.refresh);
      await adapter.loadCampusCardAccountWithPolicy(RuntimeReadPolicy.refresh);
      await adapter.loadCampusCardTransactionsWithPolicy(
        startDate: '2026-12-01',
        endDate: '2026-12-17',
        policy: RuntimeReadPolicy.refresh,
      );
      await adapter.loadClassroomBuildingsWithPolicy(RuntimeReadPolicy.refresh);
      await adapter.loadLibraryAreaTreeWithPolicy(RuntimeReadPolicy.refresh);

      // Subsequent cacheOnly reads hit memory without extra SDK calls.
      expect((await adapter.loadLearnCoursesWithPolicy(RuntimeReadPolicy.cacheOnly)).source, 'cache');
      expect((await adapter.loadElectricityRemainderWithPolicy(RuntimeReadPolicy.cacheOnly)).source, 'cache');
      expect((await adapter.loadElectricityHistoryWithPolicy(RuntimeReadPolicy.cacheOnly)).source, 'cache');
      expect((await adapter.loadCampusCardAccountWithPolicy(RuntimeReadPolicy.cacheOnly)).source, 'cache');
      expect(
        (await adapter.loadCampusCardTransactionsWithPolicy(
          startDate: '2026-12-01',
          endDate: '2026-12-17',
          policy: RuntimeReadPolicy.cacheOnly,
        )).source,
        'cache',
      );
      expect((await adapter.loadClassroomBuildingsWithPolicy(RuntimeReadPolicy.cacheOnly)).source, 'cache');
      expect((await adapter.loadLibraryAreaTreeWithPolicy(RuntimeReadPolicy.cacheOnly)).source, 'cache');
      expect(client.learn.coursesCalls, 1);
      expect(client.electricity.remainderCalls, 1);
      expect(client.electricity.historyCalls, 1);
      expect(client.campusCard.accountCalls, 1);
      expect(client.campusCard.transactionsCalls, 1);
      expect(client.classrooms.buildingsCalls, 1);
      expect(client.library.directoryCalls, 1);

      // clearLibraryRefs invalidates library cache only.
      adapter.clearLibraryRefs();
      await expectLater(
        adapter.loadLibraryAreaTreeWithPolicy(RuntimeReadPolicy.cacheOnly),
        throwsA(isCacheMiss('library')),
      );
      expect((await adapter.loadElectricityRemainderWithPolicy(RuntimeReadPolicy.cacheOnly)).remainder, 63.5);

      // Account switch invalidates all per-adapter caches.
      client.auth.currentStatus = const sdk.AuthStatus(
        identity: sdk.AccountStatus(sdk.AccountState.authenticated, username: 'bob'),
        selfService: sdk.AccountStatus(sdk.AccountState.signedOut),
      );
      await adapter.status();
      await expectLater(
        adapter.loadElectricityRemainderWithPolicy(RuntimeReadPolicy.cacheOnly),
        throwsA(isCacheMiss('electricity')),
      );
      await expectLater(
        adapter.loadCampusCardAccountWithPolicy(RuntimeReadPolicy.cacheOnly),
        throwsA(isCacheMiss('campus_card')),
      );
    });
  });
}
