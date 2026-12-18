import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_udid/flutter_udid.dart';

import '../core/logging/app_logger.dart';

/// Resolves a persistent cross-reinstall device identity seed via
/// `flutter_udid` without ever logging the raw identifier.
class StableDeviceIdentity {
  const StableDeviceIdentity._();

  static const AppLogger _log = AppLogger('device_identity');

  static Future<String?> resolve({Future<String> Function()? reader}) async {
    final readUdid = reader ?? _readPlatformUdid;
    try {
      final raw = await readUdid();
      final normalized = raw.trim();
      if (normalized.isEmpty || normalized.toLowerCase() == 'unknown') {
        return null;
      }
      return normalized;
    } on MissingPluginException {
      _log.debug('Stable device identity plugin unavailable; falling back.');
      return null;
    } on PlatformException catch (error) {
      _log.debug(
        'Stable device identity lookup failed with platform error.',
        fields: {'code': error.code},
      );
      return null;
    } on Object catch (error) {
      _log.debug(
        'Stable device identity lookup failed unexpectedly.',
        fields: {'errorType': error.runtimeType.toString()},
      );
      return null;
    }
  }

  static Future<String> _readPlatformUdid() => FlutterUdid.consistentUdid;
}

final deviceIdentitySeedResolverProvider = Provider<Future<String?> Function()>(
  (ref) => StableDeviceIdentity.resolve,
);
