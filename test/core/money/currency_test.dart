import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/currency_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('looks up currencies case-insensitively with CLDR decimals', () {
    expect(Currency.tryParse('pkr'), Currency.pkr);
    expect(Currency.tryParse('PKR')!.name, 'Pakistani Rupee');
    expect(Currency.tryParse('JPY')!.decimalDigits, 0);
    expect(Currency.tryParse('KWD')!.decimalDigits, 3);
    expect(Currency.tryParse('XXX'), isNull);
    expect(Currency.tryParse(''), isNull);
  });

  test('maps countries to their current currency', () {
    expect(Currency.forCountry('PK'), Currency.pkr);
    expect(Currency.forCountry('us'), Currency.usd);
    expect(Currency.forCountry('GB'), Currency.gbp);
    expect(Currency.forCountry('DE'), Currency.eur);
    expect(Currency.forCountry('JP'), Currency.jpy);
    expect(Currency.forCountry('IN')!.code, 'INR');
    expect(Currency.forCountry('AE')!.code, 'AED');
    expect(Currency.forCountry('SA')!.code, 'SAR');
    expect(Currency.forCountry('ZZ'), isNull);
    expect(Currency.forCountry(null), isNull);
  });

  test('every country maps to a known currency', () {
    for (final MapEntry(key: country, value: code) in countryCurrency.entries) {
      expect(Currency.tryParse(code), isNotNull, reason: '$country -> $code');
    }
    expect(countryCurrency.length, greaterThan(240));
  });

  test('constants agree with the generated CLDR table', () {
    for (final currency in [
      Currency.usd,
      Currency.eur,
      Currency.gbp,
      Currency.pkr,
      Currency.jpy,
    ]) {
      final parsed = Currency.tryParse(currency.code)!;
      expect(parsed.decimalDigits, currency.decimalDigits);
      expect(parsed.name, currency.name);
    }
  });

  test('all lists every currency once, sorted by name', () {
    final names = Currency.all.map((c) => c.name).toList();
    expect(names, [...names]..sort());
    expect(Currency.all.toSet().length, Currency.all.length);
    expect(Currency.all.length, currencyTable.length);
  });

  test('minor units per major unit follow the decimals', () {
    expect(Currency.usd.minorUnitsPerMajor, 100);
    expect(Currency.jpy.minorUnitsPerMajor, 1);
    expect(Currency.tryParse('KWD')!.minorUnitsPerMajor, 1000);
  });
}
