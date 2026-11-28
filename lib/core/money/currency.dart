import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency_data.dart';

/// An ISO 4217 currency and how many minor units (e.g. cents) it has.
///
/// Every currency in current use is available through [tryParse] and [all];
/// the data comes from Unicode CLDR (see `currency_data.dart`).
final class Currency extends Equatable {
  const Currency(this.code, {required this.decimalDigits, this.name = ''})
    : assert(code.length == 3, 'Currency codes are 3 letters (ISO 4217).'),
      assert(decimalDigits >= 0 && decimalDigits <= 4, 'Unsupported digits.');

  final String code;

  /// Number of digits after the decimal point: 2 for USD (cents), 0 for JPY,
  /// 3 for KWD.
  final int decimalDigits;

  /// English display name, e.g. "Pakistani Rupee".
  final String name;

  static const usd = Currency('USD', decimalDigits: 2, name: 'US Dollar');
  static const eur = Currency('EUR', decimalDigits: 2, name: 'Euro');
  static const gbp = Currency('GBP', decimalDigits: 2, name: 'British Pound');
  static const pkr = Currency('PKR', decimalDigits: 2, name: 'Pakistani Rupee');
  static const jpy = Currency('JPY', decimalDigits: 0, name: 'Japanese Yen');

  /// Used when the user's region can't be detected.
  static const fallback = usd;

  /// Every currency that is legal tender somewhere today, sorted by name.
  static final List<Currency> all = [
    for (final code in currencyTable.keys) tryParse(code)!,
  ]..sort((a, b) => a.name.compareTo(b.name));

  static Currency? tryParse(String code) {
    final normalized = code.trim().toUpperCase();
    final entry = currencyTable[normalized];
    if (entry == null) return null;
    final (name, digits) = entry;
    return Currency(normalized, decimalDigits: digits, name: name);
  }

  /// The currency used in [countryCode] (ISO 3166 alpha-2, e.g. `PK`), or
  /// `null` if the country is unknown.
  static Currency? forCountry(String? countryCode) {
    if (countryCode == null) return null;
    final code = countryCurrency[countryCode.trim().toUpperCase()];
    return code == null ? null : tryParse(code);
  }

  /// How many minor units make one major unit: 100 for USD, 1 for JPY.
  int get minorUnitsPerMajor {
    var factor = 1;
    for (var i = 0; i < decimalDigits; i++) {
      factor *= 10;
    }
    return factor;
  }

  @override
  List<Object> get props => [code];

  @override
  String toString() => code;
}
