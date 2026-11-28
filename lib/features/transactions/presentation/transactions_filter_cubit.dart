import 'package:equatable/equatable.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum TransactionSort { newest, oldest, highest, lowest }

final class TransactionsFilter extends Equatable {
  const TransactionsFilter({
    required this.month,
    this.type,
    this.sort = TransactionSort.newest,
  });

  /// First day of the month being viewed.
  final DateTime month;

  /// `null` shows every type.
  final TransactionType? type;
  final TransactionSort sort;

  bool get isFiltered => type != null || sort != TransactionSort.newest;

  /// Applies the type filter and sort order to [transactions] of [month].
  List<LedgerTransaction> apply(List<LedgerTransaction> transactions) {
    final result = [
      for (final t in transactions)
        if (type == null || t.type == type) t,
    ];
    int byAmount(LedgerTransaction a, LedgerTransaction b) =>
        a.amount.minorUnits.compareTo(b.amount.minorUnits);
    switch (sort) {
      case TransactionSort.newest:
        result.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
      case TransactionSort.oldest:
        result.sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
      case TransactionSort.highest:
        result.sort((a, b) => byAmount(b, a));
      case TransactionSort.lowest:
        result.sort(byAmount);
    }
    return result;
  }

  TransactionsFilter copyWith({
    DateTime? month,
    TransactionType? Function()? type,
    TransactionSort? sort,
  }) => TransactionsFilter(
    month: month ?? this.month,
    type: type != null ? type() : this.type,
    sort: sort ?? this.sort,
  );

  @override
  List<Object?> get props => [month, type, sort];
}

class TransactionsFilterCubit extends Cubit<TransactionsFilter> {
  TransactionsFilterCubit({DateTime? now})
    : super(TransactionsFilter(month: monthOf(now ?? DateTime.now())));

  void showMonth(DateTime month) => emit(state.copyWith(month: monthOf(month)));

  void apply({required TransactionType? type, required TransactionSort sort}) =>
      emit(state.copyWith(type: () => type, sort: sort));

  void reset() => emit(TransactionsFilter(month: state.month));
}
