import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';

void main() {
  testWidgets(
    'header shows compact card-style freshness pill without info icon or modal dialog and preserves actions',
    (tester) async {
      var reads = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: ServicePageHost(
            title: const Text('成绩'),
            child: ServiceActionDialog<int>(
              title: '成绩',
              load: () async => ++reads,
              contentBuilder: (_, value) => Column(
                children: [
                  ServiceReadMetadata(
                    source: 'live',
                    status: 'ready',
                    generatedAt: DateTime.now().subtract(
                      const Duration(minutes: 5),
                    ),
                  ),
                  Text('第 $value 次读取'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.bySubtype<FHeader>(), findsOneWidget);
      expect(find.text('成绩'), findsOneWidget);
      expect(
        find.descendant(
          of: find.bySubtype<FHeader>(),
          matching: find.text('刷新'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.bySubtype<FHeader>(),
          matching: find.byType(ThudoCardHeaderStatusPill),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.bySubtype<FHeader>(),
          matching: find.text('在线 5m 前'),
        ),
        findsOneWidget,
      );
      // Anti-regression: no redundant subject prefix, no (i) button, no modal dialog.
      expect(find.textContaining('成绩：'), findsNothing);
      expect(find.byTooltip('数据状态'), findsNothing);
      expect(find.byIcon(Icons.info_outline), findsNothing);
      expect(find.byType(ThudoDialog), findsNothing);

      await tester.tap(find.text('刷新'));
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('第 2 次读取'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'error freshness renders stale red pill with error tooltip and no status dialog',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: ServicePageHost(
            title: const Text('成绩'),
            child: ServiceActionDialog<int>(
              title: '成绩',
              load: () async => 1,
              contentBuilder: (_, value) => const Column(
                children: [
                  ServiceReadMetadata(
                    source: 'cache',
                    status: 'stale',
                    error: '在线读取暂不可用',
                  ),
                  Text('内容'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.bySubtype<FHeader>(),
          matching: find.text('刷新失败'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('在线读取暂不可用'), findsOneWidget);
      expect(find.byTooltip('数据状态'), findsNothing);
      expect(find.byType(ThudoDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'multiple sibling ServiceReadMetadata entries merge into one compact pill',
    (tester) async {
      final now = DateTime.now();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: ServicePageHost(
            title: const Text('宿舍电费'),
            child: Column(
              children: [
                ServiceReadMetadata(
                  source: 'live',
                  status: 'ready',
                  generatedAt: now,
                ),
                ServiceReadMetadata(
                  source: 'cache',
                  status: 'stale',
                  generatedAt: now.subtract(const Duration(hours: 2)),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.bySubtype<FHeader>(),
          matching: find.byType(ThudoCardHeaderStatusPill),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.bySubtype<FHeader>(),
          matching: find.text('过期 2h 前'),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.info_outline), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow page keeps actions and only one retry; freshness clears after error',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var fail = false;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return ServicePageHost(
                child: ServiceActionDialog<int>(
                  key: ValueKey(fail),
                  title: '一个很长的服务标题',
                  load: () async {
                    if (fail) throw StateError('fixture');
                    return 1;
                  },
                  contentBuilder: (_, value) => ServiceReadMetadata(
                    source: 'cache',
                    status: 'ready',
                    generatedAt: DateTime.now().subtract(
                      const Duration(minutes: 6),
                    ),
                  ),
                  actionsBuilder: (_, value) => [
                    TextButton(onPressed: () {}, child: const Text('另一项操作')),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('缓存 6m 前'), findsOneWidget);
      expect(find.text('另一项操作'), findsOneWidget);
      expect(find.byTooltip('数据状态'), findsNothing);
      expect(tester.takeException(), isNull);
      update(() => fail = true);
      await tester.pumpAndSettle();
      expect(find.text('缓存 6m 前'), findsNothing);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('刷新'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
