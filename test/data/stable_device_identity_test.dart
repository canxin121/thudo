import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/stable_device_identity.dart';

void main() {
  group('StableDeviceIdentity.resolve', () {
    test('returns trimmed UDID when reader returns a valid value', () async {
      final result = await StableDeviceIdentity.resolve(
        reader: () async => '  984725b6c4f55963cc52fca0f943f9a8060b1c71900d542c79669b6dc718a64b \n',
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
  });

  test('deviceIdentitySeedResolverProvider exposes StableDeviceIdentity.resolve', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final resolver = container.read(deviceIdentitySeedResolverProvider);
    expect(resolver, equals(StableDeviceIdentity.resolve));
  });
}
