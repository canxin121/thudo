import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:webview_all/webview_all.dart';

import '../design_system/thudo_colors.dart';
import '../design_system/thudo_motion.dart';
import '../design_system/thudo_spacing.dart';
import '../design_system/thudo_theme_extension.dart';
import '../navigation/app_input_navigation.dart';
import '../widgets/thudo_activity_indicator.dart';
import '../widgets/thudo_forui_primitives.dart';
import '../widgets/thudo_skeleton.dart';
import '../widgets/thudo_surface.dart';
import 'campus_webview_models.dart';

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
  });

  final String title;
  final String url;
  final String? subtitle;
  final VoidCallback? onClosed;
  final CampusWebViewSessionLoader? sessionLoader;
  final AuthenticatedWebViewBuilder? webViewBuilder;
  final CampusWebViewCookieInjector? cookieInjector;

  @override
  State<AuthenticatedWebViewPage> createState() =>
      _AuthenticatedWebViewPageState();
}

class _AuthenticatedWebViewPageState extends State<AuthenticatedWebViewPage> {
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

  Future<void> _initializeSessionAndWebView() async {
    if (mounted) {
      setState(() {
        _isPreparingSession = true;
        _loadError = null;
        _progress = 0.0;
        _injectedCookies.clear();
        _skippedCookies.clear();
      });
    }

    final session = await AppWebViewBridge.instance.prepareSession(
      widget.url,
      overrideLoader: widget.sessionLoader,
    );
    if (!mounted) return;

    final targetUri = Uri.tryParse(session.targetUrl) ?? Uri.tryParse(widget.url);
    if (targetUri == null || !targetUri.hasScheme) {
      setState(() {
        _session = session;
        _isPreparingSession = false;
        _progress = 1.0;
        _loadError = '无效的网页地址：${session.targetUrl}';
      });
      return;
    }

    await _injectSessionCookies(session, targetUri);
    if (!mounted) return;

    if (widget.webViewBuilder != null) {
      setState(() {
        _session = session;
        _targetUri = targetUri;
        _currentUrl = targetUri.toString();
        _isPreparingSession = false;
        _progress = 1.0;
      });
      return;
    }

    try {
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (!mounted) return;
            setState(() {
              _progress = (progress.clamp(0, 100)) / 100.0;
            });
          },
          onPageStarted: (String url) {
            if (!mounted) return;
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
            if (error.isForMainFrame ?? true) {
              setState(() {
                _loadError = error.description;
                _progress = 1.0;
              });
            }
          },
        ),
      );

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
        _currentUrl = targetUri.toString();
        _isPreparingSession = false;
        _progress = 0.15;
      });

      await controller.loadRequest(targetUri);
      await _syncNavigationAvailability();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _session = session;
        _targetUri = targetUri;
        _isPreparingSession = false;
        _progress = 1.0;
        _loadError = '无法初始化内嵌浏览器：$error';
      });
    }
  }

  Future<void> _injectSessionCookies(
    CampusWebViewSession session,
    Uri targetUri,
  ) async {
    if (session.cookies.isEmpty) return;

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

    for (final cookie in session.cookies) {
      try {
        if (cookie.name.trim().isEmpty) {
          throw ArgumentError.value(cookie.name, 'name', 'Cookie name is empty');
        }
        final resolvedDomain = cookie.domain.trim().isEmpty
            ? targetUri.host
            : cookie.domain.trim();
        final rawPath = cookie.path.trim();
        final resolvedPath = rawPath.isEmpty
            ? '/'
            : (rawPath.startsWith('/') ? rawPath : '/$rawPath');
        final normalized = cookie.copyWith(
          domain: resolvedDomain,
          path: resolvedPath,
        );

        if (customInjector != null) {
          await customInjector(normalized, targetUri);
        } else {
          final webViewCookie = WebViewCookie(
            name: normalized.name,
            value: normalized.value,
            domain: normalized.domain,
            path: normalized.path,
            expires: normalized.expiresAt,
            isSecure: normalized.secure,
            isHttpOnly: normalized.httpOnly,
          );
          webViewCookie.validate();
          await cookieManager!.setCookie(webViewCookie);
        }
        _injectedCookies.add(normalized);
      } catch (_) {
        _skippedCookies.add(cookie);
      }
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
    if (_loadError != null || !(_session?.authenticated ?? false)) {
      unawaited(_initializeSessionAndWebView());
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
    if (host != 'id.tsinghua.edu.cn') return false;
    final path = uri.path.toLowerCase();
    return path.contains('/doubleauth/') ||
        path.contains('/twofactor') ||
        path.contains('/secondauth') ||
        path.contains('/2fa');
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
      return path == '/login' || path.startsWith('/login/');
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
        showBackButton: false,
        leading: ThudoIconButton(
          key: const Key('webview_close_button'),
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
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
