import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_all/webview_all.dart';
import 'package:webview_all_wkwebview/webview_all_wkwebview.dart';

import '../../data/thukit_failure.dart';
import '../design_system/thudo_colors.dart';
import '../design_system/thudo_motion.dart';
import '../design_system/thudo_spacing.dart';
import '../design_system/thudo_theme_extension.dart';
import '../logging/app_logger.dart';
import '../navigation/app_input_navigation.dart';
import '../widgets/thudo_activity_indicator.dart';
import '../widgets/thudo_forui_primitives.dart';
import '../widgets/thudo_skeleton.dart';
import '../widgets/thudo_surface.dart';
import 'campus_webview_models.dart';
import 'webview_browser_support.dart';

/// Navigation callbacks exposed by either the real [WebViewController] or a
/// headless test WebView implementation.
class AuthenticatedWebViewActions {
  const AuthenticatedWebViewActions({
    required this.goBack,
    required this.goForward,
    required this.reload,
  });

  final Future<void> Function() goBack;
  final Future<void> Function() goForward;
  final Future<void> Function() reload;
}

/// State handoff passed to [AuthenticatedWebViewBuilder] in widget tests or
/// custom embedding scenarios.
class AuthenticatedWebViewBuildContext {
  const AuthenticatedWebViewBuildContext({
    required this.session,
    required this.targetUri,
    required this.currentUrl,
    required this.injectedCookies,
    required this.skippedCookies,
    required this.registerActions,
    required this.updateNavigationState,
  });

  final CampusWebViewSession session;
  final Uri targetUri;
  final String currentUrl;
  final List<CampusWebViewCookie> injectedCookies;
  final List<CampusWebViewCookie> skippedCookies;

  /// Registers back/forward/reload callbacks wired to the toolbar buttons.
  final void Function(AuthenticatedWebViewActions actions) registerActions;

  /// Updates the page's navigation state (canGoBack, canGoForward, progress, URL).
  final void Function({
    bool? canGoBack,
    bool? canGoForward,
    double? progress,
    String? currentUrl,
  })
  updateNavigationState;
}

/// Optional builder hook used in headless widget tests where native platform
/// WebViews cannot instantiate.
typedef AuthenticatedWebViewBuilder =
    Widget Function(
      BuildContext context,
      AuthenticatedWebViewBuildContext webViewContext,
    );

/// Full-page Tsinghua-purple themed authenticated WebView.
///
/// Always pushed as a full-screen route (never inside a small dialog) so Linux
/// WebKitGTK, Windows WebView2, macOS WKWebView, iOS, and Android render cleanly
/// without clipping or IME issues.
class AuthenticatedWebViewPage extends StatefulWidget {
  const AuthenticatedWebViewPage({
    super.key,
    required this.title,
    required this.url,
    this.subtitle,
    this.onClosed,
    this.sessionLoader,
    this.webViewBuilder,
    this.cookieInjector,
    this.sessionPrepareTimeout = defaultSessionPrepareTimeout,
    this.cookieInjectionTimeout = defaultCookieInjectionTimeout,
    this.cookieInjectionTotalBudget = defaultCookieInjectionTotalBudget,
  });

  static const Duration defaultSessionPrepareTimeout = Duration(seconds: 25);
  static const Duration defaultCookieInjectionTimeout = Duration(seconds: 2);
  static const Duration defaultCookieInjectionTotalBudget = Duration(
    seconds: 8,
  );
  static const Duration _capabilityCallTimeout = Duration(seconds: 4);
  static const Duration _userAgentQueryTimeout = Duration(seconds: 2);

  final String title;
  final String url;
  final String? subtitle;
  final VoidCallback? onClosed;
  final CampusWebViewSessionLoader? sessionLoader;
  final AuthenticatedWebViewBuilder? webViewBuilder;
  final CampusWebViewCookieInjector? cookieInjector;
  final Duration sessionPrepareTimeout;
  final Duration cookieInjectionTimeout;
  final Duration cookieInjectionTotalBudget;

  static const Set<String> _oneTimeSsoTicketKeys = <String>{
    'ticket',
    'st',
    'ssoticket',
    'sso_ticket',
    'token',
    'auth_token',
    'code',
    'sid',
  };

  /// Returns true when [uri] carries a non-empty one-time CAS/SSO ticket or
  /// token parameter in query parameters or hash fragment on a non-login
  /// campus page (aligned with `thukit`'s `url_has_one_time_sso_ticket`).
  @visibleForTesting
  static bool hasOneTimeSsoTicket(Uri? uri) {
    if (uri == null) return false;
    if (_AuthenticatedWebViewPageState._isCampusLoginUrl(uri) ||
        _AuthenticatedWebViewPageState._isIdentityTwoFactorUrl(uri)) {
      return false;
    }
    for (final entry in uri.queryParameters.entries) {
      if (_oneTimeSsoTicketKeys.contains(entry.key.toLowerCase()) &&
          entry.value.trim().isNotEmpty) {
        return true;
      }
    }
    final fragment = uri.fragment;
    if (fragment.isNotEmpty) {
      final qIdx = fragment.indexOf('?');
      final fragmentQuery = qIdx >= 0 ? fragment.substring(qIdx + 1) : fragment;
      for (final pair in fragmentQuery.split('&')) {
        final eqIdx = pair.indexOf('=');
        if (eqIdx < 0) continue;
        final key = pair.substring(0, eqIdx).trim().toLowerCase();
        final value = pair.substring(eqIdx + 1).trim();
        if (_oneTimeSsoTicketKeys.contains(key) && value.isNotEmpty) {
          return true;
        }
      }
    }
    return false;
  }

  /// Returns true when reloading [uri] should re-request a fresh SSO session
  /// from `thukit` instead of calling `controller.reload()` on a consumed
  /// ticket or IdP login/2FA page.
  @visibleForTesting
  static bool shouldReauthenticateOnReload(Uri? uri) {
    if (uri == null) return false;
    return hasOneTimeSsoTicket(uri) ||
        _AuthenticatedWebViewPageState._isCampusLoginUrl(uri) ||
        _AuthenticatedWebViewPageState._isIdentityTwoFactorUrl(uri);
  }

  /// Returns true when a campus app/SPA (such as `93001.tsinghua.edu.cn`,
  /// direct or via WebVPN) redirects to `id.tsinghua.edu.cn` or WebVPN
  /// login/2FA and warrants a single automatic session refresh.
  @visibleForTesting
  static bool isAuthRedirectFromCampusApp({
    required Uri? destination,
    required Uri? originalTarget,
  }) {
    if (destination == null) return false;
    final isAuthDest =
        _AuthenticatedWebViewPageState._isCampusLoginUrl(destination) ||
        _AuthenticatedWebViewPageState._isIdentityTwoFactorUrl(destination);
    if (!isAuthDest) return false;
    final originalHost = originalTarget?.host.toLowerCase() ?? '';
    if (originalHost == 'id.tsinghua.edu.cn') return false;
    if (originalHost == 'webvpn.tsinghua.edu.cn' &&
        (originalTarget!.path.isEmpty ||
            originalTarget.path == '/' ||
            _AuthenticatedWebViewPageState._isCampusLoginUrl(originalTarget))) {
      return false;
    }
    return true;
  }

  /// Builds ordered platform-compatible cookie candidates for [cookie] and
  /// [targetUri] so leading-dot domains and host-only cookies are not silently
  /// skipped by stricter WebView cookie stores.
  @visibleForTesting
  static List<CampusWebViewCookie> buildCompatibleCookiesForInjection(
    CampusWebViewCookie cookie,
    Uri targetUri,
  ) {
    final rawDomain = cookie.domain.trim();
    final resolvedDomain = rawDomain.isEmpty ? targetUri.host : rawDomain;
    final rawPath = cookie.path.trim();
    final resolvedPath = rawPath.isEmpty
        ? '/'
        : (rawPath.startsWith('/') ? rawPath : '/$rawPath');

    final candidates = <CampusWebViewCookie>[];
    final seenKeys = <String>{};

    void addCandidate(CampusWebViewCookie c) {
      final key = '${c.domain.toLowerCase()}|${c.path}|${c.expiresAt?.millisecondsSinceEpoch}';
      if (seenKeys.add(key)) {
        candidates.add(c);
      }
    }

    final primary = cookie.copyWith(
      domain: resolvedDomain,
      path: resolvedPath,
    );
    addCandidate(primary);

    if (resolvedDomain.startsWith('.') && resolvedDomain.length > 1) {
      final stripped = resolvedDomain.substring(1);
      addCandidate(
        cookie.copyWith(domain: stripped, path: resolvedPath),
      );
      if (targetUri.host.isNotEmpty &&
          targetUri.host.toLowerCase() != stripped.toLowerCase() &&
          targetUri.host.toLowerCase().endsWith(resolvedDomain.toLowerCase())) {
        addCandidate(
          cookie.copyWith(domain: targetUri.host, path: resolvedPath),
        );
      }
    }

    // Session-scoped fallback (expiresAt: null) in case a platform store
    // rejects a specific expiry timestamp.
    if (cookie.expiresAt != null) {
      addCandidate(
        CampusWebViewCookie(
          name: primary.name,
          value: primary.value,
          domain: resolvedDomain.startsWith('.') && resolvedDomain.length > 1
              ? resolvedDomain.substring(1)
              : resolvedDomain,
          path: resolvedPath,
          secure: primary.secure,
          httpOnly: primary.httpOnly,
        ),
      );
    }

    return candidates;
  }

  @override
  State<AuthenticatedWebViewPage> createState() =>
      _AuthenticatedWebViewPageState();
}

class _AuthenticatedWebViewPageState extends State<AuthenticatedWebViewPage> {
  static const AppLogger _log = AppLogger('webview');

  WebViewController? _controller;
  AuthenticatedWebViewActions? _actions;

  CampusWebViewSession? _session;
  Uri? _targetUri;
  String _currentUrl = '';
  double _progress = 0.0;
  bool _isPreparingSession = true;
  bool _canGoBack = false;
  bool _canGoForward = false;
  String? _loadError;
  bool _didNotifyClosed = false;
  bool _isPickingFiles = false;
  int _autoReauthAttempts = 0;
  bool _isReauthenticating = false;
  static const int _maxAutoReauthAttempts = 1;
  _WebViewDownloadBannerState? _downloadBanner;
  final Map<String, String> _downloadFilenames = <String, String>{};
  final Map<String, String> _downloadTargetPaths = <String, String>{};

  final List<CampusWebViewCookie> _injectedCookies = <CampusWebViewCookie>[];
  final List<CampusWebViewCookie> _skippedCookies = <CampusWebViewCookie>[];

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.url;
    AppNavigationBus.instance.pushPageKeyHandler(_handlePageKey);
    unawaited(_initializeSessionAndWebView());
  }

  @override
  void dispose() {
    AppNavigationBus.instance.removePageKeyHandler(_handlePageKey);
    _notifyClosedOnce();
    super.dispose();
  }

  void _notifyClosedOnce() {
    if (_didNotifyClosed) return;
    _didNotifyClosed = true;
    widget.onClosed?.call();
  }

  Map<String, Object?> _safeUriLogFields(
    Uri? uri, {
    String prefix = '',
  }) {
    final hostKey = prefix.isEmpty ? 'host' : '${prefix}Host';
    final pathKey = prefix.isEmpty ? 'path' : '${prefix}Path';
    return <String, Object?>{
      hostKey: uri?.host ?? '',
      pathKey: uri?.path ?? '',
    };
  }

  Future<CampusWebViewSession> _prepareSessionBounded() async {
    final sw = Stopwatch()..start();
    final initialUri = Uri.tryParse(widget.url.trim());
    _log.info('webview_session_start', fields: _safeUriLogFields(initialUri));
    try {
      final session = await AppWebViewBridge.instance
          .prepareSession(widget.url, overrideLoader: widget.sessionLoader)
          .timeout(widget.sessionPrepareTimeout);
      final targetUri = Uri.tryParse(session.targetUrl.trim());
      _log.info(
        'webview_session_ready',
        fields: <String, Object?>{
          ..._safeUriLogFields(targetUri, prefix: 'target'),
          'authenticated': session.authenticated,
          'handoffCount': session.cookies.length,
          'hasNote': session.note != null && session.note!.trim().isNotEmpty,
          'durationMs': sw.elapsedMilliseconds,
        },
      );
      return session;
    } on TimeoutException {
      _log.warn(
        'webview_session_timeout',
        fields: <String, Object?>{
          ..._safeUriLogFields(initialUri),
          'timeoutMs': widget.sessionPrepareTimeout.inMilliseconds,
          'durationMs': sw.elapsedMilliseconds,
        },
      );
      return CampusWebViewSession.unauthenticated(
        widget.url,
        note: '校园登录态同步超时，已尝试直接打开页面，可在页面内刷新或重试。',
      );
    } on Object catch (error) {
      _log.warn(
        'webview_session_error',
        error: error,
        fields: <String, Object?>{
          ..._safeUriLogFields(initialUri),
          'durationMs': sw.elapsedMilliseconds,
        },
      );
      return CampusWebViewSession.unauthenticated(
        widget.url,
        note: '校园登录态同步失败：${thuKitErrorMessage(error)}',
      );
    }
  }

  Future<void> _initializeSessionAndWebView() async {
    _autoReauthAttempts = 0;
    _isReauthenticating = false;
    final totalSw = Stopwatch()..start();
    if (mounted) {
      setState(() {
        _isPreparingSession = true;
        _loadError = null;
        _progress = 0.0;
        _injectedCookies.clear();
        _skippedCookies.clear();
      });
    }

    CampusWebViewSession? session;
    Uri? targetUri;
    try {
      session = await _prepareSessionBounded();
      if (!mounted) return;

      targetUri =
          Uri.tryParse(session.targetUrl) ?? Uri.tryParse(widget.url);
      if (targetUri == null || !targetUri.hasScheme) {
        _log.warn(
          'webview_invalid_target_url',
          fields: _safeUriLogFields(targetUri, prefix: 'target'),
        );
        setState(() {
          _session = session;
          _isPreparingSession = false;
          _progress = 1.0;
          _loadError = '无效的网页地址：${session!.targetUrl}';
        });
        return;
      }

      if (widget.webViewBuilder != null) {
        await _injectSessionCookies(session, targetUri);
        if (!mounted) return;
        setState(() {
          _session = session;
          _targetUri = targetUri;
          _currentUrl = targetUri.toString();
          _isPreparingSession = false;
          _progress = 1.0;
        });
        return;
      }

      // Create the native controller BEFORE injecting cookies so macOS/iOS
      // WebKit has an active WKWebView/WebKit networking context before
      // WKHTTPCookieStore.setCookie runs (avoiding WebKit's pre-WebView
      // completion-handler stall).
      final initSw = Stopwatch()..start();
      final controller = _createPlatformWebViewController();
      await _injectSessionCookies(session, targetUri);
      if (!mounted) return;

      try {
        await controller
            .setJavaScriptMode(JavaScriptMode.unrestricted)
            .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
      } catch (error) {
        _log.warn('webview_js_mode_failed', error: error);
      }
      await _configureBrowserCapabilities(controller);
      await controller
          .setNavigationDelegate(
            NavigationDelegate(
              onNavigationRequest: _handleNavigationRequest,
              onProgress: (int progress) {
                if (!mounted) return;
                setState(() {
                  _progress = (progress.clamp(0, 100)) / 100.0;
                });
              },
              onPageStarted: (String url) {
                if (!mounted) return;
                final startedUri = Uri.tryParse(url);
                _log.info(
                  'webview_page_started',
                  fields: _safeUriLogFields(startedUri),
                );
                if (_shouldInterceptAuthRedirect(startedUri)) {
                  _autoReauthAttempts++;
                  unawaited(_reprepareAndReloadTarget(controller));
                  return;
                }
                setState(() {
                  _currentUrl = url;
                  _loadError = null;
                  if (_progress >= 1.0) {
                    _progress = 0.05;
                  }
                });
                unawaited(_syncNavigationAvailability());
              },
              onPageFinished: (String url) {
                if (!mounted) return;
                _log.info(
                  'webview_page_finished',
                  fields: _safeUriLogFields(Uri.tryParse(url)),
                );
                setState(() {
                  _currentUrl = url;
                  _progress = 1.0;
                });
                unawaited(_syncNavigationAvailability());
              },
              onUrlChange: (UrlChange change) {
                final nextUrl = change.url;
                if (!mounted || nextUrl == null || nextUrl.isEmpty) return;
                setState(() {
                  _currentUrl = nextUrl;
                });
                unawaited(_syncNavigationAvailability());
              },
              onWebResourceError: (WebResourceError error) {
                if (!mounted) return;
                if (isBenignWebViewResourceError(error)) {
                  return;
                }
                _log.warn(
                  'webview_resource_error',
                  fields: <String, Object?>{
                    'errorCode': error.errorCode,
                    'isMainFrame': error.isForMainFrame ?? true,
                    ..._safeUriLogFields(_resolvedUri),
                  },
                );
                if (error.isForMainFrame ?? true) {
                  setState(() {
                    _loadError = error.description;
                    _progress = 1.0;
                  });
                }
              },
            ),
          )
          .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
      await _configureDownloadDelegate(controller);

      _controller = controller;
      _actions = AuthenticatedWebViewActions(
        goBack: () async {
          if (await controller.canGoBack()) {
            await controller.goBack();
            await _syncNavigationAvailability();
          }
        },
        goForward: () async {
          if (await controller.canGoForward()) {
            await controller.goForward();
            await _syncNavigationAvailability();
          }
        },
        reload: () async {
          if (AuthenticatedWebViewPage.shouldReauthenticateOnReload(
            _resolvedUri,
          )) {
            _autoReauthAttempts = 0;
            await _reprepareAndReloadTarget(controller);
            return;
          }
          if (mounted) {
            setState(() {
              _loadError = null;
              _progress = 0.1;
            });
          }
          await controller.reload();
        },
      );

      setState(() {
        _session = session;
        _targetUri = targetUri;
        _currentUrl = targetUri!.toString();
        _isPreparingSession = false;
        _progress = 0.15;
      });

      _log.info(
        'webview_load_request',
        fields: <String, Object?>{
          ..._safeUriLogFields(targetUri, prefix: 'target'),
          'initMs': initSw.elapsedMilliseconds,
          'totalMs': totalSw.elapsedMilliseconds,
        },
      );
      await controller
          .loadRequest(targetUri)
          .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
      await _syncNavigationAvailability();
    } catch (error) {
      _log.warn(
        'webview_init_failed',
        error: error,
        fields: <String, Object?>{
          ..._safeUriLogFields(targetUri ?? Uri.tryParse(widget.url)),
          'durationMs': totalSw.elapsedMilliseconds,
        },
      );
      if (!mounted) return;
      setState(() {
        _session = session;
        _targetUri = targetUri;
        _isPreparingSession = false;
        _progress = 1.0;
        _loadError = '无法初始化内嵌浏览器：${thuKitErrorMessage(error)}';
      });
    }
  }

  WebViewController _createPlatformWebViewController() {
    PlatformWebViewControllerCreationParams params =
        const PlatformWebViewControllerCreationParams();
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        javaScriptCanOpenWindowsAutomatically: true,
      );
    }
    return WebViewController.fromPlatformCreationParams(
      params,
      onPermissionRequest: _handlePermissionRequest,
    );
  }

  Future<void> _configureBrowserCapabilities(
    WebViewController controller,
  ) async {
    // 1. Set a standards-compliant browser User-Agent so Tsinghua Web Learning
    //    and campus portals recognize WKWebView / WebView as a modern browser.
    //    On macOS/iOS WKWebView, querying getUserAgent() runs evaluateJavaScript
    //    on an unattached 0x0 WKWebView (which can stall waiting for a cold
    //    WebContent process); set the compatible Safari UA directly on macOS
    //    and bound getUserAgent() tightly elsewhere.
    try {
      String? currentUa;
      if (defaultTargetPlatform != TargetPlatform.macOS) {
        try {
          currentUa = await controller.getUserAgent().timeout(
            AuthenticatedWebViewPage._userAgentQueryTimeout,
          );
        } catch (_) {
          currentUa = null;
        }
      }
      final compatibleUa = resolveCompatibleWebViewUserAgent(
        platform: defaultTargetPlatform,
        currentUserAgent: currentUa,
      );
      if (compatibleUa != null && compatibleUa.isNotEmpty) {
        await controller
            .setUserAgent(compatibleUa)
            .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
      }
    } catch (error) {
      _log.debug('setUserAgent skipped', error: error);
    }

    // 2. Route target="_blank" and window.open() links into the same view so
    //    attachment downloads convert cleanly via DownloadBridge and previews
    //    support Back navigation without opening blank orphan popups.
    try {
      await controller
          .setPopupPolicy(WebViewPopupWindowPolicy.sameView)
          .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
    } catch (error) {
      _log.debug('setPopupPolicy skipped', error: error);
    }

    // 3. Wire JavaScript alert(), confirm(), and prompt() dialogs so campus
    //    sites' submission confirmations and validation notices actually show.
    try {
      await controller
          .setOnJavaScriptAlertDialog(_handleJavaScriptAlert)
          .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
    } catch (_) {}
    try {
      await controller
          .setOnJavaScriptConfirmDialog(_handleJavaScriptConfirm)
          .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
    } catch (_) {}
    try {
      await controller
          .setOnJavaScriptTextInputDialog(_handleJavaScriptPrompt)
          .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
    } catch (_) {}

    // 4. Enable native file chooser for <input type="file"> on platforms whose
    //    WebView does not supply a built-in panel (macOS, Android, Linux).
    if (!kIsWeb &&
        shouldInstallCustomWebViewFileSelector(defaultTargetPlatform)) {
      try {
        await controller
            .setFileSelector(_handleFileSelection)
            .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
      } catch (error) {
        _log.debug('setFileSelector skipped', error: error);
      }
    }
  }

  Future<void> _configureDownloadDelegate(WebViewController controller) async {
    if (kIsWeb) return;
    try {
      await controller
          .setDownloadDelegate(
            WebViewDownloadDelegate(
              onDownloadRequest: _handleDownloadRequest,
              onDownloadProgress: _handleDownloadProgress,
              onDownloadResult: _handleDownloadResult,
            ),
          )
          .timeout(AuthenticatedWebViewPage._capabilityCallTimeout);
    } catch (error) {
      _log.debug('setDownloadDelegate skipped', error: error);
    }
  }

  bool _shouldInterceptAuthRedirect(Uri? uri) {
    if (_isReauthenticating) return false;
    if (_autoReauthAttempts >= _maxAutoReauthAttempts) return false;
    final originalTarget = _targetUri ?? Uri.tryParse(widget.url);
    return AuthenticatedWebViewPage.isAuthRedirectFromCampusApp(
      destination: uri,
      originalTarget: originalTarget,
    );
  }

  Future<void> _reprepareAndReloadTarget(WebViewController controller) async {
    if (_isReauthenticating || !mounted) return;
    _isReauthenticating = true;
    try {
      setState(() {
        _loadError = null;
        _progress = 0.1;
        _injectedCookies.clear();
        _skippedCookies.clear();
      });
      final freshSession = await _prepareSessionBounded();
      if (!mounted) return;
      final freshTargetUri =
          Uri.tryParse(freshSession.targetUrl) ?? Uri.tryParse(widget.url);
      if (freshTargetUri == null || !freshTargetUri.hasScheme) {
        setState(() {
          _session = freshSession;
          _progress = 1.0;
          _loadError = '无效的网页地址：${freshSession.targetUrl}';
        });
        return;
      }
      await _injectSessionCookies(freshSession, freshTargetUri);
      if (!mounted) return;
      setState(() {
        _session = freshSession;
        _targetUri = freshTargetUri;
        _currentUrl = freshTargetUri.toString();
        _progress = 0.2;
      });
      await controller.loadRequest(freshTargetUri);
      await _syncNavigationAvailability();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = '重新同步校园登录态失败：${thuKitErrorMessage(error)}';
        _progress = 1.0;
      });
    } finally {
      _isReauthenticating = false;
    }
  }

  Future<NavigationDecision> _handleNavigationRequest(
    NavigationRequest request,
  ) async {
    final uri = Uri.tryParse(request.url);
    final scheme = uri?.scheme.toLowerCase() ?? '';
    if (uri != null && (scheme == 'mailto' || scheme == 'tel')) {
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      return NavigationDecision.prevent;
    }
    if (request.isMainFrame && _shouldInterceptAuthRedirect(uri)) {
      _autoReauthAttempts++;
      final controller = _controller;
      if (controller != null) {
        unawaited(_reprepareAndReloadTarget(controller));
        return NavigationDecision.prevent;
      }
    }
    return NavigationDecision.navigate;
  }

  Future<void> _handlePermissionRequest(
    WebViewPermissionRequest request,
  ) async {
    if (!mounted) {
      await request.deny();
      return;
    }
    final labels = <String>[
      if (request.types.contains(WebViewPermissionResourceType.camera)) '相机',
      if (request.types.contains(WebViewPermissionResourceType.microphone))
        '麦克风',
    ];
    final resourceText = labels.isEmpty ? '设备媒体权限' : labels.join('和');
    final host = _resolvedUri?.host ?? '当前网页';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('网页权限请求'),
        content: Text('$host 请求使用$resourceText，是否允许？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('拒绝'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('允许'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await request.grant();
    } else {
      await request.deny();
    }
  }

  Future<void> _handleJavaScriptAlert(
    JavaScriptAlertDialogRequest request,
  ) async {
    if (!mounted) return;
    final host = Uri.tryParse(request.url)?.host ?? _resolvedUri?.host ?? '';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(host.isNotEmpty ? host : '页面提示'),
        content: SingleChildScrollView(child: SelectableText(request.message)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  Future<bool> _handleJavaScriptConfirm(
    JavaScriptConfirmDialogRequest request,
  ) async {
    if (!mounted) return false;
    final host = Uri.tryParse(request.url)?.host ?? _resolvedUri?.host ?? '';
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(host.isNotEmpty ? host : '确认操作'),
        content: SingleChildScrollView(child: SelectableText(request.message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<String> _handleJavaScriptPrompt(
    JavaScriptTextInputDialogRequest request,
  ) async {
    if (!mounted) return '';
    final host = Uri.tryParse(request.url)?.host ?? _resolvedUri?.host ?? '';
    final textController = TextEditingController(
      text: request.defaultText ?? '',
    );
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(host.isNotEmpty ? host : '页面输入'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(request.message),
              const SizedBox(height: 12),
              TextField(
                controller: textController,
                autofocus: true,
                onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(''),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(textController.text),
              child: const Text('确定'),
            ),
          ],
        ),
      );
      return result ?? '';
    } finally {
      textController.dispose();
    }
  }

  Future<List<String>> _handleFileSelection(
    WebViewFileSelectorParams params,
  ) async {
    if (!mounted || _isPickingFiles) return const <String>[];
    _isPickingFiles = true;
    try {
      final platform = defaultTargetPlatform;
      if (params.allowsDirectories == true) {
        final dir = await getDirectoryPath(confirmButtonText: '选择文件夹');
        if (dir == null || dir.trim().isEmpty) return const <String>[];
        return <String>[
          formatPickedFilePathForWebView(dir, platform: platform),
        ];
      }

      final typeGroups = buildWebViewFileTypeGroups(params.acceptTypes);
      if (params.mode == WebViewFileSelectorMode.openMultiple) {
        final files = await openFiles(
          acceptedTypeGroups: typeGroups,
          confirmButtonText: '选择文件',
        );
        return <String>[
          for (final file in files)
            if (file.path.trim().isNotEmpty)
              formatPickedFilePathForWebView(file.path, platform: platform),
        ];
      }

      final file = await openFile(
        acceptedTypeGroups: typeGroups,
        confirmButtonText: '选择文件',
      );
      if (file == null || file.path.trim().isEmpty) {
        return const <String>[];
      }
      return <String>[
        formatPickedFilePathForWebView(file.path, platform: platform),
      ];
    } catch (error) {
      _log.warn('file selection failed', error: error);
      if (mounted) {
        showThudoToast(context, '无法打开文件选择器，请重试');
      }
      return const <String>[];
    } finally {
      _isPickingFiles = false;
    }
  }

  Future<WebViewDownloadDecision> _handleDownloadRequest(
    WebViewDownloadRequest request,
  ) async {
    final filename = resolveWebViewDownloadFilename(request);
    _downloadFilenames[request.id] = filename;

    if (request.supportedActions.contains(WebViewDownloadAction.saveToFile)) {
      try {
        final downloadsDir = await resolveWebViewDownloadsDirectory();
        final targetPath = await allocateUniqueDownloadPath(
          downloadsDir,
          filename,
        );
        _downloadTargetPaths[request.id] = targetPath;
        if (mounted) {
          setState(() {
            _downloadBanner = _WebViewDownloadBannerState(
              id: request.id,
              filename: filename,
              phase: _WebViewDownloadPhase.downloading,
              savedPath: targetPath,
              bytesReceived: 0,
              totalBytes: request.contentLength,
            );
          });
        }
        return WebViewDownloadDecision.saveToFile(targetPath);
      } catch (error) {
        _log.warn('download target error', error: error);
        if (mounted) {
          setState(() {
            _downloadBanner = _WebViewDownloadBannerState(
              id: request.id,
              filename: filename,
              phase: _WebViewDownloadPhase.failed,
              errorMessage: '无法写入下载目录：${thuKitErrorMessage(error)}',
            );
          });
        }
        return const WebViewDownloadDecision.cancel();
      }
    }

    if (request.supportedActions.contains(
      WebViewDownloadAction.platformDefault,
    )) {
      return const WebViewDownloadDecision.platformDefault();
    }

    if (request.supportedActions.contains(
      WebViewDownloadAction.handledExternally,
    )) {
      final uri = Uri.tryParse(request.url);
      if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
        unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
        if (mounted) {
          showThudoToast(context, '已交由系统浏览器下载：$filename');
        }
      }
      return const WebViewDownloadDecision.handledExternally();
    }

    return const WebViewDownloadDecision.cancel();
  }

  void _handleDownloadProgress(WebViewDownloadProgress progress) {
    if (!mounted) return;
    final current = _downloadBanner;
    if (current != null && current.id != progress.id) {
      return;
    }
    final filename = _downloadFilenames[progress.id] ?? current?.filename ?? '文件';
    setState(() {
      _downloadBanner = _WebViewDownloadBannerState(
        id: progress.id,
        filename: filename,
        phase: _WebViewDownloadPhase.downloading,
        savedPath: _downloadTargetPaths[progress.id] ?? current?.savedPath,
        bytesReceived: progress.bytesReceived,
        totalBytes: progress.totalBytes ?? current?.totalBytes,
      );
    });
  }

  void _handleDownloadResult(WebViewDownloadResult result) {
    final filename = _downloadFilenames.remove(result.id) ?? '文件';
    final fallbackPath = _downloadTargetPaths.remove(result.id);
    if (!mounted) return;
    switch (result.status) {
      case WebViewDownloadStatus.completed:
        final savedPath = (result.path?.trim().isNotEmpty ?? false)
            ? result.path!.trim()
            : fallbackPath;
        setState(() {
          _downloadBanner = _WebViewDownloadBannerState(
            id: result.id,
            filename: filename,
            phase: _WebViewDownloadPhase.completed,
            savedPath: savedPath,
          );
        });
        showThudoToast(context, '已下载到「下载」文件夹：$filename');
      case WebViewDownloadStatus.failed:
        final detail = result.description?.trim();
        setState(() {
          _downloadBanner = _WebViewDownloadBannerState(
            id: result.id,
            filename: filename,
            phase: _WebViewDownloadPhase.failed,
            errorMessage: (detail != null && detail.isNotEmpty)
                ? detail
                : '文件下载失败，请重试',
          );
        });
      case WebViewDownloadStatus.cancelled:
      case WebViewDownloadStatus.handedOff:
        if (_downloadBanner?.id == result.id) {
          setState(() {
            _downloadBanner = null;
          });
        }
    }
  }

  Future<void> _openDownloadedFile(String path) async {
    try {
      if (Platform.isMacOS) {
        await Process.run('open', <String>[path]);
        return;
      }
      if (Platform.isWindows) {
        await Process.run('cmd', <String>['/c', 'start', '', path]);
        return;
      }
      if (Platform.isLinux) {
        await Process.run('xdg-open', <String>[path]);
        return;
      }
      await launchUrl(Uri.file(path), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        showThudoToast(context, '无法打开文件，请在系统文件管理器中查看');
      }
    }
  }

  Future<void> _revealDownloadedFile(String path) async {
    try {
      if (Platform.isMacOS) {
        await Process.run('open', <String>['-R', path]);
        return;
      }
      if (Platform.isWindows) {
        await Process.run('explorer', <String>['/select,$path']);
        return;
      }
      if (Platform.isLinux) {
        await Process.run('xdg-open', <String>[File(path).parent.path]);
        return;
      }
      await launchUrl(
        Uri.file(File(path).parent.path),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      if (mounted) {
        showThudoToast(context, '无法定位文件位置');
      }
    }
  }

  Future<void> _saveAsDownloadedFile(String sourcePath, String filename) async {
    try {
      final location = await getSaveLocation(suggestedName: filename);
      final targetPath = location?.path.trim();
      if (targetPath == null || targetPath.isEmpty) return;
      await File(sourcePath).copy(targetPath);
      if (mounted) {
        showThudoToast(context, '已另存为：${targetPath.split(Platform.pathSeparator).last}');
      }
    } catch (_) {
      if (mounted) {
        showThudoToast(context, '另存为失败，请检查目标目录权限');
      }
    }
  }

  Future<void> _injectSessionCookies(
    CampusWebViewSession session,
    Uri targetUri,
  ) async {
    if (session.cookies.isEmpty) return;
    final sw = Stopwatch()..start();
    var timedOutCount = 0;

    final customInjector = widget.cookieInjector;
    WebViewCookieManager? cookieManager;
    if (customInjector == null) {
      try {
        cookieManager = WebViewCookieManager();
      } catch (_) {
        // Headless or unsupported platform: skip native cookie manager cleanly.
        _skippedCookies.addAll(session.cookies);
        return;
      }
    }

    for (var i = 0; i < session.cookies.length; i++) {
      final cookie = session.cookies[i];
      if (sw.elapsed >= widget.cookieInjectionTotalBudget) {
        timedOutCount += session.cookies.length - i;
        _skippedCookies.addAll(session.cookies.sublist(i));
        break;
      }
      if (cookie.name.trim().isEmpty) {
        _skippedCookies.add(cookie);
        continue;
      }
      final candidates =
          AuthenticatedWebViewPage.buildCompatibleCookiesForInjection(
            cookie,
            targetUri,
          );
      CampusWebViewCookie? injected;
      for (final candidate in candidates) {
        try {
          if (customInjector != null) {
            await customInjector(
              candidate,
              targetUri,
            ).timeout(widget.cookieInjectionTimeout);
          } else {
            final webViewCookie = WebViewCookie(
              name: candidate.name,
              value: candidate.value,
              domain: candidate.domain,
              path: candidate.path,
              expires: candidate.expiresAt,
              isSecure: candidate.secure,
              isHttpOnly: candidate.httpOnly,
            );
            webViewCookie.validate();
            await cookieManager!
                .setCookie(webViewCookie)
                .timeout(widget.cookieInjectionTimeout);
          }
          injected = candidate;
          break;
        } on TimeoutException {
          timedOutCount++;
          break;
        } catch (_) {
          // Try next platform-compatible candidate (e.g. stripped leading dot
          // or session-scoped fallback) before giving up.
        }
      }
      if (injected != null) {
        _injectedCookies.add(injected);
      } else {
        _skippedCookies.add(cookie);
      }
    }

    if (timedOutCount > 0) {
      _log.warn(
        'webview_cookies_injected_partial',
        fields: <String, Object?>{
          ..._safeUriLogFields(targetUri, prefix: 'target'),
          'injected': _injectedCookies.length,
          'skipped': _skippedCookies.length,
          'timedOut': timedOutCount,
          'durationMs': sw.elapsedMilliseconds,
        },
      );
    } else {
      _log.info(
        'webview_cookies_injected',
        fields: <String, Object?>{
          ..._safeUriLogFields(targetUri, prefix: 'target'),
          'injected': _injectedCookies.length,
          'skipped': _skippedCookies.length,
          'durationMs': sw.elapsedMilliseconds,
        },
      );
    }
  }

  Future<void> _syncNavigationAvailability() async {
    final controller = _controller;
    if (controller == null || !mounted) return;
    try {
      final results = await Future.wait<bool>([
        controller.canGoBack(),
        controller.canGoForward(),
      ]);
      if (!mounted) return;
      setState(() {
        _canGoBack = results[0];
        _canGoForward = results[1];
      });
    } catch (_) {
      // Ignore transient platform channel errors during navigation/disposal.
    }
  }

  bool _handlePageKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return true;
    }

    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    final isAlt =
        pressed.contains(LogicalKeyboardKey.altLeft) ||
        pressed.contains(LogicalKeyboardKey.altRight);
    final isPrimary =
        pressed.contains(LogicalKeyboardKey.controlLeft) ||
        pressed.contains(LogicalKeyboardKey.controlRight) ||
        pressed.contains(LogicalKeyboardKey.metaLeft) ||
        pressed.contains(LogicalKeyboardKey.metaRight);

    if (key == LogicalKeyboardKey.browserBack ||
        (isAlt && key == LogicalKeyboardKey.arrowLeft)) {
      if (_canGoBack && _actions != null) {
        unawaited(_actions!.goBack());
      } else {
        Navigator.of(context).maybePop();
      }
      return true;
    }

    if (key == LogicalKeyboardKey.browserForward ||
        (isAlt && key == LogicalKeyboardKey.arrowRight)) {
      if (_canGoForward && _actions != null) {
        unawaited(_actions!.goForward());
        return true;
      }
      return false;
    }

    if (key == LogicalKeyboardKey.f5 ||
        (isPrimary && key == LogicalKeyboardKey.keyR)) {
      _handleReload();
      return true;
    }

    return false;
  }

  void _handleGoBack() {
    if (!_canGoBack || _actions == null) return;
    unawaited(_actions!.goBack());
  }

  void _handleGoForward() {
    if (!_canGoForward || _actions == null) return;
    unawaited(_actions!.goForward());
  }

  void _handleReload() {
    if (_loadError != null ||
        !(_session?.authenticated ?? false) ||
        AuthenticatedWebViewPage.shouldReauthenticateOnReload(_resolvedUri)) {
      _autoReauthAttempts = 0;
      final controller = _controller;
      if (controller != null && widget.webViewBuilder == null) {
        unawaited(_reprepareAndReloadTarget(controller));
      } else {
        unawaited(_initializeSessionAndWebView());
      }
      return;
    }
    if (_actions != null) {
      unawaited(_actions!.reload());
      return;
    }
    unawaited(_initializeSessionAndWebView());
  }

  void _updateNavigationState({
    bool? canGoBack,
    bool? canGoForward,
    double? progress,
    String? currentUrl,
  }) {
    if (!mounted) return;
    setState(() {
      if (canGoBack != null) _canGoBack = canGoBack;
      if (canGoForward != null) _canGoForward = canGoForward;
      if (progress != null) _progress = progress.clamp(0.0, 1.0);
      if (currentUrl != null && currentUrl.isNotEmpty) _currentUrl = currentUrl;
    });
  }

  Future<void> _handleCopyUrl() async {
    final url = _currentUrl.trim().isNotEmpty
        ? _currentUrl.trim()
        : widget.url.trim();
    if (url.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    showThudoToast(context, '已复制页面链接');
  }

  Uri? get _resolvedUri => Uri.tryParse(_currentUrl) ?? Uri.tryParse(widget.url);

  static bool _isIdentityTwoFactorUrl(Uri? uri) {
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    if (host == 'id.tsinghua.edu.cn') {
      return path.contains('/doubleauth/') ||
          path.contains('/twofactor') ||
          path.contains('/secondauth') ||
          path.contains('/2fa');
    }
    if (host == 'webvpn.tsinghua.edu.cn') {
      return path.contains('/doubleauth/') ||
          path.contains('/twofactor') ||
          path.contains('/secondauth');
    }
    return false;
  }

  static bool _isCampusLoginUrl(Uri? uri) {
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    if (host == 'id.tsinghua.edu.cn') {
      return path.contains('/auth/') ||
          path.contains('/login') ||
          path.contains('/doubleauth/') ||
          path.contains('/checksingle');
    }
    if (host == 'webvpn.tsinghua.edu.cn') {
      return path == '/login' ||
          path.startsWith('/login/') ||
          path.contains('/do/off/ui/auth/') ||
          path.contains('/doubleauth/') ||
          path.contains('/checksingle');
    }
    return false;
  }

  String _formatDomainSubtitle({
    required bool isOnTwoFactorPage,
    required bool isOnLoginPage,
    required bool isAuthenticated,
  }) {
    final uri = _resolvedUri;
    final host = (uri != null && uri.host.isNotEmpty) ? uri.host : widget.url;
    if (isOnTwoFactorPage) {
      return '$host · 需要完成二次验证';
    }
    if (isOnLoginPage) {
      return '$host · 需要页内登录';
    }
    if (widget.subtitle != null && widget.subtitle!.trim().isNotEmpty) {
      return widget.subtitle!.trim();
    }
    final suffix = isAuthenticated ? '免登录安全页' : '校园网页';
    return '$host · $suffix';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ext = theme.extension<ThudoThemeExtension>();
    final isDark = theme.brightness == Brightness.dark;
    final brandColor = isDark ? scheme.primary : ThudoPalette.brand;
    final successColor = ext?.success ?? ThudoPalette.success;
    final warningColor = ext?.warning ?? ThudoPalette.warning;
    final mutedColor = hasForuiTheme(context)
        ? FTheme.of(context).colors.mutedForeground
        : scheme.onSurfaceVariant;
    final uri = _resolvedUri;
    final isHttps = (uri?.scheme.toLowerCase() ?? 'https') == 'https';
    final isOnTwoFactorPage = _isIdentityTwoFactorUrl(uri);
    final isOnLoginPage = _isCampusLoginUrl(uri);
    final isAuthenticated =
        (_session?.authenticated ?? false) &&
        !isOnLoginPage &&
        !isOnTwoFactorPage;
    final sessionNote = _session?.note?.trim();
    final showSessionNote =
        !_isPreparingSession &&
        _loadError == null &&
        sessionNote != null &&
        sessionNote.isNotEmpty;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          _notifyClosedOnce();
        }
      },
      child: ThudoPageScaffold(
        backButtonKey: const Key('webview_close_button'),
        onBack: () => Navigator.of(context).maybePop(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: hasForuiTheme(context)
                    ? FTheme.of(context).colors.foreground
                    : scheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: isHttps ? 'HTTPS 安全连接' : '非加密连接',
                  child: Icon(
                    isHttps ? Icons.lock_rounded : Icons.lock_open_rounded,
                    key: const Key('webview_security_lock_icon'),
                    size: 12,
                    color: !isHttps
                        ? warningColor
                        : isAuthenticated
                        ? successColor
                        : mutedColor,
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    _formatDomainSubtitle(
                      isOnTwoFactorPage: isOnTwoFactorPage,
                      isOnLoginPage: isOnLoginPage,
                      isAuthenticated: isAuthenticated,
                    ),
                    key: const Key('webview_domain_subtitle'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: mutedColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          _SessionStatusBadge(
            isPreparing: _isPreparingSession,
            authenticated: isAuthenticated,
            requiresTwoFactor: isOnTwoFactorPage,
            brandColor: brandColor,
            successColor: successColor,
            warningColor: warningColor,
          ),
          ThudoIconButton(
            key: const Key('webview_copy_url_button'),
            tooltip: '复制链接',
            icon: const Icon(Icons.link_rounded, size: 20),
            onPressed: _handleCopyUrl,
          ),
          ThudoIconButton(
            key: const Key('webview_back_button'),
            tooltip: '网页后退',
            icon: const Icon(Icons.chevron_left),
            onPressed: _canGoBack ? _handleGoBack : null,
          ),
          ThudoIconButton(
            key: const Key('webview_forward_button'),
            tooltip: '网页前进',
            icon: const Icon(Icons.chevron_right),
            onPressed: _canGoForward ? _handleGoForward : null,
          ),
          ThudoIconButton(
            key: const Key('webview_refresh_button'),
            tooltip: '刷新页面',
            icon: const Icon(Icons.refresh),
            onPressed: _isPreparingSession ? null : _handleReload,
          ),
        ],
        child: Column(
          children: [
            _WebViewProgressBar(
              isPreparing: _isPreparingSession,
              progress: _progress,
              color: brandColor,
            ),
            ThudoAnimatedReveal(
              visible: showSessionNote,
              child: showSessionNote
                  ? Container(
                      key: const Key('webview_session_note_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: (isAuthenticated ? brandColor : warningColor)
                            .withValues(alpha: 0.09),
                        border: Border(
                          bottom: BorderSide(
                            color: (isAuthenticated ? brandColor : warningColor)
                                .withValues(alpha: 0.22),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isAuthenticated
                                ? Icons.info_outline_rounded
                                : Icons.shield_outlined,
                            size: 15,
                            color: isAuthenticated ? brandColor : warningColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              sessionNote,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isAuthenticated
                                    ? mutedColor
                                    : warningColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Expanded(child: _buildBody(context, brandColor)),
            if (_downloadBanner case final banner?)
              _WebViewDownloadBanner(
                state: banner,
                onOpen: banner.savedPath != null
                    ? () => _openDownloadedFile(banner.savedPath!)
                    : null,
                onReveal: banner.savedPath != null
                    ? () => _revealDownloadedFile(banner.savedPath!)
                    : null,
                onSaveAs: banner.savedPath != null
                    ? () => _saveAsDownloadedFile(
                        banner.savedPath!,
                        banner.filename,
                      )
                    : null,
                onDismiss: () {
                  if (!mounted) return;
                  setState(() => _downloadBanner = null);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, Color brandColor) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final Widget body;
    if (_isPreparingSession) {
      final host = _resolvedUri?.host ?? '';
      body = _WebViewPreparingSkeleton(
        key: const ValueKey<String>('webview-body-preparing'),
        host: host,
        brandColor: brandColor,
      );
    } else if (_loadError != null && widget.webViewBuilder == null) {
      body = Center(
        key: const ValueKey<String>('webview-body-error'),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: ThudoSurface(
              tone: ThudoSurfaceTone.raised,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_outlined,
                    size: 36,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '页面加载受阻',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _loadError!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ThudoButton(
                    variant: FButtonVariant.primary,
                    onPress: _handleReload,
                    prefix: const Icon(Icons.refresh, size: 18),
                    child: const Text('重试加载'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      final customBuilder = widget.webViewBuilder;
      if (customBuilder != null && _session != null && _targetUri != null) {
        body = KeyedSubtree(
          key: const ValueKey<String>('webview-body-content'),
          child: customBuilder(
            context,
            AuthenticatedWebViewBuildContext(
              session: _session!,
              targetUri: _targetUri!,
              currentUrl: _currentUrl,
              injectedCookies: List<CampusWebViewCookie>.unmodifiable(
                _injectedCookies,
              ),
              skippedCookies: List<CampusWebViewCookie>.unmodifiable(
                _skippedCookies,
              ),
              registerActions: (actions) {
                _actions = actions;
              },
              updateNavigationState: _updateNavigationState,
            ),
          ),
        );
      } else {
        final controller = _controller;
        body = controller == null
            ? const SizedBox.shrink(key: ValueKey<String>('webview-body-empty'))
            : WebViewWidget(
                key: const ValueKey<String>('webview-body-content'),
                controller: controller,
              );
      }
    }

    return ThudoAnimatedSwitcher(
      duration: ThudoMotion.normal,
      alignment: Alignment.topCenter,
      child: body,
    );
  }
}

class _WebViewProgressBar extends StatefulWidget {
  const _WebViewProgressBar({
    required this.isPreparing,
    required this.progress,
    required this.color,
  });

  final bool isPreparing;
  final double progress;
  final Color color;

  @override
  State<_WebViewProgressBar> createState() => _WebViewProgressBarState();
}

class _WebViewProgressBarState extends State<_WebViewProgressBar>
    with SingleTickerProviderStateMixin {
  static const Duration _progressDuration = Duration(milliseconds: 180);

  late final AnimationController _controller;
  Timer? _hideTimer;
  late bool _visible;
  late double _opacity;

  @override
  void initState() {
    super.initState();
    final initial = widget.isPreparing
        ? 0.0
        : widget.progress.clamp(0.0, 1.0);
    _controller = AnimationController(
      vsync: this,
      value: initial,
      lowerBound: 0.0,
      upperBound: 1.0,
    );
    _visible = widget.isPreparing || initial < 1.0;
    _opacity = _visible ? 1.0 : 0.0;
  }

  @override
  void didUpdateWidget(covariant _WebViewProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPreparing) {
      _hideTimer?.cancel();
      _controller.stop();
      if (!_visible || _opacity != 1.0) {
        setState(() {
          _visible = true;
          _opacity = 1.0;
        });
      }
      return;
    }

    final target = widget.progress.clamp(0.0, 1.0);
    final progressDuration = ThudoMotion.durationOf(context, _progressDuration);
    final fadeDuration = ThudoMotion.durationOf(context, ThudoMotion.fast);

    if (target < 1.0) {
      _hideTimer?.cancel();
      final clampedTarget = target.clamp(0.08, 1.0);
      if (!_visible || _opacity != 1.0) {
        setState(() {
          _visible = true;
          _opacity = 1.0;
        });
      }
      if (oldWidget.isPreparing ||
          clampedTarget < _controller.value ||
          progressDuration == Duration.zero) {
        _controller.value = clampedTarget;
      } else if (clampedTarget > _controller.value) {
        unawaited(
          _controller.animateTo(
            clampedTarget,
            duration: progressDuration,
            curve: ThudoMotion.standard,
          ),
        );
      }
      return;
    }

    // Reached 1.0: finish smoothly to the right edge, then fade out.
    if (!_visible) return;
    _hideTimer?.cancel();
    if (progressDuration == Duration.zero && fadeDuration == Duration.zero) {
      _controller.value = 1.0;
      setState(() {
        _opacity = 0.0;
        _visible = false;
      });
      return;
    }

    Future<void> finishAndFade() async {
      if (_controller.value < 1.0 && !oldWidget.isPreparing) {
        try {
          await _controller.animateTo(
            1.0,
            duration: progressDuration,
            curve: ThudoMotion.standard,
          );
        } on Object {
          return;
        }
      } else {
        _controller.value = 1.0;
      }
      if (!mounted || widget.isPreparing || widget.progress < 1.0) return;
      setState(() => _opacity = 0.0);
      _hideTimer = Timer(fadeDuration, () {
        if (!mounted || widget.isPreparing || widget.progress < 1.0) return;
        setState(() => _visible = false);
      });
    }

    unawaited(finishAndFade());
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) {
      return const ThudoDivider();
    }
    if (widget.isPreparing) {
      // Subtle top hairline during session preparation to avoid competing with
      // the page-content skeleton below.
      final animateLoop = ThudoMotion.shouldAnimateLoop(context);
      return LinearProgressIndicator(
        key: const Key('webview_loading_progress'),
        minHeight: 2.0,
        value: animateLoop ? null : 0.35,
        color: widget.color.withValues(alpha: 0.45),
        backgroundColor: widget.color.withValues(alpha: 0.08),
      );
    }
    final fadeDuration = ThudoMotion.durationOf(context, ThudoMotion.fast);
    return AnimatedOpacity(
      opacity: _opacity,
      duration: fadeDuration,
      curve: ThudoMotion.standard,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => LinearProgressIndicator(
          key: const Key('webview_loading_progress'),
          minHeight: 2.5,
          value: _controller.value,
          color: widget.color,
          backgroundColor: widget.color.withValues(alpha: 0.12),
        ),
      ),
    );
  }
}

class _WebViewPreparingSkeleton extends StatelessWidget {
  const _WebViewPreparingSkeleton({
    super.key,
    required this.host,
    required this.brandColor,
  });

  final String host;
  final Color brandColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoShimmerScope(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(ThudoSpacing.lg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              key: const Key('webview_preparing_card'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.symmetric(
                    horizontal: ThudoSpacing.md,
                    vertical: ThudoSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 16,
                        color: brandColor,
                      ),
                      const SizedBox(width: ThudoSpacing.xs),
                      Expanded(
                        child: Text(
                          host.isNotEmpty
                              ? '正在为 $host 同步校园登录态…'
                              : '正在同步校园登录态…',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: ThudoSpacing.lg),
                const ThudoSkeletonLine(widthFactor: 0.42, height: 22, radius: 6),
                const SizedBox(height: ThudoSpacing.sm),
                const Row(
                  children: [
                    ThudoSkeletonBox(width: 84, height: 22, radius: 999),
                    SizedBox(width: ThudoSpacing.xs),
                    ThudoSkeletonBox(width: 112, height: 22, radius: 999),
                    SizedBox(width: ThudoSpacing.xs),
                    ThudoSkeletonBox(width: 68, height: 22, radius: 999),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.lg),
                const ThudoSkeletonBox(
                  width: double.infinity,
                  height: 132,
                  radius: 12,
                ),
                const SizedBox(height: ThudoSpacing.lg),
                const ThudoSkeletonLine(widthFactor: 0.96, height: 13),
                const SizedBox(height: 10),
                const ThudoSkeletonLine(widthFactor: 0.90, height: 13),
                const SizedBox(height: 10),
                const ThudoSkeletonLine(widthFactor: 0.78, height: 13),
                const SizedBox(height: ThudoSpacing.lg),
                const ThudoListSkeleton(
                  itemCount: 3,
                  showLeadingAccent: false,
                  showTrailingPill: false,
                  dense: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SessionStatusBadge extends StatelessWidget {
  const _SessionStatusBadge({
    required this.isPreparing,
    required this.authenticated,
    required this.requiresTwoFactor,
    required this.brandColor,
    required this.successColor,
    required this.warningColor,
  });

  final bool isPreparing;
  final bool authenticated;
  final bool requiresTwoFactor;
  final Color brandColor;
  final Color successColor;
  final Color warningColor;

  @override
  Widget build(BuildContext context) {
    final String label;
    final IconData? icon;
    final Color foreground;
    final Color background;

    if (isPreparing) {
      label = '同步会话中';
      icon = null;
      foreground = brandColor;
      background = brandColor.withValues(alpha: 0.10);
    } else if (requiresTwoFactor) {
      label = '需要二次验证';
      icon = Icons.security_rounded;
      foreground = warningColor;
      background = warningColor.withValues(alpha: 0.12);
    } else if (authenticated) {
      label = '已同步校园登录态';
      icon = Icons.verified_user_outlined;
      foreground = successColor;
      background = successColor.withValues(alpha: 0.12);
    } else {
      label = '需要页内登录';
      icon = Icons.lock_open_outlined;
      foreground = warningColor;
      background = warningColor.withValues(alpha: 0.12);
    }

    return AnimatedContainer(
      key: const Key('webview_session_badge'),
      duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
      curve: ThudoMotion.standard,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: foreground.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isPreparing)
            const ThudoActivityIndicator(size: 12, label: '同步会话中')
          else
            Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

enum _WebViewDownloadPhase { downloading, completed, failed }

class _WebViewDownloadBannerState {
  const _WebViewDownloadBannerState({
    required this.id,
    required this.filename,
    required this.phase,
    this.savedPath,
    this.bytesReceived = 0,
    this.totalBytes,
    this.errorMessage,
  });

  final String id;
  final String filename;
  final _WebViewDownloadPhase phase;
  final String? savedPath;
  final int bytesReceived;
  final int? totalBytes;
  final String? errorMessage;
}

class _WebViewDownloadBanner extends StatelessWidget {
  const _WebViewDownloadBanner({
    required this.state,
    required this.onDismiss,
    this.onOpen,
    this.onReveal,
    this.onSaveAs,
  });

  final _WebViewDownloadBannerState state;
  final VoidCallback onDismiss;
  final VoidCallback? onOpen;
  final VoidCallback? onReveal;
  final VoidCallback? onSaveAs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ext = theme.extension<ThudoThemeExtension>();
    final successColor = ext?.success ?? ThudoPalette.success;
    final errorColor = scheme.error;
    final mutedColor = hasForuiTheme(context)
        ? FTheme.of(context).colors.mutedForeground
        : scheme.onSurfaceVariant;
    final surfaceBg = hasForuiTheme(context)
        ? FTheme.of(context).colors.background
        : scheme.surfaceContainerHigh;
    final borderColor = hasForuiTheme(context)
        ? FTheme.of(context).colors.border
        : scheme.outlineVariant;

    final int? total = state.totalBytes;
    final double? progressFraction =
        (total != null && total > 0 && state.bytesReceived >= 0)
        ? (state.bytesReceived / total).clamp(0.0, 1.0)
        : null;

    final String subtitle;
    switch (state.phase) {
      case _WebViewDownloadPhase.downloading:
        if (progressFraction != null) {
          final pct = (progressFraction * 100).round();
          subtitle =
              '正在下载 · $pct% (${formatDownloadBytes(state.bytesReceived)} / ${formatDownloadBytes(total!)})';
        } else if (state.bytesReceived > 0) {
          subtitle = '正在下载 · ${formatDownloadBytes(state.bytesReceived)}';
        } else {
          subtitle = '正在准备下载…';
        }
      case _WebViewDownloadPhase.completed:
        subtitle = '已保存到「下载」文件夹';
      case _WebViewDownloadPhase.failed:
        subtitle = state.errorMessage ?? '下载失败，请重试';
    }

    final IconData leadingIcon;
    final Color leadingColor;
    switch (state.phase) {
      case _WebViewDownloadPhase.downloading:
        leadingIcon = Icons.downloading_rounded;
        leadingColor = scheme.primary;
      case _WebViewDownloadPhase.completed:
        leadingIcon = Icons.check_circle_outline_rounded;
        leadingColor = successColor;
      case _WebViewDownloadPhase.failed:
        leadingIcon = Icons.error_outline_rounded;
        leadingColor = errorColor;
    }

    final isDesktop =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);

    return Container(
      key: const Key('webview_download_banner'),
      decoration: BoxDecoration(
        color: surfaceBg,
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.phase == _WebViewDownloadPhase.downloading)
            LinearProgressIndicator(
              minHeight: 2,
              value: progressFraction,
              color: scheme.primary,
              backgroundColor: scheme.primary.withValues(alpha: 0.12),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Icon(leadingIcon, size: 18, color: leadingColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        state.filename,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: state.phase == _WebViewDownloadPhase.failed
                              ? errorColor
                              : mutedColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.phase == _WebViewDownloadPhase.completed) ...[
                  if (onOpen != null)
                    TextButton.icon(
                      key: const Key('webview_download_open_button'),
                      onPressed: onOpen,
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      label: const Text('打开'),
                    ),
                  if (isDesktop && onReveal != null)
                    TextButton(
                      key: const Key('webview_download_reveal_button'),
                      onPressed: onReveal,
                      child: Text(
                        defaultTargetPlatform == TargetPlatform.macOS
                            ? '访达中显示'
                            : '打开位置',
                      ),
                    ),
                  if (isDesktop && onSaveAs != null)
                    TextButton(
                      key: const Key('webview_download_save_as_button'),
                      onPressed: onSaveAs,
                      child: const Text('另存为'),
                    ),
                ],
                ThudoIconButton(
                  key: const Key('webview_download_dismiss_button'),
                  tooltip: '关闭提示',
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: onDismiss,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
