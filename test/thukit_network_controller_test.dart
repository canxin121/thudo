import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_network_gateway.dart';
import 'package:thudo/state/thukit_network_controller.dart';
import 'package:thukit/network.dart' as sdk;

class _FakeNetworkGateway implements ThuKitNetworkGateway {
  final profilesState = <sdk.NetworkProfile>[
    const sdk.NetworkProfile(
      id: 'p1',
      label: 'TUNet',
      method: sdk.NetworkAccessMethod.portal,
      hasSavedPassword: true,
    ),
  ];
  int profileReads = 0;
  final saved = <({String label, String username, sdk.NetworkAccessMethod method})>[];
  Object? Function(String operation)? failureFor;

  @override
  Future<sdk.PortalObservation> observePortalStatus() async {
    final failure = failureFor?.call('observe');
    if (failure != null) throw failure;
    return sdk.PortalObservation(
      registration: sdk.PortalAddressRegistration.registered,
      observedAt: DateTime.utc(2026, 9, 26, 8),
    );
  }

  @override
  Future<List<sdk.NetworkProfile>> profiles() async {
    profileReads++;
    return List.unmodifiable(profilesState);
  }

  @override
  Future<sdk.NetworkProfile> saveProfile({
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  }) async {
    saved.add((label: label, username: username, method: method));
    final profile = sdk.NetworkProfile(
      id: 'p${profilesState.length + 1}',
      label: label,
      method: method,
      hasSavedPassword: passwordToSave != null,
    );
    profilesState.add(profile);
    return profile;
  }

  @override
  Future<sdk.NetworkProfile> updateProfile({
    required String id,
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  }) =>
      throw UnimplementedError('covered by save/delete in this offline test');

  @override
  Future<bool> deleteProfile(String id) async {
    profilesState.removeWhere((profile) => profile.id == id);
    return true;
  }

  @override
  Future<sdk.PreparedNetworkProfile> prepareFill(String id) =>
      throw UnimplementedError('native fill handles need a real client');

  @override
  Future<sdk.PortalConnectionResult> connectPortal({
    required sdk.PreparedNetworkProfile profile,
    String? password,
  }) =>
      throw UnimplementedError('native fill handles need a real client');

  @override
  Future<sdk.PortalConnectionResult> disconnectPortal() async =>
      sdk.PortalConnectionResult(
        state: sdk.PortalConnectionState.disconnected,
        observedAt: DateTime.utc(2026, 9, 26, 8),
      );
}

ProviderContainer _containerFor(_FakeNetworkGateway gateway) {
  final container = ProviderContainer(
    overrides: [
      thuKitNetworkGatewayProvider.overrideWith((ref) async => gateway),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('profiles list is labels-only and stays fresh after mutations',
      () async {
    final gateway = _FakeNetworkGateway();
    final container = _containerFor(gateway);

    var profiles = await container.read(
      thuKitNetworkProfilesProvider.future,
    );
    expect(profiles.single.label, 'TUNet');
    expect(profiles.single.hasSavedPassword, isTrue);
    expect(gateway.profileReads, 1);

    final notifier = container.read(thuKitNetworkProfilesProvider.notifier);
    await notifier.saveProfile(
      label: '校园EAP',
      username: 'net-user',
      method: sdk.NetworkAccessMethod.systemWifiEap,
    );
    profiles = container.read(thuKitNetworkProfilesProvider).requireValue;
    expect(profiles.map((profile) => profile.label), ['TUNet', '校园EAP']);
    expect(gateway.profileReads, 2);

    await notifier.deleteProfile('p1');
    profiles = container.read(thuKitNetworkProfilesProvider).requireValue;
    expect(profiles.single.label, '校园EAP');
    expect(gateway.profileReads, 3);
  });

  test('a portal observation is stored without judging Wi-Fi state',
      () async {
    final gateway = _FakeNetworkGateway();
    final container = _containerFor(gateway);

    final observation = await container
        .read(thuKitPortalControllerProvider.notifier)
        .observe();
    expect(observation.registration, sdk.PortalAddressRegistration.registered);
    final state = container.read(thuKitPortalControllerProvider).requireValue;
    expect(state?.observedAt.isUtc, isTrue);
  });

  test('network failures map through shared codes', () async {
    final gateway = _FakeNetworkGateway();
    gateway.failureFor = (operation) => operation == 'observe'
        ? const ThuKitFailure(
            service: 'network',
            code: 'network_unavailable',
          )
        : null;
    final container = _containerFor(gateway);

    Object? thrown;
    try {
      await container
          .read(thuKitPortalControllerProvider.notifier)
          .observe();
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<ThuKitFailure>());
    expect(networkFailureMessage(thrown!), '网络连接失败，请稍后重试');
    expect(
      networkFailureMessage(StateError('raw detail')),
      '校园网操作未完成，请稍后重试',
    );
  });

  test('disconnect clears stale portal observation and notifies tunet sync bus', () async {
    final gateway = _FakeNetworkGateway();
    final container = _containerFor(gateway);
    final sub = container.listen(thuKitPortalControllerProvider, (_, _) {});
    addTearDown(sub.close);

    final notifier = container.read(thuKitPortalControllerProvider.notifier);
    await notifier.observe();
    expect(
      container.read(thuKitPortalControllerProvider).requireValue?.registration,
      sdk.PortalAddressRegistration.registered,
    );

    final revBefore = ServiceDataSyncBus.instance.revisionOf('tunet');
    final result = await notifier.disconnect();
    expect(result.state, sdk.PortalConnectionState.disconnected);
    expect(container.read(thuKitPortalControllerProvider).requireValue, isNull);
    expect(ServiceDataSyncBus.instance.revisionOf('tunet'), revBefore + 1);
  });
}
