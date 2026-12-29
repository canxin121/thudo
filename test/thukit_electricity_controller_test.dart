import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/thukit_electricity_read.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_read.dart';
import 'package:thudo/state/thukit_electricity_controller.dart';
import 'package:thukit/electricity.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

provenance.ReadMetadata _metadata({
  provenance.ReadSource source = provenance.ReadSource.live,
}) => provenance.ReadMetadata(
  source: source,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeElectricityRead implements ThuKitElectricityRead {
  int remainderReads = 0;
  int historyReads = 0;
  Object? Function(String operation)? failureFor;

  @override
  Future<provenance.ReadResult<sdk.ElectricityRemainder>> remainder({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    remainderReads++;
    final failure = failureFor?.call('remainder');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: const sdk.ElectricityRemainder(value: 42.5, updateTime: '2026-09-26 08:00'),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.ElectricityPaymentHistory>> paymentHistory({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    historyReads++;
    return provenance.ReadResult(
      data: sdk.ElectricityPaymentHistory(
        isEmpty: true,
        records: const [],
      ),
      metadata: _metadata(source: provenance.ReadSource.clientCache),
    );
  }
}

ProviderContainer _containerFor(_FakeElectricityRead read) {
  final container = ProviderContainer(
    overrides: [
      thuKitElectricityReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the remainder loads once and refreshes explicitly', () async {
    final read = _FakeElectricityRead();
    final container = _containerFor(read);

    final loaded = await container.read(
      thuKitElectricityRemainderProvider.future,
    );
    expect(loaded.data.value, 42.5);
    expect(loaded.data.updateTime, '2026-09-26 08:00');
    expect(loaded.isComplete, isTrue);
    expect(read.remainderReads, 1);

    await container
        .read(thuKitElectricityRemainderProvider.notifier)
        .refresh();
    expect(read.remainderReads, 2);
  });

  test('an empty history keeps the SDK empty evidence and cache source',
      () async {
    final read = _FakeElectricityRead();
    final container = _containerFor(read);

    final history = await container.read(
      thuKitElectricityHistoryProvider.future,
    );
    expect(history.data.isEmpty, isTrue);
    expect(history.data.records, isEmpty);
    expect(history.fromCache, isTrue);
    expect(read.historyReads, 1);
  });

  test('electricity failures map through shared codes', () async {
    final read = _FakeElectricityRead();
    read.failureFor = (operation) => operation == 'remainder'
        ? const ThuKitFailure(
            service: 'electricity',
            code: 'network_unavailable',
          )
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(thuKitElectricityRemainderProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<ThuKitFailure>());
    expect(electricityFailureMessage(thrown!), '网络连接失败，请稍后重试');
    expect(
      electricityFailureMessage(StateError('raw detail')),
      '电费读取失败，请稍后重试',
    );
  });

  test('refresh failure preserves existing cached value via SWR state', () async {
    final read = _FakeElectricityRead();
    final container = _containerFor(read);
    final sub = container.listen(thuKitElectricityRemainderProvider, (_, _) {});
    addTearDown(sub.close);

    final initial = await container.read(thuKitElectricityRemainderProvider.future);
    expect(initial, isNotNull);

    read.failureFor = (operation) => operation == 'remainder'
        ? const ThuKitFailure(
            service: 'electricity',
            code: 'network_error',
          )
        : null;
    await container.read(thuKitElectricityRemainderProvider.notifier).refresh();
    final afterError = container.read(thuKitElectricityRemainderProvider);
    expect(afterError.hasError, isTrue);
    expect(afterError.hasValue, isTrue);
    expect(afterError.value, isNotNull);
  });
}
