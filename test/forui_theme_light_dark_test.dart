import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

Widget _buildThemedApp({
  required bool dark,
  required Widget home,
}) {
  return MaterialApp(
    theme: dark ? ThudoTheme.dark() : ThudoTheme.light(),
    builder: (context, child) => FTheme(
      data: dark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
      child: FToaster(child: child!),
    ),
    home: home,
  );
}

class _ForuiPrimitivesHarness extends StatefulWidget {
  const _ForuiPrimitivesHarness();

  @override
  State<_ForuiPrimitivesHarness> createState() =>
      _ForuiPrimitivesHarnessState();
}

class _ForuiPrimitivesHarnessState extends State<_ForuiPrimitivesHarness> {
  bool _selected = true;
  String? _dialogResult;

  Future<void> _openDialog() async {
    final result = await showThudoDialog<String>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: const Text('测试对话框'),
        subtitle: const Text('居中 Forui 弹窗验证'),
        body: const Text('对话框正文内容'),
        actions: [
          FButton(
            key: const ValueKey('dialog-cancel'),
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            mainAxisSize: MainAxisSize.min,
            onPress: () => Navigator.of(dialogContext).pop('cancelled'),
            child: const Text('取消'),
          ),
          FButton(
            key: const ValueKey('dialog-confirm'),
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            mainAxisSize: MainAxisSize.min,
            onPress: () => Navigator.of(dialogContext).pop('confirmed'),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => _dialogResult = result);
  }

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('Forui 主题验证页'),
      actions: [
        FButton(
          key: const ValueKey('header-toast-btn'),
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.min,
          onPress: () => showThudoToast(
            context,
            '操作成功',
            description: '提示内容已展示',
            duration: const Duration(milliseconds: 300),
          ),
          child: const Text('轻提示'),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ThudoFilterPill(
                key: const ValueKey('pill-selected'),
                label: '已选筛选',
                selected: _selected,
                icon: Icons.filter_list_rounded,
                onPressed: () => setState(() => _selected = !_selected),
              ),
              ThudoFilterPill(
                key: const ValueKey('pill-unselected'),
                label: '未选筛选',
                selected: !_selected,
                onPressed: () => setState(() => _selected = !_selected),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const ThudoDivider(),
          const SizedBox(height: 12),
          const ThudoAlertBanner(
            title: Text('普通提示横幅'),
            subtitle: Text('用于验证明暗主题下的可读性'),
            icon: Icon(Icons.info_outline_rounded),
          ),
          const SizedBox(height: 12),
          const ThudoAlertBanner(
            title: Text('警示横幅'),
            subtitle: Text('用于验证错误态对比度'),
            icon: Icon(Icons.error_outline_rounded),
            destructive: true,
          ),
          const SizedBox(height: 12),
          const Row(
            children: [
              ThudoActivityIndicator(size: 20, label: '加载中'),
              SizedBox(width: 8),
              Text('正在同步数据'),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FButton(
                key: const ValueKey('open-dialog-btn'),
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: _openDialog,
                child: const Text('打开弹窗'),
              ),
              FButton(
                key: const ValueKey('error-toast-btn'),
                variant: FButtonVariant.destructive,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: () => showThudoToast(
                  context,
                  '错误提示',
                  description: '请稍后重试',
                  isError: true,
                  duration: const Duration(milliseconds: 300),
                ),
                child: const Text('错误提示'),
              ),
            ],
          ),
          if (_dialogResult != null) ...[
            const SizedBox(height: 12),
            Text('弹窗结果：$_dialogResult'),
          ],
        ],
      ),
    );
  }
}

void main() {
  for (final dark in [false, true]) {
    final modeName = dark ? 'Dark' : 'Light';
    group('Forui primitives in $modeName mode', () {
      testWidgets(
        'verifies brightness, contrast, rendering, dialog, and toast with zero exceptions',
        (tester) async {
          await tester.pumpWidget(
            _buildThemedApp(
              dark: dark,
              home: const _ForuiPrimitivesHarness(),
            ),
          );
          await tester.pump(const Duration(milliseconds: 350));

          // 1. Verify Material & Forui brightness and contrast ratios.
          final context = tester.element(find.byType(_ForuiPrimitivesHarness));
          final materialTheme = Theme.of(context);
          final foruiColors = FTheme.of(context).colors;
          final tokens = ThudoThemeExtension.of(context);

          final expectedBrightness = dark ? Brightness.dark : Brightness.light;
          expect(materialTheme.brightness, expectedBrightness);
          expect(foruiColors.brightness, expectedBrightness);
          expect(hasForuiTheme(context), isTrue);

          if (dark) {
            expect(foruiColors.background.computeLuminance(), lessThan(0.2));
            expect(foruiColors.foreground.computeLuminance(), greaterThan(0.7));
            expect(tokens.canvas.computeLuminance(), lessThan(0.2));
          } else {
            expect(foruiColors.background.computeLuminance(), greaterThan(0.8));
            expect(foruiColors.foreground.computeLuminance(), lessThan(0.2));
            expect(tokens.canvas.computeLuminance(), greaterThan(0.8));
          }

          expect(
            _contrastRatio(foruiColors.foreground, foruiColors.background),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            _contrastRatio(materialTheme.colorScheme.onSurface, tokens.canvas),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            _contrastRatio(
              materialTheme.colorScheme.onSurface,
              tokens.surfaceRaised,
            ),
            greaterThanOrEqualTo(4.5),
          );

          // 2. Verify Forui widgets render instead of Material fallbacks.
          expect(find.byType(FScaffold), findsOneWidget);
          expect(find.text('Forui 主题验证页'), findsOneWidget);
          expect(find.byType(FDivider), findsOneWidget);
          expect(find.byType(FAlert), findsNWidgets(2));
          expect(find.byType(FCircularProgress), findsOneWidget);
          expect(find.byType(ChoiceChip), findsNothing);
          expect(find.byType(CircularProgressIndicator), findsNothing);

          // 3. Verify ThudoFilterPill interaction.
          await tester.tap(find.byKey(const ValueKey('pill-unselected')));
          await tester.pump(const Duration(milliseconds: 350));
          expect(tester.takeException(), isNull);

          // 4. Verify ThudoDialog + showThudoDialog renders FDialog and closes cleanly.
          await tester.tap(find.byKey(const ValueKey('open-dialog-btn')));
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.byType(FDialog), findsOneWidget);
          expect(find.text('测试对话框'), findsOneWidget);
          expect(find.text('居中 Forui 弹窗验证'), findsOneWidget);
          expect(find.text('对话框正文内容'), findsOneWidget);

          await tester.tap(find.byKey(const ValueKey('dialog-confirm')));
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.byType(FDialog), findsNothing);
          expect(find.text('弹窗结果：confirmed'), findsOneWidget);

          // 5. Verify showThudoToast (normal & error) via FToaster.
          await tester.tap(find.byKey(const ValueKey('header-toast-btn')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(find.text('操作成功'), findsOneWidget);
          expect(find.text('提示内容已展示'), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 350));

          await tester.tap(find.byKey(const ValueKey('error-toast-btn')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(find.text('错误提示'), findsWidgets);
          expect(find.text('请稍后重试'), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 350));

          expect(tester.takeException(), isNull);
        },
      );
    });
  }
}
