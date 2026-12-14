import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/widgets/overview_cards.dart';
import 'package:thudo/features/services/service_catalog_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_card.dart';

Widget _host(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: FPlatformVariant.macOS,
    child: child,
  ),
);

void main() {
  testWidgets(
    'responsive rows keep equal widths at fractional column boundaries',
    (tester) async {
      for (final width in [320.0, 521.0, 790.0, 1101.0]) {
        await tester.binding.setSurfaceSize(Size(width, 1000));
        await tester.pumpWidget(
          _host(
            Scaffold(
              body: ThudoCardGrid(
                children: [
                  for (var i = 0; i < 6; i++)
                    SizedBox(
                      key: ValueKey('card-$i'),
                      height: 60,
                      child: Text('$i'),
                    ),
                ],
              ),
            ),
          ),
        );
        final first = tester.getRect(find.byKey(const ValueKey('card-0')));
        final second = tester.getRect(find.byKey(const ValueKey('card-1')));
        expect(first.width, closeTo(second.width, 0.01));
        if (width >= 521) {
          expect(first.top, second.top);
          expect(second.left, closeTo(first.right + 16, 0.01));
        } else {
          expect(first.width, width);
          expect(second.top, greaterThan(first.bottom));
        }
        expect(tester.takeException(), isNull);
      }
      addTearDown(() => tester.binding.setSurfaceSize(null));
    },
  );

  testWidgets('changing grid columns retains loaded card state', (
    tester,
  ) async {
    var starts = 0;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [1101.0, 390.0, 790.0]) {
      await tester.binding.setSurfaceSize(Size(width, 900));
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: ThudoCardGrid(
              children: [
                for (var i = 0; i < 6; i++)
                  _CardStateProbe(key: ValueKey(i), onInit: () => starts++),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(starts, 6);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'home shows a course once, respects hiding, and does not promote laundry',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 1200));
      final data = OverviewData(
        source: OverviewSource.live,
        date: campusDate(DateTime.now()),
        courses: const [
          Course(
            startTime: '09:00',
            endTime: '10:30',
            title: '唯一课程',
            location: '六教',
            accent: Colors.blue,
          ),
        ],
        nextSchedule: const Course(
          startTime: '10:00',
          endTime: '11:00',
          title: '另一来源的下一节',
          location: '三教',
          accent: Colors.blue,
        ),
      );
      Widget home(List<String> hidden) => _host(
        OverviewPage(
          data: data,
          onOpenLaundry: () {},
          preferences: DashboardPreferences(
            autoRefresh: false,
            preload: false,
            hiddenSections: hidden,
          ),
        ),
      );
      await tester.pumpWidget(home(const []));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(TodayCoursesCard), matching: find.text('唯一课程')), findsOneWidget);
      expect(find.text('另一来源的下一节'), findsNothing);
      expect(find.text('今日课程节奏'), findsNothing);
      expect(find.text('洗衣机'), findsNothing);
      await tester.pumpWidget(home(const ['schedule']));
      await tester.pumpAndSettle();
      expect(find.byType(TodayCoursesCard), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'laundry is a normal catalog card even when campus services are offline',
    (tester) async {
      var opened = 0;
      await tester.pumpWidget(
        _host(
          ServiceCatalogPage(
            state: const ServiceCatalogState.error('校园服务暂时不可用'),
            onOpenLaundry: () => opened++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('校园服务暂时不可用'), findsOneWidget);
      expect(find.byType(ServiceCard), findsOneWidget);
      await tester.tap(find.text('洗衣机'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    },
  );
}

class _CardStateProbe extends StatefulWidget {
  const _CardStateProbe({super.key, required this.onInit});
  final VoidCallback onInit;
  @override
  State<_CardStateProbe> createState() => _CardStateProbeState();
}

class _CardStateProbeState extends State<_CardStateProbe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 60, child: Text('loaded'));
}
