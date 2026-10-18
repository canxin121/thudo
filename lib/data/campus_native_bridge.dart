import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import '../src/rust/frb_generated.dart';

/// Shares both a pending initialization and its successful result. A failure
/// remains an error, but a later explicit service retry can try again.
class NativeBridgeInitialization {
  NativeBridgeInitialization(this._initialize);

  final Future<void> Function() _initialize;
  Future<void>? _pending;

  Future<void> ensureReady() => _pending ??= _run();

  Future<void> _run() async {
    try {
      await Future<void>.sync(_initialize);
    } on Object {
      _pending = null;
      rethrow;
    }
  }
}

class CampusNativeBridgeException implements Exception {
  const CampusNativeBridgeException(this.cause);

  final Object cause;
  static const message = '校园服务暂时无法连接，请重试连接';

  @override
  String toString() => message;
}

/// Resolve from the executable, never from the working directory. Finder,
/// `open`, and Flutter tooling can launch the same bundle with different cwd.
Uri macosCampusRuntimeLibrary(String executable) =>
    Uri.file(executable).resolve('../Frameworks/libshuimuli_campus_runtime.dylib');

final _campusBridge = NativeBridgeInitialization(() async {
  try {
    // The App gateway and SDK use the same engine source, with different
    // generated FFI tables. Load the campus table explicitly; the SDK
    // framework supplies account-independent laundry.
    final library = Platform.isMacOS
        ? ExternalLibrary.open(
            macosCampusRuntimeLibrary(Platform.resolvedExecutable).toFilePath(),
          )
        : null;
    await RustLib.init(externalLibrary: library);
  } on Object catch (error, stack) {
    // FRB sets its state before executing Rust initializers. Release that
    // partial state so an explicit retry cannot fail with "initialized twice".
    RustLib.dispose();
    Error.throwWithStackTrace(CampusNativeBridgeException(error), stack);
  }
});

Future<void> initializeCampusNativeBridge() => _campusBridge.ensureReady();
