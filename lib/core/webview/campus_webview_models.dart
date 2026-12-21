import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/thukit_failure.dart';
import '../logging/app_logger.dart';
import 'authenticated_webview_page.dart';

const AppLogger _webviewBridgeLog = AppLogger('webview');

Map<String, Object?> _safeUriFields(String rawUrl, {String prefix = ''}) {
  final uri = Uri.tryParse(rawUrl.trim());
  final hostKey = prefix.isEmpty ? 'host' : '${prefix}Host';
  final pathKey = prefix.isEmpty ? 'path' : '${prefix}Path';
  return <String, Object?>{
    hostKey: uri?.host ?? '',
    pathKey: uri?.path ?? '',
  };
}

/// Represents a single HTTP cookie prepared for handoff into an authenticated
/// campus WebView session.
@immutable
class CampusWebViewCookie {
  const CampusWebViewCookie({
    required this.name,
    required this.value,
    required this.domain,
    this.path = '/',
    this.secure = false,
    this.httpOnly = false,
    this.expiresEpochMs,
  });

  final String name;
  final String value;
  final String domain;
  final String path;
  final bool secure;
  final bool httpOnly;
  final int? expiresEpochMs;

  DateTime? get expiresAt => expiresEpochMs == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(expiresEpochMs!, isUtc: true);

  CampusWebViewCookie copyWith({
    String? name,
    String? value,
    String? domain,
    String? path,
    bool? secure,
    bool? httpOnly,
    int? expiresEpochMs,
  }) {
    return CampusWebViewCookie(
      name: name ?? this.name,
      value: value ?? this.value,
      domain: domain ?? this.domain,
      path: path ?? this.path,
      secure: secure ?? this.secure,
      httpOnly: httpOnly ?? this.httpOnly,
      expiresEpochMs: expiresEpochMs ?? this.expiresEpochMs,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is CampusWebViewCookie &&
            runtimeType == other.runtimeType &&
            name == other.name &&
            value == other.value &&
            domain == other.domain &&
            path == other.path &&
            secure == other.secure &&
            httpOnly == other.httpOnly &&
            expiresEpochMs == other.expiresEpochMs;
  }

  @override
  int get hashCode =>
      Object.hash(name, value, domain, path, secure, httpOnly, expiresEpochMs);

  @override
  String toString() =>
      'CampusWebViewCookie(name: $name, domain: $domain, path: $path, '
      'secure: $secure, httpOnly: $httpOnly, expiresEpochMs: $expiresEpochMs)';
}

/// Prepared WebView session payload containing the final target URL and cookies
/// synchronized from the native campus auth layer.
@immutable
class CampusWebViewSession {
  const CampusWebViewSession({
    required this.targetUrl,
    this.cookies = const <CampusWebViewCookie>[],
    this.authenticated = false,
    this.note,
  });

  const CampusWebViewSession.unauthenticated(
    this.targetUrl, {
    this.note,
  }) : cookies = const <CampusWebViewCookie>[],
       authenticated = false;

  final String targetUrl;
  final List<CampusWebViewCookie> cookies;
  final bool authenticated;
  final String? note;

  CampusWebViewSession copyWith({
    String? targetUrl,
    List<CampusWebViewCookie>? cookies,
    bool? authenticated,
    String? note,
  }) {
    return CampusWebViewSession(
      targetUrl: targetUrl ?? this.targetUrl,
      cookies: cookies ?? this.cookies,
      authenticated: authenticated ?? this.authenticated,
      note: note ?? this.note,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is CampusWebViewSession &&
            runtimeType == other.runtimeType &&
            targetUrl == other.targetUrl &&
            listEquals(cookies, other.cookies) &&
            authenticated == other.authenticated &&
            note == other.note;
  }

  @override
  int get hashCode =>
      Object.hash(targetUrl, Object.hashAll(cookies), authenticated, note);

  @override
  String toString() =>
      'CampusWebViewSession(targetUrl: $targetUrl, cookies: ${cookies.length}, '
      'authenticated: $authenticated, note: $note)';
}

/// Async loader that prepares an authenticated [CampusWebViewSession] for a
/// requested campus URL (wired to Rust/FRB in Wave 2).
typedef CampusWebViewSessionLoader =
    Future<CampusWebViewSession> Function(String targetUrl);

/// Cookie injection callback used before loading the target URL.
typedef CampusWebViewCookieInjector =
    Future<void> Function(CampusWebViewCookie cookie, Uri targetUri);

/// Singleton registry bridging UI callers and the active campus session loader.
class CampusWebViewService {
  CampusWebViewService._();

  static final CampusWebViewService instance = CampusWebViewService._();

  CampusWebViewSessionLoader? _sessionLoader;
  AuthenticatedWebViewBuilder? _debugWebViewBuilder;
  CampusWebViewCookieInjector? _debugCookieInjector;

  CampusWebViewSessionLoader? get sessionLoader => _sessionLoader;

  bool get hasSessionLoader => _sessionLoader != null;

  @visibleForTesting
  AuthenticatedWebViewBuilder? get debugWebViewBuilder => _debugWebViewBuilder;

  @visibleForTesting
  CampusWebViewCookieInjector? get debugCookieInjector => _debugCookieInjector;

  /// Registers the active [CampusWebViewSessionLoader] (e.g. from `app.dart`).
  void registerSessionLoader(CampusWebViewSessionLoader loader) {
    _sessionLoader = loader;
  }

  /// Clears the currently registered session loader.
  void clearSessionLoader() {
    _sessionLoader = null;
  }

  /// Overrides the WebView widget builder and/or cookie injector in tests.
  @visibleForTesting
  void configureTestingOverrides({
    AuthenticatedWebViewBuilder? webViewBuilder,
    CampusWebViewCookieInjector? cookieInjector,
  }) {
    _debugWebViewBuilder = webViewBuilder;
    _debugCookieInjector = cookieInjector;
  }

  /// Resets all registered handlers and testing overrides.
  @visibleForTesting
  void reset() {
    _sessionLoader = null;
    _debugWebViewBuilder = null;
    _debugCookieInjector = null;
  }

  static bool _isYuketangUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    if (host.startsWith('.') || host.endsWith('.') || host.contains('..')) {
      return false;
    }
    return scheme == 'https' &&
        (host == 'yuketang.cn' || host.endsWith('.yuketang.cn'));
  }

  static bool _isTsinghuaCampusUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    if (host.startsWith('.') || host.endsWith('.') || host.contains('..')) {
      return false;
    }
    if (scheme == 'https' &&
        (host == 'tsinghua.edu.cn' || host.endsWith('.tsinghua.edu.cn'))) {
      return true;
    }
    if (scheme == 'http') {
      if (host == 'dagdzkf.tsinghua.edu.cn' ||
          host == 'myhome.tsinghua.edu.cn') {
        return true;
      }
      return host == '166.111.5.254' &&
          uri.port == 8080 &&
          uri.path.startsWith('/pdfReport/');
    }
    return false;
  }

  /// Prepares a [CampusWebViewSession] for [targetUrl], gracefully falling back
  /// to an unauthenticated session if no loader is registered or preparation fails.
  ///
  /// External non-`tsinghua.edu.cn` URLs (e.g. Rain Classroom, journal
  /// publishers, or external event registration pages) bypass campus cookie
  /// handoff cleanly so campus cookies are never leaked and the page still opens.
  Future<CampusWebViewSession> prepareSession(
    String targetUrl, {
    CampusWebViewSessionLoader? overrideLoader,
  }) async {
    final parsed = Uri.tryParse(targetUrl.trim());
    if (parsed != null &&
        (parsed.scheme == 'https' || parsed.scheme == 'http') &&
        !_isTsinghuaCampusUrl(targetUrl) &&
        !_isYuketangUrl(targetUrl)) {
      return CampusWebViewSession.unauthenticated(
        targetUrl,
        note: '外部站点 · 未注入清华校园登录态',
      );
    }
    final loader = overrideLoader ?? _sessionLoader;
    if (loader == null) {
      return CampusWebViewSession.unauthenticated(
        targetUrl,
        note: '当前未连接校园登录态同步服务，可在页面内直接登录。',
      );
    }
    try {
      return await loader(targetUrl);
    } catch (error) {
      return CampusWebViewSession.unauthenticated(
        targetUrl,
        note: '校园登录态同步失败：${thuKitErrorMessage(error)}',
      );
    }
  }

  /// Pushes [AuthenticatedWebViewPage] as a full-page route so native desktop
  /// WebViews (Linux WebKitGTK, Windows WebView2, macOS WKWebView) render with
  /// zero dialog clipping or IME focus issues.
  Future<void> openAuthenticatedWebView(
    BuildContext context, {
    required String title,
    required String url,
    String? subtitle,
    VoidCallback? onClosed,
    CampusWebViewSessionLoader? sessionLoader,
    AuthenticatedWebViewBuilder? webViewBuilder,
    CampusWebViewCookieInjector? cookieInjector,
  }) {
    _webviewBridgeLog.info(
      'webview_open',
      fields: <String, Object?>{
        ..._safeUriFields(url),
        'hasLoader': (sessionLoader ?? _sessionLoader) != null,
        'hasCustomBuilder': (webViewBuilder ?? _debugWebViewBuilder) != null,
      },
    );
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AuthenticatedWebViewPage(
          title: title,
          url: url,
          subtitle: subtitle,
          onClosed: onClosed,
          sessionLoader: sessionLoader,
          webViewBuilder: webViewBuilder ?? _debugWebViewBuilder,
          cookieInjector: cookieInjector ?? _debugCookieInjector,
        ),
      ),
    );
  }
}

/// Alias matching the app-wide bridge naming convention (`AppWebViewBridge.instance`).
typedef AppWebViewBridge = CampusWebViewService;

/// Top-level convenience helper that delegates to [AppWebViewBridge.instance].
Future<void> openAuthenticatedWebView(
  BuildContext context, {
  required String title,
  required String url,
  String? subtitle,
  VoidCallback? onClosed,
  CampusWebViewSessionLoader? sessionLoader,
  AuthenticatedWebViewBuilder? webViewBuilder,
  CampusWebViewCookieInjector? cookieInjector,
}) {
  return AppWebViewBridge.instance.openAuthenticatedWebView(
    context,
    title: title,
    url: url,
    subtitle: subtitle,
    onClosed: onClosed,
    sessionLoader: sessionLoader,
    webViewBuilder: webViewBuilder,
    cookieInjector: cookieInjector,
  );
}
