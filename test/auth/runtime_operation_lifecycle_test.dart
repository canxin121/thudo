import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/runtime_lifecycle.dart';
import 'package:shuimuli/src/rust/api/runtime.dart';

CampusRuntimeStatusDto status(String state) => CampusRuntimeStatusDto(
  state: state,
  username: state == 'signed_out' ? null : 'fixture-user',
  secondFactorMethods: state == 'requires_second_factor' ? ['wechat'] : [],
  overviewAvailable: false,
  automaticRecoveryEnabled: false,
);

void main() {
  test(
    'lifecycle operation: publishes backend expiry even when business read throws',
    () async {
      final lifecycle = RuntimeOperationLifecycle(
        readStatus: () async => status('expired'),
      );
      addTearDown(lifecycle.dispose);
      final events = <String>[];
      lifecycle.changes.listen((value) => events.add(value.state));
      final failure = StateError('fixture read failure');
      await expectLater(
        lifecycle.run<int>(() async => throw failure),
        throwsA(same(failure)),
      );
      expect(events, ['expired']);
    },
  );

  test(
    'lifecycle operation: stale cache success still publishes backend auth state',
    () async {
      final lifecycle = RuntimeOperationLifecycle(
        readStatus: () async => status('expired'),
      );
      addTearDown(lifecycle.dispose);
      final events = <String>[];
      lifecycle.changes.listen((value) => events.add(value.state));
      expect(
        await lifecycle.run(() async => 'fixture-cache', accountBound: true),
        'fixture-cache',
      );
      expect(events, ['expired']);
    },
  );

  test(
    'lifecycle operation: logout discards late and queued business results',
    () async {
      var backend = status('authenticated');
      final lifecycle = RuntimeOperationLifecycle(
        readStatus: () async => backend,
      );
      addTearDown(lifecycle.dispose);
      final events = <String>[];
      lifecycle.changes.listen((value) => events.add(value.state));
      final pending = Completer<int>();
      final first = lifecycle.run(() => pending.future, accountBound: true);
      final firstCheck = expectLater(first, throwsA(isA<StateError>()));
      await Future<void>.delayed(Duration.zero);
      var queuedCalls = 0;
      final queued = lifecycle.run(() async {
        queuedCalls++;
        return 2;
      });
      final queuedCheck = expectLater(queued, throwsA(isA<StateError>()));
      final logout = lifecycle.run(() async {
        backend = status('signed_out');
        return backend;
      }, sessionBoundary: true);
      pending.complete(1);
      await firstCheck;
      await queuedCheck;
      await logout;
      expect(queuedCalls, 0);
      expect(events, ['signed_out']);
    },
  );

  test(
    'lifecycle operation: status failure cannot manufacture successful auth',
    () async {
      final lifecycle = RuntimeOperationLifecycle(
        readStatus: () async => throw StateError('unavailable'),
      );
      addTearDown(lifecycle.dispose);
      final events = <String>[];
      lifecycle.changes.listen((value) => events.add(value.state));
      await expectLater(
        lifecycle.run(() async => 1),
        throwsA(isA<StateError>()),
      );
      expect(events, isEmpty);
    },
  );

  test(
    'lifecycle operation: original failure survives unavailable status',
    () async {
      final lifecycle = RuntimeOperationLifecycle(
        readStatus: () async => throw StateError('unavailable'),
      );
      addTearDown(lifecycle.dispose);
      final failure = StateError('original');
      await expectLater(
        lifecycle.run<int>(() async => throw failure),
        throwsA(same(failure)),
      );
    },
  );

  test(
    'lifecycle operation: operation and status snapshots remain serialized',
    () async {
      final calls = <String>[];
      final lifecycle = RuntimeOperationLifecycle(
        readStatus: () async {
          calls.add('status');
          return status('authenticated');
        },
      );
      addTearDown(lifecycle.dispose);
      final one = lifecycle.run(() async {
        calls.add('one');
        return 1;
      });
      final two = lifecycle.run(() async {
        calls.add('two');
        return 2;
      });
      expect(await Future.wait([one, two]), [1, 2]);
      expect(calls, ['one', 'status', 'two', 'status']);
    },
  );

  test(
    'lifecycle operation: revoked backend does not return account-bound data',
    () async {
      final lifecycle = RuntimeOperationLifecycle(
        readStatus: () async => status('signed_out'),
      );
      addTearDown(lifecycle.dispose);
      await expectLater(
        lifecycle.run(() async => 'old-account-data', accountBound: true),
        throwsA(isA<StateError>()),
      );
    },
  );
}
