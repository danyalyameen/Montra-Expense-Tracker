import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/social/domain/social.dart';
import 'package:uuid/uuid.dart';

/// What a settled bill puts in your own ledger, once.
///
/// Equal bill, you paid: an expense for the whole bill, and a "lent" debt
/// for each friend's share. Equal bill, a friend paid: a "borrowed" debt
/// for your share. Wheel: whoever the wheel chose records the whole bill
/// as their expense; it was their treat, so nobody owes anything.
final class BillEntries {
  const BillEntries({this.expense, this.debts = const []});

  final LedgerTransaction? expense;
  final List<Debt> debts;

  bool get isEmpty => expense == null && debts.isEmpty;
}

abstract final class BillToLedger {
  static const Uuid _uuid = Uuid();

  static String _id(String billId, String part) =>
      _uuid.v5(Namespace.url.value, 'tilly-bill:$billId:$part');

  static BillEntries entries({
    required SharedBill bill,
    required String me,
    required String walletId,
    required String? categoryId,
  }) {
    if (bill.status != SplitStatus.settled) return const BillEntries();
    final mine = bill.memberOf(me);
    if (mine == null || mine.status != MemberStatus.accepted) {
      return const BillEntries();
    }
    final currency =
        Currency.tryParse(bill.currency) ??
        Currency(bill.currency, decimalDigits: 2);
    Money money(int minor) => Money(minor, currency);

    final payer = bill.payerId;
    if (payer == null) return const BillEntries();
    final payerName = bill.memberOf(payer)?.name ?? 'a friend';

    if (payer == me) {
      return BillEntries(
        expense: LedgerTransaction(
          id: _id(bill.id, 'expense'),
          type: TransactionType.expense,
          amount: money(bill.totalMinor),
          walletId: walletId,
          categoryId: categoryId,
          note: bill.mode == SplitMode.wheel
              ? '${bill.title} (my treat)'
              : bill.title,
          occurredAt: bill.occurredAt,
        ),
        debts: bill.mode == SplitMode.wheel
            ? const []
            : [
                for (final m in bill.inMembers)
                  if (m.userId != me && m.shareMinor > 0)
                    Debt(
                      id: _id(bill.id, 'lent:${m.userId}'),
                      person: m.name,
                      direction: DebtDirection.lent,
                      amount: money(m.shareMinor),
                      date: bill.occurredAt,
                      note: bill.title,
                    ),
              ],
      );
    }
    if (bill.mode == SplitMode.wheel || mine.shareMinor <= 0) {
      return const BillEntries();
    }
    return BillEntries(
      debts: [
        Debt(
          id: _id(bill.id, 'borrowed'),
          person: payerName,
          direction: DebtDirection.borrowed,
          amount: money(mine.shareMinor),
          date: bill.occurredAt,
          note: bill.title,
        ),
      ],
    );
  }
}
