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

  group('languages', () {
    final eur = Currency.eur;
    void expense(String text, int minor, String? merchant, [Currency? c]) {
      final p = parse(text, currency: c ?? eur);
      expect(p, isNotNull, reason: text);
      expect(p!.type, TransactionType.expense, reason: text);
      expect(p.amount.minorUnits, minor, reason: text);
      if (merchant != null) expect(p.merchant, merchant, reason: text);
    }

    void income(String text, int minor, [Currency? c]) {
      final p = parse(text, currency: c ?? eur);
      expect(p, isNotNull, reason: text);
      expect(p!.type, TransactionType.income, reason: text);
      expect(p.amount.minorUnits, minor, reason: text);
    }

    test('German', () {
      expense('Kartenzahlung 23,40 € bei REWE', 2340, 'REWE');
      income('Gutschrift: 1.250,00 € von ACME GmbH', 125000);
      income('Anna hat dir 20,00 € gesendet', 2000);
    });
    test('French', () {
      expense('Paiement de 12,50 € chez Carrefour', 1250, 'Carrefour');
      income('Virement reçu de Jean Dupont : 45,00 €', 4500);
    });
    test('Spanish', () {
      expense('Compra de 8,90 € en Mercadona', 890, 'Mercadona');
      income('Has recibido 30,00 € de Lucía', 3000);
    });
    test('Italian', () {
      expense('Pagamento di 15,00 € presso Esselunga', 1500, 'Esselunga');
      income('Bonifico ricevuto da Marco: 100,00 €', 10000);
    });
    test('Dutch', () {
      expense('Betaling van € 4,20 bij Albert Heijn', 420, 'Albert Heijn');
      income('Je hebt € 25,00 ontvangen van Sanne', 2500);
    });
    test('Portuguese', () {
      expense('Compra de 9,99 € em Continente', 999, 'Continente');
      income('Recebeu 50,00 € de Ana', 5000);
    });
    test('Polish', () {
      final pln = Currency.tryParse('PLN')!;
      expense('Płatność kartą 25,00 zł w Biedronka', 2500, 'Biedronka', pln);
      income('Wpływ 1 200,00 zł od Jan Kowalski', 120000, pln);
    });
    test('Swedish', () {
      final sek = Currency.tryParse('SEK')!;
      expense('Köp 129,00 kr hos ICA Maxi', 12900, 'ICA Maxi', sek);
      income('Insättning 500,00 kr från Erik', 50000, sek);
    });
    test('Danish and Norwegian', () {
      final dkk = Currency.tryParse('DKK')!;
      final nok = Currency.tryParse('NOK')!;
      expense('Køb 120,00 kr. i Netto', 12000, 'Netto', dkk);
      expense('Varekjøp 89,90 kr hos Rema 1000', 8990, null, nok);
    });
    test('Finnish', () {
      expense('Korttiosto 14,50 € K-Market', 1450, null);
    });
    test('Romanian', () {
      final ron = Currency.tryParse('RON')!;
      expense('Plată 45,00 lei la Kaufland', 4500, 'Kaufland', ron);
    });
    test('Czech', () {
      final czk = Currency.tryParse('CZK')!;
      expense('Platba kartou 250,00 Kč u Albert', 25000, 'Albert', czk);
    });

    test('promotions in other languages are skipped', () {
      for (final t in [
        'Jetzt 50 € Bonus sichern',
        'Offre spéciale : 20 € offerts',
        'Gana 10 € al invitar a un amigo',
        'Vinci 100 € con Satispay',
        'Ontvang 15 € korting',
        'Ganhe 5 € de desconto',
        'Wygraj 500 zł w promocji',
      ]) {
        expect(parse(t, currency: eur), isNull, reason: t);
      }
    });

    test('declined payments in other languages are skipped', () {
      for (final t in [
        'Zahlung über 12,00 € abgelehnt',
        'Paiement de 9,00 € refusé',
        'Pago de 7,00 € rechazado',
        'Betaling van € 3,00 geweigerd',
      ]) {
        expect(parse(t, currency: eur), isNull, reason: t);
      }
    });
  });
}
