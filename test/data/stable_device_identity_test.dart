import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/stable_device_identity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const macChannel = MethodChannel(StableDeviceIdentity.macOsChannelName);
  const udidChannel = MethodChannel('flutter_udid');

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(macChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(udidChannel, null);
  });

  group('StableDeviceIdentity.resolve', () {
    test('returns trimmed UDID when reader returns a valid value', () async {
      final result = await StableDeviceIdentity.resolve(
        reader: () async =>
            '  984725b6c4f55963cc52fca0f943f9a8060b1c71900d542c79669b6dc718a64b \n',
      );

      expect(
        result,
        '984725b6c4f55963cc52fca0f943f9a8060b1c71900d542c79669b6dc718a64b',
      );
    });

    test('returns null for empty, whitespace, and unknown values', () async {
      for (final raw in ['', '   ', '\t\n', 'unknown', 'UNKNOWN', ' UnKnOwN ']) {
        final result = await StableDeviceIdentity.resolve(
          reader: () async => raw,
        );
        expect(result, isNull, reason: 'Expected null for "$raw"');
      }
    });

    test('returns null gracefully on MissingPluginException', () async {
      final result = await StableDeviceIdentity.resolve(
        reader: () async => throw MissingPluginException('No implementation'),
      );

      expect(result, isNull);
    });

    test('returns null gracefully on PlatformException', () async {
      final result = await StableDeviceIdentity.resolve(
        reader: () async => throw PlatformException(code: 'UNAVAILABLE'),
      );

      expect(result, isNull);
    });

    test('returns null gracefully on unexpected Object error', () async {
      final result = await StableDeviceIdentity.resolve(
        reader: () async => throw StateError('unexpected failure'),
      );

      expect(result, isNull);
    });

    test(
      'macOS reads IOPlatformUUID directly with matching SHA-256 and never invokes flutter_udid Keychain plugin',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        const sampleHardwareUuid = '12345678-90AB-CDEF-1234-567890ABCDEF';
        final macCalls = <String>[];
        final udidCalls = <String>[];

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(macChannel, (call) async {
              macCalls.add(call.method);
              return sampleHardwareUuid;
            });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(udidChannel, (call) async {
              udidCalls.add(call.method);
              return 'SHOULD-NOT-BE-CALLED';
            });

        final resolved = await StableDeviceIdentity.resolve();
        final expectedHash = sha256
            .convert(utf8.encode(sampleHardwareUuid))
            .toString();

        expect(resolved, expectedHash);
        expect(macCalls, ['getHardwareUuid']);
        expect(udidCalls, isEmpty);
      },
    );

    test(
      'macOS returns null on hardware UUID failure without falling back to flutter_udid Keychain',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        var udidCalled = false;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(macChannel, (call) async => null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(udidChannel, (call) async {
              udidCalled = true;
              return 'SHOULD-NOT-BE-CALLED';
            });

        final resolved = await StableDeviceIdentity.resolve();
        expect(resolved, isNull);
        expect(udidCalled, isFalse);
      },
    );

    test(
      'iOS and Android keep using flutter_udid unchanged without touching macOS channel',
      () async {
        for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
          debugDefaultTargetPlatformOverride = platform;
          const rawPlatformUdid = '7946DA4E-8429-423C-B405-B3FC77914E3E';
          var macCalled = false;
          final udidCalls = <String>[];

          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(macChannel, (call) async {
                macCalled = true;
                return 'SHOULD-NOT-BE-CALLED';
              });
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(udidChannel, (call) async {
                udidCalls.add(call.method);
                return rawPlatformUdid;
              });

          final resolved = await StableDeviceIdentity.resolve();
          final expectedHash = sha256
              .convert(utf8.encode(rawPlatformUdid))
              .toString();

          expect(resolved, expectedHash, reason: 'Failed on $platform');
          expect(udidCalls, ['getUDID'], reason: 'Failed on $platform');
          expect(macCalled, isFalse, reason: 'Failed on $platform');
        }
      },
    );
  });

  test(
    'deviceIdentitySeedResolverProvider exposes StableDeviceIdentity.resolve',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final resolver = container.read(deviceIdentitySeedResolverProvider);
      expect(resolver, equals(StableDeviceIdentity.resolve));
    },
  );
}
