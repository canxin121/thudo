import 'package:tsinghua_kit/auth.dart';
import 'package:tsinghua_kit/core.dart';
import 'package:tsinghua_kit/network.dart';
import 'package:tsinghua_kit/overview.dart' as overview_api;
import 'package:tsinghua_kit/read.dart' as read_api;
import 'package:tsinghua_kit/service_hall.dart';

/// Compile-time consumer check for the public package entry points.
///
/// This smoke program constructs no Client and performs no login or network
/// request. Run it with `flutter analyze tool/tsinghua_kit_consumer_smoke.dart`.
Future<TsinghuaKitClient> createClient() => TsinghuaKit.createClient();

Future<TsinghuaKitClient> createClientWithLocalNetworkProfiles({
  required String privateDataDirectory,
}) => TsinghuaKit.createClient(
  networkProfiles: NetworkProfilePersistence.jsonDirectory(
    root: privateDataDirectory,
    namespace: 'org.example.consumer-smoke',
  ),
);

void disposeClient(TsinghuaKitClient client) => client.dispose();

bool isDisposed(TsinghuaKitClient client) => client.isDisposed;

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
