import 'package:thukit/auth.dart';
import 'package:thukit/core.dart';
import 'package:thukit/network.dart';
import 'package:thukit/overview.dart' as overview_api;
import 'package:thukit/read.dart' as read_api;
import 'package:thukit/service_hall.dart';

/// Compile-time consumer check for the public package entry points.
///
/// This smoke program constructs no Client and performs no login or network
/// request. Run it with `flutter analyze tool/thukit_consumer_smoke.dart`.
Future<ThuKitClient> createClient() => ThuKit.createClient();

Future<ThuKitClient> createClientWithLocalNetworkProfiles({
  required String privateDataDirectory,
}) => ThuKit.createClient(
  networkProfiles: NetworkProfilePersistence.jsonDirectory(
    root: privateDataDirectory,
    namespace: 'org.example.consumer-smoke',
  ),
);

void disposeClient(ThuKitClient client) => client.dispose();

bool isDisposed(ThuKitClient client) => client.isDisposed;

Future<AuthStatus> readAuth(AuthClient auth) => auth.status();

Future<List<NetworkProfile>> listProfiles(NetworkProfilesClient profiles) =>
    profiles.list();

Future<read_api.ReadResult<ServiceHallPending>> readPending(
  ServiceHallClient serviceHall,
  ServiceHallReadPolicy policy,
) => serviceHall.pending(policy: policy);

Future<overview_api.ReadResult<overview_api.DailyOverview>> readCampusDay(
  overview_api.OverviewClient overview,
  String isoDate,
) => overview.day(isoDate, policy: overview_api.ReadPolicy.cacheOnly);

void main() {}
