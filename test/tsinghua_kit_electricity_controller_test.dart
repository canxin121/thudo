import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/tsinghua_kit_electricity_read.dart';
import 'package:shuimuli/data/tsinghua_kit_failure.dart';
import 'package:shuimuli/data/tsinghua_kit_read.dart';
import 'package:shuimuli/state/tsinghua_kit_electricity_controller.dart';
import 'package:tsinghua_kit/electricity.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

provenance.ReadMetadata _metadata({
  provenance.ReadSource source = provenance.ReadSource.live,
}) => provenance.ReadMetadata(
  source: source,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeElectricityRead implements TsinghuaKitElectricityRead {
  int remainderReads = 0;
  int historyReads = 0;
  Object? Function(String operation)? failureFor;

  @override
  Future<provenance.ReadResult<sdk.ElectricityRemainder>> remainder() async {
    remainderReads++;
    final failure = failureFor?.call('remainder');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: const sdk.ElectricityRemainder(value: 42.5, updateTime: '2026-09-26 08:00'),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.ElectricityPaymentHistory>>
  paymentHistory() async {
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
      tsinghuaKitElectricityReadProvider.overrideWith((ref) async => read),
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
      tsinghuaKitElectricityRemainderProvider.future,
    );
    expect(loaded.data.value, 42.5);
    expect(loaded.data.updateTime, '2026-09-26 08:00');
    expect(loaded.isComplete, isTrue);
    expect(read.remainderReads, 1);

    await container
        .read(tsinghuaKitElectricityRemainderProvider.notifier)
        .refresh();
    expect(read.remainderReads, 2);
  });

  test('an empty history keeps the SDK empty evidence and cache source',
      () async {
    final read = _FakeElectricityRead();
    final container = _containerFor(read);

    final history = await container.read(
      tsinghuaKitElectricityHistoryProvider.future,
    );
    expect(history.data.isEmpty, isTrue);
    expect(history.data.records, isEmpty);
    expect(history.fromCache, isTrue);
    expect(read.historyReads, 1);
  });

  test('electricity failures map through shared codes', () async {
    final read = _FakeElectricityRead();
    read.failureFor = (operation) => operation == 'remainder'
        ? const TsinghuaKitFailure(
            service: 'electricity',
            code: 'network_unavailable',
          )
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(tsinghuaKitElectricityRemainderProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<TsinghuaKitFailure>());
    expect(electricityFailureMessage(thrown!), '网络连接失败，请稍后重试');
    expect(
      electricityFailureMessage(StateError('raw detail')),
      '电费读取失败，请稍后重试',
    );
  });
}
