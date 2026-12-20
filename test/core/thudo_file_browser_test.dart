import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';

void main() {
  List<ThudoFileItem> sampleItems() => const [
    ThudoFileItem(
      id: 'dir-1',
      name: 'Lecture Notes',
      icon: Icons.folder_rounded,
      accentColor: Colors.amber,
      isDir: true,
      dateLabel: '2026-12-01',
    ),
    ThudoFileItem(
      id: 'file-b',
      name: 'Slides_02.pdf',
      icon: Icons.picture_as_pdf_rounded,
      accentColor: Colors.red,
      sizeBytes: 2048,
      sizeLabel: '2 KB',
      extensionLabel: 'PDF',
      dateLabel: '2026-12-10',
    ),
    ThudoFileItem(
      id: 'file-a',
      name: 'Assignment_01.docx',
      icon: Icons.description_rounded,
      accentColor: Colors.blue,
      sizeBytes: 512,
      sizeLabel: '512 B',
      extensionLabel: 'DOCX',
      dateLabel: '2026-12-05',
    ),
  ];

  testWidgets(
    'ThudoFileBrowser switches list/grid/cards, multi-selects with batch bar, and opens Quick Look',
    (tester) async {
      List<String>? batchedIds;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 600,
              child: ThudoFileBrowser(
                viewModeKeyPrefix: 'test_fb',
                items: sampleItems(),
                batchActions: [
                  ThudoFileBatchAction(
                    label: '批量操作',
                    icon: Icons.copy_rounded,
                    onPressed: (selected) {
                      batchedIds = selected.map((e) => e.id).toList();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Default list view shows Finder column headers and items.
      expect(find.text('名称'), findsOneWidget);
      expect(find.text('修改日期'), findsOneWidget);
      expect(find.text('大小'), findsOneWidget);
      expect(find.text('Lecture Notes'), findsOneWidget);
      expect(find.text('Slides_02.pdf'), findsOneWidget);

      // Sort by size header.
      await tester.tap(find.text('大小'));
      await tester.pumpAndSettle();

      // Switch to icon grid view.
      await tester.tap(find.byKey(const Key('test_fb_view_grid')));
      await tester.pumpAndSettle();
      expect(find.text('Slides_02.pdf'), findsOneWidget);
      expect(find.text('名称'), findsNothing);

      // Switch to cards view.
      await tester.tap(find.byKey(const Key('test_fb_view_cards')));
      await tester.pumpAndSettle();
      expect(find.text('Assignment_01.docx'), findsOneWidget);

      // Back to list view, toggle multi-select, select all, trigger batch action.
      await tester.tap(find.byKey(const Key('test_fb_view_list')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('test_fb_toggle_select')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('test_fb_batch_bar')), findsOneWidget);

      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      expect(find.text('已选 3 项'), findsOneWidget);

      await tester.tap(find.text('批量操作'));
      await tester.pumpAndSettle();
      expect(batchedIds, isNotNull);
      expect(batchedIds!.length, 3);

      // Exit selection mode and open Quick Look preview.
      await tester.tap(find.text('退出'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('快速预览').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('快速预览（1 / 3）'), findsOneWidget);

      // Navigate to next item in Quick Look.
      await tester.tap(find.byTooltip('下一个'));
      await tester.pumpAndSettle();
      expect(find.textContaining('快速预览（2 / 3）'), findsOneWidget);
    },
  );
}
