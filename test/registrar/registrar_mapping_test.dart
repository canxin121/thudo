import 'package:flutter_test/flutter_test.dart';
import 'package:thyou/data/registrar_repository.dart';
import 'package:thyou/features/services/service_detail_mapping.dart';
import 'package:thyou/features/services/service_models.dart';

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
        RegistrarCapability.graduateExams.title,
      ]);
      expect(
        boundary.entries.map((entry) => entry.value),
        contains(contains('暂未开放')),
      );
      expect(
        boundary.entries.map((entry) => entry.value),
        contains(contains('研究生考试安排暂未开放')),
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
}

ServiceDetailSection _section(ServiceDetailData data, String title) {
  return data.sections.singleWhere((section) => section.title == title);
}
