import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/features/services/service_detail_mapping.dart';
import 'package:thudo/features/services/service_models.dart';

void main() {
  const mapper = ServiceDetailMapper();

  test('maps explicit capabilities into concise sections and actions', () {
    const service = ServiceItem(
      id: 'registrar',
      title: '教务系统',
      summary: '课程与成绩',
      category: ServiceCategory.administration,
      status: ServiceStatus.available,
      capabilities: ['read_grades', 'read_grades', 'unknown_future_capability'],
    );

    final data = mapper.map(service);
    final features = _section(data, '可用功能');

    expect(data.description, '课程与成绩');
    expect(data.updatedLabel, isNull);
    expect(features.entries.map((entry) => entry.label), ['成绩']);
    expect(features.entries.first.value, '只读 · 需统一认证与服务会话');
    expect(data.actions.map((action) => action.id), ['read_grades']);
    expect(data.actions.every((action) => action.enabled), isTrue);
  });

  test('uses Rust owner metadata for the shared-session refresh action', () {
    const service = ServiceItem(
      id: 'info',
      title: '信息门户',
      category: ServiceCategory.other,
      status: ServiceStatus.available,
      authenticationSource: 'service_session',
      capabilities: ['refresh'],
      capabilityMetadata: [
        ServiceCapabilityMetadata(
          key: 'refresh',
          displayNameKey: 'service_capability.refresh',
          access: 'action',
          authentication: 'identity_and_service_session',
        ),
      ],
    );

    final data = mapper.map(service);

    expect(_section(data, '可用功能').entries.single.value, '操作 · 需统一认证与服务会话');
    expect(data.actions.single.id, 'refresh');
  });

  test('uses the owner-specific refresh fallback for key-only fixtures', () {
    final data = mapper.map(
      const ServiceItem(
        id: 'library',
        title: '图书馆',
        category: ServiceCategory.library,
        status: ServiceStatus.available,
        capabilities: ['refresh'],
      ),
    );

    expect(_section(data, '可用功能').entries.single.value, '操作 · 需统一认证与服务会话');
  });

  test('maps the library seat capability to its real action', () {
    const service = ServiceItem(
      id: 'library',
      title: '图书馆',
      category: ServiceCategory.library,
      status: ServiceStatus.available,
      capabilities: ['read_library_seats', 'read_library_socket_status'],
    );

    final data = mapper.map(service);

    expect(data.actions.map((action) => action.id), ['read_library_seats']);
    expect(_section(data, '可用功能').entries.single.label, '座位信息');
    expect(_section(data, '可用功能').entries.single.value, '只读 · 需统一认证与服务会话');
  });

  test('does not invent capabilities when the bridge omits them', () {
    const service = ServiceItem(
      id: 'library',
      title: '图书馆',
      category: ServiceCategory.library,
      status: ServiceStatus.unknown,
      statusLabel: '未配置',
    );

    final data = serviceDetailDataFor(service);

    expect(data.sections.where((section) => section.title == '可用功能'), isEmpty);
    expect(_section(data, '使用条件').entries.single.value, '尚未配置');
    expect(data.actions, isEmpty);
    expect(data.updatedLabel, isNull);
  });

  test('filters a capability that belongs to a different standard service', () {
    const service = ServiceItem(
      id: 'library',
      title: '图书馆',
      category: ServiceCategory.library,
      status: ServiceStatus.available,
      capabilities: ['read_grades', 'read_library_seats'],
    );

    final data = mapper.map(service);

    expect(data.actions.map((action) => action.id), ['read_library_seats']);
    expect(_section(data, '可用功能').entries.map((entry) => entry.label), [
      '座位信息',
    ]);
  });

  test('does not expose capabilities without a live Rust proof', () {
    final learn = mapper.map(
      const ServiceItem(
        id: 'learn',
        title: '网络学堂',
        category: ServiceCategory.academics,
        status: ServiceStatus.available,
        capabilities: ['read_assignments', 'read_courses'],
      ),
    );
    final registrar = mapper.map(
      const ServiceItem(
        id: 'registrar',
        title: '教务系统',
        category: ServiceCategory.administration,
        status: ServiceStatus.available,
        capabilities: ['read_courses', 'read_schedule', 'read_grades'],
      ),
    );

    expect(learn.actions.map((action) => action.id), ['read_courses']);
    expect(registrar.actions.map((action) => action.id), ['read_grades']);
  });

  test('maps every standard catalog capability to a concrete action', () {
    for (final entry in standardServiceCapabilityMatrix.entries) {
      final service = ServiceItem(
        id: entry.key,
        title: entry.key,
        category: ServiceCategory.other,
        status: ServiceStatus.available,
        capabilities: entry.value,
      );

      final data = mapper.map(service);

      final expectedActions = entry.key == 'library'
          ? const ['refresh', 'read_library_seats']
          : entry.value;
      expect(
        data.actions.map((action) => action.id).toList(),
        expectedActions,
        reason: 'missing action for ${entry.key}',
      );
    }
  });

  test('status gates service actions while exposing a login callback', () {
    const service = ServiceItem(
      id: 'learn',
      title: '网络学堂',
      category: ServiceCategory.academics,
      status: ServiceStatus.unknown,
      statusLabel: '需登录',
      capabilities: ['read_courses', 'read_schedule'],
    );

    final data = mapper.map(service);

    expect(_section(data, '使用条件').entries.single.value, '需要登录');
    expect(data.actions.map((action) => action.id), ['authenticate']);
    expect(data.actions.single.enabled, isTrue);
    expect(data.actions.single.label, '登录');
  });

  test('does not create a login action for an unknown service status', () {
    const service = ServiceItem(
      id: 'future_service',
      title: '未来服务',
      category: ServiceCategory.other,
      status: ServiceStatus.unknown,
      statusLabel: '需登录服务',
    );

    expect(mapper.map(service).actions, isEmpty);
  });

  test('does not turn omitted Rust enum capabilities into UI actions', () {
    const omittedByRustCatalog = [
      'browse_portal',
      'manage_trusted_devices',
      'search_library',
      'read_library_account',
      'read_library_loans',
      'read_library_fines',
    ];
    expect(
      rustCapabilitiesOmittedByStandardCatalog,
      containsAll(omittedByRustCatalog),
    );

    for (final capability in omittedByRustCatalog) {
      final data = mapper.map(
        ServiceItem(
          id: 'library',
          title: '图书馆',
          category: ServiceCategory.library,
          status: ServiceStatus.available,
          capabilities: [capability],
        ),
      );
      expect(data.actions, isEmpty, reason: capability);
      expect(
        data.sections.where((section) => section.title == '可用功能'),
        isEmpty,
      );
    }
  });

  test('shared identity services receive the primary login action', () {
    for (final serviceId in const [
      'identity',
      'learn',
      'registrar',
      'info',
      'classroom',
      'electricity',
      'library',
      'campus_card',
    ]) {
      final data = mapper.map(
        ServiceItem(
          id: serviceId,
          title: serviceId,
          category: ServiceCategory.other,
          availability: 'requires_authentication',
          capabilities: const [],
        ),
      );
      expect(data.actions.map((action) => action.id), ['authenticate']);
    }
  });

  test('shared identity services receive the second-factor action', () {
    for (final serviceId in const [
      'identity',
      'learn',
      'registrar',
      'info',
      'classroom',
      'electricity',
      'library',
      'campus_card',
    ]) {
      final data = mapper.map(
        ServiceItem(
          id: serviceId,
          title: serviceId,
          category: ServiceCategory.other,
          availability: 'requires_second_factor',
        ),
      );
      expect(
        data.actions.map((action) => action.id),
        ['second_factor'],
        reason: '$serviceId must offer the second-factor action',
      );
    }
  });

  test('offers shared-session and independent-login actions explicitly', () {
    const info = ServiceItem(
      id: 'info',
      title: '信息门户',
      category: ServiceCategory.other,
      status: ServiceStatus.unknown,
      statusLabel: '需建立服务会话',
      authenticationSource: 'identity_session',
    );
    const tunet = ServiceItem(
      id: 'tunet',
      title: '校园网',
      category: ServiceCategory.connectivity,
      status: ServiceStatus.unknown,
      statusLabel: '需登录服务',
      authenticationSource: 'independent_login',
    );

    final infoData = mapper.map(info);
    final tunetData = mapper.map(tunet);

    expect(infoData.actions.single.id, 'establish_identity_session');
    expect(infoData.actions.single.label, '使用统一认证建立会话');
    expect(tunetData.actions.single.id, 'login_service');
    expect(tunetData.actions.single.label, '登录校园网');
    expect(_section(infoData, '使用条件').entries.map((entry) => entry.value), [
      '需要建立服务会话',
      '复用统一认证',
    ]);
  });

  test('gates every shared-session service on the identity-session action', () {
    for (final serviceId in const [
      'learn',
      'registrar',
      'info',
      'classroom',
      'electricity',
      'library',
      'campus_card',
    ]) {
      final data = mapper.map(
        ServiceItem(
          id: serviceId,
          title: serviceId,
          category: ServiceCategory.other,
          status: ServiceStatus.unknown,
          availability: 'requires_service_session',
          authenticationSource: 'service_session',
        ),
      );

      expect(
        data.actions.map((action) => action.id),
        ['establish_identity_session'],
        reason: '$serviceId must offer the shared-session action',
      );
      expect(
        _section(data, '使用条件').entries.map((entry) => entry.value),
        ['需要建立服务会话', '复用统一认证'],
        reason: '$serviceId must describe the shared identity boundary',
      );
    }
  });

  test('uses the Rust availability value for service-session gating', () {
    const library = ServiceItem(
      id: 'library',
      title: '图书馆',
      category: ServiceCategory.library,
      status: ServiceStatus.unknown,
      // This deliberately disagrees with the old localized fallback. The
      // lossless wire value is authoritative for a generated catalog entry.
      statusLabel: '未配置',
      availability: 'requires_service_session',
      authenticationSource: 'service_session',
    );

    final data = mapper.map(library);

    expect(data.actions.single.id, 'establish_identity_session');
    expect(_section(data, '使用条件').entries.map((entry) => entry.value), [
      '需要建立服务会话',
      '复用统一认证',
    ]);
  });

  test(
    'normalizes namespaced capability keys without exposing raw metadata',
    () {
      const service = ServiceItem(
        title: '自定义服务',
        category: ServiceCategory.administration,
        id: 'registrar',
        status: ServiceStatus.available,
        capabilities: ['ServiceCapability.ReadGrades', 'readExams'],
      );

      final data = mapper.map(service);

      expect(_section(data, '可用功能').entries.map((entry) => entry.label), [
        '成绩',
        '考试安排',
      ]);
      expect(data.sections.join(' '), isNot(contains('ServiceCapability')));
      expect(data.actions.map((action) => action.label), ['查看成绩', '查看考试安排']);
    },
  );
}

ServiceDetailSection _section(ServiceDetailData data, String title) {
  return data.sections.singleWhere((section) => section.title == title);
}
