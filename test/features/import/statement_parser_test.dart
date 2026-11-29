import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/features/import/domain/statement_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Monzo CSV', () {
    const csv = '''
Transaction ID,Date,Time,Type,Name,Emoji,Category,Amount,Currency,Local amount,Local currency,Notes and #tags,Address,Receipt,Description,Category split,Money Out,Money In
tx_1,05/11/2026,08:12:00,Card payment,Pret A Manger,🥪,Eating out,-4.50,GBP,-4.50,GBP,,,,PRET A MANGER LONDON,,-4.50,
tx_2,06/11/2026,09:00:00,Faster payment,ACME Ltd,,Income,2400.00,GBP,2400.00,GBP,,,,SALARY,,,2400.00
tx_3,07/11/2026,10:00:00,Card payment,Café de Flore,,Eating out,-12.00,EUR,-12.00,EUR,,,,,,,
''';
    final s = StatementParser.parse(csv, Currency.gbp);
    expect(s.format, 'CSV');
    expect(s.rows, hasLength(2));
    expect(s.otherCurrency, 1);
    final first = s.rows.first;
    expect(first.date, DateTime(2026, 11, 5, 12));
    expect(first.minor, -450);
    expect(first.description, 'Pret A Manger');
    expect(first.category, 'Eating out');
    expect(s.rows[1].minor, 240000);
  });

  test('Chase CSV, US dates', () {
    const csv = '''
Transaction Date,Post Date,Description,Category,Type,Amount,Memo
11/05/2026,11/06/2026,STARBUCKS STORE 1234,Food & Drink,Sale,-5.75,
11/20/2026,11/21/2026,Payment Thank You,,Payment,500.00,
''';
    final s = StatementParser.parse(csv, Currency.usd);
    expect(s.rows, hasLength(2));
    expect(s.rows.first.date.month, 11);
    expect(s.rows.first.date.day, 5);
    expect(s.rows.first.minor, -575);
    expect(s.rows.first.description, 'STARBUCKS STORE');
  });

  test('UK bank with debit and credit columns', () {
    const csv = '''
Transaction Date,Transaction Type,Sort Code,Account Number,Transaction Description,Debit Amount,Credit Amount,Balance
03/11/2026,DEB,'11-22-33,12345678,TESCO STORES 2041,23.40,,1000.00
04/11/2026,FPI,'11-22-33,12345678,JOHN SMITH,,50.00,1050.00
''';
    final s = StatementParser.parse(csv, Currency.gbp);
    expect(s.rows.map((r) => r.minor), [-2340, 5000]);
    expect(s.rows.first.description, 'TESCO STORES');
  });

  test('German bank, semicolons, comma decimals, preamble lines', () {
    const csv = '''
Umsätze Girokonto;;;;
Zeitraum: 01.11.2026 - 30.11.2026;;;;
Buchungstag;Valuta;Auftraggeber/Empfänger;Verwendungszweck;Betrag
03.11.2026;03.11.2026;REWE Markt GmbH;Kartenzahlung;-23,40
15.11.2026;15.11.2026;ACME GmbH;Gehalt November;1.250,00
''';
    final s = StatementParser.parse(csv, Currency.eur);
    expect(s.rows, hasLength(2));
    expect(s.rows.first.date, DateTime(2026, 11, 3, 12));
    expect(s.rows.first.minor, -2340);
    expect(s.rows.first.description, 'REWE Markt GmbH');
    expect(s.rows[1].minor, 125000);
  });

  test('French bank', () {
    const csv = '''
Date;Libellé;Débit;Crédit
05/11/2026;CB CARREFOUR;12,50;
06/11/2026;VIR SALAIRE;;2 100,00
''';
    final s = StatementParser.parse(csv, Currency.eur);
    expect(s.rows.map((r) => r.minor), [-1250, 210000]);
  });

  test('Revolut CSV', () {
    const csv = '''
Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance
CARD_PAYMENT,Current,2026-11-05 08:12:00,2026-11-05 10:00:00,Uber,-12.30,0.00,EUR,COMPLETED,500.00
TOPUP,Current,2026-11-06 09:00:00,2026-11-06 09:00:00,Top-Up by *1234,100.00,0.00,EUR,COMPLETED,600.00
''';
    final s = StatementParser.parse(csv, Currency.eur);
    expect(s.rows.first.date, DateTime(2026, 11, 5, 8, 12));
    expect(s.rows.first.description, 'Uber');
    expect(s.rows.first.minor, -1230);
  });

  test('negative formats', () {
    const csv = '''
Date,Description,Amount
2026-11-01,A,(12.50)
2026-11-02,B,12.50-
2026-11-03,C,−3.00
2026-11-04,D,£4.00 DR
2026-11-05,E,not a number
''';
    final s = StatementParser.parse(csv, Currency.gbp);
    expect(s.rows.map((r) => r.minor), [-1250, -1250, -300, -400]);
    expect(s.unreadable, 1);
  });

  test('OFX', () {
    const ofx = '''
OFXHEADER:100
<OFX><BANKMSGSRSV1><STMTTRNRS><STMTRS><CURDEF>USD
<BANKTRANLIST>
<STMTTRN><TRNTYPE>DEBIT<DTPOSTED>20261105120000<TRNAMT>-42.10<FITID>A1<NAME>WHOLE FOODS
</STMTTRN>
<STMTTRN><TRNTYPE>CREDIT<DTPOSTED>20261115<TRNAMT>1500.00<FITID>A2<NAME>PAYROLL ACME
</STMTTRN>
</BANKTRANLIST></STMTRS></STMTTRNRS></BANKMSGSRSV1></OFX>
''';
    final s = StatementParser.parse(ofx, Currency.usd);
    expect(s.format, 'OFX');
    expect(s.rows.map((r) => r.minor), [-4210, 150000]);
    expect(s.rows.first.reference, 'A1');
    expect(s.rows.first.description, 'WHOLE FOODS');
  });

  test('QIF', () {
    const qif = '''
!Type:Bank
D11/05/2026
T-9.99
PNetflix
^
D11/20/2026
T200.00
PRefund
^
''';
    final s = StatementParser.parse(qif, Currency.usd);
    expect(s.format, 'QIF');
    expect(s.rows.map((r) => r.minor), [-999, 20000]);
    expect(s.rows.first.description, 'Netflix');
  });

  test('a file without date and amount columns is refused', () {
    expect(
      () => StatementParser.parse('hello,world\n1,2', Currency.usd),
      throwsA(isA<StatementFormatException>()),
    );
  });
}
