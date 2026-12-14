import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';

void main() {
  testWidgets('one header exposes metadata on demand and refresh reads once', (
    tester,
  ) async {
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
                const ServiceReadMetadata(
                  label: '成绩：缓存 · 可能已变化',
                  error: '在线读取暂不可用',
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
    expect(find.text('刷新'), findsOneWidget);
    expect(
      find.descendant(of: find.bySubtype<FHeader>(), matching: find.text('刷新')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.bySubtype<FHeader>(),
        matching: find.text('成绩：缓存 · 可能已变化'),
      ),
      findsOneWidget,
    );
    expect(find.text('在线读取暂不可用'), findsNothing);
    await tester.tap(find.byTooltip('数据状态'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ThudoDialog),
        matching: find.textContaining('成绩：缓存 · 可能已变化'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('在线读取暂不可用'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('刷新'));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.text('第 2 次读取'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'narrow page keeps actions and only one retry; metadata clears after error',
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
                  contentBuilder: (_, value) =>
                      const ServiceReadMetadata(label: '课程：缓存 · 公告：在线'),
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
      expect(find.text('课程：缓存 · 公告：在线'), findsNothing);
      expect(find.byTooltip('数据状态'), findsOneWidget);
      expect(tester.takeException(), isNull);
      update(() => fail = true);
      await tester.pumpAndSettle();
      expect(find.text('课程：缓存 · 公告：在线'), findsNothing);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('刷新'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
