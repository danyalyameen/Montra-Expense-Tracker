import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/reminders/domain/daily_review.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction tx(DateTime at, {int minor = 1000, bool income = false}) =>
    LedgerTransaction(
      id: '$at$minor',
      type: income ? TransactionType.income : TransactionType.expense,
      amount: Money(minor, Currency.gbp),
      walletId: 'w',
      occurredAt: at,
    );

void main() {
  final now = DateTime(2026, 11, 29, 12);

  test('falls back to 9pm until there are enough days', () {
    expect(DailyReview.usualEndOfDay([], now), const Duration(hours: 21));
  });

  test('learns the usual end of the day', () {
    final history = [
      for (var d = 1; d <= 10; d++) tx(DateTime(2026, 11, 29 - d, 20, 10)),
    ];
    expect(
      DailyReview.usualEndOfDay(history, now),
      const Duration(hours: 20, minutes: 40),
    );
  });

  test('ignores midnight auto-recorded payments and stays in the evening', () {
    final history = [
      for (var d = 1; d <= 10; d++) ...[
        tx(DateTime(2026, 11, 29 - d)),
        tx(DateTime(2026, 11, 29 - d, 13)),
      ],
    ];
    expect(DailyReview.usualEndOfDay(history, now), DailyReview.earliest);
  });

  test('no transactions today, no notification', () {
    expect(
      DailyReview.nextFor(
        transactions: [tx(DateTime(2026, 11, 28, 10))],
        now: now,
      ),
      isNull,
    );
  });

  test('a transaction today schedules it for this evening', () {
    expect(
      DailyReview.nextFor(
        transactions: [tx(DateTime(2026, 11, 29, 9))],
        now: now,
      ),
      DateTime(2026, 11, 29, 21),
    );
  });

  test('once a day', () {
    expect(
      DailyReview.nextFor(
        transactions: [tx(DateTime(2026, 11, 29, 9))],
        now: DateTime(2026, 11, 29, 22),
        lastSent: DateTime(2026, 11, 29, 21),
      ),
      isNull,
    );
  });

  test('waits when the user is still busy late', () {
    expect(
      DailyReview.nextFor(
        transactions: [tx(DateTime(2026, 11, 29, 20, 50))],
        now: DateTime(2026, 11, 29, 20, 55),
      ),
      DateTime(2026, 11, 29, 21, 35),
    );
  });

  test('says what happened today', () {
    final body = DailyReview.body(
      [
        tx(DateTime(2026, 11, 29, 9), minor: 4210),
        tx(DateTime(2026, 11, 29, 10), minor: 2000, income: true),
        tx(DateTime(2026, 11, 28, 10), minor: 999),
      ],
      now,
      Currency.gbp,
    );
    expect(body, contains('£42.10'));
    expect(body, contains('£20.00'));
    expect(body, isNot(contains('£9.99')));
  });
}
