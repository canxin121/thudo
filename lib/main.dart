import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/logging/app_log_service.dart';
import 'package:thudo/core/logging/rust_log_bridge.dart';
import 'package:thudo/core/logging/thukit_rust_log_adapter.dart';
import 'package:thukit/thukit.dart' show ThuKitLogLevel;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLogService.instance.init();
  try {
    RustLogBridge.instance.attachAdapter(
      ThuKitRustLogAdapter(
        level: kDebugMode ? ThuKitLogLevel.debug : ThuKitLogLevel.info,
      ),
    );
  } on Object {
    // Non-fatal: app still launches if native bridge is unavailable in tests.
  }
  runApp(
    ProviderScope(
      retry: (_, _) => null,
      child: const ThudoApp(),
    ),
  );
}
