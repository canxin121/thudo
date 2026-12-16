import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/src/rust/api/runtime.dart' as native;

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

class _StatusCoalescingNativeFixture extends Fake implements native.CampusRuntime {
  final List<Completer<native.CampusRuntimeStatusDto>> pending = [];
  int statusCalls = 0;

  @override
  Future<native.CampusRuntimeStatusDto> status() {
    statusCalls++;
    final completer = Completer<native.CampusRuntimeStatusDto>();
    pending.add(completer);
    return completer.future;
  }
}

native.CampusRuntimeStatusDto _authenticatedStatus(String username) =>
    native.CampusRuntimeStatusDto(
      state: 'authenticated',
      username: username,
      secondFactorMethods: const [],
      overviewAvailable: true,
      automaticRecoveryEnabled: true,
    );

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

  test(
    'FrbCampusRuntimeGateway.status coalesces concurrent in-flight calls and re-fetches after completion',
    () async {
      final runtime = _StatusCoalescingNativeFixture();
      final gateway = FrbCampusRuntimeGateway(runtime);
      addTearDown(gateway.disposeLifecycle);

      final first = gateway.status();
      final second = gateway.status();
      final hydrated = gateway.hydrateLocalSession();
      expect(identical(first, second), isTrue);
      expect(identical(first, hydrated), isTrue);
      expect(runtime.statusCalls, 1);

      final expectedFirst = _authenticatedStatus('first-user');
      runtime.pending.single.complete(expectedFirst);
      final results = await Future.wait([first, second, hydrated]);
      expect(results, [expectedFirst, expectedFirst, expectedFirst]);

      final next = gateway.status();
      expect(runtime.statusCalls, 2);
      final expectedSecond = _authenticatedStatus('second-user');
      runtime.pending.last.complete(expectedSecond);
      expect(await next, expectedSecond);
    },
  );

  test(
    'FrbCampusRuntimeGateway.status clears in-flight state after failure so subsequent calls can succeed',
    () async {
      final runtime = _StatusCoalescingNativeFixture();
      final gateway = FrbCampusRuntimeGateway(runtime);
      addTearDown(gateway.disposeLifecycle);

      final first = gateway.status();
      final second = gateway.status();
      expect(runtime.statusCalls, 1);

      final firstCheck = expectLater(first, throwsStateError);
      final secondCheck = expectLater(second, throwsStateError);
      runtime.pending.single.completeError(
        StateError('登录恢复权限暂时不可读，已暂停在线请求，请稍后重试'),
      );
      await Future.wait([firstCheck, secondCheck]);

      final retry = gateway.status();
      expect(runtime.statusCalls, 2);
      final recovered = _authenticatedStatus('recovered-user');
      runtime.pending.last.complete(recovered);
      expect(await retry, recovered);
    },
  );
}
