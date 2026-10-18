import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/runtime_lifecycle.dart';
import 'package:shuimuli/src/rust/api/runtime.dart';

CampusRuntimeStatusDto status([String state = 'authenticated']) =>
    CampusRuntimeStatusDto(
      state: state,
      username: state == 'signed_out' ? null : 'fixture-user',
      secondFactorMethods: const [],
      overviewAvailable: true,
      automaticRecoveryEnabled: false,
    );

void main() {
  test(
    'experience queue shares pending read and one status observation',
    () async {
      var calls = 0;
      var statuses = 0;
      final queue = RuntimeOperationLifecycle(
        readStatus: () async {
          statuses++;
          return status();
        },
      );
      addTearDown(queue.dispose);
      final pending = Completer<int>();
      final first = queue.run(() {
        calls++;
        return pending.future;
      }, coalesceKey: 'same');
      final second = queue.run(() async {
        calls++;
        return 99;
      }, coalesceKey: 'same');
      expect(identical(first, second), isTrue);
      await Future<void>.delayed(Duration.zero);
      pending.complete(7);
      expect(await Future.wait([first, second]), [7, 7]);
      expect(calls, 1);
      expect(statuses, 1);
      expect(
        await queue.run(() async {
          calls++;
          return 8;
        }, coalesceKey: 'same'),
        8,
      );
      expect(calls, 2); // Completed results are not a second Dart data cache.
    },
  );

  test(
    'experience queue promotes selected preview ahead of other speculation',
    () async {
      final queue = RuntimeOperationLifecycle(readStatus: () async => status());
      addTearDown(queue.dispose);
      final order = <String>[];
      final blocker = Completer<void>();
      final running = queue.run(() => blocker.future);
      await Future<void>.delayed(Duration.zero);
      final background = queue.run(
        () async {
          order.add('background');
          return 1;
        },
        coalesceKey: 'background',
        priority: RuntimeOperationPriority.prefetch,
      );
      final preview = queue.run(
        () async {
          order.add('selected');
          return 2;
        },
        coalesceKey: 'selected',
        priority: RuntimeOperationPriority.prefetch,
      );
      final foreground = queue.run(() async => 9, coalesceKey: 'selected');
      expect(identical(preview, foreground), isTrue);
      blocker.complete();
      await Future.wait<dynamic>([running, background, preview, foreground]);
      expect(order, ['selected', 'background']);
    },
  );

  test(
    'experience queue cancels undispatched speculation without cancelling selected read',
    () async {
      final queue = RuntimeOperationLifecycle(readStatus: () async => status());
      addTearDown(queue.dispose);
      final blocker = Completer<void>();
      final running = queue.run(() => blocker.future);
      await Future<void>.delayed(Duration.zero);
      var cancelledCalls = 0;
      final background = queue.run(() async {
        cancelledCalls++;
        return 1;
      }, priority: RuntimeOperationPriority.prefetch);
      final rejected = expectLater(background, throwsStateError);
      final preview = queue.run(
        () async => 2,
        coalesceKey: 'selected',
        priority: RuntimeOperationPriority.prefetch,
      );
      final foreground = queue.run(() async => 99, coalesceKey: 'selected');
      queue.cancelQueuedPrefetch();
      blocker.complete();
      await running;
      await rejected;
      expect(await preview, 2);
      expect(await foreground, 2);
      expect(cancelledCalls, 0);
    },
  );

  test(
    'experience queue logout rejects old active and queued account reads',
    () async {
      var current = status();
      final queue = RuntimeOperationLifecycle(readStatus: () async => current);
      addTearDown(queue.dispose);
      final pending = Completer<int>();
      final active = queue.run(() => pending.future, accountBound: true);
      final activeCheck = expectLater(active, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      var calls = 0;
      final queued = queue.run(() async {
        calls++;
        return 2;
      }, accountBound: true);
      final queuedCheck = expectLater(queued, throwsStateError);
      final logout = queue.run(() async {
        current = status('signed_out');
      }, sessionBoundary: true);
      pending.complete(1);
      await Future.wait([activeCheck, queuedCheck, logout]);
      expect(calls, 0);
    },
  );

  test(
    'experience queue status listener boundary invalidates result before delivery',
    () async {
      final queue = RuntimeOperationLifecycle(readStatus: () async => status());
      addTearDown(queue.dispose);
      queue.changes.listen((_) => queue.dispose());
      await expectLater(
        queue.run(() async => 'old value', accountBound: true),
        throwsStateError,
      );
    },
  );

  test(
    'experience queue keeps error and does not poison subsequent retry',
    () async {
      final queue = RuntimeOperationLifecycle(readStatus: () async => status());
      addTearDown(queue.dispose);
      await expectLater(
        queue.run<int>(
          () async => throw StateError('fixture'),
          coalesceKey: 'read',
        ),
        throwsStateError,
      );
      expect(await queue.run(() async => 3, coalesceKey: 'read'), 3);
    },
  );
}
