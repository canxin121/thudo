/// Defense-in-depth log redactor ensuring credentials, cookies, tokens,
/// tickets, CSRF values, URL query strings, and oversized payloads never reach
/// the ring buffer, console, disk log, or exported files.
class AppLogRedactor {
  const AppLogRedactor._();

  static const String redacted = '[REDACTED]';
  static const int defaultMaxMessageLength = 2000;
  static const int defaultMaxFieldValueLength = 400;
  static const int defaultMaxStackTraceLength = 4000;

  /// Sensitive field-key substrings (matched case-insensitively).
  static const List<String> _sensitiveKeyFragments = <String>[
    'cookie',
    'set-cookie',
    'set_cookie',
    'authorization',
    'bearer',
    'password',
    'passwd',
    'pwd',
    'secret',
    'ticket',
    'csrf',
    'xsrf',
    'token',
    'jsessionid',
    'session_id',
    'sessionid',
    'credential',
    'api_key',
    'apikey',
    'private_key',
  ];

  // HTTP header lines: Cookie: ..., Set-Cookie: ..., Authorization: ...
  static final RegExp _httpHeaderPattern = RegExp(
    r'(?<=^|[\r\n,;])\s*(set-cookie|cookie|authorization)\s*:\s*[^\r\n]+',
    caseSensitive: false,
  );

  // Standalone Bearer <token>
  static final RegExp _bearerPattern = RegExp(
    r'\b(Bearer)\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );

  // JWT tokens (header.payload.signature)
  static final RegExp _jwtPattern = RegExp(
    r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b',
  );

  // URL query strings: keep scheme://host/path, redact ?...
  static final RegExp _urlQueryPattern = RegExp(
    r'(https?://[^\s\x22\x27<>?#]+)\?([^\s\x22\x27<>#]+)',
    caseSensitive: false,
  );

  // JSON-style sensitive pairs: "password": "secret" or "token":"abc"
  static final RegExp _jsonSensitivePattern = RegExp(
    r'(["\x27]?(?:set[-_]?cookie|cookie|authorization|bearer|password|passwd|secret|ticket|csrf|xsrf|token|jsessionid|session[_]?id|credential|api[_]?key|private[_]?key)[A-Za-z0-9_-]*["\x27]?\s*:\s*)(?:"[^"]*"|\x27[^\x27]*\x27|[^\s,}\]]+)',
    caseSensitive: false,
  );

  // Key=value pairs: password=..., JSESSIONID=..., ticket=..., csrf=...
  static final RegExp _kvSensitivePattern = RegExp(
    r'(\b(?:set[-_]?cookie|cookie|authorization|bearer|password|passwd|secret|ticket|csrf|xsrf|token|jsessionid|session[_]?id|credential|api[_]?key|private[_]?key)[A-Za-z0-9_-]*\s*=\s*)(?:"[^"]*"|\x27[^\x27]*\x27|[^\s;,&,}\]]+)',
    caseSensitive: false,
  );

  /// Returns true if [key] looks like a sensitive credential/session key.
  static bool isSensitiveKey(String key) {
    final lower = key.trim().toLowerCase();
    if (lower.isEmpty) return false;
    for (final fragment in _sensitiveKeyFragments) {
      if (lower.contains(fragment)) {
        return true;
      }
    }
    return false;
  }

  /// Redacts sensitive values from arbitrary free-form text and enforces
  /// [maxLength].
  static String redactText(
    String input, {
    int maxLength = defaultMaxMessageLength,
  }) {
    if (input.isEmpty) return input;
    var out = input;

    // 1. Scrub URL query strings first so query tokens don't survive.
    out = out.replaceAllMapped(
      _urlQueryPattern,
      (match) => '${match.group(1)}?$redacted',
    );

    // 2. Scrub HTTP headers (Cookie, Set-Cookie, Authorization).
    out = out.replaceAllMapped(
      _httpHeaderPattern,
      (match) => '${match.group(1)}: $redacted',
    );

    // 3. Scrub Bearer tokens.
    out = out.replaceAllMapped(
      _bearerPattern,
      (match) => '${match.group(1)} $redacted',
    );

    // 4. Scrub raw JWTs.
    out = out.replaceAll(_jwtPattern, redacted);

    // 5. Scrub key=value sensitive pairs.
    out = out.replaceAllMapped(
      _kvSensitivePattern,
      (match) => '${match.group(1)}$redacted',
    );

    // 6. Scrub JSON-style key: value sensitive pairs.
    out = out.replaceAllMapped(
      _jsonSensitivePattern,
      (match) => '${match.group(1)}$redacted',
    );

    return truncate(out, maxLength);
  }

  /// Deeply redacts a structured field map.
  static Map<String, Object?> redactFields(Map<String, Object?>? fields) {
    if (fields == null || fields.isEmpty) {
      return const <String, Object?>{};
    }
    final result = <String, Object?>{};
    for (final entry in fields.entries) {
      final key = entry.key.trim();
      if (key.isEmpty) continue;
      if (isSensitiveKey(key)) {
        result[key] = redacted;
      } else {
        result[key] = _redactValue(entry.value);
      }
    }
    return Map<String, Object?>.unmodifiable(result);
  }

  /// Redacts and truncates a stack trace string.
  static String? redactStackTrace(String? stackTrace) {
    if (stackTrace == null) return null;
    final trimmed = stackTrace.trim();
    if (trimmed.isEmpty) return null;
    return redactText(trimmed, maxLength: defaultMaxStackTraceLength);
  }

  /// Truncates [value] to at most [maxLength] characters, preserving a short
  /// truncation indicator.
  static String truncate(String value, int maxLength) {
    if (maxLength <= 0 || value.length <= maxLength) {
      return value;
    }
    final omitted = value.length - maxLength;
    return '${value.substring(0, maxLength)}...[truncated $omitted chars]';
  }

  static Object? _redactValue(Object? value) {
    if (value == null || value is num || value is bool) {
      return value;
    }
    if (value is String) {
      return redactText(value, maxLength: defaultMaxFieldValueLength);
    }
    if (value is Map) {
      final nested = <String, Object?>{};
      for (final entry in value.entries) {
        final key = entry.key.toString();
        nested[key] = isSensitiveKey(key) ? redacted : _redactValue(entry.value);
      }
      return Map<String, Object?>.unmodifiable(nested);
    }
    if (value is Iterable) {
      final items = <Object?>[];
      var count = 0;
      for (final item in value) {
        if (count >= 20) {
          items.add('...[truncated items]');
          break;
        }
        items.add(_redactValue(item));
        count++;
      }
      return List<Object?>.unmodifiable(items);
    }
    return redactText(value.toString(), maxLength: defaultMaxFieldValueLength);
  }
}
