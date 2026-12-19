import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/sports/sports_page.dart';
import 'package:thudo/state/thukit_sports_controller.dart';
import 'package:thukit/read.dart'
    show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;
import 'package:thukit/sports.dart' as sports_sdk;

ReadMetadata _meta() => ReadMetadata(
  source: ReadSource.live,
  freshness: CacheFreshness.fresh,
  observedAt: DateTime.utc(2026, 12, 18, 10, 0),
  coverage: ReadCoverage.complete,
);

void main() {
  testWidgets('SportsPage removes global venue history section (#7)', (
    tester,
  ) async {
    final query = SportsResourcesQuery(
      gymId: defaultSportsVenuePresets.first.gymId,
      itemId: defaultSportsVenuePresets.first.itemId,
      date: '2026-12-18',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sportsResourcesProvider(query).overrideWith(
            (ref) async => ReadResult(
              data: sports_sdk.SportsResources(
                count: 2,
                init: 2,
                phone: null,
                data: const [],
              ),
              metadata: _meta(),
            ),
          ),
          sportsVenueCreditProvider.overrideWith((ref) async => const []),
          sportsRecordsProvider.overrideWith(_EmptySportsRecordsController.new),
        ],
        child: MaterialApp(
          theme: ThudoTheme.light(),
          home: SportsPage(initialDate: DateTime(2026, 12, 18)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('新系统场馆历史预约'), findsNothing);
    expect(find.textContaining('历史预约'), findsNothing);
  });
}

class _EmptySportsRecordsController extends SportsRecordsController {
  @override
  Future<ReadResult<List<sports_sdk.SportsReservationRecord>>> build() async {
    return ReadResult(data: const [], metadata: _meta());
  }
}
