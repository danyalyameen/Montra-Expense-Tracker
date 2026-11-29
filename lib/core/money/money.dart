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

  /// Formats for display using the given locale, or `Intl.defaultLocale`.
  ///
  /// Where the symbol goes is decided by the *locale*, following CLDR:
  /// EUR is `€1,234.50` in Ireland but `1.234,50 €` in Germany. Text-like
  /// symbols get a non-breaking space next to the digits (`Rs 1,234.50`).
  /// The amount as a user would type it, without grouping or symbol:
  /// "4580", "4580.5" or "4580.05". Used to prefill an amount being edited.
  String toInputString() {
    final digits = currency.decimalDigits;
    final whole = minorUnits.abs() ~/ currency.minorUnitsPerMajor;
    final fraction = minorUnits.abs() % currency.minorUnitsPerMajor;
    final sign = minorUnits < 0 ? '-' : '';
    if (fraction == 0 || digits == 0) return '$sign$whole';
    final decimals = fraction
        .toString()
        .padLeft(digits, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '$sign$whole.$decimals';
  }

  String format({String? locale}) {
    final formatter = NumberFormat.simpleCurrency(
      locale: locale,
      name: currency.code,
      decimalDigits: currency.decimalDigits,
    );
    final text = formatter.format(minorUnits / currency.minorUnitsPerMajor);
    return _withCurrencySpacing(text, formatter.currencySymbol);
  }

  /// Unicode symbols (`$`, `€`, `₹`) and separators: no space needed.
  static final RegExp _symbolOrSpace = RegExp(r'[\p{S}\p{Z}]', unicode: true);
  static final RegExp _digit = RegExp(r'\p{Nd}', unicode: true);
  static const String _nbsp = '\u00A0';

  /// CLDR "currencySpacing": when the symbol's edge next to the number is
  /// not itself a symbol or space (`[[:^S:]&[:^Z:]]`), insert a no-break
  /// space. So `Rs1,000` becomes `Rs 1,000` and `Af.1,000` becomes
  /// `Af. 1,000`, while `$1,000` and `R$1,000` stay as they are. `intl` does
  /// not apply this rule itself.
  static String _withCurrencySpacing(String text, String symbol) {
    if (symbol.isEmpty) return text;
    final start = text.indexOf(symbol);
    if (start < 0) return text;
    final end = start + symbol.length;

    final symbolThenDigit =
        end < text.length &&
        _digit.hasMatch(text[end]) &&
        !_symbolOrSpace.hasMatch(symbol[symbol.length - 1]);
    if (symbolThenDigit) {
      return '${text.substring(0, end)}$_nbsp${text.substring(end)}';
    }

    final digitThenSymbol =
        start > 0 &&
        _digit.hasMatch(text[start - 1]) &&
        !_symbolOrSpace.hasMatch(symbol[0]);
    if (digitThenSymbol) {
      return '${text.substring(0, start)}$_nbsp${text.substring(start)}';
    }
    return text;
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
