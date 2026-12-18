import 'package:thukit/thukit.dart' as sdk;
import 'package:webview_all/webview_all.dart' show WebViewCookieManager;

import '../core/webview/campus_webview_models.dart';
import 'thukit_failure.dart';

/// Best-effort cleanup of native WebView cookies on logout or account switch.
///
/// Safe in headless tests or unsupported platforms where no native WebView
/// platform implementation is registered.
Future<void> clearNativeWebViewCookies() async {
  try {
    final cookieManager = WebViewCookieManager();
    await cookieManager.clearCookies();
  } on Object {
    // Headless tests or desktop platforms without a native WebView cookie
    // store must not fail logout or account switch.
  }
}

/// Converts a [sdk.ThuKitClient.webview.prepareSession] JSON payload into a
/// [CampusWebViewSession] for [AppWebViewBridge].
Future<CampusWebViewSession> prepareWebviewSessionWithClient(
  sdk.ThuKitClient client, {
  required String targetUrl,
}) async {
  try {
    final json = await ThuKitFailure.guard(
      () => client.webview.prepareSession(targetUrl: targetUrl),
    );
    final rawCookiesField = json['cookies'];
    final rawCookies = rawCookiesField is List<dynamic>
        ? rawCookiesField
        : const <dynamic>[];
    final cookies = <CampusWebViewCookie>[];
    for (final item in rawCookies) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final expiresRaw = map['expiresEpochMs'] ?? map['expires_epoch_ms'];
      final expiresEpochMs = expiresRaw is num ? expiresRaw.toInt() : null;
      final rawPath = (map['path'] ?? '').toString().trim();
      cookies.add(
        CampusWebViewCookie(
          name: (map['name'] ?? '').toString(),
          value: (map['value'] ?? '').toString(),
          domain: (map['domain'] ?? '').toString(),
          path: rawPath.isEmpty ? '/' : rawPath,
          secure: map['secure'] == true,
          httpOnly: (map['httpOnly'] ?? map['http_only']) == true,
          expiresEpochMs: expiresEpochMs,
        ),
      );
    }
    final rawTarget =
        (json['targetUrl'] ?? json['target_url'])?.toString().trim() ?? '';
    final resolvedTargetUrl = rawTarget.isNotEmpty ? rawTarget : targetUrl;
    return CampusWebViewSession(
      targetUrl: resolvedTargetUrl,
      authenticated: json['authenticated'] == true,
      note: json['note']?.toString(),
      cookies: List<CampusWebViewCookie>.unmodifiable(cookies),
    );
  } on Object catch (error) {
    return CampusWebViewSession.unauthenticated(
      targetUrl,
      note: thuKitErrorMessage(error),
    );
  }
}
