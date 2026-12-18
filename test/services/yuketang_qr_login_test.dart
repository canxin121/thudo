import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/services/yuketang_read_page.dart';
import 'package:thukit/thukit.dart' as thukit;

/// Minimal valid 1x1 transparent PNG for testing `data:image/png;base64,...`.
final String _tinyPngDataUri = 'data:image/png;base64,${base64Encode(
  Uint8List.fromList(const <int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
    0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]),
)}';

class _FakeYuketangQrLoginService implements YuketangQrLoginService {
  _FakeYuketangQrLoginService({
    required this.onStartQrLogin,
    required this.onPollQrLogin,
    this.onCheckLoginStatus,
  });

  final Future<thukit.YuketangQrLoginSession> Function(int attempt)
      onStartQrLogin;
  final Future<thukit.YuketangQrLoginPoll> Function(
    String token,
    int timeoutSecs,
    int callIndex,
  ) onPollQrLogin;
  final Future<thukit.YuketangLoginStatus> Function(int callIndex)?
      onCheckLoginStatus;

  int startCalls = 0;
  int pollCalls = 0;
  int statusCalls = 0;
  final List<(String token, int timeoutSecs)> pollLog = <(String, int)>[];

  @override
  Future<thukit.YuketangQrLoginSession> startQrLogin() {
    startCalls++;
    return onStartQrLogin(startCalls);
  }

  @override
  Future<thukit.YuketangQrLoginPoll> pollQrLogin({
    required String token,
    int timeoutSecs = 10,
  }) {
    pollCalls++;
    pollLog.add((token, timeoutSecs));
    return onPollQrLogin(token, timeoutSecs, pollCalls);
  }

  @override
  Future<thukit.YuketangLoginStatus> checkLoginStatus() {
    statusCalls++;
    if (onCheckLoginStatus != null) {
      return onCheckLoginStatus!(statusCalls);
    }
    return Future<thukit.YuketangLoginStatus>.value(
      const thukit.YuketangLoginStatus(
        authenticated: false,
        hasSessionCookie: false,
      ),
    );
  }
}

Widget _wrapApp(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('YuketangQrLoginDialog', () {
    testWidgets('renders QR code from qrContent and copyable fallback link', (
      tester,
    ) async {
      final pollCompleter = Completer<thukit.YuketangQrLoginPoll>();
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map<dynamic, dynamic>)['text']
                  ?.toString();
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final service = _FakeYuketangQrLoginService(
        onStartQrLogin: (_) async => thukit.YuketangQrLoginSession(
          qrContent: 'https://pro.yuketang.cn/app-web-qr?token=jwt-1',
          token: 'jwt-1',
          expiresAt: DateTime.utc(2026, 12, 19, 12, 0, 0),
        ),
        onPollQrLogin: (_, _, _) => pollCompleter.future,
      );

      await tester.pumpWidget(
        _wrapApp(
          YuketangQrLoginDialog(
            service: service,
            pollInterval: const Duration(milliseconds: 20),
          ),
        ),
      );
      await tester.pump();

      expect(service.startCalls, 1);
      expect(find.byKey(const ValueKey<String>('yuketang-qr-image-view')), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(
        find.text('https://pro.yuketang.cn/app-web-qr?token=jwt-1'),
        findsOneWidget,
      );
      expect(find.textContaining('等待微信 / 雨课堂扫码确认'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('yuketang-qr-copy-link-button')),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(copiedText, 'https://pro.yuketang.cn/app-web-qr?token=jwt-1');

      // Dispose cleanly while poll is still pending.
      await tester.pumpWidget(const SizedBox.shrink());
      pollCompleter.complete(
        const thukit.YuketangQrLoginPoll(
          status: 'pending',
          hasSessionCookie: false,
        ),
      );
      await tester.pump();
    });

    testWidgets('renders Image.memory when qrImage data URI is supplied', (
      tester,
    ) async {
      final pollCompleter = Completer<thukit.YuketangQrLoginPoll>();
      final service = _FakeYuketangQrLoginService(
        onStartQrLogin: (_) async => thukit.YuketangQrLoginSession(
          qrContent: 'https://pro.yuketang.cn/app-web-qr?token=jwt-img',
          qrImage: _tinyPngDataUri,
          token: 'jwt-img',
        ),
        onPollQrLogin: (_, _, _) => pollCompleter.future,
      );

      await tester.pumpWidget(
        _wrapApp(
          YuketangQrLoginDialog(
            service: service,
            pollInterval: const Duration(milliseconds: 20),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('yuketang-qr-memory-image')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      pollCompleter.complete(
        const thukit.YuketangQrLoginPoll(
          status: 'pending',
          hasSessionCookie: false,
        ),
      );
      await tester.pump();
    });

    testWidgets('polls until authenticated and pops dialog with true', (
      tester,
    ) async {
      final service = _FakeYuketangQrLoginService(
        onStartQrLogin: (_) async => const thukit.YuketangQrLoginSession(
          qrContent: 'https://pro.yuketang.cn/app-web-qr?token=jwt-auth',
          token: 'jwt-auth',
        ),
        onPollQrLogin: (token, timeoutSecs, callIndex) async {
          if (callIndex == 1) {
            return const thukit.YuketangQrLoginPoll(
              status: 'pending',
              hasSessionCookie: false,
            );
          }
          return thukit.YuketangQrLoginPoll(
            status: 'authenticated',
            userId: BigInt.from(42),
            hasSessionCookie: true,
          );
        },
      );

      bool? dialogResult;
      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                dialogResult = await showThudoDialog<bool>(
                  context: context,
                  builder: (_) => YuketangQrLoginDialog(
                    service: service,
                    pollInterval: const Duration(milliseconds: 10),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 25));
      await tester.pumpAndSettle();

      expect(dialogResult, isTrue);
      expect(service.startCalls, 1);
      expect(service.pollCalls, 2);
      expect(service.pollLog, const <(String, int)>[
        ('jwt-auth', 10),
        ('jwt-auth', 10),
      ]);
      expect(find.byType(YuketangQrLoginDialog), findsNothing);
    });

    testWidgets('handles expired state and refreshes QR session cleanly', (
      tester,
    ) async {
      final secondPollCompleter = Completer<thukit.YuketangQrLoginPoll>();
      final service = _FakeYuketangQrLoginService(
        onStartQrLogin: (attempt) async => thukit.YuketangQrLoginSession(
          qrContent: 'https://pro.yuketang.cn/app-web-qr?token=jwt-$attempt',
          token: 'jwt-$attempt',
        ),
        onPollQrLogin: (token, _, _) async {
          if (token == 'jwt-1') {
            return const thukit.YuketangQrLoginPoll(
              status: 'expired',
              hasSessionCookie: false,
            );
          }
          return secondPollCompleter.future;
        },
      );

      await tester.pumpWidget(
        _wrapApp(
          YuketangQrLoginDialog(
            service: service,
            pollInterval: const Duration(milliseconds: 10),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));

      expect(service.startCalls, 1);
      expect(service.pollCalls, 1);
      expect(find.text('二维码已过期'), findsOneWidget);
      expect(find.text('二维码已过期，请刷新二维码'), findsOneWidget);

      // Tap the dialog action refresh button.
      await tester.tap(
        find.byKey(const ValueKey<String>('yuketang-qr-refresh-button')),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(service.startCalls, 2);
      expect(service.pollCalls, 2);
      expect(service.pollLog.last, ('jwt-2', 10));
      expect(
        find.text('https://pro.yuketang.cn/app-web-qr?token=jwt-2'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      secondPollCompleter.complete(
        const thukit.YuketangQrLoginPoll(
          status: 'pending',
          hasSessionCookie: false,
        ),
      );
      await tester.pump();
    });

    testWidgets('stops polling on totp_required and offers browser fallback', (
      tester,
    ) async {
      var openedWebView = false;
      final service = _FakeYuketangQrLoginService(
        onStartQrLogin: (_) async => const thukit.YuketangQrLoginSession(
          qrContent: 'https://pro.yuketang.cn/app-web-qr?token=jwt-totp',
          token: 'jwt-totp',
        ),
        onPollQrLogin: (_, _, _) async => const thukit.YuketangQrLoginPoll(
          status: 'totp_required',
          hasSessionCookie: false,
          totpFlow: 'totp',
          message: '请在浏览器完成动态口令验证',
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          YuketangQrLoginDialog(
            service: service,
            pollInterval: const Duration(milliseconds: 10),
            onOpenWebView: () => openedWebView = true,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));

      expect(service.pollCalls, 1);
      expect(find.text('需要二次验证（TOTP）'), findsOneWidget);
      expect(find.text('请在浏览器完成动态口令验证'), findsOneWidget);

      await tester.tap(find.text('浏览器验证'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(openedWebView, isTrue);
    });

    testWidgets('cancels polling loop cleanly on dispose without extra polls', (
      tester,
    ) async {
      final firstPoll = Completer<thukit.YuketangQrLoginPoll>();
      final service = _FakeYuketangQrLoginService(
        onStartQrLogin: (_) async => const thukit.YuketangQrLoginSession(
          qrContent: 'https://pro.yuketang.cn/app-web-qr?token=jwt-cancel',
          token: 'jwt-cancel',
        ),
        onPollQrLogin: (_, _, callIndex) {
          if (callIndex == 1) return firstPoll.future;
          return Future<thukit.YuketangQrLoginPoll>.value(
            const thukit.YuketangQrLoginPoll(
              status: 'pending',
              hasSessionCookie: false,
            ),
          );
        },
      );

      await tester.pumpWidget(
        _wrapApp(
          YuketangQrLoginDialog(
            service: service,
            pollInterval: const Duration(milliseconds: 50),
          ),
        ),
      );
      await tester.pump();
      expect(service.pollCalls, 1);

      // Dispose the dialog while poll #1 is still in-flight.
      await tester.pumpWidget(const SizedBox.shrink());

      // Now complete poll #1 as pending; loop must not schedule poll #2.
      firstPoll.complete(
        const thukit.YuketangQrLoginPoll(
          status: 'pending',
          hasSessionCookie: false,
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(service.pollCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('cancels pending retry timer cleanly when closed mid-interval', (
      tester,
    ) async {
      final service = _FakeYuketangQrLoginService(
        onStartQrLogin: (_) async => const thukit.YuketangQrLoginSession(
          qrContent: 'https://pro.yuketang.cn/app-web-qr?token=jwt-timer',
          token: 'jwt-timer',
        ),
        onPollQrLogin: (_, _, _) async => const thukit.YuketangQrLoginPoll(
          status: 'pending',
          hasSessionCookie: false,
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          YuketangQrLoginDialog(
            service: service,
            pollInterval: const Duration(seconds: 5),
          ),
        ),
      );
      await tester.pump();
      expect(service.pollCalls, 1);

      // Unmount while the 5-second retry timer is active.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(service.pollCalls, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('YuketangReadPage QR login status banner', () {
    testWidgets('shows unauthenticated banner and refreshes status after login', (
      tester,
    ) async {
      var authenticated = false;
      final service = _FakeYuketangQrLoginService(
        onCheckLoginStatus: (_) async => authenticated
            ? thukit.YuketangLoginStatus(
                authenticated: true,
                hasSessionCookie: true,
                user: thukit.YuketangUserInfo(
                  userId: BigInt.from(1001),
                  name: '测试同学',
                  schoolNumber: '2024010001',
                  schoolName: '清华大学',
                ),
              )
            : const thukit.YuketangLoginStatus(
                authenticated: false,
                hasSessionCookie: false,
              ),
        onStartQrLogin: (_) async => const thukit.YuketangQrLoginSession(
          qrContent: 'https://pro.yuketang.cn/app-web-qr?token=jwt-page',
          token: 'jwt-page',
        ),
        onPollQrLogin: (_, _, _) async {
          authenticated = true;
          return thukit.YuketangQrLoginPoll(
            status: 'authenticated',
            userId: BigInt.from(1001),
            hasSessionCookie: true,
          );
        },
      );

      await tester.pumpWidget(
        _wrapApp(
          YuketangReadPage(
            embedded: true,
            qrLoginService: service,
            qrPollInterval: const Duration(milliseconds: 10),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('yuketang-unauthenticated-banner')),
        findsOneWidget,
      );
      expect(find.text('未登录'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('yuketang-banner-qr-login-button')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 150));

      expect(service.startCalls, 1);
      expect(service.pollCalls, 1);
      expect(service.statusCalls, greaterThanOrEqualTo(2));
      expect(
        find.byKey(const ValueKey<String>('yuketang-unauthenticated-banner')),
        findsNothing,
      );
      expect(find.text('测试同学'), findsOneWidget);
      expect(find.text('已登录'), findsWidgets);
    });
  });
}
