import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Works out which country the user lives in, so the app can pick their
/// currency without asking.
abstract interface class RegionDetector {
  /// ISO 3166 alpha-2 country code (e.g. `PK`), or `null` if unknown.
  Future<String?> detectCountryCode();
}

/// Reads region hints from the platform (see `MainActivity.kt` and
/// `AppDelegate.swift`) and falls back to the device locale.
final class PlatformRegionDetector implements RegionDetector {
  const PlatformRegionDetector({
    this._channel = const MethodChannel('app/region'),
    String? Function()? localeCountry,
  }) : _localeCountry = localeCountry ?? _deviceLocaleCountry;

  final MethodChannel _channel;
  final String? Function() _localeCountry;

  static String? _deviceLocaleCountry() =>
      WidgetsBinding.instance.platformDispatcher.locale.countryCode;

  @override
  Future<String?> detectCountryCode() async {
    Map<String, String?>? hints;
    try {
      hints = await _channel.invokeMapMethod<String, String?>('getRegionHints');
    } on PlatformException {
      hints = null;
    } on MissingPluginException {
      hints = null;
    }
    return pickCountryCode(hints ?? const {}, fallback: _localeCountry());
  }
}

/// Chooses the most trustworthy country from platform hints:
///
/// 1. `simCountry`: the SIM's home country. Stays correct when the user
///    travels, and when the phone language is "English (United States)"
///    but they live elsewhere, which is very common.
/// 2. `regionSetting`: the iOS Region setting, separate from language.
/// 3. `networkCountry`: the mobile network the phone is connected to.
/// 4. `localeCountry` / [fallback]: the device locale's region.
String? pickCountryCode(Map<String, String?> hints, {String? fallback}) {
  for (final key in const [
    'simCountry',
    'regionSetting',
    'networkCountry',
    'localeCountry',
  ]) {
    final code = _normalizeCountry(hints[key]);
    if (code != null) return code;
  }
  return _normalizeCountry(fallback);
}

final RegExp _countryCode = RegExp(r'^[A-Z]{2}$');

String? _normalizeCountry(String? value) {
  final code = value?.trim().toUpperCase();
  if (code == null || !_countryCode.hasMatch(code)) return null;
  return code;
}
