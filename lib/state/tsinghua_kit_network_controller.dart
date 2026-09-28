import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/network.dart' as sdk;

import '../data/tsinghua_kit_failure.dart';
import '../data/tsinghua_kit_network_gateway.dart';
import 'tsinghua_kit_client_provider.dart';

/// The app-scope local campus-network gateway. It resolves to the one Client
/// created by [tsinghuaKitClientProvider]; offline tests override this
/// provider with a deterministic fake. Profiles remain local fill data and
/// never create an Auth account; no profile is used automatically.
final tsinghuaKitNetworkGatewayProvider =
    FutureProvider<TsinghuaKitNetworkGateway>((ref) async {
      final client = await ref.watch(tsinghuaKitClientProvider.future);
      return ClientNetworkGateway(client);
    });

/// Message mapping for network failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String networkFailureMessage(Object error) => switch (error) {
  TsinghuaKitFailure failure => tsinghuaKitErrorMessage(failure),
  _ => '校园网操作未完成，请稍后重试',
};

/// Saved local profiles. The list contains labels and methods only; account
/// names and passwords stay inside Rust. Mutations refresh the list so the
/// UI never shows a removed or renamed profile from stale state.
final tsinghuaKitNetworkProfilesProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitNetworkProfilesController,
      List<sdk.NetworkProfile>
    >(TsinghuaKitNetworkProfilesController.new, retry: (_, _) => null);

class TsinghuaKitNetworkProfilesController
    extends AsyncNotifier<List<sdk.NetworkProfile>> {
  int _generation = 0;

  @override
  Future<List<sdk.NetworkProfile>> build() async {
    final generation = ++_generation;
    ref.onDispose(() => _generation++);
    final gateway = await ref.watch(tsinghuaKitNetworkGatewayProvider.future);
    final profiles = await gateway.profiles();
    if (!ref.mounted || generation != _generation) {
      throw StateError('网络资料会话已改变');
    }
    return profiles;
  }

  Future<void> refresh() async {
    final gateway = await ref.read(tsinghuaKitNetworkGatewayProvider.future);
    final generation = _generation;
    final profiles = await gateway.profiles();
    if (!ref.mounted || generation != _generation) return;
    state = AsyncData(profiles);
  }

  /// Saves one local profile and refreshes the visible list. This makes no
  /// network request and changes no session.
  Future<sdk.NetworkProfile> saveProfile({
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  }) async {
    final gateway = await ref.read(tsinghuaKitNetworkGatewayProvider.future);
    final profile = await gateway.saveProfile(
      label: label,
      username: username,
      method: method,
      passwordToSave: passwordToSave,
    );
    await refresh();
    return profile;
  }

  /// Replaces one profile and refreshes the visible list. Earlier fill
  /// handles for this profile are invalidated by Rust.
  Future<sdk.NetworkProfile> updateProfile({
    required String id,
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  }) async {
    final gateway = await ref.read(tsinghuaKitNetworkGatewayProvider.future);
    final profile = await gateway.updateProfile(
      id: id,
      label: label,
      username: username,
      method: method,
      passwordToSave: passwordToSave,
    );
    await refresh();
    return profile;
  }

  /// Removes one local profile and refreshes the visible list.
  Future<bool> deleteProfile(String id) async {
    final gateway = await ref.read(tsinghuaKitNetworkGatewayProvider.future);
    final deleted = await gateway.deleteProfile(id);
    if (deleted) await refresh();
    return deleted;
  }

  /// Prepares one explicit form fill. The handle is bound to this Client and
  /// the profile's current revision.
  Future<sdk.PreparedNetworkProfile> prepareFill(String id) async {
    final gateway = await ref.read(tsinghuaKitNetworkGatewayProvider.future);
    return gateway.prepareFill(id);
  }
}

/// TUNet portal evidence and explicit portal operations live outside the
/// profile list because they never edit local fill data. Tsinghua Secure's
/// system EAP state is not observable here: the portal result must not be
/// promoted to a Wi-Fi connection state.
final tsinghuaKitPortalControllerProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitPortalController,
      sdk.PortalObservation?
    >(TsinghuaKitPortalController.new, retry: (_, _) => null);

class TsinghuaKitPortalController extends AsyncNotifier<sdk.PortalObservation?> {
  int _generation = 0;

  @override
  Future<sdk.PortalObservation?> build() async {
    ++_generation;
    ref.onDispose(() => _generation++);
    return null;
  }

  /// One explicit portal-registration observation. It reports only whether
  /// the portal registered the current local IPv4; it is not a connectivity
  /// or Tsinghua Secure state.
  Future<sdk.PortalObservation> observe() async {
    final gateway = await ref.read(tsinghuaKitNetworkGatewayProvider.future);
    final observation = await gateway.observePortalStatus();
    if (ref.mounted) state = AsyncData(observation);
    return observation;
  }

  /// One explicit TUNet portal connection with a prepared profile. A
  /// `systemWifiEap` profile is rejected by the SDK before any request.
  Future<sdk.PortalConnectionResult> connect({
    required sdk.PreparedNetworkProfile profile,
    String? password,
  }) async {
    final gateway = await ref.read(tsinghuaKitNetworkGatewayProvider.future);
    return gateway.connectPortal(profile: profile, password: password);
  }

  /// One explicit disconnect of the TUNet target already proven by this
  /// Client. It never disconnects Wi-Fi.
  Future<sdk.PortalConnectionResult> disconnect() async {
    final gateway = await ref.read(tsinghuaKitNetworkGatewayProvider.future);
    return gateway.disconnectPortal();
  }
}
