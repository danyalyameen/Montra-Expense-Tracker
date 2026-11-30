import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/scan/domain/qr_payment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('EPC QR (GiroCode)', () {
    const raw =
        'BCD\n002\n1\nSCT\nBFSWDE33BER\nWikimedia Foerdergesellschaft\n'
        'DE33100205000001194700\nEUR123.45\n\n\nSpende fuer Wikipedia\n';
    final r = QrPayment.parse(raw) as ScannedPayment;
    expect(r.amount, const Money(12345, Currency.eur));
    expect(r.payee, 'Wikimedia Foerdergesellschaft');
    expect(r.reference, 'Spende fuer Wikipedia');
  });

  test('Swiss QR-bill', () {
    final lines = List.filled(32, '');
    lines[0] = 'SPC';
    lines[5] = 'Robert Schneider AG';
    lines[18] = '1949.75';
    lines[19] = 'CHF';
    final r = QrPayment.parse(lines.join('\n')) as ScannedPayment;
    expect(r.amount!.minorUnits, 194975);
    expect(r.amount!.currency.code, 'CHF');
    expect(r.payee, 'Robert Schneider AG');
  });

  test('EMV merchant QR', () {
    // 00 02 01 | 53 03 978 | 54 05 12.50 | 59 08 Cafe Uno
    const raw =
        '000201'
        '5303978'
        '540512.50'
        '5908Cafe Uno'
        '6304ABCD';
    final r = QrPayment.parse(raw) as ScannedPayment;
    expect(r.amount, const Money(1250, Currency.eur));
    expect(r.payee, 'Cafe Uno');
  });

  test('a Tilly invite', () {
    expect(
      QrPayment.parse('https://devnestlab.com/tilly/invite/abcdef0123456789'),
      const ScannedInvite('abcdef0123456789'),
    );
  });

  test('anything else', () {
    expect(QrPayment.parse('https://example.com'), const ScannedOther());
  });
}
