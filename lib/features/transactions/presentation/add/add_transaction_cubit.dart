import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

enum SaveStatus { editing, saving, saved }

final class AddTransactionState extends Equatable {
  const AddTransactionState({
    required this.type,
    this.amountText = '',
    this.categoryId,
    this.walletId,
    this.toWalletId,
    this.note = '',
    this.status = SaveStatus.editing,
    this.showErrors = false,
    this.wasFirstTransaction = false,
  });

  final TransactionType type;
  final String amountText;
  final String? categoryId;
  final String? walletId;
  final String? toWalletId;
  final String note;
  final SaveStatus status;

  /// Errors appear only after the first attempt to save.
  final bool showErrors;

  /// True when this save created the user's very first transaction.
  final bool wasFirstTransaction;

  AddTransactionState copyWith({
    String? amountText,
    String? Function()? categoryId,
    String? Function()? walletId,
    String? Function()? toWalletId,
    String? note,
    SaveStatus? status,
    bool? showErrors,
    bool? wasFirstTransaction,
  }) => AddTransactionState(
    type: type,
    amountText: amountText ?? this.amountText,
    categoryId: categoryId != null ? categoryId() : this.categoryId,
    walletId: walletId != null ? walletId() : this.walletId,
    toWalletId: toWalletId != null ? toWalletId() : this.toWalletId,
    note: note ?? this.note,
    status: status ?? this.status,
    showErrors: showErrors ?? this.showErrors,
    wasFirstTransaction: wasFirstTransaction ?? this.wasFirstTransaction,
  );

  @override
  List<Object?> get props => [
    type,
    amountText,
    categoryId,
    walletId,
    toWalletId,
    note,
    status,
    showErrors,
    wasFirstTransaction,
  ];
}

/// Form logic for adding an income, expense or transfer.
///
/// Safe against double taps: the transaction id is generated once when the
/// screen opens and saving is ignored while a save is running or done, so
/// a second tap can never create a second transaction.
class AddTransactionCubit extends Cubit<AddTransactionState> {
  AddTransactionCubit({
    required TransactionType type,
    required LedgerCubit ledger,
    required this._currency,
    DateTime Function()? clock,
  }) : _ledger = ledger,
       _clock = clock ?? DateTime.now,
       super(_initialState(type, ledger.state));

  final LedgerCubit _ledger;
  final Currency Function() _currency;
  final DateTime Function() _clock;
  final String _id = const Uuid().v4();

  static AddTransactionState _initialState(
    TransactionType type,
    LedgerState ledger,
  ) {
    final wallets = ledger.wallets;
    return AddTransactionState(
      type: type,
      walletId: wallets.isEmpty ? null : wallets.first.id,
      toWalletId: type == TransactionType.transfer && wallets.length > 1
          ? wallets[1].id
          : null,
    );
  }

  void amountChanged(String text) => emit(state.copyWith(amountText: text));
  void noteChanged(String text) => emit(state.copyWith(note: text));
  void categorySelected(String id) =>
      emit(state.copyWith(categoryId: () => id));
  void walletSelected(String id) => emit(state.copyWith(walletId: () => id));
  void toWalletSelected(String id) =>
      emit(state.copyWith(toWalletId: () => id));

  void swapWallets() => emit(
    state.copyWith(
      walletId: () => state.toWalletId,
      toWalletId: () => state.walletId,
    ),
  );

  Money? get amount => Money.tryParse(state.amountText, _currency());

  String? get amountError {
    if (state.amountText.trim().isEmpty) return 'Enter an amount';
    final value = amount;
    if (value == null) return 'Enter a valid amount';
    if (!value.isPositive) return 'The amount must be more than zero';
    return null;
  }

  String? get categoryError =>
      state.type != TransactionType.transfer && state.categoryId == null
      ? 'Choose a category'
      : null;

  String? get walletError {
    if (state.type != TransactionType.transfer) return null;
    if (_ledger.state.wallets.length < 2) {
      return 'Add a second wallet in Profile to make transfers';
    }
    if (state.walletId == null || state.toWalletId == null) {
      return 'Choose both wallets';
    }
    if (state.walletId == state.toWalletId) {
      return 'Choose two different wallets';
    }
    return null;
  }

  bool get isValid =>
      amountError == null && categoryError == null && walletError == null;

  /// Saves the transaction. Returns `true` once it is stored.
  Future<bool> submit() async {
    if (state.status != SaveStatus.editing) return false;
    if (!isValid) {
      emit(state.copyWith(showErrors: true));
      return false;
    }

    emit(state.copyWith(status: SaveStatus.saving));
    try {
      final currency = _currency();
      final walletId =
          state.walletId ?? (await _ledger.ensureDefaultWallet(currency)).id;
      final isFirst = _ledger.state.transactions.isEmpty;
      await _ledger.repository.saveTransaction(
        LedgerTransaction(
          id: _id,
          type: state.type,
          amount: amount!,
          walletId: walletId,
          toWalletId: state.type == TransactionType.transfer
              ? state.toWalletId
              : null,
          categoryId: state.type == TransactionType.transfer
              ? null
              : state.categoryId,
          note: state.note.trim(),
          occurredAt: _clock(),
        ),
      );
      if (isClosed) return true;
      emit(
        state.copyWith(status: SaveStatus.saved, wasFirstTransaction: isFirst),
      );
      return true;
    } on Object catch (error, stackTrace) {
      if (!isClosed) emit(state.copyWith(status: SaveStatus.editing));
      addError(error, stackTrace);
      return false;
    }
  }
}
