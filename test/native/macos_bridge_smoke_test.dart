import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/campus_native_bridge.dart';
import 'package:shuimuli/data/service_catalog_repository.dart';
import 'package:shuimuli/src/rust/api/runtime.dart' as campus;
import 'package:shuimuli/src/rust/api/service_catalog.dart' as catalog;
import 'package:shuimuli/src/rust/frb_generated.dart';
import 'package:tsinghua_kit/laundry.dart';

/// Opt-in App packaging check. Uses only local, stateless native calls and
/// creates no campus account/session or business-service request.
void main() {
  const bundle = String.fromEnvironment('SHUIMULI_MACOS_APP_BUNDLE');
  test(
    'packaged campus and SDK bridges both initialize and keep distinct FFI tables',
    () async {
      final library = macosCampusRuntimeLibrary('$bundle/Contents/MacOS/shuimuli');
      await RustLib.init(
        externalLibrary: ExternalLibrary.open(library.toFilePath()),
      );
      addTearDown(RustLib.dispose);
      expect(await campus.inferAcademicStage(username: 'fixture'), isNull);

      // Exercise the actual emitted capability vocabulary through the App
      // mapper. A new SDK permission type must not break the entire catalog.
      final services = ServiceCatalogMapper.fromBridge(
        await catalog.listServiceCatalog(),
      );
      expect(
        services.map((service) => service.id),
        containsAll(['learn', 'library', 'tunet']),
      );

      // The test runner supplies the SDK's packaged binary directory through
      // FRB_DART_LOAD_EXTERNAL_LIBRARY_NATIVE_LIB_DIR. This is the SDK's public
      // initialization path, not a mocked API or a second campus runtime.
      final providers = await LaundryClient.providers();
      expect(
        providers.map((item) => item.key),
        containsAll(['jieli', 'haile', 'xiaolan']),
      );
      expect(await campus.inferAcademicStage(username: 'fixture'), isNull);
    },
    skip: !Platform.isMacOS || bundle.isEmpty,
  );
}
