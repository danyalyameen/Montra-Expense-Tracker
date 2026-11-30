import 'package:expense_tracker/app/router/app_router.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

const giro =
    'BCD\n002\n1\nSCT\nBFSWDE33BER\nREWE Markt GmbH\n'
    'DE33100205000001194700\nEUR23.40\n\n\nRechnung 4711\n';

void main() {
  testWidgets('scanning an invoice QR fills amount, payee and category', (
    tester,
  ) async {
    final ledger = await tester.pumpApp(
      country: 'DE',
      size: const Size(390, 1400),
      ledger: sampleLedger(),
      qrScanner: const FakeQrScanner(giro),
    );
    final before = ledger.current.transactions.length;
    await tester.tap(find.bySemanticsLabel('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add expense'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Scan a bill or invoice QR'));
    await tester.tap(find.text('Scan a bill or invoice QR'));
    await tester.pumpAndSettle();
    expect(find.text('23.4'), findsOneWidget);
    expect(find.text('REWE Markt GmbH'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Continue'));
    await tester.pumpAndSettle();
    expect(ledger.current.transactions, hasLength(before + 1));
    final t = ledger.current.transactions.firstWhere(
      (t) => t.note == 'REWE Markt GmbH',
    );
    expect(t.amount.minorUnits, 2340);
    expect(t.note, 'REWE Markt GmbH');
    expect(t.categoryId, 'food');
  });

  testWidgets('a QR without a payment says so', (tester) async {
    await tester.pumpApp(
      initialLocation: AppRoutes.addTransaction(TransactionType.expense),
      size: const Size(390, 1400),
      qrScanner: const FakeQrScanner('hello'),
    );
    await tester.ensureVisible(find.text('Scan a bill or invoice QR'));
    await tester.tap(find.text('Scan a bill or invoice QR'));
    await tester.pump();
    expect(find.text('No payment found in that QR code'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
}
