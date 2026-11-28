import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money.tryParse', () {
    test('parses whole and fractional amounts exactly', () {
      expect(
        Money.tryParse('4.99', Currency.usd),
        const Money(499, Currency.usd),
      );
      expect(
        Money.tryParse('12', Currency.usd),
        const Money(1200, Currency.usd),
      );
      expect(
        Money.tryParse('0.1', Currency.usd),
        const Money(10, Currency.usd),
      );
      expect(Money.tryParse('.5', Currency.usd), const Money(50, Currency.usd));
      expect(
        Money.tryParse('7.', Currency.usd),
        const Money(700, Currency.usd),
      );
      expect(
        Money.tryParse('  3.25 ', Currency.usd),
        const Money(325, Currency.usd),
      );
    });

    test('accepts a comma as the decimal separator', () {
      expect(
        Money.tryParse('4,99', Currency.eur),
        const Money(499, Currency.eur),
      );
    });

    test('parses negative amounts', () {
      expect(
        Money.tryParse('-2.50', Currency.usd),
        const Money(-250, Currency.usd),
      );
    });

    test('respects zero-decimal currencies', () {
      expect(
        Money.tryParse('1500', Currency.jpy),
        const Money(1500, Currency.jpy),
      );
      expect(Money.tryParse('1500.5', Currency.jpy), isNull);
    });

    test('rejects ambiguous or invalid input instead of guessing', () {
      for (final input in [
        '',
        '   ',
        '.',
        '-',
        'abc',
        '4.999',
        '1,250.50',
        '1.2.3',
        '12a',
        '--5',
        '1e5',
        '99999999999999',
      ]) {
        expect(Money.tryParse(input, Currency.usd), isNull, reason: input);
      }
    });

    test('accepts the largest allowed amount', () {
      expect(
        Money.tryParse('9999999999999.99', Currency.usd),
        const Money(999999999999999, Currency.usd),
      );
    });
  });

  group('Money arithmetic', () {
    const a = Money(1050, Currency.usd);
    const b = Money(275, Currency.usd);

    test('adds and subtracts without floating point error', () {
      final sum =
          Money.tryParse('0.1', Currency.usd)! +
          Money.tryParse('0.2', Currency.usd)!;
      expect(sum, Money.tryParse('0.3', Currency.usd));
      expect(a + b, const Money(1325, Currency.usd));
      expect(b - a, const Money(-775, Currency.usd));
    });

    test('negates, takes absolute value and compares', () {
      expect(-a, const Money(-1050, Currency.usd));
      expect((-a).abs(), a);
      expect(a.compareTo(b), greaterThan(0));
      expect(const Money.zero(Currency.usd).isZero, isTrue);
      expect((-b).isNegative, isTrue);
      expect(a.isPositive, isTrue);
    });

    test('refuses to mix currencies', () {
      const pounds = Money(100, Currency.gbp);
      expect(() => a + pounds, throwsArgumentError);
      expect(() => a - pounds, throwsArgumentError);
      expect(() => a.compareTo(pounds), throwsArgumentError);
    });
  });

  group('Money.format', () {
    test('formats with currency symbol and grouping', () {
      expect(
        const Money(123450, Currency.usd).format(locale: 'en_US'),
        r'$1,234.50',
      );
      expect(
        const Money(-499, Currency.usd).format(locale: 'en_US'),
        r'-$4.99',
      );
      expect(const Money(1200, Currency.jpy).format(locale: 'en_US'), '¥1,200');
    });
  });

  group('Currency', () {
    test('looks up supported currencies case-insensitively', () {
      expect(Currency.tryParse('pkr'), Currency.pkr);
      expect(Currency.tryParse('XXX'), isNull);
      expect(Currency.usd.minorUnitsPerMajor, 100);
      expect(Currency.jpy.minorUnitsPerMajor, 1);
    });
  });
}
