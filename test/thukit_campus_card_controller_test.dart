import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/thukit_campus_card_read.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/state/thukit_campus_card_controller.dart';
import 'package:thukit/campus_card.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

provenance.ReadMetadata _metadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeCampusCardRead implements ThuKitCampusCardRead {
  int accountReads = 0;
  final transactionCalls =
      <({String startDate, String endDate, sdk.CampusCardTransactionType type})>[];
  final submittedPasswords = <String>[];
  Object? Function(String operation)? failureFor;

  @override
  Future<provenance.ReadResult<sdk.CampusCardAccount>> account({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    accountReads++;
    final failure = failureFor?.call('account');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: sdk.CampusCardAccount(
        displayName: '测试同学',
        departmentName: '计算机系',
        departmentId: BigInt.from(11),
        effectiveAt: '2026-09-01',
        validUntil: '2027-09-01',
        balanceCents: BigInt.from(12345),
        cardStatus: '正常',
        lastTransactionAt: '2026-09-25 12:00',
        dailyLimitCents: BigInt.from(20000),
        oneTimeLimitCents: BigInt.from(5000),
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.CampusCardTransactions>> transactions({
    required String startDate,
    required String endDate,
    sdk.CampusCardTransactionType type = sdk.CampusCardTransactionType.any,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    transactionCalls.add((
      startDate: startDate,
      endDate: endDate,
      type: type,
    ));
    return provenance.ReadResult(
      data: sdk.CampusCardTransactions(
        startDate: startDate,
        endDate: endDate,
        transactionType: type,
        items: [
          sdk.CampusCardTransaction(
            summary: '消费',
            occurredAt: '2026-09-25 12:00',
            postBalanceCents: BigInt.from(12345),
            amountCents: BigInt.from(-800),
            merchantAddress: '食堂',
            transactionName: '餐饮消费',
          ),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<sdk.CampusCardInteraction?> pendingInteraction() async =>
      sdk.CampusCardInteraction.passwordRequired;

  @override
  Future<void> submitPassword(String password) async {
    submittedPasswords.add(password);
  }

  @override
  Future<bool> cancelPasswordChallenge() async => true;
}

ProviderContainer _containerFor(_FakeCampusCardRead read) {
  final container = ProviderContainer(
    overrides: [
      thuKitCampusCardReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the card account loads once and refreshes explicitly', () async {
    final read = _FakeCampusCardRead();
    final container = _containerFor(read);

    final loaded = await container.read(
      thuKitCampusCardAccountProvider.future,
    );
    expect(loaded.data.displayName, '测试同学');
    expect(loaded.data.balanceCents, BigInt.from(12345));
    expect(read.accountReads, 1);

    await container
        .read(thuKitCampusCardAccountProvider.notifier)
        .refresh();
    expect(read.accountReads, 2);
  });

  test('a transaction window passes through with the selected type', () async {
    final read = _FakeCampusCardRead();
    final container = _containerFor(read);
    await container.read(thuKitCampusCardAccountProvider.future);
    final notifier = container.read(thuKitCampusCardAccountProvider.notifier);

    final defaultType = await notifier.loadTransactions(
      startDate: '2026-09-01',
      endDate: '2026-09-07',
    );
    expect(defaultType.data.transactionType, sdk.CampusCardTransactionType.any);
    expect(defaultType.data.items.single.merchantAddress, '食堂');

    await notifier.loadTransactions(
      startDate: '2026-09-08',
      endDate: '2026-09-14',
      type: sdk.CampusCardTransactionType.consumption,
    );
    expect(read.transactionCalls, [
      (
        startDate: '2026-09-01',
        endDate: '2026-09-07',
        type: sdk.CampusCardTransactionType.any,
      ),
      (
        startDate: '2026-09-08',
        endDate: '2026-09-14',
        type: sdk.CampusCardTransactionType.consumption,
      ),
    ]);
  });

  test('the target password interaction is one-shot and cancellable',
      () async {
    final read = _FakeCampusCardRead();
    final container = _containerFor(read);
    await container.read(thuKitCampusCardAccountProvider.future);
    final notifier = container.read(thuKitCampusCardAccountProvider.notifier);

    expect(await notifier.pendingInteraction(),
        sdk.CampusCardInteraction.passwordRequired);

    await notifier.submitPassword('target-secret');
    expect(read.submittedPasswords, ['target-secret']);

    expect(await notifier.cancelPasswordChallenge(), isTrue);
  });

  test('a card session failure maps through the shared code table', () async {
    final read = _FakeCampusCardRead();
    read.failureFor = (operation) => operation == 'account'
        ? const ThuKitFailure(
            service: 'campus_card',
            code: 'session_expired',
          )
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(thuKitCampusCardAccountProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<ThuKitFailure>());
    expect(campusCardFailureMessage(thrown!), '登录会话已过期，请重新登录');
    expect(
      campusCardFailureMessage(StateError('raw detail')),
      '校园卡读取失败，请稍后重试',
    );
  });

  test('submitPassword notifies campus_card sync bus and invalidates account state', () async {
    final read = _FakeCampusCardRead();
    final container = _containerFor(read);
    final sub = container.listen(thuKitCampusCardAccountProvider, (_, _) {});
    addTearDown(sub.close);

    await container.read(thuKitCampusCardAccountProvider.future);
    expect(read.accountReads, 1);

    final revBefore = ServiceDataSyncBus.instance.revisionOf('campus_card');
    await container
        .read(thuKitCampusCardAccountProvider.notifier)
        .submitPassword('target-secret');
    expect(ServiceDataSyncBus.instance.revisionOf('campus_card'), revBefore + 1);

    await container.read(thuKitCampusCardAccountProvider.future);
    expect(read.accountReads, 2);
  });

  test('refresh failure preserves existing cached value via SWR state', () async {
    final read = _FakeCampusCardRead();
    final container = _containerFor(read);
    final sub = container.listen(thuKitCampusCardAccountProvider, (_, _) {});
    addTearDown(sub.close);

    final initial = await container.read(thuKitCampusCardAccountProvider.future);
    expect(initial, isNotNull);

    read.failureFor = (operation) => operation == 'account'
        ? const ThuKitFailure(
            service: 'campus_card',
            code: 'network_error',
          )
        : null;
    await container.read(thuKitCampusCardAccountProvider.notifier).refresh();
    final afterError = container.read(thuKitCampusCardAccountProvider);
    expect(afterError.hasError, isTrue);
    expect(afterError.hasValue, isTrue);
    expect(afterError.value, isNotNull);
  });
}
