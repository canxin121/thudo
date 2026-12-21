import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/services/service_detail_mapping.dart';
import 'package:thudo/features/services/service_models.dart';

void main() {
  const mapper = ServiceDetailMapper();

  test(
    'live Registrar metadata only creates verified grade and exam actions',
    () {
      const service = ServiceItem(
        id: 'registrar',
        title: '教务系统',
        category: ServiceCategory.administration,
        status: ServiceStatus.available,
        availability: 'available',
        capabilities: [
          'read_courses',
          'read_schedule',
          'read_grades',
          'read_exams',
        ],
        capabilityMetadata: [
          ServiceCapabilityMetadata(
            key: 'read_courses',
            displayNameKey: 'service_capability.read_courses',
            access: 'read',
            authentication: 'identity_and_service_session',
          ),
          ServiceCapabilityMetadata(
            key: 'read_schedule',
            displayNameKey: 'service_capability.read_schedule',
            access: 'read',
            authentication: 'identity_and_service_session',
          ),
          ServiceCapabilityMetadata(
            key: 'read_grades',
            displayNameKey: 'service_capability.read_grades',
            access: 'read',
            authentication: 'identity_and_service_session',
          ),
          ServiceCapabilityMetadata(
            key: 'read_exams',
            displayNameKey: 'service_capability.read_exams',
            access: 'read',
            authentication: 'identity_and_service_session',
          ),
        ],
      );

      final data = mapper.map(service);
      final actions = data.actions.map((action) => action.id).toList();
      final boundary = _section(data, '当前支持范围');

      expect(actions, ['read_grades', 'read_exams']);
      expect(boundary.entries.map((entry) => entry.label), [
        RegistrarCapability.courses.title,
        RegistrarCapability.schedule.title,
      ]);
      expect(
        boundary.entries.map((entry) => entry.value),
        contains(contains('暂未开放')),
      );
      expect(
        boundary.entries.map((entry) => entry.value),
        isNot(contains(contains('研究生考试安排暂未开放'))),
      );
    },
  );

  test(
    'Registrar reuses identity session recovery instead of independent login',
    () {
      final data = mapper.map(
        const ServiceItem(
          id: 'registrar',
          title: '教务系统',
          category: ServiceCategory.administration,
          availability: 'requires_service_session',
          authenticationSource: 'identity_session',
        ),
      );

      expect(data.actions.map((action) => action.id), [
        'establish_identity_session',
      ]);
      expect(
        data.actions.map((action) => action.id),
        isNot(contains('login_service')),
      );
      expect(_section(data, '当前支持范围').entries, isNotEmpty);
    },
  );

  group('RegistrarRepositoryException.from', () {
    test('maps all ThuKitFailure error codes without collapsing to generic text', () {
      final interaction = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'interaction_required'),
      );
      expect(interaction.failure, RegistrarRepositoryFailure.interactionRequired);
      expect(interaction.isInteractionRequired, isTrue);
      expect(interaction.userMessage, contains('验证'));

      final rateLimited = RegistrarRepositoryException.from(
        const ThuKitFailure(
          service: 'registrar',
          code: 'rate_limited',
          retryAfter: Duration(seconds: 30),
        ),
      );
      expect(rateLimited.failure, RegistrarRepositoryFailure.source);
      expect(rateLimited.userMessage, contains('频繁'));
      expect(rateLimited.userMessage, contains('30'));

      final networkErr = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'network_error'),
      );
      expect(networkErr.failure, RegistrarRepositoryFailure.source);
      expect(networkErr.userMessage, contains('网络连接失败'));

      final networkUnavail = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'network_unavailable'),
      );
      expect(networkUnavail.failure, RegistrarRepositoryFailure.source);
      expect(networkUnavail.userMessage, contains('网络连接失败'));

      final timeout = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'timeout'),
      );
      expect(timeout.failure, RegistrarRepositoryFailure.source);
      expect(timeout.userMessage, contains('超时'));

      final unavailable = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'service_unavailable'),
      );
      expect(unavailable.failure, RegistrarRepositoryFailure.source);
      expect(unavailable.userMessage, contains('暂时不可用'));

      final invalidInput = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'invalid_input'),
      );
      expect(invalidInput.failure, RegistrarRepositoryFailure.source);
      expect(invalidInput.userMessage, contains('参数无效'));

      final sessionReq = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'session_required'),
      );
      expect(sessionReq.isSessionExpired, isTrue);

      final sessionExp = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'session_expired'),
      );
      expect(sessionExp.isSessionExpired, isTrue);

      final unsupported = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'unsupported'),
      );
      expect(unsupported.failure, RegistrarRepositoryFailure.unsupported);

      final invalidPayload = RegistrarRepositoryException.from(
        const ThuKitFailure(service: 'registrar', code: 'invalid_payload'),
      );
      expect(invalidPayload.failure, RegistrarRepositoryFailure.invalidPayload);
      expect(invalidPayload.userMessage, contains('格式异常'));
    });
  });
}

ServiceDetailSection _section(ServiceDetailData data, String title) {
  return data.sections.singleWhere((section) => section.title == title);
}
