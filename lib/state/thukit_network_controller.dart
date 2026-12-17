import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/network.dart' as sdk;

import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import '../data/thukit_network_gateway.dart';
import 'thukit_client_provider.dart';

/// The app-scope local campus-network gateway. It resolves to the one Client
/// created by [thuKitClientProvider]; offline tests override this
/// provider with a deterministic fake. Profiles remain local fill data and
/// never create an Auth account; no profile is used automatically.
final thuKitNetworkGatewayProvider =
    FutureProvider<ThuKitNetworkGateway>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientNetworkGateway(client);
    });

/// Message mapping for network failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String networkFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '校园网操作未完成，请稍后重试',
};

/// Saved local profiles. The list contains labels and methods only; account
/// names and passwords stay inside Rust. Mutations refresh the list so the
/// UI never shows a removed or renamed profile from stale state.
final thuKitNetworkProfilesProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitNetworkProfilesController,
      List<sdk.NetworkProfile>
    >(ThuKitNetworkProfilesController.new, retry: (_, _) => null);

class ThuKitNetworkProfilesController
    extends AsyncNotifier<List<sdk.NetworkProfile>> {
  static const _syncServiceIds = <String>['usereg', 'tunet'];

  int _generation = 0;
  int _lastUseregRevision = 0;
  int _lastTunetRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<List<sdk.NetworkProfile>> build() async {
    final generation = ++_generation;
    _lastUseregRevision = ServiceDataSyncBus.instance.revisionOf('usereg');
    _lastTunetRevision = ServiceDataSyncBus.instance.revisionOf('tunet');
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextUsereg = ServiceDataSyncBus.instance.revisionOf('usereg');
      final nextTunet = ServiceDataSyncBus.instance.revisionOf('tunet');
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextUsereg == _lastUseregRevision &&
          nextTunet == _lastTunetRevision &&
          nextResetGen == lastResetGen) {
        return;
      }
      _lastUseregRevision = nextUsereg;
      _lastTunetRevision = nextTunet;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });
    final gateway = await ref.watch(thuKitNetworkGatewayProvider.future);
    final profiles = await gateway.profiles();
    if (!ref.mounted || generation != _generation) {
      throw StateError('网络资料会话已改变');
    }
    return profiles;
  }

  void _notifySyncUpdated() {
    _notifyingSync = true;
    try {
      ServiceDataSyncBus.instance.notifyMany(_syncServiceIds);
    } finally {
      _lastUseregRevision = ServiceDataSyncBus.instance.revisionOf('usereg');
      _lastTunetRevision = ServiceDataSyncBus.instance.revisionOf('tunet');
      _notifyingSync = false;
    }
  }

  Future<void> refresh() async {
    final gateway = await ref.read(thuKitNetworkGatewayProvider.future);
    final generation = _generation;
    final profiles = await gateway.profiles();
    if (!ref.mounted || generation != _generation) return;
    state = AsyncData(profiles);
    _notifySyncUpdated();
  }

  /// Saves one local profile and refreshes the visible list. This makes no
  /// network request and changes no session.
  Future<sdk.NetworkProfile> saveProfile({
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  }) async {
    final gateway = await ref.read(thuKitNetworkGatewayProvider.future);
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
    final gateway = await ref.read(thuKitNetworkGatewayProvider.future);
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
    final gateway = await ref.read(thuKitNetworkGatewayProvider.future);
    final deleted = await gateway.deleteProfile(id);
    if (deleted) await refresh();
    return deleted;
  }

  /// Prepares one explicit form fill. The handle is bound to this Client and
  /// the profile's current revision.
  Future<sdk.PreparedNetworkProfile> prepareFill(String id) async {
    final gateway = await ref.read(thuKitNetworkGatewayProvider.future);
    return gateway.prepareFill(id);
  }
}

/// TUNet portal evidence and explicit portal operations live outside the
/// profile list because they never edit local fill data. Tsinghua Secure's
/// system EAP state is not observable here: the portal result must not be
/// promoted to a Wi-Fi connection state.
final thuKitPortalControllerProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitPortalController,
      sdk.PortalObservation?
    >(ThuKitPortalController.new, retry: (_, _) => null);

class ThuKitPortalController extends AsyncNotifier<sdk.PortalObservation?> {
  static const _syncServiceId = 'tunet';

  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<sdk.PortalObservation?> build() async {
    final generation = ++_generation;
    _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(_syncServiceId);
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextRevision == _lastSyncRevision && nextResetGen == lastResetGen) {
        return;
      }
      _lastSyncRevision = nextRevision;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });
    return null;
  }

  void _notifySyncUpdated() {
    _notifyingSync = true;
    try {
      ServiceDataSyncBus.instance.notifyUpdated(_syncServiceId);
    } finally {
      _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      _notifyingSync = false;
    }
  }

  /// One explicit portal-registration observation. It reports only whether
  /// the portal registered the current local IPv4; it is not a connectivity
  /// or Tsinghua Secure state.
  Future<sdk.PortalObservation> observe() async {
    final gateway = await ref.read(thuKitNetworkGatewayProvider.future);
    final observation = await gateway.observePortalStatus();
    if (ref.mounted) {
      state = AsyncData(observation);
      _notifySyncUpdated();
    }
    return observation;
  }

  /// One explicit TUNet portal connection with a prepared profile. A
  /// `systemWifiEap` profile is rejected by the SDK before any request.
  Future<sdk.PortalConnectionResult> connect({
    required sdk.PreparedNetworkProfile profile,
    String? password,
  }) async {
    final gateway = await ref.read(thuKitNetworkGatewayProvider.future);
    final result = await gateway.connectPortal(
      profile: profile,
      password: password,
    );
    if (ref.mounted) {
      state = const AsyncData(null);
      _notifySyncUpdated();
    }
    return result;
  }

  /// One explicit disconnect of the TUNet target already proven by this
  /// Client. It never disconnects Wi-Fi.
  Future<sdk.PortalConnectionResult> disconnect() async {
    final gateway = await ref.read(thuKitNetworkGatewayProvider.future);
    final result = await gateway.disconnectPortal();
    if (ref.mounted) {
      state = const AsyncData(null);
      _notifySyncUpdated();
    }
    return result;
  }
}
