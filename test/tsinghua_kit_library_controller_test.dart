import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/tsinghua_kit_failure.dart';
import 'package:shuimuli/data/tsinghua_kit_library_read.dart';
import 'package:shuimuli/data/tsinghua_kit_read.dart';
import 'package:shuimuli/state/tsinghua_kit_library_controller.dart';
import 'package:tsinghua_kit/library.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

provenance.ReadMetadata _metadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeLibraryRead implements TsinghuaKitLibraryRead {
  int directoryReads = 0;
  Object? Function(String operation)? failureFor;

  @override
  Future<provenance.ReadResult<sdk.LibraryDirectory>> directory() async {
    directoryReads++;
    final failure = failureFor?.call('directory');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: sdk.LibraryDirectory(
        libraries: [
          sdk.LibraryPlace(
            name: '李文正馆',
            englishName: 'Li Wenzheng Library',
            isValid: true,
            totalSeats: BigInt.from(500),
            availableSeats: BigInt.from(120),
          ),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.LibraryFloors>> floors(
    sdk.LibraryReference library,
  ) =>
      throw UnimplementedError('library references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LibrarySections>> sections({
    required sdk.LibraryFloorReference floor,
    required sdk.LibraryDay day,
  }) =>
      throw UnimplementedError('floor references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LibraryTimeWindows>> timeWindows(
    sdk.LibrarySectionReference section,
  ) =>
      throw UnimplementedError('section references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LibraryAvailability>> seats(
    sdk.LibraryTimeWindowReference window,
  ) =>
      throw UnimplementedError('window references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LibrarySockets>> sockets(
    sdk.LibraryAvailabilityReference availability,
  ) =>
      throw UnimplementedError('availability references come from a real read');
}

ProviderContainer _containerFor(_FakeLibraryRead read) {
  final container = ProviderContainer(
    overrides: [
      tsinghuaKitLibraryReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the library directory loads once and refreshes explicitly', () async {
    final read = _FakeLibraryRead();
    final container = _containerFor(read);

    final loaded = await container.read(
      tsinghuaKitLibraryDirectoryProvider.future,
    );
    expect(loaded.data.libraries.single.name, '李文正馆');
    expect(loaded.data.libraries.single.availableSeats, BigInt.from(120));
    expect(loaded.isComplete, isTrue);
    expect(read.directoryReads, 1);

    await container
        .read(tsinghuaKitLibraryDirectoryProvider.notifier)
        .refresh();
    expect(read.directoryReads, 2);
  });

  test('a library session failure maps through the shared code table',
      () async {
    final read = _FakeLibraryRead();
    read.failureFor = (operation) => operation == 'directory'
        ? const TsinghuaKitFailure(
            service: 'library',
            code: 'session_expired',
          )
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(tsinghuaKitLibraryDirectoryProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<TsinghuaKitFailure>());
    expect(libraryFailureMessage(thrown!), '登录会话已过期，请重新登录');
    expect(
      libraryFailureMessage(StateError('raw detail')),
      '图书馆读取失败，请稍后重试',
    );
  });
}
