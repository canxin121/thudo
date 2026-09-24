import 'package:flutter/material.dart';

import 'package:thyou/data/registrar_repository.dart';
import 'package:thyou/data/service_catalog_repository.dart';

import 'service_models.dart';

/// Builds user-facing service details from safe catalog metadata.
///
/// The mapper is deliberately pure. It creates sections and callback actions
/// from stable service IDs, coarse status, and capability keys. It never
/// performs I/O or claims to know a live balance, connection, timestamp, or
/// other value that is absent from [ServiceItem].
class ServiceDetailMapper {
  const ServiceDetailMapper();

  /// Maps one catalog item to the ready-state data used by the detail page.
  ServiceDetailData map(ServiceItem service) {
    final capabilities = _resolvedCapabilities(service);
    final specs = <_ResolvedCapabilitySpec>[];
    for (final key in capabilities) {
      final spec = _capabilitySpecs[key];
      if (spec == null) {
        continue;
      }
      specs.add(
        _ResolvedCapabilitySpec(
          key: key,
          spec: spec,
          metadata: _metadataFor(service, key),
        ),
      );
    }
    final statusEntries = _statusEntries(service);
    final registrarBoundaryEntries = _registrarBoundaryEntries(service);
    final sections = <ServiceDetailSection>[
      if (statusEntries.isNotEmpty)
        ServiceDetailSection(title: '使用条件', entries: statusEntries),
      if (registrarBoundaryEntries.isNotEmpty)
        ServiceDetailSection(
          title: '当前支持范围',
          entries: registrarBoundaryEntries,
        ),
      if (specs.isNotEmpty)
        ServiceDetailSection(
          title: '可用功能',
          entries: [
            for (final resolved in specs)
              ServiceDetailEntry(
                label: resolved.spec.label,
                value:
                    '${_accessLabel(resolved)} · ${_authenticationLabel(service, resolved)}',
              ),
          ],
        ),
    ];

    return ServiceDetailData(
      service: service,
      description: _optionalText(service.summary),
      facts: [ServiceDetailEntry(label: '服务状态', value: _statusLabel(service))],
      sections: sections,
      actions: _actions(service, specs),
    );
  }

  /// Registrar's direct routes are intentionally narrower than the legacy
  /// compatibility route table. Keeping these notices in the detail mapper
  /// makes a stale or hand-built capability explain its real state instead of
  /// falling through to a login label or an empty read result.
  List<ServiceDetailEntry> _registrarBoundaryEntries(ServiceItem service) {
    if (service.id != 'registrar') {
      return const [];
    }
    return [
      ServiceDetailEntry(
        label: RegistrarCapability.courses.title,
        value: RegistrarCapability.courses.unavailableReason,
      ),
      ServiceDetailEntry(
        label: RegistrarCapability.schedule.title,
        value: RegistrarCapability.schedule.unavailableReason,
      ),
    ];
  }

  List<String> _resolvedCapabilities(ServiceItem service) {
    final allowed = serviceCatalogAdvertisedCapabilityMatrix[service.id];
    if (allowed == null || service.capabilities.isEmpty) {
      return const [];
    }

    // Apply the proof-aware allowlist for generated entries and key-only
    // fixtures alike. A capability that Rust did not advertise cannot gain a
    // button merely because an older caller supplied its string key.
    return _uniqueKeys(
      service.capabilities,
    ).where(allowed.contains).toList(growable: false);
  }

  ServiceCapabilityMetadata? _metadataFor(ServiceItem service, String key) {
    for (final metadata in service.capabilityMetadata) {
      if (_wireKey(metadata.key) == key) {
        return metadata;
      }
    }
    return null;
  }

  String _accessLabel(_ResolvedCapabilitySpec resolved) {
    return switch (_wireKey(resolved.metadata?.access ?? '')) {
      'read' => '只读',
      'write' => '管理',
      'action' => '操作',
      _ => resolved.spec.accessLabel,
    };
  }

  String _authenticationLabel(
    ServiceItem service,
    _ResolvedCapabilitySpec resolved,
  ) {
    final metadataLabel = switch (_wireKey(
      resolved.metadata?.authentication ?? '',
    )) {
      'anonymous' => '无需登录',
      'identity_session' => '需统一认证',
      'service_session' => '需服务会话',
      'identity_and_service_session' => '需统一认证与服务会话',
      _ => null,
    };
    if (metadataLabel != null) {
      return metadataLabel;
    }

    // The Rust catalog gives Refresh an owner-specific authentication
    // requirement. Preserve the same rule for older hand-built fixtures that
    // contain only capability keys.
    if (resolved.key == 'refresh') {
      return _supportsSharedSession(service.id) ? '需统一认证与服务会话' : '需服务会话';
    }
    return resolved.spec.authenticationLabel;
  }

  List<String> _uniqueKeys(Iterable<String> values) {
    final result = <String>[];
    final seen = <String>{};
    for (final value in values) {
      final key = _wireKey(value);
      if (key != null && seen.add(key)) {
        result.add(key);
      }
    }
    return result;
  }

  List<ServiceDetailEntry> _statusEntries(ServiceItem service) {
    return switch (_statusKind(service)) {
      _ServiceStatusKind.requiresAuthentication => const [
        ServiceDetailEntry(label: '访问', value: '需要登录'),
      ],
      _ServiceStatusKind.requiresServiceSession => const [
        ServiceDetailEntry(label: '访问', value: '连接暂不可用，可重试'),
        ServiceDetailEntry(label: '认证', value: '复用统一认证'),
      ],
      _ServiceStatusKind.requiresIndependentLogin => const [
        ServiceDetailEntry(label: '访问', value: '需要服务登录'),
        ServiceDetailEntry(label: '认证', value: '使用独立服务账号'),
      ],
      _ServiceStatusKind.requiresSecondFactor => const [
        ServiceDetailEntry(label: '访问', value: '需要二次认证'),
      ],
      _ServiceStatusKind.degraded => const [
        ServiceDetailEntry(label: '提示', value: '部分功能可能受限'),
      ],
      _ServiceStatusKind.unavailable => const [
        ServiceDetailEntry(label: '提示', value: '暂不可用'),
      ],
      _ServiceStatusKind.notConfigured => [
        ServiceDetailEntry(
          label: '提示',
          value: _wireKey(service.authenticationSource) == 'adapter_unavailable'
              ? '服务暂未开放'
              : '尚未配置',
        ),
      ],
      _ServiceStatusKind.available => _availableStatusEntries(service),
      _ServiceStatusKind.unknown => const [],
    };
  }

  List<ServiceDetailEntry> _availableStatusEntries(ServiceItem service) {
    return switch (_wireKey(service.authenticationSource)) {
      'identity_session' => const [
        ServiceDetailEntry(label: '认证', value: '已复用统一认证'),
      ],
      'service_session' => const [
        ServiceDetailEntry(label: '认证', value: '服务会话已建立'),
      ],
      _ => const [],
    };
  }

  List<ServiceAction> _actions(
    ServiceItem service,
    List<_ResolvedCapabilitySpec> specs,
  ) {
    final actions = <ServiceAction>[];
    final actionIds = <String>{};

    void addAction(ServiceAction action) {
      if (actionIds.add(action.id)) {
        actions.add(action);
      }
    }

    switch (_statusKind(service)) {
      case _ServiceStatusKind.requiresAuthentication:
        if (_supportsIdentityAuthentication(service.id)) {
          addAction(
            const ServiceAction(
              id: 'authenticate',
              label: '登录',
              icon: Icons.login,
              style: ServiceActionStyle.primary,
            ),
          );
        }
      case _ServiceStatusKind.requiresServiceSession:
        if (_supportsSharedSession(service.id)) {
          addAction(
            const ServiceAction(
              id: 'establish_identity_session',
              label: '重试连接',
              icon: Icons.verified_user_outlined,
              style: ServiceActionStyle.primary,
            ),
          );
        }
      case _ServiceStatusKind.requiresIndependentLogin:
        if (_supportsIndependentLogin(service.id)) {
          addAction(
            ServiceAction(
              id: 'login_service',
              label: _serviceLoginLabel(service),
              icon: Icons.login,
              style: ServiceActionStyle.primary,
            ),
          );
        }
      case _ServiceStatusKind.requiresSecondFactor:
        if (_supportsIdentityAuthentication(service.id)) {
          addAction(
            const ServiceAction(
              id: 'second_factor',
              label: '继续认证',
              icon: Icons.verified_user_outlined,
              style: ServiceActionStyle.primary,
            ),
          );
        }
      case _ServiceStatusKind.available || _ServiceStatusKind.degraded:
        break;
      case _ServiceStatusKind.unavailable || _ServiceStatusKind.notConfigured:
        return actions;
      case _ServiceStatusKind.unknown:
        break;
    }

    for (final resolved in specs) {
      final action = resolved.spec.action;
      if (action == null || !_canOfferAction(service, resolved)) {
        continue;
      }
      addAction(action);
    }
    return actions;
  }

  bool _canOfferAction(ServiceItem service, _ResolvedCapabilitySpec resolved) {
    final status = _statusKind(service);
    if (status == _ServiceStatusKind.available ||
        status == _ServiceStatusKind.degraded) {
      return true;
    }
    // Authentication itself can be started without an established service
    // session. Other actions wait until the coarse status allows them.
    return _authenticationLabel(service, resolved) == '无需登录' &&
        status == _ServiceStatusKind.unknown;
  }

  _ServiceStatusKind _statusKind(ServiceItem service) {
    switch (_wireKey(service.availability)) {
      case 'requires_authentication':
        return _ServiceStatusKind.requiresAuthentication;
      case 'requires_service_session':
        return _ServiceStatusKind.requiresServiceSession;
      case 'requires_independent_login':
        return _ServiceStatusKind.requiresIndependentLogin;
      case 'requires_second_factor':
        return _ServiceStatusKind.requiresSecondFactor;
      case 'degraded':
        return _ServiceStatusKind.degraded;
      case 'unavailable':
        return _ServiceStatusKind.unavailable;
      case 'available':
        return _ServiceStatusKind.available;
      case 'not_configured':
        return _ServiceStatusKind.notConfigured;
    }

    // Map-shaped fixtures and hand-built ServiceItems from older callers may
    // not carry the lossless availability field yet. Keep that compatibility
    // fallback at the edge, while all generated Rust payloads use the wire
    // value above.
    switch (service.statusLabel?.trim()) {
      case '需登录':
        return _ServiceStatusKind.requiresAuthentication;
      case '需建立服务会话':
        return _ServiceStatusKind.requiresServiceSession;
      case '需登录服务':
        return _ServiceStatusKind.requiresIndependentLogin;
      case '需二次认证':
        return _ServiceStatusKind.requiresSecondFactor;
      case '未配置' || '尚未接入' || '暂未开放':
        return _ServiceStatusKind.notConfigured;
    }

    return switch (service.status) {
      ServiceStatus.available => _ServiceStatusKind.available,
      ServiceStatus.degraded => _ServiceStatusKind.degraded,
      ServiceStatus.unavailable => _ServiceStatusKind.unavailable,
      ServiceStatus.unknown => _ServiceStatusKind.unknown,
    };
  }

  String _serviceLoginLabel(ServiceItem service) {
    return switch (service.id) {
      'usereg' => '登录网络自助',
      'tunet' => '登录 TUNet 门户',
      _ => '登录服务',
    };
  }

  bool _supportsSharedSession(String serviceId) {
    return switch (serviceId) {
      'learn' ||
      'registrar' ||
      'info' ||
      'classroom' ||
      'electricity' ||
      'library' ||
      'campus_card' => true,
      _ => false,
    };
  }

  bool _supportsIdentityAuthentication(String serviceId) {
    return serviceId == 'identity' || _supportsSharedSession(serviceId);
  }

  bool _supportsIndependentLogin(String serviceId) {
    return serviceId == 'tunet' || serviceId == 'usereg';
  }

  String _statusLabel(ServiceItem service) {
    final custom = service.statusLabel?.trim();
    if (custom != null && custom.isNotEmpty) {
      return custom;
    }
    return service.status.label;
  }

  String? _optionalText(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  String? _wireKey(String value) {
    final text = value.trim();
    if (text.isEmpty) {
      return null;
    }
    final separator = text.lastIndexOf('.');
    return (separator == -1 ? text : text.substring(separator + 1))
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (match) => '${match.group(1)}_${match.group(2)}',
        )
        .replaceAll('-', '_')
        .toLowerCase();
  }
}

/// Convenience function for composition layers that only need one mapping.
ServiceDetailData serviceDetailDataFor(ServiceItem service) =>
    const ServiceDetailMapper().map(service);

enum _ServiceStatusKind {
  available,
  degraded,
  unavailable,
  requiresAuthentication,
  requiresServiceSession,
  requiresIndependentLogin,
  requiresSecondFactor,
  notConfigured,
  unknown,
}

class _ResolvedCapabilitySpec {
  const _ResolvedCapabilitySpec({
    required this.key,
    required this.spec,
    required this.metadata,
  });

  final String key;
  final _ServiceCapabilitySpec spec;
  final ServiceCapabilityMetadata? metadata;
}

class _ServiceCapabilitySpec {
  const _ServiceCapabilitySpec({
    required this.label,
    required this.accessLabel,
    required this.authenticationLabel,
    this.action,
  });

  final String label;
  final String accessLabel;
  final String authenticationLabel;
  final ServiceAction? action;
}

const _capabilitySpecs = <String, _ServiceCapabilitySpec>{
  'authenticate': _ServiceCapabilitySpec(
    label: '登录',
    accessLabel: '操作',
    authenticationLabel: '无需登录',
    action: ServiceAction(
      id: 'authenticate',
      label: '登录',
      icon: Icons.login,
      style: ServiceActionStyle.primary,
    ),
  ),
  'refresh': _ServiceCapabilitySpec(
    label: '刷新数据',
    accessLabel: '操作',
    authenticationLabel: '需服务会话',
    action: ServiceAction(id: 'refresh', label: '刷新', icon: Icons.refresh),
  ),
  'read_courses': _ServiceCapabilitySpec(
    label: '课程',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_courses',
      label: '查看课程',
      icon: Icons.auto_stories_outlined,
    ),
  ),
  'read_term_calendar': _ServiceCapabilitySpec(
    label: '学期时间线',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与网络学堂会话',
    action: ServiceAction(
      id: 'read_term_calendar',
      label: '查看学期时间线',
      icon: Icons.date_range_outlined,
    ),
  ),
  'read_school_calendar': _ServiceCapabilitySpec(
    label: '学校校历',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与网络学堂会话',
    action: ServiceAction(
      id: 'read_school_calendar',
      label: '查看学校校历',
      icon: Icons.calendar_view_month_outlined,
    ),
  ),
  'read_schedule': _ServiceCapabilitySpec(
    label: '课表',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_schedule',
      label: '查看课表',
      icon: Icons.calendar_month_outlined,
    ),
  ),
  'read_announcements': _ServiceCapabilitySpec(
    label: '通知',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_announcements',
      label: '查看通知',
      icon: Icons.notifications_none_outlined,
    ),
  ),
  'read_grades': _ServiceCapabilitySpec(
    label: '成绩',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_grades',
      label: '查看成绩',
      icon: Icons.school_outlined,
    ),
  ),
  'read_exams': _ServiceCapabilitySpec(
    label: '考试安排',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_exams',
      label: '查看考试安排',
      icon: Icons.fact_check_outlined,
    ),
  ),
  'read_classroom_availability': _ServiceCapabilitySpec(
    label: '教室空闲情况',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_classroom_availability',
      label: '查询教室',
      icon: Icons.meeting_room_outlined,
    ),
  ),
  'read_electricity_remainder': _ServiceCapabilitySpec(
    label: '电费余额',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_electricity_remainder',
      label: '查看电费余额',
      icon: Icons.electric_bolt_outlined,
    ),
  ),
  'read_electricity_history': _ServiceCapabilitySpec(
    label: '电费记录',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_electricity_history',
      label: '查看缴费记录',
      icon: Icons.receipt_long_outlined,
    ),
  ),
  'read_network_account': _ServiceCapabilitySpec(
    label: '网络账户',
    accessLabel: '只读',
    authenticationLabel: '需服务会话',
    action: ServiceAction(
      id: 'read_network_account',
      label: '查看账户',
      icon: Icons.manage_accounts_outlined,
    ),
  ),
  'read_network_balance': _ServiceCapabilitySpec(
    label: '网络用量与余额',
    accessLabel: '只读',
    authenticationLabel: '需服务会话',
    action: ServiceAction(
      id: 'read_network_balance',
      label: '查看用量与余额',
      icon: Icons.account_balance_wallet_outlined,
    ),
  ),
  'manage_online_devices': _ServiceCapabilitySpec(
    label: '在线设备',
    accessLabel: '管理',
    authenticationLabel: '需服务会话',
    action: ServiceAction(
      id: 'manage_online_devices',
      label: '管理在线设备',
      icon: Icons.devices_outlined,
    ),
  ),
  'read_network_status': _ServiceCapabilitySpec(
    label: 'TUNet 门户状态',
    accessLabel: '只读',
    authenticationLabel: '无需登录',
    action: ServiceAction(
      id: 'read_network_status',
      label: '查看状态',
      icon: Icons.network_check_outlined,
    ),
  ),
  'connect_network': _ServiceCapabilitySpec(
    label: '登录 TUNet 门户',
    accessLabel: '操作',
    authenticationLabel: '使用独立账号',
    action: ServiceAction(
      id: 'connect_network',
      label: '登录 TUNet 门户',
      icon: Icons.wifi_outlined,
      style: ServiceActionStyle.primary,
    ),
  ),
  'disconnect_network': _ServiceCapabilitySpec(
    label: '断开网络',
    accessLabel: '操作',
    authenticationLabel: '需服务会话',
    action: ServiceAction(
      id: 'disconnect_network',
      label: '断开网络',
      icon: Icons.wifi_off_outlined,
      style: ServiceActionStyle.destructive,
    ),
  ),
  'read_library_areas': _ServiceCapabilitySpec(
    label: '开放区域',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_library_areas',
      label: '查看开放区域',
      icon: Icons.map_outlined,
    ),
  ),
  'read_library_seats': _ServiceCapabilitySpec(
    label: '座位信息',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_library_seats',
      label: '查看座位',
      icon: Icons.event_seat_outlined,
    ),
  ),
  'read_library_socket_status': _ServiceCapabilitySpec(
    label: '座位插座状态',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_library_socket_status',
      label: '查看插座状态',
      icon: Icons.power_outlined,
    ),
  ),
  'read_card_balance': _ServiceCapabilitySpec(
    label: '卡片余额',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_card_balance',
      label: '查看余额',
      icon: Icons.account_balance_wallet_outlined,
    ),
  ),
  'read_card_transactions': _ServiceCapabilitySpec(
    label: '消费记录',
    accessLabel: '只读',
    authenticationLabel: '需统一认证与服务会话',
    action: ServiceAction(
      id: 'read_card_transactions',
      label: '查看流水',
      icon: Icons.receipt_long_outlined,
    ),
  ),
};

/// The bridge catalog is authoritative. Reuse the same proof-aware matrix at
/// the detail boundary so a key-only fixture cannot expose a capability that
/// Rust deliberately omitted from the live catalog. In particular, Learn
/// assignments and Registrar course/schedule actions stay hidden until Rust
/// exposes a dedicated proof and route for them.
const standardServiceCapabilityMatrix =
    serviceCatalogAdvertisedCapabilityMatrix;

/// Rust enum members that are deliberately absent from every standard
/// service definition. Keeping this explicit makes the negative contract
/// testable: receiving one from a malformed or newer bridge payload cannot
/// create a button or a detail row in this Flutter version.
const rustCapabilitiesOmittedByStandardCatalog = <String>{
  'browse_portal',
  'manage_trusted_devices',
  'search_library',
  'read_library_account',
  'read_library_loans',
  'read_library_fines',
};
