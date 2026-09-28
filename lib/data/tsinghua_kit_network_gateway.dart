import 'package:tsinghua_kit/core.dart' show TsinghuaKitClient;
import 'package:tsinghua_kit/network.dart' as sdk;

import 'tsinghua_kit_failure.dart';

/// Narrow application-facing surface over the SDK's local campus-network
/// operations.
///
/// Local network profiles are fill data, not an Auth account: saving one
/// changes no session and connects nothing. Portal operations are explicit
/// user actions; only a `portal` profile may be used for a TUNet connection,
/// and a `systemWifiEap` profile is fill data for the operating system's own
/// Wi-Fi adapter. The current Tsinghua Secure connection state cannot be
/// inferred from any portal result and is not exposed here.
abstract interface class TsinghuaKitNetworkGateway {
  /// Reads only whether the TUNet portal registered the current local IPv4.
  Future<sdk.PortalObservation> observePortalStatus();

  /// Lists saved local profile labels and methods. Account names and
  /// passwords are not part of this ordinary list result.
  Future<List<sdk.NetworkProfile>> profiles();

  /// Saves one local profile. A password is written only when explicitly
  /// supplied; no network request or connection attempt is made.
  Future<sdk.NetworkProfile> saveProfile({
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  });

  /// Replaces the selected profile values and invalidates earlier fill
  /// handles.
  Future<sdk.NetworkProfile> updateProfile({
    required String id,
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  });

  /// Removes a local profile without changing Auth or current network state.
  Future<bool> deleteProfile(String id);

  /// Prepares non-secret account fields for one explicit application-form
  /// fill. The returned handle is bound to this Client and profile revision.
  Future<sdk.PreparedNetworkProfile> prepareFill(String id);

  /// Explicitly attempts the prepared profile's TUNet Portal connection.
  /// [password], when supplied, is used for this attempt only and never
  /// saved.
  Future<sdk.PortalConnectionResult> connectPortal({
    required sdk.PreparedNetworkProfile profile,
    String? password,
  });

  /// Explicitly disconnects the TUNet target previously proven by this same
  /// Client. It does not disconnect Wi-Fi or a Tsinghua Secure system
  /// profile.
  Future<sdk.PortalConnectionResult> disconnectPortal();
}

/// Adapts the app-scope client's network operations to
/// [TsinghuaKitNetworkGateway]. It converts SDK errors into
/// [TsinghuaKitFailure] and never owns the client's lifetime.
final class ClientNetworkGateway implements TsinghuaKitNetworkGateway {
  const ClientNetworkGateway(this._client);

  final TsinghuaKitClient _client;

  @override
  Future<sdk.PortalObservation> observePortalStatus() =>
      TsinghuaKitFailure.guard(() => _client.network.observePortalStatus());

  @override
  Future<List<sdk.NetworkProfile>> profiles() =>
      TsinghuaKitFailure.guard(() => _client.network.profiles.list());

  @override
  Future<sdk.NetworkProfile> saveProfile({
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  }) => TsinghuaKitFailure.guard(
    () => _client.network.profiles.save(
      label: label,
      username: username,
      method: method,
      passwordToSave: passwordToSave,
    ),
  );

  @override
  Future<sdk.NetworkProfile> updateProfile({
    required String id,
    required String label,
    required String username,
    required sdk.NetworkAccessMethod method,
    String? passwordToSave,
  }) => TsinghuaKitFailure.guard(
    () => _client.network.profiles.update(
      id: id,
      label: label,
      username: username,
      method: method,
      passwordToSave: passwordToSave,
    ),
  );

  @override
  Future<bool> deleteProfile(String id) =>
      TsinghuaKitFailure.guard(() => _client.network.profiles.delete(id));

  @override
  Future<sdk.PreparedNetworkProfile> prepareFill(String id) =>
      TsinghuaKitFailure.guard(() => _client.network.profiles.prepareFill(id));

  @override
  Future<sdk.PortalConnectionResult> connectPortal({
    required sdk.PreparedNetworkProfile profile,
    String? password,
  }) => TsinghuaKitFailure.guard(
    () => _client.network.connectPortal(profile: profile, password: password),
  );

  @override
  Future<sdk.PortalConnectionResult> disconnectPortal() =>
      TsinghuaKitFailure.guard(() => _client.network.disconnectPortal());
}
