import 'package:flutter/foundation.dart';

import 'package:thudo/features/services/service_models.dart';

/// The generated FRB function is injected at the application boundary.
///
/// Keeping the generated type out of this file limits bridge names to the
/// composition layer. A generated `Future<ServiceCatalogDto>` function is
/// assignable to this callback, or can be wrapped in a one-line closure when
/// it has arguments.
typedef ServiceCatalogBridgeLoader = Future<Object?> Function();

enum ServiceCatalogRepositoryFailure { source, invalidPayload, invalidEntry }

/// Recent live acceptance failed these endpoint families. They stay out of the
/// UI even if a newer or stale Rust catalog advertises them by mistake.
const serviceCatalogTemporarilyHiddenCapabilities = <String>{
  'program_completion',
  'physical_exam_result',
  'assessment_list',
  'reserves_search',
  'library_room_catalog',
  'library_room_records',
  'library_reservations',
};

/// Capability keys that the current runtime is allowed to advertise after a
/// matching response proof. The Rust catalog is authoritative for the live
/// list; this copy is a Dart safety boundary for stale payloads and hand-built
/// bridge fixtures.
const serviceCatalogAdvertisedCapabilityMatrix = <String, List<String>>{
  'identity': ['authenticate'],
  'learn': [
    'refresh',
    'read_courses',
    'read_term_calendar',
    'read_school_calendar',
    'read_schedule',
    'read_announcements',
  ],
  'registrar': ['refresh', 'read_grades', 'read_exams'],
  'grades': ['refresh', 'read_grades'],
  'exams': ['refresh', 'read_exams'],
  'info': ['refresh', 'read_announcements'],
  'classroom': ['refresh', 'read_classroom_availability'],
  'electricity': [
    'refresh',
    'read_electricity_remainder',
    'read_electricity_history',
  ],
  'usereg': [
    'refresh',
    'read_network_account',
    'read_network_balance',
    'manage_online_devices',
  ],
  'tunet': [
    'refresh',
    'read_network_status',
    'connect_network',
    'disconnect_network',
  ],
  'library': [
    'refresh',
    'read_library_areas',
    'read_library_seats',
    'read_library_socket_status',
  ],
  'campus_card': ['refresh', 'read_card_balance', 'read_card_transactions'],
};

/// The access and authentication tuple that Rust must attach to each live
/// capability.  Capability keys alone are not enough to drive an action: a
/// stale or malformed bridge payload must not be allowed to relabel a
/// service-session operation as anonymous, or a read as a write.
///
/// The two values in each list are `[access, authentication]`.  String
/// capability fixtures used by older Dart tests intentionally bypass this
/// metadata check; generated Rust DTOs always carry the tuple and are checked
/// against this table.
const serviceCatalogCapabilityPresentationMatrix =
    <String, Map<String, List<String>>>{
      'identity': {
        'authenticate': ['action', 'anonymous'],
      },
      'learn': {
        'refresh': ['action', 'identity_and_service_session'],
        'read_courses': ['read', 'identity_and_service_session'],
        'read_term_calendar': ['read', 'identity_and_service_session'],
        'read_school_calendar': ['read', 'identity_and_service_session'],
        'read_schedule': ['read', 'identity_and_service_session'],
        'read_announcements': ['read', 'identity_and_service_session'],
      },
      'registrar': {
        'refresh': ['action', 'identity_and_service_session'],
        'read_grades': ['read', 'identity_and_service_session'],
        'read_exams': ['read', 'identity_and_service_session'],
      },
      'grades': {
        'refresh': ['action', 'identity_and_service_session'],
        'read_grades': ['read', 'identity_and_service_session'],
      },
      'exams': {
        'refresh': ['action', 'identity_and_service_session'],
        'read_exams': ['read', 'identity_and_service_session'],
      },
      'info': {
        'refresh': ['action', 'identity_and_service_session'],
        'read_announcements': ['read', 'identity_and_service_session'],
      },
      'classroom': {
        'refresh': ['action', 'identity_and_service_session'],
        'read_classroom_availability': ['read', 'identity_and_service_session'],
      },
      'electricity': {
        'refresh': ['action', 'identity_and_service_session'],
        'read_electricity_remainder': ['read', 'identity_and_service_session'],
        'read_electricity_history': ['read', 'identity_and_service_session'],
      },
      'usereg': {
        'refresh': ['action', 'service_session'],
        'read_network_account': ['read', 'service_session'],
        'read_network_balance': ['read', 'service_session'],
        'manage_online_devices': ['write', 'service_session'],
      },
      'tunet': {
        'refresh': ['action', 'local_network_context'],
        'read_network_status': ['read', 'anonymous'],
        'connect_network': ['action', 'anonymous'],
        'disconnect_network': ['action', 'local_network_context'],
      },
      'library': {
        'refresh': ['action', 'identity_and_service_session'],
        'read_library_areas': ['read', 'identity_and_service_session'],
        'read_library_seats': ['read', 'identity_and_service_session'],
        'read_library_socket_status': ['read', 'identity_and_service_session'],
      },
      'campus_card': {
        'refresh': ['action', 'identity_and_service_session'],
        'read_card_balance': ['read', 'identity_and_service_session'],
        'read_card_transactions': ['read', 'identity_and_service_session'],
      },
    };

/// Safe proof labels paired with each advertised capability. These labels are
/// policy keys, not cookies, tickets, CSRF values, or endpoint details.
const serviceCatalogCapabilityProofMatrix = <String, Map<String, String>>{
  'identity': {'authenticate': 'identity_authentication'},
  'learn': {
    'refresh': 'learn_service_session',
    'read_courses': 'learn_service_session',
    'read_term_calendar': 'learn_service_session',
    'read_school_calendar': 'learn_service_session',
    'read_schedule': 'overview_resolver',
    'read_announcements': 'learn_service_session',
  },
  'registrar': {
    'refresh': 'registrar_service_session',
    'read_grades': 'registrar_grades_session',
    'read_exams': 'registrar_exam_session',
  },
  'grades': {
    'refresh': 'registrar_service_session',
    'read_grades': 'registrar_grades_session',
  },
  'exams': {
    'refresh': 'registrar_service_session',
    'read_exams': 'registrar_exam_session',
  },
  'info': {
    'refresh': 'info_service_session',
    'read_announcements': 'info_service_session',
  },
  'classroom': {
    'refresh': 'classroom_service_session',
    'read_classroom_availability': 'classroom_service_session',
  },
  'electricity': {
    'refresh': 'electricity_service_session',
    'read_electricity_remainder': 'electricity_service_session',
    'read_electricity_history': 'electricity_service_session',
  },
  'usereg': {
    'refresh': 'usereg_service_session',
    'read_network_account': 'usereg_service_session',
    'read_network_balance': 'usereg_service_session',
    'manage_online_devices': 'usereg_service_session',
  },
  'tunet': {
    'refresh': 'tunet_local_status',
    'read_network_status': 'tunet_local_status',
    'connect_network': 'tunet_connect_action',
    'disconnect_network': 'tunet_connection_target',
  },
  'library': {
    'refresh': 'library_service_session',
    'read_library_areas': 'library_service_session',
    'read_library_seats': 'library_service_session',
    'read_library_socket_status': 'library_service_session',
  },
  'campus_card': {
    'refresh': 'campus_card_service_session',
    'read_card_balance': 'campus_card_service_session',
    'read_card_transactions': 'campus_card_service_session',
  },
};

/// Product action routes paired with the same capability contract. The
/// application action ID remains the capability key; this map documents the
/// concrete handler that may be reached after the proof is present.
const serviceCatalogCapabilityRouteMatrix = <String, Map<String, String>>{
  'identity': {'authenticate': 'authenticate'},
  'learn': {
    'refresh': 'refresh',
    'read_courses': 'learn_courses',
    'read_term_calendar': 'learn_calendar',
    'read_school_calendar': 'school_calendar',
    'read_schedule': 'overview',
    'read_announcements': 'learn_announcements',
  },
  'registrar': {
    'refresh': 'refresh',
    'read_grades': 'grades',
    'read_exams': 'exams',
  },
  'grades': {
    'refresh': 'refresh',
    'read_grades': 'grades',
  },
  'exams': {
    'refresh': 'refresh',
    'read_exams': 'exams',
  },
  'info': {'refresh': 'refresh', 'read_announcements': 'info_news'},
  'classroom': {
    'refresh': 'refresh',
    'read_classroom_availability': 'classroom',
  },
  'electricity': {
    'refresh': 'refresh',
    'read_electricity_remainder': 'electricity_remainder',
    'read_electricity_history': 'electricity_history',
  },
  'usereg': {
    'refresh': 'refresh',
    'read_network_account': 'usereg_account',
    'read_network_balance': 'usereg_balance',
    'manage_online_devices': 'usereg_devices',
  },
  'tunet': {
    'refresh': 'refresh',
    'read_network_status': 'tunet_status',
    'connect_network': 'tunet_login',
    'disconnect_network': 'tunet_disconnect',
  },
  'library': {
    'refresh': 'refresh',
    'read_library_areas': 'library_areas',
    'read_library_seats': 'library_seats',
    'read_library_socket_status': 'library_socket_status',
  },
  'campus_card': {
    'refresh': 'refresh',
    'read_card_balance': 'card_balance',
    'read_card_transactions': 'card_transactions',
  },
};

/// A todos source needs its own proof. The current RuntimeServiceProofs has no
/// such proof, so this capability is intentionally absent from the advertised
/// matrix even when the shared Learn session is authenticated.
const serviceCatalogCapabilitiesSuppressedWithoutProof =
    <String, Map<String, String>>{
      'learn': {'read_assignments': 'learn_todos_session'},
    };

/// Executable invariant for the proof/route tables. This is called through a
/// debug assertion by the decoder, so Dart tests fail if a capability is
/// added to the advertised matrix without both a proof label and a route.
bool serviceCatalogCapabilityContractsAreConsistent() {
  final learnCapabilities = serviceCatalogAdvertisedCapabilityMatrix['learn'];
  if (learnCapabilities == null ||
      learnCapabilities.contains('read_assignments')) {
    return false;
  }

  for (final entry in serviceCatalogAdvertisedCapabilityMatrix.entries) {
    final proofs = serviceCatalogCapabilityProofMatrix[entry.key];
    final routes = serviceCatalogCapabilityRouteMatrix[entry.key];
    final presentation = serviceCatalogCapabilityPresentationMatrix[entry.key];
    if (proofs == null || routes == null) {
      return false;
    }
    if (presentation == null || presentation.length != entry.value.length) {
      return false;
    }
    for (final capability in entry.value) {
      final tuple = presentation[capability];
      if (!proofs.containsKey(capability) ||
          !routes.containsKey(capability) ||
          tuple == null ||
          tuple.length != 2 ||
          !_validCapabilityAccess(tuple[0]) ||
          !_validCapabilityAuthentication(tuple[1])) {
        return false;
      }
    }
  }

  final suppressedTodos =
      serviceCatalogCapabilitiesSuppressedWithoutProof['learn']?['read_assignments'];
  return suppressedTodos == 'learn_todos_session';
}

class ServiceCatalogRepositoryException implements Exception {
  const ServiceCatalogRepositoryException(this.reason);

  final ServiceCatalogRepositoryFailure reason;

  String get userMessage => '服务暂时无法显示';

  @override
  String toString() => 'ServiceCatalogRepositoryException($reason)';
}

/// A small normalized shape used only inside the bridge adapter.
///
/// It mirrors the safe metadata expected from Rust without importing a
/// generated DTO. The UI receives [ServiceItem] instances instead.
@immutable
class ServiceCatalogEntrySnapshot {
  const ServiceCatalogEntrySnapshot({
    required this.id,
    required this.category,
    required this.title,
    this.shortDescription,
    this.iconKey,
    required this.availability,
    required this.authenticationSource,
    required this.visibleByDefault,
    required this.capabilities,
    this.capabilityMetadata = const [],
  });

  final String id;
  final String category;
  final String title;
  final String? shortDescription;
  final String? iconKey;
  final String availability;
  final String authenticationSource;
  final bool visibleByDefault;
  final List<String> capabilities;
  final List<ServiceCapabilityMetadata> capabilityMetadata;
}

/// Reads the stable fields from the generated FRB DTO at one isolated edge.
///
/// The current Rust DTO calls its top-level list `services`; `entries` and the
/// small envelope variants remain accepted for map-shaped test fixtures and
/// future composition layers. The decoder accepts both generated objects and
/// map-shaped fixtures without making the view model depend on FRB types.
class ServiceCatalogBridgeDecoder {
  const ServiceCatalogBridgeDecoder();

  List<ServiceCatalogEntrySnapshot> decode(Object? payload) {
    assert(serviceCatalogCapabilityContractsAreConsistent());
    try {
      final catalog = _catalogPayload(payload);
      final entries = _entries(catalog);
      return entries.map(_decodeEntry).toList(growable: false);
    } on ServiceCatalogRepositoryException {
      rethrow;
    } on Object {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidPayload,
      );
    }
  }

  Object _catalogPayload(Object? payload) {
    if (payload == null) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidPayload,
      );
    }
    if (payload is Iterable<Object?>) {
      return payload;
    }

    final rawStatus = _property(payload, 'status');
    final status = _wireValue(rawStatus);
    if (rawStatus != null && status != 'ready') {
      if (status == 'error') {
        throw const ServiceCatalogRepositoryException(
          ServiceCatalogRepositoryFailure.source,
        );
      }
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidPayload,
      );
    }

    final rawError = _property(payload, 'error');
    if (rawError != null) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.source,
      );
    }

    if (_property(payload, 'services') is Iterable ||
        _property(payload, 'entries') is Iterable) {
      return payload;
    }

    for (final field in const ['catalog', 'data', 'value']) {
      final nested = _property(payload, field);
      if (nested != null) {
        // Validate every envelope layer. Otherwise an outer `ready` wrapper
        // could hide an inner error state and still reach the UI as data.
        return _catalogPayload(nested);
      }
    }

    return payload;
  }

  Iterable<Object?> _entries(Object payload) {
    if (payload is Iterable<Object?>) {
      return payload;
    }
    final entries = _firstNonNull([
      _property(payload, 'services'),
      _property(payload, 'entries'),
    ]);
    if (entries is Iterable) {
      return entries.cast<Object?>();
    }
    throw const ServiceCatalogRepositoryException(
      ServiceCatalogRepositoryFailure.invalidPayload,
    );
  }

  ServiceCatalogEntrySnapshot _decodeEntry(Object? value) {
    if (value == null) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidEntry,
      );
    }

    final presentation = _property(value, 'presentation');
    final id = _requiredText(_property(value, 'id'));
    final category = _requiredText(_property(value, 'category'));
    final title = _text(
      _firstNonNull([
        _property(value, 'title'),
        _property(value, 'displayName'),
        if (presentation != null) _property(presentation, 'displayName'),
      ]),
    );
    if (title == null) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidEntry,
      );
    }

    final shortDescription = _text(
      _firstNonNull([
        _property(value, 'shortDescription'),
        _property(value, 'short_description'),
        _property(value, 'description'),
      ]),
    );
    final iconKey = _text(
      _firstNonNull([
        _property(value, 'iconKey'),
        _property(value, 'icon_key'),
        if (presentation != null) _property(presentation, 'iconKey'),
        if (presentation != null) _property(presentation, 'icon_key'),
      ]),
    );
    final availability = _wireValue(
      _firstNonNull([
        _property(value, 'availability'),
        _property(value, 'defaultAvailability'),
        _property(value, 'default_availability'),
      ]),
    );
    if (availability == null || !_validServiceAvailability(availability)) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidEntry,
      );
    }
    final authenticationSource =
        _wireValue(
          _firstNonNull([
            _property(value, 'authenticationSource'),
            _property(value, 'authentication_source'),
          ]),
        ) ??
        'unknown';
    final visibleByDefault = _boolean(
      _firstNonNull([
        _property(value, 'visibleByDefault'),
        _property(value, 'visible_by_default'),
      ]),
    );
    if (visibleByDefault == null) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidEntry,
      );
    }

    final rawCapabilities = _property(value, 'capabilities');
    if (rawCapabilities == null) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidEntry,
      );
    }

    final decodedCapabilities = _capabilities(rawCapabilities, serviceId: id);
    final capabilityMetadata = decodedCapabilities
        .where((capability) => _isAdvertisedCapability(id, capability.key))
        .toList(growable: false);
    final onlyTemporarilyHiddenCapabilities =
        decodedCapabilities.isNotEmpty &&
        decodedCapabilities.every(
          (capability) => serviceCatalogTemporarilyHiddenCapabilities.contains(
            capability.key,
          ),
        );
    if (capabilityMetadata.isEmpty &&
        !onlyTemporarilyHiddenCapabilities &&
        visibleByDefault &&
        standardVisibleCatalogServiceIds.contains(id) &&
        _availabilityRequiresCapabilityProof(availability)) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidEntry,
      );
    }
    if (availability == 'load_on_demand' &&
        (!const {
              'learn',
              'registrar',
              'info',
              'library',
              'classroom',
              'electricity',
              'campus_card',
              'usereg',
            }.contains(id) ||
            capabilityMetadata.isEmpty ||
            capabilityMetadata.any(
              (capability) =>
                  !capability.key.startsWith('read_') ||
                  capability.access != 'read' ||
                  capability.authentication !=
                      (id == 'usereg'
                          ? 'service_session'
                          : 'identity_and_service_session'),
            ))) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidEntry,
      );
    }
    return ServiceCatalogEntrySnapshot(
      id: id,
      category: category,
      title: title,
      shortDescription: shortDescription,
      iconKey: iconKey,
      availability: availability,
      authenticationSource: authenticationSource,
      // If every advertised action for this service is temporarily hidden,
      // keep parsing the Rust catalog but do not leave an empty parent card in
      // the UI. Other services and services with verified actions remain.
      visibleByDefault: visibleByDefault && !onlyTemporarilyHiddenCapabilities,
      capabilities: [
        for (final capability in capabilityMetadata) capability.key,
      ],
      capabilityMetadata: capabilityMetadata,
    );
  }

  List<ServiceCapabilityMetadata> _capabilities(
    Object? value, {
    required String serviceId,
  }) {
    if (value == null) {
      return const [];
    }
    if (value is! Iterable) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidEntry,
      );
    }
    final result = <ServiceCapabilityMetadata>[];
    final seen = <String>{};
    for (final item in value) {
      if (item == null) {
        throw const ServiceCatalogRepositoryException(
          ServiceCatalogRepositoryFailure.invalidEntry,
        );
      }
      final key = item is Map
          ? _firstNonNull([item['key'], item['id']])
          : _property(item, 'key');
      final normalized = _wireValue(key ?? (item is String ? item : null));
      if (normalized == null || !seen.add(normalized)) {
        throw const ServiceCatalogRepositoryException(
          ServiceCatalogRepositoryFailure.invalidEntry,
        );
      }

      // Generated Rust capability DTOs always carry the complete safe
      // metadata tuple. Plain strings remain accepted only for small local
      // fixtures and older hand-built callers; the detail mapper then uses
      // its checked fallback contract for those entries.
      final isStringFixture = item is String;
      final displayNameKey = _text(
        item is Map
            ? _firstNonNull([item['displayNameKey'], item['display_name_key']])
            : _firstNonNull([
                _property(item, 'displayNameKey'),
                _property(item, 'display_name_key'),
              ]),
      );
      final access = _wireValue(
        item is Map ? item['access'] : _property(item, 'access'),
      );
      final authentication = _wireValue(
        item is Map
            ? _firstNonNull([item['authentication'], item['auth']])
            : _firstNonNull([
                _property(item, 'authentication'),
                _property(item, 'auth'),
              ]),
      );
      if (!isStringFixture &&
          (displayNameKey == null ||
              !_validCapabilityAccess(access) ||
              !_validCapabilityAuthentication(authentication) ||
              !_matchesCapabilityPresentation(
                serviceId: serviceId,
                capability: normalized,
                access: access!,
                authentication: authentication!,
              ))) {
        throw const ServiceCatalogRepositoryException(
          ServiceCatalogRepositoryFailure.invalidEntry,
        );
      }
      result.add(
        ServiceCapabilityMetadata(
          key: normalized,
          displayNameKey: displayNameKey,
          access: access,
          authentication: authentication,
        ),
      );
    }
    return List<ServiceCapabilityMetadata>.unmodifiable(result);
  }

  bool _matchesCapabilityPresentation({
    required String serviceId,
    required String capability,
    required String access,
    required String authentication,
  }) {
    final expected =
        serviceCatalogCapabilityPresentationMatrix[serviceId]?[capability];
    if (expected == null) {
      // Unknown services are rejected by the visible-service boundary later.
      // Keep the decoder generic for forward-compatible hidden entries.
      return true;
    }
    return expected.length == 2 &&
        expected[0] == access &&
        expected[1] == authentication;
  }

  String _requiredText(Object? value) {
    final text = _text(value);
    if (text == null) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidEntry,
      );
    }
    return text;
  }

  bool _isAdvertisedCapability(String serviceId, String capability) {
    if (serviceCatalogTemporarilyHiddenCapabilities.contains(capability)) {
      return false;
    }
    final allowed = serviceCatalogAdvertisedCapabilityMatrix[serviceId];
    // Unknown service IDs are rejected from the visible UI later. Keeping
    // their capability payload intact here avoids silently rewriting a
    // future service into an apparently valid empty entry.
    return allowed == null || allowed.contains(capability);
  }

  bool _availabilityRequiresCapabilityProof(String availability) {
    return availability == 'available' ||
        availability == 'degraded' ||
        availability == 'load_on_demand';
  }
}

/// Maps the bridge payload into the existing service view model.
class ServiceCatalogMapper {
  const ServiceCatalogMapper({
    this.decoder = const ServiceCatalogBridgeDecoder(),
  });

  final ServiceCatalogBridgeDecoder decoder;

  List<ServiceItem> map(Object? payload) {
    final entries = decoder.decode(payload);
    final seenIds = <String>{};
    final services = <ServiceItem>[];
    for (final entry in entries) {
      // Duplicate IDs are ambiguous even when one duplicate is hidden. Do
      // not silently select the first visible copy and let a malformed
      // catalog alter which action set reaches the UI.
      if (!seenIds.add(entry.id)) {
        throw const ServiceCatalogRepositoryException(
          ServiceCatalogRepositoryFailure.invalidEntry,
        );
      }
      if (!entry.visibleByDefault ||
          !standardVisibleCatalogServiceIds.contains(entry.id)) {
        continue;
      }
      services.add(_serviceFromSnapshot(entry));
    }
    if (services.isEmpty) {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidPayload,
      );
    }
    return List<ServiceItem>.unmodifiable(services);
  }

  static List<ServiceItem> fromBridge(
    Object? payload, {
    ServiceCatalogBridgeDecoder decoder = const ServiceCatalogBridgeDecoder(),
  }) {
    return ServiceCatalogMapper(decoder: decoder).map(payload);
  }

  static ServiceItem _serviceFromSnapshot(ServiceCatalogEntrySnapshot entry) {
    final availability = _wireValue(entry.availability) ?? 'unknown';
    return ServiceItem(
      id: entry.id,
      title: entry.title,
      summary: _optionalText(entry.shortDescription),
      category: _category(entry.category),
      icon: _icon(entry.iconKey),
      status: _status(availability),
      statusLabel: _statusLabel(availability, entry.authenticationSource),
      availability: availability,
      authenticationSource: entry.authenticationSource,
      capabilities: List<String>.unmodifiable(entry.capabilities),
      capabilityMetadata: List<ServiceCapabilityMetadata>.unmodifiable(
        entry.capabilityMetadata,
      ),
    );
  }

  static ServiceCategory _category(String value) {
    return switch (_wireValue(value)) {
      'academic' ||
      'academics' ||
      'learning' ||
      'learn' => ServiceCategory.academics,
      'administration' || 'registrar' => ServiceCategory.administration,
      'network' ||
      'connectivity' ||
      'tunet' ||
      'usereg' => ServiceCategory.connectivity,
      'library' => ServiceCategory.library,
      'campus' ||
      'campus_card' ||
      'information' ||
      'info' => ServiceCategory.campus,
      'life' => ServiceCategory.life,
      'other' => ServiceCategory.other,
      _ => ServiceCategory.other,
    };
  }

  static ServiceIcon _icon(String? value) {
    return switch (_wireValue(value)) {
      'wifi' => ServiceIcon.wifi,
      'shield_person' ||
      'identity' ||
      'verified_user' ||
      'manage_accounts' => ServiceIcon.identity,
      'calendar' || 'calendar_month' => ServiceIcon.calendar,
      'grade' || 'school' => ServiceIcon.grade,
      'library' || 'local_library' || 'menu_book' => ServiceIcon.library,
      'campus_card' || 'credit_card' => ServiceIcon.campusCard,
      'classroom' => ServiceIcon.classroom,
      'news' || 'newspaper' || 'article' => ServiceIcon.news,
      'laundry' || 'local_laundry_service' => ServiceIcon.laundry,
      _ => ServiceIcon.generic,
    };
  }

  static ServiceStatus _status(String value) {
    return switch (_wireValue(value)) {
      'available' => ServiceStatus.available,
      'degraded' => ServiceStatus.degraded,
      'unavailable' => ServiceStatus.unavailable,
      _ => ServiceStatus.unknown,
    };
  }

  static String? _statusLabel(String value, String authenticationSource) {
    return switch (_wireValue(value)) {
      'requires_authentication' => '需登录',
      'requires_service_session' => '需建立服务会话',
      'load_on_demand' => '自动加载',
      'requires_independent_login' => '需登录服务',
      'requires_second_factor' => '需二次认证',
      'not_configured' =>
        _wireValue(authenticationSource) == 'adapter_unavailable'
            ? '暂未开放'
            : '未配置',
      _ => null,
    };
  }

  static String? _optionalText(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }
}

/// Loads service metadata through the generated Rust bridge and maps it for
/// the service catalog UI. This class never performs HTTP itself.
class ServiceCatalogRepository {
  const ServiceCatalogRepository({
    required this.loadBridgeCatalog,
    this.decoder = const ServiceCatalogBridgeDecoder(),
  });

  /// The generated FRB function, or a closure around it when it has args.
  final ServiceCatalogBridgeLoader loadBridgeCatalog;
  final ServiceCatalogBridgeDecoder decoder;

  Future<List<ServiceItem>> load() async {
    final Object? payload;
    try {
      payload = await loadBridgeCatalog();
    } on Object {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.source,
      );
    }

    try {
      final services = ServiceCatalogMapper(decoder: decoder).map(payload);
      if (services.isEmpty) {
        throw const ServiceCatalogRepositoryException(
          ServiceCatalogRepositoryFailure.invalidPayload,
        );
      }
      return services;
    } on ServiceCatalogRepositoryException {
      rethrow;
    } on Object {
      throw const ServiceCatalogRepositoryException(
        ServiceCatalogRepositoryFailure.invalidPayload,
      );
    }
  }
}

String? _text(Object? value) {
  if (value == null) {
    return null;
  }
  final text = value is String ? value : value.toString();
  final trimmed = text.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? _wireValue(Object? value) {
  final text = _text(value);
  if (text == null) {
    return null;
  }
  final separator = text.lastIndexOf('.');
  final tail = separator == -1 ? text : text.substring(separator + 1);
  return tail
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (match) => '${match.group(1)}_${match.group(2)}',
      )
      .replaceAll('-', '_')
      .toLowerCase();
}

Object? _firstNonNull(Iterable<Object?> values) {
  for (final value in values) {
    if (value != null) {
      return value;
    }
  }
  return null;
}

Object? _property(Object value, String name) {
  if (value is Map) {
    return value[name];
  }

  final dynamic source = value;
  try {
    return switch (name) {
      'entries' => source.entries,
      'services' => source.services,
      'status' => source.status,
      'error' => source.error,
      'catalog' => source.catalog,
      'data' => source.data,
      'value' => source.value,
      'id' => source.id,
      'key' => source.key,
      'displayNameKey' => source.displayNameKey,
      'display_name_key' => source.display_name_key,
      'access' => source.access,
      'authentication' => source.authentication,
      'auth' => source.auth,
      'category' => source.category,
      'title' => source.title,
      'displayName' => source.displayName,
      'shortDescription' => source.shortDescription,
      'short_description' => source.short_description,
      'description' => source.description,
      'iconKey' => source.iconKey,
      'icon_key' => source.icon_key,
      'presentation' => source.presentation,
      'availability' => source.availability,
      'defaultAvailability' => source.defaultAvailability,
      'default_availability' => source.default_availability,
      'capabilities' => source.capabilities,
      'authenticationSource' => source.authenticationSource,
      'authentication_source' => source.authentication_source,
      'visibleByDefault' => source.visibleByDefault,
      'visible_by_default' => source.visible_by_default,
      _ => null,
    };
  } on Object {
    return null;
  }
}

bool? _boolean(Object? value) {
  if (value is bool) {
    return value;
  }
  final normalized = _wireValue(value);
  return switch (normalized) {
    'true' || '1' || 'yes' => true,
    'false' || '0' || 'no' => false,
    _ => null,
  };
}

bool _validCapabilityAccess(String? value) {
  return value == 'read' || value == 'write' || value == 'action';
}

bool _validServiceAvailability(String value) {
  return const {
    'load_on_demand',
    'unknown',
    'available',
    'requires_authentication',
    'requires_service_session',
    'requires_independent_login',
    'requires_second_factor',
    'degraded',
    'unavailable',
    'not_configured',
  }.contains(value);
}

bool _validCapabilityAuthentication(String? value) {
  return value == 'anonymous' ||
      value == 'local_network_context' ||
      value == 'identity_session' ||
      value == 'service_session' ||
      value == 'identity_and_service_session';
}
