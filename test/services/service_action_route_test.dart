import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/app.dart';
import 'package:shuimuli/features/services/service_detail_mapping.dart';
import 'package:shuimuli/features/services/service_models.dart';

void main() {
  test('routes Learn and INFO announcements to their own real handlers', () {
    expect(
      serviceActionRouteFor('info', 'refresh'),
      CampusServiceActionRoute.refresh,
    );
    expect(
      serviceActionRouteFor('learn', 'read_announcements'),
      CampusServiceActionRoute.learnAnnouncements,
    );
    expect(
      serviceActionRouteFor('info', 'read_announcements'),
      CampusServiceActionRoute.infoNews,
    );
    expect(
      serviceActionRouteFor('info', 'establish_identity_session'),
      CampusServiceActionRoute.establishIdentitySession,
    );
  });

  test('does not route an INFO capability owned by another service', () {
    expect(
      serviceActionRouteFor('info', 'read_grades'),
      CampusServiceActionRoute.unsupported,
    );
    expect(
      serviceActionRouteFor('future_service', 'read_announcements'),
      CampusServiceActionRoute.unsupported,
    );
    expect(
      serviceActionRouteFor('registrar', 'read_exams'),
      CampusServiceActionRoute.exams,
    );
  });

  test('matches the complete Rust advertised capability route matrix', () {
    const expected = <String, Map<String, CampusServiceActionRoute>>{
      'learn': {
        'refresh': CampusServiceActionRoute.refresh,
        'read_courses': CampusServiceActionRoute.learnCourses,
        'read_term_calendar': CampusServiceActionRoute.learnCalendar,
        'read_school_calendar': CampusServiceActionRoute.schoolCalendar,
        'read_schedule': CampusServiceActionRoute.overview,
        'read_announcements': CampusServiceActionRoute.learnAnnouncements,
      },
      'registrar': {
        'refresh': CampusServiceActionRoute.refresh,
        'read_grades': CampusServiceActionRoute.grades,
        'read_exams': CampusServiceActionRoute.exams,
      },
      'info': {
        'refresh': CampusServiceActionRoute.refresh,
        'read_announcements': CampusServiceActionRoute.infoNews,
      },
      'classroom': {
        'refresh': CampusServiceActionRoute.refresh,
        'read_classroom_availability': CampusServiceActionRoute.classroom,
      },
      'electricity': {
        'refresh': CampusServiceActionRoute.refresh,
        'read_electricity_remainder':
            CampusServiceActionRoute.electricityRemainder,
        'read_electricity_history': CampusServiceActionRoute.electricityHistory,
      },
      'usereg': {
        'refresh': CampusServiceActionRoute.refresh,
        'read_network_account': CampusServiceActionRoute.useregAccount,
        'read_network_balance': CampusServiceActionRoute.useregBalance,
        'manage_online_devices': CampusServiceActionRoute.useregDevices,
      },
      'tunet': {
        'refresh': CampusServiceActionRoute.refresh,
        'read_network_status': CampusServiceActionRoute.tunetStatus,
        'connect_network': CampusServiceActionRoute.tunetLogin,
        'disconnect_network': CampusServiceActionRoute.tunetDisconnect,
      },
      'library': {
        'refresh': CampusServiceActionRoute.refresh,
        'read_library_areas': CampusServiceActionRoute.libraryAreas,
        'read_library_seats': CampusServiceActionRoute.librarySeats,
        'read_library_socket_status':
            CampusServiceActionRoute.librarySocketStatus,
      },
      'campus_card': {
        'refresh': CampusServiceActionRoute.refresh,
        'read_card_balance': CampusServiceActionRoute.cardBalance,
        'read_card_transactions': CampusServiceActionRoute.cardTransactions,
      },
    };

    expect(
      expected.keys.toSet(),
      containsAll(standardVisibleCatalogServiceIds),
    );
    expect(standardVisibleCatalogServiceIds, containsAll(expected.keys));
    expect(
      expected.keys.expand((service) => expected[service]!.keys).toSet(),
      standardServiceCapabilityMatrix.values
          .expand((capabilities) => capabilities)
          .where((capability) => capability != 'authenticate')
          .toSet(),
    );
    for (final entry in expected.entries) {
      for (final capability in entry.value.entries) {
        expect(
          serviceActionRouteFor(entry.key, capability.key),
          capability.value,
          reason: '${entry.key}:${capability.key}',
        );
      }
    }
  });

  test(
    'never exposes Rust enum capabilities omitted from the standard catalog',
    () {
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
      expect(
        omittedByRustCatalog,
        containsAll(rustCapabilitiesOmittedByStandardCatalog),
      );

      for (final serviceId in standardVisibleCatalogServiceIds) {
        for (final capability in omittedByRustCatalog) {
          expect(
            serviceActionRouteFor(serviceId, capability),
            CampusServiceActionRoute.unsupported,
            reason: '$serviceId:$capability must stay hidden',
          );
        }
      }
    },
  );

  test('authentication lifecycle routes cover shared identity services', () {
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
      expect(
        serviceActionRouteFor(serviceId, 'authenticate'),
        CampusServiceActionRoute.authenticate,
      );
      expect(
        serviceActionRouteFor(serviceId, 'second_factor'),
        CampusServiceActionRoute.secondFactor,
      );
    }
    for (final serviceId in const ['usereg', 'tunet']) {
      expect(
        serviceActionRouteFor(serviceId, 'authenticate'),
        CampusServiceActionRoute.unsupported,
      );
      expect(
        serviceActionRouteFor(serviceId, 'second_factor'),
        CampusServiceActionRoute.unsupported,
      );
    }
  });

  test('routes refresh to the service primary gateway action', () {
    const expected = <String, CampusServiceActionRoute>{
      'learn': CampusServiceActionRoute.learnCourses,
      'registrar': CampusServiceActionRoute.grades,
      'info': CampusServiceActionRoute.infoNews,
      'classroom': CampusServiceActionRoute.classroom,
      'electricity': CampusServiceActionRoute.electricityRemainder,
      'usereg': CampusServiceActionRoute.useregAccount,
      'tunet': CampusServiceActionRoute.tunetStatus,
      'library': CampusServiceActionRoute.libraryAreas,
      'campus_card': CampusServiceActionRoute.cardBalance,
    };

    for (final serviceId in standardVisibleCatalogServiceIds) {
      expect(
        serviceRefreshRouteFor(serviceId),
        expected[serviceId],
        reason: '$serviceId refresh must have a concrete read route',
      );
    }
    expect(
      serviceRefreshRouteFor('future_service'),
      CampusServiceActionRoute.unsupported,
    );
  });

  test('does not route capabilities deliberately suppressed by Rust proof', () {
    expect(
      serviceActionRouteFor('learn', 'read_assignments'),
      CampusServiceActionRoute.unsupported,
    );
    expect(
      serviceActionRouteFor('registrar', 'read_courses'),
      CampusServiceActionRoute.unsupported,
    );
    expect(
      serviceActionRouteFor('registrar', 'read_schedule'),
      CampusServiceActionRoute.unsupported,
    );
  });
}
