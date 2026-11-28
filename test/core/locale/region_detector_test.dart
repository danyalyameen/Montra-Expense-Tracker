import 'package:expense_tracker/core/locale/region_detector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('pickCountryCode', () {
    test('prefers the SIM country over everything else', () {
      expect(
        pickCountryCode({
          'simCountry': 'pk',
          'networkCountry': 'AE',
          'localeCountry': 'US',
        }),
        'PK',
      );
    });

    test('falls through empty and invalid hints in priority order', () {
      expect(pickCountryCode({'simCountry': '', 'regionSetting': 'GB'}), 'GB');
      expect(
        pickCountryCode({'simCountry': null, 'networkCountry': 'de'}),
        'DE',
      );
      expect(
        pickCountryCode({'simCountry': '419', 'localeCountry': 'MX'}),
        'MX',
      );
    });

    test('uses the fallback when no hint is usable', () {
      expect(pickCountryCode(const {}, fallback: 'in'), 'IN');
      expect(pickCountryCode(const {}), isNull);
      expect(pickCountryCode(const {}, fallback: 'USA'), isNull);
    });
  });

  group('PlatformRegionDetector', () {
    const channel = MethodChannel('test/region');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('reads hints from the platform', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getRegionHints');
        return {'simCountry': 'pk', 'localeCountry': 'US'};
      });
      const detector = PlatformRegionDetector(channel: channel);
      expect(await detector.detectCountryCode(), 'PK');
    });

    test('falls back to the locale when the platform has no handler', () async {
      final detector = PlatformRegionDetector(
        channel: channel,
        localeCountry: () => 'gb',
      );
      expect(await detector.detectCountryCode(), 'GB');
    });

    test('falls back to the locale when the platform throws', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'unavailable');
      });
      final detector = PlatformRegionDetector(
        channel: channel,
        localeCountry: () => 'JP',
      );
      expect(await detector.detectCountryCode(), 'JP');
    });
  });
}
