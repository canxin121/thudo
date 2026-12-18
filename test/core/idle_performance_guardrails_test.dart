import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';

void main() {
  group('Idle CPU/GPU performance guardrails', () {
    testWidgets('ThudoPulseDot renders static halo with zero active tickers', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: ThudoPulseDot(color: Colors.green, size: 8, animate: true),
            ),
          ),
        ),
      );

      expect(find.byType(ThudoPulseDot), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ThudoPulseDot),
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );
      expect(SchedulerBinding.instance.transientCallbackCount, 0);
      await tester.pumpAndSettle();
      expect(SchedulerBinding.instance.transientCallbackCount, 0);
    });

    testWidgets(
      'ThudoActivityIndicator isolates repaints and pauses when TickerMode is disabled',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: TickerMode(
                enabled: false,
                child: ThudoActivityIndicator(size: 18, label: '加载中'),
              ),
            ),
          ),
        );

        expect(
          find.descendant(
            of: find.byType(ThudoActivityIndicator),
            matching: find.byType(RepaintBoundary),
          ),
          findsOneWidget,
        );
        final indicator = tester.widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        );
        expect(indicator.value, isNotNull);
        expect(SchedulerBinding.instance.transientCallbackCount, 0);
      },
    );

    testWidgets('ThudoFixedProgressSlot isolates repaints with RepaintBoundary', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ThudoFixedProgressSlot(active: true),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(ThudoFixedProgressSlot),
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'AppVisibilityTickerGate disables TickerMode on background lifecycle and native window occlusion',
      (tester) async {
        const testChannel = MethodChannel('thudo/test_window_visibility');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          testChannel,
          (call) async {
            if (call.method == 'isVisible') return true;
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            testChannel,
            null,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        });

        bool? observedTickerEnabled;

        await tester.pumpWidget(
          MaterialApp(
            home: AppVisibilityTickerGate(
              channel: testChannel,
              enableNativeVisibilityChannel: true,
              child: Builder(
                builder: (context) {
                  observedTickerEnabled = TickerMode.valuesOf(context).enabled;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );
        await tester.pump();
        expect(observedTickerEnabled, isTrue);
        expect(AppVisibilityTickerGate.isWindowVisible, isTrue);

        // Simulate macOS NSWindow occlusion / minimization / close
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          testChannel.name,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('visibilityChanged', false),
          ),
          (_) {},
        );
        await tester.pump();
        expect(observedTickerEnabled, isFalse);
        expect(AppVisibilityTickerGate.isWindowVisible, isFalse);

        // Simulate macOS NSWindow becoming visible again
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          testChannel.name,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('visibilityChanged', true),
          ),
          (_) {},
        );
        await tester.pump();
        expect(observedTickerEnabled, isTrue);
        expect(AppVisibilityTickerGate.isWindowVisible, isTrue);

        // Simulate AppLifecycleState.hidden / paused -> resumed.
        // Note: WidgetsBinding disables frame pumping while hidden/paused,
        // so verify visibilityNotifier transitions synchronously and
        // TickerMode recovers cleanly on resumed.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        expect(AppVisibilityTickerGate.isWindowVisible, isFalse);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        expect(AppVisibilityTickerGate.isWindowVisible, isFalse);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(observedTickerEnabled, isTrue);
        expect(AppVisibilityTickerGate.isWindowVisible, isTrue);
      },
    );

    test('Static guardrail: no un-allowlisted AnimationController.repeat() in lib/', () {
      const allowedRepeatFiles = <String>{
        'lib/core/widgets/thudo_skeleton.dart',
      };
      final libDir = Directory('lib');
      final violations = <String>[];
      final repeatPattern = RegExp(r'\.repeat\(');

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final normalized = entity.path.replaceAll('\\', '/');
        if (allowedRepeatFiles.contains(normalized)) continue;
        final codeLines = entity
            .readAsLinesSync()
            .where((line) => !line.trimLeft().startsWith('//'));
        if (codeLines.any(repeatPattern.hasMatch)) {
          violations.add(normalized);
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Perpetual AnimationController.repeat() causes idle 60-120fps CPU/GPU '
            'drain. Use static visuals or finite animations instead: $violations',
      );
    });

    test('Static guardrail: every IndexedStack in lib/ gates offstage tabs with TickerMode', () {
      final libDir = Directory('lib');
      final violations = <String>[];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        if (content.contains('IndexedStack(') && !content.contains('TickerMode(')) {
          violations.add(entity.path.replaceAll('\\', '/'));
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Every IndexedStack must wrap children in TickerMode(enabled: isActive) '
            'so offstage tabs cannot schedule VSync frames: $violations',
      );
    });
  });
}
