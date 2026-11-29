import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/autotrack/domain/autotrack.dart';
import 'package:expense_tracker/features/autotrack/domain/category_guesser.dart';
import 'package:expense_tracker/features/import/domain/statement_parser.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:uuid/uuid.dart';

/// What importing a statement into a wallet would add.
final class ImportPlan {
  const ImportPlan({required this.items, required this.duplicates});

  final List<AutoTracked> items;

  /// Lines already in the wallet (imported before, or entered by hand).
  final int duplicates;

  int get spent => _sum(TransactionType.expense);
  int get received => _sum(TransactionType.income);

  int _sum(TransactionType type) => items
      .where((i) => i.transaction.type == type)
      .fold(0, (sum, i) => sum + i.transaction.amount.minorUnits);
}

abstract final class ImportPlanner {
  static const Uuid _uuid = Uuid();

  /// Turns [rows] into transactions for [wallet], with a learned, guessed
  /// or fallback category each. Importing the same file twice adds nothing
  /// the second time, and a line already entered by hand (same wallet,
  /// amount and direction on the same day) is skipped.
  static ImportPlan plan({
    required List<StatementRow> rows,
    required Wallet wallet,
    required LedgerSnapshot ledger,
    required Map<String, String> rules,
  }) {
    final currency = wallet.openingBalance.currency;
    final existing = {for (final t in ledger.transactions) t.id};
    final taken = <String>{};
    final seen = <String, int>{};
    final items = <AutoTracked>[];
    var duplicates = 0;

    bool usable(String? id, TransactionType type) =>
        id != null &&
        ledger.categories.any((c) => c.id == id && c.type == type);

    for (final r in rows) {
      final type = r.minor < 0
          ? TransactionType.expense
          : TransactionType.income;
      final amount = Money(r.minor.abs(), currency);
      final day = DateTime(r.date.year, r.date.month, r.date.day);

      // Identical lines in one file (two coffees) stay apart by count.
      final base = r.reference.isNotEmpty
          ? 'ref:${r.reference}'
          : '${day.toIso8601String()}|${r.minor}|${r.description}';
      final n = seen[base] = (seen[base] ?? 0) + 1;
      final id = _uuid.v5(
        Namespace.url.value,
        'tilly-import:${wallet.id}:$base:$n',
      );
      if (existing.contains(id)) {
        duplicates++;
        continue;
      }
      final twin = ledger.transactions.where(
        (t) =>
            !taken.contains(t.id) &&
            t.walletId == wallet.id &&
            t.type == type &&
            t.amount == amount &&
            t.occurredAt.year == day.year &&
            t.occurredAt.month == day.month &&
            t.occurredAt.day == day.day,
      );
      if (twin.isNotEmpty) {
        taken.add(twin.first.id);
        duplicates++;
        continue;
      }

      final merchant = r.description.isEmpty ? null : r.description;
      final key = AutoTrackPlanner.merchantKey(merchant);
      final learned = key == null ? null : rules[key];
      final guessed =
          CategoryGuesser.guess(type: type, merchant: merchant) ??
          (r.category.isEmpty
              ? null
              : CategoryGuesser.guess(type: type, text: r.category));
      final (category, filledBy) = usable(learned, type)
          ? (learned, FilledBy.learned)
          : usable(guessed, type)
          ? (guessed, FilledBy.guessed)
          : (_fallback(ledger, type), FilledBy.none);

      items.add(
        AutoTracked(
          transaction: LedgerTransaction(
            id: id,
            type: type,
            amount: amount,
            walletId: wallet.id,
            categoryId: category,
            note:
                merchant ??
                (type == TransactionType.income ? 'Income' : 'Payment'),
            occurredAt: r.date,
          ),
          merchantKey: key,
          filledBy: filledBy,
        ),
      );
    }
    return ImportPlan(items: items, duplicates: duplicates);
  }

  static String? _fallback(LedgerSnapshot ledger, TransactionType type) {
    final id = type == TransactionType.income
        ? 'other_income'
        : 'other_expense';
    if (ledger.categories.any((c) => c.id == id)) return id;
    return ledger.categories.where((c) => c.type == type).firstOrNull?.id;
  }
}
