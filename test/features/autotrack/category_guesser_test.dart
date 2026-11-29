import 'package:expense_tracker/features/autotrack/domain/category_guesser.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_test/flutter_test.dart';

String? spend(String merchant, [String text = '']) => CategoryGuesser.guess(
  type: TransactionType.expense,
  merchant: merchant,
  text: text,
);

void main() {
  test('brands', () {
    expect(spend('NETFLIX.COM'), 'subscriptions');
    expect(spend('TESCO STORES 2041'), 'food');
    expect(spend('Uber *Trip'), 'transport');
    expect(spend('AMZN Mktp UK'), 'shopping');
    expect(spend('Ryanair'), 'travel');
    expect(spend('Albert Heijn 1234'), 'food');
  });

  test('kinds of place, in several languages', () {
    expect(spend('Joe’s Coffee'), 'food');
    expect(spend('Bäckerei Müller'), 'food');
    expect(spend('Pharmacie du Centre'), 'health');
    expect(spend('Aral Tankstelle'), 'transport');
    expect(spend('Hotel Adlon'), 'travel');
  });

  test('whole words only', () {
    // "bar" is a food word; Barclays is not a bar.
    expect(spend('Barclays'), isNull);
    expect(spend('Zorblax Ltd'), isNull);
  });

  test('income', () {
    expect(
      CategoryGuesser.guess(
        type: TransactionType.income,
        merchant: 'ACME LTD',
        text: 'Salary from ACME LTD',
      ),
      'salary',
    );
  });
}
