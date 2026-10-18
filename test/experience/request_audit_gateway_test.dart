import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/src/rust/api/runtime.dart' as native;

/// Implements the generated boundary without starting Rust or using an account.
class NativeFixture extends Fake implements native.CampusRuntime {
  final first = Completer<native.InfoNewsPageDto>();
  final calls = <(int, int, String?, String?)>[];
  @override
  Future<native.CampusRuntimeStatusDto> status() async =>
      const native.CampusRuntimeStatusDto(
        state: 'authenticated',
        username: 'fixture-account',
        secondFactorMethods: [],
        overviewAvailable: true,
        automaticRecoveryEnabled: false,
      );
  @override
  Future<native.InfoNewsPageDto> loadInfoNews({
    required int page,
    required int pageSize,
    String? sourceId,
    String? channelId,
  }) {
    calls.add((page, pageSize, sourceId, channelId));
    if (calls.length == 1) return first.future;
    return Future.error(StateError('synthetic read failure'));
  }
}

void main() {
  test(
    'experience request audit identical filtered reads share the native request',
    () async {
      final runtime = NativeFixture();
      final gateway = FrbCampusRuntimeGateway(runtime);
      addTearDown(gateway.disposeLifecycle);
      final a = gateway.loadInfoNews(
        page: 1,
        pageSize: 20,
        sourceId: 'source-a',
        channelId: 'channel-b',
      );
      final b = gateway.loadInfoNews(
        page: 1,
        pageSize: 20,
        sourceId: 'source-a',
        channelId: 'channel-b',
      );
      final ea = expectLater(a, throwsStateError);
      final eb = expectLater(b, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      expect(runtime.calls.length, 1);
      runtime.first.completeError(StateError('synthetic read failure'));
      await Future.wait([ea, eb]);
      expect(runtime.calls.length, 1);
    },
  );

  test(
    'experience request audit all filter dimensions survive coalescing without delimiter collisions',
    () async {
      final runtime = NativeFixture();
      final gateway = FrbCampusRuntimeGateway(runtime);
      addTearDown(gateway.disposeLifecycle);
      final a = gateway.loadInfoNews(
        page: 1,
        pageSize: 20,
        sourceId: 'a:b',
        channelId: 'c',
      );
      final b = gateway.loadInfoNews(
        page: 1,
        pageSize: 20,
        sourceId: 'a',
        channelId: 'b:c',
      );
      final c = gateway.loadInfoNews(
        page: 2,
        pageSize: 10,
        sourceId: 'a:b',
        channelId: 'c',
      );
      final checks = [
        expectLater(a, throwsStateError),
        expectLater(b, throwsStateError),
        expectLater(c, throwsStateError),
      ];
      await Future<void>.delayed(Duration.zero);
      runtime.first.completeError(StateError('synthetic read failure'));
      await Future.wait(checks);
      expect(runtime.calls, [
        (1, 20, 'a:b', 'c'),
        (1, 20, 'a', 'b:c'),
        (2, 10, 'a:b', 'c'),
      ]);
    },
  );

  test(
    'experience request audit completed failure never becomes a permanent cached Future',
    () async {
      final runtime = NativeFixture();
      final gateway = FrbCampusRuntimeGateway(runtime);
      addTearDown(gateway.disposeLifecycle);
      final first = gateway.loadInfoNews(
        page: 1,
        pageSize: 20,
        channelId: 'fixture',
      );
      final rejected = expectLater(first, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      runtime.first.completeError(StateError('synthetic read failure'));
      await rejected;
      await expectLater(
        gateway.loadInfoNews(page: 1, pageSize: 20, channelId: 'fixture'),
        throwsStateError,
      );
      expect(runtime.calls.length, 2);
    },
  );
}
