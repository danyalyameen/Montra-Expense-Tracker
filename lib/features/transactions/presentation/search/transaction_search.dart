import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';

final RegExp _number = RegExp(r'^\d+(\.\d+)?$');
final RegExp _spaces = RegExp(r'\s+');

/// Transactions from any month matching every word of [query], newest
/// first. A word matches the description, category, wallet or type, and a
/// number also matches the amount ("4580", "45").
List<LedgerTransaction> searchTransactions(LedgerState ledger, String query) {
  final words = query
      .toLowerCase()
      .split(_spaces)
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return const [];

  bool matches(LedgerTransaction t) {
    final text = [
      t.note,
      ledger.categoryById(t.categoryId)?.name ?? '',
      ledger.walletById(t.walletId)?.name ?? '',
      ledger.walletById(t.toWalletId)?.name ?? '',
      t.type.label,
    ].join('\n').toLowerCase();
    final amount = t.amount.toInputString();
    return words.every((word) {
      // People type amounts with grouping: "4,580".
      final digits = word.replaceAll(',', '');
      return text.contains(word) ||
          (_number.hasMatch(digits) && amount.contains(digits));
    });
  }

  return [
    for (final t in ledger.transactions)
      if (matches(t)) t,
  ]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
}
