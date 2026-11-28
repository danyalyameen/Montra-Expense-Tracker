import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:intl/intl.dart';

/// An exact amount of money, stored as an integer number of minor units
/// (cents for USD) together with its currency.
///
/// Never use `double` for money: `0.1 + 0.2 != 0.3`. All arithmetic happens on
/// integers; doubles are only used at the very edge to format for display.
final class Money extends Equatable implements Comparable<Money> {
  const Money(this.minorUnits, this.currency);

  const Money.zero(this.currency) : minorUnits = 0;

  final int minorUnits;
  final Currency currency;

  /// Caps input at 13 integer digits so values stay far inside the range a
  /// 64-bit integer (and Postgres `bigint`) can hold.
  static const int _maxIntegerDigits = 13;
  static final RegExp _digits = RegExp(r'^\d+$');

  /// Parses user input such as `4.99`, `4,99`, `.5` or `-12` into exact minor
  /// units, without floating-point rounding.
  ///
  /// Either `.` or `,` is accepted as the decimal separator, but grouping
  /// separators are not: `1,250.50` is rejected rather than guessed at.
  /// Returns `null` for anything that is not an unambiguous amount, including
  /// more fraction digits than the currency allows (`4.999` for USD).
  static Money? tryParse(String input, Currency currency) {
    var text = input.trim().replaceAll(' ', '');
    if (text.isEmpty) return null;

    var negative = false;
    if (text.startsWith('-')) {
      negative = true;
      text = text.substring(1);
    }

    final parts = text.replaceAll(',', '.').split('.');
    if (parts.length > 2) return null;

    final whole = parts[0];
    final fraction = parts.length == 2 ? parts[1] : '';
    if (whole.isEmpty && fraction.isEmpty) return null;
    if (whole.isNotEmpty && !_digits.hasMatch(whole)) return null;
    if (fraction.isNotEmpty && !_digits.hasMatch(fraction)) return null;
    if (fraction.length > currency.decimalDigits) return null;

    final significantWhole = whole.replaceFirst(RegExp('^0+'), '');
    if (significantWhole.length > _maxIntegerDigits) return null;

    final wholeUnits = whole.isEmpty ? 0 : int.parse(whole);
    final fractionUnits = fraction.isEmpty
        ? 0
        : int.parse(fraction.padRight(currency.decimalDigits, '0'));
    final minor = wholeUnits * currency.minorUnitsPerMajor + fractionUnits;
    return Money(negative ? -minor : minor, currency);
  }

  bool get isZero => minorUnits == 0;
  bool get isNegative => minorUnits < 0;
  bool get isPositive => minorUnits > 0;

  Money abs() => isNegative ? -this : this;

  Money operator +(Money other) {
    _requireSameCurrency(other);
    return Money(minorUnits + other.minorUnits, currency);
  }

  Money operator -(Money other) {
    _requireSameCurrency(other);
    return Money(minorUnits - other.minorUnits, currency);
  }

  Money operator -() => Money(-minorUnits, currency);

  @override
  int compareTo(Money other) {
    _requireSameCurrency(other);
    return minorUnits.compareTo(other.minorUnits);
  }

  /// Formats for display, e.g. `$1,234.50`, using the given or current locale.
  String format({String? locale}) {
    final formatter = NumberFormat.simpleCurrency(
      locale: locale,
      name: currency.code,
      decimalDigits: currency.decimalDigits,
    );
    return formatter.format(minorUnits / currency.minorUnitsPerMajor);
  }

  void _requireSameCurrency(Money other) {
    if (other.currency != currency) {
      throw ArgumentError(
        'Cannot combine ${currency.code} with ${other.currency.code}.',
      );
    }
  }

  @override
  List<Object> get props => [minorUnits, currency];

  @override
  String toString() => 'Money($minorUnits ${currency.code})';
}
