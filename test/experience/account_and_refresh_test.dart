import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/campus_clock.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/features/overview/overview_page.dart';
import 'package:shuimuli/features/overview/widgets/overview_navigation.dart';
import 'package:shuimuli/features/shell/app_shell.dart';

Widget host(Widget child) => MaterialApp(
  theme: ShuimuliTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: child,
  ),
);

const privateData = OverviewData(
  source: OverviewSource.live,
  greeting: 'previous-account-only',
  courses: [
    Course(
      startTime: '08:00',
      endTime: '09:00',
      title: 'private course',
      location: 'fixture',
      accent: Colors.blue,
    ),
  ],
);

void main() {
  testWidgets(
    'experience account shell never renders previous value during account reload',
    (tester) async {
      // Deliberately reproduce Riverpod's retained-value invalidation state.
      // ignore: invalid_use_of_internal_member
      final reloading = const AsyncLoading<OverviewData>().copyWithPrevious(
        const AsyncData(privateData),
      );
      await tester.pumpWidget(
        host(
          ShuimuliAppShell(
            overview: reloading,
            accountLabel: 'new-account',
            onRetry: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('previous-account-only'), findsNothing);
      expect(find.text('private course'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience account shell never renders previous value after new account load failure',
    (tester) async {
      final failed = AsyncError<OverviewData>(
        StateError('fixture account failure'),
        StackTrace.current,
        // Deliberately reproduce the retained-value error path after invalidation.
        // ignore: invalid_use_of_internal_member
      ).copyWithPrevious(const AsyncData(privateData));
      await tester.pumpWidget(
        host(
          ShuimuliAppShell(
            overview: failed,
            accountLabel: 'new-account',
            onRetry: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('previous-account-only'), findsNothing);
      expect(find.text('private course'), findsNothing);
      expect(find.text('暂时无法加载概览'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience visible fresh overview checks freshness once after its interval',
    (tester) async {
      var calls = 0;
      final now = DateTime.now();
      await tester.pumpWidget(
        host(
          OverviewPage(
            data: OverviewData(
              source: OverviewSource.live,
              generatedAt: now,
              date: campusDate(now),
            ),
            onAutomaticRefresh: () => calls++,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, 0);
      await tester.pump(const Duration(minutes: 16));
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience hidden retained overview does not periodically fetch',
    (tester) async {
      var calls = 0;
      final now = DateTime.now();
      await tester.pumpWidget(
        host(
          OverviewPage(
            data: OverviewData(
              source: OverviewSource.live,
              generatedAt: now,
              date: campusDate(now),
            ),
            onAutomaticRefresh: () => calls++,
            schedulePageBuilder: (_) => const Center(child: Text('schedule')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      tester
          .widget<OverviewBottomNavigation>(
            find.byType(OverviewBottomNavigation),
          )
          .onSelected(1);
      await tester.pump();
      await tester.pump(const Duration(minutes: 16));
      expect(calls, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience retained previous-day data is explicitly labelled as a record',
    (tester) async {
      final yesterday = campusDate(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      await tester.pumpWidget(
        host(
          OverviewPage(
            data: OverviewData(
              source: OverviewSource.cache,
              date: yesterday,
              freshness: OverviewFreshness.stale,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('$yesterday 课程记录'), findsOneWidget);
      expect(find.text('今天没有课程'), findsNothing);
      expect(find.text('今天暂无后续日程'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
