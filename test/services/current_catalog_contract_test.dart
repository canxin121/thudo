import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/service_catalog_repository.dart';
import 'package:shuimuli/src/rust/api/service_catalog.dart';

ServiceCatalogEntryDto _entry(String id, String authentication) =>
    ServiceCatalogEntryDto(
      id: id,
      category: id == 'tunet' ? 'network' : 'learning',
      categoryDisplayNameKey: 'category.fixture',
      presentation: ServicePresentationDto(
        displayName: id,
        displayNameKey: 'service.$id.name',
        iconKey: 'school',
      ),
      availability: 'available',
      authenticationSource: authentication,
      visibleByDefault: true,
      capabilities: [
        ServiceCapabilityMetadataDto(
          key: 'refresh',
          displayNameKey: 'service_capability.refresh',
          access: 'action',
          authentication: authentication,
        ),
      ],
    );

void main() {
  test('current local network capability keeps the whole catalog readable', () {
    final services = ServiceCatalogMapper.fromBridge(
      ServiceCatalogDto(
        services: [
          _entry('learn', 'identity_and_service_session'),
          _entry('tunet', 'local_network_context'),
        ],
      ),
    );
    expect(services.map((s) => s.id), containsAll(['learn', 'tunet']));
    expect(
      services
          .firstWhere((s) => s.id == 'tunet')
          .capabilityMetadata
          .single
          .authentication,
      'local_network_context',
    );
    expect(serviceCatalogCapabilityContractsAreConsistent(), isTrue);
  });

  test('local network context cannot replace campus account proof', () {
    expect(
      () => ServiceCatalogMapper.fromBridge(
        ServiceCatalogDto(services: [_entry('learn', 'local_network_context')]),
      ),
      throwsA(isA<ServiceCatalogRepositoryException>()),
    );
  });
}
