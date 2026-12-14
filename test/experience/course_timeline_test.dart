import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/widgets/overview_glance_strip.dart';

void main() {
  testWidgets('home course timeline uses verified course times accessibly', (
    tester,
  ) async {
    var scheduleOpens = 0;
    final today = campusDate(DateTime.now());
    final data = OverviewData(
      source: OverviewSource.live,
      date: today,
      courses: const [
        Course(
          startTime: '09:00',
          endTime: '10:30',
          title: '结构设计',
          location: '六教 201',
          accent: Color(0xFF2D8D72),
        ),
        Course(
          startTime: '13:30',
          endTime: '15:05',
          title: '中国近现代史',
          location: '新水 307',
          accent: Color(0xFF3C6EA8),
        ),
        Course(
          startTime: '15:20',
          endTime: '16:55',
          title: '概率论',
          location: '六教 4A',
          accent: Color(0xFFB77724),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorSchemeSeed: const Color(0xFF2D8D72)),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 340,
              child: SingleChildScrollView(
                child: OverviewGlanceStrip(
                  data: data,
                  onSchedule: () => scheduleOpens++,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('今日课程节奏'), findsOneWidget);
    expect(find.text('09:00 结构设计'), findsOneWidget);
    expect(find.text('13:30 中国近现代史'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('结构设计，09:00 至 10:30，六教 201')),
      findsOneWidget,
    );
    await tester.tap(find.text('今日课程节奏'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(scheduleOpens, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('timeline stays hidden when the course times are invalid', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OverviewGlanceStrip(
            data: OverviewData(
              source: OverviewSource.live,
              date: campusDate(DateTime.now()),
              courses: const [
                Course(
                  startTime: '待确认',
                  endTime: '待确认',
                  title: '时间待确认课程',
                  location: '待确认地点',
                  accent: Colors.orange,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('今日课程节奏'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
