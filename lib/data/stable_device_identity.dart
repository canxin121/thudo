import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_udid/flutter_udid.dart';

import '../core/logging/app_logger.dart';

/// Resolves a persistent cross-reinstall device identity seed without ever
/// logging the raw identifier.
///
/// On macOS, reads the immutable hardware `IOPlatformUUID` directly via IOKit
/// (`thudo/macos_device_identity`) and hashes it with the exact same SHA-256
/// derivation as `FlutterUdid.consistentUdid`. This keeps existing macOS
/// trusted-device fingerprints byte-for-byte identical while completely
/// avoiding `flutter_udid`'s legacy Login Keychain access (which triggers a
/// Keychain password prompt on every ad-hoc reinstall).
///
/// All other platforms (iOS, Android, Windows, Linux) continue using
/// `flutter_udid` unchanged.
class StableDeviceIdentity {
  const StableDeviceIdentity._();

  static const AppLogger _log = AppLogger('device_identity');

  @visibleForTesting
  static const String macOsChannelName = 'thudo/macos_device_identity';

  static const MethodChannel _macOsChannel = MethodChannel(macOsChannelName);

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

  static Future<String> _readPlatformUdid() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      return _readMacOsConsistentHardwareUuid();
    }
    return FlutterUdid.consistentUdid;
  }

  static Future<String> _readMacOsConsistentHardwareUuid() async {
    final raw = await _macOsChannel.invokeMethod<String>('getHardwareUuid');
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'unknown') {
      return '';
    }
    return sha256.convert(utf8.encode(trimmed)).toString();
  }
}

final deviceIdentitySeedResolverProvider = Provider<Future<String?> Function()>(
  (ref) => StableDeviceIdentity.resolve,
);
