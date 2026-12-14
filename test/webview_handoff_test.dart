import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';

void main() {
  tearDown(() {
    AppWebViewBridge.instance.reset();
  });

  group('CampusWebViewModels & AppWebViewBridge', () {
    test('cookie and session models preserve fields and equality', () {
      const cookie = CampusWebViewCookie(
        name: 'JSESSIONID',
        value: 'abc123',
        domain: 'learn.tsinghua.edu.cn',
        path: '/f',
        secure: true,
        httpOnly: true,
        expiresEpochMs: 1798761600000,
      );

      expect(
        cookie.expiresAt,
        DateTime.fromMillisecondsSinceEpoch(1798761600000, isUtc: true),
      );
      expect(cookie.copyWith(value: 'xyz').value, 'xyz');

      const sessionA = CampusWebViewSession(
        targetUrl: 'https://learn.tsinghua.edu.cn/',
        cookies: <CampusWebViewCookie>[cookie],
        authenticated: true,
        note: 'synced',
      );
      const sessionB = CampusWebViewSession(
        targetUrl: 'https://learn.tsinghua.edu.cn/',
        cookies: <CampusWebViewCookie>[cookie],
        authenticated: true,
        note: 'synced',
      );

      expect(sessionA, equals(sessionB));
      expect(sessionA.hashCode, equals(sessionB.hashCode));
    });

    test('prepareSession falls back cleanly when unregistered or failing', () async {
      final fallback = await AppWebViewBridge.instance.prepareSession(
        'https://info.tsinghua.edu.cn/',
      );
      expect(fallback.authenticated, isFalse);
      expect(fallback.targetUrl, 'https://info.tsinghua.edu.cn/');
      expect(fallback.cookies, isEmpty);

      AppWebViewBridge.instance.registerSessionLoader((_) async {
        throw StateError('network offline');
      });
      final onError = await AppWebViewBridge.instance.prepareSession(
        'https://thos.tsinghua.edu.cn/fp/',
      );
      expect(onError.authenticated, isFalse);
      expect(onError.note, contains('network offline'));
    });

    test('prepareSession bypasses campus session injection for external hosts', () async {
      var loaderCalled = false;
      AppWebViewBridge.instance.registerSessionLoader((_) async {
        loaderCalled = true;
        return const CampusWebViewSession(
          targetUrl: 'https://pro.yuketang.cn/',
          authenticated: true,
        );
      });

      final session = await AppWebViewBridge.instance.prepareSession(
        'https://pro.yuketang.cn/',
      );
      expect(loaderCalled, isFalse);
      expect(session.authenticated, isFalse);
      expect(session.cookies, isEmpty);
      expect(session.note, contains('外部站点'));
    });
  });

  group('CampusWebViewRegistry', () {
    test('builds verified official roaming and deep-link URLs', () {
      expect(
        CampusWebViewRegistry.infoRoamingUrl('56B13DDF68BB3DEA13D98E1E3E776D3E'),
        'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp?yyfwid=56B13DDF68BB3DEA13D98E1E3E776D3E',
      );
      expect(
        CampusWebViewRegistry.learnHomeUrl,
        'https://learn.tsinghua.edu.cn/f/wlxt/index/course/student/',
      );
      expect(
        CampusWebViewRegistry.learnHomeworkUrl('2026-CS101', 'hw-42'),
        'https://learn.tsinghua.edu.cn/f/wlxt/kczy/zy/student/tijiao?wlkcid=2026-CS101&xszyid=hw-42',
      );
      expect(
        CampusWebViewRegistry.learnHomeworkUrl(
          '2026-CS101',
          'hw-42',
          state: 'graded',
        ),
        'https://learn.tsinghua.edu.cn/f/wlxt/kczy/zy/student/viewCj?wlkcid=2026-CS101&xszyid=hw-42',
      );
      expect(
        CampusWebViewRegistry.libraryStudyRoomUrl,
        'https://cab.lib.tsinghua.edu.cn/',
      );
      expect(
        CampusWebViewRegistry.learnCourseHomeworkListUrl('2026-CS101'),
        'https://learn.tsinghua.edu.cn/f/wlxt/kczy/zy/student/beforePageList?wlkcid=2026-CS101',
      );
      expect(
        CampusWebViewRegistry.learnCourseFilesUrl('2026-CS101'),
        'https://learn.tsinghua.edu.cn/f/wlxt/kj/wlkc_kjxxb/student/beforePageList?wlkcid=2026-CS101&sfgk=0',
      );
      expect(
        CampusWebViewRegistry.thosServiceUrl('srv-99'),
        'https://thos.tsinghua.edu.cn/fp/view?m=fp#from=hall&serveID=srv-99',
      );
      expect(
        CampusWebViewRegistry.thosServiceUrl('   '),
        'https://thos.tsinghua.edu.cn/fp/',
      );
      expect(
        CampusWebViewRegistry.thosTaskUrl('task-7'),
        'https://thos.tsinghua.edu.cn/fp/view?m=fp#act=fp/taskcenter/taskdetail&taskId=task-7',
      );
      expect(
        CampusWebViewRegistry.campusEventsUrl,
        'https://info.tsinghua.edu.cn/f/info/hdrc_fg/student/index',
      );
      expect(
        CampusWebViewRegistry.universityLeadershipMailboxUrl,
        'https://info.tsinghua.edu.cn/f/info/protal/route/P_JSSY_ZCDH_YJYFK_XLDXX',
      );
      expect(
        CampusWebViewRegistry.dormElectricityPurchaseUrl,
        'https://myhome.tsinghua.edu.cn/netweb_user/recharge_ele.aspx',
      );
      expect(
        CampusWebViewRegistry.homePasswordResetUrl,
        'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp?yyfwid=C20D4771C54C52C878E4911F3ABC2F43',
      );
      expect(
        CampusWebViewRegistry.accountPasswordChangeUrl,
        'https://id.tsinghua.edu.cn/do/off/ui/pwd/change',
      );
      expect(
        CampusWebViewRegistry.counselingCenterUrl,
        'https://xinli.tsinghua.edu.cn/',
      );
      expect(
        CampusWebViewRegistry.workStudyUrl,
        'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp?yyfwid=C40FD86CD80E21F3C7651DFF4B05CB3D',
      );
      expect(
        CampusWebViewRegistry.internationalExchangeUrl,
        'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp?yyfwid=E40FEBE22D5EA347AB39DCE1F64F8B21',
      );
      expect(
        CampusWebViewRegistry.rainClassroomUrl,
        'https://pro.yuketang.cn/',
      );
    });

    test('all registered destinations have unique ids and valid HTTPS URLs', () {
      final seenIds = <String>{};
      expect(CampusWebViewRegistry.destinations.length, greaterThanOrEqualTo(65));

      for (final destination in CampusWebViewRegistry.destinations) {
        expect(seenIds.add(destination.id), isTrue, reason: destination.id);
        final uri = Uri.tryParse(destination.url);
        expect(uri, isNotNull, reason: destination.url);
        expect(uri!.scheme, 'https', reason: destination.url);
        expect(
          uri.host.contains('tsinghua.edu.cn') || uri.host == 'pro.yuketang.cn',
          isTrue,
          reason: destination.url,
        );
        if (destination.yyfwid != null) {
          expect(
            destination.url,
            CampusWebViewRegistry.infoRoamingUrl(destination.yyfwid!),
          );
        }
      }

      expect(
        CampusWebViewRegistry.findById('campus_deepseek')?.url,
        CampusWebViewRegistry.infoRoamingUrl('19D04E39D96B36C494F2E48A1A4741FD'),
      );
    });
  });

  group('AuthenticatedWebViewPage widget handoff', () {
    testWidgets(
      'injects valid cookies, skips malformed ones, updates toolbar and fires onClosed',
      (WidgetTester tester) async {
        final targetUrl = CampusWebViewRegistry.learnHomeworkUrl('c1', 'h2');
        final injected = <CampusWebViewCookie>[];
        var backCalls = 0;
        var forwardCalls = 0;
        var reloadCalls = 0;
        var closedCount = 0;
        AuthenticatedWebViewBuildContext? capturedContext;

        AppWebViewBridge.instance.registerSessionLoader((url) async {
          return CampusWebViewSession(
            targetUrl: url,
            authenticated: true,
            cookies: const <CampusWebViewCookie>[
              CampusWebViewCookie(
                name: 'JSESSIONID',
                value: 'valid-token',
                domain: '',
                path: '',
                secure: true,
                httpOnly: true,
              ),
              CampusWebViewCookie(
                name: '',
                value: 'broken-empty-name',
                domain: 'learn.tsinghua.edu.cn',
              ),
              CampusWebViewCookie(
                name: 'BAD_COOKIE',
                value: 'throws-in-injector',
                domain: 'learn.tsinghua.edu.cn',
              ),
              CampusWebViewCookie(
                name: 'XSRF-TOKEN',
                value: 'csrf-456',
                domain: 'learn.tsinghua.edu.cn',
                path: '/',
                secure: true,
              ),
            ],
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      openAuthenticatedWebView(
                        context,
                        title: '提交作业',
                        url: targetUrl,
                        onClosed: () => closedCount++,
                        cookieInjector: (cookie, uri) async {
                          if (cookie.name == 'BAD_COOKIE') {
                            throw const FormatException('malformed cookie');
                          }
                          injected.add(cookie);
                        },
                        webViewBuilder: (context, webViewCtx) {
                          capturedContext = webViewCtx;
                          webViewCtx.registerActions(
                            AuthenticatedWebViewActions(
                              goBack: () async => backCalls++,
                              goForward: () async => forwardCalls++,
                              reload: () async => reloadCalls++,
                            ),
                          );
                          return Center(
                            child: Text('WEBVIEW:${webViewCtx.currentUrl}'),
                          );
                        },
                      );
                    },
                    child: const Text('打开作业页'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('打开作业页'));
        await tester.pumpAndSettle();

        // Verifies cookie injection ran before rendering WebView and skipped bad cookies.
        expect(injected.length, 2);
        expect(injected[0].name, 'JSESSIONID');
        expect(injected[0].domain, 'learn.tsinghua.edu.cn');
        expect(injected[0].path, '/');
        expect(injected[1].name, 'XSRF-TOKEN');
        expect(capturedContext, isNotNull);
        expect(capturedContext!.injectedCookies.length, 2);
        expect(capturedContext!.skippedCookies.length, 2);

        // Verifies Tsinghua-themed AppBar metadata and authenticated badge.
        expect(find.text('提交作业'), findsOneWidget);
        expect(find.text('learn.tsinghua.edu.cn · 免登录安全页'), findsOneWidget);
        expect(find.text('已同步校园登录态'), findsOneWidget);
        expect(find.text('WEBVIEW:$targetUrl'), findsOneWidget);

        // Progress bar is hidden at 1.0, shown when loading mid-navigation.
        expect(
          find.byKey(const Key('webview_loading_progress')),
          findsNothing,
        );
        capturedContext!.updateNavigationState(
          canGoBack: true,
          canGoForward: true,
          progress: 0.45,
          currentUrl: 'https://learn.tsinghua.edu.cn/f/wlxt/index',
        );
        await tester.pump();

        expect(
          find.byKey(const Key('webview_loading_progress')),
          findsOneWidget,
        );

        // Toolbar Back / Forward / Refresh buttons dispatch to registered actions.
        await tester.tap(find.byKey(const Key('webview_back_button')));
        await tester.tap(find.byKey(const Key('webview_forward_button')));
        await tester.tap(find.byKey(const Key('webview_refresh_button')));
        await tester.pump();

        expect(backCalls, 1);
        expect(forwardCalls, 1);
        expect(reloadCalls, 1);

        // Closing via AppBar back button pops route and fires onClosed once.
        await tester.tap(find.byKey(const Key('webview_close_button')));
        await tester.pumpAndSettle();

        expect(find.text('打开作业页'), findsOneWidget);
        expect(closedCount, 1);
      },
    );

    testWidgets(
      'shows unauthenticated badge when session is not synced and supports Escape close',
      (WidgetTester tester) async {
        final completer = Completer<CampusWebViewSession>();
        var closedCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    openAuthenticatedWebView(
                      context,
                      title: '办事大厅',
                      url: CampusWebViewRegistry.thosDirectHomeUrl,
                      onClosed: () => closedCount++,
                      sessionLoader: (_) => completer.future,
                      webViewBuilder: (_, ctx) => Text('URL:${ctx.currentUrl}'),
                    );
                  },
                  child: const Text('打开办事大厅'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('打开办事大厅'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // While preparing session, progress bar and syncing badge are visible.
        expect(find.text('同步会话中'), findsOneWidget);
        expect(
          find.byKey(const Key('webview_loading_progress')),
          findsOneWidget,
        );

        completer.complete(
          const CampusWebViewSession.unauthenticated(
            CampusWebViewRegistry.thosDirectHomeUrl,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('需要页内登录'), findsOneWidget);
        expect(find.text('thos.tsinghua.edu.cn · 校园网页'), findsOneWidget);

        // Escape key routed via AppNavigationBus pops the page and triggers onClosed.
        final handled = AppNavigationBus.instance.dispatchPageKey(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.escape,
            logicalKey: LogicalKeyboardKey.escape,
            timeStamp: Duration.zero,
          ),
        );
        expect(handled, isTrue);
        await tester.pumpAndSettle();

        expect(find.text('打开办事大厅'), findsOneWidget);
        expect(closedCount, 1);
      },
    );

    testWidgets(
      'switches badge to 2FA prompt and shows session note banner when redirected to id.tsinghua.edu.cn',
      (WidgetTester tester) async {
        AuthenticatedWebViewBuildContext? capturedContext;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    openAuthenticatedWebView(
                      context,
                      title: '网上报修',
                      subtitle: '信息门户 · 免登录直达',
                      url: CampusWebViewRegistry.dormRepairUrl,
                      sessionLoader: (_) async => const CampusWebViewSession(
                        targetUrl: 'https://93001.tsinghua.edu.cn/',
                        authenticated: true,
                        note: '如触发二次验证，请在页内完成验证',
                      ),
                      webViewBuilder: (_, ctx) {
                        capturedContext = ctx;
                        return Text('URL:${ctx.currentUrl}');
                      },
                    );
                  },
                  child: const Text('打开网上报修'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('打开网上报修'));
        await tester.pumpAndSettle();

        expect(find.text('已同步校园登录态'), findsOneWidget);
        expect(
          find.byKey(const Key('webview_session_note_banner')),
          findsOneWidget,
        );

        capturedContext!.updateNavigationState(
          canGoBack: true,
          canGoForward: false,
          progress: 1.0,
          currentUrl: 'https://id.tsinghua.edu.cn/do/off/ui/auth/doubleauth/check',
        );
        await tester.pump();

        expect(find.text('需要二次验证'), findsOneWidget);
        expect(find.text('已同步校园登录态'), findsNothing);
        expect(find.text('信息门户 · 免登录直达'), findsNothing);
      },
    );
  });
}
