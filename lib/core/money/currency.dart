import 'package:equatable/equatable.dart';

/// An ISO 4217 currency and how many minor units (e.g. cents) it has.
final class Currency extends Equatable {
  const Currency(this.code, {required this.decimalDigits})
    : assert(code.length == 3, 'Currency codes are 3 letters (ISO 4217).'),
      assert(decimalDigits >= 0 && decimalDigits <= 4, 'Unsupported digits.');

  final String code;

  /// Number of digits after the decimal point: 2 for USD (cents), 0 for JPY.
  final int decimalDigits;

  static const usd = Currency('USD', decimalDigits: 2);
  static const eur = Currency('EUR', decimalDigits: 2);
  static const gbp = Currency('GBP', decimalDigits: 2);
  static const pkr = Currency('PKR', decimalDigits: 2);
  static const inr = Currency('INR', decimalDigits: 2);
  static const aed = Currency('AED', decimalDigits: 2);
  static const sar = Currency('SAR', decimalDigits: 2);
  static const cad = Currency('CAD', decimalDigits: 2);
  static const aud = Currency('AUD', decimalDigits: 2);
  static const idr = Currency('IDR', decimalDigits: 2);
  static const jpy = Currency('JPY', decimalDigits: 0);
  static const krw = Currency('KRW', decimalDigits: 0);

  static const List<Currency> supported = [
    usd,
    eur,
    gbp,
    pkr,
    inr,
    aed,
    sar,
    cad,
    aud,
    idr,
    jpy,
    krw,
  ];

  static Currency? tryParse(String code) {
    final normalized = code.trim().toUpperCase();
    for (final currency in supported) {
      if (currency.code == normalized) return currency;
    }
    return null;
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
