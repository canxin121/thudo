import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thyou/app.dart';
import 'package:thyou/src/rust/frb_generated.dart';
import 'package:thyou/features/shell/app_bootstrap.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ThyouBootstrap(
      initialize: () => RustLib.init(),
      child: const ProviderScope(child: ThyouApp()),
    ),
  );
}
