import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/autotrack/domain/payment_parser.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_test/flutter_test.dart';

ParsedPayment? parse(
  String text, {
  String title = '',
  Currency currency = Currency.gbp,
  String app = 'Bank',
}) => PaymentParser.parse(
  title: title,
  text: text,
  currency: currency,
  appName: app,
);

void main() {
  group('spending', () {
    test('Revolut style', () {
      final p = parse('Paid £4.50 at Pret A Manger')!;
      expect(p.type, TransactionType.expense);
      expect(p.amount, const Money(450, Currency.gbp));
      expect(p.merchant, 'Pret A Manger');
    });

    test('card payment with balance', () {
      final p = parse(
        'Card payment of £12.99 at TESCO STORES 2041. Balance: £1,204.10',
      )!;
      expect(p.amount.minorUnits, 1299);
      expect(p.merchant, 'TESCO STORES 2041');
      expect(p.balance, const Money(120410, Currency.gbp));
    });

    test('US dollars', () {
      final p = parse(
        r'You made a $1,250.00 purchase at Best Buy with card ending 4321',
        currency: Currency.usd,
      )!;
      expect(p.amount, const Money(125000, Currency.usd));
      expect(p.merchant, 'Best Buy');
    });

    test('euro with comma decimals', () {
      final p = parse(
        'Zahlung 23,40 € an REWE. Kontostand 1.234,56 €',
        currency: Currency.eur,
      )!;
      expect(p.amount, const Money(2340, Currency.eur));
      expect(p.type, TransactionType.expense);
    });

    test('ISO code after the amount', () {
      final p = parse('Payment 15.00 EUR to Lidl', currency: Currency.eur)!;
      expect(p.amount.minorUnits, 1500);
      expect(p.merchant, 'Lidl');
    });

    test('title is the merchant, body only the amount', () {
      final p = parse('£3.20', title: 'Greggs', app: 'Monzo')!;
      expect(p.type, TransactionType.expense);
      expect(p.merchant, 'Greggs');
    });

    test('title equal to the app name is not a merchant', () {
      final p = parse('£3.20', title: 'Monzo', app: 'Monzo')!;
      expect(p.merchant, isNull);
    });
  });

  group('income', () {
    test('someone sent money', () {
      final p = parse('Anna Smith sent you £20.00')!;
      expect(p.type, TransactionType.income);
      expect(p.merchant, 'Anna Smith');
    });

    test('paid you', () {
      final p = parse(r'John paid you $15', currency: Currency.usd)!;
      expect(p.type, TransactionType.income);
      expect(p.amount.minorUnits, 1500);
    });

    test('salary from employer', () {
      final p = parse('You received £2,400.00 from ACME LTD')!;
      expect(p.type, TransactionType.income);
      expect(p.amount.minorUnits, 240000);
      expect(p.merchant, 'ACME LTD');
    });

    test('refund', () {
      final p = parse('Refund of £9.99 from Amazon')!;
      expect(p.type, TransactionType.income);
    });
  });

  group('ignored', () {
    for (final text in [
      'Your verification code is 482913',
      'Use code 1234 to sign in',
      'Your card payment of £50.00 at ASOS was declined',
      'Earn up to 5% cashback this weekend',
      'Sam requested £12.00 from you',
      'Your bill of £30.00 is due on 3 May',
      'Card ending 4321 has been frozen',
      'Your statement is ready',
      // Promotions from the same bank apps.
      'Get £20 when you invite a friend to Monzo',
      'Spend £50 this week and earn £5 cashback',
      'You could win £1,000 in our prize draw!',
      'Upgrade to Premium for just £6.99 a month',
      "You're pre-approved for a loan of £5,000",
      'Your credit limit can go up to £2,500. Tap to see',
      r'Black Friday: save $30 at Best Buy with your card',
      'Get paid up to 2 days early. Switch your salary today',
      'Invest from £1 with Revolut',
      'Treat yourself: £10 off at Deliveroo',
      'Jetzt 50 € Bonus sichern',
      'Offre spéciale : 20 € offerts',
      'Pay £4.99/month for Plus',
    ]) {
      test(text, () => expect(parse(text), isNull));
    }

    test('a purchase in another currency is skipped', () {
      expect(parse('Paid €12.00 at Café de Flore'), isNull);
    });

    test('a long notification without payment words is skipped', () {
      expect(
        parse(
          'We have updated our terms and conditions, which now refer to £0.00 fees',
        ),
        isNull,
      );
    });

    test('a short promo is not mistaken for a bare amount', () {
      expect(parse('Get £20', title: 'Monzo', app: 'Monzo'), isNull);
    });

    test('a balance alone is not a payment', () {
      expect(parse('Your balance is £1,000.00'), isNull);
    });
  });

  test('a lone dollar sign follows the wallet currency', () {
    final p = parse(
      r'Spent $8.00 at Tim Hortons',
      currency: Currency.tryParse('CAD')!,
    )!;
    expect(p.amount.currency.code, 'CAD');
  });

  test('too many decimals is rejected', () {
    expect(parse('Paid £4.505 at X'), isNull);
  });
}
