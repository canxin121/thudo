import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/features/services/service_detail_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/api/service_catalog.dart' as catalog;
import 'package:thudo/src/rust/campus_card_read.dart' as card_api;
import 'package:thudo/src/rust/library_read.dart' as library_api;
import 'package:thudo/state/campus_auth_controller.dart';

import '../support/inspection_rendering.dart';

const _names = {
  'learn': '网络学堂',
  'registrar': '教务系统',
  'info': '校园资讯',
  'library': '图书馆',
  'campus_card': '校园卡',
  'classroom': '教室查询',
  'electricity': '宿舍电费',
  'usereg': '网络自助',
  'tunet': '校园网',
};

class FixtureGateway extends Fake
    implements
        CampusRuntimeGateway,
        CampusServiceSessionRuntimeGateway,
        CampusReadRuntimeGateway,
        LearnAnnouncementsRuntimeGateway,
        InfoNewsRuntimeGateway,
        ElectricityRuntimeGateway,
        ClassroomRuntimeGateway,
        NetworkRuntimeGateway,
        RegistrarRuntimeGateway,
        SemesterScheduleRuntimeGateway {
  FixtureGateway(this.service);
  final String service;
  final calls = <String, int>{};
  String availability = 'available';
  List<String>? advertisedCapabilities;
  bool failCard = false;
  bool populatedLibrary = false;
  bool richData = false;
  bool requireVerification = false;
  bool verificationPending = false;
  bool signedOut = false;
  BigInt? queriedArea;
  BigInt? queriedSegment;
  String? selectedCourse;
  String? requestedDate;
  void hit(String key) =>
      calls.update(key, (value) => value + 1, ifAbsent: () => 1);
  @override
  Future<CampusRuntimeStatus> status() async => CampusRuntimeStatus(
    state: signedOut
        ? 'anonymous'
        : verificationPending
        ? 'requires_second_factor'
        : 'authenticated',
    username: 'fixture-user',
    secondFactorMethods: verificationPending ? ['wechat'] : [],
    overviewAvailable: true,
    automaticRecoveryEnabled: false,
  );
  @override
  Future<CampusServiceCatalog>
  serviceCatalog() async => catalog.ServiceCatalogDto(
    services: [
      catalog.ServiceCatalogEntryDto(
        id: service,
        category: service == 'registrar'
            ? 'academic'
            : service == 'library'
            ? 'library'
            : service == 'tunet' || service == 'usereg'
            ? 'network'
            : 'campus',
        categoryDisplayNameKey: 'fixture',
        presentation: catalog.ServicePresentationDto(
          displayName: _names[service]!,
          displayNameKey: 'fixture',
          iconKey: 'widgets',
        ),
        availability: availability,
        authenticationSource: 'identity_session',
        visibleByDefault: true,
        capabilities: availability == 'available'
            ? [
                for (final capabilityKey
                    in advertisedCapabilities ??
                        {
                          for (final feature
                              in serviceWorkspaceFeatures[service]!)
                            ...feature.capabilityKeys,
                        })
                  catalog.ServiceCapabilityMetadataDto(
                    key: capabilityKey,
                    displayNameKey: capabilityKey,
                    access:
                        serviceCatalogCapabilityPresentationMatrix[service]![capabilityKey]![0],
                    authentication:
                        serviceCatalogCapabilityPresentationMatrix[service]![capabilityKey]![1],
                  ),
              ]
            : [],
      ),
    ],
  );
  @override
  Future<CampusRuntimeStatus> establishServiceSession({
    required String service,
  }) async {
    hit('connect');
    if (requireVerification) {
      verificationPending = true;
      availability = 'requires_second_factor';
    } else {
      availability = 'available';
    }
    return status();
  }

  @override
  Future<CampusRuntimeStatus> sendSecondFactorCode({
    required String method,
  }) async {
    hit('send-code');
    return status();
  }

  @override
  Future<CampusRuntimeStatus> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async {
    hit('verify-code');
    verificationPending = false;
    availability = 'available';
    return status();
  }

  @override
  Future<CampusRuntimeStatus> logout() async {
    hit('logout');
    signedOut = true;
    verificationPending = false;
    return status();
  }

  @override
  Future<CampusOverviewFacade> loadOverview({required String date}) async {
    hit('overview');
    requestedDate = date;
    return campus.CampusOverviewFacadeDto(
      requestedDate: date,
      source: 'live',
      status: 'ready',
      overview: campus.CampusOverviewDto(
        date: date,
        generatedAt: '${date}T00:00:00Z',
        semester: '2026-2027-1',
        courseCount: 0,
        pendingTodoCount: 0,
        completedTodoCount: 0,
        todaySchedule: [],
        upcomingTodos: [],
      ),
    );
  }

  @override
  Future<campus.CampusSemesterScheduleDto> loadSemesterSchedule() async {
    hit('semester-schedule');
    return campus.CampusSemesterScheduleDto(
      semester: '2026-2027-1',
      stage: 'undergraduate',
      firstDay: '2026-09-14',
      lastDay: '2026-09-27',
      weekCount: 2,
      currentWeek: 1,
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'live',
      status: 'ready',
      events: [
        campus.CampusScheduleDto(
          id: 'fixture-schedule-1',
          title: '数据库原理',
          kind: 'course',
          startsAt: '2026-09-14T08:00:00+08:00',
          endsAt: '2026-09-14T09:35:00+08:00',
          allDay: false,
          location: '一教 101',
        ),
        campus.CampusScheduleDto(
          id: 'fixture-schedule-2',
          title: '程序设计',
          kind: 'course',
          startsAt: '2026-09-21T13:30:00+08:00',
          endsAt: '2026-09-21T15:20:00+08:00',
          allDay: false,
          location: '三教 204',
        ),
      ],
    );
  }

  @override
  Future<List<LearnCourse>> loadLearnCourses() async {
    hit('courses');
    return const [
      LearnCourse(
        courseId: 'fixture-c1',
        courseCode: '11111111',
        title: '线性代数',
        instructor: '教师甲',
        semester: '2026-2027-1',
      ),
      LearnCourse(
        courseId: 'fixture-c2',
        courseCode: '22222222',
        title: '程序设计',
        instructor: '教师乙',
        semester: '2026-2027-1',
      ),
    ];
  }

  @override
  Future<List<LearnAnnouncement>> loadLearnAnnouncements({
    required String courseId,
  }) async {
    hit('announcements');
    selectedCourse = courseId;
    return [];
  }

  @override
  Future<CampusGradeReport> loadRegistrarGrades() async {
    hit('grades');
    return const CampusGradeReport(
      stage: 'undergraduate',
      courses: [
        CampusGrade(
          courseName: '线性代数',
          credit: 3,
          grade: '95',
          gradePoint: 4,
          semester: '2026-2027-1',
        ),
        CampusGrade(
          courseName: '程序设计',
          credit: 4,
          grade: '90',
          gradePoint: 3.7,
          semester: '2025-2026-2',
        ),
      ],
    );
  }

  @override
  Future<CampusExamReport> loadRegistrarUndergraduateExams() async {
    hit('exams');
    if (richData) {
      return const CampusExamReport(
        stage: 'undergraduate',
        examCount: 2,
        exams: [
          CampusExam(
            courseCode: '30240123',
            courseSequence: '01',
            courseName: '数据结构',
            examMonth: 1,
            examDay: 8,
            examWeekday: '星期四',
            examSession: '上午',
            scheduleRaw: '01月08日 08:00–10:00',
            location: '一教 201',
            department: '计算机系',
            category: '期末考试',
            instructor: '教师丙',
            headcount: 42,
          ),
          CampusExam(
            courseCode: '40240018',
            courseSequence: '02',
            courseName: '计算机网络',
            examMonth: 1,
            examDay: 10,
            examWeekday: '星期六',
            examSession: '下午',
            scheduleRaw: '01月10日 14:00–16:00',
            location: '三教 305',
            department: '计算机系',
            category: '期末考试',
            instructor: '教师丁',
            headcount: 36,
          ),
        ],
      );
    }
    return const CampusExamReport(
      stage: 'undergraduate',
      examCount: 0,
      exams: [],
    );
  }

  @override
  Future<InfoNewsPage> loadInfoNews({
    required int page,
    required int pageSize,
    String? sourceId,
    String? channelId,
  }) async {
    hit('news');
    if (richData) {
      return const InfoNewsPage(
        feed: 'campus',
        empty: false,
        items: [
          InfoNewsItem(
            id: 'fixture-news-1',
            title: '关于 2026 年秋季学期教学安排的通知',
            link: '/news/fixture-news-1',
            publishedAt: '2026-09-18T09:00:00+08:00',
            source: '教务处',
            topped: true,
            channel: '通知公告',
            favorited: false,
          ),
          InfoNewsItem(
            id: 'fixture-news-2',
            title: '校园公共空间开放时间调整说明',
            link: '/news/fixture-news-2',
            publishedAt: '2026-09-17T14:30:00+08:00',
            source: '校园服务中心',
            topped: false,
            channel: '校园生活',
            favorited: true,
          ),
        ],
      );
    }
    return const InfoNewsPage(feed: 'campus', items: [], empty: true);
  }

  @override
  Future<InfoNewsDetail> loadInfoNewsDetail({required String articleId}) async {
    hit('news-detail');
    return const InfoNewsDetail(
      id: 'fixture-news-1',
      title: '关于 2026 年秋季学期教学安排的通知',
      contentHtml: '<p>这是用于页面布局验证的脱敏公告正文。</p><p>请以正式发布内容为准。</p>',
      summary: '页面布局验证公告',
      attachments: [
        runtime_api.InfoNewsAttachmentDto(
          id: 'fixture-attachment-1',
          name: '教学安排说明.pdf',
        ),
      ],
    );
  }

  @override
  Future<LibraryAreaTree> loadLibraryAreaTree() async {
    hit('areas');
    if (populatedLibrary || richData) {
      return LibraryAreaTree(
        areas: [
          LibraryArea(
            id: BigInt.from(351),
            name: '北馆三层中文阅览区',
            isValid: true,
            childAreas: [
              LibraryArea(
                id: BigInt.from(352),
                name: '北馆三层研习区',
                isValid: true,
                childAreas: [],
              ),
            ],
          ),
        ],
      );
    }
    return const LibraryAreaTree(areas: []);
  }

  @override
  Future<LibraryDaySegments> loadLibraryDaySegments({
    required BigInt sectionId,
  }) async {
    hit('segments');
    return LibraryDaySegments(
      segments: [
        LibraryDaySegment(
          day: '2026-09-18',
          startTime: '08:00',
          endTime: '22:00',
          id: BigInt.from(9001),
        ),
      ],
    );
  }

  @override
  Future<LibrarySeatAvailability> loadLibrarySeats({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
  }) async {
    hit('seats');
    queriedArea = areaId;
    queriedSegment = segmentId;
    if (richData) {
      return LibrarySeatAvailability(
        seats: [
          for (final seat in [
            (7, '北馆 307 号座位', true),
            (8, '北馆 308 号座位', true),
            (9, '北馆 309 号座位', false),
            (10, '北馆 310 号座位', true),
          ])
            library_api.LibrarySeatDto(
              id: BigInt.from(seat.$1),
              name: seat.$2,
              status: seat.$3 ? 1 : 0,
              areaType: 1,
              isValid: seat.$3,
            ),
        ],
      );
    }
    return LibrarySeatAvailability(
      seats: [
        library_api.LibrarySeatDto(
          id: BigInt.from(7),
          name: '北馆 307 号座位',
          status: 1,
          areaType: 1,
          isValid: true,
        ),
      ],
    );
  }

  @override
  Future<LibrarySocketStatuses> loadLibrarySocketStatus({
    required BigInt sectionId,
  }) async {
    hit('sockets');
    if (!richData) return const LibrarySocketStatuses(records: []);
    return LibrarySocketStatuses(
      records: [
        library_api.LibrarySocketStatusRecordDto(
          seatId: BigInt.from(7),
          status: library_api.LibrarySocketState.available,
        ),
        library_api.LibrarySocketStatusRecordDto(
          seatId: BigInt.from(8),
          status: library_api.LibrarySocketState.unavailable,
        ),
        library_api.LibrarySocketStatusRecordDto(
          seatId: BigInt.from(9),
          status: library_api.LibrarySocketState.unknown,
        ),
      ],
    );
  }

  @override
  Future<List<ClassroomBuilding>> loadClassroomBuildings() async {
    hit('buildings');
    if (!richData) return [];
    return const [
      ClassroomBuilding(name: '一教', weekNumber: 3),
      ClassroomBuilding(name: '三教', weekNumber: 3),
    ];
  }

  @override
  Future<ClassroomStateResult> loadClassroomState({
    required int buildingIndex,
    required int weekNumber,
  }) async {
    hit('classroom-state');
    if (!richData) {
      return ClassroomStateResult(
        validWeekNumbers: Uint32List(0),
        currentWeekNumber: 1,
        datesOfCurrentWeek: [],
        classroomStates: [],
      );
    }
    return ClassroomStateResult(
      validWeekNumbers: Uint32List.fromList([1, 2, 3, 4, 5]),
      currentWeekNumber: 3,
      datesOfCurrentWeek: [
        '2026-09-14',
        '2026-09-15',
        '2026-09-16',
        '2026-09-17',
        '2026-09-18',
      ],
      classroomStates: [
        ClassroomState(name: '一教 101', statuses: ['free', 'free', 'occupied']),
        ClassroomState(
          name: '一教 102',
          statuses: ['occupied', 'occupied', 'free'],
        ),
        ClassroomState(name: '一教 201', statuses: ['free', 'free', 'free']),
        ClassroomState(name: '一教 202', statuses: ['disabled']),
      ],
    );
  }

  @override
  Future<ElectricityRemainder> loadElectricityRemainder() async {
    hit('electricity');
    return const ElectricityRemainder(
      remainder: 42.5,
      updateTime: '2026-09-18 12:00:00',
    );
  }

  @override
  Future<ElectricityPaymentHistory> loadElectricityPaymentHistory() async {
    hit('electricity-history');
    if (richData) {
      return ElectricityPaymentHistory(
        empty: false,
        records: [
          ElectricityPaymentRecord(
            sourceColumns: ['紫荆 13 号楼', '4 层 402'],
            sequence: BigInt.from(4),
            occurredAt: '2026-10-01 12:00:00',
            amount: 500,
            status: 'failed',
          ),
          ElectricityPaymentRecord(
            sourceColumns: ['紫荆 13 号楼', '4 层 402'],
            sequence: BigInt.from(3),
            occurredAt: '2026-09-30 09:10:00',
            amount: 999,
            status: 'processing',
          ),
          ElectricityPaymentRecord(
            sourceColumns: ['紫荆 13 号楼', '4 层 402'],
            sequence: BigInt.from(2),
            occurredAt: '2026-08-30 09:10:00',
            amount: 30,
            status: 'success',
          ),
          ElectricityPaymentRecord(
            sourceColumns: ['紫荆 13 号楼', '4 层 402'],
            sequence: BigInt.from(1),
            occurredAt: '2026-09-15 18:20:00',
            amount: 50,
            status: 'success',
          ),
        ],
      );
    }
    return const ElectricityPaymentHistory(records: [], empty: true);
  }

  @override
  Future<List<UseregDevice>> loadUseregDevices() async {
    hit('devices');
    if (richData) {
      return const [
        UseregDevice(
          index: 0,
          ip4: '10.20.30.41',
          ip6: '',
          loggedAt: '2026-09-19 09:20:00',
          authPermission: '有线网络',
          macSuffix: 'A1:B2',
        ),
        UseregDevice(
          index: 1,
          ip4: '10.20.30.42',
          ip6: '',
          loggedAt: '2026-09-18 22:10:00',
          authPermission: '无线网络',
          macSuffix: 'C3:D4',
        ),
      ];
    }
    return [];
  }

  @override
  Future<UseregBalance> loadUseregBalance() async {
    hit('network-balance');
    return const UseregBalance(
      productName: 'Fixture',
      usedBytes: '1 GB',
      usedSeconds: '2 小时',
      accountBalance: '12.00',
      settlementDate: '2026-10-01',
    );
  }

  @override
  Future<UseregAccount> loadUseregAccount() async {
    hit('network-account');
    return const UseregAccount(
      username: 'fixture-network',
      contactEmail: '',
      contactPhone: '',
      contactLandline: '',
      realName: '测试用户',
      status: 'active',
      userGroup: '学生',
      location: '校内',
      allowedDevices: 3,
    );
  }

  @override
  Future<TunetNetworkStatus> loadTunetStatus() async {
    hit('network');
    return const TunetNetworkStatus(
      state: 'online',
      online: true,
      signal: 'verified',
    );
  }

  @override
  Future<CampusCardAccount> loadCampusCardAccount() async {
    hit('card');
    if (failCard) throw StateError('synthetic failure');
    return const CampusCardAccount(
      displayName: '测试用户',
      departmentName: '测试院系',
      departmentId: 1,
      effectiveAt: '2026-01-01',
      validUntil: '2027-12-31',
      balanceCents: 12345,
      cardStatus: '正常',
      lastTransactionAt: '2026-09-18 12:00:00',
      dailyLimitCents: 50000,
      oneTimeLimitCents: 10000,
    );
  }

  @override
  Future<CampusCardTransactionReport> loadCampusCardTransactions({
    required String startDate,
    required String endDate,
  }) async {
    hit('transactions');
    if (richData) {
      return CampusCardTransactionReport(
        transactions: [
          card_api.CampusCardTransactionDto(
            transactionId: 'fixture-tx-1',
            summary: '午餐消费',
            occurredAt: '2026-09-19 12:05:00',
            postBalanceCents: 10845,
            amountCents: -1500,
            merchantAddress: '紫荆学生餐厅',
            merchantName: '校园卡消费',
            transactionName: '消费',
          ),
          card_api.CampusCardTransactionDto(
            transactionId: 'fixture-tx-2',
            summary: '充值',
            occurredAt: '2026-09-18 08:30:00',
            postBalanceCents: 12345,
            amountCents: 5000,
            merchantAddress: '校园卡服务中心',
            merchantName: '校园卡充值',
            transactionName: '充值',
          ),
        ],
      );
    }
    return const CampusCardTransactionReport(transactions: []);
  }
}

class _SourceAwareFixtureGateway extends FixtureGateway
    implements CampusCardAccountResultRuntimeGateway {
  _SourceAwareFixtureGateway() : super('campus_card');

  @override
  Future<CampusCardAccountResult> loadCampusCardAccountResult() async {
    hit('card-result');
    return const runtime_api.CampusCardAccountResultDto(
      account: card_api.CampusCardAccountDto(
        displayName: '测试用户',
        departmentName: '测试院系',
        departmentId: 1,
        effectiveAt: '2025-12-31T16:00:00Z',
        validUntil: '2027-12-31',
        balanceCents: 12345,
        cardStatus: '正常',
        lastTransactionAt: '2026-09-18T16:30:00Z',
        dailyLimitCents: 50000,
        oneTimeLimitCents: 10000,
      ),
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'cache',
      status: 'stale',
      error: '实时校园卡服务暂不可用，当前显示已验证缓存',
    );
  }
}

class _SourceAwareLibraryFixtureGateway extends FixtureGateway
    implements LibraryDirectoryResultRuntimeGateway {
  _SourceAwareLibraryFixtureGateway() : super('library');

  @override
  Future<LibraryAreaTreeResult> loadLibraryAreaTreeResult() async {
    hit('areas-result');
    return runtime_api.LibraryAreaTreeResultDto(
      areas: [
        library_api.LibraryAreaDto(
          id: BigInt.from(351),
          name: '北馆三层中文阅览区',
          isValid: true,
          childAreas: const [],
        ),
      ],
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'cache',
      status: 'stale',
      error: '实时图书馆区域服务暂不可用，当前显示已验证缓存',
    );
  }

  @override
  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsResult({
    required BigInt sectionId,
  }) async {
    hit('segments-result');
    return runtime_api.LibraryDaySegmentsResultDto(
      sectionId: sectionId,
      segments: const [],
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'cache',
      status: 'ready',
    );
  }
}

class _HierarchicalLibraryFixtureGateway
    extends _SourceAwareLibraryFixtureGateway
    implements LibrarySeatDirectoryRuntimeGateway {
  final dayOffsets = <int>[];

  @override
  Future<LibraryAreaTreeResult> loadLibraryAreaTreeResult() async {
    hit('areas-result');
    return runtime_api.LibraryAreaTreeResultDto(
      areas: [
        library_api.LibraryAreaDto(
          id: BigInt.from(351),
          name: '测试图书馆',
          isValid: true,
          childAreas: const [],
        ),
      ],
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'cache',
      status: 'ready',
    );
  }

  @override
  Future<LibraryAreaTree> loadLibraryFloors({required BigInt libraryId}) async {
    expect(libraryId, BigInt.from(351));
    hit('floors');
    return LibraryAreaTree(
      areas: [
        library_api.LibraryAreaDto(
          id: BigInt.from(352),
          name: '测试楼层',
          isValid: true,
          childAreas: const [],
        ),
      ],
    );
  }

  @override
  Future<LibraryAreaTree> loadLibrarySectionsForDay({
    required BigInt floorId,
    required int dayOffset,
  }) async {
    expect(floorId, BigInt.from(352));
    dayOffsets.add(dayOffset);
    hit('sections');
    return LibraryAreaTree(
      areas: [
        library_api.LibraryAreaDto(
          id: BigInt.from(353),
          name: '测试座位分区',
          isValid: true,
          childAreas: const [],
        ),
      ],
    );
  }

  @override
  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsResult({
    required BigInt sectionId,
  }) async {
    expect(sectionId, BigInt.from(353));
    hit('segments-result');
    return runtime_api.LibraryDaySegmentsResultDto(
      sectionId: sectionId,
      segments: [
        library_api.LibraryDaySegmentDto(
          day: '2026-09-19',
          startTime: '08:00',
          endTime: '22:00',
          id: BigInt.from(9001),
        ),
      ],
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsForDayResult({
    required BigInt sectionId,
    required int dayOffset,
  }) async {
    dayOffsets.add(dayOffset);
    return loadLibraryDaySegmentsResult(sectionId: sectionId);
  }
}

class _UnknownTunetFixtureGateway extends FixtureGateway {
  _UnknownTunetFixtureGateway() : super('tunet');

  @override
  Future<TunetNetworkStatus> loadTunetStatus() async {
    hit('network');
    return const TunetNetworkStatus(
      state: 'unknown',
      online: false,
      signal: 'unknown',
    );
  }
}

class _NewsCatalogFixtureGateway extends FixtureGateway
    implements InfoNewsCatalogRuntimeGateway, InfoNewsPersonalRuntimeGateway {
  _NewsCatalogFixtureGateway() : super('info');

  final listFilters = <(String?, String?)>[];
  final searches = <String>[];
  var catalogReads = 0;
  var failFirstList = false;
  var invalidFirstCatalog = false;
  var partialCatalog = false;
  var partialObservedChannels = false;
  var favoriteReads = 0;
  var subscriptionReads = 0;
  var subscriptionPageReads = 0;
  var failFirstFavorites = false;

  @override
  Future<InfoNewsFavorites> loadInfoNewsFavorites() async {
    favoriteReads++;
    if (failFirstFavorites && favoriteReads == 1) {
      throw StateError('收藏读取失败');
    }
    return const InfoNewsFavorites(
      items: [
        InfoNewsItem(
          id: 'favorite_1',
          title: '已收藏的校园通知',
          link: '/article/favorite_1',
          publishedAt: '2026-09-24',
          source: '教务处',
          topped: false,
          channel: 'LM_JWGG',
          favorited: true,
        ),
      ],
      empty: false,
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<InfoNewsSubscriptions> loadInfoNewsSubscriptions() async {
    subscriptionReads++;
    return const InfoNewsSubscriptions(
      rules: [
        InfoNewsSubscription(
          selector: '0123456789abcdef0123456789abcdef',
          title: '教学通知订阅',
          order: 1,
          sources: ['教务处'],
          channels: ['教务通知'],
          keyword: '',
        ),
      ],
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<InfoNewsPage> loadInfoNewsSubscriptionPage({
    required String selector,
    required int page,
  }) async {
    subscriptionPageReads++;
    expect(selector, '0123456789abcdef0123456789abcdef');
    return const InfoNewsPage(
      feed: 'subscription',
      items: [
        InfoNewsItem(
          id: 'subscription-news-1',
          title: '订阅匹配的校园通知',
          link: '/article/subscription-news-1',
          publishedAt: '2026-09-24',
          source: '教务处',
          topped: false,
          channel: 'LM_JWGG',
          favorited: false,
        ),
      ],
      empty: false,
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<InfoNewsPage> loadInfoNews({
    required int page,
    required int pageSize,
    String? sourceId,
    String? channelId,
  }) async {
    listFilters.add((sourceId, channelId));
    if (failFirstList && listFilters.length == 1) {
      throw StateError('新闻列表暂时不可用');
    }
    return super.loadInfoNews(
      page: page,
      pageSize: pageSize,
      sourceId: sourceId,
      channelId: channelId,
    );
  }

  @override
  Future<InfoNewsPage> searchInfoNews({
    required int page,
    required String keyword,
    String? channelFilterLabel,
    bool exactMatch = false,
  }) async {
    searches.add(keyword);
    return const InfoNewsPage(feed: 'search', items: [], empty: true);
  }

  @override
  Future<InfoNewsCatalog> loadInfoNewsCatalog() async {
    catalogReads++;
    return runtime_api.InfoNewsCatalogDto(
      sources: const [
        runtime_api.InfoNewsFilterDto(id: 'unit_1', label: '教学单位'),
      ],
      channels: partialCatalog && !partialObservedChannels
          ? const []
          : const [runtime_api.InfoNewsFilterDto(id: 'LM_1', label: '通知公告')],
      generatedAt: '2026-09-24T00:00:00Z',
      source: invalidFirstCatalog && catalogReads == 1 ? 'cache' : 'live',
      status: partialCatalog ? 'partial' : 'ready',
      channelError: partialCatalog
          ? partialObservedChannels
                ? 'INFO 栏目目录接口不存在；仅显示最新新闻中已发现的栏目'
                : 'INFO 栏目目录接口不存在，当前仅可按来源筛选'
          : null,
    );
  }
}

Future<void> _size(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _app(
  WidgetTester tester,
  FixtureGateway gateway, {
  Size size = const Size(1280, 900),
  GlobalKey? screenshot,
}) async {
  await _size(tester, size);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      child: RepaintBoundary(key: screenshot, child: const ThudoApp()),
    ),
  );
  await tester.pumpAndSettle();
  Finder targetCard() => find.byWidgetPredicate(
    (widget) => widget is ServiceCard && widget.service.id == gateway.service,
  );
  if (targetCard().evaluate().isEmpty) {
    await tester.tap(find.text('全部服务'));
    await tester.pumpAndSettle();
  }
  final card = targetCard();
  expect(card, findsOneWidget);
  await tester.ensureVisible(card);
  await tester.tap(card);
  await tester.pumpAndSettle();
}

ServiceItem _service({
  String availability = 'available',
  List<String> capabilities = const [
    'read_card_balance',
    'read_card_transactions',
  ],
}) => ServiceItem(
  id: 'campus_card',
  title: '校园卡',
  category: ServiceCategory.campus,
  status: availability == 'available'
      ? ServiceStatus.available
      : ServiceStatus.unavailable,
  availability: availability,
  capabilities: capabilities,
);

Future<void> _loadPreviewFonts(WidgetTester tester) async {
  await tester.runAsync(() async {
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    final iconCandidates = [
      '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      if (flutterRoot != null && flutterRoot.isNotEmpty)
        '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      '/home/canxin/.local/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ];
    for (final path in iconCandidates) {
      final file = File(path);
      if (await file.exists()) {
        final materialIcons = await file.readAsBytes();
        final iconFont = FontLoader('MaterialIcons')
          ..addFont(Future.value(ByteData.sublistView(materialIcons)));
        await iconFont.load();
        break;
      }
    }
    const textCandidates = [
      '/System/Library/Fonts/STHeiti Light.ttc',
      '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    ];
    for (final path in textCandidates) {
      final file = File(path);
      if (await file.exists()) {
        final textBytes = await file.readAsBytes();
        for (final family in [
          'Ahem',
          'Roboto',
          'SF Pro Display',
          'PingFang SC',
        ]) {
          final loader = FontLoader(family)
            ..addFont(Future.value(ByteData.sublistView(textBytes)));
          await loader.load();
        }
        break;
      }
    }
  });
}

void main() {
  const widgetsChannel = MethodChannel('widgets_kit/updates');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetsChannel, (_) async => null);
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetsChannel, null);
  });
  for (final target in [
    ('campus_card', 'read_card_transactions', '余额走势'),
    ('electricity', 'read_electricity_history', '缴费金额走势'),
  ]) {
    testWidgets(
      'finance workspace ${target.$1} fits a small screen with large text',
      (tester) async {
        await loadInspectionFonts(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 1.4;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final boundary = GlobalKey();
        final gateway = FixtureGateway(target.$1)..richData = true;
        await _app(
          tester,
          gateway,
          size: const Size(320, 844),
          screenshot: boundary,
        );
        expect(
          find.byKey(ValueKey('workspace-tab-${target.$2}')),
          findsNothing,
        );
        final listScrollable = find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text(target.$3),
          160,
          scrollable: listScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text(target.$3), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureInspection(
          tester,
          boundary,
          'workspace-${target.$1}-mobile',
        );
        if (target.$1 == 'campus_card') {
          await tester.scrollUntilVisible(
            find.text('校园卡充值'),
            160,
            scrollable: listScrollable,
          );
          await tester.pumpAndSettle();
          expect(find.text('校园卡充值').hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  test(
    'functional pages cover all visible standard services with real capability destinations',
    () {
      expect(
        serviceWorkspaceFeatures.keys.toSet(),
        standardVisibleCatalogServiceIds,
      );
      expect(
        serviceWorkspaceFeatures.values
            .expand((list) => list)
            .every(
              (feature) =>
                  feature.key.startsWith('read_') ||
                  feature.key == 'manage_online_devices',
            ),
        isTrue,
      );
    },
  );
  const expected = {
    'learn': 'courses',
    'registrar': 'grades',
    'info': 'news',
    'library': 'areas',
    'campus_card': 'card',
    'classroom': 'buildings',
    'electricity': 'electricity',
    'usereg': 'devices',
    'tunet': 'network',
  };
  for (final entry in expected.entries) {
    testWidgets(
      'functional route ${entry.key} opens data page directly without an intro or dialog',
      (tester) async {
        final gateway = FixtureGateway(entry.key);
        await _app(
          tester,
          gateway,
          size: entry.key == 'campus_card' || entry.key == 'info'
              ? const Size(390, 844)
              : const Size(1280, 900),
        );
        expect(find.byKey(ValueKey('workspace-${entry.key}')), findsOneWidget);
        expect(find.byType(ServiceDetailPage), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(gateway.calls[entry.value], 1);
        expect(find.text('关闭'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('news catalog filters the live list and search clears filters', (
    tester,
  ) async {
    final gateway = _NewsCatalogFixtureGateway()..richData = true;
    expect(
      ServiceCatalogMapper.fromBridge(await gateway.serviceCatalog()),
      isNotEmpty,
    );
    await _app(tester, gateway, size: const Size(390, 844));
    expect(gateway.catalogReads, 1);
    expect(
      find.byKey(const ValueKey('info-news-source-filter')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('info-news-channel-filter')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('info-news-source-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('教学单位').last);
    await tester.pumpAndSettle();
    expect(gateway.listFilters.last, ('unit_1', null));

    await tester.tap(find.byKey(const ValueKey('info-news-channel-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('通知公告').last);
    await tester.pumpAndSettle();
    expect(gateway.listFilters.last, ('unit_1', 'LM_1'));

    await tester.enterText(
      find.byKey(const ValueKey('info-news-search-field')),
      '清华',
    );
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();
    expect(gateway.searches, ['清华']);
    await tester.ensureVisible(find.text('清除搜索'));
    await tester.tap(find.text('清除搜索'));
    await tester.pumpAndSettle();
    expect(gateway.listFilters.last, (null, null));
    expect(tester.takeException(), isNull);
  });

  testWidgets('news list and catalog errors retry without invented options', (
    tester,
  ) async {
    final gateway = _NewsCatalogFixtureGateway()
      ..failFirstList = true
      ..invalidFirstCatalog = true;
    await _app(tester, gateway, size: const Size(390, 844));
    expect(gateway.catalogReads, 0);
    expect(find.byKey(const ValueKey('info-news-error')), findsOneWidget);
    await tester.tap(find.text('重试').last);
    await tester.pumpAndSettle();
    expect(gateway.listFilters.length, 2);
    expect(gateway.catalogReads, 1);
    expect(
      find.byKey(const ValueKey('info-news-catalog-error')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('info-news-source-filter')), findsNothing);
    await tester.tap(find.text('重试筛选'));
    await tester.pumpAndSettle();
    expect(gateway.catalogReads, 2);
    expect(
      find.byKey(const ValueKey('info-news-source-filter')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('news source filter remains usable when channel route is 404', (
    tester,
  ) async {
    final gateway = _NewsCatalogFixtureGateway()..partialCatalog = true;
    await _app(tester, gateway, size: const Size(390, 844));
    expect(
      find.byKey(const ValueKey('info-news-catalog-error')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('info-news-source-filter')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('info-news-channel-filter')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('info-news-source-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('教学单位').last);
    await tester.pumpAndSettle();
    expect(gateway.listFilters.last, ('unit_1', null));
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'news observed channels remain selectable without permanent 404 warning',
    (tester) async {
      final gateway = _NewsCatalogFixtureGateway()
        ..partialCatalog = true
        ..partialObservedChannels = true;
      await _app(tester, gateway, size: const Size(390, 844));
      expect(find.textContaining('仅显示最新新闻中已发现的栏目'), findsNothing);
      expect(
        find.byKey(const ValueKey('info-news-catalog-error')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('info-news-channel-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('通知公告').last);
      await tester.pumpAndSettle();
      expect(gateway.listFilters.last, (null, 'LM_1'));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'news favorites retry and subscriptions use read-only live data',
    (tester) async {
      final gateway = _NewsCatalogFixtureGateway()..failFirstFavorites = true;
      await _app(tester, gateway, size: const Size(390, 844));
      await tester.ensureVisible(
        find.byKey(const ValueKey('info-open-favorites')),
      );
      await tester.tap(find.byKey(const ValueKey('info-open-favorites')));
      await tester.pumpAndSettle();
      expect(gateway.favoriteReads, 1);
      expect(find.byKey(const ValueKey('info-personal-error')), findsOneWidget);
      expect(find.text('已收藏的校园通知'), findsNothing);
      await tester.tap(find.text('重试收藏'));
      await tester.pumpAndSettle();
      expect(gateway.favoriteReads, 2);
      expect(find.text('已收藏的校园通知'), findsOneWidget);
      await tester.tap(find.text('返回公告'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('info-open-subscriptions')),
      );
      await tester.tap(find.byKey(const ValueKey('info-open-subscriptions')));
      await tester.pumpAndSettle();
      expect(gateway.subscriptionReads, 1);
      expect(find.text('教学通知订阅'), findsOneWidget);
      expect(find.text('来源：教务处'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('news subscription rule opens its live first page', (
    tester,
  ) async {
    final gateway = _NewsCatalogFixtureGateway();
    await _app(tester, gateway, size: const Size(390, 844));
    await tester.ensureVisible(
      find.byKey(const ValueKey('info-open-subscriptions')),
    );
    await tester.tap(find.byKey(const ValueKey('info-open-subscriptions')));
    await tester.pumpAndSettle();
    expect(find.text('教学通知订阅'), findsOneWidget);
    await tester.tap(find.text('查看订阅新闻'));
    await tester.pumpAndSettle();
    expect(gateway.subscriptionPageReads, 1);
    expect(
      find.byKey(const ValueKey('info-subscription-feed-list')),
      findsOneWidget,
    );
    expect(find.text('订阅匹配的校园通知'), findsOneWidget);
    await tester.tap(find.text('返回订阅'));
    await tester.pumpAndSettle();
    expect(find.text('教学通知订阅'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'functional unified card page loads both sections and date range only reloads transactions',
    (tester) async {
      final gateway = FixtureGateway('campus_card');
      await _app(tester, gateway);
      expect(
        find.byKey(const ValueKey('workspace-tab-read_card_transactions')),
        findsNothing,
      );
      expect(gateway.calls['card'], 1);
      expect(gateway.calls['transactions'], 1);
      expect(find.byKey(const ValueKey('card-date-range')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('card-date-range')));
      await tester.pumpAndSettle();
      expect(find.byType(DateRangePickerDialog), findsOneWidget);
      expect(gateway.calls['transactions'], 1);
      await tester.tap(find.byTooltip('关闭').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('最近30天'));
      await tester.pumpAndSettle();
      expect(gateway.calls['transactions'], 2);
      expect(gateway.calls['card'], 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'functional partial capability gating only invokes advertised readers on consolidated pages',
    (tester) async {
      final gateway = FixtureGateway('campus_card')
        ..advertisedCapabilities = ['read_card_transactions'];
      await _app(tester, gateway);
      expect(gateway.calls['card'], isNull);
      expect(gateway.calls['transactions'], 1);
      expect(find.text('账户余额'), findsNothing);
      expect(find.byKey(const ValueKey('card-date-range')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'card dates are readable and cache details open from the toolbar',
    (tester) async {
      final gateway = _SourceAwareFixtureGateway();
      await _app(tester, gateway, size: const Size(390, 844));

      expect(gateway.calls['card-result'], 1);
      expect(gateway.calls['card'], isNull);
      expect(find.textContaining('缓存 · 可能已变化'), findsNothing);
      expect(find.text('2026.01.01'), findsOneWidget);
      expect(find.text('2026.09.19 00:30'), findsOneWidget);
      expect(find.textContaining('T16:'), findsNothing);
      expect(find.text('实时数据'), findsNothing);
      expect(find.text('账户余额'), findsOneWidget);
      await tester.tap(find.byTooltip('数据状态'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('校园卡余额：缓存 · 可能已变化 · 9/19 08:00'),
        findsOneWidget,
      );
      expect(find.textContaining('实时校园卡服务暂不可用，当前显示已验证缓存'), findsOneWidget);
      expect(gateway.calls['card-result'], 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'library cache details stay in the toolbar while areas remain visible',
    (tester) async {
      final gateway = _SourceAwareLibraryFixtureGateway();
      await _app(tester, gateway, size: const Size(390, 844));
      expect(
        find.byKey(const ValueKey('workspace-tab-read_library_areas')),
        findsNothing,
      );

      // The consolidated seat browser loads the source-aware area directory
      // directly and keeps legacy routes unused.
      expect(gateway.calls['areas-result'], 1);
      expect(gateway.calls['areas'], isNull);
      expect(find.textContaining('缓存 · 可能已变化'), findsNothing);
      expect(find.text('北馆三层中文阅览区'), findsWidgets);
      expect(find.text('实时数据'), findsNothing);
      await tester.tap(find.byTooltip('数据状态'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('区域目录：缓存 · 可能已变化 · 9/19 08:00'),
        findsOneWidget,
      );
      expect(find.textContaining('实时图书馆区域服务暂不可用，当前显示已验证缓存'), findsOneWidget);
      expect(gateway.calls['areas-result'], 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'library seat reader follows library, floor, dated section, segment',
    (tester) async {
      final gateway = _HierarchicalLibraryFixtureGateway();
      await _app(tester, gateway, size: const Size(390, 844));
      expect(gateway.calls['areas-result'], 1);
      expect(gateway.calls['floors'], 1);
      expect(gateway.calls['sections'], 1);
      expect(gateway.calls['segments-result'], 1);
      expect(gateway.calls['seats'], 1);
      expect(gateway.queriedArea, BigInt.from(353));
      expect(gateway.queriedSegment, BigInt.from(9001));
      await tester.tap(find.byKey(const ValueKey('library-filter-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('测试图书馆'), findsOneWidget);
      expect(find.text('测试楼层'), findsOneWidget);
      expect(find.text('测试座位分区'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'unknown portal state stays accurate without implementation prose',
    (tester) async {
      final gateway = _UnknownTunetFixtureGateway();
      await _app(tester, gateway, size: const Size(390, 844));
      expect(gateway.calls['network'], 1);
      expect(find.text('TUNet 门户状态未确认'), findsOneWidget);
      expect(find.text('校园网未连接'), findsNothing);
      expect(find.textContaining('不代表已验证 Wi-Fi 的 802.1X 账号'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'functional course search stays local and selected course reaches announcements',
    (tester) async {
      final gateway = FixtureGateway('learn');
      await _app(tester, gateway);
      await tester.enterText(find.byKey(const ValueKey('course-search')), '程序');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('course-master-fixture-c1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('course-master-fixture-c2')),
        findsOneWidget,
      );
      expect(gateway.calls['courses'], 1);
      await tester.tap(find.byKey(const ValueKey('course-master-fixture-c2')));
      await tester.pumpAndSettle();
      expect(find.text('线性代数'), findsNothing);
      expect(gateway.selectedCourse, 'fixture-c2');
      expect(gateway.calls['announcements'], 2);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'functional grade search filters records without re-requesting the backend',
    (tester) async {
      final gateway = FixtureGateway('registrar');
      await _app(tester, gateway);
      expect(
        find.byKey(const ValueKey('workspace-tab-read_exams')),
        findsNothing,
      );
      expect(find.text('近期暂无考试安排'), findsOneWidget);
      expect(gateway.calls['exams'], 1);
      await tester.enterText(find.byKey(const ValueKey('grade-search')), '线性');
      await tester.pumpAndSettle();
      expect(find.text('95'), findsOneWidget);
      expect(find.text('90'), findsNothing);
      expect(gateway.calls['grades'], 1);
      expect(gateway.calls['exams'], 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'functional read errors remain visible without an automatic retry loop',
    (tester) async {
      final gateway = FixtureGateway('campus_card')..failCard = true;
      await _app(tester, gateway);
      await tester.pump(const Duration(seconds: 2));
      expect(gateway.calls['card'], 1);
      expect(find.byType(ServiceActionErrorView), findsOneWidget);
      expect(find.text('数据加载失败'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'functional connection is explicit and returns to the feature not an intro',
    (tester) async {
      final gateway = FixtureGateway('campus_card')
        ..availability = 'requires_service_session';
      await _app(tester, gateway);
      expect(gateway.calls['card'], isNull);
      expect(gateway.calls['connect'], isNull);
      await tester.tap(find.byKey(const ValueKey('workspace-connect')));
      await tester.pumpAndSettle();
      expect(gateway.calls['connect'], 1);
      expect(gateway.calls['card'], 1);
      expect(find.text('账户余额'), findsOneWidget);
      expect(find.byType(ServiceDetailPage), findsNothing);
    },
  );
  testWidgets('functional unadvertised capability never mounts a reader', (
    tester,
  ) async {
    var loads = 0;
    await _size(tester, const Size(390, 844));
    await tester.pumpWidget(
      MaterialApp(
        home: ServiceWorkspacePage(
          serviceId: 'learn',
          loadCatalog: () async => [
            const ServiceItem(
              id: 'learn',
              title: '网络学堂',
              category: ServiceCategory.academics,
              status: ServiceStatus.available,
              availability: 'available',
              capabilities: ['read_schedule'],
            ),
          ],
          connect: (_) async {},
          buildFeature: (_, _, _, _, _) => ServiceActionDialog<int>(
            title: 'reader',
            load: () async {
              loads++;
              return 1;
            },
            contentBuilder: (_, _) => const Text('value'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(loads, 0);
    expect(find.text('当前账户未开放网络学堂'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'functional late completion cannot overwrite a different selected destination',
    (tester) async {
      final first = Completer<int>();
      final destination = ValueNotifier<String>('learn');
      addTearDown(destination.dispose);
      await _size(tester, const Size(800, 700));
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<String>(
            valueListenable: destination,
            builder: (context, serviceId, _) => ServiceWorkspacePage(
              key: ValueKey(serviceId),
              serviceId: serviceId,
              loadCatalog: () async => const [
                ServiceItem(
                  id: 'learn',
                  title: '网络学堂',
                  category: ServiceCategory.academics,
                  status: ServiceStatus.available,
                  availability: 'available',
                  capabilities: ['read_courses'],
                ),
                ServiceItem(
                  id: 'info',
                  title: '校园资讯',
                  category: ServiceCategory.campus,
                  status: ServiceStatus.available,
                  availability: 'available',
                  capabilities: ['read_announcements'],
                ),
              ],
              connect: (_) async {},
              buildFeature: (_, service, feature, _, _) =>
                  ServiceActionDialog<int>(
                    title: feature.title,
                    load: () => service.id == 'learn'
                        ? first.future
                        : Future.value(2),
                    contentBuilder: (_, value) => Text('visible-$value'),
                  ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      destination.value = 'info';
      await tester.pumpAndSettle();
      first.complete(1);
      await tester.pumpAndSettle();
      expect(find.text('visible-2'), findsOneWidget);
      expect(find.text('visible-1'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'functional short viewport and scaled text never overflow the page frame',
    (tester) async {
      await _size(tester, const Size(390, 420));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 420),
              textScaler: TextScaler.linear(1.4),
            ),
            child: const Scaffold(
              body: ServicePageScope(
                child: ServiceFeatureFrame(
                  title: Text('功能页面'),
                  content: SizedBox(
                    width: 900,
                    height: 800,
                    child: Column(
                      children: [
                        Text('查询条件'),
                        Expanded(child: Center(child: Text('查询结果'))),
                      ],
                    ),
                  ),
                  actions: [ServiceCloseButton()],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('关闭'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'functional desktop and mobile page renders are captured with fixture data',
    (tester) async {
      final key = GlobalKey();
      final gateway = FixtureGateway('learn');
      await _app(tester, gateway, screenshot: key);
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final dir = Directory(
          '.local/flutter-functional-pages-20260918/previews',
        )..createSync(recursive: true);
        File(
          '${dir.path}/courses-desktop-fixture.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'functional populated library uses returned selectors and fits a phone',
    (tester) async {
      final gateway = FixtureGateway('library')..populatedLibrary = true;
      await _app(tester, gateway, size: const Size(390, 844));
      // The seat reader follows the returned directory without a query click:
      // the first verified area and its first segment are read automatically.
      expect(gateway.calls['areas'], 1);
      expect(gateway.calls['segments'], 1);
      expect(gateway.calls['seats'], 1);
      expect(gateway.queriedArea, BigInt.from(351));
      expect(gateway.queriedSegment, BigInt.from(9001));
      expect(find.text('北馆 307 号座位'), findsOneWidget);
      // The explicit refresh stays available and performs its own Rust read.
      final refresh = find.byKey(const ValueKey('library-seat-refresh'));
      await tester.ensureVisible(refresh);
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(gateway.calls['seats'], 2);
      expect(gateway.queriedArea, BigInt.from(351));
      expect(gateway.queriedSegment, BigInt.from(9001));
      expect(find.text('北馆 307 号座位'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'functional sidebar courses and schedule are actual independent pages',
    (tester) async {
      final gateway = FixtureGateway('learn');
      await _app(tester, gateway);
      await tester.tap(find.byType(FHeaderAction).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('课程').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('course-search')), findsOneWidget);
      await tester.tap(find.text('课表').first);
      await tester.pumpAndSettle();
      final before = gateway.calls['semester-schedule']!;
      expect(find.text('数据库原理'), findsOneWidget);
      await tester.tap(find.byTooltip('下一周'));
      await tester.pumpAndSettle();
      expect(gateway.calls['semester-schedule'], before);
      expect(find.text('程序设计'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'functional service verification requires user action and returns to data',
    (tester) async {
      final gateway = FixtureGateway('campus_card')
        ..availability = 'requires_service_session'
        ..requireVerification = true;
      await _app(tester, gateway);
      await tester.tap(find.byKey(const ValueKey('workspace-connect')));
      await tester.pumpAndSettle();
      expect(find.text('完成二次验证'), findsOneWidget);
      expect(gateway.calls['send-code'], isNull);
      expect(gateway.calls['verify-code'], isNull);
      await tester.tap(find.text('发送验证码'));
      await tester.pumpAndSettle();
      expect(gateway.calls['send-code'], 1);
      await tester.enterText(find.byType(TextField).last, '123456');
      await tester.tap(find.text('完成验证'));
      await tester.pumpAndSettle();
      expect(gateway.calls['verify-code'], 1);
      expect(gateway.calls['connect'], 1);
      expect(gateway.calls['card'], 1);
      expect(find.text('账户余额'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'functional not-configured page does not pretend another login fixes it',
    (tester) async {
      int reads = 0;
      int connections = 0;
      await _size(tester, const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceWorkspacePage(
            serviceId: 'campus_card',
            loadCatalog: () async => [
              _service(availability: 'not_configured', capabilities: []),
            ],
            connect: (_) async {
              connections++;
            },
            buildFeature: (_, _, _, _, _) {
              reads++;
              return const Text('unexpected');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('我的校园卡尚未配置'), findsOneWidget);
      expect(find.byKey(const ValueKey('workspace-connect')), findsNothing);
      expect(reads, 0);
      expect(connections, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'functional localized mobile and desktop previews use test-only system font',
    (tester) async {
      await _loadPreviewFonts(tester);
      for (final preview in [
        ('learn', const Size(1280, 900), 'courses-desktop-cjk'),
        ('campus_card', const Size(390, 844), 'card-mobile-cjk'),
        ('library', const Size(390, 844), 'library-mobile-cjk'),
      ]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        final key = GlobalKey();
        final gateway = FixtureGateway(preview.$1)..populatedLibrary = true;
        await _app(tester, gateway, size: preview.$2, screenshot: key);
        expect(tester.takeException(), isNull);
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory(
            '.local/flutter-functional-pages-20260918/previews',
          )..createSync(recursive: true);
          File(
            '${dir.path}/${preview.$3}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );

  testWidgets(
    'functional rich fixtures render the service workspaces as data pages',
    (tester) async {
      final targets = [
        ('learn', const Size(1280, 900), 'learn-courses'),
        ('registrar', const Size(1280, 900), 'registrar-unified'),
        ('info', const Size(390, 844), 'info-news'),
        ('library', const Size(390, 844), 'library-seats'),
        ('campus_card', const Size(390, 844), 'card-unified'),
        ('classroom', const Size(1280, 900), 'classroom-state'),
        ('electricity', const Size(390, 844), 'electricity-unified'),
        ('usereg', const Size(390, 844), 'usereg-unified'),
        ('tunet', const Size(390, 844), 'tunet-status'),
      ];

      for (final target in targets) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        final screenshot = GlobalKey();
        final gateway = FixtureGateway(target.$1)
          ..richData = true
          ..populatedLibrary = true;
        await _app(tester, gateway, size: target.$2, screenshot: screenshot);
        if (target.$1 == 'library') {
          final refresh = find.byKey(const ValueKey('library-seat-refresh'));
          await tester.ensureVisible(refresh);
          await tester.tap(refresh);
          await tester.pumpAndSettle();
        }
        if (target.$1 == 'registrar') {
          expect(find.text('数据结构'), findsOneWidget);
          expect(find.text('计算机网络'), findsOneWidget);
          expect(find.byKey(const ValueKey('grade-search')), findsOneWidget);
        }
        if (target.$1 == 'tunet') {
          expect(find.text('verified'), findsNothing);
          expect(find.text('已确认'), findsWidgets);
        }
        if (target.$1 == 'usereg') {
          expect(find.text('12.00'), findsOneWidget);
          expect(find.text('设备 1'), findsOneWidget);
          expect(find.text('账户与套餐'), findsOneWidget);
        }
        if (target.$1 == 'electricity') {
          expect(find.text('¥42.50'), findsOneWidget);
          expect(find.text('success'), findsNothing);
          expect(find.text('¥80.00'), findsOneWidget);
          expect(find.text('2026-09-15 18:20:00'), findsOneWidget);
          expect(find.text('缴费金额走势'), findsOneWidget);
          final listScrollable = find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            find.text('缴费失败'),
            200,
            scrollable: listScrollable,
          );
          await tester.pumpAndSettle();
          expect(find.text('缴费失败'), findsOneWidget);
          expect(find.text('处理中'), findsOneWidget);
          await tester.drag(find.byType(ListView), const Offset(0, -420));
          await tester.pumpAndSettle();
          expect(find.text('缴费成功'), findsNWidgets(2));
          await tester.drag(find.byType(ListView), const Offset(0, 900));
          await tester.pumpAndSettle();
        }
        if (target.$1 == 'classroom') {
          expect(find.textContaining('free'), findsNothing);
          expect(find.text('空闲'), findsWidgets);
          expect(find.text('已占'), findsWidgets);
        }
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
        final boundary =
            screenshot.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final directory = Directory(
            '.local/flutter-functional-pages-20260919/rich-previews',
          )..createSync(recursive: true);
          File(
            '${directory.path}/${target.$3}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );

  testWidgets('electricity history summary uses successful payments only', (
    tester,
  ) async {
    final gateway = FixtureGateway('electricity')..richData = true;
    await _app(tester, gateway, size: const Size(390, 844));
    expect(
      find.byKey(const ValueKey('workspace-tab-read_electricity_history')),
      findsNothing,
    );

    Finder metricCard(String label) => find
        .ancestor(of: find.text(label), matching: find.byType(DecoratedBox))
        .first;

    expect(find.text('¥42.50'), findsOneWidget);
    expect(
      find.descendant(of: metricCard('缴费笔数'), matching: find.text('2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: metricCard('累计金额'), matching: find.text('¥80.00')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: metricCard('最近缴费'),
        matching: find.text('2026-09-15 18:20:00'),
      ),
      findsOneWidget,
    );
    expect(find.text('2 条成功记录'), findsOneWidget);
    final listScrollable = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('处理中'),
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('缴费失败'), findsOneWidget);
    expect(find.text('处理中'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
