import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/transactions/data/receipt_store.dart';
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
    this.occurredAt,
    this.receiptPath,
    this.status = SaveStatus.editing,
    this.showErrors = false,
    this.wasFirstTransaction = false,
    this.scans = 0,
  });

  final TransactionType type;
  final String amountText;
  final String? categoryId;
  final String? walletId;
  final String? toWalletId;
  final String note;

  /// When it happened; `null` means "now", decided at the moment of saving.
  final DateTime? occurredAt;

  /// The receipt photo: the kept one when editing, or a just-picked one.
  final String? receiptPath;
  final SaveStatus status;

  /// Errors appear only after the first attempt to save.
  final bool showErrors;

  /// True when this save created the user's very first transaction.
  final bool wasFirstTransaction;

  /// Bumped when a scanned QR fills the form, so its fields refresh.
  final int scans;

  AddTransactionState copyWith({
    String? amountText,
    String? Function()? categoryId,
    String? Function()? walletId,
    String? Function()? toWalletId,
    String? note,
    DateTime? occurredAt,
    String? Function()? receiptPath,
    SaveStatus? status,
    bool? showErrors,
    bool? wasFirstTransaction,
    int? scans,
  }) => AddTransactionState(
    type: type,
    amountText: amountText ?? this.amountText,
    categoryId: categoryId != null ? categoryId() : this.categoryId,
    walletId: walletId != null ? walletId() : this.walletId,
    toWalletId: toWalletId != null ? toWalletId() : this.toWalletId,
    note: note ?? this.note,
    occurredAt: occurredAt ?? this.occurredAt,
    receiptPath: receiptPath != null ? receiptPath() : this.receiptPath,
    status: status ?? this.status,
    showErrors: showErrors ?? this.showErrors,
    wasFirstTransaction: wasFirstTransaction ?? this.wasFirstTransaction,
    scans: scans ?? this.scans,
  );

  @override
  List<Object?> get props => [
    type,
    amountText,
    categoryId,
    walletId,
    toWalletId,
    note,
    occurredAt,
    receiptPath,
    status,
    showErrors,
    wasFirstTransaction,
    scans,
  ];
}

/// Form logic for adding an income, expense or transfer, or for editing
/// an existing one.
///
/// Safe against double taps: the transaction id is fixed when the screen
/// opens (a new one, or the edited transaction's own) and saving is ignored
/// while a save is running or done, so a second tap can never create a
/// second transaction. Saving an edit replaces the original in place.
class AddTransactionCubit extends Cubit<AddTransactionState> {
  AddTransactionCubit({
    required TransactionType type,
    required LedgerCubit ledger,
    required this._currency,
    LedgerTransaction? existing,
    LedgerTransaction? template,
    this._receipts,
    DateTime Function()? clock,
  }) : _ledger = ledger,
       _existing = existing,
       _id = existing?.id ?? const Uuid().v4(),
       _clock = clock ?? DateTime.now,
       super(
         existing != null
             ? _editState(existing)
             : template != null
             ? _templateState(template)
             : _initialState(type, ledger.state),
       );

  final LedgerCubit _ledger;
  final ReceiptStore? _receipts;
  final LedgerTransaction? _existing;
  final Currency Function() _currency;
  final DateTime Function() _clock;
  final String _id;

  bool get isEditing => _existing != null;

  /// An edited amount keeps the currency it was recorded in.
  Currency get currency => _existing?.amount.currency ?? _currency();

  static AddTransactionState _initialState(
    TransactionType type,
    LedgerState ledger,
  ) {
    final wallets = ledger.wallets;
    // The wallet last used for this kind of transaction, else the first.
    final wallet =
        ledger.lastWalletFor(type) ?? (wallets.isEmpty ? null : wallets.first);
    return AddTransactionState(
      type: type,
      walletId: wallet?.id,
      toWalletId: type == TransactionType.transfer
          ? wallets.where((w) => w.id != wallet?.id).firstOrNull?.id
          : null,
    );
  }

  /// "Add again": the same details, a new transaction dated now.
  static AddTransactionState _templateState(LedgerTransaction t) =>
      AddTransactionState(
        type: t.type,
        amountText: t.amount.toInputString(),
        categoryId: t.categoryId,
        walletId: t.walletId,
        toWalletId: t.toWalletId,
        note: t.note,
      );

  static AddTransactionState _editState(LedgerTransaction t) =>
      AddTransactionState(
        type: t.type,
        amountText: t.amount.toInputString(),
        categoryId: t.categoryId,
        walletId: t.walletId,
        toWalletId: t.toWalletId,
        note: t.note,
        occurredAt: t.occurredAt,
        receiptPath: t.receiptPath,
      );

  /// Moves the transaction to [day], keeping its time of day so the order
  /// within that day still makes sense.
  void dateSelected(DateTime day) {
    final time = state.occurredAt ?? _clock();
    emit(
      state.copyWith(
        occurredAt: DateTime(
          day.year,
          day.month,
          day.day,
          time.hour,
          time.minute,
          time.second,
        ),
      ),
    );
  }

  void receiptChanged(String? path) =>
      emit(state.copyWith(receiptPath: () => path));

  void amountChanged(String text) => emit(state.copyWith(amountText: text));

  /// Fills the form from a scanned payment QR (amount, payee as the note,
  /// and a category guessed from the payee unless one is chosen).
  void applyScan({String? amountText, String? note, String? categoryId}) =>
      emit(
        state.copyWith(
          amountText: amountText,
          note: note,
          categoryId: state.categoryId == null && categoryId != null
              ? () => categoryId
              : null,
          scans: state.scans + 1,
        ),
      );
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

  Money? get amount => Money.tryParse(state.amountText, currency);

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

  /// Saves the transaction, or the edit. Returns `true` once it is stored.
  Future<bool> submit() async {
    if (state.status != SaveStatus.editing) return false;
    if (!isValid) {
      emit(state.copyWith(showErrors: true));
      return false;
    }

    emit(state.copyWith(status: SaveStatus.saving));
    try {
      final walletId =
          state.walletId ?? (await _ledger.ensureDefaultWallet(currency)).id;
      final isFirst = !isEditing && _ledger.state.transactions.isEmpty;
      final before = _existing?.receiptPath;
      final picked = state.receiptPath;
      // A newly picked photo is copied into the app's folder.
      final receipt = picked != null && picked != before && _receipts != null
          ? await _receipts.keep(picked, _id)
          : picked;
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
          occurredAt: state.occurredAt ?? _clock(),
          receiptPath: receipt,
        ),
      );
      // The old photo goes once the transaction no longer points at it.
      if (before != null && before != receipt) {
        await _receipts?.remove(before);
      }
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
