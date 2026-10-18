import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/service_catalog_repository.dart';
import 'package:shuimuli/features/services/service_models.dart';
import 'package:shuimuli/src/rust/api/service_catalog.dart' as service_catalog_api;

class _BridgeEntry {
  const _BridgeEntry({
    required this.id,
    required this.category,
    required this.title,
    this.shortDescription,
    this.iconKey,
    this.availability,
    required this.visibleByDefault,
    this.capabilities = const [],
  });

  final String id;
  final String category;
  final String title;
  final String? shortDescription;
  final String? iconKey;
  final String? availability;
  final bool visibleByDefault;
  final List<String> capabilities;
}

class _BridgeCatalog {
  const _BridgeCatalog(this.entries);

  final List<_BridgeEntry> entries;
}

class _BridgeEnvelope {
  const _BridgeEnvelope({required this.status, required this.data});

  final String status;
  final _BridgeCatalog data;
}

void main() {
  test('maps the generated Rust service catalog DTO', () {
    const payload = service_catalog_api.ServiceCatalogDto(
      services: [
        service_catalog_api.ServiceCatalogEntryDto(
          id: 'library',
          category: 'library',
          categoryDisplayNameKey: 'service_category.library',
          presentation: service_catalog_api.ServicePresentationDto(
            displayName: '图书馆',
            displayNameKey: 'service.library.name',
            iconKey: 'local_library',
          ),
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: [
            service_catalog_api.ServiceCapabilityMetadataDto(
              key: 'read_library_areas',
              displayNameKey: 'service_capability.read_library_areas',
              access: 'read',
              authentication: 'identity_and_service_session',
            ),
          ],
        ),
      ],
    );

    final services = ServiceCatalogMapper.fromBridge(payload);

    expect(services.single.id, 'library');
    expect(services.single.title, '图书馆');
    expect(services.single.category, ServiceCategory.library);
    expect(services.single.icon, ServiceIcon.library);
    expect(services.single.statusLabel, '未配置');
  });

  test(
    'retains the proven library socket capability from the bridge catalog',
    () {
      const payload = service_catalog_api.ServiceCatalogDto(
        services: [
          service_catalog_api.ServiceCatalogEntryDto(
            id: 'library',
            category: 'library',
            categoryDisplayNameKey: 'service_category.library',
            presentation: service_catalog_api.ServicePresentationDto(
              displayName: '图书馆',
              displayNameKey: 'service.library.name',
              iconKey: 'local_library',
            ),
            availability: 'available',
            authenticationSource: 'service_session',
            visibleByDefault: true,
            capabilities: [
              service_catalog_api.ServiceCapabilityMetadataDto(
                key: 'read_library_socket_status',
                displayNameKey: 'service_capability.read_library_socket_status',
                access: 'read',
                authentication: 'identity_and_service_session',
              ),
            ],
          ),
        ],
      );

      final service = ServiceCatalogMapper.fromBridge(payload).single;

      expect(service.capabilities, ['read_library_socket_status']);
      expect(
        service.capabilityMetadata.single.authentication,
        'identity_and_service_session',
      );
    },
  );

  test('omits capabilities that have not passed live acceptance', () {
    final services = ServiceCatalogMapper.fromBridge(
      _BridgeCatalog([
        _BridgeEntry(
          id: 'registrar',
          category: 'academic',
          title: '教务系统',
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: const [
            'program_completion',
            'physical_exam_result',
            'assessment_list',
          ],
        ),
        _BridgeEntry(
          id: 'library',
          category: 'library',
          title: '图书馆',
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: const [
            'reserves_search',
            'library_room_catalog',
            'library_room_records',
            'library_reservations',
          ],
        ),
        _BridgeEntry(
          id: 'program',
          category: 'academic',
          title: '培养方案',
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: const ['program_completion'],
        ),
        _BridgeEntry(
          id: 'physical_exam',
          category: 'campus',
          title: '体测',
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: const ['physical_exam_result'],
        ),
        _BridgeEntry(
          id: 'assessment',
          category: 'academic',
          title: '教学评估',
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: const ['assessment_list'],
        ),
        _BridgeEntry(
          id: 'reserves',
          category: 'library',
          title: '教参检索',
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: const ['reserves_search'],
        ),
        _BridgeEntry(
          id: 'library_room',
          category: 'library',
          title: '研读间',
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: const [
            'library_room_catalog',
            'library_room_records',
            'library_reservations',
          ],
        ),
        _BridgeEntry(
          id: 'info',
          category: 'campus',
          title: '校园资讯',
          availability: 'available',
          visibleByDefault: true,
          capabilities: const ['read_announcements'],
        ),
      ]),
    );

    expect(services.map((service) => service.id), ['info']);
    expect(services.single.capabilities, ['read_announcements']);
    expect(
      serviceCatalogTemporarilyHiddenCapabilities,
      containsAll([
        'program_completion',
        'physical_exam_result',
        'assessment_list',
        'reserves_search',
        'library_room_catalog',
        'library_room_records',
        'library_reservations',
      ]),
    );
  });

  test(
    'hidden-only capabilities do not invalidate the live service catalog',
    () {
      final services = ServiceCatalogMapper.fromBridge(
        _BridgeCatalog([
          _BridgeEntry(
            id: 'registrar',
            category: 'academic',
            title: '教务系统',
            availability: 'available',
            visibleByDefault: true,
            capabilities: const ['assessment_list'],
          ),
          _BridgeEntry(
            id: 'library',
            category: 'library',
            title: '图书馆',
            availability: 'available',
            visibleByDefault: true,
            capabilities: const ['library_room_records', 'read_library_areas'],
          ),
          _BridgeEntry(
            id: 'info',
            category: 'campus',
            title: '校园资讯',
            availability: 'available',
            visibleByDefault: true,
            capabilities: const ['read_announcements'],
          ),
        ]),
      );

      expect(services.map((service) => service.id), ['library', 'info']);
      expect(services.first.capabilities, ['read_library_areas']);
      expect(services.last.capabilities, ['read_announcements']);
    },
  );

  test('decodes capability metadata objects from the generated Rust DTO', () {
    const payload = service_catalog_api.ServiceCatalogDto(
      services: [
        service_catalog_api.ServiceCatalogEntryDto(
          id: 'registrar',
          category: 'academic',
          categoryDisplayNameKey: 'service_category.academic',
          presentation: service_catalog_api.ServicePresentationDto(
            displayName: '教务系统',
            displayNameKey: 'service.registrar.name',
            iconKey: 'school',
          ),
          availability: 'available',
          visibleByDefault: true,
          capabilities: [
            service_catalog_api.ServiceCapabilityMetadataDto(
              key: 'read_grades',
              displayNameKey: 'service_capability.read_grades',
              access: 'read',
              authentication: 'identity_and_service_session',
            ),
          ],
        ),
      ],
    );

    final services = ServiceCatalogMapper.fromBridge(payload);

    expect(services.single.capabilities, ['read_grades']);
    expect(services.single.capabilityMetadata, [
      const ServiceCapabilityMetadata(
        key: 'read_grades',
        displayNameKey: 'service_capability.read_grades',
        access: 'read',
        authentication: 'identity_and_service_session',
      ),
    ]);
  });

  test('maps bridge metadata into ServiceItem values', () async {
    final repository = ServiceCatalogRepository(
      loadBridgeCatalog: () async => const _BridgeCatalog([
        _BridgeEntry(
          id: 'tunet',
          category: 'network',
          title: '校园网',
          shortDescription: '连接状态',
          iconKey: 'wifi',
          availability: 'available',
          visibleByDefault: true,
          capabilities: ['read_network_status'],
        ),
        _BridgeEntry(
          id: 'campus_card',
          category: 'campus_card',
          title: '校园卡',
          shortDescription: '账户信息',
          iconKey: 'credit_card',
          availability: 'requires_service_session',
          visibleByDefault: true,
          capabilities: ['read_card_balance'],
        ),
        _BridgeEntry(
          id: 'library',
          category: 'library',
          title: '图书馆',
          shortDescription: '  ',
          iconKey: 'local_library',
          availability: 'not_configured',
          visibleByDefault: true,
          capabilities: ['read_library_areas'],
        ),
      ]),
    );

    final services = await repository.load();

    expect(services, hasLength(3));
    expect(services[0].id, 'tunet');
    expect(services[0].category, ServiceCategory.connectivity);
    expect(services[0].icon, ServiceIcon.wifi);
    expect(services[0].status, ServiceStatus.available);
    expect(services[0].availability, 'available');
    expect(services[0].summary, '连接状态');
    expect(services[0].capabilities, ['read_network_status']);

    expect(services[1].category, ServiceCategory.campus);
    expect(services[1].icon, ServiceIcon.campusCard);
    expect(services[1].status, ServiceStatus.unknown);
    expect(services[1].statusLabel, '需建立服务会话');
    expect(services[1].availability, 'requires_service_session');

    expect(services[2].category, ServiceCategory.library);
    expect(services[2].icon, ServiceIcon.library);
    expect(services[2].statusLabel, '未配置');
    expect(services[2].summary, isNull);
  });

  test('uses runtime availability and hides infrastructure entries', () {
    const payload = service_catalog_api.ServiceCatalogDto(
      services: [
        service_catalog_api.ServiceCatalogEntryDto(
          id: 'identity',
          category: 'identity',
          categoryDisplayNameKey: 'service_category.identity',
          presentation: service_catalog_api.ServicePresentationDto(
            displayName: '统一认证',
            displayNameKey: 'service.identity.name',
            iconKey: 'shield_person',
          ),
          availability: 'available',
          visibleByDefault: false,
          capabilities: [],
        ),
        service_catalog_api.ServiceCatalogEntryDto(
          id: 'info',
          category: 'information',
          categoryDisplayNameKey: 'service_category.information',
          presentation: service_catalog_api.ServicePresentationDto(
            displayName: '信息门户',
            displayNameKey: 'service.info.name',
            iconKey: 'article',
          ),
          availability: 'requires_service_session',
          authenticationSource: 'identity_session',
          visibleByDefault: true,
          capabilities: [
            service_catalog_api.ServiceCapabilityMetadataDto(
              key: 'read_announcements',
              displayNameKey: 'service_capability.read_announcements',
              access: 'read',
              authentication: 'identity_and_service_session',
            ),
          ],
        ),
        service_catalog_api.ServiceCatalogEntryDto(
          id: 'tunet',
          category: 'network',
          categoryDisplayNameKey: 'service_category.network',
          presentation: service_catalog_api.ServicePresentationDto(
            displayName: '校园网',
            displayNameKey: 'service.tunet.name',
            iconKey: 'wifi',
          ),
          availability: 'requires_independent_login',
          authenticationSource: 'independent_login',
          visibleByDefault: true,
          capabilities: [
            service_catalog_api.ServiceCapabilityMetadataDto(
              key: 'read_network_status',
              displayNameKey: 'service_capability.read_network_status',
              access: 'read',
              // The portal status read is a local interface observation, so
              // the engine declares it anonymous; a service session is not
              // what proves it.
              authentication: 'anonymous',
            ),
          ],
        ),
      ],
    );

    final services = ServiceCatalogMapper.fromBridge(payload);

    expect(services.map((service) => service.id), ['info', 'tunet']);
    expect(services[0].statusLabel, '需建立服务会话');
    expect(services[0].authenticationSource, 'identity_session');
    expect(services[1].statusLabel, '需登录服务');
    expect(services[1].authenticationSource, 'independent_login');
  });

  test(
    'does not render unknown or infrastructure entries even if marked visible',
    () {
      const payload = <String, Object?>{
        'services': [
          {
            'id': 'identity',
            'category': 'identity',
            'title': '统一认证',
            'availability': 'available',
            'visibleByDefault': true,
            'capabilities': <Object?>[],
          },
          {
            'id': 'future_service',
            'category': 'other',
            'title': '未来服务',
            'availability': 'available',
            'visibleByDefault': true,
            'capabilities': <Object?>[],
          },
          {
            'id': 'info',
            'category': 'information',
            'title': '信息门户',
            'availability': 'available',
            'visibleByDefault': true,
            'capabilities': ['read_announcements'],
          },
        ],
      };

      final services = ServiceCatalogMapper.fromBridge(payload);

      expect(services.map((service) => service.id), ['info']);
    },
  );

  test('accepts an envelope without changing the UI mapping boundary', () {
    const payload = _BridgeEnvelope(
      status: 'ready',
      data: _BridgeCatalog([
        _BridgeEntry(
          id: 'learn',
          category: 'learning',
          title: '网络学堂',
          iconKey: 'menu_book',
          availability: 'degraded',
          visibleByDefault: true,
          capabilities: ['refresh'],
        ),
      ]),
    );

    final services = ServiceCatalogMapper.fromBridge(payload);

    expect(services.single.category, ServiceCategory.academics);
    expect(services.single.icon, ServiceIcon.library);
    expect(services.single.status, ServiceStatus.degraded);
  });

  test(
    'rejects an empty live catalog instead of treating it as a valid source',
    () async {
      final repository = ServiceCatalogRepository(
        loadBridgeCatalog: () async => const _BridgeCatalog([]),
      );

      await expectLater(
        repository.load(),
        throwsA(
          isA<ServiceCatalogRepositoryException>().having(
            (error) => error.reason,
            'reason',
            ServiceCatalogRepositoryFailure.invalidPayload,
          ),
        ),
      );
    },
  );

  test('rejects an empty mapped catalog before it can reach the UI', () {
    const payload = service_catalog_api.ServiceCatalogDto(services: []);

    expect(
      () => ServiceCatalogMapper.fromBridge(payload),
      throwsA(
        isA<ServiceCatalogRepositoryException>().having(
          (error) => error.reason,
          'reason',
          ServiceCatalogRepositoryFailure.invalidPayload,
        ),
      ),
    );
  });

  test('rejects a non-ready catalog envelope', () {
    const payload = _BridgeEnvelope(
      status: 'loading',
      data: _BridgeCatalog([]),
    );

    expect(
      () => ServiceCatalogMapper.fromBridge(payload),
      throwsA(
        isA<ServiceCatalogRepositoryException>().having(
          (error) => error.reason,
          'reason',
          ServiceCatalogRepositoryFailure.invalidPayload,
        ),
      ),
    );
  });

  test('rejects a catalog containing only hidden infrastructure entries', () {
    const payload = <String, Object?>{
      'services': [
        {
          'id': 'identity',
          'category': 'identity',
          'title': '统一认证',
          'availability': 'available',
          'visibleByDefault': false,
          'capabilities': <Object?>[],
        },
      ],
    };

    expect(
      () => ServiceCatalogMapper.fromBridge(payload),
      throwsA(
        isA<ServiceCatalogRepositoryException>().having(
          (error) => error.reason,
          'reason',
          ServiceCatalogRepositoryFailure.invalidPayload,
        ),
      ),
    );
  });

  test('rejects a visible service without any real capabilities', () {
    const payload = <String, Object?>{
      'services': [
        {
          'id': 'learn',
          'category': 'learning',
          'title': '网络学堂',
          'availability': 'available',
          'visibleByDefault': true,
          'capabilities': <Object?>[],
        },
      ],
    };

    expect(
      () => ServiceCatalogMapper.fromBridge(payload),
      throwsA(
        isA<ServiceCatalogRepositoryException>().having(
          (error) => error.reason,
          'reason',
          ServiceCatalogRepositoryFailure.invalidEntry,
        ),
      ),
    );
  });

  test('turns bridge failures into a stable repository error', () async {
    final repository = ServiceCatalogRepository(
      loadBridgeCatalog: () async => throw StateError('transport detail'),
    );

    await expectLater(
      repository.load(),
      throwsA(
        isA<ServiceCatalogRepositoryException>().having(
          (error) => error.reason,
          'reason',
          ServiceCatalogRepositoryFailure.source,
        ),
      ),
    );
  });

  test('rejects malformed catalog entries instead of inventing a card', () {
    const payload = <String, Object?>{
      'entries': [
        {'id': 'missing-title', 'category': 'network'},
      ],
    };

    expect(
      () => ServiceCatalogMapper.fromBridge(payload),
      throwsA(
        isA<ServiceCatalogRepositoryException>().having(
          (error) => error.reason,
          'reason',
          ServiceCatalogRepositoryFailure.invalidEntry,
        ),
      ),
    );
  });

  test('rejects entries without runtime availability proof', () {
    const payload = <String, Object?>{
      'entries': [
        {
          'id': 'unverified',
          'category': 'network',
          'title': '未确认服务',
          'capabilities': <Object?>[],
        },
      ],
    };

    expect(
      () => ServiceCatalogMapper.fromBridge(payload),
      throwsA(
        isA<ServiceCatalogRepositoryException>().having(
          (error) => error.reason,
          'reason',
          ServiceCatalogRepositoryFailure.invalidEntry,
        ),
      ),
    );
  });

  test(
    'rejects an unknown availability value instead of showing a false state',
    () {
      const payload = <String, Object?>{
        'entries': [
          {
            'id': 'info',
            'category': 'information',
            'title': '信息门户',
            'availability': 'maybe_available',
            'visibleByDefault': true,
            'capabilities': ['read_announcements'],
          },
        ],
      };

      expect(
        () => ServiceCatalogMapper.fromBridge(payload),
        throwsA(
          isA<ServiceCatalogRepositoryException>().having(
            (error) => error.reason,
            'reason',
            ServiceCatalogRepositoryFailure.invalidEntry,
          ),
        ),
      );
    },
  );

  test('rejects capability entries without a stable key', () {
    const payload = <String, Object?>{
      'entries': [
        {
          'id': 'info',
          'category': 'information',
          'title': '信息门户',
          'availability': 'requires_service_session',
          'visibleByDefault': true,
          'capabilities': [null],
        },
      ],
    };

    expect(
      () => ServiceCatalogMapper.fromBridge(payload),
      throwsA(
        isA<ServiceCatalogRepositoryException>().having(
          (error) => error.reason,
          'reason',
          ServiceCatalogRepositoryFailure.invalidEntry,
        ),
      ),
    );
  });

  test(
    'rejects generated capabilities whose policy tuple disagrees with Rust',
    () {
      const payload = service_catalog_api.ServiceCatalogDto(
        services: [
          service_catalog_api.ServiceCatalogEntryDto(
            id: 'info',
            category: 'information',
            categoryDisplayNameKey: 'service_category.information',
            presentation: service_catalog_api.ServicePresentationDto(
              displayName: '信息门户',
              displayNameKey: 'service.info.name',
              iconKey: 'article',
            ),
            availability: 'available',
            authenticationSource: 'service_session',
            visibleByDefault: true,
            capabilities: [
              service_catalog_api.ServiceCapabilityMetadataDto(
                key: 'read_announcements',
                displayNameKey: 'service_capability.read_announcements',
                access: 'action',
                authentication: 'anonymous',
              ),
            ],
          ),
        ],
      );

      expect(
        () => ServiceCatalogMapper.fromBridge(payload),
        throwsA(
          isA<ServiceCatalogRepositoryException>().having(
            (error) => error.reason,
            'reason',
            ServiceCatalogRepositoryFailure.invalidEntry,
          ),
        ),
      );
    },
  );

  test('rejects duplicate catalog IDs even when one duplicate is hidden', () {
    const payload = <String, Object?>{
      'services': [
        {
          'id': 'identity',
          'category': 'identity',
          'title': '统一认证',
          'availability': 'available',
          'visibleByDefault': false,
          'capabilities': <Object?>[],
        },
        {
          'id': 'identity',
          'category': 'identity',
          'title': '统一认证副本',
          'availability': 'available',
          'visibleByDefault': false,
          'capabilities': <Object?>[],
        },
        {
          'id': 'info',
          'category': 'information',
          'title': '信息门户',
          'availability': 'available',
          'visibleByDefault': true,
          'capabilities': ['read_announcements'],
        },
      ],
    };

    expect(
      () => ServiceCatalogMapper.fromBridge(payload),
      throwsA(
        isA<ServiceCatalogRepositoryException>().having(
          (error) => error.reason,
          'reason',
          ServiceCatalogRepositoryFailure.invalidEntry,
        ),
      ),
    );
  });
}
