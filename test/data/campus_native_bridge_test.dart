import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/campus_native_bridge.dart';

void main() {
  test('native bridge shares pending and completed initialization', () async {
    var attempts = 0;
    final pending = Completer<void>();
    final bridge = NativeBridgeInitialization(() {
      attempts++;
      return pending.future;
    });
    final first = bridge.ensureReady();
    expect(identical(first, bridge.ensureReady()), isTrue);
    expect(attempts, 1);
    pending.complete();
    await first;
    await bridge.ensureReady();
    expect(attempts, 1);
  });

  test(
    'native bridge propagates failure and allows an explicit retry',
    () async {
      var attempts = 0;
      final bridge = NativeBridgeInitialization(() async {
        if (++attempts == 1) throw StateError('synthetic native load failure');
      });
      await expectLater(bridge.ensureReady(), throwsStateError);
      expect(attempts, 1);
      await bridge.ensureReady();
      await bridge.ensureReady();
      expect(attempts, 2);
    },
  );

  test(
    'synchronous loader failure does not poison later initialization',
    () async {
      var attempts = 0;
      final bridge = NativeBridgeInitialization(() {
        if (++attempts == 1) throw StateError('synthetic synchronous failure');
        return Future.value();
      });
      await expectLater(bridge.ensureReady(), throwsStateError);
      await bridge.ensureReady();
      expect(attempts, 2);
    },
  );

  test('macOS bridge resolves the distinct library inside a movable bundle', () {
    expect(
      macosCampusRuntimeLibrary(
        '/Applications/水木里 App.app/Contents/MacOS/shuimuli',
      ).toFilePath(),
      '/Applications/水木里 App.app/Contents/Frameworks/libshuimuli_campus_runtime.dylib',
    );
  });
}
