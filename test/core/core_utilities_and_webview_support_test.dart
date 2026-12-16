import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/course_color.dart';
import 'package:thudo/core/navigation/app_input_navigation.dart';
import 'package:thudo/core/webview/webview_browser_support.dart';
import 'package:thudo/state/swr_async_value.dart';
import 'package:webview_all/webview_all.dart';

void main() {
  group('SwrAsyncValueX', () {
    test('preserves previous value across loading and error transitions', () {
      const initial = AsyncData<String>('cached');
      final loading = initial.toSwrLoading();
      expect(loading.isLoading, isTrue);
      expect(loading.hasValue, isTrue);
      expect(loading.value, 'cached');

      final errored = initial.toSwrError(
        StateError('network'),
        StackTrace.empty,
      );
      expect(errored.hasError, isTrue);
      expect(errored.hasValue, isTrue);
      expect(errored.value, 'cached');

      const emptyLoading = AsyncLoading<String>();
      expect(emptyLoading.toSwrLoading().hasValue, isFalse);
      expect(
        emptyLoading.toSwrError(StateError('fail'), StackTrace.empty).hasValue,
        isFalse,
      );
    });
  });

  group('course_color', () {
    test('normalizes course titles and keys deterministically', () {
      expect(normalizeCourseTitle('课程：数据库原理（期末）'), '数据库原理');
      expect(normalizeCourseTitle('  操作系统  期末考试'), '操作系统');
      expect(normalizeCourseTitle('计算机网络 [实验]'), '计算机网络');
      expect(
        normalizeCourseKey(title: '数据库原理', courseId: ' CS101 '),
        'id:cs101',
      );
      expect(
        normalizeCourseKey(title: '数据库原理（单周）', courseId: '  '),
        'title:数据库原理',
      );
      expect(
        extractCourseTitleFromTodoDescription('课程：工程硕士数学'),
        '工程硕士数学',
      );
      expect(extractCourseTitleFromTodoDescription('  '), isNull);
      expect(extractCourseTitleFromTodoDescription('普通待办'), isNull);
    });

    test('detects exam events and resolves deterministic light/dark colors', () {
      expect(isExamScheduleEvent(kind: 'exam', title: '数学'), isTrue);
      expect(isExamScheduleEvent(kind: 'course', title: '算法期末测验'), isTrue);
      expect(isExamScheduleEvent(kind: 'course', title: 'Final Exam'), isTrue);
      expect(isExamScheduleEvent(kind: 'course', title: '软件工程'), isFalse);

      final c1 = courseAccentColor(
        title: '数据库原理',
        brightness: Brightness.light,
      );
      final c2 = courseAccentColor(
        title: '数据库原理（双周）',
        brightness: Brightness.light,
      );
      final cDark = courseAccentColor(
        title: '数据库原理',
        brightness: Brightness.dark,
      );
      expect(c1, c2);
      expect(c1, isNot(cDark));
      expect(stableCourseHash('cs101'), stableCourseHash('cs101'));
    });
  });

  group('AppTabHistoryController & AppNavigationBus', () {
    test('tracks back/forward stacks, caps depth at 32, and clears cleanly', () {
      final history = AppTabHistoryController();
      expect(history.canGoBack, isFalse);
      expect(history.canGoForward, isFalse);
      expect(history.popBack(0), isNull);
      expect(history.popForward(0), isNull);

      // Same-tab navigation is a no-op
      history.recordNavigation(from: 0, to: 0);
      expect(history.canGoBack, isFalse);

      history.recordNavigation(from: 0, to: 1);
      history.recordNavigation(from: 1, to: 2);
      expect(history.popBack(2), 1);
      expect(history.canGoForward, isTrue);
      expect(history.popForward(1), 2);
      expect(history.canGoForward, isFalse);

      // New navigation clears forward stack
      expect(history.popBack(2), 1);
      history.recordNavigation(from: 1, to: 3);
      expect(history.canGoForward, isFalse);

      // Cap at 32 entries
      history.clear();
      for (var i = 0; i < 40; i++) {
        history.recordNavigation(from: i, to: i + 1);
      }
      var popped = 0;
      while (history.popBack(99) != null) {
        popped++;
      }
      expect(popped, 32);
    });

    test('AppNavigationBus dispatches tab select, back/forward, and refresh when registered', () {
      final bus = AppNavigationBus.instance;
      int? selectedTab;
      var backCalls = 0;
      var forwardCalls = 0;
      var refreshCalls = 0;

      void selectTab(int idx) => selectedTab = idx;
      bus.registerShell(
        selectTab: selectTab,
        goBackTab: () {
          backCalls++;
          return true;
        },
        goForwardTab: () {
          forwardCalls++;
          return true;
        },
        onRefresh: () => refreshCalls++,
      );
      addTearDown(() => bus.unregisterShell(selectTab: selectTab));

      expect(bus.handleSelectTab(null, 2), isTrue);
      expect(selectedTab, 2);
      expect(bus.handleBack(null), isTrue);
      expect(backCalls, 1);
      expect(bus.handleForward(null), isTrue);
      expect(forwardCalls, 1);
      expect(bus.handleRefresh(), isTrue);
      expect(refreshCalls, 1);
    });
  });

  group('webview_browser_support', () {
    test('resolveCompatibleWebViewUserAgent upgrades incomplete UAs per platform', () {
      expect(
        resolveCompatibleWebViewUserAgent(
          platform: TargetPlatform.macOS,
          currentUserAgent:
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)',
        ),
        contains('Version/18.3 Safari/605.1.15'),
      );
      expect(
        resolveCompatibleWebViewUserAgent(
          platform: TargetPlatform.macOS,
          currentUserAgent: kMacOsSafariUserAgentFallback,
        ),
        isNull,
      );
      expect(
        resolveCompatibleWebViewUserAgent(
          platform: TargetPlatform.iOS,
          currentUserAgent: '',
        ),
        kIosSafariUserAgentFallback,
      );
      expect(
        resolveCompatibleWebViewUserAgent(
          platform: TargetPlatform.android,
          currentUserAgent:
              'Mozilla/5.0 (Linux; Android 14; Pixel 8; wv) AppleWebKit/537.36 Version/4.0 Chrome/120.0.0.0 Mobile Safari/537.36',
        ),
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 Chrome/120.0.0.0 Mobile Safari/537.36',
      );
      expect(
        resolveCompatibleWebViewUserAgent(
          platform: TargetPlatform.windows,
          currentUserAgent: 'Edg/120',
        ),
        isNull,
      );
    });

    test('isBenignWebViewResourceError filters cancellations and policy interruptions only', () {
      expect(
        isBenignWebViewResourceError(
          const WebResourceError(errorCode: -999, description: 'cancelled'),
        ),
        isTrue,
      );
      expect(
        isBenignWebViewResourceError(
          const WebResourceError(errorCode: -3, description: 'ERR_ABORTED'),
        ),
        isTrue,
      );
      expect(
        isBenignWebViewResourceError(
          const WebResourceError(
            errorCode: 102,
            description: 'Frame load interrupted',
          ),
        ),
        isTrue,
      );
      expect(
        isBenignWebViewResourceError(
          const WebResourceError(
            errorCode: -1009,
            description: 'The Internet connection appears to be offline.',
          ),
        ),
        isFalse,
      );
    });

    test('file selector and picked path formatting obey platform rules', () {
      expect(shouldInstallCustomWebViewFileSelector(TargetPlatform.macOS), isTrue);
      expect(shouldInstallCustomWebViewFileSelector(TargetPlatform.android), isTrue);
      expect(shouldInstallCustomWebViewFileSelector(TargetPlatform.linux), isTrue);
      expect(shouldInstallCustomWebViewFileSelector(TargetPlatform.iOS), isFalse);
      expect(shouldInstallCustomWebViewFileSelector(TargetPlatform.windows), isFalse);

      expect(
        formatPickedFilePathForWebView(
          '/tmp/homework.pdf',
          platform: TargetPlatform.android,
        ),
        'file:///tmp/homework.pdf',
      );
      expect(
        formatPickedFilePathForWebView(
          'content://media/external/file/42',
          platform: TargetPlatform.android,
        ),
        'content://media/external/file/42',
      );
      expect(
        formatPickedFilePathForWebView(
          '/Users/student/hw.pdf',
          platform: TargetPlatform.macOS,
        ),
        '/Users/student/hw.pdf',
      );
    });

    test('buildWebViewFileTypeGroups maps accept hints and allows all on wildcards', () {
      expect(buildWebViewFileTypeGroups(const []), isEmpty);
      expect(buildWebViewFileTypeGroups(const ['*/*']), isEmpty);
      expect(buildWebViewFileTypeGroups(const ['application/*']), isEmpty);

      final groups = buildWebViewFileTypeGroups(const ['.pdf,.docx', 'image/*']);
      expect(groups, hasLength(1));
      expect(groups.single.extensions, containsAll(['pdf', 'docx', 'png', 'jpg']));
    });

    test('resolveWebViewDownloadFilename decodes RFC 5987, percent-encoded headers, and infers MIME extension', () {
      final rfc5987 = resolveWebViewDownloadFilename(
        WebViewDownloadRequest(
          id: 'dl-1',
          url: 'https://learn.tsinghua.edu.cn/download/123',
          contentDisposition:
              "attachment; filename*=UTF-8''%E4%BD%9C%E4%B8%9A1.pdf",
          supportedActions: const <WebViewDownloadAction>{},
        ),
      );
      expect(rfc5987, '作业1.pdf');

      final mimeInferred = resolveWebViewDownloadFilename(
        WebViewDownloadRequest(
          id: 'dl-2',
          url: 'https://learn.tsinghua.edu.cn/download/report',
          mimeType: 'application/pdf; charset=utf-8',
          supportedActions: const <WebViewDownloadAction>{},
        ),
      );
      expect(mimeInferred, 'report.pdf');

      final sanitized = resolveWebViewDownloadFilename(
        WebViewDownloadRequest(
          id: 'dl-3',
          url: 'https://example.com/',
          suggestedFilename: '../../evil:file*name?.txt',
          supportedActions: const <WebViewDownloadAction>{},
        ),
      );
      expect(sanitized, isNot(contains('..')));
      expect(sanitized, isNot(contains('/')));
      expect(sanitized, endsWith('.txt'));
    });
  });
}
